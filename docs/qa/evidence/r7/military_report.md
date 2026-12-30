# R7 §5–§7 — Ejércitos iniciales, reclutamiento 4/provincia/trimestre, entrenamiento y armería

**Fase:** R7 · **Rama base:** `main` @ `e467e68` (tag `gk2f-r6`) · **Repo:** `C:\Proyectos\gk2f` · **Fecha:** 2026-12-30
**Ámbito:** `docs/gdd/prompt_DSH_GK2F_R7_mejoras_v1.md` §5, §6 y §7.
**Estado:** implementado y verificado. Sin commit ni tag (lo hará el lead). No se tocó `C:\Proyectos\TSB`, ni REA, ni `es.json`, ni escenarios 1402/1453.

---

## 1. Resumen ejecutivo

| Ítem R7 | Resultado | Evidencia principal |
|---|---|---|
| §5 Ejército inicial en la capital + batallones de 200 con soldados actuales | **Hecho**: `army_home_france` en `region_ile_de_france` con 3 batallones (2 milicia de lanza + 1 ballesteros) = **600/600 soldados**; UI `tipo · N/200 · moral · estado` | `military_ejercitos_iniciales.png`, `military_test.log` (C2), `military_metrics.json` |
| §6 Reclutamiento 4/provincia/trimestre; 5.º rechazado; reset por trimestre; menús con sprites y conteos | **Hecho**: 4 por provincia y trimestre de juego; 5.º → `recruit_limit` con mensaje claro y sin gasto; reset en `on_turn_begin`; sprites 17/17 y conteo real por tipo (ejércitos + guarniciones) | `military_reclutar_antes.png`, `military_reclutar_4.png`, `military_reclutar_limite.png`, `military_test.log` (C3/C4), `military_ui_smoke.log` |
| §7 Entrenamiento + armería/flechas | **Hecho**: `train_unit` (40 oro + 1 PG → +8 entrenamiento, +6 moral, 1 uso/batallón/trimestre; bonus de poder/daño +0,4 %/punto, máx. +20 %); `buy_ammo` (+20 flechas/25 oro, máx. 100); arqueros sin flechas ×0,5 en N1/N2/N3; consumo 5/volea N3 y 20/batalla N1/N2 (jugador) | `military_entrenar.png`, `military_armeria_sin_flechas.png`, `military_armeria.png`, `military_test.log` (C5–C9), `military_metrics.json` |
| Persistencia v6 | **Hecho**: `training`, `ammo`, `ammo_max`, `recruit_counts`, `initial_armies_seeded` sobreviven roundtrip v6; saves anteriores normalizan con defaults sin resembrar | `military_test.log` (C9/C10) |
| Regresiones | **Verde**: R1 194, R2 308, R3 418, R4 553, R5 191, R6 289, R7 military 261; UI R4 508/0/31, UI R5 240/0/7, UI R7 113/0/8, R6 retratos 121/0 y 161/0/14, R6 batalla UI 92/0/11 | `military_regression_*.log`, `military_ui_smoke.log` |

---

## 2. §5 — Ejércitos iniciales y conteo real de soldados

### 2.1 Semilla de partida

- **Composición (Francia, jugador):** `["militia_spearman", "militia_spearman", "crossbowmen"]` → 2 batallones de infantería + 1 de arqueros, **3 batallones = 600 soldados**, en la **capital de `factions.json`**: `region_ile_de_france` (Isla de Francia).
- **Id:** `army_home_france` (prefijo configurable `initial.army_id_prefix = "army_home_"`). **No consume `army_counter`**, de modo que las órdenes normales siguen produciendo `army_1`, `army_2`… (compatibilidad R3–R6).
- **Coste:** 0 oro, 0 PG (constructor de mundo `seed_initial_armies()`; no pasa por `recruit()` ni por `issue_order`). Mantenimiento normal de ejército: 10 oro/ejército + 2 oro/unidad = **16 oro/trimestre** (se refleja en el boletín; ver §7 de cambios de tests).
- **Ciclo de vida:** `GameState.new_campaign_game()` marca `military["initial_armies_seeded"] = false` y llama a `Military.seed_initial_armies()`; si `Military` aún no existe, `on_turn_begin()` lo reintenta una sola vez. `seed_initial_armies()` es idempotente (`already_seeded`) y **nunca se ejecuta al cargar saves** (`initial_armies_seeded` ausente en saves v6 o anteriores se normaliza a `true`).
- **Config:** `military.json → initial`:
  - `enabled: true`
  - `factions.france: [militia_spearman, militia_spearman, crossbowmen]`
  - `default_units: [militia_spearman, crossbowmen]` (para facciones si se activa `ai_factions`)
  - `ai_factions: false` · `ai_only: false`
