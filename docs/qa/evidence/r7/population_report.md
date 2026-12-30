# R7 §4 — Asignación de población por actividad económica · Informe de entrega

**Fecha:** 2026-12-29 20:17 (America/Mexico_City) · **Agente:** `population` (R7)
**Repo:** `C:\Proyectos\gk2f` · **Baseline:** `main` en `e467e68` (tag `gk2f-r6`) · **Sin commit ni tag**
**Ámbito:** GDD R7 `docs/gdd/prompt_DSH_GK2F_R7_mejoras_v1.md` §4 (asignación de población por actividad económica) y §10 (tests, save v6, evidencias).
**Reglas:** `C:\Proyectos\TSB` no se tocó (solo lectura); no se usó REA; no se generó arte/audio nuevo (coste 0); `content/tsb/text/es.json` no se modificó (etiquetas nuevas dentro de la pantalla nueva; nombres de actividad de `crafts.*.name` ya existentes).

---

## 1. Resultado ejecutivo

| Comprobación | Resultado | Evidencia |
|---|---|---|
| Test headless R7 (`tests/r7/r7_population_test.gd/.tscn`) | ✅ **PASS=200 FAIL=0**, `R7_POPULATION_OK` (2 corridas consecutivas) | `population_test.log`, `population_test_metrics.json` |
| UI smoke R7 GUI (`tests/r7/r7_population_ui_smoke.gd/.tscn`, SubViewport 1920×1080 real) | ✅ **PASS=153 FAIL=0 CAPTURES=11**, `R7_POPULATION_UI_SMOKE_OK` | `population_ui_smoke.log`, `population_ui_metrics.json`, `population_01..11_*.png`, `population_capture_manifest.json`, `population_SHA256SUMS` |
| UI smoke R5 (GUI) | ✅ **PASS=240 FAIL=0 CAPTURES=7** | `population_regression_ui_smoke_r5.log` |
| UI smoke R4 (GUI) | ✅ **PASS=508 FAIL=0 CAPTURES=31**, `GK2F_R4_UI_SMOKE_OK` (re-ejecutado tras los ajustes de `military-r7` en `ui_smoke_r4.gd`; ver §8.1) | `population_regression_ui_smoke_r4.log` |
| R1 harness | ✅ **194/0**, `R1_HARNESS_OK` | `population_regression_r1.log` |
| R2 harness | ✅ **308/0**, `R2_HARNESS_OK` | `population_regression_r2.log` |
| R3 harness | ✅ **418/0**, `R3_HARNESS_OK` (el baseline R6 era 412; +6 aserciones añadidas por `military-r7` en el árbol compartido) | `population_regression_r3.log` |
| R4 harness | ✅ **553/0**, `R4_HARNESS_OK` | `population_regression_r4.log` |
| R5 harness | ✅ **191/0**, `R5_HARNESS_OK` | `population_regression_r5.log` |
| R6 harness | ✅ **289/0**, `R6_BATTLE_CORE_OK` | `population_regression_r6.log` |
| SAVE_VERSION | ✅ **6**; roundtrip v6 con hash canónico idéntico; migración v5→v6 (fixture sintético) y normalización en carga de repartos inválidos | `population_test.log` (C8–C10) |
| Producción con defaults | ✅ Idéntica a R2–R6 (Isla de Francia, Normandía, Borgoña y los 3 repartos puros de Normandía) | `population_test.log` (C4), `population_test_metrics.json` |
| Impacto real | ✅ 100 % agricultura vs 100 % comercio vs 100 % artesanía: bienes y oro medibles y distintos por región; `resolve_quarter` cambia el boletín real (Δgrano −14, Δseda +1, Δoro +9) | `population_test.log` (C4–C5), `population_test_metrics.json` |
| Determinismo | ✅ Mismos repartos + semilla 1337 → misma producción regional y mismo boletín tras un trimestre | `population_test.log` (C12) |

