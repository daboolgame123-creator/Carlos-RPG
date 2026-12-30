@echo off
setlocal EnableExtensions DisableDelayedExpansion
set "PROJECT=%~dp0godot_game"
set "SURFACE=res://world_blockout/surface.tscn"

if not exist "%PROJECT%\world_blockout\surface.tscn" (
    >&2 echo The Carlos world scene was not found beside this launcher.
    exit /b 1
)

if defined GODOT_EDITOR goto check_editor
if exist "%~dp0tools\godot\Godot.exe" set "GODOT_EDITOR=%~dp0tools\godot\Godot.exe"
if exist "%~dp0tools\godot\Godot.exe" goto check_editor
for %%G in (Godot.exe) do set "GODOT_EDITOR=%%~$PATH:G"
if defined GODOT_EDITOR goto check_editor
set "GODOT_DOWNLOAD=%USERPROFILE%\Downloads\Godot_v4.7.2-stable_win64.exe"
if exist "%GODOT_DOWNLOAD%\Godot_v4.7.2-stable_win64_console.exe" set "GODOT_EDITOR=%GODOT_DOWNLOAD%\Godot_v4.7.2-stable_win64_console.exe"
if defined GODOT_EDITOR goto check_editor
if exist "%GODOT_DOWNLOAD%" if not exist "%GODOT_DOWNLOAD%\NUL" set "GODOT_EDITOR=%GODOT_DOWNLOAD%"

:check_editor
if not defined GODOT_EDITOR goto missing_editor
if not exist "%GODOT_EDITOR%" goto missing_editor
if exist "%PROJECT%\.godot\global_script_class_cache.cfg" goto play
"%GODOT_EDITOR%" --headless --path "%PROJECT%" --import
if errorlevel 1 exit /b 1

:play
"%GODOT_EDITOR%" --path "%PROJECT%" --windowed --scene "%SURFACE%" %*
exit /b %errorlevel%

:missing_editor
>&2 echo Godot 4.7.2 is required. Set GODOT_EDITOR to the full path to your local Godot executable.
pause
exit /b 1
