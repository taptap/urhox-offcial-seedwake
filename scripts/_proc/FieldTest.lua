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

-- Use the normal acquisition route on the meadow. The other entries
-- restore an area checkpoint, then supply the same right/left mouse input.
function F:freeAim(g,c,dt)
    local opts=require "Game.Options"
    local area=opts.area or "meadow"
    local j,p,b=g.journey,g.player,g.signals
    local t=self.time
    assert(t<55.,"Aim test did not finish: "..area)
    self.archer=self.archer or require("_proc.JourneyTest").new("express",self.report,opts.proof)
    local shot=self.archer
    if not self.testAt then
        if area=="meadow" then
            if t<.89 then
                c.aim,c.fire=true,t<.61
                assert(not b.armed and not b.drawing and b.flight.shots==0)
                assert(b.bow.parent==b.stand and b.bow.enabled and not b.kit.case.enabled)
                return
            end
            if j.step==1 then turn(g,c,Vector3(-32.4,0,-233),dt) return end
            if not b.armed then turn(g,c,b.rack,dt) return end
            if j.step==2 then self:shoot(g,c,dt) return end
            if j.timer<.91 then return end
            assert(j.step==3 and b.lit.wind and b.flight.shots==1)
            assert(b.bow.parent==b.kit.root and b.kit.case.enabled and not g.fx.tip:GetChild("Flight").enabled)
        elseif self:cross(0.) then
            if area=="dive" then enter(g,7)
            elseif area=="valve" then enter(g,12)
            elseif area=="summit" then
                enter(g,14)
                j.coreReady=true
                p.checkpoint=j.lift
            else error("Unknown range") end
            c.reset=true
            return
        elseif area=="summit" then
            if j.step==14 then turn(g,c,j.lift,dt) return end
            if j.step==15 then
                if j.timer>13.5 then self:shoot(g,c,dt) end
                return
            end
            if j.timer<.6 then return end
            assert(j.step==16 and b.ignited and g.network.count==100)
        elseif t<1.04 then return end
        self.testAt=t
        self.initial={step=j.step,lamps=b.required+b.optional,casts=b.flight.shots,hits=b.flight.hits}
    end
    local start=self.initial
    local age=t-self.testAt
    local target=area=="meadow" and 61. or area=="summit" and 161. or area=="valve" and 54. or -21.
    local pitch=area=="valve" and 17. or area=="summit" and -6. or 6.5
    c.aim=age<3.2
    c.dx=((target-g.orbit.yaw+180.)%360.-180.)*math.min(1.,dt*8.)/.077
    c.dy=(pitch-g.orbit.pitch)*math.min(1.,dt*8.)/.077
    c.z=(age>.25 and age<1.04) and 1. or 0.
    c.fire=age>1.17 and age<2.46
    c.press=c.fire and not b.down
    c.jump=area=="meadow" and self:cross(self.testAt+2.12)
    if shot.reader then shot.clock=age shot:capture(area) end
    if age>.72 and age<3.18 then
        assert(b.sighted and b.drawing and g.hero.showing and not b.focus,"Free sight: "..area)
        if area~="valve" then assert(not b.next) end
        if age<1.04 then
            assert(not b.down and b.flight.shots==start.casts)
            if area=="dive" then assert(p.submerged and p.mode=="aquatic")
            elseif area=="valve" then assert((p:point()-g.pressure.valves[1].center).length>5.) end
            shot:proof(2001)
        end
        if b.down and b.fullAge and b.fullAge>.075 then
            assert(g.hero.lens:GetChild("Ray").enabled)
            if p.jumping and g.hero.state=="Leap" and age>2.34 then self.air=true shot:proof(2004) end
            shot:proof(2002)
        end
        if b.flight.pending then
            if area=="meadow" then assert(p.jumping or self.airborne) self.airborne=true end
            shot:proof(2003)
        end
        if b.hitTime>0. and b.hitTime<.14 then shot:proof(2005) end
        if age>3. then
            assert(not b.down and b.loose==0. and b.flight.shots==start.casts+1)
            shot:proof(2006)
        end
    end
    if age>3.87 then
        assert(not b.drawing and not g.hero.showing and not b.flight.pending and not b.snap)
        assert(j.step==start.step and start.lamps==b.required+b.optional and b.flight.hits==start.hits)
        assert(area~="meadow" or self.air and self.airborne)
        self.report(("VH/FREE area=%s step=%d shots=%d lamps=%d jump=%s"):format(
            area,j.step,b.flight.shots-start.casts,start.lamps,tostring(self.air or false)))
        shot:proof(2007)
        g.exiting=true
    end
end

