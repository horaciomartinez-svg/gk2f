# Reporte QA — Instalación de OhMyGame (OMG) + MCP + plugin Godot (Fase R0)

| Campo | Valor |
|---|---|
| Fecha de ejecución | 2026-12-28, America/Mexico_City (UTC−06:00); cruza medianoche UTC del 2026-12-29 |
| Repositorio | <https://github.com/horaciomartinez-svg/gk2f> |
| Tag de cierre | `gk2f-r0` |
| Alcance | Solo instalación y prueba de humo de OMG + MCP + plugin Godot |
| Resultado global | **C1–C6: PASS** (con dos salvedades factuales documentadas en C2 y C6) |
| Código de juego / arte generado | Ninguno |
| TSB modificado | No |
| Publicado del REA | Nada |

## 1. Resumen de criterios

| ID | Criterio | Resultado | Evidencia principal |
|---|---|---|---|
| C1 | OMG instalado y arranca en Windows | **PASS** | Instalador oficial; `0.0.0-beta.6.4`; GUI abierta y recorrida; [`01_install.log`](evidence/01_install.log), capturas de onboarding |
| C2 | MCP habilitado y comando `ohmygame-studio` documentado | **PASS** | MCP Server activado; comando real `omg.exe mcp`; DSH configurado como `ohmygame`; [`c2_01_mcp_server_enabled_manual_setup.png`](evidence/c2_01_mcp_server_enabled_manual_setup.png), [`04_dsh_mcp_server_config_redacted.json`](evidence/04_dsh_mcp_server_config_redacted.json) |
| C3 | Plugin Godot instalado | **PASS** | `godot 0.1.5`, oficial, habilitado, 5 entries; Godot `4.7.2.stable` detectado; [`03_plugin_add_godot_confirm.log`](evidence/03_plugin_add_godot_confirm.log), [`c3_02_plugins_installed_godot.png`](evidence/c3_02_plugins_installed_godot.png) |
| C4 | Cliente MCP lista herramientas | **PASS** | DSH muestra `Enabled`, `Tools: 86`, conectado y listo; `mcp__ohmygame__*` disponibles; lista completa en §6 |
| C5 | Proyecto visible por MCP y escena trivial validada | **PASS** | `gk2f_smoke` creado por MCP y visto en `project_list`/GUI; escena `Node2D` + `Label` ejecutada 30 frames, `exit 0`; [`mcp_godot_run_response.json`](evidence/mcp_godot_run_response.json), [`c5_03_godot_smoke_window.png`](evidence/c5_03_godot_smoke_window.png) |
| C6 | Sin tocar TSB, sin arte, sin publicar REA | **PASS** | Inventario TSB antes/después idéntico (6053 archivos, 2 571 107 754 bytes, 0 altas/bajas/cambios); sin arte; sin REA; [`c6_tsb_integrity_check.txt`](evidence/c6_tsb_integrity_check.txt) |

## 2. Entorno

- **SO:** Windows 11 x64, build `10.0.26300.0`.
- **Shell del instalador:** Windows PowerShell 5.1 instalado en el sistema.
- **DeepSeek Harness (DSH):** Desktop `0.4.0-rc.1`, perfil `desktop`; gestor MCP de usuario `dsh-mcp-manager 0.18.7` ya instalado en el perfil. La configuración se realizó desde la UI de DSH (Configuración → MCP), no editando a mano el estado del gestor.
- **OhMyGame:** `0.0.0-beta.6.4` (protocolo 1), instalado en `C:\Users\horac\AppData\Local\omg`.
- **Godot existente:** `C:\Godot\Godot_v4.7.2-stable_win64.exe` y `Godot_v4.7.2-stable_win64_console.exe`; no se modificó ni reinstaló. Solo se indicó al plugin la ruta del ejecutable de consola.
- **Proyecto de humo:** `C:\Proyectos\gk2f_smoke` (fuera de `TSB` y fuera del repo de producto).
- **Repo de producto:** `C:\Proyectos\gk2f` → `https://github.com/horaciomartinez-svg/gk2f` (público, rama `main`).

## 3. C1 — Instalación y arranque de OMG

### 3.1 Instalación

Comando ejecutado, exactamente el indicado por el instructivo:

```powershell
irm https://github.com/WhiteTowerAI/ohmygame/releases/latest/download/install.ps1 | iex
```

