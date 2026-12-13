@echo off
REM NEON DISTRICT - launcher.
REM
REM Finds a Godot 4.7.2 executable in this order:
REM   1. "godot" on PATH (normal install)
REM   2. the winget package folder (GodotEngine.GodotEngine)
REM   3. a local copy under D:\tmp\opencode\godot
REM
REM The project path is passed as "." after changing directory: "%~dp0" ends with
REM a backslash, and "...NEON_DISTRICT\" inside quotes escapes the closing quote,
REM which makes Godot abort with "Invalid project path specified".
cd /d "%~dp0"

where godot >nul 2>nul
if %ERRORLEVEL%==0 (
    start "" godot --path .
    exit /b 0
)

for /d %%d in ("%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_*") do (
    if exist "%%d\Godot_v4.7.2-stable_win64.exe" (
        start "" "%%d\Godot_v4.7.2-stable_win64.exe" --path .
        exit /b 0
    )
)

if exist "D:\tmp\opencode\godot\Godot_v4.7.2-stable_win64.exe" (
    start "" "D:\tmp\opencode\godot\Godot_v4.7.2-stable_win64.exe" --path .
    exit /b 0
)

echo Godot 4.7.2 was not found.
echo Install it with:  winget install GodotEngine.GodotEngine --version 4.7.2
pause
