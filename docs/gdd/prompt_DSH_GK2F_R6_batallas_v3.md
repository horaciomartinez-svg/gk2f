# Prompt DSH — TSB/GK2F: R6 — Batallas N3/N1 completas (paridad GK2) + audio + VFX + retratos
**Versión:** 3.0  **Fecha:** 2026-12-29  **Estado:** referencia única de R6 para DSH
**Supersede:** a `prompt_DSH_GK2F_R6_batallas_v2.md` (lo absorbe todo) y a
`prompt_DSH_GK2F_R6_audio_batallas_v1.md`.
**Decisiones del usuario (2026-12-29):**
- Conquista total: los vasallos se **LIBERAN** (decisión final; coincide con el
  default `CONQUERED_VASSALS="liberar"` del prompt de R5 — dejar el conmutador).
- Cableado UI de los 140 retratos de corte: **APROBADO para R6** — todo personaje del
  juego (corte, generales, hijos, etc.) muestra un retrato del pool.
- Paridad GK2 confirmada: general por ejército con heridas; batallones de 200
  miembros con contador visible en N3; retirada con huida del campo; ventaja por
  calidad del general; trompeta de victoria en N1.

> Nota de alcance: este documento AMPLÍA el §4 de R5 (refinamiento N3). La mecánica
> completa de batallas se implementa en **R6**; R5 conserva solo la calibración
> económica/de combate.

---

## 1. Campo de batalla 2.5D (movimiento estilo GK2)

- **Dos ejes de movimiento libre:** X = avance/retroceso; Y = **arriba/abajo en el
  campo** (profundidad simulada). Movimiento en **8 direcciones** — el campo N3 NO es
  de carriles (paridad GK2).
- **Movimiento natural:** velocidades por tipo (caballería > infantería > arqueros)
  con aceleración/desaceleración suave; **prohibido** salto instantáneo o ajuste a
  rejilla visible.
- **Cohesión de batallón:** sprites de un batallón en formación cohesiva (siguen al
  líder con separación mínima); recomposición tras bajas sin superposición; batallones
  distintos no se solapan (empuje suave).

## 2. Batallones de 200 miembros con contador visible (paridad GK2)

- **Cada batallón = 200 miembros.** Los 200 se materializan en la salud del batallón:
  el sprite representa a los 200 y sus bajas reducen el número.
- **En N3, sobre/ junto a cada sprite se muestra SIEMPRE el número de miembros vivos
  del batallón** (p. ej. «184»), legible a resolución de juego, sin tapar el sprite.
- **Cada vez que un batallón recibe daño, el número se actualiza en el momento del
  impacto** (sincronizado con el SFX/VFX de impacto). Un tick breve o cambio de color
  en el número ayuda a leer el daño (opcional, sobrio).
- El número nunca muestra más de 200 ni menos de 0; al llegar a 0 el batallón muere
  (animación de muerte existente).

## 3. Generales (paridad GK2)

- **Un general por ejército.** Cada ejército del mapa tiene asignado un general con
  atributos (fuerza/inteligencia/etc. según el modelo de datos del juego).
- **Heridas en batalla:** el general puede resultar **herido** en combate; la herida
  **reduce sus puntos de salud y sus habilidades** de forma acumulativa hasta
  recuperarse (recuperación por tiempo según GDD; si no existe, definirla: p. ej.
  N meses para recuperar X puntos, documentar en el reporte).
- **Ventaja por calidad:** un ejército con general de altas calificaciones obtiene
  **bonificaciones medibles** contra uno de menores (aplicar en los cálculos de
  batalla ya existentes: modificar hit/daño/moral según delta de stats; documentar
  la fórmula exacta y sus límites, p. ej. tope ±20 %).
- El general herido se refleja en su retrato/panel si el UI lo permite (texto de
  estado «herido» mínimo).

## 4. Retirada de batalla (paridad GK2)

- Opción de **retirada** disponible para el jugador (y usable por la IA en condiciones
  de derrota clara).
- Retirar **no es instantáneo:** el batallón/ejército debe **huir con éxito del campo**
  (llegar al borde de salida propio) mientras el enemigo puede perseguir y causar
  bajas por la espalda. Si lo alcanzan antes de salir, la retirada falla y siguen
  combatiendo.
- Consecuencias documentadas: bajas sufridas durante la huida, moral/prestigio
  según GDD (si no existe, proponer y documentar).

## 5. Obstáculos y navegación

- Tiles N3 existentes (**río, puente, villa**) = obstáculos reales: el río solo se
  cruza por el **puente**; villa/muros/vegetación se rodean.
- Navegación por grid/navmesh con pathfinding (A* o flow field) por batallón,
  recálculo al cambiar objetivo/obstáculos; deslizamiento a lo largo de obstáculos
  (sin quedarse pegado a paredes).

## 6. Bloqueo frontal y melee (paridad GK2)

