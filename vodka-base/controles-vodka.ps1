# Traduz as escolhas de controle do DGTA Launcher (formato do CNF) para o VODKA/DGelo/DarlingLucia.
# Chamado pelo launch.ps1 a cada abertura e pelo painel Controles do launcher.
#
# 1. Modo de entrada (menu_style.ini, "controls = auto|pad|mnk"): "pad" desliga teclado e mouse no VODKA (LARP_MNK=0).
#    Devolve 'pad', 'auto' ou 'mnk'.
# 2. Teclado: controls.ini (painel do launcher, nomes do CNF) <-> bindings.ini (jogo e F10 -> Controls).
#    O bindings.ini NUNCA e refeito inteiro: compara tecla por tecla com bindings.ini.base (o ultimo ponto em que os dois
#    estavam iguais) para saber quem mudou. Mudou no F10: vai para o controls.ini (o painel mostra). Mudou no painel: troca
#    so aquela linha no bindings.ini. Sem a base, o que for diferente do padrao e do usuario e fica.
#    Cada bindings.ini diferente fica guardado em teclas-backup (os 20 ultimos); -Usar volta um deles.
#    Tecla desconhecida e pulada (o VODKA desligaria o teclado inteiro com uma tecla que ele nao conhece).
# 3. VODKA 0.7.0 ou mais novo: cada botao do bindings.ini passou a ser "o que esse botao faz no esquema PADRAO do
#    GTA" (o VODKA converte para o esquema escolhido no jogo). Os nomes do CNF sao botoes do esquema do jogador
#    (sprint = A pula, crouch = LS corre...), entao correr, pular, agachar e recarregar vao para os botoes do padrao.
#    Do 0.7.2 em diante o VODKA so faz essa conversao se o arquivo tiver "AutoPadLayout = 1".
#
#   -SoPuxar        so atualiza o controls.ini com o que foi mudado no F10 (painel Controles ao abrir)
#   -Padrao         volta todas as teclas ao padrao
#   -Usar <arquivo> volta um bindings.ini guardado
param([string]$Pasta = (Split-Path -Parent $PSScriptRoot), [switch]$Forcar, [switch]$SoPuxar, [switch]$Padrao, [string]$Usar = '')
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
$base = "$bindings.base"
$utf8 = New-Object Text.UTF8Encoding($false)
$inv = [Globalization.CultureInfo]::InvariantCulture
$nl = [Environment]::NewLine

# versao do programa (VERSAO.txt, "v0.7.0"; no DGelo "v1.0 (VODKA 0.7.3)"). Sem conseguir ler, vale o formato novo.
$v07 = $true
try { $vt = (Get-Content (Join-Path $Pasta 'VERSAO.txt') -TotalCount 1).Trim(); if ($vt -match 'VODKA\s+v?([0-9.]+)') { $vt = $Matches[1] }; $vt = $vt.TrimStart('v', 'V'); $v07 = [version]($vt -replace '[^0-9.].*$', '') -ge [version]'0.7' } catch {}
$marca = '# formato do VODKA 0.7 (acoes do esquema padrao, v2: corpo a corpo e buzina)'
$marcaVelha = '# formato antigo do VODKA (botoes do esquema do jogador)'

# teclas de fabrica do VODKA, com os nomes do painel
$txtPadrao = @'
; Teclado e mouse (painel Controles do DGTA Launcher)
profile = custom
sensitivity = 1.0
invert_y = 0
vehicle_auto_center = 1
keyboard_driving = 1
move_up = W
move_down = S
move_left = A
move_right = D
sprint = SPACE
confirm = ENTER
jump = R
reload = CTRL
cancel = BACKSPACE
enter_vehicle = F
interact = E
weapon_wheel = TAB
cover = Q, MOUSE5
crouch = SHIFT
look_behind = C, MOUSE3
focus = CAPSLOCK, MOUSE4
view = V
menu = ESC
pause = none
map = none
melee = none
right_stick_mouse = ALT
handbrake = SPACE
aim_key = none
shoot_key = none
dpad_up = UP
dpad_down = DOWN
dpad_left = LEFT
dpad_right = RIGHT
horn = N
headlights = H
'@ -split "`r?`n"

