// Paint, oiled wood and fittings on the three packet boats only.
shader_type spatial;
render_mode shading_model_clearcoat, cull_back;
#include "FrameWear.shaderinc"
uniform sampler2D glaze : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D finish : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float brass=0.;
uniform float hardware=0.;
uniform float vessel=1.;
uniform vec4 packet_plane=vec4(0.);
uniform float packet_speed=0.;
varying vec3 rest;
varying vec3 fitting_normal;

#include "FrameFinish.shaderinc"
void vertex() {
    contact_map=frameLookup(float(VERTEX_ID));
    rest=VERTEX;
    fitting_normal=NORMAL;
}

// Rust and copper oxides run down from the actual positions of the hawse
// and ventilation coamings in Packet.lua. The lower ends break into threads.
float weep(vec2 p,vec2 start,float lengthM,float width,float scatter) {
    float d=(start.y-p.y)/lengthM;
    float z=(p.x-start.x+.086*d+scatter*(.022+.063*d))/width;
    float trail=exp(-z*z*(1.6+5.*max(0.,d)));
    float rim=exp(-abs(z)*.85);
    return (.72*trail+.28*rim)*smoothstep(-.075,.027,d)*(1.-smoothstep(.08,1.08,d));
}
float scrape(vec2 p,vec2 centre,vec2 span,float slope,float aa) {
    vec2 q=p-centre;
    float cut=abs(q.y-q.x*slope);
    return (1.-smoothstep(.18,1.,abs(q.x/span.x)))*(1.-smoothstep(span.y,span.y+aa,cut));
}

