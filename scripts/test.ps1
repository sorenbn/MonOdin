param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Debug',
    [switch]$NoBuild,
    [switch]$All
)

. "$PSScriptRoot/common.ps1"

$output = Get-BuildDirectory $Configuration

if ($All) {
    # Run the starter template build plus every standalone milestone acceptance check (M0, M2-M8).
    if (-not $NoBuild) {
        & "$PSScriptRoot/build.ps1" -Configuration $Configuration -Target Game
    }

    $checks = @(
        @{ Target = 'Renderer';     Exe = 'rendering.exe';     Flag = '--test';   NeedsLiveReload = $false }
        @{ Target = 'Presentation'; Exe = 'presentation.exe';  Flag = '--verify'; NeedsLiveReload = $false }
        @{ Target = 'Materials';    Exe = 'materials.exe';     Flag = '--verify'; NeedsLiveReload = $true  }
        @{ Target = 'Assets';       Exe = 'assets.exe';        Flag = '--verify'; NeedsLiveReload = $true  }
        @{ Target = 'Config';       Exe = 'config.exe';        Flag = '--verify'; NeedsLiveReload = $true  }
        @{ Target = 'Collision';    Exe = 'collision.exe';     Flag = '--verify'; NeedsLiveReload = $false }
        @{ Target = 'AudioText';    Exe = 'audio_text.exe';    Flag = '--verify'; NeedsLiveReload = $true  }
        @{ Target = 'BrickBreaker'; Exe = 'brick_breaker.exe'; Flag = '--verify'; NeedsLiveReload = $false }
        @{ Target = 'Platformer';   Exe = 'platformer.exe';    Flag = '--verify'; NeedsLiveReload = $false }
    )

    Push-Location -LiteralPath $ProjectRoot
    try {
        foreach ($check in $checks) {
            if (-not $NoBuild) {
                if ($Configuration -eq 'Release' -and $check.NeedsLiveReload) {
                    & "$PSScriptRoot/build.ps1" -Configuration $Configuration -Target $check.Target -LiveReload
                } else {
                    & "$PSScriptRoot/build.ps1" -Configuration $Configuration -Target $check.Target
                }
            }
            $exePath = Join-Path $output $check.Exe
            if (-not (Test-Path -LiteralPath $exePath -PathType Leaf)) {
                throw "Acceptance binary missing at $exePath. Run test.ps1 without -NoBuild."
            }
            Write-Host "=== Verifying $($check.Target) ($Configuration) ==="
            Invoke-Checked $exePath @($check.Flag)
        }
    }
    finally {
        Pop-Location
    }

    # Type/vet-check every focused learning example under examples/basics/ if present.
    $basicsDir = Join-Path $ProjectRoot 'examples/basics'
    if (-not $NoBuild -and (Test-Path -LiteralPath $basicsDir -PathType Container)) {
        $tools = Get-OdinToolchain
        $basics = @(Get-ChildItem -LiteralPath $basicsDir -Directory | Sort-Object Name)
        foreach ($b in $basics) {
            $checkArgs = @('check', $b.FullName, '-vet', '-strict-style')
            if ($Configuration -eq 'Debug') {
                $checkArgs += '-debug'
            }
            Invoke-Checked $tools.Odin $checkArgs
        }
        Write-Host "Checked $($basics.Count) basic examples ($Configuration)."
    }

    Write-Host "All $Configuration standalone acceptance checks PASSED."
    return
}

# Default: M0 renderer pixel acceptance check.
if (-not $NoBuild) {
    & "$PSScriptRoot/build.ps1" -Configuration $Configuration -Target Renderer
}

$example = Join-Path $output 'rendering.exe'
if (-not (Test-Path -LiteralPath $example -PathType Leaf)) {
    throw "Renderer example missing at $example. Run test.ps1 without -NoBuild."
}

Push-Location -LiteralPath $ProjectRoot
try {
    Invoke-Checked $example @('--test')
}
finally {
    Pop-Location
}
