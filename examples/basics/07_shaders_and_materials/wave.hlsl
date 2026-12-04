// Simple custom SDL3 GPU fragment shader (Direct3D 12 SM 6.0 / DXIL)
// Demonstrates a 16-byte aligned cbuffer and UV wave distortion on a sprite texture.

Texture2D    sprite_tex     : register(t0, space2);
SamplerState sprite_sampler : register(s0, space2);

cbuffer Wave_Params : register(b0, space3) {
    float4 tint;
    float4 wave; // x = time, y = frequency, z = amplitude, w = glow
};

struct PS_Input {
    float4 position : SV_Position;
    float4 color    : COLOR0;
    float2 uv       : TEXCOORD0;
};

float4 main(PS_Input input) : SV_Target0 {
    float2 uv = input.uv;
    uv.x += sin(uv.y * wave.y + wave.x * 3.0) * wave.z;
    float4 tex = sprite_tex.Sample(sprite_sampler, uv);
    float band = 0.85 + 0.15 * sin(uv.y * 18.0 - wave.x * 5.0);
    float4 out_col = tex * input.color * tint;
    out_col.rgb *= lerp(1.0, band, wave.w);
    return out_col;
}
