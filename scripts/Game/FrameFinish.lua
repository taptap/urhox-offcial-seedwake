-- The atlas follows the original vertex buffer. Binding it on a private
-- instance keeps the underlying shared paint, decals and marking IDs intact.
local index=require "Game.FrameFinishData"
local F={}
local atlas
local library={}
local checked={}
local shaders={
    Ceramic=true, Tideforge=true, TideGuide=true, Tideplate=true,
    Saltplate=true, Saddlery=true, Puffer=true, ShipFinish=true
}

local function range(mesh)
    local model=mesh.model
    if not model then return end
    local name=model.name
    local info=index[name]
    if not info then return end
    if checked[name]==nil then
        local g=model:GetGeometry(0,0)
        local vb=g and g:GetVertexBuffer(0)
        checked[name]=vb and vb.vertexCount==info[2] or false
        if not checked[name] then
            print("VH/FINISH stale layout "..name..", run tools/frame_finish.py")
        end
    end
    if checked[name] then return info end
end

-- The caller owns this material. Never reuse a hull binding on the rig.
function F.bind(mesh,material)
    local info=range(mesh)
    if not info then return material end
    if not atlas then
        atlas=assert(cache:GetResource("Texture2D","Textures/Tideforge/FrameFinish.png"))
        assert(atlas.width==index.width and atlas.height==index.height,"FrameFinish atlas layout")
    end
    assert(material:SetSurfaceTexture("frame_finish",atlas),"FrameFinish sampler")
    material:SetShaderParameter("frame_range",Variant(Vector4(info[1],info[2],index.width,index.height)))
    return material
end

-- 0 = exposed steel, 1 = bronze, 2 = fired enamel. The fit is per
-- material, never inferred from the brightness of an individual pixel.
local function stock(material)
    local key=material.name:match("([^/]+)%.xml$") or ""
    if key:find("Bronze") or key=="TideBearing" or key=="TideSleeve" then return 1. end
    if key:find("Amber") or key:find("Enamel") or key=="TideCrest" or key=="TideJamb"
        or key=="TideOchre" or key=="TidePost" then return 2. end
    return 0.
end

function F.surface(mesh,material,unique)
    if not mesh.model or not index[mesh.model.name] then return end
    local shader=material:GetSurfaceShader()
    local key=shader and shader.name:match("([^/]+)%.shader$")
    if not shaders[key] then return end
    local code=mesh.model.name.."|"..material.name
    if not unique and library[code] then return library[code] end
    local bound=F.bind(mesh,material:Clone())
    if key=="Tideforge" then bound:SetShaderParameter("frame_stock",Variant(stock(material))) end
    if unique then return bound end
    library[code]=bound
    return library[code]
end
-- Preserve the baker's textures and tint controls. The material response of
-- a rod, a rubber seal and a painted shell must differ even in deep shadow.
local properties={
    Alloy=Vector4(.338,.948,1.,.78), Chrome=Vector4(.205,.977,0.,.53),
    Carbon=Vector4(.384,0.,-1.,.42), Hose=Vector4(.685,0.,0.,.23),
    Rubber=Vector4(.744,0.,0.,.17), Gasket=Vector4(.632,0.,0.,.19),
    Gunmetal=Vector4(.435,.917,1.,.75), Steel=Vector4(.408,.943,1.,.83),
    Grate=Vector4(.481,.912,-1.,.72), Amber=Vector4(.421,.015,1.,.48)
}

function F.hardware(mesh,key,source)
    local spec=properties[key]
    if not spec or not mesh.model or not index[mesh.model.name] then return source end
    local code=mesh.model.name.."|baked/"..key
    if library[code] then return library[code] end
    local template=assert(cache:GetResource("Material","Materials/FrameHardware.xml"))
    local m=template:Clone()
    for _,slot in ipairs({"albedo_map","orm_map","normal_map"}) do
        local tex=assert(source:GetSurfaceTexture(slot),slot)
        assert(m:SetSurfaceTexture(slot,tex),slot)
    end
    for _,param in ipairs({"tint_color","tint_mode","uv_scale","vertex_color_scale"}) do
        m:SetShaderParameter(param,source:GetShaderParameter(param))
    end
    m:SetShaderParameter("frame_spec",Variant(spec))
    library[code]=F.bind(mesh,m)
    return library[code]
end
return F