$nomes = @('MOUSE1','MOUSE2','MOUSE3','MOUSE4','MOUSE5','WHEELUP','WHEELDOWN','BACKSPACE','TAB','ENTER','SHIFT','LSHIFT','RSHIFT',
    'CTRL','LCTRL','RCTRL','ALT','LALT','RALT','CAPSLOCK','ESC','SPACE','PAGEUP','PAGEDOWN','END','HOME','LEFT','UP','RIGHT','DOWN','INSERT','DELETE',
    'SEMICOLON','EQUALS','COMMA','MINUS','PERIOD','SLASH','GRAVE','LBRACKET','BACKSLASH','RBRACKET','QUOTE') + (0..9 | % { "NUM$_" }) + (1..12 | % { "F$_" })
# mesmos apelidos que o jogo aceita, mais o Num + e o Num - do painel (o jogo so conhece pelo numero)
$apelidos = @{ LMB = 'MOUSE1'; RMB = 'MOUSE2'; MMB = 'MOUSE3'; XBUTTON1 = 'MOUSE4'; XBUTTON2 = 'MOUSE5'; PGUP = 'PAGEUP'; PGDN = 'PAGEDOWN'; NUMADD = '0X6B'; NUMSUBTRACT = '0X6D'
    BACK = 'BACKSPACE'; RETURN = 'ENTER'; CONTROL = 'CTRL'; CAPS = 'CAPSLOCK'; ESCAPE = 'ESC'; SPACEBAR = 'SPACE'; INS = 'INSERT'; DEL = 'DELETE'; PLUS = 'EQUALS'; TILDE = 'GRAVE'; APOSTROPHE = 'QUOTE' }
function ConvertTo-Teclas([string]$v) {
    if (-not $v -or $v -match '^\s*(none|off|unbound)?\s*$') { return }
    $feitas = @()
    foreach ($t in $v -split ',') {
        $t = $t.Trim().ToUpperInvariant(); if ($apelidos.ContainsKey($t)) { $t = $apelidos[$t] }
        if ($t -and $t -notin $feitas -and ($t -match '^[A-Z0-9]$' -or $t -in $nomes -or $t -match '^0X[0-9A-F]{1,2}$')) { $feitas += $t; $t }
    }
}
function Read-Chaves([string[]]$ls) {
    # linhas repetidas do mesmo botao somam, como no jogo
    $h = [ordered]@{}
    foreach ($l in $ls) {
        $t = ($l -replace '[;#].*$', '').Trim().TrimStart([char]0xFEFF)
        if ($t -match '^([A-Za-z0-9_]+)\s*=\s*(.*)$') { $k = $Matches[1]; $v = $Matches[2].Trim(); if ($h.Contains($k) -and $k -in $botoes) { $h[$k] = $h[$k] + ', ' + $v } else { $h[$k] = $v } }
    }
    $h
}
function Set-Linha([string]$texto, [string]$chave, $valor) {
    # troca (ou poe no fim, ou tira, com $null) so a linha dessa chave; o resto do arquivo nao muda
    $feito = $false
    $ls = @(foreach ($l in ($texto.TrimEnd() -split "`r?`n")) {
            if ($l -match ('^\s*' + [regex]::Escape($chave) + '\s*=')) { if (-not $feito -and $null -ne $valor) { "$chave = $valor" }; $feito = $true } else { $l }
        })
    if (-not $feito -and $null -ne $valor) { $ls += "$chave = $valor" }
    ($ls -join $nl) + $nl
}
function Format-Teclas($ts) { $ts = @($ts | Where-Object { $_ }); if (-not $ts.Count) { return 'none' }; ($ts | ForEach-Object { if ($_.Length -gt 1) { $_.Substring(0, 1) + $_.Substring(1).ToLowerInvariant() } else { $_ } }) -join ', ' }

