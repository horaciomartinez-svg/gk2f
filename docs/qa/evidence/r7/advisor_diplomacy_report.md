# R7 §2 + §3 — Consejero estilo GK2 y Diplomacia · Alianza persistente

**Fase:** R7 (mejoras tras dictamen del usuario)
**Línea base:** `gk2f-r6` = `e467e68` (sin commit ni tag en esta entrega; los cambios quedan en el árbol de trabajo)
**Ámbito:** `R7 §2` (Consejero: retrato desde el mapa + propuestas accionables en los 4 ministerios) y `R7 §3` (Diplomacia → Alianza: estado persistente «Aliados (X años restantes)», bloqueo de propuestas repetidas y expiración)
**Responsable:** agente `advisor-dip` (reparto del lead; sin tocar `economy_system.gd`, `military_system.gd`, `game_state.gd`, `save_manager.gd`, `ui_manager.gd`, `music_manager.gd`, `main_menu.gd`, `es.json`, `tests/run_r7_tests.gd` ni `tests/ui_smoke_r4.gd`)
**Resultado global:** **VERDE** — headless 243/0, UI smoke 167/0 con 15 capturas, regresiones R4/R5 sin fallos (ver tabla).

---

## 1. Resumen de resultados

| Comprobación | Resultado | Evidencia |
|---|---|---|
| R7 Consejero + Diplomacia (headless) | **PASS=243 FAIL=0** · `GK2F_R7_ADVISOR_DIPLOMACY_OK` | `advisor_headless_test.log`, `advisor_test_metrics.json` |
| R7 Consejero + Diplomacia (UI smoke GUI 1920×1080) | **PASS=167 FAIL=0 CAPTURES=15** · `GK2F_R7_ADVISOR_UI_SMOKE_OK` | `advisor_ui_smoke.log`, `advisor_ui_metrics.json`, `advisor_capture_manifest.json`, `advisor_SHA256SUMS` |
| Regresión R4 harness | **PASS=553 FAIL=0** · `R4_HARNESS_OK` | `advisor_regression_r4_harness.log` |
| Regresión R5 harness | **PASS=191 FAIL=0** · `R5_HARNESS_OK` | `advisor_regression_r5_harness.log` |
| Regresión UI smoke R4 (GUI) | **PASS=508 FAIL=0 CAPTURES=31** · `GK2F_R4_UI_SMOKE_OK` | `advisor_regression_ui_smoke_r4.log` |
| Regresión UI smoke R5 / intro (GUI) | **PASS=240 FAIL=0 CAPTURES=7** · `GK2F_R5_UI_SMOKE_OK` | `advisor_regression_ui_smoke_r5.log` |

Todas las cifras son de ejecuciones reales de Godot 4.7.2 en este árbol (ver §6 para reproducir).

---

## 2. R7 §2 — Consejero estilo GK2

### 2.1 Retrato del Consejero (pool R6)

- **Mapa (`ui/screens/map_screen.gd`):** panel `AdvisorPanel` (exterior, el mismo que conmuta el botón «Consejero: ON/OFF» del HUD, compatible con R1/R2) → dentro `AdvisorProposalPanel` con `AdvisorPortrait` (TextureRect de **120 px**; el marco mide 120×120 y la textura 110×110) + `AdvisorTitle` + `AdvisorBody` + `AdvisorEffect` + `AdvisorExecuteButton` («Hacerlo») + `AdvisorHint` + `AdvisorFeedbackLabel`. Vive en la **columna lateral derecha** (482 px), junto al mapa (`MapView`) y debajo del HUD: no lo tapa (aserción de no solapamiento y de viewport en el UI smoke).
- **Consejo (`ui/screens/council_screen.gd`):** panel `R7AdvisorProposalPanel` con `R7AdvisorPortrait` de **84 px**, dentro del panel izquierdo, bajo la lista de acciones y sobre el pie de ayuda; se refresca al cambiar de ministerio y al ejecutar.
- **Mapeo determinista (`R7Advisor.get_advisor_portrait_info`, `ui/r7_advisor.gd`):**
  1. `CourtPortraitMap.has_asset(facción_del_jugador, "consejero")` → `asset_path(facción, "consejero")` (consejero varón del pool R6).
  2. Si no existe, `has_asset(facción, "dama")` (consejera).
  3. **Fallback documentado:** `CourtPortraitMap.resolve_info(facción, {role:"advisor", gender:"male", age:65}, "advisor")` → sello del jugador → sello de respaldo `france` → primer asset del manifest; el resultado queda marcado con `fallback=true` y `source="court_portrait_map_fallback"`.
