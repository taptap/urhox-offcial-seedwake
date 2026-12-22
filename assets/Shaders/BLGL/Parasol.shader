// Hinged storm shutter. A dark flexible backing gathers between metal rails.
// q = opening / stored pressure / impact / local clock. Rest pose is fully open.
shader_type spatial;
render_mode shading_model_pbr, cull_disabled;
uniform float transmission=1.;
uniform sampler2D salt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D linen : repeat_enable, filter_linear_mipmap_anisotropic;
instance uniform vec4 sail_state=vec4(1.,0.,0.,0.);
varying vec3 loom;

vec3 sail_point(float a,float t,float q) {
    // 1.25 to 68 degrees, matching the solid spar pivots.
    float turn=.02181662+1.16500727*q;
    float s=sin(turn);
    float c=cos(turn);
    float valley=sin(a*6.)*sin(a*6.);
    float run=(.52516-.03268*valley)*t;
    float flex=sin(t*3.141593);
    float tuck=(1.-q)*(.005+.012*t)*sin(a*12.);
    float dome=.003+valley*(.033*flex-.011*t)*q+tuck;
    // Offset out along the normal, not along the shaft. The closed bundle
    // clears the runner and the open hem stays attached to every strike shoe.
    float r=.036+s*run+c*dome;
    return vec3(vec2(cos(a),sin(a))*r,.748-c*run+s*dome);
}
void vertex() {
    float a=atan(VERTEX.y,VERTEX.x);
    float t=(length(VERTEX.xy)-.036)/(.927184*(.52516-.03268*sin(6.*a)*sin(6.*a)));
    float q=sail_state.x;
    loom=vec3(cos(a),sin(a),t);
    VERTEX=sail_point(a,t,q);
    vec3 da=sail_point(a+.002,t,q)-sail_point(a-.002,t,q);
    vec3 ds=sail_point(a,t+.002,q)-sail_point(a,t-.002,q);
    NORMAL=normalize(cross(ds,da));
    TANGENT=normalize(da);
}
float ink(float distance_field,float aa) {
    return 1.-smoothstep(-aa,aa,distance_field);
}
float line_at(float d,float radius,float aa) {
    return ink(abs(d)-radius,aa);
}
// Faceted ceramic scales on an oil-darkened fabric foundation. Dimensions
// are measured in the unrolled panel, independent of the opening angle.
float cut_panel(float x,float y,float start,float end,float width,float bevel,float aa) {
    float base=max(start-y,y-end);
    float side=x-width;
    return ink(max(max(base,side),.7071*(base+side+bevel)),aa);
}
void fragment() {
    float a=atan(loom.y,loom.x);
    float v=loom.z;
    float cell=a*1.909859317;
    float bay=fract(cell)-.5;
    float short_set=step(1.,mod(floor(cell),2.));
    float service=1.-step(1.,mod(floor(cell)+1.,3.));
    float x=abs(bay)*2.;
    float w=.043+.233*v;
    float d=x*w;
    float edge=w-d;
    float aa=max(.00068,.57*(fwidth(v)+fwidth(d)));
    vec2 st=loom.xy*(.08+v);
    float brush=texture(linen,st*vec2(5.7,2.3)).g;
    float fine=texture(linen,vec2(v*1.9,cell*1.77)).r;
    vec3 gun=vec3(.018,.039,.054);
    vec3 nickel=vec3(.232,.322,.35);
    vec3 petroleum=vec3(.034,.136,.155);
    vec3 shell=vec3(.78,.746,.654);
    vec3 brass=vec3(.66,.352,.119);
    vec3 warning=vec3(.63,.051,.017);
    // Rolled armour at the edges surrounds a tensioned cloth opening.
    float start=.172+.071*short_set;
    float end=.801-.05*short_set;
    float side=w-.027-.009*short_set;
    float shield=cut_panel(d,v,start,end,side,.042,aa);
    float bevel=cut_panel(d,v,start+.009,end-.01,side-.009,.041,aa);
    float band=ink(abs(v-.501+.043*short_set+.015*x)-.008,aa)*bevel;
    vec3 enamel=mix(shell,petroleum,short_set);
    vec3 substrate=mix(gun,petroleum,.57+.13*cos(12.*a));
    vec3 paint=mix(substrate,nickel,shield);
    paint=mix(paint,enamel,bevel);
    paint=mix(paint,gun,band);
    float groove=cut_panel(d,v,.265+.025*short_set,.678-.075*short_set,.029,.024,aa);
    float luminous=cut_panel(d,v,.309,.546-.033*short_set,.0055,.004,aa);
    float slot=cut_panel(d,v,.276+.025*short_set,.664-.075*short_set,.022,.02,aa);
    paint=mix(paint,brass,groove);
    paint=mix(paint,gun,slot);
    // Slotted turbine skirt and a narrow turned brass ring behind the crown.
    float collar=.156-.038*x;
    float inboard=ink(v-collar,aa);
    paint=mix(paint,gun,inboard);
    float trim=line_at(v-collar,.006,aa)+line_at(v-.068,.004,aa);
    float vent=ink(abs(fract(cell*5.)-.5)*.052-.012,aa)*cut_panel(d,v,.07,.114,.077,.012,aa);
    paint=mix(paint,nickel,vent);
    // Wide kneecap above the rolled rim. Port and starboard markings
    // are picked out by narrow banks of light slits.
    float ledge=.901-.031*pow(x,3.);
    float rim=v-ledge;
    float plate=cut_panel(d,v,.833-.051*short_set,.946,side-.013,.037,aa);
    paint=mix(paint,gun,smoothstep(-aa,aa,rim));
    paint=mix(paint,mix(petroleum,shell,short_set),plate);
    trim=max(trim,line_at(v-.98,.0057,aa));
    trim=max(trim,line_at(rim-.035,.0045,aa)*(1.-plate));
    trim=max(trim,line_at(edge-.017,.0028,aa)*smoothstep(.157,.281,v));
    float vents=0.;
    for (int j=0;j<4;j++) {
        float level=.846+.021*float(j)-.042*short_set;
        vents=max(vents,cut_panel(d,v+.19*d,level,level+.011,.058+.019*short_set,.007,aa));
    }
    paint=mix(paint,gun,vents);
    float seal=service*cut_panel(d,v,.69,.731,.059,.013,aa);
    float stripe=service*cut_panel(d,v,.743,.753,.06,.004,aa);
    paint=mix(paint,warning,max(seal,stripe));
    float stud=length(vec2(edge-.058,v-.554+.038*short_set));
    float second=length(vec2(edge-.067,v-.882+.024*short_set));
    float rivet=min(stud,second);
    paint=mix(paint,gun,ink(rivet-.014,aa));
    trim=max(trim,line_at(rivet-.008,.0033,aa));
    paint=mix(paint,brass,min(1.,trim));
    float level_mark=line_at(edge-.036,.003,aa)*cut_panel(d,v,.35,.466,side,.013,aa);
    float tick=line_at(v-.955,.007,aa)*step(.24,cos(240.*a));
    float lamps=max(luminous,.65*level_mark+.35*tick);
    float wear=.90+.23*brush+.073*fine;
    float arc=exp(-abs(v-.57-.17*sin(4.9*sail_state.w)) * 10.);
    float energy=sail_state.y;
    float discharge=sail_state.z;
    float back=1.-float(FRONT_FACING);
    float ceramic=max(bevel*(1.-short_set),plate*short_set);
    float inset=max(max(band,slot),vents);
    // Each bay is a sewn gore from the cutter's Suncloth. The bearing and
    // radial length are measured before folding, so the weave stays registered.
    vec2 clothUV=vec2(bay+.5,clamp((v-start)/(end-start),0.,1.));
    vec3 salt_mark=texture(salt,vec2(bay*w*3.2,v*1.7)+.19*loom.xy).rgb;
    float warp=clothUV.x*4.+.015*sin(11.*v+3.*bay);
    float thinBand=abs(fract(warp+.5)-.5);
    float dx=clamp(fwidth(warp),.001,.22);
    float visible=1.-smoothstep(.076,.212,dx);
    float overlap=(1.-smoothstep(.023,.048+dx,thinBand))*visible;
    float thread=(1.-smoothstep(.002,.014+dx,abs(thinBand-.026)))*visible;
    float stitch=smoothstep(.34,.67,fract(65.*v+.18*bay))*(1.-smoothstep(.17,.46,fwidth(65.*v)));
    float fold=sin(42.*clothUV.x+1.6*sin(14.*v))+.51*sin(91.*clothUV.x+8.*v);
    float yarn=.5+.5*sin(437.*v+salt_mark.r*3.);
    float woven=mix(.5,yarn,1.-smoothstep(.6,2.7,fwidth(437.*v)));
    float roll=.5+.5*sin(23.17*floor(warp+.5));
    float seams=abs(v-.501+.043*short_set+.015*x);
    float tape=1.-smoothstep(.01,.024+aa,seams);
    float edgeFold=1.-smoothstep(.032,.084,edge);
    float ends=1.-smoothstep(0.,.078,min(v-start,end-v));
    float fringe=max(ends,edgeFold);
    float belly=sin(3.14159*clothUV.y)*sin(3.14159*clothUV.x);
    float sprung=smoothstep(.06,.95,sail_state.x);
    float patina=clamp(.69+.32*salt_mark.r+.039*fold+.032*woven+.04*roll
                    -.14*tape-.085*overlap-.12*thread*stitch,.28,1.);
    vec3 flax=mix(vec3(.61,.426,.247),vec3(.864,.706,.489),.25+.51*salt_mark.g+.19*roll);
    vec3 dyed=mix(shell*.85,flax,.54);
    dyed=mix(dyed,petroleum*(.91+.19*salt_mark.g),short_set);
    float seamLight=.48+.52*sin(17.*clothUV.x+v*4.);
    float weave=mix(.78,1.02,belly)*(.875+.142*seamLight);
    // The metal escutcheon, rivets, ribs, catch, trim and vents are not cloth.
    float hardware=max(max(inboard,plate),max(trim,groove));
    hardware=max(hardware,max(max(seal,stripe),max(band,ink(rivet-.014,aa))));
    float cloth=bevel*(1.-clamp(hardware,0.,1.));
    float ply=clamp(.28*overlap+.18*thread*stitch+.34*tape+.52*fringe,.0,.88);
    vec3 eye=normalize(CAMERA_POSITION_WORLD-VERTEX);
    // The same fabric is seen from the carrier and from outside. The
    // analytic normals point outwards on both faces, so face the viewer
    // before the deferred pass decides which lights pass through.
    vec3 normal=dot(NORMAL,eye)<0. ? -NORMAL : NORMAL;
    vec3 n=normalize(normal+TANGENT*(.058*fold+.043*sin(6.283185*warp)*visible)*cloth);
    float across=smoothstep(-.15,.88,dot(-eye,MAIN_LIGHT_DIRECTION));
    float through=across*abs(dot(n,MAIN_LIGHT_DIRECTION))*(1.-.09*back);
    float thin=clamp(.26+.33*belly*belly+.27*belly*sprung+.14*salt_mark.g+
                     .073*fold-.15*tape-.29*fringe,.12,1.);
    vec3 transmitted=mix(dyed*vec3(.85,.71,.59),sqrt(dyed)*vec3(1.,.76,.47),through*.56);
    // Only the deferred light supplies the radiance. A folded gore has
    // several layers in the same path and transmits almost nothing.
    BACKLIGHT=transmitted*thin*(.56+.51*through)*(1.-ply)*cloth*sprung*transmission;
    ALBEDO=mix(paint*wear*(1.-.17*back),dyed*patina*weave,cloth);
    NORMAL=n;
    SPECULAR=mix(.46,.19,cloth);
    ROUGHNESS=mix(.34+.20*brush-.085*trim+.084*inset,.802-.125*salt_mark.g,cloth);
    METALLIC=(1.-cloth)*clamp(.70-.55*ceramic+.47*trim-.27*seal,.07,.94);
    AO=1.-.29*inset-.14*(1.-smoothstep(.0,.028,edge));
    EMISSION=vec3(.065,1.11,1.24)*(lamps*(.61+.58*energy+discharge)+
          (arc*.73*energy+.88*discharge)*(trim+line_at(rim,.0028,aa)));
}
