[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$Godot,[Parameter(Mandatory=$true)][string]$OutputDir,[switch]$PlayerReview,[switch]$ArtReview,[switch]$SliceReview,[switch]$P8RReview,[switch]$Art01WaterReview,[switch]$Art02NatureReview,[switch]$Art03TerrainReview,[switch]$WorldAuthoringReview,[switch]$Art04Review,[switch]$CaveReview,[switch]$CaveRepairReview,[switch]$CaveQualityReview)
$ErrorActionPreference='Stop'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$source=Join-Path $repo 'godot_game'
if (@(@($ArtReview,$PlayerReview,$SliceReview,$P8RReview,$Art01WaterReview,$Art02NatureReview,$Art03TerrainReview,$WorldAuthoringReview,$Art04Review) | Where-Object { $_ }).Count -gt 1) { throw 'Choose one review namespace' }
$artDirectionReview=$Art01WaterReview -or $Art02NatureReview -or $Art03TerrainReview -or $WorldAuthoringReview -or $Art04Review
$classicReview=$P8RReview -or $artDirectionReview
$namespace=if ($Art04Review) { 'CarlosRPG-ART04-Review' } elseif ($WorldAuthoringReview) { 'CarlosRPG-P8-World-Authoring' } elseif ($Art03TerrainReview) { 'CarlosRPG-ART03-Terrain-Review' } elseif ($Art02NatureReview) { 'CarlosRPG-ART02-Nature-Review' } elseif ($Art01WaterReview) { 'CarlosRPG-ART01-Water-Review' } elseif ($P8RReview) { 'CarlosRPG-P8R-Review' } elseif ($SliceReview) { 'CarlosRPG-P8-Slice-Review' } elseif ($ArtReview) { 'CarlosRPG-P8B3-Review' } elseif ($PlayerReview) { 'CarlosRPG-P7R-Review' } else { 'CarlosRPG-P7-Review' }
$exeName=if ($Art04Review) { 'Carlos-RPG-ART04-Review.exe' } elseif ($WorldAuthoringReview) { 'Carlos-RPG-P8-World-Authoring.exe' } elseif ($Art03TerrainReview) { 'Carlos-RPG-ART03-Terrain-Review.exe' } elseif ($Art02NatureReview) { 'Carlos-RPG-ART02-Nature-Review.exe' } elseif ($Art01WaterReview) { 'Carlos-RPG-ART01-Water-Review.exe' } elseif ($P8RReview) { 'Carlos-RPG-P8R-Review.exe' } elseif ($SliceReview) { 'Carlos-RPG-P8-Slice-Review.exe' } elseif ($ArtReview) { 'Carlos-RPG-P8B3-Review.exe' } elseif ($PlayerReview) { 'Carlos-RPG-P7R-Review.exe' } else { 'Carlos-RPG-P7-Review.exe' }
$guideName=if ($Art04Review) { 'docs/ART-04-ACTOR-REVIEW.md' } elseif ($WorldAuthoringReview) { 'docs/P8_WORLD_AUTHORING_AR.md' } elseif ($Art03TerrainReview) { 'docs/ART-03-TERRAIN-REVIEW.md' } elseif ($Art02NatureReview) { 'docs/ART-02-NATURE-REVIEW.md' } elseif ($Art01WaterReview) { 'docs/ART-01-WATER-REVIEW.md' } elseif ($P8RReview) { 'docs/P8R_REVIEW_GUIDE_AR.md' } elseif ($SliceReview) { 'docs/P8CF_REVIEW_GUIDE_AR.md' } elseif ($ArtReview) { 'docs/P8B3_REVIEW_GUIDE_AR.md' } elseif ($PlayerReview) { 'docs/P7R_REVIEW_GUIDE_AR.md' } else { 'docs/P7F_REVIEW_GUIDE_AR.md' }
if ($CaveReview) {
  if (-not $Art04Review) { throw 'Cave review requires ART04 contracts' }
  $namespace='CarlosRPG-P8-Perf-Cave'
  $exeName='Carlos-RPG-P8-Cave.exe'
  $guideName='docs/P8_PERF_CAVE_AR.md'
}
if ($CaveRepairReview) {
  if (-not $CaveReview) { throw 'Cave repair requires CaveReview' }
  $namespace='CarlosRPG-P8-Perf-Cave-R'
  $exeName='Carlos-RPG-P8-Cave-R.exe'
  $guideName='docs/P8_PERF_CAVE_R_AR.md'
}
if ($CaveQualityReview) {
  if (-not $CaveRepairReview) { throw 'Cave quality requires CaveRepairReview' }
  $namespace='CarlosRPG-P8-Perf-Cave-Q'
  $exeName='Carlos-RPG-P8-Cave-Q.exe'
  $guideName='docs/P8_PERF_CAVE_Q_AR.md'
}
$out=[IO.Path]::GetFullPath($OutputDir)
$proof=Join-Path $out 'proof'
$package=Join-Path $out 'package'
New-Item -ItemType Directory -Path $proof,$package | Out-Null
$temp=Join-Path $env:RUNNER_TEMP ('Carlos-P7F-export-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $temp | Out-Null
$stage=Join-Path $temp 'game'
$previous=@{}
foreach ($key in @('APPDATA','LOCALAPPDATA','XDG_DATA_HOME','XDG_CONFIG_HOME','XDG_CACHE_HOME')) {
  $previous[$key]=[Environment]::GetEnvironmentVariable($key,'Process')
  $path=Join-Path $temp $key
  New-Item -ItemType Directory -Path $path | Out-Null
  [Environment]::SetEnvironmentVariable($key,$path,'Process')
}
. (Join-Path $PSScriptRoot 'p5a-log-policy.ps1')
function Run-Editor([string]$Tag,[string[]]$Arguments,[string]$Marker,[int]$Leaks) {
  $log=Join-Path $proof ($Tag+'.log')
  & $Godot @Arguments 2>&1 | Tee-Object -FilePath $log | Where-Object { [string]$_ -match '^(CARLOS_|ERROR:|WARNING:|SCRIPT ERROR:)' }
  $code=$LASTEXITCODE
  $audit=Get-P5ALogAudit -Lines @(Get-Content -LiteralPath $log) -Marker $Marker -MaxLeaks $Leaks
  $audit | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $proof ($Tag+'-audit.json'))
  if ($code -ne 0 -or -not $audit.passed) { throw "Editor $Tag failed: $code $($audit.unexpected -join '; ')" }
}
function Run-Exe([string]$Tag,[string[]]$Arguments,[string]$LogName,[string]$Marker,[int]$Leaks) {
  # Absolute log path follows the established updater's invocation contract.
  # The default log of a separate normal boot proves the packed user namespace.
  $log=Join-Path $proof ($Tag+'.log')
  $stdout=Join-Path $proof ($Tag+'-stdout.log')
  $stderr=Join-Path $proof ($Tag+'-stderr.log')
  if ($LogName) {
    $log=Join-Path $review $LogName
  } else {
    $Arguments=@('--log-file',('"{0}"' -f $log))+$Arguments
  }
  $p=Start-Process -FilePath $exe -ArgumentList $Arguments -WorkingDirectory $package -RedirectStandardOutput $stdout -RedirectStandardError $stderr -WindowStyle Hidden -PassThru
  $timeout=if ($Tag -eq 'quality-matrix') { 600000 } elseif ($Tag -eq 'visual-matrix') { 420000 } else { 120000 }
  if (-not $p.WaitForExit($timeout)) { $p.Kill(); throw "Export $Tag timed out" }
  if ($LogName -and (Test-Path -LiteralPath $log)) { Copy-Item -LiteralPath $log -Destination (Join-Path $proof ($Tag+'.log')) }
  if ($p.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $log)) {
    foreach ($f in @($log,$stdout,$stderr)) { if (Test-Path -LiteralPath $f) { Get-Content -LiteralPath $f | Select-Object -Last 100 | Write-Host } }
    throw "Export $Tag failed: exit=$($p.ExitCode); log_exists=$(Test-Path -LiteralPath $log)"
  }
  $audit=Get-P5ALogAudit -Lines @(Get-Content -LiteralPath $log) -Marker $Marker -MaxLeaks $Leaks
  $audit | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $proof ($Tag+'-audit.json'))
  if (-not $audit.passed) { throw "Export $Tag unexpected diagnostics: $($audit.unexpected -join '; ')" }
  if ($Marker -and -not (Select-String -LiteralPath $log -SimpleMatch 'CARLOS_VERIFY PASS:' -Quiet)) { throw 'Export verification marker missing' }
}
try {
  $version=(& $Godot --version | Out-String).Trim()
  if ($LASTEXITCODE -ne 0 -or $version -notmatch '^4\.7\.2\.stable') { throw 'Wrong Godot version' }
  Copy-Item -LiteralPath $source -Destination $stage -Recurse
  if (Test-Path (Join-Path $stage '.godot')) { throw 'Stage must start clean' }
  $settings=Join-Path $stage 'project.godot'
  $old=Get-Content -Raw -LiteralPath $settings
  $to='config/custom_user_dir_name="'+$namespace+'"'
  $sourceNamespace=if ($Art04Review) { 'CarlosRPG-P8-World-Authoring' } elseif ($artDirectionReview) { $namespace } else { 'CarlosRPG' }
  $from='config/custom_user_dir_name="'+$sourceNamespace+'"'
  if (($old.Split($from,[StringSplitOptions]::None)).Count -ne 2 -or -not $old.Contains('config/use_custom_user_dir=true')) { throw 'Unexpected user dir contract' }
  $new=$old.Replace($from,$to)
  [IO.File]::WriteAllText($settings,$new,[Text.UTF8Encoding]::new($false))
  # Stage is byte-identical except the explicit namespace setting.
  $checked=0
  foreach ($file in Get-ChildItem -LiteralPath $source -Recurse -File) {
    $relative=[IO.Path]::GetRelativePath($source,$file.FullName)
    $target=Join-Path $stage $relative
    if ($relative -eq 'project.godot') { continue }
    if (-not (Test-Path -LiteralPath $target) -or (Get-FileHash -LiteralPath $file.FullName).Hash -ne (Get-FileHash -LiteralPath $target).Hash) { throw "Staging difference: $relative" }
    $checked++
  }
  # The built-in smoke verifier hardcodes the production namespace. Keep
  # the same strict assertion, but require the explicitly isolated name
  # in this review export. This is test code only; repository unchanged.
  $verifier=Join-Path $stage 'verification.gd'
  $oldVerifier=Get-Content -Raw -LiteralPath $verifier
  $expectNormal='ProjectSettings.get_setting("application/config/custom_user_dir_name", "") == "'+$sourceNamespace+'"'
  $expectReview='ProjectSettings.get_setting("application/config/custom_user_dir_name", "") == "'+$namespace+'" and _game.combat.momentum.enabled and not _game.combat.legacy_momentum_contract and InputMap.has_action(&"spell_spark") and InputMap.has_action(&"spell_mend")'
  if ($ArtReview -or $SliceReview) { $expectReview += ' and _game.player._bridge_figure' }
  if ($classicReview) { $expectReview += ' and _game.player.uses_classic_player_art()' }
  if ($oldVerifier.Split($expectNormal,[StringSplitOptions]::None).Count -ne 2) { throw 'Unexpected namespace verifier assertion' }
  [IO.File]::WriteAllText($verifier,$oldVerifier.Replace($expectNormal,$expectReview),[Text.UTF8Encoding]::new($false))
  if ((Get-Content -Raw -LiteralPath $verifier).Replace($expectReview,$expectNormal) -cne $oldVerifier) { throw 'Unexpected verifier alteration' }
  $checked--
  $review=Join-Path $env:APPDATA $namespace
  $foreign=@('CarlosRPG','CarlosRPG-P5-Review','CarlosRPG-P6-Review')
  if ($PlayerReview -or $ArtReview -or $SliceReview -or $classicReview) { $foreign+='CarlosRPG-P7-Review' }
  if ($ArtReview -or $SliceReview -or $classicReview) { $foreign+='CarlosRPG-P7R-Review' }
  if ($SliceReview -or $classicReview) { $foreign+='CarlosRPG-P8B3-Review' }
  if ($classicReview) { $foreign+='CarlosRPG-P8-Slice-Review' }
  if ($artDirectionReview) { $foreign+='CarlosRPG-P8R-Review' }
  if ($Art02NatureReview -or $Art03TerrainReview -or $Art04Review) { $foreign+='CarlosRPG-ART01-Water-Review' }
  if ($Art03TerrainReview -or $WorldAuthoringReview -or $Art04Review) { $foreign+='CarlosRPG-ART02-Nature-Review' }
  if ($WorldAuthoringReview -or $Art04Review) { $foreign+='CarlosRPG-ART03-Terrain-Review' }
  if ($Art04Review) { $foreign+='CarlosRPG-P8-World-Authoring' }
  if ($CaveReview) { $foreign+='CarlosRPG-ART04-Review' }
  if ($CaveRepairReview) { $foreign+='CarlosRPG-P8-Perf-Cave' }
  $sentinels=@('saves/world.carlos','saves/world.backup.carlos','controller.cfg')
  if ($CaveQualityReview) { $foreign+='CarlosRPG-P8-Perf-Cave-R'; $sentinels+='slice-graphics.cfg' }
  $hashes=@{}
  foreach ($name in $foreign) {
    $root=Join-Path $env:APPDATA $name
    New-Item -ItemType Directory -Path (Join-Path $root 'saves') | Out-Null
    foreach ($item in $sentinels) {
      $path=Join-Path $root $item
      [IO.File]::WriteAllText($path,('P7F-synthetic-foreign-namespace-'+$name+'-'+$item))
      $hashes[$path]=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
    }
  }
  # The established save verifier reads this pinned historical fixture via res://../engineering.
  # Reproduce the repository-relative layout outside the exported project.
  $fixtureRelative='engineering/evidence/godot05/b_pending_work.carlos'
  $fixture=Join-Path $repo $fixtureRelative
  $fixtureStage=Join-Path $temp $fixtureRelative
  $fixtureHash='ef6fbd60a8cf56ce79538bce47403023d4a9c238e375e8afd4a61dd5da52cb9c'
  if ((Get-FileHash -LiteralPath $fixture -Algorithm SHA256).Hash.ToLowerInvariant() -ne $fixtureHash) { throw 'Historical save fixture hash changed' }
  New-Item -ItemType Directory -Path (Split-Path -Parent $fixtureStage) -Force | Out-Null
  Copy-Item -LiteralPath $fixture -Destination $fixtureStage
  if ((Get-FileHash -LiteralPath $fixtureStage -Algorithm SHA256).Hash.ToLowerInvariant() -ne $fixtureHash) { throw 'Staged historical fixture hash changed' }
  if ($CaveReview) {
    $autoload = "`n[autoload]`n" + 'CaveMeasurement="*res://p8_cave_probe.gd"' + "`n"
    [IO.File]::AppendAllText($settings,$autoload,[Text.UTF8Encoding]::new($false))
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'p8_cave_probe.gd') -Destination $stage
    $measure=if ($CaveQualityReview) { 'Measure-Cave-Q.cmd' } elseif ($CaveRepairReview) { 'Measure-Cave-R.cmd' } else { 'Measure-Cave.cmd' }
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $measure) -Destination $package
  }
  Run-Editor 'import' @('--headless','--path',$stage,'--editor','--import') '' 0
  $lab=Join-Path $stage 'verify_p7a_profiles.gd'
  if (Test-Path -LiteralPath $lab) { throw 'Profile test staging collision' }
  $env:CARLOS_P7A_TEST='1'
  Copy-Item -LiteralPath (Join-Path $repo 'tools/carlos-lab/verify_p7a_profiles.gd') -Destination $lab
  try {
    Run-Editor 'review-profiles' @('--headless','--fixed-fps','60','--quit-after','7500','--path',$stage,'--script','res://verify_p7a_profiles.gd') 'CARLOS_P7A_PROFILES' 0
  } finally {
    Remove-Item $lab,($lab+'.uid') -Force -ErrorAction SilentlyContinue
    Remove-Item Env:CARLOS_P7A_TEST -ErrorAction SilentlyContinue
  }
  $characterSaves=@(Get-ChildItem -LiteralPath (Join-Path $review 'saves/characters') -Recurse -File -Filter '*.carlos')
  if ($characterSaves.Count -lt 3) { throw 'Expected isolated character saves' }
  $env:CARLOS_LEGACY_TIMER_TEST='1'
  Run-Editor 'review-save' @('--verbose','--headless','--fixed-fps','60','--path',$stage,'--script','res://verify_saves.gd') 'CARLOS_SAVES' 12
  if (-not (Select-String -LiteralPath (Join-Path $proof 'review-save.log') -SimpleMatch 'CARLOS_SAVES PASS checks=86' -Quiet)) { throw 'Staged save verification failed' }
  Remove-Item Env:CARLOS_LEGACY_TIMER_TEST -ErrorAction SilentlyContinue
  $testSaves=@(Get-ChildItem -LiteralPath (Join-Path $review 'saves/tests') -Recurse -File -Filter '*.carlos')
  if ($testSaves.Count -le 0) { throw 'Staged saves did not resolve to review namespace' }
  $zip=Join-Path $temp 'templates.tpz'
  $templateDir=Join-Path $env:APPDATA 'Godot/export_templates/4.7.2.stable'
  New-Item -ItemType Directory -Force -Path $templateDir | Out-Null
  curl.exe -fsSL --retry 3 'https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz' -o $zip
  if ($LASTEXITCODE -ne 0) { throw 'Template download failed' }
  if (($ArtReview -or $SliceReview -or $classicReview) -and (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant() -ne 'f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011') { throw 'Pinned template hash mismatch' }
  tar.exe -xf $zip -C $temp templates/windows_release_x86_64.exe
  if ($LASTEXITCODE -ne 0) { throw 'Template extraction failed' }
  Copy-Item -LiteralPath (Join-Path $temp 'templates/windows_release_x86_64.exe') -Destination $templateDir
  $exe=Join-Path $package $exeName
  Run-Editor 'export' @('--headless','--path',$stage,'--export-release','Windows Desktop',$exe) '' 0
  if (-not (Test-Path -LiteralPath $exe) -or (Get-Item -LiteralPath $exe).Length -lt 1000000) { throw 'Export missing' }
  # Actual release binary: smoke verification plus independent default-log namespace proof.
  Run-Exe 'export-verify' @('--verbose','--headless','--fixed-fps','60','--','--verify') '' 'CARLOS_VERIFY' 12
  if ($CaveReview) {
    $env:P8_OUTPUT=$proof
    try {
      Run-Exe 'probe-smoke' @('--windowed','--rendering-method','gl_compatibility','--rendering-driver','opengl3_angle','--resolution','1366x768','--disable-vsync','--audio-driver','Dummy','--','--measure-cave','--probe-smoke') '' '' 0
      if (-not (Select-String -LiteralPath (Join-Path $proof 'probe-smoke.log') -SimpleMatch 'P8_PROBE_SMOKE [' -Quiet)) { throw 'Measurement entry not reached' }
      foreach ($image in @('entry-reference.png','entry-paired.png')) {
        if (-not (Test-Path -LiteralPath (Join-Path $proof $image))) { throw "Missing $image" }
      }
      if ($CaveQualityReview) {
        $env:P8_OUTPUT=Join-Path $proof 'quality-matrix'
        Run-Exe 'quality-matrix' @('--windowed','--rendering-method','gl_compatibility','--rendering-driver','opengl3_angle','--resolution','1366x768','--disable-vsync','--audio-driver','Dummy','--','--measure-cave','--quality-matrix') '' '' 0
        $matrix=Get-Content -Raw (Join-Path $env:P8_OUTPUT 'cave.json') | ConvertFrom-Json
        if ($matrix.visual_status -ne 'PASS' -or $matrix.comparisons.Count -ne 54 -or $matrix.quality_comparisons.Count -ne 54 -or $matrix.errors.Count -ne 0 -or @($matrix.comparisons | Where-Object { -not $_.identical -or -not $_.required }).Count -ne 0 -or @($matrix.quality_comparisons | Where-Object { $_.status -ne 'PASS' -or -not $_.same_size -or -not $_.profile_correct -or -not $_.seam_pass -or -not $_.lights_and_view_preserved }).Count -ne 0) { throw 'Windows ANGLE quality matrix failed' }
        if (-not (Select-String -LiteralPath (Join-Path $proof 'quality-matrix.log') -Pattern 'ANGLE' -Quiet)) { throw 'ANGLE renderer not proven' }
        foreach ($view in @('entry','crystals','guardian')) {
          $full=@($matrix.rows | Where-Object { $_.label -eq "1366x768-$view-full" })[0]
          $low=@($matrix.rows | Where-Object { $_.label -eq "1366x768-$view-low" })[0]
          $balanced=@($matrix.rows | Where-Object { $_.label -eq "1366x768-$view-balanced" })[0]
          if (-not $full -or -not $low -or -not $balanced -or $low.fps -le $full.fps*1.15 -or $balanced.fps -le $full.fps*1.05) { throw "No material gain on ANGLE: $view" }
        }
      } elseif ($CaveRepairReview) {
        $env:P8_OUTPUT=Join-Path $proof 'visual-matrix'
        Run-Exe 'visual-matrix' @('--windowed','--rendering-method','gl_compatibility','--rendering-driver','opengl3_angle','--resolution','1366x768','--disable-vsync','--audio-driver','Dummy','--','--measure-cave','--visual-matrix') '' '' 0
        $matrix=Get-Content -Raw (Join-Path $env:P8_OUTPUT 'cave.json') | ConvertFrom-Json
        if ($matrix.visual_status -ne 'PASS' -or $matrix.comparisons.Count -ne 27 -or $matrix.diagnostic_comparisons.Count -ne 24 -or $matrix.errors.Count -ne 0 -or @($matrix.comparisons | Where-Object { -not $_.identical -or -not $_.required }).Count -ne 0) { throw 'Windows ANGLE visual matrix failed' }
        if (-not (Select-String -LiteralPath (Join-Path $proof 'visual-matrix.log') -Pattern 'ANGLE' -Quiet)) { throw 'ANGLE renderer not proven' }
      }
    } finally { Remove-Item Env:P8_OUTPUT -ErrorAction SilentlyContinue }
  }
  # Remove only synthetic review logs so the normal executable must create a new one.
  $reviewLogs=Join-Path $review 'logs'
  if (Test-Path -LiteralPath $reviewLogs) { Remove-Item -LiteralPath $reviewLogs -Recurse -Force }
  Run-Exe 'normal-rendered-boot' @('--windowed','--rendering-method','gl_compatibility','--rendering-driver','opengl3_angle','--audio-driver','Dummy','--resolution','960x540','--quit-after','120') 'logs/godot.log' '' 0
  foreach ($path in $hashes.Keys) {
    if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $hashes[$path]) { throw 'Foreign save/config namespace changed' }
  }
  foreach ($name in $foreign) {
    $files=@(Get-ChildItem -LiteralPath (Join-Path $env:APPDATA $name) -Recurse -File)
    if ($files.Count -ne $sentinels.Count) { throw 'Unexpected file in foreign namespace' }
  }
  $hash=(Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash.ToLowerInvariant()
  $tree=(git -C $repo rev-parse HEAD:godot_game).Trim()
  $build=[ordered]@{source=(git -C $repo rev-parse HEAD).Trim();game_tree=$tree;verified_commit=$env:GITHUB_SHA;run=$env:GITHUB_RUN_ID;godot=$version;executable=$exeName;sha256=$hash;bytes=(Get-Item -LiteralPath $exe).Length;review_user_dir=$namespace;untouched_user_dirs=$foreign;source_files_identical=$checked;staging_override=$to;staging_verifier_assertion=$expectReview;staged_saves=86;synthetic_save_files=$testSaves.Count;synthetic_character_saves=$characterSaves.Count;foreign_sentinels_preserved=$hashes.Count;actual_export_verify='PASS';production_momentum_default='PASS';spell_input_bindings='PASS';normal_rendered_boot_exit=0;owner_acceptance_pending=$true}
  if ($CaveReview) {
    $build['review_only_autoload']='CaveMeasurement'
    $build['paired_render_smoke']='PASS'
    if ($CaveQualityReview) { $build['windows_angle_visual_matrix']=54; $build['windows_angle_lower_quality_matrix']=54 } elseif ($CaveRepairReview) { $build['windows_angle_visual_matrix']=27 }
  }
  $build | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $package 'BUILD.json') -Encoding utf8
  $build | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $proof 'BUILD.json') -Encoding utf8
  "$hash  $exeName" | Set-Content -LiteralPath (Join-Path $package 'SHA256SUMS.txt') -Encoding ascii
  $guide=Join-Path $repo $guideName
  $packagedGuide=Join-Path $package 'README-AR.md'
  if ($artDirectionReview) {
    $revision="https://github.com/daboolgame123-creator/Carlos-RPG/blob/$($build.source)"
    $readme=[IO.File]::ReadAllText($guide).Replace('](evidence/', "]($revision/docs/evidence/").Replace('](../', "]($revision/")
    [IO.File]::WriteAllText($packagedGuide,$readme,[Text.UTF8Encoding]::new($false))
  } else {
    Copy-Item -LiteralPath $guide -Destination $packagedGuide
  }
  Write-Host ('CARLOS_P7F_REVIEW_EXPORT '+($build | ConvertTo-Json -Depth 8 -Compress))
} finally {
  foreach ($key in $previous.Keys) { [Environment]::SetEnvironmentVariable($key,$previous[$key],'Process') }
  Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
  git -C $repo diff --exit-code HEAD -- godot_game
  if ($LASTEXITCODE -ne 0) { throw 'Tracked product mutation' }
}
