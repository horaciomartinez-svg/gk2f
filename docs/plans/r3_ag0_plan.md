# Plan AG-0 — GK2F Fase R3: Militar y batallas (N1 campo, N2 asedio, N3 táctica)

**Fecha:** 2026-12-28 (America/Mexico_City; ejecución cruza la medianoche UTC del 2026-12-29)
**Documento rector:** [prompt_DSH_GK2F_R3_militar_v1.md](../gdd/prompt_DSH_GK2F_R3_militar_v1.md) · GDD motor §2/§4.5/§4.8 · GDD TSB-2 §6–§7
**Base:** R2 cerrada (tag `gk2f-r2` → `b3649fa`); R1 `gk2f-r1` → `e5b26260`. No se reabren R1/R2.

## 1. Reparto AG-0…AG-5 y contratos

| Rol | Responsable | Entregable |
|---|---|---|
| AG-0/AG-1/AG-2 (lead) | content pack militar (`units.json`, `military.json`, `factions.json` con postura, schemas), `MilitarySystem` (autoload `Military`), estado `GameState.military`, integración en `TurnEngine`, `SAVE_VERSION=3`, texto en `es.json`, harness R3, loop R3, transferencia de arte TSB, auditoría AG-4, reporte y cierre |
| AG-3 (UI) | subagente `ui-r3` con contrato de API congelado: pantallas Reclutar, Ejércitos, Mover, Atacar (flujo en pasos con declaración de guerra y selección de ejércitos), Batalla (N1/N2 informe + N3 tablero), Consejo → Militar, mapa con retrato del soberano, ayuda «?» y Consejero; UI smoke R3 y capturas |
| AG-4 | subagente independiente solo lectura `ag4-r3` (estilo AG-4 R1/R2): verifica C1–C10, reproduce harness/loop en copia limpia, revisa arte/hashes/TSB; hallazgos antes del tag |
| AG-5 | **sin generación OMG**: todo el arte se transfiere de TSB (directiva de ahorro). `omg jobs`/`omg models` de cierre solo acreditan los trabajos de R1/R2 y los `godot_run`/consultas de R3 |

**Contrato congelado `Military` (autoload `/root/Military`, `class_name MilitarySystem`):** ver §4. La UI no toca `state.military` directamente: usa los métodos públicos y la navegación `ui.go_to(...)`. La UI no modifica motor (`autoload/*.gd`), harness R1/R2, ni datos. El lead integra y re-ejecuta toda la verificación.

## 2. Alcance y decisiones de diseño

### 2.1 Datos (`content/tsb/`)
- `data/units.json` + `schema/units.schema.json`: **17 unidades** con ids/nombres de TSB (`units.json` original) y factores de coste de la tabla del GDD TSB-2 §6 (3–15); coste `factor × M × 15` con **M = 1 mes** (`maintenance_months=1`): 45–225 oro. `attack` (= fuerza TSB), `defense` derivada, `health{cur,max}` (hombres por compañía: infantería 100, caballería 85, caballería ligera 90, a distancia 90, artillería 55, especial 80), `morale` (70), `training`, `support`, `favorable_terrain`, `sprite_sheet` con frames apuntando a `res://content/tsb/art/units/<id>/...` (transferidos de TSB).
  - Mapeo GDD→TSB de nombres: milicia lancera→`militia_spearman` (3), piquero→`scottish_schiltron` (4), espadachines→`almogavar` (4), alabarderos→`swiss_pikeman` (5), hombres de armas a pie→`dismounted_men_at_arms` (8), sargento a caballo→`mounted_sergeants` (5), caballería ligera→`light_horseman` (6), mamelucos→`mamluk` (9), caballeros teutónicos→`teutonic_knights` (15), ballesteros→`crossbowmen` (6), arqueros largos→`longbowman` (6), arcabuceros→`arquebusier` (11), jenízaros→`janissary` (12), caballería de estepa→`steppe_cavalry` (8), bombardas→`bombarda` (13), carros husitas→`hussite_war_wagon` (14); 17.ª unidad de TSB `men_at_arms` (hombres de armas a caballo) con factor 10 (melé pesado).
