@echo off
rem Alternativa ao "Haycan.exe" (pede permissao de administrador)
start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%~dp0HaycanOptimizer.ps1"
