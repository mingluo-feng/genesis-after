@echo off
setlocal DisableDelayedExpansion
set "project=%~dp0.."
if defined GODOT_BIN set "GODOT_BIN=%GODOT_BIN:"=%"
if exist "%GODOT_BIN%" goto run
for %%G in (godot.exe) do set "GODOT_BIN=%%~$PATH:G"
if defined GODOT_BIN goto run
echo Godot 4.8 not found. Set GODOT_BIN to the executable or add godot.exe to PATH.
pause
exit /b 1

:run
if /i "%~1"=="game" goto game
if /i "%~1"=="tiles" goto tiles
"%GODOT_BIN%" --path "%project%" %*
goto done

:game
start "" "%GODOT_BIN%" --path "%project%" -- %2
goto done

:tiles
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%project%\labs\civilization\tiles\test.ps1" -WorldSetup

:done
set "result=%errorlevel%"
if not "%result%"=="0" pause
exit /b %result%