- **Por qué `ai_factions=false` y `ai_only=false` (desviación documentada, configurable):**
  - Se probó sembrar **1 ejército en la capital de cada facción IA** (`ai_factions=true`). Rompía fixtures legítimas de R3–R6: el Papado en Aviñón (N2 con números exactos de asedio), Inglaterra en Sur de Inglaterra (N3/eliminación), y la simulación de 100 años R5 (la IA tendría ejércitos desde el turno 0). El código soporta `ai_factions=true` si se recalibran esas pruebas; **por defecto solo el jugador recibe ejército inicial**, que es lo que exige el dictamen (§5 habla de «la región principal del reino» del jugador). El resto de facciones IA siguen reclutando/formando con su IA R5 como antes.
  - `ai_only` (modo de calibración/simulación R5, 400 trimestres) **no siembra** ejércitos iniciales salvo `initial.ai_only=true`, para no invalidar las bandas calibradas. La partida normal sí. El ejército inicial del jugador no afecta a R5 `ai_only`: R5 ejecuta con el mismo escenario base.
- **Doc de campaña:** en `new_campaign_game()` directo (sin `engine.begin_turn`) también se siembra (test C2).

### 2.2 Contabilidad de soldados

- Fuente única de miembros por batallón: `battle.n3.members_per_unit = 200`.
- `get_unit_members(uv)` = `round(hp / hp_max × 200)` (0 si `hp ≤ 0`; mínimo 1 si vivo). Un batallón recién creado (hp = hp_max) es **200/200**; tras bajas `hp 67/100 → 134/200`.
- `get_army_soldiers(army)` = `{cur, max}` sumando miembros; `max = nº de batallones × 200` (3 batallones → **600/600**).
- `get_army_men(army)` se conserva como suma legacy de `hp` (R3 lo usa en sus asserts: 2 milicias = 200). **No se usa en la UI nueva.** Diferencia documentada: para el ejército inicial `get_army_men = 290` (100+100+90 de hp) mientras que los soldados reales son 600. Los boletines/informes de batalla legacy siguen usando `_units_hp` (hp) y `members` (N3), sin cambios.
- `get_battalion_counts(faction_id)` = conteo real por tipo `{unit_id: {armies, garrisons, total}}` (ejércitos + guarniciones); `get_battalion_total(faction_id)`.

### 2.3 UI de Ejércitos (`ui/screens/army_screen.gd`)

- Cabecera de ejército: `army_home_france · Isla de Francia · 3 batallones · 600/600 soldados · poder 15.65` (nodo `ArmyLine_<id>`; antes `unidades · hombres` con hp).
- Cada batallón: sprite del pack + línea **`tipo · N_actual/200 · moral · estado`** (p. ej. `Milicia de lanza · 200/200 · moral 70 · listo`; estados: `listo`, `movido`, `sin flechas`, `baja`) + sublínea `Entrenamiento N (base B) · bonus poder/daño +X % · flechas A/M` (arqueros/artillería) + botones **Entrenar** y **Flechas +20**.
- **TUS FUERZAS**: resumen con sprite + `×N` por tipo (conteo real ejércitos + guarniciones) y `N batallones · M soldados` (nodos `ForceSummaryLabel`, `ForceChip_<uid>`, `ForceCount_<uid>`).
- Guarniciones: sprites + `×N` por tipo + botón Formar; el listado de la derecha y el retrato del comandante (R6) se conservan (`ArmyCommanderRow_*`, `ArmyCommanderPortrait_*`, `ArmyCommanderLabel_*`).
- Textos nuevos: etiquetas internas en `army_screen.gd` (no se editó `es.json`). Se conservan los textos existentes de `es.json` para ayuda/formar/disolver/comandante.

---

## 3. §6 — Reclutamiento: 4 por provincia y trimestre + menús visuales

### 3.1 Regla y estado

