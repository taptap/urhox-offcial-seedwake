-- 守灯 (KEEP THE LIGHT). Standalone character scaffold and baked stage.
---@type Scene
local scene_
---@type Camera
local camera_
local Machine=require "Game.Machine"
---@type WildMachine[]
local animals_={}
local Pose=require "Game.Pose"
---@type ExpeditionPose
local hero_
local Meadow=require "Game.Meadow"
local Finish=require "Game.Finish"
local Weather=require "Game.Weather"
local Settings=require "Game.Settings"
---@type ArkWeather
local weather_
---@type fun(underwater:boolean)
local lens_
---@type WorldTerrain
local coast_
---@type table<string,any>
local opt=require "Game.Options"
---@type File|nil
local receipt
---@type ArkSession|nil
local game_
---@type PufferShoals|nil
local shoals_
---@type PrismSurvey|nil
local survey_
-- Fixed-step advancement belongs to recording and the optional pose review only.
---@type PVDirector|HeroStudy|nil
local director_
---@type SeedTransmission
local film_
---@type SignalNetwork
local network_
local frames,elapsed,copies=0,0.0,0.0
local shutdown=0
---@type any
local meter_

local function report(line)
    if receipt and receipt:WriteLine(line) then
        receipt:Flush()
        -- During play a second synchronous console write can stall the main thread.
        -- Keep startup markers for the profiler and the full mirror in trace mode.
        if game_ and frames>0 and shutdown==0 and not opt.trace then return end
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

