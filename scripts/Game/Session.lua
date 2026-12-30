local V=Vector3
local Command=require "Game.Command"
local Pilot=require "Game.Pilot"
local Orbit=require "Game.Orbit"
local Sentry=require "Game.Sentry"
local Meadow=require "Game.Meadow"
local KeeperBody=require "Game.KeeperBody"
local Save=require "Game.Save"
local Settings=require "Game.Settings"
---@class ArkSession
---@field scene Scene
---@field journey IslandVoyage
---@field signals table
---@field duel table
---@field keeps table
---@field gather table
---@field song table
---@field homeward ChannelCrossing
---@field flowers Wildflowers
---@field dial SignalDial
---@field network SignalNetwork
---@field player ArkPilot
---@field orbit SurveyCamera
---@field weather ArkWeather
---@field herd WildMachine[]
---@field puffers PufferShoals
---@field hero ExpeditionPose
---@field sentries WildSentry[]
---@field fx ArkSurge
---@field damage ArkFracture
---@field pressure Pressure
---@field focus FocusProjector
---@field boarded boolean
---@field adjacent number
---@field hp number
---@field bruise number
---@field hurt number
---@field visor ExpeditionConsole|nil
---@field sound CompositeAudio|nil
---@field driver any plays instead of a person, only in developer runs
---@field arrival Arrival|nil
---@field entryHeld ArkCommand|nil
---@field report any
---@field age number
---@field traceTime number
---@field interactive boolean
---@field suspended boolean
---@field exiting boolean
local G={}
G.__index=G

-- What a person gets. A developer run chooses its own set in _proc/Bench.lua.
local played={interactive=true,intro=true,menu=true,visor=true}

---@param stage GameStage
---@param run table|nil
function G.new(stage,run)
    run=run or played
    local scene,hero,weather,animals,report=stage.scene,stage.hero,stage.weather,stage.herd,stage.report
    weather:exposure(false)
    hero.carry=require("Game.ParasolCarry").new(scene,hero)
    local orbit=Orbit.new(scene,weather.camera,hero.actor)
    local player=Pilot.new(scene,hero,orbit)
    ---@type ArkSession
    local self=setmetatable({network=stage.network,scene=scene,driver=run.driver,player=player,orbit=orbit,hero=hero,weather=weather,
        sentries={},boarded=false,adjacent=0.,hp=100.,bruise=0.,hurt=0.,
        herd=animals,interactive=run.interactive,report=report,age=0.,traceTime=0.,suspended=false,exiting=false},G)
    self.focus=require("Game.Focus").field(weather)
    for i,a in ipairs(animals) do self.sentries[i]=Sentry.new(scene,a,i) end
    self.puffers=require("Game.Puffers").new(scene)
    local works=require("Game.Lampworks").new(scene)
    self.fx=require("Game.Surge").new(scene,weather,hero.ink:projectile(scene))
    self.damage=require("Game.Fracture").new(scene,animals,report)
    self.flowers=require("Game.Flora").new(scene)
    self.pressure=require("Game.Pressure").new(scene)
    self.dial=require("Game.Resonance").new(scene)
    self.journey=require("Game.Voyage").new(scene,hero.actor.worldPosition)
    self.homeward=require("Game.Homeward").new(scene)
    self.homeward.intro=run.intro or false
    self.signals=require("Game.Signals").new(self,works)
    self.hero.archery=self.signals
    report(("VH/WEAPONS sail=%s bones=%d bow=%s joints=%d avatar=%d"):format(
        hero.carry.weapon.mesh.model.name,hero.carry.weapon.mesh.skeleton.numBones,
        hero.ink.mesh.model.name,hero.ink.mesh.skeleton.numBones,hero.mesh.skeleton.numBones))
    self.duel=require("Game.Interlock").new(self,works)
    self.gather=require("Game.Gather").new(works)
    self.keeps=require("Game.Keepsakes").new(self,works)
    self.song=require("Game.Songlines").new(self,works)
    self.sound=require("Game.Sound.Soundscape").new(self)
    self.journey:stage(self,1)
    if run.visor then
        self.visor=require("Game.Interface.Console").new(self)
        self.arrival=require("Game.Interface.Arrival").new(self,run.menu,stage.film)
    end
    if self.interactive then Command.cursor(self.arrival.menu) end
    return self
end

-- The window lost focus. Open the pause menu, unless a menu is already up.
function G:rest()
    if self.visor and not self.arrival and not self.suspended and not self.orbit.free then self.visor:panels(false,true) end
end

