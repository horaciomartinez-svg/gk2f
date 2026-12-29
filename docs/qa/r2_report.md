# Reporte QA — GK2F Fase R2: Economía jugable

| Campo | Valor |
|---|---|
| Fecha de ejecución | 2026-12-28, America/Mexico_City (UTC−06:00); cruza medianoche UTC del 2026-12-29 |
| Repositorio | <https://github.com/horaciomartinez-svg/gk2f> |
| Tag de cierre | `gk2f-r2` |
| Base de partida | `gk2f-r1` (commit `e5b26260`, tag `gk2f-r1`) |
| Alcance | Economía jugable: content pack TSB-2, mercado, oficios, expediciones, construcción, boletín real, IA mínima, RNG persistido/save v2, textos externalizados y 14 assets OMG aprobados |
| Resultado global | **C1–C10: PASS** |
| Auditoría independiente | AG-4, solo lectura: C1–C10 PASS con observaciones; 1 MAYOR (ruta v1/muestra R1) corregido y re-verificado — ver §12 |
| Cuenta OMG | `horaciomartinez-svg`; imagen vía plugin `openrouter 0.1.3` con modelo `openrouter/openai/gpt-image-2.5-flare` (clave aportada por el usuario) |
| TSB | 6053 archivos / 2 571 107 754 bytes antes y después; 0 cambios; `.git` raíz ausente; repo anidado preexistente `sovereigns-blood/.git` intacto |
| Militar / Familia / Diplomacia | Siguen **deshabilitados** (R3/R4); escenarios 1402/1453 congelados |

## 1. Resumen de criterios

| ID | Criterio | Resultado | Evidencia principal |
|---|---|---|---|
| C1 | Content pack `content/tsb/` completo con schemas 2020-12, flag de campañas y `IMPORT_MANIFEST.md` | **PASS** | 47 regiones, 14 facciones, 12 bienes, 6 zonas, economía, campañas, textos y manifiesto de arte; 8 schemas validados en harness; import manifest con SHA-256 origen/destino |
| C2 | Paridad económica: mercado bloqueado sin mercaderes, 12 precios base, recargo interzonal ~20 %, producción oficio×terreno×cultura×Köppen, mejor comercio | **PASS** | Harness R2: precios base exactos; grano interzonal 10,26 vs intrazonal 8,55 (×1,20); producción de 3 regiones con cifras; `get_best_trade` Isla de Francia→Burgos = caballos, 960 oro, riesgo 0,20, beneficio esperado 302; mercado sin mercaderes no gasta PG; muestra R1 rechazada sin gastar PG/oro |
| C3 | 4 acciones de Economía habilitadas, PG/gating R1 y punta a punta en UI | **PASS** | Harness + UI smoke: mercado (compra/venta real), oficios (rechazo en región ajena), expedición 3 pasos + resolución Q3, construcción cola/coste/efecto; ruta de muestra R1/save v1 con Economía deshabilitada y sin gasto (`campaign_only`); 0 botones muertos |
| C4 | Boletín «Ingresos y gastos» real, eventos económicos, Consejero y «?» de expedición paso a paso | **PASS** | Captura `r2_boletin_economico.png` con producción, oro de comercio, mercado, expediciones, mantenimiento, construcción, resultado y eventos; ayuda `PASO 1/2/3`; captura `r2_ayuda_expedicion.png` |
| C5 | RNG persistido, `SAVE_VERSION=2`, migración v1 con defaults, saves nuevos cargan en UI | **PASS** | Harness: secuencia de eventos y hash idénticos con/sin save→load; fixture v1 real (cabecera 1) carga con RNG re-sembrado y defaults; UI guarda/carga Ranura 1 y restaura RNG, stock, expediciones y edificios |
| C6 | 14 assets OMG aprobados, integrados, manifiesto SHA-256+prompt+fecha y `omg models`/`omg jobs` de cierre | **PASS** | 12 íconos 1024² + fondo 1920×1080 + retrato 1024²; 3 lotes aprobados por el usuario; `content/tsb/art/manifest.json`; `art_previews/`; `omg jobs`: 14 `gen_image`, todos del modelo aprobado |
| C7 | Textos nuevos en `content/tsb/text/es.json`; UI nueva sin cadenas duras nuevas | **PASS** | 287 claves de texto en 14 secciones de `es.json` (common/council/screens/goods/categories/crafts/improvements/terrain/risk/bulletin/events/errors/help/campaigns); harness valida secciones, claves de bienes/oficios/mejoras, los 26 códigos de error y la ayuda; pantallas nuevas usan `eco_text`/`eco.text`; grep de literales revisado |
| C8 | IA con economía mínima automática (stocks/tesoros cambian) | **PASS** | Harness: 13 facciones IA con regiones; tras 6 trimestres ≥3 cambian tesoro y ≥3 cambian stock; producción/mantenimiento/venta/compra de grano deterministas |
| C9 | Harness R2 verde numerado + UI smoke con ≥8 capturas + MCP 30/240 frames + copia limpia | **PASS** | R1 194/0; R2 **308/0**; UI smoke **278/0, 19 capturas**; MCP principal 30 frames y loop R2 240 frames exit 0; copia limpia 100 % PASS |
| C10 | TSB intacto, sin REA, sin R3–R4 habilitados, arte solo OMG aprobado | **PASS** | Inventario idéntico 6053/2 571 107 754 (0 altas/bajas/cambios); sin `.git` raíz; sin REA en el árbol; UI smoke verifica MIL/FAM/DIP deshabilitados; manifiesto y jobs de arte |

## 2. Plan AG-0 ejecutado

- [Plan AG-0 de R2](../plans/r2_ag0_plan.md) redactado antes de codificar: reparto, contratos, fórmulas, criterios, riesgos y orden de ejecución.
- **AG-0/AG-1/AG-2** (lead): content pack desde datos originales TSB, schemas, `GameState`/`TurnEngine`/`SaveManager`, `EconomySystem`, harness R2, loop R2, integración y cierre.
- **AG-3** (subagente `ui-r2`, con contrato congelado): 4 pantallas nuevas de Economía, Consejo R2, mapa de campaña, nueva partida, boletín con iconos, ayuda fusionada, retrato del Consejero, UI smoke R2 y 19 capturas. No modificó motor ni harness R2/R1; reportó una observación cosmética (ids de región en obras terminadas) que el lead corrigió a nombre de región.
- **AG-4**: subagente independiente `ag4-r2`, solo lectura, ejecutado antes del commit/tag; veredicto C1–C10 PASS con observaciones. Su hallazgo MAYOR (Economía habilitada y con gasto en la ruta de muestra R1/save v1) y los menores/documentales se corrigieron antes del tag y se re-verificaron (harness R2 308/0, UI smoke 278/0); detalle en §12.
- **AG-5** (lead con aprobación del usuario): 3 lotes de arte OMG generados y presentados en el chat; aprobados uno a uno antes de integrar. El modelo de imagen requirió que el usuario iniciara sesión en OMG y configurara la clave del plugin OpenRouter (`omg plugin config openrouter apiKey`); una vez disponible `omg models image`, se generó todo con `openrouter/openai/gpt-image-2.5-flare`.
- **Skill de proyecto** `gk2f-godot-harness` creada en `.agents/skills/gk2f-godot-harness/SKILL.md` (no existía al inicio de R2); documenta comandos, autoloads, RNG, textos, evidencia y limpieza.
- **R1 no se reabrió:** `tests/run_tests.gd` y la evidencia R1 no se modificaron; el harness R1 sigue en 194/0. `tests/ui_smoke.gd` R1 queda histórico porque sus aserciones «Economía deshabilitada / 12 regiones de muestra» quedan superadas por R2; el UI smoke R2 cubre los flujos R1 con las nuevas expectativas.

## 3. Content pack y datos

### 3.1 Archivos

| Archivo | Contenido | Schema |
|---|---|---|
| `content/tsb/data/goods.json` | 12 bienes; precios ancla: grano 10, pescado 12, sal 15, madera 15, lana 25, vino 30, hierro 35, pieles 40, armas 60, caballos 60, seda 70, especias 80; categoría, zona de origen, icono | `goods.schema.json` |
| `content/tsb/data/culture_zones.json` | 6 zonas (occidental, ibérica, italiana, balcánica, esteparia, mameluca), recargo interzonal 0,20 y factores zona×bien | `culture_zones.schema.json` |
| `content/tsb/data/economy.json` | 3 oficios con outputs (base × terreno × cultura × Köppen + mejoras), 4 mejoras, mercado, oficios, expedición/riesgo, construcción, mantenimiento, stock inicial, factores climáticos de precio, IA, eventos | `economy.schema.json` |
| `content/tsb/data/factions.json` | 14 facciones con regiones en 1337; Francia única jugable; tesoro, prestigio, mercaderes, cultura, capital, color | `factions.schema.json` |
| `content/tsb/data/regions.json` | **47 regiones** con polígonos 1000×760, `label_pos`, adyacencias simétricas (130 referencias / 65 enlaces), terreno, cultura, Köppen, dueño, población, riqueza, ciudad y edificios económicos iniciales | `regions.schema.json` |
| `content/tsb/data/campaigns.json` | `dos_coronas_1337` activa; `resplandor_este_1402` y `ocaso_alba_1453` congeladas | `campaigns.schema.json` |
| `content/tsb/text/es.json` | Textos nuevos de economía, mercado, oficios, expedición, construcción, boletín, eventos, errores, ayuda, Consejero y mapa | `text.schema.json` |
| `content/tsb/art/manifest.json` | 14 assets OMG aprobados, con SHA-256, prompt, modelo, fecha, autoría y originalidad | `art_manifest.schema.json` |

`GameState.ENABLED_CAMPAIGNS = ["dos_coronas_1337"]`; `campaigns.json` y `economy.json` declaran la misma lista. 1402/1453 no se cargan; `factions.json` contiene solo las 14 facciones con regiones en 1337 (el manifiesto de importación registra que las demás quedaron fuera) y los escenarios 1402/1453 están congelados y deshabilitados.

