// Lamp panes and light strips. Under water the glow fades with distance like
// everything else, red first, so far panes sink into the haze instead of
// floating in front of it. Above the surface nothing changes.
shader_type spatial;
render_mode shading_model_pbr;
uniform vec3 hue=vec3(.09,3.1,3.7);
uniform vec3 body=vec3(.20,.59,.61);
void fragment() {
    vec3 eye=CAMERA_POSITION_WORLD-VERTEX;
    float span=length(eye);
    float wet=smoothstep(.1,-.7,VERTEX.y);
    vec3 water=exp(-span*vec3(.20,.074,.066));
    // A pane is brightest where it faces the eye. At a slant its frame shades it.
    float open=.52+.48*pow(clamp(dot(NORMAL,eye/max(span,.01)),0.,1.),1.6);
    ALBEDO=body;
    ROUGHNESS=.26;
    METALLIC=.28;
    EMISSION=hue*mix(vec3(1.),water*.72,wet)*open;
}
