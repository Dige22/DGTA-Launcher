# Atalhos extras do controle para o CNF: tocar varias vezes rapido no mesmo botao do D-pad aperta uma tecla.
# Configuracao em atalhos-controle.ini (nesta pasta), que o DGTA Launcher edita. Sem o arquivo, vale o padrao:
#   D-pad baixo 3x    = F7  (liga/desliga a primeira pessoa)
#   D-pad cima 3x     = F10 (menu de configuracoes do CNF)
#   D-pad esquerda 3x = Alt+Enter (tela cheia / janela)
#   D-pad direita     = nada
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
    public const ushort DPAD_UP = 0x0001, DPAD_DOWN = 0x0002, DPAD_LEFT = 0x0004, DPAD_RIGHT = 0x0008;
    public static bool ComboHeld(ushort combo) {
        for (uint i = 0; i < 4; i++) {
            XINPUT_STATE s;
            if (XInputGetState(i, out s) == 0 && (s.Gamepad.wButtons & combo) == combo) return true;
        }
        return false;
    }
    public static void PressAltEnter() {
        byte alt = 0x12, ent = 0x0D;
        byte sa = (byte)MapVirtualKey(alt, 0), se = (byte)MapVirtualKey(ent, 0);
        keybd_event(alt, sa, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(30);
        keybd_event(ent, se, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(60);
        keybd_event(ent, se, 2, UIntPtr.Zero);
        System.Threading.Thread.Sleep(30);
        keybd_event(alt, sa, 2, UIntPtr.Zero);
    }
    public static void PressKey(byte vk) {
        if (vk == 0) { PressAltEnter(); return; }
        byte sc = (byte)MapVirtualKey(vk, 0);
        keybd_event(vk, sc, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(60);
        keybd_event(vk, sc, 2, UIntPtr.Zero);
    }
}
'@

# Acoes possiveis -> tecla virtual (0 = Alt+Enter)
$teclas = @{ 'F7' = 0x76; 'F8' = 0x77; 'F9' = 0x78; 'F10' = 0x79; 'ALT+ENTER' = 0x00; 'ESC' = 0x1B; 'PRINT' = 0x2C }

# Configuracao
$cfg = @{ cima = 'F10'; baixo = 'F7'; esquerda = 'ALT+ENTER'; direita = 'NADA'; toques = 3; janela_ms = 900 }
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
foreach ($dir in $botoes.Keys) {
    $acao = [string]$cfg[$dir]
    if (-not $teclas.ContainsKey($acao)) { continue }   # NADA ou desconhecido
    $binds += @{ Button = $botoes[$dir]; Key = $teclas[$acao]; Was = $false; Taps = New-Object System.Collections.Generic.List[datetime] }
}
if (-not $binds.Count) { exit 0 }

# Espera o jogo abrir (ate 3 minutos)
$deadline = (Get-Date).AddMinutes(3)
while (-not (Get-Process larp -ErrorAction SilentlyContinue)) {
    if ((Get-Date) -gt $deadline) { exit 0 }
    Start-Sleep -Milliseconds 500
}

# N toques no mesmo botao do D-pad, dentro da janela de tempo -> tecla
while (Get-Process larp -ErrorAction SilentlyContinue) {
    for ($i = 0; $i -lt 60; $i++) {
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
        Start-Sleep -Milliseconds 16
    }
}
