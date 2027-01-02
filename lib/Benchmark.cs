// Aba Benchmark: automação do CS2, gravação com o PresentMon, métricas e gráfico do frame time.
// Compilado pelo HaycanOptimizer.ps1 na primeira vez que a aba é usada (C# 5, o compilador do .NET Framework).
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Net;
using System.Windows;
using System.Windows.Input;
using System.Windows.Media;

namespace HaycanOptimizer {

// ---------------------------------------------------------------- dados
// Uma run gravada, um valor por quadro. NaN = o PresentMon não mediu aquele quadro
public class BenchRun {
    public const int Cols = 7;
    public float[] Time;        // segundos desde o começo da run
    public float[] Frame;       // MsBetweenPresents
    public float[] PcLat, GpuLat, GpuBusy, GpuWait, CpuBusy;
    public int Count { get { return Frame == null ? 0 : Frame.Length; } }
    public double Seconds { get { return Count == 0 ? 0 : Time[Count - 1]; } }
    internal float[][] Columns() { return new[] { Time, Frame, PcLat, GpuLat, GpuBusy, GpuWait, CpuBusy }; }
}

public class BenchMetrics {
    public int Frames;
    public double Seconds, AvgFps, Low1, PcLat, StutterPct, StutterSec, GpuWait, GpuBusy, GpuLat, CpuBusy, MaxFrame;
}

public static class Bench {
    static readonly CultureInfo Inv = CultureInfo.InvariantCulture;

    // ------------------------------------------------------------ métricas
    // As runs entram juntas: todos os quadros de todas as runs formam um conjunto só
    public static BenchMetrics Compute(BenchRun[] runs) {
        BenchMetrics m = new BenchMetrics();
        List<double> all = new List<double>();
        double stutter = 0;
        foreach (BenchRun r in runs) {
            foreach (float f in r.Frame) all.Add(f);
            stutter += StutterMs(r.Frame);
        }
        m.Frames = all.Count;
        if (all.Count == 0) return m;
        double sum = 0;
        foreach (double d in all) sum += d;
        m.Seconds = sum / 1000;
        m.AvgFps = 1000.0 * all.Count / sum;
        m.StutterSec = stutter / 1000;
        m.StutterPct = 100 * stutter / sum;
        all.Sort();
        m.MaxFrame = all[all.Count - 1];
        // 1% Low Average: média dos quadros mais lentos, do percentil 99 para cima
        double q = Quantile(all, 0.99), s = 0; int n = 0;
        for (int i = all.Count - 1; i >= 0 && all[i] >= q; i--) { s += all[i]; n++; }
        m.Low1 = n == 0 ? 0 : 1000.0 * n / s;
        m.PcLat = Mean(runs, 2); m.GpuLat = Mean(runs, 3); m.GpuBusy = Mean(runs, 4); m.GpuWait = Mean(runs, 5); m.CpuBusy = Mean(runs, 6);
        return m;
    }
    static double Mean(BenchRun[] runs, int col) {
        double s = 0; int n = 0;
        foreach (BenchRun r in runs) {
            float[] v = r.Columns()[col];
            if (v != null) foreach (float f in v) if (!float.IsNaN(f) && !float.IsInfinity(f)) { s += f; n++; }
        }
        return n == 0 ? double.NaN : s / n;
    }
    // Quantil R8 (mediana não enviesada)
    static double Quantile(List<double> sorted, double p) {
        double h = (sorted.Count + 1.0 / 3) * p + 1.0 / 3; int k = (int)h;
        if (k < 1) return sorted[0];
        if (k >= sorted.Count) return sorted[sorted.Count - 1];
        return sorted[k - 1] + (h - k) * (sorted[k] - sorted[k - 1]);
    }
    // Tempo em quadros mais de 2,5 vezes acima da média móvel. Um pico (3x o quadro anterior) não entra na própria média
    static double StutterMs(float[] v) {
        if (v.Length == 0) return 0;
        double avg = 0; foreach (float f in v) avg += f; avg /= v.Length;
        int win = Math.Max(1, Convert.ToInt32(Math.Sqrt(avg) * 10));
        double sum = 0, total = 0;
        for (int i = 0; i < v.Length; i++) {
            sum += Contribution(v, i);
            if (i >= win) sum -= Contribution(v, i - win);
            if (v[i] > 2.5 * (sum / Math.Min(i + 1, win))) total += v[i];
        }
        return total;
    }
    static double Contribution(float[] v, int i) { return i > 0 && v[i] > v[i - 1] * 3.0 ? v[i - 1] : v[i]; }

