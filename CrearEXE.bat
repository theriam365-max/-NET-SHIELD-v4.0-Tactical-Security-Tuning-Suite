@echo off
setlocal
cd /d "%~dp0"
title NET-SHIELD - Crear NetShield.exe
color 0A
echo.
echo   ======================================================
echo     NET-SHIELD v4.0  -  creando NetShield.exe
echo   ======================================================
echo.

for %%F in (netshield.ps1 netshield-gui.ps1 NetShield.cs app.manifest netshield.ico) do call :CHECK %%F
if defined NS_MISSING goto MISSING

set "CSC=%windir%\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if not exist "%CSC%" set "CSC=%windir%\Microsoft.NET\Framework\v4.0.30319\csc.exe"
if not exist "%CSC%" goto NOCSC

echo   Compilador: %CSC%
echo   Compilando...
"%CSC%" /nologo /target:winexe /platform:anycpu /codepage:65001 /optimize+ /out:NetShield.exe /win32icon:netshield.ico /win32manifest:app.manifest /resource:netshield.ps1,netshield.ps1 /resource:netshield-gui.ps1,netshield-gui.ps1 /reference:System.dll /reference:System.Windows.Forms.dll NetShield.cs
if errorlevel 1 goto FAIL

echo.
echo   [OK] Se ha creado NetShield.exe en esta carpeta.
echo.
echo   - Es un solo archivo: puedes copiarlo a cualquier PC con Windows 10 u 11.
echo   - Al abrirlo pide permisos de administrador (es normal).
echo   - Para venderlo, lee LEEME.txt (firma digital y pruebas).
echo.
pause
exit /b 0

:CHECK
if not exist "%~1" set "NS_MISSING=%~1"
exit /b 0

:MISSING
color 4F
echo   [ERROR] Falta el archivo %NS_MISSING% en esta carpeta.
echo   Descomprime TODO el contenido del paquete antes de ejecutar este archivo.
pause
exit /b 1

:NOCSC
color 4F
echo   [ERROR] No encuentro csc.exe (.NET Framework 4 de Windows).
echo   Viene incluido en Windows 10 y 11. Activa la caracteristica ".NET Framework 4.8"
echo   en Panel de control ^> Programas ^> Activar o desactivar caracteristicas de Windows.
pause
exit /b 1

:FAIL
color 4F
echo.
echo   [ERROR] La compilacion ha fallado. Copia el mensaje de arriba y envialo para revisarlo.
pause
exit /b 1
