# R5 — Evidencias de la intro cinemática (integración Godot)

**Fecha:** 2026-12-29 (America/Mexico_City). **Baseline:** `main` en `b0d5f2c` (tag `gk2f-r4-art` en `613008d`). **Sin commit ni tag.**
**Estado de aprobación:** `video_intro.approved: false` y los 12 assets de `video_intro.assets` con `approved: false` (preview del usuario pendiente; la integración es provisional).

## 1. Archivos y hashes

| Archivo | Rol | Bytes | SHA-256 |
|---|---|---|---|
| `content/tsb/art/video/intro/intro_final.mp4` | máster (H.264/AAC, 854×480, 24 fps, 23.208333 s, 557 frames) | 5 118 312 | `787087752e3c211f7ccb44bc40288dc602dfac3db97ca79e8dc259b90df9b42b` |
| `content/tsb/art/video/intro/intro_final.ogv` | derivado reproducible (Theora/Vorbis, 854×480, 24 fps, 23.208333 s, 557 frames) | 8 868 125 | `3de2c55b0983b6a343a42a5e1f0a1bfeafee5d2b22a59b109605d6673c466918` |

Transcode (ffmpeg 9.0.2-full_build):

```
ffmpeg -hide_banner -y -i intro_final.mp4 -map 0:v:0 -map 0:a:0 -c:v libtheora -q:v 7 -vf "scale=854:480" -r 24 -g 48 -c:a libvorbis -q:a 5 -ac 2 intro_final.ogv
```

Audio (`ebur128`, `intro_audio_loudness.txt`): `.ogv` −14.9 LUFS integrado / true peak −1.2 dBFS; `.mp4` −14.9 LUFS / −1.4 dBFS (misma música y fades 0.5 s / 2 s).

## 2. Desviación técnica (Godot 4.7.2)

`godot_video_capabilities_probe.log` (sonda `tests/_r5_probe.gd`, copia aislada):

```
PROBE VideoStream inheritors: ["VideoStreamTheora"]
PROBE class VideoStreamMP4: false
PROBE class VideoStreamTheora: true
PROBE class VideoStreamWebm: false
PROBE load mp4: <Object#null> class=null
ERROR: No loader found for resource: res://content/tsb/art/video/intro/intro_final.mp4 (expected type: unknown)
```

→ Godot 4.7.2 solo trae `VideoStreamTheora`; `VideoStreamMP4` no existe y `load()` del MP4 devuelve `null`. Se conserva el MP4 como máster y se reproduce el derivado `.ogv` con `VideoStreamPlayer` (`VideoStreamTheora`).

## 3. Manifest / schema

- `content/tsb/art/manifest.json` → `video_intro.assets`: 10 → **12** (`intro_final` kind `intro_final`; `intro_playable` kind `intro_playable`), ambos `approved: false`. `approval_note` actualizada (integración provisional).
- `content/tsb/schema/art_manifest.schema.json` (solo `video_intro.assets`): `maxItems` 10→12, enum `kind` += `intro_final`/`intro_playable`, patrón `path` += `intro_final\.mp4|intro_final\.ogv`.
- `intro_manifest_schema_check.log` (validador `tests/r2/schema_validator.gd`): `errors=0`, `video_intro.assets=12`, `approved=false`, `manifest.assets=154`, `transferred=264`.

## 4. UI / flujo

- `ui/screens/intro_screen.gd` (`extends BaseScreen`), registrado en `UIManager.SCREEN_PATHS["intro"]`; `UIManager.attach()` → `go_to("intro")` si `intro_enabled` (true por defecto) → al terminar/skip `go_to("main_menu")`.
- `VideoStreamPlayer` con `intro_final.ogv`, `loop=false`, `expand=true`, `volume_db=0`; señal `finished` → menú; fallback de seguridad a duración+0.4 s.
- Skip: cualquier tecla (sin eco), clic/botón de ratón o botón de mando.
- Textos desde `content/tsb/text/es.json` → `sections.intro.{act_1,act_2,act_3,hint}`; `Label` `IntroCaption` con `SystemFont(["Liberation Serif","Georgia","serif"])`, 36 px, `#C9A227`, sobre `IntroBand` negra alpha 0.4 (172 px, abajo). Hint a partir de 1.0 s arriba a la derecha.
- Ventanas (inclusivas en ambos extremos, comparadas en ms): 0.80–7.00, 8.80–14.80, 16.80–22.40.
- API de test: `get_elapsed()`, `get_active_text()`, `get_active_window()`, `get_hint_visible()`, `get_duration()`, `is_finished()`, `get_finish_reason()`, `get_finish_count()`, `get_video_player()`, `skip()`, `force_elapsed(s)`, `clear_forced_elapsed()`.
- Smokes R1–R4: `_ui.intro_enabled = false` antes de instanciar `scenes/main.tscn` (sin relajar aserciones).

