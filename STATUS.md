# Estado del proyecto GK2F

**Última actualización:** 2026-12-28 (America/Mexico_City, UTC−06:00)

## Fase actual — R1: CERRADA

**Fase R1 — Núcleo jugable (turno/estaciones/PG, mapa, Consejo navegable, boletín, crónica y guardado): CERRADA (C1–C10 PASS).**

| Criterio | Resultado |
|---|---|
| C1 · Proyecto Godot 4.7.2 + proyecto OMG registrado | PASS — `project.godot`, `ohmygame.json={}`, `omg godot status` |
| C2 · M-01/M-02/M-03: estaciones+tinte, gating booleano, PG | PASS — harness 194/194 |
| C3 · HUD exacto en las 4 estaciones | PASS — 4 capturas + aserciones |
| C4 · Mapa 12 regiones data-driven, coloreadas, clic→panel | PASS — datos+schema, clic en UI smoke, captura |
| C5 · Consejo 4 ministerios, futuras deshabilitadas R2/R3/R4, 0 botones muertos | PASS — 4 capturas + auditoría |
| C6 · «¿Confirmas tus órdenes?», boletín ≥5 categorías, crónica anual persistida | PASS — capturas + harness + roundtrip |
| C7 · Guardado multi-slot + autosave por trimestre + saves antiguos | PASS — harness (fixtures con y sin cabecera) + capturas de Guardar/Cargar |
| C8 · Ayuda «?» ≥8 claves + Consejero conmutable | PASS — 13 claves, toggle UI↔State, capturas |
| C9 · Harness verde + smoke MCP exit 0 | PASS — harness 194/0; UI 180/0 con 18 capturas; MCP principal 30 frames y loop 120 frames, exit 0 |
| C10 · Cero arte, TSB intacto, sin REA, sin assets Koei | PASS — inventario TSB 6053/2 571 107 754 bytes, 0 cambios; `omg models` none; jobs sin generación |

**Entregables R1:** [reporte QA R1](docs/qa/r1_report.md) (incluye auditoría independiente AG-4 en §11), [evidencia R1](docs/qa/evidence/r1/), [Plan AG-0](docs/plans/r1_ag0_plan.md), decisiones **D-085/D-086/D-087** en [docs/decisions.md](docs/decisions.md), GDD y prompt enlazados desde [README](README.md), [D-084](docs/decisions.md) y tag **`gk2f-r1`** (base `gk2f-r0`).

**Versiones verificadas:** OhMyGame `0.0.0-beta.6.4` (protocolo 1); plugin `godot 0.1.5`; Godot `4.7.2.stable`; DeepSeek Harness `0.4.0-rc.1` con `dsh-mcp-manager 0.18.7`.

## Notas de cierre R1

- El servidor MCP `ohmygame` quedó en DSH con `cwd = C:\Proyectos\gk2f` para esta fase (stdio, `C:\Users\horac\AppData\Local\omg\bin\omg.exe mcp`), 86 herramientas; no se usó el servidor MCP `godot` ajeno a OMG.
- Proyecto OMG: `omg init` en la raíz; `ohmygame.json` resultante `{}`; `gk2f` aparece en `omg project list`.
- **Nota técnica:** `Engine` es una clase nativa reservada; el autoload exigido existe literalmente como `/root/Engine` y el código lo referencia por ruta tipada (`TurnEngine`). El harness `--script` instancia las clases reales de los cuatro autoloads. Documentado en D-085.
- **Alcance R1:** sin economía, militar, familia ni diplomacia jugables. Las acciones de esos ministerios aparecen deshabilitadas con etiqueta R2/R3/R4. Sin arte generado ni assets importados de TSB.
- **TSB:** no fue tocado; sigue sin `.git`. C10 se acreditó con inventario antes/después idéntico.
- **REA:** no fue accedido, copiado ni publicado.
- **Pendientes de acción humana para cerrar R1:** ninguno.
- **Clon nuevo:** ejecutar una vez `godot --headless --editor --path . --import --quit` antes de los tests; `.godot/` está ignorado.
- **Auditoría AG-4:** subagente independiente en solo lectura; **C1–C10 PASS, 0 bloqueantes**. Los hallazgos menores (marca «GK2F» en la fila del HUD, redacción de PG en D-085, saves sin cabecera no listados) fueron corregidos y re-verificados; detalle en [reporte §11](docs/qa/r1_report.md#11-auditoría-independiente-ag-4).

## Historial

- **R0 — CERRADA** (tag `gk2f-r0`, commit `9f7eb44`): OMG `0.0.0-beta.6.4` + MCP + plugin `godot 0.1.5`; C1–C6 PASS; reporte en [docs/qa/omg_install_report.md](docs/qa/omg_install_report.md). D-084.

## Próxima fase

**R2 — no iniciada.** No se implementó economía, mercado, mercaderes ni expediciones. Cualquier inicio de R2 requiere instrucción separada.
