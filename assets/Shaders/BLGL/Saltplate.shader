// Salt streaks run down the whole casting, across the seams in the baked UVs.
shader_type spatial;
render_mode shading_model_pbr, cull_back;
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wear : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float backlight=0.;
#define FRAME_COATING
#include "FrameWear.shaderinc"
varying vec3 stock;
#include "FrameFinish.shaderinc"
void vertex() {
    contact_map=frameLookup(float(VERTEX_ID));
    stock=VERTEX;
}
void fragment() {
    vec2 st=UV*1.63+vec2(.18,.32);
    vec3 finish,orm,bump;
    frameCoating(st,stock,finish,orm,bump);
    vec2 runoff=vec2(stock.x+.71*stock.z,.131*stock.y)+frame_offset;
    float scale=frameExposure(stock);
    vec3 film=texture(wear,runoff+vec2(.42*scale,.34*wearNoise(runoff*.69))).rgb;
    film.g=mix(film.g,scale,.37);
    float pits=smoothstep(.092,.316,orm.b+.23*film.b)*smoothstep(.15,.58,scale+.095*film.g);
    float salt=smoothstep(.38,.69,film.g+.19*orm.g+.41*film.b);
    vec3 pigment=finish*COLOR.rgb;
    vec3 oxide=mix(vec3(.31,.126,.046),vec3(.025,.131,.135),salt);
    vec3 casing=mix(pigment*(1.43-.62*salt),oxide,pits);
    vec3 lamp=vec3(2.77,1.118,.277)*COLOR.rgb*(1.-.67*salt)*(1.-.76*pits)*film.r;
    ALBEDO=mix(casing,pigment*.33,backlight);
    NORMAL_MAP=mix(vec3(.5,.5,1.),bump,.81-.59*backlight);
    float joint=cavity(contact_map);
    float exposed=brightRim(contact_map);
    float chalk=smoothstep(.26,.72,contact_map.a)*.7+.3*scale;
    ALBEDO*=mix(vec3(1.022,.997,.921),vec3(.69,.86,.876),chalk)*(.99-.3*joint);
    float bare=pits*exposed*(1.-salt);
    ROUGHNESS=mix(clamp(.25+.31*chalk+.12*salt+.27*joint-.13*exposed,.2,.91),
                  .158+.18*salt,backlight);
    METALLIC=.93*bare*(1.-joint)*(1.-backlight);
    AO=orm.r*contactAO(contact_map);
    EMISSION=mix(casing*vec3(.24,.087,.029),lamp,backlight);
}
