// Two-sided cutouts share the opaque skin's instance layout and eyelid arc.
shader_type spatial;
render_mode shading_model_pbr, cull_disabled;
#include "Lustre.shaderinc"
uniform sampler2D pigment : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_tex : filter_linear_mipmap_anisotropic;
uniform float lash = 0.;
instance uniform float shutter = 0.;
instance uniform vec2 billow = vec2(0.);
instance uniform vec2 sky_state = vec2(0.);
instance uniform vec4 thread_glow = vec4(0.);

void vertex() {
    float lid=lash*COLOR.g*shutter;
    // Only the distal half of the upper fan folds over the lower lashes.
    float tip=lash*(1.-smoothstep(.016,.215,UV.y));
    VERTEX.y-=.0115*lid+tip*(.0011+.0078*shutter);
    VERTEX.z+=.005*lid*(1.-shutter);
}

void fragment() {
    vec4 base=texture(pigment,UV);
    vec4 detail=texture(detail_tex,UV);
    ALPHA=base.a;
    ALPHA_SCISSOR_THRESHOLD=mix(.51,.56,lash)-.13*smoothstep(.002,.023,fwidth(UV.x));
    ALBEDO=base.rgb+lash*vec3(.022,.01,.006);
    SPECULAR=.14;
    ROUGHNESS=.64;
    if (lash<.5) {
        base.rgb*=vec3(.55,.78,.88);
        ALBEDO=base.rgb;
        vec3 eye=normalize(CAMERA_POSITION_WORLD-VERTEX);
        float value=clamp(3.4*sqrt(base.r)+.21*(detail.r*2.-1.),.12,1.);
        float through=smoothstep(.16,.93,-dot(eye,MAIN_LIGHT_DIRECTION));
        vec3 glint=silk_return(NORMAL,BINORMAL,eye,MAIN_LIGHT_DIRECTION,MAIN_LIGHT_COLOR,value);
        vec2 xy=detail.rg*2.-1.;
        NORMAL_MAP=vec3(detail.rg,.5+.5*sqrt(max(0.,1.-dot(xy,xy))));
        NORMAL_MAP_DEPTH=.58;
        ROUGHNESS=mix(.64,detail.b,.47);
        EMISSION=glint*(.86-.33*sky_state.x)+base.rgb*.18;
        BACKLIGHT=vec3(.046,.026,.014)*(.5+.6*value)*through;
    } else {
        EMISSION=vec3(.018,.009,.005)*(1.-.8*sky_state.y);
    }
}
