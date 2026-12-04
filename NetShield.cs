using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("NET-SHIELD")]
[assembly: AssemblyDescription("Suite de seguridad, privacidad y rendimiento para Windows")]
[assembly: AssemblyProduct("NET-SHIELD")]
[assembly: AssemblyCopyright("Copyright 2026")]
[assembly: AssemblyVersion("4.0.0.0")]
[assembly: AssemblyFileVersion("4.0.0.0")]

internal static class Program
{
    private const string MutexName = "Global\\NetShield_Panel_v4";

    [STAThread]
    private static int Main(string[] args)
    {
        bool created;
        using (Mutex mutex = new Mutex(true, MutexName, out created))
        {
            if (!created)
            {
                MessageBox.Show("NET-SHIELD ya está abierto (mira la bandeja del sistema, junto al reloj).", "NET-SHIELD", MessageBoxButtons.OK, MessageBoxIcon.Information);
                return 0;
            }
            try
            {
                return Run();
            }
            catch (Exception ex)
            {
                MessageBox.Show("No se pudo iniciar NET-SHIELD:\r\n\r\n" + ex.Message, "NET-SHIELD", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return 1;
            }
        }
    }

    private static int Run()
    {
        string common = Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData);
        string data = Path.Combine(common, "NetShield");
        string dir = Path.Combine(data, "app");
        Directory.CreateDirectory(dir);

        Extract("netshield.ps1", Path.Combine(dir, "netshield.ps1"));
        Extract("netshield-gui.ps1", Path.Combine(dir, "netshield-gui.ps1"));

        string gui = Path.Combine(dir, "netshield-gui.ps1");
        string ps = Path.Combine(Environment.SystemDirectory, "WindowsPowerShell\\v1.0\\powershell.exe");
        if (!File.Exists(ps)) ps = "powershell.exe";

        ProcessStartInfo psi = new ProcessStartInfo(ps, "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + gui + "\"");
        psi.UseShellExecute = false;
        psi.CreateNoWindow = true;
        psi.WorkingDirectory = dir;

        using (Process p = Process.Start(psi))
        {
            p.WaitForExit();
            if (p.ExitCode != 0) ShowLog(data);
            return p.ExitCode;
        }
    }

    private static void Extract(string resource, string target)
    {
        Assembly asm = Assembly.GetExecutingAssembly();
        using (Stream s = asm.GetManifestResourceStream(resource))
        {
            if (s == null) throw new Exception("Falta el recurso interno " + resource);
            byte[] data;
            using (MemoryStream ms = new MemoryStream())
            {
                s.CopyTo(ms);
                data = ms.ToArray();
            }
            if (File.Exists(target))
            {
                byte[] old = File.ReadAllBytes(target);
                if (old.Length == data.Length)
                {
                    bool same = true;
                    for (int i = 0; i < old.Length; i++)
                    {
                        if (old[i] != data[i]) { same = false; break; }
                    }
                    if (same) return;
                }
            }
            File.WriteAllBytes(target, data);
        }
    }

    private static void ShowLog(string dataDir)
    {
        try
        {
            string log = Path.Combine(dataDir, "gui.log");
            string text = "El panel se cerró con un error.";
            if (File.Exists(log))
            {
                string[] lines = File.ReadAllLines(log);
                int from = Math.Max(0, lines.Length - 12);
                text += "\r\n\r\nÚltimas líneas de " + log + ":\r\n\r\n" + string.Join("\r\n", lines, from, lines.Length - from);
            }
            MessageBox.Show(text, "NET-SHIELD", MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
        catch { }
    }
}
