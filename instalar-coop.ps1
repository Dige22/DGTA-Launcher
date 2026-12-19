# Poe o coop no DGelo deste PC (chamado pela chave Coop da tela Mods, sem janela). O coop vem dentro do pacote do DGelo, nas
# Releases do launcher: baixa e instala a versao mais nova pelo atualizar-vodka.ps1 (confere o SHA-256, guarda a versao atual
# como backup e nao mexe em saves, graficos nem controles) e liga a chave. Sai com codigo 1 se falhar.
param([Parameter(Mandatory = $true)][string]$Pasta, [Parameter(Mandatory = $true)][string]$Dados)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'opcoes-mods.ps1')
$Minima = [version]'1.6'   # a primeira versao do DGelo com o coop
try {
    if (Get-Process larp -ErrorAction SilentlyContinue) { throw 'Feche o jogo antes.' }
    $trava = New-Object Threading.Mutex($false, 'DGTA-Instalar-Mods')
    try { $livre = $trava.WaitOne(0) } catch [Threading.AbandonedMutexException] { $livre = $true }
    if (-not $livre) { throw 'Já tem uma instalação de mods rodando. Espere ela terminar.' }
    # copia dos saves, como no Imoveis
    $bk = Join-Path 'C:\Jogos\SAVES-BACKUP' ((Split-Path $Pasta -Leaf) + '-antes-coop-' + (Get-Date).ToString('yyyyMMdd-HHmmss'))
    $data = Join-Path $Pasta 'data\7952987A\saves'
    if (Test-Path $data) { New-Item -ItemType Directory -Force $bk | Out-Null; Copy-Item $data $bk -Recurse -Force }
    foreach ($acao in 'Procurar', 'Baixar', 'Instalar') {
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'atualizar-vodka.ps1') -Acao $acao -Motor dgelo -Dados $Dados -Pasta $Pasta | Out-Null
        $cod = $LASTEXITCODE
        $st = Get-Content (Join-Path $Dados 'atualizacao-status.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($cod -or $st.estado -ne 'ok') { throw [string]$st.mensagem }
        if ($acao -eq 'Procurar') {
            $info = Get-Content (Join-Path $Dados 'atualizacao-info.json') -Raw -Encoding UTF8 | ConvertFrom-Json
            if ([version](([string]$info.nova) -replace '^v', '') -lt $Minima) { throw 'A versão do DGelo com o coop ainda não saiu no GitHub.' }
        }
    }
    if (-not (Test-TemCoop $Pasta)) { throw 'O pacote do DGelo veio sem o coop.' }
    Set-OpcaoMods $Pasta $true 'coop'
    exit 0
} catch {
    [IO.File]::WriteAllText((Join-Path $Dados 'coop-erro.txt'), $_.Exception.Message, (New-Object Text.UTF8Encoding $false))
    exit 1
}
