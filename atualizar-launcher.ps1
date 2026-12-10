# Atualizador do proprio DGTA Launcher, a partir do repositorio (fechado) no GitHub.
# O repositorio e privado: usa o login do GitHub CLI (gh auth token) deste PC. Sem ele, nao acha atualizacao.
#
#   atualizar-launcher.ps1 -Acao Procurar|Instalar -Dados <pasta dados> [-Cnf <pasta do CNF em uso>]
#
# Procurar: le os commits do repositorio e compara com a versao instalada (dados\launcher-versao.txt).
# Instalar: baixa o zip dessa versao, confere se o launcher novo abre sem erro de sintaxe, guarda um backup
#           (dados\launcher-backup) e copia os arquivos. Os da pasta para-a-pasta-do-CNF vao para a pasta do CNF.
#           Nunca mexe em dados\ (configuracoes, historico) nem nos .ini do CNF.
# Escreve o andamento em <Dados>\launcher-upd-status.json e o resultado da busca em <Dados>\launcher-upd-info.json.
param(
    [Parameter(Mandatory)][ValidateSet('Procurar', 'Instalar')][string]$Acao,
    [Parameter(Mandatory)][string]$Dados,
    [string]$Cnf = '',
    [string]$Raiz = $PSScriptRoot,                 # trocavel so para teste
    [string]$Repo = 'Dige22/DGTA-Launcher'
)
$ErrorActionPreference = 'Stop'
# PS 5.1 com -File: o $PSScriptRoot pode vir vazio no valor padrao do param; aqui no corpo ele ja existe.
if (-not $Raiz) { $Raiz = $PSScriptRoot }
if (-not $Raiz) { throw 'nao achei a pasta do launcher.' }
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Api = "https://api.github.com/repos/$Repo"
$StatusFile = Join-Path $Dados 'launcher-upd-status.json'
$InfoFile = Join-Path $Dados 'launcher-upd-info.json'
$VersaoFile = Join-Path $Dados 'launcher-versao.txt'
$Cab = @{ 'User-Agent' = 'DGTA-Launcher'; 'Accept' = 'application/vnd.github+json' }
New-Item -ItemType Directory -Force $Dados | Out-Null

function Write-Json($obj, [string]$arq) {
    $tmp = "$arq.tmp"
    [IO.File]::WriteAllText($tmp, ($obj | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding $false))
    Move-Item $tmp $arq -Force
}
function Set-Status([string]$estado, [string]$msg, [double]$progresso = -1) {
    Write-Json ([ordered]@{ acao = $Acao; estado = $estado; mensagem = $msg; progresso = $progresso; quando = (Get-Date).ToString('s') }) $StatusFile
}
function Get-Atual { if (Test-Path $VersaoFile) { return (Get-Content $VersaoFile -TotalCount 1).Trim() }; return '' }

function Get-Token {
    # login do GitHub CLI deste PC (repositorio privado)
    foreach ($g in @((Get-Command gh -ErrorAction SilentlyContinue).Source, "$env:ProgramFiles\GitHub CLI\gh.exe")) {
        if ($g -and (Test-Path $g)) {
            try { $tk = & $g auth token 2>$null | Select-Object -First 1; if ($tk) { return ([string]$tk).Trim() } } catch {}
        }
    }
    return ''
}
$Token = Get-Token
if ($Token) { $Cab['Authorization'] = "Bearer $Token" }
function Get-Commits {
    if ($Token) {
        $lista = Invoke-RestMethod "$Api/commits?per_page=30" -Headers $Cab -TimeoutSec 30    # no PS 5.1 vem como um objeto so: abre a lista
        return @(@($lista) | ForEach-Object { $_ } | ForEach-Object {
                [pscustomobject]@{ sha = [string]$_.sha; data = [string]$_.commit.committer.date; msg = (([string]$_.commit.message) -split "`n")[0].Trim() }
            })
    }
    # sem login: so funciona se o repositorio for publico (feed de commits, sem limite de consultas)
    try {
        $x = [xml](Invoke-WebRequest "https://github.com/$Repo/commits/main.atom" -UseBasicParsing -Headers @{ 'User-Agent' = 'DGTA-Launcher' } -TimeoutSec 30).Content
        $l = @($x.feed.entry | ForEach-Object {
                $id = [string]$_.id
                if ($id -match 'Commit/([0-9a-f]{40})') { [pscustomobject]@{ sha = $matches[1]; data = [string]$_.updated; msg = ([string]$_.title).Trim() } }
            })
        if ($l.Count) { return $l }
    } catch {}
    throw 'sem acesso ao repositório do launcher (ele é fechado: precisa do login do GitHub do dono neste PC).'
}
function Find-Versao {
    $lista = @(Get-Commits)
    if (-not $lista.Count) { throw 'o GitHub não respondeu a lista de versões.' }
    $atual = Get-Atual
    $notas = New-Object Collections.Generic.List[string]
    $achou = $false
    foreach ($c in $lista) {
        if ($atual -and $c.sha -eq $atual) { $achou = $true; break }
        $d = try { ([datetime]$c.data).ToLocalTime().ToString('dd/MM HH:mm') } catch { '' }
        $notas.Add(('{0}  {1}' -f $d, $c.msg))
    }
    $novo = $lista[0]
    [ordered]@{
        atual      = $atual
        nova       = $novo.sha
        nova_data  = $novo.data
        tem_nova   = ($novo.sha -ne $atual)
        notas      = @($notas)
        incompleto = ($atual -and -not $achou)      # versao instalada muito antiga ou desconhecida
        pagina     = "https://github.com/$Repo/commits"
        verificado = (Get-Date).ToString('s')
    }
}

