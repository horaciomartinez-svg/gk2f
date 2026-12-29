# R5 — Núcleo backend (informe de sistemas)

**Fecha:** 2026-12-29 (America/Mexico_City) · **Baseline:** `main` en `b0d5f2c` (tag `gk2f-r4-art` en `613008d`) · **Sin commit ni tag** (cierre a cargo del root).
**Alcance:** prompt `docs/gdd/prompt_DSH_GK2F_R5_v1.md` §3 (IA estratégica), §4 (calibración + N3), §6 (D-097) y §7 (save v5 + regresión + evidencias). No se tocaron `ui/**`, `scripts/main.gd`, `content/tsb/text/es.json`, `content/tsb/art/**`, `tests/run_r5_tests.gd` ni archivos de otros agentes.

---

## 1. Archivos tocados

| Archivo | Cambio |
|---|---|
| `autoload/game_state.gd` | Campo `ai_only` (save v5); helpers `is_faction_active`, `is_faction_eliminated`, `get_active_faction_ids`, `get_eliminated_faction_ids`, `add_chronicle_entry`; normalización de `diplomacy.eliminated`, `military.ai_year`, `military.conquest_log`; defaults en `from_dict` para saves v4. |
| `autoload/military_system.gd` | IA estratégica (reclutamiento/formación/objetivos/casus belli/movimiento/defensa del núcleo/paz), `apply_army_upkeep`/`get_army_upkeep` (misma fórmula que el jugador), D-097 (`CONQUERED_VASSALS`, `get_conquered_vassals_mode`, `_eliminate_faction`), N3 (malla con río/puentes, enrutado BFS, spawns pasables), historial `conquest_log`, cachés IA por trimestre. |
| `autoload/diplomacy_system.gd` | IA anual R5: sobornos con oro, alianzas anti-líder con tope, tributos y vasallajes IA–IA, paz por agotamiento, comandantes; `eliminate_faction`; prioridad de `get_casus_belli`; filtros `_is_live_faction` en listados/ofertas; caché de poder durante `resolve_quarter`; `ai_only` en ofertas/gobiernos. |
| `autoload/economy_system.gd` | Economía IA: mantenimiento de ejércitos (llama a Military), política fiscal impuestos/limosna, obras públicas IA, `ai_only` (la facción del jugador recibe trato IA), filtro de obras IA en el boletín del jugador. |
| `autoload/save_manager.gd` | `SAVE_VERSION = 5` (con nota de migración). |
| `autoload/turn_engine.gd` | `start_new_game(..., ai_only_value = false)`; sin autosave por trimestre en `ai_only`. |
| `content/tsb/data/military.json` | Parámetros IA, bloque `conquest`, malla N3 (`tactical_grid`), cobertura de `puente` (defensa 1), notas. |
| `content/tsb/data/diplomacy.json` | Parámetros IA nuevos (sin tocar aceptación ni relaciones iniciales). |
| `content/tsb/data/economy.json` | Parámetros fiscales/de gasto IA (sin tocar reglas del jugador). |
| `content/tsb/schema/military.schema.json`, `diplomacy.schema.json` | Claves R5 (schemas); `economy.schema.json` no requirió cambio. |
| `content/tsb/IMPORT_MANIFEST.md` | Hash de `economy.json` actualizado y sección «Actualización R5» con hashes finales de military/diplomacy/economy. |
| `tests/r5/r5_backend_test.gd` | **Nuevo harness R5 backend** (173 aserciones; escribe `docs/qa/evidence/r5/ai_calibration.json`). |
| `tests/run_r2_tests.gd`, `tests/run_r3_tests.gd`, `tests/run_r4_tests.gd` | **Solo aserciones de versión de save** (4→5) y `listed_v3` 4→5; ninguna aserción relajada. Ver §10. |
| `docs/qa/evidence/r5/` | `backend_test.log`, `ai_calibration.json`, `regression_run_*.log`, este informe. |

**No tocados:** `ui/**`, `scripts/main.gd`, `content/tsb/text/es.json`, `content/tsb/art/**`, `tests/run_r5_tests.gd`, `tests/ui_smoke*.gd`, `tests/fixtures/**`, archivos de intro/efectos. `C:\Proyectos\TSB` solo lectura (no se escribió).

