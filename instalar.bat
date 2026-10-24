@echo off
chcp 65001 >nul
setlocal EnableDelayedExpansion

REM ===== EDITA ESTA LINHA: pasta do projeto Godot (a que tem o project.godot) =====
set "PROJ=C:\CAMINHO\DO\PROJETO"
REM Pasta onde o browser guardou os ficheiros descarregados
set "DL=%USERPROFILE%\Downloads"

if not exist "%PROJ%\project.godot" (
  echo Pasta do projeto errada: %PROJ%
  pause
  exit /b 1
)

call :subst player.gd
call :subst hud.gd
call :subst health_pickup.tscn
call :subst enemy_grenadier.tscn
call :subst enemy.gd
call :subst enemy_sentinel.gd

REM variante nova: vai para scenes\enemy (ajusta se a tua pasta for outra)
if exist "%DL%\enemy_sentinel_shotgun.tscn" (
  if not exist "%PROJ%\scenes\enemy" mkdir "%PROJ%\scenes\enemy"
  copy /Y "%DL%\enemy_sentinel_shotgun.tscn" "%PROJ%\scenes\enemy\enemy_sentinel_shotgun.tscn" >nul && echo OK: %PROJ%\scenes\enemy\enemy_sentinel_shotgun.tscn
) else (
  echo Falta no Downloads: enemy_sentinel_shotgun.tscn
)

REM level_01 e novo: vai para scenes\levels
if not exist "%DL%\level_01.tscn" (
  echo Falta no Downloads: level_01.tscn
) else (
  if not exist "%PROJ%\scenes\levels" mkdir "%PROJ%\scenes\levels"
  copy /Y "%DL%\level_01.tscn" "%PROJ%\scenes\levels\level_01.tscn" >nul && echo OK: %PROJ%\scenes\levels\level_01.tscn
)

echo.
echo Pronto. Cada ficheiro substituido ficou com copia .bak ao lado.
pause
exit /b 0

:subst
if not exist "%DL%\%~1" (
  echo Falta no Downloads: %~1
  exit /b
)
set "found=0"
for /f "delims=" %%F in ('dir /s /b "%PROJ%\%~1" 2^>nul ^| findstr /v /i /l /c:"\.godot\"') do (
  set "found=1"
  copy /Y "%%F" "%%F.bak" >nul
  copy /Y "%DL%\%~1" "%%F" >nul && echo OK: %%F
)
if "!found!"=="0" echo NAO ENCONTRADO no projeto: %~1
exit /b
