---
name: gk2f-godot-harness
description: Use when working in the GK2F repository (C:\Proyectos\gk2f) to run or extend its Godot harness, R2 economy tests, UI smoke, evidence, clean-clone verification, or MCP/OMG smoke checks. Provides the exact commands, autoload caveats and acceptance workflow of the project.
---

# GK2F — harness y verificación

Proyecto: `C:\Proyectos\gk2f` (Godot `4.7.2.stable` en `C:\Godot\Godot_v4.7.2-stable_win64_console.exe`; OhMyGame `omg.exe` en `%LOCALAPPDATA%\omg\bin\omg.exe`).

## Reglas

- Usa el servidor MCP `ohmygame`; nunca el MCP `godot` ajeno a OMG.
- No escribas en `C:\Proyectos\TSB` (solo lectura). No leas ni publiques `REA_GK2_report.md`.
- `.godot/` no se versiona. En un clon nuevo ejecuta una vez:
  `godot --headless --editor --path . --import --quit` (registra `class_name` y `.uid`).
- R1 está cerrada (`gk2f-r1` → `e5b26260`). No modifiques sus tests/evidencia; añade tests R2 en archivos nuevos.
- La evidencia de cada fase vive en `docs/qa/evidence/<fase>/`; `.gdignore` evita que Godot importe capturas.

## Comandos

```powershell
$g = "C:\Godot\Godot_v4.7.2-stable_win64_console.exe"
$repo = "C:\Proyectos\gk2f"

# R1 (debe seguir en 194/0)
& $g --headless --path $repo --script res://tests/run_tests.gd

# R2 harness (numerado R2-001…)
& $g --headless --path $repo --script res://tests/run_r2_tests.gd

# Loop de 2 años (R2) y loop R1
& $g --headless --path $repo res://tests/loop_smoke_r2.tscn

# UI smoke R2: escribe SOLO en docs/qa/evidence/r2/ (capturas 1920×1080)
& $g --path $repo --resolution 640x360 --position 40,40 res://tests/ui_smoke_r2.tscn

# MCP smoke (herramientas DSH): mcp__ohmygame__godot_run {frames:30} y
# {scene:"res://tests/loop_smoke_r2.tscn", frames:240}; status/project_files para cwd.
```

## Notas técnicas

- `Engine` es clase nativa de Godot: el autoload se llama literalmente `Engine` y vive en `/root/Engine`; los scripts lo referencian por ruta tipada `TurnEngine`. `--script` no carga autoloads: el harness crea `State`, `Save`, `Engine`, `UI` y (R2) `Economy` con las clases reales.
- `GameState.new_game("france", …)` inicia la campaña TSB-2; `"francia"` conserva la muestra R1 para el harness R1.
- RNG: `TurnEngine.rng_float()`/`rng_int_range()` persisten `State.rng_state` (string decimal) y `rng_position`; el save v2 conserva la secuencia. No uses `randi()`/`randf()` globales.
- Errores del motor económico: códigos (`no_merchants`, `foreign_region`, `market_closed`, …); la UI los traduce con `Economy.error_text(reason)` (clave `errors.<codigo>`) desde `content/tsb/text/es.json`.
- Textos nuevos de UI: solo `content/tsb/text/es.json`; no añadas literales nuevos en `.gd`.

## Evidencia y cierre

- Guarda logs de la corrida final en `docs/qa/evidence/r2/`: `harness.log`, `ui_smoke.log`, `clean_copy_check.log`, `mcp_godot_run_main.log`, `mcp_godot_run_loop.log`, `omg_models.txt`, `omg_jobs.txt`, `omg_status_final.txt`, `c10_tsb_integrity_check.txt`, `capture_manifest.json`, `SHA256SUMS`, `art_previews/`.
- Normaliza logs a UTF-8 sin BOM (PowerShell 5.1 `*>` escribe UTF-16LE).
- Limpia `.import` de la evidencia (mantén `.gdignore`); los `.import` de arte en `content/tsb/art/` sí se versionan.
- El UI smoke R2 escribe sus propias capturas; no debe tocar `docs/qa/evidence/r1/`. En un clon, ejecútalo en copia temporal o restaura con `git checkout -- docs/qa/evidence/r2` (las capturas de Guardar/Cargar incluyen la hora).
- Auditoría AG-4: subagente solo lectura antes del commit. Commit final, tag anotado `gk2f-r2`, push, clon limpio del tag remoto y verificación de hashes.
