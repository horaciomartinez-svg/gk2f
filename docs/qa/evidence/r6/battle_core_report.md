# R6 — Núcleo backend de batallas (N3 2.5D, batallones de 200, generales, retirada, navegación, bloqueo)

**Rama/trabajo:** `battle-core` (subagente de `lead`) · **Baseline:** `main` en `e4e0e84` (tag `gk2f-r5`) · **Fecha:** 2026-12-29
**Ámbito:** §1–§7 y §11 (núcleo backend) de `docs/gdd/prompt_DSH_GK2F_R6_batallas_v3.md`. Sin commits ni tags. `C:\Proyectos\TSB` no se tocó (solo lectura). No se usó REA.

## 1. Archivos

| Archivo | Cambio |
|---|---|
| `autoload/military_system.gd` | Núcleo táctico N3 R6 reescrito (campo 2.5D, 200 miembros, generales/heridas/calidad, retirada/persecución, navegación A*, bloqueo frontal/melee/rout) + gancho de victoria N1 y generales en N1/N2 + recuperación trimestral. Se conservan las funciones públicas y privadas que usaban R3/R4/R5 y la UI (`_try_tactical_move`, `_tile_at`, `_tile_def`, `_create_tactical_battle`, `_tactical_tile_defense`, etc.). |
| `autoload/game_state.gd` | `_normalize_tactical_battle()`: la normalización de carga descartaba todo lo que no fuera la malla 4×3 legacy; ahora persiste el estado R6 completo (x,y,members,events,nav,generales,grid) y completa defaults para saves v5 antiguos. Sin cambios en `family.json` (no hizo falta: las heridas viven como campos opcionales del personaje). |
| `content/tsb/data/military.json` | `battle.n3` con `mode/version/members_per_unit/movement/combat/retreat/general/nav`; `battle.victory_trigger`; `tactical_grid` recolocada (villa→(3,2)); `villa` y `bosque` ahora `passable=false`; nota de malla actualizada. |
| `content/tsb/schema/military.schema.json` | Propiedades nuevas de `battle.victory_trigger` y `battle.n3` (solo inserciones; `additionalProperties:false` sigue siendo estricto). |
| `tests/r6/r6_battle_core_test.gd` | Harness R6 determinista (278 aserciones), semillas fijas. |
| `docs/qa/evidence/r6/battle_core_test.log` | Salida completa del harness R6 (`PASS=278 FAIL=0`, `R6_BATTLE_CORE_OK`). |
| `docs/qa/evidence/r6/battle_core_metrics.json` | Métricas del harness (distancias, daños, tiempos, eventos, resultados). |
| `docs/qa/evidence/r6/regression_core_r1.log` … `r5.log` | Regresión R1–R5 (logs finales). |

**No se tocó:** `ui/**`, `ui/screens/battle_screen.gd`, `ui/r6_battle_*.gd`, `content/tsb/art/**`, `content/tsb/art/manifest.json`, `content/tsb/text/es.json`, `tests/run_r6_tests.gd`, `content/tsb/art/audio/**`, retratos, ni `C:\Proyectos\TSB`. **No se modificó ninguna aserción de R1–R5.**

## 2. Contrato para la UI (estado y API)

### `battle["units"][i]` (mismos índices; `col`/`row` 4×3 siguen existiendo)
- **Posición continua normalizada:** `x` (0 = borde atacante/izquierda, 1 = borde defensor/derecha), `y` (0 = arriba, 1 = abajo). `col = clamp(floor(x·4),0,3)`, `row = clamp(floor(y·3),0,2)`, `tile` = tile de esa celda. `battle["grid"]` = matriz `[row][col]` de nombres; `battle["tiles"]` = 12 dicts legacy (el **layout cambió**: `villa` está en (3,2) y es obstáculo; la UI debe pintar desde `battle["tiles"]`).
- **Movimiento:** `prev_x`, `prev_y` (origen del último movimiento), `move_duration` (s), `move_track` = `[[t,x,y],…]` muestreado cada 0.05 s (aceleración/frenado reales), `move_path` (waypoints A*), `vx`,`vy` (normalizado/s), `speed_max`,`accel`,`decel` (celdas/s y celdas/s²), `facing` = `"E"|"W"`, `dir_x` = +1/−1, `move_reached`, `move_blocked_front`, `move_blocked_by`, `move_blocked_obstacle`.
- **Vida:** `members` (0..200), `members_max` = 200, `hp`,`hp_max` (espejo legacy). Al morir: `alive=false`, `state="dead"`, `anim="death"`.
- **Animación/estado:** `state` ∈ `idle|march|attack|impact|dead|retreating|blocked|routed|retreated`; `anim` ∈ `idle|march|attack|impact|death`; `anim_seq` (sube con cada ataque/impacto/muerte).
- **Golpes:** `last_hit` = `{}` o `{round, phase, t, kind:"melee"|"ranged"|"pursuit", dir:"front"|"flank"|"rear", damage (hp), members_before, members_after, members_lost, hp_before, hp_after, morale_before, morale_after, attacker, attacker_side}`; `hit_count`; `members_lost_total`.
- **Moral/retirada:** `morale`, `holding`, `moved`, `acted`, `routed`, `retreating`, `retreated`, `retreat_failed`, `retreat_progress` (0..1), `retreat_penalty_applied`.
- **Datos:** `unit_id`, `unit_name`, `unit_type` (`infantry|ranged|cavalry|light_cavalry|artillery|special`), `side`, `army_id`, `attack`, `defense`, `training`, `range_cells` (1.45 melee / 2.0 ranged).

