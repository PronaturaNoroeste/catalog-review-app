# Política de retención y acceso a datos

**Sistema de Monitoreo Pesquero — Pronatura Noroeste, A.C.**

> ⚠️ **Documento borrador** — pendiente de aprobación por la dirección del programa.
> Fecha de entrada en vigor: «[fecha]». Responsable de la política: «[cargo / nombre]».

## 1. Objetivo y alcance

Definir cuánto tiempo se conservan las distintas categorías de información del Sistema de
Monitoreo Pesquero (base de datos Supabase, consola de administración, aplicación móvil y
respaldos), y quién puede acceder a cada una. Aplica a todo el personal y colaboradores con
acceso al sistema.

## 2. Roles y acceso

| Rol | Acceso |
|---|---|
| **ADMINISTRADOR** | Acceso total a la consola: catálogos, formularios, listas, usuarios (altas/bajas/roles/restablecimiento de contraseñas), propuestas, importación y edición/borrado de registros de datos, exportaciones completas y herramientas de mantenimiento. |
| **ANALISTA** | Solo exportación/descarga de datos en la consola, limitada a **su región asignada**; sin acceso al constructor de consultas avanzado ni a la administración de usuarios o catálogos. |
| **TECNICO** | Solo la aplicación móvil: captura de faenas con su formato asignado, consulta de catálogos aprobados y listas curadas, y envío de propuestas de catálogo. No accede a la consola. |
| Sin rol / cuenta desactivada | Sin acceso. La consola distingue credenciales válidas sin perfil o con cuenta desactivada y niega el acceso. |

Principios:

- **Mínimo privilegio:** cada persona recibe el rol más bajo que le permita hacer su trabajo.
- **Cuentas personales:** las credenciales son individuales e intransferibles (véanse los
  *Términos de uso interno*).
- **Trazabilidad:** los cambios de catálogos y de datos realizados en la consola quedan
  registrados en la bitácora (`cambio_catalogo` / `_log`) con el usuario que los hizo.
- La **llave `service_role`** de Supabase (que omite las políticas RLS) existe únicamente en el
  servidor de la consola; nunca en la aplicación móvil, en repositorios ni en imágenes Docker.

## 3. Plazos de retención

| Categoría | Retención | Justificación |
|---|---|---|
| Datos de monitoreo pesquero (faenas, capturas, mediciones, incluida la serie histórica importada) | **Indefinida**, como serie histórica científica | Finalidad científica y de conservación; el valor del dato crece con la longitud de la serie. Los análisis difundidos a terceros se publican agregados o disociados. |
| Nombres de pescadores (`cat_pescador`) vinculados a faenas | Indefinida, junto con la serie histórica | Trazabilidad del dato científico. Sujeto a derechos ARCO (cancelación/oposición caso por caso cuando proceda). |
| Cuentas de usuario (nombre, correo, rol) | Mientras dure la relación con el programa; al concluir, la cuenta se **desactiva** (no se borra) para preservar la atribución de los registros históricos | Trazabilidad y auditoría. |
| Bitácoras de auditoría (cambios de catálogo y de datos) | Indefinida | Integridad y auditoría del dato. |
| Datos de prueba (técnico «PRUEBAS — no usar en campo») | Se purgan tras cada ronda de pruebas (herramienta 🧹 *Datos de prueba* de la consola o `purge_test_faenas.py`) | Higiene del dato; no son datos reales. |
| Datos locales en la tableta (SQLite sin sincronizar) | Hasta su sincronización; el dispositivo se limpia al reasignarse o darse de baja | Operación sin conexión. |
| **Respaldos** de la base de datos (S3) | **Máximo 180 días**, con eliminación automática (ciclo de vida del bucket); transición a almacenamiento frío a los 30 días | Recuperación ante desastres sin retención indefinida de copias. |
| Registros del servidor (logs de contenedor) | Rotación automática local (tamaño/archivos acotados); sin envío a terceros | Diagnóstico operativo. |

## 4. Eliminación y solicitudes ARCO

- Las solicitudes de acceso, rectificación, cancelación u oposición se reciben en
  «[correo electrónico de privacidad]» y se atienden en los plazos de la Ley; véase el
  *Aviso de privacidad integral*, sección 7.
- La **eliminación de una cuenta** la ejecuta un ADMINISTRADOR (desactivación; borrado del
  usuario de autenticación cuando proceda). Si el titular solicita el borrado de sus datos
  personales de la serie histórica, se evaluará la **disociación** (sustitución del nombre por un
  identificador) como alternativa que preserva el valor científico, cuando la Ley lo permita.
- Los datos eliminados de la base persisten en los respaldos hasta su expiración automática
  (máximo 180 días); los respaldos no se restauran para fines distintos de la recuperación.

## 5. Revisión

Esta política se revisa al menos una vez al año o cuando cambie la arquitectura del sistema, la
normatividad aplicable o los proveedores encargados.