Salida relevante (log íntegro en [`evidence/01_install.log`](evidence/01_install.log)):

```text
Downloading omg-win32-x64...
Added C:\Users\horac\AppData\Local\omg\bin to your PATH; open a new terminal to use it.
The desktop app is in the Start menu as OhMyGame.
Installed omg 0.0.0-beta.6.4 (protocol 1) in C:\Users\horac\AppData\Local\omg.
Next: omg open
```

- `Get-Command omg` no lo encontraba en la sesión anterior a la instalación; tras instalarlo se usó la ruta absoluta `C:\Users\horac\AppData\Local\omg\bin\omg.exe`.
- **SmartScreen:** no apareció advertencia durante la ejecución no interactiva del instalador oficial. No se auditó la firma Authenticode del build; no se afirma que esté firmado ni que SmartScreen no pueda advertir en una ejecución interactiva. No se necesitó aprobación humana en esta sesión.

### 3.2 Arranque y primer inicio

Se lanzó la app de escritorio `C:\Users\horac\AppData\Local\omg\bin\omg-desktop.exe` y se verificó visualmente la ventana `OhMyGame`. El onboarding se completó en la GUI:

1. Bienvenida: idioma English, tema System, paleta Neutral (valores por defecto); botón Continue.
2. Connect AI: **OpenCode** apareció como **Ready** en «Agents on this computer». Se seleccionó y se continuó sin iniciar sesión en la cuenta OhMyGame ni introducir API keys.
3. Game assets: se omitió todo proveedor de media y se pulsó **Start creating**; no se añadió ninguna clave ni se generó arte.
4. La ventana principal cargó con navegación Home/Projects/Community/Skills/Plugins.

Verificación del agente conectado:

```text
$ omg chat agents
pi           OhMyGame  1.9.0  no language model yet: omg account login, or omg provider key <provider> <key>
claude       Claude Code  not installed: irm https://claude.ai/install.ps1 | iex
codex        Codex  not installed: npm install -g @openai/codex
antigravity  Antigravity CLI  not installed: curl -fsSL https://antigravity.google/cli/install.sh | bash
opencode     OpenCode  1.19.3  (new chats)
```

`omg doctor` también lista `Agents: OhMyGame, OpenCode`. **Conectado: OpenCode 1.19.3 para nuevos chats.** No se añadió ningún proveedor de pago ni modelo de generación. La cuenta OhMyGame permanece sin iniciar sesión (`omg doctor`: «Account: not signed in; only sharing and publishing need it»).

Evidencias: [`c1_02_connect_ai.png`](evidence/c1_02_connect_ai.png), [`c1_05_chat_agents.txt`](evidence/c1_05_chat_agents.txt).

**Resultado C1: PASS.** No hay pendiente humano para R0.

## 4. C2 — MCP habilitado, comando y registro en DSH

### 4.1 Habilitación en OMG

- En esta beta, la ruta de la GUI es **Settings → External agents** (el instructivo la llama «Settings → MCP Server»; el encabezado visible es **External agents** y la sección es **MCP Server**).
- El interruptor **MCP Server** estaba **ON** (azul) al abrir por primera vez Ajustes. La propia página muestra `Manual setup` con el comando y argumento. No hubo que cambiar el estado; activar un interruptor ya activo no aplica. La UI y `omg mcp-clients` confirman el estado habilitado.
- Fecha/hora de la comprobación: 2026-12-28 ~20:56 CST.

Evidencia visual: [`c2_01_mcp_server_enabled_manual_setup.png`](evidence/c2_01_mcp_server_enabled_manual_setup.png).

### 4.2 Comando exacto, argumentos y puerto

Salida de `omg mcp-clients`:

```text
OhMyGame's MCP server is on.
Connect Claude Code or Codex: omg setup claude, omg setup codex.
Any other MCP client: C:\Users\horac\AppData\Local\omg\bin\omg.exe mcp.
Skill (optional): copy C:\Users\horac\AppData\Local\omg\lib\omg\engine\skills\ohmygame into ~/.claude/skills or ~/.agents/skills.
Recent connections:
  dsh-mcp-manager  last 2026-12-29T03:00:52.892Z, 12 tool calls
  dsh-r0-smoke  last 2026-12-29T02:59:56.306Z, 2 tool calls
```

Valores exactos:

