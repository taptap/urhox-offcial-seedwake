-- The Keeper stays alive. Three segments of blockade armor stand between the
-- traveller and the spindle; bow and sword both chip them directly. Movement,
-- dodge, guard and swing timing belong to Game.CombatMove; contact sparks and
-- sound belong to Game.KeeperBody. This module owns progress and the duel.
local V,Q=Vector3,Quaternion
local L=require "Game.Lampworks"
local Ink=require "Game.InkStroke"
local T=require "Game.Text"
local min,max,abs,sin,pi=math.min,math.max,math.abs,math.sin,math.pi
local door=V(-26,2.07,197.8)
local home=door+V(0,0,7.7)
local perch=V(-34,2,205)
-- Leave time for a short combo. If the player stays close, telegraph the
-- next sweep immediately on recovery. Hits can still interrupt by breaking armour.
local ARMOR_MAX=170.
local BREAK_TIME=1.08

local function planar(v) return V(v.x,0,v.z) end
local function planarGap(a,b) return planar(a-b).length end
local function unit(v)
    local d=planar(v)
    return d.length<.001 and V.FORWARD or d:Normalized()
end
local function facing(g,at)
    return unit(at-g.player:point()):DotProduct(Q(g.orbit.yaw,V.UP)*V.FORWARD)
end
local function clampDeck(point)
    return V(max(-38.6,min(-13.4,point.x)),2.,max(187,min(212,point.z)))
end
local function ratio(t,d) return min(1.,math.max(0.,t)/max(.01,d or 1.)) end
local function hideWarnCircle(g)
    if g and g.fx and g.fx.cursor then g.fx.cursor.enabled=false end
end

-- Pre-duel valve cord cuts and shield blocks reuse the existing ink impression.
local function contact(g,point,strength,accent)
    local normal=(g.orbit.camera.node.worldPosition-point):Normalized()
    g.fx:imprint(point,normal,strength,.34,Ink.chip,strength)
    if accent then g.fx:imprint(point,normal,strength*1.32,.46,Ink.echo,1.) end
    g.fx:burst("InkSpatter",point,.94*strength)
    g.fx:flash(point,true,2.7,3.6*strength,.2).color=Color(1.,.64,.21)
    if g.sound then g.sound:play("plate",point,strength) end
end

local B={}
B.__index=B
B.centre=door

function B.new(g,w)
    local self=setmetatable({cords={},clock=0.},B)
    self.ring=w:threshold("LastWatch",door+V.UP*.073,3.63)
    self.west=w:line("PressureJet","Cerulean")
    self.tether=w:line("SpindleDrive","Cerulean")
    self.undertow=w:line("TowLine","Cerulean")
    for i=1,3 do
        self.cords[i]={w:line("Hawser","Amber"),w:line("Binding","Gold")}
    end
    -- Legacy readers (journal revisit reset check) inspect field.origin only.
    self.field={origin=nil,hold=0.,cool=0.}
    self:reset()
    return self
end

-- Checkpoint retry (R or defeat recovery) keeps broken segments and the current
-- segment's remaining armor. Only reset() wipes the encounter clean.
function B:retry()
    self.sampleBlade,self.lastEdge=false,nil
    self.waitLeft,self.waitRight=false,false
    self.idle,self.quickDraw,self.saddleCarry=0.,false,false
    self.slot,self.slotTime,self.lockTime=self.choice or self.slot or 0,0.,0.
    self.active,self.melee,self.guard,self.flash=false,false,false,0.
    self.guarding,self.parry,self.guardLive=0.,false,false
    self.notice,self.noticeTime=nil,0.
    self.outside,self.armorHit,self.obstruction=0.,0.,0.
    self.warn,self.held,self.bubbleTime,self.flinchCool=0.,0.,0.,0.
    self.mode,self.time,self.duration="wait",0.,1.
    self.follow,self.chained,self.settle=false,false,0.
    self.mark,self.radius,self.aimDir,self.lastAttack=self.mark or door,3.5,nil,nil
    self.swingDir=1
    self.attacks=0
    self.cool,self.dodge,self.evading=0.,0.,false
    self.ring.enabled,self.west.enabled,self.tether.enabled,self.undertow.enabled=false,false,false,false
    for _,pair in ipairs(self.cords) do pair[1].enabled,pair[2].enabled=false,false end
    self.field.origin,self.field.hold,self.field.cool=nil,0.,0.
    require("Game.CombatMove").reset(self)
