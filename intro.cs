// Abertura do DGTA Launcher (tela cheia, com som), feita com a arte que ja vem no jogo (xbs_splash.png).
// E um programa separado para aparecer na hora, enquanto o launcher ainda esta carregando por baixo.
// Compilado pelo intro.ps1 em dados\dgta-intro.exe.
//   dgta-intro.exe tocar <imagem> <som.wav> [video]     toca (com video, usa ele no lugar da montagem)
//   dgta-intro.exe som <som.wav>                        so cria a musica (feita aqui mesmo, nao e do jogo)
//   dgta-intro.exe fotos <imagem> <pasta>               teste: salva quadros da montagem
// Qualquer botao do controle, tecla ou clique pula.
using System;
using System.Collections.Generic;
using System.IO;
using System.Media;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Imaging;
using System.Windows.Shapes;
using System.Windows.Threading;

static class Intro {
    [StructLayout(LayoutKind.Sequential)]
    struct Estado { public uint Pacote; public ushort Botoes; public byte LT, RT; public short LX, LY, RX, RY; }
    [DllImport("xinput1_4.dll")] static extern uint XInputGetState(uint i, out Estado e);

    [StructLayout(LayoutKind.Sequential)] struct Ret { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] struct Monitor { public int Tam; public Ret Tela, Util; public uint Flags; }
    [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr h, uint f);
    [DllImport("user32.dll")] static extern bool GetMonitorInfo(IntPtr m, ref Monitor i);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr depois, int x, int y, int l, int a, uint f);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte scan, uint f, UIntPtr e);
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int t);

    // Cobre o monitor inteiro e fica na frente: se outra janela fica ativa, o Windows mostra a barra de tarefas por cima.
    static void Cobrir(IntPtr h) {
        Monitor m = new Monitor(); m.Tam = Marshal.SizeOf(typeof(Monitor));
        if (GetMonitorInfo(MonitorFromWindow(h, 2), ref m))
            SetWindowPos(h, new IntPtr(-1), m.Tela.L, m.Tela.T, m.Tela.R - m.Tela.L, m.Tela.B - m.Tela.T, 0x0010 | 0x0040);
        if (GetForegroundWindow() != h) {
            keybd_event(0x12, 0, 0, UIntPtr.Zero); keybd_event(0x12, 0, 2, UIntPtr.Zero);   // Alt: sem isso o Windows recusa
            SetForegroundWindow(h);
        }
    }
    static void SemBorda(IntPtr h) {                           // Windows 11: sem canto redondo e sem a linha em volta
        try { int v = 1; DwmSetWindowAttribute(h, 33, ref v, 4); v = unchecked((int)0xFFFFFFFE); DwmSetWindowAttribute(h, 34, ref v, 4); } catch { }
    }

    const double TPaineis = 3.6, TLogo = 6.6, TFim = 9.4;      // segundos (a musica usa os mesmos tempos)
    static Window jan; static SoundPlayer som; static MediaElement filme;
    static EventWaitHandle pronto; static bool saindo, comecou, acabou; static DateTime tAcabou, tInicio;
    static Grid raiz; static Rectangle preto; static BitmapImage arte; static string arqSom;

    [STAThread]
    static int Main(string[] a) {
        try {
            if (a.Length >= 2 && a[0] == "som") { Musica.Salvar(a[1]); return 0; }
            if (a.Length >= 3 && a[0] == "fotos") { Fotos(a[1], a[2]); return 0; }
            if (a.Length < 3 || a[0] != "tocar" || !File.Exists(a[1])) return 1;
            bool novo;
            using (Mutex mx = new Mutex(true, "DGTAIntro", out novo)) {
                if (!novo) return 0;
                pronto = new EventWaitHandle(false, EventResetMode.ManualReset, "DGTAIntroPronto");
                Tocar(a[1], a[2], a.Length > 3 ? a[3] : "");
            }
            return 0;
        } catch { return 2; }
    }

    static void Tocar(string img, string wav, string video) {
        arte = Carregar(img); arqSom = wav;
        raiz = new Grid { Background = Brushes.Black };
        preto = new Rectangle { Fill = Brushes.Black, Opacity = 0, IsHitTestVisible = false };
        Panel.SetZIndex(preto, 100); raiz.Children.Add(preto);
        TextBlock dica = new TextBlock { Text = "Aperte qualquer botão para pular", FontFamily = new FontFamily("Segoe UI"), FontSize = 15, Foreground = Brushes.White, Opacity = 0.45,
            HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(0, 0, 28, 20) };
        Panel.SetZIndex(dica, 90); raiz.Children.Add(dica);
        jan = new Window { WindowStyle = WindowStyle.None, ResizeMode = ResizeMode.NoResize, WindowStartupLocation = WindowStartupLocation.Manual, Left = 0, Top = 0, Width = SystemParameters.PrimaryScreenWidth, Height = SystemParameters.PrimaryScreenHeight, BorderThickness = new Thickness(0), Topmost = true, ShowInTaskbar = false,
            Background = Brushes.Black, Cursor = Cursors.None, Title = "DGTA Launcher", Content = raiz };
        IntPtr hw = IntPtr.Zero;
        jan.SourceInitialized += delegate { hw = new System.Windows.Interop.WindowInteropHelper(jan).Handle; SemBorda(hw); Cobrir(hw); };
        jan.PreviewKeyDown += delegate(object s, KeyEventArgs e) { if (e.SystemKey != Key.LeftAlt && e.Key != Key.LeftAlt) Sair(); };   // o Alt e nosso (e do launcher)
        jan.PreviewMouseDown += delegate { Sair(); };
        jan.ContentRendered += delegate {
            tInicio = DateTime.UtcNow;
            if (video != "" && File.Exists(video)) Video(video); else Montagem();
        };
        DispatcherTimer t = new DispatcherTimer(DispatcherPriority.Input) { Interval = TimeSpan.FromMilliseconds(50) };
        uint botoesAntes = 0xFFFF;                              // o que ja estava apertado ao abrir (o comando L1+R1+Start) nao conta
        t.Tick += delegate {
            if (hw != IntPtr.Zero && !saindo) Cobrir(hw);
            uint b = 0;
            for (uint i = 0; i < 4; i++) { Estado e; if (XInputGetState(i, out e) == 0) b |= e.Botoes; }
            uint novos = b & ~botoesAntes; botoesAntes = b;
            if (comecou && novos != 0 && (DateTime.UtcNow - tInicio).TotalMilliseconds > 700) { Sair(); return; }
            // acabou: some quando o launcher estiver pronto por baixo (no maximo 15 s)
            if (acabou && (pronto.WaitOne(0) || (DateTime.UtcNow - tAcabou).TotalSeconds > 15)) Sair();
        };
        t.Start();
        jan.ShowDialog();
    }

    static BitmapImage Carregar(string f) {
        BitmapImage b = new BitmapImage();
        b.BeginInit(); b.CacheOption = BitmapCacheOption.OnLoad; b.UriSource = new Uri(f); b.EndInit(); b.Freeze();
        return b;
    }
    static void Acabou() { if (!acabou) { acabou = true; tAcabou = DateTime.UtcNow; } }
    static void Sair() {
        if (saindo) return; saindo = true;
        DoubleAnimation some = new DoubleAnimation(1, TimeSpan.FromMilliseconds(350));
        some.Completed += delegate { try { if (som != null) som.Stop(); } catch { } try { if (filme != null) filme.Stop(); } catch { } jan.Close(); };
        if (filme != null) filme.BeginAnimation(MediaElement.VolumeProperty, new DoubleAnimation(0, TimeSpan.FromMilliseconds(350)));
        preto.BeginAnimation(UIElement.OpacityProperty, some);
    }

    // ---------- Video do usuario ----------
    static void Video(string f) {
        bool abriu = false, desistiu = false;
        filme = new MediaElement { LoadedBehavior = MediaState.Manual, UnloadedBehavior = MediaState.Manual, Stretch = Stretch.Uniform, Volume = 0.9, Source = new Uri(f) };
        Action falhou = delegate { if (desistiu || saindo) return; desistiu = true; try { filme.Stop(); } catch { } raiz.Children.Remove(filme); filme = null; Montagem(); };
        filme.MediaOpened += delegate { abriu = true; comecou = true; };
        filme.MediaEnded += delegate { Acabou(); };
        filme.MediaFailed += delegate { falhou(); };
        raiz.Children.Add(filme); filme.Play(); comecou = true;
        DispatcherTimer t = new DispatcherTimer { Interval = TimeSpan.FromSeconds(5) };
        t.Tick += delegate { t.Stop(); if (!abriu) falhou(); };
        t.Start();
    }

    // ---------- Montagem com a arte do jogo ----------
    static void Montagem() {
        Storyboard sb;
        raiz.Children.Add(Cena(out sb));
        try { if (File.Exists(arqSom)) { som = new SoundPlayer(arqSom); som.Load(); som.Play(); } } catch { som = null; }
        comecou = true; tInicio = DateTime.UtcNow;
        sb.Completed += delegate { Acabou(); };
        sb.Begin(raiz);
    }

    static Point P(double x, double y) { return new Point(x, y); }
    static Geometry Poli(params double[] c) {
        StreamGeometry g = new StreamGeometry();
        using (StreamGeometryContext x = g.Open()) {
            x.BeginFigure(P(c[0], c[1]), true, true);
            for (int i = 2; i < c.Length; i += 2) x.LineTo(P(c[i], c[i + 1]), true, false);
        }
        g.Freeze(); return g;
    }
    static Image Arte() { Image i = new Image { Source = arte, Width = 1920, Height = 1080, Stretch = Stretch.Fill }; RenderOptions.SetBitmapScalingMode(i, BitmapScalingMode.HighQuality); return i; }
    static void Anima(Storyboard sb, DependencyObject alvo, string prop, double de, double ate, double em, double dura, IEasingFunction f) {
        DoubleAnimation d = new DoubleAnimation(de, ate, TimeSpan.FromSeconds(dura)) { BeginTime = TimeSpan.FromSeconds(em), EasingFunction = f };
        Storyboard.SetTarget(d, alvo); Storyboard.SetTargetProperty(d, new PropertyPath(prop)); sb.Children.Add(d);
    }
    static void Aparece(Storyboard sb, UIElement u, double de, double ate) {       // visivel so entre esses tempos
        u.Opacity = 0;
        DoubleAnimationUsingKeyFrames k = new DoubleAnimationUsingKeyFrames();
        k.KeyFrames.Add(new DiscreteDoubleKeyFrame(0, KeyTime.FromTimeSpan(TimeSpan.Zero)));
        k.KeyFrames.Add(new DiscreteDoubleKeyFrame(1, KeyTime.FromTimeSpan(TimeSpan.FromSeconds(de))));
        if (ate > 0) k.KeyFrames.Add(new DiscreteDoubleKeyFrame(0, KeyTime.FromTimeSpan(TimeSpan.FromSeconds(ate))));
        Storyboard.SetTarget(k, u); Storyboard.SetTargetProperty(k, new PropertyPath("Opacity")); sb.Children.Add(k);
    }

    static FrameworkElement Cena(out Storyboard sb) {
        sb = new Storyboard();
        Color roxo = Color.FromRgb(0x1E, 0x00, 0x30);
        Canvas tela = new Canvas { Width = 1920, Height = 1080, Background = Brushes.Black, ClipToBounds = true };

        // 1) Quatro cenas em close, uma a cada duas batidas
        double[][] closes = { new double[] { 985, 62, 500, 281 }, new double[] { 398, 772, 390, 219 }, new double[] { 34, 80, 336, 189 }, new double[] { 425, 38, 510, 287 } };
        for (int n = 0; n < closes.Length; n++) {
            double[] c = closes[n]; double ini = n * 0.9, z = 1920 / c[2];
            Image im = Arte();
            TransformGroup g = new TransformGroup();
            ScaleTransform perto = new ScaleTransform(1, 1, 960, 540); TranslateTransform anda = new TranslateTransform();
            g.Children.Add(new TranslateTransform(-c[0], -c[1])); g.Children.Add(new ScaleTransform(z, z)); g.Children.Add(perto); g.Children.Add(anda);
            im.RenderTransform = g;
            Grid caixa = new Grid { Width = 1920, Height = 1080, ClipToBounds = true }; caixa.Children.Add(im);
            tela.Children.Add(caixa);
            Aparece(sb, caixa, ini, ini + 0.9);
            Anima(sb, im, "RenderTransform.Children[2].ScaleX", 1.04, 1.16, ini, 0.9, null);
            Anima(sb, im, "RenderTransform.Children[2].ScaleY", 1.04, 1.16, ini, 0.9, null);
            Anima(sb, im, "RenderTransform.Children[3].X", n % 2 == 0 ? 35 : -35, n % 2 == 0 ? -35 : 35, ini, 0.9, null);
        }
        foreach (double y in new double[] { 0, 970 }) {                           // faixas de cinema
            Rectangle f = new Rectangle { Width = 1920, Height = 110, Fill = Brushes.Black }; Canvas.SetTop(f, y); tela.Children.Add(f);
            Aparece(sb, f, 0, TPaineis);
        }

        // 2) A capa se monta: um quadro por batida
        Canvas capa = new Canvas { Width = 1920, Height = 1080, Background = new SolidColorBrush(roxo), RenderTransformOrigin = P(.5, .5), RenderTransform = new ScaleTransform(1, 1) };
        tela.Children.Add(capa); Aparece(sb, capa, TPaineis, 0);
        Geometry[] q = {
            Poli(32, 32, 373, 32, 373, 474, 32, 462), Poli(1519, 571, 1888, 585, 1888, 1048, 1519, 1048), Poli(969, 32, 1502, 32, 1502, 417, 969, 440),
            Poli(32, 480, 373, 491, 373, 1048, 32, 1048), Poli(1519, 32, 1888, 32, 1888, 566, 1519, 552), Poli(390, 622, 793, 606, 793, 1048, 390, 1048),
            Poli(1179, 451, 1502, 434, 1502, 1048, 1179, 1048), Poli(810, 740, 1162, 740, 1162, 1048, 810, 1048), Poli(390, 32, 952, 32, 952, 582, 390, 606) };
        double[][] de = { new double[] { -420, 0 }, new double[] { 420, 0 }, new double[] { 0, -480 }, new double[] { -420, 0 }, new double[] { 420, 0 }, new double[] { 0, 480 }, new double[] { 0, 660 }, new double[] { 0, 380 }, new double[] { 0, -640 } };
        for (int n = 0; n < q.Length; n++) {
            Image im = Arte(); im.Clip = q[n]; im.RenderTransform = new TranslateTransform(de[n][0], de[n][1]);
            capa.Children.Add(im);
            double ini = TPaineis + n * 0.3; IEasingFunction f = new CubicEase { EasingMode = EasingMode.EaseOut };
            Aparece(sb, im, ini, 0);
            Anima(sb, im, "RenderTransform.X", de[n][0], 0, ini, 0.28, f); Anima(sb, im, "RenderTransform.Y", de[n][1], 0, ini, 0.28, f);
        }
        // 3) O logo bate no meio
        Geometry letra = Poli(583, 334, 1243, 334, 1243, 837, 1048, 837, 1048, 742, 908, 742, 838, 845, 816, 845);
        System.Windows.Shapes.Path tampa = new System.Windows.Shapes.Path { Data = letra, Fill = new SolidColorBrush(roxo) }; capa.Children.Add(tampa);
        Image logo = Arte(); logo.Clip = letra; logo.RenderTransformOrigin = P(.475, .54); logo.RenderTransform = new ScaleTransform(1, 1); capa.Children.Add(logo);
        Aparece(sb, logo, TLogo - 0.22, 0);
        IEasingFunction entra = new CubicEase { EasingMode = EasingMode.EaseIn };
        Anima(sb, logo, "RenderTransform.ScaleX", 3.2, 1, TLogo - 0.22, 0.22, entra); Anima(sb, logo, "RenderTransform.ScaleY", 3.2, 1, TLogo - 0.22, 0.22, entra);
        Anima(sb, capa, "RenderTransform.ScaleX", 1.0, 1.07, TLogo, TFim - TLogo, null); Anima(sb, capa, "RenderTransform.ScaleY", 1.0, 1.07, TLogo, TFim - TLogo, null);

        // Clarao nas trocas de cena (forte quando o logo bate)
        foreach (double t in new double[] { 0.9, 1.8, 2.7, TPaineis, TLogo }) {
            Rectangle luz = new Rectangle { Width = 1920, Height = 1080, Fill = Brushes.White, Opacity = 0 }; tela.Children.Add(luz);
            Anima(sb, luz, "Opacity", t == TLogo ? 0.95 : 0.45, 0, t, t == TLogo ? 0.7 : 0.22, null);
        }
        return new Viewbox { Stretch = Stretch.UniformToFill, Child = tela };
    }

    static void Fotos(string img, string pasta) {
        arte = Carregar(img); raiz = new Grid { Background = Brushes.Black };
        Storyboard sb; raiz.Children.Add(Cena(out sb));
        jan = new Window { Width = 976, Height = 589, Left = -3000, WindowStartupLocation = WindowStartupLocation.Manual, ShowInTaskbar = false, ShowActivated = false, Content = raiz };
        jan.Show(); sb.Begin(raiz, true);
        foreach (double t in new double[] { 0.45, 1.3, 2.2, 3.1, 4.65, 6.3, 6.52, 8.5 }) {
            sb.Seek(raiz, TimeSpan.FromSeconds(t), TimeSeekOrigin.BeginTime); sb.Pause(raiz);
            jan.Dispatcher.Invoke(DispatcherPriority.ApplicationIdle, new Action(delegate { }));
            jan.UpdateLayout();
            RenderTargetBitmap r = new RenderTargetBitmap((int)raiz.ActualWidth, (int)raiz.ActualHeight, 96, 96, PixelFormats.Pbgra32); r.Render(raiz);
            JpegBitmapEncoder enc = new JpegBitmapEncoder(); enc.Frames.Add(BitmapFrame.Create(r));
            using (FileStream fs = File.Create(System.IO.Path.Combine(pasta, "q" + ((int)(t * 100)).ToString("000") + ".jpg"))) enc.Save(fs);
        }
        jan.Close();
    }
}

