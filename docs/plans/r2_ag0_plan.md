# Plan AG-0 — Fase R2 (Economía jugable GK2F)

**Fecha:** 2026-12-28 (America/Mexico_City)
**Base:** R1 cerrada, `gk2f-r1` → `e5b26260` (C1–C10 PASS, auditoría AG-4). No se reabre R1.
**Especificación:** `docs/gdd/prompt_DSH_GK2F_R2_economia_v1.md`, `GDD_Motor_GK2_Fiel_v1.md` (§2 M-04…M-06, §4.4, §7) y `GDD_TSB2_Sobre_Motor_GK2F_v1.md` (§5).
**Alcance:** economía jugable de «Dos Coronas» 1337: content pack TSB-2, mercado, oficios, expediciones, construcción, boletín económico, IA económica mínima, RNG persistido/save v2, textos externalizados y 14 assets originales OMG. Sin Militar, Familia ni Diplomacia jugables; 1402/1453 congelados.

## 0. Equipo y reparto

| Rol | Responsable | Entregables / write scope |
|---|---|---|
| AG-0 gobierno, plan, decisiones, reporte | Lead | `docs/plans/r2_ag0_plan.md`, `docs/decisions.md` (D-088…D-090), `docs/qa/r2_report.md`, `README.md`, `STATUS.md`, `docs/qa/evidence/r2/` |
| AG-1 datos y schemas | Lead (con apoyo de subagente de datos si aplica) | `content/tsb/data/*.json`, `content/tsb/schema/*.json`, `content/tsb/text/es.json`, `content/tsb/IMPORT_MANIFEST.md` |
| AG-2 motor económico y save/RNG | Lead | `autoload/economy_system.gd`, `autoload/game_state.gd`, `autoload/turn_engine.gd`, `autoload/save_manager.gd`, `project.godot` |
| AG-3 UI economía | Lead + subagente de UI con contrato congelado | `ui/screens/{market,crafts,expedition,build}_screen.gd`, `ui/screens/council_screen.gd`, `autoload/ui_manager.gd`, `ui/map_view.gd`, `ui/screens/map_screen.gd`, `ui/screens/new_game.gd` |
| AG-4 QA y paridad | Lead + subagente revisor independiente solo lectura | `tests/run_r2_tests.gd`, `tests/ui_smoke_r2.gd/.tscn`, auditoría AG-4, evidencia |
| AG-5 arte | Lead, con aprobación explícita del usuario por lote | `content/tsb/art/**`, `docs/qa/evidence/r2/art_previews/**`, `content/tsb/art/manifest.json` |

Los subagentes trabajan con ámbitos de escritura disjuntos; el lead integra, ejecuta las pruebas finales y revisa el diff. La auditoría AG-4 la realiza un subagente en solo lectura antes del commit/tag.

## 1. Content pack TSB-2 (`content/tsb/`)

### 1.1 Datos y schemas

| Archivo | Contenido | Schema |
|---|---|---|
| `data/goods.json` | 12 bienes con precios ancla: grano 10, pescado 12, sal 15, madera 15, lana 25, vino 30, hierro 35, pieles 40, armas 60, caballos 60, seda 70, especias 80; categoría, icono, zonas de origen | `schema/goods.schema.json` |
| `data/economy.json` | oficios y outputs (base × terreno × cultura × Köppen × mejoras), mejoras con coste oro/PG/trimestres/efecto, parámetros de comercio, expedición, riesgo, mantenimiento, eventos, IA y stock inicial | `schema/economy.schema.json` |
| `data/culture_zones.json` | 6 zonas (occidental, ibérica, italiana, balcánica, esteparia, mameluca), nombres, recargo interzonal 0,20 y factores zona×bien | `schema/culture_zones.schema.json` |
| `data/factions.json` | facciones de la campaña: id, nombre, nombre corto, color, capital, tesoro, prestigio, mercaderes iniciales, jugable (solo Francia) | `schema/factions.schema.json` |
| `data/regions.json` | mapa completo de «Dos Coronas» 1337: 47 regiones TSB-2 con polígonos, centro/etiqueta, adyacencias, terreno, cultura, Köppen, dueño, población, riqueza, ciudad y edificios iniciales | `schema/regions.schema.json` |
| `data/campaigns.json` | catálogo de campañas; `dos_coronas_1337` activa, 1402/1453 congeladas | `schema/campaigns.schema.json` |
| `text/es.json` | todos los textos nuevos de economía (pantallas, acciones, ayudas, Consejero, boletín, eventos, errores) | `schema/text.schema.json` |

