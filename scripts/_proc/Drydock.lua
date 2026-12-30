-- Rebuild the two rigged models and their movable dock hardware without rewriting Main.xml.
local K=require "_proc.Kit"
local V,Q=Vector3,Quaternion
local function save(node)
    local f=File(K.root.."Prefabs/"..node.name..".prefab",FILE_WRITE)
    assert(node:SaveXML(f))
    f:Close()
end

local function valves(scene)
    local b=K.new()
    K.lathe(b,"Alloy",{{0,-.21},{1.31,-.21},{1.29,.06},{1.19,.15},{.99,.155},{.88,.24},{.7,.25},{.56,.43},{.521,.69},{0,.69}},V.ZERO,48)
    K.ring(b,"Zest",V.UP*.114,1.18,.048,56)
    K.ring(b,"Ember",V.UP*.242,.838,.035,56)
    K.pipe(b,"Jet",V.UP*.46,V.UP*.772,.562,40)
    for i=0,15 do
        local rot=Q(i*22.5,V.UP)
        local p=rot*V(0,.161,1.081)
        K.pipe(b,"Chrome",p,p+V.UP*.063,.056,6)
        K.box(b,"Alloy",rot*V(0,.512,.561),.129,.389,.19,.031,rot)
        if i%4==0 then
            K.cable(b,"Zest",{rot*V(0,.243,.969),rot*V(0,.6,.976),rot*V(0,.68,.514)},.069,16,10)
        end
    end
    local base=K.place(scene,b,"Capstan")
    local body=base:CreateComponent("RigidBody")
    body:SetCollisionLayerAndMask(CollisionLayerStatic,CollisionMaskStatic)
    base:CreateComponent("CollisionShape"):SetCylinder(1.57,1.31,V.UP*.645)
    base:CreateComponent("CollisionShape"):SetCylinder(2.54,.2,V.UP*.036)
    -- The wheel at the top of its travel, mostly to keep the camera out of it.
    base:CreateComponent("CollisionShape"):SetCylinder(1.5,.75,V.UP*1.66)
    local spindle=K.new()
    K.pipe(spindle,"Chrome",V.UP*.121,V.UP*1.11,.269,32)
    for i=0,4 do K.ring(spindle,"Jet",V.UP*(.39+.09*i),.271,.021) end
    K.pipe(spindle,"Nacre",V.UP*.834,V.UP*1.141,.377,28)
    K.ring(spindle,"Zest",V.UP*.833,.371,.056)
    K.ring(spindle,"Alloy",V.UP*1.129,.383,.039)
    K.ring(spindle,"Zest",V.UP*1.214,.688,.073,48)
    K.pipe(spindle,"Gold",V.UP*1.14,V.UP*1.323,.205,24)
    for i=0,3 do
        local r=Q(i*90,V.UP)
        K.beam(spindle,"Carbon",r*V(0,1.08,.282),r*V(0,1.23,.666),.091,.101,.023)
        K.pipe(spindle,"Alloy",r*V(0,1.19,.676),r*V(0,1.347,.676),.091,12)
        K.box(spindle,"Nacre",r*V(0,1.016,.369),.255,.128,.052,.017,r,Color(1,.067,.019))
    end
    local wheel=K.place(base,spindle,"Handwheel")
    local lens=K.new()
    K.pipe(lens,"Alloy",V.ZERO,V.FORWARD*.081,.236,32)
    K.ring(lens,"Zest",V.FORWARD*.091,.222,.039,36,V.FORWARD)
    K.oval(lens,"Beam",V.FORWARD*.086,.197,.197,.105,nil,nil,28)
    for i=-1,1 do K.box(lens,"Carbon",V(.1*i,0,.192),.02,.363,.027,.006) end
    K.place(wheel,lens,"PilotLight",V.UP*1.326,Q(-90,V.RIGHT))
    save(base)
end

