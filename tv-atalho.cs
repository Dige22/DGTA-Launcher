// Fica em segundo plano ouvindo o controle: segurar L1 + R1 + Start (LB + RB + Menu) abre o DGTA Launcher no modo TV.
// Compilado pelo tv.ps1 em dados\tv-atalho.exe (fora da pasta que a atualizacao do launcher troca).
//   tv-atalho.exe <Abrir-Launcher.vbs> [testar]
// Com o jogo aberto: segurar o mesmo comando por mais tempo fecha o jogo e volta para o launcher (o GTA nao tem como sair pelo menu).
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Threading;

static class TvAtalho {
    [StructLayout(LayoutKind.Sequential)]
    struct Estado { public uint Pacote; public ushort Botoes; public byte LT, RT; public short LX, LY, RX, RY; }
    [StructLayout(LayoutKind.Sequential)]
    struct Vibra { public ushort Esq, Dir; }
    [DllImport("xinput1_4.dll")] static extern uint XInputGetState(uint i, out Estado e);
    [DllImport("xinput1_4.dll")] static extern uint XInputSetState(uint i, ref Vibra v);

    const ushort Combo = 0x0100 | 0x0200 | 0x0010;       // LB + RB + Menu (Start)
    const int SegurarMs = 700;
    const int SegurarNoJogoMs = 2000;                    // mais demorado, para nao fechar o jogo sem querer
    static readonly string[] Jogos = { "larp", "larp-coop" };
    [DllImport("kernel32.dll")] static extern bool TerminateProcess(IntPtr h, uint codigo);
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint acesso, bool herda, int pid);
    [DllImport("kernel32.dll")] static extern bool GetExitCodeProcess(IntPtr h, out uint codigo);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);

    // Direto no Windows: o Process.Kill/Handle do .NET recusa um processo que ja comecou a sair e ficou preso no meio.
    static void Terminar(int pid) {
        IntPtr h = OpenProcess(0x0001, false, pid);            // PROCESS_TERMINATE
        if (h != IntPtr.Zero) { TerminateProcess(h, 0); CloseHandle(h); }
    }
    static bool Saindo(int pid) {                              // ja tem codigo de saida, mas continua na lista
        IntPtr h = OpenProcess(0x1000, false, pid); uint c;    // PROCESS_QUERY_LIMITED_INFORMATION
        if (h == IntPtr.Zero) return false;
        bool s = GetExitCodeProcess(h, out c) && c != 259; CloseHandle(h); return s;
    }
    // O jogo as vezes da erro ao fechar (frame gen) e fica preso sem janela, segurando a memoria da placa e o launcher.
    static readonly Dictionary<int, DateTime> presos = new Dictionary<int, DateTime>();
    static void LimparPresos() {
        foreach (string n in Jogos)
            foreach (Process p in Process.GetProcessesByName(n))
                using (p) {
                    DateTime d;
                    if (!Saindo(p.Id)) presos.Remove(p.Id);
                    else if (!presos.TryGetValue(p.Id, out d)) presos[p.Id] = DateTime.UtcNow;
                    else if ((DateTime.UtcNow - d).TotalSeconds >= 5) Terminar(p.Id);
                }
    }

    static bool Rodando(string nome) {
        Process[] ps = Process.GetProcessesByName(nome);
        foreach (Process p in ps) p.Dispose();
        return ps.Length > 0;
    }

    static bool JogoAberto() { foreach (string n in Jogos) if (Rodando(n)) return true; return false; }
    static bool EsperaFechar(int ms) {
        for (int i = 0; i < ms / 100 && JogoAberto(); i++) Thread.Sleep(100);
        return !JogoAberto();
    }
    // Pede para o jogo fechar; se ele nao fechar em 4 s, fecha na marra. Codigo 0: o vigia nao entende como erro.
    static bool FecharJogo() {
        foreach (bool marra in new bool[] { false, true }) {
            foreach (string n in Jogos)
                foreach (Process p in Process.GetProcessesByName(n))
                    using (p) try { if (marra) Terminar(p.Id); else p.CloseMainWindow(); } catch { }
            if (EsperaFechar(marra ? 8000 : 4000)) return true;
        }
        return false;
    }
    static void Vibrar(uint qual) {                            // avisa na mao que entendeu
        Vibra v = new Vibra { Esq = 30000, Dir = 30000 };
        XInputSetState(qual, ref v); Thread.Sleep(700);
        v.Esq = 0; v.Dir = 0; XInputSetState(qual, ref v);
    }

    [STAThread]
    static void Main(string[] args) {
        if (args.Length < 1) return;
        bool testar = args.Length > 1 && args[1] == "testar";      // finge que o comando foi apertado uma vez
        bool novo;
        using (Mutex mx = new Mutex(true, "DGTATvAtalho", out novo)) {
            if (!novo) return;
            bool[] ligado = new bool[4];
            DateTime proxBusca = DateTime.MinValue, desde = DateTime.MinValue;
            bool segurando = false, feito = false;
            DateTime inicio = DateTime.UtcNow;
            while (true) {
                DateTime agora = DateTime.UtcNow;
                bool busca = agora >= proxBusca, apertado = false, algum = false; uint qual = 0;
                if (busca) { proxBusca = agora.AddSeconds(3); try { LimparPresos(); } catch { } }        // procurar controle ausente e lento: so de vez em quando
                for (uint i = 0; i < 4; i++) {
                    if (!ligado[i] && !busca) continue;
                    Estado e;
                    ligado[i] = XInputGetState(i, out e) == 0;
                    if (!ligado[i]) continue;
                    algum = true;
                    if ((e.Botoes & Combo) == Combo) { apertado = true; qual = i; }
                }
                if (testar) apertado = (agora - inicio).TotalSeconds < 3;

                if (!apertado) { segurando = false; feito = false; }
                else if (!segurando) { segurando = true; desde = agora; }
                else if (!feito && (agora - desde).TotalMilliseconds >= SegurarMs && ((agora - desde).TotalMilliseconds >= SegurarNoJogoMs || !JogoAberto())) {
                    feito = true;                                  // uma vez so, ate soltar
                    try {
                        bool jogo = JogoAberto();
                        if (jogo) { Vibrar(qual); FecharJogo(); Thread.Sleep(500); }
                        Process.Start(new ProcessStartInfo("wscript.exe", "\"" + args[0] + "\" -ModoTv" + (jogo ? " -SemIntro" : "")) { UseShellExecute = false });
                        if (!jogo) Vibrar(qual);
                    } catch { }
                }
                Thread.Sleep(algum || testar ? 80 : 1000);
            }
        }
    }
}