---

## 2. Modo sin jugador (`ai_only`) — cómo se activa

- `GameState.ai_only: bool` (default `false`). Se activa con `State.new_campaign_game(faction, seed, difficulty, true)` o `Engine.start_new_game(faction, seed, difficulty, true)`; se persiste en save v5 (`from_dict` default `false` para v4).
- Con `ai_only = true` **las 14 facciones** (incluida `player_faction`) juegan como IA:
  - Militar: `_resolve_ai_military` incluye al jugador; sin ataques ofensivos antes de `attack_min_turn = 6`.
  - Economía: `resolve_ai_economy` incluye al jugador (producción, mantenimiento de región y de ejército, impuestos, obras, limosna); no se aplica el bloque de jugador de `resolve_quarter` ni el evento trimestral del jugador.
  - Diplomacia: `_ai_diplomacy` incluye al jugador como IA; no se generan ofertas al jugador; gobiernos/comandantes también para su facción.
  - No se autoguarda cada trimestre en `ai_only` (acelera el harness; `save.save_game` sigue funcionando).
- `State.is_faction_active(fid)` = existe, no eliminada y con ≥1 región; `get_active_faction_ids()` (API para leyenda/listados), `is_faction_eliminated()`, `get_eliminated_faction_ids()`.

**Determinismo:** la IA militar/económica/diplomática no consume RNG (las batallas IA usan `_resolve_field_battle(..., use_rng=false)`); los eventos familiares siguen usando el RNG persistido (`Engine.rng`). Semilla fija 1337 ⇒ mismo hash canónico final en dos ejecuciones (comprobado).

---

## 3. IA estratégica (§3)

### 3.1 Decisiones y prioridades (military_system)

1. **Tesoro/ejército (trimestral):** recluta mientras `tesoro ≥ recruit_gold_min` conservando `reserve_gold`; cupo `recruit_max_per_quarter = 2`, `recruit_max_war = 4` en guerra, `recruit_max_rich = 6` con tesoro ≥ `rich_treasury`; tope total `max_units_total = 36`; unidades por postura (agresiva: hombres de armas/sargentos; defensiva: ballesteros/milicia; equilibrada: ballesteros/sargentos/milicia). Forma ejércitos hasta `max_armies = 3` (`4` si rico), `max_units_per_army = 6` (`8` si rico). Paga oro de reclutamiento (mismo coste que el jugador).
2. **Guerra con casus belli ligero:** `_ai_casus_reason` devuelve, por orden: casus diplomático ya registrado (`tribute_default`, `peace_broken`, …), **`reclaim`** (región perdida que sigue en poder del vecino), **`weak_neighbor`** (poder propio ≥ 1,25 × el suyo), **`claims`** (vecino con relación < `claim_relation_threshold = 10`). Antes de declarar se registra el casus en `diplomacy.casus_belli`.
3. **Declaración/ataque:** ratio local = poder de los ejércitos propios sin mover adyacentes al objetivo / poder defensor real (N1/N2 con terreno/muro). Declarar exige `ratio ≥ declare_ratio` según postura (agresiva 1,3; equilibrada 1,5; defensiva 1,8), cupo anual de guerras nuevas (1; 2 en agresivas) y casus. En guerra se ataca con `ratio ≥ at_war_ratio = 1,3`. Tope de **1 ataque por año** y **1 conquista por guerra y bando** (`max_conquests_per_war`), medido en `military.conquest_log`; agotado el botín, la IA busca paz. No mueve tropas ofensivas antes del turno 6.
4. **Defensa del núcleo:** núcleo = capital (o región propia de mayor `base_wealth` si la capital se perdió). `_ai_core_threatened` detecta ejércitos enemigos en guerra en regiones adyacentes; las defensivas concentran allí sus ejércitos y el resto envía al menos uno.
5. **Movimiento con objetivo:** `_ai_attack_candidates` puntúa objetivos permitidos (no aliado, no vasallo/señor, no paz forzosa) por debilidad defensiva; `_ai_plan_movements` reparte los ejércitos libres (greedy, hasta `armies_per_objective = 3` por objetivo) y los enruta por territorio propio con BFS; los sobrantes se apuestan en la frontera (defensivas: la más cercana al núcleo). Paga `move.gold_per_region = 30` (reserva 200).
6. **Paz:** en Q4 `_ai_diplomacy` firma paz IA–IA si **ambos** bandos aceptan `evaluate_peace` (misma fórmula que el jugador) o por **agotamiento** tras `ai_peace_exhaustion_quarters = 12` trimestres de guerra. Las ofertas al jugador (partida normal) siguen usando `evaluate_peace`/`evaluate_alliance`/`evaluate_tribute`.
7. **Nombramientos básicos:** `_ai_governments` (hasta 2 gobernadores por facción, ya existente) y `_ai_commanders` (hasta 2 comandantes por facción; solo si el personaje tiene más Mando que el gobernante). Ambos en Q4; primero comandantes y después gobernadores.

