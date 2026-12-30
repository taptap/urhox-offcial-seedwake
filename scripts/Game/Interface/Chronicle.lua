-- A single spread in the keeper's book. All counters come from the same
-- voyage that drives the world; reading a page never unlocks a discovery.
local P=require "Game.Interface.Pen"
local K=require "Game.Keepsakes"
local T=require "Game.Text"
local C={}
local Trail=require "Game.Interface.BeaconTrail"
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
    local name=T("album.section."..page)
    P.label(v,28,160,name,38,P.foam,P.left,255,3,true)
    -- The engraved name is English in every language. Skip it when it only repeats the heading.
    if T.language~="en" then P.title(v,259,165,T("album.latin."..page),32,P.gold,P.left,1,239,"caption") end
    P.label(v,1202,163,counts[page].."  /  "..sizes[page],26,P.gold,P.right,255,1.2,true)
    line(v,27,208,1181,P.gold)
    if page==5 then
        Trail.sheet(v,g)
    elseif page==1 then
        for i=1,K.totals.light do
            local x,y=89+(i-1)%4*302,306+math.floor((i-1)/4)*172
            if recent==i then P.fade(v,x-48,y-47,267,94,P.cove,187,31) end
            local have=k.seen.light[i]
            local colour=have and P.gold or P.mist
            P.arc(v,x,y,31,0,6.284,colour,158,1.25)
            if have then
                P.crest(v,x,y,46,colour)
                P.checked(v,x+22,y+21,10,P.mint)
            else P.kite(v,x,y,9,14,colour,131,1.1) end
            P.label(v,x+53,y-12,T(K.title("light",i)),20,colour,P.left,255,.65,true,190)
            local state=have and (g.journey.up and "risen" or "kept") or "where."..(i==1 and 1 or i<4 and 2 or i<7 and 3 or 4)
            P.label(v,x+53,y+18,T("album."..state),16,have and P.mint or P.mist,P.left,255,0,false,190)
        end
        local j=g.journey
        line(v,27,541,1181,P.gold)
        P.label(v,41,578,T"album.gear",18,P.gold,P.left,255,1.,true,176)
        local function gear(x,title,found,action)
            check(v,x,578,found)
            local width=P.width(v,title,18,.8,true)
            P.label(v,x+23,578,title,18,P.paper,P.left,255,.8,true)
            P.label(v,x+math.max(120,41+width),578,found and (action or T"album.have") or T"album.missing",16,found and P.mint or P.mist)
        end
        gear(250,T"weapon.bow",g.signals.armed)
        gear(577,T"weapon.sword",j.key)
        gear(907,T"album.core",j.key,T(j.coreReady and "album.core_in" or "album.core_held"))
    elseif page==2 or page==3 then
        local memories=page==2
        local group=memories and "memory" or "treasure"
        local seen=memories and k.seen.memory or k.seen.sea
        for i=1,memories and K.totals.memory or K.totals.sea do
            local entry=group.."."..i
            local x,y=38+(i-1)%2*599,252+math.floor((i-1)/2)*118
            if recent==i then P.fade(v,x-17,y-20,543,105,P.cove,187,31) end
            local have=seen[i]
            check(v,x,y,have)
            local title=T(have and entry..".name" or "album.unknown")
            P.label(v,x+22,y,title,19,have and P.sand or P.mist,P.left,255,.92,true,180)
            local status=T("album."..(memories and (have and "logged" or "unlogged") or have and "picked" or "unpicked"))
            P.label(v,x+math.max(175,math.min(222,40+P.width(v,title,19,.92,true))),y,status,15,have and P.mint or P.mist,P.left,247,.5,true)
            P.label(v,x+515,y,T(entry..".place"),16,P.aqua,P.right,255,0,false,210)
            if have then
                for k,row in ipairs(P.wrap(v,T(entry..".line"),17,494)) do P.label(v,x+22,y+10+25*k,row,17,P.paper) end
            else P.fade(v,x+22,y+35,174,1,P.note,164,0) end
            line(v,x+22,y+85,494,P.note)
        end
    else
        local index=0
        for _,a in ipairs(s.lamps) do
            if a.side then
                local x,y=52+math.floor(index/4)*392,264+(index%4)*76
                check(v,x,y,s.lit[a.id])
                P.label(v,x+25,y,T.say(a.title),18,s.lit[a.id] and P.mint or P.paper,P.left,255,0,false,196)
                local lit=s.lit[a.id]
                local state=T(lit and "album.lit" or "album.unlit")
                if a.flower then
                    state=T(g.flowers.saved[a.flower] and "album.gathered" or "album.ungathered").." · "..state
                end
                P.label(v,x+328,y,state,15,lit and P.mint or P.mist,P.right,252,.4,true)
                line(v,x,y+32,336,P.mist)
                index=index+1
            end
        end
        P.label(v,50,566,T("album.beacons",s.required),18,P.sand,P.left,255,0,false,1130)
    end
end

function C.name(i) return T("album.section."..i) end
return C
