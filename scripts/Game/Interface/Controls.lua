-- Compact, focusable controls for a keyboard-and-mouse survey instrument.
local UI=require "urhox-libs/UI"
local P=require "Game.Interface.Pen"
local Keys=require "Game.Keys"
local W=UI.Widget:Extend("LampSwitch")
local Back=UI.Widget:Extend("InstrumentEtching")
local M={}
function Back:Render(v)
    local x,y,w,h=self:GetAbsoluteRect()
    nvgSave(v)
    nvgTranslate(v,x,y)
    self.props.paint(v,w,h)
    nvgRestore(v)
end
function W:Render(v)
    local x,y,w,h=self:GetAbsoluteRect()
    local p=self.props
    local kind=p.kind
    local selected=p.active and p.active()
    local hot=p.over==true
    local text=p.caption
    if type(text)=="function" then text=text() end
    local ink=p.accent or P.gold
    local c=selected and ink or (hot and P.foam or P.ice)
    local half=x+w*.5
    local k=y+h*.5
    if kind=="menu" or kind=="resume" then
        local action=p.action or kind=="resume" and "menu"
        local key=action and Keys.label(action)
        local color=selected and P.coral or hot and P.sand or kind=="resume" and P.gold or P.mist
        if hot then P.fade(v,x,y,w,h,color,0,29,true) end
        if key then
            local width=P.key(v,x+1,k,key,color)
            P.text(v,x+width+12,k-1,text,17,color,P.left,255,.7,false,w-width-14)
        else
            if selected then P.line(v,x+8,k+19,x+w-8,k+19,P.coral,235,1.4) end
            P.text(v,half,k-1,text,16,color,P.mid,255,1.25,selected,w-6)
        end
    elseif kind=="section" then
        local color=selected and P.oil or hot and P.sand or P.paper
        if selected then
            P.print(v,"LeafStroke.png",x-18,k-31,w+36,62)
            P.kite(v,half,k+44,8,3,P.sand)
        elseif hot then P.print(v,"LeafStroke.png",x-14,k-30,w+28,60,.15) end
        P.text(v,half,k,text,18,color,P.mid,255,1.1,selected,w+6)
    elseif kind=="track" then
        local color=hot and P.foam or P.amber
        P.print(v,"LeafStroke.png",x-19,k-34,w+26,68,hot and .25 or .091)
        local cap=P.key(v,x+4,k,Keys.label"track",color)
        local start=x+cap+21
        P.text(v,start,k-1,text,19,color,P.left,255,1.4,true,w-cap-66)
        local tip=x+w-(hot and 14 or 24)
        local stroke=math.max(x+177,start+math.min(w-cap-66,P.width(v,text,19,1.4,true))+12)
        if stroke<tip-8 then P.line(v,stroke,k,tip,k,color,210,1) end
        P.kite(v,tip,k,7,3,color)
    elseif kind=="switch" then
        P.fade(v,x,y,w,h,ink,hot and 49 or 14,0)
        P.text(v,x+13,k-.3,text,15,c,P.left,255,0,false,w-62)
        local b=x+w-24
        P.band(v,b-15,k-7,30,14,selected and ink or P.muted,selected and 73 or 125,8)
        b=b+(selected and 8 or -8)
        P.dot(v,b,k,5,selected and ink or P.note)
        if selected then P.gleam(v,b,k,2.1,ink,1.31) end
    elseif kind=="tab" then
        if hot or selected then P.fade(v,x,y,w,h,ink,0,hot and 68 or 40,true) end
        P.text(v,half,k-2,text,16,c,P.mid,250,.6,selected,w-6)
        P.band(v,x,y+h-2,w,selected and 2 or 1,selected and ink or P.note,selected and 237 or 104)
        if selected then P.kite(v,half,y+h-1,6,3.5,ink) end
    elseif kind=="major" then
        P.print(v,"LeafStroke.png",x-12,y-6,w+24,h+12,hot and 1 or .84)
        P.text(v,half,k-.6,text,16,P.oil,P.mid,255,1.4,true,w-24)
    else
        if hot then P.fade(v,x,y,w,h,ink,32,0,true) end
        P.line(v,x,y+h,x+w,y+h,hot and ink or P.mist,hot and 238 or 81)
        P.text(v,half,k-.6,text,15,hot and ink or c,P.mid,253,.31,false,w-8)
    end
end
function M.at(x,y,w,h,props)
    local m=props or {}
    m.position="absolute"
    m.left=x m.top=y
    m.width=w m.height=h
    return m
end
function M.art(container,x,y,w,h,render,props)
    local p=M.at(x,y,w,h,props)
    p.paint=render
    if not props then p.pointerEvents="none" end
    local view=Back(p)
    container:AddChild(view)
    return view
end
-- Action shows the key bound to it in front of the caption.
function M.key(container,id,x,y,w,h,kind,text,click,active,accent,action)
    local button=W(M.at(x,y,w,h,{id=id,kind=kind,caption=text,active=active,accent=accent,action=action,
        cursor="pointer",onPointerEnter=function(_,b)
            b.props.over=true
            b:Animate({keyframes={[0]={translateY=2},[1]={translateY=0}},duration=.16,easing="easeOutCubic"})
        end,
        onPointerLeave=function(_,b) b.props.over=false end,onClick=click}))
    container:AddChild(button)
    return button
end
function M.back(v,w,h,c,row)
    P.band(v,0,0,w,h,P.oil,240)
    nvgSave(v)
    nvgIntersectScissor(v,0,0,w,143)
    P.print(v,"Frontispiece.jpg",0,-143*row,w,286,.65)
    P.fade(v,0,0,w,143,P.oil,151,0)
    P.fade(v,0,0,w,143,P.oil,0,255,true)
    nvgRestore(v)
    P.fade(v,0,0,w,2,c,246,0)
    P.fade(v,24,89,w-48,1,c,201,0)
    P.kite(v,28,89,6,3,c)
end
function M.heading(v,tag,line,color)
    P.text(v,25,29,tag,12,color,P.left,255,2.2,true)
    P.title(v,24,61,line,25,P.foam)
end
function M.section(v,x,y,w,num,word)
    P.text(v,x,y,num,12,P.amber,P.left,252,.81,true)
    P.line(v,x+28,y-6,x+28,y+6,P.muted,191,1)
    P.text(v,x+40,y,word,15,P.ice,P.left,242,.63,true)
    P.line(v,x+math.max(118,54+P.width(v,word,15,.63,true)),y,x+w,y,P.muted,96,1)
end
return M
