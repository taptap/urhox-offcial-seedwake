-- Choreograph the pilot on a rail, but drive the bells, sails, capstans and
-- lighthouse with the same mechanisms that respond to the player in the game.
local V,Q=Vector3,Quaternion
local sin,cos,min,max=math.sin,math.cos,math.min,math.max
local Meadow=require "Game.Meadow"
local deckY=require("Game.Links").deckY
local dt=1/60
local B={}
local function smooth(a,b,x)
    local q=min(1.,max(0.,(x-a)/(b-a)))
    return q*q*(3-2*q)
end
local function softMax(a,b,r)
    return max(a,b)+max(0.,r-math.abs(a-b))^2/(4.*r)
end

---@param d PVDirector
local function cue(d,name)
    d.report(string.format("VH/CUE %d %s",d.index,name))
end

---@param d PVDirector
function B.new(d)
    local s=d.scene
    d.bloomSpread=d.weather.zone.bloomMultiScaleSizeScale
    local orbit={camera=d.camera,yaw=0.}
    local pilot={active=true,orbit=orbit,pose=d.hero,walk={onGround=true},slide=0.,hold=0.,resonating=0.,speed=0.,bonuses={},
        point=function() return d.hero.actor.worldPosition end}
    local g={scene=s,weather=d.weather,hero=setmetatable({carry={blocking=true}},{__index=d.hero}),network=d.network,herd=d.herd,age=0.,hp=100.,bruise=0.,hurt=0.,
        orbit=orbit,player=pilot,flowers={track=false},report=d.report,homeward=require("Game.Homeward").new(s),
        fx=require("Game.Surge").new(s,d.weather),damage=require("Game.Fracture").new(s,d.herd,d.report),
        sentries={[3]=require("Game.Sentry").new(s,d.herd[3],3)},pressure=require("Game.Pressure").new(s),
        dial=require("Game.Resonance").new(s),journey=require("Game.Voyage").new(s,d.hero.actor.worldPosition)}
    -- The story logic asks these as well. On the rail nothing is aimed at, fought or
    -- picked up. She only walks over the treads: the shield counts as raised, the cords as cut.
    g.signals={armed=true,clock=0.,chartTime=-9.,lit={},byId={},target=function() end,countPair=function() return 2 end}
    g.duel={slot=0,stem=true,cleared=true,severed={true,true,true}}
    g.gather={take=function() end}
    g.puffers={}
    g.song={completed=0}
    function g:effect(kind,pos,dir,value) self.fx:play(kind,pos,dir,value) end
    -- Leave phone vibration and camera shake to interactive play.
    function g:feedback(kind,pos) self.fx:play(kind,pos,V.UP,1) end
    return g
end

