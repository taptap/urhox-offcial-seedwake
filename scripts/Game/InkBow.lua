-- Songling. Both wings and their bronze links turn on physical pivots.
local V,Q=Vector3,Quaternion
local R={length=.774,rest=V(.021,.067,0),linkA=.178,linkB=.079}
R.__index=R
function R.joints(side)
    return V(0,.211*side,-.030),V(0,.126*side,-.057),V(0,.335*side,-.162),V(.021,.407*side,-.224)
end
function R.solve(side,load)
    local pivot,base,eye,tip=R.joints(side)
    -- The swept wings rotate on their individual pins. A two-bar linkage
    -- follows each moving socket without scaling the bronze pieces.
    local wing=Q(-27.*load*side,V.RIGHT)
    local endPoint=pivot+wing*(eye-pivot)
    local axis=endPoint-base
    local d=axis.length
    local x=(d*d+R.linkA^2-R.linkB^2)/(2*d)
    local y=math.sqrt(math.max(0.,R.linkA^2-x*x))
    local joint=base+axis*(x/d)+V(0,-axis.z*side,axis.y*side)*(y/d)
    return wing,joint,endPoint,pivot+wing*(tip-pivot)
end
function R.travel(load)
    local _,_,_,tip=R.solve(1,load)
    -- Both halves of a single string meet at a slightly high arrow rest.
    -- Solve the ellipse so the sum of distances to the tips stays fixed.
    local a=.407
    return -tip.z+math.sqrt(math.max(0.,(a*a-tip.y*tip.y)*(1.-(R.rest.y/a)^2)))
end
local function stock(name)
    return assert(cache:GetResource("Model","Models/"..name..".mdl"))
end
local function static(node,name,materials)
    local m=node:CreateComponent("StaticModel",LOCAL)
    m.model=stock(name)
    for i,label in ipairs(materials) do
        local material=type(label)=="string" and cache:GetResource("Material","Materials/"..label..".xml") or label
        m:SetMaterial(i-1,assert(material))
    end
    m.castShadows=true
    m.viewMask=1
    return m
end
function R:makeArrow(parent)
    local node=parent:CreateChild("Flight",LOCAL)
    static(node,"InkArrow",self.arrowMaterials)
    return node
end
local function fringe(parent,name)
    local node=parent:CreateChild(name,LOCAL)
    static(node,"ParasolPendant",{"ParasolMetal","ParasolSilk","Nacre"})
    return node
end
function R.new(scene)
    local f=assert(cache:GetResource("XMLFile","Prefabs/InkBowField.prefab"))
    local root=scene:InstantiateXML(f:GetRoot(),V.ZERO,Q.IDENTITY,LOCAL)
    local bow=root:GetChild("Bow")
    local quiver=root:GetChild("Quiver")
    local mesh=bow:GetComponent("AnimatedModel")
    local rig=mesh.skeleton
    local self=setmetatable({root=root,bow=bow,case=quiver,mesh=mesh,limbs={},stock={},load=0.},R)
    assert(rig.numBones==7)
    self.arrowMaterials={}
    local sample=root:GetChild("Arrow")
    bow:AddChild(sample)
    sample.name="Ray"
    self.arrow=sample
    local arrow=sample:GetComponent("StaticModel")
    for i=0,arrow.numGeometries-1 do
        self.arrowMaterials[i+1]=assert(arrow:GetMaterial(i))
    end
    for i,label in ipairs({"Upper","Lower"}) do
        local line=bow:CreateChild(label.."Silk",LOCAL)
        static(line,"InkString",{"BowString"}).castShadows=false
        self.limbs[i]={side=i==1 and 1 or -1,string=line,wing=rig:GetBone(label.."Wing").node,
            lever=rig:GetBone(label.."Lever").node,rocker=rig:GetBone(label.."Rocker").node}
    end
    self.knot=fringe(bow,"Knot")
    self.tie=fringe(quiver,"Cord")
    for i=1,4 do
        local item=self:makeArrow(quiver)
        local a=i*2.4
        item.position=V(.032*math.sin(a),.521+.013*math.sin(i*5.),.027*math.cos(a))
        item.rotation=Q(V.FORWARD,V(-.045*math.sin(a),-1.,-.039*math.cos(a)):Normalized())*Q(47*i,V.FORWARD)
        self.stock[i]=item
    end
    self:span(0.)
    bow:SetDeepEnabled(false)
    quiver:SetDeepEnabled(false)
    return self