**Decisión clave (avisada en el reporte):** los defaults por región son **100 % en el oficio histórico** de cada región (`region.craft`, derivado del terreno por `default_craft_by_terrain`), no un reparto mixto 50/30/20. Motivo: con la fórmula de mezcla ponderada, un default mixto cambia los valores exactos que R2–R5 fijan (Normandía grano 14; Isla de Francia oro 18; Borgoña madera 10; tesoro/upkeep del boletín; etc.) y no puede reproducir el mix de bienes del oficio único anterior sin anular los pesos no históricos. El GDD/encargo admitía ajustar los defaults para conservarlos; la estructura `defaults_by_craft` queda en datos por si se quiere cambiar de política (ver §8.2).

---

## 2. Modelo y fórmula (implementación en `autoload/economy_system.gd`)

El modelo ya tenía exactamente **3 rubros reales** (`craft_order`): `agriculture` (grano, pescado, sal, lana, vino), `crafts` (madera, hierro, pieles, armas, caballos) y `commerce` (seda, especias + oro). No se añadieron rubros: se mapean 1:1 a las actividades de población.

Para una región `r`, reparto normalizado `w` (enteros 0..100, Σ=100) y actividades `A = {agriculture, crafts, commerce}`:

1. **Producción cruda por actividad y bien** (idéntica a R2–R6, sin redondear):
   `raw[a][g] = base[a][g] × f_terreno × f_cultura × f_koeppen × bonus_mejoras(a, g) × (1 + bonus_gobernador)`
2. **Oro crudo por actividad** (solo `commerce` tiene oro; el resto = 0):
   `raw_gold[a] = base_oro[a] × f_terreno × f_cultura × f_koeppen × bonus_mejoras(a, "_gold") × (1 + bonus_gobernador)`
3. **Mezcla ponderada y redondeo único**:
   `qty[g] = round( Σ_a (w[a]/100) × raw[a][g] )` · `oro = round( Σ_a (w[a]/100) × raw_gold[a] )`
   Se descartan los bienes con `qty = 0`; `oro` se acota a ≥ 0. El campo `craft` del resultado sigue siendo `region.craft` (oficio histórico/principal), no la actividad mayoritaria: se conserva el contrato R2–R6.
4. **Caso por defecto**: con `w[oficio histórico] = 100` y el resto 0, solo un sumando es no nulo → mismo valor crudo y mismo redondeo que antes → **producción idéntica a R2–R6**, con coste de cálculo igual (se calcula solo el oficio activo).

Funciones: `get_region_production(region_id)` (contrato y forma `{"goods","gold","craft"}` sin cambios), `_region_production_with(region_id, assignment)` (núcleo, sin mutar estado), `_craft_raw_production`, `_round_raw_production`, `_production_bonus_mult`. `_produce_faction` y `resolve_quarter` no cambian: consumen `get_region_production` y por tanto el reparto altera el boletín/tesoro real. La IA no usa repartos personalizados (todas sus regiones quedan en el default 100 % de su oficio histórico → producción calibrada R5 intacta).

### 2.1 Ejemplos medidos (`population_test_metrics.json`)

| Región | Reparto | Bienes producidos | Oro |
|---|---|---|---:|
| Normandía (plains, granero+mercado) | default / 100 % agricultura | grano 14, sal 1, lana 6, vino 4 | 0 |
| Normandía | 100 % artesanía | madera 2, hierro 1, pieles 1, armas 1, caballos 3 | 0 |
| Normandía | 100 % comercio | seda 1 | 9 |
| Normandía | 50/30/20 | grano 7, lana 3, vino 2, madera 1, caballos 1 | 2 |
| Isla de Francia (city, mercado) | default / 100 % comercio | seda 2, especias 1 | 18 |
| Isla de Francia | 100 % agricultura | grano 2, pescado 2, sal 1, lana 1, vino 2 | 0 |
| Borgoña (forest) | default / 100 % artesanía | madera 10, hierro 2, pieles 5, armas 2, caballos 1 | 0 |
| Borgoña | 100 % agricultura | grano 7, sal 1, lana 3, vino 2 | 0 |
| Borgoña | 100 % comercio | (bienes redondean a 0) | 7 |

