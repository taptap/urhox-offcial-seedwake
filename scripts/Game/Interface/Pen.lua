-- Graphic vocabulary of the expedition: parallax sights, a seed in cross-section
-- and the same jade / saffron lamps as the archive below the sea. UI widgets own the context.
local UI=require "urhox-libs/UI"
local min,max=math.min,math.max
local P={
    ice={218,233,225},foam={255,252,237},aqua={140,234,209},amber={248,209,137},
    note={166,195,190},muted={104,142,139},coral={255,133,104},slate={25,64,67},cove={9,36,40},
    ocean={4,17,23},ink={1,10,15},sand={255,241,193},
    oxide={147,54,39},paper={249,245,236},gold={229,193,132},mist={189,194,191},
    oil={7,12,16},sun={255,212,132},mint={142,241,223},
    mid=NVG_ALIGN_CENTER,left=NVG_ALIGN_LEFT,right=NVG_ALIGN_RIGHT
}
local function fill(v,c,a)
    nvgFillColorRGBA(v,c[1],c[2],c[3],a or 255)
    nvgFill(v)
end
local function stroke(v,c,a,s)
    nvgStrokeWidth(v,s or 1)
    nvgStrokeColorRGBA(v,c[1],c[2],c[3],a or 255)
    nvgStroke(v)
end
function P.line(v,x,y,u,w,c,a,s)
    nvgBeginPath(v)
    nvgMoveTo(v,x,y)
    nvgLineTo(v,u,w)
    stroke(v,c,a,s)
end
function P.band(v,x,y,w,h,c,a,r)
    nvgBeginPath(v)
    if r then nvgRoundedRect(v,x,y,w,h,r) else nvgRect(v,x,y,w,h) end
    fill(v,c,a)
end
function P.box(v,x,y,w,h,c,a,s,r)
    nvgBeginPath(v)
    nvgRoundedRect(v,x,y,w,h,r or 2)
    stroke(v,c,a,s)
end
function P.fade(v,x,y,w,h,c,a,b,vertical)
    nvgBeginPath(v)
    nvgRect(v,x,y,w,h)
    nvgFillPaint(v,nvgLinearGradient(v,x,y,vertical and x or x+w,vertical and y+h or y,
        nvgRGBA(c[1],c[2],c[3],a),nvgRGBA(c[1],c[2],c[3],b)))
    nvgFill(v)
end
function P.dot(v,x,y,r,c,a)
    nvgBeginPath(v)
    nvgCircle(v,x,y,r)
    fill(v,c,a)
end
function P.arc(v,x,y,r,f,t,c,a,s)
    if t-f<.0001 then return end
    nvgBeginPath(v)
    nvgArc(v,x,y,r,f,t,NVG_CW)
    stroke(v,c,a,s)
end
function P.gleam(v,x,y,r,c,intensity)
    -- Linear-light bloom is applied only to the hot core. Separate the unclamped
    -- emissive radiance used for the halo from the display-referred centre.
    local f=intensity/255
    local b,g,d=c[1]*f,c[2]*f,c[3]*f
    if intensity>1 then
        local radius=r*7.2
        nvgBeginPath(v)
        nvgCircle(v,x,y,radius)
        nvgFillPaint(v,nvgRadialGradient(v,x,y,r*.37,radius,nvgRGBAf(b,g,d,.319),nvgRGBAf(b,g,d,0)))
        nvgFill(v)
    end
    nvgBeginPath(v)
    nvgCircle(v,x,y,r)
    nvgFillColor(v,nvgRGBAf(min(1,b),min(1,g),min(1,d),1))
    nvgFill(v)
end
function P.kite(v,x,y,w,h,c,a,thickness)
    nvgBeginPath(v)
    nvgMoveTo(v,x,y-h)
    nvgLineTo(v,x+w,y)
    nvgLineTo(v,x,y+h)
    nvgLineTo(v,x-w,y)
    nvgClosePath(v)
    if thickness then stroke(v,c,a,thickness) else fill(v,c,a) end
end
-- The same finished seal appears in the field and beside each recorded entry.
function P.checked(v,x,y,r,c)
    P.dot(v,x,y,r+1,P.oil,221)
    P.arc(v,x,y,r,-1.32,4.43,c,223,1.2)
    P.line(v,x-r*.51,y,x-r*.14,y+r*.36,c,255,1.95)
    P.line(v,x-r*.19,y+r*.36,x+r*.56,y-r*.41,c,255,1.95)
    P.kite(v,x,y-r,1.7,2.6,P.gold,248)
end

