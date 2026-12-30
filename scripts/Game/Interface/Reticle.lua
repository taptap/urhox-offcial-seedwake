-- Field notes and bearings, projected from the current camera.
local P=require "Game.Interface.Pen"
local T=require "Game.Text"
local Keys=require "Game.Keys"
local pi=math.pi
local floor,min,max,abs=math.floor,math.min,math.max,math.abs
local V=Vector3
local R={}
local function clamp(x,a,b) return min(b,max(a,x)) end

-- Reserve the compass, mission and notebook rows. Blend out the margin
-- horizontally so a moving beast doesn't jump at the edge of the title.
local function cleared(x,y,w,pad)
    local left=clamp((471-x)/80.,0.,1.)
    local center=clamp((247-abs(x-w*.5))/56.,0.,1.)
    return max(y,pad+max(185*left,157*center))
end

---@param camera Camera
---@param point Vector3
local function project(camera,point,w,h,turnRight)
    local d=point-camera.node.worldPosition
    local depth=d:DotProduct(camera.node.worldDirection)
    if depth<.05 then
        return turnRight and w+500 or -500,h*.5,false
    end
    local p=camera:WorldToScreenPoint(point)
    local x,y=p.x*w,p.y*h
    -- Near the camera plane, vertical perspective goes to infinity. Ease
    -- toward the same side bearing that continues behind the camera.
    if turnRight~=nil and (x<0 or x>w) then
        y=h*.5+(y-h*.5)*min(1.,w*.5/abs(x-w*.5))*P.ease(depth/max(.05,d.length*.38))
    end
    return x,y,x>45 and x<w-45 and y>94 and y<h-129
end

---@param g ArkSession
local function herb(v,g,w,h)
    local f=g.flowers
    if f.index==0 or g.journey.detour or g.player.aiming or g.journey.edge then return end
    local i=f.index
    local ink=P.aqua
    if f.close or g.focus.pulse>0 and f.dist<39. then
        local p=f.flower[i].worldPosition
        local x,y,inView=project(g.orbit.camera,p+V.UP*(f.close and 1.026 or .634),w,h)
        local label=T(f.name).."   "..T("unit.metres",max(1,floor(f.dist+.5)))
        if f.close then label=T(f.aquatic and "hud.flower_auto" or f.ready and "hud.flower_take" or "hud.flower_call") end
        if not inView then return end
        x=clamp(x,78,w-78)
        y=cleared(x,y-22,w,49)
        P.dot(v,x,y,13,P.ocean,185)
        P.floret(v,x,y,11,ink)
        P.gleam(v,x,y,1.78,ink,1.3)
        local width=P.width(v,label,14,.35,true)+20
        P.band(v,x-width*.5,y-45,width,24,P.cove,171,5.)
        P.label(v,x,y-33,label,14,P.ice,P.mid,251,.35,true)
    end
end

-- Text id, or {id,...}, for the marker's name.
---@param g ArkSession
local function destination(g)
    local j,p=g.journey,g.pressure
    if j.edge then return "place.checkpoint" end
    if j.detour then return g.flowers.name end
    if j.step==2 and not g.signals.armed then return "place.rack" end
    if g.signals.next and (j.point-g.signals.next.at).length<.2 then return g.signals.next.title end
    if j.step==4 or j.step==5 then
        if not g.player.riding then return "place.mount" end
        if j.gust>0 then return "place.gate_opening" end
    elseif j.step==7 then
        if j.progress then return g.dial.lift>0 and "place.letter_lift" or "place.bubble" end
        return "channel."..g.dial.selected
    elseif j.step==10 and g.duel.melee and not g.duel.stem then return "place.river"
    elseif j.step==10 and j.progress then return j.progress==1 and "place.relay_go" or "place.relay_wait"
    elseif j.step==10 and j.point.z>80 then return "place.cave"
    elseif j.step==11 and j.point.y>0 then return j.progress and "place.updraft" or "place.ashore"
    elseif j.step==12 then
        if p.count==3 then return "place.court" end
        if p.pending~=0 then return p:outside(g.player:point()) and "place.safe" or "place.leave" end
        if p:nextValve()==2 then return j.progress and "place.plate_hold" or "place.plate" end
        if p:nextValve()==3 then return {"place.tread",p.steps} end
        return "valve.1"
    end
    return "place."..j.step
end

