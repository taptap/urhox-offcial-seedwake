-- Permanent Bullet shells, broad phase for tree trunks and a navigation surface baked from
-- the identical height samples as WorldTerrain. NavigationMesh does not gather WorldTerrain.
local K=require "_proc.Kit"
local V=Vector3
local abs=math.abs
local function anchor(n)
    local body=n:CreateComponent("RigidBody")
    body:SetCollisionLayerAndMask(CollisionLayerStatic,CollisionMaskStatic)
    body.friction=.83
    return body
end

---@param scene Scene
local function interiors(scene)
    -- Use the real arches and gaps for occlusion, jumps, swimming and debris.
    for _,id in ipairs({"Deck","Rails","Fall","SealArch","Spine","Archive","Genebank","Foundry",
                         "Tuyeres","Armature","SeaCave","Overhang","PillowLava","TidalRings"}) do
        local n=assert(scene:GetChild(id,true),id)
        local mesh=assert(n:GetComponent("StaticModel"),id)
        anchor(n)
        n:CreateComponent("CollisionShape"):SetTriangleMesh(mesh.model,0)
    end
    -- The projection stands in front of the steel rails. Swim through either aisle.
    local back=scene:CreateChild("Projector")
    back.position=V(-26,-7.55,68.214)
    anchor(back)
    back:CreateComponent("CollisionShape"):SetBox(V(11.8,6.48,.514))
    local seal=scene:GetChild("Seal",true)
    for i=1,24 do
        local n=seal:GetChild("Scute"..i)
        anchor(n)
        n:CreateComponent("CollisionShape"):SetConvexHull(n:GetComponent("StaticModel").model,0)
    end
    local cap=seal:GetChild("Lock")
    anchor(cap)
    cap:CreateComponent("CollisionShape"):SetCylinder(3.18,1.247,V(0,2.65,-.628),Quaternion(90,0,0))
    local disk=scene:GetChild("Lift",true)
    anchor(disk)
    disk:CreateComponent("CollisionShape"):SetCylinder(5.97,.314,V(0,-.03,0))
end

---@param n Node
local function shrub(n,key,rock)
    local field=assert(cache:GetResource("Image","Textures/Habitat/"..key..".png"))
    local total=0
    local scree=rock and assert(cache:GetResource("Model","Models/Scree.mdl")) or nil
    local function channel(a,b) return math.floor(a*255+.5)*256+math.floor(b*255+.5) end
    for row=0,field.height-1 do
        for col=0,field.width-1,2 do
            local a,b=field:GetPixel(col,row),field:GetPixel(col+1,row)
            local x,z=channel(a.r,b.r)/32-1024,channel(a.b,b.b)/32-1024
            if abs(x+26)<57 and z> -301 and z< -122 then
                local y,h=channel(a.g,b.g)/128-128,channel(a.a,b.a)/1024
                if h>.63 then
                    local s=n:CreateComponent("CollisionShape")
                    if scree then
                        -- Match the instance columns in ScatterCS. A sphere on this flat rock
                        -- could support the rider half a metre above the rendered crown.
                        local function byte(v) return math.floor(v*255.+.5) end
                        local az=(37*byte(b.r)+179*byte(b.b)+113*byte(a.g))%256/256
                        local sx=(83*byte(b.g)+37*byte(b.a)+169*byte(a.b))%256/256
                        local tilt=(151*byte(b.b)+91*byte(b.r)+71*byte(a.r))%256/256
                        local sz=(193*byte(b.a)+133*byte(b.g)+99*byte(a.a))%256/256
                        local rot=Quaternion(az*360,V.UP)*Quaternion(math.deg((.5-tilt)*.48),V.RIGHT)
                        local scale=V(1.17*(.74+.56*sx),1,.97*(.78+.53*sz))*h
                        s:SetConvexHull(scree,0,scale,V(x,y,z),rot)
                        s.margin=.007
                    else
                        s:SetCylinder(math.max(.273,h*(key=="Sago" and .052 or .083)),h*.74,V(x,y+h*.34,z))
                    end
                    total=total+1
                end
            end
        end
    end
    return total
