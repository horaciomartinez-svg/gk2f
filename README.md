# GK2F — Motor GK2-Fiel

Motor de gran estrategia por turnos, desarrollado como reimplementación clean-room de mecánicas de estrategia histórica con **Godot 4.7.2** y **OhMyGame (OMG)** como banco de trabajo del agente mediante **MCP**.

> **Estado:** Fase **R0 cerrada** — instalación y prueba de humo de OMG + MCP + plugin Godot. No se ha implementado todavía ningún sistema del juego ni se ha generado arte.

## Documentación

- [GDD — Motor GK2-Fiel v1.0](../TSB/GDD_Motor_GK2_Fiel_v1.md) — especificación canónica en el workspace local `TSB`. En R0 se enlaza, pero **no se copia** a este repositorio, respetando la exclusión de no importar archivos de TSB. El enlace relativo funciona con la disposición local `C:\Proyectos\gk2f` + `C:\Proyectos\TSB`; mientras el GDD no se publique por separado, en GitHub no tendrá destino.
- [Estado del proyecto](STATUS.md)
- [Registro de decisiones](docs/decisions.md) — incluye **D-084 · Adopción de OhMyGame+MCP como banco de trabajo del agente**.
- [Reporte QA de instalación y prueba de humo OMG](docs/qa/omg_install_report.md)

## Alcance de R0

- Instalar OhMyGame en Windows 11 x64 (`0.0.0-beta.6.4`, protocolo 1).
- Habilitar su servidor MCP local por stdio y registrarlo en DeepSeek Harness.
- Instalar el plugin oficial de Godot (`godot 0.1.5`) y localizar la instalación existente de Godot 4.7.2 en `C:\Godot`, sin modificarla.
- Verificar con un cliente MCP real: listar herramientas, crear el proyecto de prueba vacío `gk2f_smoke`, crear una escena trivial `Node2D` + `Label`, ejecutarla y capturar evidencia.

**Fuera de alcance de R0:** código de juego, assets, publicación del REA, modificaciones al workspace TSB y cambios a Godot 4.7.2.

## Licencia

[MIT](LICENSE).
