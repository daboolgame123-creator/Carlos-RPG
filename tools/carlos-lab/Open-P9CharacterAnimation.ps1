param(
    [string]$GodotPath,
    [ValidateSet('1280x720','640x360')]
    [string]$Resolution = '1280x720'
)

$ErrorActionPreference = 'Stop'
$project = Join-Path (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path 'godot_game'
if (-not $GodotPath) {
    $command = Get-Command godot -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command) {
        $GodotPath = $command.Source
    } else {
        $GodotPath = Join-Path $HOME 'Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe'
    }
}
if (-not (Test-Path -LiteralPath $GodotPath -PathType Leaf)) {
    throw 'Pass the Godot 4.7.2 Windows console executable with -GodotPath.'
}
& $GodotPath --headless --path $project --editor --import
if ($LASTEXITCODE -ne 0) { throw 'Godot import failed.' }
& $GodotPath --path $project --windowed --resolution $Resolution res://world_authoring/character_animation/lab.tscn
if ($LASTEXITCODE -ne 0) { throw 'Godot lab failed.' }
