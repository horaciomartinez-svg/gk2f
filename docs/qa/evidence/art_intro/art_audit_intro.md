# Auditoría de arte — Intro cinemática «Las Dos Coronas» (videos)

**Fecha:** 2026-12-29 (America/Mexico_City). **Base:** commit `613008de80d066d45ed08618842a9d69e2ddcf2b` (`main`, tras el encargo de retratos de corte). **Encargo:** `docs/gdd/prompt_DSH_GK2F_intro_cinematica_v1.md` (v1.4).
**Estado:** **GENERADO Y VERIFICADO — PENDIENTE DE PREVIEW/APROBACIÓN DEL USUARIO.** `video_intro.approved: false`. No se hizo commit ni tag de este encargo; no se tocó código del juego, UI ni TSB; no se implementó la integración Godot (§8 es referencia).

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
