-- The cape beacon folds into the winch when the Sailhart is freed.
-- All pivots and cloth are local to the foot. The receiver stays at its
-- gameplay position; the assembly has no collision or target of its own.
local Prop=require "urhox-libs/Geometry/PropBuilder"
local V,Q=Vector3,Quaternion
local sin,cos,pi=math.sin,math.cos,math.pi
local W={}
W.__index=W
W.height=4.13
local hub,seat,span=.74,W.height-.91,1.31
local axle=Q(90,V.RIGHT)
local enamel=Color(.078,.29,.32)

local function part(b,key,geo,at,q,tint)
    b:Push(at or V.ZERO,q or Q.IDENTITY):Add(key,geo,{color=tint,castShadows=true}):Pop()
end
local function boss(b,at,r,d)
    part(b,"TideSteel",CylinderGeometry(r,r,d,24),at,axle)
    for side=-1,1,2 do
        local p=at+V.FORWARD*(side*d*.5)
        part(b,"TideBronze",TorusGeometry(r*.8,r*.15,6,24),p)
        part(b,"TideBronze",CylinderGeometry(r*.42,r*.42,r*.42,6),p,axle)
    end
end
local function trim(b,points,r)
    part(b,"TideBronze",TubeGeometry(points,16,r,7))
end

