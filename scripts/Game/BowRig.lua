-- Songling in actor space. The saddle stays in the locomotion layer;
-- only the upper body follows the sight. All dimensions are in metres.
local V,Q=Vector3,Quaternion
local min,max,abs,sin,cos=math.min,math.max,math.abs,math.sin,math.cos
local Ink=require "Game.InkBow"
local R={}
local lowBow=Q(42.,-51.,6.)
local function sat(x) return max(0.,min(1.,x)) end
local function ease(x) x=sat(x) return x*x*(3.-2.*x) end
local function window(t,a,b,c,d) return ease((t-a)/(b-a))*(1.-ease((t-c)/(d-c))) end

-- Use an elapsed-time raise and return, independent of the release clip.
function R.advance(h,dt,drawing)
    local s=h.archery
    h.raise=h.raise or 0.
    local raising=drawing and (s.loose<=0 or s.loose>.16 or s.sighted)
    local speed=s.snap and 9.8 or s.down and 5.9 or 3.9
    local lower=s.lowCarry and s.stowed and 6.8 or 3.72
    h.raise=sat(h.raise+dt*(raising and speed or -lower))
    if (s.stowed and not s.lowCarry) or h.carry.lift>0. then h.raise=0. end
    local carry=h.bowCarry or 0.
    if not s.armed then carry=0.
    elseif s.lowCarry and not s.stowed then carry=sat(carry+dt/.235)
    elseif h.raise<=0. then carry=sat(carry-dt/.19) end
    -- Release the belt only once both weapons are docked. Reversing X
    -- reuses the same wrist arc before either grip starts to travel.
    local free=h.freeHand or 0.
    local docked=(h.bowCarry or 0.)>0. and carry==0.
    if not s.armed or (not s.lowCarry and drawing) then
        h.freeHand=0.
    elseif (s.holstered or not s.lowCarry) and carry==0. and h.raise==0. and h.carry.lift==0. then
        -- On an automatic riding pose the hand is already on the reins.
        local riding=not s.lowCarry and not docked and free==0.
        h.freeHand=riding and 1. or sat(free+dt/.18)
    else
        h.freeHand=sat(free-dt/.16)
    end
    h.justDocked=docked or (s.lowCarry and free>0. and h.freeHand==0.)
    h.bowCarry=carry
    h.draw=ease(h.raise)
    if h.bowFrame then h.lastAim=h.bowFrame end
    if h.draw<=0 then h.lastAim=nil end
    local seated=h.state=="Saddle"
    local weight=seated and 1.-ease((h.speed-.19)/3.2) or 0.
    if not seated then
        h.rest,h.survey=0.,0.
    else
        local w=h.rest or 0.
        h.rest=w+(weight-w)*(1.-math.exp(-dt*(weight>w and 4.2 or 8.)))
        h.survey=weight>.73 and h.draw<.02 and (h.survey or 0.)+dt or 0.
    end
end

-- Keep the trunk centred on the cushion and counter the saddle's trot at
-- rest. The gesture is asymmetric: check the clasp, then scan the channel.
function R.seat(h,rotation,solve,legs)
    local b,u,t=h.bones,h.rest,h.survey
    local w=max(u,h.draw)
    local loop=t%11.6
    local check=window(loop,1.05,1.87,2.43,3.27)
    local scan=window(loop,4.,5.38,6.68,8.3)
    local returnLook=window(loop,8.09,8.97,9.22,10.54)
    local breath=sin(h.elapsed*1.93)
    local relax=u*(1.-h.draw)
    h.adjust=relax*check
    if w<.001 then return end
    -- Voyage and the earlier body have different stirrup heights and
    -- toe angles. Preserve the contacts of the currently sampled track.
    local left,right=b.AnkleL.worldPosition,b.AnkleR.worldPosition
    local lrot,rrot=b.AnkleL.worldRotation,b.AnkleR.worldRotation
    local pelvis=b.Pelvis
    pelvis.position=pelvis.position:Lerp(V(.006*breath,1.074,.032),w)
    pelvis.rotation=pelvis.rotation:Slerp(Q(5.4,0.,1.07*breath),w)
    -- Keep the same pair of stirrups through the change of pelvis angle.
    for i,keys in ipairs(legs) do
        local s=i==1 and -1. or 1.
        solve(h,keys,i==1 and left or right,rotation*V(s,.33,.688),i==1 and lrot or rrot,rotation)
    end
    local glance=12.*check-27.*scan+14.*returnLook
    local lean=13.8+1.8*breath+5.2*check-2.2*scan
    local sway=1.3*cos(h.elapsed*1.32)-2.1*check
    local function pose(bone,q) bone.rotation=bone.rotation:Slerp(q,w) end
    pose(b.Spine,Q(lean*.48,glance*.12,sway*.53))
    pose(b.Ribs,Q(lean*.35,glance*.13,sway*.37))
    pose(b.Chest,Q(lean*.17,glance*.08,sway*.1))
    local nod=-16.4-1.6*breath+14.*check-5.*scan
    pose(b.Neck,Q(nod*.36,glance*.29,-sway*.38))
    pose(b.Head,Q(nod*.64,glance*.57+2.7*sin(1.64*h.elapsed),-sway*.62))