local season={[0]="dive","dusk","dusk","storm","storm","dive","dive","dive","dive","dive","dive","dive","dive","night","night"}
local stages={[0]=1,1,1,5,7,7,7,9,11,12,12,12,13,15,16}
---@param d PVDirector
function B.cut(d)
    local w,i,g=d.weather,d.shot,d.cast
    d.report(string.format("VH/TAKE S%d first=%d pre=%d time=%s",i,d.start,-d.frame,season[i]))
    w:choose(season[i],true)
    w:exposure(true)
    -- Wet metal needs a tighter halo so that a travelling glint doesn't
    -- wash across the rider or the next step. Keep the scene's HDR gain.
    local metal=i==3 or i==10 or i==11
    w.zone.bloomMultiScaleSizeScale=d.bloomSpread*(metal and .32 or 1.)
    if GetPlatform()=="Windows" then
        for _,lamp in ipairs({d.edge,d.bounce}) do
            lamp.punctualLight=not metal
            lamp.radius=metal and 1.17 or 0.
            lamp.softRadius=metal and .31 or 0.
        end
    end
    w.pulseTime=99.
    w.sun.shadowCascade=CascadeParameters(17,56,156,420,.87)
    w.cloud.viewSampleCountScale=2.5
    w.cloud.tracingMaxDistance=100000.
    w.cloud.perSampleAtmosphereTransmittance=true
    w.cloud.shadowSampleCountScale=1.84
    w.zone.ssgiIntensity=1.05
    g.damage.trails:reset()
    g.fx:clear()
    local j=g.journey
    j.step,j.timer,j.gust=stages[i],0.,0.
    j.key=i>=8
    j.seed.enabled=not j.key
    d.hero.pitch,d.hero.yaw,d.hero.charging=0.,0.,0.
    d.hero.touching=true
    if i==14 then
        g.homeward.count=3
        for _,ship in ipairs(g.homeward.boats) do ship:SetDeepEnabled(true) end
    end
    if i==3 then w.wet=0. end
    if i==4 then g.damage:open() end
    if i>=9 and i<=12 then
        g.pressure:prime(g)
        -- Partial takes may start after one or more discharges.
        while g.pressure.count<i-9 do
            g.pressure.pending=g.pressure:nextValve()
            g.pressure:discharge(g)
        end
        g.sentries[3]:reset()
    end
    for _,a in ipairs(d.herd) do
        a.speed,a.lean,a.nod,a.t,a.cycle=0.,0.,0.,15.,.13
        a.activity,a.weight,a.progress,a.guide="",0.,0.,nil
        a.rider=false
        a:signal(0)
    end
    if i==3 then
        d.herd[1]:signal(-1)
        d.herd[1].rider=true
        d.herd[4]:signal(-1)
    end
    for _,sim in ipairs(d.hero.sims) do sim:ResetDynamics() end
    w.capture.captureSource=SKY_CAPTURE_ATMOSPHERE
    -- Keep the cloud reflection in phase with the bolt instead of holding
    -- one bright sample until the next multi-frame sky capture completes.
    w.capture.timeSliced=season[i]~="storm"
    require("Game.Orchard").aerial(season[i]~="dive")
    w.capture:RequestCapture()
end

---@param d PVDirector
---@param pos Vector3
local function explorer(d,pos,yaw,pose,speed,tilt)
    local h,p=d.hero,d.cast.player
    if tilt and tilt~=0. then h:stroke(pos,Q(yaw,V.UP),tilt)
    else h.actor:SetWorldTransform(pos,Q(yaw,V.UP)) end
    h:animate(dt,pose,speed,d.weather.storm)
    p.speed,p.yaw,p.submerged,p.depth=speed,yaw,pose=="Dive",-pos.y
    p.walk.onGround=h.touching
end

---@param d PVDirector
local function crossing(d,t)
    local g=d.cast
    local returning=d.shot==14
    g.journey.up=returning
    if returning then
        d.weather.zone.tonemapExposure=.38
        d.network:elevate(119.)
        d.network:illuminate(14.+t,V(-.093,.181,-1.))
    elseif d.index==174 then cue(d,"sailcloth") end
    g.journey.elapsed=returning and 30.+t or t
    g.homeward:sail(g)
    explorer(d,returning and d.network.position+V.UP*.145 or V(-25.,25.026,-264),0.,"Ground",0.)
end

---@param d PVDirector
local function reed(d,t)
    local a,g=d.herd[1],d.cast
    local x,z=-29.657-.311*min(t,3.48),-239.17+min(t,3.48)*1.618
    local pos=V(x,a:floor(V(x,22,z)),z)
    explorer(d,pos,-10.27,t>=3.16 and t<4.93 and "Resonate" or "Ground",t<3.48 and 1.635 or 0.)
    if t<3.48 then g.pressure:sample(g,pos) end
    if d.frame==220 then
        g:feedback("resolve",pos+V.UP*.93)
        cue(d,"wind")
    end
    g.journey.step=3
    g.journey.timer=max(0.,t-3.67)*.71
    local pace=min(t,5.89)
    local point=V(-36.85+.32*pace,19.78,-217.1-.153*pace)
    a.node:SetWorldTransform(V(point.x,a:floor(point),point.z),Q(119.+17.*smooth(5.,7.,t),V.UP))
    a.speed=t<5.89 and .395 or 0.
    a.nod=.74*(1.-smooth(5.19,5.76,t))
    a.activity,a.progress,a.weight="trim",smooth(4.37,7.5,t),1.
    if d.frame==346 then a:signal(-1) cue(d,"sail") end
    a:pose(dt)