### Campos de `battle` (además de los legacy)
`version=6`, `mode="tactical_2_5d"`, `grid`, `field`, `nav` (`cols=12,rows=9,scale=3,blocked` = 108 enteros 0/1), `rules` (copia de `get_tactical_rules()`), `events` (acumulados), `phase_events` (de la fase actual), `event_seq`, `phase_seq`, `phase`, `retreat_exit = {"attacker":0.0,"defender":1.0}`, `attacker_start_members`/`defender_start_members`, `generals` (por ejército), `side_generals` (general principal por bando, el usado para la ventaja), `quality`.

### Eventos (`battle["events"]`, `get_battle_events(since_seq := 0)`)
Cada evento: `{seq, phase, round, t, type, …}`; `t` = segundos desde el inicio de la fase. Tipos: `deploy`, `move` (`from,to,duration,track,reason:"advance"|"move"|"retreat"|"chase"|"attack",blocked,blocked_by`), `blocked` (`unit,by,reason:"front"`), `hold`, `volley` (`attacker,target,from,to,travel`), `melee` (`attacker,target,from,to,duration`), `hit` (`attacker,target,kind,dir,damage,members_before,members_after,members_lost,hp_before,hp_after,morale_before,morale_after,x,y,attacker_side,quality_bonus,roll`), `death` (`unit,x,y,duration`), `rout`, `retreat_start`, `retreat_escape`, `retreat_failed` (`reason:"caught"|"chased"`), `general_wounded`, `round`, `battle_end`; en N1/N2 el informe añade `victory`. La persecución por la espalda emite **solo** `hit` (`kind:"pursuit"`, `dir:"rear"`); la UI ya lo trata como melee sin evento `melee` previo.

### Funciones públicas
- Se conservan: `get_battle()`, `get_last_battle()`, `acknowledge_battle()`, `has_active_battle()`, `tactical_command(unit_index, command, target_index=-1)` (`advance|hold|retreat|attack`), `tactical_end_turn()`, `tactical_auto_resolve()`.
- Nuevas: `tactical_move_to(unit_index, x, y, actor := "attacker")` (movimiento libre 8 direcciones; `actor` opcional para QA/IA), `get_battle_events(since_seq := 0)`, `get_tactical_rules()` (claves cortas: `melee_reach=1.45`, `ranged_reach=2.0`, `contact_gap=0.62`, `block_range=1.15`, `block_half_width=0.75`, `catch_range=0.75`, `pursuit_range=1.75`, `accel=4.0`, `decel=5.0`, `tick=0.05`, `speed_cells_s`, `move_budget_cells`, `members_per_unit`, `rout_morale=30`, `retreat_*`, `victory_trigger_types`), `get_battle_general(side)`, `get_general_status(faction_id, character_id := "")`, `get_battalion_member_positions(unit_index)` (hasta 200 offsets `{dx,dy,x,y}` normalizados, se compactan con las bajas; no se persiste), `get_victory_event()`, `acknowledge_victory_event()`.
- `tactical_command` / `tactical_move_to` / `tactical_end_turn` devuelven `events` = eventos de la fase, además de `ok/reason/finished/winner/result`.
- `advance` = 1 paso de celda legacy (BFS 4-vecino) pero **en continuo** (track, aceleración, bloqueo/contacto); para libre usar `tactical_move_to` (presupuesto por tipo por turno).
- `retreat_failed`: al fallar una retirada se pone `retreat_failed=true` y se limpian `retreating/routed` (ya no huye: sigue combatiendo). La nota de UI que lea `retreating` + `retreat_failed` debe usar el evento `retreat_failed` o el flag directamente.

## 3. Campo 2.5D y movimiento (§1)

