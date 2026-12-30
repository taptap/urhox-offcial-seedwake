-- Low tide-worn plants along the eroding edges of the maintenance path.
-- Author against the same metre-spaced 32-bit samples as WorldTerrain.
local K=require "_proc.Kit"
local V,Q,C=Vector3,Quaternion,Color
local floor,sin,cos=math.floor,math.sin,math.cos
local rand=K.stream(681044)
local dry={C(.314,.119,.031),C(.451,.204,.049),C(.232,.086,.045),C(.423,.289,.114)}
local blades={C(.055,.193,.055),C(.179,.254,.072),C(.019,.127,.071),C(.088,.242,.101)}
local function colour(tab) return tab[math.floor(rand(1.,#tab+1.))] end

local function height(field,x,z)
    local a,b=1024+x,1024-z
    local ix,iz=floor(a),floor(b)
    local t,q=a-ix,b-iz
    local function line(k)
        field:Seek((ix+(iz+k)*2049)*4)
        local l,r=field:ReadFloat(),field:ReadFloat()
        return l+(r-l)*t
    end
    local p,r=line(0),line(1)
    return p+q*(r-p)
end

local function leaf(b,root,angle,l,w,lift,curl,tint,fall)
    -- Keep both edges and the midrib at every bend. Only broad, upright
    -- leaves need the extra cross sections between the rib and the edges.
    local geo=PlaneGeometry(1.,1.,(fall or w<.09) and 2 or 4,fall and 9 or 11)
    local twist=rand(-.57,.57)
    geo:Deform(function(x,y)
        local u=y+.5
        local width=math.max(.008,sin(math.pi*u^1.24))^.803*(.61+.46*u)
        local flat=fall and .54 or 1.
        local roll=twist*u*1.4+.11*sin(u*6.4+twist)
        local trough=(.29*math.abs(x)+x*sin(roll)+x*x*.11*sin(u*17.+twist))*w*width
        local arch=(lift*u+curl*sin(u*3.11))*l+trough*flat
        return x*w*width*cos(roll)+twist*w*u*u,arch,u*l
    end)
    geo:ComputeVertexNormals()
    if fall then geo:TransformUV(Vector2.ONE,Vector2(2,0)) end
    b:Push(root,Q(angle,V.UP)):Add("Foreshore",geo,{color=tint}):Pop()
end

local function spine(z)
    local a=math.min(1.,math.max(0.,(-z-128.)/32.))
    return -26.-7.*sin((z+124.)*.046)*a*a*(3.-2.*a)
end

return function(scene)
    local field=File(K.root.."../.cache/play/coast/headland.raw",FILE_READ)
    assert(field.size==2049*2049*4)
    local root=scene:CreateChild("CoastalHerbs")
    for section=1,5 do
        local b=K.new()
        local start=-284.+(section-1)*28.
        for bank=-1,1,2 do
            for _=1,82 do
                local z=start+rand(0,28)
                local dx=rand(.91,2.81)+.34*sin(z*1.93)+.29*cos(z*.816)
                local x=spine(z)+bank*dx
                local loc=V(x,height(field,x,z)-.019,z)
                local extent=rand(.091,.362)*math.max(.64,math.min(1.24,dx*.63))
                local first=rand(0,360)
                for i=1,math.floor(rand(4.1,10.9)) do
                    local span=extent*rand(.57,1.19)
                    local lean=rand(.12,.57)
                    local tint=rand()<.12 and colour(dry) or colour(blades)
                    leaf(b,loc,first+i*137.51,span,span*rand(.219,.572),lean,rand(.182,.316),tint)
                end
            end
            for _=1,112 do
                local z=start+rand(0.,28.)
                local x=spine(z)+bank*rand(.046,1.99)
                local span=rand(.063,.173)
                local az=rand(0,360)
                local h=height(field,x,z)
                local endHeight=height(field,x+span*sin(math.rad(az)),z+span*cos(math.rad(az)))
                leaf(b,V(x,h+.009,z),az,span,span*rand(.267,.583),(endHeight-h)/span,.042,
                    rand()<.68 and colour(dry) or colour(blades),true)
            end
        end
        K.limits(K.place(root,b,"Strand"..section),112,58)
    end
    field:Close()
end
