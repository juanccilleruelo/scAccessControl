using System.Text;

namespace ScAccessControl.Core;

/// <summary>
/// Configuración mínima que usa scLauncher para decidir si inicia el programa objetivo.
/// </summary>
public sealed record LauncherConfiguration(bool IsActive, string ProgramPath, string AvailabilityText);

/// <summary>
/// Lee, valida y crea el archivo INI mínimo de scLauncher.
/// </summary>
public sealed class LauncherConfigurationService
{
    public const string ActiveKey = "Active";
    public const string ProgramKey = "Program";
    public const string AvailabilityKey = "Availability";
    private const string LegacyAvailabilityKey = "Disponibility";
    public const string DefaultAvailabilityText = "en breve";

    public LauncherConfiguration LoadOrCreate(string iniPath, string defaultProgramPath)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(iniPath);
        ArgumentException.ThrowIfNullOrWhiteSpace(defaultProgramPath);

        var defaultProgram = NormalizeExistingProgramPath(defaultProgramPath)
            ?? throw new InvalidOperationException("El programa predeterminado de scLauncher no existe.");

        if (!File.Exists(iniPath))
        {
            var createdConfiguration = new LauncherConfiguration(true, defaultProgram, DefaultAvailabilityText);
            WriteConfiguration(iniPath, createdConfiguration);
            return createdConfiguration;
        }

        var values = ReadValues(iniPath);
        var hasValidActiveValue = TryReadActiveValue(values, out var isActive);
        var hasValidProgramValue = TryReadProgramPath(values, out var programPath);
        var hasValidAvailabilityText = TryReadAvailabilityText(values, AvailabilityKey, out var availabilityText);
        var usesLegacyAvailabilityKey = !hasValidAvailabilityText
            && TryReadAvailabilityText(values, LegacyAvailabilityKey, out availabilityText);
        hasValidAvailabilityText |= usesLegacyAvailabilityKey;

        var configuration = new LauncherConfiguration(
            hasValidActiveValue ? isActive : true,
            hasValidProgramValue ? programPath : defaultProgram,
            hasValidAvailabilityText ? availabilityText : DefaultAvailabilityText);

        if (!hasValidActiveValue || !hasValidProgramValue || !hasValidAvailabilityText || usesLegacyAvailabilityKey)
        {
            WriteConfiguration(iniPath, configuration);
        }

        return configuration;
    }

    private static Dictionary<string, string> ReadValues(string iniPath)
    {
        var values = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);

        foreach (var rawLine in File.ReadLines(iniPath))
        {
            var line = rawLine.Trim();
            if (string.IsNullOrEmpty(line) || line.StartsWith(';') || line.StartsWith('#'))
            {
                continue;
            }

            var separatorIndex = line.IndexOf('=');
            if (separatorIndex <= 0)
            {
                continue;
            }

            var key = line[..separatorIndex].Trim();
            var value = line[(separatorIndex + 1)..].Trim();
            values[key] = value;
        }

        return values;
    }

    private static bool TryReadActiveValue(
        IReadOnlyDictionary<string, string> values,
        out bool isActive)
    {
        isActive = false;
        if (!values.TryGetValue(ActiveKey, out var value))
        {
            return false;
        }

        if (string.Equals(value, "Y", StringComparison.OrdinalIgnoreCase))
        {
            isActive = true;
            return true;
        }

        return string.Equals(value, "N", StringComparison.OrdinalIgnoreCase);
    }

    private static bool TryReadProgramPath(
        IReadOnlyDictionary<string, string> values,
        out string programPath)
    {
        programPath = string.Empty;
        return values.TryGetValue(ProgramKey, out var value)
            && (programPath = NormalizeExistingProgramPath(value) ?? string.Empty).Length > 0;
    }

    private static bool TryReadAvailabilityText(
        IReadOnlyDictionary<string, string> values,
        string key,
        out string availabilityText)
    {
        availabilityText = string.Empty;
        return values.TryGetValue(key, out var value)
            && !string.IsNullOrWhiteSpace(value)
            && (availabilityText = value.Trim()).Length > 0;
    }

    private static string? NormalizeExistingProgramPath(string value)
    {
        var candidate = value.Trim().Trim('"');
        if (!Path.IsPathFullyQualified(candidate) || !File.Exists(candidate))
        {
            return null;
        }

        return Path.GetFullPath(candidate);
    }

    private static void WriteConfiguration(string iniPath, LauncherConfiguration configuration)
    {
        var directory = Path.GetDirectoryName(iniPath);
        if (string.IsNullOrWhiteSpace(directory))
        {
            throw new InvalidOperationException("La ruta del archivo INI debe incluir un directorio.");
        }

        Directory.CreateDirectory(directory);

        var content = string.Join(
            Environment.NewLine,
            "; Active: Y permite iniciar Program. N bloquea el acceso por mantenimiento.",
            $"{ActiveKey}={(configuration.IsActive ? "Y" : "N")}",
            "; Program: ruta completa del programa que se iniciará cuando Active=Y.",
            $"{ProgramKey}={configuration.ProgramPath}",
            "; Availability: texto que se muestra durante el mantenimiento.",
            $"{AvailabilityKey}={configuration.AvailabilityText}",
            string.Empty);

        var temporaryPath = Path.Combine(directory, $".{Path.GetFileName(iniPath)}.{Guid.NewGuid():N}.tmp");
        File.WriteAllText(temporaryPath, content, new UTF8Encoding(encoderShouldEmitUTF8Identifier: false));

        try
        {
            File.Move(temporaryPath, iniPath, overwrite: true);
        }
        finally
        {
            if (File.Exists(temporaryPath))
            {
                File.Delete(temporaryPath);
            }
        }
    }
}
