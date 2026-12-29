# Prompt DSH — TSB/GK2F: Intro cinemática de la Guerra de los Cien Años (videos)
**Versión:** 1.4  **Fecha:** 2026-12-29  **Estado:** encargo activo, aprobación por preview
**Cambio v1.1:** prioridad absoluta a bajo costo con calidad media/baja (directiva del
usuario). Nuevo modelo principal `bytedance/seedance-1-5-pro` a 480p sin audio.
**Cambio v1.2/v1.3:** post-producción con ffmpeg incluida como responsabilidad de DSH
(el usuario aclaró que DSH realiza TODO, incluida la edición del video). Los videos se
normalizan/encadenan con ffmpeg dentro del propio encargo; solo si ffmpeg no está
disponible en el entorno de DSH se entregan los MP4 crudos y se le indica al usuario
los comandos exactos para su laptop (Windows 11, ya tiene ffmpeg instalado).
**Cambio v1.4:** IMPORTANTE — los modelos de video NO aparecen en el selector de
modelos de DSH (ese diálogo lista modelos de chat/completions). El usuario verificó que
con su clave solo aparecen `bytedance-seed/seed-2-1-turbo`, `seed-2.0-lite` y
`seed-2.0-mini` (esos son LLMs de texto/imagen, NO video). DSH debe invocar el endpoint
dedicado de video por HTTP con la misma clave: catalogo en
`GET https://openrouter.ai/api/v1/videos/models` y generación asíncrona en
`POST https://openrouter.ai/api/v1/videos`. Se corrige el endpoint de generación
(antes se indicó `/api/v1/videos/generations`; el correcto es `/api/v1/videos`).

---

## 1. Objetivo

Generar la secuencia de introducción del juego al estilo de la intro de GK2 (video
cinematográfico que narra el origen): **3 videos de máx. 8 segundos cada uno** que
cuentan el origen de la Guerra de los Cien Años y culminan en el llamado al jugador.

Pipeline en **tres pasos**, los dos primeros vía **OpenRouter** (la clave NUNCA se
commitea; ya vive en el entorno de DSH):

1. **Fotogramas base (imagen):** modelo `google/gemini-3.1-flash-image` — el mismo
   que OMG usó para los retratos de corte. Genera 1 keyframe estático por acto.
2. **Animación (video):** modelo de video vía API de video de OpenRouter
   (recomendación en §4). Modo imagen-a-video: el keyframe del paso 1 es el primer
   fotograma (`frame_images`) y los retratos/escudos TSB van como referencias
   (`input_references`).
3. **Post-producción con ffmpeg (§8.1):** DSH normaliza, encadena y valida los MP4
   localmente; entrega los videos finales listos para preview.

Parámetros fijos de los 3 videos: **16:9, 8 s, 720p o 1080p, sin audio** (la música
CC0 se agrega en Godot), sin texto ni marcas de agua.

---

## 2. Arte de referencia a usar del repo (ya aprobado)

| Asset | Ruta en el repo gk2f | Uso |
|---|---|---|
| Retrato soberano Inglaterra | `assets/portraits/` (256×256, escudo tres leopardos) | Ancla de estilo en los 3 videos + referencia acto 1 |
| Retrato soberano Francia | `assets/portraits/` (flor de lis dorada) | Referencia acto 1 |
| Escudos heráldicos | `assets/portraits/` / `assets/heraldry/` | Referencias actos 1 y 3 |
| Sprite arquero inglés | `assets/sprites/units/` (3 cuadros marcha) | Referencia de vestuario acto 2 |
| Sprite caballero francés | `assets/sprites/units/` | Referencia de armadura acto 2 |
| Tiles campo de batalla N3 | `assets/tiles/` (río/puente/villa) | Referencia de terreno acto 2 |
| Retratos de corte (pool R4) | `assets/portraits/court/` | Fondo acto 3 (opcional) |

Regla de oro de coherencia: el **mismo** retrato soberano (Inglaterra) se adjunta
como referencia en los 3 videos para unificar paleta, pincelada y rostros.

---

## 3. Paso 1 — Keyframes con `google/gemini-3.1-flash-image`

Generar 1 imagen 1K por acto con este prompt (inglés) + las referencias de la §2 +
la frase final `Static cinematic keyframe, no motion blur.`:

