-- One live weather system for play, the inspector, capture and the film.
local V=Vector3
local C=Color
local seabirds=require "Game.Gliders"
local SunsetSea=require "Game.SunsetSea"
local sin,cos,rad=math.sin,math.cos,math.rad
local function sat(x) return math.min(1,math.max(0,x)) end
local function smooth(a,b,x) local q=sat((x-a)/(b-a)) return q*q*(3-2*q) end
local function lerp(a,b,f) return a+(b-a)*f end
local function approach(a,b,rate) return a+math.min(rate, math.max(-rate,b-a)) end
local function set(m,n,v) m:SetShaderParameter(n,Variant(v)) end

---@type table<string,number[]>
local seasons={dusk={17.12,0,0},storm={16.58,1,0},dive={15.2,.67,1},night={22.3,0,0}}
---@class ArkWeather
---@field scene Scene
---@field camera Camera
---@field descent boolean
---@field zone Zone
---@field sun Light
---@field bounce Light
---@field arcs Node[]
---@field lightning Material
---@field sky Material
---@field clouds Material
---@field iris Material
---@field water Material
---@field sunset table
---@field rill Material
---@field pools Vector3[]
---@field lens Material
---@field snow Material
---@field drift GpuInstancedMesh
---@field surveyLamp Light
---@field wetPass Material
---@field prism Material|nil
---@field pulse Material
---@field cloud VolumetricCloud
---@field capture SkyLightCapture
---@field body WaterBody
---@field waves FFTWaterSurface
---@field ocean WaterWorld
---@field compute ComputeDispatch
---@field field Texture2D
---@field atmosphere SkyAtmosphere
---@field wetId integer
---@field pulseId integer
---@field wet number
---@field storm number
---@field night number
---@field diving number
---@field flash number
---@field radius number
---@field energy number
---@field pulseTime number
---@field hour number
---@field elapsed number
---@field clockRate number
---@field wind number
---@field spectrumWind number|nil
---@field appliedHour number|nil
---@field appliedStorm number|nil
---@field appliedWet number|nil
---@field appliedPrism Material|nil
---@field targetHour number
---@field approachingBay boolean
---@field targetStorm number
---@field targetDive number
---@field rainFX boolean
---@field scanFX boolean
---@field fixed boolean
---@field origin Vector3
---@field mode string
---@field profile string|nil
---@field fixedTime number|nil
local W={}
W.__index=W
---@param scene Scene
---@param camera Camera
---@param opts table<string,any>
---@return ArkWeather
function W.new(scene,camera,opts)
    seabirds.bind(scene)
    local env=scene:GetChild("Daybreak")
    local sea=scene:GetChild("Sea")
    local zone=env:GetComponent("Zone")
    local cs=ComputeDispatch:new()
    assert(graphics:GetComputeShaderSupport(),"GPU compute required")
    assert(cs:SetShader("Shaders/BLGL/RefractionCS.shader"),cs:GetLastError())
    local field=assert(cs:CreateImage2D("field_map",512,512),cs:GetLastError())
    local surface=assert(cache:GetResource("Material","Materials/Monsoon.xml"))
    local scan=assert(cache:GetResource("Material","Materials/Resonance.xml"))
    local body=sea:GetComponent("WaterBody")
    local lens=assert(body:GetCausticsMaterial())
    local drift=scene:GetChild("Wilds"):GetChild("Drift"):GetComponent("GpuInstancedMesh")
    local snow=drift:GetMaterial(0)
    assert(snow:SetSurfaceTexture("refraction",field))
    assert(lens:SetSurfaceTexture("refraction",field))
    assert(surface:SetSurfaceTexture("refraction",field))
    local wetId=zone:AddGBufferPostProcess(surface)
    local pulseId=zone:AddGBufferPostProcess(scan)
    assert(wetId~=0 and pulseId~=0,"GBuffer pass registration")
    local helios=scene:GetChild("Helios"):GetComponent("Light")
    local cloud=scene:GetChild("Squall"):GetComponent("VolumetricCloud")
    local skybox=scene:GetChild("Ecliptic"):GetComponent("Skybox")
    local capture=env:GetComponent("SkyLightCapture")
    capture.skybox=skybox
    capture.includeClouds=true
    -- beta.79's skybox cube pass and a close skinned view can disagree on
    -- the joint palette for one draw. The atmospheric source captures the same
    -- light, frozen atmosphere LUTs and 3D clouds without a second model view.
    -- Use the custom sky's disk-free capture for aerials and probe surveys.
    capture.captureSource=(opts.survey or camera.node.worldPosition.y>390) and
        SKY_CAPTURE_SKYBOX or SKY_CAPTURE_ATMOSPHERE
    local self=setmetatable({
        scene=scene, camera=camera, descent=false, zone=zone, arcs={scene:GetChild("ArcField1"),scene:GetChild("ArcField2"),scene:GetChild("ArcField3")},
        lightning=assert(cache:GetResource("Material","Materials/Afterlight.xml")), sun=helios, sky=skybox.material,
        bounce=scene:GetChild('OffshoreReturn'):GetComponent('Light'),
        atmosphere=scene:GetChild("Firmament"):GetComponent("SkyAtmosphere"),
        cloud=cloud, clouds=cloud.material, capture=capture, iris=helios.lightFunctionMaterial,
        pools={},rill=scene:GetChild("Cataract1",true):GetComponent("StaticModel").material,
        water=sea:GetComponent("StaticModel").material, body=body, waves=sea:GetComponent("FFTWaterSurface"),
        ocean=scene:GetWaterWorld(), lens=lens, compute=cs, field=field,
        drift=drift,snow=snow,surveyLamp=scene:GetChild("SurveyBeam",true):GetComponent("Light"),
        wetPass=surface,wetId=wetId,pulse=scan,pulseId=pulseId,
        rainFX=true,scanFX=true,wet=0.0,storm=0.0,night=0.0,diving=0.0,flash=0.0,
        origin=V.ZERO,radius=0.0,energy=0.0,pulseTime=99.0,
        hour=17.0,elapsed=0.0,clockRate=0.0,mode="dusk",wind=0.0,
        fixedTime=tonumber(opts.at),fixed=opts.clean==true,profile=opts.mode,
    },W) --[[@as ArkWeather]]
    for i,id in ipairs({"basin_a","basin_b","basin_c"}) do
        local impact=scene:GetChild("Cataract"..i,true):GetVar("Basin"):GetVector3()
        assert(impact.z>1,"missing cataract impact")
        self.pools[i]=V(impact.x,.68,impact.y)
        set(self.water,id,impact)
    end
    set(self.water,"caustics_enabled",0.0) -- use the receiver-space HDR light function instead
    set(self.water,"wind_direction",Vector2(.951,-.309))
    self:choose(opts.mode or "dusk",true)
    self:exposure(self.fixed)
    self.sunset=SunsetSea.new(self.water)
    self:update(0)
    capture:RequestCapture()
    return self
