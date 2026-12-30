# Evidencia — R7 §8: TSB v1 vs GK2F (índice de solo lectura)

**Fecha:** 2026-12-30 (America/Mexico_City; UTC ~02:05–02:15)
**Base GK2F analizada:** tag `gk2f-r6` = commit `e467e68` (`git rev-parse gk2f-r6` = `a81b63a962240729e79ce65281948bac241012b7`).
**Referencia TSB:** `C:\Proyectos\TSB\sovereigns-blood` (lectura únicamente; sin escrituras).
**Entregable principal:** `docs/qa/r7_tsb_vs_gk2f.md`.
**Naturaleza:** documento de diseño/QA; **sin material REA**; no se ejecutó REA ni se leyó `docs/rea/` ni el binario de GK2.

---

## 1. Invariantes comprobadas

| Comprobación | Resultado |
|---|---|
| Inventario TSB (`C:\Proyectos\TSB`, recursivo, incluye `.git` anidado) | **6.053 archivos / 2.571.107.754 bytes** |
| Baseline R6 (`docs/qa/evidence/r6/c10_tsb_integrity_r6.txt`) | 6.053 archivos / 2.571.107.754 bytes → **0 altas, 0 bajas, 0 cambios** |
| `.git` en raíz de TSB | **No existe** (no se creó) |
| `.git` anidado `sovereigns-blood/.git` | Existe (preexistente); no se tocó |
| Escrituras en `C:\Proyectos\TSB` | **Ninguna** (solo lectura) |
| REA | No ejecutado; `docs/rea/` solo listado (no leído); binario GK2 no abierto |
| Código/tests GK2F | No modificados por este encargo (solo `docs/qa/r7_tsb_vs_gk2f.md` y este archivo) |
| Commits/tags | Ninguno creado |

Comando de integridad (solo lectura):

```powershell
$files = Get-ChildItem -Path 'C:\Proyectos\TSB' -Recurse -Force -File -ErrorAction SilentlyContinue
"TSB files={0} bytes={1}" -f $files.Count, ($files | Measure-Object Length -Sum).Sum
# → TSB files=6053 bytes=2571107754
```

---

## 2. Snapshot del árbol de trabajo GK2F (contexto R7 en curso)

Obtenido con `git -C C:\Proyectos\gk2f status --short` y `git log --oneline -5` el 2026-12-30 ~02:05 UTC (hora local ~20:05). **No forma parte de la comparativa**; se registra para que el lector sepa que `gk2f-r6` no es el árbol actual.

- `HEAD` = `e467e68` (tag `gk2f-r6`).
- Modificados por otros agentes (R7 en curso): `autoload/economy_system.gd`, `autoload/save_manager.gd` (v6, `population_assignments`), `content/tsb/art/manifest.json`, `content/tsb/schema/art_manifest.schema.json`, `content/tsb/data/economy.json`, `content/tsb/schema/economy.schema.json`, `docs/qa/evidence/r5/ai_calibration.json`, `docs/qa/evidence/r6/battle_core_metrics.json`, `project.godot` (autoload `Music`), `tests/r5/r5_backend_test.gd`, `tests/run_r2_tests.gd`, `tests/run_r3_tests.gd`, `tests/run_r4_tests.gd`, `ui/screens/main_menu.gd`.
- Untracked: `autoload/music_manager.gd(.uid)`, `content/tsb/art/audio/music/`, `docs/gdd/prompt_DSH_GK2F_R7_mejoras_v1.md`, `docs/qa/evidence/r7/` (música, población, baselines militares), `tests/r7/`, `tests/r6/*.uid`, `tests/run_r6_tests.gd.uid`.
- Para afirmar "GK2F r6" se usó `git show gk2f-r6:<ruta>` en los archivos que estaban modificados: `autoload/save_manager.gd` (`SAVE_VERSION := 5`), `autoload/economy_system.gd`, `content/tsb/art/manifest.json` (sin bloque `music`; solo `video_intro`/`battle_audio`), `ui/screens/new_game.gd` (Francia/principiante), `content/tsb/data/units.json`.
- `git ls-tree -r --name-only gk2f-r6 -- content/tsb/art/audio` → solo `sfx/` (8 OGG + `.import`), **sin `music/`**.

