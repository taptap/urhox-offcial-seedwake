-- Permanent lamp positions, native probe components, post and atmosphere bindings.
local V=Vector3
local C=Color
local K=require "_proc.Kit"
local function material(name)
    local mat=assert(cache:GetResource("Material","Materials/"..name..".xml"),name)
    assert(mat:GetSurfaceShader(),name)
    return mat
end
local volumes=require "Game.ProbeVolumes"

local function probe(scene,name,location)
    -- ReflectionProbe is a registered native component in beta.79 without a Lua userdata class.
    local asset=XMLFile()
    local spec=volumes[name]
    local attributes={
        Shape="Box",["Box Half Size"]=spec[1],["Box Transition Distance"]=spec[2],
        Brightness=spec[3],["Max Distance"]=spec[4],["Face Size"]=256,
        Samples=256,["Capture View Mask"]=2
    }
    if spec[5] then attributes["Baked Data"]="ReflectionProbeData;"..spec[5] end
    local xml='<node><component type="ReflectionProbe">'
    for k,v in pairs(attributes) do
        xml=xml..'<attribute name="'..k..'" value="'..v..'" />'
    end
    assert(asset:FromString(xml..'</component></node>'))
    local n=scene:CreateChild(name)
    assert(n:LoadXML(asset:GetRoot()))
    n.position=location
end
local function fog(scene,name,loc,size,base,glow,density)
    local n=scene:CreateChild(name)
    n.position,n.scale=loc,size
    local f=n:CreateComponent("LocalFogVolume")
    f.albedo,f.emissive=base,glow
    f.radialExtinction=density
    f.heightExtinction=density*1.8
    f.heightFalloff=3.2
    f.radialFalloff=.61
    f.phaseG=.49
end
local function lamps(scene)
    local fixtures=scene:CreateChild("Luminaires")
    local b=K.new()
    ---@param p Vector3
    ---@param dir Vector3
    local function softbox(key,p,dir,w,h,color,value,range,shadow)
        local n=fixtures:CreateChild(key)
        n.position=p
        n:LookAt(p+dir,V.UP)
        local l=n:CreateComponent("Light")
        l.lightType=LIGHT_RECT
        l.sourceWidth,l.sourceHeight=w,h
        l.brightness,l.color=value,color
        l.range=range
        l.castShadows=shadow
        l.volumetricFogIntensity=.85
        l.drawDistance=140
        K.add(b,color.r>color.b and "Gold" or "Beam",ChamferBoxGeometry(w,h,.15,.035),p-dir:Normalized()*.26,
            n.rotation,nil,false)
        local rot=n.rotation
        local face=dir:Normalized()
        local backing=p-face*.68
        K.box(b,"Gunmetal",backing,w+.63,h+.59,.74,.146,rot)
        -- The hall lamps are seen from behind as well. Louvres over a pale plate and
        -- a small service light keep the back from reading as a hole.
        for i=1,4 do
            K.box(b,"Copper",backing-face*.462+rot*V(0,(i-2.5)*h*.21,0),w*.74,h*.105,.11,.022,rot*Quaternion(-27,Vector3.RIGHT))
        end
        K.box(b,"Steel",backing-face*.395,w+.31,h+.30,.09,.036,rot)
        K.add(b,"Gold",ChamferBoxGeometry(w*.44,.052,.05,.015),backing-face*.462+rot*V(0,h*.5+.06,0),rot,nil,false)
        for side=-1,1,2 do
            local rail=backing+rot*V(0,(h*.5+.093)*side,.44)
            K.box(b,"Steel",rail,w+.34,.115,.41,.035,rot)
            K.box(b,"Steel",backing+rot*V(side*(w*.5+.083),0,.5),.17,h+.46,.42,.064,rot)
        end
        if key~="ScreenGlow" then
            local sections=math.floor(w+.5)
            for k=1,sections-1 do
                K.box(b,"Gunmetal",backing+rot*V((k/sections-.5)*w,0,.53),.075,h+.06,.11,.015,rot)
            end
            local top=backing-face*.94
            K.pipe(b,"Copper",backing,top,.29,12)
            for side=-1,1,2 do
                local anchor=backing+rot*V(side*w*.4,h*.13,-.54)
                local q
                if p.z>180 then
                    q=V(-26,26,204)+(p-V(-26,p.y,204)):Normalized()*21+rot*V(w*side*.61,0,0)
                elseif p.z>100 then q=V(p.x+2*side,9,166)
                else q=V(-26+(p.x>-26 and 1 or -1)*8.13,-2.1,47+side*2.12) end
                K.pipe(b,"Steel",anchor,q,.114,7)
                K.pipe(b,"Copper",anchor,anchor+(q-anchor)*.16,.178,9)
                K.cable(b,"Rubber",{top,anchor+V(0,.41,0),(q+anchor)*.5+V(.6,-.92,0),q},.077)
            end
        end
    end
    softbox("ScreenGlow",V(-26,-7.5,68),V(0,0,-1),11.2,6.3,C(.09,.66,1),125,22,true)
    for i=-1,1,2 do
        softbox("Violet"..i,V(-26+20*i,9,199),V(-i,-.42,.21),4.3,.79,C(.23,.43,1),89,31,true)
        softbox("Arc"..i,V(-26+12*i,17,211),V(-i,-1,-.5),6,.58,C(1,.265,.086),146,33,false)
        softbox("Cove"..i,V(-26+i*8.6,-8,47),V(-i,-.23,.27),5,.85,C(.08,.75,.95),54,15,false)
    end
    softbox("Threshold",V(-26,6.8,167),V(0,-1,-.7),6,.5,C(.11,.65,.94),41,19,false)
    K.limits(K.place(fixtures,b,"Diffusers"),182)
    for index,pos in ipairs({V(-26,-7.9,56.6),V(-26,-8.25,37.21),V(-26,-6.63,80)}) do
        local n=fixtures:CreateChild("Reactor"..index)
        n.position=pos
        local l=n:CreateComponent("Light")
        l.lightType=LIGHT_POINT
        l.color=index==1 and C(1,.45,.094) or C(.067,.679,.9)
        l.brightness,l.range=11.5,17.9
        l.sourceRadius=.78
        l.volumetricFogIntensity=.67
        l.drawDistance=87
    end
