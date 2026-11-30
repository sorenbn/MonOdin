$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/common.ps1"

& "$PSScriptRoot/build.ps1" -Configuration Release -Target Renderer
$tools = Get-OdinToolchain
$build = Get-BuildDirectory Release

$package = Join-Path $ProjectRoot 'dist/monodin-renderer-windows-x64'
$shaders = Join-Path $package 'shaders'
$licenses = Join-Path $package 'licenses'
New-Item -ItemType Directory -Force -Path $package, $shaders, $licenses | Out-Null

Copy-Item -LiteralPath (Join-Path $build 'rendering.exe'), (Join-Path $build 'SDL3.dll') -Destination $package -Force
Copy-Item -LiteralPath (Join-Path $build 'shaders/material.dxil') -Destination $shaders -Force

Copy-Item -LiteralPath (Join-Path $ProjectRoot 'THIRD_PARTY_NOTICES.md') -Destination $package -Force
Copy-Item -LiteralPath (Join-Path $tools.Root 'LICENSE') -Destination (Join-Path $licenses 'Odin.txt') -Force
Copy-Item -LiteralPath (Join-Path $tools.Root 'vendor/sdl3/LICENSE.txt') -Destination (Join-Path $licenses 'SDL3.txt') -Force

Write-Host "Package ready at $package. Run rendering.exe from that folder."
