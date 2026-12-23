-- Walking, riding and buoyancy use the same metres and up axis. The skinned actor remains
-- independent of the collision body so neither a saddle nor a tilted dive rotates a capsule.
local V,Q=Vector3,Quaternion
local min,max,abs,sin=math.min,math.max,math.abs,math.sin
local landingTime=.245
local function clamp(a,l,h) return max(l,min(h,a)) end
local function damp(a,b,k,dt) return a+(b-a)*(1.-math.exp(-dt*k)) end
local function delta(a,b) return (b-a+180)%360-180 end
local function angle(yaw) return Q(yaw,V.UP) end
local function decay(a,dt) return max(0.,a-dt) end
---@class ArkPilot
---@field scene Scene
---@field root Node
---@field walk CharacterComponent
---@field controller KinematicCharacterController
---@field hull RigidBody
---@field physics PhysicsWorld
---@field pose ExpeditionPose
---@field orbit SurveyCamera
---@field ocean WaterWorld
---@field coast WorldTerrain
---@field mount WildMachine
---@field prev Vector3
---@field checkpoint Vector3
---@field inertia Vector3
---@field knock Vector3
---@field speed number
---@field yaw number
---@field slide number
---@field slideTap number
---@field heading number
---@field stop number
---@field air number
---@field landing number
---@field surface number
---@field age number
---@field depth number
---@field stagger number
---@field knockdown number
---@field roll table|nil
---@field resonating number
---@field hold number
---@field diveDelay number
---@field waterTime number
---@field dryBoost boolean
---@field approachGate boolean|nil
---@field bonuses table<string, number>
---@field fighting boolean
---@field drawingKit boolean|nil
---@field dodge number|nil
---@field undertow number
---@field tow number
---@field updraft boolean
---@field swimPitch number
---@field wade number
---@field shoreOffset Vector3
---@field platesPending boolean
---@field active boolean
---@field riding boolean
---@field submerged boolean
---@field crouched boolean
---@field aiming boolean
---@field bowAim boolean|nil
---@field jumping boolean
---@field locked boolean
---@field slid boolean
---@field didJump boolean
---@field mode string
---@field stance string
---@field event string
local P={}
P.__index=P

---@param scene Scene
---@param hero ExpeditionPose
---@param orbit SurveyCamera
function P.new(scene,hero,orbit)
    local p=hero.actor.position
    local self=setmetatable({
        scene=scene,pose=hero,orbit=orbit,ocean=scene:GetWaterWorld(),coast=hero.terrain,
        physics=scene:GetComponent("PhysicsWorld"),checkpoint=p,prev=p,
        platesPending=false,active=false,riding=false,submerged=false,locked=false,crouched=false,
        aiming=false,jumping=false,slid=false,didJump=false,falling=false,slideTap=0.,
        yaw=hero.actor.rotation.yawAngle,age=0.,speed=0.,slide=0.,heading=0.,stop=0.,air=0.,landing=0.,lock=0.,
        surface=0.,wet=0.,fall=0.,depth=0.,stagger=0.,knockdown=0.,resonating=0.,hold=0.,bonuses={},
        diveDelay=0.,waterTime=0.,dryBoost=false,tow=1.,updraft=false,swimPitch=0.,wade=0.,shoreOffset=V.ZERO,knock=V.ZERO,inertia=V.ZERO,stance="Ground",event="",mode="normal"
    },P)
    return self
end

function P:unlink()
    if self.root then self.root:Remove() end
end

