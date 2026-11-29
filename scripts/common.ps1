Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$ProjectRoot = Split-Path $PSScriptRoot -Parent
$Toolchain = Get-Content -LiteralPath (Join-Path $ProjectRoot 'toolchain.json') -Raw | ConvertFrom-Json

function Invoke-Checked {
    param([string]$Program, [string[]]$Arguments)

    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$Program failed with exit code $LASTEXITCODE"
    }
}

function Get-OdinToolchain {
    $command = Get-Command odin -CommandType Application -TotalCount 1 -ErrorAction SilentlyContinue
    if (-not $command) {
        throw "Odin is missing. Install $($Toolchain.odinVersion) and add odin.exe to PATH."
    }

    $version = (& $command.Source version | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or -not $version.EndsWith($Toolchain.odinVersion)) {
        throw "Odin version mismatch. Expected $($Toolchain.odinVersion); found $version"
    }

    $root = (& $command.Source root | Out-String).Trim()
    if ($LASTEXITCODE -ne 0) {
        throw 'Cannot locate Odin vendor libraries.'
    }

    $sdl = Join-Path $root 'vendor/sdl3/SDL3.dll'
    if (-not (Test-Path -LiteralPath $sdl)) {
        throw "SDL runtime missing: $sdl"
    }
    if ((Get-FileHash -LiteralPath $sdl -Algorithm SHA256).Hash -ne $Toolchain.sdlDllSha256) {
        throw 'SDL runtime hash mismatch. Use the SDL binary bundled with the pinned Odin toolchain.'
    }

    $sdlLibrary = Join-Path $root 'vendor/sdl3/SDL3.lib'
    if (-not (Test-Path -LiteralPath $sdlLibrary -PathType Leaf)) {
        throw "SDL import library missing: $sdlLibrary"
    }
    if ((Get-FileHash -LiteralPath $sdlLibrary -Algorithm SHA256).Hash -ne $Toolchain.sdlLibSha256) {
        throw 'SDL import library hash mismatch. Use the SDL import library bundled with the pinned Odin toolchain.'
    }

    return @{ Odin = $command.Source; Root = $root; Sdl = $sdl }
}

function Get-ShaderCompiler {
    $candidate = $env:MONODIN_DXC
    if (-not $candidate) {
        $candidate = Join-Path ${env:ProgramFiles(x86)} "Windows Kits/10/bin/$($Toolchain.windowsSdkVersion)/x64/dxc.exe"
    }

    if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) {
        throw "DXC is missing. Install Windows SDK $($Toolchain.windowsSdkVersion), or set MONODIN_DXC to the pinned dxc.exe."
    }

    if ((Get-FileHash -LiteralPath $candidate -Algorithm SHA256).Hash -ne $Toolchain.dxcSha256) {
        throw "DXC hash mismatch. Expected version $($Toolchain.dxcVersion) from Windows SDK $($Toolchain.windowsSdkVersion)."
    }

    $version = (& $candidate --version | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or $version -notmatch [regex]::Escape($Toolchain.dxcVersion)) {
        throw "DXC runtime version mismatch: $version"
    }

    return $candidate
}

function Get-BuildDirectory {
    param([ValidateSet('Debug','Release')][string]$Configuration = 'Debug')

    return Join-Path $ProjectRoot "build/$($Configuration.ToLowerInvariant())"
}
