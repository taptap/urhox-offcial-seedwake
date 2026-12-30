-- Pose players share immutable skeletons. Only nodes, optics and task state belong to an instance.
local V,Q=Vector3,Quaternion
local sin,cos,pi=math.sin,math.cos,math.pi
local min,max,abs=math.min,math.max,math.abs
local links=require "Game.Links"
local solve=links.solve
local M=require "Game.Markings"
local Beam=require "Game.SurveyLight"
---@type table<string,any>
local species=require "Game.Species"
---@class WildMachine
---@field node Node
---@field bone table<string,Node>
---@field land WorldTerrain
---@field mesh AnimatedModel
---@field light Material
---@field beam Light|nil
---@field guide Vector3|nil
---@field kind string
---@field spec any
---@field t number
---@field cycle number
---@field bloom number
---@field crank number
---@field gait number
---@field lastRoot Vector3|nil
---@field lastForward Vector3|nil
---@field feet table<number, {rest:Vector3, velocity:Vector3, phase:number, anchor:Vector3, landed:boolean}>
---@field speed number
---@field alert number
---@field activity string
---@field progress number
---@field weight number
---@field listen number
---@field brace number
---@field strike number Seconds since release
---@field recoil number Seconds since a panel broke
---@field side number
---@field bash table|nil Keeper combat impact recoil channel (KeeperBody)
---@field lean number
---@field nod number
---@field damage number
---@field rider boolean
---@field aimTrim number|nil
---@field defeated boolean
---@field wreck WreckJoint[]|nil
---@field unclad table<number,boolean>
---@field spent table<number,boolean>
---@field slot integer
---@field spawn Vector3
---@field orientation Quaternion
local A={}
A.__index=A

local function partMaterial(mesh,name)
    for j=0,mesh:GetNumGeometries()-1 do
        local m=mesh:GetMaterial(j)
        if m and m.name=="Materials/"..name..".xml" then
            local copy=m:Clone()
            assert(mesh:SetMaterial(j,copy))
            return copy
        end
    end
    error("missing optical circuit "..name)
end

-- LoadXML can leave a light on the baked copy of a joint. Move its whole
-- assembly to the animated joint once, retaining the authored local offset.
---@param body Node
---@param bones table<string,Node>
---@return Light|nil
local function mountLight(body,bones,name)
    local socket=body:GetChild(name,true)
    if not socket then return nil end -- the field journal loads just the mesh
    local joint=bones[socket.parent.name]
    if socket.parent~=joint then joint:AddChild(socket) end
    return socket:GetComponent("Light")
end

---@param n Node
---@param land WorldTerrain
---@return WildMachine
function A.new(n,kind,land,slot)
    local mesh=assert(n:GetComponent("AnimatedModel"))
    local skeleton=mesh.skeleton
    mesh.animationLodBias=0
    mesh.drawDistance=kind=="Keeper" and 146 or 175
    mesh.shadowDistance=134
    mesh.viewMask=0x200000
    ---@type table<string,Node>
    local bones={}
    for i=0,skeleton.numBones-1 do
        local bone=skeleton:GetBone(i)
        bones[bone.name]=bone.node
    end
    local a=setmetatable({node=n,kind=kind,land=land,spec=species[kind],spawn=n.worldPosition,
        orientation=n.worldRotation,mesh=mesh,bone=bones,t=0.0,speed=0.0,cycle=0.0,bloom=0.0,rider=false,
        light=partMaterial(mesh,"Oculus"),defeated=false,slot=slot or 1,
        activity="",progress=0.,weight=0.,
        listen=0.,brace=0.,strike=1.,recoil=1.,side=0.,crank=0.,
        unclad={},spent={},feet={},gait=0.0,lean=0.0,nod=0.0,damage=0.0},A)
    if kind=="Caiman" then
        a.beam=mountLight(n,bones,"SurveyBeam")
        mountLight(n,bones,"Coolant")
    elseif kind=="Keeper" then
        mountLight(n,bones,"FurnaceLeak")
    end
    a:signal(0)
    M.clad(n,kind)
    return a
