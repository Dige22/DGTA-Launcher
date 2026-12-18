# Aplica (ou desfaz) a traducao em portugues + giro fino no homestead.dll de um motor.
#   aplicar-homestead-ptbr.ps1 -Pasta C:\Jogos\DGELO            aplica
#   aplicar-homestead-ptbr.ps1 -Pasta C:\Jogos\DGELO -Desfazer  volta o original
# So mexe no homestead.dll exatamente da versao analisada (SHA-256 "original" do .patch). Outra versao do mod: nao toca
# em nada e avisa. Guarda o original como homestead.dll.original (sem .dll no fim: o jogo nao carrega).
# Codigo de saida: 0 = aplicado/ja estava, 1 = erro, 2 = versao diferente do mod (nada mudou).
param([Parameter(Mandatory = $true)][string]$Pasta, [switch]$Desfazer)
$ErrorActionPreference = 'Stop'
$dll = Join-Path $Pasta 'bin\mods\homestead.dll'
$orig = "$dll.original"
$patch = Join-Path $PSScriptRoot 'homestead-ptbr.patch'

function Get-Sha([byte[]]$b) {
    $h = [Security.Cryptography.SHA256]::Create()
    try { -join ($h.ComputeHash($b) | ForEach-Object { $_.ToString('x2') }) } finally { $h.Dispose() }
}
function ConvertFrom-Hex([string]$h) {
    $b = New-Object byte[] ($h.Length / 2)
    for ($i = 0; $i -lt $b.Length; $i++) { $b[$i] = [Convert]::ToByte($h.Substring($i * 2, 2), 16) }
    , $b
}
function Write-Seguro([string]$alvo, [byte[]]$b) {
    $tmp = "$alvo.novo"
    [IO.File]::WriteAllBytes($tmp, $b)
    Move-Item -LiteralPath $tmp -Destination $alvo -Force
}

# Pelagens dos pets (Homestead\coats.tsv): colunas 4 e 5 trocadas pelo homestead-pets.tsv. So no coats.tsv original.
$coats = Join-Path $Pasta 'bin\mods\Homestead\coats.tsv'
$coatsOrig = "$coats.original"
$shaCoats = 'ce3eccd6c4c18b3a7d22707b1b5f344fe49f965294d7748e4899202df118e7e4'
function Update-Pelagens([bool]$traduzir) {
    if (-not (Test-Path -LiteralPath $coats)) { return }
    $atualC = Get-Sha ([IO.File]::ReadAllBytes($coats))
    if (-not $traduzir) {
        if ($atualC -ne $shaCoats -and (Test-Path -LiteralPath $coatsOrig) -and (Get-Sha ([IO.File]::ReadAllBytes($coatsOrig))) -eq $shaCoats) {
            Write-Seguro $coats ([IO.File]::ReadAllBytes($coatsOrig))
        }
        return
    }
    if ($atualC -ne $shaCoats) { return }      # ja traduzido, ou outra versao
    $mapa = @{}
    foreach ($l in [IO.File]::ReadAllLines((Join-Path $PSScriptRoot 'homestead-pets.tsv'), [Text.Encoding]::UTF8)) {
        if ($l -and -not $l.StartsWith('#')) { $p = $l.Split("`t"); $mapa[$p[0]] = $p[1] }
    }
    $saida = foreach ($l in [IO.File]::ReadAllLines($coats)) {
        $p = $l.Split("`t")
        if ($p.Count -ge 5) { foreach ($i in 3, 4) { if ($mapa.ContainsKey($p[$i])) { $p[$i] = $mapa[$p[$i]] } } }
        $p -join "`t"
    }
    if (-not (Test-Path -LiteralPath $coatsOrig)) { Copy-Item -LiteralPath $coats -Destination $coatsOrig }
    Write-Seguro $coats ((New-Object Text.UTF8Encoding $false).GetBytes(($saida -join "`r`n") + "`r`n"))
}

try {
    if (-not (Test-Path -LiteralPath $dll)) { Write-Host 'O Homestead nao esta instalado neste motor.'; exit 2 }
    if (Get-Process larp -ErrorAction SilentlyContinue) { throw 'feche o jogo antes.' }
    $linhas = Get-Content -LiteralPath $patch
    $shaOrig = ($linhas | Where-Object { $_ -like 'original *' }).Split(' ')[1]
    $shaRes = ($linhas | Where-Object { $_ -like 'resultado *' }).Split(' ')[1]
    $atual = Get-Sha ([IO.File]::ReadAllBytes($dll))

    if ($Desfazer) {
        Update-Pelagens $false
        if ($atual -eq $shaOrig) { Write-Host 'O Homestead ja esta em ingles (original).'; exit 0 }
        if ($atual -ne $shaRes) { Write-Host 'Este homestead.dll nao e o traduzido por este launcher. Nada mudou.'; exit 2 }
        if (-not (Test-Path -LiteralPath $orig) -or (Get-Sha ([IO.File]::ReadAllBytes($orig))) -ne $shaOrig) { throw "nao achei o original em $orig" }
        Write-Seguro $dll ([IO.File]::ReadAllBytes($orig))
        Write-Host 'Homestead voltou ao original (ingles, giro de 15 graus).'
        exit 0
    }

    if ($atual -eq $shaRes) { Update-Pelagens $true; Write-Host 'O Homestead ja esta em portugues.'; exit 0 }
    if ($atual -ne $shaOrig) { Write-Host 'Esta versao do Homestead e diferente da que foi traduzida. A traducao nao foi aplicada (o mod continua funcionando em ingles).'; exit 2 }

    $b = [IO.File]::ReadAllBytes($dll)
    $mem = New-Object IO.MemoryStream
    $mem.Write($b, 0, $b.Length)
    foreach ($l in $linhas) {
        $p = $l.Split(' ')
        if ($p[0] -eq 'troca') {
            $off = [Convert]::ToInt64($p[1], 16); $ant = ConvertFrom-Hex $p[2]; $nov = ConvertFrom-Hex $p[3]
            for ($i = 0; $i -lt $ant.Length; $i++) { if ($b[$off + $i] -ne $ant[$i]) { throw ("o arquivo nao bate no ponto {0:x}" -f $off) } }
            $mem.Position = $off; $mem.Write($nov, 0, $nov.Length)
        } elseif ($p[0] -eq 'anexo') {
            $a = ConvertFrom-Hex $p[1]; $mem.Position = $b.Length; $mem.Write($a, 0, $a.Length)
        }
    }
    $novo = $mem.ToArray()
    if ((Get-Sha $novo) -ne $shaRes) { throw 'o resultado nao saiu como esperado. Nada foi mudado.' }
    if (-not (Test-Path -LiteralPath $orig)) { [IO.File]::WriteAllBytes($orig, $b) }
    Write-Seguro $dll $novo
    Update-Pelagens $true
    Write-Host 'Homestead em portugues, com giro fino (5 graus; 1 grau segurando Shift / LT no controle).'
    exit 0
} catch {
    Write-Host "Nao deu certo: $($_.Exception.Message)"
    exit 1
}
