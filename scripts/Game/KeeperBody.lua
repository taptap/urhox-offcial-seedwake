-- Iron crab body collision, contact geometry and impact feedback.
-- Four bone-anchored convex volumes (hull, nose, left/right shoulders) are the
-- single source of truth for kinematic colliders, melee reach/surface and bow
-- landing checks. C2 owns armor progress, player stagger, HUD and victory.
local V,Q,C=Vector3,Quaternion,Color
local Machine=require "Game.Machine"
local Ink=require "Game.InkStroke"
local Rig=require "Game.ParasolRig"
local min,max,abs,sin=math.min,math.max,math.abs,math.sin
local pi=math.pi
local STATIC_MASK=CollisionLayerStatic|CollisionLayerPlatform
local KIN_LAYER=CollisionLayerKinematic
local KIN_MASK=CollisionMaskKinematic
local NAV_RANGE=V(3,6,3)
local CAP_R=.31
local SKIN=.016

-- Local centres and half extents in the parent bone frame. Skull spins its
-- flywheel, so the nose volume stays on Hull at the skull's fixed rest offset.
local VOLUMES={
    {name="hull",bone="Hull",center=V(0,-.08,-.35),half=V(1.46,1.12,1.85)},
    {name="nose",bone="Hull",center=V(0,-.367,1.678),half=V(.88,1.06,.94)},
    {name="shoulderL",bone="Hull",center=V(-2.38,-.24,-.10),half=V(1.08,1.14,1.52)},
    {name="shoulderR",bone="Hull",center=V(2.38,-.24,-.10),half=V(1.08,1.14,1.52)},
}

local B={}
---@type table<any,table>
local states=setmetatable({},{__mode="k"})

local function clamp(x,a,b) return min(b,max(a,x)) end
local function flat(v) return V(v.x,0,v.z) end
local function normXZ(x,z)
    local l=math.sqrt(x*x+z*z)
    return l>.0001 and V(x/l,0,z/l) or V.FORWARD
end

local function crab(g)
    local herd=g and g.herd
    local a=herd and herd[3]
    if not a or a.kind~="Keeper" or not a.node or not a.bone or not a.bone.Hull then return nil end
    return a
end

local function stateOf(g)
    local s=states[g]
    if not s then
        s={nodes={},bodies={},colCount=0,blockedDist=0.,lastColLog=-10.,inContact=false,lastPlayerPos=nil}
        states[g]=s
    end
    return s
end

---@param a WildMachine
local function shapesOf(a)
    local out={}
    for i,spec in ipairs(VOLUMES) do
        local bone=a.bone[spec.bone] or a.bone.Hull
        local q=bone.worldRotation
        local h=spec.half
        out[i]={name=spec.name,spec=spec,c=bone.worldPosition+q*spec.center,q=q,inv=q:Inverse(),hx=h.x,hy=h.y,hz=h.z}
    end
    return out
end

-- Signed gap between a capsule (segment A-B, radius r) and an oriented box.
-- Negative gap means overlap; dir is the direction that moves the capsule out.
local function obbCapsule(sh,segA,segB,r)
    local la=sh.inv*(segA-sh.c)
    local lb=sh.inv*(segB-sh.c)
    local ab=lb-la
    local ab2=max(ab.lengthSquared,1e-8)
    local t=.5
    local s,b
    for _=1,4 do
        s=la+ab*t
        b=V(clamp(s.x,-sh.hx,sh.hx),clamp(s.y,-sh.hy,sh.hy),clamp(s.z,-sh.hz,sh.hz))
        t=clamp((b-la):DotProduct(ab)/ab2,0,1)
    end
    s=la+ab*t
    b=V(clamp(s.x,-sh.hx,sh.hx),clamp(s.y,-sh.hy,sh.hy),clamp(s.z,-sh.hz,sh.hz))
    local d=s-b
    local dist=d.length
    if dist>1e-5 then
        local nl=d*(1/dist)
        return dist-r,(sh.q*nl):Normalized(),sh.c+sh.q*b
    end
    local ox,oz=sh.hx-abs(s.x),sh.hz-abs(s.z)
    local nl,depth
    if ox<=oz then
        nl=V(s.x>=0 and 1 or -1,0,0)
        depth=ox
    else
        nl=V(0,0,s.z>=0 and 1 or -1)
        depth=oz
    end
    local sx=nl.x~=0 and nl.x*sh.hx or s.x
    local sz=nl.z~=0 and nl.z*sh.hz or s.z
    return -(depth+r),(sh.q*nl):Normalized(),sh.c+sh.q*V(sx,s.y,sz)
