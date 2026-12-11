# Cria a copia do VODKA para jogar com mods (chamado pelo mods.ps1). Copia para uma pasta temporaria e so no fim
# da o nome certo: se parar no meio, a copia nao e usada (e continua de onde parou na proxima vez).
$ErrorActionPreference = 'Stop'
$origem = 'C:\Jogos\VODKA'
$final = 'C:\Jogos\VODKA-MODS'
$tmp = "$final.copiando"
try {
    if (Get-Process larp -ErrorAction SilentlyContinue) { throw 'feche o jogo antes.' }
    if (Test-Path $final) { throw "a pasta $final ja existe." }
    Write-Host 'Criando a copia do VODKA para os mods. Sao muitos arquivos pequenos: pode levar alguns minutos.'
    Write-Host 'Nao feche esta janela nem abra o jogo.'
    # 16 arquivos ao mesmo tempo e sem listar cada um; arquivo em uso: tenta 2 vezes em vez de esperar para sempre
    $arg = '"{0}" "{1}" /E /XD "{0}\backup" "{0}\logs" /MT:16 /R:2 /W:2 /NFL /NDL /NP /NJH /NJS' -f $origem, $tmp
    $rc = Start-Process robocopy.exe -ArgumentList $arg -NoNewWindow -PassThru
    [void]$rc.Handle      # sem isso o PS 5.1 perde o ExitCode
    $inicio = Get-Date
    while (-not $rc.WaitForExit(3000)) {
        $gb = 0
        try { $gb = (Get-CimInstance Win32_Process -Filter "ProcessId=$($rc.Id)").WriteTransferCount / 1GB } catch {}
        $seg = [int]((Get-Date) - $inicio).TotalSeconds
        Write-Host ("`rCopiando... {0:N2} GB em {1} min {2:00} s   " -f $gb, [math]::Floor($seg / 60), ($seg % 60)) -NoNewline
    }
    Write-Host ''
    if ($rc.ExitCode -ge 8) { throw "a copia falhou (robocopy $($rc.ExitCode)). Veja se ha espaco no disco." }
    Rename-Item $tmp (Split-Path $final -Leaf)
    # placa de video dedicada tambem para o executavel da copia
    try {
        $rk = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
        if (-not (Test-Path $rk)) { New-Item $rk -Force | Out-Null }
        Set-ItemProperty $rk -Name (Join-Path $final 'bin\larp.exe') -Value 'GpuPreference=2;'
    } catch {}
    Write-Host 'Copia pronta. Volte ao launcher e abra Mods de novo.' -ForegroundColor Green
} catch {
    Write-Host "Nao deu certo: $($_.Exception.Message)" -ForegroundColor Red
}
Read-Host 'Aperte Enter para fechar' | Out-Null
