# Traduz as escolhas de controle do DGTA Launcher (formato do CNF) para o VODKA. Chamado pelo launch.ps1 a cada abertura.
#
# 1. Modo de entrada (menu_style.ini, "controls = auto|pad|mnk"): "pad" desliga teclado e mouse no VODKA (LARP_MNK=0).
#    Devolve 'pad', 'auto' ou 'mnk'.
# 2. Teclado (controls.ini, nomes do CNF) -> bindings.ini (nomes do VODKA: botoes do controle).
#    So reescreve o bindings.ini quando o controls.ini e mais novo (mudado no launcher); o que mudar no F10 -> Controls
#    do VODKA fica. O bindings.ini anterior vai para bindings.ini.bak. Tecla desconhecida e pulada (o VODKA desligaria
#    o teclado inteiro com uma tecla que ele nao conhece).
# 3. VODKA 0.7.0 ou mais novo: cada botao do bindings.ini passou a ser "o que esse botao faz no esquema PADRAO do
#    GTA" (o VODKA converte para o esquema escolhido no jogo). Os nomes do CNF sao botoes do esquema do jogador
#    (sprint = A pula, crouch = LS corre...), entao correr, pular, agachar e recarregar vao para os botoes do padrao.
param([string]$Pasta = (Split-Path -Parent $PSScriptRoot), [switch]$Forcar)
$ErrorActionPreference = 'Stop'

# ---------- 1. modo de entrada ----------
$modo = 'auto'
$menuIni = Join-Path $Pasta 'data\7952987A\menu_style.ini'
if (Test-Path $menuIni) {
    foreach ($ln in Get-Content $menuIni) { if ($ln -match '^\s*controls\s*=\s*(\w+)') { $modo = $Matches[1].ToLowerInvariant() } }
}

# ---------- 2. teclado ----------
$controls = Join-Path $Pasta 'controls.ini'
$bindings = Join-Path $Pasta 'bindings.ini'
if (-not (Test-Path $controls)) { return $modo }
# versao do VODKA (VERSAO.txt, "v0.7.0")
$v07 = $false
try { $vt = (Get-Content (Join-Path $Pasta 'VERSAO.txt') -TotalCount 1).Trim().TrimStart('v', 'V'); $v07 = [version]($vt -replace '[^0-9.].*$', '') -ge [version]'0.7' } catch {}
$marca = '# formato do VODKA 0.7 (acoes do esquema padrao, v2: corpo a corpo e buzina)'
$temMarca = (Test-Path $bindings) -and ([IO.File]::ReadAllText($bindings).Contains($marca))
if (-not $Forcar -and $temMarca -eq $v07 -and (Test-Path $bindings) -and (Get-Item $bindings).LastWriteTime -ge (Get-Item $controls).LastWriteTime) { return $modo }

$cnf = @{}
foreach ($ln in Get-Content $controls) {
    $t = ($ln -replace '[;#].*$', '').Trim()
    if ($t -match '^([A-Za-z0-9_]+)\s*=\s*(.*)$') { $cnf[$Matches[1].ToLowerInvariant()] = $Matches[2].Trim() }
}

$nomes = @('MOUSE1','LMB','MOUSE2','RMB','MOUSE3','MMB','MOUSE4','MOUSE5','WHEELUP','WHEELDOWN','BACKSPACE','TAB','ENTER','SHIFT','LSHIFT','RSHIFT',
    'CTRL','LCTRL','RCTRL','ALT','LALT','RALT','CAPSLOCK','ESC','SPACE','PAGEUP','PAGEDOWN','END','HOME','LEFT','UP','RIGHT','DOWN','INSERT','DELETE',
    'SEMICOLON','EQUALS','COMMA','MINUS','PERIOD','SLASH','GRAVE','LBRACKET','BACKSLASH') + (0..9 | % { "NUM$_" }) + (1..12 | % { "F$_" })
function ConvertTo-Teclas([string]$v) {
    if (-not $v -or $v -match '^(none|off|unbound)$') { return @() }
    @($v -split ',' | ForEach-Object { $_.Trim().ToUpperInvariant() } | Where-Object { $_ -and (($_ -match '^[A-Z0-9]$') -or ($_ -in $nomes)) })
}

