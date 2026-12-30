-- The red sail waits outside the old light. Both shots, the distant view from the
-- bridge and the harbour at the end use these same boats, on the game's actual
-- water surface.
local V,Q=Vector3,Quaternion
local sin,min,max,abs=math.sin,math.min,math.max,math.abs
local PacketSea=require 'Game.PacketSea'
local Swell=require 'Game.Swell'
local deck=require("Game.Links").deck
local opening,duration=6.6,8.4
local flashes,arrival=2.31,4.36
local function ramp(t)
    t=min(1.,max(0.,t))
    return t*t*(3.-2.*t)
end

---@class ChannelCrossing
---@field sea table
---@field boats Node[]
---@field moorings Vector3[]
---@field keel table[] stern and bow of every boat, see Swell
---@field markers Node[]
---@field lit boolean[]
---@field count integer
---@field intro boolean
---@field start number|nil
---@field progress number
---@field crossing number|nil
---@field called boolean
---@field filming boolean
---@field steer boolean|nil
---@field overChannel boolean|nil
---@field harbour number|nil journey time at which the fleet entered the bay below the tower
---@field resting boolean the closing view, until somebody moves
---@field still number seconds without input
---@field line string
local H={}
H.__index=H

---@param scene Scene
function H.new(scene)
    local bay=scene:GetChild("Homeward")
    local boats,moorings={},{}
    for i=1,3 do
        boats[i]=bay:GetChild("Packet"..i)
        moorings[i]=boats[i].position
    end
    return setmetatable({boats=boats,moorings=moorings,keel={{},{},{},{},{},{}},sea=PacketSea.new(scene,boats),
        markers={bay:GetChild("Chime1"),bay:GetChild("Chime2")},lit={},count=1,
        intro=true,called=false,filming=false,resting=false,still=0.,progress=0.,line=""},H)
end

function H:reset()
    self.sea:reset()
    self.intro,self.filming,self.start,self.count=true,false,nil,1
    self.called=false
    self.steer,self.overChannel=false,false
    if self.harbour then self:lanterns(false) end
    self.harbour,self.resting,self.still=nil,false,0.
    self.crossing=0.
    for i,pair in ipairs(self.markers) do
        self.lit[i]=false
        self.boats[i+1]:SetDeepEnabled(false)
        for _,arm in ipairs(pair:GetChildren()) do
            arm:GetChild("Answer").enabled=false
        end
    end
end

function H:save() return {self.lit[1] or false,self.lit[2] or false} end
function H:load(_,data)
    for i,pair in ipairs(self.markers) do
        if data[i] and not self.lit[i] then
            self.lit[i]=true
            self.count=self.count+1
            self.boats[self.count]:SetDeepEnabled(true)
            for _,arm in ipairs(pair:GetChildren()) do arm:GetChild("Answer").enabled=true end
        end
    end
    self.intro=false
end

---@param g ArkSession
function H:chime(g,i)
    if self.lit[i] then return end
    self.lit[i]=true
    self.count=self.count+1
    self.boats[self.count]:SetDeepEnabled(true)
    for _,arm in ipairs(self.markers[i]:GetChildren()) do
        local lamp=arm:GetChild("Answer")
        lamp.enabled=true
        g.fx:burst("Splice",lamp.worldPosition,.43)
    end
    g.journey:notify(self.count==2 and "toast.boat" or "toast.boats",2.12)
    g.report("VH/BRIDGELIGHT pair="..i.." vessels="..self.count)
end

function H:light(g)
    local p=g.player
    local q=p:point()
    if p.mode~="gallop" or not deck(q) then return end
    for i,pair in ipairs(self.markers) do
        if abs(pair.position.z-q.z)<2.6 then self:chime(g,i) end
    end
end

-- The submerged chart, the beacons and the hulls share one surveyed turn.
local function lane(start,distance)
    local x=start.x-distance
    local u=min(1.,max(0.,(55.-x)/26.))
    return V(x,0.,start.z+.14*distance+21.*ramp(u)),V(-1.,0.,.14+21.*6.*u*(1.-u)/26.)
end

function H:channel(fraction)
    return lane(self.moorings[1],10.+54.*fraction)
end

