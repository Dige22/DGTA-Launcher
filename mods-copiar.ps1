# Cria a copia do VODKA para jogar com mods (chamado pelo mods.ps1). Copia para uma pasta temporaria e so no fim
# da o nome certo: se parar no meio, a copia nao e usada (e continua de onde parou na proxima vez).
$ErrorActionPreference = 'Stop'
$origem = 'C:\Jogos\VODKA'
$final = 'C:\Jogos\VODKA-MODS'
$tmp = "$final.copiando"
try {
    if (Get-Process larp -ErrorAction SilentlyContinue) { throw 'feche o jogo antes.' }
    if (Test-Path $final) { throw "a pasta $final ja existe." }
    robocopy $origem $tmp /E /XD "$origem\backup" "$origem\logs"
    if ($LASTEXITCODE -ge 8) { throw "a copia falhou (robocopy $LASTEXITCODE). Veja se ha espaco no disco." }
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
