# P5A: bounded, historically reproduced combat_audio shutdown debt only.
# No blanket ignore of stderr, engine errors, InputMap, RID or script errors.
# These stdout lines may interleave with stderr native frames. The main
# audit still checks all diagnostics and leak detail; none is discarded.
function Test-P5ACleanupStdout {
  param([string]$Line)
  if ($Line -eq '' -or $Line -cmatch '^(?:Leaked instance: |Resource still in use: |Orphan StringName: |StringName: \d+ unclaimed string names at exit\.$)') { return $true }
  if ($Line -cmatch '^Hint: Leaked instances typically happen when nodes are removed from the scene tree \(.+\) but not freed \(.+\)\.$') { return $true }
  return ($Line -cin @('XR: Clearing primary interface','XR: Removed interface "Native mobile"','XR: Removed interface "OpenXR"'))
}

function Get-P5ALogAudit {
  param([string[]]$Lines,[string]$Marker,[int]$MaxLeaks)
  $unexpected = [System.Collections.Generic.List[string]]::new()
  $markers = 0; $leakWarnings = 0; $resourceErrors = 0
  $reportedLeaks = 0; $nodes = 0; $scripts = 0; $nativeClasses = 0
  $scriptRefs = 0; $resourceDetails = 0; $orphans = 0; $pathDiagnostics = 0
  $seenMarker = $false
  $matchedPathFrames = [System.Collections.Generic.HashSet[int]]::new()
  $audioNames = @('ARCHER_RELEASE','STAGGER_BREAK','_ready','last_kind','RATE','BOW_THIRD_RELEASE','last_sample','MIN_INTERVAL','"combat_audio.gd"','SWORD_EDGE','stagger_events','GUARDIAN_WINDUP','_remaining','GUARDIAN_RUSH','trigger','events','ARCHER_CHARGE','Node','_voices','trigger_stagger','SWORD_FINISH','advance','BOW_THIRD_DRAW','GUARDIAN_SLAM','HAMMER_SLAM','make_sample','Hit')
  $normalized = @($Lines | ForEach-Object { ($_ -replace '\x1B\[[0-?]*[ -/]*[@-~]','').Trim() })
  for ($i=0; $i -lt $normalized.Count; $i++) {
    $line = $normalized[$i]
    if ($Marker -and $line.StartsWith($Marker+' ',[StringComparison]::Ordinal)) {
      $markers++
      $seenMarker = $true
      continue
    }
    if ($line -match '^WARNING: (\d+) ObjectDB instances were leaked at exit(?: \(run with .+ for details\))?\.$') {
      $count = [int]$Matches[1]
      if ($seenMarker -and $MaxLeaks -gt 0 -and $count -ge 3 -and $count -le $MaxLeaks) {
        $leakWarnings++; $reportedLeaks += $count; continue
      }
    }
    if ($line -match '^ERROR: 1 resources still in use at exit(?: \(run with --verbose for details\))?\.$') {
      if ($seenMarker -and $MaxLeaks -gt 0) { $resourceErrors++; continue }
    }
    if ($seenMarker -and $MaxLeaks -gt 0) {
      if ($line -match '^Leaked instance: Node:\d+ - Node path:\s*$') { $nodes++; continue }
      if ($line -match '^Leaked instance: GDScript:\d+ - Reference count: (\d+)$') { $scripts++; $scriptRefs += [int]$Matches[1]; continue }
      if ($line -match '^Leaked instance: GDScriptNativeClass:\d+ - Reference count: 1$') { $nativeClasses++; continue }
      if ($line -ceq 'Resource still in use: res://combat_audio.gd (GDScript)') { $resourceDetails++; continue }
      if ($line -match '^Orphan StringName: (.+) \(static: \d+, total: \d+\)$' -and $Matches[1] -cin $audioNames) { $orphans++; continue }
      # Verified from complete artifact 16565087895: verbose ObjectDB cleanup
      # tries to print the path of each orphan. Exact source, post-warning,
      # no GDScript backtrace and count equal to orphan nodes are required.
      if ($line -ceq 'ERROR: Cannot get path of node as it is not in a scene tree.' -and $leakWarnings -eq 1) {
        $frame = $i+1
        while ($frame -lt $normalized.Count -and (Test-P5ACleanupStdout -Line $normalized[$frame])) { $frame++ }
        if ($frame -lt $normalized.Count -and $normalized[$frame] -ceq 'at: get_path (scene/main/node.cpp:2431)' -and $matchedPathFrames.Add($frame)) {
          $after = $frame+1
          while ($after -lt $normalized.Count -and (Test-P5ACleanupStdout -Line $normalized[$after])) { $after++ }
          if ($after -ge $normalized.Count -or $normalized[$after] -notmatch '^GDScript backtrace') {
            $pathDiagnostics++
            continue
          }
        }
      }
      if ($line -ceq 'at: get_path (scene/main/node.cpp:2431)' -and $matchedPathFrames.Contains($i)) { continue }
    }
    if ($line -match '^(?:SCRIPT ERROR|ERROR|WARNING|FATAL(?: ERROR)?|Parse Error|Leaked instance|Resource still in use|Orphan StringName):|^GDScript backtrace|^at: get_path \(scene/main/node\.cpp:2431\)$') { $unexpected.Add($line) }
  }
  if ($Marker -and $markers -ne 1) { $unexpected.Add("Expected exactly one final marker $Marker; got $markers") }
  $hasDebt = ($leakWarnings+$resourceErrors+$nodes+$scripts+$nativeClasses+$resourceDetails+$orphans+$pathDiagnostics -gt 0)
  if ($hasDebt -and ($leakWarnings -ne 1 -or $resourceErrors -ne 1 -or $resourceDetails -ne 1 -or $scripts -ne 1 -or $nativeClasses -ne 1 -or $scriptRefs -ne $nodes -or $pathDiagnostics -ne $nodes -or ($nodes+$scripts+$nativeClasses) -ne $reportedLeaks)) {
    $unexpected.Add('Shutdown debt did not match complete verbose combat_audio signature')
  }
  return [pscustomobject]@{
    markers=$markers; reported_leaks=$reportedLeaks; max_inherited_leaks=$MaxLeaks
    orphan_nodes=$nodes; script_instances=$scripts; script_reference_count=$scriptRefs; native_class_instances=$nativeClasses
    resource_errors=$resourceErrors; combat_audio_resources=$resourceDetails; verbose_orphan_path_diagnostics=$pathDiagnostics
    orphan_stringnames=$orphans; unexpected=@($unexpected.ToArray()); passed=($unexpected.Count -eq 0)
  }
}

