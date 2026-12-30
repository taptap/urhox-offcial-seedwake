-- Black-box traversal of the actual playable entry. This controller only returns
-- the keyboard/mouse actions. No teleports, grants, direct damage or quest writes.
local Command=require "Game.Command"
local settings=require "_proc.Flags"
local faults=settings.faults
local V=Vector3
local abs,min,max,sin=math.abs,math.min,math.max,math.sin
local function clamp(x,a,b) return min(b,max(a,x)) end

---@param d Vector3
local function heading(d) return math.deg(math.atan(d.x,d.z)) end
local function delta(a,b) return (b-a+180)%360-180 end
local function mouse(g,c,yaw,pitch,dt,aim)
    local step=min(1.,dt*(aim and 13.6 or 6.81))
    local dx,dy=delta(g.orbit.yaw,yaw),pitch-g.orbit.pitch
    local sensitivity=aim and .077 or .134
    c.dx,c.dy=step*dx/sensitivity,step*dy/sensitivity
    return abs(dx)+abs(dy)
end

---@param position Vector3
local function steer(g,c,position,dt,pitch,stop)
    local d=position-g.player:point() --[[@as Vector3]]
    local v=heading(d)
    local dist=math.sqrt(d.x*d.x+d.z*d.z)
    mouse(g,c,v,pitch or 4.4,dt)
    if dist>(stop or .24) and abs(delta(g.orbit.yaw,v))<41 then c.z=1. end
    return dist
end

---@param target Vector3
local function dive(g,c,target,dt,up)
    local q=g.player:point() --[[@as Vector3]]
    local dist=steer(g,c,target,dt,-1.73,.61)
    if g.player.submerged then
        if up then c.up=true
        else
            c.up=q.y<target.y-.53
            c.boost=q.y>target.y+.47
        end
    end
    return dist
end

---@param g ArkSession
---@param target Vector3
local function focus(g,c,target,dt)
    local d=target-g.orbit.camera.node.worldPosition
    c.aim=true
    return mouse(g,c,heading(d),math.deg(math.asin(-d:Normalized().y)),dt,true)
end

local Tour=require "_proc.TourTest"
local Moves=require "Game.KeeperMoves"
local nav={heading=heading,delta=delta,mouse=mouse,steer=steer,dive=dive}

---@class JourneyTest
---@field report any
---@field clock number
---@field triggered boolean
---@field story boolean
---@field finished boolean
---@field step integer
---@field mode string
---@field saves table<number,boolean>
---@field frame Image|nil
---@field cap string
---@field jumped boolean
---@field gallop boolean
---@field strike boolean
---@field uses integer
---@field floated boolean
---@field field integer
---@field leaf integer
---@field changed number
---@field readTime number
---@field sampleTime number
---@field revisit fun(g:ArkSession,c:ArkCommand,dt:number):boolean|nil
local T={}
T.__index=T

function T.new(name,report,file,revisit)
    local self=setmetatable({mode=name,report=report,clock=0.,
        triggered=false,finished=false,story=name=="tour" or name=="bridge" and not settings.turnback,step=0,
        field=1,leaf=0,changed=0.,sampleTime=0.,readTime=0.,uses=0,floated=false,saves={},cap=file or "",jumped=false,gallop=false,strike=false},T)
    if revisit then self.revisit=require("_proc.Revisit")() end
    if settings.contact then self.frameProfile=T.sampleContact end
    self.rollFilm=settings.route=="brakes" and settings.rollfilm
    if self.rollFilm then
        assert(type(settings.playfilm)=="string","-vh-rollfilm requires -vh-playfilm=<folder>")
        self.cap="" -- No PNG readbacks while recording the roll.
    end
    if settings.playfilm then
        -- Bare -vh-rollfilm measures live timing. For the preview only,
        -- -vh-rollfilm=30 uses the normal film clock so readback stalls
        -- don't skip the shoulder contact. Never apply this to play.
        if not self.rollFilm or self.rollFilm=="30" then engine.minFps=30 end
        self.reader,self.recorded,self.nextRead=Image:new(),0,0.
    end
    return self
end

function T:proof(n)
    if self.cap=="" or self.saves[n] or (self.mode=="bridge" and n<50) then return end
    self.saves[n]=true
    self.frame=self.frame or Image:new()
    local frame=self.frame
    local ok=graphics:TakeScreenShot(frame)
    if ok then ok=frame:SavePNG(self.cap.."_"..n..".png") end
    self.report("VH/PROOF "..n.." frame="..frame.width.."x"..frame.height.." saved="..tostring(ok))
    assert(ok,"Failed to capture game frame "..n)
    -- A lost render device may still return a valid, entirely black PNG.
    for y=1,9 do
        for x=1,16 do
            local pixel=frame:GetPixel(math.floor(frame.width*x/17),math.floor(frame.height*y/10))
            if pixel.r+pixel.g+pixel.b>.02 then return end
        end
    end
    error("Black game frame "..n)
end

-- Use the real camera, hold the button, and release only after sighting.
function T:shoot(g,c,dt,a,shot)
    if not a then return end
    local b=g.signals
    -- After a fight the blade is still in hand.
    if g.duel.slot~=1 then c.weapon=1 end
    local err=focus(g,c,a.at,dt)
    local ready=b.focus==a and b.flight.cooldown<=0 and not b.flight.pending
    c.fire=(ready and not b.down) or (b.down and b.chargeTime<.39)
    c.press=c.fire and not b.down
    if b.down and b.chargeTime>.28 then self:proof(shot) end
    if not ready and err<.96 and not b.down and b.flight.cooldown<=0 then
        self.missing=(self.missing or 0)+dt
        if self.missing>.85 then
            self:proof(shot+1000)
            self.report("VH/AIM blocked="..a.id.." location="..a.at:ToString().." eye="..g.orbit.camera.node.worldPosition:ToString())
            self.missing=0.
        end
    else self.missing=0. end
end

local function gapXZ(a,b) return math.sqrt((a.x-b.x)^2+(a.z-b.z)^2) end
local function setWorldMove(c,orbitYaw,worldYaw)
    local r=math.rad((worldYaw-orbitYaw)%360)
    c.x,c.z=math.sin(r),math.cos(r)
end
local function shellClearance(g)
    local kb=require("Game.KeeperBody")
    if type(kb)~="table" or type(kb.clearance)~="function" then return nil end
    local v=kb.clearance(g)
    return type(v)=="number" and v or nil
end

-- All combat screenshots go through one queue so delayed captures never
-- overwrite and never shoot two identical frames on the same render pass.
function T:queueProof(g,n,delay)
    self.pendIds=self.pendIds or {}
    if self.pendIds[n] then return end
    self.pendIds[n]=true
    self.pend=self.pend or {}
    table.insert(self.pend,{n=n,at=(g.age or 0.)+(delay or 0.)})
end

function T:combatProofs(g)
    if self.lastProofAge==g.age then return end
    self.lastProofAge=g.age
    local d,p=g.duel,g.player
    local now=g.age or 0.
    local bowN,swordN,brokenN=d.bowHits or 0,d.swordHits or 0,d.broken or 0
    if bowN>(self.lastBowN or 0) then self.lastBowN=bowN self:queueProof(g,953,.085) end
    if swordN>(self.lastSwordN or 0) then
        self.lastSwordN=swordN
        self:queueProof(g,954,.085)
        if g.hero.carry.motion.lastStrike=="Rush" then
            self.counterHit=true
            self:queueProof(g,980,.035)
        end
    end
    if brokenN>(self.lastBrokenN or 0) then
        local prev=self.lastBrokenN or 0
        self.lastBrokenN=brokenN
        for k=prev+1,min(2,brokenN) do self:queueProof(g,954+k,.085) end
    end
    if (d.flash or 0.)>0. then self.sawBlock=true self:queueProof(g,958,.03) end
    local dodging=(d.dodge or 0.)>0.
    if dodging and not self.wasDodging then self.sawDodge=true end
    self.wasDodging=dodging
    if d.active then
        if d.mode=="sweep" and d.time>.34 then self:queueProof(g,950,0) end
        if d.mode=="slam" and d.time>.4 then self:queueProof(g,951,0) end
    end

    -- 10 evenly spaced key frames from roll take-off (.015 s) to landing.
    local strip,fired=self.rollStrip,false
    if strip and not strip.done then
        if (d.dodge or 0.)>0. then
            strip.sawRoll=true
            strip.maxElapsed=max(strip.maxElapsed or 0.,strip.dur-(d.dodge or 0.))
        elseif strip.sawRoll then
            strip.landed=true
            strip.maxElapsed=strip.dur
        elseif now-strip.triggerAge>.35 then
            self.rollStrip=nil
        end
        if self.rollFilm then
            if strip.landed then
                strip.done,self.rollStripDone,strip.landedAt=true,true,now
            end
        elseif strip and strip.sawRoll and strip.nextIdx<=10 then
            local target=.015+(strip.nextIdx-1)/9.*max(.05,strip.dur-.03)
            if strip.landed or (strip.maxElapsed or 0.)>=target-.01 then
                local idx=strip.nextIdx
                local id=960+idx-1
                self:proof(id)
                fired=true
                self.report(("VH/ROLLSHOT idx=%d/10 proof=%d age=%.4f frame=%s rollAge=%.4f left=%.4f stance=%s"):format(
                    idx,id,now,tostring(time and time.frameNumber or 0),strip.maxElapsed or 0.,d.dodge or 0.,tostring(p.stance)))
                strip.nextIdx=idx+1
                if strip.nextIdx>10 then
                    strip.done=true
                    self.rollStripDone=true
                    self.report(("VH/ROLLSTRIP done proofIds=960..969 dur=%.3f"):format(strip.dur))
                end
            end
        end
    end

    local pend=self.pend
    if pend then
        local i=1
        while i<=#pend do
            local it=pend[i]
            if now>=it.at then
                if fired then
                    it.at=now+.035
                    i=i+1
                else
                    table.remove(pend,i)
                    self:proof(it.n)
                    fired=true
                end
            else
                i=i+1
            end
        end
    end
    -- Final segment breaks inside input and stages step 13 in the same frame.
    if d.cleared and g.journey.step==13 and g.journey.timer>=.32 and not self.doneFinalProof and not fired then
        self.doneFinalProof=true
        self:proof(957)
    end
