// Twelve individual sail gores. R is a constant bay index. UV is the
// cross-grain and the radial station of that piece, even while it is furled.
shader_type spatial;
render_mode shading_model_pbr, cull_disabled;
uniform float transmission=1.;
uniform float moon=0.;
uniform sampler2D salt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D linen : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D motif : repeat_disable, filter_linear_mipmap_anisotropic;
instance uniform vec4 sail_state=vec4(1.,0.,0.,0.);
varying vec4 panel;
varying vec2 painting;

float reach(float u,float i) {
    float long_tip=1.-step(.5,mod(i,2.));
    float head=mod(i,6.);
    float short_set=step(1.5,head)*(1.-step(2.5,head));
    float swept=.458+(.068+.031*long_tip-.055*short_set)*pow(max(0.,1.-u),1.49);
    float straight=.547-.0155*sin(3.141593*u);
    return mix(swept,straight,moon);
}
// Same radial guides and over-centre lift as ParasolRig.seat().
float hub_radius(float q) { return .0255+.0105*smoothstep(0.,.38,q); }
float rib_turn(float q) { return .012566371+1.17425752*q; }
float sail_seat(float l,float arch,float spring) {
    return mix(.0049+.0011*arch,.009+.003*arch+.003*l,spring);
}
float sail_layer(float l,float spring) {
    return mix(.0042+.004*l/.54,.022,spring);
}
float bearing(float u,float l,float i,float q) {
    float f=l/.54;
    // A slotted root follows a helical track. The outer edges slip past
    // each other before the spars meet. Every leaf turns in the same sense.
    float gather=(1.-smoothstep(.04,.91,q));
    float fan=-.185+.87*(.48-f*f);
    // Wind excess width onto the stack, instead of shrinking a painted fan.
    // At a fixed slant station the angular width is inversely proportional
    // to the mean cylindrical radius. Compensate for the normal ramp as well.
    float angle=rib_turn(q);
    float arch=sin(3.141593*l/.57);
    float spring=smoothstep(.04,.98,q);
    float seat=sail_seat(l,arch,spring);
    float layer=sail_layer(l,spring);
    float full=.036+.927184*l+.374607*(sail_seat(l,arch,1.)+.011+.004*arch);
    float now=hub_radius(q)+sin(angle)*l+cos(angle)*(seat+.5*layer+.004*spring*arch);
    float width=sqrt(max(.0001,.332946*full*full+.022*.022-layer*layer))/now;
    float takeup=gather*(.35-2.42*f-fan);
    float sweep=.523598776*i+width*u+fan+takeup;
    float straight=.523598776*(i+u)+.18*gather*f;
    return mix(sweep,straight,moon);
}
vec3 section(float u,float t,float i,float q) {
    float turn=rib_turn(q);
    float s=sin(turn);
    float c=cos(turn);
    float l=t*reach(u,i);
    float a=bearing(u,l,i,q);
    float arch=sin(3.141593*l/.57);
    float opened=smoothstep(.04,.98,q);
    // On a cone the normal offset d and slant l are independent. For fixed
    // l the offset decreases across each feather, keeping the overlap ordered.
    float seat=sail_seat(l,arch,opened);
    float layer=sail_layer(l,opened);
    float d=seat+layer*(1.-u)+.004*opened*arch;
    float pleat=sin(6.283185*u)*(.006+.004*t);
    float straight=mix(.006,.013+.009*arch,opened)+pleat*(1.-opened)*.18;
    d=mix(d,straight,moon);
    float radius=hub_radius(q)+s*l+c*d;
    float lift=max(0.,1.-q/.08);
    return vec3(vec2(cos(a),sin(a))*radius,.748-.0006*lift*lift-c*l+s*d);
}
void vertex() {
    float i=floor(COLOR.r*255.+.5);
    float u=UV.x;
    float t=UV.y;
    float q=sail_state.x;
    vec3 p=section(u,t,i,q);
    vec3 du=section(u+.001,t,i,q)-section(u-.001,t,i,q);
    vec3 dt=section(u,t+.001,i,q)-section(u,t-.001,i,q);
    VERTEX=p;
    TANGENT=normalize(du);
    NORMAL=normalize(cross(dt,du));
    float l=t*reach(u,i);
    float a=bearing(u,l,i,1.);
    painting=vec2(cos(a),sin(a))*(.036+.927184*l);
    panel=vec4(u,t,i,l);
}

