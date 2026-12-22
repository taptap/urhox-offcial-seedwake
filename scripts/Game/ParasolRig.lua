-- Metres. The hand stops remain full size. Cross-sections and rib lengths
-- are cut into the mesh by the forge, never animated as a model scale.
local V,Q=Vector3,Quaternion
local R={bays=12,crown=.748,collar=.036,slide=.032,shut=1.25,
    tip=.686,point=.8548,lip=.036,handle=V(0,0,-.106),support=V(0,0,.041),
    rail=V(0,-.076,-.055)}
-- The stock spar carries the piston, eye and strike shoe in one local frame.
R.spar=V(.76,.62,.60)
R.spoke=.703*R.spar.x
R.edge=.729*R.spar.x
R.pivot=.318*R.spar.x
R.knuckle=.013*R.spar.z
R.rod=.387*R.spar.x
R.packOffset=V(-.029,-.119,-.283)
R.packAxis=V(.514,-.86,-.128):Normalized()
R.packCentre=.350
function R.link(open)
    local turn=math.rad(R.shut+(68.-R.shut)*open)
    local s,c=math.sin(turn),math.cos(turn)
    local dx=R.collar+R.pivot*s-R.knuckle*c-R.slide
    local dz=math.sqrt(R.rod^2-dx^2)
    local z=R.crown-R.pivot*c-R.knuckle*s-dz
    return Q(90-math.deg(turn),V.UP),Q(-math.deg(math.atan(dz,dx)),V.UP),z
end
function R.shieldGrip(open)
    local _,_,z=R.link(open)
    return V(0,0,z)+R.rail
end
-- The tip must leave the aft lip of the open runner before either piece turns.
local _,_,deployed=R.link(1.)
R.withdraw=R.tip-(deployed-R.lip)+.049
function R.bearing(i)
    return Q((i-1)*360/R.bays,V.FORWARD)
end
return R
