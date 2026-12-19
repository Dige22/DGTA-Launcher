# Instala o pacote "Imoveis" no motor em uso (chamado pelo mods.ps1, numa janela propria):
#   Homestead (comprar casa, mobiliar, adotar pet)  +  Wardrobe Studio (trocar de roupa no guarda-roupa)
#   + ViceHook.dll (carregador que o Wardrobe Studio pede). No fim traduz o Homestead (mods-ptbr\aplicar-homestead-ptbr.ps1).
# Tudo vai para <motor>\bin\mods e so carrega com a chave de mods ligada (options.ini: mods = 1). O Wardrobe Studio
# tambem poe a pasta pack\wardrobe000 na pasta do jogo: ela fica parada sem o mod ligado.
# Baixa so dos sites oficiais e confere cada arquivo pelo SHA-256 desta versao. Antes, guarda uma copia dos saves.
# O que ja estiver instalado e pulado (serve para completar). A pasta extraida do Wardrobe Studio fica em
# downloads\imoveis: o Uninstall.bat dela e o unico jeito certo de tirar o guarda-roupa.
# -Automatico: chamado pela chave do launcher, sem janela. Nao espera Enter, liga a chave no fim e sai com codigo 1 se falhar.
param([Parameter(Mandatory = $true)][string]$Pasta, [switch]$Automatico)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Raiz = $PSScriptRoot
$Mods = Join-Path $Pasta 'bin\mods'
$Baixar = Join-Path $Raiz 'downloads\imoveis'
. (Join-Path $Raiz 'opcoes-mods.ps1')
$falhou = $false

$Pacotes = @{
    homestead = @{ nome = 'Homestead 0.2.0-rc.16'; arq = 'Homestead-0.2.0-rc.16.zip'
        url = 'https://git.gtahub.st/seven/homestead/releases/download/v0.2.0-rc.16/Homestead-0.2.0-rc.16.zip'
        sha = '92300D8B6DBA7CABB8CB6A622A037F829AF2750125E6D3070F1875B4F7DA4A45' }
    vicehook = @{ nome = 'ViceHook 0.14.2'; arq = 'ViceHook-0.14.2-windows-x64.zip'
        url = 'https://github.com/0x000NULL/vicehook/releases/download/v0.14.2/ViceHook-0.14.2-windows-x64.zip'
        sha = '4F49292FBBD9D245A2ABE21EE5958385A3C66D6228F0FE56C822621A4E96FC9E' }
    wardrobe = @{ nome = 'Wardrobe Studio 1.0.6'; arq = 'wardrobe-studio-1.0.6.zip'
        url = 'https://github.com/SirReborn/wardrobe-studio/releases/download/v1.0.6/wardrobe-studio-1.0.6.zip'
        sha = 'C1877E9929465CC6D8C5AD0651687C757F9654B095BDB8EBB6A9BEA37D0B84BD' }
}

function Get-Pacote([string]$qual) {
    $p = $Pacotes[$qual]
    $zip = Join-Path $Baixar $p.arq
    if ((Test-Path $zip) -and (Get-FileHash $zip -Algorithm SHA256).Hash -eq $p.sha) { Write-Host "  $($p.nome): ja baixado."; return $zip }
    Write-Host "  Baixando $($p.nome)..."
    Invoke-WebRequest -Uri $p.url -OutFile "$zip.parte" -UseBasicParsing -UserAgent 'DGTA-Launcher'
    if ((Get-FileHash "$zip.parte" -Algorithm SHA256).Hash -ne $p.sha) { Remove-Item "$zip.parte" -Force; throw "o arquivo do $($p.nome) veio diferente do oficial. Nada foi instalado com ele." }
    Move-Item "$zip.parte" $zip -Force
    return $zip
}
function Expand-Novo([string]$zip, [string]$dest) {
    if (Test-Path $dest) { Remove-Item $dest -Recurse -Force }
    Expand-Archive -LiteralPath $zip -DestinationPath $dest -Force
}

