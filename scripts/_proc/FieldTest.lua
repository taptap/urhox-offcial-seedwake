-- Repeatable input passes. The game receives the same actions and collision as a live session.
local Command=require "Game.Command"
---@class FieldTest
---@field name string
---@field last number
---@field time number
---@field recalled boolean
---@field reefOrigin Vector3|nil
---@field guard HoneyPuffer|nil
---@field station integer|nil
---@field report any
---@field archer JourneyTest|nil
---@field recalledAt number|nil
local F={}
F.__index=F

function F.new(name,report)
    return setmetatable({name=name,last=-1.,time=-.32,recalled=false,report=report},F)
end

function F:cross(mark)
    return self.time>=mark and self.last<mark
end

local function turn(g,c,target,dt)
    local d=target-g.player:point() --[[@as Vector3]]
    local angle=math.deg(math.atan(d.x,d.z))
    local delta=(angle-g.orbit.yaw+180)%360-180
    c.dx=math.min(1.,dt*7.61)*delta/.134
    if math.abs(delta)<53 then c.z=1. end
end

-- Restore only the inventory from the previous chapters. The local
-- objective, including arrow flight and lamp order, stays in the game.
local function enter(g,step)
    local bow,j=g.signals,g.journey
    bow.armed=true
    bow.bow:SetDeepEnabled(false)
    if step>=12 then
        j.key=true
        j.seed.enabled=false
        g.duel.stem=true
    end
    j:stage(g,step)
end

function F:shoot(g,c,dt)
    local target=g.signals:target(g)
    if not target then return end
    self.archer=self.archer or require("_proc.JourneyTest").new("express",self.report,require("Game.Options").proof)
    self.archer:shoot(g,c,dt,target,0)
end

