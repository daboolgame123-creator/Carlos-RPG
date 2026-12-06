param(
    [Parameter(Mandatory=$true)][string]$Package,
    [Parameter(Mandatory=$true)][ValidatePattern('^[0-9a-f]{40}$')][string]$ExpectedCommit
)
$ErrorActionPreference = 'Stop'
$directory = (Resolve-Path -LiteralPath $Package).Path
$manifest = Get-Content -LiteralPath (Join-Path $directory 'BUILD.json') -Raw | ConvertFrom-Json
if ($manifest.commit -cne $ExpectedCommit -or $manifest.executable -cne 'Carlos-RPG.exe') {
    throw 'The package does not match the requested 07B1 commit.'
}
$executable = Join-Path $directory 'Carlos-RPG.exe'
$actual = (Get-FileHash -LiteralPath $executable -Algorithm SHA256).Hash
if ($actual -ine $manifest.sha256) { throw 'Executable SHA256 mismatch.' }
$trial = Join-Path $env:TEMP ('Carlos-07B1-' + $ExpectedCommit.Substring(0,12))
New-Item -ItemType Directory -Force -Path $trial | Out-Null
Write-Host "Executable: $executable"
Write-Host "Commit: $ExpectedCommit"
Write-Host "SHA256: $actual"
Write-Host "Isolated saves: $trial\CarlosRPG\saves"
$previousAppData = $env:APPDATA
try {
    $env:APPDATA = $trial
    $process = Start-Process -FilePath $executable -WorkingDirectory $directory -PassThru
    Write-Host "Game process: $($process.Id)"
} finally {
    $env:APPDATA = $previousAppData
}
