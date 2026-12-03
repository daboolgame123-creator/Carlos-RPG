[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$testRoot = Join-Path ([IO.Path]::GetTempPath()) ('Carlos-install-test-' + [Guid]::NewGuid().ToString('N'))
$install = Join-Path $testRoot 'Install'
$installer = Join-Path $PSScriptRoot 'install-local.ps1'
$source = Join-Path $testRoot 'replacement.exe'
$target = Join-Path $install 'Game\Carlos-RPG.exe'
$backup = Join-Path $install 'Previous\Carlos-RPG.exe'
New-Item -ItemType Directory -Path $testRoot | Out-Null

function Assert-Text([string]$Path, [string]$Expected) {
    if ([IO.File]::ReadAllText($Path) -ne $Expected) {
        throw "Unexpected contents in $Path"
    }
}

try {
    [IO.File]::WriteAllText($source, 'version-one')
    & $installer -Executable $source -InstallRoot $install -SkipShortcut
    Assert-Text $target 'version-one'
    $saved = Join-Path $testRoot 'PlayerData'
    New-Item -ItemType Directory -Path $saved | Out-Null
    $save = Join-Path $saved 'progress.json'
    [IO.File]::WriteAllText($save, '{"progress":7}')

    # A running executable or another reader can keep the file locked.
    $handle = [IO.File]::Open($target, 'Open', 'Read', 'None')
    $publisher = $null
    try {
        [IO.File]::WriteAllText($source, 'version-two')
        $publisher = Start-Process -FilePath 'powershell.exe' -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $installer),
            '-Executable', ('"{0}"' -f $source), '-InstallRoot', ('"{0}"' -f $install), '-SkipShortcut'
        ) -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $testRoot 'wait.log') -RedirectStandardError (Join-Path $testRoot 'wait.err')
        $null = $publisher.Handle
        $deadline = [DateTime]::UtcNow.AddSeconds(10)
        do {
            Start-Sleep -Milliseconds 100
            $waiting = Test-Path -LiteralPath (Join-Path $testRoot 'wait.log')
            if ($waiting) {
                $waiting = [bool](Select-String -LiteralPath (Join-Path $testRoot 'wait.log') -SimpleMatch 'Waiting for' -Quiet)
            }
        } until ($waiting -or $publisher.HasExited -or [DateTime]::UtcNow -gt $deadline)
        if (-not $waiting -or $publisher.HasExited -or (Test-Path -LiteralPath $backup)) {
            throw 'Installer did not wait for the locked executable.'
        }
    } finally {
        $handle.Dispose()
    }
    if (-not $publisher.WaitForExit(15000) -or $publisher.ExitCode -ne 0) {
        Get-Content -LiteralPath (Join-Path $testRoot 'wait.log'), (Join-Path $testRoot 'wait.err')
        throw "Waiting publisher failed with exit code $($publisher.ExitCode)."
    }
    Assert-Text $target 'version-two'
    Assert-Text $backup 'version-one'

    [IO.File]::WriteAllText($source, 'version-three')
    & $installer -Executable $source -InstallRoot $install -SkipShortcut
    Assert-Text $target 'version-three'
    Assert-Text $backup 'version-two'
    Assert-Text $save '{"progress":7}'

    $lock = [IO.File]::Open((Join-Path $install '.update.lock'), 'Open', 'ReadWrite', 'None')
    try {
        $rejected = $false
        try { & $installer -Executable $source -InstallRoot $install -SkipShortcut }
        catch { $rejected = $true }
        if (-not $rejected) { throw 'Concurrent publisher was accepted.' }
    } finally {
        $lock.Dispose()
    }
    Assert-Text $target 'version-three'
    Assert-Text $backup 'version-two'
    Write-Host 'CARLOS_INSTALL_TEST PASS: first install, locked-file wait, backup rotation, concurrent rejection, separate data.'
} finally {
    if ($publisher -and -not $publisher.HasExited) { $publisher.Kill() }
    $temporaryRoot = [IO.Path]::GetTempPath().TrimEnd([IO.Path]::DirectorySeparatorChar)
    if ([IO.Path]::GetDirectoryName($testRoot) -ne $temporaryRoot) {
        throw "Unexpected test directory $testRoot"
    }
    Remove-Item -LiteralPath $testRoot -Recurse -Force
}
