param([ValidateSet('Debug','Release')][string]$Configuration = 'Debug')

. "$PSScriptRoot/common.ps1"

$tools = Get-OdinToolchain
& "$PSScriptRoot/shader-build.ps1" -Configuration $Configuration

$output = Get-BuildDirectory $Configuration
New-Item -ItemType Directory -Force -Path $output | Out-Null

$arguments = @(
    'build'
    (Join-Path $ProjectRoot 'examples/rendering')
    "-out:$(Join-Path $output 'rendering.exe')"
    "-target:$($Toolchain.target)"
    '-vet'
    '-strict-style'
)
if ($Configuration -eq 'Debug') {
    $arguments += '-debug'
} else {
    $arguments += '-o:speed'
}

Invoke-Checked $tools.Odin $arguments
Copy-Item -LiteralPath $tools.Sdl -Destination (Join-Path $output 'SDL3.dll') -Force
Write-Host "Built $Configuration renderer example."
