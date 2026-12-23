// Longitudinal pigment and cuticle highlights on the swept locks.
shader_type spatial;
render_mode shading_model_pbr, cull_disabled;
#include "Lustre.shaderinc"
uniform sampler2D grain : filter_linear_mipmap;
instance uniform float shutter=0.;
instance uniform vec2 billow=vec2(0.);
instance uniform vec2 sky_state=vec2(0.);
instance uniform vec4 thread_glow=vec4(0.);
void fragment() {
    vec3 eye=normalize(CAMERA_POSITION_WORLD-VERTEX);
    vec3 n=dot(NORMAL,eye)>0.?NORMAL:-NORMAL;
    vec2 coord=COLOR.b>7.5/255. ? COLOR.ga : UV;
    float root=smoothstep(.0,.21,coord.y);
    float seed=COLOR.b>7.5/255. ? .17+.69*COLOR.r : COLOR.g;
    float v=COLOR.r;
    float mat=floor(255.*COLOR.b+.5);
    float az=6.2831853*coord.x;
    float weave=az+.143*sin(coord.y*8.+seed*19.)+.021*sin(22.*coord.y+seed*13.);
    // Keep the fine fibres out of the far-field specular lobe.
    float footprint=fwidth(coord.x);
    float stripe=.20*cos(5.*weave+seed*21.)*(1.-smoothstep(.055,.15,footprint));
    stripe+=.17*cos(12.*weave+seed*49.)*(1.-smoothstep(.025,.072,footprint));
    stripe+=.14*sin(31.*weave+seed*38.)*(1.-smoothstep(.009,.029,footprint));
    float pigment=(.46+1.22*v)*(.72+.28*root)*(.95+.13*coord.y+stripe);
    vec3 tuft=vec3(.022,.0155,.0135)*pigment;
    float rim=pow(1.-abs(dot(n,eye)),3.);
    float twist=.082*stripe+.027*cos(weave*3.+.4);
    vec3 strand=normalize(TANGENT+(.13*(seed-.5)+twist)*n);
    vec3 gloss=silk_return(n,strand,eye,MAIN_LIGHT_DIRECTION,MAIN_LIGHT_COLOR,.29+.43*seed);
    NORMAL=n;
    ALBEDO=tuft;
    METALLIC=0.;
    SPECULAR=.166;
    ROUGHNESS=.565+.089*seed;
    AO=.78+.19*root;
    vec3 h=normalize(eye+normalize(vec3(.45,.7,.56)));
    float comb=dot(strand,h)+.26*(seed-.5)+stripe*.15;
    float sheen=exp(-51.*comb*comb)*(.29+.71*abs(dot(n,eye)));
    EMISSION=gloss*(.48+.27*v)*(.62+.38*root)+vec3(.008,.005,.004)*rim
             +vec3(.035,.028,.024)*sheen*max(.09,.49+.64*v+stripe*1.27);
    BACKLIGHT=vec3(.027,.016,.011)*rim;
    if (mat>7.5) {
        // Blend the bend into the moving strands using pigment in bind
        // space. Gloss and silhouette still follow the skinned strand.
        vec4 swept=texture(grain,vec2(416.,16.)/vec2(768.,640.)+UV*vec2(320./768.,608./640.));
        float detail=clamp(.94+.58*(swept.r-.5)+.78*(swept.g-.5),.36,1.63);
        float vol=.92+.14*v+.23*stripe;
        float fade=1.-smoothstep(.62,.94,UV.y);
        float coat=fade*(.75+.25*swept.a);
        detail=mix(.88,detail,swept.a);
        vec3 hair=vec3(.016,.0124,.011)*detail*vol;
        ALBEDO=mix(ALBEDO,hair,coat);
        EMISSION=mix(EMISSION,vec3(.0165,.0125,.0112)*detail*detail*vol+
               gloss*.15+vec3(.005,.0037,.0031)*sheen*detail,coat);
        SPECULAR=mix(SPECULAR,.056,coat);
        ROUGHNESS=mix(ROUGHNESS,.75,coat);
        AO=mix(AO,.94,coat);
    } else if (mat>4.5) {
        // Strand and value variations cross the former temple/nape seam.
        // UV.x travels around the head; the tangent follows growth to the tie.
        float t=UV.y;
        float phase=(mat>5.5 && mat<6.5)?87.964594*seed:az;
        float crossflow=phase+.12*sin(5.7*t+phase*.5)+.06*cos(11.*t+phase*.88);
        float frequency=fwidth(phase)*.159155;
        float fine=.21*cos(6.*crossflow+.42*sin(9.*t+phase))*(1.-smoothstep(.035,.13,frequency));
        fine+=.15*cos(17.*crossflow+seed*17.)*(1.-smoothstep(.012,.056,frequency));
        fine+=.12*cos(32.*crossflow-seed*8.)*(1.-smoothstep(.007,.027,frequency));
        vec3 axis=normalize(TANGENT+(.14*fine+.096*(seed-.5))*n);
        float lightflow=dot(axis,h)+.10*(seed-.5)+.05*fine;
        float spread=exp(-37.*lightflow*lightflow)*(.35+.65*abs(dot(n,eye)));
        float contour=pow(1.-abs(dot(n,eye)),2.);
        float tone=(.46+1.04*v)*(.95+fine)*(.94+.08*sin(t*3.14159));
        ALBEDO=vec3(.018,.013,.0127)*tone;
        SPECULAR=.095;
        ROUGHNESS=.69+.039*seed;
        AO=.84+.12*root;
        EMISSION=silk_return(n,axis,eye,MAIN_LIGHT_DIRECTION,MAIN_LIGHT_COLOR,.43+.31*seed)*.40
            +vec3(.016,.013,.012)*spread*(.55+.52*v+fine)
            +vec3(.016,.012,.011)*(.82+.44*contour+fine)*tone;
        if (mat>6.5) {
            ALBEDO*=.78;
            SPECULAR=.075;
            EMISSION=EMISSION*1.16+vec3(.0028,.0018,.0016)*(1.+fine);
        } else if (mat>5.5) {
            // Use the traced growth field only on the outer scalp, where the
            // UV mask has confidence. Shade every view in the skinned frame.
            vec4 combed=texture(grain,UV*vec2(.5,.6));
            float w=combed.a*smoothstep(.34,.95,COLOR.a)*.89;
            float body=clamp(.92+.47*(combed.r-.5)+.68*(combed.g-.5),.47,1.43);
            vec3 direction=normalize(axis+cross(n,axis)*(.47*(combed.b-.5)+.08*(combed.g-.5)));
            float flash=dot(direction,h)+.13*(combed.g-.5);
            vec3 silk=silk_return(n,direction,eye,MAIN_LIGHT_DIRECTION,MAIN_LIGHT_COLOR,.51);
            ALBEDO=mix(ALBEDO,vec3(.019,.014,.0135)*body,w);
            EMISSION=mix(EMISSION,(vec3(.016,.0119,.010)*body+
                silk*.33+vec3(.009,.007,.007)*exp(-38.*flash*flash)) * body,w);
            SPECULAR=mix(SPECULAR,.083,w);
        }
        BACKLIGHT=vec3(.048,.027,.018)*contour;
    } else if (mat>3.5) {
        // Warm reflected colour at the tapered ends of the nape hairline.
        float thin=1.-smoothstep(.0,.55,UV.y);
        EMISSION+=vec3(.043,.026,.020)*(.24+.77*thin);
        ROUGHNESS=.71;
    } else if (mat>2.5) {
        // Nape fibres are brushed up to the single tie. The local tangent
        // follows the surface all the way around the occiput.
        float along=UV.y;
        float wave=az+.21*sin(4.*along+seed*21.)+.035*sin(14.*along);
        float detail=.16*cos(8.*wave)+.108*cos(15.*wave+seed*7.);
        detail*=1.-smoothstep(.018,.09,footprint);
        float tone=(.34+1.04*v)*(.78+.19*along+detail);
        ALBEDO=vec3(.024,.0178,.016)*tone;
        ROUGHNESS=.625+.088*seed;
        SPECULAR=.12;
        AO=.70+.26*root;
        float facing=.37+.63*abs(dot(eye,n));
        float shine=exp(-26.*comb*comb);
        EMISSION=gloss*.57+vec3(.014,.011,.010)*shine*(.53+detail)*facing+
                 vec3(.014,.0106,.009)*(.52+.12*root+detail)+ALBEDO*.18;
    } else if (mat>.5) {
        ALBEDO=(mat>1.5?vec3(.44,.259,.097):vec3(.246,.029,.014))*(.88+.19*stripe+.14*v);
        METALLIC=mat>1.5?.73:.045;
        ROUGHNESS=.49;
        EMISSION=ALBEDO*(mat>1.5?.145:.092);
        BACKLIGHT=vec3(.0);
    }
}
