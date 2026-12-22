// A cast bronze rim, a recessed enamel field and the pilot's twin-sail mark.
// All dimensions below are in metres on the original Deck and SealArch castings.
shader_type spatial;
render_mode shading_model_pbr, cull_back;
uniform sampler2D copper : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lime : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dial : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float upright=0.;
#include "FrameWear.shaderinc"
varying vec3 stock;

#include "FrameFinish.shaderinc"
void vertex() {
    contact_map=frameLookup(float(VERTEX_ID));
    stock=VERTEX;
}

float cut(float d,float px) {
    return clamp(.5-d/px,0.,1.);
}

// Signed distance to the clipped corners shared with the centre paving.
float bezel(vec2 halfSpace,float bevel) {
    return max(max(halfSpace.x,halfSpace.y),(halfSpace.x+halfSpace.y+bevel)*.7071);
}

float sail(vec2 q,float px) {
    // A clear channel between the two sails, a sheer line and a keel.
    float x=abs(q.x);
    float leech=.52-.54*q.y-.134*(1.-q.y*q.y);
    float cloth=max(max(.061-x,x-leech),max(q.y-.58,-q.y-.177+.175*x));
    float hull=max(abs(q.y+.323-.176*x)-.067,x-.61);
    float wave=max(abs(q.y+.512)-.035,x-.29);
    return cut(min(cloth,min(hull,wave)),px);
}

