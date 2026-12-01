# Plan de mantenimiento

## Objetivo y alcance

Este plan establece las tareas para sostener Reacthotel después de la entrega: conservar los datos, comprobar que las copias puedan restaurarse, vigilar la disponibilidad y mantener actualizadas sus dependencias. Se aplica a la aplicación React/Vite, al backend Spring Boot y a la base de datos H2 en archivo; no modifica el comportamiento funcional de la aplicación.

## Componentes

- **Frontend:** React y Vite.
- **Backend:** Spring Boot 3.5.16 y Java 21, según `hotel-backend\pom.xml`.
- **Base de datos:** H2 en archivo, `hotel-backend\data\hotel.mv.db` por defecto. La ruta se puede cambiar mediante `DB_FILE`.

## Política de backups

- **Frecuencia:** diaria. El backup programado se ejecuta a las 02:00.
- **Formato:** archivo `.zip` que contiene el script SQL comprimido por H2, acompañado de su archivo `.sha256`.
- **Retención:** 7 copias diarias y 4 semanales. La copia diaria también se guarda en `backups\weekly` los domingos.
- **Ubicación:** carpeta `backups`, organizada en `daily`, `weekly` y `logs`.
- **Verificación:** semanal, los domingos. Se comprueba el SHA-256 y se intenta ejecutar el script en una base temporal; también se comprueba que haya 7 tablas públicas y al menos un usuario.
- **Pérdida máxima aceptada de datos (RPO):** 24 h, dado que el backup se genera diariamente.

## Calendario de tareas

Las tareas de Windows se registran con `ops\instalar-tareas.ps1`.

| Tarea | Cuándo | Script | Qué garantiza |
| --- | --- | --- | --- |
| `ReactHotel-Backup` | Diariamente a las 02:00 | `ops\backup.ps1` | Genera un script SQL comprimido y su SHA-256; conserva las copias según la retención y copia el backup del domingo a la carpeta semanal. |
| `ReactHotel-Verify` | Domingos a las 03:30 | `ops\verify-backup.ps1` | Comprueba el checksum y que el script pueda reconstruir una base temporal con 7 tablas públicas y al menos un usuario. |
| `ReactHotel-Health` | Cada 5 minutos | `ops\healthcheck.ps1` | Consulta `/v3/api-docs`, registra el resultado y falla si la respuesta no es HTTP 200. |

La misma programación para cron aparece en `ops\linux\crontab`:

| Tarea | Cuándo (expresión cron) | Script | Qué garantiza |
| --- | --- | --- | --- |
| Backup | `0 2 * * *` | `/opt/reacthotel/ops/linux/backup.sh` | Genera un script SQL comprimido y su SHA-256; conserva las copias según la retención y copia el backup del domingo a la carpeta semanal. |
| Verificación | `30 3 * * 0` | `/opt/reacthotel/ops/linux/verify-backup.sh` | Comprueba el checksum y que el script pueda reconstruir una base temporal con 7 tablas públicas y al menos un usuario. |
| Health check | `*/5 * * * *` | `/opt/reacthotel/ops/linux/healthcheck.sh` | Consulta `/v3/api-docs`, registra el resultado y falla si la respuesta no es HTTP 200. |

La ruta `/opt/reacthotel` de la tabla es el ejemplo que incluye el archivo crontab; debe sustituirse por la ruta real de instalación al configurar cron.

## Procedimiento de restauración

Ejecuta estos pasos desde la raíz de la aplicación (`Reacthotel-main\Reacthotel-main`):

1. Detén el backend con `Ctrl+C` en la terminal donde está ejecutándose. La restauración comprueba que el puerto 8083 ya no esté escuchando.
2. Elige el archivo `.zip` que quieras restaurar dentro de `backups\daily`.
3. Ejecuta el script con la ruta del backup elegido y confirma escribiendo `RESTAURAR` cuando lo solicite:

   ```powershell
   powershell -ExecutionPolicy Bypass -File ops\restore.ps1 -Archivo backups\daily\hotel_AAAAMMDD_HHMMSS.zip
   ```

   Sustituye el nombre de ejemplo por el nombre del archivo elegido. Si existe el archivo `.sha256` correspondiente, el script comprueba su integridad antes de restaurar. La base actual, si existe, se conserva en `backups\pre_restore`.
4. Inicia de nuevo el backend:

   ```powershell
   cd hotel-backend
   mvn spring-boot:run
   ```

