# Prompt DSH — TSB/GK2F: FASE R5
**Versión:** 1.0  **Fecha:** 2026-12-29  **Estado:** listo para ejecutar

---

## 1. Objetivo y baseline

**R5 =** integración de la intro cinemática (con textos desde Godot), IA estratégica,
refinamiento del nivel de batalla N3, calibración, efectos estilo GK2 pendientes y
eliminación por conquista total (D-097).

- **Baseline:** `main` en commit `613008de80d066d45ed08618842a9d69e2ddcf2b` (incluye
  arte de retratos de corte + arte de intro, ambos verificados por Kimi). **Antes de
  tocar código, crear el tag `gk2f-r4-art` en ese commit** (baseline estable para la
  verificación externa de R5; no existe tag posterior a `gk2f-r4`).
- **Al cierre:** tag `gk2f-r5` + reporte siguiendo el formato de auditorías previas
  (decisión/alcance, harnesses, evidencias, coste si aplica, hashes, cierre).

---

## 2. Integración de la intro cinemática (aprobada por Kimi; preview del usuario en curso)

Arte en `content/tsb/art/video/intro/` (10 assets, manifest `video_intro.approved:false`).

1. **Video:** Kimi entrega `intro_final.mp4` (secuencia de 23.208 s **con música**
   quemada: Cantiga de Santa María nº100 «Santa Maria, strela do Dia», Alfonso X el
   Sabio s. XIII, interpretación de Magdalen Kadel liberada al **dominio público** vía
   Wikimedia Commons; normalizada a −14 LUFS con fades 0.5 s/2 s). Copiarlo tal cual a
   `content/tsb/art/video/intro/intro_final.mp4`, registrarlo en `manifest.video_intro`
   (sha256, bytes, duración, `kind: intro_final`, nota de procedencia de la música).
   **Provisional:** cuando el usuario aporte una de las 6 pistas CC0 del juego se
   reemplaza el audio por re-mux (video sin re-encode); dejar constancia en el manifest.
2. **Reproducción:** escena `IntroCinematica` (o integración en el flujo de arranque):
   `VideoStreamPlayer` con `intro_final.mp4` (stream de archivo, no requiere import),
   `loop=false`, al terminar → transición al menú principal. **Skip con cualquier
   tecla/clic** (paridad con la intro de GK2), mostrando el hint «Pulsa cualquier
   tecla para continuar» después de 1 s.
3. **Textos de acto desde Godot (directiva del usuario — NO quemar nada en el video):**
   un `Label` (o `RichTextLabel`) superpuesto, Liberation Serif, dorado `#C9A227`,
   sobre banda negra al 40 % anclada abajo, con las tres líneas y ventanas EXACTAS:

   | Ventana (s) | Texto |
   |---|---|
   | 0.8 – 7.0 | 1337 — Por la corona de Francia, dos reinos entran en guerra. |
   | 8.8 – 14.8 | 1346–1351 — En Crécy cae la caballería; la peste diezma ambos reinos. |
   | 16.8 – 22.4 | Dos coronas exhaustas... un soberano se alza a forjar su destino. |

   Implementar con un pequeño script de secuencia (tres nodos con `visible`/modulación
   o un único Label que cambia de texto por temporizador). Los textos deben vivir en
   `es.json` (clave `intro.*`) — preparado para localización.
4. **Aceptación:** reproduce en Godot 4.7.2 sin errores; duración real ≈23.2 s;
   skip funcional; textos legibles y en las ventanas indicadas; sin texto quemado en
   el video; audio audible y con fades.

---

## 3. IA estratégica (núcleo de R5)

Sustituir/completar el comportamiento de las facciones IA en el mapa de campaña
(`dos_coronas_1337`), siguiendo el GDD:

- Prioridades por facción: defensa de núcleo de regiones, expansión a regiones
  fronterizas débiles, gestión de tesoro/ejércitos, declaración de guerra con
  justificación (casus belli ligero: reclamaciones, debilidad del vecino), búsqueda de
  paz cuando la situación militar es desfavorable, uso de diplomacia (alianzas contra
  el líder en prestigio — anti-líder, como en GK2).
- Decisiones anuales (paridad GK2): reclutamiento, impuestos/limosna según tesoro,
  movimiento de ejércitos con objetivo, nombramientos básicos si aplica.
- **Aceptación:** en una simulación de 100 años sin jugador (headless), las facciones
  IA declaran guerras, firman paces, conquistan regiones y ninguna se estanca
  (criterio medible: cada facción con ≥1 guerra declarada y ≥1 tratado en los
  primeros 25 años; el mapa cambia de dueño en ≥10 regiones en 100 años). Test
  determinista con semilla fija.

## 4. Refinamiento N3 y calibración

- Pulir el nivel de batalla 3 (río/puente/villa) según el GDD §10.4: rutas de cruce,
  cobertura del puente, spawn razonables.
- Calibrar economía/combate del MVP 1337: costes de reclutamiento, mantenimiento,
  resultados de batalla por niveles. Criterio: ninguna facción quebrada antes del año
  5 ni rica irreversible al año 50 (banda definida en el GDD; documentar valores
  finales en el reporte).

## 5. Efectos estilo GK2 (pendientes del usuario desde R4)

1. **Animación de movimiento de ejército** al declarar la guerra (marcha visible en el
   mapa N2, paridad con el ejemplo concreto que dio el usuario — contrastar contra ese
   ejemplo, no solo contra el GDD).
2. **Iconos de ejército en miniatura** en el mapa N2.
3. **Humo en batallas** (N3): columnas/partículas ligeras, sin degradar el frame rate
   en hardware modesto.
- Aceptación: los tres efectos visibles en una captura/QA visual; FPS sin caída >10 %.

## 6. Eliminación por conquista total (D-097)

Facción sin regiones desaparece del juego:

- Disolución de sus ejércitos (retiro del mapa).
- Fin automático de sus guerras y tratados (con notificación en crónica).
- Vasallos/súbditos: **constante `CONQUERED_VASSALS = "liberar"` por defecto**
  (fácil de conmutar a `"transferir"` al conquistador) — **decisión final pendiente
  del usuario; dejar el conmutador documentado en el reporte.**
- Prestigio al conquistador (+valor documentado en el GDD), entrada en crónica.
- Desaparición de la facción de leyenda y diplomacia (ya no fantasma).
- Aceptación: test que conquista todas las regiones de una facción y verifica cada
  punto anterior; save v5 con migración desde v4 (campo nuevo si aplica).

## 7. Regresión y cierre

- `tests/run_r5_tests.gd` nuevo (los criterios anteriores como asserts reproducibles).
- Harnesses R1–R4 deben seguir en verde (194/308/412/553 PASS) sin relajar aserciones;
  actualizar solo conteos si el manifest crece, con justificación.
- UI smoke del flujo nuevo (intro + skip).
- TSB: cero escrituras (misma metodología PowerShell de integridad que R4/arte).
- Commit + tag `gk2f-r5`, reporte en `docs/qa/` y estado actualizado.

## 8. Reglas inmutables

100 % original (jamás Koei); REA intocable; arte/manifest con SHA-256 y
`approved:false` hasta preview del usuario (el arte de intro pasa a `approved:true`
solo cuando el usuario confirme el preview — Kimi ya verificó la parte técnica/artística
el 2026-12-29); clave OpenRouter solo en entorno; TSB solo lectura; solo MCP ohmygame
para arte; entregables/documentos en español; **avisar antes cualquier desviación de
modelo, parámetro o alcance**.
