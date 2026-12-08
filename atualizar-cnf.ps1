# Atualizador do CNF (Community CNF-Larp, github.com/gamingwithhomie/larp) para o DGTA Launcher.
# Mesmo jeito do Americas Launcher para achar a versao: le as releases do GitHub e pega a primeira que tem
# o zip FULL de Windows NVIDIA (-windows-nvidia-FULL.zip, ou -windows-FULL.zip desde a v1.2.0); AMD e Linux ficam de fora.
# Diferente dele, instala numa pasta NOVA (C:\Jogos\CNF-Larp-vX.Y.Z) e guarda a anterior como backup.
#
#   atualizar-cnf.ps1 -Acao Procurar|Baixar|Instalar|ApagarAntigas|PrimeiraInstalacao -Dados <pasta dados do launcher> [-JogoPasta <pasta do jogo>]
# PrimeiraInstalacao: PC sem CNF nenhum. Usa o zip que veio junto com o launcher (pasta cnf\) ou baixa do GitHub.
# Escreve o andamento em <Dados>\atualizacao-status.json (o launcher le esse arquivo para mostrar o progresso).
param(
    [Parameter(Mandatory)][ValidateSet('Procurar', 'Baixar', 'Instalar', 'ApagarAntigas', 'PrimeiraInstalacao')][string]$Acao,
    [Parameter(Mandatory)][string]$Dados,
    [string]$Jogos = 'C:\Jogos',
    [string]$JogoPasta = '',      # PrimeiraInstalacao: pasta do jogo (a que tem o game_scarlett_master.exe)
    [switch]$Teste      # testes: nao mexe no registro nem no atalho da area de trabalho
)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Api = 'https://api.github.com/repos/larpcity/larp'      # o projeto mudou de gamingwithhomie/larp para larpcity/larp
$Site = 'https://github.com/larpcity/larp'
$Raiz = $PSScriptRoot
$PastaDown = Join-Path $Raiz 'downloads'
$StatusFile = Join-Path $Dados 'atualizacao-status.json'
$InfoFile = Join-Path $Dados 'atualizacao-info.json'
New-Item -ItemType Directory -Force $Dados, $PastaDown | Out-Null

