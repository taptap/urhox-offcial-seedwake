-- Signal arrows only address a visible receiver. They share the bow flight,
-- beam and audio with the ink bow, never the wildlife damage resolver.
local Relay=require "Game.Relay"
local KeeperBody=require "Game.KeeperBody"
local ReedWinch=require "Game.ReedWinch"
local L=require "Game.Lampworks"
local V,Q=Vector3,Quaternion
local min,max,sin,cos,abs=math.min,math.max,math.sin,math.cos,math.abs
local mask=CollisionLayerStatic|CollisionLayerPlatform
local S={}
S.__index=S

local function above(g,x,z,height)
    local y=g.player.coast:GetHeight(V(x,0,z))
    if not y or y<8 or y>64 then y=height end
    return V(x,y,z)
end

function S.new(g,works)
    local self=setmetatable({works=works,lamps={},byId={},clock=0.},S)
    self.light=require("Game.BowLight").new(g,works)
    self.duration=.43
    self.flight=Relay.new(g.scene,g.herd,g.sentries,g.damage,g.report,
        function(k,p,d,v)
            if k=="release" then
                g.fx.power=self.power
                g.fx:play(k,p,d,v)
                g.sound:bow("loose",self.power)
            else g:effect(k,p,d,v) end
        end)
    -- The title is a text id, see Text.say.
    local function add(id,title,at,scale,first,last,side)
        local a=works:lamp(id,at,scale)
        a.title,a.first,a.last,a.side=title or "lamp."..id,first,last,side
        self.lamps[#self.lamps+1]=a
        self.byId[id]=a
    end
    local rack=V(-31.35,22.6,-239.8)
    self.rack=rack
    self.stand=works:stand("PilotBowRest",rack)
    self.kit=g.hero.ink
    self.bow=self.kit.bow
    self.winch=ReedWinch.new(g.scene)
    self.leash=works:line("ReleaseLine","Amber")
    self.paths=require("Game.Wakes").new(g,works)
    -- The duty rack stands on the floor of the lamp room, 3.63 m below the kit.
    self.casing=works:stand("KeeperLocker",g.journey.seed.worldPosition+require("Game.ParasolCarry").berth+V(0,-.31,.14),
        Q.IDENTITY,3.63)
    self.casing.enabled=false
    self.clasps={works:line("BrassDoor","Amber"),works:line("BrassDoor","Amber")}
    self.pennant=works:line("RedSailKnot","Zest")
    self.base=V(-30.7,20.,-226.7)
    add("wind",nil,self.base+V.UP*ReedWinch.height,1.04,2,3)
    for i,side in ipairs({-1,1}) do
        add("gate"..i,nil,
            g.damage.lock:LocalToWorld(V(side*2.52,4.12,-2.03)),1.12,5,5)
        add("lens"..i,nil,V(-26+side*4.78,-7.71,55.8),.92,8,9)
        add("valve"..i,nil,V(-26+side*3.66,5.31,189.2),.84,12,12)
        add("bell"..i,"lantern."..(i+1),g.homeward.markers[i].worldPosition+V(side*3.78,3.54,-.49),.86,4,5,true)
        add("memory"..i,nil,
            i==1 and V(-43.4,-6.28,12.6) or V(-10,-4.1,31.2),.65,7,9,true)
    end
    -- This actual buoy is on the curve the homeward sail takes.
    self.beacon=82
    -- Project the remote lens into clear sky above its tower. A streamer
    -- connects it to the actual channel marker behind the ruined dome.
    self.origin=g.network.light[self.beacon].worldPosition
    self.column=works:line("SignalPlumb","Gold")
    self.column:GetComponent("StaticModel").drawDistance=690
    self.signalTop=V(self.origin.x,g.journey.lift.y+143.,self.origin.z)
    add("home",nil,self.signalTop,18.,15,15)
    for i,pump in ipairs(g.network.impellers) do
        local id="pump"..i
        add(id,{"lamp.pump",i},pump.worldPosition,.57,i==1 and 10 or 11,11,true)
        self.byId[id].rotor=pump
    end
    for i,flower in ipairs(g.flowers.flower) do
        local first=i<=2 and 2 or i==3 and 7 or i==4 and 10 or 12
        local last=i<=2 and 4 or i==3 and 9 or i==4 and 10 or 14
        add("flower"..i,{"lamp.flower","flower."..i..".name"},
            flower.worldPosition+V(0,i==3 and 2.6 or 2.12,0),.54,first,last,true)
        self.byId["flower"..i].flower=i
    end
    assert(#self.lamps==20)
    self:reset()
    return self
end

-- A lamp that belongs to somebody else. Live tells when it can be seen, hit runs
-- when an arrow arrives. It never counts as one of the lamps of the voyage.
function S:add(a)
    self.lamps[#self.lamps+1]=a
    self.byId[a.id]=a
    L.show(a,false)
end

-- Opening a menu cancels a held string, never an arrow already in flight.
function S:lower()
    self.takeShot=false
    self.focus,self.aimPoint,self.fullAge,self.snap=nil,nil,nil,nil
    self.down,self.drawing,self.charge,self.loose=false,false,0.,0.
    self.sighted,self.ready,self.chargeTime=false,false,0.
    self.light:stow()
end

function S:cancel()
    self.waitUp=self.down or false
    self:lower()
    local hit=self.flight.pending
    if hit and hit.code=="keeper" then hit.done=true end
    self.flight:clear()
    self.light:clear()
    self.turbo,self.power,self.hitTime,self.hitPower=0.,0.,0.,0.
    self.confirmed=false
    self.stowed=true
end

function S:reset()
    self:cancel()
    self.lowCarry,self.holstered=false,true
    self.kit:rack(self.stand)
    self.lit,self.armed,self.required,self.optional={},false,0,0
    self.ignited,self.next,self.chartTime=nil,nil,nil
    self.paths:clear()
    self.flight.age=0.
    self.pennant.enabled=false
    for _,line in ipairs(self.clasps) do line.enabled=false end
    self.flight.shots,self.flight.hits=0,0
    for _,a in ipairs(self.lamps) do L.show(a,false) end
    self.winch:reset()
    self.leash.enabled,self.column.enabled=false,false
end

function S:save()
    local lit={}
    for id in pairs(self.lit) do lit[#lit+1]=id end
    return {lit=lit,armed=self.armed,slot=self.holstered and 0 or 1}
end
function S:load(g,data)
    self.armed=data.armed or false
    -- The kit carries the bow from its first update on. Take it off the rack.
    if self.armed then self.bow:SetDeepEnabled(false) end
    for _,id in ipairs(data.lit or {}) do
        local a=self.byId[id]
        if a and not self.lit[id] then
            self.lit[id]=true
            if a.side then self.optional=self.optional+1 else self.required=self.required+1 end
        end
    end
    if self:countPair("lens")==2 then self.chartTime=self.clock-1. end
end

function S:countPair(key)
    return (self.lit[key.."1"] and 1 or 0)+(self.lit[key.."2"] and 1 or 0)
end

-- The original bridge can be deliberately restored from the inspector.
function S:rearm()
    self:cancel()
    for i=1,2 do
        local k="gate"..i
        if self.lit[k] then self.lit[k]=nil self.required=self.required-1 end
    end
end

function S:target(g)
    local n=g.journey.step
    if n==2 and self.armed and not self.lit.wind then return self.byId.wind end
    if n==5 and g.player.riding and g.journey.gust<=0 then
        if not self.lit.gate1 then return self.byId.gate1 end
        if not self.lit.gate2 then return self.byId.gate2 end
    end
    if n==8 or n==9 then
        if not self.lit.lens1 then return self.byId.lens1 end
        if not self.lit.lens2 then return self.byId.lens2 end
    end
    if n==12 and g.pressure.count==0 then
        local first=g.pressure.lead-1
        if not self.lit["valve"..first] then return self.byId["valve"..first] end
        if not self.lit["valve"..(3-first)] then return self.byId["valve"..(3-first)] end
    end
    if n==15 and g.journey.timer>=11.6 and not self.ignited then return self.byId.home end
end

function S:show(g)
    local j,p=g.journey,g.player
    local n,q,t=j.step,p:point(),self.clock
    self.next=self:target(g)
    if not self.onLand and p.coast:IsCollisionReady(self.rack) and p.coast:IsCollisionReady(self.base) then
        self.rack=above(g,self.rack.x,self.rack.z,22.6)
        self.base=above(g,self.base.x,self.base.z,20.)
        self.stand.position=self.rack
        self.byId.wind.at=self.base+V.UP*ReedWinch.height
        self.onLand=true
    end
    local eye=g.orbit.camera.node.worldPosition
    local since=self.ignited and j.timer-self.ignited or 0
    L.span(self.column,n==15 and j.timer>=11.6 and since<1.64 and self.signalTop,
        self.signalTop:Lerp(self.origin,self.ignited and min(1.,.23+since*1.37) or .23),self.ignited and 1.12 or .38)
    self.stand.enabled=n<=4
    local tie=self.rack+V(.27,1.44,-.04)
    L.span(self.pennant,n<=3 and tie,tie+V(.61,.085*sin(t*4.),-.11),.041)
    self.casing.enabled=n>=8 and n<=10
    -- Both halves of the keeper's case unlatch in their actual world position.
    for i,bar in ipairs(self.clasps) do
        local x=i==1 and -1 or 1
        local at=self.casing.worldPosition+V(x*.41,.47,-.28)
        local u=self.chartTime and min(1.,(t-self.chartTime)/.77) or 0.
        L.span(bar,n==9 and at,at+V(x*(u-.43),.35+.055*i,-.25*u),.042)
    end
    if n==10 and j.timer<1.14 then
        local u=min(1.,j.timer/.94)
        local origin=j.seed.worldPosition
        local palm=g.hero.bones.HandR.worldPosition
        local dest=palm:Lerp(g.hero.bones.Chest.worldPosition,max(0.,(u-.64)/.36))
        local lift=origin:Lerp(dest,min(1.,u*1.58))+V.UP*(.35*sin(math.pi*u))
        j.lantern.enabled=u<1.
        j.lantern:SetWorldTransform(lift,Q(-85*u,175*u,0),.64-.53*u)
    end
    local active=n<=3
    local lamp=self.byId.wind.at
    self.winch:show(self.base,n,self.lit.wind,t)
    L.span(self.leash,active and not self.lit.wind and lamp,g.herd[1].bone.Saddle.worldPosition,.028)
    for _,a in ipairs(self.lamps) do
        local id=a.id
        local on=n>=a.first and n<=a.last and self.armed
        if on and (id=="lens1" or id=="lens2") then
            on=g.dial.received[1] and g.dial.received[2]
        elseif on and a.rotor then
            a.at=a.rotor:LocalToWorld(V(1.95,.32,-.88))
            on=q.z<a.at.z+8. and q.z>a.at.z-28
        elseif on and id:sub(1,6)=="memory" then
            local i=tonumber(id:sub(-1))
            on=g.dial.received[i]
            a.at=(i==1 and V(-43.4,-6.28,12.6) or V(-10,-4.1,31.2))+V.UP*(.26*sin(2.41*t))
        elseif id=="home" then on=on and j.timer>=11.6 and not self.ignited
        elseif id=="wind" then on=on and n==2
        elseif id=="bell1" or id=="bell2" then on=on and not self.lit[id]
        elseif id=="valve1" or id=="valve2" then on=on and g.pressure.count==0
        elseif id:sub(1,6)=="flower" then
            on=on and (n~=12 or g.pressure.count==3 and not g.duel.active)
        elseif a.live then on=on and a.live() end
        local range=id=="home" and 700 or a.side and 44 or 67
        on=on and (q-a.at).lengthSquared<range*range
        L.show(a,on,eye,t,self.lit[id] or false,a==self.focus)
    end
end

-- The camera and reticle use the very same centre ray. Aim forgiveness is
-- angular at a distance; a solid wall between archer and receiver still wins.
function S:pick(g)
    local view=g.orbit.camera.node
    local eye,forward=view.worldPosition,view.worldDirection
    local best,score=nil,math.huge
    for _,a in ipairs(self.lamps) do
        if a.visible and not self.lit[a.id] then
            local d=a.at-eye
            local along=d:DotProduct(forward)
            if along>.05 then
                local miss=(d-forward*along).length
                local radius=max(a.size*.83,along*(a.side and .022 or .032))*(1.+.24*self.charge)
                local weight=miss/radius+along*.00008
                if miss<radius and weight<score then
                    local wall=g.player.physics:RaycastSingle(Ray(eye,d:Normalized()),d.length,mask)
                    if not wall.body or wall.distance>=d.length-a.size*.68 then
                        best,score=a,weight
                    end
                end
            end
        end
    end
    return best
end

function S:mark(g,id)
    if self.lit[id] then return end
    local a=self.byId[id]
    self.lit[id]=true
    if a.side then self.optional=self.optional+1 else self.required=self.required+1 end
    g.report(("VH/LAMP %s required=%d optional=%d"):format(id,self.required,self.optional))
end

local function impact(self,g,point,axis,lamp)
    local power=self.flight.charge*2.-1.
    if axis.lengthSquared<.00001 then axis=-g.orbit.camera.node.worldDirection end
    self.light:impact(g,point,axis,power,lamp)
    self.hitTime,self.hitPower,self.confirmed=lamp and .29 or .18,power,lamp~=nil
    g.sound:bow(lamp and "chime" or "chip",power)
    if lamp then
        g.orbit.jiggle=max(g.orbit.jiggle,.41+.27*power)
    else
        g.orbit.jiggle=max(g.orbit.jiggle,.14+.18*power)
    end
    if g.driver then
        g.report(("VH/STRIKE t=%.4f target=%s power=%.3f"):format(g.age,lamp and lamp.id or "stone",power))
    end
end

function S:receive(g,a)
    local j,id=g.journey,a.id
    if self.lit[id] or not a.visible then return end
    if a.hit then
        self.flight.hits=self.flight.hits+1
        impact(self,g,a.at,(g.orbit.camera.node.worldPosition-a.at):Normalized(),a)
        a.hit()
        return
    end
    local kind,i=id:match("^(%a+)(%d)$")
    i=tonumber(i)
    local dest,anchor
    if kind=="valve" then
        if not j:within((g.player:point()-g.pressure.valves[1].center).length,4.25) then
            j:notify("toast.valve_range",2.4)
            return
        end
        if a~=self.next then
            j:notify("toast.valve_order",2.25)
            return
        end
        dest=g.pressure.valves[1].center+V.UP*1.18
    elseif kind=="gate" then
        if not g.player.riding then return end
        anchor=g.herd[1].bone[i==1 and "PinnaL" or "PinnaR"]
        dest=anchor.worldPosition
        if self:countPair("gate")==0 then j:notify(i==1 and "toast.sail_left" or "toast.sail_right",2.1) end
    elseif id=="wind" then
        anchor=g.herd[1].bone.Saddle
        dest=anchor.worldPosition
        j:notify("toast.freed",2.6)
    elseif kind=="lens" then
        dest=j.seed.worldPosition
        if self:countPair("lens")==1 then
            self.chartTime=self.clock
            j:notify("toast.chart",3.3)
            j.subtitle,j.line="line.chart",5.
        end
    elseif kind=="memory" then
        g.keeps:memory(g,i,a.at)
    elseif kind=="bell" then
        g.homeward:chime(g,i)
    elseif kind=="pump" then
        dest=a.rotor.worldPosition
        self.turbo=3.2
        j:notify("toast.pump",2.3)
    elseif kind=="flower" then
        local f=g.flowers
        dest=f.flower[i].worldPosition
        if f.saved[i] then
            j:notify("toast.guide_lit",2.1)
        else
            f.pollinated[i]=true
            j:notify({"toast.path","flower."..i..".name"},2.1)
        end
    elseif id=="home" then
        self.ignited=j.timer
        g.orbit.pitch=min(g.orbit.pitch,4.5)
        g.network:lead(self.beacon,self.paths.channel)
        g.report("VH/CHANNEL first="..g.network.firstLight.." markers="..#g.network.order)
        j.subtitle,j.line="line.first_beacon",5.2
    end
    if dest then self.paths:send(a,dest,self.clock,anchor) end
    self:mark(g,id)
    self.flight.hits=self.flight.hits+1
    g:feedback("resolve",a.at,nil,true,true)
    impact(self,g,a.at,(g.orbit.camera.node.worldPosition-a.at):Normalized(),a)
end

function S:update(g,c,dt)
    if g.suspended then return end
    local j,p,r=g.journey,g.player,self.flight
    self.clock=self.clock+dt
    self.loose=max(0.,self.loose-dt)
    self.hitTime=max(0.,self.hitTime-dt)
    self.turbo=max(0.,self.turbo-dt)
    if j.step==2 and not self.armed and (p:point()-self.rack).length<3.8 then
        self.armed=true
        g:feedback("resolve",self.rack+V.UP,"done.bow",true)
        g.gather:take(g,"gear",1,self.rack+V.UP*.84)
        j.subtitle,j.line="line.bow",4.2
    end
    for i=1,2 do if g.homeward.lit[i] then self:mark(g,"bell"..i) end end
    self:show(g)
    r.age=r.age+dt
    r.cooldown=max(0.,r.cooldown-dt)
    if r.pending then
        if r.pending.code=="keeper" and (c.reset or g.hp<=0) then r.pending.done=true end
        r.flight=r.flight-dt
        if r.flight<=0 then
            local hit=r.pending
            r.pending=nil
            if hit.lamp then self:receive(g,hit.lamp)
            elseif hit.code=="keeper" then KeeperBody.bowArrive(g,hit)
            elseif hit.code=="stone" then
                impact(self,g,hit.place,hit.normal)
            end
        end
    end
    self.next=self:target(g)
    -- A receiver selects what an arrow can activate. It never grants
    -- permission to draw. The passenger can aim as soon as she stands.
    local cut=g.homeward.filming or g.homeward.overChannel
    local busy=p.hold>0. or (p.locked and (not j.up or p.stance=="Splice"))
    local disabled=not self.armed or self.holstered or g.duel.slot~=1 or g.hp<=0 or g.duel.melee or c.reset or cut or busy
    self.stowed=disabled or g.hero.carry.lift>0. or (self.lowCarry and (g.hero.freeHand or 0.)>0.)
    if self.stowed then
        -- Keep the first tap while reaching for the bow, including after
        -- an automatic rest. Cancel, pause or another change discards it.
        local tap=not disabled and (self.takeShot or c.press)
        if not c.reset then self.waitUp=not tap and (c.fire or c.press) end
        self:lower()
        self.takeShot=tap
        self.paths:update(g,self)
        g.orbit.bowZoom,g.orbit.bowKick=0.,0.
        return
    end
    if self.takeShot then
        c.press,self.takeShot=true,false
    end
    if self.waitUp then
        self.waitUp=c.fire or c.press
    elseif not self.snap and (c.fire or c.press) then
        if not self.down and r.cooldown<=0 then
            self.down,self.chargeTime,self.fullAge=true,0.,nil
            g.sound:bow("draw",0.)
        end
        if self.down then self.chargeTime=min(.68,self.chargeTime+dt) end
    end
    self.charge=self.down and self.chargeTime/.68 or 0.
    if self.charge>=1. then
        if not self.fullAge then
            self.fullAge=0.
            g.sound:bow("anchor",1.)
        else self.fullAge=self.fullAge+dt end
    else self.fullAge=nil end
    self.focus=self:pick(g)
    self.paths:update(g,self)
    self.sighted=c.aim
    if not self.snap and self.loose<.22 then self.aimPoint=self.focus and self.focus.at or nil end
    if self.down and not c.fire and not self.snap then
        local cam=g.orbit.camera.node
        local a=self.focus
        local wall=p.physics:RaycastSingle(Ray(cam.worldPosition,cam.worldDirection),95.,mask)
        local kpt,knorm,kname
        if not a then
            kpt,knorm,kname=KeeperBody.aim(g,cam.worldPosition,cam.worldDirection,wall.body and wall.distance or 95.)
        end
        if kpt then
            self.snap={place=kpt,normal=knorm,code="keeper",bone=-1,name=kname or "Keeper",axis=cam.worldDirection}
        else
            self.snap={place=a and a.at or wall.body and wall.position or cam.worldPosition+cam.worldDirection*92.,
                normal=wall.body and wall.normal or -cam.worldDirection,code=a and "lamp" or wall.body and "stone" or "air",
                bone=-1,name=a and a.id or "none",lamp=a,axis=cam.worldDirection}
        end
        self.aimPoint=self.snap.place
    end
    -- A direct tap may begin and end in one input sample. Freeze its
    -- target and strength, then release from the first ready nock.
    if self.snap and g.hero.draw>.94 and self.light.point.enabled then
        local hit=self.snap
        self.down,self.snap,self.fullAge=false,nil,nil
        local origin=self.light.point.worldPosition
        if (hit.place-origin):DotProduct(hit.axis)<.035 then
            origin=hit.place-hit.axis*.035
        end
        hit.distance=(hit.place-origin).length
        self.power=self.charge
        if r:send(hit,origin,.5+.5*self.power) then
            if hit.code=="keeper" then KeeperBody.bowLaunch(g,hit,origin,self.power) end
            self.loose,self.aimPoint=self.duration,hit.place
            g.orbit.jiggle=max(g.orbit.jiggle,.185+.26*self.power)
            if sdk and sdk.VibrateShort then sdk:VibrateShort("light") end
        end
    end
    self.drawing=self.down or self.loose>0 or self.sighted
    local k=self.loose>0 and (self.duration-self.loose) or 1.
    local impulse=k<.213 and sin(k*math.pi/.213)*math.exp(-k*5.2) or 0.
    g.orbit.bowKick=(.52+1.56*self.power)*impulse
    local zoom=g.orbit.bowZoom or 0.
    local goal=self.down and self.charge or 0.
    g.orbit.bowZoom=zoom+(goal-zoom)*(1.-math.exp(-dt*(self.down and 12. or 19.)))
end
return S
