// Vigia do DGTA Launcher: abre o jogo como o series-s-nvidia.cmd, espera ele fechar e salva o tempo jogado.
// Fica invisivel e leve enquanto o jogo roda; mostra o lembrete de pausa como notificacao do Windows.
// Compilado por compilar-vigia.ps1 em vigia.exe.
//
//   vigia.exe --jogo C:\Jogos\CNF-Larp-v1.2.3 --dados <pasta> --perfil series-s-nvidia|series-s|series-x
//             --modo 1|2|3 --lembrete <minutos, 0 = desligado> --controle 1|0 --reabrir <vbs do launcher ou vazio>
using System;
using System.Diagnostics;
using System.Drawing;
using System.Globalization;
using System.IO;
using System.Text;
using System.Threading;
using System.Windows.Forms;

static class Vigia
{
    static string Arg(string[] a, string nome, string padrao)
    {
        for (int i = 0; i < a.Length - 1; i++)
            if (string.Equals(a[i], nome, StringComparison.OrdinalIgnoreCase)) return a[i + 1];
        return padrao;
    }

    static string Json(string s) { return (s ?? "").Replace("\\", "\\\\").Replace("\"", "\\\""); }

    static ProcessStartInfo Ps(string script, string extra, string pasta, bool nvidia)
    {
        string ps = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System),
            @"WindowsPowerShell\v1.0\powershell.exe");
        var psi = new ProcessStartInfo(ps,
            "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + script + "\"" + extra);
        psi.UseShellExecute = false;
        psi.CreateNoWindow = true;
        psi.WindowStyle = ProcessWindowStyle.Hidden;
        psi.WorkingDirectory = pasta;
        // O que o series-s-nvidia.cmd faz: forca a placa NVIDIA (Optimus).
        if (nvidia) psi.EnvironmentVariables["SHIM_MCCOMPAT"] = "0x800000001";
        return psi;
    }

    static bool JogoAberto() { return Process.GetProcessesByName("larp").Length > 0; }

    static string Dur(TimeSpan t)
    {
        int h = (int)t.TotalHours, m = t.Minutes;
        return h > 0 ? h + "h " + m.ToString("00") + "min" : m + "min";
    }

    static void Reabrir(string vbs)
    {
        if (string.IsNullOrEmpty(vbs) || !File.Exists(vbs)) return;
        try { Process.Start("wscript.exe", "\"" + vbs + "\" -PosSessao"); } catch { }
    }

    [STAThread]
    static int Main(string[] args)
    {
        string jogo = Arg(args, "--jogo", @"C:\Jogos\CNF-Larp-v1.2.3");
        string dados = Arg(args, "--dados", Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "dados"));
        string perfil = Arg(args, "--perfil", "series-s-nvidia");
        string modo = Arg(args, "--modo", "1");
        int lembrete = 0;
        int.TryParse(Arg(args, "--lembrete", "0"), out lembrete);
        bool controle = Arg(args, "--controle", "1") == "1";
        string reabrir = Arg(args, "--reabrir", "");

        bool novo;
        var mutex = new Mutex(true, "CNFLauncherVigia", out novo);
        if (!novo) return 1;
        if (JogoAberto()) return 2;

        Directory.CreateDirectory(dados);
        string arqAtual = Path.Combine(dados, "sessao-atual.json");
        string arqErro = Path.Combine(dados, "ultimo-erro.txt");
        string arqSessoes = Path.Combine(dados, "sessoes.jsonl");
        try { File.Delete(arqErro); } catch { }

        bool nvidia = perfil == "series-s-nvidia";
        bool seriesS = perfil != "series-x";

        if (controle && File.Exists(Path.Combine(jogo, "controle-f7.ps1")))
            Process.Start(Ps(Path.Combine(jogo, "controle-f7.ps1"), "", jogo, nvidia));
        DateTime clique = DateTime.Now;
        Process launch = Process.Start(Ps(Path.Combine(jogo, @"bin\launch.ps1"), seriesS ? " -SeriesS" : "", jogo, nvidia));

        // Espera o jogo (larp.exe) aparecer: ate 3 minutos, ou ate o launch.ps1 desistir.
        DateTime inicio = DateTime.MinValue;
        while (true)
        {
            if (JogoAberto()) { inicio = DateTime.Now; break; }
            if (launch.HasExited || (DateTime.Now - clique).TotalMinutes > 3) break;
            Thread.Sleep(500);
        }
        if (inicio == DateTime.MinValue)
        {
            string cod = launch.HasExited ? launch.ExitCode.ToString() : "?";
            File.WriteAllText(arqErro, "O jogo nao abriu (codigo " + cod + "). Veja o log para saber o motivo.", Encoding.UTF8);
            Reabrir(reabrir);
            return 3;
        }
        File.WriteAllText(arqAtual, "{\"inicio\":\"" + inicio.ToString("s") + "\",\"perfil\":\"" + Json(perfil) + "\"}",
            new UTF8Encoding(false));

        // Icone da notificacao: o do jogo.
        Icon icone = SystemIcons.Information;
        string ico = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "icone.ico");
        if (File.Exists(ico)) { try { icone = new Icon(ico, 32, 32); } catch { } }
        else try
        {
            string dir = File.ReadAllLines(Path.Combine(jogo, "game-dir.txt"))[0].Trim();
            icone = Icon.ExtractAssociatedIcon(Path.Combine(dir, "game_scarlett_master.exe"));
        }
        catch { }
        var bandeja = new NotifyIcon();
        bandeja.Icon = icone;
        bandeja.Text = "DGTA Launcher";

        DateTime ultimoVisto = DateTime.Now;
        int semJogo = 0, avisos = 0, esconderEm = -1, tique = 0;
        var timer = new System.Windows.Forms.Timer();
        timer.Interval = 1000;
        timer.Tick += delegate
        {
            tique++;
            if (JogoAberto()) { ultimoVisto = DateTime.Now; semJogo = 0; }
            else if (++semJogo >= 3) { timer.Stop(); Application.ExitThread(); return; }

            if (lembrete > 0)
            {
                TimeSpan jogado = DateTime.Now - inicio;
                if ((int)(jogado.TotalMinutes / lembrete) > avisos)
                {
                    avisos++;
                    bandeja.Visible = true;
                    bandeja.ShowBalloonTip(10000, "Hora de uma pausa?",
                        "Voce esta jogando ha " + Dur(jogado) + ". Levante, beba agua e descanse os olhos.",
                        ToolTipIcon.Info);
                    esconderEm = tique + 15;
                }
            }
            if (esconderEm > 0 && tique >= esconderEm) { bandeja.Visible = false; esconderEm = -1; }
        };
        timer.Start();
        Application.Run();
        bandeja.Visible = false;
        bandeja.Dispose();

        // Salva a sessao.
        DateTime fim = ultimoVisto;
        int segundos = (int)(fim - inicio).TotalSeconds;
        int saida = 0;
        try { if (launch.WaitForExit(10000)) saida = launch.ExitCode; } catch { }
        if (segundos >= 10)
        {
            string linha = "{\"inicio\":\"" + inicio.ToString("s") + "\",\"fim\":\"" + fim.ToString("s") +
                "\",\"segundos\":" + segundos.ToString(CultureInfo.InvariantCulture) + ",\"perfil\":\"" + Json(perfil) +
                "\",\"modo\":" + Json(modo) + ",\"saida\":" + saida.ToString(CultureInfo.InvariantCulture) + "}";
            File.AppendAllText(arqSessoes, linha + "\n", new UTF8Encoding(false));
        }
        // Diagnostico da partida (FPS, travadas, memoria) para o historico do launcher.
        if (segundos >= 10)
        {
            string diag = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "diagnostico.ps1");
            if (File.Exists(diag))
            {
                try
                {
                    var p = Process.Start(Ps(diag, " -Jogo \"" + jogo + "\" -Dados \"" + dados.TrimEnd('\\') + "\" -Inicio " +
                        inicio.ToString("s"), AppDomain.CurrentDomain.BaseDirectory, false));
                    p.WaitForExit(90000);
                }
                catch { }
            }
        }
        if (saida != 0 && segundos < 60)
            File.WriteAllText(arqErro, "O jogo fechou com erro logo depois de abrir (codigo " + saida + "). Veja o log.", Encoding.UTF8);
        try { File.Delete(arqAtual); } catch { }
        Reabrir(reabrir);
        GC.KeepAlive(mutex);
        return 0;
    }
}
