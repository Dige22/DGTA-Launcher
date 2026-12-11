// Fica em segundo plano ouvindo o controle: segurar L1 + R1 + Start (LB + RB + Menu) abre o DGTA Launcher no modo TV.
// Compilado pelo tv.ps1 em dados\tv-atalho.exe (fora da pasta que a atualizacao do launcher troca).
//   tv-atalho.exe <Abrir-Launcher.vbs> [testar]
// Com o jogo aberto nao faz nada: ali o controle e do jogo.
using System;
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

    static bool Rodando(string nome) {
        Process[] ps = Process.GetProcessesByName(nome);
        foreach (Process p in ps) p.Dispose();
        return ps.Length > 0;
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
                if (busca) proxBusca = agora.AddSeconds(3);        // procurar controle ausente e lento: so de vez em quando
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
                else if (!feito && (agora - desde).TotalMilliseconds >= SegurarMs) {
                    feito = true;                                  // uma vez so, ate soltar
                    if (!Rodando("larp") && !Rodando("larp-coop")) {
                        try {
                            Process.Start(new ProcessStartInfo("wscript.exe", "\"" + args[0] + "\" -ModoTv") { UseShellExecute = false });
                            Vibra v = new Vibra { Esq = 30000, Dir = 30000 };    // avisa na mao que entendeu
                            XInputSetState(qual, ref v); Thread.Sleep(700);
                            v.Esq = 0; v.Dir = 0; XInputSetState(qual, ref v);
                        } catch { }
                    }
                }
                Thread.Sleep(algum || testar ? 80 : 1000);
            }
        }
    }
}
