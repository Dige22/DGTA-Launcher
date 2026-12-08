# DGTA Launcher: tempo de jogo, modos de inicio e limpeza de RAM antes de abrir o jogo.
# Aberto pelo Abrir-Launcher.vbs (sem janela preta). Ao clicar em Jogar: limpa a RAM, fecha os
# aplicativos do modo escolhido, abre o jogo pelo vigia.exe e fecha sozinho.
param([switch]$PosSessao, [string]$Captura, [string]$PastaDados, [string]$CapturaPainel)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

# Identidade propria na barra de tarefas: sem isso o Windows agrupa a janela no PowerShell e mostra o icone dele.
try {
    Add-Type -Namespace DGTA -Name Shell -MemberDefinition '[DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern int SetCurrentProcessExplicitAppUserModelID(string id);'
    [void][DGTA.Shell]::SetCurrentProcessExplicitAppUserModelID('DGTA.Launcher')
} catch {}

$mutex = New-Object System.Threading.Mutex($false, 'CNFLauncherUI')
if (-not $Captura -and -not $mutex.WaitOne(0)) { exit }

# ---------- Caminhos ----------
$Raiz      = $PSScriptRoot
$Dados     = if ($PastaDados) { $PastaDados } else { Join-Path $Raiz 'dados' }
# Usa sempre a versao mais nova do CNF instalada em C:\Jogos (CNF-Larp-vX.Y.Z), para nao precisar editar a cada atualizacao.
$JogoDir   = 'C:\Jogos\CNF-Larp-v1.2.3'
try {
    $maisNova = Get-ChildItem 'C:\Jogos' -Directory -Filter 'CNF-Larp-v*' |
        Where-Object { Test-Path (Join-Path $_.FullName 'bin\launch.ps1') } |
        Sort-Object { try { [version](($_.Name -replace '^CNF-Larp-v', '') -replace '[^0-9.].*$', '') } catch { [version]'0.0' } } -Descending |
        Select-Object -First 1
    if ($maisNova) { $JogoDir = $maisNova.FullName }
} catch {}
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
$UpdScript = Join-Path $Raiz 'atualizar-cnf.ps1'                    # procura, baixa e instala versoes novas do CNF
$UpdStatus = Join-Path $Dados 'atualizacao-status.json'
$UpdInfo   = Join-Path $Dados 'atualizacao-info.json'
$LUpdScript = Join-Path $Raiz 'atualizar-launcher.ps1'               # atualiza o proprio launcher pelo GitHub
$LUpdStatus = Join-Path $Dados 'launcher-upd-status.json'
$LUpdInfo   = Join-Path $Dados 'launcher-upd-info.json'
$LUpdVersao = Join-Path $Dados 'launcher-versao.txt'
New-Item -ItemType Directory -Force $Dados | Out-Null
$GameDir = 'C:\Jogos\GTA6.Xbox.v1.0.2.1'
try { $GameDir = (Get-Content (Join-Path $JogoDir 'game-dir.txt') -TotalCount 1).Trim() } catch {}