end
function A:signal(level)
    if self.alert==level then return end
    self.alert=level
    local hue=level<0 and V(.024,4.3,3.11) or level==0 and V(.043,2.93,7.986) or
        (level==1 and V(6.54,3.16,.053) or V(8.65,.063,.012))
    if self.kind=="Sailhart" and level==0 then hue=V(7.6,2.15,.09) end
    if self.kind=="Keeper" and level==2 then hue=V(1.38,4.93,3.64) end
    self.light:SetShaderParameter("hue",Variant(hue))
end

---@param p Vector3
function A:floor(p)
    if self.slot<0 then return 0. end -- flat studio turntable
    if self.kind=="Keeper" then return 2.03 end
    if links.deck(p) then return links.deckY end
    if self.land and self.land:IsCollisionReady(p) then return self.land:GetHeight(p) end
    return self.node.worldPosition.y
end

-- The pump faces the player even while moving sideways. Drive the
-- gait from travel over the ground, including steps taken to turn in place.
function A:gaitStep(dt)
    local root,forward=self.node.worldPosition,self.node.worldDirection
    local keeper=self.kind=="Keeper"
    local speed=0.
    if self.lastRoot and (root-self.lastRoot).length>3. then
        self.feet,self.gait={},0.
    elseif self.slot>=0 and self.lastRoot and self.lastForward and dt>0 then
        local delta=root-self.lastRoot
        local turn=(forward-self.lastForward).length*(keeper and 3.5 or .87)
        speed=math.sqrt(delta.x^2+delta.z^2+turn^2)/dt
    end
    self.lastRoot,self.lastForward=root,forward
    -- Physics may advance zero or two ticks between presents. Smooth the
    -- shape of the stride, but advance its phase by the actual distance.
    self.gait=self.gait+(speed-self.gait)*(1.-math.exp(-dt*9.))
    local motion=min(1.,self.gait/(keeper and 1.96 or 1.32))
    local pace=min(1.,self.gait/12.)
    local stride=motion*(keeper and 3.36 or 1.71+3.13*pace)
    if stride>.001 then self.cycle=(self.cycle+dt*speed/stride)%1 end
    return motion,pace,stride
end

local shoeHeight=.202
---@param animal WildMachine
---@return Vector3
local function stancePoint(animal,leg,motion)
    local footfall=animal.spec.root+leg.hip+leg.upper+leg.lower
    if animal.kind=="Sailhart" then
        footfall=footfall-V.FORWARD*((leg.upper.z+leg.lower.z)*.44*motion)
        -- Brace on the starboard pair. The other two shoes gather under the
        -- chassis for the first stride; give up the long reach on a bank.
        if motion<1. then
            local fall=max(0.,animal.node.worldPosition.y-animal:floor(animal.node:LocalToWorld(footfall)))
            local offset
            if leg.s>0 then
                -- Leave a bend in the hock even at full brace on level ground.
                offset=leg.fore and max(0.,.268-fall) or -max(0.,.409-fall)
            else
                offset=leg.fore and -1.066 or .846
            end
            footfall=footfall+V.FORWARD*(offset*(1.-motion)^2)
        end
    end
    return animal.node:LocalToWorld(footfall)
end

