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

La publicación de cada aplicación será autocontenida para Windows x64. Para `scLauncher` usa el flujo de publicación en GitHub descrito abajo; para `scManager`:

```powershell
dotnet publish .\src\scManager\scManager.csproj --configuration Release
```

Los proyectos ya incluyen `RuntimeIdentifier=win-x64` y publicación autocontenida. La salida se validará antes de distribuirla.

## Publicación de scLauncher en GitHub

El artefacto de distribución es un único `scLauncher.exe` autocontenido para Windows x64. No necesita .NET instalado en el equipo de destino.

Flujo:

1. Confirma todos los cambios y súbelos a la rama (`git add -A`, `git commit`, `git push`). Los scripts exigen el árbol de trabajo limpio para que la Release corresponda exactamente a un commit.
2. Ejecuta `scripts\release\GenerateAsset.cmd` (o la tarea de VS Code equivalente). El script:
   - publica `scLauncher` con `dotnet publish` como aplicación autocontenida de archivo único para `win-x64`;
   - copia únicamente `scLauncher.exe` a `bin\Deliverables\scLauncher\vX.Y.Z\`;
   - genera `release-notes.md` con los commits desde la Release anterior;
   - genera `asset-manifest.json` con el commit, el hash y las rutas del asset.
3. Ejecuta `scripts\release\PublishAsset.cmd`. El script:
   - valida el manifiesto, el commit, el árbol limpio y el SHA-256 del asset;
   - crea o actualiza el tag `vX.Y.Z` y lo sube a `origin`;
   - crea la Release si no existe, actualiza título y notas si ya existe y sube `scLauncher.exe` como asset.

La versión se calcula automáticamente a partir de la última Release/tag `vX.Y.Z`: si la última es `v1.0.0`, la siguiente es `v1.0.1`; si no hay ninguna, se usa `v1.0.0`. Para forzar una versión concreta:

```powershell
scripts\release\GenerateAsset.cmd -Version 1.2.0
```

Para ver las novedades desde la última Release sin generar ni publicar nada:

```powershell
scripts\release\GenerateReport.cmd
```

`PublishAsset.ps1` usa GitHub CLI (`gh`). Si no está instalada, intenta instalarla con `winget`; si no hay sesión de GitHub, abre el acceso web una vez. No usa `GITHUB_TOKEN` ni variables de entorno.

El asset de la Release se publica **sin firma**. El certificado local de desarrollo solo es de confianza en el equipo donde se creó y no debe usarse para distribuir. El ejecutable es autocontenido y arranca en Windows 10/11 x64 compatible con .NET 10 sin instalar .NET.

### Avisos de Windows

- **SmartScreen («Windows protegió tu PC»)**: puede aparecer la primera vez que se ejecuta el EXE descargado de GitHub porque no está firmado por una autoridad certificadora. Se puede continuar con «Más información» → «Ejecutar de todos modos». Para eliminarlo hace falta un certificado de firma de código emitido por una CA.
- **«Advertencia de seguridad de Abrir archivo»** (incluye «No se pudo comprobar el editor»): aparece cuando el archivo tiene marca de Internet (`Zone.Identifier`, MOTW) o procede de una ubicación no confiable. Se repite mientras la marca siga ahí. La firma local no elimina el aviso; para una copia de prueba se puede desbloquear con `Unblock-File` o «Propiedades → Desbloquear».
- **Etiqueta de integridad Baja**: en entornos de compilación con sandbox, los archivos locales pueden heredar la etiqueta obligatoria «Nivel obligatorio bajo». GitHub no conserva esa marca NTFS al subir el asset. Si pruebas localmente un archivo generado y aparece el aviso, cópialo a una carpeta normal o descárgalo de la Release; el asset publicado no tiene esa marca.

No se recomienda desactivar SmartScreen ni las políticas de Windows.

## Icono de los accesos directos

Al arrancar, `scLauncher` busca los accesos directos `.lnk` de su misma carpeta cuyo destino sea `scLauncher.exe` y les asigna como icono el ejecutable configurado en `Program` (`Program,0`). La actualización se hace en el primer arranque posterior a la creación del acceso directo, no en el instante de crearlo, y no requiere permisos de administrador si la carpeta es escribible por el usuario.

Solo afecta a accesos directos de esa carpeta que apunten a `scLauncher.exe`. Los accesos directos del Escritorio o del Menú Inicio no se tocan; los anclados a la barra de tareas pueden requerir desanclar y volver a anclar porque Windows cachea el icono. La comprobación se repite en cada arranque, por lo que el icono sigue los cambios de `Program`. Si el icono se actualiza y `Active=Y`, se muestra el aviso «Icono actualizado. Vuelve a abrir el acceso directo para iniciar la aplicación.» y no se inicia el programa en ese arranque; con `Active=N` se muestra el aviso de mantenimiento.

## Desarrollo local y firma (opcional)

Estos scripts se mantienen para pruebas en este equipo. No forman parte de la publicación en GitHub.

- `scripts\Publish-ScLauncher.ps1`: publica en un directorio temporal, firma con el certificado local y sustituye `dist\scLauncher\scLauncher.exe`. La tarea de VS Code asociada es la de publicación local.
- `scripts\Sign-LocalBuild.ps1`: crea, si es necesario, un certificado de desarrollo no exportable en `CurrentUser\My`, lo confía en `Root` y `TrustedPublisher` de `CurrentUser` con `-TrustCertificate` y firma las salidas existentes de `scLauncher`.
- `scripts\Trust-LocalDevelopmentCertificateForMachine.ps1`: confía el certificado local para todos los usuarios del equipo (`LocalMachine`). Requiere administrador y la huella está fijada en el script; hay que actualizarla si se renueva el certificado.

`Get-AuthenticodeSignature` devuelve `Valid` solo en el equipo donde el certificado local está confiado. En otro equipo no es de confianza y el editor no se verifica; por eso este certificado no sirve para distribuir.

## Notas de la base técnica

- Source Link está desactivado en `Directory.Build.props`: el repositorio actual usa identificadores Git SHA-256 que el destino Source Link del SDK no acepta todavía.
- La compilación Release y las publicaciones autocontenidas se validaron al crear la solución. La ejecución del host de pruebas debe repetirse desde una consola de desarrollo normal: el entorno automatizado actual impide que el host de pruebas supervise su proceso padre.