function Test-P5ALogPolicy {
  param([string]$Output)
  $marker = 'CARLOS_TEST'
  $ok = @('CARLOS_TEST {}')
  $known = $ok + @(
    'WARNING: 3 ObjectDB instances were leaked at exit (run with `--verbose` for details).',
    'Leaked instance: GDScriptNativeClass:123 - Reference count: 1',
    'Leaked instance: GDScript:456 - Reference count: 1',
    'Leaked instance: Node:789 - Node path: ',
    'Resource still in use: res://combat_audio.gd (GDScript)',
    'ERROR: Cannot get path of node as it is not in a scene tree.',
    '   at: get_path (scene/main/node.cpp:2431)',
    'ERROR: 1 resources still in use at exit.',
    'Orphan StringName: events (static: 0, total: 4)'
  )
  $tests = @(
    @{name='clean';lines=$ok;max=3;pass=$true},
    @{name='inherited_verbose_signature';lines=$known;max=3;pass=$true},
    @{name='inputmap_error';lines=@('ERROR: The InputMap action "move_left" doesn''t exist.')+$ok;max=3;pass=$false},
    @{name='script_error_after_marker';lines=$ok+@('SCRIPT ERROR: Invalid access');max=3;pass=$false},
    @{name='unexpected_warning';lines=$ok+@('WARNING: unexpected');max=3;pass=$false},
    @{name='rid_leak';lines=$known+@('ERROR: 1 RID allocations of type P11GodotArea2D were leaked at exit.');max=3;pass=$false},
    @{name='too_many_leaks';lines=$known;max=2;pass=$false},
    @{name='unexpected_resource';lines=@($known | ForEach-Object { $_ -replace 'combat_audio\.gd','unexpected.gd' });max=3;pass=$false},
    @{name='unexpected_node_type';lines=@($known | ForEach-Object { $_ -replace 'Node:789 - Node path: ','AudioStreamPlayer:789 - Node path: ' });max=3;pass=$false},
    @{name='missing_detail';lines=@($known | Where-Object { $_ -notmatch '^Resource still in use:' });max=3;pass=$false},
    @{name='before_marker';lines=@($known[1..($known.Count-1)])+$ok;max=3;pass=$false},
    @{name='missing_marker';lines=@('ordinary output');max=3;pass=$false},
    @{name='duplicate_marker';lines=$ok+$ok;max=3;pass=$false},
    @{name='debt_in_clean_case';lines=$known;max=0;pass=$false},
    @{name='extra_path_diagnostic';lines=$known+@('ERROR: Cannot get path of node as it is not in a scene tree.','at: get_path (scene/main/node.cpp:2431)');max=3;pass=$false},
    @{name='wrong_path_source';lines=@($known | ForEach-Object { $_ -replace 'node\.cpp:2431','node.cpp:9999' });max=3;pass=$false},
    @{name='missing_path_diagnostic';lines=@($known | Where-Object { $_ -notmatch '^(?:ERROR: Cannot get path| +at: get_path)' });max=3;pass=$false},
    @{name='wrong_script_refs';lines=@($known | ForEach-Object { $_ -replace 'GDScript:456 - Reference count: 1','GDScript:456 - Reference count: 2' });max=3;pass=$false},
    @{name='unknown_orphan_name';lines=$known+@('Orphan StringName: other_script (static: 0, total: 1)');max=3;pass=$false},
    @{name='path_error_with_script_trace';lines=@($known | ForEach-Object { $_; if ($_ -match 'at: get_path') { 'GDScript backtrace (most recent call first):' } });max=3;pass=$false},
    @{name='interleaved_known_cleanup';lines=@($known | Where-Object { $_ -notmatch '^Leaked instance: Node:' } | ForEach-Object { if ($_ -match 'at: get_path') { 'Leaked instance: Node:789 - Node path: '; 'XR: Removed interface "OpenXR"' }; $_ });max=3;pass=$true},
    @{name='interleaved_unexpected_error';lines=@($known | ForEach-Object { if ($_ -match 'at: get_path') { 'ERROR: unexpected between streams' }; $_ });max=3;pass=$false},
    @{name='interleaved_unrelated_output';lines=@($known | ForEach-Object { if ($_ -match 'at: get_path') { 'Unrelated gameplay output' }; $_ });max=3;pass=$false},
    @{name='interleaved_script_trace';lines=@($known | ForEach-Object { $_; if ($_ -match 'at: get_path') { 'XR: Removed interface "OpenXR"'; 'GDScript backtrace (most recent call first):' } });max=3;pass=$false},
    @{name='unpaired_native_frame';lines=$ok+@('at: get_path (scene/main/node.cpp:2431)');max=3;pass=$false}
  )
  $results = @()
  foreach ($test in $tests) {
    $audit = Get-P5ALogAudit -Lines $test.lines -Marker $marker -MaxLeaks $test.max
    if ($audit.passed -ne $test.pass) { throw "Log policy self-test failed: $($test.name)" }
    $results += [pscustomobject]@{name=$test.name;expected_pass=$test.pass;actual_pass=$audit.passed}
  }
  $results | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $Output -Encoding utf8
  Write-Host "CARLOS_P5A_LOG_POLICY PASS cases=$($results.Count)"
}