- `recruitment.max_per_region_per_quarter = 4`; `recruitment.max_per_order = 4` (un lote puede pedir los 4).
- Contador persistente: `military["recruit_counts"]` = `{ "<faction>|<region>": {"turn": <turn_index>, "count": N} }`.
  - `get_recruit_used(faction, region)`, `get_recruit_remaining(faction, region)`, `get_recruit_limit()`; si el `turn` almacenado no es el actual, cuenta 0.
  - **Reset:** `on_turn_begin()` pone `recruit_counts = {}` al comenzar cada trimestre de juego (`end_turn` avanza año/trimestre y llama a `begin_turn`).
  - **Multi-lote:** cada lote consume 1 PG y hasta 4 batallones; id de orden `military_recruit:<region>:<n>` (secuencial por lote). Se pueden hacer 2+2 o 3+1 dentro del mismo trimestre; el total no puede pasar de 4.
  - **5.º batallón / lote que excede plazas:** `recruit_limit` (sin gastar PG ni oro, sin marcar orden, sin añadir nada); el resultado incluye `used`, `limit`, `remaining`. Mensaje interno en `error_text("recruit_limit")`: «Límite de reclutamiento alcanzado: 4 batallones por provincia y trimestre. El contador se reinicia al cambiar de trimestre.» (no se tocó `es.json`; el fallback de `error_text` cubre el código nuevo).
  - `qty` fuera de 1..4 → `invalid_quantity`; tope de guarnición por región sigue en 6; `requires_own_region` sin cambios; 1 PG por lote.
- **Migración de saves anteriores a R7:** si no hay `recruit_counts` pero `used_orders` contiene órdenes `military_recruit:…`, `_ensure_military_state()` reconstruye el contador del trimestre: formato antiguo `military_recruit:<region>` cuenta como 3 batallones (el antiguo `max_per_order` era 3; tope seguro) y el formato nuevo `…:<region>:<n>` cuenta al menos `n`. Así un save v6 a mitad de trimestre no permite superar el tope.
- **IA:** la IA no usa `recruit()` sino su propio cupo R5 (`ai.recruit_max_per_quarter=2`, `recruit_max_war=4`, `recruit_max_rich=6`; tope de guarnición 6). Se añadió `ai.recruit_max_per_region_per_quarter = 6` (opcional, = sin restricción adicional) y `_register_recruit` también registra los reclutamientos IA. **Se probó 4 para la IA:** movía la simulación de 100 años (mamluks quedaba sin guerra en los primeros 25 años; hash y métricas distintas), por lo que se dejó 6 por defecto y **el tope 4/provincia/trimestre es del jugador**. Documentado en `military.json → ai.note`; si el usuario quisiera el mismo tope para la IA habría que recalibrar R5 y cambiar ese valor a 4.

### 3.2 Menús visuales (`recruit_screen.gd` y `army_screen.gd`)

- `recruit_screen.gd`:
  - Cada fila de unidad muestra **sprite aprobado del pack** (`res://content/tsb/art/units/<id>/<id>_idle_1.png`; fallback `_march_1.png`; si falta, recuadro con inicial — sin generar arte), nombre/categoría/factor/coste, stats con **`Miembros 200/200`** (sustituye «Salud 100/100» en la unidad) y una línea de conteo: **`Tienes N batallones de este tipo (A en ejércitos · G en guarniciones) · puedes reclutar R más en esta provincia/trimestre`** (`RecruitUnitCount_<uid>`).
  - Ficha de la unidad seleccionada con sprite grande, stats, conteo por tipo, nota de flechas para arqueros/artillería.
  - Línea de región: `Región · terreno · guarnición G/6 · reclutados U/4 este trimestre (quedan R)`.
  - Línea de coste: `Coste: X oro + 1 PG · guarnición G/6 · plazas U/4 (quedan R)`; el botón se deshabilita con `Límite alcanzado este trimestre (4/4)` (o `Solo quedan N plazas…` si la cantidad elegida excede lo restante); spinner 1..4.
  - Guarnición de la región con sprite + `tipo · N/200 · moral`.
  - Subtítulo/ayuda internos actualizados a 4/provincia/trimestre y 1 PG por lote (etiquetas R7 internas; `es.json` intacto).
- `army_screen.gd`: resumen TUS FUERZAS con sprites y chips `×N`, sprites por batallón y por guarnición (ver §2.3).
- Sprites: los **17 tipos** tienen `<id>_idle_1.png` (test C4 verifica las 17 rutas y que `get_unit_texture` carga milicia y arqueros largos en Godot). No se generó arte nuevo.
- `attack_screen.gd` / `battle_screen.gd`: las líneas de tropa pasan de `hp/hp_max` a **soldados `members/200` · moral**; en batalla N3 el botón de objetivo usa `members/members_max · moral` y el roster `N/200 · moral · flechas A/M` para proyectiles (el contador sobre el campo ya era de miembros R6). `battle_screen` no se tocó en lógica.

---

## 4. §7 — Entrenamiento y armería

### 4.1 Entrenamiento (`Military.train_unit(faction_id, army_id, unit_index)`)

