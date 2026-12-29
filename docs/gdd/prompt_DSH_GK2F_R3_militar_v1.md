# Prompt DSH — GK2F Fase R3: Militar y batallas (N1 campo, N2 asedio, N3 táctica)

**Pégalo en DSH como mensaje único de arranque de fase.** Fase R3 del motor GK2F. R1 y R2 están **cerradas y verificadas APROBADO por Kimi** (tags `gk2f-r1` → e5b26260, `gk2f-r2` → b3649fad; C1–C10 ambas). No reabras fases anteriores; construye sobre ellas. La economía R2 debe seguir intacta: harness R1 194/0 y R2 308/0 verdes al cierre.

---

## 0. Rol y modo de trabajo

Equipo AG-0…AG-5 según el GDD del motor (`docs/gdd/GDD_Motor_GK2_Fiel_v1.md`), DeepSeek Harness 0.4.0-rc.1. Redacta primero `docs/plans/r3_ag0_plan.md` (reparto, contratos, criterios C1–C10, riesgos) y ejecútalo. Servidor MCP **`ohmygame`** exclusivamente (stdio, cwd `C:\Proyectos\gk2f`); jamás el MCP `godot` ajeno. Prácticas consolidadas: `godot_run` tras cada commit significativo, `godot_status` al inicio de sesión, confirmación de cwd con `status`/`project_files`, `search` para verificar API Godot 4.7, disciplina `jobs`/`job_wait`, y la skill `gk2f-godot-harness` (actualízala con lo aprendido en R3).

## 1. Alcance de R3 — Militar jugable y tres modalidades de batalla

Habilita el ministerio de **Militar** del Consejo con lógica real, siguiendo las filas de militar/batallas de la tabla de paridad M-01…M-18 del GDD del motor §2 y el GDD TSB-2 §6–§7. Todas las órdenes pasan por la API de gating/PG de R1 y consumen PG. Cero botones muertos; lo no implementado sigue `disabled=true` con su fase. Las batallas del jugador consumen el **RNG persistido de R2** (D-088): misma semilla → misma batalla. La IA militar es determinista (no consume RNG).

### 1.1 Datos (content pack)

- `content/tsb/data/units.json` — las 17 unidades del GDD TSB-2 §6 con coste `factor × M × 15` (M = meses de mantenimiento que defina el GDD), factores 3–15 (melé 10; arqueros/artillería —ballesteros, arqueros, arqueros largos, jenízaros, arcabuceros, caballería esteparia, bombardas, carros húsitas— 7), ataque/defensa, salud (cur/máx), terrenos favorables y sprites asignados. Schema validado.
- `content/tsb/data/military.json` — mantenimiento, movimiento (PG/oro por ejército y región), límites de ejércitos, moral, efectos de ocupación, reglas de guerra (declaración, consecuencias, prestigio), asedio (muralles, rondas, efecto de ciudad/murallas), N1/N2/N3 (cuándo aplica cada una, fórmulas).
- Batallas N1/N2/N3 según el GDD: **N1** campo abierto (resolución rápida con la fórmula de poder del GDD), **N2** asedio (región con ciudad: rondas, defensas, desgaste), **N3** batalla táctica por turnos en malla de tiles con comandos simples (despliegue + órdenes por fase: avanzar/mantener/retirarse, objetivo de ataque). Si el refinamiento táctico completo del GDD no cabe en la fase, entrega la N3 completa y jugable con comandos simples y deja el refinamiento para R5 documentándolo como desviación — no al revés.

### 1.2 Flujo de ataque (obligatorio, del playtest de TSB)

En el Consejo → Militar → **Atacar**: si no hay guerra con la facción dueña de la región destino, **se declara la guerra automáticamente** (con confirmación y explicación del Consejero) antes de continuar; luego **pantalla de selección de ejércitos** (elige uno o varios ejércitos propios en regiones adyacentes/alcanzables, con estimación de fuerza); luego resolución según el tipo de batalla (N1/N2/N3 según `military.json`). Resultado: bajas capturadas de las unidades (salud cur/máx, baja al llegar a 0), ocupación de la región si se gana (produce para el ocupante; anexión/cesión es de fases posteriores), entradas en boletín («Acciones» y «Eventos») y en la crónica anual, y efecto en tesoro/prestigio. Ayuda «?» paso a paso del flujo de ataque, igual que la expedición en R2.

### 1.3 Órdenes militares habilitadas (Consejo → Militar)

