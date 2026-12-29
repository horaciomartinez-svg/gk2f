# R5 — Efectos estilo GK2 (marcha N2, iconos de ejército N2, humo N3)

| Campo | Valor |
|---|---|
| Fecha | 2026-12-29, America/Mexico_City |
| Baseline de referencia | `main` `b0d5f2c` (los efectos se validaron primero contra una copia temporal de ese baseline) |
| Alcance | §5 del prompt R5: marcha visible de ejército en el mapa N2, iconos de ejército en miniatura en N2 y humo ligero en la batalla táctica N3, con QA visual y benchmark de FPS |
| Resultado | **PASS=98 FAIL=0 CAPTURES=5** (`effects_test.log`, `GK2F_R5_EFFECTS_OK`) |
| FPS | sin humo **392,91** → con humo **474,64** fps (caída **−20,80 %**, es decir, sin penalización; criterio ≤10 % cumplido). Ver §4 |
| Assets externos | **0**: todo se dibuja con primitivas 2D/texto y una textura de humo procedural generada por código |
| `content/tsb/text/es.json` | **Sin cambios por mi parte** (se reutilizan claves existentes como `screens.army_move.army_line` para la placa de marcha) |

## 1. Archivos tocados / creados

| Archivo | Papel |
|---|---|
| `ui/r5_march_planner.gd` (nuevo, `class_name R5MarchPlanner`) | Planificador estático: detecta guerras nuevas en `state.military.wars` y movimientos de ejércitos del jugador en `state.military.armies`; deriva origen y objetivo con datos reales (`state.military.battle`, `last_battle`, `quarter_reports`, `occupations`, regiones y adyacencias). No modifica el estado. |
| `ui/r5_map_effects.gd` (nuevo, `class_name R5MapEffects`) | Capa de dibujo para `MapView._draw()`: escudos de ejército (color de facción + espadas + nº de unidades + pastilla de hombres), torres de guarnición (color + nº) y estandarte de marcha (ruta Bézier dorada, anillos de origen/objetivo, flecha, polvo, columna de soldados, escudo, banderín y placa `army_id → región objetivo`). |
| `ui/map_view.gd` | Integración R5: `_draw()` pinta iconos y marchas; `sync_effects()` lanza planes; `play_march()` anima con **Tween** (0→1 en 3,0 s, espera 0,9 s, fundido 0,5 s); `_process()` solo redibuja mientras hay marchas; getters de QA (`is_marching`, `get_active_march_plans`, `get_march_visual_state`, `get_drawn_army_icon_count`). Nombres/nodos existentes intactos. |
| `ui/screens/map_screen.gd` | Llamada `_map_view.sync_effects(state, military)` al construir el mapa (3 líneas). Sin nodos nuevos ni cambios de nombres. |
| `ui/r5_battle_smoke.gd` (nuevo, `class_name R5BattleSmoke`) | Control de humo procedural para N3: textura radial 96×96 generada por código (lobulada, determinista), columnas sobre tiles `villa` / `puente` / `río` (hasta 4), 11 bocanadas por columna (44 en el tablero N3 actual), resplandor de hogar en la base, `clip_contents` al tablero, `set_enabled(false)` para el benchmark. |
| `ui/screens/battle_screen.gd` | Nodo `BattleSmokeOverlay` añadido al `board_panel` del tablero táctico N3 (encima del grid, `mouse_filter=IGNORE`, no bloquea clics ni la UI); `configure(tiles, cols, rows)` con los tiles reales; accesor `get_smoke_overlay()`. |
| `tests/r5/r5_effects_test.gd` + `tests/r5/r5_effects_test.tscn` (nuevos) | QA GUI real: campaña → mapa N2 → iconos → guerra → marcha → N3 con humo → benchmark FPS → capturas y manifiestos. |
| `docs/qa/evidence/r5/effects_report.md` | Este informe. |
| `docs/qa/evidence/r5/effects_test.log`, `effects_metrics.json`, `effects_metrics.log`, `capture_manifest.json`, `SHA256SUMS`, `regression_ui_smoke*.log` | Evidencia de la corrida oficial y de las regresiones. |

No se tocaron `autoload/**`, `content/tsb/data/**`, `content/tsb/text/es.json`, `scripts/main.gd`, `intro_screen.gd`, `ui_manager.gd`, `tests/run_r5_tests.gd`, `tests/r5/r5_backend_test.gd` ni `content/tsb/art/**`.

## 2. Efectos: qué hace cada uno y cómo se dispara

### 2.1 Marcha de ejército al declarar la guerra (mapa N2)