5. Abre la aplicación, inicia sesión y confirma que se muestran los datos restaurados.

**Tiempo medido desde la eliminación de la base hasta completar `restore.ps1`:** 6,10 s. Después, el backend respondió HTTP 200, se pudo iniciar sesión y se confirmaron en el frontend el cliente de prueba y la habitación `TEST-01`.

## Monitoreo y logs

El health check está programado cada 5 minutos y consulta `http://localhost:8083/v3/api-docs`; registra el resultado en `backups\logs\health.log`.

| Log | Ubicación desde la raíz de la aplicación |
| --- | --- |
| `backup.log` | `backups\logs\backup.log` |
| `verify.log` | `backups\logs\verify.log` |
| `restore.log` | `backups\logs\restore.log` |
| `health.log` | `backups\logs\health.log` |
| `hotel-backend.log` | `hotel-backend\logs\hotel-backend.log` |

Los scripts de mantenimiento limitan `backup.log`, `verify.log` y `restore.log` a 5000 líneas; `health.log` se limita a 2000 líneas. La rotación del log del backend está configurada en `hotel-backend\src\main\resources\application-dev.properties`: tamaño máximo de archivo de 10 MB, historial máximo de 14, límite total de 200 MB y limpieza del historial al iniciar.

## Actualizaciones

Dependabot comprueba semanalmente las dependencias Maven del backend y las dependencias npm del frontend. Para aplicar una actualización:

1. Revisa el pull request y su rama de Dependabot.
2. Compila el backend con `mvn clean package` desde `hotel-backend` y el frontend con `pnpm build` desde la raíz de la aplicación.
3. Inicia la aplicación y realiza una prueba de humo, incluido el inicio de sesión y la comprobación de datos.
4. Si la revisión y las pruebas son satisfactorias, integra (merge) el pull request.

El `.zip` del backup contiene un script SQL de H2, no una copia binaria de la base de datos. Por ello, puede restaurarse aunque cambie la versión de H2, siempre que el script SQL siga siendo compatible con la versión usada para restaurar.

## Secretos

Las variables configurables que aparecen en la aplicación son `JWT_SECRET`, `JWT_EXPIRATION_MINUTES`, `ADMIN_EMAIL`, `ADMIN_PASSWORD`, `CORS_ALLOWED_ORIGINS` y `DB_FILE`. Define los valores reales de secretos y credenciales fuera del repositorio y nunca los subas al repositorio.

Si una variable secreta o una credencial se filtra, rótala y actualiza la configuración del entorno afectado. Al rotar `JWT_SECRET`, se cierran todas las sesiones existentes. Los valores por defecto de desarrollo para el secreto JWT y la contraseña de administrador no deben usarse en producción; consulta los riesgos conocidos.

## Riesgos conocidos y mitigación

| Riesgo | Mitigación |
| --- | --- |
| Pérdida del equipo completo | Copiar manualmente la carpeta `backups` a un disco externo o a la nube. |
| Disco lleno | Mantener la rotación de backups y de logs configurada. |
| PC apagado a la hora del backup | La tarea de Windows usa `StartWhenAvailable` para iniciar cuando vuelva a estar disponible. |
| Valores por defecto de desarrollo para `JWT_SECRET` (`dev-only-jwt-secret-not-for-production-2026`) y `ADMIN_PASSWORD` (`admin123`) | No usarlos en producción; configurar valores propios fuera del repositorio. |
| Swagger público | Restringir su acceso antes de exponer la aplicación en un entorno de producción; actualmente sus rutas están permitidas sin autenticación. |
| `ddl-auto=update` | Tener un backup verificado antes de desplegar cambios que afecten a la persistencia y revisar el resultado de la actualización del esquema. |

## Evolución futura

Cuando el sistema tenga usuarios reales, se plantea migrar a PostgreSQL y desplegar en contenedores. La migración requeriría cambiar la dependencia de base de datos, la URL del datasource y los scripts de backup, verificación y restauración para usar `pg_dump` y el mecanismo de restauración correspondiente.

## Checklist mensual

- [ ] Revisar `backups\logs\backup.log` y `backups\logs\verify.log`.
- [ ] Probar una restauración.
- [ ] Revisar los pull requests de Dependabot.
- [ ] Revisar el espacio en disco.
- [ ] Copiar `backups` a un disco externo.

## Evidencias

### Captura del backup usado en el simulacro

### Captura de la ejecución de la restauración

### Captura del inicio de sesión y los datos restaurados
