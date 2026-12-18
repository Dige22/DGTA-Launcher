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
#  4) Editor de casa do Homestead (mod de casas, so com os mods ligados no launcher): enquanto ele esta aberto o
#     controle vira mouse e teclado e o jogo ignora o controle (botoes na classe EditorCasa, abaixo).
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
    // Estado do primeiro controle ligado, com os botoes de todos juntos (para o editor de casa)
    public static XINPUT_GAMEPAD Pad;
    static bool[] vivo = new bool[] { true, true, true, true };
    static int volta = 0;
    public static void Poll() {
        ushort b = 0; byte lt = 0; bool primeiro = true; XINPUT_GAMEPAD p = new XINPUT_GAMEPAD();
        volta++;
        for (uint i = 0; i < 4; i++) {
            // controle desconectado: so tenta de novo a cada ~1 s (XInput e lento nesses casos)
            if (!vivo[i] && volta % 100 != 0) continue;
            XINPUT_STATE s;
            vivo[i] = XInputGetState(i, out s) == 0;
            if (vivo[i]) {
                b |= s.Gamepad.wButtons; if (s.Gamepad.bLeftTrigger > lt) lt = s.Gamepad.bLeftTrigger;
                if (primeiro) { p = s.Gamepad; primeiro = false; }
            }
        }
        Buttons = b; LeftTrigger = lt; p.wButtons = b; Pad = p;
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

// Editor de casa do Homestead (mod que so aceita teclado e mouse): enquanto ele esta aberto o controle vira mouse
// e teclado, e o jogo ve o controle parado (pedido "DGTA_PadBloqueio" para a xinput1_4.dll do DGTA em bin\).
//   stick esquerdo = ponteiro    stick direito = olhar em volta (segura o botao direito)    A = clique (segurar = arrastar)
//   B = Esc (voltar)    X = Delete (remover)    Y = Enter (colocar)    LB / RB = girar (roda do mouse)
//   A segurado + stick direito: para os lados gira a peca, para cima/baixo sobe/desce
//   LT segurado = Shift (giro fino de 1 grau)    D-pad = setas (trocar modelo)    View = desfazer    Menu = refazer
//   L3 + R3 segurados = fechar o editor (o ajudante aperta a tecla do editor)
public static class EditorCasa {
    [DllImport("user32.dll")] static extern void mouse_event(uint f, int dx, int dy, int data, UIntPtr extra);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr CreateFileMappingW(IntPtr file, IntPtr attr, uint prot, uint hi, uint lo, string name);
    [DllImport("kernel32.dll")] static extern IntPtr MapViewOfFile(IntPtr map, uint access, uint hi, uint lo, UIntPtr bytes);
    const ushort UP = 0x0001, DOWN = 0x0002, LEFT = 0x0004, RIGHT = 0x0008, START = 0x0010, BACK = 0x0020, L3 = 0x0040, R3 = 0x0080,
        LB = 0x0100, RB = 0x0200, A = 0x1000, B = 0x2000, X = 0x4000, Y = 0x8000;
    static IntPtr bloqueio;
    static ushort antes; static bool esq, dir, shift; static double rx, ry, giroAc;
    static ulong rodaEm, l3r3Desde, ultimo; static bool l3r3Feito;
    public static bool PedeFechar;
    public static bool AbrirBloqueio() {
        IntPtr m = CreateFileMappingW(new IntPtr(-1), IntPtr.Zero, 0x04, 0, 8, "DGTA_PadBloqueio");
        if (m == IntPtr.Zero) return false;
        bloqueio = MapViewOfFile(m, 0x0002, 0, 0, new UIntPtr(8));
        return bloqueio != IntPtr.Zero;
    }
    // o jogo ve o controle parado por mais 400 ms (renovado a cada volta; se o ajudante parar, acaba sozinho)
    static void Bloquear(bool sim) { if (bloqueio != IntPtr.Zero) Marshal.WriteInt64(bloqueio, sim ? (long)(PadF7.GetTickCount64() + 400) : 0); }
    static double Eixo(short v, int morta) {
        double a = Math.Abs((double)v);
        if (a <= morta) return 0;
        double n = (a - morta) / (32767.0 - morta);
        n = 0.25 * n + 0.75 * n * n * n;   // devagar no comeco (precisao), rapido no fim
        return v < 0 ? -n : n;
    }
    static void Tecla(byte vk) { PadF7.KeyDown(vk); System.Threading.Thread.Sleep(40); PadF7.KeyUp(vk); }
    static void Combo(byte mod, byte vk) { PadF7.KeyDown(mod); System.Threading.Thread.Sleep(30); Tecla(vk); PadF7.KeyUp(mod); }
    static bool Apertou(ushort b, ushort bit) { return (b & bit) != 0 && (antes & bit) == 0; }
    static bool Soltou(ushort b, ushort bit) { return (b & bit) == 0 && (antes & bit) != 0; }
    public static void Soltar() {
        if (esq) { mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero); esq = false; }
        if (dir) { mouse_event(0x0010, 0, 0, 0, UIntPtr.Zero); dir = false; }
        if (shift) { PadF7.KeyUp(0x10); shift = false; }
        Bloquear(false); antes = 0; ultimo = 0; l3r3Desde = 0; l3r3Feito = false; PedeFechar = false; giroAc = 0;
    }
    // naJanela = o jogo esta na frente (fora dele o controle nao mexe no mouse do Windows)
    public static void Passo(bool naJanela) {
        ulong agora = PadF7.GetTickCount64();
        double dt = ultimo == 0 ? 10 : Math.Min(50, (double)(agora - ultimo)); ultimo = agora;
        if (!naJanela) { if (esq || dir || shift) Soltar(); Bloquear(false); return; }
        Bloquear(true);
        PadF7.XINPUT_GAMEPAD g = PadF7.Pad; ushort b = g.wButtons;
        // ponteiro (stick esquerdo) e olhar em volta (stick direito, com o botao direito segurado)
        double vx = Eixo(g.sThumbLX, 7849), vy = Eixo(g.sThumbLY, 7849);
        double ox = Eixo(g.sThumbRX, 8689), oy = Eixo(g.sThumbRY, 8689);
        // Arrastando (A segurado): stick direito para os lados gira a peca (roda do mouse, mais rapido quanto mais
        // inclinado) e para cima/baixo sobe/desce (Shift + mouse na vertical, como no teclado). Sem arrastar: olhar.
        bool arrasta = esq;
        double giro = arrasta && Math.Abs(ox) >= Math.Abs(oy) ? ox : 0;
        double sobe = arrasta && Math.Abs(oy) > Math.Abs(ox) ? oy : 0;
        bool olhar = !arrasta && (ox != 0 || oy != 0);
        if (olhar && !dir) { mouse_event(0x0008, 0, 0, 0, UIntPtr.Zero); dir = true; }
        if (!olhar && dir) { mouse_event(0x0010, 0, 0, 0, UIntPtr.Zero); dir = false; }
        rx += (vx * 1500 + (olhar ? ox * 900 : 0)) * dt / 1000;
        ry -= (vy * 1500 + (olhar ? oy * 700 : sobe * 450)) * dt / 1000;
        int mx = (int)rx, my = (int)ry; rx -= mx; ry -= my;
        // LT segurado = Shift (giro fino de 1 grau); subir/descer arrastando tambem segura o Shift
        bool lt = g.bLeftTrigger > 60;
        bool querShift = lt || sobe != 0;
        if (querShift && !shift) { PadF7.KeyDown(0x10); shift = true; }
        if (!querShift && shift) { PadF7.KeyUp(0x10); shift = false; }
        if (mx != 0 || my != 0) mouse_event(0x0001, mx, my, 0, UIntPtr.Zero);
        if (giro == 0) giroAc = 0;
        else {
            giroAc += giro * 16 * dt / 1000;     // ate 16 passos por segundo (80 graus/s; com LT, 16 graus/s)
            while (giroAc >= 1) { mouse_event(0x0800, 0, 0, -120, UIntPtr.Zero); giroAc -= 1; }
            while (giroAc <= -1) { mouse_event(0x0800, 0, 0, 120, UIntPtr.Zero); giroAc += 1; }
        }
        // A = botao esquerdo (segue o botao: segurar arrasta)
        if (Apertou(b, A)) { mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero); esq = true; }
        if (Soltou(b, A) && esq) { mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero); esq = false; }
        if (Apertou(b, B)) Tecla(0x1B);
        if (Apertou(b, X)) Tecla(0x2E);
        if (Apertou(b, Y)) Tecla(0x0D);
        if (Apertou(b, LEFT)) Tecla(0x25);
        if (Apertou(b, RIGHT)) Tecla(0x27);
        if (Apertou(b, UP)) Tecla(0x26);
        if (Apertou(b, DOWN)) Tecla(0x28);
        if (Apertou(b, BACK)) Combo(0x11, (byte)'Z');
        if (Apertou(b, START)) Combo(0x11, (byte)'Y');
        // LB / RB = roda do mouse (girar 5 graus; com LT, 1 grau, no Homestead traduzido). Segurando, repete.
        int roda = ((b & LB) != 0 ? 1 : 0) - ((b & RB) != 0 ? 1 : 0);
        if (roda == 0) rodaEm = 0;
        else if (rodaEm == 0 || agora >= rodaEm) { mouse_event(0x0800, 0, 0, 120 * roda, UIntPtr.Zero); rodaEm = agora + (ulong)(rodaEm == 0 ? 350 : 80); }
        // L3 + R3 segurados por 1,5 s = fechar o editor
        if ((b & (L3 | R3)) == (L3 | R3)) {
            if (l3r3Desde == 0) l3r3Desde = agora;
            else if (!l3r3Feito && agora - l3r3Desde >= 1500) { PedeFechar = true; l3r3Feito = true; }
        } else { l3r3Desde = 0; l3r3Feito = false; }
        antes = b;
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