- **Mismo reparto, distinto por región:** 100 % comercio → **9 oro en Normandía** vs **18 oro en Isla de Francia** (bonus de mercado y factores distintos); 100 % agricultura → grano 14/lana 6 en Normandía vs grano 2/pescado 2/lana 1 en Isla de Francia.
- **Impacto en el trimestre real:** partida Francia 1337, Q1; pasar Normandía a 100 % comercio (antes de `end_turn`) cambia el `economy_result` del jugador: **Δgrano −14, Δseda +1, Δoro de producción +9** (18 → 27) respecto a la misma semilla con defaults. Test C5.
- **Redondeo:** la mezcla se redondea una vez por bien tras sumar las actividades; pesos pequeños pueden redondear a 0 en bienes de base baja (p. ej. Normandía 60/10/30 → grano 9, lana 4, vino 2, oro 3; los bienes de artesanía/comercio no llegan a 0,5). Es comportamiento esperado y documentado.

---

## 3. Defaults, estado y normalización

### 3.1 Estado persistente (save v6)

`state.economy.population_assignments = { region_id: { "agriculture": int, "crafts": int, "commerce": int } }`, enteros 0..100 con suma 100. Solo se almacenan las regiones con reparto explícito (al aplicar, al asignar oficio o al materializar). Una región sin entrada usa su default efectivo.

### 3.2 Defaults por región

`economy.json → population`:
- `activities: ["agriculture","crafts","commerce"]`
- `default_policy: "historical_craft_100"`
- `defaults_by_craft`: `{agriculture: 100/0/0, crafts: 0/100/0, commerce: 0/0/100}`
- `normalization: "largest_remainder"` y `note` con la fórmula.

El default de una región es el preset de `defaults_by_craft` para su `region.craft`, que `GameState._ensure_economy_state()` deriva del terreno (`default_craft_by_terrain`): `plains/coast → agriculture`, `forest/mountain → crafts`, `city → commerce`. Se comprueba en las **47 regiones** de la campaña (además de las 3 muestras): default = 100 % en su oficio histórico, suma 100.

### 3.3 Normalización

`Economy.normalize_population_assignment(assignment, region_id="")` / `_normalize_against`:
- Valores ausentes = 0; se recortan a [0, 100]; no numéricos, NaN o inf = 0; claves desconocidas se ignoran.
- Si la suma es 0 → default de la región (si se da `region_id`) o reparto equitativo determinista `34/33/33`.
- Si no, se escala a 100 y se reparte por **mayor resto** (floor + sobrantes a las mayores fracciones; empate por orden `agriculture, crafts, commerce`). Resultado: enteros 0..100 que suman 100. Ejemplos testeados: `10/10/10 → 34/33/33`; `150/50 → 67/33/0`; `−10/60/60 → 0/50/50`; `70/40/30 → 50/29/21`; `33.3/33.3/33.4 → 33/33/34`; 60 entradas aleatorias (incl. negativas y >100) siempre suman 100 con enteros 0..100.

**Normalización en carga:** `SaveManager.load_game()` → `Economy.normalize_population_assignments_on_load()`: si el save trae `population_assignments`, normaliza cada entrada presente y descarta regiones inexistentes/entradas corruptas; **si no la trae (v5 o anterior, R1), no crea la clave** — los defaults son implícitos y el hash canónico del roundtrip se conserva. Test C10: fixture v6 con `80/80/80` → `34/33/33`; `−5/60/45` → `0/57/43`; `0/0/0` → default de la región; región inexistente y entrada corrupta descartadas.

### 3.4 API de Economy (R7)

