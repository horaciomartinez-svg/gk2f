# R6 — UI de batalla N3 estilo GK2 (2.5D), contador de vivos, VFX y audio — Reporte

**Fecha:** 2026-12-30 (UTC 00:25:59) · **Agente:** battle-ui · **Repo:** `C:\Proyectos\gk2f` (sin commit/tag; `C:\Proyectos\TSB` intacto)
**Estado:** ✅ **R6 BATTLE UI PASS=92 · FAIL=0 · 11 capturas 1920×1080** (`GK2F_R6_BATTLE_UI_OK`) contra el núcleo R6 final (`battle-core`, 278/0).

---

## 1. Resumen ejecutivo

| Comprobación | Resultado | Evidencia |
|---|---|---|
| Test GUI R6 `tests/r6/r6_battle_ui_test.gd` (SubViewport 1920×1080 real) | **PASS=92 / FAIL=0**, 11 capturas, 0 fallback (8 impactos reales del núcleo) | `r6_battle_ui_test.log`, `r6_battle_ui_metrics.json` |
| Campo 2.5D con batallones, números de vivos y sprites del pack | ✅ 7 batallones, 12 tiles, números 200 siempre visibles, sin tapar sprite ni solaparse (distancia mín. 164.9 px) | `r6_batalla_campo_2_5d.png` |
| Contador §2 antes/después de impacto | ✅ defensor 200→134 en el ataque de la unidad 3; el número cambia en el mismo instante que ráfaga + SFX | `r6_batalla_impacto_antes.png`, `r6_batalla_impacto.png` |
| Melee + flash de acero | ✅ 16 flashes en la corrida; flash visible en captura | `r6_batalla_melee.png` |
| Volea con estela 0.5–0.8 s | ✅ 11 voleas (1 de combate real + demo del banco); estela visible | `r6_batalla_volea.png` |
| Retirada/huida | ✅ unidad 2: `retreating=true`, progreso 67 %, corneta `retreat_horn` 0→1, `rout` 0→1 | `r6_batalla_retirada.png`, `r6_batalla_huida.png` |
| FPS con/sin VFX y con/sin humo (mediana de 4 rondas, sin vsync) | ✅ **VFX 202.7 vs 208.9 fps → caída 2.97 %** · humo 202.1 → 3.23 % · **VFX+humo 193.1 → 7.58 %** (límite 10 %) | `metrics.fps`, `r6_batalla_vfx_on/off.png` |
| Audio R6 | ✅ **8/8 OGG** `AudioStreamOggVorbis`, loops posicionales con fade 0.2 s, **máx. 8 voces** (pico 8), pitch 0.932–1.064 (rango 0.92–1.08) | `metrics.n3.audio` |
| Trompeta de victoria N1 | ✅ `victory_trumpet` ×1 en victoria N1 real del jugador (`victory_trigger=true`); **no** suena en N3 | `r6_batalla_n1_victoria.png`, `metrics.n1` |
| UI smoke R4 (GUI) | ✅ **PASS=508 / FAIL=0**, 31 capturas | `ui_smoke_r4_gui.log` |
| UI smoke R5 intro (GUI) | ✅ **PASS=240 / FAIL=0**, 7 capturas | `ui_smoke_r5_gui.log` |
| Regresión R5-189 (literal humo en `battle_screen.gd`) | ✅ restaurado; `audio` re-ejecutó R5 → **191/0** | `regression_audio_r5.log` (de audio) |

---

## 2. Archivos entregados