`ENABLED_CAMPAIGNS = ["dos_coronas_1337"]` se declara además como constante en `GameState` y se valida contra `campaigns.json`. Los escenarios 1402/1453 no se cargan.

**Transferencias TSB:** se importan de solo lectura `sovereigns-blood/data/regions.json`, `map_borders.json` (solo año 1337) y `factions.json` (campos base). Cada archivo origen y su destino transformado se registran con SHA-256 y ruta en `content/tsb/IMPORT_MANIFEST.md`; `C:\Proyectos\TSB` no se modifica. `IMPORT_MANIFEST.md` indica también el commit/tag del repo TSB leído.

### 1.2 Mapa de campaña

- Los anillos normalizados de `map_borders.json` 1337 se escalan a un lienzo de 1000×760; los centros se usan como `label_pos` (se verifica que caen dentro del polígono; si no, se usa un punto interior).
- Las adyacencias de `regions.json` se copian a `adjacent`, verificando simetría, ausencia de auto-referencias, referencias válidas y conectividad.
- Las 47 regiones sustituyen a las 12 de muestra en el juego. `data/regions.json` de R1 se conserva como fixture histórico del harness R1 y no lo consume la UI de R2.
- `MapView` y `MapScreen` pasan a cargar `content/tsb/data/regions.json` y `factions.json`; el mapa dibuja los 47 polígonos con color de facción, etiquetas compactas y ficha con dueño, terreno, cultura, Köppen, adyacentes y oficio/mejoras si es propia.

## 2. Modelo de estado y contratos

### 2.1 `GameState`

Se conservan los campos y contratos R1. Se añaden:

- `rng_state: String` (estado del `RandomNumberGenerator` serializado en decimal, sin pérdida de precisión), `rng_position: int`, `campaign_id: String = "dos_coronas_1337"`, `enabled_campaigns: Array`.
- `factions[id]`: `treasury`, `prestige`, `merchants` (plantilla), `playable`, `capital`, `color`, `name`, `short_name`, `culture`; el tesoro/prestigio del jugador se mantienen sincronizados con `GameState.treasury`/`prestige` para HUD y R1.
- `regions[id]`: datos de campaña + estado mutable `craft`, `buildings`, `build_queue` (`[{improvement, remaining_quarters}]`), `population`, `base_wealth`, `has_city`.
- `economy`: `stock` (`{faction: {good: int}}`), `expeditions` (activas), `event_log`, `quarter_ledger` (producción, mercado, expediciones, construcción, mantenimiento), `last_events`, `last_production`, `last_expedition_results`.
- `new_game("france", ...)` crea la partida de campaña; `new_game("francia", ...)` conserva el camino de muestra R1 para que el harness R1 siga verde. La UI de R2 usa `"france"`.
- `from_dict` conserva los campos económicos; los saves v1 (sin campos R2) se migran con defaults: stock inicial, oficios por defecto, edificios de la región, `rng_state=""`, `campaign_id` por defecto y RNG re-sembrado.
- `to_dict`/`from_dict` siguen siendo roundtrip hash-exacto. El save guarda los datos de campaña y el estado mutable.

### 2.2 Precios (M-05/M-06)

- `base_price` exacto de `goods.json`.
- `precio(good, region, origin_zone="") = round2(base × zone_factor[region.culture][good] × climate_factor[region.koeppen][good] × (1 + 0,20 si origin_zone ≠ "" y origin_zone ≠ region.culture))`.
- El recargo interzonal usa el 0,20 de `culture_zones.json`; la zona cultural y Köppen del destino y la zona de origen del bien/ruta determinan el precio.
- El mercado del reino usa como origen la zona del bien (`origin_zones`): si la zona del mercado no está entre ellas, aplica el 20 %.
- `Economy.get_market_price(good_id, region_id)` y `Economy.get_trade_price(good_id, origin_region_id, destination_region_id)` son las funciones públicas; los tests comprueban base, factores y ratio 1,20 con cifras.