---@param g ArkSession
local function beacon(v,g,w,h)
    local j=g.journey
    if g.player.aiming and not g.duel.melee and not j.edge then return end
    local f=g.flowers
    local q=j.detour and f.flower[f.index].worldPosition+V.UP*.75 or j.point
    local touch=j.button=="use" or j.button=="scan"
    local station=j.step==7 and not (j.detour or j.edge)
    local camera=g.orbit.camera
    local px,py=project(camera,q,w,h,j.turnRight)
    -- Always project onto the same inset. Only the arrow fades in as the
    -- point crosses the boundary; the label never swaps coordinate systems.
    local x=clamp(px,105,w-105)
    local y=cleared(x,clamp(py-46,98,h-148),w,76)
    local dx,dy=px-x,py-46-y
    local outside=P.ease((max(abs(dx),abs(dy))-8)/41.)
    local warning=j.edge or g.pressure.pending~=0 and not g.pressure:outside(g.player:point())
    local c=warning and P.coral or (j.near or j.detour) and P.mint or P.sun
    if station and g.dial.first==0 then
        local other=3-g.dial.selected
        local bx,by,seen=project(camera,g.dial:target(other,g.player.root.position),w,h)
        if seen and (abs(bx-x)>165 or abs(by-46-y)>106) then
            bx,by=clamp(bx,65,w-65),cleared(bx,by-46,w,65)
            P.kite(v,bx,by,15,20,P.oil,177)
            P.kite(v,bx,by,14,19,P.ice,185,1.1)
            P.envelope(v,bx,by,14,P.ice,false)
            P.label(v,bx,by-34,T("channel."..other),16,P.foam,P.mid,249,.6,true)
        end
    end
    if outside>0 then
        nvgSave(v)
        nvgTranslate(v,x,y)
        nvgRotate(v,math.atan(dy,dx))
        local r=34+38*P.ease(-dy/max(1,abs(dx)))
        for i=-1,1,2 do
            P.line(v,r,9*i,r+9,0,P.ink,202*outside,5)
            P.line(v,r,9*i,r+9,0,c,255*outside,2.7)
        end
        nvgRestore(v)
    end
    if outside<1 then
        P.line(v,x,y+20,x,y+40,P.ink,175*(1-outside),3)
        P.line(v,x,y+20,x,y+40,c,242*(1-outside),1.1)
        P.kite(v,x,y+40,2.5,5,c,255*(1-outside))
    end
    local age=j.elapsed-j.arrived
    if j.near and age<.56 then
        local u=P.ease(age/.56)
        P.kite(v,x,y,21+19*u,26+19*u,c,211*(1-u),2)
    end
    local label=T.say(destination(g))
    if touch then label=T(j.button=="use" and "place.reached" or "place.scan",label)
    elseif not j.progress then label=label.."   "..T("unit.metres",j.metres) end
    local a=P.width(v,label,17,.4,true)*.5+10
    P.band(v,x-a,y-61,a*2,28,P.oil,197,3)
    P.fade(v,x-a-19,y-61,19,28,P.oil,0,197)
    P.fade(v,x+a,y-61,19,28,P.oil,197,0)
    P.label(v,x,y-47,label,17,j.near and c or P.foam,P.mid,255,.4,true)
    if j.progress then
        P.dot(v,x,y,24,P.oil,220)
        P.arc(v,x,y,22,0,2*pi,c,92,2)
        P.arc(v,x,y,22,-pi*.5,2*pi*clamp(j.progress,0,1)-pi*.5,c,255,3.4)
        P.capsule(v,x,y,23,c)
    else
        P.kite(v,x,y,20,25,P.oil,228)
        P.kite(v,x,y,19,24,c,255,1.8)
        if touch then P.label(v,x,y,Keys.label(j.button),20,c,P.mid,255,0,true,34)
        elseif station then P.envelope(v,x,y,18,c,true)
        elseif j.detour then P.floret(v,x,y,12,c)
        else
            P.kite(v,x,y,4,12,c)
            P.kite(v,x,y,10,3,c)
            P.gleam(v,x,y,2.6,c,1.82)
        end
    end
end

---@param g ArkSession
local function sketch(v,g,w,h)
    local x,y=w*.5,h*.72
    local i=g.focus.framed
    local text,progress=T"hud.sketch_none",0.
    if i then text,progress=T("hud.sketch",T("beast."..g.herd[i].kind)),g.focus.study[i] end
    P.fade(v,x-165,y-21,165,42,P.oil,0,196)
    P.fade(v,x,y-21,165,42,P.oil,196,0)
    if i and g.focus.studied[i] then
        local title=T("hud.sketch_done",T("beast."..g.herd[i].kind))
        P.checked(v,x-P.width(v,title,16,.71,true)*.5-14,y,10,P.mint)
        P.label(v,x+9,y,title,16,P.mint,P.mid,255,.71,true)
        return
    end
    P.bearing(v,x-100,y,13,P.amber,progress*2*pi)
    P.label(v,x+9,y,text,16,P.foam,P.mid,255,.71,true)
    P.line(v,x-105,y+20,x-105+210*progress,y+20,P.amber,255,2)
end

---@param g ArkSession
function R.draw(v,g,w,h)
    if not g.player.active or g.journey.up or g.hp<=0 then return end
    if g.arrival then
        nvgSave(v)
        nvgGlobalAlpha(v,P.ease((g.arrival.reveal-.51)/.2))
    end
    if g.song.current or g.song.pin then
        if g.arrival then nvgRestore(v) end
        return
    end
    herb(v,g,w,h)
    if not g.duel.active and not g.signals.drawing and not g.signals.focus and g.signals.hitTime<=.035 and
        (not g.signals.next or (g.journey.point-g.signals.next.at).length>.2) then beacon(v,g,w,h) end
    -- Free aim shows a clean sight until a creature is actually framed.
    if g.player.aiming and not g.duel.melee and not g.signals.focus and not g.signals.down
        and not g.duel.active then
        if not g.signals.armed or g.focus.framed then
            sketch(v,g,w,h)
        end
    end
    if g.arrival then nvgRestore(v) end
end
return R