- Para Francia: `res://content/tsb/art/portraits/court/france_consejero.png` (256×256, `pool_role="consejero"`, `fallback=false`). Verificado también que **las 14 Casas** de la campaña resuelven retrato del pool sin fallback. Metadatos en el marco: `court_portrait_path`, `court_pool_role`, `court_portrait_faction`, `court_advisor_source`, `court_advisor_fallback` (QA).
- El nodo `AdvisorPortrait` **no** se usa en el Consejo (ahí el retrato es `R7AdvisorPortrait`) para no romper las aserciones R1–R5 que exigen que `AdvisorPortrait` sea el retrato OMG del Consejero de economía solo en contextos de Economía.

### 2.2 Propuestas accionables por área

La lógica vive en `ui/r7_advisor.gd` (`build_proposal(area, host)`, `build_map_proposal(host)`, `execute(area, host)`); la UI (`ui/r7_advisor_ui.gd`) solo pinta el diccionario y conecta el botón. `execute()` se niega a ejecutar si la propuesta no está `available` y usa **las mismas APIs y gating** que los ministerios (PG, orden usada, oro, límites):

| Área | Candidato determinista | API real invocada | Coste | Efecto medible | Feedback en pantalla |
|---|---|---|---|---|---|
| **Familia / educación** | Hijo **menor** educable (el heredero primero si es menor de 16; si el heredero ya es adulto, el hijo menor vivo de mayor edad; empate por id). Mejor educación por `command_bonus` de `family.json` (empate: id alfabético) → **marcial** (Cortesana→Marcial). Si el hijo ya tiene la mejor educación o la orden `family_educate:<hijo>` está usada, pasa al siguiente / bloquea con motivo. | `Family.educate(player, child_id, education)` | 1 PG (`family_educate`) | `education` del hijo: `cortesana → marcial`; **Mando esperado 40 → 44 (+4)** con la fórmula de `Family._heir_command` (50+2−12 → 50+6−12). Con heredero menor (fixture 14 años): `Family.get_heir().command` **40 → 44 (+4)**. Evento `education` en `dynasty.quarter_events`. | «Hecho: Juan recibe formación Marcial (antes Cortesana). Mando esperado 40 → 44 (+4).» |
| **Diplomacia / alianza** | Si hay una **oferta de alianza pendiente** al jugador: la mejor por relación → acción `accept_offer` (0 PG). Si no: Casa no aliada, no en guerra, sin oferta pendiente y con `evaluate_alliance(player, casa, 3).ok`; se elige la de **mayor relación** (empate: id). En la partida inicial: **Escocia** (relación 45; aceptación **87/55** con el ejército inicial de R7 §5; hasta 1340). | `Diplomacy.accept_offer(offer_id)` o `Diplomacy.propose_alliance(player, target, 3)` | 0 PG (aceptar) / 1 PG (`diplomacy_alliance:<casa>`) | Alianza real: `are_allied=true`, `years_remaining=3`, `until_year=1340`; relación +5; apoyo +3; orden/PG descontados; la siguiente propuesta ya no repite Escocia. | «Hecho: alianza firmada con Reino de Escocia durante 3 años (hasta 1340).» / «Hecho: aceptada la alianza pendiente con …» |
| **Economía / expedición** | Origen = `Economy.get_market_hub(player)`; destino = región **ajena** con **mayor beneficio esperado** según `get_best_trade(origen, destino, 2 mercaderes, 500 oro)` (empate: id de región); bien = mejor comercio de ese destino; capital usado = `capital_used`. Partida inicial: **Isla de Francia → El Cairo, Especias, 2 mercaderes, 432 oro, +374 oro esperado, riesgo 22 %**. Si no hay mercaderes → `no_merchants`; si no hay oro → `insufficient_gold`. | `Economy.send_expedition(player, origen, destino, mercaderes, capital)` | 2 PG (`economy_expedition`, 1 uso/trimestre) | Expedición en `state.economy.expeditions` (facción, destino, bien, mercaderes, capital, `expected_profit`), tesoro −432, mercaderes disponibles −2; misma orden en el trimestre → `order_used` sin gasto; al cambiar de trimestre vuelve a estar disponible. | «Hecho: expedición enviada a El Cairo con 2 mercaderes y 432 oro (Especias); beneficio esperado +374 oro, regresa en 2 trimestres.» |
| **Militar / reclutamiento** | Región propia con hueco en guarnición y cupo de reclutamiento del trimestre (R7 §6: `get_recruit_remaining/get_recruit_used`; si esos helpers no existieran, cae a la orden única antigua); se elige la de **menor guarnición** (empate: capital primero, luego id). Batallón = **mayor factor** asequible con tope de 300 oro (empate: menor coste, id) → **Caballeros teutónicos** (factor 15, 225 oro) en la partida inicial, en Isla de Francia. | `Military.recruit(player, region, unit_id, 1)` | 1 PG (`military_recruit:<región>:<n>`) | Guarnición de la región **0 → 1** batallón; tesoro −225; contador de cupo de la región = 1; segunda propuesta recluta otro batallón; con las demás regiones llenas, 4 reclutamientos en la capital y el 5.º queda **`recruit_limit`** sin gastar PG. | «Hecho: reclutado 1 Caballeros teutónicos en Isla de Francia por 225 oro (guarnición 0 → 1 batallones).» |

