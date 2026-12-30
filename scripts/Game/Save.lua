-- One voyage, written at every checkpoint. Each module that owns progress has a
-- save() that returns plain values and a load(g,data) that puts them back
-- without replaying effects. This file only collects them and picks the place
-- to stand. A chapter is a save that nobody had to earn.
local Store=require "Game.Store"
local Settings=require "Game.Settings"
local Book=require "Game.Journal"
local file,version="voyage.json",1
local S={dirty=false,wait=0.}

---@param g ArkSession
function S.capture(g)
    local j=g.journey
    -- The lift is one way. A save made above it goes back to its platform.
    local step=math.min(j.step,14)
    local core=j.coreReady
    if step==14 and not core then step=13 end
    return {
        version=version,step=step,core=core,elapsed=j.elapsed,ended=j.step==16 or nil,
        riding=g.boarded,wind=g.pressure.wind,bonuses=g.player.bonuses,
        signals=g.signals:save(),homeward=g.homeward:save(),dial=g.dial:save(),duel=g.duel:save(),
        pressure=g.pressure:save(),flowers=g.flowers:save(),focus=g.focus:save(),keeps=g.keeps:save(),song=g.song:save(),
    }
end

-- Rebuild a voyage from a fresh start.
---@param g ArkSession
---@param data table
function S.apply(g,data)
    local j,p=g.journey,g.player
    j:again(g,true)
    local step=data.step
    j.elapsed=data.elapsed or 0.
    g.boarded=data.riding or false
    g.sentries[1].owned=g.boarded
    for k,v in pairs(data.bonuses or {}) do p.bonuses[k]=v end
    g.dial:load(g,data.dial or {})
    g.signals:load(g,data.signals or {})
    g.homeward:load(g,data.homeward or {})
    if step>=6 then g.damage:open() end
    j.key=step>=10
    j.seed.enabled=not j.key
    j.coreReady=step==14 and data.core or false
    g.pressure.wind=data.wind or (step>1 and 1. or 0.)
    g.duel:load(g,data.duel or {})
    if step>=12 then
        g.pressure:prime(g)
        g.pressure:load(g,data.pressure or {})
    end
    g.flowers:load(g,data.flowers or {})
    g.focus:load(g,data.focus or {})
    g.keeps:load(g,data.keeps or {})
    g.song:load(g,data.song or {})
    j:stage(g,step,true)
    g.weather:choose(step>=7 and "dive" or step==6 and "storm" or "dusk",true)
    if step>=12 then
        g.weather.targetStorm,g.weather.storm=.97,.97
        g.weather.wet=1.
    end
    g.weather.capture:RequestCapture()
    j:recover(g)
    j.visible=0.
    if j.coreReady then j:reseat(g) end
    g.report("VH/LOAD step="..step)
end

-- Chapters in the order of the title menu. Everything the story needs before
-- that point is done, optional finds are not.
local early={lit={"wind"},armed=true}
local gate={lit={"wind","gate1","gate2"},armed=true}
local hall={lit={"wind","gate1","gate2","lens1","lens2"},armed=true}
local all={lit={"wind","gate1","gate2","lens1","lens2","valve1","valve2"},armed=true}
local letters={received={true,true},first=1,passage="bubble"}
local chapters={
    {step=1},
    {step=4,riding=true,signals=early},
    {step=7,riding=true,signals=gate},
    {step=8,riding=true,signals=gate,dial=letters},
    {step=12,riding=true,signals=hall,dial=letters,duel={stem=true}},
    {step=14,core=true,riding=true,signals=all,dial=letters,pressure={count=3},duel={stem=true,cleared=true}},
}
S.chapters=#chapters
function S.chapter(g,i)
    S.apply(g,chapters[i])
    if i>1 then g.journey:notify({"toast.chapter","chapter."..i..".name"},3.2) end
    S.touch()
end

---@return table|nil
function S.read()
    if not Settings.live then return end
    local data=Store.read(file)
    if data and data.version==version and math.type(data.step)=="integer" and data.step>=1 and data.step<=14 then return data end
end

-- Text id of the chapter a save belongs to.
function S.place(data) return "act."..Book.act(data.step) end

function S.touch() S.dirty=true end

-- Several finds often land in the same second. Write them together, never
-- while falling back to a checkpoint.
---@param g ArkSession
function S.update(g,dt)
    if not S.dirty or not Settings.live then return end
    S.wait=S.wait+dt
    if S.wait<1.2 or g.hp<=0 or not g.player.active then return end
    S.dirty,S.wait=false,0.
    if g.journey.step>1 or g.flowers.count+g.keeps.count.light+g.keeps.count.memory>0 then
        Store.write(file,S.capture(g))
    end
end

function S.flush(g)
    if S.dirty and Settings.live and g.journey.step>1 then Store.write(file,S.capture(g)) end
    S.dirty=false
end
function S.erase()
    S.dirty=false
    if Settings.live then Store.erase(file) end
end
return S