end

local function pointAt(frame,from,to)
    if not to then return frame end
    local line=to-from
    local forward=frame*V.FORWARD
    if line:DotProduct(forward)<.32 then return frame end
    return Q(forward,line:Normalized())*frame
end

-- The upright seat puts a fixed handle just beyond a relaxed wrist.
-- Rotate the collarbone into reach; never extend either forearm or move
-- the handle. The moving side keeps its authored elbow and shoulder arc.
function R.brace(h,side,goal)
    local b=h.bones
    local collar,shoulder=b["Clavicle"..side],b["Arm"..side]
    local reach=b["Fore"..side].position.length+b["Hand"..side].position.length-.002
    local upper=shoulder.worldPosition-collar.worldPosition
    local span=goal-collar.worldPosition
    if (upper-span).length<=reach then return end
    local axis=span:Normalized()
    local bend=upper-axis*axis:DotProduct(upper)
    if bend.lengthSquared<.000001 then return end
    local along=min(upper.length,(span.lengthSquared+upper.lengthSquared-reach*reach)/(.00001+2.*span.length))
    local nextArm=axis*along+bend:Normalized()*math.sqrt(max(0.,upper.lengthSquared-along*along))
    collar.worldRotation=Q(upper:Normalized(),nextArm:Normalized())*collar.worldRotation
end

-- The left wrist still passes the belt on its way to the shoulder,
-- even after the bow and its quiver have left the visible loadout.
function R.carry(h,rotation,solve,arms,palm,gloveAxis)
    local kit,b,u=h.ink,h.bones,h.bowCarry
    local home=b.Pelvis.worldPosition+rotation*V(-.245,.035,-.177)
    local stowed=rotation*Q(-25.,-52.,-10.)
    local held=rotation*lowBow
    local grip=home
    -- The belt contact is also the start of the left-hand reach. Avoid
    -- inserting a relaxed arm between these two constrained poses.
    local k=ease(u)
    local lift=h.carry.lift
    local relax=ease(h.freeHand or 0.)
    if (u>0. or h.justDocked or (lift>0. and lift<.32) or (relax>0. and relax<1.)) and h.draw<.999 then
        local arm,elbow,hand=b.ArmL.rotation,b.ForeL.rotation,b.HandL.rotation
        local socket=b.GripL.position
        local rest=b.ArmL.worldPosition+rotation*V(-.238,-.432,.235)
        local goal=home:Lerp(rest,k)+rotation*V(-.148,.035,-.012)*sin(math.pi*k)
        local angle=stowed:Slerp(held,k)
        local target=angle*palm(V(.35,.04,.94),V.UP)*palm(socket,gloveAxis):Inverse()
        solve(h,arms[1],goal-target*socket,rotation*V(-.87,-.55,-.7),target,rotation,0.)
        if relax>0. then
            b.ArmL.rotation=b.ArmL.rotation:Slerp(arm,relax)
            b.ForeL.rotation=b.ForeL.rotation:Slerp(elbow,relax)
            b.HandL.rotation=b.HandL.rotation:Slerp(hand,relax)
        end
        h:grip("L",(1.-ease(lift/.13))*(1.-relax))
        grip=home:Lerp(b.GripL.worldPosition,ease(u/.22))
    end
    if kit.bow.enabled and h.draw<=.11 then
        kit.bow:SetWorldTransform(grip,stowed:Slerp(held,k))
        kit.arrow.enabled=false
        if kit.load~=0. or h.showing then kit:span(0.) end
    end
end

