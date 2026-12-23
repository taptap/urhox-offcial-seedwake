-- Check the live saddle, bow rig and two bridge receivers. The route starts
-- at the bridge checkpoint. After recovery it only supplies normal controls.
local V,Q=Vector3,Quaternion
local options=require "Game.Options"
local petalRig=require "Game.PetalRig"
local R={}
local min,max,abs=math.min,math.max,math.abs
local function aim(g,c,dt,yaw,pitch)
    local amount=min(1.,dt*11.4)
    local k=amount/(c.aim and .077 or .134)
    c.dx=((yaw-g.orbit.yaw+180)%360-180)*k
    c.dy=(pitch-g.orbit.pitch)*k
end

-- Optional profile for seeing contact and draw length. Restore the actual
-- play camera before the centre ray, steering and collision are evaluated.
local function profile(self,g)
    local cam=g.orbit.camera
    local n=cam.node
    local actor=g.hero.actor
    self.eye,self.q,self.fov=n.worldPosition,n.worldRotation,cam.fov
    local side=tonumber(options.profile) or 1.
    local at=actor:LocalToWorld(V(0,1.36,.23))
    local view=actor:LocalToWorld(V(1.87*side,2.78,.94))
    n.worldPosition=view
    n:LookAt(at)
    cam.fov=37.
end
local function log(self,g,age)
    local h,b=g.hero,g.signals
    local rig=h.mesh.skeleton
    local function joint(name) return rig:GetBone(petalRig.name(name)):GetFinalWorldTransform().translation end
    local left,right=joint("GripL"),joint("GripR")
    local localR=h.lens:WorldToLocal(right)
    local view=g.orbit.camera.node
    local line=h.lens:GetChild("Ray")
    local a=h.actor:WorldToLocal(joint("Head"))
    local elbow=h.actor:WorldToLocal(joint("ForeR"))
    local palm=(h.lens.worldPosition-left).length
    local anchor=(line.worldPosition-right).length
    if not h.showing then palm,anchor=0.,0. end
    local axis=view.worldDirection
    local facing=h.showing and h.lens.worldDirection:DotProduct(axis) or 0.
    local arrow=h.showing and line.worldDirection:DotProduct(axis) or 0.
    local stats=self.stats
    for _,s in ipairs({-1.,1.}) do
        local foot=h.actor:WorldToLocal(joint(s<0 and "AnkleL" or "AnkleR"))
        -- World-space contacts in the live Voyage/Neris_Saddle.ani.
        stats.feet=max(stats.feet or 0.,(foot-V(.535*s,.443,.132)).length)
    end
    local function gap(side,v)
        return (h.actor:WorldToLocal(joint("Grip"..side))-v).length
    end
    if self.beat=="rest" and age>.86 then
        stats.left=max(stats.left,gap("L",V(-.215,1.237,.592)))
        local other=gap("R",V(.215,1.237,.592))
        stats.gesture=max(stats.gesture,other)
        if h.adjust==0. then stats.right=max(stats.right,other) end
    end
    if h.showing and line.enabled and h.draw>.999 and b.loose==0. then
        local tip=b.light.point.worldPosition
        local shaft=line:LocalToWorld(V.FORWARD*h.ink.length)
        local dir=(shaft-right):Normalized()
        local projected=b.aimPoint and (b.aimPoint-right):Normalized() or axis
        local error=math.deg(math.acos(min(1.,max(-1.,dir:DotProduct(projected)))))
        local bowError=max(palm,anchor,(tip-shaft).length)
        for _,limb in ipairs(h.ink.limbs) do
            local endPoint=limb.string:LocalToWorld(-V.UP*.5)
            local tipPoint=limb.string:LocalToWorld(V.UP*.5)
            bowError=max(bowError,(endPoint-right).length,(tipPoint-h.lens:LocalToWorld(limb.tip)).length)
        end
        stats.contact=max(stats.contact,bowError)
        stats.count=stats.count+1
        if self.beat=="hold" then
            local delta=(left-right):DotProduct(h.lens.worldDirection)
            if b.charge==0 then stats.short=min(stats.short,delta) end
            if b.charge==1 then stats.long=max(stats.long,delta) end
            stats.line=max(stats.line,error)
        elseif self.beat=="stride" then stats.mobile=stats.mobile+1
        elseif b.focus and b.down then stats.centre=max(stats.centre,error) end
    end
    if options.sample then g.report(("VH/RIG %.4f k=%s speed=%.2f draw=%.3f charge=%.3f loose=%.3f shown=%s head=%.3f,%.3f,%.3f elbow=%.3f,%.3f,%.3f nock=%.4f,%.4f,%.4f gap=%.5f,%.5f axis=%.4f,%.4f"):format(
        age,self.beat,g.player.speed,h.draw,b.charge,b.loose,tostring(h.showing),
        a.x,a.y,a.z,elbow.x,elbow.y,elbow.z,localR.x,localR.y,localR.z,palm,anchor,facing,arrow)) end