end

function W:choose(name,cut)
    local preset=seasons[name] or seasons.dusk
    self.mode=name
    self.approachingBay=name=="storm" and not cut
    self.targetHour,self.targetStorm,self.targetDive=preset[1],preset[2],preset[3]
    self.clockRate=0
    if cut then
        self.hour,self.storm,self.diving=self.targetHour,self.targetStorm,self.targetDive
        self.wet=sat(self.storm*1.55)
    end
end

-- The arch masks the first glimpse of sky. Bring the sun round while crossing
-- the exposed span, before the camera and the swimmer enter the water column.
-- Rain, the wind spectrum and diffuse fill still change on contact with the sea.
function W:revealBay()
    self.approachingBay=false
    if self.targetHour==seasons.storm[1] and self.clockRate==0 then
        self.targetHour=seasons.dive[1]
    end
end

function W:exposure(locked)
    self.fixed=locked
    local z=self.zone
    z.autoExposureEnabled=true
    z.autoExposurePlusEnabled=true
    z.autoExposureMinBrightness=locked and 1 or -.234
    z.autoExposureMaxBrightness=locked and 1 or 2.39
    z.autoExposureForceTarget=locked
    z.autoExposureSpeedUp=2.8
    z.autoExposureSpeedDown=1.45
    z.tonemapExposure=-.18
end

function W:ping(position)
    self.origin=position
    self.pulseTime=0.0
end