end

-- Closest point and outward normal on a box to a world point.
local function obbPoint(sh,p)
    local lp=sh.inv*(p-sh.c)
    local cx,cy,cz=clamp(lp.x,-sh.hx,sh.hx),clamp(lp.y,-sh.hy,sh.hy),clamp(lp.z,-sh.hz,sh.hz)
    if cx==lp.x and cy==lp.y and cz==lp.z then
        local ox,oy,oz=sh.hx-abs(lp.x),sh.hy-abs(lp.y),sh.hz-abs(lp.z)
        local nl
        if ox<=oy and ox<=oz then nl=V(lp.x>=0 and 1 or -1,0,0)
        elseif oz<=ox and oz<=oy then nl=V(0,0,lp.z>=0 and 1 or -1)
        else nl=V(0,lp.y>=0 and 1 or -1,0) end
        local sx=nl.x~=0 and nl.x*sh.hx or lp.x
        local sy=nl.y~=0 and nl.y*sh.hy or lp.y
        local sz=nl.z~=0 and nl.z*sh.hz or lp.z
        return sh.c+sh.q*V(sx,sy,sz),(sh.q*nl):Normalized()
    end
    local n=lp-V(cx,cy,cz)
    local nl=n.length>1e-5 and n:Normalized() or V(0,1,0)
    return sh.c+sh.q*V(cx,cy,cz),(sh.q*nl):Normalized()
end

-- Ray entry into an oriented box. Returns distance, outward normal, point.
local function rayBox(sh,origin,dir,maxDist)
    local lo=sh.inv*(origin-sh.c)
    local ld=sh.inv*dir
    local tmin,tmax=0.,maxDist
    local axis,sign=0,1
    for i=1,3 do
        local o=i==1 and lo.x or i==2 and lo.y or lo.z
        local d=i==1 and ld.x or i==2 and ld.y or ld.z
        local h=i==1 and sh.hx or i==2 and sh.hy or sh.hz
        if abs(d)<1e-8 then
            if abs(o)>h then return nil end
        else
            local inv=1/d
            local t1,t2=(-h-o)*inv,(h-o)*inv
            local sg=-1
            if t1>t2 then t1,t2=t2,t1 sg=1 end
            if t1>tmin then tmin,axis,sign=t1,i,sg end
            if t2<tmax then tmax=t2 end
            if tmin>tmax then return nil end
        end
    end
    local nl=V(axis==1 and sign or 0,axis==2 and sign or 0,axis==3 and sign or 0)
    if axis==0 then
        local _,pn=obbPoint(sh,origin)
        return 0.,pn,origin
    end
    return tmin,(sh.q*nl):Normalized(),sh.c+sh.q*V(
        clamp((lo.x+ld.x*tmin),-sh.hx,sh.hx),
        clamp((lo.y+ld.y*tmin),-sh.hy,sh.hy),
        clamp((lo.z+ld.z*tmin),-sh.hz,sh.hz))
end

local function rayShapes(shapes,origin,dir,maxDist)
    local bestT,bestN,bestP,bestShape=nil,nil,nil,nil
    for i=1,#shapes do
        local t,n,p=rayBox(shapes[i],origin,dir,maxDist)
        if t and (not bestT or t<bestT) then bestT,bestN,bestP,bestShape=t,n,p,shapes[i] end
    end
    return bestT,bestN,bestP,bestShape
end

local function outward(n,rayDir)
    if not n or n.lengthSquared<1e-6 then return (-rayDir):Normalized() end
    n=n:Normalized()
    if rayDir and n:DotProduct(rayDir)>0 then n=-n end
    return n
end

local function physics(g)
    return (g.player and g.player.physics) or g.scene:GetComponent("PhysicsWorld")
end