### 3.2 Diplomacia IA (diplomacy_system, cierre de año)

- **Construcción de relaciones:** sobornos IA con oro (coste 200; rendimiento decreciente 0,5; misma fórmula que `bribe` del jugador, la IA no usa PG) hasta relación 35; máximo 1/año por facción; evita al líder en prestigio.
- **Alianzas anti-líder:** se identifica al líder en prestigio (desempate por id); **ninguna alianza nueva lo incluye**; los no-líderes se alían entre sí si relación ≥ `coalition_relation = 15` y `evaluate_alliance` pasa en ambos sentidos, con `max_alliances_per_faction = 2` activas.
- **Tributos IA–IA:** el más débil (en poder) con relación ≥ 0 y tesoro ≥ 1500 ofrece 150 oro/año × 3 años a un más fuerte; aceptación con `evaluate_tribute` (misma tabla).
- **Vasallajes IA–IA:** independiente sin vasallos, relación ≥ 25, `evaluate_vassalage` (poder ≥ 2× y aceptación). 150 oro/año; los vasallos entran en las guerras de su señor (hook existente).
- **Ofertas al jugador:** solo en partida normal (paz/alianza/tributo), como en R4.
- `get_casus_belli` prioriza hechos explícitos (`tribute_default`/`peace_broken` > `reclaim` > `claims` > `weak_neighbor`) para no tapar los casus de R4.

### 3.3 Economía IA (economy_system)

- **Mantenimiento de ejércitos IA igual que el jugador:** 10 oro/ejército + 2 oro/unidad por trimestre (`MilitarySystem.apply_army_upkeep`, con tope en tesoro). También para la facción del jugador en `ai_only`.
- **Impuestos según tesoro:** si tesoro < `tax_low_threshold = 6000`, +15 % del oro producido; si > `tax_high_threshold = 12000`, −10 %.
- **Limosna/corte:** en Q4 gasta `alms_fraction = 0,4` del exceso sobre `wealth_soft_cap = 12000`.
- **Obras públicas:** con tesoro ≥ `build_threshold = 5000` encola la mejora más barata no construida/en cola en su región de mayor riqueza (mismos costes/efectos que el jugador; la IA no usa PG).
- Venta de excedentes y compra de grano como en R2.

> **Paridad:** la IA usa las mismas fórmulas de poder, batalla (N1/N2 headless; N3 solo jugador), aceptación diplomática, costes de oro, mantenimiento y reclutamiento que el jugador. La IA no usa PG en ninguna acción (así era ya en R3/R4). La paz por agotamiento es una decisión estratégica de la IA (el jugador conserva `propose_peace` con `evaluate_peace`).

### 3.4 Parámetros finales

