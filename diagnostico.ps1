# Diagnostico de uma partida do CNF: le o log do jogo e grava um resumo (FPS, travadas, memoria)
# em dados\diagnosticos.jsonl, que o DGTA Launcher mostra no historico.
# Chamado pelo vigia.exe quando o jogo fecha (e pelo launcher, se faltar o da ultima partida).
#
#   diagnostico.ps1 -Jogo C:\Jogos\CNF-Larp-v1.2.3 -Dados <pasta dados> [-Inicio 2026-12-07T17:14:35]
param([Parameter(Mandatory)][string]$Jogo, [Parameter(Mandatory)][string]$Dados, [string]$Inicio = '', [switch]$Mostrar)
$ErrorActionPreference = 'Stop'
$inv = [Globalization.CultureInfo]::InvariantCulture

# O log maior (algumas versoes escrevem tudo em play.log.err).
$cands = @('play.log', 'play.log.err') | ForEach-Object { Join-Path $Jogo "logs\$_" } | Where-Object { Test-Path $_ }
if (-not $cands) { exit 0 }
$log = $cands | Sort-Object { (Get-Item $_).Length } -Descending | Select-Object -First 1
# le mesmo com o jogo ainda segurando o arquivo
$fs = [IO.File]::Open($log, 'Open', 'Read', 'ReadWrite'); $sr = New-Object IO.StreamReader($fs, [Text.Encoding]::UTF8)
$linhas = $sr.ReadToEnd() -split "`r?`n"; $sr.Close()
function ConvertTo-MB([string]$n, [string]$u) { $v = [double]::Parse($n, [Globalization.CultureInfo]::InvariantCulture); if ($u -match '^G') { $v *= 1024 }; [int]$v }

$ansi = [regex]'\x1b\[[0-9;]*m'
$reTempo = [regex]'^(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)'
$reFps = [regex]'([\d.]+) fps, ([\d.]+) ms/frame \(([\d.]+) ms preparing.*?([\d.]+) ms on the GPU.*?(\d+) draws/frame(?:.*?card about (\d+)% busy)?'
$reLongo = [regex]'times between presents.*?longest ([\d.]+)'
# CNF: "the card's own in use 5712 MB of a budget of 7123 MB"; VODKA (com LARP_MEM_LOG=1): "the card's own memory in use ..."
$reVram = [regex]"card's own (?:memory )?in use ([\d.]+) ?(MB|MiB|GB|GiB) of a budget of ([\d.]+) ?(MB|MiB|GB|GiB)"
# VODKA 0.7.6+ e DGelo v1.4+: uma linha "card memory summary" a cada ~15 a 45 s
$reVramNova = [regex]'\bcard_mb=(\d+) budget_mb=(\d+)'
$reBusy = [regex]'card about (\d+)% busy'
$reEspera = [regex]'waited for its pipeline in play ms=(\d+)'
$reBudget = [regex]'pool budget lowered from (\d+) MB to (\d+) MB'
$rePlaca = [regex]'selected high-performance adapter adapter=(.+?) vendor'
$rePlacaNova = [regex]'selected hardware adapter name=(?:"([^"]+)"|(.+?) luid=)'
$reFg = [regex]'options set: .*?frame_generation=([^,;]+)'

$primeiro = $null; $ultimo = $null
$fps = New-Object System.Collections.Generic.List[object]
$longos = New-Object System.Collections.Generic.List[double]
$vram = New-Object System.Collections.Generic.List[int]
$vramLimite = 0
$esperas = New-Object System.Collections.Generic.List[int]
$busySep = New-Object System.Collections.Generic.List[int]   # VODKA: % ocupada numa linha propria
$budget = $null; $placa = ''; $fg = ''; $memPc = $false; $fimNormal = $false

