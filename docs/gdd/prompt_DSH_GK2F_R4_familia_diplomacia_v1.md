# Prompt DSH — GK2F Fase R4: Familia, Diplomacia y Gobernadores

**Fecha:** 2026-12-29
**Base:** tag `gk2f-r3` (commit `87e0ca1c…`, verificación externa KIMI: **APROBADO**)
**Resultado esperado:** ministerios Familia y Diplomacia jugables, gobernadores y comandantes asignables, apoyo popular, paz (hoy la guerra es permanente), save v4, tag anotado `gk2f-r4`.
**Contexto:** R0 (OMG) → R1 (núcleo) → R2 (economía) → R3 (militar, N1/N2/N3, IA militar determinista, save v3, 264 assets TSB transferidos, 0 generación OMG) están cerrados y verificados. `council_actions.json` ya contiene las 7 acciones de Familia/Diplomacia como datos (fase R4, deshabilitadas): `family_marriage`, `family_educate`, `family_tree`, `diplomacy_alliance`, `diplomacy_tribute`, `diplomacy_vassal`, `diplomacy_bribe`.

## 0. Rol y modo de trabajo

- AG-0 lidera con plan escrito (`docs/plans/r4_ag0_plan.md`) antes de tocar código; luego ejecución por criterios C1→C10. AG-1..AG-5 implementan; **AG-4 audita de forma independiente (solo lectura + reproducción en copia temporal propia) antes del tag**, con dictamen y, si procede, bloqueantes B-n/mayores M-n/menores m-n y regresiones nuevas numeradas.
- Modo conservador: harnesses anteriores intactos y verdes; decisiones nuevas como D-094 (familia/herencia), D-095 (diplomacia/paz/tratados), D-096 (gobernadores/comandantes/apoyo/IA diplomática) en `docs/decisions.md`.
- DSH usa **solo** el servidor MCP `ohmygame` (nunca el MCP `godot` ajeno). Evidencia en `docs/qa/evidence/r4/`. README, STATUS y skill `.agents/skills/gk2f-godot-harness/SKILL.md` actualizados al cierre. Cierre con **tag anotado `gk2f-r4`** sobre el commit final (main apunta al mismo commit, árbol limpio).
- Idioma del juego y de los textos nuevos: español. Textos nuevos **externalizados** en `content/tsb/text/es.json` (secciones `family`, `diplomacy`, `help.*`), sin literales prohibidos en pantallas nuevas (comprobación estática + UI smoke).

## 1. Alcance de R4

R4 habilita Familia y Diplomacia en el Consejo (hoy deshabilitadas con fase R4), añade gobernadores por región, comandantes de ejército asignables y apoyo popular por facción, e integra **la paz** con el sistema de guerra permanente de R3. Todo por datos y fórmulas propias calibradas y documentadas (paridad M-08/M-09/M-10/M-11 del GDD: mismas mecánicas, expresión original).

### 1.1 Datos (content pack)

- **`content/tsb/data/family.json` (nuevo):** por facción (14): gobernante inicial (nombre coherente con el comandante de `military.json`, edad, **vigor cur/max M-08**), cónyuge, hijos (edad, formación en curso); cortesanos menores (pool de personajes asignables); tasas: fertilidad anual, tabla de mortalidad por edad (propia, documentada), peste (probabilidad/efecto, evento), mayoría de edad (16); formaciones de educación (p. ej. marcial / cortesana / eclesiástica) con efectos calibrados y documentados en Mando/vigor/prestigio al llegar a la mayoría y al heredar; reglas de herencia con **fallback sin cónyuge** (regla D-068f ya probada en TSB).
- **`content/tsb/data/diplomacy.json` (nuevo):** relación por pares de facciones en rango continuo [-100, +100] (iniciales: vecindad e historia propias, p. ej. Francia–Inglaterra muy baja); umbrales de aceptación de propuestas (fórmula determinista propia documentada: relación, potencia relativa, postura); alianza (duración 1–5 años, **cuenta regresiva visible**, bloquea ataques mutuos); tributo (oro por periodo, incumplimiento ⇒ caída de relación / casus belli); vasallaje (ratio mínimo de potencia del señor, tributo, gobernador asignable por el señor en regiones del vasallo); soborno (coste base, ganancia de relación con **rendimiento decreciente**); paz (condiciones de aceptación, **paz forzosa N años**, romperla ⇒ penalización de prestigio/relación); casus belli por eventos.
- **`content/tsb/schema/family.schema.json` y `diplomacy.schema.json`** (JSON Schema 2020-12) y validación en harness.
- Los 14 gobernantes iniciales son los 14 comandantes ya existentes en `military.json` (mismo nombre/Mando/vigor); coherencia exigida y verificada en harness.