**`military.json.ai`:** `reserve_gold 800`, `recruit_gold_min 1000`, `recruit_max_per_quarter 2`, `recruit_max_war 4`, `recruit_max_rich 6`, `rich_treasury 5000`, `max_armies 3`, `max_armies_rich 4`, `max_units_per_army 6`, `max_units_per_army_rich 8`, `max_units_total 36`, `attack_min_turn 6`, `at_war_ratio 1.3`, `declare_ratio_agresiva 1.3`, `declare_ratio_equilibrada 1.5`, `declare_ratio_defensiva 1.8`, `weak_neighbor_ratio 1.25`, `claim_relation_threshold 10`, `armies_per_objective 3`, `max_new_wars_per_year 1`, `max_new_wars_per_year_aggressive 2`, `max_attacks_per_quarter 1`, `max_attacks_per_year 1`, `max_conquests_per_war 1`, `move_gold_reserve 200`.
**`military.json.conquest`:** `conquered_vassals "liberar"`, `prestige_gain 50`.
**`diplomacy.json.ai` (nuevos):** `commanders_per_faction 2`, `coalition_relation 15`, `max_alliances_per_faction 2`, `bribe_cost 200`, `bribe_reserve 1200`, `bribe_target_relation 35`, `max_bribes_per_year 1`, `ai_tribute_gold 150`, `ai_tribute_years 3`, `ai_tribute_relation 0`, `tribute_reserve 1500`, `vassal_relation 25`, `ai_peace_exhaustion_quarters 12` (se conservan los de R4: `ai_peace_min_quarters 2`, `ai_peace_power_ratio 0.8`, `ai_peace_max_quarters 8`, `alliance_relation 45`, `tribute_relation 20`, `tribute_offer_gold 150`, `governors_per_faction 2`).
**`economy.json.ai`:** `enabled true`, `sell_reserve 8`, `sell_fraction 0.5`, `grain_reserve 11`, `sell_price_factor 0.85`, `tax_low_threshold 6000`, `tax_low_bonus 0.15`, `tax_high_threshold 12000`, `tax_high_relief 0.1`, `build_threshold 5000`, `wealth_soft_cap 12000`, `alms_fraction 0.4`.

---

## 4. Resultados de la simulación de 100 años (semilla 1337, `ai_only`, Francia IA)

Evidencia: `docs/qa/evidence/r5/ai_calibration.json` y `backend_test.log`. Dos ejecuciones independientes (400 trimestres cada una):
- `hash_run1 = hash_run2 = c901fed80569c27e415bf453d33dd80bb1be5a24722c3f301d68d3627d823bdb` (determinismo exacto; mismos cambios de dueño/guerras/ejércitos).
- Duración: 37,6 s y 38,1 s por simulación (harness completo 81,8 s).

| Métrica | Valor |
|---|---|
| Guerras únicas | 68 (30 justificadas al declarar: `claims` 11 + `weak_neighbor` 19; 38 restantes son arrastres de vasallos u otras) |
| Paz firmada (registros; incluye pares de casas con vasallos) | 465 |
| Alianzas firmadas | 151 (todas de coalición anti-líder; **0 con el líder en prestigio**) |
| Tributos firmados | 173 |
| Vasallajes firmados | 11 |
| Sobornos IA / gobernadores / comandantes | 170 / 152 / 7 |
| Paz IA–IA (resumen anual) / por agotamiento | 203 / 26 |
| Cambios de dueño de región en 100 años | **292** |
| Conquistas registradas (`conquest_log`) | 335 |
| Eliminaciones D-097 | **HRE** (1368, por Polonia), **Hungría** (1400, por Horda de Oro), **Bizancio** (1413, por Horda de Oro) |
| Facciones activas al final | 11; sin eliminar antes del año 5; 1 guerra viva; 44 ejércitos |

**Cobertura en los primeros 25 años (100 turnos):** las 14 facciones participan y **declaran** ≥1 guerra y firman ≥1 tratado de paz/alianza/tributo/vasallaje (listas de faltantes vacías). Primera guerra en turno ≤ 54 (Polonia) y resto ≤ 8; primer tratado en turno ≤ 12.

| Facción | Guerras declaradas | 1.ª guerra (turno) | 1.er tratado (turno) | Tesoro año 5 | Tesoro año 50 | Tesoro año 100 |
|---|---|---|---|---|---|---|
| aragon | 3 | 7 | 12 | 5546 (1 r) | 18331 (5 r) | 21356 (4 r) |
| bohemia | 4 | 7 | 8 | 12267 (2 r) | 21196 (4 r) | 15161 (3 r) |
| byzantium | 7 | 7 | 12 | 13585 (2 r) | 12781 (2 r) | eliminada 1413 |
| castile | 7 | 8 | 4 | 16160 (4 r) | 24743 (6 r) | 24537 (6 r) |
| england | 5 | 7 | 8 | 14650 (4 r) | 19512 (4 r) | 20772 (3 r) |
| france | 6 | 7 | 4 | 20688 (6 r) | 23707 (5 r) | 19275 (5 r) |
| golden_horde | 7 | 7 | 12 | 10319 (3 r) | 24900 (7 r) | 31697 (10 r) |
| granada | 6 | 7 | 8 | 11339 (2 r) | 12588 (1 r) | 12569 (1 r) |
| hre | 2 | 7 | 8 | 22528 (5 r) | eliminada 1368 | — |
| hungary | 3 | 7 | 4 | 18640 (3 r) | 18089 (2 r) | eliminada 1400 |
| mamluks | 4 | 7 | 8 | 17533 (5 r) | 16449 (3 r) | 22668 (7 r) |
| papacy | 6 | 8 | 4 | 16971 (5 r) | 13991 (1 r) | 14111 (2 r) |
| poland | 5 | 54 | 4 | 10492 (2 r) | 14373 (2 r) | 14888 (1 r) |
| scotland | 3 | 7 | 4 | 15405 (3 r) | 22167 (5 r) | 21998 (5 r) |

