-- The settings page. The title and the pause menu open the same one.
local UI=require "urhox-libs/UI"
local P=require "Game.Interface.Pen"
local C=require "Game.Interface.Controls"
local T=require "Game.Text"
local Keys=require "Game.Keys"
local Settings=require "Game.Settings"
local min,max,floor=math.min,math.max,math.floor
local width,height=980,700
local O={}
O.__index=O

local function round(x,step) return floor(x/step+.5)*step end
local function indexOf(list,item)
    for i,v in ipairs(list) do if v==item then return i end end
    return 1
end

-- A row shows text() and answers change(direction). A slider also has fraction() and slide(u).
local function choice(key,list,name)
    return {id=key,text=function() return name(Settings.value[key]) end,change=function(d)
        local i=(indexOf(list,Settings.value[key])-1+d)%#list+1
        Settings.set(key,list[i])
    end}
end
local function switch(key)
    return {id=key,text=function() return T(Settings.value[key] and "settings.on" or "settings.off") end,
        change=function() Settings.set(key,not Settings.value[key]) end}
end
local function slider(key,low,high,step,format)
    return {id=key,text=function() return format(Settings.value[key]) end,
        fraction=function() return (Settings.value[key]-low)/(high-low) end,
        slide=function(u) Settings.set(key,round(low+(high-low)*min(1.,max(0.,u)),step)) end,
        change=function(d) Settings.set(key,min(high,max(low,round(Settings.value[key]+d*step,step)))) end}
end
local function percent(x) return ("%d%%"):format(floor(x*100+.5)) end
local function times(x) return ("%.1f ×"):format(x) end

