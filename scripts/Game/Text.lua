-- Everything the player can read, looked up by id: T"title.start", T("toast.vent",name,count).
-- The tables live in Game/Text/. A menu can change the language at any time, so
-- game state keeps ids and the interface resolves them while drawing.
local Keys=require "Game.Keys"
local Text={language="zh",languages={"zh","en"}}
local tables={}
local missing={}

local function flatten(out,branch,prefix)
    for k,v in pairs(branch) do
        local id=prefix..k
        if type(v)=="table" then flatten(out,v,id..".") else out[id]=v end
    end
    return out
end
for _,name in ipairs(Text.languages) do
    tables[name]=flatten({},require("Game.Text."..name),"")
end

-- {use} becomes the key or button bound to that action. Chinese key names sit
-- directly against the sentence, Latin ones keep the spaces around them.
local expanded,revision={},-1
local function expand(line)
    return (line:gsub("( ?){(%w+)}( ?)",function(before,action,after)
        local label=Keys.label(action)
        local lead=label:byte(1)
        if lead>=0xe3 and lead<=0xe9 then return label end
        return before..label..after
    end))
end

local function lookup(id)
    if revision~=Keys.revision then expanded,revision={},Keys.revision end
    local line=expanded[id]
    if line then return line end
    line=tables[Text.language][id] or tables.zh[id]
    if not line then
        if not missing[id] then
            missing[id]=true
            print("VH/TEXT missing "..tostring(id))
        end
        return tostring(id)
    end
    if line:find("{",1,true) then line=expand(line) end
    expanded[id]=line
    return line
end

function Text.has(id) return tables.zh[id]~=nil end

-- Game state holds an id, or {id,...} when the line has blanks. A blank can be
-- filled by another id.
---@param line string|table
function Text.say(line)
    if type(line)~="table" then return line=="" and "" or lookup(line) end
    local blanks={}
    for i=2,#line do
        local value=line[i]
        blanks[i-1]=type(value)=="string" and Text.has(value) and lookup(value) or value
    end
    return lookup(line[1]):format(table.unpack(blanks))
end

-- "auto" follows the system. Everything except Chinese starts in English.
function Text.use(name)
    if name=="auto" or not tables[name] then
        local system=localization and localization:GetSystemLanguage() or ""
        name=system:lower():sub(1,2)=="zh" and "zh" or "en"
    end
    if name~=Text.language then
        Text.language=name
        Keys.rename()
    end
    return name
end

-- Without arguments a percent sign is ordinary text.
return setmetatable(Text,{__call=function(_,id,...)
    if select("#",...)==0 then return lookup(id) end
    return lookup(id):format(...)
end})