- `data/military.json` + `schema/military.schema.json`: mantenimiento (`maintenance`: M=1 mes, 10 oro/ejército + 2 oro/unidad por trimestre para el jugador), movimiento (1 PG + 30 oro por ejército/región; solo adyacente; región ajena solo en guerra), límites (4 ejércitos por facción, 8 unidades por ejército, 6 en guarnición por región), moral, poder (`power`), guerra/ocupación/prestigio (`war`, `occupation`), asedio (`siege`), N1/N2/N3 con selector y fórmulas (`battle.n1/n2/n3`, `battle.selector`), reclutamiento (1 PG por región/trimestre, 1–3 unidades), IA (`ai`), comandantes de las 14 facciones (nombre, Mando, retrato) y posturas.
- `data/factions.json`: se añade `military_posture` (`defensiva`/`equilibrada`/`agresiva`) a las 14 facciones; schema actualizado.
- `text/es.json`: nuevas secciones `military`, `units`, `battles`; `council.military` (4 acciones), `screens.*` de las pantallas nuevas, `help.military/military_recruit/military_army/attack/battle` (ataque paso a paso) y códigos de error nuevos en `errors`.
- `art/manifest.json`: se conservan **los 14 assets OMG de R2 intactos** (el harness R2 los valida) y se añade el array `transferred` con los assets TSB transferidos (origen, SHA-256 origen/destino, destino, dimensiones). `art_manifest.schema.json` permite `transferred` (opcional).

### 2.2 Mecánicas (resumen; detalle en `military.json` y decisiones D-091/D-092/D-093)
- **PG/gating:** toda orden del jugador pasa por `TurnEngine.can_issue_order/issue_order`. Reclutar 1 PG por región/trimestre (oro = factor×M×15×cantidad); Formar 1 PG por región; Disolver 1 PG por ejército; Mover 1 PG + 30 oro por ejército (una vez por trimestre, `army_already_moved`); Atacar 2 PG por trimestre (una vez, varias armas seleccionables). Rechazos por código sin gasto.
- **Guerra:** atacar una región de facción sin guerra declara la guerra automáticamente tras confirmación en UI (y `attack_region` la declara si se llama directo). Guerra permanente en R3 (paz/tratados → R4). Consecuencias: se puede mover a región enemiga en guerra; prestigio +15 al conquistar / −10 al perder; botín = `round(base_wealth × 0,5)`; ocupación cambia dueño efectivo (`region.faction`) y `occupations[rid]`; economía ya produce para el ocupante.
- **Batallas:** `selector`: `terrain == "city"` → **N2 asedio**; si no, defensor con ejército en la región → **N3 táctica**; si no → **N1 campo abierto**.
  - **N1** campo abierto: rondas (máx. 5) con fórmula de poder y roll RNG (0,85–1,15) por bando; bajas por fracción de salud, ruptura por moral (<25) o sin unidades; empate → compara proporción de salud restante, gana defensor.
  - **N2** asedio: defensa de murallas ×1,35 y ciudad ×1,20; rondas (máx. 8), desgaste del atacante 3 %/ronda; si el defensor resiste las rondas, la plaza se mantiene (gana defensor).
  - **N3** táctica: malla **4×3 = 12 tiles** con los 12 tipos de tile de TSB (terreno, coste, defensa, pasable); despliegue atacante col 0 / defensor col 3; turnos con comandos simples por unidad: `advance`, `hold`, `retreat`, `attack` (objetivo adyacente); la IA táctica defensa determinista y el daño usa RNG persistido; máximo 12 rondas; al final gana quien conserve más salud; retirada posible.
  - **IA:** batallas de IA siempre N1/N2 headless con la fórmula de poder y **sin RNG**; el jugador consume `Engine.rng_float()` (persistido). Misma semilla → misma batalla.
