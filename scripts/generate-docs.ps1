# Generates docs/api-data.js by parsing top-level declarations and doc comments
# from framework/*.odin so the local HTML docs site stays synced with the codebase.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$ProjectRoot = Split-Path $PSScriptRoot -Parent
$FrameworkDir = Join-Path $ProjectRoot 'framework'
$DocsDir = Join-Path $ProjectRoot 'docs'
New-Item -ItemType Directory -Force -Path $DocsDir | Out-Null

$ModuleDefs = @(
    @{
        id    = 'core'
        title = 'Core Runtime, Memory & Time'
        desc  = 'Host lifecycle loop, Game callbacks, persistent/world/temp allocators, and fixed-step tick scheduling.'
        files = @('runtime.odin', 'memory.odin', 'time.odin')
    }
    @{
        id    = 'input'
        title = 'Platform & Input'
        desc  = 'SDL3 Direct3D 12 windowing, fullscreen/DPI handling, and unified keyboard, mouse, and gamepad action bindings.'
        files = @('input.odin', 'platform_sdl3.odin')
    }
    @{
        id    = 'rendering'
        title = 'Drawing, Cameras & Textures'
        desc  = 'Explicit World, Screen, and offscreen Target render passes, batched sprites, cameras, and aspect-preserving viewports.'
        files = @('draw.odin', 'camera.odin', 'texture.odin')
    }
    @{
        id    = 'materials'
        title = 'Shaders & Materials'
        desc  = 'Custom HLSL fragment shaders, 16-byte cbuffer layout validation, DXIL reflection, and hidden async DXC live reload.'
        files = @('material.odin', 'shader_layout.odin', 'shader_compiler_windows.odin')
    }
    @{
        id    = 'assets'
        title = 'Assets, Atlases & Animation'
        desc  = 'Scoped Application/World PNG and .atlas ownership, transactional live reload, and explicit frame-animation playback.'
        files = @('asset.odin', 'atlas_parser.odin', 'animation.odin')
    }
    @{
        id    = 'config'
        title = 'Typed Config & Live Tuning'
        desc  = 'Line-based .cfg parser, Odin struct reflection, [Slider(min, max)] UI hints, interned strings, and pre-update revisions.'
        files = @('config.odin', 'config_parser.odin')
    }
    @{
        id    = 'world'
        title = 'Entity Pool & 2D Collision'
        desc  = 'Headless generational Entity_Pool with immediate-deactivation destroy, 2D shapes, rounded-Minkowski sweeps, and flush-seam clamping.'
        files = @('world.odin', 'collision.odin')
    }
    @{
        id    = 'audio'
        title = 'Audio, Voice Pool & Streaming Music'
        desc  = 'WAV sound effects, bounded 32-voice SDL_AudioStream pooling, dual-deck chunked OGG Vorbis & WAV music streaming (crossfade, seek, ducking), volume groups, and silent no-op fallback.'
        files = @('audio.odin', 'music.odin')
    }
    @{
        id    = 'font'
        title = 'Bitmap & TrueType Fonts'
        desc  = 'MonOdin .font + PNG loader, TrueType .ttf/.otf dynamic glyph-atlas baking (2x oversampling, Unicode ranges, kerning), built-in default font, multi-line text measurement, and batched sprite text drawing.'
        files = @('font.odin')
    }
    @{
        id    = 'diagnostics'
        title = 'Diagnostics, Profiler & ImGui Inspector'
        desc  = 'Rolling FPS/CPU/update/draw/present timings, submission vs estimated-batch counters, memory stats, Host-owned F3 overlay & reload banners, and the Dear ImGui F4 inspector & dev-tool backend.'
        files = @('diagnostics.odin', 'inspector.odin', 'imgui_backend.odin')
    }
    @{
        id    = 'colors'
        title = 'Colors & Named Palette'
        desc  = 'RGBA Color type, hex/float/lighten/darken helpers, and 175+ standard XNA/MonoGame/CSS3/X11 and game-dev named color constants.'
        files = @('color.odin')
    }
    @{
        id    = 'math_tween'
        title = '2D Math Helpers & Tweening'
        desc  = 'Game-focused 2D vector, shortest-arc angle, exponential damp, spring, Rect, Color/HSV, and random helpers (math2d.odin) plus zero-allocation value Tween(T) and managed Tween_Group sequences built on core:math/ease (tween.odin).'
        files = @('math2d.odin', 'tween.odin')
    }
    @{
        id    = 'ldtk'
        title = 'LDtk Tilemap Importer'
        desc  = 'Zero-dependency LDtk 1.5.x (.ldtk / external .ldtkl) JSON loader with deduplicated tileset textures, batched layer drawing, typed entity custom fields, and greedy rectangle-merged collision AABBs.'
        files = @('ldtk.odin')
    }
    @{
        id    = 'particles'
        title = '2D Particle System'
        desc  = 'Fixed-capacity batched Particle_System, World & Local space continuous emitters, one-shot bursts, built-in Square/Circle/Soft_Glow visuals, flipbook/random-frame sprites, and .cfg prefabs.'
        files = @('particles.odin')
    }
)