```
Cinematic medieval oil-painting style, 14th century France and England, muted earthy
palette of ochre, deep crimson, slate blue and charcoal, dramatic chiaroscuro lighting,
painterly brush texture like a medieval illuminated manuscript come to life, film grain,
historically accurate armor and heraldry, epic and solemn mood, no text, no captions,
no watermark, no modern objects.
```

- Acto 1 (adjuntar retrato Inglaterra + escudo Inglaterra + retrato/escudo Francia):
  composición de sala de consejo, el rey inglés de pie desenvainando la espada ante un
  gran mapa de Francia con estandartes flor de lis; al fondo la silueta de la corte
  francesa y dos coronas enfrentadas. Push-in lento.
- Acto 2 (adjuntar sprites arquero/caballero + tile N3): campo de batalla al amanecer,
  línea de arqueros ingleses lanzando la volea, flechas arqueándose en cielo tormentoso,
  caballería francesa cargando en el lodo, humo de cañón, cuervos. Plano panorámico.
- Acto 3 (adjuntar retrato/escudo de la facción del jugador): campo quemado al anochecer,
  un soberano joven camina hacia cámara alzando un estandarte de guerra, hogueras
  encendiéndose tras él. Dolly forward con leve crane up.

Redimensionar resultado a **854×480** (Lanczos) para usarlo como primer fotograma a la
resolución de salida. Guardar en `assets/video/intro/keyframes/`.

---

## 4. Paso 2 — Video con OpenRouter (bajo costo / calidad media-baja)

### 4.0 Diagnóstico previo (obligatorio, antes de gastar)

1. **NO buscar el modelo en el selector de modelos de DSH** — ese diálogo solo lista
   modelos de chat/completions y jamás mostrará modelos de video (verificado por el
   usuario el 2026-12-29: con su clave solo aparecen `bytedance-seed/seed-2-1-turbo`,
   `seed-2.0-lite` y `seed-2.0-mini`, que son LLMs de texto/imagen, NO video).
2. Consultar el catálogo dedicado de video con la clave del entorno:
   ```
   curl -H "Authorization: Bearer $OPENROUTER_API_KEY" https://openrouter.ai/api/v1/videos/models
   ```
   Verificar que el modelo elegido existe y reportar sus `supported_durations`,
   `supported_resolutions`, `supported_frame_images` y precio por SKU. Consultar
   también `GET /api/v1/key` para confirmar créditos/límites de la clave.
3. La generación de video en OpenRouter es **asíncrona y usa un endpoint dedicado**:
   `POST /api/v1/videos` (NO `/api/v1/chat/completions`, que rechaza modelos de video,
   y NO `/api/v1/videos/generations`). Devuelve `id` + `polling_url`; se hace polling
   cada 30 s hasta `status: completed` y se descarga desde `unsigned_urls[0]`.

### 4.1 Modelos candidatos (elegir el más barato que cumpla los filtros)

Filtros obligatorios: `supported_frame_images` incluye `first_frame`, resolución 480p
soportada, clip de 8 s soportado (o 4/6 s, completando con fade en post), precio mínimo.

| Orden | Modelo | Resolución | ~Precio | Notas |
|---|---|---|---|---|
| 1 | `bytedance/seedance-1-5-pro` | 480p sin audio | ~$0.0115/seg (~$0.09/video) | 4–12 s, primer+último frame; el más barato del catálogo |
| 2 | `x-ai/grok-imagine-video-1.5-lite` | 480p | $0.02/seg (~$0.16/video) | 1–15 s, primer frame; genera audio — no usarlo |
| 3 | `google/veo-3.1-lite` | 720p sin audio | $0.03/seg (~$0.24/video) | 4/6/8 s exactos, mejor adherencia a cámara; modelo del cookbook oficial |
| 4 | `minimax/hailuo-3` | 480p | ~$0.05/seg | Solo si los anteriores fallan por routing/cuota |

El keyframe del paso 1 ya incorpora estilo, paleta y heráldica TSB (generado con las
referencias adjuntas), así que el modelo de video solo anima la pintura: no pagar por
modelos con referencias múltiples. Si ninguno de los 4 está disponible para la clave,
listar en el reporte los modelos de video que sí aparezcan ordenados por precio y
esperar decisión del usuario. NO gastar en modelos >$0.05/seg sin autorización explícita.

