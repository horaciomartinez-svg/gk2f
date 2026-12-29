# GK2F — Motor GK2-Fiel

Motor de gran estrategia por turnos, desarrollado como reimplementación clean-room de mecánicas de estrategia histórica con **Godot 4.7.2** y **OhMyGame (OMG)** como banco de trabajo del agente mediante **MCP**.

> **Estado:** Fases **R0, R1, R2 y R3 cerradas** — R0 dejó OMG + MCP + plugin Godot operativos; R1 entrega el núcleo jugable (turno estacional, PG/gating, mapa de muestra, Consejo navegable, boletín, crónica y guardado); R2 entrega la **economía jugable** de la campaña «Dos Coronas» 1337 (content pack TSB-2, mercado, oficios, expediciones, construcción, IA económica mínima, RNG persistido/save v2, 14 assets OMG aprobados); R3 entrega el **militar jugable y las tres modalidades de batalla**: 17 unidades del pack TSB, órdenes con PG (Reclutar, Ejércitos, Mover, Atacar), flujo de ataque con declaración automática de guerra y selección de ejércitos, **N1 campo abierto**, **N2 asedio** y **N3 batalla táctica** por turnos en malla de 12 tiles, IA militar determinista, ocupación y prestigio, save v3 y arte militar transferido de TSB. **Familia y Diplomacia siguen deshabilitadas** (R4).

## Especificación

- [GDD — Motor GK2-Fiel v1.0](docs/gdd/GDD_Motor_GK2_Fiel_v1.md) — paridad mecánica M-01…M-18.
- [GDD — TSB-2 sobre motor GK2F v1.0](docs/gdd/GDD_TSB2_Sobre_Motor_GK2F_v1.md) — content pack y Norma de oro §1.1.
- [Prompt de Fase R1](docs/gdd/prompt_DSH_GK2F_R1_nucleo_v1.md), [Prompt de Fase R2](docs/gdd/prompt_DSH_GK2F_R2_economia_v1.md) y [Prompt de Fase R3](docs/gdd/prompt_DSH_GK2F_R3_militar_v1.md).
- [Plan AG-0 de R1](docs/plans/r1_ag0_plan.md), [Plan AG-0 de R2](docs/plans/r2_ag0_plan.md) y [Plan AG-0 de R3](docs/plans/r3_ag0_plan.md).

## Documentación

- [Estado del proyecto](STATUS.md)
- [Registro de decisiones](docs/decisions.md) — D-084 (OMG+MCP), D-085 (turno/estaciones/PG/gating), D-086 (mapa+Consejo), D-087 (guardado), **D-088 (RNG/save v2)**, **D-089 (economía R2)**, **D-090 (arte OMG R2)**, **D-091 (militar y batallas N1/N2/N3)**, **D-092 (guerra y ocupación)**, **D-093 (save v3)**.
- [Reporte QA de instalación y prueba de humo OMG](docs/qa/omg_install_report.md)
- [Reporte QA de Fase R1](docs/qa/r1_report.md) y [evidencia R1](docs/qa/evidence/r1/).
- [Reporte QA de Fase R2](docs/qa/r2_report.md) y [evidencia R2](docs/qa/evidence/r2/).
- [Reporte QA de Fase R3](docs/qa/r3_report.md) y [evidencia R3](docs/qa/evidence/r3/).
- [Content pack TSB-2](content/tsb/) — [manifiesto de importación](content/tsb/IMPORT_MANIFEST.md), datos, schemas y [textos en español](content/tsb/text/es.json).
- [Manifiesto de arte](content/tsb/art/manifest.json) — 14 assets OMG de R2 (`assets`) + 264 assets transferidos de TSB en R3 (`transferred`), con SHA-256.
- [Auditoría de arte R3](docs/qa/evidence/r3/art_audit.md).
- [Skill de proyecto: gk2f-godot-harness](.agents/skills/gk2f-godot-harness/SKILL.md).

## Núcleo R1

