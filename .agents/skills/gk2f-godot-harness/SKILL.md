---
name: gk2f-godot-harness
description: Use when working in the GK2F repository (C:\Proyectos\gk2f) to run or extend its Godot harness (R1/R2/R3), military and battle tests, UI smoke, evidence, clean-clone verification, or MCP/OMG smoke checks. Provides the exact commands, autoload caveats, formulas and acceptance workflow of the project.
---

# GK2F — harness y verificación

Proyecto: `C:\Proyectos\gk2f` (Godot `4.7.2.stable` en `C:\Godot\Godot_v4.7.2-stable_win64_console.exe`; OhMyGame `omg.exe` en `%LOCALAPPDATA%\omg\bin\omg.exe`).

## Reglas

- Usa el servidor MCP `ohmygame`; nunca el MCP `godot` ajeno a OMG.
- No escribas en `C:\Proyectos\TSB` (solo lectura). No leas ni publiques `REA_GK2_report.md`.
- `.godot/` no se versiona. En un clon nuevo ejecuta una vez:
  `godot --headless --editor --path . --import --quit` (registra `class_name` y `.uid`; con `.gitattributes` los JSON conservan LF y sus SHA-256).
- **Fases cerradas:** R1 `gk2f-r1` → `e5b26260`; R2 `gk2f-r2` → `b3649fa`; R3 `gk2f-r3` (ver `git tag -n1`). No modifiques la evidencia ni los tests de fases cerradas; añade tests nuevos por fase.
- La evidencia de cada fase vive en `docs/qa/evidence/<fase>/`; `.gdignore` evita que Godot importe capturas.

## Comandos

```powershell
$g = "C:\Godot\Godot_v4.7.2-stable_win64_console.exe"
$repo = "C:\Proyectos\gk2f"

# R1 (debe seguir en 194/0)
& $g --headless --path $repo --script res://tests/run_tests.gd

# R2 harness (debe seguir en 308/0; solo 2 aserciones de versión de save se adaptaron a v3)
& $g --headless --path $repo --script res://tests/run_r2_tests.gd

# R3 harness (numerado R3-001…; militar, batallas, IA, save v3, arte)
& $g --headless --path $repo --script res://tests/run_r3_tests.gd

# Loops de 2 años (R2 economía; R3 economía + IA militar)
& $g --headless --path $repo res://tests/loop_smoke_r2.tscn
& $g --headless --path $repo res://tests/loop_smoke_r3.tscn

# UI smoke R3: escribe SOLO en docs/qa/evidence/r3/ (capturas 1920×1080)
& $g --path $repo --resolution 640x360 --position 40,40 res://tests/ui_smoke_r3.tscn

# MCP smoke (herramientas DSH): mcp__ohmygame__godot_run {frames:30} y
# {scene:"res://tests/loop_smoke_r3.tscn", frames:300}; status/project_files para cwd.
```

- En Windows, si un Godot se cuelga por un error de script, usa un wrapper con timeout (en R3: `C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode headless|gui|import --log <out> --timeout 300 --arg=...`) y mata solo procesos `Godot_v4.7.2-stable_win64*` huérfanos propios.
- `tests/ui_smoke.gd` (R1) y `tests/ui_smoke_r2.gd` (R2) son históricos: no se ejecutan en R3 (sobrescriben evidencia versionada). El UI smoke R3 cubre R1/R2 con las nuevas expectativas y el flujo militar.

## Notas técnicas