---@param point Vector3
function P:ground(point,riding)
    self:unlink()
    self.wade=0.
    self.riding=riding==true
    self.locked=false
    self.active,self.submerged=true,false
    local n=self.scene:CreateChild("Navigator",LOCAL)
    n.position=point
    self.root=n
    local body=n:CreateComponent("RigidBody",LOCAL)
    body:SetCollisionLayerAndMask(CollisionLayerCharacter,CollisionMaskCharacter)
    body.mass=1
    body.linearFactor,body.angularFactor=V.ZERO,V.ZERO
    body.collisionEventMode=COLLISION_ALWAYS
    local shape=n:CreateComponent("CollisionShape",LOCAL)
    if riding then shape:SetCapsule(1.12,3.03,V(0,1.491,0))
    else shape:SetCapsule(.62,1.81,V(0,.876,0)) end
    local kcc=n:CreateComponent("KinematicCharacterController",LOCAL)
    kcc:SetCollisionLayerAndMask(CollisionLayerKinematic,CollisionMaskKinematic)
    kcc.stepHeight=riding and .566 or .407
    kcc.maxSlope=56
    kcc.jumpSpeed=riding and 8.8 or 7.64
    kcc.fallSpeed=42
    kcc.gravity=V(0,-19.26,0)
    kcc.gravityFactor=1.
    self.controller=kcc
    local walker=n:CreateComponent("CharacterComponent",LOCAL)
    self.walk=walker
    self.platesPending=true
    walker.airControlFactor=.69
    walker.airSpeedRatio=1.
    walker.enableWalkMode=false
    walker.autoRotateToMoveDir=false
    self.speed,self.slideTap=0.,0.
    self.roll=nil
    self.air,self.landing,self.slide,self.fall=0.,0.,0.,0.
    self.prev,self.inertia,self.knock=point,V.ZERO,V.ZERO
    self.crouched,self.aiming,self.jumping=false,false,false
end

---@param at Vector3
function P:water(at)
    if self.riding then
        self.mount.rider=false
        self.mount.speed=0.
        self.riding=false
    end
    self:unlink()
    local n=self.scene:CreateChild("Swimmer",LOCAL)
    n.position=at+V(0,.94,0)
    self.root=n
    local body=n:CreateComponent("RigidBody",LOCAL)
    body.mass=64
    body.collisionLayer=CollisionLayerCharacter
    body.collisionMask=CollisionLayerStatic|CollisionLayerPlatform|CollisionLayerRagdoll
    body.angularFactor=V.ZERO
    body.useGravity=false
    body.friction=.051
    body.restitution=.019
    body.ccdRadius=.26
    body.ccdMotionThreshold=.281
    n:CreateComponent("CollisionShape",LOCAL):SetSphere(.913)
    self.hull=body
    body.linearVelocity=V(self.inertia.x*.54,max(-8,self.inertia.y*.38),self.inertia.z*.54)
    self.submerged,self.crouched,self.aiming,self.jumping=true,false,false,false
    self.active=true
    self.speed,self.slide,self.waterTime=0.,0.,0.
    self.roll,self.knockdown=nil,0.
    self.swimPitch,self.wade=0.,0.
    self.diveDelay=.59
    self.event="splash"
end

---@param animal WildMachine
function P:board(animal)
    self.mount=animal
    animal.rider=true
    animal:signal(-1)
    self.yaw=animal.node.worldRotation.yawAngle
    self:ground(animal.node.worldPosition+V(0,.105,0),true)
    -- Boarding is resolved after the control update. Present the new pose
    -- in the same frame in which settle() attaches it to the socket.
    self.stance,self.mode,self.pose.touching="Saddle","ride",false
    self.event="mount"
end

function P:release()
    local animal=self.mount
    local p=self.root.position
    local dir=angle(self.yaw)*V.RIGHT
    local step=dir*1.443
    if p.z>=-128 and abs(p.x+26+step.x)>3.91 then step=-step end
    animal.rider=false
    animal.speed=0
    animal.lean=0
    self:ground(p+step+V(0,.219,0))
    self.stance,self.mode,self.pose.touching="Ground","normal",true
    self.event="dismount"
end

function P:point()
    if not self.active then return self.pose.actor.position end
    if self.submerged then return self.root.position-V(0,.94,0) end
    return self.root.position
end

function P:lift()
    self:unlink()
    self.root=self.scene:CreateChild("Passenger",LOCAL)
    self.locked=true
    self.roll,self.knockdown=nil,0.
    self.submerged,self.riding,self.aiming,self.jumping=false,false,false,false
    self.stance,self.mode,self.speed="Ground","lift",0.
    self.pose.touching=true
    self.pose.charging=0
end

