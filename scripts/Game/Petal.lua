-- Campaign presentation. The controller remains authoritative for all travel.
local V,Q=Vector3,Quaternion
local M={}
local min,max,abs=math.min,math.max,math.abs

-- The two sprint strikes in NoSword are not half a period apart.
local function phaseOf(h,i)
    local clip=h.fsm:GetCurrentState(0)
    local peak=i==1 and (clip=="Sprint" and .332 or .25) or .75
    return (h.fsm:GetNormalizedTime(0)-peak+.5)%1.-.5,clip
end

function M.plant(h,i,pos)
    local t,clip=phaseOf(h,i)
    local fast=clip=="Sprint"
    local walk=clip=="Ground"
    local rot=h.actor.worldRotation
    local foot=rot:Inverse()*(pos-h.actor.worldPosition)
    local span=fast and .046 or walk and .213 or .085
    local fade=fast and .13 or walk and .085 or .094
    local u=min(1.,max(0.,(span+fade-abs(t))/fade))
    local speed=fast and 7.61 or walk and 1.7 or 4.29
    local length=speed*(fast and .833333 or walk and 1.033333 or .6)
    -- Ease off the line towards the swing apex without reversing the
    -- boot under the body on the faster left-to-right transfer.
    local travel=abs(t)*length
    if fast and abs(t)>span then
        local extra=t<0 and .111 or .245
        travel=span*length+extra*(1.-math.exp(-(travel-span*length)/extra))
    end
    local z=(walk and .008 or fast and .014 or -.012)+(t<0 and travel or -travel)
    local blend=min(1.,max(0.,1.-abs(h.speed-speed)/(.58*speed)))
    local weight=u*u*(3.-2.*u)*blend*h.replant
    pos=pos+rot*V(0,0,(z-foot.z)*weight)
    return pos
end

-- Follow the same material points across frames. Weight by the lower
-- hull so the support can roll from heel to ball to tip. All offsets are
-- relative to this ankle; locking its centre would drag a rotating toe.
local function pads(i,a,q,ball)
    local s=i==1 and -1 or 1
    local toe=a*ball.position
    return {a*V(.002*s,-.103,-.035),
            (a*V(.016*s,-.106,.124))*.30+(toe+q*V(-.003*s,-.045,.024))*.70,
            toe+q*V(.003*s,-.044,.060)}
end

function M.contact(h,i,pos,lift,a,q,ball)
    local at=h.anchors[i]
    -- Keep a first footprint when the idle pair faces the opposite
    -- phase of the stride. Carry the free limb through a short arc.
    local launch=h.launch
    if launch and h.replant>=1. then
        local loaded=launch.support==i
        local dt=h.elapsed-launch.start
        local delay=loaded and (launch.stop and .087 or .062) or 0.
        local u=min(1.,max(0.,(dt-delay)/(loaded and .135 or .154)))
        if u<1. and (launch[i]-pos).length<1.4 then
            local alpha=u*u*(3.-2.*u)
            local p=launch[i]:Lerp(pos,alpha)
            local rise=math.sin(math.pi*u)*min(.046,(launch[i]-pos).length*.13)
            h.anchors[i]=nil
            -- An ankle can be high while its pitched toe is on deck.
            -- Use the outgoing sole height and finish any airborne landing
            -- within the first two ticks, independent of the horizontal arc.
            local residual=launch.clearance[i]*max(0.,1.-dt/.034)
            return V(p.x,pos.y,p.z),lift*alpha+rise+residual
        end
    end
    if h.replant<1. or lift>.058 or not h.striding then
        h.anchors[i]=nil
        return pos,lift
    end
    local pad=pads(i,a,q,ball)
    if not at then
        if lift>.006 or (h.speed<.08 and abs(h.turn)<.025) then return pos,lift end
        at={p=pos,pads=pad,forward=h.actor.worldDirection,rot=h.actor.worldRotation}
        h.anchors[i]=at
    end
    -- Carry a short swivel in the hip, not the sole. Release before the
    -- shin would have to twist beyond the first part of the pivot.
    local yaw=1.-at.forward:DotProduct(h.actor.worldDirection)
    local correction=at.rot*h.actor.worldRotation:Inverse()
    if yaw<.28 then pad=pads(i,correction*a,correction*q,ball) end
    local low=min(pad[1].y,pad[2].y,pad[3].y)
    local delta,weight=V.ZERO,0.
    for j=1,3 do
        local w=max(0.,1.-(pad[j].y-low)/.009)
        delta=delta+(at.pads[j]-pad[j])*w
        weight=weight+w
    end
    at.p=at.p+delta/weight
    at.pads=pad
    local shift=V(at.p.x-pos.x,0.,at.p.z-pos.z)
    -- Unload a turning foot before the reach limit. Let the other
    -- boot take the next plant instead of twisting both knees in place.
    local release=min(1.,max(0.,(shift.length-.132)/.115,(yaw-.047)/.21))
    lift=max(lift,.057*release)
    if lift>.006 then at.off=at.off or h.elapsed end
    local u=min(1.,max(0.,(lift-.006)/.051,at.off and (h.elapsed-at.off)/.098 or 0.))
    if u>=1. then h.anchors[i]=nil;return pos,lift end
    local w=1.-u*u*(3.-2.*u)
    return pos+shift*(w*min(1.,.165/max(.001,shift.length))),lift,Q.IDENTITY:Slerp(correction,w)