### 4.2 Solicitud (ejemplo con el modelo principal)

```
POST https://openrouter.ai/api/v1/videos
{
  "model": "bytedance/seedance-1-5-pro",
  "prompt": "<bloque de estilo + escena del acto>",
  "frame_images": [
    {"type": "image_url", "image_url": {"url": "<keyframe del acto>"}, "frame_type": "first_frame"}
  ],
  "size": "854x480",
  "seconds": "8"
}
```

Si el modelo rechaza algún valor, el 400 devuelve los valores soportados: ajustar
según `/api/v1/videos/models` y reintentar.

Generar **3 tomas por acto** si el presupuesto lo permite (mínimo 2) y conservar la
mejor según §6.

---

## 5. Prompts de video (bloque de estilo + escena)

Pegar el bloque de estilo (el mismo del §3) al inicio de CADA prompt, verbatim.

**Acto 1 — `intro_01_dos_coronas.mp4`:**
```
Slow cinematic push-in through a dark medieval war council hall lit by candles. The
English king (match the reference portrait: crowned, stern face, dark hair and beard,
deep crimson robe, three-leopard heraldry on his surcoat) rises from his throne and
draws his sword, pointing it toward a great painted map of France where golden
fleur-de-lis banners are planted. At the far end of the hall, the ghostly candlelit
silhouette of the French court with a golden crown floating above them. Embers and dust
drift through shafts of light. Final beat: the two crowns — one English, one French —
face each other in the air as the light dims.
```

**Acto 2 — `intro_02_acero_y_ceniza.mp4`:**
```
Epic wide shot of a muddy battlefield at dawn, 1346: a line of English longbowmen
(match reference: green and brown livery, kettle helmets) loose a single massed volley;
hundreds of arrows arc into a stormy slate-blue sky. French knights in full plate
(match reference armor) charge through the mud toward camera, blue surcoats with golden
fleur-de-lis, banners snapping. Smoke from early cannon drifts across the field, crows
circle. Slow lateral tracking shot from left to right. Final beat: the image darkens to
grey as fine ash begins to fall like snow — the shadow of the coming plague.
```

**Acto 3 — `intro_03_llamado_del_destino.mp4`:**
```
A scorched field at dusk: broken lances, torn banners of both kingdoms, ravens taking
flight. Exhausted soldiers of two realms kneel in the mud among wisps of smoke. From
behind the smoke, a young sovereign (match the reference portrait and heraldic shield)
walks toward camera carrying a raised war banner; one by one, torches and campfires
ignite behind them lighting an army rising to its feet. Slow dolly forward with a slight
crane up. Final beat: the sovereign raises the banner high, the frame blooms to gold,
then fades to black.
```

Prompt alternativo del acto 3 (solo si la intro narra la guerra hasta 1453): reemplazar
la escena por Juana de Arco — mujer joven en armadura de acero sencilla, cabello corto
oscuro, alzando un estandarte con flor de lis en un campo en ruinas, caballeros
levantándose tras ella, cielo pasando de rojo sangre a dorado. (Usar retrato/escudo de
Francia como referencia.)

---

## 6. Criterios de aceptación (rechazar toma y regenerar si)

- Duración ≤ 8 s, 16:9, MP4 H.264, sin audio, sin texto/subtítulos/marca de agua.
- Resolución de salida 854×480 (media/baja aceptada); el keyframe puede ser 480p.
- Heráldica correcta: tres leopardos = Inglaterra; flor de lis dorada = Francia.
- Rostros fieles a los retratos TSB de referencia (sin deriva entre actos).
- Paleta y pincelada coherentes entre los 3 videos (mismo ancla).
- Sin artefactos: manos deformes, escudos corruptos, flotillas de texto inventadas.

## 7. Entregables y manifest

- Keyframes: `assets/video/intro/keyframes/intro_0{1,2,3}_keyframe.png` (854×480).
- Videos por acto (normalizados, sin audio): `assets/video/intro/intro_01_dos_coronas.mp4`,
  `intro_02_acero_y_ceniza.mp4`, `intro_03_llamado_del_destino.mp4`.
