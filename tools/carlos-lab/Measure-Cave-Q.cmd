@echo off
setlocal
cd /d "%~dp0"
set "P8_OUTPUT=%~dp0measure-Q-%RANDOM%-%RANDOM%"
set "P8_VIDEO="
start "" /wait "Carlos-RPG-P8-Cave-Q.exe" --windowed --resolution 1366x768 --disable-vsync --audio-driver Dummy -- --measure-cave --quality-matrix
set "CODE=%ERRORLEVEL%"
if not exist "%P8_OUTPUT%\cave.json" (echo No report. & pause & exit /b 1)
explorer "%P8_OUTPUT%"
if not "%CODE%"=="0" (echo VISUAL OR MEASUREMENT FAILURE. Please send cave.json. & pause)
exit /b %CODE%
