// The twelve spans form one mesh. Lay out the paving in bridge metres, not
// the separate UV islands on the tops, undersides and bevels of the spans.
shader_type spatial;
render_mode shading_model_pbr, cull_back;
uniform sampler2D lime : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_enable;
#include "FrameWear.shaderinc"
varying vec3 stock;

void vertex() {
    stock=VERTEX;
}

// Fraction of the pixel covered by a narrow strip, including grazing views.
float strip(float d, float radius, float px) {
    return clamp((radius+.5*px-abs(d))/px,0.,min(1.,2.*radius/px));
}

void fragment() {
    vec3 n=NORMAL;
    vec2 p=stock.xz;
    vec2 uv=(p-stock.y*n.xz)/2.4;
    vec2 tileA,tileB,tileC;
    vec3 weights=frameGrid(uv,tileA,tileB,tileC);
    vec2 du=dFdx(uv),dv=dFdy(uv);
    vec4 stone=vec4(0.),data=vec4(0.);
    for(int i=0;i<3;i++) {
        vec4 t=frameTap(i,tileA,tileB,tileC,uv,1.);
        float w=frameWeight(i,weights);
        vec2 gx=wearRotate(du,t.zw),gy=wearRotate(dv,t.zw);
        stone+=w*textureGrad(lime,t.xy,gx,gy);
        vec4 b=textureGrad(relief,t.xy,gx,gy);
        data+=w*vec4(.5+frameSlope(b.xy,t.zw),b.zw);
    }
    float salt=texture(lime,vec2(.084*p.x+.031*p.y,.061*p.y-.038*p.x)).a;
    float wear=.61*stone.a+.39*salt;
    float top=smoothstep(.82,.99,n.y);
    vec2 px=max(fwidth(p),vec2(.003));

    // Four courses per 10 m casting. Clip the corners along the brass guides
    // and keep the raised orange direction markers clear in the middle.
    float x=abs(p.x);
    // Leave room for a steel shoe over each rounded expansion joint.
    float endDist=5.-abs(mod(p.y,10.)-5.);
    float shoe=1.-smoothstep(.264,.286,endDist);
    float z=min(1.25-abs(mod(p.y,2.5)-1.25),endDist-.275);
    float wall=max(x-1.48,(x-1.20-z)*.7071);
    float edge=min(abs(z),min(abs(wall),abs(x-3.14)));
    float pxWall=max(.004,fwidth(wall));
    float shoulder=smoothstep(-pxWall,pxWall,wall)*top;
    float pxEdge=max(.004,fwidth(edge));
    float joint=strip(edge,.014,pxEdge)*top;
    float bed=strip(wall+.092,.056,pxWall)*top;
    float brass=strip(wall+.092,.028+.009*(wear-.5),pxWall)*top;
    float traffic=(1.-smoothstep(.08,.44,abs(x-.84)+.29*(wear-.5)))*top;

    // Removable drain covers. Leave a solid land at each joint; water exits
    // through rounded slots, not through the fasteners or the brass lip.
    float across=abs(x-2.74);
    float gutter=strip(across,.177,px.x)*top;
    float rib=mod(p.y+.36*(x-2.74)+.0625,.125)-.0625;
    float pitch=px.y+.36*px.x;
    float slot=length(vec2(max(across-.095,0.),rib));
    float slots=mix(strip(slot,.024,pitch),.384*strip(across,.119,px.x),smoothstep(.06,.125,pitch));
    float vent=smoothstep(.088,.111,z)*top;
    float hole=slots*vent;
    float rim=strip(slot-.027,.004,pitch)*vent*(1.-smoothstep(.012,.045,pitch));
    float lip=strip(across-.151,.009,px.x)*gutter*(1.-shoe);
    vec2 bolt=vec2(x-1.71,z-.22);
    float socket=length(bolt);
    float pxPin=max(.004,fwidth(socket));
    float ring=strip(socket,.078,pxPin)*top;
    float pin=strip(socket,.048,pxPin)*top;
    float drive=max(abs(bolt.y),dot(abs(bolt),vec2(.866,.5)));
    float keyway=strip(drive,.018,pxPin)*pin;

    // Grit stops where a cross joint meets the mitre. A wheel can polish a
    // straight joint, but cannot reach down into the socket or drain recess.
    float flow=texture(lime,p*vec2(.24,1.57)+vec2(.18,.31)+salt*.31).a;
    float grit=texture(lime,p*2.28+vec2(flow,salt)*.41).a;
    float silt=.47*(1.-wear)+.29*flow+.24*grit;
    float corner=1.-smoothstep(.038,.31+.21*flow,length(vec2(wall,z)));
    float drain=1.-smoothstep(.014,.11+.19*wear,abs(across-.177));
    float seat=1.-smoothstep(.007,.072+.101*flow,abs(socket-.063));
    float jointBed=1.-smoothstep(.015,.129,edge);
    float pocket=max(max(corner,seat),drain*(.69+.31*jointBed));
    float trapped=max(pocket,jointBed*(.64-.53*traffic));
    float dirt=top*(1.-shoe)*smoothstep(.56,.94,silt+.43*trapped)*trapped;
    dirt*=1.-.86*pin;
    float contact=top*(1.-shoe)*max(1.-smoothstep(.009,.061,edge),
        max(1.-smoothstep(.002,.036,abs(across-.177)),1.-smoothstep(.006,.042,abs(socket-.063))));

    vec3 base=stone.rgb*mix(vec3(.92,.98,1.),vec3(.24,.435,.526),shoulder);
    base*=.805+.31*salt+.115*traffic;
    float rough=data.b-.21*traffic;
    float steel=max(max(bed,shoe),max(ring,gutter));
    float inlay=max(max(brass,pin),lip)*(1.-shoe);
    float oxide=smoothstep(.57,.93,1.-wear+.29*pocket-.19*pin);
    vec3 alloy=mix(vec3(.73,.39,.14),vec3(.061,.19,.159),oxide);
    base=mix(base,vec3(.054,.087,.104)*(.52+.86*wear+.53*gutter),steel);
    base=mix(base,vec3(.31,.32,.29),rim*(.38+.52*wear));
    base=mix(base,alloy,inlay);
    rough=mix(mix(rough,.49-.21*rim,steel),.28+.38*oxide,inlay);
    float gap=max(max(joint*(1.-shoe),hole),keyway);
    vec3 deposit=mix(vec3(.092,.041,.019),vec3(.018,.056,.037),max(oxide,drain));
    base=mix(base,deposit*(.5+.98*grit),.9*dirt);
    ALBEDO=mix(base,vec3(.011,.017,.019),gap)*COLOR.rgb;
    METALLIC=mix(.67*steel,.88-.78*oxide,inlay)*(1.-gap)*(1.-dirt);
    ROUGHNESS=mix(mix(rough,.84,dirt),.86,gap);
    AO=mix(data.a*(1.-.4*contact),.32,gap);

    // The mortar and the cover sit below the grit. Derive a surface gradient
    // in metres so glancing highlights have the same width from either side.
    float key=abs(wall+.092);
    float h=.012*smoothstep(.008,.041,edge)-.004*(1.-smoothstep(.044,.066,key));
    h+=.005*(1.-smoothstep(.019,.034,key))+.003*lip-.009*hole+.0017*rim;
    h-=.005*(1.-smoothstep(.068,.087,socket))-.004*(1.-smoothstep(.036,.051,socket));
    h-=.005*keyway+.006*(1.-smoothstep(.002,.021,abs(across-.177)));
    h*=1.-shoe;
    vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX);
    vec3 u=cross(dy,n),v=cross(n,dx);
    float det=dot(dx,u);
    vec3 slope=(u*dFdx(h)+v*dFdy(h))*sign(det)/max(abs(det),1.e-8);
    vec3 grain=vec3(data.r-.5,0.,data.g-.5)*(1.86-.83*traffic-1.1*steel);
    NORMAL=normalize(n+top*(grain-slope));
}
