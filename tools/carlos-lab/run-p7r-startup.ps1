param(
  [Parameter(Mandatory=$true)][string] $Godot,
  [Parameter(Mandatory=$true)][string] $OutputDir
)
$ErrorActionPreference='Stop'
$env:CARLOS_P7R_STARTUP='1'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$exe=(Resolve-Path -LiteralPath $Godot).Path
$proof=(New-Item -ItemType Directory -Force -Path $OutputDir).FullName
$runnerTemp=(Resolve-Path -LiteralPath $env:RUNNER_TEMP).Path
$scratch=Join-Path $runnerTemp ("p7r-boot-"+[Guid]::NewGuid().ToString('n').Substring(0,10))
$base='aa30fc9922fedffbea46a2eb4bbde3190781215c'
$target=(git -C $repo rev-parse HEAD).Trim()
. (Join-Path $PSScriptRoot 'p5a-log-policy.ps1')
$previous=@{}
foreach ($key in @('APPDATA','LOCALAPPDATA','XDG_DATA_HOME','XDG_CONFIG_HOME','XDG_CACHE_HOME','CARLOS_LEGACY_TIMER_TEST')) {
  $previous[$key]=[Environment]::GetEnvironmentVariable($key,'Process')
}
$env:CARLOS_LEGACY_TIMER_TEST='0'
New-Item -ItemType Directory -Path $scratch | Out-Null
try {
  git -C $repo cat-file -e "$base^{commit}" 2>$null
  if ($LASTEXITCODE -ne 0) {
    git -C $repo fetch --no-tags --depth=1 origin $base
    if ($LASTEXITCODE -ne 0) { throw 'Pinned P7 base is unavailable' }
  }
  function Copy-ExactGame($id, $destination, $label) {
    New-Item -ItemType Directory -Path $destination | Out-Null
    $tar=Join-Path $scratch "$label.tar"
    git -C $repo archive --format=tar -o $tar $id godot_game
    if ($LASTEXITCODE -ne 0) { throw "Git archive failed for $label" }
    tar.exe -xf $tar -C $destination
    if ($LASTEXITCODE -ne 0) { throw "Git archive unpack failed for $label" }
    Remove-Item -LiteralPath $tar -Force
    $project=Join-Path $destination 'godot_game'
    $fixture=Join-Path $project 'lab_p7r_first_draw.gd'
    if (Test-Path -LiteralPath $fixture) { throw 'Refusing to overwrite a repository file' }
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'profile_p7r_first_draw.gd') -Destination $fixture
    $project
  }
  function Isolate-Environment($name) {
    foreach ($key in @('APPDATA','LOCALAPPDATA','XDG_DATA_HOME','XDG_CONFIG_HOME','XDG_CACHE_HOME')) {
      $folder=Join-Path $scratch "$name/$key"
      New-Item -ItemType Directory -Force -Path $folder | Out-Null
      [Environment]::SetEnvironmentVariable($key,$folder,'Process')
    }
  }
  function Import-Game($project,$name) {
    Isolate-Environment $name
    $path=Join-Path $proof "$name.log"
    & $exe --headless --path $project --editor --import *> $path
    if ($LASTEXITCODE -ne 0 -or (Select-String -LiteralPath $path -Pattern '^(SCRIPT ERROR|ERROR|WARNING|FATAL|Parse Error):')) {
      Get-Content -LiteralPath $path
      throw "Import failed: $name"
    }
  }
  $original=Copy-ExactGame $base (Join-Path $scratch 'base') 'base'
  $candidate=Copy-ExactGame $target (Join-Path $scratch 'candidate') 'candidate'
  Import-Game $original 'base-import'
  Import-Game $candidate 'candidate-import'
  $gameFile=Join-Path $original 'game.gd'
  $source=[IO.File]::ReadAllText($gameFile)
  $match='\t\tcombat\.warm_up\(\)(?=\r?\n)'
  if ([regex]::Matches($source,$match).Count -ne 1) { throw 'Unexpected warm-up hook in pinned base' }
  $disabled=[regex]::Replace($source,$match,"`t`tpass")
  $cases=@(
    @{name='blank'; mode='blank'; project=$original; disabled=$false},
    @{name='base-immediate-A1'; mode='immediate'; project=$original; disabled=$false},
    @{name='base-immediate-B1'; mode='immediate'; project=$original; disabled=$true},
    @{name='base-immediate-B2'; mode='immediate'; project=$original; disabled=$true},
    @{name='base-immediate-A2'; mode='immediate'; project=$original; disabled=$false},
    @{name='base-normal'; mode='normal'; project=$original; disabled=$false},
    @{name='candidate-normal'; mode='normal'; project=$candidate; disabled=$false}
  )
  $measurements=@()
  foreach ($case in $cases) {
    # The only A/B intervention is in the exported scratch copy of the pinned base.
    [IO.File]::WriteAllText($gameFile, $(if ($case.disabled) { $disabled } else { $source }), [Text.UTF8Encoding]::new($false))
    Isolate-Environment $case.name
    $path=Join-Path $proof ($case.name+'.log')
    & $exe --windowed --rendering-method gl_compatibility --rendering-driver opengl3_angle --audio-driver Dummy --resolution 960x540 --quit-after 1500 --path $case.project --script res://lab_p7r_first_draw.gd -- $case.mode *> $path
    $code=$LASTEXITCODE
    $lines=@(Get-Content -LiteralPath $path)
    $prefix='CARLOS_P7R_STARTUP '
    $audit=Get-P5ALogAudit -Lines $lines -Marker ($prefix.Trim()) -MaxLeaks 12
    $rows=@($lines | Where-Object { $_.StartsWith($prefix) })
    if ($code -ne 0 -or -not $audit.passed -or $rows.Count -ne 1) {
      Get-Content -LiteralPath $path
      throw "Invalid startup sample: $($case.name) ($code)"
    }
    $row=$rows[0].Substring($prefix.Length) | ConvertFrom-Json
    $sections=switch ($case.mode) { blank {'blank'} immediate {'world'} normal {'menu';'world'} }
    if ($row.error -or $row.cpu_only -or $row.display -eq 'headless' -or $row.stage -ne $case.mode) { throw 'Unexpected mode' }
    foreach ($section in $sections) {
      $frame=$row.measures.$section
      if ($frame.later_frames -ne 60 -or $frame.first_pre_to_post_ms -lt 0 -or $frame.ready_to_first_post_ms -lt 0) {
        throw "Incomplete frame intervals: $($case.name) $section"
      }
    }
    $measurements+=@{case=$case.name; warm_up_disabled=$case.disabled; sample=$row}
    Write-Output "$($case.name): $($rows[0])"
  }
  @{baseline=$base; candidate=$target; metrics=$measurements} | ConvertTo-Json -Depth 9 | Set-Content -LiteralPath (Join-Path $proof 'startup.json') -Encoding utf8
} finally {
  foreach ($key in $previous.Keys) { [Environment]::SetEnvironmentVariable($key,$previous[$key],'Process') }
  Remove-Item Env:CARLOS_P7R_STARTUP -ErrorAction SilentlyContinue
  Remove-Item -LiteralPath $scratch -Recurse -Force
}
