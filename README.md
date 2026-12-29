# GK2F — Motor GK2-Fiel

Motor de gran estrategia por turnos, desarrollado como reimplementación clean-room de mecánicas de estrategia histórica con **Godot 4.7.2** y **OhMyGame (OMG)** como banco de trabajo del agente mediante **MCP**.

> **Estado:** Fases **R0, R1 y R2 cerradas** — R0 dejó OMG + MCP + plugin Godot operativos; R1 entrega el núcleo jugable (turno estacional, PG/gating, mapa de muestra, Consejo navegable, boletín, crónica y guardado); R2 entrega la **economía jugable** de la campaña «Dos Coronas» 1337: content pack TSB-2, mercado, oficios, expediciones, construcción, boletín real, IA económica mínima, RNG persistido/save v2, textos externalizados y 14 assets originales generados con OMG y aprobados por lotes por el usuario. **Militar, Familia y Diplomacia siguen deshabilitados** (R3/R4).

## Especificación

- [GDD — Motor GK2-Fiel v1.0](docs/gdd/GDD_Motor_GK2_Fiel_v1.md) — paridad mecánica M-01…M-18.
- [GDD — TSB-2 sobre motor GK2F v1.0](docs/gdd/GDD_TSB2_Sobre_Motor_GK2F_v1.md) — content pack y Norma de oro §1.1.
- [Prompt de Fase R1](docs/gdd/prompt_DSH_GK2F_R1_nucleo_v1.md) y [Prompt de Fase R2](docs/gdd/prompt_DSH_GK2F_R2_economia_v1.md).
- [Plan AG-0 de R1](docs/plans/r1_ag0_plan.md) y [Plan AG-0 de R2](docs/plans/r2_ag0_plan.md).

## Documentación

- [Estado del proyecto](STATUS.md)
- [Registro de decisiones](docs/decisions.md) — D-084 (OMG+MCP), D-085 (turno/estaciones/PG/gating), D-086 (mapa+Consejo), D-087 (guardado), **D-088 (RNG/save v2)**, **D-089 (economía R2)**, **D-090 (arte OMG y manifiesto)**.
- [Reporte QA de instalación y prueba de humo OMG](docs/qa/omg_install_report.md)
- [Reporte QA de Fase R1](docs/qa/r1_report.md) y [evidencia R1](docs/qa/evidence/r1/).
- [Reporte QA de Fase R2](docs/qa/r2_report.md) y [evidencia R2](docs/qa/evidence/r2/).
- [Content pack TSB-2](content/tsb/) — [manifiesto de importación](content/tsb/IMPORT_MANIFEST.md), datos, schemas y [textos en español](content/tsb/text/es.json).
- [Manifiesto de arte R2](content/tsb/art/manifest.json) — 14 assets con SHA-256, prompt, modelo, fecha y aprobación.
- [Skill de proyecto: gk2f-godot-harness](.agents/skills/gk2f-godot-harness/SKILL.md).

## Núcleo R1

- Turno trimestral con **Primavera / Verano / Otoño / Invierno**, tinte sutil por estación, HUD exacto y avance de año.
- **PG** = `30 + floor(prestigio / 10) + bonus − penalizaciones`; **gating booleano** por orden y trimestre, con consumo de PG (sin pool de acción independiente).
- **Mapa de muestra** de 12 regiones data-driven, coloreadas por facción, clic → ficha lateral; panel del gobernante con retrato-placeholder de iniciales. (En R2 la campaña usa el mapa completo de 47 regiones; el mapa de muestra queda como fixture del harness R1.)
- **Consejo**: Familia, Militar, Economía y Diplomacia navegables. En R2, Economía pasa a estar habilitada; las acciones futuras de Militar/Familia/Diplomacia siguen deshabilitadas y etiquetadas R3/R4; sin botones muertos.
- **Confirmación** con registro de órdenes, **boletín** de cinco categorías, **Crónica del año** persistida y pestaña Crónica.
- **Guardado** JSON versionado: `slot_1`, `slot_2`, `slot_3` y `autosave` por trimestre; carga tolerante de saves antiguos.
- **Ayuda «?»** contextual y **Consejero** conmutable, activo por defecto en principiante.

## Economía R2