-- Leave the voyage for the title. The save already holds everything earned.
function G:home()
    Save.flush(self)
    self.orbit.free=false
    self.suspended=false
    self.arrival=require("Game.Interface.Arrival").back(self)
    Command.cursor(true)
end

function G:effect(kind,point,dir,value)
    self.fx:play(kind,point,dir,value)
    if self.sound then self.sound:play(kind,point,value) end
end

-- Only a confirmed change in the world can play the resolving note. Delayed
-- machinery answers the input first, even while it still needs the player to move.
---@param kind "approach"|"engage"|"resolve"
---@param point Vector3
---@param receipt? string
---@param customSound? boolean
---@param customVisual? boolean
function G:feedback(kind,point,receipt,customSound,customVisual)
    local j=self.journey
    if kind=="approach" then
        if j.elapsed-j.arrived<1.1 then return end
        j.arrived=j.elapsed
    elseif kind=="resolve" then
        j.confirmed,j.receipt=j.elapsed,receipt or ""
        Save.touch()
    end
    local strength=kind=="resolve" and .48 or kind=="engage" and .34 or .19
    self.orbit.jiggle=math.max(self.orbit.jiggle,strength)
    local accepted=sdk and sdk.VibrateShort and sdk:VibrateShort(kind=="resolve" and "medium" or "light") or false
    if not customVisual then self.fx:play(kind,point,V.UP,1) end
    if not customSound and self.sound then self.sound:play(kind,point,1) end
    if self.driver then
        self.report(string.format("VH/CUE %.3f step=%d %s haptic=%s %s",j.elapsed,j.step,kind,tostring(accepted),receipt or ""))
    end
end

function G:actions(dt)
    if self.driver then return self.driver:read(self,dt) end
    if not self.interactive then return Command.neutral() end
    local c=Command.read()
    local held=self.entryHeld
    if held then
        -- Consume only the title inputs that are still held. A new press can
        -- skip the opening immediately after the mouse changes to relative mode.
        if held.z~=0 and held.z==c.z then c.z=0 else held.z=0 end
        held.fire=held.fire and c.fire and not c.press
        held.aim=held.aim and c.aim
        held.up=held.up and c.up and not c.jump
        if held.fire then c.fire=false end
        if held.aim then c.aim=false end
        if held.up then c.up=false end
        if self.visor.block>0 then return Command.neutral() end
        if held.z==0 and not held.fire and not held.aim and not held.up then self.entryHeld=nil end
    end
    return c
end

---@param c ArkCommand
function G:sentry(dt,c)
    local p=self.player
    if not p.active then return end
    local q=p:point()
    self.bruise=math.max(0.,self.bruise-dt)
    self.hurt=math.max(0.,self.hurt-dt)
    self.adjacent=(q-self.herd[1].node.worldPosition).length
    if c.use and not p.locked and self.journey.step<7 then
        local rider=self.sentries[1]
        if p.riding and not p.jumping and self.journey.step~=5 then
            p:release()
        elseif not p.riding and self.journey.step>=3 and not p.submerged and self.journey:within(self.adjacent,3.46) then
            rider.owned=true
            self.boarded=true
            p:board(rider.animal)
            self:feedback("resolve",rider.animal.bone.Saddle.worldPosition,"done.mounted")
            c.use=false
        end
    end
    for i,watch in ipairs(self.sentries) do
        if i==3 and self.journey.step==12 and self.pressure.count==3 then
            self.duel:drive(self,watch,dt)
        elseif i==1 and self.journey.step<=2 then
            watch.event=""
            watch.animal.speed=0.
        else
            watch:update(dt,p,self.journey.step,self.pressure)
        end
        if watch.event~="" then
            if watch.event=="strike" then self.pressure:discharge(self) end
            self:effect(watch.event,watch.animal:cuePoint(watch.event),V.UP,watch.id)
            if self.driver then
                self.report(string.format("VH/SENTRY t=%.2f id=%d alert=%d event=%s advance=%.2f",self.age,
                    i,watch.animal.alert,watch.event,watch.meter))
            end
        end
    end
end

