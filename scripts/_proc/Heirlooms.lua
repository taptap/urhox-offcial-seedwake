-- Four field props for the family album. Rebuild with the project's Kit
-- (run _proc/Heirlooms.lua with -vh-root=<project> and an empty -vh-output
-- containing Models/ and Prefabs/ for an out-of-tree asset inspection).
local K=require "_proc.Kit"
local V,Q,C=Vector3,Quaternion,Color
local pi,sin,cos=math.pi,math.sin,math.cos
local ink="RelicLacquer"
local red,vermilion,wood,cedar=C(.86,.033,.019),C(1.,.119,.036),C(.36,.102,.031),C(.69,.238,.067)
local paper,blue,night=C(1.,.822,.458),C(.029,.356,.479),C(.012,.083,.122)
local function rope(b,path,width,colour,steps)
    K.add(b,ink,TubeGeometry(path,steps or 24,width,8),V.ZERO,nil,colour)
end
local function line(b,a,d,width,colour)
    K.add(b,ink,CylinderGeometry(width,width,(d-a).length,8),(a+d)*.5,Q(V.UP,(d-a):Normalized()),colour)
end
local function stud(b,pos,r)
    K.oval(b,"Zest",pos,r,r,r*.65,nil,nil,10)
end
local function seal(b,root,r)
    K.ring(b,"Zest",root,r,.013,32,V.FORWARD)
    K.add(b,"Gold",OctahedronGeometry(.67*r,0):Scale(.74,1.29,.64),root+V.FORWARD*.009)
end

local function knot(b)
    -- Two asymmetric, folded sails with a twisted red sheet and gilt keeper.
    for s=-1,1,2 do
        local path={V(.024*s,.015,.005),V(.17*s,.162,.04),V(.349*s,.214,-.017),
            V(.404*s,.113,-.052),V(.354*s,-.003,-.037),V(.191*s,-.034,.04),V(.054*s,.067,.03)}
        rope(b,path,.051,red,42)
        local strand={}
        for i,p in ipairs(path) do strand[i]=p+V(.009*s,.018,.03) end
        rope(b,strand,.024,vermilion,42)
        local hem={}
        for i,p in ipairs(path) do hem[i]=p+V(.018*s,-.003,.052) end
        K.cable(b,"Zest",hem,.006,42,6)
        for i=0,1 do
            local pts={V(.011*s,-.012,.002),V(.076*s,-.121,.04),V(.124*s,-.203,.05),
                V(.239*s,-.271,.021),V(.274*s,-.372+.043*s,.012)}
            for j,p in ipairs(pts) do pts[j]=p+V(s*i*.033,.008*i,-.008*i) end
            rope(b,pts,.024,i==1 and vermilion or red)
        end
        local foot=V(.292*s,-.368+.043*s,.012)
        K.box(b,"Zest",foot,.098,.058,.07,.012,Q(17*s,V.FORWARD))
        for i=-3,3 do
            local tip=foot+V(.012*i,-.112+.003*i*i,.008*sin(i))
            rope(b,{foot,foot+V(.008*i,-.06,.016),tip},.007,vermilion,6)
        end
    end
    K.oval(b,ink,V(0,.021,0),.114,.142,.104,nil,red)
    for i=-1,1 do K.ring(b,"Zest",V(.05*i,.024,0),.113-.014*math.abs(i),.012,22,V.RIGHT) end
    seal(b,V(0,.026,.101),.071)
end

local function stool(b)
    -- Curved red-painted seat, worn slats, splayed ash legs and brass shoes.
    for i=-2,2 do
        local y=.187+.004*i*i
        K.box(b,ink,V(0,y,.107*i),.806,.072,.103,.017,Q(-3*i,V.RIGHT),i%2==0 and cedar or wood)
        for s=-1,1,2 do
            K.oval(b,"Zest",V(.327*s,y+.036,i*.107),.018,.009,.018,nil,nil,8)
        end
    end
    for side=-1,1,2 do
        K.box(b,ink,V(.304*side,.118,0),.098,.117,.5,.015,nil,red)
        K.box(b,ink,V(0,.105,.184*side),.619,.098,.042,.009,nil,wood)
        K.box(b,"Zest",V(0,.092,.209*side),.51,.012,.009,.002)
        for z=-1,1,2 do
            local a=V(.285*side,.151,.163*z)
            local foot=V(.373*side,-.342,.239*z)
            local tilt=Q(V.UP,(a-foot):Normalized())
            K.box(b,ink,(a+foot)*.5,.084,(a-foot).length,.081,.014,tilt,cedar)
            K.box(b,"Zest",foot:Lerp(a,.067),.093,.075,.09,.008,tilt)
            K.box(b,ink,foot:Lerp(a,.24),.09,.063,.086,.01,tilt,red)
            stud(b,V(.312*side,.115,.244*z),.021)
        end
        K.box(b,ink,V(0,-.127,.207*side),.67,.045,.046,.01,nil,cedar)
        K.box(b,ink,V(.343*side,-.168,0),.049,.055,.442,.009,nil,wood)
    end
    K.box(b,ink,V(-.135,.243,0),.157,.018,.542,.006,nil,red)
    for s=-1,1,2 do
        K.box(b,"Zest",V(-.135+.064*s,.254,0),.009,.008,.537,.003)
        K.box(b,ink,V(-.135,.139,.267*s),.155,.213,.018,.009,nil,red)
    end
    seal(b,V(-.136,.132,.282),.058)
