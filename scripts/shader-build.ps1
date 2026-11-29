param([ValidateSet('Debug','Release')][string]$Configuration = 'Debug')

. "$PSScriptRoot/common.ps1"

$dxc = Get-ShaderCompiler
$output = Join-Path (Get-BuildDirectory $Configuration) 'shaders'
New-Item -ItemType Directory -Force -Path $output | Out-Null

$source = Join-Path $ProjectRoot 'assets/rendering/material.hlsl'
$binary = Join-Path $output 'material.dxil'
$assembly = Join-Path $output 'material.asm'

Invoke-Checked $dxc @(
    '-T', $Toolchain.shaderProfile
    '-E', 'main'
    '-Ges', '-WX', '-O3'
    '-Fo', $binary
    '-Fc', $assembly
    $source
)

# M0 acceptance check for the renderer example shader bindings and buffer layout.
$reflection = Get-Content -LiteralPath $assembly -Raw
$required = @{
    'tint at offset 0' = 'float4 tint;\s*; Offset:\s*0'
    'effect at offset 16' = 'float4 effect;\s*; Offset:\s*16'
    '32-byte uniform buffer' = 'Material;\s*; Offset:\s*0 Size:\s*32'
    'uniform b0 space3' = 'cb0,space3'
    'texture t0 space2' = 't0,space2'
    'sampler s0 space2' = 's0,space2'
}
foreach ($entry in $required.GetEnumerator()) {
    if ($reflection -notmatch $entry.Value) {
        throw "Shader interface mismatch: $($entry.Key). Inspect $assembly"
    }
}

Write-Host "Shader compiled and interface checked: $binary"
