# R6 — Audio de batalla: licencia y procedencia por archivo

**Fecha:** 2026-12-29 · **Estado:** `approved:false` — pendiente de preview/escucha del usuario (GDD R6 §12).
**Vía:** OpenRouter `POST https://openrouter.ai/api/v1/audio/speech`, modelo **`bytedance-seed/seed-audio-1-5`** (ByteDance Seed); PCM s16le 24 kHz estéreo → ffmpeg 9.0.2 → OGG Vorbis 44.1 kHz estéreo, −14 LUFS.
**Coste real:** $0.0862 USD (usage `/api/v1/key` 4.785582 → 4.871782; incluye sonda de $0.005 y 8 tomas; generación $0.0812).

## Declaración común

- **Originalidad:** 100 % obra original generada por IA a partir de prompts propios en inglés escritos para este proyecto (`audio_prompts.json`). **No** se usaron samples, librerías, música ni SFX de terceros (ni CC0, ni Kenney/Pixabay/Freesound, ni material de Koei/GK2 ni de ninguna franquicia). No se hizo *style transfer* ni referencia a obras protegidas.
- **Licencia:** obra original del proyecto GK2F/TSB-2; uso libre dentro del proyecto conforme a los términos aplicables de OpenRouter y del proveedor del modelo (ByteDance Seed). No se han encontrado restricciones de atribución obligatoria; se conserva esta procedencia y el prompt de cada archivo como trazabilidad.
- **Voces/música:** prompts con `no voices` y sin música de fondo; los 6 SFX de multitud llevan literalmente `no voices, no music`; trompeta/corneta son instrumento solista (`no voices, no speech, no background music, no drums, no other instruments`). Revisión por espectrograma en `audio_spectrograms/`; sin formantes de voz ni pistas musicales.
- **Clave:** la clave de OpenRouter se leyó en ejecución desde `C:\Users\horac\.ohmygame\provider-keys.json` (campo `openrouter`); no se imprime, no está en este archivo ni en ninguna evidencia, y no se versiona.
- **Aprobación:** ninguno de los 8 archivos está aprobado todavía; todos `approved:false` hasta que el usuario los escuche y apruebe el lote.

## Procedencia por archivo

### 1. `cavalry_charge_loop.ogg`
- **Ruta:** `content/tsb/art/audio/sfx/cavalry_charge_loop.ogg` · **Uso:** N3, loop de carga de caballería (multitud) · 7.150 s · loop · −14.0 LUFS · 121 688 bytes
- **SHA-256:** `ca01a5ebf0d102620dc372a5a93814c9b3ca80ccfa5020d51d26fb2f869143f3`
- **Generado:** 2026-12-29T23:34:59Z · 1 toma · coste asignado $0.02002
- **Prompt:** "8-second seamless loop. Dense medieval cavalry charge: hundreds of warhorses galloping hard together at full speed across dry earth and grass, thunderous overlapping hoofbeats, jingling bridles, creaking leather saddles, rattling chainmail and harness, heavy breathing of many horses, the deep rumble of a large mounted host charging as one. Recorded outdoors on a battlefield, wide stereo field, full, dense and continuous with no gaps or pauses. no voices, no music"
- **Licencia/procedencia:** original IA (Seed Audio 1.5 vía OpenRouter) → ffmpeg (crossfade-wrap 7.15 s / 0.5 s, ebur128, libvorbis). Sin terceros. Pendiente de aprobación.

