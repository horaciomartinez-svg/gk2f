# R6 — Audio de batalla: reporte de generación, procesado y QA

**Fecha:** 2026-12-29 (America/Mexico_City) · **Base:** `main` en `e4e0e84` (tag `gk2f-r5`), sin commit/tag
**Estado:** 8 SFX OGG en disco; **`approved:false` — pendiente de preview/escucha del usuario** (GDD R6 §12).
**Alcance:** `content/tsb/art/audio/sfx/**` (nuevo), bloque `battle_audio` en `content/tsb/art/manifest.json`, ampliación de `content/tsb/schema/art_manifest.schema.json`, test `tests/r6/r6_audio_test.gd` y evidencias `docs/qa/evidence/r6/audio_*`.

## 1. Resultado ejecutivo

- **8 OGG Vorbis** 44.1 kHz estéreo en `content/tsb/art/audio/sfx/`: **2 loops** (7.15 s y 7.05 s) y **6 one-shots** (2.00–2.95 s).
- **Loudness medida sobre el OGG final:** −14.2 … −14.0 LUFS (objetivo −14 ±1.5); **true peak ≤ −1.0 dBFS**; sin clipping.
- **Vía real:** `bytedance-seed/seed-audio-1-5` por `POST https://openrouter.ai/api/v1/audio/speech` (respuesta PCM s16le 24 kHz estéreo, sin voice) → procesado **ffmpeg 9.0.2** (`ebur128`, `alimiter`, `libvorbis`).
- **Coste real:** **$0.0862 USD** (delta de `GET /api/v1/key`: usage 4.785582 → 4.871782), que incluye la sonda de prueba ($0.005) y las 8 tomas (32.448 s a ≈ $0.0025/s = $0.0812). Tope de audio ≤ $1 respetado con amplio margen; **no** fue necesario recurrir a la alternativa gratuita (CC0/síntesis).
- **Test:** `tests/r6/r6_audio_test.gd` → **PASS=181 FAIL=0**, `R6_AUDIO_HARNESS_OK`, EXIT=0 (`audio_test.log`; sección 7).
- **Regresiones:** R2 **308/0** ✓, R4 **553/0** ✓, R5 **191/0** ✓ (re-ejecutado tras restaurar `battle-ui` los literales del humo R5 en `battle_screen.gd`). Logs en `regression_audio_r2.log`, `regression_audio_r4.log`, `regression_audio_r5.log` (sección 8).
- **Aprobación:** nada se declara aprobado; `battle_audio.approved=false` y los 8 assets `approved:false` hasta que el usuario escuche y apruebe.

## 2. Diagnóstico de vía (OpenRouter)

- `GET https://openrouter.ai/api/v1/audio/speech/models` con la clave local de `C:\Users\horac\.ohmygame\provider-keys.json` (campo `openrouter`, nunca impresa ni versionada): **HTTP 200**, **54 modelos**.
- `bytedance-seed/seed-audio-1-5` **está disponible** y es el **único** modelo de generación de SFX/audio del catálogo; los otros 53 son TTS (voces). Por tanto se usó el modelo recomendado por el GDD.
- Prueba mínima: `POST /api/v1/audio/speech` con `{"model":"bytedance-seed/seed-audio-1-5","input":"..."}` → HTTP 200, `Content-Type: audio/pcm;rate=24000;channels=2` (PCM s16le 24 kHz estéreo sin cabecera). No hizo falta `voice` ni `response_format`.
- Sonda de calibración: un prompt de "two seconds" devolvió 1.367 s (131 232 bytes); coste $0.005. Las duraciones finales se controlaron pidiendo explícitamente "8-second…", "about two seconds…", "about two and a half seconds…", "about three seconds…".
- Registro: `audio_generation_ledger.json` (8 llamadas + sonda), `audio_prompts.json` (prompts completos), `audio_cost.json` (coste y usage antes/después). El texto de la clave **no** aparece en ninguna evidencia (el test lo comprueba con una expresión regular del formato real de clave OpenRouter: prefijo de proveedor + 20 o más caracteres alfanuméricos).