end

-- Skin the front pads with the toe joint. The heel stays rigid.
function M.sole(a,q,ball,s)
    local up=a:Inverse()*V.UP
    local tip=q:Inverse()*V.UP
    local x,y,z=up.x*s,up.y,up.z
    local tx,ty,tz=tip.x*s,tip.y,tip.z
    local pivot=(a*ball.position).y
    return min(.002*x-.100*y-.051*z,-.015*x-.101*y-.045*z,.019*x-.103*y-.039*z,
        -.024*x-.103*y-.032*z,-.033*x-.102*y-.022*z,.052*x-.099*y+.075*z,
        .30*(.016*x-.106*y+.124*z)+.70*(pivot-.003*tx-.045*ty+.024*tz),
        .50*(-.013*x-.105*y+.113*z+pivot-.032*tx-.044*ty+.013*tz),
        pivot+.003*tx-.044*ty+.060*tz,pivot-.001*tx-.041*ty+.074*tz,
        pivot-.030*tx-.043*ty+.056*tz,pivot+.014*tx-.042*ty+.068*tz)-max(0.,abs(x)-.14)*.021
end

function M.clearance(h,i,lift)
    local phase,clip=phaseOf(h,i)
    local span=clip=="Sprint" and .046 or clip=="Jog" and .085 or .213
    local u=max(0.,min(1.,(abs(phase)-span)/.065))
    local step=clip=="Sprint" and .053 or clip=="Jog" and .024 or .014
    lift=max(lift,step*min(1.,h.speed/1.7))
    local contact=1.-u*u*(3.-2.*u)
    if h.speed<1.7 then contact=contact*min(1.,h.speed/1.7) end
    return lift*(1.-contact)
end

-- These values are the input contract of Neris.fsm, not animation
-- clocks. The gear owns hit timing; the FSM owns sampling and blends.
local transfer={Off=0,Start=1,Stop=2,Bank=3,BankMirror=4,Pivot=5,PivotMirror=6}
local action={Off=0,Ready=1,Prime=2,Sweep=3,Lift=4,Burst=5,Plunge=5,Raise=6,Guard=7,Block=8,Rush=9}
local drive={Ready=.33,Prime=.48,Sweep=.77,Lift=.77,Burst=1.,Plunge=1.,Raise=.84,Guard=.92,Block=1.,Rush=1.}
local function weight(fsm,i,target,dt)
    local step=1.-math.exp(-dt*28.)
    local value=fsm:GetLayerWeight(i)
    value=value+(target-value)*step
    if abs(value-target)<.002 then value=target end
    fsm:SetLayerWeight(i,value)
end

local function transferState(h)
    if not h.striding or h.state~="Ground" then return "Off",0. end
    local force=h.previousPush or 0.
    local turn=abs(h.turn)
    if turn>.14 then
        if h.speed<2.1 then return h.turn>0 and "PivotMirror" or "Pivot",min(.62,turn*.62) end
        return h.turn<0 and "BankMirror" or "Bank",min(.68,turn*.67)
    end
    if h.push>.18 and force<=.18 then return "Start",.71 end
    if h.push<-.2 and force>=-.2 then return "Stop",.72 end
    local state=h.fsm:GetCurrentState(2)
    if (state=="Start" or state=="Stop") and not h.fsm:IsAnimationFinished(2) then
        return state,.7*math.sin(math.pi*min(1.,h.fsm:GetNormalizedTime(2)))
    end
    return "Off",0.
end

