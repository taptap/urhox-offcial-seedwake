-- What the crab does in the fight. Every blockade plate asks for one skill of the
-- voyage and takes three good answers. The third is always the hardest.
--   1  raise the parasol into a swing, or roll through it, and strike back.
--      Last: a sweep that runs straight into a slam.
--   2  sidestep the lines of steam and shoot the lamp that opens behind them.
--      One line, two lines, then three lines twice in a row.
--   3  jump the shock ring and cleave the shell while the claws are stuck.
--      One ring, two rings, then a sweep in front of the slam.
-- Interlock owns armour, weapons and progress. All functions here take its table d.
local V,Q=Vector3,Quaternion
local L=require "Game.Lampworks"
local min,max,abs,sin,pi=math.min,math.max,math.abs,math.sin,math.pi
local M={notch=60.}
local deck=2.03
local door=V(-26,2.07,197.8)
local home=door+V(0,0,7.7)
local perch=V(-34,2,205)
-- Places to vent from. It picks the one farthest from the player.
local corners={V(-26,2,206.4),V(-34.6,2,199.),V(-17.4,2,199.)}
local reach={steam=1.62,ring=.52,scald=4.35}

local function planar(v) return V(v.x,0,v.z) end
local function gapXZ(a,b) return planar(a-b).length end
local function unit(v)
    local d=planar(v)
    return d.length<.001 and V.FORWARD or d:Normalized()
end
local function facing(g,at)
    return unit(at-g.player:point()):DotProduct(Q(g.orbit.yaw,V.UP)*V.FORWARD)
end
local function onDeck(point) return point.x>-38.9 and point.x< -13.1 and point.z>186.6 and point.z<212.4 end
local function clampDeck(point)
    return V(max(-38.6,min(-13.4,point.x)),2.,max(187,min(212,point.z)))
end
local function ratio(t,d) return min(1.,max(0.,t)/max(.01,d or 1.)) end

-- 1, 2 or 3: how many notches of the current plate are already gone, plus one.
function M.round(d) return max(1,min(3,4-math.ceil(d.armor/M.notch-.001))) end
function M.limit(d) return max(0.,(math.ceil(d.armor/M.notch-.001)-1)*M.notch) end
-- The shell only opens after the right answer.
function M.open(d)
    return d.phase==1 and d.mode=="recover" or d.phase==2 and d.mode=="vent" or d.phase==3 and d.mode=="stuck"
end

-- Share of a hit that goes through, and whether it breaks the notch outright.
function M.share(d,kind,strike)
    if not M.open(d) then return .25,false end
    if d.phase==1 then return d.parry and 1.5 or 1.,false end
    if d.phase==3 then return .5,kind=="sword" and strike=="Plunge" end
    return .25,false
end

---@param g ArkSession
function M.attach(d,g,works)
    d.rings,d.spots,d.vents,d.jets={},{},{},{}
    for i=1,2 do d.rings[i]={node=works:ring("ShockRing"..i),r=0.,live=false} end
    for i=1,12 do d.spots[i]=g.fx:spot() end
    for i=1,3 do
        local a=works:lamp("Vent"..i,door,1.06)
        a.title,a.first,a.last="lamp.vent",12,12
        a.live=function() return d.active and d.mode=="vent" and d.vent==i end
        a.hit=function() M.lampHit(d,g,a) end
        d.vents[i]=a
        g.signals:add(a)
    end
end

function M.clear(d)
    for _,ring in ipairs(d.rings) do ring.live,ring.wait,ring.node.enabled=false,nil,false end
    for _,spot in ipairs(d.spots) do spot.node.enabled=false end
    d.jets,d.vent,d.scaldCool,d.spot={},nil,0.,nil
end

-- The fight stops for any reason. Nothing may keep steaming or rolling.
function M.halt(d,g)
    M.clear(d)
    for i=1,4 do g.fx:loop("Scald"..i,door,false) end
    d.running=false
end

local function retire(d,g)
    local q=g.player:point()
    local best,far=corners[1],-1.
    for _,at in ipairs(corners) do
        local gap=gapXZ(at,q)
        if gap>far then best,far=at,gap end
    end
    d.spot=best
    d:state(g,"retire",2.9)
end
M.retire=retire