### 1.2 Familia (Consejo → Familia; 3 acciones)

- **`family_marriage` (1 PG):** proponer un enlace dinástico a otra casa. Requisitos: hijo/a en edad de casar (o viudez del gobernante, regla propia documentada). Aceptación según regla de `diplomacy.json`. Efecto: bonificación importante de relación con esa facción durante N años y entrada en crónica.
- **`family_educate` (1 PG):** elegir la formación de cada hijo menor; efectos al mayoría y al heredar (stats del heredero).
- **`family_tree` (0 PG):** consulta del árbol, sucesión, edades y vigor cur/max; sin coste.
- **Eventos** (nacimientos, muerte por edad/enfermedad, peste): usan **el RNG del motor persistido** (`engine.rng`), nunca RNG propio sin semilla; entradas en crónica y boletín.
- **Herencia:** al morir el gobernante, el heredero se determina por las reglas de `family.json` (mayor de edad; **fallback sin cónyuge D-068f**). El nuevo gobernante **sustituye al comandante de facción** (el Mando de la facción pasa a ser el del heredero según educación/edad), con efecto real en la fórmula de poder R3 y entrada en crónica. Si el heredero es menor de edad, documentar la simplificación elegida (p. ej. regencia con Mando reducido) en D-094.

### 1.3 Diplomacia (Consejo → Diplomacia; 5 acciones)

- Las 4 acciones de datos (`diplomacy_alliance`, `diplomacy_tribute`, `diplomacy_vassal`, `diplomacy_bribe`) quedan operativas (1–2 PG cada una, gating booleano con prefijos de orden) y se añade **`diplomacy_peace` (nueva, 1 PG)**.
- **Paz (integración R3):** hoy la guerra es permanente. R4 permite proponer paz solo estando en guerra; aceptación según relación/potencia/duración de la guerra (regla determinista documentada). Al firmar: cese de hostilidades, **paz forzosa N años**; atacar dentro de la paz forzosa rompe la paz con penalización de prestigio y relación (cuantía en `diplomacy.json`).
- **Ocupación:** se mantiene la regla R3 (dueño efectivo cambia, producción para el ocupante, sin anexión formal); al firmar paz, las regiones ocupadas quedan en manos del ocupante (coherente con R3; documentar en D-095).
- **Tratados activos con cuenta regresiva visible** (años restantes) en la pantalla de diplomacia y en la ficha de facción del mapa.
- **Vasallaje:** el jugador puede ofrecerse como vasallo a una facción suficientemente más poderosa (ratio mínimo en datos) y recibir ofertas; el señor cobra tributo y puede asignar gobernador en regiones del vasallo; el vasallo acompaña al señor en sus guerras (comportamiento exacto documentado en D-095).

### 1.4 Gobernadores, comandantes y apoyo popular

- **Gobernadores:** slot por región; personajes asignables = familia + cortesanos de `family.json`; asignar/quitar 1 PG; efecto propio calibrado y documentado (p. ej. +10 % de producción y +apoyo en la región) en D-096.
- **Comandantes de ejército:** cada ejército lleva comandante (por defecto el gobernante); asignar un personaje con Mando distinto cambia el factor de mando de ese ejército en la fórmula de poder R3 (extensión por ejército; la fórmula y sus constantes no cambian).
- **Apoyo popular:** métrica 0–100 por facción derivada de eventos (guerras, ocupaciones, saqueos, carencias de bienes R2, bodas, tratados); visible en **boletín** (línea propia) y crónica; efecto calibrado propio documentado (p. ej. apoyo < 25 ⇒ penalización de PG máximos; > 75 ⇒ prestigio anual positivo). Sin sistema de impuestos nuevo: usa los eventos ya existentes.

### 1.5 IA en R4

- **IA diplomática determinista** (tabla de aceptación por relación/potencia/postura; sin consumir el RNG del jugador): evalúa las propuestas del jugador, propone paz cuando está agotada (potencia relativa baja o guerra larga), puede ofrecer alianzas/tributo según postura. Documentar la regla en D-096.
- **IA de familia:** educa a sus hijos según postura; resuelve herencias al morir sus gobernantes (el Mando de su facción se actualiza como el del jugador).
- **IA de gobierno:** asigna gobernadores con regla simple (personaje con más vigor a la región más rentable).
- **Límite explícito:** sin IA estratégica completa (sin conspiraciones, objeticos largos ni personalidades profundas → R5).

### 1.6 Guardado v4

