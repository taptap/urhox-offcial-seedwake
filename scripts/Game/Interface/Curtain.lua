-- The very first picture. Reading the island in holds the window up for about ten
-- seconds, which would otherwise be ten seconds of white. This draws what the
-- loading screen in Arrival.lua starts with, so the change between them is not seen.
local P=require "Game.Interface.Pen"
local Arrival=require "Game.Interface.Arrival"
local T=require "Game.Text"
local C={frames=0}
---@type NVGContextWrapper|nil
local context

local function draw()
    local v=context
    local w,h=graphics.width,graphics.height
    local scale=math.min(w/1312.,h/846.)
    nvgBeginFrame(v,w,h,1.)
    nvgScale(v,scale,scale)
    w,h=w/scale,h/scale
    P.band(v,0,0,w,h,P.oil)
    Arrival.wordmark(nil,v,w*.5,h*.5-96,math.min(668,w*.49),1.)
    P.title(v,w*.5,h-128,T"title.loading",18,P.paper,P.mid,1.7,241,"sans",w-80)
    nvgEndFrame(v)
    C.frames=C.frames+1
end

function C.open()
    context=nvgCreate(1)
    nvgCreateFont(context,"folio","Fonts/SeedwakeSerif.ttf")
    nvgCreateFont(context,"sans","Fonts/MiSans-Regular.ttf")
    SubscribeToEvent(context,"NanoVGRender",draw)
end

-- Drawn and handed to the screen.
function C.up() return C.frames>=3 end

function C.close()
    UnsubscribeFromEvent(context,"NanoVGRender")
    P.close()
    nvgDelete(context)
    context=nil
end
return C
