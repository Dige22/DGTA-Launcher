# Fixa o arquivo de paginacao (memoria virtual) do C: em 16 GB (minimo) a 20 GB (maximo),
# para o Windows nao precisar aumentar ele no meio do jogo (o que derrubava o CNF).
# Precisa de administrador: o DGTA Launcher abre este script pedindo permissao do Windows.
$ErrorActionPreference = 'Stop'
try {
    $cs = Get-CimInstance Win32_ComputerSystem
    if ($cs.AutomaticManagedPagefile) { Set-CimInstance -InputObject $cs -Property @{ AutomaticManagedPagefile = $false } }
    $pf = Get-CimInstance Win32_PageFileSetting | Where-Object { $_.Name -ieq 'C:\pagefile.sys' }
    if (-not $pf) { $pf = New-CimInstance -ClassName Win32_PageFileSetting -Property @{ Name = 'C:\pagefile.sys' } }
    Set-CimInstance -InputObject $pf -Property @{ InitialSize = [uint32]16384; MaximumSize = [uint32]20480 }
    Get-CimInstance Win32_PageFileSetting | Format-Table Name, InitialSize, MaximumSize -AutoSize
    Write-Host 'OK. Reinicie o PC para valer.' -ForegroundColor Green
} catch { Write-Host "Nao deu: $($_.Exception.Message)" -ForegroundColor Red }
Start-Sleep -Seconds 4
