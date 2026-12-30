-- Optional patrol songs. Every note names a real place and an action.
-- Each route can be played legato for a streak or taken at walking pace.
local V,Q=Vector3,Quaternion
local sin,cos,min,max,pi=math.sin,math.cos,math.min,math.max,math.pi
local K=require "Game.Keepsakes"
local Song={}
Song.__index=Song

-- The action behind each note. Notes without one are played by moving through them.
local keys={jump="jump",dive="boost",rise="jump",cut="fire",hold="aim",dash="boost"}
local scale={1.,1.12246,1.25992,1.49831,1.68179,2.}
-- Use the meadow ridge, the navigable space above the arch, and the
-- outside of the locking circle. None leads a player into the next act.
local routes={
    {
        {-33.,0,-247.,"run",1},{-39.,0,-257.,"jump",3},{-44.,0,-268.,"run",4},
        {-41.,0,-280.,"run",5},{-33.,0,-286.,"jump",6},{-23.,0,-282.,"run",5},
        {-19.,0,-268.,"run",4},{-22.,0,-255.,"jump",2},{-29.,0,-247.,"run",1},
    },
    {
        {-39.8,-9.18,16.7,"hush",4},{-35.2,-11.3,19.8,"dive",2},{-30.1,-12.8,21.7,"glide",1},
        {-26.,-13.2,23.4,"hush",2},{-21.8,-10.1,24.7,"rise",4},{-17.4,-7.2,26.6,"rise",5},
        {-13.2,-5.3,30.7,"glide",6},{-15.3,-8.4,27.4,"dive",5},{-20.,-8.1,23.8,"hush",3},
    },
    {
        {-32.,2.99,190.2,"hold",1},{-27.2,2.99,190.9,"dash",3},{-22.3,2.99,195.8,"cut",5},
        {-18.1,2.99,194.2,"cut",4},{-16.5,2.99,198.5,"hold",3},{-22.,2.99,204.,"dash",1},
        {-29.7,2.99,205.,"hold",4},{-34.2,2.99,202.5,"cut",5},{-37.34,2.99,192.85,"hold",6},
    }
}

-- The three phrases are a red cutter, a whale and the keeper's parasol.
-- Uneven spacing leaves air between the sails and between the open ribs.
local figures={
    {
        {-2.,-.54},{-1.62,-.66},{-1.22,-.69},{-.8,-.71},{-.4,-.72},{0,-.73},{.42,-.71},{.84,-.68},{1.25,-.64},{1.66,-.56},{2.04,-.43},
        {-1.58,-.98},{-1.15,-1.22},{-.67,-1.3},{-.18,-1.32},{.34,-1.31},{.83,-1.24},{1.27,-1.07},{1.66,-.81},
        {-1.42,-.23},{-1.14,.15},{-.86,.51},{-.61,.9},{-.33,1.3},{-.09,1.64},{-.1,1.21},{-.1,.73},{-.1,.28},{-.1,-.17},
        {.31,1.09},{.66,.71},{.97,.36},{1.24,-.03},{.87,-.12},{.45,-.16},
    },
    {
        {-2.24,.03},{-2.06,.46},{-1.68,.74},{-1.25,.89},{-.8,.94},{-.32,.89},{.08,.72},{.48,.49},{.89,.3},{1.27,.27},
        {1.54,.63},{1.98,.89},{2.4,.93},{2.14,.56},{1.93,.17},{2.21,-.19},{2.39,-.57},{1.95,-.48},{1.56,-.22},
        {1.2,-.24},{.84,-.5},{.42,-.75},{.02,-.95},{-.45,-1.05},{-.93,-1.05},{-1.39,-.96},{-1.83,-.79},{-2.17,-.47},
        {-1.55,.08},{-.51,-.47},{-.18,-.26},{.23,-.15},{-.8,1.35},
    },
    {
        {-2.,-.07},{-1.83,.34},{-1.59,.71},{-1.25,.99},{-.86,1.16},{-.43,1.28},{0,1.31},{.43,1.28},{.86,1.16},{1.25,.99},
        {1.59,.71},{1.83,.34},{2.,-.07},{1.68,.09},{1.35,.13},{1.,-.06},{.7,.12},{.36,.13},{0,-.06},
        {-.36,.13},{-.7,.12},{-1.,-.06},{-1.35,.13},{-1.68,.09},{-.68,.52},{-.38,.91},{.38,.91},{.68,.52},
        {0,1.68},{0,-.45},{0,-.85},{0,-1.25},{.28,-1.53},{.66,-1.43},{.72,-1.08},
    },
}
-- Keep the tower's central beam and the journal in the negative space.
local bearings={-4.68,3.94,10.29}
local beat,glowTime=.68,4.48

