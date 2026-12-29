# Auditoría de arte — Fase R3 (militar y batallas)

**Fecha:** 2026-12-29 (America/Mexico_City) · **Directiva:** transferencia primero (ahorro); sin generación OMG salvo hueco imprescindible.
**Origen:** `C:\Proyectos\TSB\sovereigns-blood` (commit `b9edaf6`, tag `fase-5b`), solo lectura. **Destino:** `C:\Proyectos\gk2f\content\tsb\art\`.
**Decisión global:** los 264 assets necesarios existen en TSB y se transfieren literalmente (copia byte a byte, SHA-256 origen = destino). No hubo placeholders planos ni generación con OMG en R3.

## Tabla asset → decisión → coste

| Conjunto | Assets | Decisión | Motivo | Coste |
|---|---|---|---|---|
| Sprites de unidades (17 × [3 marcha + 2 idle + 4 ataque + 2 impacto + 2 muerte], 7 unidades con 2 frames extra de ataque) | 235 PNG 64×64 | **Transferido** | Arte original TSB ya producido; se usa solo en el tablero N3 (marcha/idle/ataque/muerte; los 34 frames `impact` no se cargan); los paneles Reclutar/Ejércitos/Atacar son texto | 0 (sin generación) |
| Proyectiles (flecha, piedra, virote) | 3 PNG 256×256 | **Transferido** | Arte de proyectiles de TSB; transferido y registrado; ningún `.gd` los carga en R3 (no se renderizan) | 0 |
| Tiles del campo de batalla N3 (pastizal, pastizal_arbustos, pradera, río, puente, puente_villa, colina, bosque, montaña, villa, villa_calle, camino) | 12 PNG 512×512 | **Transferido** | Los 12 mosaicos originales de TSB; la malla N3 de 4×3 usa 9 tipos distintos; río, montaña y puente_villa quedan en el set sin colocar (río y montaña son no pasables) | 0 |
| Retratos de soberanos (14 facciones de 1337: Francia, Inglaterra, HRE, Bohemia, Hungría, Castilla, Aragón, Polonia, Escocia, Papado, Granada, Mamelucos, Horda de Oro, Bizancio) | 14 PNG 256×256 | **Transferido** | Retratos originales TSB de los gobernantes en 1337; en R3 solo se pinta el de Francia en el mapa (sustituye el placeholder «FV»); los 14 están transferidos y registrados | 0 |
| Generados con OMG en R3 | 0 | **No generado** | No hubo huecos imprescindibles | 0 |
| Placeholders planos en R3 | 0 | **No usados** | Todo el arte necesario estaba en TSB | 0 |

## Detalle de unidades (sprites asignados)

| Unidad TSB | Nombre | Frames | Marcha | Combate |
|---|---|---|---|---|
| `militia_spearman` | Milicia de lanza | 13 | 3 | 10 |
| `scottish_schiltron` | Piquero escocés (schiltron) | 13 | 3 | 10 |
| `crossbowmen` | Ballesteros | 15 | 3 | 12 |
| `longbowman` | Arquero largo | 15 | 3 | 12 |
| `mounted_sergeants` | Sargentos a caballo | 13 | 3 | 10 |
| `men_at_arms` | Hombres de armas | 13 | 3 | 10 |
| `light_horseman` | Jinete (caballería ligera) | 13 | 3 | 10 |
| `steppe_cavalry` | Caballería de estepa | 15 | 3 | 12 |
| `almogavar` | Almogávar | 13 | 3 | 10 |
| `mamluk` | Mameluco | 13 | 3 | 10 |
| `swiss_pikeman` | Piquero suizo/alemán | 13 | 3 | 10 |
| `dismounted_men_at_arms` | Hombre de armas a pie | 13 | 3 | 10 |
| `bombarda` | Bombarda | 15 | 3 | 12 |
| `arquebusier` | Arcabucero | 15 | 3 | 12 |
| `hussite_war_wagon` | Carro bélico húsita | 15 | 3 | 12 |
| `janissary` | Jenízaro | 15 | 3 | 12 |
| `teutonic_knights` | Caballeros teutónicos | 13 | 3 | 10 |

## Comprobaciones

- **Integridad:** `content/tsb/art/manifest.json` → `transferred` (264 entradas) con `source_path`, `source_sha256`, `sha256`, `bytes`, `width`, `height`, `author` «TSB original (KIMI)» y `transfer` «copia literal desde TSB, sin recomprimir ni retocar». El harness R3 verifica 264/264 SHA-256 y dimensiones.
- **Origen TSB:** inventario y `.git` anidado sin tocar (ver `c10_tsb_integrity_check.txt`); no se escribió ni se hizo `git init` en TSB.
- **OMG:** en R3 no se llamó a `gen_image` ni a otros generadores; `omg jobs` de cierre muestra 14 `gen_image` de R2 (sin altas en R3) y los `godot_run`/consultas de R3. `omg models` no cambia. No hay `art_previews/` nuevas de R3 porque no hubo generación que aprobar.
- **Originalidad:** los 264 assets son arte original del proyecto TSB (autoría KIMI según el GDD TSB-2 §2); cero referencias o bytes de Koei/GK2; no se leyó ni copió REA.
- **Uso real en el juego (sin sobredeclaración):** retrato del soberano de Francia en el panel del gobernante (mapa); sprites de marcha/idle/ataque/muerte en el tablero N3 (los 34 frames `impact` no se cargan); 9 tipos de tile en la malla N3 (río, montaña y puente_villa no se colocan); los 3 proyectiles no se renderizan (ningún `.gd` los carga); los paneles de Reclutar/Ejércitos/Atacar son texto y no muestran sprites; los 14 retratos están registrados pero solo se pinta el de Francia.
- **Transferido ≠ renderizado:** los 264 assets están transferidos y registrados en el manifiesto; el uso en pantalla es el descrito. La regla de arte de R3 (solo transferido o plano, 0 generación OMG) se cumple sin placeholders planos en las pantallas militares.