---@param animal WildMachine
local function step(animal,i,leg,motion,pace,stride,dt)
    local hip,knee,hoof=animal.bone["Hip"..i],animal.bone["Knee"..i],animal.bone["Hoof"..i]
    local base=animal.node
    local keeper=animal.kind=="Keeper"
    local phase=keeper and leg.phase or leg.phase+(leg.gallop-leg.phase)*pace*pace
    local p=(phase+animal.cycle)%1
    local fore=leg.fore
    local contact=keeper and .267 or shoeHeight
    local u=leg.upper --[[@as Vector3]]
    local v=leg.lower --[[@as Vector3]]
    local stance=keeper and .47 or .51-.293*pace
    local swing=max(0.,(p-stance)/(1.-stance))
    local reach=stride*(stance*.5-p+swing*swing*(3.-2.*swing))
    local rest=stancePoint(animal,leg,motion)
    local foot=animal.feet[i]
    if not foot then
        foot={rest=rest,velocity=V.ZERO,phase=p,anchor=rest,landed=false}
        animal.feet[i]=foot
    end
    local delta=rest-foot.rest
    foot.rest=rest
    if dt>0 then
        local velocity=V(delta.x,0,delta.z)/dt
        foot.velocity=foot.velocity+(velocity-foot.velocity)*(1.-math.exp(-dt*16.))
    end
    local touchdown=rest+foot.velocity*(reach/max(.1,animal.gait,foot.velocity.length))
    -- Pin the shoe in world space until toe-off, then blend into the new
    -- trajectory. Never drag a foot across a camera cut or checkpoint warp.
    foot.landed=foot.phase-p>.5
    if motion<.02 or foot.landed or (foot.anchor-rest).length>(keeper and 1.44 or .855) then
        foot.anchor=touchdown
    end
    foot.phase=p
    local release=min(1.,swing*3.3)
    touchdown=foot.anchor+(touchdown-foot.anchor)*(release*release*(3.-2.*release))
    if animal.kind=="Sailhart" then
        -- A tight turn can carry the chassis across a planted shoe. Keep the
        -- split toes and both brake cylinders on their own side of the keel.
        local out=base.worldRight*leg.s
        local offset=(touchdown-base.worldPosition):DotProduct(out)
        if offset<.31 then touchdown=touchdown+out*(.31-offset) end
    end
    local lift=motion*(.258+.109*pace)*sin(swing*pi)^1.64
    local h=animal:floor(touchdown)
    local target=V(touchdown.x,h+contact+lift,touchdown.z)
    local aim=hip.parent:WorldToLocal(target)-hip.position --[[@as Vector3]]
    local pole
    if keeper then
        pole=V(leg.s*.74,1,leg.tier*.1)
    elseif animal.kind=="Sailhart" and fore then
        -- Fold between the stirrup and the opposite damper on the return stroke.
        local tuck=min(1.,max(0.,(.54-aim.z)*2.65))
        pole=V(leg.s*(.09-.54*tuck),0,-1)
    else
        pole=V(.09*leg.s,0,fore and 1 or -1)
    end
    local a,b=solve(u,v,aim,pole)
    hip.rotation=a
    knee.rotation=b
    hoof.worldRotation=base.worldRotation*Q(motion*21*sin(2*pi*swing)*sin(pi*swing),0,0)
end

-- Short powered stroke, longer damped return. Offsets travel down linked joints.
local function pulse(t,peak,finish)
    if t<=0. or t>=finish then return 0. end
    local u=t<peak and t/peak or (finish-t)/(finish-peak)
    return u*u*(3.-2.*u)
end

-- Move straight from the held pose into extension, without passing through
-- idle. A trailing joint stays loaded until its own stroke starts.
local function stroke(a,age,peak,finish)
    local push=pulse(age,peak,finish)
    return push,age<peak and 1.-push or a.brace
end

function A:flinch(i)
    local x=self.spec.plates[i][2].x
    self.side=x<0 and -1. or x>0 and 1. or 0.
    self.recoil,self.strike=0.,1.
end

