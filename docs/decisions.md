# Registro de decisiones — GK2F

## D-084 · Adopción de OhMyGame+MCP como banco de trabajo del agente

- **Estado:** Aceptada e implementada en Fase R0.
- **Fecha:** 2026-12-28 (America/Mexico_City).
- **Contexto:** Reingeniería solicitada por el usuario el 2026-12-28. El nuevo desarrollo del motor GK2F se apoya en Godot 4.7.2 como motor del juego y necesita un banco de trabajo para el agente que cubra orquestación, gestión de assets y playtest, con acceso desde DeepSeek Harness vía MCP.
- **Decisión:** Adoptar **OhMyGame (OMG)** de WhiteTowerAI —open source bajo Apache-2.0— como banco de trabajo del agente, con su servidor MCP local habilitado y su plugin oficial de Godot instalado. El agente se conecta al estudio mediante un cliente MCP local por stdio y registra el servidor en DSH.
- **Alcance:**
  - Orquestación de tareas del agente relacionadas con el desarrollo del juego.
  - Gestión/orquestación de assets y su ciclo de producción en fases posteriores.
  - Playtest y validación del proyecto.
  - **El motor del juego sigue siendo Godot 4.7.2.** OMG no sustituye a Godot.
- **Consecuencias y límites:**
  - OMG se instala en Windows 11 y se fija la versión verificada `0.0.0-beta.6.4` para R0; futuras actualizaciones deberán reverificar MCP y plugin.
  - La conexión MCP es local por stdio (`omg.exe mcp`); no requiere abrir un puerto de red.
  - El proyecto Godot de humo y las pruebas de R0 viven fuera del repo de producto (`C:\Proyectos\gk2f_smoke`); el repositorio `gk2f` solo contiene gobierno y evidencia de R0.
  - R0 no genera arte ni implementa sistemas de GK2F. No se impone ninguna dependencia de OMG al runtime del juego.
  - Cualquier asset que en el futuro produzca el pipeline deberá ser 100 % original; prohibido usar assets, datos o texto de Koei.
- **Evidencia R0:** [Reporte de instalación y prueba de humo](qa/omg_install_report.md) (C1–C6), [evidencia QA](qa/evidence/) y tag `gk2f-r0`. Instalado OMG `0.0.0-beta.6.4`, plugin `godot 0.1.5`; DSH conectado con 86 herramientas MCP; `gk2f_smoke` visible y escena `Node2D` + `Label` validada con Godot `4.7.2.stable`.

## D-085 · Núcleo de turno, estaciones, PG y gating booleano

- **Estado:** Aceptada e implementada en Fase R1.
- **Fecha:** 2026-12-28 (America/Mexico_City).
- **Contexto:** R1 exige el loop de turno trimestral y la paridad M-01/M-02/M-03: cuatro estaciones nombradas con tinte, HUD `«{Estación} {Año} — Tesoro: {oro} oro — PG: {disponibles}/{máximo}»`, PG derivados del prestigio y gating booleano por orden y trimestre, sin un pool de puntos de acción separado de los PG. Además el loop debe resolver, emitir boletín, cerrar crónica anual y autosavear.
- **Decisión:**
  - `State` (`GameState`, autoload `State`) guarda el mundo serializable: año, trimestre, tesoro, prestigio, facción, semilla, dificultad, consejero, facciones, regiones, crónica, notas anuales, resumen de gating (`used_orders`, `pg_spent`, `order_log`) y ajustes de PG (`pg_bonus`, `pg_penalties`).
  - `Engine` (`TurnEngine`, autoload `Engine`) implementa `start_new_game`, `begin_turn`, `end_turn`, `get_season_name`, `get_season_label`, `get_season_tint`, `get_hud_text`, `calculate_pg`, `get_pg_max`, `get_pg_remaining` y la API genérica de órdenes `can_use_order`, `can_issue_order`, `issue_order`. El coste de una orden consume PG; su flag booleano por trimestre impide repetirla; `begin_turn` limpia flags, gasto y registro.
  - `PG = 30 + floor(prestigio / 10) + bonus − penalizaciones`. Con el estado inicial (prestigio 80, sin bonus/penas) da 38/38; la fórmula se prueba con 0, 79, 80, 123, bonus y penalizaciones.
  - El numerador del HUD son los PG **disponibles** (`máximo − pg_spent`), no los gastados: 38/38 al inicio y 31/38 tras gastar 7 PG. La barra del HUD muestra únicamente el texto exigido, sin marca ni prefijo añadido a la fila.
  - Estaciones: 1 Primavera, 2 Verano, 3 Otoño, 4 Invierno. Los tintes son `Color RGBA` planos con alfa 0,12 (verde primavera, ámbar verano, naranja otoño, azul invierno), aplicados como overlay de pantalla sin arte.
  - `end_turn()` sigue el orden: resolución del trimestre → boletín de cinco categorías desde plantillas JSON → nota anual → cierre de crónica si es Invierno → avance de estación/año → `begin_turn()` (gating limpio) → autosave. El cierre de año queda en `State.chronicle` y se muestra en la pantalla Crónica.
  - En R1 no existen aún órdenes jugables de los ministerios; la API de gating y PG se prueba en el harness y queda preparada para R2–R4. Los botones de acciones futuras permanecen deshabilitados.
  - **Nota de implementación:** `Engine` es una clase nativa reservada de Godot 4.7.2. El autoload se declara literalmente como `Engine` y existe en `/root/Engine`, pero el código no puede referenciar el identificador global `Engine` para acceder a él; se usa `get_node("/root/Engine")` tipado como `TurnEngine`. Además, `--script` no carga autoloads, así que el harness crea `State`, `Save`, `Engine` y `UI` en `/root` antes de ejecutar los casos, usando las mismas clases de producción.
