-- The same travelling spark that freed the Sailhart answers at the tower.
-- Keep signal paths independent: firing at two sails in quick succession
-- must not steal the first pulse from a moving attachment.
local L=require "Game.Lampworks"
local V,Q=Vector3,Quaternion
local min,max,sin,cos,pi=math.min,math.max,math.sin,math.cos,math.pi
local function smooth(t)
    t=min(1.,max(0.,t))
    return t*t*(3.-2.*t)
end
local function knot(node,at,size,t)
    node.enabled=at and size>.002 or false
    if node.enabled then
        node:SetWorldTransform(at,Q(0,t*92.,0),V(.66*size,size,.66*size))
    end
end

local W={}
W.__index=W
function W.new(g,works)
    local self=setmetatable({channel={},track={},lines={},plumes={},arc={},fuses={},train={},
        eyes={},notches={},tines={},sails={},mill={},cabinet={}},W)
    -- Use the real ship track for the inlaid chart, the drawn map and the sea.
    for i=0,16 do
        local p=g.homeward:channel(i/16.)
        self.channel[i+1]=p
        self.track[i+1]=(p.z-self.channel[1].z)/28.56
        self.cabinet[i+1]=works:bead("ChartInlay",i==0 and "Gold" or "Cerulean")
        self.arc[i+1]=works:flare("LeadingLights",i%4==0 and 1 or 2)
    end
    for i=1,3 do
        local pulse={head=works:bead("LightPulse","Gold"),trails={}}
        for k=1,5 do pulse.trails[k]=works:bead("LightTail",k==1 and "Ivory" or "Cerulean") end
        self.train[i]=pulse
    end
    for i=1,6 do
        self.eyes[i]=works:bead("SightSpark",i%2==0 and "Ivory" or "Gold",740)
    end
    for i=1,2 do
        self.notches[i]=works:line("EmptyMount","Chrome")
        self.tines[i]=works:line("SheathSocket","Amber")
        self.sails[i]=works:bead("SheetLock","Cerulean")
        self.mill[i]=works:line("PilotTube","Alloy")
        self.lines[i]=works:line("ChargeTube","Cerulean")
        self.fuses[i]=works:bead("Primer","Gold")
    end
    for i=1,3 do self.plumes[i]=works:bead("Lashing","Ivory") end
    self:clear()
    return self
end

function W:clear()
    self.cursor,self.last,self.lastChime,self.saved=0,nil,0,nil
    for _,row in ipairs({self.cabinet,self.arc,self.eyes,self.sails,self.tines,self.notches,
            self.lines,self.mill,self.fuses,self.plumes}) do
        for _,node in ipairs(row) do node.enabled=false end
    end
    for _,pulse in ipairs(self.train) do
        pulse.start,pulse.rang,pulse.anchor=nil,nil,nil
        pulse.head.enabled=false
        for _,node in ipairs(pulse.trails) do node.enabled=false end
    end
end

function W:send(a,to,t,anchor)
    self.cursor=self.cursor%#self.train+1
    local p=self.train[self.cursor]
    p.from,p.to,p.start,p.anchor,p.rang=a.at,to,t,anchor,nil
    p.duration=a.id=="wind" and .51 or .44
    p.arch=a.id:sub(1,4)=="gate" and 1.52 or a.id=="wind" and 0. or .33
end

local function movePulse(p,g,t,eye)
    local u=(t-p.start)/p.duration
    local to=p.anchor and p.anchor.worldPosition or p.to
    local function dot(n,f,size)
        local at=p.from:Lerp(to,min(1.,max(0.,f)))+V.UP*(p.arch*sin(pi*f))
        knot(n,f>=0. and f<1. and at,size*smooth(((at-eye).length-.36)/1.74),t)
    end
    dot(p.head,u,.193)
    for k,n in ipairs(p.trails) do dot(n,u-.052*k,.146-.019*k) end
    if u>=1. and not p.rang then
        if g.sound then g.sound:emit("spring",to,.32,1.44) end
        g.fx:burst(to.y<0 and "Sounding" or "Splice",to,.24)
        p.rang=true
    end
    if u>=1.27 then p.start,p.rang=nil,nil end
end

