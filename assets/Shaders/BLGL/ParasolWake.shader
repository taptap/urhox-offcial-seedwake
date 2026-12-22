// The wake is a 3D wake front and individual sheets of water, oriented
// around the shaft. It follows the ferrule only until the contact frame.
shader_type spatial;
render_mode shading_model_unlit, blend_mix, cull_disabled, depth_draw_never;
uniform sampler2D ripples : repeat_enable, filter_linear_mipmap;
instance uniform vec4 pulse=vec4(0.);
instance uniform vec4 path0=vec4(0.);
instance uniform vec4 path1=vec4(0.);
instance uniform vec4 path2=vec4(0.);
instance uniform vec4 path3=vec4(0.);
instance uniform vec4 path4=vec4(0.);
varying vec4 strand;
varying vec3 flow;
void vertex() {
    float id=floor(COLOR.r*255.+.5);
    float k=COLOR.g;
    float h=COLOR.b;
    float u=VERTEX.x+.5;
    float v=VERTEX.y*2.;
    float e=clamp(pulse.x,0.,1.);
    float ring=1.-step(3.5,id);
    float fleck=step(39.5,id);
    float store=1.-step(.5,abs(pulse.z-1.));
    float scatter=1.-store;
    float t=1.-(1.-e)*(1.-e);
    float theta=6.2831853*k+u*.39+e*.31;
    float r=.418+t*(.36+.21*h)+u*(.09+.27*k)*(.39+t);
    float z=.603+t*(.37+.50*k)+(.4-h)*u*.25;
    float spread=(.015+.055*h)*(1.4-t)*sin(3.14159*u);
    if (id<3.5) {
        theta=u*6.2831853;
        float crest=.025*sin(9.*theta+id+7.*e)+.019*cos(14.*theta-2.*e);
        r=.487+t*(.58-.068*id)+crest*(.4+.7*t);
        z=.578+.14*id*t+.31*t+.061*sin(4.*theta+id+3.*e);
        spread=(.038+.065*k)*(1.2-.5*t);
    } else if (id>39.5) {
        theta=6.2831853*k+.35*e;
        r=.431+t*(.28+.72*h)+(.06+.08*k)*(u-.5);
        z=.589+e*(1.10*k+.22)+u*.045;
        spread=(.008+.013*k)*(1.-e*.67)*sin(3.14159*u);
    }
    if (store>.5) {
        float wave=fract(pulse.w*.72+h);
        theta+=pulse.w*.73;
        r=.553+(1.-ring)*(.155*(1.-wave)+.023*u)+.012*id*ring;
        z=.555+(1.-ring)*(.093*u+.14*(1.-wave))+.031*sin(6.*theta+pulse.w*3.);
        spread*=mix(.54,.17,ring);
    }
    vec3 normal=vec3(cos(theta),sin(theta),0.);
    vec3 tangent=vec3(-normal.y,normal.x,0.);
    vec3 p=vec3(normal.xy*r,z);
    p+=mix(tangent*spread*v,normal*spread*v,ring);
    p.z+=spread*v*.72;
    p.y-=scatter*e*e*(.08+.24*h)*fleck;
    if (pulse.z>2.5) {
        // Countercharge. The shield compresses a bow wave and leaves slender
        // spirals streaming aft instead of another expanding impact ring.
        float ang=mix(k*6.2831853+.61*u-e*.56,u*6.2831853,ring);
        float tail=(1.-ring)*mix(u,k*.79+u*.048,fleck);
        float width=mix(.019+.03*h,.032,ring)*(1.-.7*fleck);
        float d=.527+.093*t+(.15+.24*h)*tail+v*width;
        d+=ring*(.011*sin(12.*ang+e*14.)+.021*id);
        float lead=.593+.49*t-.082*id*ring;
        float end_z=lead-tail*(.25+.38*k)*(.58+t);
        vec2 radial=vec2(cos(ang),sin(ang));
        p=vec3(radial*d,end_z)+vec3(-radial.y,radial.x,.37)*v*width;
        p.z+=.033*cos(6.*ang+4.*e);
    } else if (pulse.z>1.5) {
        // Smooth quartic sweep with a slim leading edge and a broken tail.
        float m=mix(k*.94+.055*u,u,ring);
        float iw=1.-m;
        vec3 arc=path0.xyz*(iw*iw*iw*iw)+4.*path1.xyz*(m*iw*iw*iw)
            +6.*path2.xyz*(m*m*iw*iw)+4.*path3.xyz*(m*m*m*iw)+path4.xyz*(m*m*m*m);
        vec3 from_hand=normalize(arc-vec3(0.,1.04,.17));
        float width=mix(.008*sqrt(max(.0,sin(u*3.141593))),.072+.011*id*ring,ring);
        p=arc+from_hand*((h-.74)*(.052+.18*m)+v*width+ring*.086);
        p.y+=(h-.5)*(.029+(1.-ring)*.19*m)+v*width*.57;
        p+=from_hand*(.07*u*(1.-ring)+.13*k*fleck*m);
    }
    VERTEX=p;
    strand=vec4(u,v,k,h);
    flow=vec3(ring,fleck,id);
}
void fragment() {
    float u=strand.x;
    float v=strand.y;
    float k=strand.z;
    float h=strand.w;
    float ring=flow.x;
    float fleck=flow.y;
    float front=flow.z;
    vec2 uv=vec2(u*(1.2+ring*4.9)-pulse.w*.28,v*.09+.7*k);
    float a=texture(ripples,uv).g;
    float b=texture(ripples,uv*vec2(2.77,1.3)).b;
    float foam=smoothstep(.26,.79,.69*a+.61*b);
    float lip=exp(-abs(v+.45*(a-.4))*12.);
    float drops=smoothstep(.28,.91,foam+h*.5)*exp(-3.*v*v);
    float taper=mix(pow(max(0.,sin(3.14159*u)),.58),1.,ring);
    float streak=(.22*foam+.8*lip)*exp(-v*v*2.6)*(.45+.65*b);
    float alpha=mix(streak,drops,fleck)*taper;
    float hold=1.-step(.5,abs(pulse.z-1.));
    float trim=step(3.5,front)*(1.-fleck)*hold;
    float glint=.52+.47*sin(strand.x*18.84956+front*1.47-4.1*pulse.w);
    alpha*=mix(1.,mix(.55,1.26,glint)*mix(1.,.09,step(1.5,front)*ring),hold);
    alpha*=pulse.y*(1.-.79*trim);
    vec3 sea=mix(vec3(.011,.46,.67),vec3(.129,1.45,1.65),foam);
    vec3 pearl=mix(vec3(.45,1.39,1.67),vec3(2.9,1.42,.40),step(.86,k));
    ALBEDO=mix(sea,pearl,max(lip,fleck))*(1.27-.18*hold);
    if (pulse.z>2.5) {
        alpha*=mix(.51,1.3,ring)*(1.-.48*fleck);
        ALBEDO=mix(ALBEDO,vec3(2.6,1.55,.48),.65*(1.-step(1.5,front)));
    } else if (pulse.z>1.5) {
        alpha*=mix((1.-k*.76)*(.11+.33*step(.89,h)),1.-smoothstep(.03,1.,u),ring);
        ALBEDO=mix(ALBEDO,vec3(2.3,.79,.19),1.-step(.5,front));
    }
    ALPHA=clamp(alpha,0.,.92);
}
