// Bluetooth do modo TV: liga/desliga, procura, emparelha, conecta e remove aparelhos.
// Compilado pelo bluetooth.ps1 em dados\bluetooth.dll (na primeira vez que a tela e aberta).
// Tudo roda em segundo plano; a tela so le Lista(), Radio, Msg e Pedido de tempos em tempos.
using System;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using Windows.Devices.Enumeration;
using Windows.Devices.Radios;

namespace DGTA {
    public class BtAparelho {
        public string Mac, Nome, Tipo; public bool Pareado, Conectado;
        internal DeviceInformation Info; internal bool Presente;
    }

    public static class Bt {
        public static volatile string Radio = "lendo";        // lendo, ligado, desligado, mudando, ausente
        public static volatile string Msg = ""; public static volatile bool MsgRuim;
        public static volatile string Ocupado = "";           // endereco do aparelho que esta sendo mexido
        public static volatile bool Procurando;
        public static volatile string Pedido = "";            // pergunta do codigo (precisa de Sim/Nao)
        static TaskCompletionSource<bool> resposta;
        static readonly object trava = new object();
        static readonly Dictionary<string, DeviceInformation> vistos = new Dictionary<string, DeviceInformation>();
        static DeviceWatcher busca; static bool aberto;

        const string Filtro = "System.Devices.DevObjectType:=5 AND (System.Devices.Aep.ProtocolId:=\"{e0cbf06c-cd8b-4647-bb8a-263b43f0f974}\" OR System.Devices.Aep.ProtocolId:=\"{bb7bb05e-5972-42b5-94fc-76eaa7084d49}\")";
        static readonly string[] Campos = { "System.Devices.Aep.IsConnected", "System.Devices.Aep.IsPresent", "System.Devices.Aep.Category" };

        // O await nao funciona direto nas chamadas do Windows com o compilador que ja vem nele.
        static Task<T> Espera<T>(Windows.Foundation.IAsyncOperation<T> op) {
            TaskCompletionSource<T> t = new TaskCompletionSource<T>();
            op.Completed = (o, st) => { try { t.TrySetResult(o.GetResults()); } catch (Exception e) { t.TrySetException(e); } };
            return t.Task;
        }

        // ---------- Antena ----------
        static async Task<Radio> Antena() {
            foreach (Radio r in await Espera(Windows.Devices.Radios.Radio.GetRadiosAsync())) if (r.Kind == RadioKind.Bluetooth) return r;
            return null;
        }
        static async Task LerAntena() {
            Radio r = await Antena();
            Radio_ = r == null ? "ausente" : (r.State == RadioState.On ? "ligado" : "desligado");
        }
        static string Radio_ { set { Radio = value; } }
        public static void Atualizar() { if (Radio != "mudando") Fundo(LerAntena); }
        public static void Ligar(bool sim) {
            if (Radio == "mudando") return;
            Radio_ = "mudando"; Diz("", false);
            Fundo(async () => {
                try {
                    await Espera(Windows.Devices.Radios.Radio.RequestAccessAsync());
                    Radio r = await Antena();
                    if (r != null) {
                        RadioAccessStatus s = await Espera(r.SetStateAsync(sim ? RadioState.On : RadioState.Off));
                        if (s != RadioAccessStatus.Allowed) Diz("O Windows não deixou mudar o Bluetooth.", true);
                        for (int i = 0; i < 30 && s == RadioAccessStatus.Allowed && (r.State == RadioState.On) != sim; i++) await Task.Delay(100);
                    }
                } finally { Radio_ = "lendo"; }
                await LerAntena();
                if (Radio == "ligado") { await Task.Delay(700); if (aberto) Procurar(); } else Parar();
            });
        }

