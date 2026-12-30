-- Refit a player without rebuilding unrelated terrain, encounters or machinery.
local function build()
    local scene=Scene()
    require("_proc.Diver")(scene,true)
    local path=require("_proc.Kit").root.."../.cache/play/Outfit.xml"
    assert(scene:SaveXML(path))
    local check=Scene()
    assert(check:LoadXML(path))
    local body=check:GetChild("Neris",true)
    local model=body:GetComponent("AnimatedModel")
    assert(model.skeleton.numBones==134 and #body:GetComponents("KawaiiPhysics")==3)
    for i=0,model.model.numGeometries-1 do assert(model:GetMaterial(i)) end
    assert(body:GetChild("Filament",true).parent.name=="Bip001 Head")
    return model.model.name
end

function Start()
    local ok,result=pcall(build)
    local receipt=File(require("_proc.Kit").root.."../.cache/play/Outfit.txt",FILE_WRITE)
    receipt:WriteLine((ok and "VH/OUTFIT " or "ERROR: ")..tostring(result))
    receipt:Close()
    engine:Exit()
end
