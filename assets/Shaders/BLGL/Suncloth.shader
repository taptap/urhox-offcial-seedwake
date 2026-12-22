// Reefable membrane wing. The sailmaker's UV cells distinguish the port and
// starboard leaves, carbon battens and brass hinges in one material slot.
shader_type spatial;
render_mode shading_model_pbr, cull_disabled;
#include "SeaWear.shaderinc"
uniform sampler2D salt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float canvas_wind=7.6;
uniform float wing_open=.52;
varying vec3 cut;
varying vec2 billow;
varying vec4 sail_cell;

vec3 turn_rib(vec3 p, vec3 axis, float a) {
    return p*cos(a)+cross(axis,p)*sin(a)+axis*dot(axis,p)*(1.-cos(a));
}

void vertex() {
    vec2 cell=floor(UV*.5);
    vec2 st=clamp((UV-cell*2.-.01)/.98,vec2(0.),vec2(1.));
    float side=cell.x>7.5 ? -1. : 1.;
    float leaf=mod(cell.x,8.);
    float finish=cell.y;
    sail_cell=vec4(st,leaf,finish);
    cut=VERTEX;
    float t=TIME*.314159265;
    float gust=clamp(canvas_wind/7.6,.4,1.57)*(.84+.16*sin(4.*t+cut.y*.51));
    float flute=sin(13.*st.x+cut.y*1.57-14.*t)+.37*sin(37.*st.x+st.y*5.-11.*t);
    // Both ends of each sprung rib and the sewn edges remain constrained.
    float loose=sin(3.14159*st.x)*sin(3.14159*st.y);
    // Stitch the cloth to the curved compression ribs as well as its edges.
    float span=leaf<.5 ? .594 : (leaf<1.5 ? .34 : .81);
    float line=span*st.y*st.y+.063*st.y;
    if(leaf<1.5 || abs(leaf-3.)<.4) loose*=smoothstep(0.,.095,abs(st.x-line));
    if(leaf<.5) {
        float v=st.y;
        loose*=smoothstep(0.,.08,abs(st.x-.14*v*v-.021*v));
    }
    if(abs(leaf-5.)<.4) loose*=smoothstep(.007,.11,abs(st.y-pow(1.-st.x,.65)));
    float fold=1.-wing_open;
    billow=vec2(loose*gust,flute);
    vec3 local=VERTEX;
    if(finish<.5) {
        if(leaf>5.5) {
            local.x+=.33*st.x*flute;
        } else {
            float reef=leaf<4.5 ? fold*.109*sin(43.9823*st.x) : 0.;
            local.x+=side*loose*(reef+.147*gust*flute);
        }
    }
    if(leaf<4.5) {
        // Rotate the frame, skin and normals about the raked mast together.
        vec3 hinge=vec3(.218*side,0.,5.16);
        vec3 axis=normalize(vec3(0.,1.,-.158));
        float angle=side*(.239-.425*wing_open)*(.98-.053*leaf);
        if(finish>3.5) {
            // The sheet is pinned at the stern. Only the clew follows
            // the raked pivot. Dimensions match Packet.leaf(0,1,0).
            vec3 clew=vec3(4.77775*side,5.10,-9.6758);
            vec3 delta=turn_rib(clew-hinge,axis,angle)-(clew-hinge);
            local+=delta*clamp((cut.y-2.12)/2.98,0.,1.);
        } else {
            local=hinge+turn_rib(local-hinge,axis,angle);
        }
        NORMAL=turn_rib(NORMAL,axis,angle);
        TANGENT=turn_rib(TANGENT,axis,angle);
    }
    VERTEX=local;
}

// Hand-cut repairs have separate cloth grain, a folded edge and a line of
// running stitches. All coordinates are metres in the original sail panel.
vec3 repairPatch(vec2 p,vec2 centre,vec2 size,vec2 turn,float irregularity,float aa) {
    vec2 v=wearRotate(p-centre,turn);
    vec2 q=abs(v)-size;
    q.x+=v.y*.073;
    q.y+=v.x*.049+sin(v.x*11.)*.011;
    float d=max(q.x,q.y)+.29*max(.0,min(q.x,q.y)+.125)+irregularity*.037;
    float m=1.-smoothstep(-aa,aa,d);
    float edge=1.-smoothstep(.006,.014+aa,abs(d+.024));
    float row=1.-smoothstep(.004,.010+aa*.66,abs(d+.058));
    float along=q.x>q.y ? v.y : v.x;
    float stitch=1.-smoothstep(.175,.272,abs(fract(along*15.3+.29*irregularity+.5)-.5));
    return vec3(m,edge,stitch*row)*(1.-smoothstep(.065,.19,aa));
}

