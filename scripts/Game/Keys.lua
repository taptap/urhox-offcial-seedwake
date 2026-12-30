-- Actions, the keys bound to them and the names shown in prompts. Command.lua
-- reads actions. Prompts name whichever device was touched last.
local K={device="keys",revision=0,bound={}}

-- id, default key, pad button. The pad layout is fixed.
local actions={
    {"forward",KEY_W},{"back",KEY_S},{"left",KEY_A},{"right",KEY_D},{"walk",KEY_V},
    {"boost",KEY_LSHIFT,CONTROLLER_BUTTON_B},{"jump",KEY_SPACE,CONTROLLER_BUTTON_A},
    {"crouch",KEY_C,CONTROLLER_BUTTON_DPAD_DOWN},{"use",KEY_E,CONTROLLER_BUTTON_X},
    {"scan",KEY_F,CONTROLLER_BUTTON_LEFTSHOULDER},{"track",KEY_Q,CONTROLLER_BUTTON_RIGHTSHOULDER},
    {"recover",KEY_R,CONTROLLER_BUTTON_DPAD_UP},{"bow",KEY_1,CONTROLLER_BUTTON_DPAD_LEFT},
    {"sword",KEY_2,CONTROLLER_BUTTON_DPAD_RIGHT},{"stow",KEY_X,CONTROLLER_BUTTON_Y},
    {"inspect",KEY_TAB,CONTROLLER_BUTTON_BACK},{"camera",KEY_F9,CONTROLLER_BUTTON_RIGHTSTICK},
    {"menu",KEY_ESCAPE,CONTROLLER_BUTTON_START},
}
-- Escape always opens the menu, otherwise a bad binding could lock the player out of it.
K.order={}
local defaults,buttons={},{}
for _,row in ipairs(actions) do
    defaults[row[1]],buttons[row[1]]=row[2],row[3]
    if row[1]~="menu" then K.order[#K.order+1]=row[1] end
end

local padNames={
    forward="LS",back="LS",left="LS",right="LS",move="LS",walk="LS",look="RS",aim="LT",fire="RT",wheel="D-pad",
    boost="B",jump="A",crouch="D-pad ↓",use="X",scan="LB",track="RB",recover="D-pad ↑",bow="D-pad ←",sword="D-pad →",
    stow="Y",inspect="View",camera="R3",menu="Menu",slots="D-pad ← →",calls="LB / RB",
}
local keyNames={
    [KEY_LSHIFT]="Shift",[KEY_RSHIFT]="Shift",[KEY_LCTRL]="Ctrl",[KEY_RCTRL]="Ctrl",[KEY_LALT]="Alt",[KEY_RALT]="Alt",
    [KEY_ESCAPE]="Esc",[KEY_TAB]="Tab",[KEY_RETURN]="Enter",[KEY_BACKSPACE]="Back",[KEY_CAPSLOCK]="Caps",
    [KEY_UP]="↑",[KEY_DOWN]="↓",[KEY_LEFT]="←",[KEY_RIGHT]="→",
}

local labels={}
local function refresh()
    labels={}
    K.revision=K.revision+1
end
K.rename=refresh

---@param code integer|nil
function K.name(code)
    if not code then return require("Game.Text")("key.none") end
    if code==KEY_SPACE then return require("Game.Text")("key.space") end
    local name=keyNames[code] or input:GetKeyName(code)
    return name~="" and name or "#"..code
end

local function describe(action)
    if K.device=="pad" and padNames[action] then return padNames[action] end
    local b=K.bound
    if action=="move" then
        return K.name(b.forward).." "..K.name(b.left).." "..K.name(b.back).." "..K.name(b.right)
    elseif action=="slots" then return K.name(b.bow).." / "..K.name(b.sword)
    elseif action=="calls" then return K.name(b.scan).." / "..K.name(b.track)
    elseif defaults[action] then return K.name(b[action]) end
    return require("Game.Text")("key."..action)
end

-- Prompt text for an action, or for fire, aim, look, wheel, move, release.
function K.label(action)
    local label=labels[action]
    if not label then
        label=describe(action)
        labels[action]=label
    end
    return label
end

-- Overrides come from the settings file as {action=key code}.
function K.bind(overrides)
    for id,code in pairs(defaults) do
        local chosen=overrides and overrides[id]
        K.bound[id]=id~="menu" and math.type(chosen)=="integer" and chosen or code
    end
    refresh()
end

-- Give the key to this action. An action that already had it takes the old key.
---@return string|nil swapped
function K.assign(action,code)
    local swapped
    for id,current in pairs(K.bound) do
        if current==code and id~=action then swapped=id end
    end
    if swapped=="menu" or code==KEY_ESCAPE then return "menu" end
    if swapped then K.bound[swapped]=K.bound[action] end
    K.bound[action]=code
    refresh()
    return swapped
end

function K.changed()
    local out={}
    for id,code in pairs(K.bound) do if code~=defaults[id] then out[id]=code end end
    return out
end

function K.use(device)
    if device~=K.device then
        K.device=device
        refresh()
    end
end

local twins={[KEY_LSHIFT]=KEY_RSHIFT,[KEY_LCTRL]=KEY_RCTRL,[KEY_LALT]=KEY_RALT}
function K.held(action)
    local code=K.bound[action]
    return input:GetKeyDown(code) or twins[code]~=nil and input:GetKeyDown(twins[code])
end
function K.pressed(action)
    local code=K.bound[action]
    return input:GetKeyPress(code) or twins[code]~=nil and input:GetKeyPress(twins[code])
end

-- The first controller SDL has a layout for. Look again every frame, because it
-- can be plugged in or switched off during play.
---@return JoystickState|nil
function K.pad()
    for i=0,input.numJoysticks-1 do
        local stick=input:GetJoystickByIndex(i)
        if stick and stick:IsController() then return stick end
    end
end
K.buttons=buttons

K.bind()
return K
