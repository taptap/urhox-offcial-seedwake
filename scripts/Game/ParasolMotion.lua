-- Authored combat poses in actor space. Control points are the right grip,
-- the tip's bearing/elevation, body twist, knee bend and the canopy stroke.
local V,Q=Vector3,Quaternion
local solve=require("Game.Links").solve
local R=require "Game.ParasolRig"
local min,max,sin,pi=math.min,math.max,math.sin,math.pi
local function smooth(t)
    t=min(1.,max(0.,t))
    return t*t*(3.-2.*t)
end

local function pose(x,y,z,yaw,pitch,twist,load,open,two,roll,drive)
    return {hand=V(x,y,z),yaw=yaw,pitch=pitch,twist=twist,load=load,
        open=open or 0,two=two or 0,roll=roll or 0,drive=drive or 0}
end
local ready=pose(.352,.991,.136,114,27,16,.082)
local draw=pose(.365,1.047,.186,91,11,36,.36)
local across=pose(-.103,1.077,.365,-61,4,-28,.63)
local low=pose(-.107,.951,.289,-43,-15,-32,.78)
local high=pose(.301,1.238,.355,37,24,28,.23)
local coil=pose(.235,1.052,.164,21,8,33,.78,0,0,0,-.44)
local strike=pose(.143,1.103,.482,3,8,-20,.65,0,0,0,1)
local bloom=pose(.148,1.136,.449,3,8,-17,.62,1,0,14,1)
local brake=pose(.156,1.126,.329,6,14,-8,.67,.94,0,29,.63)
local catching=pose(.117,1.166,.293,15,16,9,.37,.4,.42,0,0)
local guard=pose(.036,1.118,.253,-2,6,12,.63,1,1,0,.12)
local recoil=pose(.025,1.073,.179,-3,9,19,.94,1,1,-8,-.51)
local ram=pose(.286,1.142,.429,-5,5,-4,.76,1,1,6,1)
local returnPose=pose(.341,1.139,.276,57,8,27,.43,.32,0,122,.32)
-- Positive pitch tips the blade skyward; negative pitch cleaves down to ground.
local plungeWind=pose(.20,1.30,.20,18,56,12,.28,0,1,0,-.1)
local plungePeak=pose(.09,1.48,.16,6,76,8,.14,0,1,0,-.18)
local plungeHit=pose(.05,.96,.48,2,-32,-6,.92,0,1,0,1.)
local plungeLow=pose(.04,.86,.54,0,-40,-4,1.,0,1,0,.72)
local function mix(a,b,t)
    t=smooth(t)
    local p={hand=a.hand:Lerp(b.hand,t)}
    for _,field in ipairs({"yaw","pitch","twist","load","open","two","roll","drive"}) do
        p[field]=a[field]+(b[field]-a[field])*t
    end
    return p