end

---@param d PVDirector
local function chase(d,t)
    local a,b,h,w=d.herd[1],d.herd[4],d.hero,d.weather
    w.zone.tonemapExposure=.432
    w.fixedTime=8.6+t
    w.storm=.136+.864*smooth(.0,1.591,t)
    w.targetStorm=w.storm
    local z=-169.+13.17*t
    local x=-26.43-.68*sin(t*1.36)
    a.node:SetWorldTransform(V(x,a:floor(V(x,12,z)),z),Q(-4.03*cos(t*1.36),V.UP))
    a.lean=sin(t*1.36)*.44
    a.speed=13.17
    a:pose(dt)
    local chaseX=-23.9+.53*sin(t*2.11)
    local chaseZ=z-5.12+3.55*smooth(2.88,6.717,t)-3.31*smooth(7.,9.73,t)
    b.node:SetWorldTransform(V(chaseX,b:floor(V(chaseX,12,chaseZ)),chaseZ),Q(4.83*cos(t*2.11),V.UP))
    b.speed=13.17+1.27*cos(t*1.3)
    b:pose(dt)
    local saddle=a.bone.Saddle
    local q=saddle.worldRotation
    h.actor:SetWorldTransform(saddle.worldPosition-q*V(0,.873,0),q)
    h.touching=false
    h:animate(dt,"Saddle",a.speed,w.storm)
    local g=d.cast
    g.player.mode="gallop"
    g.homeward:light(g)
    if d.frame==505 then g:feedback("engage",saddle.worldPosition) cue(d,"gust") end
    g.journey.gust=min(1.,max(0.,(d.frame-505)/43.))
    if d.frame==548 then
        g.damage:open()
        g:effect("unfurl",g.damage.lastHit,V.UP,1)
        g:feedback("resolve",g.damage.lastHit)
        cue(d,"unfurl")
    end
end

---@param d PVDirector
local function dive(d,t)
    local h,w,a=d.hero,d.weather,d.herd[2]
    w.fixedTime=t+19.36
    w.zone.tonemapExposure=.346-.418*smooth(2.79,3.92,t)
    w.storm=1.-.354*smooth(3.17,5.12,t)
    w.targetStorm=w.storm
    w.targetDive=smooth(2.94,4.35,t)
    -- Lateral outflow after the breach clears the receiving pool.
    if d.frame<0 then
        for _,piece in ipairs(d.cast.damage.scutes) do
            local body=piece.rigid
            local p=body.position
            local x=p.x+26.
            if p.z>-28. and p.z<19. and math.abs(x)<6.93 then
                local side=x>0. and 1. or -1.
                local push=math.max(0.,8.2-side*body.linearVelocity.x)
                body.active=true
                body:ApplyForce(V(side*push,0.,p.y>10. and 1.43 or 0.)*body.mass*3.6)
            end
        end
    end
    local jump=max(0.,t-.87)
    local brine=max(0.,t-2.927)
    local up=deckY+jump*(4.26-4.905*jump)
    if brine>0 then up=-8.357*(1.-math.exp(-1.958*brine)) end
    local z=-8.79+(t-.87)*(t<.87 and 7.35 or 5.32)+brine*.89
    local pos=V(-25.43+3.28*smooth(3.77,5.68,t)-4.83*smooth(6.,10.83,t),up,z)
    h.touching=t<.87
    explorer(d,pos,15.*smooth(3.8,5.,t)-20.*smooth(5.,8.,t),
        t<.83 and "Ground" or t<2.92 and "Leap" or "Dive",t<.91 and 7.36 or 5.47,
        48.*smooth(2.92,3.17,t)*smooth(4.61,3.24,t))
    if d.frame==176 then
        d.cast:effect("splash",V(pos.x,0.,z),V.UP,1)
        cue(d,"splash")
    end
    local phase=(t-5.54)*3.279
    a.node:SetWorldTransform(V(-26.151+phase,-7.62+.37*sin(2.9*t),21.26-phase*.726),Q(126.,V.UP))
    a.speed=3.83
    a.nod=smooth(4.83,5.787,t)*smooth(6.961,6.017,t)
    if d.frame==318 then a:signal(1) end
    a:pose(dt)
