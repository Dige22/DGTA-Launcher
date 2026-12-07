# Cria a tarefa "DGTA Launcher\Fechar Overlay": fecha o MSI Afterburner e o RivaTuner, que abrem como
# administrador e por isso nao fecham por um programa comum. O launcher chama essa tarefa nos modos 1 e 2,
# sem pedir permissao. Rode como administrador uma vez (o Windows pede a confirmacao).
# Para desfazer: remover-tarefa-overlay.cmd.
#
# A acao fica escrita dentro da propria tarefa (nao chama nenhum script desta pasta) e so fecha estes
# quatro processos: MSIAfterburner, RTSS, RTSSHooksLoader64 e EncoderServer.
param([string]$Usuario = "$env:USERDOMAIN\$env:USERNAME")
$ErrorActionPreference = 'Stop'

$acao = New-ScheduledTaskAction -Execute "$env:windir\System32\conhost.exe" `
    -Argument '--headless taskkill.exe /F /IM MSIAfterburner.exe /IM RTSS.exe /IM RTSSHooksLoader64.exe /IM EncoderServer.exe'
$quem = New-ScheduledTaskPrincipal -UserId $Usuario -LogonType Interactive -RunLevel Highest
$opc = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 1) -MultipleInstances IgnoreNew
Register-ScheduledTask -TaskPath '\DGTA Launcher\' -TaskName 'Fechar Overlay' -Action $acao -Principal $quem -Settings $opc `
    -Description 'DGTA Launcher: fecha MSI Afterburner e RivaTuner antes de abrir o jogo (modos 1 e 2).' -Force | Out-Null
Write-Host 'ok: tarefa \DGTA Launcher\Fechar Overlay criada'
