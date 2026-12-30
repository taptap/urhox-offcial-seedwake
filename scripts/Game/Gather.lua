-- A collection travels through the world, from its actual source to the
-- current pose. No screen-space tween, target teleport or inventory delay.
local V,Q=Vector3,Quaternion
local min,max,sin,cos,pi=math.min,math.max,math.sin,math.cos,math.pi
local G={}
G.__index=G

-- Distinct closing notes, in the same key as the music of the strait.
local motifs={
    flower={note="petals",tone=Vector4(3.5,.86,.16,1.),gain=.46},
    light={note="wick",tone=Vector4(4.1,2.31,.22,1.),gain=.42},
    memory={note="locket",tone=Vector4(4.1,1.45,.18,1.),gain=.51},
    sea={note="pearl",tone=Vector4(.12,3.18,3.48,1.),gain=.48},
    letter={note="locket",tone=Vector4(.47,2.87,3.52,1.),gain=.40},
    gear={note="wick",tone=Vector4(3.83,2.26,.36,1.),gain=.36}
}
local bloom={
    Vector4(4.,.61,1.55,1.),Vector4(4.41,1.71,.09,1.),Vector4(.26,3.44,2.94,1.),
    Vector4(2.28,.66,4.54,1.),Vector4(4.68,.46,.076,1.)
}
local pitches={1.,1.12246,1.25992,1.33484,1.49831}
local function sat(x) return max(0.,min(1.,x)) end
local function smooth(x)
    x=sat(x)
    return x*x*(3.-2.*x)
end
local function pack(v) return Vector4(v.x,v.y,v.z,0.) end
local function arc(a,b,c,d,u)
    local v=1.-u
    return a*(v*v*v)+b*(3.*u*v*v)+c*(3.*u*u*v)+d*(u*u*u)
end
local function sparkle(n,at,eye,size)
    local view=eye-at
    size=size*sat((view.length-.6)/1.42)
    n.enabled=size>.004
    if n.enabled then n:SetWorldTransform(at,Q(V.UP,view:Normalized()),size) end
end

local function batch(self)
    local strip=self.works.scene:InstantiateXML(self.prefab:GetRoot(),V.ZERO,Q.IDENTITY,LOCAL)
    local beads={}
    for k=1,12 do beads[k]=self.works:flare("GatherSpark",1) end
    return {strip=strip,mesh=strip:GetComponent("StaticModel"),beads=beads,heart=self.works:flare("GatherHeart",1)}
end
function G.new(works)
    local self=setmetatable({works=works,live={},pool={}},G)
    self.prefab=assert(cache:GetResource("XMLFile","Prefabs/RecallThread.prefab"))
    -- Two simultaneous catches are common in the lower passage.
    for i=1,2 do self.pool[i]=batch(self) end
    return self
end

local function finishToken(f)
    if f.item then f.item.node.enabled=false f.item.flight=nil end
    if f.notice then f.notice.waiting=false end
    f.item,f.notice=nil,nil
