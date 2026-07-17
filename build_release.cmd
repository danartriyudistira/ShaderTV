@echo off
title shaderTV - Build Release
setlocal
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "..\..\scripts\build-flutter.ps1" -Platform android
if %errorlevel% neq 0 ( pause & exit /b 1 )