function G:update(dt)
    if self.arrival and not self.arrival.ready then
        self.arrival:step(self,dt)
        return
    end
    self.age=self.age+dt
    Save.update(self,dt)
    local c=self:actions(dt)
    local acting=c.weapon or c.wheel~=0 or c.inspect or c.menu or c.free or c.press or c.fire or c.x~=0 or c.z~=0 or c.scan or c.aim or c.jump
        or c.reset or c.botany or c.crouch or c.use or math.abs(c.dx)+math.abs(c.dy)>3
    if acting then self.homeward.intro=false end
    if self.arrival then
        local a=self.arrival
        a.tick=a.tick+dt
        a.reveal=a.reveal+dt
        if a.reveal>=.71 or acting then self.arrival=nil end
    end
    local orbit,p=self.orbit,self.player
    if self.visor then c=self.visor:update(dt,c) end
    orbit:look(dt,c)
    if self.suspended or orbit.free then
        self.focus:update(dt)
        self.fx:update(dt,p,self.sentries[3],true)
        return
    end
    if c.reset then self.journey:recover(self) c=Command.neutral() c.reset=true end
    if self.hp<=0 then c=Command.neutral() end
    if p.dryBoost then
        p.dryBoost=c.boost
        c.boost=false
    end
    if p.active then
        self.song:command(self,c)
        p.approachGate=p.riding and self.journey.step==5 and self.journey.gust<=0
        self.duel:input(self,c,dt)
        self.signals:update(self,c,dt)
    end
    if self.pressure.pending~=0 or self.journey.gust>0 or self.signals.drawing or self.duel.active then c.scan=false end
    if self.duel.active then c.botany=false end
    if c.scan and not p.locked then
        self.weather:ping(p:point()+V(0,1,0))
        p.resonating=1.1
        self:effect("scan",p:point()+V.UP,V.ZERO,1)
    end
    p.bowAim=self.signals.drawing
    self.flowers:attend(self,c,dt)
    local letter=self.dial:swim(self,c,dt)
    if p.submerged and self.signals.turbo>0 then p.tow=math.max(p.tow,1.97) end
    p:update(dt,c)
    if not p.locked and not self.suspended and not orbit.free then self:sentry(dt,c) end
    KeeperBody.update(self,dt)
    local dive=p.active and p.submerged and not p.locked and self.hp>0
    self.puffers:update(self.age,dt,dive and p.root.position or nil,self)
    self.dial:turn(self.age)
    self.focus:update(dt)
    if self.hp>0 and not p.locked and not self.duel.active and not self.duel.melee and not self.signals.focus
        and not self.signals.down and self.signals.loose<=0. then
        self.focus:observe(self,dt)
    else self.focus.framed=nil end
    if p.active and self.hp>0 then
        self.duel:deck(self)
        if self.duel.active then self.duel:fight(self,dt) end
    end
    local debris=self.damage
    debris.trails:begin(self.weather.ocean:GetTime())
    local landing,weight=debris:update(dt,p.submerged and p:point() or nil)
    if landing and weight and self.sound then
        self.sound:emit("clang",landing.position,.12+.53*weight,1.21-.71*weight)
    end
    if debris.plunge>0 then
        local strength=math.min(1.,debris.plunge/19.)
        self.fx:burst("Spray",debris.splash,.37+.45*strength)
        if self.sound then self.sound:emit("paddle",debris.splash,.35+.38*strength,.71) end
        if self.driver then self.report(string.format("VH/SPRAY down=%.2f at=%s",debris.plunge,debris.splash:ToString())) end
    end
    if self.journey.step==6 then
        local part=debris:clank(p)
        if part then
            local k=math.min(1.,.083*(part.linearVelocity.length+p.speed))
            if self.sound then self.sound:emit("clang",part.position,.063+.177*k,.482+part.mass*.102) end
            if self.driver then
                self.report(string.format("VH/CONTACT part=%s player=%s piece=%s velocity=%s",
                    part.node.name,p.root.position:ToString(),part.position:ToString(),part.linearVelocity:ToString()))
            end
        end
    end
    self.journey:update(self,c,dt,letter)
    self.homeward:update(self,c,dt)
    self.keeps:update(self,dt)
    self.song:update(self,dt,c)
    self.journey:achievements(self,dt)
    debris.trails:apply()
    local deer=self.herd[1]
    local wind=self.journey.gust
    if wind>0 then deer.listen=math.sin(math.pi*wind) end
    local line=self.journey.step==5 and (1.-deer.listen) or 0.
    local rate=1.-math.exp(-dt*7.6)
    -- Ease the sails down around the rider's line of sight. Leave the
    -- independent release of each sheet and the gate stroke intact.
    local aimTrim=p.riding and self.signals.drawing and wind==0 and
        math.min(1.,.22+math.abs(self.hero.yaw)/47.+math.max(0.,orbit.pitch-6.)*.032) or 0.
    local trim=deer.aimTrim or 0.
    deer.aimTrim=trim+(aimTrim-trim)*(1.-math.exp(-dt*9.))
    deer.portSheet=deer.portSheet+((self.signals.lit.gate1 and line or 0.)-deer.portSheet)*rate
    deer.starboardSheet=deer.starboardSheet+((self.signals.lit.gate2 and line or 0.)-deer.starboardSheet)*rate
    if p.event~="" then
        local weight=p.event=="land" and (p.landWeight or 1.) or 1.
        self:effect(p.event,p:point()+V.UP*.49,V.ZERO,weight)
        if p.event=="land" and weight>.55 and p:point().z< -128.34 and not p.riding then
            self.fx:burst("Scuff",p:point()+V.UP*.035,.6*weight)
        end
    end
    self.fx:update(dt,p,self.sentries[3])
    local j,bow=self.journey,self.signals
    if self.duel.active and self.duel.warn>0 then
        self.fx:warnAt(self.duel.mark+V.UP*.075,self.duel.radius,self.duel.warn)
    end
    -- Bring the bow back as the lift clears the shaft. The reveal and the
    -- hand-off to player aiming are separate beats. Only input releases a shot.
    local ready=j.step==15 and j.timer>8.4 and not bow.ignited and not bow.stowed
    local aiming=bow.drawing and self.hp>0
    local stance=p.stance
    self.hero.observing=p.aiming and not aiming and not self.duel.melee
    self.hero.bowFrame=aiming and Quaternion(orbit.pitch,orbit.yaw,0.) or
        ready and Quaternion(6.,p.yaw,0.) or nil
    bow.ready=ready
    self.hero.charging=aiming and (.18+.82*bow.charge) or ready and .12 or 0.
    -- Moving, airborne and seated poses keep their leg tracks. The
    -- upper-body solver follows the same bow frame in every stance.
    if (aiming or ready) and stance=="Ground" and (p.speed<.26 or j.up) then
        stance=bow.loose>0 and "Release" or "Draw"
    end
    if aiming and j.up then p.yaw=orbit.yaw end
    self.hero:animate(dt,stance,p.speed,self.weather.storm)
    self.hero.carry:wear(self.duel.slot)