## 3. Assets finales

Ruta base: `content/tsb/art/audio/sfx/`. Todos: OGG Vorbis (`codec_name=vorbis`), 44 100 Hz, 2 canales (estéreo), `batch="r6_audio"`, `kind="battle_sfx"`, `approved=false`.

| Archivo | Rol | Tipo | Dur. (s) | LUFS | TP (dBFS) | Bytes | SHA-256 | Vía / coste (USD) |
|---|---|---|---:|---:|---:|---:|---|---|
| `cavalry_charge_loop.ogg` | N3 · carga de caballería (multitud) | loop | 7.150 | −14.0 | −1.0 | 121 688 | `ca01a5ebf0d102620dc372a5a93814c9b3ca80ccfa5020d51d26fb2f869143f3` | OpenRouter `seed-audio-1-5` · $0.02002 |
| `infantry_march_loop.ogg` | N3 · marcha de infantería (multitud) | loop | 7.050 | −14.1 | −1.2 | 121 565 | `9bd1774d852f292f16693391fc84722cab754cf31416af718e537440f156db9f` | OpenRouter `seed-audio-1-5` · $0.02002 |
| `arrow_volley.ogg` | N3 · volea masiva de flechas | one-shot | 2.000 | −14.2 | −1.4 | 37 806 | `00ae991b132d4de4648efecb7c9dee0e6bb6c667ee70bea5c862a0857a8ec2d1` | OpenRouter `seed-audio-1-5` · $0.00500 |
| `arrow_impact.ogg` | N3 · lluvia de flechas sobre escudos/tierra | one-shot | 2.455 | −14.2 | −1.5 | 47 474 | `47b52afb58725817fb7fd33c403da581b1829b922e749667e961b4b31c1df111` | OpenRouter `seed-audio-1-5` · $0.00621 |
| `melee.ogg` | N3 · melee (acero de muchos hombres) | one-shot | 2.950 | −14.1 | −2.2 | 49 110 | `1e6674a06cc5e8dcea2a8c5ab6cfb4ebfcec0ce11d49b9ba1cc8f1103857b9b6` | OpenRouter `seed-audio-1-5` · $0.00751 |
| `rout.ogg` | N3 · desbandada (opcional) | one-shot | 2.950 | −14.0 | −1.0 | 52 661 | `833650d0d7e13e988baee827efc21dc5b8cf15c45b9d83363777bf0efbb826c0` | OpenRouter `seed-audio-1-5` · $0.00751 |
| `victory_trumpet.ogg` | N1 · trompeta/fanfarria de victoria (SFX global de UI) | one-shot | 2.755 | −14.0 | −4.3 | 45 241 | `8ccdd4e9fa263565f52ea253bb9df0e17d3bcdec14c23cbcbd74b04420b572a2` | OpenRouter `seed-audio-1-5` · $0.00743 |
| `retreat_horn.ogg` | Retirada · corneta/llamado de retirada | one-shot | 2.933 | −14.0 | −2.9 | 46 486 | `d314dc7f83f2c756fd6c55f387bba6f9f34788c9dfd5960c31b6f25f105cf58b` | OpenRouter `seed-audio-1-5` · $0.00751 |

- La suma de `cost_share_usd` redondeados es $0.08121; el coste de generación real es $0.0812 (la diferencia es redondeo a 5 decimales). El total real $0.0862 = generación $0.0812 + sonda $0.0050.
- Metadatos completos por asset (prompt, `tool`, `model`, `provider`, `via`, `license`, `originality`, `created_utc`, `processing`, `source_take`, `seam_check` en loops): `content/tsb/art/manifest.json` → `battle_audio.assets`.
- Espectrogramas de los 8 OGG finales (revisión visual): `docs/qa/evidence/r6/audio_spectrograms/<id>.png`.

## 4. Prompts, multitud y originalidad

Prompts completos en `audio_prompts.json`; copiados literalmente en `manifest.battle_audio.assets[].prompt`.

