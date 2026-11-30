param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Debug',
    [ValidateSet('Game', 'Renderer')][string]$Target = 'Game',
    [switch]$Play
)

. "$PSScriptRoot/common.ps1"

$output = Get-BuildDirectory $Configuration
New-Item -ItemType Directory -Force -Path $output | Out-Null

$quickPlay = $Play -and $Target -eq 'Game'
if ($quickPlay) {
    $compiler = Initialize-PlayToolchain $output
} else {
    $tools = Get-OdinToolchain
    $compiler = $tools.Odin
}

if ($Target -eq 'Renderer') {
    & "$PSScriptRoot/shader-build.ps1" -Configuration $Configuration
    $source = 'examples/rendering'
    $executable = 'rendering.exe'
} else {
    $source = 'game'
    $executable = 'game.exe'
}

$arguments = @(
    'build'
    (Join-Path $ProjectRoot $source)
    "-out:$(Join-Path $output $executable)"
    "-target:$($Toolchain.target)"
)
if (-not $quickPlay) {
    $arguments += '-vet', '-strict-style'
}

if ($Configuration -eq 'Debug') {
    $arguments += '-debug'
} else {
    $arguments += '-o:speed'
}

Invoke-Checked $compiler $arguments
if (-not $quickPlay) {
    Copy-Item -LiteralPath $tools.Sdl -Destination (Join-Path $output 'SDL3.dll') -Force
}

Write-Host "Built $Configuration $Target."