# botao do bindings.ini -> acoes do painel (nomes do CNF). A primeira e a principal: recebe a tecla escolhida no F10.
function Get-Mapa([bool]$novo) {
    $m = [ordered]@{
        LT = @('aim_key'); RT = @('shoot_key'); A = @('sprint', 'confirm'); B = @('reload', 'cancel'); X = @('jump', 'melee'); Y = @('enter_vehicle')
        LB = @('weapon_wheel'); RB = @('cover'); LS = @('crouch'); RS = @('look_behind'); Menu = @('menu', 'pause'); View = @('view', 'map')
        DpadUp = @('dpad_up'); DpadDown = @('dpad_down'); DpadLeft = @('dpad_left'); DpadRight = @('interact', 'dpad_right')
        MoveUp = @('move_up'); MoveDown = @('move_down'); MoveLeft = @('move_left'); MoveRight = @('move_right')
        Focus = @('focus'); Handbrake = @('handbrake'); Headlights = @('headlights'); RightStickMouse = @('right_stick_mouse'); Horn = @('horn')
    }
    # 0.7: no esquema padrao do GTA correr = A, pular = X, agachar = L3, recarregar = B (e o corpo a corpo, desarmado)
    if ($novo) { $m.A = @('crouch', 'confirm'); $m.X = @('sprint'); $m.LS = @('reload'); $m.B = @('jump', 'cancel', 'melee') }
    $m
}
$botoes = @((Get-Mapa $true).Keys)
$ajustes = @('Sensitivity', 'InvertY', 'KeyboardDriving', 'VehicleAutoCenter')
$fixo = @{ LT = 'MOUSE2'; RT = 'MOUSE1' }      # mirar e atirar do mouse, sempre junto das teclas do painel
$umaSo = @('Handbrake', 'Headlights', 'RightStickMouse', 'Horn')   # o VODKA aceita so uma tecla nesses
$cnfPadrao = Read-Chaves $txtPadrao