try {
    Write-Host 'Imoveis: casas, moveis, pets e guarda-roupa' -ForegroundColor Cyan
    Write-Host "Motor: $Pasta"
    Write-Host 'Nao feche esta janela nem abra o jogo ate terminar.'
    Write-Host ''
    if (Get-Process larp -ErrorAction SilentlyContinue) { throw 'feche o jogo antes.' }
    $trava = New-Object Threading.Mutex($false, 'DGTA-Instalar-Mods')
    try { $livreTrava = $trava.WaitOne(0) } catch [Threading.AbandonedMutexException] { $livreTrava = $true }
    if (-not $livreTrava) { throw 'ja tem uma instalacao de mods rodando. Espere ela terminar.' }
    if (-not (Test-Path (Join-Path $Pasta 'bin\larp.exe'))) { throw "essa pasta nao tem o jogo: $Pasta" }
    $jogo = (Get-Content (Join-Path $Pasta 'game-dir.txt') -TotalCount 1).Trim()
    if (-not (Test-Path (Join-Path $jogo 'game_scarlett_master.exe'))) { throw "nao achei o jogo em $jogo" }
    $temHs = Test-Path (Join-Path $Mods 'homestead.dll')
    $temVh = Test-Path (Join-Path $Mods 'ViceHook.dll')
    $temWs = Test-Path (Join-Path $Mods 'WardrobeStudio-setup-state.json')
    if ($temHs -and $temVh -and $temWs) { Write-Host 'O Imoveis ja esta instalado completo neste motor.' -ForegroundColor Green; Set-OpcaoMods $Pasta $true; if (-not $Automatico) { Read-Host 'Aperte Enter para fechar' | Out-Null }; exit 0 }
    $livre = (Get-PSDrive ($Raiz.Substring(0, 1))).Free / 1GB
    if (-not $temWs -and $livre -lt 3) { throw ("pouco espaco no disco: {0:N1} GB livres, precisa de 3 GB durante a instalacao." -f $livre) }
    New-Item -ItemType Directory -Force $Baixar, $Mods | Out-Null

    # 1. copia dos saves (a pasta data inteira do motor)
    $nomeMotor = Split-Path $Pasta -Leaf
    $bk = Join-Path 'C:\Jogos\SAVES-BACKUP' ("$nomeMotor-antes-imoveis-" + (Get-Date).ToString('yyyyMMdd-HHmmss'))
    Write-Host '1/4  Guardando uma copia dos seus saves...'
    New-Item -ItemType Directory -Force $bk | Out-Null
    Copy-Item (Join-Path $Pasta 'data') $bk -Recurse -Force
    Write-Host "     Copia em $bk"

    # 2. Homestead: homestead.dll e a pasta Homestead direto em mods
    if ($temHs) { Write-Host '2/4  Homestead: ja instalado.' }
    else {
        Write-Host '2/4  Homestead (casas, moveis e pets)'
        $zip = Get-Pacote 'homestead'
        $tmp = Join-Path $Baixar 'homestead'; Expand-Novo $zip $tmp
        if (-not (Test-Path (Join-Path $tmp 'homestead.dll'))) { throw 'o zip do Homestead nao tem o homestead.dll.' }
        Copy-Item (Join-Path $tmp 'homestead.dll'), (Join-Path $tmp 'Homestead') $Mods -Recurse -Force
        Remove-Item $tmp -Recurse -Force
    }

    # 3. ViceHook.dll (so o carregador; o resto do pacote, como o menu ViceMenu, nao vai)
    if ($temVh) { Write-Host '3/4  Carregador ViceHook: ja instalado.' }
    else {
        Write-Host '3/4  Carregador ViceHook'
        $zip = Get-Pacote 'vicehook'
        $tmp = Join-Path $Baixar 'vicehook'; Expand-Novo $zip $tmp
        Copy-Item (Join-Path $tmp 'bin\ViceHook.dll') $Mods -Force
        Remove-Item $tmp -Recurse -Force
    }

    # 4. Wardrobe Studio, pelo instalador dele (monta as roupas a partir do seu jogo, ~10 min)
    $packWs = Join-Path $jogo 'pack\wardrobe000'
    if ($temWs) { Write-Host '4/4  Guarda-roupa (Wardrobe Studio): ja instalado.' }
    elseif (Test-Path $packWs) {
        # a pasta do jogo e uma so para todos os motores: dois motores com o guarda-roupa brigariam pelos mesmos arquivos
        Write-Host '4/4  Guarda-roupa: PULADO. Ele ja esta instalado em outro motor (a pasta do jogo e a mesma para todos).' -ForegroundColor Yellow
        Write-Host '     Neste motor ficam so as casas e os pets. Para trocar de motor, tire o guarda-roupa do outro pelo Uninstall.bat.'
    }
    else {
        Write-Host '4/4  Guarda-roupa (Wardrobe Studio): monta as roupas a partir do seu jogo. Leva uns 10 minutos.'
        $zip = Get-Pacote 'wardrobe'
        $ws = Join-Path $Baixar 'wardrobe-studio-1.0.6'
        Expand-Novo $zip $ws
        $py = Join-Path $ws 'setup\python\python.exe'
        & $py -I -B (Join-Path $Raiz 'imoveis-ws.py') (Join-Path $ws 'setup') $Mods $jogo
        if ($LASTEXITCODE) { throw "o instalador do Wardrobe Studio parou (codigo $LASTEXITCODE). O que ele fez esta em $ws\Install.log" }
        if (-not (Test-Path (Join-Path $Mods 'WardrobeStudio-setup-state.json'))) { throw "o Wardrobe Studio nao terminou. Veja $ws\Install.log" }
    }

    # Homestead em portugues e com giro fino (so na versao analisada; outra versao fica em ingles)
    Write-Host 'Traduzindo o Homestead para portugues...'
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Raiz 'mods-ptbr\aplicar-homestead-ptbr.ps1') -Pasta $Pasta

    Write-Host ''
    Set-OpcaoMods $Pasta $true
    Write-Host 'Imoveis instalado e ligado.' -ForegroundColor Green
    Write-Host 'Para usar, e so abrir o jogo.'
    Write-Host '  Casas: pause e escolha Homestead (ou segure os dois sticks dentro de casa para mobiliar).'
    Write-Host '  Roupas: pause > Jogo > Wardrobe, ou o guarda-roupa da sua casa.'
    Write-Host 'Salve o jogo logo depois de comprar uma casa.'
} catch {
    Write-Host ''
    Write-Host "Nao deu certo: $($_.Exception.Message)" -ForegroundColor Red
    $falhou = $true
}
if (-not $Automatico) { Read-Host 'Aperte Enter para fechar' | Out-Null }
if ($falhou) { exit 1 }