function Parse-OdinFile {
    param([string]$FilePath, [string]$FileName)

    $lines = @(Get-Content -LiteralPath $FilePath)
    $symbols = [System.Collections.Generic.List[hashtable]]::new()
    $commentBuf = [System.Collections.Generic.List[string]]::new()

    $i = 0
    while ($i -lt $lines.Count) {
        $raw = $lines[$i]
        $trimmed = $raw.Trim()

        # Collect contiguous top-level doc comments (only when unindented).
        if ($raw -match '^//\s?(.*)$') {
            $commentBuf.Add($Matches[1])
            $i++
            continue
        }

        if ($trimmed.Length -eq 0) {
            $commentBuf.Clear()
            $i++
            continue
        }

        # Top-level declaration: Identifier :: ...
        if ($raw -match '^([A-Za-z_][A-Za-z0-9_]*)\s*::\s*(.*)$') {
            $name = $Matches[1]
            $rhs = $Matches[2].Trim()
            $startLine = $i + 1
            $docText = ($commentBuf -join "`n").Trim()
            $commentBuf.Clear()

            $kind = ''
            $sig = ''
            $body = ''

            if ($rhs -match '^(#force_inline\s+)?proc\b') {
                $kind = 'proc'
                $sigLines = [System.Collections.Generic.List[string]]::new()
                $j = $i
                while ($j -lt $lines.Count) {
                    $cur = $lines[$j]
                    $braceIdx = $cur.IndexOf('{')
                    if ($braceIdx -ge 0) {
                        $part = $cur.Substring(0, $braceIdx).TrimEnd()
                        if ($part.Length -gt 0) { $sigLines.Add($part) }
                        break
                    } else {
                        $sigLines.Add($cur.TrimEnd())
                    }
                    $j++
                }
                $sig = ($sigLines -join "`n").Trim()

                # Skip procedure body by brace depth.
                $depth = 0
                $started = $false
                while ($i -lt $lines.Count) {
                    $ln = $lines[$i]
                    foreach ($ch in $ln.ToCharArray()) {
                        if ($ch -eq '{') { $depth++; $started = $true }
                        elseif ($ch -eq '}') { $depth-- }
                    }
                    $i++
                    if ($started -and $depth -le 0) { break }
                }
            }
            elseif ($rhs -match '^(struct|union|enum)\b') {
                $kind = $Matches[1]
                $bodyLines = [System.Collections.Generic.List[string]]::new()
                $depth = 0
                $started = $false
                while ($i -lt $lines.Count) {
                    $ln = $lines[$i]
                    $bodyLines.Add($ln.TrimEnd())
                    foreach ($ch in $ln.ToCharArray()) {
                        if ($ch -eq '{') { $depth++; $started = $true }
                        elseif ($ch -eq '}') { $depth-- }
                    }
                    $i++
                    if ($started -and $depth -le 0) { break }
                }
                $sig = $raw.Trim()
                if ($bodyLines.Count -gt 1) {
                    $body = ($bodyLines -join "`n")
                }
            }
            elseif ($rhs -match '^distinct\b') {
                $kind = 'type'
                $sig = $raw.Trim()
                $i++
            }
            else {
                $kind = 'const'
                $sig = $raw.Trim()
                $i++
            }

            $symbols.Add(@{
                name      = $name
                kind      = $kind
                file      = $FileName
                line      = $startLine
                doc       = $docText
                signature = $sig
                body      = $body
            })
            continue
        }

        $commentBuf.Clear()
        $i++
    }

    return $symbols
}

$modulesOut = [System.Collections.Generic.List[hashtable]]::new()
$totalSymbols = 0

foreach ($mod in $ModuleDefs) {
    $modSymbols = [System.Collections.Generic.List[hashtable]]::new()
    foreach ($fn in $mod.files) {
        $fullPath = Join-Path $FrameworkDir $fn
        if (Test-Path -LiteralPath $fullPath -PathType Leaf) {
            foreach ($sym in (Parse-OdinFile -FilePath $fullPath -FileName $fn)) {
                $modSymbols.Add($sym)
                $totalSymbols++
            }
        }
    }

    $modulesOut.Add(@{
        id      = $mod.id
        title   = $mod.title
        desc    = $mod.desc
        files   = $mod.files
        symbols = $modSymbols
    })
}

$payload = @{
    generatedAt  = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm UTC')
    totalSymbols = $totalSymbols
    modules      = $modulesOut
}

$json = $payload | ConvertTo-Json -Depth 6
$outFile = Join-Path $DocsDir 'api-data.js'
Set-Content -LiteralPath $outFile -Value ("window.MONODIN_API = " + $json + ";`n") -Encoding UTF8
Write-Host "Generated $outFile ($totalSymbols framework symbols across $($modulesOut.Count) modules)."