### 3.2 Transferencias desde TSB

- Fuente de solo lectura: `C:\Proyectos\TSB\sovereigns-blood`, commit `b9edaf6`, tag `fase-5b`.
- Se transfirieron/derivaron `regions.json` (47 regiones; se añaden cultura, Köppen y anclas; se excluyen 1402/1453) y `map_borders.json` (solo anillos 1337, escalados a 1000×760) y `factions.json` (14 facciones activas; solo Francia jugable; capital de HRE ajustada a Renania porque Praga pertenece a Bohemia en 1337).
- Cada origen, destino y SHA-256 está en [`content/tsb/IMPORT_MANIFEST.md`](../../content/tsb/IMPORT_MANIFEST.md); el harness verifica que los hashes de destino del manifiesto coinciden con los archivos actuales y que los hashes de origen coinciden con TSB cuando es accesible.
- `trade_goods.json` de TSB **no** se transfirió: usaba 10 bienes y precios antiguos; R2 usa los 12 precios ancla del GDD TSB-2 §5.1.
- No se leyó, copió ni publicó `REA_GK2_report.md` ni `TSB/sovereigns-blood/docs/rea/`.

### 3.3 Schemas y validación

- 8 schemas JSON Schema 2020-12: goods, culture_zones, economy, factions, regions, campaigns, text, art_manifest.
- El harness R2 incorpora `tests/r2/schema_validator.gd` (subconjunto 2020-12 sin dependencias) y valida los 8 documentos; además comprueba los 12 precios ancla, las 6 zonas, las 14 facciones, las 47 regiones, simetría/conexidad de adyacencias, polígonos dentro del lienzo, `label_pos` dentro del polígono, campañas congeladas y cobertura de textos.

## 4. Arquitectura R2

### 4.1 Autoloads y estado

| Autoload | Clase / archivo | Responsabilidad R2 |
|---|---|---|
| `State` | `GameState` · `autoload/game_state.gd` | Estado R1 + `campaign_id`, `is_campaign`, `enabled_campaigns`, `rng_state`, `rng_position`, `economy` (stock, expediciones, ledger, eventos, últimos resultados). `new_game("france")` carga la campaña; `"francia"` conserva la muestra R1 como camino de compatibilidad. |
| `Engine` | `TurnEngine` · `autoload/turn_engine.gd` | Loop R1 + RNG persistido (`rng_float`, `rng_int_range`) + integración de `Economy.resolve_quarter()` antes del boletín; camino R1 intacto si no hay `Economy` o la partida es de muestra. |
| `Economy` | `EconomySystem` · `autoload/economy_system.gd` | Precios, producción, oficios, mercado, expediciones, construcción, eventos, IA mínima, ledger y boletín económico; API de solo códigos de error. |
| `Save` | `SaveManager` | `SAVE_VERSION = 2`; acepta 0/1/2; roundtrip y migración. |
| `UI` | `UIManager` | Pantallas R1 + market/crafts/expedition/build; ayuda R2 fusionada desde `es.json`; retrato del Consejero de economía en contextos de Economía. |

### 4.2 Fórmulas y contratos

- **Precio:** `round2(base × factor_zona × factor_clima × (1 + 0,20 si origen y destino son de zona distinta))`. El mercado local aplica el recargo si la zona del mercado no está en `origin_zones` del bien; el comercio entre regiones usa la cultura de origen. Ejemplos verificados: grano en Isla de Francia 10,00; grano interzonal 10,26 vs intrazonal 8,55; seda en Isla de Francia 75,60; especias 86,40.
- **Producción:** por cada output del oficio asignado: `round(base × terreno × cultura × Köppen × Π(1 + bonus de mejoras activas))`; comercio añade oro. Ejemplos: Isla de Francia (comercio, ciudad, occidental, cfb, mercado inicial) = 2 seda, 1 especias, 18 oro; Normandía (agricultura + granero) = 14 grano, 1 sal, 6 lana, 4 vino; Borgoña (artesanía) = 10 madera, 2 hierro, 5 pieles, 2 armas, 1 caballos.
- **Mejoras:** granero 300 oro / 2 PG / 2 trimestres / +25 % grano; mercado 450 / 2 / 2 / +25 % oro de comercio; talleres 500 / 3 / 3 / +25 % artesanía; caminos 350 / 2 / 2 / −20 % riesgo de expediciones que toquen la región.
- **Mejor comercio:** `get_best_trade(origen, destino, mercaderes, capital)` recorre los 12 bienes en orden, calcula unidades (`min(mercaderes × 4, floor(capital / precio_origen))`), ingreso, margen, riesgo y beneficio esperado; elige el mayor beneficio esperado; empate por orden de bien. Isla de Francia→Burgos con 4 mercaderes y 1000 oro: caballos, 16 unidades, 960 de capital, ingreso 1457, margen bruto 497, riesgo 0,20, beneficio esperado 302.
- **Riesgo:** base 0,10 + 0,06 si cambia zona + riesgo de terreno de destino + riesgo de Köppen de destino; ×0,8 por caminos en origen y ×0,8 por caminos en destino; acotado [0,05; 0,50].
- **Retorno de expedición:** a los N=2 trimestres (`return_turn = turno + 2`): `roll < riesgo` → fallo y devuelve `capital × 0,5` en oro; `roll < riesgo + 0,35` → mercancías (unidades del mejor bien al stock); resto → oro (`capital + beneficio esperado`). Mercaderes reservados hasta el retorno; máximo una expedición por trimestre (`economy_expedition`, 2 PG).
- **Mercado:** abrir 1 PG (`economy_market`, una vez por trimestre), requiere ≥1 mercader disponible; volumen máximo **por operación** `mercaderes disponibles × 5` (no es un cupo acumulado del trimestre; la UI lo indica y `_trade_volume` se recalcula en cada compra/venta); compra `ceil(precio × cantidad)` y venta `floor(precio × cantidad)`; sin mercaderes no se gasta PG.
- **Campaña:** `_player_only` exige `state.is_campaign`; en la muestra R1 y en los saves v1 toda la API de Economía devuelve `campaign_only` sin tocar PG, oro ni stock, y el Consejo muestra las 4 acciones deshabilitadas con aviso.
- **Oficios:** 1 PG por asignación (`economy_jobs:<region>`), una por región y trimestre; solo región propia; rechazo `foreign_region` sin gasto.
- **Construcción:** `economy_build:<region>:<mejora>` con coste PG de la mejora, una por región+mejora; oro y PG al encolar; cola persistente; al completar pasa a `buildings` y la producción de esa resolución ya usa el efecto.
- **Mantenimiento:** 12 oro/región + 6 oro/edificio + 2 oro/mercader por trimestre.
- **Eventos:** un evento por trimestre del jugador elegido por RNG ponderado: abundancia (+6 grano), escasez (−5 grano), feria (+40 oro), calma (sin efecto). Registro en `economy.event_log` y categoría «Eventos».
- **IA mínima:** las 13 facciones no jugables con regiones producen con la misma función, pagan mantenimiento, venden la mitad del excedente sobre 8 unidades a `base × 0,85` y compran grano hasta 11 si el tesoro lo permite. Sin RNG.
- **Ledger del trimestre:** `production_gold`, `market_buy_gold`, `market_sell_gold`, `expedition_capital`, `expedition_income`, `construction_gold`, `upkeep_gold`, `event_gold`; el resultado neto se calcula con todos ellos y el boletín lo desglosa.

### 4.3 Textos y ayuda

- `content/tsb/text/es.json`: 14 secciones y 287 claves de texto; el acceso es `Economy.text("clave.con.puntos", vars)`; las variables usan `{nombre}`. Los errores del motor son códigos y la UI los traduce con `errors.<codigo>`.
- `UIManager._load_help()` fusiona `data/context_help.json` (claves R1) con `sections.help` de `es.json` (`economy`, `market`, `crafts`, `expedition`, `build`, `council`, `world_map`); la ayuda `expedition` contiene `PASO 1`, `PASO 2`, `PASO 3`.
- Las pantallas nuevas (`market_screen.gd`, `crafts_screen.gd`, `expedition_screen.gd`, `build_screen.gd`) no contienen literales nuevos de texto visible: usan `eco_text`/`eco.text`; los únicos literales en español que quedan en archivos R1 modificados son cadenas R1 preexistentes (permitidas por el prompt). El Consejero tiene texto por paso en expedición y retrato OMG en los contextos de Economía.

## 5. Verificación por criterio (detalle)

### C1 — Content pack y schemas

- Harness R2 valida 8 schemas 2020-12, 12 bienes con precios ancla exactos, 6 zonas con 12 factores cada una, 14 facciones (solo Francia `playable`), capital de cada facción en región propia, 47 regiones, adyacencias simétricas/refs válidas/sin auto-referencias/conexas (130 referencias), polígonos dentro del lienzo, `label_pos` dentro del polígono, edificios iniciales R2, campañas congeladas y `ENABLED_CAMPAIGNS`.
- `IMPORT_MANIFEST.md` verificado por hashes de destino actuales y de origen TSB; consta la no lectura de REA.
- Evidencia: `harness.log` secciones C1; `content/tsb/`; `IMPORT_MANIFEST.md`.

### C2 — Paridad económica

- **Mercado bloqueado sin mercaderes:** con `merchants=0`, `open_market` devuelve `no_merchants`, no se gasta PG (38 sigue) y no se marca la orden; probado también en UI (feedback + Consejero, sin navegar).
- **Precios:** 12 anclas exactas; precios regionales de Isla de Francia verificados uno a uno (10,00; 13,20; 15,00; 15,00; 28,75; 34,65; 36,75; 40,00; 69,00; 60,00; 75,60; 86,40); recargo interzonal de grano 10,26/8,55 = 1,20 exacto.
- **Producción:** tres regiones verificadas con cifras (comercio, agricultura con granero, artesanía), incluyendo la mejora de granero.
- **Mejor comercio:** función determinista y estimación coincidente; rechazo de origen=destino y de capital insuficiente; caminos reducen el riesgo 0,20→0,16→0,128.
- Evidencia: harness C2 (R2-059…R2-160), capturas de mercado.
- **Ruta de muestra R1:** en `muestra_r1` (y en el save v1 migrado) las cuatro acciones de Economía se rechazan con `campaign_only` sin gastar PG ni oro (R2-274…R2-282).

