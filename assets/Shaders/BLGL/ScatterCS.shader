// Compact 16-bit growth sites. Expand to native transform rows, pigment, lightmap, animation parameters.
shader_type compute;
workgroup_size(64,1,1);
uniform sampler2D growth_sites : filter_nearest;
uniform vec4 species = vec4(0.0);
readwrite typed buffer vec4 plants[];

void compute() {
    uint id=GLOBAL_INVOCATION_ID.x;
    uint offset=id*6u;
    if (offset+5u<bufferLength(plants)) {
        ivec2 tc=ivec2(int(id%256u)*2,int(id/256u));
        vec4 high=floor(texelFetch(growth_sites,tc,0)*255.0+.5);
        vec4 low=floor(texelFetch(growth_sites,tc+ivec2(1,0),0)*255.0+.5);
        vec4 values=high*256.0+low;
        vec3 pos=values.xyz/vec3(32.0,128.0,32.0)-vec3(1024.0,128.0,1024.0);
        float sy=values.w/1024.0;
        vec4 dice=fract(low*vec4(.13574,.17837,.11721,.12423)+high.wzyx*.007384);
        dice+=dot(dice,dice.wzxy+31.429);
        dice=fract((dice.xxyz+dice.yzxx)*dice.zwyx);
        // The dry rock convex hulls use the same exactly representable byte arithmetic in Traverse.
        if (species.w==1.) {
            dice=mod(low*vec4(37.,83.,151.,193.)+low.zwxy*vec4(179.,37.,91.,133.)+
                high.yzxw*vec4(113.,169.,71.,99.),vec4(256.))/256.;
        }
        float angle=dice.x*6.2831853;
        float sn=sin(angle);
        float cs=cos(angle);
        float sx=sy*species.x*(.74+.56*dice.y);
        float sz=sy*species.y*(.78+.53*dice.w);
        float lean=species.z*(dice.z-.5);
        float ca=cos(lean);
        float sa=sin(lean);
        plants[offset+0u]=vec4(cs*sx,-sn*sa*sy,sn*ca*sz,pos.x);
        plants[offset+1u]=vec4(0.0,ca*sy,sa*sz,pos.y);
        plants[offset+2u]=vec4(-sn*sx,-cs*sa*sy,cs*ca*sz,pos.z);
        // Static site variation is shared by every vertex, LOD, motion vector and shadow.
        // Ribbon and Tidegrass use RGB only; the unused instance alpha carries one scalar.
        vec4 data=vec4(dice.z*6.2831853,dice.y,dice.w,sy);
        float extra=1.;
        if (species.w==2.) { // Ribbon
            float bed=.47+.26*sin(.57*pos.x+.33*pos.z+sin(.81*pos.z))+.27*cos(.88*pos.z-pos.x*.21);
            float shoal=smoothstep(3.4,9.4,abs(pos.x+26.)+1.43*sin(pos.z*.51+pos.x*.17));
            extra=smoothstep(.46,.97,bed+.31*dice.y+.11*shoal);
            data.z=bed*.44+dice.w*.56;
        } else if (species.w==3.) { // Anthozoa
            float bed=.5+.25*cos(pos.x*.69+pos.z*.38)+.25*sin(pos.z*.935-pos.x*.31);
            float bank=smoothstep(1.3,6.2,abs(pos.x+26.));
            // All LODs and shadow draws share this colony's fan and cup weights.
            float f=dice.w*.72+bed*.28;
            data.x=bed;
            data.z=smoothstep(.24,.56,f)*(1.-smoothstep(.69,.79,f));
            extra=smoothstep(.66,.84,f);
            data.w=.71+(.48+1.02*bank)*smoothstep(.15,.84,bed);
        } else if (species.w==4.) { // Marsh
            float neighborhood=.49+.217*sin(pos.x*1.31+pos.z*.521)+.18*cos(pos.z*2.53+pos.x*.215);
            data.w=neighborhood+.318*(dice.y-.5);
        } else if (species.w==5.) { // Tidegrass
            extra=.51+.28*sin(pos.x*.84+pos.z*.66)+.24*cos(pos.z*1.81-pos.x*.33);
            data.w=smoothstep(.68,1.04,sy);
            data.y=smoothstep(.28,.92,dice.y*.52+extra*.64+data.w*.37);
        }
        plants[offset+3u]=vec4(mix(vec3(.66,.74,.57),vec3(1.12,1.04,.98),dice.w)*(.83+dice.z*.29),extra);
        plants[offset+4u]=vec4(1.0,1.0,.0,.0);
        plants[offset+5u]=data;
    }
}