### 2.3 Producción y oficios

- Oficios: `agriculture` (agricultura), `crafts` (artesanía), `commerce` (comercio). Cada región tiene uno asignado; inicial por `default_craft_by_terrain` (llanura/costa → agricultura; bosque/montaña → artesanía; ciudad → comercio).
- `Economy.get_region_production(region_id)` = por cada output del oficio: `round(base × terrain_factor × culture_factor × koeppen_factor × Π(1 + bonus de mejoras activas))`; comercio añade oro de comercio; los bienes entran al stock de la facción dueña y al resumen del boletín. Las mejoras activas son las de `region.buildings` (no la cola).
- `Economy.assign_craft(faction_id, region_id, craft_id)`: exige región propia (`foreign_region` si no), oficio válido (`invalid_craft`), distinto del actual (`same_craft`) y PG/orden (`economy_jobs:<region_id>`, coste 1 PG). No gasta PG si rechaza. Cierra el bug de TSB de reasignar regiones ajenas.

### 2.4 Mercado (M-05)

- `Economy.open_market(faction_id)`: exige mercaderes disponibles > 0 (`no_merchants`), PG suficiente y no haber usado la orden `economy_market` (coste 1 PG). Devuelve `{ok, reason}`; si falla no gasta PG.
- `Economy.buy_good(faction_id, region_id, good_id, qty)` / `sell_good(...)`: exigen mercado abierto en el trimestre (`market_closed`), región propia, buena cantidad, `${available_merchants × trade_volume_per_merchant}` como volumen máximo, stock/tesoro suficientes. Compra: `coste = ceil(precio × qty)`, suma stock; venta: `ingreso = floor(precio × qty)`, resta stock. Registran el flujo en `quarter_ledger`.
- `available_merchants = merchants - Σ mercaderes en expediciones activas`. Sin mercaderes disponibles el mercado queda bloqueado y la UI/Consejero muestran el motivo.
- Pantalla de mercado: 12 bienes con icono, precio regional, stock, tesoro y botones Comprar 1 / Vender 1; ayuda «?» y Consejero.

### 2.5 Expediciones (M-05)

- `Economy.get_best_trade(origin_region_id, destination_region_id, merchants, capital)` determinista: elige el bien de mayor **beneficio esperado** (`round(beneficio bruto × (1 − riesgo) − capital × riesgo × loss_ratio)`); para cada bien calcula unidades (`min(merchants × expedition_volume_per_merchant, floor(capital / precio_origen))`), ingreso, beneficio bruto, riesgo y beneficio esperado; desempate por orden de `goods.json`.
- `riesgo = clamp(base + (0,06 si cultura distinta) + terreno + Köppen − reducción por caminos, 0,05, 0,50)`. `estimated_profit = round(gross_profit × (1 − riesgo) − capital × riesgo × loss_ratio)`.
- `Economy.send_expedition(faction_id, origin_region_id, destination_region_id, merchants, capital)`: valida destino, mercaderes disponibles, capital y PG; consume 2 PG con `issue_order("economy_expedition", 2, ...)`; descuenta capital; reserva mercaderes; crea expedición con `return_turn = turn_index_actual + 2` (N=2).
- `Economy.process_expeditions(turn_index)` al final de cada trimestre: resuelve las que cumplen `return_turn <= turn_index`. Con RNG persistido: `roll < riesgo` → fallo (devuelve `capital × (1 − loss_ratio)` en oro); siguiente franja → retorno en mercancías (stock del mejor bien); resto → retorno en oro (`capital + beneficio esperado`). Libera mercaderes, registra resultado/ledger.
- Flujo UI guiado en 3 pasos: (1) destino, (2) mercaderes y capital con estimación de mejor comercio y riesgo, (3) resumen/confirmar; «?» con paso a paso y Consejero por paso.

### 2.6 Construcción