- **Consecuencias:** R2–R4 deben emitir sus órdenes mediante la API de gating/PG para conservar la paridad; cualquier efecto futuro sobre PG debe pasar por `pg_bonus`/`pg_penalties`. Los textos de boletín y crónica se editan en `data/bulletin_texts.json` sin tocar la lógica. El RNG queda sembrado por partida y persistido en la cabecera de guardado.
- **Evidencia R1:** `tests/run_tests.gd` (M-01/M-02/M-03, HUD, tintes, PG y gating), capturas `docs/qa/evidence/r1/r1_season_*`, `r1_confirmar_ordenes.png`, `r1_boletin_*.png`, `r1_cronica_1337.png` y [reporte R1](qa/r1_report.md).

## D-086 · Mapa de regiones y Consejo navegables

- **Estado:** Aceptada e implementada en Fase R1.
- **Fecha:** 2026-12-28 (America/Mexico_City).
- **Contexto:** R1 pide M-13 a nivel de datos y M-04 navegable: 12 regiones de muestra data-driven, mapa coloreado por facción con clic y panel lateral, panel del gobernante con retrato-placeholder de iniciales y un Consejo con cuatro ministerios cuyas acciones futuras estén deshabilitadas y etiquetadas R2/R3/R4, sin botones muertos.
- **Decisión:**
  - `data/regions.json` contiene 3 facciones de muestra y 12 regiones (Bretaña, Normandía, Picardía, Flandes, Brabante, Berry, Borgoña, Savoya, Aquitania, Gascuña, Languedoc, Provenza) con `polygon` planos en lienzo 1000×760, `label_pos`, `adjacent` simétricas, `terrain`, `faction`, `culture` y `koeppen`; `data/regions.schema.json` documenta el contrato. La teselación es original y no proviene de TSB.
  - `MapView` es un `Control` que dibuja polígonos planos con colores de facción, bordes y etiquetas (sin sprites ni texturas) y resuelve el clic por geometría. `MapScreen` actualiza la ficha lateral (nombre, facción, terreno/cultura/clima y adyacentes) y muestra el tesoro **solo** si la región es propia. El panel del gobernante usa un recuadro con iniciales `FV` como placeholder de retrato.
  - `data/council_actions.json` define los ministerios Familia (R4), Militar (R3), Economía (R2) y Diplomacia (R4), sus resúmenes y acciones futuras. `CouncilScreen` presenta cuatro pestañas funcionales; cada acción se renderiza como botón realmente `disabled` con texto «Deshabilitada en R1» y la fase visible. Ninguna acción se simula como jugable.
  - `data/context_help.json` contiene 13 contextos (los 8 mínimos más `new_game`, `confirm`, `bulletin`, `chronicle`, `save_load`) con título, texto y consejo. Cada pantalla ofrece botón «?» contextual; el Consejo añade ayuda general y por ministerio. El Consejero es un panel conmutable desde el HUD (`UI.advisor_enabled`), activado por defecto en dificultad principiante y sincronizado con `State`.
  - La UI usa únicamente nodos planos (`PanelContainer`, `StyleBoxFlat`, `ColorRect`, `Label`, `Button`, `LineEdit`, `HBox/VBox`, dibujo vectorial de polígonos) y la tipografía por defecto de Godot. No se añaden texturas, fuentes ni assets.
