param([ValidateSet('Debug','Release')][string]$Configuration = 'Debug')

. "$PSScriptRoot/common.ps1"

$dxc = Get-ShaderCompiler
$output = Join-Path (Get-BuildDirectory $Configuration) 'shaders'
New-Item -ItemType Directory -Force -Path $output | Out-Null

# Validate DXC disassembly reflection against SDL3's fragment-shader interface
# and per-field cbuffer offsets (tolerating DXC -O3 eliding unused trailing fields).
function Test-ShaderReflection {
    param(
        [string]$AssemblyPath,
        [int]$MaxExtraTextures,
        [hashtable]$ExpectedFields,
        [int]$MaxCBufferSize
    )

    $reflection = Get-Content -LiteralPath $AssemblyPath -Raw
    $lines = $reflection -split "`r?`n"

    $section = ''
    $inStruct = $false
    $hasTarget0 = $false
    $cbufferSize = 0
    $hasCBuffer = $false

    foreach ($rawLine in $lines) {
        if ($rawLine.StartsWith('target datalayout') -or $rawLine.StartsWith('define ')) {
            break
        }
        if (-not $rawLine.StartsWith(';')) {
            continue
        }

        $body = $rawLine.Substring(1).Trim()
        if ($body.Length -eq 0) {
            continue
        }

        if ($body -eq 'Output signature:') { $section = 'Output'; continue }
        if ($body -eq 'Buffer Definitions:') { $section = 'Buffer'; $inStruct = $false; continue }
        if ($body -eq 'Resource Bindings:') { $section = 'Bindings'; continue }
        if ($body.StartsWith('Input signature:') -or $body.StartsWith('ViewId state:') -or $body.StartsWith('Pipeline Runtime Information:')) {
            $section = ''
            continue
        }
        if ($body.StartsWith('Name ') -or $body.StartsWith('---')) {
            continue
        }

        if ($section -eq 'Output' -and $body -match '^SV_Target\s+0\b') {
            $hasTarget0 = $true
        } elseif ($section -eq 'Buffer') {
            if ($body.StartsWith('struct ')) {
                $inStruct = $true
            } elseif ($body.StartsWith('}')) {
                if ($inStruct -and $body -match 'Size:\s*(\d+)') {
                    $cbufferSize = [int]$Matches[1]
                }
                $inStruct = $false
            } elseif ($inStruct -and $body -match '^(?:(?:row_major|column_major)\s+)?(\w+)\s+(\w+);\s*;\s*Offset:\s*(\d+)') {
                $fieldType = $Matches[1]
                $fieldName = $Matches[2]
                $fieldOffset = [int]$Matches[3]
                if (-not $ExpectedFields.ContainsKey($fieldOffset)) {
                    throw "Shader interface mismatch in ${AssemblyPath}: unexpected cbuffer field '$fieldName' ($fieldType) at offset $fieldOffset."
                }
                if ($ExpectedFields[$fieldOffset] -ne $fieldType) {
                    throw "Shader interface mismatch in ${AssemblyPath}: cbuffer field '$fieldName' at offset $fieldOffset has type '$fieldType', expected '$($ExpectedFields[$fieldOffset])'."
                }
            }
        } elseif ($section -eq 'Bindings') {
            $cols = $body -split '\s+'
            if ($cols.Count -lt 7) { continue }
            $resName = $cols[0]
            $resType = $cols[1]
            $bind = $cols[5]
            $count = [int]$cols[6]

            if ($resType -eq 'cbuffer') {
                if ($bind -ne 'cb0,space3' -or $count -ne 1) {
                    throw "Shader interface mismatch in ${AssemblyPath}: cbuffer '$resName' must bind cb0,space3 (found $bind count $count)."
                }
                $hasCBuffer = $true
            } elseif ($resType -eq 'texture') {
                if ($bind -notmatch '^t(\d+),space2$' -or $count -ne 1) {
                    throw "Shader interface mismatch in ${AssemblyPath}: texture '$resName' must bind tN,space2 (found $bind count $count)."
                }
                $slot = [int]$Matches[1]
                if ($slot -lt 0 -or $slot -gt $MaxExtraTextures) {
                    throw "Shader interface mismatch in ${AssemblyPath}: texture '$resName' binds t$slot,space2 outside allowed 0..$MaxExtraTextures."
                }
            } elseif ($resType -eq 'sampler') {
                if ($bind -notmatch '^s(\d+),space2$' -or $count -ne 1) {
                    throw "Shader interface mismatch in ${AssemblyPath}: sampler '$resName' must bind sN,space2 (found $bind count $count)."
                }
                $slot = [int]$Matches[1]
                if ($slot -lt 0 -or $slot -gt $MaxExtraTextures) {
                    throw "Shader interface mismatch in ${AssemblyPath}: sampler '$resName' binds s$slot,space2 outside allowed 0..$MaxExtraTextures."
                }
            } else {
                throw "Shader interface mismatch in ${AssemblyPath}: unsupported resource '$resName' ($resType $bind)."
            }
        }
    }

    if (-not $hasTarget0) {
        throw "Shader interface mismatch in ${AssemblyPath}: missing SV_Target0 output."
    }
    if ($hasCBuffer -and $cbufferSize -gt $MaxCBufferSize) {
        throw "Shader interface mismatch in ${AssemblyPath}: cbuffer size $cbufferSize exceeds expected maximum $MaxCBufferSize bytes."
    }
}

$shaders = @(
    @{
        Source           = 'assets/shaders/default_sprite.hlsl'
        Name             = 'default_sprite'
        Optional         = $false
        MaxExtraTextures = 0
        MaxCBufferSize   = 16
        ExpectedFields   = @{ 0 = 'float4' }
    }
    @{
        Source           = 'checks/rendering/material.hlsl'
        Name             = 'material'
        Optional         = $true
        MaxExtraTextures = 0
        MaxCBufferSize   = 32
        ExpectedFields   = @{ 0 = 'float4'; 16 = 'float4' }
    }
    @{
        Source           = 'examples/games/brick_breaker/assets/shaders/fog.hlsl'
        Name             = 'fog'
        Optional         = $true
        MaxExtraTextures = 1
        MaxCBufferSize   = 48
        ExpectedFields   = @{ 0 = 'float4'; 16 = 'float4'; 32 = 'float4' }
    }
)

foreach ($shader in $shaders) {
    $sourcePath = Join-Path $ProjectRoot $shader.Source
    if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) {
        if ($shader.Optional) {
            continue
        }
        throw "Required shader source missing: $sourcePath"
    }

    $sourceDir = Split-Path -Path $sourcePath -Parent
    $binary = Join-Path $output "$($shader.Name).dxil"
    $assembly = Join-Path $output "$($shader.Name).asm"

    Invoke-Checked $dxc @(
        '-T', $Toolchain.shaderProfile
        '-E', 'main'
        '-Ges', '-WX', '-O3'
        '-I', $sourceDir
        '-Fo', $binary
        '-Fc', $assembly
        $sourcePath
    )

    Test-ShaderReflection -AssemblyPath $assembly `
        -MaxExtraTextures $shader.MaxExtraTextures `
        -ExpectedFields $shader.ExpectedFields `
        -MaxCBufferSize $shader.MaxCBufferSize

    Write-Host "Shader compiled and interface checked: $binary"
}