function W:passes(dt,t)
    self.wet=approach(self.wet,sat(self.storm*1.55),dt*(self.storm>.15 and .31 or .045))
    local cs=self.compute
    assert(cs:SetShaderParameter("clock_s",t),cs:GetLastError())
    assert(cs:DispatchThreads(512,512),cs:GetLastError())
    local wet=self.rainFX and self.wet or 0.
    if wet~=self.appliedWet then
        set(self.wetPass,"wetness",wet)
        self.appliedWet=wet
    end
    -- Refraction and terrain coverage remain enabled when the inspector disables rain.
    self.zone:SetGBufferPostProcessEnabled(self.wetId,true)
    self.pulseTime=self.pulseTime+dt
    self.energy=1-smooth(1.65,2.5,self.pulseTime)
    self.radius=self.pulseTime*37
    local origin=self.origin
    local listening=self.scanFX and origin.y<-.18 and self.energy>0
    set(self.snow,"echo",Vector4(origin.x,origin.y,origin.z,listening and self.pulseTime or 0.))
    if self.energy>0 then
        set(self.pulse,"origin",self.origin)
        set(self.pulse,"radius",self.radius)
        set(self.pulse,"charge",self.energy)
        set(self.pulse,"rain",self.storm)
    end
    self.zone:SetGBufferPostProcessEnabled(self.pulseId,self.scanFX and self.energy>0)
end

-- Sample after the jaw and gimbal have moved, so the waterline and suspended
-- plankton use the transform that the beam mesh renders this frame.
function W:afterMove(submerged)
    -- Zooid is additive with zero flux above the waterline, no depth or shadows.
    if self.drift.enabled~=submerged then self.drift.enabled=submerged end
    if not submerged then return end
    local lamp=self.surveyLamp
    local p,d=lamp.node.worldPosition,lamp.node.worldDirection
    local source=Vector4(p.x,p.y,p.z,lamp.enabledEffective and lamp.range or 0.)
    set(self.water,"survey_lamp",source)
    set(self.water,"survey_axis",d)
    set(self.water,"survey_right",lamp.node.worldRight)
    set(self.snow,"lamp",source)
    set(self.snow,"cone",Vector4(d.x,d.y,d.z,math.tan(rad(lamp.outerConeAngle))))
end