function P:reset(p)
    if self.riding then self.mount.rider=false self.mount.speed=0 end
    self.locked=false
    self.yaw,self.orbit.yaw,self.orbit.pitch=0.,0.,7.
    self.stagger,self.resonating,self.hold=0.,0.,0.
    self.diveDelay,self.waterTime=0.,0.
    self.dryBoost,self.tow,self.updraft=false,1.,false
    self.undertow,self.fighting,self.dodge=0.,false,nil
    self.roll,self.knockdown=nil,0.
    self.stop,self.orbit.jiggle=0.,0.
    local loc=p or self.checkpoint
    self:ground(loc)
    if loc.y< -1 then self:water(loc) end
    self.pose.actor.position=loc
    for _,s in ipairs(self.pose.sims) do s:ResetDynamics() end
    self.event="restart"
end

function P:wave(p)
    local domain=self.ocean
    local sample=domain:SampleSurface(V(p.x,0,p.z),domain:GetTime())
    return sample:IsValid() and sample.position.y or 0.,sample
end

---@param c ArkCommand
function P:swim(dt,c)
    local p=self.hull.position
    self.aiming=c.aim or self.bowAim
    local sea,wave=self:wave(p)
    self.surface=damp(self.surface,sea,8,dt)
    self.depth=self.surface-p.y
    self.waterTime=self.waterTime+dt
    local forward=angle(self.orbit.yaw)
    local planar=forward*V(c.x,0,c.z)
    if planar.length>1 then planar=planar:Normalized() end
    local speed=self.depth>1.46 and 4.488*(self.bonuses.swim or 1.) or 3.622
    local wish=planar*(speed*self.tow)-V.FORWARD*(self.undertow or 0.)
    if planar.lengthSquared>.01 then
        local desired=math.deg(math.atan(planar.x,planar.z))
        self.yaw=self.yaw+damp(0,delta(self.yaw,desired),6.,dt)
    end
    local up=0.
    if c.boost then up=-3.53
    elseif c.up then up=3.889
    elseif self.updraft then up=3.14
    elseif self.depth>1.71 then
        local pitch=self.orbit.pitch
        if abs(pitch)>12 then up=-sin(math.rad(pitch))*c.z*2.991 end
    end
    if self.depth<1.079 and not c.boost then
        -- Treading sits lower than the travelling stroke. Track a small part of
        -- the unsmoothed surface to lift the head as a crest passes the shoulders.
        local trim=.448-.251*clamp((self.speed-1.1)/1.93,0.,1.)
        local ridingSea=self.depth+(sea-self.surface)*.41
        up=min(up+4,max(-4.8,(ridingSea-trim)*6.28))
    end
    -- Let the waves carry the shoulders when at the surface, retain inertia on a dive.
    local drift=wave.hasVelocity and wave.velocity or V.ZERO
    wish=wish+V(0,up,0)+drift*(clamp(1.-self.depth*.41,0.,1.)*.192)
    local body=self.hull
    local velocity=body.linearVelocity
    body.active=true
    body.linearVelocity=velocity:Lerp(wish+self.knock,1.-math.exp(-dt*(self.waterTime<.49 and 1.67 or 5.16)))
    self.speed=damp(self.speed,velocity.length,6,dt)
    -- Read the actual velocity after collisions. A treading swimmer stays upright,
    -- and buoyancy noise at the surface should not make her nod on every wave.
    local travel=math.sqrt(velocity.x*velocity.x+velocity.z*velocity.z)
    local slope=math.deg(math.atan(-velocity.y,max(1.18,travel)))
    local stroke=clamp((self.speed-1.47)/1.54,0.,1.)*clamp(self.waterTime*4.,0.,1.)
    local dive=clamp((self.depth-.61)*1.09,0.,1.)
    local breath=(1.-dive)*clamp(1.-self.depth*.36,.44,1.)
    if c.boost then breath=0. end
    local trim=clamp(slope*.91,-42.,54.)*dive-31.6*breath
    self.swimPitch=damp(self.swimPitch,trim*stroke,9.76,dt)
    if self.aiming then self.yaw=self.yaw+damp(0,delta(self.yaw,self.orbit.yaw),18.,dt) end
    self.mode=self.aiming and "aquatic" or (self.depth<1.28 and not c.boost) and "surf" or "dive"
    self.stance="Dive"
    if self.waterTime>.54 and p.y> -1.41 and not c.boost then
        local probe=V(p.x,p.y+.83,p.z)+planar*.44
        local ground=self.physics:RaycastSingle(Ray(probe,V.DOWN),2.31,CollisionLayerStatic)
        if ground.body and ground.normal.y>.437 and ground.position.y> -1.32 and
            ground.position.y<=p.y+.619 then
            -- Transfer the hull to the walking capsule immediately. Keep the
            -- visual pelvis continuous while the swimmer brings both feet down.
            local foot=ground.position+V(0,.212,0)
            self.shoreOffset=self:point()-foot
            self:ground(foot)
            self.wade=.18
            self.speed=travel
            self.stance,self.mode="Ground","normal"
            self.diveDelay=1.
            self.event="land"
        end
    end