-- Solid static geometry (walls, foundry pillars, valve capstans) blocks sight
-- and pushes. Keeper's own kinematic bodies sit on layer 128 and never hit this.
local function wallBetween(g,from,to,tol)
    local d=to-from
    local len=d.length
    if len<.02 then return false end
    local h=physics(g):RaycastSingle(Ray(from,d*(1/len)),len,STATIC_MASK)
    return h.body~=nil and h.distance<len-(tol or .12)
end

local function capsuleFor(p)
    local base=p:point()
    local r=p.riding and .56 or CAP_R
    local top=p.riding and 2.86 or 1.75
    return base,V(base.x,base.y+r,base.z),V(base.x,base.y+top-r,base.z),r
end

local function ensureBodies(g,a,shapes)
    local st=stateOf(g)
    if st.nodes[1] and st.nodes[1]:IsValid() then return st end
    st.nodes,st.bodies={},{}
    local root=g.scene:CreateChild("KeeperBodyVolumes",LOCAL)
    st.root=root
    for i,sh in ipairs(shapes) do
        local h=sh.spec.half
        local n=root:CreateChild("KeeperSolid_"..sh.name,LOCAL)
        n:SetWorldTransform(sh.c,sh.q)
        local body=n:CreateComponent("RigidBody",LOCAL)
        body:SetCollisionLayerAndMask(KIN_LAYER,KIN_MASK)
        body.mass=1
        body.useGravity=false
        body:SetKinematic(true)
        local shape=n:CreateComponent("CollisionShape",LOCAL)
        shape:SetBox(V(h.x*2,h.y*2,h.z*2),V.ZERO,Q.IDENTITY)
        shape.margin=.02
        st.nodes[i],st.bodies[i]=n,body
    end
    return st
end

local function syncBodies(st,shapes)
    for i=1,#shapes do
        local n=st.nodes[i]
        if n then
            n:SetWorldTransform(shapes[i].c,shapes[i].q)
            st.bodies[i]:SetTransform(shapes[i].c,shapes[i].q)
        end
    end
end

local function nearCrab(p,a,shapes)
    if not p or not p.active or p.submerged or p.locked then return false end
    if not a.node.enabled then return false end
    local q=p:point()
    local c=a.node.worldPosition
    local dx,dz=q.x-c.x,q.z-c.z
    if dx*dx+dz*dz>10.5*10.5 or abs(q.y-c.y)>4.8 then return false end
    return true
end

-- Push the actual pilot KCC out of the shared volumes, sliding along walls
-- rather than jamming into them or walking off the deck. Returns applied delta.
local function resolvePlayer(g,shapes,updateVisual)
    local p=g.player
    local a=crab(g)
    if not a or not nearCrab(p,a,shapes) then return V.ZERO,0.,0. end
    local world=physics(g)
    local base,segA,segB,r=capsuleFor(p)
    local startPos=V(p.root.worldPosition.x,p.root.worldPosition.y,p.root.worldPosition.z)
    local work=startPos
    local minGap=math.huge
    for pass=1,3 do
        for i=1,#shapes do
            local gap,n,_,=0,nil,nil
            gap,n=obbCapsule(shapes[i],segA,segB,r)
            if pass==1 and gap<minGap then minGap=gap end
            if gap<SKIN then
                local h=V(n.x,0,n.z)
                if h.lengthSquared<.04 then
                    local c=shapes[i].c
                    h=normXZ(work.x-c.x,work.z-c.z)
                else
                    h=h:Normalized()
                end
                work=work+h*(SKIN-gap)
                segA=segA+(work-p:point())*0 -- keep segment below rebuilt from work
                local shift=work.x-base.x
                local sz=work.z-base.z
                segA=V(base.x+shift,segA.y,base.z+sz)
                segB=V(base.x+shift,segB.y,base.z+sz)
            end
        end
    end
    local step=V(work.x-startPos.x,0,work.z-startPos.z)
    if step.lengthSquared<.000004 then
        return V.ZERO,math.max(0.,-minGap),minGap
    end

    -- Slide around static walls and valve bases instead of pushing into them.
    for _=1,2 do
        local len=step.length
        if len<.002 then break end
        local dir=step*(1/len)
        for _,hOff in ipairs({.48,1.32}) do
            local hit=world:SphereCast(Ray(startPos+V(0,hOff,0),dir),.29,len,STATIC_MASK)
            if hit.body and hit.normal.y<.6 then
                local wn=normXZ(hit.normal.x,hit.normal.z)
                if wn.lengthSquared>.01 then
                    step=step-wn*min(0.,step:DotProduct(wn))
                end
            end
        end
    end
    local applied=V(0,0,0)
    local cand=startPos+step
    local _,sa,sb,sr=capsuleFor(p)
    sa,sb=V(cand.x,cand.y+sa.y-base.y,cand.z),V(cand.x,cand.y+sb.y-base.y,cand.z)
    if p.walk and p.walk.onGround and step.length>.02 then
        local down=world:RaycastSingle(Ray(cand+V(0,.62,0),V.DOWN),1.45,CollisionLayerStatic)
        if not down.body then cand=startPos step=V(0,0,0) end
    end
    if step.lengthSquared>.000004 then
        -- Never trade crab overlap for worse wall overlap.
        local candGap=math.huge
        for i=1,#shapes do
            local g=obbCapsule(shapes[i],sa,sb,sr)
            if g<candGap then candGap=g end
        end
        if candGap>=minGap-.02 then
            applied=step
            p.root.worldPosition=cand
            if p.controller and p.root then
                local cs=p.root:GetComponent("CollisionShape")
                local off=cs and cs.position or V(0,.876,0)
                p.controller:Warp(cand+off)
            end
            p.prev=p.prev+applied
            if updateVisual then
                if p.pose and p.pose.actor then p.pose.actor.worldPosition=cand end
                if g.orbit and g.orbit.target and not g.orbit.free then
                    g.orbit.target.position=g.orbit.target.position+applied
                end
            end
            minGap=candGap
        end
    end
    return applied,math.max(0.,-minGap),minGap