- **Espacio físico:** coordenadas de celda `X = x·cols` (0..4), `Y = y·rows` (0..3). Las distancias/velocidades se miden en "celdas" (1 celda = 1/4 de campo en X o 1/3 en Y). Márgenes de campo 0.04 celdas.
- **Velocidades (`speed_cells_s`):** caballería 2.4, caballería ligera 2.7, infantería 1.7, arqueros 1.3, artillería 0.7, especial 1.2. **Aceleración 4.0**, **desaceleración 5.0** celdas/s², tick 0.05 s (máx. 240 ticks).
- **Presupuesto de movimiento libre (`move_budget_cells`):** caballería 2.6, ligera 2.8, infantería 1.8, arqueros 1.4, artillería 0.8, especial 1.2 celdas/turno.
- **Integración cinemática:** cada tick `v += accel·dt` hasta `v_max`, y al acercarse al waypoint `v_obj = min(v_max, sqrt(2·decel·(dist−0.015)))`; si `v > v_obj`: `v = clamp(v − decel·dt, v_obj, v_obj + decel·dt)` (frena siguiendo la curva de frenado ideal, sin "clavar" el último tramo). Después `paso = min(v·dt, dist)`, se aplica colisión y se registra `[t,x,y]`. Nunca hay salto: cada paso ≤ `v_max·dt` (el harness lo comprueba: caballería 0.104 celdas/paso máx.).
- **Rumbo:** 8 direcciones vía A*; `facing` mira al enemigo vivo más cercano (< 2.2 celdas) o al sentido del movimiento.
- **Cohesión/separación:** cada tick se ejecuta un pase de separación suave por pares: si `|ΔX| < 0.6` y `|ΔY| < 0.6` celdas, ambos batallones se empujan 50/50 a lo largo del eje de menor solape (si la posición resultante está libre); en el despliegue se aplican 4 iteraciones para separar duplicados que comparten celda. Cuerpos enemigos: no se puede entrar a menos de `body_sep_cells = 0.5` (empuje radial). `get_battalion_member_positions()` da la formación interna (20 columnas × hasta 10 filas, espaciado 0.04×0.07 celdas, ±0.75 celdas de radio) que se compacta con las bajas.

## 4. Navegación y obstáculos (§5)

- **Subrejilla de navegación:** 12×9 (`nav_scale=3`), A* en 8 direcciones con coste 1 / 1.414, **sin cortar esquinas** (diagonal solo si las dos ortogonales están libres); el objetivo dentro de un obstáculo se ajusta a la celda libre más cercana (barrido determinista) y el camino se recalcula en cada `tactical_move_to` (nuevo `move_path`).
- **Obstáculos (22 subceldas bloqueadas):**
  - `rio` (1,1): 9 subceldas. **Únicos cruces:** `puente` (1,0) y `puente_villa` (1,2), 9 subceldas libres cada uno.
  - `villa` (3,2): 9 subceldas (obstáculo real).
  - `muro`: en cada tile `villa_calle` (3,0) y (3,1), subcelda local (1,0) → nav (10,0) y (10,3).
  - `vegetacion`: en `pastizal_arbustos` (0,1), subceldas locales (0,0) y (2,2) → nav (0,3) y (2,5).
  - `bosque` y `montana` son tipos `passable=false` del set de 12 (no usados en la malla).
- **Colisión y deslizamiento:** la posición es libre si las 9 muestras (centro + 8 alrededor, radio 0.30 subceldas) no pisan subceldas bloqueadas; si el movimiento completo choca se intenta solo-X y luego solo-Y (deslizamiento en un eje), y si tampoco, se queda. El bloqueo frontal enemigo actúa antes (ver §7). El harness comprueba: 0 muestras en río en 57 muestras de cruce, paso por puente, rodeo de villa (objetivo dentro de (3,2) → acaba en (2,2) sin pisar la villa), rodeo de muro (ruta por subcolumna 9 u 11 en vez de la recta que cruzaría (10,3)), ajuste de objetivo en el río a un puente y recálculo al cambiar de objetivo.
- **Compatibilidad R3/R5:** la malla sigue siendo 4×3, `cols=4`, `rows=3`, 12 tiles, columna 0 = atacantes y columna 3 = defensores; `_try_tactical_move` sigue siendo el BFS 4-vecino legacy (lo llaman R5 y `_advance_step_target`). Para que `villa` fuese obstáculo sin romper R3/R5 se recolocó la malla: `villa` en (3,2) (fila 2 de la columna 3 ya no es spawn) y columna 2 + (3,0)/(3,1) abiertas. `advance` usa `_advance_step_target`: BFS por terreno pasable (los enemigos no bloquean el plan, pero no se pisa su celda), por lo que los defensores R3 siguen avanzando de col 3 a col 2 y las rutas R5 siguen existiendo.

## 5. Batallones de 200 y combate (§2, §4, §6)

