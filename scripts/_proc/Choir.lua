-- The seed network emerges on the lee of the ridges, the lagoon, and the outer islets.
local K=require "_proc.Kit"
local V,Q=Vector3,Quaternion
local function mast()
    local b=K.new()
    K.lathe(b,"Basalt",{{1.18,-2.6},{1.01,.37},{.86,.69},{.66,.79},{.46,1.33},{.38,2.72},{0,2.81}},V.ZERO,10)
    for i=0,2 do
        local a=Q(120*i,V.UP)
        K.beam(b,"Steel",a*V(.63,.62,0),a*V(.531,4.07,-.143),.212,.22,.046)
        K.beam(b,"Copper",a*V(.541,2.14,0),a*V(.211,4.82,.312),.069,.11,.019)
    end
    K.ring(b,"Ivory",V(0,2.49,0),.62,.114,14)
    K.pipe(b,"Gunmetal",V(0,2.5,0),V(0,3.54,0),.426,12,.213)
    return K.compile(b,"Belfry")
end
local function seed()
    local b=K.new()
    K.oval(b,"Beam",V.ZERO,.397,.79,.397,nil,nil,9)
    K.ring(b,"Gold",V(0,.13,0),.671,.069,16)
    return K.compile(b,"Mariner")
end
local function shaft(name,material)
    local b=K.new()
    -- One local metre of light is stretched to the actual vertical extent.
    K.add(b,material,CylinderGeometry(.885,1.,1.,22),V(0,.5,0),nil,nil,false)
    return K.compile(b,name)
end
-- Winged seeds. Each four-corner mesh carries a whorl, a launch delay and
-- a weight in vertex colour. The signal time, not frame count, drives the flight.
local function drift(choir)
    local rand=K.stream(6195)
    local plumes={}
    local function scatter(i,phase)
        local vane=PlaneGeometry(1,1,1,1)
        vane:SetVertexColor(Color(i/255.,phase,rand(.01,.999),1.))
        plumes[#plumes+1]=vane
    end
    for i=0,12 do
        for k=1,56 do scatter(i,(k-1+rand(.01,.99))/56.) end
    end
    for i=1,92 do scatter(14,(i-.5)/92.) end
    local cloud=assert(MergeGeometries(plumes,false)):ToModel()
    cloud.boundingBox=BoundingBox(V(-191,-83,-192),V(189,126,209))
    local resource="Models/Dispersal.mdl"
    assert(cloud:Save(K.root..resource))
    local root=choir:CreateChild("Dispersal")
    root.position=V(34.,87.,32.)
    local petals=root:CreateComponent("StaticModel")
    petals.model=assert(cache:GetResource("Model",resource))
    petals.material=assert(cache:GetResource("Material","Materials/Dispersal.xml"))
    petals.castShadows=false
    petals.drawDistance=983
    root.enabled=false
end

---@param scene Scene
return function(scene)
    local choir=scene:CreateChild("Chorus")
    local bell,bud=mast(),seed()
    local beam=shaft("Candle","Chorus")
    local pillar=shaft("SunSpindle","Birthright")
    local source=File(K.root.."../.cache/play/coast/headland.raw",FILE_READ)
    local function surface(x,z)
        source:Seek((1024+math.floor(x+.5)+(1024-math.floor(z+.5))*2049)*4)
        return source:ReadFloat()
    end
    local rand=K.stream(71576)
    local cells={}
    local function tower(x,z,y,scale)
        local origin=V(x,y or math.max(.036,surface(x,z)-.41),z)
        if not y then
            local n=K.attach(choir,bell,"Belfry",origin,Q(0,rand(0,360),0),V.ONE*scale)
            K.limits(n,542,89)
        end
        local lamp=origin+V.UP*(scale*3.413)
        cells[#cells+1]={pos=lamp,scale=scale,r=(lamp-V(-26,75,204)).length}
    end
    for side=-1,1,2 do
        for k=0,7 do tower(-26+side*5.1,-114+k*13.74,13.81,.481) end
        for k=0,13 do tower(-26+side*(67+k*5.91+rand(-10.1,11.3)),138-k*20, nil,rand(1.1,2.14)) end
        for k=0,7 do tower(-25+side*(21+k*19.6),144+rand(-8,13),nil,rand(.81,1.72)) end
    end
    for k=0,23 do
        local a=k*math.pi/12+.121
        tower(42+136*math.cos(a),26+123*math.sin(a),nil,rand(1.01,2.17))
    end
    for j=0,15 do
        local a=j*math.pi/8+.238
        tower(-16+245*math.cos(a),-39+236*math.sin(a),nil,rand(1.47,2.43))
    end
    source:Close()
    table.sort(cells,function(a,b) return a.r<b.r end)
    assert(#cells==100)
    for i,s in ipairs(cells) do
        local glow=K.attach(choir,bud,"Signal"..i,s.pos,Q.IDENTITY,V.ONE*s.scale)
        K.limits(glow,642,0)
        local lamp=glow:CreateComponent("Light")
        lamp.lightType=LIGHT_POINT
        lamp.color=Color(.084,.876,.951)
        lamp.brightness=11.62
        lamp.range=13.76*s.scale
        lamp.drawDistance=327
        lamp.fadeDistance=78
        lamp.sourceRadius=.67
        lamp.volumetricFogIntensity=2.34
        local column=K.attach(choir,beam,"Ray"..i,s.pos,Q.IDENTITY,
            V(1.59*s.scale,rand(16,57)*s.scale,1.59*s.scale))
        K.limits(column,667,0)
        glow.enabled=false
        column.enabled=false
    end
    local g=K.attach(choir,pillar,"Spindle",V(34.,79.,32.),Q.IDENTITY,V(16,1840,16))
    K.limits(g,2600,0)
    g.enabled=false
    -- Light spills from the flared throat onto the three rings and the fallen tracker.
    local throat=choir:CreateChild("Corona")
    throat.position=V(34.,113.,32.)
    local light=throat:CreateComponent("Light")
    light.lightType=LIGHT_POINT
    light.color=Color(.095,.727,.816)
    light.range=63.7
    light.sourceRadius=4.17
    light.specularIntensity=.74
    light.volumetricFogIntensity=.633
    light.drawDistance=785
    light.fadeDistance=89
    light.brightness=98.26
    throat.enabled=false
    drift(choir)
end
