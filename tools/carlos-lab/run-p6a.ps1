[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$Godot,[Parameter(Mandatory=$true)][string]$OutputDir)
$ErrorActionPreference='Stop'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$game=Join-Path $repo 'godot_game'
$out=[IO.Path]::GetFullPath($OutputDir)
New-Item -ItemType Directory -Path $out | Out-Null
$isolation=Join-Path ([IO.Path]::GetTempPath()) ('Carlos-P6A-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $isolation | Out-Null
$previous=@{}
foreach ($key in @('APPDATA','LOCALAPPDATA','XDG_DATA_HOME','XDG_CONFIG_HOME','XDG_CACHE_HOME')) {
  $previous[$key]=[Environment]::GetEnvironmentVariable($key,'Process')
  $folder=Join-Path $isolation $key
  New-Item -ItemType Directory -Path $folder | Out-Null
  [Environment]::SetEnvironmentVariable($key,$folder,'Process')
}
. (Join-Path $PSScriptRoot 'p5a-log-policy.ps1')
$created=@()
$old=Join-Path $isolation 'baseline'
$rows=@()
function Add-Lab([string]$Project,[string]$Script,[string]$Name) {
  $dest=Join-Path $Project $Name
  if ((Test-Path -LiteralPath $dest) -or (Test-Path -LiteralPath ($dest+'.uid'))) { throw 'Refusing overwrite lab' }
  Copy-Item -LiteralPath (Join-Path $PSScriptRoot $Script) -Destination $dest
  $script:created+=$dest
}
function Import-Game([string]$Project,[string]$Tag) {
  $log=Join-Path $out ($Tag+'-import.log')
  & $Godot --headless --path $Project --editor --import 2>&1 | Tee-Object -FilePath $log | Out-Null
  $code=$LASTEXITCODE
  $audit=Get-P5ALogAudit -Lines @(Get-Content -LiteralPath $log) -Marker '' -MaxLeaks 0
  if ($code -ne 0 -or -not $audit.passed) { throw "Import failed: $Tag $($audit.unexpected -join '; ')" }
}
function Invoke-Case([string]$Project,[string]$Name,[string]$Script,[string]$Marker,[int]$Leaks,[bool]$Visual,[string[]]$UserArgs) {
  $folder=Join-Path $out $Name
  New-Item -ItemType Directory -Path $folder | Out-Null
  $log=Join-Path $folder 'run.log'
  $args=@('--verbose','--headless')
  if ($Visual) { $args=@('--verbose','--windowed','--rendering-method','gl_compatibility','--rendering-driver','opengl3_angle','--audio-driver','Dummy','--resolution','960x540') }
  $args+=@('--fixed-fps','60','--quit-after','24000','--path',$Project,'--script',("res://"+$Script),'--')
  $args+=$UserArgs
  & $Godot @args 2>&1 | Tee-Object -FilePath $log | Where-Object { [string]$_ -match '^(CARLOS_|ERROR:|SCRIPT ERROR:|WARNING:)' -and [string]$_ -notmatch '_THUMB ' }
  $code=$LASTEXITCODE
  $lines=@(Get-Content -LiteralPath $log | ForEach-Object { ($_ -replace '\x1B\[[0-?]*[ -/]*[@-~]','').Trim() })
  $audit=Get-P5ALogAudit -Lines $lines -Marker $Marker -MaxLeaks $Leaks
  $audit | ConvertTo-Json -Depth 9 | Set-Content -LiteralPath (Join-Path $folder 'log-audit.json')
  if ($code -ne 0 -or -not $audit.passed) { throw "Case failed $Name exit=$code $($audit.unexpected -join '; ')" }
  $markerLine=@($lines | Where-Object { $_.StartsWith($Marker+' ',[StringComparison]::Ordinal) })
  if ($markerLine.Count -ne 1) { throw 'Missing or repeated marker' }
  $p=$markerLine[0].Substring($Marker.Length+1) | ConvertFrom-Json
  if ($p.checks -le 0 -or $null -eq $p.errors -or @($p.errors).Count -ne 0) { throw "Bad proof $Name" }
  $p | ConvertTo-Json -Depth 25 | Set-Content -LiteralPath (Join-Path $folder 'proof.json')
  $script:rows+=@{name=$Name;checks=$p.checks;exit=$code;unexpected=0;inherited_objects=$audit.reported_leaks}
}
function Proof([string]$Name) { return (Get-Content -Raw -LiteralPath (Join-Path $out "$Name/proof.json") | ConvertFrom-Json) }
try {
  $version=(& $Godot --version | Out-String).Trim()
  if ($LASTEXITCODE -ne 0 -or $version -notmatch '^4\.7\.2\.stable') { throw 'Wrong Godot version' }
  Test-P5ALogPolicy -Output (Join-Path $out 'log-policy-self-test.json')
  $base='6fc730a9d5991b0dbe0e447f40959f7bdd8e9595'
  git -C $repo fetch --no-tags --depth=1 origin $base
  if ($LASTEXITCODE -ne 0) { throw 'Fetch P5 baseline failed' }
  git -C $repo worktree add --detach $old $base
  if ($LASTEXITCODE -ne 0 -or (git -C $old rev-parse HEAD) -ne $base) { throw 'Wrong baseline checkout' }
  $oldGame=Join-Path $old 'godot_game'
  Add-Lab $oldGame 'verify_wolf_body_cue.gd' 'lab_p6a_wolf.gd'
  Import-Game $oldGame 'baseline'
  $compare=Join-Path $out 'wolf-parity'
  New-Item -ItemType Directory -Path $compare | Out-Null
  Invoke-Case $oldGame 'wolf-baseline' 'lab_p6a_wolf.gd' 'CARLOS_WOLF_CUE' 12 $false @("--output=$compare",'--variant=baseline')
  Add-Lab $game 'verify_wolf_body_cue.gd' 'lab_p6a_wolf.gd'
  Add-Lab $game 'verify_p6a_contract.gd' 'lab_p6a_contract.gd'
  Import-Game $game 'candidate'
  Invoke-Case $game 'wolf-candidate' 'lab_p6a_wolf.gd' 'CARLOS_WOLF_CUE' 0 $false @("--output=$compare",'--variant=candidate')
  if ((Proof 'wolf-baseline').frames -ne 55 -or (Proof 'wolf-candidate').frames -ne 55) { throw 'Incomplete wolf native parity' }
  Invoke-Case $game 'contract' 'lab_p6a_contract.gd' 'CARLOS_P6A_CONTRACT' 0 $false @("--output=$(Join-Path $out 'contract')")
  $p=Proof 'contract'
  if ($p.reports.Count -ne 4 -or @($p.reports | Where-Object { $_.case -in @('forest_south_wolf','slime_spring') -and $_.hits -eq 1 }).Count -ne 2) { throw 'Incomplete representative native proof' }
  Invoke-Case $game 'f8-visual' 'lab_p6a_contract.gd' 'CARLOS_P6A_CONTRACT' 0 $true @("--output=$(Join-Path $out 'f8-visual')",'--visual')
  if (-not (Test-Path -LiteralPath (Join-Path $out 'f8-visual/f8-horse.png'))) { throw 'Missing rendered F8 evidence' }
  $total=0
  foreach ($row in $rows) { $total+=[int]$row.checks }
  $summary=[ordered]@{commit=(git -C $repo rev-parse HEAD).Trim();baseline=$base;godot=$version;groups=$rows;checks=$total;wolf_frames=55;unexpected_diagnostics=0;policy_cases=25}
  $summary | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $out 'summary.json')
  Write-Host ('CARLOS_P6A_GATE '+($summary | ConvertTo-Json -Depth 10 -Compress))
} finally {
  foreach ($p in $created) {
    Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath ($p+'.uid') -Force -ErrorAction SilentlyContinue
  }
  if (Test-Path -LiteralPath $old) { git -C $repo worktree remove --force $old }
  foreach ($key in $previous.Keys) { [Environment]::SetEnvironmentVariable($key,$previous[$key],'Process') }
  Remove-Item -LiteralPath $isolation -Recurse -Force -ErrorAction SilentlyContinue
  git -C $repo diff --exit-code HEAD -- godot_game
  if ($LASTEXITCODE -ne 0) { throw 'Tracked runtime mutation' }
}
