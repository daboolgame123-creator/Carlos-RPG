@echo off
setlocal
set "CARLOS_SKY_TRIAL=1"
set "CARLOS_WORLD_MODE=river"
call "%~dp0Play Carlos Pixel World.cmd" %*
exit /b %errorlevel%