- Mejoras en `economy.json`: `granary` (300 oro, 2 PG, 2 trimestres, +25 % grano), `market` (450 oro, 2 PG, 2 trimestres, +25 % comercio), `workshops` (500 oro, 3 PG, 3 trimestres, +25 % artesanía), `roads` (350 oro, 2 PG, 2 trimestres, −20 % riesgo de expediciones que toquen la región).
- `Economy.queue_build(faction_id, region_id, improvement_id)`: región propia, no construida ni en cola, oro y PG suficientes; consume `cost_pg` con `issue_order("economy_build:<region>:<improvement>", cost_pg, ...)`, descuenta oro, añade a `build_queue` y ledger de construcción. Sin gasto si rechaza.
- `Economy.process_build_queue()` al resolver el trimestre: decrementa `remaining_quarters`; al llegar a 0 pasa la mejora a `region.buildings` y notifica en boletín/registro. La producción de esa misma resolución ya usa las mejoras completadas (`efecto activo al terminar`).
- Pantalla de construcción: regiones propias, mejoras con coste/oro/PG/trimestres/efecto, cola visible por región y botones construir; ayuda y Consejero.

### 2.7 Boletín y eventos

- Orden de `end_turn` con `Economy` presente: resolver cola de obra → producción del jugador → mantenimiento → expediciones → eventos RNG → IA mínima → boletín real → nota anual/crónica → avance → `begin_turn` → autosave. Sin `Economy` (harness R1) se mantiene el camino R1.
- Boletín conserva las 5 categorías. «Ingresos y gastos» usa el `quarter_ledger`: producción (bienes + oro de comercio), mercado (compras/ventas), expediciones (ingresos/pérdidas), salarios/mantenimiento y construcción, con resultado y tesoro. «Eventos» muestra los eventos económicos del trimestre (y "Sin eventos" si no hay).
- Eventos en `economy.json` (abundancia/cosecha, escasez, feria, calma) con pesos; uno por trimestre como mínimo, elegido con el RNG persistido del jugador; efectos sobre stock/tesoro y registro en `event_log`/`last_events`.
- Mantenimiento: `per_region_gold × regiones propias + per_building_gold × edificios + per_merchant_gold × mercaderes`, descontado del tesoro del jugador.

### 2.8 IA económica mínima

- Para cada facción no jugable con regiones: oficio por defecto si falta → misma función de producción → venta del excedente sobre reservas (precio base × factor regional) → compra de grano si stock < reserva → mantenimiento. Sin RNG, determinista, con las mismas reglas de datos. Solo actualiza stock/tesoro de la IA; no se muestra en el boletín del jugador salvo eventos del mundo si aplica.
- Test headless: tras 6 trimestres, al menos una facción IA tiene stock y tesoro distintos de los iniciales y el jugador no ha sido alterado por la IA.

### 2.9 RNG y save v2 (D-088)

- `RandomNumberGenerator` central en `TurnEngine`; su `state` se serializa como String decimal en `GameState.rng_state`; `rng_position` cuenta extracciones. `rng_seed` = `State.seed` (semilla de cabecera).
- `TurnEngine.rng_float()`/`rng_int_range()` actualizan `State.rng_state`/`rng_position` en cada uso. `on_state_loaded()` no re-siembra si hay `rng_state`; si es un save v1 sin estado, re-siembra con `seed`.
- `SaveManager.SAVE_VERSION = 2`; `load_game` acepta 0/1/2; v1 con defaults (RNG re-sembrado, economía inicializada, craft por defecto, edificios de datos). Cabecera versión 2. Roundtrip hash-exacto.
- Test: partida con varios trimestres/eventos → guardar → cargar → continuar 4 trimestres produce la misma secuencia de eventos y hash canónico que continuar sin cargar; v1 real (fixture con cabecera 1 y estado R1) carga con defaults y re-siembra.

### 2.10 Textos y ayuda (D-089)

- `content/tsb/text/es.json` es la fuente de todas las cadenas nuevas. Patrón: objeto `{ "locale": "es", "version": 1, "sections": { ... } }`; acceso con `Economy.text("clave.con.puntos", vars)`; las claves de error de motor son códigos (`no_merchants`, etc.) y la UI las traduce con `error.<codigo>`.
- Las cadenas R1 existentes pueden permanecer hardcodeadas; no se añaden literales nuevos de UI fuera de `es.json`. Las etiquetas de los 4 botones de Economía, descripciones, ayuda `market`/`crafts`/`expedition`/`build`/`economy`, Consejero, boletín y eventos salen de `es.json`.
- `UIManager` fusiona la ayuda de `es.json` con `data/context_help.json` (las claves R1 se conservan). `?` de expedición contiene los 3 pasos y el Consejero explica cada paso.
- La pantalla de mercado usa el fondo generado y las 12 miniaturas; el Consejero de economía usa su retrato en las pantallas de economía.