- **6 SFX de multitud** (`cavalry_charge_loop`, `infantry_march_loop`, `arrow_volley`, `arrow_impact`, `melee`, `rout`): prompts en inglés con descriptor de multitud densa ("hundreds of warhorses…", "hundreds of boots…", "hundreds of bowstrings…", "hundreds of iron arrowheads…", "many medieval soldiers…", "hundreds of panicked footsteps…") y coletilla literal **`no voices, no music`**.
- **2 SFX de instrumento solista** (`victory_trumpet`, `retreat_horn`): el asset **es** una llamada de metal; la coletilla se adapta a **`no voices, no speech, no background music, no drums, no other instruments`** y se pide "Solo brass trumpet only" / "Solo horn only". Se documenta como **desviación justificada**: un `no music` literal anularía la fanfarria/corneta solicitada. `prompt_note` en el manifest lo explica y el test verifica `no voices` + `no background music` + `prompt_note`.
- **Capas 10–20:** no se generó ningún asset de individuo. Los 6 SFX de multitud se pidieron como multitud y las tomas contienen eventos solapados continuos (envolvente estable en los loops, 2 a 5 cambios de energía por segundo; p. ej. caballería con 25 picos de ataque fuertes en 7.15 s, infantería 28 en 7.05 s, melee 7 en 2.95 s). Por tanto **no** fue necesaria la técnica de capas 10–20; se documenta la decisión.
- **Originalidad/licencia:** 100 % obra original generada por IA (Seed Audio 1.5, ByteDance Seed vía OpenRouter) a partir de prompts propios; sin samples, sin CC0/Kenney/Pixabay/Freesound, sin Koei ni referencias a GK2/franquicias/obras protegidas. Nota por archivo en `audio_license.md`.
- **Sin voces/música:** prompts lo prohíben; revisión por espectrograma de los 8 OGG finales: texturas de banda ancha/impulsos (multitud) y armónicos de instrumento solista (trompeta/corneta), sin formantes de voz ni pistas musicales. La escucha humana queda pendiente en la preview del usuario (`approved:false`).

## 5. Procesado (ffmpeg 9.0.2-full_build-www.gyan.dev)

1. **Crudo:** PCM s16le 24 kHz estéreo por petición (32.448 s en total; 1 toma por asset; 0 reintentos; 0 tomas descartadas).
2. **Remuestreo:** `aresample=44100:resampler=soxr:precision=28`.
3. **Loops (sin clic, 4–8 s):** crossfade-wrap *equal-power* sobre la toma de 8.0 s: `out = A[0:L]`; los primeros `X` segundos se mezclan con `A[L:L+X]`, de modo que `out[0] = A[L]` y el wrap `out[L-1] → out[0]` es continuo en la fuente.
   - `cavalry_charge_loop`: **L = 7.15 s, X = 0.50 s** → salto de muestra en el wrap 0.0056 (p99 del salto entre muestras 0.0266).
   - `infantry_march_loop`: **L = 7.05 s, X = 0.40 s** → salto de muestra en el wrap 0.0016 (p99 0.0447). Se eligió este punto tras medir el perfil de 10 ms alrededor del borde: el paso de marcha decae de forma natural antes del wrap y el siguiente entra ~70 ms después.
   - Se probaron inicialmente L=7.6 s/X=0.4 s; en infantería producía un desnivel de ~3.6 dB entre los 50 ms previos y posteriores al borde, por lo que se ajustó L/X (ambos siguen en 4–8 s).