**Propuesta destacada del mapa:** `build_map_proposal()` = primera área con propuesta **ejecutable** en orden Familia → Diplomacia → Economía → Militar; si ninguna es ejecutable, la primera con candidato (bloqueada por PG/orden/oro); si no, Familia. Tras ejecutarla, el panel recalcula desde el estado y muestra la siguiente. En el UI smoke: mapa inicial → Familia (Juan); tras los 4 ministerios, el mapa ejecutó Diplomacia (alianza con Castilla) y el panel pasó a proponer la siguiente Casa (Papado de Aviñón, 66/55).

**Gating y motivos visibles:** cada propuesta expone `available`, `executable`, `advice_only`, `blocked_reason`, `title`, `motive`, `detail`, `effect`, `action`, `params`, `pg_cost`. El botón se deshabilita cuando no está `available` o cuando la dificultad no permite ejecución directa; el motivo se muestra en `AdvisorHint`/`R7AdvisorHint` y en el `tooltip` (p. ej. `insufficient_pg`, `order_used`, `recruit_limit`, `garrison_full`, `insufficient_gold`, `no_merchants`, `no_candidate`, `battle_active`, `campaign_only`).

### 2.3 Dificultad (política definida y documentada)

- **`principiante`:** el botón «Hacerlo» **ejecuta directamente** la propuesta (mismas APIs/gating que el ministerio). `state.advisor_enabled` arranca activado en esta dificultad.
- **Dificultades superiores** (`state.difficulty != "principiante"`, p. ej. `dificil`): el Consejero **solo aconseja**. La propuesta se sigue mostrando (título, motivo, efecto y coste), pero `advice_only=true`, `executable=false`, el botón queda **deshabilitado** con la nota «Solo consejo en dificultad «X»: el Consejero propone, pero ejecuta tú la orden desde el ministerio.», y `execute()` devuelve `{ok:false, reason:"advisor_advice_only"}` **sin tocar PG, tesoro ni estado**. No se añadieron dificultades nuevas a `new_game.gd` (solo existe el selector `principiante` actual); la política queda lista para cuando se añadan.
- **Muestra R1 (no campaña):** las 4 propuestas se bloquean con `campaign_only` y `execute()` devuelve `campaign_only` sin efectos; el panel sigue siendo visible/informativo.

### 2.4 Integración y compatibilidad

- **Mapa:** `map_screen.gd` sustituye el panel genérico `add_advisor("world_map", …)` por la construcción propia (`_build_advisor_panel`), conservando el nodo exterior `AdvisorPanel` (visible/toggle por `BaseScreen.refresh_advisor` y el botón del HUD) y añadiendo `refresh_advisor()` para recalcular la propuesta desde el estado.
- **Consejo:** `council_screen.gd` mantiene intactos `AdvisorPanel`, `AdvisorText` (texto de `help.<contexto>.advisor`), `AdvisorPortrait` de economía y `_show_feedback` (compatibilidad R1–R5). Añade `R7AdvisorProposalPanel` bajo la lista de acciones, `_refresh_r7_advisor()` y refresco en `_select_ministry()` / `refresh_advisor()`.
- **Ajustes de layout necesarios** (mismo archivo, sin cambiar textos ni acciones existentes):
  - La lista de acciones del Consejo pasa a un `ScrollContainer` (`ActionsScroll`/`ActionsList`): Diplomacia tiene 6 acciones y con el panel del Consejero ya no cabía; en Familia/Economía/Militar se ve completa sin scroll. Los botones `Action_*_Button` conservan nombre, texto, conexión y orden.
  - La hoja de ruta del Consejo pasa a un `ScrollContainer` (`RoadmapScroll`/`RoadmapBox`): con el retrato OMG del Consejero de Economía (R2) la columna derecha se recortaba por abajo (defecto preexistente, visible en `docs/qa/evidence/r2/r2_consejo_economia.png`); ahora hace scroll dentro de su panel. Las etiquetas de hoja de ruta que comprueban R3/R4 siguen presentes.
  - En el mapa el panel usa tipografía compacta (título 19, cuerpo 14, efecto 13) y, tras ejecutar, el resultado se muestra **en la línea de efecto** (verde/rojo) en lugar de añadir una fila extra: así el panel nunca crece por encima del HUD ni empuja el mapa fuera de 1920×1080. En el Consejo el resultado usa `R7AdvisorFeedbackLabel` bajo el botón.
