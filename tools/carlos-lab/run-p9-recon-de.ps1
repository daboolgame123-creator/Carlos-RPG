param(
    [Parameter(Mandatory)][string] $Checkout,
    [Parameter(Mandatory)][string] $Godot,
    [Parameter(Mandatory)][string] $OutputDir,
    [Parameter(Mandatory)][string] $RuntimeDir,
    [Parameter(Mandatory)][ValidateSet('elevation', 'default', 'historical', 'probes')][string] $Suite
)

$ErrorActionPreference = 'Stop'
$checkoutPath = (Resolve-Path -LiteralPath $Checkout).Path
$project = Join-Path $checkoutPath 'godot_game'
$env:CARLOS_P7A_TEST = '1'
$env:CARLOS_P9_WEST_TEST = '1'
$env:CARLOS_LEGACY_TIMER_TEST = if ($Suite -eq 'historical') { '1' } else { '0' }
New-Item -ItemType Directory -Force -Path $OutputDir, $RuntimeDir | Out-Null
$OutputDir = (Resolve-Path -LiteralPath $OutputDir).Path
$RuntimeDir = (Resolve-Path -LiteralPath $RuntimeDir).Path

$fixturePaths = switch ($Suite) {
    'default' { 'engineering/evidence/godot06/legacy05.carlos'; 'engineering/evidence/godot06d/legacy06c.carlos' }
    'historical' { 'engineering/evidence/godot05/b_pending_work.carlos'; 'engineering/evidence/godot07b1/legacy/alive.carlos' }
    'probes' { 'engineering/evidence/godot07b1/legacy/alive.carlos' }
}
foreach ($fixture in $fixturePaths) {
    if (!(Test-Path -LiteralPath (Join-Path $checkoutPath $fixture) -PathType Leaf)) {
        throw "Missing checked-in test fixture: $fixture"
    }
}

# The probe set deliberately runs historical expectations under the product
# policy as well. Its original failures remain failures, with separate logs.
$legacyProbes = @(
    @('sword-sweep', 'verify_sword_sweep.gd', 'CARLOS_SWORD_SWEEP', 130),
    @('hammer-leap', 'verify_hammer_slam.gd', 'CARLOS_HAMMER_SLAM', 68),
    @('dagger-approach', 'verify_player_dagger.gd', 'CARLOS_PLAYER_DAGGER', 324),
    @('cave-archer', 'verify_cave_archer.gd', 'CARLOS_CAVE_ARCHER', 54),
    @('controller', 'verify_player_controller.gd', 'CARLOS_PLAYER_CONTROLLER', 1),
    @('resources', 'verify_combat_resources.gd', 'CARLOS_COMBAT_RESOURCES', 1),
    @('combat-poses', 'verify_combat_poses.gd', 'CARLOS_COMBAT_POSES', 1),
    @('hit-feedback', 'verify_hit_feedback.gd', 'CARLOS_HIT_FEEDBACK', 1)
)

$gates = switch ($Suite) {
    'elevation' {
        ,@('navigation', 'labs/elevation/verify_elevation.gd', 'CARLOS_P9_ELEVATION PASS 111/111', 0)
        ,@('displacement', 'labs/elevation/verify_elevation_displacement.gd', 'CARLOS_P9_ELEVATION_DISPLACEMENT', 224)
    }
    'default' {
        ,@('focused-ability', (Join-Path $checkoutPath 'tools/carlos-lab/verify_p6e_ability.gd'), 'CARLOS_P6E_ABILITY', 60)
        ,@('movement', (Join-Path $checkoutPath 'tools/carlos-lab/verify_p5a_movement.gd'), 'CARLOS_P5A_BASELINE', 196)
        ,@('dodge', 'verify_player_dodge.gd', 'CARLOS_PLAYER_DODGE', 91)
        ,@('combat', 'verify_combat.gd', 'CARLOS_COMBAT PASS', 0)
        ,@('character-animation', 'world_authoring/character_animation/verify.gd', 'P9_ANIMATION', 1)
        ,@('combat-animation', 'world_authoring/combat_animation/verify.gd', 'P9_COMBAT_ANIMATION', 1)
        ,@('west', 'world_authoring/verify_central_west.gd', 'CARLOS_P9_WEST', 190)
        ,@('cave', 'verify_cave_playthrough.gd', 'CARLOS_CAVE_PLAYTHROUGH', 50)
        ,@('lifecycle', 'verify_lifecycle.gd', 'CARLOS_LIFECYCLE PASS', 0)
        ,@('progression', 'verify_progression.gd', 'CARLOS_PROGRESSION PASS', 0)
    }
    'historical' {
        $legacyProbes | ForEach-Object { ,$_ }
        ,@('sword-combo', 'verify_sword_combo_live.gd', 'CARLOS_SWORD_COMBO_LIVE', 48)
        ,@('spear', 'verify_player_spear.gd', 'CARLOS_PLAYER_SPEAR', 1)
        ,@('archer-kick', 'verify_archer_tactics.gd', 'CARLOS_ARCHER_TACTICS', 97)
        ,@('guard', 'verify_player_guard.gd', 'CARLOS_PLAYER_GUARD', 1)
        ,@('roll-cancel', 'verify_roll_cancel.gd', 'CARLOS_ROLL_CANCEL', 1)
        ,@('optional-momentum', 'verify_combat_momentum.gd', 'CARLOS_COMBAT_MOMENTUM', 1)
        ,@('saves', 'verify_saves.gd', 'CARLOS_SAVES PASS', 0)
        ,@('guild-saves', 'verify_guild_saves.gd', 'CARLOS_GUILD_SAVES PASS', 0)
    }
    'probes' { $legacyProbes | ForEach-Object { ,$_ } }
}

