<#
.SYNOPSIS
    Prepara el asset de scLauncher para una Release de GitHub.

.DESCRIPTION
    Publica scLauncher en Release/win-x64 como aplicacion autocontenida de
    archivo unico y guarda un unico scLauncher.exe en:
    bin\Deliverables\scLauncher\vX.Y.Z\

    No firma con el certificado local de desarrollo: ese certificado no es de
    confianza en otros equipos. El EXE se sube sin firma para que funcione en
    cualquier Windows x64 sin instalar .NET.

    Tambien genera:
      - release-notes.md con los commits desde la Release anterior.
      - asset-manifest.json para que PublishAsset.ps1 publique exactamente este
        ejecutable.

    No hace commit, push ni crea la Release de GitHub. Eso lo hace
    PublishAsset.ps1.

.PARAMETER Version
    Version X.Y.Z de la entrega. Si se omite, se incrementa el patch de la
    ultima Release/tag vX.Y.Z; si no hay ninguna, se usa 1.0.0.

.PARAMETER Repository
    Repositorio GitHub propietario/repositorio. Si se omite, se deduce del
    remoto origin.

.PARAMETER RepositoryPath
    Ruta raiz del repositorio local. Por defecto se deduce de la ubicacion del
    script (dos carpetas por encima de scripts\release).

.PARAMETER AllowDirty
    Prepara el asset aunque haya cambios sin confirmar. El manifiesto queda
    marcado como Dirty y PublishAsset.ps1 no permitira publicarlo.

.EXAMPLE
    .\GenerateAsset.ps1

.EXAMPLE
    .\GenerateAsset.ps1 -Version 1.2.0
#>
[CmdletBinding()]
param(
    [string]$Version = '',
    [string]$Repository = '',
    [string]$RepositoryPath = '',
    [switch]$AllowDirty
)

$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'ReleaseCommon.ps1')

if ([string]::IsNullOrWhiteSpace($RepositoryPath)) {
    $RepositoryPath = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
}
if (-not (Test-Path -LiteralPath $RepositoryPath -PathType Container)) {
    throw "No existe la carpeta del repositorio: $RepositoryPath"
}
$repoRoot = (Resolve-Path -LiteralPath $RepositoryPath).Path
$projectPath = Join-Path $repoRoot 'src\scLauncher\scLauncher.csproj'
$reportScript = Join-Path $PSScriptRoot 'GenerateReport.ps1'

if (-not (Test-Path -LiteralPath $projectPath -PathType Leaf)) {
    throw "No se encontro el proyecto: $projectPath"
}
if ([string]::IsNullOrWhiteSpace($Repository)) {
    $Repository = Get-GitHubRepository -RepoRoot $repoRoot
}
if ([string]::IsNullOrWhiteSpace($Repository)) {
    throw 'No se ha podido deducir el repositorio de GitHub del remoto origin. Indica -Repository propietario/repositorio.'
}

$branch = (Invoke-Git $repoRoot rev-parse --abbrev-ref HEAD | Select-Object -First 1).Trim()
if ($branch -eq 'HEAD') {
    throw 'Estas en detached HEAD. Cambia a la rama de la entrega antes de generar el asset.'
}
$commit = (Invoke-Git $repoRoot rev-parse HEAD | Select-Object -First 1).Trim()
$status = @(Invoke-Git $repoRoot status --porcelain)
$dirty = (($status -join '').Trim().Length -gt 0)
if ($dirty -and -not $AllowDirty) {
    throw 'Hay cambios sin confirmar. Confirma los cambios antes de generar una entrega publicable, o usa -AllowDirty para preparar una entrega de prueba (no se podra publicar).'
}

$latestTag = Get-LatestReleaseTag -RepoRoot $repoRoot -Repository $Repository
if ([string]::IsNullOrWhiteSpace($Version)) {
    $Version = Get-NextVersion -LatestTag $latestTag
    $previousTag = $latestTag
} else {
    $Version = $Version.Trim()
    if ($Version -match '^v') { $Version = $Version.Substring(1) }
    if ($Version -notmatch '^\d+\.\d+\.\d+$') {
        throw "La version '$Version' no sigue el formato X.Y.Z."
    }
    $previousTag = Get-LatestReleaseTag -RepoRoot $repoRoot -Repository $Repository -ExcludeTag "v$Version"
}
$releaseTag = "v$Version"

