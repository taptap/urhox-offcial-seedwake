-- The field journal renders a skinned specimen in its own deferred viewport.
-- It shares immutable buffers with the island and owns its animation and optics.
local Machine=require "Game.Machine"
local V,Q,C=Vector3,Quaternion,Color
local min,max,sin=math.min,math.max,math.sin
---@class FieldDisplay
---@field g ArkSession
---@field scene Scene
---@field camera Camera
---@field texture Texture2D
---@field viewport Viewport
---@field surface RenderSurface
---@field rig Node
---@field a WildMachine
---@field yaw number
---@field tilt number
---@field age number
---@field drag number
---@field hold number
---@field zoom number
---@field mode integer
---@field index integer
---@field image integer
---@field frames integer
---@field context NVGContextWrapper|nil
---@field lastY number
---@field grab boolean
---@field show boolean
---@field ready boolean
local B={}
B.__index=B
local function lamp(scene,name,dir,col,n)
    local node=scene:CreateChild(name)
    node.direction=dir
    local light=node:CreateComponent("Light")
    light.lightType=LIGHT_DIRECTIONAL
    light.brightness=n
    light.color=col
end

---@param g ArkSession
function B.new(g)
    local scene=Scene()
    scene:CreateComponent("Octree")
    local env=scene:CreateChild("Studio")
    local zone=env:CreateComponent("Zone")
    zone.boundingBox=BoundingBox(V(-62,-62,-62),V(62,62,62))
    zone.fogColor=C(.011,.048,.067)
    zone.depthFogStart=28.
    zone.depthFogEnd=52.
    zone.tonemapMode=TONEMAP_MODE_ACES
    zone.bloomMode=BLOOM_MODE_MULTISCALE
    local cube=g.weather.zone:GetEnvSpecTexture()
    if cube then zone:SetEnvSpecTexture(cube) end
    zone.envTextureSpecIntensity=.89
    local rig=scene:CreateChild("Specimen")
    local camera=scene:CreateChild("DetailLens"):CreateComponent("Camera")
    camera.nearClip=.051
    camera.farClip=51
    camera.fov=33.8
    lamp(scene,"Diffusion",V(.6,-.93,.69),C(1.,.901,.798),5.71)
    lamp(scene,"CoolFill",V(-.6,-.15,.84),C(.514,.832,1.),2.86)
    lamp(scene,"Edge",V(-.71,-.82,-1.),C(.47,.973,1.),5.16)
    local tex=Texture2D:new()
    tex:SetNumLevels(1)
    assert(tex:SetSize(768,608,Graphics:GetRGBAFormat(),TEXTURE_RENDERTARGET))
    tex:SetFilterMode(FILTER_BILINEAR)
    local screen=Viewport:new(scene,camera)
    local surface=tex:GetRenderSurface()
    surface:SetViewport(0,screen)
    surface:SetUpdateMode(SURFACE_MANUALUPDATE)
    local self=setmetatable({g=g,scene=scene,rig=rig,camera=camera,texture=tex,viewport=screen,surface=surface,
        index=0,mode=1,show=true,grab=false,lastY=0.,drag=0.,hold=0.,tilt=0.,zoom=1.,image=0,age=0.,frames=0,ready=false},B)
    self:load(tonumber(g.visor and g.visor.opt.specimen) or (g.journey.step>=12 and 3 or g.journey.step>=7 and 2 or 1))
    return self
end

-- A new voyage can start while the same turntable is cached.
function B:indicators()
    if self.index~=3 then return end
    local pressure=self.g.pressure
    for i=1,3 do
        local old=self.a.bone["Plate"..i]:GetChild("PilotLight")
        if old then old:Remove() end
        local valve=pressure.valves[i]
        if valve and valve.opened then pressure:signal(self.a,i) end
    end
end

function B:load(slot)
    if slot==self.index then return end
    if self.index>0 then self.a.node:Remove() end
    self.index=slot
    self.frames=0
    self.yaw=({102.,97.,138.,116.})[slot]
    self.tilt=slot==2 and 16.5 or 7.
    self.hold=0.
    local source=self.g.herd[slot] --[[@as WildMachine]]
    local original=source.mesh --[[@as AnimatedModel]]
    local n=self.rig:CreateChild(source.kind)
    local target=n:CreateComponent("AnimatedModel")
    target.model=original.model
    for i=0,original:GetNumGeometries()-1 do
        local mat=original:GetMaterial(i)
        if mat==source.light then mat=assert(cache:GetResource("Material","Materials/Oculus.xml")) end
        assert(target:SetMaterial(i,mat))
    end
    self.a=Machine.new(n,source.kind,self.g.hero.terrain,-1)
    target.updateInvisible=true
    self:indicators()
    self:part(1)
end
function B:part(key)
    local a=self.a
    self.mode=key
    self.age=0.
    a:signal(key==1 and 0 or -1)
    a.strike=1.
    if key~=1 then
        self.yaw=({112.,177.,161.,150.})[self.index]
        self.tilt=({14.,51.,11.,13.})[self.index]
        self.hold=1.46
    end
end
function B:update(dt)
    self.hold=max(0.,self.hold-dt)
    self.age=self.age+dt
    if not self.grab and self.hold==0 then self.yaw=(self.yaw+dt*10.4)%360 end
    local a=self.a
    local eye=self.camera.node
    a.node.rotation=Q(self.yaw,V.UP)
    local phase=self.age%4.6
    local lift=self.mode==2 and sin(phase*math.pi/4.6)^2 or 0.
    if self.index==1 then
        a.listen,a.nod=lift*(1.-lift)*3.,lift
    elseif self.index==2 then
        a.speed,a.nod=4.3*lift,.64*lift
    else
        a.brace=lift
    end
    if self.mode==2 and self.index~=1 and phase>=2.3 and phase-dt<2.3 then a.strike=0. end
    a:pose(dt)
    local offset=({1.86,.046,3.39,1.24})[self.index]
    local radius=({7.82,13.64,15.98,7.63})[self.index]
    local z=self.zoom
    if self.mode==2 then z=z*(self.index==3 and .935 or .867) end
    local aim=V(0,offset,0)
    eye.position=aim+Q(self.tilt,V.RIGHT)*V(0,0,-radius*z)
    eye:LookAt(aim)
    self.surface:QueueUpdate()
    self.frames=self.frames+1
    if self.frames==24 then
        self.g.report(string.format("VH/JOURNAL %s image=%d bones=%d yaw=%.1f %dx%d",
            a.kind,self.image,a.mesh.skeleton.numBones,self.yaw,self.texture.width,self.texture.height))
    end
end
function B:render(v,x,y,w,h)
    if self.image==0 and not self.ready then
        self.context=v
        self.image=nvgCreateVideo(v,self.texture)
        self.ready=true
        assert(self.image~=0,"Specimen texture was not bound")
    end
    if self.frames<2 then return end
    nvgSave(v)
    nvgIntersectScissor(v,x,y,w,h)
    nvgBeginPath(v)
    nvgRect(v,x,y,w,h)
    nvgFillPaint(v,nvgImagePattern(v,x,y,w,h,0,self.image,1))
    nvgFill(v)
    nvgRestore(v)
end
function B:close()
    if self.image~=0 and self.context then nvgDeleteVideo(self.context,self.image) end
    self.image=0
    self.context=nil
    self.surface:SetNumViewports(0)
    self.texture:Dispose()
end
return B
