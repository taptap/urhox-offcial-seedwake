-- Keeper combat hit effects. Only KeeperBody.react calls burst(), and Interlock calls
-- react only on accepted hits. Everything is pooled and per-instance shaded so
-- rapid combat never piles up nodes, bleaches the screen or tints shared assets.
local V,Q,C=Vector3,Quaternion,Color
local Ink=require "Game.InkStroke"
local min,max=math.min,math.max

local M={}
---@type table<any,table>
local states=setmetatable({},{__mode="k"})

local function hideSlot(s)
    s.active=false
    if not s.node then return end
    if s.poolKind=="core" then s.node:SetDeepEnabled(false)
    else s.node.enabled=false end
end

local function ensurePools(g,st)
    st=st or states[g]
    if st and st.ready then return st end
    if not st then st={} states[g]=st end
    st.ready=true
    st.cores,st.strokes,st.rings={},{},{}
    local scene=g.scene
    local prefab=cache:GetResource("XMLFile","Prefabs/Songlight.prefab")
    for i=1,4 do
        local n=prefab and scene:InstantiateXML(prefab:GetRoot(),V.ZERO,Q.IDENTITY,LOCAL) or nil
        if n then
            n.name="KeeperHitCore"
            n:SetDeepEnabled(false)
        end
        st.cores[i]={poolKind="core",node=n,active=false,age=0.,life=.15}
    end
    local plane=g.fx and g.fx.plane
    for i=1,8 do
        local n=plane and Ink.new(scene,plane,"KeeperHitStroke") or nil
        st.strokes[i]={poolKind="stroke",node=n,active=false,age=0.,life=.4}
    end
    for i=1,3 do
        local n=plane and Ink.new(scene,plane,"KeeperBreakRing") or nil
        st.rings[i]={poolKind="ring",node=n,active=false,age=0.,life=.46}
    end
    return st
end

local function claim(list)
    local oldest,bestAge=nil,-1.
    for i=1,#list do
        local s=list[i]
        if not s.active and s.node then return s end
        if s.age>bestAge then bestAge,oldest=s.age,s end
    end
    return oldest
end

local function clearActive(st)
    for _,list in ipairs({st.cores,st.strokes,st.rings}) do
        for _,s in ipairs(list) do if s.active then hideSlot(s) end end
    end
end

-- Advance pools once per frame (called from KeeperBody.present). Pauses on
-- suspend because present() returns early while suspended.
function M.update(g,dt)
    local st=states[g]
    if not st or not st.ready then return end
    local p=g.player
    local pPos=p and p:point()
    if st.lastPPos and pPos and (pPos-st.lastPPos).length>5.5 then
        clearActive(st)
        local herd=g.herd
        local a=herd and herd[3]
        if a then a.bash=nil end
    end
    st.lastPPos=pPos and V(pPos.x,pPos.y,pPos.z) or nil
    if dt<=0 then return end

    local cam=g.orbit and g.orbit.camera and g.orbit.camera.node
    local eye=cam and cam.worldPosition or nil
    for i=1,#st.cores do
        local s=st.cores[i]
        if s.active then
            s.age=s.age+dt
            local u=s.age/s.life
            if u>=1. or not s.node then hideSlot(s)
            else
                local env=min(1.,u*6.)*(1.-u)^1.6
                local sz=s.size*(.78+.36*min(1.,u*4.))
                local toCam=eye and (eye-s.pos):Normalized() or V.UP
                s.node:SetWorldTransform(s.pos,Q(V.UP,toCam),sz)
                local sm=s.node:GetComponent("StaticModel")
                if sm then
                    sm:SetInstanceShaderParameter("signal_tone",Vector4(s.tone.x,s.tone.y,s.tone.z,env*s.gain))
                end
            end
        end
    end
    for i=1,#st.strokes do
        local s=st.strokes[i]
        if s.active then
            s.age=s.age+dt
            local u=s.age/s.life
            if u>=1. or not s.node then hideSlot(s)
            else
                local tUnf=min(1.,u/.26)
                local unf=1.-(1.-tUnf)^3
                local cur=s.len*(.30+.70*unf)
                local a=s.origin-s.dir*(cur*.38)
                local b=s.origin+s.dir*(cur*.62)
                local op=min(1.,u*14.)*(1.-u)^1.3*.98
                local toEye=eye and eye or (s.origin+V(0,0,5))
                Ink.line(s.node,a,b,toEye,s.width,s.inkKind,u*.85,op,s.load)
            end
        end
    end
    for i=1,#st.rings do
        local s=st.rings[i]
        if s.active then
            s.age=s.age+dt
            local u=s.age/s.life
            if u>=1. or not s.node then hideSlot(s)
            else
                local rad=s.r0+(s.r1-s.r0)*(1.-(1.-u)^2.5)
                local op=min(1.,u*9.)*(1.-u)^1.85*.86
                local fd=eye and (eye-s.pos):Normalized() or s.faceDir
                Ink.circle(s.node,s.pos,fd,rad,Ink.echo,u*.35,op,s.load)
            end
        end
    end
end

