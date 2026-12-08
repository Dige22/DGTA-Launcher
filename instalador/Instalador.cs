// Instalador do DGTA Launcher.
// Leva o launcher dentro dele (recurso "launcher.zip", montado pelo compilar-instalador.ps1).
// 1. Copia o launcher para C:\Jogos\CNF-Launcher (sem apagar dados\: configuracoes e historico ficam).
// 2. Cria o atalho "DGTA Launcher" na area de trabalho e no menu Iniciar.
// 3. Se nao tem CNF instalado: instala usando o zip do CNF que estiver ao lado deste .exe
//    (larp-vX.Y.Z-windows-FULL.zip) ou baixando do GitHub da LarpCity (atualizar-cnf.ps1 -Acao PrimeiraInstalacao).
// 4. Opcional: memoria virtual fixa em 16-20 GB (pede administrador).
using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Reflection;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows.Forms;

[assembly: AssemblyTitle("Instalador do DGTA Launcher")]
[assembly: AssemblyProduct("DGTA Launcher")]

static class Programa {
    [STAThread]
    static void Main() {
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        Application.Run(new Janela());
    }
}

class Janela : Form {
    // DGTA_INSTALAR_EM troca C:\Jogos (so para teste; com ela o instalador tambem nao cria atalhos nem mexe no registro)
    static readonly string Teste = Environment.GetEnvironmentVariable("DGTA_INSTALAR_EM");
    static readonly string Jogos = string.IsNullOrEmpty(Teste) ? @"C:\Jogos" : Teste;
    static readonly string Raiz = Path.Combine(Jogos, "CNF-Launcher");
    static readonly Color Fundo = Color.FromArgb(18, 10, 31), Card = Color.FromArgb(28, 18, 48), Texto = Color.FromArgb(236, 230, 245),
        Suave = Color.FromArgb(169, 155, 190), Rosa = Color.FromArgb(255, 46, 136), Verde = Color.FromArgb(61, 220, 132),
        Amarelo = Color.FromArgb(255, 184, 107), Vermelho = Color.FromArgb(255, 107, 107);

    TextBox txtJogo; Label lblJogo, lblCnf, lblStatus; CheckBox chkMemoria; Button btnInstalar, btnProcurar, btnAbrir; ProgressBar barra;
    string cnfInstalado, zipAoLado; bool pronto;

    public Janela() {
        Text = "Instalador do DGTA Launcher";
        try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }
        FormBorderStyle = FormBorderStyle.FixedSingle; MaximizeBox = false; StartPosition = FormStartPosition.CenterScreen;
        ClientSize = new Size(640, 470); BackColor = Fundo; ForeColor = Texto; Font = new Font("Segoe UI", 10f);

        var titulo = Rotulo("DGTA Launcher", 24, 18, 600, 40); titulo.Font = new Font("Segoe UI", 20f, FontStyle.Bold);
        var sub = Rotulo("Instala o launcher em C:\\Jogos\\CNF-Launcher e o CNF para jogar o GTA VI de Xbox no PC. O jogo não vem junto: você precisa ter a pasta dele.", 26, 62, 590, 44);
        sub.ForeColor = Suave;

        Rotulo("1. Pasta do jogo (a que tem o game_scarlett_master.exe)", 26, 118, 590, 22).Font = new Font("Segoe UI", 10f, FontStyle.Bold);
        txtJogo = new TextBox { Left = 28, Top = 144, Width = 470, BackColor = Card, ForeColor = Texto, BorderStyle = BorderStyle.FixedSingle };
        txtJogo.TextChanged += delegate { Conferir(); };
        Controls.Add(txtJogo);
        btnProcurar = Botao("Procurar...", 508, 142, 104, 28, false);
        btnProcurar.Click += delegate { EscolherPasta(); };
        lblJogo = Rotulo("", 28, 174, 590, 22);

        Rotulo("2. CNF", 26, 206, 590, 22).Font = new Font("Segoe UI", 10f, FontStyle.Bold);
        lblCnf = Rotulo("", 28, 230, 590, 40);

        chkMemoria = new CheckBox { Left = 28, Top = 276, Width = 590, Height = 44, Checked = true, ForeColor = Texto,
            Text = "Fixar a memória virtual do Windows em 16 a 20 GB (recomendado: evita o jogo fechar sozinho). Pede administrador e depois reiniciar o PC." };
        Controls.Add(chkMemoria);

