-- A channel cutter, its two tenders and two pairs of fog bells. All distances in metres;
-- the waterline is y=0 and the bowsprit points down local +Z.
local K=require "_proc.Kit"
local V,Q,C=Vector3,Quaternion,Color
local box,pipe,ring,cable=K.box,K.pipe,K.ring,K.cable
local sin,pi=math.sin,math.pi

-- The same station curve cuts the strakes, deck, gunwales and stanchions.
local function sheer(t,side)
    local width=2.38*(.72+.28*sin(pi*math.min(.5,t))-.995*t^3.32)
    return V(side*width,1.37+.43*(1-t)^5+1.01*t^5,15.7*t-7.25)
end

local function plank(p,t,flare)
    return p.x*(1-.91*flare^2.9),p.y-(1.42+p.y)*flare,p.z-(2*t-1)*1.04*flare
end

-- Match the existing pressure field exactly at and below the waterline.
-- Above it, the forebody flares into two cutwaters and the afterdeck steps down.
local function shell(t,h,s)
    local base=sheer(t,s)
    local f=base.y/(base.y+1.42)
    if h<0 then
        local x,y,z=plank(base,t,f-h*(1-f))
        return V(x,y,z)
    end
    local x,_,z=plank(base,t,f)
    local knuckle=math.min(1.,h/.67)
    local beam=s*(2.13+1.19*sin(pi*t)^.85)*(1-t^7.5)
    local rise=1.77+.13*sin(pi*t)+1.44*t*t+.24*t^8
    local fore=math.max(0,t-.47)/.53
    return V(x+(beam-x)*knuckle-.135*beam*math.max(0,h-.67),
        h*rise,z+h*(-1.83+3.27*t+.99*fore^3))
end

local function panel(b,mat,color,nu,nv,point)
    local sheet=PlaneGeometry(1,1,nu,nv)
    sheet:Deform(function(x,y)
        local p=point(x+.5,y+.5)
        return p.x,p.y,p.z
    end)
    K.add(b,mat,sheet:ComputeVertexNormals(),V.ZERO,nil,color)
end

