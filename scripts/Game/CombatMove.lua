-- Ground rolls, hit recovery and weapon intent timing. The kinematic character
-- controller remains the only body mover; Interlock keeps slot selection and
-- progression. No require of Interlock here.
local V,Q=Vector3,Quaternion
local min,max,abs,sin,pi=math.min,math.max,math.abs,math.sin,math.pi
local rad=math.rad

local ROLL_TIME=.60
local ROLL_DRIVE=.50
local IFRAME_FROM,IFRAME_TO=0.,.28
local ROLL_COOL=.98
local GETUP_TIME=.42
local TAP_TIME=.18
local BUFFER=.15

local function clamp(x,a,b) return max(a,min(b,x)) end
local function planar(v) return V(v.x,0.,v.z) end
local function delta(a,b) return (b-a+180)%360-180 end

-- Smooth burst out to about 3.5 m over 0.5 s, then a short foot-settle tail.
local function rollSpeed(age)
    if age>=ROLL_TIME then return 0. end
    if age<ROLL_DRIVE then
        local u=clamp(age/ROLL_DRIVE,0.,1.)
        return 10.5*(sin(pi*u)^.85)
    end
    return .38*max(0.,1.-(age-ROLL_DRIVE)/(ROLL_TIME-ROLL_DRIVE))
end

local function newState()
    return {
        ver=1,roll=nil,rollSword=false,shiftHold=nil,mouseGuard=false,pendingAttack=0.,
        wasKnock=false,getUp=0.,stopTime=0.,stopPower=0.,pivotTime=0.,pivotDir=1.,landPulse=0.,
        sinceLand=1.,prevInX=0.,prevInZ=1.,prevInMag=0.,prevSpeed=0.,cm=nil,
        p=nil,hero=nil,gear=nil,
    }
end

local M={}

---@param d table
function M.reset(d)
    if not d then return end
    local s=d.combatMove
    if s then
        if s.p then
            s.p.roll,s.p.dodge=nil,nil
            s.p.knockdown,s.p.stagger=0.,0.
        end
        if s.hero then s.hero.combatMove=nil end
        if s.gear then
            s.gear.cut,s.gear.buffer=false,0.
            if s.gear.motion then s.gear.motion.suppressCut=false end
        end
    end
    d.combatMove=newState()
    d.dodge,d.cool=0.,0.
    d.evading=false
    d.guard,d.guarding,d.guardLive=false,0.,false
end

local function stopRoll(d,s,p)
    s.roll=nil
    d.dodge,d.evading=0.,false
    if p then p.roll,p.dodge=nil,nil end
    if s.gear and s.gear.motion then s.gear.motion.suppressCut=false end
end

local function beginRoll(d,s,g,p,q,c,gear,b,rawFire)
    local dx,dz=c.x,c.z
    if dx==0 and dz==0 then dz=1. end
    local yaw=(g.orbit and g.orbit.yaw or 0.)+math.deg(math.atan(dx,dz))
    d.dodgeYaw=yaw
    -- Lock roll direction bearing and leading shoulder once at take-off.
    local startYaw=p.yaw or yaw
    local rel=delta(startYaw,yaw)
    local lead=-1
    if abs(rel)>22. then lead=sin(rad(rel))>=0 and 1 or -1 end
    local r={yaw=yaw,startYaw=startYaw,lead=lead,age=0.,duration=ROLL_TIME,speed=rollSpeed(0.)}
    s.roll=r
    s.rollSword=d.melee and true or false
    s.pendingAttack=0.
    s.shiftHold=nil
    d.dodge,d.cool=ROLL_TIME,ROLL_COOL
    d.evading=IFRAME_FROM<=0. and IFRAME_TO>0.
    p.roll,p.dodge=r,yaw
    p.crouched,p.slid=false,false
    p.slide,p.slideTap,p.stop=0.,0.,0.
    -- Drop a drawn string or queued bow tap without releasing an arrow, and
    -- keep a held mouse button from starting a fresh shot until released.
    s.mouseGuard=rawFire and true or false
    if b then
        if b.lower then b:lower() end
        b.takeShot=false
        b.snap=nil
    end
    gear.buffer,gear.cut,gear.blocking,gear.plungeQueued=0.,false,false,nil
    local m=gear.motion
    if m then
        m.suppressCut,m.queue=true,false
        if m.name~="Ready" then m:play("Ready") end
    end
    g:effect("slide",q,V.UP,1)
    if g.fx and g.fx.burst then g.fx:burst("Skid",q+V.UP*.08,.36) end
end

