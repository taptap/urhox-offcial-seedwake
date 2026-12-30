-- The second letter and the final watch carry the same watermark.
local P=require "Game.Interface.Pen"
local tau=2*math.pi
return function(v,passage,x,y,size,ink)
    if passage=="" then return end
    nvgSave(v)
    nvgTranslate(v,x,y)
    nvgScale(v,size/80,size/80)
    if passage=="bubble" then
        for i=1,3 do
            local dx=(i-2)*21
            local dy=i==2 and -9 or 8
            P.arc(v,dx,dy,i==2 and 15 or 10,0,tau,ink,220,2)
            P.arc(v,dx,dy,i==2 and 10 or 6,3.55,4.72,ink,215,2)
        end
    else
        for side=-1,1,2 do
            nvgBeginPath(v)
            nvgMoveTo(v,0,12)
            nvgBezierTo(v,side*6,-6,side*15,-10,side*38,-16)
            nvgBezierTo(v,side*23,-5,side*28,6,0,12)
            nvgStrokeColorRGBA(v,ink[1],ink[2],ink[3],225)
            nvgStrokeWidth(v,2.2)
            nvgStroke(v)
        end
    end
    nvgRestore(v)
end
