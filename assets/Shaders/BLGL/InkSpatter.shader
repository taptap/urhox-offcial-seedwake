// Velocity-aligned ink droplets, pearl edge and gold leaf.
// The two Cascade emitters share this surface and fade independently.
shader_type spatial;
render_mode shading_model_particle_unlit, blend_mix, depth_draw_never, cull_disabled;
void fragment() {
    vec2 p=UV*2.-1.;
    float leaf=step(.7,COLOR.r);
    float bend=p.y*p.y*.24;
    float x=p.x+bend;
    float r=length(vec2(x*(1.2+.51*p.y),p.y+.14));
    float d=min(r-.63,length(vec2(p.x+.38,p.y-.74))-.14);
    float aa=clamp(fwidth(d)*.67,.012,.27);
    float rim=smoothstep(-.16-aa,-.031+aa,d)*smoothstep(.03,.47,p.x-p.y*.48);
    vec3 color=mix(vec3(.006,.009,.012),vec3(1.19,1.04,.84),rim*.77);
    ALBEDO=mix(color,COLOR.rgb,leaf);
    ALPHA=(1.-smoothstep(-aa,aa,d))*COLOR.a*smoothstep(.28,1.,length(CAMERA_POSITION_WORLD-VERTEX));
}
