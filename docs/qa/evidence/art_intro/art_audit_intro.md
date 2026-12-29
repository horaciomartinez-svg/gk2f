# Auditoría de arte — Intro cinemática «Las Dos Coronas» (videos)

**Fecha:** 2026-12-29 (America/Mexico_City). **Base:** commit `613008de80d066d45ed08618842a9d69e2ddcf2b` (`main`, tras el encargo de retratos de corte). **Encargo:** `docs/gdd/prompt_DSH_GK2F_intro_cinematica_v1.md` (v1.4).
**Estado:** **GENERADO Y VERIFICADO — PENDIENTE DE PREVIEW/APROBACIÓN DEL USUARIO.** `video_intro.approved: false`. No se hizo commit ni tag de este encargo; no se tocó código del juego, UI ni TSB; no se implementó la integración Godot (§8 es referencia).

> **Actualización R5 (2026-12-29):** la intro ya está integrada en Godot con un derivado `intro_final.ogv` (Theora/Vorbis) porque Godot 4.7.2 solo reproduce `VideoStreamTheora`; los textos de acto se superponen desde `es.json` (`intro.*`), con skip, hint y flujo intro → menú principal. `video_intro.approved` **sigue en `false`** (preview del usuario aún pendiente): la integración es provisional y no implica aprobación. Detalle completo en **§11**.

## 1. Decisión y alcance

- **Objetivo:** intro de la Guerra de los Cien Años en **3 videos de 8 s** (actos «Las Dos Coronas», «Acero y Ceniza», «El Llamado del Destino») + secuencia completa con fundidos. Pipeline: keyframes (imagen) → animación (video imagen-a-video) → post-producción ffmpeg.
- **Campaña:** `dos_coronas_1337` (1337–1399; `player_factions: ["france"]` según `content/tsb/data/campaigns.json`). Por eso el acto 3 usa el **retrato/escudo de Francia** (`philippe_vi_de_valois.png`), no el retrato inglés; el retrato inglés (`edward_iii_plantagenet.png`) se adjunta como ancla de estilo en los 3 actos (regla de oro §2). El prompt alternativo de Juana de Arco (1453) **no aplica**: la campaña termina en 1399.
- **Mapeo de rutas:** el prompt nombra rutas conceptuales `assets/...`; en el repo real los assets viven en `content/tsb/art/...`, así que las referencias y entregables se guardaron ahí (manifest con rutas relativas a `content/tsb/art/`, p. ej. `video/intro/...`). No existe carpeta separada `heraldry/`; la heráldica (tres leopardos / flor de lis) está incorporada en los retratos TSB 256×256, que se usaron como referencia. Los retratos de corte del pool R4 (fondo opcional del acto 3) no se adjuntaron para no competir con el soberano focal.
- **Parámetros de salida:** 16:9, 8 s por acto, **854×480** final (Lanczos/scale desde keyframe 16:9 1K y video 720p), 24 fps, H.264 yuv420p, `+faststart`, **sin audio**, sin texto/subtítulos/marcas de agua. Títulos de acto y música CC0 van fuera del video (Godot, §8, no implementado aquí). La secuencia completa mide 23.208 s con fades de 0.4 s.
- **Originalidad:** pintura/animación originales; sin referencias a Koei/GK2, franquicias, artistas vivos ni obras protegidas. Prompts sin términos prohibidos (`koei`, `genghis`, `gk2`, `khan`, `firaxis`, `sid meier`).

## 2. Diagnóstico previo obligatorio (§4.0)

- **Selector de modelos DSH:** no se usó (solo lista chat/completions; no muestra modelos de video).
- **Catálogo dedicado:** `GET https://openrouter.ai/api/v1/videos/models` con la clave del entorno → **34 modelos** (copia en `C:\Proyectos\gk2f_r4_evidence\videos_models.json`). `GET /api/v1/key`: label enmascarado, `limit: 20`, `limit_remaining: 17.581894`, `usage: 2.418106`, `is_free_tier: false`.
- **Resultado frente a los 4 candidatos del prompt:**
  - `bytedance/seedance-1-5-pro` — **ausente** del catálogo actual (tampoco existe ningún `seedance-1-*`).
  - `x-ai/grok-imagine-video-1.5-lite` — presente (480p/1–15 s/`first_frame`, $0.02/s + $0.01/imagen), pero `generate_audio: true` y el prompt dice **«genera audio — no usarlo»** → descartado.
  - `google/veo-3.1-lite` — **presente** (`supported_durations: [8,4,6]`, `supported_resolutions: ["720p","1080p"]`, `supported_frame_images: ["first_frame","last_frame"]`, `pricing_skus`: `duration_seconds_without_audio_720p: 0.03`, `duration_seconds_with_audio_720p: 0.05`, $0.03/s sin audio = **$0.24/8 s**). **Elegido**: primer candidato viable en el orden del prompt, dentro del tope de $0.05/s. Nota de desviación: el filtro «480p» choca con la propia tabla del prompt (veo figura como 720p) y con §1 («720p o 1080p»); se generó a 720p (1280×720) y se normalizó a 854×480 como exige §8.1. No se usó ningún modelo >$0.05/s ni se gastó fuera de la lista de candidatos.
  - `minimax/hailuo-3` — **ausente** del catálogo actual.