- **R1/R2:** no se ejecutaron como regresión formal en esta entrega (no estaban en la lista del lead), pero se preservan los contratos que usan: `AdvisorPanel` visible/conmutable en el mapa, `AdvisorText`/`AdvisorPortrait` en el Consejo y pantallas de ministerio.

### 2.5 Resultados de test del Consejero

- **Headless (`advisor_headless_test.log`, 243 aserciones):** retrato (Francia + 14 Casas + fallback); Familia (hijo menor y fixture de heredero menor: Mando 40→44, +4; PG; evento; sin candidato; sin PG; orden usada); Diplomacia (Escocia 87/55, alianza real 3 años/1340, relación +5, apoyo +3, 1 PG; oferta pendiente aceptada sin PG); Economía (mejor destino, 2 mercaderes, 432 oro, +374 esperado, expedición registrada, −2 PG, −tesoro, sin mercaderes, sin oro, `order_used` y re-disponible al siguiente trimestre); Militar (unidad/región deterministas, +1 batallón, −oro, 1 PG, cupo R7 §6 con 4 reclutamientos y 5.º bloqueado, sin oro, sin PG); dificultad (`principiante` ejecuta / `dificil` solo consejo sin gasto); muestra R1; mapa (propuesta destacada y rotación).
- **UI smoke (`advisor_ui_smoke.log`, 167/0, 15 capturas):** mapa (retrato 120 px con metadatos del pool, propuesta, botón, no solapamiento con `MapView`, viewport, toggle del HUD); los 4 ministerios (panel, retrato 84 px, título/texto, botón habilitado y conectado, clic real → feedback «Hecho: …», cambio de estado, HUD sincronizado, propuesta recalculada, auditoría de botones habilitados sin conexión = 0); ejecución desde el mapa; Diplomacia (ver §3).

---

## 3. R7 §3 — Diplomacia · Alianza persistente, bloqueo de repetición y expiración

### 3.1 Duración y expiración

- **Duración estándar:** la ya definida en `content/tsb/data/diplomacy.json` → `alliance.default_years = 3` (rango 1–5, `min_years=1`, `max_years=5`). No se modificó el JSON ni el schema: el Consejero y la UI leen `alliance.default_years`, `alliance.pg_cost`, `alliance.relation_gain`, `alliance.support`.
- **Cálculo:** al firmar en el año `Y` con `N` años: `since_year=Y`, `until_year=Y+N`, `years=N`. Pagado/recibido: `years_remaining = max(0, until_year − year)` (`Diplomacy.get_alliance` / `get_alliance_status`). `are_allied` exige `until_year > year`.
- **Expiración:** `Diplomacy.resolve_quarter` (Q4) llama a `_expire_treaties(player)` con `limit = year + 1`, que elimina las alianzas con `until_year <= year + 1` y emite el evento `treaty_expired` («Expira el tratado con Reino de Escocia»). Resultado verificado con `engine.end_turn()` reales: **1337 → 3 años; 1338 → 2; 1339 → 1; al cerrar Q4 1339 (año 1340) caduca** y se borra de `state.diplomacy.alliances`; `are_allied=false`, `get_alliance={}`, `get_alliances=[]`, texto «Sin alianza».
- **Re-proponible tras caducar:** en 1340, una vez rescindida la oferta que la IA puede dejar en el mismo cierre de año, `evaluate_alliance` vuelve a dar `ok` y `propose_alliance` firma una nueva alianza de 3 años (`until_year=1343`), gastando 1 PG. La alianza caducada nunca bloquea.

### 3.2 Estado visible persistente