# Editor de casa do Homestead (bin\mods\homestead.dll, com os mods ligados no launcher): o controle vira mouse e teclado
# enquanto o log do mod diz que o editor esta aberto. Precisa da xinput1_4.dll do DGTA em bin\ (para o jogo ignorar o controle).
$casaDll = Join-Path $PSScriptRoot 'bin\mods\homestead.dll'
$casaLog = Join-Path $PSScriptRoot 'bin\mods\Homestead\homestead.log'
$marcaEditor = Join-Path $PSScriptRoot 'logs\editor-casa.aberto'   # o launch.ps1 nao esconde o ponteiro enquanto ela existe
$vkEditor = 0x48   # H, a tecla padrao do editor no Homestead
$modsLigados = $false
try { foreach ($l in [IO.File]::ReadAllLines((Join-Path $PSScriptRoot 'options.ini'))) { if ($l -match '^\s*mods\s*=\s*1\s*$') { $modsLigados = $true } } } catch {}
$casa = $modsLigados -and (Test-Path $casaDll) -and (Test-Path (Join-Path $PSScriptRoot 'bin\xinput1_4.dll'))
Remove-Item $marcaEditor -Force -ErrorAction SilentlyContinue

if (-not $binds.Count -and -not $mira -and -not $miraR3 -and -not $joyExe -and -not $casa) { exit 0 }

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