local function sweep(b,mat,fn,lo,hi,r,n)
    local p={}
    for j=0,n do p[#p+1]=fn(lo+(hi-lo)*j/n) end
    cable(b,mat,p,r,n*2,7)
end

local pearl=C(.996,.947,.816)
local oxide=C(.67,.048,.022)
local garnet=C(.215,.027,.022)
local glass=C(.012,.045,.071)
local ivory=C(.734,.682,.578)
local graphite=C(.045,.061,.074)

-- Roof equipment follows the sloping crown. Leave the central passage clear
-- for the lower spar when the membrane closes inboard.
local function instrumentDeck(b,point)
    local function line(k,rise,pad)
        return function(u) return point(k,u,pad)+V.UP*rise end
    end
    for _,k in ipairs({6,11}) do
        sweep(b,"Zest",line(k,.012,.037),0.,1.,.034,48)
        sweep(b,"Alloy",line(k,-.064,.012),0.,1.,.052,48)
    end
    -- Thin tapered stone-red brows above the two rows of glazing.
    for _,k in ipairs({6,12}) do
        panel(b,"Nacre",oxide,72,1,function(u,v)
            return point(k,u,.049)+V.UP*(.112*v-.026)
        end)
    end
    local function roof(x,z)
        return V(x,4.81+.061*(z+2.52)-.087*x*x,z)
    end
    for side=-1,1,2 do
        -- Banks of pitched blue-black louvers. The bright edges are the
        -- rolled lips of the fins catching direct and reflected skylight.
        local function fin(u,v)
            local t=side>0 and u or 1-u
            local z=-4.21+v*3.40
            local x=side*(.154+t*(.78+.248*sin(pi*v)-.216*v))
            return roof(x,z)
        end
        panel(b,"Alloy",nil,4,16,function(u,v) return fin(u,v)+V.UP*.042 end)
        for i=0,8 do
            local a,c=i/9,(i+1)/9
            local p,q=fin(0,a),fin(1,a)
            K.plate(b,"Nacre",p+V.UP*.116,q+V.UP*.116,fin(1,c)+V.UP*.052,
                fin(0,c)+V.UP*.052,V.UP*.058,i==4 and oxide or glass)
            pipe(b,"Zest",p+V.UP*.118,q+V.UP*.118,.016,6)
        end
        for _,u in ipairs({0,1}) do
            sweep(b,"Zest",function(t) return fin(u,t)+V.UP*.115 end,0.,1.,.032,10)
        end
        -- Visor supports land on the lower sill. Three longer struts follow
        -- the aft sweep of the two storeys, with ivory outer cappings.
        for _,u in ipairs({.166,.241,.303}) do
            local toe=point(3,side*(u-.022),.056)
            local head=point(7,side*u,.048)
            K.strut(b,"Alloy",toe,head,.136,.17,.032)
            pipe(b,"Zest",toe+V(-side*.065,0.,0.),head+V(-side*.065,0.,0.),.033,8)
            K.oval(b,"Nacre",toe,.113,.108,.136,nil,ivory,8)
        end
        -- Folded flare canisters strapped to the aft end of the promenade.
        local cradle=V(side*2.24,2.62,-5.44)
        local offset=V(side*.22,0.,1.)
        local a,c=cradle-offset*.83,cradle+offset*.83
        pipe(b,"Alloy",a,c,.223,14)
        for i=0,2 do
            local t=.05+i*.304
            local p,q=a:Lerp(c,t),a:Lerp(c,t+.258)
            pipe(b,"Nacre",p,q,.248,14)
            pipe(b,"Zest",p,p:Lerp(q,.117),.261,12)
        end
        for p=0,1 do
            local at=a:Lerp(c,.081+.84*p)
            K.strut(b,"Alloy",at-V(side*.33,.22,0),at+V(side*.14,-.21,0),.13,.14,.028)
            ring(b,"Hose",at,.248,.031,14,offset:Normalized())
        end
    end
    -- A low hatch between the forward windows and the first bank of louvers.
    local hatch=V(0,4.854,-.432)
    box(b,"Alloy",hatch,.94,.108,.65,.043,Q(-6,V.RIGHT))
    box(b,"Nacre",hatch+V.UP*.066,.84,.092,.55,.035,Q(-6,V.RIGHT),ivory)
    for s=-1,1,2 do
        local p=hatch+V(s*.275,.119,0)
        cable(b,"Zest",{p-V.FORWARD*.149,p+V.UP*.064,p+V.FORWARD*.149},.023,7,5)
    end
    -- Compact weather radar, its supporting yoke, two whips and a wind vane.
    local hub=V(0,4.66,-4.64)
    pipe(b,"Alloy",hub-V.UP*.13,hub+V.UP*.17,.47,20,.29)
    ring(b,"Zest",hub+V.UP*.135,.324,.035,24)
    pipe(b,"Nacre",hub+V.UP*.13,hub+V.UP*.41,.225,14,.14)
    for s=-1,1,2 do
        local p=hub+V(s*.67,.53,-.066)
        K.strut(b,"Alloy",hub+V(.15*s,0,.26),p,.093,.142,.029)
        K.strut(b,"Zest",p,hub+V(s*.17,.87,-.185),.062,.067,.018)
        pipe(b,"Alloy",p,p+V(.158*s,.78,-.28),.022,7,.009)
        local boom=hub+V(s*.195,.684,-.062)
        pipe(b,"Zest",boom,boom+V(.38*s,0,0),.053,8)
        K.oval(b,"Nacre",boom+V(.41*s,0,0),.136,.091,.112,nil,oxide,9)
    end
    local axle=hub+V(0,.987,-.17)
    K.strut(b,"Alloy",hub+V.UP*.71,axle,.12,.12,.042)
    pipe(b,"Zest",axle-V.FORWARD*.41,axle+V.FORWARD*.56,.033,8)
    K.plate(b,"Nacre",axle+V(0,.028,-.11),axle+V(0,.243,-.45),
        axle+V(0,.186,-.61),axle+V(0,-.09,-.48),V(.038,0,0),oxide)
end

-- An enclosed observation deck below the wing pivot. Each station gives
-- height, half beam, forward point and transom. The bow wraps under the visor.
local function bridge(b)
    local stations={
        {1.70,2.43,3.82,-7.82},
        {2.48,2.49,3.46,-7.51,"Nacre",pearl},
        {2.73,2.46,3.21,-7.49,"Nacre",ivory},
        {2.84,2.35,3.02,-7.28,"Alloy"},
        {3.42,2.19,1.46,-6.75,"Nacre",glass},
        {3.52,2.53,2.34,-7.22,"Nacre",oxide},
        {3.61,2.60,2.49,-7.38,"Nacre",ivory},
        {3.81,2.32,2.05,-6.86,"Nacre",pearl},
        {3.90,1.94,1.86,-6.26,"Alloy"},
        {4.34,1.65,.47,-5.74,"Nacre",glass},
        {4.43,1.89,1.27,-6.06,"Zest"},
        {4.52,1.92,1.32,-6.10,"Nacre",pearl},
        {4.73,1.21,.23,-5.33,"Nacre",pearl},
        {4.80,.03,-2.06,-2.43,"Nacre",ivory}
    }
    local function point(k,u,pad)
        local h,r,front,back=table.unpack(stations[k])
        local a=-2*pi*u
        local x,z=sin(a),math.cos(a)
        local function round(v) return (v<0 and -1 or 1)*math.abs(v)^.72 end
        local t=.5+.5*round(z)
        return V(round(x)*(r+(pad or 0))*(1.09-.27*t),
            h+(.38*t-.28)*(k>7 and 1.46 or .86),back+(front-back)*t)
    end
    for j=2,#stations do
        local a=stations[j]
        panel(b,a[5],a[6],72,3,function(u,v) return point(j-1,u):Lerp(point(j,u),v) end)
    end
    for _,k in ipairs({4,9}) do
        -- Set dark, continuous recessed glass between angled structural mullions.
        for j=0,23 do
            local t=(j+.14)/24
            local a,c=point(k,t,.046),point(k+1,t+.008,.047)
            pipe(b,"Alloy",a,c,.034,7)
            if j%3==1 then pipe(b,"Zest",a,a:Lerp(c,.43),.039,7) end
            -- Individual occupied cabins, behind a deep brow. Daylight
            -- uses smoked glass in these slots, dusk restores warm interiors.
            if (j%5~=2 and k==4) or (k==9 and j%3==0) then
                panel(b,"Gold",nil,5,2,function(u,v)
                    local a0=t+(.10+.74*u)/24
                    local h=.205+v*.545
                    return point(k,a0,.028):Lerp(point(k+1,a0+.008,.03),h)
                end)
            end
        end
        for s=-1,1,2 do
            for j=0,6 do
                local u=.16+j*.035
                local function p(v)
                    local t=s*v
                    return point(k,t,.027):Lerp(point(k+1,t,.027),.28)
                end
                pipe(b,"Zest",p(u),p(u+.019),.023,6)
            end
        end
    end
    instrumentDeck(b,point)
    -- Instruments and a compact search antenna on the aft crown.
    local mount=V(0,4.59,-4.62)
    pipe(b,"Alloy",mount-V.UP*.29,mount+V.UP*.91,.172,14,.056)
    pipe(b,"Zest",mount+V.UP*.44,mount+V.UP*.62,.18,12,.116)
    K.oval(b,"Nacre",mount+V.UP*.87,.158,.19,.158,nil,pearl,12)
    K.strut(b,"Alloy",mount+V(.44,.46,.04),mount+V(-.44,.46,.04),.075,.093,.021)
    for s=-1,1,2 do
        local a=V(1.51*s,3.69,-5.04)
        pipe(b,"Alloy",a,a+V(.14*s,1.29,-.63),.031,7,.014)
    end
end

-- A service pontoon at the stern. Use the actual transom and deck
-- station curves so the fittings stay on the ship when it heels.
local function sternGear(b)
    for s=-1,1,2 do
        local rail={}
        for i=0,3 do
            local p=V(s*1.106,1.68+i*.156,-8.62+.261*i)
            pipe(b,"Zest",p-V(.33*s,0,0),p,.025,6)
            if i==0 or i==3 then
                pipe(b,"Alloy",p,p+V.UP*.622,.042,7)
                rail[#rail+1]=p+V.UP*.622
            end
        end
        pipe(b,"Zest",rail[1],rail[2],.037,7)
        local ringPos=V(s*1.58,2.348,-8.137)
        local normal=V(s*.22,0,-1):Normalized()
        ring(b,"Nacre",ringPos,.342,.093,24,normal)
        local align=Q(V.FORWARD,normal)
        for j=0,3 do
            local q=align*Q(j*90+8,V.FORWARD)
            K.add(b,"Nacre",TorusGeometry(.342,.104,7,6,.81),ringPos,q,oxide)
        end
        ring(b,"Hose",ringPos,.484,.019,23,normal)
        for j=0,2 do
            local at=ringPos+V(.0,.29-j*.25,.136)
            pipe(b,"Alloy",at,at+V(s*.43,0,0),.028,7)
        end
        local davit=V(s*1.68,1.87,-7.48)
        pipe(b,"Alloy",davit,davit+V(.23*s,1.16,.19),.074,9,.052)
        local p=davit+V(.24*s,1.37,-.09)
        pipe(b,"Zest",davit+V(.10*s,.52,0),p,.043,8)
        K.oval(b,"Nacre",p,.115,.143,.12,nil,oxide,9)
        cable(b,"Hose",{p,p+V(s*.084,-.38,-.36),ringPos+V.UP*.26},.025,12)
        pipe(b,"Alloy",p,p+V(s*.09,.58,-.05),.029,7,.017)
        -- Shallow louvred access doors framed by the companionway rail.
        local z=-7.09
        box(b,"Alloy",V(.69*s,2.52,z),.52,.68,.133,.052)
        for j=1,4 do
            box(b,"Nacre",V(.69*s,2.27+j*.115,z-.077),.43,.074,.06,.016,Q(18,V.RIGHT),ivory)
        end
    end
end

local function foreGear(b,s,chin)
    local function trim(u,v,d) return chin(u,v)+V(d*s,0,0) end
    -- Wrap the inset intake and the scarf joint around the curved shell.
    local function intake(u,v)
        local t=s==1 and u or 1-u
        return trim(.162+.31*t+.038*v,.325+.20*t+.117*v*(1.-.55*t),.034)
    end
    panel(b,"Nacre",graphite,14,2,intake)
    for edge=0,1 do
        sweep(b,edge==1 and "Zest" or "Alloy",function(t) return intake(t,edge) end,0,1,.026,12)
    end
    for i=0,5 do
        local a=.089+.15*i
        pipe(b,"Zest",intake(a,0.),intake(a,1.),.022,6)
    end
    for _,i in ipairs({.182,.321,.506,.69}) do
        local p=trim(i,.622,.021)
        K.oval(b,"Zest",p,.037,.041,.043,nil,nil,7)
    end
    -- A red return on the underside, a narrow pinstripe above the window
    -- and a stepped bronze seam follow the actual flare of the bow.
    panel(b,"Nacre",oxide,28,2,function(u,v)
        local t=s==1 and u or 1-u
        return trim(.43+.567*t,.126+v*(.03+.225*t^2),.032)
    end)
    sweep(b,"Zest",function(t) return trim(.43+.567*t,.156+.225*t^2,.046) end,0.,1.,.022,24)
    sweep(b,"Zest",function(t) return trim(t,.815,.024) end,.071,.964,.018,32)
    -- Three successively shorter raked inlets under the shoulder. Each
    -- coaming sits proud of a graphite liner, with a folded bronze lip.
    for i=0,2 do
        local function recess(u,v)
            local t=s>0 and u or 1-u
            local width=.023*(1.-.25*v)
            return trim(.526+i*.047+.059*v+width*t,.282+.033*i+(.316-.036*i)*v,.037)
        end
        panel(b,"Nacre",glass,3,5,recess)
        sweep(b,"Zest",function(t) return recess(0,t) end,0.,1.,.021,6)
        sweep(b,"Alloy",function(t) return recess(1.,t) end,0.,1.,.029,6)
        pipe(b,"Zest",recess(0,1),recess(1,1),.032,7)
    end
    -- Oval hawse, bronze ferrule and the two blades of a recessed anchor.
    local center=trim(.765,.475,.048)
    local out=(chin(.767,.47)-chin(.763,.47)):Normalized():CrossProduct(
        (chin(.765,.49)-chin(.765,.46)):Normalized()):Normalized()
    if out.x*s<0. then out=-out end
    local q=Q(V.FORWARD,out)
    K.oval(b,"Alloy",center,.388,.251,.078,q,nil,14)
    K.add(b,"Zest",TorusGeometry(.270,.047,8,22):Scale(1.32,.84,1.),center+out*.056,q)
    K.oval(b,"Hose",center+out*.086,.21,.138,.023,q,nil,10)
    local stem=center+out*.21
    local bottom=stem+V(.044*s,-.395,-.17)
    pipe(b,"Alloy",center,stem,.083,10)
    pipe(b,"Alloy",stem,bottom,.061,9)
    ring(b,"Zest",stem,.099,.028,13,out)
    local tangent=q*V.RIGHT
    for j=-1,1,2 do
        local tip=bottom+tangent*(.233*j)+V.UP*.072
        pipe(b,"Alloy",bottom,tip,.073,8,.046)
        K.strut(b,"Alloy",tip,tip+V.UP*.142,.071,.12,.02)
    end
    -- Winch drum, central shaft, red side cheeks and a secured line to the stem.
    local bed=shell(.802,1.,.54*s)+V.UP*.105
    local pivot=bed+V.UP*.204
    box(b,"Alloy",bed,.793,.127,.681,.037,Q(-6,V.RIGHT))
    local axle=V.RIGHT*(.30*s)
    pipe(b,"Hose",pivot-axle,pivot+axle,.167,14)
    for j=-1,1,2 do
        local p=pivot+axle*j
        pipe(b,"Zest",p,p+axle*(.23*j),.228,13)
        K.oval(b,"Nacre",p+axle*(.24*j),.047,.16,.16,nil,oxide,9)
    end
    for i=-2,2 do
        ring(b,"Zest",pivot+axle*(.29*i),.177,.019,11,V.RIGHT)
    end
    local stemcap=shell(.972,1.,s*.74)+V.UP*.093
    cable(b,"Hose",{pivot+V.UP*.16,pivot:Lerp(stemcap,.56)-V.UP*.04,stemcap},.038,13)
    K.oval(b,"Zest",stemcap,.107,.14,.182,nil,nil,10)
end

local function hull()
    local b=K.new()
    panel(b,"Nacre",C(.433,.284,.152),16,72,function(u,t)
        return shell(t,1.,u*2.-1.)+V.UP*(.058*sin(pi*u))
    end)
    local bands={{-1.},{-.245,graphite},{.065,garnet},{.18,oxide},{.23,graphite},
        {.455,ivory},{.68,pearl},{.789,glass},{.834,oxide},{1.,pearl}}
    for side=-1,1 do
        for i=2,#bands do
            panel(b,"Nacre",bands[i][2],side==0 and 12 or 72,3,function(u,v)
                local h=bands[i-1][1]*(1-v)+v*bands[i][1]
                if side==0 then return shell(0,h,u*2.-1.) end
                return shell(side==1 and u or 1-u,h,side)
            end)
        end
    end
    -- The seven material groups stay in the same order as the scene binding.
    sweep(b,"Zest",function(t) return shell(t,1.,1) end,.012,1.,.047,38)
    sweep(b,"Alloy",function(h) return shell(1.,h,0) end,-.3,1.,.069,17)
    pipe(b,"Hose",shell(0,.395,-1),shell(0,.395,1),.089,10)
    for s=-1,1,2 do
        local a=shell(.028,1.,s)
        pipe(b,"Alloy",a,a+V.UP*.72,.045,8)
        K.oval(b,"Gold",a+V.UP*.72,.056,.082,.056,nil,nil,9)
        K.oval(b,s<0 and "Beam" or "Ember",a+V.UP*.47,.041,.054,.041,nil,nil,8)
    end
    for s=-1,1,2 do
        if s<0 then sweep(b,"Zest",function(t) return shell(t,1.,s) end,.012,1.,.047,38) end
        local function facet(t,h,off) return shell(t,h,s)+V(s*off,0,0) end
        local function skirt(t,h)
            -- A deep projecting cheek with a downcut trailing edge.
            local fore=(t-.352)/.648
            local offset=(.072+.559*math.max(0,sin(pi*fore))^.85)*(.96+.17*h)
            return facet(t,h,offset)
        end
        local function chin(u,v)
            local t=.352+.648*u+.146*v*(1-u)
            local low=.181+.432*u^2-.094*sin(pi*u)
            local high=.956+.06*u-.03*sin(pi*u)
            return skirt(t,low*(1-v)+high*v)
        end
        -- Pearl shoulder armour over a burgundy chine. The opening at the
        -- throat exposes the dark inner hull above the spray knuckle.
        for i,band in ipairs({{0,.12,graphite},{.12,.19,garnet},{.19,.70,pearl},
                              {.70,.765,glass},{.765,.80,ivory},{.80,1,pearl}}) do
            panel(b,"Nacre",band[3],48,3,function(u,v)
                local t=s>0 and u or 1-u
                return chin(t,band[1]+v*(band[2]-band[1]))
            end)
        end
        for _,v in ipairs({0,1}) do
            sweep(b,v==1 and "Zest" or "Alloy",function(u) return chin(u,v) end,0,1,.045,36)
            panel(b,"Nacre",v==1 and ivory or graphite,40,1,function(u,w)
                local p=chin((s>0)==(v==1) and u or 1-u,v)
                return p-V(s*.67*w,.055*w,0)
            end)
        end
        foreGear(b,s,chin)
        -- A projecting stainless root joins both exposed edges of the shell.
        local function scarf(t)
            return facet(.315+.17*t,.14+.854*t,.222+.616*t+.106*sin(pi*t))
        end
        sweep(b,"Zest",scarf,.015,.994,.027,18)
        for j=0,4 do
            local p=scarf(.12+j*.186)
            K.oval(b,"Alloy",p,.042,.055,.055,nil,nil,7)
        end
        -- Diagonal painted sash continues across the broken chine.
        for i,r in ipairs({{.318,.397,oxide},{.397,.409,ivory},{.409,.434,garnet}}) do
            panel(b,"Nacre",r[3],4,15,function(u,v)
                local t=r[1]+(s>0 and u or 1-u)*(r[2]-r[1])+.17*v
                local h=.14+.854*v
                local p=facet(t,h,.21+.616*v)
                return p+V(.106*s*sin(pi*v),0,0)
            end)
        end
        for i=0,2 do
            local p=facet(.093,.27+i*.081,.034)
            local q=facet(.237-.025*i,.27+i*.081,.036)
            pipe(b,"Hose",p,q,.033,7)
        end
        for i=0,5 do
            local t=.088+i*.043
            local a=facet(t,.715,.022)
            pipe(b,"Zest",a,facet(t+.004,.795,.028),.023,7)
        end
        for i=0,5 do
            local u=.126+i*.117
            pipe(b,"Zest",chin(u,.705),chin(u,.769),.025,6)
            local joint=V(s*.011,0,0)
            sweep(b,"Alloy",function(v) return chin(u+.044*v,v)+joint end,.215,.673,.011,9)
        end
        -- Edge cap at the sash and a pair of recessed, bronze-framed vents.
        for j=0,1 do
            local function grille(t)
                return facet(.113+.115*t,.49+.092*j,.022)+V(s*.014,0,0)
            end
            sweep(b,"Alloy",grille,0.,1.,.05,9)
            sweep(b,"Zest",function(t) return grille(t)+V(.017*s,.048,0) end,0.,1.,.016,8)
        end
        -- Raised fairing carries the dark observation slot immediately
        -- behind the diagonal band, following the exterior of the plates.
        local function window(u,v)
            local x=s==1 and u or 1-u
            local t=.145+.203*x+.039*v
            return facet(t,.57+.254*v-.059*x,.045+.032*sin(pi*x))
        end
        panel(b,"Nacre",C(.036,.089,.108),16,4,window)
        -- Bright bevel at the window head and bronze ribs wrap each inset.
        local function sill(t,v)
            return window(t,v)+V(.038*s,0,0)
        end
        for j=0,4 do
            local t=(j+.143)/5
            sweep(b,"Zest",function(u) return sill(t+.128*u,.82) end,0.,1.,.028,5)
        end
        for e=0,1 do
            sweep(b,e==0 and "Alloy" or "Zest",function(t) return window(t,e) end,0.,1.,.034,13)
        end
        for j=0,5 do
            local t=j/5
            sweep(b,"Zest",function(v) return sill(t,v) end,0.,1.,.039,5)
        end
        -- Aft crew balcony and foredeck handrails.
        for _,section in ipairs({{.004,.32,9},{.324,.633,9},{.687,.986,10}}) do
            local a,c,n=table.unpack(section)
            local function rail(t,h)
                return facet(t,1.,-.052)+V(0,h*(.58-.26*t),-.09*h)
            end
            for j=0,n do
                local t=a+(c-a)*j/n
                pipe(b,"Alloy",rail(t,0),rail(t,1),.019,6)
            end
            for _,v in ipairs({.49,1.}) do
                sweep(b,v==1 and "Zest" or "Alloy",function(t) return rail(t,v) end,a,c,.02,n+3)
            end
        end
        local moor=V(s*1.46,1.73,-7.95)
        pipe(b,"Alloy",moor,moor+V.UP*.25,.075,10)
        pipe(b,"Zest",moor+V.UP*.19,moor+V.UP*.29,.114,10)
        -- Lash a folded grab ladder just abaft the prominent red sash.
        local function rung(t,h)
            return facet(.046+t*.071,h,.107)
        end
        for j=0,1 do
            sweep(b,"Alloy",function(h) return rung(j,h) end,.316,1.,.037,8)
        end
        for j=0,4 do
            local h=.359+.14*j
            pipe(b,"Zest",rung(0,h),rung(1,h),.034,6)
        end
        local post=V(s*1.57,1.84,-7.43)
        pipe(b,"Alloy",post,post+V(.09*s,1.25,-.11),.044,8)
        pipe(b,"Zest",post+V(.09*s,1.25,-.11),post+V(.11*s,1.76,-.14),.027,7,.011)
    end
    -- Shadow under the cutwaters terminates at a forged central stem.
    for i=0,2 do
        local h=.59+i*.18
        pipe(b,"Alloy",shell(1,h,0)-V.RIGHT*.113,shell(1,h,0)+V.RIGHT*.113,.051,9)
    end
    for i=0,3 do
        box(b,"Nacre",V(0,1.59+i*.156,-8.56+.261*i),2.31,.175,.357,.053,nil,ivory)
    end
    bridge(b)
    sternGear(b)
    return b
end

-- M11. The wing has a single raked backbone. Pairs of curved half-ribs
-- rotate about it, carrying a belly, a triangular gusset and three vanes.
-- Integer UV cells label the station and finish for the shared wing shader.
local function spine(y)
    return V(0,y,5.16-.158*y)
end

-- A forward service platform spreads the shrouds clear of the two wings.
-- Each fork picks up the spindle at two heights, leaving an open triangle.
local function spreaders(b)
    local hub=spine(10.65)
    local axis=(spine(1)-spine(0)):Normalized()
    pipe(b,"Alloy",hub-axis*.32,hub+axis*.19,.443,18,.397)
    ring(b,"Zest",hub+axis*.187,.407,.047,20,axis)
    local step=V(0,.067,0)
    for s=-1,1,2 do
        local function offset(x,y,z) return hub+V(s*x,y,z) end
        local near,far=offset(.29,-.058,.04),offset(2.22,.018,.69)
        local lip=offset(1.76,.185,1.68)
        local turn=offset(.41,-.064,1.27)
        K.plate(b,"Alloy",near,far,lip,turn,V.UP*.158)
        -- The forward tip carries the wind pickup. The open lower truss
        -- keeps the foretriangle visible behind the maintenance platform.
        local tip=offset(1.52,.096,2.62)
        local knee=offset(.51,-.826,.56)
        pipe(b,"Alloy",tip,knee,.057,7,.107)
        pipe(b,"Alloy",tip,lip,.064,7)
        pipe(b,"Zest",tip,turn,.049,7)
        pipe(b,"Hose",tip,spine(14.77)+V(.26*s,0.,.097),.021,6)
        pipe(b,"Zest",tip-V.UP*.096,tip+V.UP*.204,.045,7)
        K.oval(b,"Zest",tip+V.UP*.21,.101,.074,.127,nil,oxide,8)
        K.plate(b,"Zest",near+step,far+step,lip+step,turn+step,step,oxide)
        pipe(b,"Zest",lip+step,turn+step,.037,7)
        pipe(b,"Zest",near+step,far+step,.049,8)
        K.strut(b,"Alloy",offset(.18,-.97,.12),far,.128,.156,.026)
        K.strut(b,"Zest",offset(.27,-.67,.16),lip,.087,.101,.024)
        pipe(b,"Hose",spine(16.43)+V(.19*s,0,.04),far,.023,6)
        local anchor=shell(.651,1.,s)
        pipe(b,"Hose",anchor,far,.029,6)
        local aft=shell(.51,1.,s)
        pipe(b,"Hose",aft,far,.024,6)
        pipe(b,"Zest",aft,aft:Lerp(far,.061),.067,8,.041)
        for i=1,9 do
            local u=i*.062
            pipe(b,"Hose",anchor:Lerp(far,u),aft:Lerp(far,u),.016,5)
        end
        pipe(b,"Zest",anchor,anchor:Lerp(far,.081),.084,9,.067)
        pipe(b,"Zest",far,far:Lerp(anchor,.054),.061,9,.048)
        for _,p in ipairs({far,lip}) do
            local v=p+V(.032*s,-.052,0)
            pipe(b,"Alloy",v-V.RIGHT*.098,v+V.RIGHT*.098,.146,10)
            ring(b,"Zest",v+V.RIGHT*(.102*s),.103,.031,12,V.RIGHT)
        end
        for i=0,2 do
            local p=far:Lerp(lip,i/2)
            pipe(b,"Alloy",p+step,p+V.UP*.344,.022,6)
        end
        pipe(b,"Zest",far+V.UP*.344,lip+V.UP*.344,.026,6)
        -- A narrow mast access ladder and staggered enamel covers. The
        -- forward offset keeps them outside the moving wing membranes.
        for k=0,2 do
            local y=3.54+2.05*k
            local a=spine(y)+V(.284*s,0,.191)
            local c=spine(y+1.59)+V(.272*s,0,.182)
            pipe(b,"Alloy",a,c,.068,8)
            pipe(b,"Zest",a,a:Lerp(c,.194),.087,8)
            pipe(b,"Zest",a:Lerp(c,.865),c,.087,8)
            for i=0,3 do
                local p=a:Lerp(c,.224+i*.158)
                pipe(b,"Alloy",p,p+V(.203*s,0,-.28),.027,6)
            end
        end
        local cheek=spine(4.53)+V(.398*s,0,-.018)
        pipe(b,"Alloy",cheek,cheek+V(.24*s,0,0),.336,17)
        ring(b,"Zest",cheek+V(.243*s,0,0),.262,.047,16,V.RIGHT)
        K.oval(b,"Zest",cheek+V(.265*s,0,0),.078,.184,.184,nil,oxide,11)
        -- Paired fixed capstans take the lines coming down from the forestay.
        local winch=V(1.51*s,2.89,3.97)
        pipe(b,"Alloy",winch-V.UP*.396,winch+V.UP*.175,.24,14)
        for _,h in ipairs({-.081,.026,.143}) do
            pipe(b,"Zest",winch+V.UP*h,winch+V.UP*(h+.047),.279,12)
        end
        cable(b,"Hose",{winch,winch+V(.21*s,.418,.24),cheek},.041,12,6)
    end
    -- Forward halyards and two small bronze deadeyes at the masthead.
    for s=-1,1,2 do
        local top=spine(18.31)+V(s*.176,0,.108)
        local bow=V(s*.31,3.48,10.19)
        local under=bow:Lerp(top,.063)
        pipe(b,"Hose",top,bow,.017,6)
        pipe(b,"Zest",bow,under,.041,8,.028)
        K.oval(b,"Alloy",top,.112,.136,.11,nil,nil,10)
        ring(b,"Zest",under,.097,.031,12,V.RIGHT)
    end
    -- Crown and signal vane.
    for _,y in ipairs({13.3,15.96,17.9,18.74}) do
        pipe(b,"Zest",spine(y-.08),spine(y+.08),.179,12,.165)
    end
    pipe(b,"Alloy",spine(18.84),spine(19.32),.075,10,.034)
    K.oval(b,"Zest",spine(19.31),.084,.116,.084,nil,nil,10)
end

local function rig()
    local b=K.new()
    local crown=spine(18.95)
    local tack=V(0,3.65,10.63)
    local axis=(crown-spine(0)):Normalized()
    pipe(b,"Alloy",spine(2.54),crown,.267,20,.082)
    pipe(b,"Zest",spine(2.73),spine(3.46),.45,18,.314)
    K.oval(b,"Gold",crown,.076,.102,.076,nil,nil,10)
    for s=-1,1,2 do
        local root=V(1.23*s,2.43,3.45)
        K.strut(b,"Alloy",root,spine(5.21)+V(.21*s,0,0),.21,.285,.046)
        pipe(b,"Zest",root,root:Lerp(spine(5.21),.48),.126,10,.079)
        local rail=V(.125*s,0,.194)
        pipe(b,"Zest",spine(3.52)+rail,spine(17.93)+rail*.65,.037,7)
        pipe(b,"Alloy",spine(3.1)+rail*2,spine(13.72)+rail*1.35,.046,8,.026)
    end
    pipe(b,"Alloy",spine(3.21),tack,.091,12,.056)
    for _,y in ipairs({3.45,4.94,7.87,10.73,14.8,17.34,18.45}) do
        local p=spine(y)
        pipe(b,"Zest",p-axis*.165,p+axis*.165,.316,18)
        ring(b,"Alloy",p,.321,.043,28,axis)
        for s=-1,1,2 do
            local pin=V(s*.44,0,0)
            pipe(b,"Alloy",p,p+pin,.152,12)
            pipe(b,"Zest",p+pin*.91,p+pin*1.08,.113,10)
        end
    end
    -- Open trunnions seat the membrane spars. Forks and hydraulic links
    -- end at the fixed mast instead of passing across the canvas.
    for s=-1,1,2 do
        for _,y in ipairs({4.97,7.78,10.68,14.62,17.54}) do
            local pivot=spine(y)+V(.296*s,0.,-.221)
            local foot=spine(y-.48)+V(.132*s,0.,.056)
            pipe(b,"Alloy",foot,pivot,.074,9,.103)
            pipe(b,"Zest",foot,foot:Lerp(pivot,.57),.102,12,.077)
            ring(b,"Zest",pivot,.168,.048,20,V.RIGHT)
            pipe(b,"Alloy",pivot,pivot+V(.116*s,0,0),.118,12)
        end
    end
    -- Leaf root at the pivot. Chords terminate on an ascending swept curve.
    local depth={[0]=1.08,.56,1.18,.76,.39}
    local function leaf(n,u,v,side)
        local a=sin(pi*u)
        local h0,h1,z0,z1
        if n==0 then
            h0=4.97+.13*u+.96*a-.21*sin(2*pi*u)
            h1=7.74+2.27*u+.43*a
            z0,z1=13.79,11.20
        elseif n==1 then
            h0=7.98+2.34*u+1.12*a
            h1=10.48-.045*u+.45*a
            z0,z1=10.35,10.22
        elseif n==2 then
            h0=10.76-.04*u-.17*a
            h1=14.51+.56*u+.34*a
            z0,z1=10.58,8.22
        elseif n==3 then
            h0=14.76+.55*u+.32*a
            h1=17.44-1.73*u+.58*a
            z0,z1=7.92,7.46
        else
            h0=17.59-1.69*u+.54*a
            h1=18.60-2.49*u+.52*a
            z0,z1=7.08,6.96
        end
        local h=h0+(h1-h0)*v
        local distance=.24+u*(z0+(z1-z0)*v)
        local crownDepth=depth[n]
        local section=math.max(0,sin(pi*v))
        local billow=(.51+.49*section)*a*crownDepth
        local crease=.032*sin(9.*pi*u)*section
        local x=.218+distance*(.325-.018*n)+billow+crease
        return spine(h)+V(side*x,0.,-distance)
    end
    -- The fore triangle opens against a separate forestay. All three
    -- gores end at the same mast and attach below the hinge collars.
    local function foresail(n,u,v)
        local heights={3.93,8.73,13.23,18.18}
        local y=heights[n]+(heights[n+1]-heights[n]-.135)*v
        local length=(18.58-y)*.407
        local h=y-.102*u*(1-v)+.244*sin(pi*u)*(1-v)
        local z=spine(h).z+.30+u*length
        return V((.77-.134*n)*sin(pi*u)*(.43+.57*sin(pi*v))+.13*u,h,z)
    end
    local function add(geo,id,side,finish)
        local tile=id+(side<0 and 8 or 0)
        geo:TransformUV(Vector2(.98,.98),Vector2(2*tile+.01,2*finish+.01))
        b:Add("Suncloth",geo)
    end
    local function sheet(id,side,fn,nx,ny)
        local g=PlaneGeometry(1,1,nx,ny)
        g:Deform(function(x,y)
            local p=fn(x+.5,y+.5)
            return p.x,p.y,p.z
        end)
        add(g:ComputeVertexNormals(),id,side,0)
    end
    local function spar(n,s,curve,gauge,kind,steps)
        local pts={}
        for i=0,steps do pts[#pts+1]=curve(i/steps) end
        add(TubeGeometry(pts,steps+2,gauge,7),n,s,kind or 1)
    end
    local function knuckle(n,s,p,r)
        local g=SphereGeometry(1,10,6):Scale(r*.76,r,r):Translate(p.x,p.y,p.z)
        add(g,n,s,2)
    end
    -- All pieces use the same hinge transform as their parent leaf.
    -- The bronze splice shoes overlap both lengths of a segmented batten.
    local function fittings(n,side,sail,w)
        local function splice(a,c,r,finish)
            spar(n,side,function(t) return a:Lerp(c,t) end,r,finish,2)
        end
        local top=sail(1.,1.)
        local ray=(top-sail(.96,1.)):Normalized()
        splice(top-ray*.298*w,top+ray*.224*w,.104*w,2)
        splice(top-ray*.218*w,top+ray*.063*w,.125*w,3)
        knuckle(n,side,top+ray*.236*w,.122*w)
        for k=1,4 do
            local u=.181*k
            local p=sail(u,1)
            local a=(sail(u+.015,1)-sail(u-.015,1)):Normalized()
            splice(p-a*.089*w,p+a*.089*w,.101*w,2)
        end
        if n==0 or n==2 then
            -- Tension stays run over the exposed web between the two rails.
            local root=sail(.008,1.)
            local eye=sail(.159,1.)+V(.078*side,.093,0.)
            local hinge=sail(.006,.782)
            splice(eye,hinge,.034,2)
            splice(root,eye,.041,1)
            knuckle(n,side,eye,.075)
            -- Batten lock at the foot and six individual leech slides.
            local q=sail(1.,0.)
            local arm=(q-sail(.965,0)):Normalized()
            splice(q-arm*.323,q+arm*.198,.112,1)
            splice(q-arm*.261,q-arm*.082,.124,2)
            splice(q+arm*.034,q+arm*.157,.125,3)
            for i=0,4 do
                local t=.115+i*.187
                splice(sail(1,t),sail(1,t+.036),.068,2)
                splice(sail(1,t+.018),sail(.966,t+.018),.036,1)
            end
            for i=0,2 do
                local t=.185+i*.309
                local p=sail(.003,t)
                local q=sail(.007,t+.122)
                splice(p,q,.148,3)
                splice(p,p:Lerp(q,.246),.157,2)
            end
        end
        if n==0 then
            -- Compression sleeve outside the clew and twin tie-down rope.
            splice(sail(1.,0.),sail(1.,.094),.089,2)
            -- The sheet leads from a fixed stern block to the moving clew.
            -- UV row four marks this line for the two-end transform.
            local toe=V(side*1.703,2.12,-7.83)
            local tail=sail(1.,0.)
            spar(n,side,function(t)
                return toe:Lerp(tail,t)+V(.092*side,0,-.18)*sin(pi*t)
            end,.025,4,17)
            spar(n,side,function(t)
                return toe:Lerp(tail,t)+V(.291*side,0,-.255)*sin(pi*t)
            end,.015,4,14)
            pipe(b,"Alloy",toe-V.UP*.34,toe+V.UP*.07,.073,8)
            ring(b,"Zest",toe,.091,.031,12,V.RIGHT)
            -- Capture the terminal on the moving frame with a split collar.
            local ferrule=tail+V(side*.017,.083,.089)
            splice(ferrule,ferrule+V(0,.176,.129),.084,2)
            -- The rim of the lower crescent is itself a tensioned truss.
            for _,u in ipairs({.62,.797,.907}) do
                local t=(u-.31)/.69
                local p=sail(.31,0):Lerp(tail,t)-V.UP*(.68*sin(pi*t))
                splice(p,sail(u,0),.021,1)
                knuckle(n,side,p,.066)
            end
        end
    end
    for side=-1,1,2 do
        for n=0,4 do
            local function sail(u,v) return leaf(n,u,v,side) end
            local w=1.-n*.087
            sheet(n,side,sail,44,n==1 and 10 or 20)
            for edge=0,1 do
                local radius=(edge==1 and .075 or .046)*w
                spar(n,side,function(u) return sail(u,edge) end,radius,1,25)
                spar(n,side,function(u) return sail(u,edge)+V(side*radius*.85,.023,0) end,.018*w,2,24)
                knuckle(n,side,sail(1,edge),.094*w)
                knuckle(n,side,sail(0,edge),.15*w)
            end
            spar(n,side,function(v) return sail(.002,v) end,.093*w,1,14)
            spar(n,side,function(v) return sail(1.,v) end,.031*w,1,14)
            fittings(n,side,sail,w)
            -- Curved compression struts branch from the spar like feather shafts.
            -- Keep the heraldic panel clear in the middle of the wing.
            if n==0 or n==3 or n==1 then
                local reach=n==0 and .594 or (n==3 and .81 or .34)
                local function branch(t)
                    local p=sail(reach*t*t+.063*t,t)
                    return p+V(.078*side,0,0)
                end
                spar(n,side,branch,.092*w,1,23)
                if n==0 then
                    spar(n,side,function(t)
                        return sail(.14*t*t+.021*t,t)+V(side*.066,0,0)
                    end,.062,1,16)
                end
                local hinge=branch(.43)
                knuckle(n,side,hinge,.119*w)
                spar(n,side,function(t)
                    return hinge:Lerp(sail(.002,.74),t)+V(side*.045*sin(pi*t),0,0)
                end,.043*w,2,9)
            end
            if n==0 then
                -- Split trailing spar exposes the crescent below the stretched foot.
                spar(n,side,function(t)
                    local a,c=sail(.31,0),sail(1,0)
                    return a:Lerp(c,t)-V.UP*(.68*sin(pi*t))
                end,.056,1,25)
            end
        end
    end
    for i=1,3 do
        local function fore(u,v) return foresail(i,u,v) end
        sheet(5,1,fore,23,18)
        for j=0,1 do
            sweep(b,"Alloy",function(t) return fore(t,j) end,0,1,j==0 and .045 or .028,16)
            sweep(b,"Zest",function(t) return fore(j,t) end,0,1,.026,14)
        end
        for s=-1,1,2 do
            sweep(b,"Alloy",function(t)
                return fore(1.-t,t^.65)+V(s*.041,0.,0.)
            end,0,1,.047,24)
        end
    end
    -- Forward compression strut ties the lower corner into the cutwater.
    pipe(b,"Alloy",spine(3.27),foresail(1,1,0),.072,10,.052)
    spreaders(b)
    pipe(b,"Hose",crown,tack,.026,7)
    pipe(b,"Hose",tack,foresail(1,1,0),.047,7)
    for s=-1,1,2 do
        local toe=shell(.644,1.,s)
        local truss=spine(10.62)+V(s*1.19,.127,.27)
        pipe(b,"Alloy",spine(10.61),truss,.083,9,.054)
        pipe(b,"Hose",toe,truss,.024,7)
        pipe(b,"Hose",truss,spine(17.53),.021,7)
        pipe(b,"Zest",toe,toe:Lerp(truss,.119),.065,9,.041)
    end
    sheet(6,1,function(u,v)
        return V(.26*sin(6*u),18.89+(v-.5)*(.46-.38*u)+.105*sin(5.38*u),crown.z-3.94*u)
    end,28,6)
    return b
end

local function chimes(channel)
    local b=K.new()
    local axle=V(1.35,4.46,0)
    box(b,"TideSteel",V(0,.64,0),.89,1.6,1.28,.094)
    pipe(b,"TideAmber",V.UP, V(0,4.7,0),.223,18,.146)
    for _,y in ipairs({1.42,1.76,3.91,4.5,4.73}) do
        pipe(b,"TideBronze",V.UP*y,V.UP*(y+.148),.253,20)
    end
    K.strut(b,"TideSteel",V(0,4.61,0),V(2.297,4.61,0),.18,.244,.041)
    K.strut(b,"TideBronze",V.UP*3.67,V(.887,4.6,0),.115,.134)
    ring(b,"TideBronze",axle-V.UP*.89,1.245,.066,52,V.FORWARD)
    K.oval(b,"Gold",V.UP*4.96,.116,.246,.116)
    local arm=K.compile(b,"FogDavit")
    b=K.new()
    K.lathe(b,"Zest",{{0,-.202},{.373,-.293},{.449,-.466},{.513,-1.04},{.696,-1.23},
        {.703,-1.31},{.61,-1.36},{.404,-1.06},{.33,-.51},{0,-.405}},V.ZERO,40)
    pipe(b,"Alloy",V.ZERO,-V.UP*1.42,.069,14)
    K.oval(b,"Alloy",-V.UP*1.37,.154,.197,.154)
    ring(b,"Gold",-V.UP*.913,.508,.046,36)
    ring(b,"Alloy",-V.UP*1.112,.581,.037,36)
    local bell=K.compile(b,"FogBell")
    b=K.new()
    ring(b,"Beam",V.ZERO,1.213,.061,64,V.FORWARD)
    local halo=K.compile(b,"FogReply")
    for i,z in ipairs({-115,-79}) do
        local pair=channel:CreateChild("Chime"..i)
        pair.position=V(-26,12,z)
        for s=-1,1,2 do
            local davit=K.attach(pair,arm,s<0 and "West" or "East",V(s*5.37,0,0),Q(s<0 and 0 or 180,V.UP))
            K.attach(davit,bell,"Tongue",axle)
            local lamp=K.attach(davit,halo,"Answer",axle-V.UP*.89)
            local glow=lamp:CreateComponent("Light")
            glow.lightType,glow.color,glow.range,glow.brightness=LIGHT_POINT,C(.06,.83,1.),5.7,9.6
            lamp.enabled=false
        end
    end
end

return function(scene,part)
    if part=="PilotCutter" then return hull() end
    if part=="RedRig" or part==true then return rig() end
    local channel=scene:CreateChild("Homeward")
    local cutter=K.compile(hull(),"PilotCutter")
    for i,scale in ipairs({1.,.68,.57}) do
        local n=K.attach(channel,cutter,"Packet"..i,V(72+12*(i-1),0,i==2 and -115 or -110),Q(-82,V.UP),V.ONE*scale)
        K.limits(n,510,148)
        if i==1 then K.limits(K.place(n,rig(),"RedRig"),510,148) end
        for s=-1,1,2 do
            local socket=n:CreateChild(s<0 and "Port" or "Starboard")
            socket.position=V(1.89*s,3.15,-3.39)
            local l=socket:CreateComponent("Light")
            l.lightType,l.range,l.brightness=LIGHT_POINT,7.7*scale,5.6*scale^2
            l.color,l.volumetricFogIntensity=C(1.,.369,.093),.27
        end
        if i==1 then
            local socket=n:CreateChild("Uplight")
            socket.position=V(0,3.22,1.5)
            local l=socket:CreateComponent("Light")
            l.lightType,l.range,l.brightness=LIGHT_POINT,14.8,27.
            l.color,l.volumetricFogIntensity=C(1.,.461,.17),.33
        else n:SetDeepEnabled(false) end
    end
    chimes(channel)
end
