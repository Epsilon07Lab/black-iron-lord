@echo off
setlocal

if exist "%~dp0exports\BlackIronLord.exe" (
  start "" "%~dp0exports\BlackIronLord.exe"
  exit /b 0
)

set "GODOT_EXE="

if defined GODOT_BIN (
  if exist "%GODOT_BIN%" (
    set "GODOT_EXE=%GODOT_BIN%"
    goto :launch
  )
)

if exist "%LOCALAPPDATA%\Programs\Godot\4.7.2-stable\Godot_v4.7.2-stable_win64.exe" (
  set "GODOT_EXE=%LOCALAPPDATA%\Programs\Godot\4.7.2-stable\Godot_v4.7.2-stable_win64.exe"
  goto :launch
)

for %%I in (godot4.exe godot.exe Godot_v4.7.2-stable_win64.exe) do (
  where %%I >nul 2>nul
  if not errorlevel 1 (
    set "GODOT_EXE=%%I"
    goto :launch
  )
)

echo [Black Iron Lord] Neither exports\BlackIronLord.exe nor Godot 4.7.2-stable was found.
echo Please download Godot_v4.7.2-stable_win64.exe.zip from:
echo   https://github.com/godotengine/godot/releases/tag/4.7.2-stable
echo Extract it to:
echo   %LOCALAPPDATA%\Programs\Godot\4.7.2-stable\
echo Or set environment variable GODOT_BIN to your Godot 4.7.2 executable.
pause
exit /b 1

:launch
pushd "%~dp0godot"
start "" "%GODOT_EXE%" --path .
popd
exit /b 0
