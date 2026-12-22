-- The editor stores a formal material per finish. Runtime resolves these slots once to shared
-- TextureBaker surfaces with world-space weathering, vertex grime and hexagonal detiling.
local baker=require "urhox-libs/Rendering/TextureBaker"
local contact=require "Game.FrameFinish"
local F={count=0}
local C=Color
---@type table<string,Material>
local library={}
---@type table<string,any>
local finishes={
    Basalt={0,3.85,5.7,.93,.19, .8},
    Copper={1,2.27,3.9,.66,.27, .47},
    Obsidian={2,3.92,2.15,.51,.132, 2.0},
    Ivory={3,3.24,2.98,.65,.25, .45},
    Steel={"steel_worn",C(.115,.16,.184)},
    Gunmetal={"gunmetal",C(.13,.171,.21)},
    Rubber={"rubber",C(.107,.122,.136)},
    Amber={"hull_paint",C(.8,.233,.031)},
    DeckStone={3,2.65,4.25,.8,.28,12.0,C(.68,.744,.72)},
    Slate={0,2.65,4.5,.81,.25,-13.4,C(.471,.602,.628)},
    Emerald={1,2.95,3.93,.68,.27, .64,C(.335,.67,.63)},
    Gneiss={0,5.61,8.19,.98,.108,3,C(.85,.81,.74)},
    Gasket={"polymer_black",C(.24,.22,.245)},
    Grate={"diamond_plate",C(.35,.325,.271)},
    Alloy={"gunmetal",C(.244,.283,.32),.66},
    Chrome={"aluminium",C(.781,.812,.837),.46},
    Carbon={"carbon",C(.455,.518,.553),.89},
    Hose={"rubber",C(.128,.138,.132),1.1},
}
function F.get(key,moving)
    local file="Materials/"..key..".xml"
    local recipe=finishes[key]
    if not recipe then return cache:GetResource("Material",file) end
    if type(recipe[1])=="string" and recipe[3] then moving=true end
    if moving then file="body/"..key end
    if library[file] then return library[file] end
    local source
    ---@type TextureBakerMaterialOptions
    local opts={uvMeters=3.4,vertexColor=true}
    if type(recipe[1])=="number" then
        local typ=recipe[1]
        -- Map selection only affects the PBR calculation. The set cache is independent of tint.
        local set,why=baker.Bake({shader="Shaders/BLGL/WeatheringCS.shader",
            size=1024,seed=781+typ,tile=recipe[2],bump=recipe[3],params=Vector4(typ,0,0,0)})
        source=assert(set,why)
        opts.detile={rotation=(typ==0 or typ==2) and 1 or 0}
        opts.macro={grime=recipe[4],frequency=recipe[5],ground=recipe[6],roughness=.16,albedo=.29}
        opts.color=recipe[7] or Color.WHITE
    else
        source=recipe[1]
        opts.color=recipe[2]
        opts.macro={grime=.58,frequency=.36,albedo=.23}
        -- Keep manufactured tread and carbon weave aligned with the part.
        -- Unpatterned coatings can vary their orientation as well as phase.
        opts.detile=key~="Grate" and key~="Carbon" and
            {rotation=(key=="Chrome" or key=="Hose" or key=="Rubber") and 0 or 1} or false
    end
    if moving then
        -- Macro is world projected. Hex sampling is in rest UVs, so its
        -- material variation travels with wheels, joints and broken plates.
        opts.macro=false
        if type(recipe[1])=="string" then opts.roughnessScale=recipe[3] or 1 end
        -- Sand-honed footplate. Keep the wet kiln floor glossy by contrast.
        if key=="Obsidian" then opts.roughnessScale=1.73 end
    end
    local m=assert(baker.CreateMaterial(source,opts),key)
    library[file]=m
    F.count=F.count+1
    return m
end
-- These assemblies have multiple copies of the exact same mesh. Offset
-- the wear once at bind time, using the baked ID rather than a moving pivot.
local repeats={
    ["Models/FogBell.mdl"]=true, ["Models/FogDavit.mdl"]=true,
    ["Models/MillRunner.mdl"]=true, ["Models/Caisson.mdl"]=true,
    ["Models/Escapement.mdl"]=true,
}
local seeded={Zest=true,TideSteel=true,TideAmber=true,TideBronze=true,Saltplate=true,Seedlight=true}
---@param mesh StaticModel
function F.apply(mesh,moving)
    local keyName=mesh.node.name
    local repeated=mesh.model and repeats[mesh.model.name]
    local id=mesh.node.ID
    moving=moving or keyName=="Lift" or keyName:find("^Rotor") or keyName:find("^Scute")
        or keyName:find("^Impeller") or keyName=="Resonator"
    for i=0,mesh:GetNumGeometries()-1 do
        local m=mesh:GetMaterial(i)
        if m then
            local key=string.match(m.name,"^Materials/([%w_]+)%.xml$")
            if key and finishes[key] then
                assert(mesh:SetMaterial(i,contact.hardware(mesh,key,F.get(key,moving))),key)
                F.slots=F.slots+1
            else
                local unique=repeated and key and seeded[key]
                local surface=contact.surface(mesh,m,unique)
                if surface then
                    if unique then
                        surface:SetShaderParameter("frame_offset",Variant(Vector2(
                            (id*37%151)*.173,(id*53%167)*.139)))
                    end
                    assert(mesh:SetMaterial(i,surface),m.name)
                end
            end
        end
    end
end
---@param scene Scene
function F.bind(scene)
    F.slots=0
    for _,node in ipairs(scene:GetChildrenWithComponent("StaticModel",true)) do
        for _,mesh in ipairs(node:GetComponents("StaticModel")) do
            if node.name=="Lock" or string.find(node.name,"^Scute") then
                mesh.viewMask=0x200001
            elseif mesh.viewMask==4294967295 or mesh.viewMask==-1 then
                mesh.viewMask=0x001FFFFF
            end
            F.apply(mesh)
        end
    end
    for _,node in ipairs(scene:GetChildrenWithComponent("AnimatedModel",true)) do
        F.apply(node:GetComponent("AnimatedModel"),true)
    end
    return string.format("VH/SURFACE sets=%d slots=%d",F.count,F.slots)
end
function F.idle() return baker.IsIdle() end
return F
