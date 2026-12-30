// One earth-fixed patch for the cutter and both tenders. xz in metres.
shader_type compute;
workgroup_size(8,8,1);
uniform sampler2D old_air : filter_linear, repeat_disable;
uniform sampler2D old_flow : filter_linear, repeat_disable;
uniform writeonly image2D new_air : format_rgba16f;
uniform writeonly image2D new_flow : format_rgba16f;
uniform writeonly image2D sea_lift : format_rgba16f; // tile 2 is what the sea surface reads
uniform vec4 patch_step; // lower corner, dt, water time
uniform vec4 rebase;     // integer-cell shift in UV, history valid, wind speed
uniform vec4 keel_a;
uniform vec4 keel_b;
uniform vec4 keel_c;
uniform vec4 drive_a;
uniform vec4 drive_b;
uniform vec4 drive_c;
const float dx=112./512.;

uniform sampler2D kelvin : filter_linear, repeat_disable;
uniform sampler2D sea_tile : filter_linear, repeat_enable;
float sq(float x) { return x*x; }
vec2 green(vec2 p) {
    return textureLod(kelvin,vec2((p.x+72.)/96.,abs(p.y)/40.),0.).xy;
}
float N2(vec2 p,float t) {
    p/=5.;
    float a=textureLod(sea_tile,p+vec2(t*.041,t*.023),2.).b;
    float b=textureLod(sea_tile,p*1.27+vec2(.4-t*.037,.7-t*.031),2.).b;
    return clamp((a+b-1.)*.95+.5,0.,1.);
}

