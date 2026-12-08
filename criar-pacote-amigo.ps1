# Monta um zip para mandar o DGTA Launcher para outra pessoa, com o CNF junto.
#
#   criar-pacote-amigo.ps1 [-Saida <arquivo.zip>]
#
# Leva: os arquivos do launcher, a pasta para-a-pasta-do-CNF e o zip do CNF que estiver em cnf\.
# Nao leva: dados\ (suas configuracoes e historico), downloads\ e os backups (*.antes-*).
# Dentro do zip fica a pasta CNF-Launcher: a pessoa extrai em C:\Jogos.
param([string]$Saida = (Join-Path ([Environment]::GetFolderPath('Desktop')) 'DGTA-Launcher-para-amigo.zip'))
$ErrorActionPreference = 'Stop'
$Raiz = $PSScriptRoot

$zipCnf = @(Get-ChildItem (Join-Path $Raiz 'cnf') -Filter 'larp-v*-windows*-FULL.zip' -File -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 1)
if (-not $zipCnf.Count) { throw "não tem zip do CNF em $Raiz\cnf. Coloque lá o larp-vX.Y.Z-windows-FULL.zip." }
$zipCnf = $zipCnf[0]

$tmp = Join-Path $env:TEMP ('dgta-pacote-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$dst = Join-Path $tmp 'CNF-Launcher'
New-Item -ItemType Directory -Force $dst | Out-Null
try {
    Get-ChildItem $Raiz -File | Where-Object { $_.Name -notmatch '\.antes-|\.backup\.' -and $_.Extension -in '.ps1', '.vbs', '.ico', '.cmd', '.exe', '.cs', '.md', '.html' } |
        Copy-Item -Destination $dst
    foreach ($p in 'xinput-r3', 'para-a-pasta-do-CNF') {
        if (Test-Path (Join-Path $Raiz $p)) { Copy-Item (Join-Path $Raiz $p) $dst -Recurse }
    }
    Get-ChildItem $dst -Recurse -File | Where-Object { $_.Extension -in '.obj', '.exp', '.lib' } | Remove-Item -Force
    New-Item -ItemType Directory -Force (Join-Path $dst 'cnf'), (Join-Path $dst 'dados') | Out-Null
    Copy-Item $zipCnf.FullName (Join-Path $dst 'cnf')
    (Get-FileHash $zipCnf.FullName -Algorithm SHA256).Hash | Set-Content (Join-Path $dst "cnf\$($zipCnf.Name).sha256")
    # versao do launcher que vai junto (para o botao de atualizar nao acender a toa)
    $ver = Join-Path $Raiz 'dados\launcher-versao.txt'
    if (Test-Path $ver) { Copy-Item $ver (Join-Path $dst 'dados') }

    $versaoCnf = $zipCnf.Name -replace '^larp-', '' -replace '-windows.*$', ''
    @"
DGTA LAUNCHER - como instalar
=============================

Este pacote tem o DGTA Launcher e o CNF $versaoCnf (LarpCity, github.com/larpcity/larp).
O JOGO NAO VEM AQUI: voce precisa ter os arquivos do GTA VI de Xbox numa pasta
(a pasta que tem o game_scarlett_master.exe), por exemplo C:\Jogos\GTA6.Xbox.v1.0.2.1

GUIA COMPLETO COM IMAGENS: abra o COMO-INSTALAR.html (dois cliques).

1. Extraia este zip dentro de C:\Jogos (crie a pasta se nao existir).
   Tem que ficar assim: C:\Jogos\CNF-Launcher\Abrir-Launcher.vbs
2. De dois cliques no Abrir-Launcher.vbs.
   (Se o Windows bloquear: botao direito no zip > Propriedades > Desbloquear, antes de extrair.)
3. O launcher avisa que o CNF nao esta instalado. Clique em Atualizar > Instalar
   e escolha a pasta do jogo. Ele instala o CNF que veio junto, em C:\Jogos\CNF-Larp-$versaoCnf,
   e cria o atalho "DGTA Launcher" na area de trabalho.
4. Clique em JOGAR. Na PRIMEIRA vez o jogo compila os shaders: pode levar 30 a 60 minutos
   no menu, com uma barra no alto. Deixe terminar, nao feche.

Precisa de placa NVIDIA. Recomendado: em Graficos, "Memoria virtual do Windows" > Ajustar
(pede administrador e depois reiniciar o PC): evita o jogo fechar sozinho.

O launcher se atualiza sozinho pelo GitHub (Atualizacoes > Atualizar launcher)
e tambem procura versoes novas do CNF.
"@ | Set-Content (Join-Path $dst 'LEIA-ME.txt') -Encoding UTF8

    if (Test-Path $Saida) { Remove-Item $Saida -Force }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::CreateFromDirectory($tmp, $Saida, [IO.Compression.CompressionLevel]::Optimal, $false)
    $mb = (Get-Item $Saida).Length / 1MB
    Write-Host ("Pacote criado: {0} ({1:N0} MB)" -f $Saida, $mb)
} finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
