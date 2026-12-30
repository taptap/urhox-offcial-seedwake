-- The loading screen. First the shaders, with nothing but this screen on display.
-- Then a few views of the crossing, then the film of the hall. Only a
-- player-controlled session waits at the title.
local P=require "Game.Interface.Pen"
local T=require "Game.Text"
local Keys=require "Game.Keys"
local Book=require "Game.Journal"
local Settings=require "Game.Settings"
local min=math.min
local V=Vector3
local warm=18
---@class Arrival
---@field position Vector3
---@field rotation Quaternion
---@field count integer
---@field reveal number
---@field tick number
---@field spark Light|nil
---@field bridgeFov number|nil
---@field ready boolean
---@field menu boolean
---@field title table|nil
---@field shaders ShaderQueue|nil
---@field view Viewport|nil the scene, while it may not be drawn yet
---@field film SeedTransmission|nil
---@field shown number share of the loading bar
---@field vista Vista|nil draws every chapter once before play
local A={}
A.__index=A

---@param g ArkSession
---@param menu boolean stop at the title
---@param film SeedTransmission|nil to read in behind the loading screen
function A.new(g,menu,film)
    local camera=g.orbit.camera.node
    local self=setmetatable({film=film,position=camera.worldPosition,rotation=camera.worldRotation,fov=g.orbit.camera.fov,count=0,
        shown=0.,reveal=0.,tick=film and 1. or 0.,ready=false,menu=menu},A)
    if film then Settings.busy(true) end
    self.shaders=film and require("Game.Shaders").open()
    if self.shaders then
        -- One frame of the scene would compile half of them in one go.
        self.view=renderer:GetViewport(0)
        renderer:SetViewport(0,nil)
    end
    return self
end

-- Back to the title from a running voyage. The scene is warm already.
---@param g ArkSession
function A.back(g)
    local self=A.new(g,true)
    self.count,self.shown=warm,1.
    self.title=require("Game.Interface.Title").new(g)
    return self
end

---@param g ArkSession
function A:step(g,dt)
    self.tick=self.tick+min(.056,dt)
    if self.title then
        if g.sound then g.sound:update(min(.056,dt)) end
        if self.title:update(dt) then
            self.title=nil
            self.ready=true
            if g.sound then g.sound:emit("spring",nil,.29,1.) end
        end
        return
    end
    if self.shaders then
        self.painted=(self.painted or 0)+1
        -- The first frames only put this screen up.
        if self.painted>2 then self.shown=.5*self.shaders:step(30.) end
        if self.shown<.5 then return end
        renderer:SetViewport(0,self.view)
        self.shaders,self.view=nil,nil
    end
    self.count=self.count+1
    local i=self.count
    local w,c=g.weather,g.orbit.camera.node
    if i==2 then
        -- A short-lived local point covers the two cluster variants used by
        -- Focus and the flooded causeway before a spotlight is in view.
        self.spark=g.fx:flash(g.player:point()+V(0,2,1),false,6.2,2.1,.08)
    elseif i==3 and self.spark then
        self.spark.castShadows=true
    elseif i==4 then
        g.fx:lights(.12)
        self.spark=nil
        c.worldPosition=V(-26,14.3,-71.)
        c:LookAt(V(-26,16,1))
        w:ping(V(-26,12,-59))
        g.fx:weather(V(-26,12,-66),c,1.,false,false)
    elseif i==5 then
        -- The mounted approach temporarily loses the last local light. Warm
        -- that view behind the loading screen, without changing light flags.
        self.bridgeFov=g.orbit.camera.fov
        g.orbit.camera.fov=65
        c.worldPosition=V(-20.64,15.74,-171.5)
        c:LookAt(V(-23.92,13.96,-151.86))
    elseif i==6 then
        if self.bridgeFov then
            g.orbit.camera.fov=self.bridgeFov
            self.bridgeFov=nil
        end
        c.worldPosition=V(-31,2.14,1)
        c:LookAt(V(-14,2.3,37))
    elseif i==8 then
        c.worldPosition=V(-30,-7,23)
        c:LookAt(V(-23,-8,58))
        g.fx:weather(V(-30,-7,23),c,0.,false,true)
    elseif i==11 then
        c.worldPosition=V(-26,3.8,171.56)
        c:LookAt(V(-26,6,194))
    elseif i==14 then
        c:SetWorldTransform(self.position,self.rotation)
        w.pulseTime=99.
        g.fx:weather(g.player:point(),c,0.,false,false)
    end
    if i>=2 and i<14 then w.zone:SetGBufferPostProcessEnabled(w.wetId,w.rainFX) end
    if i<=warm then self.shown=.5+.08*i/warm end
    if i==warm then self.waited=self.tick end
    if i>=warm and self.film then
        local filmed=self.film:preload(dt)
        self.shown=.58+.32*filmed
        if filmed<1. and self.tick-self.waited<20. then return end
        self.film=nil
        self.vista=require("Game.Interface.Vista").new(g)
    end
    if self.vista then
        self.shown=min(.99,self.shown+.005)
        if not self.vista:rehearse() then return end
        self.vista,self.shown=nil,1.
        c:SetWorldTransform(self.position,self.rotation)
        g.orbit.camera.fov=self.fov
    end
    if i>=warm then
        Settings.busy(false)
        if self.menu then
            self.title=require("Game.Interface.Title").new(g)
        else self.ready=true end
        if g.sound then g.sound:emit("spring",nil,.245,.92) end
        g.report("VH/SUNRISE warmed="..i.." ready="..tostring(g.player.coast:IsCollisionReady(g.player:point())))
    end
