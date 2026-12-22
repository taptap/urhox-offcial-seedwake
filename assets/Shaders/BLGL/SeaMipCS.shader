// Preserve E[slope^2] independently of E[slope] through the mip chain.
shader_type compute;
workgroup_size(8,8,1);
uniform readonly image2D coarse_input : format_rgba16f;
uniform writeonly image2D coarse_output : format_rgba16f;

void compute() {
    ivec2 p=ivec2(GLOBAL_INVOCATION_ID.xy);
    vec4 sum=imageLoad(coarse_input,p*2)+imageLoad(coarse_input,p*2+ivec2(1,0))
            +imageLoad(coarse_input,p*2+ivec2(0,1))+imageLoad(coarse_input,p*2+ivec2(1,1));
    imageStore(coarse_output,p,sum*.25);
}
