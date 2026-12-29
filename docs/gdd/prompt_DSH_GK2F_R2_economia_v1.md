# Prompt DSH — GK2F Fase R2: Economía jugable (mercado, oficios, expediciones, construcción)

**Pégalo en DSH como mensaje único de arranque de fase.** Es la Fase R2 del motor GK2F. La Fase R1 está **cerrada y verificada APROBADO por Kimi** (tag `gk2f-r1` → commit `e5b26260`, C1–C10). No reabras R1; construye sobre ella.

---

## 0. Rol y modo de trabajo

Actúa como el equipo AG-0…AG-5 del GDD del motor (docs/gdd/GDD_Motor_GK2_Fiel_v1.md) con DeepSeek Harness 0.4.0-rc.1. Redacta primero el plan de fase en `docs/plans/r2_ag0_plan.md` (reparto, contratos, criterios C1–C10 de esta fase, riesgos) y ejecútalo. Usa el servidor MCP **`ohmygame`** (stdio, `C:\Users\horac\AppData\Local\omg\bin\omg.exe mcp`, cwd `C:\Proyectos\gk2f`) y **jamás** el servidor MCP `godot` ajeno a OMG. Mantén las prácticas ya consolidadas: `godot_run` headless tras cada commit significativo, `godot_status` al inicio de sesión, `status`/`project_files` para confirmar cwd, `search` para verificar API de Godot 4.7 sin adivinar, disciplina `jobs`/`job_wait`, y la skill de proyecto `gk2f-godot-harness`.

## 1. Alcance de R2 — Economía jugable

Habilita el ministerio de **Economía** del Consejo con lógica real, pruebas y arte original, cumpliendo la paridad mecánica de las filas de economía de la tabla M-01…M-18 del GDD del motor §2 (mercado bloqueado sin mercaderes, 12 bienes con precios base anclados, tablas de precio por zona cultural con ~20 % de recargo en comercio interzonal, producción según oficios×terreno×clima Köppen, función de mejor comercio para expediciones, ingresos/gastos reales en el boletín). Cada orden pasa por la API de gating/PG de R1 (`can_issue_order`/`issue_order`) y consume PG. **Cero botones muertos**: solo se habilita lo implementado y probado; lo que quede fuera sigue `disabled=true` con su etiqueta de fase.

El contenido concreto (nombres, facciones, cifras de campaña) vive en el **content pack** `content/tsb/`; el motor consume datos, nunca nombres de contenido (Norma de oro §1.1 del GDD de TSB-2). Arranca la campaña MVP «Dos Coronas» 1337 con la flag `ENABLED_CAMPAIGNS = ["dos_coronas_1337"]`; los escenarios 1402/1453 siguen congelados.

### 1.1 Content pack (`content/tsb/`)

- `content/tsb/data/goods.json` — los 12 bienes con precio base: grano 10, pescado 12, sal 15, madera 15, lana 25, vino 30, hierro 35, pieles 40, armas 60, caballos 60, seda 70, especias 80 (anclas del GDD TSB-2 §5) + categoría y icono.
- `content/tsb/data/economy.json` — producción/consumo por región según terreno, cultura y Köppen; oficios disponibles; mejoras constructibles; parámetros de expediciones.
- `content/tsb/data/culture_zones.json` — 6 zonas culturales (occidental, ibérica, italiana, balcánica, esteparia, mameluca) con recargo interzonal ~20 %.
- `content/tsb/data/factions.json` — facciones de la campaña con tesoro, prestigio, mercaderes iniciales y facción jugable (Francia).
- `content/tsb/data/regions.json` — el mapa completo de la campaña (sustituye a las 12 de muestra de R1, mismo schema + campos económicos). Hereda la teselación solo si procede de datos originales TSB; cualquier archivo transferido desde `C:\Proyectos\TSB` se registra en **`content/tsb/IMPORT_MANIFEST.md` con SHA-256** de origen y destino. TSB sigue siendo de solo lectura.
- Schemas JSON 2020-12 de **todos** los datasets nuevos y validación en harness. Decisión de localización: implementa `content/tsb/text/es.json` para los textos nuevos de economía y documenta el patrón (el español sigue siendo el idioma base).

### 1.2 Mecánicas implementadas (todas con harness + UI smoke)