---@param g ArkSession
function F:read(g,dt)
    local c=Command.neutral()
    local p=g.player
    if not p.active then return c end
    local name=self.name
    self.last=self.time
    self.time=self.time+dt
    local t=self.time
    if t<0 then return c end
    local q=p:point() --[[@as Vector3]]
    if name=="reef" or name=="archive" or name=="kiln" then
        -- These three isolated timing stations enter the local objective to avoid the
        -- prologue's path recovery. End-to-end performance always uses JourneyTest.
        if self:cross(0.) then
            g.journey:stage(g,name=="reef" and 7 or name=="archive" and 8 or 12,true)
        end
    elseif name=="walk" then
        if t<10 then c.z=1. end
        c.crouch=self:cross(.84) or self:cross(2.04)
        c.burst=self:cross(3.14) or self:cross(9.1)
        c.boost=(t>=3.14 and t<6.51) or (t>=9.1 and t<9.2)
        if t>=3.14 and t<9.1 then assert(p.slide==0,"Holding Shift triggered a slide") end
        if self:cross(9.5) then assert(p.slide>0,"Tapping Shift did not start a slide") end
        c.jump=self:cross(5.34)
        c.aim=t>6.94 and t<8.
        c.scan=self:cross(8.08)
    elseif name=="chester" or name=="pacer" then
        local ferry=g.herd[1].node.worldPosition
        if g.journey.step==1 then
            turn(g,c,Vector3(-32,0,-233),dt)
        elseif g.journey.step==2 then
            if not g.signals.armed then turn(g,c,g.signals.rack,dt)
            else self:shoot(g,c,dt) end
        elseif not p.riding and g.journey.step==3 then
            turn(g,c,ferry,dt)
            c.use=g.adjacent<3.1
        elseif g.journey.step==5 and name=="pacer" then
            if q.z< -49 then turn(g,c,Vector3(-26,12,-46),dt)
            else self:shoot(g,c,dt) end
        elseif q.z< -47 then
            local z=math.min(-44,q.z+17.5)
            local x=-26-(z< -150 and 5.1*math.sin((z+124)*.046) or 0)
            turn(g,c,Vector3(x,0,z),dt)
            c.boost=true
        elseif name=="pacer" and g.journey.step==6 and p.riding then c.use=true end
        if self:cross(math.floor(t)) then
            self.report(string.format("VH/MOOR ride=%s wind=%.2f near=%.2f xyz=%s",tostring(p.riding),
                g.pressure.wind,g.adjacent,ferry:ToString()))
        end
    elseif name=="gate" then
        if self:cross(0.) then
            -- The bridge checkpoint follows the first ride. Without ownership
            -- the coastal patrol takes the mount back to the meadow on reset.
            g.watchers[1].owned=true
            enter(g,5)
            c.reset=true
        elseif g.journey.step==5 then
            assert(t<18,"Gate lights not reached")
            if p.riding then
                if q.z< -49 then turn(g,c,Vector3(-26,12,-46),dt)
                else self:shoot(g,c,dt) end
            elseif g.adjacent<3.1 then c.use=true
            else turn(g,c,g.herd[1].node.worldPosition,dt) end
        elseif g.journey.step==6 and g.journey.timer>2.24 then
            assert(g.signals:countPair("gate")==2)
            assert(g.damage.opened and p.riding and not g.pressure.wakes[1].enabled)
            self.report("VH/BRIDGE finished=true")
            g.exiting=true
        end
    elseif name=="brakes" then
        -- Restore only the entrance to the foundry. Drive the normal
        -- pressure controls, all nine actions and the complete departure.
        local opts=require "Game.Options"
        local j,d=g.journey,g.duel
        assert(t<187.,"Keeper could not reach the next pad")
        if self:cross(0.) then
            local east=opts.order=="east"
            g.dial.first=east and 2 or 1
            g.dial.received[1],g.dial.received[2]=true,true
            enter(g,12)
            self.encounter=require("_proc.JourneyTest").new(east and "express" or "tour",self.report,opts.proof)
            self.closest,self.samples=math.huge,0
            c.reset=true
        elseif j.step==12 then
            if d.active and d.mode=="cross" and d.phase==2 and d.link==2 then
                local r=g.herd[3].node.worldPosition
                local gap=math.sqrt((r.x-q.x)^2+(r.z-q.z)^2)
                if d.time>.25 then
                    self.closest=math.min(self.closest,gap)
                    self.samples=self.samples+1
                end
                if d.time>.14 then self.encounter:proof(930+math.floor(d.time*5.)) end
            end
            return self.encounter:read(g,dt)
        elseif j.step==13 then
            if j.timer<1.71 then
                if self.encounter.reader then
                    self.encounter.clock=self.encounter.clock+dt
                    self.encounter:record(g)
                end
            else
                assert(d.cleared and d.waves==8 and g.pressure.count==3 and g.herd[3].damage==0)
                assert(self.samples>0 and self.closest>4.02,"Keeper crossed the player")
                self.report(("VH/CLEARANCE first=%d gap=%.3f samples=%d hp=%.0f"):format(
                    g.dial.first,self.closest,self.samples,g.hp))
                g.exiting=true
            end
        end
    elseif name=="clash" or name=="echoreset" then
        local pump=g.pressure
        assert(t<18,"Pressure test stalled: "..name)
        if self:cross(0.) then
            enter(g,12)
            c.reset=true
        elseif self.recalledAt then
            if t-self.recalledAt>1.7 then
                assert(g.hp==100 and pump.count==0 and pump.pending==0 and g.watchers[3].winding==0 and q.z<179)
                assert(pump.valves[1].lift<.01 and not pump.wakes[1].enabled)
                assert(g.signals:countPair("valve")==2 and p.walk.onGround)
                self.report("VH/SURVIVAL returned floor=true")
                g.exiting=true
            end
        elseif pump.pending>0 then
            assert(pump.pending==1 and g.signals:countPair("valve")==2)
            if name=="echoreset" then
                self.recalledAt,c.reset=t,true
            elseif not pump:outside(q) then
                turn(g,c,pump.valves[1].center,dt)
                c.z=-1.
            end
        elseif pump.count==0 then
            local center=pump.valves[1].center
            if (center-q).length>3.38 then turn(g,c,center,dt)
            else self:shoot(g,c,dt) end
        else
            assert(name=="clash" and pump.count==1 and g.herd[3].damage==0 and pump.valves[1].indicator.enabled)
            self.report("VH/PRESSURE intact=true")
            g.exiting=true
        end
    elseif name=="echo" or name=="uplink" then
        local j=g.journey
        local signal=require("Game.Options").score
        if self:cross(.175) then
            -- The local shot can start with a trained crew. Use -vh-melody
            -- on the tour for validation through real pickups and controls.
            if signal then
                assert(signal=="early" or signal=="during")
                g.song.progress,g.song.completed={9,9,9},3
            end
            j.coreReady=name=="uplink"
            enter(g,j.coreReady and 14 or 13)
            c.reset=true
        elseif j.step==13 then
            if j.interactive then c.use=true else turn(g,c,j.core,dt) end
        elseif j.step==14 and j.timer>1.79 then
            turn(g,c,j.lift,dt)
        elseif j.step==15 and j.timer>13.5 then
            self:shoot(g,c,dt)
            if g.homeward.overChannel then
                local age=g.network.network
                if age>.92 then self.archer:proof(810) end
                if age>1.89 then self.archer:proof(813) end
                if age>2.74 then self.archer:proof(811) end
                if age>3.7 then self.archer:proof(814) end
                if age>4.63 then self.archer:proof(812) end
                if age>5.54 then self.archer:proof(815) end
            end
        elseif j.step==16 and j.timer>3.4 then
            local h=g.homeward
            if signal and not j.reply then
                assert(t<41.,"Fleet cue missing")
                if signal=="early" and j.timer>6.25 or signal=="during" and h.filming and j.timer>10.4 then
                    c.use=true
                end
                return c
            end
            if signal then
                local elapsed=j.timer-j.reply
                if elapsed<g.song:replyLength() then
                    assert(not h.filming,"The fleet cut a light drawing short")
                    if elapsed>1.12 then self.archer:proof(896) end
                    if elapsed>2.02 then self.archer:proof(897) end
                    if elapsed>2.84 then self.archer:proof(899) end
                    if elapsed>3.52 then self.archer:proof(898) end
                    if elapsed>4.9 then self.archer:proof(900) end
                    if elapsed>2.83 and elapsed<3.42 then
                        for _,row in ipairs(g.song.ribbons) do
                            for _,node in ipairs(row) do
                                assert(node.enabled)
                                local xy=g.orbit.camera:WorldToScreenPoint(node.worldPosition)
                                assert(xy.x>.01 and xy.x<.99 and xy.y>.01 and xy.y<.99,"Figure left the view")
                            end
                        end
                        self.allVisible=true
                    end
                end
                if h.filming and elapsed>g.song:replyLength() then self.shipBack=true end
                if not h.called or h.filming then
                    assert(t<54.,"Fleet did not return")
                    return c
                end
                assert(self.allVisible and self.shipBack)
                for _,row in ipairs(g.song.ribbons) do
                    for _,node in ipairs(row) do assert(not node.enabled) end
                end
                self.report("VH/TOWER score="..signal.." allVisible=true shipBack=true")
            end
            assert(g.signals.lit.home and j.coreReady and g.network.count==100)
            self.report("VH/TOWER "..name.." beacons=100")
            g.exiting=true
        end
        assert(t<55,"Lift test stalled: "..name)
    elseif name=="pasture" then
        -- The mount cannot graze while tethered. Stage four is the free
        -- meadow after release, before ownership, with no mounted input.
        if self:cross(0.) then
            g.journey:stage(g,4,true)
            p.checkpoint=g.journey.initial
        end
        -- Crossing the hill must not strand the grazer at the third patch.
        local w=g.watchers[1]
        local a=w.animal
        if w.event=="trim" or w.event=="graze" then
            local expected=(self.station or 0)%#w.route+1
            assert(w.cursor==expected and a.weight>.9,"Skipped grazing station")
            self.station=(self.station or 0)+1
            if self.station==#w.route+1 then
                p:reset(a.node.worldPosition+Vector3(0,.5,-3.5))
            end
        end
        if self.station==#w.route+1 and not self.recalled and a.listen>.7 then
            assert(a.weight==0 and a.alert==0,"Grazer failed to pause and listen")
            self.recalled=true
            p:reset()
        elseif self.station==#w.route+2 then
            assert(self.recalled,"Grazer ignored the visitor")
            g.journey:again(g)
            assert(not w.path and w.cursor==1 and a.activity=="" and a.weight==0,"Stale routine after restart")
            self.report("VH/PASTURE loop=true interrupted=true resumed=true reset=true")
            g.exiting=true
        end
        assert(t<50,"Grazer did not return to the ridge")
    elseif name=="shoal" then
        -- Stay between several fish in the return passage, outside the ray's patrol.
        if self:cross(0.) then
            g.journey:stage(g,7,true)
            p:reset(Vector3(-23.39,-9.45,111.61))
        elseif self:cross(.78) then
            local open=0
            for _,fish in ipairs(g.puffers.fish) do
                if fish.mesh.instanceCustomData.y>.5 then open=open+1 end
            end
            assert(open==1 and g.hp==100,"Expected one warning before the pressure front")
            self.guard=assert(g.puffers.active)
        elseif self:cross(1.56) then
            assert(g.hp==98 and g.bruise==0 and p.stagger==0,"Stacked or missing graze")
            c.scan=true
        elseif self:cross(6.24) then
            assert(g.hp==98,"Flower call did not protect the swimmer")
        elseif self:cross(8.53) then
            assert(g.hp==96,"Shoal did not resume after the call")
            self.report("VH/SHOAL calmed=true resumed=true hp="..g.hp)
        elseif t>8.53 then
            -- Back away and watch the same sentry finish a trip without chasing us.
            if q.z>106. then c.z=-1. end
            local fish=assert(self.guard)
            local offset=fish.node.position-fish.home
            if fish.stop==1 and offset.y<-.19 then self.station=1
            elseif self.station==1 and fish.stop==2 and offset.y>.4 then self.station=2
            elseif self.station==2 and offset.length<.06 and fish.stop==0 then
                -- Health regenerates during the trip. Any new hit resets the safety timer.
                assert(g.journey.survive>=t-8.53 and not g.puffers.active,"Swimmer was not clear of the reef")
                self.report("VH/FORAGE fed=true surveyed=true home="..fish.node.name.." hp="..g.hp)
                g.exiting=true
            end
            assert(t<40,"Sentry did not finish foraging and return to its berth")
        end
        for _,fish in ipairs(g.puffers.fish) do
            assert((fish.node.position-fish.home).length<1.53,"Puffer left its reef")
        end
        local shoal=g.puffers
        if shoal.active then
            self.reefOrigin=self.reefOrigin or shoal.active.node.position
            assert((shoal.active.node.position-self.reefOrigin).length<.001 and
                (shoal.wave.node.position-self.reefOrigin).length<.001 and
                (shoal.boundary.node.position-self.reefOrigin).length<.001,"Warning moved during charge")
        else self.reefOrigin=nil end
    elseif name=="lantern" then
        if self:cross(.151) then
            g.journey:stage(g,7)
            p:reset() -- Enter at the dive checkpoint, on the sea side of the closed gate.
        end
        local a=g.herd[2].node.worldPosition
        turn(g,c,a,dt)
        c.up=q.y<a.y-1.41
        c.boost=q.y>a.y-.87
        if g.watchers[2].event=="strike" and g.bruise>0 and g.hp<100 then
            self.report("VH/PURSUIT hp="..g.hp)
            g.exiting=true
        end
    elseif name=="resonate" or name=="unplug" then
        if self:cross(.141) then g.journey:stage(g,7) end
        c.use=self:cross(.533) or (name=="unplug" and self:cross(2.738))
        if name=="unplug" then
            c.menu=self:cross(1.91)
            c.inspect=self:cross(3.77) or self:cross(5.16)
            c.scan=self:cross(5.89)
        end
    elseif name=="flash" then
        c.scan=self:cross(.25)
    elseif name=="exit" then
        if t>3.87 then g.exiting=true end
    elseif name=="inspect" then
        c.inspect=self:cross(.8)
    elseif name=="studio" or name=="pause" or name=="record" or name=="journal" then
        if name=="pause" then c.menu=self:cross(.32)
        else require("_proc.SurveyTest").run(self,g,c) end
    elseif name=="hike" or name=="seal" then
        c.z=1. c.boost=true
    elseif name=="wake" then
        if self:cross(0.) then g.journey:stage(g,7,true) end
        -- Hold the swimmer in full view during an arc across the flooded court,
        -- dive and break the surface again. Also exercises the expiry of old trails.
        if t>3.1 and t<10.16 then c.dx=-dt*15.62/.134 end
        c.z=t<12.63 and 1. or 0.
        c.boost=t>10.1 and t<11.91
        c.up=t<.43 or t>12.62
    elseif name=="dive" or name=="estuary" then
        c.z=1.
        c.jump=self:cross(.53)
        c.boost=p.submerged and q.y> -8.9 and q.z<134
        c.up=p.submerged and q.z>146
    end
    return c
end
return F