- **Endpoint:** `POST https://openrouter.ai/api/v1/videos` (no `/chat/completions` ni `/videos/generations`). Respuesta 202 con `id`, `polling_url`, `status: pending`; polling cada 30 s; descarga desde `unsigned_urls[0]` con cabecera de autorización; `usage.cost` por job = **0.24 USD**.
- **Clave OpenRouter:** leída del fichero local de claves de OMG (no estaba en `$env:OPENROUTER_API_KEY`); nunca se imprimió ni se versionó. Solo peticiones de solo lectura a `/key`, `/credits` y `/videos/models` para diagnóstico.

## 3. Paso 1 — Keyframes (`google/gemini-3.1-flash-image`)

- Modelo `openrouter/google/gemini-3.1-flash-image` vía **MCP `ohmygame` `gen_image`** (plugin OMG `openrouter 0.1.3`; el mismo que el prompt pide para keyframes y que OMG expone para imagen), `aspectRatio: "16:9"`, `resolution: "1K"`, 3 imágenes. Salida real: JPG **1376×768**; post-proceso a **854×480** PNG con Lanczos (Pillow 11.3.0), guardadas en `content/tsb/art/video/intro/keyframes/intro_0{1,2,3}_keyframe.png`.
- **Prompt:** bloque de estilo §3 **verbatim** + escena del acto (traducida al inglés, con todos los elementos de §3) + frase final **`Static cinematic keyframe, no motion blur.`** Prompts completos en `docs/qa/evidence/art_intro/prompts.json` y en `manifest.video_intro.assets[].prompt`.
- **Referencias adjuntas:**
  - **Acto 1:** `portraits/edward_iii_plantagenet.png` (rey inglés, corona, tres leopardos) + `portraits/philippe_vi_de_valois.png` (escudo flor de lis). Composición: sala de consejo a la luz de velas, rey inglés desenvainando la espada ante el mapa de Francia con estandartes flor de lis, silueta de la corte francesa al fondo y dos coronas enfrentadas.
  - **Acto 2:** retrato inglés (ancla de estilo) + `longbowman_march_1/2/3.png` (arquero verde/marrón) + `men_at_arms_march_1.png` (caballero con armadura y flor de lis) + `tile_rio.png`, `tile_puente.png`, `tile_puente_villa.png`, `tile_villa.png` (N3 río/puente/villa). Composición: campo al amanecer, volea de arqueros, flechas arqueadas, caballería francesa azul con flor de lis cargando, humo de cañón, cuervos, oscurecimiento gris con ceniza.
  - **Acto 3:** retrato inglés (ancla) + `portraits/philippe_vi_de_valois.png` (facción del jugador, Francia). Composición: campo quemado al anochecer, soberano joven con estandarte de guerra y escudo flor de lis, soldados arrodillados, hogueras encendiéndose, cuervos.
- **Revisión:** los 3 keyframes se revisaron visualmente; heráldica correcta (tres leopardos ingleses / flor de lis francesa), sin texto ni marcas de agua, paleta coherente.

## 4. Paso 2 — Video (`google/veo-3.1-lite`)