local function sailhart(a,dt,hit)
    local t,b=a.t,a.bone
    local root=a.node.worldPosition --[[@as Vector3]]
    local s,pace,stride=a:gaitStep(dt)
    local beat=sin(a.cycle*4*pi)
    local forward=a.node.worldDirection
    local tilt=math.atan(a:floor(root-forward*.71)-a:floor(root+forward*.71),1.42)
    local pitch=min(18,max(-18,57.296*tilt))
    local listen, bow=a.listen,a.nod
    local u=a.progress
    local wind=a.activity=="trim" and a.weight or 0.
    local crop=a.activity=="graze" and a.weight or 0.
    local pluck=crop*(pulse(u-.17,.32,.46)+.73*pulse(u-.59,.12,.28))
    local sample=wind*sin(2*pi*(u-.11))
    local reach,brace=stroke(a,a.strike,.12,.46)
    local rebound=pulse(a.strike-.24,.19,.61)
    local sink=.21*bow+.26*brace+.14*reach+.09*hit+.036*rebound+.15*crop+.051*pluck
    local rock=8*bow+6*brace+10*reach-3*rebound-7*hit+9*crop+3*pluck-3*wind
    b.Hull.position=a.spec.root+V(sin(t*1.98)*.017,-.082-.071*s+s*beat*.058+cos(3.23*t)*.011-sink,
        -.19*brace+.3*reach-.104*hit)
    b.Hull.rotation=Q(pitch+sin(a.cycle*2*pi)*s*4+rock,1.73*sin(t),-a.lean*9+hit*a.side*9)
    -- On a bank the downhill shoe can be out of reach even with the correct pitch.
    -- Settle the chassis once before solving any of the four legs or the saddle.
    if s<1. then
        local drop=0.
        for i,leg in ipairs(a.spec.legs) do
            local foot=stancePoint(a,leg,s)
            local hip=b["Hip"..i].worldPosition
            local span=leg.upper.length+leg.lower.length-.005
            local vertical=math.sqrt(max(0.,span^2-(foot.x-hip.x)^2-(foot.z-hip.z)^2))
            drop=max(drop,hip.y-vertical-a:floor(foot)-shoeHeight)
        end
        -- Braking and grazing already use part of the belly clearance.
        drop=min(drop,.45-sink)
        if drop>0 then b.Hull.position=b.Hull.position-V.UP*(drop*(1.-s)) end
    end
    local neck=17*bow-12*listen+8*brace+16*reach-11*rebound-8*hit+34*crop+7*pluck-9*wind
    b.Neck.rotation=Q(2.83*sin(t*1.65)+pace*9+beat*3*s+neck,5*sin(t*.9)+a.lean*9+12*sample,2*cos(t*.74))
    b.Skull.rotation=Q(2.95*cos(t*1.1)-pace*7+6*bow+6*listen+11*brace-16*reach-13*crop+6*pluck,
        8.1*sin(.77*t)+a.lean*9+crop*17*sin(8*u),2.37*sin(t*1.32)+12*listen-12*sample)
    -- Reef around the shoulder shaft. The rider can dip the spars for a clear shot.
    local fold=max(pace,bow*.77,brace+reach,crop)
    a.bloom=a.bloom+(fold-a.bloom)*(1.-math.exp(-dt*4.8))
    local sweep=7*a.bloom+1.8*sin(2*t)-27*listen
    local shooting=a.rider and (a.aimTrim or 0.) or 0.
    local dip=-9*a.bloom+1.6*cos(t*1.83)+15*listen-4*brace-19.5*shooting
    local trim=6*a.lean+1.9*sin(t*2.39)+8*hit*a.side
    -- Test the crosswind with the windward sail before opening the other.
    local port=wind*pulse(u,.32,.75)
    local starboard=wind*pulse(u-.21,.42,.79)
    local weathercock=(1.-s)*(1.-max(fold,listen,wind))*(.92+.08*cos(t*1.45))
    -- Each released sheet catches wind before the combined launch stroke.
    -- Other views (including the field journal) have no gate tension.
    local left,right=a.portSheet or 0.,a.starboardSheet or 0.
    b.PinnaL.rotation=Q(dip+12*port+18*weathercock+13*left,
        -sweep+21*port+9*weathercock+26*left,trim+6*a.bloom+8*port-7*left)
    b.PinnaR.rotation=Q(dip+12*starboard-6*weathercock+13*right,
        sweep-21*starboard-26*right,trim-6*a.bloom-8*starboard+7*right)
    b.Tail.rotation=Q(10*pace+5*sin(t*.87)+14*listen+18*brace-14*reach,14*sin(t*1.5)-a.lean*24,-trim)
    for j,leg in ipairs(a.spec.legs) do step(a,j,leg,s,pace,stride,dt) end
end