end

-- Mid-draw ownership changes must never leave a primed shot. Retain
-- the button through the return, including reset, and release it once.
local function interrupt(self,g,c,t)
    local bow=g.signals
    local function at(x) return self:cross(self.mounted+x) end
    c.aim=true
    c.fire=t<1.73 or t>2. and t<3.57 or t>4. and t<5.53
    if at(.91) or at(1.36) then c.menu=true end
    if at(2.87) or at(3.24) then c.free=true end
    if at(4.87) then c.reset=true end
    if at(.84) or at(2.81) or at(4.8) then
        assert(bow.down and bow.charge>.85 and g.hero.showing)
    end
    if at(1.19) or at(3.09) then
        assert((g.suspended or g.orbit.free) and not bow.down and not bow.light.point.enabled)
    end
    assert(bow.flight.shots==0 and not bow.flight.pending)
    if t>=5.91 then
        assert(not g.suspended and not g.orbit.free and not bow.down and g.player.riding)
        self.report("VH/DISARM menu=true survey=true reset=true casts=0")
        g.exiting=true
    end
end

-- Hold still past the whole lookout gesture, then look back over each
-- side of the saddle. Verify the shoulder camera and both stirrups in motion.
local function swing(self,g,c,age,dt)
    local h,p,stats=g.hero,g.player,self.stats
    if age>1. and age<11.6 then
        local side=h.actor:WorldToLocal(h.bones.Head.worldPosition)
        stats.glance=max(stats.glance or 0.,abs(side.x))
        if self:cross(self.mounted+5.9) then self.archer:proof(1961) end
        if self:cross(self.mounted+9.14) then self.archer:proof(1962) end
    elseif age>=11.6 then
        self.beat="turn"
        local turn=age<15.
        c.aim=age<18.4
        aim(g,c,dt,turn and 142. or -94.,turn and -29. or 17.)
        c.fire=(age>=12.91 and age<14.27) or (age>=16.32 and age<17.68)
        c.press=c.fire and not g.signals.down
        for i,mark in ipairs({12.28,14.08,15.5,17.52,18.83}) do
            if self:cross(self.mounted+mark) then self.archer:proof(1962+i) end
        end
        if g.signals.charge==1. and g.signals.down then
            local shaft=h.lens:GetChild("Ray")
            local direction=g.orbit.camera.node.worldDirection
            local dot=shaft.worldDirection:DotProduct(direction)
            stats.forward=min(stats.forward or 1.,dot)
            assert(shaft.enabled and h.showing and dot>.994)
        end
        if age>19.3 then
            assert(g.signals.flight.shots==2 and p.riding and p.speed<.02 and not h.showing)
            self.report(("VH/PAN glance=%.4f left=%.4f right=%.4f feet=%.4f axis=%.5f"):format(
                stats.glance,stats.left,stats.right,stats.feet,stats.forward))
            assert(stats.feet<.001 and stats.left<.01 and stats.right<.01 and stats.gesture>.19)
            g.exiting=true
        end
    end
end

-- A complete press and release may arrive in a single game frame.
-- Open the book during a long flight to prove visual and gameplay pause together.
local function quick(self,g,c,t,dt)
    local b,fx=g.signals,g.fx
    local function at(x) return self:cross(self.mounted+x) end
    aim(g,c,dt,0.,-18.)
    c.press=at(.9) or at(2.55)
    if c.press then self.tap=t end
    if at(1.13) or at(1.87) then c.menu=true end
    if at(1.31) then
        assert(g.suspended and b.flight.pending and fx.tip.enabled)
        self.paused=fx.tip.worldPosition
    end
    if at(1.76) then
        assert(g.suspended and fx.tip.enabled and (fx.tip.worldPosition-self.paused).length<.001)
    end
    if b.flight.pending and fx.tip.enabled then
        local dir=(fx.destination-fx.send):Normalized()
        assert(fx.tip.worldDirection:DotProduct(dir)>.998)
        if not self.shot or self.shot~=b.flight.shots then
            self.shot=b.flight.shots
            local delay=t-self.tap
            self.report(("VH/TAP shot=%d delay=%.3f charge=%.3f"):format(self.shot,delay,b.power))
            assert(g.hero.showing and delay<.31 and b.power<.24)
        end
    end
    if at(2.91) then c.reset=true end
    if t>3.42 then
        assert(b.flight.shots==2 and not b.flight.pending and not b.down and not b.snap)
        assert(not fx.tip.enabled and not fx.tip:GetChild("Flight").enabled)
        assert(not fx.trail.enabled and not b.light.point.enabled)
        self.report("VH/TAP pause=true release=true reset=true")
        g.exiting=true
    end
