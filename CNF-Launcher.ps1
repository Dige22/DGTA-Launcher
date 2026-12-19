# DGTA Launcher: tempo de jogo, modos de inicio e limpeza de RAM antes de abrir o jogo.
# Aberto pelo Abrir-Launcher.vbs (sem janela preta). Ao clicar em Jogar: limpa a RAM, fecha os
# aplicativos do modo escolhido, abre o jogo pelo vigia.exe e fecha sozinho.
param([switch]$PosSessao, [string]$Captura, [string]$PastaDados, [string]$CapturaPainel, [switch]$ModoTv, [switch]$SemIntro)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

# Identidade propria na barra de tarefas: sem isso o Windows agrupa a janela no PowerShell e mostra o icone dele.
try {
    Add-Type -Namespace DGTA -Name Shell -MemberDefinition '[DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern int SetCurrentProcessExplicitAppUserModelID(string id);'
    [void][DGTA.Shell]::SetCurrentProcessExplicitAppUserModelID('DGTA.Launcher')
} catch {}

$mutex = New-Object System.Threading.Mutex($false, 'CNFLauncherUI')
# Pedido de modo TV (atalho): se o launcher ja esta aberto, avisa ele e sai; o tv.ps1 escuta este evento.
$tvPedido = New-Object System.Threading.EventWaitHandle($false, 'AutoReset', 'CNFLauncherModoTv')
if (-not $Captura -and -not $mutex.WaitOne(0)) { if ($ModoTv) { [void]$tvPedido.Set() }; exit }


# ---------- Caminhos ----------
$Raiz      = $PSScriptRoot
$DadosRaiz = if ($PastaDados) { $PastaDados } else { Join-Path $Raiz 'dados' }
# Usa sempre a versao mais nova do CNF instalada em C:\Jogos (CNF-Larp-vX.Y.Z), para nao precisar editar a cada atualizacao.
$CnfDir    = 'C:\Jogos\CNF-Larp-v1.2.3'
try {
    $maisNova = Get-ChildItem 'C:\Jogos' -Directory -Filter 'CNF-Larp-v*' |
        Where-Object { Test-Path (Join-Path $_.FullName 'bin\launch.ps1') } |
        Sort-Object { try { [version](($_.Name -replace '^CNF-Larp-v', '') -replace '[^0-9.].*$', '') } catch { [version]'0.0' } } -Descending |
        Select-Object -First 1
    if ($maisNova) { $CnfDir = $maisNova.FullName }
} catch {}
# Motor: VODKA (padrao, C:\Jogos\VODKA) ou DarlingLucia (C:\Jogos\DARLING), os dois no mesmo formato de pasta
# (bin\larp.exe, bin\launch.ps1, data\, cache\). O CNF saiu do launcher em 14/12/2026 ($CnfDir so fica para o
# historico e para o painel de atualizacao do CNF, que nao aparece mais). Cada motor tem pasta, saves e dados do
# launcher (config, historico) proprios: dados\vodka e dados\darling. Trocar reinicia o launcher.
$VodkaDir   = 'C:\Jogos\VODKA'
$DarlingDir = 'C:\Jogos\DARLING'
# DGelo: VODKA compilado por nos com a correcao de memoria da placa (skuza-oss/vodka, proposta 2155). So aparece se a pasta
# existir (botao "Instalar DGelo" para quem tem o VODKA 0.7.3 ou mais novo). Versoes novas saem nas Releases do launcher (tag dgelo-v...) e
# instalam pelo painel Atualizacoes, com o mesmo atualizar-vodka.ps1 (codigo em C:\Jogos\DGELO-codigo).
$DgeloDir   = 'C:\Jogos\DGELO'
$NomesMotor = @{ cnf = 'CNF'; vodka = 'VODKA'; darling = 'DARLINGLUCIA'; dgelo = 'DGELO'; whiskey = 'WHISKEY' }   # cnf/whiskey: so para o historico antigo
$MotorFile = Join-Path $DadosRaiz 'motor.txt'
$Motor     = 'vodka'
try {
    $mt = (Get-Content $MotorFile -TotalCount 1 -ErrorAction Stop).Trim()
    if ($mt -in 'vodka', 'darling', 'dgelo' -and (Test-Path (Join-Path $(switch ($mt) { 'darling' { $DarlingDir } 'dgelo' { $DgeloDir } default { $VodkaDir } }) 'bin\launch.ps1'))) { $Motor = $mt }
} catch {}
$TipoVodka = $true     # VODKA e DarlingLucia: mesmo formato de pasta, mesmas opcoes e o mesmo atualizador
$JogoDir   = switch ($Motor) { 'darling' { $DarlingDir } 'dgelo' { $DgeloDir } default { $VodkaDir } }
$Dados     = if ($TipoVodka) { Join-Path $DadosRaiz $Motor } else { $DadosRaiz }
$Limpar    = Join-Path $Raiz 'limpar-ram-launcher.ps1'
$Vigia     = Join-Path $Raiz 'vigia.exe'
$Vbs       = Join-Path $Raiz 'Abrir-Launcher.vbs'
$CfgFile   = Join-Path $Dados 'config.json'
$SessFile  = Join-Path $Dados 'sessoes.jsonl'
$AtualFile = Join-Path $Dados 'sessao-atual.json'
$ErroFile  = Join-Path $Dados 'ultimo-erro.txt'
$LogFile   = Join-Path $JogoDir 'logs\play.log'
$DiagFile  = Join-Path $Dados 'diagnosticos.jsonl'
$DiagScript = Join-Path $Raiz 'diagnostico.ps1'
$EntradaIni = Join-Path $JogoDir 'data\7952987A\menu_style.ini'     # opcoes do menu do CNF (inclui o modo de entrada)
$AtalhosIni = Join-Path $JogoDir 'atalhos-controle.ini'             # atalhos do D-pad (controle-f7.ps1)
$ControlsIni = Join-Path $JogoDir 'controls.ini'                    # teclado e mouse do CNF
$ControlsEx  = Join-Path $JogoDir 'controls.example.ini'
$GraficosIni = Join-Path $JogoDir 'data\7952987A\settings.ini'           # opcoes graficas do CNF (as mesmas do F10)
$OptionsIni  = Join-Path $JogoDir 'options.ini'
# O painel Atualizacoes segue o motor escolhido: CNF (atualizar-cnf.ps1, dados\) ou VODKA (atualizar-vodka.ps1, dados\vodka).
$NomeUpd   = $NomesMotor[$Motor]
$UpdScript = Join-Path $Raiz $(if ($TipoVodka) { 'atualizar-vodka.ps1' } else { 'atualizar-cnf.ps1' })   # o do VODKA tambem atualiza o Darling (-Motor darling)
$UpdDados  = if ($TipoVodka) { $Dados } else { $DadosRaiz }
$UpdStatus = Join-Path $UpdDados 'atualizacao-status.json'
$UpdInfo   = Join-Path $UpdDados 'atualizacao-info.json'
$LUpdScript = Join-Path $Raiz 'atualizar-launcher.ps1'               # atualiza o proprio launcher pelo GitHub
$LUpdStatus = Join-Path $DadosRaiz 'launcher-upd-status.json'
$LUpdInfo   = Join-Path $DadosRaiz 'launcher-upd-info.json'
$LUpdVersao = Join-Path $DadosRaiz 'launcher-versao.txt'
New-Item -ItemType Directory -Force $Dados | Out-Null
# Primeira vez no VODKA: comeca com as mesmas escolhas do launcher do CNF (so a config, nao o historico).
# No Darling: comeca com as escolhas do VODKA (os dois sao do mesmo tipo).
$cfgOrigem = Join-Path $DadosRaiz 'config.json'
if ($Motor -in 'darling', 'dgelo' -and (Test-Path (Join-Path $DadosRaiz 'vodka\config.json'))) { $cfgOrigem = Join-Path $DadosRaiz 'vodka\config.json' }
if ($Dados -ne $DadosRaiz -and -not (Test-Path (Join-Path $Dados 'config.json')) -and (Test-Path $cfgOrigem)) {
    Copy-Item $cfgOrigem (Join-Path $Dados 'config.json')
}
function Get-NomeMotor {
    if ($TipoVodka) { $v = ''; try { $v = (Get-Content (Join-Path $JogoDir 'VERSAO.txt') -TotalCount 1).Trim() } catch {}; return "$($NomesMotor[$Motor]) $v".Trim() }
    'CNF ' + ((Split-Path $CnfDir -Leaf) -replace '^CNF-Larp-', '')
}
$GameDir = 'C:\Jogos\GTA6.Xbox.v1.0.2.1'
try { $GameDir = (Get-Content (Join-Path $JogoDir 'game-dir.txt') -TotalCount 1).Trim() } catch {}
# Abertura com som (intro.ps1): comeca ja, enquanto o resto carrega. Nao toca ao voltar do jogo nem ao trocar de motor.
try { . (Join-Path $Raiz 'intro.ps1'); if (-not $Captura -and -not $PosSessao -and -not $SemIntro) { Start-Intro } } catch {}

$Perfis = [ordered]@{ 'series-s-nvidia' = 'Series S • NVIDIA'; 'series-s' = 'Series S'; 'series-x' = 'Series X' }
$Modos  = @{ 1 = 'Normal'; 2 = 'Fechar tudo'; 3 = 'Fechar tudo, menos RivaTuner e Afterburner' }
$Entradas = [ordered]@{ 'auto' = 'Automático'; 'pad' = 'Controle'; 'mnk' = 'PC (teclado e mouse)' }
$EntradasDica = @{
    'auto' = 'Controle e teclado/mouse funcionam juntos (padrão do CNF).'
    'pad'  = 'Só o controle: o jogo ignora teclado e mouse.'
    'mnk'  = 'Só teclado e mouse.'
}
$AcoesPad = [ordered]@{
    'NADA' = 'Nada'; 'F7' = 'Primeira pessoa (F7)'; 'F10' = 'Menu do jogo (F10)'; 'ALT+ENTER' = 'Tela cheia / janela (Alt+Enter)'
    'F9' = 'Painel de FPS (F9 no VODKA, F3 no DarlingLucia)'; 'F8' = 'Câmera do veículo (F8)'; 'ESC' = 'Esc'; 'PRINT' = 'Captura de tela (Print Screen)'
}
$Direcoes = [ordered]@{ 'cima' = 'D-pad cima'; 'baixo' = 'D-pad baixo'; 'esquerda' = 'D-pad esquerda'; 'direita' = 'D-pad direita' }
$AcoesTeclado = [ordered]@{
    'move_up' = 'Andar para frente'; 'move_down' = 'Andar para trás'; 'move_left' = 'Andar para a esquerda'; 'move_right' = 'Andar para a direita'
    # Os nomes do controls.ini sao de botoes de controle, nao do que o jogo faz: no CNF, "crouch" corre,
    # "sprint" pula, "reload" agacha e "jump" recarrega (ver comentario do controls.example.ini).
    'crouch' = 'Correr'; 'sprint' = 'Pular'; 'reload' = 'Agachar / furtivo'; 'walk' = 'Andar devagar (segurar)'
    'enter_vehicle' = 'Entrar / sair do veículo'; 'interact' = 'Interagir'; 'jump' = 'Recarregar'; 'melee' = 'Corpo a corpo'
    'handbrake' = 'Freio de mão (no carro)'; 'horn' = 'Buzina (no carro)'; 'headlights' = 'Faróis (no carro)'; 'radio_wheel' = 'Rádio (no carro)'
    'cover' = 'Cobertura'; 'weapon_wheel' = 'Roda de armas'; 'aim_key' = 'Mirar (além do botão direito)'; 'shoot_key' = 'Atirar (além do botão esquerdo)'
    'look_behind' = 'Olhar para trás'; 'focus' = 'Foco / especial'; 'view' = 'Trocar câmera'; 'map' = 'Mapa'
    'menu' = 'Menu'; 'pause' = 'Pausa'; 'confirm' = 'Confirmar'; 'cancel' = 'Voltar'
    'dpad_up' = 'D-pad cima'; 'dpad_down' = 'D-pad baixo'; 'dpad_left' = 'D-pad esquerda'; 'dpad_right' = 'D-pad direita'
}

# ---------- Configuracao ----------
$cfg = @{ modo = 1; perfil = 'series-s-nvidia'; lembrete = 120; reabrir = $true; controle = $true; fundo = ''; auto_baixar = $true; ultima_busca = ''; ultima_busca_launcher = ''; janelona = $true; fechar_joy = $true }
if (Test-Path $CfgFile) {
    try {
        $lido = Get-Content $CfgFile -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($k in @($cfg.Keys)) { if ($null -ne $lido.$k) { $cfg[$k] = $lido.$k } }
    } catch {}
}
function Save-Config { $cfg | ConvertTo-Json | Set-Content $CfgFile -Encoding UTF8 }

# ---------- Sessoes ----------
function ConvertTo-Data($v) {
    if ($v -is [datetime]) { return $v }
    return [datetime]::Parse([string]$v, [Globalization.CultureInfo]::InvariantCulture)
}
# Tempo de jogo e historico sao dos dois motores juntos: CNF em dados\, VODKA em dados\vodka (cada sessao sabe de qual veio).
$SessArquivos = [ordered]@{ cnf = (Join-Path $DadosRaiz 'sessoes.jsonl'); vodka = (Join-Path $DadosRaiz 'vodka\sessoes.jsonl'); darling = (Join-Path $DadosRaiz 'darling\sessoes.jsonl'); dgelo = (Join-Path $DadosRaiz 'dgelo\sessoes.jsonl') }
$DiagArquivos = @((Join-Path $DadosRaiz 'diagnosticos.jsonl'), (Join-Path $DadosRaiz 'vodka\diagnosticos.jsonl'), (Join-Path $DadosRaiz 'darling\diagnosticos.jsonl'), (Join-Path $DadosRaiz 'dgelo\diagnosticos.jsonl'))
function Read-Sessoes {
    $lista = foreach ($mo in $SessArquivos.Keys) {
        $arq = $SessArquivos[$mo]
        if (-not (Test-Path $arq)) { continue }
        foreach ($l in Get-Content $arq -Encoding UTF8) {
            if (-not $l.Trim()) { continue }
            try {
                $o = $l | ConvertFrom-Json
                [pscustomobject]@{ Inicio = ConvertTo-Data $o.inicio; Segundos = [int]$o.segundos; Perfil = $o.perfil; Modo = $o.modo; Motor = $mo }
            } catch {}
        }
    }
    return @($lista | Sort-Object Inicio)
}
function Format-Dur([double]$seg, [switch]$Curto) {
    $t = [TimeSpan]::FromSeconds($seg)
    $h = [math]::Floor($t.TotalHours)
    if ($h -gt 0) { if ($Curto) { return '{0}h{1:00}' -f $h, $t.Minutes } return '{0}h {1:00}min' -f $h, $t.Minutes }
    if ($t.TotalMinutes -ge 1) { return '{0}min' -f [math]::Floor($t.TotalMinutes) }
    return '{0}s' -f [math]::Floor($t.TotalSeconds)
}
function Format-Quando([datetime]$d) {
    $dias = ((Get-Date).Date - $d.Date).Days
    if ($dias -eq 0) { return 'hoje às ' + $d.ToString('HH:mm') }
    if ($dias -eq 1) { return 'ontem às ' + $d.ToString('HH:mm') }
    if ($dias -lt 30) { return "há $dias dias" }
    return 'em ' + $d.ToString('dd/MM/yyyy')
}