// Musica da abertura: synth anos 80 gerado por codigo, nos tempos da montagem.
static class Musica {
    const int SR = 44100; const double Dur = 10.6, Batida = 0.45;
    static readonly Random rnd = new Random(6);
    static double[] L, R;
    static double Nota(int midi) { return 440 * Math.Pow(2, (midi - 69) / 12.0); }
    static double Serra(double f, double t) { double x = f * t; return 2 * (x - Math.Floor(x + 0.5)); }

    static void Synth(double ini, double dura, int midi, double vol, double pan, double ataque, double solta, double corte0, double corte1) {
        int n = (int)((dura + solta) * SR), i0 = (int)(ini * SR); double f = Nota(midi), ax = 0, ay = 0, fase = rnd.NextDouble();
        for (int i = 0; i < n && i0 + i < L.Length; i++) {
            double t = (double)i / SR;
            double env = t < ataque ? t / ataque : (t < dura ? 1 : Math.Max(0, 1 - (t - dura) / solta));
            double s = (Serra(f, t + fase) + Serra(f * 1.006, t + fase * 2) + Serra(f * 0.994, t + fase * 3)) / 3;
            double c = corte0 + (corte1 - corte0) * Math.Min(1, t / dura), k = 1 - Math.Exp(-2 * Math.PI * c / SR);
            ax += k * (s - ax); ay += k * (ax - ay);
            L[i0 + i] += ay * env * vol * (1 - pan); R[i0 + i] += ay * env * vol * (1 + pan);
        }
    }
    static void Bumbo(double ini, double vol, double longo) {
        int i0 = (int)(ini * SR), n = (int)(longo * 3 * SR); double fase = 0;
        for (int i = 0; i < n && i0 + i < L.Length; i++) {
            double t = (double)i / SR, f = 46 + 110 * Math.Exp(-t * 28); fase += 2 * Math.PI * f / SR;
            double s = Math.Sin(fase) * Math.Exp(-t / longo) * vol; L[i0 + i] += s; R[i0 + i] += s;
        }
    }
    static void Ruido(double ini, double dura, double v0, double v1, double corte, double cai) {
        int i0 = (int)(ini * SR), n = (int)(dura * SR); double lp = 0, k = 1 - Math.Exp(-2 * Math.PI * corte / SR);
        for (int i = 0; i < n && i0 + i < L.Length; i++) {
            double t = (double)i / SR, x = rnd.NextDouble() * 2 - 1; lp += k * (x - lp);
            double s = (x - lp) * (v0 + (v1 - v0) * t / dura) * (cai > 0 ? Math.Exp(-t / cai) : 1);
            L[i0 + i] += s; R[i0 + i] += s * 0.9;
        }
    }
    static void Caixa(double ini, double vol) { Bumbo(ini, vol * 0.5, 0.06); Ruido(ini, 0.26, vol, vol * 0.6, 1400, 0.11); }
    static void Eco(double[] x, double mix) {
        double[] soma = new double[x.Length]; int[] at = { 1557, 1687, 1891, 2053, 2281 };
        foreach (int d in at) {
            double[] b = new double[d]; int p = 0; double lp = 0;
            for (int i = 0; i < x.Length; i++) { double o = b[p]; lp += 0.45 * (o - lp); b[p] = x[i] + lp * 0.83; p = (p + 1) % d; soma[i] += o; }
        }
        for (int i = 0; i < x.Length; i++) x[i] += soma[i] * mix / at.Length;
    }