function Set-IsolatedData($Name) {
    $directory = New-Item -ItemType Directory -Force -Path (Join-Path $RuntimeDir $Name)
    $env:APPDATA = $directory.FullName
    $env:LOCALAPPDATA = $directory.FullName
}

function Get-FatalLogLines([string[]] $Lines) {
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $line = $Lines[$i]
        if ($line -match '^(SCRIPT ERROR|ERROR|FATAL|Parse Error):' -and
            $line -cne 'ERROR: Failed to read the root certificate store.') {
            $line
            if ($i + 1 -lt $Lines.Count -and $Lines[$i + 1] -match '^\s+at:') {
                $Lines[$i + 1].Trim()
            }
        }
    }
}

Set-IsolatedData 'import'
$importLog = Join-Path $OutputDir 'import.log'
& $Godot --headless --audio-driver Dummy --path $project --editor --import *> $importLog
if ($LASTEXITCODE -ne 0 -or (Get-FatalLogLines @(Get-Content -LiteralPath $importLog)).Count -ne 0) {
    Get-Content -LiteralPath $importLog -Tail 35
    throw 'Godot project import failed'
}

$results = foreach ($gate in $gates) {
    $name, $scriptPath, $marker, $minimum = $gate
    if (![IO.Path]::IsPathRooted($scriptPath)) { $scriptPath = "res://$scriptPath" }
    Set-IsolatedData $name
    $log = Join-Path $OutputDir "$name.log"
    & $Godot --headless --audio-driver Dummy --fixed-fps 60 --quit-after 22000 --path $project --script $scriptPath -- "--output=$OutputDir/$name" *> $log
    $exitCode = $LASTEXITCODE
    $lines = @(Get-Content -LiteralPath $log)
    $summary = $lines | Where-Object { $_.StartsWith($marker) } | Select-Object -Last 1
    $checks = $null
    $failures = @()
    $validSummary = [bool]$summary
    if ($minimum -gt 0 -and $summary) {
        try {
            $proof = $summary.Substring($marker.Length).Trim() | ConvertFrom-Json
            $checks = [int]$proof.checks
            $failures = @($proof.errors)
            $validSummary = $null -ne $proof.checks -and $null -ne $proof.errors
        } catch { $validSummary = $false }
    } elseif ($name -eq 'navigation' -and $summary) {
        $checks = 111
    }
    $fatal = @(Get-FatalLogLines $lines)
    $enoughChecks = $minimum -eq 0 -or $checks -ge $minimum
    $passed = $exitCode -eq 0 -and $validSummary -and $enoughChecks -and $failures.Count -eq 0 -and $fatal.Count -eq 0
    $status = if ($passed) { 'PASS' } else { 'FAIL' }
    Write-Host "$Suite / $name / $status / checks=$checks / exit=$exitCode"
    if (!$passed) { $failures | ForEach-Object { Write-Host "  $_" } }
    [ordered]@{
        name = $name; suite = $Suite; passed = $passed; exit_code = $exitCode; checks = $checks
        minimum = [int]$minimum; has_valid_summary = $validSummary; assertions = $failures; fatal_log = $fatal
        leak_warnings = @($lines | Where-Object { $_ -match 'ObjectDB instances leaked|RID allocations of type|resources still in use' })
    }
}

@($results) | ConvertTo-Json -Depth 7 | Set-Content -Encoding utf8 (Join-Path $OutputDir 'results.json')
if (@($results | Where-Object { !$_.passed }).Count -ne 0) { exit 1 }