- **Salud del batallón = miembros:** `members_max = 200`; al crear, `members = round(hp/hp_max·200)` (200 con hp lleno). `hp` es espejo legacy: tras cada impacto `hp = 0` si `members=0`, si no `max(1, round(members·hp_max/200))`.
- **Daño (hp) de un ataque:** `base = attack_atacante · (3.0 + 2.0·hp_ratio) · roll`, `roll ∈ [0.85, 1.15]` con el RNG persistido del jugador (`TurnEngine.rng_float()`); `hp_ratio = hp_atacante/hp_max_atacante`.
  - `def_factor = 1 + defense_objetivo·0.05 + defense_tile·0.15 + hold_bonus` (hold 0.20 si el objetivo está en `holding` y el ataque es melee frontal o a distancia; **no** aplica en flanco/retaguardia).
  - `mult`: melee 1.0; a distancia 0.9; persecución 1.5 (y `def_factor = 1 + defense·0.05·0.5`, sin hold).
  - `daño_hp = max(1, round(base / def_factor · (1 + quality_bonus_atacante) · mult))`.
- **Bajas de miembros en el impacto:** `members_lost = min(members, max(1, round(daño_hp · 200 / hp_max)))`; `members = clamp(members − members_lost, 0, 200)`. `0` ⇒ `hp=0`, `alive=false`, `state="dead"`, `anim="death"`, evento `death`; nunca <0 ni >200. `last_hit`, `hit_count`, `members_lost_total` y evento `hit` (`members_after`) permiten a la UI actualizar el número y disparar VFX/SFX en el mismo instante.
- **Moral:** `drop = round(25 · members_lost/200 · 2.0)`; extra +5 por persecución/retaguardia, +3 por flanco; `morale = max(10, morale − drop − extra)`.
- **Rout:** si `morale ≤ 30` tras un impacto y no estaba ya huyendo → `routed=true`, `retreating=true`, evento `rout`; se resuelve como huida forzada (ver §6). En melee el atacante cierra hasta `contact_gap = 0.62` celdas, de modo que un batallón roto en contacto es alcanzado (`catch=0.75`) y la retirada falla: sigue combatiendo.
- **Alcances:** melee `1.45` celdas (incluye adyacencia en la malla y diagonales de celda); a distancia `2.0` celdas solo para `ranged`/`artillery` (ballesteros, arqueros, arcabuces, bombarda). `attack` fuera de alcance → `not_in_range`. A distancia emite `volley` (from/to/travel 0.6 s) y `hit` (`kind:"ranged"`) en `t+0.6`; el tirador no se mueve.

### Bloqueo frontal exacto
- `forward_dir` = +1 atacante / −1 defensor. Un enemigo bloquea si `fwd = (X_enemigo − X_unidad)·forward_dir ∈ [−0.05, 1.15]` celdas **y** `|Y_enemigo − Y_unidad| ≤ 0.75` celdas. Se elige el más cercano.
- `advance` con bloqueo → `{ok:false, reason:"blocked", blocker:idx}`, evento `blocked` (`reason:"front"`), `state="blocked"`, **no consume la acción**.
- `tactical_move_to`: si el movimiento propuesto cruza el plano de contacto `X = X_bloqueador − forward_dir·0.62` estando dentro de la banda lateral, la X se limita a ese plano (si ya estaba en contacto, no avanza en X) y **sí puede deslizar en Y o retroceder**; el evento `move` sale con `blocked=true` y se añade `blocked`. Si el objetivo está en Y fuera de la banda (`|ΔY| > 0.75`), ya no hay bloqueo: es el **flanqueo** (el harness mueve en Y > 0.75, comprueba `_front_blocker == -1` y que `advance` posterior pasa junto al enemigo y llega a (3,0)).
- Cuerpos enemigos: separación mínima `0.5` celdas (no se atraviesa al rival). Las salidas del bloqueo son, pues: flanquear en Y, retroceder/`move_to` lateral, o melee (siempre que el enemigo esté dentro de 1.45).

## 6. Generales: mando, calidad, heridas y recuperación (§3)

