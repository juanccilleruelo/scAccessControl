# Arquitectura inicial

## Componentes

| Componente | Responsabilidad |
| --- | --- |
| `scLauncher` | Punto de entrada de usuarios. En la siguiente etapa consultará el estado compartido antes de iniciar el ejecutable objetivo. |
| `scManager` | Consola administrativa. Más adelante configurará y coordinará el mantenimiento. |
| `scAccessControl.Core` | Lógica independiente de la UI: configuración, estado de mantenimiento, validaciones, auditoría y contratos para integración Windows. |
| `scAccessControl.Core.Tests` | Pruebas de la lógica compartida sin requerir sesiones RDS. |

## Límites

- Las aplicaciones WinForms usan `net10.0-windows`, se destinan a `win-x64` y se publicarán autocontenidas.
- La biblioteca compartida permanece libre de interfaz para poder probar la lógica de forma aislada.
- El acceso al INI, al filesystem y a APIs RDS se encapsulará tras contratos testeables; las reglas de negocio no invocarán directamente la UI ni P/Invoke.
- El cierre de procesos y los avisos RDS se incorporarán sólo en la etapa de integración correspondiente.

## Decisiones vigentes

- Se utiliza WinForms construido en código; no se depende del diseñador de Visual Studio.
- `scManager` será el componente administrativo. La elevación se aplicará cuando se incorporen operaciones que realmente la requieran.
- La ruta del INI compartido y sus ACL siguen pendientes de la decisión del operador.

## Configuración mínima de scLauncher

Durante esta primera versión, `scLauncher.ini` se crea junto al ejecutable para facilitar la prueba local. Incluye `Active=Y|N`, `Program=<ruta completa>` y `Availability=<texto libre>`, con una línea de ayuda anterior a cada opción. El valor inicial de `Program` es el Bloc de notas de Windows y el de `Availability` es `en breve`.

Cuando `Active=N`, `scLauncher` no inicia el programa y muestra el texto de `Availability` como previsión de disponibilidad. No se interpreta como una fecha: admite mensajes como `En diez minutos`, `a las 17:00`, `en cuanto sea posible` o `mañana`.

Una configuración ausente o incorrecta se reescribe con valores seguros. La futura configuración administrada y compartida deberá sustituir esta ubicación local, con ACL de sólo lectura para los usuarios.

## Evolución excluida de esta versión

NTFS/AppLocker, servicios Windows y Programador de tareas se documentarán como evoluciones, pero no forman parte de la implementación inicial.