| Función | Uso |
|---|---|
| `get_population_activity_ids()` | actividades del modelo (`agriculture, crafts, commerce`) |
| `get_population_defaults(region_id)` | default por región (sin escribir estado) |
| `get_population_assignment(region_id)` | reparto efectivo (guardado normalizado o default); **no muta** |
| `get_all_population_assignments()` | reparto efectivo de todas las regiones; **no muta** |
| `normalize_population_assignment(assignment, region_id="")` | normalización pública (mayor resto) |
| `set_population_assignment(region_id, assignment)` | núcleo/QA: campaña, cualquier región existente; persiste normalizado |
| `apply_population_assignment(faction_id, region_id, assignment)` | jugador: `_player_only` + región propia; persiste; **sin coste PG/oro**; devuelve producción resultante |
| `preview_population_assignment(region_id, assignment={})` | antes/después + delta + defaults/current; **no muta** |
| `materialize_population_assignments()` | QA/export: escribe el reparto efectivo (defaults incluidos) de las 47 regiones |
| `normalize_population_assignments_on_load()` | normalización en carga (la llama SaveManager) |

**`assign_craft` (Consejo → Oficios, 1 PG, gating por región/trimestre)**: sin cambios de coste/gating; además de fijar `region.craft = craft_id`, fija el reparto de la región al **100 % de ese oficio** (sustituye cualquier reparto anterior). Así los tests R2 de `assign_craft` conservan sus valores exactos (`Borgoña agriculture → grano 7, sal 1, lana 3, vino 2`) y el jugador puede volver a diversificar desde la pantalla Población.

---

## 4. Save v6 y migración

- `autoload/save_manager.gd`: `SAVE_VERSION` `5 → 6` (comentario R7 en la cabecera del archivo). El payload no cambia de forma: el estado ya serializa `economy` completo, que ahora puede incluir `population_assignments`.
- **Roundtrip v6** (test C8): 4 repartos personalizados (Normandía 0/0/100, Isla de Francia 50/30/20, Borgoña 100/0/0, Flandes 20/20/60) → guardar (`r7_v6`, cabecera 6, listado 6) → cambiar estado → cargar → hash canónico idéntico, mapa restaurado exactamente, regiones sin entrada conservan su default, producción de las 6 regiones de Francia idéntica.
- **Migración v5→v6** (test C9): fixture sintético con cabecera 5 y `economy` sin `population_assignments` → carga sin ruptura; hash canónico idéntico (no se materializan defaults); las 47 regiones tienen defaults efectivos (Normandía 100 agricultura, Isla de Francia 100 comercio, Borgoña 100 artesanía); producción de Normandía idéntica; volver a guardar → cabecera 6; aplicar un reparto y roundtrip → hash idéntico y reparto conservado. `materialize_population_assignments()` → 47 entradas, roundtrip del save materializado con hash idéntico.
- **Compatibilidad v5/v4/v3/v2/v1/v0 y R1**: el mapa es opcional; sin él, defaults implícitos. Los saves R1 (muestra sin campaña) no reciben reparto; `apply`/`set` devuelven `campaign_only`.
- **Aserciones de versión actualizadas (solo versión, 5→6 / `SAVE_VERSION`)**:
  - `tests/run_r2_tests.gd`: 2 aserciones (SAVE_VERSION y cabecera del save nuevo).
  - `tests/run_r3_tests.gd`: 3 aserciones (SAVE_VERSION, cabecera y listado).
  - `tests/run_r4_tests.gd`: 4 aserciones (SAVE_VERSION, cabecera, listado y v3→guardar cabecera).
  - `tests/r5/r5_backend_test.gd`: 4 aserciones (etiqueta `_begin`, SAVE_VERSION, cabecera y v4→guardar cabecera). **Nota:** `tests/run_r5_tests.gd` es solo la entrada (`extends "res://tests/r5/r5_backend_test.gd"`); las aserciones viven en el backend heredado y allí se actualizaron. El archivo de entrada no tenía aserciones de versión y no se tocó.
  - Ninguna otra aserción fue relajada ni modificada por mí en esos archivos (los cambios adicionales que aparecen en `run_r2`/`run_r3`/`run_r4` son de `military-r7`, en bloques distintos: mantenimiento 150, ejército inicial, reclutamiento 4/provincia).
