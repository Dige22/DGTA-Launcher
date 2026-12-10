# Saves do DGTA Launcher (CNF e VODKA): le o save atual (missao e hora, do cabecalho que o jogo grava) e mantem uma
# biblioteca de saves guardados, como o "Auto Save" do Americas Launcher, mas so com os saves do proprio usuario.
#
# Um save guardado e um zip da pasta data\7952987A\saves inteira, com a pasta "saves/" no topo (o mesmo formato dos
# zips do Americas Launcher, entao os zips dele tambem podem ser importados), e um .json ao lado com missao e data.
# Instalar SEMPRE guarda antes o save que estava no motor (nada se perde) e so troca a pasta depois de conferir tudo.
#
# O conteudo do save e criptografado pelo jogo: a porcentagem de zeramento nao pode ser lida. O cabecalho ("1" de cada
# slot SARC*) tem o titulo do save (a missao) em UTF-16 no byte 0x24 e a hora (Unix, int64) no byte 0x10.
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem

function Get-PastaSaves([string]$motorDir) { Join-Path $motorDir 'data\7952987A\saves' }

function Read-CabecalhoSave([byte[]]$h, [string]$slot) {
    if (-not $h -or $h.Length -lt 0x60) { return $null }
    $titulo = ''
    try { $titulo = [Text.Encoding]::Unicode.GetString($h, 0x24, [math]::Min(0x100, $h.Length - 0x24)).Split([char]0)[0].Trim() } catch {}
    $quando = $null
    try { $t = [BitConverter]::ToInt64($h, 0x10); if ($t -gt 1500000000 -and $t -lt 4000000000) { $quando = [DateTimeOffset]::FromUnixTimeSeconds($t).LocalDateTime } } catch {}
    if (-not $titulo) { return $null }
    $auto = $titulo -match '^\(([^)]*autom[^)]*)\)\s*'
    $missao = ($titulo -replace '^\([^)]*\)\s*', '').Trim()
    [pscustomobject]@{ Missao = $missao; Auto = [bool]$auto; Quando = $quando; Slot = $slot; Titulo = $titulo }
}

function Get-SlotsSave([string]$savesDir) {
    # Todos os slots de uma pasta saves (o mais recente primeiro)
    if (-not (Test-Path $savesDir)) { return @() }
    $lista = foreach ($f in Get-ChildItem $savesDir -Recurse -File -Filter '1' -ErrorAction SilentlyContinue) {
        $slot = $f.Directory.Parent.Name
        if ($slot -notlike 'SARC*') { continue }
        try { Read-CabecalhoSave ([IO.File]::ReadAllBytes($f.FullName)) ($slot -replace '~.*$', '') } catch {}
    }
    @($lista | Where-Object { $_ } | Sort-Object { if ($_.Quando) { $_.Quando } else { [datetime]::MinValue } } -Descending)
}
function Get-SlotsZip([string]$zip) {
    $z = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
        $lista = foreach ($e in $z.Entries) {
            if ($e.FullName -notmatch '(^|/)(SARC[^/~]*)[^/]*/v[^/]+/1$') { continue }
            $slot = $matches[2]
            $ms = New-Object IO.MemoryStream; $st = $e.Open(); try { $st.CopyTo($ms) } finally { $st.Close() }
            Read-CabecalhoSave $ms.ToArray() $slot
        }
    } finally { $z.Dispose() }
    @($lista | Where-Object { $_ } | Sort-Object { if ($_.Quando) { $_.Quando } else { [datetime]::MinValue } } -Descending)
}
function Get-SaveAtual([string]$motorDir) { $s = @(Get-SlotsSave (Get-PastaSaves $motorDir)); if ($s.Count) { $s[0] } else { $null } }