end

-- Watch the actual relay object from dispatch through arrival. Hold all
-- attacks until after the cooldown so a duplicate settlement cannot hide.
local function swapShot(self,g,c,dt,cp)
    local d,b=g.duel,g.signals
    local r=b.flight
    assert(g.age-cp.started<8.,"Swap shot timed out")
    if r.shots==cp.shotsBefore then
        assert(not cp.arrow and d.slot==1,"Lost bow before dispatch")
        local err=focus(g,c,g.herd[3].bone.Hull.worldPosition,dt)
        if err<16. and gapXZ(g.player:point(),g.herd[3].node.worldPosition)<7. then c.z=-1 end
        if b.down then
            c.fire=b.chargeTime<.56 or err>3.
        elseif err<4. and not b.stowed and not b.snap and not b.waitUp and r.cooldown<=0. and not r.pending then
            c.fire,c.press=true,true
        end
        return
    end
    assert(r.shots==cp.shotsBefore+1 and d.swordHits==cp.swordBefore,"Extra attack during swap shot")
    if r.pending then
        assert(r.pending.code=="keeper" and r.flight>0.,"Swap shot missed the shell")
        assert(d.hitSerial==cp.hitBefore and d.bowHits==cp.bowBefore and d.armor==cp.armor,"Damage before arrival")
        if not cp.arrow then
            assert(d.slot==1,"Swap shot did not launch from bow")
            cp.arrow,cp.flight,cp.power=r.pending,r.flight,clamp(2.*r.charge-1.,0.,1.)
            c.weapon=2
            self.report(("VH/SWAPSHOT shot=%d key=2 distance=%.2f flight=%.4f armor=%.2f"):format(
                r.shots,cp.arrow.distance,cp.flight,cp.armor))
        else
            assert(r.pending==cp.arrow and d.slot==2 and d.melee,"Arrow lost or sword not equipped in flight")
            if not cp.switched and r.flight<cp.flight then
                cp.switched=r.flight
                self.report(("VH/SWAPSHOT shot=%d slot=2 remaining=%.4f hitsDelta=0"):format(r.shots,r.flight))
            end
        end
        return
    end
    assert(cp.switched and d.slot==2 and cp.arrow.done,"Swap not observed before arrow settlement")
    assert(d.lastHitKind=="bow" and d.bowHits==cp.bowBefore+1 and d.hitSerial==cp.hitBefore+1,
        "Expected exactly one bow hit after switching")
    -- A closed shell lets a quarter of the blow through.
    local full,dealt=12.+26.*cp.power,cp.armor-d.armor
    assert(abs(dealt-full*.25)<.01 or abs(dealt-full)<.01,"Incorrect damage for a single swap shot")
    if r.cooldown>0. then return end
    self.contactStats.swapShot=r.shots
    self.report(("VH/SWAPSHOT verified shot=%d hitsDelta=1 armor=%.2f->%.2f damage=%.2f"):format(
        r.shots,cp.armor,d.armor,cp.armor-d.armor))
    self.cp,self.contactDone=nil,true
    self.report("VH/CONTACT complete -> normal fight resume")
end

-- Sample after KeeperBody.present, at the same point as the on-screen pose.
-- The controller can already have moved again by the next input callback.
function T:sampleContact(g)
    if self.contactDone or not g.duel.active then return end
    local q,at=g.player:point(),g.herd[3].node.worldPosition
    self.contactFrame={q=V(q.x,q.y,q.z),at=V(at.x,at.y,at.z),age=g.age,
        clear=shellClearance(g),velocity=g.player.inertia,roll=g.duel.dodge or 0.}
end

