@echo off
setlocal EnableExtensions DisableDelayedExpansion
pushd "%~dp0" || exit /b 1

rem A source checkout always opens current source, not an older EXE.
if exist "project.godot" goto :source

rem A release does not need Godot, Git, Python or imported source files.
if exist "JugarCazando.exe" if exist "JugarCazando.pck" (
  start "" "%CD%\JugarCazando.exe" --windowed
  if errorlevel 1 goto :launch_failed
  goto :done
)
if exist "Sano.exe" if exist "Sano.pck" (
  start "" "%CD%\Sano.exe" --windowed
  if errorlevel 1 goto :launch_failed
  goto :done
)
echo ERROR: faltan los archivos del juego. Extrae el ZIP completo o clona el repositorio.
goto :fail

:source
rem Source checkout: prefer a user-specified editor, then a portable copy,
rem the PATH and common installation directories. The old TEMP path is optional.
set "GODOT="
if defined GODOT_EXE call :candidate "%GODOT_EXE%"
for %%F in ("%CD%\Godot_v4.7.2-stable_win64.exe" "%CD%\Godot_v4.7.2-stable_win64_console.exe" "%CD%\Godot.exe" "%CD%\godot\Godot_v4.7.2-stable_win64.exe" "%CD%\godot\Godot.exe" "%CD%\tools\godot\Godot_v4.7.2-stable_win64.exe" "%CD%\tools\godot\Godot.exe") do call :candidate "%%~F"
for %%F in (Godot_v4.7.2-stable_win64.exe Godot_v4.7.2-stable_win64_console.exe) do call :candidate "%%~$PATH:F"
for %%D in ("%LOCALAPPDATA%\Programs\Godot" "%ProgramFiles%\Godot" "%TEMP%\tortugas-godot") do (
  for %%F in ("%%~D\Godot_v4.7.2-stable_win64.exe" "%%~D\Godot_v4.7.2-stable_win64_console.exe" "%%~D\Godot.exe") do call :candidate "%%~F"
)
for %%F in (godot.exe godot4.exe) do call :candidate "%%~$PATH:F"
if not defined GODOT (
  echo ERROR: no se encontro Godot para ejecutar el codigo fuente.
  echo Usa la version Windows exportada ^(EXE y PCK juntos^), o descomprime Godot 4.7.2 junto a este archivo.
  echo Tambien podes definir GODOT_EXE con la ruta completa de tu editor Godot 4.
  goto :fail
)

rem Version stamping is optional; an exported game already contains its metadata.
where git >nul 2>&1
if not errorlevel 1 if exist ".git" if exist "scripts\stamp_version.py" call :stamp

rem Godot must import the project first on a clean checkout (also after git pull).
rem Import is incremental: already imported resources are reused by the editor.
set "IMPORT_LOG=%TEMP%\Cazando-import-%RANDOM%-%RANDOM%.log"
echo Preparando el juego con "%GODOT%"...
start "" /b /wait "%GODOT%" --headless --audio-driver Dummy --path "%CD%" --editor --import --quit --log-file "%IMPORT_LOG%"
if errorlevel 1 goto :import_failed
if not exist "%IMPORT_LOG%" goto :import_failed
findstr /b /c:"Godot Engine v4." "%IMPORT_LOG%" >nul
if errorlevel 1 goto :import_failed
findstr /b /c:"SCRIPT ERROR:" /c:"ERROR:" "%IMPORT_LOG%" >nul
if not errorlevel 1 goto :import_failed
start "" "%GODOT%" --path "%CD%" --windowed
if errorlevel 1 goto :launch_failed
goto :done

:candidate
if defined GODOT exit /b 0
if "%~1"=="" exit /b 0
if exist "%~f1\" exit /b 0
if /i "%~x1" neq ".exe" exit /b 0
if exist "%~f1" set "GODOT=%~f1"
exit /b 0

:stamp
where py >nul 2>&1
if not errorlevel 1 (
  py -3 "%CD%\scripts\stamp_version.py"
  if not errorlevel 1 exit /b 0
)
where python >nul 2>&1
if not errorlevel 1 python "%CD%\scripts\stamp_version.py"
exit /b 0

:launch_failed
echo ERROR: no se pudo iniciar el juego.
goto :fail

:import_failed
echo ERROR: Godot no pudo importar el juego. Comprueba que sea el editor Godot 4.7.2.
echo Registro: "%IMPORT_LOG%"
if exist "%IMPORT_LOG%" type "%IMPORT_LOG%"
goto :fail

:done
popd
exit /b 0

:fail
popd
pause
exit /b 1