- **Salud y bajas:** cada compañía tiene `hp` (cur) y `hp_max`; las bajas restan `hp`; al llegar a 0 la unidad causa baja y se elimina. Ejércitos derrotados se retiran a región propia adyacente o se disuelven si no la hay.
- **IA militar (determinista, sin RNG):** desde el turno 6 (índice 0; 7.º trimestre) para no alterar los escenarios cortos de R2: recluta según tesoro (reserva 3000), forma ejércitos (hasta 3), mueve defensivamente hacia su capital/frontera y ataca a vecinos en guerra (o declara guerra) si `poder_atacante × 1,35 ≥ poder_defensor` y el tesoro lo permite. Orden determinista (ids ordenados).
- **Persistencia v3:** `GameState.military` (ejércitos, guarniciones, guerras, ocupaciones, batalla activa, último informe, contadores, informes del trimestre); `SAVE_VERSION = 3`; `load_game` acepta 0/1/2/3; saves v2/v1/v0 cargan con defaults (sin ejércitos ni guerras). Batalla N3 a mitad persiste íntegra en `state.military.battle` (incluye RNG); cargar y continuar reproduce el resultado exacto.
- **Boletín y crónica:** los informes de batalla **del jugador** de la ventana (victorias/derrotas, bajas, ocupación/guerra) se añaden a «Acciones» y «Eventos»; resumen en la nota anual → crónica. Las batallas IA vs IA no alteran el boletín del jugador (el mundo cambia en el mapa). Las 5 categorías y textos R2 se conservan para que el harness R2 (308/0) siga verde.
- **Sample R1:** fuera de la campaña, `MilitarySystem` devuelve `campaign_only` y el Consejo muestra Militar deshabilitado (coherente con la corrección AG-4 de Economía).

### 2.3 UI (contrato para `ui-r3`)
- `council_screen.gd`: pestaña Militar con 4 acciones habilitadas (Reclutar → pantalla `recruit`; Ejércitos → `armies`; Mover → `army_move`; Atacar → `attack`) cuando `state.is_campaign`; deshabilitadas con aviso en muestra R1. Hoja de ruta actualizada (R3 habilitado). Textos vía `eco_text`/`mil_text`.
- Pantallas nuevas: `recruit_screen.gd` (región propia, 17 unidades con coste oro/PG, factor, M, ataque/defensa, salud, botón Reclutar), `army_screen.gd` (ejércitos, unidades con salud cur/máx, moral, Mando; Formar ejército desde guarnición; Disolver; enlace a Mover), `army_move_screen.gd` (destino adyacente, coste, estado), `attack_screen.gd` (PASO 1 destino con dueño/tipo de batalla/guerra; PASO 2 declaración de guerra con confirmación y explicación del Consejero si no hay guerra; PASO 3 selección de ejércitos con estimación de fuerza/poder/probabilidad; PASO 4 confirmar), `battle_screen.gd` (informe N1/N2 con rondas y bajas; tablero N3 4×3 con tiles y sprites animados + comandos Avanzar/Mantener/Retirarse/Atacar + fin de turno; resultado con bajas, ocupación y botón Continuar), `battle_result_screen.gd` o estado final dentro de `battle_screen`.
- `ui_manager.gd`: registrar pantallas; `MILITARY_HELP_CONTEXTS` si aplica; ayuda fusionada. `map_screen.gd`: retrato real del soberano (TSB) en el panel del gobernante (sustituye placeholder «FV»), nombre/Mando desde `Military.get_commander(faction)`.
- Ayuda «?» de ataque paso a paso y Consejero en cada pantalla nueva.

## 3. Criterios C1–C10 (R3) y cómo se verifican

