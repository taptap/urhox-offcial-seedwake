// Opaque suit, face and lamps. RGB + occlusion; tangent XY + roughness + metal.
shader_type spatial;
render_mode shading_model_clearcoat, cull_back;
#include "Lustre.shaderinc"
uniform sampler2D pigment : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_tex : filter_linear_mipmap_anisotropic;
uniform float portrait = 0.;
uniform float iris = 0.;
uniform float gear = 0.;
uniform float inlay = 0.;
uniform float braid = 0.;
instance uniform float shutter = 0.;
instance uniform vec2 billow = vec2(0.);
instance uniform vec2 sky_state = vec2(0.);
instance uniform vec4 thread_glow = vec4(0.);
varying vec3 rest;

void vertex() {
    rest=VERTEX;
    float lid=portrait*COLOR.g*shutter;
    VERTEX.y-=.0108*lid;
    VERTEX.z+=.005*lid*(1.-shutter)-.004*iris*smoothstep(.35,1.,shutter);
    // The embroidery, lining and piping follow the same seam as the sail.
    float loose=gear*COLOR.g+inlay*UV.y;
    float wave=sin(11.*(1.166-VERTEX.y)-billow.x+13.*VERTEX.x);
    VERTEX.z-=max(1.166-VERTEX.y,0.)*loose*(.009+.039*billow.y)*wave;
}

