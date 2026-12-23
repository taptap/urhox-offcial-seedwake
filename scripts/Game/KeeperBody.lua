-- Iron crab body collision, contact geometry and impact feedback.
-- Four bone-anchored convex volumes (hull, nose, left/right shoulders) are the
-- single source of truth for kinematic colliders, melee reach/surface and bow
-- landing checks. Interlock owns armor progress, player stagger, HUD and victory.
local V,Q=Vector3,Quaternion
local Machine=require "Game.Machine"
local KeeperImpact=require "Game.KeeperImpact"
local Rig=require "Game.ParasolRig"
local min,max,abs=math.min,math.max,math.abs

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
        s={nodes={},bodies={},colCount=0,lastColLog=-10.,inContact=false}
        states[g]=s
    end
    return s
end

---@param a WildMachine
local function shapesOf(a,hullPos,hullRot)
    local out={}
    for i,spec in ipairs(VOLUMES) do
        local bone=a.bone[spec.bone] or a.bone.Hull
        local q=hullRot or bone.worldRotation
        local h=spec.half
        out[i]={name=spec.name,spec=spec,c=(hullPos or bone.worldPosition)+q*spec.center,q=q,inv=q:Inverse(),
            hx=h.x,hy=h.y,hz=h.z}
    end
    return out
end

-- Signed gap between a capsule (segment segA-segB, radius r) and an oriented
-- box. Negative gap means overlap; normal moves the capsule out of the box.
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
        return dist-r,(sh.q*nl):Normalized(),sh.c+sh.q*b,false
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
    return -(depth+r),(sh.q*nl):Normalized(),sh.c+sh.q*V(sx,s.y,sz),true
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
    local hitLocal=V(lo.x+ld.x*tmin,lo.y+ld.y*tmin,lo.z+ld.z*tmin)
    return tmin,(sh.q*nl):Normalized(),sh.c+sh.q*hitLocal
end

local function rayShapes(shapes,origin,dir,maxDist)
    local bestT,bestN,bestP=nil,nil,nil
    for i=1,#shapes do
        local t,n,p=rayBox(shapes[i],origin,dir,maxDist)
        if t and (not bestT or t<bestT) then bestT,bestN,bestP=t,n,p end
    end
    return bestT,bestN,bestP
end

-- Orient a surface normal toward a viewer vector (pointing from surface to viewer).
local function towardViewer(n,toViewer)
    local v=toViewer or V.UP
    if v.lengthSquared<1e-8 then v=V.UP end
    if not n or n.lengthSquared<1e-6 then return v:Normalized() end
    n=n:Normalized()
    if n:DotProduct(v)<0 then n=-n end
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

-- Returns feet base, bottom sphere centre, top sphere centre, radius.
local function capsuleFor(p)
    local base=p:point()
    local r=p.riding and .56 or CAP_R
    local top=p.riding and 2.86 or 1.79
    return base,V(base.x,base.y+r,base.z),V(base.x,base.y+top-r,base.z),r
end

local function ensureBodies(g,shapes)
    local st=stateOf(g)
    if st.nodes[1] then return st end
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

local function nearCrab(p,a)
    if not p or not p.active or p.submerged or p.locked or not p.root then return false end
    if not a.node.enabled then return false end
    local q=p:point()
    local c=a.node.worldPosition
    local dx,dz=q.x-c.x,q.z-c.z
    if dx*dx+dz*dz>10.5*10.5 or abs(q.y-c.y)>4.8 then return false end
    return true
end

