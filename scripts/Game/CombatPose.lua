-- Procedural skeletal overlays for rolls, knockdowns, footwork and landings.
-- Every pose is sampled on top of the fresh FSM/IK result of the frame and
-- fades to zero weight before release, so no posture leaks or hides a weapon.
-- Bone .rotation offsets use actor-local axes; twobone targets/poles/orientations
-- are world space, matching Pose:ik.
local V,Q=Vector3,Quaternion
local solve=require("Game.Links").solve
local R=require "Game.ParasolRig"
local min,max,abs,sin,cos,pi=math.min,math.max,math.abs,math.sin,math.cos,math.pi
local function clamp(x,a,b) return max(a,min(b,x)) end
local function smooth(x) x=clamp(x,0.,1.) return x*x*(3.-2.*x) end
local function window(u,a,b,c,d)
    return smooth((u-a)/(b-a))*(1.-smooth((u-c)/(d-c)))
end

local legs={{"ThighL","ShinL","AnkleL"},{"ThighR","ShinR","AnkleR"}}
local arms={{"ArmL","ForeL","HandL"},{"ArmR","ForeR","HandR"}}

local function twobone(h,keys,target,pole,orientation,basis)
    local a,b,c=h.bones[keys[1]],h.bones[keys[2]],h.bones[keys[3]]
    local back=basis:Inverse()
    local aim=back*(target-a.worldPosition)
    if aim.lengthSquared<.000001 then aim=V(0.,-.1,0.) end
    local pl=back*pole
    if pl.lengthSquared<.000001 then pl=V(0.,0.,1.) end
    local upper,lower=solve(b.position,c.position,aim,pl)
    a.worldRotation=basis*upper
    b.rotation=lower
    c.worldRotation=orientation
end

local function groundAt(h,p)
    local y=h:support(p)
    return y or h.actor.worldPosition.y
end

-- Capture solved limbs before moving the pelvis so the leg solver can bend
-- knees to keep support feet on their floor contact.
local function snapshot(h)
    local b=h.bones
    return {
        al=b.AnkleL.worldPosition,ar=b.AnkleR.worldPosition,
        ql=b.AnkleL.worldRotation,qr=b.AnkleR.worldRotation,
        hl=b.HandL.worldPosition,hr=b.HandR.worldPosition,
        wl=b.HandL.worldRotation,wr=b.HandR.worldRotation,
    }
end

-- Shared low collapse pose used by knockdown (fade in) and get-up (fade out)
-- so the hand-off between the two phases is continuous.
local function collapsePose(h,w,fx,fz,extraDrop,snap)
    local b,rot,root=h.bones,h.actor.worldRotation,h.actor.worldPosition
    local localF=V(fx,0.,fz)
    if localF.lengthSquared<.01 then localF=V(0.,0.,-1.) end
    localF=localF:Normalized()
    if w<=.0001 then return end
    local pitchLocal=V.UP:CrossProduct(localF):Normalized() -- local axis to lean along localF
    local fallW=(rot*localF):Normalized()
    local sideWorld=(rot*pitchLocal):Normalized()

    b.Pelvis.position=b.Pelvis.position+localF*(.14*w)+V(0.,-(.58+extraDrop)*w,0.)
    local tilt=34.*w
    b.Spine.rotation=Q(tilt*.40,pitchLocal)*Q(-8.*w,localF)*b.Spine.rotation
    b.Ribs.rotation=Q(tilt*.34,pitchLocal)*Q(-6.*w,localF)*b.Ribs.rotation
    b.Chest.rotation=Q(tilt*.26,pitchLocal)*Q(-5.*w,localF)*b.Chest.rotation
    b.Neck.rotation=Q(5.*w,pitchLocal)*b.Neck.rotation
    b.Head.rotation=Q(7.*w,pitchLocal)*b.Head.rotation

    -- Lead leg extended along the fall, trailing leg bent with knee lifted.
    local footA=root+fallW*.48-sideWorld*.18
    local footB=root+fallW*.16+sideWorld*.26
    local ta=V(footA.x,groundAt(h,footA)+.108,footA.z)
    local tb=V(footB.x,groundAt(h,footB)+.112,footB.z)
    twobone(h,legs[1],snap.al:Lerp(ta,w),(fallW*.35+V(0.,.85,0.)-sideWorld*.45):Normalized(),snap.ql,rot)
    twobone(h,legs[2],snap.ar:Lerp(tb,w),(sideWorld*.65+V(0.,.8,0.)+fallW*.2):Normalized(),snap.qr,rot)

    -- Bracing hand near the floor, other forearm drawn across the ribs.
    local handA=root+fallW*.26-sideWorld*.34
    local taH=V(handA.x,groundAt(h,handA)+.15,handA.z)
    local chest=b.Chest.worldPosition
    local tbH=chest+fallW*.18+sideWorld*.10-V(0.,.12,0.)
    twobone(h,arms[1],snap.hl:Lerp(taH,w),(-sideWorld*.85+V(0.,.5,0.)+fallW*.2):Normalized(),snap.wl,rot)
    twobone(h,arms[2],snap.hr:Lerp(tbH,w),(sideWorld*.8+V(0.,.25,0.)-fallW*.2):Normalized(),snap.wr,rot)
