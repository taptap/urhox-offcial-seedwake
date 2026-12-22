shader_type spatial;
render_mode shading_model_pbr, cull_back;
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wear : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_enable;
#define FRAME_COATING
#include "FrameWear.shaderinc"
varying vec3 stock;

#include "FrameFinish.shaderinc"
void vertex() {
    contact_map=frameLookup(float(VERTEX_ID));
    stock=VERTEX;
}

void fragment() {
    // Viaduct.road mounts the chevrons upright and the edge strips face up.
    float x=abs(stock.x);
    float arrow=1.-step(2.,x);
    float width=mix((x-3.33)/.046,(stock.y-.066)/.066,arrow);
    float px=max(.06,fwidth(width));
    float lens=clamp((.51+.5*px-abs(width))/px,0.,min(1.,1.02/px));
    float along=mix(stock.z,x/.779,arrow);
    float joint=abs(fract(along*5.)-.5);
    float brace=smoothstep(.416,.487,joint)*(1.-smoothstep(.025,.094,fwidth(along)));
    lens*=1.-brace;

    vec2 uv=UV*2.5;
    vec3 housing,orm,bump;
    frameCoating(uv,stock,housing,orm,bump);
    ALBEDO=mix(housing,vec3(.68,.214,.025),lens)*COLOR.rgb;
    float pocket=cavity(contact_map);
    float lip=brightRim(contact_map);
    METALLIC=mix(smoothstep(.32,.68,orm.b)*(1.-pocket)*.94,0.,lens);
    ROUGHNESS=mix(clamp(.25+.28*orm.g+.26*pocket-.135*lip,.17,.85),.13+.14*orm.g,lens);
    NORMAL_MAP=mix(bump,vec3(.5,.5,1.),.22+.65*lens);
    AO=orm.r*contactAO(contact_map);
    EMISSION=vec3(1.94,.652,.085)*lens*orm.r*(.6+.4*arrow);
}
