# Estado del proyecto GK2F

**Última actualización:** 2026-12-28 (America/Mexico_City, UTC−06:00); la ejecución cruza la medianoche UTC del 2026-12-29.

## Fase actual — R2: CERRADA

**Fase R2 — Economía jugable (content pack TSB-2, mercado, oficios, expediciones, construcción, boletín real, IA mínima, RNG persistido/save v2, textos externalizados y 14 assets OMG aprobados): CERRADA (C1–C10 PASS; auditoría AG-4 independiente C1–C10 PASS con observaciones, 0 bloqueantes, hallazgo MAYOR y menores corregidos antes del tag; tag `gk2f-r2`).**

| Criterio | Resultado |
|---|---|
| C1 · Content pack `content/tsb/` completo, schemas 2020-12, `ENABLED_CAMPAIGNS`, `IMPORT_MANIFEST.md` | PASS — 47 regiones, 14 facciones (solo Francia jugable), 12 bienes con precios ancla exactos, 6 zonas ×0,20, 4 mejoras, 3 oficios, 4 eventos; 8 schemas validados en harness; escenarios 1402/1453 congelados; hashes origen/destino en el manifiesto de importación |
| C2 · Paridad económica | PASS — mercado bloqueado sin mercaderes sin gastar PG; 12 precios base exactos; recargo interzonal ×1,20 (grano 10,26 vs 8,55); producción oficio×terreno×cultura×Köppen con cifras; `get_best_trade` determinista; caminos ×0,8 al riesgo |
| C3 · 4 acciones de Economía con PG/gating R1 y punta a punta en UI | PASS — UI smoke 278/0 con 19 capturas: mercado (compra/venta real), oficios (rechazo en región ajena), expedición en 3 pasos resuelta en Q3, construcción con cola/coste/efecto; 0 botones muertos; muestra R1/save v1 rechazada con `campaign_only` sin gasto (R2-274…R2-282) |
| C4 · Boletín «Ingresos y gastos» real, eventos económicos, Consejero y ayuda «?» paso a paso | PASS — captura Q3 verificada (producción, +29 oro comercio, −140 mantenimiento, +631 retornos, +520 resultado, Tesoro 7370, «Obras terminadas: Talleres (Borgoña)»); 5 categorías; evento RNG por trimestre; ayuda PASO 1/2/3 |
| C5 · RNG persistido, `SAVE_VERSION=2`, migración v1, saves nuevos en UI | PASS — secuencia de 7 trimestres idéntica con/sin save→load (`rng_state`, `rng_position` y hash); migración con **save v1 real archivado** generado con `gk2f-r1` (R2-260…R2-273); UI guarda/carga Ranura 1 y restaura estado y RNG |
| C6 · Arte OMG: 14 assets aprobados, integrados y registrados | PASS — 12 íconos 1024² + fondo 1920×1080 (nativo 1536×864 reescalado Lanczos) + retrato 1024²; 3 lotes aprobados por el usuario en `art_previews/lot_{a,b,c}/approval.json`; `content/tsb/art/manifest.json`; `omg jobs --limit 200`: 14 `gen_image` (único modelo `openrouter/openai/gpt-image-2.5-flare`); arte visible en mercado, Consejo y boletín |
| C7 · Textos nuevos externalizados en `content/tsb/text/es.json` | PASS — 14 secciones y 287 claves de texto, 26 códigos de error; schema validado; pantallas nuevas sin literales nuevos; literales R1 preexistentes permitidos |
| C8 · Facciones AI con economía mínima automática | PASS — 13 facciones IA; tras 6 trimestres ≥3 cambian tesoro y ≥3 cambian stock; determinista sin RNG; loop de 2 años con IA real termina en 1339 Q1 con 2 crónicas |
| C9 · Harness R2 verde + UI smoke + MCP + copia limpia | PASS — harness R1 194/0; harness R2 **308/0** (R2-001…R2-308); UI smoke **278/0, 19 capturas 1920×1080**; MCP principal 30 frames y loop R2 240 frames exit 0; copia limpia sin `.git`/`.godot`: import exit 0, R1 194/0, R2 308/0, loop exit 0, UI 278/0, 0 archivos nuevos fuera de `.godot` |
| C10 · Reglas inmutables | PASS — TSB 6053 archivos / 2 571 107 754 bytes, 0 altas/bajas/cambios; `.git` raíz ausente y repo anidado preexistente `sovereigns-blood/.git` intacto; sin REA; Militar/Familia/Diplomacia siguen deshabilitados (R3/R4) y 1402/1453 congelados; arte solo OMG aprobado; `C:\Godot` y OMG sin modificar |

**Entregables R2:** [reporte QA R2](docs/qa/r2_report.md) (incluye auditoría AG-4 en §12 y anexo KIMI en §13), [evidencia R2](docs/qa/evidence/r2/), [Plan AG-0 R2](docs/plans/r2_ag0_plan.md), decisiones **D-088 (RNG/save v2)**, **D-089 (economía)** y **D-090 (arte/manifiesto)** en [docs/decisions.md](docs/decisions.md), [content pack TSB-2](content/tsb/) con [manifiesto de importación](content/tsb/IMPORT_MANIFEST.md) y [manifiesto de arte](content/tsb/art/manifest.json), [skill del proyecto](.agents/skills/gk2f-godot-harness/SKILL.md), [README](README.md) y tag **`gk2f-r2`** (base `gk2f-r1`).