end

local function drawing(b)
    -- Child's crayon cutter and twin moons, suspended from a rolled chart.
    K.box(b,ink,V.ZERO,.778,.621,.024,.009,nil,paper)
    for s=-1,1,2 do
        K.pipe(b,"Zest",V(-.426,.303*s,0),V(.426,.303*s,0),.028,18)
        for x=-1,1,2 do stud(b,V(x*.435,.303*s,0),.038) end
        K.box(b,ink,V(s*.358,0,.014),.009,.548,.005,.002,nil,red)
    end
    rope(b,{V(-.31,.313,0),V(-.175,.375,0),V(0,.443,.027),V(.175,.374,0),V(.31,.313,0)},.013,red)
    seal(b,V(0,.435,.026),.039)
    local function paint(a,d,tint,r) line(b,a,d,r or .009,tint) end
    paint(V(-.045,-.126,.027),V(-.045,.218,.027),wood,.012)
    -- Uneven strokes leave a band of paper between the two sails.
    for i=0,14 do
        local u=i/14.
        local y=-.046+.23*u
        paint(V(-.068,y,.033),V(-.278+.198*u,y+.013*sin(i*3.6),.033),red,.011)
        if i<12 then paint(V(-.022,y,.033),V(.165-.158*u,y+.006,.033),vermilion,.011) end
    end
    for i=0,4 do
        local a=.29-.018*i
        paint(V(-a,-.074-.015*i,.029),V(a,-.082-.015*i,.029),night,.011)
    end
    for j=0,1 do
        local curve={}
        for i=0,17 do curve[i+1]=V(-.326+.038*i,-.174-.057*j+.019*sin(1.43*i+j),.029) end
        rope(b,curve,.011,blue,44)
    end
    K.oval(b,ink,V(.208,.175,.029),.058,.058,.009,nil,vermilion)
    K.oval(b,ink,V(.292,.126,.029),.027,.027,.009,nil,blue)
    for i=0,3 do stud(b,V(-.33+.217*i,.264,.021),.011) end
end

local function badge(b)
    -- An enamel night-watch plaque. The tower is cut in relief.
    rope(b,{V(-.095,.224,0),V(-.136,.33,-.038),V(-.047,.437,-.043),
        V(.095,.403,-.047),V(.122,.291,-.017),V(.067,.222,0)},.024,red)
    K.ring(b,"Zest",V(0,.257,.022),.087,.016,28,V.FORWARD)
    K.box(b,"Zest",V.ZERO,.613,.491,.063,.071)
    K.box(b,ink,V(0,0,.034),.556,.432,.024,.021,nil,night)
    K.box(b,ink,V(0,0,.049),.497,.366,.009,.003,nil,blue)
    K.add(b,"Zest",CylinderGeometry(.053,.102,.188,8),V(0,-.039,.089))
    K.box(b,"Zest",V(0,.062,.09),.177,.028,.08,.006)
    K.box(b,"Gold",V(0,.119,.09),.088,.085,.041,.006)
    K.add(b,"Zest",CylinderGeometry(.008,.081,.047,8),V(0,.176,.091))
    for s=-1,1,2 do
        for i=-1,1 do
            local a=V(s*.083,.12+i*.017,.079)
            K.pipe(b,"Gold",a,V(s*.204,.108+i*.047,.079),.006,6)
            stud(b,V(.251*s,.183*i,.062),.016)
        end
        K.cable(b,"Zest",{V(0,-.148,.102),V(.091*s,-.121,.086),V(.151*s,-.153,.078),
            V(.21*s,-.117,.072)},.012,18)
    end
    K.ring(b,"Zest",V(0,-.283,0),.061,.013,24,V.FORWARD)
    seal(b,V(0,-.364,.018),.063)
end

function Start()
    local output=require("Game.Options").output
    if output then
        K.root=output.."/"
        assert(cache:AddResourceDir(K.root,false))
    end
    -- The material bends the strip along a cubic in shoulder space.
    local strip=PlaneGeometry(1.,1.,52,2):ToModel()
    strip.boundingBox=BoundingBox(V(-64.,-48.,-64.),V(64.,48.,64.))
    assert(strip:Save(K.root.."Models/RecallThread.mdl"))
    if require("Game.Options").strip then engine:Exit() return end
    local scene=Scene()
    local group=scene:CreateChild("Heirlooms")
    local names={"Knot","Stool","Drawing","Badge"}
    for i,make in ipairs({knot,stool,drawing,badge}) do
        local b=K.new()
        make(b)
        local name="Heirloom"..names[i]
        local prop=K.compile(b,name,{seed=391+i,groundHeight=.41,groundDarken=.11})
        assert(#prop.models==1,name)
        local n=K.limits(K.attach(group,prop,name),78,18)
        n.enabled=false
        print("VH/RELIC "..name.." "..table.concat(prop.models[1].materials," "))
    end
    local file=File(K.root.."Prefabs/Heirlooms.prefab",FILE_WRITE)
    assert(file.open and group:SaveXML(file))
    file:Close()
    engine:Exit()
end