-- Optional -vh-contact probe in brakes: real movement/roll into shell, side
-- orbit, back swings and sky shots. Never writes position or hit counters.
function T:contactStep(g,c,dt)
    local d,p,b,kit=g.duel,g.player,g.signals,g.hero.carry
    local at=g.herd[3].node.worldPosition
    local q=p:point()
    local cp,frame=self.cp,self.contactFrame
    if not frame then return c end
    local function freshStage(name)
        local root0=gapXZ(frame.q,frame.at)
        cp={
            stage=name,t=0.,startRoot=root0,minRoot=root0,endRoot=root0,
            maxStepS=0.,maxSpeedS=0.,sPath=0.,sLast=frame.q,minClear=nil,
            rollFrames=0,rollSent=false,keySent=false,shot=false,cuts=0,presses=0,lastCut=false,
            sweepDeg=0.,absSweep=0.,lastAng=math.deg(math.atan(q.x-at.x,q.z-at.z)),side=1,
            swordBefore=d.swordHits or 0, bowBefore=d.bowHits or 0, hitBefore=d.hitSerial or 0,
            shotsBefore=b.flight.shots or 0, readyAt=nil, lastPressT=0.,
        }
        self.cp=cp
        return cp
    end
    local function checkMotion(ok,reason)
        if ok then return end
        local s=self.contactStats
        self.report(("VH/CONTACT FAIL stage=%s reason=%s path=%.4f span=%.5f speed=%.3f"):format(
            cp.stage,reason,s.path,s.span,s.span>0. and s.path/s.span or 0.))
        for _,v in ipairs(s.window) do
            self.report(("VH/CONTACT sample stage=%s age=%.5f move=%.4f dx=%.4f dz=%.4f completedDt=%.5f nextDt=%.5f clear=%s root=%.4f correction=%.4f roll=%.4f"):format(
                v.stage,v.age,v.move,v.dx,v.dz,v.elapsed,v.nextDt,tostring(v.clear),v.root,v.correction,v.roll))
        end
        error(cp.stage.." "..reason)
    end
    local function stepMetrics()
        cp.t=cp.t+dt
        local inputGap=gapXZ(q,frame.q)
        local pos=frame.q
        local root=gapXZ(pos,frame.at)
        cp.endRoot=root
        cp.minRoot=min(cp.minRoot,root)
        local move,cl=gapXZ(pos,cp.sLast),frame.clear
        local s=self.contactStats
        local elapsed=frame.age-s.lastAge
        assert(elapsed>0. and cl,"Missing completed contact sample")
        s.lastAge=frame.age
        local dx,dz=pos.x-cp.sLast.x,pos.z-cp.sLast.z
        -- Pilot:position measures KCC travel. KeeperBody adjusts p.prev for
        -- its pushes, so the residual helps diagnose ejection but is never
        -- subtracted from the tested displacement.
        local correction=math.sqrt((dx-frame.velocity.x*elapsed)^2+(dz-frame.velocity.z*elapsed)^2)
        if cp.stage=="frontRoll" and (inputGap>.29 or move>.29 or dt>.035 or elapsed>.035) then
            self.report(("VH/CONTACT pose t=%.5f move=%.4f dt=%.5f correction=%.4f clear=%.4f nextInputGap=%.4f nextDt=%.5f"):format(
                frame.age,move,elapsed,correction,cl,inputGap,dt))
        end
        local w=s.window
        w[#w+1]={stage=cp.stage,age=frame.age,move=move,dx=dx,dz=dz,elapsed=elapsed,
            nextDt=dt,clear=cl,root=root,correction=correction,roll=frame.roll}
        -- Shortest trailing run of complete frames spanning four physics
        -- ticks. Sum path length (including reversals) across stage changes.
        s.span,s.path=s.span+elapsed,s.path+move
        while #w>1 and s.span-w[1].elapsed>=s.minSpan do
            local old=table.remove(w,1)
            s.span,s.path=s.span-old.elapsed,s.path-old.move
        end
        local spd=s.span>=s.minSpan and s.path/s.span or 0.
        cp.sLast=pos
        cp.sPath=cp.sPath+move
        cp.maxStepS,cp.maxSpeedS=max(cp.maxStepS,move),max(cp.maxSpeedS,spd)
        s.maxStep,s.maxSpeed=max(s.maxStep,move),max(s.maxSpeed,spd)
        if cl then
            cp.minClear=min(cp.minClear or cl,cl)
            s.minClear=min(s.minClear or cl,cl)
            s.clearMetric=1
        end
        checkMotion(move<=16.5*elapsed+.08,"teleport-sized step")
        if cp.stage=="charge" or cp.stage=="frontRoll" or cp.stage=="orbit" then
            checkMotion(cl==nil or cl>=-.05,"shell penetration")
            checkMotion(spd<16.5,"abnormal move speed")
            if cp.stage=="charge" then checkMotion(cp.minRoot>1.4,"charge entered keeper core") end
            if cp.stage=="frontRoll" then checkMotion(cp.minRoot>1.45,"front roll passed into crab core") end
        end
    end

    if not cp then
        local fps=p.physics.fps
        assert(fps and fps>0,"Missing physics tick rate for contact probe")
        self.contactStats={maxStep=0.,maxSpeed=0.,clearMetric=0,lastAge=frame.age,
            window={},span=0.,path=0.,minSpan=4./fps}
        freshStage("charge")
        self.report(("VH/CONTACT begin charge physicsHz=%d speedWindow=%.5f sample=post"):format(fps,4./fps))
        return c
    end
    if cp.stage=="swapShot" then
        swapShot(self,g,c,dt,cp)
        return c
    end
    stepMetrics()

    if cp.stage=="charge" then
        if d.slot~=1 and not cp.keySent then c.weapon=1 cp.keySent=true
        elseif d.slot==1 then cp.keySent=true end
        steer(g,c,at,dt,2.,.4)
        c.aim=false
        if cp.t>=1.8 then
            self.contactStats.chargeMinRoot=cp.minRoot
            self.report(("VH/CONTACT charge startRoot=%.2f minRoot=%.2f endRoot=%.2f path=%.2f maxStep=%.3f maxSpeed=%.2f minClear=%s"):format(
                cp.startRoot,cp.minRoot,cp.endRoot,cp.sPath,cp.maxStepS,cp.maxSpeedS,tostring(cp.minClear)))
            freshStage("frontRoll")
            self.report("VH/CONTACT stage frontRoll")
        end
        return c

    elseif cp.stage=="frontRoll" then
        mouse(g,c,heading(at-q),3,dt,false)
        cp.rollFrames=cp.rollFrames or 0
        if not cp.rollSent and (d.cool or 0.)<=0. and (d.dodge or 0.)<=0. then
            c.burst=true -- zero c.x/c.z defaults to camera-forward roll at crab
            cp.rollSent=true
        end
        if (d.dodge or 0.)>0. or p.roll then cp.rollFrames=cp.rollFrames+1 end
        if not cp.shot and cp.rollFrames>=12 then cp.shot=true self:queueProof(g,972,.03) end
        local ended=(cp.rollSent and cp.rollFrames>=5 and (d.dodge or 0.)<=0. and not p.roll and cp.t>.7) or cp.t>=2.1
        if ended then
            checkMotion(cp.rollFrames>=8,"front roll did not run through CombatMove")
            self.contactStats.rollMinRoot=cp.minRoot
            self.report(("VH/CONTACT frontRoll startRoot=%.2f minRoot=%.2f endRoot=%.2f inward=%.2f rollFrames=%d maxStep=%.3f maxSpeed=%.2f minClear=%s"):format(
                cp.startRoot,cp.minRoot,cp.endRoot,cp.startRoot-cp.minRoot,cp.rollFrames,cp.maxStepS,cp.maxSpeedS,tostring(cp.minClear)))
            freshStage("orbit")
            cp.side=q.x>-26 and -1 or 1
            self.report("VH/CONTACT stage orbit")
        end
        return c

    elseif cp.stage=="orbit" then
        local toKeeperYaw=heading(at-q)
        mouse(g,c,toKeeperYaw,5,dt,false)
        if cp.t<1.7 then
            setWorldMove(c,g.orbit.yaw,toKeeperYaw+(cp.side or 1)*78.)
        else
            local awayYaw=heading(q-at)
            setWorldMove(c,g.orbit.yaw,awayYaw+(cp.side or 1)*24.)
        end
        local ang=math.deg(math.atan(q.x-at.x,q.z-at.z))
        local dAng=delta(cp.lastAng or ang,ang)
        cp.sweepDeg=(cp.sweepDeg or 0.)+dAng
        cp.absSweep=(cp.absSweep or 0.)+abs(dAng)
        cp.lastAng=ang
        if cp.t>=2.7 then
            checkMotion(cp.absSweep>28. and cp.sPath>2.5,"side orbit did not move around shell")
            self.contactStats.orbitDeg=math.abs(cp.sweepDeg)
            self.report(("VH/CONTACT orbit side=%d sweepDeg=%.1f absSweep=%.1f path=%.2f endRoot=%.2f maxStep=%.3f maxSpeed=%.2f minClear=%s"):format(
                cp.side or 1,cp.sweepDeg,cp.absSweep,cp.sPath,cp.endRoot,cp.maxStepS,cp.maxSpeedS,tostring(cp.minClear)))
            freshStage("backSwing")
            self.report("VH/CONTACT stage backSwing")
        end
        return c

    elseif cp.stage=="backSwing" then
        if d.slot~=2 and not cp.keySent then c.weapon=2 cp.keySent=true
        elseif d.slot==2 then cp.keySent=true end
        local awayYaw=math.deg(math.atan(q.x-at.x,q.z-at.z))
        local err=delta(g.orbit.yaw,awayYaw)
        mouse(g,c,awayYaw,4,dt,false)
        c.aim=false
        if abs(err)<15. and not cp.readyAt then cp.readyAt=cp.t end
        if cp.readyAt and cp.presses<3 and cp.t>=cp.readyAt+.30+cp.presses*.58 then
            c.press=true
            cp.presses=cp.presses+1
        end
        local cutNow=kit.cut and true or false
        if cutNow and not cp.lastCut then cp.cuts=(cp.cuts or 0)+1 end
        cp.lastCut=cutNow
        if not cp.shot and (cp.cuts or 0)>=1 then cp.shot=true self:queueProof(g,973,0) end
        if (cp.readyAt and cp.t>=cp.readyAt+2.6) or cp.t>6.5 then
            assert((d.swordHits or 0)==cp.swordBefore and (d.hitSerial or 0)==cp.hitBefore,"back swing increased hit count")
            assert(cp.presses>=2 and (cp.cuts or 0)>=2,"back swing probe did not execute real cut frames")
            self.contactStats.backCuts=cp.cuts
            self.report(("VH/CONTACT backSwing presses=%d cuts=%d swordBefore=%d swordAfter=%d hitsDelta=%d"):format(
                cp.presses,cp.cuts,cp.swordBefore,d.swordHits or 0,(d.hitSerial or 0)-cp.hitBefore))
            freshStage("skyShot")
            self.report("VH/CONTACT stage skyShot")
        end
        return c

    elseif cp.stage=="skyShot" then
        if d.slot~=1 and not cp.keySent then c.weapon=1 cp.keySent=true
        elseif d.slot==1 then cp.keySent=true end
        local away=q-at
        away=away.length<.01 and V.FORWARD or Vector3(away.x,0,away.z):Normalized()
        -- Horizontal 18 / height 15 gives ~35-40 deg elevation, well inside Orbit's -54..72 pitch clamp.
        local skyTarget=q+away*18.+V.UP*15.
        local err=focus(g,c,skyTarget,dt)
        local shotsFired=(b.flight.shots or 0)-(cp.shotsBefore or 0)
        if shotsFired<2 then
            if b.down then
                c.fire=b.chargeTime<.30
                c.press=false
            elseif d.slot==1 and not b.stowed and err<12. and not b.snap and b.flight.cooldown<=0 and not b.flight.pending and not b.waitUp then
                c.fire,c.press=true,true
            end
        end
        if not cp.shot and b.down and b.chargeTime>=.18 then cp.shot=true self:queueProof(g,974,0) end
        if (shotsFired>=2 and not b.flight.pending and cp.t>1.2) or cp.t>=10. then
            assert(shotsFired>=2,"sky shot probe did not dispatch two real arrows")
            assert((d.bowHits or 0)==cp.bowBefore and (d.hitSerial or 0)==cp.hitBefore,"sky shot increased hit count")
            self.contactStats.skyShots=shotsFired
            self.report(("VH/CONTACT skyShot shots=%d bowBefore=%d bowAfter=%d hitsDelta=%d pitch=%.1f yaw=%.1f"):format(
                shotsFired,cp.bowBefore,d.bowHits or 0,(d.hitSerial or 0)-cp.hitBefore,g.orbit.pitch,g.orbit.yaw))
            if settings.route=="brakes" then
                assert(not b.flight.pending,"Sky arrows still in flight")
                freshStage("swapShot")
                cp.started,cp.armor=g.age,d.armor
                return c
            end
            self.contactDone=true
            self.cp=nil
            self.report("VH/CONTACT complete -> normal fight resume")
            return nil
        end
        return c
    end
    return c
end

-- The nearest place beside the lines of steam. Nil while the current one is dry.
local function dryPlace(d,q,axis)
    local side=V(axis.z,0,-axis.x)
    local function clear(point)
        local best=99.
        for _,jet in ipairs(d.jets) do
            if not jet.done then best=min(best,gapXZ(jet.at,point)) end
        end
        return best
    end
    if clear(q)>1.95 then return end
    for step=1,12 do
        for s=-1,1,2 do
            local point=q+side*(s*step*.4)
            if point.x>-38 and point.x< -14 and point.z>187.5 and point.z<211.5 and clear(point)>2. then return point end
        end
    end
    return q+side*3.
end

-- A knockdown on the first plate, a recall and a defeat on the second. None of
-- them may cost progress.
function T:duelFaults(g,c,dt,inWind,at,q)
    local d,kit,b,p=g.duel,g.hero.carry,g.signals,g.player
    if not self.kdDone and d.phase==1 then
        self.kdClock=(self.kdClock or 0.)+dt
        assert(self.kdClock<50.,"Heavy-slam knockdown probe stalled")
        local kd=tonumber(p.knockdown) or 0.
        local getUp=type(d.combatMove)=="table" and (tonumber(d.combatMove.getUp) or 0.) or 0.
        if not d.active then
            steer(g,c,d.centre,dt,10,1.)
            return c
        end
        if not self.kdSawStart then
            if kd>0. and g.hp>0 then
                self.kdSawStart,self.kdStartAge=true,g.age or 0.
                self.report(("VH/KNOCKDOWN start age=%.3f hp=%.0f knockdown=%.2f stagger=%.2f"):format(
                    g.age or 0.,g.hp,kd,p.stagger or 0.))
            end
            if inWind and d.mode=="slam" then steer(g,c,d.mark,dt,3.,.3)
            elseif inWind and gapXZ(q,d.mark)<d.radius+.4 then
                local away=q-d.mark
                mouse(g,c,heading(away.length>.01 and away or (q-at)),4,dt,false)
                c.z=1
            else steer(g,c,at,dt,5.,3.6) end
            c.aim,c.burst,c.press,c.fire=false,false,false,false
            return c
        end
        -- Already knocked down: hold neutral input through knockdown and recovery.
        if kd>0. then
            self.kdWasDown=true
            if not self.kdDownShot then
                self.kdDownShot=true
                self:queueProof(g,970,.18)
            end
        elseif self.kdWasDown and not self.kdGetUpAt and (getUp>0. or kd<=0.) then
            self.kdGetUpAt=g.age or 0.
            self:queueProof(g,971,.14)
            self.report(("VH/GETUP begin age=%.3f fromKnock=%.3f stance=%s"):format(
                self.kdGetUpAt,(g.age or 0.)-(self.kdStartAge or g.age or 0.),tostring(p.stance)))
        end
        if self.kdGetUpAt and (g.age or 0.)-self.kdGetUpAt>=.52 and kd<=0. and getUp<=0. then
            self.kdDone=true
            self.report(("VH/GETUP done age=%.3f stance=%s stagger=%.2f hp=%.0f"):format(
                g.age or 0.,tostring(p.stance),p.stagger or 0.,g.hp))
        end
        return c
    end
    if self.retried then return end

    -- One notch of the second plate is gone. Go back to the checkpoint.
    if d.active and d.phase==2 and d.armor<=d.maxArmor-18. and not self.returned then
        self.retPhase,self.retBroken,self.retArmor=d.phase,d.broken,d.armor
        self.returned=true
        c.reset=true
        return c
    end
    if self.returned and not self.returnSeen then
        assert(not d.active and d.phase==self.retPhase and (d.broken or 0)==self.retBroken)
        assert(math.abs(d.armor-self.retArmor)<.05 and g.pressure.count==3 and g.hp==100 and not d.field.origin)
        assert(kit.view=="owned" and not kit.blocking and not b.down)
        self.returnSeen=true
        self.report(("VH/RETRY R retained phase=%d broken=%d armor=%.2f max=%.1f"):format(
            d.phase,d.broken,d.armor,d.maxArmor))
    end
    if not self.returnSeen then return end

    if g.hp<=0 or self.defeat then
        if not self.defeat then
            self.defeat=true
            self.deadPhase,self.deadBroken,self.deadArmor=d.phase,d.broken,d.armor
        end
        if d.active then return c end
        assert(g.hp==100 and g.pressure.count==3 and g.journey.key and not d.cleared)
        assert(d.phase==self.deadPhase and (d.broken or 0)==self.deadBroken)
        assert(math.abs(d.armor-self.deadArmor)<.05,"defeat recovery lost partial armor")
        assert(kit.view=="owned" and not kit.blocking)
        self.retried=true
        self.report(("VH/RETRY defeat retained phase=%d broken=%d armor=%.2f max=%.1f hp=%.0f"):format(
            d.phase,d.broken,d.armor,d.maxArmor,g.hp))
        return
    end
    -- Walk into the steam until it wins.
    self.deathClock=(self.deathClock or 0.)+dt
    assert(self.deathClock<95.,"Keeper could not down tanking player")
    steer(g,c,d.active and at or d.centre,dt,6,.5)
    c.aim,c.burst,c.press,c.fire=false,false,false,false
    return c
