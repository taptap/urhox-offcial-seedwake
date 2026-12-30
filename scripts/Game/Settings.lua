-- Player options. They outlive a voyage, so they have their own file. Replays,
-- captures and timing runs keep the authored defaults and never touch it.
local Store=require "Game.Store"
local Keys=require "Game.Keys"
local Text=require "Game.Text"
local options=require "Game.Options"
local file="settings.json"

local S={
    defaults={
        language="auto",quality="high",fullscreen=false,limit=0,
        master=1.,music=1.,effects=1.,
        look=1.,invert=false,padLook=1.,padInvert=false,
        keys={},
    },
    levels={"high","medium","low"},
    -- Somebody is playing. Everything scripted passes one of these flags.
    live=not (options.route or options.clean or options.director or options.study or options.survey
        or options.meter or options.shot or options.snaps),
}
local value={}
for k,v in pairs(S.defaults) do value[k]=v end
S.value=value

-- A number that arrived as an integer is still a volume.
local function same(a,b) return type(a)==type(b) end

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
    -- A window in the background has nothing to animate for. Scripted runs often
    -- render into one on purpose.
    engine.maxInactiveFps=S.live and 10 or 0
    engine.pauseMinimized=S.live
end
function apply.master(gain) audio:SetMasterGain(SOUND_MASTER,gain) end
function apply.music(gain) audio:SetMasterGain("Ark.Song",gain) end
function apply.effects(gain)
    for _,bus in ipairs({"Wildlife","Gear","Shore","Surface","Vault","Finds","Cue"}) do audio:SetMasterGain("Ark."..bus,gain) end
end
function apply.quality(level)
    if S.onQuality then S.onQuality(level) end
end

function S.load()
    local saved=S.live and Store.read(file) or {}
    for k,v in pairs(S.defaults) do
        if saved[k]~=nil and same(saved[k],v) then value[k]=saved[k] end
    end
    if not S.live then value.language=options.lang or "zh" end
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
