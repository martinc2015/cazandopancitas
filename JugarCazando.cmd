@echo off
setlocal
set "GODOT=%TEMP%\tortugas-godot\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT%" set "GODOT=%TEMP%\tortugas-godot\Godot_v4.7.2-stable_win64_console.exe"
if not exist "%GODOT%" (
  echo No se encontro Godot. Abri project.godot desde Godot 4.4 o posterior.
  pause
  exit /b 1
)
where py >nul 2>nul
if not errorlevel 1 py -3 "%~dp0scripts\stamp_version.py"
if errorlevel 1 where python >nul 2>nul && python "%~dp0scripts\stamp_version.py"
start "" "%GODOT%" --path "%~dp0." --windowed