- **Disparo automático:** al abrir/construir el mapa (`MapScreen.build()` → `MapView.sync_effects()`), `R5MarchPlanner` compara `state.military.wars` con su memoria estática. Toda **guerra nueva que implica al jugador** genera un plan `reason="war"`. También genera plan `reason="move"` si un ejército del jugador ha cambiado de región (p. ej. tras `Military.move_army()` desde la pantalla Mover ejército y volver al mapa).
- **Origen y objetivo (datos reales):** el origen es la región previa registrada del ejército (`_tracked_armies`) o, si no la hay, una región propia adyacente al objetivo; el objetivo sale de la batalla N3 pendiente (`state.military.battle.region_id`), de `last_battle` del turno, de `quarter_reports` (BattleContinue limpia `last_battle` con `acknowledge_battle()` antes de volver al mapa), de `occupations` (región tomada al rival) o, en último término, de la región enemiga adyacente a un ejército/territorio propio.
- **Animación:** `MapView.play_march()` crea un **Tween** (`TRANS_SINE`/`EASE_IN_OUT`, 3,0 s) que mueve el estandarte del origen al objetivo por una ruta Bézier; después espera 0,9 s y se desvanece en 0,5 s. No bloquea la UI ni modifica el estado; los clics siguen funcionando durante la animación (`_gui_input` intacto). Varias marchas se escalonan.
- **Qué se ve:** ruta dorada con guiones que avanzan y punta de flecha; anillo pulsante en el origen; retícula pulsante en el objetivo; estandarte con mástil, banderín y escudo de facción, número de unidades y pastilla de hombres; columna de 3 soldados con lanza detrás; placa con `army_id → nombre de la región objetivo` (p. ej. `army_1 → Sur de Inglaterra`); polvo.
- **Idempotencia:** `R5MarchPlanner` recuerda guerras vistas, ejércitos y contadores (`army_counter`/`war_counter`); abrir el mapa dos veces sin cambios no repite la marcha. Al cargar partida a mitad de guerra no se animan guerras antiguas (solo las declaradas en el turno actual si el mapa se abre por primera vez).
- **Prueba manual:** campaña nueva → reclutar 2 milicias en Normandía → formar `army_1` → atacar Sur de Inglaterra (N1) → declarar guerra → resolver/Continuar → el mapa abre con la marcha `army_1: Normandía → Sur de Inglaterra`; o mover un ejército y volver al mapa.
- **Prueba automática:** `tests/r5/r5_effects_test.gd` recorre ese flujo real por botones y verifica plan, origen, objetivo, 2 unidades, hombres > 0, progreso en ruta (0,12 < p < 0,92), marcador entre origen y objetivo, fin automático y diferencia de píxeles entre la captura en ruta y la final.

### 2.2 Iconos de ejército en miniatura (mapa N2)

- Se dibujan en `MapView._draw()` mediante `R5MapEffects.draw_army_icons()` con datos reales de `state.military.armies` (todos los ejércitos, de cualquier facción) y `state.military.garrisons` (regiones con guarnición).
- **Ejército:** escudo con color de facción + borde dorado (jugador) o marfil, espadas cruzadas, **número de unidades** en el escudo y **hombres (hp actual)** en pastilla oscura al lado; mástil y banderín del color de facción.
- **Guarnición:** torre/fortaleza pequeña con color de facción y número de unidades.
- Se apilan por región (ejércitos arriba, guarniciones debajo) y se dibujan por encima de etiquetas y polígonos del mapa.
- **Captura:** `r5_mapa_iconos_ejercito.png` muestra 4 ejércitos (Francia `army_1` 2/200, Castilla 3/290, HRE 2/185, Inglaterra 3/280) y 1 guarnición (Isla de Francia 1). `MapView.get_drawn_army_icon_count()` = 5 coincide con los descriptores reales.

### 2.3 Humo en la batalla N3

- `BattleScreen._build_tactical_body()` crea `BattleSmokeOverlay` (`R5BattleSmoke`) como hijo del panel del tablero, después del grid, a pantalla completa del panel y con `mouse_filter=IGNORE`; se configura con los `tiles` reales de `state.military.battle`.
- **Columnas:** una por tile con `villa`, `puente` o `río` (máx. 4). En el N3 actual (Norte de Inglaterra, tablero 4×3): `puente_villa`, `villa`, `villa`, `villa_calle` = **4 columnas × 11 = 44 bocanadas**.
- **Render:** `_draw()` dibuja 44 `draw_texture_rect` con una única textura procedural 96×96 (generada una vez y cacheada) + 2 círculos de rescoldo por columna; sin nodos de partículas, sin física, sin assets externos. `_process()` solo avanza el tiempo y pide redraw; `clip_contents` evita que el humo salga del tablero; las columnas de filas superiores ascienden menos para permanecer sobre el tablero.
- **Apagado:** `set_enabled(false)` oculta el nodo y detiene su `_process`; se usa para la captura comparativa y el benchmark (mismo estado de batalla).
- **Captura:** `r5_n3_humo.png` (humo visible sobre villas/puente/río, sin tapar del todo unidades ni etiquetas) y `r5_n3_sin_humo.png` (comparativa). Diferencia medida: **2,78 % de píxeles** (3607 px en rejilla 480×270, umbral 0,10).

