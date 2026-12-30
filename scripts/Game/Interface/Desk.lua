local UI=require "urhox-libs/UI"
local P=require "Game.Interface.Pen"
local C=require "Game.Interface.Controls"
local Book=require "Game.Journal"
local Notebook=require "Game.Interface.Notebook"
local T=require "Game.Text"
local Keys=require "Game.Keys"
local key,at,art=C.key,C.at,C.art
local min,max,floor=math.min,math.max,math.floor
local presets={"dusk","storm","dive","night"}
local switches={"ssgi","ssr","fog","wet","iris","lens","pulse","perf"}
local function clock(t)
    local mins=floor(t*60+.5)
    return string.format("%02d:%02d",mins//60,mins%60)
end
local D={}
function D.dials(s,parent)
    local x=UI.Panel{position="absolute",top=48,left=39,width=380,height=749}
    parent:AddChild(x)
    local w=s.g.weather
    art(x,0,0,380,749,function(v,r,h)
        C.back(v,r,h,P.gold,0)
        C.heading(v,"TIDE   /   01",T"desk.title",P.gold)
        P.text(v,24,119,T"desk.clock",15,P.ice,P.left,255,.45,true)
        P.text(v,r-24,119,clock(w.hour),19,P.aqua,P.right,255,1.,true)
        for i=0,8 do
            local u=32+i*39.5
            P.line(v,u,171,u,i%2==0 and 178 or 174,P.note,218)
            if i%2==0 then P.text(v,u,193,string.format("%02d",i*3),11,P.note,P.mid,244,1) end
        end
        C.section(v,24,295,332,"01",T"desk.passes")
        C.section(v,24,536,332,"02",T"desk.scene")
        P.text(v,190,652,s.note or T"desk.note",13,P.note,P.mid,255,.12,false,340)
    end)
    s.slider=UI.Slider(at(24,136,332,32,{id="island-hour",min=0,max=24,step=1/12,value=w.hour,trackHeight=3,
        thumbSize=15,trackFillColor=P.aqua,trackBgColor=P.muted,thumbColor=P.aqua,thumbBorderWidth=0,
        onChange=function(_,value) if not s.binding then s:time(value) end end}))
    x:AddChild(s.slider)
    for i,name in ipairs(presets) do
        key(x,"weather-"..name,24+(i-1)*84,218,80,42,"tab",function() return T("desk."..name) end,
            function() s:weather(name) end,function() return w.mode==name end)
    end
    for i,k in ipairs(switches) do
        key(x,"pass-"..k,24+(i-1)%2*170.,317+((i-1)//2)*47,162,40,"switch",function() return T("desk."..k) end,
            function() s:toggle(k) end,function() return s.flags[k] end)
    end
    key(x,"camera",24,559,162,42,"soft",function() return T(s.g.orbit.free and "desk.camera_back" or "desk.camera") end,
        function() s:flight() end)
    key(x,"repair",194,559,162,42,"soft",function() return T"desk.repair" end,function() s:repair() end)
    key(x,"back",24,704,332,30,"soft",function() return T"desk.back" end,function() s:panels(false,false) end)
end

---@param b FieldDisplay
local function marks(v,b,w,h)
    P.fade(v,0,0,w,49,P.ocean,162,0,true)
    P.fade(v,0,h-33,w,33,P.ocean,0,121,true)
    for i=0,12 do
        local d=17+i*(w-34)/12
        P.line(v,d,h-4,d,h-4-(i%3==0 and 7 or 3),P.ice,123)
    end
    local x=15+(b.yaw%360)/360*(w-30)
    P.kite(v,x,h-7,3.3,5.6,P.amber)
    P.box(v,.5,.5,w-1,h-1,P.note,81,1,2)
    P.label(v,13,19,"3D   /   "..b.a.spec.serial,12,P.foam,P.left,252,1.1,true)
    P.label(v,w-13,19,string.format("%03d°",floor(b.yaw%360)),12,P.ice,P.right,253,1.1,true)
end
function D.journal(s,parent)
    local x=UI.Panel{position="absolute",top=48,right=39,width=404,height=749}
    parent:AddChild(x)
    art(x,0,0,404,749,function(v,w,h)
        if not s.book then return end
        local b=s.book --[[@as FieldDisplay]]
        local a=b.a
        C.back(v,w,h,P.amber,1)
        C.heading(v,"FIELD   /   02",T"desk.beasts",P.amber)
        P.label(v,w-24,61,a.spec.code,14,P.sand,P.right,240,2.3,true)
        P.text(v,w*.5,470,T"desk.turn",13,P.note,P.mid,255,.4)
        P.text(v,24,565,T("beast."..a.kind),21,P.foam,P.left,255,1.,true)
        P.text(v,w-24,565,T("desk.beast."..b.index..".habitat"),14,P.aqua,P.right,255,.44,true)
        P.line(v,24,589,w-24,589,P.muted,113)
        for i,line in ipairs(P.wrap(v,T("desk.beast."..b.index..".notes"),15,w-48,.34)) do
            P.text(v,24,604+27*i,line,15,i==3 and P.amber or P.ice,P.left,255,.34)
        end
        P.kite(v,27,723,3.41,4.31,P.aqua)
        local saved=s.g.focus.studied[b.index]
        P.text(v,w-24,723,T(saved and "desk.sketched" or "desk.unsketched"),13,saved and P.aqua or P.muted,P.right,235,.52)
        P.text(v,41,723,T("desk.sketches",s.g.focus.count),13,P.note,P.left,239,.6)
    end)
    for i=1,4 do
        key(x,"unit-"..i,24+(i-1)*90,109,86,41,"tab",function() return T("beast."..s.g.herd[i].kind) end,
            function() s.book:load(i) end,function() return s.book and s.book.index==i end,P.amber)
    end
    art(x,24,166,356,282,function(v,w,h)
        if not s.book then return end
        s.book:render(v,0,0,w,h)
        marks(v,s.book,w,h)
    end,{
        id="turntable",cursor="grab",onPointerDown=function(e)
            local b=s.book
            b.grab,b.drag,b.lastY=true,e.x,e.y
        end,
        onPointerMove=function(e)
            local b=s.book
            if b and b.grab then
                b.yaw=(b.yaw+(e.x-b.drag)*.62)%360
                b.tilt=max(-27.,min(68.,b.tilt+(e.y-b.lastY)*.31))
                b.drag,b.lastY,b.hold=e.x,e.y,2.39
            end
        end,
        onPointerUp=function() s.book.grab=false end,
        onPointerLeave=function() if s.book then s.book.grab=false end s.zoomable=false end,
        onPointerEnter=function() s.zoomable=true end})
    for i,word in ipairs({"rest","act"}) do
        key(x,"anatomy-"..i,24+(i-1)*180,493,176,37,"tab",function() return T("desk."..word) end,
            function() s.book:part(i) end,function() return s.book and s.book.mode==i end,i==1 and P.amber or P.aqua)
    end
end
function D.open(s)
    local overlay=UI.Panel{width="100%",height="100%",position="absolute",top=0,left=0,pointerEvents="box-none"}
    D.dials(s,overlay)
    D.journal(s,overlay)
    s.root:AddChild(overlay)
    return overlay
end

function D.pause(s)
    local layer=UI.Panel{width="100%",height="100%",position="absolute",top=0,left=0,
        flexDirection="row",alignItems="center",justifyContent="center"}
    art(layer,0,0,"100%","100%",function(v,w,h)
        s.journal.background(v,w,h)
    end)
    local panel=UI.Panel{width=1240,height=794}
    layer:AddChild(panel)
    local pending,untilTime="",0.
    art(panel,0,0,1240,794,function(v,w,h)
        local j=s.g.journey
        P.rose(v,29,39,72)
        P.title(v,76,29,T"notebook.title",27,P.foam,P.left,4,255,nil,164)
        P.title(v,78,58,Book.wordmark,12,P.gold,P.left,3.2)
        P.line(v,0,85,w,85,P.gold,97)
        local goal=j.detour and T"notebook.flowers".."    /    "..T(s.g.flowers.name) or T("act."..j.act).."    /    "..T(j.title)
        P.label(v,w,26,goal,15,P.gold,P.right,255,1.2,true,330)
        P.label(v,w,53,j.label,16,P.paper,P.right,255,.4,false,330)
        P.line(v,0,724,w,724,P.gold,94)
        P.text(v,722,764,T(Keys.device=="pad" and "notebook.pad_footer" or "notebook.footer"),15,P.mist,P.mid,255,.4,false,384)
    end)
    key(panel,"resume",0,738,154,54,"resume",function() return T"notebook.resume" end,function() s:panels(false,false) end)
    key(panel,"restore",168,738,200,54,"menu",function()
        return T(s.g.journey.up and "notebook.beacon" or "notebook.recover")
    end,function()
        s:panels(false,false)
        s.g.journey:recover(s.g)
    end,nil,nil,"recover")
    key(panel,"settings",382,738,140,54,"menu",function() return T"notebook.settings" end,function() s:options() end,nil,nil,"stow")
    local function confirm(id,x,label,action)
        local function armed() return id==pending and s.clock<untilTime end
        key(panel,id,x,738,158,54,"menu",function()
            return armed() and T("notebook.again",T(label)) or T(label)
        end,function()
            if armed() then action() else pending,untilTime=id,s.clock+3.5 end
        end,armed)
    end
    confirm("newrun",922,"notebook.restart",function()
        s:panels(false,false)
        s.g.journey:again(s.g)
    end)
    confirm("quit",1082,"notebook.quit",function() s.g.exiting=true end)
    s.journal=Notebook.open(s,panel)
    local enter=s.journal.enter
    s.journal.enter=function() pending="" enter() end
    s.root:AddChild(layer)
    return layer
end
return D