end

function B:reset()
    self.choice,self.slot=nil,0
    self.phase,self.cleared,self.severed,self.stem=1,false,{},false
    self.armor,self.maxArmor,self.broken=ARMOR_MAX,ARMOR_MAX,0
    self.clock,self.waves,self.link,self.misses=0.,0,1,0
    self.bowHits,self.swordHits,self.blockCount,self.dodgeCount,self.evadeCount=0,0,0,0,0
    self.hitSerial,self.attacks=0,0
    self:retry()
end

function B:save()
    return {stem=self.stem,cleared=self.cleared,phase=self.phase,armor=self.armor,broken=self.broken,choice=self.choice}
end
function B:load(g,data)
    self.stem=data.stem or false
    self.choice=data.choice
    if data.cleared then
        self.cleared,self.phase,self.armor,self.broken=true,4,0.,3
        g.herd[3]:signal(-1)
    elseif data.phase then
        self.phase,self.armor,self.broken=data.phase,data.armor or self.maxArmor,data.broken or 0
    end
end

function B:state(g,name,duration)
    self.mode,self.time,self.duration=name,0.,duration
    self.follow,self.chained=false,false
    self.warn=0.
    if name~="sweep" and name~="slam" then hideWarnCircle(g) end
    g.report(("VH/DUEL phase=%d state=%s armor=%.1f t=%.2f"):format(self.phase,name,self.armor or 0.,g.age))
end

function B:begin(g)
    if self.active or self.cleared or self.phase>3 or g.hp<=0 then return end
    self.active=true
    self.attacks,self.outside,self.flinchCool=0,0.,0.
    if self.slot==2 then g.signals.holstered=false end
    self:state(g,"approach",.8)
    g.herd[3]:signal(2)
    g.report(("VH/DUEL begin phase=%d armor=%.1f"):format(self.phase,self.armor))
end

-- A three-segment lockout is cleared once all three segments are broken.
function B:clearFight(g)
    self.active,self.cleared,self.melee,self.guard=false,true,false,false
    self.phase,self.armor,self.broken=4,0.,3
    self.mode,self.time,self.duration="clear",0.,1.
    self.follow,self.chained,self.settle=false,false,1.25
    self.warn,self.armorHit,self.notice,self.noticeTime=0.,0.,nil,0.
    hideWarnCircle(g)
    self.ring.enabled,self.undertow.enabled=false,false
    local a,w=g.herd[3],g.watchers[3]
    a.strike,a.broadside,a.hammer=1.,0.,0.
    a:signal(-1)
    w.event,w.winding,w.retreat="",0.,0.
    g.hp=min(100.,g.hp+18.)
    g.journey.subtitle,g.journey.line="line.keeper",4.8
    g.report("VH/KEEPER released alive")
    g.report(("VH/DUEL END seconds=%.2f bowHits=%d swordHits=%d"):format(self.clock,self.bowHits,self.swordHits))
end

-- Interlock alone advances the encounter. KeeperBody reports arriving arrows.
-- Sword hits come from the single contact frame exposed by gear.cut.
function B:hitKeeper(g,kind,point,normal,power)
    if not self.active or self.cleared or self.phase<1 or self.phase>3 or g.hp<=0 then return false end
    if kind~="bow" and kind~="sword" or point==nil then return false end
    power=max(0.,min(1.,tonumber(power) or 0.))
    -- Sword power is mapped from ParasolMotion's lastStrike on the cut frame;
    -- Plunge and Rush counters outweigh a plain Sweep.
    local dmg=kind=="bow" and (12.+26.*power) or (18.+28.*power)
    self.armor=max(0.,(self.armor or self.maxArmor)-dmg)
    self.armorHit=.28
    self.lastHitKind,self.hitSerial=kind,(self.hitSerial or 0)+1
    if kind=="bow" then self.bowHits=(self.bowHits or 0)+1 else self.swordHits=(self.swordHits or 0)+1 end
    local broken,final=false,false
    if self.armor<=0. then
        broken=true
        self.broken=(self.broken or 0)+1
        self.phase=self.phase+1
        self.attacks=0
        if self.phase>3 then
            final=true
            self.armor=0.
            self:clearFight(g)
        else
            self.armor=self.maxArmor
            self:state(g,"break",BREAK_TIME)
            self.flinchCool=BREAK_TIME
            g.herd[3]:signal(1)
            -- One short factual line only; clear stale caption so a previous
            -- segment's subtitle never survives into the next break.
            self.notice={"duel.notice",self.broken}
            self.noticeTime=1.4
            g.journey.subtitle,g.journey.line="",0.
        end
    elseif self.mode=="approach" and (self.flinchCool or 0.)<=0. then
        -- Ordinary hits nudge a neutral Keeper, never stunlock an attack or recovery.
        self:state(g,"flinch",.34)
        self.flinchCool=1.15
    end
    g.report(("VH/HIT kind=%s power=%.2f dmg=%.1f phase=%d armor=%.1f broken=%s final=%s"):format(
        kind,power,dmg,self.phase,self.armor,tostring(broken),tostring(final)))
    require("Game.KeeperBody").react(g,kind,point,normal,power,broken,final)
    return true