4. **One-shots:** recorte de silencio con envolvente de 10 ms y umbral −48 dB; fade-in 4 ms, fade-out 30 ms (coseno); tope duro 2.95 s. Duraciones finales 2.000–2.950 s (1–3 s).
5. **Loudness −14 LUFS:** medición `ffmpeg ebur128=peak=true` (I + true peak) sobre WAV f32 y ganancia lineal `volume`; si el true peak supera −1.0 dBFS se aplica `alimiter` (`limit` adaptativo, `level=disabled`, `latency=true`); se re-mide el **OGG final** y se corrige la ganancia/techo si Vorbis desvía la loudness o el true peak. Resultado medido en el OGG: −14.2…−14.0 LUFS; TP −4.3…−1.0 dBFS.
6. **Encode:** `libvorbis -q:a 6`, 44.1 kHz, estéreo, `-map_metadata -1` (sin metadatos heredados).
7. **Verificación:** `ffprobe` (formato `ogg`, `vorbis`, 44100, 2 ch, duración) y `ebur128` sobre cada OGG final; resultados por asset en `manifest.battle_audio.assets[]` y en `audio_test.log`.
8. **Import Godot:** `godot --headless --editor --import --quit`. Se generaron `content/tsb/art/audio/sfx/*.ogg.import` con `importer="oggvorbisstr"`, `type="AudioStreamOggVorbis"`; **`loop=true`** en los dos loops y `loop=false` en los one-shots (coherente con `manifest.loop`). Nota: las dos primeras ejecuciones de import crashearon con 0xC0000005 en `arrow_impact.ogg` (probable carrera/estado transitorio del editor; había otros agentes trabajando en el repo); tras limpiar los `.tmp` de 0 bytes de `.godot/imported`, la tercera importó los 8 OGG y la ejecución final quedó limpia: **EXIT=0** (`audio_import.log`).

## 6. Manifiesto y schema

- `content/tsb/art/manifest.json`: bloque nuevo **`battle_audio`** con `approved:false`, `approval_note:"Pendiente de preview del usuario: …"`, `tool`, `model`, `provider`, `via`, `endpoint`, `pipeline` (generación/postproducción/QA), `cost` y `assets` (8). Cada asset: `id`, `kind:"battle_sfx"`, `role`, `path`, `sha256`, `bytes`, `duration_s`, `sample_rate:44100`, `channels:2`, `codec:"vorbis"`, `lufs`, `true_peak_dbfs`, `loop`, `prompt`, `tool`, `model`, `provider`, `via`, `license`, `originality`, `created_utc`, `approved:false`, `batch:"r6_audio"`, `approval_note`, `source_take`, `cost_share_usd`, `processing` (+ `prompt_note` en trompeta/corneta).
- `content/tsb/schema/art_manifest.schema.json`: se añade la propiedad `battle_audio` (objeto con `additionalProperties:false`, `assets` 8 items con `kind const "battle_sfx"`, `path` patrón `^audio/sfx/[a-z_]+\.ogg$`, `sample_rate const 44100`, `channels const 2`, `batch const "r6_audio"`, etc.). No se modifica ninguna definición existente.
- **Sin roturas:** `assets` sigue en **154**, `video_intro.assets` en **12**, `transferred` en **264**; los `approved` existentes no se tocan. El validador del harness R2 acepta el manifiesto contra el schema ampliado (`R6-AUD-001` PASS y R2 308/0).
- `docs/qa/evidence/art_intro*` no se toca.

## 7. Test `tests/r6/r6_audio_test.gd`

Ejecución: `godot --headless --path . --script res://tests/r6/r6_audio_test.gd` (wrapper `run_godot.py`), log en `audio_test.log`.

Cubre (181 aserciones `R6-AUD-xxx`):

