<#
.SYNOPSIS
    Publica en GitHub el asset preparado por GenerateAsset.ps1: crea el tag
    vX.Y.Z, la Release (si no existe) y sube scLauncher.exe como asset.

.DESCRIPTION
    Lee el manifiesto de la ultima entrega preparada y exige que el commit, el
    asset y su SHA-256 sigan siendo exactamente los generados. No hace commit ni
    modifica el arbol de trabajo.

    El asset es un unico scLauncher.exe autocontenido (no requiere .NET). No se
    firma con el certificado local de desarrollo porque ese certificado no es de
    confianza en otros equipos.

    Si GitHub CLI no esta instalada, intenta instalarla con winget. Si no hay
    sesion de GitHub, abre el acceso web de gh una sola vez.

.PARAMETER ManifestPath
    Manifiesto a publicar. Si se omite, usa el manifiesto mas reciente de
    bin\Deliverables\scLauncher.

.PARAMETER RepositoryPath
    Ruta raiz del repositorio local. Por defecto se deduce de la ubicacion del
    script (dos carpetas por encima de scripts\release).

.PARAMETER DryRun
    Valida el manifiesto y muestra lo que se publicaria, sin crear el tag ni la
    Release ni modificar GitHub.

.EXAMPLE
    .\PublishAsset.ps1

.EXAMPLE
    .\PublishAsset.ps1 -ManifestPath .\bin\Deliverables\scLauncher\v1.0.0\asset-manifest.json
