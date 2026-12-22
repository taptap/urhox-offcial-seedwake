-- The socket origin is shared by the rigid sword and the umbrella receiver.
-- In the packed configuration the blade is the centre shaft. No duplicate
-- sword, hidden blade, replacement mesh or per-pose scaling is involved.
local R=require "Game.ParasolRig"
local V,Q=Vector3,Quaternion
local U={}
U.__index=U

function U.new(scene)
    local asset=assert(cache:GetResource("XMLFile","Prefabs/ParasolField.prefab"))
    local node=scene:InstantiateXML(asset:GetRoot(),V.ZERO,Q.IDENTITY,LOCAL)
    local mesh=node:GetComponent("AnimatedModel")
    local sail=node:GetChild("Mainsail"):GetComponent("StaticModel")
    local spray=node:GetChild("Spray"):GetComponent("StaticModel")
    local self=setmetatable({node=node,mesh=mesh,sail=sail,spray=spray,hinge={},brace={},bearing={}},U)
    assert(mesh.skeleton.numBones==2+2*R.bays and mesh.numGeometries==5,"Parasol binding")
    self.runner=mesh.skeleton:GetBone("Runner").node
    self.handle=assert(node:GetChild("Sword"))
    self.rail=assert(node:GetChild("ShieldRail"))
    self.mount=assert(node:GetChild("Scabbard"))
    self.socket=R.support
    for i=1,R.bays do
        self.hinge[i]=mesh.skeleton:GetBone("Rib"..i).node
        self.brace[i]=mesh.skeleton:GetBone("Brace"..i).node
        self.bearing[i]=R.bearing(i)
    end
    self:fold(0,0,0,0)
    return self
end

function U:dock()
    self.socket=R.support
    self.handle.position=V.ZERO
    self.handle.rotation=Q.IDENTITY
    self.mount.enabled=false
end

-- First translate the sword down its locked axis. Free rotation is allowed
-- only after the point has passed the aft lip of the sliding carriage.
function U:draw(palm,dir,offhand,plate,distance,free,socket)
    self.socket=socket
    local origin=palm-dir*R.handle
    if free then
        self.node:SetWorldTransform(offhand-plate*socket,plate)
        self.handle:SetWorldTransform(origin,dir)
    else
        self.node:SetWorldTransform(origin+dir*V(0,0,distance),dir)
        self.handle.rotation=Q.IDENTITY
        self.handle.position=V(0,0,-distance)
    end
end

-- Capture the torso after character animation and IK. The two pads of the
-- holster sit against the shoulder blades, independent of cape simulation.
function U:socketOnBack(hero)
    local chest=hero.bones.Chest
    local spine=chest.worldRotation
    local direction=R.packAxis
    local cross=V.FORWARD:CrossProduct(direction):Normalized()
    local orient=spine*Q(cross,direction:CrossProduct(cross),direction)
    local pad=chest.worldPosition+spine*R.packOffset
    return pad-orient*V(0,0,R.packCentre),orient
end

function U:fold(open,charge,burst,clock)
    local q=math.min(1.,math.max(0.,open))
    if q~=self.open then
        local a,b,z=R.link(q)
        self.runner.position=V(0,0,z)
        self.rail.position=self.runner.position
        for i=1,R.bays do
            self.hinge[i].rotation=self.bearing[i]*a
            self.brace[i].rotation=self.bearing[i]*b
        end
        self.open=q
    end
    self.sail:SetInstanceShaderParameter("sail_state",Vector4(q,charge,burst,clock))
end

function U:wake(phase,amount,hold,clock,rush)
    local spray=self.spray
    spray.node.enabled=amount>.001
    if not spray.node.enabled then self.origin=nil return end
    if hold or not self.origin then
        self.origin=self.node.worldPosition
        self.direction=self.node.worldRotation
    end
    spray.node:SetWorldTransform(self.origin,self.direction)
    spray:SetInstanceShaderParameter("pulse",Vector4(phase,amount,rush and 3 or hold and 1 or 0,clock))
    if hold then self.origin=nil end
end

function U:remove()
    if self.mount.parent~=self.node then self.mount:Remove() end
    self.node:Remove()
end
return U
