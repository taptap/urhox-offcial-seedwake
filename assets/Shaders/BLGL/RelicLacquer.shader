// Painted cedar, dyed binding and the keeper's paper. All use the original
// vertex pigments, with a warm rim that survives the blue light of the station.
shader_type spatial;
render_mode shading_model_pbr, cull_disabled;
varying vec3 local_pos;
void vertex() { local_pos=VERTEX; }
void fragment() {
    vec3 p=local_pos;
    float grain=p.y+.012*sin(p.x*22.+p.z*13.)+.003*sin(p.y*41.+p.x*62.);
    float fibres=sin(431.*grain)*.055/(1.+129.*fwidth(grain));
    float tint=.93+.058*sin(147.*grain)+fibres;
    float edge=pow(1.-clamp(abs(dot(NORMAL,VIEW)),0.,1.),3.);
    vec3 paint=COLOR.rgb*tint;
    ALBEDO=paint;
    METALLIC=.056;
    ROUGHNESS=.49+.074*sin(p.x*47.+p.z*92.);
    BACKLIGHT=.33*paint;
    EMISSION=paint*.29+vec3(1.,.46,.09)*edge*(.28+.11*cos(TIME*2.78+p.y*5.));
}
