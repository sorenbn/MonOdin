param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Debug',
    [switch]$NoBuild,
    [string]$Target = 'Game',
    [switch]$List
)

. "$PSScriptRoot/common.ps1"

if ($List) {
    Write-Host "Starter template:"
    Write-Host "  Game"
    Write-Host ""
    Write-Host "Game samples (examples/games/):"
    Write-Host "  BrickBreaker"
    Write-Host "  Platformer"
    Write-Host ""
    Write-Host "Tools (examples/tools/):"
    Write-Host "  ParticleCreator"
    Write-Host ""
    Write-Host "Basic examples (examples/basics/):"
    $basicsDir = Join-Path $ProjectRoot 'examples/basics'
    if (Test-Path -LiteralPath $basicsDir -PathType Container) {
        Get-ChildItem -LiteralPath $basicsDir -Directory | Sort-Object Name | ForEach-Object {
            Write-Host "  $($_.Name)"
        }
    }
    Write-Host ""
    Write-Host "Acceptance checks (checks/):"
    Write-Host "  Renderer, Presentation, Materials, Assets, Config, Collision, AudioText"
    return
}

if (-not $NoBuild) {
    & "$PSScriptRoot/build.ps1" -Configuration $Configuration -Target $Target -Play
}

$executable = switch ($Target) {
    'Game'         { 'game.exe' }
    'BrickBreaker'    { 'brick_breaker.exe' }
    'Platformer'      { 'platformer.exe' }
    'ParticleCreator' { 'particle_creator.exe' }
    'Renderer'     { 'rendering.exe' }
    'Presentation' { 'presentation.exe' }
    'Materials'    { 'materials.exe' }
    'Assets'       { 'assets.exe' }
    'Config'       { 'config.exe' }
    'Collision'    { 'collision.exe' }
    'AudioText'    { 'audio_text.exe' }
    default        { "$Target.exe" }
}

Push-Location -LiteralPath $ProjectRoot
try {
    Invoke-Checked (Join-Path (Get-BuildDirectory $Configuration) $executable) @()
}
finally {
    Pop-Location
}