1. **Abrir mercado** — acción del Consejo (PG según GDD). **Bloqueada si el reino no tiene mercaderes asignados** (paridad: sin mercaderes no hay mercado), con mensaje claro en UI y en el Consejero. Pantalla de mercado: lista de bienes con precio regional = base × factor regional × (1,2 si la zona cultural del origen/destino es distinta), compra/venta contra el tesoro, stock del reino por bien.
2. **Asignar oficios** — por región **propia solamente**: el motor rechaza la reasignación en regiones de facciones ajenas (test explícito; cierra el bug heredado de TSB). Oficios: agricultura, artesanía, comercio (y los que defina economy.json). Producción trimestral = f(oficio asignado, terreno, cultura, Köppen) entrando al stock y al boletín.
3. **Enviar expedición** — flujo guiado paso a paso (el playtest de TSB mostró que esto era opaco): elegir destino, asignar mercaderes y capital, estimación de beneficio con la función de mejor comercio, riesgo según ruta. Resolución en N trimestres con retorno de mercancías u oro. Ayuda contextual «?» dedicada y Consejero explicando cada paso.
4. **Construir** — mejoras en región propia (economy.json: coste oro + PG, efecto, trimestres de obra); cola visible; efecto activo al terminar.
5. **Boletín económico real** — la categoría «Ingresos y gastos» muestra desglose de producción, comercio, salarios/mantenimiento y construcción del trimestre; «Eventos» puede recibir eventos económicos (ej. cosecha/abundancia, escasez) por trimestre con RNG.
6. **Facciones AI** — economía mínima automática (producen y comercian por reglas simples) para que el mundo avance; la IA estratégica completa es de fases posteriores.

### 1.3 Persistencia del RNG (obligatorio en R2)

La economía consume RNG (mercado, eventos, expediciones). Implementa la persistencia del **estado del RNG** en `GameState` (semilla + posición/contador), migración `SAVE_VERSION = 2` con defaults para saves v1 (cargan con nuevos campos por defecto y RNG re-sembrado), y pruebas: partida → varios trimestres con eventos → guardar → cargar → continuar produce la **misma secuencia** que no cargar. Registra la decisión como D-088.

### 1.4 Arte original con OMG — AUTORIZADO desde R2

**Decisión del usuario (2026-12-28): la generación de arte con OMG está autorizada a partir de esta fase R2.** Reglas inquebrantables:

- Todo asset generado se registra en **`content/tsb/art/manifest.json`**: SHA-256 del archivo, prompt exacto, herramienta/modelo, fecha, autoría «OMG generado», y verificación de originalidad (nunca «recrear al estilo de» obra protegida; cero referencias a Koei; estilo propio del proyecto TSB).
- Las herramientas con confirmación (`yes`) se aprueban con `yes:true` **solo después de mostrar el preview al usuario** y recibir su aprobación. Presenta cada lote de previews en el chat y espera. Nada de auto-aprobación en cadena.
- Si el usuario rechaza un asset, se regenera con prompt ajustado o se sustituye por placeholder plano; el rechazo queda anotado en el manifiesto.

Assets de R2 (lotes pequeños, previews por lote): **(a)** 12 íconos de bienes (grano, pescado, sal, madera, lana, vino, hierro, pieles, armas, caballos, seda, especias), estilo miniatura/pintura histórica sobria coherente con TSB; **(b)** 1 fondo de pantalla de mercado 1920×1080 (tablón medieval sobrio, sin texto); **(c)** 1 retrato del Consejero de economía (miniatura medieval original). Los íconos se usan en mercado/boletín; el fondo y el retrato en las pantallas correspondientes. Acredita con `omg models`/`omg jobs` (al cierre) que los únicos modelos generados son los aprobados y registrados.

## 2. Reglas inmutables (se repiten porque no negociables)

1. **Producción 100 % original:** cero datos, nombres, arte, píxeles, paletas o textos de Koei en el repo o el juego. La paridad es de mecánica (tabla M-01…M-18), la expresión es original. `REA_GK2_report.md` no se lee, copia ni publica (la paridad económica ya está trazada en el GDD §2; no necesitas REA para R2).
2. **TSB es de solo lectura** (`C:\Proyectos\TSB`): sin escrituras, sin `git init`; cualquier transferencia va con `IMPORT_MANIFEST.md` + SHA-256.
3. **Cero botones muertos** y ninguna acción habilitada sin lógica y prueba.
4. **Escenarios 1402/1453 congelados.** Campaña única «Dos Coronas» 1337.
5. `C:\Godot` y la instalación de OMG no se modifican.
6. El UI smoke de R1 escribía capturas versionadas: en R2 escribe las nuevas capturas en `docs/qa/evidence/r2/` y genera allí su propio `SHA256SUMS` + `capture_manifest.json`.

## 3. Criterios de aceptación C1–C10 (R2)

