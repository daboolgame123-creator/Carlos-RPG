param([string]$Godot)
$ErrorActionPreference='Stop'
$repository=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$scratch=Join-Path $repository '.pixel-qa/p4c'
if (!$Godot) { $Godot=Join-Path $scratch 'engine/Godot_v4.7.2-stable_win64_console.exe' }
$proof=Join-Path $scratch 'regression'
New-Item -ItemType Directory -Force $proof | Out-Null
$previousAppData=$env:APPDATA
$results=@()
try {
    $env:APPDATA=Join-Path $scratch 'regression-user'
    New-Item -ItemType Directory -Force $env:APPDATA | Out-Null
    $tests=@('combat','combat_repairs','player_dodge','combat_resources','combat_poses','hit_feedback','sword_combo_model','sword_combo_live','sword_feel','sword_sweep','roll_cancel','goblin_poise','goblin_utility','goblin_pressure','goblin_tactics','archer_tactics','integrated_spacing','combat_momentum','hammer_slam','hammer_combo','player_axe','player_bow','player_spear','player_dagger','player_guard','player_special','player_aim','player_controller','combat_balance','progression','world_speed','saves','guild_saves','mount','armory','cave_complete')
    foreach ($test in $tests) {
        $output=Join-Path $proof $test
        New-Item -ItemType Directory -Force $output | Out-Null
        $log=Join-Path $output 'engine.log'
        # Windows PowerShell 5 treats native stderr as ErrorRecord. Preserve
        # it without aborting on this host's unrelated certificate-store error.
        $ErrorActionPreference='Continue'
        & $Godot --headless --fixed-fps 60 --path (Join-Path $repository 'godot_game') --script "res://verify_$test.gd" --log-file $log -- "--output=$output" 1> (Join-Path $output 'stdout.txt') 2> (Join-Path $output 'stderr.txt')
        $code=$LASTEXITCODE
        $ErrorActionPreference='Stop'
        $scriptError=Select-String -LiteralPath $log -Pattern 'SCRIPT ERROR|Parse Error' -Quiet
        $results+=@{test=$test;exit=$code;script_error=[bool]$scriptError}
        Write-Output "P4C_REGRESSION $test exit=$code script_error=$scriptError"
    }
    $results | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $proof 'results.json') -Encoding utf8
    if (@($results | Where-Object { $_.exit -ne 0 -or $_.script_error }).Count) { exit 1 }
} finally { $env:APPDATA=$previousAppData }