        // ---------- Procurar ----------
        public static void Abrir() { aberto = true; Msg = ""; Fundo(async () => { await LerAntena(); if (aberto && Radio == "ligado") Procurar(); }); }
        public static void Fechar() { aberto = false; Responder(false); Parar(); }
        public static void Procurar() {
            lock (trava) {
                Parar();
                DeviceWatcher b = DeviceInformation.CreateWatcher(Filtro, Campos, DeviceInformationKind.AssociationEndpoint);
                b.Added += (w, d) => { lock (trava) { if (w == busca) vistos[d.Id] = d; } };
                b.Updated += (w, u) => { lock (trava) { DeviceInformation d; if (w == busca && vistos.TryGetValue(u.Id, out d)) d.Update(u); } };
                b.Removed += (w, u) => { lock (trava) { if (w == busca) vistos.Remove(u.Id); } };
                b.EnumerationCompleted += (w, o) => { if (w == busca) Procurando = false; };     // continua ouvindo mudancas
                busca = b; vistos.Clear(); Procurando = true;
                b.Start();
            }
        }
        public static void Parar() {
            lock (trava) {
                DeviceWatcher b = busca; busca = null; Procurando = false;
                if (b != null) try { if (b.Status == DeviceWatcherStatus.Started || b.Status == DeviceWatcherStatus.EnumerationCompleted) b.Stop(); } catch { }
            }
        }
        static bool Sim(DeviceInformation d, string campo) { object o; return d.Properties.TryGetValue(campo, out o) && o is bool && (bool)o; }
        static string Mac(string id) { return id.Substring(id.LastIndexOf('-') + 1).ToLowerInvariant(); }

        public static BtAparelho[] Lista() {
            Dictionary<string, BtAparelho> m = new Dictionary<string, BtAparelho>();
            if (Radio != "ligado") return new BtAparelho[0];
            lock (trava) {
                foreach (DeviceInformation d in vistos.Values) {
                    string mac = Mac(d.Id); BtAparelho a;
                    bool par = false, con = Sim(d, "System.Devices.Aep.IsConnected"), pres = Sim(d, "System.Devices.Aep.IsPresent");
                    try { par = d.Pairing.IsPaired; } catch { }
                    if (string.IsNullOrWhiteSpace(d.Name) || (!par && !pres)) continue;     // sem nome, ou lembrado de antes e fora de alcance
                    object c; string tipo = "";
                    if (d.Properties.TryGetValue("System.Devices.Aep.Category", out c) && c is string[]) tipo = string.Join(" ", (string[])c);
                    bool classico = d.Id.StartsWith("Bluetooth#", StringComparison.OrdinalIgnoreCase);
                    if (!m.TryGetValue(mac, out a)) { a = new BtAparelho { Mac = mac }; m[mac] = a; }
                    // o mesmo aparelho pode aparecer nos dois tipos de Bluetooth: fica o emparelhado, senao o classico
                    if (a.Info == null || (par && !a.Pareado) || (classico && par == a.Pareado)) { a.Info = d; a.Nome = d.Name; if (tipo != "") a.Tipo = tipo; }
                    if (a.Tipo == null || a.Tipo == "") a.Tipo = tipo;
                    a.Pareado |= par; a.Conectado |= con; a.Presente |= pres;
                }
            }
            // emparelhado primeiro; o conectado nao muda de lugar, para o destaque do controle nao pular
            return m.Values.OrderBy(x => x.Pareado ? 0 : 1).ThenBy(x => x.Nome, StringComparer.CurrentCultureIgnoreCase).ToArray();
        }
        static BtAparelho Achar(string mac) { return Lista().FirstOrDefault(x => x.Mac == mac); }