- **Asignación (uno por ejército):** si `state.diplomacy.commanders[army_id]` existe y el personaje sigue vivo → ese personaje (`source="commander"`); si no → el gobernante de la facción (`source="ruler"`); guarnición → gobernante. Se aplica a cada ejército participante (atacantes y defensores) y queda en `battle["generals"]` (lista por bando) y `battle["side_generals"]` (general principal de cada bando, el usado en la ventaja). `get_battle_general(side)` devuelve el principal. **No se auto-asigna** comandante en `diplomacy.commanders` para no alterar el modelo R4.
- **Atributos (deterministas):** `command` = Mando del personaje; `vigor`/`vigor_max` del personaje; `strength = clamp(round(50 + (command−50)·0.5 + (vigor−70)·0.25), 20, 95)`; `intelligence = clamp(round(50 + (command−50)·0.5), 20, 95)`.
- **Heridas acumuladas:** `wounds ∈ 0..3`; multiplicador `μ = 1 − 0.05·wounds` (tope −15 %). Efectivos: `command_eff = command·μ`, `strength_eff = strength·μ`, `intelligence_eff = intelligence·μ`. **Ojo:** como `strength` depende del vigor actual, bajar el vigor por una herida también reduce la fuerza derivada.
- **Índice de calidad:** `rating = 0.5·command_eff + 0.25·strength_eff + 0.25·intelligence_eff` (0..100).
- **Ventaja por calidad (N3):** `quality_bonus(lado) = clamp((rating_lado − rating_rival)/100 · 1.25, −0.20, +0.20)`; multiplica el daño: `× (1 + quality_bonus)` (por tanto también la bajada de moral, que escala con el daño). Simétrico: +x para uno, −x para el otro. Config: `quality_scale=1.25`, `quality_cap=0.20`.
  - Ejemplo del harness (mismos dados/órdenes): Godofredo (84/74, rating 75.75) vs Guillermo (76/70, rating 69.5) → `+0.078125`; Mateo (60/60, rating 57.0) → `−0.15625`; daño 18 vs 14 (×1.28). Con gobernantes por defecto: Francia 68.5 vs Inglaterra 79.5 → ∓0.1375. Tope: Godofredo vs Hugo (58/64) → +0.20 / −0.20.
  - Auto-resolución idéntica (3 milicias vs 3, semilla 7200) con general fuerte vs débil: margen de bajas (defensoras − atacantes) **+184 vs −82**; el bando con mejor general sufre ≤ bajas y causa ≥ bajas.
- **Heridas en batalla (fin de batalla, solo el bando perdedor):**
  - `loss_fraction = (hp_inicial − hp_restante) / hp_inicial` del bando perdedor (hp legacy).
  - `chance = 0.35 + 0.25·[loss_fraction ≥ 0.50] + 0.15·[routed_out]` (routed_out = el bando se quedó sin unidades `alive` y no retiradas).
  - `guaranteed = loss_fraction ≥ 0.60`; se hiere si `guaranteed` o `roll < chance`, con `wounds < 3`.
  - **N3:** `roll = RNG persistido del jugador` (`_roll(true, 0, 1)`), reproducible en save/load. **N1/N2:** regla pura sin RNG (`roll = 1.0`): solo la condición garantizada (≥ 60 % de bajas) hiere; así no se altera el contrato de RNG de R3 (2 tiradas por ronda en N1; la IA no consume RNG).
  - Aplicar herida: `wounds += 1` (máx. 3), `vigor = max(1, vigor − 8)`, `wounded = true`, `convalescing = true`; el ganador nunca resulta herido.
  - El informe incluye `wounds` (lista aplicada), `general_rolls` (loss_fraction, roll, chance, guaranteed, routed_out, wounded, wounds_after, vigor_after), `generals`, `side_generals`, `quality` y evento `general_wounded`. `battle["quality"]` conserva el rating usado en la batalla; tras herir se añade `rating_after`.
- **Efecto de las heridas en habilidades:** `_army_commander_command` usa el Mando efectivo (`round(command·(1−0.05·wounds))`): 88→84 con 1 herida, 84→71 con 3 (84·0.85=71.4). Eso reduce el poder N1/N2 vía `_commander_factor_for_group` (en el fixture: 8.50 con 1 herida frente a 8.60 sano) y la estimación de ataque. En la siguiente batalla N3 el general ya sale con `wounds`, `command_effective`, `strength_effective`, `intelligence_effective` y `rating` recalculados (Eduardo III herido: 83.6 / 75.05 frente a 88.0 / 79.5).
- **Recuperación (`military.on_turn_begin()`, cada trimestre, sin RNG):** si `wounds > 0` o `convalescing`: `vigor = min(vigor_max, vigor + 1)`; `wound_heal_progress += 1`; al llegar a **2** trimestres se cura 1 herida (`wounds −= 1`, progreso 0). Cuando `wounds = 0` y `vigor ≥ vigor_max`, `convalescing = false`. Ej.: 84/86 → herido 76 → Q1 77 (1 herida) → Q2 78 (0 heridas, sigue convalesciendo) → +8 trimestres hasta 86 y cierra. Con 3 heridas se curan de una en una (6 trimestres) mientras el vigor sube 1/trimestre hasta `vigor_max`.
- **Observable por API/UI:** `state.dynasty.factions[fid].ruler` (o el comandante en `children/relatives/courtiers/spouse`) expone `wounds`, `wounded`, `convalescing`, `wound_heal_progress` y el `vigor` reducido; `get_general_status(faction_id, character_id := "")` devuelve `{wounds, wounded, status:"wounded"|"healthy", vigor, vigor_max, command}`; el estado de batalla/informe trae `status`, `wounded`, `wounds`. El texto «Herido» es responsabilidad de la UI (no se tocó `es.json`).

## 7. Retirada de batalla (§4)

