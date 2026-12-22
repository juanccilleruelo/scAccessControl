<#
.SYNOPSIS
    Genera las notas Markdown de la Release de scLauncher con las novedades
    introducidas desde el ultimo asset publicado.

.DESCRIPTION
    Toma como base la ultima Release de GitHub (o, si no hay gh disponible, el
    ultimo tag local vX.Y.Z) y lista los commits desde esa referencia hasta la
    entrega actual. El resultado se usa como notas de la Release de GitHub.

    Si no existe una entrega anterior, incluye todo el historial disponible.
    Tambien anade la seccion de uso del ejecutable descargado.

.PARAMETER FromTag
    Tag de referencia. Si se omite, se busca la ultima Release/tag.

.PARAMETER ToRef
    Commit o referencia final. Por defecto HEAD.

.PARAMETER ReleaseTag
    Tag de la nueva entrega. Se usa para no tomarse a si mismo como referencia
    anterior y para incluirlo en las notas.

.PARAMETER AssetFileName
    Nombre del ejecutable que se publica.

.PARAMETER AssetSha256
    SHA-256 del ejecutable. Si se indica, se incluye en las notas.

.PARAMETER Repository
    Repositorio GitHub en formato propietario/repositorio. Si se omite, se deduce
    del remoto origin.

.PARAMETER RepositoryPath
    Ruta raiz del repositorio local. Por defecto se deduce de la ubicacion del
    script (dos carpetas por encima de scripts\release).

.PARAMETER OutputPath
    Archivo Markdown de salida. Por defecto:
    bin\Deliverables\scLauncher\release-notes.md

.EXAMPLE
    .\GenerateReport.ps1
#>
[CmdletBinding()]
param(
    [string]$FromTag = '',
    [string]$ToRef = 'HEAD',
    [string]$ReleaseTag = '',
    [string]$AssetFileName = 'scLauncher.exe',
    [string]$AssetSha256 = '',
    [string]$Repository = '',
    [string]$RepositoryPath = '',
    [string]$OutputPath = ''
)

$ErrorActionPreference = 'Stop'

try {
    $OutputEncoding = [System.Text.Encoding]::UTF8
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
} catch {
}

. (Join-Path $PSScriptRoot 'ReleaseCommon.ps1')

if ([string]::IsNullOrWhiteSpace($RepositoryPath)) {
    $RepositoryPath = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
}
if (-not (Test-Path -LiteralPath $RepositoryPath -PathType Container)) {
    throw "No existe la carpeta del repositorio: $RepositoryPath"
}
$repoRoot = (Resolve-Path -LiteralPath $RepositoryPath).Path

if ([string]::IsNullOrWhiteSpace($Repository)) {
    $Repository = Get-GitHubRepository -RepoRoot $repoRoot
}

$baseTag = $FromTag
if ([string]::IsNullOrWhiteSpace($baseTag)) {
    $baseTag = Get-LatestReleaseTag -RepoRoot $repoRoot -Repository $Repository -ExcludeTag $ReleaseTag -MergedRef $ToRef
}

if (-not [string]::IsNullOrWhiteSpace($baseTag)) {
    if (-not (Test-GitRevision -RepoRoot $repoRoot -Revision $baseTag)) {
        & git -C $repoRoot fetch --tags --quiet origin 2>$null
        if (-not (Test-GitRevision -RepoRoot $repoRoot -Revision $baseTag)) {
            throw "No se encuentra el tag '$baseTag' en local. Ejecuta 'git fetch --tags origin' y vuelve a intentarlo."
        }
    }

    & git -C $repoRoot merge-base --is-ancestor $baseTag $ToRef 2>$null
    if ($LASTEXITCODE -ne 0) {
        throw "El tag '$baseTag' no es ancestro de '$ToRef'. No se pueden calcular las novedades."
    }
}

$range = if ($baseTag) { "$baseTag..$ToRef" } else { $ToRef }
$rawCommits = & git -C $repoRoot log $range --reverse --format='%H%x09%h%x09%s%x09%an%x09%ad' --date=short --encoding=UTF-8 2>$null
if ($LASTEXITCODE -ne 0) {
    throw "No se pudo leer el historial de Git para el rango '$range'."
}

