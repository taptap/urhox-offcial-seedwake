-- 守灯 (KEEP THE LIGHT). Opens the stage, starts a voyage on it and passes the
-- engine's events on. Replays, captures and recordings start from _proc/Bench.lua.
local Stage=require "Game.Stage"
local Session=require "Game.Session"
local Settings=require "Game.Settings"
local Save=require "Game.Save"
local Curtain=require "Game.Interface.Curtain"
---@type GameStage
local stage
---@type ArkSession
local game
local closing=0

function Start()
    Settings.load(true)
    Curtain.open()
    SubscribeToEvent("Update","HandleUpdate")
end

local function open()
    -- The film in the hall takes 633 MB of video memory. The low level shows a small copy.
    stage=Stage.open(nil,{atlas=Settings.value.quality=="low"})
    game=Session.new(stage)
    Curtain.close()
    SubscribeToEvent("PostUpdate","HandlePostUpdate")
    SubscribeToEvent(stage.scene,"SceneDrawableUpdateFinished","HandlePose")
    SubscribeToEvent("InputFocus","HandleFocus")
end

---@param data UpdateEventData
function HandleUpdate(_,data)
    if not game then
        if Curtain.up() then open() end
        return
    end
    if game.exiting then
        -- The last queued refraction pass still has to reach the GPU.
        closing=closing+1
        if closing>=3 then engine:Exit() end
        return
    end
    local dt=data:GetFloat("TimeStep")
    stage:update(dt,not game.arrival or game.arrival.ready)
    game:update(dt)
    stage:grow()
end

---@param data PostUpdateEventData
function HandlePostUpdate(_,data)
    game:after(data:GetFloat("TimeStep"))
    stage:present()
end

-- Between the animation and the draw: feet, hands and weapons find their places.
function HandlePose()
    game:pose()
    stage.hero:occlusion(stage.weather.prism)
end

-- Alt-Tab must not leave the crab swinging at nobody.
---@param data InputFocusEventData
function HandleFocus(_,data)
    if not data:GetBool("Focus") then game:rest() end
end

function Stop()
    if not game then return end
    Save.flush(game)
    game:close()
    stage.film:close()
end
