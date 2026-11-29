param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Debug',
    [switch]$NoBuild
)

. "$PSScriptRoot/common.ps1"

# M0 acceptance check. The example draws to a hidden window and verifies its pixels.
if (-not $NoBuild) {
    & "$PSScriptRoot/build.ps1" -Configuration $Configuration
}

$example = Join-Path (Get-BuildDirectory $Configuration) 'rendering.exe'
if (-not (Test-Path -LiteralPath $example -PathType Leaf)) {
    throw "Renderer example missing at $example. Run test.ps1 without -NoBuild."
}

Invoke-Checked $example @('--test')
