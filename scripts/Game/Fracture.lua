-- Spectral armour and the twenty-four Voronoi gate cells use the baked meshes as Bullet
-- bodies. Returning to a checkpoint restores their exact authored transforms and bone masks.
local V,Q=Vector3,Quaternion
local Ink=require "Game.Markings"
local Breakup=require "Game.Breakup"
local min,max,sin,cos=math.min,math.max,math.sin,math.cos

---@class TideFragment
---@field node Node
---@field rigid RigidBody
---@field spawn Vector3
---@field rotation Quaternion
---@field scale number
---@field wet boolean
---@field struck boolean
---@field permanent boolean
---@field age number
---@field filament Material|nil
---@field lift number
---@field fall number
---@field lastPosition Vector3
---@field sampleIndex integer

---@class ArkFracture
---@field scene Scene
---@field ocean WaterWorld
---@field trails ArkWakes
---@field points Vector3[]
---@field lock Node
---@field door Node
---@field scrap Node
---@field scutes TideFragment[]
---@field shards TideFragment[]
---@field failures {animal:WildMachine,origin:Vector3}[]
---@field stamps Node[]
---@field masks table<string,number>
---@field opened boolean
---@field floats integer
---@field splash Vector3
---@field plunge number
---@field delay number
---@field clatter number
---@field highWater integer
---@field wake integer
---@field lastHit Vector3
---@field report any
local F={}
F.__index=F
local function fragment(n,h,permanent)
    local b=n:GetComponent("RigidBody")
    return {node=n,rigid=b,spawn=n.worldPosition,rotation=n.worldRotation,scale=h,
        wet=false,struck=false,permanent=permanent,age=0.,lift=21.4,fall=0.,lastPosition=n.worldPosition,sampleIndex=0} --[[@as TideFragment]]
end

---@param scene Scene
---@param herd WildMachine[]
function F.new(scene,herd,report)
    local door=assert(scene:GetChild("Seal",true))
    local self=setmetatable({scene=scene,door=door,lock=door:GetChild("Lock"),
        trails=require("Game.Disturbance").new(scene),
        ocean=scene:GetWaterWorld(),scrap=scene:GetChild("PlateSample",true),
        points={},scutes={},shards={},failures={},stamps={},masks={},opened=false,floats=0,highWater=0,wake=0,
        splash=V.ZERO,plunge=0.,delay=0.,clatter=0.,report=report,lastHit=V.ZERO},F)
    for i=1,24 do self.scutes[i]=fragment(door:GetChild("Scute"..i),.41,true) end
    for _,a in ipairs(herd) do
        for i=1,#a.spec.plates do
            for _,tag in ipairs({"Plate","Tank"}) do
                local key=tag..i
                self.masks[a.kind..key]=a.mesh.skeleton:GetBone(key).collisionMask
            end
        end
    end
    return self
end

---@param a WildMachine
function F:hide(a,key,on)
    local part=a.mesh.skeleton:GetBone(key)
    part.collisionMask=on and 0 or self.masks[a.kind..key]
    local n=a.bone[key]
    n.scale=on and V(.00013,.00013,.00013) or V.ONE
    local decal=n:GetChild("Transfer")
    if decal then decal.enabled=not on end
end

---@param herd WildMachine[]
function F:restore(herd)
    self.trails:reset()
    for _,ink in ipairs(self.stamps) do ink:Remove() end
    for _,part in ipairs(self.shards) do
        if part.permanent then
            part.node.enabled=true
            local b=part.rigid
            b.linearVelocity,b.angularVelocity=V.ZERO,V.ZERO
            b.mass=0
            b:SetCollisionLayerAndMask(CollisionLayerStatic,CollisionMaskStatic)
            b:SetTransform(part.spawn,part.rotation)
            part.node:SetWorldTransform(part.spawn,part.rotation)
            part.age=0.
            part.wet,part.struck=false,false
        else part.node:Remove() end
    end
    self.shards,self.stamps,self.failures={},{},{}
    self.lock:SetDeepEnabled(true)
    self.plunge,self.delay,self.clatter=0.,0.,0.
    self.opened,self.floats,self.highWater,self.wake=false,0,0,0
    for _,a in ipairs(herd) do
        if a.wreck then
            for _,joint in ipairs(a.wreck) do
                local bone=joint.bone
                bone.node.position,bone.node.rotation=bone.initialPosition,bone.initialRotation
            end
            a.mesh.viewMask=0x200000
            if a.beam then a.beam.node:SetDeepEnabled(true) end
            a.light:SetShaderParameter("glow",Variant(1.))
            a.wreck=nil
        end
        for i=1,#a.spec.plates do
            self:hide(a,"Plate"..i,false)
            self:hide(a,"Tank"..i,false)
        end
        a.unclad,a.spent={},{}
        a.damage,a.defeated,a.recoil=0.,false,1.
    end