end
local function light(scene)
    local sun=scene:GetChild("Helios"):GetComponent("Light")
    sun.lightFunctionMaterial=material("Iris")
    sun.lightFunctionExtent=430
    sun.lightFunctionResolution=1024
    local sky=scene:CreateChild("Ecliptic"):CreateComponent("Skybox")
    sky.model=cache:GetResource("Model","Models/Box.mdl")
    sky.material=material("BinarySky")
    local ibl=scene:GetChild("Daybreak"):GetComponent("SkyLightCapture")
    ibl.skybox=sky
    ibl.captureSource=SKY_CAPTURE_SKYBOX
    ibl.updateMode=SKY_CAPTURE_CONTINUOUS
    ibl.includeClouds=true
    local cloud=scene:GetChild("Squall"):GetComponent("VolumetricCloud")
    cloud.material=material("Tempest")
    cloud.layerBottomAltitude=1100
    cloud.layerHeight=2550
    local body=scene:GetChild("Sea"):GetComponent("WaterBody")
    body:SetCausticsMaterial(material("Lens"))
    body:SetCausticsExtent(124)
    fog(scene,"SaltMist",V(-62,2,-23),V(180,11,149),C(.48,.71,.82),C(.035,.062,.084),.0043)
    fog(scene,"SeaSpray",V(62,4,37),V(126,19,88),C(.63,.76,.79),C(.056,.069,.077),.0038)
    fog(scene,"ColdMist",V(-26,4,204),V(49,27,58),C(.31,.37,.87),C(.027,.039,.14),.014)
    lamps(scene)
    -- A broad overcast return above the open meadow, in addition to the sky probe.
    -- No luminous card in the image. The dynamic storm drives the area-weighted intensity.
    local window=scene:CreateChild("OffshoreReturn")
    window.position=V(-12,76,-247)
    window.direction=V(-.21,-1,.243):Normalized()
    local sky=window:CreateComponent("Light")
    sky.lightType=LIGHT_RECT
    sky.sourceWidth,sky.sourceHeight=137.,119.
    sky.color=C(.574,.717,1.)
    sky.range=168
    sky.specularIntensity=.064
    sky.brightness=0
    sky.volumetricFogIntensity=.0
    window.enabled=false
    local arcs=require "_proc.Fulmination"
    arcs(scene)
    probe(scene,"Mirror_Archive",V(-26,-9,53))
    probe(scene,"Mirror_Foundry",V(-26,6,204))
    probe(scene,"Mirror_Causeway",V(-26,14,-72))
    local anchors=scene:GetChild("Bookmarks")
    for i=1,8 do
        local node=anchors:GetChild("S"..i)
        local dof=node:CreateComponent("DepthOfField")
        dof.quality=DOF_QUALITY_HIGH
        dof.focalRange=(i==1 or i==7 or i==8) and 540 or 54
        dof.nearBlurScale=.31
        dof.farBlurScale=(i==1 or i==7 or i==8) and .08 or (i==2 and .31 or .56)
        dof.maxBlur=(i==1 or i==7 or i==8) and 1.05 or 3.1
        dof.bokehBrightness=.54
        local target=anchors:CreateChild("F"..i)
        target.position=node.position+node.direction*(({280,24,52,28,31,21,190,178})[i])
        dof:FocusOnNode(target)
    end
end
-- Refit.lua rebuilds the lamp housings alone.
return setmetatable({lamps=lamps},{__call=function(_,scene) light(scene) end})
