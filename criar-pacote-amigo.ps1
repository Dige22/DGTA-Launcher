# Monta um zip para mandar o DGTA Launcher para outra pessoa, com o CNF junto.
#
#   criar-pacote-amigo.ps1 [-Saida <arquivo.zip>]
#
# O zip tem a pasta DGTA-Launcher com:
#   DGTA-Launcher-Instalador.exe   (compilado agora, leva o launcher dentro)
#   larp-vX.Y.Z-windows-FULL.zip   (o CNF da pasta cnf\; o instalador usa ele em vez de baixar)
#   COMO-INSTALAR.html e LEIA-ME.txt
# Nao leva: dados\ (suas configuracoes e historico), downloads\ e os backups.
param([string]$Saida = (Join-Path ([Environment]::GetFolderPath('Desktop')) 'DGTA-Launcher-para-amigo.zip'))
$ErrorActionPreference = 'Stop'
$Raiz = $PSScriptRoot

$zipCnf = @(Get-ChildItem (Join-Path $Raiz 'cnf') -Filter 'larp-v*-windows*-FULL.zip' -File -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 1)
if (-not $zipCnf.Count) { throw "não tem zip do CNF em $Raiz\cnf. Coloque lá o larp-vX.Y.Z-windows-FULL.zip." }
$zipCnf = $zipCnf[0]

# instalador sempre com o launcher atual
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Raiz 'instalador\compilar-instalador.ps1')
if ($LASTEXITCODE) { throw 'não consegui compilar o instalador.' }

$tmp = Join-Path $env:TEMP ('dgta-pacote-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$dst = Join-Path $tmp 'DGTA-Launcher'
New-Item -ItemType Directory -Force $dst | Out-Null
try {
    Copy-Item (Join-Path $Raiz 'DGTA-Launcher-Instalador.exe'), $zipCnf.FullName $dst
    if (Test-Path (Join-Path $Raiz 'COMO-INSTALAR.html')) { Copy-Item (Join-Path $Raiz 'COMO-INSTALAR.html') $dst }
    $versaoCnf = $zipCnf.Name -replace '^larp-', '' -replace '-windows.*$', ''
    @"
DGTA LAUNCHER - como instalar
=============================

GUIA COMPLETO: abra o COMO-INSTALAR.html (dois cliques).

Resumo:
1. Tenha a pasta do jogo (GTA VI de Xbox, a que tem o game_scarlett_master.exe),
   de preferencia em C:\Jogos\GTA6.Xbox.v1.0.2.1. O JOGO NAO VEM AQUI.
2. Extraia este zip (qualquer lugar, ex.: Downloads).
3. Dois cliques no DGTA-Launcher-Instalador.exe.
   Se o Windows avisar "O Windows protegeu o computador": Mais informacoes > Executar assim mesmo.
4. Confira a pasta do jogo, deixe marcada a memoria virtual e clique em Instalar.
   Ele instala o launcher em C:\Jogos\CNF-Launcher e o CNF $versaoCnf (o zip que esta aqui do lado).
5. Reinicie o PC (por causa da memoria virtual), abra o atalho "DGTA Launcher" e clique em JOGAR.
   Na PRIMEIRA vez o jogo compila os shaders: 30 a 60 minutos no menu. Deixe terminar.

Deixe o larp-$versaoCnf-windows-FULL.zip na MESMA pasta do instalador.
"@ | Set-Content (Join-Path $dst 'LEIA-ME.txt') -Encoding UTF8

    if (Test-Path $Saida) { Remove-Item $Saida -Force }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::CreateFromDirectory($tmp, $Saida, [IO.Compression.CompressionLevel]::Optimal, $false)
    Write-Host ("Pacote criado: {0} ({1:N0} MB)" -f $Saida, ((Get-Item $Saida).Length / 1MB))
} finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
