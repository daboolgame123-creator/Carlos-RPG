@echo off
setlocal
cd /d "%~dp0"
set "P8_OUTPUT=%~dp0measure-%RANDOM%"
set "P8_VIDEO="
start "" /wait "Carlos-RPG-P8-Cave.exe" --windowed --resolution 1366x768 --disable-vsync --audio-driver Dummy --script res://p8_cave_probe.gd
if not exist "%P8_OUTPUT%\cave.json" (echo No report. & pause & exit /b 1)
explorer "%P8_OUTPUT%"