end

function B:hurt(g,damage,heavy)
    if not self.active or self.cleared or g.hp<=0 or self.evading or g.bruise>0 then return false end
    local p=g.player
    g.hp,g.hurt,g.bruise=max(0.,g.hp-damage),1.,.78
    g.journey.survive=0.
    p.knock=unit(p:point()-g.herd[3].node.worldPosition)*(heavy and 7.4 or 5.4)
    if heavy then
        p.knockdown=.72
        p.stagger=max(p.stagger or 0.,.82)
    else
        p.stagger=max(p.stagger or 0.,.32)
    end
    g.orbit.jiggle=heavy and 1.08 or .8
    g:effect("damage",p:point(),V.UP,damage)
    g.report(("VH/DUEL damage=%d hp=%.0f heavy=%s"):format(math.floor(damage),g.hp,tostring(heavy)))
    return true
end

-- The slot identifies the equipped weapon even when both hands are free.
local function selectSlot(d,g,c,dt,suggest)
    local j,p,b,gear=g.journey,g.player,g.signals,g.hero.carry
    local dual=j.key and b.armed
    local busy=c.reset or g.hp<=0 or p.hold>0. or
        (p.locked and (not j.up or p.stance=="Splice")) or g.homeward.filming or g.homeward.overChannel
    d.slotTime=max(0.,d.slotTime-dt)
    d.lockTime=max(0.,d.lockTime-dt)
    local key
    if b.armed and not busy then
        key=c.weapon
        if key==nil and c.wheel~=0 then key=dual and d.slot==1 and 2 or 1 end
        if key==2 and not dual then
            d.lockTime,key=1.45,nil
        elseif key~=nil then
            d.lockTime=0.
            if key~=0 then d.choice=key end
        end
    end
    local automatic=suggest and not b.down or d.guard and c.aim
    local target=d.choice or (automatic and 2 or 1)
    if not b.armed then target=0
    elseif busy and d.slot~=0 then target=d.slot
    elseif target==2 and not dual then target=1 end
    local changed=target~=d.slot
    local toggle=key==0
    if toggle or changed and d.choice then
        d.waitLeft,d.waitRight=c.fire or c.press,c.aim
        b:lower()
        gear.buffer,gear.motion.queue,gear.plungeQueued=0.,false,nil
    end
    if d.waitLeft then
        d.waitLeft=c.fire or c.press
        c.fire,c.press=false,false
    end
    if d.waitRight then
        d.waitRight=c.aim
        c.aim=false
    end

    local rolling=(d.dodge or 0.)>0. or d.evading==true
    local wasAway=b.holstered
    local use=not busy and not (rolling and target==1) and (c.aim or c.press or c.fire)
    if not b.armed then
        b.holstered=true
    elseif toggle then
        b.holstered=not wasAway
    elseif key or changed or use then
        b.holstered=false
    end
    local reveal=j.step==15 and j.timer<11.6 and not j.manual
    if b.holstered or key or changed or use or busy or reveal or d.active or d.dodge>0. or
        b.drawing or b.takeShot or gear.buffer>0. or gear.motion.name~="Ready" then
        d.idle=0.
    else
        d.idle=d.idle+dt
        if d.idle>=5. then b.holstered=true end
    end
    d.saddleCarry=p.riding and (d.saddleCarry or toggle)
    b.lowCarry=b.armed and (not p.riding or d.choice~=nil or d.saddleCarry)
    if p.riding and not b.lowCarry and not use and not b.drawing then b.holstered=true end
    if changed or wasAway~=b.holstered then
        d.slotTime=.48
        d.quickDraw=wasAway and use and target==2 and not b.holstered
    end
    d.slot=target
    -- Melee stance belongs strictly to slot 2; a bow roll never becomes melee.
    d.melee=dual and not busy and not p.riding and not b.holstered and target==2
