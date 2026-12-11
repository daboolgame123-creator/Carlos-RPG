# Run only in a disposable checkout; never point at the installed game.
[CmdletBinding()]
param(
  [Parameter(Mandatory=$true)][string]$Godot,
  [Parameter(Mandatory=$true)][string]$OutputDir
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$game = Join-Path $repo 'godot_game'
$Godot = (Resolve-Path -LiteralPath $Godot).Path
$out = [IO.Path]::GetFullPath($OutputDir)
if (Test-Path -LiteralPath $out) { throw 'Use a fresh evidence directory' }
New-Item -ItemType Directory -Path $out | Out-Null
$isolated = Join-Path ([IO.Path]::GetTempPath()) ('Carlos-P5A-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $isolated | Out-Null
$previous = @{}
foreach ($name in @('APPDATA','LOCALAPPDATA','XDG_DATA_HOME','XDG_CONFIG_HOME','XDG_CACHE_HOME')) {
  $previous[$name] = [Environment]::GetEnvironmentVariable($name,'Process')
  $target = Join-Path $isolated $name
  New-Item -ItemType Directory -Path $target | Out-Null
  [Environment]::SetEnvironmentVariable($name,$target,'Process')
}
$copies = [ordered]@{
  'verify_p5a_movement.gd' = 'lab_p5a_movement.gd'
  'verify_pursuit_e2_matrix.gd' = 'lab_pursuit_e2_matrix.gd'
  'verify_forest_pursuit_e2.gd' = 'lab_forest_e2_parent.gd'
  'verify_pursuit_e2b_diagnostic.gd' = 'lab_pursuit_e2b_diagnostic.gd'
}
$created = @()
$summary = @()
function Invoke-GodotCase([string]$script,[string]$case,[string]$json,[int]$minimum) {
  $folder = Join-Path $out $case
  New-Item -ItemType Directory -Path $folder | Out-Null
  $log = Join-Path $folder 'run.log'
  & $Godot --headless --fixed-fps 60 --path $game --script "res://$script" -- "--output=$folder" 2>&1 | Tee-Object -FilePath $log
  if ($LASTEXITCODE -ne 0) { throw "$case failed: $LASTEXITCODE" }
  $proof = Get-Content -Raw -LiteralPath (Join-Path $folder $json) | ConvertFrom-Json
  if ($null -eq $proof.checks -or $proof.checks -lt $minimum -or $null -eq $proof.errors -or @($proof.errors).Count -ne 0) { throw "$case incomplete or errors" }
  $script:summary += [ordered]@{case=$case;checks=$proof.checks;errors=@($proof.errors);report="$case/$json"}
  return
}
try {
  $version = (& $Godot --version | Out-String).Trim()
  if ($LASTEXITCODE -ne 0 -or $version -notmatch '^4\.7\.2\.stable') { throw "Unexpected Godot version: $version" }
  $dirty = @(git -C $repo status --porcelain --untracked-files=no -- godot_game)
  if ($LASTEXITCODE -ne 0 -or $dirty.Count -ne 0) { throw 'Require clean tracked game files before lab' }
  foreach ($source in $copies.Keys) {
    $destination = Join-Path $game $copies[$source]
    if ((Test-Path -LiteralPath $destination) -or (Test-Path -LiteralPath ($destination+'.uid'))) { throw "Refusing to overwrite $destination" }
  }
  foreach ($source in $copies.Keys) {
    $destination = Join-Path $game $copies[$source]
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $source) -Destination $destination
    $created += $destination
  }
  & $Godot --headless --path $game --editor --import 2>&1 | Tee-Object -FilePath (Join-Path $out 'import.log')
  if ($LASTEXITCODE -ne 0) { throw 'Godot import failed' }
  Invoke-GodotCase 'lab_p5a_movement.gd' 'movement' 'p5a-baseline.json' 1
  Invoke-GodotCase 'lab_pursuit_e2_matrix.gd' 'e2a-matrix' 'pursuit-candidate.json' 1
  Invoke-GodotCase 'lab_forest_e2_parent.gd' 'e2a-native' 'forest-e2-trace.json' 1
  Invoke-GodotCase 'lab_pursuit_e2b_diagnostic.gd' 'e2b' 'e2b-trace.json' 1
  Invoke-GodotCase 'verify_combat_resources.gd' 'resources' 'resources.json' 1
  Invoke-GodotCase 'verify_player_dodge.gd' 'dodge' 'dodge.json' 1
  $m = Get-Content -Raw -LiteralPath (Join-Path $out 'movement/p5a-baseline.json') | ConvertFrom-Json
  $a = Get-Content -Raw -LiteralPath (Join-Path $out 'e2a-matrix/pursuit-candidate.json') | ConvertFrom-Json
  $n = Get-Content -Raw -LiteralPath (Join-Path $out 'e2a-native/forest-e2-trace.json') | ConvertFrom-Json
  $b = Get-Content -Raw -LiteralPath (Join-Path $out 'e2b/e2b-trace.json') | ConvertFrom-Json
  if ($m.movement.Count -ne 10 -or $m.corridors.Count -ne 30 -or $a.cases.Count -ne 30 -or $n.cases.Count -ne 8 -or $n.checkpoints.Count -ne 2 -or $b.recovery.Count -ne 6 -or $b.return.Count -ne 4 -or $b.rect42.Count -ne 2) { throw 'Incomplete baseline case matrix' }
  $commit = (git -C $repo rev-parse HEAD).Trim()
  if ($LASTEXITCODE -ne 0) { throw 'Cannot identify HEAD' }
  $product = (git -C $repo rev-parse HEAD:godot_game).Trim()
  if ($LASTEXITCODE -ne 0) { throw 'Cannot identify product tree' }
  $report = [ordered]@{schema=1;commit=$commit;product_tree=$product;godot=$version;groups=$summary;checks=($summary | Measure-Object -Property checks -Sum).Sum;method='fixed 60 Hz, synthetic isolated saves, no runtime changes'}
  $report | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $out 'summary.json') -Encoding utf8
  Write-Host ('CARLOS_P5A_GATE ' + ($report | ConvertTo-Json -Depth 10 -Compress))
} finally {
  foreach ($path in $created) {
    Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath ($path+'.uid') -Force -ErrorAction SilentlyContinue
  }
  foreach ($name in $previous.Keys) { [Environment]::SetEnvironmentVariable($name,$previous[$name],'Process') }
  Remove-Item -LiteralPath $isolated -Recurse -Force -ErrorAction SilentlyContinue
  git -C $repo diff --exit-code HEAD -- godot_game
  if ($LASTEXITCODE -ne 0) { throw 'Unexpected tracked game mutation' }
}
