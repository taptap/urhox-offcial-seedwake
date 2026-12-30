// UrhoX Engine
// Copyright (c) TapTap.
// SPDX-License-Identifier: MIT
//
// Project copy of the engine shader with one change, marked KEEP THE LIGHT below.
// Four jittered samples left a checkerboard along every edge in slow motion. The
// pass runs after TAA, so nothing smooths it afterwards. Delete this file once the
// engine samples short blurs more densely.

/*
 * Motion Blur Apply (1-direction / full-res / full-screen quad implementation)
 *
 * Reads TAAHistory (a copy of this frame's TAA output) and writes the viewport. The reconstruction filter is based on McGuire et al. 2012,
 * "A Reconstruction Filter for Plausible Motion Blur"; the scatter-as-gather approach follows
 * Jimenez 2014, "Next Generation Post Processing in Call of Duty: Advanced Warfare".
 * Three paths: skip / fast path (uniform gather) / weighted main path (depth-aware scatter-as-gather);
 * center weight = 1 − normalized accumulated weight (no explicit center tap).
 * Pitfall: the depth unit of the soft depth comparison width (meters in this implementation).
 */

#include "varying_quad.def.sc"
#include "urho3d_compatibility.sh"

#ifdef COMPILEVS
    $input a_position
    $output vTexCoord, vScreenPos
#endif
#ifdef COMPILEPS
    $input vTexCoord, vScreenPos
#endif

#include "Common/common.sh"
#include "Common/ShaderResources.sh"
#include "uniforms.sh"
#include "Common/SamplerUtils.sh"
#include "transform.sh"
#include "screen_pos.sh"

void VS()
{
    hmat4 modelMatrix = iModelMatrix;
    hvec3 worldPos = GetWorldPos(modelMatrix);
    gl_Position = GetClipPos(worldPos);
    vTexCoord = GetQuadTexCoord(gl_Position);
    vScreenPos = GetScreenPosPreDiv(gl_Position);
}

#ifdef COMPILEPS

RESOURCE_TEXTURE2D(PASS, Color);            // TAAHistory (this frame's TAA output)
RESOURCE_TEXTURE2D(PASS, VelocityFlatten);  // (lenPx, angle01, linearZ)
RESOURCE_TEXTURE2D(PASS, VelocityTile);     // dilated (Min.xy, Max.xy) in pixels

// x = maxSampleCount (quality tiers 4/8/12/16), y = depthScale (1/soft depth width, in meters, default 100 = 1cm)
// zw = tile texture inv size
uniform hvec4 u_MBApplyParams;

#define MB_MINIMAL_PIXEL_VELOCITY 0.5

hfloat InterleavedGradientNoiseMB(hvec2 pixelPos, hfloat frame)
{
    hvec3 magic = hvec3_init(0.06711056, 0.00583715, 52.9829189);
    hvec2 p = pixelPos + frame * hvec2_init(47.0, 17.0) * 0.695;
    return fract(magic.z * fract(dot(p, magic.xy)));
}

// Sample convolution weight: how far the sample's blur length (converted to sample steps) covers the current offset (1-direction: direction weight is always 1)
hfloat SampleConvolutionWeight(hfloat sampleSpreadLen, hfloat offsetLength, hfloat pixelToSampleScale)
{
    return saturate(pixelToSampleScale * sampleSpreadLen - max(offsetLength - 1.0, 0.0));
}