    public static void Salvar(string arq) {
        L = new double[(int)(Dur * SR)]; R = new double[L.Length];
        // 0 a 3,6 s: La menor / Fa, baixo pulsando, bateria
        int[][] acorde = { new int[] { 57, 60, 64, 69 }, new int[] { 53, 57, 60, 69 } }; int[] baixo = { 33, 29 };
        for (int c = 0; c < 2; c++) {
            foreach (int nt in acorde[c]) Synth(c * 1.8, 1.7, nt, 0.13, nt % 2 == 0 ? 0.35 : -0.35, 0.04, 0.35, 700, 2400);
            for (int i = 0; i < 8; i++) Synth(c * 1.8 + i * 0.225, 0.15, baixo[c] + (i % 4 == 3 ? 12 : 0), 0.5, 0, 0.004, 0.06, 900, 260);
        }
        int[] arp = { 69, 72, 76, 81, 76, 72, 69, 76 };
        for (int i = 0; i < 16; i++) Synth(i * 0.225, 0.1, arp[i % 8] - (i >= 8 && i % 3 == 1 ? 1 : 0) * 0, 0.14, i % 2 == 0 ? 0.6 : -0.6, 0.003, 0.14, 3200, 1500);
        for (int b = 0; b < 8; b++) { Bumbo(b * Batida, b % 2 == 0 ? 0.85 : 0.55, 0.13); if (b % 2 == 1) Caixa(b * Batida, 0.42); }
        // 3,6 a 6,4 s: Sol subindo, um toque por quadro, ruido crescendo
        foreach (int nt in new int[] { 55, 59, 62, 67 }) Synth(3.6, 2.75, nt, 0.11, nt % 2 == 0 ? 0.35 : -0.35, 0.05, 0.1, 500, 4200);
        for (int n = 0; n < 9; n++) { double t = 3.6 + n * 0.3; Bumbo(t, 0.5 + n * 0.035, 0.1); Caixa(t, 0.16 + n * 0.03); Synth(t, 0.12, 67 + new int[] { 0, 2, 4, 7, 9, 11, 12, 14, 16 }[n], 0.2, n % 2 == 0 ? 0.5 : -0.5, 0.003, 0.2, 4000, 1800); Synth(t, 0.25, 31, 0.45, 0, 0.004, 0.05, 800, 300); }
        Ruido(4.4, 2.0, 0, 0.2, 3000, 0);
        // 6,6 s: o logo bate, acorde grande de La menor
        Bumbo(6.6, 1.25, 0.55); Ruido(6.6, 2.2, 0.5, 0.5, 900, 0.5);
        foreach (int nt in new int[] { 33, 45, 52, 57, 60, 64, 69, 76 }) Synth(6.6, 1.5, nt, nt < 50 ? 0.34 : 0.14, nt % 2 == 0 ? 0.4 : -0.4, 0.005, 2.3, 3600, 700);
        Eco(L, 0.42); Eco(R, 0.42);

        double pico = 0.0001; int fim = L.Length;
        for (int i = 0; i < fim; i++) { double ap = Math.Min(1, (fim - i) / (0.7 * SR)); L[i] = Math.Tanh(L[i] * 0.9) * ap; R[i] = Math.Tanh(R[i] * 0.9) * ap; pico = Math.Max(pico, Math.Max(Math.Abs(L[i]), Math.Abs(R[i]))); }
        using (BinaryWriter w = new BinaryWriter(File.Create(arq))) {
            int dados = fim * 4;
            w.Write("RIFF".ToCharArray()); w.Write(36 + dados); w.Write("WAVEfmt ".ToCharArray()); w.Write(16); w.Write((short)1); w.Write((short)2);
            w.Write(SR); w.Write(SR * 4); w.Write((short)4); w.Write((short)16); w.Write("data".ToCharArray()); w.Write(dados);
            for (int i = 0; i < fim; i++) { w.Write((short)(L[i] / pico * 23000)); w.Write((short)(R[i] / pico * 23000)); }
        }
    }
}
