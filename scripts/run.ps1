param([ValidateSet('Debug','Release')][string]$Configuration = 'Debug', [switch]$NoBuild)

. "$PSScriptRoot/common.ps1"

if (-not $NoBuild) {
    & "$PSScriptRoot/build.ps1" -Configuration $Configuration
}

Invoke-Checked (Join-Path (Get-BuildDirectory $Configuration) 'rendering.exe') @()
