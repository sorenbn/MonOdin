// MonOdin SDL3 Direct3D 12 fragment shader contract.
//
// Binding layout:
//   t0 / s0 (space2): Primary sprite or render-target texture bound automatically by SDL3.
//   t1+ / s1+ (space2): Additional material textures bound via Material_Desc.extra_textures.
//   b0 (space3): Material uniform buffer (must match the Odin parameter struct's 16-byte HLSL cbuffer offsets).

Texture2D sprite_texture : register(t0, space2);
SamplerState sprite_sampler : register(s0, space2);

// Matches SDL3's Direct3D 12 2D renderer vertex shader output semantics.
struct Fragment_Input
{
    float4 color : TEXCOORD0;
    float2 uv    : TEXCOORD1;
};

float4 sample_primary(float2 uv)
{
    return sprite_texture.Sample(sprite_sampler, uv);
}