---@param d table
---@param g table
---@param c ArkCommand
---@param dt number
function M.step(d,g,c,dt)
    dt=max(0.,dt or 0.)
    local p,j,hero,gear,b=g.player,g.journey,g.hero,g.hero.carry,g.signals
    local s=d.combatMove
    if type(s)~="table" or s.ver~=1 then s=newState() d.combatMove=s end
    s.p,s.hero,s.gear=p,hero,gear
    local q=p:point()
    local river=d.river==true
    local onGround=(p.active and not p.submerged and p.walk~=nil and p.walk.onGround==true) and true or false
    local rawBurst=c.burst and true or false
    local rawBoost=c.boost and true or false
    local rawFire=c.fire and true or false
    local rawPress=c.press and true or false

    d.cool=max(0.,(d.cool or 0.)-dt)
    d.flash=max(0.,(d.flash or 0.)-dt)
    local hp=g.hp or 0.
    local homeward=g.homeward
    local disabled=(not p.active) or p.submerged or p.riding or p.locked or (p.hold or 0.)>0. or
        c.reset or hp<=0. or g.suspended or (g.orbit and g.orbit.free) or
        (homeward and (homeward.filming or homeward.overChannel))

    -- Stagger and knockdown clocks are owned here (Pilot no longer decays stagger).
    local incap=false
    if disabled then
        p.knockdown,p.stagger=0.,0.
        s.wasKnock,s.getUp=false,0.
        if s.roll then stopRoll(d,s,p) end
        if gear.motion and gear.motion.name=="Plunge" then gear.motion:play("Ready") end
    else
        local kd=p.knockdown or 0.
        if kd>0. then
            if not s.wasKnock and gear.motion and gear.motion.name~="Ready" then
                gear.motion:play("Ready")
            end
            kd=max(0.,kd-dt)
            p.knockdown=kd
            s.wasKnock=true
            s.getUp=0.
            if s.roll and not d.evading then stopRoll(d,s,p) end
        elseif s.wasKnock then
            s.wasKnock=false
            s.getUp=GETUP_TIME
            if gear.motion and gear.motion.name~="Ready" then gear.motion:play("Ready") end
        end
        if s.getUp>0. then s.getUp=max(0.,s.getUp-dt) end
        -- One continuous countdown across knockdown and get-up, ending at 0.
        local floor=kd>0. and (kd+GETUP_TIME) or s.getUp
        p.stagger=max(floor,max(0.,(p.stagger or 0.)-dt))
        if s.getUp<=0. and kd<=0. and p.stagger<.0005 then p.stagger=0. end
        incap=p.stagger>.02 or (p.knockdown or 0.)>0. or s.getUp>0.
        if incap and s.roll and not d.evading then stopRoll(d,s,p) end
    end

    -- Advance an active roll. Leaving the ground for a real fall hands control
    -- back to air locomotion instead of sliding through the air.
    if s.roll then
        local r=s.roll
        if not onGround and not p.submerged and (p.air or 0.)>.34 then
            stopRoll(d,s,p)
        elseif p.submerged or p.riding then
            stopRoll(d,s,p)
        else
            r.age=r.age+dt
            if r.age>=r.duration then
                stopRoll(d,s,p)
            else
                r.speed=rollSpeed(r.age)
                d.dodge=max(0.,r.duration-r.age)
                d.evading=(r.age>=IFRAME_FROM and r.age<=IFRAME_TO) and true or false
            end
        end
    else
        d.dodge,d.evading=0.,false
    end

    -- Shift input: combat or drawn sword taps roll on the press frame. Normal
    -- travel separates a short tap (roll on release) from a long hold (sprint).
    local combatShift=d.active or d.melee or (d.slot==2 and not (b and b.holstered))
    local canRoll=not s.roll and not disabled and not incap and onGround and not river
    local rollReady=canRoll and d.cool<=0.
    -- A single early dodge edge can bridge the tail of cooldown. A held
    -- button never repeats it, and changing equipment discards the intent.
    if not canRoll or not combatShift or s.lastSlot~=d.slot then s.rollBuffer=nil end
    if canRoll and combatShift and rawBurst and d.cool>0. and d.cool<=BUFFER then
        s.rollBuffer=true
    end
    local wantRoll=rollReady and s.rollBuffer==true
    if wantRoll then s.rollBuffer=nil end
    if s.roll then
        s.shiftHold=nil
    elseif not rollReady then
        s.shiftHold=nil
    elseif combatShift then
        s.shiftHold=nil
        if rawBurst then wantRoll=true end
        c.boost=false
    else
        if rawBurst then
            -- Cancel an un-released string on Shift press so mouse release
            -- during tap-vs-hold timing cannot loose an arrow before a roll.
            if b and (b.down or b.snap or b.takeShot or (b.charge or 0.)>0.) then
                b:lower()
                b.takeShot,b.snap=false,nil
            end
            if not rawBoost then wantRoll=true else s.shiftHold=-dt end
        end
        if s.shiftHold~=nil and not wantRoll then
            s.shiftHold=s.shiftHold+dt
            if not rawBoost then
                if s.shiftHold<=TAP_TIME then wantRoll=true end
                s.shiftHold=nil
            elseif s.shiftHold>TAP_TIME then
                s.shiftHold=nil
            else
                c.boost=false
            end
        end
        -- Mask triggers only during the brief tap/hold decision window.
        if s.shiftHold~=nil and not wantRoll then c.fire,c.press=false,false end
    end
    if wantRoll and rollReady then
        beginRoll(d,s,g,p,q,c,gear,b,rawFire)
    end

    local rolling=s.roll~=nil
    local m=gear.motion
    local mn=m and m.name or "Ready"
    local swinging=mn=="Prime" or mn=="Sweep" or mn=="Lift" or mn=="Burst" or mn=="Plunge"
    if rolling then
        s.roll.speed=rollSpeed(s.roll.age)
        p.roll=s.roll
        p.dodge=d.dodgeYaw
        d.dodge=max(0.,s.roll.duration-s.roll.age)
        d.evading=(s.roll.age>=IFRAME_FROM and s.roll.age<=IFRAME_TO) and true or false
        if rawPress and d.slot==2 and s.roll.age>=s.roll.duration-BUFFER then s.pendingAttack=BUFFER end
        c.crouch,c.burst,c.boost,c.scan,c.jump=false,false,false,false,false
        c.aim=false
        c.press,c.fire=false,false
        p.crouched,p.slide,p.slideTap=false,0.,0.
    else
        p.roll,p.dodge=nil,nil
        if d.dodge<=0. then d.dodge,d.evading=0.,false end
    end

    -- Hit stagger, knockdown and get-up also cancel un-released bow draws and
    -- queued taps. Arrows already in flight live in flight state and are not
    -- touched by lower(). Held or newly pressed inputs are masked here.
    if incap then
        if b then
            if b.down or b.snap or b.takeShot or (b.charge or 0.)>0. or b.drawing then b:lower() end
            b.takeShot=false
            b.snap=nil
        end
        s.pendingAttack=0.
        gear.buffer,gear.plungeQueued=0.,nil
        if m then m.queue=false end
        c.fire,c.press,c.aim,c.jump=false,false,false,false
    end
    -- Holding left button through a roll, stagger or get-up never fires the
    -- bow on release. The guard clears only once the physical button releases.
    if rawFire and (rolling or incap) then s.mouseGuard=true end
    if not rawFire then s.mouseGuard=false end
    if s.mouseGuard then c.fire=false end
    -- The roll buffers a follow-up only for the current drawn sword.
    -- Holstering it keeps the slot, but must not bank a slash for a later guard.
    if not d.melee or disabled or (s.lastSlot~=nil and s.lastSlot~=d.slot) then
        s.pendingAttack=0.
    end
    s.lastSlot=d.slot
    if rolling and not rawPress then s.pendingAttack=max(0.,s.pendingAttack-dt) end

    p.fighting=(d.melee and (not rolling or s.rollSword) and not p.submerged) and true or false
    if d.melee then
        c.crouch,c.burst,c.boost,c.scan=false,false,p.submerged and rawBoost or false,false
        if not p.submerged and (rolling or c.aim or incap or swinging) then c.jump=false end
        p.crouched=false
    end
    if rolling then c.jump=false end

    d.guard=(d.melee and c.aim and d.dodge==0. and not incap and hp>0.) and true or false

    -- Track time since landing for jump cleave / landing follow-up strikes.
    if not onGround then s.sinceLand=0. else s.sinceLand=(s.sinceLand or 1.)+dt end

    -- Only a use-triggered draw can take over the relaxed wrist on its
    -- way back to the belt. The outgoing bow still owns both hands until docked.
    local docked=(hero.bowCarry or 0.)<=0. and (hero.draw or 0.)<=.001 and (hero.raise or 0.)<=0.
    local quick=d.quickDraw and d.melee and docked and not rolling and not incap
    local free=quick or (hero.freeHand or 0.)<=0.
    local draw=docked and ((rolling and s.rollSword) or
        (not rolling and d.melee and free and p.active and hp>0. and not c.reset))
    local attack=(d.melee and d.slot==2 and d.dodge==0. and not incap and not rolling and rawPress) and true or false
    -- A click buffered near the end of the roll fires once on its exit frame;
    -- gear.buffer carries it through a remaining draw.
    if not rolling and s.pendingAttack>0. and d.melee and d.slot==2 and not incap then
        attack=true
        s.pendingAttack=0.
    end
    local plunge=false
    if attack and not p.submerged and not p.riding then
        if not onGround or s.sinceLand<.24 then plunge=true end
    end
    gear.grounded=onGround
    gear.plungeRequest=plunge and true or false
    if m then m.onGround=onGround end
    local gearAttack=attack and (not p.submerged or d.choice==2) and true or false
    gear:tick(dt,j,draw and true or false,d.guard,gearAttack,d.choice~=nil,quick)
    -- Start on the first defensible frame, never on the draw animation.
    -- Holding the button through a counter cannot refresh a perfect block.
    if not d.guard then
        d.guardLive,d.guarding=false,0.
    elseif d.guardLive then
        d.guarding=d.guarding+dt
    elseif gear.blocking then
        d.guardLive,d.guarding=true,0.
    end
    if rolling or incap or d.dodge>0. then gear.cut=false end
    if m then m.suppressCut=rolling end
    s.landPulse=max(0.,(s.landPulse or 0.)-dt)
    if gear.cut and (m and m.lastStrike=="Plunge") then
        s.landPulse=.28
        g:effect("land",q+V.UP*.06,V.UP,1)
        if g.fx and g.fx.burst then g.fx:burst("Skid",q+V.UP*.06,.62) end
    end
    if gear.ready then d.quickDraw=false end
    -- Let the wrist drop after the last plate. Any fresh input takes priority.
    if (d.settle or 0.)>0. then
        d.settle=(attack or d.guard or rolling or incap or not d.melee) and 0. or max(0.,d.settle-dt)
    end
    if m then m.restTime=d.settle or 0. end
    p.drawingKit=(d.melee and d.choice==2 and not d.active and d.dodge==0. and gear.travel<.79) and true or false

    -- Quick-stop and turn-around cues for procedural braking/pivot posing.
    local inX,inZ=c.x or 0.,c.z or 0.
    local inMag=math.sqrt(inX*inX+inZ*inZ)
    if onGround and not rolling and not incap then
        if inMag<.2 and (s.prevInMag or 0.)>.5 and (p.speed or 0.)>2.4 then
            s.stopTime=.28
            s.stopPower=clamp(((p.speed or 0.)-2.4)/3.5,.25,1.)
        elseif inMag>.3 and (s.prevInMag or 0.)>.3 and (p.speed or 0.)>1.6 then
            local dot=(inX*s.prevInX+inZ*s.prevInZ)/(inMag*s.prevInMag)
            if dot<.24 then
                s.pivotPower=clamp((.24-dot)/1.24,.18,1.)
                s.pivotTime=.32
                local cross=s.prevInZ*inX-s.prevInX*inZ
                s.pivotDir=cross>=0 and 1. or -1.
            end
        end
    end
    if rolling or not onGround or incap then
        s.stopTime,s.pivotTime=0.,0.
    elseif inMag>.3 then
        s.stopTime=0.
    end
    s.stopTime=max(0.,(s.stopTime or 0.)-dt)
    s.pivotTime=max(0.,(s.pivotTime or 0.)-dt)
    s.prevInX,s.prevInZ,s.prevInMag,s.prevSpeed=inX,inZ,inMag,p.speed or 0.

    local heading=p.heading or p.yaw or 0.
    local rel=rad(delta(p.yaw or 0.,heading))
    local cm=s.cm or {}
    s.cm=cm
    cm.roll=s.roll
    cm.knockdown=p.knockdown or 0.
    cm.stagger=p.stagger or 0.
    cm.getUp=s.getUp or 0.
    cm.getUpDuration=GETUP_TIME
    cm.moveLocalX=sin(rel)
    cm.moveLocalZ=math.cos(rel)
    cm.moveYaw=heading
    cm.speed=p.speed or 0.
    cm.air=p.air or 0.
    cm.onGround=onGround
    cm.stopTime=s.stopTime or 0.
    cm.stopPower=s.stopPower or 0.
    cm.pivotTime=s.pivotTime or 0.
    cm.pivotDir=s.pivotDir or 1.
    cm.pivotPower=s.pivotPower or 0.
    cm.landPulse=s.landPulse or 0.
    local k=planar(p.knock or V.ZERO)
    if k.lengthSquared>.01 then
        local kl=Q(0.,-(p.yaw or 0.),0.)*k
        cm.knockX,cm.knockZ=kl.x,kl.z
    else
        cm.knockX,cm.knockZ=0.,-1.
    end
    cm.motion=m and m.name or "Ready"
    cm.motionAge=(m and m.age) or 0.
    cm.quickBlock=(m and m.quickBlock) and true or false
    cm.blocking=gear.blocking and true or false
    cm.fighting=p.fighting
    cm.guard=d.guard
    cm.aiming=p.aiming and true or false
    cm.dead=hp<=0.
    cm.enabled=(not disabled) and hp>0.
    hero.combatMove=cm
end

return M
