// Pirate-Ship-Sunset, R2 wave synthesis and capMat. Periodic patches share
// the same integration time, but have independent seeded wave trains.
shader_type compute;
workgroup_size(8,8,1);
readonly buffer vec4 spectrum[];
uniform sampler2D previous : filter_linear, repeat_enable;
uniform writeonly image2D displacement : format_rgba16f;
uniform writeonly image2D slopes : format_rgba16f;
uniform vec4 tick; // time, delta, valid history, 0 = gravity, 1 = capillary

void compute() {
    ivec2 id=ivec2(GLOBAL_INVOCATION_ID.xy);
    vec2 uv=(vec2(id)+.5)/512.;
    bool small=tick.w>.5;
    int lo=small ? 56 : 0, hi=small ? 104 : 56;
    vec3 D=vec3(0.), J=vec3(0.);
    vec2 s=vec2(0.);
    for(int i=lo;i<hi;i++) {
        vec4 w=spectrum[i*2], k=spectrum[i*2+1];
        float ph=6.28318530718*dot(w.xy,uv)+w.w-k.w*tick.x;
        float sn=sin(ph)*w.z, cs=cos(ph)*w.z;
        vec2 kh=k.xy/k.z;
        D.y+=cs;
        D.xz-=kh*sn*1.15;
        s-=k.xy*sn;
        J-=vec3(kh.x*k.x,kh.y*k.y,kh.x*k.y)*cs*1.15;
    }
    float det=(1.+J.x)*(1.+J.y)-J.z*J.z;
    s/=max(vec2(.45),1.+J.xy);
    float cap=0.;
    if(!small) {
        float dt=tick.y;
        if(tick.z>.5) {
            vec2 e=vec2(1./512.,0.);
            float mean=(textureLod(previous,uv+e,0.).a+textureLod(previous,uv-e,0.).a
                       +textureLod(previous,uv+e.yx,0.).a+textureLod(previous,uv-e.yx,0.).a)*.25;
            cap=mix(textureLod(previous,uv,0.).a,mean,clamp(dt*3.,0.,.5));
        }
        float birth=1.-smoothstep(.30,.70,det);
        cap=min(1.4,cap*exp(-.55*dt)+birth*dt*5.5);
    }
    imageStore(slopes,id,vec4(s,dot(s,s),cap));
    imageStore(displacement,id,vec4(D,det));
}
