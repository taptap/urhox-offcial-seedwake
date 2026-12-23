-- The title shares the game's UI scale, type, key bindings and input cursor.
local UI=require "urhox-libs/UI"
local P=require "Game.Interface.Pen"
local C=require "Game.Interface.Controls"
local bindings=require("Game.Interface.Notebook").bindings
local Command=require "Game.Command"
local Choice=UI.Widget:Extend("HarborChoice")
local T={}
T.__index=T

local function quit(v,w,h)
    P.band(v,0,0,w,h,P.oil,196)
    P.rose(v,w*.5,h*.5-155,96)
    P.label(v,w*.5,h*.5-49,"要退出游戏吗？",32,P.paper,P.mid,255,4)
end

local function guide(v,w,h)
    local x=w*.5
    P.band(v,0,0,w,h,P.oil,212)
    nvgSave(v)
    nvgTranslate(v,x-480,h*.5-328)
    P.rose(v,480,51,72)
    P.title(v,484,126,"操作指南",43,P.paper,P.mid,7)
    for i=0,1 do
        local left=40+i*474
        P.kite(v,left+5,207,4,8,P.gold)
        P.label(v,left+24,206,i==0 and "行进与潜泳" or "与世界互动",21,P.gold,P.left,255,3,true)
        P.fade(v,left,234,414,1,P.gold,201,12)
        for n=1,6 do
            local row=bindings[n+6*i]
            local y=218+n*48
            P.key(v,left,y,row[1],P.sand)
            P.label(v,left+(i==0 and 108 or 83),y-1,row[2],19,P.paper)
        end
    end
    P.fade(v,40,543,440,1,P.gold,0,138)
    P.fade(v,480,543,440,1,P.gold,138,0)
    P.kite(v,480,543,8,3,P.gold)
    P.label(v,480,576,"游戏中按 Esc 打开守灯手记，随时查看操作指南。",17,P.ice,P.mid,245,1)
    nvgRestore(v)
end

function Choice:Render(v)
    local props=self.props
    local title=props.screen
    local x,y,w,h=self:GetAbsoluteRect()
    local cx,cy=x+w*.5,y+h*.5
    local selected=title.index==props.index
    local pulse=.5+.5*math.sin(title.time*2.6)
    if selected then
        P.print(v,"LeafStroke.png",cx-156,cy-35,312,70,.96)
        for sign=-1,1,2 do
            local tip=cx+sign*(104+pulse*4)
            P.kite(v,tip,cy,9,3,P.oil,238)
            P.kite(v,tip-sign*13,cy,2,2,P.oil,216)
        end
        P.text(v,cx+3,cy-1,props.label,24,P.oil,P.mid,255,6,true)
    else
        P.label(v,cx+3,cy,props.label,21,P.paper,P.mid,248,5)
    end
end

local function addButton(t,parent,i,y,label)
    local item=Choice(C.at(0,y,320,66,{
        index=i,label=label,screen=t,cursor="pointer",
        onPointerEnter=function() t:focus(i) end,
        onClick=function() t.intent=i end
    }))
    parent:AddChild(item)
end

local function center(width)
    return UI.Panel{position="absolute",top=0,left=0,width=width,height="100%",
        alignItems="center",justifyContent="center",pointerEvents="box-none"}
end

function T.new(g)
    local self=setmetatable({g=g,page="main",index=1,time=0.,pages={}},T)
    local layer=center("100%")
    self.layer=layer
    for _,page in ipairs({"main","quit","guide"}) do
        local panel=center(page=="main" and "44%" or "100%")
        self.pages[page]=panel
        layer:AddChild(panel)
        if page~="main" then C.art(panel,0,0,"100%","100%",page=="guide" and guide or quit) end
        local box=UI.Panel{width=320,height=720,pointerEvents="box-none"}
        panel:AddChild(box)
        if page=="main" then
            addButton(self,box,1,370,"开始游戏")
            addButton(self,box,2,439,"操作指南")
            addButton(self,box,3,508,"退出游戏")
        elseif page=="quit" then
            addButton(self,box,1,369,"返回标题")
            addButton(self,box,2,444,"退出游戏")
        else
            addButton(self,box,1,641,"返回标题")
        end
        panel:SetVisible(page=="main")
    end
    g.visor.root:AddChild(layer)
    g.report("VH/TITLE main")
    return self
end

function T:focus(index)
    if self.index==index then return end
    self.index=index
    if self.g.sound then self.g.sound:emit("ripple",nil,.083,1.28) end
end

function T:open(page,index)
    self.pages[self.page]:SetVisible(false)
    self.page,self.index=page,index
    self.pages[page]:SetVisible(true)
    if self.g.sound then self.g.sound:emit("spring",nil,.146,1.07) end
    self.g.report("VH/TITLE "..page)
end

local function pressed(key)
    return input:GetKeyPress(key)
end

function T:update(dt)
    self.time=self.time+dt
    local page=self.page
    local count=page=="main" and 3 or page=="quit" and 2 or 1
    local click=self.intent
    self.intent=nil
    if pressed(KEY_ESCAPE) or input:GetMouseButtonPress(MOUSEB_RIGHT) then
        if page=="main" then self:open("quit",1)
        else self:open("main",page=="guide" and 2 or 3) end
        return
    end
    if pressed(KEY_UP) or pressed(KEY_W) then self:focus((self.index-2)%count+1)
    elseif pressed(KEY_DOWN) or pressed(KEY_S) then self:focus(self.index%count+1) end
    local choice=click or ((pressed(KEY_RETURN) or pressed(KEY_SPACE)) and self.index)
    if not choice then return end
    if page=="guide" then self:open("main",2)
    elseif page=="quit" then
        if choice==1 then self:open("main",3)
        else self.g.exiting=true self.g.report("VH/TITLE exit") end
    elseif choice==1 then
        local g=self.g
        g.visor.root:RemoveChild(self.layer)
        -- Discard the click and cursor warp before the opening camera takes over.
        g.entryHeld=Command.read()
        g.visor.block=.14
        Command.cursor(false)
        g.report("VH/TITLE start")
        return true
    elseif choice==2 then self:open("guide",1)
    else self:open("quit",1) end
end

return T
