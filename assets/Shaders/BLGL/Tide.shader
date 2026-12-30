// Archipelago / FFT domain. Adapted from the project-supplied engine water example 32.
shader_type spatial;
render_mode shading_model_water, diffuse_lambert_wrap, cull_disabled, world_vertex_coords;
#define OCEAN_CREST_SSS
#define OCEAN_FOAM_BUBBLES
#define OCEAN_FOAM_FORWARD_SCATTER
// Analytical caustics, written to WATER_COLOR_SCALE. Comment the line out to compare without them.
#define OCEAN_CAUSTICS
// Filter subpixel caustic peaks on both rendering paths. Comment out for an A/B comparison with the point-source area ratio.
#define OCEAN_CAUSTICS_FILTERED

// Direct3D 11 gives both stages 16 texture locations in total. The engine's lit water takes up to 12 of them (clustered
// lights with shadows, shadow map, scene color and depth, FFT waves, the environment seen from below), so this file
// declares four.
//
// While sea_active is 0 this is Textures/Water/DetailNormal.ktx: RG detail normal XY, B foam lace density, A the normal
// XY variance that each mip averages out (stored halved). SunsetSea.lua replaces it with its foam tile when the
// spectral ocean starts. The two never coexist. Linear data: no color hint.
uniform sampler2D sea_tile : filter_linear_mipmap, repeat_enable;
// Two slices of the same tile stand in for the volume noise of the searchlight, with the mean and spread of Westerly.dds.
#define SURVEY_HAZE_PROVIDED
vec2 survey_haze(vec3 p) {
    float crown=textureLod(sea_tile,p.xz*1.7+p.y*vec2(.61,.37),1.).b;
    float plume=textureLod(sea_tile,p.zy*1.1+p.x*vec2(.43,.71)+.37,1.).b;
    return vec2(.539,.459)+(vec2(crown,plume)-.5)*vec2(1.25,1.45);
}
#include "SurveyBeam.shaderinc"
uniform vec4 survey_lamp=vec4(0.);
uniform vec3 survey_axis=vec3(0.,0.,1.);
uniform vec3 survey_right=vec3(1.,0.,0.);

uniform vec4 foam_color : source_color = vec4(0.88, 0.93, 0.93, 1.0);
// Water medium coefficients per meter. Clear, strongly scattering water shows the bright seabed and hides the
// wave relief; a darker medium leaves the reflections, where the waves show, in front.
uniform vec3 absorption = vec3(0.37, 0.098, 0.070);
uniform vec3 scattering = vec3(0.008, 0.036, 0.047);
uniform float roughness_base : hint_range(0.0, 1.0, 0.01) = 0.045;
uniform float detail_strength : hint_range(0.0, 2.0, 0.01) = 0.6;
// Whitecaps (FFT surfaces): each band's compression where trailing foam starts, and the Jacobian below which
// actively breaking crests foam, both at a wind speed of 8 m/s.
uniform float whitecap_threshold : hint_range(0.0, 1.0, 0.01) = 0.4;
uniform float breaking_jacobian : hint_range(-1.0, 1.0, 0.01) = 0.6;
// Water thickness along the view, in meters, over which the shore foam fades out.
uniform float shore_foam_depth : hint_range(0.05, 4.0, 0.05) = 1.25;
// Set from Lua every frame: WaterWorld:GetTime() (TIME restarts every 20 s), the direction the wind blows toward in
// world XZ and its speed in m/s, and the sun (direction toward it, linear color times brightness).
uniform float scroll_time = 0.0;
// Metres on the rest plane: impact XZ, then the radius of the hydraulic jump.
uniform vec3 basin_a = vec3(0.0);
uniform vec3 basin_b = vec3(0.0);
uniform vec3 basin_c = vec3(0.0);
uniform vec3 entry = vec3(0.,0.,-10.);
uniform vec2 wind_direction = vec2(0.0, 1.0);
uniform float wind_speed = 8.0;
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_color = vec3(1.0);
// Light through thin crests and under-surface bubbles.
uniform vec3 sss_color : source_color = vec3(0.13, 0.62, 0.52);
uniform float sss_strength : hint_range(0.0, 4.0, 0.01) = 1.0;
// Height above the rest level, in meters, where crests transmit the most light.
uniform float crest_height : hint_range(0.05, 4.0, 0.05) = 0.8;
// Scale the background light under the waves. Caustics run
// while caustics_enabled is above 0.5, so they can be compared at run time.
uniform float caustics_brightness : hint_range(0.0, 4.0, 0.01) = 1.0;
uniform float caustics_enabled = 1.0;
// Fade of the vertex waves towards the mesh edge: (center X, center Z, distance where the fade starts, distance where
// the waves are flat), distances along the larger of the X and Z offsets. The default keeps the waves everywhere.
uniform vec4 wave_fade = vec4(0.0, 0.0, 150.0, 235.0);

// Undisplaced world position on the rest plane: the wave functions take it, in vertex() and per pixel.
varying vec3 rest_position;