- **Listado de relaciones (Resumen):** cada fila `Relation_<casa>_Label` añade ` · Aliados (X años restantes)` (o ` · Propuesta pendiente`) calculado con `Advisor.alliance_status_text(player, casa, self)` → `Diplomacy.get_alliance_status()`. Ej.: «Escocia · relación 50 (Cordial) · Aliados (3 años restantes)».
- **Ficha de relación (`RelationCard`, columna derecha, visible en todas las pestañas):** eyebrow «FICHA DE RELACIÓN», Casa seleccionada, «Relación N (estado) · potencia P» y `RelationAllianceLabel` con «Aliados (X años restantes) · Alianza vigente hasta 1340» (verde), «Propuesta pendiente · …» (dorado) o «Sin alianza»; sin Casa seleccionada muestra el resumen de alianzas vigentes («Alianzas vigentes — Reino de Escocia: Aliados (3 años restantes)»).
- **Pestaña Alianza:** `AllianceStatusLabel` (cabecera) con el estado; el selector de Casa (`Target_<casa>_Button`) muestra también «Aliados (X años restantes)»; `AllianceGateLabel` con el motivo del bloqueo; tooltip del botón con el motivo.
- **Persistencia real:** todo se recalcula en cada `build()` desde `state.diplomacy` (ninguna variable local de pantalla). El objetivo seleccionado se conserva al cambiar de pestaña (`_on_tab_pressed` pasa `target`, `years`, `gold`) y al firmar con éxito (`_on_alliance_pressed` conserva `target`), de modo que el estado «Aliados (3 años restantes)» y el botón deshabilitado aparecen al instante. Reabrir Diplomacia desde el Consejo vuelve a mostrar lo mismo; y el roundtrip **save → nueva partida → load** (slot temporal `r7_adv`, borrado al final) restaura `alliances`, `years_remaining=3`, el texto «Aliados (3 años restantes)» y el bloqueo `already_allied` sin gasto de PG.

### 3.3 Bloqueo de propuestas repetidas

- **A nivel de sistema (`autoload/diplomacy_system.gd`):**
  - `propose_alliance` comprueba **antes** de evaluar/emitir orden: si `are_allied(fid, target)` → `{ok:false, reason:"already_allied", target}`; si hay una **oferta de alianza pendiente en cualquier dirección** (`get_pending_offer(fid,target,"alliance")` o `(target,fid)`) → `{ok:false, reason:"treaty_active", target, pending:true}`. En ambos casos **no se emite orden, no se gasta PG, no se altera relación/apoyo y no se duplica la alianza**.
  - `evaluate_alliance` añade la misma comprobación de oferta pendiente (`treaty_active`) para que la previsión de la UI y `propose_alliance` coincidan.
  - `already_allied` ya existía en `evaluate_alliance`; se conserva y se refuerza el orden de comprobaciones en `propose_alliance`.
  - Helpers nuevos: `get_pending_offer(from, to, kind="alliance")` y `get_alliance_status(fid, target)` → `{state:"allied"|"pending"|"none", years_remaining, until_year, years, since_year, treaty?, offer?}`.
- **A nivel de UI (`diplomacy_screen.gd`):**
  - `_refresh_alliance_gate()` usa `Advisor.alliance_gate_reason(player, target, years, self)`: con alianza vigente devuelve `blocked=true, code="already_allied"`, texto **«Ya sois aliados · Alianza vigente hasta 1340 (3 años restantes)»**; con oferta pendiente `code="treaty_active"`, texto **«Propuesta pendiente · Corona de Aragón propone una alianza de 3 años»**; sin objetivo `no_target` («Elige una Casa para proponer la alianza.»). El botón `AllianceProposeButton` queda **deshabilitado**, con el motivo en `AllianceGateLabel` (visible), en `AllianceStatusLabel`, en la ficha y en el tooltip del botón.
  - `_on_alliance_pressed` vuelve a comprobar el gate (defensa en profundidad): si está bloqueado, no llama a `propose_alliance` y muestra el motivo. Tras un éxito, la navegación conserva `target` y `years`.
  - `_add_target_grid` y el listado de relaciones añaden el estado de alianza a cada Casa.

### 3.4 Flujo completo verificado (headless)

1. `propose_alliance("france","scotland",3)` → `ok`, 1 PG, `allied`, `years_remaining=3`, `until_year=1340`, relación 45→50, apoyo 50→53, texto «Aliados (3 años restantes)».
2. Duplicado → `already_allied`, **0 PG**, sin orden nueva, 1 sola alianza, sin cambios de relación/apoyo; `evaluate_alliance` → `already_allied`.
3. Oferta pendiente (Castilla→Francia) → `treaty_active`, **0 PG**, `alliances` vacío; `get_alliance_status.state="pending"`, texto «Propuesta pendiente», gate bloqueado; aceptar la oferta (0 PG) crea la alianza y después `propose_alliance` → `already_allied` sin gasto. Oferta en dirección jugador→IA también bloquea (`treaty_active`).
4. Cuenta regresiva con `end_turn` reales: 1338 → 2 años; 1339 → 1 año («Aliados (1 año restante)», gate «Alianza vigente hasta 1340 (1 año restante)»); duplicados bloqueados en 1338 y 1339 sin PG; al cerrar 1339 → 1340 caduca, se limpia `alliances`, evento «Expira el tratado con Reino de Escocia», gate libre y nueva alianza `until_year=1343` con 1 PG.
5. Save/load: «Aliados (3 años restantes)» y bloqueo persisten tras cargar.