function Song.new(g,works)
    local self=setmetatable({notes={},dots={},spark={},ribbons={},score={}},Song)
    for zone,route in ipairs(routes) do
        local notes={}
        for i,t in ipairs(route) do
            notes[i]={at=V(t[1],t[2],t[3]),action=t[4],pitch=t[5]}
        end
        self.notes[zone]=notes
    end
    for k=1,18 do
        self.dots[k]=works:bead("NoteCrown",k%3==0 and "Gold" or "Cerulean")
        self.spark[k]=works:bead("NotePhrase",k%3==0 and "Ivory" or "Gold")
    end
    for i=1,3 do
        self.ribbons[i]={}
        for k=1,#figures[i] do self.ribbons[i][k]=works:flare("SailSong",i) end
    end
    self:reset()
    return self
end

function Song:hide()
    for _,n in ipairs(self.dots) do n.enabled=false end
    for _,n in ipairs(self.spark) do n.enabled=false end
end

function Song:release()
    self.pin,self.current,self.next,self.target,self.hint,self.hold,self.streak=nil,nil,nil,nil,nil,0.,0
    self.bestRun=0
    self.last=nil
    self:hide()
end
function Song:reset()
    self:release()
    self.progress,self.best,self.completed={0,0,0},{0,0,0},0
    self.time,self.tick,self.playing=0.,0,false
    self.message,self.remaining,self.exitNote=nil,0.,{}
    self.shown={}
    for _,row in ipairs(self.ribbons) do
        for _,n in ipairs(row) do n.enabled=false end
    end
end

function Song:save() return {progress=self.progress,best=self.best} end
function Song:load(_,data)
    for i=1,#routes do
        self.progress[i]=data.progress and data.progress[i] or 0
        self.best[i]=data.best and data.best[i] or 0
        if self.progress[i]==#routes[i] then self.completed=self.completed+1 end
        self.shown[i]=self.progress[i]>0
    end
end

function Song:zone(g)
    local j=g.journey
    if g.duel.active or g.hp<=0 or j.up or j.edge or g.player.riding then return end
    if j.step<=3 then return 1 end
    if j.step>=7 and j.step<=9 then return 2 end
    if j.step==13 then return 3 end
end

function Song:point(g,z,k)
    local obj=self.notes[z][k]
    if z==1 and obj.at.y==0 then
        local terrain=g.player.coast
        if not terrain:IsCollisionReady(obj.at) then return end
        obj.at=V(obj.at.x,terrain:GetHeight(obj.at)+1.08,obj.at.z)
    end
    return obj
end

function Song:start(g)
    local z=self:zone(g)
    if not z then return end
    if self.current then self:release() return end
    self:release()
    g.flowers.pin,g.flowers.track=0,false
    self.current=z
    self.next=self.progress[z]>=#routes[z] and 1 or self.progress[z]+1
    self.target=self:point(g,z,self.next)
    self.shown[z]=true
    self.remaining=0.
    g.report(("VH/COURSE start=%d note=%d"):format(z,self.next))
end

-- A selected note can be played by crossing it during the action. Never
-- capture raw keyboard state, so desk/handbook input remains isolated.
function Song:command(g,c)
    if self.pin and c.botany then self:release() c.botany=false return end
    local z=self:zone(g)
    if not z or self.current and self.current~=z then
        if self.current then self:release() end
        return
    end
    if c.botany and self.current then
        self:release()
        c.botany=false
        g.journey:notify("toast.song_left",1.66)
    end
