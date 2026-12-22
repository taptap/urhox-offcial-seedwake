// Salt-worn harness. Put the wear and fibre in rest UVs so both follow the stirrups.
shader_type spatial;
render_mode shading_model_pbr;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;

#include "FrameWear.shaderinc"
varying vec3 leather;
#include "FrameFinish.shaderinc"
void vertex() {
    contact_map=frameLookup(float(VERTEX_ID));
    leather=VERTEX;
}

void fragment() {
    vec2 st=UV*4.2;
    vec2 a,b,c;
    vec3 w=frameGrid(st+frameKey(leather),a,b,c);
    vec2 du=dFdx(st),dv=dFdy(st);
    vec3 patina=vec3(0.);
    vec2 slope=vec2(0.);
    for(int i=0;i<3;i++) {
        vec4 t=frameTap(i,a,b,c,st,.23);
        float weight=frameWeight(i,w);
        vec2 dx=wearRotate(du,t.zw),dy=wearRotate(dv,t.zw);
        patina+=weight*textureGrad(grain,t.xy,dx,dy).rgb;
        slope+=weight*frameSlope(textureGrad(relief,t.xy*2.857,dx*2.857,dy*2.857).rg,t.zw);
    }
    vec3 pores=texture(grain,UV*vec2(23.,17.)+frameKey(leather)*.36).rgb;
    float rub=smoothstep(.23,.78,patina.g+.16*pores.b-.10*pores.g);
    float scuff=smoothstep(.17,.53,patina.b);
    vec3 hide=mix(vec3(.182,.064,.028),vec3(.419,.173,.074),rub);
    ALBEDO=mix(hide,vec3(.46,.239,.104),.73*scuff)*COLOR.rgb*(.68+.56*pores.g);
    NORMAL_MAP=vec3(.5+.54*slope,1.);
    float fold=cavity(contact_map);
    float burnish=brightRim(contact_map)*(.32+.56*rub);
    float grainTone=smoothstep(.24,.78,contact_map.a);
    ALBEDO*=mix(vec3(1.03,.946,.782),vec3(.649,.493,.372),grainTone)*(.99-.36*fold);
    float oil=smoothstep(.38,.76,frameExposure(leather*2.33)+.12*rub)*(1.-fold);
    ALBEDO*=mix(vec3(1.04,1.,.97),vec3(.678,.532,.48),oil);
    ROUGHNESS=clamp(.485+.123*grainTone-.12*oil-.089*burnish+.17*(pores.g-.5)+.14*scuff+.22*fold,.31,.84);
    METALLIC=0.;
    AO=patina.r*contactAO(contact_map);
    SPECULAR=.33;
}