**Banda económica definida y comprobada (asserts en el harness):**
- Año 5 (1342 Q1): toda facción activa con tesoro ≥ 3000, ≥1 región y unidades ≥ 1; ninguna eliminada antes del año 5. Resultado: 14/14 activas, tesoro mínimo **5546**, máximo 22528, unidades 30–36.
- Año 50 (1387 Q1): activas en [3000, 30000]; ninguna con > 25 % del total; ≥ 10 activas. Resultado: 13 activas, mínimo **12588**, máximo **24900**, cuota máxima **10,3 %**.
- Año 100 (1437 Q1): activas en [3000, 40000]; ninguna con > 25 % del total; ≥ 8 activas. Resultado: 11 activas, mínimo **12569**, máximo **31697**, cuota máxima **14,5 %**.

Las bandas quedan documentadas en `tests/r5/r5_backend_test.gd` (`BAND_Y5_MIN`, `BAND_Y50_MIN/MAX`, `BAND_Y100_MIN/MAX`, `BAND_MAX_SHARE`) y en `ai_calibration.json.config.bands`.

**Decisiones IA observadas en la simulación:** `attacks`, `moves`, `objectives`, `army_upkeep`, `tax_subir`, `tax_bajar`, `alms`, `built`, gobernadores y comandantes — todos `true`/≥1 en los asserts.

---

## 5. Refinamiento N3 (§4) — interpretación y cambios

El GDD del repo (`docs/gdd/GDD_Motor_GK2_Fiel_v1.md`, `GDD_TSB2_Sobre_Motor_GK2F_v1.md`) **no contiene un §10.4** con detalle de malla; se documenta la interpretación aplicada (también en `military.json.tactical_grid_note`):

- **Malla 4×3 = 12 tiles** (se conserva lo exigido por R3): columna 0 despliegue atacante, columna 3 defensor; ambos sobre celdas pasables.
  ```
  fila 0: pastizal          puente        villa        villa_calle
  fila 1: pastizal_arbustos rio           camino       villa
  fila 2: colina            puente_villa  bosque       pradera
  ```
- **Río/puente:** el río ocupa (1,1) y es infranqueable; hay dos cruces: (1,0) `puente` y (1,2) `puente_villa`. La fila 1 no tiene cruce propio: sus unidades deben rodear.
- **Rutas de cruce:** `_try_tactical_move` mantiene `advance/hold/retreat/attack` y ahora enruta con **BFS de 4 vecinos** (orden determinista: frente, vertical arriba/abajo, atrás) sobre celdas pasables y no ocupadas por enemigo vivo (las propias pueden compartir celda, como en R3). Cualquier unidad de cualquier fila alcanza la columna contraria (probado para atacantes y defensores en filas 0, 1 y 2).
- **Cobertura del puente:** `puente` pasa de defensa 0 a **defensa 1** (`puente_villa` ya 1); con `terrain_defense_scale 0,15` una unidad sobre el puente recibe +15 % de defensa; comprobado con `_tactical_tile_defense == 1`.
- **Spawns razonables:** `_create_tactical_battle` calcula las filas pasables de la columna 0 y de la columna `cols-1` y reparte las unidades solo entre ellas; nunca se despliega sobre agua/montaña. Se conservan las columnas 0/3 y el arte de los 12 tiles.
- **Compatibilidad R3:** malla 4×3/12 tiles/columnas 0 y 3, `advance` de la fila 0 al puente (col 1), avance de defensores de col 3 a 2, y auto-resolución determinista → R3 sigue en 412/0.

