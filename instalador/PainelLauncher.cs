// Abre o Painel de Skills sem nenhuma janela de terminal.
// Fica na mesma pasta que PainelSkills.ps1.
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Windows.Forms;

[assembly: AssemblyTitle("Painel de Skills")]
[assembly: AssemblyProduct("Painel de Skills do Claude")]
[assembly: AssemblyDescription("Liga e desliga plugins, skills e apps do Claude Code")]
[assembly: AssemblyVersion("1.0.2.0")]
[assembly: AssemblyFileVersion("1.0.2.0")]

class PainelLauncher {
    [STAThread]
    static int Main(string[] args) {
        string dir = AppDomain.CurrentDomain.BaseDirectory;
        string script = Path.Combine(dir, "PainelSkills.ps1");
        if (!File.Exists(script)) {
            MessageBox.Show("Não achei PainelSkills.ps1 ao lado deste arquivo.\nInstale o painel de novo.", "Painel de Skills", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
        string ps = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
        var psi = new ProcessStartInfo(ps, "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File \"" + script + "\"");
        psi.UseShellExecute = false;
        psi.CreateNoWindow = true;
        psi.WorkingDirectory = dir;
        Process.Start(psi);
        return 0;
    }
}
