# R7 §1 — Música de fondo: informe de implementación y QA

| Campo | Valor |
|---|---|
| **Fase** | R7 §1 — Música de fondo (GDD `docs/gdd/prompt_DSH_GK2F_R7_mejoras_v1.md`) |
| **Fecha** | 2026-12-29/30 (America/Mexico_City) |
| **Repo** | `C:\Proyectos\gk2f` (baseline `main` = `e467e68`, tag `gk2f-r6`) |
| **Estado** | Implementado y verificado; sin commit ni tag (instrucción explícita) |
| **Ámbito** | Solo música de fondo, control de volumen, manifest/schema (bloque nuevo `music`), tests y evidencias. Sin tocar `ui_manager.gd`, `map_screen.gd`, `save_manager.gd`, `game_state.gd`, `es.json`, `tests/run_r7_tests.gd`, etc. |
| **Coste** | 0 USD — reutilización de las 6 pistas CC0 de TSB, sin generación ni descargas |

## 1. Resultado ejecutivo

| Comprobación | Resultado | Evidencia |
|---|---|---|
| 6 pistas copiadas literalmente de TSB (SHA-256 y bytes idénticos) | **6/6 OK** | `music_headless_test.log` (325/0) |
| Manifest `music` + schema `properties.music` | **OK** | `content/tsb/art/manifest.json`, `content/tsb/schema/art_manifest.schema.json` |
| Autoload `Music` (`autoload/music_manager.gd`) con 1 `AudioStreamPlayer` | **OK** | `project.godot`, `r7_music_test.gd` |
| Mapeo pantalla→pista; las 6 pistas usadas (menú, mapa/gestión, batalla N2, batalla N3, fin de año, fanfarria) | **OK** | `music_headless_test.gd`, `r7_music_metrics.json` |
| `play_for` cambia pista sin solapamientos (1 player) | **OK** | 325/0 headless; 70/0 GUI |
| Loop real (`AudioStreamOggVorbis.loop = true`) en las 6 | **OK** | `r7_music_test.gd`, `.import` con `loop=true` |
| Control «Volumen música» (HSlider 0..100) en `main_menu.gd` + persistencia `user://settings.cfg` | **OK** | `music_menu_volumen.png`, `r7_music_metrics.json` |
| Volumen 0 silencia (sin detener el stream); dB responde al slider | **OK** | 325/0 + 70/0 |
| Reproducción headless con driver **Dummy** sin errores de script | **OK** | `music_headless_test.log` |
| Harness headless R2 / R4 / R5 | **308/0 · 553/0 · 191/0** | `music_regression_r2_harness.log`, `music_regression_r4_harness.log`, `music_regression_r5_harness.log` |
| UI smoke R5 (GUI) | **240/0 PASS** | `music_regression_ui_smoke_r5.log` |
| UI smoke R4 (GUI) | **501 PASS / 7 FAIL** — los 7 fallos son ajenos a música (ver §7) | `music_regression_ui_smoke_r4.log` |

## 2. Archivos tocados

**Producción (nuevos)**
- `content/tsb/art/audio/music/menu_consort.ogg` (+ `.import`)
- `content/tsb/art/audio/music/map_estampie.ogg` (+ `.import`)
- `content/tsb/art/audio/music/battle_n2_march.ogg` (+ `.import`)
- `content/tsb/art/audio/music/battle_n3_combat.ogg` (+ `.import`)
- `content/tsb/art/audio/music/year_end.ogg` (+ `.import`)
- `content/tsb/art/audio/music/end_fanfare.ogg` (+ `.import`)
- `autoload/music_manager.gd` (+ `autoload/music_manager.gd.uid` generado por Godot)

**Producción (modificados, solo mi parte)**
- `content/tsb/art/manifest.json` — añadido **solo** el bloque `music` (las claves previas `assets`, `video_intro`, `battle_audio`, `transferred`, etc. quedan intactas; verificado por comparación JSON antes/después).
- `content/tsb/schema/art_manifest.schema.json` — añadida **solo** la propiedad `music` (esquema estricto del bloque y de sus 6 assets).
- `project.godot` — añadida la línea `Music="*res://autoload/music_manager.gd"` en `[autoload]` (único cambio).
- `ui/screens/main_menu.gd` — añadido el control «Volumen música» (HSlider + etiqueta + valor; constantes internas; sin tocar `es.json`).

