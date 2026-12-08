@echo off
setlocal
rem Sound board: listen to every sound in the game (audio/sound_board.gd).
if not defined GODOT_EXE if exist "%~dp0engine\Godot.exe" set "GODOT_EXE=%~dp0engine\Godot.exe"
if not exist "%GODOT_EXE%" (
    echo Godot 4 was not found. Set GODOT_EXE to its executable path.
    pause
    exit /b 1
)
start "Lowlight Island sound board" "%GODOT_EXE%" --path "%~dp0." --windowed --resolution 1100x800 --script audio/sound_board.gd