| Parámetro | Valor (`military.json → training`) |
|---|---|
| Coste | **40 oro + 1 PG** por batallón y sesión |
| Ganancia | **+8 entrenamiento** (sobre la base del tipo, tope 100) y **+6 moral** (tope 100) |
| Uso | **1 vez por batallón y trimestre** (`used_orders["military_train:<army>:<idx>"]`); 2.º intento → `already_trained` |
| Tope | Con entrenamiento 100 → `training_max` (no gasta); el botón de UI se deshabilita |
| Gating | `insufficient_gold`, `insufficient_pg`, `invalid_army`, `invalid_unit`, `invalid_faction`, `battle_active` |

**Fórmula (documentada en `training.formula`):**

```
training_bonus = clamp((training_actual − training_base_tipo) × 0.004, 0, 0.20)
unit_power (N1/N2 y estimación) *= (1 + training_bonus)
daño N3 (*) *= (1 + training_bonus)
```

- `training_base_tipo` = campo `training` de `units.json` (milicia 50, ballesteros 62, arqueros largos 65…). En la base el bonus es 0 → **las fórmulas R3–R6 no cambian** (todos los asserts exactos de poder R3/R4 y de daño R6 siguen verdes).
- La moral sube +6 y ya entra en el factor existente `0.5 + morale×0.005`. Por eso una sesión completa en milicia (50→58, 70→76) da `1.032 × (0.88/0.85) = 1.0684` → **+6,8 % de poder** (medido en test: poder de ejército 15.65→15.91; poder del batallón 3.40→3.6326); aislado el entrenamiento (misma moral) es **+3,2 %**.
- En N3 el daño se multiplica por el mismo factor: con ballesteros (base 62) entrenado a 90 → +11,2 % teórico; medido con RNG fijado: daño 24→27 (ratio 1,125 por redondeo entero; tolerancia ±0,035 en test).
- Solo se entrenan batallones **en ejércitos** (no guarniciones); `train_unit` no toca `hp`/soldados.
- UI: botón `TrainUnit_<army>_<idx>` «Entrenar · 40 oro + 1 PG»; sublínea `Entrenamiento 58 (base 50) · bonus poder/daño +3.2 %`; feedback con antes/después y coste.

### 4.2 Armería / flechas (`Military.buy_ammo(faction_id, army_id, unit_index, packs=1)`)

| Parámetro | Valor (`military.json → armory`) |
|---|---|
| Munición por batallón | `default_ammo = 40`, `max_ammo = 100` |
| Tipos que usan munición | `ammo_types = ["ranged", "artillery"]` (ballesteros, arqueros largos, arcabuceros, bombarda) |
| Compra | **+20 flechas por 25 oro** (0 PG), por batallón; `packs` múltiple; tope 100 |
| Rechazos | `not_ranged` (melee/caballería), `ammo_full` (100/100), `insufficient_gold`, `invalid_unit`, `invalid_army`, `invalid_quantity`, `battle_active`; sin gasto al rechazar |
| Consumo N3 | **5 flechas por volea** (`arrows_per_volley_n3`), solo ataques a distancia; el melee de arqueros no consume |
| Consumo N1/N2 | **20 flechas por batalla** para batallones del jugador (`arrows_per_battle_n1_n2`), aplicado tras calcular el poder de la ronda inicial |
| Penalización sin flechas | **`no_ammo_penalty = 0.5`**: poder N1/N2 y estimación ×0,5; daño N3 ×0,5 (pueden seguir disparando) |

- **N3:** en `_tactical_attack`, si el atacante es `ranged/artillery` y `ammo <= 0` → `mult × 0,5` (evento `hit` con `no_ammo=true`); si tiene flechas, consume 5 y el evento registra `ammo_before/ammo_after`. El `ammo` viaja en la unidad de batalla (`_make_battle_unit`), y los supervivientes lo conservan al cerrar la batalla (`_finish_tactical`).
- **N1/N2:** `_unit_power` multiplica ×0,5 si el batallón es de proyectiles y su ammo es 0 (comprobado también en `get_attack_estimate`). En `_resolve_field_battle` la ronda inicial usa el ammo de entrada; después, si el bando es el **jugador** (partida normal), cada batallón de proyectiles consume 20 flechas; en rondas siguientes con 0 su poder cae ×0,5. Los supervivientes conservan el ammo restante (`_apply_field_outcome`).
- **IA y `ai_only` (documentado):** la IA **no consume flechas en N1/N2** (cupo abstracto; no gestiona armería). Se probó que la IA consumiera y repusiera flechas: la simulación de 100 años R5 cambiaba de trayectoria (aunque seguía en verde); con la IA sin consumo N1/N2, R5 reproduce **exactamente** la trayectoria base (wars 59, peaces 485, alliances 200, tributes 131, vassalages 11, owner_changes 286, mismas eliminaciones; ver §6). En N3 el consumo de 5/volea aplica a todos los batallones (N3 es del jugador; un defensor IA podría quedar con menos flechas tras una táctica y no repone: límite conocido).
- **Persistencia:** `_new_unit_instance` crea `training` (base), `ammo` (40 si proyectil; 0 si no) y `ammo_max` (100 si proyectil; 0 si no). `_unit_copy`, writebacks N1/N2 y N3 y `_normalize_tactical_battle` preservan los campos. `_normalize_unit_list` (GameState) añade `training`, `ammo`, `ammo_max`; en saves anteriores al campo se guarda `-1` (training) / `-1` (ammo) y `Military` resuelve base del tipo / 40 por defecto → **no penaliza a arqueros de saves viejos**.