end

function B:input(g,c,dt)
    local p,j,v=g.player,g.journey,g.pressure
    local b=g.signals
    local q=p:point()
    local atLock=j.step==12 and v.count==3 and not self.cleared
    local apron=atLock and not p.submerged and planar(q-door).length<3.64 and p.walk.onGround
    local exploring=g.flowers.track or g.song.pin or c.botany
    if apron and not exploring and not self.active and g.hp>0 and not c.reset and not g.signals.down then
        self:begin(g)
        g.flowers.track,g.flowers.pin=false,0
        p.checkpoint=V(-26,2.22,190)
        j.title="duel.title"
        j.subtitle,j.line="line.duel",5.4
    end
    self.ring.enabled=atLock and not self.active and not exploring and g.hp>0
    local catch=false
    if j.step>=12 and j.step<=14 then
        for _,i in ipairs({7,8}) do
            local item=g.keeps.catch[i]
            local valve=v.valves[i-5]
            if valve and valve.opened and not g.keeps.seen.light[i] and (q-item.at).length<3.9 then catch=true end
        end
    end
    local river=j.step==10 and q.z>81 and not self.stem and (abs(q.x+26)<14. or q.z>86)
    local useKit=river or self.active or catch or g.song.current==3 or j.step==12 and v.count>0 and v.count<3
    self.river=river
    selectSlot(self,g,c,dt,useKit)
    require("Game.CombatMove").step(self,g,c,dt)
    local dodgeLeft=self.dodge or 0.
    if dodgeLeft>0. and (self.lastDodgeLeft or 0.)<=0. then self.dodgeCount=(self.dodgeCount or 0)+1 end
    self.lastDodgeLeft=dodgeLeft
    -- A bow being rolled with is lowered and its release edge consumed so a
    -- held trigger cannot loose an arrow mid-roll or on recovery.
    if self.slot==1 and ((self.dodge or 0.)>0. or self.evading) then
        local held=c.fire or c.press
        b:lower()
        b.takeShot=false
        b.waitUp=held or b.waitUp or false
        c.fire,c.press=false,false
    end
    local gear=g.hero.carry
    p.undertow=0.
    if river and q.z>=83.5 then
        if gear.blocking then
            self.held=self.held+dt
            if self.held>=.68 then
                self.stem=true
                g:effect("remember",q+V.UP,V.UP,1.)
                j:notify("toast.stem",2.7)
                g.report("VH/SHIELD current steadied")
            end
        else
            if q.z>=87 then p.undertow=min(12.,(q.z-87.)*3.2) end
            self.held=0.
        end
        local from=V(q.x,q.y+1,96)
        L.span(self.undertow,from,q+V(0,1,1.4),gear.blocking and .047 or .019)
        local point=q+V(0,.99,gear.blocking and .72 or 1.55)
        self.bubbleTime=self.bubbleTime-dt
        if self.bubbleTime<=0 then
            g.fx:burst("Sounding",point,.56)
            self.bubbleTime=.58
        end
    else
        self.undertow.enabled=false
        self.bubbleTime,self.held=0.,0.
    end
    self.sampleBlade=self.active and self.melee and gear.ready
    if not self.sampleBlade then self.lastEdge=nil end
end

local strikePower={Sweep=.42,Lift=.58,Burst=.74,Rush=.86,Plunge=1.}
-- The input pass sets gear.cut before animation and IK. Sample once after
-- the sword is seated in the hand, including when several views are drawn.
function B:blade(g)
    if not self.sampleBlade then return end
    self.sampleBlade=false
    local gear=g.hero.carry
    local strike=gear.motion.name
    if not self.active or self.cleared or not strikePower[strike] or g.hp<=0 or g.hero.combatOverride then
        self.lastEdge=nil
        return
    end
    local edge,point,normal=require("Game.KeeperBody").melee(g,self.lastEdge)
    self.lastEdge=edge
    if point then
        local counter=(self.mode=="break" or self.mode=="recover") and .12 or 0.
        self:hitKeeper(g,"sword",point,normal,min(1.,strikePower[strike]+counter))
    elseif gear.cut and g.test then
        g.report(("VH/BLADE miss=%s clearance=%.3f"):format(strike,require("Game.KeeperBody").clearance(g)))
    end
