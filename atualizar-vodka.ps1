# Atualizador do VODKA (github.com/skuza-oss/vodka) e do DarlingLucia (-Motor darling, github.com/Praisser/DarlingLucia,
# C:\Jogos\DARLING) para o DGTA Launcher. Mesmo formato de status/info do
# atualizar-cnf.ps1, para o painel Atualizações funcionar igual com os dois motores.
#
#   atualizar-vodka.ps1 -Acao Procurar|Baixar|Instalar|ApagarAntigas|InstalarNovo -Dados <dados\vodka do launcher> [-Cnf <pasta do CNF>]
#
# InstalarNovo: para quem ainda nao tem o VODKA. Baixa a versao mais nova (conferindo o SHA-256), monta a pasta no
# formato do CNF com os arquivos do launcher (vodka-base) e copia do CNF a pasta do jogo, os controles e os saves
# (so copia: o CNF nao e mexido). Monta tudo numa pasta temporaria e so no fim vira C:\Jogos\VODKA.
#
# O VODKA fica sempre em C:\Jogos\VODKA (formato do CNF: bin\larp.exe = vodka.exe renomeado). Instalar troca so os
# arquivos do programa; NUNCA mexe em data\ (saves), cache\, options.ini, bindings.ini, controls.ini, atalhos,
# game-dir.txt, nem no bin\launch.ps1 e bin\controles-vodka.ps1 (feitos pelo launcher). A versao anterior fica em
# C:\Jogos\VODKA\backup\<versao>; se algo falhar no meio, ela volta sozinha.
param(
    [Parameter(Mandatory)][ValidateSet('Procurar', 'Baixar', 'Instalar', 'ApagarAntigas', 'InstalarNovo')][string]$Acao,
    [Parameter(Mandatory)][string]$Dados,
    [string]$Pasta,
    [string]$Cnf,
    # darling: o DarlingLucia, montado no mesmo formato do VODKA (bin\larp.exe = DarlingLucia.exe renomeado).
    # Ele so sai como instalador (NSIS): o instalador roda calado numa pasta temporaria, os arquivos sao copiados
    # e o desinstalador dele tira os atalhos e o registro que o instalador criou.
    # dgelo: o VODKA compilado por nos com correcoes extras. O pacote (nas Releases do launcher, tag dgelo-v...)
    # traz so o programa: ao instalar do zero, os componentes, a cache de shaders, os saves e os controles vem do VODKA
    # instalado; ao atualizar, ficam os que ja estao na pasta do DGelo.
    [ValidateSet('vodka', 'darling', 'dgelo')][string]$Motor = 'vodka'
)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Darling = ($Motor -eq 'darling'); $Dgelo = ($Motor -eq 'dgelo')
$Repo = if ($Darling) { 'Praisser/DarlingLucia' } elseif ($Dgelo) { 'Dige22/DGTA-Launcher' } else { 'skuza-oss/vodka' }
$NomeMotor = if ($Darling) { 'DarlingLucia' } elseif ($Dgelo) { 'DGelo' } else { 'VODKA' }
$ExeNome = if ($Darling) { 'DarlingLucia.exe' } elseif ($Dgelo) { 'dgelo.exe' } else { 'vodka.exe' }
if (-not $Pasta) { $Pasta = if ($Darling) { 'C:\Jogos\DARLING' } elseif ($Dgelo) { 'C:\Jogos\DGELO' } else { 'C:\Jogos\VODKA' } }
$Api = "https://api.github.com/repos/$Repo"
$Site = "https://github.com/$Repo"
$Raiz = $PSScriptRoot
$PastaDown = Join-Path $Raiz ('downloads\' + $Motor)
$StatusFile = Join-Path $Dados 'atualizacao-status.json'
$InfoFile = Join-Path $Dados 'atualizacao-info.json'
$Bin = Join-Path $Pasta 'bin'
$PastaBackup = Join-Path $Pasta 'backup'
$Arquivo = 'vodka-win64.zip'
$ArquivoRe = if ($Darling) { '^DarlingLucia-v[\d.]+-Setup\.exe$' } elseif ($Dgelo) { '^DGelo-v[\d.]+-win64\.zip$' } else { '^' + [regex]::Escape($Arquivo) + '$' }
New-Item -ItemType Directory -Force $Dados, $PastaDown | Out-Null

function Write-Json($obj, [string]$arq) {
    $tmp = "$arq.tmp"
    [IO.File]::WriteAllText($tmp, ($obj | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding $false))
    Move-Item $tmp $arq -Force
}
function Set-Status([string]$estado, [string]$msg, [double]$progresso = -1) {
    Write-Json ([ordered]@{ acao = $Acao; estado = $estado; mensagem = $msg; progresso = $progresso; quando = (Get-Date).ToString('s') }) $StatusFile
}
function Get-Versao([string]$s) { try { return [version](($s -replace '^v', '') -replace '[^0-9.].*$', '') } catch { return $null } }
function Get-VerInstalada { try { return (Get-Content (Join-Path $Pasta 'VERSAO.txt') -TotalCount 1).Trim() } catch { return '' } }
function Get-Antigas { @(Get-ChildItem $PastaBackup -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending) }

# ---------- Procurar ----------
function Find-Atualizacao {
    $h = @{ 'User-Agent' = 'DGTA-Launcher'; 'Accept' = 'application/vnd.github+json' }
    $r = $null
    try { $r = Invoke-RestMethod "$Api/releases/latest" -Headers $h -UseBasicParsing -TimeoutSec 30 } catch {}
    if (-not $r) {
        # API no limite (60 consultas/hora): tenta pelo gh, se ele estiver no PC
        try { $j = & gh api "repos/$Repo/releases/latest" 2>$null; if ($LASTEXITCODE -eq 0 -and $j) { $r = ($j -join "`n") | ConvertFrom-Json } } catch {}
    }
    if ($Dgelo) {
        # as Releases do launcher: vale a mais nova com a tag dgelo-...
        $r = $null
        try { $todas = Invoke-RestMethod "$Api/releases?per_page=30" -Headers $h -UseBasicParsing -TimeoutSec 30; $r = @($todas | Where-Object { $_.tag_name -like 'dgelo-*' -and -not $_.draft })[0] } catch {}
    }
    if (-not $r) { throw 'o GitHub não respondeu agora (limite de consultas). Tente de novo daqui a pouco.' }
    $asset = $null
    foreach ($a in @($r.assets)) { if ($a.name -match $ArquivoRe) { $asset = $a; break } }
    if (-not $asset) { throw "a versão $($r.tag_name) não tem o pacote do $NomeMotor." }
    $Arquivo = [string]$asset.name
    $corpo = [string]$r.body
    $tag = ([string]$r.tag_name) -replace '^dgelo-'   # DGelo: "dgelo-v1.1" -> "v1.1"
    $sha = ''
    if ($asset.digest -match '^sha256:([0-9a-fA-F]{64})$') { $sha = $matches[1].ToUpper() }
    elseif ($corpo -match ([regex]::Escape($Arquivo) + '[^\r\n]*?([0-9A-Fa-f]{64})')) { $sha = $matches[1].ToUpper() }
    if (-not $sha) {
        # SHA256SUMS.txt da mesma versao
        foreach ($a in @($r.assets)) {
            if ($a.name -eq 'SHA256SUMS.txt') {
                try {
                    $txt = (Invoke-WebRequest $a.browser_download_url -UseBasicParsing -Headers @{ 'User-Agent' = 'DGTA-Launcher' } -TimeoutSec 30).Content
                    if ($txt -is [byte[]]) { $txt = [Text.Encoding]::UTF8.GetString($txt) }
                    if ($txt -match ('([0-9A-Fa-f]{64})\s+\*?' + [regex]::Escape($Arquivo))) { $sha = $matches[1].ToUpper() }
                } catch {}
            }
        }
    }
    if (-not $sha) { throw "a versão $($r.tag_name) não publicou o código SHA-256 do zip: não dá para conferir, então não vou baixar." }
    $cache = ''
    if ($corpo -match '(?i)\b0\s*%[^\r\n]{0,40}(cache|invalidat)') { $cache = 'mantém o cache (abre rápido)' }
    elseif ($corpo -match '(?i)shader cache[^\r\n]{0,40}(rebuil|re-?translat)') { $cache = 'recompila os shaders na primeira abertura' }
    return [ordered]@{
        tag = $tag; nome = [string]$r.name; publicado = [string]$r.published_at; pagina = [string]$r.html_url
        arquivo = $Arquivo; url = [string]$asset.browser_download_url; tamanho = [long]$asset.size
        sha256 = $sha; sha256_exe = ''; cache = $cache; notas = $corpo
    }
}
function Save-Zip($rel) {
    $zip = Join-Path $PastaDown $rel.arquivo
    $parte = "$zip.parte"
    $req = [Net.HttpWebRequest]::Create($rel.url)
    $req.UserAgent = 'DGTA-Launcher'; $req.Timeout = 30000; $req.ReadWriteTimeout = 60000
    $resp = $req.GetResponse()
    $total = $resp.ContentLength; if ($total -le 0) { $total = $rel.tamanho }
    $in = $resp.GetResponseStream(); $out = [IO.File]::Create($parte)
    try {
        $buf = New-Object byte[] 262144; $feito = 0L; $ultimo = [datetime]::MinValue
        while (($n = $in.Read($buf, 0, $buf.Length)) -gt 0) {
            $out.Write($buf, 0, $n); $feito += $n
            if (((Get-Date) - $ultimo).TotalMilliseconds -gt 400) {
                $ultimo = Get-Date
                Set-Status 'rodando' ("Baixando o $NomeMotor {0}: {1:N1} de {2:N1} MB" -f $rel.tag, ($feito / 1MB), ($total / 1MB)) ([math]::Round(100.0 * $feito / $total, 1))
            }
        }
    } finally { $out.Close(); $in.Close(); $resp.Close() }
    if ((Get-Item $parte).Length -ne $rel.tamanho) { Remove-Item $parte -Force; throw 'o download veio incompleto. Tente de novo.' }
    Set-Status 'rodando' 'Conferindo o arquivo baixado...' 100
    if ((Get-FileHash $parte -Algorithm SHA256).Hash -ne $rel.sha256) { Remove-Item $parte -Force; throw 'o arquivo baixado não bate com o código publicado no GitHub. Tente de novo.' }
    Move-Item $parte $zip -Force
    Set-Content (Join-Path $PastaDown ($rel.arquivo + '.ok')) "$($rel.tag) $($rel.sha256)"
    return $zip
}
function Get-RelSalvo {
    if (-not (Test-Path $InfoFile)) { return $null }
    try {
        $i = Get-Content $InfoFile -Raw -Encoding UTF8 | ConvertFrom-Json
        if (-not $i.url) { return $null }
        $r = [ordered]@{}
        foreach ($k in 'tag', 'nome', 'publicado', 'pagina', 'arquivo', 'url', 'tamanho', 'sha256', 'sha256_exe', 'cache', 'notas') { $r[$k] = $i.$k }
        $r.tamanho = [long]$r.tamanho
        return $r
    } catch { return $null }
}
function Get-InfoCompleta($rel) {
    $atual = Get-VerInstalada
    $vAtual = Get-Versao $atual; $vNova = Get-Versao $rel.tag
    $zip = Join-Path $PastaDown $rel.arquivo
    $ok = Join-Path $PastaDown ($rel.arquivo + '.ok')
    $baixado = (Test-Path $zip) -and (Get-Item $zip).Length -eq $rel.tamanho -and (Test-Path $ok) -and ((Get-Content $ok -Raw).Trim() -eq "$($rel.tag) $($rel.sha256)")
    $info = [ordered]@{
        instalada = $atual; pasta_instalada = $Pasta
        nova = $rel.tag; tem_nova = [bool]($vNova -and (-not $vAtual -or $vNova -gt $vAtual)); baixado = [bool]$baixado; zip = $zip
        antigas = @(Get-Antigas | ForEach-Object { $_.Name }); verificado = (Get-Date).ToString('s')
    }
    foreach ($k in $rel.Keys) { $info[$k] = $rel[$k] }
    return $info
}
# Os arquivos do programa (o resto da pasta e seu: saves, cache, opcoes, controles)
$Docs = @('README.md', 'CHANGELOG.md', 'LICENSE')
$Nossos = @('launch.ps1', 'controles-vodka.ps1', 'xinput1_4.dll')   # do launcher, nunca substituidos
function Expand-Pacote([string]$arq, [string]$dest) {
    # zip (VODKA) ou instalador NSIS (DarlingLucia). Devolve a pasta com o exe.
    if ($arq -match '\.zip$') { Expand-Archive $arq $dest -Force; return }
    $tinha = Test-Path 'HKCU:\Software\DarlingLucia'   # ja tem o instalador oficial no PC: nao mexe no dele
    $p = Start-Process $arq -ArgumentList "/S /D=$dest" -Wait -PassThru
    if ($p.ExitCode -ne 0) { throw "o instalador do $NomeMotor falhou (código $($p.ExitCode))." }
    $un = Join-Path $dest 'Uninstall.exe'
    if (-not $tinha -and (Test-Path $un)) {
        # copia os arquivos antes: o desinstalador apaga os dele (e tira o atalho e o registro que o instalador fez)
        $guarda = "$dest-arquivos"
        Copy-Item (Join-Path $dest 'bin') $guarda -Recurse -Force
        Start-Process $un -ArgumentList "/S _?=$dest" -Wait | Out-Null
        if (Test-Path $dest) { Remove-Item $dest -Recurse -Force -ErrorAction SilentlyContinue }
        New-Item -ItemType Directory -Force $dest | Out-Null
        Move-Item $guarda (Join-Path $dest 'bin')
    }
}
function Copy-Componentes([string]$binDest, [string]$origem) {
    # DarlingLucia: usa os mesmos componentes oficiais (D3D12, DLSS, Streamline, MFG, FSR) do VODKA instalado
    foreach ($d in 'D3D12', 'dlss', 'streamline', 'mfg', 'fsr') {
        $o = Join-Path $origem "bin\$d"; $dd = Join-Path $binDest $d
        if ((Test-Path $o) -and -not (Test-Path $dd)) { Copy-Item $o $dd -Recurse -Force }
    }
}
function Copy-DoVodka([string]$stage, [string]$origem) {
    # DGelo: e o VODKA por dentro, entao usa os componentes e a cache de shaders ja prontos do VODKA deste PC.
    foreach ($d in 'D3D12', 'dlss', 'streamline', 'mfg', 'fsr', 'dlss-nr-compat', 'licenses', 'scripts') {
        $o = Join-Path $origem "bin\$d"; if (Test-Path $o) { Copy-Item $o (Join-Path $stage "bin\$d") -Recurse -Force }
    }
    Get-ChildItem (Join-Path $origem 'bin') -File -Filter 'RTX40MFG-UI*.ini' | Copy-Item -Destination (Join-Path $stage 'bin') -Force
    $cv = Join-Path $origem 'cache'; $cd = Join-Path $stage 'cache'
    if (-not (Test-Path $cv)) { return }
    # shaders e blobs: o motor so troca esses arquivos inteiros (grava outro e renomeia), entao podem ser o mesmo arquivo no
    # disco (hard link) sem um motor mexer no do outro, e sem gastar espaco. Os outros sao escritos no lugar: copia.
    # dstorage (pode ter muitos GB) o jogo refaz sozinho.
    Add-Type -TypeDefinition @"
using System; using System.IO; using System.Runtime.InteropServices;
public static class LigaCache {
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool CreateHardLinkW(string novo, string velho, IntPtr s);
    public static int Pasta(string de, string para) {
        int n = 0; Directory.CreateDirectory(para);
        foreach (string f in Directory.EnumerateFiles(de)) {
            string d = Path.Combine(para, Path.GetFileName(f));
            if (f.EndsWith(".tmp", StringComparison.OrdinalIgnoreCase)) continue;
            if (!CreateHardLinkW(d, f, IntPtr.Zero)) File.Copy(f, d, true);
            n++;
        }
        foreach (string s in Directory.EnumerateDirectories(de)) n += Pasta(s, Path.Combine(para, Path.GetFileName(s)));
        return n;
    }
}
"@
    New-Item -ItemType Directory -Force (Join-Path $cd 'pipelines') | Out-Null
    foreach ($d in 'shaders', 'pipelines\blobs') { $o = Join-Path $cv $d; if (Test-Path $o) { [void][LigaCache]::Pasta($o, (Join-Path $cd $d)) } }
    Get-ChildItem (Join-Path $cv 'pipelines') -File -ErrorAction SilentlyContinue | Copy-Item -Destination (Join-Path $cd 'pipelines') -Force
    $im = Join-Path $cv 'images'; if (Test-Path $im) { Copy-Item $im (Join-Path $cd 'images') -Recurse -Force }
}
function Invoke-Runtimes {
    if ($Dgelo) { return }   # ja vieram do VODKA (Copy-DoVodka)
    if ($Darling) { Copy-Componentes $script:Bin $(if ($Cnf) { $Cnf } else { 'C:\Jogos\VODKA' }); return }
    # Componentes oficiais (D3D12, DLSS, Streamline, MFG-Unlocker, FSR) que a versao nova pede; o script do VODKA
    # confere cada arquivo e so baixa o que mudou.
    $script = Join-Path $script:Bin 'scripts\get-runtimes.ps1'
    if (-not (Test-Path $script)) { return }
    $env:Path = ($env:Path -split ';' | Where-Object { $_ -notmatch 'mingw64\\bin|Git\\usr\\bin' }) -join ';'   # o script quebra com dois curl.exe
    & $script -Destination $script:Bin -Components D3D12, DLSS, Streamline, MFG, FSR *>&1 | Out-Null
}

$script:backupFeito = $null; $script:stageNovo = $null
try {
    switch ($Acao) {
        'Procurar' {
            Set-Status 'rodando' "Procurando versão nova do $NomeMotor no GitHub..."
            $info = Get-InfoCompleta (Find-Atualizacao)
            Write-Json $info $InfoFile
            Set-Status 'ok' $(if ($info.tem_nova) { "Nova versão do $NomeMotor disponível: $($info.nova)." } else { "Você já está na versão mais nova do $NomeMotor ($($info.instalada))." })
        }

        'Baixar' {
            Set-Status 'rodando' 'Preparando o download...' 0
            $rel = Get-RelSalvo
            if (-not $rel) { $rel = Find-Atualizacao }
            [void](Save-Zip $rel)
            Get-ChildItem $PastaDown -File | Where-Object { $_.Name -ne $rel.arquivo -and $_.Name -ne ($rel.arquivo + '.ok') } | Remove-Item -Force -ErrorAction SilentlyContinue
            Write-Json (Get-InfoCompleta $rel) $InfoFile
            Set-Status 'ok' "$NomeMotor $($rel.tag) baixado e conferido. Pronto para instalar."
        }

        'Instalar' {
            if (Get-Process larp -ErrorAction SilentlyContinue) { throw 'o jogo está aberto. Feche o jogo antes de instalar.' }
            if (-not (Test-Path (Join-Path $Bin 'larp.exe'))) { throw "o $NomeMotor não está instalado em $Pasta." }
            Set-Status 'rodando' 'Preparando a instalação...' 0
            $rel = Get-RelSalvo
            if (-not $rel) { throw 'baixe a atualização primeiro.' }
            $zip = Join-Path $PastaDown $rel.arquivo
            if (-not (Test-Path $zip)) { throw 'o arquivo baixado não foi encontrado. Baixe de novo.' }
            if ((Get-FileHash $zip -Algorithm SHA256).Hash -ne $rel.sha256) { throw 'o arquivo baixado está diferente do publicado. Baixe de novo.' }
            $velha = (Get-VerInstalada) -replace '\s*\(.*$'; if (-not $velha) { $velha = 'anterior' }   # DGelo: "v1.0 (VODKA 0.7.3)" -> "v1.0"

            # 1. extrai numa pasta temporaria e confere
            Set-Status 'rodando' 'Extraindo...' 10
            $tmp = Join-Path $Pasta ('_tmp_' + [guid]::NewGuid().ToString('N').Substring(0, 8))
            Expand-Pacote $zip $tmp
            $exe = Get-ChildItem $tmp -Recurse -File -Filter $ExeNome | Select-Object -First 1
            if (-not $exe) { Remove-Item $tmp -Recurse -Force; throw "o pacote não tem o $ExeNome." }
            $src = $exe.DirectoryName
            if (-not $Darling -and -not (Test-Path (Join-Path $src 'shader-replace'))) { Remove-Item $tmp -Recurse -Force; throw 'o zip não tem a pasta shader-replace.' }

            # 2. guarda a versao atual (so os arquivos do programa)
            Set-Status 'rodando' "Guardando a versão atual ($velha) como backup..." 30
            $bk = Join-Path $PastaBackup $velha
            if (Test-Path $bk) { $bk = "$bk-" + (Get-Date -Format 'yyyyMMdd-HHmmss') }
            New-Item -ItemType Directory -Force (Join-Path $bk 'bin') | Out-Null
            $itensBin = @(Get-ChildItem $src | Where-Object { $_.Name -notin $Docs + 'VERSAO.txt' } | ForEach-Object { if ($_.Name -eq $ExeNome) { 'larp.exe' } else { $_.Name } })
            foreach ($n in $itensBin) { $p = Join-Path $Bin $n; if (Test-Path $p) { Copy-Item $p (Join-Path $bk 'bin') -Recurse -Force } }
            # (teclado e controle: a atualizacao nao mexe neles, mas a copia fica junto por seguranca)
            foreach ($n in $Docs + 'VERSAO.txt', 'bindings.ini', 'controls.ini', 'atalhos-controle.ini') { $p = Join-Path $Pasta $n; if (Test-Path $p) { Copy-Item $p $bk -Force } }
            $script:backupFeito = [pscustomobject]@{ pasta = $bk; itens = $itensBin; tmp = $tmp }

            # 3. troca os arquivos do programa
            Set-Status 'rodando' 'Instalando os arquivos novos...' 50
            foreach ($item in Get-ChildItem $src) {
                if ($item.Name -eq 'VERSAO.txt') { continue }   # so no fim, quando tudo deu certo
                if ($item.Name -in $Docs) { Copy-Item $item.FullName $Pasta -Force; continue }
                $nome = if ($item.Name -eq $ExeNome) { 'larp.exe' } else { $item.Name }
                if ($nome -in $Nossos) { continue }
                $dest = Join-Path $Bin $nome
                if ($item.PSIsContainer) { if (Test-Path $dest) { Remove-Item $dest -Recurse -Force }; Copy-Item $item.FullName $dest -Recurse -Force }
                else { Copy-Item $item.FullName $dest -Force }
            }

            # as escolhas feitas no menu do coop continuam
            $ci = Join-Path $bk 'bin\runtime\shvi\coop.ini'; $cd = Join-Path $Bin 'runtime\shvi'
            if ((Test-Path $ci) -and (Test-Path $cd)) { Copy-Item $ci $cd -Force }

            # 4. componentes que a versao nova pede
            Set-Status 'rodando' 'Conferindo os componentes (DLSS, Direct3D 12, frame gen)...' 75
            Invoke-Runtimes
            foreach ($f in 'D3D12\D3D12Core.dll', 'dlss\nvngx_dlss.dll', 'streamline\sl.interposer.dll', 'mfg\MFGUnlocker.dll') {
                if (-not (Test-Path (Join-Path $Bin $f))) { throw "faltou o componente $f depois da instalação." }
            }

            # 5. pronto
            $vPacote = Join-Path $src 'VERSAO.txt'
            if ($Dgelo -and (Test-Path $vPacote)) { Copy-Item $vPacote $Pasta -Force } else { Set-Content (Join-Path $Pasta 'VERSAO.txt') $rel.tag -Encoding ASCII }
            Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
            $script:backupFeito = $null
            Remove-Item $zip, "$zip.ok" -Force -ErrorAction SilentlyContinue
            try { Write-Json (Get-InfoCompleta $rel) $InfoFile } catch {}
            Set-Status 'ok' "$NomeMotor $($rel.tag) instalado! Seus saves e configurações continuam. A versão $velha ficou guardada como backup." 100
        }

        'InstalarNovo' {
            if (Get-Process larp -ErrorAction SilentlyContinue) { throw 'o jogo está aberto. Feche o jogo antes de instalar.' }
            if (Test-Path (Join-Path $Bin 'larp.exe')) { throw "o $NomeMotor já está instalado em $Pasta." }
            if ((Test-Path $Pasta) -and @(Get-ChildItem $Pasta -Force).Count) { throw "a pasta $Pasta já existe e não está vazia. Renomeie ou apague ela antes." }
            $base = Join-Path $Raiz 'vodka-base'
            foreach ($n in 'launch.ps1', 'controles-vodka.ps1', 'options.ini') { if (-not (Test-Path (Join-Path $base $n))) { throw "falta o arquivo vodka-base\$n do launcher. Atualize o launcher." } }
            if (-not $Cnf -or -not (Test-Path (Join-Path $Cnf 'game-dir.txt'))) { throw "instale o VODKA primeiro: o $NomeMotor usa a mesma pasta do jogo que ele." }
            $gameDir = (Get-Content (Join-Path $Cnf 'game-dir.txt') -TotalCount 1).Trim()
            if (-not $gameDir -or -not (Test-Path $gameDir)) { throw "a pasta do jogo ($gameDir) não foi encontrada." }

            if ($Dgelo) {
                $vv = $null; try { $vv = Get-Versao ((Get-Content (Join-Path $Cnf 'VERSAO.txt') -TotalCount 1).Trim()) } catch {}
                if (-not $vv -or $vv -lt [version]'0.7.3') { throw 'o DGelo precisa do VODKA 0.7.3 ou mais novo, para usar os shaders dele. Atualize o VODKA em Atualizações, abra o jogo uma vez e tente de novo.' }
            }

            # 1. baixa a versao mais nova (ou usa a que ja esta baixada e conferida)
            Set-Status 'rodando' "Procurando a versão mais nova do $NomeMotor..." 0
            $rel = $(if ($Dgelo) { $null } else { Get-RelSalvo })
            if (-not $rel) { $rel = Find-Atualizacao }
            $zip = Join-Path $PastaDown $rel.arquivo
            $ok = Join-Path $PastaDown ($rel.arquivo + '.ok')
            if (-not ((Test-Path $zip) -and (Test-Path $ok) -and ((Get-Content $ok -Raw).Trim() -eq "$($rel.tag) $($rel.sha256)"))) { $zip = Save-Zip $rel }
            if ((Get-FileHash $zip -Algorithm SHA256).Hash -ne $rel.sha256) { throw 'o arquivo baixado está diferente do publicado. Tente de novo.' }

            # 2. monta numa pasta temporaria ao lado
            $stage = "$Pasta.instalando"
            if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
            $script:stageNovo = $stage
            New-Item -ItemType Directory -Force (Join-Path $stage 'bin') | Out-Null
            Set-Status 'rodando' 'Extraindo...' 40
            $tmp = Join-Path $stage '_tmp_'
            Expand-Pacote $zip $tmp
            $exe = Get-ChildItem $tmp -Recurse -File -Filter $ExeNome | Select-Object -First 1
            if (-not $exe) { throw "o pacote não tem o $ExeNome." }
            $src = $exe.DirectoryName
            if (-not $Darling -and -not (Test-Path (Join-Path $src 'shader-replace'))) { throw 'o zip não tem a pasta shader-replace.' }
            foreach ($item in Get-ChildItem $src) {
                if ($item.Name -in $Docs + 'VERSAO.txt') { Copy-Item $item.FullName $stage -Force; continue }
                $nome = if ($item.Name -eq $ExeNome) { 'larp.exe' } else { $item.Name }
                Copy-Item $item.FullName (Join-Path $stage "bin\$nome") -Recurse -Force
            }
            Remove-Item $tmp -Recurse -Force

            # 3. arquivos do launcher e do CNF (so copias)
            Set-Status 'rodando' 'Copiando a configuração, os controles e os saves...' 55
            Copy-Item (Join-Path $base 'launch.ps1'), (Join-Path $base 'controles-vodka.ps1') (Join-Path $stage 'bin') -Force
            Copy-Item (Join-Path $base 'options.ini') $stage -Force
            $xi = Join-Path $Cnf 'bin\xinput1_4.dll'; if (Test-Path $xi) { Copy-Item $xi (Join-Path $stage 'bin') -Force }
            foreach ($n in 'game-dir.txt', 'controle-f7.ps1', 'atalhos-controle.ini', 'controls.ini', 'controls.example.ini') {
                $p = Join-Path $Cnf $n; if (Test-Path $p) { Copy-Item $p $stage -Force }
            }
            # origem no formato do VODKA (o DarlingLucia copia do VODKA): leva tambem as opcoes e o mapa do teclado
            foreach ($n in 'options.ini', 'bindings.ini', 'bindings.ini.base') { $p = Join-Path $Cnf $n; if (Test-Path $p) { Copy-Item $p $stage -Force } }
            # o ajudante do controle mais novo vem do launcher (no DarlingLucia o painel de FPS e F3)
            $f7 = Join-Path $Raiz 'para-a-pasta-do-CNF\controle-f7.ps1'; if (Test-Path $f7) { Copy-Item $f7 $stage -Force }
            $dadosCnf = Join-Path $Cnf 'data'
            if (Test-Path $dadosCnf) { Copy-Item $dadosCnf (Join-Path $stage 'data') -Recurse -Force } else { New-Item -ItemType Directory (Join-Path $stage 'data') | Out-Null }
            foreach ($n in 'cache', 'logs') { New-Item -ItemType Directory -Force (Join-Path $stage $n) | Out-Null }

            # 4. componentes (DLSS, Direct3D 12, frame gen)
            if ($Dgelo) { Set-Status 'rodando' 'Aproveitando os componentes e os shaders do VODKA (pode levar alguns minutos)...' 70; Copy-DoVodka $stage $Cnf }
            else { Set-Status 'rodando' 'Baixando os componentes (DLSS, Direct3D 12, frame gen)...' 70 }
            $script:Bin = Join-Path $stage 'bin'
            Invoke-Runtimes
            foreach ($f in 'D3D12\D3D12Core.dll', 'dlss\nvngx_dlss.dll', 'streamline\sl.interposer.dll', 'mfg\MFGUnlocker.dll') {
                if (-not (Test-Path (Join-Path $script:Bin $f))) { throw "faltou o componente $f." }
            }
            # (o do DGelo vem no pacote: "v1.0 (VODKA 0.7.3)")
            if (-not $Dgelo) { Set-Content (Join-Path $stage 'VERSAO.txt') $rel.tag -Encoding ASCII }

            # 5. pronto: a pasta temporaria vira a pasta do VODKA
            Set-Status 'rodando' 'Finalizando...' 95
            if (Test-Path $Pasta) { Remove-Item $Pasta -Force }   # so chega aqui vazia
            Rename-Item $stage (Split-Path $Pasta -Leaf)
            $script:stageNovo = $null
            $script:Bin = Join-Path $Pasta 'bin'
            # placa de video dedicada para o larp.exe do VODKA (igual ao CNF)
            try {
                $rk = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
                if (-not (Test-Path $rk)) { New-Item $rk -Force | Out-Null }
                Set-ItemProperty $rk -Name (Join-Path $Pasta 'bin\larp.exe') -Value 'GpuPreference=2;'
            } catch {}
            # gera o bindings.ini (teclado) a partir do controls.ini do CNF
            # (se ja veio um bindings.ini da origem, ele fica: pode ter ajustes feitos a mao)
            if (-not (Test-Path (Join-Path $Pasta 'bindings.ini'))) { try { & (Join-Path $Pasta 'bin\controles-vodka.ps1') -Pasta $Pasta -Forcar *>&1 | Out-Null } catch {} }
            Remove-Item $zip, "$zip.ok" -Force -ErrorAction SilentlyContinue
            try { Write-Json (Get-InfoCompleta $rel) $InfoFile } catch {}
            Set-Status 'ok' "$NomeMotor $($rel.tag) instalado! Ele usa a mesma pasta do jogo e já tem os seus saves, gráficos e controles." 100
        }

        'ApagarAntigas' {
            if (Get-Process larp -ErrorAction SilentlyContinue) { throw 'o jogo está aberto. Feche o jogo antes.' }
            $antigas = Get-Antigas
            if (-not $antigas.Count) { Set-Status 'ok' "Não há versões antigas do $NomeMotor para apagar."; break }
            $antes = (Get-PSDrive ($Pasta.Substring(0, 1))).Free
            foreach ($a in $antigas) { Set-Status 'rodando' "Apagando o backup $($a.Name)..."; Remove-Item $a.FullName -Recurse -Force }
            $liberou = ((Get-PSDrive ($Pasta.Substring(0, 1))).Free - $antes) / 1MB
            try { $rs = Get-RelSalvo; if ($rs) { Write-Json (Get-InfoCompleta $rs) $InfoFile } } catch {}
            Set-Status 'ok' ("Backups antigos do $NomeMotor apagados ({0}). Liberou {1:N0} MB." -f (($antigas | ForEach-Object { $_.Name }) -join ', '), $liberou) 100
        }
    }
} catch {
    $msg = $_.Exception.Message
    if ($script:stageNovo -and (Test-Path $script:stageNovo)) { Remove-Item $script:stageNovo -Recurse -Force -ErrorAction SilentlyContinue; $msg = $msg.TrimEnd('.', ' ') + '. Nada foi instalado.' }
    if ($script:backupFeito) {
        # algo falhou no meio da troca: volta a versao anterior
        try {
            $b = $script:backupFeito
            foreach ($n in $b.itens) {
                $dest = Join-Path $Bin $n; $orig = Join-Path $b.pasta "bin\$n"
                if (Test-Path $orig) { if (Test-Path $dest) { Remove-Item $dest -Recurse -Force }; Copy-Item $orig $dest -Recurse -Force }
            }
            foreach ($n in $Docs + 'VERSAO.txt') { $o = Join-Path $b.pasta $n; if (Test-Path $o) { Copy-Item $o $Pasta -Force } }
            Remove-Item $b.tmp -Recurse -Force -ErrorAction SilentlyContinue
            $msg = $msg.TrimEnd('.', ' ') + '. A versão anterior foi restaurada.'
        } catch { $msg += ' ATENÇÃO: não consegui restaurar sozinho; o backup está em ' + $script:backupFeito.pasta }
    }
    Set-Status 'erro' ('Não deu certo: ' + $msg)
    exit 1
}
