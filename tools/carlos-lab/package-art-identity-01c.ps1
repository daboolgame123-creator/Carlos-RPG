param(
    [Parameter(Mandatory)][string] $OutputDir,
    [Parameter(Mandatory)][string] $GodotDirectory,
    [Parameter(Mandatory)][string] $GodotLicenseDirectory
)

$ErrorActionPreference = 'Stop'
$source = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$output = [IO.Path]::GetFullPath($OutputDir)
if (Test-Path -LiteralPath $output) { throw "Choose a new output directory: $output" }
$head = git -C $source rev-parse HEAD
if ($LASTEXITCODE -ne 0) { throw 'Unable to resolve the Windows release head' }
$runtime = New-Item -ItemType Directory -Path (Join-Path $output 'Engine') -Force
$archive = Join-Path $output 'project.tar'
git -C $source archive --format=tar "--output=$archive" $head godot_game
if ($LASTEXITCODE -ne 0) { throw 'Unable to archive the release project' }
tar.exe -xf $archive -C $output
if ($LASTEXITCODE -ne 0) { throw 'Unable to extract the release project' }
Remove-Item -LiteralPath $archive
Rename-Item -LiteralPath (Join-Path $output 'godot_game') -NewName 'Game'
$project = Join-Path $output 'Game/project.godot'
(Get-Content -LiteralPath $project -Raw).Replace('run/main_scene="res://game.tscn"', 'run/main_scene="res://world/art_identity/play.tscn"') |
    Set-Content -LiteralPath $project -Encoding utf8
foreach ($name in @('Godot_v4.7.2-stable_win64.exe', 'Godot_v4.7.2-stable_win64_console.exe')) {
    Copy-Item -LiteralPath (Join-Path $GodotDirectory $name) -Destination $runtime.FullName
}
foreach ($name in @('GODOT_LICENSE.txt', 'GODOT_COPYRIGHT.txt')) {
    Copy-Item -LiteralPath (Join-Path $GodotLicenseDirectory $name) -Destination $runtime.FullName
}
Set-Content -LiteralPath (Join-Path $output 'REVISION.txt') -Value $head -Encoding ascii
@'
@echo off
setlocal
set "APPDATA=%~dp0UserData"
set "LOCALAPPDATA=%APPDATA%"
if not exist "%APPDATA%\CarlosRPG-P8-World-Authoring" mkdir "%APPDATA%\CarlosRPG-P8-World-Authoring"
if not exist "%~dp0Game\.godot\imported" (
  echo Preparing Carlos RPG assets. See UserData\import.log for details.
  "%~dp0Engine\Godot_v4.7.2-stable_win64_console.exe" --headless --audio-driver Dummy --path "%~dp0Game" --editor --import > "%APPDATA%\import.log" 2>&1
  if errorlevel 1 (
    echo Import failed. See UserData\import.log.
    pause
    exit /b 1
  )
)
start "" "%~dp0Engine\Godot_v4.7.2-stable_win64.exe" --rendering-method gl_compatibility --rendering-driver opengl3_angle --path "%~dp0Game"
'@ | Set-Content -LiteralPath (Join-Path $output 'Play-Carlos.cmd') -Encoding ascii
@'
@echo off
setlocal
set "APPDATA=%~dp0UserData"
set "LOCALAPPDATA=%APPDATA%"
if not exist "%APPDATA%" mkdir "%APPDATA%"
start "" "%~dp0Engine\Godot_v4.7.2-stable_win64.exe" --rendering-method gl_compatibility --rendering-driver opengl3_angle --path "%~dp0Game" --editor res://world/art_identity/placements.tscn
'@ | Set-Content -LiteralPath (Join-Path $output 'Edit-Carlos.cmd') -Encoding ascii
Write-Host "Packaged $head at $output"