**Versiones verificadas:** OhMyGame `0.0.0-beta.6.4` (protocolo 1); plugin `godot 0.1.5`; plugin `openrouter 0.1.3` (imagen, clave configurada localmente por el usuario, no versionada); Godot `4.7.2.stable`; DeepSeek Harness `0.4.0-rc.1` con `dsh-mcp-manager 0.18.7`.

## Notas de cierre R2

- **Arte OMG:** 14 assets originales generados con `omg gen_image` (DSH MCP `ohmygame`) y el único modelo `openrouter/openai/gpt-image-2.5-flare`, en 3 lotes aprobados por el usuario en el chat antes de integrar (a: 12 íconos; b: fondo de mercado; c: retrato del Consejero). Previews, prompts y aprobaciones en `docs/qa/evidence/r2/art_previews/`; sin rechazos. El fondo se generó a 1536×864 y se reescaló a 1920×1080 con Lanczos.
- **OMG/MCP:** `omg status` final: `Jobs running: 0`, carpeta `C:\Proyectos\gk2f`; `omg mcp-clients`: `dsh-mcp-manager` 38 llamadas acumuladas (18 al cierre de R1); `omg jobs --limit 200`: 14 `gen_image`, 12 `godot_run` (R1 + R2 del lead + auditoría) y consultas de solo lectura. No se usó el servidor MCP `godot` ajeno a OMG.
- **TSB:** solo lectura; inventario antes/después idéntico (6053 / 2 571 107 754 bytes, 0 cambios); `C:\Proyectos\TSB\.git` no existe; el repo anidado preexistente `sovereigns-blood/.git` ya estaba en la línea base y no se tocó; no se hizo `git init`.
- **REA:** no se leyó, copió ni publicó `REA_GK2_report.md` ni ningún informe REA.
- **R1:** no se reabrió; su harness sigue verde (194/0) y su evidencia está intacta. El UI smoke R1 (`tests/ui_smoke.gd`) queda histórico: sus aserciones de «Economía deshabilitada / 12 regiones de muestra» están superadas por diseño; el UI smoke R2 cubre los flujos R1 con las nuevas expectativas.
- **`.godot/` y `.ohmygame/`** no se versionan; en un clon nuevo ejecutar una vez `godot --headless --editor --path . --import --quit`. Los `.uid` de scripts y los `.import` del arte sí se versionan. El repo incluye `.gitattributes` (`* text=auto eol=lf`; PNG binarios) para que los JSON de `content/tsb/data/` conserven LF y sus SHA-256 también en clones Windows (un `core.autocrlf=true` global los convertiría a CRLF).
- **Auditoría AG-4:** subagente `ag4-r2`, solo lectura, antes del commit/tag. Veredicto **C1–C10 PASS con observaciones, 0 bloqueantes, 1 MAYOR y 4 MENORES**. El MAYOR (Economía habilitada y con gasto en la ruta de muestra R1/save v1) se corrigió con el gate de campaña en Consejo y `EconomySystem` (`campaign_only`) y test de no-gasto; también se corrigieron el fixture v1 (ahora save real archivado de `gk2f-r1`), las redacciones documentales, la pureza de datos y las aserciones débiles, y se documentaron el volumen por operación, la cola por región y la captura duplicada. Detalle y resolución en [reporte §12](docs/qa/r2_report.md#12-auditoría-independiente-ag-4).
- **Pendientes de acción humana para cerrar R2:** ninguno.
- **Límites y notas:** mapa de 47 regiones (el GDD menciona ~60; no se inventan regiones); la IA mínima no consume RNG; el volumen de mercado es por operación; la cola de obra avanza en paralelo por región; `r2_cargar_partida.png` coincide byte a byte con `r2_mapa_campana_1338.png` (18 imágenes únicas de 19); el UI smoke escribe las 19 capturas y su manifiesto en `docs/qa/evidence/r2/` y debe ejecutarse en copia o restaurar con `git checkout -- docs/qa/evidence/r2`; detalle completo en [reporte §10](docs/qa/r2_report.md#10-desviaciones-límites-y-notas).

## Historial

- **R2 — CERRADA** (tag `gk2f-r2`, base `gk2f-r1`): economía jugable; C1–C10 PASS; 14 assets OMG aprobados; harness R2 308/0; UI smoke 278/0 con 19 capturas; MCP 30/240 frames; TSB intacto. Reporte: [docs/qa/r2_report.md](docs/qa/r2_report.md). Decisiones D-088/D-089/D-090.
- **R1 — CERRADA** (tag `gk2f-r1`, commit `e5b26260`): núcleo jugable (turno/estaciones/PG, mapa de muestra, Consejo navegable, boletín, crónica, guardado); harness 194/0; UI smoke 180/0 con 18 capturas; reporte en [docs/qa/r1_report.md](docs/qa/r1_report.md). Decisiones D-085/D-086/D-087.
- **R0 — CERRADA** (tag `gk2f-r0`, commit `9f7eb44`): OMG `0.0.0-beta.6.4` + MCP + plugin `godot 0.1.5`; C1–C6 PASS; reporte en [docs/qa/omg_install_report.md](docs/qa/omg_install_report.md). D-084.

## Próxima fase

**R3 — no iniciada.** Militar, Familia y Diplomacia siguen deshabilitados con su fase (R3/R4) y los escenarios 1402/1453 congelados. Cualquier inicio de R3 requiere instrucción separada; la próxima fase debe usar la misma API de gating/PG y añadir sus propias órdenes y pruebas.