- **R6/audio/retratos**: `tests/run_r6_tests.gd`, `tests/r6/r6_audio_test.gd`, `tests/r6/r6_portraits_test.gd` no contienen comprobaciones de `SAVE_VERSION` (verificado por búsqueda); R6 289/0 y R6 tests verdes en la corrida final.
- **Comprobaciones de versión obsoletas fuera del alcance** (ya rotas en el baseline R6 con SAVE_VERSION=5; no forman parte de la suite oficial R1–R6 y no se tocaron): `tests/ui_smoke_r2.gd:458` (espera 2), `tests/ui_smoke_r3.gd:553` (espera 3), `tests/loop_smoke_r4.gd:313` (espera 4).

---

## 5. UI: pantalla `population`

- **Registro:** `UIManager.SCREEN_PATHS["population"] = "res://ui/screens/population_screen.gd"` (único cambio en `autoload/ui_manager.gd`).
- **Acceso:** botón **«Población»** (`PopulationButton`) en la cabecera de `ui/screens/market_screen.gd` (`ui.go_to("population", {})`). Se mantienen los nodos/contratos previos del mercado (`MarketTable`, `MarketFeedback`, `MarketTreasuryLabel`, `MarketRow_*`, `Buy_*`, `Sell_*`, `MarketBlockedPanel`, `BackButton`, prefijo de nodos) — los UI smoke R4/R5 no usan el mercado, pero se comprueba estáticamente y en el smoke R7 que el botón convive con ellos. «Volver al mercado» (`BackButton`) regresa a `market`.
- **Pantalla nueva (`ui/screens/population_screen.gd`, `extends BaseScreen`, sin editar `es.json`):**
  - Selector de región (`RegionSelector`, OptionButton) con las 6 regiones propias del jugador ordenadas por nombre (Bretaña, Borgoña, Flandes, Isla de Francia, Languedoc, Normandía); título y metadatos (oficio histórico, terreno, cultura, Köppen, población formateada).
  - 3 sliders `HSlider` 0–100, paso 1: `PopAgriSlider` (Agricultura), `PopCraftsSlider` (Artesanía), `PopTradeSlider` (Comercio); etiquetas `PopAgriValue`/`PopCraftsValue`/`PopTradeValue` (`NN %`). Nombres de actividad de `crafts.*.name` existentes.
  - **Normalización al mover:** la actividad movida toma el valor pedido; el resto (100−v) se reparte entre las otras dos proporcionalmente a lo que tenían (si ambas eran 0, en partes iguales), con mayores restos para enteros; siempre suma 100. Ej.: desde 100/0/0, Agricultura a 50 → 50/25/25; luego Artesanía a 10 → 60/10/30.
  - **Vista previa:** `PreviewBeforeLabel` (Actual), `PreviewAfterLabel` (Prevista) y `PreviewDeltaLabel` (Diferencia) calculadas con `Economy.preview_population_assignment` sin mutar el estado; resumen `SummaryDefaultsLabel`/`SummaryCurrentLabel`.
  - **Botones:** `ApplyPopulationButton` («Aplicar asignación» → `Economy.apply_population_assignment`; persiste en estado y muestra feedback `PopulationFeedback`), `ResetPopulationButton` («Restablecer al reparto por defecto» → solo borrador, no aplica hasta pulsar Aplicar), `BackButton` («Volver al mercado»).
  - Sin coste de PG ni oro (el gating económico del Consejo sigue en `assign_craft`, 1 PG). La pantalla no escribe `state.economy` directamente: delega en Economy.