| Parámetro | Valor |
|---|---|
| Ejecutable | `C:\Users\horac\AppData\Local\omg\bin\omg.exe` |
| Argumentos | `["mcp"]` |
| Transporte | **stdio** (JSON-RPC por stdin/stdout) |
| Puerto TCP | **No aplica / no hay puerto** para MCP; `omg mcp` no abre un listener. La GUI local de OMG usa `127.0.0.1:4399`, pero eso no es el endpoint MCP. |
| Variables de entorno específicas | Ninguna |
| `ohmygame-studio` | **No existe en esta versión.** `Get-Command ohmygame-studio` → no encontrado en PATH; no existe `C:\Users\horac\AppData\Local\omg\bin\ohmygame-studio.exe`. La GUI, `omg mcp-clients --json` y `omg mcp --help` exponen el comando real `omg.exe` + argumento `mcp`. |

La referencia del instructivo a `ohmygame-studio` **no corresponde a un ejecutable/alias presente en `0.0.0-beta.6.4`**. Se documenta y configura el comando real; no se inventó un alias ni se declaró haberlo encontrado. La funcionalidad MCP equivalente está plenamente operativa (C4/C5).

### 4.3 Registro en DeepSeek Harness

DSH soporta MCP mediante el perfil Desktop y su gestor de MCP. Se registró el servidor desde **Configuración → MCP → Add MCP server**:

| Campo DSH | Valor configurado |
|---|---|
| Scope | Global (all workspaces) |
| Type | stdio (local process) |
| Name | `ohmygame` |
| Command (executable) | `C:\Users\horac\AppData\Local\omg\bin\omg.exe` |
| Argument | `mcp` |
| Environment variables | Ninguna |
| Working directory (final) | `C:\Proyectos` |
| Tool-call timeout | `180000` ms |

Persistencia en `C:\Users\horac\.dsh\mcp-manager.json` (sin secretos; este servidor no usa tokens):

```json
{
  "id": "kLVyWk5QQRU",
  "name": "ohmygame",
  "type": "stdio",
  "command": "C:\\Users\\horac\\AppData\\Local\\omg\\bin\\omg.exe",
  "args": ["mcp"],
  "cwd": "C:\\Proyectos",
  "timeout": 180000
}
```

Copia publicada: [`evidence/04_dsh_mcp_server_config_redacted.json`](evidence/04_dsh_mcp_server_config_redacted.json).

Resultado inmediatamente después de guardar en DSH:

```text
Added MCP server “ohmygame”
Enabled · Tools: 86
The server is connected and ready to use.
```

Evidencias: [`c4_01_dsh_mcp_ohmygame_connected.webp`](evidence/c4_01_dsh_mcp_ohmygame_connected.webp) y [`c4_02_dsh_mcp_server_list.webp`](evidence/c4_02_dsh_mcp_server_list.webp).

> **Nota operativa del gestor DSH:** las herramientas `project_*`, `godot_*`, etc. operan sobre el proyecto OMG más cercano al `cwd` del proceso MCP. Durante la prueba de humo se cambió temporalmente el Working directory a `C:\Proyectos\gk2f_smoke` y se reconectó el servidor (86 herramientas), y luego se restauró a `C:\Proyectos` (86 herramientas, `Folder: C:\Proyectos`). Para R1, si se desea que DSH opere directamente sobre `gk2f`, hay que apuntar el Working directory al proyecto o registrar un servidor MCP workspace-local; no se dejó apuntando al proyecto de humo.

### 4.4 Conexiones comprobadas

`omg mcp-clients --json` (capturado en [`evidence/c4_02_mcp_clients.txt`](evidence/c4_02_mcp_clients.txt)) devuelve `data.enabled: true` y lista dos clientes que completaron el protocolo:

- `dsh-mcp-manager`: conexión real de DeepSeek Harness; 12 llamadas contabilizadas al momento de la captura.
- `dsh-r0-smoke`: cliente estándar de control incluido en [`evidence/mcp_stdio_client.py`](evidence/mcp_stdio_client.py); 2 llamadas.

**Resultado C2: PASS.** MCP está habilitado, el comando real y la configuración están documentados, y DSH se conecta. Salvedad factual: `ohmygame-studio` no se distribuye en `0.0.0-beta.6.4`; se usa `omg.exe mcp`.

