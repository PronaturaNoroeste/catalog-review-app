# Documentos legales / privacidad

_Redactados 2026-12-07 como parte de la preparación para producción
(`docs/PROD_READINESS_PLAN.md`, workstream 4). **Todos son borradores**: requieren los datos
faltantes y el visto bueno del asesor jurídico de la organización antes de publicarse._

## Contenido

| Archivo | Qué es | Dónde se usa |
|---|---|---|
| `aviso_privacidad_integral.md` | Aviso de privacidad integral (LFPDPPP 2025) | Fuente canónica; base del HTML |
| `aviso_privacidad.html` | El aviso integral como página autónoma (sin recursos externos, lista para servir) | Servido en `https://<dominio-consola>/privacidad`; es la **URL de política de privacidad para Google Play / AppGallery** |
| `aviso_privacidad_simplificado.md` | Versión corta del aviso | Pantalla de login de la consola y/o de la app, con enlace al integral |
| `politica_retencion_datos.md` | Política de retención y acceso (roles ADMINISTRADOR/ANALISTA/TECNICO, plazos, respaldos 180 días) | Interna |
| `terminos_uso_interno.md` | Términos de uso aceptable para usuarios del sistema | Interna; entregar al asignar cuenta |

## Marco legal verificado (2026-12-07)

- La **nueva LFPDPPP** se publicó en el DOF el **20 de marzo de 2025** y entró en vigor el 21 de
  marzo de 2025, abrogando la ley de 2010. El **INAI desapareció** (reforma constitucional de
  2024); la autoridad garante federal es ahora **«Transparencia para el Pueblo»**, órgano
  administrativo desconcentrado de la **Secretaría Anticorrupción y Buen Gobierno**. Los avisos
  citan esta ley y autoridad.
- Las remisiones a **Supabase, Inc.** y **AWS** (EE. UU.) se documentan como tratamiento por
  *encargados* con almacenamiento internacional.

## Pendientes para la organización (placeholders «[…]»)

1. **Domicilio** completo de Pronatura Noroeste, A.C. (integral §1, simplificado, HTML).
2. **Correo de contacto de privacidad** (p. ej. `privacidad@pronatura-noroeste.org`) — aparece en
   los tres avisos, la política de retención y los términos.
3. **Dominio de la consola** (integral §10, simplificado, HTML) — sustituir
   «[dominio de la consola]» cuando se decida el dominio en Route 53.
4. **Fechas de entrada en vigor** + responsable que aprueba cada documento.
5. **Revisión jurídica**: estos textos son borradores técnicos informados, no asesoría legal.
6. Al publicar: confirmar que `aviso_privacidad.html` queda accesible públicamente **sin login**
   en `/privacidad` (requisito de Google Play: URL activa y accesible).

## Google Play — mapeo del formulario *Data safety* (app `org.pronatura.captura`)

Declaraciones sugeridas (verificadas contra la política de Play vigente; revisar en Play Console
al llenar el formulario):

| Pregunta | Respuesta | Nota |
|---|---|---|
| ¿Recopila o comparte datos de usuario? | **Recopila; no comparte** | Supabase/AWS son *service providers*, no «sharing» en términos de Play |
| Ubicación → Ubicación precisa | **Sí, recopilada**, no compartida; obligatoria; finalidad: *App functionality* | GPS de la faena al capturar; sin rastreo en segundo plano |
| Info personal → Nombre, Correo electrónico | Recopilados, no compartidos; finalidad: *App functionality / Account management* | Cuenta del técnico; nombres de pescadores se capturan como contenido del registro |
| ¿Datos cifrados en tránsito? | **Sí** (HTTPS/TLS hacia Supabase) | |
| ¿Pueden los usuarios solicitar eliminación? | Vía solicitud al correo de privacidad | Ver nota siguiente |
| Analítica / publicidad | **No** | La app no lleva SDKs de ads/analytics |

**Requisito de eliminación de cuenta de Play:** aplica a las apps que **ofrecen creación de
cuentas dentro de la app**. Esta app *no* ofrece registro (las cuentas las crea un administrador),
por lo que el flujo obligatorio de borrado in-app + URL web no aplica en sentido estricto; aun
así, el aviso (§9) ofrece un canal de solicitud de eliminación por correo, y conviene declarar ese
canal en el formulario. Si en el futuro se añade registro in-app, habrá que implementar el flujo
completo de eliminación (in-app y vía web).

**Requisito general:** toda app debe enlazar una **política de privacidad** en la ficha de Play y
dentro de la app — usar la URL de `/privacidad` y añadir un enlace visible en la pantalla de
login de la app móvil.