**Tests (nuevos)**
- `tests/r7/r7_music_test.gd` — harness headless (SceneTree).
- `tests/r7/r7_music_ui_smoke.gd` + `tests/r7/r7_music_ui_smoke.tscn` — UI smoke GUI con SubViewport 1920×1080.

**Evidencias (nuevas, en `docs/qa/evidence/r7/`)**
- `music_report.md` (este informe), `music_headless_test.log`, `music_ui_smoke.log`, `r7_music_metrics.json`, `music_menu_volumen.png`, `music_cronica.png`, `music_mapa_fanfarria.png`, `music_regression_r2_harness.log`, `music_regression_r4_harness.log`, `music_regression_r5_harness.log`, `music_regression_ui_smoke_r4.log`, `music_regression_ui_smoke_r5.log`, `music_SHA256SUMS.txt`.

## 3. Origen, licencia, hashes y aprobación

### 3.1 Fuente (TSB, solo lectura)
- Directorio origen: `C:\Proyectos\TSB\sovereigns-blood\assets\audio\music\` (copiado con `Copy-Item`; **ninguna escritura en TSB**).
- Manifest de TSB (schema 2): `sovereigns-blood/assets/audio/music/manifest.json`, SHA-256 `6f14d06f667e3c5a0e9551054da2018322fb1c95c3bec07f4e3efe733ff6c4cf` (coincide con el prefijo `6F14D06F667E3C5A` publicado en el QA de TSB).
- Licencias/procedencia TSB: `sovereigns-blood/docs/audio_licenses.md`, SHA-256 `6b79b1782a2580df60cf50516429ecec862bf9421cd68bc577c8d622606f9f07` (`6B79B1782A2580DF` en el QA TSB). Declara: 6/6 pistas **originales de TSB (CC0)**, compuestas y sintetizadas por TSB (`tools/generate_audio_tracks.py`), sin transcripciones, grabaciones ni samples de terceros; las formas históricas citadas (cantiga, estampie, saltarello, ductia, fanfarria) son solo referencia estilística de dominio público, no fuente melódica.
- QA TSB Fase 3.3: `sovereigns-blood/docs/qa/fase3_mvp_report.md` (C11 «auditoría de música y licencias»: 6/6 pistas PASS; veredicto **QA MVP-1337 (Fase 3.3): APROBADO**, 11/11), SHA-256 `399e331f1baaa46434607ece3e52f0fd6f52a23e8eb35a210440588dd8859a7e`.
- El GDD R7 §1 dice: «las 6 pistas originales CC0 existentes (fase-3.3), pendientes solo de cableado».

### 3.2 Copia literal (sin recomprimir)
Cada OGG de GK2F tiene **SHA-256 y bytes idénticos** al de TSB y al declarado en el manifest de TSB. `music.battle_audio`/`asset` no se tocó; no se ejecutó ffmpeg ni ningún recode. Los `.import` los generó Godot 4.7.2 (`importer="oggvorbisstr"`, `loop=true`).

| id | archivo | dur. (s) | bytes | SHA-256 (idéntico en TSB y GK2F) | LUFS-I medida | TP (dBFS) | loop TSB → GK2F |
|---|---|---:|---:|---|---:|---:|---|
| `menu_consort` | `menu_consort.ogg` | 80.000 | 744 564 | `d2e4870a4f922b5b440462bad0f51b10d1f96b39ea7c2c523ecde1bb82d8e493` | −17.6 | −6.0 | sí → sí |
| `map_estampie` | `map_estampie.ogg` | 72.000 | 620 796 | `1e34a2c4acc60295ae754e90ca716791c8261d0102e216169e40c40804777148` | −18.6 | −6.0 | sí → sí |
| `battle_n2_march` | `battle_n2_march.ogg` | 64.286 | 715 905 | `9fee71bb7e26151da20ac8fb910b62fdb74f344af838f89d759bd83044b9e7cb` | −18.1 | −5.9 | sí → sí |
| `battle_n3_combat` | `battle_n3_combat.ogg` | 65.455 | 763 060 | `f694b834590804c24c27acdeb1335547785dc4ab641a60a966557cc9abc32b42` | −18.7 | −6.0 | sí → sí |
| `year_end` | `year_end.ogg` | 43.636 | 377 047 | `6610faa53fe767009d89fe9a894d13ba15d27784fb6372cf383fc52b3a6e0945` | −18.1 | −6.0 | **no** → sí |
| `end_fanfare` | `end_fanfare.ogg` | 36.000 | 382 227 | `f40d98d93e162ec1dd77be653485136d85f1a0264095fc6b23a782ea739e7986` | −17.8 | −5.9 | **no** → sí |

Formato verificado con ffprobe y `AudioStreamOggVorbis`: OGG Vorbis, 44 100 Hz, mono, 36–80 s (todas ≥ 20 s). LUFS/TP medidos con `ffmpeg ebur128=peak=true` sobre el OGG final (solo lectura, sin modificar). `year_end` y `end_fanfare` eran one-shot en TSB (`loop:false`); en GK2F se reproducen en loop para cumplir «música de fondo continua en loop» del GDD R7 §1. Se conserva `source_loop:false` en el manifest para trazabilidad.

### 3.3 Aprobación (`approved:false`, sin inventar)
- `manifest.music.approved = false` y `approved:false` en cada uno de los 6 assets, con `approval_note` común: **pendiente de preview/confirmación del usuario en GK2F**.
- Motivo: el manifest de TSB (schema 2) **no** tiene campo `approved` por pista; el QA de TSB Fase 3.3 está **APROBADO** y `audio_licenses.md` verifica la licencia CC0 y la autoría original, y el GDD R7 afirma que el usuario ya las seleccionó para TSB. Pero en GK2F **no consta una aprobación explícita del usuario** para este bloque (a diferencia, p. ej., de `video_intro`, con nota de aprobación del 2026-12-29 17:26). Aplicando «no inventes aprobación» y la regla de arte `approved:false` hasta aprobación explícita, se deja `false` citando toda la evidencia TSB. Si el responsable considera que la selección/QA previos de TSB equivalen a aprobación, basta cambiar `music.approved` y los 6 `approved` a `true` (la nota ya cita la evidencia).

### 3.4 Bloque `music` del manifest (resumen)
`music` incluye: `campaign_id`, `title`, `approved:false`, `approval_note`, `created_utc`, `tool`, `source_root` (`C:\Proyectos\TSB`), `source_dir`, `source_manifest_path/sha256`, `license_doc_path/sha256`, `qa_report_path/sha256`, `license:"CC0"`, `cost_usd:0.0`, `assets_dir:"audio/music/"` y `assets[6]`. Cada asset: `id`, `track`, `title`, `kind:"music_bgm"`, `context`, `path:"audio/music/<archivo>"`, `sha256`, `bytes`, `duration_s`, `sample_rate:44100`, `channels:1`, `codec:"vorbis"`, `loop:true`, `source_loop`, `source_path`, `source_sha256`, `license:"CC0"`, `source_license:"Original TSB (CC0)"`, `author:"TSB original (KIMI)"`, `composition`, `approved:false`, `approval_note`, `transfer:"copia literal desde TSB, sin recomprimir ni retocar"`. El schema (`properties.music`, `additionalProperties:false`) exige estos campos y valida `kind`, `loop`, `sample_rate`, `license`, `author` y los `sha256` con patrón hexadecimal de 64. Validación estructural propia con Python: **0 errores**. `git diff --stat`: `manifest.json` +171 líneas, `art_manifest.schema.json` +210 líneas (solo adiciones).

## 4. MusicManager (autoload `Music`)

`autoload/music_manager.gd` (~16 KB), registrado en `project.godot` como `Music="*res://autoload/music_manager.gd"`.

- **Un único reproductor** `BgmPlayer` (`AudioStreamPlayer`, bus `Master`); `get_player_count()` siempre 1. No hay dos streams sonando a la vez.
- **Transición con fundido**: 0.18 s de salida + 0.22 s de entrada = **0.40 s** (dentro de 0.3–0.5 s). La pista vieja se funde a −80 dB, se cambia el stream en el mismo player y entra la nueva; no hay corte abrupto ni solapamiento de dos pistas. Primer arranque: solo fundido de entrada (0.22 s). `stop()` es inmediato (API explícita).
- **Seguimiento automático** (sin editar `ui_manager.gd`): `_process` sondea cada **0.2 s** `/root/UI.get_current_screen_id()` y el estado de `/root/Military` (`has_active_battle()`, `get_battle()`, `get_last_battle()`), y llama a la transición si cambia el contexto. `intro` → silencio (el video de intro lleva su propia pista; no se solapa).
- **Batalla**: si hay batalla activa (N3 táctica en `State.military.battle`) o `get_battle().type == "N3"` → `battle_n3_combat`; N2/N1 o informe de batalla sin batalla activa (`screen_id == "battle"` + `last_battle.battle_type`) → `battle_n2_march`; si hay batalla activa manda aunque la pantalla sea `map`. `resolve_track(screen_id, battle_type, battle_active)` es función pura testeable.
- **Loop**: fuerza `AudioStreamOggVorbis.loop = true` al cargar (además de `loop=true` en los `.import`).
- **Persistencia**: `user://settings.cfg`, sección `[audio]`, claves `music_volume` (0..100, por defecto **70**) y `music_enabled` (por defecto `true`). Se conservan otras secciones/claves del archivo (carga previa + set + save). No toca `save_manager.gd` ni los saves de partida.

