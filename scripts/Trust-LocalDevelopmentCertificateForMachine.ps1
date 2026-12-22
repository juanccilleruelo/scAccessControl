[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$thumbprint = 'DE9D6F1A620BD8C38BB00377BBB87E6749499000'

if (-not ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Este script debe ejecutarse como administrador.'
}

$personalStore = [System.Security.Cryptography.X509Certificates.X509Store]::new(
    'My',
    [System.Security.Cryptography.X509Certificates.StoreLocation]::CurrentUser)
$personalStore.Open([System.Security.Cryptography.X509Certificates.OpenFlags]::ReadOnly)

try {
    $certificate = $personalStore.Certificates |
        Where-Object Thumbprint -eq $thumbprint |
        Select-Object -First 1

    if ($null -eq $certificate) {
        throw "No se encontró el certificado local $thumbprint en el almacén personal del usuario."
    }

    foreach ($storeName in @('Root', 'TrustedPublisher')) {
        $store = [System.Security.Cryptography.X509Certificates.X509Store]::new(
            $storeName,
            [System.Security.Cryptography.X509Certificates.StoreLocation]::LocalMachine)
        $store.Open([System.Security.Cryptography.X509Certificates.OpenFlags]::ReadWrite)

        try {
            if (-not ($store.Certificates | Where-Object Thumbprint -eq $thumbprint | Select-Object -First 1)) {
                $store.Add($certificate)
            }
        }
        finally {
            $store.Close()
        }
    }
}
finally {
    $personalStore.Close()
}

Write-Host 'El certificado local de scAccessControl es de confianza para este equipo.'