-- A gate hound loads its front legs, opens both claws and snaps them shut.
-- The spine vents fan open on the recoil, after the jaw has already stopped.
---@param a WildMachine
local function pursuer(a,dt,hit)
    local t,b=a.t,a.bone
    local run,pace,stride=a:gaitStep(dt)
    local root,forward=a.node.worldPosition,a.node.worldDirection
    local slope=math.atan(a:floor(root-forward*.69)-a:floor(root+forward*.69),1.38)
    local push,load=stroke(a,a.strike,.118,.49)
    local close,spread=stroke(a,a.strike,.181,.397)
    local recover=pulse(a.strike-.19,.16,.62)
    local beat=sin(2*pi*a.cycle)*run
    local pitch=min(15.,max(-15.,57.296*slope))
    local tap=a.activity=="tap" and a.weight or 0.
    local listen=a.activity=="listen" and a.weight or 0.
    local lift=tap*pulse(a.progress-.16,.18,.26)
    local first=tap*pulse(a.progress-.35,.07,.22)
    local second=tap*pulse(a.progress-.528,.07,.245)
    local rock=first-second
    local check=listen*sin(2*pi*(a.progress-.06))
    b.Hull.position=a.spec.root+V(.027*sin(t*1.8),-.087-.065*run+.076*beat-.184*load-.062*hit-.105*tap-.031*(first+second),
        -.193*load+.267*push-.086*recover-.137*hit)
    b.Hull.rotation=Q(pitch+beat*5+5*load-4*push+5*tap-4*listen,2*sin(t*1.4),-12*a.lean+hit*a.side*11+3*rock)
    b.Neck.rotation=Q(-9-16*a.listen+5*pace+7*load-6*push-4*beat+16*tap-17*listen,6*sin(1.46*t)+13*a.lean+24*check,0)
    b.Skull.rotation=Q(7+9*a.listen-12*push+5*recover+3*sin(t*2.17)-5*tap,5*cos(t*1.9)+11*check,6*a.listen-9*a.side*hit+6*rock+17*check)
    local gape=5+30*spread-12*close+6*a.listen+2*sin(t*3.14)+14*tap+9*listen
    local rake=-4+3*beat-11*load-9*close+4*recover
    b.PinnaL.rotation=Q(rake-28*lift+21*first-18*second,-gape,6-17*spread)
    b.PinnaR.rotation=Q(rake+21*second-28*first,gape,-6+17*spread)
    b.Crest.rotation=Q(4+6*pace+17*load+21*recover+2*sin(t*3.)+29*listen+12*(first+second),0,0)
    b.Tail.rotation=Q(-14+16*pace+7*beat+23*load,12*sin(t*2.3)-26*a.lean,0)
    for j,leg in ipairs(a.spec.legs) do step(a,j,leg,run,pace,stride,dt) end
end

local function caiman(a,dt,hit)
    local t,b=a.t,a.bone
    -- Integrate frequency: multiplying the entire lifetime by the current
    -- speed made the flukes snap to a different phase on every turn.
    local drive=a.defeated and (1.-a.recoil)^2 or 1.
    a.cycle=(a.cycle+dt*drive*(1.84+.32*abs(a.speed)))%(2*pi)
    local w=a.cycle
    local sweep=a.activity=="sweep" and a.weight or 0.
    local scan=sweep*sin((a.progress-.5)*2*pi)
    local scoop=a.activity=="filter" and a.weight*pulse(a.progress,.49,1.) or 0.
    b.Hull.position=V(0,.152*sin(w-.36)-.68*scoop+.21*sweep,0)
    b.Hull.rotation=Q(2.11*sin(w+.31)+13*scoop,3.93*cos(w)+9*scan,3.4*cos(t)-a.lean*11-13*scan)
    b.Skull.rotation=Q(5.2+2.34*cos(w)+6*scoop,7.1*sin(t*.964)+9*scan,-.63)
    b.Jaw.rotation=Q(4.78+2.98*sin(t*1.52)+a.nod*22+18*scoop,0,0)
    b.Waist.rotation=Q(1.4,12.6*sin(w-.52),0)
    b.Lantern.rotation=Q(12.2+9.3*cos(w)+7*sweep,32.46*sin(t*1.236)*(1.-sweep)+46*scan,0)
    if a.guide then b.Lantern:LookAt(a.guide) end
    if a.beam then Beam.update(a.beam) end
    for i=1,5 do
        local wave,curl=stroke(a,a.strike-i*.062,.155,.564)
        b["Caudal"..i].rotation=Q(.72-7*curl+14*wave,12.6*sin(w-i*.61)-a.lean*6,.34)
    end
    local glide=pulse(a.strike,.21,.96)
    for i=1,4 do
        local s=i%2==1 and -1 or 1
        local fore=i<3
        local phase=w-(fore and 0 or 1.24)
        -- The fore pair scoops first. Trail the outer blades, then coast
        -- level before rejoining the uninterrupted swimming phase.
        local age=a.strike-(fore and 0. or .132)
        local push,lift=stroke(a,age,.164,.53)
        local tip,curl=stroke(a,age-.064,.18,.57)
        if not fore then lift,curl=lift^2,curl^2 end
        local swim=1.-min(1.,curl+glide+.76*hit)
        local bank=1.-s*a.lean*.54
        local fin=15*sin(phase)*swim*bank+24*lift-23*push-16*hit+21*scoop+7*sweep
        local blade=19*sin(phase-.72)*swim*bank+27*curl-25*tip-14*hit-34*scoop+8*sweep
        b["Fin"..i].rotation=Q(5*cos(phase),s*(7*sin(phase)+19*push),s*fin-a.lean*7)
        b["Paddle"..i].rotation=Q(6+8*cos(phase-.4)-21*tip,s*(5*cos(phase)+14*curl),s*blade)
    end
