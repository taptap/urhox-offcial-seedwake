-- A17 破浪. Dimensions in the pilot's frame: +Z prow, +Y up. Moving parts are
-- baked in the frame of their bearing, including the four gores of each sail.
local K=require "_proc.Kit"
local M=require "_proc.Machining"
local V,Q=Vector3,Quaternion
local spec=require("Game.Species").Sailhart
local fair,cowl,hub,jack=M.fair,M.cowl,M.hub,M.jack
local beam,box,pipe,cable,ring=K.beam,K.box,K.pipe,K.cable,K.ring
local sin,cos,pi=math.sin,math.cos,math.pi
local skull=V(0,.177,.864)

local function trace(b,key,at,r,n,tint)
    local path={}
    for j=0,n do path[#path+1]=at(j/n) end
    K.add(b,key,TubeGeometry(path,n,r,6),V.ZERO,nil,tint)
end

-- A curled outer face, a dark return and a rolled metal hem. Both skins and
-- the fittings sample the same die so a change of camber cannot float a rivet.
local function press(b,key,s,die,r)
    local inset=V(s,.52,0)*r
    -- Sample different parts of the same enamel sheet, even on mirrored panels.
    local p=die(0,0)
    local offset=Vector2(p.x+.43*p.z,p.y-.37*p.z)
    for side=-1,1,2 do
        local g=PlaneGeometry(1,1,18,9)
        g:Deform(function(x,y)
            return die(.5+x*s*side,.5+y)+inset*(.83*side)
        end)
        g:ComputeVertexNormals():ScaleUVToMeters(1.04):TransformUV(Vector2(1,1),offset)
        local tint
        if side==1 then
            if key=="Nacre" then tint=Color(.695,.814,1) end
            if key=="Jet" then tint=Color(.86,.72,.62) end
        end
        b:Add(side==1 and key or "Alloy",g,{bone=b.boundJoint,color=tint})
    end
    for i=0,1 do
        trace(b,"Zest",function(t) return die(t,i) end,r,18)
        trace(b,"Zest",function(t) return die(i,t) end,r,10)
    end
end

local function stud(b,p,axis,r)
    pipe(b,"Carbon",p-axis*r*.64,p+axis*r*.68,r,12)
    pipe(b,"Zest",p+axis*r*.68,p+axis*r*.94,r*.84,12)
    pipe(b,"Alloy",p+axis*r*.93,p+axis*r*1.08,r*.47,6)
end

local function shoe(b,s)
    local axis=V(s,0,0)
    hub(b,V.ZERO,s,.107,.23,true)
    ring(b,"Zest",-axis*.116,.071,.009,20,axis)
    pipe(b,"Chrome",-axis*.113,-axis*.126,.052,12,.044)
    pipe(b,"Alloy",-axis*.125,-axis*.137,.031,6)
    fair(b,"Carbon",V(0,-.065,.035),.232,.193,.319,Q(18,0,0),.118)
    local function cuff(u,h)
        return V(s*(.123-.087*h*h+.018*sin(u*pi)),.059-.096*u+.04*sin(u*pi)+.093*h,-.139+.287*u+.027*h)
    end
    press(b,"Nacre",s,cuff,.008)
    local pin=axis*.132
    stud(b,pin,axis,.054)
    ring(b,"Zest",axis*.161,.057,.008,20,axis)
    local lug=axis*.134+V(0,-.099,.106)
    beam(b,"Alloy",pin,lug,.051,.075,.015)
    stud(b,lug,axis,.028)
    trace(b,"Carbon",function(t) return cuff(t,.04)+axis*.007 end,.01,14)
    for k=-1,1,2 do
        local p=V(k*.091,-.174,.156)
        local rot=Q(0,k*8,0)
        box(b,"Hose",p+V(0,0,.026),.154,.056,.449,.021,rot)
        fair(b,"Carbon",p+V(0,.049,.046),.167,.149,.459,rot,.095,-.156,.73)
        local function toe(u,h)
            local arch=sin(pi*u)
            return V(k*(.158+.026*u+.021*arch-(.144+.038*arch-.017*u)*h),
                -.159+.093*arch-.033*u^3+(.051+.042*arch-.037*u^5)*sin(pi*h)+.012*h,-.067+.483*u+.028*sin(pi*h))
        end
        press(b,"Alloy",k,toe,.007)
        local function claw(u,h)
            local t=.089+.852*u
            local rim=toe(t,0)
            local drop=(1.-h)*(.176+rim.y)
            return rim+V(k*(.009+.018*sin(pi*h)-.021*(1.-h)),-drop,.046*(1.-h)*(1.-u))
        end
        press(b,"Carbon",k,claw,.005)
        trace(b,"Alloy",function(t) return claw(t,.22)+V(k*.005,0,0) end,.009,13)
        for _,t in ipairs({.235,.694}) do
            pipe(b,"Alloy",claw(t,.987),claw(t-.043,.096),.017,8,.009)
            stud(b,claw(t,.635)+V(k*.006,0,0),V(k,0,0),.016)
        end
        local function shank(u,h)
            return toe(.157+.413*u+.092*h,h)+V(.009*k,.013+.014*sin(pi*u),0)
        end
        press(b,"Nacre",k,shank,.007)
        trace(b,"Chrome",function(t) return toe(.603+.369*t,.553)+V.UP*.009 end,.006,10)
        stud(b,shank(.721,.045),V(k,0,0),.014)
    end
end

local function gait(b,leg,i)
    local s,fore=leg.s,leg.fore
    local a=leg.upper --[[@as Vector3]]
    local v=leg.lower --[[@as Vector3]]
    local axis=V(s,0,0)
    K.joint(b,"Hip"..i)
    hub(b,V.ZERO,s,.208,.284,true)
    cowl(b,"Carbon",V.ZERO,a,.206,.182,.371,-.079)
    local elbow=a+axis*.105
    jack(b,axis*.116+V(0,0,fore and .154 or -.211),elbow,.057)
    for k=0,4 do
        local off=V(s*(.085+.019*k),0,fore and -.119 or .119)
        cable(b,k==1 and "Alloy" or "Hose",{off,off+a*.47-V.UP*(.173-k*.051),elbow},.021,13,7)
    end
    if fore then
        local clevis=axis*.174+V(0,0,-.095)
        local knuckle=elbow+axis*.038+V(0,.077,-.083)
        jack(b,clevis,knuckle,.039)
        pipe(b,"Chrome",axis*.154+V(0,0,.132),knuckle,.026,10)
        beam(b,"Alloy",knuckle,a+axis*.152+V(0,-.078,-.073),.048,.056,.01)
        jack(b,axis*.121+V(0,.035,.255),a+axis*.087+V(0,.068,.062),.034)
        stud(b,knuckle,axis,.044)
        M.vane(b,"Alloy",knuckle+V.UP*.106,a+axis*.111,.122,.043,.18,72)
    else
        local function tendon(t)
            return a*t+axis*(.123+.049*sin(t*pi))+V(0,-.254*sin(t*pi),.026)
        end
        trace(b,"Alloy",tendon,.029,16)
        jack(b,V(s*.119,-.304,-.087),a+axis*.097,.048)
        local clevis=tendon(.476)+V(0,-.055,.059)
        pipe(b,"Chrome",axis*.149,clevis,.033,12)
        pipe(b,"Alloy",clevis,a+axis*.053,.032,10)
        stud(b,clevis,axis,.051)
        M.valve(b,V(s*.181,-.179,.026),clevis+V(0,-.071,.016),V(.028*s,-.047,.046),axis,.071,"Nacre","Alloy")
        trace(b,"Zest",function(t) return tendon(t)+axis*.027 end,.009,16)
        -- The return cylinder pulls on the back arm of the hock, not on the pivot.
        local crank=a+V(.034*s,.134,-.115)
        local cap=crank+axis*.082
        beam(b,"Alloy",crank,a+axis*.064,.096,.119,.023)
        beam(b,"Carbon",crank,clevis-axis*.096,.068,.081,.019)
        hub(b,crank,s,.058,.132)
        jack(b,clevis-axis*.042,cap,.025)
        stud(b,cap,axis,.028)
        -- A bowed leaf ties the lower bellcrank to the outer face of the hock.
        local function leaf(t)
            return clevis*(1.-t)+(a+axis*.079)*t+V(.021*s,-.042*sin(pi*t),.052)
        end
        trace(b,"Alloy",leaf,.029,13)
        trace(b,"Chrome",function(t) return leaf(t)+axis*.025+V.UP*.014 end,.008,13)
        pipe(b,"Zest",leaf(.052),leaf(.134),.038,12)
        -- The supply lines turn across the heel rather than draping over the bearing.
        for j=0,2 do
            local function returnLine(t)
                local h=sin(pi*t)
                return (a+V(0,.067-.053*j,.021))*t+axis*(.078+.027*j+.062*h)
                    +V(0,-(.141+.038*j)*h,-.091*(1.-t))
            end
            trace(b,j==1 and "Alloy" or "Hose",returnLine,.019,15)
            pipe(b,"Zest",returnLine(.665),returnLine(.707),.022,10)
        end
    end
    K.joint(b,"Knee"..i)
    local bearing=fore and .141 or .127
    hub(b,V.ZERO,s,bearing,.257,true)
    for side=-1,1,2 do
        -- Flush inboard race: opposing knees pass each other in the tucked stride.
        local p=axis*(side*.131)
        ring(b,"Zest",p,bearing*.838,.013,28,axis)
        ring(b,"Chrome",p,bearing*.672,.008,26,axis)
        if side>0 then
            pipe(b,"Carbon",p,p+axis*.036,bearing*.82,24,bearing*.69)
            ring(b,"Zest",p+axis*.037,bearing*.711,.012,28,axis)
            pipe(b,"Zest",p+axis*.034,p+axis*.051,bearing*.525,10,bearing*.471)
            K.oval(b,"Chrome",p+axis*.051,.031,.055,.055)
            pipe(b,"Alloy",p+axis*.071,p+axis*.087,.029,6,.022)
            for j=0,5 do
                local slot=p+Q(60*j,axis)*V.UP*(bearing*.952)
                pipe(b,"Alloy",slot-axis*.012,slot+axis*.016,.014,6,.01)
            end
        else
            pipe(b,"Chrome",p,p-axis*.006,bearing*.454,10,bearing*.373)
        end
    end
    local out=V(0,v.z,-v.y):Normalized()
    if fore then
        -- Twin brake cylinders on opposite sides of a forged centre rail.
        beam(b,"Carbon",V.ZERO,v,.132,.118,.023)
        for k=-1,1,2 do
            local d=out*(k*.076)+axis*.066
            pipe(b,"Chrome",v*.067+d,v*.959+d,.047,20)
            pipe(b,"Alloy",v*.551+d,v*.767+d,.055,20,.054)
            pipe(b,"Carbon",v*.853+d,v*.966+d,.053,16,.044)
            for _,t in ipairs({.128,.512,.757}) do
                local p=v*t+d
                pipe(b,"Zest",p,p+v*.036,.067,16,.063)
                pipe(b,"Alloy",p-v*.024,p,.061,16)
                pipe(b,"Chrome",p+v*.036,p+v*.046,.061,16)
                pipe(b,"Carbon",p+v*.009,p+v*.016,.067,16)
            end
            jack(b,v*.125+d-axis*.154,v*.89+d-axis*.146,.035)
        end
        local function guard(u,h)
            return out*(.089+.085*h+.021*sin(pi*u))+v*(.122+.251*u+.079*h-.103*(1-u)^4*(1-h))+axis*(.108-.113*h*h+.03*sin(pi*u))
        end
        press(b,"Nacre",s,guard,.008)
        stud(b,guard(.265,.24),axis,.018)
        stud(b,guard(.827,.18),axis,.012)
        M.vane(b,"Nacre",v*.081-out*.131+axis*.077,v*.358-out*.121+axis*.102,.068,.027,.534,85*s)
        cable(b,"Hose",{axis*.104,v*.322+axis*.11,v*.904+axis*.092},.018,11)
        jack(b,v*.556-out*.118+axis*.052,v*.991-out*.071+axis*.088,.024)
    else
        jack(b,V.ZERO,v,.062)
        jack(b,-out*.084,v*.91,.032)
        local function spur(u,h)
            return v*(.849-.611*h-.107*u)+axis*(.094-.057*u^2)+out*(-.036+.087*u+.019*sin(h*pi)+.045*(1.-u)*sin(h*pi))
        end
        press(b,"Nacre",s,spur,.006)
        for _,t in ipairs({.206,.753}) do stud(b,spur(.19,t),axis,.014) end
        jack(b,v*.047-axis*.084,v*.837-axis*.071,.029)
        local heel=v*.69+axis*.082-out*.061
        local catch=axis*.075-out*.121+v*.114
        beam(b,"Alloy",catch,axis*.09,.054,.073,.014)
        jack(b,catch,heel,.024)
        stud(b,catch,axis,.022)
        stud(b,heel,axis,.032)
        pipe(b,"Zest",axis*.076+out*.045,v*.611+axis*.071,.011,10)
        pipe(b,"Jet",v*.737,v*.91,.074,12,.068)
        pipe(b,"Zest",v*.746,v*.776,.077,12)
        cable(b,"Hose",{out*.081,v*.66+out*.069,v},.022,14)
    end
    K.joint(b,"Hoof"..i)
    shoe(b,s)
end

-- Keep the original seat crown and 40 mm rolled pommel clear of the mounted sash.
local function saddlePad(b)
    local pad=SphereGeometry(1,40,20)
    local function rounded(a)
        if math.abs(a)<.00001 then return 0. end
        return a<0 and -((-a)^.616) or a^.616
    end
    pad:Deform(function(x,y,z)
        x,y,z=rounded(x),rounded(y),rounded(z)
        local along=.3625*z
        local t=math.max(0.,math.min(1.,(along-.040)/.146))
        local rise=.166*(.5*y*(1.-.0336*z)+.067*z*z)
        local roll=.040*t*t*(3.-2.*t)*(.5+.5*y)
        return .134*x*(1.-.24*z),rise-roll,along
    end)
    pad:ComputeVertexNormals()
    K.add(b,"Saddlery",pad,V(0,.3905,-.144))
end

local function tack(b,s)
    local function skirt(u,h)
        return V(s*(.309-.071*u+.052*sin(u*pi)-.082*h*h),
            .142-.105*sin(u*pi)+h*(.259+.024*sin(u*pi)),-.534+.738*u+.047*h)
    end
    press(b,"Saddlery",s,skirt,.008)
    trace(b,"Saddlery",function(t) return skirt(t,.78)+V(s*.012,0,0) end,.019,18,Color(.49,.41,.32))
    trace(b,"Zest",function(t) return skirt(t,.097)+V(s*.011,0,0) end,.003,18)
    for i=0,21 do
        local a=i/22
        local dx=V(s*.009,0,0)
        pipe(b,"Saddlery",skirt(a,.662)+dx,skirt(a+.029,.662)+dx,.004,5)
    end
    for i=0,5 do stud(b,skirt(.06+i*.174,.12),V(s,0,0),.012) end
    local function cinch(u,h)
        return V(s*(.344+.058*sin(pi*h)-.101*h^3),-.327+.635*h,-.409+.123*u+.08*h)
    end
    press(b,"Saddlery",s,cinch,.006)
    for _,u in ipairs({.112,.891}) do
        trace(b,"Saddlery",function(h) return cinch(u,h)+V(.008*s,0,0) end,.004,15,Color(.37,.22,.14))
    end
    for i=1,5 do stud(b,cinch(.5,.18+.099*i),V(s,0,0),.011) end
    local keeper=cinch(.5,.712)+V(s*.013,0,0)
    box(b,"Zest",keeper,.031,.118,.157,.014,Q(0,0,16*s))
    box(b,"Saddlery",keeper+V(s*.013,0,0),.029,.08,.121,.01,Q(0,0,16*s))
    stud(b,keeper+V(s*.026,0,0),V(s,0,0),.018)
    -- The current pilot wears a thicker sea boot. Tread top at -95 mm.
    local step=V(.559*s,-.1335,.037)
    beam(b,"Carbon",step+V(0,-.012,0),V(s*.315,-.073,.062),.061,.094,.018)
    box(b,"Alloy",step+V.UP*.008,.205,.061,.303,.014)
    box(b,"Zest",step+V(s*.103,.014,0),.021,.041,.281,.01)
    box(b,"Hose",step+V(0,-.008,-.148),.178,.053,.033,.012)
    for j=-2,2 do
        box(b,"Hose",step+V(.004*s,.034,j*.047),.159,.009,.019,.003)
    end
    -- D-shaped bow on the inside of the tread, open outboard for dismounts.
    local function bow(t)
        local h=sin(t*pi)
        return step+V(-s*(.088+.081*h),.017+.203*h,-.138*cos(pi*t)-.039*h)
    end
    trace(b,"Zest",bow,.017,24)
    local buckle=bow(.5)
    local strap=V(s*.243,.341,-.123)
    beam(b,"Saddlery",strap,buckle,.04,.064,.011)
    for _,p in ipairs({strap+(buckle-strap)*.44,buckle}) do
        box(b,"Zest",p,.046,.042,.077,.008)
        stud(b,p+V(s*.022,0,0),V(s,0,0),.012)
    end
    -- Cant the grips through the line between the four knuckles and palm.
    local axis=V(.061*s,.75,.658):Normalized()
    local at=V(.215*s,.808,.448)
    local stem=at-axis*.089
    local base=V(.252*s,.362,.324)
    local tip=at+axis*.079
    pipe(b,"Alloy",base,stem,.032,12,.021)
    pipe(b,"Chrome",base,base+(stem-base)*.296,.041,12,.034)
    pipe(b,"Zest",stem-axis*.007,stem+axis*.021,.026,14)
    pipe(b,"Saddlery",stem+axis*.017,tip,.0146,14)
    pipe(b,"Alloy",tip-axis*.019,tip+axis*.009,.0215,14)
    pipe(b,"Cerulean",tip+axis*.003,tip+axis*.011,.019,14)
    local guide=V(.30*s,.429,.521)
    cable(b,"Carbon",{base,guide,stem+V(s*.028,-.075,.075),stem},.009,10,6)
end

local function shoulder(b,s)
    local axis=V(s,0,0)
    local function shield(u,h)
        local rise=sin(pi*u)
        local lip=-.081+.138*rise-.291*u^4
        return V(s*(.504+.133*rise-.168*u^4+.155*h-.354*h*h),
            lip+h*(.414+.188*rise-.131*u),.263+1.046*u-.143*h*u+.066*h)
    end
    press(b,"Nacre",s,shield,.014)
    local function crest(u,h)
        local fold=math.abs(u-.228-.229*h)
        local ridge=math.max(0.,1.-math.abs(.635-.142*u-h)*3.2)
        return shield(.011+.743*u+.169*h,.167+.779*h+.067*sin(u*pi))+axis*(.081-.106*fold+.036*ridge)+V.UP*.027
    end
    press(b,"Nacre",s,crest,.011)
    trace(b,"Alloy",function(t) return crest(.228+.229*t,t)+axis*.009 end,.005,12)
    for _,t in ipairs({.065,.837}) do stud(b,crest(.228+.229*t,t),axis,.019) end
    local red=Color(.371,.128,.091)
    trace(b,"Nacre",function(t)
        return crest(.37+.068*sin(2*pi*t),.208+.126*cos(2*pi*t))+axis*.013
    end,.0065,24,red)
    trace(b,"Nacre",function(t) return crest(.164+.472*t,.154+.131*t)+axis*.014 end,.006,12,red)
    for _,p in ipairs({{.051,.18},{.838,.194},{.938,.68},{.264,.89}}) do
        stud(b,shield(p[1],p[2]),axis,.025)
    end
    -- The diagonal tie terminates on the stationary centre of the drum.
    local root=spec.sailRoot(s)
    local anchor=crest(.61,.163)+axis*.023
    local drive=root+axis*.129
    hub(b,anchor,s,.057,.067)
    local rod=anchor+axis*.036
    pipe(b,"Chrome",rod,drive,.019,12)
    pipe(b,"Zest",rod,rod+(drive-rod)*.384,.026,14,.022)
    pipe(b,"Alloy",root-axis*.215,root+axis*.12,.151,32)
    for k=-1,1,2 do
        local face=root+axis*(k*.103)
        ring(b,"Zest",face,.155,.017,36,axis)
        ring(b,"Chrome",face-axis*.033,.15,.008,32,axis)
    end
    -- Recess the vanes inside the double flange. Keep the tie proud of the face.
    pipe(b,"Hose",drive-axis*.015,drive,.124,32)
    K.lathe(b,"Zest",{{.155,-.014},{.153,.005},{.143,.009},{.126,.009},{.116,0}},drive,36,Q(V.UP,axis))
    for i=0,10 do
        local d=Q(360*i/11,axis)*V.UP
        local e=axis:CrossProduct(d)
        K.plate(b,"Zest",drive+d*.047-e*.019+axis*.019,drive+d*.121+axis*.008,
            drive+d*.121+e*.017+axis*.008,drive+d*.047+e*.013+axis*.019,axis*.017)
        if i%2==0 then stud(b,drive+d*.135+axis*.006,axis,.009) end
    end
    ring(b,"Chrome",drive+axis*.012,.063,.008,26,axis)
    pipe(b,"Zest",drive,drive+axis*.043,.071,24,.052)
    stud(b,drive+axis*.035,axis,.036)
    local heel=root+V(s*.051,-.183,-.276)
    pipe(b,"Zest",root,heel,.032,12)
    pipe(b,"Alloy",heel,crest(.791,.812),.026,12)
    stud(b,heel,axis,.039)
end

local function trunk(b)
    K.joint(b,"Hull")
    fair(b,"Carbon",V(0,-.041,-.018),.62,.572,1.936,Q(-2,0,0),-.03,.038,.71,24)
    fair(b,"Alloy",V(0,.006,-.855),.724,.69,.884,Q(-4,0,0),-.103,-.094)
    fair(b,"Carbon",V(0,.009,.713),.912,.899,1.109,Q(-6,0,0),-.13,-.036)
    for i=0,11 do
        local t=i/11
        local p=V(0,-.074-.035*t,-.46+1.295*t)
        local r=.248+.179*t+.037*sin(t*pi)
        ring(b,i%4==0 and "Alloy" or "Hose",p,r,.052,28,V(0,-.361,1),141,255)
    end
    for s=-1,1,2 do
        local function haunch(u,h)
            return V(s*(.408+.127*sin(u*pi)-.409*h*h),
                -.083+.17*u+.143*sin(pi*u)+h*(.229+.019*u+.092*sin(pi*u)),
                -1.541+.991*u+.087*h)
        end
        cowl(b,"Nacre",V(s*.158,.342,-.632),V(s*.119,.103,-1.244),.314,.127,.24,.52)
        cowl(b,"Jet",V(.283*s,.298,-.587),V(.323*s,-.274,-1.158),.248,.19,.32,.62)
        press(b,"Nacre",s,haunch,.012)
        stud(b,haunch(.164,.236),V(s,0,0),.023)
        for j=0,2 do
            local feed=V(s*(.289+.051*j),-.218,-1.19+.051*j)
            cable(b,j==1 and "Alloy" or "Hose",{feed,V(s*(.316+.049*j),-.049,-1.462+.043*j),
                haunch(.146,.198)+V(-s*.052,.015,0),haunch(.563,.363)-V.UP*.032},.031,17,8)
        end
        -- The belly ribs sweep down from the saddle and curl under the keel.
        for j=0,10 do
            local k=j/10
            local function rib(t)
                local r=.319+.159*k
                local angle=.54*pi*t
                local waist=r-.153*k*(1.-t)^3
                return V(s*(waist*cos(angle)+.074*sin(pi*t)),
                    .124*(1.-t)-r*sin(angle)-.084*t,-.493+.817*k+(.31+.084*k)*t-.092*sin(pi*t))
            end
            trace(b,j%3==0 and "Alloy" or "Hose",rib,.044,14)
            trace(b,"Chrome",function(t) return rib(t)+V(s*.033,-.023,.019) end,.008,14,Color(.38,.34,.31))
            if j==1 or j==8 then
                pipe(b,"Alloy",rib(.264),rib(.398),.049,12)
                pipe(b,"Zest",rib(.344),rib(.366),.052,12)
            end
        end
        cable(b,"Zest",{V(.334*s,.061,-.586),V(.405*s,.336,-.858),V(.23*s,-.151,-1.287)},.018,14)
        cable(b,"Alloy",{V(s*.311,.023,-.671),V(s*.339,-.141,-.16),V(s*.388,-.084,.296),V(s*.31,.242,.861)},.041,18,8)
        for j=0,3 do
            local p=V(s*(.196+.042*j),.198+.028*j,.316+.076*j)
            cable(b,j==3 and "Alloy" or "Hose",{p,p+V(0,.17,.276),V(s*.286,.494,1.037),spec.sailRoot(s)},.049,18,8)
        end
        -- The hoist runs over the crown of the shoulder, clear of the pilot's grip.
        for j=0,3 do
            local function lanyard(t)
                local arc=sin(pi*t)
                return V(s*(.434-.047*j-.067*arc),.368+.162*t+(.184+.012*j)*arc,.449+.768*t+.022*j)
            end
            trace(b,j%2==1 and "Alloy" or "Carbon",lanyard,.037,18)
            trace(b,"Chrome",function(t) return lanyard(t)+V(s*.019,.031,0) end,.005,18,Color(.64,.52,.39))
            pipe(b,"Zest",lanyard(.244),lanyard(.322),.046,14)
        end
        M.valve(b,V(s*.119,-.42,.711),V(.079*s,.094,1.266),V(s*.069,-.113,.133),V(s,-.27,.8),.177,"Nacre","Alloy")
        for j=0,2 do
            cable(b,j==1 and "Alloy" or "Hose",{V(s*.312,-.221+.093*j,.862),
                V(s*.39,-.096+.097*j,1.12),V(s*.337,.193+.047*j,1.258),spec.sailRoot(s)},.043,13,8)
        end
        shoulder(b,s)
        tack(b,s)
    end
    fair(b,"Saddlery",V(0,.295,-.132),.432,.151,.869,nil,.15,.64)
    saddlePad(b)
    fair(b,"Saddlery",V(0,.467,-.524),.499,.173,.145,Q(-26,0,0),.11,.11)
    cable(b,"Zest",{V(-.225,.428,-.521),V(0,.522,-.595),V(.225,.428,-.521)},.013,16)
    K.joint(b,"Tail")
    pipe(b,"Alloy",V.ZERO,V(0,-.196,-.477),.136,16,.077)
    for s=-1,1,2 do
        local p=V(s*.112,-.166,-.417)
        hub(b,p,s,.082,.108)
        local tip=V(.223*s,-.321-.144*s,-1.771+.082*s)
        M.valve(b,p,tip,V(s*.033,-.144,0),V(s,1,0),.068,"Alloy","Zest")
        M.vane(b,"Nacre",p+V.UP*.085,tip+V(0,.017,.174),.118,.037,.88,66*s)
        jack(b,p-V.UP*.071,p+(tip-p)*.582-V.UP*.085,.031)
    end
end

local function prow(b)
    K.joint(b,"Neck")
    cowl(b,"Carbon",V(0,-.024,0),skull,.501,.484,.254,.109)
    for s=-1,1,2 do
        local d=V(.128*s,0,0)
        jack(b,d+V(0,-.336,.137),skull+d+V(0,-.131,.024),.062)
        -- Armoured tendons climb from under the breastplate into the headstock.
        local axis=V(s,0,0)
        for i=0,7 do
            local k=i/7
            local function tendon(t)
                return V(s*(.286+.142*sin(t*pi)-.118*t^3+.02*sin(k*pi)),
                    -.373+.556*k+(.35-.267*k)*t+.203*sin(pi*t)*(.941-.473*k),
                    .29+.638*t-.207*k*(1-t))
            end
            trace(b,i%3==0 and "Hose" or "Carbon",tendon,.035,23)
            for j=-1,1,2 do
                trace(b,"Alloy",function(t)
                    local a=73*t+i
                    return tendon(t)+V(s*(.029+.009*cos(a)),.012*j+.009*sin(a),-.012*j)
                end,.006,49,Color(.68,.63,.58))
            end
            local collar=.744+.059*sin(2.116*i)
            pipe(b,"Alloy",tendon(collar),tendon(collar+.09),.038,12)
            pipe(b,"Zest",tendon(collar+.048),tendon(collar+.06),.041,12)
        end
        -- A separate load path from the throat to the windlass, outside the neck bundle.
        for i=0,3 do
            local function braid(t)
                return V(s*(.268+.172*sin(t*pi)+.069*t+.009*i),-.418+.067*i+.694*t,
                    .476-.046*i+.284*t-.058*sin(t*pi))
            end
            trace(b,"Carbon",braid,.029,19)
            trace(b,"Alloy",function(t) return braid(t)+axis*(.026+.005*sin(67*t)) end,.006,42)
        end
        local joint=V(s*.465,-.118,.555)
        jack(b,V(s*.269,-.361,.398),joint,.028)
        pipe(b,"Alloy",joint,skull+V(s*.296,-.229,-.096),.023,10)
        stud(b,joint,axis,.036)
    end
    K.joint(b,"Skull")
    fair(b,"Jet",V(0,-.067,.291),.566,.313,.88,Q(14,0,0),.326,-.168,.75,32)
    cowl(b,"Carbon",V(0,.023,-.123),V(0,-.317,.749),.438,.255,.373,.171)
    M.sheet(b,"Alloy",V(0,-.222,.661),.233,.151,.242,Q(33,0,0),.326,.009)
    M.sheet(b,"Carbon",V(0,-.267,.724),.168,.093,.181,Q(62,0,0),.367,.007)
    for s=-1,1,2 do
        local axis=V(s,0,0)
        local function brow(u,v)
            local z=-.218+1.073*u+.157*v*(1.-u)
            local y=.161-.21*u-.181*u^3+.156*v*(1.-.69*u)+.036*sin(pi*u)
            return V(s*(.343-.237*u^2)*(1.-v^1.47),y,z)
        end
        local function cheek(u,v)
            return V(s*(.312+.023*sin(pi*u)-.185*u^2+.034*v-.059*v*u),
                -.194-.177*u^3+(.191-.16*u)*v-.052*sin(pi*u)*v,-.012+.754*u-.267*(1.-u)^2*v)
        end
        local function beak(u,v)
            return V(s*(.183-.098*u+.035*v*(1-u)),-.217-.209*u+(.119+.081*u)*v,
                .552+.215*u+.081*u*v+.029*u*sin(pi*v))
        end
        press(b,"Nacre",s,brow,.012)
        press(b,"Nacre",s,cheek,.009)
        press(b,"Nacre",s,beak,.01)
        stud(b,beak(.294,.662),axis,.015)
        trace(b,"Carbon",function(t) return beak(.89,t)+axis*.008 end,.009,10)
        local hinge=V(s*.344,.092,-.071)
        stud(b,hinge,axis,.049)
        ring(b,"Zest",hinge+axis*.039,.05,.005,18,axis)
        pipe(b,"Alloy",hinge,cheek(.27,.7),.019,9)
        local function tab(t,h)
            return brow(.106+.321*t+.084*h,.022+.446*h)+axis*(.055-.039*h)+V.UP*(.021-.069*(1.-t)^2)
        end
        press(b,"Nacre",s,tab,.009)
        stud(b,tab(.21,.162),axis,.015)
        local p=V(s*.243,-.045,.459)
        M.lens(b,p,.055,Q(0,72*s,0))
        local function visor(u,h)
            local v=.029+.888*u+.073*h
            return brow(v,.519*h)+axis*(.04-.022*u) + V.UP*(.012+.027*h-.063*sin(u*pi))
        end
        press(b,"Nacre",s,visor,.008)
        local function jaw(u,h)
            return cheek(.117+.597*u,.72*h)+axis*(.032+.015*sin(pi*u))+V(0,-.025*(1.-u),-.077*(1.-u))
        end
        press(b,"Nacre",s,jaw,.008)
        stud(b,jaw(.254,.426),axis,.018)
        trace(b,"Zest",function(t)
            return V(s*(.296-.061*t),-.024-.089*t-.026*sin(t*pi),.195+.36*t)
        end,.007,15)
        trace(b,"Alloy",function(t) return visor(t,.96)+V.UP*.009 end,.006,18)
        trace(b,"Zest",function(t) return cheek(t,1)+axis*.009 end,.005,18)
        trace(b,"Alloy",function(t) return cheek(.175+.713*t,0)-V.UP*(.029*sin(pi*t)) end,.014,15)
        M.vane(b,"Nacre",cheek(.536,.16)-axis*.025,cheek(.11,0)+V(0,-.087,-.134),.106,.041,.87,79*s)
        pipe(b,"Alloy",beak(.942,.068),beak(.942,.927),.013,9)
        for _,u in ipairs({.067,.359,.893}) do stud(b,visor(u,.191),axis,.015) end
        stud(b,cheek(.157,.46),axis,.016)
        trace(b,"Alloy",function(t) return p+V(s*(.017+.024*t),-.059+.023*t*t,-.181*t) end,.012,14)
        trace(b,"Chrome",function(t) return brow(t,.711)+V.UP*.013 end,.006,20)
    end
end

local function sail(b,s)
    K.joint(b,s<0 and "PinnaL" or "PinnaR")
    local tip=spec.sailTip(s)
    -- Batten lengths decrease toward the shoulder. Each leech bites back
    -- into the cloth between consecutive tips while the spars stay continuous.
    local function cut(t,h)
        local bay=sin(4*pi*h)^2
        local notch=(.384-.174*h)*t^5*math.sqrt(bay)
        local bend=4*t*(1.-t)
        local span=1.-.758*h
        local bag=bay*bend*(.076+.008*sin(t*29.+h*11.))
        return V(tip.x*span*t+s*(.205*bend+bag-.48*notch),
            tip.y*t*(1.-.881*h)+(.576-.481*h)*bend-.083*h-.091*t*sin(pi*h)+.08*notch,
            tip.z*span*t+notch-.09*h+.039*bag)
    end
    for i=0,3 do
        local g=PlaneGeometry(1,1,48,12)
        g:Deform(function(x,y) return cut(.5+x,(i+.5-y)*.25) end)
        g:TransformUV(Vector2(1,-.25),Vector2(0,(i+1)*.25))
        b:Add("Windcloth",g:ComputeVertexNormals(),{bone=b.boundJoint})
        trace(b,"Saddlery",function(t) return cut(1,(i+t)*.25) end,.009,18)
    end
    for i=0,4 do
        local function spar(u) return cut(u,i*.25) end
        trace(b,"Alloy",spar,i==0 and .029 or .012,32)
        trace(b,"Zest",function(t) return spar(t)+V(s*.01,.006,0) end,.0045,30)
        pipe(b,"Alloy",spar(0),spar(.174),i==0 and .055 or .033,12,.021)
        pipe(b,"Zest",spar(.131),spar(.158),.032,12,.029)
        pipe(b,"Zest",spar(.945),spar(1),.019,10,.004)
        for j=1,5-i do
            local t=.18+.145*j
            pipe(b,"Zest",spar(t),spar(t+.011),i==0 and .033 or .015,10)
        end
    end
    -- Split leading rail with two slots for the running tackle.
    local function rail(t) return cut(t,0)+V(0,.094-.041*t,.072) end
    trace(b,"Alloy",function(t) return rail(.57*t) end,.019,23)
    trace(b,"Zest",function(t) return rail(.57*t)+V(s*.012,.012,0) end,.007,23)
    for _,t in ipairs({0,.136,.272,.454,.57}) do
        pipe(b,"Alloy",cut(t,0),rail(t),.031,10)
        stud(b,rail(t),V(s,0,0),.022)
    end
    pipe(b,"Alloy",rail(.57),cut(.66,0),.019,12)
    local axis=V(s,0,0)
    local heel,head=cut(.28,1),cut(.218,.25)
    pipe(b,"Zest",heel,heel+axis*.14,.028,12)
    pipe(b,"Zest",head,head+axis*.128,.028,12)
    jack(b,heel+axis*.131,head+axis*.122,.029)
end

-- Draw the overhanging skirts in hull coordinates but bind the whole stack
-- to the removable hatch. Releasing it exposes the original service cell.
local function louvre(b,i,s)
    K.joint(b,"Plate"..i)
    local part=spec.plates[i]
    local inv=part[3]:Inverse()
    b:Push(inv*(-part[2])-V(0,0,.426*part[4]),inv)
    local axis=V(s,0,0)
    local function flank(u,h)
        local bulge=sin(pi*u)
        local turn=(.063-.047*h)*(1.-u)^3+.044*(1.-h)^2*u
        return V(s*(.427+.309*bulge+.323*u-.479*u^13+.016*sin(pi*h)-.085*h^5),
            -.181+.075*bulge-.156*u+h*(.394+.271*u+.111*bulge)+(.194*(1-u)^3+.219*u^7)*(1.-h),
            -1.448+1.085*u+.059*h+turn)
    end
    press(b,"Jet",s,flank,.011)
    local function shell(u,h)
        return flank(.017+.627*u+.181*h,.676+.329*h+(.133*sin(pi*u)-.171*u^3)*(1-h)) + axis*(.047-.046*h^4) + V.UP*.025
    end
    press(b,"Nacre",s,shell,.012)
    local function lap(u,h)
        return flank(.459+.263*u+.154*h,.438+.27*h-.207*u*(1-h)+.043*sin(pi*u))+axis*.042
    end
    press(b,"Nacre",s,lap,.009)
    local function skirt(u,h)
        local rim=flank(.581+.294*u,.071*h)
        return rim+V(-s*(.061+.174*(1.-h)^2),.13*h-(.259-.141*u)*(1.-h),-.106*(1.-h)^2)
    end
    press(b,"Nacre",s,skirt,.009)
    stud(b,skirt(.12,.129),axis,.018)
    local function flange(u,h)
        local t=.668+.184*u+.068*h-.079*(1-h)^3+.024*sin(pi*h)
        return flank(t,.079+.59*h-.181*u*(1-h)^2)+axis*(.068+.016*sin(pi*u))
    end
    press(b,"Nacre",s,flange,.008)
    local function strap(u,h)
        return flank(.885+.052*u+.028*h,.04+.938*h)+axis*(.016+.019*sin(pi*u))
    end
    press(b,"Saddlery",s,strap,.005)
    for _,h in ipairs({.047,.701,.94}) do
        local p=strap(.5,h)
        pipe(b,"Alloy",p-axis*.054,p,.031,12)
        stud(b,p,axis,.024)
    end
    for _,t in ipairs({.139,.509,.871}) do stud(b,flange(.78,t),axis,.017) end
    for _,u in ipairs({.062,.424,.838}) do stud(b,shell(u,.138),axis,.021) end
    for _,u in ipairs({.101,.492,.826}) do stud(b,flank(u,.062),axis,.015) end
    stud(b,lap(.336,.278),axis,.024)
    trace(b,"Alloy",function(t) return flank(.019+.618*t,.262+.087*sin(pi*t))+axis*.012 end,.006,16)
    trace(b,"Zest",function(t) return flank(.395+.058*t,.034+.56*t)+axis*.01 end,.004,11)
    -- The rolled inner lip curls around the pressure cell, exposing its retainers below.
    for j=0,3 do
        trace(b,j==2 and "Alloy" or "Hose",function(t)
            return flank(t*.916,.044)+V(-s*(.056+j*.054),-.009-.036*sin(pi*t),0)
        end,.024,17)
    end
    for j=0,2 do
        trace(b,"Zest",function(t) return flank(.071+j*.051+.073*t,.155+.244*t)+axis*.013 end,.007,9)
    end
    b:Pop()
end

return function()
    local b=K.new()
    b:Bone("Hull",nil,spec.root)
    b:Bone("Neck","Hull",V(0,.165,.682))
    b:Bone("Skull","Neck",skull)
    b:Bone("PinnaL","Hull",spec.sailRoot(-1))
    b:Bone("PinnaR","Hull",spec.sailRoot(1))
    b:Bone("Tail","Hull",V(0,.24,-.947))
    b:Bone("Saddle","Hull",spec.seat)
    for i,leg in ipairs(spec.legs) do
        b:Bone("Hip"..i,"Hull",leg.hip)
        b:Bone("Knee"..i,"Hip"..i,leg.upper)
        b:Bone("Hoof"..i,"Knee"..i,leg.lower)
    end
    M.joints(b,spec.plates)
    trunk(b)
    prow(b)
    for s=-1,1,2 do sail(b,s) end
    for i,leg in ipairs(spec.legs) do gait(b,leg,i) end
    M.cells(b,spec.plates)
    louvre(b,1,-1)
    louvre(b,2,1)
    return M.skin(b,"Sailhart")
end