### C3 — Órdenes y UI

- **Mercado:** UI smoke muestra 12 bienes, precios y stock; compra y venta reales (tesoro 8000→7990→8000; stock grano 12→13→12); el mercado bloqueado sin mercaderes se prueba antes; abrir consume 1 PG.
- **Oficios:** UI asigna Bretaña→Comercio (PG 37→36); el harness prueba además el rechazo de reasignación en `region_londres` (Inglaterra) sin gasto de PG y la producción resultante de Borgoña tras cambiar a agricultura.
- **Expedición:** UI recorre paso 1 (destinos ordenados por beneficio esperado; incluye `region_burgos` y `region_el_cairo`), paso 2 (2 mercaderes/500 oro → caballos, capital 480, beneficio esperado 151, riesgo 20 %) y paso 3 (confirmar); tras 4 órdenes (market 1 + craft 1 + expedition 2) quedan 34 PG, expedición activa y 2 mercaderes disponibles. En Q3 se resuelve (activa→vacía, 4 mercaderes libres; retorno en oro/mercancías/pérdida). El harness prueba además que no resuelve en Q1 ni Q2 y que un segundo envío en el mismo trimestre es rechazado.
- **Construcción:** UI encola talleres en Borgoña (500 oro, 3 PG, 3 trimestres); Q3 completa la obra y la madera de Borgoña pasa de 10 a 12 (9,9×1,25=12,375→12); el boletín anuncia «Obras terminadas: Talleres (Borgoña)». El harness prueba rechazos (`foreign_region`, `already_built`, `invalid_improvement`, `insufficient_gold`, `in_queue`) sin gastar PG.
- **Cero botones muertos:** `_audit_enabled_buttons` en Consejo, mercado, oficios, expedición, construcción, mapa, boletín y guardado/carga; todas las pantallas pasan; MIL/FAM/DIP y sus acciones siguen `disabled=true`.
- **Ruta heredada:** el Consejo comprueba `State.is_campaign`; fuera de la campaña «Dos Coronas» muestra las 4 acciones de Economía deshabilitadas con aviso y `EconomySystem._player_only` rechaza con `campaign_only` antes de tocar PG u oro (test R2-274…R2-282).
- Evidencia: `ui_smoke.log` (278/0), 19 capturas, harness secciones C2/C3.

### C4 — Boletín, eventos, Consejero y ayuda

- Captura `r2_boletin_economico.png` (Q3): «Producción del trimestre: Grano +32, Pescado +7, …», «Oro de comercio producido: +29 oro», «Mercado: ventas +0 oro · compras −0 oro», «Expediciones: capital −0 oro · retornos +631 oro», «Salarios y mantenimiento: −140 oro», «Construcción: −0 oro», «Resultado del trimestre: +520 oro · Tesoro: 7370 oro»; franja de iconos de producción; categoría «Eventos» con «Trimestre tranquilo: sin sucesos económicos» y «Obras terminadas: Talleres (Borgoña)».
- Harness verifica las 5 categorías, los textos reales del ledger, el evento del trimestre, `event_log` y la producción en stock.
- UI smoke abre la ayuda `?` de expedición y comprueba `PASO 1/2/3`; el Consejero de economía aparece en Consejo/mercado/oficios/expedición/construcción y el de expedición explica cada paso.

### C5 — RNG persistido y save v2

- `SAVE_VERSION = 2`. La secuencia de eventos de 7 trimestres (3 antes de guardar + 4 después) es idéntica con y sin cargar; `rng_state`, `rng_position` y hash canónico final coinciden; dos `rng_float()` consecutivos tras cargar reproducen los mismos valores. `event_log` (7) y estado económico sobreviven al roundtrip.
- **Migración v1:** fixture **v1 real archivado**, generado con el código del tag `gk2f-r1` (cabecera versión 1, semilla 777, trimestre 3, tesoro 8000, 12 regiones, sin `campaign_id`, `rng_state`, `rng_position`, `economy` ni campos económicos de región; `tests/fixtures/r2_save_v1_real.json`): aparece listado con versión 1, carga, conserva trimestre/tesoro, `campaign_id=muestra_r1`, `is_campaign=false`, `rng_state` igual al sembrado inicial de la semilla 777 y `rng_position=0`, stock 12×12 bienes y regiones con oficio/edificios/cola por defecto (R2-260…R2-273).
- **UI:** el smoke R2 guarda en Ranura 1, avanza un trimestre, carga Ranura 1 y comprueba restauración de año/trimestre/tesoro/stock/expediciones/edificios/event_log/RNG; capturas `r2_guardar_partida.png` y `r2_cargar_partida.png`.
- Evidencia: harness C5; capturas; `ui_smoke.log`.

### C6 — Arte original OMG

- **3 lotes aprobados por el usuario antes de integrar** (decisiones registradas en `art_previews/lot_*/approval.json`):

| Lote | Pedido del usuario | Resultado |
|---|---|---|
| a | «Aprobar el lote (a) completo» | 12 íconos de bienes 1024×1024 |
| b | «Aprobar el lote (b)» | Fondo de mercado 1920×1080 (salida nativa 1536×864 reescalada con Lanczos; sin recorte ni retoque de contenido) |
| c | «Aprobar el lote (c)» | Retrato del Consejero de economía 1024×1024 |

- Modelo usado en los 14: `openrouter/openai/gpt-image-2.5-flare` (plugin `openrouter 0.1.3`, `omg gen image` vía MCP `mcp__ohmygame__gen_image`). Sin texto, logotipos, marcas de agua ni referencias a Koei/GK2 en los prompts; los prompts exactos están en el manifiesto y en `art_previews/lot_*/prompts.json`.
- **Integración:** `content/tsb/art/icons/<bien>.png` (12), `market_bg.png` (fondo de mercado), `advisor_economy.png` (Consejero). La UI smoke R2 comprueba fondo de mercado, 12 íconos, retrato en mercado y Consejo, y franja de iconos en boletín; capturas finales regeneradas con arte.
- **Acreditación:** [`content/tsb/art/manifest.json`](../../content/tsb/art/manifest.json) (14 assets; SHA-256, prompt, herramienta, modelo, fecha, autoría «OMG generado», originalidad, lote, aprobación; `rejected: []`); `omg jobs --limit 200`: **14 `gen_image`** (todos `succeeded`), 12 `godot_run` (incluye R1, los 4 de R2 del lead y los de la auditoría) y consultas de solo lectura; el modelo único `openrouter/openai/gpt-image-2.5-flare` se acredita con el manifiesto, aprobaciones y prompts (`omg jobs` no muestra modelo por job). `omg models`: 3 modelos de imagen OpenRouter disponibles, 3 de vídeo y 2 de 3D, audio none; solo se generó con `openrouter/openai/gpt-image-2.5-flare`. `omg_models.txt`, `omg_jobs.txt`, `omg_mcp_clients.txt` (38 llamadas acumuladas de DSH; en R2 el lead hizo 14 `gen_image` y 4 `godot_run`).
- **Previews mostrados:** `docs/qa/evidence/r2/art_previews/` con los 12 íconos + contact sheet, fondo nativo y final, retrato, `prompts.json` y `approval.json` de cada lote.

### C7 — Textos

- `content/tsb/text/es.json` validado contra `text.schema.json`; harness exige las 12 secciones mínimas, nombres de los 12 bienes, 3 oficios, 4 mejoras con efecto, 5 terrenos, 26 códigos de error con texto, ayuda y Consejero de economía/mercado/oficios/expedición/construcción, 4 acciones de Economía y el paso a paso de expedición.
- Grep de nuevos archivos UI: sin literales nuevos de texto en `market_screen.gd`, `crafts_screen.gd`, `expedition_screen.gd`, `build_screen.gd`; el Consejo R2 usa `eco_text`/`eco.text`; quedan literales R1 preexistentes en `council_screen.gd`, `new_game.gd`, `bulletin_screen.gd` y `ui_manager.gd` (permitidos).
- UI smoke verifica textos visibles de las 4 acciones, ayuda y errores traducidos (`no_merchants`).

### C8 — IA económica mínima

- El harness ejecuta 6 trimestres y comprueba que el reporte de IA cubre las 13 facciones con regiones, que al menos 3 cambian tesoro y al menos 3 cambian stock, que la IA paga mantenimiento y produce, que no cambia la facción jugadora y que dos partidas con la misma semilla dan los mismos tesoros IA. El loop R2 ejecuta 8 trimestres con IA real y termina en 1339 con dos crónicas.

### C9 — Pruebas, MCP y copia limpia

- **Harness R1 (regresión):** `PASS=194 FAIL=0`, `R1_HARNESS_OK` — `tests/run_tests.gd` sin cambios.
- **Harness R2:** `PASS=308 FAIL=0`, `R2_HARNESS_OK`; aserciones numeradas R2-001…R2-308.
- **UI smoke R2:** `PASS=278 FAIL=0 CAPTURES=19`, `GK2F_R2_UI_SMOKE_OK captures=19`; sin `ERROR`, `WARNING`, `SCRIPT ERROR` ni `FAIL`. 19 capturas 1920×1080 en `docs/qa/evidence/r2/`.
- **MCP:** principal 30 frames `exit 0`; loop R2 240 frames `exit 0` con `GK2F_R2_LOOP_SMOKE_OK year=1339 quarter=1 chronicle=2 events=8 rng_position=9 treasury=7343 … state_sha256=7e2118ba…`.
- **Copia limpia** sin `.git` ni `.godot`: import `exit 0`; 0 archivos nuevos fuera de `.godot`; R1 194/0; R2 308/0; loop R2 exit 0; UI smoke 278/0 con 19 capturas; sin `.import` en evidencia. Log `clean_copy_check.log`.
- **R1 UI smoke** no se ejecuta en R2: sus aserciones de «Economía deshabilitada» y «12 regiones de muestra» quedan superadas por diseño (R2 habilita Economía y usa 47 regiones). El resto de flujos R1 (HUD, tintes, mapa, Consejo, boletín, crónica, guardado/carga en UI, ayuda y Consejero) está cubierto por el UI smoke R2 y el harness R1.