---

## 5. Persistencia (save v6)

- `SAVE_VERSION = 6` lo sube la agente de población/save (no se tocó `save_manager.gd`).
- Campos nuevos en `GameState.military`: `recruit_counts`, `initial_armies_seeded` (normalizados en `_ensure_military_state`).
- Campos nuevos por batallón: `training`, `ammo`, `ammo_max` (normalizados en `_normalize_unit_list`); en batalla táctica: `training_base`, `ammo`, `ammo_max`.
- Roundtrip probado (C9): hash canónico idéntico antes/después de guardar y cargar con ejército inicial, `army_1` formado, entrenamiento (58/76), flechas (60, 7) y contador 4/4; tras cargar, el 5.º sigue rechazado; tras cerrar trimestre el contador se reinicia.
- Normalización legacy (C10): save sin `initial_armies_seeded`/`recruit_counts`/`training`/`ammo` → no se añade ejército inicial, `training`/`ammo` = −1, base 50/40 aplicada, batallón dañado 50/100 → 100/200 soldados, orden antigua migrada a contador 3/4.

---

## 6. Archivos

### Nuevos / propios
- `tests/r7/r7_military_test.gd` — harness headless (261 asserts), `military_test.log`, `military_metrics.json`.
- `tests/r7/r7_military_ui_smoke.gd` + `.tscn` — UI smoke GUI (113 asserts, 8 capturas), `military_ui_smoke.log`, `military_capture_manifest.json`, `military_SHA256SUMS`, `military_*.png`.
- `docs/qa/evidence/r7/military_report.md` (este informe).
- `docs/qa/evidence/r7/military_regression_*.log` (R1–R6, R7, UI R4/R5, R6 retratos/batalla UI).

### Modificados (míos)
- `autoload/military_system.gd` — núcleo R7: `seed_initial_armies`, `get_members_per_unit/get_unit_members/get_army_soldiers/get_battalion_counts/get_battalion_total`, `get_recruit_limit/used/remaining`, `_register_recruit`, `train_unit`, `buy_ammo`, helpers de entrenamiento/munición, `get_unit_sprite_path/get_unit_texture`, cambios en `_unit_power`, `recruit`, `_new_unit_instance`, `_unit_copy`, `_resolve_field_battle`, `_apply_field_outcome`, `_tactical_attack`, `_finish_tactical`, `_make_battle_unit`, `on_turn_begin`, `error_text`, IA (`region_limit`).
- `autoload/game_state.gd` — normalización (`training/ammo/ammo_max`, `recruit_counts`, `initial_armies_seeded`, `training_base/ammo/ammo_max` tácticos), migración de `used_orders` antiguas, siembra en `new_campaign_game()`.
- `content/tsb/data/military.json` — `recruitment`, `initial`, `training`, `armory`, `power.formula`, `ai.recruit_max_per_region_per_quarter`, notas.
- `content/tsb/schema/military.schema.json` — propiedades nuevas (strict schema).
- `ui/screens/army_screen.gd`, `ui/screens/recruit_screen.gd` — R7 §5–§7 UI.
- `ui/screens/attack_screen.gd`, `ui/screens/battle_screen.gd` — textos de salud → soldados/200 (+ flechas en roster N3).
- Tests previos (solo expectativas justificadas, ver §7): `tests/run_r2_tests.gd`, `tests/run_r3_tests.gd`, `tests/run_r4_tests.gd`, `tests/ui_smoke_r4.gd`.

### No tocados (respetado)
`autoload/economy_system.gd`, `autoload/save_manager.gd`, `autoload/diplomacy_system.gd`, `autoload/ui_manager.gd`, `ui/screens/main_menu.gd`, `map_screen.gd`, `council_screen.gd`, `diplomacy_screen.gd`, `market_screen.gd`, `content/tsb/text/es.json`, `tests/run_r7_tests.gd`; sin pantallas nuevas en `ui_manager`; sin arte/audio nuevos; sin commit/tag.

