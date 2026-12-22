local UI=require "urhox-libs/UI"
local P=require "Game.Interface.Pen"
local C=require "Game.Interface.Controls"
local Book=require "Game.Journal"
local Notebook=require "Game.Interface.Notebook"
local key,at,art=C.key,C.at,C.art
local min,max,floor=math.min,math.max,math.floor
local presets={{"dusk","黄昏"},{"storm","暴雨"},{"dive","潜海"},{"night","星夜"}}
local switches={
    {"ssgi","SSGI"},{"ssr","SSR"},{"fog","体积雾"},{"wet","雨湿表面"},
    {"iris","光斑投影"},{"lens","景深"},{"pulse","探灯扫描"},{"perf","性能叠层"}
}
local habitats={"望船岬   /   引航","海底旧站   /   巡灯","山腹泵站   /   排水","断桥   /   巡桥"}
local notes={
    {"遇见逆风，它会把两面斜帆压低。","红帆上的白横带，是旧港引航员的旗号。","射灯救出帆鹿，靠近按 E 上鞍。"},
    {"它沿着旧航道巡视夜间沉船。","腹灯扫过海床时，前鳍会先于后鳍掠下。","游过东站的银鱼群，给鳐灯让路。"},
    {"涨潮时，六条腿撑住整座泵站。","飞轮带动两排汽缸，三盏灯各连一道阀。","主阀退圈，西舷架盾，东舷断索。"},
    {"两只前钳轮流敲击桥梁。","它沿着旧桥巡查松动的铆钉。","放慢帆鹿，在桥边观察它让路。"}
}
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
        C.heading(v,"TIDE   /   01","渲染检视台",P.gold)
        P.text(v,24,119,"岛屿时间",15,P.ice,P.left,255,.45,true)
        P.text(v,r-24,119,clock(w.hour),19,P.aqua,P.right,255,1.,true)
        for i=0,8 do
            local u=32+i*39.5
            P.line(v,u,171,u,i%2==0 and 178 or 174,P.note,218)
            if i%2==0 then P.text(v,u,193,string.format("%02d",i*3),11,P.note,P.mid,244,1) end
        end
        C.section(v,24,295,332,"01","渲染对照")
        C.section(v,24,536,332,"02","场景操作")
        P.text(v,190,682,s.note or "录制时将退出本轮游戏，按固定帧率重演。",13,P.note,P.mid,255,.12)
    end)
    s.slider=UI.Slider(at(24,136,332,32,{id="island-hour",min=0,max=24,step=1/12,value=w.hour,trackHeight=3,
        thumbSize=15,trackFillColor=P.aqua,trackBgColor=P.muted,thumbColor=P.aqua,thumbBorderWidth=0,
        onChange=function(_,value) if not s.binding then s:time(value) end end}))
    x:AddChild(s.slider)
    for i,btn in ipairs(presets) do
        key(x,"weather-"..btn[1],24+(i-1)*84,218,80,42,"tab",btn[2],
            function() s:weather(btn[1]) end,function() return w.mode==btn[1] end)
    end
    for i,toggle in ipairs(switches) do
        local k=toggle[1]
        key(x,"pass-"..k,24+(i-1)%2*170.,317+((i-1)//2)*47,162,40,"switch",toggle[2],
            function() s:toggle(k) end,function() return s.flags[k] end)
    end
    key(x,"camera",24,559,162,42,"soft",function() return s.g.orbit.free and "返回角色   F9" or "自由相机   F9" end,
        function() s:flight() end)
    key(x,"repair",194,559,162,42,"soft","复位闸门与机械兽",function() s:repair() end)
    key(x,"record",24,615,332,46,"major","录制实机 PV     /     75 s",function() s:record() end,nil,P.amber)
    key(x,"back",24,704,332,30,"soft","返回    Tab",function() s:panels(false,false) end)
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
        C.heading(v,"FIELD   /   02","机械兽图鉴",P.amber)
        P.label(v,w-24,61,a.spec.code,14,P.sand,P.right,240,2.3,true)
        P.text(v,w*.5,470,"左右拖动旋转     /     滚轮缩放",13,P.note,P.mid,255,.4)
        P.text(v,24,565,a.spec.title,21,P.foam,P.left,255,1.,true)
        P.text(v,w-24,565,habitats[b.index],14,P.aqua,P.right,255,.44,true)
        P.line(v,24,589,w-24,589,P.muted,113)
        local meta=notes[b.index]
        for i=1,3 do P.text(v,24,604+27*i,meta[i],15,i==3 and P.amber or P.ice,P.left,255,.34) end
        P.kite(v,27,723,3.41,4.31,P.aqua)
        local saved=s.g.focus.studied[b.index]
        P.text(v,w-24,723,saved and "已记录" or "野外待观察",13,saved and P.aqua or P.muted,P.right,235,.52)
        P.text(v,41,723,"野外写生   "..s.g.focus.count.." / 4",13,P.note,P.left,239,.6)
    end)
    for i=1,4 do
        key(x,"unit-"..i,24+(i-1)*90,109,86,41,"tab",s.g.herd[i].spec.title,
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
    for i,word in ipairs({"自然姿态","行为观察"}) do
        key(x,"anatomy-"..i,24+(i-1)*180,493,176,37,"tab",word,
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
        P.title(v,76,29,"守灯手记",27,P.foam,P.left,4)
        P.title(v,78,58,Book.wordmark,12,P.gold,P.left,5)
        P.line(v,0,85,w,85,P.gold,97)
        local goal=j.detour and ("野花册    /    "..s.g.flowers.name) or Book.acts[j.act].."    /    "..j.title
        P.label(v,w,26,goal,15,P.gold,P.right,255,1.2,true)
        P.label(v,w,53,j.label,16,P.paper,P.right,255,.4)
        P.line(v,0,724,w,724,P.gold,94)
        P.text(v,620,764,"W / S   分类       A / D   翻页       Tab   检视台       F9   自由相机",15,P.mist,P.mid,255,.51)
    end)
    key(panel,"resume",0,738,150,54,"resume","继续旅程",function() s:panels(false,false) end)
    key(panel,"restore",180,738,160,54,"menu",function()
        return s.g.journey.up and "看向信标" or "返回落脚点"
    end,function()
        s:panels(false,false)
        s.g.journey:recover(s.g)
    end)
    local function confirm(id,x,label,action)
        local function armed() return id==pending and s.clock<untilTime end
        key(panel,id,x,738,158,54,"menu",function()
            return armed() and "再次点击"..label or label
        end,function()
            if armed() then action() else pending,untilTime=id,s.clock+3.5 end
        end,armed)
    end
    confirm("newrun",922,"重新启程",function()
        s:panels(false,false)
        s.g.journey:again(s.g)
    end)
    confirm("quit",1082,"退出游戏",function() s.g.exiting=true end)
    s.journal=Notebook.open(s,panel)
    local enter=s.journal.enter
    s.journal.enter=function() pending="" enter() end
    s.root:AddChild(layer)
    return layer
end
return D
