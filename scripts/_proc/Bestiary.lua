-- Bake rest pose and attachment points. The player, AI and director share these exact entities.
local K=require "_proc.Kit"
local M=require "_proc.Machining"
local V,Q=Vector3,Quaternion
local B={}

function B.make(scene)
    local root=scene:CreateChild("Menagerie")
    K.attach(root,require("_proc.Sailhart")(),"Sailhart",V(-35,19.02,-218),Q(0,119,0))
    K.attach(root,require("_proc.Pursuer")(),"Pursuer",V(-23.38,12.11,-117),Q(0,163,0))
    local caiman=K.attach(root,require("_proc.Caiman")(),"Caiman",V(-26,-7.55,21),Q(0,133,0))
    local cone=caiman:GetChild("Lantern",true):CreateChild("SurveyBeam")
    cone.position=V(0,0,.372)
    local lamp=cone:CreateComponent("Light")
    lamp.lightType=LIGHT_SPOT
    lamp.lightMask=require("Game.SurveyLight").bit
    lamp.fov=31
    lamp.range=22.6
    lamp.brightness=8.9
    lamp.color=Color(.29,.831,1)
    lamp.castShadows=true
    lamp.drawDistance=114
    lamp.volumetricFogShadows=true
    lamp.volumetricFogIntensity=3.7
    local shaft=K.new()
    K.add(shaft,"Lantern",CylinderGeometry(4.74,.148,16,32),V(0,0,8),Q(V.UP,V.FORWARD),nil,false)
    K.limits(K.place(cone,shaft,"Searchlight"),87,0)
    local fill=caiman:GetChild("Skull",true):CreateChild("Coolant")
    fill.position=V(-.041,1.986,1.037)
    local accent=fill:CreateComponent("Light")
    accent.brightness=4.528
    accent.range=6.25
    accent.color=Color(.468,.792,1)
    accent.drawDistance=62
    local beetle=K.attach(root,require("_proc.Keeper")(),"Keeper",V(-26,2.03,203),Q(0,182,0))
    local furnace=beetle:GetChild("Skull",true):CreateChild("FurnaceLeak")
    furnace.position=V(0,.263,1.591)
    local vent=furnace:CreateComponent("Light")
    vent.lightType=LIGHT_POINT
    vent.brightness=3.42
    vent.color=Color(1,.274,.067)
    vent.range=6.871
    vent.drawDistance=76
    local spare=K.new()
    M.armour(spare)
    local prop=M.skin(spare,"Panel")
    local panel=K.attach(root,prop,"PlateSample",V.ZERO)
    panel.enabled=false
end

---@param scene Scene
local function check(scene,name,count)
    local node=scene:GetChild("Menagerie"):GetChild(name)
    local mesh=assert(node:GetComponent("AnimatedModel"))
    assert(mesh.skeleton.numBones==count,name.." skeleton")
    for i=0,mesh.skeleton.numBones-1 do
        local bone=mesh.skeleton:GetBone(i)
        assert(bone.node==node:GetChild(bone.name,true),"bone "..bone.name)
    end
end
---@param scene Scene
function B.check(scene)
    check(scene,"Sailhart",23)
    check(scene,"Pursuer",23)
    check(scene,"Caiman",22)
    check(scene,"Keeper",29)
end
return B