---

## 7. Cambios de expectativas en tests previos (mínimos, sin relajar aserciones)

Causa raíz: el ejército inicial de Francia (3 batallones, 16 oro/trimestre de mantenimiento) entra en el poder diplomático y en el mantenimiento; el contador de reclutamiento pasa de 1 orden/región/trimestre a 4 batallones/provincia/trimestre.

| Archivo | Cambio | Motivo |
|---|---|---|
| `tests/run_r2_tests.gd` | `Salarios y mantenimiento: −134` → `−150`; `upkeep_gold == 134` → `150` | 134 economía + 16 mantenimiento del ejército inicial (1 ejército ×10 + 3 unidades ×2) |
| `tests/run_r3_tests.gd` | `_test_recruit`: 2.º lote en la misma región ya no es `order_used` sino OK (2+1+1=4); 5.º → `recruit_limit`; `qty > 4` → `invalid_quantity` (antes `>3`); PG/oro esperados ajustados (2.º y 4.º lote consumen/gastan); se añadieron 6 asserts R7 (4.º OK, contador 4/4, 5.º rechazado, sin gasto, etc.) → 412→418 | §6: 4 por provincia/trimestre |
| `tests/run_r3_tests.gd` | Conteos de ejércitos de Francia: `2→3` (inicial + army_1 + army_2), `1→2` (inicial + army_1); roundtrip `1→2`; rechazo de disolver `1→2` | §5: ejército inicial `army_home_france` |
| `tests/run_r4_tests.gd` | Boda Francia→Inglaterra 19→34; alianza Francia–Escocia 67→87; `get_power(Francia)` 8/9 → `round(poder_inicial + 8.20/8.50)`; v3→v4 ejércitos 1→2; `state.military["armies"][0]` → búsqueda por id `army_1` | Poder diplomático incluye el ejército inicial (16 vs 0 → +20 máx. en el término de potencia); índice 0 es ahora `army_home_france` |
| `tests/ui_smoke_r4.gd` | Matrimonio rechazo 19→34; matrimonio Escocia 66→81 (+caption); alianza Escocia 82→102 (relación 70 + poder inicial: 35+0,6×70+20+5); ejércitos 1→2; vasallaje 85→68 (ratio 6,9→2,29; poder Castilla 55 vs Francia 24) + caption; tesoro boletín 7624→7608 | Igual que arriba (capturas `r4_*` regeneradas; los PNG de `docs/qa/evidence/r4/` reflejan los nuevos valores) |
| `tests/run_r5_tests.gd`, `tests/ui_smoke_r5.gd`, `tests/run_r6_tests.gd` | **Sin cambios** | R5 `ai_only` sin ejército inicial ni consumo de flechas IA; R6 intacto |

No se relajó ninguna aserción: se sustituyeron valores esperados por los valores deterministas correctos y se añadieron comprobaciones R7.

---

## 8. Pruebas y resultados (árbol final)

Comandos (wrapper `C:\Proyectos\gk2f_r3_evidence\run_godot.py`, cwd `C:\Proyectos\gk2f`):

```
python ...\run_godot.py --mode headless --log docs\qa\evidence\r7\military_regression_r3.log --timeout 560 --arg=--script --arg=res://tests/run_r3_tests.gd
python ...\run_godot.py --mode gui --log docs\qa\evidence\r7\military_regression_ui_smoke_r4.log --timeout 560 '--arg=res://tests/ui_smoke_r4.tscn'
python ...\run_godot.py --mode gui --log docs\qa\evidence\r7\military_ui_smoke.log --timeout 420 '--arg=res://tests/r7/r7_military_ui_smoke.tscn'
```

