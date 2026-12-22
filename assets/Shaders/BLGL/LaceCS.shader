// Pirate-Ship-Sunset periodic foam tile. B stores the broad wind envelope.
shader_type compute;
workgroup_size(8,8,1);
uniform writeonly image2D weave : format_rgba16f;

vec2 h22(vec2 p) {
    vec3 q=fract(p.xyx*vec3(.1031,.1030,.0973));
    q+=dot(q,q.yzx+33.33);
    return fract((q.xx+q.yz)*q.zy);
}
float gradient(vec2 i,vec2 f,vec2 o,vec2 per) {
    return dot(normalize(h22(mod(i+o,per)+.5)*2.-1.+1e-4),f-o);
}
float pnoise(vec2 p,vec2 per) {
    vec2 i=floor(p),f=p-i;
    vec2 w=f*f*f*(f*(f*6.-15.)+10.);
    float a=gradient(i,f,vec2(0.),per), b=gradient(i,f,vec2(1.,0.),per);
    float c=gradient(i,f,vec2(0.,1.),per), d=gradient(i,f,vec2(1.),per);
    return mix(mix(a,b,w.x),mix(c,d,w.x),w.y);
}
float pfbm(vec2 p,float period,int octaves) {
    float a=.5,s=0.;
    vec2 per=vec2(period);
    for(int i=0;i<octaves;i++) {
        s+=a*pnoise(p,per);
        p*=2.; per*=2.; a*=.5;
    }
    return s;
}
vec2 pworley(vec2 p,float period) {
    vec2 cell=floor(p),f=p-cell;
    float first=8.,second=8.;
    for(int y=-1;y<=1;y++) for(int x=-1;x<=1;x++) {
        vec2 o=vec2(float(x),float(y));
        vec2 r=o+h22(mod(cell+o,period)+.31)-f;
        float d=dot(r,r);
        if(d<first) { second=first; first=d; }
        else second=min(d,second);
    }
    return sqrt(vec2(first,second));
}
void compute() {
    ivec2 id=ivec2(GLOBAL_INVOCATION_ID.xy);
    vec2 uv=(vec2(id)+.5)/1024.;
    vec2 w=uv+.035*vec2(pfbm(uv*6.,6.,4),pfbm(uv*6.+31.,6.,4))
             +.010*vec2(pfbm(uv*24.,24.,3),pfbm(uv*24.+7.,24.,3));
    vec2 a=pworley(w*7.,7.), b=pworley(w*15.+3.,15.);
    vec2 c=pworley(w*34.+5.,34.), d=pworley(w*80.,80.);
    float e1=1.-smoothstep(0.,.34,a.y-a.x),e2=1.-smoothstep(0.,.42,b.y-b.x),e3=1.-smoothstep(0.,.5,c.y-c.x);
    float n=pfbm(uv*5.,5.,5)*.5+.5;
    float lace=max(e1*(.6+.6*n),max(e2*.74*(.5+n*.8),e3*.52));
    lace=lace*.78+.22*n+.10*(1.-d.x);
    float bub=(1.-smoothstep(0.,.55,c.x))*.6+(1.-smoothstep(0.,.5,d.x))*.5;
    imageStore(weave,id,clamp(vec4(lace,bub,n,(e2+e3)*.5),0.,1.));
}