-- Solve first. Only the accepted contact can warp the controller.
local function resolvePlayer(g,shapes,st,dt)
    local p=g.player
    local a=crab(g)
    if not a or not nearCrab(p,a) then return V.ZERO,0.,0. end
    local world=physics(g)
    local startPos=p:point()
    local _,sa0,sb0,r=capsuleFor(p)
    local function minGapAt(a,b)
        local m=math.huge
        for i=1,#shapes do
            local gap=obbCapsule(shapes[i],a,b,r)
            if gap<m then m=gap end
        end
        return m
    end
    local beforeGap=minGapAt(sa0,sb0)
    if beforeGap>=SKIN then return V.ZERO,0.,beforeGap end
    local segA,segB=sa0,sb0
    local axes={
        {axis="x",sign=1},{axis="x",sign=-1},{axis="z",sign=1},{axis="z",sign=-1},
    }
    for _=1,4 do
        for i=1,#shapes do
            local sh=shapes[i]
            local gap,n,_,inside=obbCapsule(sh,segA,segB,r)
            if inside then
                -- Exit a face that minimises total overlap with ALL volumes:
                -- internal faces shared with neighbouring boxes never win.
                local la=sh.inv*(segA-sh.c)
                local lb=sh.inv*(segB-sh.c)
                local minX,maxX=min(la.x,lb.x),max(la.x,lb.x)
                local minZ,maxZ=min(la.z,lb.z),max(la.z,lb.z)
                local bestD,bestScore=nil,math.huge
                for k=1,4 do
                    local spec=axes[k]
                    local dl
                    if spec.axis=="x" and spec.sign>0 then dl=sh.hx+r+SKIN-minX
                    elseif spec.axis=="x" then dl=-sh.hx-r-SKIN-maxX
                    elseif spec.axis=="z" and spec.sign>0 then dl=sh.hz+r+SKIN-minZ
                    else dl=-sh.hz-r-SKIN-maxZ end
                    local dv=spec.axis=="x" and sh.q*V(dl,0,0) or sh.q*V(0,0,dl)
                    local dw=V(dv.x,0,dv.z)
                    local ca,cb=segA+dw,segB+dw
                    local sum=0.
                    for j=1,#shapes do
                        local og=obbCapsule(shapes[j],ca,cb,r)
                        if og<SKIN then sum=sum+(SKIN-og) end
                    end
                    local score=sum+.05*dw.length
                    if score<bestScore then bestScore,bestD=score,dw end
                end
                if bestD then segA,segB=segA+bestD,segB+bestD end
            elseif gap<SKIN then
                local h=V(n.x,0,n.z)
                if h.lengthSquared<.04 then
                    local c=sh.c
                    h=normXZ(segA.x-c.x,segA.z-c.z)
                else
                    h=h:Normalized()
                end
                local pw=V(h.x*(SKIN-gap),0,h.z*(SKIN-gap))
                segA,segB=segA+pw,segB+pw
            end
        end
    end
    local step=V(segA.x-sa0.x,0,segA.z-sa0.z)
    if step.lengthSquared<.000004 then
        return V.ZERO,math.max(0.,-beforeGap),beforeGap
    end

    -- Limit assisted travel from the start of the frame, not the size of
    -- the correction. Cancelling an inward KCC step can require a large
    -- correction even when the pilot is practically stationary.
    local travel=startPos-(st.frameStart or startPos)
    travel=V(travel.x,0,travel.z)
    -- Use Pilot's dodge pace for a moving shell. Preserve the distance
    -- already taken by the KCC when this render frame spans extra ticks.
    local reach=max(travel.length,11.8*dt)
    local function bounded(d)
        local net=travel+d
        if net.length<=reach then return d end
        return net*(reach/net.length)-travel
    end

    -- Respect the same slope and low risers as the walking controller.
    -- Re-test above a tread: a tall wall behind its bevel still blocks.
    local grounded=p.walk and p.walk.onGround
    local slope=math.cos(math.rad(p.controller and p.controller.maxSlope or 56))
    local rise=p.controller and p.controller.stepHeight or .407
    local function sweep(d)
        local len=d.length
        if len<.001 then return end
        local dir=d*(1/len)
        local nearest,normal=len,nil
        for _,height in ipairs({.48,.91,1.32}) do
            local hit=world:SphereCast(Ray(startPos+V(0,height,0),dir),r,len,STATIC_MASK)
            if grounded and hit.body and height<rise+r and hit.position and
                hit.position.y<=startPos.y+rise and hit.normal.y>.05 then
                hit=world:SphereCast(Ray(startPos+V(0,rise+r+.01,0),dir),r,len,STATIC_MASK)
            end
            if hit.body and hit.normal.y<slope and hit.normal:DotProduct(dir)<-.001 and hit.distance<nearest then
                nearest,normal=max(0.,hit.distance),normXZ(hit.normal.x,hit.normal.z)
            end
        end
        if normal then return normal,dir*max(0.,nearest-.003) end
    end

    -- Advance to contact, then project only the blocked remainder along
    -- the wall. Recheck every candidate, including corners and deck edges.
    local chosen,cbestGap=V.ZERO,beforeGap
    local function consider(d)
        if d.lengthSquared<.000001 then return end
        local gap=minGapAt(sa0+d,sb0+d)
        if gap<=cbestGap then return end
        if grounded and not world:RaycastSingle(Ray(startPos+d+V(0,.62,0),V.DOWN),1.45,STATIC_MASK).body then return end
        chosen,cbestGap=d,gap
    end
    local function slide(d)
        for _=1,3 do
            d=bounded(d)
            local wn,at=sweep(d)
            if not wn then consider(d) return end
            st.wall=true
            consider(at)
            local rest=d-at
            local tangent=rest-wn*rest:DotProduct(wn)
            if tangent.length<.001 then return end
            -- The tangential component alone can leave a shallow overlap.
            -- Extend only as far as the missing separation requires.
            local projected=bounded(at+tangent)
            if not sweep(projected) then consider(projected) end
            if cbestGap>=SKIN-.001 then return end
            d=at+tangent*min(2.5,rest.lengthSquared/tangent.lengthSquared)
        end
    end
    slide(step)
    if cbestGap<-.001 and travel.length>.001 then slide(-travel) end
    return chosen,max(0.,-beforeGap),cbestGap