-- Follow the flower path in the opposite order: scan and collect before
-- taking the bow, revisit after R, then shoot the still-unlit guide.
function F:retrace(g,c,dt)
    local p,f,k=g.player,g.flowers,g.keeps
    local q,t=p:point(),self.time
    local item
    for _,a in ipairs(k.items) do
        if a.kind=="memory" and a.index==3 then item=a break end
    end
    local flower=f.flower[1].worldPosition
    local photo=self.archer
    local function look(point,yaw,pitch)
        local v=point-q
        local target=math.deg(math.atan(v.x,v.z))+(yaw or 0.)
        c.dx=math.min(1.,dt*8.)*((target-g.orbit.yaw+180)%360-180)/.134
        c.dy=math.min(1.,dt*8.)*((pitch or 7.)-g.orbit.pitch)/.134
    end
    local function gap(point)
        return math.sqrt((point.x-q.x)^2+(point.z-q.z)^2)
    end
    local press=require("_proc.SurveyTest").press
    if photo.reader and not g.suspended then
        photo.clock=t
        if not self.album and gap(item.at)<6. then photo:capture("keepsake")
        elseif self.arrived and (not self.picked or t-self.picked<4.36) then photo:capture("harvest")
        elseif self.recalled and not self.visited and gap(item.at)<6. then photo:capture("return") end
    end
    assert(t<99.,"Harvest return failed")
    if not k.seen.memory[3] then
        turn(g,c,item.at,dt)
    elseif not self.album then
        self.found=self.found or t
        local age=t-self.found
        local function hit(x) return self:cross(self.found+x) end
        if hit(1.23) then photo:proof(1601) c.menu=true
        elseif hit(2.12) then
            assert(g.visor.menu and not p.physics.updateEnabled)
            assert(require("urhox-libs/UI").FindById("collection-2"):IsVisible())
            photo:proof(1602)
        elseif age>2.39 then c.menu=true self.album=true end
    elseif not f.saved[1] then
        if gap(flower)>5.9 or self.awake and t-self.awake>1.36 then turn(g,c,flower,dt)
        else
            look(flower,-14.,8.)
            if not f.pollinated[1] then
                self.arrived=self.arrived or t
                if self:cross(self.arrived+.65) then photo:proof(1603) c.scan=true end
            else
                self.awake=self.awake or t
                if t-self.awake>1.18 then photo:proof(1604) end
            end
        end
    elseif not self.recalled then
        self.picked=self.picked or t
        local age=t-self.picked
        local function hit(x) return self:cross(self.picked+x) end
        assert(f.count==1 and not f:available(1,g.journey.step) and not g.signals.lit.flower1)
        if age<4.5 then
            look(flower,-25.,10.)
            if age>.52 then photo:proof(1605) end
            if age>1.78 then photo:proof(1606) end
            if age>4.1 then
                assert(f.gathered[1]==1. and f.lamps[1].brightness==0.)
                assert(f.index~=1 and f.pin~=1)
                photo:proof(1607)
            end
        elseif hit(4.56) then c.menu=true
        elseif hit(4.96) then press("index-1")
        elseif hit(5.17) then press("journal-1")
        elseif hit(5.94) then
            assert(not require("urhox-libs/UI").FindById("guide"):IsVisible())
            photo:proof(1608)
            press("index-4")
        elseif hit(6.29) then press("collection-1")
        elseif hit(6.98) then photo:proof(1609) press("collection-4")
        elseif hit(7.72) then photo:proof(1610) c.menu=true
        elseif age>8.12 then c.reset=true self.recalled=true end
    elseif not self.visited then
        assert(k.seen.memory[3] and f.saved[1] and not item.node.enabled)
        if gap(item.at)>4.34 then turn(g,c,item.at,dt)
        elseif not self.stopped then
            self.returned=self.returned or t
            look(item.at,-19.,7.)
            if t-self.returned>1.2 then
                assert(item.clasp.enabled)
                photo:proof(1611)
                self.stopped=true
            end
        elseif gap(item.at)>1.15 then turn(g,c,item.at,dt)
        else
            assert(k.count.memory==1 and not k.notices[1] and not item.node.enabled)
            self.visited=true
            self.report("VH/RETRACE memory=1 flower=1 duplicate=false")
        end
    elseif g.journey.step==1 then turn(g,c,Vector3(-32.4,0,-233),dt)
    elseif not g.signals.armed then turn(g,c,g.signals.rack,dt)
    elseif gap(flower)>11.8 then turn(g,c,flower,dt)
    elseif not g.signals.lit.flower1 then
        photo:shoot(g,c,dt,g.signals.byId.flower1,1612)
    else
        self.litAt=self.litAt or t
        local age=t-self.litAt
        assert(f.saved[1] and f.count==1 and f.gathered[1]==1. and g.signals.optional==1)
        if self:cross(self.litAt+.8) then photo:proof(1613) c.menu=true
        elseif self:cross(self.litAt+1.22) then press("index-4")
        elseif self:cross(self.litAt+1.58) then press("collection-4")
        elseif age>2.3 then
            photo:proof(1614)
            self.report("VH/RETRACE guide=1 flower=1 unchanged=true")
            g.exiting=true
        end
    end
end

