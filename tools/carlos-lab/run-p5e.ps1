[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$Godot,[Parameter(Mandatory=$true)][string]$OutputDir,[ValidateSet('functional','migration','live')][string]$Mode)
$ErrorActionPreference='Stop'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$game=Join-Path $repo 'godot_game'
$out=[IO.Path]::GetFullPath($OutputDir)
New-Item -ItemType Directory -Path $out | Out-Null
$isolated=Join-Path ([IO.Path]::GetTempPath()) ('Carlos-P5E-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $isolated | Out-Null
$previous=@{}
foreach ($key in @('APPDATA','LOCALAPPDATA','XDG_DATA_HOME','XDG_CONFIG_HOME','XDG_CACHE_HOME')) {
  $previous[$key]=[Environment]::GetEnvironmentVariable($key,'Process')
  $folder=Join-Path $isolated $key
  New-Item -ItemType Directory -Path $folder | Out-Null
  [Environment]::SetEnvironmentVariable($key,$folder,'Process')
}
. (Join-Path $PSScriptRoot 'p5a-log-policy.ps1')
$created=@()
$rows=@()
function Add-Lab([string]$Project,[string]$Source,[string]$Name) {
  $dest=Join-Path $Project $Name
  if ((Test-Path -LiteralPath $dest) -or (Test-Path -LiteralPath ($dest+'.uid'))) { throw "Refusing overwrite $dest" }
  Copy-Item -LiteralPath (Join-Path $PSScriptRoot $Source) -Destination $dest
  $script:created+=$dest
}
function Import-Game([string]$Project,[string]$Label) {
  $log=Join-Path $out ($Label+'-import.log')
  & $Godot --headless --path $Project --editor --import 2>&1 | Tee-Object -FilePath $log | Out-Null
  $code=$LASTEXITCODE
  $audit=Get-P5ALogAudit -Lines @(Get-Content -LiteralPath $log) -Marker '' -MaxLeaks 0
  if ($code -ne 0 -or -not $audit.passed) { throw "Import failed: $Label $($audit.unexpected -join '; ')" }
}
function Invoke-Case([string]$Project,[string]$Name,[string]$Script,[string]$Marker,[int]$Leaks,[bool]$Visual,[bool]$RealTime,[string[]]$UserArgs=@()) {
  $folder=Join-Path $out $Name
  New-Item -ItemType Directory -Path $folder | Out-Null
  $log=Join-Path $folder 'run.log'
  $args=@('--verbose','--headless')
  if ($Visual) { $args=@('--verbose','--windowed','--rendering-method','gl_compatibility','--rendering-driver','opengl3_angle','--audio-driver','Dummy','--resolution','1280x720') }
  if (-not $RealTime) { $args+='--fixed-fps'; $args+='60' }
  $args+=@('--quit-after','24000','--path',$Project,'--script',("res://"+$Script),'--')
  $args+=$UserArgs
  & $Godot @args 2>&1 | Tee-Object -FilePath $log | Where-Object { [string]$_ -match '^(CARLOS_|ERROR:|SCRIPT ERROR:|WARNING:)' -and [string]$_ -notmatch '_THUMB ' }
  $code=$LASTEXITCODE
  $lines=@(Get-Content -LiteralPath $log | ForEach-Object { ($_ -replace '\x1B\[[0-?]*[ -/]*[@-~]','').Trim() })
  $audit=Get-P5ALogAudit -Lines $lines -Marker $Marker -MaxLeaks $Leaks
  $audit | ConvertTo-Json -Depth 9 | Set-Content -LiteralPath (Join-Path $folder 'log-audit.json')
  if ($code -ne 0 -or -not $audit.passed) { throw "Case failed $Name exit=$code $($audit.unexpected -join '; ')" }
  $markerLine=@($lines | Where-Object { $_.StartsWith($Marker+' ',[StringComparison]::Ordinal) })
  if ($markerLine.Count -ne 1) { throw 'Missing or repeated final marker' }
  $payload=$markerLine[0].Substring($Marker.Length+1)
  if ($Marker -eq 'CARLOS_SAVES' -and $payload -match '^PASS checks=(\d+)$') {
    $p=[pscustomobject]@{checks=[int]$Matches[1];errors=@()}
  } else { $p=$payload | ConvertFrom-Json }
  if ($p.checks -le 0 -or $null -eq $p.errors -or @($p.errors).Count -ne 0) { throw "Bad proof $Name" }
  $p | ConvertTo-Json -Depth 25 | Set-Content -LiteralPath (Join-Path $folder 'proof.json')
  $script:rows+=@{name=$Name;checks=$p.checks;exit=$code;unexpected=0;inherited_objects=$audit.reported_leaks}
}
function Proof([string]$Name) { return (Get-Content -Raw -LiteralPath (Join-Path $out "$Name/proof.json") | ConvertFrom-Json) }
try {
  $version=(& $Godot --version | Out-String).Trim()
  if ($LASTEXITCODE -ne 0 -or $version -notmatch '^4\.7\.2\.stable') { throw 'Wrong Godot version' }
  Test-P5ALogPolicy -Output (Join-Path $out 'log-policy-self-test.json')
  if ($Mode -eq 'functional') {
    Add-Lab $game 'verify_forest_pursuit_e2.gd' 'lab_p5e_forest.gd'
    Add-Lab $game 'verify_group_canonical.gd' 'lab_p5e_group.gd'
    Import-Game $game 'functional'
    Invoke-Case $game 'forest' 'lab_p5e_forest.gd' 'CARLOS_FOREST_E2_GATE' 12 $true $false @("--output=$(Join-Path $out 'forest')",'--visual')
    $forest=Proof 'forest'
    if ($forest.retained_cases -ne 8 -or $forest.stills.Count -ne 2) { throw 'Incomplete native pursuit visual' }
    Invoke-Case $game 'group' 'lab_p5e_group.gd' 'CARLOS_CANONICAL_GROUP' 9 $false $false @("--output=$(Join-Path $out 'group')")
    $group=Proof 'group'
    if ($group.reports.Count -ne 5 -or $group.disk.Count -ne 4 -or @($group.reports | Where-Object { $_.case -eq 'real_group' -and $_.won }).Count -ne 2) { throw 'Incomplete native group gate' }
    Invoke-Case $game 'group-visual' 'lab_p5e_group.gd' 'CARLOS_CANONICAL_GROUP' 3 $true $false @("--output=$(Join-Path $out 'group-visual')",'--visual')
    if ((Proof 'group-visual').shots.Count -ne 2) { throw 'Missing native group shots' }
    Invoke-Case $game 'cave-transition' 'verify_cave_loading.gd' 'CARLOS_CAVE_LOADING' 3 $true $true @("--output=$(Join-Path $out 'cave-transition')")
    $cave=Proof 'cave-transition'
    if ($cave.animation.Count -ne 2 -or @($cave.animation | Where-Object { $_.stage_transitions -eq 2 -and $_.distinct_rendered_poses -eq 2 -and $_.visible_ms -ge 1000 }).Count -ne 2 -or @(Get-ChildItem -LiteralPath (Join-Path $out 'cave-transition') -Filter '*.png').Count -lt 6) { throw 'Incomplete actual animated entry and exit' }
  } elseif ($Mode -eq 'migration') {
    $sources=[ordered]@{released='ee14e133820dc4475a16cd3885e79a02eb1b77e7';b4='e6e2ee52cec321c59d7f60aa562c1fb64310679c';installed='348b7f829d1257bc10f2e57241f5dc9b1d4cad65'}
    $sources | ConvertTo-Json | Set-Content (Join-Path $out 'sources.json')
    $fixtures=Join-Path $out 'fixtures'
    New-Item -ItemType Directory -Path $fixtures | Out-Null
    foreach ($tag in $sources.Keys) {
      $sha=$sources[$tag]
      git -C $repo fetch --no-tags --depth=1 origin $sha
      if ($LASTEXITCODE -ne 0) { throw 'Fetch historical source failed' }
      $old=Join-Path $isolated "history-$tag"
      git -C $repo worktree add --detach $old $sha
      if ($LASTEXITCODE -ne 0 -or (git -C $old rev-parse HEAD) -ne $sha) { throw 'Wrong historical checkout' }
      $oldGame=Join-Path $old 'godot_game'
      Add-Lab $oldGame 'verify_pursuit_migration.gd' 'lab_group_migration.gd'
      Import-Game $oldGame $tag
      Invoke-Case $oldGame $tag 'lab_group_migration.gd' 'CARLOS_PURSUIT_MIGRATION' 3 $false $false @('--mode=generate',"--source=$tag","--output=$fixtures")
      if ((Proof $tag).fixtures -ne 5 -or (Proof $tag).checks -ne 17) { throw 'Incomplete historic saves' }
    }
    Add-Lab $game 'verify_pursuit_migration.gd' 'lab_group_migration.gd'
    Import-Game $game 'candidate'
    Invoke-Case $game 'migration' 'lab_group_migration.gd' 'CARLOS_PURSUIT_MIGRATION' 18 $false $false @('--mode=migrate',"--output=$fixtures")
    $m=Proof 'migration'
    if ($m.fixtures -ne 15 -or $m.checks -ne 89 -or @($m.restores | Where-Object parity -eq $true).Count -ne 15) { throw 'Incomplete exact historical migration parity' }
    Invoke-Case $game 'save-regression' 'verify_saves.gd' 'CARLOS_SAVES' 12 $false $false
    if ((Proof 'save-regression').checks -ne 86) { throw 'Save regression count changed' }
    # Preserve only synthetic source fixtures and original hashes as evidence.
    Copy-Item -LiteralPath (Join-Path $env:APPDATA 'CarlosRPG/saves/tests') -Destination (Join-Path $out 'synthetic-saves') -Recurse
  } else {
    Add-Lab $game 'verify_p5e_live.gd' 'lab_p5e_live.gd'
    Import-Game $game 'live'
    Invoke-Case $game 'live' 'lab_p5e_live.gd' 'CARLOS_P5E_LIVE_GATE' 4 $true $true @("--output=$(Join-Path $out 'live')")
    $live=Proof 'live'
    if ($live.rows.Count -ne 2 -or $live.shots.Count -ne 2 -or @($live.rows | Where-Object { $_.frame.count -lt 60 -or $_.unloaded_ticks -ne 0 }).Count -ne 0) { throw 'Incomplete live measurement' }
  }
  $total=0
  foreach ($row in $rows) { $total+=[int]$row.checks }
  $summary=[ordered]@{commit=(git -C $repo rev-parse HEAD).Trim();mode=$Mode;godot=$version;groups=$rows;checks=$total;unexpected_diagnostics=0;log_policy_cases=25}
  $summary | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $out 'summary.json')
  Write-Host ('CARLOS_P5E_GATE '+($summary | ConvertTo-Json -Depth 10 -Compress))
} finally {
  foreach ($p in $created) {
    Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath ($p+'.uid') -Force -ErrorAction SilentlyContinue
  }
  if ($Mode -eq 'migration') {
    foreach ($tag in @('released','b4','installed')) {
      $old=Join-Path $isolated "history-$tag"
      if (Test-Path -LiteralPath $old) { git -C $repo worktree remove --force $old }
    }
  }
  foreach ($key in $previous.Keys) { [Environment]::SetEnvironmentVariable($key,$previous[$key],'Process') }
  Remove-Item -LiteralPath $isolated -Recurse -Force -ErrorAction SilentlyContinue
  git -C $repo diff --exit-code HEAD -- godot_game
  if ($LASTEXITCODE -ne 0) { throw 'Tracked runtime mutation' }
}
) {
    $p=[pscustomobject]@{checks=[int]$Matches[1];errors=@()}
  } else { $p=$payload | ConvertFrom-Json }
  if ($p.checks -le 0 -or $null -eq $p.errors -or @($p.errors).Count -ne 0) { throw "Bad proof $Name" }
  $p | ConvertTo-Json -Depth 25 | Set-Content -LiteralPath (Join-Path $folder 'proof.json')
  $script:rows+=@{name=$Name;checks=$p.checks;exit=$code;unexpected=0;inherited_objects=$audit.reported_leaks}
}
function Proof([string]$Name) { return (Get-Content -Raw -LiteralPath (Join-Path $out "$Name/proof.json") | ConvertFrom-Json) }
try {
  $version=(& $Godot --version | Out-String).Trim()
  if ($LASTEXITCODE -ne 0 -or $version -notmatch '^4\.7\.2\.stable') { throw 'Wrong Godot version' }
  Test-P5ALogPolicy -Output (Join-Path $out 'log-policy-self-test.json')
  if ($Mode -eq 'functional') {
    Add-Lab $game 'verify_forest_pursuit_e2.gd' 'lab_p5e_forest.gd'
    Add-Lab $game 'verify_group_canonical.gd' 'lab_p5e_group.gd'
    Import-Game $game 'functional'
    Invoke-Case $game 'forest' 'lab_p5e_forest.gd' 'CARLOS_FOREST_E2_GATE' 12 $true $false @("--output=$(Join-Path $out 'forest')",'--visual')
    $forest=Proof 'forest'
    if ($forest.retained_cases -ne 8 -or $forest.stills.Count -ne 2) { throw 'Incomplete native pursuit visual' }
    Invoke-Case $game 'group' 'lab_p5e_group.gd' 'CARLOS_CANONICAL_GROUP' 9 $false $false @("--output=$(Join-Path $out 'group')")
    $group=Proof 'group'
    if ($group.reports.Count -ne 5 -or $group.disk.Count -ne 4 -or @($group.reports | Where-Object { $_.case -eq 'real_group' -and $_.won }).Count -ne 2) { throw 'Incomplete native group gate' }
    Invoke-Case $game 'group-visual' 'lab_p5e_group.gd' 'CARLOS_CANONICAL_GROUP' 3 $true $false @("--output=$(Join-Path $out 'group-visual')",'--visual')
    if ((Proof 'group-visual').shots.Count -ne 2) { throw 'Missing native group shots' }
    Invoke-Case $game 'cave-transition' 'verify_cave_loading.gd' 'CARLOS_CAVE_LOADING' 3 $true $true @("--output=$(Join-Path $out 'cave-transition')")
    $cave=Proof 'cave-transition'
    if ($cave.animation.Count -ne 2 -or @($cave.animation | Where-Object { $_.stage_transitions -eq 2 -and $_.distinct_rendered_poses -eq 2 -and $_.visible_ms -ge 1000 }).Count -ne 2 -or @(Get-ChildItem -LiteralPath (Join-Path $out 'cave-transition') -Filter '*.png').Count -lt 6) { throw 'Incomplete actual animated entry and exit' }
  } elseif ($Mode -eq 'migration') {
    $sources=[ordered]@{released='ee14e133820dc4475a16cd3885e79a02eb1b77e7';b4='e6e2ee52cec321c59d7f60aa562c1fb64310679c';installed='348b7f829d1257bc10f2e57241f5dc9b1d4cad65'}
    $sources | ConvertTo-Json | Set-Content (Join-Path $out 'sources.json')
    $fixtures=Join-Path $out 'fixtures'
    New-Item -ItemType Directory -Path $fixtures | Out-Null
    foreach ($tag in $sources.Keys) {
      $sha=$sources[$tag]
      git -C $repo fetch --no-tags --depth=1 origin $sha
      if ($LASTEXITCODE -ne 0) { throw 'Fetch historical source failed' }
      $old=Join-Path $isolated "history-$tag"
      git -C $repo worktree add --detach $old $sha
      if ($LASTEXITCODE -ne 0 -or (git -C $old rev-parse HEAD) -ne $sha) { throw 'Wrong historical checkout' }
      $oldGame=Join-Path $old 'godot_game'
      Add-Lab $oldGame 'verify_pursuit_migration.gd' 'lab_group_migration.gd'
      Import-Game $oldGame $tag
      Invoke-Case $oldGame $tag 'lab_group_migration.gd' 'CARLOS_PURSUIT_MIGRATION' 3 $false $false @('--mode=generate',"--source=$tag","--output=$fixtures")
      if ((Proof $tag).fixtures -ne 5 -or (Proof $tag).checks -ne 17) { throw 'Incomplete historic saves' }
    }
    Add-Lab $game 'verify_pursuit_migration.gd' 'lab_group_migration.gd'
    Import-Game $game 'candidate'
    Invoke-Case $game 'migration' 'lab_group_migration.gd' 'CARLOS_PURSUIT_MIGRATION' 18 $false $false @('--mode=migrate',"--output=$fixtures")
    $m=Proof 'migration'
    if ($m.fixtures -ne 15 -or $m.checks -ne 89 -or @($m.restores | Where-Object parity -eq $true).Count -ne 15) { throw 'Incomplete exact historical migration parity' }
    # Preserve only synthetic source fixtures and original hashes as evidence.
    Copy-Item -LiteralPath (Join-Path $env:APPDATA 'CarlosRPG/saves/tests') -Destination (Join-Path $out 'synthetic-saves') -Recurse
  } else {
    Add-Lab $game 'verify_p5e_live.gd' 'lab_p5e_live.gd'
    Import-Game $game 'live'
    Invoke-Case $game 'live' 'lab_p5e_live.gd' 'CARLOS_P5E_LIVE_GATE' 4 $true $true @("--output=$(Join-Path $out 'live')")
    $live=Proof 'live'
    if ($live.rows.Count -ne 2 -or $live.shots.Count -ne 2 -or @($live.rows | Where-Object { $_.frame.count -lt 60 -or $_.unloaded_ticks -ne 0 }).Count -ne 0) { throw 'Incomplete live measurement' }
  }
  $total=0
  foreach ($row in $rows) { $total+=[int]$row.checks }
  $summary=[ordered]@{commit=(git -C $repo rev-parse HEAD).Trim();mode=$Mode;godot=$version;groups=$rows;checks=$total;unexpected_diagnostics=0;log_policy_cases=25}
  $summary | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $out 'summary.json')
  Write-Host ('CARLOS_P5E_GATE '+($summary | ConvertTo-Json -Depth 10 -Compress))
} finally {
  foreach ($p in $created) {
    Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath ($p+'.uid') -Force -ErrorAction SilentlyContinue
  }
  if ($Mode -eq 'migration') {
    foreach ($tag in @('released','b4','installed')) {
      $old=Join-Path $isolated "history-$tag"
      if (Test-Path -LiteralPath $old) { git -C $repo worktree remove --force $old }
    }
  }
  foreach ($key in $previous.Keys) { [Environment]::SetEnvironmentVariable($key,$previous[$key],'Process') }
  Remove-Item -LiteralPath $isolated -Recurse -Force -ErrorAction SilentlyContinue
  git -C $repo diff --exit-code HEAD -- godot_game
  if ($LASTEXITCODE -ne 0) { throw 'Tracked runtime mutation' }
}
