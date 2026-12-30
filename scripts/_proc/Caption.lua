-- Only the final title is typeset over the picture, at master resolution.
local UI=require "urhox-libs/UI"
local P=require "Game.Interface.Pen"
local Book=require "Game.Journal"
local W=UI.Widget:Extend("FilmLettering")
local function ease(t)
    local u=math.min(1.,math.max(0.,t))
    return u*u*(3.-2.*u)
end

function W:Render(v)
    local d=self.props.d --[[@as PVDirector]]
    if d.frame<0 then
        -- Visible only to the queue check, outside all delivery ranges.
        local i=d.counter
        P.band(v,0,0,142,142,{i%240,(3*i)%240,(7*i)%240},255)
        return
    end
    if d.shot~=14 then return end
    local left,top,w,h=self:GetAbsoluteRect()
    local t=d.frame/60.
    nvgSave(v)
    nvgTranslate(v,left,top)
    nvgScale(v,w/1920,h/1080)
    nvgGlobalAlpha(v,ease(t/.81))
    P.fade(v,0,0,925,1080,P.ocean,139,0)
    local x,y=391.,591.-24.*ease(t/3.1)
    local cream={255,251,232}
    local ochre={255,211,136}
    P.capsule(v,x,y-142,64,ochre)
    P.line(v,x-60,y-142,x-193,y-142,ochre,183,1.53)
    P.line(v,x+60,y-142,x+193,y-142,ochre,183,1.53)
    P.kite(v,x-194,y-142,5.,3.,ochre)
    P.kite(v,x+194,y-142,5.,3.,ochre)
    P.label(v,x+9,y-39,"守灯",104,cream,P.mid,255,18,true)
    P.label(v,x+8,y+54,"红帆归港",39,ochre,P.mid,255,16,true)
    nvgRestore(v)
end

return function(d)
    UI.Init({theme="game-dark",fonts={{family="sans",weights={normal="Fonts/MiSans-Regular.ttf",bold="Fonts/MiSans-Bold.ttf"}}},scale=UI.Scale.DEFAULT})
    UI.SetRoot(UI.Panel{width="100%",height="100%",children={W{width="100%",height="100%",d=d}}})
end