### C10 — Reglas inmutables

- **TSB:** inventario antes/después idéntico: 6053 archivos, 2 571 107 754 bytes, 0 altas, 0 bajas, 0 cambios de tamaño/mtime. `C:\Proyectos\TSB\.git` no existe; el repo anidado preexistente `sovereigns-blood/.git` ya estaba en la línea base y no se tocó. TSB sin `git init`; no se escribió en TSB. Log `c10_tsb_integrity_check.txt`.
- **Sin REA:** no se leyó, copió, modificó ni publicó `REA_GK2_report.md` ni `TSB/sovereigns-blood/docs/rea/`; no hay copia en el repo.
- **R3–R4:** Militar, Familia y Diplomacia conservan sus fases R3/R4 y siguen deshabilitados en Consejo; la UI smoke lo verifica y no hay acciones habilitadas sin lógica.
- **Arte:** solo los 14 assets OMG aprobados y registrados; sin arte externo ni de Koei; sin placeholders planos en las pantallas finales de Economía; los assets TSB (retratos/sprites/tiles/música) no se importan en R2.
- **Otros:** `C:\Godot` no se modificó; OMG no se actualizó ni reinstaló; no se usó el MCP `godot` ajeno.

## 6. Ejecuciones y comandos

```powershell
$g = "C:\Godot\Godot_v4.7.2-stable_win64_console.exe"
$repo = "C:\Proyectos\gk2f"
& $g --headless --editor --path $repo --import --quit
& $g --headless --path $repo --script res://tests/run_tests.gd
& $g --headless --path $repo --script res://tests/run_r2_tests.gd
& $g --headless --path $repo res://tests/loop_smoke_r2.tscn
& $g --path $repo --resolution 640x360 --position 40,40 res://tests/ui_smoke_r2.tscn
```

- `harness.log` combina la salida completa de R1 (194/0) y R2 (308/0).
- `ui_smoke.log` es la corrida final con arte integrado (278/0, 19 capturas).
- `clean_copy_check.log` documenta la copia limpia.
- Los smokes MCP se ejecutaron con `mcp__ohmygame__godot_run` (cwd `C:\Proyectos\gk2f`): 30 frames principal y 240 frames `res://tests/loop_smoke_r2.tscn`.

## 7. Capturas 1920×1080 y SHA-256

Las 19 capturas están en `docs/qa/evidence/r2/`; todas miden **1920×1080**. Manifiesto: [`capture_manifest.json`](evidence/r2/capture_manifest.json); sumas: [`SHA256SUMS`](evidence/r2/SHA256SUMS).

- **Nota de duplicidad:** `r2_cargar_partida.png` es el mapa de Primavera 1338 tras cargar Ranura 1 y coincide byte a byte con `r2_mapa_campana_1338.png` (mismo SHA-256 `0a6fd5eb…`); son 19 archivos y 18 imágenes únicas. La carga se verifica además por aserciones del UI smoke (año, trimestre, tesoro, stock, expediciones, edificios, `event_log` y RNG).

| Archivo | Contenido | SHA-256 |
|---|---|---|
| `r2_ayuda_expedicion.png` | Ayuda contextual «?» de expedición: flujo paso a paso (PASO 1 destino, PASO 2 mercaderes/capital, PASO 3 confirmar) | `9c3dfbee0db8ef79731caaff660f47e68bee866fcacb9ef1e9bdf1e46497bb30` |
| `r2_boletin_economico.png` | Boletín de Otoño 1337: ingresos/gastos reales, evento RNG, expedición resuelta y obra de talleres terminada (madera 10→12) | `51d7ec0c62faefa7ea32e3de779d855d49e757c432b2496ee897634f32b4760e` |
| `r2_boletin_trimestral_q1.png` | Boletín de Primavera 1337: desglose económico real, evento RNG y construcción de 500 oro | `1ee80437fb123a411f74b742c89133876572f5ef9b3a35935b5b1af5f9d2397c` |
| `r2_cargar_partida.png` | Cargar partida: Ranura 1 restaura tesoro, stock, edificios, expediciones, RNG y HUD | `0a6fd5eb9fec072c4002a4d32966ae88a7ab2694a0c1772e31c1e5b6fda65678` |
| `r2_consejo_economia.png` | Consejo, ministerio de Economía: las 4 acciones habilitadas en R2 y hoja de ruta | `68c132cc69aa4cc60b59d50d311d3ab1b6a54ab1cdfdafafa5bc7e90f10ff347` |
| `r2_construccion_cola.png` | Construir: Talleres en cola en Borgoña (500 oro, 3 PG, 3 trimestres); cola visible y botón deshabilitado durante la obra | `9aebd9b05d78f9067538daacb653bd9e60dd576e13009510975f2a9ff75d3251` |
| `r2_expedicion_enviada.png` | Expedición enviada a Burgos: 2 mercaderes y 480 oro comprometidos; retorno al final del trimestre Otoño 1337 | `71c6eac9d48fe052662708b064944b233290751ac55a371c4f3bb530276d8e88` |
| `r2_expedicion_paso_1_destinos.png` | Expedición paso 1: destinos ajenos ordenados por beneficio esperado con la función de mejor comercio | `27535aae6756ec4a1e2d0221437977e2beb8e5247c14268ec587b5fc606cb116` |
| `r2_expedicion_paso_2_estimacion.png` | Expedición paso 2: destino Burgos, 2 mercaderes y 500 oro; mejor bien Caballos, capital 480, beneficio esperado 151 y riesgo 20 % | `b08038c0598868723a95a7da89a9b6e7d7083ec82654e1e5ee0df1d4a73bc7a4` |
| `r2_expedicion_paso_3_confirmar.png` | Expedición paso 3: resumen completo (destino, mercaderes, capital, retorno, riesgo y beneficio esperado) y confirmación | `6dd43b1524606cb6f3ec132b129d2da85f0392e21bf75d70d3e623cc03ce6576` |
| `r2_guardar_partida.png` | Guardar partida: Ranura 1 guardada con metadatos de la campaña (versión 2) | `e31673b2afc2b9d1f3924858c01ebfbf4f6c47957d0c20b9294c56974aacbda9` |
| `r2_mapa_campana_1337.png` | Mapa de la campaña Dos Coronas 1337 con 47 regiones coloreadas por facción | `ccc79c10686aff311981fd72353b68149c2ec7870d586882b6bc85d432fab114` |
| `r2_mapa_campana_1338.png` | Mapa de la campaña en Primavera 1338 con el estado económico de Francia (47 regiones) | `0a6fd5eb9fec072c4002a4d32966ae88a7ab2694a0c1772e31c1e5b6fda65678` |
| `r2_mapa_campana_invierno_1337.png` | Mapa de la campaña en Invierno 1337 tras resolver expedición y taller; tesoro y stock actualizados | `71379442fa3728dc2295cbc6c414d74d101b6bb74a2d91043827778007a7f38d` |
| `r2_mapa_region_propia.png` | Mapa de campaña con Borgoña seleccionada: ficha económica de región propia (tesoro 8000, oficio Artesanía) | `43ababfd46adf89c92195faaeaf2234f35fdbf78a963c0e23b8032b12c132f78` |
| `r2_mercado_bienes.png` | Mercado del reino: 12 bienes con icono, precio regional, stock y botones Comprar/Vender | `3258e41081a38ad08e5d45c34509f12cf713219260fb419dfa02624dc044b1ca` |
| `r2_mercado_bloqueado_sin_mercaderes.png` | Consejo: intento de abrir mercado sin mercaderes; aviso en EconomíaFeedback y en el Consejero; PG intactos | `f334514c86716eec4ad5c9d1af669c5eaab4220b235a210453239434a1f8c0be` |
| `r2_mercado_operacion.png` | Mercado tras comprar 1 grano: tesoro 7990 oro, stock 13, feedback real de la operación | `cc285e8743c29468a3cba020163043486caca3b50fd743e96d565ffbe20520e9` |
| `r2_oficios.png` | Asignar oficios: Bretaña (región propia) cambia a Comercio; coste 1 PG y producción futura | `8509eca31ecbadde6e8c12ed07932bf1856925092a4c24b862d1657faca48a61` |

## 8. Arte OMG — manifiesto y hashes

Manifiesto completo: [`content/tsb/art/manifest.json`](../../content/tsb/art/manifest.json). Previews y aprobaciones: [`docs/qa/evidence/r2/art_previews/`](evidence/r2/art_previews/).