- **Consecuencias:** R2 y R3 sustituirán los datos de muestra por el content pack y habilitarán acciones solo cuando exista su lógica; el motor sigue consumiendo datos, no nombres de contenido. Las pruebas de UI auditan que todo botón habilitado tenga conexión `pressed` y que las acciones futuras estén deshabilitadas con fase. El mapa no implementa movimiento de ejércitos en R1.
- **Evidencia R1:** `data/regions.json`, `data/regions.schema.json`, `data/council_actions.json`, `data/context_help.json`, capturas `r1_mapa_region_seleccionada.png`, `r1_consejo_*.png`, `r1_ayuda_mapa.png`, `r1_consejero_desactivado.png`, harness y `tests/ui_smoke.gd`.

## D-087 · Guardado multi-slot, autosave y compatibilidad de saves

- **Estado:** Aceptada e implementada en Fase R1.
- **Fecha:** 2026-12-28 (America/Mexico_City).
- **Contexto:** M-17 pide slots múltiples, autosave por trimestre y cabecera versionada; R1 añade carga de partidas previas con defaults (`chronicle=[]`, Consejero activo, gating limpio), y roundtrip hash-exact del estado.
- **Decisión:**
  - `Save` (`SaveManager`, autoload `Save`) persiste JSON en `user://saves/<slot>.json`; `SAVE_VERSION = 1`; formato `{ "header": { version, seed, player_faction, year, quarter, slot, saved_at_utc }, "state": {…} }`.
  - Ranuras manuales `slot_1`, `slot_2`, `slot_3` (presentadas como Ranura 1–3) más `autosave`; `end_turn()` escribe `autosave` después de cada resolución de trimestre.
  - `GameState.to_dict()`/`from_dict()` serializan y normalizan el estado. El hash de estado se define sobre `JSON.stringify` compacto, con claves ordenadas y números enteros normalizados (`canonical_json`/`canonical_hash`).
  - La carga acepta saves de versión 0/antigua con cabecera o sin ella, y sin campos nuevos: `chronicle=[]`, `advisor_enabled=true`, `used_orders={}`, `pg_spent=0`, `order_log=[]`, `annual_notes=[]`, `difficulty="principiante"`, `pg_bonus=0`, `pg_penalties=0`. Un save válido conserva el gating del trimestre (necesario para el roundtrip exacto); un save antiguo que no lo trae queda limpio por defaults.
  - `Save.load_game()` valida la versión (rechaza versiones futuras), delega en `GameState.from_dict`, re-siembra el RNG en `Engine.on_state_loaded()` y sincroniza `UI`/Consejero. `get_save_slots()` lee las cabeceras para la pantalla de carga; si un save legado no tiene cabecera, `_read_header()` la sintetiza como versión 0 a partir del estado para que también aparezca listado (el harness lo comprueba).
  - La pantalla `SaveLoadScreen` muestra las 4 ranuras con metadatos de cabecera, estado vacío explícito, feedback tras guardar, y permite cargar cualquiera de las 4; el autosave no se sobrescribe manualmente.
- **Consecuencias:** futuras versiones deberán incrementar `SAVE_VERSION` y añadir migraciones/defaults; el estado actual no guarda validación criptográfica en producción (el hash canónico se usa en harness/QA y como contrato de equivalencia). El autosave se escribe tras confirmar cada trimestre, no al editar si el jugador abandona a mitad de turno.
- **Evidencia R1:** `tests/run_tests.gd` (roundtrip hash-exact, 3 slots, autosave en los 4 trimestres, crónica persistida, saves legados con y sin cabecera), capturas `r1_guardar_partida.png` y `r1_cargar_partida.png`, [reporte R1](qa/r1_report.md).