if (Test-GitRevision -RepoRoot $repoRoot -Revision "refs/tags/$releaseTag") {
    $tagCommit = (Invoke-Git $repoRoot rev-parse "$releaseTag^{commit}" | Select-Object -First 1).Trim()
    if ($tagCommit -ne $commit) {
        throw "El tag '$releaseTag' ya existe en el commit $tagCommit. Usa otra version con -Version."
    }
}

$deliverableRoot = Join-Path $repoRoot 'bin\Deliverables\scLauncher'
$deliverableDir = Join-Path $deliverableRoot $releaseTag
$staging = Join-Path ([System.IO.Path]::GetTempPath()) ('scLauncher-asset-' + [guid]::NewGuid().ToString('N'))
$assetName = 'scLauncher.exe'
$assetPath = Join-Path $deliverableDir $assetName
$notesPath = Join-Path $deliverableDir 'release-notes.md'
$manifestPath = Join-Path $deliverableDir 'asset-manifest.json'

try {
    New-Item -ItemType Directory -Path $staging -Force | Out-Null

    Write-Host "Publicando scLauncher en $staging..."
    & dotnet publish $projectPath --configuration Release --runtime win-x64 --self-contained true --output $staging -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true
    if ($LASTEXITCODE -ne 0) {
        throw "dotnet publish fallo con codigo $LASTEXITCODE."
    }

    $stagedExe = Join-Path $staging $assetName
    if (-not (Test-Path -LiteralPath $stagedExe -PathType Leaf)) {
        throw "dotnet publish no genero '$stagedExe'."
    }

    New-Item -ItemType Directory -Path $deliverableRoot -Force | Out-Null
    if (Test-Path -LiteralPath $deliverableDir) {
        Remove-Item -LiteralPath $deliverableDir -Recurse -Force
    }
    New-Item -ItemType Directory -Path $deliverableDir -Force | Out-Null
    Copy-Item -LiteralPath $stagedExe -Destination $assetPath

    $assetHash = (Get-FileHash -LiteralPath $assetPath -Algorithm SHA256).Hash
    $assetSize = (Get-Item -LiteralPath $assetPath).Length

    & $reportScript -FromTag $previousTag -ToRef $commit -ReleaseTag $releaseTag -AssetFileName $assetName -AssetSha256 $assetHash -Repository $Repository -OutputPath $notesPath -RepositoryPath $repoRoot
    if ($dirty) {
        Add-Content -LiteralPath $notesPath -Value "`r`n> AVISO: esta entrega se ha preparado con cambios sin confirmar y no debe publicarse." -Encoding UTF8
    }

    $manifest = [ordered]@{
        Repository = $Repository
        Branch = $branch
        ReleaseTag = $releaseTag
        ReleaseTitle = "scLauncher $releaseTag"
        Version = $Version
        Commit = $commit
        Dirty = $dirty
        AssetPath = $assetPath
        AssetFileName = $assetName
        AssetSha256 = $assetHash
        AssetSize = $assetSize
        ReleaseNotes = $notesPath
        PreviousReleaseTag = $previousTag
        GeneratedAtUtc = (Get-Date).ToUniversalTime().ToString('o')
    }
    $manifest | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $manifestPath -Encoding UTF8

    Write-Host ''
    Write-Host 'Asset preparado:' -ForegroundColor Green
    Write-Host "  Release   : $releaseTag"
    Write-Host "  Commit    : $commit$(if ($dirty) { ' (dirty)' } else { '' })"
    Write-Host "  Asset     : $assetPath"
    Write-Host "  Tamano    : $assetSize bytes"
    Write-Host "  SHA-256   : $assetHash"
    Write-Host "  Notas     : $notesPath"
    Write-Host "  Manifiesto: $manifestPath"
    Write-Host "  Anterior  : $(if ($previousTag) { $previousTag } else { '(no hay)' })"
    Write-Host ''
    Write-Host 'No se ha hecho commit, push ni Release.' -ForegroundColor Yellow
    Write-Host 'Cuando quieras publicar esta entrega, ejecuta PublishAsset.cmd.' -ForegroundColor Yellow
} finally {
    if (Test-Path -LiteralPath $staging) {
        Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue
    }
}
