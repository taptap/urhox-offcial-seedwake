-- World-space calligraphy. All instances share one plane and material.
-- Signed distances in the shader keep the nib at the real endpoint.
local V,Q=Vector3,Quaternion
local I={string=0,flight=1,returning=2,draw=3,chip=4,lamp=5,echo=6}
function I.new(scene,plane,name)
    local n=scene:CreateChild(name,LOCAL)
    local m=n:CreateComponent("StaticModel",LOCAL)
    m.model=plane
    m.material=assert(cache:GetResource("Material","Materials/Brushstroke.xml"))
    m.viewMask,m.castShadows,m.drawDistance=1,false,950
    n.enabled=false
    return n
end

local function paint(n,kind,clock,opacity,load)
    n:GetComponent("StaticModel"):SetInstanceShaderParameter("ink_state",Vector4(kind,clock,opacity,load))
end

-- The long axis follows the shot. Roll the brush about that axis toward
-- the viewer without offsetting the nock, arrowhead or mirror contact.
function I.line(n,a,b,eye,width,kind,clock,opacity,load)
    local d=b-a
    local len=d.length
    n.enabled=opacity>.003 and len>.002
    if not n.enabled then return end
    local centre=(a+b)*.5
    local x=d:Normalized()
    local y=(eye-centre):CrossProduct(x)
    if y.lengthSquared<.000001 then
        y=(math.abs(x.y)<.97 and V.UP or V.RIGHT):CrossProduct(x)
    end
    y=y:Normalized()
    n:SetWorldTransform(centre,Q(x,y,x:CrossProduct(y)),V(len*.5,width,1.))
    paint(n,kind,clock,opacity,load)
end

function I.expand(n,radius,kind,age,opacity,load)
    n.enabled=opacity>.003 and radius>.001
    if not n.enabled then return end
    n.scale=V.ONE*radius
    paint(n,kind,age,opacity,load)
end

function I.circle(n,at,normal,radius,kind,age,opacity,load)
    n:SetWorldTransform(at,Q(V.FORWARD,normal))
    I.expand(n,radius,kind,age,opacity,load)
end
return I