-- One accepted hit -> one crisp layered beat: lifted warm-white core, warm
-- metal sparks + ink droplets, directional black/ivory brush stroke unfolding
-- off the surface, and one expanding outer ring on armour break.
function M.burst(g,kind,point,normal,power,broken,final)
    if not g or not point or not g.fx then return end
    local st=ensurePools(g)
    kind=kind=="bow" and "bow" or "sword"
    power=min(1.,max(0.,power or .5))
    broken,final=broken==true,final==true

    local cam=g.orbit and g.orbit.camera and g.orbit.camera.node
    local camPos=cam and cam.worldPosition or (point+V(0,1.5,5))
    local toCamV=camPos-point
    local toCam=toCamV.lengthSquared>1e-6 and toCamV:Normalized() or V.FORWARD

    -- Keep the normal in the camera hemisphere so a downward or grazing shell
    -- normal can never push the effect below or inside the carapace.
    local nV=normal and normal.lengthSquared and normal.lengthSquared>1e-6 and normal:Normalized() or toCam
    local nOut=nV:DotProduct(toCam)<0 and -nV or nV
    local liftDir=(toCam*.76+nOut*.24):Normalized()
    local lift=(kind=="bow" and .30 or .40)+(broken and .10 or 0.)+(final and .06 or 0.)
    local fxPos=point+liftDir*lift
    local burstPos=fxPos-liftDir*.08

    -- Hard cap on active slots prevents repeated-strike stacking.
    local cs=claim(st.cores)
    if cs and cs.node then
        cs.active=true
        cs.age=0.
        cs.life=broken and .20 or (kind=="bow" and .13 or .16)
        cs.size=(kind=="bow" and (.42+.16*power) or (.60+.20*power))*(broken and 1.2 or 1.)
        cs.pos=fxPos
        cs.tone=kind=="bow" and V(2.4,2.28,2.1) or V(2.95,2.75,2.45)
        cs.gain=1.
        cs.node:SetDeepEnabled(true)
        cs.node:SetWorldTransform(fxPos,Q(V.UP,toCam),cs.size)
        local sm=cs.node:GetComponent("StaticModel")
        if sm then sm:SetInstanceShaderParameter("signal_tone",Vector4(cs.tone.x,cs.tone.y,cs.tone.z,cs.gain)) end
    end

    -- Sparks: Hiss is pure warm-orange Slipstream streaks + Lamella metal
    -- flakes (no blue Discharge sheet like Crack). InkSpatter adds black ink
    -- droplets with pearl rim and gold leaf.
    local hissScale=(kind=="bow" and (.42+.26*power) or (.46+.41*power))*(broken and 1.18 or 1.)
    g.fx:burst("Hiss",burstPos,hissScale)
    local inkScale=kind=="bow" and (.38+.22*power) or (.71+.48*power)
    g.fx:burst("InkSpatter",burstPos,inkScale*(broken and 1.1 or 1.))

    -- Brief warm-white point light on the armour around the real contact.
    local lightAt=point+liftDir*.18
    local range=broken and 5.2 or (kind=="sword" and 3.8+1.2*power or 2.6+1.0*power)
    local bright=broken and (8.+3.*power) or (kind=="sword" and (4.+4.*power) or (3.+2.5*power))
    local l=g.fx:flash(lightAt,true,range,bright,broken and .22 or (kind=="sword" and .17 or .13))
    if l then l.color=C(1.,.93,.80) end

    -- Directional ink stroke in the camera-facing plane at fxPos: the whole
    -- chord stays parallel to the view plane and off the shell curvature.
    local right=toCam:CrossProduct(V.UP)
    right=right.lengthSquared>1e-4 and right:Normalized() or V.RIGHT
    local upScreen=right:CrossProduct(toCam):Normalized()
    st.hitIndex=(st.hitIndex or 0)+1
    -- The brush runs along the blade: low cut, rising cut, descending cleave.
    local strike=kind=="sword" and g.hero.carry.motion.lastStrike
    local angle=strike=="Plunge" and -1.42 or strike=="Lift" and .91
        or strike=="Sweep" and -.28 or strike=="Rush" and .11
        or (st.hitIndex%2==1 and 1 or -1)*.38
    local dirStroke=(right*math.cos(angle)+upScreen*math.sin(angle)):Normalized()
    local ss=claim(st.strokes)
    if ss and ss.node then
        ss.active=true
        ss.age=0.
        ss.life=broken and .45 or (kind=="bow" and .26 or .23+.13*power)
        ss.origin=fxPos
        ss.dir=dirStroke
        ss.len=(kind=="bow" and (1.0+.42*power) or (1.6+.62*power))*(broken and 1.08 or 1.)
        ss.width=kind=="bow" and (.12+.04*power) or (.20+.07*power)
        ss.inkKind=Ink.string
        ss.load=.16+.18*power
        local initLen=ss.len*.30
        Ink.line(ss.node,ss.origin-dirStroke*(initLen*.38),ss.origin+dirStroke*(initLen*.62),
            camPos,ss.width,ss.inkKind,0.,1.,ss.load)
    end

    local p=g.player
    if p and p.point then st.lastPPos=V(p:point().x,p:point().y,p:point().z) end

    if broken then
        local rs=claim(st.rings)
        if rs and rs.node then
            rs.active=true
            rs.age=0.
            rs.life=final and .38 or .41
            rs.pos=fxPos-liftDir*.06
            rs.faceDir=toCam
            rs.r0=.86
            rs.r1=final and 2.85 or 2.56
            rs.load=.72
            Ink.circle(rs.node,rs.pos,toCam,rs.r0,Ink.echo,0.,1.,rs.load)
        end
    end
end

return M
