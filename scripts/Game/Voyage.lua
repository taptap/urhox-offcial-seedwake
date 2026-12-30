-- An unbroken journey through one physical scene. Checkpoints remember the gate, the prism
-- and the reactor separately, so a mistimed dive never has to repeat the overland section.
local Book=require "Game.Journal"
local T=require "Game.Text"
local Save=require "Game.Save"
local Meadow=require "Game.Meadow"
local deckY=require("Game.Links").deckY
local latch,spinUp=.86,.48
local V,Q=Vector3,Quaternion
local min,max,abs,sin=math.min,math.max,math.abs,math.sin
local function clamp(x) return max(0.,min(1.,x)) end
local function rise(a,b,x) local t=clamp((x-a)/(b-a)) return t*t*(3.-2.*t) end
local function turn(a,b,v) return a+((b-a+180)%360-180)*v end

---@class IslandVoyage
---@field seed Node
---@field lantern Node
---@field point Vector3
---@field metres integer
---@field foot Vector3
---@field lift Vector3
---@field core Vector3
---@field initial Vector3
---@field exit Vector3
---@field look Vector3
---@field label string the prompt, already in the current language
---@field button string id of the action to show beside it, see Keys.label
---@field idle number
---@field detour boolean
---@field subtitle string text id
---@field toast string|table text id, see Text.say
---@field awards VoyageAchievement[]
---@field awardTime number
---@field plate integer|nil
---@field mail integer|nil
---@field posted number
---@field title string text id
---@field act integer
---@field step integer
---@field elapsed number
---@field timer number
---@field survive number
---@field visible number
---@field line number
---@field warp number
---@field gust number
---@field reply number|nil
---@field replyHeading number|nil
---@field startYaw number
---@field startPitch number
---@field stroll number
---@field floor number
---@field bay number
---@field breakTime number
---@field key boolean
---@field coreReady boolean
---@field up boolean
---@field edge boolean
---@field interactive boolean
---@field near boolean
---@field arrived number
---@field progress number|nil
---@field confirmed number
---@field receipt string
---@field turnRight boolean
---@field manual number|nil
local J={}
J.__index=J

---@param scene Scene
function J.new(scene,start)
    local seed=scene:GetChild("Keystone",true)
    local armature=scene:GetChild("Armature",true)
    local core=armature:LocalToWorld(V(0,1.58,14.1))
    -- Share the chart's optical clock, not its bobbing transform.
    local lantern=seed:Clone(LOCAL)
    armature:AddChild(lantern)
    lantern.name,lantern.enabled="PilotLens",false
    local lift=scene:GetChild("Lift",true).worldPosition+V.UP*.117
    local self=setmetatable({seed=seed,lantern=lantern,core=core,lift=lift,initial=start,exit=V.ZERO,look=V.ZERO,
        point=V.ZERO,metres=1,foot=V.ZERO,title="",button="",label="",detour=false,subtitle="",toast="",survive=0.,
        awards={},awardTime=0.,
        visible=0.,posted=0.,idle=0.,line=0.,step=1,act=1,elapsed=0.,timer=0.,warp=0.,gust=0.,startYaw=0.,startPitch=0.,
        stroll=0.,floor=0.,bay=0.,breakTime=0.,key=false,
        near=false,arrived=-2.,confirmed=-2.,receipt="",turnRight=true,
        coreReady=false,up=false,edge=false,interactive=false},J)
    return self
end

---@param line string|table text id, or {id,...} for a line with blanks
function J:notify(line,seconds,plate)
    self.toast,self.plate,self.posted,self.mail=line,plate,self.elapsed,nil
    self.visible=seconds or 3.61
end

