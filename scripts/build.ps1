param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Debug',
    [string]$Target = 'Game',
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

$source = $null
$executable = $null

switch ($Target) {
    'Game' {
        $source = 'game'
        $executable = 'game.exe'
    }
    'BrickBreaker' {
        $source = 'examples/games/brick_breaker'
        $executable = 'brick_breaker.exe'
    }
    'Platformer' {
        $source = 'examples/games/platformer'
        $executable = 'platformer.exe'
    }
    'ParticleCreator' {
        $source = 'examples/tools/particle_creator'
        $executable = 'particle_creator.exe'
    }
    'Renderer' {
        & "$PSScriptRoot/shader-build.ps1" -Configuration $Configuration
        $source = 'checks/rendering'
        $executable = 'rendering.exe'
    }
    'Presentation' {
        $source = 'checks/presentation'
        $executable = 'presentation.exe'
    }
    'Materials' {
        $source = 'checks/materials'
        $executable = 'materials.exe'
    }
    'Assets' {
        $source = 'checks/assets'
        $executable = 'assets.exe'
    }
    'Config' {
        $source = 'checks/config'
        $executable = 'config.exe'
    }
    'Collision' {
        $source = 'checks/collision'
        $executable = 'collision.exe'
    }
    'AudioText' {
        $source = 'checks/audio_text'
        $executable = 'audio_text.exe'
    }
    default {
        # Auto-resolve any folder under examples/basics/, examples/games/, or examples/tools/
        $basicPath = Join-Path $ProjectRoot "examples/basics/$Target"
        $gamePath = Join-Path $ProjectRoot "examples/games/$Target"
        $toolPath = Join-Path $ProjectRoot "examples/tools/$Target"
        if (Test-Path -LiteralPath $basicPath -PathType Container) {
            $source = "examples/basics/$Target"
            $executable = "$Target.exe"
        } elseif (Test-Path -LiteralPath $gamePath -PathType Container) {
            $source = "examples/games/$Target"
            $executable = "$Target.exe"
        } elseif (Test-Path -LiteralPath $toolPath -PathType Container) {
            $source = "examples/tools/$Target"
            $executable = "$Target.exe"
        } else {
            throw "Unknown target '$Target'. Run '.\scripts\run.ps1 -List' to see all valid targets."
        }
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
    $destSdl = Join-Path $output 'SDL3.dll'
    $needCopy = -not (Test-Path -LiteralPath $destSdl)
    if (-not $needCopy) {
        $srcInfo = Get-Item -LiteralPath $tools.Sdl
        $dstInfo = Get-Item -LiteralPath $destSdl
        $needCopy = ($srcInfo.Length -ne $dstInfo.Length) -or ($srcInfo.LastWriteTimeUtc -ne $dstInfo.LastWriteTimeUtc)
    }
    if ($needCopy) {
        Copy-Item -LiteralPath $tools.Sdl -Destination $destSdl -Force
    }
}

Write-Host "Built $Configuration $Target."