## 5. C3 — Plugin oficial de Godot

Comandos ejecutados:

```powershell
omg plugin add godot
omg plugin add godot --yes
```

La primera llamada mostró el preview (exit 7, como corresponde a una acción `write` sin confirmar):

```text
Install godot 0.1.5 from the plugin index (ohmygame/godot, checked and signed): Make Godot 4 games: a 2D template, headless runs that report errors, and the web export the preview plays
Keys: none
Runs: godot (Godot 4.3 or later, from godotengine.org), in the project's folder
Templates: godot/2d (omg new <folder> --template <name>)
next: run the same command with --yes to do it
```

La segunda instaló:

```text
Installed godot 0.1.5: 5 entries (omg godot --help)
```

Verificación por CLI (`omg plugin list`):

```text
godot 0.1.5  5 entries, 1 template
  Make Godot 4 games: a 2D template, headless runs that report errors, and the web export the preview plays
```

El JSON de `omg plugin list` reporta `name: godot`, `version: 0.1.5`, `source: market:ohmygame/godot`, `official: true`, `enabled: true`, `compatible: true`, `templates: [godot/2d]`, `problems: []`. La página **Plugins → Installed** de OMG lo muestra habilitado, con **Version v0.1.5** y Source `ohmygame/godot` ([`c3_02_plugins_installed_godot.png`](evidence/c3_02_plugins_installed_godot.png)).

Integración con el Godot ya instalado (sin tocarlo):

```powershell
omg plugin program godot godot "C:\Godot\Godot_v4.7.2-stable_win64_console.exe"
```

```text
godot runs godot at C:\Godot\Godot_v4.7.2-stable_win64_console.exe.

$ omg godot status
Godot 4.7.2.stable: C:\Godot\Godot_v4.7.2-stable_win64_console.exe
Web templates: Godot's own if it has them; the export downloads them otherwise.
```

No se descargaron templates web ni se exportó nada; no era necesario para R0. Logs: [`03_plugin_add_godot.log`](evidence/03_plugin_add_godot.log), [`03_plugin_add_godot_confirm.log`](evidence/03_plugin_add_godot_confirm.log), [`03_plugin_list.txt`](evidence/03_plugin_list.txt), [`04_godot_program_set.txt`](evidence/04_godot_program_set.txt), [`04_godot_status.txt`](evidence/04_godot_status.txt).

**Resultado C3: PASS.**

## 6. C4 — Herramientas/capabilities que ve el cliente MCP

### 6.1 Handshake MCP

Cliente de control (`dsh-r0-smoke`) contra `omg.exe mcp`; resultado crudo en [`evidence/mcp_tools_list.json`](evidence/mcp_tools_list.json):

```json
{
  "protocolVersion": "2025-06-18",
  "capabilities": { "tools": { "listChanged": true } },
  "serverInfo": { "name": "ohmygame", "version": "0.0.0-beta.6.4" }
}
```

`tools/list` devolvió **86 herramientas** y `nextCursor: null`. El mismo total (86) lo reportó DSH al conectar y tras reconectar; las herramientas quedaron expuestas como `mcp__ohmygame__*`.

### 6.2 Lista completa devuelta por `tools/list` (86)

```text
account_status, account_subscription, account_usage, canvas_board, canvas_boards, canvas_edit,
canvas_gen, canvas_import, canvas_read, chat_delegate, chat_delegates, comment_list, community,
creator, example_play, examples, export, gen_3d, gen_audio, gen_image, gen_video, godot_export,
godot_open, godot_run, godot_status, godot_templates, image_crop, image_grid, init, jobs, models,
multiplayer_setup, multiplayer_test, network_check, new, panels, play, playtests, plugin_add,
plugin_check, plugin_dev, plugin_fork, plugin_list, plugin_market, plugin_new, plugin_publish,
plugin_remove, plugin_shot, plugin_studio, plugin_update, preview, project_assets, project_cover,
project_design, project_files, project_icon, project_list, project_plugin, project_rename,
project_skill, project_title, sdk_setup, search, share_edit, share_list, share_publish,
share_remove, share_rename, skill_add, skill_check, skill_dev, skill_fork, skill_list, skill_market,
skill_move, skill_new, skill_publish, skill_remove, skill_show, skill_studio, skill_update, status,
templates, job_wait, job_get, job_cancel
```