## 3. Arte original OMG (D-090)

- Lotes: (a) 12 íconos de bienes; (b) 1 fondo de mercado 1920×1080 sin texto; (c) 1 retrato de Consejero de economía (miniatura medieval original).
- Modelo/proveedor de imagen OMG pendiente de habilitación por el usuario al inicio de la fase (la cuenta OMG ya está autenticada, sin suscripción ni clave al redactar este plan; el usuario indicó que añadirá una clave de proveedor). Si no hay modelo al llegar al arte, se documenta el bloqueo y no se inventa arte fuera de OMG.
- Flujo: generar previews → mostrar cada lote en el chat (imagen + prompt) → esperar aprobación explícita → integrar con `yes:true`/aceptación solo tras aprobación → `content/tsb/art/` + `manifest.json` (SHA-256, prompt exacto, modelo/herramienta, fecha, autoría «OMG generado», verificación de originalidad) → `docs/qa/evidence/r2/art_previews/<lote>/` con preview, prompt y aprobado sí/no; rechazos anotados.
- Cero referencias a Koei, a GK2 ni a artistas/obras protegidas; estilo propio TSB. Los 14 assets se usan en pantallas de economía (mercado, boletín, Consejero/construcción/expedición) y no se usan placeholders planos si el lote fue aprobado.
- `omg models`/`omg jobs` de cierre deben acreditar que solo se generaron los assets aprobados; `omg mcp-clients` para el conteo de llamadas OMG en el reporte.

## 4. Criterios C1–C10 (R2) y verificación

| Criterio | Prueba principal |
|---|---|
| C1 | Harness: schemas 2020-12 válidos, datasets completos, 47 regiones, 12 bienes, 6 zonas, 23 facciones (14 dueñas en 1337), `ENABLED_CAMPAIGNS == ["dos_coronas_1337"]`, 1402/1453 no activas, `IMPORT_MANIFEST.md` con hashes de origen/destino |
| C2 | Harness: 12 precios base exactos; precio base×zona×clima×1,20 interzonal con cifras; producción oficio×terreno×cultura×Köppen; `get_best_trade`; mercado bloqueado sin mercaderes; gating/PG |
| C3 | Harness + UI smoke: 4 acciones de Economía habilitadas; compra/venta real; asignación y rechazo en región ajena; expedición en 3 pasos con resolución a N trimestres; cola de obra, coste y efecto; 0 botones muertos |
| C4 | Boletín real con desglose y eventos; Consejero y `?` de expedición paso a paso; 5 categorías |
| C5 | Harness: secuencia RNG igual con/sin save-load; `SAVE_VERSION=2`; fixture v1 real migra; save nuevo carga por UI |
| C6 | 14 assets aprobados por el usuario, integrados, con `manifest.json` (SHA-256, prompt, fecha, autoría, originalidad); `art_previews/`; `omg models`/`omg jobs` de cierre |
| C7 | `content/tsb/text/es.json` + schema; UI nueva sin literales nuevos; harness comprueba claves y que las pantallas nuevas resuelven textos desde `es.json` |
| C8 | Harness: tras 6 trimestres IA con stock/tesoro cambiados según reglas; determinismo |
| C9 | Harness R2 numerado verde; UI smoke R2 ≥8 capturas nuevas 1920×1080 en `docs/qa/evidence/r2/`; MCP main 30 frames y loop 2 años ≥240 frames exit 0; copia limpia sin `.godot/`; R1 harness 194/0 se mantiene verde (R1 UI smoke queda histórico: sus aserciones «Economía deshabilitada» quedan superadas por R2 y se declara) |
| C10 | TSB antes/después idéntico (6053 archivos / 2 571 107 754 bytes, 0 cambios; sin `.git` nuevo en la raíz; el repo anidado preexistente `sovereigns-blood/.git` está en la línea base y no se toca); sin REA; Militar/Familia/Diplomacia siguen deshabilitados con fase; arte solo OMG aprobado |