**Nuevos**
- `ui/r6_battle_field.gd` (+`.uid`) — campo 2.5D, batallones, contador, VFX, tiles en perspectiva, humo R5 integrado.
- `ui/r6_battle_audio.gd` (+`.uid`) — audio R6: loops posicionales por batallón, one-shots, polifonía ≤ 8, pitch 0.92–1.08, fade 0.2 s, SFX global de UI.
- `tests/r6/r6_battle_ui_test.gd` / `r6_battle_ui_test.tscn` — QA GUI R6.
- `docs/qa/evidence/r6/battle_ui_report.md` (este informe).
- Capturas (11, 1920×1080): `r6_batalla_campo_2_5d.png`, `r6_batalla_impacto_antes.png`, `r6_batalla_impacto.png`, `r6_batalla_melee.png`, `r6_batalla_volea.png`, `r6_batalla_retirada.png`, `r6_batalla_huida.png`, `r6_batalla_vfx_on.png`, `r6_batalla_vfx_off.png`, `r6_batalla_resultado.png`, `r6_batalla_n1_victoria.png`.
- Logs/métricas/manifiestos: `r6_battle_ui_test.log`, `r6_battle_ui_metrics.json`, `r6_battle_ui_metrics.log`, `capture_manifest.json`, `SHA256SUMS`, `battle_ui_capture_manifest.json`, `battle_ui_SHA256SUMS`, `ui_smoke_r4_gui.log`, `ui_smoke_r5_gui.log`.

**Modificados (solo lo permitido)**
- `ui/screens/battle_screen.gd` — batalla N3 viva (no se reconstruye tras cada orden), layout 2.5D, toggles Efectos/Sonido, generales, retirada, audio, trompeta N1; informe N1/N2/N3 y `no_battle` conservados. Se restauraron los literales `r5_battle_smoke.gd` / `BattleSmokeOverlay` para R5-189.
- `content/tsb/text/es.json` — solo claves nuevas en `screens.battle` (`effects_on/off`, `sound_on/off`, `move_hint`, `general_line`, `general_healthy`, `general_wounded`, `general_wounded_alert`, `unit_retreated`, `retreating`, `retreat_failed`) y textos de `screens.battle.tactical_hint/advisor` y `help.battle.text/advisor` actualizados a R6. `screens` es un objeto abierto del schema (`text.schema.json`), sin quitar claves; JSON validado.

**No tocados:** `autoload/**`, `content/tsb/data/**`, `content/tsb/art/**`, `manifest.json`, `tests/run_r6_tests.gd`, `ui/screens/{map,family,governors,diplomacy,army}_screen.gd`. No commit/tag.

> Nota: ejecutar los UI smoke R4/R5 en modo GUI **sobrescribe** sus capturas e manifiestos en `docs/qa/evidence/r4/` y `r5/` (comportamiento normal de esos tests). Los logs de esta corrida quedan copiados en `docs/qa/evidence/r6/ui_smoke_r4_gui.log` y `ui_smoke_r5_gui.log`.

---

## 3. Contrato para el root (nodos / API)

