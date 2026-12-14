# Ajudante do CNF que roda junto com o jogo:
#  1) Atalhos do controle: segurando L1 + R1, tocar 3x rapido no mesmo botao do D-pad aperta uma tecla.
#       D-pad baixo = F7 (primeira pessoa), cima = F10 (menu do CNF), esquerda = Alt+Enter, direita = nada
#     (segurar_lb_rb = 0 volta ao jeito antigo, so os toques no D-pad.)
#  2) Mira por clique no mouse: um clique no botao direito abre a mira, outro clique fecha.
#     Segura a tecla de mirar do CNF (aim_key do controls.ini, Z no perfil classico).
#     A mira solta sozinha ao apertar F/E (entrar/sair de veiculo), Esc, P ou ao sair da janela do jogo.
#  3) Mira de perto em primeira pessoa: ao comecar a mirar (LT do controle, botao direito ou mira por clique)
#     estando em primeira pessoa, aperta R3 sozinho (tecla C = look_behind do CNF, que manda R3).
#     A primeira pessoa e acompanhada pelo F7 (teclado ou atalho do D-pad) e pelo first_person do settings.ini.
# Configuracao em atalhos-controle.ini (nesta pasta), que o DGTA Launcher edita:
#   dpad, segurar_lb_rb, mira_clique, mira_r3_1p = 1|0, toques = 2..4, cima/baixo/esquerda/direita = acao
# Aberto pelo series-s-nvidia.cmd e pelo DGTA Launcher; espera o larp.exe abrir e fecha sozinho quando o jogo fecha.
$ErrorActionPreference = 'Stop'

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class PadF7 {
    [StructLayout(LayoutKind.Sequential)]
    public struct XINPUT_GAMEPAD { public ushort wButtons; public byte bLeftTrigger; public byte bRightTrigger; public short sThumbLX; public short sThumbLY; public short sThumbRX; public short sThumbRY; }
    [StructLayout(LayoutKind.Sequential)]
    public struct XINPUT_STATE { public uint dwPacketNumber; public XINPUT_GAMEPAD Gamepad; }
    [DllImport("xinput1_4.dll")] public static extern uint XInputGetState(uint user, out XINPUT_STATE state);
    [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    [DllImport("user32.dll")] public static extern uint MapVirtualKey(uint code, uint mapType);
    [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int vk);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] static extern bool BringWindowToTop(IntPtr h);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int cmd);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern bool AttachThreadInput(uint de, uint para, bool junta);
    [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();
    // Traz a janela do jogo para a frente (as teclas do atalho so chegam na janela da frente).
    public static bool TrazerParaFrente(IntPtr h) {
        if (h == IntPtr.Zero) return false;
        uint p; uint outra = GetWindowThreadProcessId(GetForegroundWindow(), out p), eu = GetCurrentThreadId();
        if (IsIconic(h)) ShowWindow(h, 9);
        bool junto = outra != 0 && outra != eu && AttachThreadInput(eu, outra, true);
        try { BringWindowToTop(h); SetForegroundWindow(h); } finally { if (junto) AttachThreadInput(eu, outra, false); }
        return GetForegroundWindow() == h;
    }
    public const ushort DPAD_UP = 0x0001, DPAD_DOWN = 0x0002, DPAD_LEFT = 0x0004, DPAD_RIGHT = 0x0008, LB = 0x0100, RB = 0x0200;
    // Botoes de todos os controles juntos (OR) e o maior gatilho esquerdo.
    public static ushort Buttons; public static byte LeftTrigger;
    static bool[] vivo = new bool[] { true, true, true, true };
    static int volta = 0;
    public static void Poll() {
        ushort b = 0; byte lt = 0;
        volta++;
        for (uint i = 0; i < 4; i++) {
            // controle desconectado: so tenta de novo a cada ~1 s (XInput e lento nesses casos)
            if (!vivo[i] && volta % 100 != 0) continue;
            XINPUT_STATE s;
            vivo[i] = XInputGetState(i, out s) == 0;
            if (vivo[i]) { b |= s.Gamepad.wButtons; if (s.Gamepad.bLeftTrigger > lt) lt = s.Gamepad.bLeftTrigger; }
        }
        Buttons = b; LeftTrigger = lt;
    }
    public static bool Down(int vk) { return (GetAsyncKeyState(vk) & 0x8000) != 0; }
    public static uint ForegroundPid() { uint p; GetWindowThreadProcessId(GetForegroundWindow(), out p); return p; }
    public static void KeyDown(byte vk) { keybd_event(vk, (byte)MapVirtualKey(vk, 0), 0, UIntPtr.Zero); }
    public static void KeyUp(byte vk) { keybd_event(vk, (byte)MapVirtualKey(vk, 0), 2, UIntPtr.Zero); }
    public static void PressAltEnter() {
        byte alt = 0x12, ent = 0x0D;
        KeyDown(alt); System.Threading.Thread.Sleep(30);
        KeyDown(ent); System.Threading.Thread.Sleep(60);
        KeyUp(ent); System.Threading.Thread.Sleep(30);
        KeyUp(alt);
    }
    // R3 de verdade no controle: a xinput1_4.dll do DGTA (em <CNF>\bin) le esta memoria compartilhada
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr CreateFileMappingW(IntPtr file, IntPtr attr, uint prot, uint hi, uint lo, string name);
    [DllImport("kernel32.dll")] static extern IntPtr MapViewOfFile(IntPtr map, uint access, uint hi, uint lo, UIntPtr bytes);
    [DllImport("kernel32.dll")] public static extern ulong GetTickCount64();
    static IntPtr extra;
    public static bool AbrirPadExtra() {
        IntPtr m = CreateFileMappingW(new IntPtr(-1), IntPtr.Zero, 0x04, 0, 8, "DGTA_PadExtra");
        if (m == IntPtr.Zero) return false;
        extra = MapViewOfFile(m, 0x0002, 0, 0, new UIntPtr(8));
        return extra != IntPtr.Zero;
    }
    public static bool PadExtraOk { get { return extra != IntPtr.Zero; } }
    public static bool Pad0Vivo { get { return vivo[0]; } }
    public static void PedirR3(int ms) { if (extra != IntPtr.Zero) Marshal.WriteInt64(extra, (long)(GetTickCount64() + (ulong)ms)); }
    public static void PressKeyHold(byte vk, int ms) { KeyDown(vk); System.Threading.Thread.Sleep(ms); KeyUp(vk); }
    public static void PressKey(byte vk) {
        if (vk == 0) { PressAltEnter(); return; }
        KeyDown(vk); System.Threading.Thread.Sleep(120); KeyUp(vk);
    }
}
'@

