@echo off
setlocal EnableExtensions DisableDelayedExpansion

set "PROJECT_DIR=%~dp0godot"
set "EXPORT_EXE=%~dp0exports\BlackIronLord.exe"
set "VERIFY_STARTUP="
set "USE_EXPORT="
set "RUN_DIR="
set "EXE="

:parse_args
if "%~1"=="" goto :choose_build
if /i "%~1"=="--verify-startup" goto :set_verify
if /i "%~1"=="--smoke-test" goto :set_verify
if /i "%~1"=="--export" goto :set_export
if /i "%~1"=="--help" goto :help
echo [Black Iron Lord] Unknown option: "%~1" 1>&2
echo Usage: %~nx0 [--verify-startup] [--export] 1>&2
exit /b 2

:set_verify
set "VERIFY_STARTUP=1"
shift
goto :parse_args

:set_export
set "USE_EXPORT=1"
shift
goto :parse_args

:help
echo Usage: %~nx0 [--verify-startup] [--export]
echo --verify-startup  Run a headless startup check with isolated user data.
echo --export          Explicitly run exports\BlackIronLord.exe.
exit /b 0

:choose_build
set "RUN_PREFIX=BlackIronLord-launch"
if defined VERIFY_STARTUP set "RUN_PREFIX=BlackIronLord-smoke"
:pick_log_dir
set "RUN_DIR=%TEMP%\%RUN_PREFIX%-%RANDOM%-%RANDOM%"
if exist "%RUN_DIR%" goto :pick_log_dir
mkdir "%RUN_DIR%" 2>nul
if errorlevel 1 goto :log_failed
echo [Black Iron Lord] Logs: "%RUN_DIR%"

if defined USE_EXPORT goto :find_export
rem A source checkout must not silently launch a stale exported binary.
if exist "%PROJECT_DIR%\project.godot" goto :find_godot

:find_export
if not exist "%EXPORT_EXE%" goto :build_missing
set "EXE=%EXPORT_EXE%"
set "USE_EXPORT=1"
goto :prepare_run

:find_godot
if defined GODOT_BIN goto :use_override
set "INSTALLED=%LOCALAPPDATA%\Programs\Godot\4.7.2-stable"
if exist "%INSTALLED%\Godot_v4.7.2-stable_win64_console.exe" set "EXE=%INSTALLED%\Godot_v4.7.2-stable_win64_console.exe"
if defined EXE goto :prepare_run
if exist "%INSTALLED%\Godot_v4.7.2-stable_win64.exe" set "EXE=%INSTALLED%\Godot_v4.7.2-stable_win64.exe"
if defined EXE goto :prepare_run
for %%I in (Godot_v4.7.2-stable_win64_console.exe godot4_console.exe godot_console.exe Godot_v4.7.2-stable_win64.exe godot4.exe godot.exe) do (
  for /f "delims=" %%P in ('where.exe %%I 2^>nul') do if not defined EXE set "EXE=%%P"
)
if defined EXE goto :prepare_run
goto :engine_missing

:use_override
if not exist "%GODOT_BIN%" goto :engine_missing
set "EXE=%GODOT_BIN%"

:prepare_run
if not defined VERIFY_STARTUP goto :check_import
mkdir "%RUN_DIR%\profile" 2>nul
if errorlevel 1 goto :log_failed
set "APPDATA=%RUN_DIR%\profile"
set "LOCALAPPDATA=%RUN_DIR%\profile"
echo [Black Iron Lord] Smoke profile: "%APPDATA%"

:check_import
if defined USE_EXPORT goto :run_export
echo [Black Iron Lord] Launching source: "%PROJECT_DIR%"
if not exist "%PROJECT_DIR%\.godot\global_script_class_cache.cfg" goto :import_project
if not exist "%PROJECT_DIR%\.godot\imported\." goto :import_project
goto :run_source

:import_project
echo [Black Iron Lord] First launch: importing assets and registering script classes...
start "" /b /wait "%EXE%" --headless --editor --path "%PROJECT_DIR%" --import --quit --log-file "%RUN_DIR%\import.log" >"%RUN_DIR%\import-console.log" 2>&1
if errorlevel 1 goto :import_failed
call :check_log "%RUN_DIR%\import.log"
if errorlevel 1 goto :import_failed
if not exist "%PROJECT_DIR%\.godot\global_script_class_cache.cfg" goto :import_failed
if not exist "%PROJECT_DIR%\.godot\imported\." goto :import_failed
echo [Black Iron Lord] Import complete.

:run_source
if defined VERIFY_STARTUP goto :verify_source
start "" /b /wait "%EXE%" --path "%PROJECT_DIR%" --log-file "%RUN_DIR%\game.log"
goto :check_game

:verify_source
start "" /b /wait "%EXE%" --headless --path "%PROJECT_DIR%" --verbose --quit-after 120 --log-file "%RUN_DIR%\game.log" >"%RUN_DIR%\game-console.log" 2>&1
goto :check_game

:run_export
echo [Black Iron Lord] Launching export: "%EXPORT_EXE%"
if defined VERIFY_STARTUP goto :verify_export
start "" /b /wait "%EXE%" --log-file "%RUN_DIR%\game.log"
goto :check_game

:verify_export
start "" /b /wait "%EXE%" --headless --verbose --quit-after 120 --log-file "%RUN_DIR%\game.log" >"%RUN_DIR%\game-console.log" 2>&1

:check_game
if errorlevel 1 goto :game_failed
call :check_log "%RUN_DIR%\game.log"
if errorlevel 1 goto :game_failed
if not defined VERIFY_STARTUP exit /b 0
findstr.exe /L /C:"Loading resource: res://scenes/main.tscn" /C:"Completed load for: 'res://scenes/main.tscn'" "%RUN_DIR%\game.log" >nul 2>&1
if errorlevel 1 goto :game_failed
echo [Black Iron Lord] Startup verification passed.
exit /b 0

:check_log
if not exist "%~1" exit /b 1
rem Godot can return zero after a GDScript parser error, so check the log too.
findstr.exe /B /L /C:"SCRIPT ERROR:" /C:"ERROR:" "%~1" >nul 2>&1
if errorlevel 2 exit /b 1
if errorlevel 1 exit /b 0
exit /b 1

:build_missing
set "EXIT_CODE=3"
set "FAIL_MESSAGE=No compatible game was found. Check godot\project.godot or exports\BlackIronLord.exe."
goto :failure

:engine_missing
set "EXIT_CODE=4"
set "FAIL_MESSAGE=Godot 4.7.2 was not found. Set GODOT_BIN to a valid Godot executable or install Godot 4.7.2."
goto :failure

:log_failed
set "EXIT_CODE=5"
set "FAIL_MESSAGE=Could not create the temporary launch or verification-profile directory."
goto :failure

:import_failed
set "EXIT_CODE=10"
set "FAIL_MESSAGE=Godot's first import failed. The game was not started. See import.log and import-console.log."
goto :failure

:game_failed
set "EXIT_CODE=11"
set "FAIL_MESSAGE=The game did not start correctly or reported an error. See game.log and any game-console.log."
goto :failure

:failure
echo [Black Iron Lord] %FAIL_MESSAGE% 1>&2
if defined RUN_DIR echo [Black Iron Lord] Logs: "%RUN_DIR%" 1>&2
if not defined VERIFY_STARTUP pause
exit /b %EXIT_CODE%
