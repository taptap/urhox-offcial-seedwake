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
    local self=setmetatable({node=node,mesh=mesh,sail=sail,spray=spray,hinge={},brace={},clip={},bearing={}},U)
    self.lock=mesh.skeleton:GetBone("Shaft").node
    self.pendant=assert(node:GetChild("GuardPendant"))
    assert(mesh.skeleton.numBones==2+3*R.bays and mesh.numGeometries==4,"Parasol binding")
    self.runner=mesh.skeleton:GetBone("Runner").node
    self.handle=assert(node:GetChild("Sword"))
    self.rail=assert(node:GetChild("ShieldRail"))
    self.socket=R.support
    for i=1,R.bays do
        self.hinge[i]=mesh.skeleton:GetBone("Rib"..i).node
        self.brace[i]=mesh.skeleton:GetBone("Brace"..i).node
        self.clip[i]=mesh.skeleton:GetBone("Clip"..i).node
        self.bearing[i]=R.bearing(i)
    end
    self:fold(0,0,0,0)
    return self
end

function U:dock()
    self.socket=R.support
    self.handle.position=V.ZERO
    self.handle.rotation=Q.IDENTITY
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

-- Measure the chest after animation and IK. This socket has no visible
-- carrier and is independent of the moving hair and cloth chains.
function U:socketOnBack(hero)
    local chest=hero.bones.Chest
    local spine=chest.worldRotation
    local direction=R.packAxis
    local cross=V.FORWARD:CrossProduct(direction):Normalized()
    local orient=spine*Q(cross,direction:CrossProduct(cross),direction)
    local pad=chest.worldPosition+spine*R.packOffset
    return pad-orient*V(0,0,R.packCentre),orient
end

-- The rosette turns with the runner and ribs. The knuckles follow a single
-- common cam, so a reversal can sample exactly the same assembly in reverse.
function U:fold(open,charge,burst,clock)
    local q=math.min(1.,math.max(0.,open))
    if q~=self.open then
        local a,b,z,hub,crown,retract=R.link(q)
        local root=V(hub,0,crown)
        local shoe=V(0,0,-.031*retract)
        local clocking=R.clock(q)
        self.lock.rotation=clocking
        self.sail.node.rotation=clocking
        self.runner.position=V(0,0,z)
        self.rail.position=self.runner.position
        for i=1,R.bays do
            self.hinge[i].position=self.bearing[i]*root
            self.hinge[i].rotation=self.bearing[i]*a
            self.clip[i].position=shoe
            self.brace[i].rotation=self.bearing[i]*b
        end
        self.open=q
    end
    self.sail:SetInstanceShaderParameter("sail_state",Vector4(q,charge,burst,clock))
end

-- Pendulum anchored to the same guard through carry, withdrawal and return.
-- Limit the swing towards the blade so the silk always hangs outside the hub.
function U:hang(clock)
    local anchor=self.handle:LocalToWorld(V(.051,-.008,.108))
    local radial=self.handle.worldRotation*V.RIGHT
    local dt=math.min(.05,math.max(0.,clock-(self.lastTime or clock)))
    local down=-V.UP
    if self.lastPoint and dt>.0001 and (anchor-self.lastPoint).length<.25 then
        local velocity=(anchor-self.lastPoint)*(1./dt)
        down=down-velocity*math.min(.16,.69/math.max(.01,velocity.length))
    end
    local v=self.fall or down
    v=v:Lerp(down,1.-math.exp(-dt*18.))
    local inward=math.max(0.,.18-v:DotProduct(radial))
    v=(v+radial*inward):Normalized()
    self.fall,self.lastPoint,self.lastTime=v,anchor,clock
    self.pendant:SetWorldTransform(anchor,Q(V.FORWARD,v))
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
    self.node:Remove()
end
return U
