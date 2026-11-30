param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Debug',
    [switch]$NoBuild,
    [Alias('Headless')][switch]$Unit
)

. "$PSScriptRoot/common.ps1"

$output = Get-BuildDirectory $Configuration

if ($Unit) {
    # M1 framework unit tests for timing, input, and world memory.
    $tools = Get-OdinToolchain
    New-Item -ItemType Directory -Force -Path $output | Out-Null
    Copy-Item -LiteralPath $tools.Sdl -Destination (Join-Path $output 'SDL3.dll') -Force

    $arguments = @(
        'test'
        (Join-Path $ProjectRoot 'framework')
        "-out:$(Join-Path $output 'framework-tests.exe')"
        "-target:$($Toolchain.target)"
        '-strict-style'
    )
    if ($Configuration -eq 'Debug') {
        $arguments += '-debug'
    } else {
        $arguments += '-o:speed'
    }

    Invoke-Checked $tools.Odin $arguments
    return
}

# M0 acceptance check. The example draws to a hidden window and verifies its pixels.
if (-not $NoBuild) {
    & "$PSScriptRoot/build.ps1" -Configuration $Configuration -Target Renderer
}

$example = Join-Path $output 'rendering.exe'
if (-not (Test-Path -LiteralPath $example -PathType Leaf)) {
    throw "Renderer example missing at $example. Run test.ps1 without -NoBuild."
}

Invoke-Checked $example @('--test')
