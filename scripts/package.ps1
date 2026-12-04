param(
    [ValidateSet('BrickBreaker', 'Platformer', 'Game', 'Renderer')][string]$Target = 'BrickBreaker'
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/common.ps1"

$tools = Get-OdinToolchain
$build = Get-BuildDirectory Release

switch ($Target) {
    'BrickBreaker' {
        & "$PSScriptRoot/shader-build.ps1" -Configuration Release
        & "$PSScriptRoot/build.ps1" -Configuration Release -Target BrickBreaker -WindowedSubsystem

        $package = Join-Path $ProjectRoot 'dist/monodin-brick-breaker-windows-x64'
        if (Test-Path -LiteralPath $package) {
            Remove-Item -LiteralPath $package -Recurse -Force
        }

        $shaders = Join-Path $package 'shaders'
        $assets = Join-Path $package 'assets'
        $config = Join-Path $package 'config'
        $licenses = Join-Path $package 'licenses'
        New-Item -ItemType Directory -Force -Path $package, $shaders, $assets, $config, $licenses | Out-Null

        Copy-Item -LiteralPath (Join-Path $build 'brick_breaker.exe'), (Join-Path $build 'SDL3.dll') -Destination $package -Force
        Copy-Item -LiteralPath (Join-Path $build 'shaders/fog.dxil') -Destination $shaders -Force

        $srcAssets = Join-Path $ProjectRoot 'examples/games/brick_breaker/assets'
        foreach ($sub in @('audio', 'fonts', 'sprites')) {
            Copy-Item -LiteralPath (Join-Path $srcAssets $sub) -Destination $assets -Recurse -Force
        }

        $srcConfig = Join-Path $ProjectRoot 'examples/games/brick_breaker/config'
        Copy-Item -Path (Join-Path $srcConfig '*.cfg') -Destination $config -Force

        Copy-Item -LiteralPath (Join-Path $ProjectRoot 'THIRD_PARTY_NOTICES.md') -Destination $package -Force
        Copy-Item -LiteralPath (Join-Path $tools.Root 'LICENSE') -Destination (Join-Path $licenses 'Odin.txt') -Force
        Copy-Item -LiteralPath (Join-Path $tools.Root 'vendor/sdl3/LICENSE.txt') -Destination (Join-Path $licenses 'SDL3.txt') -Force

        Write-Host "Package ready at $package. Run brick_breaker.exe from that folder (no DXC or console window required)."
    }

    'Platformer' {
        & "$PSScriptRoot/build.ps1" -Configuration Release -Target Platformer -WindowedSubsystem

        $package = Join-Path $ProjectRoot 'dist/monodin-platformer-windows-x64'
        if (Test-Path -LiteralPath $package) {
            Remove-Item -LiteralPath $package -Recurse -Force
        }

        $assets = Join-Path $package 'assets'
        $config = Join-Path $package 'config'
        $licenses = Join-Path $package 'licenses'
        New-Item -ItemType Directory -Force -Path $package, $assets, $config, $licenses | Out-Null

        Copy-Item -LiteralPath (Join-Path $build 'platformer.exe'), (Join-Path $build 'SDL3.dll') -Destination $package -Force
        Copy-Item -LiteralPath (Join-Path $ProjectRoot 'examples/games/platformer/assets/levels') -Destination $assets -Recurse -Force
        Copy-Item -Path (Join-Path $ProjectRoot 'examples/games/platformer/config/*.cfg') -Destination $config -Force

        Copy-Item -LiteralPath (Join-Path $ProjectRoot 'THIRD_PARTY_NOTICES.md') -Destination $package -Force
        Copy-Item -LiteralPath (Join-Path $tools.Root 'LICENSE') -Destination (Join-Path $licenses 'Odin.txt') -Force
        Copy-Item -LiteralPath (Join-Path $tools.Root 'vendor/sdl3/LICENSE.txt') -Destination (Join-Path $licenses 'SDL3.txt') -Force

        Write-Host "Package ready at $package. Run platformer.exe from that folder (no DXC or console window required)."
    }

    'Game' {
        & "$PSScriptRoot/build.ps1" -Configuration Release -Target Game -WindowedSubsystem

        $package = Join-Path $ProjectRoot 'dist/monodin-game-windows-x64'
        if (Test-Path -LiteralPath $package) {
            Remove-Item -LiteralPath $package -Recurse -Force
        }

        $licenses = Join-Path $package 'licenses'
        New-Item -ItemType Directory -Force -Path $package, $licenses | Out-Null

        Copy-Item -LiteralPath (Join-Path $build 'game.exe'), (Join-Path $build 'SDL3.dll') -Destination $package -Force

        # Copy any user-added runtime assets/configs/precompiled shaders when present.
        $builtShaders = Join-Path $build 'shaders'
        if (Test-Path -LiteralPath $builtShaders -PathType Container) {
            $dxilFiles = @(Get-ChildItem -LiteralPath $builtShaders -Filter '*.dxil' -File -ErrorAction SilentlyContinue)
            if ($dxilFiles.Count -gt 0) {
                $pkgShaders = Join-Path $package 'shaders'
                New-Item -ItemType Directory -Force -Path $pkgShaders | Out-Null
                foreach ($f in $dxilFiles) {
                    Copy-Item -LiteralPath $f.FullName -Destination $pkgShaders -Force
                }
            }
        }

        $userConfig = Join-Path $ProjectRoot 'config'
        if (Test-Path -LiteralPath $userConfig -PathType Container) {
            Copy-Item -LiteralPath $userConfig -Destination $package -Recurse -Force
        }

        Copy-Item -LiteralPath (Join-Path $ProjectRoot 'THIRD_PARTY_NOTICES.md') -Destination $package -Force
        Copy-Item -LiteralPath (Join-Path $tools.Root 'LICENSE') -Destination (Join-Path $licenses 'Odin.txt') -Force
        Copy-Item -LiteralPath (Join-Path $tools.Root 'vendor/sdl3/LICENSE.txt') -Destination (Join-Path $licenses 'SDL3.txt') -Force

        Write-Host "Package ready at $package. Run game.exe from that folder."
    }

    'Renderer' {
        & "$PSScriptRoot/build.ps1" -Configuration Release -Target Renderer -WindowedSubsystem

        $package = Join-Path $ProjectRoot 'dist/monodin-renderer-windows-x64'
        if (Test-Path -LiteralPath $package) {
            Remove-Item -LiteralPath $package -Recurse -Force
        }

        $shaders = Join-Path $package 'shaders'
        $licenses = Join-Path $package 'licenses'
        New-Item -ItemType Directory -Force -Path $package, $shaders, $licenses | Out-Null

        Copy-Item -LiteralPath (Join-Path $build 'rendering.exe'), (Join-Path $build 'SDL3.dll') -Destination $package -Force
        Copy-Item -LiteralPath (Join-Path $build 'shaders/material.dxil') -Destination $shaders -Force

        Copy-Item -LiteralPath (Join-Path $ProjectRoot 'THIRD_PARTY_NOTICES.md') -Destination $package -Force
        Copy-Item -LiteralPath (Join-Path $tools.Root 'LICENSE') -Destination (Join-Path $licenses 'Odin.txt') -Force
        Copy-Item -LiteralPath (Join-Path $tools.Root 'vendor/sdl3/LICENSE.txt') -Destination (Join-Path $licenses 'SDL3.txt') -Force

        Write-Host "Package ready at $package. Run rendering.exe from that folder."
    }
}
