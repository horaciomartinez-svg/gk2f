# Plan AG-0 — Fase R1 (Núcleo GK2F)

**Fecha:** 2026-12-28 (America/Mexico_City)
**Alcance:** Núcleo jugable R1 según `docs/gdd/prompt_DSH_GK2F_R1_nucleo_v1.md`, `GDD_Motor_GK2_Fiel_v1.md` y la Norma de oro de `GDD_TSB2_Sobre_Motor_GK2F_v1.md`.
**Estado R0:** cerrada y verificada; tag `gk2f-r0`, commit `9f7eb44`.

## 1. Reglas de ejecución

- No se genera ni importa arte (sin `gen_*`, `canvas_gen`, `canvas_edit`, `canvas_import`, sin assets de TSB). UI solo con nodos planos y tipografía por defecto.
- `C:\Proyectos\TSB` es solo lectura. Se toma inventario antes y después; no se inicializa Git en TSB.
- `REA_GK2_report.md` no se lee, copia, modifica ni publica. La especificación autorizada son los dos GDD de `docs/gdd/`.
- No se toca `C:\Godot` ni el servidor MCP `godot` ajeno a OMG. Para Godot se usa el MCP `ohmygame`.
- No se implementa economía/militar/familia/diplomacia jugables (R2–R4): sus acciones aparecen deshabilitadas y etiquetadas.
- DSH se usa desde el servidor `ohmygame`; se cambia su `cwd` a `C:\Proyectos\gk2f` durante R1.

## 2. Reparto de trabajo (AG)

| Rol | Responsable | Entregables / propiedad |
|---|---|---|
| **AG-0** Gobierno, plan y cierre | Lead | `docs/plans/r1_ag0_plan.md`, D-085/D-086/D-087 en `docs/decisions.md`, `STATUS.md`, `docs/qa/r1_report.md`, actualización de `README.md`, commit y tag `gk2f-r1` solo si C1–C10 PASS |
| **AG-1** Datos y schemas | Lead | `data/regions.json` + `data/regions.schema.json` (12 regiones de muestra con polígonos planos, adyacencias, terreno, facción), `data/council_actions.json`, `data/context_help.json`, `data/bulletin_texts.json` |
| **AG-2** Sistemas y harness | Lead | `autoload/game_state.gd` (`State`), `autoload/turn_engine.gd` (`Engine`), `autoload/save_manager.gd` (`Save`), `autoload/ui_manager.gd` (`UI`); `tests/run_tests.gd`, `tests/loop_smoke.*` |
| **AG-3** UI y capturas | Lead | `project.godot`, `scenes/main.tscn`, `scripts/main.gd`, `ui/` (kit, `MapView`, pantallas), `tests/ui_smoke.*`, capturas 1920×1080 + SHA-256 en `docs/qa/evidence/r1/` |
| **AG-4** QA independiente | Subagente revisor (solo lectura) | Auditoría contra el prompt y ambos GDD; repetición de harness/smokes; revisión de botones muertos, greybox, criterios C1–C10 y riesgos residuales. No modifica archivos |
| **AG-5** Arte en OMG | No activado en R1 | Cero generación de imágenes/audio/video/3D; solo declaración y comprobación de `omg models`/jobs |
| **KIMI** | Externo, tras cierre | Verificación independiente contra GDD y evidencia publicada |

El lead concentra AG-0…AG-3 para mantener coherencia de contratos entre autoloads, UI y tests. AG-4 se asigna a un revisor independiente al terminar la implementación.

## 3. Arquitectura y contratos

### 3.1 Autoloads

Orden en `project.godot`: `State`, `Save`, `Engine`, `UI`.

