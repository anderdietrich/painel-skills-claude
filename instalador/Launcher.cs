// Instalador do Painel de Skills: um arquivo só, sem terminal.
// Extrai os scripts e o pacote (recursos embutidos) para uma pasta temporária,
// abre a janela do instalador (PowerShell escondido) e apaga a pasta no fim.
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Windows.Forms;

[assembly: AssemblyTitle("Instalar Painel de Skills")]
[assembly: AssemblyProduct("Painel de Skills do Claude")]
[assembly: AssemblyDescription("Instalador do Painel de Skills do Claude Code")]
[assembly: AssemblyVersion("1.0.2.0")]
[assembly: AssemblyFileVersion("1.0.2.0")]

class Launcher {
    const string Title = "Instalar Painel de Skills";

    [STAThread]
    static int Main(string[] args) {
        string work = Path.Combine(Path.GetTempPath(), "painel-skills-setup-" + Guid.NewGuid().ToString("N"));
        try {
            Assembly asm = Assembly.GetExecutingAssembly();
            foreach (string name in asm.GetManifestResourceNames()) {
                // Nome do recurso: caminho relativo com "/" (ex.: pacote/plugins.zip)
                string rel = name.Replace('/', Path.DirectorySeparatorChar);
                if (rel.Contains("..") || Path.IsPathRooted(rel)) continue;
                string dest = Path.Combine(work, rel);
                Directory.CreateDirectory(Path.GetDirectoryName(dest));
                using (Stream s = asm.GetManifestResourceStream(name))
                using (FileStream f = File.Create(dest)) { s.CopyTo(f); }
            }
            string gui = Path.Combine(work, "instalador-gui.ps1");
            if (!File.Exists(gui)) {
                MessageBox.Show("O instalador está incompleto. Baixe de novo do GitHub.", Title, MessageBoxButtons.OK, MessageBoxIcon.Error);
                return 1;
            }
            string ps = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
            var psi = new ProcessStartInfo(ps, "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File \"" + gui + "\"");
            psi.UseShellExecute = false;
            psi.CreateNoWindow = true;
            psi.WorkingDirectory = work;
            // A pasta onde está o .exe: o instalador procura a pasta minhas-skills ao lado dela.
            psi.EnvironmentVariables["PAINEL_ORIGEM"] = AppDomain.CurrentDomain.BaseDirectory;
            using (Process p = Process.Start(psi)) { p.WaitForExit(); return p.ExitCode; }
        } catch (Exception ex) {
            MessageBox.Show("Não consegui abrir o instalador:\n" + ex.Message, Title, MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        } finally {
            try { if (Directory.Exists(work)) Directory.Delete(work, true); } catch { }
        }
    }
}
