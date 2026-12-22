# Plan de implementación — scAccessControl

Este documento es el plan vivo del producto. Las etapas se marcarán al completarse y se revisarán antes de ampliar el alcance.

## Principios acordados

- Dos aplicaciones Windows independientes: `scLauncher` y `scManager`.
- C# / .NET 10 LTS / WinForms, objetivo Windows x64 y publicación autocontenida.
- La aplicación objetivo no se modifica.
- El bloqueo de entrada inicial depende del lanzador; las medidas NTFS/AppLocker son evolución futura.
- Sólo `scManager`, elevado cuando proceda, modifica el INI compartido.
- No se cierran sesiones RDS ni se hace logoff: sólo procesos que coincidan con la ruta completa configurada.

## Etapas

- [ ] **1. Base de la solución**
  - Crear solución, proyectos `src/scLauncher`, `src/scManager`, biblioteca compartida y pruebas.
  - Configurar `net10.0-windows`, WinForms, x64 y publicación self-contained.
  - Añadir documentación de arquitectura, decisiones y operación.

- [ ] **2. Entrega mínima: configuración e inicio controlado**
  - Definir configuración validada de la aplicación objetivo y del INI compartido.
  - Implementar lectura del estado `Active=Y|N` con fallo seguro.
  - Implementar escritura recuperable: temporal, reemplazo atómico cuando el recurso lo permita y copia de recuperación.
  - Implementar `scLauncher`: iniciar la aplicación sólo con estado activo y mostrar aviso de mantenimiento en caso contrario.
  - Añadir pruebas de estados válidos, ausentes, inválidos y errores de lectura/escritura.

- [ ] **3. Base administrativa de scManager**
  - Crear la interfaz para configurar objetivo, lanzador/INI, aviso, recordatorios y política de cierre.
  - Persistir configuración local con validación.
  - Mostrar estado de mantenimiento y permitir reactivar acceso.
  - Incorporar auditoría local y desbloqueo de emergencia.

- [ ] **4. Coordinación con Remote Desktop Services**
  - Enumerar procesos del objetivo por ruta completa y asociarlos con sus sesiones.
  - Mostrar usuario, sesión, PID, ruta y estado; permitir cierre manual individual.
  - Agrupar avisos por sesión y enviarlos con `WTSSendMessage`.
  - Implementar cuenta atrás, recordatorios configurables, cierre ordenado y política de terminación forzada limitada al proceso objetivo.
  - Probar la lógica desacoplada y validar manualmente en un servidor RDS de ensayo.

- [ ] **5. Endurecimiento y distribución**
  - Revisar auditoría, mensajes de diagnóstico, recuperación y operación ante errores.
  - Preparar publicación autocontenida y guía de despliegue.
  - Documentar como evolución futura: ACL NTFS/AppLocker, servicio Windows y Programador de tareas.

## Decisiones pendientes

- [ ] Ruta UNC definitiva del INI y ACLs: lectura para usuarios y modificación sólo para administración.
- [ ] Un único perfil de aplicación por instalación (propuesta inicial) o múltiples perfiles.
- [ ] Confirmación humana antes del cierre forzado (propuesta inicial) o ejecución automática auditable.
- [ ] Propagación de argumentos y directorio de trabajo del ejecutable objetivo (propuesta: preservarlos).
- [ ] Ubicación, retención y protección de los registros locales (propuesta: `%ProgramData%\\scAccessControl\\logs`).
- [ ] Comportamiento cuando el recurso compartido no está disponible: propuesta de fallo seguro, sin iniciar la aplicación.

## Riesgos que requieren validación

- Las garantías de reemplazo atómico pueden variar en recursos SMB; se probarán contra el recurso compartido real.
- El filtrado debe comparar la ruta canónica completa; el nombre del proceso no es suficiente.
- `WTSSendMessage` y el cierre de procesos necesitan pruebas con sesiones de usuario reales y permisos administrativos adecuados.
- El launcher no impide ejecutar el EXE real directamente hasta que se aplique una medida externa futura.

## Registro de cambios

| Fecha | Cambio |
| --- | --- |
| 2026-12-18 | Creación del plan inicial a partir de los requisitos del producto. |
| 2026-12-18 | Inicio de la etapa 1: creación de la base de la solución. |
| 2026-12-18 | Base creada y publicaciones self-contained verificadas; pendiente validar la ejecución de pruebas fuera del entorno automatizado. |
| 2026-12-19 | Implementación inicial de scLauncher: creación y corrección de `scLauncher.ini`, con `Active`, `Program` y `Availability`. |
| 2026-12-19 | Añadida firma local de desarrollo; el editor se identifica en este equipo. Documentada la diferencia entre el aviso de MOTW y SmartScreen. |
| 2026-12-19 | Publicación de scLauncher unificada en `scripts\Publish-ScLauncher.ps1`: publica, firma y verifica `dist\scLauncher\scLauncher.exe`. |
| 2026-12-19 | Corregida la etiqueta de integridad del EXE de distribución (Baja → Media): era la causa de la advertencia repetida de Abrir archivo y del fallo de arranque en `%TEMP%`. El script de publicación normaliza la etiqueta en cada entrega. |
| 2026-12-22 | Añadido flujo de Release en GitHub: `scripts\release\GenerateAsset.ps1` genera un único `scLauncher.exe` autocontenido sin firma local y las notas desde la Release anterior; `PublishAsset.ps1` valida y sube el asset. |
| 2026-12-22 | scLauncher sincroniza al arrancar el icono de los accesos directos `.lnk` de su carpeta que apuntan a él con el icono de `Program`. |