| Asset | Archivo final | Dimensiones | SHA-256 |
|---|---|---|---|
| `icon_grano` | `icons/grano.png` | 1024x1024 | `45236dc7048f1a9b9955ccc96a0ab0563c1b7d09163b74a6b852b5f43c258bab` |
| `icon_pescado` | `icons/pescado.png` | 1024x1024 | `e0277d7ec597bd61b735d1745284baaf357b16c547d94481b3b46fc0fed7bf67` |
| `icon_sal` | `icons/sal.png` | 1024x1024 | `991709c58cefac3189527da1e660891a315c9066e6d1f97b4b02528dc13bcd77` |
| `icon_madera` | `icons/madera.png` | 1024x1024 | `f464d58bdcb5a54b17b75a54555e52a0477c7efd4c21942a9c493ed300e61b21` |
| `icon_lana` | `icons/lana.png` | 1024x1024 | `27fbe748c5ba05425849dde9f8aabbd7e89b16e3216a45ca37e2957b78fa8d9b` |
| `icon_vino` | `icons/vino.png` | 1024x1024 | `0c88e4913c4857ff3fdb2e090ff763329cc06b974343d7fece53ca3fbc4e14c5` |
| `icon_hierro` | `icons/hierro.png` | 1024x1024 | `e6fda971e16f6ae8bfb56c5871f3498d74dbb92f6fe3ebc292142edd203a353f` |
| `icon_pieles` | `icons/pieles.png` | 1024x1024 | `b6e81b2a9959a955636d1d0d470b4122b3fc15c768fe6876997fc795342b1758` |
| `icon_armas` | `icons/armas.png` | 1024x1024 | `f3e9f30711eead6dd485a0fdf97c3134b0dc92b28dc00e802cc1cbc6dc76ce00` |
| `icon_caballos` | `icons/caballos.png` | 1024x1024 | `11d3ce714ec38386d262e01db256802a3382065b150304cc7dbc4fb38b68c3f9` |
| `icon_seda` | `icons/seda.png` | 1024x1024 | `a12276c1b1c01961cc96c585aaf744bf65983ec764e76e68dda26ec4bf1db7a1` |
| `icon_especias` | `icons/especias.png` | 1024x1024 | `cdaac78f6b3ef7344b3226af85a8b91782cc6e2e3afd3b4b71a497d70dfccaf1` |
| `market_bg` | `market_bg.png` | 1920x1080 | `1205fef52c6131185fdeb4c7c23b3cfe8e3fa9431153d60a92797df7bb89261b` |
| `advisor_economy` | `advisor_economy.png` | 1024x1024 | `a3c3c131204300c3935282620744d46cca044879577d56cf8ad321d97fd430de` |

## 9. Uso de capacidades OMG

- **Sesión/cuenta:** OMG `0.0.0-beta.6.4`; cuenta `horaciomartinez-svg` autenticada; sin suscripción OhMyGame. El usuario configuró una clave del plugin OpenRouter (`openrouter 0.1.3`) para imagen. `omg models` final: 3 modelos de imagen OpenRouter, 3 de vídeo, 2 de 3D (cuenta) y audio none; el único modelo usado fue `openrouter/openai/gpt-image-2.5-flare`.
- **Generación:** 14 llamadas MCP `mcp__ohmygame__gen_image` → 14 jobs `gen_image` `succeeded` (12 íconos, 1 fondo, 1 retrato). Ningún otro modelo ni generación de vídeo/audio/3D.
- **Verificación/MCP:** en R2 el lead hizo 4 llamadas MCP `godot_run` (2 previas a AG-4 y 2 finales: 30 frames de escena principal y 240 frames del loop R2), todas exit 0. `omg jobs --limit 200` (historial completo; incluye R1, R2 y las consultas de la auditoría): **14 `gen_image`** (todos `succeeded`), 12 `godot_run` (los 2 de R1, los 4 de R2 del lead y los de la auditoría en su copia) y consultas de solo lectura (`models`, `status`, `doctor`, `plugin_list`, `mcp_clients`, etc.); ningún job en ejecución. `omg status` final: `Jobs running: 0`, `Folder: C:\Proyectos\gk2f`. `omg jobs` no muestra el modelo por job: que los 14 usaron el único `openrouter/openai/gpt-image-2.5-flare` se acredita con el manifiesto, aprobaciones, `prompts.json` y `omg_models.txt`.
- **Conteo de cliente:** `omg mcp-clients` final: `dsh-mcp-manager  last 2026-12-29T06:26:01.804Z, 38 tool calls` (acumulado; 18 al cierre de R1). Evidencias: `omg_models.txt`, `omg_jobs.txt`, `omg_status_final.txt`, `omg_mcp_clients.txt`, `omg_doctor.txt`.
- No se usó el servidor MCP `godot` ajeno a OMG.

## 10. Desviaciones, límites y notas

- **Mapa:** se usa el dataset completo de la campaña 1337 disponible en TSB-2: **47 regiones**. El GDD TSB-2 menciona ~60 regiones y una expansión futura a 70–75; R2 toma las 47 originales existentes (con anillos y adyacencias) y no inventa regiones nuevas. La ampliación queda para R3/R5 si el content pack crece.
- **Facciones:** 14 facciones con regiones en 1337 (las 14 dueñas del mapa TSB); solo Francia es jugable en R2. `campaigns.json` conserva los escenarios 1402 y 1453 como congelados/deshabilitados y sin facciones jugables; `factions.json` contiene solo las 14 facciones de 1337. El GDD enumera 8 jugables + 8 IA; R2 no habilita selección de otras facciones ni IA estratégica completa.
- **Arte:** el modelo de imagen de OMG requirió que el usuario iniciara sesión y añadiera una clave de proveedor; no había modelos de imagen al inicio de la fase. El fondo se generó a 1536×864 y se reescaló con Lanczos a 1920×1080 para cumplir el tamaño; se conserva el original y se documenta en el manifiesto/aprobación. Los íconos y el retrato se generaron a 1024×1024. No se rechazó ningún asset.
- **R1 UI smoke:** queda histórico; ver C9. R1 harness sigue verde. R1 loop smoke no se re-ejecutó como criterio de R2.
- **RNG:** el estado se guarda como string decimal; el harness de secuencia lo verifica. La IA mínima es determinista y no consume RNG; los eventos y resultados de expedición sí.
- **Expediciones:** el resultado es probabilístico con el RNG de la partida; el test de UI/loop observa el resultado real de la semilla 1337, no fuerza un resultado concreto. La estimación es determinista y el retorno ocurre a los N=2 trimestres.
- **Boletín:** «Apoyo» y «Corte» son textos informativos R2 (no hay sistema de apoyo popular en R1/R2); «Ingresos y gastos» y «Eventos» son reales. Las categorías R1 se conservan.
- **R1 mapa de muestra:** `data/regions.json` permanece como fixture del harness R1 y para cargar saves v1; el juego de R2 usa `content/tsb/data/regions.json`. Un save v1 no se convierte en campaña TSB-2.
- **Mapa/etiquetas:** algunas etiquetas se solapan ligeramente en zonas densas (Flandes/Normandía/Isla de Francia, Génova/Toscana/Lombardía); el mapa completo y las fichas son legibles. Mejora estética opcional.
- **Sin sistemas R3–R4:** no hay reclutamiento, ejércitos, movimiento, batallas, familia ni diplomacia jugables; acciones deshabilitadas con fase. Sin audio/música, sin exportación web, sin escenarios 1402/1453.
- **`Engine`:** sigue siendo un autoload con nombre de clase nativa; acceso por `/root/Engine` tipado `TurnEngine`; el harness instancia las clases reales de State/Save/Engine/Economy/UI (los autoloads del proyecto también están disponibles).
- **Datos TSB:** `IMPORT_MANIFEST.md` registra que `trade_goods.json` no se usó; el mapa/facciones se transformaron a partir de datos originales TSB con hashes y commit `b9edaf6`/`fase-5b`.
- **Ruta de muestra R1 / saves v1 (corrección AG-4 M1):** la Economía solo existe en la campaña «Dos Coronas»; el Consejo deshabilita las 4 acciones con aviso cuando `is_campaign` es falso y `EconomySystem._player_only` rechaza con `campaign_only` antes de tocar PG, oro o stock (R2-274…R2-282). Un save v1 sigue cargando como muestra R1 sin convertirse en campaña.
- **Volumen de mercado:** «mercaderes × 5» se aplica **por operación** de compra/venta, no como cupo acumulado del trimestre; la UI lo indica («por operación») y `_trade_volume` se recalcula en cada operación. Decisión aceptada tras AG-4 y documentada aquí.
- **Cola de obra:** cada elemento de `build_queue` avanza en paralelo por región (no es una cola FIFO estricta entre mejoras distintas); el prompt solo exige cola visible y efecto al terminar, que se cumplen (la UI muestra la cola y el estado).
- **Capturas:** `r2_cargar_partida.png` es idéntica byte a byte a `r2_mapa_campana_1338.png` (misma imagen del mapa tras cargar Ranura 1); la carga se verifica por aserciones del UI smoke.
- **Aserciones reforzadas tras AG-4:** el precio de seda se comprueba como distinto por zona (sin tolerancia trivial), la cobertura de íconos compara el conjunto exacto de `good_id` con `goods.json`, y se eliminó un bucle muerto en la prueba de IA determinista (el determinismo se prueba en las aserciones siguientes).
- **Pureza de datos:** se retiró el caso especial «Tierras Altas» de `ui/map_view.gd` (la abreviatura genérica por « y » ya produce el mismo resultado) y la pantalla de mercado lee el volumen con `eco.get_market_volume(faction_id)` en vez de duplicar la constante 5.
- **Finales de línea (hallazgo de la verificación post-push, corregido):** el primer clon público del tag en Windows aplicó el `core.autocrlf=true` global y convirtió los JSON de `content/tsb/data/` a CRLF, con lo que cambió su SHA-256 y falló la aserción R2-055 (`IMPORT_MANIFEST.md`); también provocó ruido en los `.import`. Se añadió `.gitattributes` con `* text=auto eol=lf` y binarios PNG, se enmendó el commit de R2 y se movió el tag; el clon público posterior verifica 194/0, 308/0 y árbol limpio.

## 11. Pendientes de acción humana

**Para cerrar R2: ninguno.** El usuario ya aprobó los tres lotes de arte y configuró la clave de imagen; el commit, tag y publicación se realizan al final de esta fase.

**Notas para fases siguientes:**