-- Wound line between the two chased cheeks of the spinning drum.
local function drum()
    local b=Prop.new()
    boss(b,V.ZERO,.31,.54)
    local cord={}
    for i=0,144 do
        local a=16*pi*i/144
        cord[#cord+1]=V(.33*cos(a),.33*sin(a),.43*(i/144-.5))
    end
    part(b,"Hose",TubeGeometry(cord,144,.029,6))
    for side=-1,1,2 do
        local p=V.FORWARD*(side*.27)
        part(b,"TideBronze",CylinderGeometry(.41,.41,.048,32),p,axle)
        part(b,"TideEnamel",CylinderGeometry(.375,.375,.054,32),p,axle,enamel)
        part(b,"TideBronze",TorusGeometry(.29,.016,6,32),p+V.FORWARD*(side*.03))
        for i=0,7 do
            local q=Q(45*i,V.FORWARD)
            part(b,"TideBronze",ChamferBoxGeometry(.12,.036,.04,.01),
                p+q*V(.265,0,side*.038),q*Q(27,V.FORWARD))
        end
    end
    boss(b,V.ZERO,.158,.71)
    return b:Build()
end

local function foot()
    local b=Prop.new()
    part(b,"TideSteel",CylinderGeometry(.39,.58,.54,12),V(0,.07,0))
    part(b,"TideBronze",CylinderGeometry(.405,.455,.083,12),V(0,.29,0))
    for side=-1,1,2 do
        local at=V(0,.51,.407*side)
        part(b,"TideEnamel",ChamferBoxGeometry(.33,.66,.12,.041),at,nil,enamel)
        boss(b,at+V.UP*(hub-.51),.126,.16)
        for x=-1,1,2 do
            trim(b,{V(.41*x,.06,.29*side),V(.287*x,.36,.403*side),V(.08*x,hub,.416*side)},.036)
        end
    end
    return b:Build()
end

-- One curved leaf, instanced four times. The gilded edge follows the same
-- camber as the blue-green enamel, including when seen from behind.
local function leaf()
    local b=Prop.new()
    local function cut(t,u,z)
        local bulge=sin(pi*t)
        return V(.088*bulge+(.066+.049*bulge)*u,t*span,z*(.054+.021*bulge*(1.-u*u)))
    end
    for side=-1,1,2 do
        local face=PlaneGeometry(1,1,18,5)
        face:Deform(function(x,y) return cut(x+.5,y*2.*side,side) end)
        part(b,"TideEnamel",face:ComputeVertexNormals(),nil,nil,enamel)
        local path={}
        for i=0,16 do path[i+1]=cut(i/16,side,0) end
        part(b,"TideSteel",TubeGeometry(path,16,.058,8))
        for k=-1,1,2 do
            local lip={}
            for i=0,16 do lip[i+1]=cut(i/16,.82*side,k) end
            trim(b,lip,.016)
        end
        part(b,"TideBronze",OctahedronGeometry(.053,0):Scale(.92,3.34,.39),cut(.5,0,side))
    end
    return b:Build()
end

local function cradle()
    local b=Prop.new()
    boss(b,V.ZERO,.171,.42)
    for s=-1,1,2 do
        local arc={V(0,0,0),V(.32*s,.055,0),V(.62*s,.246,0),V(.825*s,.598,0)}
        part(b,"TideSteel",TubeGeometry(arc,18,.079,9))
        for k=-1,1,2 do
            local lip={}
            for i,p in ipairs(arc) do lip[i]=p+V.FORWARD*(.074*k) end
            trim(b,lip,.024)
        end
        local q=Q(-s*21,V.FORWARD)
        part(b,"TideBronze",CylinderGeometry(.012,.095,.32,10),arc[4]+q*V.UP*.127,q)
        boss(b,arc[3],.093,.22)
    end
    return b:Build()
end

-- Bias-cut, forked fly. Two unequal tips stream along the meadow wind.
-- Use the Sailhart's real red canvas and keep the binding edge stationary.
local function colours()
    local b=Prop.new()
    local g=PlaneGeometry(1,1,32,12)
    g:Deform(function(x,y)
        local u,v=.5+x,.5-y
        local t=u*(1.-(.26*(1.-math.abs(y)*2.)+.17*v)*u^3)
        return V(t*1.92,-.38*t+.12*sin(t*6.7)+y*(.45-.12*t),.19*sin(7.8*t)*t-.32*t)
    end)
    part(b,"Windcloth",g:ComputeVertexNormals())
    part(b,"TideBronze",CylinderGeometry(.025,.025,.49,8))
    return b:Build()
end

function W.new(scene)
    local self=setmetatable({root=scene:CreateChild("ReedWinch",LOCAL),arms={}},W)
    local mats={}
    for _,name in ipairs({"TideSteel","TideEnamel","TideBronze","Hose","Windcloth"}) do
        mats[name]=assert(cache:GetResource("Material","Materials/"..name..".xml"))
    end
    local function mount(parent,name,model)
        local node=parent:CreateChild(name,LOCAL)
        for _,sm in ipairs(Prop.Attach(node,model,mats)) do
            sm.viewMask,sm.drawDistance,sm.shadowDistance=1,62.,32.
        end
        return node
    end
    mount(self.root,"Plinth",foot())
    self.drum=mount(self.root,"Reel",drum())
    self.drum.position=V(0,hub,0)
    local arm=leaf()
    local joint=Prop.new()
    boss(joint,V.ZERO,.148,.358)
    local pin=joint:Build()
    for s=-1,1,2 do
        self.arms[s]={lower=mount(self.root,"Lower",arm),upper=mount(self.root,"Upper",arm),
            elbow=mount(self.root,"Hinge",pin)}
    end
    self.crown=mount(self.root,"Cradle",cradle())
    self.flag=mount(self.crown,"Swallowtail",colours())
    self.flag.position=V(.636,.25,.019)
    self:reset()
    return self
end

function W:reset()
    self.start,self.travel=nil,nil
    self.root:SetDeepEnabled(false)
end

function W:show(base,step,lit,t)
    if step>4 then
        if self.root.enabled then self.root:SetDeepEnabled(false) end
        return
    end
    if not self.root.enabled then self.root:SetDeepEnabled(true) end
    if self.base~=base then self.root.position,self.base=base,base end
    if lit and not self.start then self.start=t end
    local u=self.start and math.min(1.,math.max(0.,(t-self.start-.12)/.92)) or 0.
    if step>2 and not self.start then u=1. end
    local travel=u*u*(3.-2.*u)
    self.flag.rotation=Q(4.*sin(3.8*t)-9.*travel,-7.+6.*sin(2.7*t),3.*sin(t*4.6)-13.*travel)
    if travel==self.travel then return end
    self.travel=travel
    -- Parallel linkage: both elbows meet the same horizontal axle at
    -- every height, including the last few centimetres above the drum.
    local y=(seat-hub)*.5*(1.-travel)+.154*travel
    local x=math.sqrt(span*span-y*y)
    local angle=math.deg(math.atan(x,y))
    self.drum.rotation=Q(-444.*travel,V.FORWARD)
    self.crown.position=V(0,hub+2*y,0)
    for s=-1,1,2 do
        local pair=self.arms[s]
        local joint=V(x*s,hub+y,0)
        local face=Q(s==1 and 0 or 180,V.UP)
        pair.lower:SetTransform(V(0,hub,.079),Q(-s*angle,V.FORWARD)*face)
        pair.upper:SetTransform(joint-V.FORWARD*.079,Q(s*angle,V.FORWARD)*face)
        pair.elbow.position=joint
    end
end
return W
