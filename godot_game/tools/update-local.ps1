[CmdletBinding()]
param(
    [string]$GodotEditor = (Join-Path $env:LOCALAPPDATA 'CarlosRPG\Tools\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe'),
    [string]$InstallRoot = (Join-Path $env:LOCALAPPDATA 'CarlosRPG'),
    [switch]$SkipShortcut
)

$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$GodotEditor = (Resolve-Path -LiteralPath $GodotEditor).Path
$version = & $GodotEditor --version
if ($LASTEXITCODE -ne 0 -or $version -notlike '4.7.2.stable.*') {
    throw "Expected Godot 4.7.2.stable, received $version"
}

$build = Join-Path ([IO.Path]::GetTempPath()) ('Carlos-build-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $build | Out-Null
try {
    & $GodotEditor --headless --path $project --editor --import --log-file (Join-Path $build 'import.log')
    if ($LASTEXITCODE -ne 0) { throw 'Godot import failed.' }
    $executable = Join-Path $build 'Carlos-RPG.exe'
    & $GodotEditor --headless --path $project --export-release 'Windows Desktop' $executable --log-file (Join-Path $build 'export.log')
    if ($LASTEXITCODE -ne 0) { throw 'Windows export failed.' }

    $log = Join-Path $build 'verify.log'
    $test = Start-Process -FilePath $executable -ArgumentList @(
        '--headless', '--fixed-fps', '60', '--log-file', ('"{0}"' -f $log), '--', '--verify'
    ) -WindowStyle Hidden -PassThru
    if (-not $test.WaitForExit(60000)) {
        $test.Kill()
        throw "Export verification timed out. See $log"
    }
    if ($test.ExitCode -ne 0 -or -not (Select-String -LiteralPath $log -SimpleMatch 'CARLOS_VERIFY PASS' -Quiet)) {
        if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log | Write-Host }
        throw "Export verification failed. See $log"
    }

    Select-String -LiteralPath $log -SimpleMatch 'CARLOS_VERIFY_HUD','CARLOS_VERIFY PASS' | ForEach-Object { Write-Host $_.Line }
    $arguments = @{
        Executable = $executable
        InstallRoot = $InstallRoot
        SkipShortcut = $SkipShortcut
    }
    & (Join-Path $PSScriptRoot 'install-local.ps1') @arguments
} catch {
    Write-Warning "Build files retained at $build"
    throw
}
$temporaryRoot = [IO.Path]::GetTempPath().TrimEnd([IO.Path]::DirectorySeparatorChar)
if ([IO.Path]::GetDirectoryName($build) -ne $temporaryRoot) {
    throw "Unexpected build directory $build"
}
Remove-Item -LiteralPath $build -Recurse -Force
