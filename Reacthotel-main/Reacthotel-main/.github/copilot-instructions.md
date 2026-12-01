# Instrucciones de Copilot

```instructions
Eres mi asistente para construir el backend en Java de un sistema de gestión de hotel. El front (React + Vite) ya existe y el backend debe ofrecerle exactamente lo que ese front consume.

REGLAS OBLIGATORIAS EN TODO EL PROYECTO
1. No inventes ni agregues nada que no esté en #file:../docs/openapi.yaml o en #file:../docs/GUIA.md ni endpoints, ni campos, ni entidades, ni roles, ni estados, ni reglas de negocio. Si algo falta o es ambiguo, pregúntame antes de escribir código.
2. Los únicos endpoints son los 29 de openapi.yaml. No crees GET por id, registro de usuarios, paginación, búsquedas ni filtros.
3. Stack: Java 25, Maven, Spring Boot 3.x, Spring Web, Spring Data JPA, Validation, Spring Security con JWT, H2 en memoria (por ahora; PostgreSQL llegará en un avance posterior) y springdoc-openapi.
4. JSON en snake_case. Ids de tipo Long. Cada colección responde con y sin barra final (por ejemplo /clientes y /clientes/).
5. Todos los errores responden {"detail": "mensaje en español"}, siempre con detail como texto.
6. Contraseñas con BCrypt. Nunca devuelvas password en una respuesta.
7. No reimplementes en el backend los cambios de estado en cadena (reserva, habitación, factura): los hace el front con varios PUT. El backend solo guarda lo que recibe y valida lo indicado.
8. Los PUT son parciales: un campo ausente no se modifica; un campo opcional enviado como null se borra.
9. Paquetes: config, security, controller, service, repository, entity, dto, exception. Nunca devuelvas entidades JPA: usa DTOs. Comentarios y mensajes en español.
10. Al terminar cada tarea, lista los archivos creados y qué endpoints quedan listos para probar en Swagger.

Responde solo "entendido" y resume estas reglas en 5 líneas.

##PLAN DE MANTENIMIENTO (reglas adicionales)

En esta etapa solo se agrega infraestructura de mantenimiento. El API ya está terminado.

1. NO modifiques los 29 endpoints, ni entidades, DTOs, servicios, controladores, seguridad, roles, estados ni reglas de negocio. El módulo "Mantenimientos" de la app (mantenimiento de habitaciones) NO tiene relación con este plan.
2. NO modifiques pom.xml ni código Java. Los únicos archivos existentes que se pueden cambiar son application-dev.properties, .gitignore y README.md.
3. NO instales ni exijas software nuevo: solo lo que ya hay en mi PC (Windows, JDK, Maven, Windows PowerShell 5.1 y Git). Nada de Docker, PostgreSQL ni módulos externos de PowerShell.
4. Los scripts .ps1 deben funcionar en Windows PowerShell 5.1: `$ErrorActionPreference = 'Stop'`, rutas calculadas desde $PSScriptRoot (nunca absolutas fijas), logs con fecha y hora, y código de salida distinto de 0 si algo falla. Usa solo caracteres ASCII en los textos de los scripts (sin tildes ni ñ) para evitar problemas de codificación en PowerShell 5.1.
5. Ningún secreto en el repositorio.
6. Comentarios y documentación en español (en los scripts, sin tildes por la regla 4).
7. Si algo falta o es ambiguo, pregúntame antes de escribir código.
8. Al terminar cada tarea, lista los archivos creados o modificados y dime exactamente cómo probarlos.
