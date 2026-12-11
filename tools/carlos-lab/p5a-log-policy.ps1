# P5A: only bounded, historically reproduced combat_audio shutdown debt is allowed.
# No blanket ignore of stderr, engine errors, InputMap, RID or script errors.
function Get-P5ALogAudit {
  param([string[]]$Lines,[string]$Marker,[int]$MaxLeaks)
  $unexpected = [System.Collections.Generic.List[string]]::new()
  $markers = 0; $leakWarnings = 0; $resourceErrors = 0
  $reportedLeaks = 0; $nodes = 0; $scripts = 0; $nativeClasses = 0
  $resourceDetails = 0; $orphans = 0
  $seenMarker = $false
  foreach ($raw in $Lines) {
    $line = ($raw -replace '\x1B\[[0-?]*[ -/]*[@-~]','').Trim()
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
      if ($line -match '^Leaked instance: GDScript:\d+ - Reference count: \d+$') { $scripts++; continue }
      if ($line -match '^Leaked instance: GDScriptNativeClass:\d+ - Reference count: \d+$') { $nativeClasses++; continue }
      if ($line -ceq 'Resource still in use: res://combat_audio.gd (GDScript)') { $resourceDetails++; continue }
      if ($line -match '^Orphan StringName: ') { $orphans++; continue }
    }
    if ($line -match '^(?:SCRIPT ERROR|ERROR|WARNING|FATAL(?: ERROR)?|Parse Error|Leaked instance|Resource still in use|Orphan StringName):') { $unexpected.Add($line) }
  }
  if ($Marker -and $markers -ne 1) { $unexpected.Add("Expected exactly one final marker $Marker; got $markers") }
  $hasDebt = ($leakWarnings+$resourceErrors+$nodes+$scripts+$nativeClasses+$resourceDetails+$orphans -gt 0)
  if ($hasDebt -and ($leakWarnings -ne 1 -or $resourceErrors -ne 1 -or $resourceDetails -ne 1 -or $scripts -ne 1 -or $nativeClasses -ne 1 -or ($nodes+$scripts+$nativeClasses) -ne $reportedLeaks)) {
    $unexpected.Add('Shutdown debt did not match complete verbose combat_audio signature')
  }
  return [pscustomobject]@{
    markers=$markers; reported_leaks=$reportedLeaks; max_inherited_leaks=$MaxLeaks
    orphan_nodes=$nodes; script_instances=$scripts; native_class_instances=$nativeClasses
    resource_errors=$resourceErrors; combat_audio_resources=$resourceDetails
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
    @{name='debt_in_clean_case';lines=$known;max=0;pass=$false}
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