end
function R:span(load,offset)
    self.load=load
    local nock=R.rest-V.FORWARD*(R.travel(load)+(offset or 0.))
    self.nock=nock
    for _,limb in ipairs(self.limbs) do
        local q,joint,eye,tip=R.solve(limb.side,load)
        limb.wing.rotation=q
        limb.lever.rotation=Q(V.FORWARD,(joint-limb.lever.position):Normalized())
        limb.rocker.position=joint
        limb.rocker.rotation=Q(V.FORWARD,(eye-joint):Normalized())
        local cord=tip-nock
        limb.string.position=(nock+tip)*.5
        local along=cord:Normalized()
        limb.string.rotation=Q(V.RIGHT,along,V.RIGHT:CrossProduct(along))
        limb.string.scale=V(1.,cord.length,1.)
        limb.tip=tip
    end
    return nock
end
-- Flight positions track the arrowhead. The authored mesh starts at the nock.
function R:projectile(scene)
    local point=scene:CreateChild("InkArrowTip",LOCAL)
    self:makeArrow(point).position=-V.FORWARD*R.length
    return point
end

function R:rack(stand)
    if self.bow.parent~=stand then stand:AddChild(self.bow) end
    self.bow:SetTransform(V(0,.84,-.12),Q(0,90,-12))
    self:span(0.)
    self.bow:SetDeepEnabled(true)
    self.arrow.enabled=false
    self.case:SetDeepEnabled(false)
    self.oldGrip,self.oldCase=nil,nil
    self:hang(0.)
end

function R:equip(visible)
    if self.bow.parent~=self.root then self.root:AddChild(self.bow) end
    if self.bow.enabled==visible and self.case.enabled==visible then return end
    self.bow:SetDeepEnabled(visible)
    self.case:SetDeepEnabled(visible)
    -- Only the draw animation can take a shaft out of the quiver.
    self.arrow.enabled=false
    self.oldGrip,self.oldCase,self.last=nil,nil,nil
end

function R:belt(hero,rotation)
    local side=hero.state=="Saddle" and .32 or .269
    local belt=rotation*Q(-17.,121.,-11.)
    self.case:SetWorldTransform(hero.bones.Pelvis.worldPosition+rotation*V(side,-.019,-.149),belt)
end

-- Keep BowRig's solved angle in the moving socket frame. During a handoff
-- the handle follows the same short belt-to-palm blend as BowRig.carry.
function R:refit(hero,rootBefore,gripBefore)
    local root=hero.actor.worldRotation
    local grip=hero.bones.GripL
    local w=hero.draw>.11 and 1. or math.min(1.,(hero.bowCarry or 0.)/.22)
    w=w*w*(3.-2.*w)
    local home=hero.bones.Pelvis.worldPosition+root*V(-.245,.035,-.177)
    local angle=self.bow.worldRotation
    local beltAngle=root*rootBefore:Inverse()*angle
    local palmAngle=grip.worldRotation*gripBefore:Inverse()*angle
    self.bow:SetWorldTransform(home:Lerp(grip.worldPosition,w),beltAngle:Slerp(palmAngle,w))
end

function R:hang(dt)
    local function place(node,parent,pos,last)
        local at=parent:LocalToWorld(pos)
        local dir=-V.UP
        if last and dt>.0001 then
            local travel=at-last
            dir=dir-travel*math.min(.22/dt,.71/math.max(.01,travel.length))
        end
        local q=Q(V.FORWARD,dir:Normalized())
        if last then q=node.worldRotation:Slerp(q,1.-math.exp(-dt*18.)) end
        node:SetWorldTransform(at,q)
        return at
    end
    if self.bow.enabled then self.oldGrip=place(self.knot,self.bow,V(-.031,.086,-.037),self.oldGrip) end
    if self.case.enabled then self.oldCase=place(self.tie,self.case,V(.078,.155,.021),self.oldCase) end
end
return R
