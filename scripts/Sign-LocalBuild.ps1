[CmdletBinding()]
param(
    [switch]$TrustCertificate,
    [string]$TargetPath,
    [string]$TimestampServer
)

$ErrorActionPreference = 'Stop'

$subject = 'CN=scAccessControl Development'
$personalStore = [System.Security.Cryptography.X509Certificates.X509Store]::new(
    'My',
    [System.Security.Cryptography.X509Certificates.StoreLocation]::CurrentUser)
$personalStore.Open([System.Security.Cryptography.X509Certificates.OpenFlags]::ReadOnly)

try {
    $certificate = $personalStore.Certificates |
        Where-Object { $_.Subject -eq $subject -and $_.HasPrivateKey } |
        Sort-Object NotAfter -Descending |
        Select-Object -First 1
}
finally {
    $personalStore.Close()
}

if ($null -eq $certificate) {
    $certificate = New-SelfSignedCertificate `
        -Type CodeSigningCert `
        -Subject $subject `
        -CertStoreLocation 'Cert:\CurrentUser\My' `
        -KeyAlgorithm RSA `
        -KeyLength 3072 `
        -HashAlgorithm SHA256 `
        -KeyExportPolicy NonExportable `
        -NotAfter (Get-Date).AddYears(2)
}

if ($TrustCertificate) {
    foreach ($storeName in @('Root', 'TrustedPublisher')) {
        $store = [System.Security.Cryptography.X509Certificates.X509Store]::new(
            $storeName,
            [System.Security.Cryptography.X509Certificates.StoreLocation]::CurrentUser)
        $store.Open([System.Security.Cryptography.X509Certificates.OpenFlags]::ReadWrite)

        try {
            $alreadyTrusted = $store.Certificates |
                Where-Object { $_.Thumbprint -eq $certificate.Thumbprint } |
                Select-Object -First 1

            if ($null -eq $alreadyTrusted) {
                $store.Add($certificate)
            }
        }
        finally {
            $store.Close()
        }
    }
}

if ([string]::IsNullOrWhiteSpace($TargetPath)) {
    $workspaceRoot = Split-Path -Parent $PSScriptRoot
    $targets = @(
        (Join-Path $workspaceRoot 'src\scLauncher\bin\Debug\net10.0-windows\win-x64\scLauncher.exe'),
        (Join-Path $workspaceRoot 'src\scLauncher\bin\Release\net10.0-windows\win-x64\scLauncher.exe'),
        (Join-Path $workspaceRoot 'src\scLauncher\bin\Release\net10.0-windows\win-x64\publish\scLauncher.exe'),
        (Join-Path $workspaceRoot 'dist\scLauncher\scLauncher.exe')
    ) | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf }
}
else {
    $targets = @($TargetPath) | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf }
}

if ($targets.Count -eq 0) {
    throw 'No se encontró ningún ejecutable de scLauncher para firmar. Compile o publique el proyecto primero.'
}

foreach ($target in $targets) {
    $zone = Get-Item -LiteralPath $target -Stream * -ErrorAction SilentlyContinue |
        Where-Object { $_.Stream -eq 'Zone.Identifier' }
    if ($null -ne $zone) {
        Write-Warning "'$target' tiene Zone.Identifier; el aviso 'Advertencia de seguridad de Abrir archivo' seguirá apareciendo aunque el archivo esté firmado. Si es una copia de prueba, desbloquearla solo si procede."
    }

    $signParameters = @{
        FilePath = $target
        Certificate = $certificate
        HashAlgorithm = 'SHA256'
    }
    if (-not [string]::IsNullOrWhiteSpace($TimestampServer)) {
        $signParameters.TimestampServer = $TimestampServer
    }

    $signature = Set-AuthenticodeSignature @signParameters
    if ($signature.Status -ne 'Valid') {
        throw "No se pudo firmar '$target': $($signature.Status) - $($signature.StatusMessage)"
    }

    if (-not [string]::IsNullOrWhiteSpace($TimestampServer) -and $null -eq $signature.TimeStamperCertificate) {
        throw "La firma de '$target' no tiene sello de tiempo."
    }

    $verification = Get-AuthenticodeSignature -LiteralPath $target
    if ($verification.Status -ne 'Valid') {
        throw "La firma de '$target' no es válida: $($verification.Status) - $($verification.StatusMessage)"
    }

    if ($verification.SignerCertificate.Thumbprint -ne $certificate.Thumbprint) {
        throw "La firma de '$target' no corresponde al certificado local seleccionado."
    }

    Write-Host "Firmado: $target"
    Write-Host "  SHA256: $((Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash)"
    if ($null -eq $verification.TimeStamperCertificate) {
        Write-Host '  Sello de tiempo: no'
    }
    else {
        Write-Host "  Sello de tiempo: $($verification.TimeStamperCertificate.Subject)"
    }
}

Write-Host "Certificado local: $($certificate.Thumbprint)"