### 4.1 Mapeo pantalla → pista (`TRACK_FOR_SCREEN` / `resolve_track`)

| Contexto / pantallas | Pista | Notas |
|---|---|---|
| `main_menu`, `new_game`, `save_load` (desde menú) | `menu_consort` | `save_load` abierto desde el HUD en partida **conserva** la pista actual (es una superposición; se comprueba `UI.in_game`) |
| `intro` | — (silencio) | el video `intro_final.ogv` trae su propia pista; Music solo se funde a silencio |
| `map` | `map_estampie` | mapa del reino |
| `council`, `market`, `crafts`, `expedition`, `build`, `family`, `diplomacy`, `governors`, `armies`, `recruit`, `attack`, `army_move`, `confirm`, `population` (alias preventivo; no existe aún en `SCREEN_PATHS`), `army` (alias) | `map_estampie` | se eligió continuidad musical con el mapa para la gestión in-game |
| `battle` | `battle_n2_march` / `battle_n3_combat` | según tipo/estado: N3 activa → `battle_n3_combat`; N2/N1/informe → `battle_n2_march` |
| `bulletin`, `chronicle`, `year_end` | `year_end` | boletín, crónica y cierre de año |
| `campaign_end`, `end_fanfare` | `end_fanfare` | **no existe aún pantalla de fin de campaña**: se invoca `play_for("campaign_end", true)` (hold) y se verificó que suena; al navegar a otra pantalla vuelve el seguimiento |

