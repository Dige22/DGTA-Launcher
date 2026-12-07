# Limpar RAM do CNF Launcher: a mesma lista do Limpar RAM do LimpezaPC (C:\LimpezaPC\limpar-agora.ps1),
# mas sem perguntar nada: responde S para tudo, inclusive para fechar o Claude.
# O Limpar RAM original continua igual e continua perguntando.
#
#   -Modo 1          fecha a lista do Limpar RAM
#   -Modo 2          fecha a lista e todos os outros aplicativos seus que estiverem abertos
#   -Modo 3          igual ao 2, mas deixa o RivaTuner e o MSI Afterburner abertos
#   -FecharJoyxoff   fecha o JoyXoff tambem (sem isso, o JoyXoff fica aberto em qualquer modo)
#   -Simular         so mostra o que seria fechado, sem fechar nada
#
# Programas do Windows, antivirus, drivers (video, audio, touchpad, rede), NitroSense e o proprio jogo
# nunca sao fechados.
param([ValidateSet(1, 2, 3)][int]$Modo = 1, [switch]$FecharJoyxoff, [switch]$Simular)
$ErrorActionPreference = 'Continue'

# A lista do Limpar RAM (nome do processo sem .exe = nome legivel). Igual a do limpar-agora.ps1.
$lista = [ordered]@{
    'ChatGPT'                    = 'Codex (o "ChatGPT")'
    'codex'                      = 'Codex (servico)'
    'codex-computer-use-swift'   = 'Codex (ajudante)'
    'lghub'                      = 'Logitech G HUB'
    'lghub_agent'                = 'Logitech G HUB (agente)'
    'lghub_system_tray'          = 'Logitech G HUB (bandeja)'
    'NVIDIA Overlay'             = 'NVIDIA Overlay'
    'QuickPanel'                 = 'Acer Quick Panel'
    'QuickPanelOSD'              = 'Acer Quick Panel (OSD)'
    'CefSharp.BrowserSubprocess' = 'Acer Quick Panel (navegador)'
    'UniGetUI'                   = 'UniGetUI'
    'browser_assistant'          = 'Opera GX (assistente)'
    'PhoneExperienceHost'        = 'Link para o Celular'
    'CrossDeviceService'         = 'Dispositivos moveis'
    'MSIAfterburner'             = 'MSI Afterburner'
    'RTSS'                       = 'RivaTuner (RTSS)'
    'Joyxoff'                    = 'Joyxoff'
    'steamwebhelper'             = 'Steam (navegador)'
    'steam'                      = 'Steam'
    'EpicGamesLauncher'          = 'Epic Games'
    'EADesktop'                  = 'EA app'
    'RiotClientServices'         = 'Riot Client'
    'Discord'                    = 'Discord'
    'WhatsApp.Root'              = 'WhatsApp'
    'OneDrive'                   = 'OneDrive'
    'Taskmgr'                    = 'Gerenciador de Tarefas'
    'claude'                     = 'Claude'
}

# O que fica aberto conforme as escolhas do launcher.
$manterNomes = @()
$manterPastas = @()
if (-not $FecharJoyxoff) { $manterNomes += 'Joyxoff'; $manterPastas += 'Joyxoff' }
if ($Modo -eq 3) {
    $manterNomes += 'MSIAfterburner', 'RTSS', 'RTSSHooksLoader', 'RTSSHooksLoader64', 'EncoderServer', 'EncoderServer64'
    $manterPastas += 'RivaTuner', 'MSI Afterburner'
}

# Modos 2 e 3: nunca fechados, por nome...
$sempreNomes = @(
    'explorer', 'dwm', 'csrss', 'winlogon', 'sihost', 'ctfmon', 'conhost', 'OpenConsole', 'WindowsTerminal',
    'powershell', 'pwsh', 'cmd', 'wscript', 'cscript', 'larp', 'vigia', 'svchost', 'RuntimeBroker', 'SearchHost',
    'StartMenuExperienceHost', 'ShellExperienceHost', 'TextInputHost', 'SecurityHealthSystray', 'smartscreen',
    'audiodg', 'fontdrvhost', 'dllhost', 'taskhostw', 'LockApp', 'ApplicationFrameHost', 'SystemSettings'
)
# ...e por um trecho do caminho do programa (pastas do jogo, drivers, antivirus, NitroSense).
$semprePastas = @(
    '\Jogos\', '\LimpezaPC\', 'NVIDIA', 'Realtek', 'Intel', '\AMD', 'Advanced Micro Devices', 'Acer', 'NitroSense',
    'PredatorSense', 'Synaptics', '\ELAN', 'Nahimic', 'A-Volute', 'Dolby', '\DTS', 'Waves', 'Killer', 'Rivet',
    'Defender', 'Avast', '\AVG', 'Kaspersky', 'Norton', 'McAfee', 'ESET', 'Bitdefender', 'Malwarebytes',
    'WindowsPowerShell', 'PowerShell\7'
)