end

function B:deck(g)
    if not self.active or (self.warn or 0.)<=0. then hideWarnCircle(g) end
    local valves=g.pressure
    local j,a=g.journey,g.herd[3]
    if j.step==13 and j.timer<4.1 then
        local u=min(1.,j.timer/1.85)
        local from=a.bone.Hull:LocalToWorld(V(0,.22,1.84))
        local hub=g.network.gears[1]:LocalToWorld(V(-1.95,0,-1.42))
        L.span(self.tether,from,from:Lerp(hub,min(1.,u*2.5)),.04*min(1.,(4.1-j.timer)*1.7))
    else self.tether.enabled=false end
    local east=not self.active and g.journey.step==12 and valves.pending==0 and valves.count<3
        and valves.count>0 and valves:nextValve()==3
    local q=g.player:point()
    local which,nearest=nil,2.56
    local plate=valves.plates[2] and valves.plates[2][1]
    local wet=plate and g.journey.step==12 and valves.count<3 and valves:nextValve()==2 and valves.pending==0 and (q-plate.at).length<2.2
    local splash=wet and (g.hero.carry.blocking and g.hero.carry.weapon.node:LocalToWorld(V(0,0,.74)) or plate.at+V.UP*.38) or V.ZERO
    L.span(self.west,wet and valves.valves[2].center+V.UP*1.4,splash,.04)
    g.fx:loop("ShieldPressure",splash,wet or false,"Backwash")
    for i,lines in ipairs(self.cords) do
        local open=east and not self.severed[i]
        for s,line in ipairs(lines) do
            line.enabled=open
            if open then
                local at=valves.plates[3][i].at
                local side=s==1 and 1 or -1
                L.span(line,at+V(-1,.09,.65*side),at+V(1.,.88,-.65*side),s==1 and .053 or .029)
                local d=(q-at).length
                if d<nearest and (d<1.65 or facing(g,at)>.2) then which,nearest=i,d end
            end
        end
    end
    if which and g.hero.carry.cut then
        self.severed[which]=true
        contact(g,valves.plates[3][which].at+V.UP*.51,.52)
        g.report("VH/CUT line="..which)
    end
end

-- The Keeper closes into a 3.4-4.5 m exchange band, telegraphs from a locked
-- bearing, and leaves real counter windows. It never teleports the player.
function B:drive(g,w,dt)
    local a,p=w.animal,g.player
    local root,q=a.node.worldPosition,p:point()
    w.event,w.winding,w.retreat="",0.,0.
    a.weight,a.activity,a.progress=0.,"",0.
    a.listen,a.brace,a.nod,a.broadside,a.hammer=0.,0.,0.,0.,0.
    local dir=unit(q-root)
    local gap=planarGap(q,root)
    if self.cleared or self.phase>3 or g.journey.step>=13 then
        a:signal(-1)
        w:move(dt,perch,q,2.6,p,3.)
        return
    end
    if not self.active then
        a:signal(0)
        local toHome=planarGap(home,root)
        w:move(dt,home,q,toHome>.6 and 4.8 or 0.,p,3.1)
        return
    end
    local n=self.mode
    a:signal(n=="break" and 1 or 2)
    local goal,speed,look,transfer=root,0.,q,false
    if n=="approach" then
        a.brace,a.nod=.22,.16
        if gap>4.6 then
            goal,speed=q-dir*4.2,5.2+.3*min(2,self.phase-1),q,true
        end
        w:move(dt,clampDeck(goal),look,speed,p,3.05)
        return
    elseif n=="flinch" then
        local u=min(1.,self.time/self.duration)
        goal,speed=root-dir*1.15,3.1*(1.-u),q,true
        a.brace=.38*(1.-u)
        w:move(dt,clampDeck(goal),look,speed,p,3.)
        return
    elseif n=="sweep" then
        local u=min(1.,self.time/self.duration)
        look=root+(self.aimDir or dir)*10.
        a.brace,a.nod,a.broadside=.58*u,.14*u,-self.swingDir*.68*u
    elseif n=="slam" then
        local u=min(1.,self.time/self.duration)
        look=root+(self.aimDir or dir)*10.
        a.hammer,a.brace,a.nod=1.18*u,.72*u,.22*u
    elseif n=="recover" then
        local t=self.time
        local k=ratio(t,self.duration)
        if self.lastAttack=="slam" then
            a.hammer,a.brace,a.nod=.14*max(0.,1.-t/.25),.78*(1.-k),.28*(1.-k)
        else
            a.broadside=t<.34 and self.swingDir*sin(pi*t/.34)*.9 or 0.
            a.brace=.42*(1.-k)
        end
    elseif n=="break" then
        a.brace,a.nod,a.broadside=.14,.55,.14*sin(self.clock*2.6)
    end
    w:move(dt,goal,look,speed,p,3.05)