function ConvertTo-Bindings($cnf, [bool]$novo) {
    # o que o painel (controls.ini) manda para cada botao do jogo. Acao que nao esta no arquivo = padrao, nunca "sem tecla".
    $s = [ordered]@{}; $mapa = Get-Mapa $novo
    foreach ($b in $mapa.Keys) {
        if ($b -eq 'Horn') { continue }
        $fonte = $(if (@($mapa[$b] | Where-Object { $cnf.Contains($_) }).Count) { $cnf } else { $cnfPadrao })
        $ts = @($fixo[$b] | Where-Object { $_ })
        foreach ($a in $mapa[$b]) { foreach ($t in @(ConvertTo-Teclas $fonte[$a])) { if ($t -notin $ts) { $ts += $t } } }
        # nao podem ficar sem nada
        if (-not $ts.Count -and $b -in 'Menu', 'MoveUp', 'MoveDown', 'MoveLeft', 'MoveRight') { $ts = @(ConvertTo-Teclas $cnfPadrao[$mapa[$b][0]]) }
        if ($b -in $umaSo -and $ts.Count -gt 1) { $ts = @($ts[0]) }
        $s[$b] = Format-Teclas $ts
    }
    # Buzina (0.7): so se a tecla nao fizer outra coisa (o VODKA tira a buzina de quem ja tem acao: E sairia do carro)
    if ($novo -and $cnf.Contains('horn')) {
        $hb = @(ConvertTo-Teclas $cnf['horn']) | Select-Object -First 1
        $usadas = @(foreach ($k in $s.Keys) { ConvertTo-Teclas $s[$k] })
        if ($hb -and $hb -notin $usadas -and $hb -notin 'G', 'X', 'CTRL', 'Q', 'E') { $s['Horn'] = Format-Teclas $hb }
    }
    $sens = 1.0; try { $sens = [double]::Parse(($cnf['sensitivity'] -replace ',', '.'), $inv) } catch {}
    if ($sens -le 0) { $sens = 1.0 }
    $s['Sensitivity'] = (0.135 * $sens).ToString('0.####', $inv)
    $s['InvertY'] = $(if ($cnf['invert_y'] -match '^(1|on|true|yes)$') { '1' } else { '0' })
    $s['KeyboardDriving'] = $(if ($cnf['keyboard_driving'] -match '^(0|off|false|no)$') { '0' } else { '1' })
    $s['VehicleAutoCenter'] = $(if ($cnf['vehicle_auto_center'] -eq '0') { 'off' } else { 'auto' })
    $s
}
function Test-Igual([string]$k, $a, $b) {
    if ($null -eq $a -or $null -eq $b) { return ($null -eq $a -and $null -eq $b) }
    if ($k -eq 'Sensitivity') { try { return [math]::Abs([double]::Parse($a, $inv) - [double]::Parse($b, $inv)) -lt 0.0003 } catch { return $a -eq $b } }
    if ($k -in $ajustes) { return $a.Trim() -eq $b.Trim() }
    ((@(ConvertTo-Teclas $a) | Sort-Object) -join ',') -eq ((@(ConvertTo-Teclas $b) | Sort-Object) -join ',')
}
function Copy-ParaPainel([string]$k, [string]$valor, [bool]$novo) {
    # F10 -> painel: poe no controls.ini (em memoria) o que esta no bindings.ini
    switch ($k) {
        'Sensitivity' { try { $script:txtC = Set-Linha $script:txtC 'sensitivity' ([double]::Parse($valor, $inv) / 0.135).ToString('0.####', $inv) } catch {}; return }
        'InvertY' { $script:txtC = Set-Linha $script:txtC 'invert_y' $(if ($valor -match '^(1|on|true|yes)$') { '1' } else { '0' }); return }
        'KeyboardDriving' { $script:txtC = Set-Linha $script:txtC 'keyboard_driving' $(if ($valor -match '^(0|off|false|no)$') { '0' } else { '1' }); return }
        'VehicleAutoCenter' { $script:txtC = Set-Linha $script:txtC 'vehicle_auto_center' $(if ($valor -match '^(0|off|false|no|never)$') { '0' } else { '1' }); return }
    }
    $acoes = (Get-Mapa $novo)[$k]; $teclas = @(ConvertTo-Teclas $valor | Where-Object { $_ -ne $fixo[$k] })
    $cnf = Read-Chaves ($script:txtC -split "`r?`n"); $restam = $teclas
    # as outras acoes do mesmo botao ficam com as teclas que ja eram delas; a principal leva o resto
    foreach ($a in @($acoes | Select-Object -Skip 1)) {
        $minhas = @(ConvertTo-Teclas $cnf[$a] | Where-Object { $_ -in $teclas })
        $restam = @($restam | Where-Object { $_ -notin $minhas })
        if ($cnf.Contains($a) -or $minhas.Count) { $script:txtC = Set-Linha $script:txtC $a $(if ($minhas.Count) { $minhas -join ', ' } else { 'none' }) }
    }
    $script:txtC = Set-Linha $script:txtC $acoes[0] $(if ($restam.Count) { $restam -join ', ' } else { 'none' })
}
function Save-Historico {
    # guarda o bindings.ini de agora, se ainda nao houver um igual guardado
    if (-not (Test-Path $bindings)) { return }
    try {
        $dir = Join-Path $Pasta 'teclas-backup'; New-Item -ItemType Directory -Force $dir | Out-Null
        $h = (Get-FileHash $bindings).Hash
        $tem = @(Get-ChildItem $dir -Filter '*.ini' | Sort-Object Name -Descending)
        if (@($tem | Where-Object { (Get-FileHash $_.FullName).Hash -eq $h }).Count) { return }
        Copy-Item $bindings (Join-Path $dir ((Get-Item $bindings).LastWriteTime.ToString('yyyyMMdd-HHmmss') + '-' + $h.Substring(0, 6) + '.ini'))
        $tem | Select-Object -Skip 19 | Remove-Item -Force
    } catch {}
}
function Write-Bindings([string]$texto) {
    if (Test-Path $bindings) { Copy-Item $bindings "$bindings.bak" -Force }
    [IO.File]::WriteAllText("$bindings.novo", $texto, $utf8)
    Move-Item "$bindings.novo" $bindings -Force
}