function M.drive(h,dt,listening)
    local f,kit=h.fsm,h.carry
    local motion=kit and kit.motion
    local grounded=h.state=="Ground"
    local active=grounded and not listening and motion and kit.lift==1.
    local name=active and motion.name or "Off"
    local moving=f:GetCurrentState(0)
    local inStride=moving=="Ground" or moving=="Jog" or moving=="Sprint"
    f:SetBool("groundedMove",grounded)
    -- A wildcard entrance fires only from a different movement family.
    -- Ground/Jog/Sprint choose each other by speed in the graph itself.
    if grounded then f:SetInt("stance",inStride and -1 or 0) end
    if not grounded or not h.striding or h.replant<1. or abs(h.turn)>.25 then
        h.launch=nil
    elseif h.prevSpeed and ((h.prevSpeed<=.05 and h.speed>.05)
        or (h.prevSpeed>1.38 and h.speed<=1.38 and h.push<-.2)) then
        -- A quick stop/restart may happen while filtered acceleration is
        -- still negative. Use actual speed crossings and the lower boot.
        local stop=h.speed<h.prevSpeed
        local a,b=h.bones.AnkleL.worldPosition,h.bones.AnkleR.worldPosition
        local phase=(f:GetNormalizedTime(0)+.09)%1.
        local support=phase<.5 and 1 or 2
        local function height(side,sign)
            local ankle,ball=h.bones["Ankle"..side],h.bones["Toe"..side]
            local q=ankle.worldRotation
            local y=ankle.worldPosition.y-h:support(ankle.worldPosition)
            return min(.085,max(0.,y+M.sole(q,q*ball.rotation,ball,sign)-.0024))
        end
        local left,right=height("L",-1),height("R",1)
        if stop and min(left,right)>.024 then
            support=(a-b):DotProduct(h.actor.worldDirection)>0. and 1 or 2
        elseif stop or abs(left-right)>.044 then
            support=left<right and 1 or 2
        end
        h.launch={a,b,start=h.elapsed,support=support,stop=stop,clearance={left,right}}
    elseif h.launch and (h.elapsed-h.launch.start>.223 or (h.launch.stop and h.speed>h.prevSpeed+.01)) then
        h.launch=nil
    end
    h.prevSpeed=grounded and h.speed or nil
    local event,strength=transferState(h)
    h.previousPush=h.push
    f:SetInt("strideEvent",transfer[event])
    f:SetBool("strideChanged",event~=f:GetCurrentState(2))
    weight(f,2,grounded and not listening and strength*(active and .24 or 1.) or 0.,dt)

    assert(action[name],"Unknown carry action "..name)
    -- Plunge shares the Burst FSM track; re-enter it only on its own start.
    local fsmName=name=="Plunge" and "Burst" or name
    f:SetInt("combat",action[name])
    f:SetBool("combatChanged",fsmName~=f:GetCurrentState(3) or fsmName~=f:GetCurrentState(4)
        or (name=="Plunge" and h.combatClip~="Plunge"))
    h.combatClip=name
    local free=max(0.,min(1.,1.-h.speed/1.45))
    -- Both overlays stay in phase, even while the leg mask is at zero.
    -- The stance can therefore load mid-blow as the player brakes.
    if not active then
        f:SetLayerWeight(4,0.)
        if listening or h.state=="Saddle" or h.state=="Dive" or h.state=="Draw" then
            f:SetLayerWeight(3,0.)
        else
            weight(f,3,0.,dt)
        end
    else
        -- Ease into and out of the combat stance as the ribs open.
        local rise=min(1.,motion.split/.46)
        rise=rise*rise*(3.-2.*rise)
        weight(f,3,(name=="Ready" and .61 or 1.)*rise,dt)
        weight(f,4,drive[name]*rise*free*free*(3.-2.*free),dt)
        if free==0. then f:SetLayerWeight(4,0.) end
    end
    -- Save only the constrained arm exit. The new FSM pose already
    -- includes the transition of the spine, torso and supporting leg.
    h.recovery=max(0.,(h.recovery or 0.)-dt/.12)
    if kit and kit.lift>.3 then
        h.recovery=0.
        h.weaponPose=true
    elseif h.weaponPose then
        h.weaponPose=nil
        if h.state=="Leap" or h.state=="Hit" then
            h.recovery=1.
            h.releasePose={}
            for _,key in ipairs({"ArmL","ForeL","HandL","ArmR","ForeR","HandR"}) do
                h.releasePose[key]=h.bones[key].rotation
            end
        end
    end
end

function M.release(h)
    local u=h.recovery or 0.
    if u<=0. or (h.state~="Leap" and h.state~="Hit") then return end
    for key,q in pairs(h.releasePose) do
        local joint=h.bones[key]
        joint.rotation=joint.rotation:Slerp(q,u*u*(3.-2.*u))
    end
end

return M