# nome do CNF -> botao do VODKA (os nomes do controls.ini do CNF ja sao botoes: sprint = A, crouch = L3, reload = B...)
$mapa = [ordered]@{
    move_up = 'MoveUp'; move_down = 'MoveDown'; move_left = 'MoveLeft'; move_right = 'MoveRight'
    sprint = 'A'; confirm = 'A'; reload = 'B'; cancel = 'B'; jump = 'X'; melee = 'X'; enter_vehicle = 'Y'; interact = 'DpadRight'
    crouch = 'LS'; look_behind = 'RS'; weapon_wheel = 'LB'; cover = 'RB'; view = 'View'; menu = 'Menu'; pause = 'Menu'
    dpad_up = 'DpadUp'; dpad_down = 'DpadDown'; dpad_left = 'DpadLeft'; dpad_right = 'DpadRight'
    aim_key = 'LT'; shoot_key = 'RT'; focus = 'Focus'; handbrake = 'Handbrake'; headlights = 'Headlights'; right_stick_mouse = 'RightStickMouse'
}
# VODKA 0.7: no esquema padrao do GTA correr = A, pular = X, agachar = L3, recarregar = B
# o corpo a corpo e o mesmo botao do recarregar (desarmado ele bate)
if ($v07) { $mapa.crouch = 'A'; $mapa.sprint = 'X'; $mapa.reload = 'LS'; $mapa.jump = 'B'; $mapa.melee = 'B' }
# o que o VODKA traz de fabrica e o CNF nao tem (fica igual ao padrao do VODKA)
$saida = [ordered]@{
    LT = @('MOUSE2'); RT = @('MOUSE1'); A = @(); B = @(); X = @(); Y = @(); LB = @(); RB = @(); LS = @(); RS = @(); Menu = @(); View = @()
    DpadUp = @(); DpadDown = @(); DpadLeft = @(); DpadRight = @(); MoveUp = @(); MoveDown = @(); MoveLeft = @(); MoveRight = @()
    Focus = @(); Handbrake = @(); Headlights = @(); RightStickMouse = @()
}
foreach ($k in $mapa.Keys) {
    if (-not $cnf.ContainsKey($k)) { continue }
    $dest = $mapa[$k]
    foreach ($tecla in (ConvertTo-Teclas $cnf[$k])) { if ($tecla -notin $saida[$dest]) { $saida[$dest] += $tecla } }
}
# padrao do VODKA para o que o controls.ini deixou vazio e nao pode ficar sem nada
if (-not $saida.Menu.Count) { $saida.Menu = @('ESC') }
if (-not $saida.MoveUp.Count) { $saida.MoveUp = @('W') }; if (-not $saida.MoveDown.Count) { $saida.MoveDown = @('S') }
if (-not $saida.MoveLeft.Count) { $saida.MoveLeft = @('A') }; if (-not $saida.MoveRight.Count) { $saida.MoveRight = @('D') }

$sens = 1.0; try { $sens = [double]::Parse(($cnf['sensitivity'] -replace ',', '.'), [Globalization.CultureInfo]::InvariantCulture) } catch {}
if ($sens -le 0) { $sens = 1.0 }
$um = { param($v, $pad) if ($v -match '^(1|on|true|yes)$') { '1' } elseif ($v -match '^(0|off|false|no)$') { '0' } else { $pad } }

$linhas = @(
    '# Gerado pelo DGTA Launcher a partir do controls.ini (painel Controles). Pode mudar tambem no F10 -> Controls:'
    '# o launcher so reescreve este arquivo quando voce muda o teclado no launcher.'
    $(if ($v07) { $marca } else { '# formato antigo do VODKA (botoes do esquema do jogador)' })
    ('Sensitivity = ' + (0.135 * $sens).ToString('0.####', [Globalization.CultureInfo]::InvariantCulture))
    'NativeAim = 1'
    'AimSensitivity = 0.0015'
    ('InvertY = ' + (& $um $cnf['invert_y'] '0'))
    'MenuMouse = 1'
    'Prompts = auto'
    ('KeyboardDriving = ' + (& $um $cnf['keyboard_driving'] '1'))
    ('VehicleAutoCenter = ' + $(if ($cnf['vehicle_auto_center'] -eq '0') { 'off' } else { 'auto' }))
    'NativeActions = 1'
    'WheelWeaponSwitch = 1'
    'QuickThrow = G'
    'SwitchShoulder = X'
    'Dive = Ctrl'
    'VehicleAim = Mouse2'
    'AircraftYawLeft = Q'
    'AircraftYawRight = E'
    'Sprint = none'
    'SprintMode = tap'
    'LookUp = I'
    'LookDown = K'
    'LookLeft = J'
    'LookRight = L'
)
# Buzina (VODKA 0.7): so se a tecla nao fizer outra coisa (o VODKA tira a buzina de quem ja tem acao: E sairia do carro)
if ($v07 -and $cnf.ContainsKey('horn')) {
    $hb = @(ConvertTo-Teclas $cnf['horn']) | Select-Object -First 1
    $usadas = @(foreach ($k in $saida.Keys) { $saida[$k] })
    if ($hb -and $hb -notin $usadas -and $hb -notin 'G', 'X', 'CTRL', 'Q', 'E') { $saida['Horn'] = @($hb) }
}
foreach ($k in 'Handbrake', 'Headlights', 'RightStickMouse') { if ($saida[$k].Count -gt 1) { $saida[$k] = @($saida[$k][0]) } }   # o VODKA aceita so uma tecla nesses
foreach ($k in $saida.Keys) {
    $v = if ($saida[$k].Count) { ($saida[$k] | ForEach-Object { if ($_.Length -gt 1) { $_.Substring(0, 1) + $_.Substring(1).ToLowerInvariant() } else { $_ } }) -join ', ' } else { 'none' }
    $linhas += "$k = $v"
}
if (Test-Path $bindings) { Copy-Item $bindings "$bindings.bak" -Force }
[IO.File]::WriteAllLines($bindings, $linhas, (New-Object Text.UTF8Encoding($false)))
return $modo