- Turno trimestral con **Primavera / Verano / Otoño / Invierno**, tinte sutil por estación, HUD exacto y avance de año.
- **PG** = `30 + floor(prestigio / 10) + bonus − penalizaciones`; **gating booleano** por orden y trimestre, con consumo de PG (sin pool de acción independiente).
- **Mapa** data-driven con clic → ficha lateral; en R2/R3 la campaña usa el mapa completo de 47 regiones (el mapa de muestra de 12 regiones de R1 queda como fixture del harness R1). En R3 el panel del gobernante muestra el retrato del soberano transferido de TSB.
- **Consejo** con Familia, Militar, Economía y Diplomacia. En R3, Economía (R2) y Militar (R3) están habilitados; Familia y Diplomacia siguen deshabilitadas con fase R4; sin botones muertos.
- **Confirmación** con registro de órdenes, **boletín** de cinco categorías, **Crónica del año** persistida y pestaña Crónica.
- **Guardado** JSON versionado (`SAVE_VERSION = 3`): `slot_1`, `slot_2`, `slot_3` y `autosave` por trimestre; carga tolerante de saves v0/v1/v2/v3.
- **Ayuda «?»** contextual y **Consejero** conmutable, activo por defecto en principiante.

## Economía R2

- **Content pack TSB-2** (`content/tsb/`): 47 regiones, 14 facciones (solo Francia jugable), 12 bienes con precios ancla exactos, 6 zonas culturales con recargo interzonal del 20 %, 4 mejoras, 3 oficios, 4 eventos y textos en español; schemas JSON 2020-12 validados en harness. `ENABLED_CAMPAIGNS = ["dos_coronas_1337"]`; escenarios 1402/1453 congelados. Solo se transfirieron desde TSB datos de mapa anillos 1337 y facciones, con SHA-256 de origen y destino en el manifiesto de importación.
- **Mercado** (1 PG, una vez por trimestre): bloqueado con mensaje claro si el reino no tiene mercaderes; precio = base × factor de zona × factor de clima × 1,20 si la zona cultural es distinta; compra/venta real contra tesoro y stock; volumen según mercaderes disponibles (**por operación**).
- **Oficios** (1 PG): agricultura, artesanía y comercio; solo en regiones propias; producción trimestral = oficio × terreno × cultura × Köppen, con bonificaciones de mejoras activas.
- **Expediciones** (2 PG): flujo guiado en 3 pasos; estimación con la función de mejor comercio y riesgo según ruta; resolución a N = 2 trimestres con retorno de oro, mercancías o pérdida, usando RNG persistido; los caminos reducen el riesgo.
- **Construcción**: granero, mercado, talleres y caminos, con coste en oro + PG y 2–3 trimestres de obra; cola visible y efecto activo al terminar.
- **Boletín económico real**: «Ingresos y gastos» con desglose de producción, comercio, mantenimiento, construcción y eventos; «Eventos» con eventos económicos por trimestre elegidos por RNG; franja de íconos de producción; crónica anual persistente.
- **Facciones AI** (13 no jugables): economía mínima automática y determinista (producen, pagan mantenimiento, venden excedentes y compran grano).
- **Textos**: cadenas nuevas de economía en `content/tsb/text/es.json`; las de R1 pueden permanecer.

## Militar y batallas R3

