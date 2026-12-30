-- Developer entry. Opens the stage of main.lua for replays, still frames, studies
-- of the heroine, light probes, recordings and timing. tools/play.py starts it as
-- soon as a -vh- flag is given. Settings and saves of the player stay untouched.
local Stage=require "Game.Stage"
local Session=require "Game.Session"
local Settings=require "Game.Settings"
local Meadow=require "Game.Meadow"
local Finish=require "Game.Finish"
---@type table<string,any>
local opt=require "_proc.Flags"
---@type GameStage
local stage
---@type ArkSession|nil
local game
---@type File|nil
local receipt
---@type PufferShoals|nil
local shoals
---@type PrismSurvey|nil
local survey
-- Fixed-step advancement belongs to recording and the optional pose review only.
---@type PVDirector|HeroStudy|nil
local director
---@type any
local meter
---@type Gallery|nil
local gallery
local elapsed,copies,closing=0.,0.,0

local function report(line)
    if receipt and receipt:WriteLine(line) then
        receipt:Flush()
        -- During play a second synchronous console write can stall the main thread.
        -- Keep startup markers for the profiler and the full mirror in trace mode.
        if game and stage.frames>0 and closing==0 and not opt.trace then return end
    end
    print(line)
end

---@param data LogMessageEventData
function CaptureRuntimeLog(_,data)
    if receipt then
        receipt:WriteLine("TRACE "..data:GetString("Message"))
        receipt:Flush()
    end
end

-- -vh-eye=1_2_3 -vh-aim=4_5_6 -vh-fov=40
local function place(camera,focus)
    local function coords(s)
        local x,y,z=string.match(s,"([^_]+)_([^_]+)_([^_]+)")
        local a,b,c=tonumber(x),tonumber(y),tonumber(z)
        assert(a and b and c,"bad camera: "..tostring(s))
        return Vector3(a,b,c)
    end
    if opt.eye and opt.aim then
        camera.node.position=coords(opt.eye)
        camera.node:LookAt(coords(opt.aim))
        focus.position=coords(opt.aim)
        camera.fov=tonumber(opt.fov) or camera.fov
    end
    report("VH/CAMERA eye="..camera.node.worldPosition:ToString().." dir="..camera.node.worldDirection:ToString())
end

-- Routes that click on panels need them.
local panels={tour=true,inspect=true,studio=true,pause=true,journal=true,retrace=true}

-- Route name to the controller that plays it.
local function driver()
    local route=opt.route
    if not route then return end
    if route=="tour" or route=="express" or route=="bridge" then
        return require("_proc.JourneyTest").new(route,report,opt.proof,opt.revisit)
    end
    return require("_proc.FieldTest").new(route,report)
end

function Start()
    -- For tools/shaders.py. Adds to the file of an earlier run.
    if opt.shaders then graphics:BeginDumpShaders(opt.shaders) end
    if opt.log then receipt=File(opt.log,FILE_WRITE) end
    if opt.trace then SubscribeToEvent("LogMessage","CaptureRuntimeLog") end
    Settings.load(false,opt.lang,opt.quality)
    local view=tonumber(opt.camera) or 1
    stage=Stage.open(report,{view=view,place=place,weather=opt,atlas=opt.atlas or opt.quality=="low",
        looped=opt.loopcache~="0",split=not opt.camera,authored=opt.director or opt.survey or opt.study,
        unlit=opt.survey or opt.probes=="0"})
    local scene,weather,hero,herd,network=stage.scene,stage.weather,stage.hero,stage.herd,stage.network
    if opt.threat then
        for _,a in ipairs(herd) do a:signal(tonumber(opt.threat) or 2) end
    end
    if opt.px then
        hero.actor.position=Vector3(tonumber(opt.px) or 0,tonumber(opt.py) or 0,tonumber(opt.pz) or 0)
        hero.actor.rotation=Quaternion(tonumber(opt.facing) or 0,Vector3.UP)
    end
    if opt.survey then survey=require("_proc.Mirrors").new(scene,opt.survey,report) end
    if opt.scan then
        weather:ping(Vector3(-26,12,-125))
        weather.pulseTime=tonumber(opt.scan) or .45
    end
    if opt.choir then
        network:elevate(tonumber(opt.lift) or 102.)
        network:illuminate(tonumber(opt.choir) or 9.)
        report(network:check())
    end
    if opt.study then
        local sitting=require("_proc.HeroStudy").new(scene,weather,network,hero,stage.film,opt,report)
        director=sitting
        SubscribeToEvent("PostRenderUpdate",function() sitting:sample() end)
    elseif opt.director then
        director=require("_proc.PVDirector").new(scene,weather,network,hero,herd,stage.film,opt,report)
    elseif not opt.camera or opt.play or opt.route then
        local route=opt.route
        local manual=not opt.clean and not route
        game=Session.new(stage,{driver=driver(),interactive=manual,intro=manual or opt.hud,menu=manual and not opt.meter,
            visor=manual or opt.hud or panels[route] or opt.revisit})
        if opt.facing then game.orbit.yaw=tonumber(opt.facing) or 0 end
        if opt.tilt then game.orbit.pitch=tonumber(opt.tilt) or 0 end
        report("VH/STORY lanterns=8+12 kit=parasol layers="..hero.fsm:GetNumLayers())
    end
    if not game then shoals=require("Game.Puffers").new(scene) end
    if game and opt.gallery then gallery=require("_proc.Gallery").new(opt,report) end
    if opt.meter and not director then meter=require("_proc.FrameMeter").open(opt,report) end
    report("VH/READY view=S"..view.." "..graphics.width.."x"..graphics.height.." "..graphics.apiName..
        " temporal="..tostring(renderer.temporalShadows).." cache="..tostring(renderer:GetTemporalShadowStaticCache())..
        " atlas="..renderer.temporalShadowMaxBytes.." cluster="..tostring(renderer:GetClusterLocalShadowsEnabled()))
    SubscribeToEvent("Update","HandleUpdate")
    SubscribeToEvent("PostUpdate","HandlePostUpdate")
    SubscribeToEvent(scene,"SceneDrawableUpdateFinished","HandlePose")