Reclutar (unidades en región propia con cuartel o según military.json; oro + PG), Formar/Disolver ejército, Mover ejército (regiones adyacentes; coste según military.json; regiones ajenas solo en guerra), Atacar (flujo 1.2). Rechazos por código sin gastar PG: `not_adjacent`, `foreign_region`, `at_peace_required`, `insufficient_gold`, `no_army`, `army_already_moved`, etc., todos traducidos en `es.json`.

### 1.4 IA militar básica

Las 13 facciones IA reclutan según tesoro, forman ejércitos, mueven defensivamente y atacan a vecinos cuando el scoring simple del GDD (relación de fuerzas, tesoro, PG) lo favorece; sus batallas se resuelven con la fórmula N1/N2 headless. Determinista; no consume RNG. Test: tras 6–8 trimestres al menos algunas facciones IA tienen ejércitos y el estado de guerra/ocupación es consistente; dos partidas con la misma semilla dan el mismo estado militar.

### 1.5 Guardado v3

`SAVE_VERSION = 3`: añade ejércitos, guerras, ocupaciones y estado de batalla; migración v2→v3 con defaults (sin ejércitos, sin guerras); los saves v1/v0 siguen cargando. Prueba de roundtrip con batalla a mitad y RNG: cargar reproduce la batalla exacta.

### 1.6 Arte — transferencia primero (directiva de ahorro, sin generación salvo hueco imprescindible)

En este orden, por asset: **(1)** transferir arte original del legado TSB con `content/tsb/IMPORT_MANIFEST.md` (SHA-256 origen/destino, actualizado); **(2)** placeholder plano coherente; **(3)** solo si un hueco es imprescindible y sin alternativa, generar con OMG bajo las reglas de siempre (manifiesto `content/tsb/art/manifest.json`, preview aprobado por el usuario antes de `yes:true`, cero referencias Koei). Conjunto esperado por transferencia:
- 51 sprites de marcha (17 unidades × 3 cuadros) + 184 cuadros de animación de combate + 3 proyectiles.
- 12 tiles del campo de batalla N3.
- Retratos de soberanos existentes en TSB (los que correspondan a las 14 facciones de 1337) para el panel del gobernante del mapa, sustituyendo el placeholder «FV».
Documenta cada decisión en `docs/qa/evidence/r3/art_audit.md` (transferido / plano / generado + motivo). Tabla asset→decisión→coste en el reporte. Si algún sprite/tile/retrato no existe en TSB o no sirve, usa placeholder plano y anótalo; **no generes nada sin preview aprobado**.

## 2. Reglas inmutables

1. **Producción 100 % original:** paridad de mecánica (tabla M-01…M-18), expresión original. Cero datos/arte/texto de Koei. **REA no se lee, copia ni publica** (la paridad militar ya está trazada en el GDD §2; no necesitas REA para R3).
2. **TSB de solo lectura** (`C:\Proyectos\TSB`): sin escrituras ni `git init`; toda transferencia va con `IMPORT_MANIFEST.md` + SHA-256 (origen: commit `b9edaf6`, tag `fase-5b`, como en R2).
3. **Cero botones muertos**; ninguna acción habilitada sin lógica y prueba. Familia y Diplomacia siguen `disabled=true` (R4).
4. **Escenarios 1402/1453 congelados.** Campaña única «Dos Coronas» 1337.
5. `C:\Godot`, OMG y su configuración no se modifican (salvo uso normal). No commitear claves ni configuración local (`ohmygame.json`, `.ohmygame/`, claves de proveedores — verificar que `.gitignore` lo cubre).
6. La economía R2 no se toca sin pruebas que lo justifiquen: harness R1 194/0 y R2 308/0 verdes al cierre, y el loop R2 sigue `exit 0`.

## 3. Criterios de aceptación C1–C10 (R3)

