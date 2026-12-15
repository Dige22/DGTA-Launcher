# Modo TV do DGTA Launcher: tela cheia, tudo pelo controle (como o Big Picture da Steam). Carregado pelo CNF-Launcher.ps1.
# O controle (XInput) e achado sozinho, na abertura ou se for ligado depois. Funciona tambem na janela normal.
#   A seleciona | B volta | View liga/desliga o JoyXoff | Menu vai para o Jogar (na janela normal: entra no modo TV)
# So responde com o launcher na frente: no jogo ou em outro programa, o controle e deles.
# As escolhas ficam em dados\tv.json (valem para os dois motores).

Add-Type -ReferencedAssemblies PresentationFramework, PresentationCore, WindowsBase, System.Xaml -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;

namespace DGTA {
    [StructLayout(LayoutKind.Sequential)]
    public struct PadEstado { public uint Pacote; public ushort Botoes; public byte LT, RT; public short LX, LY, RX, RY; }

    public static class Pad {
        [DllImport("xinput1_4.dll")] static extern uint XInputGetState(uint i, out PadEstado e);
        [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
        [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
        [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
        [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);

        public static bool Conectado;
        public static double RolarY;                         // analogico direito, -1 a 1
        public static bool Simular; public static PadEstado Simulado;   // so para teste
        static readonly bool[] ligado = new bool[4];
        static DateTime proxBusca = DateTime.MinValue, ultimoUso = DateTime.MinValue, proxRepete;
        static ushort antes; static string dirAntes = "";
        static readonly string[] nomes = { "MENU", "VIEW", "LB", "RB", "A", "B", "X", "Y" };
        static readonly ushort[] bits = { 0x10, 0x20, 0x100, 0x200, 0x1000, 0x2000, 0x4000, 0x8000 };

        public static double MsDesdeUso() { return (DateTime.UtcNow - ultimoUso).TotalMilliseconds; }

        // Le todos os controles e devolve as acoes novas (direcao segurada repete).
        public static string[] Ler() {
            DateTime agora = DateTime.UtcNow;
            ushort b = 0; int lx = 0, ly = 0, ry = 0; bool algum = false;
            bool busca = agora >= proxBusca;                 // perguntar por controle ausente e lento: so a cada 2 s
            if (busca) proxBusca = agora.AddSeconds(2);
            for (uint i = 0; i < 4; i++) {
                if (!ligado[i] && !busca && !Simular) continue;
                PadEstado e;
                if (Simular) { if (i > 0) break; e = Simulado; ligado[i] = true; }
                else ligado[i] = XInputGetState(i, out e) == 0;
                if (!ligado[i]) continue;
                algum = true; b |= e.Botoes;
                if (Math.Abs((int)e.LX) > Math.Abs(lx)) lx = e.LX;
                if (Math.Abs((int)e.LY) > Math.Abs(ly)) ly = e.LY;
                if (Math.Abs((int)e.RY) > Math.Abs(ry)) ry = e.RY;
            }
            Conectado = algum;
            RolarY = Math.Abs(ry) > 9000 ? ry / 32768.0 : 0;
            if (b != 0 || Math.Abs(lx) > 9000 || Math.Abs(ly) > 9000 || RolarY != 0) ultimoUso = agora;

            List<string> r = new List<string>();
            string d = "";
            if ((b & 1) != 0) d = "cima"; else if ((b & 2) != 0) d = "baixo"; else if ((b & 4) != 0) d = "esquerda"; else if ((b & 8) != 0) d = "direita";
            else if (Math.Max(Math.Abs(lx), Math.Abs(ly)) > (dirAntes == "" ? 18000 : 12000))
                d = Math.Abs(lx) > Math.Abs(ly) ? (lx > 0 ? "direita" : "esquerda") : (ly > 0 ? "cima" : "baixo");
            if (d != dirAntes) { if (d != "") { r.Add(d); proxRepete = agora.AddMilliseconds(380); } dirAntes = d; }
            else if (d != "" && agora >= proxRepete) { r.Add(d); proxRepete = agora.AddMilliseconds(110); }

            for (int i = 0; i < bits.Length; i++) if ((b & bits[i]) != 0 && (antes & bits[i]) == 0) r.Add(nomes[i]);
            antes = b;
            return r.ToArray();
        }

        // 0 = outro programa na frente, 1 = o launcher, 2 = uma janela do proprio launcher (mensagem, escolher arquivo)
        public static int Frente(IntPtr launcher) {
            IntPtr f = GetForegroundWindow();
            if (f == launcher) return 1;
            uint pid; GetWindowThreadProcessId(f, out pid);
            return pid == (uint)Process.GetCurrentProcess().Id ? 2 : 0;
        }
        public static IntPtr JanelaDaFrente() { return GetForegroundWindow(); }
        public static void TrazerParaFrente(IntPtr h) {
            keybd_event(0x12, 0, 0, UIntPtr.Zero); keybd_event(0x12, 0, 2, UIntPtr.Zero);   // sem isso o Windows recusa
            SetForegroundWindow(h);
        }
        public static void Tecla(byte vk) { keybd_event(vk, 0, 0, UIntPtr.Zero); keybd_event(vk, 0, 2, UIntPtr.Zero); }
    }

    // Volume do Windows (da saida de som que estiver em uso)
    public static class Volume {
        [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class Enumerador { }
        [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IEnum { [PreserveSig] int Todos(); [PreserveSig] int Padrao(int fluxo, int papel, out IDisp d); }
        [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IDisp { [PreserveSig] int Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o); }
        [ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IVol {
            [PreserveSig] int A(); [PreserveSig] int B(); [PreserveSig] int C(); [PreserveSig] int D();
            [PreserveSig] int SetNivel(float v, IntPtr ctx); [PreserveSig] int F(); [PreserveSig] int GetNivel(out float v);
            [PreserveSig] int H(); [PreserveSig] int I(); [PreserveSig] int J(); [PreserveSig] int K();
            [PreserveSig] int SetMudo(int m, IntPtr ctx); [PreserveSig] int GetMudo(out int m);
        }
        static IVol Pegar() {
            IDisp d; object o; Guid g = typeof(IVol).GUID;
            if (((IEnum)new Enumerador()).Padrao(0, 1, out d) != 0 || d.Activate(ref g, 23, IntPtr.Zero, out o) != 0) return null;
            return (IVol)o;
        }
        public static int Nivel() { float f; IVol v = Pegar(); return v != null && v.GetNivel(out f) == 0 ? (int)Math.Round(f * 100) : -1; }   // -1 = sem saida de som
        public static bool Mudo() { int m; IVol v = Pegar(); return v != null && v.GetMudo(out m) == 0 && m != 0; }
        public static void Mudar(int n) {
            IVol v = Pegar(); if (v == null) return;
            v.SetNivel(Math.Max(0, Math.Min(100, n)) / 100f, IntPtr.Zero);
        }
        public static void Silenciar(bool sim) { IVol v = Pegar(); if (v != null) v.SetMudo(sim ? 1 : 0, IntPtr.Zero); }
    }

    public static class Nav {
        // Tudo que da para escolher com o controle dentro de um painel.
        public static List<FrameworkElement> Alvos(DependencyObject raiz) {
            List<FrameworkElement> l = new List<FrameworkElement>(); Andar(raiz, l); return l;
        }
        static void Andar(DependencyObject o, List<FrameworkElement> l) {
            UIElement u = o as UIElement;
            if (u != null && (u.Visibility != Visibility.Visible || !u.IsEnabled || !u.IsHitTestVisible)) return;
            if (o is ScrollBar) return;
            FrameworkElement f = o as FrameworkElement;
            if (f != null && f.ActualWidth > 1 && f.ActualHeight > 1 &&
                (f is ButtonBase || f is ListBoxItem || (f is Border && f.Cursor == Cursors.Hand))) { l.Add(f); return; }
            int n = VisualTreeHelper.GetChildrenCount(o);
            for (int i = 0; i < n; i++) Andar(VisualTreeHelper.GetChild(o, i), l);
        }
        public static Rect Area(FrameworkElement f, Visual rel) {
            return f.TransformToAncestor(rel).TransformBounds(new Rect(f.RenderSize));
        }
        static double Vao(double a1, double a2, double b1, double b2) { return Math.Max(0, Math.Max(b1 - a2, a1 - b2)); }

        public static FrameworkElement Proximo(DependencyObject raiz, Visual rel, FrameworkElement atual, string dir) {
            Rect c = Area(atual, rel); FrameworkElement melhor = null; double nota = double.MaxValue;
            foreach (FrameworkElement f in Alvos(raiz)) {
                if (f == atual) continue;
                Rect r = Area(f, rel);
                double frente, lado, desvio, dx = (r.Left + r.Right - c.Left - c.Right) / 2, dy = (r.Top + r.Bottom - c.Top - c.Bottom) / 2;
                if (dir == "direita" || dir == "esquerda") {
                    if (dir == "direita" ? dx < 2 : dx > -2) continue;
                    frente = dir == "direita" ? r.Left - c.Right : c.Left - r.Right;
                    lado = Vao(c.Top, c.Bottom, r.Top, r.Bottom); desvio = Math.Abs(dy);
                } else {
                    if (dir == "baixo" ? dy < 2 : dy > -2) continue;
                    frente = dir == "baixo" ? r.Top - c.Bottom : c.Top - r.Bottom;
                    lado = Vao(c.Left, c.Right, r.Left, r.Right); desvio = Math.Abs(dx);
                }
                if (frente < -4) continue;                   // nao esta de fato nessa direcao
                double v = Math.Max(0, frente) + 3 * lado + 0.15 * desvio;
                if (v < nota) { nota = v; melhor = f; }
            }
            return melhor;
        }
        public static FrameworkElement MaisPerto(DependencyObject raiz, Visual rel, Rect perto) {
            FrameworkElement melhor = null; double nota = double.MaxValue;
            foreach (FrameworkElement f in Alvos(raiz)) {
                Rect r = Area(f, rel);
                double v = Math.Abs(r.Left + r.Width / 2 - perto.Left - perto.Width / 2) + Math.Abs(r.Top + r.Height / 2 - perto.Top - perto.Height / 2);
                if (v < nota) { nota = v; melhor = f; }
            }
            return melhor;
        }
        static readonly MethodInfo clique = typeof(ButtonBase).GetMethod("OnClick", BindingFlags.Instance | BindingFlags.NonPublic);
        public static void Clicar(FrameworkElement f) {
            if (f is ButtonBase) clique.Invoke(f, null);     // igual ao clique do mouse (marca chave, pilula...)
            else if (f is ListBoxItem) ((ListBoxItem)f).IsSelected = true;
            else f.RaiseEvent(new MouseButtonEventArgs(Mouse.PrimaryDevice, Environment.TickCount, MouseButton.Left) { RoutedEvent = UIElement.MouseLeftButtonUpEvent });
        }
        public static ScrollViewer Rolagem(DependencyObject de, DependencyObject raiz) {
            for (DependencyObject o = de; o != null && o != raiz; o = VisualTreeHelper.GetParent(o)) {
                ScrollViewer s = o as ScrollViewer; if (s != null && s.ScrollableHeight > 0) return s;
            }
            return null;
        }
    }
}
'@

# ---------- Escolhas ----------
$TvFile = Join-Path $DadosRaiz 'tv.json'
$script:tvAtalho = $false         # comando no controle (segurar L1 + R1 + Start) que abre o launcher no modo TV de qualquer lugar do Windows
$script:tvAuto = $true            # abre no modo TV quando tem controle ligado (sair do modo TV desliga isso)
try { $tvLido = Get-Content $TvFile -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json; if ($null -ne $tvLido.auto) { $script:tvAuto = [bool]$tvLido.auto }; if ($null -ne $tvLido.atalho) { $script:tvAtalho = [bool]$tvLido.atalho } } catch {}
function Save-Tv { try { @{ auto = $script:tvAuto; atalho = $script:tvAtalho } | ConvertTo-Json | Set-Content $TvFile -Encoding UTF8 } catch {} }

# ---------- Telas ----------
[xml]$xamlTv = @'
<Grid xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
  <Grid.Resources>
    <LinearGradientBrush x:Key="Destaque" StartPoint="0,0" EndPoint="1,1">
      <GradientStop Color="#FF2E88" Offset="0"/><GradientStop Color="#FF9F43" Offset="1"/>
    </LinearGradientBrush>
    <Style x:Key="Bloco" TargetType="Button">
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="Margin" Value="8"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Border x:Name="b" Background="#D8160C26" BorderBrush="#30FFFFFF" BorderThickness="1" CornerRadius="16" Padding="15,12">
            <ContentPresenter VerticalAlignment="Center"/>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#E8301848"/></Trigger>
            <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.4"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
    <Style x:Key="Grande" TargetType="Button">
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Border x:Name="b" Background="{StaticResource Destaque}" CornerRadius="20"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
          <ControlTemplate.Triggers><Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Background" Value="#40FFFFFF"/></Trigger></ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
  </Grid.Resources>

  <Grid x:Name="TvInicio" Background="#400E0718" Visibility="Collapsed">
    <Grid Margin="56,34,56,24">
      <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
      <DockPanel Grid.Row="0">
        <TextBlock x:Name="TvHora" DockPanel.Dock="Right" FontSize="34" FontWeight="SemiBold"/>
        <TextBlock x:Name="TvPad" DockPanel.Dock="Right" FontSize="18" Foreground="#E0D6EE" VerticalAlignment="Center" Margin="0,4,28,0"/>
        <TextBlock Text="DGTA LAUNCHER" FontSize="20" FontWeight="Bold" VerticalAlignment="Center"/>
      </DockPanel>
      <StackPanel Grid.Row="1" VerticalAlignment="Center" HorizontalAlignment="Left">
        <TextBlock Text="Grand Theft Auto VI" FontSize="64" FontWeight="Black"/>
        <TextBlock x:Name="TvSub" FontSize="21" Foreground="#E0D6EE" Margin="2,2,0,0" MaxWidth="1050" TextTrimming="CharacterEllipsis"/>
        <TextBlock x:Name="TvTempo" FontSize="18" Foreground="#B9A8D0" Margin="2,4,0,0"/>
        <Button x:Name="TvJogar" Style="{StaticResource Grande}" Width="380" Height="112" HorizontalAlignment="Left" Margin="0,24,0,0">
          <StackPanel>
            <TextBlock x:Name="TvJogarTxt" Text="JOGAR" FontSize="42" FontWeight="Black" HorizontalAlignment="Center"/>
            <TextBlock x:Name="TvJogarSub" FontSize="17" HorizontalAlignment="Center"/>
          </StackPanel>
        </Button>
        <TextBlock x:Name="TvAviso" FontSize="18" Foreground="#FFB86B" Margin="2,16,0,0" MaxWidth="1150" TextWrapping="Wrap" MaxHeight="76" HorizontalAlignment="Left"/>
      </StackPanel>
      <UniformGrid x:Name="TvBlocos" Grid.Row="2" Columns="7" Margin="-8,0"/>
      <TextBlock x:Name="TvDicas" Grid.Row="3" FontSize="17" Foreground="#B9A8D0" Margin="2,16,0,0"/>
    </Grid>
  </Grid>

  <Grid x:Name="PainelVolume" Background="#DD000000" Visibility="Collapsed">
    <Border Background="#F2160C26" BorderBrush="#30FFFFFF" BorderThickness="1" CornerRadius="18" Width="620" VerticalAlignment="Center" Padding="34,28">
      <StackPanel>
        <DockPanel>
          <TextBlock x:Name="VoTxt" DockPanel.Dock="Right" FontSize="32" FontWeight="Bold" Foreground="#FF9F43"/>
          <TextBlock Text="Volume" FontSize="32" FontWeight="Bold"/>
        </DockPanel>
        <TextBlock x:Name="VoAviso" FontSize="18" Foreground="#B9A8D0" Margin="0,4,0,18" Text="Esquerda e direita mudam o volume."/>
        <Border x:Name="VoFundo" Height="26" CornerRadius="13" Background="#30FFFFFF" Margin="0,0,0,22">
          <Border x:Name="VoBarra" HorizontalAlignment="Left" CornerRadius="13" Background="{StaticResource Destaque}"/>
        </Border>
        <Button x:Name="VoMudo" Style="{StaticResource Bloco}" Margin="0,5"><TextBlock x:Name="VoMudoTxt" FontSize="23" FontWeight="SemiBold"/></Button>
        <Button x:Name="VoFechar" Style="{StaticResource Bloco}" Margin="0,5,0,0"><TextBlock Text="Fechar" FontSize="23" FontWeight="SemiBold"/></Button>
      </StackPanel>
    </Border>
  </Grid>

  <Grid x:Name="PainelEnergia" Background="#DD000000" Visibility="Collapsed">
    <Border Background="#F2160C26" BorderBrush="#30FFFFFF" BorderThickness="1" CornerRadius="18" Width="560" VerticalAlignment="Center" Padding="34,28">
      <StackPanel>
        <TextBlock Text="Desligar o PC" FontSize="32" FontWeight="Bold"/>
        <TextBlock x:Name="EnAviso" FontSize="18" Foreground="#B9A8D0" Margin="0,4,0,16" TextWrapping="Wrap"/>
        <Button x:Name="EnDesligar" Style="{StaticResource Bloco}" Margin="0,5"><TextBlock Text="Desligar" FontSize="23" FontWeight="SemiBold"/></Button>
        <Button x:Name="EnReiniciar" Style="{StaticResource Bloco}" Margin="0,5"><TextBlock Text="Reiniciar" FontSize="23" FontWeight="SemiBold"/></Button>
        <Button x:Name="EnSuspender" Style="{StaticResource Bloco}" Margin="0,5"><TextBlock Text="Suspender" FontSize="23" FontWeight="SemiBold"/></Button>
        <Button x:Name="EnCancelar" Style="{StaticResource Bloco}" Margin="0,18,0,0"><TextBlock Text="Cancelar" FontSize="23" FontWeight="SemiBold"/></Button>
      </StackPanel>
    </Border>
  </Grid>
</Grid>
'@
$tvTudo = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xamlTv))
$tv = @{}
foreach ($n in 'TvInicio', 'TvHora', 'TvPad', 'TvSub', 'TvTempo', 'TvJogar', 'TvJogarTxt', 'TvJogarSub', 'TvAviso', 'TvBlocos', 'TvDicas', 'PainelVolume', 'VoTxt', 'VoAviso', 'VoFundo', 'VoBarra', 'VoMudo', 'VoMudoTxt', 'VoFechar', 'PainelEnergia', 'EnAviso', 'EnDesligar', 'EnReiniciar', 'EnSuspender', 'EnCancelar') { $tv[$n] = $tvTudo.FindName($n) }
$tvEstilo = $tvTudo.FindResource('Bloco')
# cada tela entra na camada certa: o inicio logo acima da tela normal (embaixo dos paineis), a energia por cima de tudo
foreach ($n in 'TvInicio', 'PainelVolume', 'PainelEnergia') { $tvTudo.Children.Remove($tv[$n]) }
$tvNormal = $ui.Cabecalho.Parent                       # a tela normal do launcher
$ui.Raiz.Children.Insert($ui.Raiz.Children.IndexOf($tvNormal) + 1, $tv.TvInicio)
[void]$ui.Raiz.Children.Add($tv.PainelVolume); [void]$ui.Raiz.Children.Add($tv.PainelEnergia)
$tvCamada = New-Object Windows.Controls.Canvas; $tvCamada.IsHitTestVisible = $false
$tvFoco = New-Object Windows.Controls.Border
$tvFoco.BorderBrush = New-Brush '#FFFFFF'; $tvFoco.BorderThickness = 3; $tvFoco.CornerRadius = 16; $tvFoco.Visibility = 'Collapsed'
$tvBrilho = New-Object Windows.Media.Effects.DropShadowEffect
$tvBrilho.Color = [Windows.Media.ColorConverter]::ConvertFromString('#FF2E88'); $tvBrilho.BlurRadius = 22; $tvBrilho.ShadowDepth = 0; $tvBrilho.Opacity = 1
$tvFoco.Effect = $tvBrilho
[void]$tvCamada.Children.Add($tvFoco); [void]$ui.Raiz.Children.Add($tvCamada)

$script:tvAtivo = $false; $script:tvAlvo = $null; $script:tvRaiz = $null; $script:tvArea = $null; $script:tvPadAntes = $null
$script:tvMexeu = $false          # so mostra o destaque depois de usar o controle

# ---------- JoyXoff ----------
function Get-JoyExe {
    $p = Get-Process Joyxoff -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($p -and $p.Path) { return $p.Path }
    foreach ($c in "${env:ProgramFiles(x86)}\Joyxoff\Joyxoff.exe", "$env:ProgramFiles\Joyxoff\Joyxoff.exe") { if (Test-Path $c) { return $c } }
    return ''
}
$JoyExe = Get-JoyExe
$script:tvJoy = [bool](Get-Process Joyxoff -ErrorAction SilentlyContinue)
function Switch-Joy {
    if (-not $JoyExe) { return }
    try {
        $ps = @(Get-Process Joyxoff -ErrorAction SilentlyContinue)
        if ($ps.Count) {
            $ps | Stop-Process -Force; $script:tvJoy = $false
            Remove-Item $JoyMarca -Force -ErrorAction SilentlyContinue      # desligado de proposito: nao reabre sozinho
        } else {
            Start-Process $JoyExe -WorkingDirectory (Split-Path $JoyExe) -WindowStyle Minimized; $script:tvJoy = $true
            $script:tvVoltar = (Get-Date).AddMilliseconds(1500)             # ele pode pular na frente: o launcher volta
        }
    } catch { Show-Aviso ('Não deu para mexer no JoyXoff: ' + $_.Exception.Message) }
    Update-Tv
}

# ---------- Blocos da tela inicial ----------
$tvBl = @{}
function Add-Bloco([string]$id, [int]$icone, [string]$titulo, [scriptblock]$acao) {
    $b = New-Object Windows.Controls.Button; $b.Style = $tvEstilo; $b.Height = 118
    $p = New-Object Windows.Controls.StackPanel
    $i = New-Object Windows.Controls.TextBlock; $i.Text = [string][char]$icone; $i.FontFamily = 'Segoe MDL2 Assets'; $i.FontSize = 25; $i.Foreground = New-Brush '#FF9F43'
    $t = New-Object Windows.Controls.TextBlock; $t.Text = $titulo; $t.FontSize = 18; $t.FontWeight = 'Bold'; $t.Margin = '0,8,0,0'; $t.TextTrimming = 'CharacterEllipsis'
    $s = New-Object Windows.Controls.TextBlock; $s.FontSize = 15.5; $s.Foreground = New-Brush '#B9A8D0'; $s.TextTrimming = 'CharacterEllipsis'
    foreach ($x in $i, $t, $s) { [void]$p.Children.Add($x) }
    $b.Content = $p; $b.Add_Click($acao)
    [void]$tv.TvBlocos.Children.Add($b)
    $tvBl[$id] = @{ btn = $b; sub = $s; icone = $i }
}
function Step-Pilula($lista) {       # marca a proxima opcao (volta para a primeira no fim)
    $l = @($lista | Where-Object { $_.IsEnabled -and $_.Visibility -eq 'Visible' }); if (-not $l.Count) { return }
    $at = 0; for ($i = 0; $i -lt $l.Count; $i++) { if ($l[$i].IsChecked) { $at = $i + 1 } }
    $l[$at % $l.Count].IsChecked = $true
}
Add-Bloco 'motor' 0xE7FC 'Motor' { $ms = @($ui.MotorVodka, $ui.MotorDarling, $ui.MotorDgelo | Where-Object { $_.Visibility -eq 'Visible' -and $_.IsEnabled }); if ($ms.Count -gt 1) { $i = 0; for ($k = 0; $k -lt $ms.Count; $k++) { if ($ms[$k].IsChecked) { $i = $k } }; $ms[($i + 1) % $ms.Count].IsChecked = $true } }
Add-Bloco 'perfil' 0xE990 'Perfil' { Step-Pilula $ui.PainelPerfil.Children; Update-Tv }
Add-Bloco 'modo' 0xE945 'Modo de jogo' { Step-Pilula @($ui.Modo1, $ui.Modo2, $ui.Modo3); Update-Tv }
Add-Bloco 'graficos' 0xE7F4 'Gráficos' { Show-Graficos }
Add-Bloco 'controles' 0xE7FC 'Controles' { Show-Controles }
Add-Bloco 'saves' 0xE74E 'Saves' { Show-Saves }
Add-Bloco 'mods' 0xEA86 'Mods' { if ($btnMods) { [DGTA.Nav]::Clicar($btnMods) } }
Add-Bloco 'atualizar' 0xE895 'Atualizações' { Show-Atualizar }
Add-Bloco 'joy' 0xE962 'JoyXoff' { Switch-Joy }
Add-Bloco 'bluetooth' 0xE702 'Bluetooth' { Show-Bluetooth }
Add-Bloco 'volume' 0xE767 'Volume' { Show-Volume }
Add-Bloco 'janela' 0xE73F 'Sair do modo TV' { Set-ModoTv $false }
Add-Bloco 'fechar' 0xE711 'Fechar launcher' { $janela.Close() }
Add-Bloco 'energia' 0xE7E8 'Desligar o PC' { Show-Energia }
$tvBl.graficos.sub.Text = 'Qualidade e FPS'; $tvBl.controles.sub.Text = 'Atalhos e teclas'; $tvBl.janela.sub.Text = 'Voltar para a janela'
$tvBl.fechar.sub.Text = 'Ir para o Windows'; $tvBl.energia.sub.Text = 'Reiniciar, suspender'; $tvBl.mods.sub.Text = 'Cópia com mods'; $tvBl.bluetooth.sub.Text = 'Fones, controles'
if (-not $btnMods) { $tvBl.mods.btn.IsEnabled = $false }
if (-not $JoyExe) { $tvBl.joy.btn.IsEnabled = $false; $tvBl.joy.sub.Text = 'Não instalado' }
$tv.TvJogar.Add_Click({ if ($ui.BtnJogar.IsEnabled) { [DGTA.Nav]::Clicar($ui.BtnJogar) } })

try { . (Join-Path $Raiz 'bluetooth.ps1') } catch { $btPainel = $null; $btAcao = $null; $btUi = @{}; $tvBl.bluetooth.btn.IsEnabled = $false }
function Set-TvTexto($el, [string]$t) { if ($el.Text -ne $t) { $el.Text = $t } }
function Update-Tv {
    Set-TvTexto $tv.TvHora (Get-Date).ToString('HH:mm')
    Set-TvTexto $tv.TvPad $(if ([DGTA.Pad]::Conectado) { 'Controle conectado' } else { 'Ligue o controle' })
    Set-TvTexto $tv.TvSub ((Get-NomeMotor) + $(if ($ui.TxtSaveMissao.Text) { '  ·  ' + $ui.TxtSaveMissao.Text } else { '' }))
    Set-TvTexto $tv.TvTempo ('Tempo de jogo: ' + $ui.TxtTotal.Text)
    Set-TvTexto $tv.TvJogarTxt $ui.TxtJogar.Text
    Set-TvTexto $tv.TvJogarSub $ui.TxtJogarSub.Text
    $tv.TvJogar.IsEnabled = $ui.BtnJogar.IsEnabled
    Set-TvTexto $tv.TvAviso $(if ($ui.Aviso.Visibility -eq 'Visible') { $ui.TxtAviso.Text } else { '' })
    Set-TvTexto $tvBl.motor.sub (Get-NomeDoMotor $Motor)
    $tvBl.motor.btn.IsEnabled = ($Motor -eq 'vodka') -or $ui.MotorVodka.IsEnabled
    Set-TvTexto $tvBl.perfil.sub ([string]$Perfis[$cfg.perfil])
    Set-TvTexto $tvBl.modo.sub ([string](@{ 1 = 'Normal'; 2 = 'Fechar tudo'; 3 = 'Tudo, menos overlay' })[[int]$cfg.modo])
    Set-TvTexto $tvBl.saves.sub $ui.TxtSaveMotor.Text
    Set-TvTexto $tvBl.atualizar.sub $(if ($ui.PontoAtualizar.Visibility -eq 'Visible') { 'Tem versão nova' } else { 'Procurar' })
    if ($JoyExe) {
        Set-TvTexto $tvBl.joy.sub $(if ($script:tvJoy) { 'Ligado' } else { 'Desligado' })
        $tvBl.joy.sub.Foreground = New-Brush $(if ($script:tvJoy) { '#3DDC84' } else { '#B9A8D0' })
    }
    Set-TvTexto $tv.TvDicas ('A  Selecionar      B  Voltar      Menu  Ir para o Jogar' + $(if ($JoyExe) { '      View  Ligar/desligar o JoyXoff' } else { '' }))
}

# ---------- Entrar e sair do modo TV ----------
function Set-ModoTv([bool]$ligar, [switch]$SemSalvar) {
    $script:tvAtivo = $ligar
    $script:tvAlvo = $null
    if ($ligar) {
        Update-Tv
        $tvNormal.Visibility = 'Hidden'; $tv.TvInicio.Visibility = 'Visible'
        if (-not $Captura) {
            $janela.BorderThickness = 0; $janela.WindowState = 'Maximized'      # sem borda e maximizada: cobre a barra de tarefas
            $janela.Cursor = [Windows.Input.Cursors]::None; $janela.ForceCursor = $true
        }
    } else {
        $tv.TvInicio.Visibility = 'Collapsed'; $tvNormal.Visibility = 'Visible'
        $janela.ForceCursor = $false; $janela.Cursor = $null
        $janela.BorderThickness = 1; Set-Janelona ([bool]$cfg.janelona)
    }
    if (-not $SemSalvar) { $script:tvAuto = $ligar; Save-Tv }
}
$btnTv = New-Object Windows.Controls.Button
$btnTv.Style = $janela.FindResource('Link'); $btnTv.Content = 'Modo TV'; $btnTv.ToolTip = 'Tela cheia, tudo pelo controle (no controle: botão Menu)'
$btnTv.Add_Click({ Set-ModoTv $true })
$tvBarra = $ui.BtnMin.Parent
$tvBarra.Children.Insert($tvBarra.Children.IndexOf($ui.BtnMin), $btnTv)

# ---------- Comando no controle para abrir o modo TV (tv-atalho.exe, em segundo plano) ----------
$TvExe = Join-Path $DadosRaiz 'tv-atalho.exe'
$TvLnk = Join-Path ([Environment]::GetFolderPath('Startup')) 'DGTA Modo TV.lnk'     # abre junto com o Windows
function Stop-TvAtalho { Get-Process tv-atalho -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $TvExe } | ForEach-Object { $_.Kill(); [void]$_.WaitForExit(2000) } }
function Update-TvAtalho {
    if ($Captura) { return }
    if (-not $script:tvAtalho) { Stop-TvAtalho; Remove-Item $TvLnk -Force -ErrorAction SilentlyContinue; return }
    $src = Join-Path $Raiz 'tv-atalho.cs'
    $marca = "$TvExe.txt"                              # de qual versao do .cs ele foi compilado
    $hash = (Get-FileHash $src).Hash
    if (-not (Test-Path $TvExe) -or -not (Test-Path $marca) -or (Get-Content $marca -TotalCount 1) -ne $hash) {
        Stop-TvAtalho
        Remove-Item $TvExe -Force -ErrorAction SilentlyContinue
        Add-Type -TypeDefinition (Get-Content $src -Raw -Encoding UTF8) -Language CSharp -OutputAssembly $TvExe -OutputType WindowsApplication
        Set-Content $marca $hash
    }
    $vbs = Join-Path $Raiz 'Abrir-Launcher.vbs'
    $l = (New-Object -ComObject WScript.Shell).CreateShortcut($TvLnk)
    if ($l.TargetPath -ne $TvExe -or $l.Arguments -ne "`"$vbs`"") {
        $l.TargetPath = $TvExe; $l.Arguments = "`"$vbs`""; $l.WorkingDirectory = $Raiz; $l.Description = 'Segurar L1 + R1 + Start no controle abre o DGTA Launcher'; $l.Save()
    }
    if (-not (Get-Process tv-atalho -ErrorAction SilentlyContinue)) { Start-Process $TvExe -ArgumentList "`"$vbs`"" -WorkingDirectory $Raiz }
}
$chkTv = New-Object Windows.Controls.CheckBox
$chkTv.Style = $janela.FindResource('Chave'); $chkTv.Margin = '0,12,0,0'; $chkTv.HorizontalAlignment = 'Left'
$chkTv.Content = 'Abrir pelo controle (segurar L1 + R1 + Start)'
$chkTv.ToolTip = 'De qualquer lugar do Windows, com o launcher fechado ou não. Dentro do jogo, segurar por 2 segundos fecha o jogo e volta para cá. Deixa um programa leve em segundo plano, que abre junto com o Windows.'
$chkTv.IsChecked = $script:tvAtalho
$chkTv.Add_Click({
    $script:tvAtalho = [bool]$chkTv.IsChecked; Save-Tv
    try { Update-TvAtalho } catch { Show-Aviso ('Não deu para mudar o comando do controle: ' + $_.Exception.Message) }
})
$tvLinha = $ui.ChkJoy.Parent
[void]$tvLinha.Parent.Children.Add($chkTv)

# ---------- Volume ----------
function Update-Volume {
    $n = [DGTA.Volume]::Nivel(); $m = [DGTA.Volume]::Mudo()
    $t = $(if ($n -lt 0) { 'Sem som' } elseif ($m) { 'Mudo' } else { "$n%" })
    Set-TvTexto $tvBl.volume.sub $t; Set-TvTexto $tv.VoTxt $t
    Set-TvTexto $tv.VoMudoTxt $(if ($m) { 'Ligar o som' } else { 'Silenciar' })
    $w = $tv.VoFundo.ActualWidth * [math]::Max(0, $n) / 100
    $tv.VoBarra.Width = $(if ($w -gt 0) { [math]::Max(26, $w) } else { 0 }); $tv.VoBarra.Opacity = $(if ($m) { 0.35 } else { 1 })
}
function Show-Volume { $tv.PainelVolume.Visibility = 'Visible'; $tv.PainelVolume.UpdateLayout(); Update-Volume }
function Step-Volume([int]$d) {
    $n = [DGTA.Volume]::Nivel(); if ($n -lt 0) { return }
    if ($d -gt 0 -and [DGTA.Volume]::Mudo()) { [DGTA.Volume]::Silenciar($false) }
    [DGTA.Volume]::Mudar($n + $d); Update-Volume
}
$tv.VoMudo.Add_Click({ [DGTA.Volume]::Silenciar(-not [DGTA.Volume]::Mudo()); Update-Volume })
$tv.VoFechar.Add_Click({ $tv.PainelVolume.Visibility = 'Collapsed' })
# no mouse: clicar ou arrastar na barra
$tvArrasta = { param($s, $e) if ($e.LeftButton -eq 'Pressed' -and $s.ActualWidth -gt 0) { [DGTA.Volume]::Mudar([int](100 * $e.GetPosition($s).X / $s.ActualWidth)); Update-Volume } }
$tv.VoFundo.Add_MouseLeftButtonDown($tvArrasta); $tv.VoFundo.Add_MouseMove($tvArrasta)

# ---------- Desligar o PC ----------
function Show-Energia {
    $tv.EnAviso.Text = $(if (Get-Process larp -ErrorAction SilentlyContinue) { 'O jogo está aberto: o que não foi salvo se perde.' } else { 'O que você quer fazer?' })
    $tv.PainelEnergia.Visibility = 'Visible'
}
function Hide-Energia { $tv.PainelEnergia.Visibility = 'Collapsed' }
function Invoke-Energia([string]$o) {
    if ($Captura) { return }
    Hide-Energia
    try {
        # /t 0 sem /f: o Windows avisa se algum programa tiver coisa sem salvar, em vez de fechar na marra
        switch ($o) {
            'desligar' { Start-Process shutdown.exe '/s /t 0' -WindowStyle Hidden }
            'reiniciar' { Start-Process shutdown.exe '/r /t 0' -WindowStyle Hidden }
            'suspender' { Add-Type -AssemblyName System.Windows.Forms; [void][Windows.Forms.Application]::SetSuspendState('Suspend', $false, $false) }
        }
    } catch { Show-Aviso ('Não deu certo: ' + $_.Exception.Message) }
}
$tv.EnDesligar.Add_Click({ Invoke-Energia 'desligar' })
$tv.EnReiniciar.Add_Click({ Invoke-Energia 'reiniciar' })
$tv.EnSuspender.Add_Click({ Invoke-Energia 'suspender' })
$tv.EnCancelar.Add_Click({ Hide-Energia })

# ---------- Navegacao ----------
# De cima para baixo: o painel aberto mais acima e quem recebe o controle. Cada um com o botao que o fecha.
function Get-TvPaineis {
    @(
        , @($tv.PainelEnergia, $tv.EnCancelar); , @($tv.PainelVolume, $tv.VoFechar); , @($btAcao, $btUi.B3); , @($btPainel, $btUi.X)
        , @($painelMods, $(if ($painelMods) { $painelMods.FindName('Fechar') }))
        , @($ui.PainelDiag, $ui.BtnDiagX); , @($ui.PainelSaves, $ui.BtnSavesX); , @($ui.PainelAtualizar, $ui.BtnAtualizarX)
        , @($ui.PainelGraficos, $ui.BtnGraficosX); , @($ui.PainelControles, $ui.BtnControlesX); , @($ui.Previa, $ui.BtnPreviaX)
    )
}
$tvPaineis = @(Get-TvPaineis | Where-Object { $_[0] })
function Get-TvAberto { foreach ($p in $tvPaineis) { if ($p[0].Visibility -eq 'Visible') { return , $p } }; return $null }
function Get-TvRaiz {
    if ($ui.Overlay.Visibility -eq 'Visible') { return $null }
    $p = Get-TvAberto; if ($p) { return $p[0] }
    if ($script:tvAtivo) { return $tv.TvInicio }
    return $tvNormal
}
# Confere se o item escolhido ainda vale; se sumiu (lista refeita, outra tela), pega um bom substituto.
function Sync-TvAlvo {
    $r = Get-TvRaiz
    if (-not $r) { $script:tvAlvo = $null; $script:tvRaiz = $null; return }
    $a = $script:tvAlvo
    if ($a -and $script:tvRaiz -eq $r -and $a.IsVisible -and $a.IsEnabled -and $r.IsAncestorOf($a)) { return }
    $mesma = ($script:tvRaiz -eq $r)
    $script:tvRaiz = $r; $script:tvAlvo = $null
    if ($mesma -and $script:tvArea) { $script:tvAlvo = [DGTA.Nav]::MaisPerto($r, $ui.Raiz, $script:tvArea) }
    elseif ($r -eq $tv.TvInicio -and $script:tvUltimo -and $script:tvUltimo.IsEnabled) { $script:tvAlvo = $script:tvUltimo }   # fechou um painel: volta ao bloco que o abriu
    elseif ($r -eq $btPainel -and $script:btUltimo -and $script:btUltimo.IsVisible) { $script:tvAlvo = $script:btUltimo; $script:btUltimo = $null }
    elseif ($r -eq $tv.PainelEnergia) { $script:tvAlvo = $tv.EnCancelar }
    elseif ($r -eq $tv.TvInicio -and $tv.TvJogar.IsEnabled) { $script:tvAlvo = $tv.TvJogar }
    elseif ($r -eq $tvNormal -and $ui.BtnJogar.IsEnabled) { $script:tvAlvo = $ui.BtnJogar }
    if (-not $script:tvAlvo) {
        $p = Get-TvAberto; $x = $(if ($p) { $p[1] })
        $l = [DGTA.Nav]::Alvos($r)
        $script:tvAlvo = $l | Where-Object { $_ -ne $x } | Select-Object -First 1
        if (-not $script:tvAlvo) { $script:tvAlvo = $l | Select-Object -First 1 }
    }
}
function Update-TvFoco {
    if (-not $script:tvMexeu -or -not $script:tvAlvo -or -not $script:tvAlvo.IsVisible) { $tvFoco.Visibility = 'Collapsed'; return }
    try {
        $q = [DGTA.Nav]::Area($script:tvAlvo, $ui.Raiz); $script:tvArea = $q
        $tvFoco.Width = $q.Width + 8; $tvFoco.Height = $q.Height + 8
        [Windows.Controls.Canvas]::SetLeft($tvFoco, $q.Left - 4); [Windows.Controls.Canvas]::SetTop($tvFoco, $q.Top - 4)
        $tvFoco.CornerRadius = [math]::Min(20, ($q.Height + 8) / 2)
        $tvFoco.Visibility = 'Visible'
    } catch { $tvFoco.Visibility = 'Collapsed' }
}
# Janela do Windows na frente (mensagem, escolher pasta) ou menu aberto: o controle vira setas / Enter / Esc.
function Send-TvTeclas([string]$a, [bool]$caixa) {
    $vk = @{ cima = 0x26; baixo = 0x28; esquerda = 0x25; direita = 0x27; A = 0x0D; B = 0x1B }[$a]
    if (-not $vk) { return }
    if ($caixa -and $a -eq 'cima') { $vk = 0x25 } elseif ($caixa -and $a -eq 'baixo') { $vk = 0x27 }
    $antes = [DGTA.Pad]::JanelaDaFrente()
    [DGTA.Pad]::Tecla($vk)
    # mensagem Sim/Nao nao aceita Esc: responde "Nao"
    if ($a -eq 'B' -and $caixa) { Start-Sleep -Milliseconds 80; if ([DGTA.Pad]::JanelaDaFrente() -eq $antes) { [DGTA.Pad]::Tecla(0x4E) } }
}
function Invoke-TvAcao([string]$a) {
    $script:tvMexeu = $true
    if ($script:capturando) { if ($a -eq 'B') { Stop-Captura }; return }      # esperando uma tecla do teclado
    $f = [Windows.Input.Keyboard]::FocusedElement
    if ($f -is [Windows.Controls.ContextMenu] -or $f -is [Windows.Controls.MenuItem]) { Send-TvTeclas $a $false; return }
    switch ($a) {
        'VIEW' { Switch-Joy; return }
        'MENU' {
            if (-not $script:tvAtivo) { Set-ModoTv $true }
            elseif (-not (Get-TvAberto) -and $tv.TvJogar.IsEnabled) { $script:tvAlvo = $tv.TvJogar; $script:tvRaiz = $tv.TvInicio }
            return
        }
        'B' { $p = Get-TvAberto; if ($p -and $p[1]) { [DGTA.Nav]::Clicar($p[1]) }; return }
    }
    Sync-TvAlvo
    if (-not $script:tvAlvo) { return }
    if ($a -eq 'A') { if ($script:tvRaiz -eq $tv.TvInicio) { $script:tvUltimo = $script:tvAlvo }; [DGTA.Nav]::Clicar($script:tvAlvo); return }
    if ($script:tvRaiz -eq $tv.PainelVolume -and $a -in 'esquerda', 'direita') { Step-Volume $(if ($a -eq 'direita') { 5 } else { -5 }); return }
    if ($a -in 'cima', 'baixo', 'esquerda', 'direita') {
        $n = [DGTA.Nav]::Proximo($script:tvRaiz, $ui.Raiz, $script:tvAlvo, $a)
        if ($n) { $script:tvAlvo = $n; if ($script:tvRaiz -eq $tv.TvInicio) { $script:tvUltimo = $n } else { $n.BringIntoView() } }
    }
}
function Show-TvNaFrente { if ($janela.WindowState -eq 'Minimized') { return }; [void]$janela.Activate(); [DGTA.Pad]::TrazerParaFrente((New-Object Windows.Interop.WindowInteropHelper $janela).Handle) }

$script:tvVoltar = $null; $script:tvLento = [datetime]::MinValue
$tvTimer = New-Object Windows.Threading.DispatcherTimer ([Windows.Threading.DispatcherPriority]::Input)
$tvTimer.Interval = [TimeSpan]::FromMilliseconds(30)
$tvTimer.Add_Tick({
    try {
        $acoes = [DGTA.Pad]::Ler()
        $frente = [DGTA.Pad]::Frente($script:tvHwnd)
        if ($script:introProc) {                       # abertura tocando: o botao e para pular ela, nao para o launcher
            if (Test-Intro) { $acoes = @() } else { $script:introProc = $null; Show-TvNaFrente }
        }
        foreach ($a in $acoes) {
            if ($frente -eq 2) { Send-TvTeclas $a $true }
            elseif ($frente -eq 1) {
                # fora do relogio: se abrir uma mensagem, o controle continua funcionando nela
                $script:tvFila.Enqueue($a)
                [void]$janela.Dispatcher.BeginInvoke([Action] { try { if ($script:tvFila.Count) { Invoke-TvAcao $script:tvFila.Dequeue() } } catch { try { Show-Aviso $_.Exception.Message } catch {} } })
            }
        }
        if ($frente -eq 1 -and [DGTA.Pad]::RolarY -ne 0 -and $script:tvAlvo -and $script:tvRaiz) {
            $sv = [DGTA.Nav]::Rolagem($script:tvAlvo, $script:tvRaiz)
            if ($sv) { $sv.ScrollToVerticalOffset($sv.VerticalOffset - 18 * [DGTA.Pad]::RolarY) }
        }
        if ($script:tvMexeu) { Sync-TvAlvo }
        Update-TvFoco
        if ($tvPedido.WaitOne(0)) {                    # atalho do modo TV com o launcher ja aberto
            $script:tvMexeu = $true
            if ($janela.WindowState -eq 'Minimized') { $janela.WindowState = 'Normal' }
            if (-not $script:tvAtivo) { Set-ModoTv $true -SemSalvar } else { $janela.WindowState = 'Maximized' }
            Show-TvNaFrente
        }
        $ag = Get-Date
        if ($script:tvVoltar -and $ag -ge $script:tvVoltar) { $script:tvVoltar = $null; if ($script:tvAtivo) { Show-TvNaFrente } }
        if ($ag -ge $script:tvLento) {
            $script:tvLento = $ag.AddSeconds(1)
            $script:tvJoy = [bool](Get-Process Joyxoff -ErrorAction SilentlyContinue)
            # jogo fechado pelo controle: o launcher abre antes de o vigia gravar a partida; atualiza o historico quando ela chegar
            $w = [IO.File]::GetLastWriteTimeUtc((Join-Path $Dados 'sessoes.jsonl')); if ($script:tvSessoes -and $w -ne $script:tvSessoes) { [void](Update-Stats) }; $script:tvSessoes = $w
            if ($script:tvAtivo) { Update-Tv; Update-Volume }
            $c = [DGTA.Pad]::Conectado
            if ($c -and $script:tvPadAntes -eq $false -and -not $script:tvAtivo -and $frente -eq 1) { Show-Aviso 'Controle conectado. Aperte Menu no controle para o modo TV.' }
            $script:tvPadAntes = $c
        }
    } catch {}
})
$script:tvFila = New-Object 'Collections.Generic.Queue[string]'
$script:tvHwnd = [IntPtr]::Zero

# Com o JoyXoff ligado, o controle tambem mexeria no mouse e no teclado: dentro do launcher, vale so o controle.
$tvIgnora = { param($s, $e) if ($script:tvJoy -and -not $script:capturando -and [DGTA.Pad]::MsDesdeUso() -lt 250) { $e.Handled = $true } }
$janela.Add_PreviewMouseDown($tvIgnora); $janela.Add_PreviewMouseUp($tvIgnora); $janela.Add_PreviewMouseWheel($tvIgnora); $janela.Add_PreviewKeyDown($tvIgnora)
# Mexeu no mouse de verdade: some o destaque (e o ponteiro volta a aparecer)
$script:tvMouse = $null
$janela.Add_PreviewMouseMove({
    param($s, $e)
    $p = $e.GetPosition($janela)
    if ($script:tvMouse -and [DGTA.Pad]::MsDesdeUso() -gt 1500 -and ([math]::Abs($p.X - $script:tvMouse.X) + [math]::Abs($p.Y - $script:tvMouse.Y)) -gt 3) {
        $script:tvMexeu = $false
        if ($script:tvAtivo) { $janela.ForceCursor = $false; $janela.Cursor = $null }
    }
    $script:tvMouse = $p
})
$tvTimer.Add_Tick({ if ($script:tvAtivo -and $script:tvMexeu -and -not $janela.ForceCursor) { $janela.Cursor = [Windows.Input.Cursors]::None; $janela.ForceCursor = $true } })

if (-not $Captura) {
    $janela.Add_ContentRendered({
        $script:tvHwnd = (New-Object Windows.Interop.WindowInteropHelper $janela).Handle
        [void][DGTA.Pad]::Ler()
        if ($ModoTv -or ($script:tvAuto -and [DGTA.Pad]::Conectado)) { $script:tvMexeu = $true; Set-ModoTv $true -SemSalvar; if (-not (Test-Intro)) { Show-TvNaFrente } }
        $tvTimer.Start()
        try { Update-TvAtalho } catch { Show-Aviso ('O comando do controle não abriu: ' + $_.Exception.Message) }
    })
    $janela.Add_Closed({ $tvTimer.Stop() })
}