end

function Song:note(g,step)
    local z=self.current
    local index=self.next
    local total=#routes[z]
    local fresh=self.progress[z]<total
    self.progress[z]=max(self.progress[z],index)
    self.streak=self.last and self.time-self.last<=5.8 and self.streak+1 or 1
    self.bestRun=max(self.streak,self.bestRun)
    self.best[z]=max(self.best[z],self.bestRun)
    self.last=self.time
    self.hold=0.
    if g.sound then g.sound:emit("spring",nil,.35,.74*scale[step.pitch]) end
    g.fx:burst(z==2 and "Sounding" or "Splice",step.at,.4)
    g:effect("engage",step.at)
    g.report(("VH/NOTE zone=%d step=%d streak=%d action=%s"):format(z,index,self.streak,step.action))
    if index==total then
        self.message={"song.finished","song."..z..".name",self.bestRun,total}
        self.remaining=4.6
        if fresh then self.completed=self.completed+1 end
        if g.journey.line<=0 then g.journey.subtitle,g.journey.line="song."..z..".answer",4.65 end
        if g.sound then
            for k=1,3 do g.sound:emit("spring",nil,.29,.74*scale[2*k],k*.21) end
        end
        g.report(("VH/COURSE finish=%d best=%d songs=%d"):format(z,self.best[z],self.completed))
        self:release()
    else
        self.next=index+1
        self.target=self:point(g,z,self.next)
    end
end

local function play(g,c,self,dt)
    local note=self.target
    local p=g.player
    local name=note.action
    local gap=note.at-(p:point()+V.UP*.94)
    local flat=gap.x^2+gap.z^2
    local near=flat<2.34^2 and math.abs(gap.y)<2.43
    if name=="jump" or name=="dash" then near=flat<3.53^2 and math.abs(gap.y)<3.8 end
    if not near then self.hold=0. return end
    if self.current==2 and not p.submerged then return end
    if name=="hush" or name=="hold" then
        local still=c.z==0 and c.x==0 and not c.up and not c.boost
        local valid=name=="hold" and g.hero.carry.blocking or name=="hush" and still
        self.hold=valid and min(1.,self.hold+dt/.67) or 0.
        return self.hold==1.
    elseif name=="glide" then return c.x~=0 or c.z~=0
    elseif name=="dive" then return c.boost
    elseif name=="rise" then return c.up
    elseif name=="cut" then return g.hero.carry.cut
    elseif name=="jump" then return p.jumping and not p.submerged
    elseif name=="dash" then return g.duel.dodge>0.
    else return true end
end

