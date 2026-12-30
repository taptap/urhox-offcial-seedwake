-- The same instance travels from the carrier to the hands and back.
-- The player receives the sword and canopy together at the submerged chart.
local R=require "Game.ParasolRig"
local rig=require "Game.PetalRig"
local combatPose=require "Game.CombatPose"
local V,Q=Vector3,Quaternion
-- Where the kit waits in the lamp room, from the core on its pedestal.
local C={berth=V(1.92,-.47,.21)}
C.__index=C

function C.new(scene,hero)
    local w=require("Game.Parasol").new(scene)
    local self=setmetatable({hero=hero,weapon=w,lift=0.},C)
    -- The folded canopy rests directly against the back. Its collision
    -- volume follows the chest only while the blade is docked.
    self.safety={}
    for _,sim in ipairs({hero.sims[1],hero.sims[2]}) do
        local limit=KawaiiPhysicsCapsuleLimit()
        limit.drivingBone=rig.name("Chest")
        local offset=R.packOffset+R.packAxis*(.448-R.packCentre)
        if sim==hero.sims[1] then offset=offset+V(0,0,-.075) end
        limit.offsetLocation=rig.offset("Chest",offset)
        limit.offsetRotation=rig.orientation("Chest",Q(V.FORWARD,R.packAxis))
        limit.length=.572
        local radius=sim==hero.sims[1] and .183 or .072
        local id=sim:GetNumCapsuleLimits()
        limit.radius=0.
        sim:AddCapsuleLimit(limit)
        self.safety[#self.safety+1]={sim=sim,id=id,limit=limit,radius=radius}
    end
    self.stowed=false
    self.motion=require("Game.ParasolMotion").new(hero,w)
    self:reset()
    return self
end

function C:reset()
    self.stowed=false
    for _,slot in ipairs(self.safety) do
        slot.limit.radius=0.
        assert(slot.sim:SetCapsuleLimit(slot.id,slot.limit))
    end
    self.lift,self.ready,self.blocking,self.cut,self.buffer=0.,false,false,false,0.
    self.plungeQueued,self.plungeRequest,self.grounded=nil,false,true
    self.handoff=nil
    self.motion:play("Ready")
    self.travel,self.motion.split,self.motion.unbrace=0.,0.,nil
    self.weapon:dock()
    self.weapon:fold(0.,0.,0.,0.)
    self.weapon:wake(0.,0.,false,0.)
    self.weapon.node:SetDeepEnabled(false)
    self.weapon.lastPoint,self.weapon.fall,self.weapon.lastTime=nil,nil,nil
    self.view="hidden"
end

function C:tick(dt,journey,draw,guard,attack,manual,quick)
    local w,m=self.weapon,self.motion
    local view=journey.key and "owned" or journey.step==9 and "case" or "hidden"
    if view~=self.view then
        if view=="owned" and self.view=="case" then
            self.handoff={position=w.node.worldPosition,rotation=w.node.worldRotation,time=0.}
        end
        if view~="owned" then
            w.node:SetDeepEnabled(view=="case")
            w.spray.node.enabled=false
        end
        self.view=view
    end
    self.ready,self.blocking,self.cut=false,false,false
    if self.grounded~=nil then m.onGround=self.grounded end
    if self.plungeRequest then
        self.plungeQueued=.75
        self.buffer=0.
        attack=false
    end
    self.plungeRequest=false
    if self.plungeQueued then
        self.plungeQueued=self.plungeQueued-dt
        if self.plungeQueued<=0. then self.plungeQueued=nil end
    end
    if view~="owned" then
        if view=="case" then
            w.node:SetWorldTransform(journey.seed.worldPosition+C.berth,Q(-84,0,0))
            w:hang(self.hero.elapsed)
        end
        return
    end
    if self.handoff then
        self.handoff.time=self.handoff.time+dt
        if self.handoff.time>=1.04 or draw then self.handoff=nil end
    end
    -- One reversible cursor. Cross the hand-off only once per step, even
    -- on slow frames. Attack contacts still run on the combat clock.
    self.buffer=attack and 1.35 or math.max(0.,self.buffer-dt)
    if not draw and m.name~="Ready" then
        if m.name=="Guard" or m.name=="Raise" or m.name=="Block" then
            m:lowerGuard()
        else
            m:tick(dt,false,false)
            return
        end
    end
    if m.unbrace then
        m.unbrace.progress=m.unbrace.progress+dt/.125
        if m.unbrace.progress>=1. then m.unbrace=nil
        elseif not draw then
            m.clock=m.clock+dt
            return
        end
    end
    local u=self.travel
    if draw then
        -- The guard takes the shorter inside line and needs a displayed
        -- braced frame before contact. A strike winds farther out to the right.
        local duration=manual and .76 or 1.07
        if quick then duration=guard and self.buffer==0. and .185 or .17 end
        u=math.min(1.,u+dt/duration)
    elseif u>0. then
        u=math.max(0.,u-dt/(manual and .67 or .77))
    else return end
    self.travel=u
    self.lift=math.min(1.,u/.5)
    local split=math.max(0.,(u-.5)/.5)
    if m.split>0. and split==0. then w:dock() end
    m.split=split
    -- Once the blade clears the runner, use the separation arc to wind
    -- the sword or brace the shield. Neither action can connect in transit.
    if not quick or not draw or self.plungeQueued then
        m.drawInto=nil
    elseif split>0. and u<1. and m.name=="Ready" and not m.drawInto then
        m.drawInto=self.buffer>0. and "Sweep" or guard and "Guard" or nil
    end
    if u==0. then
        w:fold(0.,0.,0.,m.clock)
        w:wake(0.,0.,false,m.clock)
    elseif u<1. then
        m.clock=m.clock+dt
    else
        self.ready=true
        local arrivingGuard=m.drawInto=="Guard"
        if self.plungeQueued and (m.name=="Ready" or m.name=="Guard" or
            (m.landed and (m.name=="Sweep" or m.name=="Lift") and m.age>.24)) then
            m:play("Plunge")
            self.plungeQueued=nil
            self.buffer=0.
            self.cut=false
        else
            self.cut=m:tick(dt,guard,self.buffer>0.)
            self.buffer=0.
        end
        -- Give the fully braced pose one render step before it can block.
        self.blocking=guard and not arrivingGuard and (m.name=="Guard" or m.name=="Block" or
            m.name=="Raise" and m.age>.11)
    end
end

-- The HUD selects immediately, but the outgoing rig owns the body until
-- it reaches its socket. Sample both animation cursors after BowRig.advance.
function C:wear(slot)
    local h,w=self.hero,self.weapon
    local bowOut=h.bowCarry>0. or h.draw>.001
    local sword=self.view=="owned" and (self.travel>0. or (slot==2 and not bowOut))
    if self.view=="owned" then
        if not sword then self.handoff=nil end
        if w.node.enabled~=sword then
            w.node:SetDeepEnabled(sword)
            w.spray.node.enabled=false
            w.lastPoint,w.fall,w.lastTime=nil,nil,nil
        end
    end
    -- The stand and the cabinet are world props until their pickups.
    if h.archery.armed then h.ink:equip(not sword) end
end

-- Lead with the shoulder, sink over the planted foot, then counterturn
-- as the blade clears. These offsets sit on top of the current stride.
function C:shift()
    local u=self.travel
    if u<=0. or u>=1. then return 0.,0. end
    local reach=math.sin(math.pi*math.min(1.,u/.61))^2
    local part=math.sin(math.pi*math.max(0.,(u-.47)/.53))^2
    return reach,part
end

function C:turn(reach,part)
    if reach+part<=0. then return end
    local h=self.hero
    local strength=h.state=="Dive" and .56 or 1.
    local yaw=(-24.*reach+13.*part)*strength
    local lean=(8.*reach+4.*part)*strength
    local roll=(6.*reach-3.*part)*strength
    local function offset(b,p,y,r)
        b.rotation=Q(p,y,r)*b.rotation
    end
    local b=h.bones
    offset(b.Spine,lean*.51,yaw*.31,roll*.45)
    offset(b.Ribs,lean*.31,yaw*.41,roll*.35)
    offset(b.Chest,lean*.18,yaw*.28,roll*.2)
    offset(b.Neck,1.6*reach,-yaw*.32,-roll*.35)
    offset(b.Head,3.*reach-lean*.69,-yaw*.42-6.*part,-roll*.42)
end

function C:pose()
    if self.view~="owned" then return end
    local h,w=self.hero,self.weapon
    local override=h.combatOverride
    local stowed=w.node.enabled and self.lift<=.32
    if self.stowed~=stowed then
        self.stowed=stowed
        for _,slot in ipairs(self.safety) do
            slot.limit.radius=stowed and slot.radius or 0.
            assert(slot.sim:SetCapsuleLimit(slot.id,slot.limit))
        end
    end
    if not w.node.enabled then return end
    local home,rot=w:socketOnBack(self.hero)
    if override and override.skipWeapon then
        if self.lift>=1. and w.node.enabled then
            combatPose.weapon(h,self,self.motion)
        else
            w.node:SetWorldTransform(home,rot)
            w:fold(0.,0.,0.,self.motion.clock)
            w:wake(0.,0.,false,self.motion.clock)
        end
    elseif self.handoff then
        local arc=self.handoff
        local u=arc.time/1.04
        local sweep=math.sin(math.pi*u)
        u=u*u*(3.-2.*u)
        local over=self.hero.actor.worldRight*(.44*sweep)+V.UP*(.54*sweep)
        w.node:SetWorldTransform(arc.position:Lerp(home,u)+over,arc.rotation:Slerp(rot,u))
    elseif self.lift==0. then
        w.node:SetWorldTransform(home,rot)
    elseif self.lift<1. then
        self.motion:transfer(self.lift,home,rot)
    else
        self.motion:apply()
    end
    -- Use the same clock when carrying, drawing, blocking or sheathing.
    w:hang(self.hero.elapsed)
end
return C
