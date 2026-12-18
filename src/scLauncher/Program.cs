namespace ScAccessControl.Launcher;

internal static class Program
{
    [STAThread]
    private static void Main()
    {
        ApplicationConfiguration.Initialize();
        MessageBox.Show(
            "scLauncher está preparado. La comprobación de mantenimiento se incorporará en la siguiente etapa.",
            "scLauncher",
            MessageBoxButtons.OK,
            MessageBoxIcon.Information);
    }
}