// Invert the waterline of _proc/Packet: the plank narrows as it reaches the keel.
// drive = scale, relative speed envelope, lateral bow motion, immersed draft.
void displace(vec2 world, vec4 keel, vec4 drive, inout vec4 air, inout vec3 flow) {
    if(drive.y<=.001) return;
    vec2 f=keel.zw;
    vec2 r=vec2(f.y,-f.x);
    vec2 q=(world-keel.xy)/drive.x;
    float z=dot(q,f);
    float x=dot(q,r);
    if(abs(x)>12. || z>9.6 || z< -22.) return;
    float station=clamp((z+6.72)/14.56,0.,1.);
    float sheer=1.37+.43*pow(1.-station,5.)+1.01*pow(station,5.);
    float flare=sheer/(sheer+drive.w);
    float width=2.38*(.72+.28*sin(3.14159*min(.5,station))-.995*pow(station,3.32))*(1.-.91*pow(flare,2.9));
    float side=sign(x);
    float cut=abs(x)-width;
    float rail=smoothstep(-7.3,-5.9,z)*(1.-smoothstep(7.65,8.17,z));
    float speed=drive.y*clamp(1.+side*drive.z*.24,.6,1.38);
    float lift=speed*drive.x*drive.w/1.42;
    float dt=patch_step.z;
    // The original cutter's bow station was 17.2 m. Match ours at 7.84 m.
    vec2 p=vec2(z,x)*2.20;
    float wake=0.;
    for(int i=-1;i<=1;i+=2) {
        float sign_y=float(i);
        wake+=.55*green(p-vec2(14.5,sign_y*1.4)).x;
        wake+=.22*green(p-vec2(9.,sign_y*3.4)).y;
        wake-=.40*green(p-vec2(-15.,sign_y*2.)).y;
    }
    float envelope=smoothstep(-22.,-8.,z)*(1.-smoothstep(7.,12.,abs(x)));
    wake*=.115*envelope;
    float d=2.20*mix(abs(x),cut,rail);
    float a=17.2-p.x, aft=max(a,0.);
    float dc=.10+aft*.165;
    float ridge=exp(-sq((d-dc)/(.62+aft*.085)))*exp(-aft/11.)*smoothstep(-1.2,.8,a);
    float nose=exp(-sq((p.x-17.6)/1.6)-p.y*p.y/3.);
    float hollow=exp(-sq((p.x+1.)/8.5)-max(d,0.)*.42)*smoothstep(-1.,0.,d+1.2);
    float stern=.42*exp(-sq((p.x+23.5)/4.2)-p.y*p.y/14.)-.40*exp(-sq((p.x+18.2)/2.)-p.y*p.y/7.);
    // Correct for the shorter, fuller waterline and slower approach speed.
    float shoulderLine=abs(x)-1.4-max(0.,-z-4.6)*.37;
    float quarter=exp(-2.9*sq(shoulderLine)-.19*sq(z+7.23));
    float beat=.5+.5*sin(3.8*patch_step.w+1.31*side+.84*z+sin(world.y*.74));
    float peel=exp(-3.6*sq(cut-.21-.19*clamp(7.5-z,0.,5.)))*rail;
    float steep=peel*(.08+.23*exp(-.32*sq(z-6.85)))+quarter*.24;
    float target=lift*((wake+1.15*ridge+.52*nose-.38*hollow+stern)/2.20+steep*(.7+.6*beat));
    float contact=max(rail*exp(-.44*cut*cut)+nose,envelope*(1.-smoothstep(8.,9.6,z))*.37);
    float blend=1.-exp(-dt*19.*contact);
    air.a=mix(air.a,clamp(target,-.39,.68),blend);
    flow.z=mix(flow.z,0.,blend*.71);
    float hull=rail*exp(-5.4*cut*cut);
    float lateral=.30*(1.-smoothstep(0.,6.,abs(p.y)))*(1.-smoothstep(-24.,-14.,p.x));
    vec2 push=r*side*(1.95*ridge+.69*hull+lateral+1.37*quarter+peel*.55)+f*(.83*nose-.66*abs(stern));
    flow.xy=mix(flow.xy,push*speed,blend);
    // Pirate-Ship-Sunset's crest, planking, transom and two shoulder sources.
    float time=patch_step.w;
    float n1=N2(world*.9,time*1.6),n2=N2(world*2.6+9.,time*2.4);
    float crest=exp(-sq((d-dc-.15)/(.30+aft*.045))-aft/10.5)*smoothstep(-.6,.6,a);
    float spray=crest*smoothstep(.26,.56,n1*.6+n2*.5+.12*(drive.w-1.42))*6.5;
    spray+=rail*(1.-smoothstep(0.,1.2,abs(d)))*smoothstep(.46,.75,n1*.5+n2*.55)*1.5;
    float transom=(1.-smoothstep(1.2,3.6,abs(p.y)+1.1*(n1-.5)))*smoothstep(-20.,-17.,p.x)*(1.-smoothstep(-15.6,-14.,p.x));
    spray+=transom*(.25+smoothstep(.40,.62,n2))*4.2;
    float shoulder=(1.-smoothstep(0.,.75,abs(abs(p.y)-3.2-.10*(-17.-p.x))))*smoothstep(-30.,-20.,p.x)*(1.-smoothstep(-18.,-15.,p.x));
    spray+=shoulder*smoothstep(.45,.65,n1)*2.2;
    spray+=smoothstep(.22,.55,wake)*smoothstep(.40,.65,n1)*.8*smoothstep(1.,3.,d);
    spray+=peel*(.45+1.54*beat)+quarter*(1.42+3.24*n2);
    float rate=spray*speed*dt;
    float textureGain=.16+1.05*smoothstep(.40,.64,N2(world*.17,time*.2));
    vec3 born=rate*vec3(textureGain,.49,1.2);
    // The immersed hull sweeps bubbles outward. Keep two turbulent seams astern.
    float inside=rail*(1.-smoothstep(-.74,-.06,cut));
    air.rgb*=exp(-dt*inside*vec3(7.,3.9,8.));
    air.rgb=min(vec3(.98,1.2,1.5),air.rgb+born);
    float white=quarter*(.26+.65*n1)+transom*.31+ridge*.34;
    air.r=max(air.r,white*speed);
    air.g=max(air.g,(quarter*.7+transom*.33+peel*.31)*speed);
}
void compute() {
    ivec2 id=ivec2(GLOBAL_INVOCATION_ID.xy);
    vec2 uv=(vec2(id)+.5)/512.;
    vec2 world=patch_step.xy+112.*uv;
    vec2 prev=uv+rebase.xy;
    float dt=patch_step.z;
    vec4 air=vec4(0.);
    vec3 flow=vec3(0.);
    if(rebase.z>.5 && all(greaterThan(prev,vec2(.004))) && all(lessThan(prev,vec2(.996)))) {
        vec2 du=vec2(1./512.,0.);
        vec4 here=textureLod(old_air,prev,0.);
        vec4 adjacent=textureLod(old_air,prev-du,0.)+textureLod(old_air,prev+du,0.)
                     +textureLod(old_air,prev-du.yx,0.)+textureLod(old_air,prev+du.yx,0.);
        flow=textureLod(old_flow,prev,0.).xyz;
        float t=patch_step.w;
        vec2 q=world*.32;
        float n=N2(q,t*.35);
        vec2 curl=vec2(N2(q+vec2(0.,.12),t*.35)-n,n-N2(q+vec2(.12,0.),t*.35))/.12;
        vec2 drift=vec2(.951,-.309)*rebase.w*.019+curl*1.25;
        vec2 back=prev-(flow.xy+drift)*dt/112.;
        vec3 bubbles=textureLod(old_air,back,0.).rgb;
        float div=(textureLod(old_flow,prev+du,0.).x-textureLod(old_flow,prev-du,0.).x
                  +textureLod(old_flow,prev+du.yx,0.).y-textureLod(old_flow,prev-du.yx,0.).y)/(.4375);
        bubbles*=exp(-dt*max(0.,div)*vec3(.53,.38,.58));
        air.rgb=mix(bubbles,adjacent.rgb*.25,dt*.43)*exp(-dt*vec3(.41,.225,2.68));
        air.r=max(0.,air.r-dt*.014);
        flow.xy=textureLod(old_flow,back,0.).xy*exp(-dt*.82);
        // Symplectic Euler, CFL <= 1.78 * .06 / dx = .489 < 1/sqrt(2).
        float lap=(adjacent.a-4.*here.a)/(dx*dx);
        flow.z=(flow.z+dt*(1.78*1.78*lap-1.72*here.a))*exp(-dt*1.46);
        air.a=clamp(here.a+dt*flow.z,-.39,.68);
    }
    displace(world,keel_a,drive_a,air,flow);
    displace(world,keel_b,drive_b,air,flow);
    displace(world,keel_c,drive_c,air,flow);
    imageStore(new_air,id,air);
    imageStore(sea_lift,id+ivec2(1024,0),air);
    imageStore(new_flow,id,vec4(flow,0.));
}