-- Engraved direction finder, shared by the instrument and the paper log.
function P.bearing(v,x,y,r,c,a)
    nvgSave(v)
    nvgTranslate(v,x,y)
    nvgScale(v,r/100,r/100)
    P.arc(v,0,0,99,0,6.284,c,212,1.5)
    P.arc(v,0,0,79,0,6.284,c,117,1)
    for i=0,71 do
        local b=i*math.pi/36
        local k=i%9==0 and 75 or i%3==0 and 84 or 90
        P.line(v,k*math.cos(b),k*math.sin(b),95*math.cos(b),95*math.sin(b),c,208,i%3==0 and 2.7 or .9)
    end
    for i=0,3 do
        local b=i*math.pi*.5
        P.kite(v,65*math.cos(b),65*math.sin(b),3,4,c)
    end
    nvgRotate(v,a)
    P.kite(v,0,0,13,78,c,244,2)
    P.kite(v,0,-35,8,34,c)
    P.dot(v,0,0,6,c)
    nvgRestore(v)
end

function P.capsule(v,x,y,d,c)
    nvgSave(v)
    nvgTranslate(v,x,y)
    nvgScale(v,d/32,d/32)
    P.arc(v,0,0,14,-1.21,1.21,c,211,1.25)
    P.arc(v,0,0,14,1.93,4.35,c,211,1.25)
    for i=-1,1,2 do
        nvgBeginPath(v)
        nvgMoveTo(v,0,13)
        nvgBezierTo(v,2*i,5,17*i,-1,0,-14)
        nvgBezierTo(v,0,-6,8*i,-3,0,13)
        fill(v,c,245)
    end
    P.line(v,0,-18,0,18,c,181,1)
    P.gleam(v,0,1,2.6,c,1.87)
    P.kite(v,0,18,2.5,3.7,c)
    nvgRestore(v)
end
local function font(v,sz,align,tracking,bold)
    nvgFontFace(v,UI.Theme.FontFace("sans",bold and "bold" or "normal"))
    nvgFontSize(v,sz)
    nvgTextLetterSpacing(v,tracking or 0)
    nvgTextAlign(v,(align or NVG_ALIGN_LEFT)|NVG_ALIGN_MIDDLE)
end
local bounds={0.,0.,0.,0.}
-- Translations differ in length. Limit is the room this line has. A longer line
-- is set smaller, never cut off.
local function fit(v,s,sz,align,tracking,bold,limit)
    font(v,sz,align,tracking,bold)
    if not limit then return end
    local width=nvgTextBounds(v,0,0,s,bounds)
    if width>limit then
        local k=limit/width
        font(v,sz*k,align,(tracking or 0)*k,bold)
    end
end
function P.text(v,x,y,s,sz,c,align,a,tracking,bold,limit)
    if s=="" then return end
    fit(v,s,sz,align,tracking,bold,limit)
    nvgFillColorRGBA(v,c[1],c[2],c[3],a or 255)
    nvgText(v,x,y,s)
end
function P.label(v,x,y,s,sz,c,align,a,tracking,bold,limit)
    if s=="" then return end
    fit(v,s,sz,align,tracking,bold,limit)
    local opacity=max(0,min(a or 255,255))
    nvgFillColorRGBA(v,0,6,12,opacity*.91)
    nvgFontBlur(v,2.67)
    nvgText(v,x,y+1.27,s)
    nvgFontBlur(v,0)
    nvgFillColorRGBA(v,c[1],c[2],c[3],opacity)
    nvgText(v,x,y,s)
end
function P.width(v,s,sz,tracking,bold)
    font(v,sz,nil,tracking,bold)
    local width=nvgTextBounds(v,0,0,s,bounds)
    return width
end

