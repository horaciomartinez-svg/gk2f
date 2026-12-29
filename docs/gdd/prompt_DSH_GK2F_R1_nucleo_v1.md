# PROMPT DSH — GK2F Fase R1: Núcleo (turno/estaciones/PG, mapa, consejo navegable)

> Copiar y pegar en DeepSeek Harness como nueva instrucción. Alcance: implementar el núcleo del motor en el repo `gk2f`. Sin arte generado, sin tocar el workspace TSB.

---

## 1. Contexto

- **R0 CERRADA y verificada** (tag `gk2f-r0`): OMG `0.0.0-beta.6.4` + MCP operativo (comando real `C:\Users\horac\AppData\Local\omg\bin\omg.exe mcp`, stdio; el alias `ohmygame-studio` NO existe — no usarlo), plugin oficial `godot 0.1.5`, Godot `4.7.2.stable` en `C:\Godot` (no modificar).
- **Especificación (rutas exactas en el workspace; el usuario las colocará antes de ejecutar este prompt):** `C:\Proyectos\gk2f\docs\gdd\GDD_Motor_GK2_Fiel_v1.md` (paridad M-01…M-18) y `C:\Proyectos\gk2f\docs\gdd\GDD_TSB2_Sobre_Motor_GK2F_v1.md` (content pack TSB-2, incluye la Norma de oro §1.1 de paridad mecánica). Verifícala existencia de ambos antes de empezar; si falta alguno, detente y pídela — no improvises la especificación. Decisión previa: D-084.
- **Nota operativa (de la verificación R0):** usa el servidor MCP `ohmygame` para godot_run/playtest. DSH tiene además un servidor MCP llamado `godot` **ajeno a OMG** — no lo uses para esta fase.

### Reglas inmutables
1. Prohibido generar imágenes/audio/video/3D (cero llamadas a `gen_*`, `canvas_gen`, `canvas_edit`, `canvas_import`). La UI usa formas/colores planos y tipografía por defecto.
2. Workspace TSB: solo lectura como referencia; jamás escribir en él. No es repo Git: acreditar con inventario antes/después.
3. `REA_GK2_report.md`: jamás leer/copiar/publicar. La paridad mecánica se implementa desde el GDD (tabla M-01…M-18), que es la especificación autorizada.
4. Contenido 100% original: cero assets/datos/texto de Koei.

## 2. Objetivo de R1 (único)

Dejar el **núcleo del motor jugable** en el repo `gk2f`: proyecto Godot 4.7.2 dentro del repo, loop de turno trimestral con estaciones nombradas y tinte, PG con gating booleano, mapa mundial navegable con regiones data-driven, consejo con 4 ministerios navegables, HUD estacional, boletín trimestral, crónica anual persistida y guardado (slots + autosave básico). **Nada de economía/militar/familia/diplomacia jugable** (R2-R4).

## 3. Preparación (antes de codificar)

1. **Plan AG-0** con reparto y criterios; registrar decisiones nuevas al cerrar (D-085+, ver §7).
2. **Proyecto OMG de producto:** convertir el repo en proyecto OMG (`omg init` en `C:\Proyectos\gk2f`) para que las herramientas `project_*`/`godot_*` operen sobre él. Documentar `ohmygame.json` resultante.
3. **cwd MCP:** apuntar el Working directory del servidor `ohmygame` en DSH a `C:\Proyectos\gk2f` (es el proyecto de trabajo de esta fase; documentar el cambio y restaurar a `C:\Proyectos` solo si otra fase lo requiere).
4. **Proyecto Godot:** crear `project.godot` en la raíz del repo (Godot 4, `config_version=5`, viewport 1920×1080, main scene `res://scenes/main.tscn`); ignorar `.godot/` (ya está en `.gitignore`).

## 4. Especificación del núcleo

### 4.1 Autoloads mínimos (GDScript tipado)
- `Engine` — loop de turno: `begin_turn()` (reset de flags booleanos de gating, M-02), `end_turn()` (resolución → boletín → avance de estación → autosave), año/trimestre, RNG sembrado por partida.
- `State` — estado del mundo en diccionario serializable: facciones, regiones (id, nombre, facción, adyacentes, terreno), año, trimestre, tesoros, prestigio, chronicle.
- `Save` — `save_game(slot)`, `load_game(slot)`, `get_save_slots()`, slot `autosave`; cabecera con versión, semilla, facción jugadora, año.
- `UI` — pila de pantallas, ayuda contextual «?» (claves de `data/context_help.json`), Consejero (toggle `advisor_enabled`, default true en dificultad principiante).

### 4.2 Turno, estaciones y PG (paridad M-01…M-03)
- Trimestre = unidad de acción; 4 trimestres = año. `get_season_name(q)`: 1→Primavera, 2→Verano, 3→Otoño, 4→Invierno; tinte de pantalla por estación (4 tintes definidos como Color modulado sutil, sin arte).
- `get_season_label()`: «{Estación} {Año}». HUD exacto: **«Primavera 1337 — Tesoro: 8000 oro — PG: 38/38»**.
- PG: `PG = 30 + floor(prestigio / 10) + bonus − penalizaciones`. Gating booleano por orden (M-02): cada orden tiene flag por trimestre; **no existe pool de puntos de acción** distinto de los PG.
- Flujo: órdenes → **«¿Confirmas tus órdenes?»** con log del trimestre (Corregir/Confirmar) → resolución → **boletín** (≥5 categorías: ingresos/gastos, apoyo, acciones, corte, eventos; textos data-driven) → avance de estación. Al cierre del año: **«Crónica del año {Año}»** y pestaña Crónica con histórico persistido (`state.chronicle`, defaults `[]` en cargas antiguas).