# ---------- Janela ----------
[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="DGTA Launcher" Width="1200" Height="820" WindowStartupLocation="CenterScreen"
        WindowStyle="None" ResizeMode="CanMinimize" Background="#0E0718" Foreground="White"
        FontFamily="Segoe UI" BorderBrush="#40FFFFFF" BorderThickness="1"
        UseLayoutRounding="True" SnapsToDevicePixels="True">
  <Window.Resources>
    <LinearGradientBrush x:Key="Accent" StartPoint="0,0" EndPoint="1,1">
      <GradientStop Color="#FF2E88" Offset="0"/>
      <GradientStop Color="#FF9F43" Offset="1"/>
    </LinearGradientBrush>
    <SolidColorBrush x:Key="Muted" Color="#B9A8D0"/>

    <Style x:Key="Card" TargetType="Border">
      <Setter Property="Background" Value="#B8160C26"/>
      <Setter Property="BorderBrush" Value="#30FFFFFF"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="14"/>
      <Setter Property="Padding" Value="18,12"/>
    </Style>
    <Style x:Key="Label" TargetType="TextBlock">
      <Setter Property="Foreground" Value="{StaticResource Muted}"/>
      <Setter Property="FontSize" Value="11"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
    </Style>
    <Style x:Key="Valor" TargetType="TextBlock">
      <Setter Property="FontSize" Value="26"/>
      <Setter Property="FontWeight" Value="Bold"/>
      <Setter Property="Margin" Value="0,3,0,0"/>
    </Style>
    <Style x:Key="Sub" TargetType="TextBlock">
      <Setter Property="Foreground" Value="{StaticResource Muted}"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Margin" Value="0,2,0,0"/>
    </Style>

    <Style x:Key="ModoCard" TargetType="RadioButton">
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Margin" Value="0,0,10,0"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="b" Background="#70160C26" BorderBrush="#30FFFFFF" BorderThickness="2" CornerRadius="12" Padding="14,12">
              <ContentPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="b" Property="Background" Value="#A0261640"/>
              </Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="b" Property="BorderBrush" Value="{StaticResource Accent}"/>
                <Setter TargetName="b" Property="Background" Value="#D02A1238"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Pilula" TargetType="RadioButton">
      <Setter Property="Foreground" Value="#E0D6EE"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Margin" Value="0,0,6,6"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="b" Background="#26FFFFFF" CornerRadius="13" Padding="12,5">
              <ContentPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="b" Property="Background" Value="#40FFFFFF"/>
              </Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="b" Property="Background" Value="{StaticResource Accent}"/>
                <Setter Property="Foreground" Value="White"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Chave" TargetType="CheckBox">
      <Setter Property="Foreground" Value="#E0D6EE"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <StackPanel Orientation="Horizontal" Background="Transparent">
              <Border x:Name="trilho" Width="38" Height="21" CornerRadius="10.5" Background="#40FFFFFF">
                <Ellipse x:Name="bola" Width="15" Height="15" Margin="3,0" Fill="White" HorizontalAlignment="Left"/>
              </Border>
              <ContentPresenter Margin="10,0,0,0" VerticalAlignment="Center"/>
            </StackPanel>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="trilho" Property="Background" Value="{StaticResource Accent}"/>
                <Setter TargetName="bola" Property="HorizontalAlignment" Value="Right"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Link" TargetType="Button">
      <Setter Property="Foreground" Value="{StaticResource Muted}"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="Transparent" CornerRadius="8" Padding="10,6">
              <ContentPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="b" Property="Background" Value="#26FFFFFF"/>
                <Setter Property="Foreground" Value="White"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Jogar" TargetType="Button">
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="{StaticResource Accent}" CornerRadius="16">
              <Border.Effect>
                <DropShadowEffect x:Name="sombra" Color="#FF2E88" BlurRadius="28" ShadowDepth="0" Opacity="0.45"/>
              </Border.Effect>
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="b" Property="Effect">
                  <Setter.Value>
                    <DropShadowEffect Color="#FF6A6A" BlurRadius="40" ShadowDepth="0" Opacity="0.8"/>
                  </Setter.Value>
                </Setter>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="b" Property="Opacity" Value="0.85"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter TargetName="b" Property="Background" Value="#40FFFFFF"/>
                <Setter TargetName="b" Property="Effect" Value="{x:Null}"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Seletor" TargetType="Button">
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FontSize" Value="12.5"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="#26FFFFFF" BorderBrush="#30FFFFFF" BorderThickness="1" CornerRadius="8" Padding="10,5">
              <ContentPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="b" Property="Background" Value="#40FFFFFF"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter TargetName="b" Property="Opacity" Value="0.4"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <Viewbox x:Name="Escala" Stretch="Uniform">
  <Grid x:Name="Raiz" Width="1198" Height="818">
    <Image x:Name="Fundo" Stretch="UniformToFill" HorizontalAlignment="Center" VerticalAlignment="Center"/>
    <Rectangle>
      <Rectangle.Fill>
        <LinearGradientBrush StartPoint="0,0" EndPoint="1,0">
          <GradientStop Color="#F50E0718" Offset="0"/>
          <GradientStop Color="#C80E0718" Offset="0.40"/>
          <GradientStop Color="#400E0718" Offset="0.70"/>
          <GradientStop Color="#A00E0718" Offset="1"/>
        </LinearGradientBrush>
      </Rectangle.Fill>
    </Rectangle>
    <Rectangle>
      <Rectangle.Fill>
        <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
          <GradientStop Color="#B00E0718" Offset="0"/>
          <GradientStop Color="#000E0718" Offset="0.14"/>
          <GradientStop Color="#000E0718" Offset="0.55"/>
          <GradientStop Color="#F50E0718" Offset="0.78"/>
        </LinearGradientBrush>
      </Rectangle.Fill>
    </Rectangle>

    <Grid>
      <Grid.RowDefinitions>
        <RowDefinition Height="60"/>
        <RowDefinition Height="*"/>
        <RowDefinition Height="Auto"/>
      </Grid.RowDefinitions>

      <!-- Cabecalho -->
      <Grid x:Name="Cabecalho" Grid.Row="0" Background="Transparent" Margin="24,0,12,0">
        <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
          <Border Width="34" Height="34" CornerRadius="9">
            <Border.Background>
              <ImageBrush x:Name="Logo" Stretch="UniformToFill"/>
            </Border.Background>
          </Border>
          <TextBlock Text="DGTA LAUNCHER" FontSize="15" FontWeight="Bold" Margin="12,0,0,0" VerticalAlignment="Center"/>
          <Border Background="#30FFFFFF" CornerRadius="6" Padding="8,2" Margin="12,0,0,0" VerticalAlignment="Center">
            <TextBlock x:Name="TxtPerfilTopo" Text="Series S" FontSize="11" Foreground="#E0D6EE"/>
          </Border>
        </StackPanel>
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
          <Button x:Name="BtnPasta" Style="{StaticResource Link}" Content="Pasta do jogo"/>
          <Button x:Name="BtnSaves" Style="{StaticResource Link}" Content="Saves"/>
          <Button x:Name="BtnAtualizar" Style="{StaticResource Link}">
            <StackPanel Orientation="Horizontal">
              <TextBlock Text="Atualizações"/>
              <Ellipse x:Name="PontoAtualizar" Width="8" Height="8" Fill="#3DDC84" Margin="6,1,0,0" VerticalAlignment="Center" Visibility="Collapsed"/>
            </StackPanel>
          </Button>
          <Button x:Name="BtnGraficos" Style="{StaticResource Link}" Content="Gráficos"/>
          <Button x:Name="BtnControles" Style="{StaticResource Link}" Content="Controles"/>
          <Button x:Name="BtnLog" Style="{StaticResource Link}" Content="Log"/>
          <Button x:Name="BtnFundo" Style="{StaticResource Link}" Content="Trocar fundo"/>
          <Button x:Name="BtnMin" Style="{StaticResource Link}" Margin="12,0,0,0" FontSize="14" Width="40">
            <TextBlock Text="&#xE921;" FontFamily="Segoe MDL2 Assets" FontSize="11" HorizontalAlignment="Center"/>
          </Button>
          <Button x:Name="BtnMax" Style="{StaticResource Link}" Width="40">
            <TextBlock x:Name="IcoMax" Text="&#xE922;" FontFamily="Segoe MDL2 Assets" FontSize="11" HorizontalAlignment="Center"/>
          </Button>
          <Button x:Name="BtnFechar" Style="{StaticResource Link}" Width="40">
            <TextBlock Text="&#xE8BB;" FontFamily="Segoe MDL2 Assets" FontSize="11" HorizontalAlignment="Center"/>
          </Button>
        </StackPanel>
      </Grid>

      <!-- Conteudo -->
      <Grid Grid.Row="1" Margin="24,4,24,14">
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="450"/>
          <ColumnDefinition Width="*"/>
          <ColumnDefinition Width="320"/>
        </Grid.ColumnDefinitions>

        <StackPanel Grid.Column="0">
          <StackPanel Orientation="Horizontal" Margin="0,0,0,2" ToolTip="Trocar o motor reinicia o launcher. Cada um tem seus saves, cache e configurações.">
            <TextBlock Text="MOTOR" Style="{StaticResource Label}" VerticalAlignment="Center" Margin="0,0,10,6"/>
            <RadioButton x:Name="MotorCnf" Style="{StaticResource Pilula}" GroupName="motor" Content="CNF" Visibility="Collapsed"/>
            <RadioButton x:Name="MotorVodka" Style="{StaticResource Pilula}" GroupName="motor" Content="VODKA"/>
            <RadioButton x:Name="MotorDarling" Style="{StaticResource Pilula}" GroupName="motor" Content="DARLINGLUCIA" ToolTip="DarlingLucia (github.com/Praisser/DarlingLucia): feito a partir do larp e do VODKA, com ajustes de desempenho."/>
            <RadioButton x:Name="MotorDgelo" Style="{StaticResource Pilula}" GroupName="motor" Content="DGELO" Visibility="Collapsed" ToolTip="DGelo: o VODKA com uma correção que reaproveita a memória da placa em vez de só acumular. Experimental."/>
            <Button x:Name="BtnInstalarVodka" Style="{StaticResource Link}" Content="Instalar VODKA" VerticalAlignment="Center" Margin="2,0,0,6" Visibility="Collapsed" ToolTip="Baixa o VODKA e deixa pronto, com a pasta do jogo, os controles e os saves do CNF"/>
            <Button x:Name="BtnInstalarDgelo" Style="{StaticResource Link}" Content="Instalar DGelo" VerticalAlignment="Center" Margin="12,0,0,6" Visibility="Collapsed" ToolTip="DGelo (experimental): o VODKA com uma correção na memória da placa. Aproveita os shaders, os saves e os controles do seu VODKA."/>
          </StackPanel>
          <TextBlock Text="Grand Theft Auto VI" FontSize="32" FontWeight="Black"/>
          <TextBlock x:Name="TxtSubtitulo" Text="Build de Xbox Series rodando no PC" Style="{StaticResource Sub}" FontSize="13" Margin="0,0,0,12"/>
          <Border x:Name="CardSave" Style="{StaticResource Card}" Margin="0,0,0,12" Padding="16,9" Cursor="Hand" ToolTip="Abrir os saves">
            <StackPanel>
              <DockPanel>
                <TextBlock x:Name="TxtSaveMotor" DockPanel.Dock="Right" Style="{StaticResource Sub}" Margin="0" FontSize="11"/>
                <TextBlock Text="SAVE ATUAL" Style="{StaticResource Label}"/>
              </DockPanel>
              <TextBlock x:Name="TxtSaveMissao" Text="—" FontSize="16" FontWeight="Bold" Margin="0,2,0,0" TextTrimming="CharacterEllipsis"/>
              <TextBlock x:Name="TxtSaveSub" Style="{StaticResource Sub}" TextTrimming="CharacterEllipsis" Visibility="Collapsed"/>
            </StackPanel>
          </Border>

          <Border x:Name="Aviso" Visibility="Collapsed" CornerRadius="10" Padding="14,10" Margin="0,0,0,12" Background="#C82A1238" BorderBrush="{StaticResource Accent}" BorderThickness="1">
            <DockPanel>
              <Button x:Name="BtnAvisoX" DockPanel.Dock="Right" Style="{StaticResource Link}" Padding="0">
                <TextBlock Text="&#xE8BB;" FontFamily="Segoe MDL2 Assets" FontSize="9"/>
              </Button>
              <Button x:Name="BtnAvisoLog" DockPanel.Dock="Right" Style="{StaticResource Link}" Content="Ver log" Visibility="Collapsed"/>
              <Button x:Name="BtnAvisoAtualizar" DockPanel.Dock="Right" Style="{StaticResource Link}" Content="Ver atualização" Visibility="Collapsed"/>
<Button x:Name="BtnAvisoShader" DockPanel.Dock="Right" Style="{StaticResource Link}" Content="Corrigir agora" Visibility="Collapsed"/>
              <TextBlock x:Name="TxtAviso" TextWrapping="Wrap" FontSize="13" VerticalAlignment="Center"/>
            </DockPanel>
          </Border>

          <UniformGrid Columns="2" Rows="2">
            <Border Style="{StaticResource Card}" Margin="0,0,6,6">
              <StackPanel>
                <TextBlock Text="TEMPO TOTAL" Style="{StaticResource Label}"/>
                <TextBlock x:Name="TxtTotal" Text="0min" Style="{StaticResource Valor}"/>
                <TextBlock x:Name="TxtTotalSub" Text="nenhuma sessão ainda" Style="{StaticResource Sub}"/>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource Card}" Margin="6,0,0,6">
              <StackPanel>
                <TextBlock Text="ÚLTIMOS 7 DIAS" Style="{StaticResource Label}"/>
                <TextBlock x:Name="TxtSemana" Text="0min" Style="{StaticResource Valor}"/>
                <TextBlock x:Name="TxtSemanaSub" Text="" Style="{StaticResource Sub}"/>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource Card}" Margin="0,6,6,0">
              <StackPanel>
                <TextBlock Text="ÚLTIMA SESSÃO" Style="{StaticResource Label}"/>
                <TextBlock x:Name="TxtUltima" Text="—" Style="{StaticResource Valor}"/>
                <TextBlock x:Name="TxtUltimaSub" Text="" Style="{StaticResource Sub}"/>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource Card}" Margin="6,6,0,0">
              <StackPanel>
                <TextBlock Text="SESSÕES" Style="{StaticResource Label}"/>
                <TextBlock x:Name="TxtSessoes" Text="0" Style="{StaticResource Valor}"/>
                <TextBlock x:Name="TxtSessoesSub" Text="" Style="{StaticResource Sub}"/>
              </StackPanel>
            </Border>
          </UniformGrid>

          <Border Style="{StaticResource Card}" Margin="0,12,0,0" Padding="18,10">
            <StackPanel>
              <DockPanel>
                <TextBlock x:Name="TxtMaior" DockPanel.Dock="Right" Style="{StaticResource Sub}" Margin="0"/>
                <TextBlock Text="ÚLTIMOS 14 DIAS" Style="{StaticResource Label}"/>
              </DockPanel>
              <Canvas x:Name="Grafico" Height="36" Margin="0,8,0,0" ClipToBounds="False"/>
            </StackPanel>
          </Border>
        </StackPanel>

        <Grid Grid.Column="2">
          <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
          </Grid.RowDefinitions>
          <StackPanel Grid.Row="0">
          <Border x:Name="CardJogando" Style="{StaticResource Card}" Margin="0,0,0,12" Visibility="Collapsed" BorderBrush="{StaticResource Accent}" BorderThickness="1.5">
            <StackPanel>
              <StackPanel Orientation="Horizontal">
                <Ellipse Width="9" Height="9" Fill="#3DDC84" VerticalAlignment="Center"/>
                <TextBlock Text="JOGANDO AGORA" Style="{StaticResource Label}" Margin="8,0,0,0" Foreground="#3DDC84"/>
              </StackPanel>
              <TextBlock x:Name="TxtJogando" Text="0min" Style="{StaticResource Valor}"/>
              <TextBlock x:Name="TxtJogandoSub" Style="{StaticResource Sub}"/>
            </StackPanel>
          </Border>
          </StackPanel>
          <Border Grid.Row="1" Style="{StaticResource Card}">
            <DockPanel>
              <TextBlock DockPanel.Dock="Top" Text="HISTÓRICO" Style="{StaticResource Label}" Margin="0,0,0,8"/>
              <ScrollViewer VerticalScrollBarVisibility="Hidden">
                <StackPanel x:Name="Historico"/>
              </ScrollViewer>
            </DockPanel>
          </Border>
        </Grid>
      </Grid>

      <!-- Rodape -->
      <Border Grid.Row="2" Background="#EC0B0614" BorderBrush="#26FFFFFF" BorderThickness="0,1,0,0" Padding="24,18,24,20">
        <Grid>
          <Grid.ColumnDefinitions>
            <ColumnDefinition Width="*"/>
            <ColumnDefinition Width="Auto"/>
            <ColumnDefinition Width="Auto"/>
          </Grid.ColumnDefinitions>

          <StackPanel Grid.Column="0">
            <TextBlock Text="MODO DE JOGO" Style="{StaticResource Label}" Margin="0,0,0,8"/>
            <UniformGrid Columns="3">
              <RadioButton x:Name="Modo1" GroupName="modo" Style="{StaticResource ModoCard}">
                <StackPanel>
                  <TextBlock Text="&#xE768;" FontFamily="Segoe MDL2 Assets" FontSize="18" Foreground="#FF9F43"/>
                  <TextBlock Text="Normal" FontWeight="Bold" FontSize="14" Margin="0,6,0,2"/>
                  <TextBlock Text="Limpa a RAM e abre o jogo" Foreground="{StaticResource Muted}" FontSize="11.5" TextWrapping="Wrap"/>
                </StackPanel>
              </RadioButton>
              <RadioButton x:Name="Modo2" GroupName="modo" Style="{StaticResource ModoCard}">
                <StackPanel>
                  <TextBlock Text="&#xE945;" FontFamily="Segoe MDL2 Assets" FontSize="18" Foreground="#FF9F43"/>
                  <TextBlock Text="Fechar tudo" FontWeight="Bold" FontSize="14" Margin="0,6,0,2"/>
                  <TextBlock Text="Nenhum app em segundo plano" Foreground="{StaticResource Muted}" FontSize="11.5" TextWrapping="Wrap"/>
                </StackPanel>
              </RadioButton>
              <RadioButton x:Name="Modo3" GroupName="modo" Style="{StaticResource ModoCard}" Margin="0">
                <StackPanel>
                  <TextBlock Text="&#xE9D9;" FontFamily="Segoe MDL2 Assets" FontSize="18" Foreground="#FF9F43"/>
                  <TextBlock Text="Tudo, menos overlay" FontWeight="Bold" FontSize="14" Margin="0,6,0,2"/>
                  <TextBlock Text="Mantém RivaTuner e MSI Afterburner" Foreground="{StaticResource Muted}" FontSize="11.5" TextWrapping="Wrap"/>
                </StackPanel>
              </RadioButton>
            </UniformGrid>
            <StackPanel Orientation="Horizontal" Margin="0,14,0,0">
              <CheckBox x:Name="ChkJoy" Style="{StaticResource Chave}" Content="Fechar JoyXoff no jogo" ToolTip="Fecha o JoyXoff enquanto joga (ele duplica os comandos do controle e pode deixar botões presos) e abre de novo quando o jogo fechar."/>
              <Button x:Name="BtnPrevia" Style="{StaticResource Link}" Margin="16,0,0,0" VerticalAlignment="Center">
                <StackPanel Orientation="Horizontal">
                  <TextBlock Text="&#xE7B3;" FontFamily="Segoe MDL2 Assets" FontSize="12" VerticalAlignment="Center" Margin="0,0,6,0"/>
                  <TextBlock Text="Ver o que será fechado"/>
                </StackPanel>
              </Button>
            </StackPanel>
          </StackPanel>

          <StackPanel Grid.Column="1" Margin="24,0,24,0" Width="372">
            <TextBlock Text="PERFIL" Style="{StaticResource Label}" Margin="0,0,0,8"/>
            <WrapPanel x:Name="PainelPerfil"/>
            <TextBlock Text="CONTROLE" Style="{StaticResource Label}" Margin="0,4,0,8"/>
            <WrapPanel x:Name="PainelEntrada"/>
            <TextBlock Text="LEMBRETE DE PAUSA" Style="{StaticResource Label}" Margin="0,4,0,8"/>
            <WrapPanel x:Name="PainelLembrete"/>
            <CheckBox x:Name="ChkReabrir" Style="{StaticResource Chave}" Content="Reabrir o launcher quando o jogo fechar" Margin="0,4,0,8"/>
            <DockPanel>
              <Button x:Name="BtnConfigControle" DockPanel.Dock="Right" Style="{StaticResource Link}" Padding="0" VerticalAlignment="Center">
                <StackPanel Orientation="Horizontal">
                  <TextBlock Text="&#xE713;" FontFamily="Segoe MDL2 Assets" FontSize="12" VerticalAlignment="Center" Margin="0,0,6,0"/>
                  <TextBlock Text="Configurar"/>
                </StackPanel>
              </Button>
              <CheckBox x:Name="ChkControle" Style="{StaticResource Chave}" Content="Atalhos do controle (D-pad)"/>
            </DockPanel>
          </StackPanel>

          <Button x:Name="BtnJogar" Grid.Column="2" Style="{StaticResource Jogar}" Width="230" Height="118" VerticalAlignment="Center">
            <StackPanel HorizontalAlignment="Center">
              <StackPanel Orientation="Horizontal" HorizontalAlignment="Center">
                <TextBlock x:Name="IcoJogar" Text="&#xE768;" FontFamily="Segoe MDL2 Assets" FontSize="24" VerticalAlignment="Center" Margin="0,0,12,0"/>
                <TextBlock x:Name="TxtJogar" Text="JOGAR" FontSize="32" FontWeight="Black"/>
              </StackPanel>
              <TextBlock x:Name="TxtJogarSub" Text="" FontSize="12" Opacity="0.9" HorizontalAlignment="Center" Margin="0,2,0,0"/>
            </StackPanel>
          </Button>
        </Grid>
      </Border>
    </Grid>

    <!-- Preparando o jogo -->
    <Grid x:Name="Overlay" Background="#EE0E0718" Visibility="Collapsed">
      <StackPanel VerticalAlignment="Center" HorizontalAlignment="Center" Width="460">
        <TextBlock x:Name="OverlayTxt" Text="Preparando..." FontSize="26" FontWeight="Bold" HorizontalAlignment="Center"/>
        <ProgressBar IsIndeterminate="True" Height="4" Margin="0,18,0,18" Foreground="#FF2E88" Background="#26FFFFFF" BorderThickness="0"/>
        <TextBlock x:Name="OverlaySub" Text="" FontSize="13" Foreground="{StaticResource Muted}" HorizontalAlignment="Center" TextAlignment="Center" TextWrapping="Wrap"/>
      </StackPanel>
    </Grid>

    <!-- Previa do que sera fechado -->
    <Grid x:Name="Previa" Background="#CC000000" Visibility="Collapsed">
      <Border Style="{StaticResource Card}" Background="#F2160C26" Width="560" MaxHeight="560" VerticalAlignment="Center" Padding="24,20">
        <DockPanel>
          <DockPanel DockPanel.Dock="Top" Margin="0,0,0,4">
            <Button x:Name="BtnPreviaX" DockPanel.Dock="Right" Style="{StaticResource Link}">
              <TextBlock Text="&#xE8BB;" FontFamily="Segoe MDL2 Assets" FontSize="11"/>
            </Button>
            <TextBlock x:Name="PreviaTitulo" FontSize="20" FontWeight="Bold" VerticalAlignment="Center"/>
          </DockPanel>
          <TextBlock x:Name="PreviaSub" DockPanel.Dock="Top" Style="{StaticResource Sub}" TextWrapping="Wrap" Margin="0,0,0,14"/>
          <TextBlock x:Name="PreviaManter" DockPanel.Dock="Bottom" Style="{StaticResource Sub}" TextWrapping="Wrap" Margin="0,14,0,0"/>
          <ScrollViewer VerticalScrollBarVisibility="Hidden">
            <StackPanel x:Name="PreviaLista"/>
          </ScrollViewer>
        </DockPanel>
      </Border>
    </Grid>

    <!-- Configurar controle -->
    <Grid x:Name="PainelControles" Background="#CC000000" Visibility="Collapsed">
      <Border Style="{StaticResource Card}" Background="#F2160C26" Width="1000" Height="640" VerticalAlignment="Center" Padding="26,20">
        <DockPanel>
          <DockPanel DockPanel.Dock="Top" Margin="0,0,0,4">
            <Button x:Name="BtnControlesX" DockPanel.Dock="Right" Style="{StaticResource Link}">
              <TextBlock Text="&#xE8BB;" FontFamily="Segoe MDL2 Assets" FontSize="11"/>
            </Button>
            <TextBlock Text="Configurar controle" FontSize="22" FontWeight="Bold" VerticalAlignment="Center"/>
          </DockPanel>
          <TextBlock DockPanel.Dock="Top" Style="{StaticResource Sub}" TextWrapping="Wrap" Margin="0,0,0,16"
                     Text="Tudo é salvo na hora e vale a partir da próxima vez que o jogo abrir."/>
          <Grid>
            <Grid.ColumnDefinitions>
              <ColumnDefinition Width="400"/>
              <ColumnDefinition Width="34"/>
              <ColumnDefinition Width="*"/>
            </Grid.ColumnDefinitions>

            <StackPanel Grid.Column="0">
              <TextBlock Text="MODO DE ENTRADA" Style="{StaticResource Label}" Margin="0,0,0,8"/>
              <WrapPanel x:Name="PainelEntrada2"/>
              <TextBlock x:Name="TxtEntradaDica" Style="{StaticResource Sub}" TextWrapping="Wrap" Margin="0,0,0,18"/>

              <TextBlock Text="ATALHOS DO D-PAD" Style="{StaticResource Label}" Margin="0,0,0,4"/>
              <TextBlock Style="{StaticResource Sub}" TextWrapping="Wrap" Margin="0,0,0,10"
                         Text="Segurando L1 + R1, toque rápido várias vezes no mesmo botão do D-pad para apertar a tecla escolhida."/>
              <StackPanel Orientation="Horizontal" Margin="0,0,0,10">
                <TextBlock Text="Toques:" Foreground="#E0D6EE" FontSize="13" VerticalAlignment="Center" Margin="0,0,10,6"/>
                <WrapPanel x:Name="PainelToques"/>
              </StackPanel>
              <CheckBox x:Name="ChkLbRb" Style="{StaticResource Chave}" Margin="0,0,0,10" Content="Só funciona segurando L1 + R1 (evita apertar sem querer)"/>
              <StackPanel x:Name="ListaAtalhos"/>
              <TextBlock x:Name="TxtAtalhosAviso" Style="{StaticResource Sub}" TextWrapping="Wrap" Margin="0,8,0,0"/>
              <TextBlock Style="{StaticResource Sub}" TextWrapping="Wrap" Margin="0,14,0,0" Foreground="#8E7FA6"
                         Text="Os outros botões do controle funcionam como num Xbox: o jogo é quem decide o que cada um faz."/>
            </StackPanel>

            <DockPanel Grid.Column="2">
              <TextBlock DockPanel.Dock="Top" Text="TECLADO E MOUSE (PC)" Style="{StaticResource Label}" Margin="0,0,0,4"/>
              <Border x:Name="AvisoSoControle" DockPanel.Dock="Top" Background="#33FF5C5C" BorderBrush="#FF5C5C" BorderThickness="1" CornerRadius="8" Padding="10,6" Margin="0,2,0,10" Visibility="Collapsed">
                <TextBlock Foreground="#FFD0D0" FontSize="12.5" TextWrapping="Wrap" Text="Desligado: o modo de entrada está em &quot;Controle&quot;, e assim o jogo ignora o teclado e o mouse. Para as teclas daqui valerem, escolha &quot;Automático&quot; (ou &quot;PC&quot;) ao lado."/>
              </Border>
              <TextBlock DockPanel.Dock="Top" Style="{StaticResource Sub}" TextWrapping="Wrap" Margin="0,0,0,10"
                         Text="Clique na tecla de uma ação e aperte a nova tecla (ou o botão do meio / laterais do mouse). Esc cancela."/>
              <StackPanel DockPanel.Dock="Top" Orientation="Horizontal" Margin="0,0,0,8">
                <TextBlock Text="Sensibilidade do mouse:" Foreground="#E0D6EE" FontSize="13" VerticalAlignment="Center" Margin="0,0,10,6"/>
                <WrapPanel x:Name="PainelSens"/>
              </StackPanel>
              <CheckBox x:Name="ChkInverter" DockPanel.Dock="Top" Style="{StaticResource Chave}" Content="Inverter o eixo Y do mouse" Margin="0,0,0,8"/>
              <CheckBox x:Name="ChkMiraClique" DockPanel.Dock="Top" Style="{StaticResource Chave}" Margin="0,0,0,12" Content="Mirar com um clique (botão direito: clica abre a mira, clica de novo fecha)"/>
              <CheckBox x:Name="ChkMiraR3" DockPanel.Dock="Top" Style="{StaticResource Chave}" Margin="0,-4,0,12" Content="Em primeira pessoa, mirar já na mira de perto (R3 automático)" ToolTip="Ao começar a mirar em primeira pessoa (botão direito, mira por clique ou LT do controle), aperta o R3 sozinho."/>
              <DockPanel DockPanel.Dock="Bottom" Margin="0,10,0,0">
                <Button x:Name="BtnTeclasPadrao" DockPanel.Dock="Right" Style="{StaticResource Seletor}" Content="Restaurar teclas padrão"/>
                <Button x:Name="BtnTeclasVoltar" DockPanel.Dock="Right" Style="{StaticResource Seletor}" Content="Recuperar teclas antigas" Margin="0,0,8,0" ToolTip="Volta as teclas de um dia anterior, de antes de uma atualização ou do outro motor."/>
                <TextBlock x:Name="TxtTeclasAviso" Style="{StaticResource Sub}" TextWrapping="Wrap" VerticalAlignment="Center" Margin="0,0,12,0"/>
              </DockPanel>
              <ScrollViewer VerticalScrollBarVisibility="Auto">
                <StackPanel x:Name="ListaTeclas" Margin="0,0,10,0"/>
              </ScrollViewer>
            </DockPanel>
          </Grid>
        </DockPanel>
      </Border>
    </Grid>

    <!-- Graficos -->
    <Grid x:Name="PainelGraficos" Background="#CC000000" Visibility="Collapsed">
      <Border Style="{StaticResource Card}" Background="#F2160C26" Width="800" Height="720" VerticalAlignment="Center" Padding="26,18">
        <DockPanel>
          <DockPanel DockPanel.Dock="Top" Margin="0,0,0,2">
            <Button x:Name="BtnGraficosX" DockPanel.Dock="Right" Style="{StaticResource Link}">
              <TextBlock Text="&#xE8BB;" FontFamily="Segoe MDL2 Assets" FontSize="11"/>
            </Button>
            <TextBlock Text="Gráficos" FontSize="22" FontWeight="Bold" VerticalAlignment="Center"/>
          </DockPanel>
          <TextBlock DockPanel.Dock="Top" Style="{StaticResource Sub}" TextWrapping="Wrap" Margin="0,0,0,12"
                     Text="Escolha e clique em Salvar: vale na próxima vez que o jogo abrir (com o jogo aberto, use o menu F10)."/>
          <WrapPanel DockPanel.Dock="Top" Margin="0,0,0,12">
            <RadioButton x:Name="AbaGrafPrinc" Style="{StaticResource Pilula}" GroupName="grafaba" Content="Principais" Margin="0,0,6,0" VerticalAlignment="Center" IsChecked="True"/>
            <RadioButton x:Name="AbaGrafExtras" Style="{StaticResource Pilula}" GroupName="grafaba" Content="Extras" Margin="0" VerticalAlignment="Center"/>
          </WrapPanel>
          <DockPanel DockPanel.Dock="Top" Margin="0,0,0,12">
            <TextBlock Text="PRONTOS:" Style="{StaticResource Label}" VerticalAlignment="Center" Margin="0,0,10,0"/>
            <Button x:Name="BtnGrafFps" Style="{StaticResource Seletor}" Margin="0,0,8,0" Content="Mais FPS"/>
            <Button x:Name="BtnGrafEquil" Style="{StaticResource Seletor}" Margin="0,0,8,0" Content="Equilibrado"/>
            <Button x:Name="BtnGrafBonito" Style="{StaticResource Seletor}" Margin="0,0,8,0" Content="Mais bonito"/>
            <Button x:Name="BtnGrafPadrao" Style="{StaticResource Seletor}" Margin="0,0,8,0" Content="Padrão" ToolTip="Frame gen 4x, DLSS Desempenho, texturas no máximo, Reflex ligado, ray tracing baixo, sem desfoque, 60 FPS, VRAM 3,3 GB"/>
            <Button x:Name="BtnGrafRtx4050" Style="{StaticResource Seletor}" Margin="0,0,8,0" Content="RTX4050" ToolTip="Para placas de 6 GB como a RTX 4050: frame gen 4x, DLSS Desempenho, texturas 2 níveis abaixo, ray tracing baixo, 60 FPS, VRAM 3 GB, trânsito, pedestres e distância normais e as Extras leves"/>
            <Button x:Name="BtnGrafRtx3050" Style="{StaticResource Seletor}" Margin="0,0,8,0" Content="RTX3050" ToolTip="Para PC de mesa com RTX 3050 de 8 GB e 16 GB de RAM: frame gen 2x, DLSS Desempenho, texturas 1 nível abaixo, ray tracing baixo, 60 FPS, VRAM 3 GB, trânsito, pedestres e distância normais e as Extras leves"/>
            <Button x:Name="BtnExtraLeve" Style="{StaticResource Seletor}" Margin="0,0,8,0" Content="Leve" Visibility="Collapsed" ToolTip="Sombras, reflexos, água e o resto no mais leve"/>
            <Button x:Name="BtnExtraJogo" Style="{StaticResource Seletor}" Margin="0,0,8,0" Content="Do jogo" Visibility="Collapsed" ToolTip="Tudo como o próprio jogo escolhe (mais pesado)"/>
            <Button x:Name="BtnExtraPadrao" Style="{StaticResource Seletor}" Margin="0,0,8,0" Content="Padrão" Visibility="Collapsed" ToolTip="A configuração recomendada: sombras e reflexos leves, água do jogo"/>
            <TextBlock x:Name="TxtGrafAviso" Foreground="#3DDC84" FontSize="12.5" VerticalAlignment="Center" TextWrapping="Wrap"/>
          </DockPanel>
          <DockPanel DockPanel.Dock="Top" Margin="0,0,0,12">
            <TextBlock Text="CHECKPOINT:" Style="{StaticResource Label}" VerticalAlignment="Center" Margin="0,0,10,0"/>
            <Button x:Name="BtnCkVoltar" Style="{StaticResource Seletor}" Margin="0,0,8,0" Content="Voltar ao checkpoint" ToolTip="Traz de volta todas as opções de gráficos que você guardou (as daqui e as do F10). Depois clique em Salvar."/>
            <Button x:Name="BtnCkSalvar" Style="{StaticResource Seletor}" Margin="0,0,8,0" Content="Guardar esta config" ToolTip="Achou uma configuração boa? Guarda ela aqui, para mexer em tudo à vontade e depois voltar."/>
            <TextBlock x:Name="TxtCk" Style="{StaticResource Sub}" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
          </DockPanel>
          <DockPanel DockPanel.Dock="Bottom" Margin="0,12,0,0" LastChildFill="False">
            <Button x:Name="BtnGrafSalvar" DockPanel.Dock="Right" Style="{StaticResource Jogar}" Width="130" Height="34" Margin="8,0,0,0">
              <TextBlock Text="Salvar" FontSize="14" FontWeight="Bold"/>
            </Button>
            <Button x:Name="BtnGrafDescartar" DockPanel.Dock="Right" Style="{StaticResource Seletor}" Height="34" Margin="8,0,0,0">
              <TextBlock Text="Descartar" Margin="4,3,4,0"/>
            </Button>
            <TextBlock x:Name="TxtGrafPendente" DockPanel.Dock="Left" VerticalAlignment="Center" FontSize="12.5" Foreground="#FFB86B"/>
          </DockPanel>
          <Grid>
            <ScrollViewer x:Name="RolaGraficos" VerticalScrollBarVisibility="Auto">
              <StackPanel x:Name="ListaGraficos"/>
            </ScrollViewer>
            <ScrollViewer x:Name="RolaExtras" VerticalScrollBarVisibility="Auto" Visibility="Collapsed">
              <StackPanel x:Name="ListaExtras"/>
            </ScrollViewer>
          </Grid>
        </DockPanel>
      </Border>
    </Grid>

    <!-- Atualizacoes: o motor (CNF/VODKA) em destaque, o proprio launcher numa linha no rodape -->
    <Grid x:Name="PainelAtualizar" Background="#CC000000" Visibility="Collapsed">
      <Border Style="{StaticResource Card}" Background="#F2160C26" Width="720" Height="620" VerticalAlignment="Center" Padding="28,22">
        <DockPanel>
          <DockPanel DockPanel.Dock="Top" Margin="0,0,0,18">
            <Button x:Name="BtnAtualizarX" DockPanel.Dock="Right" Style="{StaticResource Link}">
              <TextBlock Text="&#xE8BB;" FontFamily="Segoe MDL2 Assets" FontSize="11"/>
            </Button>
            <TextBlock Text="Atualizações" FontSize="22" FontWeight="Bold" VerticalAlignment="Center"/>
          </DockPanel>

          <!-- Motor: versao grande, uma linha de status e a acao do momento -->
          <DockPanel DockPanel.Dock="Top" Margin="0,0,0,6">
            <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center">
              <Button x:Name="BtnProcurar" Style="{StaticResource Link}" VerticalAlignment="Center" Margin="0,0,6,0">
                <StackPanel Orientation="Horizontal">
                  <TextBlock Text="&#xE72C;" FontFamily="Segoe MDL2 Assets" FontSize="11" VerticalAlignment="Center" Margin="0,0,6,0"/>
                  <TextBlock Text="Procurar"/>
                </StackPanel>
              </Button>
              <Button x:Name="BtnBaixar" Style="{StaticResource Jogar}" Width="140" Height="36" Visibility="Collapsed">
                <StackPanel Orientation="Horizontal">
                  <TextBlock Text="&#xE896;" FontFamily="Segoe MDL2 Assets" FontSize="13" VerticalAlignment="Center" Margin="0,0,8,0"/>
                  <TextBlock Text="Baixar" FontSize="14" FontWeight="Bold"/>
                </StackPanel>
              </Button>
              <Button x:Name="BtnInstalar" Style="{StaticResource Jogar}" Width="140" Height="36" Visibility="Collapsed">
                <StackPanel Orientation="Horizontal">
                  <TextBlock Text="&#xE7B8;" FontFamily="Segoe MDL2 Assets" FontSize="13" VerticalAlignment="Center" Margin="0,0,8,0"/>
                  <TextBlock Text="Instalar" FontSize="14" FontWeight="Bold"/>
                </StackPanel>
              </Button>
            </StackPanel>
            <StackPanel>
              <TextBlock x:Name="TxtUpdTitulo" Text="CNF" Style="{StaticResource Label}" Cursor="Help"/>
              <StackPanel Orientation="Horizontal">
                <TextBlock x:Name="TxtVerInstalada" Text="—" FontSize="34" FontWeight="Bold"/>
                <TextBlock x:Name="TxtVerNova" Text="" FontSize="22" FontWeight="SemiBold" Foreground="#3DDC84" VerticalAlignment="Bottom" Margin="12,0,0,6" Visibility="Collapsed"/>
              </StackPanel>
            </StackPanel>
          </DockPanel>
          <StackPanel DockPanel.Dock="Top" Margin="0,0,0,20">
            <TextBlock x:Name="TxtAtualizarStatus" FontSize="13" Foreground="{StaticResource Muted}" TextWrapping="Wrap"/>
            <ProgressBar x:Name="BarraAtualizar" Height="4" Margin="0,8,0,0" Minimum="0" Maximum="100" Foreground="#FF2E88" Background="#26FFFFFF" BorderThickness="0" Visibility="Collapsed"/>
            <!-- So guardam texto: a descricao vira dica do titulo e o backup vira dica de "Apagar backup" -->
            <TextBlock x:Name="TxtUpdDescricao" Visibility="Collapsed"
                       Text="Procura a versão nova do CNF no GitHub (LarpCity). A instalação vai para uma pasta nova, com seus saves, configurações e cache, e a versão atual fica guardada como backup."/>
            <TextBlock x:Name="TxtVerInstaladaSub" Visibility="Collapsed"/>
          </StackPanel>

          <!-- Rodape: o proprio launcher e as opcoes, em letra pequena -->
          <Border DockPanel.Dock="Bottom" BorderBrush="#22FFFFFF" BorderThickness="0,1,0,0" Margin="0,16,0,0" Padding="0,12,0,0">
            <StackPanel>
              <DockPanel Margin="0,0,0,8">
                <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center">
                  <Button x:Name="BtnLauncherProcurar" Style="{StaticResource Link}" Content="Procurar" VerticalAlignment="Center"/>
                  <Button x:Name="BtnLauncherAtualizar" Style="{StaticResource Jogar}" Width="150" Height="30" Margin="6,0,0,0" Visibility="Collapsed">
                    <TextBlock Text="Atualizar launcher" FontSize="13" FontWeight="Bold"/>
                  </Button>
                </StackPanel>
                <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                  <TextBlock Text="DGTA Launcher" FontSize="12.5" FontWeight="SemiBold" VerticalAlignment="Center"/>
                  <TextBlock x:Name="TxtLauncherVer" Text="—" FontSize="12.5" Foreground="{StaticResource Muted}" Margin="8,0,0,0" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                  <TextBlock x:Name="TxtLauncherSub" FontSize="12" Foreground="{StaticResource Muted}" Margin="8,0,0,0" VerticalAlignment="Center" TextTrimming="CharacterEllipsis" MaxWidth="300"/>
                </StackPanel>
              </DockPanel>
              <DockPanel>
                <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center">
                  <Button x:Name="BtnApagarAntigas" Style="{StaticResource Link}" Content="Apagar backup" Visibility="Collapsed"/>
                  <Button x:Name="BtnGithub" Style="{StaticResource Link}" Content="GitHub"/>
                </StackPanel>
                <CheckBox x:Name="ChkAutoBaixar" Style="{StaticResource Chave}" VerticalAlignment="Center" Content="Baixar versões novas sozinho"
                          ToolTip="Só baixa. Instalar é sempre você."/>
              </DockPanel>
            </StackPanel>
          </Border>

          <!-- Novidades da versao mais nova -->
          <DockPanel DockPanel.Dock="Top" Margin="0,0,0,8">
            <TextBlock x:Name="TxtVerNovaSub" DockPanel.Dock="Right" FontSize="11.5" Foreground="{StaticResource Muted}" VerticalAlignment="Bottom" TextTrimming="CharacterEllipsis" MaxWidth="420"/>
            <TextBlock Text="NOVIDADES" Style="{StaticResource Label}" VerticalAlignment="Bottom"/>
          </DockPanel>
          <Border Background="#2A000000" CornerRadius="10">
            <TextBox x:Name="TxtNotas" IsReadOnly="True" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto" Background="Transparent"
                     Foreground="#D8CDE8" BorderThickness="0" Padding="14,12" FontSize="12.5"/>
          </Border>
        </DockPanel>
      </Border>
    </Grid>

    <!-- Saves: o save de cada motor e a biblioteca de saves guardados -->
    <Grid x:Name="PainelSaves" Background="#CC000000" Visibility="Collapsed">
      <Border Style="{StaticResource Card}" Background="#F2160C26" Width="760" Height="720" VerticalAlignment="Center" Padding="26,18">
        <DockPanel>
          <DockPanel DockPanel.Dock="Top" Margin="0,0,0,4">
            <Button x:Name="BtnSavesX" DockPanel.Dock="Right" Style="{StaticResource Link}">
              <TextBlock Text="&#xE8BB;" FontFamily="Segoe MDL2 Assets" FontSize="11"/>
            </Button>
            <TextBlock Text="Saves" FontSize="22" FontWeight="Bold" VerticalAlignment="Center"/>
          </DockPanel>
          <TextBlock DockPanel.Dock="Top" Style="{StaticResource Sub}" TextWrapping="Wrap" Margin="0,0,0,14"
                     Text="Escolha um save e clique em Instalar: ele vai para todos os motores instalados. Nada se perde: o que for substituído fica guardado."/>
          <UniformGrid x:Name="GradeSaves" DockPanel.Dock="Top" Columns="2" Margin="0,0,0,14">
            <Border Style="{StaticResource Card}" Margin="0,0,6,0" Padding="16,10" Visibility="Collapsed">
              <DockPanel>
                <Button x:Name="BtnGuardarCnf" DockPanel.Dock="Right" Style="{StaticResource Seletor}" Height="32" VerticalAlignment="Top" Content="Guardar"/>
                <StackPanel Margin="0,0,10,0">
                  <TextBlock Text="NO CNF" Style="{StaticResource Label}"/>
                  <TextBlock x:Name="TxtSaveCnf" Text="—" FontSize="15" FontWeight="Bold" Margin="0,3,0,0" TextTrimming="CharacterEllipsis"/>
                  <TextBlock x:Name="TxtSaveCnfSub" Style="{StaticResource Sub}" TextTrimming="CharacterEllipsis"/>
                  <StackPanel x:Name="SlotsCnf" Margin="0,4,0,0"/>
                </StackPanel>
              </DockPanel>
            </Border>
            <Border Style="{StaticResource Card}" Margin="0,0,6,0" Padding="16,10">
              <DockPanel>
                <Button x:Name="BtnGuardarVodka" DockPanel.Dock="Right" Style="{StaticResource Seletor}" Height="32" VerticalAlignment="Top" Content="Guardar"/>
                <StackPanel Margin="0,0,10,0">
                  <TextBlock Text="NO VODKA" Style="{StaticResource Label}"/>
                  <TextBlock x:Name="TxtSaveVodka" Text="—" FontSize="15" FontWeight="Bold" Margin="0,3,0,0" TextTrimming="CharacterEllipsis"/>
                  <TextBlock x:Name="TxtSaveVodkaSub" Style="{StaticResource Sub}" TextTrimming="CharacterEllipsis"/>
                  <StackPanel x:Name="SlotsVodka" Margin="0,4,0,0"/>
                </StackPanel>
              </DockPanel>
            </Border>
            <Border Style="{StaticResource Card}" Margin="6,0,0,0" Padding="16,10">
              <DockPanel>
                <Button x:Name="BtnGuardarDarling" DockPanel.Dock="Right" Style="{StaticResource Seletor}" Height="32" VerticalAlignment="Top" Content="Guardar"/>
                <StackPanel Margin="0,0,10,0">
                  <TextBlock Text="NO DARLINGLUCIA" Style="{StaticResource Label}"/>
                  <TextBlock x:Name="TxtSaveDarling" Text="—" FontSize="15" FontWeight="Bold" Margin="0,3,0,0" TextTrimming="CharacterEllipsis"/>
                  <TextBlock x:Name="TxtSaveDarlingSub" Style="{StaticResource Sub}" TextTrimming="CharacterEllipsis"/>
                  <StackPanel x:Name="SlotsDarling" Margin="0,4,0,0"/>
                </StackPanel>
              </DockPanel>
            </Border>
            <Border x:Name="CardSaveDgelo" Style="{StaticResource Card}" Margin="12,0,0,0" Padding="16,10" Visibility="Collapsed">
              <DockPanel>
                <Button x:Name="BtnGuardarDgelo" DockPanel.Dock="Right" Style="{StaticResource Seletor}" Height="32" VerticalAlignment="Top" Content="Guardar"/>
                <StackPanel Margin="0,0,10,0">
                  <TextBlock Text="NO DGELO" Style="{StaticResource Label}"/>
                  <TextBlock x:Name="TxtSaveDgelo" Text="—" FontSize="15" FontWeight="Bold" Margin="0,3,0,0" TextTrimming="CharacterEllipsis"/>
                  <TextBlock x:Name="TxtSaveDgeloSub" Style="{StaticResource Sub}" TextTrimming="CharacterEllipsis"/>
                  <StackPanel x:Name="SlotsDgelo" Margin="0,4,0,0"/>
                </StackPanel>
              </DockPanel>
            </Border>
          </UniformGrid>
          <TextBlock x:Name="TxtSavesStatus" DockPanel.Dock="Bottom" Style="{StaticResource Sub}" TextWrapping="Wrap" Margin="0,10,0,0" FontSize="12.5"/>
          <WrapPanel DockPanel.Dock="Bottom" Margin="0,12,0,0">
            <Button x:Name="BtnInstalarSave" Style="{StaticResource Jogar}" Width="190" Height="36" Margin="0,0,14,0">
              <TextBlock Text="Instalar" FontSize="15" FontWeight="Bold"/>
            </Button>
            <Button x:Name="BtnPctSave" Style="{StaticResource Link}" Content="Definir %" VerticalAlignment="Center" Margin="0,0,6,0" ToolTip="Marca a porcentagem de zeramento do save escolhido (também pelo botão direito)"/>
            <Button x:Name="BtnProcurarSaves" Style="{StaticResource Link}" Content="Procurar saves no PC" VerticalAlignment="Center" Margin="0,0,6,0" ToolTip="Traz para a lista os saves antigos que estão no PC (backups, outras pastas). Só copia: não mexe neles."/>
            <Button x:Name="BtnImportarSave" Style="{StaticResource Link}" Content="Importar zip" VerticalAlignment="Center" Margin="0,0,6,0"/>
           <Button x:Name="BtnPastaSaves" Style="{StaticResource Link}" Content="Abrir pasta" VerticalAlignment="Center" Margin="0,0,6,0"/>
            <Button x:Name="BtnPastaBackup" Style="{StaticResource Link}" Content="Pasta de backup" VerticalAlignment="Center" ToolTip="C:\Jogos\SAVES-BACKUP: cópia dos saves dos dois motores, feita sozinha"/>
          </WrapPanel>
          <TextBlock DockPanel.Dock="Top" Text="MEUS SAVES" Style="{StaticResource Label}" Margin="0,0,0,6"/>
          <ListBox x:Name="ListaSaves" Background="#40000000" BorderBrush="#30FFFFFF" BorderThickness="1" Padding="4"
                   ScrollViewer.HorizontalScrollBarVisibility="Disabled">
            <ListBox.ItemContainerStyle>
              <Style TargetType="ListBoxItem">
                <Setter Property="Foreground" Value="White"/>
                <Setter Property="Cursor" Value="Hand"/>
                <Setter Property="Template">
                  <Setter.Value>
                    <ControlTemplate TargetType="ListBoxItem">
                      <Border x:Name="b" Background="Transparent" CornerRadius="8" Padding="12,8" Margin="0,0,0,4">
                        <ContentPresenter/>
                      </Border>
                      <ControlTemplate.Triggers>
                        <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#26FFFFFF"/></Trigger>
                        <Trigger Property="IsSelected" Value="True"><Setter TargetName="b" Property="Background" Value="#55FF2E88"/></Trigger>
                      </ControlTemplate.Triggers>
                    </ControlTemplate>
                  </Setter.Value>
                </Setter>
              </Style>
            </ListBox.ItemContainerStyle>
          </ListBox>
        </DockPanel>
      </Border>
    </Grid>

    <!-- Diagnostico de uma partida -->
    <Grid x:Name="PainelDiag" Background="#CC000000" Visibility="Collapsed">
      <Border Style="{StaticResource Card}" Background="#F2160C26" Width="680" VerticalAlignment="Center" Padding="26,20">
        <StackPanel>
          <DockPanel Margin="0,0,0,2">
            <Button x:Name="BtnDiagX" DockPanel.Dock="Right" Style="{StaticResource Link}">
              <TextBlock Text="&#xE8BB;" FontFamily="Segoe MDL2 Assets" FontSize="11"/>
            </Button>
            <TextBlock x:Name="DiagTitulo" FontSize="22" FontWeight="Bold" VerticalAlignment="Center"/>
          </DockPanel>
          <TextBlock x:Name="DiagSub" Style="{StaticResource Sub}" TextWrapping="Wrap" Margin="0,0,0,16"/>
          <UniformGrid x:Name="DiagCards" Columns="3"/>
          <TextBlock Text="O QUE ACONTECEU" Style="{StaticResource Label}" Margin="0,14,0,8"/>
          <StackPanel x:Name="DiagDicas"/>
          <TextBlock x:Name="DiagRodape" Style="{StaticResource Sub}" TextWrapping="Wrap" Margin="0,14,0,0" Foreground="#8E7FA6"/>
        </StackPanel>
      </Border>
    </Grid>
  </Grid>
  </Viewbox>