float bandline(float f,float w,float aa) {
    return 1.-smoothstep(w-aa,w+aa,abs(f));
}
void fragment() {
    float u=panel.x;
    float t=panel.y;
    float i=floor(panel.z+.5);
    float l=panel.w;
    float q=sail_state.x;
    float opened=smoothstep(.04,.95,q);
    vec2 p=painting;
    vec2 st=.5-p/1.12;
    vec3 marks=texture(motif,st).rgb;
    float aa=max(.00048,fwidth(l)*.6);
    float au=max(.001,fwidth(u)*.55);
    float at=max(.0009,fwidth(t)*.61);
    float bay=mod(i,6.);
    float black=step(2.5,bay);
    float fibre=texture(linen,vec2(u*1.36,t*3.2)).g;
    float grain=texture(salt,vec2(u*.78,t*1.49)+.07*i).g;
    float wash=.93+.09*fibre+.10*grain;
    float folds=sin(u*18.84956+t*2.2)*.032+.022*cos(38.*u+.82*t);
    float welt=bandline(u,.010,au);
    float edge=bandline(t-1.,.007,at);
    float seam=bandline(u-.037,.0027,au);
    float hem=bandline(t-.977,.00185,at);
    float doublet=bandline(u-.066,.0018,au);
    float stitch=step(.43,fract(t*70.))*(1.-smoothstep(.22,.64,fwidth(t*70.)));
    float pleat=pow(1.-smoothstep(.0,.048,abs(u-.54)),1.7);
    float jointShade=.78+.22*smoothstep(.0,.14,u);
    vec3 bone=vec3(.659,.573,.457);
    vec3 charcoal=vec3(.036,.038,.040);
    vec3 nickel=vec3(.51,.49,.452);
    vec3 brass=vec3(.55,.334,.124);
    vec3 graphite=vec3(.018,.016,.014);
    float fade=.8+.2*smoothstep(.1,.7,t);
    // Continuous ink across the broad white panels. Register the landscape in
    // the deployed plane, then carry those coordinates through the fold.
    float pine=clamp(marks.r*1.16,0.,1.);
    vec3 white=mix(bone,vec3(.012,.014,.016),max(.94*pine,marks.g));
    vec3 dark=charcoal*(.70+.54*u+.21*sin(5.*t+3.*u));
    // Short, ivory overlapping flights frame each of the two painted fields.
    float flight=step(3.5,bay)*(1.-step(4.5,bay));
    float barb=t-(.31+.70*u-.06*sin(u*3.14159));
    float accent=flight*smoothstep(-at,at,barb);
    float cap=step(1.5,bay)*(1.-step(2.5,bay))*smoothstep(.33,.67,u);
    float plume=step(4.5,bay)*smoothstep(.30,.84,t)*smoothstep(.23,.30,u);
    black=max(black,cap);
    vec3 cloth=mix(mix(white,dark,black),bone*.82,accent);
    cloth=mix(cloth,bone*.70,plume);
    black*=1.-accent;
    float edging=max(max(welt,edge),bandline(barb,.005,at)*flight);
    float gold=max(edging,.73*max(hem,seam*(.36+.64*stitch)));
    float layerShadow=1.-.42*smoothstep(.61,.92,u);
    float inkSeam=bandline(u-.025,.008,au)+bandline(t-.984,.006,at);
    inkSeam+=.42*bandline(t-.70+.22*u,.003,at)*(1.-black)*smoothstep(.38,.8,l/.54);
    float pen=min(.89,.84*inkSeam+pleat*.095+doublet*.46);
    float weltShadow=1.-.45*exp(-19.*u);
    cloth*=weltShadow;
    cloth*=jointShade*layerShadow*(1.-pen)*fade;
    // Paired gilt rails grow from the hub, turn down to a fine leaf point.
    float root=smoothstep(.02,.056,t)*(1.-smoothstep(.168,.307,t));
    float lane=.18+.14*sin(7.*t+.37);
    float fillet=bandline(u-lane,.024*(1.-t),au);
    float wing=bandline(u-lane,.112*max(.0,1.-t*2.),au)*root;
    cloth=mix(cloth,graphite,wing*.85);
    gold=max(gold,root*max(fillet,bandline(abs(u-lane)-.111*max(0.,1.-2.*t),.014,au)));
    float brocade=max(bandline(t-.16,.0048,at),bandline(t-.092,.004,at))*root;
    gold=max(gold,brocade*wing);
    float hot=gold;
    float pinRadius=.0045*(1.+step(.89,t));
    float nose=length(vec2((u-.037)*.22,(t-.936)*.54));
    gold=max(gold,bandline(nose,pinRadius,aa));
    if (moon>.5) {
        // A chased crescent in silver leaf and two traditional cloud scrolls.
        float r=length(p);
        vec2 z=p+vec2(.01,-.009);
        float outer=length(z)-.373;
        float inner=length(z-vec2(.115,.007))-.383;
        float crescent=(1.-smoothstep(-aa,aa,outer))*smoothstep(-aa,aa,inner);
        float ring=max(bandline(r-.416,.001,aa),bandline(r-.365,.001,aa));
        float bezel=max(bandline(r-.132,.002,aa),bandline(r-.162,.001,aa));
        float beam=max(bandline(u,.023,au),bandline(u-1.,.023,au));
        float rail=max(bandline(u-.029,.0029,au),bandline(u-.974,.0029,au));
        float outerRim=bandline(t-.996,.009,at);
        float crescentLight=bandline(outer,.0018,aa)*smoothstep(-.01,.005,inner);
        float detail=max(max(bezel*.86,outerRim*.56),max(ring*.62,rail*.18));
        float tick=bandline(r-.155,.006,aa)*step(.94,cos(48.*atan(p.y,p.x)));
        cloth=vec3(.025,.026,.027)*(.78+.32*sin(u*3.14159));
        cloth=mix(cloth,nickel*(.64+.47*fibre),crescent);
        cloth=mix(cloth,vec3(.28,.273,.252),marks.b);
        cloth=mix(cloth,graphite,max(beam,bandline(t-.97,.014,at)));
        gold=max(max(detail,tick),crescentLight);
        hot=max(crescentLight,.35*bezel);
        wing=beam;
        black=1.;
    }
    vec3 eye=normalize(CAMERA_POSITION_WORLD-VERTEX);
    vec3 normal=dot(NORMAL,eye)<0. ? -NORMAL : NORMAL;
    float ripple=sin(u*23.+t*2.1)*.043+.011*sin(t*69.+u*.9);
    ripple+=.13*sin(u*18.849+1.7*t)*(1.-opened);
    vec3 n=normalize(normal+TANGENT*ripple);
    float incidence=abs(dot(n,MAIN_LIGHT_DIRECTION));
    float through=smoothstep(-.12,.9,dot(-eye,MAIN_LIGHT_DIRECTION))*incidence;
    float thin=(1.-gold)*(1.-.87*wing)*(.58+.37*grain)*(1.-.22*pleat);
    float ao=(.63+.37*smoothstep(.0,.135,t))*(1.-.27*wing);
    vec3 threads=mix(cloth*vec3(.92,.77,.61),sqrt(max(cloth,vec3(.0)))*vec3(.99,.85,.69),.46*through);
    BACKLIGHT=transmission*thin*threads*(.53+.61*through)*opened*(1.-.74*black);
    ALBEDO=mix(cloth*(wash+folds),mix(brass,nickel,moon),gold);
    NORMAL=n;
    ROUGHNESS=mix(.78-.095*fibre,.329+.066*grain,gold);
    METALLIC=mix(.019,.78,gold);
    SPECULAR=mix(.155,.42,gold);
    AO=ao;
    EMISSION=mix(vec3(1.,.518,.175),vec3(.81,.91,1.),moon)*hot*(.06+.75*sail_state.y+1.25*sail_state.z);
}
