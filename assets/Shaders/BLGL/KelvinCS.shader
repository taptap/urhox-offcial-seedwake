// Pirate-Ship-Sunset's 180-direction deep-water Green function. Mirrored
// angles combine into sin(k x cos theta) cos(k y sin theta). Store the two
// source widths together, then sample at six stations in PacketSeaCS.
// Only the near field is forced. Far waves propagate on the world grid.
shader_type compute;
workgroup_size(8,8,1);
uniform writeonly image2D influence : format_rgba16f;

void compute() {
    ivec2 id=ivec2(GLOBAL_INVOCATION_ID.xy);
    vec2 p=(vec2(id)+.5)/vec2(512.,256.)*vec2(96.,40.)-vec2(72.,0.);
    vec2 sum=vec2(0.);
    for(int i=0;i<90;i++) {
        float angle=(float(i)+.5)*(3./180.);
        float c=cos(angle),k=.185/(c*c);
        vec2 w=exp(-k*k*.5*vec2(1.25*1.25,1.5*1.5))/(c*c*c*c);
        sum+=w*sin(k*p.x*c)*cos(k*p.y*sin(angle));
    }
    float dn=1.-smoothstep(-5.,1.5,p.x*.92+p.y*.30);
    imageStore(influence,id,vec4(sum*(3./90.)*dn,0.,0.));
}
