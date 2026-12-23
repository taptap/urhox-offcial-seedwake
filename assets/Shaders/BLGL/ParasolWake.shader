// Four long ribbons and two sizes of splatter. The parasol revolves
// around its shaft, the blade follows a world-space history of its tip.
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
        spread=(.106-.015*id)*(1.12-.4*t);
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
        float beat=max(0.,pulse.y-.85);
        r+=.014*sin(3.*theta+pulse.w)+.008*cos(theta*7.)+.135*beat;
        spread=mix(spread*(.54+beat),.038+.086*beat,ring);
    }
    vec3 normal=vec3(cos(theta),sin(theta),0.);
    vec3 tangent=vec3(-normal.y,normal.x,0.);
    vec3 p=vec3(normal.xy*r,z);
    p+=mix(tangent*spread*v,normal*spread*v,ring);
    p.z+=spread*v*.72;
    p.y-=scatter*e*e*(.08+.24*h)*fleck;
    if (pulse.z>2.5) {
        // Rush coils the brush around the rim and draws the loose tips aft.
        float ang=mix(k*6.2831853+.61*u-e*.56,u*6.2831853,ring);
        float tail=(1.-ring)*mix(u,k*.79+u*.048,fleck);
        float width=mix(.023+.032*h,.058,ring)*(1.-.7*fleck);
        float d=.527+.093*t+(.15+.24*h)*tail+v*width;
        d+=ring*(.011*sin(12.*ang+e*14.)+.021*id);
        float lead=.593+.49*t-.082*id*ring;
        float end_z=lead-tail*(.25+.38*k)*(.58+t);
        vec2 radial=vec2(cos(ang),sin(ang));
        p=vec3(radial*d,end_z)+vec3(-radial.y,radial.x,.37)*v*width;
        p.z+=.033*cos(6.*ang+4.*e);
    } else if (pulse.z>1.5) {
        // The first ribbon is the brush belly. The remaining three separate
        // into finer lines, all meeting at the sampled edge of the blade.
        float m=mix(k*.92+.077*u,u,ring);
        float iw=1.-m;
        vec3 arc=path0.xyz*(iw*iw*iw*iw)+4.*path1.xyz*(m*iw*iw*iw)
            +6.*path2.xyz*(m*m*iw*iw)+4.*path3.xyz*(m*m*m*iw)+path4.xyz*(m*m*m*m);
        vec3 outwards=normalize(arc-vec3(0.,1.04,.17));
        float taper=pow(max(0.,sin(m*3.141593)),.59);
        float width=.019*iw+(.19-.038*id*ring)*taper;
        float loose=(h-.48)*(.06+.68*m)+.04*k;
        float offset=mix(loose,(.077*id-.075)*taper,ring);
        width=mix((.012+.016*h)*sin(u*3.14159),width,ring);
        p=arc+outwards*(offset+v*width);
        p.y+=v*width*.79+(1.-ring)*((h-.5)*.36*m-.16*m*m);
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
    float id=flow.z;
    float hold=1.-step(.5,abs(pulse.z-1.));
    float sword=1.-step(.5,abs(pulse.z-2.));
    float rush=step(2.5,pulse.z);
    vec3 soot=vec3(.002,.004,.005);
    vec3 pearl=vec3(1.25,1.12,.91);
    vec3 gold=vec3(2.72,1.26,.23);
    vec2 paper=vec2(u*(.34+1.11*(1.-sword))+.117*id-pulse.w*.042,v*.98+.39*k);
    vec3 grain=texture(ripples,paper).rgb;
    float hair=texture(ripples,paper*vec2(1.17,2.73)).r;
    float ink=.52*grain.r+.32*hair+.16*grain.g;
    vec3 col=soot;
    float alpha=0.;
    if (ring>.5) {
        float rad=u*6.2831853+id*1.73+pulse.w*.34;
        float thick=.52+.27*sin(2.*rad)+.11*cos(5.*rad+1.);
        float gap=smoothstep(-.76,-.28,sin(rad*3.+.4)+.47*cos(rad*2.));
        float fade=mix(gap,smoothstep(0.,.09,u)*(1.-smoothstep(.54,1.,u)),sword);
        float pressure=mix(thick,.65+.14*sin(u*6.2),sword);
        float y=v+.12*sin(rad*3.)+.12*(grain.b-.5);
        float aa=clamp(fwidth(y),.014,.18);
        float dry=smoothstep(.1,.51,ink+.23*(1.-u*sword));
        float belly=1.-smoothstep(pressure-.08-aa,pressure+.068+aa,abs(y)+.38*(.39-ink));
        float ridge=1.-smoothstep(.0,.086+aa,abs(y-pressure*.71+.08*(hair-.42)));
        float split=1.-smoothstep(.015,.056+aa,abs(y+.51*pressure+.07*cos(rad*4.)));
        float fine=1.-smoothstep(.008,.13+aa*.8,abs(y+.05*(grain.r-.33)));
        col=mix(soot,vec3(.022,.034,.037),ink);
        if (id<.5) {
            col=mix(col,pearl,max(ridge*.84,.54*split*hair));
            alpha=max(ridge,belly*(.21+.79*dry));
        } else if (id<1.5) {
            col=gold;
            alpha=fine*(.19+.73*dry)*(.71+.29*cos(rad*3.));
        } else {
            col=mix(soot,pearl,step(2.5,id));
            alpha=max(split,fine)*dry*(1.-.58*step(2.5,id));
        }
        alpha*=fade;
    } else {
        float wet=1.-smoothstep(.36,.84,abs(v)+.35*(.39-ink));
        float endFade=smoothstep(.02,.16,u)*(1.-smoothstep(.63,1.,u));
        float leaf=step(.84,h);
        col=mix(soot,mix(pearl,gold,step(.93,h)),leaf);
        alpha=wet*endFade*(.41+.59*ink)*(1.-.7*sword*k);
        alpha*=mix(.58,1.,fleck)*(1.-.58*hold)*(1.-.32*rush);
    }
    ALBEDO=col;
    ALPHA=clamp(alpha*pulse.y,0.,.98);
}