$Perfis = [ordered]@{ 'series-s-nvidia' = 'Series S • NVIDIA'; 'series-s' = 'Series S'; 'series-x' = 'Series X' }
$Modos  = @{ 1 = 'Normal'; 2 = 'Fechar tudo'; 3 = 'Fechar tudo, menos RivaTuner e Afterburner' }
$Entradas = [ordered]@{ 'auto' = 'Automático'; 'pad' = 'Controle'; 'mnk' = 'PC (teclado e mouse)' }
$EntradasDica = @{
    'auto' = 'Controle e teclado/mouse funcionam juntos (padrão do CNF).'
    'pad'  = 'Só o controle: o jogo ignora teclado e mouse.'
    'mnk'  = 'Só teclado e mouse.'
}
$AcoesPad = [ordered]@{
    'NADA' = 'Nada'; 'F7' = 'Primeira pessoa (F7)'; 'F10' = 'Menu do CNF (F10)'; 'ALT+ENTER' = 'Tela cheia / janela (Alt+Enter)'
    'F9' = 'Painel de desempenho (F9)'; 'F8' = 'Câmera do veículo (F8)'; 'ESC' = 'Esc'; 'PRINT' = 'Captura de tela (Print Screen)'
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
function Read-Sessoes {
    if (-not (Test-Path $SessFile)) { return @() }
    $lista = foreach ($l in Get-Content $SessFile -Encoding UTF8) {
        if (-not $l.Trim()) { continue }
        try {
            $o = $l | ConvertFrom-Json
            [pscustomobject]@{ Inicio = ConvertTo-Data $o.inicio; Segundos = [int]$o.segundos; Perfil = $o.perfil; Modo = $o.modo }
        } catch {}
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
          <TextBlock Text="Grand Theft Auto VI" FontSize="32" FontWeight="Black"/>
          <TextBlock x:Name="TxtSubtitulo" Text="Build de Xbox Series rodando no PC" Style="{StaticResource Sub}" FontSize="13" Margin="0,0,0,12"/>

          <Border x:Name="Aviso" Visibility="Collapsed" CornerRadius="10" Padding="14,10" Margin="0,0,0,12" Background="#C82A1238" BorderBrush="{StaticResource Accent}" BorderThickness="1">
            <DockPanel>
              <Button x:Name="BtnAvisoX" DockPanel.Dock="Right" Style="{StaticResource Link}" Padding="0">
                <TextBlock Text="&#xE8BB;" FontFamily="Segoe MDL2 Assets" FontSize="9"/>
              </Button>
              <Button x:Name="BtnAvisoLog" DockPanel.Dock="Right" Style="{StaticResource Link}" Content="Ver log" Visibility="Collapsed"/>
              <Button x:Name="BtnAvisoAtualizar" DockPanel.Dock="Right" Style="{StaticResource Link}" Content="Ver atualização" Visibility="Collapsed"/>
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

          <Border Style="{StaticResource Card}" Margin="0,12,0,0">
            <StackPanel>
              <DockPanel>
                <TextBlock x:Name="TxtMaior" DockPanel.Dock="Right" Style="{StaticResource Sub}" Margin="0"/>
                <TextBlock Text="ÚLTIMOS 14 DIAS" Style="{StaticResource Label}"/>
              </DockPanel>
              <Canvas x:Name="Grafico" Height="118" Margin="0,12,0,0" ClipToBounds="False"/>
            </StackPanel>
          </Border>
        </StackPanel>

        <Grid Grid.Column="2">
          <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
          </Grid.RowDefinitions>
          <Border x:Name="CardJogando" Grid.Row="0" Style="{StaticResource Card}" Margin="0,0,0,12" Visibility="Collapsed" BorderBrush="{StaticResource Accent}" BorderThickness="1.5">
            <StackPanel>
              <StackPanel Orientation="Horizontal">
                <Ellipse Width="9" Height="9" Fill="#3DDC84" VerticalAlignment="Center"/>
                <TextBlock Text="JOGANDO AGORA" Style="{StaticResource Label}" Margin="8,0,0,0" Foreground="#3DDC84"/>
              </StackPanel>
              <TextBlock x:Name="TxtJogando" Text="0min" Style="{StaticResource Valor}"/>
              <TextBlock x:Name="TxtJogandoSub" Style="{StaticResource Sub}"/>
            </StackPanel>
          </Border>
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
                     Text="As principais opções de imagem e desempenho do CNF. Escolha e clique em Salvar: vale na próxima vez que o jogo abrir (com o jogo aberto, use o menu F10)."/>
          <DockPanel DockPanel.Dock="Top" Margin="0,0,0,12">
            <TextBlock Text="PRONTOS:" Style="{StaticResource Label}" VerticalAlignment="Center" Margin="0,0,10,0"/>
            <Button x:Name="BtnGrafFps" Style="{StaticResource Seletor}" Margin="0,0,8,0" Content="Mais FPS"/>
            <Button x:Name="BtnGrafEquil" Style="{StaticResource Seletor}" Margin="0,0,8,0" Content="Equilibrado"/>
            <Button x:Name="BtnGrafBonito" Style="{StaticResource Seletor}" Margin="0,0,8,0" Content="Mais bonito"/>
            <TextBlock x:Name="TxtGrafAviso" Foreground="#3DDC84" FontSize="12.5" VerticalAlignment="Center" TextWrapping="Wrap"/>
          </DockPanel>
          <DockPanel DockPanel.Dock="Bottom" Margin="0,12,0,0" LastChildFill="False">
            <Button x:Name="BtnGrafSalvar" DockPanel.Dock="Right" Style="{StaticResource Jogar}" Width="130" Height="34" Margin="8,0,0,0">
              <TextBlock Text="Salvar" FontSize="14" FontWeight="Bold"/>
            </Button>
            <Button x:Name="BtnGrafDescartar" DockPanel.Dock="Right" Style="{StaticResource Seletor}" Height="34" Margin="8,0,0,0">
              <TextBlock Text="Descartar" Margin="4,3,4,0"/>
            </Button>
            <Button x:Name="BtnGrafPadrao" DockPanel.Dock="Right" Style="{StaticResource Link}" VerticalAlignment="Center" Content="Voltar ao padrão"
                    ToolTip="Frame gen desligado, DLSS, Desempenho, texturas 1 nível abaixo, Reflex ligado, sem desfoque, 30 FPS, VRAM 3,3 GB"/>
            <TextBlock x:Name="TxtGrafPendente" DockPanel.Dock="Left" VerticalAlignment="Center" FontSize="12.5" Foreground="#FFB86B"/>
          </DockPanel>
          <ScrollViewer VerticalScrollBarVisibility="Auto">
            <StackPanel x:Name="ListaGraficos"/>
          </ScrollViewer>
        </DockPanel>
      </Border>
    </Grid>

    <!-- Atualizar o CNF -->
    <Grid x:Name="PainelAtualizar" Background="#CC000000" Visibility="Collapsed">
      <Border Style="{StaticResource Card}" Background="#F2160C26" Width="760" Height="740" VerticalAlignment="Center" Padding="26,20">
        <DockPanel>
          <DockPanel DockPanel.Dock="Top" Margin="0,0,0,10">
            <Button x:Name="BtnAtualizarX" DockPanel.Dock="Right" Style="{StaticResource Link}">
              <TextBlock Text="&#xE8BB;" FontFamily="Segoe MDL2 Assets" FontSize="11"/>
            </Button>
            <TextBlock Text="Atualizações" FontSize="22" FontWeight="Bold" VerticalAlignment="Center"/>
          </DockPanel>

          <!-- O proprio DGTA Launcher -->
          <Border DockPanel.Dock="Top" Style="{StaticResource Card}" Padding="16,10" Margin="0,0,0,16">
            <DockPanel>
              <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center">
                <Button x:Name="BtnLauncherProcurar" Style="{StaticResource Link}" Content="Procurar" Margin="0,0,12,0" VerticalAlignment="Center"/>
                <Button x:Name="BtnLauncherAtualizar" Style="{StaticResource Jogar}" Width="190" Height="34">
                  <StackPanel Orientation="Horizontal">
                    <TextBlock Text="&#xE777;" FontFamily="Segoe MDL2 Assets" FontSize="13" VerticalAlignment="Center" Margin="0,0,8,0"/>
                    <TextBlock Text="Atualizar launcher" FontSize="14" FontWeight="Bold"/>
                  </StackPanel>
                </Button>
              </StackPanel>
              <StackPanel Margin="0,0,12,0">
                <TextBlock Text="DGTA LAUNCHER" Style="{StaticResource Label}"/>
                <TextBlock x:Name="TxtLauncherVer" Text="—" FontSize="15" FontWeight="SemiBold" TextTrimming="CharacterEllipsis"/>
                <TextBlock x:Name="TxtLauncherSub" Style="{StaticResource Sub}" TextWrapping="Wrap" MaxHeight="54" TextTrimming="CharacterEllipsis"/>
              </StackPanel>
            </DockPanel>
          </Border>
          <TextBlock DockPanel.Dock="Top" Text="CNF" FontSize="17" FontWeight="Bold" Margin="0,0,0,2"/>
          <TextBlock DockPanel.Dock="Top" Style="{StaticResource Sub}" TextWrapping="Wrap" Margin="0,0,0,14"
                     Text="Procura a versão nova do CNF no GitHub (LarpCity). A instalação vai para uma pasta nova, com seus saves, configurações e cache, e a versão atual fica guardada como backup."/>

          <UniformGrid DockPanel.Dock="Top" Columns="2" Margin="0,0,0,12">
            <Border Style="{StaticResource Card}" Margin="0,0,6,0" Padding="16,10">
              <StackPanel>
                <TextBlock Text="INSTALADA" Style="{StaticResource Label}"/>
                <TextBlock x:Name="TxtVerInstalada" Text="—" Style="{StaticResource Valor}" FontSize="24"/>
                <TextBlock x:Name="TxtVerInstaladaSub" Style="{StaticResource Sub}" TextTrimming="CharacterEllipsis"/>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource Card}" Margin="6,0,0,0" Padding="16,10">
              <StackPanel>
                <TextBlock Text="MAIS NOVA NO GITHUB" Style="{StaticResource Label}"/>
                <TextBlock x:Name="TxtVerNova" Text="—" Style="{StaticResource Valor}" FontSize="24"/>
                <TextBlock x:Name="TxtVerNovaSub" Style="{StaticResource Sub}" TextTrimming="CharacterEllipsis"/>
              </StackPanel>
            </Border>
          </UniformGrid>

          <StackPanel DockPanel.Dock="Top" Margin="0,0,0,10">
            <TextBlock x:Name="TxtAtualizarStatus" FontSize="13.5" TextWrapping="Wrap" Margin="0,0,0,6"/>
            <ProgressBar x:Name="BarraAtualizar" Height="6" Minimum="0" Maximum="100" Foreground="#FF2E88" Background="#26FFFFFF" BorderThickness="0" Visibility="Collapsed"/>
          </StackPanel>

          <DockPanel DockPanel.Dock="Bottom" Margin="0,12,0,0">
            <CheckBox x:Name="ChkAutoBaixar" DockPanel.Dock="Left" Style="{StaticResource Chave}" VerticalAlignment="Center"
                      Content="Baixar sozinho quando sair versão nova (instalar é sempre você)"/>
          </DockPanel>
          <WrapPanel DockPanel.Dock="Bottom" Margin="0,12,0,0">
            <Button x:Name="BtnProcurar" Style="{StaticResource Seletor}" Margin="0,0,8,0" Height="34">
              <StackPanel Orientation="Horizontal" Margin="2,3,4,0">
                <TextBlock Text="&#xE72C;" FontFamily="Segoe MDL2 Assets" FontSize="12" VerticalAlignment="Center" Margin="0,0,6,0"/>
                <TextBlock Text="Procurar agora"/>
              </StackPanel>
            </Button>
            <Button x:Name="BtnBaixar" Style="{StaticResource Seletor}" Margin="0,0,8,0" Height="34">
              <StackPanel Orientation="Horizontal" Margin="2,3,4,0">
                <TextBlock Text="&#xE896;" FontFamily="Segoe MDL2 Assets" FontSize="12" VerticalAlignment="Center" Margin="0,0,6,0"/>
                <TextBlock Text="Baixar"/>
              </StackPanel>
            </Button>
            <Button x:Name="BtnInstalar" Style="{StaticResource Jogar}" Width="150" Height="34" Margin="0,0,8,0">
              <StackPanel Orientation="Horizontal">
                <TextBlock Text="&#xE7B8;" FontFamily="Segoe MDL2 Assets" FontSize="13" VerticalAlignment="Center" Margin="0,0,8,0"/>
                <TextBlock Text="Instalar" FontSize="14" FontWeight="Bold"/>
              </StackPanel>
            </Button>
            <Button x:Name="BtnApagarAntigas" Style="{StaticResource Link}" Content="Apagar versões antigas" Margin="0,0,8,0" VerticalAlignment="Center"/>
            <Button x:Name="BtnGithub" Style="{StaticResource Link}" Content="Ver no GitHub" VerticalAlignment="Center"/>
          </WrapPanel>

          <TextBlock DockPanel.Dock="Top" Text="O QUE MUDOU" Style="{StaticResource Label}" Margin="0,4,0,6"/>
          <TextBox x:Name="TxtNotas" IsReadOnly="True" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto" Background="#40000000"
                   Foreground="#E0D6EE" BorderBrush="#30FFFFFF" BorderThickness="1" Padding="10,8" FontSize="12.5"/>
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
    if (Test-Path $ico) { $janela.Icon = [Windows.Media.Imaging.BitmapFrame]::Create((New-Object Uri $ico)) }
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
$ui.TxtSubtitulo.Text = 'Build de Xbox Series rodando no PC  ·  CNF ' + ((Split-Path $JogoDir -Leaf) -replace '^CNF-Larp-', '')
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
        })
        [void]$painel.Children.Add($r)
        $script:pilulasEntrada += $r
    }
}
$ui.TxtEntradaDica.Text = $EntradasDica[$script:entrada]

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
    if (Test-Path $ControlsIni) { Copy-Item $ControlsIni "$ControlsIni.bak" -Force; Remove-Item $ControlsIni -Force }
    $script:capturando = $null; Update-Teclas
    $ui.TxtTeclasAviso.Text = 'Teclas padrão restauradas (cópia das suas em controls.ini.bak).'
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
    $script:atalhos = Read-Atalhos
    foreach ($r in $ui.PainelToques.Children) { $r.IsChecked = ([int]$r.Tag -eq [int]$script:atalhos.toques) }
    $ui.ChkLbRb.IsChecked = ($script:atalhos.segurar_lb_rb -ne '0')
    Update-Atalhos; Update-Teclas
    $ui.TxtTeclasAviso.Text = ''
    $ui.PainelControles.Visibility = 'Visible'
}
$ui.BtnControles.Add_Click({ Show-Controles })
$ui.BtnConfigControle.Add_Click({ Show-Controles })
$ui.BtnControlesX.Add_Click({ $script:capturando = $null; $ui.PainelControles.Visibility = 'Collapsed' })

