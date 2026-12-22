-- Keepsakes have their own proximity and lifetime, never a quest gate.
local V,Q=Vector3,Quaternion
local sin,cos,min,max=math.sin,math.cos,math.min,math.max
local K={}
K.__index=K

K.memories={
    {"伞下旧照","西站浮灯","妈举着伞，伞骨顶住浪头。我躲在她身后，偷偷数那些发光的铆钉。"},
    {"封桥留影","东站汇光","铁蟹还托着旧灯。妈从伞柄抽出剑，一刀就切断了引向桥墩的缆索。"},
    {"红帆结","望船岬的花坡","爸教我打的结，拉紧就成了两片小帆。弓柄上还留着同样的红线。"},
    {"窗边的木凳","白穗尽头","我总嫌那张凳子太矮。现在站在这里，终于能看见爸当年看见的海。"},
    {"一张童画","灯室西廊","画上的船歪歪扭扭。妈竟把它压在值班簿底下，一直带到了这里。"},
    {"夜班名牌","铸厂西炉","旧铜牌背面刻着一行小字。小满接班，晴雨皆宜。"},
}
K.treasure={
    {"潮纹螺","西站钟壳下","海水推过螺口，像雾钟的余音。"},
    {"银鳞贝","东站鱼群外","贝壳里的微光跟着鱼群转向。"},
    {"深蓝珠","断拱下层","从海底往上看，天光只有这么大。"},
    {"珊瑚枝","沉没展厅入口","它从铜窗里长出来，和桥拱一样弯。"},
    {"月光贝","巨屏东廊","两扇贝壳，一扇留着一个月亮。"},
    {"航标石","暗河泵架之间","石头里有一粒蓝色的小灯。"},
}
K.lanterns={"草坡风灯","桥头雾钟","闸前雾钟","西礁珊瑚","中礁珊瑚","东礁珊瑚","西舷热灯","东舷热灯"}