local function windup(d,g,kind,q,root,chained)
    local dir=unit(q-root)
    local round=M.round(d)
    d.aimDir=dir
    d.swingDir=d.attacks%4<2 and 1 or -1
    if kind=="sweep" then
        d.mark=root+dir*2.35
        d.radius=3.75
        d:state(g,"sweep",d.phase==3 and 1.12 or 1.42-.14*round)
    else
        d.mark=clampDeck(root+dir*min(gapXZ(root,q),6.))
        d.radius=3.2
        d:state(g,"slam",chained and 1.04 or d.phase==3 and 1.62-.1*round or 1.7-.1*round)
    end
    d.chained=chained
    g:effect("windup",g.herd[3].bone.Hull.worldPosition,V.UP,kind=="slam" and 3 or 2)
    if chained then g.report("VH/CHAIN sweep -> slam, new mark locked") end
end

-- One, two or three lines of steam. The gap between two lines is always wide
-- enough to stand in.
local fans={{0.},{-15.,15.},{-29.,0.,29.}}
local function steam(d,g,q,root,again)
    local dir=unit(q-root)
    d.aimDir=dir
    d.jets={}
    local first=max(3.1,gapXZ(root,q)-4.9)
    for _,angle in ipairs(fans[M.round(d)]) do
        local axis=Q(angle,V.UP)*dir
        for i=0,3 do
            local at=root+axis*(first+2.5*i)
            if onDeck(at) then d.jets[#d.jets+1]={at=V(at.x,deck,at.z),delay=.1*i} end
        end
    end
    d.again=again
    d:state(g,"steam",again and 1.1 or 1.7-.1*M.round(d))
    g:effect("windup",g.herd[3].bone.Hull.worldPosition,V.UP,3)
end

local function showJets(d,progress)
    for i,spot in ipairs(d.spots) do
        local jet=d.jets[i]
        local on=progress~=nil and jet~=nil and not jet.done
        spot.node.enabled=on or false
        if on then spot:set(jet.at+V.UP*.05,reach.steam,progress) end
    end
end

-- Things the player can do about a hit: be elsewhere, roll through it, hold the
-- parasol towards it.
local function braced(d,g,from)
    return g.hero.carry.blocking and facing(g,from)>.12
end

local function jetBursts(d,g,jet)
    local q=g.player:point()
    jet.done=true
    g.fx:burst("Relief",jet.at,1.05)
    g.fx:burst("Hiss",jet.at+V.UP*.1,.9)
    g.fx:disc(jet.at+V.UP*.06,V(1.9,1.16,.5),reach.steam*1.15,.36)
    if g.sound then g.sound:emit("scatter",jet.at,.34,.7) end
    if gapXZ(jet.at,q)>reach.steam+.12 or q.y-deck>1.25 then return end
    if d.evading then d.evadeCount=(d.evadeCount or 0)+1
    elseif braced(d,g,g.herd[3].node.worldPosition) then
        d.blockCount=(d.blockCount or 0)+1
        d.flash,d.parry=.55,false
        g.player.knock=unit(q-g.herd[3].node.worldPosition)*3.
        g.report("VH/BLOCK attack=steam")
    else d:hurt(g,15,false) end
end

local function launch(d,g,at)
    for i,ring in ipairs(d.rings) do
        ring.live,ring.wait=false,nil
        if i==1 or M.round(d)==2 then ring.wait,ring.at,ring.r,ring.hit=(i-1)*.62,at,1.2,false end
    end
    g.report("VH/RING at="..at:ToString().." count="..(M.round(d)==2 and 2 or 1))
end

-- The rings run on while the crab is already stuck, so they have their own clock.
local function rings(d,g,dt)
    for _,ring in ipairs(d.rings) do
        if ring.wait then
            ring.wait=ring.wait-dt
            if ring.wait<=0. then
                ring.wait,ring.live=nil,true
                g.fx:disc(ring.at+V.UP*.06,V(2.7,1.1,.2),13.,1.3)
                if g.sound then g.sound:emit("plunge",ring.at,.62,.7) end
            end
        end
        if ring.live then
            ring.r=ring.r+dt*9.2
            local q=g.player:point()
            local gap=gapXZ(q,ring.at)
            if not ring.hit and abs(gap-ring.r)<reach.ring then
                ring.hit=true
                if q.y-deck>.3 then
                    d.leaps=(d.leaps or 0)+1
                    g.report(("VH/LEAP ring r=%.2f height=%.2f"):format(ring.r,q.y-deck))
                elseif d.evading then d.evadeCount=(d.evadeCount or 0)+1
                else d:hurt(g,17,false) end
            end
            if ring.r>13. then ring.live=false end
        end
        ring.node.enabled=ring.live
        if ring.live then ring.node:SetWorldTransform(ring.at+V.UP*.12,Q(90,V.RIGHT),ring.r) end
    end
end

-- Live steam keeps the blade out of the second round.
local function scald(d,g,dt)
    d.scaldCool=max(0.,(d.scaldCool or 0.)-dt)
    local a=g.herd[3]
    -- Whoever broke the first plate still stands next to it. Leave time to back off.
    local hot=d.phase==2 and d.clock-(d.plateAt or -9.)>2.3
    for i=1,4 do
        local side=Q(i*90.+45.,V.UP)*V(0,0,2.5)
        g.fx:loop("Scald"..i,a.node:LocalToWorld(side)+V.UP*.25,hot,"Backwash")
    end
    if not hot or d.scaldCool>0. or d.evading then return end
    local root,q=a.node.worldPosition,g.player:point()
    if gapXZ(root,q)<reach.scald and q.y-deck<2.6 then
        d.scaldCool=1.25
        g.fx:burst("Relief",q+V.UP*.4,1.2)
        if d:hurt(g,7,false) then g.player.knock=unit(q-root)*9.2 end
        d:tell("duel.hot",2.2)
    end
end

-- A mark on the floor resolves against the player at the end of its wind-up. The
-- disc on the floor and the area that hurts are the same circle.
local function attack(d,g)
    local name=d.mode
    local a=g.herd[3]
    local q,root=g.player:point(),a.node.worldPosition
    local gear=g.hero.carry
    d.lastAttack=name
    d.warn=0.
    a.strike=0.
    if name=="slam" then a.hammer,a.brace=0.,.86
    else a.broadside,a.brace=d.swingDir*.95,.45 end
    g:effect("impact",d.mark+V.UP*.08,V.UP,d.radius)
    local dist=gapXZ(d.mark,q)
    local inside=dist<=d.radius
    local heavy=name=="slam"
    local rest=heavy and 1.75 or 1.35
    d.parry=false
    if inside and d.evading then
        d.evadeCount=(d.evadeCount or 0)+1
        g.report(("VH/EVADE attack=%s gap=%.2f"):format(name,dist))
        rest=heavy and 1.85 or 1.55
    elseif inside and braced(d,g,root) then
        d.parry=d.guardLive and d.guarding<=.34
        gear.motion:play("Block",d.parry)
        d.flash=.55
        d:contact(g,gear.weapon.node:LocalToWorld(V(0,0,.748)),.82,d.parry)
        d.blockCount=(d.blockCount or 0)+1
        g.orbit.jiggle=d.parry and .48 or .64
        g.player.knock=unit(q-root)*(heavy and 4.8 or 3.2)
        if d.parry then
            if g.sound then g.sound:emit("spring",nil,.41,1.43) end
            g.report("VH/PARRY quick counter")
        end
        g.report(("VH/BLOCK attack=%s parry=%s live=%.3f"):format(name,tostring(d.parry),d.guarding))
        rest=d.parry and 2.45 or heavy and 1.85 or 1.45
    elseif inside then d:hurt(g,heavy and 26 or 18,heavy)
    else
        d.misses=(d.misses or 0)+1
        g.report(("VH/KEEPER whiff attack=%s dist=%.2f"):format(name,dist))
        rest=heavy and 2.05 or 1.6
    end
    if d.phase==3 and (heavy or d.parry) then
        -- A parried sweep jams the claws just as well, without the ring.
        if heavy then launch(d,g,V(d.mark.x,deck,d.mark.z)) end
        d:state(g,"stuck",heavy and 3.25 or 2.7)
        return
    end
    d:state(g,"recover",rest)
    -- The leading claw plants before the other one falls. A quick counter after a
    -- parry still fits in between.
    if not heavy and M.round(d)==3 and g.hp>0 then
        d.follow=true
        d.duration=.5
    end
end

-- The pressure wave of a cleave reaches a little past the blade, and the disc
-- on the floor shows how far. Nil when the shell is out of reach.
---@return Vector3|nil,Vector3|nil
function M.cleave(d,g)
    if d.mode~="stuck" then return end
    local q,root=g.player:point(),g.herd[3].node.worldPosition
    g.fx:disc(q+V.UP*.07,V(2.2,1.5,.42),2.7,.34)
    local gap=require("Game.KeeperBody").clearance(g)
    if not gap or gap>1.9 or facing(g,root)<.3 then return end
    local dir=unit(root-q)
    return q+dir*(max(0.,gap)+.45)+V.UP*1.05,-dir
end

-- The lamp behind the steam. A clean arrow takes the notch.
function M.lampHit(d,g,a)
    if d.mode~="vent" then return end
    local axis=(g.orbit.camera.node.worldPosition-a.at):Normalized()
    g.report(("VH/VENT lamp=%d round=%d t=%.2f"):format(d.vent,M.round(d),d.time))
    d.vent=nil
    d:wound(g,"bow",a.at,axis,1.,M.notch,true)
end

-- The three lamps sit on the boilers and on top of the shell.
local function carryLamps(d,g)
    local a=g.herd[3]
    d.vents[1].at=a.bone.RuffL:LocalToWorld(a.spec.funnel(-1,.62))+V.UP*.55
    d.vents[2].at=a.bone.RuffR:LocalToWorld(a.spec.funnel(1,.62))+V.UP*.55
    d.vents[3].at=a.bone.Mantle:LocalToWorld(V(0,1.62,.42))
end

---@param g ArkSession
function M.fight(d,g,dt)
    if not d.active or d.cleared or g.hp<=0 then
        d.warn=0.
        if d.running then M.halt(d,g) end
        return
    end
    d.running=true
    local q,root=g.player:point(),g.herd[3].node.worldPosition
    local gap=gapXZ(root,q)
    d.clock,d.time=d.clock+dt,d.time+dt
    d.noticeTime=max(0.,(d.noticeTime or 0.)-dt)
    d.armorHit=max(0.,(d.armorHit or 0.)-dt)
    d.flinchCool=max(0.,(d.flinchCool or 0.)-dt)
    if abs(q.z-200)>18 or abs(q.x+26)>21 or q.y<.4 then
        d.outside=d.outside+dt
        if d.outside>2.2 or q.y<.4 then g.journey:recover(g) return end
    else d.outside=0. end
    carryLamps(d,g)
    rings(d,g,dt)
    scald(d,g,dt)
    local u=ratio(d.time,d.duration)
    local n=d.mode
    if n=="approach" then
        if d.phase==2 then retire(d,g)
        elseif d.time>=.9 and gap<=6.35 then
            d.attacks=(d.attacks or 0)+1
            local sweeping
            if d.phase==1 then sweeping=d.attacks%2==1 else sweeping=M.round(d)==3 end
            windup(d,g,sweeping and "sweep" or "slam",q,root,false)
        end
    elseif n=="sweep" or n=="slam" then
        d.warn=max(.05,u)
        if u>=1. then attack(d,g) end
    elseif n=="retire" then
        local there=gapXZ(root,d.spot)<.75
        if u>=1. or there and d.time>1.15 then steam(d,g,q,root) end
    elseif n=="steam" then
        showJets(d,max(.05,u))
        if u>=1. then d:state(g,"burst",.62) end
    elseif n=="burst" then
        for _,jet in ipairs(d.jets) do
            if not jet.done and d.time>=jet.delay then jetBursts(d,g,jet) end
        end
        showJets(d,1.)
        if u>=1. and M.round(d)==3 and not d.again then steam(d,g,q,root,true)
        elseif u>=1. then
            d.jets={}
            showJets(d)
            d.vent=M.round(d)
            d:state(g,"vent",4.4-.3*M.round(d))
            if g.sound then g.sound:emit("spring",d.vents[d.vent].at,.42,.8) end
        end
    elseif n=="vent" then
        if u>=1. then
            d.vent=nil
            retire(d,g)
        end
    elseif u>=1. then
        -- flinch, recover, stuck and break all end here
        if d.follow and gap<=7. then
            windup(d,g,"slam",q,root,true)
        else
            d.parry=false
            if d.phase==2 then retire(d,g) else d:state(g,"approach",.8) end
        end
    end
end

-- Movement and pose of the crab in every state. It walks into a 3.4-4.5 m
-- exchange band, announces from a locked bearing and never teleports the player.
function M.drive(d,g,w,dt)
    local a,p=w.animal,g.player
    local root,q=a.node.worldPosition,p:point()
    w.event,w.winding,w.retreat="",0.,0.
    a.weight,a.activity,a.progress=0.,"",0.
    a.listen,a.brace,a.nod,a.broadside,a.hammer=0.,0.,0.,0.,0.
    local dir=unit(q-root)
    local gap=gapXZ(q,root)
    if d.cleared or d.phase>3 or g.journey.step>=13 then
        a:signal(-1)
        w:move(dt,perch,q,2.6,p,3.)
        return
    end
    if not d.active then
        a:signal(0)
        w:move(dt,home,q,gapXZ(home,root)>.6 and 4.8 or 0.,p,3.1)
        return
    end
    local n=d.mode
    local u=ratio(d.time,d.duration)
    local goal,speed,look=root,0.,q
    local ahead=root+(d.aimDir or dir)*10.
    -- Amber lamps in the face: the shell is open.
    a:signal((n=="break" or M.open(d)) and 1 or 2)
    if n=="approach" then
        a.brace,a.nod=.22,.16
        if gap>4.6 then goal,speed=q-dir*4.2,5.4 end
    elseif n=="flinch" then
        goal,speed=root-dir*1.15,3.1*(1.-u)
        a.brace=.38*(1.-u)
    elseif n=="retire" then
        a.brace,a.nod=.16,.1
        goal,speed=d.spot,7.4
    elseif n=="sweep" then
        look=ahead
        a.brace,a.nod,a.broadside=.58*u,.14*u,-d.swingDir*.68*u
    elseif n=="slam" then
        look=ahead
        a.hammer,a.brace,a.nod=(d.phase==3 and 1.42 or 1.18)*u,.72*u,.22*u
    elseif n=="steam" or n=="burst" then
        look=ahead
        a.activity,a.weight,a.progress="vent",min(1.,.35+u),n=="steam" and .33 or .64
        a.brace,a.nod=.3+.25*u,.12
    elseif n=="vent" then
        look=ahead
        a.activity,a.weight,a.progress="vent",1.,(d.time*.55)%1.
        a.brace,a.nod=.34,.3
    elseif n=="recover" then
        if d.lastAttack=="slam" then
            a.hammer,a.brace,a.nod=.14*max(0.,1.-d.time/.25),.78*(1.-u),.28*(1.-u)
        else
            a.broadside=d.time<.34 and d.swingDir*sin(pi*d.time/.34)*.9 or 0.
            a.brace=.42*(1.-u)
        end
    elseif n=="stuck" then
        -- Both claws in the floor. It strains twice before it comes free.
        look=ahead
        local pull=sin(pi*min(1.,max(0.,u-.55)/.45)*2.)^2
        a.brace,a.nod=1.02-.3*pull,.42-.2*pull
        a.broadside=.1*pull*sin(d.time*23.)
    elseif n=="break" then
        a.brace,a.nod,a.broadside=.14,.55,.14*sin(d.clock*2.6)
    end
    w:move(dt,clampDeck(goal),look,speed,p,3.05)
end

-- Where to look and what to do. Text ids, so the interface can show the keys.
---@return Vector3,string
function M.guide(d,g)
    local n=d.mode
    local root=g.herd[3].node.worldPosition
    if n=="slam" or n=="sweep" then return d.mark,"duel."..(d.chained and "chain" or n) end
    if n=="steam" or n=="burst" then return root+V.UP*2.,"duel.steam" end
    if n=="vent" and d.vent then return d.vents[d.vent].at,"duel.lamp" end
    if n=="stuck" then return root+V.UP*2.,"duel.cleave" end
    if n=="recover" and d.phase==1 then return root+V.UP*2.,"duel.opening" end
    return root+V.UP*2.,"duel.how"..min(3,d.phase)
end
M.centre,M.home,M.perch=door,home,perch
return M