# ---------- Diagnosticos das partidas ----------
function Read-Diags {
    $lista = @()
    if (Test-Path $DiagFile) {
        foreach ($l in Get-Content $DiagFile -Encoding UTF8) {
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
    $corV = if ([int]$d.pct_vram_acima -ge 30) { '#FF6B81' } elseif ([int]$d.pct_vram_acima -ge 10) { '#FFB86B' } else { '#3DDC84' }
    Add-DiagCard 'MEMÓRIA DA PLACA' ("{0:N1} GB" -f ([double]$d.vram_max / 1024)) ("pico · limite {0:N1} GB · acima {1}% do tempo" -f ([double]$d.vram_limite / 1024), $d.pct_vram_acima) $corV
    Add-DiagCard 'PLACA OCUPADA' ("$($d.gpu_ocupada)%") ("shaders criados em jogo: $($d.esperas_shader)") ''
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
    $alt = 92; $gap = 6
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
        if ($v -gt 0 -and $bw -ge 24) { Add-Texto $c (Format-Dur $v -Curto) ($x - 6) ($alt - $h - 15) ($bw + 12) '#E0D6EE' 9.5 }
        $cor = if ($d -eq $hoje) { '#FFFFFF' } else { '#8E7FA6' }
        Add-Texto $c $d.Day ($x) ($alt + 6) $bw $cor 10.5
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
        $b.Text = "$p · $m"; $b.FontSize = 11; $b.Foreground = New-Brush '#8E7FA6'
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
function Show-Aviso([string]$texto, [switch]$Log, [switch]$Atualizar) {
    $ui.TxtAviso.Text = $texto
    $ui.BtnAvisoLog.Visibility = $(if ($Log) { 'Visible' } else { 'Collapsed' })
    $ui.BtnAvisoAtualizar.Visibility = $(if ($Atualizar) { 'Visible' } else { 'Collapsed' })
    $ui.Aviso.Visibility = 'Visible'
}
$ui.BtnAvisoX.Add_Click({ $ui.Aviso.Visibility = 'Collapsed'; Remove-Item $ErroFile -ErrorAction SilentlyContinue })

# ---------- Jogo rodando ----------
$script:rodando = $null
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
        if (-not $agora) { $ui.CardJogando.Visibility = 'Collapsed'; if ($null -ne $script:rodando) { [void](Update-Stats) } }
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
    if (-not (Test-CnfInstalado)) { Show-Atualizar; return }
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
    if ($joy) { $jp = Get-Process Joyxoff -ErrorAction SilentlyContinue | Select-Object -First 1; if ($jp -and $jp.Path) { Set-Content $JoyMarca $jp.Path -Encoding UTF8 } }
    try { $res = @(& $Limpar -Modo $modo -FecharJoyxoff:$joy) } catch {}
    Start-Sleep -Milliseconds 800
    $liberou = [math]::Max(0, (Get-RamLivreGB) - $livreAntes)
    $fechados = @($res | Where-Object Fechado).Count

    $ui.OverlayTxt.Text = 'Abrindo o jogo...'
    $ui.OverlaySub.Text = "$fechados programa(s) fechados • liberou {0:N1} GB de RAM" -f $liberou
    Update-Tela
    $argumentos = '--jogo "{0}" --dados "{1}" --perfil {2} --modo {3} --lembrete {4} --controle {5} --reabrir "{6}"' -f `
        $JogoDir, $Dados, $cfg.perfil, $modo, [int]$cfg.lembrete, $(if ($cfg.controle -or $script:atalhos.mira_clique -eq '1' -or $script:atalhos.mira_r3_1p -eq '1' -or $joy) { 1 } else { 0 }), $(if ($cfg.reabrir) { $Vbs } else { '' })
    try { [void](Repair-TeclaMira) } catch {}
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
    @{ chave = 'motion_blur'; arq = 's'; nome = 'Desfoque de movimento'; dica = 'Borrão ao mexer a câmera.'
        op = [ordered]@{ 'off' = 'Desligado'; 'on' = 'Ligado' } }
    @{ chave = 'frame_rate'; arq = 'o'; nome = 'Limite de FPS'; dica = 'O máximo que o jogo tenta alcançar (30 é o do próprio jogo).'
        op = [ordered]@{ '30' = '30'; '40' = '40'; '60' = '60' } }
    @{ chave = 'stream_budget'; arq = 'o'; nome = 'Memória da placa (VRAM)'; dica = 'Quanto dos 6 GB da placa o jogo usa para texturas e cenário. Menos = menos travadas longas e crash; baixo demais, as texturas demoram a carregar ou piscam. 3,3 GB foi o que ficou melhor.'
        op = [ordered]@{ '2500' = '2,5 GB'; '3000' = '3 GB'; '3300' = '3,3 GB'; '3600' = '3,6 GB'; 'default' = 'Do jogo (~4 GB)' } }
)
# valor de VRAM fora da lista (mudado a mao no options.ini): aparece como opcao tambem
$vramAtual = $(try { foreach ($l in [IO.File]::ReadAllLines($OptionsIni)) { if ($l -match '^\s*stream_budget\s*=\s*(\S+)') { $matches[1].ToLower() } } } catch { '' })
$gv = $Graficos | Where-Object { $_.chave -eq 'stream_budget' }
if ($vramAtual -match '^\d+$' -and -not $gv.op.Contains($vramAtual)) { $gv.op.Insert(0, $vramAtual, ('{0:0.0} GB' -f ([double]$vramAtual / 1000)).Replace('.', ',')) }
# Padrao (botao "Voltar ao padrao"): o que ficou melhor nos testes, sem frame gen
$GrafPadrao = [ordered]@{ frame_generation = 'off'; upscaler = 'dlss'; upscaler_mode = 'performance'; texture_detail = '1 level down'; reflex = 'on'; motion_blur = 'off'; frame_rate = '30'; stream_budget = '3300' }
$GrafProntos = @{
    fps    = @{ frame_generation = 'off'; upscaler = 'dlss'; upscaler_mode = 'performance'; texture_detail = '1 level down'; reflex = 'on'; motion_blur = 'off' }
    equil  = @{ frame_generation = 'off'; upscaler = 'dlss'; upscaler_mode = 'balanced'; texture_detail = '1 level down'; reflex = 'on'; motion_blur = 'off' }
    bonito = @{ upscaler = 'dlss'; upscaler_mode = 'quality'; texture_detail = 'full'; reflex = 'on'; motion_blur = 'off' }
}
function Get-ArqGrafico([string]$arq) { if ($arq -eq 'o') { $OptionsIni } else { $GraficosIni } }
function Get-Grafico([string]$chave, [string]$arq) {
    $p = Get-ArqGrafico $arq
    if (Test-Path $p) {
        foreach ($l in [IO.File]::ReadAllLines($p)) { if ($l -match ('^\s*' + [regex]::Escape($chave) + '\s*=\s*(.*?)\s*$')) { return $matches[1] } }
    }
    return ''
}
function Set-Grafico([string]$chave, [string]$valor, [string]$arq) {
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
foreach ($g in $Graficos) {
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
        $r.Add_Checked({ param($s) if ($script:grafCarregando) { return }; $script:grafPend[$s.Tag.chave] = $s.Tag; Update-GrafPendente })
        [void]$wrap.Children.Add($r); $lista += $r
    }
    $script:grafPilulas[$g.chave] = $lista
    [void]$linha.Children.Add($esq); [void]$linha.Children.Add($wrap)
    [void]$ui.ListaGraficos.Children.Add($linha)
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
function Update-Graficos {
    $script:grafCarregando = $true
    try {
        foreach ($g in $Graficos) {
            $v = (Get-Grafico $g.chave $g.arq).ToLower()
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
function Show-Graficos { $ui.TxtGrafAviso.Text = ''; Undo-Graficos; Update-MemoriaVirtual; $ui.PainelGraficos.Visibility = 'Visible' }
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
$ui.BtnGrafPadrao.Add_Click({
    foreach ($k in $GrafPadrao.Keys) { Select-GrafValor $k $GrafPadrao[$k] }
    $ui.TxtGrafPendente.Text = 'Padrão escolhido: clique em Salvar'
})
$ui.BtnGrafFps.Add_Click({ Set-GrafPronto 'fps' 'Mais FPS' })
$ui.BtnGrafEquil.Add_Click({ Set-GrafPronto 'equil' 'Equilibrado' })
$ui.BtnGrafBonito.Add_Click({ Set-GrafPronto 'bonito' 'Mais bonito' })
$ui.BtnGrafFps.ToolTip = 'Frame gen desligado, DLSS Desempenho, texturas 1 nível abaixo, Reflex ligado'
$ui.BtnGrafEquil.ToolTip = 'Frame gen desligado, DLSS Equilibrado, texturas 1 nível abaixo, Reflex ligado'
$ui.BtnGrafBonito.ToolTip = 'DLSS Qualidade, texturas no máximo, Reflex ligado (o frame gen fica como está)'
# ---------- Atualizar o CNF ----------
# O trabalho pesado fica no atualizar-cnf.ps1 (roda escondido); aqui so mostramos o andamento.
# Baixar pode ser automatico; instalar e sempre pelo botao, com confirmacao.
$script:updProc = $null; $script:updAcao = ''; $script:updSilencioso = $false
$ptBR = [Globalization.CultureInfo]::GetCultureInfo('pt-BR')
function Read-UpdJson([string]$arq) { if (Test-Path $arq) { try { return (Get-Content $arq -Raw -Encoding UTF8 | ConvertFrom-Json) } catch {} }; return $null }
function Get-VerNum([string]$s) { try { return [version](($s -replace '^.*?v?(\d+(\.\d+)+).*$', '$1')) } catch { return $null } }
function Test-CnfInstalado { Test-Path (Join-Path $JogoDir 'bin\larp.exe') }
function Get-VerInstalada { if (-not (Test-CnfInstalado)) { return 'não instalado' }; 'v' + ((Split-Path $JogoDir -Leaf) -replace '^CNF-Larp-v', '') }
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
    $antigas = @(Get-ChildItem 'C:\Jogos' -Directory -Filter 'CNF-Larp-v*' -ErrorAction SilentlyContinue | Where-Object { $_.FullName -ne $JogoDir } | ForEach-Object { $_.Name -replace '^CNF-Larp-', '' })
    $ui.TxtVerInstaladaSub.Text = $(if ($antigas.Count) { 'backup guardado: ' + ($antigas -join ', ') } else { 'nenhuma versão antiga guardada' })
    if ($e) {
        $i = $e.info
        $ui.TxtVerNova.Text = $i.nova
        $partes = @()
        try { $partes += 'publicada em ' + ([datetime]$i.publicado).ToString('dd/MM/yyyy', $ptBR) } catch {}
        if ($i.tamanho) { $partes += ('{0:N0} MB' -f ([double]$i.tamanho / 1MB)) }
        if ($i.cache) { $partes += [string]$i.cache }
        $ui.TxtVerNovaSub.Text = $partes -join '  ·  '
        $ui.TxtVerNovaSub.ToolTip = $ui.TxtVerNovaSub.Text
        $ui.TxtNotas.Text = ConvertFrom-Notas ([string]$i.notas)
    } else {
        $ui.TxtVerNova.Text = '—'; $ui.TxtVerNovaSub.Text = 'ainda não procurou'; $ui.TxtNotas.Text = ''
    }
    $ui.BtnProcurar.IsEnabled = -not $ocupado
    $ui.BtnBaixar.IsEnabled = (-not $ocupado) -and $e -and $e.tem_nova -and -not $e.baixado
    $ui.BtnInstalar.IsEnabled = (-not $ocupado) -and (($e -and $e.baixado) -or -not (Test-CnfInstalado))
    $ui.BtnApagarAntigas.IsEnabled = (-not $ocupado) -and $antigas.Count -gt 0
    $ui.BtnGithub.IsEnabled = [bool]($e -and $e.info.pagina)
    $li = Get-LauncherEstado
    $ui.PontoAtualizar.Visibility = $(if (($e -and $e.tem_nova) -or $li) { 'Visible' } else { 'Collapsed' })
    $ui.BtnAtualizar.ToolTip = $(if ($e -and $e.baixado) { "CNF $($e.info.nova) baixado: pronto para instalar" } elseif ($e -and $e.tem_nova) { "Saiu o CNF $($e.info.nova)" } elseif ($li) { 'Tem atualização do DGTA Launcher' } else { 'Procurar atualizações' })
    Update-CardLauncher
    if (-not $ocupado) {
        $ui.BarraAtualizar.Visibility = 'Collapsed'
        if (-not $ui.TxtAtualizarStatus.Text) {
            $ui.TxtAtualizarStatus.Foreground = New-Brush '#E0D6EE'
            $ui.TxtAtualizarStatus.Text = $(if (-not (Test-CnfInstalado)) { 'O CNF ainda não está instalado neste PC. Clique em Instalar e escolha a pasta do jogo (a que tem o game_scarlett_master.exe).' }
                elseif (-not $e) { 'Clique em "Procurar agora" para ver se tem versão nova.' }
                elseif ($e.baixado) { "O CNF $($e.info.nova) já está baixado e conferido. Quando quiser, clique em Instalar (com o jogo fechado)." }
                elseif ($e.tem_nova) { "Tem versão nova: $($e.info.nova). Clique em Baixar." }
                else { "Você já está na versão mais nova. Última busca: " + $(try { ([datetime]$e.info.verificado).ToString('dd/MM HH:mm', $ptBR) } catch { '?' }) + '.' })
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
    if ($e.baixado) { Show-Aviso "O CNF $($e.info.nova) já foi baixado e está pronto para instalar." -Atualizar }
    else { Show-Aviso "Saiu uma versão nova do CNF: $($e.info.nova)." -Atualizar }
}
function Update-JogoDir {
    # Depois de instalar, passa a usar a pasta nova.
    $n = Get-ChildItem 'C:\Jogos' -Directory -Filter 'CNF-Larp-v*' | Where-Object { Test-Path (Join-Path $_.FullName 'bin\launch.ps1') } |
        Sort-Object { $v = Get-VerNum $_.Name; if ($v) { $v } else { [version]'0.0' } } -Descending | Select-Object -First 1
    if (-not $n) { return }
    $script:JogoDir = $n.FullName
    $script:LogFile = Join-Path $JogoDir 'logs\play.log'
    $script:EntradaIni = Join-Path $JogoDir 'data\7952987A\menu_style.ini'
    $script:GraficosIni = Join-Path $JogoDir 'data\7952987A\settings.ini'
    $script:OptionsIni = Join-Path $JogoDir 'options.ini'
    $script:AtalhosIni = Join-Path $JogoDir 'atalhos-controle.ini'
    $script:ControlsIni = Join-Path $JogoDir 'controls.ini'
    $script:ControlsEx = Join-Path $JogoDir 'controls.example.ini'
    try { $script:GameDir = (Get-Content (Join-Path $JogoDir 'game-dir.txt') -TotalCount 1).Trim() } catch {}
    $ui.TxtSubtitulo.Text = 'Build de Xbox Series rodando no PC  ·  CNF ' + ((Split-Path $JogoDir -Leaf) -replace '^CNF-Larp-', '')
}
function Start-Atualizador([string]$acao, [switch]$Silencioso, [string]$Extra = '') {
    if ($script:updProc -or -not (Test-Path $UpdScript)) { return }
    Remove-Item $UpdStatus -Force -ErrorAction SilentlyContinue
    $arg = ('-NoProfile -ExecutionPolicy Bypass -File "{0}" -Acao {1} -Dados "{2}" ' -f $UpdScript, $acao, $Dados) + $Extra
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
        $p = Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction Stop | Where-Object { $_.CommandLine -match 'atualizar-cnf\.ps1' } | Select-Object -First 1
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
    $ui.TxtLauncherVer.Text = $(if ($tem) { 'Tem atualização!  (' + (Get-LauncherVerTexto $i.nova $i.nova_data) + ')' } else { 'Instalado: ' + (Get-LauncherVerTexto $atual $(if ($i -and $i.atual -eq $atual) { $i.nova_data } else { '' })) })
    $ui.TxtLauncherVer.Foreground = New-Brush $(if ($tem) { '#3DDC84' } else { '#FFFFFF' })
    if ($script:lupdMsg) { $ui.TxtLauncherSub.Text = $script:lupdMsg[0]; $ui.TxtLauncherSub.Foreground = New-Brush $script:lupdMsg[1] }
    elseif ($tem) {
        $n = @($i.notas)
        $ui.TxtLauncherSub.Text = $(if ($n.Count) { 'O que mudou: ' + (($n | Select-Object -First 3 | ForEach-Object { ($_ -replace '^\S+\s+\S+\s+', '') }) -join '  ·  ') } else { 'Versão nova disponível.' })
        $ui.TxtLauncherSub.Foreground = New-Brush '#B8AECB'
    } elseif ($i) {
        $ui.TxtLauncherSub.Text = 'Está na versão mais nova. Última busca: ' + $(try { ([datetime]$i.verificado).ToString('dd/MM HH:mm', $ptBR) } catch { '?' }) + '.'
        $ui.TxtLauncherSub.Foreground = New-Brush '#B8AECB'
    } else { $ui.TxtLauncherSub.Text = 'Ainda não procurou.'; $ui.TxtLauncherSub.Foreground = New-Brush '#B8AECB' }
    $ui.TxtLauncherSub.ToolTip = $(if ($tem -and @($i.notas).Count) { (@($i.notas) -join "`n") } else { $null })
    $ui.BtnLauncherProcurar.IsEnabled = -not $ocupado
    $ui.BtnLauncherAtualizar.IsEnabled = (-not $ocupado) -and $tem
}
function Start-AtualizarLauncher([string]$acao, [switch]$Silencioso) {
    if ($script:lupdProc -or -not (Test-Path $LUpdScript)) { return }
    Remove-Item $LUpdStatus -Force -ErrorAction SilentlyContinue
    $arg = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -Acao {1} -Dados "{2}" -Cnf "{3}"' -f $LUpdScript, $acao, $Dados, $JogoDir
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
    if (Test-Path $vbs) { Start-Process wscript.exe -ArgumentList ('"{0}"' -f $vbs) }
    $janela.Close()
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
    if (-not (Test-CnfInstalado)) { Install-CnfPrimeira; return }
    $e = Get-UpdEstado; if (-not $e -or -not $e.baixado) { return }
    $txt = "Instalar o CNF $($e.info.nova)?`n`nVai para uma pasta nova, levando seus saves, configurações, controles e o cache de shaders. A versão atual ($(Get-VerInstalada)) continua guardada como backup.`n`nPode levar alguns minutos (o cache é grande)."
    if ($e.info.cache) { $txt += "`n`nCache: $($e.info.cache)" }
    if ([Windows.MessageBox]::Show($janela, $txt, 'Instalar atualização do CNF', 'YesNo', 'Question') -ne 'Yes') { return }
    Start-Atualizador 'Instalar'
})
$ui.BtnApagarAntigas.Add_Click({
    $antigas = @(Get-ChildItem 'C:\Jogos' -Directory -Filter 'CNF-Larp-v*' | Where-Object { $_.FullName -ne $JogoDir } | ForEach-Object { $_.Name })
    if (-not $antigas.Count) { return }
    $txt = "Apagar de vez estas versões antigas do CNF?`n`n  " + ($antigas -join "`n  ") + "`n`nA versão em uso ($(Get-VerInstalada)), seus saves e configurações não são mexidos. Só faça isso depois de jogar e ver que a nova está boa: não dá para desfazer."
    if ([Windows.MessageBox]::Show($janela, $txt, 'Apagar versões antigas', 'YesNo', 'Warning') -ne 'Yes') { return }
    Start-Atualizador 'ApagarAntigas'
})
$ui.BtnGithub.Add_Click({ $e = Get-UpdEstado; $u = $(if ($e -and $e.info.pagina) { [string]$e.info.pagina } else { 'https://github.com/larpcity/larp/releases' }); if ($u -match '^https://github\.com/') { Start-Process $u } })
$ui.ChkAutoBaixar.IsChecked = [bool]$cfg.auto_baixar
$ui.ChkAutoBaixar.Add_Click({ $cfg.auto_baixar = [bool]$ui.ChkAutoBaixar.IsChecked; Save-Config })

# ---------- Inicio ----------
$janela.Add_Loaded({
    # JoyXoff fechado para jogar: abre de novo (o jogo ja fechou)
    if (-not $Captura -and (Test-Path $JoyMarca) -and -not (Get-Process larp -ErrorAction SilentlyContinue)) {
        $jx = (Get-Content $JoyMarca -TotalCount 1 -Encoding UTF8).Trim(); Remove-Item $JoyMarca -Force -ErrorAction SilentlyContinue
        if ($jx -and (Test-Path $jx) -and -not (Get-Process Joyxoff -ErrorAction SilentlyContinue)) { try { Start-Process $jx -WorkingDirectory (Split-Path $jx) } catch {} }
    }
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
        if ($CapturaPainel -eq 'atualizar') { Show-Atualizar }
        if ($CapturaPainel -eq 'graficos') { Show-Graficos }
        if ($CapturaPainel -eq 'graficos-fim') { Show-Graficos; $ui.ListaGraficos.Parent.ScrollToEnd() }
    if ($CapturaPainel -eq 'graficos-padrao') { Show-Graficos; $ui.BtnGrafPadrao.RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Primitives.ButtonBase]::ClickEvent))) }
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
