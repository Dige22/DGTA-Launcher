# Ajudante do CNF que roda junto com o jogo:
#  1) Atalhos do controle: tocar varias vezes rapido no mesmo botao do D-pad aperta uma tecla.
#       D-pad baixo 3x = F7 (primeira pessoa), cima 3x = F10 (menu do CNF), esquerda 3x = Alt+Enter, direita = nada
#  2) Mira por clique no mouse: um clique no botao direito abre a mira, outro clique fecha.
#     Funciona segurando a tecla de mirar do CNF (aim_key do controls.ini, Z no perfil classico).
#     A mira solta sozinha ao apertar F/E (entrar/sair de veiculo), Esc, P ou ao sair da janela do jogo.
# Configuracao em atalhos-controle.ini (nesta pasta), que o DGTA Launcher edita:
#   dpad = 1|0, mira_clique = 1|0, toques = 2..4, cima/baixo/esquerda/direita = acao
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
    public const ushort DPAD_UP = 0x0001, DPAD_DOWN = 0x0002, DPAD_LEFT = 0x0004, DPAD_RIGHT = 0x0008;
    public static bool ComboHeld(ushort combo) {
        for (uint i = 0; i < 4; i++) {
            XINPUT_STATE s;
            if (XInputGetState(i, out s) == 0 && (s.Gamepad.wButtons & combo) == combo) return true;
        }
        return false;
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
    public static void PressKey(byte vk) {
        if (vk == 0) { PressAltEnter(); return; }
        KeyDown(vk); System.Threading.Thread.Sleep(60); KeyUp(vk);
    }
}
'@

# Acoes possiveis do D-pad -> tecla virtual (0 = Alt+Enter)
$teclas = @{ 'F7' = 0x76; 'F8' = 0x77; 'F9' = 0x78; 'F10' = 0x79; 'ALT+ENTER' = 0x00; 'ESC' = 0x1B; 'PRINT' = 0x2C }

# Configuracao
$cfg = @{ cima = 'F10'; baixo = 'F7'; esquerda = 'ALT+ENTER'; direita = 'NADA'; toques = 3; janela_ms = 900; dpad = '1'; mira_clique = '0' }
$ini = Join-Path $PSScriptRoot 'atalhos-controle.ini'
if (Test-Path $ini) {
    foreach ($linha in Get-Content $ini) {
        $t = ($linha -replace '[;#].*$', '').Trim()
        if ($t -match '^([a-z_]+)\s*=\s*(.+)$') { $cfg[$matches[1]] = $matches[2].Trim().ToUpper() }
    }
}
$toques = [math]::Max(2, [math]::Min(4, [int]$cfg.toques))
$janelaMs = [math]::Max(400, [math]::Min(2000, [int]$cfg.janela_ms))

$botoes = [ordered]@{ cima = [PadF7]::DPAD_UP; baixo = [PadF7]::DPAD_DOWN; esquerda = [PadF7]::DPAD_LEFT; direita = [PadF7]::DPAD_RIGHT }
$binds = @()
if ($cfg.dpad -ne '0') {
    foreach ($dir in $botoes.Keys) {
        $acao = [string]$cfg[$dir]
        if (-not $teclas.ContainsKey($acao)) { continue }   # NADA ou desconhecido
        $binds += @{ Button = $botoes[$dir]; Key = $teclas[$acao]; Was = $false; Taps = New-Object System.Collections.Generic.List[datetime] }
    }
}

# Mira por clique: descobre a tecla de mirar do CNF (controls.ini -> aim_key; sem ele, Z do perfil classico)
$mira = $cfg.mira_clique -eq '1'
$vkMira = 0x5A   # Z
if ($mira) {
    $ci = Join-Path $PSScriptRoot 'controls.ini'
    if (Test-Path $ci) {
        foreach ($linha in Get-Content $ci) {
            if ($linha -match '^\s*aim_key\s*=\s*([^;#]+)') {
                foreach ($k in ($matches[1] -split ',')) {
                    $k = $k.Trim().ToUpper()
                    if ($k -match '^[A-Z0-9]$') { $vkMira = [int][char]$k; break }
                    $nomes = @{ 'SPACE' = 0x20; 'TAB' = 0x09; 'CAPSLOCK' = 0x14; 'ALT' = 0x12; 'CTRL' = 0x11; 'SHIFT' = 0x10 }
                    if ($nomes.ContainsKey($k)) { $vkMira = $nomes[$k]; break }
                }
            }
        }
    }
}
if (-not $binds.Count -and -not $mira) { exit 0 }

# Espera o jogo abrir (ate 3 minutos)
$deadline = (Get-Date).AddMinutes(3)
while (-not ($jogo = Get-Process larp -ErrorAction SilentlyContinue | Select-Object -First 1)) {
    if ((Get-Date) -gt $deadline) { exit 0 }
    Start-Sleep -Milliseconds 500
}
$pidJogo = [uint32]$jogo.Id

# Teclas que soltam a mira: F, E (veiculo), Esc, P (pausa)
$soltaMira = @(0x46, 0x45, 0x1B, 0x50)
$mirando = $false; $direitoAntes = $false; $soltaAntes = $false
function Stop-Mira { if ($script:mirando) { [PadF7]::KeyUp([byte]$vkMira); $script:mirando = $false } }

try {
    while (-not $jogo.HasExited) {
        $agora = Get-Date
        foreach ($b in $binds) {
            $held = [PadF7]::ComboHeld([uint16]$b.Button)
            if ($held -and -not $b.Was) {
                $b.Taps.Add($agora)
                $b.Taps.RemoveAll([Predicate[datetime]]{ param($x) ($agora - $x).TotalMilliseconds -gt $janelaMs }) | Out-Null
                if ($b.Taps.Count -ge $toques) { [PadF7]::PressKey([byte]$b.Key); $b.Taps.Clear() }
            }
            $b.Was = $held
        }
        if ($mira) {
            $naJanela = [PadF7]::ForegroundPid() -eq $pidJogo
            $direito = [PadF7]::Down(0x02)
            $solta = $false; foreach ($k in $soltaMira) { if ([PadF7]::Down($k)) { $solta = $true } }
            if (-not $naJanela) { Stop-Mira }
            elseif ($direito -and -not $direitoAntes) {
                # cada clique (no momento em que aperta) troca: abre ou fecha a mira
                if ($mirando) { Stop-Mira } else { [PadF7]::KeyDown([byte]$vkMira); $mirando = $true }
            }
            elseif ($solta -and -not $soltaAntes) { Stop-Mira }
            $direitoAntes = $direito; $soltaAntes = $solta
        }
        Start-Sleep -Milliseconds 10
    }
} finally { Stop-Mira }
