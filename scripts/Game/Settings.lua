-- Player options. They outlive a voyage, so they have their own file. Replays,
-- captures and timing runs keep the authored defaults and never touch it.
local Store=require "Game.Store"
local Keys=require "Game.Keys"
local Text=require "Game.Text"
local file="settings.json"

local S={
    defaults={
        language="auto",quality="medium",fullscreen=false,limit=0,
        master=1.,music=1.,effects=1.,
        look=1.,invert=false,padLook=1.,padInvert=false,
        keys={},
    },
    levels={"high","medium","low"},
    -- Somebody is playing. A developer run leaves this off.
    live=false,
    loading=false,
}
local value={}
for k,v in pairs(S.defaults) do value[k]=v end
S.value=value

-- A number that arrived as an integer is still a volume.
local function same(a,b) return type(a)==type(b) end

-- A window in the background has nothing to animate for, unless it is still loading:
-- the first start compiles shaders for minutes. Scripted runs often render into such
-- a window on purpose.
---@param loading boolean
function S.busy(loading)
    S.loading=loading
    engine.maxInactiveFps=S.live and (loading and 1000 or 10) or 0
    engine.pauseMinimized=S.live and not loading
end

local apply={}
function apply.language(name) S.language=Text.use(name) end
function apply.keys(overrides) Keys.bind(overrides) end
function apply.fullscreen(on)
    if S.live and graphics:GetFullscreen()~=on then graphics:ToggleFullscreen() end
end
function apply.limit(fps)
    -- The engine takes the lower of both limits, and 0 would count as the lower
    -- one. No limit is therefore a rate nothing reaches.
    engine.maxFps=S.live and (fps>0 and fps or 1000) or 0
    S.busy(S.loading)
end
function apply.master(gain) audio:SetMasterGain(SOUND_MASTER,gain) end
function apply.music(gain) audio:SetMasterGain("Ark.Song",gain) end
function apply.effects(gain)
    for _,bus in ipairs({"Wildlife","Gear","Shore","Surface","Vault","Finds","Cue"}) do audio:SetMasterGain("Ark."..bus,gain) end
end
function apply.quality(level) require("Game.Quality").use(level) end

---@param live boolean read and keep the player's own file
---@param lang string|nil language of a developer run
---@param quality string|nil quality level of a developer run
function S.load(live,lang,quality)
    S.live=live
    local saved=live and Store.read(file) or {}
    for k,v in pairs(S.defaults) do
        if saved[k]~=nil and same(saved[k],v) then value[k]=saved[k] end
    end
    if not live then value.language,value.quality=lang or "zh",quality or "high" end
    for k in pairs(value) do if apply[k] then apply[k](value[k]) end end
end

function S.set(key,v)
    if value[key]==v and type(v)~="table" then return end
    value[key]=v
    if apply[key] then apply[key](v) end
    if S.live then Store.write(file,value) end
end

function S.reset()
    for k,v in pairs(S.defaults) do S.set(k,type(v)=="table" and {} or v) end
end
return S
