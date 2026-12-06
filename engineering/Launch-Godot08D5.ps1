[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$expectedSource = 'dca966d4a2da83d09e6ffc881d2596d36079d917'
$expectedTree = 'fe1b382491661ecd1492cd7bd8c4e3f8e5012220'
$directory = $PSScriptRoot
$manifest = Get-Content -LiteralPath (Join-Path $directory 'BUILD.json') -Raw | ConvertFrom-Json
if ($manifest.verified_source -cne $expectedSource -or $manifest.game_tree -cne $expectedTree -or $manifest.executable -cne 'Carlos-RPG.exe') {
    throw 'Playtest package does not match the verified combat source.'
}
$exe = Join-Path $directory 'Carlos-RPG.exe'
$actual = (Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash
if ($actual -ine $manifest.sha256) { throw 'Executable SHA256 mismatch.' }
$trial = Join-Path $env:LOCALAPPDATA ('CarlosRPG-Playtests\08D5-' + $expectedSource.Substring(0,12))
New-Item -ItemType Directory -Force -Path $trial | Out-Null
$old = $env:APPDATA
try {
    $env:APPDATA = $trial
    Write-Host "Verified source: $expectedSource"
    Write-Host "Executable SHA256: $actual"
    Write-Host "Isolated saves: $trial\CarlosRPG\saves"
    $process = Start-Process -FilePath $exe -WorkingDirectory $directory -PassThru
    Write-Host "Game process: $($process.Id)"
} finally {
    $env:APPDATA = $old
}
