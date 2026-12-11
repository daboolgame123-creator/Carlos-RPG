[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$Godot,[Parameter(Mandatory=$true)][string]$OutputDir,[switch]$Visual)
$ErrorActionPreference='Stop'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$game=Join-Path $repo 'godot_game'
$out=[IO.Path]::GetFullPath($OutputDir)
if (Test-Path -LiteralPath $out) { throw 'Use new evidence folder' }
New-Item -ItemType Directory -Path $out | Out-Null
$isolated=Join-Path ([IO.Path]::GetTempPath()) ('Carlos-P5D-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $isolated | Out-Null
$previous=@{}
foreach ($key in @('APPDATA','LOCALAPPDATA','XDG_DATA_HOME','XDG_CONFIG_HOME','XDG_CACHE_HOME')) {
  $previous[$key]=[Environment]::GetEnvironmentVariable($key,'Process')
  $folder=Join-Path $isolated $key
  New-Item -ItemType Directory -Path $folder | Out-Null
  [Environment]::SetEnvironmentVariable($key,$folder,'Process')
}
. (Join-Path $PSScriptRoot 'p5a-log-policy.ps1')
$copies=[ordered]@{
  'verify_p5d_camera_corrected.gd'='lab_p5d_camera_corrected.gd'
}
$created=@()
try {
  $version=(& $Godot --version | Out-String).Trim()
  if ($LASTEXITCODE -ne 0 -or $version -notmatch '^4\.7\.2\.stable') { throw 'Wrong Godot version' }
  foreach ($name in $copies.Keys) {
    $dest=Join-Path $game $copies[$name]
    if ((Test-Path $dest) -or (Test-Path ($dest+'.uid'))) { throw 'Refusing overwrite' }
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination $dest
    $created+=$dest
  }
  Test-P5ALogPolicy -Output (Join-Path $out 'log-policy-self-test.json')
  & $Godot --headless --path $game --editor --import 2>&1 | Tee-Object -FilePath (Join-Path $out 'import.log') | Out-Null
  $code=$LASTEXITCODE
  $audit=Get-P5ALogAudit -Lines @(Get-Content -LiteralPath (Join-Path $out 'import.log')) -Marker '' -MaxLeaks 0
  $audit | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $out 'import-audit.json')
  if ($code -ne 0 -or -not $audit.passed) { throw "Import failure: $($audit.unexpected -join '; ')" }
  $log=Join-Path $out 'run.log'
  $displayArgs=@('--headless')
  $userArgs=@("--output=$out")
  if ($Visual) { $displayArgs=@('--windowed','--rendering-method','gl_compatibility','--rendering-driver','opengl3_angle','--audio-driver','Dummy','--resolution','960x540'); $userArgs+='--visual' }
  & $Godot --verbose @displayArgs --quit-after 1800 --fixed-fps 60 --path $game --script res://lab_p5d_camera_corrected.gd -- @userArgs 2>&1 | Tee-Object -FilePath $log | Where-Object { [string]$_ -match '^(CARLOS_|SCRIPT ERROR:|ERROR:|WARNING:)' }
  $code=$LASTEXITCODE
  $marker='CARLOS_P5D_CAMERA_CORRECTED_GATE'
  $lines=@(Get-Content -LiteralPath $log)
  $audit=Get-P5ALogAudit -Lines $lines -Marker $marker -MaxLeaks 5
  $audit | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $out 'log-audit.json') -Encoding utf8
  if ($code -ne 0 -or -not $audit.passed) { throw "P5D camera failed: $code $($audit.unexpected -join '; ')" }
  $proof=Get-Content -Raw -LiteralPath (Join-Path $out 'camera.json') | ConvertFrom-Json
  $gate=(@($lines | Where-Object { $_.StartsWith($marker+' ',[StringComparison]::Ordinal) })[0].Substring($marker.Length+1) | ConvertFrom-Json)
  if ($proof.checks -le 0 -or $gate.checks -ne $proof.checks -or $null -eq $proof.errors -or @($proof.errors).Count -ne 0 -or @($gate.errors).Count -ne 0 -or $proof.rows.Count -ne $(if ($Visual) { 10 } else { 6 }) -or $proof.visual -ne [bool]$Visual) { throw 'Incomplete diagnostic proof' }
  if ($Visual) {
    if ($proof.stills.Count -ne $proof.rows.Count) { throw 'Missing rendered stills' }
    foreach ($still in $proof.stills) {
      if ((Get-FileHash -LiteralPath (Join-Path $out ($still.tag+'.png')) -Algorithm SHA256).Hash.ToLowerInvariant() -ne $still.sha256) { throw 'Native still hash mismatch' }
    }
  }
  $head=(git -C $repo rev-parse HEAD).Trim()
  @{commit=$head;checks=$proof.checks;errors=@($proof.errors);unexpected_diagnostics=@($audit.unexpected);mode='corrected camera; all designed body envelopes visible';godot=$version} | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $out 'summary.json')
} finally {
  foreach ($p in $created) {
    Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath ($p+'.uid') -Force -ErrorAction SilentlyContinue
  }
  foreach ($key in $previous.Keys) { [Environment]::SetEnvironmentVariable($key,$previous[$key],'Process') }
  Remove-Item -LiteralPath $isolated -Recurse -Force -ErrorAction SilentlyContinue
  git -C $repo diff --exit-code HEAD -- godot_game
  if ($LASTEXITCODE -ne 0) { throw 'Tracked runtime mutation' }
}