    // ------------------------------------------------------------ CSV do PresentMon
    public static BenchRun ReadCsv(string path) {
        using (StreamReader sr = new StreamReader(path)) {
            string head = sr.ReadLine();
            if (head == null) return null;
            List<string> cols = new List<string>(head.Trim().Split(','));
            Func<string, int> ix = delegate(string nome) { return cols.FindIndex(delegate(string c) { return c.Equals(nome, StringComparison.OrdinalIgnoreCase); }); };
            int chain = ix("SwapChainAddress"), time = ix("TimeInSeconds"), frame = ix("MsBetweenPresents");
            if (time < 0) time = ix("TimeInMs");
            double unit = cols.Count > time && time >= 0 && cols[time].EndsWith("Ms", StringComparison.OrdinalIgnoreCase) ? 0.001 : 1;
            if (chain < 0 || time < 0 || frame < 0) throw new InvalidDataException("o PresentMon gravou colunas desconhecidas: " + head);
            // O jogo pode ter mais de uma swap chain: vale a que apresentou mais quadros
            Dictionary<string, List<string[]>> by = new Dictionary<string, List<string[]>>();
            string line;
            while ((line = sr.ReadLine()) != null) {
                string[] p = line.Split(',');
                if (p.Length < cols.Count) continue;   // última linha cortada
                List<string[]> l;
                if (!by.TryGetValue(p[chain], out l)) by[p[chain]] = l = new List<string[]>();
                l.Add(p);
            }
            List<string[]> rows = null;
            foreach (List<string[]> l in by.Values) if (rows == null || l.Count > rows.Count) rows = l;
            if (rows == null) return null;
            // Quadros gerados (DLSS/FSR Frame Generation) e linhas sem tempo ficam de fora
            int type = ix("FrameType");
            rows.RemoveAll(delegate(string[] p) {
                double f = Num(p, frame);
                return double.IsNaN(f) || f <= 0 || double.IsNaN(Num(p, time)) || (type >= 0 && p[type] != "Application" && p[type] != "NotSet" && p[type] != "NA");
            });
            if (rows.Count == 0) return null;
            BenchRun r = new BenchRun();
            int n = rows.Count; double t0 = Num(rows[0], time);
            r.Time = new float[n];
            for (int i = 0; i < n; i++) r.Time[i] = (float)((Num(rows[i], time) - t0) * unit);
            r.Frame = Column(rows, frame);
            r.PcLat = Column(rows, ix("MsPCLatency")); r.GpuLat = Column(rows, ix("MsGPULatency")); r.GpuBusy = Column(rows, ix("MsGPUBusy"));
            r.GpuWait = Column(rows, ix("MsGPUWait")); r.CpuBusy = Column(rows, ix("MsCPUBusy"));
            // Latência zero é "sem medida", não um valor
            for (int i = 0; i < n; i++) if (r.PcLat[i] <= 0) r.PcLat[i] = float.NaN;
            return r;
        }
    }
    static double Num(string[] p, int i) {
        double d;
        return i >= 0 && i < p.Length && double.TryParse(p[i], NumberStyles.Float, Inv, out d) ? d : double.NaN;
    }
    static float[] Column(List<string[]> rows, int i) {
        float[] v = new float[rows.Count];
        for (int k = 0; k < v.Length; k++) v[k] = (float)Num(rows[k], i);
        return v;
    }