try {
    if ($Acao -eq 'Procurar') {
        Set-Status 'rodando' 'Procurando atualização do launcher no GitHub...'
        $i = Find-Versao
        Write-Json $i $InfoFile
        Set-Status 'ok' $(if ($i.tem_nova) { 'Tem atualização do launcher.' } else { 'O launcher já está na versão mais nova.' }) 100
        exit 0
    }

    # ---------- Instalar ----------
    if (Get-Process larp, vigia -ErrorAction SilentlyContinue) { throw 'feche o jogo antes de atualizar o launcher.' }
    Set-Status 'rodando' 'Conferindo a versão mais nova...' 5
    $i = Find-Versao
    Write-Json $i $InfoFile
    if (-not $i.tem_nova) { Set-Status 'ok' 'O launcher já está na versão mais nova.' 100; exit 0 }
    $sha = $i.nova

    $tmp = Join-Path $Dados 'upd-launcher'
    if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
    New-Item -ItemType Directory -Force $tmp | Out-Null
    $zip = Join-Path $tmp 'launcher.zip'
    Set-Status 'rodando' 'Baixando o launcher novo...' 20
    if ($Token) { Invoke-WebRequest "$Api/zipball/$sha" -OutFile $zip -UseBasicParsing -Headers @{ 'User-Agent' = 'DGTA-Launcher'; 'Authorization' = "Bearer $Token" } -TimeoutSec 120 }
    else { Invoke-WebRequest "https://codeload.github.com/$Repo/zip/$sha" -OutFile $zip -UseBasicParsing -Headers @{ 'User-Agent' = 'DGTA-Launcher' } -TimeoutSec 120 }
    Set-Status 'rodando' 'Conferindo os arquivos...' 45
    Expand-Archive $zip (Join-Path $tmp 'x') -Force
    $src = @(Get-ChildItem (Join-Path $tmp 'x') -Directory)[0].FullName
    $novoPs1 = Join-Path $src 'CNF-Launcher.ps1'
    if (-not (Test-Path $novoPs1)) { throw 'o pacote baixado não tem o CNF-Launcher.ps1.' }
    foreach ($ps in Get-ChildItem $src -Recurse -Filter *.ps1) {
        $erros = $null; $tk = $null
        [void][Management.Automation.Language.Parser]::ParseFile($ps.FullName, [ref]$tk, [ref]$erros)
        if ($erros.Count) { throw "a versão nova veio com erro no $($ps.Name); nada foi trocado." }
    }

    # Backup do launcher atual (guarda os 3 ultimos)
    Set-Status 'rodando' 'Guardando backup do launcher atual...' 60
    $bkRaiz = Join-Path $Dados 'launcher-backup'
    $bk = Join-Path $bkRaiz (Get-Date).ToString('yyyyMMdd-HHmmss')
    New-Item -ItemType Directory -Force $bk | Out-Null
    Get-ChildItem $Raiz -File | Where-Object { $_.Name -notmatch '\.antes-' } | Copy-Item -Destination $bk
    if ($Cnf -and (Test-Path $Cnf)) {
        $bkCnf = Join-Path $bk 'pasta-do-CNF'
        foreach ($rel in Get-ChildItem (Join-Path $src 'para-a-pasta-do-CNF') -Recurse -File | ForEach-Object { $_.FullName.Substring($src.Length + 'para-a-pasta-do-CNF'.Length + 2) }) {
            $o = Join-Path $Cnf $rel
            if (Test-Path $o) { $d = Join-Path $bkCnf $rel; New-Item -ItemType Directory -Force (Split-Path $d) | Out-Null; Copy-Item $o $d }
        }
    }
    Set-Content (Join-Path $bk 'versao.txt') (Get-Atual)
    Get-ChildItem $bkRaiz -Directory | Sort-Object Name -Descending | Select-Object -Skip 3 | Remove-Item -Recurse -Force

    # Copia: arquivos da raiz e pasta xinput-r3 para o launcher; para-a-pasta-do-CNF para a pasta do CNF
    Set-Status 'rodando' 'Instalando...' 75
    Get-ChildItem $src -File | Where-Object { $_.Name -ne '.gitignore' } | Copy-Item -Destination $Raiz -Force
    # para-a-pasta-do-CNF fica tambem no launcher (usado para instalar o CNF do zero)
    foreach ($dir in Get-ChildItem $src -Directory | Where-Object { $_.Name -notin 'dados', 'cnf' }) {
        $dst = Join-Path $Raiz $dir.Name
        New-Item -ItemType Directory -Force $dst | Out-Null
        Copy-Item (Join-Path $dir.FullName '*') $dst -Recurse -Force
    }
    $pastaCnf = Join-Path $src 'para-a-pasta-do-CNF'
    if ($Cnf -and (Test-Path $Cnf) -and (Test-Path $pastaCnf)) { Copy-Item (Join-Path $pastaCnf '*') $Cnf -Recurse -Force }

    Set-Content $VersaoFile $sha
    $i.atual = $sha; $i.tem_nova = $false; $i.notas = @(); $i.incompleto = $false
    Write-Json $i $InfoFile
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
    Set-Status 'ok' 'Launcher atualizado! Ele vai reabrir sozinho.' 100
} catch {
    Set-Status 'erro' ("Não deu para " + $(if ($Acao -eq 'Procurar') { 'procurar' } else { 'atualizar' }) + " o launcher: $($_.Exception.Message)")
    exit 1
}