end

-- Second plate: stay out of the steam and shoot the lamp that opens.
function T:lampPlate(g,c,dt,at,q)
    local d,b=g.duel,g.signals
    if d.slot~=1 then c.weapon=1 end
    local gap=gapXZ(at,q)
    local toward=V(at.x-q.x,0,at.z-q.z):Normalized()
    local dry=(d.mode=="steam" or d.mode=="burst") and dryPlace(d,q,toward)
    if d.mode~=self.steamMode then self.steamMode,self.dodgeSent=d.mode,false end
    if dry then
        mouse(g,c,heading(at-q),6,dt,false)
        setWorldMove(c,g.orbit.yaw,heading(dry-q))
        if d.mode=="steam" then
            self:queueProof(g,981,.5)
            if d.duration-d.time<=.2 and (d.cool or 0.)<=0. and (d.dodge or 0.)<=0. and not self.dodgeSent then
                c.burst,self.dodgeSent=true,true
            end
        end
        return c
    end
    if d.vent then
        self:queueProof(g,982,.3)
        self:shoot(g,c,dt,d.vents[d.vent],983)
        return c
    end
    mouse(g,c,heading(at-q),6,dt,false)
    if gap<8.5 and d.mode~="steam" then
        -- Of the open corners, the one that leaves the most room.
        local best,score=nil,-99.
        for _,x in ipairs({-36.,-26.,-16.}) do
            for _,z in ipairs({189.,209.}) do
                local point=V(x,2,z)
                local value=gapXZ(point,at)-.6*gapXZ(point,q)
                if value>score then best,score=point,value end
            end
        end
        if gapXZ(best,q)>.6 then setWorldMove(c,g.orbit.yaw,heading(best-q)) end
    end
    return c
end

-- Answer every plate the way the game teaches it.
function T:duel(g,c,dt)
    self:combatProofs(g)
    local d,q,p=g.duel,g.player:point(),g.player
    local at=g.herd[3].node.worldPosition
    local clock=(self.duelClock or 0.)+dt
    self.duelClock=clock

    local inWind=d.active and (d.mode=="sweep" or d.mode=="slam")
    if inWind and not self.inWind then
        self.windupNo=(self.windupNo or 0)+1
        self.dodgeSent=false
    end
    self.inWind=inWind

    -- Optional -vh-contact shell/miss probe runs once on entering the duel.
    if settings.contact and not self.contactDone and d.active then
        local cc=self:contactStep(g,c,dt)
        if cc then return cc end
    end
    if faults then
        local cc=self:duelFaults(g,c,dt,inWind,at,q)
        if cc then return cc end
    end
    if not d.active then
        steer(g,c,d.centre,dt,12,1.)
        return c
    end
    assert(self.duelClock<(faults and 300. or 190.),"Direct-input duel stalled")

    -- Dedicated real-input lateral roll strip for brakes motion review.
    if settings.route=="brakes" and not self.rollStrip and not self.rollStripDone and d.active
        and inWind and (d.duration-d.time)>=(self.rollFilm and 1. or .32) and (d.cool or 0.)<=0. and (d.dodge or 0.)<=0.
        and (p.stagger or 0.)<=0. and (p.knockdown or 0.)<=0. and not p.roll then
        local side=q.x>=-26 and -1 or 1
        self.rollStrip={triggerAge=g.age or 0.,dur=.60,nextIdx=1,side=side,maxElapsed=0.}
        c.x,c.z=side,0
        c.burst=not self.rollFilm
        mouse(g,c,heading(at-q),8,dt,false)
        c.aim,c.press,c.fire=false,false,false
        return c
    end
    if self.rollStrip and not self.rollStrip.done then
        local strip=self.rollStrip
        mouse(g,c,heading(at-q),8,dt,false)
        c.x,c.z=strip.side,0
        c.aim,c.press,c.fire,c.burst,c.weapon=false,false,false,false,nil
        if self.rollFilm and g.age-strip.triggerAge<.18 then return c end
        if not strip.sawRoll and (d.dodge or 0.)<=0. and (d.cool or 0.)<=0. and (p.stagger or 0.)<=0. and (p.knockdown or 0.)<=0. then
            c.burst=true
        end
        if (g.age or 0.)-strip.triggerAge>1.1 and not strip.sawRoll then self.rollStrip=nil
        else return c end
    end

    local gap=gapXZ(at,q)
    -- Solo never raises the parasol. Tempo wants a parry, its counter and the chain.
    local solo=settings.route=="brakes" and settings.solo
    local tempo=settings.route=="brakes" and settings.tempo
    if d.parry and d.flash>0. then self.parried=true end
    if d.chained then self.chainSeen=true self:queueProof(g,977,.3) end
    if inWind or d.mode=="steam" then
        self.telegraphs=self.telegraphs or {}
        self.telegraphs[d.phase]=true
    end
    if d.phase==2 then return self:lampPlate(g,c,dt,at,q) end
    if d.slot~=2 then c.weapon=2 end
    local grounded=p.walk.onGround
    local free=(d.cool or 0.)<=0. and (d.dodge or 0.)<=0.
    local open=Moves.open(d)

    if inWind then
        local left=d.duration-d.time
        mouse(g,c,heading(at-q),8,dt,true)
        if d.phase==3 and d.mode=="slam" then
            -- Out of the circle first. The ring comes afterwards.
            c.z=gapXZ(d.mark,q)<d.radius+.6 and -1 or 0
            if c.z~=0 and left<=.2 and free and not self.dodgeSent then c.burst,self.dodgeSent=true,true end
        elseif solo or self.windupNo%3==0 or tempo and d.phase==3 and not self.chainSeen then
            c.x=self.windupNo%2==0 and 1 or -1
            if left<=.23 and free and not self.dodgeSent then c.burst,self.dodgeSent=true,true end
        else
            c.aim=left<=.345
            c.z=gap>4.3 and 1 or 0
        end
        return c
    end

    if d.phase==3 then
        local close,pending=99.,false
        for _,ring in ipairs(d.rings) do
            local span=gapXZ(ring.at or at,q)
            if ring.wait then pending=true
            elseif ring.live and not ring.hit and ring.r<span+.2 then close=min(close,span-ring.r) pending=true end
        end
        mouse(g,c,heading(at-q),8,dt,false)
        if open then
            self:queueProof(g,984,.25)
            if grounded and close<2.6 then
                c.jump=true
                self:queueProof(g,985,.16)
            end
            if not pending or close<2.6 then
                c.z=gap>2.9 and 1 or 0
                if grounded and not pending and gap<4.6 and clock-(self.lastLeap or -9.)>1.1 then
                    c.jump,self.lastLeap=true,clock
                end
            end
            if not grounded and p.air>.1 and gap<5. and not self.cleaving then
                c.press,self.cleaving=true,true
                self:queueProof(g,986,.3)
            elseif grounded then self.cleaving=false end
        elseif gap>5.6 then c.z=1
        elseif gap<4.4 then c.z=-1 end
        return c
    end

    -- First plate. Bait the next swing from the edge of its reach, then close in.
    steer(g,c,at,dt,5.5,open and 2.9 or 4.1)
    if open and gap<5.2 and clock-(self.lastSwing or -10.)>=.32 then
        c.press=true
        self.lastSwing=clock
    end
    return c
end

