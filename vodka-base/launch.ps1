# VODKA no formato do CNF: o DGTA Launcher (vigia.exe) abre este arquivo igual ao launch.ps1 do CNF.
# O vodka.exe foi renomeado para larp.exe para o vigia, o diagnostico e o controle-f7 o reconhecerem.
# Saves, cache e log ficam nesta pasta (data\, cache\, logs\play.log), separados do CNF.
param([switch]$Intro, [switch]$SeriesS)
$ErrorActionPreference = 'Stop'
$bin = $PSScriptRoot
$here = Split-Path -Parent $bin

$gameFile = Join-Path $here 'game-dir.txt'
if (-not (Test-Path $gameFile)) { throw 'sem game-dir.txt' }
$gameDir = (Get-Content $gameFile -TotalCount 1).Trim()
$title = Join-Path $gameDir 'game_scarlett_master.exe'
if (-not (Test-Path $title)) { throw "jogo nao encontrado em ${title}" }

$ini = Join-Path $here 'options.ini'
$opt = @{ frame_rate = '30'; stream_budget = 'default' }
if (Test-Path $ini) {
    foreach ($line in Get-Content $ini) {
        $t = ($line -replace '[;#].*$', '').Trim()
        if (-not $t) { continue }
        $k, $v = $t -split '=', 2 | ForEach-Object { $_.Trim().ToLowerInvariant() }
        if ($null -eq $v -or -not $opt.ContainsKey($k)) { continue }
        $opt[$k] = $v
    }
}
if ($opt['frame_rate'] -notin '30', '40', '60') { $opt['frame_rate'] = '30' }
if ($opt['stream_budget'] -notmatch '^(default|[1-9][0-9]{0,6})$') { $opt['stream_budget'] = 'default' }

Get-ChildItem env:LARP_* | ForEach-Object { Remove-Item "env:$($_.Name)" }
$env:LARP_CACHE_DIR = Join-Path $here 'cache'
$env:LARP_DATA_DIR = Join-Path $here 'data'
$env:LARP_FRAME_RATE = $opt['frame_rate']
$env:LARP_DLSS_PATH = Join-Path $bin 'dlss'
$env:LARP_FSR_PATH = Join-Path $bin 'fsr'
$env:LARP_STREAMLINE_DIR = Join-Path $bin 'streamline'
$env:LARP_MFG_UNLOCKER = Join-Path $bin 'mfg\MFGUnlocker.dll'
$env:LARP_PROMPTS = 'auto'
$env:LARP_MEM_LOG = '1'   # escreve no log a memoria da placa (o diagnostico do launcher usa)
# Controles escolhidos no DGTA Launcher: modo de entrada (so controle -> sem teclado e mouse) e mapa do teclado.
# Se der qualquer erro aqui, o jogo abre mesmo assim com o que o VODKA ja tinha.
$modoEntrada = 'auto'
try { $modoEntrada = [string](& (Join-Path $bin 'controles-vodka.ps1') -Pasta $here | Select-Object -Last 1) } catch { Write-Warning "controles: $_" }
if ($modoEntrada -eq 'pad') { $env:LARP_MNK = '0' }
Write-Host "controles: $modoEntrada"

$logs = Join-Path $here 'logs'
New-Item -ItemType Directory -Force $env:LARP_CACHE_DIR, $env:LARP_DATA_DIR, $logs | Out-Null
$log = Join-Path $logs 'play.log'
Set-Location $bin
$args_ = @('run', "`"$title`"", '--execute', '--console', $(if ($SeriesS) { 'series-s' } else { 'series-x' }))
if ($opt['stream_budget'] -ne 'default') { $args_ += @('--stream-budget', $opt['stream_budget']) }
$args_ += '--'
if (-not $Intro) { $args_ += '-skipToIIS' }
Write-Host "VODKA $((Get-Content (Join-Path $here 'VERSAO.txt') -TotalCount 1)) - github.com/skuza-oss/vodka"
Write-Host "game: $title, as an Xbox Series $(if ($SeriesS) { 'S' } else { 'X' })"
Write-Host "options.ini: $($opt['frame_rate']) frames a second, stream budget $($opt['stream_budget'])"
$p = Start-Process -FilePath (Join-Path $bin 'larp.exe') -ArgumentList $args_ -NoNewWindow -PassThru `
    -RedirectStandardOutput $log -RedirectStandardError "$log.err"
$null = $p.Handle
$p.WaitForExit()
Get-Content "$log.err" | Add-Content $log
Remove-Item -LiteralPath "$log.err"
Write-Host "exit $($p.ExitCode)"
exit $p.ExitCode
