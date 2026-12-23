-- Both strokes follow the same solved string endpoints as the bow.
-- The nocked point is also the authoritative launch socket for Signals.
local V,Q=Vector3,Quaternion
local sin,max,min=math.sin,math.max,math.min
local Ink=require "Game.InkStroke"
local M={}
M.__index=M

function M.new(g,works)
    local self=setmetatable({view=g.orbit.camera.node,player=g.player,threads={},fx=g.fx},M)
    self.point=g.hero.actor:CreateChild("NockedArrow",LOCAL)
    self.core=works:flare("SignalPoint",1)
    self.bead=works:bead("Nock","Gold")
    self.lamp=self.point:CreateComponent("Light",LOCAL)
    self.lamp.color=Color(1.,.66,.29)
    self.lamp.range=1.32
    self.lamp.castShadows=false
    self.lamp.volumetricFogIntensity=.04
    for _,node in ipairs({self.core,self.bead}) do g.hero.actor:AddChild(node) end
    self.seal=Ink.new(g.scene,g.fx.plane,"FeatherSeal")
    for i=1,2 do self.threads[i]=Ink.new(g.scene,g.fx.plane,"FeatherStroke") end
    self:stow()
    return self
end

function M:stow()
    self.point.enabled,self.bead.enabled,self.core.enabled=false,false,false
    self.seal.enabled=false
    for _,n in ipairs(self.threads) do n.enabled=false end
end
function M:clear()
    self.fx:endShot()
    self:stow()
end

function M:hold(h,frame,line,loaded,charge,reload)
    if not loaded then self:stow() return end
    local s=h.archery
    local eye,t=self.view.worldPosition,s.clock
    local origin=h.lens:LocalToWorld(line)
    local tip=h.ink.arrow:LocalToWorld(V.FORWARD*h.ink.length)
    local w=h.draw*reload
    local tick=max(0.,1.-(s.fullAge or 1.)/.22)
    local pulse=.92+.08*sin(t*12.)
    self.point.enabled,self.bead.enabled=true,true
    self.point:SetWorldTransform(tip,frame)
    self.bead:SetWorldTransform(origin,frame,(.015+.011*charge)*w)
    self.lamp.brightness=(.08+charge*.67+tick*1.28)*w
    local normal=(eye-tip):Normalized()
    -- The wider dive lens and underwater haze shrink the same world-space mark.
    local spread=self.player.submerged and 1.58 or 1.
    local size=(.046+(.078*charge+.062*tick)*pulse)*w*spread
    self.core.enabled=size>.004
    if self.core.enabled then self.core:SetWorldTransform(tip,Q(V.UP,normal),size) end
    local pressure=w*min(1.,charge*3.)
    for i,n in ipairs(self.threads) do
        local limb=h.lens:LocalToWorld(h.ink.limbs[i].tip)
        Ink.line(n,limb,origin,eye,(.011+.016*charge)*spread,Ink.string,t,pressure,charge)
    end
    -- One expanding impression at anchor, then a quiet, broken ink circle.
    Ink.circle(self.seal,tip,normal,(.033+.088*charge+.045*tick)*spread,Ink.draw,t,
        pressure*(.38+.55*charge),charge)
end

function M:impact(g,at,axis,power,lamp)
    local scale=min(16.,lamp and lamp.size or .52)
    local radius=scale*(.98+1.13*power)*(g.player.submerged and 1.19 or 1.)
    local p=at+axis*.068
    local fx=self.fx
    fx:imprint(p,axis,radius,.32+.13*power,lamp and Ink.lamp or Ink.chip,power)
    if lamp and power>.78 then fx:imprint(p,axis,radius*1.36,.55,Ink.echo,power) end
    fx:burst("InkSpatter",p,min(1.48,scale*(.78+.68*power)))
    if lamp then fx:flash(p,false,3.6,3.1,.27).color=Color(.44,.9,.73) end
end

function M:tick(g,dt)
    local fx=self.fx
    if not (g.signals.flight.pending and fx.tip.enabled) then
        fx.trail.enabled=false
        return
    end
    local power=g.signals.power
    local d=fx.destination-fx.send
    local distance=d.length*(fx.time/fx.duration)
    local axis=d:Normalized()
    local span=min(distance+.68,1.69+min(d.length,48.)*(.079+.094*power))
    local head=fx.tip.worldPosition
    -- Leave the arrowhead ahead of the nib, even on its first frame.
    local width=(.084+.109*power)*(.56+.44*min(1.,distance/4.))
    if g.player.submerged then width=width*1.49 end
    Ink.line(fx.trail,head-axis*span,head-axis*.064,self.view.worldPosition,width,
        Ink.flight,fx.time*5.,.98,power)
end
return M