| ID | Verificación |
|---|---|
| C1 | R3 harness: `units.json` 17 unidades, coste `factor×M×15` exacto, factores de la tabla GDD, `health.cur/max`, terrenos, sprites; `military.json` secciones (mantenimiento, movimiento, límites, moral, ocupación, guerra, asedio, N1/N2/N3, IA, comandantes); schemas 2020-12; 14 facciones con `military_posture` |
| C2 | R3 harness: fórmula de poder con cifras exactas; N1 con rondas/bajas/hp cur/máx y baja a 0; N2 con rondas, murallas/ciudad, desgaste y defensa que resiste; N3 en malla 4×3=12 tiles, comandos, sprites, turnos, ganador; determinismo de batalla del jugador con semilla |
| C3 | UI smoke R3: atacar → declaración automática con confirmación → selección de ejércitos → batalla → resultado (bajas, ocupación, boletín y crónica); ayuda y Consejero |
| C4 | R3 harness: rechazos por código sin gasto (`not_adjacent`, `foreign_region`, `at_peace_required`, `insufficient_gold`, `no_army`, `army_already_moved`, …), todos traducidos; UI smoke: cero botones muertos; R1/R2 órdenes siguen |
| C5 | R3 harness: `SAVE_VERSION=3`; migración v2→v3 y v1/v0; roundtrip con batalla N3 a mitad → misma secuencia/estado; UI guarda/carga con estado militar |
| C6 | R3 harness + `art_audit.md`: 235 sprites + 3 proyectiles + 12 tiles + 14 retratos transferidos con SHA-256 origen/destino en `IMPORT_MANIFEST.md`; `art/manifest.json` con `transferred`; sprites de los 17 usados en N3; retratos usados en mapa; `omg jobs`/`omg models` sin generación nueva |
| C7 | R3 harness + grep: secciones `military`, `units`, `battles`, `council.military`, `screens.*`, `help.*`, errores nuevos en `es.json`; pantallas nuevas vía `eco_text`/`mil_text` y sin literales nuevos |
| C8 | R3 harness: IA recluta/forma/mueve/ataca; 8 trimestres → ejércitos IA y guerras/ocupaciones consistentes; determinista por semilla; IA no consume RNG (`rng_position` intacto al resolver IA) |
| C9 | R1 194/0 (sin cambios) + R2 308/0 (solo 2 aserciones de versión de save adaptadas a v3) + R3 harness numerado + UI smoke R3 (R1/R2 cubiertos; R2 UI smoke histórico) ≥10 capturas 1920×1080 + manifest/SHA + MCP 30 frames y loop R3 ≥8 trimestres + copia limpia |
| C10 | TSB 6053/2 571 107 754/0 cambios; sin REA; Familia/Diplomacia R4 deshabilitados; 1402/1453 congelados; arte solo transferido de TSB (o plano) sin generación; economía R2 intacta (R1/R2 harness + loop R2 exit 0) |

## 4. API congelada de `Military` (para UI)

```gdscript
# Texto
text(key: String, vars := {}) -> String            # claves de sections.* en es.json
error_text(reason: String) -> String               # errors.<reason>
get_unit_ids() -> Array
get_unit(unit_id) -> Dictionary
get_unit_name(unit_id) -> String
get_unit_category_name(cat) -> String
get_council_actions() -> Array                     # 4: {id, action, label, description, pg_cost}
get_commander(faction_id) -> Dictionary            # {name, command, portrait} (portrait = res://content/tsb/art/portraits/<file>)
get_faction_posture(faction_id) -> String
get_recruit_cost(unit_id) -> Dictionary            # {gold, pg, factor, months}
is_campaign() -> bool
# Consultas
get_armies(faction_id := "") -> Array              # copias
get_army(army_id) -> Dictionary
get_armies_in_region(region_id) -> Array
get_garrison(faction_id, region_id) -> Array
get_garrison_units(faction_id, region_id) -> int
get_owned_region_ids(faction_id := "") -> Array
get_army_men(army) -> Dictionary                   # {cur, max}
get_army_power(army, region_id, is_defender := false, battle_type := "N1") -> float
get_region_defender_units(region_id) -> Array
get_attack_targets(faction_id) -> Array            # [{region_id, region_name, owner, owner_name, battle_type, at_war, adjacent_from:[army_id], adjacent_from_regions:[rid]}]
get_attack_estimate(faction_id, target_region_id, army_ids) -> Dictionary
are_at_war(a, b) -> bool
get_wars(faction_id := "") -> Array
get_occupations() -> Dictionary
get_region_owner(region_id) -> String
get_move_targets(army_id) -> Array                 # [{region_id, name, owner, owner_name, at_war, gold, pg}]
get_move_cost(army_id, to_region_id) -> Dictionary
# Órdenes (consumen PG vía issue_order; devuelven {ok, reason, ...})
recruit(faction_id, region_id, unit_id, qty := 1) -> Dictionary
form_army(faction_id, region_id) -> Dictionary
disband_army(faction_id, army_id) -> Dictionary
move_army(faction_id, army_id, to_region_id) -> Dictionary
attack_region(faction_id, target_region_id, army_ids, ) -> Dictionary
    # N1/N2: {ok:true, battle_type, result:{...}, war_declared, ...}
    # N3: {ok:true, pending:true, battle_type:"N3"} y deja la batalla en state.military.battle
# Batalla N3
has_active_battle() -> bool
get_battle() -> Dictionary
tactical_command(unit_index, command, target_index := -1) -> Dictionary  # advance|hold|retreat|attack
tactical_end_turn() -> Dictionary                  # fase enemiga + ronda; auto-finaliza
tactical_auto_resolve() -> Dictionary              # resuelve hasta el final
get_last_battle() -> Dictionary
acknowledge_battle() -> void                       # limpia last_battle (tras resultado)
# Resolución
resolve_quarter() -> Dictionary                    # IA militar, mantenimiento de ejércitos del jugador, informes del trimestre
build_bulletin_lines(econ_result) -> Dictionary    # {actions:[...], events:[...], annual: [...]}
```