Save-Historico
$tudoDoJogo = $false
if ($Usar) { Write-Bindings ([IO.File]::ReadAllText($Usar)); Remove-Item $base -Force -ErrorAction SilentlyContinue; $tudoDoJogo = $true }
if ($Padrao) {
    if (Test-Path $controls) { Copy-Item $controls "$controls.bak" -Force }
    [IO.File]::WriteAllText($controls, ($txtPadrao -join $nl) + $nl, $utf8); $Forcar = $true
}

$atual = $(if (Test-Path $bindings) { [IO.File]::ReadAllText($bindings).TrimStart([char]0xFEFF) } else { '' })
$temC = Test-Path $controls
if (-not $temC -and -not $atual -and -not $SoPuxar) { return $modo }      # nada ainda: o proprio jogo cria o padrao dele
# sem controls.ini o painel comeca pelo que esta no jogo (nunca por um arquivo com uma tecla so)
$txtAntes = $(if ($temC) { [IO.File]::ReadAllText($controls).TrimStart([char]0xFEFF) } else { '' })
$txtC = $(if ($temC) { $txtAntes } else { ($txtPadrao -join $nl) + $nl })
if (-not $temC -and $atual) { $tudoDoJogo = $true }
# controls.ini pela metade (launcher antigo): completa com o padrao, para o painel nao mostrar acao vazia
$lidoC = Read-Chaves ($txtC -split "`r?`n"); $mapaC = Get-Mapa $true
foreach ($b in $mapaC.Keys) { if ($b -ne 'Horn' -and -not @($mapaC[$b] | Where-Object { $lidoC.Contains($_) }).Count) { foreach ($a in $mapaC[$b]) { $txtC = Set-Linha $txtC $a $cnfPadrao[$a] } } }

# formato do arquivo que esta la: so e o antigo se foi o launcher que escreveu assim
$nosso07 = $atual.Contains('# formato do VODKA 0.7')
$temAuto = $atual -match '(?m)^[ \t]*Auto_?Pad_?Layout[ \t]*='
$fmtNovo = $(if ($nosso07 -or $temAuto) { $true } elseif ($atual.Contains('# Gerado pelo DGTA Launcher')) { $false } else { $v07 })
# o programa conhece o AutoPadLayout? (VODKA 0.7.1+; o DarlingLucia 2.4 nao)
$conheceAuto = $temAuto
if ($v07 -and -not $temAuto -and -not $SoPuxar) {
    try { $conheceAuto = [Text.Encoding]::GetEncoding(28591).GetString([IO.File]::ReadAllBytes((Join-Path $Pasta 'bin\larp.exe'))).IndexOf('AutoPadLayout', [StringComparison]::Ordinal) -ge 0 } catch {}
}