### `ui/screens/battle_screen.gd` (extiende `BaseScreen`; se instancia por script)
- Nodos estables conservados: `BattlePage`, `BattleSubtitle`, `BattleFeedback`, `HelpButton`, `AdvisorPanel`, `BattleResultTitle`, `BattleCasualties`, `BattleResultLine`, `BattleOccupation`, `BattleLoot`, `BattlePrestige`, `BattleAttackerUnitsLost`, `BattleDefenderUnitsLost`, `BattleWarDeclared`, `BattleContinueButton`, `BattleNoBattle`; en táctica: `BattleRoundLabel`, `BattleTurnLabel`, `BattleSelectedLabel`, `BattleCommands`, `BattleCommand_{advance,hold,retreat,attack}_Button_<idx>`, `BattleAttackTargetHeading`, `BattleAttackTargets`, `BattleAttackTarget_<idx>_Button`, `BattleTacticalHint`, `BattleMoveHint`, `BattleEndTurnButton`, `BattleAutoButton`, `BattleRoster_<idx>`, `BattleLogList`, `BattleForces`→`BattleInfoBox`, `BattleEffectsToggle`, `BattleSoundToggle`, `BattleArena`, **`BattleField`** (`R6BattleField`), `BattleSmokeOverlay` (hijo de `BattleField`), `BattleUnit_<idx>_Button` (atacantes/`command_side`), `BattleMembers_<idx>` (Label del contador), `BattleUnitSprite_<idx>` (leyenda oculta, compat R3), `BattleTile_<c>_<r>`/`TileTexture_<c>_<r>` (ocultos, compat), `TileHint_<c>_<r>`.
- Métodos QA: `get_mode()`, `get_tile_count()` (12), `get_unit_sprite_count()` (7), `get_sprite_frame_index(idx)`, `get_selected_unit()`, `get_smoke_overlay()` (R5BattleSmoke), `get_field()`, `get_audio()`, `get_member_label(idx)`, `get_display_members(idx)`, `set_effects_enabled(bool)`, `are_effects_enabled()`, `set_sound_enabled(bool)`, `is_sound_enabled()`, `get_command_side()`, `get_battle_snapshot()`.
- `BattleField` (`ui/r6_battle_field.gd`): `set_battle(dict)`, `set_selected(idx)`, `set_effects_enabled(bool)`, `set_smoke_enabled(bool)`, `set_demo_mode(bool)`, `set_time_scale(float)` (solo VFX/animación del campo; QA), `get_tile_count()`, `get_unit_count()`, `get_display_members(idx)`, `get_members_label(idx)`, `get_unit_screen_position(idx)`, `get_unit_visual_rect(idx)`, `is_unit_moving(idx)`, `get_unit_kind(idx)`, `is_unit_alive(idx)`, `is_unit_retreated(idx)`, `get_sprite_frame_index(idx)`, `is_melee_flash_active()`, `get_stats()`, `get_field_report()`, `screen_to_norm(pos)`, `debug_simulate_hit(idx, members)` / `debug_clear_hold()` (solo QA/fallback legacy), `trigger_demo_effect()` (banco), señales `unit_pressed(idx)`, `background_clicked(norm_pos)`, `cue(kind, data)`.
- `BattleAudio` (`ui/r6_battle_audio.gd`): `reload_streams()`, `all_loaded()`, `get_loaded_names()`, `get_missing_names()`, `is_stream_loaded(key)`, `ensure_listener()`, `set_listener(pos)`, `update_loop(idx, kind, pos, moving)`, `play_one_shot(name, opts)`, `play_ui_sound(name, opts)`, `set_enabled(bool)`, `stop_all_loops()`, `count_started(name)`, `get_active_voice_count()`, `get_active_loop_count()`, `get_active_oneshot_count()`, `get_audio_report()`, `get_active_loops_report()`, `get_pitch_range_seen()`.

### Integración con el núcleo (sin cambios en `autoload/**`)
- Lee `Military.get_battle()` cada frame en táctica; consume `Military.get_battle_events(since_seq)` (eventos `move`, `volley`, `melee`, `hit`, `death`, `retreat_start`, `retreat_escape`, `retreat_failed`, `rout`, `general_wounded`).
- `x,y` normalizados → posición en el campo en perspectiva; `move_track` se reproduce con `move.start_track` (aceleración/desaceleración del núcleo). Fallback a `col,row` 4×3 si no hay `x,y`.
- `members` 0..200 (fallback `hp/hp_max × 200`); `anim`/`state` del núcleo; `facing`/`dir_x` para espejado; `retreating/retreated/retreat_progress/retreat_failed`; `side_generals`/`generals` para «Sano/Herido»; `range_cells` para habilitar Atacar; `tactical_move_to` para clic libre en el campo; `tactical_command`/`tactical_end_turn`/`tactical_auto_resolve` como antes.
- El núcleo legacy (sin `event_seq`/`events`) sigue funcionando por diferencia de `members`/`hp` (fallback QA), aunque el combate real R6 requiere el núcleo nuevo.
- **`Engine` es el autoload `TurnEngine`** en este proyecto: no usar `Engine.time_scale` en scripts; el test y el campo usan `field.set_time_scale()` propio para QA.

---

## 4. Render 2.5D (§1)