# Acoes possiveis do D-pad -> tecla virtual (0 = Alt+Enter)
$teclas = @{ 'F7' = 0x76; 'F8' = 0x77; 'F9' = 0x78; 'F10' = 0x79; 'ALT+ENTER' = 0x00; 'ESC' = 0x1B; 'PRINT' = 0x2C }
# O painel de desempenho (FPS) e F9 no VODKA e F3 no DarlingLucia (C:\Jogos\DARLING): a acao F9 manda a tecla certa
if ((Split-Path $PSScriptRoot -Leaf) -eq 'DARLING') { $teclas['F9'] = 0x72 }

# Configuracao
$cfg = @{ cima = 'F10'; baixo = 'F7'; esquerda = 'ALT+ENTER'; direita = 'NADA'; toques = 3; janela_ms = 900
    dpad = '1'; segurar_lb_rb = '1'; mira_clique = '0'; mira_r3_1p = '0'; r3_espera_ms = 450; r3_segura_ms = 180 }
$ini = Join-Path $PSScriptRoot 'atalhos-controle.ini'
if (Test-Path $ini) {
    foreach ($linha in Get-Content $ini) {
        $t = ($linha -replace '[;#].*$', '').Trim()
        if ($t -match '^([a-z_0-9]+)\s*=\s*(.+)$') { $cfg[$matches[1]] = $matches[2].Trim().ToUpper() }
    }
}
$toques = [math]::Max(2, [math]::Min(4, [int]$cfg.toques))
$janelaMs = [math]::Max(400, [math]::Min(2000, [int]$cfg.janela_ms))
$exigeLbRb = $cfg.segurar_lb_rb -ne '0'
# R3 automatico: espera a arma subir e segura a tecla por mais de 2 quadros (o jogo roda a ~15-30 FPS)
$r3Espera = [math]::Max(100, [math]::Min(1500, [int]$cfg.r3_espera_ms)); $r3Segura = [math]::Max(60, [math]::Min(500, [int]$cfg.r3_segura_ms))
$ombros = [PadF7]::LB -bor [PadF7]::RB