- `SAVE_VERSION` 3→4. Estado nuevo: Dynasty (personajes, edades, vigor, educaciones, sucesión) y Diplomacy (relaciones, tratados con cuenta regresiva, vasallajes, apoyo, gobernadores, comandantes asignados).
- **Migraciones:** v3→v4 con defaults (dinastía mínima: gobernante actual según `military.json` con edad/vigor por datos, relaciones neutrales 0, sin tratados); v2/v1/v0 siguen cargando con defaults y la muestra R1 sigue mostrando Familia/Diplomacia deshabilitadas (`campaign_only`).
- **Roundtrip exigido:** guardar con tratados activos, boda reciente, heredero menor educándose y gobernadores/comandantes asignados ⇒ al cargar, hash canónico idéntico, RNG (rng_state/rng_position) exacto y estado diplomático/dinástico intacto. Roundtrip también con herencia pendiente (muerte del gobernante programada por edad).

### 1.7 Arte — directiva de ahorro (igual que R3)

1. **Transferir primero:** los 14 retratos 256×256 ya transferidos en R3 se usan en las pantallas de familia y diplomacia (gobernante, cónyuge, candidatos al matrimonio, gobernantes de otras casas, gobernadores). 2) **Generar solo si hay un hueco imprescindible:** preview + aprobación explícita del usuario + registro en `manifest.json` (SHA-256, prompt, modelo, `approved` solo tras aprobación). 3) Placeholder plano como último recurso. **Se espera 0 generación en R4.** Decisiones en `docs/qa/evidence/r4/art_audit.md`; si se transfiere algo nuevo de TSB, añadirlo a `manifest.transferred` con `source_sha256` y a `IMPORT_MANIFEST.md`.

## 2. Reglas inmutables

1. **TSB intacto:** `C:\Proyectos\TSB` es de solo lectura; verificación por inventario antes/después (archivos, tamaños, mtime; repo anidado `sovereigns-blood/.git` preexistente intacto; sin `git init` en la raíz de TSB).
2. **Sin REA:** no leer, copiar ni publicar `REA_GK2_report.md` ni nada de `TSB/sovereigns-blood/docs/rea/`.
3. **100 % original:** jamás datos, nombres, arte, píxeles, paletas ni textos de Koei ni de obras protegidas; paridad de mecánicas con expresión propia.
4. **Escenarios congelados:** `ENABLED_CAMPAIGNS=["dos_coronas_1337"]`; 1402/1453 siguen deshabilitados.
5. **Sin claves en el repo:** la clave de OpenRouter vive solo en configuración local de OMG; `.gitignore`/`.gitattributes` se respetan (LF en JSON; los SHA-256 deben cuadrar también en Windows).
6. **Harness R1 intacto** (`tests/run_tests.gd` sin cambios; 194/0). En harness R2 solo se adaptan las 2 aserciones de versión de save a v4 (mismo mandato que en R3). Harness R3 intacto (412/0, incluidas las 35 regresiones AG-4).
7. No modificar `C:\Godot` ni reinstalar/actualizar OMG; no usar el MCP `godot` ajeno.

## 3. Criterios de aceptación C1–C10 (R4)