### 4.3 Mapa mundial (paridad M-13 nivel datos)
- `data/regions.json` + schema: para R1, **12 regiones de muestra** inspiradas en el mapa 1337 (p. ej. Normandía, Flandes, Borgoña, Aquitania, Gascuña, Brabante, Savoya, Provenza, Languedoc, Berry, Picardía, Bretaña) con `adjacent`, `terrain`, `faction`.
- Pantalla mapa: regiones como polígonos/coloreadas por facción (ColorRect/Polygon2D planos, sin sprites), clic → panel lateral (nombre, facción, tesoro si es propia); panel del gobernante con placeholder de retrato (recuadro con iniciales — **sin generar arte**).
- Movimiento de ejércitos: **no** en R1 (R3).

### 4.4 Consejo (paridad M-04)
Pantalla consejo con 4 ministerios — **Familia, Militar, Economía, Diplomacia** — navegables. Cada ministerio lista sus acciones futuras; toda acción no implementada aparece **deshabilitada** con etiqueta visible «R2»/«R3»/«R4» (regla: **cero botones muertos**: nada de botones que no hagan nada ni den feedback). Botón «?» por pantalla con textos de `data/context_help.json` (mínimo 8 claves en R1: main_menu, world_map, council, family, military, economy, diplomacy, year_end).

### 4.5 Guardado (paridad M-17)
Slots nombrados múltiples (mínimo 3 + `autosave` tras cada `end_turn()`), serialización JSON de `State` con cabecera versionada; carga de partidas de versiones anteriores con defaults (chronicle `[]`, advisor true, gating limpio). `user://saves/`.

## 5. Verificación obligatoria

1. **Harness propio** `tests/` (sin dependencias, corrido con Godot headless `--script`): casos mínimos — secuencia de estaciones 4 trimestres → año; fórmula PG con 3 valores de prestigio; gating booleano (orden usada → no repetible en el mismo trimestre, sí en el siguiente); save→load roundtrip **hash-exact** del estado; chronicle persistida tras carga; compatibilidad de save sin `chronicle`.
2. **Smoke vía MCP:** `mcp__ohmygame__godot_run` sobre el proyecto, 30 frames, exit 0, y `godot_run` con una escena de test del loop (1 año simulado por script, sin UI).
3. **ui_smoke:** recorrido de pantallas sin errores (main → nueva partida → mapa → consejo ×4 → terminar turno → boletín → año 2).
4. **Capturas 1920×1080** con SHA-256 en `docs/qa/evidence/r1/`: mapa con HUD «Primavera 1337», tinte de las 4 estaciones (4 capturas), consejo (1 por ministerio), «¿Confirmas tus órdenes?», boletín, crónica, guardar/cargar.
5. **Cero arte:** declaración + `omg models`/jobs en reporte; UI solo con nodos planos.

## 6. Criterios de aceptación

| ID | Criterio | Evidencia |
|---|---|---|
| C1 | Proyecto Godot 4.7.2 en el repo + proyecto OMG registrado | project.godot, ohmygame.json, `omg godot status` |
| C2 | Paridad M-01/M-02/M-03: estaciones+tinte, gating booleano, PG | tests harness PASS |
| C3 | HUD «{Estación} {Año} — Tesoro — PG» correcto en las 4 estaciones | capturas ×4 |
| C4 | Mapa con 12 regiones data-driven, coloreadas, clic → panel | captura + test |
| C5 | Consejo 4 ministerios navegables, acciones futuras deshabilitadas etiquetadas, 0 botones muertos | capturas + revisión |
| C6 | «¿Confirmas tus órdenes?», boletín ≥5 categorías, crónica anual persistida | capturas + test roundtrip |
| C7 | Guardado multi-slot + autosave por trimestre; carga de saves antiguos con defaults | tests |
| C8 | Ayuda «?» ≥8 claves; Consejero conmutable | captura + test |
| C9 | Harness completo verde + smoke MCP exit 0 | logs en reporte |
| C10 | Reglas inmutables: cero arte, TSB intacto (inventario antes/después), sin REA, sin assets de Koei | evidencia C6-style |

## 7. Gobierno y entregables

1. `docs/decisions.md`: **D-085** (núcleo de turno/estaciones/PG/gating), **D-086** (mapa+consejo navegables), **D-087** (guardado multi-slot+autosave) — con contexto/decisión/consecuencia.
2. Si el usuario dejó los dos GDD en `docs/gdd/`, incluirlos en el commit de gobierno de R1 (corrige el enlace del README).
2. `docs/qa/r1_report.md` con criterios C1-C10, evidencia e índice.
3. `STATUS.md`: R1 cerrada o estado parcial explícito.
4. **Tag `gk2f-r1`** solo si C1-C10 PASS (si hay parciales, declararlo y no etiquetar como cierre).
5. GDD del motor actualizado si la implementación reveló desviaciones de la especificación (registrarlas, no esconderlas).
6. Entregar al usuario: ruta del reporte, estado C1-C10 y el texto exacto para KIMI (verificación externa).

## 8. Exclusiones explícitas

- Sin economía jugable (R2), sin militar/movimiento/batallas (R3), sin familia/diplomacia jugables (R4), sin campaña completa ni eventos (R5).
- Sin generación de arte ni importación de assets desde TSB en R1 (el mapa usa regiones de **muestra**, no el dataset completo; el trasvase con `IMPORT_MANIFEST.md` es trabajo de R2-R3).
- Sin tocar `C:\Godot`, el workspace TSB, o el REA. Escenarios 1402/1453 fuera de alcance.
- No usar el servidor MCP `godot` de DSH; usar `ohmygame`.