Las descripciones y esquemas completos están en [`evidence/mcp_tools_list.json`](evidence/mcp_tools_list.json).

**Resultado C4: PASS.** El cliente DSH lista y expone las 86 herramientas; el cliente de control independiente obtuvo la misma lista completa.

## 7. C5 — Proyecto de prueba y escena trivial

### 7.1 Proyecto `gk2f_smoke` creado y visible vía MCP

Antes de crearlo, `project_list` respondía:

```text
No projects yet. `omg new <folder>` makes one; `omg init` makes this folder one.
```

Se invocó la herramienta MCP **`new` de DSH** (`mcp__ohmygame__new`) con `folder: "gk2f_smoke"`, `kind: "general"`, `autoName: false`. El servidor MCP tenía `cwd = C:\Proyectos` en ese momento, por lo que el proyecto se creó en `C:\Proyectos\gk2f_smoke`, **fuera de TSB**:

```text
Made gk2f_smoke, a game whose engine isn't chosen yet: .gitignore, AGENTS.md, ohmygame.json.
```

`ohmygame.json` contiene `{}` (proyecto general/vacío, sin juego ni motor elegido). La respuesta MCP `project_list` pasó a ser:

```text
gk2f_smoke  C:\Proyectos\gk2f_smoke  just now
```

La GUI de OMG también lo mostró en Quick access y en **Projects** ([`c5_02_omg_projects_gk2f_smoke.png`](evidence/c5_02_omg_projects_gk2f_smoke.png)). Tras cambiar el `cwd` del servidor MCP de DSH a `C:\Proyectos\gk2f_smoke` y reconectar, `mcp__ohmygame__status` respondió `Folder: C:\Proyectos\gk2f_smoke` y `mcp__ohmygame__project_files` listó el proyecto (no el directorio padre).

### 7.2 Escena trivial `Node2D` + `Label`

Para validar el plugin Godot se añadieron al proyecto de humo **solo archivos de texto**:

- `project.godot`: proyecto Godot 4 mínimo; `run/main_scene="res://main.tscn"`; ventana 640×360.
- `main.tscn`: raíz **`Node2D`** llamada `SmokeRoot`, con script de diagnóstico, y nodo hijo **`Label`** llamado `SmokeLabel` con texto `GK2F R0 smoke: Node2D + Label`.
- `smoke.gd`: script de humo de 10 líneas que, en `_ready()`, comprueba que `SmokeLabel` es un `Label` y emite por stdout `GK2F_R0_SMOKE_OK root=… label=… text=…`; no implementa lógica de GK2F.

Copia íntegra del fixture en [`evidence/gk2f_smoke/`](evidence/gk2f_smoke/). No contiene imágenes, audio, fuentes, modelos ni ningún asset generado.

Validación real mediante **`mcp__ohmygame__godot_run` de DSH** (`frames: 30`, headless), con el `cwd` del servidor apuntando al proyecto:

```text
Ran 30 frames with no errors (exit 0).
Output:
Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org

GK2F_R0_SMOKE_OK root=Node2D label=Label text=GK2F R0 smoke: Node2D + Label
```

La misma llamada `godot_run` con `frames: 30` se repitió desde el cliente MCP independiente `dsh-r0-smoke`, con idéntico resultado (`exitCode: 0`, `errors: []`). Respuesta JSON-RPC cruda: [`mcp_godot_run_response.json`](evidence/mcp_godot_run_response.json). Transcripción legible de las herramientas MCP de DSH: [`c5_dsh_mcp_smoke_results.txt`](evidence/c5_dsh_mcp_smoke_results.txt).

Además se ejecutó el mismo fixture en ventana visible con `omg godot run --window` y se capturó la ventana de Godot 4.7.2 mostrando el `Label`: [`c5_03_godot_smoke_window.png`](evidence/c5_03_godot_smoke_window.png). La captura es evidencia QA, no un asset del juego. La ventana se cerró al terminar la captura.

**Resultado C5: PASS.**

### 7.3 `omg doctor`

Ejecutado al cierre de la instalación (log íntegro en [`evidence/05_omg_doctor.txt`](evidence/05_omg_doctor.txt)):

