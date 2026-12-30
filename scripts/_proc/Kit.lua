-- Mesh compiler. Model files are written by the engine, then opened by resource name.
local Prop = require "urhox-libs/Geometry/PropBuilder"
---@type table<string, any>
local flags = require "_proc.Flags"
local K = { root = assert(flags.root, "run via tools/play.py") .. "/assets/", count=0 }
local V=Vector3
function K.new() return Prop.new() end

-- Only for single-slot shells whose coincident pole vertices move together.
-- Keep the normals, UV seams and original winding of every surviving face.
---@param geo Geometry
function K.trimPoles(geo)
    local vb,ib=geo:GetVertexBuffer(0),geo:GetIndexBuffer()
    assert(ib.indexSize==2 and geo.indexStart==0 and geo.indexCount==ib.indexCount)
    local verts,indices,out=vb:GetData(),ib:GetData(),VectorBuffer()
    local stride=vb.vertexSize
    ---@type Vector3[]
    local points={}
    for i=0,vb.vertexCount-1 do
        verts:Seek(i*stride)
        points[i]=verts:ReadVector3()
    end
    for i=1,ib.indexCount,3 do
        local a,b,c=indices:ReadUShort(),indices:ReadUShort(),indices:ReadUShort()
        if points[a]~=points[b] and points[b]~=points[c] and points[a]~=points[c] then
            out:WriteUShort(a)
            out:WriteUShort(b)
            out:WriteUShort(c)
        end
    end
    assert(ib:SetSize(out.size//2,false) and ib:SetData(out))
    assert(geo:SetDrawRange(TRIANGLE_LIST,0,ib.indexCount,true))
end

local function mount(b,mat,geometry,pos,rot,color,shadow)
    b:Push(pos,rot):Add(mat,geometry,{color=color,castShadows=shadow,bone=b.boundJoint}):Pop()
end

function K.add(b,mat,geometry,pos,rot,color,shadow)
    mount(b,mat,geometry:ScaleUVToMeters(3.4),pos,rot,color,shadow)
end

local function blank(w,h,d,edge)
    local bevel=math.min(edge or .065,w*.38,h*.38,d*.38)
    return ChamferBoxGeometry(w,h,d,bevel):ScaleUVToMeters(3.4),bevel
end

function K.box(b,mat,pos,w,h,d,edge,rot,color)
    mount(b,mat,blank(w,h,d,edge),pos,rot,color)
end

-- Judge the cut after clamping to stock thickness. Narrow edges keep the rounded
-- highlight; only wide faces get flat normals and the Tideforge machining mark.
local machined=Color(1,1,1,0)
function K.milled(b,mat,pos,w,h,d,edge,rot)
    local g,bevel=blank(w,h,d,edge)
    if bevel<.05 then
        mount(b,mat,g,pos,rot)
    else
        mount(b,mat,g:ComputeVertexNormals(),pos,rot,machined)
    end
end

local function beam(section)
    ---@param p Vector3
    ---@param q Vector3
    return function(b,mat,p,q,w,d,edge)
        local delta=q-p
        section(b,mat,(p+q)*.5,w,delta.length+.02,d or w,edge,Quaternion(V.UP,delta:Normalized()))
    end
end
K.beam=beam(K.box)
K.strut=beam(K.milled)

---@param p Vector3
---@param q Vector3
function K.pipe(b,mat,p,q,r,n,r2)
    local d=q-p
    K.add(b,mat,CylinderGeometry(r2 or r,r,d.length,n or 10), (p+q)*.5, Quaternion(V.UP,d:Normalized()))
end

function K.stream(seed)
    -- Independent, repeatable streams keep local variations stable on a partial rebuild.
    return function(a,b)
        seed=(seed*48271)%2147483647
        local f=seed/2147483647
        if not a then return f end
        return a+(b-a)*f
    end
end

function K.joint(b,key)
    if b.boundJoint then b:Pop() end
    b.boundJoint=key
    if key then b:PushBone(key) end
end

function K.cable(b,mat,points,r,segments,sides)
    K.add(b,mat,TubeGeometry(points,segments or 12,r,sides or 6),V.ZERO)
end

---@param center Vector3
function K.ring(b,mat,center,r,gauge,segments,normal,start,arc)
    local rot=normal and Quaternion(V.FORWARD,normal) or Quaternion(90,V.RIGHT)
    if start then rot=rot*Quaternion(start,V.FORWARD) end
    K.add(b,mat,TorusGeometry(r,gauge,8,segments or 40,math.rad(arc or 360)),center,rot)
end

---@param p Vector3
---@param q Vector3
---@param r Vector3
---@param s Vector3
---@param normal Vector3
function K.plate(b,mat,p,q,r,s,normal,color)
    local cloud={p,q,r,s,p-normal,q-normal,r-normal,s-normal}
    K.add(b,mat,ConvexGeometry(cloud),V.ZERO,nil,color)
end

function K.lathe(b,mat,section,pos,n,rot)
    local pts={}
    for _,v in ipairs(section) do pts[#pts+1]=Vector2(v[1],v[2]) end
    K.add(b,mat,LatheGeometry(pts,n or 24),pos,rot)
end

function K.oval(b,mat,p,x,y,z,rot,color,sides)
    K.add(b,mat,SphereGeometry(1,sides or 16,math.max(5,(sides or 16)//2)):Scale(x,y,z),p,rot,color)
end

function K.limits(node,distance,shadow)
    for _,sm in ipairs(node:GetComponents("StaticModel")) do
        sm.drawDistance=distance
        sm.shadowDistance=shadow or distance
    end
    return node
end

function K.compile(b,id,grime)
    K.joint(b,nil)
    local asset=b:Build({grime=grime or {seed=771,groundHeight=1.35,groundDarken=.37,
        groundTint=Color(.82,.96,.91),smallScale=3.36,largeScale=.53,largeAmount=.24,smallAmount=.092}})
    for i,m in ipairs(asset.models) do
        local file="Models/"..id..(i==1 and "" or "_"..i)..".mdl"
        assert(m.model:Save(K.root..file),file)
        m.model=assert(cache:GetResource("Model",file),file)
        K.count=K.count+1
    end
    return asset
end

function K.attach(parent,prop,name,position,rot,scale)
    local node=parent:CreateChild(name)
    node.position=position or V.ZERO
    node.rotation=rot or Quaternion.IDENTITY
    node.scale=scale or V.ONE
    local mats={}
    for _,m in ipairs(prop.models) do
        for _,key in ipairs(m.materials) do
            mats[key]=assert(cache:GetResource("Material","Materials/"..key..".xml"),key)
        end
    end
    Prop.Attach(node,prop,mats)
    return node
end

-- Substitute the assembly's finishes after batching so the geometry slots stay fixed.
---@param finishes table<string,string>?
function K.place(parent,b,id,pos,rot,finishes)
    local prop=K.compile(b,id)
    if finishes then
        for _,model in ipairs(prop.models) do
            for slot,key in ipairs(model.materials) do
                model.materials[slot]=finishes[key] or key
            end
        end
    end
    return K.attach(parent,prop,id,pos,rot)
end

return K
