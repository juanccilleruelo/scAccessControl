using System.Diagnostics;
using ScAccessControl.Core;

namespace ScAccessControl.Launcher;

internal static class Program
{
    [STAThread]
    private static void Main()
    {
        ApplicationConfiguration.Initialize();

        try
        {
            var iniPath = Path.Combine(AppContext.BaseDirectory, "scLauncher.ini");
            var defaultProgramPath = Path.Combine(Environment.SystemDirectory, "notepad.exe");
            var configuration = new LauncherConfigurationService().LoadOrCreate(iniPath, defaultProgramPath);

            if (!configuration.IsActive)
            {
                MessageBox.Show(
                    $"La aplicación no está disponible porque se encuentra en mantenimiento.\n\n" +
                    $"Previsión de disponibilidad:\n{configuration.AvailabilityText}",
                    "scLauncher",
                    MessageBoxButtons.OK,
                    MessageBoxIcon.Information);
                return;
            }

            Process.Start(new ProcessStartInfo
            {
                FileName = configuration.ProgramPath,
                WorkingDirectory = Path.GetDirectoryName(configuration.ProgramPath)!,
                UseShellExecute = true
            });
        }
        catch (Exception exception)
        {
            MessageBox.Show(
                $"No se puede iniciar la aplicación.\n\n{exception.Message}",
                "scLauncher",
                MessageBoxButtons.OK,
                MessageBoxIcon.Error);
        }
    }
}