function Start()
    if opt.log then receipt=File(opt.log,FILE_WRITE) end
    if opt.trace then SubscribeToEvent("LogMessage","CaptureRuntimeLog") end
    scene_=Scene()
    Meadow.init(scene_)
    local file=assert(cache:GetFile("Scenes/Main.xml"), "Missing baked stage Scenes/Main.xml")
    assert(scene_:LoadXML(file),"Invalid scene")
    file:Close()
    Meadow.readBounds(scene_)
    Settings.load()
    renderer:SetHDRRendering(true)
    renderer:SetShadowQuality(SHADOWQUALITY_PCF_24BIT)
    -- Largest power of two for a desktop four-split static source + temporal atlas in 256 MiB.
    renderer:SetShadowMapSize(2048)
    renderer:SetShadowPCFSamples(16)
    renderer:SetVolumetricFogFroxelEnabled(true)
    renderer:SetVolumetricFogQuality(VOLUMETRIC_FOG_QUALITY_HIGH)
    local index=tonumber(opt.camera) or 1
    camera_=scene_:GetChild("S"..index,true):GetComponent("Camera")
    if opt.eye and opt.aim then
        local function coords(s)
            local x,y,z=string.match(s,"([^_]+)_([^_]+)_([^_]+)")
            local a,b,c=tonumber(x),tonumber(y),tonumber(z)
            assert(a and b and c,"bad camera: "..tostring(s))
            return Vector3(a,b,c)
        end
        camera_.node.position=coords(opt.eye)
        camera_.node:LookAt(coords(opt.aim))
        scene_:GetChild("F"..index,true).position=coords(opt.aim)
        camera_.fov=tonumber(opt.fov) or camera_.fov
    end
    report("VH/CAMERA eye="..camera_.node.worldPosition:ToString().." dir="..camera_.node.worldDirection:ToString())
    renderer:SetViewport(0,Viewport:new(scene_,camera_))
    coast_=scene_:GetChild("Caldera"):GetComponent("WorldTerrain")
    report(Finish.bind(scene_))
    local Orchard=require "Game.Orchard"
    report(Orchard.load(scene_))
    Machine.wake(scene_,coast_,animals_)
    assert(#animals_==4,"missing wildlife")
    if opt.threat then
        for _,a in ipairs(animals_) do a:signal(tonumber(opt.threat) or 2) end
    end
    film_=require("Game.Transmission").new(scene_,report,opt.atlas)
    hero_=Pose.new(scene_,coast_)
    if opt.px then
        hero_.actor.position=Vector3(tonumber(opt.px) or 0,tonumber(opt.py) or 0,tonumber(opt.pz) or 0)
        hero_.actor.rotation=Quaternion(tonumber(opt.facing) or 0,Vector3.UP)
    end
    SubscribeToEvent(scene_,"SceneDrawableUpdateFinished","ConformRig")
    weather_=Weather.new(scene_,camera_,opt)
    lens_=require("Game.OpticalLens")(renderer:GetViewport(0),weather_.zone)
    if opt.survey then
        survey_=require("_proc.Mirrors").new(scene_,opt.survey,report)
    elseif opt.probes~="0" then
        weather_.prism=require("Game.Reflection")(scene_,weather_.zone,report)
    end
    if opt.scan then
        weather_:ping(Vector3(-26,12,-125))
        weather_.pulseTime=tonumber(opt.scan) or .45
    end
    network_=require("Game.Chorus").new(scene_,weather_)
    if opt.choir then
        network_:elevate(tonumber(opt.lift) or 102.)
        network_:illuminate(tonumber(opt.choir) or 9.)
        report(network_:check())
    end
    local focus=camera_.node:GetComponent("DepthOfField")
    focus:FocusOnNode(scene_:GetChild("F"..index,true))
    if opt.study then
        local sitting=require("_proc.HeroStudy").new(scene_,weather_,network_,hero_,film_,opt,report)
        director_=sitting
        SubscribeToEvent("PostRenderUpdate",function() sitting:sample() end)
    elseif opt.director then
        local Director=require "_proc.PVDirector"
        director_=Director.new(scene_,weather_,network_,hero_,animals_,film_,opt,report)
    elseif not opt.camera or opt.play or opt.route then
        -- Play and controller replays use the same expedition, gear and gates.
        hero_.carry=require("Game.ParasolCarry").new(scene_,hero_)
        game_=require("Game.Session").new(scene_,hero_,weather_,animals_,opt,report,network_)
        report("VH/STORY lanterns=8+12 kit=parasol layers="..hero_.fsm:GetNumLayers())
    end
    SubscribeToEvent("PostUpdate","AfterMove")
    SubscribeToEvent("InputFocus","ChangeFocus")
    if not game_ then shoals_=require("Game.Puffers").new(scene_) end
    if opt.meter and not director_ then meter_=require("_proc.FrameMeter").open(opt,report) end
    report("VH/READY view=S"..index.." "..graphics.width.."x"..graphics.height.." "..graphics.apiName..
        " temporal="..tostring(renderer.temporalShadows).." cache="..tostring(renderer:GetTemporalShadowStaticCache())..
        " atlas="..renderer.temporalShadowMaxBytes.." cluster="..tostring(renderer:GetClusterLocalShadowsEnabled()))
    SubscribeToEvent("Update","HandleUpdate")
end

---@param data PostUpdateEventData
function AfterMove(_,data)
    if game_ then game_:after(data:GetFloat("TimeStep")) end
    Meadow.cull(camera_)
    local submerged=camera_.node.worldPosition.y<0
    weather_:afterMove(submerged)
    lens_(submerged)
end

-- Alt-Tab must not leave the crab swinging at nobody.
---@param data InputFocusEventData
function ChangeFocus(_,data)
    if Settings.live and game_ and not data:GetBool("Focus") then game_:rest() end
end

function ConformRig()
    hero_:ik(weather_)
    if game_ then
        hero_.carry:pose()
        game_.duel:blade(game_)
    end
    if weather_.prism then hero_:occlusion(weather_.prism) end
    if frames==105 or frames==143 or (opt.pose and frames>0 and frames%120==0) then report(hero_:check()) end
end

---@param eventData UpdateEventData
function HandleUpdate(_,eventData)
    -- Allow the last queued refraction compute pass to reach the GPU before stopping.
    if (game_ and game_.exiting) or (survey_ and survey_.done) or (director_ and director_.done) then
        if meter_ then meter_:finish() end
        shutdown=shutdown+1
        if shutdown>=3 then report("VH/EXIT after final present") engine:Exit() end
        return
    end
    local dt=eventData:GetFloat("TimeStep")
    frames=frames+1
    if meter_ then meter_:sample(dt,game_) end
    if opt.trace and frames<12 then report("VH/UPDATE "..frames) end
    if opt.scan then weather_.pulseTime=tonumber(opt.scan) or .45 end
    if director_ then
        director_:tick(frames)
        Meadow.brush(1./60,hero_,animals_)
    else
        weather_:update(dt)
    end
    if shoals_ then
        local swimmer=hero_.state=="Dive" and hero_.actor.worldPosition+Vector3.UP*.94 or nil
        local cast=opt.director and (director_ --[[@as PVDirector]]).cast or nil
        shoals_:update(weather_.fixedTime or weather_.elapsed,director_ and 1./60 or dt,swimmer,swimmer and cast or nil)
    end
    if director_ then return end
    -- Loading views crossing the exhibition must not start its media clock.
    if not (game_ and game_.arrival and not game_.arrival.ready) then film_:update(dt,nil,camera_) end
    if survey_ and frames>=125 and Finish.idle() then survey_:draw(frames) end
    if not game_ then network_:turn(tonumber(opt.at) or weather_.elapsed,opt.choir and 1 or 0) end
    if frames==83 or frames==135 or frames==331 then report(film_:check()) end
    if game_ then game_:update(dt)
    else
        hero_.pitch=tonumber(opt.tilt) or 0
        -- Lock secondary animation phase in fixed portrait views without changing player or PV time.
        if opt.phase then hero_.elapsed=(tonumber(opt.phase) or 0.)-dt end
        hero_:animate(dt,opt.pose or "Ground",tonumber(opt.stride) or 0,weather_.storm)
    end
    if frames==22 or frames==57 then Meadow.refresh(scene_) end
    if frames%3==0 then Meadow.wind(weather_.storm) end
    for _,a in ipairs(animals_) do
        if not game_ then a:pose(dt) end
        if frames==74 then report(a:check()) end
    end
    if not game_ then Meadow.brush(dt,hero_,animals_) end
    if frames==60 then
        report("VH/VIEW "..graphics.width.."x"..graphics.height)
        report(string.format("VH/SWELL wind=%.2f bound=%.4f domain=%.4f",weather_.waves:GetWindSpeed(),
            weather_.waves:GetDisplacementBound(),weather_.body:GetBounds().max.y))
        local test=Vector3(-26,0,117)
        report("VH/TERRAIN ready="..tostring(coast_.drawingReady).." regions="..coast_.numResidentRegions..
            " shore="..coast_:GetHeight(Vector3(-31,0,-228)).." portal="..tostring(coast_:IsHole(test))..
            " loaded="..tostring(coast_:IsCollisionReady(test))..
            " ibl="..tostring(scene_:GetChild("Daybreak"):GetComponent("SkyLightCapture").ready)..
            " light="..weather_.sun.brightness.." grass="..Meadow.count.." bakeReady="..tostring(Finish.idle()).." csmBytes="..renderer:GetTemporalShadowMemoryUse()..
            " fields="..string.format("%X",(math.floor(camera_.viewMask)>>8)&63))
    end
    if frames>60 then
        elapsed=elapsed+dt
        copies=copies+renderer:GetTemporalShadowStaticCacheStatistics().y
        if frames%60==0 and (opt.clean or frames<=180) then
            report(string.format("VH/METRIC frames=%d fps=%.2f draws=%d triangles=%d staticCopies=%.0f",frames,
                60/math.max(elapsed,.001),graphics.numBatches,graphics.numPrimitives,copies))
            elapsed,copies=0.0,0.0
        end
    end
end

function Stop()
    if game_ then require("Game.Save").flush(game_) end
    if meter_ then meter_:finish() end
    if director_ then director_:close() end
    if game_ and game_.sound then game_.sound:close() end
    if game_ and game_.visor then game_.visor:close() end
    if film_ then film_:close() end
end