```text
✓ Engine: 0.0.0-beta.6.4 on win32-x64 (Node 24.24.0); its data is in C:\Users\horac\.ohmygame
✓ Agents: OhMyGame, OpenCode (not installed: Claude Code, Codex, Antigravity CLI; one is enough)
✓ Playtests: the browser at C:\Users\horac\AppData\Local\ms-playwright\chromium_headless_shell-1260\chrome-headless-shell-win64\chrome-headless-shell.exe
✓ Plugin godot: 0.1.5; godot at C:\Godot\Godot_v4.7.2-stable_win64_console.exe
✓ Local network: phones on the same network reach this computer at 192.168.0.23
✓ Account: not signed in; only sharing and publishing need it (omg account login)
✓ Updates: no newer version found (checked every 2 hours)

Everything this checks is fine.
```

Exit code 0. La red local solo se reporta como diagnóstico; no se abrió ningún puerto ni se accedió a la red desde otro dispositivo.

## 8. C6 — Reglas inmutables y no contaminación

### 8.1 Verificación de TSB

`C:\Proyectos\TSB` **no es un repositorio Git**: no existe `C:\Proyectos\TSB\.git`. `git -C C:\Proyectos\TSB status --short --branch` devuelve `fatal: not a git repository (or any of the parent directories): .git`. No se inicializó Git en TSB ni se alteró su contenido para fabricar un `git status` limpio.

Para acreditar «sin tocar TSB» se usó un inventario de archivos anterior a las escrituras mutables y una comprobación posterior ([`c6_tsb_integrity_check.txt`](evidence/c6_tsb_integrity_check.txt)):

| Métrica | Antes | Después |
|---|---|---|
| Archivos regulares | 6053 | 6053 |
| Bytes totales | 2 571 107 754 | 2 571 107 754 |
| Altas | — | 0 |
| Bajas | — | 0 |
| Cambios de tamaño o `LastWriteTimeUtc` | — | 0 |

**Salvedad de evidencia:** el inventario compara ruta, tamaño y `LastWriteTimeUtc`; no se tomaron hashes SHA-256 de los 6053 archivos antes de empezar, por lo que no se afirma una comparación byte a byte. No se modificó ni eliminó ningún archivo, no se añadió ninguno y no se creó `.git`. El único directorio nuevo relacionado es `C:\Proyectos\TSB_omg_r0_evidence`, hermano de TSB, no dentro de él.

### 8.2 Resto de reglas

- **Sin arte:** no se invocó `gen_image`, `gen_video`, `gen_audio`, `gen_3d`, `canvas_gen`, `canvas_edit`, `canvas_import` ni `play`/`playtest` con captura de arte. No se generaron imágenes, sprites, retratos, música, modelos ni fuentes. Las únicas imágenes nuevas son capturas QA de la GUI/escena trivial. `omg models` reportó `none` en image/video/3d/audio.
- **Sin sistema GK2F:** el repo de producto solo tiene documentación de gobierno y evidencia. `gk2f_smoke` es un fixture de validación `Node2D` + `Label`; no contiene lógica de juego.
- **REA:** no se leyó, copió, modificó ni publicó `REA_GK2_report.md` ni otro informe REA. No se incluyó en el repo público.
- **Godot 4.7.2:** la instalación `C:\Godot` no fue modificada; solo se configuró su ruta en el plugin OMG y se usó el ejecutable para ejecutar el fixture.
- **Originalidad:** no se importó ni publicó ningún asset, dato o texto de Koei. El repo `gk2f` contiene únicamente documentación y evidencia original de esta fase.
- **TSB como referencia:** solo se leyó el GDD para enlazarlo; no se copiaron archivos desde TSB al repo. El enlace del README es relativo al workspace local.

**Resultado C6: PASS** conforme al objetivo sustantivo («sin tocar el repo TSB, sin generar arte, sin publicar nada del REA»). El «`git status` limpio» literal no aplica porque TSB carece de `.git`; la equivalencia se acredita con inventario antes/después y se deja explícito como límite de evidencia.

## 9. Entregables de gobierno

- [README.md](../../README.md): mínimo, con enlace canónico al GDD, alcance y documentos.
- [LICENSE](../../LICENSE): MIT.
- [.gitignore](../../.gitignore): estándar Godot 4 + estado local de OMG + secretos/OS.
- [docs/decisions.md](../decisions.md): **D-084 · Adopción de OhMyGame+MCP como banco de trabajo del agente**, con contexto, alcance (orquestación/assets/playtest), decisión de mantener Godot 4.7.2 como motor del juego y consecuencias.
- [STATUS.md](../../STATUS.md): R0 **cerrada**, C1–C6 PASS, próxima fase no iniciada.
- **Tag `gk2f-r0`**: creado sobre el commit final de R0 y publicado; C1–C6 están en PASS.