foreach ($bruta in $linhas) {
    $l = $ansi.Replace($bruta, '')
    $m = $reTempo.Match($l)
    if ($m.Success) { if (-not $primeiro) { $primeiro = $m.Groups[1].Value }; $ultimo = $m.Groups[1].Value }
    if ($l.Contains(' fps, ')) {
        $m = $reFps.Match($l)
        if ($m.Success) {
            $fps.Add([pscustomobject]@{
                    fps   = [double]::Parse($m.Groups[1].Value, $inv)
                    draws = [int]$m.Groups[5].Value
                    busy  = $(if ($m.Groups[6].Success) { [int]$m.Groups[6].Value } else { -1 })
                })
        }
        continue
    }
    if ($l.Contains('times between presents')) { $m = $reLongo.Match($l); if ($m.Success) { $longos.Add([double]::Parse($m.Groups[1].Value, $inv)) }; continue }
    if ($l.Contains("card's own")) { $m = $reVram.Match($l); if ($m.Success) { $vram.Add((ConvertTo-MB $m.Groups[1].Value $m.Groups[2].Value)); $vramLimite = ConvertTo-MB $m.Groups[3].Value $m.Groups[4].Value }; continue }
    if ($l.Contains('card memory summary')) { $m = $reVramNova.Match($l); if ($m.Success -and [int]$m.Groups[2].Value -gt 0) { $vram.Add([int]$m.Groups[1].Value); $vramLimite = [int]$m.Groups[2].Value }; continue }
    if ($l.Contains('% busy')) { $m = $reBusy.Match($l); if ($m.Success) { $busySep.Add([int]$m.Groups[1].Value) } }
    if ($l.Contains('waited for its pipeline in play')) { $m = $reEspera.Match($l); if ($m.Success) { $esperas.Add([int]$m.Groups[1].Value) }; continue }
    if (-not $budget -and $l.Contains('pool budget lowered')) { $m = $reBudget.Match($l); if ($m.Success) { $budget = [int]$m.Groups[2].Value } }
    if (-not $placa -and $l.Contains('high-performance adapter')) { $m = $rePlaca.Match($l); if ($m.Success) { $placa = $m.Groups[1].Value.Trim() } }
    if (-not $placa -and $l.Contains('selected hardware adapter')) { $m = $rePlacaNova.Match($l); if ($m.Success) { $placa = ($m.Groups[1].Value + $m.Groups[2].Value).Trim() } }
    if (-not $fg -and $l.Contains('options set:')) { $m = $reFg.Match($l); if ($m.Success) { $fg = $m.Groups[1].Value.Trim() } }
    if ($l.Contains('commit headroom fell below')) { $memPc = $true }
    if ($l.Contains('title: ending')) { $fimNormal = $true }
}
if (-not $primeiro -or $fps.Count -lt 3) { exit 0 }

$t0 = [datetime]::SpecifyKind([datetime]::ParseExact($primeiro, 's', $inv), 'Utc').ToLocalTime()
$t1 = [datetime]::SpecifyKind([datetime]::ParseExact($ultimo, 's', $inv), 'Utc').ToLocalTime()
$logInicio = $t0.ToString('s')

# Ja analisado?
New-Item -ItemType Directory -Force $Dados | Out-Null
$arq = Join-Path $Dados 'diagnosticos.jsonl'
if (Test-Path $arq) {
    foreach ($x in Get-Content $arq -Encoding UTF8) { if ($x -match ('"log_inicio":"' + [regex]::Escape($logInicio) + '"')) { if (-not $Mostrar) { exit 0 } } }
}

function Media($v) { if (-not $v -or -not @($v).Count) { return 0 }; return [math]::Round(((@($v) | Measure-Object -Average).Average), 1) }
function Pct($parte, $todo) { if (-not $todo) { return 0 }; return [math]::Round(100.0 * $parte / $todo) }

# "Em jogo" = quadros com cena (no menu e nas telas de carregamento quase nao ha desenho).
$cena = @($fps | Where-Object { $_.draws -gt 1000 })
if ($cena.Count -lt 3) { $cena = $fps.ToArray() }
$valores = @($cena | ForEach-Object { $_.fps } | Sort-Object)
$baixo1 = $valores[[math]::Max(0, [math]::Floor($valores.Count * 0.01))]
# O jogo foi ficando pesado? Compara o primeiro terco da partida com o ultimo (so em partidas de 10 min ou mais).
$fpsComeco = 0; $fpsFim = 0
if ($cena.Count -ge 120) {
    $terco = [math]::Floor($cena.Count / 3)
    $fpsComeco = Media @($cena[0..($terco - 1)] | ForEach-Object { $_.fps })
    $fpsFim = Media @($cena[($cena.Count - $terco)..($cena.Count - 1)] | ForEach-Object { $_.fps })
}
$busy = @($cena | Where-Object { $_.busy -ge 0 } | ForEach-Object { $_.busy })
if (-not $busy.Count -and $busySep.Count) { $busy = $busySep.ToArray() }
$acimaVram = @($vram | Where-Object { $vramLimite -gt 0 -and $_ -gt $vramLimite }).Count

