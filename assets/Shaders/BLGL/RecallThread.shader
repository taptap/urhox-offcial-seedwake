// Two braided glints carried on a single camera-facing ribbon.
// Node origin is the current chest socket, so the path always ends there.
shader_type spatial;
render_mode shading_model_unlit, blend_add, depth_draw_never, cull_disabled, fog_disabled;
instance uniform vec4 source_pos=vec4(0.);
instance uniform vec4 control_a=vec4(0.);
instance uniform vec4 control_b=vec4(0.);
instance uniform vec4 thread_colour=vec4(1.,.57,.19,1.);
instance uniform vec4 stroke=vec4(0.);
varying vec4 strip;
varying vec3 tone;
void vertex() {
    float x=VERTEX.x+.5;
    float y=VERTEX.y*2.;
    float u=mix(stroke.x,stroke.y,x);
    float v=1.-u;
    vec3 p=source_pos.xyz*v*v*v+3.*control_a.xyz*u*v*v+3.*control_b.xyz*u*u*v;
    vec3 along=(control_a.xyz-source_pos.xyz)*v*v+2.*(control_b.xyz-control_a.xyz)*u*v-control_b.xyz*u*u;
    vec3 eye=CAMERA_POSITION_WORLD-MODEL_MATRIX[3].xyz-p;
    vec3 edge=cross(eye,along);
    edge/=max(.0001,length(edge));
    float radius=(.047+.067*sin(3.141593*x))*(.24+.76*smoothstep(0.,.58,x));
    VERTEX=p+edge*y*radius;
    strip=vec4(x,y,stroke.z*smoothstep(.22,1.03,length(eye)),u*16.-stroke.w*9.);
    tone=thread_colour.rgb;
}
void fragment() {
    float x=strip.x;
    float y=strip.y;
    float braid=sin(strip.w)*.56*sin(3.141593*x);
    float energy=smoothstep(0.,.58,x)*strip.z;
    float a=exp(-abs(y-braid)*12.);
    float b=exp(-abs(y+braid)*19.);
    ALBEDO=energy*(tone*(.52*exp(-y*y*5.)+1.4*a+.64*b)+vec3(1.,.91,.73)*a*a);
    ALPHA=1.-smoothstep(.71,1.,abs(y));
}
