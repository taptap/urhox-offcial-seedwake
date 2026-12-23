-- Metres. The hand stops remain full size. Cross-sections and rib lengths
-- are cut into the mesh by the forge, never animated as a model scale.
local V,Q=Vector3,Quaternion
local R={bays=12,crown=.748,collar=.036,slide=.032,shut=.72,
    tip=.686,point=.8548,lip=.036,handle=V(0,0,-.106),support=V(0,0,.041),
    rail=V(0,-.076,-.055)}
-- The stock spar carries the piston, eye and strike shoe in one local frame.
R.spar=V(.76,.62,.60)
R.spoke=.703*R.spar.x
R.edge=.456
R.pivot=.318*R.spar.x
R.knuckle=.006
R.rod=.387*R.spar.x
R.packOffset=V(.022,-.112,-.211)
R.packAxis=V(.448,-.86,-.104):Normalized()
R.packCentre=.350
-- Radial guides seat the ribs against the shaft. The first 0.6 mm of
-- cap lift carries the struts over centre without reversing the grip.
function R.seat(q)
    local s=math.min(1.,q/.38)
    local w=s*s*(3.-2.*s)
    return R.collar-.0105*(1.-w),R.crown-.0006*math.max(0.,1.-q/.08)^2,1.-w
end
function R.link(open)
    local turn=math.rad(R.shut+(68.-R.shut)*open)
    local s,c=math.sin(turn),math.cos(turn)
    local hub,crown,retract=R.seat(open)
    local dx=hub+R.pivot*s-R.knuckle*c-R.slide
    local dz=math.sqrt(R.rod^2-dx^2)
    local z=crown-R.pivot*c-R.knuckle*s-dz
    return Q(90-math.deg(turn),V.UP),Q(-math.deg(math.atan(dz,dx)),V.UP),z,hub,crown,retract
end
-- A flat saddle receives the glove rather than a second cylindrical grip.
function R.shieldGrip(open)
    local _,_,z=R.link(open)
    return V(0,0,z)+R.rail
end
-- The tip must leave the aft lip of the open runner before either piece turns.
local _,_,deployed=R.link(1.)
R.withdraw=R.tip-(deployed-R.lip)+.049
function R.clock(open)
    local u=math.min(1.,math.max(0.,(open-.06)/.86))
    return Q(23.*(1.-u*u*(3.-2.*u)),V.FORWARD)
end
function R.bearing(i)
    return Q((i-1)*360/R.bays,V.FORWARD)
end
return R
