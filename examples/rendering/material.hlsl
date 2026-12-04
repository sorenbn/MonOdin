// Fragment shader used by the M0 renderer example.

Texture2D atlas : register(t0, space2);
SamplerState atlas_sampler : register(s0, space2);

cbuffer Material : register(b0, space3)
{
    float4 tint;
    float4 effect; // x: time, y: horizontal UV displacement, zw: reserved
};

// Matches the pinned SDL D3D12 vertex shader's compiled output semantics.
struct Fragment_Input
{
    float4 color : TEXCOORD0;
    float2 uv : TEXCOORD1;
};

float4 main(Fragment_Input input) : SV_Target0
{
    float2 uv = input.uv;
    uv.x += sin(uv.y * 24.0 + effect.x) * effect.y;

    return atlas.Sample(atlas_sampler, uv) * input.color * tint;
}