        // ---------- Conectar / desconectar / remover ----------
        public static void Conectar(string mac) {
            BtAparelho a = Achar(mac); if (a == null || Ocupado != "") return;
            Ocupado = mac; Diz("Conectando em " + a.Nome + "...", false);
            Fundo(async () => {
                try {
                    if (!a.Pareado) {
                        DeviceInformationCustomPairing p = a.Info.Pairing.Custom;
                        Windows.Foundation.TypedEventHandler<DeviceInformationCustomPairing, DevicePairingRequestedEventArgs> pede = async (s, e) => {
                            Windows.Foundation.Deferral d = e.GetDeferral();
                            try {
                                if (e.PairingKind == DevicePairingKinds.ConfirmPinMatch) {
                                    resposta = new TaskCompletionSource<bool>();
                                    Pedido = "O código " + e.Pin + " aparece em " + a.Nome + "?";
                                    bool ok = await resposta.Task; Pedido = "";
                                    if (ok) e.Accept();
                                } else if (e.PairingKind == DevicePairingKinds.ProvidePin) e.Accept("0000");
                                else { if (e.PairingKind == DevicePairingKinds.DisplayPin) Diz("Digite " + e.Pin + " em " + a.Nome + " e aperte Enter nele.", false); e.Accept(); }
                            } finally { d.Complete(); }
                        };
                        p.PairingRequested += pede;
                        DevicePairingResult r;
                        try { r = await Espera(p.PairAsync(DevicePairingKinds.ConfirmOnly | DevicePairingKinds.ConfirmPinMatch | DevicePairingKinds.DisplayPin | DevicePairingKinds.ProvidePin)); }
                        finally { p.PairingRequested -= pede; Pedido = ""; }
                        if (r.Status != DevicePairingResultStatus.Paired && r.Status != DevicePairingResultStatus.AlreadyPaired) { Diz(Porque(r.Status, a.Nome), true); return; }
                        Diz(a.Nome + " conectado!", false);
                        await Task.Delay(2500);               // o Windows instala o som dele
                        Audio(mac, true);
                        if (aberto) Procurar();
                        return;
                    }
                    bool som = Audio(mac, true);
                    for (int i = 0; i < 24; i++) { await Task.Delay(500); BtAparelho n = Achar(mac); if (n != null && n.Conectado) { Diz(a.Nome + " conectado!", false); return; } }
                    Diz(som ? a.Nome + " não respondeu. Veja se ele está ligado e perto." : "Ligue " + a.Nome + " (ou aperte um botão nele): ele conecta sozinho.", true);
                } finally { Ocupado = ""; }
            });
        }
        static string Porque(DevicePairingResultStatus s, string nome) {
            switch (s) {
                case DevicePairingResultStatus.NotReadyToPair: case DevicePairingResultStatus.ConnectionRejected: case DevicePairingResultStatus.RejectedByHandler:
                    return nome + " recusou. Coloque ele no modo de emparelhar e tente de novo.";
                case DevicePairingResultStatus.AuthenticationTimeout: case DevicePairingResultStatus.HardwareFailure: case DevicePairingResultStatus.Failed:
                    return nome + " não respondeu. Coloque ele no modo de emparelhar e tente de novo.";
                case DevicePairingResultStatus.OperationAlreadyInProgress: return "O Windows já está conectando. Espere um pouco.";
                default: return "Não deu para conectar em " + nome + " (" + s + ").";
            }
        }
        public static void Desconectar(string mac) {
            BtAparelho a = Achar(mac); if (a == null || Ocupado != "") return;
            Ocupado = mac; Diz("Desconectando " + a.Nome + "...", false);
            Fundo(async () => {
                try {
                    Audio(mac, false); Soltar(mac);
                    for (int i = 0; i < 12; i++) { await Task.Delay(500); BtAparelho n = Achar(mac); if (n == null || !n.Conectado) { Diz(a.Nome + " desconectado.", false); return; } }
                    Diz("Não deu para desconectar " + a.Nome + " por aqui. Desligue ele no botão.", true);
                } finally { Ocupado = ""; }
            });
        }
        public static void Remover(string mac) {
            BtAparelho a = Achar(mac); if (a == null || Ocupado != "") return;
            Ocupado = mac; Diz("Removendo " + a.Nome + "...", false);
            Fundo(async () => {
                try {
                    DeviceUnpairingResult r = await Espera(a.Info.Pairing.UnpairAsync());
                    bool ok = r.Status == DeviceUnpairingResultStatus.Unpaired || r.Status == DeviceUnpairingResultStatus.AlreadyUnpaired;
                    Diz(ok ? a.Nome + " removido." : "Não deu para remover " + a.Nome + ".", !ok);
                    if (ok && aberto) Procurar();
                } finally { Ocupado = ""; }
            });
        }
        public static void Responder(bool ok) { TaskCompletionSource<bool> r = resposta; if (r != null) r.TrySetResult(ok); }

        static void Diz(string t, bool ruim) { MsgRuim = ruim; Msg = t; }
        static void Fundo(Func<Task> f) {
            Task.Run(async () => { try { await f(); } catch (Exception e) { Diz("Bluetooth: " + e.Message, true); } });
        }