-- Read the four unique discovery counters after this frame's pickups. The
-- multiplier doubles as the unlock flag and survives a checkpoint recovery.
---@param g ArkSession
function J:achievements(g,dt)
    local bonuses=g.player.bonuses
    for _,a in ipairs(Book.achievements) do
        if not bonuses[a.key] and a.count(g)>=a.goal then
            bonuses[a.key]=1.+a.percent/100
            self.awards[#self.awards+1]=a
            g.report(string.format("VH/ABILITY %s +%d%% t=%.2f",a.key,a.percent,self.elapsed))
        end
    end
    -- Keep the message row free for the letter or flower that earned this reward.
    if self.awards[1] and not g.homeward.filming then
        self.awardTime=self.awardTime+dt
        if self.awardTime>=Book.awardDuration then
            table.remove(self.awards,1)
            self.awardTime=0.
        end
    end
end

-- Both the prompt and the action keep the same small exit margin. A bobbing
-- target cannot take the key away while the player is reacting to it.
function J:within(distance,radius)
    return distance<=radius+(self.interactive and .46 or 0.)
end

---@param g ArkSession
function J:stage(g,n,quiet)
    local old=self.step
    self.step=n
    self.act=Book.act(n)
    self.title,self.label,self.button="quest."..n..".title",T("quest."..n..".goal"),""
    self.detour,self.idle=false,0.
    self.interactive,self.near,self.progress=false,false,nil
    self.timer,self.gust=0.,0.
    if not quiet then
        self.subtitle="quest."..n..".line"
        self.line=6.24
        g:effect("chapter",g.player:point(),V.ZERO,self.act)
    end
    local p=g.player
    if n==2 then
        p.checkpoint=p:point()
        g:feedback("resolve",p:point(),"done.wind")
    elseif n==4 then
        p.checkpoint=g.herd[1].node.worldPosition+V(0,.21,0)
    elseif n==5 then
        p.checkpoint=V(-26,12.26,-48)
    elseif n==6 then
        p.checkpoint=V(-26,12.22,-18)
        g.weather:choose("storm",false)
        self:notify("toast.gate_open")
    elseif n==7 then
        p.checkpoint=V(-26,-3.9,-1.74)
        g.weather:choose("dive",false)
    elseif n==8 then
        p.checkpoint=V(-26,-8.96,34)
    elseif n==9 then
        p.checkpoint=V(-28,-9.41,48)
    elseif n==10 then
        p.checkpoint=V(-26,-8.847,61.6)
    elseif n==11 then
        g.dial:release()
        p.checkpoint=V(-26,-10.5,108.6)
    elseif n==12 then
        p.checkpoint=V(-26,2.21,177.3)
        g.pressure:prime(g)
        g.hp=100.
        g.weather.targetStorm=.97
    elseif n==13 then
        p.checkpoint=V(-21,2.24,200)
        self:notify("toast.lock_clear")
    elseif n==14 then
        p.checkpoint=V(-26,2.22,211.)
        self.visible=0.
        self.foot=p:point()
        -- Behind the insert shot the shoulder camera can turn to the platform. From
        -- straight behind, the lantern on its socket would fill the view.
        local exit=self.lift-self.foot
        p.orbit.yaw,p.orbit.pitch=(math.deg(math.atan(exit.x,exit.z))+214.)%360.-180.,13.
    elseif n==15 then
        g.weather:choose("night",false)
        self.manual=nil
        self.startYaw,self.startPitch=p.orbit.yaw,p.orbit.pitch
        self.foot=p:point()
        p:lift()
        g.focus:clear()
        self.up=true
        g:effect("splice",self.lift,V.UP,1)
        g:feedback("resolve",self.lift,"done.lift")
    elseif n==16 then
        g.report(g.network:check())
        g.report(string.format("VH/END elapsed=%.2f ridden=%s gate=%s prism=%s valves=%d keeper=%d lit=%s beacons=%d",
            self.elapsed,tostring(g.boarded),tostring(g.damage.opened),tostring(self.key),
            g.pressure.count,g.herd[3].damage,tostring(self.coreReady),g.network.count))
    end
    g.report(string.format("VH/STAGE %02d->%02d t=%.2f %s",old,n,self.elapsed,T(self.title)))
    Save.touch()
end

---@param g ArkSession
---@param loading? boolean the caller sets the stage from a save
function J:again(g,loading)
    g.player:reset(self.initial)
    g.player.bonuses,self.awards,self.awardTime={},{},0.
    g.orbit.free=false
    g.pressure:clear()
    g.hp,g.bruise,g.hurt,g.boarded=100.,0.,0.,false
    g.dial:clear()
    g.homeward:reset()
    g.puffers:reset()
    g.flowers:clear()
    g.focus:resetJournal()
    g.damage:restore(g.herd)
    for _,w in ipairs(g.sentries) do w:reset() end
    g.focus:clear()
    g.network:reset()
    g.weather:choose("dusk",true)
    g.fx:clear()
    self.seed.enabled,self.lantern.enabled=true,false
    self.reply,self.replyHeading=nil,nil
    self.up,self.key,self.coreReady,self.edge=false,false,false,false
    self.breakTime,self.stroll,self.floor,self.survive=0.,0.,0.,0.
    self.elapsed,self.visible,self.bay,self.warp=0.,0.,0.,0.
    self.confirmed,self.arrived=-2.,-2.
    g.player.checkpoint=self.initial
    g.signals:reset()
    g.duel:reset()
    g.gather:clear()
    g.keeps:reset()
    g.song:reset()
    g.hero.carry:reset()
    g.player.fighting,g.player.dodge,g.player.undertow=false,nil,0.
    if not loading then
        Save.erase()
        self:stage(g,1)
    end
end

-- The core already sits in the spindle when a save starts on the platform.
---@param g ArkSession
function J:reseat(g)
    self.timer,self.warp=2.,1.
    self.lantern:SetWorldTransform(self.core+V.UP*1.04,Q.IDENTITY,.68)
    self.lantern.enabled=true
    g.dial.received[3]=true
end

-- Reset breakable geometry without discarding the journal or undoing a crossing.
-- Return to the last safe pad only when the gate would close on the traveller.
---@param g ArkSession
function J:restored(g)
    g.signals:cancel()
    if g.duel.active then
        g.duel:retry()
        for _,v in ipairs(g.pressure.valves) do if v.badge then v.badge.enabled=true end end
        self.title="quest.12.title"
    end
    if self.step==5 then g.signals:rearm() end
    g.pressure:cancel()
    self.gust=0.
    if self.step==6 then
        local at=g.damage.door:WorldToLocal(g.player:point())
        if at.z<1.48 then
            g.signals:rearm()
            self:stage(g,5,true)
            if at.z> -2.4 or g.player.submerged then self:recover(g) end
        end
    end
end

---@param g ArkSession
function J:recover(g)
    local p=g.player
    g.signals:cancel()
    g.gather:clear()
    g.song:release()
    g.duel:retry()
    g.hero.carry:reset()
    g.hero.carry:tick(0.,self,false,false,false)
    p.dodge,p.fighting,p.undertow=nil,false,0.
    for _,valve in ipairs(g.pressure.valves) do
        if valve.badge then valve.badge.enabled=true end
    end
    self.confirmed,self.arrived=-2.,-2.
    self.interactive,self.near,self.progress=false,false,nil
    if self.up then
        -- The lift is the last anchor. Recentring here must not erase the journal.
        self.manual=self.step==15 and self.timer or nil
        if g.signals.ignited then g.homeward.steer=true end
        g.orbit.yaw,g.orbit.pitch=165.7,4.4
        return
    end
    g.hp=100.
    self.breakTime=0.
    self.edge=false
    g.hurt,g.bruise,self.survive,self.bay=0.,1.35,0.,0.
    g.pressure:cancel()
    g.pressure.last,self.gust=nil,0.
    g.focus:clear()
    g.puffers:reset()
    g.dial:release()
    p:reset()
    for i,w in ipairs(g.sentries) do
        if i~=1 or not w.owned then
            if not w.animal.defeated then w:reset() w.freeze=1.76 end
        end
    end
    if self.step==10 then self.lantern.enabled=false end
    if self.step==12 then self.title="quest.12.title" end
    if self.step==4 or self.step==5 then
        local a=assert(g.herd[1],"Mount missing at bridge checkpoint")
        if self.step==4 then
            a.node:SetWorldTransform(p.checkpoint,Q.IDENTITY)
            p:board(a)
        else
            a.node:SetWorldTransform(V(-28.3,deckY,-51),Q.IDENTITY)
        end
    elseif self.step==14 then g.orbit.yaw=180. end
    self:notify("toast.checkpoint",2.66)
    g.report("VH/RECOVER checkpoint="..self.step.." xyz="..p.checkpoint:ToString())
end

---@param g ArkSession
function J:ascend(g)
    local gameTime=self.timer
    local t=self.step==16 and (gameTime+(g.signals.ignited or 12.)+6.) or gameTime
    local net,p=g.network,g.player
    local y=119*rise(1.39,11.47,t)
    if net.height~=y then net:elevate(y) end
    local lit=net.count
    local fired=g.signals.ignited
    local since=fired and t-fired or -1.
    if fired then net:illuminate(since) end
    if lit<100 and net.count==100 then g:feedback("resolve",net.position+V.UP*.21) end
    if self.reply then
        local elapsed=gameTime-self.reply
        net:answer(elapsed,g.dial.passage)
        if elapsed<3. then g.dial:releaseLights(net.position,elapsed) end
    end
    local loc=net.position+V.UP*.139
    local level=rise(.05,1.57,t)
    local q=self.foot:Lerp(loc,level)
    p.root.position=q
    p.stance=level<.997 and "Splice" or "Ground"
    p.yaw=turn(self.startYaw,164.,level)
    p.mode="lift"
    local cam=p.orbit
    if not cam.free and not self.manual and self.step==15 then
        -- Look down at the lit dial while the unlit collar blocks the horizon.
        -- Reveal the bay as we clear the roof, before the first beacon fires.
        local arc=rise(3.42,9.68,t)
        -- Finish panning towards the shipping lane before the first shot.
        -- Leave the elevation to the player instead of snapping to the lamp.
        local settle=rise(9.85,13.44,t)
        cam.yaw=(turn(self.startYaw,112.,rise(0,3.88,t))+72.*arc-18.3*settle+180)%360-180
        cam.pitch=self.startPitch+(23.-self.startPitch)*level+27.*rise(2.43,4.84,t)
            -46.*rise(4.84,7.55,t)+8.*rise(7.55,10.68,t)-10.1*settle
    end
    if self.step==15 and not fired and t>=11.6 then
        self.label=T(g.duel.slot~=1 and "go.home_bow" or "go.home_aim")
    end
    if since>=6. and self.step==15 then self:stage(g,16) end
    self.point=q
end

---@param g ArkSession
function J:guide(g,position)
    local n=self.step
    local q=position
    local animal=g.herd[1]
    local pressure=g.pressure
    local key,text="",T("quest."..n..".goal")
    local p=g.player
    local target=V.ZERO
    local touch=false
    local progress
    if n==1 then
        target=V(-31.2,22.63,-239)
        if Meadow.cover(q) and not p.submerged then progress=pressure.wind end
        key,text="move",pressure.wind>0 and T"go.wind_more" or T"go.wind"
    elseif n==2 then
        if not g.signals.armed then
            target=g.signals.rack+V.UP
            key,text="forward",T"go.rack"
        else
            target=g.signals.byId.wind.at
            key,text="aim",T"go.wind_lamp"
        end
    elseif n==3 then
        -- Use the body, not the animated socket, as the bearing while it bows.
        target=animal.node.worldPosition+V.UP*2.57
        touch=self:within(g.adjacent,3.46)
        if touch then key,text="use",T"go.mount"
        else key,text="forward",T"go.meet" end
    elseif n==4 then
        target=q.z< -132 and V(-26,13.76,-122) or V(-26,13.97,-48)
        if not p.riding then
            target=animal.node.worldPosition+V.UP*2.57
            touch=self:within(g.adjacent,3.46)
            key,text=touch and "use" or "forward",touch and T"go.remount" or T"go.to_mount"
        elseif p.speed<1 then key,text="forward",T"go.ride_out"
        elseif q.z> -180 and q.z< -77 and g.homeward.count<3 then
            key,text="boost",p.mode=="gallop" and T"go.gallop_on" or T"go.gallop"
        elseif p.speed>12 then text=q.z< -132 and T"go.meadow" or T"go.bridge"
        else key,text="forward",T"go.deck" end
    elseif n==5 then
        target=g.damage.lock:LocalToWorld(V(0,2.65,-1.24))
        if self.gust>0 then text,progress=T"go.gate_wait",self.gust
        elseif not p.riding then
            target=animal.node.worldPosition+V.UP*2.57
            touch=self:within(g.adjacent,3.46)
            key,text=touch and "use" or "forward",touch and T"go.gate_mount" or T"go.to_mount"
        elseif not self:within((target-q).length,23) then key,text="forward",T"go.gate_near"
        else
            local signal=g.signals:target(g)
            target=signal and signal.at or target
            key,text="aim",T("go.gate_lamps",g.signals:countPair("gate"))
        end
    elseif n==6 then
        target=q.z< -5.7 and V(-25.9,10.91,-5.7) or V(-26,.2,23)
        if p.riding then key,text="forward",T"go.gate_ride"
        elseif q.z< -14 then key,text="forward",T"go.gate_run"
        elseif p.jumping then text=T"go.falling"
        elseif q.z>3 and q.z<7.4 and q.y>3 and q.y<7 and p.walk.onGround then
            key,text="jump",T"go.vault"
        else key,text="forward",T"go.sea" end
    elseif n==7 then
        local d=g.dial
        local at=q+V.UP*.94
        target=d:nearest(at)
        local gap=(target-at).length
        if p.dryBoost then text=T"go.settle"
        elseif at.y> -3. then key,text="boost",T"go.dive"
        elseif q.z>40 and abs(q.x+26)<13 then
            text=d.first==0 and T"go.hall_first" or T"go.hall_other"
        elseif d.selected==1 and (d.lift>0 or d:byBell(at)) then
            if d.first==0 then self.line=0. end
            text=d.lift>0 and T"go.bubble_lift" or T"go.bubble_wait"
            progress=(d.pause+d.lift)/1.48
        elseif gap<13 and at.y<target.y-2.8 then key,text="jump",T"go.fish_up"
        elseif gap<13 and at.y>target.y+2.8 then key,text="boost",T"go.fish_down"
        elseif d.selected==2 and gap<10 then
            if d.first==0 then self.line=0. end
            key,text="forward",d.lit==0 and T"go.shoal" or T"go.shoal_rest"
        elseif d.first~=0 and gap>13 and q.z<36 then
            key,text="forward",d.fast and T"go.arch_high" or T"go.arch_low"
        elseif d.selected==1 then key,text="forward",T"go.west"
        else key,text="forward",T"go.east" end
    elseif n==8 then
        target=(q.z<37.8 and abs(q.x+26)>3.46) and V(-26,-8.63,38.64) or V(-26,-8.63,51)
        key,text="forward",T"go.hall"
    elseif n==9 then
        target=self.seed.worldPosition
        local signal=g.signals:target(g)
        if signal then
            target=signal.at
            key,text="aim",T("go.lenses",g.signals:countPair("lens"))
        elseif abs(q.y+.94-target.y)>3.5 and abs(q.z-target.z)<7 then
            key,text=q.y<target.y and "jump" or "boost",q.y<target.y and T"go.core_up" or T"go.core_down"
        else key,text="forward",T"go.core" end
    elseif n==10 then
        local left=q.x< -26.65 or q.x< -25.35 and self.point.x< -26
        local aisle=left and -32.87 or -18.47
        if q.z<68. and abs(q.x+26)<6.29 then target=V(aisle,-9.15,62.99)
        elseif q.z<72.23 then target=V(aisle,-9.04,74.33)
        elseif q.z<81.4 then target=V(aisle,-9.52,83.85)
        elseif q.z<95.4 then target=V(left and -33.91 or -15.42,-9.62,98.34)
        elseif abs(q.x+26)>1.65 then target=V(-26,-9.56,103)
        else target=V(-26,-9.76,107) end
        key,text="forward",q.z<72.23 and T"go.aisle" or T"go.cave"
        if g.dial:atFork(q) and self.timer<6 then key,text="",T"go.fork"
        elseif g.dial.breath>.22 then
            progress=g.dial.breath
            key,text="",progress==1 and T"go.relay_go" or T"go.relay_wait"
        elseif g.dial.surge>0 then text=T"go.relay_ride"
        elseif g.puffers.alongside and q.z<85 then
            key,text="",T"go.relay_tip"
        end
        if g.duel.river and g.duel.slot~=2 then
            key,text="sword",T"go.river_switch"
        elseif g.duel.river and not g.duel.stem then
            key,text="aim",T"go.river_hold"
            if q.z>=83.5 then progress=clamp(g.duel.held/.68) end
        end
    elseif n==11 then
        local pumps=g.network.impellers
        local split=pumps[2].worldPosition
        local exit=pumps[3].worldPosition
        target=q.z<split.z-1 and split or q.z<exit.z-1 and exit or V(-26,2.84,173)
        if q.z<exit.z+3.5 then
            if q.y>split.y+1.85 then key,text="boost",T"go.blue_down"
            elseif q.y<split.y-3.5 then key,text="jump",T"go.blue_up"
            else key,text="forward",q.z<split.z and T"go.pump_first" or T"go.pump_last" end
        elseif p.submerged and p.depth>1.6 then
            if g.dial:byOutlet(p.root.position,exit) then
                text=g.dial.supported and T"go.lifted" or T"go.lift_wait"
                progress=g.dial.supported and 1. or clamp(g.dial.pause/.62)
            else key,text="jump",T"go.surface" end
        else key,text="forward",T"go.ashore" end
    elseif n==12 and pressure.count==3 then
        target,key,text,progress=g.duel:guide(g)
    elseif n==12 then
        local i=pressure:nextValve()
        local center=pressure.valves[i].center
        if pressure.pending~=0 then
            target=center+V.UP*1.39
            local sentry=g.sentries[3]
            progress=1.-sentry.winding/sentry.stage
            if pressure:outside(q) then text=T"go.vent_safe"
            else key,text="back",T"go.vent_back" end
        elseif i~=1 then
            local plate,gap=pressure:nextPlate(i,q)
            target=plate.at+V.UP*.78
            if i==3 then
                local cut
                for k,entry in ipairs(pressure.plates[3]) do
                    if entry==plate then cut=g.duel.severed[k] end
                end
                key=cut and "forward" or "fire"
                text=T(cut and "go.tread" or g.duel.guard and "go.tread_guard" or "go.tread_cut",pressure.steps)
            elseif gap>plate.radius then key,text="forward",T"go.plate"
            else
                progress=plate.charge
                key="aim"
                text=g.hero.carry.blocking and T"go.plate_hold" or T"go.plate_charge"
            end
        else
            target=center+V.UP*1.39
            local nextLamp=g.signals:target(g)
            if (center-q).length>4.25 then key,text="forward",T"go.valve"
            elseif nextLamp then
                target=nextLamp.at
                key,text="aim",T("go.valve_lamp",T.say(nextLamp.title))
            else key,text="back",T"go.valve_leave" end
        end
    elseif n==13 then
        target=self.core
        touch=self:within((q+V.UP-target).length,3.26)
        key,text=touch and "use" or "forward",touch and T"go.seat" or T"go.to_seat"
    elseif n==14 and p.hold>0 then
        target=self.core
        progress=clamp(self.timer/latch)
        text=self.timer<latch and T"go.seating" or T"go.seated"
    elseif n==14 then
        target=self.lift
        key,text="forward",T"go.platform"
    end
    local f=g.flowers
    self.detour=f.track and f.index~=0 and not self.edge
    if self.edge then
        key,text="recover",T"go.edge"
        target=p.checkpoint
        touch=false
    elseif self.detour then
        if f.aquatic then
            local dy=f.flower[f.index].worldPosition.y-q.y-.94
            if f.dist<15 and abs(dy)>2.6 then
                key,text=dy>0 and "jump" or "boost",dy>0 and T"go.bloom_up" or T"go.bloom_down"
            elseif f.dist<8 then key,text="forward",T"go.bloom_near"
            else key,text="forward",f.index==4 and T"go.bloom_screen" or T"go.bloom_pier" end
        elseif f.ready then key,text="forward",T"go.bloom_take"
        elseif f.pollinated[f.index] then key,text="forward",T"go.bloom_open"
        elseif f.dist<19.72 and p.resonating>0 then text=T"go.bloom_wait"
        elseif f.dist<19.72 then key,text="scan",T"go.bloom_call"
        else key,text="forward",T"go.bloom_trail" end
    end
    if n==12 and not self.edge and not self.detour and pressure.pending==0 then
        if g.duel.slot~=1 and pressure.count==0 and key=="aim" then
            key,text="bow",T"go.switch_bow"
        elseif g.duel.slot~=2 and pressure.count>0 and pressure.count<3 and (key=="fire" or key=="aim") then
            key,text="sword",T("go.switch_sword",text)
        end
    end
    if (n==2 or n==5 or n==8) and key=="aim" and g.duel.slot==2 then
        key,text="bow",T("go.draw_bow",text)
    end
    if self.edge or self.detour then progress=nil end
    local destination=self.detour and f.flower[f.index].worldPosition or target
    local delta=destination-q
    -- Keep the last whole metre through a small wave or a saddle's stride.
    local range=self.detour and f.dist or delta.length
    if abs(range-self.metres)>.68 then self.metres=max(1,math.floor(range+.5)) end
    local angle=(math.deg(math.atan(delta.x,delta.z))-g.orbit.yaw+180)%360-180
    if abs(angle)<172 then self.turnRight=angle>0 end
    if (key=="forward" or key=="move") and not p.aiming and not progress then
        if not self.detour and (n==7 and g.dial.selected==2 or n==12 and pressure.count>0) and delta.length<5.5 then
            -- The next light may be beside or behind the camera.
            if abs(angle)>(self.button=="back" and 130 or 137) then key="back"
            elseif abs(angle)>(self.button=="forward" and 49 or 42) then key=angle>0 and "right" or "left" end
        elseif abs(angle)>(self.button=="look" and 52 or 59) and delta.x^2+delta.z^2>16 then
            key,text="look",self.turnRight and T"go.turn_right" or T"go.turn_left"
        end
    end
    local near=key=="use" or key=="scan" or progress~=nil
    -- Releasing a stroke for a turn isn't a new arrival. The shoal answers
    -- once it actually has enough energy to launch the next stroke.
    local waiting=progress and (n==10 or n==14 or pressure.pending~=0 or self.gust>0)
    if near and not self.near and not waiting then
        local localCue=progress and (n==1 or n==11)
        g:feedback("approach",localCue and q+V.UP*.74 or destination)
    end
    self.near,self.progress=near,progress
    if key~=self.button or text~=self.label then self.idle=0. end
    self.button,self.label=key,text
    self.point=target
    self.interactive=touch
end

---@param g ArkSession
---@param c ArkCommand
---@param answer integer|nil
function J:update(g,c,dt,answer)
    local p=g.player
    self.elapsed=self.elapsed+dt
    self.idle=p.speed<.5 and self.idle+dt or 0.
    self.timer=self.timer+dt
    self.line=max(0.,self.line-dt)
    self.visible=max(0.,self.visible-dt)
    self.survive=self.survive+dt
    if self.survive>8.6 and g.hp>0 then g.hp=min(100.,g.hp+dt*3.216) end
    -- Let the machinery wind up audibly before the lens engages the gears.
    if self.coreReady then self.warp=min(1.,self.warp+dt*spinUp) end
    local align=self.step==13 and rise(.42,2.31,self.timer) or self.coreReady and 1. or 0.
    g.network:turn(self.elapsed,.39*align+.61*rise(latch*spinUp,1.,self.warp))
    if not p.active then return end
    if self.up then
        if self.step==15 and not self.manual and (c.dx~=0 or c.dy~=0 or c.aim) then self.manual=self.timer end
        if self.step==15 and g.signals.ignited and
            (math.abs(c.dx)+math.abs(c.dy)>4 or c.x~=0 or c.z~=0 or c.jump) then
            g.homeward.steer=true
        end
        if self.step==16 and c.use and self.timer>1.6 and not self.reply then
            self.reply,self.replyHeading=self.timer,g.orbit.yaw
            -- The reply rises over the water. Keep its heading even if the
            -- player was inspecting the flowers at their feet.
            if g.song.completed>0 then g.orbit.pitch=min(g.orbit.pitch,3.2) end
            self.label=T"go.replied"
            self.subtitle,self.line="line.reply",4.4
            g:feedback("resolve",p:point(),"done.reply")
            g.report("VH/REPLY "..g.dial.passage)
        end
        self:ascend(g)
        return
    end
    if g.hp<=0 then
        if self.bay==0 then self:notify("toast.down",1.83) end
        self.bay=self.bay+dt
        if self.bay>1.83 then self:recover(g) end
        return
    end
    local q=p:point()
    local n=self.step
    self.edge=(p.submerged and n<6 and not g.damage.opened) or (not p.riding and n<=3 and q.z> -144)
    if self.edge or q.y< -30. or abs(q.x+26)>147 or q.z< -362 or q.z>264 then
        self.breakTime=self.breakTime+dt
        self.edge=true
        if self.breakTime>5.61 then self:recover(g) return end
    else self.breakTime=0. end
    if n==1 then
        g.pressure:sample(g,q)
        if g.pressure.wind>=1 then self:stage(g,2) end
    elseif n==2 and g.signals.lit.wind then
        self:stage(g,3)
    elseif n==3 and g.boarded then self:stage(g,4)
    elseif n==4 and p.riding and q.z> -62 then self:stage(g,5)
    elseif n==5 then
        if self.gust>0 then
            self.gust=self.gust+dt*(.86+.041*p.speed)
            if self.gust>=1 then
                g.damage:open()
                g:effect("unfurl",g.damage.lastHit,V.UP,1)
                g:feedback("resolve",g.damage.lastHit)
                self:stage(g,6)
            end
        elseif p.riding and g.signals:countPair("gate")==2 and self:within((g.damage.lock:LocalToWorld(V(0,2.65,-1.24))-q).length,23) then
            self.gust=.001
            g:feedback("engage",g.herd[1].bone.Saddle.worldPosition)
            if g.sound then g.sound:emit("ratchet",q,.67,.87) end
        end
    elseif n==6 then
        if p.riding and not p.jumping and q.z> -20 then p:release() end
        if p.submerged then self:stage(g,7)
        elseif g.weather.approachingBay and g.damage.door:WorldToLocal(q).z>1.48 then
            g.weather:revealBay()
        end
    elseif n==7 and answer then
        local d=g.dial
        g:feedback("resolve",d.buoy[answer].worldPosition,nil,true)
        g.gather:take(g,"letter",answer,d.buoy[answer].worldPosition)
        if d.received[1] and d.received[2] then
            self:stage(g,8)
            self:notify(d.passage~="" and {"toast.letters_passage","passage."..d.passage} or "toast.letters")
        else
            p.checkpoint=answer==1 and V(-40,-9.45,14) or V(-15,-6.52,30)
            self:notify(answer==1 and "toast.letter_west" or "toast.letter_east")
        end
        self.mail=answer
        self.subtitle=answer==1 and "line.letter_west" or "line.letter_east"
        self.line=5.84
    elseif n==8 and q.z>43 and abs(q.x+26)<15 then self:stage(g,9)
    elseif n==9 and g.signals.chartTime and g.signals.clock-g.signals.chartTime>=.77 and self:within((q+V.UP*.94-self.seed.worldPosition).length,2.48) then
        self.key=true
        self.seed.enabled=false
        for _,spark in ipairs(g.dial.sparks) do spark.enabled=false end
        g:effect("remember",self.seed.worldPosition,V.UP,1)
        g:feedback("resolve",self.seed.worldPosition,"done.core",true)
        g.gather:take(g,"gear",2,self.seed.worldPosition)
        g.report("VH/KIT prism and parasol acquired")
        self:stage(g,10)
    elseif n==10 and q.z>104 and g.duel.stem then self:stage(g,11)
    elseif n==11 and not p.submerged and q.z>169 then self:stage(g,12)
    elseif n==12 then
        if g.duel.cleared then self:stage(g,13)
        elseif g.pressure.count<3 then g.pressure:operate(g,c,dt) end
    elseif n==13 and c.use and self.key and self:within((q+V.UP-self.core).length,3.26) then
        g.dial.received[3]=true
        self.coreReady=true
        p.hold=1.532
        g:feedback("engage",self.core)
        self:stage(g,14)
    elseif n==14 and p.hold<=0 and (q-self.lift).length<2.29 and not p.jumping then
        self:stage(g,15)
        self:ascend(g)
        return
    end
    if self.step==14 and self.timer-dt<latch then
        local u=rise(.12,latch,self.timer)
        local seat=self.core+V.UP*1.04
        local grip=g.hero.bones.HandR.worldPosition+V.UP*.21
        local at=grip:Lerp(seat,u)+V.UP*(.64*sin(math.pi*u))
        self.lantern:SetWorldTransform(at,Q(-82*(1.-u),V.UP),.24+.44*u)
        self.lantern.enabled=true
        if self.timer>=latch then
            g:effect("splice",seat-V.UP*.62,V.UP,1)
            g:feedback("resolve",seat,"done.spindle")
        end
    end
    self:guide(g,q)
end
return J