void fragment() {
    // A slanted section through the hull avoids stretching a side projection
    // across the cabin crown. The station never slides when the vessel heels.
    vec3 b=rest;
    vec2 key=vec2(vessel*13.721,5.92*vessel);
    vec2 p=b.zy;
    vec2 uv=vec2(b.z+.31*b.x,b.y+.84*b.x)+key;
    vec2 g=uv*vec2(.754,.891);
    vec2 dx=dFdx(g),dy=dFdy(g);
    vec2 c0,c1,c2;
    vec3 weights;
    if(hardware>.5) weights=frameGrid(g,c0,c1,c2);
    else weights=wearLattice(g,c0,c1,c2);
    vec3 base=vec3(0.),orm=vec3(0.);
    vec2 normalXY=vec2(0.);
    // Bronze, steel braces and cordage follow the same model-space lattice.
    // Vary the finish on the long spars without rotating the rope grain.
    for(int i=0;i<3;i++) {
        vec4 tap;
        if(hardware>.5) {
            tap=frameTap(i,c0,c1,c2,g,hardware>1.5 ? 0. : 1.);
        } else {
            // Keep the existing M13 enamel and bronze wear registration.
            vec2 h=wearHash(i==0 ? c0 : (i==1 ? c1 : c2));
            float angle=6.283185*h.x;
            vec2 cs=vec2(cos(angle),sin(angle));
            tap=vec4(wearRotate(g,cs)+h*7.8,cs);
        }
        vec2 gx=wearRotate(dx,tap.zw),gy=wearRotate(dy,tap.zw);
        float w=frameWeight(i,weights);
        base+=w*textureGrad(glaze,tap.xy,gx,gy).rgb;
        orm+=w*textureGrad(finish,tap.xy,gx,gy).rgb;
        vec2 xy=textureGrad(relief,tap.xy,gx,gy).xy-.5;
        normalXY+=w*wearRotate(xy,vec2(tap.z,-tap.w));
    }
    float aa=clamp(max(length(dx),length(dy)),.002,.081);
    float broad=wearNoise(uv*.36+vec2(.7,-1.4));
    float cloud=wearNoise(uv*1.72+3.61);
    float fine=wearNoise(uv*8.94-2.48);
    float pepper=texture(finish,wearRotate(uv,vec2(.8,.6))*3.63).g;
    float tooth=clamp(.19*broad+.34*cloud+.26*fine+.21*pepper,0.,1.);
    float chips=smoothstep(.079,.34,orm.b)*smoothstep(.223,.675,tooth);
    vec3 tint=COLOR.rgb;
    float side=abs(b.x);
    float faceY=normalize(fitting_normal).y;
    float vertical=1.-smoothstep(.54,.93,abs(faceY));
    float age=clamp(.5+.73*(broad-.5)+.47*(cloud-.5)+.26*(fine-.5),.04,.98);
    if(hardware>.5) {
        // Galvanised guard rails and tarred cordage. Polished by palms
        // where the upper edge meets the walkway, not at every UV origin.
        float grip=wearSpot(vec2(side,b.y),vec2(2.72,2.53),vec2(.76,.52));
        float polish=.19+.68*grip*smoothstep(-.24,.61,faceY);
        float bloom=smoothstep(.43,.77,.26*orm.g+.59*age+.15*fine);
        float rope=step(1.5,hardware);
        vec3 steel=mix(vec3(.043,.068,.083),vec3(.142,.182,.186),polish);
        steel=mix(steel,vec3(.148,.085,.043),bloom*.54*(1.-polish));
        vec3 line=mix(vec3(.013,.011,.009),vec3(.062,.046,.031),age);
        ALBEDO=mix(steel,line,rope)*tint;
        METALLIC=mix(.946*(1.-.86*bloom),0.,rope);
        ROUGHNESS=mix(.47+.19*bloom-.24*polish,.68+.15*fine,rope);
        CLEARCOAT=.14*(1.-rope);
        CLEARCOAT_ROUGHNESS=.28;
        NORMAL_MAP=vec3(.5+.34*normalXY,1.);
        AO=.76+.24*orm.r;
    } else if(brass>.5) {
        // Grip polish on the rail crests, blue-green tarnish in recesses.
        float exposed=smoothstep(.06,.75,faceY);
        float patina=smoothstep(.445,.8,.28*orm.g+.58*age+.14*base.g);
        patina*=1.-.64*exposed;
        float rubbed=exposed*(.45+.37*broad);
        vec3 bronze=mix(base*.83,vec3(.55,.265,.078),.45);
        ALBEDO=mix(mix(bronze,vec3(.83,.51,.21),rubbed),vec3(.047,.168,.142),patina*.85)*tint;
        ROUGHNESS=clamp(.34+.30*patina+.11*age-.18*rubbed,.2,.76);
        METALLIC=.954*(1.-patina);
        NORMAL_MAP=vec3(.5+.48*normalXY,1.);
        CLEARCOAT=.12+.18*rubbed;
        CLEARCOAT_ROUGHNESS=.25;
        AO=.72+.28*orm.r;
    } else {
        float paint=max(tint.r,max(tint.g,tint.b));
        float glazed=(1.-smoothstep(.076,.22,paint))*smoothstep(.005,.031,tint.b-tint.r);
        // The existing warm brown tint uniquely identifies the teak walkway.
        float deck=step(.26,tint.r)*step(tint.r,.52)*step(.47*tint.r,tint.g)*step(tint.g,.81*tint.r);
        float port=b.x<0. ? 1. : 0.;
        float streak=wearNoise(vec2((p.x+key.x)*13.8,uv.y*.81)+.9*cloud);
        float streak2=wearNoise(vec2((p.x+key.x)*41.9,uv.y*1.87)+.56*fine);
        float run=streak*.64+streak2*.36;
        float flow=run-.52;
        float hawse=weep(p,vec2(6.815,1.965),1.48,.294,flow)
                    +.72*weep(p,vec2(6.59,1.89),1.19,.079,flow)
                    +.54*weep(p,vec2(6.963,1.94),.80,.096,flow);
        float grates=weep(p,vec2(3.95,1.12),.62,.12,flow)
                    +.68*weep(p,vec2(4.49,1.24),.51,.071,flow)
                    +.78*weep(p,vec2(5.04,1.41),.74,.109,flow)
                    +.65*weep(p,vec2(.48,.93),.58,.15,flow);
        float sluice=weep(p,vec2(-5.76,2.41),1.22,.144,flow)
                    +.48*weep(p,vec2(-6.13,2.59),1.08,.11,flow)
                    +.60*weep(p,vec2(-2.24,2.47),.73,.087,flow);
        float rolloff=smoothstep(.43,.79,run+.23*(broad-.5));
        float drips=clamp((hawse+1.15*grates+.97*sluice)*(.64+1.27*run),0.,1.)*vertical;
        float seams=weep(p,vec2(1.943,1.706),.74,.074,flow)
                   +weep(p,vec2(5.345,2.058),1.19,.089,flow)
                   +weep(p,vec2(.854,1.64),.93,.112,flow);
        drips=clamp(drips+.64*seams*vertical*run,0.,1.);
        float well=wearSpot(p,vec2(6.814,1.96),vec2(.59,.365));
        // Pin wash and wipe marks to fittings and seams, leaving clear
        // sections of sound paint between them. Different on each side.
        float bleed=weep(p,vec2(6.72,1.73),1.16,.123,flow)
                  +.7*weep(p,vec2(6.543,1.79),.79,.057,flow)
                  +.6*weep(p,vec2(7.021,1.853),1.17,.086,flow);
        float railLeak=weep(p,vec2(2.34,2.34),.525,.09,flow)
                   +.81*weep(p,vec2(6.22,2.78),.58,.16,flow)
                   +.43*weep(p,vec2(6.04,2.78),.42,.046,flow)
                   +.65*weep(p,vec2(-4.35,1.94),.412,.129,flow)
                   +.58*weep(p,vec2(-6.29,1.84),.41,.082,flow);
        drips=clamp(drips+.66*railLeak*(.41+1.5*run)*vertical,0.,1.);
        float runoff=rolloff*(1.-smoothstep(.28,2.62,b.y))*vertical;
        float damp=smoothstep(-.33,.05,b.y)*(1.-smoothstep(.19,.77,b.y+.18*(cloud-.51)));
        float tide=b.y-.504-.129*(broad-.5)-.089*(cloud-.5)-.066*(fine-.5);
        float salt=exp(-abs(tide)*8.9)*(.29+.68*age)+.16*damp;
        float saltEdge=exp(-abs(tide-.058+.029*flow)*41.)*(.17+.89*tooth);
        float tideScum=(1.-smoothstep(-.13,.05,tide))*smoothstep(-.17,.13,b.y);
        salt=clamp(salt+saltEdge,0.,1.);
        float scuff=wearSpot(p,vec2(-3.64+.31*port,.97),vec2(2.04,.51))
                   +.73*wearSpot(p,vec2(-6.29,1.29),vec2(.89,.44));
        float rub=scuff*smoothstep(.32,.75,age+.46*(orm.g-.44));
        float scratch=scrape(p,vec2(-3.37,.87),vec2(1.10,.018),-.073,aa)
                  +scrape(p,vec2(-3.88,.946),vec2(1.39,.01),-.079,aa)
                  +scrape(p,vec2(-5.79,1.12),vec2(.84,.014),.097,aa)
                  +scrape(p,vec2(2.13,.99),vec2(1.32,.013),.022,aa);
        float abrasion=clamp((.68*scratch+.46*rub)*(1.21-.69*fine)+chips*(.39+rub),0.,1.);
        float faded=clamp(.039+.238*age+.146*runoff,0.,.52);
        // A port-side brush repair above the rubbing strip. Two coats
        // overlap at an angle, with a dry feathered edge along the grain.
        float patchY=b.y-1.36-.084*(b.z-1.81);
        float brush=wearNoise(vec2(uv.x*.87,uv.y*38.1));
        float touchup=wearSpot(vec2(b.z,patchY),vec2(1.88,0.),vec2(1.02,.228));
        touchup=smoothstep(.264,.54,touchup+.25*(brush-.5)+.12*(fine-.5))*port;
        vec3 enamel=tint*mix(vec3(.94,.908,.85),base*vec3(1.23,1.08,.91),.22);
        vec3 chalk=mix(enamel,vec3(.85,.776,.605),.28);
        vec3 coat=mix(enamel,chalk,faded);
        coat=mix(coat,vec3(.59,.654,.61)*(.933+.094*brush),.58*touchup);
        coat*=1.+.187*(cloud-.54)-.17*runoff-.15*damp;
        coat=mix(coat,vec3(.215,.121,.064),abrasion);
        coat=mix(coat,vec3(.248,.087,.028),drips*.89);
        coat=mix(coat,vec3(.205,.106,.041),.47*well*smoothstep(.318,.66,age));
        coat=mix(coat,vec3(.079,.143,.113),well*(.44+.41*age));
        coat=mix(coat,vec3(.736,.698,.561),salt*.56);
        coat=mix(coat,vec3(.096,.147,.093),tideScum*(.21+.54*age));
        float red=step(.17,tint.r)*step(tint.g,.26*tint.r);
        float nick=wearSpot(p,vec2(-.96,1.24),vec2(1.94,.54))
                  +.61*wearSpot(p,vec2(6.38,1.48),vec2(1.32,.32));
        float bare=smoothstep(.605,.782,.36*streak2+.26*fine+.22*cloud+.16*brush);
        float redLoss=clamp(red*nick*(1.21*bare+.54*chips),0.,1.);
        float chipTrail=(scrape(p,vec2(-.4,1.374),vec2(1.21,.021),.054,aa)
                        +scrape(p,vec2(-.517,1.313),vec2(.72,.009),.048,aa))*red;
        float oldPaint=clamp(redLoss+chipTrail*smoothstep(.31,.65,run+.11),0.,1.);
        coat=mix(coat,vec3(.633,.535,.36),oldPaint*.92);
        coat=mix(coat,vec3(.278,.089,.021),clamp(bleed*(.44+1.15*run),0.,1.)*vertical);
        // Broken, dried spray on high points. Keep streaks local to their
        // fittings so the undisturbed keel does not acquire vertical bands.
        float crust=smoothstep(.445,.743,.41*cloud+.33*fine+.26*brush);
        coat=mix(coat,vec3(.714,.68,.574),saltEdge*(.32+.37*crust));
        float boot=smoothstep(.55,1.48,b.y)*(1.-smoothstep(2.0,2.86,b.y));
        float edge=abs(p.y-(1.77+.043*(p.x+8.49)+.00172*(p.x+8.49)*(p.x+8.49)));
        float whiteDust=exp(-edge*15.)*vertical*crust;
        coat=mix(coat,vec3(.766,.687,.535),.36*whiteDust*boot);
        float lower=1.-smoothstep(.09,.78,b.y);
        coat=mix(coat,tint*vec3(.63,.681,.555),lower*.37);
        vec3 windows=mix(vec3(.007,.027,.041),vec3(.078,.154,.191),.16+.37*age+.13*run);
        coat=mix(coat,windows,glazed);
        float rough=clamp(.317+.187*age+.15*abrasion+.24*drips+.12*salt,.21,.87);
        rough=mix(rough,.167+.067*run,glazed);
        // The edges of the walkway darken under the rail. Crew and line
        // handling burnish a broken path and an arc around each drum.
        vec2 floorPos=b.xz;
        float board=floor((b.x+.034)/.194);
        vec2 ends=wearHash(vec2(board,2.41+vessel));
        float boardZ=(b.z+7.38+ends.y*4.65)/(3.25+ends.x*1.43);
        float plankTone=wearHash(vec2(board,floor(boardZ)+vessel*3.)).x;
        float butt=abs(fract(boardZ+.5)-.5)*(3.25+ends.x*1.43);
        float aaDeck=clamp(max(length(dFdx(floorPos)),length(dFdy(floorPos))),.002,.079);
        float gap=abs(fract((b.x+.034)/.194+.5)-.5)*.194;
        float seam=(1.-smoothstep(.002,.005+aaDeck,min(gap,butt)))*(1.-smoothstep(.021,.069,aaDeck));
        float plugs=1.-smoothstep(.008,.014+aaDeck,length(vec2(gap-.044,butt-.058)));
        float knot=wearNoise(floorPos*vec2(3.24,1.44));
        float grain=wearNoise(vec2(128.*b.x+.84*knot,.62*b.z)+key);
        // Stagger plugs and grain around knots. A replaced length on the
        // port bow still has a honey colour, the neighbours are sun-grey.
        float plankRepair=step(-10.,board)*step(board,-10.)*smoothstep(3.73,3.79,b.z)
                         *(1.-smoothstep(5.89,5.94,b.z))*step(vessel,1.5);
        float path=wearSpot(vec2(side,b.z),vec2(2.446,-2.16),vec2(.416,4.4))
                  +wearSpot(floorPos,vec2(.09,-7.73),vec2(1.32,.63))
                  +wearSpot(floorPos,vec2(-.44,5.29),vec2(1.21,2.42));
        vec2 drum=vec2(side,b.z)-vec2(1.196,6.04);
        float groove=exp(-abs(length(drum)-.615+.027*(knot-.5))*52.);
        float tread=clamp(path*(.47+.53*cloud)+groove*.66,0.,1.);
        float grainLight=mix(.5,grain,1.-smoothstep(.009,.04,aa));
        vec3 teak=mix(vec3(.123,.048,.017),vec3(.427,.242,.119),.17+.64*plankTone+.24*knot);
        teak=mix(teak,vec3(.523,.36,.219),.59*tread);
        float baseRing=abs(length(floorPos-vec2(0.,4.703))-.463);
        float mastDirt=exp(-baseRing*5.7)*(.46+.39*streak);
        float wetRope=exp(-abs(length(drum)-.73+.086*(fine-.5))*19.);
        wetRope*=smoothstep(.04,.84,.31+.51*cloud-.61*drum.x+.25*drum.y);
        float grainBend=.47*wearNoise(vec2(18.*b.x+.61*knot,.49*b.z));
        float streakWood=wearNoise(vec2(36.*b.x+1.96*knot+grainBend,1.54*b.z));
        teak=mix(teak,vec3(.391,.164,.046),plankRepair*.68);
        teak*=1.-.62*mastDirt-.29*wetRope-.24*plugs-.15*age;
        teak*=1.+.28*(streakWood-.5)-.24*wetRope;
        vec2 post=vec2(side,b.z)-vec2(1.46,-7.95);
        float mooring=exp(-dot(post,post)*8.);
        teak*=1.-.52*mooring;
        float winchWear=exp(-abs(length(drum)-.51+.06*(fine-.5))*8.3);
        float treadScuff=wearSpot(floorPos,vec2(-1.493,4.715),vec2(.59,1.05))
                       +wearSpot(floorPos,vec2(.49,6.38),vec2(.43,.83));
        float friction=clamp((treadScuff+.36*winchWear)*smoothstep(.24,.61,knot+.09*brush),0.,1.);
        teak=mix(teak,vec3(.555,.391,.238),.46*friction);
        teak*=1.-.27*winchWear*streakWood;
        teak*=1.+.42*(grainLight-.5)-seam*.74-.37*exp(-dot(drum,drum)*2.);
        coat=mix(coat,teak,deck);
        rough=mix(rough,clamp(.71-.29*tread-.123*friction+.09*seam,.32,.9),deck);

        // The old tide mark is fixed to the paint, the new film follows FFT.
        float level=dot(packet_plane.xy,VERTEX.xz)+packet_plane.z;
        float height=(VERTEX.y-level)/max(.1,packet_plane.w)+.102*(fine-.5);
        float wet=1.-smoothstep(.08,.44+.24*packet_speed,height);
        float fresnel=1.-abs(dot(normalize(CAMERA_POSITION_WORLD-VERTEX),NORMAL));
        ALBEDO=coat*(1.-.32*wet)+vec3(.006,.037,.041)*wet*(.33+fresnel);
        float glint=sin(dot(VERTEX.xz,vec2(3.3,4.6))+.74*TIME+6.*height+fine*2.);
        float film=wet*(.48+.52*fresnel)*(.63+.37*glint);
        EMISSION=vec3(.009,.068,.071)*film*clamp(MAIN_LIGHT_COLOR.g*.2,.08,1.);
        ROUGHNESS=mix(rough,.127+.076*fine,wet);
        METALLIC=mix(.92*abrasion*(1.-drips),.014,glazed)*(1.-deck);
        NORMAL_MAP=vec3(.5+normalXY*(.204+.36*abrasion)*(1.-glazed),1.);
        CLEARCOAT=mix(clamp(.76-.43*drips-.28*salt-.52*deck-.47*abrasion,.09,1.),1.,wet);
        CLEARCOAT_ROUGHNESS=mix(.129+.17*age,.057+.044*fine,wet);
        AO=.84+.16*orm.r;
    }
    float fold=cavity(contact_map);
    float bevel=brightRim(contact_map);
    float treatment=smoothstep(.21,.79,contact_map.a);
    float alloy=max(brass,step(.5,hardware)*(1.-step(1.5,hardware)));
    float oil=alloy*bevel*(1.-fold);
    float coatMask=(1.-step(.5,hardware))*(1.-brass);
    float brightwork=smoothstep(.346,.72,COLOR.r)*coatMask;
    float returnFace=abs(fitting_normal.y);
    float brushed=brightwork*(1.-smoothstep(.11,.185,contact_map.a))*smoothstep(.45,.93,returnFace);
    ALBEDO=mix(ALBEDO,vec3(.39,.415,.429)*(.81+.34*broad),brushed);
    METALLIC=mix(METALLIC,.91,brushed);
    ROUGHNESS=mix(ROUGHNESS,.266+.085*age,brushed);
    ALBEDO*=mix(vec3(1.),vec3(.778,.867,.893),coatMask*treatment)*(.998-.29*fold);
    ROUGHNESS=clamp(ROUGHNESS+.181*fold-.116*oil+.162*(treatment-.5)*coatMask,.136,.914);
    METALLIC=clamp(METALLIC+.13*oil,0.,.966)*(1.-.785*fold);
    CLEARCOAT*=(1.-.78*fold)*(1.-.94*brushed);
    AO*=contactAO(contact_map);
    SPECULAR=.49;
}