        // Derruba a conexao de um aparelho (controle, teclado...). So vale para o Bluetooth classico.
        [StructLayout(LayoutKind.Sequential)] struct Param { public int Tam; }
        [DllImport("bthprops.cpl", SetLastError = true)] static extern IntPtr BluetoothFindFirstRadio(ref Param p, out IntPtr radio);
        [DllImport("bthprops.cpl")] static extern bool BluetoothFindRadioClose(IntPtr h);
        [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
        [DllImport("kernel32.dll")] static extern bool DeviceIoControl(IntPtr h, uint c, ref ulong e, int te, IntPtr s, int ts, out int n, IntPtr o);
        static void Soltar(string mac) {
            Param p = new Param { Tam = 4 }; IntPtr r, f = BluetoothFindFirstRadio(ref p, out r);
            if (f == IntPtr.Zero) return;
            ulong e = Convert.ToUInt64(mac.Replace(":", ""), 16); int n;
            DeviceIoControl(r, 0x41000C, ref e, 8, IntPtr.Zero, 0, out n, IntPtr.Zero);
            CloseHandle(r); BluetoothFindRadioClose(f);
        }

        // ---------- Fones e caixas de som: pede ao Windows para ligar/desligar o som do aparelho ----------
        [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class Enumerador { }
        [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IMMDeviceEnumerator { [PreserveSig] int EnumAudioEndpoints(int f, int m, out IMMDeviceCollection c); [PreserveSig] int Nada(); [PreserveSig] int GetDevice([MarshalAs(UnmanagedType.LPWStr)] string id, out IMMDevice d); }
        [ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IMMDeviceCollection { [PreserveSig] int GetCount(out int n); [PreserveSig] int Item(int i, out IMMDevice d); }
        [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IMMDevice { [PreserveSig] int Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o); }
        [ComImport, Guid("2A07407E-6497-4A18-9787-32F79BD0D98F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IDeviceTopology { [PreserveSig] int GetConnectorCount(out int n); [PreserveSig] int GetConnector(int i, out IConnector c); }
        [ComImport, Guid("9c2c4058-23f5-41de-877a-df3af236a09e"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IConnector { [PreserveSig] int Tipo(out int t); [PreserveSig] int Sentido(out int s); [PreserveSig] int ConnectTo(IntPtr c); [PreserveSig] int Disconnect(); [PreserveSig] int IsConnected(out int b); [PreserveSig] int GetConnectedTo(out IntPtr c); [PreserveSig] int GetConnectorIdConnectedTo([MarshalAs(UnmanagedType.LPWStr)] out string s); [PreserveSig] int GetDeviceIdConnectedTo([MarshalAs(UnmanagedType.LPWStr)] out string s); }
        [ComImport, Guid("28F54685-06FD-11D2-B27A-00A0C9223196"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IKsControl { [PreserveSig] int KsProperty(ref KsProp p, int tam, IntPtr d, int td, out int n); }
        [StructLayout(LayoutKind.Sequential)] struct KsProp { public Guid Set; public uint Id, Flags; }

        static bool Audio(string mac, bool conectar) {
            bool achou = false; string m = mac.Replace(":", "");
            try {
                IMMDeviceEnumerator en = (IMMDeviceEnumerator)new Enumerador(); IMMDeviceCollection c; int n;
                if (en.EnumAudioEndpoints(2, 15, out c) != 0 || c.GetCount(out n) != 0) return false;
                Guid gTopo = typeof(IDeviceTopology).GUID, gKs = typeof(IKsControl).GUID;
                HashSet<string> feitos = new HashSet<string>();
                for (int i = 0; i < n; i++) {
                    IMMDevice d, dono; object o; IConnector k; string id; int nc, x;
                    if (c.Item(i, out d) != 0 || d.Activate(ref gTopo, 23, IntPtr.Zero, out o) != 0) continue;
                    IDeviceTopology t = (IDeviceTopology)o;
                    if (t.GetConnectorCount(out nc) != 0 || nc < 1 || t.GetConnector(0, out k) != 0 || k.GetDeviceIdConnectedTo(out id) != 0 || id == null) continue;
                    if (id.IndexOf(m, StringComparison.OrdinalIgnoreCase) < 0 || !feitos.Add(id)) continue;
                    if (en.GetDevice(id, out dono) != 0 || dono.Activate(ref gKs, 23, IntPtr.Zero, out o) != 0) continue;
                    KsProp p = new KsProp { Set = new Guid("7FA06C40-B8F6-4C7E-8556-E8C33A12E54D"), Id = conectar ? 0u : 1u, Flags = 1 };
                    ((IKsControl)o).KsProperty(ref p, Marshal.SizeOf(p), IntPtr.Zero, 0, out x); achou = true;
                }
            } catch { }
            return achou;
        }
    }
}
