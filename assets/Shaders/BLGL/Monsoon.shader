shader_type spatial;
render_mode gbuffer_postprocess;
uniform sampler2D cracks : filter_linear_mipmap,repeat_enable;
uniform sampler2D refraction : filter_linear,repeat_enable;
uniform sampler2D understory : filter_linear_mipmap, repeat_disable;
uniform float wetness=0.0;
uniform float rainfall=0.0;
uniform vec2 slope=vec2(.0,.64);
uniform float transmission=0.;
// Samples along a light shaft, see Game/Quality.lua.
uniform float shaft_steps=56.;
uniform vec4 spill1=vec4(0.);
uniform vec4 spill2=vec4(0.);
uniform vec4 spill3=vec4(0.);
uniform vec4 boot_marks[40];
uniform vec4 boot_bounds=vec4(0.);
uniform int boot_count=0;
uniform float boot_time=0.;

// x: retained water, yz: travelling fronts. Evaluate in pump-room metres;
// the thin receiver slab excludes the underside and the moving handwheel.
vec3 runout(vec3 point,vec4 outlet,float grain) {
    vec3 v=point-outlet.xyz;
    float t=outlet.w;
    if(t<=0. || t>=12. || abs(v.y)>=.22) return vec3(0.);
    float r=length(v.xz);
    float d=r-.67-3.82*(1.-exp(-t*2.67))+.82*(grain-.51);
    float film=smoothstep(.0,.16,t)*(1.-smoothstep(3.4,12.,t))*(1.-smoothstep(-.87,.12,d));
    film*=(1.-smoothstep(.082,.22,abs(v.y)))*smoothstep(.13,.42,grain+.23*film);
    float wave=sin(27.*d)*exp(-abs(d+.39)*2.31-1.7*t);
    return vec3(film,v.xz/max(.01,r)*wave*film);
}
void fragment() {
    // Fine contact and colour coverage outlive the last individually resolvable
    // blades. The height channel prevents colour from staining the deck or animals.
    vec2 site=vec2(.5)+VERTEX.xz*vec2(.0009765625,-.0009765625);
    vec2 dx=dFdx(VERTEX.xz),dy=dFdy(VERTEX.xz);
    float far2=dot(CAMERA_POSITION_WORLD-VERTEX,CAMERA_POSITION_WORLD-VERTEX);
    // The fully covered strip is convex: both vent and all 56 open weights
    // vanish when both ends are inside. Keep a centimetre for roundoff.
    bool covered=min(CAMERA_POSITION_WORLD.z,VERTEX.z)>40.01 &&
        max(abs(CAMERA_POSITION_WORLD.x+26.),abs(VERTEX.x+26.))<8.99;
    if(transmission>.001 && VERTEX.y<0. && VERTEX.z<103. && !covered) {
        // Integrate only to the visible receiver. The vault roof cuts off skylight.
        vec3 ray=VERTEX-CAMERA_POSITION_WORLD;
        float distance_m=sqrt(far2);
        float reach=min(45.,distance_m);
        ray/=max(.01,distance_m);
        float shaft=0.;
        for(int i=0;i<int(shaft_steps);i++) {
            float step_m=(float(i)+.5)*reach/shaft_steps;
            vec3 p=CAMERA_POSITION_WORLD+ray*step_m;
            vec2 sun=p.xz-p.y*slope;
            float caustic=textureLod(refraction,sun*.042,0.).a;
            float bars=textureLod(refraction,sun.yx*vec2(.116,.083),0.).a;
            float curtain=textureLod(refraction,vec2(sun.x-.34*sun.y,sun.y+.34*sun.x)*vec2(.067,.018),0.).a;
            float open=1.-smoothstep(31.,40.,p.z)*(1.-smoothstep(9.,15.,abs(p.x+26.)));
            float window=caustic*(.067+.54*bars)+curtain*curtain*(.27+2.73*bars);
            shaft+=open*window*exp(.104*p.y-.048*step_m);
        }
        float fwd=pow(max(0.,dot(ray,normalize(vec3(slope.x,1.,slope.y)))),3.);
        vec2 q=(VERTEX.xz-VERTEX.y*slope)*.078;
        vec4 wave=textureLod(refraction,q,0.);
        float light=wave.r+.31*textureLod(refraction,q.yx*1.72,0.).r;
        vec2 fringe=vec2(.0018,-.0013);
        vec3 spectrum=vec3(textureLod(refraction,q-fringe,0.).r,wave.r,textureLod(refraction,q+fringe,0.).r);
        float sunlit=smoothstep(-.15,.64,dot(NORMAL,normalize(vec3(slope.x,1.,slope.y))));
        float vent=1.-smoothstep(31.,40.,VERTEX.z)*(1.-smoothstep(9.,15.,abs(VERTEX.x+26.)));
        vec3 bounce=ALBEDO*vec3(1.07,1.23,1.18)*sunlit*vent*(.021+light+.96*spectrum+.21*wave.a);
        float air=shaft*reach/shaft_steps*(.39+1.32*fwd);
        // The water pass already scatters skylight towards the eye. Limit the
        // extra shafts on short, upward paths, not the caustics on the hull.
        float sky=smoothstep(.02,.52,ray.y);
        float veil=air*smoothstep(.4,15.,reach)/(1.+(.34+2.88*sky)*air);
        vec3 scatter=mix(vec3(.078,.38,.54),vec3(.41,.74,.73),smoothstep(.17,1.8,air)*(1.-.71*sky));
        EMISSION+=transmission*(bounce+scatter*veil);
    }
    bool meadow=abs(VERTEX.x+26.)<18. && abs(VERTEX.z+218.)<93.;
    if(SHADING_MODEL==SHADING_MODEL_PBR && (far2>1681. || meadow) && METALLIC<.19 &&
       VERTEX.y>.13 && VERTEX.y<166. && max(abs(site.x-.5),abs(site.y-.5))<.5) {
        float metres=sqrt(far2);
        vec4 area=textureLod(understory,site,clamp(log2(metres*.00246),0.,1.7));
        float xy=max(abs(site.x-.5),abs(site.y-.5));
        float floor_error=abs(VERTEX.y-area.a*166.);
        float blend=(1.-smoothstep(.423,.49,xy))*smoothstep(41.,92.,metres);
        if(meadow && metres<92.) {
            float low=(1.-smoothstep(.28,.48,floor_error))*smoothstep(.58,.94,NORMAL.y);
            low*=1.-smoothstep(13.,18.,abs(VERTEX.x+26.));
            low*=1.-smoothstep(84.,93.,abs(VERTEX.z+218.));
            float litter=low*smoothstep(.032,.76,area.r)*(1.-blend);
            ALBEDO*=mix(vec3(1.),vec3(.156,.395,.215),litter);
            SPECULAR*=1.-.43*litter;
        }
        blend*=1.-smoothstep(.49+metres*.0023,1.51+metres*.0074,floor_error);
        float turf=area.g*smoothstep(.08,.63,NORMAL.y)*blend;
        float sedge=smoothstep(.028,.911,area.b)*blend;
        float ao=1.-.558*area.r*blend;
        ALBEDO*=mix(vec3(1.),vec3(.596,.956,.608),turf);
        float crown=clamp(.239+.48*area.b+2.95*ALBEDO.r-.21*area.g,.09,1.23);
        vec3 bank=mix(vec3(.067,.139,.056),vec3(.36,.388,.262),smoothstep(.28,.94,area.b));
        ALBEDO=mix(ALBEDO,bank*crown,sedge*.91);
        ALBEDO*=ao;
        SPECULAR*=.65+.35*ao;
    }
    float wet=wetness*RAIN_EXPOSURE*smoothstep(-.14,.65,VERTEX.y);
    // Below the mountain rain cannot reach the vault.
    wet*=1.0-(1.0-smoothstep(31.0,37.0,length(VERTEX.xz-vec2(-26.0,204.0))))*(1.0-smoothstep(26.0,48.0,VERTEX.y));
    if(VERTEX.z>175. && VERTEX.z<211. && NORMAL.y>.69 && abs(VERTEX.y-2.09)<.23) {
        float grain=textureGrad(cracks,VERTEX.xz*.14,dx*.14,dy*.14).r;
        vec3 water=runout(VERTEX,spill1,grain)+runout(VERTEX,spill2,grain)+runout(VERTEX,spill3,grain);
        float film=clamp(water.x*smoothstep(.69,.97,NORMAL.y),0.,1.);
        vec2 drops=textureLod(refraction,VERTEX.xz*.23,0.).gb-.5;
        vec2 slope_wet=water.yz*.42+drops*film*.12;
        NORMAL=normalize(NORMAL+vec3(slope_wet.x,0.,slope_wet.y));
        ROUGHNESS=mix(ROUGHNESS,min(.081,ROUGHNESS),film);
        ALBEDO*=1.-.39*film;
        SPECULAR=mix(SPECULAR,.67,film);
    }
    if(wet>0.0) {
        float up=smoothstep(.25,.85,NORMAL.y);
        vec2 p=VERTEX.xz;
        // Waxy leaves hold droplets. They cannot sustain a planar puddle.
        float skin=SHADING_MODEL==SHADING_MODEL_PBR_BACKLIGHT?1.0:0.0;
        // NerisWeave has a low dielectric F0 (0.08 * 0.266) and a
        // rough warp. Uncoated texels arrive as regular PBR. Exclude
        // backlit leaves, glazed plates and stone from this response.
        float weave=1.0-smoothstep(.009,.022,abs(SPECULAR-.266));
        float fabric=SHADING_MODEL==SHADING_MODEL_PBR?
            weave*smoothstep(.543,.641,ROUGHNESS):0.0;
        float mask=0.;
        if(NORMAL.y>.86 && skin==0. && fabric<1.) {
            float pool=textureGrad(cracks,p*.0231,dx*.0231,dy*.0231).r*.77+textureGrad(cracks,p.yx*.136,dx.yx*.136,dy.yx*.136).r*.23;
            mask=smoothstep(.35,.54,pool+wet*.21)*smoothstep(.86,.994,NORMAL.y)*wet;
            mask*=1.0-fabric;
        }
        float damp=wet*(.18+.82*up)*(1.0-.72*skin);
        float gloss=damp*(1.0-.93*fabric);
        ALBEDO*=1.0-damp*(.34-.08*fabric);
        ROUGHNESS=mix(ROUGHNESS,min(.29,ROUGHNESS*.68),gloss);
        ROUGHNESS=mix(ROUGHNESS,.051,mask);
        SPECULAR=mix(SPECULAR,.62,gloss);
        vec3 water_normal=vec3(0.,1.,0.);
        if(mask>0. && rainfall>0. && far2<2025.) {
            vec2 wave=textureLod(refraction,p*.16,0.0).gb*2.0-1.0;
            wave+=.61*(textureLod(refraction,p.yx*vec2(-.26,.26),0.).bg*2.-1.)*vec2(1.,-1.);
            float slope_scale=.16*rainfall*(1.-smoothstep(15.,45.,sqrt(far2)));
            water_normal=normalize(vec3(wave.x*slope_scale,1.0,wave.y*slope_scale));
        }
        NORMAL=normalize(mix(NORMAL,water_normal,mask*.93));
    }
    // A wet boot leaves a broken heel and a ridged toe. Dragging the same
    // tread combs a long film. Only upward-facing receivers take the print.
    if(boot_count>0 && far2<400. && NORMAL.y>.68 && VERTEX.y>-.21 &&
       all(greaterThanEqual(VERTEX.xz,boot_bounds.xy)) && all(lessThanEqual(VERTEX.xz,boot_bounds.zw))) {
        float film=0.;
        float px=clamp(max(length(dx),length(dy)),.002,.045);
        for(int i=0;i<min(20,boot_count);i++) {
            vec4 contact=boot_marks[i*2];
            float age=boot_time-contact.w;
            vec3 v=VERTEX-contact.xyz;
            if(age>=4. || abs(v.y)>.142 || dot(v.xz,v.xz)>.42) continue;
            vec4 axis=boot_marks[i*2+1];
            float x=dot(v.xz,vec2(axis.y,-axis.x));
            float z=dot(v.xz,axis.xy);
            float skid=step(.001,axis.z);
            float grain=textureGrad(cracks,VERTEX.xz*1.94,dx*1.94,dy*1.94).r;
            float heel=length(vec2(x*1.14,z+.073))-.058;
            float toe=length(vec2(x*1.37,z-.056))-.093;
            float drag=length(vec2(x,max(0.,abs(z)-axis.z*.5)))-.107;
            float edge=mix(min(heel,toe),drag,skid)+mix(.044,.137,skid)*(grain-.47);
            float groove=mix(z+.52*abs(x),x,skid);
            float tread=.71+.29*cos(groove*224.)*(1.-smoothstep(.004,.018,px));
            tread*=1.-skid*.73*smoothstep(.51,.72,grain);
            float stamp=(1.-smoothstep(-px,px,edge))*tread;
            float beads=exp(-abs(edge-.026)*28.)*smoothstep(.48,.72,grain);
            float fade=(1.-smoothstep(1.07,4.,age))*(1.-smoothstep(.044,.133,abs(v.y)));
            film=max(film,(stamp+.67*beads)*axis.w*fade);
        }
        film=min(1.,film)*(1.-smoothstep(12.,20.,sqrt(far2)));
        ALBEDO*=1.-.65*film;
        ROUGHNESS=mix(ROUGHNESS,.128,film);
        SPECULAR=mix(SPECULAR,.56,film);
    }
}