| ID | Criterio |
|---|---|
| C1 | Datos militares completos: `units.json` (17 unidades, coste `factor×M×15` exacto, factores según GDD TSB-2 §6, salud cur/máx), `military.json` (movimiento, mantenimiento, guerra, asedio, N1/N2/N3), schemas validados en harness; 14 facciones con postura militar inicial. |
| C2 | Paridad militar: fórmula de poder del GDD verificada con cifras; N1 resuelve con la fórmula; N2 asedio con rondas/defensas/desiaste según `military.json`; N3 táctica jugable por turnos en malla de 12 tiles con sprites animados y comandos simples; salud cur/máx con bajas reales. |
| C3 | Flujo de ataque completo en UI smoke: atacar sin guerra → **declaración automática con confirmación** → **pantalla de selección de ejércitos** → batalla según tipo → resultado (bajas, ocupación, boletín y crónica). Ayuda «?» paso a paso y Consejero en cada pantalla nueva. |
| C4 | Órdenes militares por la API gating/PG con rechazos por código sin gasto (`not_adjacent`, `foreign_region`, `at_peace_required`, `insufficient_gold`, `no_army`, `army_already_moved`…) traducidos en `es.json`; cero botones muertos en Consejo/militar y pantallas de batalla. |
| C5 | Guardado v3: ejércitos/guerras/ocupaciones/batalla persistidos; migración v2→v3 (y v1/v0) con defaults; roundtrip con batalla a mitad: cargar reproduce la batalla exacta (RNG persistido); UI guarda/carga en campaña con estado militar restaurado. |
| C6 | Arte: transferencias TSB con `IMPORT_MANIFEST.md` actualizado y hashes verificados (sprites de marcha, animaciones de combate, proyectiles, tiles N3, retratos de soberanos); `art_audit.md` con la decisión por asset (transferido/plano/generado); si algo se generó con OMG: manifiesto completo y preview aprobado por el usuario; `omg jobs`/`omg models` de cierre cuadran 1:1 con lo registrado. |
| C7 | Textos nuevos en `content/tsb/text/es.json` (secciones military/units/battles/… y códigos de error nuevos) con schema; pantallas nuevas sin literales duros. |
| C8 | IA militar básica determinista: recluta, mueve y ataca por scoring; test de 6–8 trimestres con estado militar consistente y determinismo por semilla; sus batallas resuelven headless sin consumir RNG del jugador. |
| C9 | Harness R1 194/0 + R2 308/0 (regresión) + harness R3 verde con aserciones numeradas R3-001…; UI smoke R3 verde (los flujos R1/R2 cubiertos con las nuevas expectativas; el de R2 queda histórico) con ≥10 capturas nuevas 1920×1080 en `docs/qa/evidence/r3/` + `SHA256SUMS` + manifest; MCP `godot_run` principal 30 frames y loop R3 (≥2 años con IA militar) exit 0; copia limpia verificada de nuevo. |
| C10 | Reglas inmutables: TSB intacto (6053 archivos / 2 571 107 754 bytes, 0 cambios; repo anidado intacto); sin REA; Familia/Diplomacia deshabilitados (R4); escenarios 1402/1453 congelados; arte solo transferido/plano o generado-aprobado; economía R2 intacta. |

## 4. Evidencia y cierre exigidos

- `docs/qa/r3_report.md`: resumen C1–C10, plan AG-0, decisiones **D-091 (militar y batallas), D-092 (guerra y ocupación), D-093 (save v3)**, §«Uso de capacidades OMG» con conteo (`omg mcp-clients`), desviaciones y límites, auditoría interna independiente (subagente solo lectura, estilo AG-4).
- `docs/qa/evidence/r3/`: `harness.log`, `ui_smoke.log`, `clean_copy_check.log`, logs MCP, capturas + hashes + manifest, `c10_tsb_integrity_check.txt`, `omg_models.txt`, `omg_jobs.txt`, `omg_status_final.txt`, `omg_mcp_clients.txt`, `art_audit.md`, `art_previews/` (si hubo generación).
- `IMPORT_MANIFEST.md` actualizado; `content/tsb/art/manifest.json` actualizado (transferidos incluidos).
- Commit final y **tag anotado `gk2f-r3`** sobre el commit final; `main` al mismo commit; árbol limpio.
- README y STATUS actualizados; skill `gk2f-godot-harness` actualizada.

## 5. Exclusiones de R3 (no hacer)

- Familia, dinastía, matrimonios, herencia, diplomacia, vasallaje, sobornos → R4. Apoyo popular real → R4+. IA estratégica completa y calibración larga → R5. Simulación de 100 años y pulido final → R6. Audio/música (las 6 pistas CC0 de TSB se trasvasan cuando se integre audio) y exportación web → fase posterior. Anexión/cesión formal de regiones → posterior (R3 ocupa; no anexa).

## 6. Primer paso

Redacta `docs/plans/r3_ag0_plan.md` y empieza por datos + schemas + sistema militar con harness (sin arte), luego el flujo de ataque en UI, las batallas N1→N2→N3, la IA militar, el save v3, y al final las transferencias de arte y la integración visual. Al terminar: publica, crea el tag `gk2f-r3` y genera el anexo de verificación externa para KIMI (mismo formato que los anexos R1/R2).
