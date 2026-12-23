// A spindle of sunlit fibres, anchored at the keepsake. Depth-tested
// geometry keeps the glow behind walls, foliage and the moving player.
shader_type spatial;
render_mode shading_model_unlit, blend_add, depth_draw_never, cull_disabled, fog_disabled;
varying vec2 chart;
varying float phase;
void vertex() {
    chart=vec2(VERTEX.x*2.,.5-VERTEX.z);
    phase=TIME+dot(MODEL_MATRIX[3].xyz,vec3(.27,0.,.32));
}
void fragment() {
    float x=chart.x;
    float y=chart.y;
    float t=phase;
    float u=y-.32;
    float r=abs(x);
    float gate=smoothstep(.01,.24,y)*(1.-smoothstep(.64,.99,y));
    float lift=.61+.39*sin(14.*y-t*4.);
    float wind=sin(9.*y-2.*t)*.116;
    float spine=exp(-r*36.)*(.58+.42*lift);
    float strand=exp(-abs(x-wind)*93.)*lift+exp(-abs(x+.74*wind)*109.)*(1.-.48*lift);
    float mist=.29*exp(-r*5.5)+.075*exp(-r*2.8);
    float body=exp(-4.6*x*x-67.*u*u);
    float knot=.815+.042*sin(2.3*t);
    float v=abs(y-knot)*3.45;
    float star=exp(-r*52.-v*4.3)+exp(-r*7.1-v*70.)+.65*exp(-88.*(r*r+v*v));
    float grains=0.;
    for(int i=0;i<9;i++) {
        float seed=float(i);
        float travel=fract(seed*.618+t*(.28+.022*mod(seed,4.)));
        float dx=x-(.22+.48*travel)*sin(4.71*travel+seed*2.16+.73*t);
        float dy=(u+.14-.73*travel)*3.45;
        float d=abs(dx)+abs(dy)*.47;
        grains+=exp(-54.*d)*sin(3.14159*travel);
    }
    vec3 amber=vec3(1.,.406,.067);
    vec3 honey=vec3(1.,.775,.307);
    ALBEDO=amber*(.51*body+gate*(mist+spine))+
        honey*(strand*gate*.65+grains*4.4+star*4.2)+vec3(.94,1.,.89)*star*2.3;
    ALPHA=(1.-smoothstep(.73,1.,r))*smoothstep(.0,.12,y)*(1.-smoothstep(.924,1.,y));
}