end

function B.update(g,dt)
    local a=crab(g)
    if not a or not g.scene then return end
    local shapes=shapesOf(a)
    local st=ensureBodies(g,a,shapes)
    syncBodies(st,shapes)
    if g.suspended or (g.orbit and g.orbit.free) then return end
    local push,pen=resolvePlayer(g,shapes,false)
    if pen>.012 and push.length>.002 then
        st.colCount=st.colCount+1
        st.inContact=true
        if g.report and (g.age-st.lastColLog)>=.8 then
            st.lastColLog=g.age
            g.report(string.format("VH/KEEPCOL pass=%d phase=%s pen=%.3f push=%.3f applied=%d blocked=%.2f crab=(%.2f,%.2f)",
                st.colCount,g.duel and g.duel.active and 1 or 0,pen,push.length,st.colCount,st.blockedDist,
                a.node.worldPosition.x,a.node.worldPosition.z))
        end
    elseif st.inContact and pen<.005 then
        st.inContact=false
    end
end

function B.present(g,dt)
    local a=crab(g)
    if not a or not g.scene then return end
    local shapes=shapesOf(a)
    local st=ensureBodies(g,a,shapes)
    syncBodies(st,shapes)
    if g.suspended or (g.orbit and g.orbit.free) then return end
    local push,pen,clear=resolvePlayer(g,shapes,true)
    if pen>.012 and push.length>.002 then
        st.colCount=st.colCount+1
        st.inContact=true
        if g.report and (g.age-st.lastColLog)>=.8 then
            st.lastColLog=g.age
            g.report(string.format("VH/KEEPCOL post=%d pen=%.3f push=%.3f clear=%.3f applied=%d blocked=%.2f",
                st.colCount,pen,push.length,clear,st.colCount,st.blockedDist))
        end
    elseif st.inContact and pen<.005 then
        st.inContact=false
    end
end

