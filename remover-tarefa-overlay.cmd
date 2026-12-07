@echo off
rem Apaga a tarefa que o DGTA Launcher usa para fechar o MSI Afterburner e o RivaTuner.
rem Depois disso, o launcher volta a nao conseguir fechar os dois (eles abrem como administrador).
powershell -NoProfile -Command "Start-Process schtasks.exe -ArgumentList '/Delete /TN \"\DGTA Launcher\Fechar Overlay\" /F' -Verb RunAs -Wait"
echo Tarefa removida.
pause
