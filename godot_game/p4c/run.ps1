param(
    [string]$Godot = (Join-Path $env:LOCALAPPDATA 'CarlosRPG/Tools/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe'),
    [switch]$Verify,
    [switch]$Headless,
    [switch]$ImportAssets
)
$ErrorActionPreference = 'Stop'
$project = Split-Path $PSScriptRoot -Parent
$repository = Split-Path $project -Parent
$scratch = Join-Path $repository '.pixel-qa/p4c'
$evidence = Join-Path $scratch 'evidence'
$localEngine = Join-Path $scratch ('engine/' + (Split-Path $Godot -Leaf))
New-Item -ItemType Directory -Force (Split-Path $localEngine -Parent), $evidence, (Join-Path $scratch 'user') | Out-Null
New-Item -ItemType File -Force (Join-Path (Split-Path $localEngine -Parent) '_sc_') | Out-Null
if (!(Test-Path -LiteralPath $localEngine) -or (Get-Item -LiteralPath $Godot).Length -ne (Get-Item -LiteralPath $localEngine).Length) {
    Copy-Item -LiteralPath $Godot -Destination $localEngine
}
if ($Godot.EndsWith('_console.exe')) {
    $nativeEngine = $Godot.Replace('_console.exe', '.exe')
    $localNative = Join-Path (Split-Path $localEngine -Parent) (Split-Path $nativeEngine -Leaf)
    if (!(Test-Path -LiteralPath $localNative)) { Copy-Item -LiteralPath $nativeEngine -Destination $localNative }
}
# Copying just the engine avoids the installed portable editor_data directory.
# All user:// logs/tests live in this workspace. This sample has no save writer.
$previousAppData = $env:APPDATA
$previousLocalAppData = $env:LOCALAPPDATA
try {
    $env:APPDATA = Join-Path $scratch 'user'
    $env:LOCALAPPDATA = Join-Path $scratch 'local-user'
    New-Item -ItemType Directory -Force $env:LOCALAPPDATA | Out-Null
    if ($ImportAssets -or !(Test-Path (Join-Path $project '.godot/imported'))) {
        & $localEngine --headless --path $project --editor --import --quit --log-file (Join-Path $scratch 'import.log')
        if ($LASTEXITCODE -ne 0) { throw 'Godot import failed' }
    }
    $arguments = @('--path', $project, '--log-file', (Join-Path $scratch 'run.log'), '--windowed', '--resolution', '1280x720')
    if ($Headless) { $arguments += '--headless' }
    if ($Verify) {
        $arguments += @('--script', 'res://p4c/verify.gd', '--', "--output=$evidence")
    } else {
        $arguments += 'res://p4c/p4c.tscn'
    }
    & $localEngine @arguments
    if ($LASTEXITCODE -ne 0) { throw "Godot exited with $LASTEXITCODE" }
    if (Select-String -Path (Join-Path $scratch 'run.log') -Pattern 'SCRIPT ERROR|Parse Error|Shader compilation failed' -Quiet) {
        throw 'Godot reported script/shader errors; inspect run.log'
    }
} finally {
    $env:APPDATA = $previousAppData
    $env:LOCALAPPDATA = $previousLocalAppData
}