function Format-Save($info) {
    # "Construindo uma vida · hoje às 13:04 (automático)"
    if (-not $info) { return '' }
    $q = ''
    if ($info.Quando) {
        $d = ((Get-Date).Date - $info.Quando.Date).Days
        $q = if ($d -eq 0) { 'hoje às ' + $info.Quando.ToString('HH:mm') } elseif ($d -eq 1) { 'ontem às ' + $info.Quando.ToString('HH:mm') } else { $info.Quando.ToString('dd/MM HH:mm') }
    }
    ($info.Missao + $(if ($q) { '  ·  ' + $q } else { '' }) + $(if ($info.Auto) { ' (automático)' } else { '' }))
}

# ---------- biblioteca ----------
function ConvertTo-NomeArquivo([string]$n) {
    $n = ($n -replace '[\\/:*?"<>|]', '-' -replace '\s+', ' ').Trim().TrimEnd('.')
    if ($n.Length -gt 110) { $n = $n.Substring(0, 110).Trim() }
    if (-not $n) { $n = 'save' }
    $n
}
function ConvertTo-ListaSlots($sl) {
    @($sl | ForEach-Object { [ordered]@{ slot = $_.Slot; missao = $_.Missao; auto = [bool]$_.Auto; quando = $(if ($_.Quando) { $_.Quando.ToString('s') } else { '' }) } })
}
function Get-AssinaturaPasta([string]$saves) {
    # Igual para duas pastas com os mesmos arquivos (para nao guardar o mesmo save duas vezes)
    $sha = [Security.Cryptography.SHA256]::Create()
    $l = foreach ($a in (Get-ChildItem $saves -Recurse -File -ErrorAction SilentlyContinue | Sort-Object FullName)) {
        $a.FullName.Substring($saves.Length).TrimStart('\').Replace('\', '/').ToLower() + '|' + (Get-FileHash $a.FullName -Algorithm SHA256).Hash
    }
    [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($l -join "`n")))).Replace('-', '')
}
function Get-AssinaturaZip([string]$zip) {
    $sha = [Security.Cryptography.SHA256]::Create()
    $z = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
        $l = foreach ($e in ($z.Entries | Where-Object { $_.Name } | Sort-Object FullName)) {
            $rel = $e.FullName.Replace('\', '/'); if ($rel -match '(^|/)saves/(.+)$') { $rel = $matches[2] }
            $st = $e.Open(); try { $h = [BitConverter]::ToString($sha.ComputeHash($st)).Replace('-', '') } finally { $st.Close() }
            $rel.ToLower() + '|' + $h
        }
    } finally { $z.Dispose() }
    [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($l -join "`n")))).Replace('-', '')
}
function Get-SavesGuardados([string]$lib) {
    if (-not (Test-Path $lib)) { return @() }
    $lista = foreach ($z in Get-ChildItem $lib -File -Filter '*.zip') {
        $meta = $null; $j = [IO.Path]::ChangeExtension($z.FullName, '.json')
        if (Test-Path $j) { try { $meta = Get-Content $j -Raw -Encoding UTF8 | ConvertFrom-Json } catch {} }
        if (-not $meta -or -not ($meta.PSObject.Properties.Name -contains 'lista')) {
            # zip sem .json (importado, do Americas Launcher) ou .json antigo: le os cabecalhos de todos os slots uma vez e guarda
            $sl = @(); try { $sl = @(Get-SlotsZip $z.FullName) } catch {}
            $m = [ordered]@{
                missao = $(if ($sl.Count) { $sl[0].Missao } else { '' }); quando_save = $(if ($sl.Count -and $sl[0].Quando) { $sl[0].Quando.ToString('s') } else { '' })
                auto = $(if ($sl.Count) { $sl[0].Auto } else { $false }); slots = $sl.Count
                origem = $(if ($meta -and $meta.origem) { $meta.origem } else { 'importado' })
                guardado = $(if ($meta -and $meta.guardado) { $meta.guardado } else { $z.LastWriteTime.ToString('s') })
                automatico = $(if ($meta) { [bool]$meta.automatico } else { $false })
                lista = (ConvertTo-ListaSlots $sl)
                assinatura = $(try { Get-AssinaturaZip $z.FullName } catch { '' })
            }
            try { [IO.File]::WriteAllText($j, ($m | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding $false)) } catch {}
            $meta = Get-Content $j -Raw -Encoding UTF8 | ConvertFrom-Json
        }
        [pscustomobject]@{ Nome = $z.BaseName; Zip = $z.FullName; Meta = $meta; Guardado = $(try { [datetime]$meta.guardado } catch { $z.LastWriteTime }) }
    }
    @($lista | Sort-Object Guardado -Descending)
}
function Save-PastaGuardada([string]$saves, [string]$lib, [string]$nome, [string]$origem, [switch]$Automatico, [string]$guardado) {
    # Guarda uma pasta saves (a que tem 0009000000000001 dentro) como zip na biblioteca. Devolve o caminho do zip.
    $arquivos = @(Get-ChildItem $saves -Recurse -File -ErrorAction SilentlyContinue)
    if (-not $arquivos.Count) { throw "não há save no $origem para guardar." }
    New-Item -ItemType Directory -Force $lib | Out-Null
    $base = ConvertTo-NomeArquivo $nome
    $zip = Join-Path $lib "$base.zip"; $n = 2
    while (Test-Path $zip) { $zip = Join-Path $lib "$base ($n).zip"; $n++ }
    $tmp = "$zip.tmp"; if (Test-Path $tmp) { Remove-Item $tmp -Force }
    $z = [IO.Compression.ZipFile]::Open($tmp, 'Create')
    try {
        foreach ($f in $arquivos) {
            $rel = $f.FullName.Substring($saves.Length).TrimStart('\').Replace('\', '/')
            [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($z, $f.FullName, 'saves/' + $rel, 'Optimal')
        }
    } finally { $z.Dispose() }
    Move-Item $tmp $zip
    $sl = @(Get-SlotsSave $saves)
    $meta = [ordered]@{
        missao = $(if ($sl.Count) { $sl[0].Missao } else { '' }); quando_save = $(if ($sl.Count -and $sl[0].Quando) { $sl[0].Quando.ToString('s') } else { '' })
        auto = $(if ($sl.Count) { $sl[0].Auto } else { $false }); slots = $sl.Count; origem = $origem
        guardado = $(if ($guardado) { $guardado } else { (Get-Date).ToString('s') }); automatico = [bool]$Automatico
        lista = (ConvertTo-ListaSlots $sl); assinatura = (Get-AssinaturaPasta $saves)
    }
    [IO.File]::WriteAllText([IO.Path]::ChangeExtension($zip, '.json'), ($meta | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding $false))
    $zip
}
function Save-SaveGuardado([string]$motorDir, [string]$lib, [string]$nome, [string]$origem, [switch]$Automatico) {
    Save-PastaGuardada (Get-PastaSaves $motorDir) $lib $nome $origem -Automatico:$Automatico
}
function Find-SavesNoPC([string[]]$raizes, [string[]]$ignorar) {
    # Pastas de save espalhadas pelo PC (backups antigos, outros emuladores...). Devolve a pasta "saves" de cada uma.
    $vistos = @{}
    foreach ($r in $raizes) {
        if (-not (Test-Path $r)) { continue }
        foreach ($d in Get-ChildItem $r -Recurse -Directory -Filter '0009000000000001' -Depth 8 -ErrorAction SilentlyContinue) {
            $s = $d.Parent.FullName
            if ($s -match '\\saves\.(novo|antigo)-' -or $s -like '*\SAVES-BACKUP\*') { continue }
            if ($ignorar | Where-Object { $s.TrimEnd('\') -ieq $_.TrimEnd('\') }) { continue }
            if (-not $vistos.ContainsKey($s.ToLower()) -and @(Get-SlotsSave $s).Count) { $vistos[$s.ToLower()] = $s }
        }
    }
    @($vistos.Values)
}
function Import-SavesDoPC([string]$lib, [string[]]$raizes, [string[]]$ignorar) {
    # Traz para a biblioteca as pastas de save encontradas que ainda nao estao nela (compara o conteudo). Devolve os zips novos.
    $ja = @{}; foreach ($g in Get-SavesGuardados $lib) { if ($g.Meta.assinatura) { $ja[$g.Meta.assinatura] = 1 } }
    $novos = foreach ($s in Find-SavesNoPC $raizes $ignorar) {
        $as = Get-AssinaturaPasta $s; if ($ja.ContainsKey($as)) { continue }; $ja[$as] = 1
        $sl = @(Get-SlotsSave $s)
        # nome de onde veio, ex.: "Backup Darner-ReVIctory-2026-12-07 darner", "CNF-Larp-v1.2.4", "Área de Trabalho"
        $antigo = $s -match '\\saves\.old$'
        $base = $s -replace '\\saves(\.old)?$', '' -replace '\\7952987A$', '' -replace '\\data$', '' -replace '-data$', ''
        $partes = @($base -split '\\' | Select-Object -Last 2)
        if ($partes[0] -match '^(Documents|Documentos|Downloads|Desktop|Jogos|Área de Trabalho|OneDrive|dyogo)$') { $partes = @($partes[-1]) }
        $de = ($partes -join ' ') -replace 'Backup-Saves-', 'Backup ' -replace '^Default ', 'backup '
        if ($antigo) { $de += ' (antigo)' }
        $quando = $sl[0].Quando
        Save-PastaGuardada $s $lib ("$($sl[0].Missao) - $de" + $(if ($quando) { ' - ' + $quando.ToString('dd-MM HH\hmm') } else { '' })) $de -guardado $(if ($quando) { $quando.ToString('s') } else { '' })
    }
    @($novos)
}function Get-NomeSugerido([string]$motorDir, [string]$origem) {
    $a = Get-SaveAtual $motorDir
    ($(if ($a) { $a.Missao } else { 'Save' }) + " - $origem - " + (Get-Date).ToString('dd-MM HH\hmm'))
}
function Import-SaveZip([string]$arquivo, [string]$lib) {
    # Traz um zip de fora (ex.: do Americas Launcher) para a biblioteca, conferindo que e um save.
    $sl = @(Get-SlotsZip $arquivo)
    if (-not $sl.Count) { throw 'esse zip não tem um save do jogo (nenhum slot SARC encontrado).' }
    New-Item -ItemType Directory -Force $lib | Out-Null
    $base = ConvertTo-NomeArquivo ([IO.Path]::GetFileNameWithoutExtension($arquivo))
    $zip = Join-Path $lib "$base.zip"; $n = 2
    while (Test-Path $zip) { $zip = Join-Path $lib "$base ($n).zip"; $n++ }
    Copy-Item $arquivo $zip
    [void](Get-SavesGuardados $lib)   # cria o .json
    $zip
}
function Backup-SavesPasta([string]$motorDir, [string]$raizBackup, [string]$nome, [int]$manter = 30) {
    # Copia simples (sem zip) da pasta saves para <raiz>\<nome>\<data_hora>\saves, para recuperar a mao se precisar.
    # So copia quando mudou algo desde o ultimo backup; guarda os $manter mais novos de cada motor.
    $saves = Get-PastaSaves $motorDir
    $arqs = @(Get-ChildItem $saves -Recurse -File -ErrorAction SilentlyContinue)
    if (-not $arqs.Count) { return $null }
    $assin = (($arqs | Sort-Object FullName | ForEach-Object { $_.FullName.Substring($saves.Length) + '|' + $_.Length + '|' + $_.LastWriteTimeUtc.Ticks }) -join "`n")
    $pastaMotor = Join-Path $raizBackup $nome
    New-Item -ItemType Directory -Force $pastaMotor | Out-Null
    $ultimo = Get-ChildItem $pastaMotor -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 1
    if ($ultimo) { $a = Join-Path $ultimo.FullName 'assinatura.txt'; if ((Test-Path $a) -and ((Get-Content $a -Raw) -eq $assin)) { return $null } }
    $dest = Join-Path $pastaMotor (Get-Date -Format 'yyyy-MM-dd_HH-mm-ss')
    $tmp = "$dest.copiando"
    Copy-Item $saves (Join-Path $tmp 'saves') -Recurse
    [IO.File]::WriteAllText((Join-Path $tmp 'assinatura.txt'), $assin)
    $a0 = @(Get-SlotsSave (Join-Path $tmp 'saves')) | Select-Object -First 1
    if ($a0) { [IO.File]::WriteAllText((Join-Path $tmp 'LEIA-ME.txt'), ("Save do $nome copiado em $(Get-Date -Format 'dd/MM/yyyy HH:mm').`r`nMissão: $($a0.Missao)`r`nPara recuperar: feche o jogo e copie a pasta 'saves' daqui para $(Split-Path $saves -Parent) (ou use Saves > Importar no launcher)."), (New-Object Text.UTF8Encoding $true)) }
    Rename-Item $tmp (Split-Path $dest -Leaf)
    foreach ($v in (Get-ChildItem $pastaMotor -Directory | Where-Object { $_.Name -notlike '*.copiando' } | Sort-Object Name -Descending | Select-Object -Skip $manter)) { Remove-Item $v.FullName -Recurse -Force -ErrorAction SilentlyContinue }
    $dest
}
function Remove-AutomaticosVelhos([string]$lib, [int]$manter = 10) {
    # So os backups automaticos (antes de instalar/sincronizar) saem, os mais velhos primeiro. Os guardados por voce ficam.
    $auto = @(Get-SavesGuardados $lib | Where-Object { $_.Meta.automatico } | Sort-Object Guardado -Descending)
    foreach ($s in ($auto | Select-Object -Skip $manter)) {
        Remove-Item $s.Zip -Force -ErrorAction SilentlyContinue
        Remove-Item ([IO.Path]::ChangeExtension($s.Zip, '.json')) -Force -ErrorAction SilentlyContinue
    }
}
function Sync-SaveEntreMotores([string]$destDir, [string]$srcDir, [string]$lib, [string]$nomeDest, [string]$nomeSrc) {
    # Ao abrir o jogo no motor $destDir: se o outro motor ($srcDir) tem um save mais novo, guarda o atual na
    # biblioteca (automatico) e traz o do outro. Devolve $null (nada a fazer) ou um objeto com o que foi feito.
    if (Get-Process larp -ErrorAction SilentlyContinue) { return $null }
    $src = Get-PastaSaves $srcDir; $dest = Get-PastaSaves $destDir
    $aSrc = @(Get-SlotsSave $src); if (-not $aSrc.Count -or -not $aSrc[0].Quando) { return $null }
    $aDest = @(Get-SlotsSave $dest)
    if ($aDest.Count -and $aDest[0].Quando -and $aDest[0].Quando -ge $aSrc[0].Quando) { return $null }   # o daqui ja e o mais novo (ou igual)
    $pai = Split-Path $dest -Parent
    if (-not (Test-Path $pai)) { New-Item -ItemType Directory -Force $pai | Out-Null }

    # 1. guarda o save daqui
    $bk = ''
    if (@(Get-ChildItem $dest -Recurse -File -ErrorAction SilentlyContinue).Count) {
        $bk = Save-SaveGuardado $destDir $lib ('Automático - antes de sincronizar - ' + (Get-NomeSugerido $destDir $nomeDest)) $nomeDest -Automatico
    }
    # 2. copia o do outro para uma pasta temporaria e confere
    $tmp = Join-Path $pai ('saves.novo-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
    Copy-Item $src $tmp -Recurse
    if (-not @(Get-SlotsSave $tmp).Count) { Remove-Item $tmp -Recurse -Force; throw 'a cópia do save não ficou certa. Nada foi trocado.' }
    # 3. troca
    $velho = $null
    if (Test-Path $dest) { $velho = Join-Path $pai ('saves.antigo-' + [guid]::NewGuid().ToString('N').Substring(0, 6)); Rename-Item $dest (Split-Path $velho -Leaf) }
    try { Rename-Item $tmp 'saves' }
    catch { if ($velho) { Rename-Item $velho 'saves' }; Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue; throw }
    if ($velho) { Remove-Item $velho -Recurse -Force -ErrorAction SilentlyContinue }
    try { Remove-AutomaticosVelhos $lib } catch {}
    [pscustomobject]@{ Missao = $aSrc[0].Missao; Quando = $aSrc[0].Quando; De = $nomeSrc; Backup = $bk }
}
function Get-NomeEspaco([string]$slot) {
    # SARC0000..SARC0004 = espacos 1 a 5 do menu do jogo; SARC0015 = salvamento automatico
    if ($slot -match '^SARC00(\d\d)$') { $n = [int]$matches[1]; if ($n -eq 15) { 'automático' } else { 'espaço ' + ($n + 1) } } else { $slot }
}
function Install-SlotGuardado([string]$zip, [string]$slot, [string]$motorDir, [string]$lib, [string]$origem) {
    # Instala UM save (um slot SARC) de uma copia guardada no motor, no mesmo espaco. Os outros espacos nao mudam.
    # Antes guarda todos os saves do motor na biblioteca (automatico). Devolve o caminho desse backup (ou '').
    if (Get-Process larp -ErrorAction SilentlyContinue) { throw 'o jogo está aberto. Feche o jogo antes.' }
    $saves = Get-PastaSaves $motorDir
    if (-not (Test-Path (Split-Path $saves -Parent))) { throw "a pasta de dados do $origem não existe. Abra o jogo uma vez antes." }
    $z = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
        # entradas do slot: [saves/]0009000000000001/<uuid>/SARC0002~hash/v2/<arquivo>
        $ents = @($z.Entries | Where-Object { $_.Name -and $_.FullName.Replace('\', '/') -match "(^|/)(0009000000000001/[^/]+)/($slot~[^/]+)/(v[^/]+/[^/]+)$" })
        if (-not $ents.Count) { throw "esse save ($slot) não está nessa cópia." }
        [void]($ents[0].FullName.Replace('\', '/') -match "(^|/)(0009000000000001/[^/]+)/($slot~[^/]+)/")
        $uuidRel = $matches[2]; $pastaSlot = $matches[3]
        $uuidDir = Join-Path $saves ($uuidRel.Replace('/', '\'))

        # 1. guarda os saves atuais do motor
        $bk = ''
        if (@(Get-ChildItem $saves -Recurse -File -ErrorAction SilentlyContinue).Count) {
            $bk = Save-SaveGuardado $motorDir $lib ('Automático - antes de instalar - ' + (Get-NomeSugerido $motorDir $origem)) $origem -Automatico
        }
        # 2. extrai o slot numa pasta temporaria ao lado e confere
        New-Item -ItemType Directory -Force $uuidDir | Out-Null
        $tmp = Join-Path $uuidDir ("$pastaSlot.novo-" + [guid]::NewGuid().ToString('N').Substring(0, 6))
        try {
            foreach ($e in $ents) {
                [void]($e.FullName.Replace('\', '/') -match "/$([regex]::Escape($pastaSlot))/(v[^/]+/[^/]+)$")
                $dest = Join-Path $tmp ($matches[1].Replace('/', '\'))
                New-Item -ItemType Directory -Force (Split-Path $dest -Parent) | Out-Null
                [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $dest, $true)
            }
            $h = Get-ChildItem $tmp -Recurse -File -Filter '1' | Select-Object -First 1
            if (-not $h -or -not (Read-CabecalhoSave ([IO.File]::ReadAllBytes($h.FullName)) $slot)) { throw 'o save extraído não ficou certo. Nada foi trocado.' }
        } catch { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue; throw }
    } finally { $z.Dispose() }
    # 3. troca so esse espaco: o que estava nele vira .antigo, o novo entra, o antigo sai (ja guardado no passo 1)
    $velhos = @(Get-ChildItem $uuidDir -Directory -Filter "$slot~*" | Where-Object { $_.Name -notmatch '\.(novo|antigo)-' })
    $renomeados = @()
    try {
        foreach ($v in $velhos) { $nv = $v.Name + '.antigo-' + [guid]::NewGuid().ToString('N').Substring(0, 6); Rename-Item $v.FullName $nv; $renomeados += (Join-Path $uuidDir $nv) }
        Rename-Item $tmp $pastaSlot
    } catch {
        foreach ($r in $renomeados) { Rename-Item $r (($r | Split-Path -Leaf) -replace '\.antigo-.*$', '') -ErrorAction SilentlyContinue }
        Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue; throw
    }
    foreach ($r in $renomeados) { Remove-Item $r -Recurse -Force -ErrorAction SilentlyContinue }
    try { Remove-AutomaticosVelhos $lib } catch {}
    $bk
}
function Install-SaveGuardado([string]$zip, [string]$motorDir, [string]$lib, [string]$origem) {
    # Troca a pasta saves do motor pelo save guardado. Antes guarda o save atual na biblioteca (automatico).
    # Devolve o nome do backup automatico (ou '').
    if (Get-Process larp -ErrorAction SilentlyContinue) { throw 'o jogo está aberto. Feche o jogo antes.' }
    $sl = @(Get-SlotsZip $zip)
    if (-not $sl.Count) { throw 'esse zip não tem um save do jogo.' }
    $saves = Get-PastaSaves $motorDir
    $pai = Split-Path $saves -Parent
    if (-not (Test-Path $pai)) { throw "a pasta de dados do $origem não existe ($pai). Abra o jogo uma vez antes." }

    # 1. guarda o save atual
    $bk = ''
    if (@(Get-ChildItem $saves -Recurse -File -ErrorAction SilentlyContinue).Count) {
        $bk = Save-SaveGuardado $motorDir $lib ('Automático - antes de instalar - ' + (Get-NomeSugerido $motorDir $origem)) $origem -Automatico
    }
    # 2. extrai numa pasta temporaria ao lado e confere
    $tmp = Join-Path $pai ('saves.novo-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
    New-Item -ItemType Directory $tmp | Out-Null
    $z = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
        $temPrefixo = @($z.Entries | Where-Object { $_.FullName -match '(^|/)saves/' }).Count -gt 0
        foreach ($e in $z.Entries) {
            if (-not $e.Name) { continue }   # pasta
            $rel = $e.FullName.Replace('\', '/')
            if ($temPrefixo) { if ($rel -notmatch '(^|/)saves/(.+)$') { continue }; $rel = $matches[2] }
            if ($rel -match '(^|/)\.\.(/|$)' -or $rel.StartsWith('/')) { continue }   # nada fora da pasta
            $dest = Join-Path $tmp ($rel.Replace('/', '\'))
            New-Item -ItemType Directory -Force (Split-Path $dest -Parent) | Out-Null
            [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $dest, $true)
        }
    } catch { $z.Dispose(); Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue; throw } finally { $z.Dispose() }
    if (-not @(Get-SlotsSave $tmp).Count) { Remove-Item $tmp -Recurse -Force; throw 'o save extraído não ficou certo (sem slots). Nada foi trocado.' }
    # 3. troca: saves -> saves.antigo-*, novo -> saves; so depois apaga o antigo (ja guardado no passo 1)
    $velho = $null
    if (Test-Path $saves) { $velho = Join-Path $pai ('saves.antigo-' + [guid]::NewGuid().ToString('N').Substring(0, 6)); Rename-Item $saves (Split-Path $velho -Leaf) }
    try { Rename-Item $tmp 'saves' }
    catch { if ($velho) { Rename-Item $velho 'saves' }; Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue; throw }
    if ($velho) { Remove-Item $velho -Recurse -Force -ErrorAction SilentlyContinue }
    $bk
}