---

## 3. Comandos de solo lectura usados (resumen)

Todos se ejecutaron desde PowerShell con `$env:PYTHONIOENCODING='utf-8'`; los scripts Python se escribieron en `$env:TEMP` (nunca en TSB). No se ejecutó Godot.

| Objetivo | Comando (esquema) |
|---|---|
| Listar estructura TSB / GK2F | `Get-ChildItem -Recurse -File <ruta> \| ForEach-Object { ... }`; `Get-ChildItem -Directory`; `Get-ChildItem -File autoload` |
| Tamaño TSB | ver §1 |
| Contar unidades/regiones/personajes/eventos TSB | `python` + `json.load(data/units.json, regions.json, characters.json, events_*.json)`; `collections.Counter` |
| Agregados de ejércitos TSB | `json.load(data/scenarios/scenario_*.json)`; suma de `count`; agrupar `(faction, region)` → ejércitos; comprobar capital |
| Regiones TSB 1337 | suma population = 13.830.000; base_wealth media 57,8; edificios por tipo |
| GK2F datos | `json.load(content/tsb/data/{campaigns,factions,regions,units,goods,economy,military,diplomacy,family,court_portraits,culture_zones}.json)`; `collections.Counter` |
| GK2F manifest | `json.load(content/tsb/art/manifest.json)`: `assets` (154), `transferred` (264), `transferred_summary`, `video_intro`, `battle_audio`, bloque `music` (solo WIP; r6 sin él) |
| GK2F r6 vs árbol | `git show gk2f-r6:<ruta> \| Select-String ...`; `git ls-tree -r --name-only gk2f-r6 -- <dir>`; `git status --short` |
| Búsquedas de código | `Select-String -Path <globs> -Pattern '...'` (GDScript); `git grep -n ... gk2f-r6 -- <rutas>` |
| Git | `git log --oneline -5`; `git rev-parse gk2f-r6`; `git diff --stat` |

Sin `pip install`, sin descargas, sin red, sin REA, sin MCP ohmygame.

---

## 4. Archivos TSB inspeccionados (rutas exactas + qué se leyó)

Raíz: `C:\Proyectos\TSB\sovereigns-blood\`

### 4.1 Documentación
- `README.md` — completo (29 líneas).
- `GDD_The_Sovereign's_Blood.md` — encabezados §1–§14; lectura de §4.5 (victoria/derrota), §5.1–§5.8 (turno, economía, dinastía, diplomacia, militar, legibilidad, IA, guerra/guardado), §6.3–§6.4 (N3 cartas, tabla de unidades/tecnología, reclutamiento con mercancías).
- `docs/MANUAL_DEL_JUGADOR.md` — completo (595 líneas).
- `docs/STATUS.md` — cabecera (60 líneas): Fase 5B cerrada, QA 10/10, GDD v1.9.3.
- `docs/decisions.md` — índice de encabezados D-001…D-059+ (no completo); referencias D-069…D-090 en GDD/código.
- `docs/audio_licenses.md` — solo existencia.
- `docs/rea/` — **solo listado** de 6 MD; contenido NO leído.
- `docs/qa/`, `docs/issues.md`, `docs/references/`, `data/sources.md` — no leídos (fuera de alcance).

