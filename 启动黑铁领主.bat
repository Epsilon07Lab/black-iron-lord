@echo off
cd /d "%~dp0"
start "" /b wscript.exe "%~dp0desktop\launch-silent.vbs"
exit /b 0