void PS()
{
    hvec2 uv = vTexCoord;
    hvec2 texel = cGBufferInvSize.xy;
    hvec2 pixelPos = uv / texel;

    hvec4 centerColor = texture2D(u_Color, uv);

    // ---- Tile velocity fetch + ±0.25 tile jitter (without it, 16px blocky seams appear) ----
    hfloat random  = InterleavedGradientNoiseMB(pixelPos, 0.0);
    hfloat random2 = InterleavedGradientNoiseMB(pixelPos, 1.0);
    hvec2 tileJitter = (hvec2_init(random, random2) - 0.5) * 0.5;
    hvec2 tileUV = (pixelPos / 16.0 + tileJitter) * u_MBApplyParams.zw;
    tileUV = clamp(tileUV, vec2_splat(0.0), vec2_splat(1.0));
    hvec4 tileVel = texture2D(u_VelocityTile, tileUV);
    hvec2 minVelPx = tileVel.xy;
    hvec2 maxVelPx = tileVel.zw;

    hfloat maxLen = length(maxVelPx);

    // Skip: no perceptible motion, output unchanged
    BRANCH
    if (maxLen < MB_MINIMAL_PIXEL_VELOCITY)
    {
        gl_FragColor = centerColor;
        return;
    }

    // Sample count: clamp(4*ceil(len/4), 4, maxSampleCount) (per pixel, wave scalarization dropped)
    hfloat maxSampleCount = u_MBApplyParams.x;
    // KEEP THE LIGHT: at least 12 samples, was clamp(4.0 * ceil(maxLen / 4.0), 4.0, maxSampleCount)
    hfloat sampleCountF = clamp(4.0 * ceil(maxLen / 2.0), 12.0, maxSampleCount);
    int sampleCount = int(sampleCountF);
    hfloat invSampleCount = 1.0 / sampleCountF;

    hvec2 searchVector = maxVelPx * texel;   // pixels → color UV

    // Fast path: near-uniform motion within the tile → unweighted uniform gather, center color weight is 0
    hfloat minLenSqr = dot(minVelPx, minVelPx);
    BRANCH
    if (minLenSqr > 0.4 * maxLen * maxLen)
    {
        hvec4 colorAccum = vec4_splat(0.0);
        LOOP
        for (int i = 0; i < sampleCount; i += 2)
        {
            hvec2 offsetLength = hfloat_init(i / 2) + 0.5 + hvec2_init(random - 0.5, 0.5 - random);
            hvec2 offsetFraction = offsetLength * (2.0 * invSampleCount);
            hvec2 uv0 = clamp(uv + offsetFraction.x * searchVector, vec2_splat(0.0), vec2_splat(1.0));
            hvec2 uv1 = clamp(uv - offsetFraction.y * searchVector, vec2_splat(0.0), vec2_splat(1.0));
            colorAccum += texture2D(u_Color, uv0);
            colorAccum += texture2D(u_Color, uv1);
        }
        gl_FragColor = colorAccum * invSampleCount;
        return;
    }

    // ---- Weighted main path (scatter-as-gather) ----
    hfloat totalSteps = sampleCountF * 0.5;
    hfloat pixelToSampleScale = totalSteps / max(maxLen, 0.001);
    hfloat depthScale = u_MBApplyParams.y;

    hvec3 centerVD = texture2D(u_VelocityFlatten, uv).xyz;
    hfloat centerDepth = centerVD.z;
    hfloat centerSpreadLen = centerVD.x;

    hvec4 colorAccum = vec4_splat(0.0);
    hfloat weightAccum = 0.0;

    LOOP
    for (int stepId = 0; stepId < int(totalSteps); stepId++)
    {
        hvec2 offsetLength = hfloat_init(stepId) + 0.5 + hvec2_init(random - 0.5, 0.5 - random);
        hvec2 offsetFraction = offsetLength / totalSteps;
        hfloat weightOffsetLength = hfloat_init(stepId) + 0.5;

        hvec2 sUV0 = clamp(uv + offsetFraction.x * searchVector, vec2_splat(0.0), vec2_splat(1.0));
        hvec2 sUV1 = clamp(uv - offsetFraction.y * searchVector, vec2_splat(0.0), vec2_splat(1.0));

        hvec3 vd0 = texture2D(u_VelocityFlatten, sUV0).xyz;
        hvec3 vd1 = texture2D(u_VelocityFlatten, sUV1).xyz;
        hvec4 c0 = texture2D(u_Color, sUV0);
        hvec4 c1 = texture2D(u_Color, sUV1);

        // Soft depth comparison: smoothly select between the center/sample convolution weights depending on whether the sample is in front of or behind the center
        hfloat centerW0 = saturate(0.5 + depthScale * (vd0.z - centerDepth));
        hfloat sampleW0 = 1.0 - centerW0;
        hfloat w0 = centerW0 * SampleConvolutionWeight(centerSpreadLen, weightOffsetLength, pixelToSampleScale)
                  + sampleW0 * SampleConvolutionWeight(vd0.x, weightOffsetLength, pixelToSampleScale);

        hfloat centerW1 = saturate(0.5 + depthScale * (vd1.z - centerDepth));
        hfloat sampleW1 = 1.0 - centerW1;
        hfloat w1 = centerW1 * SampleConvolutionWeight(centerSpreadLen, weightOffsetLength, pixelToSampleScale)
                  + sampleW1 * SampleConvolutionWeight(vd1.x, weightOffsetLength, pixelToSampleScale);

        // Paired mirrored hole-filling: mA = sample 0 is farther than sample 1, mB = sample 0 has lower velocity.
        // When one side's sample is farther and slower (background), it reuses the other side's (foreground) weight, filling in the background revealed behind the blurred foreground;
        // otherwise each uses its own weight. Truth table (mA,mB)→(w0m,w1m):
        // FF→(w0,w0) TF→(w0,w1) FT→(w0,w1) TT→(w1,w1); the two lines below match it for every combination.
        // No depth polarity flip needed: flatten stores linear view depth linearZ (larger = farther), independent of Reverse-Z
        bool mA = vd0.z > vd1.z;
        bool mB = vd0.x < vd1.x;
        hfloat w0m = (mA && mB) ? w1 : w0;
        hfloat w1m = (mA || mB) ? w1 : w0m;

        colorAccum += w0m * c0 + w1m * c1;
        weightAccum += w0m + w1m;
    }

    colorAccum *= invSampleCount;
    weightAccum *= invSampleCount;

    // Center weight = weight deficit (1 − normalized accumulated weight)
    hfloat fullResBlend = saturate(1.0 - weightAccum);
    gl_FragColor = centerColor * fullResBlend + colorAccum;
}

#endif
