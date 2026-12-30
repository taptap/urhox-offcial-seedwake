-- One instanced mesh per plant species, written into Main.xml while baking.
-- Game/Orchard.lua rebuilds the vertex streams on the GPU when the scene opens.
local Orchard=require "Game.Orchard"
local bounds=require "_proc.Biomes"
---@param scene Scene
return function(scene)
    local root=scene:CreateChild("Wilds")
    for _,spec in ipairs(Orchard.populations) do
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
        bounds(scene,n,mesh,spec)
        -- A coarser shadow proxy floats clear of bent culms and palm pinnae.
        local foliage=spec.name=="Banyan" or spec.name=="Sago" or spec.name=="Ginger"
            or spec.name=="Saltbloom" or spec.name=="Eveningstar" or spec.name=="Tidegrass"
        local reef=spec.name=="Kelp" or spec.name=="Fans"
        mesh.shadowMinLodLevel=foliage and 0 or (reef and 2 or 1)
    end
end