function K.new(g,works)
    local self=setmetatable({items={},stars={},catch={}},K)
    local function add(kind,index,at,first,last,colour)
        local node=works:charm(kind..index,colour)
        local item={kind=kind,index=index,node=node,at=at,first=first,last=last}
        self.items[#self.items+1]=item
        if kind=="light" and index>6 then self.catch[index]=item end
    end
    -- Height samples are not available until the shore tile has streamed in.
    local function land(x,z) return V(x,0,z) end
    add("light",1,land(-21.75,-252.4),1,3,"Gold")
    add("light",7,V(-37.34,3.28,192.85),12,14,"Gold")
    add("light",8,V(-16.48,3.28,198.52),12,14,"Gold")
    add("memory",3,land(-20.6,-278.7),1,4,"Ivory")
    add("memory",4,land(-37.45,-243.3),1,4,"Ivory")
    add("memory",5,V(-33.6,-5.86,70.2),10,10,"Ivory")
    add("memory",6,V(-41.18,3.17,206.5),12,14,"Ivory")
    for i,at in ipairs({V(-40.5,-10.92,15.1),V(-10.25,-7.41,28.6),V(-27,-14.44,23.21),
        V(-21.3,-8.5,41.62),V(-17.52,-6.21,76.8),V(-27.47,-11.4,116.3)}) do
        add("sea",i,at,i<=4 and 7 or i==5 and 10 or 11,i<=4 and 9 or i==5 and 10 or 11,"Cerulean")
    end
    for i=1,8 do self.stars[i]=works:charm("Reunion"..i,"Gold") end
    self:reset()
    return self
end

function K:reset()
    self.seen={memory={},light={},sea={}}
    self.count={memory=0,light=0,sea=0}
    self.latest,self.time,self.near=nil,0.,nil
    self.photo,self.exposure=nil,0.
    for _,a in ipairs(self.items) do a.node.enabled=false end
    for _,n in ipairs(self.stars) do n.enabled=false end
end

function K:collect(g,kind,i)
    if self.seen[kind][i] then return end
    self.seen[kind][i]=true
    self.count[kind]=self.count[kind]+1
    local n=self.count[kind]
    local entry=kind=="memory" and K.memories[i] or kind=="sea" and K.treasure[i]
    self.latest=kind=="light" and "归航灯  "..n.." / 8    "..K.lanterns[i] or
        (kind=="memory" and "回忆  " or "珍藏  ")..n.." / 6    "..entry[1]
    self.time=3.7
    local j=g.journey
    if entry and j.line<=0 then j.subtitle,j.line=entry[3],4.75 end
    if g.sound then g.sound:emit("spring",nil,.37,1.+n*.069) end
    g.report(("VH/KEEPSAKE %s id=%d count=%d"):format(kind,i,n))
end
function K:memory(g,i)
    self:collect(g,"memory",i)
    self.photo,self.exposure=i,4.72
end

function K:update(g,dt)
    local j,p=g.journey,g.player
    local step,q,t=j.step,p:point()+V.UP*.94,g.age
    self.time=max(0.,self.time-dt)
    self.exposure=max(0.,self.exposure-dt)
    self.near=nil
    for i=1,2 do if g.homeward.lit[i] then self:collect(g,"light",1+i) end end
    for _,i in ipairs(g.dial.corals) do self:collect(g,"light",i+3) end
    local nearest=9.
    for _,a in ipairs(self.items) do
        local k,i=a.kind,a.index
        local hot=k=="light" and i>6
        local show=step>=a.first and step<=a.last and not self.seen[k][i] and not g.duel.active
        if hot then
            local valve=g.pressure.valves[i-5]
            show=show and valve and valve.opened or false
        end
        if i==6 and k=="memory" then show=show and g.pressure.count==3 end
        if show and a.first==1 and a.at.y==0 then
            if p.coast:IsCollisionReady(a.at) then
                a.at=V(a.at.x,p.coast:GetHeight(a.at)+1.16,a.at.z)
                if g.test then g.report("VH/ANCHOR "..k..i.." "..a.at:ToString()) end
            else show=false end
        end
        a.node.enabled=show
        if show then
            local fly=k=="light" and i==1 and 1.92 or .21
            local at=a.at+V(fly*sin(1.14*t+i),(.14+fly*.12)*sin(t*2.25+i),fly*cos(.87*t+i))
            a.node:SetWorldTransform(at,Q(0,t*54+35*i,11*sin(t*1.72)),k=="light" and 1.24 or .85)
            local d=(at-q).length
            local take=not hot and d<1.96 or hot and d<2.75 and g.hero.carry.blocking
            if take and g.hp>0 then
                self:collect(g,k,i)
                a.node.enabled=false
                g.fx:burst(p.submerged and "Sounding" or "Splice",at,.31)
            elseif d<nearest then
                nearest=d
                self.near={at=at,label=hot and "举伞接灯" or k=="light" and "追上风灯" or k=="memory" and "旧物" or "拾取海藏"}
            end
        end
    end
end

-- The crane can cut back through the ring. Use the final camera transform so
-- a lantern close to the lens never grows across the archer or the reticle.
function K:reunion(g)
    local eye=g.orbit.camera.node
    local origin,forward=eye.worldPosition,eye.worldDirection
    local t,u=g.age,min(1.,g.journey.timer*.55)
    for i,n in ipairs(self.stars) do
        if self.seen.light[i] then
            local a=.31*t+i*math.pi/4
            local r=3.33+sin(t+i)*.32
            local at=g.network.position+V(r*cos(a),.53+u*(1.11+.57*sin(t*1.67+i)),r*sin(a))
            local depth=(at-origin):DotProduct(forward)
            n.enabled=depth>1.12
            if n.enabled then n:SetWorldTransform(at,Q(0,28*t,0),min(1.,(depth-1.1)*.145)) end
        end
    end
end
return K
