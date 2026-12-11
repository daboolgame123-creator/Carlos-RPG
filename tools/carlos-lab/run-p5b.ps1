# Run only in a disposable checkout; never point at the installed game.
[CmdletBinding()]
param(
  [Parameter(Mandatory=$true)][string]$Godot,
  [Parameter(Mandatory=$true)][string]$OutputDir,
  [Parameter(Mandatory=$true)][string]$BaselineDir
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$game = Join-Path $repo 'godot_game'
$Godot = (Resolve-Path -LiteralPath $Godot).Path
$out = [IO.Path]::GetFullPath($OutputDir)
if (Test-Path -LiteralPath $out) { throw 'Use a fresh evidence directory' }
New-Item -ItemType Directory -Path $out | Out-Null
$isolated = Join-Path ([IO.Path]::GetTempPath()) ('Carlos-P5B-'+[guid]::NewGuid().ToString('N'))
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
  'verify_pursuit_e2b_diagnostic.gd' = 'lab_p5b_e2b_parent.gd'
  'verify_p5b_recovery.gd' = 'lab_p5b_recovery.gd'
}
$created = @()
$summary = @()
. (Join-Path $PSScriptRoot 'p5a-log-policy.ps1')
function Invoke-GodotCase([string]$script,[string]$case,[string]$json,[int]$expected,[string]$marker,[int]$maxLeaks) {
  $folder = Join-Path $out $case
  New-Item -ItemType Directory -Path $folder | Out-Null
  $log = Join-Path $folder 'run.log'
  & $Godot --verbose --headless --fixed-fps 60 --path $game --script "res://$script" -- "--output=$folder" 2>&1 | Tee-Object -FilePath $log | Where-Object { [string]$_ -match '^(CARLOS_|ERROR:|SCRIPT ERROR:|WARNING:|Leaked instance:|Resource still in use:|Godot Engine)' }
  $exitCode = $LASTEXITCODE
  $lines = @(Get-Content -LiteralPath $log)
  $audit = Get-P5ALogAudit -Lines $lines -Marker $marker -MaxLeaks $maxLeaks
  $audit | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $folder 'log-audit.json') -Encoding utf8
  if ($exitCode -ne 0) { throw "$case failed: $exitCode" }
  if (-not $audit.passed) { throw "$case unexpected engine diagnostics: $($audit.unexpected -join '; ')" }
  $proof = Get-Content -Raw -LiteralPath (Join-Path $folder $json) | ConvertFrom-Json
  $gateLine = @($lines | Where-Object { $_.StartsWith($marker+' ',[StringComparison]::Ordinal) })
  if ($gateLine.Count -ne 1) { throw "$case missing final gate" }
  $gate = $gateLine[0].Substring($marker.Length+1) | ConvertFrom-Json
  if ($null -eq $proof.checks -or (($expected -gt 0 -and $proof.checks -ne $expected) -or $proof.checks -le 0) -or $null -eq $proof.errors -or @($proof.errors).Count -ne 0 -or $gate.checks -ne $proof.checks -or $null -eq $gate.errors -or @($gate.errors).Count -ne 0) { throw "$case incomplete, inconsistent or errors" }
  $script:summary += [ordered]@{case=$case;checks=[long]$proof.checks;errors=@($proof.errors);report="$case/$json";log_audit="$case/log-audit.json";inherited_exit_objects=$audit.reported_leaks;inherited_audio_resources=$audit.combat_audio_resources;verbose_orphan_path_diagnostics=$audit.verbose_orphan_path_diagnostics;unexpected_diagnostics=@($audit.unexpected)}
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
  Test-P5ALogPolicy -Output (Join-Path $out 'log-policy-self-test.json')
  & $Godot --headless --path $game --editor --import 2>&1 | Tee-Object -FilePath (Join-Path $out 'import.log')
  $importExit = $LASTEXITCODE
  $importAudit = Get-P5ALogAudit -Lines @(Get-Content -LiteralPath (Join-Path $out 'import.log')) -Marker '' -MaxLeaks 0
  $importAudit | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $out 'import-audit.json') -Encoding utf8
  if ($importExit -ne 0 -or -not $importAudit.passed) { throw "Godot import failed or unexpected diagnostics: $($importAudit.unexpected -join '; ')" }
  Invoke-GodotCase 'lab_p5a_movement.gd' 'movement' 'p5a-baseline.json' 196 'CARLOS_P5A_BASELINE' 11
  Invoke-GodotCase 'lab_pursuit_e2_matrix.gd' 'e2a-matrix' 'pursuit-candidate.json' 0 'CARLOS_PURSUIT_CANDIDATE_GATE' 0
  Invoke-GodotCase 'lab_forest_e2_parent.gd' 'e2a-native' 'forest-e2-trace.json' 0 'CARLOS_FOREST_E2_GATE' 12
  Invoke-GodotCase 'lab_p5b_recovery.gd' 'recovery' 'p5b-recovery.json' 0 'CARLOS_P5B_RECOVERY_GATE' 0
  Invoke-GodotCase 'verify_combat_resources.gd' 'resources' 'resources.json' 167 'CARLOS_COMBAT_RESOURCES' 20
  Invoke-GodotCase 'verify_player_dodge.gd' 'dodge' 'dodge.json' 91 'CARLOS_PLAYER_DODGE' 14
  function Read-Proof([string]$folder,[string]$file) {
    return (Get-Content -Raw -LiteralPath (Join-Path $folder $file) | ConvertFrom-Json)
  }
  function Assert-Trace([string]$before,[string]$after,[string]$label) {
    $a = (Read-Proof $BaselineDir $before).trace | ConvertTo-Json -Depth 30 -Compress
    $b = (Read-Proof $out $after).trace | ConvertTo-Json -Depth 30 -Compress
    if ($a -cne $b) { throw "Unaffected control diverged: $label" }
  }
  $baseline = Read-Proof $BaselineDir 'summary.json'
  if ($baseline.commit -ne '3df4c771947b67b2fb2df3216183b09597fbcac3' -or $baseline.checks -ne 3541 -or $baseline.unexpected_diagnostics -ne 0) { throw 'Wrong historical P5A baseline' }
  $m = Read-Proof $out 'movement/p5a-baseline.json'
  $a = Read-Proof $out 'e2a-matrix/pursuit-candidate.json'
  $n = Read-Proof $out 'e2a-native/forest-e2-trace.json'
  $b = Read-Proof $out 'recovery/p5b-recovery.json'
  $old = Read-Proof $BaselineDir 'e2b/e2b-trace.json'
  if ($m.movement.Count -ne 10 -or $m.corridors.Count -ne 30 -or $a.cases.Count -ne 30 -or $a.cases_with_occlusion -ne 12 -or $n.cases.Count -ne 8 -or $n.retained_cases -ne 8 -or $n.checkpoints.Count -ne 2 -or @($n.checkpoints | Where-Object exact -eq $true).Count -ne 2 -or $b.cases.Count -ne 9) { throw 'Incomplete P5B recovery matrix' }
  $controls=0
  foreach ($row in $a.cases) {
    if ($row.policy -in @('open','unseen','retreat')) {
      $file='e2a-matrix/'+$row.kind+'-'+$row.policy+'.json'
      Assert-Trace $file $file $file
      $controls++
    } elseif ($row.search_ticks -le 0 -or $row.first_search.tick -ne 10) { throw 'Original first occlusion no longer retained' }
  }
  if ($controls -ne 18) { throw 'Incomplete matrix controls' }
  foreach ($kind in @('slime','goblin','armored')) {
    $before=@($old.recovery | Where-Object { $_.kind -eq $kind -and $_.cover })[0]
    $after=@($b.cases | Where-Object { $_.kind -eq $kind -and $_.cover -and -not $_.quick_return })[0]
    $quick=@($b.cases | Where-Object { $_.kind -eq $kind -and $_.quick_return })[0]
    if ($null -eq $before.first_drop.tick -or $null -ne $after.first_drop.tick -or $after.retained_ticks -le 0 -or $after.expired_ticks -le 0 -or $null -eq $quick.first_reacquire.tick -or $before.impact_tick -ne $after.impact_tick -or $before.first_occlusion.tick -ne $after.first_occlusion.tick -or $after.damage_on_blocked_tick -ne 0 -or $quick.damage_on_blocked_tick -ne 0) { throw "Recovery root cause not resolved: $kind" }
    Assert-Trace "e2b/recovery-$kind-open.json" "recovery/recovery-$kind-open.json" "recovery $kind open"
    $controls++
  }
  foreach ($file in @('movement/p5a-baseline.json','resources/resources.json','dodge/dodge.json')) {
    $before = Read-Proof $BaselineDir $file | ConvertTo-Json -Depth 30 -Compress
    $after = Read-Proof $out $file | ConvertTo-Json -Depth 30 -Compress
    if ($before -cne $after) { throw "Unrelated physical baseline diverged: $file" }
    $controls++
  }
  [long]$total=0
  foreach ($group in $summary) { $total += [long]$group['checks'] }
  if ($summary.Count -ne 6 -or $total -le 0 -or $controls -ne 24) { throw 'Incomplete candidate gate' }
  $commit=(git -C $repo rev-parse HEAD).Trim()
  if ($LASTEXITCODE -ne 0) { throw 'Cannot identify HEAD' }
  $report=[ordered]@{schema=1;stage='P5B1';commit=$commit;base=$baseline.commit;godot=$version;groups=$summary;checks=$total;historical_checks=3541;controls=$controls;recovery_cases=9;resolved_original_drops=3;early_reappearances=3;disk_checkpoints=2;unexpected_diagnostics=0;log_policy_cases=25}
  $report | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath (Join-Path $out 'summary.json') -Encoding utf8
  Write-Host ('CARLOS_P5B1_GATE ' + ($report | ConvertTo-Json -Depth 12 -Compress))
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
