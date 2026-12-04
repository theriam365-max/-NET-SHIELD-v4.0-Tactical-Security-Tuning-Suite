@echo off
setlocal
cd /d "%~dp0"
title NET-SHIELD v4.0
color 0A
mode con: cols=90 lines=30

set "NS_MODE="
if /i "%~1"=="consola" set "NS_MODE=consola"
if /i "%~2"=="consola" set "NS_MODE=consola"

if not exist "%~dp0netshield.ps1" goto NOPS

rem --- Comprobar administrador (fltmc solo funciona con permisos elevados) ---
fltmc >nul 2>&1
if not errorlevel 1 goto RUN
if /i "%~1"=="ELEV" goto NOADMIN

echo.
echo   Solicitando permisos de ADMINISTRADOR...
set "NS_SELF=%~f0"
powershell -NoProfile -Command "Start-Process -FilePath $env:NS_SELF -ArgumentList ('ELEV ' + $env:NS_MODE) -Verb RunAs"
if errorlevel 1 goto CANCEL
exit /b

:RUN
if /i "%NS_MODE%"=="consola" goto CONSOLE
if not exist "%~dp0netshield-gui.ps1" goto CONSOLE
echo.
echo   Abriendo el panel grafico de NET-SHIELD...
echo   (si no aparece la ventana, aqui se mostrara el motivo; no cierres esta ventana)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0netshield-gui.ps1"
if errorlevel 1 pause
exit /b

:CONSOLE
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0netshield.ps1"
if errorlevel 1 pause
exit /b

:CANCEL
echo.
echo   [!] No se concedieron permisos de administrador. Nada se ha modificado.
pause
exit /b

:NOADMIN
color 4F
cls
echo.
echo  +================================================================================+
echo  ^|                  *** CRITICAL SYSTEM HALT - ERROR 05 ***                       ^|
echo  +================================================================================+
echo  ^|   ACCESO DENEGADO: este programa necesita ejecutarse como ADMINISTRADOR.       ^|
echo  +================================================================================+
pause
exit /b

:NOPS
color 4F
cls
echo.
echo  +================================================================================+
echo  ^|                     *** ARCHIVO NO ENCONTRADO ***                              ^|
echo  +================================================================================+
echo  ^|   Falta netshield.ps1. Todos los archivos deben estar en la MISMA carpeta.     ^|
echo  +================================================================================+
pause
exit /b