-- Art review: no HUD layer. Restore only the approach to each district,
-- then walk or swim into the real trigger. No pickup flags are written.
function F:heirloom(g,c,dt)
    local V,p=Vector3,g.player
    local opts=require "Game.Options"
    if not self.relic then
        assert(not g.visor,"Use the relic route without -vh-hud")
        self.relic=tonumber(opts.relic) or tonumber(opts.from) or 3
        self.archer=require("_proc.JourneyTest").new("express",self.report,opts.proof)
    end
    local i,t=self.relic,self.time
    if self.newJourney then
        if t-self.newJourney>.6 then
            self.archer:proof(self.leftIntro and 1871 or 1870)
            assert(g.keeps.count.memory==0 and g.journey.step==1)
            if require("_proc.TourTest").checkHarvest(self,g,true,c) then
                self.relic,self.start,self.newJourney=3,nil,nil
            end
        end
        return
    end
    local function snap(k) self.archer:proof(self.leftIntro and 1880+k or 1800+10*i+k) end
    if not self.start then
        self.start=t
        self.held,self.found=nil,nil
        if i==5 then
            g.weather:choose("dive",true)
            enter(g,10)
            p:reset()
        elseif i==6 then
            enter(g,12)
            g.pressure.count=3
            for _,valve in ipairs(g.pressure.valves) do valve.opened=true end
            g.duel.cleared=true
            g.journey:stage(g,13)
            p:reset(V(-26.,2.22,190.))
        end
        return
    end
    local item
    for _,a in ipairs(g.keeps.items) do
        if a.kind=="memory" and a.index==i then item=a break end
    end
    local q=p:point()
    local point=item.at
    if i<5 and point.y==0 then assert(t-self.start<15.) return end
    local d=point-q
    local gap=math.sqrt(d.x*d.x+d.z*d.z)
    local near=self.held and not self.found and t-self.held<1.68
    local yaw=math.deg(math.atan(d.x,d.z))
    local pitch=math.deg(math.atan(q.y+1.41-point.y-.38,math.max(2.,gap)))
    if not self.found then
        local aim=t-self.start<1.54 and -8. or near and -14. or 0.
        local delta=(yaw+aim-g.orbit.yaw+180)%360-180
        c.dx=math.min(dt*8.,1.)*delta/.134
        c.dy=math.min(dt*8.,1.)*(pitch-g.orbit.pitch)/.134
        if t-self.start>1.17 then snap(0) end
        if t-self.start>1.57 then
            if gap<4.4 and not self.held then self.held=t end
            if not near and math.abs(delta)<31 then c.z=1. end
            if near and t-self.held>1.24 then snap(1) end
            if i==5 then
                c.up=d.y>1.28
                c.boost=d.y<.57
            end
        end
    end
    if self.archer.reader and (self.held or (t-self.start>1. and t-self.start<2.)) then
        self.archer.clock=t
        self.archer:capture(self.leftIntro and "recollected" or "relic"..i)
    end
    if g.keeps.seen.memory[i] then
        c.z=0.
        self.found=self.found or t
        local elapsed=t-self.found
        assert(not item.beam.enabled)
        if elapsed>.27 then snap(2) end
        if elapsed>.61 then snap(3) end
        if elapsed>1.62 then
            assert(not item.node.enabled)
            snap(4)
            self.report(("VH/RELIC noHUD=true item=%d taken=true"):format(i))
            if self.leftIntro then
                assert(i==3 and g.keeps.count.memory==1)
                self.report("VH/RECOLLECT memory=3 count=1")
                g.exiting=true
            elseif i==6 or opts.relic then
                if opts.replay then
                    self.newJourney=t
                    g.journey:again(g)
                else g.exiting=true end
            else self.relic,self.start=i+1,nil end
        end
    end
    if self.start then assert(t-self.start<25.,"Unreachable heirloom "..i) end
end

-- Optional front view of the real deployment and counter. Restore the
-- gameplay view before the next input, target query and camera collision.
local function equipmentProfile(self,g)
    local V=Vector3
    local cam,actor=g.orbit.camera,g.hero.actor
    local node=cam.node
    self.eye,self.q,self.fov=node.worldPosition,node.worldRotation,cam.fov
    if self.name=="slots" then
        node.worldPosition=actor:LocalToWorld(V(self.angle,1.39,2.98))
        node:LookAt(actor:LocalToWorld(V(.0,1.02,.11)))
        cam.fov=40.
        return
    end
    local back=g.hero.carry.lift==0. and not g.hero.showing
    local pos=back and V(-.82,1.56,-2.09) or V(self.angle,1.57,2.64)
    node.worldPosition=actor:LocalToWorld(pos)
    node:LookAt(actor:LocalToWorld(back and V(.02,1.12,-.14) or V(.086,1.08,.34)))
    cam.fov=38.
end

-- Sample the last completed pose before this frame's input or checkpoint
-- changes it. The bow on its rack and the parasol in its cabinet are props.
local function sampleSlots(self,g)
    local b,h,slot=g.signals,g.hero,g.duel.slot
    local kit,w=h.carry,h.carry.weapon
    local bow=b.bow.parent~=b.stand and b.bow.enabled
    local sword=kit.view~="case" and w.node.enabled
    local count=(bow and 1 or 0)+(sword and 1 or 0)
    local shown=bow and 1 or sword and 2 or 0
    local bowOut=h.showing or (h.bowCarry or 0.)>0. or h.draw>.001
    local grip=bowOut and 1 or kit.lift>0. and 2 or 0
    local v=self.visibility or {frames=0,peak=0,returning=0,grip=0}
    local fault
    if count>1 then fault="two visible sets"
    elseif bow~=b.kit.case.enabled or (b.kit.arrow.enabled and not bow) then fault="bow/quiver mismatch"
    elseif w.handle.enabled~=w.node.enabled or w.sail.node.enabled~=w.node.enabled or
        w.rail.enabled~=w.node.enabled or w.pendant.enabled~=w.node.enabled or
        (w.spray.node.enabled and not w.node.enabled) then fault="partial parasol"
    elseif (bow and (not b.armed or b.bow.parent~=b.kit.root)) or (sword and not g.journey.key) then fault="unowned gear"
    elseif bowOut and kit.lift>0. then fault="two grips"
    elseif grip~=0 and shown~=grip then fault="swapped before docking"
    -- A slot can change before the old grip returns. Allow its final
    -- docked sample, but not a second idle frame with the wrong set.
    elseif grip==0 and shown~=slot and (v.grip==0 or v.grip==slot) then fault="wrong stored set" end
    if fault then
        error(("VH/VIS %s t=%.3f slot=%d bow=%s case=%s sword=%s carry=%.3f lift=%.3f"):format(
            fault,self.time,slot,tostring(bow),tostring(b.kit.case.enabled),tostring(sword),h.bowCarry or 0.,kit.lift))
    end
    v.frames,v.peak,v.grip,v.shown=v.frames+1,math.max(v.peak,count),grip,shown
    if shown~=slot then v.returning=v.returning+1 end
    self.visibility=v
