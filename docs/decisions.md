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