---

## 6. D-097 — eliminación por conquista total (§6)

- **Conmutador:** `MilitarySystem.CONQUERED_VASSALS = "liberar"` (constante) y `military.json → conquest.conquered_vassals` (valor actual `"liberar"`); para pasar a transferir: cambiar la constante o el JSON a `"transferir"`. `prestige_gain = 50` (configurable).
- **Disparo:** al conquistar la última región de una facción (`_apply_conquest_and_prestige`), se llama a `_eliminate_faction(defender, conqueror)`.
- **Pasos:** (1) disuelve todos sus ejércitos (`_remove_army`, que libera comandantes) y borra sus guarniciones; (2) elimina sus guerras de `military.wars` y `quarter_wars`; (3) `Diplomacy.eliminate_faction` limpia alianzas, tributos, paces, bodas, casus belli, ofertas, sobornos, relaciones, gobernadores y comandantes; libera a sus vasallos (o los transfiere al conquistador si `"transferir"`), y deshace su propio vasallaje; (4) **+50 de prestigio** al conquistador (además de los +15 por región); (5) marca `factions[fid].eliminated = true`, `eliminated_year/by/mode`; (6) registra la caída en `diplomacy.eliminated` (orden de desaparición: `faction, by, year, quarter, turn, regions, mode, prestige_gain`); (7) entrada **inmediata** en crónica (`kind = "conquest"`, título «Desaparición de …», líneas de ejércitos disueltos, guerras terminadas, vasallos liberados/transferidos y prestigio).
- **No fantasma (API para UI/leyenda):** `State.is_faction_active(fid)`, `get_active_faction_ids()`, `State.is_faction_eliminated(fid)`, `get_eliminated_faction_ids()`; `Military.get_armies/get_wars/get_power` de la eliminada quedan vacíos/0; `Diplomacy.get_alliances/get_tributes/get_vassalages/get_peaces/get_marriages/get_treaties/get_offers_to` filtran facciones no vivas; `_prune_offers`, `_ai_diplomacy`, `_ai_governments`, `_ai_commanders` y `_declare_war` excluyen eliminadas. El root solo debe usar `get_active_faction_ids()` en la leyenda.
- **Prueba:** `R5-080…R5-117`: conquista real de las 2 regiones de Escocia por Inglaterra con ejércitos (`_resolve_field_battle`), con vasallos (Polonia), guerra, alianzas/tributos/paces/bodas/casus/ofertas/sobornos/relaciones/gobernadores/comandantes/guarnición de fixture; verifica cada punto (incluido +80 de prestigio = 15×2 + 50, crónica, listados, API) y el modo `"transferir"` (Polonia pasa a Inglaterra; ejército de reserva disuelto).

---

## 7. Save v5 y migración (§6/§7)

- `SAVE_VERSION = 5`. Campos nuevos: `state.ai_only`; `diplomacy.eliminated`; `military.ai_year`; `military.conquest_log` (más `factions[*].eliminated*`, presentes solo tras eliminar).
- `from_dict` / `_ensure_*` dan **defaults** a saves v4: `ai_only = false`, `eliminated = []`, `ai_year = {}`, `conquest_log = []`; una facción sin regiones de un save v4 no se marca eliminada (no hubo conquista registrada) y `is_faction_active` la excluye.
- **Pruebas (R5-118…R5-173):** roundtrip v5 normal (hash canónico idéntico, cabecera 5), roundtrip v5 `ai_only` (hash, `ai_only=true`, `ai_year` restaurado, y cargar+continuar un trimestre = no cargar), migración de un save v4 sintético sin campos R5 (carga, defaults, turno siguiente resuelve, al guardar cabecera 5, fantasma v4 excluido de activas), y roundtrip v5 con facción eliminada (hash idéntico, sigue eliminada, sin ejércitos/guerras, registro conservado).

---

## 8. Pruebas y comandos

Wrapper Godot (`C:\Proyectos\gk2f_r3_evidence\run_godot.py`), desde `C:\Proyectos\gk2f`:

