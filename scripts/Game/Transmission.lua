-- The silent six-second film is carried by a VideoScreen3D. A smaller copy of the very
-- same MP4 lies next to it as plain pictures. The low quality level and offline renders
-- show that one, which needs no decoder and a seventh of the memory.
local Screen=require "urhox-libs/Video/VideoScreen3D"
local V,Q=Vector3,Quaternion
local min=math.min
local film="Transmission/Seedbank.mp4"
-- Behind the loading screen nobody sees a slow frame. Three sections at this pace
-- take between three and four seconds.
local splitRate=.6
-- A place on the shore from which the film may start, out of sight of the hall.
local shore={node={worldPosition=V(-26.,20.,-180.)}}

-- Read three keyframe-aligned sections of the same silent film together.
-- This groups the native texture uploads into fewer Vulkan frames.
local function releaseParts(parts)
    if parts then
        for _,part in ipairs(parts) do part.player:Stop() end
    end
end

local function openPart(file,async)
    local player=VideoPlayer:new()
    if async then
        if not player.AsyncLoad or not player:AsyncLoad(file,1280,720) then return end
    elseif not player:Load(file,1280,720) then return end
    player:SetMuted(true)
    player:SetVolume(0.)
    player:SetLoop(not async)
    player:SetPlaybackRate(splitRate)
    return {player=player}
end