## 10. Pendientes de acción humana

**Para cerrar R0: ninguno.** No hay pasos que hayan quedado «pendientes de acción humana»:

- La GUI sí estuvo disponible y se operó; no se simuló ningún éxito.
- La app quedó abierta y usable; DSH quedó con el servidor MCP `ohmygame` conectado y habilitado.
- No se requiere sign-in de OhMyGame ni API keys para R0. La cuenta sigue sin iniciar sesión y no se añadió ningún proveedor de medios.

**Notas opcionales para fases posteriores (no bloquean R0):**

1. Para trabajo project-scoped de R1, apuntar el Working directory del servidor MCP `ohmygame` en DSH al proyecto correspondiente o registrar un servidor workspace-local; actualmente queda en `C:\Proyectos` para evitar atarlo al fixture. Si se olvida, herramientas como `project_files` operan sobre el directorio actual.
2. Si se desea el alias `ohmygame-studio` citado en el prompt, debe proporcionarlo una versión futura de OMG; en `0.0.0-beta.6.4` no existe. La configuración actual usa el comando oficial exacto `omg.exe mcp`.
3. Si TSB debe producir en el futuro evidencia literal de `git status`, su propietario tendría que inicializarlo o moverlo a un repo Git; R0 no lo hizo por la regla de no tocar TSB.
4. No se ha creado aún el proyecto Godot de producto ni `ohmygame.json` en `gk2f`; eso pertenece a R1.

## 11. Reproducción rápida

```powershell
$omg = "$env:LOCALAPPDATA\omg\bin\omg.exe"
& $omg --version
& $omg mcp-clients
& $omg plugin list
& $omg doctor
& $omg godot status
Push-Location 'C:\Proyectos\gk2f_smoke'
& $omg godot run --frames 30
Pop-Location
```

Salida esperada del último comando: `Ran 30 frames with no errors (exit 0).` y `GK2F_R0_SMOKE_OK root=Node2D label=Label text=GK2F R0 smoke: Node2D + Label`.

En DSH: Configuración → MCP; el servidor `ohmygame` debe figurar Enabled con `Tools: 86`. Para repetir la prueba project-scoped desde DSH, fijar temporalmente su Working directory en `C:\Proyectos\gk2f_smoke`, guardar/reconectar y volver a `C:\Proyectos` al terminar.

## 12. Índice de evidencia

Todo el material publicado está en [`docs/qa/evidence/`](evidence/):

| Archivo | Contenido |
|---|---|
| `01_install.log` | Transcripción de la instalación oficial de OMG |
| `c1_02_connect_ai.png` | Onboarding: OpenCode Ready |
| `c1_05_chat_agents.txt` | `omg chat agents`: OpenCode 1.19.3 activo para nuevos chats |
| `c2_01_mcp_server_enabled_manual_setup.png` | OMG Settings → External agents: MCP Server ON |
| `c2_02_omg_mcp_help.txt` | Ayuda de `omg mcp` (stdio) |
| `c3_02_plugins_installed_godot.png` | OMG Plugins → Installed: Godot v0.1.5, habilitado |
| `03_plugin_add_godot*.log`, `03_plugin_list.txt` | Preview, instalación y listado del plugin |
| `04_godot_help.txt`, `04_godot_program_set.txt`, `04_godot_status.txt` | Comandos del plugin, ruta configurada y Godot 4.7.2 detectado |
| `c4_01_dsh_mcp_ohmygame_connected.webp` | DSH: servidor añadido, Enabled, Tools: 86, conectado |
| `c4_02_dsh_mcp_server_list.webp` | DSH: lista de servidores MCP con `ohmygame` habilitado |
| `04_dsh_mcp_server_config_redacted.json` | Configuración final del servidor en DSH (sin secretos) |
| `c4_02_mcp_clients.txt` | `omg mcp-clients`: MCP on y conexiones de DSH y del cliente de control |
| `mcp_tools_list.json` | Handshake + `tools/list` crudo completo: 86 herramientas |
| `mcp_stdio_client.py` | Cliente MCP stdio de control sin dependencias |
| `c5_01_omg_godot_installed_plus_gk2f_smoke_quick_access.png` | OMG: Godot instalado y `gk2f_smoke` en Quick access |
| `c5_02_omg_projects_gk2f_smoke.png` | OMG Projects: `gk2f_smoke` visible |
| `c5_03_godot_smoke_window.png` | Ventana Godot 4.7.2 con la escena `Node2D` + `Label` |
| `c5_dsh_mcp_smoke_results.txt` | Salidas legibles de `new`, `project_list`, `godot_run`, etc. vía DSH |
| `mcp_godot_run_response.json`, `mcp_godot_status_response.json` | Respuestas JSON-RPC crudas del cliente de control |
| `05_omg_doctor.txt` | Diagnóstico `omg doctor` completo, exit 0 |
| `c6_tsb_integrity_check.txt` | Inventario TSB antes/después y salida de `git status` |
| `gk2f_smoke/*` | Copia íntegra del fixture de humo (solo texto, sin assets) |