function W:update(dt)
    self.elapsed=self.elapsed+dt
    local t=self.fixedTime or self.elapsed
    seabirds.fly(self.descent and t-4.706 or t,self.descent)
    if self.clockRate~=0 then self.targetHour=(self.targetHour+dt*self.clockRate)%24 end
    self.hour=approach(self.hour,self.targetHour,dt*.84)
    self.storm=approach(self.storm,self.targetStorm,dt*.34)
    self.diving=approach(self.diving,self.targetDive,dt*.45)
    local st=self.storm
    local hour=self.hour
    local daylight=cos((hour-12)*math.pi/12)
    local night=1-smooth(-.22,.08,daylight)
    local dusk=(1-smooth(.05,.56,daylight))*(1-night)
    self.night=night
    local pulse=t%8.6
    local flash=st^3*(math.exp(-math.abs(pulse-1.64)*25)+.51*math.exp(-math.abs(pulse-1.86)*38)
        +.86*math.exp(-math.abs(pulse-6.26)*15))
    self.flash=flash
    local bolt=1+(math.floor(t/8.6)+(pulse>4 and 1 or 0))%3
    for i,n in ipairs(self.arcs) do n.enabled=flash>.033 and i==bolt end
    set(self.lightning,"intensity",flash^.64)
    set(self.lightning,"stroke",pulse-(pulse>4 and 6.26 or pulse>1.76 and 1.86 or 1.64))
    local strike=self.arcs[bolt].worldPosition
    set(self.clouds,"arc_origin",strike)
    set(self.sky,"discharge_axis",(strike+V.UP*328.-self.camera.node.worldPosition):Normalized())
    local alt=rad(lerp(4+57*math.max(0,daylight),25,night))
    local az=rad(lerp(-32+(17.12-hour)*17,69,night))
    local dir=V(sin(az)*cos(alt),sin(alt),cos(az)*cos(alt))
    local sun=self.sun
    local sea=self.water
    local color=C(lerp(1,.41,night),lerp(1-.23*dusk,.65,night),lerp(.96-.45*dusk,1,night))
    local slope=Vector2(dir.x,dir.z)*(.75/math.sqrt(1-.75^2*(1-dir.y*dir.y)))
    local changed=self.appliedHour~=hour or self.appliedStorm~=st
    -- Keep the transform and the CSM anchor stable between actual changes in solar time.
    if self.appliedHour~=hour then
        sun.node.direction=-dir
        sun.color=color
        set(sea,"sun_direction",dir)
        set(self.lens,"slope",slope)
        set(self.wetPass,"slope",slope)
        self.appliedHour=hour
    end
    local eye=self.camera.node.worldPosition
    local bay=smooth(.18,2.85,-eye.y)*smooth(103.,81.,eye.z)*(1.-night)
    local transmission=bay*(1.-st*.24)
    set(self.wetPass,"transmission",transmission)
    if eye.y<0 then
        set(self.snow,"sun_path",V(slope.x,slope.y,transmission))
    end
    sun.brightness=lerp(7.7+.6*dusk,1.14,night)*(1-.71*st)*(1.+.78*bay)+2.65*flash
    sun.volumetricFogIntensity=.95+st*.73
    local zone=self.zone
    -- Keep the open-water meter from lifting the whole bay when it sees the dark hull.
    zone.autoExposureBias=self.fixed and 1 or .481-.56*bay
    -- Preserve the cloud-bearing capture and its occlusion. Overcast light has a larger
    -- diffuse-to-direct ratio than the clear sunset under the same exposure.
    local bounce=st*st*(1.-night)*(1.-.91*self.diving)
    zone.envTextureDiffIntensity=1.32+.42*dusk+.23*st+2.87*bounce
    self.bounce.node.enabled=bounce>.0001
    self.bounce.brightness=8470.*bounce
    zone.envTextureSpecIntensity=1.25-.04*st
    -- The film can override fog after this update. Restore it even at a fixed hour.
    zone.fogColor=C(lerp(.42+dusk*.17,.027,night),lerp(.62,.069,night),lerp(.77-.22*dusk,.14,night))
    zone.depthFogDensity=.47+.179*st
    zone.volumetricFogDensity=.000828+.00119*st
    zone.volumetricFogScatteringColor=C(.6+.29*dusk,.71,.93-.21*dusk)
    self.cloud.weatherTime=t
    if changed then
        for _,m in ipairs({self.sky,self.clouds}) do
            set(m,"dusk",dusk)
            set(m,"storm",st)
            set(m,"darkness",night)
        end
        set(self.clouds,"coverage",-.21+.277*st-.08*night)
    end
    set(self.sky,"calendar",t)
    set(self.clouds,"calendar",t)
    set(self.sky,"lightning",flash)
    set(self.clouds,"lightning",flash)
    set(self.iris,"clock_s",t)
    local speed=7.6+st*7.7
    if self.appliedStorm~=st then
        set(self.iris,"cloud_cover",.43+.37*st)
        set(self.wetPass,"rainfall",st)
        set(sea,"wind_speed",speed)
        set(sea,"whitecap_threshold",.4-st*.12)
        set(sea,"sss_strength",1.12+.74*st)
        self.appliedStorm=st
    end
    if math.abs(self.wind-speed)>.35 or (st==self.targetStorm and self.wind~=speed) then
        self.wind=speed
    end
    -- The engine works out a new wave spectrum on the CPU and stands still for
    -- about 70 ms. Do that once for a change in the weather, at its very start:
    -- the open sea is still drawn from its other waves then, see openSea in
    -- Tide.shader. A small change in the wind keeps the spectrum it has.
    local goal=7.6+self.targetStorm*7.7
    if not self.spectrumWind or math.abs(self.spectrumWind-goal)>3.5 then
        self.waves:SetWindSpeed(goal)
        -- The displacement bound is a guaranteed extent, not a sample of the
        -- current wave. Keep half a metre of headroom like the engine example.
        local domain=self.body:GetBounds()
        local peak=self.waves:GetHeight()+self.waves:GetDisplacementBound()+.5
        self.body:SetBounds(domain.min,V(domain.max.x,peak,domain.max.z))
        self.spectrumWind=goal
    end
    local tide=self.ocean:GetTime()
    self.sunset:update(tide)
    set(self.rill,"inflow",tide)
    set(self.rill,"radiance",(.84+.067*sun.brightness)*(1.-.643*night))
    set(sea,"scroll_time",tide)
    set(sea,"sun_color",V(color.r,color.g,color.b)*sun.brightness)
    -- Reflection probes bind after the initial weather update.
    if self.prism and (changed or self.prism~=self.appliedPrism) then
        local key=1-.79*night-.52*st*(1-night)
        local air=V(.294+dusk*.117,.365+dusk*.045,.412-.019*dusk)
        set(self.prism,"airlight",air*((1.-.935*night)*(1.-.648*st)))
        set(self.prism,"bridge_tint",V(key,key*(1+.35*st+.55*night),key*(1+.84*st+.88*night)))
        self.appliedPrism=self.prism
    end
    self:passes(dt,t)
end

return W
