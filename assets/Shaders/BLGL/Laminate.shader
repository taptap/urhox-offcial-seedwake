shader_type spatial;
render_mode shading_model_pbr;
uniform vec3 coat=vec3(.41,.36,.29);
uniform float metal=.34;
uniform float rough=.45;
uniform sampler2D deposits : repeat_enable, filter_linear_mipmap;
#include "FrameWear.shaderinc"
varying vec3 casting;
void vertex() { casting=VERTEX; }
void fragment() {
    vec2 uv=UV+vec2(.17,.26);
    vec2 a,b,c;
    vec3 w=frameGrid(uv+frameKey(casting)*.37,a,b,c);
    vec2 dx=dFdx(uv),dy=dFdy(uv);
    vec3 scale=vec3(0.);
    for(int i=0;i<3;i++) {
        vec4 t=frameTap(i,a,b,c,uv,.61);
        scale+=frameWeight(i,w)*textureGrad(deposits,t.xy,wearRotate(dx,t.zw),wearRotate(dy,t.zw)).rgb;
    }
    float stains=frameExposure(casting*.25);
    vec3 albedo=coat*COLOR.rgb*(.704+.35*scale.b+.17*scale.g);
    ALBEDO=mix(albedo*.69,albedo*1.19,stains);
    METALLIC=metal;
    ROUGHNESS=rough*(.79+.33*stains+.17*scale.g);
    AO=.84+.16*scale.b;
}
