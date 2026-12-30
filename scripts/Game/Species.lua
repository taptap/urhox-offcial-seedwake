-- Rest poses shared by the modeller, locomotion solvers and field journal.
local V,Q=Vector3,Quaternion
local S={}
S.names={"Sailhart","Caiman","Keeper","Pursuer"}
S.Sailhart={
    serial="A 17",code="WINDCUTTER",span=5.22,height=3.53,
    root=V(0,1.49,0),seat=V(0,.444,-.144),
    sailRoot=function(s) return V(s*.451,.548,1.248) end,
    sailTip=function(s) return V(s*1.63,1.36,-3.19) end,
    plates={
        {"Hull",V(-.417,.078,-.69),Q(-9,-112,16),.583},
        {"Hull",V(.417,.078,-.69),Q(-9,112,-16),.583},
    },
    legs={},legsN=4,
}
for i=1,4 do
    local s=i%2==0 and 1 or -1
    local fore=i<3
    S.Sailhart.legs[i]={
        s=s,fore=fore,phase=({.11,.63,.48,.04})[i],gallop=({.195,.364,.74,-.097})[i],
        hip=V(s*(fore and .393 or .338),fore and 0 or .057,fore and .798 or -.874),
        -- Raise the pivots without moving the four neutral shoe contacts.
        upper=V(s*.046,fore and -.412 or -.484,fore and -.205 or -.87),
        lower=V(s*.023,fore and -.876 or -.858,fore and .772 or .079),
    }
end
S.Pursuer={
    serial="R 04",code="LOCKJAW",span=4.28,height=2.42,
    root=V(0,1.27,0),legs={},legsN=4,
    plates={
        {"Hull",V(-.473,.178,-.64),Q(-14,-108,14),.624},
        {"Hull",V(.473,.178,-.64),Q(-14,108,-14),.624},
    },
}
-- Pinna space, from the elbow to the capped end of each sounding hook.
function S.Pursuer.jaw(s,t)
    local a=t*1.917
    return V(.159*s,-.211,.452)+V(.011*s*t,.207*(1.-math.cos(a)),.357*math.sin(a))
end
for i=1,4 do
    local s=i%2==0 and 1 or -1
    local fore=i<3
    S.Pursuer.legs[i]={
        s=s,fore=fore,phase=({.12,.65,.46,.97})[i],gallop=({.26,.13,.81,.68})[i],
        hip=V(s*(fore and .484 or .354),fore and .055 or -.035,fore and .574 or -.734),
        upper=V(s*.034,fore and -.56 or -.46,fore and .317 or -.369),
        lower=V(s*.041,fore and -.561 or -.574,fore and -.226 or .266),
    }
end
S.Caiman={
    serial="N 09",code="LAMPLUME",span=8.25,height=1.87,
    root=V.ZERO,plates={
        {"Hull",V(0,.492,.52),Q(-88,0,180),.938},
        {"Waist",V(0,.413,-.383),Q(-98,0,180),.846},
    },
    legsN=4,
}
-- The wake leaves the outermost cleat of the curved leading spar.
function S.Caiman.spar(s,u)
    local edge=math.sin(u*math.pi)
    return V(s*(2.94*u+.212*edge),.173+.263*edge-.215*u+.593*u^6,.936+.368*edge-.217*u-1.344*u^4)
end
S.Keeper={
    serial="K 01",code="CAISSON",span=8.65,height=5.91,
    root=V(0,2.314,0),plates={
        {"Hull",V(-1.39,.826,1.089),Q(-12,-26,18),1.628},
        {"Hull",V(1.39,.826,1.089),Q(-12,26,-18),1.628},
        {"Mantle",V(0,.857,.823),Q(-9,0,0),1.403},
    },
    legs={},legsN=6,
}
-- Local to each rocker. These coordinates also locate the live exhaust plumes.
function S.Keeper.funnel(s,i)
    return V(s*(.613+.945*i),1.872-.167*i,-.69+.529*i)
end
for i=1,6 do
    local s=i%2==0 and 1 or -1
    local tier=1-(i-1)//2
    S.Keeper.legs[i]={
        s=s,tier=tier,phase=(tier*s*.5+(s==1 and .5 or 0))%1,
        hip=V(s*.982,-.311,1.017*tier),
        upper=V(s*(tier==0 and 1.961 or 1.591),.626,1.343*tier),
        lower=V(s*(tier==0 and .734 or .529),-2.367,.645*tier),
    }
end
return S