end

local function applyRoll(h,dt,cm,r)
    local b,rot,root=h.bones,h.actor.worldRotation,h.actor.worldPosition
    local u=clamp((r.age or 0.)/(r.duration or .60),0.,1.)
    local snap=snapshot(h)
    local rollRot=Q(r.yaw or 0.,V.UP)
    local dirW=rollRot*V.FORWARD
    local rightW=rollRot*V.RIGHT
    local localDir=(rot:Inverse()*dirW)
    if localDir.lengthSquared<.0001 then localDir=V(0.,0.,1.) else localDir=localDir:Normalized() end
    local fwdLocal=V(localDir.x,0.,localDir.z)
    if fwdLocal.lengthSquared<.0025 then fwdLocal=V(0.,0.,1.) end
    fwdLocal=fwdLocal:Normalized()
    local pitchLocal=V.UP:CrossProduct(fwdLocal):Normalized() -- local right axis of the roll line
    local lead=localDir.x>=.18 and 1. or -1. -- roll over the leading side shoulder

    local tilt=52.*window(u,0.,.18,.44,.93)+7.*window(u,0.,.08,.55,.86)
    local sideRoll=38.*window(u,.03,.20,.46,.88)*lead
    local drop=.46*window(u,0.,.16,.52,.90)
    local fwdShift=.11*window(u,.04,.24,.52,.92)
    local sideShift=.055*window(u,.06,.22,.48,.88)*lead

    b.Pelvis.position=b.Pelvis.position+fwdLocal*fwdShift+pitchLocal*sideShift+V(0.,-drop,0.)
    b.Spine.rotation=Q(tilt*.38,pitchLocal)*Q(sideRoll*.34,fwdLocal)*b.Spine.rotation
    b.Ribs.rotation=Q(tilt*.34,pitchLocal)*Q(sideRoll*.33,fwdLocal)*b.Ribs.rotation
    b.Chest.rotation=Q(tilt*.28,pitchLocal)*Q(sideRoll*.33,fwdLocal)*b.Chest.rotation
    b.Neck.rotation=Q(tilt*.14-8.*window(u,.05,.2,.5,.88),pitchLocal)*b.Neck.rotation
    b.Head.rotation=Q(-tilt*.06,pitchLocal)*Q(-10.*lead*window(u,.06,.24,.48,.88),V.UP)*b.Head.rotation

    local hip=b.Pelvis.worldPosition
    local tuckLeg=window(u,.07,.23,.50,.89)
    local legW=window(u,0.,.12,.80,.98)
    -- Opposite-side boot swings through to plant first, then lead boot lands.
    for i=1,2 do
        local side=i==1 and -1. or 1.
        local leadFoot=(side==-lead) and 1. or 0.
        local stanceZ=leadFoot==1 and .19 or -.09
        local base=root+rollRot*V(side*.14,0.,stanceZ)
        local gy=groundAt(h,base)
        local planted=V(base.x,gy+.107,base.z)
        local tucked=hip+dirW*(.23-.03*leadFoot)+rightW*(side*.13)+V(0.,-.09+.05*leadFoot,0.)
        local target=planted:Lerp(tucked,tuckLeg)
        local cur=i==1 and snap.al or snap.ar
        local q=i==1 and snap.ql or snap.qr
        local pole=(dirW*.92+rightW*(side*.32)+V(0.,.38*tuckLeg,0.)):Normalized()
        twobone(h,legs[i],cur:Lerp(target,legW),pole,q,rot)
    end

    local chest=b.Chest.worldPosition
    for i=1,2 do
        local s=i==1 and -1. or 1.
        local target
        if s==lead then
            target=chest+dirW*.16-rightW*(lead*.05)+V(0.,.01,0.)
        else
            target=hip+dirW*.19+rightW*(s*.21)+V(0.,.11,0.)
        end
        local armW=window(u,0.,.13,.62,.94)
        local cur=i==1 and snap.hl or snap.hr
        local q=i==1 and snap.wl or snap.wr
        local pole=(rightW*(s*.85)-dirW*.32+V(0.,-.52,0.)):Normalized()
        twobone(h,arms[i],cur:Lerp(target,armW),pole,q,rot)
    end
    b.SashL0.rotation=Q(14.*tuckLeg,V.RIGHT)*b.SashL0.rotation
    b.SashR0.rotation=Q(14.*tuckLeg,V.RIGHT)*b.SashR0.rotation
    h.combatOverride={mode="roll",skipWeapon=true}