end

local function keeper(a,dt,hit)
    local t,b=a.t,a.bone
    local moving,_,stride=a:gaitStep(dt)
    local target=a.defeated and -1. or a.alert<0 and 1.38 or min(1,a.alert*.5+a.nod*.37)
    a.bloom=a.bloom+(target-a.bloom)*(1.-math.exp(-dt*3.6))
    local wake,rest=max(0.,a.bloom),max(0.,-a.bloom)
    local beat=cos(a.cycle*4*pi)
    local heave,brace=stroke(a,a.strike,.153,.56)
    local settle=pulse(a.strike-.3,.19,.62)
    local roll=hit*a.side
    local sweep,raise=a.broadside or 0.,a.hammer or 0.
    local check=a.activity=="gauge" and a.weight or 0.
    local vent=a.activity=="vent" and a.weight or 0.
    local port=vent*pulse(a.progress-.04,.29,.51)
    local starboard=vent*pulse(a.progress-.38,.26,.55)
    local drop=.52*a.nod+.64*brace-.29*heave+.19*settle+.12*hit+.36*check-.21*(port+starboard)
    b.Hull.position=a.spec.root+V(.094*sin(t*2.14)-.23*roll+.31*sweep,.071*cos(t*2.31)+beat*moving*.104-drop+.51*raise,-.22*hit)
    b.Hull.rotation=Q(-2.195*cos(t*1.731)+a.nod*19+14*brace-11*heave+5*settle-9*hit+14*check,
        4.71*sin(t*1.28)-9*roll+check*13*sin(a.progress*7)+24*sweep,a.lean*6.4+11*roll+5*(port-starboard)-8*sweep)
    b.Mantle.rotation=Q(-6.53+sin(t)*3.4+7*wake-27*brace+9*heave-74*rest-17*vent-22*raise,0,3*sin(t*1.76)-7*roll+12*sweep)
    a.crank=(a.crank+dt*(28+51*wake+228*brace+342*heave+124*vent-22*check)*(1-rest))%360
    b.Skull.rotation=Q(a.crank,V.FORWARD)
    local strokeAngle=sin(math.rad(a.crank))*2.7
    local rake=7+4*wake+15*brace-7*heave+5*settle
    b.RuffL.rotation=Q(-4+strokeAngle,-5,rake+strokeAngle+22*port)
    b.RuffR.rotation=Q(-7-strokeAngle,5,-rake+strokeAngle-22*starboard)
    -- Player-hit recoil: directional shell shove, same-side rocker kick and a
    -- windowed shiver that decays to exact zero. Feet solve IK afterwards, so
    -- legs keep their planted shoes while the shell takes the blow.
    local k=a.bash
    if k then
        k.age=k.age+dt
        local dur=k.final and .92 or k.broken and .78 or (.5+.12*k.power)
        if k.age>=dur then
            a.bash=nil
        else
            local mag=(.62+.68*k.power)*(k.broken and 1.32 or 1)*(k.final and 1.12 or 1)
            local s=k.scale or 1.
            local atk=min(1.,k.age/.045)
            atk=atk*atk*(3.-2.*atk)
            local release=.045+(k.hold or 0.)
            local progress=min(1.,max(0.,(k.age-release)/(dur-release)))
            local rel=1.-progress
            local push=atk*rel*rel
            -- Settle the shoulder plates a beat after the hull takes the load.
            local rebound=sin(pi*min(1.,progress*1.8))*rel
            local su=(k.age-.025)/max(.05,dur-.025)
            local tremble=(su>0 and su<1) and sin(k.age*(k.broken and 74 or 98))*sin(pi*su)*math.exp(-3.4*su) or 0.
            local ms=mag*s
            b.Hull.position=b.Hull.position+V(k.dx*.30*ms*push,-(k.broken and .142 or .062)*ms*push,k.dz*.30*ms*push)
            local pitch=k.dz*10.5*push*ms-2.4*tremble*ms
            local yaw=-k.side*7.*push*ms
            local roll=k.dx*11.*push*ms+2.8*tremble*ms
            b.Hull.rotation=Q(pitch,yaw,roll)*b.Hull.rotation
            b.Mantle.rotation=Q(pitch*.3,yaw*.3,roll*.25)*b.Mantle.rotation
            local wL=k.side<0 and 1 or k.side==0 and .5 or .18
            local wR=k.side>0 and 1 or k.side==0 and .5 or .18
            local lPitch=(-34*push+12*rebound)*wL*ms+9*tremble*wL*s
            local rPitch=(-34*push+12*rebound)*wR*ms+9*tremble*wR*s
            b.RuffL.rotation=Q(lPitch,6*push*wL*ms,0)*b.RuffL.rotation
            b.RuffR.rotation=Q(rPitch,-6*push*wR*ms,0)*b.RuffR.rotation
        end
    end
    for j,leg in ipairs(a.spec.legs) do step(a,j,leg,moving,1,stride,dt) end