end
local function recycle(self,i)
    local f=table.remove(self.live,i)
    finishToken(f)
    f.strip.enabled,f.heart.enabled=false,false
    for _,n in ipairs(f.beads) do n.enabled=false end
    self.pool[#self.pool+1]=f
end
function G:clear()
    for i=#self.live,1,-1 do recycle(self,i) end
end

function G:incoming(kind,index)
    for _,f in ipairs(self.live) do
        if not f.landed and f.kind==kind and f.index==index then return true end
    end
    return false
end

local function play(g,f,land,point)
    local cue=land and f.motif.note or "drawn"
    local pitch=land and f.pitch or .68/f.duration
    local gain=land and f.motif.gain or .32
    local accepted=g.sound and g.sound:emit(cue,point,gain,pitch)
    if g.driver then
        g.report(("VH/CATCH %s%d %s t=%.4f cue=%s gain=%.2f pitch=%.5f accepted=%s"):format(
            f.kind,f.index,land and "land" or "lift",g.age,cue,gain,pitch,tostring(accepted)))
    end
end

function G:take(g,kind,index,source,item,notice)
    local f=table.remove(self.pool) or batch(self)
    local motif=assert(motifs[kind])
    local tone=kind=="flower" and bloom[index] or motif.tone
    local cam=g.orbit.camera.node
    local delta=source-g.hero.bones.Chest.worldPosition
    local side=delta:DotProduct(cam.worldRight)
    if math.abs(side)<.2 then side=index%2==0 and -1. or 1. end
    f.side=side>0 and 1. or -1.
    f.kind,f.index,f.motif=kind,index,motif
    f.time,f.duration,f.landed=0.,min(.94,.642+.028*delta.length),false
    f.start,f.item,f.notice=source,item,notice
    f.pitch=pitches[(index-1)%#pitches+1]
    if notice then notice.waiting=true end
    if item then
        f.startRot=item.node.worldRotation
        item.flight=0.
    end
    f.lift=V.UP*(.87+min(.94,delta.length*.11))+cam.worldRight*(f.side*.39)
    f.tone=tone
    f.mesh:SetInstanceShaderParameter("thread_colour",tone)
    f.heart:GetComponent("StaticModel"):SetInstanceShaderParameter("signal_tone",tone)
    for _,n in ipairs(f.beads) do n:GetComponent("StaticModel"):SetInstanceShaderParameter("signal_tone",tone) end
    self.live[#self.live+1]=f
    play(g,f,false,source)
end

-- Run after character pose and camera updates, including mounted and swimming poses.
function G:update(g,dt)
    if #self.live==0 then return end
    local camera=g.orbit.camera.node
    local eye,right,up=camera.worldPosition,camera.worldRight,camera.worldRotation*V.UP
    local chest=g.hero.bones.Chest
    for i=#self.live,1,-1 do
        local f=self.live[i]
        f.time=f.time+dt
        local age=f.time-f.duration
        local reach=sat(f.time/f.duration)
        local u=smooth(reach)
        local strap=chest:LocalToWorld(V(.114*f.side,.056,-.204))
        local aim=strap+(eye-strap):Normalized()*.106
        local origin=f.start
        local a=origin+f.lift
        local b=aim+right*(1.14*f.side)+up*.92-camera.worldDirection*.45
        local here=arc(origin,a,b,aim,u)
        local after=sat(age/.49)
        local tail=smooth((f.time-.275)/f.duration)
        f.strip.enabled=(u-tail)>.001
        if f.strip.enabled then
            f.strip.position=aim
            f.mesh:SetInstanceShaderParameter("source_pos",pack(origin-aim))
            f.mesh:SetInstanceShaderParameter("control_a",pack(a-aim))
            f.mesh:SetInstanceShaderParameter("control_b",pack(b-aim))
            f.mesh:SetInstanceShaderParameter("stroke",Vector4(tail,u,1.-smooth(age/.275),f.time))
        end
        if age<0 then
            -- The actual charm or heirloom leaves its socket and folds into light.
            if f.item then
                local model=f.item.node
                f.item.flight=u
                local size=f.item.scale*(1.-.981*smooth((reach-.12)/.86))
                local tilt=Q(34.*u*f.side,V.UP)*Q(24.*sin(u*pi),V.FORWARD)
                model:SetWorldTransform(here,tilt*f.startRot,size*max(.03,sat((eye-here).length/2.1)))
            end
            sparkle(f.heart,here,eye,.29+.39*sin(reach*pi))
        else
            if not f.landed then
                f.landed=true
                finishToken(f)
                local light=g.fx:flash(aim,true,1.88,3.64,.31)
                light.color=Color(f.tone.x*.31,f.tone.y*.31,f.tone.z*.31)
                play(g,f,true,aim)
                if g.driver then
                    g.report(("VH/SOCKET %s%d distance=%.4f"):format(f.kind,f.index,(chest.worldPosition-here).length))
                end
            end
            sparkle(f.heart,aim,eye,1.29*(1.-smooth(after*1.44)))
        end
        for k,n in ipairs(f.beads) do
            local r=k/#f.beads
            local phi=k*2.4+f.time*5.3
            local path=smooth((f.time-.028*k)/f.duration)
            local point=arc(origin,a,b,aim,path)
            local spiral=right*cos(phi)+up*sin(phi)
            local spread=(.029+.19*r)*sin(pi*path)
            local size=(.082+.103*(1.-r))*(.78+.22*cos(13.*f.time+k))
            local burst=age>0. and k%2==0
            if burst then
                local radius=(.12+.54*(1.-(1.-after)^3))*(.78+.27*r)
                point=aim+spiral*radius+up*(.26*after)
                size=(.175+.113*r)*(1.-smooth(after))
            else
                point=point+spiral*spread
                size=size*smooth(path*8.)*(1.-smooth((path-.9)*10.))
            end
            sparkle(n,point,eye,size)
        end
        if after>=1. then recycle(self,i) end
    end
end
return G