- **A · manifiesto/schema:** schema válido con `battle_audio`; 154/12/264 intactos; `battle_audio.approved=false` + `approval_note`; 8 ids exactos; `kind=battle_sfx`, `batch=r6_audio`, `approved=false`; rutas `audio/sfx/<id>.ogg`; prompts (6 multitud con `no voices, no music` literal; trompeta/corneta con `no voices`+`no background music`+`prompt_note`); coste ≤ $1 y coincidente con el delta real de `/api/v1/key`; exactamente 8 `.ogg` en el directorio; sin fuga de clave (`sk-or-`) en manifest/evidencias.
- **B · por cada uno de los 8 SFX:** existe; bytes = manifest; SHA-256 = manifest; `ffprobe` → contenedor OGG, codec Vorbis, 44 100 Hz, 2 canales; duración en rango (loops 4–8 s; one-shots 1–3 s) y coincidente con manifest; loudness `ebur128` a −14 ±1.5 LU y coincidente con `manifest.lufs` (±0.35); true peak ≤ −0.5 dBFS; `approved=false`; `ResourceLoader.exists()` + `load()` → `AudioStreamOggVorbis` no nulo; `get_length()` coincide; `stream.loop` coherente con manifest; `AudioStreamPlayer` asigna y reproduce en headless.
- **C · evidencias:** existen `audio_report.md`, `audio_cost.json`, `audio_license.md`, `audio_prompts.json`, `audio_generation_ledger.json`; el reporte lista los 8 ids, −14 LUFS y SHA-256; coste del JSON coincide con manifest.

**Resultado final:** `audio_test.log` → **PASS=181 FAIL=0**, `R6_AUDIO_HARNESS_OK` (EXIT=0). El log incluye el detalle de las 181 aserciones `R6-AUD-001…181` y los dos `INFO` de vía/coste y de reproducción headless.

**Reproducción en headless:** `AudioServer.get_driver_name() == "Dummy"`, `mix_rate=44100`. Para los 8 streams, `AudioStreamPlayer.play()` deja `playing=true` y `get_playback_position() > 0` tras 3 frames; sin errores de audio. Limitación: en `--headless` el driver Dummy **no emite sonido físico**; la audición real corresponde a la preview del usuario (por eso `approved:false`) y a la prueba GUI de `battle-ui`. No se usó `--audio-driver` alternativo.

## 8. Regresiones (manifest/schema tocados)

Ejecutadas secuencialmente con `run_godot.py --mode headless` y logs en `docs/qa/evidence/r6/`:

| Harness | Log | Resultado |
|---|---|---|
| R2 | `regression_audio_r2.log` | **308 PASS / 0 FAIL** (`R2_HARNESS_OK`) — incluye la validación del manifiesto contra el schema ampliado |
| R4 | `regression_audio_r4.log` | **553 PASS / 0 FAIL** (`R4_HARNESS_OK`) — `manifest.assets` 154/`transferred` 264 sin altas |
| R5 | `regression_audio_r5.log` | **191 PASS / 0 FAIL** (`R5_HARNESS_OK`) |

**Nota R5-189 (historial, no relacionado con audio):** en la primera pasada R5 dio **190/1** con el único fallo `[R5-189] batalla N3 integra el humo (R5)`: `tests/r5/r5_backend_test.gd` exige que `ui/screens/battle_screen.gd` contenga literalmente `"r5_battle_smoke"` o `"BattleSmokeOverlay"`, y el refactor concurrente de `battle-ui` hacia `ui/r6_battle_field.gd` los había sustituido. `battle-ui` restauró ambos literales (comentario + wrapper de `get_smoke_overlay()` en `battle_screen.gd`) y la re-ejecución dio **191/0** verde. Mi cambio se limita a `manifest.json` (bloque nuevo `battle_audio`), `art_manifest.schema.json` (propiedad nueva `battle_audio`) y `content/tsb/art/audio/**`; no toca `ui/**` ni `tests/run_r5_tests.gd`.

## 9. Integración para la UI (`battle-ui`)

Rutas finales exactas (sin desviación de nombres):

```
res://content/tsb/art/audio/sfx/cavalry_charge_loop.ogg   (loop, 7.15 s)
res://content/tsb/art/audio/sfx/infantry_march_loop.ogg   (loop, 7.05 s)
res://content/tsb/art/audio/sfx/arrow_volley.ogg          (one-shot, 2.00 s)
res://content/tsb/art/audio/sfx/arrow_impact.ogg          (one-shot, 2.45 s)
res://content/tsb/art/audio/sfx/melee.ogg                 (one-shot, 2.95 s)
res://content/tsb/art/audio/sfx/rout.ogg                  (one-shot, 2.95 s, opcional)
res://content/tsb/art/audio/sfx/victory_trumpet.ogg       (one-shot, 2.76 s, N1/global UI)
res://content/tsb/art/audio/sfx/retreat_horn.ogg          (one-shot, 2.93 s, retirada)
```

