# Reporte QA — GK2F Fase R1: Núcleo jugable

| Campo | Valor |
|---|---|
| Fecha de ejecución | 2026-12-28, America/Mexico_City (UTC−06:00); cruza medianoche UTC del 2026-12-29 |
| Repositorio | <https://github.com/horaciomartinez-svg/gk2f> |
| Tag de cierre | `gk2f-r1` |
| Base de partida | `gk2f-r0` (commit `9f7eb44`) |
| Alcance | Núcleo: turno/estaciones/PG/gating, mapa de muestra, Consejo navegable, boletín, crónica y guardado |
| Resultado global | **C1–C10: PASS** |
| Auditoría independiente | AG-4, solo lectura — C1–C10 PASS, 0 bloqueantes; hallazgos menores corregidos (§11) |
| Arte generado / importado de TSB | Ninguno |
| TSB / REA | TSB intacto por inventario; REA no leído, copiado ni publicado |

## 1. Resumen de criterios

| ID | Criterio | Resultado | Evidencia principal |
|---|---|---|---|
| C1 | Proyecto Godot 4.7.2 en repo + proyecto OMG registrado | **PASS** | `project.godot`, `ohmygame.json` (`{}`), `omg godot status`, `tests/run_tests.gd`, smoke MCP |
| C2 | Paridad M-01/M-02/M-03: estaciones+tinte, gating booleano, PG | **PASS** | Harness: ciclo de 4 estaciones → año, HUD exacto, 4 tintes, fórmula PG con 0/79/80/123 + bonus/penas, gating mismo trimestre/siguiente |
| C3 | HUD «{Estación} {Año} — Tesoro — PG» correcto en las 4 estaciones | **PASS** | Capturas `r1_season_1..4` + aserciones de `HUDLabel.text` en harness y UI smoke |
| C4 | Mapa 12 regiones data-driven, coloreadas, clic → panel | **PASS** | `data/regions.json` + schema, test de datos/adyacencias, clic por geometría en UI smoke, captura `r1_mapa_region_seleccionada.png` |
| C5 | Consejo 4 ministerios navegables, acciones futuras deshabilitadas etiquetadas, 0 botones muertos | **PASS** | Capturas `r1_consejo_*.png`; UI smoke verifica tabs, fases R2/R3/R4, `disabled=true` y conexión `pressed` de todo botón habilitado |
| C6 | «¿Confirmas tus órdenes?», boletín ≥5 categorías, crónica anual persistida | **PASS** | Capturas `r1_confirmar_ordenes.png`, `r1_boletin_*.png`, `r1_cronica_1337.png`; harness de boletín/crónica y roundtrip |
| C7 | Guardado multi-slot + autosave por trimestre; carga de saves antiguos con defaults | **PASS** | Harness: 3 slots, autosave en 4 trimestres, roundtrip hash-exact, saves legados con y sin cabecera; capturas guardar/cargar; carga por UI |
| C8 | Ayuda «?» ≥8 claves; Consejero conmutable | **PASS** | `data/context_help.json` (13 claves), botones «?» por pantalla y por ministerio, toggle UI↔State, capturas `r1_ayuda_mapa.png` y `r1_consejero_desactivado.png` |
| C9 | Harness completo verde + smoke MCP exit 0 | **PASS** | Harness `PASS=194 FAIL=0`, `R1_HARNESS_OK`; UI smoke `PASS=180 FAIL=0 CAPTURES=18`; MCP main 30 frames `exit 0`; MCP loop 120 frames `exit 0` |
| C10 | Reglas inmutables: cero arte, TSB intacto, sin REA, sin assets de Koei | **PASS** | Inventario TSB antes/después idéntico (6053 archivos; 0 altas/bajas/cambios); `omg models` todo `none`; jobs sin generación; UI solo nodos planos; sin REA; sin assets importados |

## 2. Preparación y gobierno

- **Plan AG-0:** [`docs/plans/r1_ag0_plan.md`](../plans/r1_ag0_plan.md), redactado antes de codificar, con reparto AG-0…AG-5, contratos, criterios C1–C10, riesgos y mitigaciones. El lead ejecutó AG-0…AG-3 y un revisor independiente cubrió AG-4 (ver §11).
- **Proyecto OMG:** `omg init` ejecutado en `C:\Proyectos\gk2f`; resultado: `Made gk2f a project.`; `ohmygame.json` resultante: `{}`. `omg project list` muestra `gk2f  C:\Proyectos\gk2f`.
- **cwd del servidor MCP `ohmygame` en DSH:** cambiado de `C:\Proyectos` a **`C:\Proyectos\gk2f`** mediante Configuración → MCP → ohmygame → Edit → Working directory, guardado y reconectado; `Tools: 86`. Configuración final persistida en `C:\Users\horac\.dsh\mcp-manager.json`:

  ```json
  {
    "name": "ohmygame",
    "type": "stdio",
    "command": "C:\\Users\\horac\\AppData\\Local\\omg\\bin\\omg.exe",
    "args": ["mcp"],
    "cwd": "C:\\Proyectos\\gk2f",
    "timeout": 180000
  }
  ```

  Se usa el servidor MCP `ohmygame`; **no** se usó el servidor DSH `godot` ajeno a OMG.
- **Proyecto Godot:** `project.godot` en la raíz, `config_version=5`, viewport 1920×1080, main scene `res://scenes/main.tscn`, renderer GL Compatibility, autoloads `State`, `Save`, `Engine`, `UI`. `.godot/` ya está ignorado por `.gitignore` y no se versiona.
- **GDD en el repo:** el usuario dejó los dos GDD y el prompt en `docs/gdd/`; se incluyen íntegros en el commit de gobierno de R1. `README.md` quedó corregido para enlazar los GDD dentro del repo:
  - [GDD del motor](../gdd/GDD_Motor_GK2_Fiel_v1.md)
  - [GDD del content pack TSB-2](../gdd/GDD_TSB2_Sobre_Motor_GK2F_v1.md)
  - [Prompt R1](../gdd/prompt_DSH_GK2F_R1_nucleo_v1.md)
