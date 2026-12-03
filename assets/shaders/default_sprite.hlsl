// Default MonOdin sprite fragment shader demonstrating the baseline interface contract.

#include "sprite_common.hlsl"

cbuffer Default_Sprite_Params : register(b0, space3)
{
    float4 tint; // Offset 0: RGBA tint multiplier.
};

float4 main(Fragment_Input input) : SV_Target0
{
    return sample_primary(input.uv) * input.color * tint;
}
