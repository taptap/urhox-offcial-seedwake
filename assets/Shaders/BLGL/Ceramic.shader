// Tideforge WearThrough, in the baked UVs so the chips travel with each hinge.
shader_type spatial;
render_mode shading_model_clearcoat, cull_back;
uniform sampler2D glaze : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D finish : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 slip=vec3(1.);
uniform float brass=0.;
// Only Packet hull instances set a non-zero scale. xy are the measured water slopes.
uniform vec4 packet_plane=vec4(0.);
uniform float packet_speed=0.;
#include "FrameWear.shaderinc"
varying vec3 casting;
varying vec3 toolNormal;
#include "FrameFinish.shaderinc"
void vertex() {
    contact_map=frameLookup(float(VERTEX_ID));
    casting=VERTEX;
    toolNormal=NORMAL;
}
void fragment() {
    vec3 object=casting;
    vec2 key=frameKey(object);
    vec2 st=UV*mix(3.32,5.2,brass)+vec2(.113,.271);
    vec2 du=dFdx(st),dv=dFdy(st);
    vec2 a,b,c;
    // Identical UV islands on successive shells must not receive the
    // same cluster of chips. The lattice also varies across the bind pose.
    vec3 weights=frameGrid(st+key*.832,a,b,c);
    vec3 base=vec3(0.),orm=vec3(0.);
    vec2 slope=vec2(0.);
    for(int i=0;i<3;i++) {
        vec4 tap=frameTap(i,a,b,c,st,1.);
        float k=frameWeight(i,weights);
        vec2 gx=wearRotate(du,tap.zw),gy=wearRotate(dv,tap.zw);
        base+=k*textureGrad(glaze,tap.xy,gx,gy).rgb;
        orm+=k*textureGrad(finish,tap.xy,gx,gy).rgb;
        slope+=k*frameSlope(textureGrad(relief,tap.xy,gx,gy).rg,tap.zw);
    }
    vec3 detail=vec3(.5+slope,1.);
    float exposure=frameExposure(object);
    float grit=texture(finish,st*vec2(3.47,19.53)+key*.19).g;
    float nick=smoothstep(.083,.35,orm.b)*(1.-brass);
    // A curved return exposes primer sooner than the broad enamel face.
    float curvature=length(fwidth(toolNormal))/max(.001,length(fwidth(casting)));
    float rolled=smoothstep(1.2,7.,curvature);
    float sheltered=(1.-smoothstep(-.43,.39,toolNormal.y))*.088;
    float chip=nick*smoothstep(.31,.77,exposure+.19*(grit-.38)+.16*rolled+sheltered);
    // Broad areas of intact enamel separate patches of exposed warm primer.
    // Match the hull's use of wear without sharing its tide line.
    float chalk=clamp((.64-exposure)*.42+.18*nick,0.,.37);
    vec3 enamel=vec3(.738,.697,.584);
    base=mix(base,enamel,(1.-brass)*clamp(chalk+.45*nick*(1.-chip),0.,.59));
    // Bare edges share a warm undercoat even where the two paint colours meet.
    float shade=max(COLOR.r,max(COLOR.g,COLOR.b));
    // Pressed panels are finished in separate batches. Each plate has a
    // single clear-coated or satin base, then receives service wear.
    float seam=cavity(contact_map);
    float lip=brightRim(contact_map);
    float panel=contact_map.a;
    float satin=smoothstep(.33,.63,panel);
    float broad=wearNoise(key*.73+vec2(3.14,1.8));
    float dull=clamp(.78*satin+.32*smoothstep(.31,.74,broad)+.09*seam-.22*lip,0.,1.);
    float seat=smoothstep(.12,.76,contact_map.g)*(.61+.39*exposure);
    float rub=lip*smoothstep(.23,.73,.39*exposure+.44*grit+.22*panel);
    float paintLoss=clamp(chip*(.46+.47*seam+.37*rolled)+.22*rub,0.,1.);
    // Primer and tarnish are dielectric, only an exposed cut is conductive.
    float steel=paintLoss*smoothstep(.35,.71,grit+.34*lip-.21*seam);
    // Whole castings alternate satin ceramic, fired ivory and brushed
    // titanium covers. Keep the blue-lacquer parts on their own substrate.
    float blue=1.-smoothstep(.09,.4,slip.r);
    float brushed=(1.-step(.13,panel))*(1.-blue);
    float service=(1.-step(.01,panel))*brushed;
    // Oxidation gathers below tight returns. A broad wiped area cuts the
    // film at the crown of the cover without independent speckle in metalness.
    vec2 drainage=vec2(object.z+.73*object.x,.161*object.y);
    float runoff=wearNoise(drainage*19.1+vec2(.59*exposure,.57*broad));
    float stain=seam*smoothstep(.31,.74,runoff+.22*nick);
    float wiped=smoothstep(.41,.76,broad+.155*toolNormal.y-.13*seam);
    // Milling follows the long axis of the guard. Let the fine tool marks
    // disappear when the pixel footprint is wider than the scratch.
    vec2 stockUV=vec2(object.z+.44*object.x,object.y-.214*object.z+.397*object.x);
    float footprint=fwidth(stockUV.y);
    float grain=wearNoise(stockUV*vec2(14.7,419.)+vec2(.2,.7*runoff));
    grain=mix(.5,grain,1.-smoothstep(.00155,.0063,footprint));
    float haze=wearNoise(stockUV*vec2(8.21,14.57)+vec2(.8*runoff,.53*exposure));
    float bloom=smoothstep(.454,.707,.64*haze+.31*runoff+.28*(orm.g-.36)+.17*nick);
    float polish=smoothstep(.384,.78,wiped*.38+.51*exposure+.13*haze+.05*grain);
    float smudge=clamp(.73*bloom+.54*nick+.55*seam-.27*polish,0.,1.);
    vec3 ivory=mix(vec3(1.10,1.03,.896),vec3(.633,.802,.919),satin);
    vec3 topcoat=base*slip*COLOR.rgb*ivory*(1.083-.12*dull);
    vec3 primer=mix(vec3(.31,.138,.046),vec3(.089,.062,.038),seam)*shade;
    vec3 paint=mix(topcoat,primer,paintLoss);
    paint=mix(paint,vec3(.418,.458,.47)*shade,steel);
    float scoring=smoothstep(.12,.87,.305*nick+.315*seam+.49*seat+.39*stain+.28*smudge);
    vec3 titanium=vec3(.409,.463,.487)*(.956+.088*grain)*shade;
    vec3 blued=mix(vec3(.204,.263,.305),vec3(.355,.407,.441),.62*wiped+.38*rub);
    titanium=mix(titanium,blued*shade*(.951+.098*grain),service);
    titanium*=mix(vec3(1.09,1.06,1.),vec3(.59,.49,.41),smudge);
    titanium=mix(titanium,vec3(.52,.535,.54)*shade,.33*polish*(1.-seam));
    paint=mix(paint,mix(titanium,primer,.82*scoring),brushed);
    float oxide=smoothstep(.46,.82,orm.g+.34*(exposure-.5)+.29*seam-.26*lip);
    vec3 brassBase=mix(base,vec3(.93,.53,.181),.66+.12*rub);
    brassBase=mix(brassBase,vec3(.045,.152,.117),.84*oxide)*COLOR.rgb;
    vec3 metalColour=mix(brassBase,vec3(.94,.63,.291)*COLOR.rgb,rub*.42);
    float trapped=clamp(seat*.36+.145*seam+.22*stain,0.,.72);
    vec3 coat=mix(paint,metalColour,brass);
    ALBEDO=mix(coat,coat*vec3(.58,.492,.391)+vec3(.009,.006,.004),trapped);
    vec3 bump=mix(vec3(.5,.5,1.),detail,.46+.19*dull+.123*paintLoss);
    // Brushing runs with the panel UV, filtered by the original footprint.
    bump.xy=mix(bump.xy,vec2(.5)+(.41+.21*smudge)*slope+vec2(.0,(grain-.5)*.039),brushed*(1.-brass));
    NORMAL_MAP=bump;
    float paintR=mix(.204,.607,dull)+.15*(orm.g-.41)+.058*(grit-.5);
    paintR=mix(paintR,.329+.063*(grain-.5)+.195*scoring+.075*service+.177*smudge-.081*polish,brushed);
    float metalR=mix(.384,.21,rub)+.27*oxide+.148*(panel-.5);
    float rough=mix(mix(paintR,.355,steel),metalR,brass);
    ROUGHNESS=clamp(mix(rough,.82,trapped)+.09*seam-.057*rub,.16,.91);
    METALLIC=mix(mix(.94*steel,.947*(1.-scoring),brushed),.962*(1.-oxide),brass)*(1.-trapped);
    CLEARCOAT=mix((.875-.687*dull)*(1.-brushed),.095,brass)*(1.-trapped)*(1.-paintLoss);
    CLEARCOAT_ROUGHNESS=mix(.108,.355,dull);
    SPECULAR=.47;
    if(packet_plane.w>0.) {
        // The ship uses sealed porcelain over its primer. Keep exposed
        // paint at the chines without repeating dark rust up the sunshield.
        float sealed=smoothstep(.37,.85,shade);
        ALBEDO=mix(ALBEDO,vec3(.90,.87,.79)*COLOR.rgb,sealed*(.67+.21*chip));
        float glazed=1.-smoothstep(.06,.22,shade);
        ALBEDO=mix(ALBEDO,COLOR.rgb*vec3(.43,.61,.72),.86*glazed);
        ROUGHNESS=mix(ROUGHNESS,.185,glazed);
        CLEARCOAT=mix(CLEARCOAT,.96,glazed);
        NORMAL_MAP=mix(vec3(.5,.5,1.),detail,.13*(1.-glazed));
        METALLIC=mix(.94*steel,.0,glazed);
        CLEARCOAT_ROUGHNESS=mix(.217,.082,glazed);
        float level=dot(packet_plane.xy,VERTEX.xz)+packet_plane.z;
        float height=(VERTEX.y-level)/packet_plane.w+.136*(grit-.5);
        float wet=1.-smoothstep(.12,.56+.23*packet_speed,height);
        float fresnel=1.-abs(dot(normalize(CAMERA_POSITION_WORLD-VERTEX),NORMAL));
        ALBEDO=ALBEDO*(1.-.29*wet)+vec3(.006,.037,.041)*wet*(.33+fresnel);
        // A low, broken band of water bounce below the hard paint stripe.
        float glint=sin(dot(VERTEX.xz,vec2(3.3,4.6))+.74*TIME+6.*height+grit*2.);
        float film=wet*(.48+.52*fresnel)*(.63+.37*glint);
        EMISSION=vec3(.009,.068,.071)*film*clamp(MAIN_LIGHT_COLOR.g*.2,.08,1.);
        ROUGHNESS=mix(ROUGHNESS,.127+.08*grit,wet);
        CLEARCOAT=mix(CLEARCOAT,1.,wet);
        CLEARCOAT_ROUGHNESS=mix(CLEARCOAT_ROUGHNESS,.057+.044*grit,wet);
    }
    AO=(packet_plane.w>0. ? .86+.14*orm.r : orm.r)*contactAO(contact_map);
}
