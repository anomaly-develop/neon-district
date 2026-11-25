@echo off
REM NEON DISTRICT - launcher.
REM
REM Uses "godot" from PATH when available (the normal case for anyone who
REM installed Godot), otherwise falls back to the engine copy used to build this
REM project. The path is passed as "." after changing directory: "%~dp0" ends with
REM a backslash, and "...NEON_DISTRICT\" inside quotes escapes the closing quote,
REM which makes Godot abort with "Invalid project path specified".
cd /d "%~dp0"

where godot >nul 2>nul
if %ERRORLEVEL%==0 (
    start "" godot --path .
    exit /b 0
)

set LOCAL_GODOT=D:\tmp\opencode\godot\Godot_v4.7.2-stable_win64.exe
if exist "%LOCAL_GODOT%" (
    start "" "%LOCAL_GODOT%" --path .
    exit /b 0
)

echo Godot 4.7.2 was not found.
echo Install it from https://godotengine.org/download or edit LOCAL_GODOT in this file.
pause