end

---@param c ArkCommand
function P:stride(dt,c)
    local p=self.root.position
    local char=self.walk
    local ground=char.onGround
    -- The first physics step installs the controller's default body mask.
    -- Extend it once on touchdown. Leave the movement sweep's mask alone.
    if ground and self.platesPending then
        local shell=self.root:GetComponent("RigidBody")
        shell.collisionMask=shell.collisionMask|CollisionLayerRagdoll
        self.platesPending=false
    end
    local moving=c.x~=0 or c.z~=0
    local ride=self.riding
    self.slid=false
    -- A render frame may see several physics steps or the same step twice.
    self.didJump=char.jumpStarted or (char.jumping and not self.jumping)
    local interact=self.hold>0 or self.stagger>.282
    local sight=c.aim or self.bowAim
    local aim=not ride and (sight or self.fighting) and not interact
    self.aiming=aim or (ride and sight)
    local spin=self.orbit.yaw
    local heading=spin+math.deg(math.atan(c.x,c.z))
    if ride and c.z<0 then heading=spin-math.deg(math.atan(c.x,-c.z)) end
    local sprint=c.boost and moving and not aim and not interact and not (ride and sight)
    -- Start accelerating on press. Only a quick release commits to a slide.
    local onFoot=not ride and ground and not interact
    if not onFoot or not moving or aim or c.jump or c.crouch or self.slide>0 then
        self.slideTap=0.
    elseif c.burst then
        -- Shift tap is a roll (owned by CombatMove); C keeps the run slide.
        self.slideTap=0.
        self.crouched=false
    else
        self.slideTap=decay(self.slideTap,dt)
    end
    if onFoot then
        if self.slide<=0 and ((c.crouch and self.speed>=5.4) or (not c.boost and self.slideTap>0)) then
            self.slide=.79
            self.slideTap=0.
            self.heading=heading
            self.crouched=false
            self.slid=true
            self.event="slide"
        elseif c.crouch then self.crouched=not self.crouched
        elseif c.jump then self.crouched=false end
    end
    if ground then
        if self.air>.274 then
            -- Scale the same landing recoil by time airborne. No movement lock.
            self.landWeight=ride and 1. or clamp(.32+(self.air-.274)*1.16,.32,1.)
            self.landing=landingTime
            self.event="land"
        end
        self.jumping=false
        self.air=0.
    else
        self.air=self.air+dt
        self.jumping=self.air>.112 or char.jumping
    end
    local speed=ride and (sprint and 16.4 or 9.7) or self.crouched and 1.72 or
        aim and 1.91 or sprint and 7.61*(self.bonuses.sprint or 1.) or c.walk and 1.7 or 4.29
    if self.fighting then speed=c.aim and 2.67 or 4.62 end
    if ride and self.approachGate then
        -- The reins take tension over the final stretch, even at full gallop.
        speed=min(speed,4.6+max(0.,-p.z-51.)*.68)
    end
    if ride and sight then speed=3.24 end
    if not moving or interact then speed=0 end
    if self.roll then
        -- Keep the shoulder path fixed. From the first planted foot, blend
        -- into the requested stride instead of coming to a dead stop.
        local r=self.roll
        local exit=clamp((r.age-.49)/.11,0.,1.)
        local follow=moving and max(0.,math.cos(math.rad(delta(r.yaw,heading)))) or 0.
        r.runOut=exit*exit*(3.-2.*exit)*follow
        speed=r.speed+(min(3.4,speed)-r.speed)*r.runOut
        heading,moving=r.yaw,speed>.05
        self.heading=heading
        self.slide,self.slideTap,self.stop=0.,0.,0.
    elseif self.dodge then
        heading,moving,speed=self.dodge,true,11.8
    end
    if (self.knockdown or 0.)>0. then
        moving,speed=false,0.
        self.crouched=false
    end
    if ride and c.z<0 then speed=3.2 end
    if ride and self.approachGate and p.z>=-46. then
        -- Apply the brake along the bridge, never to a particular key.
        -- Let the mount turn in place, then ride back for a missed bell.
        local reverse=c.z<0 and 180. or 0.
        local intoGate=math.cos(math.rad(heading+reverse))>.01
        local turning=math.cos(math.rad(self.yaw+reverse))>.08
        if intoGate or turning then speed=0. end
    end
    if self.slide>0 then
        speed=3.86+self.slide*6.63
        heading=self.heading
        moving=true
    end
    -- Once a step has caught the landing, releasing input should brake
    -- that step, not restart the two-foot crouch halfway through recovery.
    local planted=self.landing>0 and not moving and (self.stance=="Land" or self.stance=="Leap" and self.speed<.57)
    local stride=ground and not (ride or aim or interact or self.crouched or c.jump or planted)
        and self.slide<=0 and self.stagger<=0 and self.wade<=0
    local previous,bearing=self.speed,self.yaw
    local facing=self.roll and self.roll.yaw or (aim and spin or heading)
    if self.roll and self.fighting and self.roll.age>.445 then facing=spin end
    -- Keep the reins independent of the lens. Only follow an over-the-
    -- shoulder turn once the rider runs out of comfortable torso rotation.
    local yawGap=delta(self.yaw,spin)
    local align=ride and sight and not moving and abs(yawGap)>18.
    if align then facing=spin-clamp(yawGap,-8.,8.) end
    if moving or aim or align or self.roll then
        local turn=delta(self.yaw,facing)
        local rate=self.roll and 980. or (ride and 189 or stride and 742 or 938)
        local turnRate=self.roll and 26. or (ride and 6. or 19.)
        self.yaw=self.yaw+clamp(damp(0,turn,turnRate,dt),-dt*rate,dt*rate)
        if ride then self.mount.lean=damp(self.mount.lean,clamp(turn/39,-1.,1.),7.5,dt) end
    end
    if self.roll then self.speed=speed
    elseif self.dodge then self.speed=11.8
    elseif stride then
        -- Brake along the incoming track until the hips cross the turn.
        -- A new input can redirect the very next step, even during a pivot.
        local errorAngle=moving and delta(self.yaw,heading) or 0.
        local limit=clamp((96.-abs(errorAngle))/68.,0.,1.)
        if limit==0. then heading=self.heading
        else heading=self.yaw+errorAngle*.36 end
        local brake=limit==0. and 64. or 26.+previous*1.85
        self.speed=previous+clamp(speed*limit-previous,-brake*dt,(16.+speed*1.55)*dt)
    else
        self.speed=damp(previous,speed,ride and 4.51 or 14.38,dt)
    end
    local balanceActive=stride or (ground and self.fighting and not sight and moving and not interact and
        self.slide<=0 and self.stagger<=0 and not self.roll and (self.knockdown or 0.)<=0)
    self.pose:balance(dt,balanceActive,self.speed-previous,self.yaw-bearing)
    if moving then self.heading=heading end
    local axis=ride and (self.yaw+(c.z<0 and 180 or 0)) or (self.roll and self.roll.yaw or self.heading)
    local drive=angle(axis)*V(0,0,self.speed)+self.knock
    if self.controller then
        local plunging=not ground and self.pose.combatMove and self.pose.combatMove.motion=="Plunge"
        self.controller.gravityFactor=plunging and 2.45 or 1.
    end
    char.runSpeed=drive.length
    local controls=char.controls
    controls.yaw=math.deg(math.atan(drive.x,drive.z))
    controls.pitch=0
    controls:Set(CTRL_FORWARD,drive.length>.104 and not self.locked)
    if self.didJump and self.stop>0 then self.stop=0. self.event="jump" end
    if c.jump and not interact and self.slide<=0 then self.stop=.161 end
    controls:Set(CTRL_JUMP,self.stop>0 and not self.locked)
    self.mode=ride and ((self.speed>12 and "gallop") or "ride") or (aim and "aiming")
        or self.slide>0 and "slide" or self.crouched and "crouch"
        or self.speed>5.6 and "sprint" or self.speed>2.35 and "jog"
        or self.resonating>0 and p.z< -167 and not self.orbit.herb and "offering" or "normal"
    if self.fighting then self.mode=self.drawingKit and "normal" or "duel"
    elseif ride and sight then self.mode="riderAim" end
    if self.roll then self.mode="roll" end
    self.stance=ride and "Saddle" or ((self.knockdown or 0.)>0 and "Hit") or (self.roll and "Ground") or self.stagger>0 and "Hit" or self.slide>0 and "Slide"
        or self.jumping and "Leap"
        or planted and "Land" or self.hold>0 and "Splice"
        or self.crouched and "Crouch" or "Ground"
    if p.y<2.1 and p.z<167 and self.diveDelay<=0 then
        local wave=self:wave(p)
        self.surface=wave
        if p.y+.99<self.surface then
            self:water(p)
            self.dryBoost=c.boost
            self.stance,self.mode="Dive","surf"
        end
    end