Todas las pistas (6/6) aparecen en algún mapeo o resolución: `menu_consort` (main_menu), `map_estampie` (map/gestión), `battle_n2_march` (battle N2/N1), `battle_n3_combat` (battle N3 activa), `year_end` (bulletin/chronicle), `end_fanfare` (campaign_end).

### 4.2 Volumen
- Fórmula: `volume_db = linear_to_db(vol/100) + BASE_TRIM_DB`, con `BASE_TRIM_DB = -5.0 dB`; `vol = 0` → `-80 dB` (ganancia lineal ≈ 0, **stream activo**, no `stop`).
- Valores verificados: 100 % = **−5.0 dB**, 70 % = **−8.10 dB** (por defecto: cumple «−8 dB o 70 %»), 50 % = −11.02 dB, 35 % = −14.11 dB, 0 % = silencio.
- `set_volume_db(db)` fija la ganancia efectiva (rango −80..+6 dB) y deriva el 0..100 equivalente; `get_volume_db()` devuelve la ganancia efectiva.
- Los OGG son copias literales: **no se re-normalizan**. Su loudness integrada medida es **−17.6 … −18.7 LUFS** (pico ≈ −6 dBFS; RMS del manifest TSB −16.9 … −18.2 dBFS), no −14 LUFS. El trim base de −5 dB deja el nivel por defecto (70 %) en ≈ −25.7 … −26.8 LUFS efectivos, como lecho de fondo por debajo de los SFX R6 (−14 LUFS). Si se quiere música más presente, basta subir `BASE_TRIM_DB` (p. ej. a 0 dB: 100 % = 0 dB, 70 % = −3.1 dB); no se cambió para respetar literalmente el contrato de copia y el ejemplo «−8 dB o 70 %».