#>
[CmdletBinding()]
param(
    [string]$ManifestPath = '',
    [string]$RepositoryPath = '',
    [switch]$DryRun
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

function Ensure-GitHubCli {
    $ghCommand = Get-Command gh -ErrorAction SilentlyContinue
    if (-not $ghCommand) {
        $winget = Get-Command winget -ErrorAction SilentlyContinue
        if (-not $winget) {
            throw 'No se encontro GitHub CLI (gh) ni winget para instalarla. Instala GitHub CLI y vuelve a ejecutar este script.'
        }

        Write-Host 'GitHub CLI no esta instalada. Se instalara ahora mediante winget...' -ForegroundColor Yellow
        & winget install --id GitHub.cli -e --source winget --accept-package-agreements --accept-source-agreements
        if ($LASTEXITCODE -ne 0) {
            throw 'No se pudo instalar GitHub CLI mediante winget.'
        }

        $ghCommand = Get-Command gh -ErrorAction SilentlyContinue
        if (-not $ghCommand) {
            throw 'GitHub CLI se ha instalado, pero Windows aun no la ve en PATH. Cierra esta ventana y vuelve a ejecutar PublishAsset.cmd.'
        }
    }

    & gh auth status --hostname github.com 2>$null
    if ($LASTEXITCODE -ne 0) {
        Write-Host 'Se abrira GitHub para iniciar sesion. Es necesario una sola vez.' -ForegroundColor Yellow
        & gh auth login --hostname github.com --git-protocol https --web
        if ($LASTEXITCODE -ne 0) {
            throw 'No se completo la autenticacion de GitHub CLI.'
        }
        & gh auth status --hostname github.com 2>$null
        if ($LASTEXITCODE -ne 0) {
            throw 'GitHub CLI no quedo autenticada.'
        }
    }
}

if (-not [string]::IsNullOrWhiteSpace($ManifestPath)) {
    if (-not (Test-Path -LiteralPath $ManifestPath -PathType Leaf)) {
        throw "No existe el manifiesto indicado: $ManifestPath"
    }
    $manifestFile = Get-Item -LiteralPath $ManifestPath
    $manifest = Get-Content -LiteralPath $manifestFile.FullName -Raw | ConvertFrom-Json
    $manifestPath = $manifestFile.FullName
} else {
    $manifestRoot = Join-Path $repoRoot 'bin\Deliverables\scLauncher'
    $candidates = @()
    if (Test-Path -LiteralPath $manifestRoot) {
        $candidates = @(Get-ChildItem -LiteralPath $manifestRoot -Filter 'asset-manifest.json' -File -Recurse -ErrorAction SilentlyContinue | ForEach-Object {
            try {
                $data = Get-Content -LiteralPath $_.FullName -Raw | ConvertFrom-Json
                [PSCustomObject]@{ Path = $_.FullName; Data = $data }
            } catch {
                Write-Warning "Se ignora un manifiesto invalido: $($_.FullName)"
            }
        })
    }
    if ($candidates.Count -eq 0) {
        throw 'No hay ningun asset preparado. Ejecuta GenerateAsset.cmd antes de publicar.'
    }
    $selected = $candidates | Sort-Object { [string]$_.Data.GeneratedAtUtc } -Descending | Select-Object -First 1
    $manifestPath = $selected.Path
    $manifest = $selected.Data
}

$branch = (Invoke-Git $repoRoot rev-parse --abbrev-ref HEAD | Select-Object -First 1).Trim()
if ($branch -eq 'HEAD') {
    throw 'Estas en detached HEAD. Cambia a la rama de la entrega antes de publicar.'
}
$commit = (Invoke-Git $repoRoot rev-parse HEAD | Select-Object -First 1).Trim()
$status = @(Invoke-Git $repoRoot status --porcelain)
if ((($status -join '').Trim()).Length -gt 0) {
    throw 'Hay cambios sin confirmar. Confirma o descarta todos los cambios antes de publicar.'
}
if ([string]$manifest.Commit -ne $commit) {
    throw "El asset fue generado para el commit $($manifest.Commit), pero la rama actual esta en $commit. Ejecuta GenerateAsset.cmd de nuevo."
}
if ([string]$manifest.Branch -ne $branch) {
    throw "El asset fue generado en la rama '$($manifest.Branch)', pero la rama actual es '$branch'. Vuelve a generar el asset."
}
if ($manifest.Dirty) {
    throw 'El asset se preparo con cambios sin confirmar. Genera una entrega nueva con el arbol limpio.'
}

$repository = [string]$manifest.Repository
$releaseTag = [string]$manifest.ReleaseTag
$releaseTitle = [string]$manifest.ReleaseTitle
$assetPath = [string]$manifest.AssetPath
$assetName = [string]$manifest.AssetFileName
$assetSha256 = [string]$manifest.AssetSha256
$notesPath = [string]$manifest.ReleaseNotes

if ([string]::IsNullOrWhiteSpace($repository)) {
    throw 'El manifiesto no indica el repositorio de GitHub.'
}
if ([string]::IsNullOrWhiteSpace($releaseTag)) {
    throw 'El manifiesto no indica el tag de la Release.'
}
if (-not (Test-Path -LiteralPath $assetPath -PathType Leaf)) {
    throw "No existe el asset indicado por el manifiesto: $assetPath"
}
if (-not (Test-Path -LiteralPath $notesPath -PathType Leaf)) {
    throw "No existen las notas indicadas por el manifiesto: $notesPath"
}

$actualHash = (Get-FileHash -LiteralPath $assetPath -Algorithm SHA256).Hash
if ($actualHash -ne $assetSha256) {
    throw "El SHA-256 del asset no coincide con el manifiesto. Ejecuta GenerateAsset.cmd de nuevo."
}

$localTag = & git -C $repoRoot rev-parse -q --verify "refs/tags/$releaseTag^{commit}" 2>$null
if ($LASTEXITCODE -eq 0) {
    $localTagCommit = "$localTag".Trim()
    if ($localTagCommit -ne $commit) {
        throw "El tag local '$releaseTag' apunta al commit $localTagCommit y la entrega es del commit $commit. Usa otra version con -Version."
    }
}

if ($DryRun) {
    Write-Host ''
    Write-Host 'Dry run: no se modifica el tag, la Release ni GitHub.' -ForegroundColor Yellow
    Write-Host "  Repositorio: $repository"
    Write-Host "  Tag        : $releaseTag"
    Write-Host "  Commit     : $commit"
    Write-Host "  Asset      : $assetPath"
    Write-Host "  SHA-256    : $actualHash"
    Write-Host "  Notas      : $notesPath"
    Write-Host ''
    return
}

Ensure-GitHubCli

& git -C $repoRoot rev-parse -q --verify "refs/tags/$releaseTag^{commit}" *> $null
if ($LASTEXITCODE -ne 0) {
    & git -C $repoRoot tag $releaseTag $commit
    if ($LASTEXITCODE -ne 0) {
        throw "No se pudo crear el tag local '$releaseTag'."
    }
}

Write-Host "Publicando el tag $releaseTag en GitHub..." -ForegroundColor Yellow
& git -C $repoRoot push origin "refs/tags/$releaseTag"
if ($LASTEXITCODE -ne 0) {
    throw "No se pudo publicar el tag '$releaseTag'. Comprueba que no exista ya en origin apuntando a otro commit."
}

$releaseTags = & gh release list --repo $repository --limit 100 --json tagName --jq '.[].tagName' 2>$null
if ($LASTEXITCODE -ne 0) {
    throw 'No se pudo consultar las Releases de GitHub.'
}
$releaseExists = @($releaseTags | ForEach-Object { "$_".Trim() }) -contains $releaseTag

if ($releaseExists) {
    Write-Host "Actualizando la Release '$releaseTag' y sustituyendo el asset..." -ForegroundColor Yellow
    & gh release edit $releaseTag --repo $repository --title $releaseTitle --notes-file $notesPath
    if ($LASTEXITCODE -ne 0) {
        throw 'GitHub no pudo actualizar la Release existente.'
    }

    & gh release upload $releaseTag $assetPath --repo $repository --clobber
    if ($LASTEXITCODE -ne 0) {
        throw 'GitHub no pudo publicar el asset en la Release.'
    }
} else {
    Write-Host "Creando la Release '$releaseTag'..." -ForegroundColor Yellow
    & gh release create $releaseTag $assetPath --repo $repository --verify-tag --title $releaseTitle --notes-file $notesPath
    if ($LASTEXITCODE -ne 0) {
        throw 'GitHub no pudo crear la Release.'
    }
}

$releaseUrl = (& gh release view $releaseTag --repo $repository --json url --jq '.url' 2>$null | Select-Object -First 1)
$releaseUrl = "$releaseUrl".Trim()

Write-Host ''
Write-Host 'Asset publicado correctamente:' -ForegroundColor Green
Write-Host "  $releaseUrl"
Write-Host "  Asset     : $assetName"
Write-Host "  SHA-256   : $actualHash"
Write-Host "  Commit    : $commit"
Write-Host "  Manifiesto: $manifestPath"
Write-Host ''