-- Optional live action readback from this same input route. Keep the clock so
-- the edit can honour the intervals between render frames, including slow ones.
function T:record(g)
    if self.rollFilm then
        local strip=self.rollStrip
        if not strip or strip.filmDone then return end
        if strip.landedAt and g.age-strip.landedAt>.50 then
            strip.filmDone=true
            self.report(("VH/ROLLFILM done frames=%d moving=%d side=%d"):format(
                self.recorded,strip.moving or 0,strip.side))
            return
        end
        local before=self.recorded
        self:capture("roll")
        if self.recorded>before then
            local left=g.duel.dodge or 0.
            if left>0. then strip.moving=(strip.moving or 0)+1 end
            self.report(("VH/ROLLFILM frame=%d t=%.5f left=%.4f phase=%s"):format(
                self.recorded,self.clock,left,strip.landedAt and "out" or left>0. and "roll" or "in"))
        end
        return
    end
    local n,t=g.journey.step,g.journey.timer
    local q=g.player:point()
    if settings.harvest then
        -- Retain only the catch and immediate follow-through, in real play.
        if not g.suspended and not g.orbit.free then
            for _,f in ipairs(g.gather.live) do
                self.findClip=f.kind..f.index
                self.endFind=self.clock+1.18
            end
            if self.endFind and self.clock<self.endFind then self:capture(self.findClip) end
        end
        return
    end
    local clip=n==2 and (not self.story or self.field>=10) and "wind" or n==3 and t<1.7 and "release" or
        n==4 and g.player:point().z> -96 and "crossing" or
        (n==5 and (not self.story or t>6.) or n==6 and t<1.8) and "gate" or
        n==7 and q.x< -34 and q.z<17 and "puffer" or
        n==7 and q.x> -18 and q.z>25 and "shoal" or
        n==9 and t>.4 and t<6.1 and "chart" or
        (n==9 and t>=10.9 or n==10 and t<1.19) and "relic" or
        n==10 and ((self.backflow and self.backflow>=3.1) or (not self.story and q.z>80)) and "current" or
        n==11 and t<7.1 and "pumps" or
        n==12 and g.pressure.count==0 and t>1.48 and "relief" or
        n==12 and g.pressure.count==1 and q.z>=185 and "block" or
        n==12 and g.pressure.count==2 and g.pressure.steps<2 and "tethers" or
        n==12 and g.pressure.count==3 and "keeper" or n==13 and t<1.65 and "clear" or
        n==15 and t>10.7 and "tower" or n==16 and g.homeward.filming and "fleet"
    -- At full extension, compare the previous completed pose with the
    -- actual sword grip. A free left hand is deliberately not constrained.
    if settings.fit then
        local kit=g.hero.carry
        if kit.view=="owned" then
            local motion=kit.motion
            if kit.lift==0. and n==12 and t>1.24 and not g.hero.showing then self:proof(2101)
            elseif kit.lift>.48 and kit.lift<.61 then self:proof(2102)
            elseif kit.lift==1. and motion.split<1. then self:proof(2110+math.floor(motion.split*8.))
            elseif kit.blocking then self:proof(g.duel.active and 2121 or 2120)
            elseif kit.cut then self:proof(g.duel.active and 2123 or 2122)
            elseif motion.split==1. and motion.name=="Ready" then self:proof(2124) end
        end
        if kit.lift==1. and kit.view=="owned" and kit.motion.supportError then
            local rig=require "Game.ParasolRig"
            local palm=g.hero.bones.GripR.worldPosition
            local error=(palm-kit.weapon.handle:LocalToWorld(rig.handle)).length
            self.poses=(self.poses or 0)+1
            self.palm=max(self.palm or 0.,error)
            if kit.motion.supporting then
                self.braced=(self.braced or 0)+1
                self.support=max(self.support or 0.,kit.motion.supportError)
            end
        elseif (n>=15 or settings.route=="brakes" and n==13) and not self.fitReported then
            assert(self.poses and self.braced,"No two-handed poses recorded")
            self.fitReported=true
            self.report(("VH/FIT samples=%d braced=%d grip_mm=%.5f support_mm=%.5f"):format(
                self.poses,self.braced,self.palm*1000.,self.support*1000.))
        end
    end
    if not self.reader then return end
    if settings.profile and settings.route=="brakes" then
        local kit=g.hero.carry
        if kit.lift>0. and not self.unsheathed then self.unsheathed=self.clock end
        if self.unsheathed and self.clock-self.unsheathed<2.46 then self:capture("deploy") end
        return
    end
    -- On a musical tour retain actual inputs, not a second staging
    -- of the encounter. Leave out the stretches between demonstrations.
    if settings.melody or settings.route=="brakes" then
        local song,d=g.song,g.duel
        if settings.route=="brakes" and n==12 and not d.active then return end
        if g.suspended or g.orbit.free then return end
        if n==1 and g.homeward.filming then clip="sail"
        elseif song.current then
            clip=song.next>=2 and song.next<=7 and "melody"..song.current or nil
        elseif n==12 and d.active then
            clip=d.mode=="sweep" and "sweep" or d.mode=="slam" and "slam" or d.mode=="break" and "break" or "duel"..d.phase
        elseif n==13 and t>1.64 then clip=nil
        elseif n==14 and g.player.hold>0 then clip="spindle"
        elseif n==16 and g.journey.reply then clip="response" end
    end
    self:capture(clip)
end

function T:capture(clip)
    if not clip or self.clock+.0001<self.nextRead then return end
    self.recorded=self.recorded+1
    assert(graphics:TakeScreenShot(self.reader))
    local path=string.format("%s/f%05d.bmp",settings.playfilm,self.recorded)
    assert(self.reader:SaveBMP(path),path)
    self.report(string.format("VH/FRAME %d %.5f %s",self.recorded,self.clock,clip))
    self.nextRead=max(self.nextRead+1./30.,self.clock+.0001)
end

