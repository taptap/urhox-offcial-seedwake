-- Part of the existing expedition HUD. The four split arcs describe the bow;
-- the Keeper's single bar tracks its three segments of blockade armor.
local P=require "Game.Interface.Pen"
local T=require "Game.Text"
local V=Vector3
local min,max,pi=math.min,math.max,math.pi
local Moves=require "Game.KeeperMoves"
local A={}
local Trail=require "Game.Interface.BeaconTrail"
local function banner(v,x,y,text,c,size)
    local a=P.width(v,text,size,.6,true)*.5+17
    P.band(v,x-a,y-17,a*2,34,P.oil,191,5)
    P.label(v,x,y,text,size,c,P.mid,255,.6,true)
end

local function marker(v,g,w,h,at,text,c)
    local camera=g.orbit.camera
    local delta=at-camera.node.worldPosition
    local x,y
    if delta:DotProduct(camera.node.worldDirection)>.05 then
        local screen=camera:WorldToScreenPoint(at)
        x,y=screen.x*w,screen.y*h
    else
        x=delta:DotProduct(camera.node.worldRight)>0 and w+80 or -80
        y=h*.47
    end
    local pad=max(98,P.width(v,text,16,.6,true)*.5+24.)
    local out=x<pad or x>w-pad or y<172 or y>h-130
    if out then
        local bx,by=x,y
        x,y=max(pad,min(w-pad,x)),max(196,min(h-166,y))
        local angle=math.atan(by-y,bx-x)
        nvgSave(v)
        nvgTranslate(v,x,y)
        nvgRotate(v,angle)
        for i=-1,1,2 do
            P.line(v,-8,9*i,5,0,P.oil,164,5)
            P.line(v,-8,9*i,5,0,c,249,2)
        end
        nvgRestore(v)
    else
        P.kite(v,x,y-38,5.5,8.5,c,244,1.4)
    end
    banner(v,x,y-(out and 31 or 66),text,c,16)
end

local function sight(v,bow,w,h,flowers)
    local x,y=w*.5,h*.5
    local hit=bow.focus
    local full=bow.down and bow.charge>=1.
    local ink=full and P.mint or hit and P.sun or P.foam
    local r=(hit and 16 or 20)-7*bow.charge
    if bow.loose>0. then
        local t=math.min(1.,(bow.duration-bow.loose)/.235)
        r=r+(6.+8.*bow.power)*math.sin(t*pi)*(1.-t)
    end
    for i=0,3 do
        local center=i*pi*.5
        P.arc(v,x,y,r,center-.46,center+.46,P.oil,184,4.6)
        P.arc(v,x,y,r,center-.46,center+.46,ink,245,1.8)
    end
    P.dot(v,x,y,3,P.oil,204)
    P.dot(v,x,y,1.75,ink)
    if bow.down then
        local extent=25.-6.*bow.charge
        P.arc(v,x,y,extent,-pi*.5,1.5*pi,P.oil,177,3.7)
        P.arc(v,x,y,extent,-pi*.5,pi*(2*bow.charge-.5),full and P.sun or P.mint,255,2.45)
        for sign=-1,1,2 do
            P.kite(v,x+sign*(extent+10.-4.*bow.charge),y,3.6,5.8,P.oil,182)
            P.kite(v,x+sign*(extent+10.-4.*bow.charge),y,2.3,4.6,full and P.sun or P.foam,255)
        end
        if full then
            local pulse=math.max(0.,1.-bow.fullAge/.22)
            P.arc(v,x,y,extent+13.*(1.-pulse),0.,2.*pi,P.sun,215*pulse,2.)
        end
    end
    if bow.hitTime>0. then
        local u=bow.hitTime/(bow.confirmed and .29 or .18)
        local a=6.+10.*(1.-u)^2
        local b=a+3.+bow.hitPower*5.
        for i=-1,1,2 do for j=-1,1,2 do
            P.line(v,x+a*i,y+a*j,x+b*i,y+b*j,P.oil,195*u,4.7)
            P.line(v,x+a*i,y+a*j,x+b*i,y+b*j,bow.confirmed and P.mint or P.sand,255*u,2.4)
        end end
    end
    if hit and bow.flight.cooldown<=0 then
        local title=T.say(hit.flower and flowers.saved[hit.flower] and "lamp.flower_guide" or hit.title)
        banner(v,x,y+62,T(full and "bow.full" or bow.down and "bow.charging" or "bow.hold",title),ink,16)
    elseif full then
        banner(v,x,y+62,T"bow.release",P.sun,16)
    elseif bow.flight.cooldown>0 then
        P.fade(v,x-19,y+29,38*(1.-bow.flight.cooldown/.526),2,P.mint,195,255)
    end