end

---@param d PVDirector
local function bells(d,t)
    local g,i=d.cast,d.shot
    local dial=g.dial
    d.hero.touching=false
    local q
    if i==5 then
        local u=smooth(-.45,2.13,t)
        q=dial.west+V(6.3*(1.-u),.69*smooth(2.81,3.66,t),-1.17*(1.-u))
        explorer(d,q-V.UP*.94,-80.,"Dive",4.56*(1.-smooth(1.14,2.13,t)))
    else
        local across=V(cos(.58),0,sin(.58))
        q=V(-14,-5.15,32)+across*(2.79*t-5.97)
        explorer(d,q-V.UP*.94,56.77,"Dive",2.79)
        local ray=d.herd[2]
        ray.node:SetWorldTransform(V(-17+t,-4.82+.24*sin(2.1*t),38.4),Q(151.,V.UP))
        ray.activity,ray.progress,ray.weight,ray.guide="sweep",t/5.,.85,q
        ray:pose(dt)
    end
    local lit=dial.lit
    local heard=dial:listen(g,q,i==5 and d.frame>=128,i==6,dt)
    if dial.lit>lit then cue(d,"rib"..dial.lit) end
    if heard then
        g:feedback("resolve",dial.buoy[heard].worldPosition)
        if heard==1 then cue(d,"letter") end
    end
    if d.frame==299 then assert(dial.received[i-4],"missed the tidal station") end
end

---@param d PVDirector
local function gallery(d,t)
    local g=d.cast
    d.hero.touching=false
    local z=59.24-11.71*(1.-min(1.,t/3.54))^1.45
    local pos=V(-26.35+.39*sin(1.44*t),-9.56+.17*cos(t*2.17),z)
    explorer(d,pos,12.*smooth(2.65,3.91,t),"Dive",4.9*(1.-smooth(2.23,3.54,t)))
    if d.frame>=0 then
        g.journey:update(g,{use=d.frame==213},dt)
        if d.frame==213 then assert(g.journey.key,"missed the lens") cue(d,"lens") end
    end
    g.dial:gallery(g,pos)
end

---@param d PVDirector
local function foundry(d,t)
    local w,a=d.weather,d.herd[3]
    w.fixedTime=3.367+t
    local z=110.78+t*12.89-6.423*softMax(t-3.756,0.,.321)
    local yp=-10.18+.48*sin(t*1.639)
    -- Surface of the 43-degree conveyor incl. top face thickness, matching SeaCave.
    local floor=-6.758+.932515*(z-159.342)+.8/.73135
    yp=min(2.035,softMax(yp,floor+.501*smooth(166.4,163.2,z),1.63))
    local pitch=-(38.44+8.32*smooth(3.95,4.31,t))*smooth(3.068,3.55,t)*smooth(4.64,4.45,t)
    d.hero.touching=t>=4.64
    explorer(d,V(-25.7+.71*cos(t*1.45)-3.79*smooth(5.,7.94,t),yp,z),-19.*smooth(5.,6.37,t),
        yp>=-1.38 and "Ground" or "Dive",6.386,pitch)
    local shift=smooth(4.63,6.87,t)
    w.zone.tonemapExposure=-.247+shift*.41
    w.zone.autoExposureMinBrightness=1.19-shift*.37
    w.zone.autoExposureMaxBrightness=w.zone.autoExposureMinBrightness
    a.node:SetWorldTransform(V(-26.,2.03,203.),Q(182,V.UP))
    a.nod=.846*(1.-smooth(6.741,8.4,t))
    if d.frame==293 then a:signal(1) end
    a:pose(dt)
