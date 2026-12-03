param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Debug',
    [switch]$NoBuild,
    [ValidateSet('Game', 'Renderer', 'Presentation')][string]$Target = 'Game'
)

. "$PSScriptRoot/common.ps1"

if (-not $NoBuild) {
    & "$PSScriptRoot/build.ps1" -Configuration $Configuration -Target $Target -Play
}

$executable = switch ($Target) {
    'Renderer'     { 'rendering.exe' }
    'Presentation' { 'presentation.exe' }
    default        { 'game.exe' }
}
Invoke-Checked (Join-Path (Get-BuildDirectory $Configuration) $executable) @()