# Fechou com erro? (Windows registra o larp.exe no log de Aplicativos)
$erro = ''
try {
    $ev = Get-WinEvent -FilterHashtable @{ LogName = 'Application'; Id = 1000; StartTime = $t0; EndTime = $t1.AddMinutes(3) } -ErrorAction Stop |
        Where-Object { $_.Properties.Count -gt 3 -and [string]$_.Properties[0].Value -eq 'larp.exe' } | Select-Object -First 1
    if ($ev) { $erro = 'erro ' + [string]$ev.Properties[6].Value + ' em ' + [string]$ev.Properties[3].Value }
} catch {}

$d = [ordered]@{
    inicio          = $(if ($Inicio) { $Inicio } else { $logInicio })
    log_inicio      = $logInicio
    duracao_s       = [int]($t1 - $t0).TotalSeconds
    em_jogo_min     = [math]::Round($cena.Count * 5 / 60.0, 1)
    fps_medio       = Media $valores
    fps_min         = [math]::Round($valores[0], 1)
    fps_max         = [math]::Round($valores[-1], 1)
    fps_1pct        = [math]::Round($baixo1, 1)
    pct_20_mais     = Pct (@($valores | Where-Object { $_ -ge 20 }).Count) $valores.Count
    pct_abaixo_15   = Pct (@($valores | Where-Object { $_ -lt 15 }).Count) $valores.Count
    pct_abaixo_10   = Pct (@($valores | Where-Object { $_ -lt 10 }).Count) $valores.Count
    fps_comeco      = $fpsComeco
    fps_fim         = $fpsFim
    travadas_05s    = @($longos | Where-Object { $_ -gt 500 }).Count
    travadas_1s     = @($longos | Where-Object { $_ -gt 1000 }).Count
    pior_travada_ms = [int](($longos | Measure-Object -Maximum).Maximum)
    esperas_shader  = $esperas.Count
    tem_vram        = [bool]$vram.Count     # o VODKA so escreve a memoria com LARP_MEM_LOG=1
    tem_busy        = [bool]$busy.Count
    vram_media      = [int](Media $vram)
    vram_max        = [int](($vram | Measure-Object -Maximum).Maximum)
    vram_limite     = $vramLimite
    pct_vram_acima  = Pct $acimaVram $vram.Count
    gpu_ocupada     = [int](Media $busy)
    frame_gen       = $fg
    budget          = $budget
    placa           = $placa
    memoria_pc      = $memPc
    fim_normal      = $fimNormal
    erro            = $erro
}

# Conclusoes em portugues
$dicas = New-Object System.Collections.Generic.List[string]
if ($erro) { $dicas.Add("O jogo fechou com erro ($erro).") }
elseif (-not $fimNormal) { $dicas.Add('O jogo não fechou do jeito normal (pode ter travado ou caído).') }
if ($memPc) { $dicas.Add('A memória do PC chegou no limite: feche outros programas antes de jogar.') }
if ($d.pct_vram_acima -ge 30) {
    $t = "A memória da placa passou do limite em $($d.pct_vram_acima)% do tempo, o que causa engasgos."
    if ($fg -and $fg -ne 'off') { $t += ' O frame gen ligado aumenta esse uso.' }
    $dicas.Add($t)
}
if ($fpsComeco -gt 0 -and $fpsFim -lt 0.8 * $fpsComeco) { $dicas.Add("O jogo foi ficando mais pesado: média de $fpsComeco FPS no começo e $fpsFim no fim.") }
if ($d.esperas_shader -ge 15) { $dicas.Add("O jogo parou $($d.esperas_shader) vezes criando shaders novos (normal nas primeiras partidas depois de atualizar o CNF).") }
if ($d.travadas_1s -ge 5) { $dicas.Add("Teve $($d.travadas_1s) travadas de mais de 1 segundo.") }
if ($d.em_jogo_min -lt 3) { $dicas.Add('Partida curta: pouco tempo em jogo para tirar conclusões.') }
if ($d.fps_medio -lt 15) { $dicas.Add("FPS baixo em jogo (média $($d.fps_medio)).") }
elseif ($d.fps_medio -ge 20) { $dicas.Add("FPS bom: média de $($d.fps_medio) em jogo.") }
if (-not $dicas.Count) { $dicas.Add('Partida estável, nada fora do normal.') }
$d['dicas'] = @($dicas)

$json = $d | ConvertTo-Json -Compress
[IO.File]::AppendAllText($arq, $json + "`n", (New-Object Text.UTF8Encoding $false))
if ($Mostrar) { $d }
