using System.Runtime.InteropServices;

namespace ScAccessControl.Launcher;

/// <summary>
/// Sincroniza el icono de los accesos directos locales de scLauncher con el
/// ejecutable configurado en Program.
/// </summary>
internal static class ShortcutIconUpdater
{
    private const int ShcneUpdateItem = 0x00002000;
    private const uint ShcnfPathW = 0x0005;

    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    private static extern void SHChangeNotify(int wEventId, uint uFlags, string dwItem1, nint dwItem2);

    public static bool UpdateLocalShortcuts(string programPath)
    {
        var currentExe = Environment.ProcessPath;
        if (string.IsNullOrWhiteSpace(currentExe))
        {
            return false;
        }

        var currentExePath = Path.GetFullPath(currentExe);
        var desiredIconLocation = $"{Path.GetFullPath(programPath)},0";
        var shellType = Type.GetTypeFromProgID("WScript.Shell");
        if (shellType is null)
        {
            return false;
        }

        var changed = false;
        dynamic? shell = null;
        try
        {
            shell = Activator.CreateInstance(shellType);
            if (shell is null)
            {
                return false;
            }

            foreach (var shortcutPath in Directory.EnumerateFiles(
                         AppContext.BaseDirectory,
                         "*.lnk",
                         SearchOption.TopDirectoryOnly))
            {
                if (UpdateShortcut(shell, shortcutPath, currentExePath, desiredIconLocation))
                {
                    changed = true;
                }
            }
        }
        catch
        {
            // La actualización del icono es opcional y no debe impedir el arranque.
        }
        finally
        {
            if (shell is not null)
            {
                Marshal.FinalReleaseComObject(shell);
            }
        }

        return changed;
    }

    private static bool UpdateShortcut(
        dynamic shell,
        string shortcutPath,
        string currentExePath,
        string desiredIconLocation)
    {
        dynamic? shortcut = null;
        try
        {
            shortcut = shell.CreateShortcut(shortcutPath);
            if (shortcut is null)
            {
                return false;
            }

            var targetPath = shortcut.TargetPath as string;
            if (string.IsNullOrWhiteSpace(targetPath))
            {
                return false;
            }

            string resolvedTarget;
            try
            {
                resolvedTarget = Path.GetFullPath(targetPath);
            }
            catch
            {
                return false;
            }

            if (!string.Equals(resolvedTarget, currentExePath, StringComparison.OrdinalIgnoreCase))
            {
                return false;
            }

            var currentIconLocation = shortcut.IconLocation as string;
            if (string.Equals(currentIconLocation, desiredIconLocation, StringComparison.OrdinalIgnoreCase))
            {
                return false;
            }

            shortcut.IconLocation = desiredIconLocation;
            shortcut.Save();
            SHChangeNotify(ShcneUpdateItem, ShcnfPathW, shortcutPath, 0);
            return true;
        }
        catch
        {
            // Un acceso directo inválido o sin permisos se ignora.
            return false;
        }
        finally
        {
            if (shortcut is not null)
            {
                Marshal.FinalReleaseComObject(shortcut);
            }
        }
    }
}
