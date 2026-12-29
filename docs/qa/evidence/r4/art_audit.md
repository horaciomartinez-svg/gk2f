# Auditoría de arte — Fase R4 (Familia, Diplomacia y Gobernadores)

**Fecha:** 2026-12-29 (America/Mexico_City) · **Directiva:** transferencia primero (ahorro); sin generación OMG salvo hueco imprescindible; placeholder plano como último recurso.
**Origen:** `C:\Proyectos\TSB\sovereigns-blood` (commit `b9edaf6`, tag `fase-5b`), solo lectura. **Destino:** `C:\Proyectos\gk2f\content\tsb\art\`.
**Decisión global:** **0 assets nuevos, 0 generación OMG en R4, 0 transferencias nuevas.** R4 reutiliza los **14 retratos TSB 256×256** ya transferidos en R3 (`manifest.transferred`, kind `ruler_portrait`) para gobernantes y casas; el resto de personajes (cónyuge, hijos, parientes, cortesanos, gobernadores y comandantes) no tienen retrato TSB y usan un **placeholder plano de iniciales** (panel con las iniciales del nombre, p. ej. «FV» para Felipe VI, «J» para Juana). Los 14 assets OMG de R2 (`manifest.assets`) siguen intactos; no hay `art_previews/` nuevas de R4 porque no hubo generación que aprobar.

## Necesidades de arte R4 → decisión → coste

| Necesidad | Decisión | Assets | Motivo | Coste |
|---|---|---|---|---|
| Retrato del soberano del jugador (mapa, panel de gobernante y pantalla de Familia) | **Transferido (R3)** | 1 de los 14 retratos TSB: `portraits/philippe_vi_de_valois.png` (Francia; los otros 13 para sus facciones) | Arte original TSB ya transferido en R3; misma imagen que usa el mapa desde R3 | 0 (sin generación) |
| Retratos de las 14 casas en Diplomacia (gobernantes de otras casas) | **Transferido (R3)** | 14 retratos TSB (`content/tsb/art/portraits/`, 256×256) | Arte original TSB; la pantalla de Diplomacia muestra el retrato del gobernante de cada casa con los 14 assets ya registrados | 0 |
| Cónyuge, hijos, parientes y cortesanos (árbol dinástico, matrimonio, educación, gobernadores/comandantes) | **Placeholder plano (último recurso)** | 0 archivos nuevos; iniciales en un panel de color de la UI (`UIStyle`) | No existe retrato TSB para estos personajes y generar 40+ retratos no es un hueco imprescindible; se documenta y se registra en `art_audit.md` como excepción permitida por §1.7.3 | 0 |
| Heredero tras la sucesión (nuevo gobernante) | **Placeholder plano (último recurso)** | 0 archivos nuevos; iniciales del nombre nuevo | El heredero no es uno de los 14 gobernantes históricos con retrato TSB; usar el retrato de otra casa sería incorrecto. El mapa y el árbol muestran iniciales del nuevo nombre y su Mando cambia; el cambio de retrato es visible (retrato TSB → iniciales) | 0 |
| Retrato del Consejero | **Reutilizado (R2)** | `advisor_economy.png` (OMG R2) solo en contextos de Economía | Se conserva `sync_advisor_portrait` (R2 harness); Familia/Diplomacia/Gobernadores usan el panel del Consejero sin retrato | 0 |
| Fondos, iconos y resto de la UI R4 | **Estilo UI existente** | 0 archivos nuevos | `UIStyle` (paneles, botones, colores) ya cubre las pantallas; no se requieren imágenes | 0 |
| Generados con OMG en R4 | **No generado** | 0 | No hubo huecos imprescindibles; directiva de ahorro | 0 |

## Comprobaciones

- **Manifiesto:** `content/tsb/art/manifest.json` → `transferred` sigue con **264** entradas (235 sprites + 3 proyectiles + 12 tiles + 14 retratos; sin altas en R4) y `assets` con **14** OMG de R2. `IMPORT_MANIFEST.md` no cambia en R4 (no hay transferencias nuevas). El harness R4 (`_test_art`) comprueba 264/14, existencia de los 264 archivos, los 14 retratos y que no hay `art_previews` nuevas.
- **Uso real de los retratos TSB:** (a) mapa: retrato del soberano jugador (`Military.get_commander_portrait_path` lee al gobernante de la dinastía; tras herencia devuelve `""` y el mapa cae a iniciales); (b) árbol dinástico y matrimonio: retrato del gobernante actual y retrato del gobernante de cada casa objetivo; (c) Diplomacia: retrato del gobernante de cada casa en la lista de relaciones/objetivos; (d) tras herencia, el nuevo gobernante muestra iniciales.
- **Placeholder de iniciales:** `BaseScreen`/pantallas calculan las iniciales a partir del nombre actual (`"Felipe VI de Valois"` → «FV»/«FVI» según la pantalla; `"Juana"` → «J»). No es arte nuevo ni un asset: es un texto de UI con el color de la paleta; se documenta aquí porque §1.7 lo admite como último recurso. `art_audit.md` y el reporte R4 (§5 C6/§8) lo declaran.
- **OMG:** en R4 no se llamó a `gen_image` ni a otros generadores; `omg jobs --limit 200` de cierre muestra los 14 `gen_image` de R2 (sin altas en R4), los `godot_run` de MCP (30 y 300 frames) y consultas de solo lectura. `omg models` no cambia. No se instaló/actualizó nada.
- **Origen/TSB:** inventario de TSB sin cambios (ver `c10_tsb_integrity_check.txt`); no se escribió ni se hizo `git init` en TSB; `.git` anidado preexistente intacto.
- **Originalidad:** los retratos son arte original del proyecto TSB (autoría KIMI según el GDD TSB-2 §2); cero referencias o bytes de Koei/GK2; no se leyó ni copió REA. Los placeholders de iniciales son texto propio de la UI.
- **Regla de arte R4 (§1.7):** 1) transferir primero → no hubo necesidad nueva que transferir (los retratos ya estaban transferidos en R3); 2) generar solo si hay hueco imprescindible → no lo hubo; 3) placeholder plano como último recurso → usado solo para personajes sin retrato TSB (iniciales), documentado.

## Archivos de arte tocados en R4

Ninguno. `content/tsb/art/` y `content/tsb/art/manifest.json` no cambian en R4; `content/tsb/IMPORT_MANIFEST.md` tampoco.
