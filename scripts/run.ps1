param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Debug',
    [switch]$NoBuild,
    [ValidateSet('Game', 'BrickBreaker', 'Platformer', 'Renderer', 'Presentation', 'Materials', 'Assets', 'Config', 'Collision', 'AudioText')][string]$Target = 'Game'
)

. "$PSScriptRoot/common.ps1"

if (-not $NoBuild) {
    & "$PSScriptRoot/build.ps1" -Configuration $Configuration -Target $Target -Play
}

$executable = switch ($Target) {
    'BrickBreaker' { 'brick_breaker.exe' }
    'Platformer' { 'platformer.exe' }
    'Renderer' { 'rendering.exe' }
    'Presentation' { 'presentation.exe' }
    'Materials' { 'materials.exe' }
    'Assets' { 'assets.exe' }
    'Config' { 'config.exe' }
    'Collision' { 'collision.exe' }
    'AudioText' { 'audio_text.exe' }
    default { 'game.exe' }
}

Push-Location -LiteralPath $ProjectRoot
try {
    Invoke-Checked (Join-Path (Get-BuildDirectory $Configuration) $executable) @()
}
finally {
    Pop-Location
}