- `Engine` es clase nativa de Godot: el autoload se llama literalmente `Engine` y vive en `/root/Engine`; los scripts lo referencian por ruta tipada `TurnEngine`. `--script` no carga autoloads: el harness crea `State`, `Save`, `Engine`, `Economy`, `Military` y `UI` con las clases reales.
- `GameState.new_game("france", …)` inicia la campaña TSB-2; `"francia"` conserva la muestra R1 para el harness R1.
- **Economía (R2):** precios base × factor de zona × clima × (1,20 si zona distinta); producción oficio×terreno×cultura×Köppen; expediciones N=2; save v2; D-088/D-089/D-090.
- **Militar (R3):** `MilitarySystem` (autoload `/root/Military`, `class_name MilitarySystem`), estado en `GameState.military` (`armies`, `garrisons`, `wars`, `occupations`, `battle`, `last_battle`, `quarter_reports`, `quarter_wars`, contadores). Reglas en `content/tsb/data/military.json`; 17 unidades en `content/tsb/data/units.json` (coste `factor × M × 15`, M = 1).
  - Órdenes del jugador con `TurnEngine.issue_order` y rechazos por código sin gasto: `recruit` (1 PG/región/trimestre), `form_army` (1 PG), `disband_army` (1 PG), `move_army` (1 PG + 30 oro, una vez por ejército/trimestre, adyacente; región ajena solo en guerra), `attack_region` (2 PG/trimestre; declara guerra automáticamente si falta, en el PASO 4 del flujo; el PASO 2 solo confirma), `disband_army` (1 PG; si `guarnición + ejército > 6` devuelve `garrison_full` sin gastar PG).
  - Tipos de batalla (`battle_type_for`): **N2** si la región destino tiene terreno `city`; **N3** si el defensor tiene ejército en ella (y no es ciudad); **N1** en el resto. La IA juega siempre N1/N2 headless con la fórmula de poder y **sin RNG**; el jugador consume `Engine.rng_float()` (N1/N2: 2 tiradas/ronda; N3: 1 por ataque). **Sin defensores vivos y con atacantes vivos gana el atacante en 0 rondas** (N1/N2; N2 con ambos bandos vivos y sin ruptura conserva la plaza); los **ejércitos defensores que se quedan sin unidades se eliminan** en N1/N2/N3 (no quedan ejércitos fantasma).
  - N3: malla 4×3 = 12 celdas (`tactical_grid`; `tactical_tiles` define los 12 tipos de tile y su `file`; la malla usa 9 tipos distintos: río, montaña y puente_villa no se colocan; los sprites se renderizan solo en el tablero N3). Comandos por unidad atacante: `advance`, `hold`, `retreat`, `attack` (objetivo adyacente, Manhattan ≤ 1); luego `tactical_end_turn()` (fase defensora + ronda); `tactical_auto_resolve()`; al terminar se aplica ocupación/prestigio/botín y se limpia `battle`.
  - Fórmula de poder: `unit_power = attack × (hp/hp_max) × (0,5 + moral×0,005) × (1,10 si el terreno de la región destino es favorable)`; `× factor de Mando = clamp(1 + (Mando−50)×0,004, 0,90, 1,15)`; el defensor multiplica por `terrain_defense` y, en N2, por `wall_defense` (1,35) × `city_defense` (1,20). El poder se redondea a 2 decimales (`get_army_power`).
  - IA militar: desde el turno índice 6 (7.º trimestre) ataca; recluta/forma/mueve antes. Determinista (ids ordenados); no consume RNG. Si la capital fue ocupada usa otra región propia (`owned[0]`), nunca recluta en tierra ajena y el movimiento defensivo hacia la capital exige que sea propia; la rama de ataque no comprueba tesoro (reclutar/mover sí respetan la reserva 3000/500). Sus batallas no aparecen en el boletín del jugador; las del jugador sí (líneas en «Acciones»/«Eventos» y nota anual), añadidas en `TurnEngine.end_turn` vía `Military.build_bulletin_lines`.
  - `spawn_army(fid, region, unit_ids)` y `spawn_garrison(fid, region, unit_ids)` son constructores de mundo para IA/QA (sin coste ni PG): úsalos en pruebas/UI smoke para preparar defensores (p.ej. `spawn_army("england","region_inglaterra_sur",["militia_spearman","crossbowmen"])` para forzar N3; `spawn_garrison("papacy","region_avignon",["militia_spearman"])` para N2 con defensa).
  - `resolve_quarter()` (llamado al final de `end_turn`) ejecuta IA militar y mantenimiento de ejércitos del jugador (10 oro/ejército + 2 oro/unidad; se suma a `ledger.upkeep_gold`); el botín del jugador va a `ledger.military_gold`. `begin_turn` resetea `quarter_reports`/`quarter_wars` y `army.moved`.
  - **Save v3:** `SAVE_VERSION = 3`; `load_game` acepta 0/1/2/3; saves v2/v1/v0 sin `military` cargan con defaults vacíos; N3 a mitad persiste en `state.military.battle` (incluye RNG). El R2 harness conserva 308 aserciones (solo las 2 de versión de save esperan 3).