---@param g ArkSession
---@param actions table<string,function>|nil voyage actions, from the pause menu only
function O.new(g,actions)
    local self=setmetatable({g=g,tab=1,index=1,time=0.,opened=0.,actions=actions,note="",noteTime=0.},O)
    self.tabs={
        {id="picture",rows={
            choice("language",{"auto",table.unpack(T.languages)},function(v) return T(v=="auto" and "settings.auto" or "settings.lang_"..v) end),
            choice("fullscreen",{false,true},function(v) return T(v and "settings.fullscreen" or "settings.windowed") end),
            choice("limit",{0,30,60,90,120,144},function(v) return v==0 and T"settings.unlimited" or T("settings.fps",v) end),
            choice("quality",Settings.levels,function(v) return T("settings."..v) end),
        }},
        {id="sound",rows={slider("master",0.,1.,.05,percent),slider("music",0.,1.,.05,percent),slider("effects",0.,1.,.05,percent)}},
        {id="controls",rows={slider("look",.2,3.,.1,times),switch("invert"),slider("padLook",.2,3.,.1,times),switch("padInvert")}},
        {id="keys",keys=true,rows={}},
    }
    self.tabs[1].rows[2].label="window"
    self.tabs[3].rows[3].label,self.tabs[3].rows[4].label="pad_look","pad_invert"
    local keys=self.tabs[4].rows
    for _,action in ipairs(Keys.order) do
        keys[#keys+1]={id=action,action=action,text=function() return Keys.name(Keys.bound[action]) end}
    end
    keys[#keys+1]={id="keys_reset",text=function() return "" end,accept=function() Settings.set("keys",{}) end}
    if actions then
        local rows={}
        for _,id in ipairs({"recover","restart","to_title","quit"}) do
            if actions[id] then rows[#rows+1]={id=id,text=function() return "" end,confirm=id~="recover",accept=actions[id]} end
        end
        self.tabs[5]={id="voyage",rows=rows}
    end
    self:build()
    return self
end

local function rowRect(self,i)
    if self.tabs[self.tab].keys then
        local half=9
        return 40+450*((i-1)//half),150+50*((i-1)%half),432,44
    end
    return 120,164+66*(i-1),740,58
end

function O:build()
    self.layer=UI.Panel{width="100%",height="100%",position="absolute",top=0,left=0,
        alignItems="center",justifyContent="center"}
    C.art(self.layer,0,0,"100%","100%",function(v,w,h) P.band(v,0,0,w,h,P.oil,214) end)
    self.panel=UI.Panel{width=width,height=height}
    self.layer:AddChild(self.panel)
    C.art(self.panel,0,0,width,height,function(v) self:paint(v) end)
    for i,tab in ipairs(self.tabs) do
        local step=(width-120)/#self.tabs
        C.key(self.panel,"settings-"..tab.id,60+(i-1)*step,76,step-14,46,"tab",function() return T("settings."..tab.id) end,
            function() self:show(i) end,function() return self.tab==i end)
    end
    self.rows={}
    for i=1,18 do
        -- One widget per slot. It follows the open tab.
        local row
        row=C.art(self.panel,0,0,10,10,function(v,w,h) self:paintRow(v,w,h,i) end,{
            id="setting-"..i,cursor="pointer",
            onPointerEnter=function() if not self.listening and self.tabs[self.tab].rows[i] then self.index=i end end,
            onPointerDown=function(e) self:touch(i,e,row) end,
            onPointerMove=function(e) if self.drag==i then self:touch(i,e,row) end end,
            onPointerUp=function() self.drag=nil end,
            onPointerLeave=function() self.drag=nil end})
        self.rows[i]=row
    end
    self:show(1)
end

function O:show(tab)
    if self.listening then return end
    self.tab,self.index,self.pending=(tab-1)%#self.tabs+1,1,nil
    self.opened=self.time
    for i,row in ipairs(self.rows) do
        local on=self.tabs[self.tab].rows[i]~=nil
        row:SetVisible(on)
        if on then
            local x,y,w,h=rowRect(self,i)
            row:SetStyle({left=x,top=y,width=w,height=h})
        end
    end
end

function O:sound(name,gain,pitch)
    if self.g.sound then self.g.sound:emit(name,nil,gain,pitch) end
end

local track=300
function O:touch(i,e,widget)
    local row=self.tabs[self.tab].rows[i]
    if not row or self.listening then return end
    self.index=i
    local x,_,w=widget:GetAbsoluteRect()
    local right=x+w-26
    if row.slide and e.x>right-track-20 then
        self.drag=i
        row.slide((e.x-(right-track))/(track-70))
    elseif self.drag~=i then
        if row.change then self:change(e.x<right-track*.5 and e.x>right-track-20 and -1 or 1)
        else self:accept() end
    end
end

function O:change(d)
    local row=self.tabs[self.tab].rows[self.index]
    if row and row.change then
        row.change(d)
        self:sound("ripple",.12,1.2)
    end
end

function O:accept()
    local row=self.tabs[self.tab].rows[self.index]
    if not row then return end
    if row.action then
        self.listening,self.catch=row.action,nil
        SubscribeToEvent("KeyDown",function(_,data)
            if not data:GetBool("Repeat") then self.catch=data:GetInt("Key") end
        end)
        self:sound("spring",.14,1.1)
    elseif row.confirm and self.pending~=row.id then
        self.pending,self.pendingUntil=row.id,self.time+3.5
        self:sound("ripple",.14,.9)
    elseif row.accept then
        self.pending=nil
        self:sound("spring",.16,1.05)
        row.accept()
    elseif row.change then self:change(1) end
end

-- The next key pressed becomes the binding. Escape, or B on a pad, leaves it as it was.
---@param step MenuStep
function O:listen(step)
    local code=self.catch or step.back and KEY_ESCAPE
    if not code then return end
    UnsubscribeFromEvent("KeyDown")
    local swapped=code~=KEY_ESCAPE and Keys.assign(self.listening,code)
    if swapped and swapped~="menu" then
        self.note,self.noteTime=T("settings.taken",T("settings."..swapped)),3.
    end
    Settings.set("keys",Keys.changed())
    self:sound("spring",.16,1.2)
    self.listening,self.catch=nil,nil
end

---@param step MenuStep
---@return boolean closed
function O:update(dt,step)
    self.time=self.time+dt
    self.noteTime=max(0.,self.noteTime-dt)
    if self.pending and self.time>self.pendingUntil then self.pending=nil end
    if self.listening then self:listen(step) return false end
    if step.back then return true end
    if step.tab~=0 then self:show(self.tab+step.tab) end
    local tab=self.tabs[self.tab]
    local count=#tab.rows
    if step.y~=0 and count>0 then
        self.index=(self.index-1+step.y)%count+1
        self:sound("ripple",.083,1.28)
    end
    if step.x~=0 then
        if tab.keys then
            local other=self.index+9*step.x
            if other>=1 and other<=count then self.index=other end
        else self:change(step.x) end
    end
    if step.accept then self:accept() end
    return false
end

function O:paint(v)
    local tab=self.tabs[self.tab]
    P.title(v,width*.5,36,T"settings.title",34,P.paper,P.mid,5)
    P.fade(v,60,126,(width-120)*.5,1,P.gold,0,150)
    P.fade(v,width*.5,126,(width-120)*.5,1,P.gold,150,0)
    local note
    if self.noteTime>0. then note=self.note
    elseif self.listening then note=T"settings.press"
    elseif tab.id=="picture" and tab.rows[self.index].id=="quality" then note=T("settings.quality_note_"..Settings.value.quality)
    elseif tab.id=="controls" and self.index>2 and not Keys.pad() then note=T"settings.pad_none"
    elseif tab.id=="voyage" then note=T"settings.saved_at" end
    if note then P.label(v,width*.5,628,note,17,P.gold,P.mid,255,.6,false,width-120) end
    P.label(v,width*.5,672,T(Keys.device=="pad" and "settings.pad_hint" or "settings.hint"),15,P.mist,P.mid,240,.5,false,width-60)
end

function O:paintRow(v,w,h,i)
    local tab=self.tabs[self.tab]
    local row=tab.rows[i]
    if not row then return end
    local k=P.ease((self.time-self.opened-.02*i)/.22)
    local on=self.index==i
    local y=h*.5
    nvgSave(v)
    nvgGlobalAlpha(v,k)
    if on then
        P.fade(v,0,0,w,h,P.gold,46,8)
        P.band(v,0,6,2,h-12,P.gold,255)
    end
    P.line(v,14,h-.5,w-14,h-.5,P.note,54,1)
    local ink=on and P.sand or P.paper
    local pending=self.pending==row.id
    local name=T("settings."..(row.label or row.id))
    if tab.keys then
        P.label(v,18,y,name,17,ink,P.left,255,.4,false,w-170)
        if row.action then
            local waiting=self.listening==row.action
            local text=waiting and "..." or row.text()
            local cap=max(40,P.width(v,text,16,.7,true)+20)
            P.band(v,w-20-cap,y-15,cap,30,P.oil,225,3)
            P.box(v,w-20-cap,y-14,cap,28,waiting and P.mint or on and P.gold or P.note,waiting and 255 or 190,1.3,2.5)
            P.text(v,w-20-cap*.5,y-.5,text,16,waiting and P.mint or ink,P.mid,255,.7,true)
        end
    else
        P.label(v,22,y,pending and T"settings.sure" or name,20,pending and P.coral or ink,P.left,255,.8,on,row.change and 350 or w-60)
        local right=w-26
        if row.fraction then
            local u=row.fraction()
            local x=right-track
            P.band(v,x,y-1.5,track-70,3,P.note,96,1.5)
            P.band(v,x,y-1.5,(track-70)*u,3,on and P.gold or P.sand,240,1.5)
            P.dot(v,x+(track-70)*u,y,on and 8 or 6.5,on and P.gold or P.sand)
            P.label(v,right,y,row.text(),18,ink,P.right,255,.4)
        elseif row.change then
            local mid=right-track*.5
            P.label(v,mid,y,row.text(),19,ink,P.mid,255,.6,false,track-56)
            for side=-1,1,2 do
                local x=mid+side*(track*.5-6)
                for j=-1,1,2 do P.line(v,x-side*5,y+j*6,x+side*1,y,on and P.gold or P.note,on and 255 or 150,1.8) end
            end
        else P.kite(v,right-4,y,5,5,on and P.gold or P.note,on and 255 or 130) end
    end
    nvgRestore(v)
end
return O