- **Decisiones nuevas:** [D-085](../decisions.md#d-085--núcleo-de-turno-estaciones-pg-y-gating-booleano), [D-086](../decisions.md#d-086--mapa-de-regiones-y-consejo-navegables) y [D-087](../decisions.md#d-087--guardado-multi-slot-autosave-y-compatibilidad-de-saves), con contexto, decisión y consecuencias.

## 3. Arquitectura implementada

### 3.1 Autoloads

| Autoload exigido | Clase / archivo | Responsabilidad |
|---|---|---|
| `State` | `GameState` · `autoload/game_state.gd` | Mundo serializable: año, trimestre, tesoro, prestigio, facción, semilla, dificultad, consejero, facciones, regiones, crónica, notas anuales, gating (`used_orders`, `pg_spent`, `order_log`) y ajustes de PG |
| `Engine` | `TurnEngine` · `autoload/turn_engine.gd` | Loop: `start_new_game`, `begin_turn`, `end_turn`, estaciones/tintes/HUD, PG, gating, RNG sembrado, boletín y crónica |
| `Save` | `SaveManager` · `autoload/save_manager.gd` | JSON versionado en `user://saves/`, slots, autosave, cabeceras, carga compatible y roundtrip |
| `UI` | `UIManager` · `autoload/ui_manager.gd` | Pila de pantallas, HUD persistente, tinte estacional, ayuda contextual, Consejero conmutable |

**Nota técnica verificada:** `Engine` colisiona con la clase nativa de Godot. El autoload se declara literalmente `Engine` y funciona como `/root/Engine`; los scripts lo referencian por ruta tipada (`TurnEngine`), no mediante el identificador global `Engine` (que sigue siendo el nativo). Además, `--script` no carga autoloads, por lo que `tests/run_tests.gd` instancia las cuatro clases reales en `/root` antes de ejecutar los casos. El juego y el UI smoke usan los autoloads reales del proyecto. Detalle en D-085.

### 3.2 Datos

| Archivo | Contenido |
|---|---|
| `data/regions.json` | 12 regiones de muestra de la Europa de 1337 (Bretaña, Normandía, Picardía, Flandes, Brabante, Berry, Borgoña, Savoya, Aquitania, Gascuña, Languedoc, Provenza), 3 facciones de muestra (Francia jugable, Inglaterra, Borgoña), polígonos planos en lienzo 1000×760, etiquetas, adyacencias simétricas, terreno, cultura y Köppen |
| `data/regions.schema.json` | JSON Schema 2020-12 del dataset; el harness valida además simetría, referencias, conectividad, polígonos dentro del lienzo y etiquetas dentro de polígono |
| `data/council_actions.json` | 4 ministerios (Familia R4, Militar R3, Economía R2, Diplomacia R4) con resumen y 16 acciones futuras etiquetadas |
| `data/context_help.json` | 13 contextos (`main_menu`, `new_game`, `world_map`, `council`, `family`, `military`, `economy`, `diplomacy`, `confirm`, `bulletin`, `year_end`, `chronicle`, `save_load`) con título, texto y consejo |
| `data/bulletin_texts.json` | Plantillas data-driven de las 5 categorías mínimas, título de boletín, textos de crónica y aviso de cierre anual |

### 3.3 Pantallas y UI

`ui/kit.gd` define paleta oscura y estilos planos (`StyleBoxFlat`); `ui/map_view.gd` dibuja los polígonos con `draw_colored_polygon`/`draw_polyline` y etiquetas con la fuente por defecto; no hay texturas, sprites, fuentes externas ni assets. `ui/screens/` contiene: `main_menu`, `new_game`, `map_screen`, `council_screen`, `confirm_screen`, `bulletin_screen`, `chronicle_screen`, `save_load_screen` y la base `BaseScreen`.

- **HUD persistente:** `{Estación} {Año} — Tesoro: {n} oro — PG: {disponibles}/{máximo}`; la fila muestra exactamente ese texto, sin marca ni prefijo añadido; botones Mapa, Consejo, Crónica, Guardar, Cargar, Consejero ON/OFF, «?» y Terminar turno.
- **Tinte:** overlay `ColorRect` a pantalla completa con alfa 0,12; Primavera verde, Verano ámbar, Otoño naranja, Invierno azul (constantes en `TurnEngine`).
- **Mapa:** 12 polígonos coloreados por facción; selección con borde dorado; clic por geometría → ficha (nombre, facción, terreno/cultura/clima, adyacentes y tesoro solo si es propia). Panel del gobernante con placeholder de iniciales `FV`; sin arte.
- **Consejo:** pestañas funcionales de los 4 ministerios; cada acción futura es un `Button` realmente deshabilitado, con «Deshabilitada en R1» y fase visible; «?» general y por ministerio.
- **Confirmación:** título exacto «¿Confirmas tus órdenes?», registro de órdenes del trimestre (vacío en R1 porque no hay órdenes jugables), Corregir/Confirmar.
- **Boletín:** siempre 5 categorías —Ingresos y gastos, Apoyo, Acciones, Corte, Eventos—; al cerrar el año ofrece «Ver crónica del año 1337».
- **Crónica:** título «Crónica del año 1337» al cierre; histórico persistido y pestaña Crónica; estado vacío explícito si aún no hay años.
- **Guardar/Cargar:** 3 ranuras manuales + autosave, metadatos de cabecera, estados vacíos, feedback; el autosave se muestra como automático.

## 4. Verificación por criterio

### C1 — Proyecto Godot + OMG registrado

- `project.godot` raíz con `config_version=5`, viewport 1920×1080, main scene `res://scenes/main.tscn` y autoloads declarados.
- `ohmygame.json` raíz `{}`; `omg project list` incluye `gk2f`; `omg godot status`:

  ```text
  Godot 4.7.2.stable: C:\Godot\Godot_v4.7.2-stable_win64_console.exe
  Web templates: Godot's own if it has them; the export downloads them otherwise.
  ```

- `omg doctor` (exit 0): Engine `0.0.0-beta.6.4`, plugin `godot 0.1.5`, Godot `4.7.2.stable`, sin problemas. Log en [`evidence/r1/omg_doctor.txt`](evidence/r1/omg_doctor.txt).
- Smoke MCP sobre la escena principal: `Ran 30 frames with no errors (exit 0).` [`mcp_godot_run_main.log`](evidence/r1/mcp_godot_run_main.log).

### C2 — M-01/M-02/M-03

- **M-01 estaciones:** `get_season_name(1..4)` = Primavera, Verano, Otoño, Invierno; 4 trimestres → año; 4 tintes RGBA distintos con alfa 0,12; HUD exacto en las 4 estaciones.
- **M-02 gating:** `issue_order(order_id, pg_cost, label)` marca flag booleano por orden/trimestre y consume PG; una segunda emisión en el mismo trimestre es rechazada; tras `end_turn()`/`begin_turn()` la misma orden vuelve a estar disponible. No existe pool de acción separado: el presupuesto es `get_pg_remaining()` contra `get_pg_max()`.
- **M-03 PG:** `PG = 30 + floor(prestigio / 10) + bonus − penalizaciones`; harness comprueba `PG(0)=30`, `PG(79)=37`, `PG(80)=38`, `PG(123)=42`, `PG(80,+5,−2)=41`; con estado inicial 38/38; una orden de coste 7 deja 31/38 y el HUD lo refleja.
- Los anteriores son cálculos y API de núcleo; no se implementaron órdenes económicas/militares/etc. (véase §8).

### C3 — HUD exacto en las 4 estaciones

Cinco aserciones independientes: harness (texto exacto por trimestre), UI smoke (texto exacto del `HUDLabel` tras cada avance) y capturas 1920×1080:

| Estación | Texto exacto HUD | Captura |
|---|---|---|
| Primavera | `Primavera 1337 — Tesoro: 8000 oro — PG: 38/38` | `r1_season_1_primavera_1337.png` |
| Verano | `Verano 1337 — Tesoro: 8000 oro — PG: 38/38` | `r1_season_2_verano_1337.png` |
| Otoño | `Otoño 1337 — Tesoro: 8000 oro — PG: 38/38` | `r1_season_3_otono_1337.png` |
| Invierno | `Invierno 1337 — Tesoro: 8000 oro — PG: 38/38` | `r1_season_4_invierno_1337.png` |

La fila del HUD contiene únicamente el texto exigido: la marca «GK2F» que se anteponía al `HUDLabel` fue retirada tras la auditoría AG-4 y las 18 capturas se regeneraron; los hashes de §6 corresponden a esa corrida final.

### C4 — Mapa de 12 regiones

- Harness: 12 regiones, 3 facciones, ids únicos, campos requeridos, polígonos dentro de 1000×760, adyacencias simétricas y sin auto-referencias, referencias válidas, grafo conexo, `label_pos` dentro del polígono, schema presente.
- UI smoke: instancia real del mapa; **clic por geometría** (evento de ratón entregado a `MapView._gui_input`) en Aquitania (Inglaterra) y Berry (Francia). Verifica panel: `Berry`, `Facción: Francia`, tesoro propio `8000 oro` visible; en Aquitania el tesoro queda oculto. Captura con región seleccionada y borde dorado.
- El mapa usa regiones de **muestra** originales (no el dataset completo ni assets de TSB).

### C5 — Consejo navegable y cero botones muertos

- UI smoke pulsa las 4 pestañas y verifica que cada ministerio muestra su título, su lista de acciones y que todas las acciones listadas están `disabled=true`, contienen «Deshabilitada en R1» y la fase esperada (R4 Familia, R3 Militar, R2 Economía, R4 Diplomacia).
- Auditoría automática `_audit_enabled_buttons()` en cada pantalla y en el HUD: todo `Button` habilitado tiene al menos una conexión en `pressed` (0 botones muertos). Las acciones futuras están deshabilitadas y tienen etiqueta visible; el resto de botones tiene handler y feedback.
- La hoja de ruta lateral y el texto de cada ministerio indican que R1 no ejecuta esas órdenes. Capturas `r1_consejo_familia.png`, `r1_consejo_militar.png`, `r1_consejo_economia.png`, `r1_consejo_diplomacia.png`.

### C6 — Confirmación, boletín y crónica

- UI smoke recorre `HudEndTurnButton` → `ConfirmScreen`; verifica `ConfirmTitle == "¿Confirmas tus órdenes?"` y registro vacío; prueba `Corregir` (no avanza trimestre) y luego confirma de verdad.
- `end_turn()` produce 5 categorías con texto no vacío desde `data/bulletin_texts.json`; UI smoke verifica que las 5 se muestran; harness verifica >=5 categorías, 4 notas estacionales + resumen en la crónica y `state.chronicle` persistido.
- Capturas: `r1_confirmar_ordenes.png`, `r1_boletin_trimestral.png`, `r1_boletin_anual.png`, `r1_cronica_1337.png`, `r1_mapa_ano_2_primavera_1338.png`.

### C7 — Guardado

El harness cubre:

- 3 ranuras manuales con tesoros distintos (1111 / 2222 / 3333) y carga selectiva correcta.
- Autosave tras **cada** uno de los 4 trimestres; existe archivo, `autosaved=true`, cabecera con versión, semilla, facción, año y trimestre actuales; se puede cargar y restaura año 1338 / Primavera.
- Roundtrip `save→load` con orden emitida, tesoro/prestigio modificados, notas anuales: JSON canónico y SHA-256 del estado **idénticos** antes/después; flags y registro de orden restaurados.
- Save legado `version: 0` sin `chronicle`, `advisor_enabled`, `annual_notes`, `used_orders`, `pg_spent`, `order_log`, `pg_bonus`, `pg_penalties` ni `difficulty`: carga con `chronicle=[]`, `advisor_enabled=true` (State y UI), gating limpio, `pg_spent=0`, `annual_notes=[]`, dificultad principiante; los datos presentes (trimestre 2, tesoro 7000, prestigio 95) se conservan y PG se recalcula a 39.
- Save legado **sin cabecera** (el JSON es directamente el estado): `_read_header()` sintetiza una cabecera v0 y el harness comprueba que aparece en `get_save_slots()` (versión 0, año 1337, trimestre 3) y que carga con defaults, tesoro 6000 y PG 40.
- UI smoke guarda mediante los botones en las 3 ranuras, comprueba feedback y metadatos, abre Cargar, carga Ranura 2 tras alterar el estado en memoria (restaura 1338/8000) y carga autosave; la crónica 1337 sigue accesible tras cargar.
- Capturas: `r1_guardar_partida.png`, `r1_cargar_partida.png`.

### C8 — Ayuda y Consejero

- `data/context_help.json` tiene 13 claves; el harness exige las 8 mínimas (`main_menu`, `world_map`, `council`, `family`, `military`, `economy`, `diplomacy`, `year_end`) y que cada una tenga título, texto y consejo.
- UI smoke abre y comprueba el overlay «?» en `main_menu`, `world_map`, `council`, los 4 ministerios y `year_end`, verificando contexto, título y texto contra `context_help.json`; captura `r1_ayuda_mapa.png`.
- Consejero activo por defecto en principiante; `UI.advisor_enabled` y `State.advisor_enabled` se sincronizan al conmutar; al desactivar desaparece el panel de la pantalla actual y el botón del HUD muestra `Consejero: OFF`; al reactivar reaparece. Se prueba también persistencia a través de save/load y reset en nueva partida. Captura `r1_consejero_desactivado.png`.

### C9 — Pruebas y MCP

Ver §5. Resumen: harness **194 PASS / 0 FAIL**, UI smoke **180 PASS / 0 FAIL / 18 capturas**, dos MCP `godot_run` exit 0. Todos los logs se revisaron buscando `SCRIPT ERROR`, `ERROR:` y `WARNING:` sin coincidencias en la corrida final de UI/harness.

### C10 — Reglas inmutables

Ver §7.

## 5. Ejecuciones y logs

### 5.1 Harness headless

```powershell
& 'C:\Godot\Godot_v4.7.2-stable_win64_console.exe' --headless --path 'C:\Proyectos\gk2f' --script res://tests/run_tests.gd
```

Resultado final:

```text
=== R1 HARNESS SUMMARY ===
PASS=194 FAIL=0
R1_HARNESS_OK
```

Log íntegro: [`evidence/r1/harness.log`](evidence/r1/harness.log). El harness cubre contratos de proyecto y datos, estaciones/HUD/tintes, PG, gating, roundtrip hash-exact, multi-slot + autosave, crónica + save legado y ayuda/Consejero.

### 5.2 Smoke MCP — escena principal

Herramienta DSH `mcp__ohmygame__godot_run` (servidor `ohmygame`, OMG `0.0.0-beta.6.4`, cwd `C:\Proyectos\gk2f`), `frames: 30`:

```text
Ran 30 frames with no errors (exit 0).
Output:
Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org
```

Log: [`evidence/r1/mcp_godot_run_main.log`](evidence/r1/mcp_godot_run_main.log).

### 5.3 Smoke MCP — un año simulado sin UI

Herramienta DSH `mcp__ohmygame__godot_run` con `scene: res://tests/loop_smoke.tscn`, `frames: 120`:

```text
Ran 120 frames with no errors (exit 0).
Output:
Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org

LOOP_SMOKE initial_hud=Primavera 1337 — Tesoro: 8000 oro — PG: 38/38
LOOP_SMOKE turn_1 resolved=Primavera 1337 next=Verano 1337 year_ended=false chronicle=0 autosaved=true
LOOP_SMOKE turn_2 resolved=Verano 1337 next=Otoño 1337 year_ended=false chronicle=0 autosaved=true
LOOP_SMOKE turn_3 resolved=Otoño 1337 next=Invierno 1337 year_ended=false chronicle=0 autosaved=true
LOOP_SMOKE turn_4 resolved=Invierno 1337 next=Primavera 1338 year_ended=true chronicle=1 autosaved=true
GK2F_R1_LOOP_SMOKE_OK year=1338 quarter=1 chronicle=1 hud=Primavera 1338 — Tesoro: 8000 oro — PG: 38/38 state_sha256=8966f26eee7cc09f157d27b7d9d3568c70e261c231c58dbaf46522616403d2cd
```

Log: [`evidence/r1/mcp_godot_run_loop.log`](evidence/r1/mcp_godot_run_loop.log). `omg jobs` muestra los cuatro `godot_run` de R1 (dos corridas por escena, antes y después de las correcciones AG-4) como `succeeded`, todos con el mismo hash de estado en el loop; no hay ningún job de generación.

### 5.4 UI smoke y capturas

```powershell
& 'C:\Godot\Godot_v4.7.2-stable_win64_console.exe' --path 'C:\Proyectos\gk2f' --resolution 640x360 res://tests/ui_smoke.tscn
```

- Renderiza la escena real `res://scenes/main.tscn` con sus autoloads dentro de un `SubViewport` de **1920×1080** y captura su textura de viewport (sin postproceso) para que el tamaño sea exacto independientemente de la ventana anfitriona.
- Al inicio llama a `Save.clear_all_saves()` para partir de `user://saves` limpio; solo afecta a la carpeta de usuario del proyecto, no a la evidencia.
- Recorrido: main → ayuda → Cargar vacío → nueva partida → mapa → ayuda → Consejero ON/OFF → clic de regiones → Consejo ×4 → Confirmar/Corregir/Confirmar → 4 trimestres → Boletín trimestral → Boletín anual → Crónica 1337 → mapa Primavera 1338 → guardar en 3 ranuras → cargar (pantalla) → cargar Ranura 2 → crónica persistida → cargar autosave.
- Resultado:

  ```text
  === UI SMOKE SUMMARY ===
  PASS=180 FAIL=0 CAPTURES=18
  GK2F_R1_UI_SMOKE_OK captures=18
  ```

- Log íntegro: [`evidence/r1/ui_smoke.log`](evidence/r1/ui_smoke.log); cero `ERROR`, `SCRIPT ERROR`, `WARNING` o `FAIL` en la corrida final.
- **Nota de reproducción:** el smoke escribe las capturas en `docs/qa/evidence/r1/` y sobrescribe las versionadas. En un clon, 16 de 18 coinciden byte a byte; `r1_guardar_partida.png` y `r1_cargar_partida.png` cambian porque muestran la hora de guardado. Para no ensuciar el árbol, ejecutarlo en una copia temporal o restaurar después con `git checkout -- docs/qa/evidence/r1`; los hashes de referencia son los de §6.

### 5.5 Clon limpio

Se probó una copia limpia sin `.godot/` ni `.git` tras las correcciones AG-4: la importación headless inicial (`--editor --headless --import --quit`) generó la caché de clases; luego el harness dio `PASS=194 FAIL=0` (exit 0), el loop smoke dio `exit 0` con el mismo `state_sha256=8966f26e…`, sin errores de script y sin `.import` en la evidencia. En un clon nuevo hay que ejecutar esa importación una vez antes de los tests; está documentado en README y en el anexo KIMI. `.godot/` no se versiona; los `.uid` de todos los scripts, incluidos los de `tests/`, sí están versionados, de modo que la importación no deja archivos sin seguimiento (solo `.godot/`, ignorado). Log: [`evidence/r1/clean_copy_check.log`](evidence/r1/clean_copy_check.log).

## 6. Capturas 1920×1080 y SHA-256

Las 18 capturas están en `docs/qa/evidence/r1/`; todas miden **1920×1080**. Manifiesto legible por máquina: [`capture_manifest.json`](evidence/r1/capture_manifest.json); sumas estándar: [`SHA256SUMS`](evidence/r1/SHA256SUMS).

| Archivo | Contenido | SHA-256 |
|---|---|---|
| `r1_ayuda_mapa.png` | Ayuda contextual «?» — clave world_map | `544ad85eec146c48a8c9288135436250c420f0aceb61d9dea5bdc9cd8a51f4e7` |
| `r1_boletin_anual.png` | Boletín del cuarto trimestre — cierre del año 1337 y acceso a la crónica | `7e18b8949d9a5a23b8c9a1dea0a4fee9bc9c1ec5782fc53544baaddfb86c46ec` |
| `r1_boletin_trimestral.png` | Boletín trimestral de Primavera 1337 — cinco categorías y autosave actualizado | `9abff77b823612b477fbedd9562d804c12f0219be0f75bf59459e59cd9d7e8c7` |
| `r1_cargar_partida.png` | Cargar partida — 3 ranuras manuales y autosave habilitados | `d861808a46946f0341b6f91958909cdc593a32ddf491b0b15933dc340ef61dbe` |
| `r1_confirmar_ordenes.png` | «¿Confirmas tus órdenes?» — registro del trimestre y botones Corregir/Confirmar | `4535afa912cb2fb064813ff1d49ec60f35a571e884bab165f38fa38785668ac2` |
| `r1_consejero_desactivado.png` | Mapa — Consejero desactivado desde el HUD: panel oculto y Consejero: OFF | `705bdf453bc3f2435a30fc0eb95766df12101f3be68c0cb50914addfa0d9dd72` |
| `r1_consejo_diplomacia.png` | Consejo — ministerio Diplomacia: acciones futuras R4 deshabilitadas | `c58e52be3149e5379477a51e410ea2bf6db1d166ec836c7509298c03fb3a1800` |
| `r1_consejo_economia.png` | Consejo — ministerio Economía: acciones futuras R2 deshabilitadas | `a89aad240f8648d95b8511b70f3e5b7f1faf11c1bc7a5789286f258c8c940489` |
| `r1_consejo_familia.png` | Consejo — ministerio Familia: acciones futuras R4 deshabilitadas y ayuda del ministerio | `a6b716b05cf007f498751b0660b64e659f3a1bf5046f1ea67a3e32760a43fb7d` |
| `r1_consejo_militar.png` | Consejo — ministerio Militar: acciones futuras R3 deshabilitadas | `59f2d7c223a37412552c591f8b76763692e0bc2a26f72f02c93ad15bf4cc2c45` |
| `r1_cronica_1337.png` | Crónica del año 1337 — histórico persistido de las cuatro estaciones y resumen | `2ffe0391eb3a9535db4a09f5af8d8e79c7add40982a7fc7fe9b5231d5863b9ac` |
| `r1_guardar_partida.png` | Guardar partida — ranuras 1–3 con metadatos y autosave automático | `00eefc684488c276c203867af298db01034c99a4fc90983fdba6f5d314744441` |
| `r1_mapa_ano_2_primavera_1338.png` | Mapa — año 2, Primavera 1338, tras cerrar la crónica | `40cef50e229044645118fccc483fe2f171bd52d57069f1127b332bb81e6bea4f` |
| `r1_mapa_region_seleccionada.png` | Mapa — clic en Berry (Francia): ficha lateral con facción, terreno, adyacentes y tesoro propio | `db8c8c53490e93e2c8fed1e0fe0f73b4f163acc921d0721a8cbbdf34f7856707` |
| `r1_season_1_primavera_1337.png` | Mapa del reino — Primavera 1337 — HUD exacto y tinte de primavera | `ca67a7f4c5e3a0e8ad1d527cf0081d4ae6ce24ad25121eedb32f6c4ec0ddd7a8` |
| `r1_season_2_verano_1337.png` | Mapa del reino — Verano 1337 — HUD exacto y tinte de verano | `ffcd96acbee42a429e5a6259e1a323504dec8976064ab7172fd206cd3e97ddee` |
| `r1_season_3_otono_1337.png` | Mapa del reino — Otoño 1337 — HUD exacto y tinte de otoño | `f68a16cbd68621e5ac903e2c7257a6c72f04721b5481189c7b88bf0c35520e66` |
| `r1_season_4_invierno_1337.png` | Mapa del reino — Invierno 1337 — HUD exacto y tinte de invierno | `526bb567e78e682f249d0278f61660a63e1d84ca49c9b4f812398117bde4570c` |

## 7. C10 — Reglas inmutables

- **TSB intacto:** inventario antes/después (ruta, tamaño, `LastWriteTimeUtc`):
  - Antes: 6053 archivos, 2 571 107 754 bytes.
  - Después: 6053 archivos, 2 571 107 754 bytes.
  - Altas 0, bajas 0, cambios 0; `.git` ausente; `git status` devuelve «not a git repository». No se inicializó Git en TSB.
  - Log: [`evidence/r1/c10_tsb_integrity_check.txt`](evidence/r1/c10_tsb_integrity_check.txt). No se tomaron hashes de contenido en la línea base; no se afirma comparación byte a byte.
- **Cero arte generado/importado:** no se invocaron `gen_image`, `gen_video`, `gen_audio`, `gen_3d`, `canvas_gen`, `canvas_edit`, `canvas_import`, `share_publish` ni herramientas equivalentes. No hay llamadas a esas herramientas en el código `.gd`. `omg models` devuelve `none` en image/video/3d/audio. `omg jobs` solo contiene `status`, `project_init`, `godot_status`, `godot_run`, `models`, `doctor`, etc.; el job de generación no existe. `omg status` final con cwd `C:\Proyectos\gk2f`: `Jobs running: 0`. Evidencias: [`omg_models.txt`](evidence/r1/omg_models.txt), [`omg_jobs.txt`](evidence/r1/omg_jobs.txt), [`omg_status_final.txt`](evidence/r1/omg_status_final.txt).
- **UI sin arte:** `ui/kit.gd`, `ui/map_view.gd` y las pantallas usan solo controles planos, `StyleBoxFlat`, `ColorRect`, `Label`, `Button`, `LineEdit`, `draw_colored_polygon`/`draw_polyline` y la fuente por defecto. No hay `.png/.webp/.svg/.wav/.ogg/.mp3/.glb/.ttf` fuera de `docs/qa/evidence/` (capturas QA) ni assets importados de TSB.
- **Sin REA:** no se leyó, copió, modificó ni publicó `REA_GK2_report.md`; no hay copia en el repositorio.
- **Sin sistemas R2–R4 jugables:** no hay economía, mercado, reclutamiento, ejércitos, movimiento, familia, diplomacia ni IA jugables. Las acciones del Consejo están deshabilitadas con su fase. El fixture `gk2f_smoke` de R0 es evidencia histórica, no código de juego.
- **Originalidad:** los GDD incluidos en `docs/gdd/` son la especificación autorizada que el usuario colocó en el repo; no son assets de Koei. Datos, textos, nombres de UI y polígonos de muestra fueron creados para R1.
- **Godot y OMG:** `C:\Godot` no fue modificado; solo se ejecutó el binario. OMG y su plugin se usaron como herramientas; no se actualizó ni reinstaló OMG.

## 8. Desviaciones, límites y notas de fidelidad

- **Sin desviaciones funcionales de alcance R1:** M-01/M-02/M-03, M-04 (estructura navegable), M-13 a nivel de datos, M-17 y M-18 se implementan según el prompt. No se editó el GDD del motor porque no se detectó una desviación de especificación que lo requiera; las decisiones de implementación y límites R1 quedan registrados en D-085–D-087 y en esta sección.
- **Nota técnica de nombre `Engine`:** tratada en D-085; el autoload exigido existe con ese nombre en `/root/Engine` y funciona, pero el acceso directo por el identificador global choca con la clase nativa de Godot. Es una restricción de la plataforma, no un cambio de mecánica.
- **Acciones del Consejo:** todas deshabilitadas en R1; por tanto el registro de «¿Confirmas tus órdenes?» queda vacío y el jugador confirma un trimestre sin órdenes. La API de gating/PG está implementada y cubierta por harness para que R2–R4 la usen.
- **Datos de muestra:** 12 regiones, 3 facciones de muestra; no se importó el dataset de ~60 regiones, personajes, retratos, unidades, audio ni eventos de TSB. El trasvase con manifiesto queda para R2–R3.
- **Localización:** la UI y los textos de R1 están en español; la capa bilingüe `data/text/` y el resto de sistemas del GDD completo quedan fuera del alcance de R1.
- **Mapa:** los polígonos se dibujan directamente con API 2D de Godot (`MapView._draw`) en lugar de instanciar nodos `Polygon2D`; son formas planas, data-driven y sin sprites, que es lo que exige el prompt.
- **Guardado:** `SAVE_VERSION = 1`; la compatibilidad de versiones anteriores se implementa con defaults (probada con versión 0, con cabecera y sin ella). La verificación de integridad criptográfica de saves no está activa en producción; el hash canónico se usa como contrato de roundtrip en QA.
- **Dificultad:** R1 arranca en dificultad principiante, con Consejero activo por defecto; no hay selector de otras dificultades en R1.
- **`.godot/` en clones nuevos:** Godot necesita una importación inicial para registrar los `class_name`; está documentado y probado. No se versiona `.godot/`.

## 9. Pendientes de acción humana

**Para cerrar R1: ninguno.** No hay pasos simulados ni GUI pendiente. El editor no requiere configuración humana para ejecutar el juego ni los tests; el servidor MCP ya está apuntando al proyecto.

**Notas no bloqueantes para fases siguientes:**

1. El servidor MCP `ohmygame` quedó deliberadamente con `cwd = C:\Proyectos\gk2f` (proyecto de esta fase), según el prompt; restaurar a `C:\Proyectos` solo si otra fase lo requiere.
2. R2 deberá sustituir los datos de muestra por el content pack y comenzar a habilitar acciones del Consejo solo cuando tengan lógica y prueba; R3/R4 harán lo propio con Militar/Familia/Diplomacia.
3. Antes de R2 conviene decidir la estrategia de localización (`data/text/`) y el pipeline de validación de schemas de todos los datasets.
4. No hay que ejecutar `git` ni escribir en TSB; sigue sin `.git`. Si el usuario desea un `git status` literal para TSB, deberá decidirlo fuera de este alcance.

## 10. Índice de evidencia

Directorio: [`docs/qa/evidence/r1/`](evidence/r1/).

| Archivo | Contenido |
|---|---|
| `harness.log` | Salida completa del harness headless: `PASS=194 FAIL=0`, `R1_HARNESS_OK` |
| `ui_smoke.log` | Salida completa del recorrido UI: `PASS=180 FAIL=0 CAPTURES=18` |
| `clean_copy_check.log` | Verificación en copia limpia sin `.godot/` ni `.git`: importación, harness 194/0, loop smoke y ausencia de `.import` en evidencia |
| `mcp_godot_run_main.log` | Resultado del `godot_run` MCP de 30 frames sobre la escena principal |
| `mcp_godot_run_loop.log` | Resultado del `godot_run` MCP de la escena de loop, un año simulado |
| `omg_doctor.txt`, `omg_godot_status.txt`, `omg_plugin_list.txt`, `omg_mcp_clients.txt` | Diagnóstico del entorno OMG/Godot/MCP tras R1 |
| `omg_jobs.txt`, `omg_models.txt` | Jobs registrados (solo lectura/ejecución Godot; sin generación) y modelos disponibles (`none`) |
| `omg_status_final.txt` | `omg status` final desde `C:\Proyectos\gk2f`: `Jobs running: 0` |
| `c10_tsb_integrity_check.txt` | Inventario TSB antes/después y salida de `git status` |
| `capture_manifest.json`, `SHA256SUMS` | Manifiesto de las 18 capturas (dimensiones, bytes, descripción, SHA-256) y sumas estándar |
| `r1_*.png` (18) | Capturas 1920×1080 listadas en §6 |

## 11. Auditoría independiente AG-4

El subagente revisor `ag4-qa` realizó una auditoría **solo lectura** el 2026-12-28 (America/Mexico_City), antes de las correcciones de cierre. No modificó, creó ni borró archivos del repositorio ni de la evidencia; ejecutó Godot sobre una copia temporal propia, reprodujo el harness de entonces (`184 PASS / 0 FAIL`, byte-idéntico a la referencia) y equivalentes CLI de la escena principal y del loop (`exit 0`). Veredicto: **C1–C10 PASS, sin bloqueantes**. No re-ejecutó el UI smoke ni el MCP real por instrucción de solo lectura; revisó el log (idéntico a la referencia), el código de las aserciones y las 18 capturas visualmente.

| Criterio | Veredicto AG-4 | Comprobación independiente principal |
|---|---|---|
| C1 | **PASS** | `project.godot` (`config_version=5`, 1920×1080, main scene, 4 autoloads), `ohmygame.json={}`, registro OMG, Godot 4.7.2 real |
| C2 | **PASS** | Fórmula PG `30+floor(prestigio/10)+bonus−penas`; `begin_turn` limpia flags/gasto/registro; `issue_order` marca flag y rechaza repetición; 4 estaciones y 4 tintes α=0.12; harness reproducido |
| C3 | **PASS** | Texto exacto del `HUDLabel` y tintes distintos en las 4 capturas; verificado también visualmente |
| C4 | **PASS** | 12 regiones, 3 facciones, adyacencias simétricas, grafo conexo, `label_pos` dentro del polígono, schema; clic por geometría y ficha de Berry; tesoro oculto en Aquitania; placeholder «FV» |
| C5 | **PASS** | 4 ministerios, 16 acciones futuras `disabled=true` con «Deshabilitada en R1» y fase; revisión manual de handlers de todos los botones habilitados |
| C6 | **PASS** | «¿Confirmas tus órdenes?», Corregir/Confirmar; boletín con 5 categorías; «Crónica del año 1337» con 4 notas + resumen persistida y mostrada |
| C7 | **PASS** | 3 slots, autosave en los 4 trimestres con cabecera, roundtrip hash-exact, save legado v0 con defaults; UI guarda/carga 4 ranuras |
| C8 | **PASS** | 13 claves de ayuda (8 mínimas), «?» por pantalla/ministerio, Consejero conmutable, sincronizado y persistido |
| C9 | **PASS** | Harness reproducido; loop smoke y escena principal CLI `exit 0`; `ui_smoke.log` idéntico a la referencia; sin `ERROR`/`SCRIPT ERROR`/`WARNING`; logs MCP y `omg_jobs` corroboran |
| C10 | **PASS** | Inventario TSB actual coincide con la línea base (6053 archivos, 2 571 107 754 bytes, sin cambios ni `.git`); sin assets ni arte; `omg models` = none; jobs sin generación; sin REA en el árbol |

### Hallazgos y resolución

| # | Severidad | Hallazgo AG-4 | Resolución en el cierre |
|---|---|---|---|
| 1 | MAYOR | El commit y el tag `gk2f-r1` aún no existían cuando se anunciaban como entregables. | **Resuelto:** commit de R1 y tag anotado `gk2f-r1` creados sobre el árbol final; árbol limpio y tag remoto verificados tras la publicación. |
| 2 | MENOR | La fila del HUD anteponía la marca «GK2F» al `HUDLabel` (el texto del `HUDLabel` sí era exacto). | **Resuelto:** se retiró la etiqueta de marca de la fila en `autoload/ui_manager.gd`; las 18 capturas se regeneraron y el HUD visible empieza exactamente por «Primavera 1337 — …». UI smoke 180/180; manifest y hashes actualizados. |
| 3 | MENOR | D-085 redactaba `PG: {usados}/{máximo}`; el código muestra PG disponibles/máximo (31/38 tras gastar 7). | **Resuelto:** D-085 corregido a `{disponibles}/{máximo}` y precisado; §3.3 del reporte alineado. |
| 4 | MENOR | Un save legado sin cabecera cargaba, pero `_read_header()` lo ignoraba y no se listaba en la UI. | **Resuelto:** `_read_header()` sintetiza cabecera v0 para saves sin cabecera; el harness añade 10 comprobaciones (listado, versión, año, trimestre, carga y defaults). Fixtures con y sin cabecera. |
| 5 | OBSERVACIÓN | El mapa lee polígonos/colores de `regions.json` y la ficha de `State`; nombre del gobernante e iniciales fijos. | **Aceptado para R1:** solo Francia es jugable y nadie cambia dueños; unificar fuente y gobernante por datos en R2. |
| 6 | OBSERVACIÓN | El UI smoke emite `pressed.emit()` y llama `MapView._gui_input()` directamente; no ejercita un clic real de ventana. | **Límite declarado** de la automatización; el clic del mapa sí usa un `InputEventMouseButton` sobre el `Control`. Handlers revisados por el auditor; pendiente prueba manual de ventana en R2. |
| 7 | OBSERVACIÓN | RNG sembrado sin estado persistido: al cargar se re-siembra con la semilla inicial. | **Aceptado para R1:** no se consume RNG; persistir el estado del RNG en R2+. |
| 8 | OBSERVACIÓN | En R1 no hay órdenes ejecutables: registro de confirmación vacío y HUD siempre 38/38. | **Declarado** en §8 y D-085; gating/PG se ejercitan por API y harness, coherente con el alcance. |
| 9 | OBSERVACIÓN | `omg_jobs.txt` contiene un `jobs_list` en curso (la propia consulta). | **Aclarado:** no es generación; se añade [`omg_status_final.txt`](evidence/r1/omg_status_final.txt) con `Jobs running: 0` desde `C:\Proyectos\gk2f`. `omg_jobs.txt` se conserva sin retoques. |

### Re-verificación tras las correcciones

- Harness headless: **`PASS=194 FAIL=0`**, `R1_HARNESS_OK`, exit 0, sin `SCRIPT ERROR`/`ERROR:`/`FAIL:` — log [`evidence/r1/harness.log`](evidence/r1/harness.log).
- UI smoke: **`PASS=180 FAIL=0 CAPTURES=18`**, sin `ERROR`/`WARNING`/`FAIL`; 18 capturas 1920×1080 regeneradas (HUD sin marca) y revisadas visualmente — log [`evidence/r1/ui_smoke.log`](evidence/r1/ui_smoke.log), hashes en §6.
- MCP `godot_run` (cwd `C:\Proyectos\gk2f`): escena principal 30 frames `exit 0`; loop 120 frames `exit 0` con `state_sha256=8966f26e…` sin cambios — logs [`mcp_godot_run_main.log`](evidence/r1/mcp_godot_run_main.log) y [`mcp_godot_run_loop.log`](evidence/r1/mcp_godot_run_loop.log).
- Copia limpia sin `.godot/` ni `.git`: importación `exit 0`, harness 194/0, loop `exit 0`, sin `.import` en evidencia — [`clean_copy_check.log`](evidence/r1/clean_copy_check.log).
- `omg status` final con cwd del proyecto: `Jobs running: 0` — [`omg_status_final.txt`](evidence/r1/omg_status_final.txt).

### Riesgos residuales y no verificado

- TSB se acreditó por inventario (ruta, tamaño, mtime), no por hash de contenido; la línea base es anterior al primer archivo R1.
- La no lectura/publicación de REA es una declaración del proceso; no hay artefacto REA en el árbol.
- AG-4 no verificó años múltiples (>2), saves corruptos ni clic real de ventana; la copia limpia la verificó el lead tras las correcciones.
- Para R2+: unificar la fuente de datos del mapa y de la ficha, pasar el gobernante a datos, persistir el estado del RNG y añadir una prueba de interacción real de ventana.

## 12. Anexo — Texto exacto para verificación externa (KIMI)

```text
KIMI: verifica externamente la Fase R1 (Núcleo) de GK2F.

Repositorio público: https://github.com/horaciomartinez-svg/gk2f
Tag a verificar: gk2f-r1 (rama main). Base R0: tag gk2f-r0.
Reporte principal: docs/qa/r1_report.md
Evidencia: docs/qa/evidence/r1/ (harness.log, ui_smoke.log, clean_copy_check.log, logs MCP, 18 capturas 1920x1080, capture_manifest.json, SHA256SUMS, c10, omg_models, omg_jobs, omg_status_final).
Especificación autorizada: docs/gdd/GDD_Motor_GK2_Fiel_v1.md, docs/gdd/GDD_TSB2_Sobre_Motor_GK2F_v1.md, docs/gdd/prompt_DSH_GK2F_R1_nucleo_v1.md. No leas, copies ni publiques REA_GK2_report.md.

Entorno: Windows 11 x64; Godot 4.7.2.stable en C:\Godot (no modificar); OMG 0.0.0-beta.6.4 con plugin oficial godot 0.1.5; servidor MCP ohmygame (stdio, C:\Users\horac\AppData\Local\omg\bin\omg.exe mcp) con cwd C:\Proyectos\gk2f en DSH. No uses el servidor MCP godot ajeno a OMG.

Qué se declara:
1. C1 PASS: proyecto Godot en la raíz (project.godot config_version=5, 1920x1080, main scene res://scenes/main.tscn, autoloads State/Save/Engine/UI), ohmygame.json={} y proyecto gk2f registrado en OMG; smoke MCP de la escena principal: 30 frames, exit 0.
2. C2 PASS: M-01 estaciones Primavera/Verano/Otoño/Invierno con 4 tintes RGBA distintos (alfa 0.12); M-02 gating booleano por orden/trimestre con consumo de PG y sin pool de acción separado; M-03 PG=30+floor(prestigio/10)+bonus-penalizaciones (probado con 0, 79, 80, 123, +5/-2). HUD exacto en las 4 estaciones: "{Estación} 1337 — Tesoro: 8000 oro — PG: 38/38". El numerador del HUD son los PG disponibles/maximo (31/38 tras gastar 7); la fila del HUD muestra solo ese texto, sin marca ni prefijo.
3. C3 PASS: 4 capturas de las 4 estaciones con HUD exacto y tinte; aserciones de texto en harness y UI smoke.
4. C4 PASS: data/regions.json + data/regions.schema.json con 12 regiones de muestra data-driven, adyacencias simétricas, polígonos planos coloreados por facción; clic por geometría en UI smoke actualiza panel lateral con nombre, facción, terreno y tesoro solo en región propia; captura de Berry seleccionada.
5. C5 PASS: Consejo con 4 ministerios navegables (Familia, Militar, Economía, Diplomacia); todas las acciones futuras están disabled=true, muestran "Deshabilitada en R1" y fase R2/R3/R4; auditoría automática: cero botones habilitados sin handler pressed; 4 capturas.
6. C6 PASS: pantalla "¿Confirmas tus órdenes?" (Corregir/Confirmar), boletín con 5 categorías (Ingresos y gastos, Apoyo, Acciones, Corte, Eventos) desde plantillas JSON, crónica anual persistida y pantalla "Crónica del año 1337" con 4 notas estacionales y resumen; capturas y tests.
7. C7 PASS: guardado JSON versionado (SAVE_VERSION=1) en user://saves/ con slot_1, slot_2, slot_3 y autosave tras cada end_turn; roundtrip save→load con JSON canónico y SHA-256 idénticos; save legado versión 0 sin chronicle/advisor/gating carga con defaults (chronicle=[], advisor=true, flags limpios); los saves legados sin cabecera también se listan (cabecera v0 sintetizada) y cargan; UI guarda y carga las 4 ranuras.
8. C8 PASS: 13 claves en data/context_help.json (8 mínimas exigidas), botón "?" por pantalla y por ministerio; Consejero conmutable desde HUD, default true en principiante, sincronizado con State y persistido en save/load; capturas de ayuda y de Consejero OFF.
9. C9 PASS: harness headless con Godot --script: PASS=194 FAIL=0 R1_HARNESS_OK; UI smoke: PASS=180 FAIL=0, 18 capturas 1920x1080, sin ERROR/SCRIPT ERROR/WARNING/FAIL; smoke MCP principal 30 frames exit 0; smoke MCP de loop (1 año simulado sin UI) 120 frames exit 0 con GK2F_R1_LOOP_SMOKE_OK y autosave. En un clon limpio, ejecutar una vez "godot --headless --editor --path . --import --quit" antes de los tests (necesario para registrar class_name; .godot/ no se versiona); comprobado en copia limpia sin .git ni .godot: import exit 0, harness 194/0, loop exit 0 (clean_copy_check.log). El UI smoke escribe las 18 capturas en docs/qa/evidence/r1/: 16 coinciden byte a byte al regenerarse y las de Guardar/Cargar cambian porque incluyen la hora de guardado; en un clon conviene ejecutarlo en copia o restaurar con "git checkout -- docs/qa/evidence/r1" (los hashes de referencia son los de §6).
10. C10 PASS: TSB intacto: 6053 archivos, 2571107754 bytes, 0 altas, 0 bajas, 0 cambios de tamaño/LastWriteTimeUtc; TSB no es repo Git (sin .git); sin comparación byte a byte porque no se tomó hash en línea base. Cero arte generado o importado de TSB: omg models devuelve none en image/video/3d/audio; omg jobs no muestra ninguna generación; UI solo nodos planos y fuente por defecto; no se leyó ni publicó REA; no hay sistemas R2-R4 jugables.
11. Auditoría independiente AG-4 (solo lectura, antes de las correcciones de cierre): C1-C10 PASS, 0 bloqueantes. Sus hallazgos menores se corrigieron y re-verificaron: marca "GK2F" retirada de la fila del HUD (18 capturas regeneradas), redacción de PG en D-085 corregida a disponibles/máximo, y saves sin cabecera listados en la UI con cabecera v0 sintetizada (harness 194/0). Observaciones no bloqueantes para R2+: fuente única de datos del mapa/ficha, gobernante por datos, persistencia del estado RNG y prueba de clic real de ventana. Detalle en docs/qa/r1_report.md §11.

Nota técnica: "Engine" es una clase nativa de Godot; el autoload exigido existe como /root/Engine y se referencia por ruta tipada TurnEngine. --script no carga autoloads, por lo que el harness instancia las clases reales State/Save/Engine/UI en /root. No es una desviación de mecánica; detalle en D-085 y el reporte.

Resultado declarado: C1-C10 PASS. Tag gk2f-r1 creado sobre el commit final de R1.

Por favor contrasta de forma independiente: (a) contenido del repo, GDDs, reporte, decisiones D-085/D-086/D-087 y README; (b) vigencia del tag/commit; (c) hashes de las 18 capturas y dimensiones 1920x1080; (d) ejecución real de la importación inicial, harness, loop smoke, MCP godot_run, UI smoke si tu entorno lo permite; (e) revisión de que no haya botones muertos, acciones R2-R4 habilitadas, arte generado/importado ni cambios en TSB. Si algo no es verificable desde tu entorno, indícalo como no verificado en vez de asumirlo.
```