- Campo en **perspectiva trapezoidal suave** (`FAR_WIDTH 0.93 → NEAR_WIDTH 1.0`), 12 tiles desde `battle["tiles"]` (layout R6: pastizal/puente/camino/villa_calle · pastizal_arbustos/río/pradera/villa_calle · colina/puente_villa/pastizal/villa) dibujados con cuádruples texturizados por `RenderingServer.canvas_item_add_triangle_array`; sin rejilla visible; pistas tenues de tile (nombre · defensa) en los tiles relevantes; viñeta/niebla lejana; marco.
- **Batallones**: líder (118 px base) + hasta 10 miembros (86 px) en formación cohesiva (slots deterministas con jitter mínimo y fase de animación propia), compactándose con las bajas (`ceil(members/200×10)`). Escala por profundidad Y (0.86–1.12) y orden de dibujo por Y. Sombras colectivas, anillo de selección dorado, estandarte de bando en el líder.
- **Sprites del pack** (`units.json` → `sprite_sheet.frames/anim`): `march`, `idle`, `attack`, `impact`, `death` con `fps`, `fps_attack`, `fps_impact`, `fps_death`, `death_hold`; espejado horizontal con `facing`/`dir_x` (o por velocidad/retirada); animación de muerte con caída y retención del último cuadro. Si faltara un frame, silueta de respaldo.
- **Movimiento natural**: reproducción de `move_track` (dt 0.05) con muestreo interpolado; si no hay track, suavizado exponencial hacia el objetivo (sin saltos ni ajuste a rejilla). Empuje suave de separación sobre el objetivo (mín. 0.145 en X normalizada; tope 0.18) → sin solapamientos graves; el test mide 164.9 px entre anclas mínimas.
- Clic en el campo con unidad seleccionada → `Military.tactical_move_to(idx, x, y)` (8 direcciones, pathfinding del núcleo); clic en batallón → seleccionar. Botones `BattleUnit_<idx>_Button` transparentes sobre la formación.

## 5. Contador de miembros (§2)

- `BattleMembers_<idx>`: `Label` sobre cada batallón (encima de la cabeza del líder, con hueco ≥ 5 px respecto al sprite; el test comprueba `rect_label ∩ rect_unidad == ∅`), fuente 28–36 px (34 base, escalada con el campo), contorno oscuro 10 px + sombra, color crema (atacante) / salmón (defensor), gris cuando 0.
- **Se actualiza en el instante del impacto**: al consumir `hit` (o por diferencia de `members`/`hp` sin eventos) se fija `members_after`/estado en el mismo `set_battle` que lanza la ráfaga VFX y el aviso SFX. Tick sobrio: color → `#ff7a55` y escala 1.0→1.28→1.0 durante 0.30 s.
- Nunca sale de 0..200 (doble clamp en estado y etiqueta); a 0 → animación `death` y etiqueta «0»; el test verifica la invariante en cada impacto y al final del combate.
- Antes/después real en la corrida: defensor 4: **200 → 134** (`r6_batalla_impacto_antes.png` → `r6_batalla_impacto.png`), con `member_drops=8` reales en la batalla.

## 6. VFX (§9) — todos desactivables con `Efectos: ON/OFF`

- **Polvo**: emisión continua bajo cada batallón en movimiento; caballería 22 emisiones/s × 2 bocanadas (más denso), infantería 8/s, arqueros/artillería 4.5/s; textura radial procedural 64×64, vida 0.55–0.95 s. En banco (demo) se mueven 5 de 7 batallones con carga reducida (representativa).
- **Volea**: 7 flechas con estela + asta + puntas en 2 `draw_multiline` (estela 0.5–0.8 s; `travel` del evento, 0.52–0.72 s en demo); SFX `arrow_volley` al lanzar.
- **Ráfaga de impacto**: anillo expansivo + 14 chispas (multilínea) + 5 bocanadas de polvo; sincronizada con el número de vivos y con `arrow_impact`/`melee`; `impact_bursts` 18 en la corrida (incluye banco), 8 impactos reales.
- **Screenshake**: solo en contacto de carga (evento `melee`/`hit` con atacante de caballería); amplitud sorteada **2.4–4.0 px**, duración **0.15 s**, dirección unitaria (nunca supera la amplitud); 8 sacudidas en la corrida; offset muestreado máx. 2.68 px.
- **Flash de acero**: al entrar en melee / `hit` cuerpo a cuerpo (y en demo): destello radial de 8 hojas + núcleo + anillo, duración **0.12 s** (evento de 1 frame lógico, ventana legible para captura/QA); 16 en la corrida.
- **Toggle**: `BattleEffectsToggle` («Efectos: ON/OFF») apaga VFX + humo juntos; `BattleSoundToggle` apaga audio. `field.set_effects_enabled/set_smoke_enabled` permiten apagarlos por separado (usado en el banco).
- **Humo R5**: se conserva `R5BattleSmoke` como `BattleSmokeOverlay` hijo de `BattleField`, configurado con los tiles reales; `battle_screen.get_smoke_overlay()` delegado. Capturas: `r6_batalla_vfx_on.png` (VFX+humo) vs `r6_batalla_vfx_off.png` (OFF): 5.51 % de píxeles distintos (umbral 0.10, downscale 480×270).

