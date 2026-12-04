// Standalone noise/distortion fog fragment shader.
// Designed for a standalone texture or dedicated render-target pass (full [0, 1] UVs),
// never an unclamped sub-region of a packed sprite atlas.

#include "sprite_common.hlsl"

Texture2D noise_texture : register(t1, space2);
SamplerState noise_sampler : register(s1, space2);

cbuffer Fog_Params : register(b0, space3)
{
    float4 tint;    // Offset 0:  RGB fog color, A overall opacity.
    float4 motion;  // Offset 16: XY drift velocity, Z elapsed seconds, W UV distortion amplitude.
    float4 shaping; // Offset 32: X noise tiling scale, Y density boost, Z edge softness, W reserved.
};

float4 main(Fragment_Input input) : SV_Target0
{
    float2 uv = input.uv;
    float tiling = max(shaping.x, 0.001);
    float time = motion.z;

    float2 n_uv1 = uv * tiling + motion.xy * time;
    float2 n_uv2 = uv * (tiling * 1.7) - float2(motion.y, -motion.x) * (time * 0.65);

    float4 n1 = noise_texture.Sample(noise_sampler, n_uv1);
    float4 n2 = noise_texture.Sample(noise_sampler, n_uv2);

    float2 warp = (float2(n1.r, n2.g) * 2.0 - 1.0) * motion.w;
    float2 base_uv = saturate(uv + warp);
    float4 base_sample = sample_primary(base_uv);

    float wisps = saturate(0.35 + 0.65 * (n1.r * 0.6 + n2.g * 0.4) * max(shaping.y, 0.0));
    float2 centered = abs(uv * 2.0 - 1.0);
    float edge_dist = saturate(1.0 - max(centered.x, centered.y));
    float edge_fade = (shaping.z > 0.0) ? pow(edge_dist, shaping.z) : 1.0;

    float3 rgb = base_sample.rgb * input.color.rgb * tint.rgb * wisps;
    float alpha = saturate(base_sample.a * input.color.a * tint.a * wisps * edge_fade);
    return float4(rgb, alpha);
}