$botoes = [ordered]@{ cima = [PadF7]::DPAD_UP; baixo = [PadF7]::DPAD_DOWN; esquerda = [PadF7]::DPAD_LEFT; direita = [PadF7]::DPAD_RIGHT }
$binds = @()
if ($cfg.dpad -ne '0') {
    foreach ($dir in $botoes.Keys) {
        $acao = [string]$cfg[$dir]
        if (-not $teclas.ContainsKey($acao)) { continue }   # NADA ou desconhecido
        $binds += @{ Button = [uint16]$botoes[$dir]; Key = $teclas[$acao]; Was = $false; Taps = New-Object System.Collections.Generic.List[datetime] }
    }
}

# Tecla de mirar do CNF (controls.ini -> aim_key; sem ele, Z do perfil classico) e tecla do R3 (look_behind, C)
$mira = $cfg.mira_clique -eq '1'
$miraR3 = $cfg.mira_r3_1p -eq '1'
$vkMira = 0x5A   # Z
$vkR3 = 0x43     # C
$nomes = @{ 'SPACE' = 0x20; 'TAB' = 0x09; 'CAPSLOCK' = 0x14; 'ALT' = 0x12; 'CTRL' = 0x11; 'SHIFT' = 0x10 }
function Get-Vk([string]$lista, [int]$padrao) {
    foreach ($k in ($lista -split ',')) {
        $k = $k.Trim().ToUpper()
        if ($k -match '^[A-Z0-9]$') { return [int][char]$k }
        if ($nomes.ContainsKey($k)) { return $nomes[$k] }
    }
    return $padrao
}
$ci = Join-Path $PSScriptRoot 'controls.ini'
if (Test-Path $ci) {
    foreach ($linha in Get-Content $ci) {
        if ($linha -match '^\s*aim_key\s*=\s*([^;#]+)') { $vkMira = Get-Vk $matches[1] 0x5A }
        if ($linha -match '^\s*look_behind\s*=\s*([^;#]+)') { $vkR3 = Get-Vk $matches[1] 0x43 }
    }
}
# JoyXoff: se o launcher fechou ele para jogar (deixa o caminho em joyxoff-reabrir.txt), abre quando o jogo
# sai da frente (minimizado / Alt+Tab) e fecha quando o jogo volta.
$joyMarca = Join-Path (Split-Path $PSScriptRoot) 'CNF-Launcher\dados\joyxoff-reabrir.txt'
$joyExe = ''; $joyNome = $(if ($env:AJUDANTE_JOY_NOME) { $env:AJUDANTE_JOY_NOME } else { 'Joyxoff' })   # nome trocavel so para teste
if (Test-Path $joyMarca) { try { $joyExe = (Get-Content $joyMarca -TotalCount 1 -Encoding UTF8).Trim() } catch {} }
if ($joyExe -and -not (Test-Path $joyExe)) { $joyExe = '' }

if (-not $binds.Count -and -not $mira -and -not $miraR3 -and -not $joyExe) { exit 0 }

# Registro do que o ajudante faz (logs\ajudante.log, recomeca a cada partida) para entender problemas depois
$logAj = Join-Path $PSScriptRoot 'logs\ajudante.log'
try { New-Item -ItemType Directory -Force (Split-Path $logAj) | Out-Null; Set-Content $logAj '' -Encoding UTF8 } catch {}
function Write-Aj([string]$t) { try { Add-Content $logAj ((Get-Date).ToString('HH:mm:ss.fff') + '  ' + $t) -Encoding UTF8 } catch {} }
Write-Aj ("r3: espera $r3Espera ms, segura $r3Segura ms"); Write-Aj ("inicio: joyxoff_auto=$([bool]$joyExe) dpad=$($binds.Count) segurar_lb_rb=$exigeLbRb mira_clique=$mira mira_r3_1p=$miraR3 tecla_mira=0x{0:X2} tecla_r3=0x{1:X2}" -f $vkMira, $vkR3)

# Primeira pessoa: comeca com o valor salvo no settings.ini e acompanha o F7
$settings = Join-Path $PSScriptRoot 'data\7952987A\settings.ini'
function Get-PrimeiraPessoaArq {
    try { foreach ($l in [IO.File]::ReadAllLines($settings)) { if ($l -match '^\s*first_person\s*=\s*(\w+)') { return $matches[1].ToLower() } } } catch {}
    return ''
}
$fpArq = Get-PrimeiraPessoaArq
$primeiraPessoa = $fpArq -eq 'on'
Write-Aj "primeira pessoa no inicio (settings.ini): $fpArq"