### 2. `infantry_march_loop.ogg`
- **Ruta:** `content/tsb/art/audio/sfx/infantry_march_loop.ogg` · **Uso:** N3, loop de marcha de infantería (multitud) · 7.050 s · loop · −14.1 LUFS · 121 565 bytes
- **SHA-256:** `9bd1774d852f292f16693391fc84722cab754cf31416af718e537440f156db9f`
- **Generado:** 2026-12-29T23:35:26Z · 1 toma · coste asignado $0.02002
- **Prompt:** "8-second seamless loop. A large medieval infantry army marching in step: hundreds of boots and leather shoes striking packed earth, rhythmic dense tramp of many soldiers, heavy armor and chainmail jingling, shields and spear shafts rattling, creaking leather straps, a massive host on the move together. Recorded outdoors, wide stereo field, continuous, dense and steady with no gaps or pauses. no voices, no music"
- **Licencia/procedencia:** original IA (Seed Audio 1.5 vía OpenRouter) → ffmpeg (crossfade-wrap 7.05 s / 0.4 s, ebur128, libvorbis). Sin terceros. Pendiente de aprobación.

### 3. `arrow_volley.ogg`
- **Ruta:** `content/tsb/art/audio/sfx/arrow_volley.ogg` · **Uso:** N3, one-shot de volea masiva de flechas · 2.000 s · one-shot · −14.2 LUFS · 37 806 bytes
- **SHA-256:** `00ae991b132d4de4648efecb7c9dee0e6bb6c667ee70bea5c862a0857a8ec2d1`
- **Generado:** 2026-12-29T23:35:39Z · 1 toma · coste asignado $0.00500
- **Prompt:** "A massive volley of medieval arrows: hundreds of bowstrings releasing together with a sharp heavy twang, then a dense swarm of arrows whistling and rushing through the air, feathered shafts hissing in flight. One clear volley, sharp launch followed by a long rush of flight, about two seconds, outdoor battlefield, wide stereo. no voices, no music"
- **Licencia/procedencia:** original IA (Seed Audio 1.5 vía OpenRouter) → ffmpeg (trim ≤ −48 dB, fades 4/30 ms, ebur128, libvorbis). Sin terceros. Pendiente de aprobación.

### 4. `arrow_impact.ogg`
- **Ruta:** `content/tsb/art/audio/sfx/arrow_impact.ogg` · **Uso:** N3, one-shot de lluvia de flechas sobre escudos/tierra · 2.455 s · one-shot · −14.2 LUFS · 47 474 bytes
- **SHA-256:** `47b52afb58725817fb7fd33c403da581b1829b922e749667e961b4b31c1df111`
- **Generado:** 2026-12-29T23:35:54Z · 1 toma · coste asignado $0.00621
- **Prompt:** "A dense rain of medieval arrows hitting home: hundreds of iron arrowheads striking wooden shields and packed earth, sharp thuds, wooden clacks, rattling and snapping shafts, several glancing off metal armor, debris settling. About two and a half seconds, outdoor battlefield, wide stereo. no voices, no music"
- **Licencia/procedencia:** original IA (Seed Audio 1.5 vía OpenRouter) → ffmpeg (trim, fades, ebur128, libvorbis). Sin terceros. Pendiente de aprobación.

### 5. `melee.ogg`
- **Ruta:** `content/tsb/art/audio/sfx/melee.ogg` · **Uso:** N3, one-shot de melee (acero de muchos hombres) · 2.950 s · one-shot · −14.1 LUFS · 49 110 bytes
- **SHA-256:** `1e6674a06cc5e8dcea2a8c5ab6cfb4ebfcec0ce11d49b9ba1cc8f1103857b9b6`
- **Generado:** 2026-12-29T23:36:09Z · 1 toma · coste asignado $0.00751
- **Prompt:** "Close combat of many medieval soldiers: a chaotic dense clash of steel swords and axes against shields and armor, ringing metal, heavy blows, wooden shield impacts, scraping blades, relentless overlapping fighting with no pauses. About three seconds, gritty realistic sound, wide stereo. no voices, no music"
- **Licencia/procedencia:** original IA (Seed Audio 1.5 vía OpenRouter) → ffmpeg (trim, fades, ebur128, libvorbis). Sin terceros. Pendiente de aprobación.