end

local function restartSlots(g)
    g.journey:again(g)
    local d,b=g.duel,g.signals
    assert(d.slot==0 and not d.choice and not b.armed and not g.journey.key)
    assert(b.bow.parent==b.stand and not b.kit.case.enabled and not g.hero.carry.weapon.node.enabled)
end

-- Touch the same input edges as the player. A stored weapon still owns
-- its slot, and a single fresh tap must survive the reach for its grip.
local function carry(self,g,c,dt)
    local opts=require "Game.Options"
    local t,j,b,d,h=self.time,g.journey,g.signals,g.duel,g.hero
    local kit,p=h.carry,g.player
    if self:cross(0.) then
        self.archer=require("_proc.JourneyTest").new("express",self.report,opts.playfilm and "" or opts.proof)
        c.weapon,c.fire,c.press=0,true,true
        self.cuts=0
    end
    if self.archer.reader and t>=16. and t<22.27 then
        self.archer.clock=t
        self.archer:capture("carry")
    end
    local function snap(at,n,slot,away)
        if not self:cross(at) then return false end
        self.report(("VH/CARRY %d t=%.3f slot=%d away=%s bow=%.2f lift=%.2f free=%.2f guard=%s shots=%d cuts=%d shown=%d"):format(
            n,t,d.slot,tostring(b.holstered),h.bowCarry,kit.lift,h.freeHand,tostring(kit.blocking),b.flight.shots,self.cuts,self.visibility.shown))
        assert(d.slot==slot and b.holstered==away and self.visibility.shown==slot,"Wrong selection or pose at "..n)
        if away and b.armed then
            assert(not b.drawing and not d.melee and not kit.blocking and not p.fighting)
            assert(h.freeHand==1. and h.bowCarry==0. and kit.lift==0. and not h.showing)
            assert(not b.kit.arrow.enabled)
        end
        self.archer:proof(n)
        return true
    end
    if snap(.42,2700,0,true) then assert(not b.armed and not d.choice) end
    if self:cross(.57) then
        enter(g,3)
        p.checkpoint=Vector3(-27.2,24.5,-224.6)
        c.reset=true
    end
    if self:cross(1.35) then c.weapon=0 end
    if snap(2.,2701,1,true) then c.weapon=2 end
    if self:cross(2.34) then assert(d.slot==1 and d.lockTime>0.) end
    if t>2.06 and t<4.79 then
        local to=g.herd[1].bone.Hull.worldPosition-g.orbit.camera.node.worldPosition
        local rate=math.min(1.,dt*13.6)/.077
        c.dx=((math.deg(math.atan(to.x,to.z))-g.orbit.yaw+180.)%360.-180.)*rate
        c.dy=(math.deg(math.asin(-to:Normalized().y))-g.orbit.pitch)*rate
        c.aim=true
    end
    if snap(3.58,2702,1,false) then assert(b.drawing and g.focus.framed==1 and g.focus.study[1]>0.) end
    if self:cross(4.7) then assert(g.focus.studied[1] and g.focus.count==1) end
    if snap(5.53,2703,1,false) then assert(not j.key and h.bowCarry==1.) end
    -- Look away from the mount before testing the first unaimed arrow.
    if t>6. and t<8.6 then
        c.dx=(46.-g.orbit.yaw)*math.min(1.,dt*7.)/.134
        c.dy=(8.-g.orbit.pitch)*math.min(1.,dt*7.)/.134
    end
    if t>9.42 and t<10.65 then c.z=1 end
    if self:cross(9.67) then assert(not b.holstered) end
    if t>9.67 and b.holstered and not self.restAt then
        self.restAt=t
        self.report(("VH/REST bow after=%.3f"):format(t-4.79))
        assert(t>9.74 and t<9.96)
    end
    if snap(10.46,2704,1,true) then assert(self.restAt and h.speed>.4 and not d.choice) end
    if self:cross(10.72) then c.press=true end
    if snap(11.34,2705,1,false) then assert(b.flight.shots==1) end
    if self:cross(11.81) then c.weapon=0 end
    if snap(12.52,2706,1,true) then assert(b.flight.shots==1) end
    if t>=12.61 and t<14.24 then c.aim,c.fire=true,true end
    if self:cross(12.61) then c.press=true end
    if snap(13.72,2707,1,false) then assert(b.down and b.fullAge) end
    if self:cross(13.85) then c.weapon=0 end
    if snap(14.83,2708,1,true) then
        assert(b.flight.shots==1)
        enter(g,12)
        c.reset=true
    end
    if self:cross(15.15) then c.wheel=-1 end
    if snap(16.38,2709,2,false) then assert(kit.ready) c.weapon=0 end
    if snap(17.54,2710,2,true) then c.press=true self.slashAt=t end
    if kit.cut then
        self.cuts=self.cuts+1
        assert(self.slashAt and self.cuts==1 and kit.ready and kit.motion.name=="Sweep")
        self.report(("VH/REST slash contact=%.3f"):format(t-self.slashAt))
        self.archer:proof(2711)
    end
    -- Cancel a buffered roll follow-up with X. Reopening the shield below
    -- must never spend that click as a second cut or a counter.
    if self:cross(19.06) then c.x,c.burst=1.,true end
    if self.rollTap and not self.rollAway then
        assert(d.combatMove.pendingAttack>0., "Missing roll follow-up before holstering")
        self.rollAway,c.weapon=true,0
    elseif p.roll and p.roll.age>=.45 and not self.rollTap then
        self.rollTap,c.press=true,true
    end
    if snap(20.72,2712,2,true) then
        assert(self.rollAway and self.cuts==1 and d.combatMove.pendingAttack==0.)
        self.guardAt=t
    end
    if t>=20.72 and t<26.66 then c.aim=true end
    if self.guardAt and kit.blocking then
        assert(d.guardLive and d.guarding==0., "The draw consumed the parry window")
        self.report(("VH/REST guard active=%.3f live=%.3f"):format(t-self.guardAt,d.guarding))
        self.guardAt=nil
    end
    if snap(21.95,2713,2,false) then
        assert(kit.blocking and d.guarding>.34 and self.cuts==1)
        self.report("VH/REST rollFollowUpCancelled=true guard=true extraCuts=0")
    end
    if snap(26.38,2714,2,false) then assert(kit.blocking) c.weapon=0 end
    if snap(27.61,2715,2,true) then c.reset=true end
    if snap(28.16,2716,2,true) then c.weapon=0 end
    if snap(29.44,2717,2,false) then assert(kit.ready) end
    if self:cross(33.) then assert(kit.ready and not b.holstered) end
    if t>33. and b.holstered and not self.swordRest then
        self.swordRest=t
        self.report(("VH/REST sword after=%.3f"):format(t-28.16))
        assert(t>33.1 and t<33.35)
    end
    if snap(34.55,2718,2,true) then assert(self.swordRest) c.wheel=1 end
    if snap(35.32,2719,1,false) then assert(h.bowCarry==1.) c.weapon=0 end
    if snap(36.11,2720,1,true) then c.wheel=1 end
    if snap(37.38,2721,2,false) then assert(kit.ready) c.weapon=0 end
    if self:cross(38.58) then
        g.weather:choose("dive",true)
        j:stage(g,10)
        p.checkpoint=Vector3(-26,-9.62,85.)
        d.stem=false
        c.reset=true
    end
    if snap(39.04,2722,2,true) then assert(p.submerged and d.river and not d.stem) end
    if t>=39.04 and t<41.27 then c.aim=true end
    if snap(40.26,2723,2,false) then assert(kit.blocking) end
    if self:cross(41.39) then
        assert(g.focus.studied[1] and d.stem and b.flight.shots==1 and self.cuts==1)
        restartSlots(g)
    end
    if self:cross(41.75) then
        g.watchers[1].owned=true
        enter(g,4)
        p.checkpoint=Vector3(-26.,12.24,-99.)
        c.reset=true
    end
    if snap(42.66,2724,1,true) then assert(p.riding) end
    if t>=42.66 and t<43.74 then c.aim=true end
    if snap(43.52,2725,1,false) then assert(p.riding and b.drawing and h.showing) c.weapon=0 end
    if t>43.94 and t<44.96 then c.z=1 end
    if snap(44.81,2726,1,true) then
        local function gap(side,x)
            local rig=require "Game.PetalRig"
            local bone=h.mesh.skeleton:GetBone(rig.name("Grip"..side))
            return (h.actor:WorldToLocal(bone:GetFinalWorldTransform().translation)-Vector3(x,1.237,.592)).length
        end
        local l,r=gap("L",-.215),gap("R",.215)
        self.report(("VH/REINS resting left=%.6f right=%.6f speed=%.2f"):format(l,r,p.speed))
        assert(p.riding and not p.aiming and p.speed>0. and l<.01 and r<.01)
    end
    if g.visor then
        if self:cross(45.12) or self:cross(45.92) then c.menu=true end
        if self:cross(45.52) then assert(g.suspended) c.weapon=0 end
        if self:cross(46.33) or self:cross(47.08) then c.free=true end
        if self:cross(46.65) then assert(g.orbit.free) c.weapon=0 end
    end
    if snap(47.56,2727,1,true) then
        assert(p.riding and not g.suspended and not g.orbit.free and b.flight.shots==0)
        self.report("VH/REST observed=true auto=true cancel=true firstTap=both guard=true wheel=both recover=true river=true restart=true saddle=true")
        g.exiting=true
    end
