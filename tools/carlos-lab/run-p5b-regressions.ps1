# Cumulative historical suites, not a replacement for the strict P5A/P5B gate.
[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$Godot,[Parameter(Mandatory=$true)][string]$OutputDir,[ValidateRange(0,2)][int]$Partition)
$ErrorActionPreference='Stop'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$game=Join-Path $repo 'godot_game'
$manifest=Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'p5b-regression-contract.json') | ConvertFrom-Json
if ($manifest.suites.Count -ne 42) { throw 'Historical suite contract incomplete' }
. (Join-Path $PSScriptRoot 'p5a-log-policy.ps1')
$out=[IO.Path]::GetFullPath($OutputDir)
New-Item -ItemType Directory -Path $out | Out-Null
$isolated=Join-Path ([IO.Path]::GetTempPath()) ('Carlos-P5B-regression-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $isolated | Out-Null
$previous=@{}
foreach ($key in @('APPDATA','LOCALAPPDATA','XDG_DATA_HOME','XDG_CONFIG_HOME','XDG_CACHE_HOME')) {
  $previous[$key]=[Environment]::GetEnvironmentVariable($key,'Process')
  $dir=Join-Path $isolated $key
  New-Item -ItemType Directory -Path $dir | Out-Null
  [Environment]::SetEnvironmentVariable($key,$dir,'Process')
}
function Audit-HistoricalSuite([string[]]$Lines,$Suite,[int]$FinalIndex) {
  $bad=[System.Collections.Generic.List[string]]::new()
  $objects=0; $objectWarnings=0; $resources=0; $area=0; $canvas=0
  $guard=@{}
  for ($i=0;$i -lt $Lines.Count;$i++) {
    $line=$Lines[$i]
    if ($line -notmatch '^(?:SCRIPT ERROR|ERROR|WARNING|FATAL(?: ERROR)?|Parse Error):') { continue }
    if ($i -gt $FinalIndex -and $FinalIndex -ge 0) {
      if ($line -match '^WARNING: (\d+) ObjectDB instances were leaked at exit \(run with .+ for details\)\.$' -and [int]$Matches[1] -le $Suite.max_exit_objects -and $Suite.max_exit_objects -gt 0) {
        $objects+=[int]$Matches[1]; $objectWarnings++; continue
      }
      if ($line -ceq 'ERROR: 1 resources still in use at exit (run with --verbose for details).' -and $Suite.max_exit_objects -gt 0) { $resources++; continue }
      if ($Suite.legacy_archer_rid -and $line -ceq "ERROR: 1 RID allocations of type 'P11GodotArea2D' were leaked at exit.") { $area++; continue }
      if ($Suite.legacy_archer_rid -and $line -ceq 'WARNING: 1 RID of type "CanvasItem" was leaked.') { $canvas++; continue }
    }
    # Legacy guard test releases controls before actual registration.
    # Exact messages + native source + test-only backtrace, <=2 per action.
    if ($Suite.legacy_guard_input -and $i -lt $FinalIndex -and $line -match '^ERROR: The InputMap action "(guard|run|move_left|move_right|move_up|move_down)" doesn''t exist\.(?: Did you mean "ui_(left|right|up|down)"\?)?$') {
      $action=$Matches[1]
      $suffix=if ($action.StartsWith('move_')) { ' Did you mean "ui_'+$action.Substring(5)+'"?' } else { '' }
      $expected='ERROR: The InputMap action "'+$action+'" doesn''t exist.'+$suffix
      if ($line -ceq $expected -and ($i+4) -lt $Lines.Count -and $Lines[$i+1] -ceq 'at: action_release (core/input/input.cpp:1429)' -and $Lines[$i+2] -ceq 'GDScript backtrace (most recent call first):' -and $Lines[$i+3] -ceq '[0] release_controls (res://verify_player_guard.gd:8)' -and $Lines[$i+4] -cin @('[1] run (res://verify_player_guard.gd:381)','[1] spear_intercept_input (res://verify_player_guard.gd:321)')) {
        $key=$action+'|'+$Lines[$i+4]
        $guard[$key]=1+[int]$guard[$key]
        if ($guard[$key] -le 1) { continue }
      }
    }
    $bad.Add($line)
  }
  if ($objectWarnings -gt 1 -or $resources -gt 1 -or $area -gt 1 -or $canvas -gt 1 -or $objects -gt $Suite.max_exit_objects -or (($resources -gt 0) -ne ($objectWarnings -gt 0))) { $bad.Add('Inherited diagnostic count/signature exceeded historical suite') }
  [int]$guardCount=0
  foreach ($value in $guard.Values) { $guardCount+=[int]$value }
  if ($guardCount -gt 12) { $bad.Add('Historical guard diagnostic count exceeded') }
  return [pscustomobject]@{exit_objects=$objects;resource_errors=$resources;guard_input_errors=$guardCount;area_rid=$area;canvas_rid=$canvas;unexpected=@($bad.ToArray())}
}
try {
  $version=(& $Godot --version | Out-String).Trim()
  if ($LASTEXITCODE -ne 0 -or $version -notmatch '^4\.7\.2\.stable') { throw 'Incorrect Godot version' }
  $dirty=@(git -C $repo status --porcelain --untracked-files=no -- godot_game)
  if ($LASTEXITCODE -ne 0 -or $dirty.Count -ne 0) { throw 'Dirty game checkout' }
  & $Godot --headless --path $game --editor --import 2>&1 | Tee-Object -FilePath (Join-Path $out 'import.log') | Out-Null
  $code=$LASTEXITCODE
  $importAudit=Get-P5ALogAudit -Lines @(Get-Content -LiteralPath (Join-Path $out 'import.log')) -Marker '' -MaxLeaks 0
  if ($code -ne 0 -or -not $importAudit.passed) { throw 'Import error or unexpected diagnostic' }
  $rows=@()
  for ($index=0;$index -lt $manifest.suites.Count;$index++) {
    if (($index % 3) -ne $Partition) { continue }
    $suite=$manifest.suites[$index]
    $folder=Join-Path $out $suite.name
    New-Item -ItemType Directory -Path $folder | Out-Null
    $log=Join-Path $folder 'run.log'
    $args=@('--headless','--fixed-fps','60','--path',$game,'--script',("res://"+$suite.script+'.gd'),'--')
    if ($suite.playtest) { $args+= '--cave-test-respawn' } else { $args+= "--output=$folder" }
    & $Godot @args 2>&1 | Tee-Object -FilePath $log | Where-Object { [string]$_ -match '^(CARLOS_|Region geometry:|ERROR:|SCRIPT ERROR:|WARNING:)' }
    $exit=$LASTEXITCODE
    $lines=@(Get-Content -LiteralPath $log | ForEach-Object { ($_ -replace '\x1B\[[0-?]*[ -/]*[@-~]','').Trim() })
    $final=-1; $count=0; $markers=0; $markerValid=$false
    for ($i=0;$i -lt $lines.Count;$i++) {
      $line=$lines[$i]
      if ($suite.marker -eq 'REGION_GEOMETRY') {
        if ($line -match '^Region geometry: 5 regions, 8 resident routes, (\d+) physics samples, 0 failures\.$') {
          $markers++; $final=$i; $count=[int]$Matches[1]; $markerValid=$true
        }
      } elseif ($line.StartsWith($suite.marker+' ',[StringComparison]::Ordinal)) {
        $markers++; $final=$i
        $payload=$line.Substring($suite.marker.Length).Trim()
        $passPrefix=$payload.StartsWith('PASS ')
        if ($passPrefix) { $payload=$payload.Substring(5).Trim() }
        if ($payload.StartsWith('{')) {
          $proof=$payload | ConvertFrom-Json
          $count=[int]$proof.checks
          $markerValid=($passPrefix -or ($null -ne $proof.errors -and @($proof.errors).Count -eq 0))
        } elseif ($passPrefix -and $payload -match '(?:^|\s)checks=(\d+)(?:\s|$)') {
          $count=[int]$Matches[1]; $markerValid=$true
        }
      }
    }
    $audit=Audit-HistoricalSuite -Lines $lines -Suite $suite -FinalIndex $final
    $audit | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $folder 'log-audit.json') -Encoding utf8
    $passed=($exit -eq 0 -and $markers -eq 1 -and $markerValid -and $count -eq $suite.checks -and @($audit.unexpected).Count -eq 0)
    $row=[pscustomobject]@{suite=$suite.name;exit_code=$exit;marker=$suite.marker;checks=$count;historical_checks=$suite.checks;passed=$passed;diagnostics=$audit}
    $rows+=$row
    Write-Host ('CARLOS_P5B_REGRESSION_SUITE '+($row | ConvertTo-Json -Depth 8 -Compress))
  }
  $commit=(git -C $repo rev-parse HEAD).Trim()
  $result=[ordered]@{commit=$commit;partition=$Partition;godot=$version;suites=$rows.Count;passed=@($rows | Where-Object passed).Count;results=$rows}
  $result | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath (Join-Path $out 'summary.json') -Encoding utf8
  Write-Host ('CARLOS_P5B_REGRESSION_PARTITION '+($result | ConvertTo-Json -Depth 12 -Compress))
  if ($result.suites -ne 14 -or $result.passed -ne 14) { throw 'Historical regression partition failed' }
} finally {
  foreach ($key in $previous.Keys) { [Environment]::SetEnvironmentVariable($key,$previous[$key],'Process') }
  Remove-Item -LiteralPath $isolated -Recurse -Force -ErrorAction SilentlyContinue
  git -C $repo diff --exit-code HEAD -- godot_game
  if ($LASTEXITCODE -ne 0) { throw 'Unexpected tracked game mutation' }
}
