// Bioluminescent pigments along the marginal vein. UVs run base to tip on each petal.
shader_type spatial;
render_mode shading_model_pbr, cull_disabled;
uniform float afterglow=0.;
// Only field blooms receive this value. Stalks and lift souvenirs keep their colour.
uniform float gathered=0.;
void vertex() {
    float v=clamp(VERTEX.y+.23,0.,1.);
    float r=length(VERTEX.xz);
    // Curl the outer laminae back toward the pistil, keeping the base attached.
    float fold=gathered*smoothstep(.09,.81,r);
    VERTEX.xz*=1.-.36*fold;
    VERTEX.y+=.21*fold;
    VERTEX.x+=.023*sin(TIME*1.73+VERTEX.y*4.8)*v;
    VERTEX.y+=.021*sin(TIME*1.47+VERTEX.x*3.4+VERTEX.z*5.2)*r;
}
void fragment() {
    float u=abs(UV.x-.5)*2.;
    float veins=cos((u-.48*sin(UV.y*1.38))*52.3);
    float spine=exp(-u*23.)+.71*smoothstep(.87,.98,u)+.46*pow(max(0.,veins),7.);
    float speck=sin(UV.y*173.+5.1*veins)*sin(u*99.)*.034;
    vec3 mixin=COLOR.rgb*(.79+.12*veins+speck+spine*.44);
    vec3 resting=mix(mixin,vec3(.32,.48,.44)*(.32+dot(mixin,vec3(.28,.55,.17))),.63);
    ALBEDO=mix(mixin,resting,gathered);
    BACKLIGHT=COLOR.rgb*(.93-.62*gathered);
    ROUGHNESS=.436+u*.28;
    SPECULAR=.38;
    NORMAL=normalize(NORMAL+(FRONT_FACING?1.:-1.)*vec3(.02,.12,.02));
    float pulse=sin(5.6*UV.y+TIME*2.97)*.5+.5;
    EMISSION=mixin*(.16+.81*spine*pulse+afterglow*(.51+spine*2.))*(1.-.95*gathered);
}
