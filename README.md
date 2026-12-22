# scAccessControl

Herramientas Windows para controlar la disponibilidad de una aplicación en equipos y sesiones de Escritorio remoto (RDP). Los usuarios acceden a través de un lanzador y un administrador puede bloquear temporalmente el acceso para tareas de mantenimiento sin modificar el programa objetivo.

## Estado actual de la entrega

Esta es la primera base funcional del proyecto. El componente utilizable hoy es `scLauncher`; `scManager` todavía es un esqueleto y la coordinación con Remote Desktop Services (RDS) queda para etapas posteriores.

| Área | Estado |
| --- | --- |
| `scLauncher`: configuración local, modo mantenimiento y arranque del programa objetivo | Funcional |
| `scAccessControl.Core`: lectura, validación y creación de la configuración | Funcional |
| Pruebas automatizadas de la configuración | Incluidas |
| Publicación autocontenida y asset de GitHub | Incluidas |
| `scManager`: consola administrativa | Esqueleto |
| Configuración compartida/UNC, ACLs, RDS, cierre de procesos y avisos | Pendiente |

### Incluido en esta entrega

- `scLauncher` es una aplicación WinForms para Windows x64 que arranca el programa configurado o muestra un aviso de mantenimiento.
- La configuración se guarda en `scLauncher.ini`, junto al ejecutable.
- La publicación para GitHub genera un único `scLauncher.exe` autocontenido (Windows x64, sin dependencia de .NET) y lo sube como asset de la Release. Las notas se generan con los cambios desde la Release anterior.
- Hay scripts `.cmd` y tareas de VS Code para preparar el asset y publicarlo en GitHub.

### Pendiente para próximas etapas

- `scManager` como consola administrativa real para configurar y coordinar el mantenimiento.
- Mover la configuración a una ubicación compartida con ACLs para los usuarios.
- Enumerar y cerrar procesos del programa objetivo por sesión RDS, mostrar avisos con `WTSSendMessage` y coordinar cuentas atrás o recordatorios.
- Servicio Windows, Programador de tareas, NTFS/AppLocker y otras medidas de endurecimiento.
- Instalador y firma de producción con un certificado de autoridad certificadora y sellado de tiempo.

El programa objetivo no se modifica: en esta etapa `scLauncher` se limita a decidir si se inicia o no.

## Cómo funciona scLauncher

Al arrancar, `scLauncher` busca `scLauncher.ini` en la misma carpeta que el ejecutable y aplica esta secuencia:

1. Si el INI no existe, lo crea con `Active=Y`, el Bloc de notas del sistema como `Program` y `Availability=en breve`.
2. Lee y valida `Active`, `Program` y `Availability`.
3. Si algún valor falta o no es válido, lo sustituye por el valor seguro correspondiente y reescribe el INI.
4. Con `Active=N`, no inicia el programa: muestra el mensaje «La aplicación no está disponible porque se encuentra en mantenimiento» junto con el texto de `Availability`.
5. Con `Active=Y`, inicia el programa indicado en `Program` con `UseShellExecute` y con el directorio del propio programa como directorio de trabajo. En esta versión no se le pasan argumentos.
6. Si no puede leer la configuración o iniciar el programa, muestra un mensaje de error.

Además, al arrancar busca los accesos directos `.lnk` de su misma carpeta cuyo destino sea `scLauncher.exe` y les asigna el icono del ejecutable configurado en `Program`. La actualización ocurre en el primer arranque posterior a crear el acceso directo, no en el instante de crearlo, y no necesita permisos de administrador si la carpeta es escribible por el usuario. Si el icono se actualiza y `Active=Y`, muestra el aviso «Icono actualizado. Vuelve a abrir el acceso directo para iniciar la aplicación.» y no inicia el programa en ese arranque; el siguiente arranque ya lo inicia. Con `Active=N` se muestra el aviso de mantenimiento.

### Configuración: `scLauncher.ini`

```ini
; Active: Y permite iniciar Program. N bloquea el acceso por mantenimiento.
Active=Y
; Program: ruta completa del programa que se iniciará cuando Active=Y.
Program=C:\Aplicaciones\MiAplicacion.exe
; Availability: texto que se muestra durante el mantenimiento.
Availability=a las 17:00
```

| Clave | Valores | Comportamiento |
| --- | --- | --- |
| `Active` | `Y` o `N` | `Y` inicia el programa; `N` muestra el aviso de mantenimiento y no inicia nada. |
| `Program` | Ruta completa a un ejecutable existente | Programa que se inicia cuando `Active=Y`. Si no existe o no es una ruta absoluta, se vuelve al valor por defecto. |
| `Availability` | Texto libre | Previsión de disponibilidad que se muestra con `Active=N`. No se interpreta como una fecha: admite textos como `en breve`, `a las 17:00` o `mañana`. |

De momento el INI se edita a mano; `scManager` todavía no lo modifica. El archivo está situado junto al ejecutable para facilitar las pruebas locales; la ubicación compartida y sus permisos serán una decisión de las siguientes etapas.

## Estructura del repositorio

