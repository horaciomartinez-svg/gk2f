# GK2F — Motor GK2-Fiel

Motor de gran estrategia por turnos, desarrollado como reimplementación clean-room de mecánicas de estrategia histórica con **Godot 4.7.2** y **OhMyGame (OMG)** como banco de trabajo del agente mediante **MCP**.

> **Estado:** Fases **R0 y R1 cerradas** — R0 dejó OMG + MCP + plugin Godot operativos; R1 entrega el núcleo jugable (turno estacional, PG/gating, mapa de muestra, Consejo navegable, boletín, crónica y guardado). Sin arte generado.

## Especificación

- [GDD — Motor GK2-Fiel v1.0](docs/gdd/GDD_Motor_GK2_Fiel_v1.md) — paridad mecánica M-01…M-18.
- [GDD — TSB-2 sobre motor GK2F v1.0](docs/gdd/GDD_TSB2_Sobre_Motor_GK2F_v1.md) — content pack y Norma de oro §1.1.
- [Prompt de Fase R1](docs/gdd/prompt_DSH_GK2F_R1_nucleo_v1.md).
- [Plan AG-0 de R1](docs/plans/r1_ag0_plan.md).

## Documentación

- [Estado del proyecto](STATUS.md)
- [Registro de decisiones](docs/decisions.md) — D-084 (OMG+MCP), D-085 (turno/estaciones/PG/gating), D-086 (mapa+Consejo), D-087 (guardado).
- [Reporte QA de instalación y prueba de humo OMG](docs/qa/omg_install_report.md)
- [Reporte QA de Fase R1](docs/qa/r1_report.md) y [evidencia R1](docs/qa/evidence/r1/).

## Núcleo R1

- Turno trimestral con **Primavera / Verano / Otoño / Invierno**, tinte sutil por estación, HUD exacto y avance de año.
- **PG** = `30 + floor(prestigio / 10) + bonus − penalizaciones`; **gating booleano** por orden y trimestre, con consumo de PG (sin pool de acción independiente).
- **Mapa de muestra**: 12 regiones data-driven, coloreadas por facción, clic → ficha lateral; panel del gobernante con retrato-placeholder de iniciales.
- **Consejo**: Familia, Militar, Economía y Diplomacia navegables; acciones futuras deshabilitadas y etiquetadas R2/R3/R4; sin botones muertos.
- **Confirmación** con registro de órdenes, **boletín** de cinco categorías, **Crónica del año** persistida y pestaña Crónica.
- **Guardado** JSON versionado: `slot_1`, `slot_2`, `slot_3` y `autosave` por trimestre; carga tolerante de saves antiguos.
- **Ayuda «?»** contextual (13 claves) y **Consejero** conmutable, activo por defecto en principiante.
- R1 **no** implementa economía, militar, familia ni diplomacia jugables, ni genera arte o importa assets de TSB.

## Ejecutar y probar

```powershell
$godot = "C:\Godot\Godot_v4.7.2-stable_win64_console.exe"
& $godot --headless --editor --path . --import --quit   # una vez en un clon sin .godot/ (registra class_name)
& $godot --path .                     # juego
& $godot --headless --path . --script res://tests/run_tests.gd
& $godot --headless --path . res://tests/loop_smoke.tscn
& $godot --path . --resolution 640x360 res://tests/ui_smoke.tscn
```

El proyecto también es un proyecto OhMyGame (`ohmygame.json`), con MCP `omg.exe mcp` y plugin oficial `godot 0.1.5`. `.godot/` no se versiona; en un clon nuevo la primera importación headless es necesaria para que Godot registre los `class_name` del proyecto (comportamiento normal del editor/CLI de Godot).

## Licencia

[MIT](LICENSE).
