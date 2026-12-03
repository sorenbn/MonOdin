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

function Get-OdinCompiler {
    $command = Get-Command odin -CommandType Application -TotalCount 1 -ErrorAction SilentlyContinue
    if (-not $command) {
        throw "Odin is missing. Install $($Toolchain.odinVersion) and add odin.exe to PATH."
    }

    return $command.Source
}

function Get-OdinToolchain {
    param([string]$Compiler = (Get-OdinCompiler))

    $version = (& $Compiler version | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or -not $version.EndsWith($Toolchain.odinVersion)) {
        throw "Odin version mismatch. Expected $($Toolchain.odinVersion); found $version"
    }

    $root = (& $Compiler root | Out-String).Trim()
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

    return @{ Odin = $Compiler; Root = $root; Sdl = $sdl }
}

# Read the metadata needed to detect changes to a validated setup.
function Get-PlayToolchainStamp {
    param(
        [System.IO.FileInfo]$Compiler,
        [string]$OdinRoot,
        [string]$StagedSdl
    )

    $paths = @(
        (Join-Path $OdinRoot 'vendor/sdl3/SDL3.dll')
        (Join-Path $OdinRoot 'vendor/sdl3/SDL3.lib')
        $StagedSdl
    )
    $files = @(Get-Item -LiteralPath $paths -ErrorAction SilentlyContinue)
    if ($files.Count -ne $paths.Count) {
        return
    }

    $parts = @(
        $Toolchain.odinVersion
        $Toolchain.sdlDllSha256
        $Toolchain.sdlLibSha256
        $Toolchain.target
        $env:ODIN_ROOT
        foreach ($file in @($Compiler) + $files) {
            "$($file.FullName):$($file.Length):$($file.LastWriteTimeUtc.Ticks)"
        }
    )

    return $parts -join '|'
}

# Return the compiler path and ensure the game output has a validated SDL runtime.
function Initialize-PlayToolchain {
    param([string]$Output)

    $compiler = Get-Item -LiteralPath (Get-OdinCompiler)
    $stampPath = Join-Path $Output '.play-toolchain'
    $stagedSdl = Join-Path $Output 'SDL3.dll'
    $cached = @(Get-Content -LiteralPath $stampPath -ErrorAction SilentlyContinue)

    if ($cached.Count -eq 2 -and (Test-Path -LiteralPath $cached[0] -PathType Container)) {
        $stamp = Get-PlayToolchainStamp $compiler $cached[0] $stagedSdl
        if ($stamp -eq $cached[1]) {
            return $compiler.FullName
        }
    }

    $tools = Get-OdinToolchain -Compiler $compiler.FullName
    Copy-Item -LiteralPath $tools.Sdl -Destination $stagedSdl -Force

    $stamp = Get-PlayToolchainStamp $compiler $tools.Root $stagedSdl
    Set-Content -LiteralPath $stampPath -Value @($tools.Root, $stamp) -Encoding UTF8
    return $compiler.FullName
}

function Get-ShaderCompiler {
    $candidate = $env:MONODIN_DXC
    if (-not $candidate) {
        $candidate = Join-Path ${env:ProgramFiles(x86)} "Windows Kits/10/bin/$($Toolchain.windowsSdkVersion)/x64/dxc.exe"
    }

    if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) {
        throw "DXC is missing. Install Windows SDK $($Toolchain.windowsSdkVersion), or set MONODIN_DXC to the pinned dxc.exe."
    }

    $dxilDll = Join-Path (Split-Path -Path $candidate -Parent) 'dxil.dll'
    if (-not (Test-Path -LiteralPath $dxilDll -PathType Leaf)) {
        throw "DXC companion dxil.dll is missing beside $candidate. Direct3D 12 requires signed DXIL binaries; keep dxil.dll beside dxc.exe."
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