end

-- Resolve the locked ground warning circle against the player at impact.
-- Session draws exactly fx:warnAt(mark, radius, warn), so circle == hit area.
function B:attack(g)
    if not self.active or self.cleared or self.phase>3 then return end
    local name=self.mode
    if name~="sweep" and name~="slam" then return end
    local p,a=g.player,g.herd[3]
    local q,root=p:point(),a.node.worldPosition
    local gear=g.hero.carry
    self.lastAttack=name
    local countered=false
    self.warn=0.
    hideWarnCircle(g)
    a.strike=0.
    if name=="slam" then a.hammer,a.brace=0.,.86
    else a.broadside,a.brace=self.swingDir*.95,.45 end
    g:effect("impact",self.mark+V.UP*.08,V.UP,self.radius)
    local dist=planarGap(self.mark,q)
    local inside=dist<=self.radius
    if inside and self.evading then
        self.evadeCount=(self.evadeCount or 0)+1
        g.report(("VH/EVADE attack=%s gap=%.2f"):format(name,dist))
        self:state(g,"recover",name=="slam" and 1.7 or 1.35)
    elseif inside and gear.blocking and facing(g,root)>.12 then
        self.parry=self.guardLive and self.guarding<=.34
        countered=self.parry
        gear.motion:play("Block",self.parry)
        self.flash=.55
        local grip=gear.weapon.node:LocalToWorld(V(0,0,.748))
        contact(g,grip,.82,self.parry)
        self.blockCount=(self.blockCount or 0)+1
        g.orbit.jiggle=self.parry and .48 or .64
        p.knock=unit(q-root)*(name=="slam" and 4.8 or 3.2)
        if self.parry then
            if g.sound then g.sound:emit("spring",nil,.41,1.43) end
            g.report("VH/PARRY quick counter")
        end
        g.report(("VH/BLOCK attack=%s parry=%s live=%.3f"):format(name,tostring(self.parry),self.guarding))
        self:state(g,"recover",self.parry and 2.45 or (name=="slam" and 1.85 or 1.35))
    else
        if inside then
            self:hurt(g,name=="slam" and 28 or 19,name=="slam")
            self:state(g,"recover",name=="slam" and 1.75 or 1.3)
        else
            self.misses=(self.misses or 0)+1
            g.report(("VH/KEEPER whiff attack=%s dist=%.2f"):format(name,dist))
            self:state(g,"recover",name=="slam" and 1.95 or 1.45)
        end
    end
    -- Last plate only: the leading claw plants before the other one falls.
    -- A parry buys the full recovery. Breaking armour cancels any follow-up.
    if self.phase==3 and name=="sweep" and not countered and g.hp>0 then
        self.follow=true
        self.duration=.44
    end
end

local function windup(self,g,kind,q,root,gap,chained)
    local dir=unit(q-root)
    self.aimDir=dir
    self.swingDir=self.attacks%4<2 and 1 or -1
    if kind=="sweep" then
        self.mark=root+dir*2.35
        self.radius=3.75
        self:state(g,"sweep",self.phase==1 and 1.36 or self.phase==2 and 1.04 or 1.12)
    else
        self.mark=clampDeck(root+dir*min(gap,6.))
        self.radius=3.2
        self:state(g,"slam",chained and 1.04 or self.phase==2 and 1.64 or 1.52)
    end
    self.chained=chained
    g:effect("windup",g.herd[3].bone.Hull.worldPosition,V.UP,kind=="slam" and 3 or 2)
    if chained then g.report("VH/CHAIN sweep -> slam, new mark locked") end