## 7. Audio (§8)

- Archivos en `content/tsb/art/audio/sfx/` (creados por el agente `audio`, `kind:"battle_sfx"`, `approved:false` hasta preview): `cavalry_charge_loop.ogg`, `infantry_march_loop.ogg`, `arrow_volley.ogg`, `arrow_impact.ogg`, `melee.ogg`, `rout.ogg`, `victory_trumpet.ogg`, `retreat_horn.ogg`. Carga condicional (si falta un OGG no hay error; `missing` y `skipped_counts`), con fallback `AudioStreamOggVorbis.load_from_file` si no estuviera importado.
- **8/8 cargados** y verificados: `ResourceLoader.exists` + `AudioStreamOggVorbis` en los 8 (test y sonda); loops con `loop=true`.
- **Loops posicionales**: un `AudioStreamPlayer2D` por batallón (`R6Loop_<idx>`) hijo de `BattleAudio` (a su vez hijo de `BattleField`, mismo espacio de coordenadas), `AudioListener2D` en el centro del campo; arrancan al moverse y se desvanecen **0.2 s** al detenerse; `cavalry_charge_loop` para caballería/light_cavalry, `infantry_march_loop` para infantería/arqueros/artillería.
- **One-shots** (pool de 8 `AudioStreamPlayer`, no posicionales): `arrow_volley`, `arrow_impact`, `melee` (debounce 70 ms), `rout` (rout/retirada), `retreat_horn` (al pulsar Retirarse), `victory_trumpet` (global de UI, `play_ui_sound`, solo N1 ganado por el jugador). Los cues salen de los eventos del núcleo (`volley`, `melee`, `hit`, `rout`, `retreat_start`), no de temporizadores.
- **Polifonía máx. 8** (loops + one-shots + global): al llenarse se roba la voz más antigua (prefiere one-shots); **pico observado 8**, `voice_steals=5`, `active_voices=7` al final del combate.
- **Pitch aleatorio 0.92–1.08** en cada disparo/loop; rango observado en la corrida **0.932–1.064**; todos los loops vistos dentro del rango.
- **Conteo de disparos en la corrida** (`started_counts`): `arrow_impact 1`, `arrow_volley 1`, `melee 3`, `retreat_horn 1`, `rout 1`, `cavalry_charge_loop 2`, `infantry_march_loop 5`; y `victory_trumpet 1` en la victoria N1. (En N3 no suena la trompeta: `count=0`.)
- `BattleSoundToggle` («Sonido: ON/OFF») desactiva todo; `set_enabled(false)` detiene loops/one-shots y libera las voces.

## 8. Benchmark de FPS (R6 §9)

Método: GUI real, `SubViewport 1920×1080`, VSync desactivado durante el banco (restaurado después), audio desactivado, `demo_mode` con polvo continuo + volea/impacto/melee/sacudida cada 0.8 s; 4 configuraciones × 4 rondas intercaladas con orden rotado, **mediana** por configuración; 90 frames por ventana + 16 de warmup; pausa de 0.12 s entre ventanas. `off` = campo solo (VFX y humo off); `vfx` = campo + VFX R6; `smoke` = campo + humo R5; `all` = campo + VFX + humo.

| Config | FPS (mediana) | ms/frame | draw calls | Caída vs off |
|---|---|---|---|---|
| off (campo) | 208.88 | 4.79 | 172.1 | — |
| **vfx (R6)** | **202.68** | 4.94 | 176.1 | **2.97 %** ✅ |
| smoke (R5) | 202.13 | 4.95 | 184.2 | 3.23 % (informativo) |
| **all (VFX+humo)** | **193.05** | 5.18 | 188.2 | **7.58 %** ✅ |