Nodos esperados por el UI smoke: `MinistryTab_military`, `Action_economy_*`/`Action_military_*` (nombres `Action_<action_id>_Button`), `RecruitUnit_<unit_id>_Button`, `RecruitButton`, `ArmyEntry_<army_id>`, `FormArmyButton`, `DisbandArmyButton`, `MoveArmyButton`, `AttackButton`, `AttackTarget_<region_id>_Button`, `DeclareWarButton`, `AttackArmy_<army_id>_Button`, `ConfirmAttackButton`, `BattleContinueButton`, `BattleCommand_<cmd>_Button_<unit_index>` (o `TacticalCommand_*`), `BattleEndTurnButton`, `BattleResultTitle`, `HelpButton`. El lead ajustará el UI smoke a los nombres reales.

## 5. Riesgos y mitigaciones

| Riesgo | Mitigación |
|---|---|
| Romper R2 harness (308/0) por `SAVE_VERSION=3`, boletín o IA | Solo 2 aserciones de versión de save se adaptan a v3 (justificado por §1.5); IA militar empieza a atacar en el turno índice 6; los eventos militares solo se añaden al boletín del jugador; R1 harness sin cambios; verificación de ambos tras cada hito |
| IA determinista rota por orden de diccionarios | Iterar siempre ids ordenados; sin RNG en IA; test de dos partidas |
| N3 demasiado grande para la sesión | N3 completa pero con comandos simples (avanzar/mantener/retirarse/atacar), malla 4×3, IA táctica simple, sin animaciones avanzadas; documentar refinamiento para R5 |
| Arte: 264 archivos | Transferencia masiva con script, manifiesto y hashes; sin generación OMG; `art_audit.md` por tipo/lote |
| Tiempo/UI | Delegar pantallas a `ui-r3` con API congelada y contrato de nodos; lead integra y prueba |
| CRLF Windows en clones | `.gitattributes` ya presente (`eol=lf`); normalizar JSON nuevos a LF; clon público de verificación |

## 6. Orden de ejecución

1. Plan AG-0 (este documento). 2. Datos + schemas + `es.json` + `GameState.military`/`military_posture`. 3. `MilitarySystem` (recluta, ejércitos, movimiento, N1/N2/N3, IA, resolución). 4. `TurnEngine` + boletín/crónica + `SAVE_VERSION=3` + migración. 5. Harness R3 + loop R3; verificar R1 194/0 y R2 308/0. 6. UI (subagente `ui-r3`) + intégración + UI smoke R3. 7. Transferencia de arte TSB + manifiestos + `art_audit.md`. 8. Evidencia, auditoría AG-4, correcciones, decisiones D-091/D-092/D-093, reporte, README/STATUS/skill. 9. Commit, tag anotado `gk2f-r3`, push, verificación desde clon público, anexo KIMI.