end

---@param c ArkCommand
function P:update(dt,c)
    self.event=""
    if not self.active then
        local point=self.pose.actor.worldPosition
        if not self.coast:IsCollisionReady(point) then return end
        self:ground(point+V(0,.114,0))
        if point.y< -1. then self:water(point) end
        self.event="arrive"
    end
    self.age=self.age+dt
    self.stop=decay(self.stop,dt)
    self.slide=decay(self.slide,dt)
    self.landing=decay(self.landing,dt)
    -- p.stagger and p.knockdown are decayed once per frame in CombatMove.step.
    self.hold=decay(self.hold,dt)
    self.resonating=decay(self.resonating,dt)
    self.diveDelay=decay(self.diveDelay,dt)
    self.wade=decay(self.wade,dt)
    self.knock=self.knock*math.exp(-dt*6.)
    if not self.locked then
        if self.submerged then self:swim(dt,c) else self:stride(dt,c) end
    end
    local hero=self.pose
    -- The capsule rises on jumpStarted, one step before onGround clears.
    hero.touching=not (self.riding or self.submerged or self.jumping or self.didJump) and self.wade<=0.
    hero.pitch=self.orbit.pitch
    hero.yaw=delta(self.yaw,self.orbit.yaw)
    hero.offer=self.resonating
    hero.impact=sin(math.pi*self.landing/landingTime)*(self.landWeight or 1.)
