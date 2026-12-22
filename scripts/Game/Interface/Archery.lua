-- Part of the existing expedition HUD. The four split arcs describe the bow,
-- while the three sets of diamonds belong to the Keeper's restraints.
local P=require "Game.Interface.Pen"
local V=Vector3
local min,max,pi=math.min,math.max,math.pi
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

local function sight(v,bow,w,h)
    local x,y=w*.5,h*.5
    local hit=bow.focus
    local ink=hit and P.sun or P.foam
    local r=(hit and 16 or 20)-7*bow.charge
    for i=0,3 do
        local center=i*pi*.5
        P.arc(v,x,y,r,center-.46,center+.46,P.oil,184,4.6)
        P.arc(v,x,y,r,center-.46,center+.46,ink,245,1.8)
    end
    P.dot(v,x,y,3,P.oil,204)
    P.dot(v,x,y,1.75,ink)
    if bow.down then P.arc(v,x,y,r+6,-pi*.5,pi*(2*bow.charge-.5),P.mint,255,2.6) end
    if hit then
        banner(v,x,y+62,hit.title.."    ·    "..(bow.down and "松开发射" or "左键射击"),ink,16)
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
    local name=finale and ("新航道    ·    "..g.network.count.." / 100") or
        open and "新航道   /   绕开桥墩" or "旧航道   /   断桥"
    P.label(v,x+17,223,name,17,P.paper,P.left,255,.9,true)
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

function A.draw(v,g,w,h)
    local j,b,d=g.journey,g.signals,g.duel
    if g.hp<=0 or not g.player.active then return end
    local x=w*.5
    if d.active then
        local ink=d.warn>0 and P.coral or d.mode=="open" and P.mint or P.sun
        local _,key,hint=d:guide(g)
        banner(v,x,46,"铁蟹    /    "..d.names[d.phase].."    ·    第 "..d.phase.." 道锁",P.sand,18)
        for i=1,3 do
            local cx=x+76*(i-2)
            P.band(v,cx-35,71,70,26,P.oil,156,6)
            for k=1,3 do
                local lit=i<d.phase or i==d.phase and k<d.link
                local current=i==d.phase and k==d.link
                local c=lit and P.mint or current and ink or P.mist
                local px=cx+20*(k-2)
                P.kite(v,px,84,6,8,c,current and 254 or lit and 235 or 149,1.35)
                if lit or current then P.kite(v,px,84,3.3,4.3,c,lit and 245 or 161+78*math.sin(d.clock*7.)) end
            end
        end
        banner(v,x,h-120,key.."    "..hint,ink,19)
        if d.noticeTime>0 then banner(v,x,122,d.notice,P.mint,16) end
        if d.mode=="reflect" then
            marker(v,g,w,h,d.receiver.at,"反射灯  "..(d.reflections+1).." / "..d.link,P.sun)
            P.arc(v,x,h*.5,20,-pi*.5,1.5*pi,P.oil,181,5)
            P.arc(v,x,h*.5,20,-pi*.5,(d.aimTime*2-.5)*pi,P.mint,251,3)
        elseif d.mode=="lure" then
            if d.field.hold>0 then
                P.arc(v,x,h*.5,24,-pi*.5,pi*1.5,P.oil,173,5.)
                P.arc(v,x,h*.5,24,-pi*.5,pi*(d.field.hold*2-.5),P.sun,247,3.)
            else marker(v,g,w,h,d.field.at,({"西舷地闸","东舷地闸","主轴地闸"})[d.field.side],P.sun) end
        elseif d.mode=="open" then
            marker(v,g,w,h,d.shackle.at,d.phase==2 and "制动关节" or "封锁扣",P.mint)
        else
            local at=g.herd[3].node.worldPosition+V.UP*2.7
            local view=g.orbit.camera.node
            if (at-view.worldPosition):Normalized():DotProduct(view.worldDirection)<.74 then
                marker(v,g,w,h,at,"铁蟹",P.coral)
            end
        end
        if d.mode=="open" then
            P.band(v,x-107,h-92,214,3,P.oil,193)
            P.band(v,x-107,h-92,214*max(0.,1.-d.time/d.duration),3,P.mint,239)
        elseif d.warn>0 then
            P.band(v,x-111,h-94,222,4,P.oil,189)
            P.band(v,x-111,h-94,222*d.warn,4,ink,246)
        end
        if d.flash>0 then banner(v,x,h-160,d.parry and "精准格挡" or "格挡成功",P.mint,16)
        elseif g.hero.carry.blocking then banner(v,x,h-160,"伞盾已架起",P.mint,15) end
        return
    end
    local touring=g.song.current or g.song.pin
    if not touring then family(v,g,w) end
    Trail.draw(v,g,w,h,marker)
    local target=not touring and b.next
    if target and j.step==8 and not b.drawing then target=nil end
    if j.step==15 and target and not b.focus then
        banner(v,x,h-128,"右键瞄准首灯   ·   左键射出最后一箭",P.sand,20)
    end
    if target and not j.detour and not b.focus and (j.up or b.drawing or j.step~=12 or
        (g.player:point()-g.pressure.valves[1].center).length<4.25) then
        marker(v,g,w,h,target.at,target.title,P.sun)
    end
    if b.drawing or b.focus and not d.melee then sight(v,b,w,h) end
    if not touring and g.keeps.near and not b.drawing and not j.up then
        local a=g.keeps.near
        marker(v,g,w,h,a.at,a.label,P.aqua)
    end
    if g.keeps.time>0 and g.keeps.latest and not j.up then
        banner(v,w-207,161,g.keeps.latest,P.mint,16)
    end
    if d.guard and d.stem and g.player.submerged then
        banner(v,x,h-115,"松开右键收伞，可射击泵灯",P.aqua,17)
    elseif b.turbo>0 then banner(v,x,h-115,"顺流加速",P.aqua,17) end
end
return A
