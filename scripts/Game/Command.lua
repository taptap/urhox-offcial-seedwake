-- The same action record is consumed by the live surveyor and by controller replays.
-- Keyboard, mouse and pad all end up here. Nothing else in the game reads a device.
local Keys=require "Game.Keys"
local Settings=require "Game.Settings"
local abs,sqrt,max,min=math.abs,math.sqrt,math.max,math.min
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
function M.neutral()
    return {botany=false,x=0.,z=0.,dx=0.,dy=0.,wheel=0.,crouch=false,walk=false,boost=false,burst=false,
        jump=false,up=false,inspect=false,scan=false,aim=false,fire=false,press=false,use=false,
        free=false,reset=false,menu=false} --[[@as ArkCommand]]
end

-- Rescale the stick outside its dead zone, so a light push starts from zero.
local function stick(pad,xAxis,yAxis,dead)
    local x,y=pad:GetAxisPosition(xAxis),pad:GetAxisPosition(yAxis)
    local length=sqrt(x*x+y*y)
    if length<dead then return 0.,0.,0. end
    local reach=min(1.,(length-dead)/(.96-dead))
    return x/length*reach,y/length*reach,reach
end

local anyButton=MOUSEB_LEFT|MOUSEB_MIDDLE|MOUSEB_RIGHT
local trigger,wasFiring=.32,false
-- Full deflection turns 200 degrees a second at the hip and 115 while aiming.
-- Orbit scales both devices by the same degrees per count.
local turnRate,tiltRate=1490.,940.

--- Read every device once per frame. All consumers get the same button edges.
function M.read()
    local c=M.neutral()
    local pad=Keys.pad()
    local function held(id)
        return Keys.held(id) or pad and Keys.buttons[id] and pad:GetButtonDown(Keys.buttons[id]) or false
    end
    local function pressed(id)
        return Keys.pressed(id) or pad and Keys.buttons[id] and pad:GetButtonPress(Keys.buttons[id]) or false
    end
    local value=Settings.value
    c.x=(Keys.held "right" and 1 or 0)-(Keys.held "left" and 1 or 0)
    c.z=(Keys.held "forward" and 1 or 0)-(Keys.held "back" and 1 or 0)
    local delta=input.mouseMove
    c.dx=delta.x*value.look
    c.dy=delta.y*value.look*(value.invert and -1. or 1.)
    c.wheel=input.mouseMoveWheel
    if pressed "bow" then c.weapon=1
    elseif pressed "sword" then c.weapon=2
    elseif pressed "stow" then c.weapon=0 end
    c.crouch=pressed "crouch"
    c.walk=Keys.held "walk"
    c.boost,c.burst=held "boost",pressed "boost"
    c.jump,c.up=pressed "jump",held "jump"
    c.inspect,c.menu=pressed "inspect",pressed "menu"
    c.botany,c.scan=pressed "track",pressed "scan"
    c.use,c.free,c.reset=pressed "use",pressed "camera",pressed "recover"
    c.aim=input:GetMouseButtonDown(MOUSEB_RIGHT)
    c.fire=input:GetMouseButtonDown(MOUSEB_LEFT)
    c.press=input:GetMouseButtonPress(MOUSEB_LEFT)
    if input:GetMouseButtonDown(anyButton) or abs(delta.x)+abs(delta.y)>5 or input:GetKeyPress(KEY_ESCAPE)
        or c.x~=0 or c.z~=0 then Keys.use("keys") end
    if not pad then wasFiring=false return c end

    local x,y,reach=stick(pad,CONTROLLER_AXIS_LEFTX,CONTROLLER_AXIS_LEFTY,.22)
    local lookX,lookY,turn=stick(pad,CONTROLLER_AXIS_RIGHTX,CONTROLLER_AXIS_RIGHTY,.16)
    local firing=pad:GetAxisPosition(CONTROLLER_AXIS_TRIGGERRIGHT)>trigger
    local aiming=pad:GetAxisPosition(CONTROLLER_AXIS_TRIGGERLEFT)>trigger
    if reach>0. then
        c.x,c.z=x,-y
        c.walk=c.walk or reach<.58
    end
    if turn>0. then
        -- Fine near the centre, quick at the rim.
        local dt=time:GetTimeStep()*value.padLook*turn^.7
        c.dx=c.dx+lookX*turnRate*dt
        c.dy=c.dy+lookY*tiltRate*dt*(value.padInvert and -1. or 1.)
    end
    c.aim=c.aim or aiming
    c.fire=c.fire or firing
    c.press=c.press or firing and not wasFiring
    wasFiring=firing
    local touched=reach>0. or turn>0. or firing or aiming
    for _,button in pairs(Keys.buttons) do touched=touched or pad:GetButtonDown(button) end
    if touched then Keys.use("pad") end
    return c
end

-- One step of menu navigation. Held directions repeat after a short pause.
---@class MenuStep
---@field x integer
---@field y integer
---@field tab integer
---@field accept boolean
---@field back boolean
local heldFor,lastX,lastY=0.,0,0
---@return MenuStep
function M.menu(dt)
    local pad=Keys.pad()
    local x,y=0,0
    local function key(code) return input:GetKeyDown(code) end
    if key(KEY_UP) or Keys.held "forward" then y=-1 elseif key(KEY_DOWN) or Keys.held "back" then y=1 end
    if key(KEY_LEFT) or Keys.held "left" then x=-1 elseif key(KEY_RIGHT) or Keys.held "right" then x=1 end
    local step={x=0,y=0,tab=0,
        accept=input:GetKeyPress(KEY_RETURN) or input:GetKeyPress(KEY_SPACE),
        back=input:GetKeyPress(KEY_ESCAPE) or input:GetMouseButtonPress(MOUSEB_RIGHT)}
    if input:GetKeyPress(KEY_Q) then step.tab=-1 elseif input:GetKeyPress(KEY_E) then step.tab=1 end
    if x~=0 or y~=0 or step.accept or input:GetMouseButtonDown(anyButton) then Keys.use("keys") end
    if pad then
        local lx,ly=stick(pad,CONTROLLER_AXIS_LEFTX,CONTROLLER_AXIS_LEFTY,.5)
        local function down(button) return pad:GetButtonDown(button) end
        local px=(down(CONTROLLER_BUTTON_DPAD_RIGHT) or lx>.2) and 1 or (down(CONTROLLER_BUTTON_DPAD_LEFT) or lx< -.2) and -1 or 0
        local py=(down(CONTROLLER_BUTTON_DPAD_DOWN) or ly>.2) and 1 or (down(CONTROLLER_BUTTON_DPAD_UP) or ly< -.2) and -1 or 0
        local accept,back=pad:GetButtonPress(CONTROLLER_BUTTON_A),pad:GetButtonPress(CONTROLLER_BUTTON_B)
        if pad:GetButtonPress(CONTROLLER_BUTTON_LEFTSHOULDER) then step.tab=-1
        elseif pad:GetButtonPress(CONTROLLER_BUTTON_RIGHTSHOULDER) then step.tab=1 end
        if px~=0 or py~=0 or accept or back or step.tab~=0 and not input:GetKeyPress(KEY_Q) and not input:GetKeyPress(KEY_E) then
            Keys.use("pad")
        end
        if px~=0 then x=px end
        if py~=0 then y=py end
        step.accept,step.back=step.accept or accept,step.back or back
    end
    if x~=lastX or y~=lastY then
        heldFor,step.x,step.y=0.,x,y
    else
        heldFor=heldFor+dt
        if heldFor>.42 then
            heldFor=heldFor-.11
            step.x,step.y=x,y
        end
    end
    lastX,lastY=x,y
    return step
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
