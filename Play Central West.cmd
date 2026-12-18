@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\carlos-lab\start-p9-adventure-review.ps1" -West -Continue
if errorlevel 1 pause