- **C1 · Datos:** `family.json` y `diplomacy.json` completos, validados contra sus schemas en harness; coherencia con los 14 comandantes de `military.json`; gobernantes iniciales con edad/vigor/Mando consistentes.
- **C2 · Paridad con cifras:** M-08/09/10/11 verificados con números reproducidos en el reporte. Ejemplos mínimos (ajusta y documenta los exactos en D-094/095/096): herencia con fixture (gobernante muere con dos hijos, uno menor educado en lo marcial ⇒ heredero con el Mando esperado; cónyuge excluido del fallback); alianza de 3 años con cuenta regresiva año a año; tributo anual descontado del vasallo al señor; soborno de 200 oro ⇒ +X de relación y un segundo soborno ⇒ menor ganancia (rendimiento decreciente); paz aceptada según la regla y paz forzosa que bloquea ataques N años; gobernador asignado ⇒ producción de su región con el bonus declarado.
- **C3 · Flujos UI:** UI smoke R4 con capturas 1920×1080 de: matrimonio aceptado y rechazado, educar heredero, árbol dinástico, propuesta de alianza, tributo, vasallaje, soborno, **paz firmada**, **romper la paz** (penalización visible), gobernador asignado, comandante asignado a un ejército, **herencia por muerte del gobernante** (cambio de retrato/Mando), apoyo popular en boletín, tratados con cuenta regresiva. Ayuda contextual «?» y Consejero en cada pantalla nueva; `_audit_enabled_buttons` en cada pantalla (0 botones muertos).
- **C4 · Órdenes y rechazos:** todas las órdenes nuevas por la API de gating/PG de R1 (booleano, prefijo de orden, 1 uso/trimestre) con rechazos por código **sin gastar PG ni oro**: `campaign_only`, `no_suitor`, `no_children`, `relation_too_low`, `already_allied`, `treaty_active`, `peace_forced`, `not_at_war` (paz), `vassal_too_weak`, `insufficient_gold`, `insufficient_pg`, `order_used`, `invalid_target`, más los que el plan justifique. Cada código con texto en `es.json`.
- **C5 · Guardado v4:** roundtrip con estado dinástico/diplomático complejo (hash canónico idéntico, RNG exacto); migraciones v3→v4, v2→v4 y muestra v1/v0 verificadas; la partida guardada con batalla táctica activa de R3 sigue cargando (estado militar + diplomático).
- **C6 · Arte:** 0 generación esperada; retratos TSB usados en las pantallas nuevas; `art_audit.md` (r4) con decisión por necesidad; `manifest.transferred` sin altas no justificadas; si no hubo generación, no hay `art_previews` nuevas.
- **C7 · Textos:** secciones `family`, `diplomacy` y ayudas nuevas en `es.json` validadas contra `text.schema.json`; comprobación estática de literales prohibidos (R3-341 sigue verde) + UI smoke.
- **C8 · IA:** determinismo documentado (mismas entradas ⇒ mismas decisiones; no consume el RNG del jugador salvo eventos propios con semilla registrada); la IA propone paz, firma tratados, hereda gobernantes y asigna gobernadores; el jugador percibe la diferencia de posturas en 2 años de loop.
- **C9 · Pruebas:** R1 194/0, R2 308/0, R3 412/0, **harness R4 nuevo** con aserciones numeradas R4-### (todas las anteriores verdes), **UI smoke R4** con conteo declarado (PASS/FAIL/CAPTURES) y capturas verificables, **loop R4** de 2 años con diplomacia activa (guerras que terminan en paz, tratados, herencias IA) `exit 0` con hash declarado, **copia limpia** (sin `.git`/`.godot`/`.ohmygame`: import 0 archivos nuevos, harnesses, loops, UI smoke, sin `.import` en evidencia), **MCP** `godot_run` 30 y 300 frames `exit 0`.
- **C10 · Reglas inmutables:** inventario TSB idéntico (0 altas/bajas/cambios); sin REA; sin arte no aprobado ni fuera de TSB; sin sistemas R5/R6 (sin audio, sin exportación, sin escenarios 1402/1453); economía R2 y fórmulas de batalla R3 sin regresión (salvo la extensión comandante-por-ejército declarada); `C:\Godot` y OMG sin cambios.

## 4. Evidencia y cierre exigidos

- `docs/qa/r4_report.md`: criterios C1–C10, plan AG-0, desviaciones documentadas y **anexo «Verificación externa KIMI»** con la lista de contrastación (misma estructura que el anexo de R3): (a) repo/GDD/prompt/reporte/decisiones D-094/095/096/README/STATUS/skill; (b) vigencia del tag `gk2f-r4` y commit final; (c) datos y schemas; (d) hashes de capturas y arte contra `manifest.json`/`IMPORT_MANIFEST.md`/`art_audit.md`; (e) ejecución en copia limpia con conteos y hashes; (f) reglas inmutables. Declarar explícitamente lo que no sea verificable desde fuera.
- `docs/qa/evidence/r4/`: `harness.log`, `ui_smoke.log`, `loop_r4.log`, capturas 1920×1080 + `capture_manifest.json` + `SHA256SUMS`, `clean_copy_check.log`, `c10_tsb_integrity_check.txt`, `art_audit.md`, `omg_jobs.txt`/`omg_models.txt`/`omg_status_final.txt`, `mcp_godot_run_main.log`, `mcp_godot_run_loop.log`.
- El UI smoke R4 regenera `docs/qa/evidence/r4`: ejecútalo en copia temporal o restaura con `git checkout -- docs/qa/evidence/r4` (hashes de referencia en el reporte §capturas).

## 5. Exclusiones de R4 (no hacer)

- Sin IA estratégica completa, conspiraciones ni objetivos largos (R5); sin refinamiento táctico N3 ni simulaciones de calibración larga (R5); sin audio/música, exportación ni `gk2f-1.0` (R6); sin escenarios 1402/1453; sin anexión formal de regiones (sigue la ocupación con dueño efectivo de R3); sin cambiar las fórmulas de batalla de R3 ni la economía de R2; sin nuevos sistemas de impuestos.

## 6. Primer paso

AG-0: lee este prompt completo, README, STATUS, GDD (`docs/gdd/`), decisiones D-091/092/093 y el reporte R3; redacta `docs/plans/r4_ag0_plan.md` con descomposición por criterios, asignaciones AG-1..AG-5, riesgos y calibraciones propuestas (con cifras); a continuación ejecuta C1→C10. AG-4 audita antes del tag; el lead re-verifica tras AG-4 y solo entonces crea el tag `gk2f-r4`.
