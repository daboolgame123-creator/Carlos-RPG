param([string]$Godot, [switch]$SkipVerified, [switch]$OnlyRecord, [string]$OutputDirectory)
$ErrorActionPreference='Stop'
$repository=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$scratch=Join-Path $repository '.pixel-qa/p4c'
if (!$Godot) { $Godot=Join-Path $scratch 'engine/Godot_v4.7.2-stable_win64_console.exe' }
$native=$Godot.Replace('_console.exe','.exe')
$proof=if ($OutputDirectory) { [IO.Path]::GetFullPath($OutputDirectory) } else { Join-Path $scratch 'evidence' }
New-Item -ItemType Directory -Force -Path $proof | Out-Null
$oldAppData=$env:APPDATA
$oldLocal=$env:LOCALAPPDATA
try {
    $env:APPDATA=Join-Path $scratch 'user'
    $env:LOCALAPPDATA=Join-Path $scratch 'local-user'
    $tasks=if ($OnlyRecord) { @('record') } elseif ($SkipVerified) { @('verify_live','record') } else { @('verify','verify_live','record') }
    foreach ($task in $tasks) {
        $log=Join-Path $scratch "$task-final.log"
        $arguments=@('--path', (Join-Path $repository 'godot_game'), '--windowed', '--resolution', '640x360', '--script', "res://p4c/$task.gd", '--log-file', $log)
        if ($task -eq 'record') {
            $arguments+=@('--fixed-fps','30','--write-movie',(Join-Path $proof 'p4c-motion-combat.avi'))
        } else {
            $arguments+=@('--',"--output=$proof")
        }
        $process=Start-Process -FilePath $Godot -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $scratch "$task-final-stdout.txt") -RedirectStandardError (Join-Path $scratch "$task-final-stderr.txt")
        $peak=0L
        $working=0L
        while (!$process.HasExited) {
            foreach ($child in @(Get-Process -Name 'Godot_v4.7.2-stable_win64' -ErrorAction SilentlyContinue)) {
                if ($child.Path -eq $native) {
                    $peak=[Math]::Max($peak,$child.PeakWorkingSet64)
                    $working=[Math]::Max($working,$child.WorkingSet64)
                }
            }
            Start-Sleep -Milliseconds 250
            $process.Refresh()
        }
        $process.WaitForExit()
        # Some Windows PowerShell 5 hosts lose the native ExitCode after
        # Refresh. Keep null as unknown, and require the engine's own marker.
        $marker=if ($task -eq 'verify') { 'P4C_VERIFY .*"errors":\[\]' } elseif ($task -eq 'record') { 'Done recording movie at path:' } else { 'P4C_LIVE B-night' }
        $markerFile=if ($task -eq 'record') { Join-Path $scratch "$task-final-stdout.txt" } else { $log }
        $completed=[bool](Select-String -LiteralPath $markerFile -Pattern $marker -Quiet)
        @{task=$task;native_exit=$process.ExitCode;engine_completion_marker=$completed;peak_working_set_bytes=$peak;max_sampled_working_set_bytes=$working;sample_interval_ms=250} | ConvertTo-Json | Set-Content (Join-Path $proof "$task-process-memory.json") -Encoding utf8
        if (($null -ne $process.ExitCode -and $process.ExitCode -ne 0) -or !$completed -or (Select-String -LiteralPath $log -Pattern 'SCRIPT ERROR|Parse Error|Shader compilation failed' -Quiet)) { throw "$task failed; inspect $log" }
        Write-Output "P4C_EVIDENCE $task complete peak=$peak"
    }
} finally {
    $env:APPDATA=$oldAppData
    $env:LOCALAPPDATA=$oldLocal
}
