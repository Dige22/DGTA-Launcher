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
$opt = @{ frame_rate = '30'; stream_budget = 'default'; weather_fix = '0'; rt_hardware = '1'; mods = '0'; stream_auto = '0'; coop = '0' }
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
if ($opt['weather_fix'] -notin '0', '1') { $opt['weather_fix'] = '0' }
if ($opt['rt_hardware'] -notin '0', '1') { $opt['rt_hardware'] = '1' }
if ($opt['mods'] -notin '0', '1') { $opt['mods'] = '0' }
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
# Correcao do clima (experimental, botao no painel Graficos): o tempo e as estacoes voltam a mudar (LARP_WEATHER_FIX). Sozinha ela molha chao e carros sem a
# chuva cair; por isso liga junto a correcao da chuva (LARP_RAIN_FIX), que faz chover de verdade nesses climas.
if ($opt['weather_fix'] -eq '1') { $env:LARP_WEATHER_FIX = '1'; $env:LARP_RAIN_FIX = '1' }
# Ray tracing desligado (botao no painel Graficos): so no DGelo 1.4+, que traz a luz substituta (pasta rt-off). Nos outros a imagem quebraria.
if ($opt['rt_hardware'] -eq '0' -and (Test-Path (Join-Path $bin 'shader-replace\rt-off'))) { $env:LARP_RT = 'off' }
# Ajuste automatico da memoria da placa (botao no painel Graficos): so no larp.exe que sabe fazer isso. O bin\ajuste-memoria.txt guarda o
# tamanho desse larp.exe; com outro programa a variavel faria o motor recomecar os shaders, por isso confere antes.
if ($opt['stream_auto'] -eq '1') {
    try { if ([long](Get-Content (Join-Path $bin 'ajuste-memoria.txt') -TotalCount 1 -ErrorAction Stop) -eq (Get-Item (Join-Path $bin 'larp.exe')).Length) { $env:LARP_STREAM_AUTO = '1' } } catch {}
}
# Mods da pasta bin\mods (ex.: Homestead): so com "mods = 1" (chave na janela Mods do launcher). Sem isso o jogo abre sem nenhum mod.
if ($opt['mods'] -ne '1') { $env:LARP_NO_MODS = '1' }
# Coop local (4PlayersCoop, so no DGelo): "coop = 1" e a pasta bin\runtime\shvi. O controle 2 entra como Lucia ao apertar Start.
if ($opt['coop'] -eq '1' -and (Test-Path -LiteralPath (Join-Path $bin 'runtime\shvi\plugins\story_probe.asi'))) {
    $env:VICTORY_SCRIPTHOOK = '1'; $env:VICTORY_SCRIPTHOOK_DIR = Join-Path $bin 'runtime'
    $env:LARP_DUALSENSE = 'auto'; $env:LARP_DS_TRIGGERS = '0'; $env:LARP_DS_HAPTICS = '0'
    Write-Host 'coop: ligado'
}
$env:LARP_MEM_LOG = '1'   # escreve no log a memoria da placa (o diagnostico do launcher usa)
# Ajudantes do processador que traduzem os desenhos: numero de 1 a 8 no arquivo ajudantes.txt da pasta do jogo. Sem o arquivo, o motor escolhe.
try { $aj = (Get-Content (Join-Path $here 'ajudantes.txt') -TotalCount 1 -ErrorAction Stop).Trim(); if ($aj -match '^[1-8]$') { $env:LARP_THIN_THREADS = $aj } } catch {}
# Controles escolhidos no DGTA Launcher: modo de entrada (so controle -> sem teclado e mouse) e mapa do teclado.
# Se der qualquer erro aqui, o jogo abre mesmo assim com o que o VODKA ja tinha.
$modoEntrada = 'auto'
try { $modoEntrada = [string](& (Join-Path $bin 'controles-vodka.ps1') -Pasta $here | Select-Object -Last 1) } catch { Write-Warning "controles: $_" }
# so controle: sem teclado/mouse, e os icones ficam sempre os do Xbox (no 'auto' qualquer tremida do mouse troca para os do teclado)
if ($modoEntrada -eq 'pad') { $env:LARP_MNK = '0'; $env:LARP_PROMPTS = 'xbox' }
# PC (teclado e mouse): icones sempre os das teclas (no 'auto' qualquer sinal de um controle troca para os do Xbox)
if ($modoEntrada -eq 'mnk') { $env:LARP_PROMPTS = 'keys' }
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
Write-Host "options.ini: $($opt['frame_rate']) frames a second, stream budget $($opt['stream_budget']), weather + rain fix $($opt['weather_fix']), mods $(if ($opt['mods'] -eq '1') { 'on' } else { 'off' })"
$p = Start-Process -FilePath (Join-Path $bin 'larp.exe') -ArgumentList $args_ -NoNewWindow -PassThru `
    -RedirectStandardOutput $log -RedirectStandardError "$log.err"
$null = $p.Handle
# So controle: o VODKA nao esconde o ponteiro do mouse. Com o jogo na frente e o mouse parado ha 2 s, ele vai para o canto
# da tela (mexer no mouse traz de volta, para usar o F10). Se der erro, so espera o jogo fechar.
if ($modoEntrada -eq 'pad') {
    try {
        Add-Type -TypeDefinition @"
using System; using System.Runtime.InteropServices;
public static class Ponteiro {
    [StructLayout(LayoutKind.Sequential)] struct CI { public int Tam, Flags; public IntPtr Cursor; public int X, Y; }
    [StructLayout(LayoutKind.Sequential)] struct RC { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] struct MI { public int Tam; public RC Tela, Util; public uint F; }
    [DllImport("user32.dll")] static extern bool GetCursorInfo(ref CI c);
    [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr h, uint f);
    [DllImport("user32.dll")] static extern bool GetMonitorInfo(IntPtr m, ref MI i);
    [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
    static Ponteiro() { SetProcessDPIAware(); }
    static int ux, uy; static DateTime desde = DateTime.UtcNow;
    public static bool Guardar(int jogo) {
        uint pid; IntPtr h = GetForegroundWindow(); GetWindowThreadProcessId(h, out pid);
        CI c = new CI(); c.Tam = Marshal.SizeOf(typeof(CI));
        if (pid != (uint)jogo || !GetCursorInfo(ref c) || (c.Flags & 1) == 0) { desde = DateTime.UtcNow; return false; }
        if (c.X != ux || c.Y != uy) { ux = c.X; uy = c.Y; desde = DateTime.UtcNow; return false; }
        MI m = new MI(); m.Tam = Marshal.SizeOf(typeof(MI));
        if ((DateTime.UtcNow - desde).TotalSeconds < 2 || !GetMonitorInfo(MonitorFromWindow(h, 2), ref m)) return false;
        int x = m.Tela.R - 1, y = m.Tela.B - 1;
        if (c.X == x && c.Y == y) return false;
        SetCursorPos(x, y); ux = x; uy = y; return true;
    }
}
"@
        # com o editor de casa do Homestead aberto (o ajudante deixa esta marca) o ponteiro e usado pelo controle: nao esconde
        $marcaEditor = Join-Path $logs 'editor-casa.aberto'
        while (-not $p.WaitForExit(400)) { if (-not (Test-Path $marcaEditor)) { [void][Ponteiro]::Guardar($p.Id) } }
    } catch {}
}
$p.WaitForExit()
Get-Content "$log.err" | Add-Content $log
Remove-Item -LiteralPath "$log.err"
Write-Host "exit $($p.ExitCode)"
exit $p.ExitCode