- **API QA de la pantalla:** `get_selected_region_id()`, `get_region_ids()`, `select_region(region_id)`, `get_draft_assignment()`, `get_slider_value(activity)`, `get_preview()`, `get_last_apply_result()`.
- **Capturas (11, 1920×1080):** `population_01_mercado_boton.png` (mercado con el botón), `population_02_inicial_normandia.png` (default 100/0/0 y preview antes=después), `population_03_isla_de_francia_default.png` (0/0/100, oro 18), `population_04_borrador_comercio.png` (borrador 0/0/100, Seda +1/oro +9, diferencia), `population_05_aplicado_comercio.png` (aplicado; estado y feedback; actual=Seda +1, oro +9), `population_06_borrador_agricultura.png` (borrador 100/0/0, Grano +14, Seda −1, oro −9), `population_07_aplicado_agricultura.png` (aplicado; Grano +14, Sal +1, Lana +6, Vino +4, oro 0), `population_08_borrador_mixto.png` (borrador 60/10/30 por normalización proporcional), `population_09_restablecido.png` (Restablecer → 100/0/0, diferencia «Sin cambios»), `population_10_isla_de_francia_agricultura.png` (100 % agricultura en Isla de Francia: Grano +2, Pescado +2, Sal +1, Lana +1, Vino +2, oro 0), `population_11_mercado_con_boton.png` (vuelta al mercado).

---

## 6. Archivos

### Nuevos
| Archivo | Contenido |
|---|---|
| `ui/screens/population_screen.gd` | Pantalla `population` (sliders, selector, preview, aplicar/restablecer, feedback, API QA). |
| `tests/r7/r7_population_test.gd` + `.tscn` | Harness headless R7 (200 aserciones): datos/schema, defaults, normalización, producción, trimestre real, preview, API/gating, save v6, migración v5, normalización en carga, `assign_craft`, determinismo, contrato UI. Escribe `population_test_metrics.json`. |
| `tests/r7/r7_population_ui_smoke.gd` + `.tscn` | UI smoke GUI (SubViewport 1920×1080): 153 checks, 11 capturas, `population_ui_metrics.json`, `population_capture_manifest.json`, `population_SHA256SUMS`. |
| `docs/qa/evidence/r7/population_*` | Capturas, logs, métricas, manifiesto, sums y este informe. |

### Modificados (solo lo permitido)
| Archivo | Cambio |
|---|---|
| `autoload/economy_system.gd` | Sección R7 §4: población (defaults, normalización, API, preview, materialización, normalización en carga); producción por mezcla ponderada de los 3 oficios con redondeo único; `assign_craft` fija 100 % del oficio. `get_region_production` conserva forma/contrato y valores por defecto. `_produce_faction`/`resolve_quarter` sin cambios de código (heredan el impacto). |
| `autoload/save_manager.gd` | `SAVE_VERSION 5→6` + comentario; llamada a `Economy.normalize_population_assignments_on_load()` tras `state.from_dict()` en `load_game()`. |
| `autoload/ui_manager.gd` | Solo `SCREEN_PATHS`: `"population": "res://ui/screens/population_screen.gd"`. |
| `ui/screens/market_screen.gd` | Solo botón `PopulationButton` («Población») en la cabecera y `_on_population_pressed()` → `ui.go_to("population", {})`. Sin renombrar nodos existentes. |
| `content/tsb/data/economy.json` | Bloque `population` (activities, default_policy, defaults_by_craft, normalization, note). SHA-256 actual: `80a808a7673956553a4ceef56741584a16bf898eb67791ab74c45095865834c3`. |
| `content/tsb/schema/economy.schema.json` | Propiedad `population` (estricta; `additionalProperties:false` se mantiene). Validado por R5 y por el test R7 con `tests/r2/schema_validator.gd`. SHA-256: `8b9ef39e8613af437b28e425080e8011dcee3c4e3bf77c10c53b056a8a2fb749`. |
| `content/tsb/IMPORT_MANIFEST.md` | Hash de `economy.json` en la tabla R2 actualizado al actual; sección «Actualización R7 (§4)» añadida; el hash histórico de la sección R5 se conserva. |
| `tests/run_r2_tests.gd`, `tests/run_r3_tests.gd`, `tests/run_r4_tests.gd`, `tests/r5/r5_backend_test.gd` | Solo aserciones de versión de save 5→6 (ver §4). |

