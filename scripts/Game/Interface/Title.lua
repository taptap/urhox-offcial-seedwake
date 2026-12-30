-- The title shares the game's UI scale, type, key bindings and input cursor.
local UI=require "urhox-libs/UI"
local P=require "Game.Interface.Pen"
local C=require "Game.Interface.Controls"
local T=require "Game.Text"
local Keys=require "Game.Keys"
local Save=require "Game.Save"
local Options=require "Game.Interface.Options"
local Vista=require "Game.Interface.Vista"
local keyTable=require("Game.Interface.Notebook").keyTable
local Command=require "Game.Command"
local Choice=UI.Widget:Extend("HarborChoice")
local M={}
M.__index=M

local function question(text)
    return function(v,w,h)
        P.band(v,0,0,w,h,P.oil,176)
        P.rose(v,w*.5,h*.5-155,96)
        P.label(v,w*.5,h*.5-49,T(text),32,P.paper,P.mid,255,4,false,w-120)
    end
end

local function guide(v,w,h)
    local x=w*.5
    P.band(v,0,0,w,h,P.oil,206)
    nvgSave(v)
    nvgTranslate(v,x-480,h*.5-328)
    P.rose(v,480,51,72)
    P.title(v,484,126,T"guide.title",43,P.paper,P.mid,7)
    for i=0,1 do
        local left=40+i*474
        P.kite(v,left+5,207,4,8,P.gold)
        P.label(v,left+24,206,T(i==0 and "guide.moving" or "guide.acting"),21,P.gold,P.left,255,3,true)
        P.fade(v,left,234,414,1,P.gold,201,12)
    end
    keyTable(v,40,266,474,430,48)
    P.fade(v,40,543,440,1,P.gold,0,138)
    P.fade(v,480,543,440,1,P.gold,138,0)
    P.kite(v,480,543,8,3,P.gold)
    P.label(v,480,576,T"title.guide_note",17,P.ice,P.mid,245,1)
    nvgRestore(v)
end

local function chapterList(v,w,h)
    -- The place itself stays visible on the right.
    P.fade(v,0,0,w*.74,h,P.oil,232,0)
    P.label(v,74,h*.5-318,T"chapter.heading",30,P.paper,P.left,255,3)
    P.label(v,76,h*.5+318,T"chapter.note",16,P.mist,P.left,235,.6)
end

function Choice:Render(v)
    local props=self.props
    local title=props.screen
    local x,y,w,h=self:GetAbsoluteRect()
    local cx,cy=x+w*.5,y+h*.5
    local selected=title.index==props.index
    local pulse=.5+.5*math.sin(title.time*2.6)
    if props.chapter then
        if selected then
            P.fade(v,x,y,w,h,P.gold,62,0)
            P.band(v,x,y+9,3,h-18,P.gold,255)
        end
        P.title(v,x+24,cy,("%02d"):format(props.chapter),25,selected and P.gold or P.note,P.left,1,255,"caption")
        P.label(v,x+72,cy-12,T("chapter."..props.chapter..".name"),21,selected and P.foam or P.paper,P.left,255,1.4,true,w-90)
        P.label(v,x+72,cy+15,T("chapter."..props.chapter..".about"),16,selected and P.sand or P.mist,P.left,246,.5,false,w-90)
        return
    end
    local label=T(props.label)
    if selected then
        P.print(v,"LeafStroke.png",cx-156,cy-31,312,62,.96)
        for sign=-1,1,2 do
            local tip=cx+sign*(114+pulse*4)
            P.kite(v,tip,cy,9,3,P.oil,238)
            P.kite(v,tip-sign*13,cy,2,2,P.oil,216)
        end
        P.text(v,cx+3,cy-1,label,23,P.oil,P.mid,255,5,true,190)
    else
        P.label(v,cx+3,cy,label,20,P.paper,P.mid,248,4,false,240)
    end
end

local function column(width)
    return UI.Panel{position="absolute",top=0,left=0,width=width,height="100%",
        alignItems="center",justifyContent="center",pointerEvents="box-none"}
end