---@param g ArkSession
function T:read(g,dt)
    local p,j=g.player,g.journey
    local c=Command.neutral()
    if not p.active then return c end
    if self.clock==0. then
        local ray,keeper=g.herd[2],g.herd[3]
        assert(ray.beam and ray.beam.node.parent==ray.bone.Lantern,"Survey beam detached from moving lantern")
        assert(ray.node:GetChild("Coolant",true).parent==ray.bone.Skull)
        assert(keeper.node:GetChild("FurnaceLeak",true).parent==keeper.bone.Skull)
        if settings.riding then require("_proc.HeroStudy").ride(g,settings) end
    end
    local q=p:point() --[[@as Vector3]]
    local n,t=j.step,j.timer
    self.clock=self.clock+dt
    self:combatProofs(g)
    if self.reader or settings.fit then self:record(g) end
    if settings.harvest then Tour.harvest(self,g) end
    if self.restartAt then
        -- Reset after a fully populated book. A single click must preserve
        -- everything, and only the confirmed second press starts from zero.
        local click=require("_proc.SurveyTest").press
        local age=self.clock-self.restartAt
        if age>=.6 and not self.askAgain then
            assert(g.visor.menu and g.song.completed==3)
            click("newrun")
            self.askAgain=true
        elseif age>=1.1 and not self.confirmed then
            assert(g.visor.menu and n==16 and g.song.completed==3 and g.keeps.count.light==8)
            assert(j.reply and g.signals.optional==12 and p.bonuses.gather>1.)
            click("newrun")
            self.confirmed=true
        elseif age>=1.7 then
            assert(not g.visor.menu and n==1 and not j.reply and not j.key and not j.up)
            assert(not next(p.bonuses) and #j.awards==0 and g.signals.required+g.signals.optional==0)
            assert(g.song.completed==0 and g.song:replyLength()==0 and not g.song.pin and not g.song.current)
            for z,row in ipairs(g.song.ribbons) do
                assert(g.song.progress[z]==0 and g.song.best[z]==0)
                for _,node in ipairs(row) do assert(not node.enabled) end
            end
            local k=g.keeps.count
            assert(k.light+k.sea+k.memory+g.flowers.count+g.focus.count==0)
            assert(g.duel.phase==1 and g.duel.link==1 and g.duel.waves==0 and not g.duel.cleared and (g.duel.broken or 0)==0)
            assert(g.hero.carry.view=="hidden" and not g.homeward.start and not g.network.order)
            if settings.harvest and not Tour.checkHarvest(self,g,true,c) then return c end
            self.report("VH/REPLAY confirmed new journey cleared all earned progress")
            g.exiting=true
        end
        return c
    end
    if j.interactive and not j.detour then assert(j.near and j.button=="use" and not j.progress) end
    if j.gust>0 then assert(not j.interactive and j.progress==j.gust) end
    if n~=self.step then
        self.triggered=false
        self.field=1
        self.readTime,self.sampleTime=0.,0.
        self.step=n
    end
    if self.revisit and self.revisit(g,c,dt) then return c end
    local m=self.story
    if faults and n==2 and g.signals.armed and not self.handback then
        -- Release while the book is open and while F9 owns the camera.
        -- Both should cancel a draw, not dispatch it on the first live frame.
        local age=self.pauseProbe or 0.
        self.pauseProbe=age+dt
        local function pass(t) return age<t and self.pauseProbe>=t end
        if age<.41 or age>=1.41 and age<1.82 then c.aim,c.fire=true,true end
        if pass(.41) or pass(.93) then c.menu=true end
        if pass(1.82) or pass(2.35) then c.free=true end
        if pass(.66) then assert(g.suspended and not g.signals.down and not p.physics.updateEnabled) end
        if pass(2.1) then assert(g.orbit.free and not g.signals.down and not p.physics.updateEnabled) end
        if self.pauseProbe>2.93 then
            assert(not g.orbit.free and not g.suspended and p.physics.updateEnabled and g.signals.flight.shots==0)
            self.handback=true
            self.report("VH/PAUSE no-shot=true book=true camera=true")
        end
        return c
    end
    if faults and n==2 and g.signals.armed and not self.missed then
        -- Aim well clear of the winch. Wait for the missed shot to resolve.
        local b=g.signals
        c.aim=true
        local off=mouse(g,c,60,-23,dt,true)
        if b.flight.shots==0 and off<1. then
            c.press=not b.down
            c.fire=b.chargeTime<.18
        elseif b.flight.shots>0 and b.flight.cooldown<=0 then
            assert(not b.lit.wind and b.required==0 and not g.boarded)
            self.missed=true
            self.report("VH/MISS aim kept winch closed")
        end
        return c
    end
    if faults and n==3 and not self.desk then
        local t0=self.inspection or 0.
        local function at(x) return t0<x and t0+dt>=x end
        self.inspection=t0+dt
        if at(.14) or at(2.27) then c.inspect=true
        elseif at(.82) then require("_proc.SurveyTest").press("unit-4")
        elseif at(1.89) then
            assert(g.visor.open and g.visor.book.a.kind=="Pursuer")
            self:proof(404)
        elseif at(2.74) then
            assert(not g.visor.open and p.physics.updateEnabled)
            self.desk=true
            self.report("VH/INSPECTOR Pursuer clicked")
        end
        return c
    end
    -- First reading of the captions, inspection of landmarks and sketching.
    -- "express" uses continuous input and the shortest solution as a separate regression.
    local wait=m and ({7,4.4,4.15,3.8,7,5,3,4.5,11,4.3,2.3,4,4.3,4.2,0,7})[n] or .23
    if n==1 and self.cap~="" and not self.revisit then wait=7. end
    local board=g.dial
    if p.riding and p.speed>12.4 then self.gallop=true end
    if p.slid then self.strike=true end
    if settings.explore and n==3 and t<2.12 then
        focus(g,c,g.herd[1].bone.Hull.worldPosition,dt)
        return c
    end
    if settings.explore and n==7 and board.received[1] and not g.keeps.seen.memory[1] then
        self:shoot(g,c,dt,g.signals.byId.memory1,904)
        return c
    end
    if settings.explore and n==5 and not self.wrongSail then
        if q.z< -49 then steer(g,c,V(-26,12,-47.),dt,4.,.5)
        elseif not g.signals.lit.gate2 then self:shoot(g,c,dt,g.signals.byId.gate2,905)
        else
            self.gateSince=self.gateSince or self.clock
            if self.clock-self.gateSince>.73 then
                assert(not g.signals.lit.gate1 and g.herd[1].starboardSheet>.94 and g.herd[1].portSheet<.06)
                assert(not g.damage.opened)
                self:proof(906)
                self.report("VH/TRIAL starboard before port")
                self.wrongSail=true
            end
        end
        return c
    end
    -- Return through the lower arch after delivering both letters. Go
    -- against the normal 1,2,3 order without replacing the upper seal.
    if settings.explore and n==8 and not self.backtrack then
        assert(board.passage=="ray" and board.first==1 and t<47.)
        if not self.visitArch then
            assert(#board.corals==0)
            self.visitArch=true
        end
        local id=3-#board.corals
        if id>0 then
            dive(g,c,board.fans[id]+V.UP*3.11,dt)
            return c
        end
        assert(table.concat(board.corals)=="321" and p.bonuses.swim>1.)
        self.backtrack=true
        self.report("VH/TRIAL upper seal retained after lower arch 321")
    end
    if settings.explore and n==12 and g.pressure.count==3 and not g.duel.active and
        not g.duel.cleared and not self.furnaceVisited then
        local f=g.flowers
        if not self.furnaceTrip then
            self.sluiceDone=self.sluiceDone or self.clock
            assert(self.clock-self.sluiceDone<3.,"Keeper stayed in recoil after the last sluice")
            if g.sentries[3].retreat>0. or not f:available(5,12) then return c end
            self.furnaceTrip=self.clock
            c.botany=true
            return c
        end
        assert(self.clock-self.furnaceTrip<53.,"Lost the west furnace detour")
        if f.saved[5] then
            assert(not g.duel.active and g.pressure.count==3)
            if not self.furnaceClaim then
                self.furnaceClaim=self.clock
                self.report("VH/TRIAL furnace before keeper")
                self:proof(910)
            end
            if (p:point()-V(-37,2.05,199.1)).length<1.91 then self.furnaceVisited=true
            else steer(g,c,V(-37,2.05,199.1),dt,8,.85) end
            return c
        end
        local at=f.flower[5].worldPosition
        local gap=steer(g,c,at,dt,8.,1.9)
        if gap<14 and not f.pollinated[5] and p.resonating<=0 and not g.duel.melee then
            self.touchedFlower=true
            c.scan=true
        end
        if gap<7 then self:proof(909) end
        return c
    end
    if settings.melody and t>wait and Tour.music(self,g,c,dt,nav) then return c end
    if m and t>wait and Tour.collect(self,g,c,dt,nav) then
        assert(t<145.,"Collect route stuck at "..n.."/"..self.field)
        return c
    end
    if n<=3 then
        local deer=g.herd[1].node.worldPosition
        local gap=(deer-q).length
        if n==1 then
            if t>1.9 then self:proof(81) end
            if t>5.4 then self:proof(82) end
            if t>wait then steer(g,c,V(-32.4,0,-233),dt,5) end
            if g.pressure.wind>.42 then
                assert(not g.homeward.filming and (g.orbit.camera.node.position-q).length<10.)
                self:proof(1)
            end
        elseif n==2 then
            assert(g.pressure.wind==1 and not p.crouched and not g.boarded)
            if not g.signals.armed then steer(g,c,g.signals.rack,dt,5.2,1.4)
            elseif m and t<=wait then self:proof(2)
            else self:shoot(g,c,dt,g.signals.byId.wind,202) end
        else
            if t>.76 then self:proof(3) end
            if t>wait then
                steer(g,c,deer,dt,4.6,2.016)
                if gap<3.23 then c.use=true end
            elseif m then focus(g,c,deer+V.UP*1.56,dt)
            else mouse(g,c,heading(deer-q),4,dt) end
        end
    elseif n==4 then
        local z=min(-49.,q.z+19.)
        local x=-26.-(z< -150 and 4.97*sin((z+124)*.046) or 0.)
        steer(g,c,V(x,0,z),dt,5.1)
        if t<wait then c.z=0. mouse(g,c,29.1*sin(t*.88),4.2-11.3*sin(t*.82),dt) end
        c.boost=not self.revisit and t>=wait and (not m or q.z> -163 or q.z< -204)
        if settings.turnback and q.z> -156 then c.boost=false end
        if faults and q.z> -135 and not g.homeward.lit[1] then
            c.z,c.boost=0.,false
            self:shoot(g,c,dt,g.signals.byId.bell1,401)
        elseif faults and q.z> -100 and not g.homeward.lit[2] then
            c.z,c.boost=0.,false
            self:shoot(g,c,dt,g.signals.byId.bell2,402)
        end
        if m and q.z> -141 and q.z< -119 and not g.focus.studied[4] then
            c.z,c.boost=0.,false
            focus(g,c,g.herd[4].node.worldPosition+V.UP*1.2,dt)
        end
        if q.z> -124 then self:proof(83) end
        if q.z> -113 then self:proof(84) end
        if q.z> -77 then self:proof(85) end
        if q.z> -107 then self:proof(n) end
    elseif n==5 and settings.turnback and not self.rescued then
        assert(p.riding and t<33. and not g.damage.opened and not g.signals.lit.gate1)
        if not self.braked then
            assert(g.homeward.count==1 and q.z< -43. and g.signals:countPair("bell")==0)
            mouse(g,c,0.,4.2,dt)
            c.z,c.boost=1.,true
            if q.z>=-46. and p.speed<.26 then
                self.braked=self.clock
                self:proof(921)
            end
        elseif q.z> -83.5 then
            assert(self.clock-self.braked<10.,"Gate brake blocked departure")
            local error=mouse(g,c,180.,4.2,dt)
            if error<6. then c.z,c.boost=1.,true end
        elseif not g.homeward.lit[1] then
            assert(g.homeward.lit[2] and g.homeward.count==2,"Gallop did not reawaken the bell")
            self:shoot(g,c,dt,g.signals.byId.bell1,922)
        else
            assert(g.homeward.count==3 and g.signals:countPair("bell")==2)
            assert(g.keeps.seen.light[2] and g.keeps.seen.light[3] and g.player.bonuses.sprint>1.)
            if math.abs(delta(g.orbit.yaw,0.))<6. then
                self.rescued=true
                self.report("VH/TURNBACK braked=true gallop=2 arrow=1 tenders=2")
            else mouse(g,c,0.,3.,dt) end
        end
    elseif n==5 then
        assert(g.homeward.count==(self.revisit and 1 or 3))
        if p.riding then
            mouse(g,c,0.,3.,dt)
            if j.gust>.48 then
                assert(not g.damage.opened)
                self:proof(51)
            elseif j.gust==0 and q.z< -49 then c.z=1.
            elseif j.gust==0 and t>wait then
                self:shoot(g,c,dt,g.signals:target(g),205+g.signals:countPair("gate"))
            end
        else
            if g.adjacent<3.21 then c.use=true else steer(g,c,g.herd[1].node.worldPosition,dt) end
        end
    elseif n==6 then
        if self.mode=="bridge" and t>.68 then
            self.report("VH/BRIDGE finished="..tostring(g.damage.opened).." wind="..g.pressure.wind)
            g.exiting=true
            return c
        end
        if t>.247 then self:proof(n) end
        -- Sample both sides of the lighting transition, apart from frame metering.
        if q.z> -20 and q.z< -16 then self:proof(56) end
        if q.z> -6 and q.y>6.6 and q.y<9.4 then self:proof(57) end
        if m and t<wait then mouse(g,c,27.76*sin(t*.673),1.41-13.*sin(t*.628),dt) end
        if t>wait+.76 then
            -- A long sprint can land on the exposed lip of the wreck.
            -- Keep the same takeoff and follow the in-game jump prompt if grounded.
            steer(g,c,V(-26,0,q.z>9 and 23 or 11.62),dt,8.1)
            c.boost=not self.revisit
            c.jump=not self.revisit and q.z> -11.82 and not self.jumped
            if c.jump then self.jumped=true
            elseif j.button=="jump" and p.walk.onGround and not self.vaulted then
                self:proof(978)
                self.lipTime=(self.lipTime or 0.)+dt
                if self.lipTime>=.4 then self.vaulted,c.jump=true,true end
            end
            if self.vaulted and q.z>9 then self:proof(979) end
        end
    elseif n==7 then
        if t>1.17 and t<2. then self:proof(58) end
        assert(g.hp==100 and p.physics.updateEnabled and g.herd[2].alert~=2)
        local east=self.revisit and board.first==0 or board.first==1
        if t<.32 then
            c.boost=not self.revisit
            assert(p.dryBoost==c.boost,"Land sprint must be released before diving")
        elseif t<wait+.21 then c.boost=false
        elseif m and not g.focus.studied[2] then
            -- Reach the open side of the arch before observing. The ray's
            -- transit into the east perch varies with time spent on the cape.
            if q.z<16.7 then dive(g,c,V(-22,-8.7,18.3),dt)
            elseif t>12 and q.z<23.7 then dive(g,c,V(-16.2,-6.3,24.9),dt)
            else
                focus(g,c,g.herd[2].node.worldPosition+V.UP*.8,dt)
                if g.focus.study[2]>.56 then self:proof(115) end
            end
            assert(t<23.,"Leaning over the arch failed to reveal the ray")
        elseif east then
            if board.first==1 and q.x< -18.4 then
                dive(g,c,V(-17.2,settings.explore and -7.14 or -12.7,23),dt)
                if q.x> -29 then self:proof(24) end
            elseif self.revisit and board.lit>0 and (j.point-q).length<5.5 then
                -- Keep looking straight ahead and use just the indicated key.
                c.x=j.button=="right" and 1. or j.button=="left" and -1. or 0.
                c.z=j.button=="forward" and 1. or j.button=="back" and -1. or 0.
                c.up,c.boost=j.button=="jump",j.button=="boost"
                if c.x~=0 then self:proof(27) end
            elseif not board.ribs[1].enabled then dive(g,c,V(-16.2,-6.48,30.5),dt)
            elseif not board.ribs[2].enabled then dive(g,c,V(-14,-6.48,32),dt)
            else dive(g,c,V(-11.84,-6.48,33.45),dt) end
            if board.lit==1 then self:proof(22) end
            if board.lit==2 then self:proof(23) end
        elseif self.revisit and not self.triggered then
            -- Swim into the gallery one letter early, then follow the return current.
            if q.z<37.5 then dive(g,c,V(-26,-7.48,38.3),dt)
            elseif q.z<46 then dive(g,c,V(-26,-7.48,47),dt)
            else
                self.sampleTime=self.sampleTime+dt
                assert(not j.key and not j.interactive and board.selected==1)
                for _,spark in ipairs(board.paths[2]) do assert(not spark.enabled) end
                if board.paths[1][1].enabled then self:proof(110) end
                if self.sampleTime>1. then self.triggered=true end
            end
        else
            if board.first==2 and q.x> -34. then dive(g,c,V(-35,-7.31,18.5),dt)
            elseif (q-V(-42.11,-9.58,13.28)).length>1.78 then dive(g,c,V(-42.11,-9.58,13.28),dt)
            else mouse(g,c,-79.,3.7,dt) end
            if board.pause>.35 then self:proof(7) end
            if board.lift>.46 then self:proof(21) end
        end
    elseif n==8 then
        assert(board.lit==3 and board.received[1] and board.received[2])
        assert(board.passage==((self.revisit or settings.explore) and "ray" or "bubble"))
        assert(table.concat(board.corals)==(self.revisit and "" or settings.explore and "321" or "123"))
        if t>.39 then self:proof(71) end
        if t>wait then
            if q.z<38.3 then dive(g,c,V(-26,-9.56,38.9),dt)
            else dive(g,c,V(-26,-9.647,50),dt) end
        else mouse(g,c,heading(V(-26,-8.6,51)-q),1,dt) end
        if q.z>36 then self:proof(n) end
    elseif n==9 then
        if q.z<48.4 then dive(g,c,V(-26,-9.62,50),dt)
        elseif g.signals:countPair("lens")<2 then
            self:shoot(g,c,dt,g.signals:target(g),209+g.signals:countPair("lens"))
        else
            if m and t<wait then
                if g.signals.chartTime and g.signals.clock-g.signals.chartTime>1.6 then self:proof(101) end
            else dive(g,c,V(-26,-9.62,60.35),dt) end
        end
    elseif n==10 then
        if m and g.duel.stem and q.z>100. and math.abs(q.x+26)<1.86 and not g.signals.lit.pump1 then
            self:shoot(g,c,dt,g.signals.byId.pump1,331)
            return c
        end
        for _,spark in ipairs(board.sparks) do assert(not spark.enabled) end
        if t>.51 and t<.83 then
            assert(board.paths[1][1].enabled and board.paths[2][1].enabled)
            self:proof(108)
        end
        if t>.36 then self:proof(111) end
        if q.z>64 and q.z<66 then
            local chosen=self.revisit and 1 or 2
            for _,spark in ipairs(board.paths[3-chosen]) do assert(not spark.enabled) end
            self:proof(109)
        end
        if q.z>72 then self:proof(10) end
        if self.cap~="" and q.z>=96.6 and q.z<100 and q.x> -21.5 then
            -- The right-hand mouth has a rock tight to the shoulder. Inspect
            -- the approach, turn and recovery with the real player's camera.
            local shot=q.x< -18.5 and 506 or q.x< -17.2 and 505 or q.x< -16.3 and 504 or
                g.orbit.yaw< -53 and 503 or g.orbit.yaw< -29 and 502 or 501
            if not self.saves[shot] then
                self.report(("VH/BEND %d at=%s yaw=%.1f reach=%.2f"):format(shot,q:ToString(),g.orbit.yaw,g.orbit.swimReach or 0.))
                self:proof(shot)
            end
        end
        if not m and not self.revisit and q.z>71.5 and not self.triggered then
            mouse(g,c,0,2,dt)
            self.sampleTime=self.sampleTime+dt
            assert(p.tow==1)
            if self.sampleTime>1.19 then
                assert(board.breath==1 and p.speed<.3)
                self:proof(102)
                self.triggered,self.sampleTime=true,0.
            end
        elseif not m and self.triggered and self.sampleTime<1. then
            -- Measure the stroke and brake on the input clock, independent of
            -- how far the swimmer coasted before the shoal arrived.
            local before=self.sampleTime
            self.sampleTime=before+dt
            if before<.6 then c.z=1. end
            if before<.6 and self.sampleTime>=.6 then
                local speed=p.hull.linearVelocity.z
                assert(p.tow>1.6 and speed>6.5 and p.speed>5.)
                self.report(string.format("VH/RELAY stroke=%.2f",speed))
                self:proof(103)
            elseif self.sampleTime>=1. then
                local speed=p.hull.linearVelocity.length
                assert(p.tow==1 and board.surge==0 and speed<2.)
                self.report(string.format("VH/RELAY coast=%.2f",speed))
            end
        elseif t>wait then
            local x=self.revisit and -32.87 or -18.47
            if q.z<62.3 then dive(g,c,V(x,-9.15,62.99),dt)
            elseif q.z<80 then dive(g,c,V(x,-9.04,82.33),dt)
            elseif faults and not self.rounded then
                self.rounded=dive(g,c,V(-15.75,-10.28,98.73),dt)<1.23
            elseif q.z<96.32 then dive(g,c,V(self.revisit and -33.91 or -15.86,-9.63,98),dt)
            else dive(g,c,j.point,dt) end
            if g.duel.river and not g.duel.stem then
                if g.duel.slot~=2 then c.weapon=2 end
                c.aim=true
                if g.hero.carry.blocking then self:proof(219) end
            end
            if self.revisit then assert(p.tow==1) end
        end
    elseif n==11 then
        if t<.1 then
            for _,row in ipairs(board.paths) do
                for _,spark in ipairs(row) do assert(not spark.enabled) end
            end
        end
        for _,wheel in ipairs(g.network.impellers) do
            local d=p.root.worldPosition-wheel.worldPosition
            if abs(d.z)<.64 then
                assert(d.x*d.x+d.y*d.y<3.2^2,"Pilot missed the bore of "..wheel.name)
            end
        end
        if q.z>122 and q.z<124 then
            assert((p.tow>1.)==(self.revisit~=nil or g.signals.turbo>0))
            self:proof(25)
        end
        if m and not g.signals.lit.pump1 then self:shoot(g,c,dt,g.signals.byId.pump1,331)
        elseif m and q.z>111 and not g.keeps.seen.sea[6] then
            dive(g,c,V(-27.47,-12.34,116.3),dt)
        elseif m and q.z>114.2 and not g.signals.lit.pump2 then
            self:shoot(g,c,dt,g.signals.byId.pump2,332)
        elseif m and q.z>132 and not g.signals.lit.pump3 then
            self:shoot(g,c,dt,g.signals.byId.pump3,333)
        elseif m and t<wait then mouse(g,c,1,-1,dt)
        elseif q.z<151 then dive(g,c,V(-26,self.revisit and -9.35 or -11.41,156),dt)
        elseif not self.revisit and not self.floated then
            if board.supported and p.depth<6. then self:proof(26) end
            if board.supported and p.depth<1.51 then self.floated=true end
        else dive(g,c,V(-26,2,180),dt,self.revisit~=nil) end
        if q.z>152 and q.z<162 then self:proof(n) end
        if q.z>163.34 and q.z<164.34 then self:proof(59) end
        if not p.submerged and q.z>165.71 and q.z<166.86 then self:proof(60) end
    elseif n==12 then
        local pump=g.pressure
        if faults and pump.count==0 and (q-pump.valves[1].center).length<3.45 and not self.wrong then
            local b=g.signals
            if not self.wrongShot then
                self.wrongShot=b.flight.shots+1
            end
            if b.flight.shots<self.wrongShot then
                self:shoot(g,c,dt,b.byId["valve"..(4-pump.lead)],407)
            elseif b.flight.cooldown==0 then
                assert(b:countPair("valve")==0 and pump.pending==0)
                self.wrong=true
                self.report("VH/ORDER wrong lamp rejected")
            end
        elseif pump.count==3 then self:duel(g,c,dt)
        elseif m and q.z<180 and t<4 then
            steer(g,c,pump.valves[1].center,dt,4.)
        elseif m and t<wait+3 and not g.focus.studied[3] then
            focus(g,c,g.herd[3].bone.Hull.worldPosition,dt)
            if g.focus.study[3]>.57 then self:proof(67) end
        elseif pump.pending>0 then
            local index=pump.pending
            local expected=board.first==1 and {1,2,3} or {1,3,2}
            assert(index==expected[pump.count+1])
            local d=pump.valves[index].center-q
            mouse(g,c,heading(d),14,dt)
            if index==1 and d.length<7.4 then c.z=-1. end
            if g.sentries[3].winding<1.24 then self:proof(60+index) end
        elseif pump.count>0 and g.sentries[3].retreat>0 then
            if g.sentries[3].retreat<.81 then self:proof(72+pump.count) end
            if g.sentries[3].retreat<.15 then self:proof(63+pump.count) end
        elseif pump.count>0 then
            assert(not j.interactive)
            local side=pump:nextValve()
            if g.duel.slot~=2 then c.weapon=2 end
            local gap=steer(g,c,j.point,dt,18.,.91)
            if side==2 then
                c.aim=true
                if pump.plates[2][1].charge>.37 then self:proof(104) end
            elseif gap<1.59 and g.hero.carry.ready and g.hero.carry.motion.name=="Ready" then c.press=true end
            if side==3 and gap<6.4 then self:proof(105+pump.steps) end
        else
            local gap=steer(g,c,pump.valves[1].center,dt,5.,1.95)
            if gap<3.38 then
                c.z=0
                self:shoot(g,c,dt,g.signals:target(g),212+g.signals:countPair("valve"))
            end
            if gap>5. then self:proof(12) end
            if not self.revisit and gap>8.8 then c.boost=true end
            if p.speed>=5.4 and gap>7.5 and not self.triggered then c.crouch=true self.triggered=true end
        end
    elseif n==13 then
        assert(g.duel.cleared and not g.herd[3].defeated and not g.herd[3].wreck)
        assert(g.pressure.steps==3 and g.pressure.plates[2][1].charge==1)
        if t>1.2 then self:proof(13) end
        if self.revisit and not settings.bare and t>1.3 and t<4.15 then
            focus(g,c,g.herd[3].bone.Hull.worldPosition+V.UP*.77,dt)
            if t>2.75 then self:proof(68) end
        elseif t>max(wait,1.65) then
            if q.z<210 then steer(g,c,V(-20,2,213),dt,4)
            else steer(g,c,V(-26,2,216.32),dt,1.4,.62) end
            if j.interactive then c.use=true end
        end
    elseif n==14 then
        if t>.91 then self:proof(14) end
        if t>wait+.742 then
            steer(g,c,j.lift,dt,12,.36)
        end
    elseif n==15 then
        assert(not j.seed.enabled and j.lantern.enabled and (j.lantern.worldPosition-j.core-V.UP*1.04).length<.01)
        local camera=g.orbit.camera
        if settings.explore and g.homeward.overChannel and g.network.network>=2.3 and not self.cutAway then
            c.dx=-22
            self.cutAway=true
        elseif settings.explore and self.cutAway and g.network.network>2.58 then
            assert(not g.homeward.overChannel and g.homeward.steer)
        end
        if g.homeward.overChannel then
            assert(g.signals.ignited and g.network.count>0 and camera.node.position.y>8.,"Lost the channel on arrival")
            local boat=camera:WorldToScreenPoint(g.homeward.boats[1].worldPosition+V.UP*4.)
            if g.network.network<1.7 then
                assert(boat.x>.02 and boat.x<.98 and boat.y>.02 and boat.y<.98,"Ship out of frame")
            end
            if g.network.network>1. then self:proof(810) end
            if g.network.network>2.74 then self:proof(811) end
            if g.network.network>4.63 then self:proof(812) end
        else
            local chest=camera:WorldToScreenPoint(q+V.UP)
            assert(chest.x>.16 and chest.x<.84 and chest.y>.12 and chest.y<.87,"Passenger out of frame")
            assert(camera.node.position.y>q.y,"Camera under the lift")
        end
        if t>11.5 and t<13. and not self.revisit then assert(g.orbit.distance>9.) end
        if t>9.77 then self:proof(n) end
        if t>13.5 and not g.signals.ignited then
            -- The player's manual sword selection survives the lift.
            if g.duel.slot~=1 then c.weapon=1
            else self:shoot(g,c,dt,g.signals.byId.home,215) end
        end
        if g.signals.ignited and g.network.count>48 then self:proof(216) end
    elseif n==16 and t>wait+.4 then
        assert(self.uses==2 and self.floated and (m or not j.reply))
        assert(g.signals.required==8 and g.duel.cleared and g.duel.phase==4 and g.duel.stem)
        assert(g.duel.broken==3 and (g.duel.bowHits or 0)>=3 and (g.duel.swordHits or 0)>=3 and g.network.order[1]==g.signals.beacon)
        local world={}
        for _,i in ipairs(g.network.order) do
            assert(not world[i] and g.network.light[i].enabled and g.network.shafts[i].enabled)
            world[i]=true
        end
        assert(g.network.count==100 and g.signals.ignited and g.dial.received[3])
        local h=g.homeward
        if t>2.5 then self:proof(n) end
        if t>5.8 then self:proof(217) end
        if t>10.2 then self:proof(86) end
        if t>12.4 then self:proof(87) end
        if t>15.1 then self:proof(88) end
        if t>10. and t<17. then
            assert(h.filming and h.count==3 and h.boats[2].enabled and h.boats[3].enabled)
            assert((g.orbit.camera.node.position-h.boats[1].position).length<48.)
        end
        if t<18. then return c end
        assert(not h.filming and h.called and h.harbour and h.boats[1].position.x<20.)
        if not self.rested and not j.reply then
            -- The closing view has to hold the fleet, Xiaoman and the lit markers.
            local view=g.orbit.camera
            local function inside(at)
                local xy=view:WorldToScreenPoint(at)
                return xy.x>.04 and xy.x<.96 and xy.y>.04 and xy.y<.96
                    and (at-view.node.worldPosition):DotProduct(view.node.worldDirection)>0.
            end
            assert(h.resting and inside(q+V.UP),"Xiaoman is not in the closing view")
            for i=1,h.count do assert(inside(h.boats[i].worldPosition+V.UP*5.),"Boat "..i.." is not in the closing view") end
            local markers=0
            for _,lamp in ipairs(g.network.light) do if inside(lamp.worldPosition) then markers=markers+1 end end
            assert(markers>=10,"Only "..markers.." markers in the closing view")
            self.report("VH/REST boats="..h.count.." markers="..markers)
            self.rested=true
            self:proof(84)
        end
        if settings.explore and not self.explored then
            assert(self.backtrack and self.cutAway and self.wrongSail and self.furnaceVisited and self.touchedFlower and g.flowers.saved[5])
            assert(g.keeps.seen.memory[1] and g.focus.studied[1])
            self.explored=true
            self.report("VH/TRIAL mixed exploration verified")
        end
        if settings.melody then
            assert(g.song.completed==3 and self.pinTested and self.interrupted)
            if j.reply and t-j.reply>2.86 then
                self:proof(899)
                if t-j.reply<3.26 then
                    assert(not h.filming and g.song.tick==3)
                    for _,row in ipairs(g.song.ribbons) do
                        for _,node in ipairs(row) do assert(node.enabled) end
                    end
                end
            end
        end
        if m then
            if not j.reply then c.use=true return c end
            if t-j.reply<4.8 then
                if t-j.reply>1.55 and t-j.reply<1.81 then
                    for k,spark in ipairs(board.sparks) do assert(spark.enabled==(k>1)) end
                elseif t-j.reply>2.86 then
                    for _,spark in ipairs(board.sparks) do assert(not spark.enabled) end
                end
                if g.network.corona.brightness>240 then self:proof(116) end
                return c
            end
        end
        self:proof(89)
        if self.leaf==0 then
            self.report("VH/CONTROLS main="..self.uses.." autoLift=true")
            self.report("VH/SONG score="..g.song.completed)
        end
        if self.cap~="" and self.story and self.leaf<17 then
            -- The trace branch reopens all recovered entries at the final anchor
            -- with ordinary key edges. Do not charge photo review to timed runs.
            local s=assert(g.visor)
            if self.leaf==0 then
                c.menu=true
                self.leaf,self.changed=1,self.clock
            elseif self.clock-self.changed>.57 then
                local page=self.leaf
                if page<=15 then
                    assert(s.menu and g.suspended and not p.physics.updateEnabled)
                    self:proof(600+page)
                    if page==3 or page==8 or page==13 then c.z=1.
                    elseif page==15 then c.reset=true
                    else c.x=-1. end
                else
                    assert(not s.menu and p.physics.updateEnabled and j.up and g.flowers.count==5)
                    self.report("VH/LOGBOOK letters=3 flowers=5 controls=true recenter=true resumed=true")
                    self:proof(112)
                end
                self.leaf,self.changed=page+1,self.clock
            end
            return c
        end
        self.finished=j.key and j.coreReady and g.boarded and self.gallop and self.jumped and g.damage.opened
            and g.herd[3].damage==0 and not g.herd[3].defeated and g.herd[3].alert==-1
            and g.pressure.count==3 and g.pressure.wind==1 and g.network.count==100
            and board.received[1] and board.received[2] and board.received[3]
        for i,valve in ipairs(g.pressure.valves) do
            assert(valve.opened and valve.base.enabled and valve.indicator.enabled and valve.wheel.position.y>.46)
            assert(valve.badge and valve.badge.enabled and valve.badge.parent==g.herd[3].bone["Plate"..i])
        end
        for i,gift in ipairs(g.flowers.gift) do assert(gift.enabled==not not g.flowers.saved[i]) end
        if faults then
            assert(self.handback and self.returnSeen and self.kdDone)
            assert(self.missed and self.wrong and self.retried and self.desk and g.signals.optional==2)
            self.report("VH/FAULTS missed=true order=true rKeep=true kdGetUp=true defeatKeep=true bells=2")
        end
        if m then
            self.finished=self.finished and g.flowers.count==5 and g.focus.count==4
                and g.signals.optional==12 and g.keeps.count.light==8
                and g.keeps.count.sea==6 and g.keeps.count.memory==6
            for _,a in ipairs(require("Game.Journal").achievements) do
                assert(g.player.bonuses[a.key]==1.+a.percent/100)
            end
        end
        self.report(("VH/ARCHIVE main=%d optional=%d lights=%d sea=%d memory=%d"):format(
            g.signals.required,g.signals.optional,g.keeps.count.light,g.keeps.count.sea,g.keeps.count.memory))
        self.report("VH/FIELDNOTES flowers="..g.flowers.count.." records="..g.focus.count)
        self.report(string.format("VH/JOURNEY finished=%s gallop=%s jump=%s slide=%s valves=%d seconds=%.3f",
            tostring(self.finished),tostring(self.gallop),tostring(self.jumped),tostring(self.strike),g.pressure.count,self.clock))
        if self.finished and settings.harvest and m then Tour.checkHarvest(self,g,false) end
        if self.finished and settings.melody and settings.replay then
            assert(self.playedAgain)
            self.restartAt=self.clock
            c.menu=true
        else g.exiting=true end
    end
    if c.use then self.uses=self.uses+1 end
    assert(not c.scan and not (c.use and n==7))
    if t>(n==12 and 480. or m and 135. or 48.) or self.clock>(m and 915. or 630.) then
        self.report("VH/ROUTE_STALLED n="..n.." xyz="..q:ToString().." target="..j.point:ToString())
        g.exiting=true
    end
    return c
end
return T