### No tocados
`autoload/game_state.gd`, `autoload/military_system.gd`, `autoload/diplomacy_system.gd`, `autoload/music_manager.gd`, `ui/screens/{map_screen,council_screen,diplomacy_screen,army_screen,recruit_screen,attack_screen,battle_screen,main_menu}.gd`, `content/tsb/text/es.json`, `content/tsb/data/regions.json`, `tests/run_r7_tests.gd`, `tests/ui_smoke_r4.gd`, `tests/ui_smoke_r5.gd`, `tests/run_r6_tests.gd`, arte/audio. (Los cambios que `git status` muestra en esos archivos son de otros agentes R7 en el árbol compartido.)

---

## 7. Tests ejecutados y comandos

Wrapper: `python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode headless|gui --log <ruta> --timeout 540 '<arg>'`. Logs en `docs/qa/evidence/r7/`.

| Test | Comando (args) | Resultado |
|---|---|---|
| R7 headless | `--mode headless --arg=res://tests/r7/r7_population_test.tscn` | **200/0** `R7_POPULATION_OK` |
| R7 UI smoke | `--mode gui --arg=res://tests/r7/r7_population_ui_smoke.tscn` | **153/0/11** `R7_POPULATION_UI_SMOKE_OK` |
| R1 | `--mode headless --arg=--script --arg=res://tests/run_tests.gd` | **194/0** |
| R2 | `--mode headless --arg=--script --arg=res://tests/run_r2_tests.gd` | **308/0** |
| R3 | `--mode headless --arg=--script --arg=res://tests/run_r3_tests.gd` | **418/0** |
| R4 | `--mode headless --arg=--script --arg=res://tests/run_r4_tests.gd` | **553/0** |
| R5 | `--mode headless --arg=--script --arg=res://tests/run_r5_tests.gd` | **191/0** |
| R6 | `--mode headless --arg=--script --arg=res://tests/run_r6_tests.gd` | **289/0** |
| UI smoke R4 | `--mode gui --arg=res://tests/ui_smoke_r4.tscn` | **508/0/31** ✅ (ver §8.1) |
| UI smoke R5 | `--mode gui --arg=res://tests/ui_smoke_r5.tscn` | **240/0/7** |

**Cobertura del test headless R7 (200 aserciones):** C1 datos/schema (16), C2 defaults por región y getters sin efectos (17), C3 normalización (21), C4 producción defaults + 3 puros + mezcla + por región (20), C5 impacto en `resolve_quarter` (5), C6 preview sin mutar estado (19), C7 API/gating (17), C8 roundtrip v6 (16), C9 migración v5→v6 + materialización (22), C10 normalización en carga (8), C11 `assign_craft` (7), C12 determinismo (4), C13 contrato estático UI (23), + checks de schema. (El detalle exacto por aserción está en `population_test.log`, numeradas `[R7-POP-001]`…`[R7-POP-200]`.)

**Cobertura del UI smoke R7 (153 checks):** estructura/nodos/rango de sliders y viewport; defaults Normandía 100/0/0 e Isla de Francia 0/0/100; etiquetas; vista previa antes/después/delta; mover sliders a 0/0/100 y 100/0/0; aplicar y verificar `state.economy.population_assignments`, `get_region_production` (bienes y oro distintos), feedback y resumen; normalización proporcional 50/25/25 y 60/10/30; restablecer; aplicar en Isla de Francia (100 % agricultura: grano 2, pescado 2, sal 1, lana 1, vino 2, oro 0) y restaurar default; volver al mercado y reentrar; 11 capturas mínimas.

---

## 8. Límites, decisiones y desviaciones