end

function A:pose(dt)
    if self.wreck then
        for _,joint in ipairs(self.wreck) do
            local body=joint.body
            joint.bone.node:SetWorldTransform(body:LocalToWorld(-joint.offset),body.worldRotation)
        end
        return
    end
    -- Let the last impulse settle before parking the whole rig, optics included.
    if self.defeated and self.recoil>=1. then return end
    self.strike=min(1.,self.strike+dt)
    self.recoil=min(1.,self.recoil+dt)
    self.t=self.t+dt*(self.defeated and (1.-self.recoil)^2 or 1.)
    local hit=pulse(self.recoil,.09,.38)-.21*pulse(self.recoil-.29,.096,.256)
    if self.kind=="Sailhart" then sailhart(self,dt,hit)
    elseif self.kind=="Pursuer" then pursuer(self,dt,hit)
    elseif self.kind=="Caiman" then caiman(self,dt,hit)
    elseif self.kind=="Keeper" then keeper(self,dt,hit) end
end

function A:cuePoint(kind)
    local b=self.bone
    if kind=="tap" or kind=="retap" then
        local left=kind=="tap"
        local p=(left and b.PinnaL or b.PinnaR):LocalToWorld(self.spec.jaw(left and -1 or 1,.42))
        return V(p.x,self:floor(p)+.028,p.z)
    elseif kind=="vent" or kind=="purge" then
        local side=kind=="vent" and -1 or 1
        return (side<0 and b.RuffL or b.RuffR):LocalToWorld(self.spec.funnel(side,1))
    elseif kind=="graze" then return b.Skull:LocalToWorld(V(0,0,.49))
    elseif kind=="filter" then return b.Jaw.worldPosition
    elseif kind=="sweep" then return b.Lantern.worldPosition
    elseif kind=="listen" or kind=="trim" or kind=="gauge" then return b.Skull.worldPosition end
    return self.node.worldPosition
