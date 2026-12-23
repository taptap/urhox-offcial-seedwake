-- The same action record is consumed by the live surveyor and by controller replays.
---@class ArkCommand
---@field botany boolean
---@field x number
---@field z number
---@field dx number
---@field dy number
---@field wheel number
---@field weapon integer|nil 0 toggles carry without changing selection, 1 and 2 select weapons
---@field crouch boolean
---@field walk boolean
---@field boost boolean
---@field burst boolean
---@field jump boolean
---@field up boolean
---@field inspect boolean
---@field scan boolean
---@field aim boolean
---@field fire boolean
---@field press boolean
---@field use boolean
---@field free boolean
---@field reset boolean
---@field menu boolean
local M={}
local function held(key) return input:GetKeyDown(key) end
local function pressed(key) return input:GetKeyPress(key) end
function M.neutral()
    return {botany=false,x=0.,z=0.,dx=0.,dy=0.,wheel=0.,crouch=false,walk=false,boost=false,burst=false,
        jump=false,up=false,inspect=false,scan=false,aim=false,fire=false,press=false,use=false,
        free=false,reset=false,menu=false} --[[@as ArkCommand]]
end

--- Read the mouse once per frame. All consumers get the same button edges.
function M.read()
    local c=M.neutral()
    c.x=(held(KEY_D) and 1 or 0)-(held(KEY_A) and 1 or 0)
    c.z=(held(KEY_W) and 1 or 0)-(held(KEY_S) and 1 or 0)
    local delta=input.mouseMove
    c.dx,c.dy=delta.x,delta.y
    c.wheel=input.mouseMoveWheel
    if pressed(KEY_1) then c.weapon=1
    elseif pressed(KEY_2) then c.weapon=2
    elseif pressed(KEY_X) then c.weapon=0 end
    c.crouch=pressed(KEY_C)
    c.walk=held(KEY_V)
    c.boost=held(KEY_LSHIFT) or held(KEY_RSHIFT)
    c.burst=pressed(KEY_LSHIFT) or pressed(KEY_RSHIFT)
    c.jump=pressed(KEY_SPACE)
    c.up=held(KEY_SPACE)
    c.inspect=pressed(KEY_TAB)
    c.menu=pressed(KEY_ESCAPE)
    c.botany=pressed(KEY_Q)
    c.scan=pressed(KEY_F)
    c.aim=input:GetMouseButtonDown(MOUSEB_RIGHT)
    c.fire=input:GetMouseButtonDown(MOUSEB_LEFT)
    c.press=input:GetMouseButtonPress(MOUSEB_LEFT)
    c.use=pressed(KEY_E)
    c.free=pressed(KEY_F9)
    c.reset=pressed(KEY_R)
    return c
end

function M.cursor(visible)
    if visible then
        input.mouseMode=MM_ABSOLUTE
        input.mouseVisible=true
    else
        input.mouseVisible=false
        input.mouseMode=MM_RELATIVE
    end
end
return M
