// Boat flares and the three farewell figures share one pearl-centred glow.
// Camera-facing billboards are positioned by the score. No screen-space
// additive overlay and no extra lights in the shadow atlas.
shader_type spatial;
render_mode shading_model_unlit, blend_add, depth_draw_never, cull_disabled, fog_disabled;
instance uniform vec4 signal_tone=vec4(1.,.48,.12,1.);
varying vec4 glow;
void vertex() {
    vec3 point=MODEL_MATRIX[3].xyz;
    float depth=length(point-CAMERA_POSITION_WORLD);
    float shimmer=.91+.09*cos(TIME*4.17+dot(point,vec3(.15,.41,.23)));
    glow=vec4(signal_tone.rgb*shimmer,signal_tone.a*smoothstep(.54,1.67,depth));
}
void fragment() {
    vec2 q=UV*2.-1.;
    float r2=dot(q,q);
    float halo=.15*exp(-r2*5.62)+.58*exp(-r2*26.);
    float ray=exp(-abs(q.x)*59.-abs(q.y)*3.86)+.53*exp(-abs(q.y)*69.-abs(q.x)*5.36);
    float pearl=exp(-r2*137.);
    ALBEDO=glow.w*(glow.rgb*(halo+.36*ray)+vec3(1.61,1.49,1.22)*pearl);
    ALPHA=1.-smoothstep(.52,.964,r2);
}