end

-- Logged memories never take control away from a swimmer.
local function family(v,g,w)
    local k,b=g.keeps,g.signals
    local x=w-334
    if k.exposure>0 and k.photo and not b.down then
        local t=P.ease((4.72-k.exposure)*3)*P.ease(k.exposure*2)
        nvgSave(v)
        nvgGlobalAlpha(v,t)
        nvgIntersectScissor(v,x,192,298,162)
        P.print(v,"Memory"..k.photo..".jpg",x-100,166,410,231,1.)
        nvgRestore(v)
        P.box(v,x,192,298,162,P.gold,149*t,1.4,2)
        return
    end
    local finale=g.journey.step==15 and b.ignited
    if (g.journey.step~=9 and not finale) or b.drawing then return end
    local open=b.chartTime or finale
    P.band(v,x,199,298,144,P.ocean,206,6)
    local name=finale and T("chart.lit",g.network.count) or T(open and "chart.new" or "chart.old")
    P.label(v,x+17,223,name,17,P.paper,P.left,255,.9,true,264)
    local y=270
    for j=0,4 do
        local col=j==2 and P.coral or P.note
        local a=x+130+5*j
        P.line(v,a,y-26+10*j,a+9,y-25+10*j,col,236,5)
    end
    for i=0,12 do P.line(v,x+27+i*8,y,x+31+i*8,y,P.coral,218,1.7) end
    local track=b.paths.track
    local steps=finale and math.floor(16*g.network.count/100) or open and min(16,math.floor((b.clock-open)*12)) or 0
    for i=1,steps do
        P.line(v,x+12+15*i,y+track[i]*45,x+27+15*i,y+track[i+1]*45,P.mint,247,2.2)
    end
    for _,i in ipairs({0,16}) do
        P.kite(v,x+27+15*i,y+(i==16 and open and 45 or 0),6,9,i==0 and P.sun or P.mint)
    end
    P.gleam(v,x+27+15*steps,y+track[steps+1]*45,3,P.mint,1.62)
end

local function receipt(v,w,r)
    local u=P.ease(r.age/.24)
    local fade=u*P.ease((r.duration-r.age)/.36)
    nvgSave(v)
    nvgTranslate(v,w-37+(1.-u)*17,150)
    nvgGlobalAlpha(v,fade)
    P.fade(v,-348,-34,130,68,P.ocean,0,203)
    P.band(v,-218,-34,218,68,P.ocean,203)
    P.fade(v,-282,33,282,1,P.gold,0,174)
    P.arc(v,-242,-1,23,-math.pi*.5,math.pi*(2.*u-.5),P.gold,153,1.)
    if r.kind=="light" then P.crest(v,-242,-1,35,P.gold,u)
    elseif r.kind=="memory" then P.envelope(v,-242,0,23,P.gold,true)
    else P.capsule(v,-242,0,24,P.gold) end
    P.label(v,-200,-12,T("kind."..r.kind),15,P.gold,P.left,247,1.2,true)
    P.label(v,-15,-12,r.count.." / "..r.total,15,P.gold,P.right,246,1.1,true)
    local took=T("took."..r.kind)
    local mark=-15-P.width(v,took,16,.7,true)-15
    P.label(v,-200,13,T(r.title),20,P.foam,P.left,255,.6,true,mark-14+200)
    P.checked(v,mark,12,8,P.mint)
    P.label(v,-15,13,took,16,P.mint,P.right,255,.7,true)
    nvgRestore(v)
end

