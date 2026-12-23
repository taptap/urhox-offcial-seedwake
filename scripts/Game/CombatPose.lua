-- Procedural skeletal overlays for rolls, knockdowns, footwork and landings.
-- Every pose is sampled on top of the fresh FSM/IK result of the frame and
-- fades to zero weight before release, so no posture leaks or hides a weapon.
-- Bone .rotation offsets use actor-local axes; twobone targets/poles/orientations
-- are world space, matching Pose:ik.
local V,Q=Vector3,Quaternion
local solve=require("Game.Links").solve
local sole=require("Game.Petal").sole
local R=require "Game.ParasolRig"
local min,max,abs,sin,cos,pi=math.min,math.max,math.abs,math.sin,math.cos,math.pi
local function clamp(x,a,b) return max(a,min(b,x)) end
local function smooth(x) x=clamp(x,0.,1.) return x*x*(3.-2.*x) end
local function window(u,a,b,c,d)
    return smooth((u-a)/(b-a))*(1.-smooth((u-c)/(d-c)))
end

local M={}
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

-- Body pitch angle (0..360 deg around roll right axis) and pelvis height above
-- ground (m) sampled as smooth keyframes for a continuous shoulder-over roll.
local rollPitchKeys={{0,0},{.09,28},{.19,82},{.30,142},{.40,192},{.51,252},{.63,312},{.78,360},{1.,360}}
-- Let the shoulder clearance carry the inverted hips, then settle onto the
-- back before pushing up in one arc. A second apex here looks like a jump.
local rollHipKeys={{0,.91},{.12,.56},{.20,.46},{.30,.64},{.40,.50},{.51,.29},{.60,.31},{.90,.91},{1.,.91}}
local function evalKeys(keys,u)
    if u<=keys[1][1] then return keys[1][2] end
    for i=2,#keys do
        local a,b=keys[i-1],keys[i]
        if u<=b[1] then return a[2]+(b[2]-a[2])*smooth((u-a[1])/(b[1]-a[1])) end
    end
    return keys[#keys][2]
end

local function applyRoll(h,dt,cm,r)
    local b=h.bones
    local basePos,baseActorRot=h.actor.worldPosition,h.actor.worldRotation
    local basePelvisPos=b.Pelvis.position
    local baseAnk={b.AnkleL.worldPosition,b.AnkleR.worldPosition}
    local baseAnkQ={b.AnkleL.worldRotation,b.AnkleR.worldRotation}
    local baseHandQ={b.HandL.worldRotation,b.HandR.worldRotation}
    local u=clamp((r.age or 0.)/(r.duration or .60),0.,1.)
    -- Lead shoulder and roll bearing are locked at roll start (never flip mid-turn).
    local lead=r.lead==1 and 1. or -1.
    local startYaw=r.startYaw or r.yaw or 0.
    local yaw=r.yaw or startYaw
    local bodyYaw=startYaw+((yaw-startYaw+180)%360-180)*smooth(u/.14)
    local qYaw=Q(bodyYaw,V.UP)
    local fwd=qYaw*V.FORWARD
    local rightW=qYaw*V.RIGHT

    local theta=evalKeys(rollPitchKeys,u)
    local sideAng=16.*lead*sin(pi*u) -- diagonal shoulder lead, zero at entry and exit
    local qBody=qYaw*Q(sideAng,V.FORWARD)*Q(theta,V.RIGHT)
    local env=smooth(u/.05)*(1.-smooth((u-.78)/.22))

    -- All subsequent probes must share this frame's unrotated foot level.
    -- The visual origin rises above the hips while the body is inverted.
    local footY=basePos.y
    local gy=h:support(basePos,footY)
    local sideWin=window(u,.08,.22,.48,.86)
    local hipTarget=V(basePos.x,gy+evalKeys(rollHipKeys,u),basePos.z)+rightW*(lead*.09*sideWin)
    local rollActorPos=hipTarget-qBody*basePelvisPos
    -- Rotate the visual skeleton around its tucked body path; physics root and
    -- camera stay untouched and Pilot resets actor transform every frame.
    h.actor:SetWorldTransform(basePos:Lerp(rollActorPos,env),baseActorRot:Slerp(qBody,env))

    -- Knee-to-chest curl and chin tuck in the rotated body frame.
    local curl=window(u,0.,.12,.60,.92)
    b.Spine.rotation=Q(18.*curl,V.RIGHT)*b.Spine.rotation
    b.Ribs.rotation=Q(16.*curl,V.RIGHT)*b.Ribs.rotation
    b.Chest.rotation=Q(12.*curl,V.RIGHT)*b.Chest.rotation
    b.Neck.rotation=Q(26.*curl,V.RIGHT)*b.Neck.rotation
    b.Head.rotation=Q(12.*curl,V.RIGHT)*b.Head.rotation

    -- Clearance guard: tucking head and shoulders skim low without entering floor.
    local wClear=window(u,0.,.08,.62,.90)
    if wClear>.001 then
        local lift=0.
        local hp=b.Head.worldPosition
        lift=max(lift,(h:support(hp,footY)+.17-hp.y)*wClear)
        for _,key in ipairs({"ArmL","ArmR"}) do
            local sp=b[key].worldPosition
            lift=max(lift,(h:support(sp,footY)+.22-sp.y)*wClear)
        end
        if lift>.0001 then
            h.actor:SetWorldTransform(h.actor.worldPosition+V(0,lift,0),h.actor.worldRotation)
        end
    end

    local hipW=b.Pelvis.worldPosition
    local rotA=h.actor.worldRotation
    local tuckLeg=window(u,.05,.20,.54,.74)
    local legW=window(u,0.,.10,.78,.99)*(1.-.45*(r.runOut or 0.))
    local bootRoll=window(u,.17,.29,.62,.78)
    for i=1,2 do
        local side=i==1 and -1. or 1.
        local leadFoot=(side==-lead) and 1. or 0.
        local plantZ=leadFoot==1 and .20 or -.06
        local base=basePos+qYaw*V(side*.14,0.,plantZ)
        local planted=V(base.x,gy+.108,base.z)
        local tucked=hipW+rotA*V(side*.13,-.26+.04*leadFoot,.26)
        -- Blend from the solved ankle before rotating the visual root. Keep
        -- the boot planted until toe-off and test its hull in the slope frame.
        local target=baseAnk[i]:Lerp(planted:Lerp(tucked,tuckLeg),legW)
        local pole=(rotA*V(side*.34,-.28,1.)):Normalized()
        local localBoot=baseActorRot:Inverse()*baseAnkQ[i]
        local orient=baseAnkQ[i]:Slerp(rotA*localBoot,bootRoll)
        local floor,n=h:support(target,footY)
        target.y=target.y+(floor-gy)*(1.-tuckLeg)*legW
        if target.y<floor+.25 then
            local ball=b[i==1 and "ToeL" or "ToeR"]
            local a=Q(n,V.UP)*orient
            local clearance=.0024-sole(a,a*ball.rotation,ball,side)
            target.y=max(target.y,floor+clearance/max(.72,n.y))
        end
        twobone(h,legs[i],target,pole,orient,rotA)
    end

    -- Front hand on the leading-shoulder side plants on the floor before the
    -- shoulder/back rolls over; both arms tuck against the torso mid-inversion.
    local supportIdx=lead>0 and 2 or 1
    local supportW=window(u,.06,.125,.22,.285)
    local armW=window(u,0.,.10,.64,.94)
    for i=1,2 do
        local s=i==1 and -1. or 1.
        local target=hipW+rotA*V(s*.12,.22,.24)
        local pole=(rotA*V(s*.85,-.15,.35)):Normalized()
        if i==supportIdx and supportW>.001 then
            local shW=b[i==1 and "ArmL" or "ArmR"].worldPosition
            local sb=V(shW.x,0.,shW.z)+fwd*.07
            local groundP=V(sb.x,h:support(sb,footY)+.075,sb.z)
            target=target:Lerp(groundP,supportW)
            pole=(-rightW*(s*.85)-fwd*.25+V(0.,-.15,0.)):Normalized()
        end
        local curHand=b[i==1 and "HandL" or "HandR"].worldPosition
        local localHand=baseActorRot:Inverse()*baseHandQ[i]
        local handBlend=smooth((u-.60)/.30)
        local handOrient=(rotA*localHand):Slerp(baseHandQ[i],handBlend)
        twobone(h,arms[i],curHand:Lerp(target,armW),pole,handOrient,rotA)
    end
    b.SashL0.rotation=Q(14.*curl,V.RIGHT)*b.SashL0.rotation
    b.SashR0.rotation=Q(14.*curl,V.RIGHT)*b.SashR0.rotation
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
    local lateral=(cm.fighting or cm.aiming) and clamp((abs(mx)*.95+max(0.,-mz)*1.2-.18)/.45,0.,1.)*gate or 0.
    -- Full L+R cycle frequency from travel speed (max ~1.8 cycles/s = ~3.6 steps/s).
    local vEff=clamp(cm.speed or 0.,0.,3.4)
    local freq=clamp(.60+.36*vEff,.60,1.82)
    h.combatGaitPhase=((h.combatGaitPhase or 0.)+dt*freq)%1.

    local braking=1.-(cm.stopTime or 0.)/.28
    local sw=window(braking,0.,.21,.29,1.)*(cm.stopPower or 0.)
    local curL,curR=b.AnkleL.worldPosition,b.AnkleR.worldPosition
    local qL,qR=b.AnkleL.worldRotation,b.AnkleR.worldRotation
    if lateral>.01 then
        local mLocal=V(mx,0.,mz)
        if mLocal.lengthSquared<.001 then mLocal=V(0.,0.,1.) end
        mLocal=mLocal:Normalized()
        local moveW=(rot*mLocal):Normalized()
        local strideA=min(.22,max(.08,vEff/(4.*freq)*.72))
        b.Pelvis.position=b.Pelvis.position+V(mx*.022*lateral,-.026*lateral-.042*sw,0.)
        local leanQ=Q(5.5*speedNorm*lateral,V.UP:CrossProduct(mLocal):Normalized())
        b.Spine.rotation=leanQ*b.Spine.rotation
        b.Ribs.rotation=leanQ*b.Ribs.rotation
        b.Chest.rotation=leanQ*b.Chest.rotation
        for i=1,2 do
            local side=i==1 and -1. or 1.
            local phi=2.*pi*(h.combatGaitPhase+(i==2 and .5 or 0.))
            local along=-cos(phi)
            local lift=max(0.,sin(phi))*(.048+.024*speedNorm)
            local base=root+rot*V(side*.12,0.,0.)+moveW*(strideA*along)
            local target=V(base.x,groundAt(h,base)+.106+lift,base.z)
            local cur=i==1 and curL or curR
            local q=i==1 and qL or qR
            local pole=rot*V(side*.28,0.,1.)
            twobone(h,legs[i],cur:Lerp(target,lateral),pole,q,rot)
        end
    else
        if sw>.001 then
            b.Pelvis.position=b.Pelvis.position+V(0.,-.039*sw,-.027*sw)
            b.Spine.rotation=Q(7.*sw,V.RIGHT)*b.Spine.rotation
            twobone(h,legs[1],curL,rot*V(-.25,0.,1.),qL,rot)
            twobone(h,legs[2],curR,rot*V(.25,0.,1.),qR,rot)
        end
    end

    local pw=window(1.-(cm.pivotTime or 0.)/.32,0.,.23,.31,1.)*cm.pivotPower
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
    if h.state=="Ground" and (cm.fighting or cm.aiming or cm.stopTime>0. or cm.pivotTime>0.) then
        applyGait(h,dt,cm)
    end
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
    -- U:draw takes world-space Vector3 palms and Quaternion orientations for
    -- both dir and plate (same types as ParasolMotion's w:draw call).
    local right=b.GripR.worldPosition
    local swordQ=rel and (b.HandR.worldRotation*rel.swordInHand) or (actor.worldRotation*Q(0.,90.,0.))
    local dir=(swordQ*V.FORWARD):Normalized()
    local outward=(actor.worldDirection*.75+V.UP*.15):Normalized()
    if dir:DotProduct(outward)<.18 then
        local newDir=(dir*.45+outward*.55):Normalized()
        swordQ=Q(dir,newDir)*swordQ -- turn orientation to new bearing, keep blade roll/twist
    end
    local plateQ=rel and (b.HandL.worldRotation*rel.plateInHand) or actor.worldRotation
    local pd=(plateQ*V.FORWARD):Normalized()
    if pd:DotProduct(actor.worldDirection)<.15 then
        local targetDir=(pd*.45+actor.worldDirection*.55):Normalized()
        plateQ=Q(pd,targetDir)*plateQ
    end
    wp:draw(right,swordQ,b.GripL.worldPosition,plateQ,(rel and rel.withdraw) or R.withdraw,true,(rel and rel.socket) or R.support)
    wp:fold((rel and rel.open) or 1.,0.,0.,(m and m.clock) or h.elapsed)
    wp:wake(0.,0.,false,(m and m.clock) or h.elapsed)
end

return M