### 4.3 API pública
`play_for(screen_id, hold=false) -> String` · `set_volume_0_100(v)` · `set_volume_db(db)` · `get_volume_0_100()` · `get_volume_db()` · `get_current_track()` (pista seleccionada; refleja el destino al instante) · `get_audible_track()` (stream realmente cargado; útil durante el fundido) · `is_playing()` · `stop()` · `set_enabled(bool)` · `is_enabled()` · `resolve_track(screen_id, battle_type="", battle_active=false)` · `get_mapping()` · `get_track_for(screen_id)` · `get_track_ids()` · `get_track_info(track_id)` · `get_player()` · `get_player_count()` · `get_status()`.
`play_for` con música desactivada no arranca nada y devuelve `""`.

## 5. Control de volumen en el menú (`ui/screens/main_menu.gd`)
- Fila centrada bajo los botones: etiqueta `MusicVolumeLabel` con el texto **«Volumen música»** (constante interna `MUSIC_VOLUME_LABEL`, sin `es.json`), `HSlider` `MusicVolumeSlider` (0..100, paso 1, ancho 260 px, `tooltip_text` = «Volumen música») y etiqueta de valor `MusicVolumeValue` («70 %», formato `%d %%`).
- Al cambiar el slider: `Music.set_volume_0_100(value)` (persiste en `user://settings.cfg`) y actualiza la etiqueta de valor. Al construir la pantalla, el slider toma `Music.get_volume_0_100()` (fallback 70 si el autoload no existiera).
- Captura: `docs/qa/evidence/r7/music_menu_volumen.png` (1920×1080, slider al 85 %, etiqueta «85 %»). Otras capturas del smoke: `music_cronica.png` (chronicle con `year_end`), `music_mapa_fanfarria.png` (mapa con `end_fanfare` vía `play_for("campaign_end", true)`).

## 6. Pruebas ejecutadas

### 6.1 Harness headless `tests/r7/r7_music_test.gd` — **325 PASS / 0 FAIL**
Comando: `python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode headless --log docs\qa\evidence\r7\music_headless_test.log --timeout 240 --arg=--script --arg=res://tests/r7/r7_music_test.gd`
Cubre: existencia y conteo de los 6 OGG; SHA-256/bytes contra TSB (solo lectura) y contra el manifest de TSB; bloque `music` y schema (`kind`, `loop`, `sample_rate`, `license`, `author`, `required`, `additionalProperties`); ffprobe (Vorbis, 44 100 Hz, mono, duración ±0.08 s, ≥ 20 s); carga Godot `AudioStreamOggVorbis`, `loop=true`, `get_length()`; autoload `Music` y API; mapeo de todas las pantallas y alias; batalla N2/N1/N3/activa; las 6 pistas usadas; driver **Dummy**; `play_for(main_menu)` y `play_for(map)` con fundido 0.4 s; muestreo de 12 frames durante la transición con máximo **1** player en `playing`; `stream.loop`; longitudes 80 s/72 s; secuencia `bulletin→year_end`, `chronicle→year_end`, `battle→battle_n2_march`, `campaign_end→end_fanfare`, `main_menu→menu_consort`, `map→map_estampie`; volumen 100/70/50/0 monótono, silencio real a 0 con stream activo; `set_volume_db(-12)`; persistencia en `user://settings.cfg` leída por un `ConfigFile` nuevo; `stop()`; `set_enabled(false/true)`; restauración de los settings previos del usuario.
Nota: al salir, Godot imprime `WARNING: 4 ObjectDB instances were leaked at exit` / `ERROR: 2 resources still in use at exit`; es el **mismo aviso de salida que el harness de audio R6** (`docs/qa/evidence/r6/audio_test.log`), con `EXIT=0`, y no afecta a la reproducción ni a las aserciones. La prueba deja `EXIT=0` y `R7_MUSIC_HARNESS_OK`.