-- The outer flange is the actual tread radius, including the shoulder of the bezel.
local function sounder(scene)
    local b=K.new()
    K.pipe(b,"TideGlass",V.UP*.007,V.UP*.028,.872,96)
    K.lathe(b,"Alloy",{{.866,-.067},{1.,-.067},{1.,.004},{.972,.022},{.907,.035},
        {.884,.043},{.866,.037},{.866,-.067}},V.ZERO,96)
    K.ring(b,"Zest",V.UP*.037,.882,.011,96)
    K.ring(b,"Zest",V.UP*.019,.977,.007,96)
    for j=0,23 do
        local rot=Q(15*j,V.UP)
        local p=rot*V(0,.029,.933)
        if j%2==0 then
            K.pipe(b,"Chrome",p-V.UP*.011,p+V.UP*.009,.019,6)
            K.box(b,"Jet",p+V.UP*.009,.02,.003,.005,.001,rot)
        else
            K.box(b,"Zest",p,.012,.013,.064,.003,rot)
        end
    end
    save(K.place(scene,b,"Sounder"))
end

-- Red is the glass capsule, green the folding wings, blue the two streamers.
local function mote(scene)
    local b=K.new()
    local shell=SphereGeometry(1,24,16)
    shell:Deform(function(x,y,z)
        local r=.337*(1.-.41*y)
        return x*r,y*.54,z*r
    end)
    K.add(b,"TideMote",shell:ComputeVertexNormals(),V.ZERO,nil,Color(1,0,0))
    for s=-1,1,2 do
        K.add(b,"TideMote",PlaneGeometry(.71,1,16,6),V(s*.545,0,0),nil,Color(0,1,0))
        K.add(b,"TideMote",PlaneGeometry(1,.72,4,14),V(s*.15,-.66,0),Q(90,V.UP),Color(0,0,1))
    end
    local n=K.place(scene,b,"TideMote")
    local mesh=n:GetComponent("StaticModel")
    mesh.castShadows=false
    mesh.drawDistance=36
    n.enabled=false
    save(n)
end

local function gust(scene)
    local strips={}
    for i=0,23 do
        local band=PlaneGeometry(1,1,96,1)
        band:SetVertexColor(Color(i/255,0,0,1))
        strips[i+1]=band
    end
    local model=assert(MergeGeometries(strips,false)):ToModel()
    model.boundingBox=BoundingBox(V(-36,-17,-36),V(36,19,36))
    assert(model:Save(K.root.."Models/Breakwind.mdl"))
    local n=scene:CreateChild("Breakwind")
    local sm=n:CreateComponent("StaticModel")
    sm.model=assert(cache:GetResource("Model","Models/Breakwind.mdl"))
    sm.material=assert(cache:GetResource("Material","Materials/Breakwind.xml"))
    sm.castShadows=false
    sm.viewMask=1
    save(n)
end

local function build()
    local slots={Sailhart="Carbon Alloy Hose Nacre Jet Zest Chrome Saddlery Cerulean Oculus Windcloth Strontium",
        Keystone="Lightwell Zest Jet Beam",
        Keeper="Carbon Alloy Ember Chrome Zest Nacre Hose Jet Oculus Cerulean Strontium"}
    for name,expected in pairs(slots) do
        local prop=require("_proc."..name)()
        local actual=table.concat(prop.models[1].materials," ")
        assert(#prop.models==1 and actual==expected,name..": "..actual)
        if name=="Sailhart" then
            local studio=Scene()
            save(K.attach(studio,prop,name))
        end
    end
    local scene=Scene()
    valves(scene)
    gust(scene)
    sounder(scene)
    mote(scene)
    log:Write(LOG_INFO,"VH/DRYDOCK models="..K.count)
end

function Start()
    local ok,err=xpcall(build,function(e) return debug and debug.traceback(e) or e end)
    if not ok then log:Write(LOG_ERROR,tostring(err)) end
    engine:Exit()
end