# R3 pelo controle: so funciona se a xinput1_4.dll do DGTA estiver em bin\ (o jogo carrega ela)
$dllR3 = Test-Path (Join-Path $PSScriptRoot 'bin\xinput1_4.dll')
$padExtra = $false
if ($dllR3 -and $miraR3) { try { $padExtra = [PadF7]::AbrirPadExtra() } catch {} }
Write-Aj "r3 pelo controle: dll=$dllR3 memoria=$padExtra"

# Espera o jogo abrir (ate 3 minutos)
$deadline = (Get-Date).AddMinutes(3)
while (-not ($jogo = Get-Process larp -ErrorAction SilentlyContinue | Select-Object -First 1)) {
    if ((Get-Date) -gt $deadline) { exit 0 }
    Start-Sleep -Milliseconds 500
}
$pidJogo = [uint32]$jogo.Id
Write-Aj "jogo aberto (pid $pidJogo)"

# Quem esta na frente (para o log): nome e pid do processo da janela da frente
function Get-NomeFrente { $p = [PadF7]::ForegroundPid(); $n = try { (Get-Process -Id $p -ErrorAction Stop).ProcessName } catch { '?' }; "$n (pid $p)" }
# Atalho com o jogo fora da frente: traz o jogo para a frente antes, senao a tecla vai para outra janela
function Show-Jogo {
    try { $jogo.Refresh() } catch {}
    $ok = [PadF7]::TrazerParaFrente($jogo.MainWindowHandle)
    Write-Aj ("jogo nao estava na frente (frente: {0}): trouxe = {1}" -f $script:nomeFrente, $ok)
    if ($ok) { Start-Sleep -Milliseconds 150 }
}
$naJanelaAntes = $null; $nomeFrente = ''

# Teclas que soltam a mira por clique: F, E (veiculo), Esc, P (pausa)
$soltaMira = @(0x46, 0x45, 0x1B, 0x50)
$mirando = $false; $direitoAntes = $false; $soltaAntes = $false; $f7Antes = $false
$mirandoAntes = $false; $r3NoControle = $false; $r3Em = [datetime]::MaxValue; $ultimoArq = Get-Date
function Stop-Mira { if ($script:mirando) { [PadF7]::KeyUp([byte]$vkMira); $script:mirando = $false; Write-Aj 'mira por clique: fechou' } }
$jaFoco = $false; $foraDesde = $null; $dentroDesde = $null; $joyAberto = [bool](Get-Process $joyNome -ErrorAction SilentlyContinue)
function Open-Joy {
    if (-not (Get-Process $joyNome -ErrorAction SilentlyContinue)) {
        try { Start-Process $joyExe -WorkingDirectory (Split-Path $joyExe); Write-Aj 'jogo saiu da frente: JoyXoff aberto' } catch { Write-Aj "nao abriu o JoyXoff: $_" }
    }
    $script:joyAberto = $true
}
function Close-Joy {
    $j = Get-Process $joyNome -ErrorAction SilentlyContinue
    if ($j) { try { $j | Stop-Process -Force -ErrorAction Stop; Write-Aj 'jogo voltou para a frente: JoyXoff fechado' } catch { Write-Aj "nao fechou o JoyXoff: $_" } }
    $script:joyAberto = $false
}
function Switch-PrimeiraPessoa([string]$por) { $script:primeiraPessoa = -not $script:primeiraPessoa; Write-Aj "F7 ($por): primeira pessoa = $($script:primeiraPessoa)" }