### 6. `rout.ogg`
- **Ruta:** `content/tsb/art/audio/sfx/rout.ogg` · **Uso:** N3, one-shot de desbandada (opcional) · 2.950 s · one-shot · −14.0 LUFS · 52 661 bytes
- **SHA-256:** `833650d0d7e13e988baee827efc21dc5b8cf15c45b9d83363777bf0efbb826c0`
- **Generado:** 2026-12-29T23:36:26Z · 1 toma · coste asignado $0.00751
- **Prompt:** "Medieval army breaking and fleeing in rout: a sudden chaotic surge of hundreds of panicked footsteps running through dirt and grass, dropped shields and weapons clattering, armor jingling, tattered banners flapping, horses bolting, dust and chaos. About three seconds, outdoor battlefield, wide stereo. no voices, no music"
- **Licencia/procedencia:** original IA (Seed Audio 1.5 vía OpenRouter) → ffmpeg (trim, fades, ebur128, libvorbis). Sin terceros. Pendiente de aprobación.

### 7. `victory_trumpet.ogg`
- **Ruta:** `content/tsb/art/audio/sfx/victory_trumpet.ogg` · **Uso:** N1, one-shot de victoria (fanfarria medieval, SFX global de UI) · 2.755 s · one-shot · −14.0 LUFS · 45 241 bytes
- **SHA-256:** `8ccdd4e9fa263565f52ea253bb9df0e17d3bcdec14c23cbcbd74b04420b572a2`
- **Generado:** 2026-12-29T23:36:41Z · 1 toma · coste asignado $0.00743
- **Prompt:** "A clear medieval victory fanfare played on a single natural brass trumpet: bright brassy tone, triumphant rising three-note call holding a long final note, slight natural hall echo, sharp attack, 14th-century heraldic style, about three seconds. Solo brass trumpet only, no voices, no speech, no background music, no drums, no other instruments."
- **Nota de prompt:** el asset es una llamada de metal solista; se usa `no background music` en lugar de `no music` literal para no anular la fanfarria (ver `audio_report.md` §10).
- **Licencia/procedencia:** original IA (Seed Audio 1.5 vía OpenRouter) → ffmpeg (trim, fades, ebur128, libvorbis). Sin terceros. Pendiente de aprobación.

### 8. `retreat_horn.ogg`
- **Ruta:** `content/tsb/art/audio/sfx/retreat_horn.ogg` · **Uso:** retirada, one-shot de corneta/llamado de retirada · 2.933 s · one-shot · −14.0 LUFS · 46 486 bytes
- **SHA-256:** `d314dc7f83f2c756fd6c55f387bba6f9f34788c9dfd5960c31b6f25f105cf58b`
- **Generado:** 2026-12-29T23:36:55Z · 1 toma · coste asignado $0.00751
- **Prompt:** "A medieval retreat signal on a single brass war horn: urgent low brassy call, two short descending notes followed by a long held note, breathy natural horn tone with a slight echo, 14th-century heraldic style, about three seconds. Solo horn only, no voices, no speech, no background music, no drums, no other instruments."
- **Nota de prompt:** igual que `victory_trumpet` (llamada de metal solista; `no background music` en vez de `no music` literal).
- **Licencia/procedencia:** original IA (Seed Audio 1.5 vía OpenRouter) → ffmpeg (trim, fades, ebur128, libvorbis). Sin terceros. Pendiente de aprobación.

## Comprobaciones de originalidad/no-Koei

- Prompts propios en inglés; ninguna mención a Koei, GK2, Romance of the Three Kingdoms, franquicias, artistas vivos ni obras protegidas.
- Sin descargas de audio de terceros (no hay archivos CC0 ni librerías en `content/tsb/art/audio/`; solo los 8 OGG + sus `.ogg.import`).
- Evidencias de generación: `audio_generation_ledger.json` (bytes crudos, content-type, created_utc, usage) y `audio_prompts.json`.