```
python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode headless --log docs/qa/evidence/r5/backend_test.log --timeout 540 --arg=--script --arg=res://tests/r5/r5_backend_test.gd
python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode headless --log docs/qa/evidence/r5/regression_run_tests.log --timeout 540 --arg=--script --arg=res://tests/run_tests.gd
python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode headless --log docs/qa/evidence/r5/regression_run_r2_tests.log --timeout 540 --arg=--script --arg=res://tests/run_r2_tests.gd
python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode headless --log docs/qa/evidence/r5/regression_run_r3_tests.log --timeout 540 --arg=--script --arg=res://tests/run_r3_tests.gd
python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode headless --log docs/qa/evidence/r5/regression_run_r4_tests.log --timeout 540 --arg=--script --arg=res://tests/run_r4_tests.gd
```

| Harness | Resultado | Tiempo | Log |
|---|---|---|---|
| **R5 backend** (`tests/r5/r5_backend_test.gd`) | **PASS=173 FAIL=0** (`R5_HARNESS_OK`) | 81,8 s (2×100 años + N3 + D-097 + saves) | `docs/qa/evidence/r5/backend_test.log` |
| R1 (`tests/run_tests.gd`) | PASS=194 FAIL=0 | 2,3 s | `docs/qa/evidence/r5/regression_run_tests.log` |
| R2 (`tests/run_r2_tests.gd`) | PASS=308 FAIL=0 | 4,6 s | `docs/qa/evidence/r5/regression_run_r2_tests.log` |
| R3 (`tests/run_r3_tests.gd`) | PASS=412 FAIL=0 | 5,1 s | `docs/qa/evidence/r5/regression_run_r3_tests.log` |
| R4 (`tests/run_r4_tests.gd`) | PASS=553 FAIL=0 | 6,2 s | `docs/qa/evidence/r5/regression_run_r4_tests.log` |

**Resumen R5 backend (salida):** `PASS=173 FAIL=0` · `R5_HARNESS_OK`. Métricas de la simulación en `ai_calibration.json` (resumen en §4).

---

## 9. Desviaciones y notas

1. **§10.4 del GDD inexistente:** el prompt cita «GDD §10.4» para N3; en `docs/gdd/` no existe. Se documenta la interpretación en §5 y en `military.json.tactical_grid_note`.
2. **Aserciones de versión en harness previos (imprescindible, no relajación):** `run_r2_tests.gd` (SAVE_VERSION 4→5, cabecera 4→5), `run_r3_tests.gd` (SAVE_VERSION 4→5, cabecera 4→5, `listed_v3` 4→5), `run_r4_tests.gd` (SAVE_VERSION 4→5, cabecera 4→5, `listed_v4` 4→5, cabecera tras v3→v5). Ninguna otra aserción fue modificada. Mismo patrón que R4 aplicó sobre R3.
3. **Ajustes de integración R5 en sistemas existentes:** el mantenimiento de ejércitos IA se aplica en `Economy.resolve_ai_economy` (no en Military) para que el orden economía→militar no duplique cargos; `resolve_quarter` militar omite el mantenimiento del jugador cuando `ai_only` (ya lo pagó la IA); las obras IA se completan pero el boletín del jugador solo anuncia las de sus regiones (R2-229/230/234); `get_casus_belli` prioriza casus explícitos (R4-219); `_ai_governments`/`_ai_commanders` iteran facciones no eliminadas aunque no tengan regiones (fixture R4 O-1 del señor sin tierras propias).
4. **IA sin PG y paz por agotamiento:** la IA no usa PG (heredado de R3/R4); la paz por agotamiento es una decisión estratégica IA–IA, documentada; el jugador mantiene `evaluate_peace` en `propose_peace`.
5. **Sin tocar:** UI (leyenda: el root debe usar `State.get_active_faction_ids()`), intro, efectos, textos, arte, `tests/run_r5_tests.gd` (root), `tests/ui_smoke*.gd`. No se hizo commit ni tag.
6. **Pendiente para el root:** integrar `tests/r5/r5_backend_test.gd` en `tests/run_r5_tests.gd`/manifest R5, filtro de leyenda UI con `get_active_faction_ids()`, reporte global R5, commit y tag `gk2f-r5`. `C:\Proyectos\TSB` no se escribió.