end

---@param part TideFragment
---@param impulse Vector3
---@param spin Vector3
function F:launch(part,mass,impulse,spin)
    local b=part.rigid
    -- Contact the player's rigid capsule. The KCC's movement cast must stay
    -- independent: loose pieces are pushed by the runner, not new stair treads.
    local mask=CollisionLayerStatic|CollisionLayerPlatform|CollisionLayerRagdoll|CollisionLayerCharacter
    b:SetCollisionLayerAndMask(CollisionLayerRagdoll,mask)
    b.friction=.61
    b.linearDamping=.067
    b.angularDamping=.137
    b.restitution=.294
    b.ccdRadius=min(.086,part.scale*.39)
    b.ccdMotionThreshold=min(.183,part.scale*.81)
    b.mass=mass
    b:ApplyImpulse(impulse*mass)
    b.angularVelocity=spin
    b.active=true
    self.shards[#self.shards+1]=part
end

---@param n Node
---@param velocity Vector3
---@param spin Vector3
function F:loose(n,radius,mass,velocity,spin)
    local part=fragment(n,radius,false)
    self:launch(part,mass,velocity,spin)
    part.rigid.angularDamping=.48
    return part
end

---@param ground Vector3
---@param normal Vector3
function F:scorch(ground,normal,diameter)
    local parent=self.scene:CreateChild("Char",LOCAL)
    parent.position=ground+normal*.026
    parent.rotation=Q(V.BACK,normal)
    Ink.print(parent,"Impact",V.ZERO,Q(#self.stamps*113,V.FORWARD),diameter,75)
    self.stamps[#self.stamps+1]=parent
    if #self.stamps>36 then table.remove(self.stamps,1):Remove() end
end

---@param center Vector3
function F:wave(center,radius,speed)
    for _,part in ipairs(self.shards) do
        local b=part.rigid
        local d=b.position-center
        if d.length<radius and d.length>.026 then
            b:ApplyImpulse((d:Normalized()+V.UP*.6)*(speed*b.mass*(1-d.length/radius)^2))
        end
    end
end

function F:open()
    if self.opened then return end
    self.lock:SetDeepEnabled(false)
    self.opened=true
    local p=self.lock:LocalToWorld(V(0,2.65,-.81))
    self.lastHit=p
    for i,part in ipairs(self.scutes) do
        local u=part.spawn-p
        local side=u.x>0 and 1 or -1
        local theta=i*16.57
        local v=V(side*(7.65-math.abs(u.x)*.615)+sin(theta),6.73+1.07*u.y+cos(theta)*3,
            (i%6==1 and -6.9 or 11.7)+sin(theta)*3.47)
        self:launch(part,1.53+cos(theta)*.383,v,V(cos(theta)*7.,sin(theta)*8.73,side*5.53))
    end
    self:wave(p,6.8,5.31)
    self:scorch(self.door.worldPosition+V(0,.024,-.92),V.UP,4.8)
    self.report("VH/FRACTURE Lock @ "..p:ToString().." cells="..#self.shards)
end

-- Resolve the glancing component against the moving socket, not the world axes.
---@param n Node
---@param hit Vector3|nil
local function impact(n,hit,size,charge)
    local d=hit and hit-n.worldPosition or V.ZERO
    local tangent=d-n.worldDirection*d:DotProduct(n.worldDirection)
    return tangent/max(size*.35,tangent.length),.56+.44*(charge or 1.)
end

---@param a WildMachine
---@param hit Vector3|nil
function F:detach(a,i,hit,charge)
    if a.unclad[i] or a.rider then return end
    local k="Plate"..i
    local n=a.bone[k]
    local rot,pos=n.worldRotation,n.worldPosition
    local size=a.spec.plates[i][4]
    local side=i%2==1 and -1 or 1
    self.lastHit=pos
    local part=self.scene:CreateChild("Delaminated",LOCAL)
    part:SetWorldTransform(pos,rot)
    part.scale=V.ONE*size
    local chip=self.scrap:GetComponent("StaticModel")
    local mesh=part:CreateComponent("StaticModel",LOCAL)
    mesh.model=chip.model
    for j=0,mesh:GetNumGeometries()-1 do assert(mesh:SetMaterial(j,chip:GetMaterial(j))) end
    mesh.drawDistance=124
    mesh.castShadows=true
    mesh.viewMask=1
    Ink.print(part,a.kind=="Keeper" and "K"..i or a.kind,V(0,.081,.154),Q(180,V.UP),.243,66)
    part:CreateComponent("RigidBody",LOCAL)
    local shape=part:CreateComponent("CollisionShape",LOCAL)
    shape:SetConvexHull(mesh.model,0)
    shape:SetMargin(.009*size)
    local tangent,power=impact(n,hit,size,charge)
    local kick=n.worldDirection*3.72+V.UP*2.53+rot*V(side*1.44,0,0)
    local spin=rot*V(-3.27,side*4.53,-side*2.57)+tangent:CrossProduct(n.worldDirection)*6
    local scute=self:loose(part,size*.187,1.31*size^3,(kick+tangent)*power,spin*power)
    a.unclad[i]=true
    a:flinch(i)
    self:hide(a,k,true)
    self.report("VH/FRACTURE "..a.kind.." "..k.." flying="..part.worldPosition:ToString())
    return scute
end

---@param a WildMachine
---@param hit Vector3|nil
function F:rupture(a,i,hit,charge)
    if not a.unclad[i] or a.spent[i] or a.rider then return end
    local k="Tank"..i
    local n=a.bone[k]
    local center=n.worldPosition
    self.lastHit=center
    local size=a.spec.plates[i][4]
    local tangent,power=impact(n,hit,size,charge)
    self:wave(center,8.2,5.2*power)
    Breakup.cell(self,n,size,tangent*1.72,power)
    self:hide(a,k,true)
    a.spent[i]=true
    a.damage=a.damage+1
    a:flinch(i)
    a.defeated=a.damage>=#a.spec.plates
    -- The first Sailhart carries the player across the bridge. Its saddle must survive.
    if a.defeated and a.node.name~="Sailhart" then
        self.failures[#self.failures+1]={animal=a,origin=center}
    end
    local h=self.scene:GetComponent("PhysicsWorld"):RaycastSingle(Ray(center,V.DOWN),9.2,CollisionLayerStatic)
    if h.body and center.y>0 then self:scorch(h.position,h.normal,size*(a.defeated and 3.67 or 2.1)) end
    self.report("VH/FRACTURE "..a.kind.." "..k.." rupture="..a.damage.." down="..tostring(a.defeated))
    return center
end

---@param swimmer Vector3|nil
---@return RigidBody|nil, number|nil
function F:update(dt,swimmer)
    local trails=self.trails
    self.plunge=0.
    self.delay=max(0.,self.delay-dt)
    -- Let the final hit load the joints before the weight of the hull takes over.
    for i=#self.failures,1,-1 do
        local failure=self.failures[i]
        if failure.animal.recoil>=.16 then
            Breakup.collapse(self,failure.animal,failure.origin)
            table.remove(self.failures,i)
        end
    end
    if #self.shards==0 and not swimmer and trails.count==0 and not trails.heads[0] then return end
    local floats=0
    local ocean=self.ocean
    local clock=trails.now
    local contact=0.
    if swimmer and swimmer.y> -4.6 and swimmer.y<3.14 then
        local surface=ocean:SampleSurface(V(swimmer.x,0,swimmer.z),clock)
        if surface:IsValid() then
            local immersion=surface.position.y-swimmer.y
            contact=min(1.,(immersion+.11)*3.42,(2.59-immersion)*1.68)
        end
    end
    trails:touch(0,swimmer or V.ZERO,contact)
    -- Take one snapshot in fragment order. A submerged fragment and its foam
    -- must see the very same crest, including when the seal first breaks up.
    local points=self.points
    local count=0
    for _,part in ipairs(self.shards) do
        local p=part.rigid.position
        part.lastPosition=p
        if p.y<4.5 and p.z<161 then
            count=count+1
            points[count]=V(p.x,0,p.z)
            part.sampleIndex=count
        else
            part.sampleIndex=0
        end
    end
    for i=#points,count+1,-1 do points[i]=nil end
    ---@type WaterSurfaceSample[]|nil
    local waves=count>0 and ocean:SampleSurfaces(points,clock) or nil
    self.clatter=max(0.,self.clatter-dt)
    local hardest=0.
    ---@type RigidBody|nil
    local landing
    for i,part in ipairs(self.shards) do
        part.age=part.age+dt
        if part.filament then
            local glow=max(0.,1.-part.age/.85)
            part.filament:SetShaderParameter("glow",Variant(glow*glow))
            if glow==0 then part.filament=nil end
        end
        local b=part.rigid
        local p=part.lastPosition
        local breaking=0.
        if waves and part.sampleIndex>0 then
            local wave=waves[part.sampleIndex]
            if wave:IsValid() then
                local f=min(1.,max(0.,(wave.position.y-p.y+part.scale)/(2*part.scale)))
                if f>0. then
                    breaking=min(1.,4.*f,4.*(1.-f))
                    if not part.wet then
                        self.wake=self.wake+1
                        part.wet=true
                        -- A first, fast crossing makes one spray crown. Skimming
                        -- pieces keep their small wakes but don't replay the splash.
                        local down=-b.linearVelocity.y
                        if down>max(4.,self.plunge) and self.delay==0. then
                            self.splash,self.plunge=wave.position,down
                        end
                    end
                    ---@type Vector3
                    local velocity=wave.hasVelocity and wave.velocity or V.ZERO
                    local drift=velocity*.76-b.linearVelocity
                    local force=V(drift.x*2.04,drift.y*5.85+part.lift,drift.z*2.04)*f
                    b.active=true
                    b:ApplyForce(force*b.mass)
                    b.angularDamping=.92
                    floats=floats+1
                end
            end
        end
        -- Only sound a landing on actual contact, not on launch or water entry.
        if not part.permanent and not part.wet and not part.struck and part.age<5. then
            local down=-b.linearVelocity.y
            if part.fall>2. and part.fall-down>1.6 and #b.physicsWorld:GetCollidingBodies(b)>0 then
                part.struck=true
                local impact=part.fall*math.sqrt(b.mass)
                if self.clatter==0. and impact>hardest then landing,hardest=b,impact end
            end
            part.fall=down
        end
        trails:touch(i,p,breaking)
    end
    if floats>self.highWater then
        self.highWater=floats
        self.report("VH/FLOATING now="..floats.." entered="..self.wake)
    end
    self.floats=floats
    if self.plunge>0. then self.delay=.172 end
    if landing then self.clatter=.093 return landing,min(1.,hardest*.081) end
end

-- The player capsule follows the controller. Only an actual contact with a
-- released plate can make a metallic step. Let Bullet handle all the motion.
---@param pilot ArkPilot
function F:clank(pilot)
    if not self.opened or not pilot.active or pilot.locked or pilot.submerged then return end
    local q=pilot.root.position
    if math.abs(q.z-self.door.worldPosition.z)>36. then return end
    local capsule=pilot.root:GetComponent("RigidBody")
    for _,body in ipairs(pilot.physics:GetCollidingBodies(capsule)) do
        local index=tonumber(body.node.name:match("^Scute(%d+)$") or "")
        local part=index and self.scutes[index]
        if part and not part.struck then
            part.struck=true
            return body
        end
    end
end
return F
