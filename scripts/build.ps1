param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Debug',
    [ValidateSet('Game', 'BrickBreaker', 'Platformer', 'Renderer', 'Presentation', 'Materials', 'Assets', 'Config', 'Collision', 'AudioText')][string]$Target = 'Game',
    [switch]$Play,
    [switch]$WindowedSubsystem,
    [switch]$LiveReload,
    [switch]$DevTools
)

. "$PSScriptRoot/common.ps1"

$output = Get-BuildDirectory $Configuration
New-Item -ItemType Directory -Force -Path $output | Out-Null

$quickPlay = $Play -and $Target -ne 'Renderer'
if ($quickPlay) {
    $compiler = Initialize-PlayToolchain $output
} else {
    $tools = Get-OdinToolchain
    $compiler = $tools.Odin
}

switch ($Target) {
    'BrickBreaker' {
        $source = 'examples/brick_breaker'
        $executable = 'brick_breaker.exe'
    }
    'Platformer' {
        $source = 'examples/platformer'
        $executable = 'platformer.exe'
    }
    'Renderer' {
        & "$PSScriptRoot/shader-build.ps1" -Configuration $Configuration
        $source = 'examples/rendering'
        $executable = 'rendering.exe'
    }
    'Presentation' {
        $source = 'examples/presentation'
        $executable = 'presentation.exe'
    }
    'Materials' {
        $source = 'examples/materials'
        $executable = 'materials.exe'
    }
    'Assets' {
        $source = 'examples/assets'
        $executable = 'assets.exe'
    }
    'Config' {
        $source = 'examples/config'
        $executable = 'config.exe'
    }
    'Collision' {
        $source = 'examples/collision'
        $executable = 'collision.exe'
    }
    'AudioText' {
        $source = 'examples/audio_text'
        $executable = 'audio_text.exe'
    }
    default {
        $source = 'game'
        $executable = 'game.exe'
    }
}

$sourceDir = Join-Path $ProjectRoot $source
if (-not (Test-Path -LiteralPath $sourceDir -PathType Container)) {
    throw "Target '$Target' source directory '$source' does not exist (the examples folder may have been removed)."
}

$arguments = @(
    'build'
    $sourceDir
    "-out:$(Join-Path $output $executable)"
    "-target:$($Toolchain.target)"
    '-vet'
    '-strict-style'
)

if ($Configuration -eq 'Debug') {
    $arguments += '-debug'
} else {
    $arguments += '-o:speed'
}

if ($WindowedSubsystem) {
    $arguments += '-subsystem:windows'
}

if ($LiveReload) {
    $arguments += '-define:MONODIN_LIVE_RELOAD=true'
}

if ($DevTools) {
    $arguments += '-define:MONODIN_DEV_TOOLS=true'
}

Invoke-Checked $compiler $arguments
if (-not $quickPlay) {
    Copy-Item -LiteralPath $tools.Sdl -Destination (Join-Path $output 'SDL3.dll') -Force
}

Write-Host "Built $Configuration $Target."
