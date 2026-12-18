using Xunit;

namespace ScAccessControl.Core.Tests;

public sealed class AssemblyMarkerTests
{
    [Fact]
    public void Shared_library_is_available()
    {
        Assert.NotNull(typeof(AssemblyMarker));
    }

    [Fact]
    public void Missing_ini_is_created_with_active_default_and_program()
    {
        using var directory = new TemporaryDirectory();
        var iniPath = Path.Combine(directory.Path, "scLauncher.ini");
        var programPath = CreateProgramFile(directory.Path);

        var configuration = new LauncherConfigurationService().LoadOrCreate(iniPath, programPath);

        Assert.True(configuration.IsActive);
        Assert.Equal(Path.GetFullPath(programPath), configuration.ProgramPath);
        Assert.Contains("; Active:", File.ReadAllText(iniPath));
        Assert.Contains("Active=Y", File.ReadAllText(iniPath));
        Assert.Contains("; Program:", File.ReadAllText(iniPath));
        Assert.Contains($"Program={Path.GetFullPath(programPath)}", File.ReadAllText(iniPath));
    }

    [Fact]
    public void Valid_disabled_ini_is_preserved()
    {
        using var directory = new TemporaryDirectory();
        var iniPath = Path.Combine(directory.Path, "scLauncher.ini");
        var programPath = CreateProgramFile(directory.Path);
        File.WriteAllText(iniPath, $"Active=N{Environment.NewLine}Program={programPath}{Environment.NewLine}");

        var configuration = new LauncherConfigurationService().LoadOrCreate(iniPath, programPath);

        Assert.False(configuration.IsActive);
        Assert.Equal(Path.GetFullPath(programPath), configuration.ProgramPath);
    }

    [Fact]
    public void Invalid_ini_is_corrected_with_safe_defaults()
    {
        using var directory = new TemporaryDirectory();
        var iniPath = Path.Combine(directory.Path, "scLauncher.ini");
        var programPath = CreateProgramFile(directory.Path);
        File.WriteAllText(iniPath, "Active=maybe\nProgram=not-a-full-path.exe\n");

        var configuration = new LauncherConfigurationService().LoadOrCreate(iniPath, programPath);

        Assert.True(configuration.IsActive);
        Assert.Equal(Path.GetFullPath(programPath), configuration.ProgramPath);
        Assert.Contains("Active=Y", File.ReadAllText(iniPath));
        Assert.Contains($"Program={Path.GetFullPath(programPath)}", File.ReadAllText(iniPath));
    }

    private static string CreateProgramFile(string directory)
    {
        var programPath = Path.Combine(directory, "program.exe");
        File.WriteAllText(programPath, string.Empty);
        return programPath;
    }

    private sealed class TemporaryDirectory : IDisposable
    {
        public TemporaryDirectory()
        {
            Path = System.IO.Path.Combine(System.IO.Path.GetTempPath(), Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(Path);
        }

        public string Path { get; }

        public void Dispose()
        {
            Directory.Delete(Path, recursive: true);
        }
    }
}