| Suite | Resultado | Log |
|---|---|---|
| R1 harness (`run_tests.gd`) | **194 / 0** `R1_HARNESS_OK` | `military_regression_r1.log` |
| R2 harness (`run_r2_tests.gd`) | **308 / 0** `R2_HARNESS_OK` | `military_regression_r2.log` |
| R3 harness (`run_r3_tests.gd`) | **418 / 0** `R3_HARNESS_OK` (412 + 6 asserts R7) | `military_regression_r3.log` |
| R4 harness (`run_r4_tests.gd`) | **553 / 0** `R4_HARNESS_OK` | `military_regression_r4.log` |
| R5 harness (`run_r5_tests.gd`) | **191 / 0** `R5_HARNESS_OK` | `military_regression_r5.log` |
| R6 harness (`run_r6_tests.gd`) | **289 / 0** `R6_BATTLE_CORE_OK` | `military_regression_r6.log` |
| **R7 military headless** (`tests/r7/r7_military_test.gd`) | **261 / 0** `R7_MILITARY_OK` | `military_regression_r7_military.log` (= `military_test.log`) |
| **R7 military UI smoke GUI** (`tests/r7/r7_military_ui_smoke.tscn`) | **113 / 0 / 8 capturas** `GK2F_R7_MILITARY_UI_SMOKE_OK` | `military_ui_smoke.log` |
| R4 UI smoke GUI | **508 / 0 / 31** `GK2F_R4_UI_SMOKE_OK` | `military_regression_ui_smoke_r4.log` |
| R5 UI smoke GUI | **240 / 0 / 7** `GK2F_R5_UI_SMOKE_OK` | `military_regression_ui_smoke_r5.log` |
| R6 retratos headless | **121 / 0** `R6_PORTRAITS_OK` | `military_regression_r6_portraits_headless.log` |
| R6 retratos UI smoke GUI | **161 / 0 / 14** `GK2F_R6_PORTRAITS_UI_SMOKE_OK` | `military_regression_r6_portraits_ui.log` |
| R6 batalla UI (GUI) | **92 / 0 / 11** `GK2F_R6_BATTLE_UI_OK` | `military_regression_r6_battle_ui.log` |

**R5 `ai_only` 100 años (misma trayectoria que la base):**

| Métrica | Base (`gk2f-r6`, sin R7) | Final R7 |
|---|---|---|
| wars / peaces / alliances / tributes / vassalages | 59 / 485 / 200 / 131 / 11 | **59 / 485 / 200 / 131 / 11** |
| owner_changes | 286 | **286** |
| eliminadas | Hungary 1381 Q1 (turn 176), Byzantium 1382 Q4 (turn 183) | **Hungary 1381 Q1 (turn 176), Byzantium 1382 Q4 (turn 183)** |
| hash canónico | `7c0c27f2f5f6…` | `ba211a088eda…` (difiere solo por los campos nuevos `training/ammo/ammo_max` en las unidades, `recruit_counts`, `initial_armies_seeded`; la trayectoria es idéntica) |

La siembra de ejércitos iniciales se omite en `ai_only` y la IA no consume flechas en N1/N2, por lo que R5 mantiene sus bandas y su trayectoria. Dos ejecuciones con la misma semilla dan el mismo hash (`R5-012` y siguientes, ver log).

**Robustez del R7 headless (grupos):** C1 config/schema · C2 ejército inicial y conteo 200 · C3 límite 4 y reset · C4 conteos/sprites · C5 entrenamiento (poder, moral, topes, gating) · C6 penalización ×0,5 y armería · C7 consumo N1 · C8 N3 (consumo 5, ×0,5, entrenamiento +daño) · C9 roundtrip v6 · C10 normalización legacy/migración de contador · C11 textos de error.

**Métricas clave (`military_metrics.json`):**
- Ejército inicial: `army_home_france`, `region_ile_de_france`, `["militia_spearman","militia_spearman","crossbowmen"]`, soldados 600/600.
- Entrenamiento (milicia en ciudad): poder batallón 3.40 → 3.63264 (ratio 1.06842); ejército 15.65 → 15.91; bonus aislado de entrenamiento 1.032; bonus máximo 0.20.
- Flechas: `_unit_power` ballesteros 7.48 → 3.74 con 0 flechas (ratio 0.5); poder de ejército 15.65 → 11.55; estimación N1 9.22 → 4.61; N3 con RNG fijado: daño 24 → 27 con entrenamiento 90 (base 62), 24 → 12 sin flechas.
- N1: 40 → 20 flechas tras una batalla; sin flechas se queda en 0.
- Roundtrip: hash `66a5d61442a9dc4d…`, training 58/90, moral 76, ammo 60/7, contador 4/4.

**Capturas R7 (`military_*.png`, 1920×1080, manifest + SHA256 en `military_capture_manifest.json` / `military_SHA256SUMS`):**
1. `military_ejercitos_iniciales.png` — army_home_france en la capital, 3 batallones de 200 (600/600), sprites, TUS FUERZAS, botones Entrenar/Flechas.
2. `military_entrenar.png` — milicia entrenada: 50→58, moral 70→76, bonus +3.2 %, tesoro 7960, botón deshabilitado.
3. `military_armeria_sin_flechas.png` — ballesteros «sin flechas», flechas 0/100 (×0,5), poder 11.81.
4. `military_armeria.png` — compra 0→20/100 por 25 oro; vuelve a «listo».
5. `military_reclutar_antes.png` — 17 filas con sprites, conteos por tipo, «puedes reclutar 4 más», coste ×4.
6. `military_reclutar_4.png` — 4 reclutados (4/4), feedback, guarnición con 4 batallones 200/200, conteo total 6 (2+4), botón «Límite alcanzado (4/4)».
7. `military_reclutar_limite.png` — límite alcanzado y rechazo API `recruit_limit` sin gasto.
8. `military_ejercitos_con_reclutas.png` — TUS FUERZAS 7 batallones · 1400 soldados, chip Milicia ×6, guarnición con sprites.