---

## 4. Archivos

### Modificados

| Archivo | Cambios |
|---|---|
| `autoload/diplomacy_system.gd` | §3: `get_pending_offer`, `get_alliance_status`; bloqueo de oferta pendiente en `evaluate_alliance`; refuerzo de `propose_alliance` (`already_allied`/`treaty_active` sin PG ni orden). Sin cambios de esquema de estado. |
| `ui/screens/diplomacy_screen.gd` | §3: «Aliados (X años restantes)» en el listado y selectores; `RelationCard` (ficha de relación); `AllianceStatusLabel`, `AllianceGateLabel`; botón «Proponer alianza» deshabilitado con motivo y defensa en el handler; conservar objetivo al cambiar de pestaña y tras firmar; previsión limpia para `already_allied`/`treaty_active`. |
| `ui/screens/council_screen.gd` | §2: `R7AdvisorProposalPanel` (retrato 84 px + propuesta + «Hacerlo») en el panel izquierdo; `ActionsScroll` y `RoadmapScroll`; refresco en cambio de ministerio y `refresh_advisor()`. `AdvisorPanel`/`AdvisorText`/`AdvisorPortrait` intactos. |
| `ui/screens/map_screen.gd` | §2: `_build_advisor_panel` con `AdvisorPanel` exterior (toggle HUD) + `AdvisorProposalPanel`/`AdvisorPortrait` (120 px) + propuesta; `refresh_advisor()`; sin tapar mapa/HUD. |

### Nuevos

| Archivo | Contenido |
|---|---|
| `ui/r7_advisor.gd` | Lógica del Consejero: retrato (`get_advisor_portrait_info`…), 4 propuestas deterministas (`build_proposal`, `build_map_proposal`), `execute()` con APIs reales y política de dificultad, textos de alianza (`alliance_years_text`, `alliance_status_text`, `alliance_gate_reason`, `proposal_blocked_text`). |
| `ui/r7_advisor_ui.gd` | Panel reutilizable (`create`, `wire`, `refresh`, `show_feedback`, `clear_feedback`); prefijos `""` (mapa: `Advisor*`) y `"R7"` (Consejo: `R7Advisor*`). |
| `tests/r7/r7_advisor_diplomacy_test.gd` | Harness headless R7 §2 + §3 (243 aserciones) + métricas `advisor_test_metrics.json`. |
| `tests/r7/r7_advisor_ui_smoke.gd` / `.tscn` | UI smoke GUI (SubViewport 1920×1080, escena real) con 15 capturas + manifiesto/SHA256/métricas. |
| `docs/qa/evidence/r7/advisor_*`, `diplomacy_*` | Evidencias (ver §5). |

**No tocados:** `content/tsb/data/diplomacy.json`, `content/tsb/schema/diplomacy.schema.json`, `content/tsb/text/es.json`, `autoload/economy_system.gd`, `autoload/military_system.gd`, `autoload/game_state.gd`, `autoload/save_manager.gd`, `autoload/ui_manager.gd`, `autoload/music_manager.gd`, `main_menu.gd`, `army_screen.gd`, `recruit_screen.gd`, `battle_screen.gd`, `ui/map_view.gd`, `tests/run_r7_tests.gd`, `tests/ui_smoke_r4.gd`.

---

## 5. Evidencias

### Capturas (1920×1080, `docs/qa/evidence/r7/`)