end

-- Exercise both slots through the live input consumer, including held
-- buttons and wheel events that belong to the journal or free camera.
function F:slots(g,c,dt)
    sampleSlots(self,g)
    local opts=require "Game.Options"
    if opts.area=="carry" or opts.area=="empty" then return carry(self,g,c,dt) end
    local t,j,b,d,h=self.time,g.journey,g.signals,g.duel,g.hero
    local kit=h.carry
    local water=opts.area=="dive"
    if self:cross(0.) then
        self.report("VH/KEYS "..tostring(KEY_1).." "..tostring(KEY_2))
        self.archer=require("_proc.JourneyTest").new("express",self.report,opts.playfilm and "" or opts.proof)
        if self.archer.reader then self.archer.nextRead=1.47 end
        if opts.profile then
            self.frameProfile=equipmentProfile
            self.angle=tonumber(opts.profile) or -1.31
        end
        enter(g,3)
        c.weapon=2
        return
    end
    local camera=self.archer
    if t<.63 then
        assert(not d.melee and not j.key and not d.choice)
        if self:cross(.29) then c.weapon=2 end
        if t>.50 then camera:proof(2400) end
        return
    end
    if self:cross(.63) then
        enter(g,12)
        if water then
            g.weather:choose("dive",true)
            j:stage(g,10)
            d.stem=false
        end
        c.reset=true
        return
    end
    local function snap(at,n)
        if self:cross(at) then
            self.report(("VH/SLOT t=%.2f key=%d bow=%.2f lift=%.2f split=%.2f action=%s casts=%d shown=%d"):format(
                t,d.slot,h.bowCarry,kit.lift,kit.motion.split,kit.motion.name,b.flight.shots,self.visibility.shown))
            camera:proof(n)
            return true
        end
    end
    if opts.fit and ((t>1.76 and t<5.51) or (t>13.68 and t<15.11)) then
        -- Compare transfers on the live rig, independently of camera and root motion.
        local w,rig=kit.weapon,require "Game.ParasolRig"
        local a=h.actor
        local function localPoint(v)
            local p=a:WorldToLocal(v)
            return ("%.5f %.5f %.5f"):format(p.x,p.y,p.z)
        end
        local left,right=h.bones.GripL.worldPosition,h.bones.GripR.worldPosition
        local errorR=(w.handle:LocalToWorld(rig.handle)-right).length
        local errorL=(w.node:LocalToWorld(w.socket)-left).length
        self.report(("VH/EXCHANGE %.5f %.4f %.4f %.4f %s %s %s %s %.6f %.6f"):format(
            t,h.bowCarry,kit.lift,kit.motion.split,localPoint(left),localPoint(right),
            localPoint(w.node.worldPosition),localPoint(w.node:LocalToWorld(Vector3.FORWARD)),errorL,errorR))
    end
    if camera.reader and t>1.47 and t<6.4 then
        camera.clock=t
        camera:capture(d.slot==1 and "bow" or "sword")
    end
    if snap(1.51,2401) then assert(d.slot==1 and h.bowCarry==1 and not h.showing) end
    if self:cross(1.83) then c.weapon=2 end
    if t>1.8 and d.slot==2 and kit.ready and not self.drawTime then
        self.drawTime=t
        self.report(("VH/SWAP low-to-ready=%.3f"):format(t-1.83))
    end
    snap(2.16,2402)
    snap(2.55,2403)
    if snap(3.35,2404) then assert(d.slot==2 and kit.ready and not b.drawing) end
    c.aim=t>3.42 and t<4.5
    if snap(3.98,2405) then assert(kit.blocking) end
    if self:cross(4.19) then c.weapon=1 end
    if t>4.2 and d.slot==1 and h.bowCarry==1. and not self.beltTime then
        self.beltTime=t
        self.report(("VH/SWAP guard-to-bow=%.3f"):format(t-4.19))
    end
    snap(4.55,2406)
    if snap(5.51,2407) then assert(d.slot==1 and kit.lift==0 and not b.drawing) end
    if t>5.57 and t<6.65 then c.aim,c.fire=true,true end
    if snap(6.27,2408) then assert(b.down and b.charge>.87) end
    if self:cross(6.41) then c.wheel=-1 end
    if t>6.48 and not self.handTime and kit.ready and d.slot==2 then
        self.handTime=t
        self.report(("VH/SWAP charged-to-ready=%.3f"):format(t-6.41))
    end
    if snap(7.95,2409) then assert(d.slot==2 and kit.ready and b.flight.shots==0 and kit.motion.name=="Ready") end
    if self:cross(8.01) then c.press=true end
    if snap(8.38,2410) then assert(kit.motion.name=="Sweep") end
    if self:cross(8.88) then c.wheel=1 end
    if self:cross(9.04) then
        assert(kit.lift>0. and d.slot==1)
        c.press=true
    end
    if snap(11.34,2411) then assert(d.slot==1 and b.flight.shots==1) end
    if g.visor then
        if self:cross(11.52) or self:cross(12.24) then c.menu=true end
        if self:cross(11.86) then require("_proc.SurveyTest").press("index-3") end
        if self:cross(12.18) then camera:proof(2413) end
        if self:cross(11.94) then
            assert(g.visor.menu and g.suspended)
            c.wheel=-1 c.weapon=2
        end
        if self:cross(12.65) or self:cross(13.32) then c.free=true end
        if self:cross(12.96) then
            assert(g.orbit.free)
            c.wheel=1 c.weapon=2
        end
        if t>11.46 and t<13.6 then assert(d.slot==1) end
    end
    if self:cross(13.71) or self:cross(14.16) then c.weapon=2 end
    if self:cross(14.02) then c.weapon=1 end
    if self:cross(14.31) then c.press=true end
    -- The first combat frame depends on dt and on how far the player
    -- reversed. Require exactly one actual blade contact before reset.
    if t>14.31 and t<15.85 and kit.cut then
        assert(not self.earlyCut and d.slot==2 and kit.ready and kit.motion.name=="Sweep")
        self.earlyCut=t
        camera:proof(2412)
    end
    if self:cross(15.85) then
        assert(self.earlyCut and d.slot==2 and kit.ready and b.flight.shots==1)
        self.report(("VH/SWAP early-tap bow=1 sword=Sweep menus=unchanged contact=%.3f"):format(self.earlyCut))
        if water then g.player.checkpoint=Vector3(-26,-9.62,85.) end
        c.reset=true
    end
    if self:cross(17.44) then
        assert(d.slot==2 and kit.ready and j.key and b.armed)
        if water then c.weapon=1 end
    end
    if water then
        if snap(18.48,2414) then
            assert(d.river and d.slot==1 and not d.melee and not d.stem)
            c.weapon=2
        end
        if t>18.72 and t<20.92 then c.aim=true end
        if snap(21.12,2415) then
            assert(d.stem and d.slot==2)
            self.report("VH/SWAP river manual=true shield=true")
        end
    end
    -- Reverse once during withdrawal, then walk through a full return.
    -- The incoming direction must continue from the actual intermediate pose.
    if opts.fit and not water and t>17.44 then
        if t>17.55 and t<18.98 then c.z=1 end
        if self:cross(17.71) then c.weapon=1 end
        if self:cross(17.92) then
            assert(kit.motion.split>0. and kit.motion.split<1. and h.speed>.5)
            self.turnAt=kit.motion.split
            c.wheel=-1
        end
        if self.turnAt and d.slot==2 then
            assert(kit.motion.split>=self.turnAt and h.bowCarry==0.)
            self.turnAt=nil
        end
        if self:cross(18.43) then
            assert(kit.ready and d.slot==2 and not self.turnAt)
            c.weapon=1
        end
        if camera.reader and not opts.profile and t<19.75 then
            camera.clock=t
            camera:capture("turn")
        end
        if t<19.75 then return end
        assert(d.slot==1 and h.bowCarry==1. and b.flight.shots==1)
        self.report("VH/SWAP moving=true reverse=split returned=bow casts=1")
    end
    if t>(water and 21.4 or 17.44) then
        self.report("VH/SLOTS both=true guard=true swipe=true casts=1 recovery=true area="..(water and "dive" or "land"))
        restartSlots(g)
        self.report("VH/SLOTS restart=empty")
        g.exiting=true
    end