- Carga: `load("res://content/tsb/art/audio/sfx/<id>.ogg")` → `AudioStreamOggVorbis` (ya importado; `.import` incluido). Alternativa por manifest: `manifest.battle_audio.assets[]` (`id`, `path` relativo a `content/tsb/art/`, `loop`, `duration_s`, `sha256`, `approved:false`).
- Los dos loops ya traen `loop=true` en su `.ogg.import`; los one-shots `loop=false`. Si la UI fija `stream.loop` desde `manifest.loop`, coincide.
- Todos están normalizados al mismo objetivo (−14 LUFS), por lo que el bus de SFX puede aplicar el volumen de mezcla del usuario sin recalibrar por archivo. Recomendaciones del GDD §8: loops atados al movimiento con fade 0.2 s, polifonía máx. 8, pitch aleatorio 0.92–1.08, one-shots sincronizados con animaciones; `victory_trumpet` como SFX global de UI y `retreat_horn` al ordenar la huida.
- `approved:false`: la UI puede cargarlos y probarlos, pero no deben presentarse como aprobados hasta la preview del usuario.

## 10. Decisiones y desviaciones (avisadas al lead)

1. **Coletilla de trompeta/corneta:** `no voices, no speech, no background music, no drums, no other instruments` en vez de `no voices, no music` literal (el asset es una llamada de metal solista). Los 6 SFX de multitud sí llevan `no voices, no music` literal. Documentado en `prompt_note` y verificado por el test.
2. **Duración de loops:** 7.15 s y 7.05 s (no 8.0 s) para obtener un wrap sin desnivel audible; ambas dentro de 4–8 s.
3. **Sin capas 10–20:** no hubo assets de individuo; las tomas de multitud son densas por prompt. No se usó CC0/síntesis porque `seed-audio-1-5` estaba disponible.
4. **Coste:** se incluye la sonda de calibración ($0.005) en el total reportado ($0.0862); generación pura $0.0812. Muy por debajo de $1.
5. **Import Godot:** dos crashes transitorios 0xC0000005 en el primer reimport; resuelto en el tercer intento (8/8 importados, log final EXIT=0). Si se reimporta en frío en otra máquina, ejecutar `run_godot.py --mode import` una vez antes del test.
6. **Aprobación:** no se aprueba nada; `approved:false` en bloque y assets. No se creó tag ni commit.

## 11. Reproducibilidad

- Scripts y crudos (fuera del repo, en `C:\Proyectos\gk2f_r3_evidence\r6_audio\`): `gen_audio.py`, `prompts.json`, `process_audio.py`, `update_manifest.py`, `gen_ledger.jsonl`, `raw/*.pcm`, `work/meta/*.json`, `work/spectro/*.png`.
- Copia versionada de los scripts en la evidencia: `audio_script_gen.py` (generación OpenRouter), `audio_script_process.py` (crossfade/fades/ebur128/alimiter/Vorbis), `audio_script_update_manifest.py` (bloque `battle_audio` + schema + `audio_cost.json`). Los scripts leen la clave del archivo local en tiempo de ejecución; no la contienen.
- Evidencias versionadas: `audio_prompts.json`, `audio_generation_ledger.json`, `audio_cost.json`, `audio_report.md`, `audio_license.md`, `audio_test.log`, `audio_import.log`, `audio_probe_godot.log` (sonda previa de carga/reproducción headless), `audio_spectrograms/`, `audio_script_*.py`, `regression_audio_r2.log`, `regression_audio_r4.log`, `regression_audio_r5.log`.
- La clave se lee en tiempo de ejecución de `C:\Users\horac\.ohmygame\provider-keys.json`; no se imprime, no se escribe en logs/evidencias y no se versiona.