        barra = new ProgressBar { Left = 28, Top = 334, Width = 584, Height = 8, Minimum = 0, Maximum = 100, Visible = false };
        Controls.Add(barra);
        lblStatus = Rotulo("", 28, 348, 590, 46);

        btnInstalar = Botao("Instalar", 432, 404, 180, 42, true);
        btnInstalar.Click += delegate { if (pronto) Close(); else Instalar(); };
        btnAbrir = Botao("Abrir o DGTA Launcher", 232, 404, 190, 42, false); btnAbrir.Visible = false;
        btnAbrir.Click += delegate { AbrirLauncher(); Close(); };

        cnfInstalado = AcharCnfInstalado();
        zipAoLado = AcharZipAoLado();
        if (cnfInstalado != null) {
            lblCnf.Text = "Já instalado: " + Path.GetFileName(cnfInstalado) + ". Fica como está (o launcher atualiza depois).";
            lblCnf.ForeColor = Verde;
            try { var gd = File.ReadAllLines(Path.Combine(cnfInstalado, "game-dir.txt"))[0].Trim(); txtJogo.Text = gd; } catch { }
        } else if (zipAoLado != null) {
            lblCnf.Text = "Vai instalar o CNF do arquivo ao lado do instalador: " + Path.GetFileName(zipAoLado);
            lblCnf.ForeColor = Verde;
        } else {
            lblCnf.Text = "Não achei o zip do CNF ao lado do instalador: vai baixar a versão mais nova do GitHub da LarpCity (uns 130 MB).";
            lblCnf.ForeColor = Amarelo;
        }
        if (txtJogo.Text.Length == 0) { var s = SugerirJogo(); if (s != null) txtJogo.Text = s; }
        Conferir();
    }

    Label Rotulo(string t, int x, int y, int w, int h) {
        var l = new Label { Text = t, Left = x, Top = y, Width = w, Height = h, ForeColor = Texto, BackColor = Color.Transparent };
        Controls.Add(l); return l;
    }
    Button Botao(string t, int x, int y, int w, int h, bool principal) {
        var b = new Button { Text = t, Left = x, Top = y, Width = w, Height = h, FlatStyle = FlatStyle.Flat, Cursor = Cursors.Hand,
            BackColor = principal ? Rosa : Card, ForeColor = Color.White };
        b.FlatAppearance.BorderColor = principal ? Rosa : Color.FromArgb(90, 70, 128);
        if (principal) b.Font = new Font("Segoe UI", 11f, FontStyle.Bold);
        Controls.Add(b); return b;
    }

    static bool EhPastaDoJogo(string p) {
        try { return p.Length > 0 && File.Exists(Path.Combine(p.Trim().Trim('"'), "game_scarlett_master.exe")); } catch { return false; }
    }
    static string AcharCnfInstalado() {
        try {
            if (!Directory.Exists(Jogos)) return null;
            return Directory.GetDirectories(Jogos, "CNF-Larp-v*")
                .Where(d => File.Exists(Path.Combine(d, @"bin\larp.exe")))
                .OrderByDescending(d => Versao(Path.GetFileName(d).Substring("CNF-Larp-v".Length)))
                .FirstOrDefault();
        } catch { return null; }
    }
    static string AcharZipAoLado() {
        try {
            var dir = Path.GetDirectoryName(Application.ExecutablePath);
            return Directory.GetFiles(dir, "larp-v*-windows*-FULL.zip")
                .OrderByDescending(f => Versao(Regex.Match(Path.GetFileName(f), @"larp-v([\d.]+)").Groups[1].Value))
                .FirstOrDefault();
        } catch { return null; }
    }
    static Version Versao(string s) {
        Version v; s = Regex.Match(s ?? "", @"^\d+(\.\d+)*").Value;
        if (s.IndexOf('.') < 0) s += ".0";
        return Version.TryParse(s, out v) ? v : new Version(0, 0);
    }
    static string SugerirJogo() {
        // pastas comuns: C:\Jogos\*, D:\Jogos\*, raiz dos discos
        foreach (var drive in DriveInfo.GetDrives().Where(d => d.DriveType == DriveType.Fixed && d.IsReady)) {
            foreach (var baseDir in new[] { Path.Combine(drive.Name, "Jogos"), Path.Combine(drive.Name, "Games"), drive.Name }) {
                try {
                    if (!Directory.Exists(baseDir)) continue;
                    foreach (var d in Directory.GetDirectories(baseDir)) if (EhPastaDoJogo(d)) return d;
                } catch { }
            }
        }
        return null;
    }

    void EscolherPasta() {
        using (var dlg = new FolderBrowserDialog()) {
            dlg.Description = "Escolha a pasta do jogo (a que tem o game_scarlett_master.exe)";
            dlg.ShowNewFolderButton = false;
            if (Directory.Exists(txtJogo.Text)) dlg.SelectedPath = txtJogo.Text; else if (Directory.Exists(Jogos)) dlg.SelectedPath = Jogos;
            if (dlg.ShowDialog(this) == DialogResult.OK) txtJogo.Text = dlg.SelectedPath;
        }
    }

    void Conferir() {
        var p = txtJogo.Text.Trim().Trim('"');
        if (EhPastaDoJogo(p)) { lblJogo.Text = "✔ Pasta do jogo encontrada."; lblJogo.ForeColor = Verde; }
        else if (p.Length == 0) { lblJogo.Text = "Clique em Procurar e escolha a pasta do jogo."; lblJogo.ForeColor = Suave; }
        else { lblJogo.Text = "✘ Essa pasta não tem o game_scarlett_master.exe."; lblJogo.ForeColor = Vermelho; }
        btnInstalar.Enabled = EhPastaDoJogo(p) || cnfInstalado != null;
    }

    void Status(string t, Color c, int progresso) {
        if (InvokeRequired) { BeginInvoke(new Action(() => Status(t, c, progresso))); return; }
        lblStatus.Text = t; lblStatus.ForeColor = c;
        if (progresso < 0) { barra.Style = ProgressBarStyle.Marquee; } else { barra.Style = ProgressBarStyle.Continuous; barra.Value = Math.Max(0, Math.Min(100, progresso)); }
    }

    void Instalar() {
        if (Process.GetProcessesByName("larp").Length > 0) { MessageBox.Show(this, "Feche o jogo antes de instalar.", Text); return; }
        var jogo = txtJogo.Text.Trim().Trim('"').TrimEnd('\\');
        var memoria = chkMemoria.Checked;
        btnInstalar.Enabled = btnProcurar.Enabled = txtJogo.Enabled = false; chkMemoria.AutoCheck = false;
        barra.Visible = true;
        new Thread(() => {
            try {
                Trabalhar(jogo, memoria);
            } catch (Exception ex) {
                Status("Não deu certo: " + ex.Message, Vermelho, 0);
                BeginInvoke(new Action(() => { btnInstalar.Enabled = btnProcurar.Enabled = txtJogo.Enabled = true; chkMemoria.AutoCheck = true; btnInstalar.Text = "Tentar de novo"; }));
            }
        }) { IsBackground = true }.Start();
    }

    void Trabalhar(string jogo, bool memoria) {
        // 1. launcher
        Status("Copiando o DGTA Launcher...", Texto, 5);
        Directory.CreateDirectory(Raiz);
        using (var rs = Assembly.GetExecutingAssembly().GetManifestResourceStream("launcher.zip"))
        using (var zip = new ZipArchive(rs, ZipArchiveMode.Read)) {
            var baseDir = Path.GetFullPath(Raiz) + "\\";
            foreach (var e in zip.Entries) {
                var nome = e.FullName.Replace('/', '\\');
                if (nome.EndsWith("\\")) continue;
                var alvo = Path.GetFullPath(Path.Combine(Raiz, nome));
                if (!alvo.StartsWith(baseDir, StringComparison.OrdinalIgnoreCase)) continue;
                // dados\: so cria o que nao existe (configuracoes e historico da pessoa ficam)
                if (nome.StartsWith("dados\\", StringComparison.OrdinalIgnoreCase) && File.Exists(alvo)) continue;
                Directory.CreateDirectory(Path.GetDirectoryName(alvo));
                e.ExtractToFile(alvo, true);
            }
        }

        // 2. atalhos
        Status("Criando os atalhos...", Texto, 15);
        var vbs = Path.Combine(Raiz, "Abrir-Launcher.vbs");
        if (string.IsNullOrEmpty(Teste)) {
            CriarAtalho(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), "DGTA Launcher.lnk"), vbs);
            CriarAtalho(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), "DGTA Launcher.lnk"), vbs);
        }

        // 3. CNF
        if (cnfInstalado == null) {
            if (zipAoLado != null) {
                Status("Copiando o zip do CNF...", Texto, 20);
                var cnfDir = Path.Combine(Raiz, "cnf");
                Directory.CreateDirectory(cnfDir);
                var dest = Path.Combine(cnfDir, Path.GetFileName(zipAoLado));
                if (!string.Equals(Path.GetFullPath(zipAoLado), Path.GetFullPath(dest), StringComparison.OrdinalIgnoreCase)) File.Copy(zipAoLado, dest, true);
            }
            InstalarCnf(jogo);
        }

        // 4. memoria virtual (o Windows pede permissao)
        var aviso = "";
        if (memoria) {
            Status("Ajustando a memória virtual (confirme a janela do Windows)...", Texto, 98);
            try {
                var p = Process.Start(new ProcessStartInfo("powershell.exe",
                    "-NoProfile -ExecutionPolicy Bypass -File \"" + Path.Combine(Raiz, "ajustar-memoria-virtual.ps1") + "\"") { Verb = "runas", UseShellExecute = true });
                if (p != null) p.WaitForExit();
                aviso = " Reinicie o PC para a memória virtual valer.";
            } catch { aviso = " (A memória virtual não foi ajustada: dá para fazer depois em Gráficos no launcher.)"; }
        }

        Status("Pronto! O DGTA Launcher está instalado." + (cnfInstalado == null ? " Na primeira vez que jogar, o jogo compila os shaders (30 a 60 minutos no menu): deixe terminar." : "") + aviso, Verde, 100);
        BeginInvoke(new Action(() => { btnAbrir.Visible = true; pronto = true; btnInstalar.Text = "Fechar"; btnInstalar.Enabled = true; }));
    }

    void InstalarCnf(string jogo) {
        var dados = Path.Combine(Raiz, "dados");
        Directory.CreateDirectory(dados);
        var statusArq = Path.Combine(dados, "atualizacao-status.json");
        try { File.Delete(statusArq); } catch { }
        var psi = new ProcessStartInfo("powershell.exe",
            "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + Path.Combine(Raiz, "atualizar-cnf.ps1") + "\" -Acao PrimeiraInstalacao -Dados \"" + dados + "\" -JogoPasta \"" + jogo + "\" -Jogos \"" + Jogos + "\"" + (string.IsNullOrEmpty(Teste) ? "" : " -Teste")) {
            UseShellExecute = false, CreateNoWindow = true };
        var p = Process.Start(psi);
        var js = new JavaScriptSerializer();
        string msg = "", estado = "";
        while (true) {
            var saiu = p.WaitForExit(500);
            try {
                var d = js.Deserialize<System.Collections.Generic.Dictionary<string, object>>(File.ReadAllText(statusArq));
                msg = Convert.ToString(d["mensagem"]); estado = Convert.ToString(d["estado"]);
                var prog = Convert.ToDouble(d["progresso"]);
                if (estado == "rodando") Status(msg, Texto, prog < 0 ? -1 : (int)(20 + prog * 0.75));
            } catch { }
            if (saiu) break;
        }
        if (estado != "ok") throw new Exception(msg.Length > 0 ? msg.Replace("Não deu certo: ", "") : "o instalador do CNF parou sem responder.");
    }

    static void CriarAtalho(string lnk, string vbs) {
        try {
            var t = Type.GetTypeFromProgID("WScript.Shell");
            dynamic sh = Activator.CreateInstance(t);
            dynamic s = sh.CreateShortcut(lnk);
            s.TargetPath = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), "wscript.exe");
            s.Arguments = "\"" + vbs + "\"";
            s.WorkingDirectory = Raiz;
            var ico = Path.Combine(Raiz, "icone.ico");
            if (File.Exists(ico)) s.IconLocation = ico;
            s.Description = "DGTA Launcher";
            s.Save();
        } catch { }
    }

    void AbrirLauncher() {
        try { Process.Start(new ProcessStartInfo("wscript.exe", "\"" + Path.Combine(Raiz, "Abrir-Launcher.vbs") + "\"") { UseShellExecute = true }); } catch { }
    }
}