---@param g ArkSession
function M.new(g)
    local self=setmetatable({g=g,page="main",index=1,time=0.,pages={},items={}},M)
    self.saved=Save.read()
    self.vista=Vista.new(g)
    self.layer=column("100%")
    local function page(name,width,paint,list)
        local panel=column(width)
        self.pages[name],self.items[name]=panel,{}
        self.layer:AddChild(panel)
        if paint then C.art(panel,0,0,"100%","100%",paint) end
        local box=UI.Panel{width=name=="chapters" and 560 or 320,height=720,pointerEvents="box-none"}
        if name=="chapters" then box:SetStyle({position="absolute",left=56,top="50%",marginTop=-360}) end
        panel:AddChild(box)
        for i,row in ipairs(list) do
            self.items[name][i]=row
            box:AddChild(Choice(C.at(0,row.y,row.chapter and 560 or 320,row.chapter and 84 or 60,{
                index=i,label=row.label,chapter=row.chapter,screen=self,cursor="pointer",
                onPointerEnter=function() self:focus(i) end,
                onClick=function() self.intent=i end
            })))
        end
        panel:SetVisible(name=="main")
    end
    local main={}
    local function add(label,run) main[#main+1]={label="title."..label,run=run} end
    if self.saved then add("resume",function() return self:leave(function() Save.apply(g,self.saved) end) end) end
    add("start",function()
        if self.saved then self:open("overwrite",2) else return self:leave() end
    end)
    add("chapters",function() self:open("chapters",1) end)
    -- Straight to the switches for weather, time and render passes, in the scene of
    -- the save or on the cape.
    add("inspector",function()
        self:leave(function() if self.saved then Save.apply(g,self.saved) end end)
        g.visor:panels(true,false)
        return true
    end)
    add("settings",function() self:options() end)
    add("guide",function() self:open("guide",1) end)
    add("quit",function() self:open("quit",1) end)
    for i,row in ipairs(main) do row.y=(self.saved and 366 or 380)+(i-1)*(self.saved and 49 or 53) end
    page("main","44%",nil,main)
    page("quit","100%",question("title.really_quit"),{
        {label="title.back",y=369,run=function() self:back() end},
        {label="title.quit",y=440,run=function() g.exiting=true g.report("VH/TITLE exit") end}})
    page("overwrite","100%",question("title.really_start"),{
        {label="title.overwrite",y=369,run=function() return self:leave(function() g.journey:again(g) end) end},
        {label="title.back",y=440,run=function() self:back() end}})
    page("guide","100%",guide,{{label="title.back",y=641,run=function() self:back() end}})
    local chapters={}
    for i=1,Save.chapters do
        chapters[i]={chapter=i,y=74+(i-1)*92,run=function()
            return self:leave(function() Save.chapter(g,i) end)
        end}
    end
    page("chapters","100%",chapterList,chapters)
    g.visor.root:AddChild(self.layer)
    g.report("VH/TITLE main save="..tostring(self.saved and self.saved.step))
    return self
end

function M:focus(index)
    if self.index==index then return end
    self.index=index
    if self.g.sound then self.g.sound:emit("ripple",nil,.083,1.28) end
end

function M:open(page,index)
    if self.page=="main" then self.entry=self.index end
    self.pages[self.page]:SetVisible(false)
    self.page,self.index=page,index
    self.pages[page]:SetVisible(true)
    if self.g.sound then self.g.sound:emit("spring",nil,.146,1.07) end
    self.g.report("VH/TITLE "..page)
end

-- To the row the page was opened from.
function M:back() self:open("main",self.entry or 1) end

function M:options()
    self.settings=Options.new(self.g)
    self.pages[self.page]:SetVisible(false)
    self.g.visor.root:AddChild(self.settings.layer)
    self.g.report("VH/TITLE settings")
end

-- Start playing. Prepare runs before the first frame of the voyage.
function M:leave(prepare)
    local g=self.g
    self.vista:close()
    g.visor.root:RemoveChild(self.layer)
    if prepare then prepare() end
    -- Discard the click and cursor warp before the opening camera takes over.
    g.entryHeld=Command.read()
    g.visor.block=.14
    Command.cursor(false)
    g.report("VH/TITLE start")
    return true
end

function M:update(dt)
    self.time=self.time+dt
    self.vista:show(self.page=="chapters" and self.index or 1)
    self.vista:update(dt)
    local step=Command.menu(dt)
    if self.settings then
        if self.settings:update(dt,step) then
            self.g.visor.root:RemoveChild(self.settings.layer)
            self.settings=nil
            self.pages[self.page]:SetVisible(true)
        end
        return
    end
    local items=self.items[self.page]
    local click=self.intent
    self.intent=nil
    if step.back then
        if self.page=="main" then self:open("quit",1) else self:back() end
        return
    end
    if step.y~=0 then self:focus((self.index-1+step.y)%#items+1) end
    local choice=click or step.accept and self.index
    if choice then
        self.index=choice
        return items[choice].run()
    end
end

return M