end

---@param d PVDirector
local function valves(d,t)
    local i,g=d.shot,d.cast
    local p,w=g.pressure,g.sentries[3]
    if i==9 then
        local u=smooth(.52,1.74,t)
        explorer(d,V(-26-5.87*u,2.031,183.1-.74*u),-97.*smooth(.45,.82,t),"Ground",29.*u*(1.-u))
    elseif i==10 then
        local u=smooth(-.32,.39,t)
        explorer(d,V(-30.66-1.34*u,2.031,189.18+1.02*u),-36.,"Ground",4.2*(1.-u))
    else
        local x=-24.89+min(12.16,4.34*t)
        local turn=(x+18.1)/4.2
        explorer(d,V(x,2.031,194.2+min(1.6,turn*turn*1.6)),90.-27.*turn,"Ground",4.63*(1.-smooth(2.55,2.91,t)))
    end
    local before=p.steps
    if d.frame>=0 and p.count==i-9 then
        p:operate(g,{use=d.frame==25,x=0,z=0},dt)
        if p.steps>before then cue(d,"pad"..p.steps) end
    end
    w:update(dt,g.player,12,p)
    if w.event=="strike" then
        assert(p:outside(g.player:point()),"inside steam perimeter")
        p:discharge(g)
        g:effect(w.event,w.animal:cuePoint(w.event),V.UP,3)
        cue(d,"vent"..p.count)
    end
    w.animal:pose(dt)
    if d.frame==(i==11 and 299 or 179) then assert(p.count==i-8,"missed a capstan") end
end

---@param d PVDirector
local function insert(d,t)
    local g=d.cast
    explorer(d,V(-26.,2.031,216.31),0.,t>.43 and t<2.37 and "Splice" or "Ground",0.)
    g.sentries[3]:update(dt,g.player,13,g.pressure)
    d.herd[3]:pose(dt)
    if d.frame<0 then return end
    g.player.hold=max(0.,g.player.hold-dt)
    g.journey:update(g,{use=d.frame==36},dt)
    if d.frame==88 then assert(g.journey.coreReady,"socket missed") cue(d,"splice") end
end

---@param d PVDirector
local function night(d,t)
    local w,n=d.weather,d.network
    local clear=smooth(.31,3.84,t)
    w.storm=(1.-clear)*.57
    w.targetStorm=w.storm
    w.wet=.873-.167*clear
    w.fixedTime=3.71+t
    w.zone.tonemapExposure=.44-.29*clear
    n:elevate(119.*smooth(1.39,11.47,7.35+t))
    n:illuminate(t-1.21,V(-.093,.181,-1.))
    if d.frame==73 then cue(d,"keel") end
    if t>=4.8 then n:answer(t-4.8,"灯鳐印") end
    if d.frame==288 or d.frame==329 or d.frame==370 then cue(d,"beacon") end
    for j=1,5 do
        local plant=n.lift:GetChild("Gift"..j)
        local first=246+math.floor((j-1)*18.75+.5)
        if d.frame==first then
            plant.enabled=true
            d.cast.fx:burst("Splice",plant.worldPosition,.268)
            d.report(string.format("VH/BLOOM plant=%d f=%d",j,d.index))
        end
        if d.frame>=first then plant.scale=V.ONE*(.009+.398*smooth(first,first+43,d.frame)) end
    end
    explorer(d,n.position+V.UP*.145,159.7,t<1.53 and "Splice" or "Ground",0.)