</Window>
'@
$janela = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
$ui = @{}
$xaml.SelectNodes('//*[@*[local-name()="Name"]]') | ForEach-Object {
    $n = $_.GetAttribute('Name', 'http://schemas.microsoft.com/winfx/2006/xaml')
    if ($n) { $ui[$n] = $janela.FindName($n) }
}

function New-Brush([string]$c) { New-Object Windows.Media.SolidColorBrush ([Windows.Media.ColorConverter]::ConvertFromString($c)) }
function Get-Imagem([string]$caminho, [int]$largura) {
    if (-not $caminho -or -not (Test-Path $caminho)) { return $null }
    try {
        $b = New-Object Windows.Media.Imaging.BitmapImage
        $b.BeginInit()
        $b.CacheOption = 'OnLoad'
        $b.DecodePixelWidth = $largura
        $b.UriSource = New-Object Uri $caminho
        $b.EndInit()
        $b.Freeze()
        return $b
    } catch { return $null }
}
function Update-Tela { $janela.Dispatcher.Invoke([Action] {}, [Windows.Threading.DispatcherPriority]::Background) }

# ---------- Imagens ----------
function Set-Fundo {
    $img = Get-Imagem $cfg.fundo 1920
    if (-not $img) { $img = Get-Imagem (Join-Path $GameDir 'xbs_splash.png') 1920 }
    $ui.Fundo.Source = $img
}
Set-Fundo
$ui.Logo.ImageSource = Get-Imagem (Join-Path $GameDir 'xbs_logo_150.png') 150
try {
    $ico = Join-Path $Raiz 'icone.ico'
    if (Test-Path $ico) { $janela.Icon = [Windows.Media.Imaging.BitmapFrame]::Create((New-Object Uri $ico), 'None', 'OnLoad') }
} catch {}

# ---------- Opcoes ----------
$pilulaStyle = $janela.FindResource('Pilula')
foreach ($k in $Perfis.Keys) {
    $r = New-Object Windows.Controls.RadioButton
    $r.Style = $pilulaStyle; $r.GroupName = 'perfil'; $r.Content = $Perfis[$k]; $r.Tag = $k
    if ($cfg.perfil -eq $k) { $r.IsChecked = $true }
    $r.Add_Checked({ param($s) $cfg.perfil = $s.Tag; Update-Perfil; Save-Config })
    [void]$ui.PainelPerfil.Children.Add($r)
}
foreach ($m in 0, 30, 60, 90, 120) {
    $r = New-Object Windows.Controls.RadioButton
    $r.Style = $pilulaStyle; $r.GroupName = 'lembrete'; $r.Tag = $m
    $r.Content = $(if ($m -eq 0) { 'Desligado' } else { "$m min" })
    if ([int]$cfg.lembrete -eq $m) { $r.IsChecked = $true }
    $r.Add_Checked({ param($s) $cfg.lembrete = [int]$s.Tag; Save-Config })
    [void]$ui.PainelLembrete.Children.Add($r)
}
function Update-Perfil {
    $nome = $Perfis[$cfg.perfil]
    $ui.TxtPerfilTopo.Text = $nome
    $ui.TxtJogarSub.Text = $nome + ' • ' + $Modos[[int]$cfg.modo].Split(',')[0]
}
switch ([int]$cfg.modo) { 2 { $ui.Modo2.IsChecked = $true } 3 { $ui.Modo3.IsChecked = $true } default { $ui.Modo1.IsChecked = $true } }
foreach ($i in 1, 2, 3) {
    $ui["Modo$i"].Tag = $i
    $ui["Modo$i"].Add_Checked({ param($s) $cfg.modo = [int]$s.Tag; Update-Perfil; Save-Config })
}
$ui.ChkJoy.IsChecked = [bool]$cfg.fechar_joy           # padrao: fecha o JoyXoff durante o jogo e reabre depois
$ui.ChkJoy.Add_Click({ $cfg.fechar_joy = [bool]$ui.ChkJoy.IsChecked; Save-Config })
$JoyMarca = Join-Path $Dados 'joyxoff-reabrir.txt'
$ui.ChkReabrir.IsChecked = [bool]$cfg.reabrir
$ui.ChkControle.IsChecked = [bool]$cfg.controle
$ui.ChkReabrir.Add_Click({ $cfg.reabrir = [bool]$ui.ChkReabrir.IsChecked; Save-Config })
$ui.ChkControle.Add_Click({ $cfg.controle = [bool]$ui.ChkControle.IsChecked; Save-Config; $script:atalhos.dpad = $(if ($cfg.controle) { '1' } else { '0' }); Save-Atalhos $script:atalhos })
$ui.TxtSubtitulo.Text = 'Build de Xbox Series rodando no PC  ·  ' + (Get-NomeMotor)
Update-Perfil

# ---------- Modo de entrada (controle / PC / automatico) ----------
# O CNF guarda em data\7952987A\menu_style.ini a linha "controls = pad|mnk" (sem a linha = automatico).
function Get-Entrada {
    if (Test-Path $EntradaIni) {
        foreach ($l in Get-Content $EntradaIni) { if ($l -match '^\s*controls\s*=\s*(\w+)') { $v = $matches[1].ToLower(); if ($Entradas.Contains($v)) { return $v } } }
    }
    return 'auto'
}
function Set-Entrada([string]$v) {
    $ls = @()
    if (Test-Path $EntradaIni) { $ls = @(Get-Content $EntradaIni | Where-Object { $_ -notmatch '^\s*controls\s*=' }) }
    if ($v -ne 'auto') { $ls += "controls = $v" }
    New-Item -ItemType Directory -Force (Split-Path $EntradaIni) | Out-Null
    [IO.File]::WriteAllLines($EntradaIni, [string[]]$ls, (New-Object Text.UTF8Encoding $false))
}
$script:entrada = Get-Entrada
$script:pilulasEntrada = @()
foreach ($painel in $ui.PainelEntrada, $ui.PainelEntrada2) {
    foreach ($k in $Entradas.Keys) {
        $r = New-Object Windows.Controls.RadioButton
        $r.Style = $pilulaStyle; $r.GroupName = 'entrada' + $painel.Name; $r.Content = $Entradas[$k]; $r.Tag = $k
        $r.ToolTip = $EntradasDica[$k]
        if ($script:entrada -eq $k) { $r.IsChecked = $true }
        $r.Add_Checked({
            param($s)
            if ($script:entrada -eq $s.Tag) { return }
            $script:entrada = [string]$s.Tag
            try { Set-Entrada $script:entrada } catch { Show-Aviso ('Não consegui salvar o modo de controle: ' + $_.Exception.Message) }
            foreach ($p in $script:pilulasEntrada) { if ($p.Tag -eq $script:entrada -and -not $p.IsChecked) { $p.IsChecked = $true } }
            $ui.TxtEntradaDica.Text = $EntradasDica[$script:entrada]
            Update-AvisoTeclado
        })
        [void]$painel.Children.Add($r)
        $script:pilulasEntrada += $r
    }
}
$ui.TxtEntradaDica.Text = $EntradasDica[$script:entrada]
# Modo "Controle": o jogo desliga teclado e mouse (no VODKA, LARP_MNK=0), entao as teclas do painel nao valem
function Update-AvisoTeclado { $ui.AvisoSoControle.Visibility = $(if ($script:entrada -eq 'pad') { 'Visible' } else { 'Collapsed' }) }
Update-AvisoTeclado

# ---------- Atalhos do D-pad (atalhos-controle.ini, lido pelo controle-f7.ps1) ----------
function Read-Atalhos {
    $a = @{ cima = 'F10'; baixo = 'F7'; esquerda = 'ALT+ENTER'; direita = 'NADA'; toques = '3'; dpad = '1'; segurar_lb_rb = '1'; mira_clique = '0'; mira_r3_1p = '0' }
    if (Test-Path $AtalhosIni) {
        foreach ($l in Get-Content $AtalhosIni) {
            $t = ($l -replace '[;#].*$', '').Trim()
            if ($t -match '^([a-z_0-9]+)\s*=\s*(.+)$') { $a[$matches[1]] = $matches[2].Trim().ToUpper() }
        }
    }
    return $a
}
function Save-Atalhos($a) {
    $txt = @('; Atalhos extras do controle (D-pad), lidos pelo controle-f7.ps1. Editado pelo DGTA Launcher.',
        ('; Acoes: ' + ($AcoesPad.Keys -join ', ')), "toques = $($a.toques)", "dpad = $($a.dpad)", "segurar_lb_rb = $($a.segurar_lb_rb)", "mira_clique = $($a.mira_clique)", "mira_r3_1p = $($a.mira_r3_1p)")
    foreach ($k in $Direcoes.Keys) { $txt += "$k = $($a[$k])" }
    [IO.File]::WriteAllLines($AtalhosIni, [string[]]$txt, (New-Object Text.UTF8Encoding $false))
}
$script:atalhos = Read-Atalhos
foreach ($n in 2, 3, 4) {
    $r = New-Object Windows.Controls.RadioButton
    $r.Style = $pilulaStyle; $r.GroupName = 'toques'; $r.Content = "${n}x"; $r.Tag = $n
    if ([int]$script:atalhos.toques -eq $n) { $r.IsChecked = $true }
    $r.Add_Checked({ param($s) $script:atalhos.toques = [string]$s.Tag; Save-Atalhos $script:atalhos; Update-Atalhos })
    [void]$ui.PainelToques.Children.Add($r)
}
function Update-Atalhos {
    $ui.ListaAtalhos.Children.Clear()
    $seta = @{ cima = [char]0xE70E; baixo = [char]0xE70D; esquerda = [char]0xE76B; direita = [char]0xE76C }
    foreach ($dir in $Direcoes.Keys) {
        $linha = New-Object Windows.Controls.DockPanel
        $linha.Margin = '0,0,0,8'
        $acao = [string]$script:atalhos[$dir]
        if (-not $AcoesPad.Contains($acao)) { $acao = 'NADA' }
        $btn = New-Object Windows.Controls.Button
        $btn.Style = $janela.FindResource('Seletor'); $btn.Width = 200; $btn.Tag = $dir
        $sp = New-Object Windows.Controls.DockPanel
        $chev = New-Object Windows.Controls.TextBlock; $chev.Text = [char]0xE70D; $chev.FontFamily = 'Segoe MDL2 Assets'; $chev.FontSize = 9; $chev.VerticalAlignment = 'Center'; $chev.Margin = '8,0,0,0'
        [Windows.Controls.DockPanel]::SetDock($chev, 'Right')
        $tx = New-Object Windows.Controls.TextBlock; $tx.Text = $AcoesPad[$acao]; $tx.TextTrimming = 'CharacterEllipsis'
        if ($acao -eq 'NADA') { $tx.Foreground = New-Brush '#8E7FA6' }
        [void]$sp.Children.Add($chev); [void]$sp.Children.Add($tx)
        $btn.Content = $sp
        $cm = New-Object Windows.Controls.ContextMenu
        foreach ($k in $AcoesPad.Keys) {
            $mi = New-Object Windows.Controls.MenuItem
            $mi.Header = $AcoesPad[$k]; $mi.Tag = "$dir|$k"; $mi.IsChecked = ($k -eq $acao)
            $mi.Add_Click({ param($s) $p = ([string]$s.Tag).Split('|'); $script:atalhos[$p[0]] = $p[1]; Save-Atalhos $script:atalhos; Update-Atalhos })
            [void]$cm.Items.Add($mi)
        }
        $btn.ContextMenu = $cm
        $btn.Add_Click({ param($s) $s.ContextMenu.PlacementTarget = $s; $s.ContextMenu.Placement = 'Bottom'; $s.ContextMenu.IsOpen = $true })
        [Windows.Controls.DockPanel]::SetDock($btn, 'Right')
        $ic = New-Object Windows.Controls.TextBlock; $ic.Text = $seta[$dir]; $ic.FontFamily = 'Segoe MDL2 Assets'; $ic.FontSize = 13; $ic.Foreground = New-Brush '#FF9F43'; $ic.VerticalAlignment = 'Center'; $ic.Margin = '0,0,10,0'
        [Windows.Controls.DockPanel]::SetDock($ic, 'Left')
        $nome = New-Object Windows.Controls.TextBlock; $nome.Text = $(if ($script:atalhos.segurar_lb_rb -ne '0') { 'L1+R1 + ' } else { '' }) + "$($Direcoes[$dir]) $($script:atalhos.toques)x"; $nome.FontSize = 13; $nome.VerticalAlignment = 'Center'
        [void]$linha.Children.Add($btn); [void]$linha.Children.Add($ic); [void]$linha.Children.Add($nome)
        [void]$ui.ListaAtalhos.Children.Add($linha)
    }
    $ui.TxtAtalhosAviso.Text = $(if ($cfg.controle) { '' } else { 'Os atalhos estão desligados: ligue "Atalhos do controle (D-pad)" na tela principal.' })
}

# ---------- Teclado e mouse (controls.ini do CNF) ----------
function Get-TeclasTexto {
    if (Test-Path $ControlsIni) { return @(Get-Content $ControlsIni -Encoding UTF8) }
    if (Test-Path $ControlsEx) { return @(Get-Content $ControlsEx -Encoding UTF8) }
    return @()
}
function Sync-Teclas([hashtable]$Opcoes = @{ SoPuxar = $true }) {
    # O que foi mudado no F10 -> Controls do jogo vem para o painel (e nada do painel se perde). Ver controles-vodka.ps1.
    if (-not $TipoVodka -or -not (Test-Path (Join-Path $JogoDir 'bin'))) { return }
    [void](& (Join-Path $Raiz 'vodka-base\controles-vodka.ps1') -Pasta $JogoDir @Opcoes)
}
function Read-ArquivoTeclas([string]$arq) {
    $h = @{}
    foreach ($l in [IO.File]::ReadAllLines($arq)) { if (($l -replace '#.*$', '') -match '^\s*([A-Za-z]+)\s*=\s*(.*?)\s*$') { $h[$matches[1]] = ((($matches[2].ToUpper() -split '\s*,\s*') | Sort-Object) -join ',') } }
    $h
}
function Get-TeclasGuardadas {
    # Teclas que da para recuperar: historico, copia de antes das atualizacoes e as dos outros motores. So as diferentes das de agora.
    $agora = Join-Path $JogoDir 'bindings.ini'; $vistos = @{}; $ha = @{}
    if (Test-Path $agora) { $ha = Read-ArquivoTeclas $agora; $vistos[(Get-FileHash $agora).Hash] = 1 }
    $l = @(Get-ChildItem (Join-Path $JogoDir 'teclas-backup') -Filter '*.ini' -ErrorAction SilentlyContinue | ForEach-Object { @{ f = $_; de = '' } })
    $l += @(Get-Item "$agora.bak" -ErrorAction SilentlyContinue | ForEach-Object { @{ f = $_; de = '' } })
    $l += @(Get-ChildItem (Join-Path $JogoDir 'backup') -Directory -ErrorAction SilentlyContinue | ForEach-Object { $n = $_.Name; Get-Item (Join-Path $_.FullName 'bindings.ini') -ErrorAction SilentlyContinue | ForEach-Object { @{ f = $_; de = "de antes de atualizar ($n)" } } })
    foreach ($m in @('vodka', 'darling', 'dgelo' | Where-Object { $_ -ne $Motor })) { $l += @(Get-Item (Join-Path (Get-DirMotor $m) 'bindings.ini') -ErrorAction SilentlyContinue | ForEach-Object { @{ f = $_; de = 'do ' + (Get-NomeDoMotor $m) } }) }
    foreach ($x in ($l | Sort-Object { $_.f.LastWriteTime } -Descending)) {
        $hash = (Get-FileHash $x.f.FullName).Hash; if ($vistos[$hash]) { continue }; $vistos[$hash] = 1
        $h = Read-ArquivoTeclas $x.f.FullName
        if (-not @('A', 'B', 'X', 'Y' | Where-Object { $h[$_] -and $h[$_] -ne 'NONE' }).Count) { continue }     # arquivo estragado (tudo sem tecla)
        $n = @($h.Keys | Where-Object { $_ -notin 'AutoPadLayout', 'Prompts' -and $h[$_] -ne $ha[$_] }).Count
        if (-not $n) { continue }
        [pscustomobject]@{ Arquivo = $x.f.FullName; Texto = ('{0:dd/MM HH:mm}  ·  {1}' -f $x.f.LastWriteTime, $(if ($n -eq 1) { '1 diferença' } else { "$n diferenças" })) + $(if ($x.de) { '  ·  ' + $x.de } else { '' }) }
    }
}
function Read-Teclas {
    $v = @{}
    foreach ($l in Get-TeclasTexto) {
        if ($l -match '^\s*([a-z_0-9]+)\s*=\s*([^;]*)') { $v[$matches[1]] = $matches[2].Trim() }
    }
    return $v
}
function Set-Tecla([string]$chave, [string]$valor) {
    $ls = New-Object System.Collections.Generic.List[string]
    foreach ($l in Get-TeclasTexto) { $ls.Add($l) }
    $feito = $false
    for ($i = 0; $i -lt $ls.Count; $i++) {
        if ($ls[$i] -match ('^\s*' + [regex]::Escape($chave) + '\s*=')) { $ls[$i] = "$chave = $valor"; $feito = $true; break }
    }
    if (-not $feito) {
        # linha comentada sozinha ("; melee = Mouse4"): descomenta a ultima
        for ($i = $ls.Count - 1; $i -ge 0; $i--) {
            if ($ls[$i] -match ('^\s*;\s*' + [regex]::Escape($chave) + '\s*=\s*\S+\s*$')) { $ls[$i] = "$chave = $valor"; $feito = $true; break }
        }
    }
    if (-not $feito) { $ls.Add("$chave = $valor") }
    [IO.File]::WriteAllLines($ControlsIni, [string[]]$ls, (New-Object Text.UTF8Encoding $false))
}
function Repair-TeclaMira {
    # A mira por clique segura a tecla "Mirar" (aim_key). Se ela ficou sem tecla de teclado
    # (none ou so botao do mouse), coloca o Z (ou outra livre) junto, para a mira por clique continuar funcionando.
    if ((Read-Atalhos).mira_clique -ne '1') { return '' }
    $v = Read-Teclas
    $atual = @(([string]$v['aim_key']) -split ',' | ForEach-Object { $_.Trim().ToUpper() } | Where-Object { $_ -and $_ -ne 'NONE' })
    $teclado = '^([A-Z0-9]|SPACE|TAB|CAPSLOCK|ALT|CTRL|SHIFT)$'
    if (@($atual | Where-Object { $_ -match $teclado }).Count) { return '' }
    $usadas = @(); foreach ($k in $v.Keys) { if ($k -ne 'aim_key') { $usadas += ([string]$v[$k]) -split ',' | ForEach-Object { $_.Trim().ToUpper() } } }
    $livre = @('Z', 'K', 'J', 'U', 'Y', 'L') | Where-Object { $usadas -notcontains $_ } | Select-Object -First 1
    if (-not $livre) { $livre = 'Z' }
    Set-Tecla 'aim_key' ((@($atual) + $livre) -join ', '); Set-PerfilTeclas
    return "A tecla Mirar estava sem tecla do teclado: coloquei o $livre (a mira por clique usa ela)."
}
function Set-PerfilTeclas {
    # Mudou uma tecla: o perfil do CNF vira "custom" (senao o preset do menu manda).
    $v = Read-Teclas
    if ($v['profile'] -ne 'custom') { Set-Tecla 'profile' 'custom' }
}
function ConvertTo-NomeTecla([Windows.Input.Key]$k) {
    $s = $k.ToString()
    if ($s -match '^[A-Z]$') { return $s }
    if ($s -match '^NumPad([0-9])$') { return 'NUM' + $matches[1] }
    switch ($s) {
        'Space' { return 'SPACE' }; 'LeftShift' { return 'SHIFT' }; 'RightShift' { return 'SHIFT' }
        'LeftCtrl' { return 'CTRL' }; 'RightCtrl' { return 'CTRL' }; 'LeftAlt' { return 'ALT' }; 'RightAlt' { return 'ALT' }
        'Tab' { return 'TAB' }; 'Return' { return 'ENTER' }; 'Back' { return 'BACKSPACE' }; 'Capital' { return 'CAPSLOCK' }
        'Up' { return 'UP' }; 'Down' { return 'DOWN' }; 'Left' { return 'LEFT' }; 'Right' { return 'RIGHT' }
        'Add' { return 'NUMADD' }; 'Subtract' { return 'NUMSUBTRACT' }; 'PageUp' { return 'PGUP' }
    }
    return $null
}
function Format-Tecla([string]$v) {
    if (-not $v) { return '—' }
    $m = @{ 'SPACE' = 'Espaço'; 'SHIFT' = 'Shift'; 'CTRL' = 'Ctrl'; 'ALT' = 'Alt'; 'TAB' = 'Tab'; 'ENTER' = 'Enter'; 'BACKSPACE' = 'Backspace'
        'CAPSLOCK' = 'Caps Lock'; 'ESC' = 'Esc'; 'UP' = '↑'; 'DOWN' = '↓'; 'LEFT' = '←'; 'RIGHT' = '→'; 'PGUP' = 'Page Up'
        'MOUSE1' = 'Mouse esquerdo'; 'MOUSE2' = 'Mouse direito'; 'MOUSE3' = 'Botão do meio'; 'MOUSE4' = 'Mouse lateral 1'; 'MOUSE5' = 'Mouse lateral 2'
        'NUMADD' = 'Num +'; 'NUMSUBTRACT' = 'Num -' }
    return (($v -split '\s*,\s*') | ForEach-Object { $u = $_.ToUpper(); if ($m.ContainsKey($u)) { $m[$u] } elseif ($u -match '^NUM(\d)$') { 'Num ' + $matches[1] } else { $u } }) -join ' ou '
}
$script:capturando = $null
function Update-Teclas {
    $v = Read-Teclas
    $ui.ListaTeclas.Children.Clear()
    foreach ($k in $AcoesTeclado.Keys) {
        $linha = New-Object Windows.Controls.DockPanel
        $linha.Margin = '0,0,0,6'
        $btn = New-Object Windows.Controls.Button
        $btn.Style = $janela.FindResource('Seletor'); $btn.Width = 190; $btn.Tag = $k
        $tx = New-Object Windows.Controls.TextBlock; $tx.Text = Format-Tecla $v[$k]; $tx.TextTrimming = 'CharacterEllipsis'; $tx.HorizontalAlignment = 'Center'
        if (-not $v[$k]) { $tx.Foreground = New-Brush '#8E7FA6' }
        $btn.Content = $tx
        $btn.Add_Click({
            param($s)
            if ($script:capturando) { Stop-Captura; return }
            $script:capturando = $s
            $s.Content.Text = 'Aperte uma tecla...'; $s.Content.Foreground = New-Brush '#FFB86B'
            $ui.TxtTeclasAviso.Text = ''
        })
        [Windows.Controls.DockPanel]::SetDock($btn, 'Right')
        $nome = New-Object Windows.Controls.TextBlock; $nome.Text = $AcoesTeclado[$k]; $nome.FontSize = 13; $nome.VerticalAlignment = 'Center'
        [void]$linha.Children.Add($btn); [void]$linha.Children.Add($nome)
        [void]$ui.ListaTeclas.Children.Add($linha)
    }
    $sens = 1.0; try { $sens = [double]::Parse(($v['sensitivity'] -replace ',', '.'), [Globalization.CultureInfo]::InvariantCulture) } catch {}
    foreach ($r in $ui.PainelSens.Children) { $r.IsChecked = ([math]::Abs([double]$r.Tag - $sens) -lt 0.01) }
    $ui.ChkInverter.IsChecked = ($v['invert_y'] -eq '1')
    $ui.ChkMiraClique.IsChecked = ((Read-Atalhos).mira_clique -eq '1')
    $ui.ChkMiraR3.IsChecked = ((Read-Atalhos).mira_r3_1p -eq '1')
}
function Stop-Captura { $script:capturando = $null; Update-Teclas }
function Set-Captura([string]$nome) {
    $chave = [string]$script:capturando.Tag
    try {
        Set-Tecla $chave $nome; Set-PerfilTeclas
        $ui.TxtTeclasAviso.Text = "$($AcoesTeclado[$chave]): $(Format-Tecla $nome)"
        # a mesma tecla em outra acao: as duas disparam juntas e o jogo faz uma ou outra (parece que "as vezes funciona")
        $v = Read-Teclas; $outras = @(foreach ($k in $AcoesTeclado.Keys) { if ($k -ne $chave -and $k -notin 'handbrake', 'horn', 'headlights', 'radio_wheel' -and (@(([string]$v[$k]) -split ',' | ForEach-Object { $_.Trim().ToUpper() }) -contains $nome.ToUpper())) { $AcoesTeclado[$k] } })
        if ($outras.Count) { $ui.TxtTeclasAviso.Text += "  •  Atenção: essa tecla também está em " + ($outras -join ', ') + ". Troque lá para não fazer as duas coisas juntas." }
    } catch { $ui.TxtTeclasAviso.Text = 'Não consegui salvar: ' + $_.Exception.Message }
    Stop-Captura
}
foreach ($x in 0.5, 0.75, 1.0, 1.25, 1.5, 2.0) {
    $r = New-Object Windows.Controls.RadioButton
    $r.Style = $pilulaStyle; $r.GroupName = 'sens'; $r.Tag = $x
    $r.Content = $x.ToString([Globalization.CultureInfo]::GetCultureInfo('pt-BR'))
    $r.Add_Click({ param($s) Set-Tecla 'sensitivity' ([double]$s.Tag).ToString([Globalization.CultureInfo]::InvariantCulture); $ui.TxtTeclasAviso.Text = 'Sensibilidade salva.' })
    [void]$ui.PainelSens.Children.Add($r)
}
$ui.ChkMiraClique.Add_Click({ $script:atalhos = Read-Atalhos; $script:atalhos.mira_clique = $(if ($ui.ChkMiraClique.IsChecked) { '1' } else { '0' }); $script:atalhos.dpad = $(if ($cfg.controle) { '1' } else { '0' }); Save-Atalhos $script:atalhos; $m = Repair-TeclaMira; Update-Teclas; $ui.TxtTeclasAviso.Text = $(if ($m) { $m } else { 'Salvo. Vale na próxima vez que abrir o jogo.' }) })
$ui.ChkMiraR3.Add_Click({ $script:atalhos = Read-Atalhos; $script:atalhos.mira_r3_1p = $(if ($ui.ChkMiraR3.IsChecked) { '1' } else { '0' }); Save-Atalhos $script:atalhos; $m = Repair-TeclaMira; Update-Teclas; $ui.TxtTeclasAviso.Text = $(if ($m) { $m } else { 'Salvo. Vale na próxima vez que abrir o jogo.' }) })
$ui.ChkLbRb.Add_Click({ $script:atalhos.segurar_lb_rb = $(if ($ui.ChkLbRb.IsChecked) { '1' } else { '0' }); Save-Atalhos $script:atalhos; Update-Atalhos })
$ui.ChkInverter.Add_Click({ Set-Tecla 'invert_y' $(if ($ui.ChkInverter.IsChecked) { '1' } else { '0' }); $ui.TxtTeclasAviso.Text = 'Salvo.' })
$ui.BtnTeclasPadrao.Add_Click({
    $script:capturando = $null
    try { Sync-Teclas @{ Padrao = $true }; $m = 'Teclas padrão restauradas. Para voltar às suas: "Recuperar teclas antigas".' } catch { $m = 'Não consegui restaurar: ' + $_.Exception.Message }
    Update-Teclas; $ui.TxtTeclasAviso.Text = $m
})
$ui.BtnTeclasVoltar.Add_Click({
    param($s)
    $script:capturando = $null; Update-Teclas
    $lista = @(try { Get-TeclasGuardadas | Select-Object -First 12 } catch {})
    if (-not $lista.Count) { $ui.TxtTeclasAviso.Text = 'Não há teclas guardadas diferentes das de agora.'; return }
    $cm = New-Object Windows.Controls.ContextMenu
    foreach ($x in $lista) {
        $mi = New-Object Windows.Controls.MenuItem; $mi.Header = $x.Texto; $mi.Tag = $x.Arquivo
        $mi.Add_Click({
            param($s)
            try { Sync-Teclas @{ Usar = [string]$s.Tag }; $m = "Teclas de $(([string]$s.Header).Substring(0, 11)) de volta." } catch { $m = 'Não consegui recuperar: ' + $_.Exception.Message }
            Update-Teclas; $ui.TxtTeclasAviso.Text = $m
        })
        [void]$cm.Items.Add($mi)
    }
    $s.ContextMenu = $cm; $cm.PlacementTarget = $s; $cm.Placement = 'Top'; $cm.IsOpen = $true
})
$janela.Add_PreviewKeyDown({
    param($s, $e)
    if (-not $script:capturando) { return }
    $e.Handled = $true
    $k = $e.Key; if ($k -eq [Windows.Input.Key]::System) { $k = $e.SystemKey }
    if ($k -eq [Windows.Input.Key]::Escape) { Stop-Captura; return }
    $nome = ConvertTo-NomeTecla $k
    if ($nome) { Set-Captura $nome } else { $ui.TxtTeclasAviso.Text = "A tecla $k não é aceita pelo CNF. Tente outra (Esc cancela)." }
})
$janela.Add_PreviewMouseDown({
    param($s, $e)
    if (-not $script:capturando) { return }
    $b = [string]$e.ChangedButton
    $nome = @{ 'Middle' = 'MOUSE3'; 'XButton1' = 'MOUSE4'; 'XButton2' = 'MOUSE5' }[$b]
    if ($nome) { $e.Handled = $true; Set-Captura $nome }
})
function Show-Controles {
    try { Sync-Teclas } catch {}
    $script:atalhos = Read-Atalhos
    foreach ($r in $ui.PainelToques.Children) { $r.IsChecked = ([int]$r.Tag -eq [int]$script:atalhos.toques) }
    $ui.ChkLbRb.IsChecked = ($script:atalhos.segurar_lb_rb -ne '0')
    Update-Atalhos; Update-Teclas; Update-AvisoTeclado
    $ui.TxtTeclasAviso.Text = ''
    $ui.PainelControles.Visibility = 'Visible'
}
$ui.BtnControles.Add_Click({ Show-Controles })
$ui.BtnConfigControle.Add_Click({ Show-Controles })
$ui.BtnControlesX.Add_Click({ $script:capturando = $null; $ui.PainelControles.Visibility = 'Collapsed' })