end

local cuts={.95,1.29,2.2,3.24,4.16,4.91,5.31,5.6,5.97,6.22,6.38,6.49,6.65,7.,7.92,8.44,8.9,9.13,9.32}
function R.input(self,g,c,dt)
    local t,p,j,b=self.time,g.player,g.journey,g.signals
    if not self.mounted then
        g.watchers[1].owned=true
        b.armed=true
        b.bow:SetDeepEnabled(false)
        j:stage(g,4,true)
        p.checkpoint=V(-26.,12.24,-99.)
        c.reset=true
        self.mounted=t
        self.archer=require("_proc.JourneyTest").new("express",self.report,options.proof)
        if options.profile then self.frameProfile=profile end
        self.beat="rest"
        self.stats={left=0.,right=0.,gesture=0.,contact=0.,line=0.,centre=0.,count=0,mobile=0,short=1.,long=0.}
        return
    end
    if self.eye then
        local cam=g.orbit.camera
        cam.node:SetWorldTransform(self.eye,self.q)
        cam.fov=self.fov
        self.eye=nil
    end
    local age=t-self.mounted
    assert(age<39.,"Mounted archery timed out")
    if not p.riding then assert(age<.5) return end
    if options.disarm then return interrupt(self,g,c,age) end
    if options.tap then return quick(self,g,c,age,dt) end
    local cam=g.orbit.camera.node
    local shot=self.archer
    if age>.27 then
        if shot.reader then
            shot.clock=age
            shot:capture(self.beat)
        end
        log(self,g,age)
        if b.hitTime>0. then
            local n=b:countPair("gate")
            if b.hitTime<.254 then shot:proof(1930+n) end
            if b.hitTime<.18 then shot:proof(1940+n) end
        end
        if b.fullAge and b.fullAge>.19 then shot:proof(j.step==4 and 1950 or 1951) end
    end
    if options.swing then return swing(self,g,c,age,dt) end
    for i,mark in ipairs(cuts) do if self:cross(self.mounted+mark) then shot:proof(1900+i) end end
    if age<4.4 then return end
    if age<7.19 then
        self.beat="hold"
        c.aim=age<6.96
        aim(g,c,dt,0.,-6.)
        c.fire=age>=5.15 and age<6.29
    elseif age<9.51 then
        self.beat="stride"
        c.z=1.
        c.boost=age<8.36
        c.aim=age>8.36 and age<9.42
        aim(g,c,dt,0.,c.aim and 13.4 or 4.)
        c.fire=age>8.62 and age<9.02
    elseif j.step<5 or p:point().z< -49.7 then
        self.beat="ride"
        aim(g,c,dt,0.,3.)
        c.z=1.
        c.boost=j.step==4
    elseif j.step==5 and b.next then
        local n=b:countPair("gate")+1
        self.beat="gate"..n
        self.aimAt=self.aimAt or {}
        local a=b.next
        local d=a.at-cam.worldPosition
        c.aim=true
        aim(g,c,dt,math.deg(math.atan(d.x,d.z)),math.deg(math.asin(-d:Normalized().y)))
        if b.focus==a and not b.flight.pending and b.flight.cooldown<=0 then
            self.aimAt[n]=self.aimAt[n] or age
            if age-self.aimAt[n]>.32 then
                c.fire=not b.down or age-self.aimAt[n]<(n==1 and .425 or 1.4)
            end
        end
        if b.down and b.chargeTime>.04 then shot:proof(1920+n) end
        if b.down and b.chargeTime>.66 then shot:proof(1923) end
        if b.flight.pending then shot:proof(1924+n) end
    else
        self.beat="open"
        if j.step==6 and j.timer>1.23 then
            assert(b:countPair("gate")==2 and g.damage.opened and p.riding)
            local m=self.stats
            self.report(("VH/FIT reins=%.5f,%.5f gesture=%.4f contact=%.6f length=%.3f,%.3f angle=%.4f,%.4f samples=%d moving=%d feet=%.5f"):format(
                m.left,m.right,m.gesture,m.contact,m.short,m.long,m.line,m.centre,m.count,m.mobile,m.feet))
            assert(m.count>14 and m.mobile>0 and m.gesture>.19)
            assert(m.left<.01 and m.right<.01 and m.contact<.003 and m.feet<.001)
            assert(m.long-m.short>.29 and m.line<1. and m.centre<1.)
            assert(b.flight.shots==4 and b.flight.hits==2)
            self.report(("VH/RIDE complete shots=%d hits=%d"):format(b.flight.shots,b.flight.hits))
            shot:proof(1929)
            g.exiting=true
        end
    end
    c.press=c.fire and not b.down
    if b.lit.gate1 and not b.lit.gate2 then shot:proof(1927) end
    if b.lit.gate2 then shot:proof(1928) end
end
return R
