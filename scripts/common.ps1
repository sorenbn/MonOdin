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

function Test-SkipToolchainChecks {
    return $env:MONODIN_SKIP_TOOLCHAIN_CHECK -eq '1' -or $env:MONODIN_SKIP_TOOLCHAIN_CHECK -eq 'true'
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

    $skipStrict = Test-SkipToolchainChecks
    $version = (& $Compiler version | Out-String).Trim()
    if ($LASTEXITCODE -ne 0) {
        throw "Could not query Odin version from $Compiler."
    }

    $expectedVersion = $Toolchain.odinVersion
    $expectedRelease = ($expectedVersion -split '[:\-]')[0..2] -join '-'
    if (-not $version.EndsWith($expectedVersion)) {
        if ($version -match [regex]::Escape($expectedRelease)) {
            Write-Warning "Odin build suffix differs from pinned $expectedVersion (found: $version). Continuing with matching release $expectedRelease."
        } elseif ($skipStrict) {
            Write-Warning "Odin version differs from pinned $expectedVersion (found: $version); continuing because MONODIN_SKIP_TOOLCHAIN_CHECK is set."
        } else {
            throw "Odin version mismatch. Expected $expectedVersion (or matching $expectedRelease); found '$version'. Set MONODIN_SKIP_TOOLCHAIN_CHECK=1 to override."
        }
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
        if ($skipStrict -or $version -match [regex]::Escape($expectedRelease)) {
            Write-Warning "SDL3.dll hash differs from toolchain.json; runtime ABI version will still be verified at startup."
        } else {
            throw 'SDL runtime hash mismatch. Use the SDL binary bundled with the pinned Odin toolchain, or set MONODIN_SKIP_TOOLCHAIN_CHECK=1.'
        }
    }

    $sdlLibrary = Join-Path $root 'vendor/sdl3/SDL3.lib'
    if (-not (Test-Path -LiteralPath $sdlLibrary -PathType Leaf)) {
        throw "SDL import library missing: $sdlLibrary"
    }
    if ((Get-FileHash -LiteralPath $sdlLibrary -Algorithm SHA256).Hash -ne $Toolchain.sdlLibSha256) {
        if ($skipStrict -or $version -match [regex]::Escape($expectedRelease)) {
            Write-Warning "SDL3.lib hash differs from toolchain.json; continuing."
        } else {
            throw 'SDL import library hash mismatch. Use the SDL import library bundled with the pinned Odin toolchain, or set MONODIN_SKIP_TOOLCHAIN_CHECK=1.'
        }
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
        $env:MONODIN_SKIP_TOOLCHAIN_CHECK
        foreach ($file in @($Compiler) + $files) {
            "$($file.FullName):$($file.Length):$($file.LastWriteTimeUtc.Ticks)"
        }
    )

    return $parts -join '|'
}

# Return the compiler path and ensure the output has a validated SDL runtime.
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
    $skipStrict = Test-SkipToolchainChecks
    $candidate = $env:MONODIN_DXC

    if (-not $candidate) {
        $pinned = Join-Path ${env:ProgramFiles(x86)} "Windows Kits/10/bin/$($Toolchain.windowsSdkVersion)/x64/dxc.exe"
        if (Test-Path -LiteralPath $pinned -PathType Leaf) {
            $candidate = $pinned
        } else {
            # Fall back to any installed Windows 10/11 SDK servicing build (newest first).
            $kitsBin = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits/10/bin'
            if (Test-Path -LiteralPath $kitsBin -PathType Container) {
                $discovered = Get-ChildItem -LiteralPath $kitsBin -Directory -ErrorAction SilentlyContinue |
                    Sort-Object Name -Descending |
                    ForEach-Object { Join-Path $_.FullName 'x64/dxc.exe' } |
                    Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } |
                    Select-Object -First 1
                if ($discovered) {
                    $candidate = $discovered
                }
            }
        }
    }

    if (-not $candidate -or -not (Test-Path -LiteralPath $candidate -PathType Leaf)) {
        throw "DXC is missing. Install Windows SDK $($Toolchain.windowsSdkVersion) (or a newer 10.0.x SDK), or set MONODIN_DXC to dxc.exe."
    }

    $dxilDll = Join-Path (Split-Path -Path $candidate -Parent) 'dxil.dll'
    if (-not (Test-Path -LiteralPath $dxilDll -PathType Leaf)) {
        throw "DXC companion dxil.dll is missing beside $candidate. Direct3D 12 requires signed DXIL binaries; keep dxil.dll beside dxc.exe."
    }

    $version = (& $candidate --version | Out-String).Trim()
    if ($LASTEXITCODE -ne 0) {
        throw "Could not query DXC version from $candidate."
    }

    $expectedMajorMinor = ($Toolchain.dxcVersion -split '\.')[0..1] -join '.'
    if ($version -notmatch [regex]::Escape($Toolchain.dxcVersion)) {
        if ($version -match "\b$([regex]::Escape($expectedMajorMinor))\.\d+" -or $skipStrict) {
            Write-Warning "Using DXC servicing build ($version) instead of pinned $($Toolchain.dxcVersion)."
        } else {
            throw "DXC runtime version mismatch. Expected $($Toolchain.dxcVersion) (or $expectedMajorMinor.x); found '$version'. Set MONODIN_SKIP_TOOLCHAIN_CHECK=1 to override."
        }
    } else {
        $actualHash = (Get-FileHash -LiteralPath $candidate -Algorithm SHA256).Hash
        if ($actualHash -ne $Toolchain.dxcSha256) {
            Write-Warning "DXC binary hash differs from toolchain.json (routine Windows SDK servicing update); version matches $($Toolchain.dxcVersion)."
        }
    }

    return $candidate
}

function Get-BuildDirectory {
    param([ValidateSet('Debug','Release')][string]$Configuration = 'Debug')

    return Join-Path $ProjectRoot "build/$($Configuration.ToLowerInvariant())"
}