end

local function applyCollapse(h,dt,cm)
    local kd=cm.knockdown or 0.
    local snap=snapshot(h)
    if kd>0. then
        local w=smooth((.72-kd)/.18)
        collapsePose(h,w,cm.knockX or 0.,cm.knockZ or -1.,0.,snap)
    else
        local dur=cm.getUpDuration or .42
        local gu=clamp(1.-(cm.getUp or 0.)/dur,0.,1.)
        local w=1.-smooth(gu)
        collapsePose(h,w,cm.knockX or 0.,cm.knockZ or -1.,-.07*sin(pi*gu),snap)
    end
    h.combatOverride={mode=kd>0. and "knockdown" or "getup",skipWeapon=true}
end

-- Directional combat footwork: feet swing along the real travel vector while
-- knees stay aligned with the toes. Only blends in for lateral/back movement.
local function applyGait(h,dt,cm)
    local b,rot,root=h.bones,h.actor.worldRotation,h.actor.worldPosition
    local mx,mz=cm.moveLocalX or 0.,cm.moveLocalZ or 0.
    local speedNorm=clamp((cm.speed or 0.)/3.2,0.,1.)
    local gate=clamp(((cm.speed or 0.)-.30)/.8,0.,1.)
    local lateral=clamp((abs(mx)*.95+max(0.,-mz)*1.2-.18)/.45,0.,1.)*gate
    h.combatGaitPhase=((h.combatGaitPhase or 0.)+dt*(2.4+4.6*speedNorm))%1.

    if lateral>.01 then
        local snap=snapshot(h)
        local mLocal=V(mx,0.,mz)
        if mLocal.lengthSquared<.001 then mLocal=V(0.,0.,1.) end
        mLocal=mLocal:Normalized()
        local moveW=(rot*mLocal):Normalized()
        for i=1,2 do
            local side=i==1 and -1. or 1.
            local phi=2.*pi*(h.combatGaitPhase+(i==2 and .5 or 0.))
            local along=-cos(phi)
            local lift=max(0.,sin(phi))*(.052+.035*speedNorm)
            local strideA=(.17+.06*speedNorm)*speedNorm+.035
            local base=root+rot*V(side*.12,0.,0.)+moveW*(strideA*along)
            local target=V(base.x,groundAt(h,base)+.106+lift,base.z)
            local cur=i==1 and snap.al or snap.ar
            local q=i==1 and snap.ql or snap.qr
            local pole=rot*V(side*.28,0.,1.)
            twobone(h,legs[i],cur:Lerp(target,lateral),pole,q,rot)
        end
        b.Pelvis.position=b.Pelvis.position+V(mx*.022*lateral,-.026*lateral,0.)
        local leanQ=Q(5.5*speedNorm*lateral,V.UP:CrossProduct(mLocal):Normalized())
        b.Spine.rotation=leanQ*b.Spine.rotation
        b.Ribs.rotation=leanQ*b.Ribs.rotation
        b.Chest.rotation=leanQ*b.Chest.rotation
    end

    local sw=(cm.stopTime or 0.)/.28*(cm.stopPower or 0.)
    local pw=smooth((cm.pivotTime or 0.)/.32)
    if sw>.001 then
        b.Pelvis.position=b.Pelvis.position+V(0.,-.042*sw,0.)
        b.Spine.rotation=Q(8.*sw,V.RIGHT)*b.Spine.rotation
    end
    if pw>.001 then
        local yaw=14.*(cm.pivotDir or 1.)*pw
        b.Spine.rotation=Q(0.,yaw,0.)*b.Spine.rotation
        b.Ribs.rotation=Q(0.,yaw*.6,0.)*b.Ribs.rotation
    end
end

local function applyStagger(h,cm)
    local b=h.bones
    local w=smooth(clamp((cm.stagger or 0.)/.30,0.,1.))
    if w<=.001 then return end
    local kLocal=V(cm.knockX or 0.,0.,cm.knockZ or -1.)
    if kLocal.lengthSquared<.01 then kLocal=V(0.,0.,-1.) end
    kLocal=kLocal:Normalized()
    local axis=V.UP:CrossProduct(kLocal):Normalized()
    b.Pelvis.position=b.Pelvis.position+kLocal*(.05*w)+V(0.,-.028*w,0.)
    b.Spine.rotation=Q(12.*w,axis)*b.Spine.rotation
    b.Chest.rotation=Q(8.*w,axis)*b.Chest.rotation
    b.Head.rotation=Q(-7.*w,axis)*b.Head.rotation
end

