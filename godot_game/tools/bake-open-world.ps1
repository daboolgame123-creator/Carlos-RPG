[CmdletBinding()]
param([string]$GodotEditor = (Join-Path $env:LOCALAPPDATA 'CarlosRPG\Tools\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe'))
$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$root = Split-Path -Parent $project
$GodotEditor = (Resolve-Path -LiteralPath $GodotEditor).Path
$version = & $GodotEditor --version
if ($LASTEXITCODE -ne 0 -or $version -notlike '4.7.2.stable.*') { throw "Expected Godot 4.7.2.stable, received $version" }
$source = Join-Path $root 'tools/carlos-lab/bake_open_wind_seam.gd'
$name = 'open_world_bake_temporary.gd'
$copy = Join-Path $project "world/$name"
if ((Test-Path -LiteralPath $copy) -or (Test-Path -LiteralPath "$copy.uid")) { throw "Temporary baker already exists: $copy" }
try {
    Copy-Item -LiteralPath $source -Destination $copy
    & $GodotEditor --headless --path $project --editor --import
    if ($LASTEXITCODE -ne 0) { throw 'Godot import failed.' }
    & $GodotEditor --headless --path $project --script "res://world/$name" -- --candidate-open-wind-seam --candidate-three-seams --candidate-five-seams
    if ($LASTEXITCODE -ne 0) { throw 'Open-world bake failed.' }
} finally {
    if (Test-Path -LiteralPath $copy) { Remove-Item -LiteralPath $copy -Force }
    if (Test-Path -LiteralPath "$copy.uid") { Remove-Item -LiteralPath "$copy.uid" -Force }
}
& $GodotEditor --headless --path $project --script res://world/bake_central_west.gd -- --central-west
if ($LASTEXITCODE -ne 0) { throw 'Western terrain bake failed.' }
& $GodotEditor --headless --path $project --editor --import
if ($LASTEXITCODE -ne 0) { throw 'Baked terrain import failed.' }
Write-Host 'CARLOS_OPEN_WORLD_BAKE PASS: five regions, five joins'