# ---------- Diagnosticos das partidas ----------
function Read-Diags {
    $lista = @()
    foreach ($arq in $DiagArquivos) {
        if (-not (Test-Path $arq)) { continue }
        foreach ($l in Get-Content $arq -Encoding UTF8) {
            if (-not $l.Trim()) { continue }
            try { $lista += ($l | ConvertFrom-Json) } catch {}
        }
    }
    return $lista
}
function Find-Diag($diags, $sessao) {
    foreach ($d in $diags) {
        try {
            $di = ConvertTo-Data $d.inicio
            if ([math]::Abs(($di - $sessao.Inicio).TotalSeconds) -le 180) { return $d }
        } catch {}
    }
    return $null
}
function Get-MultFg($d) {
    # Frame gen 2x/3x/4x: a tela mostra esse multiplo do FPS real do jogo.
    if ([string]$d.frame_gen -match '^([2-4])x$') { return [int]$matches[1] }
    return 1
}
function Get-CorFps([double]$f) { if ($f -ge 20) { '#3DDC84' } elseif ($f -ge 15) { '#FFB86B' } else { '#FF6B81' } }
function Add-DiagCard([string]$rotulo, [string]$valor, [string]$sub, [string]$cor) {
    $b = New-Object Windows.Controls.Border
    $b.Style = $janela.FindResource('Card'); $b.Margin = '0,0,8,8'; $b.Padding = '14,10'
    $sp = New-Object Windows.Controls.StackPanel
    $t1 = New-Object Windows.Controls.TextBlock; $t1.Text = $rotulo; $t1.Style = $janela.FindResource('Label')
    $t2 = New-Object Windows.Controls.TextBlock; $t2.Text = $valor; $t2.FontSize = 22; $t2.FontWeight = 'Bold'; $t2.Margin = '0,3,0,0'
    if ($cor) { $t2.Foreground = New-Brush $cor }
    $t3 = New-Object Windows.Controls.TextBlock; $t3.Text = $sub; $t3.Style = $janela.FindResource('Sub'); $t3.TextWrapping = 'Wrap'
    [void]$sp.Children.Add($t1); [void]$sp.Children.Add($t2); [void]$sp.Children.Add($t3)
    $b.Child = $sp
    [void]$ui.DiagCards.Children.Add($b)
}
function Show-Diag($d, $sessao) {
    $quando = $sessao.Inicio
    $ui.DiagTitulo.Text = 'Partida de ' + $quando.ToString('ddd, dd/MM') + ' às ' + $quando.ToString('HH:mm')
    $partes = @(((Format-Dur $sessao.Segundos) + ' no total'), ("{0:N1} min em jogo" -f [double]$d.em_jogo_min))
    if ($d.frame_gen) { $partes += 'frame gen ' + $(if ($d.frame_gen -eq 'off') { 'desligado' } else { "ligado ($($d.frame_gen))" }) }
    if ($d.budget) { $partes += "texturas $($d.budget) MB" }
    $ui.DiagSub.Text = $partes -join '  ·  '
    $ui.DiagCards.Children.Clear()
    $cult = [Globalization.CultureInfo]::GetCultureInfo('pt-BR')
    $mult = Get-MultFg $d
    $subReal = "mín {0} · máx {1}" -f ([double]$d.fps_min).ToString('0.#', $cult), ([double]$d.fps_max).ToString('0.#', $cult)
    if ($mult -gt 1) { $subReal += " · na tela ~{0} com frame gen" -f ([double]$d.fps_medio * $mult).ToString('0', $cult) }
    Add-DiagCard 'FPS REAL MÉDIO' ([double]$d.fps_medio).ToString('0.0', $cult) $subReal (Get-CorFps ([double]$d.fps_medio))
    Add-DiagCard '1% MAIS BAIXO' ([double]$d.fps_1pct).ToString('0.0', $cult) 'os piores momentos' (Get-CorFps ([double]$d.fps_1pct))
    Add-DiagCard 'TEMPO COM 20+ FPS' ("$($d.pct_20_mais)%") ("abaixo de 15: $($d.pct_abaixo_15)% · de 10: $($d.pct_abaixo_10)%") ''
    $corT = if ([int]$d.travadas_1s -ge 5) { '#FF6B81' } elseif ([int]$d.travadas_1s -ge 1) { '#FFB86B' } else { '#3DDC84' }
    Add-DiagCard 'TRAVADAS +1 SEGUNDO' ([string]$d.travadas_1s) ("+0,5 s: $($d.travadas_05s) · pior: {0:N1} s" -f ([double]$d.pior_travada_ms / 1000)) $corT
    # Partidas sem esse dado no log (VODKA antes do LARP_MEM_LOG): "sem dado" em vez de um 0 falso
    $temVram = $(if ($null -ne $d.tem_vram) { [bool]$d.tem_vram } else { [int]$d.vram_max -gt 0 })
    $temBusy = $(if ($null -ne $d.tem_busy) { [bool]$d.tem_busy } else { [int]$d.gpu_ocupada -gt 0 })
    if ($temVram) {
        $corV = if ([int]$d.pct_vram_acima -ge 30) { '#FF6B81' } elseif ([int]$d.pct_vram_acima -ge 10) { '#FFB86B' } else { '#3DDC84' }
        Add-DiagCard 'MEMÓRIA DA PLACA' ("{0:N1} GB" -f ([double]$d.vram_max / 1024)) ("pico · limite {0:N1} GB · acima {1}% do tempo" -f ([double]$d.vram_limite / 1024), $d.pct_vram_acima) $corV
    } else { Add-DiagCard 'MEMÓRIA DA PLACA' '—' 'sem dado: o log desta partida não registrou' '#8E7FA6' }
    if ($temBusy) { Add-DiagCard 'PLACA OCUPADA' ("$($d.gpu_ocupada)%") ("shaders criados em jogo: $($d.esperas_shader)") '' }
    else { Add-DiagCard 'PLACA OCUPADA' '—' ("sem dado · shaders criados em jogo: $($d.esperas_shader)") '#8E7FA6' }
    $ui.DiagDicas.Children.Clear()
    foreach ($t in @($d.dicas)) {
        $g = New-Object Windows.Controls.DockPanel; $g.Margin = '0,0,0,6'
        $p = New-Object Windows.Controls.TextBlock; $p.Text = '•'; $p.Foreground = New-Brush '#FF9F43'; $p.Margin = '0,0,8,0'; $p.FontSize = 14
        [Windows.Controls.DockPanel]::SetDock($p, 'Left')
        $tt = New-Object Windows.Controls.TextBlock; $tt.Text = [string]$t; $tt.TextWrapping = 'Wrap'; $tt.FontSize = 13.5
        [void]$g.Children.Add($p); [void]$g.Children.Add($tt)
        [void]$ui.DiagDicas.Children.Add($g)
    }
    $ui.DiagRodape.Text = $(if ($d.placa) { "Placa: $($d.placa)." } else { '' }) + $(if ($d.erro) { " Erro: $($d.erro)." } else { '' })
    $ui.PainelDiag.Visibility = 'Visible'
}
$ui.BtnDiagX.Add_Click({ $ui.PainelDiag.Visibility = 'Collapsed' })
function Update-DiagFaltando($sessoes) {
    # O vigia faz o diagnostico quando o jogo fecha; se faltar o da ultima partida, faz agora.
    $sessoes = @($sessoes | Where-Object { $_.Motor -eq $Motor })   # so as do motor em uso (os logs sao da pasta dele)
    if (-not $sessoes.Count -or -not (Test-Path $DiagScript)) { return $false }
    $u = $sessoes[-1]
    if (Find-Diag (Read-Diags) $u) { return $false }
    $logs = @('play.log', 'play.log.err') | ForEach-Object { Join-Path $JogoDir "logs\$_" } | Where-Object { Test-Path $_ }
    if (-not $logs) { return $false }
    $mod = ($logs | ForEach-Object { (Get-Item $_).LastWriteTime } | Measure-Object -Maximum).Maximum
    if ($mod -lt $u.Inicio -or $mod -gt $u.Inicio.AddSeconds($u.Segundos + 900)) { return $false }
    try { & $DiagScript -Jogo $JogoDir -Dados $Dados -Inicio $u.Inicio.ToString('s') | Out-Null; return $true } catch { return $false }
}

# ---------- Estatisticas ----------
function Add-Texto($canvas, [string]$texto, [double]$x, [double]$y, [double]$larg, [string]$cor, [double]$tam) {
    $t = New-Object Windows.Controls.TextBlock
    $t.Text = $texto; $t.FontSize = $tam; $t.Foreground = New-Brush $cor
    $t.Width = $larg; $t.TextAlignment = 'Center'
    [Windows.Controls.Canvas]::SetLeft($t, $x); [Windows.Controls.Canvas]::SetTop($t, $y)
    [void]$canvas.Children.Add($t)
}
function Update-Grafico($sessoes) {
    $c = $ui.Grafico
    $c.Children.Clear()
    $w = $c.ActualWidth
    if ($w -le 0) { $w = 412 }
    $hoje = (Get-Date).Date
    $porDia = @{}
    foreach ($s in $sessoes) { $d = $s.Inicio.Date; $porDia[$d] = [double]$porDia[$d] + $s.Segundos }
    $dias = 13..0 | ForEach-Object { $hoje.AddDays(-$_) }
    $max = [math]::Max(1800, (($dias | ForEach-Object { [double]$porDia[$_] }) | Measure-Object -Maximum).Maximum)
    $alt = 20; $gap = 6
    $bw = ($w - $gap * 13) / 14
    $grad = New-Object Windows.Media.LinearGradientBrush ([Windows.Media.Color]::FromRgb(255, 159, 67)), ([Windows.Media.Color]::FromRgb(255, 46, 136)), 90
    for ($i = 0; $i -lt 14; $i++) {
        $d = $dias[$i]; $v = [double]$porDia[$d]
        $x = $i * ($bw + $gap)
        $h = if ($v -gt 0) { [math]::Max(6, $alt * $v / $max) } else { 3 }
        $r = New-Object Windows.Shapes.Rectangle
        $r.Width = $bw; $r.Height = $h; $r.RadiusX = 4; $r.RadiusY = 4
        $r.Fill = $(if ($v -gt 0) { $grad } else { New-Brush '#26FFFFFF' })
        $r.ToolTip = $d.ToString('ddd dd/MM') + ': ' + $(if ($v -gt 0) { Format-Dur $v } else { 'não jogou' })
        [Windows.Controls.Canvas]::SetLeft($r, $x); [Windows.Controls.Canvas]::SetTop($r, $alt - $h)
        [void]$c.Children.Add($r)
        # (sem o numero em cima da barra: o grafico ficou baixo; o tempo aparece ao passar o mouse)
        $cor = if ($d -eq $hoje) { '#FFFFFF' } else { '#8E7FA6' }
        Add-Texto $c $d.Day ($x) ($alt + 3) $bw $cor 10
    }
}
function Update-Stats {
    $s = @(Read-Sessoes)
    $total = ($s | Measure-Object Segundos -Sum).Sum
    $ui.TxtTotal.Text = Format-Dur ([double]$total)
    $ui.TxtSessoes.Text = $s.Count
    if ($s.Count) {
        $primeira = $s[0].Inicio
        $ui.TxtTotalSub.Text = 'desde ' + $primeira.ToString('dd/MM/yyyy')
        $ult = $s[-1]
        $ui.TxtUltima.Text = Format-Dur $ult.Segundos
        $ui.TxtUltimaSub.Text = Format-Quando $ult.Inicio
        $ui.TxtSessoesSub.Text = 'média de ' + (Format-Dur ($total / $s.Count)) + ' por sessão'
        $maior = ($s | Sort-Object Segundos -Descending)[0]
        $ui.TxtMaior.Text = 'maior sessão: ' + (Format-Dur $maior.Segundos)
    } else {
        $ui.TxtTotalSub.Text = 'nenhuma sessão ainda'
        $ui.TxtUltima.Text = '—'; $ui.TxtUltimaSub.Text = 'clique em Jogar para começar'
        $ui.TxtSessoesSub.Text = ''; $ui.TxtMaior.Text = ''
    }
    $desde = (Get-Date).Date.AddDays(-6)
    $sem = @($s | Where-Object { $_.Inicio -ge $desde })
    $ui.TxtSemana.Text = Format-Dur ([double](($sem | Measure-Object Segundos -Sum).Sum))
    $diasJogados = @($sem | ForEach-Object { $_.Inicio.Date } | Sort-Object -Unique).Count
    $ui.TxtSemanaSub.Text = $(if ($diasJogados -eq 1) { 'em 1 dia' } else { "em $diasJogados dias" })

    $ui.Historico.Children.Clear()
    if (-not $s.Count) {
        $t = New-Object Windows.Controls.TextBlock
        $t.Text = 'As suas sessões vão aparecer aqui.'; $t.Foreground = New-Brush '#8E7FA6'; $t.FontSize = 13
        [void]$ui.Historico.Children.Add($t)
    }
    $diags = @(Read-Diags)
    foreach ($x in ($s | Select-Object -Last 40 | Sort-Object Inicio -Descending)) {
        $g = New-Object Windows.Controls.Grid
        $g.Margin = '0,0,0,10'
        $diag = Find-Diag $diags $x
        $col1 = New-Object Windows.Controls.ColumnDefinition; $col2 = New-Object Windows.Controls.ColumnDefinition
        $col2.Width = 'Auto'
        $g.ColumnDefinitions.Add($col1); $g.ColumnDefinitions.Add($col2)
        $sp = New-Object Windows.Controls.StackPanel
        $a = New-Object Windows.Controls.TextBlock
        $a.Text = $x.Inicio.ToString('ddd, dd/MM') + '  ·  ' + $x.Inicio.ToString('HH:mm'); $a.FontSize = 13; $a.Foreground = New-Brush '#FFFFFF'
        $b = New-Object Windows.Controls.TextBlock
        $p = $Perfis[[string]$x.Perfil]; if (-not $p) { $p = $x.Perfil }
        $m = $Modos[[int]$x.Modo]; if ($m) { $m = $m.Split(',')[0] }
        $b.Text = $(if ($NomesMotor.ContainsKey([string]$x.Motor)) { $NomesMotor[[string]$x.Motor] } else { 'CNF' }) + " · $p · $m"; $b.FontSize = 11; $b.Foreground = New-Brush '#8E7FA6'
        [void]$sp.Children.Add($a); [void]$sp.Children.Add($b)
        $dp = New-Object Windows.Controls.StackPanel
        $dp.VerticalAlignment = 'Center'
        $d = New-Object Windows.Controls.TextBlock
        $d.Text = Format-Dur $x.Segundos; $d.FontSize = 14; $d.FontWeight = 'Bold'; $d.HorizontalAlignment = 'Right'
        $d.Foreground = New-Brush '#FFB86B'
        [void]$dp.Children.Add($d)
        if ($diag) {
            $f = New-Object Windows.Controls.TextBlock
            $mult = Get-MultFg $diag
            $f.Text = ([double]$diag.fps_medio * $mult).ToString($(if ($mult -gt 1) { '0' } else { '0.0' }), [Globalization.CultureInfo]::GetCultureInfo('pt-BR')) + ' fps'
            if ($mult -gt 1) { $f.ToolTip = "Com frame gen ($($diag.frame_gen)). Clique para ver o FPS real." }
            $f.FontSize = 11; $f.FontWeight = 'SemiBold'; $f.HorizontalAlignment = 'Right'; $f.Foreground = New-Brush (Get-CorFps ([double]$diag.fps_medio))
            [void]$dp.Children.Add($f)
        }
        [Windows.Controls.Grid]::SetColumn($dp, 1)
        [void]$g.Children.Add($sp); [void]$g.Children.Add($dp)
        if ($diag) {
            # Clicavel: abre o diagnostico da partida.
            $card = New-Object Windows.Controls.Border
            $card.Background = New-Brush '#01FFFFFF'; $card.CornerRadius = 8; $card.Padding = '6,4'; $card.Margin = '-6,0,-6,6'
            $card.Cursor = 'Hand'; $card.ToolTip = 'Ver o diagnóstico desta partida'
            $g.Margin = '0'
            $card.Child = $g
            $card.Tag = @($diag, $x)
            $card.Add_MouseEnter({ param($o) $o.Background = New-Brush '#22FFFFFF' })
            $card.Add_MouseLeave({ param($o) $o.Background = New-Brush '#01FFFFFF' })
            $card.Add_MouseLeftButtonUp({ param($o) Show-Diag $o.Tag[0] $o.Tag[1] })
            [void]$ui.Historico.Children.Add($card)
        } else {
            [void]$ui.Historico.Children.Add($g)
        }
    }
    Update-Grafico $s
    return $s
}

# ---------- Avisos ----------
function Show-Aviso([string]$texto, [switch]$Log, [switch]$Atualizar, [switch]$Shader) {
    $ui.TxtAviso.Text = $texto
    $ui.BtnAvisoShader.Visibility = $(if ($Shader) { 'Visible' } else { 'Collapsed' })
    $ui.BtnAvisoLog.Visibility = $(if ($Log) { 'Visible' } else { 'Collapsed' })
    $ui.BtnAvisoAtualizar.Visibility = $(if ($Atualizar) { 'Visible' } else { 'Collapsed' })
    $ui.Aviso.Visibility = 'Visible'
}
$ui.BtnAvisoX.Add_Click({ $ui.Aviso.Visibility = 'Collapsed'; Remove-Item $ErroFile -ErrorAction SilentlyContinue })

# ---------- Jogo rodando ----------
$script:rodando = $null
# JoyXoff fechado para jogar: abre de novo quando o jogo fecha (ao abrir o launcher, ou com ele ja aberto)
function Resume-Joy {
    if ($Captura -or -not (Test-Path $JoyMarca)) { return }
    $jx = ([string](Get-Content $JoyMarca -TotalCount 1 -Encoding UTF8)).Trim(); Remove-Item $JoyMarca -Force -ErrorAction SilentlyContinue
    if ($jx -and (Test-Path $jx) -and -not (Get-Process Joyxoff -ErrorAction SilentlyContinue)) {
        try { Start-Process $jx -WorkingDirectory (Split-Path $jx) -WindowStyle Minimized; $script:tvVoltar = (Get-Date).AddMilliseconds(1500) } catch {}     # tvVoltar: se ele pular na frente, o launcher volta
    }
}
function Update-Rodando {
    $agora = [bool](Get-Process larp -ErrorAction SilentlyContinue)
    if ($agora) {
        $inicio = $null
        try { $inicio = ConvertTo-Data ((Get-Content $AtualFile -Raw | ConvertFrom-Json).inicio) } catch {}
        $ui.CardJogando.Visibility = 'Visible'
        if ($inicio) {
            $ui.TxtJogando.Text = Format-Dur ((Get-Date) - $inicio).TotalSeconds
            $ui.TxtJogandoSub.Text = 'desde ' + $inicio.ToString('HH:mm')
        } else { $ui.TxtJogando.Text = 'Em andamento'; $ui.TxtJogandoSub.Text = 'aberto fora do launcher' }
    }
    if ($agora -ne $script:rodando) {
        $ui.BtnJogar.IsEnabled = -not $agora
        $ui.TxtJogar.Text = $(if ($agora) { 'JOGANDO' } else { 'JOGAR' })
        $ui.IcoJogar.Visibility = $(if ($agora) { 'Collapsed' } else { 'Visible' })
        if (-not $agora) { Resume-Joy; $ui.CardJogando.Visibility = 'Collapsed'; if ($null -ne $script:rodando) { [void](Update-Stats) } }
        $script:rodando = $agora
    }
}

# ---------- Previa ----------
$ui.BtnPrevia.Add_Click({
    $modo = [int]$cfg.modo
    $res = @(& $Limpar -Modo $modo -FecharJoyxoff:([bool]$ui.ChkJoy.IsChecked) -Simular)
    $ui.PreviaTitulo.Text = "Modo: " + $Modos[$modo]
    $mb = ($res | Measure-Object MB -Sum).Sum
    $ui.PreviaSub.Text = $(if ($res.Count) { "Ao clicar em Jogar, $($res.Count) programa(s) serão fechados, liberando cerca de $([math]::Round($mb / 1024, 1)) GB. Nada é fechado agora." } else { 'Nada para fechar agora.' })
    $ui.PreviaLista.Children.Clear()
    foreach ($r in $res) {
        $g = New-Object Windows.Controls.DockPanel
        $g.Margin = '0,0,0,8'
        $t2 = New-Object Windows.Controls.TextBlock
        $t2.Text = "$($r.MB) MB"; $t2.Foreground = New-Brush '#FFB86B'; $t2.FontWeight = 'SemiBold'
        [Windows.Controls.DockPanel]::SetDock($t2, 'Right')
        $t3 = New-Object Windows.Controls.TextBlock
        $t3.Text = $(if ($r.Origem -eq 'Limpar RAM') { 'Limpar RAM' } else { 'outro app' }); $t3.Foreground = New-Brush '#8E7FA6'; $t3.FontSize = 11; $t3.Margin = '0,0,14,0'; $t3.VerticalAlignment = 'Center'
        [Windows.Controls.DockPanel]::SetDock($t3, 'Right')
        $t1 = New-Object Windows.Controls.TextBlock
        $t1.Text = $r.Programa; $t1.FontSize = 13; $t1.TextTrimming = 'CharacterEllipsis'
        [void]$g.Children.Add($t2); [void]$g.Children.Add($t3); [void]$g.Children.Add($t1)
        [void]$ui.PreviaLista.Children.Add($g)
    }
    $fica = @('Windows, antivírus, drivers e NitroSense')
    if (-not $ui.ChkJoy.IsChecked) { $fica += 'JoyXoff' }
    if ($modo -eq 3) { $fica += 'RivaTuner', 'MSI Afterburner' }
    $ui.PreviaManter.Text = 'Ficam abertos: ' + ($fica -join ', ') + '.'
    $ui.Previa.Visibility = 'Visible'
})
$ui.BtnPreviaX.Add_Click({ $ui.Previa.Visibility = 'Collapsed' })

