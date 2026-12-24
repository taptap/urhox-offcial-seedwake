-- One compute operation per resident instance stream, frame-local wind and currents on the GPU.
local Finish=require "Game.Finish"
local D={total=0}
---@class ArkPopulation
---@field name string
---@field slots string[]
---@field scale Vector4
---@field range number
---@field thin number
---@field step integer
---@field casts boolean
---@field radius number
---@type ArkPopulation[]
local populations={}
local function family(key,slots,range,thin,step,scale,casts,radius)
    populations[#populations+1]={name=key,slots=slots,scale=scale,
        range=range,thin=thin,step=step,casts=casts,radius=radius}
end
-- scale.w selects the per-site data packed by ScatterCS: 1 is the collision
-- seed for Scree, 2..5 are Ribbon, Anthozoa, Marsh and Tidegrass respectively.
family("Kelp",{"Ribbon"},103,39,3,Vector4(1,1,.145,2),true,1.27)
family("Fans",{"Anthozoa"},83,33,3,Vector4(1,1,.37,3),true,1.86)
family("Fry",{"Shoal"},78,40,2,Vector4(1,1,.03,0),false,23)
-- Zooid fades to zero at 31 m; its centers move < 2.3 m from their Habitat sites.
family("Drift",{"Zooid"},35,25,2,Vector4(1,1,0,0),false,44)

family("Ridge",{"Gneiss"},565,320,2,Vector4(1.21,1.01,.29,0),true,1.21)
family("Scree",{"Basalt"},226,111,2,Vector4(1.17,.97,.48,1),true,1.06)
family("Stones",{"DeckStone"},78,31,3,Vector4(1.2,1.06,.44,0),true,1.04)
family("Banyan",{"Cambium","Verdure"},617,314,2,Vector4(1.21,1.14,.16,0),true,1.26)
family("Sago",{"Cambium","Frond"},336,158,2,Vector4(1,1,.25,0),true,1.49)
family("Ginger",{"Rosette","Heliconia"},99,40,2,Vector4(1.08,1,.17,0),true,1.64)

family("Eveningstar",{"Marsh"},52,18,3,Vector4(1,1,.33,4),true,1.44)
family("Saltbloom",{"Marsh"},93,39,2,Vector4(1,1,.38,4),true,2.15)
family("Skipper",{"Mariposa"},67,37,2,Vector4(1,1,.063,0),false,16)
family("Tidegrass",{"Tidegrass"},55,19,3,Vector4(1,1,.24,5),true,2.64)

-- This is serialized during authoring. The vertex stream is rebuilt on the GPU at scene open.
---@param scene Scene
function D.stand(scene)
    local root=scene:CreateChild("Wilds")
    for _,spec in ipairs(populations) do
        local n=root:CreateChild(spec.name)
        local mesh=n:CreateComponent("GpuInstancedMesh")
        mesh.model=assert(cache:GetResource("Model","Models/"..spec.name..".mdl"))
        for i,mat in ipairs(spec.slots) do
            local m=assert(cache:GetResource("Material","Materials/"..mat..".xml"))
            assert(mesh:SetMaterial(i-1,m))
        end
        mesh.instanceDrawDistance=spec.range
        mesh.thinningDistance=spec.thin
        mesh.thinningStride=spec.step
        mesh.castShadows=spec.casts
        require("_proc.Biomes")(scene,n,mesh,spec)
        -- A coarser shadow proxy floats clear of bent culms and palm pinnae.
        local foliage=spec.name=="Banyan" or spec.name=="Sago" or spec.name=="Ginger"
            or spec.name=="Saltbloom" or spec.name=="Eveningstar" or spec.name=="Tidegrass"
        local reef=spec.name=="Kelp" or spec.name=="Fans"
        mesh.shadowMinLodLevel=foliage and 0 or (reef and 2 or 1)
    end
end

---@type {compute:ComputeDispatch,stream:VertexBuffer,sites:Texture2D,mesh:GpuInstancedMesh}[]
local layers={}
---@param scene Scene
function D.load(scene)
    local root=scene:GetChild("Wilds")
    local detail={}
    D.total=0
    layers={}
    for _,spec in ipairs(populations) do
        local n=root:GetChild(spec.name)
        local mesh=assert(n:GetComponent("GpuInstancedMesh"),spec.name)
        local tex=assert(cache:GetResource("Texture2D","Textures/Habitat/"..spec.name..".png"))
        local count=math.floor(tex.height*256)
        assert(mesh.supported and tex.width==512,"Draw indirect and compute required for "..spec.name)
        local model=assert(mesh.model,spec.name)
        local levels=model:GetNumGeometryLodLevels(0)
        assert(levels>1 and model.numGeometries==#spec.slots,spec.name.." LOD")
        local cs=ComputeDispatch:new()
        assert(cs:SetShader("Shaders/BLGL/ScatterCS.shader"),cs:GetLastError())
        assert(cs:SetTexture("growth_sites",tex),cs:GetLastError())
        assert(cs:SetShaderParameter("species",spec.scale),cs:GetLastError())
        local stream=assert(cs:CreateInstanceStream("plants",count),cs:GetLastError())
        assert(cs:DispatchThreads(count),cs:GetLastError())
        assert(mesh:SetInstanceStream(stream,count))
        -- Keep the baked XML binding for foliage. Only the shared TextureBaker
        -- surfaces on the rocks need a different material after loading.
        for i,slot in ipairs(spec.slots) do
            assert(model:GetNumGeometryLodLevels(i-1)==levels,spec.name.." LOD: "..slot)
            local stored=assert(mesh:GetMaterial(i-1),spec.name.." "..i)
            local surface=Finish.get(slot)
            if stored~=surface then assert(mesh:SetMaterial(i-1,surface),slot) end
        end
        -- A population covers many individual plants. Keep it out of part picks.
        mesh.viewMask=1
        mesh.instanceRadius=spec.radius
        local lo=n:GetVar("PopulationMin"):GetVector3()
        local hi=n:GetVar("PopulationMax"):GetVector3()
        assert(hi.x>lo.x and hi.y>lo.y and hi.z>lo.z,"unbaked habitat bounds: "..spec.name)
        mesh.bounds=BoundingBox(lo,hi)
        layers[#layers+1]={compute=cs,stream=stream,sites=tex,mesh=mesh}
        assert(mesh.instanceCount==count)
        D.total=D.total+count
        detail[#detail+1]=spec.name.."="..count.."x"..math.floor(levels)
    end
    return "VH/NURSERY instances="..D.total.." "..table.concat(detail," ")
end
-- Keep the remote canopy, outcrops and palms in view during the aerial reveal.
-- Projected size still selects the last, inexpensive level of each source mesh.
function D.aerial(wide)
    for i,layer in ipairs(layers) do
        local s=populations[i]
        if s.name=="Banyan" or s.name=="Sago" or s.name=="Ridge" then
            layer.mesh.instanceDrawDistance=wide and 2440. or s.range
            layer.mesh.thinningDistance=wide and 913. or s.thin
        end
    end
end
return D
