-- The baked island and everything in it that moves on its own: sea and weather,
-- plants, machines, the tower lights and the film in the sunken hall. A session
-- adds the player. Developer tools open the same stage from _proc/Bench.lua.
local Machine=require "Game.Machine"
local Pose=require "Game.Pose"
local Meadow=require "Game.Meadow"
local Finish=require "Game.Finish"
local Orchard=require "Game.Orchard"
local Quality=require "Game.Quality"
local Weather=require "Game.Weather"

---@class GameStage
---@field scene Scene
---@field camera Camera
---@field coast WorldTerrain
---@field herd WildMachine[]
---@field hero ExpeditionPose
---@field weather ArkWeather
---@field network SignalNetwork
---@field film SeedTransmission
---@field lens ArkLens
---@field report fun(line:string)
---@field frames integer
local S={}
S.__index=S

---@param report fun(line:string)|nil
---@param opt table|nil only a developer run changes anything here
---@return GameStage
function S.open(report,opt)
    report,opt=report or function() end,opt or {}
    local scene=Scene()
    Meadow.init(scene)
    local file=assert(cache:GetFile("Scenes/Main.xml"),"Missing baked stage Scenes/Main.xml")
    assert(scene:LoadXML(file),"Invalid scene")
    file:Close()
    Meadow.readBounds(scene)
    renderer:SetHDRRendering(true)
    renderer:SetShadowQuality(SHADOWQUALITY_PCF_24BIT)
    -- Largest power of two for a desktop four-split static source + temporal atlas in 256 MiB.
    renderer:SetShadowMapSize(2048)
    renderer:SetVolumetricFogFroxelEnabled(true)

    local view=opt.view or 1
    ---@type Camera
    local camera=scene:GetChild("S"..view,true):GetComponent("Camera")
    local focus=scene:GetChild("F"..view,true)
    if opt.place then opt.place(camera,focus) end
    renderer:SetViewport(0,Viewport:new(scene,camera))
    ---@type WorldTerrain
    local coast=scene:GetChild("Caldera"):GetComponent("WorldTerrain")
    report(Finish.bind(scene))
    report(Orchard.load(scene))
    ---@type WildMachine[]
    local herd={}
    Machine.wake(scene,coast,herd)
    assert(#herd==4,"missing wildlife")
    local film=require("Game.Transmission").new(scene,report,opt)
    local hero=Pose.new(scene,coast)
    local weather=Weather.new(scene,camera,opt.weather or {})
    local lens=require("Game.OpticalLens")(renderer:GetViewport(0),weather.zone,opt.authored)
    if not opt.unlit then weather.prism=require("Game.Reflection")(scene,weather.zone,report) end
    local network=require("Game.Chorus").new(scene,weather)
    camera.node:GetComponent("DepthOfField"):FocusOnNode(focus)
    local self=setmetatable({scene=scene,camera=camera,coast=coast,herd=herd,hero=hero,weather=weather,
        network=network,film=film,lens=lens,report=report,frames=0},S)
    Quality.bind(self,opt.authored)
    return self
end

-- First thing in a frame. The film waits while loading shots pass the hall.
function S:update(dt,showing)
    self.frames=self.frames+1
    self.weather:update(dt)
    if showing then self.film:update(dt,nil,self.camera) end
end

-- Terrain regions arrive during the first second. Give them their grass once
-- they are there, then keep every blade in the current wind.
function S:grow()
    local n=self.frames
    if n==22 or n==57 then Meadow.refresh(self.scene) end
    if n%3==0 then Meadow.wind(self.weather.storm) end
end

-- After the camera has its final place in this frame.
function S:present()
    Meadow.cull(self.camera)
    local eye=self.camera.node.worldPosition
    Quality.dive(Orchard.focus(eye))
    local submerged=eye.y<0
    self.weather:afterMove(submerged)
    self.lens.step(submerged)
end
return S