end
local clips={
    Ready={{0,ready}},
    Prime={{0,ready},{.135,draw}},
    Sweep={{0,draw},{.105,pose(.23,1.125,.419,24,3,-1,.43)},{.22,across},{.31,across},{.56,ready}},
    Lift={{0,across},{.105,low},{.245,high},{.32,high},{.54,ready}},
    Burst={{0,high},{.15,coil},{.28,strike},{.335,bloom},{.42,bloom},{.53,brake},{.78,ready}},
    Plunge={{0,plungeWind},{.10,plungePeak},{.19,plungeHit},{.28,plungeLow},{.56,ready}},
    Raise={{0,draw},{.095,catching},{.21,guard}},
    Guard={{0,guard}},
    Block={{0,guard},{.072,recoil},{.15,recoil},{.385,guard}},
    Rush={{0,guard},{.09,recoil},{.227,ram},{.297,ram},{.438,brake},{.62,returnPose},{.84,ready}}
}
local contacts={Burst=.305,Rush=.225,Plunge=.205}
-- The two hands meet just outside the tunic. Keep the tip pointing
-- left until the sword clears the runner, then separate in one low arc.
local sheathed=pose(.145,1.112,.328,-73,-12,-9,.32,0,1)
local catch=pose(.257,1.177,.294,-79,-2,2,.41,1,1)
local loaded=pose(.435,1.212,.192,-79,4,6,.44,1,1)
local swordReady=pose(.325,1.048,.21,74,37,9,.12,1.,1,0)
local function splitPose(p,name,u,age,exitPose)
    if u<.31 then return mix(sheathed,catch,u/.31),0.,0.,true end
    if u<.54 then
        local k=(u-.31)/.23
        return mix(catch,loaded,k),0.,R.withdraw*smooth(k),true
    end
    if u<1. then
        local k=(u-.54)/.46
        local out=mix(loaded,exitPose or swordReady,k)
        out.open,out.two=1.,1.
        local sweep=sin(pi*smooth(k))
        out.hand=out.hand+V(.063,-.053,.094)*sweep
        out.pitch=out.pitch-32.*sweep
        return out,smooth(k),R.withdraw,true
    end
    if name=="Prime" then p=mix(swordReady,draw,age/.135) end
    local lined=name=="Guard" or name=="Block" or name=="Rush" or name=="Raise"
    if name=="Ready" then return mix(swordReady,swordReady,0.),1.,R.withdraw,true end
    if lined then
        -- Guard tucks the sword outside the canopy. Once the recoil ends,
        -- lead with the point past the right rim instead of striking sideways.
        local hold=p.two
        if name=="Rush" then hold=hold*(1.-smooth((age-.08)/.136)) end
        p.hand=p.hand:Lerp(V(.337,1.068,.126),hold)
        p.yaw=p.yaw+(81-p.yaw)*hold
        p.pitch=p.pitch+(32-p.pitch)*hold
    else
        p.yaw=math.max(-16.,p.yaw)
    end
    if name=="Burst" or name=="Rush" or name=="Lift" or name=="Sweep" or name=="Plunge" then
        local endTime=clips[name][#clips[name]][1]
        p=mix(p,swordReady,(age-endTime+.18)/.18)
    end
    p.open,p.two=1.,1.
    return p,1.,R.withdraw,true
end

-- Match the exact first grip of the following action, including the
-- off-hand constraint that moves the sword out of the shield's path.
local drawExit={Sweep=draw,Guard=splitPose(mix(guard,guard,0.),"Guard",1.,0.)}

local function evaluate(name,t)
    local keys=clips[name]
    for i=2,#keys do
        local left,right=keys[i-1],keys[i]
        if t<=right[1] then return mix(left[2],right[2],(t-left[1])/(right[1]-left[1])) end
    end
    return mix(keys[#keys][2],keys[#keys][2],0.)
end

-- Button edges are buffered up to one combo link. Only the authored contact
-- frame can sever a line, regardless of the monitor refresh rate.
local Motion={}
Motion.__index=Motion
function Motion.new(hero,weapon)
    return setmetatable({hero=hero,weapon=weapon,field=true,name="Ready",age=0.,clock=0.,
        split=0.,queue=false,landed=false,onGround=true,suppressCut=false,plungeHold=0.},Motion)
end
function Motion:play(name,quick)
    self.name,self.age,self.queue,self.landed=name,0.,false,false
    self.drawInto=nil
    self.hitPause=0.
    self.quickBlock=name=="Block" and quick
    self.plungeHold=0.
    if name~="Sweep" and name~="Lift" then self.edge=nil end
end

-- Lower the live shield from its current pose, including a half-raised
-- guard. Gameplay stops blocking on the input edge, before the arm settles.
function Motion:lowerGuard()
    local pose=splitPose(evaluate(self.name,self.age),self.name,self.split,self.age)
    local held=self.name=="Raise" and smooth(self.age/.21) or 1.
    self:play("Ready")
    self.unbrace={pose=pose,held=held,progress=0.}
end

local impact={Sweep=.142,Lift=.17,Burst=.305,Rush=.225,Plunge=.205}
function Motion:tick(dt,guarding,press)
    local n=self.name
    -- Only a confirmed blade contact holds the wrist. Camera, dodge, guard
    -- input, projectiles and the enemy warning clock continue in real time.
    local held=min(dt,self.hitPause or 0.)
    self.hitPause=(self.hitPause or 0.)-held
    self.age,self.clock=self.age+(dt-held)*(self.quickBlock and 2 or 1),self.clock+dt
    -- One follow-up edge. The blade's contact pause cannot eat a buffered
    -- link. Quick Block still counts its actual elapsed time only once.
    if press then
        self.queue,self.queueTime=true,.15
    elseif self.queue then
        self.queueTime=(self.queueTime or 0.)-(dt-held)
        if self.queueTime< -1e-6 then self.queue=false end
    end
    -- An airborne cleave holds its overhead wind-up until boots touch ground.
    if n=="Plunge" and not self.onGround then
        self.plungeHold=(self.plungeHold or 0.)+dt
        if self.age>.095 and self.plungeHold<1.25 then self.age=.095 end
    end
    local t=self.age
    local finish=clips[n][#clips[n]][1]
    local cut=impact[n] and not self.landed and not self.suppressCut and t>=impact[n]
    if cut then
        -- A slow frame can cross contact and the combo boundary together.
        -- Keep this strike visible and let the contact query resolve it first.
        self.landed,self.lastStrike=true,n
        self.age=impact[n]
        return true
    end
    if n=="Ready" then
        if self.queue then
            self:play(self.drawInto=="Sweep" and "Sweep" or "Prime")
        elseif self.drawInto=="Guard" then
            self:play("Guard")
            if not guarding then self:lowerGuard() end
        elseif guarding then self:play("Raise")
        else self.drawInto=nil end
    elseif n=="Prime" then
        if t>=finish then self:play("Sweep") end
    elseif n=="Block" then
        -- A buffered click after a block (especially a parry) answers with Rush.
        if self.queue and t>=.12 then self:play("Rush")
        elseif t>=finish then self:play(guarding and "Guard" or "Ready") end
    elseif n=="Guard" or n=="Raise" then
        if n=="Guard" or t>=finish then
            if self.queue then self:play(guarding and "Rush" or "Prime")
            elseif not guarding then self:play("Ready")
            elseif n~="Guard" then self:play("Guard") end
        end
    elseif n=="Plunge" then
        if self.queue and self.landed and t>=impact.Plunge+.12 then self:play("Prime")
        elseif t>=finish or (guarding and self.landed and t>impact.Plunge+.12) then
            self:play(guarding and "Raise" or "Ready") end
    elseif guarding and self.landed and (n=="Sweep" or n=="Lift") and t>=impact[n]+.045 then
        -- Catch the returning blade at its actual pose before raising the canopy.
        local outgoing=splitPose(evaluate(n,t),n,self.split,t)
        self:play("Raise")
        self.unbrace={pose=outgoing,held=0.,progress=0.}
    elseif self.queue and ((n=="Sweep" and t>=.22) or (n=="Lift" and t>=.25)) then
        self:play(n=="Sweep" and "Lift" or "Burst")
    elseif n=="Burst" and self.queue and self.landed and t>=impact.Burst+.14 then
        self:play("Prime")
    elseif t>=finish or (guarding and self.landed and t>impact[n]+.12) then
        self:play(guarding and "Raise" or "Ready")
    end
    return false
end

local function basis(fwd,up)
    local f=fwd:Normalized()
    local x=up:CrossProduct(f):Normalized()
    return Q(x,f:CrossProduct(x),f)
end
local handRest={}
for _,s in ipairs({-1,1}) do
    handRest[s]=basis(V(.60*s,-.798,.058),V(0,.106,.993)):Inverse()
end
local function place(upper,fore,endJoint,target,pole,orientation,frame)
    local inv=frame:Inverse()
    local a,b=solve(fore.position,endJoint.position,inv*(target-upper.worldPosition),pole)
    upper.worldRotation=frame*a
    fore.rotation=b
    endJoint.worldRotation=orientation
end

-- Sample the solved blade, including locomotion and wrist corrections.
-- Using world space keeps an old brush mark in place as the player turns.
local function edgeStroke(self,strip,point,root,rot,fade)
    local now=self.clock
    local samples=self.edge or {}
    local last=samples[#samples]
    if last and (now-last.time>.12 or (point-last.at).length>2.1) then
        samples={}
    elseif last and now==last.time then
        samples[#samples]=nil
    end
    samples[#samples+1]={time=now,at=point}
    while #samples>2 and samples[2].time<now-.16 do table.remove(samples,1) end
    self.edge=samples
    strip.node.enabled=fade>.001 and #samples>1
    if not strip.node.enabled then return end
    strip.node:SetWorldTransform(root,rot)
    strip:SetInstanceShaderParameter("pulse",Vector4(self.age,fade,2.,now))
    local inv,j=rot:Inverse(),#samples
    for i=0,4 do
        local when=now-.04*i
        while j>1 and samples[j-1].time>=when do j=j-1 end
        local tip=samples[j].at
        if j>1 then
            local a,b=samples[j-1],samples[j]
            tip=a.at:Lerp(b.at,(when-a.time)/(b.time-a.time))
        end
        tip=inv*(tip-root)
        strip:SetInstanceShaderParameter("path"..i,Vector4(tip.x,tip.y,tip.z,0.))
    end
end

-- An actual contact on GripR drives the weapon. The support hand blends on
-- and off the second wrap. Neither hand is parented to the opening ribs.
function Motion:apply()
    local h,w=self.hero,self.weapon
    local actor,b=h.actor,h.bones
    local rot,root=actor.worldRotation,actor.worldPosition
    local n,t,clock=self.name,self.age,self.clock
    local p,apart,withdraw,rail=splitPose(evaluate(n,t),n,self.split,t,drawExit[self.drawInto])
    if n=="Ready" and self.split==1. and (self.restTime or 0.)>0. then
        local relax=smooth((1.25-self.restTime)/.45)*smooth(self.restTime/.42)
        p.hand=p.hand+V(.034,-.088,-.02)*relax
        p.pitch=p.pitch-21.*relax
        p.yaw=p.yaw+10.*relax
    end
    local relax=self.unbrace
    if relax then p=mix(relax.pose,p,relax.progress) end
    local remaining=contacts[n] and t-contacts[n] or -1
    local firing=remaining>=0 and remaining<.47
    local raised=n=="Guard" or n=="Block" or n=="Raise" or (n=="Rush" and remaining<0)
    local power=raised and smooth((p.open-.64)/.36)*(.76+.19*sin(4.2*clock)) or 0.
    if n=="Block" then power=power+.88*(1.-smooth(t/.21)) end
    local phase=firing and remaining/.47 or 0.
    local flash=firing and (1.-smooth(phase)) or 0.
    local breath=.008*sin(clock*2.8)
    local advance=.118*p.drive+.045*p.load+.043*max(0.,p.drive)*p.two
    -- Petal drives the spine and feet. Keep both hands on the physical sockets.
    local delta=b.Pelvis.position-V(0.,.868,.032)
    local axis=Q(-p.pitch,p.yaw,0)*V.FORWARD
    local grip=p.hand+V(0,breath-.055*p.load,advance)+delta
    if p.two>0 and not rail then
        local sternum=rot:Inverse()*(b.Ribs.worldPosition-root)
        local gap=max(0.,sternum.z+.279-grip.z)
        grip=grip+V(.039,0.,gap)*p.two
    end
    local function arm(s,desired,weight,shaft)
        local side=s<0 and "L" or "R"
        local shoulder,fore,hand=b["Arm"..side],b["Fore"..side],b["Hand"..side]
        local anchor=b["Grip"..side]
        local pole=V(s*.83,-.88,-.48)
        if self.field and h.layered then
            -- Preserve the sampled elbow plane. The free hand has no
            -- socket to solve until the mechanism calls for support.
            if s<0 and weight<=.001 then return anchor.worldPosition end
            local bend=rot:Inverse()*(fore.worldPosition-shoulder.worldPosition)
            pole=V(.82*s,-.66,-.96):Lerp(bend:Normalized(),.19)
        end
        local d=desired-rot:Inverse()*(shoulder.worldPosition-root)
        local out=d-pole*.28
        local line=out-shaft*out:DotProduct(shaft)
        if line.lengthSquared<.0001 then line=V(-s,.2,0) end
        local wrist=basis(line,shaft)*handRest[s]
        local wp=desired-wrist*anchor.position
        if s<0 then
            local loose=V(-.291-.11*math.abs(p.twist)/35,.976-.073*p.load,.218-.004*p.twist-.372*max(0.,p.drive))
            local sweep=sin(pi*weight)
            wp=(loose+delta):Lerp(wp,weight)+V(-.028,.155,.096)*sweep
            if self.field and h.layered then
                wp=(rot:Inverse()*(hand.worldPosition-root)):Lerp(wp,weight)
                wrist=(rot:Inverse()*hand.worldRotation):Slerp(wrist,weight)
            else
                wrist=Q(-26,-16,-16):Slerp(wrist,weight)
            end
        end
        place(shoulder,fore,hand,root+rot*wp,pole,rot*wrist,rot)
        h:grip(side,(s<0 and rail) and .29*weight or weight)
        return anchor.worldPosition
    end
    local right=arm(1,grip,1.,axis)
    local braced=(raised or self.drawInto=="Guard") and 1. or (n=="Rush" and 1.-smooth((t-.24)/.34) or 0.)
    if n=="Raise" then braced=smooth(t/.21) end
    if relax then braced=braced+(relax.held-braced)*(1.-smooth(relax.progress)) end
    local lunge=n=="Rush" and p.drive or 0.
    if n=="Rush" then braced=braced*(1.-.76*smooth((t-.07)/.12)) end
    local direction=rot*Q(-p.pitch,p.yaw,0)*Q(p.roll+apart*58,V.FORWARD)
    local socket=rail and R.shieldGrip(p.open) or R.support
    local plate=direction
    local displacement=socket-R.handle+V(0,0,withdraw)
    local second=right+direction*displacement
    if apart>0. then
        -- The shield wrist stays in the saddle while the sword arcs
        -- outside the front plane. Both objects keep their original spans.
        local initial=Q(-loaded.pitch,loaded.yaw,0)
        local set=V(-.363+.192*braced,1.027+.104*braced+breath,.308+.076*braced+.062*lunge)+delta
        local detached=loaded.hand+V(0,breath-.055*loaded.load,.045*loaded.load)+initial*displacement
        second=root+rot*detached:Lerp(set,apart)
        plate=rot*initial:Slerp(Q(-6+braced*5,-33+braced*22,-13+braced*14),apart)
    end
    local left=arm(-1,rot:Inverse()*(second-root),p.two,rot:Inverse()*(plate*V.FORWARD))
    if apart==0. and p.two>.999 and (left-second).length>.0005 then
        right=arm(1,grip+rot:Inverse()*(left-second)*1.12,1.,axis)
        second=right+direction*displacement
        left=arm(-1,rot:Inverse()*(second-root),p.two,axis)
    end
    self.supporting=p.two>.999
    w:draw(right,direction,left,plate,withdraw,apart>0.,socket)
    -- Remember how the tools sit relative to each hand for roll/collapse holds.
    local plateQ=apart>0. and plate or rot
    self.gripRel={swordInHand=b.HandR.worldRotation:Inverse()*direction,
        plateInHand=b.HandL.worldRotation:Inverse()*plateQ,open=p.open,withdraw=withdraw,socket=socket}
    self.supportError=self.supporting and (left-w.node:LocalToWorld(socket)).length or 0.
    w:fold(p.open,power,flash,clock)
    if n=="Sweep" or n=="Lift" then
        local fade=(1.-smooth((t-.223)/.16))*smooth(t/.069)
        local tip=w.handle:LocalToWorld(V(0,0,apart>0 and R.tip or R.point))
        edgeStroke(self,w.spray,tip,root,rot,fade)
    else
        w:wake(phase,raised and .89*power or flash,raised,clock,n=="Rush" and firing)
    end
end
-- Reach from the belt, clear the left shoulder and pass the tang to
-- the right hand. The same path also works for a mid-draw reversal.
function Motion:transfer(u,home,stored)
    local h,w=self.hero,self.weapon
    local b,actor=h.bones,h.actor
    local root,rot=actor.worldPosition,actor.worldRotation
    local inv=rot:Inverse()
    local delta=b.Pelvis.position-V(0.,.868,.032)
    local seat=inv*(home+stored*R.support-root)
    local left=smooth(u/.32)
    local right=smooth((u-.27)/.70)
    local k=smooth((u-.32)/.68)
    local shaftEnd=Q(-sheathed.pitch,sheathed.yaw,0.)
    local grip=sheathed.hand+V(0,.008*sin(self.clock*2.8)-.055*sheathed.load,.045*sheathed.load)+delta
    local socket=R.support:Lerp(R.shieldGrip(0.),smooth((u-.52)/.45))
    local turn=inv*stored
    local low=Q(V.FORWARD,V(-.73,-.664,.105):Normalized())
    local orientation=turn:Slerp(low,k):Slerp(low:Slerp(shaftEnd,k),k)
    local endPos=grip+shaftEnd*(R.shieldGrip(0.)-R.handle)
    local arc=V(-.855,1.185,.01)+delta
    local point=seat:Lerp(arc,k):Lerp(arc:Lerp(endPos,k),k)
    -- Clear the quiver and belt before letting the shaft fall alongside the thigh.
    point=point+V(-.072,0.,-.036)*sin(2.*pi*k)
    local origin=point-orientation*socket
    local function take(s,anchor,amount)
        if amount<=0 then return end
        local side=s<0 and "L" or "R"
        local shoulder,fore,hand=b["Arm"..side],b["Fore"..side],b["Hand"..side]
        local joint=b["Grip"..side]
        local palm=origin+orientation*anchor
        -- Intercept the hilt at the meeting point. Chasing the tang around
        -- the back of the body used to drag the right elbow across the coat.
        local shaft=orientation*V.FORWARD
        if s>0 then
            local meet=smooth((u-.83)/.17)
            palm=grip:Lerp(palm,meet)
            shaft=shaftEnd:Slerp(orientation,meet)*V.FORWARD
        end
        local pole=V(s*.83,-.88,-.48)
        if s<0 then
            pole=V(-.87,-.55,-.7):Lerp(V(-1.,.32,-.59),left):Lerp(pole,smooth((u-.33)/.48))
        end
        local out=palm-inv*(shoulder.worldPosition-root)-pole*.28
        local line=out-shaft*out:DotProduct(shaft)
        if line.lengthSquared<.0001 then line=V(-s,.25,0.) end
        local goal=basis(line,shaft)*handRest[s]
        local wp=rot*(palm-goal*joint.position)+root
        local via=s<0 and V(-.122,.015,-.038) or V(.113,.012,.062)
        wp=hand.worldPosition:Lerp(wp,amount)+rot*via*sin(pi*amount)
        place(shoulder,fore,hand,wp,pole,hand.worldRotation:Slerp(rot*goal,amount),rot)
        h:grip(side,s<0 and amount*(1.-.71*k) or smooth((u-.79)/.18))
        if amount>=1. and u>.32 then origin=inv*(joint.worldPosition-root)-orientation*anchor end
    end
    take(-1,socket,left)
    take(1,R.handle,right)
    w.socket=socket
    w.node:SetWorldTransform(root+rot*origin,rot*orientation)
    w:fold(0,0,0,self.clock)
    w:wake(0,0,false,self.clock)
    self.supporting=left>=1.
end
return Motion