### 4.2 Datos JSON (conteos y campos)
- `data/factions.json` — 23 facciones; `playable` = 8 en 1337; capitales; perfiles; `start_year`.
- `data/trade_goods.json` — 10 bienes (`base_price`, `produced_by`, `used_by`, `consumption`).
- `data/audio_tracks.json` — 6 contextos → OGG (`loop`, `volume_db`).
- `data/scenarios/scenario_1337.json`, `scenario_1402.json`, `scenario_1453.json` — facciones, tesoros, ejércitos (`unit`/`count`/`region`), `victory`, `events_script`; 1337: 14 facciones, 38 entradas, 23.100 hombres, 35 ejércitos agrupados por región; 1402: 21 facciones/30.850 hombres; 1453: 21 facciones/30.300 hombres; 13/14 capitales de 1337 con ejército (HRE sin ejército en Praga).
- `data/regions.json` — 47 regiones; `year_data` 1337/1402/1453; `adjacency` media 2,77; 5 terrenos; población 1337 = 13.830.000; edificios 1337 (market 42, castle 27, walls 24, shipyard 15, granary 15, workshops 11, cathedral 6, university 4, mine 3).
- `data/units.json` — 17 unidades; eras 1/2/3 (11/7/12 unidades por era); `cost.gold` 20–200, `cost.recruits` 40–250; 9 con `recruit_goods`; `requires` (bombarda, carro húsita: workshops); multiplicadores.
- `data/characters.json` — 175 personajes; roles: ruler 56, relative 40, heir 31, general 23, spouse 10, advisor 7, claimant 5, regent 3; 14 con retrato; 143 en facciones de 1337.
- `data/events_1337.json` (18), `events_1402.json` (10), `events_1453.json` (8) — triggers `year_reached`/`war`; efectos `casus_belli`, `relation_modifier`, `prestige_modifier`, `army_loss`, `gold_modifier`, `population_modifier`, `stability_modifier`, `peace`.
- `data/tutorial_script.json` — 9 pasos (ids: `mapa_y_region`, `trabajadores`, `familia_y_consorte`, `diplomacia`, `mercado_y_mercancia`, `ejercito`, `primera_batalla`, `terminar_turno`, `guardar_partida`).
- `data/schema/*` — no leídos (solo existencia).
- `assets/audio/music/manifest.json` — 6 pistas con SHA-256/duración/loop/licencia "Original TSB (CC0)".

### 4.3 Scripts GDScript
- `scripts/utils/game_constants.gd` — completo.
- `scripts/utils/tech.gd` — completo (eras I/II/III; 1350/1400; `available_from`).
- `scripts/autoload/economy_system.gd` — completo (trabajadores 200 hab., split 55/20/15/10, `allocate`, producción, apoyo, cosecha, revuelta, `build_building` sin llamador).
- `scripts/autoload/trade_system.gd` — partes: funciones 224–343 y 462–533 (producción, precios, expedición, proceso), lista de funciones.
- `scripts/autoload/military_system.gd` — partes: 45–344 (create/recruit/train/disband), 984–1027 (era/tags/disponibilidad), lista de funciones.
- `scripts/autoload/diplomacy_system.gd` — partes: 20–379 (acciones, alianza, pacto, matrimonio, tributo, aceptación) y lista de funciones.
- `scripts/autoload/dynasty_system.gd` — partes: 20–269 (matrimonio, peste, consorte), 648–690 vía grep (educación automática), lista de funciones.
- `scripts/autoload/game_state.gd` — partes: 712–836 (regiones/trabajadores, ejércitos iniciales, líder), save v1 vía grep.
- `scripts/autoload/turn_manager.gd` — grep (PG, victoria/derrota, `end_game`).
- `scripts/autoload/ai_manager.gd`, `scripts/ai/ai_brain.gd` — `ai_brain.gd` 14–213; `ai_manager.gd` lista de funciones.
- `scripts/autoload/battle_manager.gd` — grep (N1/N2/N3, retirada, muerte de líder 15 %).
- `scripts/battle/tactical_battle.gd`, `scripts/battle/close_combat.gd`, `scripts/battle/battle_sprites.gd` — grep (rondas, cartas, proyectiles).
- `scripts/autoload/audio_manager.gd` — grep (contextos, crossfade, volumen, `play_music`).
- `scripts/ui/map/region_panel.gd` — 1–55 y 160–309 (trabajadores ±25, edificios, ejércitos, reclutamiento).
- `scripts/ui/council/council_menu.gd` — completo (190 líneas).
- `scripts/ui/widgets/advisor_panel.gd` — completo (106 líneas).
- `scripts/ui/ui/court_overview.gd` — 1–80.
- `scripts/ui/main/scenario_select.gd` — grep (`ENABLED_SCENARIO_IDS`, dificultad, playable).
- `scripts/ui/main/options_menu.gd` — grep (música/SFX/mute/fullscreen/tinte/autoguardado).
- `scripts/ui/military/army_management.gd` — grep (sprite, conteos, Reclutar/Entrenar/Disolver).
- `scripts/ui/military/military_screen.gd` — grep (GESTIÓN GLOBAL, ATACAR).
- `scripts/ui/economy/economy_screen.gd`, `scripts/ui/economy/market_screen.gd` — grep (construcción/mercado/consejero).
- `scripts/ui/ui/victory_screen.gd` — grep (VICTORIA/DERROTA, motivo, stats).
- `scripts/autoload/audio_manager.gd` — `play_music` 438/495/500; llamadas en `game_state.gd` 126/572, `battle_manager.gd` 169/192, `turn_manager.gd` 174, `military_system.gd` 727/850.
- `scripts/autoload/game_state.gd` — save v1 (`SAVE_VERSION=1`, `SAVE_DIR="user://saves"`, `SAVE_SLOTS=["autosave","slot_1","slot_2","slot_3"]`).