end

---@param data PostUpdateEventData
function HandlePostUpdate(_,data)
    if game then game:after(data:GetFloat("TimeStep")) end
    stage:present()
end

function HandlePose()
    local hero,weather,frames=stage.hero,stage.weather,stage.frames
    if game then game:pose() else hero:ik(weather) end
    if weather.prism then hero:occlusion(weather.prism) end
    if frames==105 or frames==143 or (opt.pose and frames>0 and frames%120==0) then report(hero:check()) end
end

local function facts()
    local scene,weather,coast=stage.scene,stage.weather,stage.coast
    report("VH/VIEW "..graphics.width.."x"..graphics.height)
    report(string.format("VH/SWELL wind=%.2f bound=%.4f domain=%.4f",weather.waves:GetWindSpeed(),
        weather.waves:GetDisplacementBound(),weather.body:GetBounds().max.y))
    local test=Vector3(-26,0,117)
    report("VH/TERRAIN ready="..tostring(coast.drawingReady).." regions="..coast.numResidentRegions..
        " shore="..coast:GetHeight(Vector3(-31,0,-228)).." portal="..tostring(coast:IsHole(test))..
        " loaded="..tostring(coast:IsCollisionReady(test))..
        " ibl="..tostring(scene:GetChild("Daybreak"):GetComponent("SkyLightCapture").ready)..
        " light="..weather.sun.brightness.." grass="..Meadow.count.." bakeReady="..tostring(Finish.idle()).." csmBytes="..renderer:GetTemporalShadowMemoryUse()..
        " fields="..string.format("%X",(math.floor(stage.camera.viewMask)>>8)&63))
end

---@param data UpdateEventData
function HandleUpdate(_,data)
    -- Allow the last queued refraction compute pass to reach the GPU before stopping.
    if (game and game.exiting) or (survey and survey.done) or (director and director.done) then
        if meter then meter:finish() end
        closing=closing+1
        if closing>=3 then report("VH/EXIT after final present") engine:Exit() end
        return
    end
    local dt=data:GetFloat("TimeStep")
    local hero,herd,weather=stage.hero,stage.herd,stage.weather
    if meter then meter:sample(dt,game) end
    if gallery and gallery:step(game --[[@as ArkSession]],dt) then game.exiting=true return end
    if opt.scan then weather.pulseTime=tonumber(opt.scan) or .45 end
    if director then
        stage.frames=stage.frames+1
        director:tick(stage.frames)
        Meadow.brush(1./60,hero,herd)
    else
        -- Loading views crossing the exhibition must not start its media clock.
        stage:update(dt,not (game and game.arrival and not game.arrival.ready))
    end
    local frames=stage.frames
    if opt.trace and frames<12 then report("VH/UPDATE "..frames) end
    if shoals then
        local swimmer=hero.state=="Dive" and hero.actor.worldPosition+Vector3.UP*.94 or nil
        local cast=opt.director and (director --[[@as PVDirector]]).cast or nil
        shoals:update(weather.fixedTime or weather.elapsed,director and 1./60 or dt,swimmer,swimmer and cast or nil)
    end
    if director then return end
    if survey and frames>=125 and Finish.idle() then survey:draw(frames) end
    if not game then stage.network:turn(tonumber(opt.at) or weather.elapsed,opt.choir and 1 or 0) end
    if frames==83 or frames==135 or frames==331 then report(stage.film:check()) end
    if game then game:update(dt)
    else
        hero.pitch=tonumber(opt.tilt) or 0
        -- Lock secondary animation phase in fixed portrait views without changing player or PV time.
        if opt.phase then hero.elapsed=(tonumber(opt.phase) or 0.)-dt end
        hero:animate(dt,opt.pose or "Ground",tonumber(opt.stride) or 0,weather.storm)
    end
    stage:grow()
    for _,a in ipairs(herd) do
        if not game then a:pose(dt) end
        if frames==74 then report(a:check()) end
    end
    if not game then Meadow.brush(dt,hero,herd) end
    if frames==60 then facts() end
    if frames>60 then
        elapsed=elapsed+dt
        copies=copies+renderer:GetTemporalShadowStaticCacheStatistics().y
        if frames%60==0 and (opt.clean or frames<=180) then
            report(string.format("VH/METRIC frames=%d fps=%.2f draws=%d triangles=%d staticCopies=%.0f",frames,
                60/math.max(elapsed,.001),graphics.numBatches,graphics.numPrimitives,copies))
            elapsed,copies=0.,0.
        end
    end
end

function Stop()
    if opt.shaders then graphics:EndDumpShaders() end
    if meter then meter:finish() end
    if director then director:close() end
    if game then game:close() end
    if stage then stage.film:close() end
end