| Ruta | Contenido |
| --- | --- |
| [`src/scLauncher`](src/scLauncher) | Lanzador de usuario y su configuración. |
| [`src/scManager`](src/scManager) | Consola administrativa; por ahora solo un esqueleto. |
| [`src/scAccessControl.Core`](src/scAccessControl.Core) | Lógica compartida sin interfaz: configuración, validaciones y futuros contratos. |
| [`tests/scAccessControl.Core.Tests`](tests/scAccessControl.Core.Tests) | Pruebas automatizadas de la lógica compartida. |
| [`scripts`](scripts) | Publicación local y firma de desarrollo. |
| [`scripts/release`](scripts/release) | Genera el asset autocontenido, las notas y lo publica en GitHub. |
| `dist/scLauncher` | Salida generada de la publicación; no se versiona en Git. |
| [`docs`](docs) | Arquitectura, desarrollo y plan de implementación. |

## Compilar y probar

Requisitos: Windows x64 y SDK de .NET 10 x64.

```powershell
dotnet restore .\scAccessControl.sln
dotnet build .\scAccessControl.sln --configuration Release
dotnet test .\scAccessControl.sln --configuration Release
```

Las pruebas actuales cubren la creación, lectura, validación y corrección del INI, además de la migración de la clave antigua. Todavía no cubren la interfaz WinForms ni el arranque real del programa objetivo.

Si el host de pruebas se ejecuta dentro de un entorno automatizado que no permite supervisar el proceso padre, `dotnet test` puede fallar con `Acceso denegado`; en ese caso, ejecútalo desde una consola de desarrollo normal.

## Publicar una versión en GitHub

El flujo de distribución para otros equipos es:

1. Confirma todos los cambios y súbelos a tu rama. Los scripts exigen el árbol de trabajo limpio para que la Release corresponda exactamente a un commit.
2. Ejecuta `scripts\release\GenerateAsset.cmd`. Compila y publica `scLauncher` como aplicación autocontenida de archivo único para `win-x64` y deja:
   - `bin\Deliverables\scLauncher\vX.Y.Z\scLauncher.exe`: el único asset que se sube.
   - `release-notes.md`: las novedades desde la Release anterior.
   - `asset-manifest.json`: los datos que usa el publicador.
   La versión se calcula automáticamente: si la última Release es `v1.0.0`, la siguiente es `v1.0.1`; si no hay ninguna, `v1.0.0`. Se puede indicar otra con `GenerateAsset.cmd -Version 1.2.0`.
3. Ejecuta `scripts\release\PublishAsset.cmd`. Crea el tag `vX.Y.Z` y la Release si no existen, y sube `scLauncher.exe`. Usa GitHub CLI (`gh`); si no hay sesión, la abre una vez.

Para ver solo las novedades desde la última Release, sin publicar: `scripts\release\GenerateReport.cmd`.

`scLauncher.exe` es autocontenido: no necesita .NET instalado y se ejecuta en Windows 10/11 x64 compatible con .NET 10. Al descargarlo de GitHub, Windows puede mostrar la advertencia de SmartScreen la primera vez; pulsa «Más información» y «Ejecutar de todos modos». Para que no aparezca hace falta un certificado de firma de código emitido por una autoridad certificadora. El certificado local de desarrollo no se usa en esta Release: solo es de confianza en el equipo que lo creó y en otro equipo no resuelve el aviso.

## Desarrollo local y firma (opcional)

Para probar en este equipo se mantienen los scripts:

- `scripts\Publish-ScLauncher.ps1`: publica y firma `dist\scLauncher\scLauncher.exe` con el certificado local.
- `scripts\Sign-LocalBuild.ps1`: crea o usa el certificado autofirmado y firma salidas locales.
- `scripts\Trust-LocalDevelopmentCertificateForMachine.ps1`: confía ese certificado para todos los usuarios del equipo (requiere administrador).

No se usan para la Release de GitHub. El asset de GitHub se publica sin firma con `scripts\release\GenerateAsset.ps1` y `PublishAsset.ps1`.

### Avisos de Windows

- **SmartScreen («Windows protegió tu PC»)**: es el aviso que puede aparecer al descargar el asset de GitHub porque el ejecutable no está firmado por una autoridad certificadora. Se puede continuar con «Más información» → «Ejecutar de todos modos». Para eliminarlo hace falta un certificado de firma de código de una CA.
- **«Advertencia de seguridad de Abrir archivo»** (incluye «No se pudo comprobar el editor»): aparece cuando el archivo tiene marca de Internet (`Zone.Identifier`, MOTW) o procede de otra ubicación no confiable. La firma local no elimina ese aviso; para una copia de prueba se puede desbloquear con `Unblock-File` o «Propiedades → Desbloquear».

No se recomienda desactivar SmartScreen ni las políticas de Windows. El detalle técnico está en [DESARROLLO.md](docs/DESARROLLO.md).

## Documentación

- [Desarrollo y publicación](docs/DESARROLLO.md): comandos, publicación en GitHub, firma local opcional y avisos de Windows.
- [Arquitectura](docs/ARQUITECTURA.md): componentes, límites y decisiones vigentes.
- [Plan de implementación](docs/PLAN-DE-IMPLEMENTACION.md): etapas, riesgos y registro de cambios.

## Licencia

GNU General Public License v3.0. Consulta [LICENSE](LICENSE).
