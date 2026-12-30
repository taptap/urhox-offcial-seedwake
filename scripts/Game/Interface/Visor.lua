local UI=require "urhox-libs/UI"
local P=require "Game.Interface.Pen"
local R=require "Game.Interface.Reticle"
local Archery=require "Game.Interface.Archery"
local watermark=require "Game.Interface.Receiver"
local Book=require "Game.Journal"
local T=require "Game.Text"
local Keys=require "Game.Keys"
local min,max,floor=math.min,math.max,math.floor
local Pane=UI.Widget:Extend("ExpeditionVisor")
local compass={"N","NE","E","SE","S","SW","W","NW"}

local function shade(v,x,y,w,h,alpha)
    nvgSave(v)
    nvgTranslate(v,x,y)
    nvgScale(v,w*.01,h*.01)
    nvgBeginPath(v)
    nvgRect(v,-100,-100,200,200)
    nvgFillPaint(v,nvgRadialGradient(v,0,0,29,100,nvgRGBA(1,14,19,alpha),nvgRGBA(1,14,19,0)))
    nvgFill(v)
    nvgRestore(v)
end

-- Two small weapon silhouettes in the visor's existing logical coordinates.
local function emblem(v,x,y,i,c)
    nvgSave(v)
    nvgTranslate(v,x,y)
    nvgRotate(v,i==1 and -.59 or .43)
    if i==1 then
        P.line(v,-5,-17,-11,0,c,212,1.)
        P.line(v,-11,0,-5,17,c,212,1.)
        for s=-1,1,2 do
            P.line(v,-5,17*s,-3,12*s,c,250,1.8)
            P.line(v,-3,12*s,5,5*s,c,250,2.6)
            P.line(v,5,5*s,5,0,c,250,1.6)
            P.line(v,-14,3*s,-10,0,c,215,1.3)
        end
        P.line(v,-14,0,13,0,c,255,1.5)
        P.kite(v,13,0,4,2.6,c)
    else
        P.line(v,0,-17,0,16,c,255,2.)
        P.kite(v,0,-14,2.7,3.8,c)
        for s=-1,1,2 do
            P.line(v,0,-13,s*10,-9,c,251,2.1)
            P.line(v,s*10,-9,s*16,-2,c,251,2.)
            P.line(v,0,-12,s*6,-3,c,204,1.3)
            P.line(v,0,-4,s*16,-2,c,241,1.8)
        end
        P.line(v,-6,8,6,8,c,254,1.9)
        P.kite(v,0,16,2.3,3.6,c)
    end
    nvgRestore(v)
end

local function weaponTip(g)
    if g.duel.lockTime>0 then return T"weapon.need_sword" end
    if g.signals.holstered then return end
    local j=g.journey
    if j.key and not g.duel.choice and j.step==10 and j.timer<6 then
        return T"weapon.switch"
    end
end

local function weapons(v,g,w,h)
    local b,j,d=g.signals,g.journey,g.duel
    if not b.armed or d.slot==0 or not g.player.active or g.hp<=0 or g.homeward.overChannel or g.homeward.resting or
        g.player.hold>0 or g.player.stance=="Splice" then return end
    local x,y=w-387,h-58
    if g.song.current or g.song.pin then y=y-65 end
    local gear=g.hero.carry
    local progress=(gear.lift+gear.motion.split)*.5
    local carry=g.hero.bowCarry or 0.
    if d.slot==1 then progress=b.lowCarry and (.7*(1.-progress)+.3*carry) or 1.
    elseif d.slot==2 then progress=.2*(1.-carry)+.8*progress end
    if b.lowCarry then progress=progress*(1.-(g.hero.freeHand or 0.)) end
    shade(v,x+174,y,286,68,169)
    for i=1,2 do
        local left=x+(i-1)*165
        local width=i==1 and 158 or 188
        local on=d.slot==i
        local locked=i==2 and not j.key
        local resting=on and b.holstered
        local accent=resting and P.sand or on and P.sun or locked and P.muted or P.ice
        local key=left+23
        local flash=on and not resting and d.slotTime/.48 or 0.
        P.band(v,left,y-26,width,52,P.oil,on and 209 or 149,4)
        if resting then
            P.fade(v,left,y-26,width*.82,52,P.gold,22,0)
            P.box(v,left,y-26,width,52,P.gold,124,1,4)
            P.kite(v,left+width*.5,y+25,4,2.5,P.sand,186)
        elseif on then
            P.fade(v,left,y-26,width*.82,52,P.gold,54+48*flash,0)
            P.box(v,left,y-26,width,52,P.gold,193,1,4)
            P.band(v,left+5,y+24,(width-10)*progress,2,P.sun,248)
            P.kite(v,left+width*.5,y+25,6,3.8,P.sun)
        end
        P.band(v,key-11,y-13,22,26,on and not resting and P.sun or P.ocean,246,3)
        if not on or resting then P.box(v,key-11,y-13,22,26,accent,171,1,3) end
        P.text(v,key,y-.5,Keys.device=="pad" and (i==1 and "←" or "→") or Keys.label(i==1 and "bow" or "sword"),16,on and not resting and P.ink or accent,P.mid,255,0,true,21)
        if locked then
            P.arc(v,left+62,y-2,6,math.pi,math.pi*2,P.mist,225,1.8)
            P.box(v,left+54,y-2,16,13,P.mist,220,1.5,2)
            P.dot(v,left+62,y+4,1.5,P.mist)
        else emblem(v,left+61,y-3*flash,i,accent) end
        P.label(v,left+85,y,T(i==1 and "weapon.bow" or locked and "weapon.none" or "weapon.sword_full"),
            17,resting and P.sand or on and P.foam or P.mist,P.left,resting and 210 or 255,.6,on,width-93)
    end
    local tip=weaponTip(g)
    if tip then
        shade(v,x+167,y-55,207,32,205)
        P.label(v,x+174,y-55,tip,17,P.sand,P.mid,255,.6,true)
    end