end

function A:wordmark(v,x,y,size,k)
    P.rose(v,x,y-134,78)
    P.print(v,"WakeTitle.png",x-size*.5,y-size*.1125+10*(1-k),size,size*.225,.5+.5*k)
    P.title(v,x+4,y+108,Book.wordmark,23,P.sand,P.mid,8,255*k)
    for sign=-1,1,2 do
        P.fade(v,x+(sign<0 and -229 or 171),y+108,58,1,P.gold,sign<0 and 0 or 196,sign<0 and 196 or 0)
        P.kite(v,x+sign*168,y+108,5,2.3,P.amber)
    end
end

function A:draw(v,w,h)
    local t=self.tick
    local f=min(1.,self.reveal/.71)
    local a=1.-f*f*(3.-2.*f)
    if a<=0 then return end
    nvgSave(v)
    nvgGlobalAlpha(v,a)
    local k=P.ease(t*3.)
    local size=math.min(668,w*.49)
    if self.title then
        local title=self.title
        local x,y=w*.22,h*.5-174
        P.band(v,0,0,w,h,P.oil,255*title.vista.shade)
        if title.settings or title.page~="main" then nvgRestore(v) return end
        P.fade(v,0,0,w*.62,h,P.oil,214,0)
        P.fade(v,0,h-150,w,150,P.oil,0,150,true)
        P.motes(v,w,h,t)
        self:wordmark(v,x,y,size,1.)
        if title.saved then
            P.label(v,x,y+152,T("title.saved",T(require("Game.Save").place(title.saved))),16,P.gold,P.mid,235,.8)
        end
        P.label(v,x,h-44,T(Keys.device=="pad" and "title.pad_hint" or "title.hint"),16,P.sand,P.mid,203,1.2)
        nvgRestore(v)
        return
    end
    -- Nothing in the scene is ready to be seen while it warms up.
    P.band(v,0,0,w,h,P.oil)
    P.motes(v,w,h,t)
    local x,y=w*.5,h*.5-96
    self:wordmark(v,x,y,size,k)
    if self.shown<1. then
        local progress=self.shown
        P.label(v,x,h-128,T"title.loading",18,P.paper,P.mid,241,1.7,false,w-80)
        P.line(v,x-171,h-94,x+171,h-94,P.sand,84)
        local endX=x-171+342*progress
        P.line(v,x-171,h-94,endX,h-94,P.amber,245,1.4)
        P.kite(v,endX,h-94,7,3,P.sand)
        P.gleam(v,endX,h-94,2.43,P.amber,1.53)
        local note=T"title.first_run"
        if self.shaders then note=T("title.shaders",self.shaders.next-1,self.shaders.total).."    ·    "..note end
        P.label(v,x,h-58,note,15,P.mist,P.mid,220,.6,false,w-80)
    end
    nvgRestore(v)
end

return A