### 8.1 R4 UI smoke: incidencia transitoria por cambios concurrentes, resuelta
En la primera corrida, `tests/ui_smoke_r4.tscn` (GUI) dio **501/7/31**: 7 fallos de flujos que no toqué, dependientes de cambios concurrentes de otros agentes (ejército inicial/upkeep de `military-r7` §5 y previsiones de matrimonio/alianza/vasallaje con diplomacia/militar en curso: matrimonio 19/50→34/50 y 66/50→81/50, alianza 82/55→102/55, ejércitos 1→2, vasallaje 85→68, tesoro del boletín 7624→7608). Avisé a `military-r7` (dueño de `ui_smoke_r4.gd`), que actualizó esas expectativas; **no edité `ui_smoke_r4.gd`**. Re-ejecutado sobre el árbol actualizado: **508/0/31, `GK2F_R4_UI_SMOKE_OK`**, log `population_regression_ui_smoke_r4.log`. R4 harness headless (553/0), R5 UI smoke (240/0/7) y R7 UI smoke (153/0/11) también verdes.

### 8.2 Defaults 100 % oficio histórico vs 50/30/20
Ver §1 y §3.2. Un default mixto 50/30/20 haría que la producción por defecto difiriera de los valores exactos que R2–R5 exigen (y de la calibración R5). Se priorizó «mantener defaults equivalentes a la producción actual» y se dejó la política parametrizada en `economy.json.population.defaults_by_craft`. Si el lead prefiere un default mixto visible, habría que actualizar esos valores exactos en R2–R5 y recalibrar; no se hizo para no romper las suites existentes.

### 8.3 Coste/gating del reparto
Aplicar el reparto porcentual en la pantalla Población es **gratuito** (sin PG ni oro); el GDD §4 no fija coste y se mantiene el gating/coste del Consejo solo para `assign_craft` (1 PG por región/trimestre, que fija el 100 % del oficio). Riesgo de balance: el jugador puede reasignar libremente cada trimestre; se documenta como decisión. Si se desea coste, puede añadirse después sin cambiar el modelo de datos.

### 8.4 Alcance del impacto
El reparto altera la **producción trimestral de bienes y oro** por región (`get_region_production`, `_produce_faction`, `resolve_quarter`). No cambia precios de mercado (`get_market_price`), riesgo/beneficio de expediciones (`get_best_trade`), mantenimiento ni construcción. La IA no gestiona repartos (defaults). Una región conquistada conserva el reparto que tuviera en el estado.

### 8.5 Semántica de `craft` y redondeo
`get_region_production().craft` sigue devolviendo `region.craft` (oficio histórico/principal), no la actividad mayoritaria del reparto, para conservar el contrato R2–R6. La mezcla se redondea una sola vez por bien/oro tras sumar actividades; pesos pequeños pueden desaparecer por redondeo (documentado en §2.1).

### 8.6 Ruido de evidencias por árbol compartido
Ejecutar los smokes/harness R4/R5/R6 sobrescribe capturas/métricas en `docs/qa/evidence/{r4,r5,r6}` (comportamiento normal ya documentado en R6). No es parte de esta entrega. Otros agentes R7 están escribiendo en `docs/qa/evidence/r7/` y en archivos compartidos; mis evidencias son solo `population_*`.

---

## 9. Reproducibilidad y hashes

- `content/tsb/data/economy.json`: `80a808a7673956553a4ceef56741584a16bf898eb67791ab74c45095865834c3`
- `content/tsb/schema/economy.schema.json`: `8b9ef39e8613af437b28e425080e8011dcee3c4e3bf77c10c53b056a8a2fb749`
- `ui/screens/population_screen.gd`: `f73bd8f78a05532f6145636f2dc964e13f13660c1f953946dedbcf49fbdc59cd`
- Capturas: hashes en `population_SHA256SUMS` (11 PNG) y `population_capture_manifest.json`.
- Resto de evidencias (logs, métricas, manifiesto, informe): `population_evidence_SHA256SUMS`.

Evidencias principales: `docs/qa/evidence/r7/population_test.log`, `population_test_metrics.json`, `population_ui_smoke.log`, `population_ui_metrics.json`, `population_capture_manifest.json`, `population_SHA256SUMS`, `population_01..11_*.png`, `population_regression_r1..r6.log`, `population_regression_ui_smoke_r4.log`, `population_regression_ui_smoke_r5.log`, `population_report.md`.
