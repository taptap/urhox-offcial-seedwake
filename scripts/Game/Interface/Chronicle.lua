-- A single spread in the keeper's book. All counters come from the same
-- voyage that drives the world; reading a page never unlocks a discovery.
local P=require "Game.Interface.Pen"
local K=require "Game.Keepsakes"
local C={}
local Trail=require "Game.Interface.BeaconTrail"
local sections={"归航小灯","家庭回忆","海洋珍藏","沿途灯靶","巡灯曲"}
local names={"Lanterns","Memories","Sea treasures","Signal lights","Songs of the tide"}
local function line(v,x,y,w,ink)
    P.fade(v,x,y,w,1,ink,116,0)
end
local function check(v,x,y,yes)
    if yes then P.checked(v,x,y,9,P.mint)
    else P.kite(v,x,y,7,9,P.mist,173,1.3) end
end

function C.page(v,g,page)
    local k,s=g.keeps,g.signals
    local notice=k.notices[1]
    local recent=notice and notice.page==page and notice.index
    local sizes={8,6,6,12,3}
    local counts={k.count.light,k.count.memory,k.count.sea,s.optional,g.song.completed}
    P.fade(v,-50,95,1360,605,P.ocean,221,146)
    P.label(v,28,160,sections[page],38,P.foam,P.left,255,3,true)
    P.title(v,259,165,names[page],32,P.gold,P.left,1,239,"caption")
    P.label(v,1202,163,counts[page].."  /  "..sizes[page],26,P.gold,P.right,255,1.2,true)
    line(v,27,208,1181,P.gold)
    if page==5 then
        Trail.sheet(v,g)
    elseif page==1 then
        for i,name in ipairs(K.lanterns) do
            local x,y=89+(i-1)%4*302,306+math.floor((i-1)/4)*172
            if recent==i then P.fade(v,x-48,y-47,267,94,P.cove,187,31) end
            local have=k.seen.light[i]
            local colour=have and P.gold or P.mist
            P.arc(v,x,y,31,0,6.284,colour,158,1.25)
            if have then
                P.crest(v,x,y,46,colour)
                P.checked(v,x+22,y+21,10,P.mint)
            else P.kite(v,x,y,9,14,colour,131,1.1) end
            P.label(v,x+53,y-12,name,20,colour,P.left,255,.65,true)
            P.label(v,x+53,y+18,have and (g.journey.up and "已收集 · 已升灯" or "已收集 · 随你升灯") or (i==1 and "沿白穗追灯" or i<4 and "点亮雾钟" or
                i<7 and "潜到断拱下层" or "到舷侧举伞接灯"),16,have and P.mint or P.mist)
        end
        local j=g.journey
        line(v,27,541,1181,P.gold)
        P.label(v,41,578,"巡灯装备",18,P.gold,P.left,255,1.,true)
        local function gear(x,title,found,action)
            check(v,x,578,found)
            P.label(v,x+23,578,title,18,P.paper,P.left,255,.8,true)
            P.label(v,x+120,578,found and (action or "已取得") or "未取得",16,found and P.mint or P.mist)
        end
        gear(250,"引缆弓",g.signals.armed)
        gear(577,"伞盾剑",j.key)
        gear(907,"灯芯",j.key,j.coreReady and "已嵌入主轴" or "随身携带")
    elseif page==2 or page==3 then
        local memories=page==2
        local entries=memories and K.memories or K.treasure
        local seen=memories and k.seen.memory or k.seen.sea
        for i,entry in ipairs(entries) do
            local x,y=38+(i-1)%2*599,252+math.floor((i-1)/2)*118
            if recent==i then P.fade(v,x-17,y-20,543,105,P.cove,187,31) end
            local have=seen[i]
            check(v,x,y,have)
            P.label(v,x+22,y,have and entry[1] or "尚未发现",19,have and P.sand or P.mist,P.left,255,.92,true)
            local status=have and (memories and "已收录" or "已拾取") or (memories and "未收录" or "未拾取")
            P.label(v,x+175,y,status,15,have and P.mint or P.mist,P.left,247,.5,true)
            P.label(v,x+515,y,entry[2],16,P.aqua,P.right)
            if have then
                local t=entry[3]
                local j=utf8.len(t)>26 and utf8.offset(t,26)
                P.label(v,x+22,y+35,j and t:sub(1,j-1) or t,17,P.paper)
                if j then P.label(v,x+22,y+60,t:sub(j),17,P.paper) end
            else P.fade(v,x+22,y+35,174,1,P.note,164,0) end
            line(v,x+22,y+85,494,P.note)
        end
    else
        local index=0
        for _,a in ipairs(s.lamps) do
            if a.side then
                local x,y=52+math.floor(index/4)*392,264+(index%4)*76
                check(v,x,y,s.lit[a.id])
                P.label(v,x+25,y,a.title,18,s.lit[a.id] and P.mint or P.paper)
                local lit=s.lit[a.id]
                local state=lit and "已点亮" or "未点亮"
                if a.flower then
                    state=(g.flowers.saved[a.flower] and "已采集" or "未采集").." · "..state
                end
                P.label(v,x+328,y,state,15,lit and P.mint or P.mist,P.right,252,.4,true)
                line(v,x,y+32,336,P.mist)
                index=index+1
            end
        end
        P.label(v,50,566,"主线信标    "..s.required.." / 8       ·       蓝绿色常亮表示已经点亮。两组雾钟可直接骑乘疾驰穿过。",18,P.sand)
    end
end

function C.name(i) return sections[i] end
return C