local function prepareParts()
    local parts={}
    for i=2,3 do
        local file="Transmission/Seedbank-P"..i..".mp4"
        local part=cache:Exists(file) and openPart(file,false)
        if not part then
            releaseParts(parts)
            return nil
        end
        parts[#parts+1]=part
    end
    return parts
end

---@class SeedTransmission
---@field screen any
---@field cacheLoop ArkDial|nil
---@field tried boolean
---@field spots {lamp: Light, brightness: number}[]
---@field display CustomGeometry
---@field feed Material
---@field directory string|nil
---@field slice Texture2D|nil
---@field reel Texture2D[]
---@field decoder boolean
---@field native boolean
---@field parked boolean
---@field prerollStart number|nil
---@field parts table[]|nil
---@field batchSlot integer|nil
---@field checkedFirst boolean|nil
---@field phase number
---@field confirm number
---@field key Node
---@field lens Material
---@field berth Vector3
---@field time number
---@field sheet number
---@field slices integer
---@field tick number
---@field report any
---@field looped boolean
local T={}
T.__index=T
---@param scene Scene
---@param opt table atlas=true never opens the player, looped=false never keeps the loop in
--- memory, split=false reads it with one player
function T.new(scene,report,opt)
    local option={width=11.196,height=6.288,position=V(-26,-7.55,67.75),rotation=Q(180,V.UP),
        showFrame=false,videoWidth=1280,videoHeight=720,autoPlay=false,loop=true,muted=true,
        volume=0.,doubleSided=true}
    local screen=Screen.Create(scene,option)
    local display=screen:GetScreenNode():GetComponent("CustomGeometry")
    display.viewMask=1
    display.castShadows=false
    display.drawDistance=110
    local clocked=assert(cache:GetResource("Material","Materials/Lanternfilm.xml")):Clone()
    display:SetMaterial(clocked)
    ---@type {lamp: Light, brightness: number}[]
    local spots={}
    for i,lamp in ipairs(scene:GetChild("ScreenGlow",true):GetComponents("Light",true)) do
        assert(lamp.lightType==LIGHT_SPOT)
        spots[i]={lamp=lamp,brightness=lamp.brightness}
    end
    local key=scene:GetChild("Keystone",true)
    assert(#spots>0 and cache:Exists(film))
    local video=false
    if not opt.atlas and screen.player_ then
        video=screen:LoadVideo(film)==true
    end
    local self=setmetatable({screen=screen,display=display,feed=clocked,spots=spots,reel={},
        lens=key:GetComponent("StaticModel"):GetMaterial(0),
        key=key,berth=key.position,tried=false,decoder=video,native=false,parked=video,phase=0.,time=0.,confirm=0.,
        sheet=-1.,slices=0,tick=-1.,report=report,looped=opt.looped~=false},T)
    report("VH/ARCHIVE signal="..film.." video="..tostring(video).." fallback=90x640x360")
    if video and self.looped and opt.split~=false and GetPlatform()=="Windows" and graphics.apiName=="Vulkan"
        and screen.player_.SetPlaybackRate then
        self.parts=prepareParts()
    end
    if not video then
        -- Three large pictures. Read them now, not when the film gets there.
        for page=1,3 do self.reel[page]=assert(cache:GetResource("Texture2D","Transmission/Seedbank"..page..".png")) end
    end
    self:update(0.)
    return self
end
-- In a fixed-step take the media player cannot follow the wall clock. Feed
-- the exact decoded MP4 frame back to its original in-world surface instead.
function T:sample(t)
    local id=math.floor(t*30.+.00001)%180
    if self.sheet~=id then
        local picture=Image:new()
        assert(picture:Load(string.format("%s/%03d.png",self.directory,id)))
        assert(picture.width==1280 and picture.height==720)
        local slice=Texture2D:new()
        slice.sRGB=true
        assert(slice:SetData(picture))
        self.slice=slice
        assert(self.feed:SetSurfaceTexture("images",slice))
        self.feed:SetShaderParameter("single_frame",Variant(1.))
        self.sheet=id
    end
end
function T:atlas(t)
    if self.directory then
        self:sample(t)
    else
        local current=math.floor(t*15.)%90
        local page=math.floor(current/30)+1
        if self.sheet~=page then
            if not self.reel[page] then
                self.reel[page]=assert(cache:GetResource("Texture2D","Transmission/Seedbank"..page..".png"))
            end
            assert(self.feed:SetSurfaceTexture("images",self.reel[page]))
            self.sheet=page
        end
        local cell=current%30
        self.feed:SetShaderParameter("offset",Variant(Vector2(cell%5,math.floor(cell/5))))
    end
    self.feed:SetShaderParameter("cycle",Variant(t/6.))
    self.feed:SetShaderParameter("iris",Variant(1.52+.15*math.sin(t*math.pi)))
end

-- The muted display is still outside the draw distance. Pace the decoder so
-- a long frame need not skip a page and force another lap of texture uploads.
-- Keep the lamps and the visible film on the original six-second clock.
local function finishPreroll(self,phase)
    releaseParts(self.parts)
    self.parts=nil
    self.screen.player_:SetPlaybackRate(1.)
    local ready=self.cacheLoop and self.cacheLoop.ready or 0
    self.report(string.format("VH/PREROLL pages=%d elapsed_ms=%d phase=%.3f",
        ready,(Time:GetSystemTime()-self.prerollStart)%4294967296,phase))
    self.prerollStart=nil
    if not (self.cacheLoop and self.cacheLoop.complete) then
        self.screen:Seek(phase)
    end
end

-- The short clips loop every 60 pages. If a hitch skipped pages in the
-- first section, read it once more without seeking the live player or
-- waiting for the full film to wrap. Playback stays on the original clock.
local function retryFirstSection(self)
    self.checkedFirst=true
    for i=1,60 do
        if not self.cacheLoop.pages[i] then
            local part=openPart(film,true)
            if part then
                part.player:Play()
                self.parts[#self.parts+1]=part
            end
            return
        end
    end
end

---@param camera Camera|nil
function T:update(dt,lock,camera)
    self.time=lock or self.time+dt
    -- Start far enough out to finish caching before the display is visible.
    if self.parked and camera and not lock then
        local d=(self.display.node.worldPosition-camera.node.worldPosition).length
        if d<(self.looped and 313. or self.display.drawDistance+16.) then
            self.parked=false
            self.time=0.
            if self.looped and d>self.display.drawDistance+32. and GetPlatform()=="Windows"
                and graphics.apiName=="Vulkan" and self.screen.player_.SetPlaybackRate then
                self.screen.player_:SetPlaybackRate(self.parts and splitRate or .5)
                self.prerollStart=Time:GetSystemTime()
            end
            if self.prerollStart and self.parts then
                for _,part in ipairs(self.parts) do
                    part.player:Play()
                end
            elseif self.parts then
                releaseParts(self.parts)
                self.parts=nil
            end
            self.screen:Play()
            self.confirm=1.12
            self.report(string.format("VH/ARCHIVE start=0 range=%.3f",d))
        end
    end
    local displayPhase,take
    if self.prerollStart then
        local elapsed=(Time:GetSystemTime()-self.prerollStart)%4294967296
        displayPhase=(elapsed%6000)*.001
        if lock or not camera or elapsed>=24000 or
            (self.display.node.worldPosition-camera.node.worldPosition).length<=self.display.drawDistance+32. then
            finishPreroll(self,displayPhase)
            displayPhase=nil
        elseif self.parts then
            -- Wait one media tick for all decoders to prime. Pull each stream
            -- only once per tick; readbacks still drain on intervening frames.
            local slot=math.floor(elapsed*splitRate*30/1000)
            -- Allow all 60 pages plus decoder startup and GPU readback latency.
            if not self.checkedFirst and slot>=68 and self.cacheLoop then
                retryFirstSection(self)
            end
            take=slot>0 and slot~=self.batchSlot
            self.batchSlot=slot
            if take then
                for _,part in ipairs(self.parts) do part.player:Update() end
            end
        end
    end
    if not self.parked and take~=false then self.screen:Update() end
    local live=self.decoder and not self.parked and self.screen:IsReady() and self.screen:GetVideoWidth()>0 and
        (self.prerollStart or self.screen:GetCurrentTime()>.015) and lock==nil
    if live and not self.native then
        self.display:SetMaterial(self.screen.material_)
        self.report("VH/ARCHIVE decoded="..self.screen:GetVideoWidth().."x"..self.screen:GetVideoHeight()..
            " seconds="..self.screen:GetDuration())
        self.native=true
    end
    if self.native and (lock~=nil or not self.screen:IsReady()) then
        self.display:SetMaterial(self.feed)
        self.native=false
    end
    if self.native and not self.parked then
        if not self.tried and self.looped then
            self.tried=true
            self.cacheLoop=require("Game.Chronograph").new(self.screen.player_:GetTexture(),self.report)
        end
        local loop=self.cacheLoop
        if loop then
            -- Two laps are enough. Do not keep the decoder running all game for a last page or two.
            if not self.prerollStart and loop.ready>=171 and loop.reads>=400 then loop:settle(self.screen:GetCurrentTime()) end
            loop:advance(self.screen,dt,displayPhase,self.parts,take)
            if self.cacheLoop.failure~="" then
                self.report("VH/DIAL use stream "..self.cacheLoop.failure)
                self.cacheLoop=nil
            elseif self.cacheLoop.complete then
                self.phase=self.cacheLoop.phase
            end
        end
        if self.prerollStart and (not self.cacheLoop or self.cacheLoop.complete) then
            finishPreroll(self,displayPhase)
        end
    end
    if self.confirm>0. then
        self.confirm=self.confirm-dt
        if self.confirm<=0. then self.report(self:check()) end
    end
    local t=(displayPhase or self.cacheLoop and self.cacheLoop.complete and self.phase or
        self.native and self.screen:GetCurrentTime() or self.time)%6.
    if not self.native and (lock or not self.parked or self.sheet<0) then self:atlas(t) end
    local sweep=math.sin(t*math.pi/3)
    local breath=.5+.5*math.cos(t*math.pi)
    -- The film was graded against a 125-unit panel. Preserve the baked balance across its beams.
    local level=(91.+breath*32+sweep*12)/125.
    local tint=Color(.067+.17*breath,.692+.184*breath,.989-.135*breath)
    for _,spot in ipairs(self.spots) do
        spot.lamp.brightness=spot.brightness*level
        spot.lamp.color=tint
    end
    -- Keep the bearing scale legible as the light turns inside it.
    self.lens:SetShaderParameter("cycle",Variant(t/6.))
    self.key.rotation=Q(28*sweep,V.UP)*Q(6*sweep,0,4*math.cos(t*math.pi/3))
    self.key.position=self.berth+V(0,.143*math.sin(t*2*math.pi/3),0)
    local index=math.floor(t*(self.native and 30 or 15))
    if not self.parked and self.tick~=index then self.slices=self.slices+1 self.tick=index end
end

-- Read the loop into video memory before anybody can see the hall. Without this
-- the uploads stall the first steps of the game.
---@return number share that is ready. 1 as well when there is nothing to wait for
function T:preload(dt)
    if not self.decoder or not self.looped or not self.parts and self.parked then return 1. end
    if self.tried and not self.cacheLoop then return 1. end
    local loop,start=self.cacheLoop,self.prerollStart
    -- Out of time on a slow machine, see update(). The rest is read during the ride.
    if loop and not start then return 1. end
    -- The decoders drop a page now and then. The last few would cost another lap each.
    if loop and loop.ready>=171 and (Time:GetSystemTime()-start)%4294967296>3600 then loop:settle() end
    self:update(dt,nil,shore)
    loop=self.cacheLoop
    return loop and (loop.complete and 1. or min(.99,loop.ready/180.)) or 0.
end

function T:check()
    local position=self.cacheLoop and self.cacheLoop.complete and self.phase or self.native and self.screen:GetCurrentTime() or self.time
    return string.format("VH/ARCHIVE clock=%.3f frames=%d media=%s spots=%d level=%.3f parked=%s pages=%d",
        position,self.slices,self.native and "VideoScreen3D" or (self.directory and "frame-locked" or "atlas"),
        #self.spots,self.spots[1].lamp.brightness/self.spots[1].brightness,tostring(self.parked),self.cacheLoop and self.cacheLoop.ready or 0)
end
function T:close()
    releaseParts(self.parts)
    self.parts=nil
    self.screen:Destroy()
end
return T