### 6.2 UI smoke GUI `tests/r7/r7_music_ui_smoke.tscn` — **70 PASS / 0 FAIL**
Comando: `python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode gui --log docs\qa\evidence\r7\music_ui_smoke.log --timeout 420 --arg=res://tests/r7/r7_music_ui_smoke.tscn`
Escena real `scenes/main.tscn` en SubViewport 1920×1080, autoloads reales, `UI.intro_enabled=false` (arranque directo al menú, igual que R4/R5). Driver real en GUI: **WASAPI**, mix rate 48 000 Hz, bus Master a 0 dB sin mute.
Comprueba: `main_menu` → `menu_consort`; slider visible, etiqueta «Volumen música», valor 70 %; movimientos 35/0/85/70 con etiqueta y dB del player (a 0: `player.volume_db ≤ −60`, ganancia lineal < 0.001, stream sigue activo, Master sin mute); `NewGameButton`→`new_game` (sigue `menu_consort`); `StartGameButton`→`map` (`map_estampie`); `HudCouncilButton`→`council` y `go_to` a family, diplomacy, armies, governors, market, crafts, expedition, build, recruit (todos `map_estampie`, 1 player, loop, longitud correcta); `chronicle` y `bulletin` (`year_end`); vuelta a `map`; `play_for("campaign_end", true)` (`end_fanfare`); batalla activa simulada en `State.military.battle` N3 → `battle_n3_combat` y N2 → `battle_n2_march` (restaurada después); `set_enabled(false)` detiene y `set_enabled(true)` reanuda automáticamente `map_estampie`; restauración de settings (vuelven a 70/true). Métricas: **70 checks, 22 pasos, 4 pasos de volumen, 3 capturas** en `docs/qa/evidence/r7/r7_music_metrics.json`; registro en `music_ui_smoke.log` (`R7_MUSIC_UI_SMOKE_OK`).

### 6.3 Regresiones (logs en `docs/qa/evidence/r7/music_regression_*.log`)

| Suite | Comando (wrapper `run_godot.py`) | Resultado |
|---|---|---|
| R2 harness headless | `--mode headless --arg=--script --arg=res://tests/run_r2_tests.gd` | **308/0 PASS** (`R2_HARNESS_OK`) |
| R4 harness headless | `--mode headless --arg=--script --arg=res://tests/run_r4_tests.gd` | **553/0 PASS** (`R4_HARNESS_OK`) |
| R5 harness headless | `--mode headless --arg=--script --arg=res://tests/run_r5_tests.gd` | **191/0 PASS** (`R5_HARNESS_OK`) |
| R5 UI smoke GUI | `--mode gui --arg=res://tests/ui_smoke_r5.tscn` | **240/0 PASS** (`GK2F_R5_UI_SMOKE_OK`, 7 capturas) |
| R4 UI smoke GUI | `--mode gui --arg=res://tests/ui_smoke_r4.tscn` | **501 PASS / 7 FAIL** (`GK2F_R4_UI_SMOKE_FAILED`) — ver §7 |

R2/R4/R5 harness se re-ejecutaron tras los cambios concurrentes de otros agentes R7 y pasan con los conteos de referencia (308/553/191). El UI smoke R4 se ejecutó dos veces: la primera falló por un error de compilación en `ui/r7_advisor.gd` (static `Engine.get_tree()`) del agente de consejero, ya corregido por él; la segunda ya sin errores de script, pero con los 7 FAIL listados abajo.

## 7. Límites, decisiones y fallos ajenos

1. **UI smoke R4: 501/7, no 508/0.** Los 7 fallos están en valores de juego ajenos a música y reproducibles sin que intervenga `Music`:
   - `matrimonio: previsión de rechazo 19/50`, `matrimonio: previsión de aceptación 66/50 con Escocia`, `alianza: previsión 82/55 con Escocia`, `fixture vasallaje: evaluate_vassalage 85/55 aceptable`, `vasallaje: previsión 85/55 con Castilla` → cambios concurrentes R7 §2/§3 (consejero/diplomacia) en previsiones de diplomacia/familia.
   - `preparación: army_1 formado en Normandía con 2 unidades` → R7 §5 introduce el ejército inicial `army_home_france`; la prueba R4 espera el ejército `army_1`.
   - `boletín: tesoro 7624 tras el cierre de Q1 (actual=7608)` → diferencia exacta de **16 oro** = mantenimiento del ejército inicial R7 §5 (10 + 2×3), ya reflejada por el agente de ejércitos en `tests/run_r2_tests.gd` (mantenimiento 134→150) pero no en `tests/ui_smoke_r4.gd`.
   No toqué `tests/ui_smoke_r4.gd` (fuera de mi ámbito). El autoload `Music` no modifica estado, oro, RNG ni datos; las métricas de esos fallos no pasan por ninguna API de música. Queda pendiente que el dueño de R4/R7 §5 actualice las expectativas (o lo haga el lead). R5 UI 240/0 y los tres harness headless sí están en verde.