local function applyPlunge(h,cm)
    local b,rot=h.bones,h.actor.worldRotation
    local snap=snapshot(h)
    if cm.motion=="Plunge" then
        local airW=not h.touching and smooth((cm.air or 0.)/.08) or .35
        for i=1,2 do
            local side=i==1 and -1. or 1.
            local cur=i==1 and snap.al or snap.ar
            local q=i==1 and snap.ql or snap.qr
            local target=cur+rot*V(side*.03,.10*airW,.10*airW)
            twobone(h,legs[i],target,rot*V(side*.22,.15,1.),q,rot)
        end
        if not h.touching then
            b.Spine.rotation=Q(10.,V.RIGHT)*b.Spine.rotation
            b.Ribs.rotation=Q(6.,V.RIGHT)*b.Ribs.rotation
        end
    end
    local lp=cm.landPulse or 0.
    if lp>0. and cm.onGround then
        local w=smooth(lp/.28)
        b.Pelvis.position=b.Pelvis.position+V(0.,-.055*w,0.)
        b.Spine.rotation=Q(9.*w,V.RIGHT)*b.Spine.rotation
        b.Chest.rotation=Q(5.*w,V.RIGHT)*b.Chest.rotation
        twobone(h,legs[1],snap.al,rot*V(-.2,0.,1.),snap.ql,rot)
        twobone(h,legs[2],snap.ar,rot*V(.2,0.,1.),snap.qr,rot)
    end
end

local function applyAirborne(h,cm)
    local b,rot=h.bones,h.actor.worldRotation
    local air=cm.air or 0.
    local w=smooth(air/.10)*.65
    if w<=.001 then return end
    local snap=snapshot(h)
    local reach=air>.28 and -.035 or .055
    local fwd=air>.28 and .02 or .07
    for i=1,2 do
        local cur=i==1 and snap.al or snap.ar
        local q=i==1 and snap.ql or snap.qr
        twobone(h,legs[i],cur+rot*V(0.,reach*w,fwd*w),rot*V(i==1 and -.2 or .2,0.,1.),q,rot)
    end
end

local function applyGuardImpact(h,cm)
    local b=h.bones
    local w=(1.-smooth((cm.motionAge or 0.)/.22))*(cm.quickBlock and 1.15 or .85)
    if w<=.001 then return end
    b.Pelvis.position=b.Pelvis.position+V(0.,-.022*w,-.018*w)
    b.Spine.rotation=Q(-5.5*w,V.RIGHT)*b.Spine.rotation
    b.Chest.rotation=Q(-3.*w,V.RIGHT)*b.Chest.rotation
end

function M.apply(h,dt)
    h.combatOverride=nil
    local cm=h.combatMove
    if not cm or cm.dead or not cm.enabled then return end
    dt=max(0.,dt or 0.)
    if cm.roll then applyRoll(h,dt,cm,cm.roll) return end
    if (cm.knockdown or 0.)>0. or (cm.getUp or 0.)>0. then applyCollapse(h,dt,cm) return end
    if h.state=="Ground" and (cm.fighting or cm.guard or cm.aiming) then applyGait(h,dt,cm) end
    if (cm.stagger or 0.)>.02 then applyStagger(h,cm) end
    if cm.motion=="Plunge" or (cm.landPulse or 0.)>0. then applyPlunge(h,cm) end
    if h.state=="Leap" and cm.motion~="Plunge" then applyAirborne(h,cm) end
    if cm.motion=="Block" then applyGuardImpact(h,cm) end
end

-- Keep sword and canopy on the posed hands during full-body overrides. Uses
-- the last normal grip basis recorded by ParasolMotion:apply.
function M.weapon(h,carry,m)
    local actor,b=h.actor,h.bones
    local wp=carry.weapon
    local rel=m and m.gripRel
    local right=b.GripR.worldPosition
    local swordQ=rel and (b.HandR.worldRotation*rel.swordInHand) or (actor.worldRotation*Q(0.,90.,0.))
    local dir=(swordQ*V.FORWARD):Normalized()
    local outward=(actor.worldDirection*.75+V.UP*.15):Normalized()
    if dir:DotProduct(outward)<.18 then dir=(dir*.45+outward*.55):Normalized() end
    local plateQ=rel and (b.HandL.worldRotation*rel.plateInHand) or actor.worldRotation
    local pd=(plateQ*V.FORWARD):Normalized()
    if pd:DotProduct(actor.worldDirection)<.15 then
        local targetDir=(pd*.45+actor.worldDirection*.55):Normalized()
        plateQ=Q(pd,targetDir)*plateQ
    end
    wp:draw(right,dir,b.GripL.worldPosition,plateQ,(rel and rel.withdraw) or R.withdraw,true,(rel and rel.socket) or R.support)
    wp:fold((rel and rel.open) or 1.,0.,0.,(m and m.clock) or h.elapsed)
    wp:wake(0.,0.,false,(m and m.clock) or h.elapsed)
end

return M