- **Texto:** todo texto nuevo de UI/economía/militar en `content/tsb/text/es.json` (`Economy.text`/`Military.text` o `eco_text`/`mil_text`); errores por código con `error_text` (`errors.<codigo>`). No añadas literales nuevos en `.gd`.
- **Arte (R3):** transferido de TSB (copia literal) a `content/tsb/art/`: `units/<unit_id>/<id>_{march,idle,attack,impact,death}_N.png` (235), `projectiles/` (3), `tiles/` (12), `portraits/` (14); registrado en `content/tsb/art/manifest.json` → `transferred` (264) y en `content/tsb/IMPORT_MANIFEST.md` (tabla completa); auditoría en `docs/qa/evidence/r3/art_audit.md`. Los 14 assets OMG de R2 siguen en `manifest.json` → `assets` (el harness R2 los valida). No se generó arte en R3. **Uso real en R3:** retrato de Francia en el mapa, 9 tipos de tile y sprites animados en el tablero N3 (marcha/idle/ataque/muerte); los 34 frames `impact`, los 3 proyectiles y 3 tiles quedan transferidos sin uso; los paneles Reclutar/Ejércitos/Atacar son texto.

## Evidencia y cierre

- Guarda logs finales en `docs/qa/evidence/r3/`: `harness.log` (R1+R2+R3), `ui_smoke.log`, `clean_copy_check.log`, `mcp_godot_run_main.log`, `mcp_godot_run_loop.log`, `omg_models.txt`, `omg_jobs.txt`, `omg_status_final.txt`, `omg_mcp_clients.txt`, `c10_tsb_integrity_check.txt`, `capture_manifest.json`, `SHA256SUMS`, `art_audit.md`.
- Normaliza logs a UTF-8 sin BOM (PowerShell 5.1 `*>` escribe UTF-16LE; usa el wrapper `run_godot.py` o decodifica y reescribe).
- El harness R3 tiene 412 aserciones (R3-378…R3-412 son regresiones AG-4: sin defensores, sin ejércitos fantasma, IA sin capital ajena, tope en Disolver); al añadir tests, mantén el total y súbelo en el reporte/README/STATUS.
- Limpia `.import` de la evidencia; los `.import` de arte en `content/tsb/art/` sí se versionan. `.gdignore` en `docs/qa/evidence/` evita importar capturas.
- El UI smoke R3 escribe sus propias capturas en `docs/qa/evidence/r3/`; en un clon, ejecútalo en copia temporal o restaura con `git checkout -- docs/qa/evidence/r3`.
- Auditoría AG-4: subagente solo lectura antes del commit. Commit final, tag anotado `gk2f-r3`, push, clon limpio del tag remoto y verificación de hashes.
- **TSB:** C10 se acredita comparando el inventario actual con la línea base de R2 (`C:\Proyectos\gk2f_r2_evidence\tsb_before_files.csv`): 6053 archivos / 2 571 107 754 bytes / 0 cambios; `.git` raíz ausente; repo anidado `sovereigns-blood/.git` preexistente intacto.