-- The left palm drives the handle. Solve the drawing hand against that
-- handle after arm extension. Both the physical shaft and the light cast
-- then lie on the line through the nocking point and the sight.
function R.draw(h,rotation,solve,arms,palm,gloveAxis)
    local s,b,w=h.archery or {charge=h.charging,loose=0.,ready=true},h.bones,h.draw
    local aim=h.bowFrame or h.lastAim or rotation*Q(h.pitch*w,h.yaw*w,0)
    local recovering=s.loose>0.
    local age=recovering and s.duration-s.loose or 0.
    local load=recovering and s.power or s.charge
    local rearm=recovering and ease((age-.145)/.285) or 0.
    local draw=ease(load)*(1.-rearm)
    local letGo=recovering and ease(age/.058) or 0.
    local pulse=recovering and (.36+.64*draw)*sin(min(1.,age/.258)*math.pi)*math.exp(-age*3.8) or 0.
    local tension=draw*(1.-letGo)
    local sight=pointAt(aim,b.Chest.worldPosition,s.aimPoint)
    local q=rotation:Inverse()*sight
    local dir=q*V.FORWARD
    local yaw=math.deg(math.atan(dir.x,dir.z))
    local pitch=math.deg(math.asin(max(-1.,min(1.,-dir.y))))
    local seat=h.state=="Saddle"
    local twist=yaw+34.+18.*draw-9.*pulse
    if seat then twist=max(-86.,min(89.,twist)) end
    local slope=seat and 10. or 3.
    local function turn(bone,pose)
        bone.worldRotation=bone.worldRotation:Slerp(rotation*pose,w)
    end
    turn(b.Spine,Q(slope+pitch*.14,twist*.39,-2.-2.*pulse))
    turn(b.Ribs,Q(slope*.81+pitch*.26,twist*.76,-3.6-3.*pulse))
    turn(b.Chest,Q(slope*.42+pitch*.45-9.*pulse,twist,-4.8-4.*pulse))
    b.Neck.worldRotation=b.Neck.worldRotation:Slerp(sight*Q(2.,16.,-2.1),w)
    b.Head.worldRotation=b.Head.worldRotation:Slerp(sight*Q(2.7,-2.1,4.6+1.8*tension),w)
    local roll=(seat and -27. or -12.)+5.*draw+7.*pulse
    local frame=sight*Q(roll,V.FORWARD)
    if s.lowCarry and w<.8 then
        frame=(rotation*lowBow):Slerp(frame,ease((w-.11)/.69))
    end
    local lead=b.ArmL.worldPosition
    local left=lead+sight*V(.142+.046*draw,.021+.041*draw+.043*pulse,.355+.109*draw-.043*pulse)
    local function hand(i,goal,across,reach,pole,swivel)
        local wrist=b[arms[i][3]]
        local grip=b[i==1 and "GripL" or "GripR"].position
        local target=frame*palm(reach,across)*palm(grip,gloveAxis):Inverse()
        local pos=wrist.worldPosition:Lerp(goal-target*grip,w)
        return solve(h,arms[i],pos,frame*pole,wrist.worldRotation:Slerp(target,w),rotation,swivel*w)
    end
    h.range=hand(1,left,V.UP,V(.35,.04,.94),V(-.97,-.48,-.85),0.)
    local handle=b.GripL.worldPosition
    local rest=Ink.rest
    frame=pointAt(frame,handle+frame*rest,s.aimPoint)
    local flex=draw*draw
    local reach=Ink.travel(flex)
    local nock=rest-V.FORWARD*reach
    local recoil=letGo*(.34+.66*draw)*(1.-rearm)
    local follow=V(.088*recoil+.102*pulse,.032*pulse,-.077*recoil-.104*pulse)
    local kit=h.ink
    local spare=kit.stock[1]
    local goal=handle+frame*(nock+follow)
    local arrowRot=frame
    local fetch=kit.case.enabled and not recovering and w<.77
    if fetch then
        local lift=ease((w-.16)/.33)
        local dock=ease((w-.35)/.42)
        local raised=b.Chest.worldPosition+sight*V(.428,.062,.126)
        goal=spare.worldPosition:Lerp(raised,lift):Lerp(goal,dock)
        arrowRot=spare.worldRotation:Slerp(sight*Q(-11.,15.,0.),lift):Slerp(frame,dock)
    end
    hand(2,goal,V.UP,V(-.68,.17,.72),
        V(1.,-.47+.96*draw+.34*pulse,-.44-.33*draw),.86)
    h:grip("L",min(1.,w*1.19))
    h:grip("R",w*(.83-.78*letGo))
    if not h.showing and w>.11 then
        h.lens:SetDeepEnabled(true)
        h.showing=true
    end
    if not h.showing then return end
    local a,r=b.GripL.worldPosition,b.GripR.worldPosition
    h.lens:SetWorldTransform(a,frame)
    -- The wings relax at release while the right hand follows through.
    local residual=max(0.,age-.058)
    local ring=.014*math.exp(-residual*22.)*sin(residual*112.)
    local line=kit:span(tension*tension,ring)
    local ray=kit.arrow
    local loadWeight=ease((w-.69)/.24)*(recovering and ease((rearm-.72)/.28) or 1.)
    local loaded=(s.sighted or s.down or s.ready) and w>.16 and (not recovering or rearm>.72)
    ray.enabled=not not loaded
    spare.enabled=kit.case.enabled and not loaded
    if loaded then
        if fetch then ray:SetWorldTransform(r,arrowRot)
        else ray:SetTransform(line,Q.IDENTITY) end
    end
    local centre=a:Lerp(r,.51)
    h.mesh:SetInstanceShaderParameter("thread_glow",Vector4(centre.x,centre.y,centre.z,w*(.35+1.41*tension)))
    if s.light then s.light:hold(h,frame,line,loaded and not fetch,tension,loadWeight) end
end
return R