2. **No hay pantalla de fin de campaña** en GK2F: `end_fanfare` no se dispara por flujo de victoria/derrota de campaña; se expone `play_for("campaign_end", true)` (probado en headless y en UI) y el mapeo `campaign_end`/`end_fanfare` → `end_fanfare`. La trompeta de victoria de batalla R6 sigue siendo el SFX de victoria de batalla y no se sustituye.
3. **Intro**: no se sustituye ni re-muxea la música del video `intro_final.ogv` (Cantiga provisional); en `intro` Music se mantiene en silencio para no solapar. La música arranca en `main_menu` tras la intro/skip.
4. **`year_end` y `end_fanfare` en loop**: en TSB eran one-shot; aquí se loopan como música de fondo continua por requisito del GDD R7 §1. `source_loop` documenta el valor original.
5. **Aprobación**: `approved:false` conservador (ver §3.3). Sin coste de generación (0 USD) y sin escrituras en TSB.
6. **Batalla en UI smoke**: la detección automática N3/N2 se verificó inyectando un `battle` simulado en `State.military.battle` y restaurándolo; no se libró una batalla táctica real en el smoke (el núcleo R6/R7 cubre la batalla real). En headless se prueba `resolve_track` y `play_for("battle")` (fallback N2) y las longitudes/loop de las 6 pistas.
7. **Volumen**: los assets no están a −14 LUFS (son −17.6…−18.7 LUFS); no se recomprimen para no romper la copia literal ni exigir re-encode. El control de volumen es de la música (ganancia del `BgmPlayer`); el SFX/video conservan sus niveles. Bus único `Master` (sin bus `Music` adicional).
8. **Aviso de salida de Godot** en el harness headless (4 ObjectDB/2 resources): idéntico al del harness de audio R6, `EXIT=0`; no es un error de script ni de reproducción.
9. **Concurrencia**: durante la sesión otros agentes R7 modificaron `economy_system.gd`, `military_system.gd`, `game_state.gd`, `save_manager.gd`, `ui_manager.gd`, `ui/r7_advisor*.gd`, datos y tests; el manifest de arte y el schema recibieron solo mi bloque `music` (sin tocar los demás). R4 UI smoke queda pendiente de actualización por esos cambios (punto 1).

## 8. Cómo reproducir

```powershell
$env:PYTHONIOENCODING='utf-8'
cd C:\Proyectos\gk2f
# Harness headless de música
python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode headless `
  --log docs\qa\evidence\r7\music_headless_test.log --timeout 240 `
  --arg=--script --arg=res://tests/r7/r7_music_test.gd
# UI smoke GUI de música (captura + métricas)
python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode gui `
  --log docs\qa\evidence\r7\music_ui_smoke.log --timeout 420 `
  --arg=res://tests/r7/r7_music_ui_smoke.tscn
# Regresiones
python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode headless --log docs\qa\evidence\r7\music_regression_r2_harness.log --timeout 480 --arg=--script --arg=res://tests/run_r2_tests.gd
python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode headless --log docs\qa\evidence\r7\music_regression_r4_harness.log --timeout 480 --arg=--script --arg=res://tests/run_r4_tests.gd
python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode headless --log docs\qa\evidence\r7\music_regression_r5_harness.log --timeout 600 --arg=--script --arg=res://tests/run_r5_tests.gd
python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode gui --log docs\qa\evidence\r7\music_regression_ui_smoke_r4.log --timeout 540 --arg=res://tests/ui_smoke_r4.tscn
python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode gui --log docs\qa\evidence\r7\music_regression_ui_smoke_r5.log --timeout 540 --arg=res://tests/ui_smoke_r5.tscn
```

Hashes de las evidencias y de los archivos de música: `docs/qa/evidence/r7/music_SHA256SUMS.txt`.

*Fin del informe R7 §1 — música de fondo.*
