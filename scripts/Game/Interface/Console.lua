local UI=require "urhox-libs/UI"
local Command=require "Game.Command"
local Pane=require "Game.Interface.Visor"
local Desk=require "Game.Interface.Desk"
local Specimen=require "Game.Interface.Specimen"
local Options=require "Game.Interface.Options"
local Keys=require "Game.Keys"
local min,max=math.min,math.max
---@class ExpeditionConsole
---@field g ArkSession
---@field open boolean
---@field menu boolean
---@field perf boolean
---@field fps number
---@field clock number
---@field span number
---@field count integer
---@field flyTime number
---@field root Panel
---@field ui any
---@field survey any
---@field pause any
---@field journal any
---@field pageKey number
---@field book FieldDisplay|nil
---@field flags table<string,boolean>
---@field slider Slider
---@field note string|nil
---@field timeout number
---@field binding boolean
---@field zoomable boolean
---@field last boolean
---@field block number
---@field opt table<string,any>
local M={}
M.__index=M

---@param g ArkSession
function M.new(g,opt)
    local zone=g.weather.zone
    ---@type ExpeditionConsole
    local self=setmetatable({g=g,opt=opt,pageKey=0.,timeout=0.,binding=false,zoomable=false,
        flags={ssgi=zone.ssgiEnabled,ssr=zone.ssrEnabled,fog=zone.volumetricFogEnabled,
            iris=true,wet=true,lens=true,pulse=false,perf=false},open=false,menu=false,perf=false,fps=0.,clock=0.,span=0.,count=0,
        flyTime=0.,last=false,block=0.},M)
    UI.Init({theme="game-dark",fonts={{family="sans",weights={
        normal="Fonts/MiSans-Regular.ttf",bold="Fonts/MiSans-Bold.ttf"}},
        {family="caption",weights={normal="Fonts/CormorantGaramond-Italic.ttf"}},
        {family="folio",weights={normal="Fonts/SeedwakeSerif.ttf"}}},
        scale=function() return min(graphics.width/1312.,graphics.height/846.) end})
    local root=UI.Panel{width="100%",height="100%",pointerEvents="box-none"}
    self.root=root
    self.ui=Pane{owner=self,width="100%",height="100%",pointerEvents="none",position="absolute",top=0,left=0}
    root:AddChild(self.ui)
    UI.SetRoot(root)
    g.report(string.format("VH/VISOR %.0f x %.0f scale=%.3f",UI.GetWidth(),UI.GetHeight(),UI.GetScale()))
    return self
end
function M:hint(text)
    self.note,self.timeout=text,self.clock+3.5
end
function M:time(t)
    local w=self.g.weather
    w.targetHour,w.hour=t,t
    w.clockRate=0
end
function M:sync()
    self.binding=true
    self.slider:SetValue(self.g.weather.hour)
    self.binding=false
end
function M:weather(name)
    local w=self.g.weather
    w:choose(name,true)
    w.capture:RequestCapture()
    self:sync()
    self.g.report("VH/WEATHER "..w.mode.." t="..w.hour)
end
function M:toggle(k)
    local g=self.g
    local w=g.weather
    local z=w.zone
    local on=not self.flags[k]
    self.flags[k]=on
    if k=="ssgi" then z.ssgiEnabled=on
    elseif k=="ssr" then z.ssrEnabled=on
    elseif k=="fog" then z.volumetricFogEnabled=on
    elseif k=="iris" then
        -- The native light function explicitly accepts an empty resource.
        w.sun:SetLightFunctionMaterial(on and w.iris or nil)
    elseif k=="wet" then w.rainFX=on
    elseif k=="lens" then g.orbit.lens.enabled=on
    elseif k=="perf" then self.perf=on
    elseif k=="pulse" then
        w.scanFX=on
        if on then w:ping(g.player:point()+Vector3.UP) else g.focus:clear() end
    end
    g.report("VH/SWITCH "..k.."="..tostring(on))
end
function M:repair()
    local g=self.g
    local j=g.journey
    g.damage:restore(g.herd)
    g.fx:clear()
    g.focus:clear()
    for i,a in ipairs(g.watchers) do
        if not a.owned and not a.animal.rider then a:reset() end
    end
    j:restored(g)
    self.flags.pulse=false
    self:hint(require("Game.Text")"toast.repaired")
    g.report("VH/RESTORED gate="..tostring(g.damage.lock.enabled).." broken="..g.herd[3].damage)