end

---@param scene Scene
local function grove(scene)
    local aggregate=scene:CreateChild("Trunks")
    for _,key in ipairs({"Sago","Banyan","Scree"}) do
        local n=aggregate:CreateChild("Solid"..key)
        n.position=V.ZERO
        local count=shrub(n,key,key=="Scree")
        if count>0 then anchor(n) end
    end
end

local function map()
    local f=File(K.root.."../.cache/play/coast/headland.raw",FILE_READ)
    assert(f.size==2049*2049*4)
    local path=PlaneGeometry(58,164,58,164)
    path:ApplyQuaternion(Quaternion(90,V.RIGHT))
    path:Translate(-28,0,-210)
    path:Deform(function(x,_,z)
        local i=1024+math.floor(x+.5)
        local j=1024-math.floor(z+.5)
        f:Seek((i+j*2049)*4)
        return x,f:ReadFloat(),z
    end)
    path:ComputeVertexNormals()
    f:Close()
    -- Sea lane, kiln floor and bridge deck are separate navigation islands.
    local bridge=BoxGeometry(9.73,.26,121.12):Translate(-26,11.902,-68.214)
    local bay=BoxGeometry(60,.4,40):Translate(-26,-7.74,19)
    local forge=CylinderGeometry(23.8,23.8,.46,48):Translate(-26,1.804,204)
    return MergeGeometries({path,bridge,bay,forge},false):ToModel()
end

---@param scene Scene
local function paths(scene)
    local n=scene:CreateChild("Pilgrimage")
    local mesh=n:CreateComponent("StaticModel")
    local id="Models/Navigation.mdl"
    assert(map():Save(K.root..id))
    K.count=K.count+1
    mesh.model=assert(cache:GetResource("Model",id))
    mesh.material=assert(cache:GetResource("Material","Materials/Slate.xml"))
    mesh.viewMask=0
    mesh.castShadows=false
    n:CreateComponent("Navigable").recursive=false
    local nav=scene:CreateComponent("NavigationMesh")
    nav.agentHeight=2.51
    nav.agentMaxClimb=.76
    nav.agentMaxSlope=47
    nav.agentRadius=1.18
    nav.cellHeight=.124
    nav.cellSize=.561
    nav.tileSize=1024
    nav.regionMinSize=2
    nav.padding=V(1,4,1)
    assert(nav:Build(),"navigation build")
end

local M={}
---@param scene Scene
function M.bake(scene)
    scene:GetComponent("PhysicsWorld").maxSubSteps=8
    paths(scene)
    interiors(scene)
    grove(scene)
end

---@param scene Scene
function M.validate(scene)
    local nav=scene:GetComponent("NavigationMesh")
    assert(nav and nav.initialized,"serialized NavigationMesh")
    local results={}
    for _,test in ipairs({
        {"Headland",V(-35,19,-218),V(-27,26,-265)},
        {"Causeway",V(-27,17,-195),V(-26,12,-41)},
        {"Caiman",V(-26,-7,27),V(-9,-8,15)},
        {"Keeper",V(-26,2,203),V(-14,2,192)}}) do
        local steps=nav:FindPath(test[2],test[3],V(3,6,3))
        local to=test[3]
        local near=nav:FindNearestPoint(to,V(3,6,3))
        local last=nav:FindNearestPoint(test[2],V(3,6,3))
        for i=1,56 do
            local d=near-last
            if d.length<.44 then break end
            last=nav:MoveAlongSurface(last,last+d:Normalized()*math.min(3.6,d.length),V(3,6,3),18)
        end
        local gap=(last-to).length
        results[#results+1]=test[1].."="..#steps.."@"..string.format("%.2f",gap)
        assert(#steps>=2 and gap<3,table.concat(results," "))
    end
    return "nav="..table.concat(results," ").." bodies="..#scene:GetComponents("RigidBody",true)..
        " shapes="..#scene:GetComponents("CollisionShape",true)
end
return M