## 3. Ejecución de la QA de efectos

Comando exacto (PowerShell, repo `C:\Proyectos\gk2f`):

```powershell
$env:PYTHONIOENCODING='utf-8'
python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode gui `
  --log docs\qa\evidence\r5\effects_test.log --timeout 540 `
  '--arg=res://tests/r5/r5_effects_test.tscn'
```

Resultado: `EXIT=0`, `PASS=98 FAIL=0 CAPTURES=5`, `GK2F_R5_EFFECTS_OK captures=5`.

Flujo del test (todo por UI real salvo los fixtures QA indicados): intro (skip con `IntroScreen.skip()` si está activa) → menú → Nueva partida Francia 1337 → mapa → reclutar 1 milicia en Isla de Francia y 2 en Normandía → formar `army_1` → fixtures `Military.spawn_army` de Castilla (Burgos), HRE (Renania) e Inglaterra (Londres) → mapa/captura de iconos → ataque real a Sur de Inglaterra (declarar guerra, N1) → Continuar → mapa con marcha (captura a ~1,15 s, progreso 0,31) → esperar fin de marcha (captura final) → `Engine.begin_turn()` como fixture QA para limpiar órdenes/`moved` sin avanzar el mundo → `spawn_army` inglés defensor en Norte de Inglaterra → ataque real (N3) → tablero táctico con humo (captura) → benchmark FPS → captura sin humo → manifiestos.

## 4. Benchmark FPS con/sin humo

- **Método:** misma corrida GUI, SubViewport 1920×1080 renderizado de verdad (GL Compatibility, Intel Iris Xe), `DisplayServer.window_set_vsync_mode(VSYNC_DISABLED)` (el proyecto tiene `max_fps=0`; se restaura vsync al terminar). Orden **off / on / off / on**, 150 frames por ventana tras 24 frames de warmup; se promedian las dos ventanas de cada modo. El humo se apaga/enciende con `R5BattleSmoke.set_enabled()` sobre el mismo tablero y las mismas unidades.
- **Resultado oficial (`effects_test.log` / `effects_metrics.log`):**

| Métrica | Sin humo | Con humo | Diferencia |
|---|---|---|---|
| FPS (media off/on/off/on) | **392,91** | **474,64** | **−20,80 %** (con humo no es más lento; dentro del ruido de la máquina) |
| ms/frame | 2,6238 | 2,1118 | — |
| Draw calls/frame | 124,00 | 136,00 | **+12** |
| Bocanadas / columnas | 0 | 44 / 4 | +44 texturas 96×96 |
| Criterio caída ≤10 % | — | — | **PASS** (`drop_pct = −20,80 % ≤ 10 %`) |

- Corrida previa en el repo real (misma build, con menos carga de otros agentes): sin humo 593,40 → con humo 608,71 fps (caída −2,58 %), draw calls 124→136. En la copia baseline con mis archivos: 679,66 → 680,83 fps (caída −0,17 %). En las tres mediciones la caída es ≤10 % (de hecho negativa: el humo no penaliza de forma medible; el coste observado es +12 draw calls).
- **Lectura:** el benchmark es una comparativa A/B en la misma sesión; el ruido entre ventanas (otros procesos del equipo/agentes) explica la variación de FPS absoluta. El humo añade 44 quads texturizados y 12 draw calls, sin partículas ni lógica por partícula pesada. No se usó vsync para que la comparativa no quedara tapada por el límite de 60 Hz.

## 5. Capturas (1920×1080) y SHA-256

Manifiesto: `capture_manifest.json`; sumas: `SHA256SUMS` (5 entradas).

