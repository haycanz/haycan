// Haycan.exe: arquivo único. Leva o programa embutido (payload.zip), instala em
// "Arquivos de Programas\Haycan\app" (só administradores alteram) e abre o HaycanOptimizer.ps1.
// Gerado pelo build.ps1.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Windows.Forms;

static class Program
{
    const string Script = "HaycanOptimizer.ps1";

    [STAThread]
    static int Main(string[] args)
    {
        try
        {
            string self = Assembly.GetExecutingAssembly().Location;
            string origem = self;   // o .exe que a pessoa abre (é ele que a atualização substitui)
            for (int i = 0; i + 1 < args.Length; i++)
            {
                if (args[i] == "--exe") origem = args[++i];
                else if (args[i] == "--aguardar") WaitFor(args[++i]);
            }

            string home = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), BuildInfo.Folder);
            string app = Path.Combine(home, "app");
            using (var mutex = new Mutex(false, "Global\\HaycanInstalar-" + BuildInfo.Folder))
            {
                bool dono;
                try { dono = mutex.WaitOne(TimeSpan.FromSeconds(60)); } catch (AbandonedMutexException) { dono = true; }
                if (!dono) throw new Exception("outra cópia do Haycan ainda está preparando os arquivos.");
                try { Install(home, app); } finally { mutex.ReleaseMutex(); }
            }

            var psi = new ProcessStartInfo();
            psi.FileName = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
            psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File \"" + Path.Combine(app, Script) +
                            "\" -HaycanExe \"" + origem + "\"";
            psi.WorkingDirectory = app;
            psi.UseShellExecute = false;
            psi.CreateNoWindow = true;
            Process.Start(psi).Dispose();
            return 0;
        }
        catch (Exception ex)
        {
            MessageBox.Show("Não foi possível abrir o Haycan:\n\n" + ex.Message, "Haycan", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }

    // Na atualização, espera a versão antiga fechar
    static void WaitFor(string pid)
    {
        int id;
        if (!int.TryParse(pid, out id)) return;
        try { using (var p = Process.GetProcessById(id)) p.WaitForExit(20000); } catch (ArgumentException) { }
    }

    static void Install(string home, string app)
    {
        byte[] zip;
        using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream("payload.zip"))
        using (var m = new MemoryStream()) { s.CopyTo(m); zip = m.ToArray(); }
        string hash;
        using (var sha = SHA256.Create()) hash = BitConverter.ToString(sha.ComputeHash(zip)).Replace("-", "");

        // instalado.txt: versão, hash do pacote e a lista dos arquivos que vieram nele
        string marca = Path.Combine(home, "instalado.txt");
        var antigos = new List<string>();
        if (File.Exists(marca))
        {
            string[] l = File.ReadAllLines(marca, Encoding.UTF8);
            for (int i = 2; i < l.Length; i++) antigos.Add(l[i]);
            Version v;
            if (l.Length > 2 && Version.TryParse(l[0], out v) && antigos.TrueForAll(f => File.Exists(Path.Combine(app, f))))
            {
                if (l[1] == hash) return;
                // Um .exe antigo esquecido em outra pasta não desfaz a atualização
                if (v > new Version(BuildInfo.Version)) return;
            }
        }

        var novos = new List<string>();
        using (var za = new ZipArchive(new MemoryStream(zip), ZipArchiveMode.Read))
        {
            foreach (var e in za.Entries)
            {
                string rel = e.FullName.Replace('/', '\\');
                string dest = Path.Combine(app, rel);
                Directory.CreateDirectory(Path.GetDirectoryName(dest));
                byte[] data;
                using (var s = e.Open()) using (var m = new MemoryStream()) { s.CopyTo(m); data = m.ToArray(); }
                if (!Same(dest, data)) File.WriteAllBytes(dest, data);
                novos.Add(rel);
            }
        }
        // Remove só o que veio de uma versão anterior; arquivos que a pessoa colocou na pasta ficam
        foreach (string f in antigos)
            if (!novos.Exists(n => string.Equals(n, f, StringComparison.OrdinalIgnoreCase)))
                try { File.Delete(Path.Combine(app, f)); } catch (IOException) { } catch (UnauthorizedAccessException) { }

        var linhas = new List<string> { BuildInfo.Version, hash };
        linhas.AddRange(novos);
        File.WriteAllLines(marca, linhas, new UTF8Encoding(false));
    }

    static bool Same(string path, byte[] data)
    {
        if (!File.Exists(path) || new FileInfo(path).Length != data.Length) return false;
        byte[] cur = File.ReadAllBytes(path);
        for (int i = 0; i < data.Length; i++) if (cur[i] != data[i]) return false;
        return true;
    }
}