-- The bay west of the dome is the one stretch of water that can be seen from the
-- lift. The boats come up it in line, between the markers, and lose way below the
-- tower.
local berths={38.,9.,-19.}
local function moor(i,time)
    local z=berths[i]-58.*math.exp(-time/11.)
    local bend=(z+34.)*.05
    return V(-77.+2.5*sin(bend),0.,z),V(.125*math.cos(bend),0.,1.)
end

-- Safe in port, every boat turns its deck lights up. From the tower the sails have
-- to be found at a glance.
function H:lanterns(on)
    for i,boat in ipairs(self.boats) do
        -- Only the cutter carries a light for its sails. The tenders get one here.
        local mast=boat:GetChild("Mooring light")
        if i>1 and on and not mast then
            mast=boat:CreateChild("Mooring light",LOCAL)
            mast.position=V(0.,4.6,-1.2)
            local lamp=mast:CreateComponent("Light",LOCAL)
            lamp.lightType=LIGHT_POINT
            lamp.color=Color(1.,.56,.2)
            lamp.brightness,lamp.range,lamp.castShadows=46.,15.,false
        end
        if mast then mast.enabled=on and i<=self.count end
        for _,name in ipairs({"Port","Starboard","Uplight"}) do
            local node=boat:GetChild(name)
            local lamp=node and node:GetComponent("Light")
            if lamp then
                self.lamps=self.lamps or {}
                local id=i..name
                self.lamps[id]=self.lamps[id] or {lamp.brightness,lamp.range,lamp.drawDistance}
                local was=self.lamps[id]
                local k=name=="Uplight" and 4.2 or 2.6
                lamp.brightness=on and was[1]*k or was[1]
                lamp.range=on and was[2]*1.5 or was[2]
                lamp.drawDistance=on and 0. or was[3]
            end
        end
    end
end

---@param g ArkSession
function H:sail(g)
    local j,ocean=g.journey,g.weather.ocean
    local trails=g.damage.trails
    local clock=trails.now
    -- Ease to a stop before the shoal, then get under way as the beacons light.
    local approach=10.*(1.-max(0.,1.-j.elapsed/9.)^2)
    local crossing=0.
    if j.up then
        -- The voyage starts the fleet at the arrow's impact. Start at zero
        -- travel, so the boats don't jump five metres when the signal lands.
        -- The director and ship photography drive their own lead-in clock.
        if g.signals and g.signals.armed then
            if g.signals.ignited then crossing=ramp(g.network.network/23.) end
        else crossing=ramp((g.network.network+5.)/28.) end
    end
    self.crossing=crossing
    for i=1,self.count do
        -- Pass between the lights at x=58 and x=23, then turn west again.
        -- The smaller tenders fall back a little as the cutter makes sail.
        -- Extra clearance for the flared bow and wing tips. Keep
        -- the same channel curve, marker times and relative tender spacing.
        local distance=approach+(54.-2.8*(i-1))*crossing-(i==1 and 0. or 6.)
        local center,tangent
        if self.harbour then center,tangent=moor(i,j.timer-self.harbour)
        else center,tangent=lane(self.moorings[i],distance) end
        local boat=self.boats[i]
        local reach=tangent:Normalized()*(5.7*boat.scale.x)
        local stern,bow=center-reach,center+reach
        local y1,wet=Swell.height(ocean,self.keel[2*i-1],stern,clock)
        local y2,afloat=Swell.height(ocean,self.keel[2*i],bow,clock)
        local axis=bow-stern
        local pitch=math.deg(math.atan(y1-y2,axis.length))
        boat.position=(stern+bow)*.5+V.UP*((y1+y2)*.5)
        boat.rotation=Q(pitch,math.deg(math.atan(axis.x,axis.z)),1.68*sin(clock*1.31+2.9*i))
        self.sea:contact(i,boat,axis,wet and y1,afloat and y2,clock,g.weather.wind)
    end
    self.sea:lighting(g.weather,self.count)
    self.sea:apply(self.count,trails,g.weather.wind,g.weather.sunset)
end