-- Sweep-and-slide the Keeper's own node move against static walls and the
-- player capsule before Sentry commits the transform. Never increases overlap
-- beyond what is already present, so turning never crushes through the pilot.
---@param watch WildSentry
---@param last Vector3
---@param nextLoc Vector3
---@param heading number
---@param y number
---@param player ArkPilot
function B.constrainCrabMove(watch,last,nextLoc,heading,y,player,dt)
    local a=watch.animal
    local node=a.node
    local mv=nextLoc-last
    local mvLen=math.sqrt(mv.x*mv.x+mv.z*mv.z)
    local cand=nextLoc
    if mvLen<.0005 then return cand end

    local shapes=shapesOf(a)
    local nodePos=node.worldPosition
    local nodeInv=node.worldRotation:Inverse()
    local rel={}
    for i,sh in ipairs(shapes) do
        rel[i]={p=nodeInv*(sh.c-nodePos),q=nodeInv*sh.q,hx=sh.hx,hy=sh.hy,hz=sh.hz}
    end
    local candQ=Q(heading,V.UP)
    local function boxesAt(pos)
        local out={}
        for i=1,#shapes do
            local r=rel[i]
            local q=candQ*r.q
            local h=V(r.hx,r.hy,r.hz)
            out[i]={c=pos+candQ*r.p,q=q,inv=q:Inverse(),hx=h.x,hy=h.y,hz=h.z}
        end
        return out
    end

    -- Static wall/capstan sweep at body height, ignoring floor slopes.
    local world=watch.body or physics({scene=node.scene,player=nil})
    local adj=V(mv.x,0,mv.z)
    local floorY=y
    for _=1,2 do
        local len=adj.length
        if len<.001 then break end
        local dir=adj*(1/len)
        for i,sh in ipairs(shapes) do
            local r=sh.spec.half
            local rad=min(r.x,r.z)*.86
            local c0=sh.c
            local start=V(c0.x,floorY+1.05,c0.z)
            local hit=world:SphereCast(Ray(start,dir),rad,len,STATIC_MASK)
            if hit.body and hit.normal.y<.55 then
                local wn=normXZ(hit.normal.x,hit.normal.z)
                if wn:DotProduct(dir)<0 then adj=adj-wn*min(0.,adj:DotProduct(wn)) end
            end
        end
    end
    if adj.length<.001 then
        adj=V(0,0,0)
    elseif adj.length>mvLen then
        adj=adj*(mvLen/adj.length)
    end

    -- Player capsule test on candidate node positions.
    local pBase,segA,segB,pr=capsuleFor(player)
    local pyCheck=abs(pBase.y-y)<4.5 and not player.submerged
    local function overlapOf(pos)
        if not pyCheck then return 0. end
        local bs=boxesAt(pos)
        local worst=0.
        for i=1,#bs do
            local gap=obbCapsule(bs[i],segA,segB,pr)
            if gap<0 then worst=worst+(-gap) end
        end
        return worst
    end

    local function navPoint(dx,dz)
        local target=V(last.x+dx,nextLoc.y,last.z+dz)
        local w=watch.nav:MoveAlongSurface(last,target,NAV_RANGE,18)
        return w
    end

    local direct=navPoint(adj.x,adj.z)
    local directPos=V(direct.x,y,direct.z)
    local baseOver=overlapOf(V(last.x,y,last.z))
    local function acceptable(pos)
        local o=overlapOf(pos)
        return o<=.002 or o<=baseOver-.002,o
    end
    local ok=acceptable(directPos)
    local chosen=direct
    if not ok and player and player.active and not player.submerged then
        -- Tangent slide around the player capsule for the remaining overlap.
        local bs=boxesAt(V(last.x+adj.x,y,last.z+adj.z))
        local nx,nz=0.,0.
        for i=1,#bs do
            local gap,n=obbCapsule(bs[i],segA,segB,pr)
            if gap<.6 then
                -- n points from box to capsule: crab must not advance along +n.
                local l=math.sqrt(n.x*n.x+n.z*n.z)
                if l>.05 then nx,nz=nx+n.x/l,nz+n.z/l end
            end
        end
        local trials={}
        if nx*nx+nz*nz>.01 then
            local nl=math.sqrt(nx*nx+nz*nz)
            nx,nz=nx/nl,nz/nl
            local dot=adj.x*nx+adj.z*nz
            local tx,tz=adj.x-nx*max(0.,dot),adj.z-nz*max(0.,dot)
            trials={{tx,tz},{tx*.5,tz*.5},{tx*.22,tz*.22}}
        end
        trials[#trials+1]={adj.x*.5,adj.z*.5}
        trials[#trials+1]={adj.x*.2,adj.z*.2}
        for _,tr in ipairs(trials) do
            local w=navPoint(tr[1],tr[2])
            local good=acceptable(V(w.x,y,w.z))
            if good then chosen,ok=w,true break end
        end
        if not ok then chosen=navPoint(0.,0.) end
    elseif not ok then
        chosen=navPoint(adj.x*.5,adj.z*.5)
        local good=acceptable(V(chosen.x,y,chosen.z))
        if not good then chosen=nextLoc end
    end

    local reqX,reqZ=nextLoc.x-last.x,nextLoc.z-last.z
    local actX,actZ=chosen.x-last.x,chosen.z-last.z
    local lost=math.sqrt(reqX*reqX+reqZ*reqZ)-math.sqrt(actX*actX+actZ*actZ)
    local st=stateOf(gOrWatch(watch))
    if lost>.01 then st.blockedDist=st.blockedDist+lost end
    return chosen
end

-- Per-Sentry fallback key for movement metrics when no session table is handy.
local watchSession=setmetatable({},{__mode="k"})
function gOrWatch(watch) return watchSession[watch] or watch end

function B.melee(g)
    local a=crab(g)
    local p=g.player
    if not a or not p or not p.active or p.submerged or p.riding then return nil end
    local gear=g.hero and g.hero.carry
    local handle=gear and gear.weapon and gear.weapon.handle
    local feet=p:point()
    local fwd=Q(g.orbit.yaw,V.UP)*V.FORWARD
    local fwdXZ=normXZ(fwd.x,fwd.z)
    local bladeTip,bladeMid
    if handle then
        bladeTip=handle:LocalToWorld(V(0,0,Rig.point))
        bladeMid=handle:LocalToWorld(V(0,0,Rig.tip))
    else
        bladeTip=feet+fwdXZ*1.6+V(0,1.15,0)
        bladeMid=feet+fwdXZ*1.0+V(0,1.05,0)
    end
    local o=feet+V(0,1.16,0)
    local shapes=shapesOf(a)
    local cands={}

    local function consider(point,normal,penalty)
        if not point or not normal then return end
        local dx,dz=point.x-feet.x,point.z-feet.z
        local h=math.sqrt(dx*dx+dz*dz)
        local gapXZ=h-CAP_R
        if gapXZ>2.04 then return end
        local ry=point.y-feet.y
        if ry<-.2 or ry>2.35 then return end
        local dir=h>.001 and V(dx/h,0,dz/h) or fwdXZ
        if h>=.38 and dir:DotProduct(fwdXZ)<.24 then return end -- back swings miss
        local n=outward(normal,o-point)
        local candPoint=point
        -- Verify the shared capsule-to-shell gap too when grazing a corner.
        local _,sa,sb,sr=capsuleFor(p)
        local minBoxGap=math.huge
        for i=1,#shapes do
            local bg=obbCapsule(shapes[i],sa,sb,sr)
            if bg<minBoxGap then minBoxGap=bg end
        end
        if minBoxGap>2.02 then return end
        if wallBetween(g,o,candPoint,.14) then return end
        local score=(candPoint-bladeTip).length+.32*(candPoint-bladeMid).length+(penalty or 0)
        cands[#cands+1]={p=candPoint,n=n,score=score}
    end

    -- Probe from the striker's chest through shell points near blade and body.
    for i=1,#shapes do
        local sh=shapes[i]
        local pNear=obbPoint(sh,feet+V(0,1.05,0))
        local pBlade=obbPoint(sh,bladeTip)
        local probes={pNear,pBlade,(pNear+pBlade)*.5}
        for j,pr in ipairs(probes) do
            local d=pr-o
            local len=d.length
            if len>.05 and len<6.5 then
                local dir=d*(1/len)
                local reach=min(7.,len+1.6)
                local hit,bname=Machine.pick(g.scene,Ray(o,dir),reach)
                if hit and hit.node==a.node then
                    consider(hit.position,outward(hit.normal,dir),0.)
                end
                local t,bn,bp=rayBox(sh,o,dir,reach)
                if t and bp then
                    consider(bp,bn,.12+(j==2 and .03 or 0))
                end
            end
        end
    end

    if #cands==0 then
        -- Pure surface fallback around the blade segment for close hugging hits.
        for i=1,#shapes do
            local sh=shapes[i]
            for _,ref in ipairs({bladeTip,bladeMid}) do
                local sp,sn=obbPoint(sh,ref)
                consider(sp,sn,.3)
            end
        end
    end
    if #cands==0 then return nil end
    local best=cands[1]
    for i=2,#cands do if cands[i].score<best.score then best=cands[i] end end
    return best.p,best.n
end

-- Bow landing point on release. Uses exact skinned-mesh hits first and the
-- shared volumes only within arrow-head thickness (never broad magnetism).
function B.aim(g,origin,dir,wallDist)
    local a=crab(g)
    if not a then return nil end
    local d,j=g.duel,g.journey
    if not d or d.cleared then return nil end
    local inPhase=d.active or (j and j.step==12 and g.pressure and g.pressure.count==3)
    if not inPhase then return nil end
    wallDist=wallDist or 95.
    local limit=min(105.,wallDist+.2)
    local hit,bname=Machine.pick(g.scene,Ray(origin,dir),limit)
    if hit and hit.node==a.node and hit.distance<=wallDist+.12 then
        return hit.position,outward(hit.normal,dir),bname
    end
    local shapes=shapesOf(a)
    local t,bn,bp=rayShapes(shapes,origin,dir,min(105.,wallDist+.1))
    if t and bp and t<=wallDist+.1 then
        local ro=bp-dir*.42
        local rh,rb=Machine.pick(g.scene,Ray(ro,dir),1.35)
        if rh and rh.node==a.node and (rh.position-bp).length<=.32 then
            local along=(rh.position-origin):DotProduct(dir)
            if along<=wallDist+.12 then return rh.position,outward(rh.normal,dir),rb end
        end
        return bp,bn,"Hull"
    end
    return nil
end

local function inFight(g)
    local d,j=g.duel,g.journey
    if not d or d.cleared or not j then return false end
    if j.step~=12 or not g.pressure or g.pressure.count~=3 then return false end
    if not d.active and d.mode=="wait" then return false end
    return true
end

-- Called by Signals at the actual moment the arrow flight timer completes.
-- Never routes through Relay:resolve, Fracture or Relay's wildlife damage.
function B.bowArrive(g,hit)
    if not hit or hit.done then return false end
    hit.done=true
    local function miss(reason)
        if g.report then
            g.report(string.format("VH/KEEPER_BOW result=miss reason=%s age=%.2f",reason,g.age or 0.))
        end
        return false
    end
    if g.suspended then return miss("paused") end
    if not inFight(g) then return miss("phase") end
    local p,d,b=g.player,g.duel,g.signals
    if not p or not p.active or p.submerged or (g.hp or 0)<=0 then return miss("player") end
    if d.slot~=1 or d.melee or (b and b.holstered) then return miss("switched") end
    if not hit.place or not hit.place.length then return miss("no_place") end

    local place=hit.place
    local dir=hit.axis and hit.axis.lengthSquared>.001 and hit.axis:Normalized() or (g.orbit.camera.node.worldDirection):Normalized()
    local point,normal
    local ro=place-dir*1.05
    local rh,rb=Machine.pick(g.scene,Ray(ro,dir),2.35)
    if rh and rh.node==crab(g).node and (rh.position-place).length<=.62 then
        point,normal=rh.position,outward(rh.normal,dir)
    else
        local shapes=shapesOf(crab(g))
        local bestD,bp,bn=math.huge,nil,nil
        for i=1,#shapes do
            local sp,sn=obbPoint(shapes[i],place)
            local dist=(sp-place).length
            if dist<bestD then bestD,bp,bn=dist,sp,sn end
        end
        if bestD<=.5 and bp then point,normal=bp,bn else return miss("dodged") end
    end

    local chest=p:point()+V(0,1.2,0)
    local eye=g.orbit.camera.node.worldPosition
    if wallBetween(g,chest,point,.18) and wallBetween(g,eye,point,.18) then
        return miss("wall")
    end
    local r=g.signals and g.signals.flight
    local power=clamp(((r and r.charge or .5)*2.)-1.,0.,1.)
    local ok=d:hitKeeper(g,"bow",point,normal,power)
    if ok and g.test and g.report then
        g.report(string.format("VH/KEEPER_BOW result=hit power=%.3f pos=%.2f,%.2f,%.2f",power,point.x,point.y,point.z))
    end
    return ok==true
end

-- Synchronous contact effects after C2 accepts a hit. C2 also receives the
-- return of hitKeeper; C3 never calls react itself (no doubled sparks/sound).
function B.react(g,kind,point,normal,power,broken,final)
    local a=crab(g)
    if not a then return end
    kind=kind=="bow" and "bow" or "sword"
    power=clamp(tonumber(power) or .5,0,1)
    broken,final=broken==true,final==true
    local playerPos=g.player and g.player:point() or point
    local n=outward(normal,playerPos-point)

    -- Shell shove direction is into the shell (-normal); local to upright node.
    local pushDir=-V(n.x,0,n.z)
    if pushDir.lengthSquared<.001 then
        local c=a.node.worldPosition
        pushDir=normXZ(c.x-playerPos.x,c.z-playerPos.z)
    else
        pushDir=pushDir:Normalized()
    end
    local nqInv=a.node.worldRotation:Inverse()
    local ld=nqInv*pushDir
    local dx,dz=normXZ(ld.x,ld.z).x,normXZ(ld.x,ld.z).z
    local lp=nqInv*(point-a.node.worldPosition)
    local side=lp.x<-.35 and -1 or lp.x>.35 and 1 or 0

    a.bash={age=0.,dx=dx,dz=dz,side=side,power=power,broken=broken,final=final,
        scale=kind=="bow" and .68 or 1.}
    -- Also drive Machine:pose's existing recoil rebound channel.
    a.recoil=0.
    a.side=side~=0 and side or a.side or 0.

    local out=n:Normalized()
    local vis=point+out*.065
    local sparkAt=point+out*.13
    local fx=g.fx
    if fx then
        if kind=="sword" then
            fx:imprint(vis,out,.68+.42*power,.5,Ink.chip,clamp(.45+.55*power,0,1))
            if power>=.5 or broken then fx:imprint(vis,out,.96+.42*power,.62,Ink.echo,1.) end
        else
            fx:imprint(vis,out,.45+.28*power,.4,Ink.chip,.65+.35*power)
            if broken then fx:imprint(vis,out,.8+.3*power,.56,Ink.echo,1.) end
        end
        fx:burst("InkSpatter",sparkAt,(kind=="sword" and .76 or .5)*(.8+.4*power))
        fx:burst("Crack",sparkAt,kind=="sword" and (.6+.42*power) or (.36+.32*power))
        if broken then fx:burst("Splice",sparkAt,final and .78 or .58) end
        local size=broken and 5.6 or (kind=="sword" and 3.0+1.4*power or 2.4+.9*power)
        local bright=broken and (10.+4*power) or (kind=="sword" and 4.8+5*power or 3.2+3*power)
        local l=fx:flash(point+out*.24,true,size,bright,broken and .26 or .16)
        if l then l.color=C(1.,.64,.22) end
    end

    if g.sound then
        if kind=="sword" then
            g.sound:emit("clang",point,.64+.36*power,1.08-.2*power)
            g.sound:emit("scatter",point,.28+.24*power,1.14+.1*power,.03)
        else
            g.sound:emit("clang",point,.36+.28*power,1.44-.2*power)
            g.sound:emit("scatter",point,.14+.14*power,1.5,.02)
        end
        if broken then
            g.sound:emit("rupture",point,.76,1.1)
            g.sound:emit("ratchet",point,.56,.8,.04)
        end
        if final then g.sound:emit("spring",point,.64,.72,.12) end
    end

    if g.orbit then
        local j=kind=="sword" and .24+.12*power or .15+.1*power
        if broken then j=max(j,.33) end
        if final then j=max(j,.4) end
        g.orbit.jiggle=max(g.orbit.jiggle or 0.,j)
    end
    if g.report then
        g.report(string.format("VH/KEEPER_HIT kind=%s power=%.3f broken=%s final=%s dmg=%.0f wreck=%s at=%.2f,%.2f,%.2f",
            kind,power,tostring(broken),tostring(final),a.damage or 0.,tostring(a.wreck~=nil),point.x,point.y,point.z))
    end
end

return B