- Secuencia completa: `assets/video/intro/intro_completa.mp4` (≈23.2 s, fades incluidos).
- Frames de control: `assets/video/intro/check_f1_acto{1,2,3}.png` para el preview.
- Registrar keyframes, videos y secuencia completa en el manifest de arte con SHA-256,
  prompt usado, modelo y parámetros; **`approved: false` hasta preview del usuario**
  (mismo flujo que retratos y música CC0). Reportar costo real de la corrida (API +
  tomas descartadas).

## 8. Integración Godot (referencia, no implementar en este encargo)

- `VideoStreamPlayer` encadenando los 3 MP4 con fade negro de 0.4 s entre actos.
- Títulos de acto como texto (Liberation Serif, dorado `#C9A227`, banda negra 40 %):
  p. ej. «1337 — Las Dos Coronas». Los títulos NO van quemados en el video.
- Audio: pista CC0 ya aprobada, cortada a ~25 s con fundido de salida.
- Skip con cualquier tecla/clic (paridad con intro de GK2).

## 8.1 Post-producción con ffmpeg — responsabilidad de DSH (Paso 3 del pipeline)

DSH realiza TODA la post-producción. El usuario solo recibe los MP4 finales para preview.

1. **Verificar ffmpeg:** ejecutar `ffmpeg -version`. Si no está en el PATH, instalar el
   build estático para el SO del entorno (Windows: build de gyan.dev, descomprimir en
   `tools/ffmpeg/` del workspace — NUNCA commitear el binario) y usar la ruta absoluta.
   Si no es posible instalarlo, saltar al plan de contingencia del punto 6.
2. **Normalizar cada toma elegida** (recortar a 8 s, escalar a 854×480, quitar audio,
   H.264 con faststart para Godot):
   ```
   ffmpeg -i toma01.mp4 -t 8 -vf "scale=854:480" -an -c:v libx264 -preset slow -crf 23 -pix_fmt yuv420p -movflags +faststart intro_01_dos_coronas.mp4
   ```
   Repetir para los actos 2 y 3 con sus nombres exactos.
3. **Encadenar los 3 actos** con fade negro de 0.4 s entre ellos (los 3 deben tener las
   mismas dimensiones y fps — por eso el punto 2 es previo obligatorio):
   ```
   ffmpeg -i intro_01_dos_coronas.mp4 -i intro_02_acero_y_ceniza.mp4 -i intro_03_llamado_del_destino.mp4 -filter_complex "[0:v][1:v]xfade=transition=fade:duration=0.4:offset=7.6[v1];[v1][2:v]xfade=transition=fade:duration=0.4:offset=15.2[v]" -map "[v]" -an -c:v libx264 -preset slow -crf 23 -pix_fmt yuv420p -movflags +faststart intro_completa.mp4
   ```
   (offsets: primer fade a 7.6 s = 8 − 0.4; el clip combinado mide 15.6 s, segundo fade a 15.2 s.)
4. **QA con ffprobe** sobre los 4 entregables (3 actos + intro_completa): duración
   (≤ 8 s c/u; completa ≈ 23.2 s), resolución 854×480, fps constante, **cero streams
   de audio**. Comando:
   ```
   ffprobe -v error -show_entries format=duration -show_entries stream=codec_type,width,height,r_frame_rate -of default=noprint_wrappers=1 intro_completa.mp4
   ```
5. **Extraer el primer fotograma** de cada acto para el preview del usuario y guardarlo
   junto a los videos:
   ```
   ffmpeg -i intro_01_dos_coronas.mp4 -frames:v 1 check_f1_acto1.png
   ```
6. **Contingencia (solo si no hay ffmpeg en el entorno):** entregar los MP4 crudos del
   modelo y estos mismos comandos en el reporte para que el usuario los ejecute en su
   laptop (Windows 11, ffmpeg ya instalado), indicándolo explícitamente en el reporte.

Los títulos de acto y el audio CC0 NO se queman en el video: van como texto y pista
desde Godot (sección 8). No generar audio con el modelo; `generate_audio: false` siempre.

## 9. Reglas inmutables del proyecto

100 % original (jamás material de Koei/GK2); arte con manifest + aprobación por
preview; directiva de ahorro (priorizar tiers baratos: Veo Lite 720p, tomas mínimas
por acto); clave OpenRouter solo en entorno, nunca en el repo; TSB original en
`C:\Proyectos\TSB` es solo lectura; no tocar código del juego en este encargo.
