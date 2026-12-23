// Plane X runs from the tail to the nib. Y crosses the brush.
// ink_state = gesture, local clock, opacity, pressure.
shader_type spatial;
render_mode shading_model_unlit, blend_mix, cull_disabled, depth_draw_never;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
instance uniform vec4 ink_state=vec4(0.);
varying vec2 paper;
void vertex() {
    paper=VERTEX.xy;
}
void fragment() {
    vec2 p=paper;
    float mode=ink_state.x;
    float t=ink_state.y;
    float load=ink_state.w;
    vec3 soot=vec3(.001,.002,.003);
    vec3 wash=vec3(.016,.022,.025);
    // Preserve the ink body in the fog, only lift the reflective edges.
    float depth=1.-smoothstep(-1.45,-.16,CAMERA_POSITION_WORLD.y);
    vec3 ivory=vec3(.86,.75,.59)*(1.+3.5*depth);
    vec3 gilt=vec3(3.42,1.65,.32)*(1.+3.*depth);
    vec3 col=soot;
    float alpha=0.;
    if (mode<2.5) {
        // An irregular wet spine, a thin gold tip and split dry bristles.
        float cord=1.-step(.5,mode);
        float mirror=step(1.5,mode);
        float u=.5+.5*p.x;
        float run=t*mix(2.3,1.34,mirror);
        float sweep=sin(3.14159*u);
        float tail=(1.-cord)*(1.-mirror)*(1.-u);
        float y=p.y+(.13+.19*tail)*sin(8.*u-run)*sweep+(.047+.17*tail)*sin(15.*u-2.*run);
        vec3 g=texture(grain,vec2(u*.24-.042*run,y*.78+load*.23)).rgb;
        float fibre=texture(grain,vec2(u*.53-.08*run,y*2.34)).r;
        float ink=.51*g.r+.26*g.g+.23*fibre;
        float tip=mix(.07+.64*pow(max(0.,sweep),.52)*(.35+.85*u),.32+.21*sweep,mirror);
        float gap=abs(y+.075*(g.b-.5));
        float aa=clamp(fwidth(y),.008,.24);
        float body=1.-smoothstep(tip-.085-aa,tip+.084+aa,gap+.25*(.39-ink));
        float dry=smoothstep(.16,.51,ink+.44*u-tail*.17);
        float ridge=1.-smoothstep(.018,.067+aa*.68,abs(y+.46*tip+.05*(fibre-.5)));
        float hair=1.-smoothstep(.0,.026+aa*.57,abs(y-.83*tip-.06*sin(11.*u)));
        float key=1.-smoothstep(.017,.062+aa*.67,abs(p.y+.018*sin(9.*u)));
        float bead=pow(max(0.,cos(12.56637*(u*.94-t*(.87+.32*load)))),12.);
        float light=key*(.21+.79*bead)*cord;
        float shimmer=mix(smoothstep(.74,1.,u),.44+.56*bead,mirror);
        col=mix(soot,wash,ink);
        col=mix(col,ivory,clamp(ridge*(.36+.64*fibre)+.72*hair,0.,1.));
        col=mix(col,gilt,clamp(max(key*shimmer,max(light,.47*hair*fibre)),0.,1.));
        if (mirror>.5) col=mix(col,mix(ivory,gilt,load),key*(.61+.39*bead));
        alpha=max(body*(.62+.37*dry)*mix(dry,1.,mirror),max(.86*hair*dry,.9*ridge*ink));
        alpha=max(alpha,max(light,key*mirror));
        alpha*=1.-tail*(1.-smoothstep(.08,.52,ink+.25*sin(u*18.)));
        alpha*=smoothstep(0.,.082,u)*(1.-smoothstep(.971,1.,u));
    } else {
        // Split enso. The head is wet, the trailing edge resolves to hairs.
        float r=length(p);
        float aim=1.-step(3.5,mode);
        float echo=step(5.5,mode);
        float mark=step(4.5,mode)*(1.-echo);
        float a=atan(p.y,p.x+.00001)+mix(.41*t,1.32*t,aim);
        a=mix(a,-a+1.7,echo);
        float u=fract(.5+a*.15915494);
        float fade=smoothstep(.006,.084,u)*(1.-smoothstep(.85,1.,u));
        float wave=.031*sin(3.*a+.5)+.017*sin(7.*a-1.4)+.012*cos(13.*a);
        float v=r-.716-wave;
        vec3 g=texture(grain,vec2(u*.62,v*.78+.23)).rgb;
        float f=texture(grain,vec2(u*1.41,v*3.1+.56)).r;
        float aa=clamp(fwidth(r),.002,.054);
        float pressure=(.04+.168*pow(1.-u,1.18))*(.8+.2*sin(5.*a))*(1.-.52*echo);
        float fibres=.47*g.r+.34*f+.19*g.g;
        float body=(1.-smoothstep(pressure-aa,pressure+.012+aa,abs(v)+.097*(.39-fibres)))*fade;
        float flank=1.-smoothstep(.005,.021+.025*depth+aa,abs(v-pressure*.75+.018*(f-.38)));
        float line=1.-smoothstep(.002,.011+.017*depth+aa,abs(v+.135+.031*sin(3.*a+1.)));
        float broken=smoothstep(.07,.42,fibres+.25*sin(3.*a+.62));
        float edge=flank*fade*(.28+.72*broken);
        float gold=line*smoothstep(-.14,.32,sin(2.*a-.8));
        float split=smoothstep(.08,.42,fibres+.24*(1.-u));
        col=mix(soot,wash,fibres);
        col=mix(col,ivory,clamp(edge+.008*split*broken,0.,1.));
        col=mix(col,gilt,max(gold,echo*.72*edge));
        col=mix(col,vec3(.25,2.06,1.3),mark*gold);
        alpha=max(body*split,max(gold*.99,edge*.91));
        // A few displaced ink seeds taper off the leading edge.
        float speck=length(vec2((u-.19)*4.1,r-.914));
        float satellite=length(vec2((u-.237)*4.7,r-.884));
        float seeds=1.-smoothstep(-.006,.008+aa,min(speck-.037,satellite-.018));
        col=mix(col,soot,seeds);
        alpha=max(alpha,seeds)*(1.-smoothstep(.958,1.,r));
    }
    ALBEDO=col;
    ALPHA=clamp(alpha*ink_state.z,0.,.99);
}
