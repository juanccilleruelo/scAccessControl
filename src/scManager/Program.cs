namespace ScAccessControl.Manager;

internal static class Program
{
    [STAThread]
    private static void Main()
    {
        ApplicationConfiguration.Initialize();
        MessageBox.Show(
            "scManager está preparado. La consola administrativa se incorporará en etapas posteriores.",
            "scManager",
            MessageBoxButtons.OK,
            MessageBoxIcon.Information);
    }
}