- **Bordes de salida:** atacante → `x → 0`; defensor → `x → 1` (`battle["retreat_exit"]`). Se considera salida cuando la distancia al borde propio ≤ `exit_margin_cells = 0.12` celdas; el punto de huida objetivo es `x = 0.05/cols` (atacante) o `1 − 0.05/cols` (defensor), con la misma `y`.
- **Orden (`tactical_command(u,"retreat")` o IA):** `retreating=true`; penalización de moral **−10** una sola vez por unidad/batalla (`retreat_penalty_applied`); evento `retreat_start`; se resuelve de inmediato un **primer segmento de huida** con presupuesto `order_budget_cells = 1.0` celdas (A* hasta el punto de salida, en continuo, con `move` reason `retreat`). **No es instantánea:** desde el centro del campo hacen falta varios segmentos/fases; el harness verifica que tras la orden la unidad sigue en el campo (`retreating=true`, `retreated=false`, track y duración >0) y que la salida ocurre en la fase de retirada del turno enemigo.
- **Fase de retirada (fin de cada ronda, `tactical_end_turn`):** todas las unidades `retreating`/`routed` de ambos bandos dan otro segmento con presupuesto `phase_budget_cells = 1.6` celdas (instantánea de la lista al inicio de la fase; los routers nuevos se resolverán en la siguiente).
- **Captura / retirada fallida:** al inicio de cada segmento, si hay un enemigo vivo a **≤ `catch_range_cells = 0.75`** celdas → la retirada falla: `retreat_failed=true`, `retreating=false`, `routed=false`, `retreat_progress` se conserva, evento `retreat_failed` `reason:"caught"`, la unidad no se mueve y **sigue combatiendo** (puede actuar en la siguiente ronda). No consume más moral que la penalización inicial.
- **Persecución por la espalda:** antes de cada segmento de huida, cada enemigo vivo a **≤ `pursuit_range_cells = 1.75`** celdas realiza un ataque de persecución: `kind:"pursuit"`, `dir:"rear"`, daño ×1.5, defensa del fugitivo ×0.5 (sin hold), moral extra −5, evento `hit` (`kind:"pursuit"`, `dir:"rear"`, `members_lost`); el atacante no gasta su acción. Si el fugitivo muere, `alive=false`/`death`.
- **Persecución física:** tras la huida, si el fugitivo no ha salido y sigue vivo, los perseguidores que estaban en rango (≤ `pursuit_range + pursuit_move = 2.3`) avanzan hasta `pursuit_move_cells = 0.55` celdas hacia él (mismo movimiento continuo, `move` reason `chase`); si al terminar quedan a ≤ `catch_range` (0.75) → retirada fallida `reason:"chased"`.
- **Escape:** al llegar al borde → `retreated=true`, `retreating=false`, `retreat_progress=1`, `state="retreated"`, evento `retreat_escape`; la unidad **sobrevive** (`alive=true`, miembros conservados) y se conserva en el ejército (no es baja). La batalla termina cuando un bando no tiene unidades `alive` y `retreated==false`.
- **Consecuencias:** moral −10 por ordenar retirada y −5 por cada impacto de persecución; el perdedor con ≥1 unidad escapada recibe **−2 de prestigio** (`battle.n3.retreat.prestige_penalty`), registrado en `report["retreat"]["prestige_loss"]`; se suma al −10/−15 de la derrota/victoria que ya aplicaba `_apply_conquest_and_prestige` (en el fixture: Francia 80 → 68 = −10 derrota −2 retirada). `report["retreat"]` detalla por bando `started, escaped, failed, fleeing, routed, escaped_units`, `loser`, `loser_escaped`, `prestige_loss`, `morale_penalty_per_order=10`, `pursuit_morale_penalty=5`.
- **IA:** en su fase, una unidad con `hp/hp_max ≤ retreat_hp_ratio = 0.25` (derrota clara) o rota ordena retirada (puede fallar si está alcanzada); los atacantes en `tactical_auto_resolve` usan la misma lógica. Si la retirada tiene éxito, el bando que huye pierde la batalla y la unidad escapa con sus miembros.

## 8. N1: disparador de victoria (§7)

- En todo informe (N1/N2/N3) se añaden `player_involved`, `player_won`, `result` (`"victory"`/`"defeat"` desde el jugador; `""` si no participa) y `victory_trigger`.
- `victory_trigger = true` solo si el tipo está en `battle.victory_trigger.types = ["N1"]`, el jugador participa y gana. El informe incluye `victory_event = {kind:"victory", battle_type:"N1", winner, faction}` y un evento `"victory"` en `report["events"]`.
- Persistencia/consumo: `_record_battle` guarda `state.military.victory_event = {seq, kind:"victory", battle_id, battle_type, winner, faction, region_id, year, quarter, turn}` e incrementa `victory_seq`. API: `get_victory_event()` (copia o `{}`), `acknowledge_victory_event()` (lo consume), `get_last_battle()["victory_trigger"]`/`["result"]`, y `state.military.last_battle`. `acknowledge_battle()` sigue limpiando solo `last_battle`.
- N3 y N2 no disparan `victory_trigger` (en N3 ganado por el jugador: `result="victory"`, `player_won=true`, `victory_trigger=false`). Derrota N1: `result="defeat"`, `victory_trigger=false`, sin `victory_event` ni evento `victory`.
- La trompeta/SFX y su integración son de la UI/audio; el núcleo expone el disparador y su test lo verifica (victoria, empate de eventos y limpieza; y caso de derrota).