-- Lines of a paragraph. A break in the text always holds. Latin wraps at spaces,
-- Chinese between any two characters except before closing punctuation.
local wrapped={}
local closing={["，"]=true,["。"]=true,["、"]=true,["！"]=true,["？"]=true,["」"]=true,["…"]=true,["；"]=true,["："]=true}
function P.wrap(v,s,sz,limit,tracking,bold)
    local id=s.."|"..sz.."|"..limit
    if wrapped[id] then return wrapped[id] end
    local lines={}
    for part in (s.."\n"):gmatch("(.-)\n") do
        local line,word="",""
        local function push()
            if word=="" then return end
            if line~="" and P.width(v,line..word,sz,tracking,bold)>limit then
                lines[#lines+1]=line:gsub("%s+$","")
                line=word:gsub("^%s+","")
            else line=line..word end
            word=""
        end
        for _,code in utf8.codes(part) do
            local ch=utf8.char(code)
            if code>=0x2e80 and not closing[ch] then push() word=ch
            elseif ch==" " then word=word..ch push()
            else word=word..ch end
        end
        push()
        lines[#lines+1]=line:gsub("%s+$","")
    end
    wrapped[id]=lines
    return lines
end
function P.title(v,x,y,s,sz,c,align,tracking,a,face,limit)
    nvgFontFace(v,face or "folio")
    nvgFontSize(v,sz)
    nvgTextLetterSpacing(v,tracking or 2)
    nvgTextAlign(v,(align or P.left)|NVG_ALIGN_MIDDLE)
    if limit then
        local width=nvgTextBounds(v,0,0,s,bounds)
        if width>limit then
            nvgFontSize(v,sz*limit/width)
            nvgTextLetterSpacing(v,(tracking or 2)*limit/width)
        end
    end
    nvgFillColorRGBA(v,c[1],c[2],c[3],a or 255)
    nvgText(v,x,y,s)
end

function P.ease(t)
    return 1-(1-min(1,max(0,t)))^3
end

-- Only one full-bleed painting is on screen at a time. Keep the smaller marks
-- resident across page turns without pinning the entire picture archive.
local plates={}
local context,painting
local function plate(v,name)
    local id=plates[name]
    if not id then
        id=nvgCreateImage(v,"Textures/Herbarium/"..name)
        assert(id>0,"Missing print: "..name)
        context,plates[name]=v,id
    end
    return id
end
function P.print(v,name,x,y,w,h,a)
    nvgBeginPath(v)
    nvgRect(v,x,y,w,h)
    nvgFillPaint(v,nvgImagePattern(v,x,y,w,h,0,plate(v,name),a or 1))
    nvgFill(v)
end

function P.painting(v,name,x,y,w,a)
    if painting and painting~=name then
        nvgDeleteImage(v,plates[painting])
        plates[painting]=nil
    end
    painting=name
    P.print(v,name,x,y,w,w*9/16,a)
end

function P.motes(v,w,h,t)
    for i=1,74 do
        local depth=(i*.7161)%1
        local px=((i*.61803+t*.006*depth)%1)*w
        local py=((i*.3824+math.cos(i*31)-t*(.009+.029*depth))%1)*h
        local radius=.48+depth^4*1.62
        local a=(90+81*math.sin(i*2.9+2*t))*min(1,py/100,(h-py)/100)
        P.dot(v,px,py,radius,P.amber,a)
        if depth>.8 then P.dot(v,px,py,radius*2.1,P.amber,a*.18) end
    end
end
function P.posy(v,i,x,y,d,a)
    nvgSave(v)
    nvgIntersectScissor(v,x-d*.5,y-d*.5,d,d)
    P.print(v,"Specimens.png",x-(i-.5)*d,y-d*.5,d*5,d,a)
    nvgRestore(v)
end

-- One tapered seed for each species. The same five-petal seal marks a find in the field.
function P.floret(v,x,y,r,c,saved)
    nvgSave(v)
    nvgTranslate(v,x,y)
    for i=1,5 do
        nvgBeginPath(v)
        nvgMoveTo(v,0,-r*.19)
        nvgBezierTo(v,-r*.31,-r*.42,-r*.31,-r*.74,0,-r)
        nvgBezierTo(v,r*.31,-r*.74,r*.31,-r*.42,0,-r*.19)
        if not saved or saved[i] then fill(v,c,255) else stroke(v,c,177,1.2) end
        nvgRotate(v,math.pi*.4)
    end
    P.dot(v,0,0,r*.11,c)
    nvgRestore(v)
end
function P.close()
    for _,id in pairs(plates) do nvgDeleteImage(context,id) end
    plates,context,painting={},nil,nil
end

-- A rising seed between two unfurling fronds, borrowed from the travel cloak.
function P.crest(v,x,y,size,c,unfold)
    nvgSave(v)
    nvgTranslate(v,x,y)
    nvgScale(v,size/48,size/48)
    P.arc(v,0,-6,13,-2.96,-.18,c,205,1.3)
    P.kite(v,0,-21,2.3,4,c)
    P.dot(v,0,-7,4,c)
    for i=-1,1,2 do
        nvgSave(v)
        nvgScale(v,i,1)
        nvgRotate(v,-.45*(1-(unfold or 1)))
        for j=0,2 do
            local b=6*j
            nvgBeginPath(v)
            nvgMoveTo(v,0,6+b)
            nvgBezierTo(v,6,1+b,15-3*j,1+b,23-4*j,-11+b*1.52)
            nvgBezierTo(v,18-4*j,3+b,8,2+b,0,11+b)
            fill(v,c,251-j*25)
        end
        nvgRestore(v)
    end
    P.kite(v,0,12,1.65,13,c)
    nvgRestore(v)
end

function P.rose(v,x,y,d)
    P.print(v,"Windrose.png",x-d*.5,y-d*.5,d,d)
    P.gleam(v,x,y-d*.102,d*.029,P.amber,1.86)
end

function P.envelope(v,x,y,w,c,full)
    local left,right,top=x-w*.5,x+w*.5,y-w*.34
    if full then P.band(v,left,top,w,w*.68,c,255,1) end
    P.box(v,left,top,w,w*.68,c,249,1.3,1)
    local fold=full and P.oil or c
    P.line(v,left+1,top+1,x,y+w*.05,fold,240,1.65)
    P.line(v,right-1,top+1,x,y+w*.05,fold,240,1.65)
end

function P.key(v,x,y,key,c)
    local w=max(31,P.width(v,key,16,.7,true)+18)
    P.band(v,x-1,y-15,w+2,31,P.oil,215,3)
    P.box(v,x,y-14,w,28,c,225,1.3,2.5)
    P.line(v,x+3,y+11,x+w-3,y+11,c,104,1)
    P.text(v,x+w*.5,y-1,key,16,c,P.mid,255,.7,true)
    return w
end
return P