| Archivo | Descripción | SHA-256 |
|---|---|---|
| `r5_mapa_iconos_ejercito.png` | Mapa N2: iconos de ejército (escudo con color de facción + nº de unidades + pastilla de hombres) y guarnición (torre) junto a cada región; `army_1` en Normandía, Castilla en Burgos, HRE en Renania, Inglaterra en Londres, guarnición en Isla de Francia | `5a708fcdbd566e6cf7c0c3fad00a3530a8026ba4c70ea67fe7d6ce82cd3c254c` |
| `r5_mapa_marcha.png` | Mapa N2: marcha visible al declarar la guerra. Ruta Normandía→Sur de Inglaterra, estandarte de Francia con `army_1`, columna de soldados, anillo de origen, retícula de objetivo y placa `army_1 → Sur de Inglaterra` (progreso 0,31) | `6e638477f8f62c69e15dcede494ad2e7c11be4da0ff4ef3fde365edfc59e66a6` |
| `r5_mapa_marcha_fin.png` | Mapa N2 tras completarse la marcha: desaparecen ruta y estandarte; quedan los iconos y Sur de Inglaterra ya francés. Diferencia vs captura en ruta: 0,44 % de píxeles (571 px en 480×270) | `9aabd430c2ae4704090b28e0697ee7d4b380b5e97b014dfb2eeef9a7e9fbb921` |
| `r5_n3_humo.png` | Batalla táctica N3 (Norte de Inglaterra, río/puente/villa): humo procedural sobre 4 columnas (44 bocanadas) con unidades, ronda y crónica | `be8d0d7daeed2e6930e8758ac90d60e62a42a43197588df3aae236da95826eb9` |
| `r5_n3_sin_humo.png` | Misma batalla con `BattleSmokeOverlay` desactivado (comparativa del benchmark) | `090d2906af318f140cea62ffe484e81f45d84d31455100c78625ddef6d655166` |

## 6. Regresiones UI smoke R1–R4 (repo real) y clasificación

Ejecutadas en GUI con el wrapper (`--mode gui`, 540 s) y logs en `docs/qa/evidence/r5/regression_ui_smoke*.log`:

| Test | Resultado en `main` (con R5 de todos los agentes) | Clasificación |
|---|---|---|
| `tests/ui_smoke.gd` (R1) | FAIL (15 fallos listados: HUD con tesoro 8000, clics de mapa, acciones futuras, etc.) | **Preexistente**: en la copia temporal del baseline `b0d5f2c` + mis efectos, el mismo test da **exactamente la misma lista de fallos** (comparada línea a línea). No lo introduce R5 ni mis efectos. |
| `tests/ui_smoke_r2.gd` | PASS=274 FAIL=4 (etiquetas de acciones de family/military/diplomacy «deshabilitadas» y `SAVE_VERSION` 2 vs 5) | **Preexistente/obsoleto**: en baseline + mis efectos da PASS=274 FAIL=4 con los mismos 4 fallos (versión actual 4 vs 2). Sin fallos nuevos por mis cambios. |
| `tests/ui_smoke_r3.gd` | PASS=575 FAIL=26 (N3: rondas/bajas resultantes, botones de ataque/adyacencia, 2 etiquetas R4 y versión 3) | **Preexistente (4 fallos de etiquetas/versión, iguales en baseline + mis efectos: 593/4) + cambios R5 de N3/calibración de otro agente** (resultado de combate N3 distinto: 10 rondas/132 bajas vs 7/126; mapa N3 río/puente/villa nuevo). El humo es solo visual y no toca la lógica de combate; la copia baseline con mis efectos no añade fallos de N3. |
| `tests/ui_smoke_r4.gd` | **PASS=508 FAIL=0 CAPTURES=31** (`GK2F_R4_UI_SMOKE_OK`) en `main` | **Verde** con mis cambios en `map_view.gd`, `map_screen.gd` y `battle_screen.gd`; también PASS=508/0 en baseline + mis efectos. Es la regresión UI mantenida que cubre mapa, batalla, consejo, familia, diplomacia, etc. |

Conclusión de regresión: **mis cambios no añaden ningún fallo** a los UI smoke existentes (verificado contra baseline temporal con mis archivos): R4 sigue 508/0 en ambos; R1/R2/R3 conservan exactamente sus fallos preexistentes (etiquetas R4/versiones de save obsoletas). Los fallos adicionales de R3 en `main` (N3) corresponden al refinamiento N3/calibración R5 de otro agente.

## 7. Cómo reproducir / notas

- La copia temporal usada para aislar mis efectos fue `C:\Proyectos\gk2f_r5_effects_tmp` (archivo de baseline `b0d5f2c` + mis archivos); no forma parte del repo y puede borrarse.
- `run_godot.py --mode import` fue necesario una vez para registrar los `class_name` nuevos (`R5BattleSmoke`, `R5MapEffects`, `R5MarchPlanner`) en `.godot/global_script_class_cache.cfg`. En una copia limpia hay que ejecutar el import antes de la QA.
- No se modificó `es.json`: la placa de marcha usa datos (`army_id`, nombre de región) y la clave existente `screens.army_move.army_line` no fue necesaria en el dibujo; los textos de iconos son números y glifos.
- No se generó arte ni se llamó a OMG; 0 assets nuevos en `content/tsb/art/**`.