- **17 unidades** (`content/tsb/data/units.json`): las 17 unidades de TSB con los factores de la tabla del GDD TSB-2 §6 (3–15); coste **factor × M × 15** con M = 1 mes (45–225 oro). Ataque, defensa, salud cur/máx (hombres), moral, entrenamiento, apoyo, movimiento, terrenos favorables y sprites de TSB (marcha, idle, ataque, impacto, muerte; los sprites se muestran solo en el tablero N3).
- **Reglas** (`content/tsb/data/military.json`): reclutamiento (1 PG/región/trimestre, 1–3 unidades, guarnición máx. 6), ejércitos (formar/disolver 1 PG, máx. 4 ejércitos, 8 unidades), movimiento (1 PG + 30 oro, adyacente, una vez por ejército/trimestre; región ajena solo en guerra), ataque (2 PG/trimestre), mantenimiento (10 oro/ejército + 2 oro/unidad por trimestre), guerra/ocupación/prestigio, fórmula de poder, N1/N2/N3, IA y comandantes (nombre, Mando y retrato de las 14 facciones).
- **Consejo → Militar** (en campaña; deshabilitado en la muestra R1): **Reclutar tropas**, **Ejércitos** (formar/disolver), **Mover ejército** y **Atacar**; todas consumen PG vía la API de R1 y los rechazos devuelven códigos traducidos (`not_adjacent`, `foreign_region`, `at_peace_required`, `insufficient_gold`, `no_army`, `army_already_moved`, `order_used`, …).
- **Flujo de ataque guiado**: destino (dueño y tipo de batalla) → si no hay guerra, **declaración automática con confirmación y explicación del Consejero** → **selección de uno o varios ejércitos** con estimación de poder y tipo de batalla → confirmación → batalla → resultado (bajas reales con salud cur/máx, ocupación, botín, prestigio) → boletín («Acciones» y «Eventos») y crónica anual. Ayuda «?» paso a paso y Consejero en cada pantalla.
- **Batallas**: **N1 campo abierto** (hasta 5 rondas con la fórmula de poder y tiradas del RNG persistido; sin plazas fortificadas o sin ejército defensor en el campo); **N2 asedio** (región de terreno `city`: hasta 8 rondas, murallas ×1,35 y ciudad ×1,20, desgaste del atacante 3 %/ronda; si el defensor conserva unidades tras las rondas, conserva la plaza; sin defensores vivos gana el atacante en 0 rondas); **N3 táctica** (región no ciudad con ejército defensor: malla 4×3 = 12 tiles con arte de TSB, sprites animados y comandos simples por unidad Atacar/Avanzar/Mantener/Retirarse, turnos con fase enemiga; máx. 12 rondas). El tipo lo decide `military.json`. Los ejércitos defensores sin supervivientes se eliminan (sin «ejércitos fantasma»). La IA juega N1/N2 headless sin consumir RNG.
- **Guerra y ocupación** (D-092): atacar sin guerra la declara automáticamente tras la confirmación; la guerra es permanente en R3 (la paz/tratados llegan en R4). Al ganar se ocupa la región (produce para el ocupante; la anexión/cesión formal es posterior), se cobra botín (`round(base_wealth × 0,5)`) y se gana prestigio (+15 al ganador, −10 al perdedor). El ejército vencedor entra en la región; los derrotados se retiran a una región propia adyacente o se disuelven.
- **IA militar determinista** (13 facciones): recluta según tesoro, forma ejércitos, mueve hacia su capital/frontera y ataca (o declara guerra) a vecinos desde el 7.º trimestre si la relación de fuerzas le favorece (la rama de ataque no comprueba tesoro; reclutar/mover sí respetan la reserva); si pierde su capital usa otra región propia y nunca recluta en tierra ajena; sus batallas se resuelven con la fórmula N1/N2 sin RNG.
- **Save v3** (D-093): `SAVE_VERSION = 3`; persiste ejércitos, guarniciones, guerras, ocupaciones y batalla táctica (incluido el RNG); migración v2→v3 con defaults y v1/v0 siguen cargando; cargar una batalla N3 a mitad reproduce la batalla exacta.
- **Arte R3 (transferido de TSB, sin generación OMG)**: 235 sprites de unidades, 3 proyectiles, 12 tiles de campo de batalla y 14 retratos de soberanos, con SHA-256 de origen/destino en `IMPORT_MANIFEST.md` y `manifest.json` → `transferred`; decisión por asset en `docs/qa/evidence/r3/art_audit.md`. En R3 se renderizan: el retrato del soberano de Francia en el mapa (sustituye el placeholder «FV»), 9 tipos de tile y sprites animados en el tablero N3; los 3 proyectiles, los 34 frames `impact` y 3 tiles (río, montaña, puente_villa) quedan transferidos/registrados sin uso, y los paneles Reclutar/Ejércitos/Atacar son texto.
- **No incluido en R3:** Familia, dinastía, matrimonios, herencia y Diplomacia (R4); paz/tratados; anexión/cesión formal; IA estratégica completa y calibración larga (R5); audio/música y exportación web.

