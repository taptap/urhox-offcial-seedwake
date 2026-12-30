-- Offline authoring entry. Never required by scripts/main.lua.
local K = require "_proc.Kit"
local V=Vector3
-- Each coastal region spans 256 m, but only small, irregular parts of it carry
-- grass. Preserve ALL non-zero pixels, including the faint tails before thresholding.
local function occupied(img,x,z)
    for y=z,z+63 do
        for u=x,x+63 do
            local c=img:GetPixel(u,y)
            if c.r+c.g+c.b+c.a>0. then return true end
        end
    end
    return false
end

---@param coast Node
local function grassCoverage(coast)
    for i=3,4 do
        for j=2,3 do
            local field=string.format("Meadow%d%d",i,j)
            local image=assert(cache:GetResource("Image","Textures/Habitat/"..field..".png"))
            assert(image.width==1024 and image.height==1024)
            local rows={}
            for z=0,15 do
                local mask=0
                for x=0,15 do
                    if occupied(image,x*64,z*64) then mask=mask|(1<<x) end
                end
                rows[#rows+1]=string.format("%04X",mask)
            end
            coast:SetVar(field,Variant(table.concat(rows)))
        end
    end
end

local function build()
    local scene=Scene()
    scene:CreateComponent("Octree")
    scene:CreateComponent("PhysicsWorld")
    local coast=scene:CreateChild("Caldera",LOCAL):CreateComponent("WorldTerrain",LOCAL)
    coast.material=cache:GetResource("Material","Materials/Headland.xml")
    coast.world=cache:GetResource("WorldTerrainManifest","WorldTerrain/world.json")
    grassCoverage(coast.node)
    local part=scene:CreateComponent("WorldPartitionComponent",LOCAL)
    part:SetAttribute("World Data Path",Variant("WorldTerrain/WorldPartition.json"))
    local studio=require "_proc.Studio"
    local ark=require "_proc.Ark"
    studio(scene)
    ark(scene)
    local lighting=require "_proc.Lighting"
    lighting(scene)
    local choir=require "_proc.Choir"
    choir(scene)
    local reef=require "_proc.Reef"
    reef()
    local island=require "_proc.Island"
    island.bands()
    local woodland=require "_proc.Woodland"
    woodland()
    require("_proc.Margin")()
    require("_proc.Planting")(scene)
    require("_proc.Resonators")(scene)
    require("_proc.Aerie")(scene)
    require("_proc.Puffer")(scene)
    require("_proc.Outliers")(scene)
    require("_proc.Herbarium")(scene)
    require("_proc.Wayside")(scene)
    local animals=require "_proc.Bestiary"
    animals.make(scene)
    local diver=require "_proc.Diver"
    diver(scene)
    local traverse=require "_proc.Traverse"
    traverse.bake(scene)
    require("_proc.Packet")(scene)
    require("_proc.SpotBanks")(scene)
    local path=K.root.."Scenes/Main.xml"
    assert(scene:SaveXML(path),"save scene")
    local verify=Scene()
    assert(verify:LoadXML(path),"reload scene")
    assert(verify:GetChild("Homeward"):GetChild("RedRig",true):GetComponent("StaticModel").model)
    assert(verify:GetChild("Caldera"):GetComponent("WorldTerrain").world)
    assert(verify:GetChild("Spine",true):GetComponent("StaticModel").model)
    for i=1,8 do assert(verify:GetChild("S"..i,true):GetComponent("Camera")) end
    local shelf=verify:GetChild("Sea"):GetComponents("StaticModel")
    assert(#shelf==49 and shelf[1].model.name=="Models/Shelf.mdl")
    for _,patch in ipairs(shelf) do
        assert(patch.model and patch.material.name=="Materials/Tide.xml")
    end
    assert(verify:GetChild("Chorus"):GetChild("Signal100"):GetComponent("Light"))
    animals.check(verify)
    local traversable=traverse.validate(verify)
    local neris=verify:GetChild("Neris",true)
    local skeleton=neris:GetComponent("AnimatedModel").skeleton
    assert(skeleton.numBones==134 and skeleton:GetBone("BrowR") and skeleton:GetBone("Bip001 R Finger32") and skeleton:GetBone("Bip001 L Finger02"),
        "Models/Petal.mdl lost the bones of the face or the fingers.")
    local lock=assert(neris:GetChild("Filament",true),"Missing hair in reloaded actor")
    assert(lock.parent.name=="Bip001 Head","Detached hair in Neris")
    local hair=lock:GetComponent("StaticModel")
    assert(hair.model and hair.material.name=="Materials/Filament.xml")
    for name,material in pairs({Tidegrass="Tidegrass",Eveningstar="Marsh",Saltbloom="Marsh"}) do
        local plant=verify:GetChild("Wilds"):GetChild(name):GetComponent("GpuInstancedMesh")
        assert(plant.model:GetNumGeometryLodLevels(0)==6,name)
        assert(plant:GetMaterial(0).name=="Materials/"..material..".xml",name)
    end
    local file=File(K.root.."../.cache/play/bake.txt",FILE_WRITE)
    file:WriteLine("VH/BAKED "..path.." waterTiles="..#shelf.." builtProps="..K.count.." verified=true cameras=8 "..traversable)
    file:Close()
end

function Start()
    local ok,err=xpcall(build,function(message) return debug and debug.traceback(message) or message end)
    if not ok then
        local file=File(K.root.."../.cache/play/bake.txt",FILE_WRITE)
        file:WriteLine("VH/BAKE ERROR "..tostring(err))
        file:Close()
        log:Write(LOG_ERROR,"VH/BAKE "..tostring(err))
    end
    engine:Exit()
end