| ID | Criterio |
|---|---|
| C1 | Content pack `content/tsb/` completo (goods, economy, culture_zones, factions, regions campaña) con schemas y validación en harness; flag `ENABLED_CAMPAIGNS`; `IMPORT_MANIFEST.md` si hubo transferencias de TSB. |
| C2 | Paridad económica: mercado bloqueado sin mercaderes (test), precios base de los 12 bienes exactos, recargo interzonal ~20 % (test con cifras), producción por oficios×terreno×Köppen (test), función de mejor comercio en expediciones (test). |
| C3 | Las 4 acciones de Economía del Consejo habilitadas, consumen PG vía la API R1 y funcionan de punta a punta en UI smoke: mercado (compra/venta real contra tesoro y stock), asignar oficios (rechazo en regiones ajenas testeado), expedición (flujo guiado + resolución a los N trimestres), construir (cola, coste, efecto al terminar). |
| C4 | Boletín «Ingresos y gastos» con desglose real del trimestre; eventos económicos por trimestre; el Consejero explica cada acción nueva y la «?» de expedición es un paso a paso. |
| C5 | RNG persistido: save→load→continuar reproduce la misma secuencia de eventos (test); `SAVE_VERSION=2` y migración v1→v2 con defaults (tests con saves v1 reales); los saves nuevos cargan en la UI. |
| C6 | Arte OMG: los 14 assets aprobados por el usuario integrados en UI, registrados en `content/tsb/art/manifest.json` con SHA-256+prompt+fecha; `omg models`/`omg jobs` de cierre acreditan que solo existen los aprobados; cero placeholder plano en las pantallas de economía salvo rechazos documentados. |
| C7 | Textos nuevos externalizados en `content/tsb/text/es.json` con patrón documentado; UI en español sin cadenas duras nuevas (las de R1 pueden migrar progresivamente, sin bloquear la fase). |
| C8 | Facciones AI con economía mínima automática: tras 4+ trimestres sus stocks/tesoros cambian según reglas (test headless). |
| C9 | Harness R2 verde (cuenta nueva de aserciones, todas numeradas) + UI smoke ampliado verde con ≥8 capturas nuevas 1920×1080 en `docs/qa/evidence/r2/` + los dos smokes MCP (`godot_run` escena principal 30 frames y loop de 2 años ≥240 frames) exit 0. Copia limpia sin `.godot/` verificada de nuevo. |
| C10 | Reglas inmutables: inventario TSB antes/después idéntico (6053 archivos / 2 571 107 754 bytes, 0 cambios), sin `.git` en TSB; sin REA; sin sistemas R3–R4 habilitados (Militar/Familia/Diplomacia siguen deshabilitados y etiquetados). |

## 4. Evidencia y cierre exigidos

- `docs/qa/r2_report.md` con: resumen C1–C10, plan AG-0 ejecutado, decisiones **D-088 (RNG/save v2), D-089 (mercado/expediciones), D-090 (arte y manifiesto)** y siguientes si aplica, §«Uso de capacidades OMG» con conteo de llamadas (`omg mcp-clients`), desviaciones y límites, hallazgos de una auditoría interna independiente (subagente revisor solo lectura, como AG-4 en R1).
- `docs/qa/evidence/r2/`: `harness.log`, `ui_smoke.log`, `clean_copy_check.log`, logs MCP (`mcp_godot_run_main.log`, `mcp_godot_run_loop.log`), `omg_models.txt`, `omg_jobs.txt`, `omg_status_final.txt`, `c10_tsb_integrity_check.txt`, capturas + `SHA256SUMS` + `capture_manifest.json`, y `art_previews/` con los previews mostrados al usuario (imagen + prompt + aprobado sí/no).
- Commit final de R1…R2 consolidado y **tag anotado `gk2f-r2`** sobre el commit final; `main` apuntando al mismo commit; árbol limpio.
- README y STATUS actualizados (estado R2, enlaces al reporte y al manifiesto de arte).

## 5. Exclusiones de R2 (no hacer)

- Militar, ejércitos, movimiento, batallas N1/N2/N3 → R3. Familia/dinastia → R4. Diplomacia → R4. IA estratégica completa → fase posterior. Audio/música → fase posterior (las 6 pistas CC0 de TSB se trasvasan con manifiesto cuando se integre audio). Exportación web/jugable en navegador → cuando haya gameplay completo.

## 6. Primer paso

Redacta `docs/plans/r2_ag0_plan.md` y empieza por los datos + schemas + mecánicas con harness (sin arte), dejando los lotes de arte para cuando la economía funcione y puedas mostrar previews integrados. Al terminar: publica, crea el tag `gk2f-r2` y genera el anexo de verificación externa para KIMI (mismo formato que el anexo del reporte R1).
