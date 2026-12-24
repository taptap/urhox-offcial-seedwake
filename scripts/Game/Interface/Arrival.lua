-- Prewarm the crossing first. Only a player-controlled session waits at the title.
local P=require "Game.Interface.Pen"
local Book=require "Game.Journal"
local min=math.min
local V=Vector3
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
local A={}
A.__index=A

---@param g ArkSession
function A.new(g,menu)
    local camera=g.orbit.camera.node
    return setmetatable({position=camera.worldPosition,rotation=camera.worldRotation,count=0,
        reveal=0.,tick=0.,ready=false,menu=menu},A)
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
    if i>=18 then
        if self.menu then
            self.title=require("Game.Interface.Title").new(g)
        else self.ready=true end
        if g.sound then g.sound:emit("spring",nil,.245,.92) end
        g.report("VH/SUNRISE warmed="..i.." ready="..tostring(g.player.coast:IsCollisionReady(g.player:point())))
    end
end

function A:draw(v,w,h)
    local t=self.tick
    local x,y=w*.22,h*.5-174
    local f=min(1.,self.reveal/.71)
    local a=1.-f*f*(3.-2.*f)
    if a<=0 then return end
    nvgSave(v)
    nvgGlobalAlpha(v,a)
    -- Keep the fingertip and lantern together as the aspect ratio changes.
    local span=math.max(w,min(h*16/9,w*1.29))*(1+.019*P.ease(t*.69)+.005*math.sin(t*.23))
    local height=span*9/16
    local left,top=(w-span)*.91,(h-height)*.34
    P.band(v,0,0,w,h,P.oil)
    P.painting(v,"Lamplight.jpg",left,top,span)
    if top>0 then
        P.fade(v,0,top,w,64,P.oil,255,0,true)
        P.fade(v,0,top+height-84,w,84,P.oil,0,255,true)
    end
    P.fade(v,0,0,w*.53,h,P.oil,147,0)
    P.fade(v,0,h-163,w,163,P.oil,0,165,true)
    local light=.5+.5*math.sin(t*1.83)
    local lx,ly=left+.876*span,top+.293*height
    local r=height*.19
    nvgBeginPath(v)
    nvgCircle(v,lx,ly,r)
    nvgFillPaint(v,nvgRadialGradient(v,lx,ly,r*.16,r,nvgRGBA(255,211,118,22+40*light),nvgRGBA(255,165,48,0)))
    nvgFill(v)
    P.motes(v,w,h,t)
    if self.title and self.title.page~="main" then nvgRestore(v) return end
    local k=P.ease(t*3.)
    local size=math.min(668,w*.49)
    P.rose(v,x,y-134,78)
    P.print(v,"WakeTitle.png",x-size*.5,y-size*.1125+10*(1-k),size,size*.225,.5+.5*k)
    P.title(v,x+4,y+108,Book.wordmark,23,P.sand,P.mid,8,255*k)
    for sign=-1,1,2 do
        P.fade(v,x+(sign<0 and -229 or 171),y+108,58,1,P.gold,sign<0 and 0 or 196,sign<0 and 196 or 0)
        P.kite(v,x+sign*168,y+108,5,2.3,P.amber)
    end
    if self.count<18 then
        local progress=self.count/18
        P.label(v,x,h-106,"春汛之夜，海峡最后一盏灯熄灭了。",18,P.paper,P.mid,241,1.7)
        P.line(v,x-171,h-74,x+171,h-74,P.sand,84)
        local endX=x-171+342*progress
        P.line(v,x-171,h-74,endX,h-74,P.amber,245,1.4)
        P.kite(v,endX,h-74,7,3,P.sand)
        P.gleam(v,endX,h-74,2.43,P.amber,1.53)
    elseif self.title then
        P.label(v,x,h-50,"↑ ↓  选择      Enter  确认",16,P.sand,P.mid,203,1.2)
    end
    nvgRestore(v)
end

return A