$meu = Read-Chaves ($atual -split "`r?`n")
$velho = $(if ((Test-Path $base) -and $fmtNovo -eq $v07) { Read-Chaves ([IO.File]::ReadAllLines($base)) } else { $null })
$daFabrica = ConvertTo-Bindings $cnfPadrao $fmtNovo
$exemplo = $(if (Test-Path "$Pasta\controls.example.ini") { ConvertTo-Bindings (Read-Chaves ([IO.File]::ReadAllLines("$Pasta\controls.example.ini"))) $fmtNovo } else { $daFabrica })
$painel = ConvertTo-Bindings (Read-Chaves ($txtC -split "`r?`n")) $fmtNovo
$todas = @($botoes) + $ajustes
$doPainel = @()      # mudou no painel: vai para o bindings.ini
if ($atual -and -not $Forcar) {
    foreach ($k in $todas) {
        if (Test-Igual $k $meu[$k] $painel[$k]) { continue }
        if ($tudoDoJogo) { $jogoMudou = $true }
        elseif ($velho) { $jogoMudou = (Test-Igual $k $painel[$k] $velho[$k]) }        # os dois mudaram: vale o painel
        else { $jogoMudou = $meu.Contains($k) -and -not (Test-Igual $k $meu[$k] $daFabrica[$k]) -and -not (Test-Igual $k $meu[$k] $exemplo[$k]) }
        if ($jogoMudou) { if ($meu.Contains($k)) { Copy-ParaPainel $k $meu[$k] $fmtNovo } } else { $doPainel += $k }
    }
    if ($txtC -ne $txtAntes) { [IO.File]::WriteAllText($controls, $txtC, $utf8) }
} elseif (-not $temC) { [IO.File]::WriteAllText($controls, $txtC, $utf8) }
$painel = ConvertTo-Bindings (Read-Chaves ($txtC -split "`r?`n")) $v07

if ($SoPuxar) {
    # so o painel foi atualizado. O que o painel ainda deve ao jogo continua pendente na base.
    if ($atual -and $fmtNovo -eq $v07) {
        $b = foreach ($k in $todas) { $v = $(if ($k -in $doPainel) { if ($velho) { $velho[$k] } else { $meu[$k] } } else { $painel[$k] }); if ($null -ne $v) { "$k = $v" } }
        [IO.File]::WriteAllLines($base, [string[]]@($b), $utf8)
    }
    return $modo
}

$linhaBase = @(foreach ($k in $todas) { if ($null -ne $painel[$k]) { "$k = $($painel[$k])" } })
if ($atual -and -not $Forcar -and $fmtNovo -eq $v07) {
    $texto = $atual
    foreach ($k in $doPainel) { $texto = Set-Linha $texto $k $painel[$k] }
    if ($nosso07 -and -not $temAuto -and $conheceAuto) { $texto = Set-Linha $texto 'AutoPadLayout' '1' }
} else {
    # arquivo novo, volta ao padrao ou troca de formato (0.6 <-> 0.7)
    $sai = [ordered]@{
        Sensitivity = $painel['Sensitivity']; NativeAim = '1'; AimSensitivity = '0.0015'; InvertY = $painel['InvertY']; MenuMouse = '1'; Prompts = 'auto'
        KeyboardDriving = $painel['KeyboardDriving']; VehicleAutoCenter = $painel['VehicleAutoCenter']; NativeActions = '1'; WheelWeaponSwitch = '1'
        QuickThrow = 'G'; SwitchShoulder = 'X'; Dive = 'Ctrl'; VehicleAim = 'Mouse2'; AircraftYawLeft = 'Q'; AircraftYawRight = 'E'
        Sprint = 'none'; SprintMode = 'tap'; LookUp = 'I'; LookDown = 'K'; LookLeft = 'J'; LookRight = 'L'
    }
    if (-not $Forcar) { foreach ($k in $meu.Keys) { if ($k -notin $todas) { $sai[$k] = $meu[$k] } } }     # o resto do F10 continua
    foreach ($k in $botoes) { if ($null -ne $painel[$k]) { $sai[$k] = $painel[$k] } }
    if ($v07 -and $conheceAuto) { $sai['AutoPadLayout'] = '1' }
    $texto = (@('# Teclado e mouse. Pode mudar no painel Controles do DGTA Launcher ou no F10 -> Controls do jogo: um acompanha o outro.'
            '# Gerado pelo DGTA Launcher a partir do controls.ini.', $(if ($v07) { $marca } else { $marcaVelha })) + @($sai.Keys | ForEach-Object { "$_ = $($sai[$_])" })) -join $nl
    $texto += $nl
}
if ($texto -ne $atual) { Write-Bindings $texto; Save-Historico }
[IO.File]::WriteAllLines($base, [string[]]$linhaBase, $utf8)
return $modo
