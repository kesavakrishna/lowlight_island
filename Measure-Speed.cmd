@echo off
setlocal
rem How fast the game runs on this PC. The results open in Notepad (world\speed.txt).
if not defined GODOT_EXE if exist "%~dp0engine\Godot.exe" set "GODOT_EXE=%~dp0engine\Godot.exe"
if not exist "%GODOT_EXE%" (
    echo Godot 4 was not found. Set GODOT_EXE to its executable path.
    pause
    exit /b 1
)
echo Getting ready...
"%GODOT_EXE%" --path "%~dp0." --headless --import
del "%~dp0world\speed.txt" 2>nul
echo Measuring. This takes about five minutes. Close other programs, and leave the game's window alone.
"%GODOT_EXE%" --path "%~dp0." --audio-driver Dummy --resolution 1920x1080 --script world/profile_expedition.gd -- 1057 Medium Low
if exist "%~dp0world\speed.txt" (
    notepad "%~dp0world\speed.txt"
) else (
    echo It stopped before it had any results.
    pause
)