end

local function movePilot(g,step,updateVisual)
    if step.lengthSquared<.000001 then return end
    local p=g.player
    local cand=p:point()+step
    p.root.worldPosition=cand
    if p.controller then
        local cs=p.root:GetComponent("CollisionShape")
        local off=cs and cs.position or V(0,.876,0)
        p.controller:Warp(cand+off)
    end
    p.prev=p.prev+step
    if updateVisual then
        if p.pose and p.pose.actor then p.pose.actor.worldPosition=cand end
        if g.orbit and g.orbit.target and not g.orbit.free then
            g.orbit.target.position=g.orbit.target.position+step
        end
    end
end

function B.update(g,dt)
    local a=crab(g)
    if not a or not g.scene then return end
    local shapes=shapesOf(a)
    local st=ensureBodies(g,shapes)
    syncBodies(st,shapes)
    if g.suspended or (g.orbit and g.orbit.free) then return end
    local p=g.player
    st.frameStart=nearCrab(p,a) and p:point() or nil
    st.wall=false
    st.frameRoot=st.frameStart and p.root
    st.hullPos=st.frameStart and a.bone.Hull.worldPosition
    st.hullRot=st.frameStart and a.bone.Hull.worldRotation
    local push,pen=resolvePlayer(g,shapes,st,dt)
    st.pre=push
    movePilot(g,push,false)
    local blocked=g.watchers and g.watchers[3] and g.watchers[3].bodyBlocked or 0.
    if blocked<(st.lastBlocked or 0) then st.lastBlocked=0 end
    if (pen>.012 and push.length>.002) or blocked>(st.lastBlocked or 0)+.01 then
        st.colCount=st.colCount+1
        if g.report and ((g.age or 0.)-st.lastColLog)>=.8 then
            st.lastColLog=g.age or 0.
            g.report(string.format("VH/KEEPCOL n=%d pen=%.3f push=%.3f wallBlock=%.2f crab=(%.2f,%.2f)",
                st.colCount,pen,push.length,blocked,a.node.worldPosition.x,a.node.worldPosition.z))
        end
        st.lastBlocked=blocked
    end
end

function B.present(g,dt)
    local a=crab(g)
    if not a or not g.scene then return end
    local shapes=shapesOf(a)
    local st=ensureBodies(g,shapes)
    if g.suspended or (g.orbit and g.orbit.free) then
        st.frameStart=nil
        syncBodies(st,shapes)
        return
    end
    local p=g.player
    if not p or p.root~=st.frameRoot then st.frameStart=nil end
    local push,pen,clear=resolvePlayer(g,shapes,st,dt)
    local fraction=1.
    if clear<-.015 and st.frameStart then
        -- A reversing sweep can move a shoulder farther than a body can
        -- travel in one tick. Stop the *animated joint* at contact instead
        -- of ejecting the pilot through the opposite face. The navigation
        -- root stays put. The next pose requests its normal full travel.
        local hull=a.bone.Hull
        local pos,rot=hull.worldPosition,hull.worldRotation
        local lo,hi=0.,1.
        for i=1,7 do
            local u=i==1 and 0. or (lo+hi)*.5
            local at=st.hullPos:Lerp(pos,u)
            local q=st.hullRot:Slerp(rot,u)
            local sample=shapesOf(a,at,q)
            local step,_,gap=resolvePlayer(g,sample,st,dt)
            if gap>=-.002 then lo=u else hi=u end
            if gap>=-.002 or gap>clear then
                fraction,shapes,push,clear=u,sample,step,gap
            end
            if hi==0. then break end
        end
        if fraction<1. then
            hull:SetWorldTransform(st.hullPos:Lerp(pos,fraction),st.hullRot:Slerp(rot,fraction))
        end
    end
    syncBodies(st,shapes)
    if st.frameStart and g.report and (fraction<1. or clear<-.012 or push.length>.21 or st.wall) and
        (g.age or 0.)-st.lastColLog>=.35 then
        st.lastColLog=g.age or 0.
        local kcc=p:point()-st.frameStart-st.pre
        local net=st.pre+kcc+push
        g.report(string.format("VH/KEEPCOL dt=%.4f pre=(%.3f,%.3f) kcc=(%.3f,%.3f) post=(%.3f,%.3f) move=%.3f pen=%.3f clear=%.3f wall=%s hull=%.3f",
            dt,st.pre.x,st.pre.z,kcc.x,kcc.z,push.x,push.z,math.sqrt(net.x^2+net.z^2),pen,clear,tostring(st.wall),fraction))
    end
    movePilot(g,push,true)
    st.frameStart,st.frameRoot=nil,nil
    KeeperImpact.update(g,dt)
