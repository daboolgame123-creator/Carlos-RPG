[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Executable,
    [string]$InstallRoot = (Join-Path $env:LOCALAPPDATA 'CarlosRPG'),
    [switch]$SkipShortcut
)

$ErrorActionPreference = 'Stop'
$Executable = (Resolve-Path -LiteralPath $Executable).Path
$InstallRoot = [IO.Path]::GetFullPath($InstallRoot)
$gameDirectory = Join-Path $InstallRoot 'Game'
$previousDirectory = Join-Path $InstallRoot 'Previous'
$target = Join-Path $gameDirectory 'Carlos-RPG.exe'
$backup = Join-Path $previousDirectory 'Carlos-RPG.exe'
if ($Executable -eq $target) { throw 'Build the replacement outside the running game directory.' }

New-Item -ItemType Directory -Force -Path $gameDirectory, $previousDirectory | Out-Null
$lock = $null
$staged = $null
try {
    # One publisher owns the replacement and backup at a time.
    $lock = [IO.File]::Open((Join-Path $InstallRoot '.update.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
    $staged = Join-Path $gameDirectory ('update-' + [Guid]::NewGuid().ToString('N') + '.exe')
    Copy-Item -LiteralPath $Executable -Destination $staged
    $expectedHash = (Get-FileHash -LiteralPath $Executable -Algorithm SHA256).Hash
    if ((Get-FileHash -LiteralPath $staged -Algorithm SHA256).Hash -ne $expectedHash) {
        throw 'Staged executable checksum mismatch.'
    }

    if (-not $SkipShortcut) {
        $desktop = [Environment]::GetFolderPath('Desktop')
        $shell = New-Object -ComObject WScript.Shell
        $shortcut = $shell.CreateShortcut((Join-Path $desktop 'Carlos RPG.lnk'))
        $shortcut.TargetPath = $target
        $shortcut.WorkingDirectory = $gameDirectory
        $shortcut.IconLocation = "$target,0"
        $shortcut.Description = 'Carlos RPG'
        $shortcut.Save()
    }

    $waiting = $false
    while ($true) {
        $running = @(Get-Process -Name 'Carlos-RPG' -ErrorAction SilentlyContinue |
            Where-Object { $_.Path -eq $target })
        if ($running.Count -gt 0) {
            if (-not $waiting) {
                Write-Host 'Update ready. Waiting for Carlos RPG to close.'
                $waiting = $true
            }
            Start-Sleep -Seconds 1
            continue
        }
        try {
            if (Test-Path -LiteralPath $target) {
                # Check sharing again, then replace atomically. A relaunch races safely
                # into the sharing-violation retry while the previous file stays intact.
                $handle = [IO.File]::Open($target, 'Open', 'ReadWrite', 'None')
                $handle.Dispose()
                [IO.File]::Replace($staged, $target, $backup, $true)
            } else {
                [IO.File]::Move($staged, $target)
            }
            $staged = $null
            break
        } catch [IO.IOException] {
            $code = $_.Exception.HResult -band 0xffff
            if ($code -notin @(32, 33)) { throw }
            if (-not $waiting) {
                Write-Host 'Update ready. Waiting for the executable to be released.'
                $waiting = $true
            }
            Start-Sleep -Seconds 1
        }
    }
    Write-Host "Installed Carlos RPG at $target"
    if (Test-Path -LiteralPath $backup) { Write-Host "Previous executable at $backup" }
} finally {
    if ($staged -and (Test-Path -LiteralPath $staged)) {
        Remove-Item -LiteralPath $staged -Force
    }
    if ($lock) { $lock.Dispose() }
}