Harness R2: `tests/run_r2_tests.gd` (nuevo, numerado `R2-001…`, sin modificar `tests/run_tests.gd`). UI smoke R2: `tests/ui_smoke_r2.gd/.tscn` (nuevo, escribe solo en `docs/qa/evidence/r2/`). Ambos se ejecutan en la verificación final; `harness.log` de R2 incluye R1 (194/0) + R2.

## 5. Evidencia y cierre

- `docs/qa/r2_report.md`: resumen C1–C10, plan ejecutado, decisiones D-088/D-089/D-090, §«Uso de capacidades OMG» con `omg mcp-clients`, desviaciones/límites, auditoría AG-4, anexo KIMI.
- `docs/qa/evidence/r2/`: `harness.log`, `ui_smoke.log`, `clean_copy_check.log`, `mcp_godot_run_main.log`, `mcp_godot_run_loop.log`, `omg_models.txt`, `omg_jobs.txt`, `omg_status_final.txt`, `c10_tsb_integrity_check.txt`, capturas ≥8 + `SHA256SUMS` + `capture_manifest.json`, `art_previews/`, y log de la verificación post-publicación si aplica.
- Commit final consolidado R1…R2 en `main`, tag anotado `gk2f-r2`, push, clon limpio desde el tag remoto y comprobación de hashes; `README.md`/`STATUS.md` actualizados.

## 6. Riesgos y mitigaciones

| Riesgo | Impacto | Mitigación |
|---|---|---|
| Sin modelo de imagen OMG hasta que el usuario añada la clave | C6 bloqueado | Economía se construye primero; se comprueba `omg models` antes del arte; no se genera arte fuera de OMG; si sigue bloqueado, se documenta y se pide de nuevo antes de cerrar |
| R1 UI smoke asume Economía deshabilitada | R1 UI smoke falla por diseño | No se reabre R1; R2 UI smoke cubre regresión R1 con la nueva expectativa y el reporte lo declara |
| 47 etiquetas en el mapa se solapan | Legibilidad | Etiquetas compactas (14–16 px), nombres cortos, panel de ficha; revisión visual de capturas |
| RNG en JSON pierde precisión | Secuencia no reproducible | `rng_state` como string decimal; test de secuencia guardar/cargar y hash |
| Gating/PG duplicado o gastado en rechazos | Paridad M-02/M-03 | Toda orden valida primero y llama `can_issue_order`/`issue_order`; tests de rechazo sin gasto |
| Datos TSB con precios antiguos (10 bienes, precios distintos) | Paridad | Se usan los 12 precios ancla del prompt R2; TSB solo aporta mapa/facciones; manifest y D-089 |
| R1 harness se rompe por nuevos campos/versión | Regresión | `new_game("francia")` conserva muestra R1; `Economy` ausente mantiene camino R1; `SAVE_VERSION` dinámico; R1 harness 194/0 como gate |
| Arte con referencias protegidas o placeholders | C6/C10 | Prompts originales con verificación de originalidad; aprobación por lote; manifiesto con SHA-256 y estado |
| TSB con `.git` anidado preexistente | Falsa alarma C10 | Línea base R2 capturada; comparación completa antes/después; reporte aclara que no se creó ni modificó |

## 7. Orden de ejecución

1. Content pack + schemas + manifest (AG-1).
2. `GameState`/`TurnEngine`/`SaveManager` + `EconomySystem` + RNG/save v2 (AG-2).
3. Harness R2 (AG-4) hasta verde; R1 harness 194/0.
4. UI R2: Consejo, mercado, oficios, expedición, construcción, boletín, mapa de campaña (AG-3).
5. Textos `es.json` y ayuda/Consejero.
6. Arte OMG: lotes (a)(b)(c) con previews y aprobación del usuario; integrar/manifest.
7. UI smoke R2 + capturas + MCP + copia limpia; TSB final.
8. Auditoría AG-4 independiente, correcciones, reporte, README/STATUS, commit/tag, push y verificación pública, anexo KIMI.