| Archivo | Qué muestra |
|---|---|
| `advisor_mapa_retrato.png` | Mapa del reino: retrato grande del Consejero (120 px, `france_consejero.png`) + propuesta «Educar a Juan en el arte militar» (Mando 40→44, +4) con «Hacerlo»; mapa y HUD completos. |
| `advisor_ministerio_family.png` / `advisor_ministerio_family_ejecutado.png` | Consejo Familia: propuesta + botón; tras ejecutar: feedback «Hecho: Juan recibe formación Marcial (antes Cortesana). Mando esperado 40 → 44 (+4).», HUD 37/38 PG y propuesta recalculada «Educación de los hijos al día» (deshabilitada). |
| `advisor_ministerio_diplomacy.png` / `..._ejecutado.png` | Consejo Diplomacia: «Proponer alianza con Reino de Escocia (3 años)» (87/55, 1 PG, hasta 1340); tras ejecutar: feedback de alianza, HUD 36/38. |
| `advisor_ministerio_economy.png` / `..._ejecutado.png` | Consejo Economía: «Enviar expedición de mercaderes a El Cairo» (2 mercaderes, 432 oro, +374 esperado, 2 PG); tras ejecutar: expedición registrada, tesoro 7568, HUD 34/38 y propuesta bloqueada «La orden de esta propuesta ya se usó en este trimestre». |
| `advisor_ministerio_military.png` / `..._ejecutado.png` | Consejo Militar: «Reclutar Caballeros teutónicos en Isla de Francia» (225 oro, 1 PG); tras ejecutar: guarnición +1, tesoro 7343, HUD 33/38. |
| `advisor_mapa_ejecutado.png` | Mapa tras pulsar «Hacerlo»: propuesta destacada de Diplomacia (alianza con Castilla) ejecutada; resultado en verde en la línea de efecto y siguiente propuesta (Papado de Aviñón, 66/55); mapa y HUD completos. |
| `diplomacy_aliados_resumen.png` | Diplomacia → Resumen: «Escocia · relación 50 (Cordial) · Aliados (3 años restantes)» en el listado, ficha de relación «Aliados (3 años restantes) · Alianza vigente hasta 1340», tratados activos con 3 años. |
| `diplomacy_alianza_bloqueada.png` | Diplomacia → Alianza con Escocia aliada: estado y motivo visibles, botón «Proponer alianza (1 PG)» deshabilitado, selector de Escocia con «Aliados (3 años restantes)». |
| `diplomacy_alianza_bloqueada_tras_pestana.png` | Lo mismo tras cambiar Resumen ⇄ Alianza (objetivo y bloqueo persistentes, recalculados desde estado). |
| `diplomacy_alianza_pendiente.png` | Diplomacia → Alianza con oferta pendiente de Aragón: «Propuesta pendiente · Corona de Aragón propone una alianza de 3 años», botón deshabilitado y ficha con «Propuesta pendiente». |
| `diplomacy_aliados_1_anio.png` | Diplomacia → Resumen en 1339: «Aliados (1 año restante) · Alianza vigente hasta 1340» (cuenta regresiva from `until_year − year`). |

`advisor_capture_manifest.json` lista las 15 capturas con descripción, tamaño, bytes y SHA-256; `advisor_SHA256SUMS` contiene sus hashes; `advisor_diplomacy_SHA256SUMS` cubre todas las evidencias de esta entrega (capturas, logs, métricas e informe).

### Logs y métricas

- `advisor_headless_test.log` (243/0, `GK2F_R7_ADVISOR_DIPLOMACY_OK`), `advisor_test_metrics.json`
- `advisor_ui_smoke.log` (167/0/15, `GK2F_R7_ADVISOR_UI_SMOKE_OK`), `advisor_ui_metrics.json`
- `advisor_regression_r4_harness.log` (553/0), `advisor_regression_r5_harness.log` (191/0), `advisor_regression_ui_smoke_r4.log` (508/0/31), `advisor_regression_ui_smoke_r5.log` (240/0/7)

### Comandos de reproducción

```powershell
$W = 'C:\Proyectos\gk2f_r3_evidence\run_godot.py'
$env:PYTHONIOENCODING='utf-8'
# R7 headless (243 aserciones)
python $W --mode headless --log docs\qa\evidence\r7\advisor_headless_test.log --timeout 300 '--arg=--script' '--arg=res://tests/r7/r7_advisor_diplomacy_test.gd'
# R7 UI smoke (GUI, 15 capturas)
python $W --mode gui --log docs\qa\evidence\r7\advisor_ui_smoke.log --timeout 540 '--arg=res://tests/r7/r7_advisor_ui_smoke.tscn'
# Regresiones
python $W --mode headless --log docs\qa\evidence\r7\advisor_regression_r4_harness.log --timeout 540 '--arg=--script' '--arg=res://tests/run_r4_tests.gd'
python $W --mode headless --log docs\qa\evidence\r7\advisor_regression_r5_harness.log --timeout 540 '--arg=--script' '--arg=res://tests/run_r5_tests.gd'
python $W --mode gui --log docs\qa\evidence\r7\advisor_regression_ui_smoke_r4.log --timeout 540 '--arg=res://tests/ui_smoke_r4.tscn'
python $W --mode gui --log docs\qa\evidence\r7\advisor_regression_ui_smoke_r5.log --timeout 540 '--arg=res://tests/ui_smoke_r5.tscn'
```

---

## 6. Límites, decisiones y observaciones