- **`State`** (`GameState`): mundo serializable en diccionario: `year`, `quarter`, `treasury`, `prestige`, `player_faction`, `seed`, `difficulty`, `advisor_enabled`, `factions`, `regions`, `chronicle`, `annual_notes`, `used_orders`, `pg_spent`, `order_log`. Defaults iniciales: año 1337, trimestre 1, tesoro 8000, prestigio 80, Francia, dificultad principiante, consejero activado.
- **`Engine`** (`TurnEngine`): `start_new_game()`, `begin_turn()`, `end_turn()`, `get_season_name(q)`, `get_season_label()`, `get_season_tint()`, `get_hud_text()`, cálculo de PG, gating booleano y emisión genérica de órdenes con coste en PG. `end_turn()` resuelve → construye boletín → avanza estación → cierra crónica si termina el año → limpia gating del trimestre nuevo → autosave; devuelve el resultado para la pantalla de boletín. RNG `RandomNumberGenerator` sembrado con `state.seed`.
- **`Save`** (`SaveManager`): JSON versionado en `user://saves/<slot>.json`; `SAVE_VERSION = 1`; cabecera con `version`, `seed`, `player_faction`, `year` (+ `quarter`, `slot`, `saved_at_utc`); payload `state`; slots `slot_1`, `slot_2`, `slot_3` y `autosave`. Carga compatible con versión 0/antigua sin `chronicle`, `advisor_enabled`, flags de gating ni `annual_notes`: defaults `[]`, `true`, `{}`/0, `[]`.
- **`UI`** (`UIManager`): pila de pantallas, `attach(root)`, navegación `go_to/push_screen/pop_screen`, HUD persistente, tinte estacional, ayuda contextual cargada de `data/context_help.json`, Consejero conmutable (`advisor_enabled`, default `true` en principiante). Cada pantalla declara su contexto de ayuda y su texto de Consejero.

**Restricción técnica Godot 4.7.2:** `Engine` es una clase nativa reservada. El autoload se declara y existe como nodo `/root/Engine`, pero el identificador global `Engine` resuelve al singleton nativo. Por ello el código propio referencia el autoload por `/root/Engine` tipado como `TurnEngine`; nunca se parchea el motor ni se cambia el nombre exigido del autoload. Asimismo, `--script` no carga autoloads: el harness crea `State`, `Save`, `Engine` y `UI` en `/root` antes de ejecutar los casos.

### 3.2 Datos

- `data/regions.json`: 12 regiones de muestra (Bretaña, Normandía, Picardía, Flandes, Brabante, Berry, Borgoña, Savoya, Aquitania, Gascuña, Languedoc y Provenza), 3 facciones de muestra (Francia jugable, Inglaterra, Borgoña), 12 polígonos planos en un lienzo 1000×760, `adjacent` simétricas y coherentes con vecinos de la teselación Voronoi recortada, `terrain`, `faction`, `culture`, `koeppen`, `label_pos`.
- `data/regions.schema.json`: JSON Schema del dataset y reglas estructurales.
- `data/council_actions.json`: 4 ministerios y acciones futuras con fase visible R2/R3/R4; todas deshabilitadas en R1 (ningún botón habilitado sin comportamiento).
- `data/context_help.json`: ayuda + consejo para `main_menu`, `world_map`, `council`, `family`, `military`, `economy`, `diplomacy`, `year_end` y claves adicionales de R1 (`new_game`, `confirm`, `bulletin`, `chronicle`, `save_load`).
- `data/bulletin_texts.json`: plantillas de las 5 categorías mínimas (ingresos/gastos, apoyo, acciones, corte, eventos) y textos de crónica.

### 3.3 UI (nodos planos, sin arte)

- Tema oscuro de tinta/pizarra con acentos oro y estado; `StyleBoxFlat`/`ColorRect`/`PanelContainer`/`Label`/`Button`/`LineEdit`; tipografía por defecto; sin texturas ni fuentes externas.
- Pantallas: `main_menu`, `new_game`, `map`, `council` (4 ministerios), `confirm`, `bulletin`, `chronicle`, `save_load`.
- HUD exacto: `Primavera 1337 — Tesoro: 8000 oro — PG: 38/38`; navegación Mapa/Consejo/Crónica/Guardar/Cargar/Consejero/Ayuda/Terminar turno. Tinte estacional sutil de pantalla (4 colores RGBA con alfa ~0,12, distintos).
- Mapa: `MapView` dibuja polígonos planos coloreados por facción, etiquetas y selección; clic por geometría → `MapScreen` actualiza panel lateral con nombre, facción, terreno, adyacentes y tesoro solo si la región es propia; panel del gobernante con retrato-placeholder de iniciales.
- Consejo: 4 pestañas funcionales; lista de acciones futuras deshabilitadas con etiqueta `R2`/`R3`/`R4`; `?` contextual funcional.
- Confirmación: «¿Confirmas tus órdenes?», registro del trimestre y botones Corregir/Confirmar.
- Boletín: 5 categorías; al cerrar año botón a «Crónica del año 1337»; crónica persistida y pestaña Crónica.
- Guardar/Cargar: 3 ranuras + autosave; Save/Cargar/Volver funcionales; metadatos de cabecera; estados vacíos claros.
- Cero botones muertos: todo botón habilitado ejecuta una acción; los botones de acciones futuras están realmente `disabled` y muestran su fase.