- Con enemigos **justo enfrente** (cono frontal corto) la unidad **no avanza**: queda
  en contacto. Salidas: desplazarse en Y para **flanquear**, retroceder o melee.
- Melee con las animaciones existentes (170 cuadros idle/ataque/impacto/muerte);
  bajas reducen el batallón (ver §2) y pueden romper la línea (rout/moral según GDD).

## 7. Animaciones y dirección

- Frames aprobados existentes; espejado horizontal para retroceso/mirar al enemigo;
  marcha vertical con la misma animación de marcha (convención estilo GK2);
  transiciones marcha→combate→muerte inmediatas y sin parpadeos.

## 8. Audio (batallón = multitud)

**SFX N3** (OGG 44.1 kHz, −14 LUFS; loops 4–8 s, one-shots 1–3 s): galope denso de
caballería, marcha de ejército de infantería, volea de flechas (lanzamiento masivo),
impacto de flechas (lluvia sobre escudos/tierra), melee (acero de muchos hombres),
rout opcional.
**SFX N1 (nuevo):** **trompeta de victoria** al obtener la victoria (one-shot
claro y reconocible, estilo fanfarria medieval; puede llevar eco leve).
**SFX retirada (nuevo, opcional):** corneta/llamado de retirada al ordenar la huida.

- Prompts en inglés con descriptor de multitud y coletilla obligatoria
  `no voices, no music`; si el asset es de individuo, capas 10–20 (offsets ±30 ms,
  pitch ±10 %, volumen ±3 dB).
- **Vía recomendada:** `bytedance-seed/seed-audio-1.5` vía `POST /api/v1/audio/speech`
  de OpenRouter (~$0.0025/s; set N3 <$0.50, N1 trivial). Verificar disponibilidad con
  `GET /api/v1/audio/speech/models` (NO en el selector de DSH). Alternativas:
  generación nativa de SFX de OMG, MCP de audio de juegos, o CC0 (Kenney/Pixabay/
  Freesound-CC0) con técnica de capas.
- **Integración Godot:** `AudioStreamPlayer2D` posicional por batallón; loops atados
  al movimiento (fade 0.2 s); polifonía máx. 8; pitch aleatorio 0.92–1.08; one-shots
  sincronizados con animaciones; trompeta de victoria como SFX global de UI.

## 9. VFX (Godot nativo)

- Polvo denso bajo caballería (menos en infantería) en movimiento.
- Estela de volea (0.5–0.8 s) sincronizada con su SFX; ráfaga de impacto con el SFX
  de impacto y con la **actualización del número de vivos (§2)**.
- `screenshake` 2–4 px / 0.15 s solo en cargas en contacto.
- Flash de acero de 1 frame al entrar en melee.
- FPS: caída <10 % en hardware modesto; todo desactivable en opciones.

## 10. Cableado UI de retratos de corte (APROBADO por el usuario)

- Todos los personajes del juego (corte, generales, hijos, gobernadores, etc.)
  muestran un **retrato del pool de 140** (`content/tsb/art/portraits/court/
  <faction>_<role>.png`), sustituyendo los placeholders de iniciales.
- Asignación **determinista** según (facción, rol/edad/sexo del personaje): mapear
  los roles del juego a los 10 roles del pool; si un personaje no encaja, usar el rol
  más cercano (documentar el mapeo en el reporte y en el GDD).
- El mapeo vive en datos (JSON), no hardcodeado en UI; los retratos se cargan desde
  el manifest (kind `court_portrait`, ya `approved:true`).

## 11. Aceptación de cierre (R6)

- Batallón con 200 miembros; el número visible baja en cada impacto y llega a 0 con
  la animación de muerte (test).
- General asignado por ejército; herida reduce salud/habilidades y la ventaja por
  stats se refleja en los resultados de batalla (test con dos generales de distinta
  calidad).
- Retirada: la unidad debe alcanzar el borde de salida; persecución causa bajas
  (test).
- Nadie cruza el río fuera del puente; bloqueo frontal y flanqueo funcionan (tests).
- Trompeta de victoria suena al ganar en N1; SFX de multitud presentes en N3.
- Todos los personajes con retrato del pool (revisión visual; sin placeholders de
  iniciales).
- VFX visibles; FPS sin caída >10 %; harness R1–R5 verde; tag y reporte de fase.

## 12. Reglas inmutables

100 % original/CC0 documentado (jamás Koei; REA intocable); SFX como
`kind: battle_sfx` en `content/tsb/art/manifest.json` con SHA-256, prompt/vía,
licencia y **`approved:false` hasta preview del usuario** (schema ampliado como con
`court_portrait`/`video_intro`); coste real reportado (audio sin superar ~$1 sin
autorización); TSB solo lectura; clave OpenRouter nunca commiteada; solo MCP ohmygame
para arte; **avisar antes cualquier desviación de modelo/parámetros/alcance**.