- **Content pack TSB-2** (`content/tsb/`): 47 regiones (campaña 1337), 14 facciones (solo Francia jugable), 12 bienes con precios ancla exactos, 6 zonas culturales con recargo interzonal del 20 %, 4 mejoras, 3 oficios, 4 eventos y textos en español; 8 schemas JSON 2020-12 validados en harness. `ENABLED_CAMPAIGNS = ["dos_coronas_1337"]`; escenarios 1402/1453 congelados. Solo se transfirieron desde TSB datos de mapa anillos 1337 y facciones, con SHA-256 de origen y destino en el manifiesto de importación.
- **Mercado** (1 PG, una vez por trimestre): bloqueado con mensaje claro si el reino no tiene mercaderes (no gasta PG); precio = base × factor de zona × factor de clima × 1,20 si la zona cultural es distinta; compra/venta real contra tesoro y stock; volumen según mercaderes disponibles.
- **Oficios** (1 PG): agricultura, artesanía y comercio; **solo en regiones propias** (el motor rechaza regiones ajenas sin gastar PG); producción trimestral = oficio × terreno × cultura × Köppen, con bonificaciones de mejoras activas.
- **Expediciones** (2 PG): flujo guiado en 3 pasos (destino → mercaderes y capital → confirmar), estimación con la función de mejor comercio y riesgo según ruta; resolución a N = 2 trimestres con retorno de oro, mercancías o pérdida, usando RNG persistido; los caminos reducen el riesgo.
- **Construcción**: granero, mercado, talleres y caminos, con coste en oro + PG y 2–3 trimestres de obra; cola visible y efecto activo al terminar.
- **Boletín económico real**: «Ingresos y gastos» con desglose de producción, comercio, mantenimiento, construcción y eventos; «Eventos» con eventos económicos por trimestre elegidos por RNG; franja de íconos de producción; crónica anual persistente.
- **Facciones AI** (13 no jugables): economía mínima automática y determinista (producen, pagan mantenimiento, venden excedentes y compran grano).
- **RNG y guardado v2**: `GameState` guarda el estado del RNG y su contador; `SAVE_VERSION = 2` con migración de saves v0/v1; guardar → cargar → continuar reproduce la misma secuencia de eventos.
- **Textos**: todas las cadenas nuevas de economía viven en `content/tsb/text/es.json` (schema 2020-12); las cadenas de R1 pueden permanecer.
- **No incluido en R2:** sistemas Militar, Familia y Diplomacia (R3/R4), IA estratégica completa, audio/música y exportación web.
- **Ruta de muestra R1 / saves v1:** la Economía solo se resuelve en la campaña «Dos Coronas»; fuera de ella el Consejo muestra sus 4 acciones deshabilitadas con aviso y la API responde `campaign_only` sin gastar PG ni oro.

## Arte R2 (original, OMG)

- **14 assets** en `content/tsb/art/`: 12 íconos de bienes `icons/{grano,pescado,sal,madera,lana,vino,hierro,pieles,armas,caballos,seda,especias}.png` (1024×1024), `market_bg.png` (1920×1080) y `advisor_economy.png` (1024×1024), con sus `.import` y el [manifiesto](content/tsb/art/manifest.json).
- Generados con **OMG** (`omg gen_image` vía MCP `ohmygame`), plugin `openrouter 0.1.3`, único modelo `openrouter/openai/gpt-image-2.5-flare`. El fondo se generó a 16:9 nativo (1536×864) y se reescaló con Lanczos a 1920×1080, sin recorte ni retoque.
- **Aprobación del usuario por lotes**: (a) los 12 íconos, (b) el fondo de mercado, (c) el retrato del Consejero. Previews, prompts exactos y `approval.json` en [`docs/qa/evidence/r2/art_previews/`](docs/qa/evidence/r2/art_previews/); sin rechazos. Nada se integró antes de la aprobación correspondiente.
- Uso en la UI: fondo + 12 íconos + retrato en Mercado, retrato en Consejo de Economía, franja de íconos de producción en el boletín.

## Ejecutar y probar

```powershell
$godot = "C:\Godot\Godot_v4.7.2-stable_win64_console.exe"
& $godot --headless --editor --path . --import --quit   # una vez en un clon sin .godot/ (registra class_name)
& $godot --path .                                       # juego (campaña «Dos Coronas» 1337)
& $godot --headless --path . --script res://tests/run_tests.gd      # harness R1 (regresión, 194 aserciones)
& $godot --headless --path . --script res://tests/run_r2_tests.gd   # harness R2 (308 aserciones numeradas)
& $godot --headless --path . res://tests/loop_smoke_r2.tscn         # loop de 2 años sin UI
& $godot --path . --resolution 640x360 --position 40,40 res://tests/ui_smoke_r2.tscn   # UI smoke R2 (19 capturas)
```

- El **UI smoke R2** recorre la campaña completa y escribe 19 capturas 1920×1080, `capture_manifest.json` y `SHA256SUMS` en `docs/qa/evidence/r2/`; ejecutarlo en un clon sobrescribe los archivos versionados (`r2_guardar_partida.png` cambia porque muestra la hora de guardado; `r2_cargar_partida.png` es el mapa de Primavera 1338 tras cargar Ranura 1, idéntico byte a byte a `r2_mapa_campana_1338.png`). Para no ensuciar el árbol, ejecutarlo en una copia temporal o restaurar después con `git checkout -- docs/qa/evidence/r2`; los hashes de referencia son los del [reporte R2 §7](docs/qa/r2_report.md#7-capturas-19201080-y-sha-256).
- `tests/ui_smoke.gd` (R1) queda como **histórico superado** por el UI smoke R2; no se ejecuta en R2. El harness R1 (`tests/run_tests.gd`) sí es regresión obligatoria y permanece verde.
- El proyecto también es un proyecto OhMyGame (`ohmygame.json`), con MCP `omg.exe mcp` y plugin oficial `godot 0.1.5`. `.godot/` y `.ohmygame/` no se versionan; en un clon nuevo la primera importación headless es necesaria para que Godot registre los `class_name` (comportamiento normal del editor/CLI de Godot). Los `.uid` de los scripts y los `.import` de los assets de arte sí están versionados.
- El repositorio incluye [`.gitattributes`](.gitattributes) con `* text=auto eol=lf`: los JSON de `content/tsb/` se validan por SHA-256 y deben conservar sus finales de línea LF también en clones de Windows (un `core.autocrlf=true` global los convertiría a CRLF).
- **Modelos OMG:** `omg models` lista los modelos disponibles; `omg jobs` acredita que en R2 solo se generó arte con `gen_image` (14 trabajos). La clave del plugin de imagen `openrouter` la configura el usuario en su equipo y no se versiona; `omg models image` la muestra como `apiKey set` sin exponerla.

## Licencia

[MIT](LICENSE).