$commits = @()
foreach ($line in @($rawCommits)) {
    $text = "$line"
    if ([string]::IsNullOrWhiteSpace($text)) { continue }
    $parts = $text -split "`t", 5
    if ($parts.Count -lt 5) { continue }
    $commits += [PSCustomObject]@{
        FullHash = $parts[0]
        ShortHash = $parts[1]
        Subject = $parts[2]
        Author = $parts[3]
        Date = $parts[4]
    }
}

if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $OutputPath = Join-Path $repoRoot 'bin\Deliverables\scLauncher\release-notes.md'
}
$OutputPath = [System.IO.Path]::GetFullPath($OutputPath)
$outputDirectory = Split-Path -Parent $OutputPath
if (-not [string]::IsNullOrWhiteSpace($outputDirectory)) {
    New-Item -ItemType Directory -Path $outputDirectory -Force | Out-Null
}

$repoUrl = if ($Repository) { "https://github.com/$Repository" } else { $null }
$lines = New-Object System.Collections.Generic.List[string]
$lines.Add('## Novedades')
$lines.Add('')
if ($baseTag) {
    $lines.Add(('Cambios desde `{0}`:' -f $baseTag))
} else {
    $lines.Add('Primera entrega publicada:')
}
$lines.Add('')

if ($commits.Count -eq 0) {
    $lines.Add('- No hay cambios de código desde la entrega anterior.')
} else {
    foreach ($commit in $commits) {
        $subject = $commit.Subject
        if ([string]::IsNullOrWhiteSpace($subject)) { $subject = '(sin descripción)' }
        if ($repoUrl) {
            $lines.Add(('- {0} ([`{1}`]({2}/commit/{3})) - {4}, {5}' -f $subject, $commit.ShortHash, $repoUrl, $commit.FullHash, $commit.Author, $commit.Date))
        } else {
            $lines.Add(('- {0} (`{1}`) - {2}, {3}' -f $subject, $commit.ShortHash, $commit.Author, $commit.Date))
        }
    }
}
$lines.Add('')

if ($baseTag -and $repoUrl) {
    $lines.Add(("[Ver todos los cambios]({0}/compare/{1}...{2})" -f $repoUrl, $baseTag, $ToRef))
    $lines.Add('')
}

$lines.Add('## Artefacto')
$lines.Add('')
if ($ReleaseTag) {
    $lines.Add(('- Versión: `{0}`' -f $ReleaseTag))
}
$lines.Add(('- Archivo: `{0}`' -f $AssetFileName))
if (-not [string]::IsNullOrWhiteSpace($AssetSha256)) {
    $lines.Add(('- SHA-256: `{0}`' -f $AssetSha256))
}
$lines.Add('- Requisitos: Windows 10/11 x64 compatible con .NET 10. No requiere .NET instalado.')
$lines.Add('')
$lines.Add('## Uso')
$lines.Add('')
$lines.Add(('1. Descarga `{0}` y ejecútalo en Windows 10/11 x64 compatible con .NET 10.' -f $AssetFileName))
$lines.Add('2. Ejecútalo desde una carpeta con permisos de escritura: en el primer arranque crea `scLauncher.ini` junto al ejecutable.')
$lines.Add('3. Edita `Program` con la ruta completa de la aplicación que quieras iniciar.')
$lines.Add('4. Usa `Active=N` para mostrar el aviso de mantenimiento y `Active=Y` para volver a iniciar la aplicación.')
$lines.Add('')
$lines.Add('> Windows puede mostrar un aviso de SmartScreen la primera vez porque el ejecutable se descarga de Internet y no lleva firma de una autoridad certificadora. Es un control de Windows, no una dependencia de .NET: pulsa "Más información" y después "Ejecutar de todos modos".')
$lines.Add('')

$text = ($lines -join "`r`n")
[System.IO.File]::WriteAllText($OutputPath, $text, (New-Object System.Text.UTF8Encoding($false)))

Write-Host "Notas generadas: $OutputPath"
if ($baseTag) {
    Write-Host "Cambios desde: $baseTag"
} else {
    Write-Host 'Primera entrega: no hay asset anterior.'
}
Write-Host "Commits incluidos: $($commits.Count)"