end

---@param d PVDirector
function B.stage(d,i,t)
    local w,g=d.weather,d.cast
    g.damage.trails:begin(d.scene.elapsedTime+dt)
    w.fixedTime=t+4.706
    g.age=(d.index+180)*dt
    if i>=9 and i<=12 then w.zone.tonemapExposure=.22 end
    if i==0 then explorer(d,V(-25.,25.026,-264),0.,"Ground",0.)
    elseif i==1 or i==14 then crossing(d,t)
    elseif i==2 then reed(d,t)
    elseif i==3 then chase(d,t)
    elseif i==4 then dive(d,t)
    elseif i==5 or i==6 then bells(d,t)
    elseif i==7 then gallery(d,t)
    elseif i==8 then foundry(d,t+2.5)
    elseif i<=11 then valves(d,t)
    elseif i==12 then insert(d,t)
    else night(d,t) end
    if i~=7 and i~=12 then d.network:turn(g.age,i>=13 and 1. or 0.) end
    g.dial:turn(g.age)
    g.pressure:update(g,dt)
end

local fill={[0]=.12,.48,.12,.83,.797,.91,.86,.75,.974,.54,.48,.52,.49,.274,.76}
---@param d PVDirector
function B.after(d)
    local i,g,h=d.shot,d.cast,d.hero
    local limb=h.actor.worldPosition
    local deep=h.state=="Dive"
    if i==1 or i==14 then limb=g.homeward.boats[1].position+V.UP*6. end
    local power=fill[i]
    if i==2 then
        local u=smooth(206,303,d.frame)
        limb=limb:Lerp(d.herd[1].node.worldPosition,u)
        power=.24+.53*u
    elseif i==8 then
        local t=d.frame/60.+2.5
        power=power*smooth(7.01,5.59,t)*(1.+2.36*smooth(5.46,4.26,t))
    end
    local edge,bounce=d.edge,d.bounce
    edge.node.position=limb+V(-1.77,2.883,1.583)
    edge.color=deep and Color(.047,.842,.996) or Color(.4,.742,1.)
    edge.brightness=power*(i==3 and 24. or 15.11)
    bounce.node.position=limb+V(2.189,1.997,-1.241)
    bounce.color=deep and Color(.73,.989,1.) or Color(1.,.743,.49)
    bounce.brightness=power*(i==3 and 12.47 or 8.31)
    if i==0 then
        edge.node.position=V(-35.63,-7.34,11.21)
        edge.color=Color(.18,.87,1.)
        edge.brightness=3.8
        bounce.node.position=V(-37.34,-7.72,9.76)
        bounce.color=Color(1.,.731,.46)
        bounce.brightness=1.42
    elseif i==1 or i==14 then
        local side=i==1 and -1. or 1.
        bounce.node.position=limb+V(-1.8,-.33,3.4*side)
        bounce.color=Color(1.,.57,.26)
        bounce.brightness=i==1 and 24. or 42.
        edge.node.position=limb+V(2.9,3.8,-2.7*side)
    elseif i==8 then
        bounce.node.position=limb+V(1.697,2.281,-1.69)
        bounce.color=Color(.982,.664,.322)
        edge.node.position=limb+V(-1.56,2.27,1.307)
    elseif i==13 then
        edge.node.position=limb+V(1.13,2.34,-1.32)
        edge.brightness=13.2
        bounce.node.position=limb+V(-1.04,1.96,1.49)
        bounce.brightness=7.65
    end
    g.damage:update(dt,h.state=="Dive" and limb or nil)
    g.damage.trails:apply()
    if i>=9 and i<=12 then g.fx:update(dt,g.player,g.sentries[3])
    else
        g.fx:lights(dt)
        g.fx:weather(limb,d.camera.node,d.weather.storm,h.speed>6.,h.state=="Dive",h)
    end
    if d.frame%3==0 then Meadow.wind(d.weather.storm) end
end
return B
