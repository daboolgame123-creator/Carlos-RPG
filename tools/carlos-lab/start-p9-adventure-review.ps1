[CmdletBinding()]
param(
    [string] $Godot,
    [switch] $Import,
    [switch] $Smoke,
    [switch] $West,
    [switch] $Continue
)

$ErrorActionPreference = 'Stop'
$projectRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$godotProject = Join-Path $projectRoot 'godot_game'
$reviewRoot = Join-Path $projectRoot '.qa-review'
$reviewRoaming = Join-Path $reviewRoot 'roaming'
$reviewLocal = Join-Path $reviewRoot 'local'
$importLog = Join-Path $reviewRoot 'editor-import.log'

if (-not $Godot) {
    $bundled = Join-Path $reviewRoot 'bin/Godot_v4.7.2-stable_win64_console.exe'
    if (Test-Path -LiteralPath $bundled) { $Godot = $bundled }
    elseif ($env:GODOT_EDITOR) { $Godot = $env:GODOT_EDITOR }
    elseif (Get-Command godot -ErrorAction SilentlyContinue) { $Godot = (Get-Command godot).Source }
    else { throw 'Pass -Godot with the path to the Godot 4.7.2 Windows console executable.' }
}
$editor = (Resolve-Path -LiteralPath $Godot).Path
$null = New-Item -ItemType Directory -Force -Path $reviewRoaming, $reviewLocal
$previousRoaming = $env:APPDATA
$previousLocal = $env:LOCALAPPDATA

try {
    $env:APPDATA = $reviewRoaming
    $env:LOCALAPPDATA = $reviewLocal
    $version = & $editor --version
    if ($LASTEXITCODE -ne 0 -or $version -notmatch '^4\.7\.2\.stable') {
        throw "Expected Godot 4.7.2 stable. Found: $version"
    }
    Write-Host "Godot: $version"
    Write-Host "Review data: $reviewRoaming"
    if ($Import -or -not (Test-Path -LiteralPath (Join-Path $godotProject '.godot/imported'))) {
        $ErrorActionPreference = 'Continue'
        & $editor --headless --path $godotProject --editor --import *> $importLog
        $importStatus = $LASTEXITCODE
        $ErrorActionPreference = 'Stop'
        if ($importStatus -ne 0 -or (Select-String -LiteralPath $importLog -Pattern 'SCRIPT ERROR:|Parse Error:')) {
            throw "Godot import failed. See $importLog"
        }
    }
    $launchArgs = @('--path', $godotProject, '--rendering-method', 'gl_compatibility')
    if ($Smoke) { $launchArgs += @('--headless', '--quit-after', '20') }
    else { $launchArgs += '--windowed' }
    if ($West) {
        $launchArgs += 'res://world_authoring/central_west_test.tscn'
        if ($Continue) { $launchArgs += @('--', '--continue') }
    }
    $ErrorActionPreference = 'Continue'
    & $editor @launchArgs
    if ($LASTEXITCODE -ne 0) { throw "Godot exited with $LASTEXITCODE" }
} finally {
    $env:APPDATA = $previousRoaming
    $env:LOCALAPPDATA = $previousLocal
}