end

-- The animation is sampled. Solve the limbs, then the weapons in the hands.
function G:pose()
    self.hero:ik(self.weather)
    self.hero.carry:pose()
    self.duel:blade(self)
end

function G:close()
    if self.sound then self.sound:close() end
    if self.visor then self.visor:close() end
end

function G:after(dt)
    if self.arrival and not self.arrival.ready then return end
    local p=self.player
    if self.sound then self.sound:update(dt) end
    if self.orbit.free then self.keeps:present(self) return end
    if self.suspended then return end
    -- Frame the floor while the wheel winds up without steering movement.
    local j,cam=self.journey,self.orbit
    local waiting=j.step==12 and j.progress~=nil and not p.aiming and not self.duel.active
    cam.overview=cam.overview+((waiting and 1. or 0.)-cam.overview)*(1.-math.exp(-5.4*dt))
    cam.perched=p.riding and self.hero.rest>.76 and not p.jumping
    cam.followShot=p.riding and self.signals.confirmed and self.signals.hitTime>.035
    p:position(dt)
    cam:clearSaddle(self,dt)
    if self.homeward.filming or self.homeward.resting then self.homeward:frame(self)
    elseif j.step==14 and p.hold>0 then cam:insert(j)
    elseif j.step==15 then
        cam:crane(j)
        self.homeward:followSignal(self)
    end
    if self.duel.active then self.duel:frame(self,dt) end
    self.keeps:present(self)
    if j.up then self.keeps:reunion(self) end
    local at=p:point()
    for _,a in ipairs(self.herd) do
        a:pose(dt)
        self.fx:motion(a,at,dt)
    end
    p:settle()
    KeeperBody.present(self,dt)
    if self.driver and self.driver.frameProfile then self.driver:frameProfile(self) end
    self.signals.light:tick(self,dt)
    self.gather:update(self,dt)
    self.fx:footfalls(self.hero,self.pressure)
    self.pressure:update(self,dt)
    Meadow.brush(dt,self.hero,self.herd)
    if p.active and self.driver and (self.age>=self.traceTime or p.event~="") then
        local trails=self.damage.trails
        self.report(string.format("T%.2f %s %s wakes=%d/%d",self.age,p.event,p:check(),trails.fromBody,trails.count))
        if self.fx.births>0 then self.report(self.fx:check()) end
        self.traceTime=self.age+.389
    end
end
return G