# ---------- Jogar ----------
function Get-RamLivreGB { [double](Get-CimInstance Win32_OperatingSystem -Property FreePhysicalMemory).FreePhysicalMemory / 1MB }
$ui.BtnJogar.Add_Click({
    if (Get-Process larp -ErrorAction SilentlyContinue) { return }
    if (-not (Test-Path (Join-Path $JogoDir 'bin\larp.exe'))) { if ($TipoVodka) { Show-Aviso "O $($NomesMotor[$Motor]) não está instalado em $JogoDir. Volte para o CNF." } else { Show-Atualizar }; return }
    $modo = [int]$cfg.modo
    $joy = [bool]$ui.ChkJoy.IsChecked
    Save-Config
    $ui.Overlay.Visibility = 'Visible'
    $ui.OverlayTxt.Text = 'Limpando a RAM...'
    $ui.OverlaySub.Text = 'Modo ' + $Modos[$modo] + $(if ($joy) { ' • fechando o JoyXoff' } else { '' })
    Update-Tela
    $livreAntes = Get-RamLivreGB
    $res = @()
    # guarda onde esta o JoyXoff para abrir de novo quando o jogo fechar
    # (mesmo que ele ja estivesse fechado: com a chave ligada, ele sempre volta depois do jogo)
    if ($joy) {
        $jp = Get-Process Joyxoff -ErrorAction SilentlyContinue | Select-Object -First 1; $jx = $(if ($jp -and $jp.Path) { $jp.Path } elseif ($JoyExe) { $JoyExe })
        if ($jx) { Set-Content $JoyMarca $jx -Encoding UTF8 }
    }
    try { $res = @(& $Limpar -Modo $modo -FecharJoyxoff:$joy) } catch {}
    Start-Sleep -Milliseconds 800
    $liberou = [math]::Max(0, (Get-RamLivreGB) - $livreAntes)
    $fechados = @($res | Where-Object Fechado).Count

    # Saves sincronizados: se o outro motor tem um save mais novo, traz para este (o daqui fica guardado em Saves).
    # Qualquer erro aqui nao impede o jogo de abrir: so joga com o save que ja estava.
    $sync = ''
    try { Backup-TodosSaves } catch {}
    # com 3 motores: confere cada um dos outros (so traz se o save dele for mais novo que o daqui)
    foreach ($outro in @('vodka', 'darling', 'dgelo' | Where-Object { $_ -ne $Motor })) {
        if (-not (Test-Path (Join-Path (Get-DirMotor $outro) 'bin\larp.exe'))) { continue }
        $ui.OverlayTxt.Text = 'Sincronizando o save...'; Update-Tela
        try {
            $r = Sync-SaveEntreMotores $JogoDir (Get-DirMotor $outro) $SavesLib (Get-NomeDoMotor $Motor) (Get-NomeDoMotor $outro)
            if ($r) { $sync = " • save do $($r.De) trazido ($($r.Missao))" }
        } catch { $sync = ' • não deu para sincronizar o save (' + $_.Exception.Message + ')' }
    }

    $ui.OverlayTxt.Text = 'Abrindo o jogo...'
    $ui.OverlaySub.Text = ("$fechados programa(s) fechados • liberou {0:N1} GB de RAM" -f $liberou) + $sync
    Update-Tela
    $argumentos = '--jogo "{0}" --dados "{1}" --perfil {2} --modo {3} --lembrete {4} --controle {5} --reabrir "{6}"' -f `
        $JogoDir, $Dados, $cfg.perfil, $modo, [int]$cfg.lembrete, $(if ($cfg.controle -or $script:atalhos.mira_clique -eq '1' -or $script:atalhos.mira_r3_1p -eq '1' -or $joy) { 1 } else { 0 }), $(if ($cfg.reabrir) { $Vbs } else { '' })
    try { Sync-Teclas } catch {}
    try { [void](Repair-TeclaMira) } catch {}
    # VODKA: o tradutor de teclas (controles-vodka.ps1) so ia para a pasta do jogo ao instalar o VODKA; leva a versao do launcher
    if ($TipoVodka) { try { $cvNovo = Join-Path $Raiz 'vodka-base\controles-vodka.ps1'; $cvJogo = Join-Path $JogoDir 'bin\controles-vodka.ps1'; if ((Test-Path $cvNovo) -and (Test-Path (Split-Path $cvJogo)) -and -not ((Test-Path $cvJogo) -and (Get-FileHash $cvNovo).Hash -eq (Get-FileHash $cvJogo).Hash)) { Copy-Item $cvNovo $cvJogo -Force } } catch {} }
    # Tambem o launch.ps1 (abre o jogo: frame gen, correcao do clima...) e o ajudante do controle: leva a versao do launcher
    if ($TipoVodka) { foreach ($par in @(@('vodka-base\launch.ps1', 'bin\launch.ps1'), @('para-a-pasta-do-CNF\controle-f7.ps1', 'controle-f7.ps1'))) { try { $novo = Join-Path $Raiz $par[0]; $noJogo = Join-Path $JogoDir $par[1]; if ((Test-Path $novo) -and (Test-Path (Split-Path $noJogo)) -and -not ((Test-Path $noJogo) -and (Get-FileHash $novo).Hash -eq (Get-FileHash $noJogo).Hash)) { Copy-Item $novo $noJogo -Force } } catch {} } }
    # e a xinput1_4.dll do DGTA (R3 da mira e editor de casa do Homestead): so troca se a que esta no jogo for a nossa (outro mod pode ter a dele)
    if ($TipoVodka) { try { $novo = Join-Path $Raiz 'para-a-pasta-do-CNF\bin\xinput1_4.dll'; $noJogo = Join-Path $JogoDir 'bin\xinput1_4.dll'; if ((Test-Path $novo) -and (Test-Path $noJogo) -and (Get-FileHash $novo).Hash -ne (Get-FileHash $noJogo).Hash -and [Text.Encoding]::Unicode.GetString([IO.File]::ReadAllBytes($noJogo)).Contains('DGTA_PadExtra')) { Copy-Item $novo $noJogo -Force } } catch {} }
    # o vigia da partida anterior ainda pode estar guardando ela (jogo fechado pelo controle): so cabe um por vez
    for ($i = 0; $i -lt 400 -and (Get-Process vigia -ErrorAction SilentlyContinue); $i++) {
        if ($i -eq 0) { $ui.OverlayTxt.Text = 'Guardando a partida anterior...'; Update-Tela }
        Start-Sleep -Milliseconds 250
    }
    Start-Process -FilePath $Vigia -ArgumentList $argumentos -WorkingDirectory $Raiz

    # Fecha assim que o jogo abrir (ou depois de 25 s, se ele demorar).
    $script:espera = 0
    $t = New-Object Windows.Threading.DispatcherTimer
    $t.Interval = [TimeSpan]::FromMilliseconds(500)
    $t.Add_Tick({
        $script:espera++
        if ((Get-Process larp -ErrorAction SilentlyContinue) -or $script:espera -ge 50 -or (Test-Path $ErroFile)) { $this.Stop(); $janela.Close() }
    })
    $t.Start()
})

# ---------- Cabecalho ----------
# "Janelona": ocupa a area de trabalho (sem cobrir a barra de tarefas, para o JoyXoff continuar funcionando).
# O conteudo esta num Viewbox, entao se ajusta a qualquer tamanho de tela.
function Set-Janelona([bool]$grande) {
    $wa = [Windows.SystemParameters]::WorkArea
    $janela.WindowState = 'Normal'
    if ($grande) { $w = $wa.Width; $h = $wa.Height }
    else {
        $s = [math]::Min(1.0, [math]::Min(0.85 * $wa.Width / 1200, 0.85 * $wa.Height / 820))
        $w = [math]::Round(1200 * $s); $h = [math]::Round(820 * $s)
    }
    $janela.Width = $w; $janela.Height = $h
    $janela.Left = $wa.Left + ($wa.Width - $w) / 2; $janela.Top = $wa.Top + ($wa.Height - $h) / 2
    $ui.IcoMax.Text = $(if ($grande) { [string][char]0xE923 } else { [string][char]0xE922 })
    $ui.BtnMax.ToolTip = $(if ($grande) { 'Janela menor' } else { 'Janela grande (ocupa a tela)' })
    $script:janelona = $grande
}
$ui.Cabecalho.Add_MouseLeftButtonDown({
    param($s, $e)
    if ($e.ClickCount -eq 2) { $cfg.janelona = -not $script:janelona; Set-Janelona $cfg.janelona; Save-Config; return }
    if (-not $script:janelona) { $janela.DragMove() }
})
$ui.BtnMax.Add_Click({ $cfg.janelona = -not $script:janelona; Set-Janelona $cfg.janelona; Save-Config })
# O desenho e de 1198x818; numa janela de outro formato, estica a largura (ou altura) para preencher sem faixas pretas.
$janela.Add_SizeChanged({
    $aw = $janela.ActualWidth - 2; $ah = $janela.ActualHeight - 2
    if ($aw -le 0 -or $ah -le 0) { return }
    $a = $aw / $ah
    $ui.Raiz.Width = [math]::Max(1198, 818 * $a); $ui.Raiz.Height = [math]::Max(818, 1198 / $a)
})
if (-not $Captura) { $janela.WindowStartupLocation = 'Manual'; Set-Janelona ([bool]$cfg.janelona) }
$ui.BtnFechar.Add_Click({ $janela.Close() })
$ui.BtnMin.Add_Click({ $janela.WindowState = 'Minimized' })
$ui.BtnPasta.Add_Click({ Start-Process explorer.exe $JogoDir })
$abrirLog = {
    # Algumas versoes do CNF escrevem o relatorio em play.log.err: abre o maior dos dois.
    $err = "$LogFile.err"
    if ((Test-Path $err) -and (-not (Test-Path $LogFile) -or (Get-Item $err).Length -gt (Get-Item $LogFile).Length)) { $LogFile = $err }
    if (Test-Path $LogFile) { Start-Process notepad.exe $LogFile } else { Show-Aviso 'Ainda não há log: ele é criado quando o jogo abre.' } }
$ui.BtnLog.Add_Click($abrirLog)
$ui.BtnAvisoLog.Add_Click($abrirLog)
$ui.BtnFundo.Add_Click({
    $dlg = New-Object Microsoft.Win32.OpenFileDialog
    $dlg.Title = 'Escolha uma imagem de fundo (cancele para voltar ao fundo do jogo)'
    $dlg.Filter = 'Imagens|*.png;*.jpg;*.jpeg;*.bmp;*.webp'
    if ($dlg.ShowDialog($janela)) { $cfg.fundo = $dlg.FileName } else { $cfg.fundo = '' }
    Save-Config; Set-Fundo
})

# ---------- Graficos ----------
# As mesmas opcoes do menu F10 do CNF (data\7952987A\settings.ini) e o limite de FPS do options.ini.
$Graficos = @(
    @{ chave = 'frame_generation'; arq = 's'; nome = 'Frame gen'; dica = 'Cria quadros extras entre os reais: parece mais fluido, mas não aumenta o FPS real e pode deixar a câmera estranha ao girar rápido.'
        op = [ordered]@{ 'off' = 'Desligado'; '2x' = '2x'; '3x' = '3x'; '4x' = '4x' } }
    @{ chave = 'upscaler'; arq = 's'; nome = 'Upscaler'; dica = 'Quem aumenta a imagem até 1080p. DLSS é da NVIDIA e tem a melhor qualidade.'
        op = [ordered]@{ 'dlss' = 'DLSS'; 'fsr' = 'FSR' } }
    @{ chave = 'upscaler_mode'; arq = 's'; nome = 'Qualidade do DLSS'; dica = 'Tamanho em que a placa desenha antes de aumentar. Menor = mais FPS, imagem um pouco mais suave.'
        op = [ordered]@{ 'quality' = 'Qualidade'; 'balanced' = 'Equilibrado'; 'performance' = 'Desempenho'; 'ultra performance' = 'Ultra desempenho' } }
    @{ chave = 'texture_detail'; arq = 's'; nome = 'Texturas'; dica = 'Abaixar evita estourar a memória da placa (6 GB), o que causa as travadas longas.'
        op = [ordered]@{ 'full' = 'Máximo'; '1 level down' = '1 nível abaixo'; '2 levels down' = '2 níveis abaixo' } }
    @{ chave = 'reflex'; arq = 's'; nome = 'NVIDIA Reflex'; dica = 'Diminui o atraso entre o mouse/controle e a tela. Boost também segura a placa no clock máximo (esquenta mais).'
        op = [ordered]@{ 'off' = 'Desligado'; 'on' = 'Ligado'; 'boost' = 'Boost' } }
    @{ chave = 'ray_tracing'; arq = 'rt'; nome = 'Ray tracing'; dica = 'O jogo sempre usa ray tracing na iluminação (desligar quebra a luz). Aqui muda as sombras com ray tracing: mais alto fica mais bonito, mas pesa bastante no FPS.'
        op = [ordered]@{ 'baixo' = 'Baixo'; 'medio' = 'Médio'; 'alto' = 'Alto'; 'ultra' = 'Ultra'; 'default' = 'Do jogo (Xbox)' } }
    @{ chave = 'nevoa'; arq = 'nev'; nome = 'Névoa e luz nas casas'; dica = 'Raios de sol, neblina e a luz das lâmpadas no ar. No Baixo aparecem listras na luz dentro das casas; o Médio deixa a luz mais bonita. Alto e Ultra pesam mais. Vale quando o jogo abrir de novo.'
        op = [ordered]@{ 'low' = 'Baixo'; 'medium' = 'Médio'; 'high' = 'Alto'; 'ultra' = 'Ultra'; 'default' = 'Do jogo' } }
    @{ chave = 'motion_blur'; arq = 's'; nome = 'Desfoque de movimento'; dica = 'Borrão ao mexer a câmera.'
        op = [ordered]@{ 'off' = 'Desligado'; 'on' = 'Ligado' } }
    @{ chave = 'frame_rate'; arq = 'o'; nome = 'Limite de FPS'; dica = 'O máximo que o jogo tenta alcançar (30 é o do próprio jogo).'
        op = [ordered]@{ '30' = '30'; '40' = '40'; '60' = '60' } }
    @{ chave = 'weather_fix'; arq = 'o'; vazio = '0'; nome = 'Clima e chuva'; dica = 'Experimental. Nesta versão do jogo o clima fica preso e quase não chove. Isto faz o tempo e as estações andarem de novo e liga junto a correção da chuva, para a chuva cair de verdade quando o tempo fecha. Vale quando o jogo abrir de novo.'
        op = [ordered]@{ '0' = 'Desligado'; '1' = 'Ligado' } }
    @{ chave = 'stream_budget'; arq = 'o'; nome = 'Memória da placa (VRAM)'; dica = 'Quanto dos 6 GB da placa o jogo usa para texturas e cenário. Menos = menos travadas longas e crash; baixo demais, as texturas demoram a carregar ou piscam. 3,3 GB foi o que ficou melhor.'
        op = [ordered]@{ '2500' = '2,5 GB'; '3000' = '3 GB'; '3300' = '3,3 GB'; '3600' = '3,6 GB'; 'default' = 'Do jogo (~4 GB)' } }
)
# Aba Extras: opcoes finas do settings.ini (as do F10). leve = valor do botao "Leve"
$opNivel = { [ordered]@{ 'low' = 'Baixo'; 'medium' = 'Médio'; 'high' = 'Alto'; 'ultra' = 'Ultra'; 'default' = 'Do jogo' } }
$opLiga  = { [ordered]@{ 'off' = 'Desligado'; 'on' = 'Ligado'; 'default' = 'Do jogo' } }
$opDist  = { [ordered]@{ '0.25' = 'Perto'; '0.5' = 'Médio'; '1' = 'Normal'; '2' = 'Longe'; 'default' = 'Do jogo' } }
$GrafExtras = @(
    @{ secao = 'SOMBRAS'; chave = 'directional_shadow_quality'; nome = 'Sombras do sol'; dica = 'Pesa bastante.'; op = (& $opNivel); leve = 'low' }
    @{ chave = 'local_shadow_quality'; nome = 'Sombras das luzes'; dica = 'Postes, faróis e luzes de dentro. Pesa bastante.'; op = (& $opNivel); leve = 'low' }
    @{ chave = 'shadow_soft_shadows'; nome = 'Sombras suaves'; dica = 'Borda das sombras mais macia.'; op = (& $opNivel); leve = 'low' }
    @{ chave = 'shadow_grass_shadows'; nome = 'Sombras da grama'; dica = ''; op = (& $opNivel); leve = 'low' }
    @{ chave = 'shadow_long_shadows'; nome = 'Sombras longas'; dica = 'Sombras compridas de manhã e no fim da tarde.'; op = (& $opLiga); leve = 'off' }
    @{ chave = 'shadow_particle_shadows'; nome = 'Sombras de partículas'; dica = 'Sombra de fumaça e poeira.'; op = (& $opLiga); leve = 'off' }
    @{ secao = 'ÁGUA'; chave = 'water_quality'; nome = 'Qualidade da água'; dica = ''; op = (& $opNivel); leve = 'low' }
    @{ chave = 'water_simulation_quality'; nome = 'Movimento da água'; dica = 'Ondas e respingos.'; op = (& $opNivel); leve = 'low' }
    @{ chave = 'water_lighting_quality'; nome = 'Luz na água'; dica = ''; op = (& $opNivel); leve = 'low' }
    @{ chave = 'water_reflection_ssr'; nome = 'Reflexos na água'; dica = ''; op = (& $opLiga); leve = 'off' }
    @{ secao = 'REFLEXOS E LUZ'; chave = 'reflection_quality'; nome = 'Reflexos'; dica = 'Carros, vidros e chão molhado. Pesa bastante.'; op = (& $opNivel); leve = 'low' }
    @{ chave = 'mirror_quality'; nome = 'Espelhos'; dica = ''; op = (& $opNivel); leve = 'low' }
    @{ chave = 'global_illumination_quality'; nome = 'Iluminação geral'; dica = 'Luz que rebate no cenário. Muito baixo pode deixar lugares fechados estranhos.'; op = (& $opNivel); leve = 'default' }
    @{ secao = 'PERSONAGENS E CENÁRIO'; chave = 'hair_simulation_quality'; nome = 'Cabelo (movimento)'; dica = ''; op = (& $opNivel); leve = 'default' }
    @{ chave = 'hair_gpu_memory_budget'; nome = 'Cabelo (memória da placa)'; dica = 'No alto gasta memória da placa.'; op = (& $opNivel); leve = 'default' }
    @{ chave = 'tree_quality'; nome = 'Árvores'; dica = ''; op = (& $opNivel); leve = 'low' }
    @{ chave = 'grass_lod'; nome = 'Distância da grama'; dica = 'Até onde a grama aparece com detalhe.'; op = (& $opDist); leve = '0.25' }
    @{ chave = 'object_detail_distance'; nome = 'Distância dos objetos'; dica = 'Até onde os objetos aparecem com detalhe. Pesa bastante.'; op = (& $opDist); leve = '0.25' }
    @{ chave = 'particle_quality'; nome = 'Partículas'; dica = 'Fumaça, fogo e explosões.'; op = (& $opNivel); leve = 'low' }
)
# botao "Padrão" da aba Extras: como estava configurado em 10/12/2026 (escolha do usuario)
$ExtrasPadrao = @{
    directional_shadow_quality = 'low'; local_shadow_quality = 'low'; shadow_soft_shadows = 'default'; shadow_grass_shadows = 'low'; shadow_long_shadows = 'off'; shadow_particle_shadows = 'off'
    water_quality = 'default'; water_simulation_quality = 'default'; water_lighting_quality = 'default'; water_reflection_ssr = 'default'
    reflection_quality = 'low'; mirror_quality = 'low'; global_illumination_quality = 'default'
    hair_simulation_quality = 'default'; hair_gpu_memory_budget = 'default'; tree_quality = 'low'; grass_lod = '0.25'; object_detail_distance = '0.25'; particle_quality = 'default'
}
foreach ($g in $GrafExtras) { $g.arq = 's'; $g.extra = $true }
# So no VODKA: opcoes que aliviam o processador na cidade. A de distancia (draw_scale) fica no lugar da object_detail_distance, que ele nao conhece.
if ($TipoVodka) {
    $GrafExtras = @($GrafExtras | Where-Object { $_.chave -ne 'object_detail_distance' })
    $Graficos += @(
        @{ chave = 'traffic_density'; arq = 's'; vazio = 'default'; nome = 'Trânsito'; dica = 'Quantos carros aparecem na rua. Menos carros aliviam o processador.'
            op = [ordered]@{ '25%' = 'Bem pouco'; '50%' = 'Metade'; '75%' = 'Um pouco menos'; 'default' = 'Do jogo' } }
        @{ chave = 'crowd_density'; arq = 's'; vazio = 'default'; nome = 'Pedestres'; dica = 'Quantas pessoas aparecem na rua. Menos gente alivia o processador.'
            op = [ordered]@{ '25%' = 'Bem pouco'; '50%' = 'Metade'; '75%' = 'Um pouco menos'; 'default' = 'Do jogo' } }
        @{ chave = 'draw_scale'; arq = 's'; vazio = 'default'; nome = 'Distância dos objetos'; dica = 'Até onde os objetos aparecem com detalhe. Mais perto alivia o processador, mas as coisas surgem mais de perto.'
            op = [ordered]@{ '30%' = 'Bem perto'; '50%' = 'Perto'; '70%' = 'Médio'; 'default' = 'Do jogo' } }
    )
}
# So no DGelo 1.4+ (o pacote dele traz a pasta rt-off): desligar o ray tracing. No VODKA e nos DGelo mais antigos a imagem quebra.
if ($Motor -eq 'dgelo' -and (Test-Path (Join-Path $JogoDir 'bin\shader-replace\rt-off'))) {
    $iRt = [array]::FindIndex([object[]]$Graficos, [Predicate[object]] { param($x) $x.chave -eq 'ray_tracing' })
    $Graficos[$iRt].nome = 'Sombras do ray tracing'
    $Graficos[$iRt].dica = 'Muda as sombras com ray tracing: mais alto fica mais bonito, mas pesa bastante no FPS. Só vale com o ray tracing ligado.'
    $rtLiga = @{ chave = 'rt_hardware'; arq = 'o'; vazio = '1'; nome = 'Ray tracing'; dica = 'Ligado é o normal. Desligado (experimental) usa uma luz mais simples e libera memória da placa: sombras e reflexos ficam piores, e vidros e fumaça podem ficar claros demais. Vale quando o jogo abrir de novo.'
        op = [ordered]@{ '1' = 'Ligado'; '0' = 'Desligado' } }
    $Graficos = @($Graficos[0..($iRt - 1)]) + $rtLiga + @($Graficos[$iRt..($Graficos.Count - 1)])
}
# So no VODKA 0.7.3+, e so com o arquivo do DLSS 5 instalado (bin\dlss-nr-compat para RTX 20/30/40, bin\dlss para RTX 50): DLSS 5, experimental
if ($Motor -in 'vodka', 'dgelo' -and ((Test-Path (Join-Path $JogoDir 'bin\dlss-nr-compat\nvngx_dlssnr.dll')) -or (Test-Path (Join-Path $JogoDir 'bin\dlss\nvngx_dlssnr.dll')))) {
    $iNr = [array]::FindIndex([object[]]$Graficos, [Predicate[object]] { param($x) $x.chave -eq 'upscaler_mode' }) + 1
    $nr = @(
        @{ chave = 'neural_rendering'; arq = 's'; vazio = 'default'; igual = @{ 'default' = 'off' }; nome = 'DLSS 5 (experimental)'; dica = 'IA da NVIDIA que deixa a imagem final mais realista. Pesa muito na placa e na memória dela: o FPS cai. Precisa do DLSS ligado. Se o jogo fechar, desligue aqui. Também liga e desliga no F10 com o jogo aberto.'
            op = [ordered]@{ 'off' = 'Desligado'; 'on' = 'Ligado' } }
        @{ chave = 'neural_rendering_scale'; arq = 's'; vazio = 'default'; igual = @{ 'default' = '100%' }; nome = 'Resolução do DLSS 5'; dica = 'Tamanho em que a IA trabalha. Menor = mais leve, com menos detalhe. A tela continua em 1080p.'
            op = [ordered]@{ '100%' = '100%'; '75%' = '75%'; '50%' = '50%' } }
    )
    $Graficos = @($Graficos[0..($iNr - 1)]) + $nr + @($Graficos[$iNr..($Graficos.Count - 1)])
}
# So no DGelo que sabe ajustar a memoria da placa sozinho (bin\ajuste-memoria.txt = tamanho do larp.exe que tem isso; o launch.ps1 confere igual)
$temAjusteMem = $false
if ($Motor -eq 'dgelo') { try { $temAjusteMem = [long](Get-Content (Join-Path $JogoDir 'bin\ajuste-memoria.txt') -TotalCount 1 -ErrorAction Stop) -eq (Get-Item (Join-Path $JogoDir 'bin\larp.exe')).Length } catch {} }
if ($temAjusteMem) {
    $iMem = [array]::FindIndex([object[]]$Graficos, [Predicate[object]] { param($x) $x.chave -eq 'stream_budget' })
    $memAuto = @{ chave = 'stream_auto'; arq = 'o'; vazio = '0'; nome = 'Ajuste automático da memória'; dica = 'Experimental. Quando a placa passa do limite, o jogo usa menos memória em texturas e cenário, e volta ao normal quando sobra espaço. A opção "Memória da placa (VRAM)" vira o máximo. Pode travar menos, mas algumas texturas podem ficar mais simples. Vale quando o jogo abrir de novo.'
        op = [ordered]@{ '0' = 'Desligado'; '1' = 'Ligado' } }
    $Graficos = @($Graficos[0..$iMem]) + $memAuto + @($(if ($iMem + 1 -lt $Graficos.Count) { $Graficos[($iMem + 1)..($Graficos.Count - 1)] }))
}
# valor de VRAM fora da lista (mudado a mao no options.ini): aparece como opcao tambem
$vramAtual = $(try { foreach ($l in [IO.File]::ReadAllLines($OptionsIni)) { if ($l -match '^\s*stream_budget\s*=\s*(\S+)') { $matches[1].ToLower() } } } catch { '' })
$gv = $Graficos | Where-Object { $_.chave -eq 'stream_budget' }
if ($vramAtual -match '^\d+$' -and -not $gv.op.Contains($vramAtual)) { $gv.op.Insert(0, $vramAtual, ('{0:0.0} GB' -f ([double]$vramAtual / 1000)).Replace('.', ',')) }
# Botao "Padrão": como estava configurado em 10/12/2026 (escolha do usuario)
$GrafPadrao = [ordered]@{ ray_tracing = 'baixo'; frame_generation = '4x'; upscaler = 'dlss'; upscaler_mode = 'performance'; texture_detail = 'full'; reflex = 'on'; motion_blur = 'off'; frame_rate = '60'; stream_budget = '3300' }
$GrafProntos = @{
    fps    = @{ frame_generation = 'off'; upscaler = 'dlss'; upscaler_mode = 'performance'; texture_detail = '1 level down'; reflex = 'on'; motion_blur = 'off' }
    equil  = @{ frame_generation = 'off'; upscaler = 'dlss'; upscaler_mode = 'balanced'; texture_detail = '1 level down'; reflex = 'on'; motion_blur = 'off' }
    bonito = @{ upscaler = 'dlss'; upscaler_mode = 'quality'; texture_detail = 'full'; reflex = 'on'; motion_blur = 'off' }
}
if ($TipoVodka) { foreach ($k in 'traffic_density', 'crowd_density', 'draw_scale') { $GrafProntos.fps[$k] = '50%' } }
# Botao "RTX4050" (so no VODKA): configuracao completa testada numa RTX 4050 de 6 GB. Vale para as duas abas e para o que so existe no F10.
$GrafRtx4050 = [ordered]@{
    ray_tracing = 'baixo'; frame_generation = '4x'; upscaler = 'dlss'; upscaler_mode = 'performance'; texture_detail = '2 levels down'; reflex = 'on'; motion_blur = 'off'; frame_rate = '60'; stream_budget = '3000'
    traffic_density = 'default'; crowd_density = 'default'; draw_scale = 'default'
    directional_shadow_quality = 'low'; local_shadow_quality = 'low'; shadow_soft_shadows = 'low'; shadow_grass_shadows = 'low'; shadow_long_shadows = 'off'; shadow_particle_shadows = 'off'
    water_quality = 'low'; water_simulation_quality = 'low'; water_lighting_quality = 'low'; water_reflection_ssr = 'off'
    reflection_quality = 'low'; mirror_quality = 'low'; global_illumination_quality = 'default'; nevoa = 'low'
    hair_simulation_quality = 'default'; hair_gpu_memory_budget = 'default'; tree_quality = 'low'; grass_lod = '0.25'; particle_quality = 'low'
    upscaler_sharpening = '0.5'; directional_screen_space_shadow_quality = '0'; small_cull_threshold = '2'; imposter_quality = 'low'; vehicle_lod_bias = '1'; vehicle_hd_count = '2'; weapon_max_texture_quality = 'medium'
}
# Botao "RTX3050" (so no VODKA): PC de mesa com RTX 3050 de 8 GB. Igual ao RTX4050, menos: textura melhor (8 GB de memoria) e frame gen 2x (o 4x pesa mais nas RTX 30).
$GrafRtx3050 = [ordered]@{}; foreach ($k in $GrafRtx4050.Keys) { $GrafRtx3050[$k] = $GrafRtx4050[$k] }
$GrafRtx3050.texture_detail = '1 level down'; $GrafRtx3050.frame_generation = '2x'
# Ray tracing: um nivel do launcher = as 4 opcoes de sombra com ray tracing do settings.ini juntas
$RtNiveis = [ordered]@{
    baixo   = [ordered]@{ rt_directional_shadows = 'low'; rt_local_shadows = 'low'; rt_lod_light_shadows = 'off'; rt_dynamic_shadows = 'off' }
    medio   = [ordered]@{ rt_directional_shadows = 'medium'; rt_local_shadows = 'medium'; rt_lod_light_shadows = 'off'; rt_dynamic_shadows = 'on' }
    alto    = [ordered]@{ rt_directional_shadows = 'high'; rt_local_shadows = 'high'; rt_lod_light_shadows = 'on'; rt_dynamic_shadows = 'on' }
    ultra   = [ordered]@{ rt_directional_shadows = 'ultra'; rt_local_shadows = 'ultra'; rt_lod_light_shadows = 'on'; rt_dynamic_shadows = 'on' }
    default = [ordered]@{ rt_directional_shadows = 'default'; rt_local_shadows = 'default'; rt_lod_light_shadows = 'default'; rt_dynamic_shadows = 'default' }
}
# Nevoa: um botao do launcher = as 2 opcoes de nevoa do settings.ini juntas
$NevoaChaves = 'volumetrics_quality', 'volumetrics_lighting_quality'
function Get-ArqGrafico([string]$arq) { if ($arq -eq 'o') { $OptionsIni } else { $GraficosIni } }
function Get-Grafico([string]$chave, [string]$arq) {
    if ($script:grafEspiar -and $script:grafEspiar.ContainsKey($chave)) { return [string]$script:grafEspiar[$chave] }
    if ($arq -eq 'nev') { $v = (Get-Grafico $NevoaChaves[0] 's').ToLower(); return $(if ($v) { $v } else { 'default' }) }
    if ($arq -eq 'rt') {
        $atual = @{}; foreach ($k in $RtNiveis.baixo.Keys) { $v = (Get-Grafico $k 's').ToLower(); $atual[$k] = $(if ($v) { $v } else { 'default' }) }
        foreach ($n in $RtNiveis.Keys) { $igual = $true; foreach ($k in $RtNiveis[$n].Keys) { if ($atual[$k] -ne $RtNiveis[$n][$k]) { $igual = $false } }; if ($igual) { return $n } }
        # mexido a mao (F10): vale o nivel das sombras do sol
        $porSol = @{ low = 'baixo'; medium = 'medio'; high = 'alto'; ultra = 'ultra'; default = 'default' }
        return [string]$porSol[$atual['rt_directional_shadows']]
    }
    $p = Get-ArqGrafico $arq
    if (Test-Path $p) {
        foreach ($l in [IO.File]::ReadAllLines($p)) { if ($l -match ('^\s*' + [regex]::Escape($chave) + '\s*=\s*(.*?)\s*$')) { return $matches[1] } }
    }
    return ''
}
function Set-Grafico([string]$chave, [string]$valor, [string]$arq) {
    if ($arq -eq 'rt') { if ($RtNiveis.Contains($valor)) { foreach ($k in $RtNiveis[$valor].Keys) { Set-Grafico $k $RtNiveis[$valor][$k] 's' } }; return }
    if ($arq -eq 'nev') { foreach ($k in $NevoaChaves) { Set-Grafico $k $valor 's' }; return }
    $p = Get-ArqGrafico $arq
    if (-not (Test-Path $p)) { return }
    $t = [IO.File]::ReadAllText($p)
    $re = '(?m)^[ \t]*' + [regex]::Escape($chave) + '[ \t]*=.*?(?=\r?$)'
    if ([regex]::IsMatch($t, $re)) { $t = [regex]::Replace($t, $re, "$chave = $valor", 1) }
    elseif ($t -match '(?m)^\[picture\][ \t]*\r?$') { $t = [regex]::Replace($t, '(?m)^\[picture\][ \t]*(?=\r?$)', "[picture]`n$chave = $valor", 1) }
    else { $t = $t.TrimEnd() + "`n$chave = $valor`n" }
    [IO.File]::WriteAllText($p, $t, (New-Object Text.UTF8Encoding $false))
}
$script:grafPilulas = @{}; $script:grafCarregando = $false; $script:grafPend = @{}
function Show-GrafSalvo([string]$txt) {
    if (Get-Process larp -ErrorAction SilentlyContinue) { $ui.TxtGrafAviso.Foreground = New-Brush '#FFB86B'; $ui.TxtGrafAviso.Text = 'Salvo. O jogo está aberto: vale quando abrir de novo (ou mude pelo F10).' }
    else { $ui.TxtGrafAviso.Foreground = New-Brush '#3DDC84'; $ui.TxtGrafAviso.Text = $txt }
}
foreach ($g in @($Graficos) + @($GrafExtras)) {
    if ($g.secao) {
        $tsec = New-Object Windows.Controls.TextBlock; $tsec.Text = $g.secao; $tsec.Style = $janela.FindResource('Label'); $tsec.Margin = $(if ($ui.ListaExtras.Children.Count) { '0,8,0,10' } else { '0,0,0,10' })
        [void]$ui.ListaExtras.Children.Add($tsec)
    }
    $linha = New-Object Windows.Controls.DockPanel
    $linha.Margin = '0,0,0,14'
    $esq = New-Object Windows.Controls.StackPanel
    $esq.Width = 290; $esq.Margin = '0,0,16,0'
    $t1 = New-Object Windows.Controls.TextBlock
    $t1.Text = $g.nome; $t1.FontSize = 14; $t1.FontWeight = 'SemiBold'
    $t2 = New-Object Windows.Controls.TextBlock
    $t2.Text = $g.dica; $t2.FontSize = 11.5; $t2.Foreground = New-Brush '#A99BBE'; $t2.TextWrapping = 'Wrap'; $t2.Margin = '0,2,0,0'
    [void]$esq.Children.Add($t1); [void]$esq.Children.Add($t2)
    [Windows.Controls.DockPanel]::SetDock($esq, 'Left')
    $wrap = New-Object Windows.Controls.WrapPanel
    $wrap.VerticalAlignment = 'Center'
    $lista = @()
    foreach ($k in $g.op.Keys) {
        $r = New-Object Windows.Controls.RadioButton
        $r.Style = $pilulaStyle; $r.GroupName = 'graf_' + $g.chave; $r.Content = $g.op[$k]; $r.Margin = '0,0,6,6'
        $r.Tag = @{ chave = $g.chave; valor = $k; arq = $g.arq }
        $r.Add_Checked({ param($s) if ($script:grafCarregando) { return }; if ($s.Tag.arq -eq 'rt') { foreach ($k in $RtNiveis.baixo.Keys) { $script:grafPend.Remove($k) } }; if ($s.Tag.arq -eq 'nev') { foreach ($k in $NevoaChaves) { $script:grafPend.Remove($k) } }; $script:grafPend[$s.Tag.chave] = $s.Tag; Update-GrafPendente })
        [void]$wrap.Children.Add($r); $lista += $r
    }
    $script:grafPilulas[$g.chave] = $lista
    [void]$linha.Children.Add($esq); [void]$linha.Children.Add($wrap)
    if (-not $g.dica) { $t2.Visibility = 'Collapsed' }
    [void]$(if ($g.extra) { $ui.ListaExtras } else { $ui.ListaGraficos }).Children.Add($linha)
}
# Memoria virtual do Windows (arquivo de paginacao fixo 16-20 GB: o Windows aumentar ele no meio do jogo derrubava o CNF)
$PfScript = Join-Path $Raiz 'ajustar-memoria-virtual.ps1'
$linhaPf = New-Object Windows.Controls.DockPanel; $linhaPf.Margin = '0,6,0,14'
$esqPf = New-Object Windows.Controls.StackPanel; $esqPf.Width = 290; $esqPf.Margin = '0,0,16,0'
$tPf1 = New-Object Windows.Controls.TextBlock; $tPf1.Text = 'Memória virtual do Windows'; $tPf1.FontSize = 14; $tPf1.FontWeight = 'SemiBold'
$tPf2 = New-Object Windows.Controls.TextBlock; $tPf2.FontSize = 11.5; $tPf2.Foreground = New-Brush '#A99BBE'; $tPf2.TextWrapping = 'Wrap'; $tPf2.Margin = '0,2,0,0'
$tPf2.Text = 'Arquivo de paginação fixo em 16 a 20 GB, para o Windows não aumentar ele no meio do jogo (isso fazia o jogo fechar sozinho). Vale para o PC todo e não precisa clicar em Salvar.'
[void]$esqPf.Children.Add($tPf1); [void]$esqPf.Children.Add($tPf2)
[Windows.Controls.DockPanel]::SetDock($esqPf, 'Left')
$dirPf = New-Object Windows.Controls.StackPanel; $dirPf.VerticalAlignment = 'Center'
$ui.TxtPfEstado = New-Object Windows.Controls.TextBlock; $ui.TxtPfEstado.FontSize = 13; $ui.TxtPfEstado.TextWrapping = 'Wrap'; $ui.TxtPfEstado.Margin = '0,0,0,6'
$ui.BtnPfAjustar = New-Object Windows.Controls.Button; $ui.BtnPfAjustar.Style = $janela.FindResource('Seletor'); $ui.BtnPfAjustar.HorizontalAlignment = 'Left'
$ui.BtnPfAjustar.Content = 'Ajustar (pede administrador)'
[void]$dirPf.Children.Add($ui.TxtPfEstado); [void]$dirPf.Children.Add($ui.BtnPfAjustar)
[void]$linhaPf.Children.Add($esqPf); [void]$linhaPf.Children.Add($dirPf)
[void]$ui.ListaGraficos.Children.Add($linhaPf)
function Update-MemoriaVirtual {
    try {
        $auto = (Get-CimInstance Win32_ComputerSystem).AutomaticManagedPagefile
        $pf = Get-CimInstance Win32_PageFileSetting | Where-Object { $_.Name -ieq 'C:\pagefile.sys' } | Select-Object -First 1
        $uso = Get-CimInstance Win32_PageFileUsage | Where-Object { $_.Name -ieq 'C:\pagefile.sys' } | Select-Object -First 1
        $ok = (-not $auto) -and $pf -and $pf.InitialSize -ge 16384 -and $pf.MaximumSize -ge $pf.InitialSize
        if ($ok -and $uso -and $uso.AllocatedBaseSize -lt 16384) { $ui.TxtPfEstado.Text = 'Ajustado: reinicie o PC para valer.'; $ui.TxtPfEstado.Foreground = New-Brush '#FFB86B' }
        elseif ($ok) { $ui.TxtPfEstado.Text = ('Ativo: fixo em {0} a {1} GB.' -f [int]($pf.InitialSize / 1024), [int]($pf.MaximumSize / 1024)); $ui.TxtPfEstado.Foreground = New-Brush '#3DDC84' }
        elseif ($auto -or -not $pf) { $ui.TxtPfEstado.Text = 'Não ajustado: o Windows controla sozinho (pode fazer o jogo fechar).'; $ui.TxtPfEstado.Foreground = New-Brush '#FF6B6B' }
        else { $ui.TxtPfEstado.Text = ('Não ajustado: {0} a {1} GB (pouco).' -f [int]($pf.InitialSize / 1024), [int]($pf.MaximumSize / 1024)); $ui.TxtPfEstado.Foreground = New-Brush '#FF6B6B' }
        $ui.BtnPfAjustar.Visibility = $(if ($ok) { 'Collapsed' } else { 'Visible' })
    } catch { $ui.TxtPfEstado.Text = 'Não consegui ler a memória virtual.'; $ui.TxtPfEstado.Foreground = New-Brush '#FFB86B' }
}
$script:pfProc = $null
$script:pfTimer = New-Object Windows.Threading.DispatcherTimer; $script:pfTimer.Interval = [TimeSpan]::FromSeconds(1)
$script:pfTimer.Add_Tick({ if (-not $script:pfProc -or $script:pfProc.HasExited) { $this.Stop(); $script:pfProc = $null; $ui.BtnPfAjustar.IsEnabled = $true; Update-MemoriaVirtual } })
$ui.BtnPfAjustar.Add_Click({
    if (-not (Test-Path $PfScript)) { return }
    $txt = "Fixar a memória virtual do Windows em 16 a 20 GB?`n`nO Windows vai pedir permissão de administrador. Depois é preciso reiniciar o PC para valer.`nUsa até 20 GB do disco C:."
    if ([Windows.MessageBox]::Show($janela, $txt, 'Memória virtual', 'YesNo', 'Question') -ne 'Yes') { return }
    try {
        $script:pfProc = Start-Process powershell.exe -Verb RunAs -PassThru -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "{0}"' -f $PfScript)
        $ui.BtnPfAjustar.IsEnabled = $false; $ui.TxtPfEstado.Text = 'Ajustando...'; $script:pfTimer.Start()
    } catch { $ui.TxtPfEstado.Text = 'Cancelado (sem permissão de administrador).'; $ui.TxtPfEstado.Foreground = New-Brush '#FFB86B' }
})
# Shader heap da NVIDIA: no padrao do driver (512 MB) a placa "some" no meio do jogo (erro 0x887A0005, o jogo fecha sozinho).
# O CNF tem o comando que cria o perfil "Larp (shader heap)" no driver; vale para todo larp.exe (CNF e VODKA).
$linhaSh = New-Object Windows.Controls.DockPanel; $linhaSh.Margin = '0,0,0,14'
$esqSh = New-Object Windows.Controls.StackPanel; $esqSh.Width = 290; $esqSh.Margin = '0,0,16,0'
$tSh1 = New-Object Windows.Controls.TextBlock; $tSh1.Text = 'Memória de shaders da NVIDIA'; $tSh1.FontSize = 14; $tSh1.FontWeight = 'SemiBold'
$tSh2 = New-Object Windows.Controls.TextBlock; $tSh2.FontSize = 11.5; $tSh2.Foreground = New-Brush '#A99BBE'; $tSh2.TextWrapping = 'Wrap'; $tSh2.Margin = '0,2,0,0'
$tSh2.Text = 'No padrão do driver (512 MB) o jogo pode fechar sozinho no meio da partida. Subir resolve. Aqui mostra o motor em uso; o botão ajusta todos os motores de uma vez e não precisa clicar em Salvar.'
[void]$esqSh.Children.Add($tSh1); [void]$esqSh.Children.Add($tSh2)
[Windows.Controls.DockPanel]::SetDock($esqSh, 'Left')
$dirSh = New-Object Windows.Controls.StackPanel; $dirSh.VerticalAlignment = 'Center'
$ui.TxtShEstado = New-Object Windows.Controls.TextBlock; $ui.TxtShEstado.FontSize = 13; $ui.TxtShEstado.TextWrapping = 'Wrap'; $ui.TxtShEstado.Margin = '0,0,0,6'
$ui.BtnShAjustar = New-Object Windows.Controls.Button; $ui.BtnShAjustar.Style = $janela.FindResource('Seletor'); $ui.BtnShAjustar.HorizontalAlignment = 'Left'
$ui.BtnShAjustar.Content = 'Corrigir (pede administrador)'
[void]$dirSh.Children.Add($ui.TxtShEstado); [void]$dirSh.Children.Add($ui.BtnShAjustar)
[void]$linhaSh.Children.Add($esqSh); [void]$linhaSh.Children.Add($dirSh)
[void]$ui.ListaGraficos.Children.Add($linhaSh)
function Get-LarpComPerfil {
    # o DarlingLucia (e o CNF antigo) tem o "nv-profile" que le e grava com --mb
    $c = @(Join-Path $DarlingDir 'bin\larp.exe') + @(Join-Path $CnfDir 'bin\larp.exe') + @(Get-ChildItem 'C:\Jogos' -Directory -Filter 'CNF-Larp-v*' -ErrorAction SilentlyContinue | Sort-Object Name -Descending | ForEach-Object { Join-Path $_.FullName 'bin\larp.exe' })
    foreach ($p in $c) { if (Test-Path $p) { return $p } }
    return ''
}
# O perfil da NVIDIA vale por programa: o VODKA tem o "nvprofile" dele (sem --mb; sem administrador so confere).
function Get-ExesPerfilMotores {
    $l = @()
    foreach ($m in @('vodka', 'dgelo')) { $e = Join-Path (Get-DirMotor $m) 'bin\larp.exe'; if (Test-Path $e) { $l += @{ motor = $m; exe = $e } } }
    $l
}
function Get-HeapMotorVodka([string]$exe) {
    # 0 = nao ajustado; >0 = ajustado (0xC0000000 = 3072 MB pela leitura do CNF); -1 = nao deu para conferir
    try {
        $o = Join-Path $env:TEMP 'dgta-nvprofile.txt'
        $p = Start-Process $exe -ArgumentList 'nvprofile' -NoNewWindow -Wait -PassThru -RedirectStandardOutput $o -RedirectStandardError "$o.err"
        $txt = (Get-Content $o, "$o.err" -Raw -ErrorAction SilentlyContinue) -join ' '
        if ($p.ExitCode -eq 0 -and $txt -match 'is set') { if ($txt -match '0x001abc0f = 0x([0-9a-fA-F]+)' -and $matches[1] -ne 'c0000000') { return 2048 }; return 3072 }
        if ($p.ExitCode -eq 2) { return 0 }
        if ($p.ExitCode -eq 3) { return -2 }   # nada a fazer (sem NVIDIA)
    } catch {}
    -1
}
function Get-ShaderHeap {
    # @{ nvidia; mb (0 = padrao 512); erro }
    $r = @{ nvidia = $false; mb = -1; erro = '' }
    try { $r.nvidia = [bool](@(Get-CimInstance Win32_VideoController | Where-Object { $_.Name -match 'NVIDIA' }).Count) } catch {}
    if (-not $r.nvidia) { return $r }
    if ($Motor -in 'vodka', 'dgelo') {
        # VODKA: confere o perfil do proprio larp.exe (o DarlingLucia usa o caminho do CNF, abaixo)
        $mb = Get-HeapMotorVodka (Join-Path $JogoDir 'bin\larp.exe')
        if ($mb -ge 0) { $r.mb = $mb; return $r }
        if ($mb -eq -2) { $r.nvidia = $false; return $r }
        $r.erro = 'sem dado'; return $r
    }
    $exe = Get-LarpComPerfil
    if ($exe) {
        try {
            $o = (& $exe nv-profile 2>&1 | ForEach-Object { "$_" }) -join ' '
            if ($o -match 'shader heap (\d+) MiB') { $r.mb = [int]$matches[1]; return $r }
            if ($o -match 'not set|512 MiB') { $r.mb = 0; return $r }
        } catch {}
    }
    # sem o CNF: o que o ultimo log disser
    foreach ($d in @($JogoDir)) {
        $log = Join-Path $d 'logs\play.log'
        if (-not (Test-Path $log)) { continue }
        try {
            $fs = [IO.File]::Open($log, 'Open', 'Read', 'ReadWrite'); $sr = New-Object IO.StreamReader($fs); $txt = $sr.ReadToEnd(); $sr.Close()
            if ($txt -match 'shader heap: (\d+) MiB, from the driver profile') { $r.mb = [int]$matches[1]; return $r }
            if ($txt -match 'shader heap setting is set') { $r.mb = 1024; return $r }
            if ($txt -match "shader heap: 512 MiB, the driver's default|shader heap is at default 512|shader heap setting is not set") { $r.mb = 0; return $r }
        } catch {}
    }
    $r.erro = 'sem dado'; return $r
}
function Update-ShaderHeap {
    $h = Get-ShaderHeap
    $script:shaderHeap = $h
    $mostrar = $true
    if (-not $h.nvidia) { $ui.TxtShEstado.Text = 'Não precisa: a placa não é NVIDIA.'; $ui.TxtShEstado.Foreground = New-Brush '#A99BBE'; $mostrar = $false }
    elseif ($h.mb -ge 1024) { $ui.TxtShEstado.Text = "Ativo: $($h.mb) MB."; $ui.TxtShEstado.Foreground = New-Brush '#3DDC84'; $mostrar = ($h.mb -lt 2048) }
    elseif ($h.mb -eq 0) { $ui.TxtShEstado.Text = 'Não ajustado: 512 MB, o padrão do driver (pode fazer o jogo fechar).'; $ui.TxtShEstado.Foreground = New-Brush '#FF6B6B' }
    else { $ui.TxtShEstado.Text = 'Não deu para conferir (jogue uma vez e abra aqui de novo).'; $ui.TxtShEstado.Foreground = New-Brush '#FFB86B' }
    if ($h.nvidia -and $h.mb -ge 1024 -and $h.mb -lt 2048) { $ui.BtnShAjustar.Content = 'Subir para 2048 MB (pede administrador)' } else { $ui.BtnShAjustar.Content = 'Corrigir (pede administrador)' }
    $ui.BtnShAjustar.Visibility = $(if ($mostrar -and ((Get-LarpComPerfil) -or @(Get-ExesPerfilMotores).Count)) { 'Visible' } else { 'Collapsed' })
    return $h
}
$script:shProc = $null
$script:shTimer = New-Object Windows.Threading.DispatcherTimer; $script:shTimer.Interval = [TimeSpan]::FromSeconds(1)
$script:shTimer.Add_Tick({
    if (-not $script:shProc -or $script:shProc.HasExited) {
        $this.Stop(); $script:shProc = $null; $ui.BtnShAjustar.IsEnabled = $true
        $h = Update-ShaderHeap
        if ($h.mb -ge 2048) {
            $ui.Aviso.Visibility = 'Collapsed'
            $msg = "Corrigido: $($h.mb) MB. " + $(if (Get-Process larp -ErrorAction SilentlyContinue) { 'O jogo está aberto: vale quando abrir de novo.' } else { 'Vale na próxima vez que o jogo abrir.' })
            Show-GrafSalvo $msg
        }
    }
})
function Start-CorrigirShaderHeap {
    # Um pedido de administrador so, para todos os motores instalados (o perfil da NVIDIA vale por programa)
    $exe = Get-LarpComPerfil; $outros = @(Get-ExesPerfilMotores)
    if (-not $exe -and -not $outros.Count) { [void][Windows.MessageBox]::Show($janela, 'Nenhum motor instalado para corrigir isso.', 'Memória de shaders', 'OK', 'Warning'); return }
    $txt = "Ajustar a memória de shaders da NVIDIA em todos os motores instalados?`n`nIsso evita o jogo fechar sozinho (erro de placa ""removida""). O Windows vai pedir permissão de administrador uma vez. Não mexe nos seus saves nem nas configurações do jogo."
    if ([Windows.MessageBox]::Show($janela, $txt, 'Memória de shaders', 'YesNo', 'Question') -ne 'Yes') { return }
    try {
        $cmd = Join-Path $env:TEMP 'dgta-memoria-shaders.cmd'
        $linhas = @('@echo off')
        if ($exe) { $linhas += "`"$exe`" nv-profile --mb 2048" }
        foreach ($o in $outros) { $linhas += "`"$($o.exe)`" nvprofile" }
        Set-Content $cmd $linhas -Encoding Default
        $script:shProc = Start-Process cmd.exe -Verb RunAs -PassThru -WindowStyle Hidden -ArgumentList "/c `"$cmd`""
        $ui.BtnShAjustar.IsEnabled = $false; $ui.TxtShEstado.Text = 'Ajustando...'; $script:shTimer.Start()
    } catch { $ui.TxtShEstado.Text = 'Cancelado (sem permissão de administrador).'; $ui.TxtShEstado.Foreground = New-Brush '#FFB86B' }
}
$ui.BtnShAjustar.Add_Click({ Start-CorrigirShaderHeap })
$ui.BtnAvisoShader.Add_Click({ Start-CorrigirShaderHeap })
function Update-Graficos {
    $script:grafCarregando = $true
    try {
        foreach ($g in @($Graficos) + @($GrafExtras)) {
            $v = (Get-Grafico $g.chave $g.arq).ToLower()
            if (-not $v) { $v = $(if ($g.vazio) { $g.vazio } elseif ($g.extra) { 'default' } else { '' }) }
            if ($g.igual -and $g.igual.ContainsKey($v)) { $v = $g.igual[$v] }
            foreach ($r in $script:grafPilulas[$g.chave]) { $r.IsChecked = ($r.Tag.valor -eq $v) }
        }
    } finally { $script:grafCarregando = $false }
}
function Select-GrafValor([string]$chave, [string]$valor) {
    foreach ($r in $script:grafPilulas[$chave]) { if ($r.Tag.valor -eq $valor) { $r.IsChecked = $true } }
}
function Update-GrafPendente {
    $q = $script:grafPend.Count
    $ui.TxtGrafPendente.Text = $(if ($q) { "$q alteração(ões) não salva(s)" } else { '' })
    if ($q) { $ui.TxtGrafAviso.Text = '' }
}
function Set-GrafPronto([string]$qual, [string]$nome) {
    foreach ($k in $GrafProntos[$qual].Keys) { Select-GrafValor $k $GrafProntos[$qual][$k] }
    $ui.TxtGrafPendente.Text = "$nome escolhido: clique em Salvar"
}
function Save-Graficos {
    foreach ($t in $script:grafPend.Values) { Set-Grafico $t.chave $t.valor $t.arq }
    $q = $script:grafPend.Count; $script:grafPend = @{}
    Update-Graficos; Update-GrafPendente
    if ($q) { Show-GrafSalvo 'Salvo!' } else { Show-GrafSalvo 'Nada mudou.' }
}
function Undo-Graficos { $script:grafPend = @{}; Update-Graficos; Update-GrafPendente }
# Checkpoint: guarda todas as opcoes de graficos (as daqui e as do F10) em dados\checkpoint-graficos, um por motor, para voltar depois de mexer.
$CkPasta = Join-Path $Dados 'checkpoint-graficos'
$CkArq = @{ s = (Join-Path $CkPasta 'settings.ini'); o = (Join-Path $CkPasta 'options.ini') }
function Read-GrafIni([string]$arquivo) {
    $h = @{}
    if (Test-Path $arquivo) { foreach ($l in [IO.File]::ReadAllLines($arquivo)) { if ($l -match '^\s*([A-Za-z_]\w*)\s*=\s*(.*?)\s*$') { $h[$matches[1]] = $matches[2] } } }
    return $h
}
function Update-Checkpoint {
    $tem = Test-Path $CkArq.s
    $ui.BtnCkVoltar.IsEnabled = $tem
    $ui.TxtCk.Text = $(if ($tem) { 'Guardado em {0:dd/MM} às {0:HH:mm}' -f [IO.File]::GetLastWriteTime($CkArq.s) } else { 'Nenhum guardado ainda' })
}
function Save-Checkpoint {
    if (-not (Test-Path $GraficosIni)) { $ui.TxtGrafPendente.Text = 'Abra o jogo uma vez antes de guardar'; return }
    if ($script:grafPend.Count) { Save-Graficos }     # o que esta na tela e o que fica guardado
    try {
        [void](New-Item -ItemType Directory -Force $CkPasta)
        foreach ($a in 'o', 's') { $de = Get-ArqGrafico $a; if (Test-Path $de) { [IO.File]::WriteAllBytes($CkArq[$a], [IO.File]::ReadAllBytes($de)) } }
        $ui.TxtGrafAviso.Text = ''; $ui.TxtGrafPendente.Text = 'Config guardada no checkpoint!'
    } catch { $ui.TxtGrafPendente.Text = "Não consegui guardar: $($_.Exception.Message)" }
    Update-Checkpoint
}
function Use-Checkpoint {
    if (-not (Test-Path $CkArq.s)) { return }
    Undo-Graficos; $ui.TxtGrafAviso.Text = ''
    foreach ($a in 's', 'o') {
        $ck = Read-GrafIni $CkArq[$a]; $atual = Read-GrafIni (Get-ArqGrafico $a)
        $chaves = @($ck.Keys); if ($a -eq 's') { $chaves += @($atual.Keys) }     # opcao que nao existia no checkpoint volta ao normal do jogo
        foreach ($k in $chaves | Select-Object -Unique) {
            $quer = $(if ($ck.ContainsKey($k)) { $ck[$k] } else { 'default' }); $tem = $(if ($atual.ContainsKey($k)) { $atual[$k] } else { 'default' })
            if ($quer -ne $tem) { $script:grafPend[$k] = @{ chave = $k; valor = $quer; arq = $a } }
        }
    }
    $script:grafEspiar = @{}; foreach ($k in $script:grafPend.Keys) { $script:grafEspiar[$k] = $script:grafPend[$k].valor }
    try { Update-Graficos } finally { $script:grafEspiar = $null }
    $ui.TxtGrafPendente.Text = $(if ($script:grafPend.Count) { 'Checkpoint escolhido: clique em Salvar' } else { 'Já está igual ao checkpoint' })
}
$ui.BtnCkVoltar.Add_Click({ Use-Checkpoint })
$ui.BtnCkSalvar.Add_Click({
    if ((Test-Path $CkArq.s) -and [Windows.MessageBox]::Show($janela, ('Já tem uma config guardada ({0:dd/MM} às {0:HH:mm}). Trocar por esta?' -f [IO.File]::GetLastWriteTime($CkArq.s)), 'Checkpoint', 'YesNo', 'Question') -ne 'Yes') { return }
    Save-Checkpoint
})
function Show-Graficos { $ui.TxtGrafAviso.Text = ''; Update-Checkpoint; Undo-Graficos; Update-MemoriaVirtual; [void](Update-ShaderHeap); $ui.PainelGraficos.Visibility = 'Visible' }
$ui.BtnGraficos.Add_Click({ Show-Graficos })
$ui.BtnGraficosX.Add_Click({
    if ($script:grafPend.Count) {
        $r = [Windows.MessageBox]::Show($janela, 'Salvar as alterações dos gráficos?', 'Gráficos', 'YesNoCancel', 'Question')
        if ($r -eq 'Cancel') { return }
        if ($r -eq 'Yes') { Save-Graficos } else { Undo-Graficos }
    }
    $ui.PainelGraficos.Visibility = 'Collapsed'
})
$ui.BtnGrafSalvar.Add_Click({ Save-Graficos })
$ui.BtnGrafDescartar.Add_Click({ Undo-Graficos; $ui.TxtGrafAviso.Foreground = New-Brush '#E0D6EE'; $ui.TxtGrafAviso.Text = 'Voltou ao que estava salvo.' })
function Show-AbaGraficos {
    $ex = [bool]$ui.AbaGrafExtras.IsChecked
    $ui.RolaExtras.Visibility = $(if ($ex) { 'Visible' } else { 'Collapsed' })
    $ui.RolaGraficos.Visibility = $(if ($ex) { 'Collapsed' } else { 'Visible' })
    foreach ($b in $ui.BtnExtraLeve, $ui.BtnExtraJogo, $ui.BtnExtraPadrao) { $b.Visibility = $(if ($ex) { 'Visible' } else { 'Collapsed' }) }
    foreach ($b in @($ui.BtnGrafFps, $ui.BtnGrafEquil, $ui.BtnGrafBonito, $ui.BtnGrafPadrao) + @(if ($TipoVodka) { $ui.BtnGrafRtx4050; $ui.BtnGrafRtx3050 })) { if ($b) { $b.Visibility = $(if ($ex) { 'Collapsed' } else { 'Visible' }) } }
}
$ui.AbaGrafPrinc.Add_Checked({ Show-AbaGraficos })
$ui.AbaGrafExtras.Add_Checked({ Show-AbaGraficos })
$ui.BtnExtraLeve.Add_Click({ foreach ($g in $GrafExtras) { Select-GrafValor $g.chave $g.leve }; $ui.TxtGrafPendente.Text = 'Leve escolhido: clique em Salvar' })
$ui.BtnExtraPadrao.Add_Click({ foreach ($g in $GrafExtras) { Select-GrafValor $g.chave $ExtrasPadrao[$g.chave] }; $ui.TxtGrafPendente.Text = 'Padrão escolhido: clique em Salvar' })
$ui.BtnExtraJogo.Add_Click({ foreach ($g in $GrafExtras) { Select-GrafValor $g.chave 'default' }; $ui.TxtGrafPendente.Text = 'Do jogo escolhido: clique em Salvar' })
$ui.BtnGrafPadrao.Add_Click({
    foreach ($k in $GrafPadrao.Keys) { Select-GrafValor $k $GrafPadrao[$k] }
    $ui.TxtGrafPendente.Text = 'Padrão escolhido: clique em Salvar'
})
if (-not $TipoVodka) { $ui.BtnGrafRtx4050.Visibility = 'Collapsed'; $ui.BtnGrafRtx3050.Visibility = 'Collapsed' }
function Set-GrafPlaca($valores, [string]$nome) {
    foreach ($k in $valores.Keys) {
        if ($script:grafPilulas.ContainsKey($k)) { Select-GrafValor $k $valores[$k] }
        elseif ((Get-Grafico $k 's').ToLower() -ne $valores[$k]) { $script:grafPend[$k] = @{ chave = $k; valor = $valores[$k]; arq = 's' } }     # so existe no F10
        else { $script:grafPend.Remove($k) }
    }
    $ui.TxtGrafPendente.Text = $(if ($script:grafPend.Count) { "$nome escolhido: clique em Salvar" } else { "Já está na configuração $nome" })
}
$ui.BtnGrafRtx4050.Add_Click({ Set-GrafPlaca $GrafRtx4050 'RTX4050' })
$ui.BtnGrafRtx3050.Add_Click({ Set-GrafPlaca $GrafRtx3050 'RTX3050' })
$ui.BtnGrafFps.Add_Click({ Set-GrafPronto 'fps' 'Mais FPS' })
$ui.BtnGrafEquil.Add_Click({ Set-GrafPronto 'equil' 'Equilibrado' })
$ui.BtnGrafBonito.Add_Click({ Set-GrafPronto 'bonito' 'Mais bonito' })
$ui.BtnGrafFps.ToolTip = 'Frame gen desligado, DLSS Desempenho, texturas 1 nível abaixo, Reflex ligado'
if ($TipoVodka) { $ui.BtnGrafFps.ToolTip += ', trânsito, pedestres e distância pela metade' }
$ui.BtnGrafEquil.ToolTip = 'Frame gen desligado, DLSS Equilibrado, texturas 1 nível abaixo, Reflex ligado'
$ui.BtnGrafBonito.ToolTip = 'DLSS Qualidade, texturas no máximo, Reflex ligado (o frame gen fica como está)'
# ---------- Atualizar o CNF ----------
# O trabalho pesado fica no atualizar-cnf.ps1 (roda escondido); aqui so mostramos o andamento.
# Baixar pode ser automatico; instalar e sempre pelo botao, com confirmacao.
$script:updProc = $null; $script:updAcao = ''; $script:updSilencioso = $false
$ptBR = [Globalization.CultureInfo]::GetCultureInfo('pt-BR')
function Read-UpdJson([string]$arq) { if (Test-Path $arq) { try { return (Get-Content $arq -Raw -Encoding UTF8 | ConvertFrom-Json) } catch {} }; return $null }
function Get-VerNum([string]$s) { try { return [version](($s -replace '^.*?v?(\d+(\.\d+)+).*$', '$1')) } catch { return $null } }
# O painel de atualizacoes segue o motor: no CNF usa $CnfDir (a versao mais nova em C:\Jogos), no VODKA a pasta dele.
function Test-CnfInstalado {
    if ($TipoVodka) { return (Test-Path (Join-Path $JogoDir 'bin\larp.exe')) }
    Test-Path (Join-Path $CnfDir 'bin\larp.exe')
}
function Get-VerInstalada {
    if (-not (Test-CnfInstalado)) { return 'não instalado' }
    if ($TipoVodka) { try { return (Get-Content (Join-Path $JogoDir 'VERSAO.txt') -TotalCount 1).Trim() } catch { return '?' } }
    'v' + ((Split-Path $CnfDir -Leaf) -replace '^CNF-Larp-v', '')
}
function Get-UpdAntigas {
    # Versoes guardadas como backup: pastas CNF-Larp-v* antigas, ou C:\Jogos\VODKA\backup\<versao>
    if ($TipoVodka) { return @(Get-ChildItem (Join-Path $JogoDir 'backup') -Directory -ErrorAction SilentlyContinue | ForEach-Object { $_.Name }) }
    @(Get-ChildItem 'C:\Jogos' -Directory -Filter 'CNF-Larp-v*' -ErrorAction SilentlyContinue | Where-Object { $_.FullName -ne $CnfDir } | ForEach-Object { $_.Name })
}
function Get-UpdEstado {
    # Junta a ultima busca salva com a versao que esta instalada agora.
    $i = Read-UpdJson $UpdInfo
    if (-not $i -or -not $i.nova) { return $null }
    $vn = Get-VerNum $i.nova; $va = Get-VerNum (Get-VerInstalada)
    $nova = [bool]($vn -and $va -and $vn -gt $va) -and (Test-CnfInstalado)
    [pscustomobject]@{ info = $i; tem_nova = $nova; baixado = ($nova -and [bool]$i.baixado -and (Test-Path ([string]$i.zip))) }
}
function ConvertFrom-Notas([string]$t) {
    if (-not $t) { return 'Sem notas publicadas.' }
    $t = $t -replace "`r", ''
    $t = [regex]::Replace($t, '!\[[^\]]*\]\([^)]*\)', '')                 # imagens
    $t = [regex]::Replace($t, '\[([^\]]+)\]\([^)]*\)', '$1')              # links -> so o texto
    $t = [regex]::Replace($t, '(?m)^\s{0,3}#{1,6}\s*', '')                # titulos
    $t = [regex]::Replace($t, '(?m)^(\s*)[-*+]\s+', '$1• ')               # listas
    $t = $t -replace '\*\*|__|`', ''
    $t = [regex]::Replace($t, '<[^>]+>', '')
    return ([regex]::Replace($t, "\n{3,}", "`n`n")).Trim()
}
function Update-PainelAtualizar {
    $e = Get-UpdEstado
    $ocupado = $null -ne $script:updProc
    $ui.TxtVerInstalada.Text = Get-VerInstalada
    $antigas = @(Get-UpdAntigas | ForEach-Object { $_ -replace '^CNF-Larp-', '' })
    $ui.TxtVerInstaladaSub.Text = $(if ($antigas.Count) { 'backup guardado: ' + ($antigas -join ', ') } else { 'nenhuma versão antiga guardada' })
    $ui.TxtUpdTitulo.ToolTip = $ui.TxtUpdDescricao.Text
    if ($e) {
        $i = $e.info
        # Seta verde ao lado da versao instalada so quando ha versao nova.
        $ui.TxtVerNova.Text = '→  ' + $i.nova
        $ui.TxtVerNova.Visibility = $(if ($e.tem_nova) { 'Visible' } else { 'Collapsed' })
        $partes = @([string]$i.nova)
        try { $partes += ([datetime]$i.publicado).ToString('dd/MM/yyyy', $ptBR) } catch {}
        if ($i.tamanho) { $partes += ('{0:N0} MB' -f ([double]$i.tamanho / 1MB)) }
        $ui.TxtVerNovaSub.Text = $partes -join '  ·  '
        $ui.TxtVerNovaSub.ToolTip = $(if ($i.cache) { [string]$i.cache } else { $null })
        $ui.TxtNotas.Text = ConvertFrom-Notas ([string]$i.notas)
    } else {
        $ui.TxtVerNova.Visibility = 'Collapsed'; $ui.TxtVerNovaSub.Text = ''; $ui.TxtNotas.Text = 'Clique em Procurar para ver as novidades.'
    }
    # Botoes que nao servem agora somem (em vez de ficarem apagados na tela).
    $podeBaixar = [bool]($e -and $e.tem_nova -and -not $e.baixado)
    $podeInstalar = [bool](($e -and $e.baixado) -or -not (Test-CnfInstalado))
    $ui.BtnProcurar.IsEnabled = -not $ocupado
    $ui.BtnBaixar.IsEnabled = (-not $ocupado) -and $podeBaixar
    $ui.BtnBaixar.Visibility = $(if ($podeBaixar -and -not $podeInstalar) { 'Visible' } else { 'Collapsed' })
    $ui.BtnInstalar.IsEnabled = (-not $ocupado) -and $podeInstalar
    $ui.BtnInstalar.Visibility = $(if ($podeInstalar) { 'Visible' } else { 'Collapsed' })
    $ui.BtnApagarAntigas.IsEnabled = (-not $ocupado) -and $antigas.Count -gt 0
    $ui.BtnApagarAntigas.Visibility = $(if ($antigas.Count) { 'Visible' } else { 'Collapsed' })
    $ui.BtnApagarAntigas.ToolTip = $(if ($antigas.Count) { 'Apaga a versão antiga guardada: ' + ($antigas -join ', ') } else { $null })
    $ui.BtnGithub.IsEnabled = $true
    $li = Get-LauncherEstado
    $ui.PontoAtualizar.Visibility = $(if (($e -and $e.tem_nova) -or $li) { 'Visible' } else { 'Collapsed' })
    $ui.BtnAtualizar.ToolTip = $(if ($e -and $e.baixado) { "$NomeUpd $($e.info.nova) baixado: pronto para instalar" } elseif ($e -and $e.tem_nova) { "Saiu o $NomeUpd $($e.info.nova)" } elseif ($li) { 'Tem atualização do DGTA Launcher' } else { 'Procurar atualizações' })
    Update-CardLauncher
    if (-not $ocupado) {
        $ui.BarraAtualizar.Visibility = 'Collapsed'
        if (-not $ui.TxtAtualizarStatus.Text) {
            $ui.TxtAtualizarStatus.Foreground = New-Brush '#E0D6EE'
            $ui.TxtAtualizarStatus.Text = $(if ($TipoVodka -and -not (Test-CnfInstalado)) { "O $NomeUpd não está instalado em $JogoDir." }
                elseif (-not (Test-CnfInstalado)) { 'O CNF ainda não está instalado neste PC. Clique em Instalar e escolha a pasta do jogo (a que tem o game_scarlett_master.exe).' }
                elseif (-not $e) { 'Clique em "Procurar agora" para ver se tem versão nova.' }
                elseif ($e.baixado) { "O $NomeUpd $($e.info.nova) já está baixado e conferido. Quando quiser, clique em Instalar (com o jogo fechado)." }
                elseif ($e.tem_nova) { "Tem versão nova: $($e.info.nova). Clique em Baixar." }
                else { "Você está na versão mais nova  ·  última busca " + $(try { ([datetime]$e.info.verificado).ToString('dd/MM HH:mm', $ptBR) } catch { '?' }) })
        }
    }
}
function Show-AvisoAtualizacao {
    # Avisa na tela inicial, sem atropelar outro aviso (fim de sessao, erro).
    if (-not (Test-CnfInstalado)) {
        if ($ui.Aviso.Visibility -ne 'Visible' -and $ui.PainelAtualizar.Visibility -ne 'Visible') { Show-Aviso 'O CNF ainda não está instalado. Clique em Atualizar para instalar.' -Atualizar }
        return
    }
    $e = Get-UpdEstado
    if (-not $e -or -not $e.tem_nova -or $ui.Aviso.Visibility -eq 'Visible' -or $ui.PainelAtualizar.Visibility -eq 'Visible') { return }
    if ($e.baixado) { Show-Aviso "O $NomeUpd $($e.info.nova) já foi baixado e está pronto para instalar." -Atualizar }
    else { Show-Aviso "Saiu uma versão nova do $($NomeUpd): $($e.info.nova)." -Atualizar }
}
function Update-JogoDir {
    # Depois de instalar, passa a usar a pasta nova.
    $n = Get-ChildItem 'C:\Jogos' -Directory -Filter 'CNF-Larp-v*' | Where-Object { Test-Path (Join-Path $_.FullName 'bin\launch.ps1') } |
        Sort-Object { $v = Get-VerNum $_.Name; if ($v) { $v } else { [version]'0.0' } } -Descending | Select-Object -First 1
    if (-not $n) { return }
    $script:CnfDir = $n.FullName
    if ($TipoVodka) { $ui.TxtSubtitulo.Text = 'Build de Xbox Series rodando no PC  ·  ' + (Get-NomeMotor); return }   # no VODKA, a pasta em uso nao muda
    $script:JogoDir = $n.FullName
    $script:LogFile = Join-Path $JogoDir 'logs\play.log'
    $script:EntradaIni = Join-Path $JogoDir 'data\7952987A\menu_style.ini'
    $script:GraficosIni = Join-Path $JogoDir 'data\7952987A\settings.ini'
    $script:OptionsIni = Join-Path $JogoDir 'options.ini'
    $script:AtalhosIni = Join-Path $JogoDir 'atalhos-controle.ini'
    $script:ControlsIni = Join-Path $JogoDir 'controls.ini'
    $script:ControlsEx = Join-Path $JogoDir 'controls.example.ini'
    try { $script:GameDir = (Get-Content (Join-Path $JogoDir 'game-dir.txt') -TotalCount 1).Trim() } catch {}
    $ui.TxtSubtitulo.Text = 'Build de Xbox Series rodando no PC  ·  ' + (Get-NomeMotor)
}
function Start-Atualizador([string]$acao, [switch]$Silencioso, [string]$Extra = '') {
    if ($script:updProc -or -not (Test-Path $UpdScript)) { return }
    Remove-Item $UpdStatus -Force -ErrorAction SilentlyContinue
    $arg = ('-NoProfile -ExecutionPolicy Bypass -File "{0}" -Acao {1} -Dados "{2}" ' -f $UpdScript, $acao, $UpdDados) + $(if ($TipoVodka) { "-Motor $Motor -Pasta `"$JogoDir`" " } else { '' }) + $Extra
    $script:updProc = Start-Process powershell.exe -ArgumentList $arg -WindowStyle Hidden -PassThru
    $script:updAcao = $acao; $script:updSilencioso = [bool]$Silencioso
    Watch-Atualizador
}
function Watch-Atualizador {
    if ($script:updAcao -eq 'Instalar') { $ui.BtnJogar.IsEnabled = $false }
    $ui.TxtAtualizarStatus.Foreground = New-Brush '#E0D6EE'
    if ($script:updAcao -eq 'PrimeiraInstalacao') { $ui.BtnJogar.IsEnabled = $false }
    $ui.TxtAtualizarStatus.Text = $(switch ($script:updAcao) { 'Procurar' { 'Procurando atualização no GitHub...' } 'Baixar' { 'Preparando o download...' } { $_ -in 'Instalar', 'PrimeiraInstalacao' } { 'Preparando a instalação...' } default { 'Trabalhando...' } })
    $ui.BarraAtualizar.Visibility = 'Visible'; $ui.BarraAtualizar.IsIndeterminate = $true
    Update-PainelAtualizar
    $script:updTimer.Start()
}
function Complete-Atualizador($st) {
    $acao = $script:updAcao; $silencioso = $script:updSilencioso
    $script:updProc = $null; $script:updAcao = ''
    $ok = $st -and $st.estado -eq 'ok'
    $msg = $(if ($st -and $st.mensagem) { [string]$st.mensagem } else { 'O atualizador parou sem responder. Tente de novo.' })
    $ui.TxtAtualizarStatus.Text = $msg
    $ui.TxtAtualizarStatus.Foreground = New-Brush $(if ($ok) { '#3DDC84' } else { '#FF6B6B' })
    if ($acao -eq 'Procurar') { $cfg.ultima_busca = (Get-Date).ToString('s'); Save-Config }
    if ($acao -in 'Instalar', 'PrimeiraInstalacao' -and $ok) { Update-JogoDir; Update-Perfil; $ui.Aviso.Visibility = 'Collapsed'; Show-Aviso $msg }
    if (-not $ok -and -not $silencioso) { $ui.Aviso.Visibility = 'Collapsed'; Show-Aviso $msg }
    $script:rodando = $null; Update-Rodando        # libera o Jogar
    Update-PainelAtualizar
    $e = Get-UpdEstado
    if ($ok -and $acao -eq 'Procurar' -and $e -and $e.tem_nova -and -not $e.baixado -and $cfg.auto_baixar -and (Test-CnfInstalado)) {
        Start-Atualizador 'Baixar' -Silencioso:$silencioso; return
    }
    if ($ok -and $acao -notin 'Instalar', 'PrimeiraInstalacao') { Show-AvisoAtualizacao }
}
$script:updTimer = New-Object Windows.Threading.DispatcherTimer
$script:updTimer.Interval = [TimeSpan]::FromMilliseconds(500)
$script:updTimer.Add_Tick({
    $st = Read-UpdJson $UpdStatus
    if ($st -and $st.estado -eq 'rodando') {
        if ($st.mensagem) { $ui.TxtAtualizarStatus.Text = [string]$st.mensagem }
        $p = [double]$st.progresso
        if ($p -ge 0) { $ui.BarraAtualizar.IsIndeterminate = $false; $ui.BarraAtualizar.Value = $p } else { $ui.BarraAtualizar.IsIndeterminate = $true }
    }
    if (-not $script:updProc -or $script:updProc.HasExited) { $this.Stop(); Complete-Atualizador $st }
})
function Find-AtualizadorRodando {
    # Se o launcher foi fechado no meio de um download/instalacao, retoma o acompanhamento.
    try {
        $p = Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction Stop | Where-Object { $_.CommandLine -match [regex]::Escape((Split-Path $UpdScript -Leaf)) } | Select-Object -First 1
        if ($p) {
            $script:updProc = Get-Process -Id $p.ProcessId -ErrorAction Stop
            $script:updAcao = $(if ($p.CommandLine -match '-Acao\s+(\w+)') { $Matches[1] } else { '' }); $script:updSilencioso = $true
            Watch-Atualizador; return $true
        }
    } catch {}
    return $false
}
# ---------- Atualizacao do proprio launcher (repositorio publico no GitHub) ----------
# Procurar e automatico (1x por hora); atualizar e sempre pelo botao, com confirmacao.
$script:lupdProc = $null; $script:lupdAcao = ''; $script:lupdSilencioso = $false; $script:lupdMsg = $null
function Get-LauncherEstado {
    # devolve a info da busca so quando tem versao nova
    $i = Read-UpdJson $LUpdInfo
    if ($i -and $i.tem_nova -and $i.nova) { return $i }
    return $null
}
function Get-LauncherVerTexto([string]$sha, [string]$data) {
    if (-not $sha) { return 'versão desconhecida' }
    $d = try { ' de ' + ([datetime]$data).ToLocalTime().ToString('dd/MM/yyyy HH:mm', $ptBR) } catch { '' }
    return 'versão ' + $sha.Substring(0, [math]::Min(7, $sha.Length)) + $d
}
function Update-CardLauncher {
    $i = Read-UpdJson $LUpdInfo
    $ocupado = $null -ne $script:lupdProc
    $tem = [bool]($i -and $i.tem_nova)
    $atual = $(if (Test-Path $LUpdVersao) { (Get-Content $LUpdVersao -TotalCount 1).Trim() } else { '' })
    # Uma linha so no rodape: versao curta e o estado; detalhes ficam na dica (passar o mouse).
    $ui.TxtLauncherVer.Text = $(if ($tem) { 'versão nova disponível' } elseif ($atual) { $atual.Substring(0, [math]::Min(7, $atual.Length)) } else { '—' })
    $ui.TxtLauncherVer.Foreground = New-Brush $(if ($tem) { '#3DDC84' } else { '#B9A8D0' })
    $dica = $(if ($tem) { Get-LauncherVerTexto $i.nova $i.nova_data } else { 'Instalado: ' + (Get-LauncherVerTexto $atual $(if ($i -and $i.atual -eq $atual) { $i.nova_data } else { '' })) })
    if ($tem -and @($i.notas).Count) { $dica += "`n`n" + (@($i.notas) -join "`n") }
    $ui.TxtLauncherVer.ToolTip = $dica
    if ($script:lupdMsg) { $ui.TxtLauncherSub.Text = $script:lupdMsg[0]; $ui.TxtLauncherSub.Foreground = New-Brush $script:lupdMsg[1] }
    elseif ($i -and -not $tem) { $ui.TxtLauncherSub.Text = '·  em dia'; $ui.TxtLauncherSub.Foreground = New-Brush '#B8AECB' }
    else { $ui.TxtLauncherSub.Text = ''; $ui.TxtLauncherSub.Foreground = New-Brush '#B8AECB' }
    $ui.TxtLauncherSub.ToolTip = $(if ($script:lupdMsg) { $script:lupdMsg[0] } elseif ($i) { 'Última busca: ' + $(try { ([datetime]$i.verificado).ToString('dd/MM HH:mm', $ptBR) } catch { '?' }) } else { $null })
    $ui.BtnLauncherProcurar.IsEnabled = -not $ocupado
    $ui.BtnLauncherAtualizar.IsEnabled = (-not $ocupado) -and $tem
    $ui.BtnLauncherAtualizar.Visibility = $(if ($tem) { 'Visible' } else { 'Collapsed' })
}
function Start-AtualizarLauncher([string]$acao, [switch]$Silencioso) {
    if ($script:lupdProc -or -not (Test-Path $LUpdScript)) { return }
    Remove-Item $LUpdStatus -Force -ErrorAction SilentlyContinue
    $arg = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -Acao {1} -Dados "{2}" -Cnf "{3}"' -f $LUpdScript, $acao, $DadosRaiz, $CnfDir
    $script:lupdProc = Start-Process powershell.exe -ArgumentList $arg -WindowStyle Hidden -PassThru
    $script:lupdAcao = $acao; $script:lupdSilencioso = [bool]$Silencioso
    $script:lupdMsg = @($(if ($acao -eq 'Instalar') { 'Atualizando o launcher...' } else { 'Procurando atualização do launcher...' }), '#E0D6EE')
    if ($acao -eq 'Instalar') { $ui.BtnJogar.IsEnabled = $false }
    Update-PainelAtualizar
    $script:lupdTimer.Start()
}
function Complete-AtualizarLauncher($st) {
    $acao = $script:lupdAcao; $silencioso = $script:lupdSilencioso
    $script:lupdProc = $null; $script:lupdAcao = ''
    $ok = $st -and $st.estado -eq 'ok'
    $msg = $(if ($st -and $st.mensagem) { [string]$st.mensagem } else { 'O atualizador do launcher parou sem responder. Tente de novo.' })
    if ($acao -eq 'Procurar') { $cfg.ultima_busca_launcher = (Get-Date).ToString('s'); Save-Config }
    $script:lupdMsg = $(if ($ok -and $acao -eq 'Procurar') { $null } else { @($msg, $(if ($ok) { '#3DDC84' } else { '#FF6B6B' })) })
    if (-not $ok -and $silencioso) { $script:lupdMsg = $null }
    if (-not $ok -and -not $silencioso) { $ui.Aviso.Visibility = 'Collapsed'; Show-Aviso $msg }
    $script:rodando = $null; Update-Rodando
    Update-PainelAtualizar
    if ($ok -and $acao -eq 'Instalar' -and (Read-UpdJson $LUpdInfo).atual) {
        # reabre o launcher ja na versao nova
        Restart-Launcher; return
    }
    if ($ok -and $acao -eq 'Procurar') { Show-AvisoLauncher }
}
function Show-AvisoLauncher {
    $i = Get-LauncherEstado
    if (-not $i -or $ui.Aviso.Visibility -eq 'Visible' -or $ui.PainelAtualizar.Visibility -eq 'Visible') { return }
    Show-Aviso 'Saiu uma versão nova do DGTA Launcher.' -Atualizar
}
function Restart-Launcher {
    $vbs = Join-Path $Raiz 'Abrir-Launcher.vbs'
    try { $mutex.ReleaseMutex() } catch {}
    if (Test-Path $vbs) { Start-Process wscript.exe -ArgumentList ('"{0}" -SemIntro' -f $vbs) }
    $janela.Close()
}
# ---------- Saves (save atual e biblioteca de saves guardados; logica no saves-lib.ps1) ----------
. (Join-Path $Raiz 'saves-lib.ps1')
Add-Type -AssemblyName Microsoft.VisualBasic
$SavesLib = Join-Path $DadosRaiz 'saves-guardados'
# Porcentagem de zeramento: o jogo criptografa o save, entao e marcada pelo usuario, uma vez por missao
$PctFile = Join-Path $DadosRaiz 'saves-porcentagem.json'
function Get-Pcts {
    $h = @{}
    if (Test-Path $PctFile) { try { (Get-Content $PctFile -Raw -Encoding UTF8 | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $h[$_.Name] = [double]$_.Value } } catch {} }
    $h
}
function Get-PctTexto([string]$missao) { $p = (Get-Pcts)[$missao]; if ($null -ne $p) { ('{0:0.#}%' -f $p).Replace('.', ',') } else { '' } }
function Set-PctSave([string]$missao) {
    if (-not $missao) { return }
    $h = Get-Pcts; $atual = $(if ($h.ContainsKey($missao)) { ('{0:0.#}' -f $h[$missao]).Replace('.', ',') } else { '' })
    $r = [Microsoft.VisualBasic.Interaction]::InputBox("Porcentagem de zeramento de `"$missao`" (veja nas estatísticas do jogo).`n`nDeixe vazio para tirar.", 'Porcentagem', $atual)
    if ($r -eq $atual) { return }
    $r = $r.Trim().TrimEnd('%').Trim().Replace(',', '.')
    if ($r -eq '') { [void]$h.Remove($missao) }
    else {
        $v = 0.0
        if (-not [double]::TryParse($r, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$v) -or $v -lt 0 -or $v -gt 100) { Set-SavesStatus 'Porcentagem inválida: use um número de 0 a 100.' '#FFB86B'; return }
        $h[$missao] = [math]::Round($v, 1)
    }
    $o = [ordered]@{}; foreach ($k in ($h.Keys | Sort-Object)) { $o[$k] = $h[$k] }
    [IO.File]::WriteAllText($PctFile, ($o | ConvertTo-Json), (New-Object Text.UTF8Encoding $false))
    Update-PainelSaves; Update-CardSave
}
function Get-DirMotor([string]$m) { switch ($m) { 'vodka' { $VodkaDir } 'darling' { $DarlingDir } 'dgelo' { $DgeloDir } default { $CnfDir } } }
function Get-NomeDoMotor([string]$m) { if ($NomesMotor.ContainsKey($m)) { $NomesMotor[$m] } else { 'CNF' } }
function Get-SaveQuando($a) {
    # "salvo hoje às 13:04 · automático"
    if (-not $a) { return '' }
    $t = Format-Save $a
    $t = $t.Substring([math]::Min($t.Length, $a.Missao.Length)).TrimStart(' ', '·').Replace(' (automático)', '')
    ('salvo ' + $t + $(if ($a.Auto) { '  ·  automático' } else { '' })).Trim()
}
function Update-CardSave {
    $a = $null; try { $a = Get-SaveAtual $JogoDir } catch {}
    $ui.TxtSaveMotor.Text = Get-NomeDoMotor $Motor
    if ($a) { $pc = Get-PctTexto $a.Missao; $ui.TxtSaveMissao.Text = $a.Missao + $(if ($pc) { "  ·  $pc" } else { '' }); $ui.TxtSaveSub.Text = '' }
    else { $ui.TxtSaveMissao.Text = '—'; $ui.TxtSaveSub.Text = 'nenhum save ainda neste motor' }
}
function Set-SavesStatus([string]$t, [string]$cor = '#E0D6EE') { $ui.TxtSavesStatus.Foreground = New-Brush $cor; $ui.TxtSavesStatus.Text = $t }
function Get-ChaveSlot($slot, $missao, $quando) { "$slot|$missao|" + $(if ($quando) { ([datetime]$quando).ToString('s') } else { '' }) }
function New-LinhaSlot([string]$missao) {
    $tb = New-Object Windows.Controls.TextBlock; $tb.FontSize = 12.5; $tb.TextTrimming = 'CharacterEllipsis'; $tb.Margin = '0,2,0,0'
    $r1 = New-Object Windows.Documents.Run $missao; $r1.Foreground = New-Brush '#E0D6EE'; $tb.Inlines.Add($r1)
    $pc = Get-PctTexto $missao
    if ($pc) { $r2 = New-Object Windows.Documents.Run "   $pc"; $r2.Foreground = New-Brush '#FF7AB6'; $r2.FontWeight = 'SemiBold'; $tb.Inlines.Add($r2) }
    $tb
}
function Update-PainelSaves {
    $noMotor = @{ cnf = @{}; vodka = @{}; darling = @{}; dgelo = @{} }   # chave do save -> esta instalado nesse motor
    $cartoes = @{
        cnf     = @{ tit = $ui.TxtSaveCnf; sub = $ui.TxtSaveCnfSub; btn = $ui.BtnGuardarCnf; painel = $ui.SlotsCnf }
        vodka   = @{ tit = $ui.TxtSaveVodka; sub = $ui.TxtSaveVodkaSub; btn = $ui.BtnGuardarVodka; painel = $ui.SlotsVodka }
        darling = @{ tit = $ui.TxtSaveDarling; sub = $ui.TxtSaveDarlingSub; btn = $ui.BtnGuardarDarling; painel = $ui.SlotsDarling }
        dgelo   = @{ tit = $ui.TxtSaveDgelo; sub = $ui.TxtSaveDgeloSub; btn = $ui.BtnGuardarDgelo; painel = $ui.SlotsDgelo }
    }
    foreach ($m in 'vodka', 'darling', 'dgelo') {
        $tit = $cartoes[$m].tit; $sub = $cartoes[$m].sub; $btn = $cartoes[$m].btn
        $painel = $cartoes[$m].painel; $painel.Children.Clear()
        $tit.Visibility = 'Collapsed'; $sub.Visibility = 'Collapsed'
        if (-not (Test-Path (Join-Path (Get-DirMotor $m) 'bin\larp.exe'))) { $sub.Text = "$(Get-NomeDoMotor $m) não instalado"; $sub.Visibility = 'Visible'; $btn.IsEnabled = $false; continue }
        $sl = @(); try { $sl = @(Get-SlotsSave (Get-PastaSaves (Get-DirMotor $m))) } catch {}
        foreach ($x in $sl) { $noMotor[$m][(Get-ChaveSlot $x.Slot $x.Missao $x.Quando)] = 1 }
        $btn.IsEnabled = [bool]$sl.Count
        if (-not $sl.Count) { $sub.Text = 'nenhum save'; $sub.Visibility = 'Visible'; continue }
        $vistos = @{}
        foreach ($x in $sl) { if ($vistos.ContainsKey($x.Missao)) { continue }; $vistos[$x.Missao] = 1; [void]$painel.Children.Add((New-LinhaSlot $x.Missao)) }
    }
    # Lista: cada missao uma vez so (a versao mais nova dela)
    $sel = $null; if ($ui.ListaSaves.SelectedItem -and $ui.ListaSaves.SelectedItem.Tag) { $sel = $ui.ListaSaves.SelectedItem.Tag.Missao }
    $todos = foreach ($s in Get-SavesGuardados $SavesLib) {
        foreach ($x in @($s.Meta.lista)) {
            if (-not $x.slot) { continue }
            $q = $null; try { if ($x.quando) { $q = [datetime]$x.quando } } catch {}
            [pscustomobject]@{ Chave = (Get-ChaveSlot $x.slot $x.missao $q); Zip = $s.Zip; Slot = [string]$x.slot; Missao = [string]$x.missao; Quando = $q }
        }
    }
    $unicos = [ordered]@{}
    foreach ($u in ($todos | Sort-Object { if ($_.Quando) { $_.Quando } else { [datetime]::MinValue } } -Descending)) { if (-not $unicos.Contains($u.Missao)) { $unicos[$u.Missao] = $u } }
    $ui.ListaSaves.Items.Clear()
    foreach ($u in $unicos.Values) {
        $it = New-Object Windows.Controls.ListBoxItem; $it.Tag = $u
        $dp = New-Object Windows.Controls.DockPanel
        $em = @(); if ($noMotor.cnf.ContainsKey($u.Chave)) { $em += 'CNF' }; if ($noMotor.vodka.ContainsKey($u.Chave)) { $em += 'VODKA' }; if ($noMotor.darling.ContainsKey($u.Chave)) { $em += 'DARLING' }; if ($noMotor.dgelo.ContainsKey($u.Chave)) { $em += 'DGELO' }
        if ($em.Count) {
            $tg = New-Object Windows.Controls.TextBlock; $tg.Text = '✓ ' + ($em -join '  ✓ '); $tg.FontSize = 11; $tg.Foreground = New-Brush '#8E7FA6'; $tg.VerticalAlignment = 'Center'
            [Windows.Controls.DockPanel]::SetDock($tg, 'Right'); [void]$dp.Children.Add($tg)
        }
        $pc = Get-PctTexto $u.Missao
        $tp = New-Object Windows.Controls.TextBlock; $tp.Text = $pc; $tp.FontSize = 14; $tp.FontWeight = 'Bold'; $tp.Foreground = New-Brush '#FF7AB6'; $tp.VerticalAlignment = 'Center'; $tp.Margin = '0,0,16,0'
        [Windows.Controls.DockPanel]::SetDock($tp, 'Right'); [void]$dp.Children.Add($tp)
        $cm = New-Object Windows.Controls.ContextMenu; $mi = New-Object Windows.Controls.MenuItem; $mi.Header = 'Definir porcentagem'; $mi.Tag = $u.Missao
        $mi.Add_Click({ param($sd, $ev) Set-PctSave $sd.Tag }); [void]$cm.Items.Add($mi); $it.ContextMenu = $cm
        $t1 = New-Object Windows.Controls.TextBlock; $t1.Text = $u.Missao; $t1.FontSize = 14; $t1.FontWeight = 'SemiBold'; $t1.TextTrimming = 'CharacterEllipsis'; $t1.VerticalAlignment = 'Center'
        [void]$dp.Children.Add($t1)
        $it.Content = $dp
        [void]$ui.ListaSaves.Items.Add($it)
        if ($sel -and $u.Missao -eq $sel) { $it.IsSelected = $true }
    }
    if (-not $ui.ListaSaves.Items.Count) {
        $it = New-Object Windows.Controls.ListBoxItem; $it.IsEnabled = $false
        $t = New-Object Windows.Controls.TextBlock; $t.Text = 'Nenhum save guardado ainda.'; $t.Foreground = New-Brush '#8E7FA6'
        $it.Content = $t; [void]$ui.ListaSaves.Items.Add($it)
    }
    Update-BotoesSaves
}function Update-BotoesSaves {
    $tem = [bool]($ui.ListaSaves.SelectedItem -and $ui.ListaSaves.SelectedItem.Tag)
    $ui.BtnInstalarSave.IsEnabled = $tem
}
function Show-Saves { Set-SavesStatus ''; Update-PainelSaves; $ui.PainelSaves.Visibility = 'Visible' }
function Save-DoMotor([string]$m) {
    $nm = Get-NomeDoMotor $m; $dir = Get-DirMotor $m
    $nome = [Microsoft.VisualBasic.Interaction]::InputBox("Nome para guardar os saves do $($nm):", 'Guardar saves', (Get-NomeSugerido $dir $nm))
    if (-not $nome.Trim()) { return }
    try { $z = Save-SaveGuardado $dir $SavesLib $nome $nm; Update-PainelSaves; Set-SavesStatus ("Guardado: " + [IO.Path]::GetFileNameWithoutExtension($z)) '#3DDC84' }
    catch { Set-SavesStatus ('Não deu certo: ' + $_.Exception.Message) '#FF6B81' }
}
function Install-SaveNosMotores {
    # Um so botao: instala o save escolhido nos motores instalados (VODKA e DarlingLucia ficam iguais)
    $u = $ui.ListaSaves.SelectedItem.Tag; if (-not $u) { return }
    if (Get-Process larp -ErrorAction SilentlyContinue) { Set-SavesStatus 'Feche o jogo antes de instalar um save.' '#FFB86B'; return }
    $alvos = @(); $substitui = @()
    foreach ($m in 'vodka', 'darling', 'dgelo') {
        $dir = Get-DirMotor $m
        if (-not (Test-Path (Join-Path $dir 'bin\larp.exe'))) { continue }
        $atual = $null; try { $atual = @(Get-SlotsSave (Get-PastaSaves $dir)) | Where-Object { $_.Slot -eq $u.Slot } | Select-Object -First 1 } catch {}
        if ($atual -and (Get-ChaveSlot $atual.Slot $atual.Missao $atual.Quando) -eq $u.Chave) { continue }   # ja esta nesse
        $alvos += $m
        if ($atual -and $substitui -notcontains $atual.Missao) { $substitui += $atual.Missao }
    }
    if (-not $alvos.Count) { Set-SavesStatus 'Esse save já está instalado.' '#FFB86B'; return }
    $txt = "Instalar `"$($u.Missao)`"?" + $(if ($substitui.Count) { "`n`nVai substituir `"" + ($substitui -join '", "') + "`", que fica guardado antes." } else { '' })
    if ([Windows.MessageBox]::Show($janela, $txt, 'Instalar save', 'YesNo', 'Question') -ne 'Yes') { return }
    $ok = @(); $erro = ''
    foreach ($m in $alvos) {
        try { [void](Install-SlotGuardado $u.Zip $u.Slot (Get-DirMotor $m) $SavesLib (Get-NomeDoMotor $m)); $ok += (Get-NomeDoMotor $m) }
        catch { $erro = "no $(Get-NomeDoMotor $m): " + $_.Exception.Message; break }
    }
    Update-PainelSaves; Update-CardSave
    if ($erro) { Set-SavesStatus ("Não deu certo $erro" + $(if ($ok.Count) { " (no $($ok -join ' e ') foi instalado)" } else { ' Nada foi trocado.' })) '#FF6B81' }
    else { Set-SavesStatus "`"$($u.Missao)`" instalado." '#3DDC84' }
}$ui.BtnSaves.Add_Click({ Show-Saves })
$ui.CardSave.Add_MouseLeftButtonUp({ Show-Saves })
$ui.BtnSavesX.Add_Click({ $ui.PainelSaves.Visibility = 'Collapsed' })
$ui.ListaSaves.Add_SelectionChanged({ Update-BotoesSaves })
$ui.BtnPctSave.Add_Click({ if ($ui.ListaSaves.SelectedItem -and $ui.ListaSaves.SelectedItem.Tag) { Set-PctSave $ui.ListaSaves.SelectedItem.Tag.Missao } else { Set-SavesStatus 'Escolha um save na lista primeiro.' '#FFB86B' } })
$ui.BtnGuardarCnf.Add_Click({ Save-DoMotor 'cnf' })
$ui.BtnGuardarVodka.Add_Click({ Save-DoMotor 'vodka' })
$ui.BtnGuardarDarling.Add_Click({ Save-DoMotor 'darling' })
$ui.BtnGuardarDgelo.Add_Click({ Save-DoMotor 'dgelo' })
$ui.BtnInstalarSave.Add_Click({ Install-SaveNosMotores })
$ui.BtnImportarSave.Add_Click({
    $d = New-Object Microsoft.Win32.OpenFileDialog; $d.Filter = 'Save em zip (*.zip)|*.zip'; $d.Title = 'Escolha o zip do save'
    if (-not $d.ShowDialog($janela)) { return }
    try { $z = Import-SaveZip $d.FileName $SavesLib; Update-PainelSaves; Set-SavesStatus ('Importado: ' + [IO.Path]::GetFileNameWithoutExtension($z)) '#3DDC84' }
    catch { Set-SavesStatus ('Não deu certo: ' + $_.Exception.Message) '#FF6B81' }
})
$ui.BtnProcurarSaves.Add_Click({
    Set-SavesStatus 'Procurando saves no PC (só lendo, nada é mexido)...'; Update-Tela
    try {
        $novos = @(Import-SavesDoPC $SavesLib (Get-RaizesBusca) @((Get-PastaSaves $CnfDir), (Get-PastaSaves $VodkaDir), (Get-PastaSaves $DarlingDir), (Get-PastaSaves $DgeloDir)))
        Update-PainelSaves
        if ($novos.Count) { Set-SavesStatus "$($novos.Count) save(s) encontrado(s) e trazido(s) para a lista. Os originais ficaram onde estavam." '#3DDC84' }
        else { Set-SavesStatus 'Nenhum save novo: todos os que estão no PC já estão na lista.' }
    } catch { Set-SavesStatus ('Não deu certo: ' + $_.Exception.Message) '#FF6B81' }
})
function Get-RaizesBusca { @('C:\Jogos', [Environment]::GetFolderPath('MyDocuments'), (Join-Path $env:USERPROFILE 'Documents'), [Environment]::GetFolderPath('Desktop'), (Join-Path $env:USERPROFILE 'Desktop'), (Join-Path $env:USERPROFILE 'Downloads'), (Join-Path $env:LOCALAPPDATA 'AmericasLauncher')) | Select-Object -Unique }
$ui.BtnPastaSaves.Add_Click({ New-Item -ItemType Directory -Force $SavesLib | Out-Null; Start-Process explorer.exe $SavesLib })
try { Update-CardSave } catch {}
# Pasta de backup: copia simples dos saves dos dois motores em C:\Jogos\SAVES-BACKUP\<motor>\<data_hora>, sempre que o
# launcher abre (inclusive quando volta depois de uma partida) e ao clicar em Jogar. So copia quando o save mudou.
$BackupRaiz = 'C:\Jogos\SAVES-BACKUP'
function Backup-TodosSaves {
    foreach ($m in 'vodka', 'darling', 'dgelo') {
        $d = Get-DirMotor $m
        if (-not (Test-Path (Join-Path $d 'bin\larp.exe'))) { continue }
        try { [void](Backup-SavesPasta $d $BackupRaiz (Get-NomeDoMotor $m)) } catch {}
    }
}
if (-not $Captura) { $janela.Dispatcher.BeginInvoke([Action] { Backup-TodosSaves }, [Windows.Threading.DispatcherPriority]::ApplicationIdle) | Out-Null }
# Ao abrir: se a memoria de shaders da NVIDIA estiver no padrao (512 MB), avisa com o botao Corrigir
if (-not $Captura) { $janela.Dispatcher.BeginInvoke([Action] { try { $h = Update-ShaderHeap; if ($h.nvidia -and $h.mb -eq 0 -and $ui.Aviso.Visibility -ne 'Visible') { Show-Aviso 'A memória de shaders da NVIDIA está no padrão (512 MB): isso pode fazer o jogo fechar sozinho.' -Shader } } catch {} }, [Windows.Threading.DispatcherPriority]::ApplicationIdle) | Out-Null }
$ui.BtnPastaBackup.Add_Click({ New-Item -ItemType Directory -Force $BackupRaiz | Out-Null; Start-Process explorer.exe $BackupRaiz })
# ---------- Motor (CNF / VODKA) ----------
$vodkaOk = Test-Path (Join-Path $VodkaDir 'bin\launch.ps1')
$ui.MotorCnf.IsChecked = ($Motor -eq 'cnf')
$ui.MotorVodka.IsChecked = ($Motor -eq 'vodka')
$ui.MotorVodka.IsEnabled = $vodkaOk
$ui.MotorDarling.IsChecked = ($Motor -eq 'darling')
$darlingOk = Test-Path (Join-Path $DarlingDir 'bin\launch.ps1')
if (-not $darlingOk) { $ui.MotorDarling.Visibility = 'Collapsed' }   # so aparece para quem instalou
$ui.MotorDgelo.IsChecked = ($Motor -eq 'dgelo')
if (Test-Path (Join-Path $DgeloDir 'bin\launch.ps1')) { $ui.MotorDgelo.Visibility = 'Visible'; $ui.CardSaveDgelo.Visibility = 'Visible'; $ui.GradeSaves.Columns = 3 }
# Instalar um motor do zero (para quem nao tem): atualizar-vodka.ps1 -Acao InstalarNovo, acompanhado pelo arquivo de status.
# Sem VODKA: instala o VODKA (copia do CNF antigo). Com VODKA e sem DarlingLucia: instala o DarlingLucia (copia do VODKA).
$script:novoMotor = $(if (-not $vodkaOk) { 'vodka' } elseif (-not $darlingOk) { 'darling' } else { '' })
function Set-NovoMotor([string]$m) {
    $script:novoMotor = $m
    $script:NovoNome = $(if ($m) { Get-NomeDoMotor $m } else { '' })
    $script:NovoDir = $(if ($m) { Get-DirMotor $m } else { $VodkaDir })
    $script:NovoOrigem = $(if ($m -in 'darling', 'dgelo') { $VodkaDir } else { $CnfDir })
    $script:VodkaDadosDir = Join-Path $DadosRaiz $(if ($m -in 'darling', 'dgelo') { $m } else { 'vodka' })
    $script:VodkaNovoStatus = Join-Path $script:VodkaDadosDir 'atualizacao-status.json'
    $script:BtnNovo = $(if ($m -eq 'dgelo') { $ui.BtnInstalarDgelo } else { $ui.BtnInstalarVodka })
}
Set-NovoMotor $script:novoMotor
$script:motorBotao = $script:novoMotor   # o que o primeiro botao instala (o segundo e so do DGelo)
if ($vodkaOk -and -not (Test-Path (Join-Path $DgeloDir 'bin\launch.ps1'))) { $ui.BtnInstalarDgelo.Visibility = 'Visible' }
if (-not $vodkaOk) { $ui.MotorVodka.ToolTip = 'O VODKA ainda não está instalado. Clique em "Instalar VODKA".' }
if ($script:novoMotor) {
    $ui.BtnInstalarVodka.Content = "Instalar $NovoNome"
    $ui.BtnInstalarVodka.ToolTip = $(if ($script:novoMotor -eq 'darling') { 'Baixa o DarlingLucia e deixa pronto, com a pasta do jogo, os controles, os gráficos e os saves do VODKA' } else { $ui.BtnInstalarVodka.ToolTip })
    $ui.BtnInstalarVodka.Visibility = 'Visible'
}
$script:vnovoProc = $null
$script:vnovoTimer = New-Object Windows.Threading.DispatcherTimer; $script:vnovoTimer.Interval = [TimeSpan]::FromMilliseconds(600)
$script:vnovoTimer.Add_Tick({
    $st = Read-UpdJson $VodkaNovoStatus
    if ($st -and $st.acao -eq 'InstalarNovo' -and $st.estado -eq 'rodando' -and $st.mensagem) {
        $pc = $(if ([double]$st.progresso -ge 0) { ' ({0:N0}%)' -f [double]$st.progresso } else { '' })
        Show-Aviso ("Instalando o $($NovoNome): " + $st.mensagem + $pc)
    }
    if (-not $script:vnovoProc -or $script:vnovoProc.HasExited) {
        $this.Stop(); $ui.BtnInstalarVodka.IsEnabled = $true; $ui.BtnInstalarDgelo.IsEnabled = $true
        if (Test-Path (Join-Path $NovoDir 'bin\launch.ps1')) {
            $script:BtnNovo.Visibility = 'Collapsed'
            $pilula = $(switch ($script:novoMotor) { 'darling' { $ui.MotorDarling } 'dgelo' { $ui.MotorDgelo } default { $ui.MotorVodka } })
            $pilula.Visibility = 'Visible'; $pilula.IsEnabled = $true; $pilula.ToolTip = $null
            Show-Aviso ([string]$st.mensagem)
            if ([Windows.MessageBox]::Show($janela, "O $NovoNome foi instalado.`n`nTrocar para o $NovoNome agora? (dá para voltar quando quiser)", "$NovoNome instalado", 'YesNo', 'Question') -eq 'Yes') { $pilula.IsChecked = $true }
        } else {
            Show-Aviso ($(if ($st -and $st.estado -eq 'erro') { [string]$st.mensagem } else { "A instalação do $NovoNome parou antes de terminar. Tente de novo." }))
        }
    }
})
function Start-InstalarMotor {
    if (Get-Process larp -ErrorAction SilentlyContinue) { Show-Aviso "Feche o jogo antes de instalar o $NovoNome."; return }
    if (-not (Test-Path (Join-Path $NovoOrigem 'game-dir.txt'))) { Show-Aviso $(if ($script:novoMotor -ne 'vodka') { "Instale o VODKA primeiro: o $NovoNome usa a mesma pasta do jogo que ele." } else { 'Falta a pasta do jogo: o VODKA copia ela de uma instalação do CNF.' }); return }
    $txt = $(if ($script:novoMotor -eq 'darling') {
        "Instalar o DarlingLucia em C:\Jogos\DARLING?`n`nBaixa a versão mais nova do GitHub (Praisser/DarlingLucia, uns 12 MB) e confere o código SHA-256.`n`nEle usa a mesma pasta do jogo do VODKA e recebe uma cópia dos seus saves, controles e gráficos do VODKA. O VODKA não é mexido. Na primeira vez os shaders são compilados do zero (demora)."
    } elseif ($script:novoMotor -eq 'dgelo') {
        "Instalar o DGelo em C:\Jogos\DGELO? (experimental)`n`nÉ o VODKA com correções extras: a memória da placa acumula menos e entram consertos que o VODKA ainda não lançou. Baixa uns 15 MB do GitHub do launcher e confere o código SHA-256.`n`nEle aproveita os shaders já prontos do seu VODKA e recebe uma cópia dos seus saves, controles e gráficos. O VODKA não é mexido: dá para voltar quando quiser. Precisa do VODKA 0.7.3 ou mais novo."
    } else {
        "Instalar o VODKA em C:\Jogos\VODKA?`n`nBaixa a versão mais nova do GitHub (skuza-oss/vodka, uns 40 MB) e os componentes (DLSS, Direct3D 12, frame gen).`n`nEle usa a mesma pasta do jogo do CNF e recebe uma cópia dos seus saves, controles e gráficos do CNF. O CNF não é mexido."
    })
    if ([Windows.MessageBox]::Show($janela, $txt, "Instalar o $NovoNome", 'YesNo', 'Question') -ne 'Yes') { return }
    New-Item -ItemType Directory -Force $VodkaDadosDir | Out-Null
    Remove-Item $VodkaNovoStatus -ErrorAction SilentlyContinue
    $arg = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -Acao InstalarNovo -Motor {4} -Dados "{1}" -Pasta "{2}" -Cnf "{3}"' -f (Join-Path $Raiz 'atualizar-vodka.ps1'), $VodkaDadosDir, $NovoDir, $NovoOrigem, $script:novoMotor
    $script:vnovoProc = Start-Process powershell.exe -ArgumentList $arg -WindowStyle Hidden -PassThru
    $ui.BtnInstalarVodka.IsEnabled = $false; $ui.BtnInstalarDgelo.IsEnabled = $false
    Show-Aviso "Instalando o $NovoNome..."
    $script:vnovoTimer.Start()
}
$ui.BtnInstalarVodka.Add_Click({ Set-NovoMotor $script:motorBotao; Start-InstalarMotor })
$ui.BtnInstalarDgelo.Add_Click({ Set-NovoMotor 'dgelo'; Start-InstalarMotor })
function Switch-Motor([string]$novo) {
    if ($novo -eq $Motor -or $Captura) { return }
    if (Get-Process larp -ErrorAction SilentlyContinue) {
        $ui.MotorCnf.IsChecked = ($Motor -eq 'cnf'); $ui.MotorVodka.IsChecked = ($Motor -eq 'vodka'); $ui.MotorDarling.IsChecked = ($Motor -eq 'darling'); $ui.MotorDgelo.IsChecked = ($Motor -eq 'dgelo')
        Show-Aviso 'Feche o jogo antes de trocar de motor.'; return
    }
    Save-Config
    Set-Content $MotorFile $novo -Encoding ASCII
    $ui.Overlay.Visibility = 'Visible'
    $ui.OverlayTxt.Text = 'Trocando para o ' + (Get-NomeDoMotor $novo) + '...'
    $ui.OverlaySub.Text = 'O launcher vai abrir de novo com os saves e configurações dele.'
    Update-Tela
    Start-Sleep -Milliseconds 600
    Restart-Launcher
}
if ($TipoVodka) {
    $ui.TxtUpdTitulo.Text = $NomeUpd
    $ui.TxtUpdDescricao.Text = "Procura a versão nova do $NomeUpd no GitHub ($(if ($Motor -eq 'darling') { 'Praisser/DarlingLucia' } else { 'skuza-oss/vodka' })). A instalação troca só os arquivos do programa em $($JogoDir): saves, cache, gráficos e controles continuam, e a versão atual fica guardada como backup."
}
$ui.MotorCnf.Add_Checked({ Switch-Motor 'cnf' })
$ui.MotorVodka.Add_Checked({ Switch-Motor 'vodka' })
$ui.MotorDarling.Add_Checked({ Switch-Motor 'darling' })
$ui.MotorDgelo.Add_Checked({ Switch-Motor 'dgelo' })
if ($Motor -eq 'dgelo') {
    $ui.TxtUpdDescricao.Text = "O DGelo é o VODKA com correções na memória da placa, compilado por nós (experimental). Procura a versão nova no GitHub do launcher (Dige22/DGTA-Launcher). A instalação troca só os arquivos do programa em $($JogoDir): saves, cache, gráficos e controles continuam, e a versão atual fica guardada como backup. Atualizar o VODKA não atualiza o DGelo."
}
$script:lupdTimer = New-Object Windows.Threading.DispatcherTimer
$script:lupdTimer.Interval = [TimeSpan]::FromMilliseconds(500)
$script:lupdTimer.Add_Tick({
    $st = Read-UpdJson $LUpdStatus
    if ($st -and $st.estado -eq 'rodando' -and $st.mensagem) { $script:lupdMsg = @([string]$st.mensagem, '#E0D6EE'); Update-CardLauncher }
    if (-not $script:lupdProc -or $script:lupdProc.HasExited) { $this.Stop(); Complete-AtualizarLauncher $st }
})
$ui.BtnLauncherProcurar.Add_Click({ Start-AtualizarLauncher 'Procurar' })
$ui.BtnLauncherAtualizar.Add_Click({
    if (Get-Process larp -ErrorAction SilentlyContinue) { $script:lupdMsg = @('Feche o jogo antes de atualizar o launcher.', '#FFB86B'); Update-CardLauncher; return }
    $i = Get-LauncherEstado; if (-not $i) { return }
    $txt = "Atualizar o DGTA Launcher para a " + (Get-LauncherVerTexto $i.nova $i.nova_data) + "?"
    $n = @($i.notas); if ($n.Count) { $txt += "`n`nO que mudou:`n  " + (($n | Select-Object -First 12) -join "`n  ") }
    $txt += "`n`nSuas configurações, histórico e controles continuam. O launcher atual fica guardado como backup e ele reabre sozinho no final."
    if ([Windows.MessageBox]::Show($janela, $txt, 'Atualizar o DGTA Launcher', 'YesNo', 'Question') -ne 'Yes') { return }
    Start-AtualizarLauncher 'Instalar'
})

function Show-Atualizar { Update-PainelAtualizar; $ui.PainelAtualizar.Visibility = 'Visible' }
$ui.BtnAtualizar.Add_Click({ Show-Atualizar })
$ui.BtnAvisoAtualizar.Add_Click({ $ui.Aviso.Visibility = 'Collapsed'; Show-Atualizar })
$ui.BtnAtualizarX.Add_Click({ $ui.PainelAtualizar.Visibility = 'Collapsed' })
$ui.BtnProcurar.Add_Click({ Start-Atualizador 'Procurar' })
$ui.BtnBaixar.Add_Click({ Start-Atualizador 'Baixar' })
function Install-CnfPrimeira {
    # PC sem CNF: escolhe a pasta do jogo e instala (zip que veio junto com o launcher, ou baixa do GitHub)
    Add-Type -AssemblyName System.Windows.Forms
    $dlg = New-Object Windows.Forms.FolderBrowserDialog
    $dlg.Description = 'Escolha a pasta do jogo (a que tem o game_scarlett_master.exe)'
    $dlg.ShowNewFolderButton = $false
    if (Test-Path 'C:\Jogos') { $dlg.SelectedPath = 'C:\Jogos' }
    if ($dlg.ShowDialog() -ne 'OK') { return }
    $p = $dlg.SelectedPath
    if (-not (Test-Path (Join-Path $p 'game_scarlett_master.exe'))) {
        [void][Windows.MessageBox]::Show($janela, "Essa pasta não tem o game_scarlett_master.exe:`n$p`n`nEscolha a pasta onde estão os arquivos do jogo.", 'Instalar o CNF', 'OK', 'Warning'); return
    }
    $zipJunto = @(Get-ChildItem (Join-Path $Raiz 'cnf') -Filter 'larp-v*-windows*-FULL.zip' -File -ErrorAction SilentlyContinue | Select-Object -First 1)
    $de = $(if ($zipJunto.Count) { "o zip que veio junto com o launcher ($($zipJunto[0].Name))" } else { 'o GitHub da LarpCity (download de uns 130 MB)' })
    $txt = "Instalar o CNF em C:\Jogos?`n`nPasta do jogo: $p`nCNF: $de`n`nNa primeira vez que o jogo abrir ele compila os shaders: pode levar 30 a 60 minutos no menu."
    if ([Windows.MessageBox]::Show($janela, $txt, 'Instalar o CNF', 'YesNo', 'Question') -ne 'Yes') { return }
    Start-Atualizador 'PrimeiraInstalacao' -Extra ('-JogoPasta "{0}"' -f $p.TrimEnd('\'))
}
$ui.BtnInstalar.Add_Click({
    if (Get-Process larp -ErrorAction SilentlyContinue) { $ui.TxtAtualizarStatus.Foreground = New-Brush '#FFB86B'; $ui.TxtAtualizarStatus.Text = 'Feche o jogo antes de instalar.'; return }
    if (-not (Test-CnfInstalado)) { if (-not $TipoVodka) { Install-CnfPrimeira }; return }
    $e = Get-UpdEstado; if (-not $e -or -not $e.baixado) { return }
    $txt = if ($TipoVodka) { "Instalar o $NomeUpd $($e.info.nova)?`n`nTroca só os arquivos do programa em $($JogoDir). Seus saves, cache de shaders, gráficos e controles do $NomeUpd continuam. A versão atual ($(Get-VerInstalada)) fica guardada como backup e volta sozinha se der algum erro." } else { "Instalar o CNF $($e.info.nova)?`n`nVai para uma pasta nova, levando seus saves, configurações, controles e o cache de shaders. A versão atual ($(Get-VerInstalada)) continua guardada como backup.`n`nPode levar alguns minutos (o cache é grande)." }
    if ($e.info.cache) { $txt += "`n`nCache: $($e.info.cache)" }
    if ([Windows.MessageBox]::Show($janela, $txt, ('Instalar atualização do ' + $NomeUpd), 'YesNo', 'Question') -ne 'Yes') { return }
    Start-Atualizador 'Instalar'
})
$ui.BtnApagarAntigas.Add_Click({
    $antigas = @(Get-UpdAntigas)
    if (-not $antigas.Count) { return }
    $txt = "Apagar de vez estas versões antigas do $($NomeUpd)?`n`n  " + ($antigas -join "`n  ") + "`n`nA versão em uso ($(Get-VerInstalada)), seus saves e configurações não são mexidos. Só faça isso depois de jogar e ver que a nova está boa: não dá para desfazer."
    if ([Windows.MessageBox]::Show($janela, $txt, 'Apagar versões antigas', 'YesNo', 'Warning') -ne 'Yes') { return }
    Start-Atualizador 'ApagarAntigas'
})
$ui.BtnGithub.Add_Click({ $e = Get-UpdEstado; $u = $(if ($e -and $e.info.pagina) { [string]$e.info.pagina } elseif ($Motor -eq 'darling') { 'https://github.com/Praisser/DarlingLucia/releases' } elseif ($Motor -eq 'dgelo') { 'https://github.com/Dige22/DGTA-Launcher/releases' } elseif ($Motor -eq 'vodka') { 'https://github.com/skuza-oss/vodka/releases' } else { 'https://github.com/larpcity/larp/releases' }); if ($u -match '^https://github\.com/') { Start-Process $u } })
$ui.ChkAutoBaixar.IsChecked = [bool]$cfg.auto_baixar
$ui.ChkAutoBaixar.Add_Click({ $cfg.auto_baixar = [bool]$ui.ChkAutoBaixar.IsChecked; Save-Config })

# ---------- Mods (chaves Imoveis e Coop; logica no mods.ps1). Se der erro, o launcher abre sem a aba. ----------
try { . (Join-Path $Raiz 'mods.ps1') } catch {}

# ---------- Modo TV (tela cheia pelo controle; logica no tv.ps1). Se der erro, o launcher abre sem ele. ----------
try { . (Join-Path $Raiz 'tv.ps1') } catch {}
try { Add-IntroTela } catch {}

# ---------- Inicio ----------
$janela.Add_Loaded({
    $s = @(Update-Stats)
    if (Test-Path $ErroFile) { Show-Aviso ((Get-Content $ErroFile -Raw -Encoding UTF8).Trim()) -Log }
    elseif ($PosSessao -and $s.Count) {
        $u = $s[-1]
        $tot = ($s | Measure-Object Segundos -Sum).Sum
        $dg = Find-Diag (Read-Diags) $u
        $extra = $(if ($dg) { $mg = Get-MultFg $dg; $c = [Globalization.CultureInfo]::GetCultureInfo('pt-BR'); if ($mg -gt 1) { " FPS médio: {0} com frame gen ({1} real). Clique na partida no histórico para ver o diagnóstico." -f ([double]$dg.fps_medio * $mg).ToString('0', $c), ([double]$dg.fps_medio).ToString('0.0', $c) } else { " FPS médio em jogo: {0}. Clique na partida no histórico para ver o diagnóstico." -f ([double]$dg.fps_medio).ToString('0.0', $c) } } else { '' })
        Show-Aviso ("Sessão encerrada: {0} jogados. Total agora: {1}.{2}" -f (Format-Dur $u.Segundos), (Format-Dur $tot), $extra)
    }
    Update-Rodando
    # Atualizacao do CNF: procura no maximo 1 vez por hora (o GitHub limita as consultas).
    Update-PainelAtualizar
    if (-not $Captura -and -not (Find-AtualizadorRodando)) {
        $ub = $null; try { $ub = [datetime]$cfg.ultima_busca } catch {}
        if (-not $ub -or ((Get-Date) - $ub).TotalMinutes -ge 60) { Start-Atualizador 'Procurar' -Silencioso }
        else {
            $e = Get-UpdEstado
            if ($e -and $e.tem_nova -and -not $e.baixado -and $cfg.auto_baixar -and (Test-CnfInstalado)) { Start-Atualizador 'Baixar' -Silencioso } else { Show-AvisoAtualizacao }
        }
    }
    # Atualizacao do launcher: tambem no maximo 1 vez por hora
    if (-not $Captura) {
        $ul = $null; try { $ul = [datetime]$cfg.ultima_busca_launcher } catch {}
        if (-not $ul -or ((Get-Date) - $ul).TotalMinutes -ge 60) { Start-AtualizarLauncher 'Procurar' -Silencioso } else { Show-AvisoLauncher }
    }
    # Diagnostico que faltou (depois da janela aparecer, para nao atrasar a abertura)
    $janela.Dispatcher.BeginInvoke([Action] { if (Update-DiagFaltando @(Read-Sessoes)) { [void](Update-Stats) } }, [Windows.Threading.DispatcherPriority]::ApplicationIdle) | Out-Null
})
$relogio = New-Object Windows.Threading.DispatcherTimer
$relogio.Interval = [TimeSpan]::FromSeconds(2)
$relogio.Add_Tick({ Update-Rodando })
$relogio.Start()

if ($Captura) {
    # Uso interno: desenha a janela num PNG sem mostrar (para conferir o visual).
    $janela.ShowInTaskbar = $false; $janela.Left = -5000; $janela.WindowStartupLocation = 'Manual'
    $janela.Add_ContentRendered({
        if ($CapturaPainel -eq 'controles') { Show-Controles }
        if ($CapturaPainel -like 'tv*') { Set-ModoTv $true -SemSalvar; if ($CapturaPainel -eq 'tv-energia') { Show-Energia } }
        if ($CapturaPainel -eq 'atualizar') { Show-Atualizar }
        if ($CapturaPainel -eq 'graficos') { Show-Graficos }
if ($CapturaPainel -eq 'extras') { Show-Graficos; $ui.AbaGrafExtras.IsChecked = $true }
if ($CapturaPainel -eq 'graficosfim') { Show-Graficos; $sv = $ui.ListaGraficos; while ($sv -and -not ($sv -is [Windows.Controls.ScrollViewer])) { $sv = [Windows.Media.VisualTreeHelper]::GetParent($sv) }; if (-not $sv) { $sv = $ui.ListaGraficos.Parent }; if ($sv -is [Windows.Controls.ScrollViewer]) { $janela.UpdateLayout(); $sv.ScrollToEnd(); $janela.UpdateLayout() } }
        if ($CapturaPainel -eq 'graficos-fim') { Show-Graficos; $ui.ListaGraficos.Parent.ScrollToEnd() }
    if ($CapturaPainel -eq 'graficos-padrao') { Show-Graficos; $ui.BtnGrafPadrao.RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Primitives.ButtonBase]::ClickEvent))) }
        if ($CapturaPainel -eq 'saves') { Show-Saves; if ($ui.ListaSaves.Items.Count) { $ui.ListaSaves.SelectedIndex = 0 } }
        if ($CapturaPainel -eq 'diag') { $ss = @(Read-Sessoes); $dd = Find-Diag (Read-Diags) $ss[-1]; if ($dd) { Show-Diag $dd $ss[-1] } }
        Update-Tela
        $rtb = New-Object Windows.Media.Imaging.RenderTargetBitmap ([int]$janela.ActualWidth), ([int]$janela.ActualHeight), 96, 96, ([Windows.Media.PixelFormats]::Pbgra32)
        $rtb.Render($janela.Content)
        $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder
        $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($rtb))
        $fs = [IO.File]::Create($Captura); $enc.Save($fs); $fs.Close()
        $janela.Close()
    })
}
[void]$janela.ShowDialog()