1. **Heredero adulto en la partida inicial.** En la campaña 1337 la heredera de Francia (Juana, 18) ya es adulta y `Family.educate` solo admite hijos menores de 16. La propuesta de Familia elige, por tanto, al **hijo menor** Juan (12) y declara su Mando esperado 40→44 (+4). Para demostrar el caso «educar al heredero» se añadió en el test un fixture con la heredera a los 14 años: la propuesta pasa a ser «Educar a la heredera Juana en el arte militar» y `Family.get_heir().command` sube **40→44 (+4)**. No se modificó `family_system.gd`.
2. **Retrato:** se usa el primer consejero varón del pool (`consejero`); `dama` queda como segunda coincidencia si un sello no tuviera `consejero`; el fallback (`fallback=true`, sello `france`) está documentado y probado. El mismo Consejero (un solo retrato) acompaña las 4 áreas, como en GK2.
3. **Dificultades:** solo se ejecuta directo en `principiante`; en superiores el Consejero **solo aconseja** (botón deshabilitado y `execute()` → `advisor_advice_only`). Es la opción permitida por el encargo; se documenta aquí y no se desvía alcance.
4. **Oferta de la IA al caducar la alianza.** En el cierre de Q4 1339, `_ai_diplomacy` puede crear una oferta de alianza de la IA al jugador en el mismo turno en que caduca la anterior (relación 50 ≥ 45). El sistema la trata como «Propuesta pendiente» (`treaty_active`) y bloquea `propose_alliance` hasta aceptarla o rechazarla; el test y la UI cubren ambos caminos (rechazarla → re-proponer; aceptarla → aliados sin PG). Es coherente con «si hay propuesta pendiente con ese reino, bloquear».
5. **Persistencia en save:** no cambia el esquema (`alliances`, `offers`, `used_orders`, `recruit_counts` ya existían), por lo que **no se hace bump de `SAVE_VERSION`** (el harness R4 confirma versión 6 / roundtrip). El texto «Aliados (X años restantes)» no se persiste: se deriva siempre de `until_year`/`year`.
6. **Dependencias con otros agentes (R7 §5/§6):** el ejército inicial de R7 §5 hace que el término de poder cambie la aceptación de alianzas (Escocia 87/55 en la partida inicial; 102/55 tras el enlace dinástico del smoke R4). El Consejero no hardcodea puntuaciones: usa `evaluate_alliance`. El reclutamiento de R7 §6 (4 batallones/provincia/trimestre, `get_recruit_remaining/used`, orden `military_recruit:<región>:<n>`) se lee mediante esos helpers; si no existieran, el Consejero cae a la orden única antigua. La colisión detectada en `tests/ui_smoke_r4.gd` (previsión 82 → 87/102 por el poder del ejército inicial) la resolvió el agente de militar/root actualizando su aserción; **no toqué `ui_smoke_r4.gd`**. Regresiones R4/R5 ejecutadas después: verdes.
7. **Cambios de layout en el Consejo:** `ActionsScroll` (la lista de acciones es la misma, ahora desplazable; en Familia/Economía/Militar se ve completa) y `RoadmapScroll` (corrige el recorte preexistente de la hoja de ruta con el retrato de Economía). No se renombró ningún nodo existente (`ActionsList`, `Action_*_Button`, `MinistryTabs`, `AdvisorPanel`, `AdvisorText`, etc.).
8. **Mapa:** el panel del Consejero está en la columna lateral (no sobre el mapa); en 1920×1080 el mapa, el panel y el HUD caben sin recortes (comprobado por viewport y no solapamiento en el UI smoke, tanto antes como después de ejecutar). La propuesta del mapa es una sola «destacada» (orden Familia→Diplomacia→Economía→Militar); las 4 propuestas con su acción están en el Consejo.
9. **Economía:** la expedición del Consejero usa los mismos valores por defecto que el flujo manual de la pantalla de expedición (2 mercaderes, hasta 500 oro de capital) y el destino de mayor beneficio esperado; el capital realmente gastado es `capital_used` (432 en la partida inicial). El Consejero no abre mercado ni asigna oficios.
10. **Militar:** el Consejero recluta 1 batallón por clic (no forma ejército ni mueve); el cupo de 4/provincia/trimestre y la guarnición máxima de 6 se respetan vía la API de `Military.recruit`. La selección de unidad es «mayor factor asequible con tope de 300 oro»; con tesoros menores elige unidades más baratas y sin oro suficiente devuelve `insufficient_gold`.
11. **R1/R2/R3:** no formaban parte de la lista de regresión de esta tarea; no se ejecutaron para no pisar sus evidencias. Se revisaron sus contratos sobre `AdvisorPanel`/`AdvisorText`/`AdvisorPortrait` y el código los conserva.
12. **Evidencias R4/R5:** las pasadas de regresión R4/R5 sobrescriben, como es habitual, `docs/qa/evidence/r4/*` y `r5/*` (manifiestos y capturas de esos smokes). Mis logs y capturas propios están solo bajo `docs/qa/evidence/r7/` con prefijos `advisor_` / `diplomacy_`.

---

*Informe generado por el agente `advisor-dip` para R7 §2 + §3. Sin commit ni tag; cambios en el árbol de trabajo.*