function A.draw(v,g,w,h)
    local j,b,d=g.journey,g.signals,g.duel
    if g.hp<=0 or not g.player.active then return end
    local x=w*.5
    if d.active then
        local broken=d.cleared and 3 or max(0,min(3,(d.phase or 1)-1))
        local maxA=d.maxArmor or 170.
        local cur=max(0.,min(1.,(d.armor or 0.)/maxA))
        banner(v,x,28,T"duel.bar",P.sand,17)
        local segW,segH,gap=172,20,8
        local left=x-(segW*3+gap*2)*.5
        local hitFlash=(d.armorHit or 0.)>.14
        for i=1,3 do
            local bx=left+(i-1)*(segW+gap)
            local isCur=i==broken+1 and not d.cleared and (d.phase or 1)<=3
            local fill=i<=broken and 0. or isCur and cur or 1.
            local frameC=i<=broken and P.mist or isCur and (hitFlash and P.foam or P.sun) or P.sand
            P.band(v,bx,50,segW,segH,P.oil,206,4)
            if fill>0. then
                local c=isCur and (hitFlash and P.foam or P.sun) or P.sand
                P.band(v,bx+3,53,(segW-6)*fill,segH-6,c,isCur and 246 or 118,2.5)
            end
            if i<=broken then
                P.line(v,bx+segW*.36,54,bx+segW*.30,66,P.mint,132,1.7)
                P.line(v,bx+segW*.62,54,bx+segW*.56,66,P.mint,132,1.7)
            else
                -- Three catches hold every plate. One opening breaks one.
                for k=1,2 do P.line(v,bx+segW*k/3,51,bx+segW*k/3,50+segH-1,P.oil,235,2.6) end
            end
            P.box(v,bx,50,segW,segH,frameC,isCur and 245 or 165,isCur and 2.2 or 1.3,4)
            P.label(v,bx+segW*.5,81,i<=broken and T"duel.broken" or isCur and T("duel.segment",i) or T"duel.intact",13,
                i<=broken and P.mint or isCur and P.sun or P.mist,P.mid,240,.4,isCur)
        end
        -- One feedback banner at most; otherwise just the bar, slots and bow sight.
        if d.noticeTime>0 and d.notice and (g.journey.elapsed-(g.journey.confirmed or -10.))>=1.62 then
            banner(v,x,112,T.say(d.notice),P.mint,16)
        elseif (d.flash or 0.)>0 then
            banner(v,x,112,T(d.parry and "duel.parry" or "duel.block"),P.mint,16)
        else banner(v,x,112,T("duel.how"..max(1,min(3,d.phase))),P.sand,16) end
        if Moves.open(d) or d.mode=="steam" and d.phase==2 then
            local at,line=Moves.guide(d,g)
            if Moves.open(d) then marker(v,g,w,h,at,T(line),P.mint) end
        end
        if d.slot==1 and (not b.holstered or b.drawing or b.sighted) then sight(v,b,w,h,g.flowers) end
        if (d.mode=="slam" or d.mode=="sweep") and (d.warn or 0.)>0 or d.mode=="steam" then
            -- Keep the floor readable. Teach the universal dodge once.
            local action=T("duel."..(d.chained and "chain" or d.mode))
            if d.phase==1 and d.attacks==1 and d.clock<5. then
                action=T("duel.dodge",action)
            end
            banner(v,x,h-112,action,P.coral,17)
        end
        return
    end
    local touring=g.song.current or g.song.pin
    if not touring then family(v,g,w) end
    Trail.draw(v,g,w,h,marker)
    local target=not touring and b.next
    if target and j.step==8 and not b.drawing then target=nil end
    if j.step==15 and target and not b.focus then
        banner(v,x,h-128,T(d.slot~=1 and "tower.take_bow" or "tower.aim"),P.sand,20)
    end
    if target and not j.detour and not b.focus and (j.up or b.drawing or j.step~=12 or
        (g.player:point()-g.pressure.valves[1].center).length<4.25) then
        marker(v,g,w,h,target.at,T.say(target.title),P.sun)
    end
    if (b.drawing or b.focus or b.hitTime>0.) and d.slot==1 and not d.melee then sight(v,b,w,h,g.flowers) end
    if not touring and g.keeps.near and not b.drawing and not j.up then
        local a=g.keeps.near
        marker(v,g,w,h,a.at,T(a.label),P.aqua)
    end
    local notice=g.keeps:receipt(g)
    if notice then receipt(v,w,notice) end
    if d.guard and d.stem and g.player.submerged then
        banner(v,x,h-115,T(d.choice and "river.take_bow" or "river.lower"),P.aqua,17)
    elseif b.turbo>0 then banner(v,x,h-115,T"river.boost",P.aqua,17) end
end
return A