function Write-Json($obj, [string]$arq) {
    $tmp = "$arq.tmp"
    [IO.File]::WriteAllText($tmp, ($obj | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding $false))
    Move-Item $tmp $arq -Force
}
function Set-Status([string]$estado, [string]$msg, [double]$progresso = -1) {
    Write-Json ([ordered]@{ acao = $Acao; estado = $estado; mensagem = $msg; progresso = $progresso; quando = (Get-Date).ToString('s') }) $StatusFile
}
function Get-Versao([string]$s) {
    try { return [version](($s -replace '^(CNF-Larp-)?v', '') -replace '[^0-9.].*$', '') } catch { return $null }
}
function Get-Instaladas {
    @(Get-ChildItem $Jogos -Directory -Filter 'CNF-Larp-v*' -ErrorAction SilentlyContinue |
            Where-Object { Test-Path (Join-Path $_.FullName 'bin\larp.exe') } |
            Where-Object { Get-Versao $_.Name } |
            Sort-Object { Get-Versao $_.Name } -Descending)
}
function Get-Tamanho([string]$p) { [double](Get-ChildItem $p -Recurse -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum }

# ---------- Procurar ----------
function Find-AtualizacaoWeb {
    # Plano B sem a API: /releases/latest redireciona para a tag; a lista de arquivos da tag traz nome e sha256.
    $req = [Net.HttpWebRequest]::Create("$Site/releases/latest"); $req.AllowAutoRedirect = $false; $req.UserAgent = 'DGTA-Launcher'; $req.Timeout = 30000
    $resp = $req.GetResponse(); $loc = [string]$resp.Headers['Location']; $resp.Close()
    if ($loc -notmatch '/releases/tag/([^/?#]+)') { throw 'não consegui ler a versão mais nova no GitHub.' }
    $tag = [Uri]::UnescapeDataString($matches[1])
    $html = (Invoke-WebRequest "$Site/releases/expanded_assets/$tag" -UseBasicParsing -Headers @{ 'User-Agent' = 'DGTA-Launcher' } -TimeoutSec 30).Content
    $nomes = @([regex]::Matches($html, 'href="[^"]*/releases/download/[^"/]+/([^"]+\.zip)"') | ForEach-Object { [Uri]::UnescapeDataString($_.Groups[1].Value) })
    $nome = @($nomes | Where-Object { $_ -like '*-windows-nvidia-FULL.zip' }) + @($nomes | Where-Object { $_ -like '*-windows-FULL.zip' }) | Select-Object -First 1
    if (-not $nome) { throw "a versão $tag não tem o zip FULL para Windows NVIDIA (pode ser só AMD/Linux)." }
    $sha = ''
    $m = [regex]::Match($html, [regex]::Escape($nome) + '[\s\S]{0,3000}?sha256:([0-9a-fA-F]{64})')
    if ($m.Success) { $sha = $m.Groups[1].Value.ToUpper() }
    $url = "$Site/releases/download/$tag/$nome"
    $hr = [Net.HttpWebRequest]::Create($url); $hr.Method = 'HEAD'; $hr.UserAgent = 'DGTA-Launcher'; $hr.Timeout = 30000
    $hresp = $hr.GetResponse(); $tam = [long]$hresp.ContentLength; $hresp.Close()
    return [ordered]@{
        tag = $tag; nome = "LarpCity $tag"; publicado = ''; pagina = "$Site/releases/tag/$tag"
        arquivo = $nome; url = $url; tamanho = $tam; sha256 = $sha; sha256_exe = ''; cache = ''
        notas = '(As notas desta versão não puderam ser lidas agora: o GitHub limitou as consultas. Clique em "Ver no GitHub" para ler.)'
    }
}
function Find-Atualizacao {
    $h = @{ 'User-Agent' = 'DGTA-Launcher'; 'Accept' = 'application/vnd.github+json' }
    try { $rels = Invoke-RestMethod "$Api/releases?per_page=30" -Headers $h -UseBasicParsing -TimeoutSec 30 }
    catch { return Find-AtualizacaoWeb }   # API sem resposta ou no limite de 60 consultas/hora: usa a pagina normal
    foreach ($r in @($rels | ForEach-Object { $_ })) {
        if ($r.draft -or $r.prerelease) { continue }
        $asset = $null
        foreach ($a in $r.assets) { if ($a.name -like '*-windows-nvidia-FULL.zip') { $asset = $a; break } }
        if (-not $asset) { foreach ($a in $r.assets) { if ($a.name -like '*-windows-FULL.zip') { $asset = $a; break } } }
        if (-not $asset) { continue }
        $corpo = [string]$r.body
        # SHA-256 do zip: o "digest" do GitHub, ou a tabela das notas da versao
        $sha = ''
        if ($asset.digest -match '^sha256:([0-9a-fA-F]{64})$') { $sha = $matches[1].ToUpper() }
        elseif ($corpo -match ([regex]::Escape($asset.name) + '[^\r\n]*?([0-9A-Fa-f]{64})')) { $sha = $matches[1].ToUpper() }
        $shaExe = ''
        if ($corpo -match 'Windows NVIDIA[^\r\n]*?larp\.exe`?\s*SHA-256\s*`?([0-9A-Fa-f]{64})') { $shaExe = $matches[1].ToUpper() }
        # Impacto no cache de shaders (se vai recompilar na primeira abertura)
        $cache = ''
        if ($corpo -match '(?i)cache[^\r\n]{0,12}impact[^A-Za-z\r\n]*(?:vs\s*`?[^`\s]+`?\s*)?[:\s*]*(FULL|PARTIAL|NONE)') { $cache = $matches[1].ToUpper() }
        elseif ($corpo -match '(?i)\(Cache:\s*(FULL|PARTIAL|NONE)\)') { $cache = $matches[1].ToUpper() }
        elseif ($corpo -match '(?i)keeps your shader cache and pipelines') { $cache = 'NONE' }
        elseif ($corpo -match '(?i)rebuilds some pipelines') { $cache = 'PARTIAL' }
        $cache = @{ 'FULL' = 'recompila todos os shaders na primeira abertura (pode levar 30 a 60 min)'; 'PARTIAL' = 'recompila parte dos shaders na primeira abertura'; 'NONE' = 'mantém o cache (abre rápido)' }[$cache]
        if (-not $cache) { $cache = '' }
        return [ordered]@{
            tag = [string]$r.tag_name; nome = [string]$r.name; publicado = [string]$r.published_at; pagina = [string]$r.html_url
            arquivo = [string]$asset.name; url = [string]$asset.browser_download_url; tamanho = [long]$asset.size
            sha256 = $sha; sha256_exe = $shaExe; cache = $cache; notas = $corpo
        }
    }
    throw 'nenhuma versão do CNF para Windows NVIDIA encontrada no GitHub.'
}
function Expand-CnfZip([string]$zip) {
    # Extrai para uma pasta temporaria em $Jogos, tirando a pasta de fora do zip (Larp\). Devolve a pasta.
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $tmp = Join-Path $Jogos ('_cnf_tmp_' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $z = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
        $exes = @($z.Entries | Where-Object { ($_.FullName -replace '\\', '/') -match '(^|/)bin/larp\.exe$' })
        if ($exes.Count -ne 1) { throw 'o zip não tem exatamente um bin\larp.exe.' }
        $prefixo = ($exes[0].FullName -replace '\\', '/') -replace 'bin/larp\.exe$', ''
        $base = [IO.Path]::GetFullPath($tmp) + '\'
        foreach ($e in $z.Entries) {
            $nome = ($e.FullName -replace '\\', '/')
            if (-not $nome.StartsWith($prefixo, [StringComparison]::OrdinalIgnoreCase)) { continue }
            $rel = $nome.Substring($prefixo.Length)
            if (-not $rel) { continue }
            $alvo = [IO.Path]::GetFullPath((Join-Path $tmp ($rel -replace '/', '\')))
            if (-not $alvo.StartsWith($base, [StringComparison]::OrdinalIgnoreCase)) { throw "caminho perigoso no zip: $($e.FullName)" }
            if ($nome.EndsWith('/')) { New-Item -ItemType Directory -Force $alvo | Out-Null; continue }
            New-Item -ItemType Directory -Force (Split-Path $alvo) | Out-Null
            [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $alvo, $true)
        }
    } finally { $z.Dispose() }
    return $tmp
}
function Save-CnfZip($rel) {
    # Baixa o zip da versao com progresso e confere o SHA-256. Devolve o caminho.
    $zip = Join-Path $PastaDown $rel.arquivo
    $parte = "$zip.parte"
    # baixa com progresso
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
                Set-Status 'rodando' ("Baixando {0}: {1:N0} de {2:N0} MB" -f $rel.tag, ($feito / 1MB), ($total / 1MB)) ([math]::Round(100.0 * $feito / $total, 1))
            }
        }
    } finally { $out.Close(); $in.Close(); $resp.Close() }
    if ((Get-Item $parte).Length -ne $rel.tamanho) { Remove-Item $parte -Force; throw 'o download veio incompleto. Tente de novo.' }
    if ($rel.sha256) {
        Set-Status 'rodando' 'Conferindo o arquivo baixado...' 100
        $h = (Get-FileHash $parte -Algorithm SHA256).Hash
        if ($h -ne $rel.sha256) { Remove-Item $parte -Force; throw 'o arquivo baixado não bate com o código publicado no GitHub (pode estar corrompido). Tente de novo.' }
    }
    Move-Item $parte $zip -Force
    if ($rel.sha256) { Set-Content (Join-Path $PastaDown ($rel.arquivo + '.ok')) $rel.sha256 }
    return $zip
}
function Get-RelSalvo {
    # A ultima busca salva (evita consultar o GitHub de novo a cada passo).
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
    $inst = Get-Instaladas
    $atual = if ($inst) { $inst[0] } else { $null }
    $vAtual = if ($atual) { Get-Versao $atual.Name } else { $null }
    $vNova = Get-Versao $rel.tag
    $zip = Join-Path $PastaDown $rel.arquivo
    $baixado = $false
    if ((Test-Path $zip) -and (Get-Item $zip).Length -eq $rel.tamanho) {
        $baixado = $true
        $ok = Join-Path $PastaDown ($rel.arquivo + '.ok')
        if ($rel.sha256 -and -not ((Test-Path $ok) -and ((Get-Content $ok -Raw).Trim() -eq $rel.sha256))) { $baixado = $false }
    }
    $info = [ordered]@{
        instalada = $(if ($atual) { 'v' + $vAtual } else { '' }); pasta_instalada = $(if ($atual) { $atual.FullName } else { '' })
        nova = $rel.tag; tem_nova = [bool]($vNova -and (-not $vAtual -or $vNova -gt $vAtual)); baixado = $baixado; zip = $zip
        antigas = @($inst | Select-Object -Skip 1 | ForEach-Object { $_.Name }); verificado = (Get-Date).ToString('s')
    }
    foreach ($k in $rel.Keys) { $info[$k] = $rel[$k] }
    return $info
}

try {
    switch ($Acao) {
        'Procurar' {
            Set-Status 'rodando' 'Procurando atualização no GitHub...'
            $info = Get-InfoCompleta (Find-Atualizacao)
            Write-Json $info $InfoFile
            Set-Status 'ok' $(if ($info.tem_nova) { "Nova versão disponível: $($info.nova)." } else { "Você já está na versão mais nova ($($info.instalada))." })
        }

        'Baixar' {
            Set-Status 'rodando' 'Preparando o download...' 0
            $rel = Get-RelSalvo
            if (-not $rel) { $rel = Find-Atualizacao }
            $zip = Save-CnfZip $rel
            # downloads antigos saem
            Get-ChildItem $PastaDown -File | Where-Object { $_.Name -ne $rel.arquivo -and $_.Name -ne ($rel.arquivo + '.ok') } | Remove-Item -Force -ErrorAction SilentlyContinue
            Write-Json (Get-InfoCompleta $rel) $InfoFile
            Set-Status 'ok' "$($rel.tag) baixada e conferida. Pronta para instalar."
        }

        'Instalar' {
            if (Get-Process larp -ErrorAction SilentlyContinue) { throw 'o jogo está aberto. Feche o jogo antes de instalar.' }
            Set-Status 'rodando' 'Preparando a instalação...' 0
            if (-not (Test-Path $InfoFile)) { throw 'baixe a atualização primeiro.' }
            $info = Get-Content $InfoFile -Raw -Encoding UTF8 | ConvertFrom-Json
            $zip = Join-Path $PastaDown $info.arquivo
            if (-not (Test-Path $zip)) { throw 'o arquivo baixado não foi encontrado. Baixe de novo.' }
            if ($info.sha256 -and (Get-FileHash $zip -Algorithm SHA256).Hash -ne $info.sha256) { throw 'o arquivo baixado está diferente do publicado. Baixe de novo.' }
            $inst = Get-Instaladas
            if (-not $inst) { throw "nenhuma versão do CNF instalada em $Jogos para copiar saves e configurações." }
            $velha = $inst[0].FullName
            $vNova = Get-Versao $info.tag
            $nova = Join-Path $Jogos ('CNF-Larp-v' + $vNova)
            if (Test-Path $nova) { throw "a pasta $nova já existe (essa versão já está instalada)." }

            # espaco: cache + dados + ~1 GB
            $precisa = (Get-Tamanho (Join-Path $velha 'cache')) + (Get-Tamanho (Join-Path $velha 'data')) + 1GB
            $livre = (Get-PSDrive ($Jogos.Substring(0, 1))).Free
            if ($livre -lt $precisa) { throw ("pouco espaço no disco: precisa de {0:N1} GB e tem {1:N1} GB livres. Apague as versões antigas primeiro." -f ($precisa / 1GB), ($livre / 1GB)) }

            # 1. extrai (tirando a pasta de fora, como o Americas Launcher) e confere o larp.exe
            Set-Status 'rodando' 'Extraindo a versão nova...' 5
            $tmp = Expand-CnfZip $zip
            if ($info.sha256_exe -and (Get-FileHash (Join-Path $tmp 'bin\larp.exe') -Algorithm SHA256).Hash -ne $info.sha256_exe) {
                Remove-Item $tmp -Recurse -Force; throw 'o larp.exe extraído não bate com o código publicado.'
            }
            Move-Item $tmp $nova
            $script:novaParcial = $nova   # se der erro daqui em diante, a pasta incompleta e apagada

            # 2. saves, configuracoes e ajudantes da versao anterior
            Set-Status 'rodando' 'Copiando saves e configurações...' 15
            & robocopy (Join-Path $velha 'data') (Join-Path $nova 'data') /E /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
            if ($LASTEXITCODE -ge 8) { throw 'falha ao copiar os saves (data).' }
            foreach ($f in 'game-dir.txt', 'series-s-nvidia.cmd', 'controle-f7.ps1', 'atalhos-controle.ini', 'controls.ini', 'bin\xinput1_4.dll') {
                $o = Join-Path $velha $f; if (Test-Path $o) { Copy-Item $o (Join-Path $nova $f) -Force }
            }

            # 3. options.ini: mesmos valores de antes (FPS, memoria de texturas)
            $optV = Join-Path $velha 'options.ini'; $optN = Join-Path $nova 'options.ini'
            if ((Test-Path $optV) -and (Test-Path $optN)) {
                $vals = @{}
                foreach ($l in Get-Content $optV) { if ($l -match '^\s*([a-z_]+)\s*=\s*(\S+)') { $vals[$matches[1]] = $matches[2] } }
                $novas = foreach ($l in Get-Content $optN) {
                    if ($l -match '^\s*([a-z_]+)\s*=' -and $vals.ContainsKey($matches[1])) { "$($matches[1]) = $($vals[$matches[1]])" } else { $l }
                }
                [IO.File]::WriteAllLines($optN, [string[]]$novas, (New-Object Text.UTF8Encoding $false))
            }

            # 4. launch.ps1: os ajustes locais (linhas $env:LARP_ depois da limpeza) passam para a versao nova
            $lpV = Join-Path $velha 'bin\launch.ps1'; $lpN = Join-Path $nova 'bin\launch.ps1'
            $limpeza = 'Get-ChildItem env:LARP_* | ForEach-Object { Remove-Item "env:$($_.Name)" }'
            $aviso = ''
            if ((Test-Path $lpV) -and (Test-Path $lpN)) {
                $ajustes = @(); $depois = $false
                foreach ($l in Get-Content $lpV) {
                    if ($l.Trim() -eq $limpeza) { $depois = $true; continue }
                    if ($depois) { if ($l -match '^\s*(\$env:LARP_|# Ajuste local)') { $ajustes += $l } else { $depois = $false } }
                }
                if ($ajustes.Count) {
                    $t = [IO.File]::ReadAllText($lpN)
                    if ($t.Contains($limpeza)) {
                        Copy-Item $lpN (Join-Path $nova 'bin\launch-original.ps1')
                        $t = $t.Replace($limpeza, $limpeza + "`r`n" + ($ajustes -join "`r`n"))
                        [IO.File]::WriteAllText($lpN, $t, (New-Object Text.UTF8Encoding $true))
                    } else { $aviso = ' Atenção: o launch.ps1 novo mudou e os ajustes de shader não foram reaplicados.' }
                }
            }

            # 5. cache (shaders e pipelines) - a parte demorada
            Set-Status 'rodando' 'Copiando o cache de shaders (pode levar alguns minutos)...' 25
            $cv = Join-Path $velha 'cache'
            if (Test-Path $cv) {
                $tot = [math]::Max([double]1, [double](Get-Tamanho $cv))
                $p = Start-Process robocopy -ArgumentList "`"$cv`" `"$(Join-Path $nova 'cache')`" /E /MT:8 /R:1 /W:1 /NFL /NDL /NJH /NJS /NP" -WindowStyle Hidden -PassThru
                while (-not $p.HasExited) {
                    Start-Sleep -Milliseconds 800
                    $f = Get-Tamanho (Join-Path $nova 'cache')
                    Set-Status 'rodando' ("Copiando o cache de shaders: {0:N1} de {1:N1} GB" -f ($f / 1GB), ($tot / 1GB)) ([math]::Min([double]95, 25 + 70 * $f / $tot))
                }
                if ($p.ExitCode -ge 8) { throw 'falha ao copiar o cache.' }
            }

            # 6. placa NVIDIA (preferencia de GPU do Windows) e atalho da area de trabalho
            Set-Status 'rodando' 'Configurando a placa NVIDIA e o atalho...' 97
            if (-not $Teste) { & reg.exe add 'HKCU\Software\Microsoft\DirectX\UserGpuPreferences' /v (Join-Path $nova 'bin\larp.exe') /t REG_SZ /d 'GpuPreference=2;' /f | Out-Null }
            $lnk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'CNF (Series S).lnk'
            if (-not $Teste -and (Test-Path $lnk)) {
                $ws = New-Object -ComObject WScript.Shell; $s = $ws.CreateShortcut($lnk)
                if (Test-Path (Join-Path $nova 'series-s-nvidia.cmd')) { $s.TargetPath = Join-Path $nova 'series-s-nvidia.cmd'; $s.WorkingDirectory = $nova; $s.Save() }
            }

            # 7. o zip baixado nao e mais necessario
            Remove-Item $zip, (Join-Path $PastaDown ($info.arquivo + '.ok')) -Force -ErrorAction SilentlyContinue
            Write-Json (Get-InfoCompleta (Get-RelSalvo)) $InfoFile
            $msg = "CNF $($info.tag) instalado! A versão anterior ($(Split-Path $velha -Leaf)) ficou guardada como backup."
            if ($info.cache -match 'recompila') { $msg += ' Na primeira abertura ele vai recompilar shaders: deixe no menu até terminar.' }
            $script:novaParcial = $null
            Set-Status 'ok' ($msg + $aviso) 100
        }

        'PrimeiraInstalacao' {
            if (Get-Process larp -ErrorAction SilentlyContinue) { throw 'o jogo está aberto.' }
            if (Get-Instaladas) { throw "já tem um CNF instalado em $Jogos. Use Procurar/Baixar/Instalar para atualizar." }
            $JogoPasta = $JogoPasta.Trim().Trim('"')
            if (-not $JogoPasta -or -not (Test-Path (Join-Path $JogoPasta 'game_scarlett_master.exe'))) { throw 'a pasta escolhida não é a do jogo (precisa ter o game_scarlett_master.exe).' }
            New-Item -ItemType Directory -Force $Jogos | Out-Null

            # 1. o zip: o que veio junto com o launcher (pasta cnf\) ou um ja baixado; senao baixa do GitHub
            Set-Status 'rodando' 'Procurando o zip do CNF...' 0
            $locais = @(Get-ChildItem (Join-Path $Raiz 'cnf'), $PastaDown -Filter 'larp-v*-windows*-FULL.zip' -File -ErrorAction SilentlyContinue |
                    Where-Object { Get-Versao ($_.Name -replace '^larp-', '' -replace '-windows.*$', '') } |
                    Sort-Object { Get-Versao ($_.Name -replace '^larp-', '' -replace '-windows.*$', '') } -Descending)
            $zip = $null; $tag = ''
            foreach ($l in $locais) {
                $shaArq = "$($l.FullName).sha256"
                if (Test-Path $shaArq) {
                    Set-Status 'rodando' "Conferindo $($l.Name)..." 2
                    if ((Get-FileHash $l.FullName -Algorithm SHA256).Hash -ne (Get-Content $shaArq -TotalCount 1).Trim().ToUpper()) { continue }
                }
                $zip = $l.FullName; $tag = 'v' + (Get-Versao ($l.Name -replace '^larp-', '' -replace '-windows.*$', '')); break
            }
            $baixou = $false
            if (-not $zip) {
                Set-Status 'rodando' 'Procurando a versão mais nova no GitHub...' 0
                $rel = Find-Atualizacao
                $zip = Save-CnfZip $rel; $tag = $rel.tag; $baixou = $true
            }

            # 2. extrai numa pasta nova
            $nova = Join-Path $Jogos ('CNF-Larp-' + $tag)
            if (Test-Path $nova) { throw "a pasta $nova já existe." }
            $livre = (Get-PSDrive ($Jogos.Substring(0, 1))).Free
            if ($livre -lt 12GB) { throw ("pouco espaço no disco: deixe pelo menos 12 GB livres (o cache de shaders cresce uns 8 GB). Tem {0:N1} GB." -f ($livre / 1GB)) }
            Set-Status 'rodando' "Extraindo o CNF $tag..." 60
            $tmp = Expand-CnfZip $zip
            Move-Item $tmp $nova
            $script:novaParcial = $nova

            # 3. pasta do jogo, arquivos do DGTA (ajudante do controle, Series S NVIDIA, DLL do R3) e placa NVIDIA
            Set-Status 'rodando' 'Configurando...' 90
            (Resolve-Path $JogoPasta).Path | Set-Content -Encoding utf8 (Join-Path $nova 'game-dir.txt')
            $extras = Join-Path $Raiz 'para-a-pasta-do-CNF'
            if (Test-Path $extras) { Copy-Item (Join-Path $extras '*') $nova -Recurse -Force }
            if (-not $Teste) { & reg.exe add 'HKCU\Software\Microsoft\DirectX\UserGpuPreferences' /v (Join-Path $nova 'bin\larp.exe') /t REG_SZ /d 'GpuPreference=2;' /f | Out-Null }
            # atalho do launcher na area de trabalho (se ainda nao tiver)
            $vbs = Join-Path $Raiz 'Abrir-Launcher.vbs'
            $lnk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'DGTA Launcher.lnk'
            if (-not $Teste -and (Test-Path $vbs) -and -not (Test-Path $lnk)) {
                try {
                    $s = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
                    $s.TargetPath = Join-Path $env:WINDIR 'System32\wscript.exe'; $s.Arguments = '"' + $vbs + '"'; $s.WorkingDirectory = $Raiz
                    if (Test-Path (Join-Path $Raiz 'icone.ico')) { $s.IconLocation = Join-Path $Raiz 'icone.ico' }
                    $s.Save()
                } catch {}
            }
            if ($baixou) { Remove-Item $zip, "$zip.ok" -Force -ErrorAction SilentlyContinue }
            $script:novaParcial = $null
            try { $rs = Get-RelSalvo; if ($rs) { Write-Json (Get-InfoCompleta $rs) $InfoFile } } catch {}
            Set-Status 'ok' "CNF $tag instalado! Na primeira vez que abrir, o jogo compila os shaders (pode levar 30 a 60 minutos no menu): deixe terminar." 100
        }

        'ApagarAntigas' {
            if (Get-Process larp -ErrorAction SilentlyContinue) { throw 'o jogo está aberto. Feche o jogo antes.' }
            $inst = Get-Instaladas
            $antigas = @($inst | Select-Object -Skip 1)
            if (-not $antigas.Count) { Set-Status 'ok' 'Não há versões antigas para apagar.'; break }
            $antes = (Get-PSDrive ($Jogos.Substring(0, 1))).Free
            $i = 0
            foreach ($a in $antigas) {
                $i++
                Set-Status 'rodando' "Apagando $($a.Name)..." ([math]::Round(100.0 * ($i - 1) / $antigas.Count))
                Remove-Item $a.FullName -Recurse -Force
            }
            $liberou = ((Get-PSDrive ($Jogos.Substring(0, 1))).Free - $antes) / 1GB
            try { $rs = Get-RelSalvo; if ($rs) { Write-Json (Get-InfoCompleta $rs) $InfoFile } } catch {}
            Set-Status 'ok' ("Versões antigas apagadas ({0}). Liberou {1:N1} GB." -f (($antigas | ForEach-Object { $_.Name }) -join ', '), $liberou) 100
        }
    }
} catch {
    if ($script:novaParcial -and (Test-Path $script:novaParcial)) { Remove-Item $script:novaParcial -Recurse -Force -ErrorAction SilentlyContinue }
    Set-Status 'erro' ('Não deu certo: ' + $_.Exception.Message)
    exit 1
}