vec2 detail_hash(vec2 p) {
    return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

// Detail normal XY and its averaged-out variance, sampled on a triangle grid with a random rotation and offset per
// vertex so the map does not tile visibly (Heitz and Neyret 2018 style). Normals rotate back to world axes.
// Each tap passes the gradients of the continuous uv, rotated like its coordinates: neighbouring pixels on two sides
// of a grid edge sample with different rotations, and implicit derivatives would pick the coarsest mip there, a
// dotted line of averaged-out variance along every triangle edge.
vec3 detail_stochastic(vec2 uv) {
    vec2 uv_dx = dFdx(uv);
    vec2 uv_dy = dFdy(uv);
    vec2 skewed = vec2(uv.x - 0.57735 * uv.y, 1.15470 * uv.y) * 0.6;
    vec2 base = floor(skewed);
    vec2 f = fract(skewed);
    float z = 1.0 - f.x - f.y;
    vec3 weights = z > 0.0 ? vec3(z, f.y, f.x) : vec3(-z, 1.0 - f.y, 1.0 - f.x);
    vec2 v0 = z > 0.0 ? base : base + vec2(1.0, 1.0);
    vec2 v1 = z > 0.0 ? base + vec2(0.0, 1.0) : base + vec2(1.0, 0.0);
    vec2 v2 = z > 0.0 ? base + vec2(1.0, 0.0) : base + vec2(0.0, 1.0);
    vec3 result = vec3(0.0);
    for (int i = 0; i < 3; i++) {
        vec2 corner = i == 0 ? v0 : (i == 1 ? v1 : v2);
        float w = i == 0 ? weights.x : (i == 1 ? weights.y : weights.z);
        vec2 h = detail_hash(corner);
        float angle = h.x * 6.2831853;
        float c = cos(angle);
        float s = sin(angle);
        vec4 texel = textureGrad(sea_tile, vec2(uv.x * c - uv.y * s, uv.x * s + uv.y * c) + h.y * 7.13,
                                 vec2(uv_dx.x * c - uv_dx.y * s, uv_dx.x * s + uv_dx.y * c),
                                 vec2(uv_dy.x * c - uv_dy.y * s, uv_dy.x * s + uv_dy.y * c));
        vec2 n = texel.xy * 2.0 - 1.0;
        result.xy += vec2(n.x * c + n.y * s, -n.x * s + n.y * c) * w;
        result.z += texel.a * 2.0 * w * w;
    }
    return result;
}

// Toksvig normal variance widens the GGX lobe.
// For small slopes the Toksvig variance is half the summed slope variance.
float composite_roughness(float roughness, float slope_variance) {
    float variance = 0.5 * slope_variance - 0.00004;
    if (variance <= 0.0)
        return roughness;
    float a = roughness * roughness;
    float a2 = a * a;
    float b = 2.0 * variance * (a2 - 1.0);
    return pow((b - a2) / (b - 1.0), 0.25);
}

#ifdef OCEAN_CAUSTICS
// Analytical caustics in meters with Y up: project the seabed point up to the surface along the approximately
// refracted sun direction. Wave normals bend a small square of light; the ratio of its original area to its
// projected seabed area gives the light gain.
float water_caustics(vec3 seabed, float rest_height) {
#ifdef OCEAN_CAUSTICS_FILTERED
    // Evaluate screen derivatives before the depth branch, including quads crossing the shore.
    vec2 pixel_x = dFdx(seabed.xz);
    vec2 pixel_y = dFdy(seabed.xz);
#endif
    float depth = rest_height - seabed.y;
    if (depth <= 0.0)
        return 1.0;
    // "Approximate refracted sun direction" with Light Parallax 1.
    vec2 refracted = sun_direction.xz / mix(1.0, sun_direction.y, 0.4);
    vec2 surface = seabed.xz + refracted * depth;
    vec2 center = surface + water_wave_normal(vec3(surface.x, rest_height, surface.y)).xz * (depth * 2.0);
    // Water Depth Caustics Spread 0.1, Caustics Finite Offset 8 cm, Caustics Water Depth Bias 64 cm.
    float offset = depth * 0.1 + 0.08;
    vec2 n0 = water_wave_normal(vec3(center.x, rest_height, center.y)).xz;
    vec2 nx = water_wave_normal(vec3(center.x + offset, rest_height, center.y)).xz;
    vec2 nz = water_wave_normal(vec3(center.x, rest_height, center.y + offset)).xz;
    float throw_distance = -(2.0 * depth + 0.64);
    vec2 edge_x = vec2(offset, 0.0) + throw_distance * (nx - n0);
    vec2 edge_z = vec2(0.0, offset) + throw_distance * (nz - n0);
#ifdef OCEAN_CAUSTICS_FILTERED
    // FFT normals can collapse the projected patch below a pixel. The point-source area ratio then produces
    // isolated HDR spikes. Approximate a finite beam and pixel footprint by adding their isotropic variance to
    // the patch covariance before taking its area; this is sample filtering, not part of the point-source model.
    // A 0.53 degree solar disc has radius 0.00465 radians. Its per-axis variance is r^2/4; the square patch's is 1/12.
    float sun_radius = depth * 0.00465;
    float spread = 0.5 * (dot(pixel_x, pixel_x) + dot(pixel_y, pixel_y)) + 3.0 * sun_radius * sun_radius;
    float area = edge_x.x * edge_z.y - edge_x.y * edge_z.x;
    float filtered_area = sqrt(area * area + spread * (dot(edge_x, edge_x) + dot(edge_z, edge_z)) + spread * spread);
    // Normalize the unbent patch with the same footprint so a flat surface retains unit gain.
    // Retain the minimum focus area (0.0005 cm^2) as the numerical floor, in square meters.
    float ratio = (offset * offset + spread) / max(filtered_area, 0.0005 * 0.0001);
#else
    // Point-source area ratio; minimum focus area 0.0005 cm^2, in square meters.
    float ratio = offset * offset / max(abs(edge_x.x * edge_z.y - edge_x.y * edge_z.x), 0.0005 * 0.0001);
#endif
    return mix(1.0, ratio, 0.5) * caustics_brightness;
}
#endif

// The visual wake is an authored material input, independent of the engine wave/velocity/query field.
#include "Water/WaterWake.shaderinc"
// Three 512 px tiles side by side: the 59 m wave band, the 8.7 m band, and the patch of water around the boats.
// Every read names its mip, so the tiles can share one sampler.
uniform sampler2D sea_lift : filter_linear_mipmap, repeat_enable;
// RGB = surface froth, entrained air, breakers. A = displacement in metres.
uniform vec4 packet_grid=vec4(0.);
vec4 packet_sample(vec2 pos) {
    vec2 uv=(pos-packet_grid.xy)*packet_grid.z;
    if(packet_grid.w<=0. || any(lessThan(uv,vec2(.002))) || any(greaterThan(uv,vec2(.998)))) return vec4(0.);
    return textureLod(sea_lift,vec2((2.+uv.x)/3.,uv.y),0.)*packet_grid.w;
}
// A periodic wave band. The sampler wraps V. In U, stop half a texel of the coarser mip short of the next tile.
vec3 wave_band(float tile,vec2 uv,float lod) {
    lod=min(lod,9.);
    float edge=exp2(ceil(lod))*.5/512.;
    return textureLod(sea_lift,vec2((tile+clamp(fract(uv.x),edge,1.-edge))/3.,uv.y),lod).xyz;
}
uniform int wake_count = 0;
uniform vec4 wake_bounds = vec4(0.0);
uniform vec4 wake_segments[96]; // Three vec4 values per segment; matches WaterWake.lua's upload budget.

vec4 wake_field(vec2 world) {
    vec4 field = vec4(0.0);
    if (wake_count <= 0 || any(lessThan(world, wake_bounds.xy)) || any(greaterThan(world, wake_bounds.zw)))
        return field;
    for (int i = 0; i < min(wake_count, 32); ++i) {
        vec4 tail=wake_segments[i*3];
        vec4 head=wake_segments[i*3+1];
        vec2 center=.5*(tail.xy+head.xy);
        vec2 limit=abs(head.xy-tail.xy)*.5+vec2(9.);
        if(all(lessThan(abs(world-center),limit))) {
            field += WaterWakeSegment(world, tail, head, wake_segments[i*3+2].x);
        }
    }
    field.z = field.z / (1.0 + field.z);
    return field;
}

// Spectral ocean from Pirate-Ship-Sunset. The six non-periodic swells displace
// the mesh directly. A/B and the foam tile are in fixed world coordinates.
uniform float sea_active=0.;
uniform sampler2D sea_slopes : filter_linear_mipmap, repeat_enable;
uniform sampler2D sea_ripples : filter_linear_mipmap, repeat_enable;
uniform vec4 mooring_a=vec4(0.);
uniform vec4 mooring_b=vec4(0.);
uniform vec4 mooring_c=vec4(0.);
varying vec3 swell_slope;

void swell_band(vec2 p,float wavelength,float amp,float angle,float phase,inout vec3 D,inout vec2 S) {
    float k=6.28318530718/wavelength;
    vec2 axis=vec2(cos(angle+2.49809154),sin(angle+2.49809154));
    float ph=k*dot(p,axis)+phase-scroll_time*sqrt(9.81*k);
    float sn=amp*sin(ph);
    D.y+=amp*cos(ph);
    D.xz-=axis*.85*sn;
    S-=axis*k*sn;
}
float offshore(vec2 p,vec4 hull) {
    float scale=length(hull.zw);
    if(scale<.1) return 1.;
    vec2 axis=hull.zw/scale;
    vec2 rel=p-hull.xy;
    float station=clamp(dot(rel,axis),-5.5*scale,5.7*scale);
    float d=length(rel-axis*station)-2.78*scale;
    return smoothstep(0.,10.,d);
}
// The tunnel ends in a pool inside the mountain. The swell of the strait does not reach it. Swell.lua has the same
// function for everything that swims or floats.
float sheltered(vec2 p) {
    float inside=smoothstep(116.,132.,p.y)*(1.-smoothstep(196.,204.,p.y))*(1.-smoothstep(20.,28.,abs(p.x+26.)));
    return 1.-.88*inside;
}
vec3 sea_position(vec2 p,vec3 fft,vec3 eye,out vec3 slopes) {
    vec3 D=vec3(0.);
    vec2 S=vec2(0.);
    swell_band(p,61.,.52,0.,0.,D,S);
    swell_band(p,44.,.46,.34,2.39,D,S);
    swell_band(p,35.,.30,-.42,4.78,D,S);
    swell_band(p,27.5,.22,.75,7.17,D,S);
    swell_band(p,74.,.40,-1.05,9.56,D,S);
    swell_band(p,21.,.15,-.20,11.95,D,S);
    float dist=distance(p,eye.xz);
    float footprint=max(dist*.012,abs(eye.y)*.011);
    float lodA=max(0.,log2(max(footprint*512./59.,.01)));
    float lodB=max(0.,log2(max(footprint*512./8.7,.01)));
    D+=wave_band(0.,p/59.,lodA);
    D+=wave_band(1.,p/8.7,lodB)*(1.-smoothstep(25.,110.,dist));
    // Preserve the native physical plane at immersed objects, the diver and
    // waterline. Wind-driven FFT also carries more of the storm displacement.
    float openSea=min(offshore(p,mooring_a),min(offshore(p,mooring_b),offshore(p,mooring_c)));
    openSea*=mix(smoothstep(6.,23.,dist),1.,smoothstep(1.,7.,eye.y));
    openSea*=1.-.61*smoothstep(8.,15.3,wind_speed);
    slopes=vec3(S,openSea);
    return mix(fft,D,openSea);
}

void vertex() {
    swell_slope=vec3(0.);
    rest_position = VERTEX;
#ifndef OCEAN_FAR_MESH
    // Fade vertex waves at the mesh edge to meet the far mesh at the rest level without a step.
    vec2 from_center = abs(rest_position.xz - wave_fade.xy);
    float edge_fade = 1.0 - smoothstep(wave_fade.z, wave_fade.w, max(from_center.x, from_center.y));
    vec3 displacement=water_wave_offset(rest_position);
    if(sea_active>.5) {
        vec3 open_wave=sea_position(rest_position.xz,displacement,CAMERA_POSITION_WORLD,swell_slope);
        float coast=1.;
        vec2 p=rest_position.xz;
        if(wake_count>0 && all(greaterThan(p,wake_bounds.xy)) && all(lessThan(p,wake_bounds.zw))) {
            // Fade each swimmer/debris contact separately. A distant shard
            // must not switch a rectangle of sea between the two spectra.
            for(int i=0;i<min(wake_count,32);i++) {
                vec3 head=wake_segments[i*3+1].xyz;
                float weight=1.-smoothstep(1.32,2.36,head.z);
                coast=min(coast,mix(1.,smoothstep(2.1,8.,distance(p,head.xy)),weight));
            }
        }
        displacement=mix(displacement,open_wave,coast);
        swell_slope.z*=coast;
    }
    float still=sheltered(rest_position.xz);
    swell_slope.xy*=still;
    VERTEX+=displacement*(edge_fade*still);
    VERTEX.y+=packet_sample(VERTEX.xz).a*edge_fade;
#endif
    // NORMAL keeps the flat mesh normal: refraction offsets by its difference to the pixel normal.
}

float impact_foam(vec2 world, vec3 basin, float t, float lace) {
    vec2 offset=world-basin.xy;
    float d2=dot(offset,offset);
    if(basin.z<.01 || d2>basin.z*basin.z*5.29) return 0.;
    float d=sqrt(d2)+(lace-.43)*1.19;
    float r=d/basin.z;
    float ring=sin(d*2.34-t*3.96+lace*.65);
    float swell=smoothstep(.414,1.,ring);
    float foam=1.-smoothstep(.319,1.24,r);
    float trails=swell*smoothstep(.632,1.23,r)*(1.-smoothstep(1.04,2.11,r));
    return clamp(foam*(.733+.71*lace)+trails*(.036+.66*lace),.0,1.);
}

// Schlick's phase function, the one the engine lights the water body with, times 4 pi.
float body_phase(float g,float along) {
    float k=1.55*g-.55*g*g*g;
    float d=1.+k*along;
    return (1.-k*k)/(d*d);
}
// The g for which that function has the given value in this one direction. Of the two solutions this takes the one
// without a peak towards the sun.
float body_phase_g(float value,float along) {
    float root=sqrt(max(0.,1.-value*(1.-along*along)));
    float k=((along<0. ? -root : root)-value*along)/(1.+value*along*along);
    float g=k*(.645+k*k*(.11+.07*k*k));
    return g-(1.55*g-.55*g*g*g-k)/(1.55-1.65*g*g);
}
// The share of an even sky that rough water reflects. Fitted to GGX with a reflectance of 0.02, to within 0.06.
float mirror_share(float rough,float facing) {
    float grazing=.84-rough*(2.39-1.88*rough);
    return .02+grazing*exp2(-facing*(2.71-2.77*rough+10.95*facing));
}

void fragment() {
    float t = scroll_time;
    vec2 world_xz = rest_position.xz;

    float footprint=max(length(dFdx(world_xz)),length(dFdy(world_xz)));
    float dist=length(VERTEX-CAMERA_POSITION_WORLD);
    float still=sheltered(world_xz);
    float storm=smoothstep(8.,15.,wind_speed);
    vec3 wave_normal=water_wave_normal(rest_position);
    wave_normal=normalize(wave_normal*vec3(still,1.,still));
    vec2 detail=vec2(0.);
    float detail_variance=0.,cap=0.,gust=0.;
    vec4 t1=vec4(0.),t2=vec4(0.),t3=vec4(0.);
    vec2 coarse=vec2(0.);
    if(sea_active>.5) {
        vec4 a=texture(sea_slopes,world_xz/59.);
        vec4 b=texture(sea_ripples,world_xz/8.7);
        vec4 b2=texture(sea_ripples,world_xz*(3./8.7)+vec2(.31,.17));
        gust=(texture(sea_tile,world_xz/64.+vec2(t*.006,.13)).b-.5)*1.1;
        float lull=clamp(.95+gust*.8,.45,1.4);
        float fadeB=1.-smoothstep(60.,420.,dist);
        vec2 slope=swell_slope.xy+a.xy+(b.xy*.95+b2.xy*.45)*lull*mix(.35,1.,fadeB);
        vec2 physical=-wave_normal.xz/max(.32,wave_normal.y);
        slope+=physical*(1.-swell_slope.z)*.68;
        slope*=mix(.32,1.,still);
        wave_normal=normalize(vec3(-slope.x,1.,-slope.y));
        float variance=max(a.z-dot(a.xy,a.xy),0.)+max(b.z-dot(b.xy,b.xy),0.)*lull*lull
                      +max(b2.z-dot(b2.xy,b2.xy),0.)*.2;
        detail_variance=variance;
        float swJ=smoothstep(.08,.30,length(swell_slope.xy))*smoothstep(0.,1.4,VERTEX.y-rest_position.y);
        cap=clamp(a.w*(.50+1.25*swJ)*smoothstep(-.25,.30,gust+.22)*1.15,0.,1.);
        cap*=mix(1.,.55,smoothstep(120.,700.,dist))*still;
        t1=texture(sea_tile,world_xz/8.+slope*.06);
        t2=texture(sea_tile,world_xz/3.2+vec2(.37,.11)-slope*.05);
        t3=texture(sea_tile,world_xz+slope*.03+vec2(.2,.7));
    } else {
        vec3 fine=detail_stochastic(world_xz*.34+wind_direction*t*.048);
        vec4 broad=texture(sea_tile,world_xz*.071+wind_direction*t*.02);
        coarse=broad.xy*2.-1.;
        detail=(fine.xy*.6+coarse*.55)*detail_strength;
        detail_variance=(fine.z*.36+broad.a*.605)*detail_strength*detail_strength;
    }

    // SCENE_DEPTH_WITHOUT_WATER is the view depth of the scene behind this pixel; the difference to the surface is
    // the water thickness along the view. Negative thickness is a foreground silhouette, never shoreline.
    float thickness = SCENE_DEPTH_WITHOUT_WATER - (VIEW_MATRIX * vec4(VERTEX, 1.0)).z;
    float not_foreground = step(0.0, thickness);
    float shore = 1.0 - smoothstep(0.0, shore_foam_depth, thickness);

    // Whitecap coverage: crests folding now and the whitecap memory they leave behind. Linear waves steepen only
    // slowly with the wind, while the observed whitecap cover grows about as U^3.4 (Monahan and O'Muircheartaigh
    // 1980): both onsets move with the wind speed from their values at 8 m/s.
    float wind_bias = clamp((wind_speed - 8.0) * 0.022, -0.12, 0.25);
    float trailing = water_wave_foam(rest_position, whitecap_threshold - wind_bias, 2.5);
    float breaking = clamp((breaking_jacobian + wind_bias - water_wave_jacobian(rest_position)) * 3.0, 0.0, 1.0);
    // Combine current breaking with the weighted per-band memory before clamping, as in water-test.
    float cover = clamp(breaking + trailing * 0.6, 0.0, 1.0);
    // Foam lace: a fixed layer plus a layer in wind axes whose older foam stretches into streaks downwind.
    float wind_lace,bubbles,lace;
    if(sea_active>.5) {
        lace=t1.r*.46+t2.r*.40+t3.r*.14;
        bubbles=(t2.g+t3.g)*.5;
        wind_lace=t1.b;
    } else {
        vec2 wind_xz=vec2(dot(world_xz,wind_direction),dot(world_xz,vec2(-wind_direction.y,wind_direction.x)));
        float streak=1.+clamp(trailing*.8,0.,1.)*2.2;
        vec2 wind_uv=(wind_xz-vec2(t*.19,0.))/vec2(37.,18.)+vec2(.31,.77);
        wind_uv+=coarse*vec2(.016*streak,.037);
        wind_lace=texture(sea_tile,wind_uv).b;
        bubbles=texture(sea_tile,world_xz*.46+coarse*.047+vec2(.05,.03)*t).b;
        lace=texture(sea_tile,world_xz/7.+detail*.041).b*.43+wind_lace*.41+bubbles*.16;
    }
    // water-test maps coverage through the lace density, including the solid coverage term. Only the onset
    // fades smoothly; the clamped density directly gives opacity, without an extra transparency multiplier.
    float density = (lace - (1.0 - cover)) * 2.5 + cover * cover * 0.6;
    float whitecap = clamp(density, 0.0, 1.0) * smoothstep(0.0, 0.05, cover) * still;
    float wash=shore+.11*sin(13.*shore-2.76*t+wind_lace*7.3);
    float fringe=exp(-abs(wash-.43)*14.)*smoothstep(.28,.78,bubbles);
    float shore_foam=shore*smoothstep(.23,.72,lace+wash*.34)*.86+.21*fringe;
    // Fraction of the light the foam layer intercepts.
    vec4 wake = wake_field(VERTEX.xz);
    float wake_foam=wake.z*smoothstep(.094,.73,lace+.21*bubbles);
    vec4 pack=packet_sample(VERTEX.xz);
    if(packet_grid.w>0. && dot(abs(pack),vec4(1.))>.001) {
        vec2 e=vec2(.21875,0.);
        vec2 slope=vec2(packet_sample(VERTEX.xz-e).a-packet_sample(VERTEX.xz+e).a,
                        packet_sample(VERTEX.xz-e.yx).a-packet_sample(VERTEX.xz+e.yx).a)/.4375;
        wake.xy+=slope*(1.-smoothstep(.15,.54,footprint));
        if(sea_active<.5) {
            float broken=clamp(pack.r*1.35+pack.b*.43,0.,1.);
            float net=smoothstep(.32,.77,.65*lace+.51*bubbles+.34*broken);
            wake_foam=max(wake_foam,broken*(.086+.914*net));
        }
        wake.w+=pack.g*.31;
    }
    // One lace threshold for the two histories. Foam and submerged air
    // remain separate. Analytical swimmer and impact rings are composited below.
    if(sea_active>.5) {
        float collar=smoothstep(.035,.29,pack.a);
        float dens=clamp(pack.r*.76+cap*.82+collar*(.14+.29*t1.b+.09*pack.b)+pack.g*.13,0.,1.25);
        dens*=mix(1.,.68+.39*t2.b,clamp(pack.b,0.,1.));
        float th=1.02-dens*.98, width=.16+.10*dens;
        float froth=smoothstep(th-width*.35,th+width,lace)*smoothstep(.02,.16,dens);
        float solid=smoothstep(.86,1.32,dens+pack.b*.32)*(.30+.70*smoothstep(.15,.75,t2.r*.6+t1.r*.4));
        froth=max(froth,solid)*mix(1.,.86,bubbles*.6*(1.-solid));
        froth*=mix(.65,1.,smoothstep(.24,.61,lace+.1*solid));
        float film=smoothstep(.05,.6,dens)*.16*t1.b;
        whitecap=max(whitecap*storm,max(froth,film));
        breaking=max(cap,breaking*storm);
    }
    // Light the entry ring on the moving wave itself. A flat decal floats in troughs.
    float elapsed=t-entry.z;
    if(elapsed>=0. && elapsed<2.31){
        vec2 delta=VERTEX.xz-entry.xy;
        float r=length(delta);
        float front=r-.39-2.82*elapsed-.32*(lace-.5);
        float wave=exp(-abs(front)*6.2)+.38*exp(-abs(front+.54)*11.);
        float churn=(1.-smoothstep(.38,1.76,r))*(1.-smoothstep(.24,1.56,elapsed));
        float life=1.-smoothstep(.17,2.31,elapsed);
        wake_foam=max(wake_foam,clamp((churn+wave)*life*(.32+lace*1.27),0.,1.));
        wake.xy+=delta/max(.01,r)*(.41*wave*life*sin(front*12.));
    }
    float jump=max(impact_foam(world_xz,basin_a,t,lace),max(impact_foam(world_xz,basin_b,t,lace),impact_foam(world_xz,basin_c,t,lace)));
    // Foreground hulls also have a shallow depth difference. Exclude their
    // immediate contacts from the coastline pass, including at anchor.
    float hull_zone=min(offshore(VERTEX.xz,mooring_a),min(offshore(VERTEX.xz,mooring_b),offshore(VERTEX.xz,mooring_c)));
    shore_foam*=mix(.13,1.,smoothstep(0.,.19,hull_zone));
    float foam = max(max(whitecap, shore_foam), max(jump, wake_foam)) * not_foreground;
    // Foam damps the detail ripples but follows the wave slope, keeping its lighting attached to the crest.
    vec3 normal = normalize(wave_normal + vec3(detail.x, 0.0, detail.y) * (wave_normal.y * (1.0 - foam)) + vec3(wake.x, 0.0, wake.y) * wave_normal.y);

    vec3 tint=foam_color.rgb*mix(vec3(.62,.81,.86),vec3(1.),smoothstep(.19,.69,bubbles+.24*breaking));
    if(sea_active>.5) {
        // Map source GGX alpha-squared to deferred roughness. The lighting
        // pass supplies the sun, shadows, reflection captures and lanterns.
        float gloss=pow(clamp(detail_variance*1.1+.00035,.00035,.05),.25);
        ROUGHNESS=mix(gloss,.55,clamp(foam+wake.w*.39,0.,1.));
        float l0=t2.r*.55+t1.r*.45;
        float relief=(1.-smoothstep(25.,140.,dist))*foam;
        vec2 v=dFdx(world_xz),w=dFdy(world_xz);
        float area=v.x*w.y-w.x*v.y;
        vec2 grad=(vec2(w.y,-w.x)*dFdx(l0)+vec2(-v.y,v.x)*dFdy(l0))*sign(area)/max(.0018,abs(area));
        normal=normalize(normal-vec3(grad.x,0.,grad.y)*.062*relief);
        tint*=mix(.74,1.06,smoothstep(.19,.79,l0+.17*foam));
    } else {
        float variance=water_wave_slope_variance(rest_position)+detail_variance;
        ROUGHNESS=composite_roughness(clamp(mix(roughness_base,.55,foam)+wake.w*.25,0.,1.),variance);
    }
    NORMAL=normal;
    ALBEDO=tint;
    SPECULAR = 0.25; // F0 0.02: water, IOR 1.33
    // Opacity of the foam layer; 0 keeps the medium transmission and scattering.
    ALPHA = foam;
    // In a storm the clouds take the sun. Without this its glitter lies white on the sea under a black sky. Occlusion
    // leaves the reflection of the sky alone, and the foam keeps all of its light.
    AO=mix(1.-.7*storm,1.,foam);
    AO_LIGHT_AFFECT=1.;
    WATER_ABSORPTION = absorption;
    WATER_SCATTERING = scattering+vec3(.009,.043,.034)*pack.g;
    float height=VERTEX.y-rest_position.y;
    float high=smoothstep(-.4,2.2,height);
    float air=clamp(pack.g*.9+pack.r*.25+cap*.35,0.,1.);
    if(sea_active>.5) {
        vec3 deep=mix(vec3(.0035,.015,.036),vec3(.006,.030,.052),high);
        vec3 body=deep+vec3(.018,.175,.165)*(.10+.22*high);
        // Rain and stirred up silt grey the blue.
        body*=mix(vec3(1.),vec3(2.1,1.08,.68),storm);
        WATER_SCATTERING=mix(body*.52,vec3(.055,.235,.235),air*.7);
        WATER_ABSORPTION=vec3(.372,.147,.078);
    }
    WATER_PHASE_G = 0.3;
#ifdef OCEAN_CAUSTICS
    if (caustics_enabled > 0.5) {
        // The scene behind the water on this pixel's view ray; the renderer fades the scale out at the shoreline.
        float surface_depth = (VIEW_MATRIX * vec4(VERTEX, 1.0)).z;
        vec3 behind = CAMERA_POSITION_WORLD +
            (VERTEX - CAMERA_POSITION_WORLD) * (SCENE_DEPTH_WITHOUT_WATER / surface_depth);
        WATER_COLOR_SCALE = vec3(mix(1.0, water_caustics(behind, rest_position.y), still));
    }
#endif

    vec3 view = normalize(CAMERA_POSITION_WORLD - VERTEX);
    float transmission = (1.0 - foam) * (1.0 - (0.02 + 0.98 * pow(1.0 - clamp(dot(view, normal), 0.0, 1.0), 5.0)));
    float daylight = smoothstep(-0.02, 0.05, sun_direction.y);
    vec3 emission = vec3(0.0);
    vec3 spread_light = vec3(0.0);
    // The spectral ocean brings its own light through the crests further down.
    if(sea_active<=.5) {
#ifdef OCEAN_CREST_SSS
        // Sunlight through thin crests seen against the sun.
        float crest = clamp((VERTEX.y - rest_position.y) / crest_height, 0.0, 1.0);
        float against_sun = pow(clamp(dot(-view, sun_direction) * 0.5 + 0.5, 0.0, 1.0), 6.0);
        float back_face = clamp(0.6 - 0.6 * dot(normal, sun_direction), 0.0, 1.0);
        emission += sss_color * sun_color * (crest * crest * against_sun * back_face *
            (0.3 + 0.7 * clamp(dot(view, normal), 0.0, 1.0)) * daylight * 0.26);
#endif
#ifdef OCEAN_FOAM_BUBBLES
        // Keep subsurface bubble scattering independent of the surface foam opacity.
        float bubble_trailing = clamp((water_wave_foam(rest_position) - whitecap_threshold + wind_bias) * 2.5, 0.0, 1.0);
        float bubble_cover = clamp(breaking + bubble_trailing * 0.6, 0.0, 1.0);
        emission += sss_color * sun_color * (bubble_cover * 0.08 * daylight / 3.14159265);
#endif
    } else {
        vec3 grazing=normalize(vec3(sun_direction.x,-.12,sun_direction.z));
        float back=pow(max(dot(view,-grazing),0.),3.);
        float face=pow(clamp(.5-.5*dot(sun_direction,normal),0.,1.),2.);
        vec3 scatter=vec3(.040,.27,.255)*back*face*smoothstep(-.3,1.7,height)*1.35;
        scatter+=vec3(.55,.28,.06)*pow(back,3.)*face*smoothstep(.2,2.2,height)*.55;
        emission=(scatter+vec3(.02,.11,.10)*air*.14)*daylight*sun_color*.12;
        // The engine cuts the light inside the water off at the shadow map, so every gap in the dome would lie on the
        // sea as a hard bright bar. Real water passes light sideways. Leave the engine a part of its light and spread
        // the rest evenly, as much as gets through the dome on average. Moonlight, blue where the sun is not, is too
        // weak for bars and keeps all of its play on the waves.
        float along=dot(-sun_direction,refract(-view,dot(view,normal)<0. ? -normal : normal,1./1.33));
        float phase=body_phase(WATER_PHASE_G,along);
        float moon=smoothstep(1.,1.8,sun_color.b/max(sun_color.r,.001));
        float share=mix(1.,.25,still*(1.-moon));
        WATER_PHASE_G=body_phase_g(phase*share,along);
        vec3 extinction=WATER_ABSORPTION+WATER_SCATTERING;
        // Whatever stands in the water would cut its outline out of this light. Fill in all but the shallows.
        float column=max(thickness,5.*smoothstep(0.,2.5,thickness));
        vec3 body=WATER_SCATTERING/extinction*(1.-exp(-max(column,0.)*extinction));
        // sun_color is the light above the air. The engine's own sun has come through it.
        body*=exp(-vec3(.06,.12,.26)/max(sun_direction.y,.12));
        body*=(1.-foam)*(1.-mirror_share(ROUGHNESS,clamp(dot(view,normal),0.,1.)));
        if(FRONT_FACING) spread_light=body*sun_color*(phase*(1.-share)*.25*mix(.15,.2,storm)*daylight);
    }
    // The foam scatters this light itself, so the transmission through the foam does not apply.
    vec3 foam_glow = vec3(0.0);
#ifdef OCEAN_FOAM_FORWARD_SCATTER
    // Single scattering of sunlight in the foam layer, which the diffuse lighting leaves out: bubbles scatter forward
    // (Henyey-Greenstein, g 0.6), so foam seen against the sun glows instead of showing only its shaded side. The
    // diffuse lighting holds the isotropic part. The layer faces up: its bubbles catch the sun around the heap,
    // whatever the slope of the wave under it.
    float cos_scatter = dot(-view, sun_direction);
    float phase = 0.64 / (4.0 * 3.14159265 * pow(1.36 - 1.2 * cos_scatter, 1.5));
    float sun_cos = max(sun_direction.y, 0.0);
    foam_glow = .36*foam_color.rgb * sun_color *
        (foam * max(phase - 0.25 / 3.14159265, 0.0) * sun_cos / (sun_cos + max(view.y, 0.05)) * daylight);
#endif
    float rim_light=pow(clamp(.5-.5*dot(view,sun_direction),0.,1.),3.);
    emission+=vec3(.042,.48,.371)*sun_color*daylight*
        (.008*pack.g+(.059+.41*rim_light)*max(0.,pack.a));
    EMISSION = emission * sss_strength * transmission + spread_light + foam_glow;
    if(CAMERA_POSITION_WORLD.y<0. && survey_lamp.w>0.) {
        float path_m=length(VERTEX-CAMERA_POSITION_WORLD);
        EMISSION+=survey_beam(CAMERA_POSITION_WORLD,-view,path_m,survey_lamp.xyz,survey_axis,survey_right,TIME);
    }
}

// Whether the camera and the pixels on its near plane are below the waves. Without these two entries the engine asks
// the CPU, which then rebuilds the whole wave field in every frame, close to 5 ms. The GPU has it already.
float immersion(vec3 at) {
    // The shape of the surface only matters next to it. Further off, the rest level will do for the whole picture.
    float close=1.-smoothstep(3.,4.5,abs(at.y));
    return close>0. ? water_wave_height(at)*sheltered(at.xz)*close-at.y : -at.y;
}
void occlude_camera() {
    CAMERA_OCCLUSION_VALID=true;
    CAMERA_IMMERSION_DEPTH=immersion(CAMERA_POSITION_WORLD);
}
void waterline() {
    WATERLINE_VALID=true;
    WATERLINE_IMMERSION_DEPTH=immersion(WATERLINE_POSITION_WORLD);
}