end

-- The test and combat share the same octree path. A decal is not a physical part.
---@param scene Scene
---@param ray Ray
function A.pick(scene,ray,range)
    local oct=scene:GetComponent("Octree")
    local hit=oct:RaycastSingle(ray,RAY_TRIANGLE,range,DRAWABLE_GEOMETRY,0x200000)
    local function solid(node)
        return node and (node:HasComponent("AnimatedModel") or node.name=="Lock" or node.name:match("^Scute"))
    end
    local n=hit and hit.node
    if not n then return end
    -- Some effects have all view bits set. Their native sprite type isn't exposed to Lua.
    -- Keep pooled emitters live, filter by Node and retain the nearest engine sub-object.
    if not solid(n) then
        hit=nil
        for _,h in ipairs(oct:Raycast(ray,RAY_TRIANGLE,range,DRAWABLE_GEOMETRY,0x200000)) do
            if solid(h.node) and (not hit or h.distance<hit.distance) then hit=h end
        end
        if not hit then return end
        n=hit.node
    end
    local skin=n:GetComponent("AnimatedModel")
    if skin and hit.subObject>=0 and hit.subObject<skin.skeleton.numBones then
        return hit,skin.skeleton:GetBone(hit.subObject).name
    end
    return hit,n.name
end

-- Hip boxes cover empty space inside the bent frame. When looking into a socket,
-- repeat the engine's skeletal raycast using just the accessible service panels.
-- Restore masks before returning, including on a miss.
---@param ray Ray
---@param hit RayQueryResult
function A:service(ray,hit)
    if self.defeated or self.rider then return end
    local sk=self.mesh.skeleton
    local first=sk:GetBone(hit.subObject).name
    if first:find("^Plate") then return end
    local valid={}
    local narrow=false
    for i,part in ipairs(self.spec.plates) do
        if not self.spent[i] then
            local name=(self.unclad[i] and "Tank" or "Plate")..i
            local node=self.bone[name]
            local d=node.worldPosition-ray.origin --[[@as Vector3]]
            if node.worldDirection:DotProduct(ray.direction)< -.198 and d:DotProduct(ray.direction)>0.
                and ray:Distance(node.worldPosition)<.778*part[4] then
                valid[name]=true
                narrow=true
            end
        end
    end
    if not narrow then return end
    local old={}
    for i=0,sk.numBones-1 do
        local b=sk:GetBone(i)
        if not valid[b.name] and b.collisionMask~=0 then
            old[i]=b.collisionMask
            b.collisionMask=0
        end
    end
    local result,name=A.pick(self.node.scene,ray,hit.distance+2.83)
    for i,v in pairs(old) do sk:GetBone(i).collisionMask=v end
    if result and result.node==self.node and valid[name] then return result,name end
end

function A:check()
    local info={}
    for i,v in ipairs(self.spec.plates) do
        local bone=self.bone["Plate"..i]
        local d=bone.worldDirection
        local hit,name=A.pick(self.node.scene,Ray(bone.worldPosition+d*1.18*v[4],-d),2.61)
        info[#info+1]="plate"..i.."="..(hit and (name.."@"..hit.subObject) or "none")
    end
    for i=1,self.spec.legsN do
        local foot=self.bone["Hoof"..i]
        if foot then
            local q=foot.worldPosition
            info[#info+1]=string.format("foot%d=%.3f",i,q.y-self:floor(q)-(self.kind=="Keeper" and .267 or shoeHeight))
        end
    end
    return string.format("VH/RIG %s bones=%d decals=%s %s",self.kind,self.mesh.skeleton.numBones,
        tostring(M.atlas:IsReady()),table.concat(info," "))
end

---@param herd WildMachine[]
function A.wake(scene,land,herd)
    M.prepare()
    local root=scene:GetChild("Menagerie")
    for _,key in ipairs(species.names) do
        local body=root:GetChild(key)
        if body then herd[#herd+1]=A.new(body,key,land,key=="Pursuer" and 2 or #herd+1) end
    end
end
return A