    // ------------------------------------------------------------ arquivo do Haycan (.dat): gzip com as colunas em float
    const int Magic = 0x31424348;   // "HCB1"
    public static void Save(string path, BenchRun[] runs) {
        string tmp = path + ".tmp";
        using (FileStream fs = File.Create(tmp))
        using (GZipStream gz = new GZipStream(fs, CompressionLevel.Fastest))
        using (BinaryWriter w = new BinaryWriter(gz)) {
            w.Write(Magic); w.Write(runs.Length);
            foreach (BenchRun r in runs) {
                w.Write(r.Count);
                foreach (float[] c in r.Columns()) {
                    byte[] b = new byte[r.Count * 4];
                    Buffer.BlockCopy(c, 0, b, 0, b.Length);
                    w.Write(b);
                }
            }
        }
        if (File.Exists(path)) File.Delete(path);
        File.Move(tmp, path);
    }
    public static BenchRun[] Load(string path) {
        using (FileStream fs = File.OpenRead(path))
        using (GZipStream gz = new GZipStream(fs, CompressionMode.Decompress))
        using (BinaryReader rd = new BinaryReader(gz)) {
            if (rd.ReadInt32() != Magic) throw new InvalidDataException("arquivo de benchmark inválido");
            int count = rd.ReadInt32();
            if (count < 0 || count > 1000) throw new InvalidDataException("arquivo de benchmark inválido");
            BenchRun[] runs = new BenchRun[count];
            for (int i = 0; i < runs.Length; i++) {
                int n = rd.ReadInt32(); float[][] c = new float[BenchRun.Cols][];
                if (n < 0 || n > 50000000) throw new InvalidDataException("arquivo de benchmark inválido");
                for (int k = 0; k < c.Length; k++) {
                    byte[] b = rd.ReadBytes(n * 4);
                    if (b.Length != n * 4) throw new EndOfStreamException("arquivo de benchmark incompleto");
                    c[k] = new float[n]; Buffer.BlockCopy(b, 0, c[k], 0, b.Length);
                }
                runs[i] = new BenchRun { Time = c[0], Frame = c[1], PcLat = c[2], GpuLat = c[3], GpuBusy = c[4], GpuWait = c[5], CpuBusy = c[6] };
            }
            return runs;
        }
    }
}

// ---------------------------------------------------------------- teclado e janela do jogo
public static class GameInput {
    [StructLayout(LayoutKind.Sequential)] struct KeyIn { public ushort Vk, Scan; public uint Flags, Time; public IntPtr Extra; }
    [StructLayout(LayoutKind.Sequential)] struct MouseIn { public int X, Y; public uint Data, Flags, Time; public IntPtr Extra; }
    [StructLayout(LayoutKind.Explicit)] struct Union { [FieldOffset(0)] public KeyIn Key; [FieldOffset(0)] public MouseIn Mouse; }
    [StructLayout(LayoutKind.Sequential)] struct Input { public uint Type; public Union U; }
    [DllImport("user32.dll", SetLastError = true)] static extern uint SendInput(uint n, Input[] inputs, int size);
    [DllImport("user32.dll")] static extern uint MapVirtualKey(uint code, uint type);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern short VkKeyScan(char c);
    [DllImport("user32.dll")] static extern short GetAsyncKeyState(int vk);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int cmd);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out int pid);

    public static bool Pressed(int vk) { return (GetAsyncKeyState(vk) & 0x8000) != 0; }
    public static int ForegroundPid() { int pid; GetWindowThreadProcessId(GetForegroundWindow(), out pid); return pid; }
    public static void Activate(IntPtr h) { if (IsIconic(h)) ShowWindow(h, 9); SetForegroundWindow(h); }

    static void Send(ushort vk, ushort scan, uint flags) {
        Input i = new Input(); i.Type = 1; i.U.Key.Vk = vk; i.U.Key.Scan = scan; i.U.Key.Flags = flags;
        if (SendInput(1, new[] { i }, Marshal.SizeOf(typeof(Input))) == 0) throw new Exception("o Windows recusou a tecla enviada ao jogo");
    }
    public static void Tap(int vk, int hold) {
        uint sc = MapVirtualKey((uint)vk, 4);   // com o prefixo E0 das teclas estendidas (Insert, Home...)
        uint ext = (sc & 0xFF00) != 0 ? 1u : 0u;
        Send((ushort)vk, (ushort)(sc & 0xFF), ext);
        if (hold > 0) Thread.Sleep(hold);
        Send((ushort)vk, (ushort)(sc & 0xFF), ext | 2);
    }
    // Tecla normal quando o teclado tem o caractere sem Shift; senão, o caractere direto
    public static void Type(char c) {
        short k = VkKeyScan(c);
        if (k != -1 && (k >> 8) == 0) { Tap(k & 0xFF, 0); return; }
        Send(0, c, 4); Send(0, c, 4 | 2);
    }
    // A tecla abaixo do Esc no teclado atual (a do console por padrão)
    public static int DefaultConsoleVk() { uint v = MapVirtualKey(0x29, 3); return v == 0 ? 0xC0 : (int)v; }
    // Nome da tecla no arquivo do CS2 -> tecla do Windows; 0 quando não dá para enviar (botão do mouse, F8...)
    // Os nomes seguem a posição no teclado americano: o "`" do arquivo é a tecla abaixo do Esc em qualquer teclado
    public static int VkFromCs2(string name) {
        string n = name.ToUpperInvariant(); int f;
        if (n.Length == 1) {
            string[] rows = { "1234567890-=", "QWERTYUIOP[]", "ASDFGHJKL;'`", "ZXCVBNM,./" }; int[] first = { 0x02, 0x10, 0x1E, 0x2C };
            for (int i = 0; i < rows.Length; i++) { int k = rows[i].IndexOf(n[0]); if (k >= 0) return (int)MapVirtualKey((uint)(first[i] + k), 3); }
            return n == "\\" ? (int)MapVirtualKey(0x2B, 3) : 0;
        }
        if (n[0] == 'F' && int.TryParse(n.Substring(1), out f) && f >= 1 && f <= 12) return f == 8 ? 0 : 0x6F + f;   // F8 cancela o teste
        switch (n) { case "INS": return 0x2D; case "DEL": return 0x2E; case "HOME": return 0x24; case "END": return 0x23; case "PGUP": return 0x21; case "PGDN": return 0x22; }
        return 0;
    }
}