end

-- Sweep-and-slide the Keeper's own node move against static walls and the
-- player capsule before Sentry commits the transform. Never increases overlap
-- beyond what is already present, so turning never crushes through the pilot.
---@param watch WildSentry
---@param last Vector3
---@param nextLoc Vector3
---@param heading number
---@param y number
---@param player ArkPilot|nil
---@return Vector3
function B.constrainCrabMove(watch,last,nextLoc,heading,y,player,dt)
    local a=watch.animal
    local node=a.node
    local mv=nextLoc-last
    local mvLen=math.sqrt(mv.x*mv.x+mv.z*mv.z)
    if mvLen<.0005 then return nextLoc end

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
            out[i]={c=pos+candQ*r.p,q=q,inv=q:Inverse(),hx=r.hx,hy=r.hy,hz=r.hz}
        end
        return out
    end

    -- Static wall/capstan sweep at body height, ignoring floor slopes.
    local world=watch.body
    local adj=V(mv.x,0,mv.z)
    local function slideWalls(motion)
        local out=V(motion.x,0,motion.z)
        if not world then return out end
        for _=1,2 do
            local len=out.length
            if len<.001 then break end
            local dir=out*(1/len)
            for i=1,#shapes do
                local r=shapes[i].spec.half
                local rad=min(r.x,r.z)*.86
                local c0=shapes[i].c
                local start=V(c0.x,y+1.05,c0.z)
                local hit=world:SphereCast(Ray(start,dir),rad,len,STATIC_MASK)
                if hit.body and hit.normal.y<.55 then
                    local wn=normXZ(hit.normal.x,hit.normal.z)
                    if wn:DotProduct(dir)<0 then out=out-wn*min(0.,out:DotProduct(wn)) end
                end
            end
        end
        return out
    end
    adj=slideWalls(adj)
    if adj.length>mvLen then adj=adj*(mvLen/adj.length) end

    local pyCheck=player and player.active and not player.submerged and
        abs(player:point().y-y)<4.5
    local segA,segB,pr
    if pyCheck then
        local _,sa,sb,r=capsuleFor(player)
        segA,segB,pr=sa,sb,r
    end
    local function overlapOf(pos)
        if not pyCheck then return 0. end
        local bs=boxesAt(pos)
        local sum=0.
        for i=1,#bs do
            local gap=obbCapsule(bs[i],segA,segB,pr)
            if gap<0 then sum=sum-gap end
        end
        return sum
    end
    local function navPoint(dx,dz)
        return watch.nav:MoveAlongSurface(last,V(last.x+dx,nextLoc.y,last.z+dz),NAV_RANGE,18)
    end
    local baseOver=overlapOf(V(last.x,y,last.z))
    local function acceptable(pos)
        local o=overlapOf(pos)
        return o<=.002 or o<=baseOver-.002
    end

    local chosen=navPoint(adj.x,adj.z)
    if not acceptable(V(chosen.x,y,chosen.z)) then
        local found=false
        if pyCheck then
            local bs=boxesAt(V(last.x+adj.x,y,last.z+adj.z))
            local nx,nz=0.,0.
            for i=1,#bs do
                local gap,n=obbCapsule(bs[i],segA,segB,pr)
                if gap<.6 then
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
                local sm=slideWalls(V(tr[1],0,tr[2]))
                local w=navPoint(sm.x,sm.z)
                if acceptable(V(w.x,y,w.z)) then chosen,found=w,true break end
            end
        end
        if not found then chosen=navPoint(0.,0.) end
    end

    local reqX,reqZ=nextLoc.x-last.x,nextLoc.z-last.z
    local actX,actZ=chosen.x-last.x,chosen.z-last.z
    local lost=math.sqrt(reqX*reqX+reqZ*reqZ)-math.sqrt(actX*actX+actZ*actZ)
    if lost>.005 then watch.bodyBlocked=(watch.bodyBlocked or 0.)+lost end
    return chosen
