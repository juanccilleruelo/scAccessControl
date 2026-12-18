# Desarrollo y publicación

## Requisitos

- Windows x64.
- SDK de .NET 10 x64. El runtime instalado por sí solo no permite compilar ni ejecutar pruebas.

## Comandos previstos

Una vez instalado el SDK:

```powershell
dotnet restore .\scAccessControl.sln
dotnet build .\scAccessControl.sln --configuration Release
dotnet test .\scAccessControl.sln --configuration Release
```

La publicación de cada aplicación será autocontenida para Windows x64:

```powershell
dotnet publish .\src\scLauncher\scLauncher.csproj --configuration Release
dotnet publish .\src\scManager\scManager.csproj --configuration Release
```

Los proyectos ya incluyen `RuntimeIdentifier=win-x64` y publicación autocontenida. La salida se validará antes de distribuirla.

## Notas de la base técnica

- Source Link está desactivado en `Directory.Build.props`: el repositorio actual usa identificadores Git SHA-256 que el destino Source Link del SDK no acepta todavía.
- La compilación Release y las publicaciones autocontenidas se validaron al crear la solución. La ejecución del host de pruebas debe repetirse desde una consola de desarrollo normal: el entorno automatizado actual impide que el host de pruebas supervise su proceso padre.