void fragment() {
    vec2 st=sail_cell.xy;
    float leaf=sail_cell.z;
    float finish=sail_cell.w;
    vec2 p=cut.zy;
    float side=step(0.,cut.x);
    vec2 sel=p+vec2(side*14.35+leaf*7.49,side*2.31-leaf*3.22);
    float pixel=clamp(max(length(dFdx(p)),length(dFdy(p))),.001,.16);
    float coarse=wearNoise(sel*.477);
    float cloud=wearNoise(sel*1.24+coarse*.46);
    float stain=wearNoise(sel*4.36+cloud*.69);
    float droplet=wearNoise(sel*vec2(13.,2.16)+stain*.71);
    // Three independent, rotated taps preserve cloth scale across seams.
    vec2 g=sel*vec2(.59,.85)+vec2(coarse,cloud)*.099;
    vec2 dx=dFdx(g),dy=dFdy(g);
    vec2 c0,c1,c2;
    vec3 w=wearLattice(g,c0,c1,c2);
    vec3 flecks=vec3(0.);
    for(int i=0;i<3;i++) {
        vec2 cell=i==0 ? c0 : (i==1 ? c1 : c2);
        vec2 h=wearHash(cell);
        vec2 turn=vec2(cos(6.283185*h.y),sin(6.283185*h.y));
        vec2 pos=wearRotate(g,turn)+h*4.64;
        vec3 grain=textureGrad(salt,pos,wearRotate(dx,turn),wearRotate(dy,turn)).rgb;
        flecks+=grain*(i==0 ? w.x : i==1 ? w.y : w.z);
    }
    float wash=clamp(.32*coarse+.30*cloud+.15*stain+.23*flecks.g,0.,1.);
    float eased=st.x*(1.-st.x);
    float start=leaf<.5 ? .06 : .18*leaf;
    float courseUV=st.y*(leaf<.5 ? 2.76 : leaf>4.5 ? 1.83 : 2.14)
                  +start+.085*sin(st.x*4.6+leaf*2.17)+.056*eased;
    float band=abs(fract(courseUV)-.5);
    float seam=smoothstep(.455,.496,band);
    float fold=sin(36.*st.x+2.33*cloud+1.6*sin(12.*st.y))+.51*sin(91.*st.x+8.*st.y+2.26*coarse);
    float fringe=1.-smoothstep(.012,.038,min(st.x,1.-st.x));
    float stripe=1.-smoothstep(.162,.215,abs(p.y-6.12+.061*p.x));
    stripe+=1.-smoothstep(.028,.055,abs(p.y-5.791+.061*p.x));

    // The original family sun and three waves are printed on the centre
    // panel. Register the ink in rest space so the two wings stay matched.
    vec2 a=(p-vec2(-2.06,12.54))*.90;
    float aa=clamp(fwidth(a.y),.01,.085);
    float sun=1.-smoothstep(1.02-aa,1.02+aa,length(a));
    float wave=a.y-.115*cos(4.72*a.x);
    float ripples=(1.-smoothstep(.103-aa*.46,.13+aa*.46,abs(fract(wave*2.66)-.5)))
        *(1.-smoothstep(1.49,1.54,abs(a.x)));
    float crest=wave>0. ? sun : ripples*smoothstep(-1.16,-1.06,wave);
    float ray=abs(fract(atan(a.y,a.x)*3.82+.5)-.5);
    crest=max(crest,(1.-smoothstep(.068,.155,ray))*smoothstep(.21,.54,a.y)
        *smoothstep(1.1,1.16,length(a))*(1.-smoothstep(1.28,1.34,length(a))));
    crest*=1.-step(.4,abs(leaf-2.));
    // Narrow sewn widths of flax. Warp the woven joins in the cut, never in screen space.
    // Sail rolls are different widths on the foot, centre, crown and jib.
    float widths=leaf<.5 ? 10. : leaf<1.5 ? 6. : leaf<2.5 ? 7. : leaf<4.5 ? 5. : 4.;
    float warp=st.x*widths+.11*sin(st.x*8.37+leaf)+.071*sin(st.x*17.91+leaf*1.3)
                +.066*sin(st.y*2.03+leaf)+.018*(stain-.5)+.009*fold;
    float join=abs(fract(warp+.5)-.5);
    float px=clamp(fwidth(warp),.002,.21);
    float vis=1.-smoothstep(.074,.21,px);
    float overlap=(1.-smoothstep(.016,.034+px,join))*vis;
    float thread=(1.-smoothstep(.003,.014+px,abs(join-.024)))*vis;
    // Secondary sewn line and wear at the intersections of the load tapes.
    float twin=1.-smoothstep(.006,.013+px,abs(join-.079));
    float stitch=smoothstep(.29,.61,fract(p.y*11.+.25*st.x))*(1.-smoothstep(.1,.46,fwidth(p.y*11.)));
    float course=abs(fract(courseUV+.5)-.5);
    float tape=1.-smoothstep(.014,.024+fwidth(courseUV),course);
    float hem=min(min(st.x,1.-st.x),min(st.y,1.-st.y)*1.32);
    float edgeWidth=leaf>4.5 ? .009 : .014;
    float edging=1.-smoothstep(edgeWidth,edgeWidth+.006,hem);
    edging=max(edging,smoothstep(.952,.959,st.x)*(1.-step(4.5,leaf)));
    float piping=1.-smoothstep(.0019,.0048+fwidth(hem),abs(hem-.027));
    float flag=step(5.5,leaf);
    float corner=1.-smoothstep(.104,.111,min(st.x,1.-st.x)+min(st.y,1.-st.y));
    float yarn=.5+.5*sin(53.*p.y+flecks.r*3.);
    float woven=mix(.5,yarn,1.-smoothstep(.6,2.7,fwidth(53.*p.y)));
    float roll=wearHash(vec2(floor(warp+.5),leaf+side*12.)).x;
    float patina=clamp(.638+.25*flecks.r+.188*wash+.034*fold+.035*woven+.049*roll-.071*tape-.069*overlap-.12*thread*stitch,.28,1.);
    vec3 flax=mix(vec3(.61,.426,.247),vec3(.864,.706,.489),.25+.51*flecks.g+.19*roll);
    vec3 red=mix(vec3(.197,.018,.015),vec3(.496,.043,.021),.24+.65*flecks.g);
    vec3 dye=mix(flax,vec3(.955,.802,.522),clamp(stripe,0.,1.));
    dye=mix(dye,red,clamp(crest+edging+.84*piping+flag+.37*corner,0.,1.));
    // Narrow tapered corner patches sewn into the reinforcement bands.
    float tack=min(st.x,1.-st.x);
    float seamFoot=abs(st.y-.053);
    float dart=1.-smoothstep(.015,.023,tack*.089+abs(seamFoot-.58*tack));
    float inset=(1.-smoothstep(.12,.25,tack))*smoothstep(.026,.06,tack);
    dye=mix(dye,red,.64*dart*inset*(1.-flag));

    // Sailmaker's radial corner patches, backed edge webbing and brass
    // cringles. Work in sail UVs so they stay sewn through the wing stroke.
    vec2 uvEdge=min(st,vec2(1.)-st);
    vec2 cornerUV=uvEdge*vec2(2.35,1.);
    float cornerD=length(cornerUV);
    float patchAA=clamp(fwidth(cornerD),.002,.041);
    float patchMask=1.-smoothstep(.224-patchAA,.224+patchAA,cornerD);
    float patchRib=1.-smoothstep(.004,.009+patchAA,abs(cornerD-.184));
    float bias=abs(cornerUV.x-cornerUV.y*.8);
    float fan=(1.-smoothstep(.006,.016+patchAA,bias))*patchMask;
    float edgeD=abs(uvEdge.y-.049);
    float selvage=1.-smoothstep(.004,.009+fwidth(st.y),edgeD);
    float tab=abs(fract(warp+.5)-.5);
    float tabMask=(1.-smoothstep(.038,.058+px,tab))*(1.-smoothstep(.057,.083,uvEdge.y));
    float strip=1.-smoothstep(.004,.009+fwidth(st.x),abs(uvEdge.x-.064));
    float tapeJoin=abs(fract(3.*warp+.5)-.5);
    float eyelet=length(vec2(tapeJoin*.29,(uvEdge.y-.035)*2.));
    float fade=1.-smoothstep(.075,.19,px);
    float grommet=(1.-smoothstep(.011,.023+px*.21,eyelet))*fade;
    float rigging=clamp(.23*patchMask+.46*patchRib+.47*fan+.51*selvage+.39*strip+.61*tabMask,0.,1.);
    rigging*=1.-flag;
    // A woven binding widens toward the loaded trailing corner. Keep
    // a fine broken light line inside the red, as on the cutter's stripe.
    float border=1.-smoothstep(.002,.005+fwidth(st.x),abs(st.x-.974));
    float hashmark=smoothstep(.51,.77,fract(st.y*29.))*(1.-smoothstep(.18,.52,fwidth(st.y*29.)));
    dye=mix(dye,red,rigging);
    dye=mix(dye,vec3(.84,.554,.264),.63*border*hashmark*(1.-step(4.5,leaf)));
    dye=mix(dye,vec3(.16,.081,.032),grommet);
    // Uneven overlapping strips of flax pick up old salt and an ochre cast.
    float rib=1.-smoothstep(.01,.022+px,abs(join-.044));
    float bolt=wearHash(vec2(floor(warp+.5),floor(courseUV)+leaf*7.)).y;
    dye*=1.+(.068*bolt-.044)*vis;
    dye*=1.-(.057*rib+.087*twin*stitch)*vis;
    float tapeEdge=1.-smoothstep(.003,.008+fwidth(courseUV),abs(course-.032));
    dye=mix(dye,vec3(.405,.187,.077),.21*tapeEdge*vis*(1.-crest));
    float tensionFold=sin(57.*cornerUV.x+41.*cornerUV.y+3.*fold);
    dye*=1.+.075*tensionFold*patchMask*(1.-edgeD)*vis;
    // Short reef points hang below the reinforced band.
    float reef=1.-st.y-.333;
    float cord=abs(fract(warp+.5+reef*.44+.012*sin(28.*reef))-.5);
    float knot=(1.-smoothstep(.008,.018+px,cord))*vis*smoothstep(0.,.008,reef)*(1.-smoothstep(.065,.088,reef));
    dye*=1.-.51*knot;
    float looseCut=sin(3.14159*st.x)*sin(3.14159*st.y);
    // Sun bleaches the raised centre first. Dry, folded feet collect salt,
    // and the clew, mast track and load straps pick up the darker flax oil.
    float towardFoot=1.-smoothstep(.026,.29,st.y+.092*(cloud-.5)+.041*(stain-.5));
    float atHead=1.-smoothstep(.01,.17,1.-st.y+.045*(stain-.5));
    float pocketDirt=clamp(.71*towardFoot+.31*atHead+.76*corner+.37*patchMask+.35*overlap,0.,1.);
    float grime=smoothstep(.29,.69,1.-wash+.14*(droplet-.5))*pocketDirt;
    float exposed=smoothstep(.23,.80,.69*coarse+.33*cloud+.11*stain)*(.33+.67*looseCut);
    float rubbed=clamp(.18*sun+.76*fringe+.69*tabMask+.55*rigging+.55*edging,0.,1.);
    float chalk=smoothstep(.56,.81,.33*flecks.g+.3*stain+.2*cloud+.17*droplet);
    dye=mix(dye,vec3(.957,.836,.621),.31*exposed*(1.-crest));
    dye=mix(dye,vec3(.787,.486,.269),.34*chalk*rubbed);
    dye*=mix(vec3(1.),vec3(.51,.372,.233),grime*.68);
    float washedInk=smoothstep(.59,.84,.47*flecks.g+.33*stain+.20*coarse);
    dye=mix(dye,vec3(.69,.306,.184),crest*(.065+.19*washedInk));
    // Stain follows the eyelets. Its edge dries before the centre.
    float brine=st.y-.112+.081*(cloud-.52)+.059*(stain-.5)+.036*(droplet-.5);
    float residue=exp(-abs(brine)*111.)*smoothstep(.42,.75,droplet+stain*.21);
    dye=mix(dye,vec3(.797,.654,.43),residue*.23);
    // A replacement strip near the foot, a small darn just aft of the
    // emblem, and a separate repair on the foretriangle.
    vec3 mend=vec3(0.);
    float grainShift=stain-.5;
    if(leaf<.5) {
        vec2 centre=side>.5 ? vec2(-3.97,7.38) : vec2(-4.72,7.67);
        mend=repairPatch(p,centre,vec2(.555,.284),vec2(.972,.234),grainShift,pixel);
    } else if(abs(leaf-2.)<.4) {
        mend=repairPatch(p,vec2(-5.33,11.56),vec2(.339,.209),vec2(.946,-.324),grainShift,pixel);
        mend*=1.-side;
    } else if(abs(leaf-5.)<.4) {
        mend=repairPatch(p,vec2(6.74,5.06),vec2(.148,.399),vec2(.89,-.456),grainShift,pixel);
    }
    float replacement=mend.x*(1.-flag);
    vec3 clothScrap=mix(vec3(.436,.251,.107),vec3(.824,.634,.413),.24+.65*flecks.r);
    float repairedEdge=clamp(mend.y+.72*mend.z,0.,1.);
    float redoWeave=sin(87.*p.x+26.*p.y+.9*stain)*(.5+.5*cloud);
    clothScrap*=1.+.052*redoWeave*(1.-smoothstep(.008,.044,pixel));
    dye=mix(dye,clothScrap,.91*replacement);
    patina=mix(patina,.802+.16*wash,replacement);
    dye*=1.-.24*mend.y-.49*mend.z;
    // Whip stitching across a torn yarn on the lower port panel.
    vec2 tear=wearRotate(p-vec2(-2.18,7.02),vec2(.945,-.327));
    float cutLine=tear.y-.034*sin(tear.x*14.)-.067*abs(tear.x)+.041*grainShift;
    float mending=(1.-smoothstep(.245,.557,abs(tear.x)))*(1.-step(.5,leaf))*(1.-side);
    float whip=abs(fract(tear.x*12.6+cutLine*1.47+.19*grainShift+.5)-.5);
    float darning=(1.-smoothstep(.005,.015+pixel,abs(cutLine)))
                 +.86*(1.-smoothstep(.048,.094+pixel,abs(cutLine)))*(1.-smoothstep(.063,.154+pixel*3.,whip));
    float repairThread=clamp(darning*mending,0.,1.)*(1.-smoothstep(.016,.063,pixel));
    dye=mix(dye,vec3(.239,.112,.05),repairThread*.81);
    // A frayed fold and lighter, wind-scoured shoulders of each panel.
    float freckle=texture(salt,sel*vec2(.987,2.143)+cloud*.081).b;
    float sunFade=smoothstep(.35,.78,wash+.19*freckle);
    dye=mix(dye,vec3(.932,.764,.548),sunFade*(.047+.083*exposed)*(1.-replacement));
    float redWear=clamp(crest+.72*edging+.61*rigging,0.,1.);
    float chalkSpot=smoothstep(.41,.68,freckle+.21*stain-.11*cloud);
    dye=mix(dye,vec3(.75,.433,.247),redWear*chalkSpot*.115);
    dye*=1.-.12*smoothstep(.47,.75,stain*.64+droplet*.36)*towardFoot;
    float seams=(.26*overlap+.18*thread*stitch+.19*tape)*(1.-.80*replacement);
    float ply=clamp(.24*repairThread+.26*repairedEdge+.218*replacement+.133*grime
                   +.27*rigging+seams+.42*corner+.29*edging+.27*crest,0.,.82);
    float tension=.5+.5*sin(17.*st.x+cut.y*1.09+1.62*billow.y);
    float pocket=sin((1.-st.y)*2.4504);
    float belly=pocket*pocket;
    float weave=mix(.82,1.02,belly)*(.871+.132*tension+.044*(cloud-.5));
    ALBEDO=dye*patina*mix(weave,1.,.58*crest);
    vec3 eye=normalize(CAMERA_POSITION_WORLD-VERTEX);
    vec3 baseNormal=NORMAL;
    vec3 n=normalize(NORMAL+(.058*fold+.19*billow.x*billow.y+.042*sin(warp*6.28318)*vis)*TANGENT);
    float across=smoothstep(-.15,.88,dot(-eye,MAIN_LIGHT_DIRECTION));
    float facing=FRONT_FACING ? 1. : .91;
    float thin=clamp(.26+.33*belly+.27*billow.x+.14*flecks.g+.073*fold-.15*seam-.29*fringe,.12,1.);
    float through=across*abs(dot(n,MAIN_LIGHT_DIRECTION))*facing;
    // One transmission term: the deferred light supplies radiance and shadowing.
    vec3 transmitted=mix(dye*vec3(.85,.71,.59),sqrt(dye)*vec3(1.,.76,.47),through*.56);
    BACKLIGHT=transmitted*thin*(.56+.51*through)*(1.-ply);
    NORMAL=n;
    ROUGHNESS=clamp(.798-.138*flecks.g+.067*grime+.047*replacement-.048*exposed,.54,.92);
    SPECULAR=.19;
    if(finish>.5) {
        float brass=step(1.5,finish)*(1.-step(2.5,finish));
        float tarnish=smoothstep(.49,.74,.49*cloud+.31*stain+.20*flecks.r);
        vec3 metal=mix(vec3(.605,.312,.096),vec3(.052,.164,.148),.68*tarnish);
        ALBEDO=mix(vec3(.039,.046,.051),metal,brass)*(.75+.41*flecks.g);
        if(finish>2.5) {
            ALBEDO=finish>3.5 ? vec3(.086,.061,.033) : vec3(.56,.045,.018);
        }
        NORMAL=baseNormal;
        METALLIC=finish>2.5 ? .12 : .69+.18*brass;
        ROUGHNESS=.30+.16*flecks.r+.19*tarnish*brass;
        SPECULAR=.46;
        BACKLIGHT=vec3(0.);
    }
}