end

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
    local _,sa,sb,sr=capsuleFor(p)
    local minBoxGap=math.huge
    for i=1,#shapes do
        local bg=obbCapsule(shapes[i],sa,sb,sr)
        if bg<minBoxGap then minBoxGap=bg end
    end
    if minBoxGap>2.02 then return nil end
    local cands={}

    local function consider(point,normal,penalty)
        if not point or not normal then return end
        local dx,dz=point.x-feet.x,point.z-feet.z
        local h=math.sqrt(dx*dx+dz*dz)
        if h-CAP_R>2.04 then return end
        local ry=point.y-feet.y
        if ry<-.2 or ry>2.35 then return end
        local dir=h>.001 and V(dx/h,0,dz/h) or fwdXZ
        if h>=.38 and dir:DotProduct(fwdXZ)<.24 then return end -- back swings miss
        if wallBetween(g,o,point,.14) then return end
        local n=towardViewer(normal,o-point)
        local score=(point-bladeTip).length+.32*(point-bladeMid).length+(penalty or 0)
        cands[#cands+1]={p=point,n=n,score=score}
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
                local hit=Machine.pick(g.scene,Ray(o,dir),reach)
                if hit and hit.node==a.node then
                    consider(hit.position,hit.normal,0.)
                end
                local t,bn,bp=rayBox(sh,o,dir,reach)
                if t and bp then
                    consider(bp,bn,.12+(j==2 and .03 or 0))
                end
            end
        end
    end

    if #cands==0 then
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
        return hit.position,towardViewer(hit.normal,-dir),bname
    end
    local shapes=shapesOf(a)
    local t,bn,bp=rayShapes(shapes,origin,dir,min(105.,wallDist+.1))
    if t and bp and t<=wallDist+.1 then
        local ro=bp-dir*.42
        local rh,rb=Machine.pick(g.scene,Ray(ro,dir),1.35)
        if rh and rh.node==a.node and (rh.position-bp).length<=.32 then
            local along=(rh.position-origin):DotProduct(dir)
            if along<=wallDist+.12 then return rh.position,towardViewer(rh.normal,-dir),rb end
        end
        return bp,towardViewer(bn,-dir),"Hull"
    end
    return nil
end

local function inFight(g)
    local d,j=g.duel,g.journey
    if not d or not d.active or d.cleared or not j then return false end
    if j.step~=12 or not g.pressure or g.pressure.count~=3 then return false end
    return true
end

-- Only a successful Relay:send commits the shot. The nock and destination
-- define its world-space path even if the archer moves or turns away.
function B.bowLaunch(g,hit,origin,power)
    local p,d,b=g.player,g.duel,g.signals
    if not inFight(g) or g.suspended or not p.active or p.submerged or g.hp<=0 then return end
    if d.slot~=1 or d.melee or b.holstered then return end
    local a=crab(g)
    if not a then return end
    hit.shot={duel=d,target=a,origin=origin,dir=(hit.place-origin):Normalized(),power=clamp(power,0.,1.)}
end

-- Called by Signals at the actual moment the arrow flight timer completes.
-- Never routes through Relay:resolve, Fracture or Relay's wildlife damage.
function B.bowArrive(g,hit)
    if not hit or hit.done or g.suspended then return false end
    hit.done=true
    local function miss(reason)
        if g.report then
            g.report(string.format("VH/KEEPER_BOW result=miss reason=%s age=%.2f",reason,g.age or 0.))
        end
        return false
    end
    local shot=hit.shot
    if not shot or shot.duel~=g.duel or not inFight(g) then return miss("phase") end
    local a=crab(g)
    if not a or a~=shot.target then return miss("target") end
    if not g.player or not g.player.active or (g.hp or 0)<=0 then return miss("player") end
    if not hit.place then return miss("no_place") end

    local place=hit.place
    local dir=shot.dir
    local point,normal
    local ro=place-dir*1.05
    local rh=Machine.pick(g.scene,Ray(ro,dir),2.35)
    if rh and rh.node==a.node and (rh.position-place).length<=.62 then
        point,normal=rh.position,towardViewer(rh.normal,-dir)
    else
        local shapes=shapesOf(a)
        local bestD,bp,bn=math.huge,nil,nil
        for i=1,#shapes do
            local sp,sn=obbPoint(shapes[i],place)
            local dist=(sp-place).length
            if dist<bestD then bestD,bp,bn=dist,sp,sn end
        end
        if bestD<=.5 and bp then point,normal=bp,bn else return miss("dodged") end
    end

    if wallBetween(g,shot.origin,point,.18) then return miss("wall") end
    local ok=shot.duel:hitKeeper(g,"bow",point,normal,shot.power)
    return ok==true
end

-- Interlock invokes this once per accepted hit. Collision queries never
-- emit effects on their own, so sparks, ink and sound cannot double up.
function B.react(g,kind,point,normal,power,broken,final)
    local a=crab(g)
    if not a then return end
    kind=kind=="bow" and "bow" or "sword"
    power=clamp(tonumber(power) or .5,0,1)
    broken,final=broken==true,final==true
    local playerPos=g.player and g.player:point() or point
    local n=towardViewer(normal,playerPos+V(0,1.1,0)-point)

    local pushDir=-V(n.x,0,n.z)
    if pushDir.lengthSquared<.04 then
        local c=a.node.worldPosition
        pushDir=normXZ(c.x-playerPos.x,c.z-playerPos.z)
    else
        pushDir=pushDir:Normalized()
    end
    local nqInv=a.node.worldRotation:Inverse()
    local ld=nqInv*pushDir
    local planar=normXZ(ld.x,ld.z)
    local lp=nqInv*(point-a.node.worldPosition)
    local side=lp.x<-.35 and -1 or lp.x>.35 and 1 or 0

    local heavy=power>=.72
    local pause=broken and .09 or heavy and .06 or .03
    local motion=g.hero.carry.motion
    if kind=="sword" then
        motion.hitPause=pause
        g.report(("VH/CONTACT_BEAT strike=%s hold=%.3f"):format(motion.lastStrike,pause))
    end
    a.bash={age=0.,dx=planar.x,dz=planar.z,side=side,power=power,broken=broken,final=final,
        hold=pause,scale=kind=="bow" and (.55+.28*power) or 1.}
    -- Also drive Machine:pose's existing recoil rebound channel.
    a.recoil=0.
    a.side=side~=0 and side or a.side or 0.

    -- Visual beat is purely local, pooled and lifted toward the viewer.
    KeeperImpact.burst(g,kind,point,normal,power,broken,final)

    if g.sound then
        if kind=="sword" then
            g.sound:emit("clang",point,.56+.37*power,1.19-.38*power)
            if heavy and not broken then g.sound:emit("ratchet",point,.36,.72,.025) end
            g.sound:emit("scatter",point,.28+.24*power,1.14+.1*power,.03)
        else
            g.sound:emit("clang",point,.36+.28*power,1.44-.2*power)
            g.sound:emit("scatter",point,.14+.14*power,1.5,.02)
        end
        if broken then
            g.sound:emit("rupture",point,.86,.89)
            g.sound:emit("ratchet",point,.56,.8,.04)
        end
        if final then g.sound:emit("spring",point,.64,.72,.12) end
    end

    if g.orbit then
        local j=kind=="sword" and (heavy and .42 or .22) or .12+.11*power
        if broken then j=max(j,.54) end
        if final then j=max(j,.60) end
        g.orbit.jiggle=max(g.orbit.jiggle or 0.,j)
    end
    if g.report then
        g.report(string.format("VH/KEEPER_HIT kind=%s power=%.3f broken=%s final=%s dmg=%.0f wreck=%s at=%.2f,%.2f,%.2f",
            kind,power,tostring(broken),tostring(final),a.damage or 0.,tostring(a.wreck~=nil),point.x,point.y,point.z))
    end
end

-- Read-only signed minimum gap in metres between the real player capsule and
-- the nearest shell volume. Negative values mean penetration. Returns nil
-- only when either the player body or the Keeper body is missing. No logging.
function B.clearance(g)
    local a=crab(g)
    local p=g and g.player
    if not a or not p or not p.active or not p.root or not p.point then return nil end
    local base=p:point()
    if not base then return nil end
    local shapes=shapesOf(a)
    local _,sa,sb,r=capsuleFor(p)
    local m=math.huge
    for i=1,#shapes do
        local gap=obbCapsule(shapes[i],sa,sb,r)
        if gap<m then m=gap end
    end
    return m
end

return B