void fragment() {
    vec4 base=texture(pigment,UV);
    vec4 detail=texture(detail_tex,UV);
    vec3 hair_silk=vec3(.027,.063,.076);
    if (inlay>.5) {
        base=vec4(pow(COLOR.rgb,vec3(2.2)),1.);
        detail=vec4(.5,.5,COLOR.a,UV.x);
        // Both braid cuffs use the same fabric as the bow. Preserve
        // the darker folded edges, old-gold piping and stud hardware.
        if (rest.z<-.092 && COLOR.r>.48 && COLOR.g<.23 && COLOR.b<.20) {
            base.rgb=hair_silk*mix(.73,1.,smoothstep(.51,.62,COLOR.r));
        } else if (rest.y<1.44) {
            float brass=smoothstep(.54,.78,COLOR.r);
            base.rgb*=mix(vec3(.46,.53,.63),vec3(.64,.74,.86),brass);
        }
    } else if (portrait<.5 && iris<.5 && gear<.5 && braid<.5 &&
               rest.y>1.48 && rest.x>.010 && rest.z<-.034 && COLOR.r<.01) {
        // The bow is part of the suit atlas. Dye just its cloth in bind
        // space, retaining the woven texture, shadows and gold ornament.
        float weave=dot(base.rgb,vec3(.27,.59,.14));
        float cloth=1.-smoothstep(.38,.72,detail.a);
        base.rgb=mix(base.rgb,hair_silk*clamp(weave/.68,.14,1.16),cloth);
    }
    if (iris>.5) detail=vec4(.5,.5,.263,0.);
    vec2 xy=detail.rg*2.-1.;
    NORMAL_MAP=vec3(detail.rg,.5+.5*sqrt(max(0.,1.-dot(xy,xy))));
    NORMAL_MAP_DEPTH=mix(.82,.47,portrait);
    vec3 eye=normalize(CAMERA_POSITION_WORLD-VERTEX);
    float rim=1.-clamp(dot(eye,NORMAL),0.,1.);
    float sun=dot(NORMAL,MAIN_LIGHT_DIRECTION);
    float back=smoothstep(-.1,.82,-dot(eye,MAIN_LIGHT_DIRECTION));
    float lamp=gear*COLOR.b;
    float hair=max(braid,(1.-inlay)*COLOR.r);
    float throat=(1.-smoothstep(1.416,1.49,rest.y))*portrait;
    ALBEDO=base.rgb;
    AO=mix(.45,1.,base.a)*(1.-.42*throat);
    METALLIC=detail.a;
    ROUGHNESS=clamp(detail.b,.15,.9);
    SPECULAR=.31;
    CLEARCOAT=.16*METALLIC+.39*iris+.4*lamp;
    CLEARCOAT_ROUGHNESS=.118;
    if (portrait>.5) {
        vec2 mouth=(UV-vec2(.50,.454))*vec2(15.,33.);
        float lip=(1.-smoothstep(.5,1.6,dot(mouth,mouth)))*smoothstep(.49,.7,1.-base.g/max(.01,base.r));
        float oil=1.-smoothstep(.32,.6,detail.b);
        float hairline=smoothstep(1.591,1.644,rest.y+.37*abs(rest.x));
        ALBEDO*=vec3(.833,.858,1.12)*(1.-.32*hairline);
        ROUGHNESS=clamp(.52+.53*(detail.b-.52)-.05*lip+.095*back*rim,.35,.76);
        SPECULAR=.24+.055*oil+.049*lip;
        CLEARCOAT=.075*lip;
    }
    float sea=smoothstep(.1,2.6,-VERTEX.y)*(1.-smoothstep(81.,103.,VERTEX.z));
    float clear=(1.-sky_state.x)*(1.-sky_state.y)*(1.-sea);
    float sky=clamp(.65+.47*NORMAL.y-.21*sun*clear,.12,1.);
    sky*=1.-clear*smoothstep(-.3,.61,sun);
    vec3 bounce=mix(vec3(.31,.319,.344),vec3(.28,.291,.325),sky_state.x);
    bounce=mix(bounce,vec3(.227,.287,.341),sea);
    bounce=mix(bounce,vec3(.145,.133,.154),sky_state.y);
    EMISSION=ALBEDO*bounce*sky*AO*AO*(1.-.8*METALLIC)*(1.+.38*portrait)*smoothstep(.02,.89,rest.y);
    if (portrait>.5) {
        float pinna=smoothstep(.061,.078,abs(rest.x))*(1.-smoothstep(.015,.064,rest.z));
        float wrap=exp(-8.*(sun+.065)*(sun+.065));
        vec3 scatter=vec3(.148,.058,.056)*wrap+vec3(.34,.07,.032)*pinna*back;
        EMISSION+=ALBEDO*scatter*AO*clear+bounce*.16*rim*rim*rim*AO;
    }
    if (hair>.5) {
        float value=clamp(3.4*sqrt(base.r)+.19*xy.x,.15,1.);
        vec3 strand=mix(TANGENT,BINORMAL,braid);
        vec3 shine=silk_return(NORMAL,strand,eye,MAIN_LIGHT_DIRECTION,MAIN_LIGHT_COLOR,value);
        SPECULAR=.152;
        ROUGHNESS=.71-.086*value;
        EMISSION+=shine*(.32+.235*clear)*AO;
        ALBEDO*=vec3(.70,.74,.79);
    }
    if (iris>.5) {
        // The two corneas share a mirrored UV island, but the light is on one side.
        vec2 gleam=vec2(.5-.041*sign(rest.x),.486);
        float catchlight=1.-smoothstep(.007,.024,length(UV-gleam));
        EMISSION+=(vec3(.86,.91,1.)*catchlight*(.23+.83*clear)+ALBEDO*.18)*(1.-shutter);
    }
    if (lamp>.5) {
        ALBEDO=vec3(.21,.066,.008);
        EMISSION=base.rgb*vec3(5.6,4.2,2.6);
    }
    if (thread_glow.w>0.) {
        vec3 delta=thread_glow.xyz-VERTEX;
        float d2=dot(delta,delta);
        float wrap=clamp(.31+.69*dot(NORMAL,delta)*inversesqrt(d2+.009),0.,1.);
        EMISSION+=ALBEDO*vec3(.313,.155,.048)*thread_glow.w*wrap*(1.-smoothstep(.035,.52,d2));
    }
}