## Arte

- **R2 (OMG, 14 assets)**: 12 íconos de bienes `icons/*.png` (1024²), `market_bg.png` (1920×1080) y `advisor_economy.png` (1024²), generados con OMG (`omg gen_image` vía MCP `ohmygame`), plugin `openrouter 0.1.3`, modelo `openrouter/openai/gpt-image-2.5-flare`, aprobados por el usuario en 3 lotes. Previews y aprobaciones en `docs/qa/evidence/r2/art_previews/`.
- **R3 (transferido de TSB)**: `units/<unit_id>/…` (235), `projectiles/…` (3), `tiles/tile_*.png` (12), `portraits/…` (14). Copia literal desde `C:\Proyectos\TSB\sovereigns-blood` (commit `b9edaf6`, tag `fase-5b`), sin recomprimir ni retocar; sin generación OMG en R3 y sin placeholders planos.

## Ejecutar y probar

```powershell
$godot = "C:\Godot\Godot_v4.7.2-stable_win64_console.exe"
& $godot --headless --editor --path . --import --quit   # una vez en un clon sin .godot/ (registra class_name)
& $godot --path .                                       # juego (campaña «Dos Coronas» 1337)
& $godot --headless --path . --script res://tests/run_tests.gd      # harness R1 (regresión, 194 aserciones)
& $godot --headless --path . --script res://tests/run_r2_tests.gd   # harness R2 (regresión, 308 aserciones)
& $godot --headless --path . --script res://tests/run_r3_tests.gd   # harness R3 (militar y batallas, numerado R3-001…)
& $godot --headless --path . res://tests/loop_smoke_r2.tscn         # loop R2: 2 años de economía
& $godot --headless --path . res://tests/loop_smoke_r3.tscn         # loop R3: 2 años con economía + IA militar
& $godot --path . --resolution 640x360 --position 40,40 res://tests/ui_smoke_r3.tscn   # UI smoke R3 (capturas)
```

- El **UI smoke R3** recorre la campaña completa (flujos R1/R2 + militar: reclutar, ejércitos, mover, atacar N1/N2/N3, ayuda, boletín, guardar/cargar) y escribe sus capturas 1920×1080, `capture_manifest.json` y `SHA256SUMS` en `docs/qa/evidence/r3/`; ejecutarlo en un clon sobrescribe los archivos versionados (la captura de Guardar incluye la hora; el resto debería coincidir salvo cambios de fecha). Para no ensuciar el árbol, ejecutarlo en una copia temporal o restaurar después con `git checkout -- docs/qa/evidence/r3`; los hashes de referencia son los del [reporte R3 §7](docs/qa/r3_report.md#7-capturas-19201080-y-sha-256).
- `tests/ui_smoke.gd` (R1) y `tests/ui_smoke_r2.gd` (R2) quedan como **históricos superados** por el UI smoke R3; no se ejecutan en R3. Los harness R1 y R2 sí son regresión obligatoria y permanecen verdes (R1 194/0; R2 308/0, con solo 2 aserciones de versión de save adaptadas a v3).
- El proyecto también es un proyecto OhMyGame (`ohmygame.json`, vacío `{}`, versionado desde R1), con MCP `omg.exe mcp` y plugin oficial `godot 0.1.5`. `.godot/` y `.ohmygame/` no se versionan; en un clon nuevo la primera importación headless es necesaria para que Godot registre los `class_name`. Los `.uid` de los scripts y los `.import` de los assets de arte sí están versionados.
- El repositorio incluye [`.gitattributes`](.gitattributes) con `* text=auto eol=lf`: los JSON de `content/tsb/` se validan por SHA-256 y deben conservar sus finales de línea LF también en clones de Windows (un `core.autocrlf=true` global los convertiría a CRLF).
- **Modelos OMG:** en R3 no se generó arte; `omg jobs`/`omg models` de cierre se conservan como evidencia (14 `gen_image` de R2, sin altas en R3). La clave del plugin de imagen `openrouter` la configura el usuario en su equipo y no se versiona.

## Licencia

[MIT](LICENSE).