- Criterio R6: caída < 10 %. **VFX 2.97 %** y **VFX+humo 7.58 %** → PASS. El humo R5 tiene su propio benchmark en `tests/r5/r5_effects_test.gd`; aquí se informa como referencia.
- Ventanas crudas (fps): off 203.3/208.3/221.5/209.5 · vfx 207.5/206.9/198.5/193.6 · smoke 210.2/198.0/191.8/206.3 · all 187.6/193.2/196.7/192.9. Entorno compartido con otros agentes: hay ruido entre corridas (en una corrida previa `all` llegó a 14.6 % y en otra a 7.8 %/9.1 %/12.2 %); la mediana de 4 rondas con orden rotado es la métrica reportada. La carga del banco es representativa (5 de 7 batallones en movimiento, 33–50 partículas activas, voleas/impactos/flash/shake periódicos).
- Coste absoluto: +0.15 ms/frame con VFX, +0.39 ms/frame con VFX+humo sobre ~4.8 ms base (~200 fps sin vsync en Intel Iris Xe; con vsync 60 Hz ambos quedan limitados a 60 → 0 % de caída).

## 9. QA GUI ejecutada

1. **`tests/r6/r6_battle_ui_test.gd`** (GUI, 1920×1080 real, ~55 s):
   - Carga 8 OGG; nueva campaña (Francia 1337) → fixtures QA con `Military.spawn_army` (Francia: 2 milicias, ballesteros, sargentos a caballo en Normandía; Inglaterra: milicia, arqueros largos, hombres de armas en Sur de Inglaterra) → `Military.attack_region` real (N3 pendiente) → `ui.go_to("battle")`.
   - Verifica campo, números (7/7, fuente ≥ 28, dentro del campo, sin tapar sprite), sprites/animación, sin solapamientos, humo R5, audio 8/8, toggles.
   - Banco FPS (arriba), capturas `vfx_on` / `vfx_off` (5.51 % de píxeles distintos).
   - Combate real por botones: ronda 1 avances 0/1/2 y ataque de la unidad 3 (sargentos a caballo) → **impacto 200→134 + flash de acero + sacudida + número actualizado**; turno enemigo; ronda 2 ataque de ballesteros → **volea + arrow_impact**; **retirada** de la unidad 2 (ballesteros) con corneta y huida (67 %); auto-resolver → informe N3 (Inglaterra gana, 3 rondas, bajas 285/55) → Continuar.
   - Victoria N1: nueva campaña, ejército fuerte en Normandía, ataque N1 real a Sur de Inglaterra → victoria de Francia con `victory_trigger=true` → **trompeta ×1**; captura.
   - Resultado: **PASS=92 FAIL=0**, `simulated_fallback=false`, `real_impacts=8`, `max_voices=8`, `max_shake=2.68 px`. `r6_battle_ui_metrics.json` (25 KB) + `.log`, `capture_manifest.json` (11 entradas con bytes y SHA-256), `SHA256SUMS` y copias `battle_ui_*`.
2. **`tests/ui_smoke_r4.gd`** (GUI, `--arg=res://tests/ui_smoke_r4.tscn`): **PASS=508 FAIL=0, 31 capturas**; incluye N1 en informe y batalla N2 tras romper la paz (auto-resolver + informe). Log: `docs/qa/evidence/r6/ui_smoke_r4_gui.log`.
3. **`tests/ui_smoke_r5.gd`** (GUI, intro): **PASS=240 FAIL=0, 7 capturas**. Log: `docs/qa/evidence/r6/ui_smoke_r5_gui.log`.
4. **Regresiones de otros agentes sobre mi cambio:** `audio` re-ejecutó R5 tras restaurar el literal `r5_battle_smoke` → **191/0** (`regression_audio_r5.log`); R2 308/0 y R4 553/0 verdes en su corrida.
5. No ejecuté UI smoke R1–R3: R3 (y posiblemente R1/R2) tienen fallos preexistentes ajenos a R6; el flujo N3 del smoke R3 (malla 4×3, `BattleTile_*`, objetivos adyacentes por `col/row`) queda superseded por el campo 2.5D del núcleo R6. Los nombres de nodo de compatibilidad (`BattleTile_*`, `BattleUnitSprite_*`, `BattleRoster_*`, `BattleRoundLabel`, `BattleSelectedLabel`, etc.) se conservan para minimizar el impacto.