end

function B:fight(g,dt)
    if not self.active or self.cleared or g.hp<=0 then self.warn=0. return end
    local p,j,a=g.player,g.journey,g.herd[3]
    local q,root=p:point(),a.node.worldPosition
    local gap=planarGap(root,q)
    self.clock,self.time=self.clock+dt,self.time+dt
    self.noticeTime=max(0.,(self.noticeTime or 0.)-dt)
    self.armorHit=max(0.,(self.armorHit or 0.)-dt)
    self.flinchCool=max(0.,(self.flinchCool or 0.)-dt)
    local u=min(1.,self.time/max(.01,self.duration))
    if math.abs(q.z-200)>18 or math.abs(q.x+26)>21 or q.y<.4 then
        self.outside=self.outside+dt
        if self.outside>2.2 or q.y<.4 then j:recover(g) return end
    else self.outside=0. end
    local n=self.mode
    if n=="approach" then
        if self.time>=.65 and gap<=6.35 then
            self.attacks=(self.attacks or 0)+1
            -- Open with a wide tell, then vary fast sweeps and delayed slams.
            local sweeping=self.phase==3 or self.attacks%2==1
            windup(self,g,sweeping and "sweep" or "slam",q,root,gap,false)
        end
    elseif n=="flinch" then
        if u>=1. then self:state(g,"approach",.8) end
    elseif n=="sweep" or n=="slam" then
        self.warn=max(.05,u)
        if u>=1. and self.active and not self.cleared then self:attack(g) end
    elseif n=="recover" or n=="break" then
        self.warn=0.
        if u>=1. then
            a:signal(2)
            if n=="break" and gap<=6.35 then
                self.attacks=1
                windup(self,g,"sweep",q,root,gap,false)
            elseif self.follow and gap<=7. then
                windup(self,g,"slam",q,root,gap,true)
            else
                self:state(g,"approach",.8)
            end
        end
    end
end

-- Move above the shoulder when the hull crosses the third-person sightline.
function B:frame(g,dt)
    local camera=g.orbit.camera.node
    local origin=camera.worldPosition
    local focus=g.player:point()+V.UP*1.34
    local hull=g.herd[3].bone.Hull.worldPosition
    local toward=focus-origin
    local depth=planar(toward)
    local near=planar(hull-origin)
    local u=max(0.,min(1.,near:DotProduct(depth)/max(.01,depth.lengthSquared)))
    local clearance=(near-depth*u).length
    local force=min(1.,max(0.,(4.1-clearance)/1.89))*min(1.,(near.length+1.)/1.6)
    if u>=1. then force=force*max(0.,1.-(hull-focus):DotProduct(unit(depth))*.43) end
    self.obstruction=max(force,(self.obstruction or 0.)*math.exp(-4.3*dt))
    if self.obstruction<.005 then return end
    local blend=self.obstruction
    local raised=focus-toward:Normalized()*2.+V.UP*5.3
    local nextEye=origin:Lerp(raised,blend)
    local ray=nextEye-focus
    local wall=g.player.physics:SphereCast(Ray(focus,ray:Normalized()),.22,ray.length,CollisionLayerStatic)
    if wall.body then nextEye=focus+ray:Normalized()*max(.35,wall.distance-.22) end
    camera.position=nextEye
    local aim=origin+camera.worldDirection*4.4
    camera:LookAt(aim:Lerp(focus+unit(toward)*1.3,blend))
    g.orbit.focus.position=focus
end

function B:guide(g)
    local n=self.mode
    local p=g.player:point()
    local root=g.herd[3].node.worldPosition
    if self.cleared or self.phase>3 then
        return g.journey.core,"forward",T"duel.go_core"
    end
    if not self.active then
        return door,"forward",T"duel.go_ring"
    end
    if self.outside>0 then return door,"forward",T"duel.go_back" end
    if n=="slam" or n=="sweep" then
        return self.mark,"",T("duel."..(n=="sweep" and n or self.chained and "chain" or "slam"))
    elseif n=="break" then
        return root+V.UP*1.9,"",T"duel.opening"
    end
    return root+V.UP*2.,"",T"duel.chip"
end
return B