// ---------------------------------------------------------------- som do jogo (mixer do Windows, sem mexer nas opções do CS2)
public class GameMute {
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class DeviceEnumerator { }
    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IDeviceEnumerator { void EnumAudioEndpoints(int flow, int state, out IDevices devices); }
    [ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IDevices { void GetCount(out int n); void Item(int i, out IDevice device); }
    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IDevice { void Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o); }
    [ComImport, Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface ISessionManager2 { void Skip1(); void Skip2(); void GetSessionEnumerator(out ISessions s); }
    [ComImport, Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface ISessions { void GetCount(out int n); void GetSession(int i, [MarshalAs(UnmanagedType.IUnknown)] out object s); }
    [ComImport, Guid("BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface ISession2 {
        void S1(); void S2(); void S3(); void S4(); void S5(); void S6(); void S7(); void S8(); void S9(); void S10(); void S11();
        [PreserveSig] int GetProcessId(out int pid);
    }
    [ComImport, Guid("87CE5498-68D6-44E5-9215-6DA47EF883D8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IVolume { void SetMasterVolume(float v, ref Guid ctx); void GetMasterVolume(out float v); void SetMute(bool mute, ref Guid ctx); void GetMute(out bool mute); }

    readonly List<IVolume> muted = new List<IVolume>();   // só o que foi silenciado aqui: quem já estava mudo continua mudo no fim
    public int Count { get { return muted.Count; } }

    // Pode ser chamado de novo: o jogo às vezes abre outra sessão de som ao carregar o mapa
    public void Mute(int pid) {
        IDevices devices; int n;
        ((IDeviceEnumerator)new DeviceEnumerator()).EnumAudioEndpoints(0, 1, out devices);   // saídas ativas
        devices.GetCount(out n);
        for (int d = 0; d < n; d++) {
            try {
                IDevice device; object o; ISessions list; int count; Guid iid = typeof(ISessionManager2).GUID, none = Guid.Empty;
                devices.Item(d, out device);
                device.Activate(ref iid, 23, IntPtr.Zero, out o);
                ((ISessionManager2)o).GetSessionEnumerator(out list);
                list.GetCount(out count);
                for (int i = 0; i < count; i++) {
                    object s; int id; bool mute;
                    list.GetSession(i, out s);
                    if (((ISession2)s).GetProcessId(out id) < 0 || id != pid) continue;
                    IVolume v = (IVolume)s;
                    v.GetMute(out mute);
                    if (!mute) { v.SetMute(true, ref none); muted.Add(v); }
                }
            } catch (COMException) { }   // saída removida no meio do caminho
        }
    }
    // O Windows lembra o mudo de cada programa: sem desfazer, o CS2 abriria sem som da próxima vez
    public bool Restore() {
        bool ok = true; Guid none = Guid.Empty;
        foreach (IVolume v in muted) { try { v.SetMute(false, ref none); } catch (Exception) { ok = false; } }
        muted.Clear();
        return ok;
    }
}

// ---------------------------------------------------------------- execução automática
public class BenchRunner {
    public string PresentMon, TempDir, Command;
    public string PresentMonUrl, PresentMonSha256;   // baixado de novo quando falta ou está corrompido
    public string MapDir;                            // pasta do mapa na Oficina; vazia = ainda não baixado
    public int MapTimeoutSec = 300;
    public volatile bool Preparing, MapFailed;
    public string ProcessName = "cs2", GameLabel = "o CS2";
    public int ConsoleVk, Warmups, Runs, LoadSec, CaptureSec;
    public int SettleSec = 13;   // sobra depois da gravação: o mapa termina sozinho antes da próxima run
    public int MinFrames = 100;

    public volatile string Phase = "Preparando";
    public volatile bool Done, Cancelled;
    public volatile string Error;
    public volatile int Current;         // ciclo atual, contando o aquecimento
    public readonly List<BenchRun> Results = new List<BenchRun>();
    public readonly List<string> Warnings = new List<string>();
    volatile bool stop;
    readonly Stopwatch clock = new Stopwatch();
    Thread thread;

    const string Session = "HaycanBenchmark";
    class Aborted : Exception { }

    // Segundos de um ciclo: teclas do console + carregamento + gravação + folga
    public static int CycleSeconds(int load, int capture) { return 5 + load + capture + 13 + 2; }
    public double Elapsed { get { return clock.Elapsed.TotalSeconds; } }
    public void Start() { clock.Start(); thread = new Thread(Work); thread.IsBackground = true; thread.Start(); }
    public void Cancel() { stop = true; }
    public bool Wait(int ms) { return thread == null || thread.Join(ms); }

    void Work() {
        try {
            Preparing = true; Prepare(); Preparing = false;
            clock.Restart();
            int total = Warmups + Runs;
            for (int i = 0; i < total; i++) {
                Current = i + 1;
                bool rec = i >= Warmups;
                string name = rec ? "Run " + (i - Warmups + 1) + " de " + Runs : "Aquecimento " + (i + 1) + " de " + Warmups;
                Cycle(name, rec, i - Warmups + 1);
            }
            Phase = "Concluído";
        } catch (Aborted) { Cancelled = true; }
        catch (Exception ex) { Error = ex.Message; }
        finally {
            if (!mute.Restore()) Warnings.Add("Não consegui devolver o som do jogo. Ative no Mixer de volume do Windows.");
            clock.Stop(); Done = true;
        }
    }

    // ------------------------------------------------------------ o que falta para o teste funcionar
    void Prepare() {
        EnsurePresentMon();
        if (MapDir != null && !MapReady()) DownloadMap();
    }
    public void EnsurePresentMon() {
        if (PresentMonOk(PresentMon) || PresentMonUrl == null) return;
        Phase = "Preparando  ·  baixando o PresentMon";
        string part = PresentMon + ".part";
        try {
            Directory.CreateDirectory(Path.GetDirectoryName(PresentMon));
            ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
            using (WebClient w = new WebClient()) {
                System.Threading.Tasks.Task t = w.DownloadFileTaskAsync(new Uri(PresentMonUrl), part);
                Stopwatch sw = Stopwatch.StartNew();
                try {
                    while (!t.IsCompleted) { Check(); if (sw.Elapsed.TotalSeconds > 120) throw new Exception("a internet demorou demais"); Thread.Sleep(50); }
                } catch { w.CancelAsync(); try { t.Wait(3000); } catch { } throw; }
                t.GetAwaiter().GetResult();
            }
            if (!PresentMonOk(part)) throw new Exception("o arquivo baixado não é o oficial");
            if (File.Exists(PresentMon)) File.Delete(PresentMon);
            File.Move(part, PresentMon);
        } catch (Aborted) { throw; }
        catch (Exception ex) { throw new Exception("não consegui baixar o PresentMon: " + ex.Message); }
        finally { try { File.Delete(part); } catch { } }
    }
    bool PresentMonOk(string file) {
        if (!File.Exists(file)) return false;
        if (PresentMonSha256 == null) return true;
        using (SHA256 h = SHA256.Create()) using (FileStream f = File.OpenRead(file))
            return BitConverter.ToString(h.ComputeHash(f)).Replace("-", "").Equals(PresentMonSha256, StringComparison.OrdinalIgnoreCase);
    }
    // A Steam só põe os arquivos nesta pasta quando o download termina
    bool MapReady() { return Directory.Exists(MapDir) && Directory.GetFiles(MapDir, "*_dir.vpk").Length > 0; }
    // O próprio CS2 pede o mapa à Steam quando recebe o comando e ele ainda não está no PC
    void DownloadMap() {
        Phase = "Preparando  ·  baixando o mapa pela Steam";
        Silence();
        OpenMap();
        Stopwatch sw = Stopwatch.StartNew();
        while (!MapReady()) {
            if (sw.Elapsed.TotalSeconds > MapTimeoutSec) { MapFailed = true; throw new Exception("o CS2 não baixou o mapa do benchmark"); }
            Pause(1);
        }
        Pause(LoadSec);   // o jogo pode abrir o mapa sozinho quando o download termina
    }
    void OpenMap() {
        Key(ConsoleVk); Pause(1);
        foreach (char c in Command) { Focus(); GameInput.Type(c); Thread.Sleep(10); Check(); }
        Pause(1);
        Key(0x0D); Pause(1);
        Key(ConsoleVk);
    }

    // Mesma sequência do autoD2BenchMark.py: console, comando do mapa, Enter, fecha o console, espera carregar e grava
    void Cycle(string name, bool rec, int number) {
        Phase = name + "  ·  abrindo o mapa";
        Silence();
        OpenMap();
        Phase = name + "  ·  carregando o mapa";
        for (int i = 0; i < LoadSec; i++) { Silence(); Pause(1); }
        Silence();
        if (rec) { Phase = name + "  ·  gravando"; Results.Add(Capture(number)); }
        else { Phase = name + "  ·  rodando sem gravar"; Pause(CaptureSec); }
        Phase = name + "  ·  esperando o mapa terminar";
        Pause(SettleSec);
        Key(ConsoleVk); Pause(1); Key(ConsoleVk); Pause(1);
    }

    readonly GameMute mute = new GameMute();
    bool muteFailed;
    // Sem som é uma comodidade: se falhar, o teste segue com um aviso
    void Silence() {
        if (muteFailed) return;
        int pid = GameProcess().Id;
        try { mute.Mute(pid); }
        catch (Exception ex) { muteFailed = true; Warnings.Add("Não consegui tirar o som do jogo: " + ex.Message); }
    }

    BenchRun Capture(int number) {
        Directory.CreateDirectory(TempDir);
        string csv = Path.Combine(TempDir, "run-" + number + ".csv");
        if (File.Exists(csv)) File.Delete(csv);
        int pid = GameProcess().Id;
        StringBuilder err = new StringBuilder();
        bool lost = false;
        using (Process p = Launch("--process_id " + pid + " --output_file \"" + csv + "\" --no_track_input --track_pc_latency --track_frame_type" +
                " --set_circular_buffer_size 4096 --timed " + CaptureSec + " --terminate_after_timed --no_console_stats --stop_existing_session")) {
            p.ErrorDataReceived += delegate(object s, DataReceivedEventArgs e) { if (e.Data != null) lock (err) err.AppendLine(e.Data); };
            p.OutputDataReceived += delegate { };
            p.BeginErrorReadLine(); p.BeginOutputReadLine();
            try {
                Stopwatch sw = Stopwatch.StartNew();
                while (!p.WaitForExit(100)) {
                    Check();
                    if (GameInput.ForegroundPid() != pid) lost = true;
                    if (sw.Elapsed.TotalSeconds > CaptureSec + 45) throw new Exception("o PresentMon não terminou a gravação");
                }
                p.WaitForExit();
            } catch { CloseSession(p); throw; }
            string msg; lock (err) msg = err.ToString().Replace("\0", "").Trim();
            if (!File.Exists(csv)) throw new Exception("o PresentMon não gravou" + (msg == "" ? " (código " + p.ExitCode + ")" : ": " + msg));
        }
        BenchRun r = Bench.ReadCsv(csv);
        File.Delete(csv);
        if (r == null || r.Count < MinFrames) throw new Exception("o PresentMon não recebeu quadros do jogo na run " + number);
        if (r.Seconds < CaptureSec * 0.9) Warnings.Add("Run " + number + ": só " + r.Seconds.ToString("0") + " s gravados de " + CaptureSec + " s.");
        if (lost) Warnings.Add("Run " + number + ": o jogo saiu do primeiro plano durante a gravação.");
        return r;
    }
    Process Launch(string args) {
        ProcessStartInfo i = new ProcessStartInfo(PresentMon, "--session_name " + Session + " " + args);
        i.UseShellExecute = false; i.CreateNoWindow = true; i.RedirectStandardError = true; i.RedirectStandardOutput = true;
        return Process.Start(i);
    }
    // Encerrar só o processo deixaria a sessão do ETW aberta no Windows
    void CloseSession(Process p) {
        try {
            using (Process k = Launch("--terminate_existing_session")) { k.StandardOutput.ReadToEnd(); k.WaitForExit(5000); }
            if (!p.WaitForExit(3000)) p.Kill();
        } catch { }
    }

    // ------------------------------------------------------------ cancelar, foco e teclas
    void Check() {
        if (stop || GameInput.Pressed(0x77)) throw new Aborted();   // F8
    }
    void Pause(double seconds) {
        Stopwatch sw = Stopwatch.StartNew(); int n = 0;
        while (sw.Elapsed.TotalSeconds < seconds) { Check(); if (++n % 20 == 0) GameProcess(); Thread.Sleep(50); }
    }
    // Um servidor dedicado de CS2 no mesmo PC também se chama cs2.exe, mas não tem janela
    public static Process FindGame(string name) {
        foreach (Process p in Process.GetProcessesByName(name)) { if (p.MainWindowHandle != IntPtr.Zero) return p; p.Dispose(); }
        return null;
    }
    Process game;
    Process GameProcess() {
        if (game != null) { if (!game.HasExited) return game; throw new Exception(GameLabel + " foi fechado"); }
        game = FindGame(ProcessName);
        if (game == null) throw new Exception(GameLabel + " não está aberto");
        return game;
    }
    // As teclas só saem com o jogo em primeiro plano: nunca vão parar em outra janela
    void Focus() {
        Process g = GameProcess();
        if (GameInput.ForegroundPid() == g.Id) return;
        for (int i = 0; i < 20; i++) {
            g.Refresh();
            if (g.MainWindowHandle != IntPtr.Zero) GameInput.Activate(g.MainWindowHandle);
            for (int k = 0; k < 10; k++) { Thread.Sleep(50); Check(); }
            if (GameInput.ForegroundPid() == g.Id) { Pause(2); if (GameInput.ForegroundPid() == g.Id) return; }   // tela cheia leva um tempo para voltar
        }
        throw new Exception("não consegui deixar " + GameLabel + " em primeiro plano");
    }
    void Key(int vk) { Focus(); GameInput.Tap(vk, 30); }
}

// ---------------------------------------------------------------- gráfico do frame time
public class ChartSeries {
    public string Name; public Color Color;
    internal float[] T, V, Avg;
    // Runs coladas uma depois da outra. slots: duração reservada a cada run, para séries comparadas começarem alinhadas
    public ChartSeries(string name, string color, BenchRun[] runs, double[] slots) {
        Name = name; Color = (Color)ColorConverter.ConvertFromString(color);
        int n = 0; foreach (BenchRun r in runs) n += r.Count;
        T = new float[n]; V = new float[n]; Avg = new float[n];
        int at = 0; double off = 0;
        for (int i = 0; i < runs.Length; i++) {
            BenchRun r = runs[i];
            // Média móvel de 0,5 s, centrada
            double sum = 0; int a = 0, b = 0;
            for (int k = 0; k < r.Count; k++) {
                while (b < r.Count && r.Time[b] <= r.Time[k] + 0.25f) sum += r.Frame[b++];
                while (r.Time[a] < r.Time[k] - 0.25f) sum -= r.Frame[a++];
                T[at] = (float)(off + r.Time[k]); V[at] = r.Frame[k]; Avg[at] = (float)(sum / (b - a)); at++;
            }
            off += slots[i];
        }
    }
    internal int First(double t) { int i = Array.BinarySearch(T, (float)t); return i < 0 ? ~i : i; }
}

public class FrameChart : FrameworkElement {
    public ChartSeries[] Series = new ChartSeries[0];
    public double[] Slots = new double[0];   // duração de cada run exibida
    public int FirstRun = 1;                 // número da primeira run exibida
    public bool ClipPeaks;
    public FontFamily Font = new FontFamily("Segoe UI");
    public event EventHandler ViewChanged;
    double from, to, dragFrom = double.NaN;
    readonly DrawingVisual hover = new DrawingVisual();
    const double L = 46, R = 10, Top = 10, B = 24;
    static readonly CultureInfo Pt = CultureInfo.GetCultureInfo("pt-BR");
    static Brush Br(string c) { SolidColorBrush b = new SolidColorBrush((Color)ColorConverter.ConvertFromString(c)); b.Freeze(); return b; }
    static Pen Pn(Brush b, double w) { Pen p = new Pen(b, w); p.LineJoin = PenLineJoin.Bevel; p.Freeze(); return p; }
    static readonly Brush Ink = Br("#F5F5F5"), Muted = Br("#929292"), Back = Br("#0E0E0E"), Tip = Br("#F21C1C1C");
    static readonly Pen Grid = Pn(Br("#222222"), 1), Cross = Pn(Br("#5A5A5A"), 1), TipLine = Pn(Br("#3B3B3B"), 1), Split = Pn(Br("#3A3A3A"), 1);

    public FrameChart() { AddVisualChild(hover); ClipToBounds = true; Cursor = Cursors.Cross; Focusable = false; }
    protected override int VisualChildrenCount { get { return 1; } }
    protected override Visual GetVisualChild(int i) { return hover; }
    protected override HitTestResult HitTestCore(PointHitTestParameters p) { return new PointHitTestResult(this, p.HitPoint); }

    public double Total { get { double s = 0; foreach (double d in Slots) s += d; return s; } }
    public bool Zoomed { get { return from > 0 || to < Total; } }
    public void SetData(ChartSeries[] series, double[] slots, int firstRun) { Series = series; Slots = slots; FirstRun = firstRun; ResetZoom(); }
    public void ResetZoom() { SetView(0, Total); }
    public void SetView(double a, double b) {
        from = Math.Max(0, a); to = Math.Min(Total, b);
        InvalidateVisual(); ClearHover();
        if (ViewChanged != null) ViewChanged(this, EventArgs.Empty);
    }

    double PlotW { get { return Math.Max(1, ActualWidth - L - R); } }
    double PlotH { get { return Math.Max(1, ActualHeight - Top - B); } }
    double X(double t) { return L + (t - from) / (to - from) * PlotW; }
    double TimeAt(double x) { return from + Math.Max(0, Math.Min(1, (x - L) / PlotW)) * (to - from); }
    double yMax = 10;

    FormattedText Txt(string s, double size, Brush b, bool bold) {
        return new FormattedText(s, Pt, FlowDirection.LeftToRight, new Typeface(Font, FontStyles.Normal, bold ? FontWeights.SemiBold : FontWeights.Normal, FontStretches.Normal), size, b,
            null, TextFormattingMode.Display, VisualTreeHelper.GetDpi(this).PixelsPerDip);
    }
    static double Nice(double max, int ticks) {
        double raw = max / ticks, p = Math.Pow(10, Math.Floor(Math.Log10(raw))), f = raw / p;
        return (f <= 1 ? 1 : f <= 2 ? 2 : f <= 2.5 ? 2.5 : f <= 5 ? 5 : 10) * p;
    }
    static string Clock(double s, bool frac) {
        if (frac) return s.ToString("0.0#", Pt) + " s";
        return s >= 60 ? (int)(s / 60) + ":" + ((int)s % 60).ToString("00") : s.ToString("0", Pt) + " s";
    }

    protected override void OnRender(DrawingContext dc) {
        double w = ActualWidth, h = ActualHeight;
        dc.DrawRoundedRectangle(Back, null, new Rect(0, 0, w, h), 10, 10);
        if (Series.Length == 0 || to <= from || w < 80) return;

        // Escala: o maior valor à vista, ou 3x a média quando a pessoa corta os picos
        double max = 0, sum = 0; long count = 0;
        foreach (ChartSeries s in Series)
            for (int i = s.First(from), e = s.First(to); i < e; i++) { if (s.V[i] > max) max = s.V[i]; sum += s.V[i]; count++; }
        if (count == 0) { max = 10; } else if (ClipPeaks) max = Math.Min(max, 3 * sum / count);
        double step = Nice(Math.Max(0.5, max), 5); yMax = Math.Ceiling(max * 1.02 / step) * step; if (yMax <= 0) yMax = step;

        for (double v = 0; v <= yMax + step / 2; v += step) {
            double y = Math.Round(Top + PlotH * (1 - v / yMax)) + 0.5;
            dc.DrawLine(Grid, new Point(L, y), new Point(w - R, y));
            FormattedText t = Txt(v.ToString("0.##", Pt), 10.5, Muted, false);
            dc.DrawText(t, new Point(L - 8 - t.Width, y - t.Height / 2));
        }
        FormattedText ms = Txt("ms", 10.5, Muted, false);
        dc.DrawText(ms, new Point(L - 8 - ms.Width, h - B + 5));
        double span = to - from, ts = TimeStep(span, PlotW / 90);
        for (double t = Math.Ceiling(from / ts) * ts; t <= to + 1e-6; t += ts) {
            FormattedText f = Txt(Clock(t, ts < 1), 10.5, Muted, false); double x = X(t) - f.Width / 2;
            if (x > L - 4 && x + f.Width < w) dc.DrawText(f, new Point(x, h - B + 5));
        }

        dc.PushClip(new RectangleGeometry(new Rect(L, Top, PlotW, PlotH)));
        bool many = Series.Length > 1;
        // Os quadros ficam ao fundo e a média móvel por cima: com várias séries é ela que se compara
        foreach (ChartSeries s in Series) {
            SolidColorBrush b = new SolidColorBrush(s.Color); b.Opacity = many ? 0.35 : 0.85; b.Freeze();
            DrawLine(dc, s, s.V, Pn(b, 1), true);
        }
        foreach (ChartSeries s in Series) {
            if (many) DrawLine(dc, s, s.Avg, Pn(Back, 4), false);
            DrawLine(dc, s, s.Avg, Pn(many ? new SolidColorBrush(s.Color) : Ink, many ? 2 : 1.5), false);
        }
        double off = 0;
        for (int i = 0; i < Slots.Length; i++) {
            double x = Math.Round(X(off)) + 0.5;
            if (i > 0) dc.DrawLine(Split, new Point(x, Top), new Point(x, Top + PlotH));
            if (Slots.Length > 1) {
                FormattedText f = Txt("Run " + (FirstRun + i), 10.5, Muted, true);
                double lx = Math.Max(x, L) + 6;
                if (lx + f.Width < X(off + Slots[i]) && lx < w - R) { dc.DrawRectangle(Back, null, new Rect(lx - 3, Top + 1, f.Width + 6, f.Height + 2)); dc.DrawText(f, new Point(lx, Top + 2)); }
            }
            off += Slots[i];
        }
        dc.Pop();
    }
    static double TimeStep(double span, double ticks) {
        double[] steps = { 0.01, 0.02, 0.05, 0.1, 0.2, 0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300, 600, 1800, 3600 };
        foreach (double s in steps) if (span / s <= Math.Max(2, ticks)) return s;
        return span;
    }
    // Com mais quadros que pixels, cada coluna vira um traço do menor ao maior valor: nenhum pico some
    void DrawLine(DrawingContext dc, ChartSeries s, float[] v, Pen pen, bool range) {
        int a = Math.Max(0, s.First(from) - 1), e = Math.Min(s.T.Length, s.First(to) + 1);
        if (e - a < 2) return;
        StreamGeometry g = new StreamGeometry();
        using (StreamGeometryContext c = g.Open()) {
            bool open = false; int i = a;
            bool dense = e - a > PlotW * 2;
            while (i < e) {
                double x = X(s.T[i]), lo = v[i], hi = v[i], last = v[i]; int k = i + 1;
                if (dense) {
                    double col = Math.Floor(x);
                    while (k < e && Math.Floor(X(s.T[k])) == col) { if (v[k] < lo) lo = v[k]; if (v[k] > hi) hi = v[k]; last = v[k]; k++; }
                }
                // Lacuna (série mais curta que a outra): não liga as pontas
                if (open && i > 0 && s.T[i] - s.T[i - 1] > Math.Max(1, 3 * v[i] / 1000)) open = false;
                if (dense && range) {
                    Add(c, ref open, x, hi); Add(c, ref open, x, lo); Add(c, ref open, x, last);
                } else Add(c, ref open, x, dense ? (lo + hi) / 2 : v[i]);
                i = k;
            }
        }
        g.Freeze();
        dc.DrawGeometry(null, pen, g);
    }
    void Add(StreamGeometryContext c, ref bool open, double x, double v) {
        // Os valores acima da escala param logo depois da borda
        Point p = new Point(x, Top + PlotH * (1 - Math.Min(v / yMax, 1.05)));
        if (open) c.LineTo(p, true, false); else { c.BeginFigure(p, false, false); open = true; }
    }

    // ------------------------------------------------------------ mouse: valores sob o cursor e zoom arrastando
    void ClearHover() { using (hover.RenderOpen()) { } }
    protected override void OnMouseLeave(MouseEventArgs e) { if (double.IsNaN(dragFrom)) ClearHover(); }
    protected override void OnMouseMove(MouseEventArgs e) { DrawHover(e.GetPosition(this)); }
    protected override void OnMouseLeftButtonDown(MouseButtonEventArgs e) {
        e.Handled = true;
        if (e.ClickCount == 2) { dragFrom = double.NaN; ReleaseMouseCapture(); ResetZoom(); return; }
        dragFrom = e.GetPosition(this).X; CaptureMouse();
    }
    protected override void OnMouseLeftButtonUp(MouseButtonEventArgs e) {
        if (double.IsNaN(dragFrom)) return;
        double a = dragFrom, b = e.GetPosition(this).X; dragFrom = double.NaN; ReleaseMouseCapture();
        if (Math.Abs(b - a) < 6) { DrawHover(e.GetPosition(this)); return; }
        double t1 = TimeAt(Math.Min(a, b)), t2 = TimeAt(Math.Max(a, b));
        if (t2 - t1 > 0.02) SetView(t1, t2);
    }
    protected override void OnLostMouseCapture(MouseEventArgs e) { dragFrom = double.NaN; ClearHover(); }

    public void DrawHover(Point p) {
        using (DrawingContext dc = hover.RenderOpen()) {
            if (Series.Length == 0 || to <= from) return;
            double x = Math.Max(L, Math.Min(L + PlotW, p.X));
            if (!double.IsNaN(dragFrom)) {
                double a = Math.Max(L, Math.Min(L + PlotW, dragFrom));
                SolidColorBrush sel = new SolidColorBrush(Color.FromArgb(50, 79, 140, 255));
                dc.DrawRectangle(sel, null, new Rect(Math.Min(a, x), Top, Math.Abs(a - x), PlotH));
                return;
            }
            dc.DrawLine(Cross, new Point(Math.Round(x) + 0.5, Top), new Point(Math.Round(x) + 0.5, Top + PlotH));
            double t = TimeAt(x), half = (to - from) / PlotW / 2;
            List<FormattedText[]> rows = new List<FormattedText[]>(); List<Color> colors = new List<Color>();
            double wName = 0, wVal = 0;
            foreach (ChartSeries s in Series) {
                // O quadro mais lento dentro do pixel: é o que se vê no gráfico
                int i = s.First(t - half), e = s.First(t + half), best = -1;
                for (int k = i; k < e; k++) if (best < 0 || s.V[k] > s.V[best]) best = k;
                if (best < 0) { best = Math.Min(i, s.T.Length - 1); if (best < 0 || Math.Abs(s.T[best] - t) > 0.5) continue; }
                double y = Top + PlotH * (1 - Math.Min(1, s.V[best] / yMax));
                dc.DrawEllipse(new SolidColorBrush(s.Color), new Pen(Back, 2), new Point(x, y), 5, 5);
                string name = s.Name.Length > 28 ? s.Name.Substring(0, 27) + "…" : s.Name;
                FormattedText n = Txt(name, 11.5, Muted, false);
                FormattedText v = Txt(s.V[best].ToString("0.00", Pt) + " ms  ·  " + (1000 / s.V[best]).ToString("0", Pt) + " FPS", 12, Ink, true);
                rows.Add(new[] { n, v }); colors.Add(s.Color); wName = Math.Max(wName, n.Width); wVal = Math.Max(wVal, v.Width);
            }
            if (rows.Count == 0) return;
            FormattedText head = Txt(Where(t), 11, Muted, false);
            double w = Math.Max(head.Width, 14 + wName + 14 + wVal) + 20, h = 14 + head.Height + rows.Count * 20;
            double bx = x + 14 + w > ActualWidth ? x - 14 - w : x + 14, by = Math.Max(Top, Math.Min(p.Y - h / 2, ActualHeight - h - 4));
            dc.DrawRoundedRectangle(Tip, TipLine, new Rect(Math.Max(2, bx), by, w, h), 8, 8);
            bx = Math.Max(2, bx) + 10; dc.DrawText(head, new Point(bx, by + 7));
            for (int i = 0; i < rows.Count; i++) {
                double y = by + 11 + head.Height + i * 20;
                dc.DrawLine(new Pen(new SolidColorBrush(colors[i]), 3), new Point(bx, y + 8), new Point(bx + 9, y + 8));
                dc.DrawText(rows[i][0], new Point(bx + 14, y)); dc.DrawText(rows[i][1], new Point(bx + 28 + wName, y));
            }
        }
    }
    string Where(double t) {
        double off = 0; int i = 0;
        while (i < Slots.Length - 1 && t >= off + Slots[i]) { off += Slots[i]; i++; }
        return "Run " + (FirstRun + i) + "  ·  " + (t - off).ToString("0.00", Pt) + " s";
    }
}
}