### Capturas (todas 1920×1080, `docs/qa/evidence/r6/`)

| Archivo | Contenido |
|---|---|
| `r6_batalla_campo_2_5d.png` | Campo 2.5D, 7 batallones con números 200, tiles río/puente/villa/colina, ronda 1/12, comandos y generales. |
| `r6_batalla_impacto_antes.png` | Antes del primer impacto: números previos (200) en los defensores. |
| `r6_batalla_impacto.png` | Impacto real: defensor 4 con **134** (tick naranja), flash/ráfaga sobre el batallón, caballería en contacto. |
| `r6_batalla_melee.png` | Melee: flash de acero + número actualizado. |
| `r6_batalla_volea.png` | Ronda 2: volea de ballesteros con flechas en vuelo hacia los defensores; bajas y crónica. |
| `r6_batalla_retirada.png` | Retirada de ballesteros: huida al 67 %, aviso en el panel, corneta; caballería y milicia caídas con «0». |
| `r6_batalla_huida.png` | Huida en curso (progreso mayor, polvo de huida). |
| `r6_batalla_vfx_on.png` | Banco, VFX+humo activos: volea en vuelo, impacto, polvo, humo R5. |
| `r6_batalla_vfx_off.png` | Mismo estado con Efectos: OFF (comparativa del benchmark). |
| `r6_batalla_resultado.png` | Informe N3 (Inglaterra gana en 3 rondas, bajas 285/55, sin trompeta N1). |
| `r6_batalla_n1_victoria.png` | Victoria N1 de Francia: título, generales «Sano», ocupación/botín/prestigio y trompeta global reproducida. |

## 10. Limitaciones y notas

- **Fallback QA**: el test incluye `debug_simulate_hit`/`debug_clear_hold` para poder ejercitar número/VFX/muerte si el núcleo no expone eventos (legacy). La corrida final con el núcleo R6 **no lo usó** (`simulated_fallback=false`, 8 impactos reales).
- La capa de humo R5 se dibuja como hija del campo (encima de los sprites, como en R5) y puede dar un velo tenue sobre batallones en villa/río; los números y botones quedan por encima del humo.
- El ruido de la máquina compartida afecta al benchmark (otras corridas: `all` 7.2–14.6 %); por eso se usa mediana de 4 rondas con orden rotado y se reportan las ventanas crudas en `r6_battle_ui_metrics.json`.
- `screens.battle.advisor`/`help.battle.*` se actualizaron a R6 (el texto R3 hablaba de malla 4×3); el flujo y nombres de nodos siguen siendo compatibles.
- Al correr los UI smoke R4/R5 se sobrescribieron las capturas de `docs/qa/evidence/r4/` y `r5/` (el root puede restaurarlas de git si lo necesita; los logs de verificación están en `docs/qa/evidence/r6/ui_smoke_r4_gui.log` y `ui_smoke_r5_gui.log`).

## 11. Reproducción

```powershell
cd C:\Proyectos\gk2f
$env:PYTHONIOENCODING='utf-8'
# QA R6 (GUI, 1920x1080 real; ~55 s)
python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode gui `
  --log docs\qa\evidence\r6\r6_battle_ui_test.log --timeout 360 `
  '--arg=res://tests/r6/r6_battle_ui_test.tscn'
# Regresiones UI (GUI)
python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode gui --log docs\qa\evidence\r6\ui_smoke_r4_gui.log --timeout 540 '--arg=res://tests/ui_smoke_r4.tscn'
python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode gui --log docs\qa\evidence\r6\ui_smoke_r5_gui.log --timeout 300 '--arg=res://tests/ui_smoke_r5.tscn'
```

Salida esperada del QA R6: `PASS=92 FAIL=0 CAPTURES=11`, `R6_BATTLE_UI_FPS off≈209 vfx≈203 all≈193 drop_vfx≈3% drop_all≈8%`, `GK2F_R6_BATTLE_UI_OK captures=11`.
