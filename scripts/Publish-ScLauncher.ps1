[CmdletBinding()]
param(
    [string]$Configuration = 'Release',
    [string]$Runtime = 'win-x64',
    [string]$OutputDirectory,
    [string]$TimestampServer,
    [switch]$TrustCertificate
)

$ErrorActionPreference = 'Stop'

$workspaceRoot = Split-Path -Parent $PSScriptRoot
$projectPath = Join-Path $workspaceRoot 'src\scLauncher\scLauncher.csproj'
$signScript = Join-Path $PSScriptRoot 'Sign-LocalBuild.ps1'

if (-not (Test-Path -LiteralPath $projectPath -PathType Leaf)) {
    throw "No se encontró el proyecto: $projectPath"
}

if ([string]::IsNullOrWhiteSpace($OutputDirectory)) {
    $OutputDirectory = Join-Path $workspaceRoot 'dist\scLauncher'
}
elseif (-not [System.IO.Path]::IsPathRooted($OutputDirectory)) {
    $OutputDirectory = Join-Path $workspaceRoot $OutputDirectory
}

$outputDirectory = [System.IO.Path]::GetFullPath($OutputDirectory)
$outputExe = Join-Path $outputDirectory 'scLauncher.exe'
$outputRoot = Split-Path -Parent $outputDirectory
$stagingDirectory = Join-Path $outputRoot ('.scLauncher-publish-' + [guid]::NewGuid().ToString('N'))
$stagingExe = Join-Path $stagingDirectory 'scLauncher.exe'

try {
    New-Item -ItemType Directory -Path $outputRoot -Force | Out-Null
    New-Item -ItemType Directory -Path $stagingDirectory | Out-Null

    & dotnet publish $projectPath --configuration $Configuration --runtime $Runtime --self-contained true --output $stagingDirectory
    if ($LASTEXITCODE -ne 0) {
        throw "dotnet publish falló con código $LASTEXITCODE."
    }

    if (-not (Test-Path -LiteralPath $stagingExe -PathType Leaf)) {
        throw "dotnet publish no generó '$stagingExe'."
    }

    $signParameters = @{ TargetPath = $stagingExe }
    if ($TrustCertificate) {
        $signParameters.TrustCertificate = $true
    }
    if (-not [string]::IsNullOrWhiteSpace($TimestampServer)) {
        $signParameters.TimestampServer = $TimestampServer
    }

    & $signScript @signParameters

    $stagedSignature = Get-AuthenticodeSignature -LiteralPath $stagingExe
    if ($stagedSignature.Status -ne 'Valid') {
        throw "El ejecutable publicado no tiene una firma válida: $($stagedSignature.Status) - $($stagedSignature.StatusMessage)"
    }
    if (-not [string]::IsNullOrWhiteSpace($TimestampServer) -and $null -eq $stagedSignature.TimeStamperCertificate) {
        throw 'El ejecutable publicado no tiene sello de tiempo.'
    }

    New-Item -ItemType Directory -Path $outputDirectory -Force | Out-Null
    $newExe = Join-Path $outputDirectory ('.scLauncher-' + [guid]::NewGuid().ToString('N') + '.exe')
    try {
        Copy-Item -LiteralPath $stagingExe -Destination $newExe
        & icacls $newExe /setintegritylevel Medium | Out-Null
        if ($LASTEXITCODE -ne 0) {
            throw "No se pudo establecer la etiqueta de integridad Media en '$newExe'."
        }

        $newSignature = Get-AuthenticodeSignature -LiteralPath $newExe
        if ($newSignature.Status -ne 'Valid') {
            throw "El ejecutable publicado no tiene una firma válida: $($newSignature.Status) - $($newSignature.StatusMessage)"
        }

        if (Test-Path -LiteralPath $outputExe) {
            try {
                Remove-Item -LiteralPath $outputExe -Force -ErrorAction Stop
            }
            catch {
                throw "No se pudo sustituir '$outputExe'; cierra scLauncher si está en ejecución. $($_.Exception.Message)"
            }
        }

        Move-Item -LiteralPath $newExe -Destination $outputExe -Force
    }
    finally {
        if (Test-Path -LiteralPath $newExe) {
            Remove-Item -LiteralPath $newExe -Force -ErrorAction SilentlyContinue
        }
    }

    $finalSignature = Get-AuthenticodeSignature -LiteralPath $outputExe
    if ($finalSignature.Status -ne 'Valid') {
        throw "El ejecutable final no tiene una firma válida: $($finalSignature.Status) - $($finalSignature.StatusMessage)"
    }
}
finally {
    if (Test-Path -LiteralPath $stagingDirectory) {
        Remove-Item -LiteralPath $stagingDirectory -Recurse -Force -ErrorAction SilentlyContinue
    }
}

$zone = Get-Item -LiteralPath $outputExe -Stream * -ErrorAction SilentlyContinue |
    Where-Object { $_.Stream -eq 'Zone.Identifier' }

Write-Host ''
Write-Host "Publicado: $outputExe"
Write-Host "  SHA256: $((Get-FileHash -LiteralPath $outputExe -Algorithm SHA256).Hash)"
Write-Host "  Firma:  $($finalSignature.Status)"
Write-Host "  Editor: $($finalSignature.SignerCertificate.Subject)"
Write-Host '  Integridad: Media'
if ($null -eq $finalSignature.TimeStamperCertificate) {
    Write-Host '  Sello de tiempo: no'
}
else {
    Write-Host "  Sello de tiempo: $($finalSignature.TimeStamperCertificate.Subject)"
}
if ($null -eq $zone) {
    Write-Host '  Zone.Identifier: no'
}
else {
    Write-Host '  Zone.Identifier: sí (Windows mostrará la advertencia de Abrir archivo)'
}
Write-Host ''
Write-Host 'Este certificado local solo es confiable en este equipo. Para distribuir usa un certificado de CA y sellado de tiempo.'
