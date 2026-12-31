@echo off
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%~dp0"
set "GODOT="
if not "%~1"=="" set "GODOT=%~1"
if not defined GODOT for %%G in (Godot*.exe) do if not defined GODOT if /I not "%%~nxG"=="Godot_console.exe" set "GODOT=%~dp0%%~nxG"
if not defined GODOT for /f "delims=" %%G in ('where godot.exe 2^>nul') do if not defined GODOT set "GODOT=%%G"
if not defined GODOT (
    echo BeatRide needs the standard Godot 4.7 or 4.8 Windows engine.
    echo Download and extract it, then place Godot*.exe in this folder.
    echo Alternatively drag the Godot EXE onto this launcher.
    echo https://godotengine.org/download/windows/
    pause
    exit /b 1
)
if not exist "%GODOT%" (
    echo Godot executable not found: "%GODOT%"
    pause
    exit /b 1
)
echo Preparing BeatRide Desktop...
start "" /wait "%GODOT%" --headless --editor --import --quit --path "%~dp0game"
if errorlevel 1 (
    echo Godot import failed. Verify you have Godot 4.7 or 4.8 standard.
    pause
    exit /b 1
)
start "" /wait "%GODOT%" --path "%~dp0game"
if errorlevel 1 pause
