# Estado del proyecto GK2F

**Última actualización:** 2026-12-28 (America/Mexico_City, UTC−06:00)

## Fase actual — R0: CERRADA

**Fase R0 — Instalación de OhMyGame (OMG) + MCP + plugin Godot: CERRADA (C1–C6 PASS).**

| Criterio | Resultado |
|---|---|
| C1 · OMG instalado y arranca en Windows | PASS |
| C2 · MCP habilitado y comando real documentado | PASS |
| C3 · Plugin Godot instalado | PASS — `godot 0.1.5` |
| C4 · Cliente MCP lista herramientas | PASS — DSH: 86 herramientas |
| C5 · Proyecto visible por MCP y escena trivial validada | PASS — `gk2f_smoke`; `Node2D` + `Label`; Godot 4.7.2 `exit 0` |
| C6 · TSB intacto, sin arte ni publicación del REA | PASS — con la salvedad de que TSB no es un repositorio Git y C6 se acreditó por inventario |

**Entregables:** [README](README.md), licencia [MIT](LICENSE), [.gitignore de Godot](.gitignore), [D-084](docs/decisions.md), [reporte QA con evidencia](docs/qa/omg_install_report.md) y tag **`gk2f-r0`**.

**Versiones verificadas:** OhMyGame `0.0.0-beta.6.4` (protocolo 1); plugin `godot 0.1.5`; Godot `4.7.2.stable`; DeepSeek Harness `0.4.0-rc.1` con `dsh-mcp-manager 0.18.7`.

## Notas de cierre

- El servidor MCP quedó registrado en DSH como `ohmygame`, transporte **stdio**, comando `omg.exe` y argumento `mcp`. La configuración global usa `C:\Proyectos` como directorio de trabajo para no quedar atada al proyecto de humo; para operaciones project-scoped debe apuntarse al proyecto correspondiente.
- En `0.0.0-beta.6.4` no existe el ejecutable `ohmygame-studio` mencionado en el instructivo. El comando oficial real es `omg mcp`; véase C2 en el reporte QA.
- No hay pendientes de acción humana para cerrar R0. La cuenta hospedada de OMG no se inició sesión y no se añadieron claves de API; no era necesario para la prueba de humo.
- `REA_GK2_report.md` no fue accedido, copiado ni publicado.

## Próxima fase

**R1 — no iniciada.** No se implementó ningún sistema de GK2F ni se generó arte en R0. Cualquier inicio de R1 requiere instrucción separada.