## 4. Criterios de aceptación y verificación

| ID | Criterio | Método de verificación |
|---|---|---|
| C1 | Proyecto Godot 4.7.2 + OMG registrado | `project.godot` raíz, `ohmygame.json`, `omg godot status`, smoke MCP |
| C2 | M-01/M-02/M-03 | Harness: ciclo de 4 estaciones→año, PG con 3 prestigios + bonus/penas, gating booleano mismo trimestre/siguiente |
| C3 | HUD exacto en 4 estaciones | Capturas ×4 + aserciones de texto HUD y tintes |
| C4 | Mapa 12 regiones data-driven, colores, clic→panel | Test de datos/adyacencias + test de clic UI + captura con región seleccionada |
| C5 | Consejo 4 ministerios navegables, futuras deshabilitadas etiquetadas, 0 botones muertos | Capturas ×4 + auditoría UI de botones/etiquetas + test de pestañas |
| C6 | Confirmación, boletín ≥5 categorías, crónica anual persistida | Capturas + harness de boletín/crónica + roundtrip |
| C7 | Multi-slot + autosave + defaults de saves antiguos | Harness: 3 slots, autosave tras cada turno, save/load hash-exact, save legacy sin chronicle |
| C8 | Ayuda ≥8 claves + Consejero conmutable | Test de claves de `context_help.json`, test de toggle y persistencia; captura de ayuda y mapa con consejero |
| C9 | Harness completo verde + MCP smoke exit 0 | Logs de `tests/run_tests.gd`, `godot_run` 30 frames, `loop_smoke` 1 año por script, `ui_smoke` completo |
| C10 | Reglas inmutables | Inventario TSB antes/después, búsqueda de assets/arte, `omg models` + `jobs`, declaración en reporte, sin REA |

## 5. Evidencia y cierre

- `tests/run_tests.gd`: harness sin dependencias, ejecutado con `Godot --headless --path . --script res://tests/run_tests.gd`, salida PASS/FAIL y exit code.
- `tests/loop_smoke.tscn` + script: un año simulado sin UI, ejecutado por MCP `godot_run` (`--scene`).
- `tests/ui_smoke.tscn` + script: recorrido main → nueva partida → mapa → consejo ×4 → terminar turno → confirmación → boletín → meses hasta año 2, ayuda, consejero, guardar/cargar; captura PNG 1920×1080 y registro de acciones.
- `docs/qa/evidence/r1/`: capturas 1920×1080 + `SHA256SUMS` + logs de harness/smokes.
- `docs/qa/r1_report.md`, `docs/decisions.md` (D-085/D-086/D-087), `STATUS.md`, `README.md` con enlace a los GDD en `docs/gdd/`.
- Tag `gk2f-r1` **solo** si C1–C10 PASS; si algo queda parcial, se declara y no se etiqueta cierre.

## 6. Riesgos y mitigaciones

| Riesgo | Mitigación |
|---|---|
| Colisión de nombre del autoload `Engine` | acceso vía `/root/Engine`; documentado en D-085/reporte |
| `--script` sin autoloads | bootstrap explícito en harness, mismo código de autoloads que runtime |
| Diferencias de números int/float tras JSON | `GameState.from_dict` normaliza a enteros; hash canónico con claves ordenadas |
| Capturas que no renderizan en headless | smoke UI con ventana Godot real, espera `RenderingServer.frame_post_draw`, verifica dimensiones 1920×1080 |
| Botones aparentemente activos sin acción | solo acciones futuras con `disabled=true`; auditoría automática de conexiones `pressed` en botones habilitados |
| Contaminación de TSB/REA/arte | inventario inicial/final TSB; prohibición explícita de leer REA; sin llamadas de generación; revisión de rutas/archivos añadidos |
| Saves de prueba contaminando la UI | limpieza controlada de `user://saves` al inicio del smoke UI; luego se crean 3 slots + autosave como evidencia |