try {
    while (-not $jogo.HasExited) {
        $agora = Get-Date
        [PadF7]::Poll()
        $bt = [PadF7]::Buttons
        $naJanela = [PadF7]::ForegroundPid() -eq $pidJogo
        if ($naJanela -ne $naJanelaAntes) {
            if (-not $naJanela) { $nomeFrente = Get-NomeFrente }
            Write-Aj $(if ($naJanela) { 'jogo voltou para a frente' } else { "jogo saiu da frente: $nomeFrente" })
            $naJanelaAntes = $naJanela
        }

        # 0) JoyXoff so fora do jogo (espera o jogo ter aparecido na frente uma vez, para nao abrir durante o carregamento)
        if ($joyExe) {
            if ($naJanela) {
                $jaFoco = $true; $foraDesde = $null
                if ($joyAberto) { if (-not $dentroDesde) { $dentroDesde = $agora } elseif (($agora - $dentroDesde).TotalMilliseconds -ge 600) { Close-Joy; $dentroDesde = $null } }
            } else {
                $dentroDesde = $null
                if ($jaFoco -and -not $joyAberto) { if (-not $foraDesde) { $foraDesde = $agora } elseif (($agora - $foraDesde).TotalMilliseconds -ge 1500) { Open-Joy; $foraDesde = $null } }
            }
        }

        # 1) D-pad 3x (segurando L1 + R1)
        $ombrosOk = (-not $exigeLbRb) -or (($bt -band $ombros) -eq $ombros)
        foreach ($b in $binds) {
            $held = ($bt -band $b.Button) -ne 0
            if ($held -and -not $b.Was) {
                if ($ombrosOk) {
                    $b.Taps.Add($agora)
                    $b.Taps.RemoveAll([Predicate[datetime]]{ param($x) ($agora - $x).TotalMilliseconds -gt $janelaMs }) | Out-Null
                    if ($b.Taps.Count -ge $toques) {
                        if (-not $naJanela) { Show-Jogo }
                        [PadF7]::PressKey([byte]$b.Key); $b.Taps.Clear()
                        Write-Aj ("atalho do D-pad: tecla 0x{0:X2}" -f $b.Key)
                        if ($b.Key -eq 0x76) { Switch-PrimeiraPessoa 'controle' }   # F7 pelo controle
                    }
                } else { $b.Taps.Clear() }
            }
            $b.Was = $held
        }

        # F7 apertado no teclado tambem troca a primeira pessoa
        $f7 = [PadF7]::Down(0x76)
        if ($f7 -and -not $f7Antes -and $naJanela) { Switch-PrimeiraPessoa 'teclado' }
        $f7Antes = $f7
        # se o menu do CNF (F10) mudar a primeira pessoa, o settings.ini muda: segue o arquivo
        if (($agora - $ultimoArq).TotalSeconds -ge 1) {
            $ultimoArq = $agora
            $v = Get-PrimeiraPessoaArq
            if ($v -and $v -ne $fpArq) { $fpArq = $v; $primeiraPessoa = $v -eq 'on'; Write-Aj "settings.ini mudou: primeira pessoa = $v" }
        }

        # 2) Mira por clique
        $direito = [PadF7]::Down(0x02)
        if ($mira) {
            $solta = $false; foreach ($k in $soltaMira) { if ([PadF7]::Down($k)) { $solta = $true } }
            if (-not $naJanela) { Stop-Mira }
            elseif ($direito -and -not $direitoAntes) {
                # cada clique (no momento em que aperta) troca: abre ou fecha a mira
                if ($mirando) { Stop-Mira } else { [PadF7]::KeyDown([byte]$vkMira); $mirando = $true; Write-Aj 'mira por clique: abriu' }
            }
            elseif ($solta -and -not $soltaAntes) { Stop-Mira }
            $soltaAntes = $solta
        }
        $direitoAntes = $direito

        # 3) Mira de perto em primeira pessoa: R3 logo depois de comecar a mirar
        if ($miraR3) {
            # mirando: mira por clique, botao direito, tecla de mirar do teclado (Z) ou LT do controle
            $mirandoAgora = $naJanela -and ($mirando -or $direito -or [PadF7]::Down($vkMira) -or [PadF7]::LeftTrigger -gt 60)
            if ($mirandoAgora -and -not $mirandoAntes) {
                Write-Aj ("comecou a mirar (clique=$mirando direito=$direito LT=$([PadF7]::LeftTrigger)) primeira pessoa=$primeiraPessoa")
                if ($primeiraPessoa) { $r3Em = $agora.AddMilliseconds($r3Espera) }
                # mirou pelo LT do controle: aperta o R3 do proprio controle (pela DLL); senao, a tecla do teclado
                $r3NoControle = $padExtra -and [PadF7]::LeftTrigger -gt 60 -and -not $mirando -and -not $direito
            }
            if (-not $mirandoAgora) { $r3Em = [datetime]::MaxValue }
            if ($agora -ge $r3Em) {
                if ($r3NoControle) { [PadF7]::PedirR3($r3Segura); Write-Aj "R3 apertado no CONTROLE (pela DLL, $r3Segura ms)" }
                else { [PadF7]::PressKeyHold([byte]$vkR3, $r3Segura); Write-Aj "R3 apertado pelo teclado (tecla segurada $r3Segura ms)" }
                $r3Em = [datetime]::MaxValue
            }
            $mirandoAntes = $mirandoAgora
        }
        Start-Sleep -Milliseconds 10
    }
} finally { Stop-Mira; Write-Aj 'jogo fechou' }