1. R3 debe habilitar Militar por la misma API de gating/PG y añadir sus órdenes/acciones; no debe tocar las de R2 sin pruebas.
2. Si se amplía el content pack a 60–75 regiones, actualizar `regions.json`, schemas, `IMPORT_MANIFEST.md` y las pruebas de mapa.
3. R4 deberá implementar Familia y Diplomacia; el apoyo popular real puede enriquecer la categoría «Apoyo» del boletín.
4. Para R5/R6 conviene calibrar precios/riesgo/IA con simulaciones largas y añadir una prueba de interacción real de ventana (el UI smoke usa `pressed.emit()` y la escena real).

## 12. Auditoría independiente AG-4

**Auditor:** subagente `ag4-r2`, solo lectura e independiente del reporte. **Fecha:** 2026-12-29 (America/Mexico_City), sobre el working tree de R2 sin commit (HEAD `e5b26260`), antes del tag; snapshot a las 00:11 local. **Método:** verificación propia del prompt R2, código, datos, arte, evidencia y TSB; ejecución de import + harness R1 + harness R2 + loop R2 + arranque de escena principal en copia limpia temporal sin `.git`/`.godot`/`.ohmygame` (logs en `C:\Proyectos\gk2f_r2_evidence\ag4\`). El UI smoke **no** se re-ejecutó (sobrescribe evidencia): se validó por log, código, hashes y revisión visual. No se leyó ningún informe REA ni se modificó el repo, TSB o la evidencia. Durante la auditoría el lead actualizó README, decisiones y el reporte (hecho registrado por el auditor; sin efecto en el producto).

**Veredicto: C1–C10 PASS con observaciones.** 0 BLOQUEANTES; 1 MAYOR (ruta legacy v1/muestra R1) y 4 MENORES, todos corregidos o documentados antes del tag; observaciones de cierre resueltas en su mayoría.

| Criterio | Veredicto AG-4 | Comprobación independiente principal |
|---|---|---|
| C1 | PASS | Content pack completo y 8 schemas 2020-12 válidos; 12 bienes / 6 zonas / 14 facciones (solo Francia) / 47 regiones / 4 mejoras / 3 oficios / 4 eventos / 130 referencias de adyacencia; SHA-256 de origen TSB y destino coincidentes; `trade_goods.json` no usado. |
| C2 | PASS con observaciones | Anclas y precios regionales verificados; grano interzonal 10,26 vs intrazonal 8,55 (×1,20); producción de 3 regiones con cifras; mejor comercio (caballos, 16 u., 960 capital, 1457 ingreso, 497 bruto, riesgo 0,20, 302 esperado); caminos ×0,8 (0,20→0,16→0,128); mercado sin mercaderes devuelve `no_merchants` sin gastar PG. Volumen de mercado por operación. |
| C3 | PASS con observaciones | 4 acciones habilitadas y con PG vía `issue_order`; UI smoke 278/0 con compra/venta, oficios con rechazo en región ajena, expedición en 3 pasos resuelta en Q3 y construcción con cola/coste/efecto. **M1:** en la muestra R1 (save v1) las acciones seguían habilitadas y gastaban PG/oro sin resolverse (corregido). |
| C4 | PASS | Boletín real con desglose (captura Q3 verificada: +520, Tesoro 7370, mantenimiento −140, retornos +631, obra terminada), 5 categorías, evento RNG por trimestre, ayuda PASO 1/2/3 y Consejero por paso. |
| C5 | PASS con observaciones | `SAVE_VERSION=2`; save→load→continuar reproduce eventos, RNG y hash canónico; migración v1 con defaults y RNG re-sembrado; UI guarda/carga Ranura 1 y restaura estado. El fixture v1 era sintético (corregido: ahora es un save v1 real archivado de `gk2f-r1`). |
| C6 | PASS | 14/14 SHA-256 y dimensiones verificados contra manifiesto, previews y `approval.json`; decisiones de usuario literales en los 3 lotes; `omg jobs` = 14 `gen_image`; arte integrado y visible en mercado/boletín/Consejo; prompts originales y sin marcas; 14 `.import`. |
| C7 | PASS | `es.json` 14 secciones; schema válido; los 160 keys estáticos de UI/economía resuelven; pantallas nuevas sin literales visibles. Menor: «Tierras Altas» hardcodeado en `ui/map_view.gd` (corregido). |
| C8 | PASS | IA determinista sin RNG; tras 6 trimestres ≥3 tesoros y ≥3 stocks cambian; 13 facciones IA; loop de 8 trimestres termina 1339 Q1 con 2 crónicas. |
| C9 | PASS con observaciones | R1 194/0 y R2 297/0 (en el snapshot auditado, antes de la corrección M1; **308/0** tras las correcciones) reproducidos en copia limpia con aserciones idénticas a `harness.log`; loop exit 0 con `state_sha256=7e2118ba…`; UI smoke 278/0 (log) y 19 PNG 1920×1080 con hashes/bytes/dims coincidentes con manifiesto y `SHA256SUMS`; copia limpia con 0 archivos nuevos fuera de `.godot`. Dos capturas byte-idénticas (18 únicas). |
| C10 | PASS con observaciones | TSB 6053 / 2 571 107 754 bytes, 0 altas/bajas/cambios (comparación completa contra CSV base), sin `.git` raíz, `.git` anidado preexistente intacto; sin REA; MIL/FAM/DIP deshabilitados con fase; D-088/089/090 y skill presentes; R1 y su evidencia intactos; `.godot`/`.ohmygame` ignorados. `STATUS.md` seguía en R1 (actualizado). |

### Hallazgos y resolución

| # | Severidad | Hallazgo AG-4 | Resolución en el cierre |
|---|---|---|---|
| 1 | **MAYOR** | **M1 — Economía habilitada en la ruta legacy v1/muestra R1.** `EconomySystem._player_only` no exigía `is_campaign`; `council_screen.gd` creaba las 4 acciones habilitadas en cualquier partida. Reproducido: con `new_game("francia")` (`is_campaign=false`), `assign_craft` gastaba 1 PG y `queue_build` 300 oro, pero `end_turn()` devolvía `economy_result={}` y la obra nunca terminaba. | **Resuelto:** `council_screen.gd` muestra las 4 acciones de Economía deshabilitadas con aviso (`council.economy_unavailable`, `council.disabled_campaign`) cuando `not state.is_campaign`, y `_on_economy_action_pressed` rechaza defensivamente; `EconomySystem._player_only` devuelve `campaign_only` antes de tocar PG/oro/stock; nuevo error traducido `errors.campaign_only`. Test R2-274…R2-282: muestra R1, rechazo de las 4 acciones y cero gasto de PG/oro/oficio/cola. R1 194/0, R2 308/0, UI smoke 278/0. |
| 2 | MENOR | **m1 — Fixture v1 sintético** (`tests/run_r2_tests.gd`): se derivaba de `to_dict()` y se borraban claves R2; no se cargaba un save v1 real. | **Resuelto:** se archivó un save v1 auténtico generado con el código del tag `gk2f-r1` en `tests/fixtures/r2_save_v1_real.json` (cabecera versión 1, semilla 777, trimestre 3, tesoro 8000, 12 regiones, sin `campaign_id`/`rng_state`/`rng_position`/`economy`); la prueba lo carga y conserva las mismas comprobaciones (R2-260…R2-273). |
| 3 | MENOR | **m2 — Volumen de mercado por operación**, no acumulado por trimestre: 4 compras de 20 con 4 mercaderes (80 u.) pasan. | **Aceptado y documentado:** «mercaderes × 5» es el máximo por operación (la UI ya lo indicaba en `es.json`); precisado en §4.2 y §10. No se cambió el comportamiento. |
| 4 | MENOR | **m3 — Redacciones:** D-088 «tiradas de la IA» (la IA no consume RNG); D-090 «el arte se ve en las 19 capturas»; plan §2.5 «mayor margen» vs implementación «mayor beneficio esperado»; README atribuía el cambio por hora a `r2_cargar_partida.png`. | **Resuelto:** D-088, D-090, plan y README corregidos; `get_best_trade` elige mayor beneficio esperado (`round(bruto × (1 − riesgo) − capital × riesgo × loss_ratio)`), como ya decían D-089, §4.2 del reporte y el código. |
| 5 | MENOR | **m4 — Pureza de datos:** `ui/map_view.gd` hardcodeaba «Tierras Altas»; `market_screen.gd` duplicaba la constante 5. | **Resuelto:** se eliminó el caso especial (la regla genérica por « y » produce el mismo resultado); se añadió `EconomySystem.get_market_volume(faction_id)` y la pantalla de mercado lo usa. |
| 6 | OBSERVACIÓN | **O1 —** `r2_cargar_partida.png` y `r2_mapa_campana_1338.png` comparten SHA-256 (`0a6fd5eb…`); 19 archivos, 18 imágenes únicas. | **Documentado** en §7, §10 y README; la carga se verifica por aserciones (tesoro/año/trimestre/stock/expediciones/edificios/event_log/RNG). No se añadió una captura nueva de la pantalla de carga. |
| 7 | OBSERVACIÓN | **O2 —** Aserciones débiles: ratio de seda con tolerancia ±0,25; bucle muerto en la prueba de IA; cobertura de íconos débil. | **Resuelto:** la seda se comprueba como distinta por zona; la cobertura de íconos compara el conjunto exacto de `good_id` con `goods.json`; se eliminó el bucle muerto (el determinismo se prueba con dos partidas). |
| 8 | OBSERVACIÓN | **O3 —** La cola de obra avanza en paralelo por región (no FIFO estricta entre mejoras distintas). | **Aceptado y documentado** en §10; el prompt solo exige cola visible y efecto al terminar, y ambos se cumplen. |
| 9 | OBSERVACIÓN | **O4 —** `omg_jobs.txt` no muestra el modelo por job. | **Aclarado** en §9 y C6: el modelo único se acredita con `manifest.json`, `approval.json`, `prompts.json` y `omg_models.txt`; `omg jobs` acredita los 14 `gen_image` `succeeded`. |
| 10 | OBSERVACIÓN | **O5 —** Cierre pendiente del lead: `STATUS.md` aún en R1; placeholders §12/§13; commit/tag/push. | **Resuelto:** `STATUS.md` actualizado a R2 CERRADA; §12 y §13 completados; commit final, tag anotado `gk2f-r2`, push y verificación desde el clon público ejecutados al cierre. |
| 11 | OBSERVACIÓN | **O6 —** Las aprobaciones de arte se verificaron como registro (`approval.json`), no como conversación; el auditor no tiene acceso al chat. | **Limitación declarada:** las tres decisiones literales del usuario están registradas en `art_previews/lot_{a,b,c}/approval.json` con fechas anteriores a la integración; el lead confirma que provienen de las respuestas del usuario en la sesión. |

### Re-verificación tras las correcciones

- Harness R1 (regresión): **`PASS=194 FAIL=0`**, `R1_HARNESS_OK`, sin errores — [`evidence/r2/harness.log`](evidence/r2/harness.log).
- Harness R2: **`PASS=308 FAIL=0`**, `R2_HARNESS_OK` (R2-001…R2-308; nuevos R2-260…R2-282) — mismo log.
- UI smoke R2: **`PASS=278 FAIL=0 CAPTURES=19`**, `GK2F_R2_UI_SMOKE_OK`, sin `ERROR`/`WARNING`/`SCRIPT ERROR`/`FAIL`; 19 capturas 1920×1080 regeneradas tras la corrección — [`evidence/r2/ui_smoke.log`](evidence/r2/ui_smoke.log), hashes en §7.
- Loop R2: `exit 0`, `GK2F_R2_LOOP_SMOKE_OK year=1339 quarter=1 chronicle=2 events=8 rng_position=9 treasury=7343 state_sha256=7e2118ba…`.
- MCP `godot_run` final: escena principal 30 frames `exit 0`; loop R2 240 frames `exit 0` — [`mcp_godot_run_main.log`](evidence/r2/mcp_godot_run_main.log), [`mcp_godot_run_loop.log`](evidence/r2/mcp_godot_run_loop.log).
- Copia limpia sin `.git` ni `.godot`: import `exit 0`; 0 archivos nuevos fuera de `.godot`; R1 194/0; R2 308/0; loop R2 `exit 0`; UI smoke 278/0 con 19 capturas; sin `.import` en evidencia — [`clean_copy_check.log`](evidence/r2/clean_copy_check.log).
- TSB: 6053 archivos / 2 571 107 754 bytes, 0 altas/bajas/cambios; `.git` raíz ausente; repo anidado preexistente intacto — [`c10_tsb_integrity_check.txt`](evidence/r2/c10_tsb_integrity_check.txt).

### Límites de la auditoría

- AG-4 no re-ejecutó el UI smoke ni los MCP `godot_run`/`gen_image`; los validó por log, código, hashes y revisión visual, y reprodujo harness R1/R2/loop/arranque en su copia temporal.
- No verificó la autoría humana de las aprobaciones de arte (sin acceso al chat) ni leyó informes REA.
- La copia temporal de AG-4 fue eliminada; sus logs están en `C:\Proyectos\gk2f_r2_evidence\ag4\`.


## 13. Anexo — Texto exacto para verificación externa (KIMI)

```text
KIMI: verifica externamente la Fase R2 (Economía jugable) de GK2F.

Repositorio público: https://github.com/horaciomartinez-svg/gk2f
Tag a verificar: gk2f-r2 (rama main). Base R1: tag gk2f-r1 (commit e5b26260).
Reporte principal: docs/qa/r2_report.md
Evidencia: docs/qa/evidence/r2/ (harness.log, ui_smoke.log, clean_copy_check.log, logs MCP, 19 capturas 1920x1080, capture_manifest.json, SHA256SUMS, c10_tsb_integrity_check.txt, omg_models.txt, omg_jobs.txt, omg_status_final.txt, omg_mcp_clients.txt, art_previews/).
Especificación autorizada: docs/gdd/GDD_Motor_GK2_Fiel_v1.md, docs/gdd/GDD_TSB2_Sobre_Motor_GK2F_v1.md, docs/gdd/prompt_DSH_GK2F_R2_economia_v1.md. No leas, copies ni publiques REA_GK2_report.md.

Entorno: Windows 11 x64; Godot 4.7.2.stable en C:\Godot (no modificar); OMG 0.0.0-beta.6.4 con plugin oficial godot 0.1.5 y plugin openrouter 0.1.3; servidor MCP ohmygame (stdio, C:\Users\horac\AppData\Local\omg\bin\omg.exe mcp) con cwd C:\Proyectos\gk2f en DSH. No uses el servidor MCP godot ajeno a OMG.

Qué se declara:
1. C1 PASS: content pack content/tsb/ completo y validado: 47 regiones de la campaña 1337, 14 facciones con regiones en 1337 (solo Francia playable), 12 bienes con precios ancla exactos (grano 10, pescado 12, sal 15, madera 15, lana 25, vino 30, hierro 35, pieles 40, armas 60, caballos 60, seda 70, especias 80), 6 zonas culturales con recargo interzonal 0,20, 4 mejoras (granero, mercado, talleres, caminos), 3 oficios (agricultura, artesanía, comercio) y 4 eventos; 8 schemas JSON Schema 2020-12 validados en harness; ENABLED_CAMPAIGNS = ["dos_coronas_1337"] y escenarios 1402/1453 congelados; IMPORT_MANIFEST.md con SHA-256 de origen y destino (regions/map_borders/factions derivados de TSB, commit b9edaf6, tag fase-5b; trade_goods.json de TSB no se usó); sin REA.
2. C2 PASS: paridad económica: mercado bloqueado sin mercaderes (no_merchants, sin gastar PG); 12 precios base exactos; precios regionales de Isla de Francia verificados uno a uno (10,00; 13,20; 15,00; 15,00; 28,75; 34,65; 36,75; 40,00; 69,00; 60,00; 75,60; 86,40); recargo interzonal del grano 10,26 frente a 8,55 (×1,20 exacto); producción oficio×terreno×cultura×Köppen verificada con cifras en tres regiones (Isla de Francia comercio: 2 seda, 1 especias, 18 oro; Normandía agricultura con granero: 14 grano, 1 sal, 6 lana, 4 vino; Borgoña artesanía: 10 madera, 2 hierro, 5 pieles, 2 armas, 1 caballos); get_best_trade Isla de Francia→Burgos con 4 mercaderes y 1000 oro = caballos, 16 unidades, capital 960, ingreso 1457, margen bruto 497, riesgo 0,20, beneficio esperado 302; caminos reducen el riesgo 0,20→0,16→0,128; expedición a N=2 trimestres con retorno de oro, mercancías o pérdida mediante RNG persistido.
3. C3 PASS: las 4 acciones de Economía del Consejo están habilitadas, pasan por can_issue_order/issue_order de R1 y consumen PG. Mercado (1 PG, una vez por trimestre): UI compra/venta real contra tesoro y stock (tesoro 8000→7990→8000; stock de grano 12→13→12), 12 bienes con icono y precio regional, bloqueo sin mercaderes con mensaje y Consejero. Oficios (1 PG): Bretaña→Comercio (PG 37→36); reasignación en region_londres (Inglaterra) rechazada con foreign_region sin gastar PG (test). Expedición (2 PG): flujo guiado de 3 pasos (destino, mercaderes/capital con estimación de mejor comercio y riesgo, confirmar); 2 mercaderes/500 oro → caballos, capital 480, beneficio esperado 151, riesgo 20 %; se resuelve en Q3 (N=2), no antes; segundo envío en el mismo trimestre rechazado; tras 4 órdenes (1+1+2+3 PG) quedan 34 PG de 38. Construcción: talleres en Borgoña (500 oro, 3 PG, 3 trimestres), cola visible, madera de Borgoña 10→12 al completarse, boletín «Obras terminadas: Talleres (Borgoña)»; rechazos foreign_region, already_built, invalid_improvement, insufficient_gold, in_queue sin gastar PG. Cero botones muertos; MIL/FAM/DIP siguen disabled=true con fase R3/R4; escenarios 1402/1453 congelados.
4. C4 PASS: boletín trimestral real con 5 categorías; «Ingresos y gastos» desglosa producción, oro de comercio, mercado, expediciones, salarios y mantenimiento, construcción y resultado; captura Q3: «Producción del trimestre: Grano +32, Pescado +7, Sal +5, Madera +12, Lana +14, Vino +12, Hierro +3, Pieles +6, Armas +2, Caballos +1, Seda +3, Especias +2», «Oro de comercio producido: +29 oro», «Mercado: ventas +0 oro · compras −0 oro», «Expediciones: capital −0 oro · retornos +631 oro», «Salarios y mantenimiento: −140 oro», «Construcción: −0 oro», «Resultado del trimestre: +520 oro · Tesoro: 7370 oro», franja de 12 iconos OMG de producción, «Eventos» con «Obras terminadas: Talleres (Borgoña)». Eventos económicos por trimestre elegidos por RNG (abundancia, escasez, feria, calma) con event_log persistido. Ayuda «?» de expedición paso a paso (PASO 1/2/3) y Consejero que explica cada acción nueva.
5. C5 PASS: RNG persistido: GameState guarda rng_state (estado de 64 bits en decimal) y rng_position; SAVE_VERSION=2 y load_game acepta versiones 0/1/2. Secuencia de 7 trimestres (3 antes de guardar + 4 después) idéntica con y sin save→load: mismos ids de evento, mismo rng_position, mismo hash canónico final; event_log y estado económico sobreviven al roundtrip; dos rng_float() tras cargar reproducen los mismos valores. Migración v1 con fixture real (cabecera 1, sin campos R2): carga como muestra R1 (campaign_id=muestra_r1, is_campaign=false), conserva trimestre/tesoro, RNG re-sembrado con rng_position=0 y defaults económicos (stock 12×12, oficio/edificios/cola). La UI guarda en Ranura 1, avanza un trimestre, carga Ranura 1 y restaura año/trimestre/tesoro/stock/expediciones/edificios/event_log/RNG; capturas r2_guardar_partida.png y r2_cargar_partida.png.
6. C6 PASS: 14 assets OMG aprobados por el usuario en 3 lotes antes de integrar: (a) 12 iconos de bienes 1024x1024, (b) fondo de mercado 1920x1080 (generado a 16:9 nativo 1536x864 y reescalado con Lanczos, sin recorte ni retoque de contenido), (c) retrato del Consejero de economía 1024x1024; decisiones registradas en docs/qa/evidence/r2/art_previews/lot_{a,b,c}/approval.json («Aprobar el lote (a) completo», «Aprobar el lote (b)», «Aprobar el lote (c)»), previews y prompts exactos en lot_*/prompts.json y contact_sheet.png, sin rechazos (rejected: []). content/tsb/art/manifest.json registra los 14 assets con SHA-256, prompt exacto, herramienta/modelo, fecha, autoría «OMG generado», originalidad, lote y aprobación. omg jobs --limit 200 (historial completo): 14 gen_image (todos succeeded), 12 godot_run (los 2 de R1, los 4 de R2 del lead —2 previos a AG-4 y 2 finales— y los de la auditoría en su copia) y consultas de solo lectura; ningún job en ejecución (omg status: Jobs running 0). omg jobs no muestra el modelo por job: que los 14 usan el único openrouter/openai/gpt-image-2.5-flare (OMG/plugin openrouter 0.1.3) se acredita con content/tsb/art/manifest.json, los approval.json/prompts.json y omg_models.txt. omg mcp-clients: dsh-mcp-manager 38 tool calls acumuladas (18 al cierre de R1). Arte usado en UI: fondo + 12 iconos + retrato en Mercado, retrato en Consejo de Economía y franja de iconos de producción en el boletín; sin placeholders planos en pantallas de economía.
7. C7 PASS: textos nuevos externalizados en content/tsb/text/es.json (14 secciones, 287 claves de texto y 26 códigos de error; schema text.schema.json validado); patrón: Economy.text("clave.con.puntos", vars) con variables {nombre}; errores del motor por código traducidos con errors.<codigo>; las 4 pantallas nuevas (market, crafts, expedition, build) no tienen literales nuevos de texto visible y usan eco_text/eco.text; quedan literales R1 preexistentes en archivos R1 (permitidos por el prompt).
8. C8 PASS: IA mínima automática de las 13 facciones no jugables con regiones: producen con la misma función, pagan mantenimiento, venden la mitad del excedente sobre 8 unidades a base×0,85 y compran grano hasta 11 si el tesoro lo permite; sin RNG. Test headless de 6 trimestres: ≥3 facciones cambian tesoro y ≥3 cambian stock; la facción jugadora no cambia; dos partidas con la misma semilla dan los mismos tesoros IA. El loop R2 de 8 trimestres corre con IA real y termina en 1339 con 2 crónicas.
9. C9 PASS: harness R1 de regresión: PASS=194 FAIL=0 R1_HARNESS_OK (tests/run_tests.gd sin cambios); harness R2: PASS=308 FAIL=0 R2_HARNESS_OK con aserciones numeradas R2-001…R2-308; UI smoke R2: PASS=278 FAIL=0 CAPTURES=19 GK2F_R2_UI_SMOKE_OK, sin ERROR/SCRIPT ERROR/WARNING/FAIL, 19 capturas 1920x1080 en docs/qa/evidence/r2/ con capture_manifest.json y SHA256SUMS; smokes MCP: escena principal 30 frames exit 0 y loop R2 (res://tests/loop_smoke_r2.tscn) 240 frames exit 0 con GK2F_R2_LOOP_SMOKE_OK year=1339 quarter=1 chronicle=2 events=8 rng_position=9 treasury=7343 state_sha256=7e2118ba0899a10ca8f56a32840a62b6a019883b917eae06c1c8e59fe5f42de1; copia limpia sin .git ni .godot: import exit 0, 0 archivos nuevos fuera de .godot, R1 194/0, R2 308/0, loop exit 0, UI smoke 278/0 con 19 capturas, sin .import en evidencia (clean_copy_check.log). En un clon nuevo ejecutar una vez "godot --headless --editor --path . --import --quit" antes de los tests (registra class_name; .godot/ no se versiona). El UI smoke R2 escribe sus 19 capturas, manifest y SHA en docs/qa/evidence/r2/: al regenerarse cambia r2_guardar_partida.png (incluye la hora de guardado) y se reescriben capture_manifest.json y SHA256SUMS; r2_cargar_partida.png es el mapa de Primavera 1338 tras cargar Ranura 1 y coincide byte a byte con r2_mapa_campana_1338.png. Conviene ejecutarlo en copia temporal o restaurar con "git checkout -- docs/qa/evidence/r2" (los hashes de referencia son los del reporte R2 §7). De las 19 capturas, r2_cargar_partida.png es el mapa de Primavera 1338 tras cargar Ranura 1 y coincide byte a byte con r2_mapa_campana_1338.png (19 archivos, 18 imágenes únicas); la carga se verifica por aserciones de restauración de estado y RNG. El UI smoke R1 (tests/ui_smoke.gd) queda histórico y superado: sus aserciones de «Economía deshabilitada» y «12 regiones de muestra» ya no aplican; el UI smoke R2 cubre los flujos R1 con las nuevas expectativas.
10. C10 PASS: reglas inmutables: TSB intacto (6053 archivos, 2571107754 bytes, 0 altas, 0 bajas, 0 cambios de tamaño/LastWriteTimeUtc); C:\Proyectos\TSB\.git no existe; el repo anidado preexistente sovereigns-blood/.git ya estaba en la línea base y no se tocó; no se escribió en TSB ni se hizo git init; sin REA (no se leyó, copió ni publicó REA_GK2_report.md); sin sistemas R3–R4 habilitados (Militar/Familia/Diplomacia deshabilitados y etiquetados R3/R4; escenarios 1402/1453 congelados); arte solo OMG y solo los 14 assets aprobados; C:\Godot no se modificó; OMG no se actualizó ni reinstaló; no se usó el servidor MCP godot ajeno.
11. Auditoría independiente AG-4 (subagente ag4-r2, solo lectura, antes del commit/tag; snapshot 2026-12-29 00:11 local sobre HEAD e5b26260 y working tree R2): C1-C10 PASS con observaciones, 0 bloqueantes, 1 MAYOR y 4 MENORES. El MAYOR (en la muestra R1/save v1 las acciones de Economía estaban habilitadas y gastaban PG/oro sin resolverse) se corrigió antes del tag: fuera de la campaña el Consejo muestra las 4 acciones deshabilitadas con aviso y EconomySystem rechaza con campaign_only sin tocar PG, oro ni stock (test R2-274…R2-282). También se corrigieron: fixture v1 real archivado generado con el código de gk2f-r1 (tests/fixtures/r2_save_v1_real.json; R2-260…R2-273), volumen de mercado por operación documentado, redacciones de D-088/D-090/plan/README, retiro del hardcode «Tierras Altas» y lectura de la constante de volumen desde datos, refuerzo de aserciones (seda por zona, cobertura exacta de los 12 íconos, bucle muerto eliminado) y STATUS/README actualizados; detalle y resolución en docs/qa/r2_report.md §12.

Notas de alcance y reproducción: el mapa usa las 47 regiones originales de la campaña 1337 disponibles en TSB-2 (el GDD menciona ~60 y una ampliación futura a 70–75; R2 no inventa regiones); 14 facciones con regiones en 1337, solo Francia jugable; el fondo de mercado se generó a 1536x864 y se reescaló a 1920x1080; no se rechazó ningún asset; «Engine» es una clase nativa de Godot y el autoload exigido existe como /root/Engine, referenciado por ruta tipada TurnEngine (el harness instancia las clases reales State/Save/Engine/Economy/UI); la IA mínima es determinista y no consume RNG; «Apoyo» y «Corte» del boletín son informativos en R2 (no hay sistema de apoyo popular); el RNG se consume en eventos y resultados de expedición; sin audio/música, sin exportación web, sin escenarios 1402/1453 jugables. El repositorio incluye .gitattributes (* text=auto eol=lf; PNG binarios): en Windows, un core.autocrlf=true global convertiría los JSON de content/tsb/data a CRLF y rompería los SHA-256 de IMPORT_MANIFEST.md; el clon público del tag se verificó con esos hashes intactos (import exit 0; R1 194/0; R2 308/0; loop exit 0; UI smoke 278/0 con 19 capturas; árbol limpio tras restaurar la evidencia del UI smoke).

Resultado declarado: C1-C10 PASS. Tag anotado gk2f-r2 creado sobre el commit final de R2; main apunta al mismo commit; árbol limpio. README, STATUS y decisiones D-088/D-089/D-090 actualizados.

Por favor contrasta de forma independiente: (a) contenido del repo, GDD y prompt R2, reporte docs/qa/r2_report.md, decisiones D-088/D-089/D-090, README y STATUS; (b) vigencia del tag anotado gk2f-r2 y del commit final en main; (c) hashes de las 19 capturas (1920x1080) y de los 14 assets de arte contra content/tsb/art/manifest.json, y aprobaciones en art_previews/lot_*/approval.json; (d) ejecución real en un clon/importación limpia: importación inicial, harness R1 (194/0), harness R2 (308/0), loop R2 (exit 0 y state_sha256 indicado), MCP godot_run (30 y 240 frames) y UI smoke R2 (278/0, 19 capturas) si tu entorno lo permite; (e) revisión de que no haya botones muertos, sistemas R3–R4 habilitados, arte no aprobado ni fuera de OMG, cambios en TSB o lectura/publicación de REA. Si algo no es verificable desde tu entorno, indícalo como no verificado en vez de asumirlo.
```