# Editor de casa: le o log do Homestead (so as linhas novas) para saber se o editor abriu ou fechou
$editor = $false; $editorAntes = $false; $casaPos = 0L; $casaChecado = [datetime]::MinValue
if ($casa) {
    $bloqOk = $false; try { $bloqOk = [EditorCasa]::AbrirBloqueio() } catch {}
    try { $casaPos = (Get-Item -LiteralPath $casaLog -ErrorAction Stop).Length } catch {}   # o que ja estava no log e de outra partida
    Write-Aj "editor de casa (Homestead): ligado, bloqueio do controle=$bloqOk"
}
function Update-Editor {
    try {
        $tam = (Get-Item -LiteralPath $casaLog -ErrorAction Stop).Length
        if ($tam -lt $script:casaPos) { $script:casaPos = 0 }   # log recomecou (o jogo abriu de novo)
        if ($tam -eq $script:casaPos) { return }
        $fs = [IO.File]::Open($casaLog, 'Open', 'Read', 'ReadWrite, Delete')
        try {
            [void]$fs.Seek($script:casaPos, 'Begin')
            $buf = New-Object byte[] ([int]([math]::Min(1MB, $tam - $script:casaPos)))
            $n = $fs.Read($buf, 0, $buf.Length)
        } finally { $fs.Close() }
        $fim = [Array]::LastIndexOf($buf, [byte]10, $n - 1)
        if ($fim -lt 0) { return }   # linha ainda pela metade
        $script:casaPos += $fim + 1
        foreach ($l in ([Text.Encoding]::UTF8.GetString($buf, 0, $fim + 1) -split "`n")) {
            if ($l -match '\] home: opened ') { $script:editor = $true }
            elseif ($l -match '\] home: closed' -or $l -match '\] homestead .* loaded into process') { $script:editor = $false }
        }
    } catch {}
}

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

        # Editor de casa aberto: o controle e mouse e teclado; o resto do ajudante espera
        if ($casa) {
            if (($agora - $casaChecado).TotalMilliseconds -ge 250) { $casaChecado = $agora; Update-Editor }
            if ($editor -ne $editorAntes) {
                if ($editor) { Write-Aj 'editor de casa ABERTO: controle vira mouse e teclado'; try { New-Item -ItemType File -Force $marcaEditor | Out-Null } catch {} }
                else { [EditorCasa]::Soltar(); Remove-Item $marcaEditor -Force -ErrorAction SilentlyContinue; Write-Aj 'editor de casa fechado: controle volta para o jogo' }
                $editorAntes = $editor
            }
            if ($editor) {
                [EditorCasa]::Passo($naJanela)
                if ([EditorCasa]::PedeFechar) {
                    [EditorCasa]::PedeFechar = $false
                    Start-Sleep -Milliseconds 300; Update-Editor
                    if ($editor) { [PadF7]::PressKey([byte]$vkEditor); Write-Aj 'L3 + R3: tecla do editor para fechar' }
                }
                Start-Sleep -Milliseconds 10
                continue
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
} finally {
    Stop-Mira
    if ($casa) { try { [EditorCasa]::Soltar() } catch {}; Remove-Item $marcaEditor -Force -ErrorAction SilentlyContinue }
    Write-Aj 'jogo fechou'
}