## 9. Persistencia (save/load a mitad de batalla)

- `game_state._normalize_tactical_battle()` conserva al cargar: `x,y,prev,members,members_max,state,anim,anim_seq,last_hit,hit_count,members_lost_total,move_track,move_duration,move_path,vx,vy,speed*,facing,dir_x,range_cells,retreat*`, `events`, `phase_events`, `event_seq`, `phase_seq`, `nav` (108 enteros), `grid`, `tiles`, `generals`, `side_generals`, `quality`, `rules`, `field`, `retreat_exit`, contadores y `log`. Los números enteros guardados como float por JSON se normalizan (`_normalize_value`).
- `SAVE_VERSION` sigue siendo **5** (R4 lo exige); los saves v5 antiguos sin campos R6 reciben defaults: `x,y` desde `col,row`, `members` desde `hp/hp_max`, `unit_type` etc.
- El harness R6 guarda a mitad de batalla, auto-resuelve, carga y compara estado, hash canónico, RNG y resultado (ganador/bajas/rondas/hash final idénticos). R3/R4 también hacen roundtrip N3 y pasan.

## 10. Parámetros finales (`military.json → battle.n3`)

| Bloque | Valores |
|---|---|
| base | `cols=4, rows=3, tiles=12, max_rounds=12, damage_base=3.0, damage_hp_scale=2.0, defense_scale=0.05, terrain_defense_scale=0.15, hold_bonus=0.2, roll_min=0.85, roll_max=1.15, retreat_hp_ratio=0.25, members_per_unit=200, mode="tactical_2_5d", version=6` |
| `field` | `cols=4, rows=3, nav_scale=3` |
| `movement` | `tick=0.05, accel=4.0, decel=5.0, max_ticks=240, separation_cells=0.6, body_sep_cells=0.5`; velocidades y presupuestos en §3 |
| `combat` | `melee_reach_cells=1.45, ranged_reach_cells=2.0, contact_gap_cells=0.62, block_range_cells=1.15, block_half_width_cells=0.75, ranged_types=[ranged,artillery], ranged_damage_mult=0.9, rear_damage_mult=1.5, pursuit_defense_mult=0.5, morale_damage_mult=2.0, rout_morale=30, engagement_cells=2.0` |
| `retreat` | `catch_range_cells=0.75, pursuit_range_cells=1.75, pursuit_move_cells=0.55, order_budget_cells=1.0, phase_budget_cells=1.6, exit_margin_cells=0.12, morale_penalty=10, pursuit_morale_penalty=5, prestige_penalty=2` |
| `general` | `wounds_max=3, wound_stat_penalty_per_wound=0.05, wound_vigor_loss=8, vigor_recover_per_quarter=1, wound_heal_quarters=2, quality_scale=1.25, quality_cap=0.2, weights={command:0.5,strength:0.25,intelligence:0.25}, strength_base=50, strength_command_weight=0.5, strength_vigor_weight=0.25, strength_min/max=20/95, intelligence_base=50, intelligence_command_weight=0.5, intelligence_min/max=20/95, wound_chance_base=0.35, wound_chance_loss_bonus=0.25, wound_chance_rout_bonus=0.15, wound_loss_threshold=0.5, wound_guaranteed_loss_fraction=0.6` |
| `nav` | `blocked_tiles=[rio,villa,bosque,montana]`; `sub_obstacles=[{villa_calle,[[1,0]],muro},{pastizal_arbustos,[[0,0],[2,2]],vegetacion}]` |
| `battle.victory_trigger` | `types=["N1"], event="victory"` |

## 11. Resultados

| Suite | Resultado | Log |
|---|---|---|
| **R6 núcleo batallas** (`tests/r6/r6_battle_core_test.gd`) | **PASS=278 FAIL=0**, ~1.1 s (`elapsed_ms=1084`), `R6_BATTLE_CORE_OK` | `docs/qa/evidence/r6/battle_core_test.log` |
| R1 (`tests/run_tests.gd`) | PASS=194 FAIL=0, `R1_HARNESS_OK` | `regression_core_r1.log` |
| R2 (`tests/run_r2_tests.gd`) | PASS=308 FAIL=0, `R2_HARNESS_OK` | `regression_core_r2.log` |
| R3 (`tests/run_r3_tests.gd`) | PASS=412 FAIL=0, `R3_HARNESS_OK` | `regression_core_r3.log` |
| R4 (`tests/run_r4_tests.gd`) | PASS=553 FAIL=0, `R4_HARNESS_OK` | `regression_core_r4.log` |
| R5 (`tests/run_r5_tests.gd`) | PASS=191 FAIL=0, `R5_HARNESS_OK` | `regression_core_r5.log` |

