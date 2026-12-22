// 蜜栗豚. Match the linkage / finish tiles in _proc/Puffer.lua.
shader_type spatial;
render_mode shading_model_clearcoat, cull_disabled;
uniform sampler2D glaze : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D enamel : filter_linear_mipmap_anisotropic, repeat_enable;
#include "FrameWear.shaderinc"
varying vec3 rest;
varying vec4 mood;
varying float visibility;

vec2 pivot(vec2 p,float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

#include "FrameFinish.shaderinc"
void vertex() {
    contact_map=frameLookup(float(VERTEX_ID));
    float rig=floor(UV.x*.5);
    mood=INSTANCE_CUSTOM;
    // Only dissolve inside the fin clearance. A portrait at one body length
    // must have a solid shell, not a partially discarded alpha-hash pattern.
    float range=length(MODEL_MATRIX[3].xyz-CAMERA_POSITION_WORLD);
    visibility=smoothstep(.54,.88,range/length(MODEL_MATRIX[0].xyz));
    float t=mood.x;
    // Fold the fans first, then raise the shell from brow to tail.
    float air=mood.y;
    float hot=mood.z;
    float swell=smoothstep(.22,.7,air);
    float preload=hot*(1.-swell);
    float happy=step(1.,mood.w)*(1.-swell);
    vec3 p=VERTEX;
    rest=p;
    float side=sign(p.x);
    vec3 axis=COLOR.rgb*2.-1.;
    vec3 hull=vec3(.242,.22,.281);
    vec3 lift=(vec3(.43)-hull)*swell+.004*sin(t*1.07)*(1.-swell);
    vec3 carriage=lift+.019*smoothstep(.07,.49,air);
    if (rig<2.5) {
        vec3 radial=normalize(p/hull);
        VERTEX+=lift*radial;
        if (rig<.5) {
            float pleat=cos(p.z*166.);
            VERTEX-=radial*(.009*(1.-pleat)*swell*(1.-smoothstep(.13,.16,p.z)));
            NORMAL=normalize(mix(NORMAL,radial,swell));
        } else if (rig<1.5) {
            vec3 across=vec3(axis.y,-axis.x,0.);
            float delay=.062*(1.-axis.y);
            float spread=smoothstep(.31+delay,.76+delay,air);
            float bow=smoothstep(.0,.78,-radial.z);
            float curl=smoothstep(.52,.91,-radial.z);
            float relief=1.-smoothstep(.12,.89,abs(radial.z));
            VERTEX-=across*dot(radial,across)*.123*spread;
            VERTEX+=axis*(.037*relief+.058*bow+.249*curl)*spread;
            VERTEX.z+=.116*curl*curl*spread;
            vec2 n=vec2(dot(NORMAL,axis),NORMAL.z);
            vec2 tilt=pivot(n,(.344*bow+1.47*curl)*spread)-n;
            NORMAL+=axis*tilt.x+vec3(0.,0.,tilt.y);
        } else {
            VERTEX+=radial*.014*swell;
        }
    } else if (rig<4.5 || rig>10.5) {
        // The little sunshade follows the same socket as the glass underneath.
        vec3 center=vec3(side*.122,.034,.238);
        if (rig>10.5) {
            vec3 across=vec3(.848,0.,-side*.53);
            float angle=side*(-.13+.91*hot+.08*sin(t*1.51));
            vec2 xy=vec2(dot(p-center,across),p.y-center.y);
            vec2 n=vec2(dot(NORMAL,across),NORMAL.y);
            vec2 shift=pivot(xy,angle)-xy;
            VERTEX+=across*shift.x+vec3(0.,shift.y,0.);
            vec2 tilt=pivot(n,angle)-n;
            NORMAL+=across*tilt.x+vec3(0.,tilt.y,0.);
        }
        VERTEX+=(VERTEX-center)*(.27*swell);
        VERTEX+=vec3(side*.51,.16,.855)*lift;
    } else if (rig<5.5) {
        VERTEX+=axis*lift;
    } else if (rig<7.5) {
        float beat=sin(t*3.26+side*.32);
        if (rig>6.5) {
            float reach=abs(p.x)-.245;
            float angle=side*mix(.56*beat-.19,.87-.73*swell+.08*beat,hot);
            VERTEX.xy=pivot(vec2(side*reach,p.y*(1.+.13*beat-.61*preload)),angle)+vec2(side*.245,0.);
            VERTEX.z+=reach*(.27*cos(t*3.26)-.43*hot);
            NORMAL.xy=pivot(NORMAL.xy,angle);
        }
        VERTEX+=vec3(side,0.,.19)*carriage;
    } else if (rig<8.5) {
        VERTEX+=(p-vec3(0.,-.032,.275))*(.29*swell);
        VERTEX+=vec3(0.,-.145,.989)*lift;
        VERTEX.y+=.002*sin(t*1.77)+.002*hot-.003*happy;
        VERTEX.z+=.014*hot;
    } else if (rig<9.5) {
        float bend=(.32*sin(t*1.42)+.11*sin(t*3.1))*(1.-.79*hot+.42*happy);
        bend*=smoothstep(.242,.266,p.y);
        VERTEX.xy=pivot(p.xy-vec2(0.,.244),bend)+vec2(0.,.244);
        NORMAL.xy=pivot(NORMAL.xy,bend);
        VERTEX.y-=.054*preload*smoothstep(.249,.317,p.y);
        VERTEX.y+=.048*swell*smoothstep(.17,.239,p.y);
        VERTEX+=vec3(0.,.982,.19)*carriage;
    } else {
        float wag=sin(t*2.1)*(.59+.26*hot)*smoothstep(.31,.36,-p.z);
        VERTEX.xz=pivot(p.xz+vec2(0.,.33),wag)-vec2(0.,.33+lift.z);
        NORMAL.xz=pivot(NORMAL.xz,wag);
    }
    // Settle before the pulse. Releasing pressure doesn't kick the shell back out.
    float kick=.058*smoothstep(.48,.68,air)*(1.-smoothstep(.68,.91,air))*smoothstep(.78,1.,hot);
    vec3 compact=mix(vec3(.85,.79,.95),vec3(1.+kick),swell)-vec3(.12,.14,0.)*preload;
    VERTEX*=compact;
    NORMAL=normalize(NORMAL/compact);
}

float spot(vec2 v,float r) {
    return 1.-smoothstep(r-.026,r+.026,length(v));
}

void fragment() {
    float rig=floor(UV.x*.5);
    float finish=floor(UV.y*.5);
    vec3 p=rest;
    float t=mood.x;
    float hot=mood.z;
    float seed=fract(mood.w);
    float happy=step(1.,mood.w)*(1.-hot);
    vec3 brass=vec3(.684,.278,.069);
    vec3 milk=mix(vec3(.92,.79,.593),vec3(.86,.832,.748),seed);
    vec3 rubber=vec3(.029,.026,.038);
    vec3 led=vec3(1.,.389,.039);
    vec2 st=(rig<.5?p.xy*2.79:UV*vec2(.62,1.49)+p.xy*.69)+seed;
    // Keep the original UV cells for hinge and finish IDs. Only vary
    // paint loss, anchored to each unit's undeformed shell.
    vec2 a,b,c;
    vec2 du=dFdx(st),dv=dFdy(st);
    vec3 weights=frameGrid(st+frameKey(p)*2.1+seed*7.63,a,b,c);
    vec3 orm=vec3(0.),patina=vec3(0.);
    for(int i=0;i<3;i++) {
        vec4 t0=frameTap(i,a,b,c,st,1.);
        vec2 dx=wearRotate(du,t0.zw),dy=wearRotate(dv,t0.zw);
        float w=frameWeight(i,weights);
        orm+=w*textureGrad(enamel,t0.xy,dx,dy).rgb;
        patina+=w*textureGrad(glaze,t0.xy,dx,dy).rgb;
    }
    float rim=pow(1.-clamp(abs(dot(VIEW,NORMAL)),0.,1.),3.);
    vec3 col=rubber;
    vec3 glow=vec3(0.);
    float metal=.09;
    float rough=.24+.24*orm.g;
    float coat=.7;
    if (finish<.5) {
        coat=.15;
        if (rig<.5) {
            float rib=.5+.5*cos(p.z*166.);
            float face=smoothstep(.165,.171,p.z);
            float belly=1.-smoothstep(-.054,-.05,p.y+.006*cos(p.x*37.));
            float socket=length((vec2(abs(p.x),p.y)-vec2(.122,.034))*vec2(1.2,1.));
            vec3 band=mix(brass*.42,milk,belly)*mix(vec3(.83),patina,.65);
            band*=.39+.61*smoothstep(.078,.108,socket);
            col=mix(vec3(.327,.014,.008)*(.11+.89*rib)*mix(vec3(1.),patina,.42),band,face);
            col=mix(col,brass,face*(1.-smoothstep(.001,.003,abs(p.z-.173))));
            glow=vec3(.084,.005,.002)*hot*rib*(1.-face);
            metal+=.52*face*(1.-belly);
            coat=face*.83;
        }
    } else if (finish<2.5) {
        col=finish<1.5?vec3(.097,.022,.047):milk*patina*1.18;
        vec2 uv=abs(fract(UV)-.5);
        float edge=max(uv.x,uv.y);
        float seat=1.-smoothstep(.041,.073,length((uv-vec2(0.,.031))*vec2(.46,1.)));
        float groove=smoothstep(.303,.387,edge);
        float chip=smoothstep(.063,.391,orm.b+.135*groove+.118*seat);
        col=mix(col,brass,smoothstep(.379,.389,edge));
        col=mix(col,vec3(.24,.12,.041),chip*.81)*(1.-.48*seat-.33*groove);
        if (COLOR.g>.97 && p.z>.12) {
            vec2 mark=(p.xy-vec2(0.,.147))*vec2(37.,42.);
            float symbol=min(abs(length(mark)-.72),abs(mark.y+.212*mark.x)+max(0.,abs(mark.x)-1.15));
            col=mix(vec3(.45,.024,.012),col,smoothstep(.05,.114,symbol));
        }
        metal+=chip*.56;
        rough+=.17*groove+.08*seat;
    } else if (finish<4.5) {
        col=(finish<3.5?brass:vec3(.051,.057,.063))*(.37+.67*patina);
        metal=.7;
        rough=.14+.38*orm.g;
        glow=col*(.045+.11*rim);
    } else if (finish<5.5) {
        vec2 eye=vec2(((abs(p.x)-.122)*.848-(p.z-.238)*.53)*sign(p.x),p.y-.034)/.071;
        vec2 iris=eye+vec2(.085*sign(p.x)+.066*sin(t*.77),-.053*cos(t*.94));
        float wink=smoothstep(.994,.999,cos(t*.48+seed*8.+.4))*(1.-hot);
        float ring=spot(iris,.723)-spot(iris*vec2(1.27,1.),.387);
        ring*=.83+.17*sin(atan(iris.y,iris.x)*37.);
        float arc=1.-smoothstep(.08,.157,length(vec2(max(abs(eye.x)-.43,0.),eye.y-.17+1.16*eye.x*eye.x)));
        float blink=1.-smoothstep(.057,.12,length(vec2(max(abs(eye.x)-.39,0.),eye.y)));
        float glyph=mix(mix(ring*(.28+.16*hot),blink,wink),arc,happy);
        float glint=spot(iris-vec2(.159,.235),.142)+.52*spot(iris+vec2(.193,.244),.061);
        col=vec3(.004,.017,.031);
        glow=led*(1.61*glyph+.057*spot(iris,.66)*(1.-max(wink,happy)));
        glow+=vec3(1.97,1.78,1.43)*glint*(1.-max(wink,happy));
        glow+=vec3(.059,.146,.209)*smoothstep(.29,.94,eye.y+.29*eye.x*eye.x);
        rough=.107;
        coat=.98;
    } else if (finish<6.5) {
        led=mix(led,vec3(1.,.026,.003),hot);
        col=led*.37;
        float bulb=pow(clamp(abs(dot(VIEW,NORMAL)),0.,1.),2.);
        glow=led*(.39+bulb*(1.35+.48*sin(t*2.73)+hot*.97))+vec3(.44)*bulb*bulb;
    } else if (finish<7.5) {
        col=vec3(1.,.136,.084);
        glow=col*(.75+happy*.74);
    } else if (finish<8.5) {
        float u=rig<8.?abs(p.x)-.266:-p.z-.344;
        float radius=length(vec2(u,p.y));
        float seam=cos(atan(p.y,u)*42.36);
        col=mix(vec3(.166,.036,.124),milk,smoothstep(.145,.15,radius));
        col=mix(col,brass,.77*smoothstep(.88,.99,seam));
        col*=.83+.17*seam;
        NORMAL*=sign(dot(NORMAL,VIEW));
        rough=.63;
        coat=.19;
    } else {
        col=vec3(.012,.005,.009);
        rough=.74;
        coat=.0;
    }
    ALBEDO=col*(.78+.25*orm.r-.16*(orm.g-.5));
    EMISSION=glow+col*(.055+.095*rim);
    ALPHA=visibility;
    ALPHA_HASH_SCALE=1.;
    float recess=cavity(contact_map)*(1.-smoothstep(4.3,4.5,finish));
    float polished=brightRim(contact_map);
    float enamelZone=step(.5,finish)*(1.-step(2.5,finish));
    float alloyZone=step(2.5,finish)*(1.-step(4.5,finish));
    ALBEDO*=1.-.32*recess;
    ROUGHNESS=clamp(rough+.203*recess+.214*(contact_map.a-.46)*enamelZone-.093*polished*alloyZone,.095,.858);
    METALLIC=mix(mix(metal,.032,enamelZone),.917,alloyZone)*(1.-.87*recess);
    AO=1.-recess*.56;
    SPECULAR=.46;
    CLEARCOAT=coat;
    CLEARCOAT_ROUGHNESS=.12+.16*orm.g;
}