end

local function winchProfile(self,g)
    local V=Vector3
    local cam,base=g.orbit.camera,g.signals.base
    local node=cam.node
    self.eye,self.q,self.fov=node.worldPosition,node.worldRotation,cam.fov
    node.worldPosition=base+V(3.1,3.6,-6.65)
    node:LookAt(base+V(.32,2.76,0))
    cam.fov=37.
end

-- Walk through the real cape intro, hold the camera on the winch during
-- release, then walk to the saddle. Profile changes only the rendered view.
local function windlass(self,g,c,dt)
    local V=Vector3
    local p,b,j=g.player,g.signals,g.journey
    local opts=require "Game.Options"
    self.archer=self.archer or require("_proc.JourneyTest").new("express",self.report,opts.proof)
    local photo=self.archer
    if opts.profile then self.frameProfile=winchProfile end
    assert(self.time<39.,"Windlass approach stalled")
    if j.step==1 then turn(g,c,V(-32.4,0,-233),dt) return end
    if not b.armed then turn(g,c,b.rack,dt) return end
    local delta=b.base-p:point()
    if j.step==2 then
        if delta.z>10.4 then turn(g,c,b.base,dt) return end
        self.atWinch=self.atWinch or self.time
        local age=self.time-self.atWinch
        if age<1.36 then
            turn(g,c,b.base,dt)
            c.z=0
            c.dy=(2.-g.orbit.pitch)*math.min(1.,dt*8.)/.134
            if age>.96 then photo:proof(3101) end
        else photo:shoot(g,c,dt,b.byId.wind,3102) end
    elseif j.step==3 then
        assert(b.lit.wind and b.required==1 and b.flight.shots==1)
        if j.timer<1.76 then
            if j.timer>.16 then photo:proof(3103) end
            if j.timer>.49 then photo:proof(3104) end
            if j.timer>.79 then photo:proof(3105) end
            if j.timer>1.51 then photo:proof(3106) end
            return
        end
        assert(b.winch.travel==1. and not b.leash.enabled)
        if g.adjacent<5.4 then self.atSaddle=self.atSaddle or self.time end
        local deer=g.herd[1].node.worldPosition
        turn(g,c,deer,dt)
        c.dy=(6.5-g.orbit.pitch)*math.min(1.,dt*8.)/.134
        if self.atSaddle and self.time-self.atSaddle<1.53 then
            c.z=0
            if self.time-self.atSaddle>1.17 then photo:proof(3107) end
        else c.use=g.adjacent<3.1 end
    elseif j.step==4 and j.timer>.95 then
        assert(p.riding and not b.leash.enabled and not b.byId.wind.visible)
        photo:proof(3108)
        self.report("VH/WINCH released=true shots=1 mounted=true")
        g.exiting=true
    end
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
    if self.eye then
        local cam=g.orbit.camera
        cam.node:SetWorldTransform(self.eye,self.q)
        cam.fov=self.fov
        self.eye=nil
    end
    if name=="slots" then
        self:slots(g,c,dt)
        if g.exiting then
            local v=self.visibility
            self.report(("VH/VIS frames=%d peak=%d returning=%d"):format(v.frames,v.peak,v.returning))
        end
    elseif name=="winch" then
        windlass(self,g,c,dt)
    elseif name=="freebow" then
        self:freeAim(g,c,dt)
    elseif name=="horsebow" then
        require("_proc.RideTest").input(self,g,c,dt)
    elseif name=="relic" then
        self:heirloom(g,c,dt)
    elseif name=="retrace" then
        self.archer=self.archer or require("_proc.JourneyTest").new("express",self.report,require("Game.Options").proof)
        self:retrace(g,c,dt)
    elseif name=="reef" or name=="archive" or name=="kiln" then
        -- These three isolated timing stations enter the local objective to avoid the
        -- prologue's path recovery. End-to-end performance always uses JourneyTest.
        if self:cross(0.) then
            g.journey:stage(g,name=="reef" and 7 or name=="archive" and 8 or 12,true)
        end
    elseif name=="walk" then
        if t<12.4 then c.z=1. end
        c.crouch=self:cross(.84) or self:cross(2.04) or self:cross(11.)
        c.burst=self:cross(3.14) or self:cross(8.8)
        c.boost=(t>=3.14 and t<6.51) or (t>=8.8 and t<8.94) or (t>=10.6 and t<12.)
        if t>=3.14 and t<6.51 then assert(p.slide==0,"Holding Shift triggered a slide") end
        if t>=8.8 and t<10.2 and (g.duel.dodge>0. or p.dodge~=nil) then self.walkRolled=true end
        if self:cross(10.2) then
            assert(self.walkRolled and p.slide==0,"Tapping Shift did not start a roll")
        end
        if self:cross(11.18) then assert(p.slide>0,"Running C did not start a slide") end
        if self:cross(11.24) then self.report("VH/WALK roll=true holdSprint=true runCSlide=true") end
        c.jump=self:cross(5.34)
        c.aim=t>6.94 and t<8.
        c.scan=self:cross(8.08)
        if self:cross(12.9) then
            -- Give the last input half a second to settle. External frame
            -- captures and performance passes own their own end condition.
            local opts=require "Game.Options"
            if opts.route=="walk" and not (opts.shot or opts.meter or opts.playfilm or opts.frame) then
                self.report("VH/WALK complete")
                g.exiting=true
            end
        end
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
        -- pressure controls, direct dual-weapon combat and the departure.
        -- -vh-contact adds the shell-collision / whiff probe before the fight.
        local opts=require "Game.Options"
        local j,d=g.journey,g.duel
        assert(t<240.,"Keeper could not reach the next pad")
        if self:cross(0.) then
            if opts.profile then
                self.frameProfile=equipmentProfile
                self.angle=tonumber(opts.profile) or .86
            end
            local east=opts.order=="east"
            g.dial.first=east and 2 or 1
            g.dial.received[1],g.dial.received[2]=true,true
            enter(g,12)
            self.encounter=require("_proc.JourneyTest").new(east and "express" or "tour",self.report,opts.proof)
            if opts.contact then
                self.frameProfile=function(probe,session)
                    probe.encounter:sampleContact(session)
                    if opts.profile then equipmentProfile(probe,session) end
                end
            end
            self.closest,self.samples=math.huge,0
            c.reset=true
        elseif j.step==12 then
            if d.active then
                local r=g.herd[3].node.worldPosition
                local gap=math.sqrt((r.x-q.x)^2+(r.z-q.z)^2)
                self.closest=math.min(self.closest,gap)
                self.samples=self.samples+1
            end
            return self.encounter:read(g,dt)
        elseif j.step==13 then
            -- Captures step13-only samples (957) for both T:read and brakes.
            self.encounter:combatProofs(g)
            if j.timer<1.71 then
                if self.encounter.reader or opts.fit then
                    self.encounter.clock=self.encounter.clock+dt
                    self.encounter:record(g)
                end
            else
                assert(d.cleared and d.phase==4 and d.broken==3 and g.pressure.count==3 and g.herd[3].damage==0)
                assert(not g.herd[3].defeated and not g.herd[3].wreck and g.herd[3].alert==-1)
                assert(self.samples>0 and self.closest>1.8,"Keeper overlapped the player")
                if opts.solo then
                    assert(d.bowHits==0 and d.blockCount==0 and d.swordHits>0 and d.dodgeCount>0,
                        "Basic route used a bow or shield, or missed a required action")
                    local seen=self.encounter.telegraphs or {}
                    assert(seen[1] and seen[2] and seen[3],"A whole phase passed without an attack warning")
                    self.report(("VH/SOLO warnings=3 broken=%d swords=%d rolls=%d hp=%.0f"):format(
                        d.broken,d.swordHits,d.dodgeCount,g.hp))
                else
                    assert((d.bowHits or 0)>=3 and (d.swordHits or 0)>=3,"Both bow and sword must land real hits")
                end
                assert(self.encounter.sawBlock or self.encounter.sawDodge,"Neither block nor dodge was shown")
                if opts.tempo then
                    assert(self.encounter.parried and self.encounter.chainSeen,"Missing parry or chained slam")
                    assert(self.encounter.counterHit,"No post-block thrust connected")
                    self.report("VH/TEMPO parry=true chain=true counter=true")
                end
                if self.encounter.rollFilm then
                    local strip=self.encounter.rollStrip
                    assert(strip and strip.filmDone and strip.moving,"No completed lateral roll recording")
                end
                if opts.contact then
                    assert(self.encounter.contactDone and self.encounter.contactStats,"-vh-contact probe did not finish")
                    local cs=self.encounter.contactStats
                    assert(cs.swapShot,"Missing in-flight weapon switch")
                    self.report(("VH/CONTACT verified backCuts=%d skyShots=%d orbitDeg=%.1f clearMetric=%d minClear=%s"):format(
                        cs.backCuts or 0,cs.skyShots or 0,cs.orbitDeg or 0,cs.clearMetric or 0,tostring(cs.minClear)))
                end
                self.report(("VH/CLEARANCE first=%d gap=%.3f samples=%d hp=%.0f bow=%d sword=%d blocks=%d dodges=%d"):format(
                    g.dial.first,self.closest,self.samples,g.hp,d.bowHits or 0,d.swordHits or 0,
                    d.blockCount or 0,d.dodgeCount or 0))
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