---

## 9. Límites y notas

1. **Ejércitos iniciales de la IA:** no se siembran por defecto (`initial.ai_factions=false`); el código está listo (`ai_factions=true`, `default_units`), pero rompe fixtures R3–R6 (Papado en Aviñón, Inglaterra en Sur de Inglaterra, R5 100 años) y exigiría recalibrarlas. El requisito §5 del jugador (≥1 ejército en la región principal) sí se cumple. Documentado en `military.json → initial.note`.
2. **`ai_only`:** no siembra ejércitos iniciales (`initial.ai_only=false`) para conservar las bandas R5. No es una partida de usuario; es el modo de calibración/QA.
3. **Tope de 4 para la IA:** la IA conserva su cupo calibrado R5 (2/4/6 global; tope 6 por región configurable). Probado con 4: rompía la simulación de 100 años; por eso el tope 4/provincia/trimestre es del jugador. Si se quisiera simetría total, habría que recalibrar R5 y poner `ai.recruit_max_per_region_per_quarter = 4`.
4. **Flechas de la IA:** la IA no gestiona armería ni consume flechas en N1/N2 (cupo abstracto); el jugador sí (N1/N2/N3). En N3 el consumo aplica a todos los batallones; un defensor IA podría quedar con menos flechas tras una táctica (no repone automáticamente). No afecta a R5 (N3 no se usa en `ai_only`).
5. **N1/N2:** el consumo es un 20 fijo por batallón y batalla (abstracción), no por ronda/volea; la penalización ×0,5 se aplica si el batallón entra a 0 o se queda a 0 tras el consumo (rondas siguientes). N3 sí es por volea (5).
6. **Artillería:** `bombarda` usa el mismo stock `ammo` («flechas/munición») que arqueros; no hay stock separado de armas blancas ni de armaduras.
7. **`training`:** se aplica por batallón en ejércitos (no en guarniciones). No baja el coste de mantenimiento ni cambia el reclutamiento. El bonus se mide sobre la base del tipo (`units.json`), por lo que unidades de distinto tipo no son comparables directamente en «nivel de entrenamiento» (sí en el bonus porcentual).
8. **UI R3 antigua (`tests/ui_smoke_r3.gd`):** no forma parte de la lista de regresión R7 (el lead pidió R1–R6 harness + UI smoke R4/R5). Contiene expectativas superadas por diseño (0 ejércitos al inicio, 1 orden/región/trimestre → `order_used`, «salud 100/100», textos de ejército viejos) y no se actualizó; su guía está en el histórico R3. Las suites R4/R5/R6/R7 y los harness R1–R7 están en verde.
9. **Evidencias R4:** al re-ejecutar `ui_smoke_r4` se regeneraron las capturas/manifiesto/SHA de `docs/qa/evidence/r4/`; reflejan los nuevos valores (matrimonio 34/81, alianza 102, vasallaje 68, tesoro 7608) y el ejército inicial en la pantalla de Ejércitos.
10. **Sin cambios en `es.json`:** etiquetas R7 nuevas internas en `army_screen.gd`/`recruit_screen.gd`; los códigos de error nuevos (`recruit_limit`, `already_trained`, `training_max`, `ammo_full`, `not_ranged`) tienen texto interno en `Military.error_text` y fallback `invalid_argument` para desconocidos.
11. **Sin coste de generación:** no se generó arte ni audio nuevos; se reutilizaron los 17 sprites aprobados del pack (`content/tsb/art/units/<id>/…_idle_1.png`).

---

## 10. Archivos de evidencia en `docs/qa/evidence/r7/` (militares)

- `military_report.md` (este documento)
- `military_test.log`, `military_metrics.json` — R7 headless 261/0
- `military_ui_smoke.log`, `military_capture_manifest.json`, `military_SHA256SUMS`, `military_*.png` (8 capturas) — R7 UI smoke 113/0
- `military_regression_r1.log` … `military_regression_r6.log`, `military_regression_r7_military.log`
- `military_regression_ui_smoke_r4.log`, `military_regression_ui_smoke_r5.log`
- `military_regression_r6_portraits_headless.log`, `military_regression_r6_portraits_ui.log`, `military_regression_r6_battle_ui.log`