Cobertura del harness R6 (grupos): C1 config/esquema/estado 2.5D; C2 velocidades, avance continuo (aceleración/frenado, sin teleport), 8 direcciones, presupuesto, cohesión/separación; C3 200 miembros, impacto, hp espejo, moral, `last_hit`, eventos, 0 = muerte, topes; C4 generales (asignación, fórmula, tope ±20 %, efecto en daño y resultado, heridas, −5 %/herida, recuperación, observabilidad); C5 retirada exitosa multi-fase, persecución con bajas por la espalda, retirada fallida que sigue combatiendo, retirada de la IA; C6 navegación (río solo por puente, ajuste al puente, rodeo de villa y muro, recálculo); C7 bloqueo frontal, `move_to` al contacto, flanqueo en Y, melee, ranged/volley, rout y fallo de huida en contacto; C8 victoria/derrota N1; C9 save/load; C10 determinismo (mismos eventos serializados, bajas y rondas).

**Determinismo:** todas las pruebas usan semillas fijas; no hay fuentes de azar nuevas salvo la tirada de herida N3 con el RNG persistido del jugador. El orden de iteración es por índices/arrays (sin depender del orden de diccionarios).

## 12. Decisiones, compatibilidad y avisos

1. **Calidad de general en N1/N2:** no se añadió el multiplicador de calidad R6 a `_units_power` para no alterar la calibración/AI de R3–R5; N1/N2 conservan la fórmula de poder existente (factor de Mando) y **sí** acusan las heridas vía Mando efectivo. La ventaja de calidad ±20 % se aplica al daño táctico N3 (y por arrastre a la moral). Si se desea también en N1/N2, es un cambio de una línea en `_resolve_field_battle`/`_units_power`, pero desplazaría resultados y la calibración R5.
2. **Heridas en N1/N2 sin RNG:** para respetar R3-166 (N1 consume exactamente 2 tiradas/ronda) y R3-271 (la IA militar no consume RNG), las heridas N1/N2 usan solo la regla determinista (bajas ≥ 60 %). N3 usa RNG persistido + regla.
3. **Malla recolocada:** `villa` pasó a (3,2) y `villa_calle` ocupa (3,0)/(3,1); `villa`/`bosque` son `passable=false`. Es la única forma de tener obstáculos reales sin romper los spawns/rutas que exigen R3 y R5 (que no comprueban posiciones de villa/bosque, solo (1,0),(1,1),(1,2), dimensiones y pasabilidad de puentes/río). Documentado en `tactical_grid_note` y aquí.
4. **`advance` vs `tactical_move_to`:** `advance` conserva el contrato de "1 paso de celda" que esperan R3/R4/R5 (pero animado en continuo y con bloqueo/contacto); el movimiento libre de la UI es `tactical_move_to` con presupuesto por tipo. `tactical_command` sigue aceptando solo unidades atacantes (jugador); `tactical_move_to` tiene un 4.º parámetro opcional `actor` para QA/IA.
5. **`game_state.gd`:** fue imprescindible tocarlo (dentro del ámbito permitido para salud/estado) porque la normalización de carga descartaba x,y,members,events,nav,generales,etc. de `military.battle`; sin ello cualquier save a mitad de batalla R6 perdía el estado y divergía (detectado por R3/R4 roundtrip). `family.json` no se modificó.
6. **`retreat_failed`:** limpia `retreating` (la unidad ya no huye). La nota actual de `battle_screen.gd` (`_retreat_note_text`) solo muestra el aviso de fallo si `retreating` sigue true; para mostrarlo, la UI debe leer `retreat_failed` directamente o el evento `retreat_failed`. Se avisó a `battle-ui`.
7. **Eventos de persecución:** solo `hit` (`kind:"pursuit"`, `dir:"rear"`) — sin `melee` previo (la UI ya emite el SFX de melee en ese caso).
8. **Tiempos:** `t` de los eventos es relativo a la fase; en `tactical_end_turn` las acciones de la IA y la fase de retirada se escalonan con `t` creciente. `move_track` incluye una muestra final de ajuste al waypoint (paso residual pequeño) para que se lea la desaceleración real.
9. **Sin tocar:** `es.json` (textos de estado «Herido» los pone la UI; no se exponen códigos de error nuevos al jugador: `blocked`/`not_in_range`/`unit_cannot_act` ya existían), arte, manifest, audio, retratos, `tests/run_r6_tests.gd`, archivos UI.
