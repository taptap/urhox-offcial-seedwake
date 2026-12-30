-- The field journal pairs each discovery with a memory of the same crossing.
-- Locations are public; field observations and letters must be earned.
local P=require "Game.Interface.Pen"
local watermark=require "Game.Interface.Receiver"
local C=require "Game.Interface.Controls"
local Book=require "Game.Journal"
local Chronicle=require "Game.Interface.Chronicle"
local T=require "Game.Text"
local Keys=require "Game.Keys"
local cos,sin,pi=math.cos,math.sin,math.pi
local pigments={{252,173,167},{255,205,128},{152,215,237},{206,183,240},{255,164,127}}
-- Key label and guide text of each row, six per column.
local controls={
    {"move","move"},{"walk","walk"},{"crouch","crouch"},{"boost","boost"},{"jump","jump"},{"recover","recover"},
    {"use","use"},{"calls","scan"},{"fire","fire"},{"aim","aim"},{"stow","stow"},{"slots","slots"},
}
-- The same table on the title page and in the journal.
local function keyTable(v,left,top,column,room,step)
    for i,row in ipairs(controls) do
        local x=left+column*((i-1)//6)
        local y=top+step*((i-1)%6)
        local cap=P.key(v,x,y,Keys.label(row[1]),P.paper)
        local indent=math.max(i<=6 and 108 or 83,cap+14)
        P.label(v,x+indent,y-1,T("guide."..row[2]),18,P.foam,P.left,255,0,false,room-indent)
    end
end
local function achievements(v,g)
    local left,right=824,1194
    local total=0
    P.band(v,left-22,212,right-left+44,364,P.ocean,179,7)
    P.label(v,left,242,T"award.heading",19,P.gold,P.left,255,2.4,true)
    for i,a in ipairs(Book.achievements) do
        local y=292+(i-1)*75
        local earned=g.player.bonuses[a.key]~=nil
        local ink=earned and P.mint or P.mist
        if earned then total=total+1 end
        P.fade(v,left,y-28,right-left,1,P.gold,i==1 and 170 or 74,0)
        P.kite(v,left+8,y,6,9,ink,241,1.3)
        if earned then P.gleam(v,left+8,y,2.5,ink,1.6) end
        local line="award."..a.key
        P.label(v,left+28,y,T(line..".name"),18,P.foam,P.left,255,1.1,true,160)
        P.label(v,right,y,T(line..".task").."   "..math.min(a.goal,a.count(g)).." / "..a.goal,16,ink,P.right,255,0,false,176)
        P.label(v,left+28,y+26,T(line..".stat").." +"..a.percent.."%",16,ink,P.left,255,.4,false,250)
        if earned then P.label(v,right,y+26,T"award.active",15,P.mint,P.right,255,1) end
    end
    P.label(v,right,242,total.." / "..#Book.achievements,18,P.gold,P.right,255,1,true)
end

local function instructions(v,g)
    P.title(v,22,161,T"guide.title",54,P.foam,P.left,5)
    if T.language~="en" then P.title(v,282,172,"Field guide",36,P.gold,P.left,1,245,"caption") end
    P.text(v,26,242,T"guide.moving",17,P.gold,P.left,255,2.4)
    P.text(v,401,242,T"guide.acting",17,P.gold,P.left,255,2.4)
    keyTable(v,26,294,375,362,51)
    local first=g.dial.first
    local tip=T(first==0 and "guide.side_any" or first==1 and "guide.side_west" or "guide.side_east")
    P.fade(v,26,597,702,1,P.gold,143,0)
    P.envelope(v,39,636,25,P.gold,false)
    P.label(v,74,636,T("guide.letters",tip),18,P.paper,P.left,255,0,false,1110)
    P.label(v,74,669,T(g.duel.active and "guide.fight" or "guide.album"),18,P.gold,P.left,255,0,false,1110)
    achievements(v,g)
end

local drift={{-308,-237,52,.8},{-359,-175,27,2.1},{271,-419,38,-.6},{319,-387,18,2.2},{-296,-87,22,-1.3}}
local function specimen(v,i,t,age,dir)
    for j,s in ipairs(drift) do
        local k=P.ease((age-.046*j)/.85)
        local phase=t*(.47+.059*j)+j*2
        local d=s[3]
        nvgSave(v)
        nvgTranslate(v,s[1]+19*sin(phase)+dir*62*(1-k),s[2]+14*cos(phase*.76)-51*(1-k)-29*sin(k*pi))
        nvgRotate(v,s[4]+.58*sin(phase*.83)+dir*(1-k))
        nvgScale(v,1,.72+.24*cos(phase))
        nvgIntersectScissor(v,-d*.5,-d*.5,d,d)
        P.print(v,"Petals.png",(.5-i)*d,-((j-1)%3+.5)*d,5*d,3*d,.82*k)
        nvgRestore(v)
    end
end

-- Heading, title, paragraph and whether the player has earned the entry.
---@param g ArkSession
local function contents(g,tab,index)
    if tab==1 then
        local id="flower."..index
        local owned=g.flowers.saved[index]
        return T(id..".place"),T(id..".name"),T(id..(owned and ".line" or ".hint")),owned
    end
    local id="letter."..index
    if g.dial.received[index] then return T(id..".from"),T(id..".title"),T(id..".body"),true end
    return T"notebook.missing",T(id..".from"),T(id..".hint"),false
end

local function thumbnail(v,g,i,selected,hover,bloom)
    local size=48+7*hover+(selected and 13*bloom or 0)
    local ink=selected and P.sand or P.mist
    if selected or hover>0 then
        P.fade(v,9,1,78,108,pigments[i],0,selected and 37 or 23*hover,true)
    end
    P.posy(v,i,48,40-5*hover,size,selected and 1 or .87+.13*hover)
    if g.flowers.saved[i] then P.checked(v,81,17,9,P.mint) end
    P.label(v,48,87,T("flower."..i..".name"),16,ink,P.mid,255,1.1,selected,92)
    if selected then P.line(v,9,109,9+78*bloom,109,P.gold,230,1.4) end
end

local M={keyTable=keyTable}
---@param s ExpeditionConsole
function M.open(s,panel)
    local g=s.g
    ---@type integer[]
    local memory={1,1,1,1}
    local tab,turned=1,0.
    local direction=1
    ---@type Widget[]
    local pages={}
    local strips={}
    ---@type Widget
    local bookmark
    local patrol
    local function letters()
        local total=0
        for i=1,3 do if g.dial.received[i] then total=total+1 end end
        return total
    end
    local function canPin()
        return tab==1 and not g.player.riding and not g.duel.active and g.flowers:available(memory[1],g.journey.step)
    end
    local function track()
        if tab==4 then
            if g.song:select(g,memory[4]) then s:panels(false,false) end
            return
        end
        if not canPin() then return end
        g.song:release()
        local f=g.flowers
        local stop=f.track and f.index==memory[1]
        f.pin,f.track=stop and 0 or memory[1],not stop
        if g.sound then g.sound:emit("ripple",nil,.227,1.46) end
        g.report("VH/LOGBOOK pin="..f.pin)
        s:panels(false,false)
    end
    local function current()
        return memory[tab] or 1
    end
    ---@param idx integer
    local function selectPage(idx,entering)
        local wrap=(idx-1)%((tab==1 or tab==4) and 5 or 3)+1
        if wrap==current() and not entering then return end
        turned=s.clock
        direction=idx<current() and -1 or 1
        if not entering and g.sound then g.sound:emit("ripple",nil,.092,1.1+.06*wrap) end
        memory[tab]=wrap
        bookmark:SetVisible(canPin())
        local here
        if tab==4 then
            if wrap==5 then here=g.song:zone(g)
            else here=g.song:nearest(g,wrap) end
        end
        patrol:SetVisible(not not here)
        for _,page in ipairs(pages) do page:SetVisible(tab<3) end
        for _,button in ipairs(strips) do button:SetVisible(tab==4) end
    end
    local function flip(index)
        tab=index
        selectPage(current(),true)
    end
    local function reset()
        memory[1]=math.max(1,g.flowers.index)
        for i=1,5 do if g.flowers.saved[i] then memory[1]=i end end
        local count=letters()
        if count==2 then memory[2]=3-g.dial.first
        elseif count==1 then memory[2]=g.dial.first
        else memory[2]=count==3 and 3 or 1 end
        local recent=g.journey.visible>0 and g.journey.plate
        if recent then memory[1]=recent
        elseif g.flowers.track and g.flowers.index~=0 then memory[1]=g.flowers.index end
        local notice=g.keeps:receipt(g)
        if g.song.current or g.song.pin then
            memory[4]=g.song.current and 5 or g.song.pin.page
            flip(4)
        elseif notice and not recent and not g.flowers.track
            and not (g.journey.visible>0 and g.journey.mail) then
            memory[4]=notice.page
            flip(4)
        else
            flip(not recent and not g.flowers.track and g.journey.step>=7 and count>0 and 2 or 1)
        end
    end
    local function background(v,w,h)
        local i=current()
        local file=tab==4 and "Estuary" or tab==3 and "Gale" or (tab==1 and "Study" or g.dial.received[i] and "Memory" or "Watch")..i
        local k=P.ease((s.clock-turned)/.58)
        -- Preserve the diver at the edge of the plate on narrower displays.
        local frame=tab==1 and 1504 or math.min(1504,w)
        local span=frame+43*(1-k)+7*sin(s.clock*.35)
        local x,y=(w-frame)*.5+(frame-span)*.79+direction*12*(1-k),(h-span*9/16)*.5
        P.band(v,0,0,w,h,P.oil)
        P.painting(v,file..".jpg",x,y,span,.51+.49*k)
        P.fade(v,x,y,93,span*9/16,P.oil,255,0)
        P.fade(v,x+span-93,y,93,span*9/16,P.oil,0,255)
        P.fade(v,x,y,span,112,P.oil,255,0,true)
        P.fade(v,x,y+span*9/16-133,span,133,P.oil,0,255,true)
        P.motes(v,w,h,s.clock)
    end
    C.art(panel,0,0,1240,724,function(v)
        if tab==3 then
            instructions(v,g)
            return
        end
        local i=current()
        if tab==4 then Chronicle.page(v,g,i) return end
        local tag,title,body,saved=contents(g,tab,i)
        local age=s.clock-turned
        local k=P.ease(age/.42)
        if tab==1 then
            nvgSave(v)
            nvgTranslate(v,909,625)
            specimen(v,i,s.clock,age,direction)
            nvgRestore(v)
        end
        local x=30
        local ink=tab==1 and pigments[i] or P.gold
        local number="0"..i
        P.title(v,x,163,number,34,P.gold,P.left,1,255*k,"caption")
        P.line(v,x+49,164,x+97,164,P.gold,167*k)
        P.kite(v,x+98,164,5,2,P.gold,245*k)
        P.label(v,x+118,161,tag,17,P.gold,P.left,255*k,2)
        P.title(v,x-4,240+14*(1-k),title,tab==1 and 78 or 47,P.foam,P.left,tab==1 and 8 or 1.9,255*k,nil,560)
        P.title(v,x,310,T(tab==1 and "flower."..i..".latin" or "letter.latin"),38,ink,P.left,.5,255*k,"caption")
        for j,word in ipairs(P.wrap(v,body,21,560,1.2)) do
            local f=P.ease((age-.045*j)/.32)
            P.label(v,x,378+36*(j-1)+9*(1-f),word,21,P.paper,P.left,255*f,1.2)
        end
        if canPin() then
            P.label(v,284,494,T(g.flowers.pollinated[i] and "notebook.awake" or "notebook.wild"),16,P.mist,P.left,249,.7,true)
        else
            local note
            if tab==1 then
                local lit=g.signals.lit["flower"..i]
                note=saved and (lit and "picked_lit" or "picked_dark") or
                    g.player.riding and g.flowers:available(i,g.journey.step) and "wild_riding" or "wild_far"
            else note=saved and (i==3 and "core_in" or "letter_kept") or i==3 and "core_wait" or "letter_wait" end
            note=T("notebook."..note)
            local y=tab==1 and 494 or 510
            if tab==2 and saved and i==3-g.dial.first and g.dial.passage~="" then
                watermark(v,g.dial.passage,x+18,y,39,ink)
                note=note.."    /    "..T("passage."..g.dial.passage)
            elseif saved then P.crest(v,x+13,y,27*k,ink)
            else P.line(v,x,y,x+22*k,y,P.mist,164*k,1.3) end
            P.label(v,x+46,y,note,17,saved and ink or P.mist,P.left,255*k,1.1)
        end
    end)
    for i=1,5 do
        strips[i]=C.key(panel,"collection-"..i,24+(i-1)*240,621,226,54,"tab",Chronicle.name(i),
            function() selectPage(i) end,function() return current()==i end)
    end
    for i=1,4 do
        C.key(panel,"index-"..i,254+(i-1)*158,4,142,72,"section",function()
            if i==4 then return T"notebook.album" end
            if i==3 then return T"notebook.guide" end
            return i==1 and T("notebook.flowers_tab",g.flowers.count) or T("notebook.letters_tab",letters())
        end,function() if tab~=i then flip(i) end end,function() return tab==i end)
    end
    for i=1,5 do
        local hot,changed=false,-1.
        pages[i]=C.art(panel,14+(i-1)*96,567,96,119,function(v)
            if tab==1 then
                local t=P.ease((s.clock-changed)*6)
                thumbnail(v,g,i,current()==i,hot and t or 1-t,P.ease((s.clock-turned)/.36))
                return
            end
            local name=T("notebook."..({"previous","tab1","tab2","tab3","next"})[i])
            local active=current()==i-1
            if i==1 or i==5 then
                local side=i==1 and -1 or 1
                local x=48+side*(hot and 22 or 17)
                for j=-1,1,2 do P.line(v,x-10*side,39+j*8,x,39,P.gold,231,1.5) end
                P.line(v,48-15*side,39,x,39,P.gold,231,1.2)
            else
                local ink=active and P.sand or hot and P.paper or P.mist
                P.envelope(v,48,39,active and 36 or 29,ink,g.dial.received[i-1])
                if active then
                    P.arc(v,48,39,31,.39,pi-.39,P.gold,197,1.2)
                    P.arc(v,48,39,31,pi+.39,2*pi-.39,P.gold,197,1.2)
                    for side=-1,1,2 do P.kite(v,48+31*side,39,3,5,P.sand) end
                end
            end
            P.label(v,48,90,name,17,active and P.gold or hot and P.foam or P.mist,P.mid,255,1.3,active,94)
            if active or hot then P.line(v,18,109,78,109,P.gold,225,1.5) end
        end,{id="journal-"..i,cursor="pointer",
            onPointerEnter=function() hot,changed=true,s.clock end,
            onPointerLeave=function() hot,changed=false,s.clock end,
            onClick=function()
                if tab==1 then selectPage(i)
                elseif i==1 or i==5 then selectPage(current()+(i==1 and -1 or 1))
                else selectPage(i-1) end
            end})
    end
    bookmark=C.key(panel,"guide",25,466,240,56,"track",function()
        return T(g.flowers.track and g.flowers.index==memory[1] and "notebook.stop" or "notebook.follow")
    end,track)
    patrol=C.key(panel,"pin-patrol",794,130,251,56,"track",function()
        local song=g.song
        if memory[4]==5 then
            if song.current then return T"album.main_quest" end
            local z=song:zone(g)
            return T(z and song.progress[z]==9 and "album.tune_again" or "album.tune")
        end
        return T(song.pin and song.pin.page==memory[4] and "album.stop" or "album.follow")
    end,track)
    return {enter=reset,background=background,update=function(c)
        if c.botany then track() return end
        -- A stick rests between readings. Round it to the same steps as a key.
        local x=math.abs(c.x)>.5 and (c.x>0 and 1. or -1.) or 0.
        local z=math.abs(c.z)>.5 and (c.z>0 and 1. or -1.) or 0.
        local dir=z~=0 and z*2. or x
        if dir~=0 and dir~=s.pageKey then
            if math.abs(dir)>1 then flip((tab-1+(dir>0 and -1 or 1))%4+1)
            elseif tab~=3 then selectPage(current()+(dir<0 and -1 or 1)) end
        end
        s.pageKey=dir
    end}
end
return M