function Test-Contem([string]$texto, [string[]]$trechos) {
    if (-not $texto) { return $false }
    foreach ($t in $trechos) { if ($texto.IndexOf($t, [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true } }
    return $false
}
function Get-MB($procs) { [math]::Round((($procs | Measure-Object WorkingSet64 -Sum).Sum) / 1MB) }

# Processos que abriram este script (o launcher, o terminal) nunca sao fechados.
$pais = @{}
try { foreach ($w in Get-CimInstance Win32_Process -Property ProcessId, ParentProcessId) { $pais[[int]$w.ProcessId] = [int]$w.ParentProcessId } } catch {}
$protegidos = @{ $PID = $true }
$id = $PID
for ($i = 0; $i -lt 12 -and $pais.ContainsKey($id); $i++) { $id = $pais[$id]; $protegidos[$id] = $true }

# Grupos a fechar: nome legivel -> processos.
$grupos = [ordered]@{}
$origem = @{}
$ja = @{}

# 1. A lista do Limpar RAM.
foreach ($n in $lista.Keys) {
    if ($manterNomes -contains $n) { continue }
    $ps = @(Get-Process -Name $n -ErrorAction SilentlyContinue | Where-Object { -not $protegidos.ContainsKey($_.Id) -and -not (Test-Contem $_.Path $manterPastas) })
    if (-not $ps) { continue }
    $app = ($lista[$n] -replace ' \(.*\)$', '')
    if (-not $grupos.Contains($app)) { $grupos[$app] = @(); $origem[$app] = 'Limpar RAM' }
    $grupos[$app] += $ps
    foreach ($p in $ps) { $ja[$p.Id] = $true }
}

# 2. Modos 2 e 3: todos os outros aplicativos seus abertos.
if ($Modo -ne 1) {
    $sessao = (Get-Process -Id $PID).SessionId
    $windir = $env:windir.TrimEnd('\') + '\'
    foreach ($p in Get-Process) {
        if ($p.SessionId -ne $sessao -or $ja.ContainsKey($p.Id) -or $protegidos.ContainsKey($p.Id)) { continue }
        $path = $p.Path
        if (-not $path) { continue }                                   # sem caminho: do sistema ou de administrador
        if ($path.StartsWith($windir, [StringComparison]::OrdinalIgnoreCase)) { continue }
        if ($sempreNomes -contains $p.Name -or $manterNomes -contains $p.Name) { continue }
        if ((Test-Contem $path $semprePastas) -or (Test-Contem $path $manterPastas)) { continue }
        $app = $p.Description
        if (-not $app) { $app = $p.Name }
        if (-not $grupos.Contains($app)) { $grupos[$app] = @(); $origem[$app] = 'Outros apps' }
        $grupos[$app] += $p
    }
}

# MSI Afterburner e RivaTuner abrem como administrador: quem fecha e a tarefa "DGTA Launcher\Fechar Overlay"
# (criada por instalar-tarefa-overlay.ps1), sem pedir permissao. No modo 3 eles nem entram na lista.
$overlay = 'MSIAfterburner', 'RTSS', 'RTSSHooksLoader64', 'EncoderServer'
if (-not $Simular -and ($grupos.Contains('MSI Afterburner') -or $grupos.Contains('RivaTuner'))) {
    schtasks.exe /Run /TN '\DGTA Launcher\Fechar Overlay' 2>&1 | Out-Null
    for ($i = 0; $i -lt 20 -and (Get-Process -Name $overlay -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Milliseconds 150 }
}

# Fecha (ou so lista, com -Simular) e devolve o que fez.
foreach ($app in $grupos.Keys) {
    $ps = $grupos[$app]
    $mb = Get-MB $ps
    $fechado = $false
    if (-not $Simular) {
        $ps | Stop-Process -Force -ErrorAction SilentlyContinue
        $fechado = $true
        foreach ($p in $ps) {
            # Um programa aberto como administrador (o RivaTuner, por exemplo) nao fecha sem permissao.
            try { if (-not $p.WaitForExit(1500)) { $fechado = $false } }
            catch { if (Get-Process -Id $p.Id -ErrorAction SilentlyContinue) { $fechado = $false } }
        }
    }
    [pscustomobject]@{
        Programa = $app
        MB       = $mb
        Origem   = $origem[$app]
        Fechado  = $fechado
    }
}
