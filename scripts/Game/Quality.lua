-- The three quality levels. Every effect runs at every level, the picture keeps its
-- full resolution and every plant stays in its place. A level decides how finely
-- effects are sampled, where plants and fish change to simpler shapes, how far the
-- grass reaches and how many lamps cast shadows.
local Orchard=require "Game.Orchard"
local Meadow=require "Game.Meadow"
local Q={
    -- The switch in the inspector. Off stays off at any depth.
    mirror=true,
}

---@class QualityLevel
---@field fog integer grid of the volumetric fog
---@field shafts integer samples along a light shaft under water
---@field cloudShadow integer texels across the cloud shadow map
---@field cloud number share of the samples through the clouds
---@field reflection integer
---@field bounce integer rays of the screen space bounce light
---@field lamps integer lamps with shadows in one picture
---@field reefLamps boolean kelp and corals throw shadows from lamps as well as the sun
---@field filter integer samples of a shadow edge
---@field shape number how long plants and grass on land keep their finer shapes
---@field reef number the same for everything that grows and swims in the sea
---@field grass number distance the grass reaches
---@field sky number seconds between two captures of the sky's light
---@field motion boolean motion vectors for the swaying reef, without them its edges are jagged
---@field thrift boolean far below the surface, skip what no longer shows there
---@type table<string,QualityLevel>
local levels={
    high={fog=VOLUMETRIC_FOG_QUALITY_HIGH,shafts=56,cloudShadow=384,cloud=1.,reflection=2,bounce=2,
        lamps=8,reefLamps=true,filter=16,shape=1.,reef=1.,grass=1.,sky=.6,motion=true,thrift=false},
    medium={fog=VOLUMETRIC_FOG_QUALITY_LOW,shafts=32,cloudShadow=224,cloud=.75,reflection=1,bounce=1,
        lamps=8,reefLamps=false,filter=16,shape=.8,reef=.6,grass=1.,sky=1.2,motion=true,thrift=true},
    low={fog=VOLUMETRIC_FOG_QUALITY_LOW,shafts=20,cloudShadow=160,cloud=.5,reflection=1,bounce=1,
        lamps=2,reefLamps=false,filter=8,shape=.4,reef=.4,grass=.6,sky=2.4,motion=false,thrift=true},
}
-- Lights leave this bit out of their mask, the sun keeps it. A plant that listens to
-- nothing else casts its shadow from the sun alone.
local sunOnly=1<<30
Q.lampMask=0xffffffff & ~sunOnly

---@param stage GameStage
---@param fixed boolean|nil films and probes set their own sampling
function Q.bind(stage,fixed)
    Q.stage,Q.fixed=stage,fixed
    for _,lamp in ipairs(stage.scene:GetComponents("Light",true)) do
        if lamp.lightType~=LIGHT_DIRECTIONAL then lamp.lightMask=math.floor(lamp.lightMask) & Q.lampMask end
    end
    Q.use(Q.name or "high")
end

---@param name string
function Q.use(name)
    Q.name=levels[name] and name or "high"
    local stage=Q.stage
    if not stage then return end
    local l=levels[Q.name]
    local weather=stage.weather
    renderer:SetVolumetricFogQuality(l.fog)
    renderer:SetShadowPCFSamples(l.filter)
    renderer:SetClusterLocalShadowMaxLights(l.lamps)
    weather.zone.ssgiQuality=l.bounce
    if not Q.fixed then weather.zone.ssrQuality=l.reflection end
    weather.capture.minCaptureInterval=l.sky
    weather.wetPass:SetShaderParameter("shaft_steps",Variant(l.shafts*1.))
    -- A texel shows the same piece of the sky at every level, or the light on the whole
    -- island would change with it. A smaller map covers less of the sky instead.
    weather.cloud.cloudShadowExtent=28000.*stage.lens.shadows(l.cloudShadow)
    Orchard.detail(l.shape,l.reef,l.reefLamps and 0xffffffff or sunOnly,l.motion)
    Meadow.detail(l.shape,l.grass)
    for _,n in ipairs(stage.scene:GetChild("Chestnuts"):GetChildren()) do
        n:GetComponent("StaticModel").lodBias=l.reef
    end
    Q.deep=nil
    Q.dive(false)
end

-- Reflections of the scene in itself drown in the haze below the waves, and what is
-- left of the clouds there passes through a moving surface.
---@param deep boolean
function Q.dive(deep)
    if Q.deep==deep then return end
    Q.deep=deep
    local l,weather=levels[Q.name],Q.stage.weather
    weather.cloud.viewSampleCountScale=deep and not Q.fixed and .1 or l.cloud
    if not Q.fixed then weather.zone.ssrEnabled=Q.mirror and not (deep and l.thrift) end
    weather.sunset.pace=deep and l.thrift and 2 or 1
end

---@param on boolean
function Q.reflect(on)
    local deep=Q.deep
    Q.mirror,Q.deep=on,nil
    Q.dive(deep or false)
end
return Q