- **Modelo:** `google/veo-3.1-lite`. **3 tomas por acto** (9 en total) para elegir la mejor según §6; 6 descartadas. Solicitud con `frame_images: [{type:"image_url", image_url:{url:"data:image/png;base64,<keyframe 854×480>"}, frame_type:"first_frame"}]`, `duration: 8`, `resolution: "720p"`, `aspect_ratio: "16:9"`, `generate_audio: false`, `prompt` = bloque de estilo §3 + escena §5 (verbatim; los prompts de video están en `prompts.json` y en el manifest).
- **Trabajos:** los 9 devolvieron HTTP 202 y completaron; polling cada 30 s; IDs y coste por job en `docs/qa/evidence/art_intro/takes_state.json`. Salida cruda: MP4 1280×720, 24 fps, 8.000 s, H.264, **0 streams de audio**, 3.5–8.3 MB; descargados en `C:\Proyectos\gk2f_r5_evidence\art_intro\takes_raw\`.
- **Selección (revisión visual de 0/2/4/6/7.5 s y fotogramas finales 7.9 s):**

| Acto | Toma | Job ID | Estado | Coste | Decisión |
|---|---|---|---|---|---|
| intro_01 | take1 | `gen-vid-1798579914-I1vMLNYdYkmwlaBLaIKj` | completed | $0.24 | descartada |
| intro_01 | take2 | `gen-vid-1798580019-HXuBeZr3WCQZLafGXdl4` | completed | $0.24 | **seleccionada** |
| intro_01 | take3 | `gen-vid-1798580022-uy1empkhFfxPESYL2kvj` | completed | $0.24 | descartada |
| intro_02 | take1 | `gen-vid-1798580025-LhSPE9AV1LJTWwUQD463` | completed | $0.24 | **seleccionada** |
| intro_02 | take2 | `gen-vid-1798580027-25StTjzCvYiDNu2l6FQx` | completed | $0.24 | descartada |
| intro_02 | take3 | `gen-vid-1798580030-n9wbdtHNGVSwqBYwVB4h` | completed | $0.24 | descartada |
| intro_03 | take1 | `gen-vid-1798580033-xhuCJiwdoKRXThEpGsdJ` | completed | $0.24 | descartada |
| intro_03 | take2 | `gen-vid-1798580036-ccOjcXUWKFYAQuLNYMUt` | completed | $0.24 | **seleccionada** |
| intro_03 | take3 | `gen-vid-1798580038-0W4hwCmIPruEVjoGXhoZ` | completed | $0.24 | descartada |

- **Motivos de selección:**
  - **A1 take2:** push-in limpio; el rey inglés desenvaina y alza la espada; beat final con **dos coronas doradas enfrentadas** sobre las siluetas de la corte (take1 acaba con corona + flor de lis; take3 añade fuego abajo).
  - **A2 take1:** volea, caballería francesa con flor de lis, humo y cuervos legibles; el final **oscurece a gris con ceniza cayendo** y siluetas del campo (take2 acaba casi abstracta en nieve; take3 es una tormenta blanca excesiva).
  - **A3 take2:** soberano francés con estandarte y escudo de flor de lis, ejército levantándose entre hogueras; **bloom dorado** legible y **fundido a negro** limpio (take3 termina con un patrón radial extraño; take1 acaba en silueta).
- **Criterios §6:** duración 8 s, 16:9, sin audio, sin texto/marcas de agua; heráldica correcta (tres leopardos / flor de lis); paleta y pincelada coherentes por el ancla inglesa; sin manos deformes ni escudos corruptos apreciables en las seleccionadas. Tomas descartadas conservadas fuera del repo para trazabilidad.

## 5. Paso 3 — Post-producción con ffmpeg (§8.1)

- **ffmpeg:** `9.0.2-full_build-www.gyan.dev` y `ffprobe` ya estaban en PATH (no se instaló ni versionó binario).
- **Normalización** (la del prompt, por acto): `ffmpeg -i toma.mp4 -t 8 -vf "scale=854:480" -an -c:v libx264 -preset slow -crf 23 -pix_fmt yuv420p -movflags +faststart <nombre>.mp4`. Los 3 actos quedan en `content/tsb/art/video/intro/`.
- **Secuencia:** `xfade=transition=fade:duration=0.4:offset=7.6` y segundo `offset=15.2`, `-map "[v]" -an -c:v libx264 -preset slow -crf 23 -pix_fmt yuv420p -movflags +faststart` → `intro_completa.mp4`.
- **QA `ffprobe` (detalle en `ffprobe_qa.json`):**

| Archivo | Duración | Frames | Resolución | FPS | Códec/pix_fmt | Audio | faststart |
|---|---|---|---|---|---|---|---|
| `intro_01_dos_coronas.mp4` | 8.000000 s | 192 | 854×480 | 24/1 | h264/yuv420p | 0 | sí (moov antes de mdat) |
| `intro_02_acero_y_ceniza.mp4` | 8.000000 s | 192 | 854×480 | 24/1 | h264/yuv420p | 0 | sí |
| `intro_03_llamado_del_destino.mp4` | 8.000000 s | 192 | 854×480 | 24/1 | h264/yuv420p | 0 | sí |
| `intro_completa.mp4` | 23.208333 s | 557 | 854×480 | 24/1 | h264/yuv420p | 0 | sí |

- **Frames de control:** `ffmpeg -i intro_0N_*.mp4 -frames:v 1 check_f1_actoN.png` → 854×480 RGB (3 archivos). Se revisó la secuencia por hojas de contactos (`previews/`). Nota: al extraer fotogramas de los MP4 crudos, ffmpeg emitió un aviso benigno `mmco: unref short failure` en algunos streams H.264; los entregables normalizados se decodifican y verifican sin errores.
- **No se quemó** título ni audio; no se generó audio (`generate_audio: false`, y `ffprobe` confirma 0 streams de audio).

## 6. Manifiesto y schema (aprobación por preview)

- `content/tsb/art/manifest.json` → nuevo bloque **`video_intro`** con `approved: false`, `approval_note`, `pipeline`, `cost` y **10 assets**: 3 keyframes, 3 videos de acto, 1 secuencia completa y 3 frames de control. Cada asset lleva `sha256`, `bytes`, `width/height`, `prompt`, `tool`, `model`, `parameters`, `author`, `originality`, `approved:false`, `batch:"intro_cinematica"`; los videos además `duration_s`, `fps`, `act`, `job_id`, `selected_take`, sha de la toma cruda; los keyframes `references`.
- **`manifest.assets` sigue con 154 entradas (14 R2 + 140 corte) idéntico al estado previo**, y `manifest.transferred` con 264; por eso no se alteró ninguna validación de R2–R4. El registro de video va en el bloque `video_intro` (también «en el manifest de arte», con `approved:false` hasta preview).
- `content/tsb/schema/art_manifest.schema.json` ampliado con la propiedad `video_intro` (estructura, enums de `kind`, patrón de rutas, `approved` booleano, coste).
- **Harnesses R1–R4 con el manifiesto nuevo:** **R1 194/0 · R2 308/0 · R3 412/0 · R4 553/0** (`HARNESS_OK`; logs en `harnesses/`). Godot import generó `.import` para los 6 PNG nuevos; los MP4 no tienen `.import` (Godot no trae importador MP4; la integración queda pendiente y no forma parte de este encargo).
- **Archivos tocados:** solo `content/tsb/art/manifest.json`, `content/tsb/schema/art_manifest.schema.json`, nuevos `content/tsb/art/video/intro/**` (incluidos `.import` de PNG), `docs/gdd/prompt_DSH_GK2F_intro_cinematica_v1.md` (untracked, del usuario) y `docs/qa/evidence/art_intro/**`. Sin cambios en `ui/`, `autoload/`, `data/`, `tests/` ni `es.json`.

## 7. Coste real de la corrida

- **Keyframes:** 3 × `google/gemini-3.1-flash-image` → **$0.207476** (≈$0.069159/imagen), medido por delta de `GET /api/v1/key` `usage`: 2.418106 → 2.625582 (estabilizado; la primera lectura tras generar subestimó por contabilidad diferida).
- **Videos:** 9 tomas × **$0.24** (8 s × $0.03/s; `usage.cost` por job = 0.24) = **$2.16**.
  - Seleccionadas: 3 × $0.24 = **$0.72**. Descartadas: 6 × $0.24 = **$1.44**.
- **Total real de la corrida: $2.367476** (clave OpenRouter: `usage` 2.418106 → 4.785582 = +$2.367476; `limit_remaining` final 15.214418 de $20). El delta de `total_usage` de la cuenta (6.381801846 → 8.853175916 = +$2.471374) incluye ≈$0.104 de actividad ajena/ruido; no se usa como coste. No hubo modelo >$0.05/s; no se gastó fuera de los candidatos. Detalle en `cost.json`.
- **Nota de presupuesto:** el prompt no fija un total cerrado; con veo-3.1-lite el coste es ~2.5× la proyección con seedance-1-5-pro ($0.09/video), pero cada clip está en el tope permitido ($0.03/s < $0.05/s) y el total queda muy por debajo del límite de la clave ($20).

## 8. Aprobación y pendientes

- **Aprobación del usuario: PENDIENTE.** `approved:false` en los 10 assets y en `video_intro`. No se ha hecho commit ni push de este encargo; no se ha creado tag.
- **Preview:** entregables en `content/tsb/art/video/intro/` (3 actos, `intro_completa.mp4`, 3 keyframes, 3 frames de control) y hojas de contactos en `docs/qa/evidence/art_intro/previews/`.
- **Fuera de alcance (correcto):** integración `VideoStreamPlayer`, títulos, pista CC0 y skip en Godot (§8 solo referencia); cableado UI; audio generado; textos quemados.
- **Para el siguiente paso:** si el usuario aprueba, marcar `approved:true` + `approval_note` con fecha/texto literal, actualizar auditoría y commitear (sin tag nuevo; siguiente previsto `gk2f-r5`).

## 9. Hashes SHA-256 de los entregables

| id | kind | path (rel. a `content/tsb/art/`) | dur (s) | bytes | SHA-256 |
|---|---|---|---|---|---|
| `intro_01_keyframe` | intro_keyframe | `video/intro/keyframes/intro_01_keyframe.png` | — | 727058 | `f10f9c8dd17f766b33237f388f2e1d8d88cf76475edef8fd91f3aff27cbbff1b` |
| `intro_02_keyframe` | intro_keyframe | `video/intro/keyframes/intro_02_keyframe.png` | — | 755112 | `a84eee239ad2426c850b0c390b4eff0144895e390d6bf051086cc6ef41214bef` |
| `intro_03_keyframe` | intro_keyframe | `video/intro/keyframes/intro_03_keyframe.png` | — | 713598 | `4b3f95d5fcdebf75c1d69b2a550c02a4ae7f242f8264a9ec1dc90cbdb81fae72` |
| `intro_01_dos_coronas` | intro_video | `video/intro/intro_01_dos_coronas.mp4` | 8.0 | 1022913 | `8551c7866f3bdaadfe958643c2c3139e974ecb3e82feea768388371a66b5fe25` |
| `intro_02_acero_y_ceniza` | intro_video | `video/intro/intro_02_acero_y_ceniza.mp4` | 8.0 | 2257777 | `39d7329c82edef0b0fe4f4a0a4286799d90b04d188b78983737b71ba4b3125b2` |
| `intro_03_llamado_del_destino` | intro_video | `video/intro/intro_03_llamado_del_destino.mp4` | 8.0 | 1653883 | `9ce72a43a361a6bbbf7014c1881c9b974c7a103a8eee5cd48dfd19bf58848e0d` |
| `intro_completa` | intro_sequence | `video/intro/intro_completa.mp4` | 23.208333 | 4635316 | `82861aa9341997ab8a9bafa206dbdfb1e58e9301df3ca2a306d0a28777de104c` |
| `check_f1_acto1` | intro_check_frame | `video/intro/check_f1_acto1.png` | — | 529535 | `a98af117e7db7f068054a666b5330213279daa4798a12fed4bdbf9eed148803f` |
| `check_f1_acto2` | intro_check_frame | `video/intro/check_f1_acto2.png` | — | 552790 | `b70e45141d5bad13f96d42f9eb44bc4f5fd9d12b4b382856772832934ec7ebb0` |
| `check_f1_acto3` | intro_check_frame | `video/intro/check_f1_acto3.png` | — | 510970 | `02f9d08ec7b4b08e56b33ea6d67416b529923284dbca05e941547e4d476d6467` |

## 10. Evidencias

`docs/qa/evidence/art_intro/`: `art_audit_intro.md`, `verification_intro.json`, `ffprobe_qa.json`, `cost.json`, `takes_state.json`, `prompts.json`, `c10_tsb_integrity_intro.txt`, `harnesses/r1..r4.log`, `previews/` (hojas de revisión por acto y hoja de tomas seleccionadas). Copias de trabajo (fuera del repo): `C:\Proyectos\gk2f_r5_evidence\art_intro\` (keyframes 1K crudos, 9 tomas crudas, prompts, estado de jobs, scripts).

## 11. Integración R5 en Godot (2026-12-29) — desviación técnica y evidencias

> Esta sección documenta la integración posterior (encargo R5, `docs/gdd/prompt_DSH_GK2F_R5_v1.md` §2 y §8). El estado de aprobación **no cambia**: `video_intro.approved: false` y los 12 assets de `video_intro.assets` con `approved: false`; el usuario aún no ha confirmado el preview. Los §§1–10 describen el encargo de arte original (10 assets, sin integración); §11 añade la capa de integración.

### 11.1 Desviación técnica: Godot 4.7.2 no reproduce MP4 → derivado `intro_final.ogv`

- **Comprobación** (`docs/qa/evidence/r5/godot_video_capabilities_probe.log`, sonda `tests/_r5_probe.gd`): `ClassDB.get_inheriters_from_class("VideoStream")` devuelve solo `["VideoStreamTheora"]`; `VideoStreamMP4=false`, `VideoStreamWebm=false`; `load("res://content/tsb/art/video/intro/intro_final.mp4")` devuelve `null` con `ERROR: No loader found for resource: ... (expected type: unknown)`.
- **Decisión:** se conserva `intro_final.mp4` como **máster** (sin re-encode) y se crea el derivado reproducible `intro_final.ogv` (Ogg Theora + Vorbis), que es el que carga `VideoStreamPlayer` (`VideoStreamTheora`). `load()` del `.ogv` devuelve `VideoStreamTheora` y reproduce en Godot 4.7.2 (GUI Windows/WASAPI y headless); el `VideoStreamPlayer` expone 23.208333 s.
- **Máster (`intro_final.mp4`):** 854×480, 24 fps, 23.208333 s, 557 frames, H.264 (yuv420p) + AAC estéreo 96 kHz, 5 118 312 bytes, sha256 `787087752e3c211f7ccb44bc40288dc602dfac3db97ca79e8dc259b90df9b42b` (coincide con el recibido; copiado tal cual a `content/tsb/art/video/intro/intro_final.mp4`).
- **Derivado (`intro_final.ogv`):** Ogg Theora (yuv420p) + Vorbis estéreo 96 kHz, 854×480, 24 fps, 557 frames, 23.208333 s, 8 868 125 bytes, sha256 `3de2c55b0983b6a343a42a5e1f0a1bfeafee5d2b22a59b109605d6673c466918`.
- **Comando de transcode** (ffmpeg 9.0.2-full_build; `-q:v 7 -g 48` y `-q:a 5 -ac 2`):
  ```
  ffmpeg -hide_banner -y -i intro_final.mp4 -map 0:v:0 -map 0:a:0 \
    -c:v libtheora -q:v 7 -vf "scale=854:480" -r 24 -g 48 \
    -c:a libvorbis -q:a 5 -ac 2 intro_final.ogv
  ```
- **Audio audible y fades:** `ebur128` del `.ogv` = **−14.9 LUFS** integrado, LRA 7.6 LU, true peak **−1.2 dBFS**; el máster da −14.9 LUFS / −1.4 dBFS (misma música, fades y nivel; `docs/qa/evidence/r5/intro_audio_loudness.txt`). La curva ebur128 muestra el fade-in (arranque desde ~−41 dBFS hasta el nivel pleno hacia 1.8 s) y el fade-out final (caída a ~−43 dBFS en 23.2 s). El .ogv lleva 2 canales Vorbis (no silencio). No se re-encodea el vídeo del máster; el .ogv es un transcode completo (vídeo+audio) del máster.
- **Provisionalidad de la música:** el máster lleva la Cantiga de Santa María nº100 «Santa Maria, strela do Dia» (Alfonso X el Sabio, s. XIII; interpretación de Magdalen Kadel, dominio público vía Wikimedia Commons; normalizada a −14 LUFS con fades 0.5 s/2 s). Cuando el usuario aporte una de las 6 pistas CC0 se hará **re-mux** del audio sobre el vídeo del máster (sin re-encode de vídeo) y se regenerará el `.ogv`; `approved` sigue en `false`. Constancia en `manifest.video_intro.assets[intro_final].parameters.music.status` y `intro_playable.parameters.godot_compat`.

### 11.2 Manifest y schema

- `content/tsb/art/manifest.json` → `video_intro.assets` pasa de 10 a **12** entradas; se añaden:
  - **`intro_final`** (kind `intro_final`, `path: video/intro/intro_final.mp4`, `duration_s: 23.208333`, `fps: 24`, 854×480, sha256/bytes del máster, `approved: false`). `parameters.music` documenta título, atribución, intérprete, licencia (dominio público vía Wikimedia Commons), normalización (−14 LUFS, fades 0.5 s/2 s) y estado provisional (re-mux con pista CC0 cuando el usuario la aporte; vídeo sin re-encode). `parameters.godot_note` remite al derivado `.ogv` por la limitación de Godot 4.7.2.
  - **`intro_playable`** (kind `intro_playable`, `path: video/intro/intro_final.ogv`, `duration_s: 23.208333`, `fps: 24`, 854×480, sha256/bytes del derivado, `approved: false`). `parameters.transcode` incluye contenedor/códecs/calidades/comando; `parameters.godot_compat` documenta la desviación (solo `VideoStreamTheora`, sin `VideoStreamMP4`; `load()` del `.mp4` = null); `derived_from_sha256` = sha del máster.
- `approval_note` de `video_intro`: la integración R5 es provisional y no implica aprobación; todo sigue `approved: false` hasta que el usuario confirme el preview.
- `content/tsb/schema/art_manifest.schema.json` (bloque `video_intro.assets`): `maxItems` 10→**12** (`minItems` sigue 10); enum de `kind` += `intro_final`, `intro_playable`; patrón de `path` += `intro_final\.mp4|intro_final\.ogv`. Resto de `required` sin cambios: los dos assets nuevos cumplen todos los campos obligatorios.
- **Sin roturas:** `manifest.assets` sigue con **154** entradas y `manifest.transferred` con **264**; validación con el validador del proyecto (`tests/r2/schema_validator.gd`): **0 errores** (`docs/qa/evidence/r5/intro_manifest_schema_check.log`: `video_intro.assets=12`, `approved=false`, `manifest.assets=154`, `transferred=264`). Los 12 assets de `video_intro` siguen `approved: false`.

### 11.3 UI y flujo de arranque

- **`ui/screens/intro_screen.gd`** (nuevo; `extends BaseScreen`), registrado en `UIManager.SCREEN_PATHS["intro"]`. `UIManager.attach()` navega a `intro` antes que a `main_menu` (`intro_enabled = true` por defecto). Al terminar el vídeo (señal `finished` de `VideoStreamPlayer`; fallback de seguridad a duración + 0.4 s si la señal no llegara) o al saltar → `go_to("main_menu")`.
- **Reproducción:** `VideoStreamPlayer` (`IntroVideo`) con `intro_final.ogv`, `loop = false`, `expand = true`, `autoplay = false` + `play()` en `_ready()`, `volume_db = 0`; el reloj de la secuencia sigue la posición del vídeo (`get_stream_position()`, sin retroceder).
- **Skip:** cualquier tecla (sin eco), clic/botón de ratón o botón de mando → `main_menu` (`_input` + `accept_event()`). El skip es idempotente (`_finished`).
- **Hint:** «Pulsa cualquier tecla para continuar» (desde `es.json` → `intro.hint`), visible a partir de **1.0 s** de reproducción, arriba a la derecha con outline oscuro; no solapa la banda ni el texto (comprobado por rects en el smoke).
- **Textos desde Godot (no quemados):** viven en `content/tsb/text/es.json` → nueva sección `sections.intro` con `act_1`, `act_2`, `act_3`, `hint` (UTF-8, JSON válido); `intro_screen.gd` los lee de ahí. `Label` `IntroCaption` con `SystemFont` (`font_names = ["Liberation Serif", "Georgia", "serif"]`, `allow_system_fallback = true`; en este Windows no hay Liberation Serif → fallback Georgia), 36 px, color **#C9A227**, centrado sobre `IntroBand` (ColorRect negro **alpha 0.4**, 172 px, anclado abajo a todo el ancho).
- **Ventanas exactas** (segundos, **inclusivas en ambos extremos**; la comparación se hace en milisegundos enteros para evitar el redondeo float32 de `Vector2`):
  | Ventana (s) | Clave es.json | Texto (exacto) |
  |---|---|---|
  | 0.80 – 7.00 | `intro.act_1` | 1337 — Por la corona de Francia, dos reinos entran en guerra. |
  | 8.80 – 14.80 | `intro.act_2` | 1346–1351 — En Crécy cae la caballería; la peste diezma ambos reinos. |
  | 16.80 – 22.40 | `intro.act_3` | Dos coronas exhaustas... un soberano se alza a forjar su destino. |
- **API observable para tests:** `get_elapsed()`, `get_active_text()`, `get_active_window()`, `get_hint_visible()`, `get_duration()`, `is_finished()`, `get_finish_reason()` (`"video_finished"` / `"skip"` / `"timeout_fallback"`), `get_finish_count()`, `get_video_player()`, `skip()`, `force_elapsed(s)` (congela el reloj y desactiva el fin automático mientras esté forzado) y `clear_forced_elapsed()`.
- **Tests antiguos:** los smokes de UI R1–R4 (que validan `main_menu` como pantalla inicial) fijan `_ui.intro_enabled = false` antes de instanciar `scenes/main.tscn` (una línea por archivo, sin relajar aserciones). Los harnesses headless R1–R4 no instancian `main.tscn` y no se ven afectados.

### 11.4 Verificación

- **UI smoke R5** (`tests/ui_smoke_r5.gd` + `.tscn`, GUI Windows/WASAPI, SubViewport 1920×1080): **240 PASS / 0 FAIL, 7 capturas**, **sin `ERROR` ni `WARNING`** en el log; fin natural por señal `finished` a los **23.16 s**; skip con ESC, con letra A, con clic izquierdo y fin natural → `main_menu`; hint real a los ~1.06 s; textos y ventanas exactos en 0.79/0.80/0.99/1.00/7.00/7.01/8.79/8.80/14.80/14.81/16.79/16.80/22.40/22.41 s. Log `docs/qa/evidence/r5/ui_smoke_r5.log`; capturas `r5_intro_texto1.png`, `r5_intro_texto2.png`, `r5_intro_texto3.png`, `r5_intro_sin_texto.png`, `r5_main_menu_tras_skip.png`, `r5_main_menu_tras_click.png`, `r5_main_menu_tras_fin.png`; `ui_smoke_r5_manifest.json` y `ui_smoke_r5_SHA256SUMS`.
- **Repetición en copia aislada** (`b0d5f2c` + solo los cambios de intro, sin ediciones concurrentes de otros agentes): UI smoke R5 **240/0** (`intro_isolated_ui_smoke_r5.log`); UI smoke R4 **508/0, 31 capturas** con el opt-out (`intro_isolated_ui_smoke_r4.log`, `GK2F_R4_UI_SMOKE_OK`). El smoke R1 legado (`tests/ui_smoke.tscn`) arranca en `main_menu` con el opt-out (aserción de pantalla inicial OK), pero el resto de sus aserciones de mapa/HUD/save fallan de forma no determinista ya en el baseline (161–162/240, ajenas a la intro; no se relajó nada).
- **Harnesses R1–R4:** en la copia aislada `b0d5f2c` + solo intro: **R1 194/0 · R2 308/0 · R3 412/0 · R4 553/0** (`intro_isolated_r1..r4.log`; `HARNESS_OK`). En el árbol compartido, en el momento de esta verificación (con otros agentes editando R5 en paralelo): R1 **194/0** y R4 **553/0**; R2 **304/4** y R3 **410/2** por cambios concurrentes ajenos a la intro en `autoload/economy_system.gd`, `autoload/diplomacy_system.gd`, `autoload/military_system.gd`, `autoload/turn_engine.gd` y `content/tsb/data/*.json` (fallos R2-055/229/230/234 y R3-140/142; logs `intro_harness_r*.log`). La copia aislada demuestra que los cambios de intro **no alteran** los conteos 194/308/412/553.
- **Otras evidencias en `docs/qa/evidence/r5/`:** `godot_video_capabilities_probe.log` (VideoStreamTheora sí; VideoStreamMP4 no; load mp4 = null), `intro_final_ogv_ffprobe.json`, `intro_final_mp4_ffprobe.json`, `intro_audio_loudness.txt`, `intro_manifest_schema_check.log`, `intro_evidence.md` (resumen), logs de harnesses aislados/compartidos.

### 11.5 Archivos tocados (R5, solo intro)

`ui/screens/intro_screen.gd` (nuevo) · `autoload/ui_manager.gd` (`SCREEN_PATHS["intro"]`, `intro_enabled`, `attach()`) · `content/tsb/text/es.json` (sección `intro`) · `content/tsb/art/manifest.json` (solo `video_intro`: 2 assets + `approval_note`) · `content/tsb/schema/art_manifest.schema.json` (solo `video_intro.assets`) · `tests/ui_smoke_r5.gd` y `tests/ui_smoke_r5.tscn` (nuevos) · `tests/ui_smoke.gd`, `tests/ui_smoke_r2.gd`, `tests/ui_smoke_r3.gd`, `tests/ui_smoke_r4.gd` (opt-out `intro_enabled = false`) · `content/tsb/art/video/intro/intro_final.mp4` (copia del máster recibido) · `content/tsb/art/video/intro/intro_final.ogv` (derivado nuevo) · `content/tsb/art/video/intro/intro_final.ogv.uid` (sidecar generado por Godot) · `docs/qa/evidence/r5/**` y esta sección de `docs/qa/evidence/art_intro/art_audit_intro.md`. **Sin commit ni tag.**

## 12. Aprobación del usuario (preview confirmado)

- **Fecha/hora:** 2026-12-29 17:26 America/Mexico_City (2026-12-29T23:26:34Z). **Texto literal:** «Apruebo el video del intro.»
- **Alcance:** `video_intro.approved = true` y **12/12 assets** de `video_intro.assets` con `approved:true` y `approval_note` (3 keyframes, 3 videos de acto, secuencia completa, 3 frames de control, `intro_final.mp4` máster y derivado `intro_final.ogv`).
- La música provisional (Cantiga de Santa María nº100, Magdalen Kadel, dominio público vía Wikimedia Commons) queda aceptada como parte del video aprobado; sigue siendo sustituible por re-mux con una pista CC0 sin re-encode de vídeo. El derivado `.ogv` se mantiene por la limitación de MP4 en Godot 4.7.2.
- El arte de corte (140 retratos) y los 154 `assets`/264 `transferred` no cambian. Commit de aprobación posterior a `gk2f-r5` (sin mover el tag).