end
function M:panels(open,menu)
    local g=self.g
    self:closeOptions()
    self.open,self.menu=open,menu
    g.suspended=open or menu
    if open then
        g.player.resonating=0.
        if self.book then self.book:indicators() else self.book=Specimen.new(g) end
        if not self.survey then self.survey=Desk.open(self) end
        self.flags.pulse=g.focus.pulse>.1
        self:sync()
        g.report("VH/INSPECT open")
    else
        if self.book then self.book.grab=false end
        self.zoomable=false
        g.weather.scanFX=true
    end
    if menu and not self.pause then self.pause=Desk.pause(self) end
    if menu then
        self.journal.enter()
        self.pageKey=0.
    end
    if self.pause then self.pause:SetVisible(menu) end
    if self.survey then self.survey:SetVisible(open) end
    -- F9 also hands control of the mouse away from the bow. Release
    -- over a menu or in free camera must not fire on returning.
    g.signals:lower()
    g.hero.carry.buffer,g.hero.carry.motion.queue=0.,false
    g.orbit.bowZoom,g.orbit.bowKick=0.,0.
    if open or menu then
        local layer=open and self.survey or self.pause
        layer:Animate({keyframes={[0]={opacity=0,translateY=13},[1]={opacity=1,translateY=0}},
            duration=.29,easing="easeOutCubic",fillMode="backwards"})
        if g.sound then g.sound:emit("ripple",nil,.143,1.24) end
    end
    if g.interactive then Command.cursor(g.suspended) end
    self.block=.119
    self.ignoreHeld=true
end
-- Settings open on top of the pause menu and return to it.
function M:options()
    local g=self.g
    if self.settings then return end
    self.settings=Options.new(g,{
        recover=function() self:panels(false,false) g.journey:recover(g) end,
        restart=function() self:panels(false,false) g.journey:again(g) end,
        to_title=function() self:panels(false,false) g:home() end,
        quit=function() g.exiting=true end,
    })
    self.pause:SetVisible(false)
    self.root:AddChild(self.settings.layer)
end
function M:closeOptions()
    if not self.settings then return end
    self.root:RemoveChild(self.settings.layer)
    self.settings=nil
    if self.pause then self.pause:SetVisible(self.menu) end
    self.block=.12
end
function M:flight()
    local orbit=self.g.orbit
    self:panels(false,false)
    orbit.free=not orbit.free
    if orbit.free then self.flyTime=5.53
    else
        orbit.yaw=self.g.player.yaw
        orbit.pitch=6.73
    end
end
---@param c ArkCommand
function M:update(dt,c)
    self.clock,self.span=self.clock+dt,self.span+dt
    self.count=self.count+1
    if self.span>.49 then
        self.fps=self.count/self.span
        self.span,self.count=0.,0
    end
    self.flyTime=max(0.,self.flyTime-dt)
    if self.settings then
        if self.settings:update(dt,Command.menu(dt)) then self:closeOptions() end
    elseif c.inspect then self:panels(not self.open,false)
    elseif c.menu then
        if self.open then self:panels(false,false)
        elseif self.g.orbit.free then self:flight()
        else self:panels(false,not self.menu) end
    elseif c.free then self:flight()
    elseif self.menu and self.block<=0 then
        if c.weapon==0 then self:options()
        elseif c.burst and Keys.device=="pad" then self:panels(false,false)
        elseif c.reset then
            self:panels(false,false)
            self.g.journey:recover(self.g)
        else self.journal.update(c) end
    end
    if self.clock>self.timeout then self.note=nil end
    if self.open and self.book then
        if self.zoomable then self.book.zoom=max(.57,min(1.45,self.book.zoom-.11*c.wheel)) end
        self.book:update(dt)
        if self.flags.pulse and self.g.weather.pulseTime>3.76 then self.g.weather:ping(self.g.player:point()+Vector3.UP) end
    end
    local stopped=self.g.suspended or self.g.orbit.free
    if stopped~=self.last then
        self.g.player.physics.updateEnabled=not stopped
        self.last=stopped
    end
    self.block=max(0.,self.block-dt)
    if self.g.suspended then return Command.neutral() end
    if self.ignoreHeld then
        if not c.fire and not c.press then self.ignoreHeld=false end
        c.fire,c.press=false,false
    end
    if self.block>0 then
        local neutral=Command.neutral()
        neutral.aim=self.g.duel.guard and c.aim or false
        return neutral
    end
    return c
end
function M:close()
    if self.book then self.book:close() end
    require("Game.Interface.Pen").close()
    UI.Shutdown()
end
return M
