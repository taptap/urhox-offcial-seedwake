// Per-component finish for the metal skeleton, rubber seals and prepreg.
// Reuse the engine baker's linear ORM and encoded albedo; authored grain
// (including carbon weave) follows the original rest UVs.
shader_type spatial;
render_mode shading_model_pbr, cull_back;
#include "FrameWear.shaderinc"
#include "FrameFinish.shaderinc"
uniform sampler2D albedo_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint_color=vec4(1.);
uniform vec2 uv_scale=vec2(1.);
uniform float tint_mode=0.;
uniform float vertex_color_scale=1.;
// Reference roughness, metal fraction, texture rotation, polish sensitivity.
uniform vec4 frame_spec=vec4(.4,.9,1.,1.);
varying vec3 part;

void vertex() {
    part=VERTEX;
    contact_map=frameLookup(float(VERTEX_ID));
}

vec3 decodeStock(vec3 c) {
    return mix(c/12.92,pow((c+.055)/1.055,vec3(2.4)),step(vec3(.04045),c));
}

void fragment() {
    vec2 uv=UV*uv_scale;
    vec2 dx=dFdx(uv),dy=dFdy(uv);
    vec2 a,b,c;
    vec3 weights=frameGrid(uv+frameKey(part)*.51,a,b,c);
    vec4 color=vec4(0.);
    vec3 orm=vec3(0.);
    vec2 slope=vec2(0.);
    // Do not cut the moulded pattern where the sample triangles meet.
    bool patterned=frame_spec.z<0.;
    int count=patterned ? 1 : 3;
    for(int i=0;i<count;i++) {
        vec4 tap=patterned ? vec4(uv,1.,0.) : frameTap(i,a,b,c,uv,frame_spec.z);
        float w=patterned ? 1. : frameWeight(i,weights);
        vec2 gx=wearRotate(dx,tap.zw),gy=wearRotate(dy,tap.zw);
        vec4 sample0=textureGrad(albedo_map,tap.xy,gx,gy);
        color+=w*vec4(decodeStock(sample0.rgb),sample0.a);
        orm+=w*textureGrad(orm_map,tap.xy,gx,gy).rgb;
        slope+=w*frameSlope(textureGrad(normal_map,tap.xy,gx,gy).xy,tap.zw);
    }
    vec3 base=color.rgb*tint_color.rgb;
    if(tint_mode>1.5) {
        float shade=clamp(dot(color.rgb,vec3(.3333))/.19,.55,1.35);
        base=mix(color.rgb,tint_color.rgb*shade,color.a*.96);
    } else if(tint_mode>.5) {
        base=color.rgb+tint_color.rgb*color.a;
    }
    base*=COLOR.rgb*vertex_color_scale;
    float sweep=frameExposure(part);
    float recess=cavity(contact_map);
    float batch=smoothstep(.28,.71,contact_map.a);
    float rim=brightRim(contact_map);
    float polished=frame_spec.w*rim*(.57+.37*sweep);
    float worn=clamp(.78*recess+.62*max(0.,orm.g-.47),0.,1.);
    float tarnish=smoothstep(.34,.86,worn+.26*sweep);
    float active=frame_spec.y;
    vec3 stockTint=mix(vec3(1.14,1.09,.97),vec3(.665,.779,.88),batch);
    vec3 exposed=mix(base*stockTint,vec3(.51,.535,.56)*COLOR.rgb,polished*active*.54);
    vec3 oxide=mix(exposed*vec3(.58,.49,.39),vec3(.094,.05,.028),active*.45);
    ALBEDO=mix(exposed,oxide,tarnish*.77)*(.88+.23*sweep);
    ROUGHNESS=clamp(frame_spec.x+.155*(batch-.5)+.31*(orm.g-.43)+.33*worn-.16*polished,.132,.92);
    METALLIC=active*(1.-tarnish*.91);
    NORMAL_MAP=vec3(.5+slope*(.83-.34*polished),1.);
    AO=orm.r*contactAO(contact_map);
    SPECULAR=.5;
}