end

local function skyline(v,g,x)
    if g.duel.active then return end
    if g.journey.step==12 then
        local p=g.pressure
        shade(v,x,42,183,67,194)
        for order,i in ipairs({1,p.lead,5-p.lead}) do
            local ox=x+72*(order-2)
            local opened=p.valves[i].opened
            local active=not opened and i==p:nextValve()
            local c=opened and P.mint or active and P.sun or P.mist
            if order<3 then P.line(v,ox+20,43,ox+52,43,c,173,1) end
            P.kite(v,ox,43,22,24,P.oil,178)
            P.kite(v,ox,43,21,23,c,active and 245 or 120,1.2)
            if active then P.kite(v,ox,43,26,29,c,137,1) end
            if opened then P.gleam(v,ox,66,2.3,c,1.6) end
            P.label(v,ox,43,T("hud.side."..i),17,c,P.mid,255,0,true)
        end
        return
    end
    if g.journey.idle<6 and not g.journey.detour then return end
    local yaw=g.orbit.yaw
    local tick=floor(yaw/5)
    shade(v,x,34,232,54,137)
    for i=tick-10,tick+10 do
        local dx=i*5-yaw
        local fade=max(0.,1.-(dx/52)^2)
        local ox=x+dx*3.4
        if i%9==0 then
            P.label(v,ox,34,compass[(i//9)%8+1],15,P.foam,P.mid,255*fade,1.2,true)
        else
            local len=i%3==0 and 5 or 2
            P.line(v,ox,34-len,ox,34+len,P.foam,233*fade,1.3)
        end
    end
    P.kite(v,x,51,3.2,5.4,P.amber)
end

-- Right edge of the quest block in this frame. Messages at the top move down
-- when a long translation reaches them.
local reach,extent=0.,{0.,0.,0.,0.}
local function messageRow(x,half,y) return x-half<reach and 172 or y end

---@param g ArkSession
local function objective(v,g,w)
    local j,f=g.journey,g.flowers
    local k=P.ease(j.timer/.63)
    local c=j.edge and P.coral or j.detour and P.aqua or P.amber
    local help=not j.edge and not j.detour and j.idle>6 and not j.near and not g.player.aiming
        and j.button~="look"
    local d=g.dial
    local tag=Book.roman[j.act].."    /    "..T("act."..j.act)
    if j.detour then tag=T("hud.flowers",f.count)
    elseif j.step==1 then tag=tag.."    "..floor(g.pressure.wind*100).."%"
    elseif j.step==4 and g.player.riding then tag=tag.."    "..T("hud.bridge",g.homeward.count-1)
    elseif j.step==12 then tag=tag.."    "..g.pressure.count.." / 3" end
    local title=T.say(j.detour and f.name or j.title)
    local prompt=j.button~="" and Keys.label(j.button) or ""
    local y=130
    local x=46
    local accent=j.near and P.mint or c
    local width=P.width(v,j.label,19,.55)+(prompt~="" and P.width(v,prompt,16,.7,true)+34 or 23)
    local tagWidth=P.width(v,tag,15,1.52,true)
    P.print(v,"Charcoal.png",0,0,max(445,width+174,tagWidth+283),help and 234 or 191,.84)
    shade(v,174,61,263,102,106)
    nvgSave(v)
    nvgTranslate(v,-15*(1-k),0)
    if j.detour then
        P.posy(v,f.index,68,63,56)
        P.arc(v,68,63,33,.42,2.64,c,204,1.2)
    else P.rose(v,68,63,73) end
    P.label(v,115,41,tag,15,c,P.left,255,1.52,true)
    if j.step==7 and not j.detour then
        for i=1,2 do
            P.envelope(v,115+tagWidth+i*30,41,18,d.received[i] and P.mint or P.sand,d.received[i])
        end
        if d.selected==2 then
            for i,rib in ipairs(d.ribs) do
                local dx=269+i*16
                P.kite(v,dx,76,7,11,P.oil,192)
                if rib.enabled then
                    P.kite(v,dx,76,4,8,P.mint)
                    P.gleam(v,dx,76,2.5,P.mint,1.53)
                else P.kite(v,dx,76,4,8,P.sand,245,1.3) end
            end
        end
    end
    P.title(v,112,76,title,33,P.ink,P.left,3,213)
    P.title(v,112,74,title,33,P.foam,P.left,3)
    reach=max(112+nvgTextBounds(v,0,0,title,extent),x+width)+16
    P.kite(v,x+2,103,5,2,c)
    P.fade(v,x+6,102.5,264*k,1,c,197,0)
    shade(v,x+width*.53,y,width*.77,36,151)
    if prompt~="" then
        local key=P.key(v,x,y,prompt,accent)
        x=x+key+14
    else
        P.kite(v,x+7,y,4,8,accent)
        x=x+23
    end
    P.label(v,x,y,j.label,19,P.foam,P.left,255,.55)
    if help then
        local fade=P.ease(j.idle-6)
        shade(v,172,169,221,31,131*fade)
        P.label(v,46,169,T("help."..j.step),17,P.foam,P.left,255*fade,.35)
    end
    nvgRestore(v)
    skyline(v,g,w*.5)
end

---@param g ArkSession
local function vitality(v,g,w,h)
    local p,j=g.player,g.journey
    local hp=g.hp
    local c=hp<31 and P.coral or p.riding and P.sun or P.mint
    local s=""
    if p.submerged then s=string.format("%.1f",max(0.,p.depth))
    elseif p.riding then s=tostring(floor(p.speed*3.6+.5))
    elseif p.crouched then s=T"hud.crouch"
    elseif p.slide>0 then s=T"hud.slide"
    elseif g.focus.pulse>0 then s=T"hud.scan" end
    if hp<100 or s~="" then
        local x,y=48,h-70
        shade(v,83,y,181,88,179)
        if p.submerged or p.riding then
            local reading=p.riding and p.speed*3.6 or max(0,p.depth)*4
            for i=floor(reading)-6,floor(reading)+6 do
                local dy=(i-reading)*(p.riding and 5 or -5)
                P.line(v,x,y+dy,x+(i%4==0 and 14 or 6),y+dy,P.foam,222*(1-math.abs(dy)/36),1.3)
            end
            P.kite(v,x-3,y,6,3,c)
            P.label(v,x+26,y-15,p.riding and T"beast.Sailhart" or T"hud.depth",15,c,P.left,255,2,true)
            P.title(v,x+25,y+11,s,29,P.foam,P.left,.6)
            P.label(v,x+32+P.width(v,s,29,.6),y+15,p.riding and "km/h" or "m",16,P.ice,P.left,255,.3)
        else
            P.crest(v,x,y,32,c)
            P.label(v,x+35,y,s~="" and s or T"hud.name",16,P.foam,P.left,253,.6,true)
        end
        if hp<100 then
            P.label(v,x+220,y+9,tostring(floor(hp+.5)),16,c,P.right,251,.4,true)
            P.band(v,x+26,y+33,194,3,P.ink,203)
            P.band(v,x+26,y+33,194*hp/100,2,c,241)
        end
    end
    if not p.aiming and not (g.song.pin or g.song.current or weaponTip(g)) and (j.detour or j.idle>6 or j.step==1) then
        local pinned=j.detour
        local key,word=Keys.label(pinned and "track" or "menu"),T(pinned and "hud.main_quest" or "hud.journal")
        local x,y=w-(pinned and 170 or 153),g.signals.armed and h-122 or h-51
        shade(v,w-79,y,167,73,169)
        local keyWidth=P.key(v,x,y,key,pinned and P.aqua or P.paper)
        P.label(v,x+keyWidth+11,y,word,16,P.foam,P.left,249,1.1,true)
        if not pinned then
            -- The inspector is what a visitor of the engine wants to find first.
            local cap=P.key(v,x-172,y,Keys.label"inspect",P.aqua)
            P.label(v,x-172+cap+11,y,T"hud.inspector",16,P.foam,P.left,249,1.1,true)
        end
    end
end

-- Room is the widest line that still fits. A longer text breaks and grows upwards.
local function message(v,x,y,text,sz,c,alpha,room)
    local lines=room and P.wrap(v,text,sz,room,.5) or {text}
    local width=0.
    for _,line in ipairs(lines) do width=max(width,P.width(v,line,sz,.5)+31) end
    local tall=(#lines-1)*sz*1.36
    nvgSave(v)
    nvgGlobalAlpha(v,max(0,min(1,alpha)))
    nvgBeginPath(v)
    nvgRect(v,x-width*.5-52,y-49-tall,width+104,98+tall)
    nvgFillPaint(v,nvgBoxGradient(v,x-width*.5,y-20-tall,width,42+tall,10,26,nvgRGBA(1,10,15,175),nvgRGBA(1,10,15,0)))
    nvgFill(v)
    for i,line in ipairs(lines) do P.label(v,x,y-tall+(i-1)*sz*1.36,line,sz,c,P.mid,255,.5) end
    nvgRestore(v)
end

---@param g ArkSession
local function dialogue(v,g,w,h)
    local j=g.journey
    local x=w*.5
    local earned=j.awards[1]
    if earned then
        local k=P.ease(j.awardTime/.28)*P.ease((Book.awardDuration-j.awardTime)/.52)
        nvgSave(v)
        nvgTranslate(v,w-44+16*(1-k),g.visor.perf and 139 or 61)
        nvgGlobalAlpha(v,k)
        P.fade(v,-320,-44,175,88,P.ocean,0,206)
        P.band(v,-145,-44,194,88,P.ocean,206)
        P.crest(v,-214,0,43,P.gold,k)
        P.label(v,0,-15,T("hud.award",T("award."..earned.key..".name")),16,P.gold,P.right,255,.8,true)
        P.label(v,0,14,T("award."..earned.key..".stat").." +"..earned.percent.."%",21,P.mint,P.right,255,.6,true,300)
        P.fade(v,-253,42,253,1,P.gold,0,185)
        nvgRestore(v)
    end
    if j.line>0 and j.subtitle~="" then
        local k=min(1.,j.timer*3.48,j.line*2.18)
        if g.arrival then k=k*P.ease((g.arrival.reveal-.43)/.28) end
        -- The weapon bar starts 387 from the right.
        message(v,x,h-57+(1.-k)*8,T.say(j.subtitle),20,P.foam,k,w-2*(387+38))
    end
    local age=j.elapsed-j.confirmed
    if age<1.62 and j.receipt~="" and j.step~=16 and (j.visible<=0 or j.posted<j.confirmed) then
        -- A single struck seal in the message row. Letters and field notes
        -- already have their own presentation in this space.
        local k=P.ease(age/.16)*P.ease((1.62-age)/.47)
        local receipt=T.say(j.receipt)
        local a=P.width(v,receipt,19,1,true)*.5
        local y=messageRow(x,a+42,105)+6*(1-k)
        nvgSave(v)
        nvgGlobalAlpha(v,k)
        shade(v,x,y,a+122,54,224)
        local seal=x-a-19
        P.kite(v,seal,y,15,18,P.gold,249,1.4)
        P.line(v,seal-7,y-1,seal-2,y+5,P.sand,255,2.5)
        P.line(v,seal-3,y+5,seal+8,y-6,P.sand,255,2.5)
        P.label(v,x+15,y,receipt,19,P.sand,P.mid,255,1,true)
        P.fade(v,x-a-42,y+24,a+42,1,P.gold,0,222)
        P.fade(v,x,y+24,a+42,1,P.gold,222,0)
        nvgRestore(v)
    elseif j.visible>0 and j.toast~="" then
        local toast=T.say(j.toast)
        local k=P.ease((j.elapsed-j.posted)*3.6)*min(1,j.visible*2.6)
        local y=messageRow(x,(j.plate or j.mail) and 166 or P.width(v,toast,17,.5)*.5+16,110)-13*(1-k)
        if j.plate or j.mail then
            nvgSave(v)
            nvgGlobalAlpha(v,k)
            nvgTranslate(v,x,y)
            shade(v,0,0,285,82,212)
            P.fade(v,-166,36,166,1,P.gold,0,222)
            P.fade(v,0,36,166,1,P.gold,222,0)
            P.kite(v,0,36,6,3,P.sand)
            if j.plate then
                P.posy(v,j.plate,-73,-4,65*k)
                P.title(v,-23,-16,T("flower."..j.plate..".name"),26,P.foam)
                P.label(v,-23,15,T("hud.picked",g.flowers.count),16,P.gold,P.left,255,1.1)
            else
                P.envelope(v,0,-18,24,P.gold,true)
                P.label(v,0,12,toast,19,P.foam,P.mid,255,1.3)
            end
            nvgRestore(v)
        else message(v,x,y,toast,17,P.sand,k) end
    end
    if j.step==16 then
        local t=P.ease(j.timer/2.1)
        nvgSave(v)
        nvgGlobalAlpha(v,t)
        nvgTranslate(v,0,24*(1-t))
        P.print(v,"Charcoal.png",0,-30,650,323,.8)
        P.rose(v,81,84,82)
        P.print(v,"WakeTitle.png",135,53,263,59)
        P.label(v,53,146,Book.wordmark,14,P.gold,P.left,255,5,true)
        local arrival=g.homeward.called and "    ·    "..T("hud.fleet",g.homeward.count) or ""
        P.label(v,52,183,T("hud.reopened",g.network.count),19,P.foam,P.left,255,1.1)
        if g.dial.passage~="" then
            watermark(v,g.dial.passage,72,224,39,P.gold)
            P.label(v,102,224,T("passage."..g.dial.passage)..arrival,17,P.sand,P.left,250,1.4)
        elseif g.homeward.called then
            P.label(v,52,224,T("hud.fleet",g.homeward.count),17,P.sand,P.left,250,1.4)
        end
        nvgRestore(v)
        if j.line<=0 then
            local y=h-57
            -- Lay the hints out from their real widths. They differ by language and device.
            local answer,book=T"hud.reply",T"hud.notebook"
            local left=x-(j.reply and 71 or 24+P.width(v,answer,18,1,true)+48)
            if not j.reply then
                local cap=P.key(v,left,y,Keys.label"use",P.mint)
                P.label(v,left+cap+13,y,answer,18,P.foam,P.left,255,1,true)
                left=x+7
            end
            local width=P.key(v,left,y,Keys.label"menu",P.paper)
            P.label(v,left+width+13,y,book,17,P.foam,P.left,255,1,true)
        end
    end
end

local function memo(v,s,w)
    local y=s.open and 29 or 48
    local x=s.open and w*.5 or w-205
    local a=T("hud.perf",s.fps,1000./max(s.fps,.1),floor(graphics.numBatches))
    local b=T("hud.perf2",graphics.numPrimitives*.000001,floor(renderer:GetTemporalShadowStaticCacheStatistics().y))
    P.band(v,x-150,y-23,300,54,P.ocean,220,2)
    P.text(v,x,y-7,a,14,P.foam,P.mid,255,.8,true)
    P.text(v,x,y+14,b,13,P.aqua,P.mid,248,.7)
end

function Pane:Render(v)
    local s=self.props.owner
    local g=s.g --[[@as ArkSession]]
    local x,y,w,h=self:GetAbsoluteRect()
    if w<=0 or h<=0 then return end
    nvgSave(v)
    nvgTranslate(v,x,y)
    if not s.open and not s.menu and (not g.arrival or g.arrival.reveal>0) then
        if g.orbit.free then
            if s.flyTime>0 then message(v,w*.5,h-48,T"hud.free_camera",15,P.ice,s.flyTime) end
        elseif g.homeward.filming then
            P.fade(v,0,h-135,w,135,P.ink,0,146,true)
            message(v,w*.5,h-57,T.say(g.homeward.line),22,P.foam,1.)
        else
            if g.hurt>0 then
                P.fade(v,0,0,w*.19,h,P.coral,147*g.hurt,0)
                P.fade(v,w*.81,0,w*.19,h,P.coral,0,147*g.hurt)
            end
            P.fade(v,0,h-135,w,135,P.ink,0,133,true)
            local j=g.journey
            reach=0.
            if not j.up and g.hp>0 and g.player.active and not (j.step==14 and g.player.hold>0) then
                if not (g.duel.active or g.song.current or g.song.pin) then objective(v,g,w) end
                vitality(v,g,w,h)
                R.draw(v,g,w,h)
            end
            Archery.draw(v,g,w,h)
            weapons(v,g,w,h)
            dialogue(v,g,w,h)
        end
    end
    if s.perf then memo(v,s,w) end
    if g.arrival then g.arrival:draw(v,w,h) end
    nvgRestore(v)
end
return Pane
