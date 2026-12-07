@echo off
rem Abre o CNF como Series S forcando a placa NVIDIA (Optimus)
set SHIM_MCCOMPAT=0x800000001
rem Controle: D-pad 3x - baixo=F7 primeira pessoa, cima=F10 menu, esquerda=Alt+Enter
start "" /min powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0controle-f7.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0bin\launch.ps1" -SeriesS %*
pause