## 5. Resultados

### UI smoke R5 (GUI, Windows/WASAPI, SubViewport 1920×1080)

`ui_smoke_r5.log` (`tests/ui_smoke_r5.gd` + `.tscn`): **PASS=240 FAIL=0 CAPTURES=7**, `GK2F_R5_UI_SMOKE_OK`, **0 líneas ERROR/WARNING**. Fin natural por señal `finished`: **23.16 s** (`motivo='video_finished'`). Hint real a ~1.06 s. Skip ESC / tecla A / clic izquierdo / fin natural → `main_menu`. Sin texto quemado (captura `r5_intro_sin_texto.png` entre ventanas).

Capturas (1920×1080; hashes en `ui_smoke_r5_manifest.json` / `ui_smoke_r5_SHA256SUMS`):
`r5_intro_texto1.png`, `r5_intro_texto2.png`, `r5_intro_texto3.png`, `r5_intro_sin_texto.png`, `r5_main_menu_tras_skip.png`, `r5_main_menu_tras_click.png`, `r5_main_menu_tras_fin.png`.

Repetición en copia aislada (`b0d5f2c` + solo intro): `intro_isolated_ui_smoke_r5.log` → **240/0**; UI smoke R4 con opt-out: `intro_isolated_ui_smoke_r4.log` → **508/0, 31 capturas** (`GK2F_R4_UI_SMOKE_OK`).

### Harnesses R1–R4

| Ámbito | R1 | R2 | R3 | R4 |
|---|---|---|---|---|
| **Copia aislada** (`b0d5f2c` + solo cambios de intro) `intro_isolated_r*.log` | **194/0 OK** | **308/0 OK** | **412/0 OK** | **553/0 OK** |
| Árbol compartido (`intro_harness_r*.log`) al 2026-12-29 ~22:37 UTC | 194/0 OK | 304/4 (ajeno) | 410/2 (ajeno) | 553/0 OK |

Fallos en el árbol compartido **no atribuibles a la intro** (otros agentes editando R5 en paralelo): R2-055 (SHA de datasets en `IMPORT_MANIFEST.md`), R2-229/230/234 (obra/boletín Q3), R3-140/142 (nota anual/resumen militar). Origen: cambios concurrentes en `autoload/economy_system.gd`, `autoload/diplomacy_system.gd`, `autoload/military_system.gd`, `autoload/turn_engine.gd` y `content/tsb/data/*.json`. La copia aislada (mismos archivos de intro, baseline `b0d5f2c` para el resto) da 194/308/412/553: los cambios de intro no alteran los conteos.

## 6. Archivos tocados por la integración

`ui/screens/intro_screen.gd` (nuevo), `autoload/ui_manager.gd`, `content/tsb/text/es.json`, `content/tsb/art/manifest.json` (solo `video_intro`), `content/tsb/schema/art_manifest.schema.json` (solo `video_intro.assets`), `tests/ui_smoke_r5.gd` + `.tscn` (nuevos), `tests/ui_smoke*.gd` R1–R4 (opt-out), `content/tsb/art/video/intro/intro_final.mp4` (copia del máster), `intro_final.ogv` (derivado), `intro_final.ogv.uid` (sidecar de Godot), `docs/qa/evidence/r5/**`, `docs/qa/evidence/art_intro/art_audit_intro.md` (§11). Sin commit ni tag; sin tocar TSB.

## Aprobación del usuario (2026-12-29 17:26 America/Mexico_City)

- Texto literal: «Apruebo el video del intro.»
- `video_intro.approved = true` y 12/12 assets de `video_intro.assets` con `approved:true` y `approval_note` (incluye `intro_final.mp4` y `intro_final.ogv`).
- Música provisional aceptada (Cantiga nº100, dominio público); sustituible por re-mux CC0. Derivado `.ogv` se mantiene por limitación MP4 de Godot 4.7.2.