local function show(self,g,note)
    local eye=g.orbit.camera.node.worldPosition
    local at,t=note.at,self.time
    local v=eye-at
    if v.length<.1 then self:hide() return end
    local rim=Q(V.FORWARD,v:Normalized())
    local r=note.action=="jump" and 1.48 or note.action=="hush" and .97 or 1.18
    local edge=min(1.,max(0.,(v.length-.42)/2.))
    local lift=note.action=="jump" and 1.04 or 0.
    for k,bead in ipairs(self.dots) do
        local a=2*pi*k/#self.dots+t*.64
        local p=at+rim*V(cos(a)*r,sin(a)*r,0)+V.UP*lift
        local power=.78+.21*sin(t*5.-k*.73)
        bead.enabled=edge>.001
        if bead.enabled then
            local size=(k%3==0 and .133 or .079)*edge*power
            bead:SetWorldTransform(p,rim*Q(a*57.296,V.FORWARD),V(size*.74,size*1.67,size))
        end
    end
    -- Lead forward from the next note instead of drawing through the diver.
    local following=self:point(g,self.current,self.next%#routes[self.current]+1)
    for k,n in ipairs(self.spark) do
        local u=(k/18.+t*.48)%1.
        local line=following and following.at or at
        local p=at:Lerp(line,u*.63)+V.UP*(lift*(1.-u)+.47*sin(pi*u)+.11*sin(t*5.-u*12.))
        local width=sin(pi*u)
        n.enabled=(eye-p).lengthSquared>2.25
        if n.enabled then n:SetWorldTransform(p,Q(0,t*79.+k*17.,0),.021+.049*width) end
    end
end

local function songZone(g)
    local n=g.journey.step
    if n==3 and not g.player.riding then return 1 end
    if n==8 or n==9 then return 2 end
    if n==13 then return 3 end
end

function Song:update(g,dt,c)
    self.time=self.time+dt
    self.remaining=max(0.,self.remaining-dt)
    if g.duel.active then self.remaining=0 end
    if self.pin then self.pin=self:nearest(g,self.pin.page,self.pin.id) end
    self:warning(g)
    if self.current then
        local z=self:zone(g)
        if self.current~=z then self:release() return end
        local note=self.target or self:point(g,z,self.next)
        self.target=note
        if note then
            if self.last and self.time-self.last>5.8 then self.streak=0 end
            if play(g,c,self,dt) then self:note(g,note) end
            if self.current and self.target then
                local action=self.target.action
                self.hint,self.key="song."..action,keys[action]
                -- Whoever keeps the bow in hand has to change over first.
                if (action=="cut" or action=="hold") and g.duel.slot~=2 then self.hint,self.key="song.sword","sword" end
                show(self,g,self.target)
            end
        end
    elseif g.journey.up then
        self:finale(g)
    else
        local z=songZone(g)
        if z and not self.shown[z] and not self.pin and not g.flowers.track and self.remaining<=0
            and g.journey.timer>1.1 and not g.player.aiming and not g.duel.melee then
            self.shown[z]=true
            self.message={"song.offer","song."..z..".name"}
            self.remaining=4.4
        end
    end
end

function Song:replyLength()
    for i=#routes,1,-1 do
        if self.progress[i]==#routes[i] then return glowTime+(i-1)*beat end
    end
    return 0.
end

-- The three acquired phrases answer on the same rhythm as the old ship
-- signal. Nothing is shown on a bare route, and the player keeps the camera.
function Song:finale(g)
    local j=g.journey
    if self.completed==0 or not j.reply then return end
    local t=j.timer-j.reply
    local step=math.floor(t/beat)+1
    if self.tick~=step and step<=3 then
        self.tick=step
        if self.progress[step]==#routes[step] and g.sound then
            for k=1,3 do
                g.sound:emit("spring",nil,.26,.74*scale[routes[step][k*3][5]],(k-1)*.15)
            end
        end
    end
    local length=self:replyLength()
    if t>length and not self.playing then return end
    self.playing=t<=length
    local frame=Q(j.replyHeading or 165.7,V.UP)
    local width=min(1.,graphics.width*9./max(1.,graphics.height*16.))
    for i,row in ipairs(self.ribbons) do
        local age=t-(i-1)*beat
        local on=self.progress[i]==#routes[i] and age>=0 and age<glowTime
        local a=min(1.,max(0.,age/1.31))
        local size=on and min(1.,age*4.,(glowTime-age)*1.17)*(.37+.63*a) or 0.
        for k,node in ipairs(row) do
            node.enabled=on and size>.002
            if node.enabled then
                local u=(k-1)/(#row-1)
                local shape=figures[i][k]
                local x=(bearings[i]+shape[1]*.94)*width
                local y=7.03+.29*age+shape[2]*.94+(i==2 and .58 or 0.)+.045*sin(k*.31+.81*age)
                local position=V(x,y,11.8+2.4*a)
                local origin=V(1.7*cos(u*pi*2),1.67,1.7*sin(u*pi*2))
                local point=g.network.position+frame*(origin:Lerp(position,a))
                local ray=g.orbit.camera.node.worldPosition-point
                if ray.length>.12 then
                    node:SetWorldTransform(point,Q(V.UP,ray:Normalized()),.78*size*min(1.,ray.length/5.))
                else node.enabled=false end
            end
        end
    end
end

-- Dynamically query things still reachable in the current area. This
-- never moves a pickup or claims one for looking it up in the book.
function Song:nearest(g,page,only)
    local p,j=g.player,g.journey
    if j.up or g.duel.active or g.hp<=0 or j.edge or p.hold>0 then return end
    local best,distance=nil,math.huge
    local here=p:point()+V.UP*.94
    local function try(id,at,title,action)
        if only and id~=only then return end
        local gap=at-here
        if gap.lengthSquared<distance then
            best={id=id,at=at,name=title,action=action,page=page}
            distance=gap.lengthSquared
        end
    end
    local wanted=({"light","memory","sea"})[page]
    local k=g.keeps
    for _,a in ipairs(k.items) do
        if a.kind==wanted and a.node.enabled and not k.seen[a.kind][a.index] then
            local id=a.kind..a.index
            if page==1 then
                try(id,a.node.worldPosition,K.title(a.kind,a.index),a.index==1 and "trail.chase" or "trail.catch")
            else try(id,a.node.worldPosition,K.title(a.kind,a.index),"trail.pick") end
        end
    end
    if page==1 and j.step>=7 and j.step<=9 and g.dial.first~=0 then
        for i,at in ipairs(g.dial.fans) do
            if not g.dial.visited[i] then try("reef"..i,at+V.UP*3.3,"lantern."..(i+3),"trail.reef") end
        end
    end
    local s=g.signals
    if s.armed then
        for _,a in ipairs(s.lamps) do
            local id=a.id
            local bell=id:sub(1,4)=="bell"
            local photo=id:sub(1,6)=="memory"
            local offers=a.side and (page==4 or page==1 and bell or page==2 and photo)
            if offers and not s.lit[id] and j.step>=a.first and j.step<=a.last then
                local available=not photo or g.dial.received[tonumber(id:sub(-1))]
                if j.step==12 and id=="flower5" then available=g.pressure.count==3 end
                if a.rotor and here.z>a.at.z+7.8 then available=false end
                if available then
                    local picked=a.flower and g.flowers.saved[a.flower]
                    try(id,a.at,picked and "lamp.flower_guide" or a.title,bell and "trail.bell" or "trail.shoot")
                end
            end
        end
    end
    return best
end
function Song:select(g,page)
    if self.current and page==5 or self.pin and self.pin.page==page then
        self:release()
    elseif page==5 then
        if not self:zone(g) then return end
        self:start(g)
    else
        local nextPin=self:nearest(g,page)
        if not nextPin then return end
        self:release()
        self.pin=nextPin
        g.flowers.track,g.flowers.pin=false,0
        g.report("VH/TRAIL pin="..nextPin.id)
    end
    if g.sound then g.sound:emit("ripple",nil,.24,1.15) end
    return true
end

function Song:warning(g)
    -- Only hint once. Missed optional objectives never block departure.
    local j,k,s=g.journey,g.keeps,g.signals
    local step=j.step
    if self.current or self.pin or self.exitNote[step] or self.remaining>0 or j.line>0 or g.keeps.exposure>0 or
        j.visible>0 or g.duel.active or s.drawing or g.player.aiming then return end
    local msg
    if step==3 and g.adjacent<6.3 and not self.shown[1] then return end
    if step==3 and g.adjacent<6.3 and (not k.seen.memory[3] or not k.seen.memory[4] or not k.seen.light[1]) then
        msg="song.warn_mount"
    elseif step==5 and g.homeward.count<3 and j.gust==0 then
        msg="song.warn_gate"
    elseif (step==8 or step==9) and (#g.dial.corals<3 or not k.seen.memory[1] or not k.seen.memory[2]) then
        msg="song.warn_core"
    elseif step==13 and (not k.seen.memory[6] or not k.seen.light[7] or not k.seen.light[8]) then
        msg="song.warn_lift"
    end
    if msg then
        self.exitNote[step]=true
        self.message=msg
        self.remaining=4.
    end
end
return Song