end

-- Resolve actual physics results before the camera. Seat and rider share the final animated hull pose.
function P:position(dt)
    if not self.active then return end
    local p=self:point()
    if dt>.0001 then self.inertia=(p-self.prev)*(1/dt) end
    self.prev=p
    local facing=angle(self.yaw)
    if self.riding then
        local deer=self.mount
        deer.node:SetWorldTransform(p,facing)
        deer.speed=math.min(18,self.inertia.length)
    elseif self.submerged then
        self.pose:stroke(p,facing,self.aiming and 0. or self.swimPitch)
    elseif self.wade>0. then
        local k=self.wade/.18
        k=k*k*(3.-2.*k)
        self.pose:stroke(p+self.shoreOffset*k,facing,self.swimPitch*k)
    else
        self.pose.actor:SetWorldTransform(p,facing)
    end
    self.orbit:follow(dt,p,self.mode,self.inertia,self.pose.impact)
end

function P:settle()
    if self.riding then
        local seat=self.mount.bone.Saddle
        local q=seat.worldRotation
        self.pose.actor:SetWorldTransform(seat.worldPosition-q*V(0,.873,0),q)
    end
end

function P:check()
    local p=self:point()
    local grounded=not self.locked and not self.submerged and self.walk.onGround
    return string.format("VH/PILOT %s xyz=(%.3f,%.3f,%.3f) speed=%.2f floor=%s pitch=%.1f yaw=%.1f depth=%.2f sea=%.3f camera=%.2f",
        self.stance,p.x,p.y,p.z,self.speed,tostring(grounded),self.orbit.pitch,self.orbit.yaw,self.depth,self.surface,self.orbit.distance)
end
return P
