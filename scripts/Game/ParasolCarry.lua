-- The same instance travels from the carrier to the hands and back.
-- The player receives the sword and canopy together at the submerged chart.
local R=require "Game.ParasolRig"
local V,Q=Vector3,Quaternion
local C={}
C.__index=C

function C.new(scene,hero)
    local w=require("Game.Parasol").new(scene)
    local self=setmetatable({hero=hero,weapon=w,lift=0.},C)
    -- This capsule is attached to the chest, in the same frame as the
    -- visible clamps. Drop it when the weapon leaves the carrier.
    self.safety={}
    for _,sim in ipairs({hero.sims[1],hero.sims[2]}) do
        local limit=KawaiiPhysicsCapsuleLimit()
        limit.drivingBone="Chest"
        limit.offsetLocation=R.packOffset+R.packAxis*(.448-R.packCentre)
        limit.offsetRotation=Q(V.FORWARD,R.packAxis)
        limit.length=.572
        local radius=sim==hero.sims[1] and .116 or .091
        local id=sim:GetNumCapsuleLimits()
        limit.radius=0.
        sim:AddCapsuleLimit(limit)
        self.safety[#self.safety+1]={sim=sim,id=id,limit=limit,radius=radius}
    end
    self.stowed=false
    w.mount.enabled=true
    scene:AddChild(w.mount)
    local rig=w.mount:GetComponent("AnimatedModel").skeleton
    self.clasps={}
    for i=1,2 do
        self.clasps[i]={rig:GetBone("Port"..i).node,rig:GetBone("Starboard"..i).node}
    end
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
    self.handoff=nil
    self.motion:play("Ready")
    self.motion.split=0.
    self.weapon:dock()
    self.weapon:fold(0.,0.,0.,0.)
    self.weapon:wake(0.,0.,false,0.)
    self.weapon.node:SetDeepEnabled(false)
    self.weapon.mount.enabled=false
    self.view="hidden"
end

function C:tick(dt,journey,draw,guard,attack)
    local w,m=self.weapon,self.motion
    local view=journey.key and "owned" or journey.step==9 and "case" or "hidden"
    if view~=self.view then
        if view=="owned" and self.view=="case" then
            self.handoff={position=w.node.worldPosition,rotation=w.node.worldRotation,time=0.}
        end
        w.node:SetDeepEnabled(view~="hidden")
        w.mount.enabled=view=="owned"
        w.spray.node.enabled=false
        self.view=view
    end
    self.ready,self.blocking,self.cut=false,false,false
    if view~="owned" then
        if view=="case" then
            w.node:SetWorldTransform(journey.seed.worldPosition+V(1.05,-.47,.21),Q(-84,0,0))
        end
        return
    end
    if self.handoff then
        self.handoff.time=self.handoff.time+dt
        if self.handoff.time>=1.04 or draw then self.handoff=nil end
    end
    if not draw then
        self.buffer=0.
        if self.lift==0. then return end
        if m.name~="Ready" then
            m:tick(dt,false,false)
        elseif m.split>0. then
            m.split=math.max(0.,m.split-dt/.43)
        else
            self.lift=math.max(0.,self.lift-dt/.34)
            if self.lift==0. then
                w:dock()
                w:fold(0.,0.,0.,m.clock)
                w:wake(0.,0.,false,m.clock)
            end
        end
        return
    end
    if attack then self.buffer=1.35 end
    self.buffer=math.max(0.,self.buffer-dt)
    self.lift=math.min(1.,self.lift+dt/.48)
    if self.lift==1. then
        self.ready=m.split==1.
        self.cut=m:tick(dt,guard,self.buffer>0)
        if self.ready then self.buffer=0. end
        self.blocking=guard and self.ready and (m.name=="Guard" or m.name=="Block" or
            m.name=="Raise" and m.age>.11)
    end
end

function C:pose()
    if self.view~="owned" then return end
    local w=self.weapon
    local home,rot=w:socketOnBack(self.hero)
    local stowed=self.lift<.257
    if self.stowed~=stowed then
        self.stowed=stowed
        for _,slot in ipairs(self.safety) do
            slot.limit.radius=stowed and slot.radius or 0.
            assert(slot.sim:SetCapsuleLimit(slot.id,slot.limit))
        end
    end
    if self.handoff then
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
    w.mount.enabled=true
    w.mount:SetWorldTransform(home,rot)
    for i,pair in ipairs(self.clasps) do
        local t=math.min(1.,math.max(0.,(self.lift-.076-(i-1)*.028)/.092))
        local angle=104.*t*t*(3.-2.*t)
        pair[1].rotation=Q(-angle,V.FORWARD)
        pair[2].rotation=Q(angle,V.FORWARD)
    end
end
return C