---@param g ArkSession
---@param c ArkCommand
function H:update(g,c,dt)
    local j=g.journey
    local moved=math.abs(c.dx)+math.abs(c.dy)>1. or c.x~=0 or c.z~=0 or c.jump or c.aim or c.press or c.weapon
    self.still=moved and 0. or self.still+dt
    if j.step==4 or j.step==5 and j.gust==0. then self:light(g) end
    if j.step<=7 or j.up then self:sail(g)
    elseif self.sea.last then self.sea:reset() end
    self.filming,self.overChannel,self.resting=false,false,false
    if self.intro and j.step==1 and j.timer<opening then
        self.filming=true
        j.idle=0.
        self.line=j.timer<3.34 and "line.sail_wait" or "line.tower_dark"
    elseif j.step==16 then
        -- If the player signals before (or during) the arrival shot, let
        -- the last earned figure unfold before returning to the boats.
        local window=j.reply and g.song and max(flashes,g.song:replyLength()) or flashes
        if not self.start and j.timer>=(j.reply and max(7.2,j.reply+window) or 9.) then
            self.start=j.timer
            g.report("VH/HOME vessels="..self.count.." reply="..tostring(j.reply~=nil))
        end
        if self.start then
            local t=j.timer-self.start
            -- Keep a late player signal visible without replaying the arrival.
            local late=j.reply and j.reply-self.start
            if late and late>=0 and late<arrival then t=t-window end
            if t>=duration then
                if not self.harbour then
                    -- A cut hides the jump. Let the wakes start from still water.
                    self.harbour,self.still=j.timer,99.
                    self.sea:reset()
                    self:lanterns(true)
                end
                -- Rest on the whole bay. Any input gives the view back, and a
                -- while without one returns to it. An answer keeps its own sky.
                local answer=j.reply and j.timer-j.reply<max(12.,g.song and g.song:replyLength()+3. or 0.)
                self.resting=self.still>9. and not answer and not g.orbit.free
                return
            end
            if t>=arrival then self.called=true end
            if late and late>=0 and (late>=arrival or t<late) then return end
            self.progress=t/duration
            self.filming=true
            self.line=self.called and "line.home" or "line.fleet"..self.count
        end
    end
end

-- Follow the transmission from the struck buoy across the route drawn in
-- the submerged cabinet. This shot is entirely in the current sea, lit
-- by the live beacons. Steering returns immediately to the tower camera.
function H:followSignal(g)
    local t=g.network.network
    self.overChannel=false
    if not g.signals.ignited or self.steer or t<.62 or t>=5.74 then return end
    local cam=g.orbit
    local u=ramp((t-.62)/5.12)
    local sweep=ramp((t-1.)/4.43)
    local at=self:channel(.09+.74*sweep)
    local eye=V(84.-31.*u,22.+88.*sweep,-144.-59.*u)
    local focus=at:Lerp(V(-5.,13.,9.),sweep*.69)+V.UP*(4.+7.*sweep)
    local camera=cam.camera
    camera.node.position=eye
    camera.node:LookAt(focus)
    camera.fov=43.+20.*u
    cam.focus.position=focus
    cam.lens.focalRange=258.
    self.overChannel=true
end

-- The last picture: Xiaoman on the lift, the dome, the lit markers and the fleet.
local function rest(self,g)
    local o,t=g.orbit,g.journey.timer-self.harbour
    local at=g.player:point()
    local u=1.-math.exp(-t/22.)
    local camera=o.camera
    camera.node.position=at+V(-6.4+1.2*u,12.2-1.6*u,17.4-2.4*u)
    camera.node:LookAt(V(-61.,2.,-12.+10.*u))
    camera.fov=39.-2.*u
    o.focus.position=at+V(-30.,-60.,-90.)
    o.lens.focalRange=420.
end

---@param g ArkSession
function H:frame(g)
    if self.resting then rest(self,g) return end
    local j,o=g.journey,g.orbit
    local camera=o.camera
    local center=self.boats[1].position
    local x,z=center.x,center.z
    local aim
    if self.start then
        local u=self.progress
        local pan=(self.count-1)*5.6*(1.-ramp((u-.40)/.6))
        camera.node.position=V(x+pan-4.6+u*11.2,8.7-u*5.4,z+39.+pan*.5-u*7.)
        aim=V(x+pan,6.95,z)
        camera.fov=37.6
    else
        local u=j.timer/opening
        camera.node.position=V(x+16.-12.*u,2.96+3.12*u,z-31.3-3.*u)
        -- Retain the port-side dolly and leave room for the raised topsail.
        aim=V(x-7.2+u*2.,8.38,z)
        camera.fov=40.8
    end
    camera.node:LookAt(aim)
    o.focus.position=center+V.UP*5.
    o.lens.focalRange=26.
end
return H