void fragment() {
    vec3 n=NORMAL;
    float span=abs(mod(stock.z,10.)-5.);
    float bracket=abs(span-2.45);
    float y=stock.y;
    float rail=1.-step(1.,y);
    float front=mix(smoothstep(.92,.995,-sign(stock.x)*n.x)*rail,smoothstep(.92,.995,-n.z),upright);
    vec2 p=mix(stock.zy,stock.xy,upright);
    float depth=mix(abs(stock.x)-5.03,stock.z+1.482,upright);
    // Unfold the return faces along their own axis, keeping the brushed grain
    // parallel to the rim right across the chamfer.
    vec2 flank=mix(n.zy,n.xy,upright);
    vec2 uv=(p+depth*sign(flank)*step(vec2(.54),abs(flank)))/.91;
    uv+=.035*sin(stock.yz*2.31+stock.zx*.83);
    // Only the raw bronze and its wear move between samples. The dial,
    // recessed frame and twin-sail relief remain in casting coordinates.
    vec2 tileA,tileB,tileC;
    vec3 weights=frameGrid(uv+frameKey(stock)*.23,tileA,tileB,tileC);
    vec2 du=dFdx(uv),dv=dFdy(uv);
    vec3 bronze=vec3(0.);
    float height=0.,grain=0.;
    for(int i=0;i<3;i++) {
        vec4 t=frameTap(i,tileA,tileB,tileC,uv,0.);
        float w=frameWeight(i,weights);
        bronze+=w*textureGrad(copper,t.xy,du,dv).rgb;
        height+=w*textureGrad(relief,t.xy,du,dv).a;
        vec2 ratio=vec2(.57,.92);
        grain+=w*textureGrad(lime,t.xy*ratio,du*ratio,dv*ratio).a;
    }
    float streak=wearNoise(p*vec2(11.53,.82)+.26*grain);
    float px=max(.0015,max(fwidth(p.x),fwidth(p.y)));

    // Each span has a long centre cover and two short covers clear of the
    // two steel saddles. The joint at 0 / 10 remains open, with no post there.
    float endBay=step(2.45,span)*(1.-upright);
    vec2 q=vec2(span-3.9*endBay,y-.37);
    vec2 halfSize=vec2(mix(1.905,.881,endBay),.208);
    float trim=.011;
    float radius=.149;
    float foot=abs(y-.0635);
    // At the copper face the steel's 115 mm chamfer has 70 mm left.
    float saddle=bezel(vec2(bracket-.405,.265-y),.07);
    float seam=min(foot,abs(saddle));
    float runoff=(1.-smoothstep(.009,.086,abs(bracket-.27)))*(1.-smoothstep(.214,.29,y));
    if (upright>.5) {
        q=vec2(abs(stock.x)-5.34,y-4.8);
        halfSize=vec2(.439,.889);
        trim=.019;
        radius=.365;
        seam=abs(.98-abs(q.y));
        runoff=(1.-smoothstep(.008,.071,abs(abs(q.x)-.329)))*smoothstep(.09,.73,.89-q.y);
    }
    vec2 boundary=abs(q)-halfSize;
    float frame=bezel(boundary,.116);
    float field=cut(frame,px)*front;
    float brassLine=cut(abs(frame+.031)-trim,px);
    vec2 head=abs(boundary+vec2(.11,.092));
    float screw=length(head);
    float washer=cut(screw-.044,px);
    float rivet=cut(max(head.y,dot(head,vec2(.866,.5)))-.026,px);
    vec2 instrument=(q-vec2(0.,.13*upright))/radius;
    float r=length(instrument);
    float face=cut(r-1.,px/radius)*(1.-endBay);
    float scale=texture(dial,.5+instrument*vec2(.5,-.5)).a*face;
    float mark=sail(instrument,px/radius)*face;

    // On the horizontal cover the channels narrow towards the braces. The
    // uprights carry the same three bars below the stamped signal instead.
    float flute;
    if (upright>.5) {
        float band=q.y+.516;
        flute=max(abs(band)-.149,max(abs(mod(band+.06,.12)-.06)-.022,abs(q.x)-.194-.64*band));
    } else {
        float endStop=halfSize.x-.246-abs(q.x);
        float rib=abs(abs(q.y)-.052)-.019;
        float clearance=.218+.155*abs(q.y)-abs(q.x)-.32*endBay;
        flute=max(rib,max(clearance,1.34*abs(q.y)-endStop));
    }
    float channel=cut(flute,px);
    float recess=max(cut(frame+.001,px)-cut(frame+.017,px),max(washer-rivet,channel));
    float chased=max(max(rivet,brassLine),max(cut(flute+.009,px),clamp((scale-.36)*1.6,0.,1.)));

    // Water collects under the bracket and wicks into the seat. On exposed
    // rolled lips the same abrasion removes the oxide instead of darkening it.
    float hollow=min(abs(frame),min(abs(flute),abs(screw-.037)));
    float inside=(1.-smoothstep(.003,.028+.033*grain,hollow))*front;
    float rooted=(1.-smoothstep(.005,.14+.127*grain,seam))*front;
    float reach=.45-max(0.,abs(depth-.27)-.225)-max(0.,y-.685);
    float cap=(1.-smoothstep(.008,.149,abs(bracket-reach)))*step(.5,n.y)*rail*(1.-upright);
    rooted=max(rooted,cap);
    float pool=max(inside,rooted);
    float grime=clamp(.48*grain+.36*streak+.16*height,0.,1.);
    float dirt=smoothstep(.51,.98,grime+.44*pool)*pool*(1.-.55*rivet);
    float contact=max(cap,(1.-smoothstep(.004,.043+.028*grain,abs(saddle)))*front*(1.-upright));
    dirt=max(dirt,contact*(.62+.36*streak));
    float trail=runoff*smoothstep(.19,.78,streak+.18*grain)*front;
    float patina=smoothstep(.44,.72,height+.24*rooted+.16*trail);
    // The coping rises from .65 to .72 m across the cut. The shoulders wear
    // first; the protected strip under each steel saddle keeps its oxide.
    float lip=min(abs(y-.65),abs(y-.72));
    float bevelFace=step(.5,n.y)*step(.5,abs(n.x))*rail*(1.-upright);
    float hone=bevelFace*(1.-smoothstep(0.,.005+.013*grain,lip))*(1.-smoothstep(.005,.023,px));
    float rub=(.34*bevelFace+.66*hone)*(1.-rooted)*smoothstep(.19,.68,grain+.16*streak);
    patina*=1.-.81*rub;
    vec3 gold=vec3(.85,.483,.158)*(.68+.46*grain);
    vec3 casting=mix(mix(bronze,vec3(.043,.174,.135),patina),gold,.63*rub);
    vec3 enamel=mix(vec3(.034,.145,.162),vec3(.82,.203,.033),upright)*(.73+.47*grain);
    float chip=smoothstep(.63,.81,height+.15*inside+.075*grain);
    float paint=field*(1.-chip);
    vec3 base=mix(casting,enamel,paint);
    base=mix(base,vec3(.012,.031,.041),max(face,.89*recess)*front);
    float inlay=chased*field*(1.-.63*chip);
    base=mix(base,gold,inlay);
    base=mix(base,vec3(.95,.88,.663),mark*front*(1.-.36*chip));
    base=mix(base,mix(vec3(.178,.052,.016),vec3(.057,.098,.068),upright),.76*trail);
    base=mix(base,mix(vec3(.041,.025,.018),vec3(.018,.066,.047),streak),.91*dirt);
    float trapped=cavity(contact_map);
    float glint=brightRim(contact_map);
    float grainClass=smoothstep(.24,.78,contact_map.a);
    METALLIC=mix(.953*(1.-paint)*(1.-patina),.938,inlay)*(1.-dirt)*(1.-trail)*(1.-.77*trapped);
    ROUGHNESS=clamp(.34+.27*patina+.12*paint-.15*inlay+.28*dirt+.14*trail-.105*rub,.22,.94);
    ROUGHNESS=clamp(ROUGHNESS+.162*trapped-.13*glint+.13*(grainClass-.5),.165,.92);
    AO=clamp(1.-.46*pool-.17*recess*front-.24*contact,.12,1.)*contactAO(contact_map);
    ALBEDO=base*COLOR.rgb;

    // Round the flutes over a physical bevel instead of a one-pixel height
    // jump. A moving camera then sees a continuous highlight along the rim.
    float bevel=max(.012,px);
    float h=front*(-.009*cut(frame+.006,bevel)-.005*cut(flute,bevel)
        +.003*cut(abs(frame+.031)-trim,bevel)+.004*(rivet-washer)+.008*face+.002*mark);
    h+=.0016*height*(1.-.54*paint);
    vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX);
    vec3 u=cross(dy,n),v=cross(n,dx);
    float det=dot(dx,u);
    vec3 shoulder=vec3(-n.x,n.y,0.)*(sign(y-.685)*.43*hone);
    NORMAL=normalize(n+shoulder-(u*dFdx(h)+v*dFdy(h))*sign(det)/max(abs(det),1.e-8));
}
