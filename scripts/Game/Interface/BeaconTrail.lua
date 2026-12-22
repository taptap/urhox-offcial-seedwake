-- A short staff and a moving needle instead of a second quest panel.
local P=require "Game.Interface.Pen"
local min,max,pi=math.min,math.max,math.pi
local B={}
local function melody(v,song,z,at,base,step,progress,nextNote)
    local row=song.notes[z]
    for i=0,2 do P.line(v,at-9,base+9*i,at+step*(#row-1)+9,base+9*i,P.note,62,1) end
    for i,note in ipairs(row) do
        local x=at+step*(i-1)
        local y=base+22.-note.pitch*3.9
        local lit=i<=progress
        local ink=lit and P.mint or i==nextNote and P.sun or P.note
        if i==nextNote then
            P.arc(v,x,y,10.,0,pi*2,P.gold,204,1.1)
            P.gleam(v,x,y,4.,P.gold,1.7)
        end
        if lit then P.gleam(v,x,y,4.,P.aqua,1.36) end
        P.kite(v,x,y,5.1,6.3,ink,235,1.36)
        if lit then P.kite(v,x,y,3.,4.,ink,225) end
        P.line(v,x+4,y,x+4,y-13,ink,198,1.5)
    end
end

function B.sheet(v,g)
    local song=g.song
    local zone=song:zone(g)
    for i,name in ipairs(song.score) do
        local y=269+(i-1)*104
        local count=song.progress[i]
        local active=zone==i
        local done=count==#song.notes[i]
        local color=done and P.aqua or active and P.gold or P.mist
        if active then P.fade(v,23,y-36,1160,91,P.cove,166,34) end
        P.bearing(v,76,y+4,29,color,i*1.95)
        P.label(v,130,y-8,name,24,color,P.left,255,1.52,true)
        P.label(v,130,y+24,song.area[i],16,P.mist,P.left,255,.86)
        P.label(v,370,y-8,song.leads[i],18,P.paper,P.left,244,.43)
        local tag=done and "已收录" or active and "可在本区奏响" or "前往对应区域"
        P.label(v,370,y+24,tag.."    ·    最长连音  "..song.best[i].." / 9",16,color)
        melody(v,song,i,827,y-5,34,count,not done and active and count+1 or 0)
        P.label(v,1180,y+5,count.." / 9",17,color,P.right,255,1,true)
        P.fade(v,35,y+56,1138,1,P.note,106,0)
    end
    P.label(v,40,576,"跟随光点奏出旋律。相隔 5.8 秒内可连音，慢慢走也能收录。归港时闪灯，听三首曲子回响。",17,P.sand,P.left,249,.4)
end

function B.draw(v,g,w,h,marker)
    local song,j=g.song,g.journey
    if j.up then
        if j.step==16 and song.completed>0 then
            P.label(v,52,270,"巡灯曲    "..song.completed.." / 3     "..(j.reply and "已送出回音" or "闪灯可奏响回音"),16,P.sand,P.left,238,.6,true)
        end
        return
    end
    local z,pin=song.current,song.pin
    if g.duel.active or j.edge then return end
    if z or pin then
        local target=z and song.target or pin
        if not target then return end
        local at=target.at
        local delta=at-g.player:point()-Vector3.UP*.94
        local meters=math.floor(delta.length+.5)
        local title=z and song.score[z] or pin.name
        local label=z and (song.hint or "靠近光圈") or pin.action
        if g.player.submerged and math.abs(delta.y)>2.46 then
            label=delta.y<0 and "按 Shift 下潜" or "按空格上浮"
        elseif z and meters>=5 then
            label="靠近光圈    ·    "..label
        elseif z and song.key and song.key~="W" and song.key~="松手" and not label:find(song.key,1,true) then
            label=song.key.."    "..label
        end
        P.print(v,"Charcoal.png",0,0,509,z and 241 or 190,.84)
        P.crest(v,68,70,52,P.gold)
        P.label(v,113,42,z and "巡灯曲    "..song.next.." / 9" or "拾光册    /    本区追踪",16,P.gold,P.left,255,1.24,true)
        -- The title font is a small subset. Item names need the full CJK face.
        P.label(v,111,79,title,29,P.foam,P.left,255,1.44,true)
        P.label(v,44,127,label,19,P.paper,P.left,255,.34,true)
        if z then
            melody(v,song,z,57,165,28,song.next-1,song.next)
            if song.streak>=2 then P.label(v,321,171,"连音  × "..song.streak,16,P.amber,P.left,255,1,true) end
        end
        if song.hold>0 then
            P.arc(v,w*.5,h*.56,25,-pi*.5,pi*1.5,P.oil,183,5.)
            P.arc(v,w*.5,h*.56,25,-pi*.5,pi*(song.hold*2.-.5),P.mint,236,3.)
        end
        if not g.signals.focus then
            marker(v,g,w,h,at,(z and "音符" or "拾光").."    "..meters.." m",P.mint)
        end
        local x=w-193
        P.band(v,x-13,h-73,181,43,P.oil,138,4)
        P.key(v,x,h-52,"Q",P.mint)
        P.label(v,x+49,h-52,"返回主线",17,P.paper,P.left,255,1,true)
    elseif song.remaining>0 and song.message and not g.signals.drawing and not g.player.aiming
        and g.keeps.exposure<=0 then
        local size=P.width(v,song.message,17,.42,true)
        local x=w-44-size
        local fade=P.ease(min(song.remaining,4.6-song.remaining)*3.)
        local y=j.step==9 and 375 or 218
        P.fade(v,x-77,y-22,size+100,44,P.ocean,0,185*fade)
        P.kite(v,x-17,y,4,8,P.gold,211*fade)
        P.label(v,x,y,song.message,17,P.sand,P.left,255*fade,.42,true)
    end
end
return B