## 13. Anexo — Texto exacto para verificación externa (KIMI)

```text
KIMI: verifica externamente la Fase R0 de GK2F.

Repositorio público: https://github.com/horaciomartinez-svg/gk2f
Commit/tag a verificar: tag gk2f-r0 (rama main).
Reporte principal: docs/qa/omg_install_report.md
Evidencia: docs/qa/evidence/ (capturas, logs, mcp_tools_list.json, fixture gk2f_smoke).

Alcance de la verificación:
1. C1: OMG 0.0.0-beta.6.4 (protocolo 1) instalado en Windows 11 x64 y GUI arrancada; OpenCode 1.19.3 conectado para nuevos chats; sin arte generado.
2. C2: MCP Server activo; comando real oficial C:\Users\horac\AppData\Local\omg\bin\omg.exe con argumento mcp, transporte stdio (sin puerto). Registrado en DSH 0.4.0-rc.1 (dsh-mcp-manager 0.18.7) como servidor "ohmygame", Enabled, cwd final C:\Proyectos, timeout 180000 ms. Nota: en esta beta NO existe el ejecutable/alias "ohmygame-studio" que menciona el instructivo; el comando real es omg.exe mcp. Verifica que la evidencia y la configuración usan el comando real y que no se fabricó un alias.
3. C3: plugin oficial godot 0.1.5 instalado, habilitado, procedente de ohmygame/godot; Godot 4.7.2.stable preexistente en C:\Godot detectado y usado sin modificarlo.
4. C4: DSH conectado con 86 herramientas y el cliente de control independiente obtuvo la misma lista (nextCursor null). La lista completa y el archivo mcp_tools_list.json están en el reporte.
5. C5: proyecto vacío gk2f_smoke creado por MCP en C:\Proyectos\gk2f_smoke (fuera de TSB), visible en project_list y en la GUI; fixture Godot de texto con raíz Node2D + Label válida, ejecutada 30 frames con exit 0 y stdout GK2F_R0_SMOKE_OK root=Node2D label=Label text=GK2F R0 smoke: Node2D + Label; captura de ventana y respuesta JSON-RPC crudas adjuntas.
6. C6: TSB no fue tocado. TSB no es un repo Git (no existe .git); por eso no hay un git status limpio literal. La evidencia es inventario antes/después: 6053 archivos, 2571107754 bytes, 0 altas, 0 bajas, 0 cambios de tamaño/LastWriteTimeUtc, y git status devuelve "not a git repository". No se generó arte, no se accedió ni publicó el REA, y no se importó nada de TSB al repo gk2f.

Resultado declarado: C1-C6 PASS con las dos salvedades factuales anteriores (nomenclatura real del comando MCP y ausencia de .git en TSB). Tag gk2f-r0 creado porque C1-C6 están en PASS.

Por favor contrasta de forma independiente: (a) contenido del repo y reporte; (b) vigencia del tag/commit; (c) configuración DSH y lista de herramientas (si tienes acceso a la máquina); (d) ejecución real de omg doctor, omg plugin list, omg mcp-clients y omg godot run --frames 30 en C:\Proyectos\gk2f_smoke; (e) que no se haya publicado ni arte ni REA. Si algo no es verificable desde tu entorno, indícalo como no verificado en lugar de asumirlo.
```