### 4.4 Arte/audio (solo conteo)
- `assets/art/portraits`: 14 PNG; `assets/art/sprites`: 473 PNG (235 frames de producción en `units/` + 235 fuentes en `units/src/` + 3 proyectiles); `assets/art/battle`: 24 PNG; `assets/art/map`: 1 PNG.
- `assets/audio/music`: 6 OGG + `.import` + `manifest.json`; `assets/audio` 13 archivos (6 OGG + 6 `.import` + manifest).

### 4.5 No inspeccionado en TSB
`tests/*` (solo listado), `tools/*`, `data/sources.md`, `docs/issues.md`, `docs/qa/*`, `docs/rea/*`, `docs/references/*`, `scripts/ui/dev/*`, `scripts/ui/battle/*`, `scripts/ui/family/*`, `scripts/ui/diplomacy/*`, `scripts/ui/map/world_map.gd`, `scripts/ui/map/map_*.gd`, `scripts/ui/theme/*`, `scripts/ui/widgets/portrait_frame.gd` (solo referenciado), `scenes/*`, `project.godot` (TSB).

---

## 5. Archivos GK2F inspeccionados

Raíz: `C:\Proyectos\gk2f\`

### 5.1 Documentación y GDD
- `docs/gdd/prompt_DSH_GK2F_R7_mejoras_v1.md` — completo (134 líneas).
- `docs/qa/r2_report.md`, `r3_report.md`, `r4_report.md` — cabeceras/alcance/resumen (primeras ~22 líneas) y referencias.
- `docs/qa/r5_report.md` — completo (24 líneas).
- `docs/qa/r6_report.md` — completo (27 líneas).
- `docs/gdd/GDD_TSB2_Sobre_Motor_GK2F_v1.md` — completo (142 líneas).
- `docs/gdd/GDD_Motor_GK2_Fiel_v1.md` — grep de eventos/campañas/victoria/paridad.
- `docs/qa/evidence/r6/c10_tsb_integrity_r6.txt` — completo (baseline de integridad TSB).
- `docs/qa/evidence/r5/c10_tsb_integrity_r5.txt` — cabecera.

### 5.2 Datos (conteos con Python; r6 cuando había cambios en el árbol)
- `content/tsb/data/campaigns.json` — 3 campañas; solo `dos_coronas_1337` activa; 1402/1453 `enabled:false`, `frozen:true`.
- `content/tsb/data/factions.json` — 14 facciones; `france` única `playable:true`; tesoros 4.500–10.000 (suma 100.500); prestigio 55–92; mercaderes 1–5.
- `content/tsb/data/regions.json` — 47; 5 terrenos; población 1337 = 13.830.000; riqueza media 57,8; edificios iniciales (granary/market/workshops); claves de región (sin population en economía r6).
- `content/tsb/data/units.json` — 17; coste 45–225; `training` 50–86; sin era/`available_from`/requisitos.
- `content/tsb/data/goods.json` — 12 bienes.
- `content/tsb/data/economy.json` — 3 crafts; `default_craft_by_terrain`; 4 mejoras; mercado (PG 1); expedición (2 PG, 2 trimestres, 4 uds/mercader, riesgo); construcción en cola; 4 eventos aleatorios.
- `content/tsb/data/military.json` — `recruitment` (pg 1, `max_per_order` 3, `max_garrison_per_region` 6, `max_units_per_army` 8, `max_armies_per_faction` 4), `attack` (2 PG, 4 ejércitos), `battle` N1/N2/N3 (`members_per_unit` 200, `retreat`, `general`), `commanders` 14, `tactical_tiles` 12.
- `content/tsb/data/diplomacy.json` — alianza 1–5 años (defecto 3), tributo por años, vasallaje, soborno, paz forzosa 5, gobernador +10 %, comandante, apoyo, aceptación, casus belli; sin pacto comercial/espionaje.
- `content/tsb/data/family.json` — reglas (mayoría 16, matrimonio 16, fertilidad 0,16, mortalidad por edad, peste 5 %/año +8 %, vigor, 3 educaciones, regencia, sucesión D-068f, matrimonio 3 años); ~89 personas iniciales en 14 facciones.
- `content/tsb/data/court_portraits.json` — 140 pool (14×10), 28 reglas, fallback; `asset_kind: court_portrait`, `require_approved: true`.
- `content/tsb/data/culture_zones.json` — 6 zonas; recargo interzonal 0,2.
- `content/tsb/art/manifest.json` — `assets` 154 (140 court, 12 goods_icon, 1 advisor, 1 market_bg); `transferred` 264 (235 unit_sprite, 3 projectile, 12 battle_tile, 14 ruler_portrait; source_commit `b9edaf6`, tag `fase-5b`); `video_intro.approved = true`; `battle_audio.approved = false` (8); r6 **sin** bloque `music` (comprobado con `git show gk2f-r6:content/tsb/art/manifest.json`).
- `content/tsb/text/es.json` — 36 claves `advisor`; textos de acciones/educación/campaña; sección de ayuda.
- `content/tsb/art/audio` — r6: solo `sfx/` 8 OGG; WIP: `music/` 6 OGG (no en r6).

### 5.3 Autoload / UI / código
- `autoload/game_state.gd` — `new_game` 81–120 y `new_campaign_game` 122–158 (`military = {}`); `_ensure_military_state` 413–467; save/carga (`to_dict`/`from_dict`); `advisor_enabled`.
- `autoload/economy_system.gd` — r6: lista de funciones; `get_region_production` 356–402; `assign_craft` 562–590; `_produce_faction` 428–444; expedición y construcción por grep. WIP R7: se observó `population_assignments`/`normalize_population_assignments` en el árbol (no auditado).
- `autoload/military_system.gd` — lista de funciones; `recruit` 877–925; `spawn_army` 935–968; `form_army` 990–1043; N1/N2/N3 y heridas por lista de funciones y grep; ausencia de `train`/munición por grep.
- `autoload/diplomacy_system.gd` — `get_relation_status` 275–285; `get_treaties` 574–633; `evaluate_alliance` 1200–1222; `propose_alliance` 1358–1392; `_has_pending_offer`/`_create_offer` 2013–2038; `_prune_offers` 2043–2079; grep de alianza/ofertas.
- `autoload/family_system.gd` — lista de funciones; grep de educación/peste/consorte/fertilidad (sin consorte); reglas de `family.json`.
- `autoload/save_manager.gd` — r6 `SAVE_VERSION := 5` (`git show`); WIP v6.
- `autoload/turn_engine.gd` — grep de `start_new_game`/órdenes.
- `autoload/ui_manager.gd` — `create_advisor_panel` 407–425; `sync_advisor_portrait` 428–455; `ADVISOR_PORTRAIT_PATH`.
- `autoload/music_manager.gd` — **WIP R7**: solo cabecera/comentarios y `TRACKS` (no auditado; no existe en r6).
- `ui/screens/new_game.gd` — 15–84 y 113–126 (Francia, semilla, `start_new_game("france", seed, "principiante")`).
- `ui/screens/recruit_screen.gd` — grep (sin sprites; `qty` 1..3; stats de unidad).
- `ui/screens/army_screen.gd`, `ui/screens/attack_screen.gd` — grep (`hp/hp_max`).
- `ui/screens/diplomacy_screen.gd` — 240–264, 640–684, grep de alianza/años/ofertas.
- `ui/screens/save_load_screen.gd` — grep (3 ranuras + autosave).
- `ui/screens/main_menu.gd` — grep (Nueva partida/Cargar/Salir); `ui/screens/base_screen.gd` — grep (`advisor_panel`).
- `ui/screens/*.gd` — listado completo (22 pantallas).
- `project.godot` — autoloads: `State, Save, Engine, Economy, Military, Family, Diplomacy, UI, Music` (Music es WIP R7; r6 sin `Music`).

### 5.4 No inspeccionado en GK2F
`tests/*` (solo listado; `tests/r7/r7_music_test.gd` visto por nombre), `docs/decisions*.md`, `docs/qa/r1_report.md`, `ui/r5_*`, `ui/r6_*`, `ui/court_portrait_map.gd`, `ui/r5_battle_*`, `content/tsb/schema/*`, `ui/screens/family_screen.gd` y `governors_screen.gd` (solo grep), `docs/qa/evidence/**` (salvo los tres archivos citados), `data/*.json` (raíz), `content/tsb/IMPORT_MANIFEST.md`.

---

## 6. Métricas clave (resumen reproducible)

| Métrica | TSB v1 | GK2F r6 |
|---|---:|---:|
| Regiones / facciones 1337 / jugables 1337 | 47 / 14 / 8 | 47 / 14 / 1 |
| Facciones totales definidas | 23 | 14 |
| Unidades / bienes | 17 / 10 | 17 / 12 |
| Actividades por región | 4 clases (trabajadores) | 3 oficios (1 por región) |
| Población 1337 (suma) | 13.830.000 | 13.830.000 (sin uso en r6) |
| Tesoros iniciales (suma 14 facciones) | 115.000 | 100.500 |
| Ejércitos iniciales 1337 | 35 (38 entradas, 23.100 hombres) | 0 |
| Capitales 1337 con ejército inicial | 13/14 (HRE no) | 0/14 |
| Bloque/batallón | 200 hombres/bloque (tamaños 200–1.500) | 200 miembros en N3; N1/N2 hp 0–100 |
| Reclutas por orden / por región/trimestre | sin tope; sin PG | 1–3 por orden; 1 orden/región/trimestre |
| Entrenamiento | +10 exp (tope 100), 10 oro/bloque + 1 PG | atributo fijo (sin acción) |
| Eventos históricos | 36 (18/10/8) | 0 (4 aleatorios económicos) |
| Música de fondo | 6 pistas cableadas | 0 en r6 (6 en TSB; WIP R7 §1) |
| SFX | 3 UI sintéticos | 8 batalla (R6) + intro |
| Retratos | 14 | 14 + 140 corte + 1 consejero |
| Personajes iniciales | 175 (143 en 1337) | ~89 (14 facciones) |
| Guardado | v1; 3 ranuras + autosave | v5 en r6; v6 en WIP §4 |
| Sprites unidades | 473 PNG (235 frames + 235 fuentes + 3 proyectiles) | 235 transferidos + 3 proyectiles |
| Tiles | 12 | 12 |
| Pantallas UI | 26 (+ tooltip; 27 `.tscn`) | 22 |

---

## 7. Observaciones de calidad de evidencia

- Las cifras de "ejércitos iniciales" de TSB son **datos de escenario**; el número de ejércitos reales al iniciar es 35 (el código agrupa por región las 38 entradas). 13/14 facciones tienen al menos una entrada en su capital; HRE no (sus ejércitos están en Baviera/Franconia/Renania).
- "Música 0 en GK2F r6" se verificó por `git ls-tree` de `content/tsb/art/audio` y por las claves del manifest r6 (`version, campaign_id, generated_by, assets, rejected, transferred, transferred_summary, video_intro, battle_audio`), no por el árbol actual (que sí contiene `music/` por el WIP R7 §1).
- "Sin entrenamiento/munición en GK2F r6" se verificó por grep en `autoload/` y `ui/` de r6 y por lectura de `recruit()`: no hay `train_*` ni consumo de bienes; `training` aparece solo como atributo/estadística de unidad y en la UI de reclutamiento.
- "Aliados con años en GK2F r6": el backend y el listado de tratados ya los muestran; la brecha de §3 es de estado por objetivo/deshabilitado y de ofertas pendientes, no de modelo de datos. Se comprobó en `evaluate_alliance` (`already_allied`), `get_treaties` (`years_remaining`), `diplomacy_screen.gd` (línea "· N años" en tratados; botón Alianza sin gate).
- "TSB sin años de alianza": `_propose_alliance` añade a `allies` sin `until_year`; no hay expiración de alianzas en `turn_manager`/`diplomacy_system` (grep `allies`). El GDD §5.4 decía "defensa mutua 3 años": **documento y código no coinciden**.
- "TSB construcción sin UI": `EconomySystem.build_building` existe pero el grep de llamadores en `scripts/**` (excluyendo `dev/`) solo devuelve su definición; los edificios se inicializan desde `year_data`. El manual §4.3/§5.5 describe construcción; se clasifica como no cableada.
- "TSB heridas": grep de `herido|sano|wounded` en `scripts/` sin resultados de lógica de batalla; solo `alive`/`dead` y muerte del líder (15 %) en `battle_manager.gd:139-140`; el manual §7.2 menciona "sano/herido/muerto" — no respaldado por código.
- "GK2F sin victoria/derrota de campaña": grep de `end_year|prestige.*500|control.*70|victory_screen|game_over|end_game` en `autoload/` y `ui/` sin condiciones de fin; `victory_trigger` es solo el evento de batalla N1 (trompeta) en `military_system.gd`.
- Los tests de ambos repos **no se re-ejecutaron**; los números de tests citados son los de los reportes R2–R6.

---

## 8. Enlaces

- Documento principal: [`docs/qa/r7_tsb_vs_gk2f.md`](../r7_tsb_vs_gk2f.md)
- Prompt R7: [`docs/gdd/prompt_DSH_GK2F_R7_mejoras_v1.md`](../../gdd/prompt_DSH_GK2F_R7_mejoras_v1.md)
- Reportes R5/R6: [`docs/qa/r5_report.md`](../r5_report.md), [`docs/qa/r6_report.md`](../r6_report.md)
- Baseline integridad TSB: [`docs/qa/evidence/r6/c10_tsb_integrity_r6.txt`](../r6/c10_tsb_integrity_r6.txt)

*Nota de solo lectura: este archivo y el MD comparativo son los únicos artefactos de este encargo; no se modificó código, tests, assets ni `C:\Proyectos\TSB`.*