-- Show an open, empty ferrule on the saddle. When each sail is released
-- light its matching tip, so the player can read it while still riding.
function W:rig(g,b,t)
    local step=g.journey.step
    if step>5 and self.last and self.last>5 then return end
    self.last=step
    local bones=g.herd[1].bone
    for i=1,2 do
        local side=i==1 and -1 or 1
        local saddle=bones.Saddle
        local foot=saddle:LocalToWorld(V(.39*side,-.17,-.53))
        local lip=saddle:LocalToWorld(V(.48*side,.116,-.47))
        L.span(self.notches[i],step<=5 and foot,lip,.029)
        L.span(self.tines[i],step<=5 and lip,lip+saddle.worldRight*side*.135,.045)
        local pin=bones[i==1 and "PinnaL" or "PinnaR"]
        local at=pin:LocalToWorld(g.herd[1].spec.sailTip(side))
        local active=step==5 and b.lit["gate"..i]
        knot(self.sails[i],active and at,.113+.024*sin(t*9.),t)
    end
    for k,node in ipairs(self.plumes) do
        local u=((t*.66-.057*k)%1.)
        local from=b.byId.wind.at
        local to=bones.Saddle.worldPosition
        local size=(.084-k*.012)*sin(pi*u)
        knot(node,step<=2 and from:Lerp(to,u),size,t)
    end
end

function W:pressure(g,b,t)
    local v,p,j=g.pressure,g.player,g.journey
    local live=j.step==12 and v.count==0 and (p:point()-v.valves[1].center).length<34.
    for i=1,2 do
        local lamp=b.byId["valve"..i]
        local source=live and v.valves[1].center+V.UP*.93 or V.ZERO
        local first=i==v.lead-1
        local lit=b.lit[lamp.id]
        local u=(t*.74)%1.
        local dest=lamp.at-V.UP*.49
        L.span(self.mill[i],live and source,dest,.061)
        L.span(self.lines[i],live and lit and source,dest,.072)
        local wanted=live and b.next==lamp and not lit
        local from=lit and dest or source
        local to=lit and source or dest
        knot(self.fuses[i],(wanted or (live and lit)) and from:Lerp(to,u),
            (lit and .1 or first and .188 or .166)*sin(pi*u),t)
    end
end

function W:guide(g,b,eye,t)
    local target=b.focus
    local visible=target and not b.lit[target.id] and target.visible and not g.duel.active
    for k,n in ipairs(self.eyes) do
        if not visible then n.enabled=false
        else
            local u=(t*1.2+k*.1667)%1.
            local a=k*2.4+u*1.6
            local radius=(.98-.8*u)*(1.-.43*b.charge)
            local rot=target.bearing.worldRotation
            local at=target.at+rot*V(cos(a)*radius,sin(a)*radius,.106)*target.size
            knot(n,at,target.size*(.04+.029*b.charge)*sin(pi*u),t)
        end
    end
end

function W:update(g,b)
    local t,j=b.clock,g.journey
    local eye=g.orbit.camera.node.worldPosition
    self:rig(g,b,t)
    self:pressure(g,b,t)
    self:guide(g,b,eye,t)
    for _,p in ipairs(self.train) do
        if p.start then movePulse(p,g,t,eye) end
    end
    -- A miniature route grows across the front of the sunken map. Leave
    -- the centre free for the swimmer's hand when the key is collected.
    if j.step~=9 and not j.up and not self.mapActive then return end
    self.mapActive=j.step==9 or j.up
    local sceneMap=j.step==9 and b.chartTime
    local age=sceneMap and t-b.chartTime or 0.
    local wave=age*12.
    local origin=j.seed.worldPosition
    for i,bead in ipairs(self.cabinet) do
        if sceneMap and wave>i-1 then
            local u=(i-1)/16.
            local at=origin+V(7.48*(u-.5),.82-1.55*self.track[i]+.29*sin(pi*u),-.38-.83*sin(u*pi))
            local size=(.084+.059*sin(t*3.1-i*.36)^2)*smooth(((at-eye).length-.7)/2.)
            knot(bead,at,size,t)
        else bead.enabled=false end
    end
    -- After the arrow arrives, a second wave runs at water level. The
    -- tenders follow it. No decorative bead counts as a 101st lighthouse.
    local night=j.up and b.ignited
    local since=night and g.network.network or -1.
    for i,n in ipairs(self.arc) do
        local phase=since-.18*(i-1)
        if phase>0 and phase<8. then
            local p=self.channel[i]+V.UP*(1.35+.29*sin(4.*t+i))
            local distance=(eye-p).length
            local size=(2.26+1.76*(1.-smooth(phase/1.07)))*smooth((8.-phase)*.55)
            n.enabled=distance>.3 and size>.005
            if n.enabled then
                n:SetWorldTransform(p,Q(V.UP,(eye-p):Normalized()),size*min(2.,max(1.,distance/88.)))
            end
        else n.enabled=false end
    end
    if night and since>0 then
        local note=min(4,1+math.floor(since/.9))
        if self.lastChime<note then
            self.lastChime=note
            if g.sound then g.sound:emit("spring",nil,.22,({.78,.98,1.17,1.56})[note]) end
        end
    end
end
return W
