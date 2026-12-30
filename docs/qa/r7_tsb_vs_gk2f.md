# TSB v1 vs GK2F — análisis comparativo (R7 §8)

**Fecha:** 2026-12-30 (America/Mexico_City)
**Base GK2F:** tag anotado `gk2f-r6` = commit `e467e68` (`R6: batallas N3/N1 completas (2.5D, batallones 200, generales, retirada, nav) + audio + VFX + retratos de corte`). Árbol de trabajo con mejoras R7 en curso (ver §2.4): **este documento compara contra `gk2f-r6`**, no contra el WIP.
**Referencia TSB v1:** `C:\Proyectos\TSB\sovereigns-blood` (solo lectura estricta). Inventario verificado durante el análisis: **6.053 archivos / 2.571.107.754 bytes**, idéntico al baseline de integridad de R5/R6. El repo anidado `sovereigns-blood/.git` no se tocó.
**Alcance:** R7 §8 — inventario de funcionalidades de TSB v1 frente a GK2F actual, diferencias de comportamiento, datos de escenario comparables, priorización y trazabilidad con las instrucciones R7 §1–§7 y §9.
**Naturaleza del entregable:** documento de diseño/QA. **No es material REA.** No se ejecutó REA, no se abrió `C:\Proyectos\TSB\genghis-khan-ii-clan-of-the-grey-wolf` ni `sovereigns-blood/docs/rea/` (solo se listó su existencia); esa comparativa es competencia de §9.

> **Convención de rutas:** las rutas TSB son relativas a `C:\Proyectos\TSB\sovereigns-blood`; las rutas GK2F son relativas a `C:\Proyectos\gk2f`; las compartidas (`content/tsb/…`, `docs/qa/…`) son GK2F salvo que se indique `TSB`.
> **Convención de estado (GK2F frente a TSB v1):** `igual` · `mejor` · `ausente` (TSB lo tiene y GK2F no) · `parcial` (existe reducido o a medio cablear) · `distinto` (ambos lo tienen con diseño diferente).
> **Prioridad:** `alta` = cubierto por R7 §1–§7 y esperado en esta ronda; `media` = brecha/divergencia relevante, R7-adyacente o candidata a R8/TSB-2; `baja` = GK2F ya es igual o superior, o detalle menor.

---

## 1. Resumen ejecutivo

1. **TSB v1 es un juego completo y cerrado (Fase 5B) con 47 regiones, 3 escenarios diseñados (solo 1337 activo; 1402/1453 "en pausa"), 23 facciones (14 en 1337, 8 jugables), 17 unidades con 3 eras tecnológicas, 10 bienes, 4 clases de mano de obra asignables por región, 36 eventos históricos, 6 pistas de música cableadas, 175 personajes (14 retratos) y 3 niveles de batalla con N3 por cartas.**
2. **GK2F `gk2f-r6` es un motor más profundo en economía de mercado, IA, retratos y batalla N3 2.5D, pero ha perdido (o no ha cableado aún) varias capas de contenido/servicio de TSB:** no hay ejércitos iniciales, no hay eventos históricos, no hay condiciones de victoria/derrota de campaña, no hay música de fondo, no hay tutorial, solo Francia es jugable y solo existe el dataset 1337.
3. **R7 §1–§7 cubren exactamente siete brechas detectadas:** música (§1), consejero-personaje (§2), estado/años de alianza (§3), reparto de población por actividad (§4), ejércitos iniciales y conteo 200/200 (§5), reclutamiento 4/provincia/trimestre y menús con sprites (§6), entrenamiento y armería/municiones (§7). La tabla maestra de §5 y las secciones de §6 mapean cada una.
4. **Matiz importante sobre §4:** TSB v1 **no tiene un slider de porcentajes**; tiene reparto de **mano de obra por clases** (campesinos/artesanos/comerciantes/reclutas), con split inicial **55/20/15/10 %**, botones ±25 trabajadores (= 5.000 habitantes) a 1 PG y efecto real en comida, bienes, comercio e impuestos. La premisa del dictamen ("se podía seleccionar el porcentaje") se cumple en TSB como reparto porcentual implícito de la población trabajadora (población/200). GK2F r6 solo tiene **un oficio por región** (agricultura/artesanía/comercio), sin porcentajes. La implementación de §4 debería adoptar el modelo de 4 clases de TSB (o su equivalente) y no solo un selector de oficio.
5. **Matiz importante sobre §3:** el GDD de TSB declaraba alianza de "defensa mutua 3 años", pero **el código de TSB v1 no tiene duración ni expiración** (`allies` es una lista persistente; bloquea repetir con `already_allied`). GK2F r6 **ya modela años** (1–5, por defecto 3; `until_year`, `years_remaining`; se muestran en el listado de tratados) y su backend rechaza `already_allied`. El bug reportado es de **UI/estado por objetivo y ofertas pendientes**: la pestaña Alianza no deshabilita el botón ni muestra "ya aliados", y `propose_alliance` no comprueba ofertas pendientes (solo tratados vigentes). Para §3, GK2F debe pulir su propia implementación; TSB no aporta el modelo de años.
6. **Matiz importante sobre §2:** TSB v1 tampoco tiene consejero-personaje accionable. Su "Consejero" es un **panel de tutorial de 9 pasos con avatar heráldico** (escudo, no retrato), botón Saltar y resaltado de UI; el "Consejero comercial" del Mercado es un texto determinista de recomendación. GK2F r6 tiene un **panel de texto "CONSEJERO" en cada pantalla** (36 textos `advisor` en `content/tsb/text/es.json`) y un retrato `advisor_economy.png` solo en contextos de Economía. §2 (personaje con retrato en el mapa + propuestas ejecutables por menú) es diseño nuevo en ambos.
7. **GK2F r6 ya es superior en:** mercado (12 bienes, precio por zona cultural×clima, recargo interzonal 20 %, mercaderes obligatorios, `get_best_trade`), expediciones con riesgo/capital, cola de construcción (4 mejoras, 2–3 trimestres), gobernadores (+10 % producción) y comandantes, apoyo popular de facción, educación con 3 vías, tributo por años/vasallaje/soborno, IA estratégica (simulación de 100 años), batalla N3 2.5D con 200 miembros/batallón, heridas de general, retirada con persecución y navegación A*, retratos de corte (140), intro cinemática e interfaz de ayuda contextual.
8. **Brechas de contenido fuera de R7 que deberían entrar en el backlog R8/TSB-2:** 36 → 0 eventos históricos (el GDD_TSB2 §3.1 los promete), 3 vías de victoria + derrota → sin fin de campaña, 8 → 1 facciones jugables (GDD_TSB2 §3.1 promete 8), espionaje y pacto comercial (TSB sí, GK2F no), gating por eras (`available_from`/era: TSB sí, GK2F no), tutorial de 9 pasos (TSB sí, GK2F no), 1402/1453 (TSB con datos; GK2F solo stubs congelados).
9. **No conviene "copiar" el N3 de cartas de TSB:** R6 eligió deliberadamente N3 2.5D (paridad GK2). El GDD_TSB2 §7 aún describe N3 por cartas y el manual/QA de TSB describe cartas; hay que **actualizar la documentación de diseño** para que no se contradiga con R6. Es divergencia `distinto`, no regresión.
10. **La verificación de este análisis es documental/datos:** no se lanzó ni TSB ni GK2F; los conteos salen de JSON y de lectura de GDScript; el manual de TSB sobrestima algunas funciones (construcción de edificios sin llamador UI; estado "herido" de comandante sin código que lo respalde). Ver §2.3 y §6.

---

## 2. Alcance, metodología y límites

### 2.1 Qué se comparó

- **TSB v1** (`C:\Proyectos\TSB\sovereigns-blood`): datos JSON (`data/`), scripts GDScript (`scripts/`), documentación (`README.md`, GDD, `MANUAL_DEL_JUGADOR.md`, `STATUS.md`, `decisions.md`), catálogo de arte/audio (`assets/`). Se inspeccionó el código que implementa cada sistema, no solo la documentación.
- **GK2F** (`C:\Proyectos\gk2f`): tag `gk2f-r6` (commit `e467e68`): `autoload/*.gd`, `ui/screens/*.gd`, `ui/*.gd`, `content/tsb/data/*.json`, `content/tsb/art/manifest.json`, `content/tsb/text/es.json`, `docs/qa/r2…r6_report.md`, `docs/gdd/GDD_TSB2_Sobre_Motor_GK2F_v1.md`, `docs/gdd/GDD_Motor_GK2_Fiel_v1.md` (consulta puntual), `docs/gdd/prompt_DSH_GK2F_R7_mejoras_v1.md`, `project.godot`. Cuando un archivo estaba modificado por el trabajo R7 en curso, la afirmación "GK2F r6" se contrastó con `git show gk2f-r6:<ruta>`.

### 2.2 Cómo (solo lectura)

- Listados con `Get-ChildItem` y `git ls-tree`; lectura con `read`/`Select-String`; conteos y agregados con Python 3.11 (`json.load`) sobre JSON de ambos repos.
- **Cero escrituras en `C:\Proyectos\TSB`**. Inventario de integridad recomputado al cierre del análisis: `files=6053`, `bytes=2571107754`, igual al baseline de R6 (`docs/qa/evidence/r6/c10_tsb_integrity_r6.txt`). No se creó `.git` en la raíz de TSB.
- **Sin REA.** No se abrió el binario de GK2 ni los informes `docs/rea/`; solo se comprueba su existencia en el listado. La comparativa GK2 (REA) es §9 y queda fuera de este MD.
- **Sin commits/tags** y sin modificar código, tests (`tests/run_r7_tests.gd` incluido) ni assets.

### 2.3 Límites (lo que NO se pudo verificar)

1. **No se ejecutó ningún juego** (ni TSB ni GK2F): no hay evidencia de runtime, capturas nuevas, rendimiento ni de que una partida real se comporte como el código sugiere. Las conclusiones son de código/datos/docs.
2. **No se auditaron los tests** de TSB ni de GK2F; se citan sus reportes (R2–R6) como contexto.
3. **El manual de TSB describe funciones que el código no respalda** en dos puntos detectados: (a) construcción de edificios (existe `EconomySystem.build_building()` pero **sin ningún llamador** en scripts de juego/UI: los edificios vienen fijados por `year_data` del escenario); (b) el panel N2/N3 "muestra el comandante y su estado sano/herido/muerto": en `scripts/` solo hay `alive`/`dead` de personajes y muerte del líder derrotado (15 %), **sin estado `herido`**. Se documenta como "el manual lo declara; el código no lo implementa".
4. **Datos de 1402/1453 de TSB**: existen ficheros completos (regiones con `year_data`, escenario, eventos, ejércitos), pero el selector tiene `ENABLED_SCENARIO_IDS = ["scenario_1337"]` y las tarjetas 1402/1453 aparecen "EN PAUSA". No se verificó que esos datos sean jugables de principio a fin.
5. **Arte/audio**: solo se verifican conteos, metadatos, SHA-256 y flags de aprobación de manifests; no se juzga calidad artística ni se escuchó audio (el audio de batalla R6 sigue `approved:false` según el propio reporte).
6. **Balance**: no se simularon partidas; las cifras de equilibrio (tesoros, ejércitos, producción) son datos iniciales, no resultados medidos.

### 2.4 Nota sobre el árbol de trabajo R7 en curso

Durante la redacción, el árbol de `C:\Proyectos\gk2f` tenía trabajo R7 sin commitear de otros agentes. Snapshot observado (2026-12-30 ~02:05 UTC):

- Modificados: `autoload/economy_system.gd`, `autoload/save_manager.gd` (v6 con `population_assignments`), `content/tsb/data/economy.json`, `content/tsb/art/manifest.json`, `content/tsb/schema/{art_manifest,economy}.schema.json`, `project.godot` (autoload `Music`), `ui/screens/main_menu.gd`, tests R2–R5 y evidencias R5/R6.
- Nuevos/untracked: `autoload/music_manager.gd` (R7 §1), `content/tsb/art/audio/music/` (6 pistas), `tests/r7/r7_music_test.gd`, `docs/qa/evidence/r7/*` (música, población, baselines militares).

**Este MD no evalúa ese WIP**; describe `gk2f-r6` y lo señala cuando una instrucción R7 ya lo está abordando. Por tanto, "ausente" significa "ausente en `gk2f-r6`", no necesariamente en el commit final de R7.

---

## 3. Inventario de evidencia inspeccionada

### 3.1 TSB v1 (rutas exactas y qué se leyó)

| Ruta (relativa a `C:\Proyectos\TSB\sovereigns-blood`) | Qué se leyó / para qué |
|---|---|
| `README.md` | Descripción, estructura, licencia, flujo por fases. |
| `GDD_The_Sovereign's_Blood.md` | §4.5 victoria/derrota; §5.1–§5.8 (turno, economía, dinastía, diplomacia, militar, legibilidad, IA, guerra/guardado); §6.3 N3 cartas; §6.4 tabla de unidades/tecnología y reclutamiento con mercancías; encabezados §1–§14. |
| `docs/MANUAL_DEL_JUGADOR.md` | Documento completo (595 líneas): turno/PG, economía/mercancías/expedición, familia/consorte, diplomacia/espionaje, militar N1/N2/N3, IA/dificultades/eventos, ayuda, tipografía. |
| `docs/STATUS.md` | Cabecera de estado (Fase 5B cerrada, QA 10/10, GDD v1.9.3). |
| `docs/decisions.md` | Índice de decisiones hasta D-059 y referencias a D-069…D-090 en GDD/código; no se leyó completo. |
| `docs/audio_licenses.md` | Existencia (licencias de las 6 pistas, no se reproduce). |
| `docs/rea/` | **Solo listado de nombres** (6 MD: `gk2_battle_mechanics.md`, `gk2_data_lessons.md`, `gk2_economy_military_family.md`, `notes.md`, `notes_battle.md`, `notes_economy.md`); contenido NO leído (fuera de §8). |
| `data/factions.json` | 23 facciones, capitales, `playable` (8 en 1337), perfiles IA, año de inicio. |
| `data/trade_goods.json` | 10 bienes, `base_price`, `produced_by` (terreno/edificio), `used_by`, consumo. |
| `data/audio_tracks.json` | 6 contextos → rutas OGG y loop. |
| `data/scenarios/scenario_1337.json`, `scenario_1402.json`, `scenario_1453.json` | Facciones, tesoros, ejércitos iniciales (`unit`, `count`, `region`), victoria, script de eventos. Conteos con Python. |
| `data/regions.json` | 47 regiones; `year_data` por 1337/1402/1453 (owner, population, base_wealth, buildings); adyacencias. |
| `data/units.json` | 17 unidades: era, tipo, strength, move, coste oro/reclutas por bloque, multiplicadores, `recruit_goods`, `available_from`, `requires`. |
| `data/characters.json` | 175 personajes; roles (56 ruler, 40 relative, 31 heir, 23 general, 10 spouse, 7 advisor, 5 claimant, 3 regent); 14 con retrato. |
| `data/events_1337.json`, `events_1402.json`, `events_1453.json` | Conteo y tipos de trigger/efecto (18 + 10 + 8). |
| `data/tutorial_script.json` | 9 pasos del tutorial. |
| `scripts/utils/game_constants.gd` | Constantes de diseño (trabajadores 200 hab., split 55/20/15/10, costes PG, mantenimiento 20/200, entrenamiento 10 oro/bloque + 1 PG, etc.). |
| `scripts/utils/tech.gd` | Eras I/II/III (cortes 1350/1400) y regla `available_from`. |
| `scripts/autoload/economy_system.gd` | Fórmulas de producción/impuestos/apoyo/cosecha/revuelta; `WORKER_CLASSES`; `allocate()`; `build_building()` (sin llamador UI). |
| `scripts/autoload/trade_system.gd` | Producción por terreno/edificio, precios por inventario, comerciantes, compra/venta, expediciones (2 PG, retorno 2 trimestres, beneficio 1,2× base), pactos, consejo comercial. |
| `scripts/autoload/military_system.gd` | `create_army`, `recruit` (bloques de 200, pool/oro/`recruit_goods`, sin tope trimestral), `train_unit`/`train_army` (+10 exp, tope 100), disolver, mover/atacar, `get_available_units` (era/tags/año). |
| `scripts/autoload/diplomacy_system.gd` | 7 acciones + espionaje; costes PG; `_propose_alliance` (sin duración; `already_allied`), pacto comercial, tributo puntual, matrimonio, espionaje, aceptación por perfil/fuerza. |
| `scripts/autoload/dynasty_system.gd` | Matrimonio (claims, alianza si gobernante), mortalidad/peste, consorte (2–3 PG, bonus fertilidad 2–4 trimestres), educación automática de menores, sucesión/regencia/interregno. |
| `scripts/autoload/game_state.gd` | Construcción de regiones (trabajadores = población/200, split, recruit_pool), ejércitos iniciales agrupados por región, líder en capital, save v1 (`SAVE_VERSION=1`), slots. |
| `scripts/autoload/turn_manager.gd` | PG, avance de trimestre/año, victoria (prestigio 500/10 años, conquista ≥70 %, supervivencia a `end_year`), derrota (extinción, última región). |
| `scripts/autoload/ai_manager.gd`, `scripts/ai/ai_brain.gd`, `scripts/ai/ai_profiles.gd` | Utilidad: mover (solo en guerra), reclutar, diplomacia; 2–4 órdenes; perfiles; presupuesto de tiempo. |
| `scripts/autoload/battle_manager.gd` | N1 delegada (5 asaltos, retirada <25 %), lanza N2/N3, muerte del líder derrotado 15 %. |
| `scripts/battle/tactical_battle.gd`, `scripts/battle/close_combat.gd`, `scripts/battle/battle_sprites.gd` | N2: mapa táctico por rondas (límite 8); N3: duelo por cartas (carga/disparo/formación/finta/retirada, hasta 6 rondas, mano 2–3); proyectiles visuales (virote/flecha/piedra) sin munición. |
| `scripts/autoload/audio_manager.gd` | 6 contextos de música (`menu/map/battle_n2/battle_n3/year_end/end`), crossfade 1,5–2,0 s, volúmenes; 3 SFX sintéticos de UI. |
| `scripts/ui/map/region_panel.gd` | Panel de región: trabajadores ±25 (1 PG), edificios (solo lectura), ejércitos, reclutamiento. |
| `scripts/ui/council/council_menu.gd` | Menú Consejo: Corte/Familia/Diplomacia/Militar/Economía/Crónica/Ayuda, PG, terminar turno. |
| `scripts/ui/widgets/advisor_panel.gd` | Consejero = panel de tutorial con escudo heráldico, paso/progreso, Saltar. |
| `scripts/ui/ui/court_overview.gd` | Pantalla "LA CORTE": soberano, heredero, casa, atributos. |
| `scripts/ui/main/scenario_select.gd` | 3 tarjetas de escenario, `ENABLED_SCENARIO_IDS=["scenario_1337"]`, 8 facciones jugables por escenario, dificultad. |
| `scripts/ui/main/options_menu.gd` | Opciones: pantalla completa, mute, tinte estacional, volumen música/SFX, autoguardado. |
| `scripts/ui/military/army_management.gd` | Gestión global por tipo con sprite `march_1`, conteos, fuerza, moral/experiencia medias; Reclutar/Entrenar/Disolver. |
| `scripts/ui/military/military_screen.gd`, `scripts/ui/economy/economy_screen.gd`, `scripts/ui/economy/market_screen.gd`, `scripts/ui/ui/victory_screen.gd` | Consultas puntuales de botones/acciones y pantalla de victoria/derrota. |
| `assets/audio/music/manifest.json` | 6 pistas con SHA-256, duración, licencia "Original TSB (CC0)", loop. |
| `assets/art/` (conteo) | `portraits`: 14 PNG; `sprites`: 473 PNG (235 frames de producción + 235 fuentes en `units/src` + 3 proyectiles); `battle`: 24 PNG; `map`: 1 PNG. |

**No inspeccionados en TSB:** tests (salvo existencia), `tools/`, `data/sources.md`, `docs/issues.md`, `docs/qa/*`, informes `docs/rea/*`, contenido de `docs/references/`, `scripts/ui/dev/`, `scripts/ui/battle/*` (render N2/N3), `scripts/ui/family/*`, `scripts/ui/diplomacy/*`, `scripts/ui/map/world_map.gd` (72 KB, solo referenciado), `tools/generate_*`.

### 3.2 GK2F (rutas relativas a `C:\Proyectos\gk2f`)

| Ruta | Qué se leyó / para qué |
|---|---|
| `docs/gdd/prompt_DSH_GK2F_R7_mejoras_v1.md` | Especificación R7 completa (§0–§10); criterios y mapeo §1–§9. |
| `docs/qa/r2_report.md`, `r3_report.md`, `r4_report.md` | Cabeceras/alcance de cada fase: economía (12 bienes, oficios, expediciones, construcción), militar/batallas N1/N2/N3 (R3), familia/diplomacia/gobernadores (R4). |
| `docs/qa/r5_report.md`, `docs/qa/r6_report.md` | Completos: IA estratégica y 100 años simulados, intro, efectos; R6: batallones 200, generales/heridas, retirada, navegación, audio, VFX, retratos de corte, regresiones. |
| `docs/gdd/GDD_TSB2_Sobre_Motor_GK2F_v1.md` | Completo: diseño de contenido TSB-2 (8 facciones jugables, 12 bienes, 17 unidades, N1/N2/N3, victoria heredada de TSB, 140 retratos, §12). |
| `docs/gdd/GDD_Motor_GK2_Fiel_v1.md` | Consulta de referencias a eventos/campañas/paridad (grep). |
| `content/tsb/data/campaigns.json` | 3 campañas: `dos_coronas_1337` activa; `resplandor_este_1402` y `ocaso_alba_1453` deshabilitadas y congeladas. |
| `content/tsb/data/factions.json` | 14 facciones de 1337; tesoros, prestigio, mercaderes, postura; **solo `france` con `playable:true`**. |
| `content/tsb/data/regions.json` | 47 regiones; `adjacent`, `polygon`, `terrain`, `culture`, `koeppen`, `population`, `base_wealth`, `has_city`, `initial_buildings`. |
| `content/tsb/data/units.json` | 17 unidades: factor, `cost_gold` (factor×15), attack/defense, health 100, morale 70, training 50–86, move, `favorable_terrain`, sprite_sheet; **sin era ni `available_from`**. |
| `content/tsb/data/goods.json` | 12 bienes (grano, pescado, sal, madera, lana, vino, hierro, pieles, armas, caballos, seda, especias). |
| `content/tsb/data/economy.json` | 3 oficios, `default_craft_by_terrain`, 4 mejoras, mercado (hub capital, PG), expedición (2 PG, 2 trimestres, riesgo, 4 uds/mercader), construcción en cola, mantenimiento, 4 eventos económicos aleatorios. |
| `content/tsb/data/military.json` | Reclutamiento (`max_per_order:3`, guarnición 6, ejército 8, ejércitos 4), ataque (2 PG, 4 ejércitos), guerra, batalla N1/N2/N3 (200 miembros, nav, retirada, general/heridas), 14 comandantes, 12 tiles. |
| `content/tsb/data/diplomacy.json` | Alianza (1–5 años, defecto 3), tributo por años, vasallaje, soborno, paz forzosa (5 años), gobernador (+10 %), comandante, apoyo de facción, aceptación, casus belli; **sin pacto comercial ni espionaje**. |
| `content/tsb/data/family.json` | Reglas: mayoría 16, matrimonio 16, fertilidad, mortalidad por edad, peste 5 %/año, vigor, 3 educaciones, regencia, sucesión D-068f, matrimonio 3 años; ~89 personas iniciales en 14 facciones. |
| `content/tsb/data/court_portraits.json` | Pool de 140 retratos (14 facciones × 10 roles), 28 reglas de mapeo, fallback. |
| `content/tsb/data/culture_zones.json` | 6 zonas, factores por bien, recargo interzonal 0,2. |
| `content/tsb/art/manifest.json` (r6) | 154 assets (140 `court_portrait`, 12 `goods_icon`, 1 `advisor_portrait`, 1 `market_background`), 264 transferidos (235 sprites, 3 proyectiles, 12 tiles, 14 retratos), `video_intro` aprobado, `battle_audio` 8 con `approved:false`; **sin música de fondo en r6**. |
| `content/tsb/text/es.json` | Textos; 36 claves `advisor` (consejos por pantalla/ayuda), nombres de acciones, educación, etc. |
| `autoload/game_state.gd` | `new_game`/`new_campaign_game`: `military = {}` (sin ejércitos ni guarniciones iniciales); `advisor_enabled` por dificultad; save vía `to_dict/from_dict`. |
| `autoload/economy_system.gd` | Producción por oficio×terreno×cultura×Köppen×mejoras×gobernador; `assign_craft` (1 oficio/región, 1 PG, una orden); mercado/precios; expediciones; construcción; IA económica. (En el WIP R7 aparecen `population_assignments`; no es r6.) |
| `autoload/military_system.gd` | `recruit` (qty 1–3, orden única por región/trimestre, guarnición 6), `form_army`, `move_army`, `attack_region`, `spawn_army` (solo IA/QA), N1/N2/N3, heridas, retirada, navegación; **sin `train`/munición**. |
| `autoload/diplomacy_system.gd` | Tratados con años, `evaluate_alliance`/`propose_alliance` (`already_allied`), `get_treaties` con `years_remaining`, ofertas IA (`_create_offer`/`_has_pending_offer`), gobernadores/comandantes, apoyo, IA diplomática. |
| `autoload/family_system.gd` | Matrimonio, educación (3 vías, 1 PG), nacimientos/mortalidad/peste, sucesión/regencia; **sin acción de consorte**. |
| `autoload/save_manager.gd` (r6) | `SAVE_VERSION := 5`; JSON en `user://saves/`; 3 ranuras + autosave. |
| `autoload/turn_engine.gd`, `autoload/ui_manager.gd` | `start_new_game`, registro de órdenes PG; `create_advisor_panel`/`sync_advisor_portrait` (retrato solo en contextos de Economía). |
| `autoload/music_manager.gd` | **Archivo nuevo del WIP R7 §1** (no existe en r6): reproductor único, mapeo por pantalla, fundidos 0,40 s, volumen en `user://settings.cfg`. No se auditó. |
| `ui/screens/new_game.gd` | Nueva partida fija: Francia, dificultad principiante, semilla; sin selector de facción/dificultad. |
| `ui/screens/recruit_screen.gd`, `army_screen.gd`, `attack_screen.gd` | Reclutamiento sin sprites (lista de unidades y stats); ejército/ataque muestran `hp/hp_max` (0–100), no soldados/200. |
| `ui/screens/diplomacy_screen.gd` | Pestañas treaties/alliance/tribute/vassal/bribe/peace; listado de tratados añade "· N años"; Alianza con spin 1–5 y vista previa; el botón no se deshabilita por `already_allied`/oferta pendiente. |
| `ui/screens/save_load_screen.gd`, `main_menu.gd`, `base_screen.gd` | 3 ranuras + Autosave; menú; panel Consejero en pantallas base. |
| `ui/screens/*.gd` (listado) | 22 pantallas: intro, main_menu, new_game, save_load, map, council, family, diplomacy, crafts, market, expedition, build, recruit, army, army_move, attack, battle, governors, bulletin, chronicle, confirm, base. |
| `git` | `git rev-parse gk2f-r6` = `a81b63a9…`; `git log --oneline -1 gk2f-r6` = `e467e68`; `git status --short` (snapshot R7); `git show gk2f-r6:<ruta>` para r6 de `save_manager.gd`, `economy_system.gd`, `manifest.json`, `new_game.gd`, `units.json`. |
| `C:\Proyectos\gk2f\docs\qa\evidence\r6\c10_tsb_integrity_r6.txt` | Baseline de integridad de TSB (6.053 archivos / 2.571.107.754 bytes). |

**No inspeccionados en GK2F (a fondo):** tests `tests/*` (solo listado/existencia de `tests/r7`), `docs/decisions*.md`, `docs/qa/r1_report.md`, `ui/r5_*` y `ui/r6_*` (render de batalla), `ui/court_portrait_map.gd`, schemas JSON, `ui/screens/family_screen.gd`/`governors_screen.gd` (solo grep), contenido completo de `docs/qa/evidence/`.

---

## 4. Datos de escenario comparables (cifras verificadas)

> Fuente: JSON de ambos repos + GDScript citado. "TSB 1337" = escenario activo. GK2F r6 = campaña `dos_coronas_1337` (única activa).

| Dato | TSB v1 | GK2F (gk2f-r6) |
|---|---:|---:|
| Regiones | 47 (con `year_data` 1337/1402/1453) | 47 (solo 1337) |
| Terrenos | 5: plains 15, coast 13, city 7, forest 6, mountain 6 | 5: plains 15, coast 13, city 7, forest 6, mountain 6 |
| Facciones definidas | 23 en `factions.json` (14 en 1337) | 14 (solo campaña 1337) |
| Facciones jugables en 1337 | **8** (Inglaterra, Francia, HRE, Bohemia, Hungría, Castilla, Aragón, Polonia) | **1** (Francia) |
| Escenarios jugables | 1 activo (1337); 1402 y 1453 con datos completos pero "en pausa" (`ENABLED_SCENARIO_IDS=["scenario_1337"]`) | 1 activo (1337); 1402 y 1453 solo metadatos (`enabled:false`, `frozen:true`, sin dataset) |
| Años de campaña | 1337–1399; 1402–1460; 1453–1480 | 1337–1399; stubs 1402–1420 y 1453–1480 |
| Unidades | 17 (eras I/II/III; 9 con `recruit_goods`; 3 con `requires: workshops`) | 17 (sin era/`available_from`/requisitos; todas disponibles desde 1337) |
| Bienes | 10 | 12 (+`pescado`, +`seda`) |
| Actividades económicas por región | 4 clases de trabajadores (campesinos/artesanos/comerciantes/reclutas), reparto porcentual de trabajadores | 3 oficios (agricultura/artesanía/comercio), **un oficio por región**; sin porcentajes |
| Población total 1337 | 13.830.000 (mín. 80.000, máx. 700.000) | 13.830.000 (campo `population` presente pero **sin uso en la economía de r6**) |
| Riqueza base media | 57,8 | 57,8 |
| Tesoros iniciales (suma 1337) | 115.000 (14 facciones; rango 1.500–20.000) | 100.500 (14 facciones; rango 4.500–10.000) |
| Ejércitos iniciales en 1337 | **35 ejércitos / 38 entradas / 23.100 hombres**; 13/14 facciones con ejército en su capital (HRE sin ejército en Praga) | **0 ejércitos, 0 guarniciones** (`new_campaign_game` deja `military = {}`) |
| Tamaño de bloque/batallón | 200 hombres por bloque (el coste de reclutas por bloque varía: 40–250) | 200 miembros por batallón en N3 (`members`); en N1/N2 la unidad tiene `hp` 0–100 |
| Límite de reclutamiento | Sin tope por trimestre; limitado por pool, oro y `recruit_goods` (y 1 PG solo al entrenar) | 1 orden de reclutamiento por región/trimestre; 1–3 unidades por orden (`max_per_order:3`); guarnición máx. 6/región; 1 PG |
| Entrenamiento | Sí: `train_unit`/`train_army`, +10 exp (tope 100), 10 oro/bloque + 1 PG | No hay acción; `training` fijo por unidad (50–86) |
| Munición de flechas | No (solo proyectil visual) | No |
| Generales / heridas | Líder (gobernante en capital o primer ejército); 15 % de morir si su ejército pierde; sin heridas | General por ejército (comandante R4 o gobernante); heridas 0–3, −5 % Mando/herida, vigor −8, calidad ±20 %, recuperación; estado `wounded/convalescing` |
| Retirada / navegación | Retirada <25 % en N1; carta "retirada" en N3; sin navegación táctica | Retirada con huida/persecución; A* en subrejilla 12×9; río solo por 2 puentes; muros/vegetación |
| Batallas | N1 delegada (5 asaltos); N2 mapa táctico (hasta 8 rondas); N3 duelo por cartas (5 cartas, hasta 6 rondas) | N1 campo (5 rondas); N2 asedio (8 rondas, murallas/ciudad); N3 campo 2.5D 4×3 (12 rondas, 200/batallón) |
| Eventos históricos | **36** (1337: 18; 1402: 10; 1453: 8; triggers `year_reached`/`war`) | **0**; solo 4 eventos económicos aleatorios (`abundancia`, `escasez`, `feria`, `calma`) |
| Victoria / derrota de campaña | 3 vías (prestigio 500 mantenido 10 años; conquista ≥70 % = 33/47; supervivencia a 1399) + derrota (extinción dinástica, perder última región) + pantalla | Sin condiciones de fin de campaña ni pantalla; solo `victory_trigger` de batalla N1 (trompeta) |
| Música de fondo | **6 pistas** con SHA-256 en `assets/audio/music/manifest.json`, cableadas a 6 contextos | **0** en r6 (no están en `content/tsb/` ni en el manifest r6; sí en TSB). R7 §1 las está incorporando |
| SFX | 3 tonos sintéticos de UI (click/campana/espada) | 8 OGG de batalla R6 (`approved:false`) + audio de intro |
| Retratos | 14 retratos de soberanos; 175 personajes (sin pool adicional) | 14 soberanos + **140** retratos de corte (14×10) + 1 retrato de consejero + 12 iconos de bienes |
| Sprites de unidades | 473 PNG en `assets/art/sprites` = 235 frames de producción + 235 fuentes en `units/src` + 3 proyectiles | 235 sprites transferidos (frames de producción), 3 proyectiles, 12 tiles |
| Tiles de batalla | 12 | 12 |
| Personajes | 175 (56 gobernantes, 40 parientes, 31 herederos, 23 generales, 10 cónyuges, 7 consejeros, 5 pretendientes, 3 regentes); 143 en facciones de 1337 | ~89 personas iniciales en 14 facciones + nacimientos dinámicos |
| Edificios/mejoras | 9 tipos fijados por `year_data` del escenario (1337: market 42, castle 27, walls 24, shipyard 15, granary 15, workshops 11, cathedral 6, university 4, mine 3); `build_building()` sin UI | 4 mejoras construibles en cola: granary 300 oro/2 PG/2 trim., market 450/2/2, workshops 500/3/3, roads 350/2/2; iniciales solo granary/market/workshops |
| Guardado | `save_version` 1; 3 ranuras + autosave; JSON | `SAVE_VERSION` 5 en r6 (v6 con `population_assignments` en el WIP R7 §4); 3 ranuras + autosave; JSON |
| Idiomas | Español | Español |
| Tests (según reportes) | Suite headless y QA por fases (no re-ejecutada) | R1 194/0, R2 308/0, R3 412/0, R4 553/0, R5 191/0, R6 289/0 (no re-ejecutada) |

**Lectura de la tabla:** ambos parten del mismo mapa de 47 regiones y del mismo elenco de 17 unidades/14 retratos (TSB es el origen del pack). GK2F amplía bienes (12 vs 10), retratos (140 extra), y profundiza mercado/expedición/construcción/IA/batalla N3. TSB conserva ventaja en contenido de campaña (eventos, victoria, facciones jugables, 1402/1453), capas de simulación ausentes en GK2F (población/trabajadores, apoyo regional, cosecha, revueltas, eras) y servicios (música, tutorial, opciones, ejército inicial).

---

## 5. Tabla maestra por dominio

| ID | Dominio | TSB v1 | GK2F (`gk2f-r6`) | Estado | Prioridad | Instrucción R7 |
|---|---|---|---|---|---|---|
| D-01 | Mapa y regiones | 47 regiones, 5 terrenos, adyacencias, 3 capas `year_data`; mapa con brújula/heráldica y tinte estacional; panel de región con trabajadores, edificios, ejércitos, reclutamiento | 47 regiones con polígono, cultura, Köppen, adyacencias; animación de marcha R5, iconos de ejército, tintes; panel → pantallas de gestión | mejor | baja | — |
| D-02 | Escenarios | 1337 activo; 1402/1453 con datos completos en pausa | 1337 activo; 1402/1453 solo stubs congelados | parcial | media | — (TSB-2) |
| D-03 | Facciones jugables | 8 en 1337 (8 en cada escenario) | 1 (Francia); nueva partida fija Francia y dificultad principiante | ausente | **alta** | — (GDD_TSB2 §3.1) |
| D-04 | Población y actividades | 4 clases por región (población/200 trabajadores), split 55/20/15/10 %, ±25 trabajadores/1 PG, efecto real en producción | 3 oficios, 1 por región (1 PG), sin porcentajes; `population` sin uso | ausente | **alta** | **§4** |
| D-05 | Mercado y precios | 10 bienes; precio por inventario con jitter; 5 uds/comerciante; sin precios por zona | 12 bienes; precio base×zona×clima + recargo 20 % interzonal; volumen 5/mercader; `get_best_trade` | mejor | baja | — |
| D-06 | Expediciones | 2 PG, retorno 2 trimestres, ingreso fijo 1,2×precio base, sin riesgo | 2 PG, mercaderes+capital, riesgo por ruta, retorno en oro/mercancías/pérdida | mejor | baja | — |
| D-07 | Edificios | Fijados por escenario; `build_building()` sin llamador UI | Cola de construcción, 4 mejoras, coste oro+PG, 2–3 trimestres | mejor | baja | — |
| D-08 | Ejércitos iniciales | 35 ejércitos / 23.100 hombres en 1337; 13/14 capitales cubiertas; gobernante lidera ejército en capital | 0 ejércitos; 0 guarniciones | ausente | **alta** | **§5** |
| D-09 | Batallón y conteo visible | Tamaños en hombres (200–1.500); "N soldados · moral %"; coste por bloque de 200 | N3: 200/200 visible; N1/N2: `hp` 0–100 (se muestra % de salud en Ejércitos) | parcial | **alta** | **§5** |
| D-10 | Reclutamiento | Sin tope trimestral (pool/oro/bienes); sin PG al reclutar; 1 PG al entrenar | 1 orden/región/trimestre; 1–3 unidades/orden; guarnición máx. 6; 1 PG | distinto | **alta** | **§6** |
| D-11 | Entrenamiento | Sí: +10 exp (0–100), 10 oro/bloque + 1 PG, por tipo o por ejército | No hay acción; `training` fijo (50–86) | ausente | **alta** | **§7** |
| D-12 | Armas / munición | Consume caballos/armas/hierro/madera al reclutar (9 unidades); sin munición de flechas | Sin consumo de bienes al reclutar; sin munición | ausente | **alta** | **§7** |
| D-13 | Batallas N1/N2/N3 | N1 delegada; N2 mapa táctico; N3 cartas (5 cartas, 6 rondas) | N1 campo; N2 asedio; N3 campo 2.5D 4×3 (12 rondas) | distinto | media | — (documentar en GDD) |
| D-14 | Generales, heridas, retirada, navegación | Líder puede morir (15 %); sin heridas; retirada simple; sin navegación | General por ejército; heridas 0–3/vigor/calidad; retirada con persecución; A* 12×9 | mejor | baja | — |
| D-15 | Alianza | Lista persistente; bloquea `already_allied`; **sin años** (GDD decía 3); sin estado visible | Años 1–5 (defecto 3); `until_year`/`years_remaining` en tratados; backend bloquea; UI no deshabilita ni muestra estado en pestaña Alianza; ofertas pendientes solo IA | mejor / parcial | media | **§3** |
| D-16 | Tributo, vasallaje, soborno, paz | Tributo puntual (300/500 oro); sin vasallaje ni soborno; paz sin años forzosos | Tributo por años; vasallaje; soborno; paz forzosa 5 años | mejor | baja | — |
| D-17 | Matrimonio y dinastía | Matrimonio con candidatos, claims y alianza si es gobernante; 5 stats; fertilidad; peste; regencia/interregno | Matrimonio desde Familia (tratado 3 años, +25 relación); vigor; mortalidad por edad; peste 5 %/año; sucesión/regencia; sin consorte | distinto | media | §2 (ejemplo) / — |
| D-18 | Educación | Automática: 1 PG/año, +1 stat (6–16 años) | Acción del jugador: 1 PG, 3 vías (marcial/cortesana/eclesiástica), bonus a mayoría/herencia | mejor | baja | §2 (ejemplo) |
| D-19 | Consejero | Tutorial 9 pasos + avatar heráldico + Saltar; consejo comercial textual; conmutador | Panel de texto en cada pantalla (36 textos) + retrato solo en Economía; sin personaje ni propuestas ejecutables | parcial | **alta** | **§2** |
| D-20 | Música y audio | 6 pistas cableadas por contexto, crossfade, volumen en Opciones; 3 tonos UI | 0 música de fondo en r6; 8 SFX batalla + intro; sin Opciones/volumen | ausente | **alta** | **§1** |
| D-21 | UI / menús | 26 pantallas/overlays: Corte, Opciones, Victoria, ayuda contextual, boletín, crónica, año, tutorial, ejércitos con sprites+conteos | 22 pantallas: intro, new_game, map, council (familia/diplomacia/economía/militar), crafts, market, expedition, build, recruit, army, army_move, attack, battle, governors, bulletin, chronicle, confirm, save_load; sin Opciones/Victoria/Corte/Tutorial; reclutar sin sprites | parcial | **alta** (§6) / media | **§6** |
| D-22 | Guardado | v1; 3 ranuras + autosave; JSON | v5 en r6; 3 ranuras + autosave; JSON; v6 en WIP §4 | igual | baja | §4 |
| D-23 | IA | Utilidad con 3 tipos de orden (mover/reclutar/diplomacia), 2–4 órdenes; sin economía ni construcción | Estratégica completa (economía, construcción, militar, diplomacia, gobernadores); 100 años simulados y calibrados (R5) | mejor | baja | — |
| D-24 | Eventos históricos | 36 (18/10/8) con triggers, efectos, `news` y fuente | 0; 4 eventos económicos aleatorios | ausente | **alta** | — (TSB-2) |
| D-25 | Victoria / derrota | 3 vías + derrota + pantalla | Sin fin de campaña; solo trigger de victoria N1 | ausente | **alta** | — (R8/TSB-2) |
| D-26 | Arte / retratos | 14 retratos de soberanos; 175 personajes sin pool | 14 soberanos + 140 corte + 1 consejero + 12 iconos + intro 12 assets | mejor | baja | — |
| D-27 | Tecnología / eras y requisitos | 3 eras (cortes 1350/1400), `available_from` por unidad, `requires: workshops`, 11/7/12 unidades por era | Sin eras ni requisitos: 17 unidades desde 1337 | ausente | media | — (TSB-2) |
| D-28 | Tutorial | 9 pasos con resaltado y consejero; solo en Principiante | Sin tutorial; solo textos de consejero | ausente | media | — (o §2) |
| D-29 | Unidades y costes | 17; `strength`+multiplicadores; coste oro 20–200 + reclutas 40–250 por bloque | 17; attack/defense/role/`training`; coste factor×15 (45–225) | distinto | baja | §6/§7 |
| D-30 | Espionaje / pacto comercial | Espionaje 6 PG; pacto comercial 6 PG (+25 % comercio) | Ausentes | ausente | media | — (TSB-2) |

---

## 6. Secciones por dominio

### 6.1 Mapa y regiones

- **TSB:** 47 regiones con `adjacency` (media 2,77 vecinos), `terrain` (5), `has_city`; cada región tiene `year_data` para 1337/1402/1453 (`owner`, `population`, `base_wealth`, `buildings`). `data/map_borders.json` (133 KB) y `world_map.gd` (72 KB) dibujan mapa, bordes, nodos, ejércitos, ruta; el panel de región integra mano de obra, edificios (solo lectura), ejércitos y reclutamiento. Semilla de mapa generada por código; tinte estacional conmutable (D-079). Sin animación de marcha.
- **GK2F:** mismas 47 regiones con `polygon`, `label_pos`, `adjacent`, `terrain`, `culture`, `koeppen`, `population`, `base_wealth`, `has_city`, `initial_buildings`. Mapa con animación de marcha Bézier (R5), iconos de ejército/guarnición, humo N3, retratos de corte en mapas limitados. La gestión está separada en pantallas (crafts, market, expedition, build, recruit, army, attack, army_move, governors).
- **Diferencia/estado:** GK2F `mejor` en presentación y navegación; TSB conserva el panel de región unificado y 3 capas de datos de escenario. No hay brecha R7. **Riesgo:** GK2F no usa `population` en economía r6 (ver 6.2).

### 6.2 Economía y población

- **TSB:** `WORKER_POPULATION_PER_UNIT = 200`; `trabajadores = max(4, round(población/200))`; reparto inicial `55 % farmers / 20 % artisans / 15 % merchants / 10 % recruits`; `allocate()` mueve mano de obra entre clases manteniendo el total, cuesta 1 PG por orden y afecta de verdad a:
  - comida = `farmers × terrain_food × harvest_modifier`;
  - bienes = `artisans × 0,6 × (1,2 si workshops)`;
  - comercio = `merchants × 0,4 × rutas(1,0 con mercado/ciudad, 0,6 sin) × (1 + riqueza/100)`;
  - impuestos = `base_wealth × tax_rate × población / 100.000`;
  - apoyo popular (0–100) por región, cosecha anual 0,85–1,15, crecimiento/hambruna, revuelta con apoyo <20 (35 %), mantenimiento 20 oro/200 hombres, recargo 35 % sobre tesoro >8.000.
  - UI: panel de región, botones ±25 trabajadores (= 5.000 personas) por 1 PG. **No hay slider de porcentaje**; el porcentaje es el reparto resultante sobre el total (se muestra el número de trabajadores y el total asignado).
  - Edificios: 9 tipos fijados en `year_data`; `build_building()` existe (coste por tipo, 1 por región+edificio/turno) pero **no tiene llamador en UI**, por lo que en la práctica no se construye.
- **GK2F r6:** `crafts` = 3 oficios (`agriculture`, `crafts`, `commerce`) con salidas base y factores por terreno/cultura/Köppen; `assign_craft()` (1 PG, 1 orden por región, solo jugador/propietario) sustituye el oficio de una región; producción = `base × terreno × cultura × Köppen × mejoras × (1 + bonus gobernador)`; `population` **no interviene**; no hay trabajadores, cosecha, apoyo regional ni revueltas; el apoyo es de facción (0–100, penalización de PG si <25). Mejoras: 4 (granary/market/workshops/roads) con cola y coste oro+PG.
- **Brecha R7 §4:** falta reparto porcentual de población por actividad con efecto en producción. TSB demuestra que el modelo de 4 clases es viable y acoplado a apoyo/reclutamiento; GK2F ya tiene 3 oficios y (en WIP) un reparto `agriculture/crafts/commerce` sumando 100: **debe decidirse si se adoptan las 4 clases de TSB (incluye `recruits` → pool) o se mantiene 3 actividades**; si se mantiene 3, documentar la desviación (el dictamen dice "si el modelo tiene menos rubros, avisar antes de ampliarlo"). Fórmula GK2F actual: `base × factors × (1+bonus)`; el reparto debe entrar como multiplicador/peso por actividad (p. ej. `share/100 × oficio` o rendimientos por trabajador como TSB), con test 100 % agricultura vs 100 % comercio.
- **Guardado:** TSB v1; GK2F r6 v5; R7 §4 en WIP sube a v6 con `economy.population_assignments` y migración de saves.

### 6.3 Mercado, comercio y expediciones

- **TSB:** 10 bienes con `produced_by` (terreno/edificio, producción binaria 1,0 por región que cumpla), inventario por facción (stock inicial 20 de cada bien), precio = `base × clamp(1 + (20 − inventario)/200, 0,7, 1,6)` ±4 %; volumen = comerciantes × 5; sin comerciantes no se opera; pacto comercial da +25 % comercio; expedición: 2 PG, envía cantidad ≤ volumen, retorna a los 2 trimestres con `1,2 × base_price × qty` **sin riesgo**; consejo comercial textual determinista.
- **GK2F r6:** 12 bienes; precio = base × zona cultural × Köppen + recargo 20 % si el bien es de otra zona; `open_market` (1 PG/orden), compra/venta con volumen = mercaderes × 5, stock; expedición con mercaderes+capital, riesgo (zona/terreno/Köppen/caminos), retorno en oro, mercancías o pérdida parcial; `get_best_trade`/`estimate_expedition`; sin pacto comercial.
- **Estado:** GK2F `mejor` en mercado/expedición; `ausente` el pacto comercial (TSB sí). No hay R7 para comercio salvo que §4 cambie la producción (afecta inventario/precios). Prioridad baja/media.

### 6.4 Militar: ejércitos iniciales, reclutamiento, entrenamiento, armas

- **Ejércitos iniciales (R7 §5):** TSB crea ejércitos desde `initial_state.armies` agrupando entradas por región (1337: 35 ejércitos, 38 entradas, 23.100 hombres; Inglaterra 2.400 en 3 regiones, Francia 3.000, HRE 1.600, etc.); el gobernante lidera el ejército de la capital (o el primero si la capital no tiene). 13/14 facciones de 1337 tienen ejército en su capital; **HRE es la excepción** (sus ejércitos están en Baviera/Franconia/Renania; capital Praga). GK2F r6: `new_campaign_game` deja `military = {}` → 0 ejércitos y 0 guarniciones. **Brecha §5 alta**. Recomendación: sembrar ≥1 ejército con batallones de 200 en la capital; para Francia (jugable) y resto de facciones IA; composición coherente con tesoro 8.000 y coste factor×15 (p. ej. 2–3 batallones); usar `spawn_army` (hoy solo IA/QA) o un constructor de mundo equivalente.
- **Conteo de batallones (R7 §5):** TSB almacena `size` en hombres por unidad (p. ej. 800 arqueros = 4 bloques de 200), muestra "N soldados · moral %" y coste "oro/bloque (200 hombres)"; no muestra `200/200` por batallón porque el batallón no es una instancia separada (se fusiona por tipo). GK2F r6: N3 tiene batallones de 200 con `members/members_max` y número visible; N1/N2 usan `hp` 0–100 y la UI de Ejércitos/Atacar muestra salud (`hp/hp_max`) → el usuario ve "100 % de salud". **Brecha §5 alta**: unificar representación a `N/200` (soldados actuales/200) en Ejércitos y textos; conservar `hp` interno si hace falta, pero no mostrarlo como salud de tropas. TSB no sirve como modelo de UI `N/200`; sí como modelo de "hombres" y de ejército inicial.
- **Reclutamiento (R7 §6):** TSB: `recruit(faction, region, unit, amount)` con `amount` en hombres; coste = `ceil(amount/200)` bloques × oro de la unidad; consume pool regional (`recruit_pool`), oro y `recruit_goods` (caballos/armas/hierro/madera según unidad); **sin límite por trimestre** ni coste PG; crea/une al ejército de la región; descuenta 1 de apoyo. GK2F r6: `recruit(faction, region, unit, qty)` con `qty` = nº de batallones; `qty` 1–3 (`max_per_order`), 1 orden por región/trimestre (`military_recruit:<region>`), guarnición máx. 6, 1 PG; coste `cost_gold × qty`; **sin consumo de bienes**; la UI abre con cantidad 1 y máximo 3 (`recruit_screen.gd`: `qty` por defecto 1), de ahí la percepción de "1 batallón por provincia" en la prueba en vivo. La instrucción §6 pide **4 batallones/provincia/trimestre** y rechazo claro del 5.º; debe corregirse el tope (hoy 3 por orden y 1 orden por región) y reiniciarse por trimestre (la orden ya es por trimestre; comprobar el contador). **TSB no tiene el límite de 4**, por lo que el diseño del tope es nuevo.
- **Menús visuales (R7 §6):** TSB `army_management.gd` ya muestra por tipo de unidad sprite `march_1`, nº de unidades (`count`), hombres, fuerza, moral/experiencia medias, y botones Reclutar/Entrenar/Disolver; `region_panel` recluta sin sprite. GK2F r6 `recruit_screen` lista unidades con stats y oro, **sin sprites ni conteo de batallones por tipo**. Precedente directo para §6: reutilizar `sprite_sheet` de `units.json` y `get_faction_army_summary` (TSB) / `get_armies` (GK2F) para mostrar sprites + "N batallones de X".
- **Entrenamiento (R7 §7):** TSB: `train_unit` (+10 exp por acción a todas las unidades de un tipo, oro = 10 × bloques de 200 + 1 PG, tope 100) y `train_army` (+10 exp a todas las del ejército por 50 oro + 1 PG); la experiencia entra en el poder de batalla (`veterancy = 1 + (exp−50)/200`). GK2F r6: `training` es atributo fijo de unidad (50–86), no hay acción; el poder N3 usa `training`/`morale`/`attack`… **Brecha §7 alta**. Diseño sugerido: acción por batallón/tipo con coste oro+PG, subir `training` (o un `experience` 0–100) con tope y efecto medible en `_unit_power`/N3 `_unit_power`; documentar fórmula.
- **Armas y munición (R7 §7):** TSB consume bienes **al reclutar** (9 unidades: caballos para caballería, armas para infantería pesada a pie, hierro+madera para bombarda, madera+hierro para carro húsita); **no hay stock de flechas ni consumo en batalla** (los proyectiles `flecha/virote/piedra` son solo visuales: `battle_sprites.gd` `PROJECTILE_BY_UNIT`). GK2F r6: `armas`/`caballos` existen como bienes producibles/comerciables pero **no se consumen en ningún sistema** (grep en `autoload/` de r6: sin `recruit_goods`/consumo); no hay munición. **Brecha §7 alta**: crear stock de armas/munición por ejército/batallón (mínimo flechas para arqueros), consumo en batalla (N3 y/o N1/N2) y penalización definida sin munición; documentar costes y efectos. TSB aporta el precedente de consumo de bienes por bloque de 200 (reclutamiento), no el de munición.

### 6.5 Batallas N1/N2/N3, generales, retirada, navegación

- **TSB:** N1 delegada: 5 asaltos, retirada si efectivos <25 % o moral rota (<0,3), muerte del líder del perdedor con 15 %; N2 mapa táctico por rondas (8) con objetivos/terreno; N3 duelo por cartas (`carga`, `disparo`, `formacion`, `finta`, `retirada`; mano 2, +1 si Mando mayor), hasta 6 rondas; sin navegación; retirada ordenada reduce bajas ×0,5 y escapa si <40 %. Panel N2/N3 (según manual) muestra hombres, armas, apoyo, moral, entrenamiento y comandante; **el estado "herido" no existe en código**.
- **GK2F r6:** N1 campo abierto con fórmula de poder y 5 rondas; N2 asedio (murallas/ciudad, desgaste); N3 campo 2.5D 4×3 con posiciones continuas, 8 direcciones, A* 12×9, puentes, bloqueo/melee/flanqueo, retirada con huida y persecución, 12 rondas; generales por ejército con heridas/vigor/calidad ±20 %, `wounded/convalescing`; 200 miembros visibles.
- **Estado:** `distinto` en N3 (cartas vs 2.5D) y `mejor` en generales/retirada/navegación. **No hay instrucción R7** que pida cambiar batallas. **Recomendación:** actualizar `GDD_TSB2` §7 y `GDD_Motor` para describir N3 2.5D como diseño vigente (evitar contradicción con "cartas" y con TSB v1); no reintroducir cartas salvo decisión expresa.

### 6.6 Familia y sucesión

- **TSB:** 175 personajes; 5 stats (command/intrigue/charisma/loyalty/education); matrimonio (10 PG) con candidatos, claims (0,5) y alianza si un contrayente es gobernante; fertilidad (base 12 %/trimestre), mortalidad por edad/enfermedad, Peste Negra (muertes de parientes con 20 % por facción y evento histórico 1348 −35 % población), educación automática de menores 6–16 años (1 PG/año, +1 stat), consorte: "pasar tiempo" 2–3 PG, una vez/trimestre, +18 % fertilidad 3 trimestres y +2 prestigio, sucesión con regencia (14 años), interregno 2 años, extinción = derrota.
- **GK2F r6:** ~89 personajes iniciales + nacimientos; edad/sexo/vigor (pérdida anual, vejez), mortalidad por tabla de edad, peste anual 5 % (+8 % mortalidad), matrimonio (desde Familia, tratado 3 años, +25 relación), educación a elección del jugador (3 vías, 1 PG; bonus a mayoría y herencia), sucesión D-068f (hijos adultos → menores → parientes → cortesanos; cónyuge excluido), regencia (penalización Mando/prestigio). **No hay acción de consorte ni claims por matrimonio** (estos últimos son `casus_belli` por eventos/paz rota/tributo).
- **Estado:** GK2F `mejor` en educación/vigor/retratos; TSB conserva consorte, claims y fertilidad explícita. Prioridad media (fuera de R7 salvo el ejemplo de §2 "educar heredero", que **ya existe** en GK2F: `Family.educate(fid, child_id, education)`).

### 6.7 Diplomacia

- **TSB:** 7 acciones + espionaje: alianza 8 PG (sin duración; `already_allied`; ruptura al declarar guerra), matrimonio 10 PG, pacto comercial 6 PG (+25 % comercio), exigir tributo 5 PG (oro único 500), ofrecer tributo 3 PG (300), declarar guerra 0 PG (sin casus belli −25 prestigio), proponer paz 4 PG, espionaje 6 PG (intel/sabotaje); relaciones −100..+100; aceptación por relación + perfil + fuerza; gating 1 acción/turno por objetivo (`can_use_action`).
- **GK2F r6:** alianza 1 PG, 1–5 años (defecto 3), `until_year`/`years_remaining`, `already_allied` y relación mínima; matrimonio (Familia, 3 años); tributo por años (100–400 oro/año), vasallaje (poder 2:1), soborno (200 oro), paz forzosa 5 años y ruptura con penalizaciones, casus belli (tributo impagado, paz rota, claim); gobernadores/comandantes; apoyo de facción; ofertas entrantes de la IA. **Sin** pacto comercial, espionaje, tributo puntual.
- **Alianza (R7 §3) en detalle:** r6 ya persiste y muestra años en "Tratados" (`get_treaties` + `diplomacy.treaties.alliance` + "· N años" en UI); `evaluate_alliance` rechaza `already_allied`; `propose_alliance` no consulta `offers` pendientes (solo la IA usa `_has_pending_offer`); la pestaña Alianza no muestra el estado actual del objetivo ni deshabilita el botón. TSB no tiene años; su único aporte es el bloqueo `already_allied`. **Acción §3:** estado visible por objetivo ("Aliados (N años restantes)"), deshabilitar propuesta si aliado o pendiente con motivo, expiración al cumplir `until_year` (ya existe en `_expire_event`/`resolve_quarter`), tests de aceptación/duplicado/expiración.
- **Brechas fuera de R7:** espionaje y pacto comercial (TSB sí) → media; tributo puntual no es necesario (GK2F tiene por años). `ausente`/`mejor` según ítem.

### 6.8 Consejero

- **TSB:** `advisor_panel.gd`: panel de tutorial ("EL CONSEJERO", avatar escudo heráldico, paso X/Y, título, texto, objetivo, Saltar); se activa en Principiante y conmutable en Consejo; 9 pasos (`data/tutorial_script.json`: mapa/región, trabajadores, familia/consorte, diplomacia, mercado, ejército, primera batalla, terminar turno, guardar). No hay retrato de personaje ni propuestas ejecutables; el consejo del Mercado es texto calculado del estado.
- **GK2F r6:** `UI.create_advisor_panel(context_id)` añade "CONSEJERO" + `advisor` de `es.json` en cada pantalla base; toggle HUD "Consejero: ON/OFF"; `sync_advisor_portrait` muestra `advisor_economy.png` **solo** en contextos de Economía (mercado, crafts, expedición, construcción). Sin propuesta accionable ni botón "Hacerlo"; sin retrato en el mapa; sin tutorial.
- **Brecha R7 §2 alta:** crear personaje consejero con retrato del pool R6 (`content/tsb/data/court_portraits.json`, primera coincidencia, fallback) visible en el mapa; en cada menú principal una propuesta accionable con botón "Hacerlo/Ejecutar" (educar heredero → `Family.educate`; alianza → `Diplomacy.propose_alliance`; expedición → `Economy.send_expedition`; reclutar/entrenar → `Military.recruit`/nueva acción de entrenamiento §7); en dificultades altas, consejo sin ejecución directa (documentar). TSB no sirve como modelo de propuesta accionable; sí como UI de tutorial y como texto de recomendación.

### 6.9 Música y audio

- **TSB:** 6 pistas (`menu_consort` 80 s, `map_estampie` 72 s, `battle_n2_march` 64,3 s, `battle_n3_combat` 65,5 s, `year_end` 43,6 s, `end_fanfare` 36 s), CC0 originales, manifest con SHA-256; `audio_manager.gd` con contextos `menu/map/battle_n2/battle_n3/year_end/end`, crossfade 1,5–2,0 s, buses Master/Music/SFX, volumen persistido; `play_music` llamado en `game_state` (map, end), `battle_manager` (battle_n2, battle_n3), `turn_manager` (year_end); 3 SFX sintéticos de UI.
- **GK2F r6:** **no hay música de fondo** (no existe `music_manager` en r6; `content/tsb/art/audio` solo contiene `sfx/` con 8 OGG de batalla; el manifest r6 no tiene bloque `music`). Sí hay audio de intro (Cantiga, provisional) y 8 SFX de batalla posicionales (R6, `approved:false`). No hay pantalla de Opciones ni control de volumen.
- **Brecha R7 §1 alta:** copiar las 6 pistas desde TSB (copia literal), registrarlas en manifest con SHA-256, cablear loop por pantalla (mapa/gestión/batalla/fin de año/fin), volumen y control en Opciones. El WIP ya añade `autoload/music_manager.gd` y las pistas; **no se auditó**. Nota: en TSB `year_end` y `end_fanfare` son `loop:false`; en el bloque `music` del WIP GK2F aparecen `loop:true` — revisar si es intencional (R7 §1 pide loop de fondo; para fin de año/fin puede ser one-shot).

### 6.10 UI y menús

- **TSB (26 pantallas/overlays + tooltip; 27 `.tscn`):** main_menu, scenario_select, options_menu, world_map, region_panel, council_menu, court_overview ("La Corte"), family_tree, diplomacy_screen, military_screen, army_management, attack_screen, economy_screen, market_screen, battle_report, tactical_map, close_combat (UI), year_end_report, quarterly_bulletin, chronicle_screen, victory_screen, save_load_screen, help_overlay, context_help_overlay, order_confirmation, tutorial_highlight (+ `ui_manual` como helper); widgets (advisor_panel, portrait_frame, heraldry_shield, map_tooltip, parchment_backdrop, font_scaler).
- **GK2F r6 (22):** intro, main_menu, new_game, save_load, map, council (pestañas), family, diplomacy, crafts, market, expedition, build, recruit, army, army_move, attack, battle, governors, bulletin, chronicle, confirm, base.
- **Diferencias:** GK2F no tiene Opciones (volumen, pantalla, tinte), Victoria/derrota, Corte (resumen de casa), tutorial, ni selector de escenario/facción/dificultad (nueva partida fija Francia/Principiante). GK2F sí tiene intro, gobernadores, crafts/expedición/construcción como pantallas propias y ayuda contextual "?". TSB tiene ejércitos con sprites+conteos; GK2F reclutar sin sprites (R7 §6). Estado `parcial`; prioridad alta en §6 (sprites+conteos), media en Opciones (parcialmente §1 volumen) y en Corte/Tutorial/Victoria (fuera de R7).
- **Nota R7 §6:** TSB `army_management` es el precedente visual directo. GK2F `units.json` ya trae `sprite_sheet` (235 frames) y `recruit_screen` puede reutilizarlos.

### 6.11 IA

- **TSB:** `ai_brain.gd` por utilidad: mueve ejércitos solo contra facciones en guerra, recluta 200 hombres de la mejor unidad si oro ≥300 y hay slot, y diplomacia (paz, alianza, pacto comercial, guerra si ventaja >1,2×, matrimonio); 2–4 órdenes; perfiles aggressor/merchant/dynastic/survivor/balanced; dificultad modula agresividad (0,75 principiante); sin economía/construcción/impuestos.
- **GK2F r6:** IA estratégica (R5) con decisiones anuales de reclutamiento, política fiscal/limosna, objetivos de ejército, gobernadores/comandantes; IA económica (construcción, impuestos), militar (reclutar/formar/mover/atacar), diplomática (alianzas anti-líder, tributos, vasallaje, sobornos, ofertas, paz), conquista/eliminación; simulación de 100 años (400 trimestres) con métricas (68 guerras, 465 paces, 151 alianzas, 292 cambios de dueño; 14/14 facciones activas en diplomacia/guerra).
- **Estado:** GK2F `mejor`; no hay brecha R7. TSB mantiene presupuesto de 2 s para 14 facciones; GK2F R5 midió 100 años en ~38 s (IA+economía+militar+dip.).

### 6.12 Guardado

- **TSB:** `SAVE_VERSION=1`; `user://saves/<slot>.json`; `autosave`, `slot_1..3`; autosave tras cada turno resuelto; guarda estado completo (incl. trabajadores, ejércitos, tratados, crónica, tutorial); validación de versión y defaults; tests de roundtrip/hash.
- **GK2F r6:** `SAVE_VERSION=5`; `user://saves/<slot>.json`; 3 ranuras + Autosave (R5); migración desde versiones anteriores con defaults; roundtrip y continuación (R5). WIP R7 §4 → v6 con `population_assignments` (migración v5→v6 con defaults 100 % oficio histórico). 
- **Estado:** `igual`; R7 §4 exige bump/migración y ya está en curso. Único matiz: si §4 adopta 4 clases en vez de 3 oficios, el esquema v6 debe reflejarlo antes de cerrar.

### 6.13 Arte y retratos

- **TSB:** 14 retratos de gobernantes (PNG 256×256, 14 personajes con `portrait`), 17 sets de sprites (235 frames de producción + 235 fuentes en `units/src` + 3 proyectiles = 473 PNG en `sprites/`), 24 PNG de batalla, 12 tiles, 1 mapa; 175 personajes: el resto usa placeholder de iniciales/heráldica (`portrait_frame.gd`); 6 pistas de audio.
- **GK2F r6:** 14 retratos de soberanos + **140 retratos de corte** (14 facciones × 10 roles, `approved:true`), 1 retrato de consejero (`advisor_economy.png`), 12 iconos de bienes, 1 fondo de mercado, 235 sprites de unidades transferidos, 3 proyectiles, 12 tiles, intro cinemática (12 assets, `approved:true`), 8 SFX de batalla (`approved:false`), 6 pistas de música (solo TSB/ WIP). Mapeo determinista en `court_portraits.json` (28 reglas, fallback).
- **Estado:** GK2F `mejor` en cobertura de retratos; `igual` en arte de unidades/tiles (mismo origen). **Nota R7 §2:** el pool de corte ya está listo para el retrato del consejero; el rol `consejero` existe (varón ≥50) y `dama` como fallback.

### 6.14 Campañas, eventos y victoria/derrota

- **TSB:** 3 escenarios en datos (1337 "Dos Coronas", 1402 "El Choque de Imperios", 1453 "El Ocaso y el Alba"); solo 1337 activo (`ENABLED_SCENARIO_IDS`); 1402/1453 "EN PAUSA" con datos completos (21 facciones cada uno, 36/35 ejércitos, eventos propios). 36 eventos históricos (1337: 18, 1402: 10, 1453: 8) con triggers `year_reached`/`war`, efectos (`casus_belli`, `relation_modifier`, `prestige_modifier`, `army_loss`, `gold_modifier`, `population_modifier`, `stability_modifier`, `peace`) y `news` + fuente. Victoria: prestigio 500 mantenido 10 años, conquista ≥70 % (33/47; `control_pct` en 1402/1453), supervivencia al año final; derrota: extinción dinástica, pérdida de la última región; pantalla `victory_screen` (VICTORIA/DERROTA con motivo y stats). coronas: umbral 2 en los escenarios (`victory.crowns`) aunque la comprobación de código no las usa en 1337 (solo prestigio/conquista/supervivencia).
- **GK2F r6:** `campaigns.json` con 3 entradas: `dos_coronas_1337` activa (1337–1399) y `resplandor_este_1402` (1402–1420) / `ocaso_alba_1453` (1453–1480) `enabled:false`, `frozen:true`, sin dataset de regiones/ejércitos/eventos. **0 eventos históricos**; solo 4 eventos económicos aleatorios en `economy.json` y boletín de "Eventos". **No hay condiciones de victoria/derrota de campaña ni pantalla de fin**; `victory_trigger` es solo un evento de batalla N1 (trompeta). El GDD_TSB2 §3.1 promete 12–16 eventos históricos y victoria "heredada de TSB"; §11 roadmap R5 "Dos Coronas completa + eventos" no está cumplido en r6.
- **Estado:** `ausente` en eventos y en victoria/derrota; `parcial` en escenarios. **Backlog alta para R8/TSB-2** (no cubierto por R7 §1–§7). Recomendación: portar `events_1337.json` (18 eventos) con triggers/efectos equivalentes en el turn engine, y implementar las 3 condiciones de victoria + derrota + pantalla; decidir si las coronas se usan. Para 1402/1453, reutilizar los datasets de TSB (regiones `year_data`, facciones, ejércitos, eventos) cuando se descongelen.

### 6.15 Tecnología, unidades y disponibilidad

- **TSB:** 3 eras (I: <1350; II: 1350–1399; III: ≥1400) y `available_from` (p. ej. piquero suizo 1386, bombarda 1350, arcabucero 1440, jenízaro 1365, carro húsita 1419); 11 unidades disponibles en era I, 7 en II, 12 en III (una unidad puede abarcar varias eras); `requires: workshops` para bombarda y carro; `faction_tags`; `strength` + multiplicadores (`vs_cavalry`, `vs_infantry`, `vs_ranged`, `in_mountain`, `siege`, `defense`) usados en N1/N2/N3; coste oro 20–200 + reclutas 40–250 por bloque.
- **GK2F r6:** 17 unidades con `factor`, `cost_gold = factor×15` (45–225), `attack`/`defense`/`role`, `health 100`, `morale 70`, `training` fijo, `move`, `favorable_terrain`; **sin era, `available_from` ni requisitos** → desde 1337 se pueden reclutar jenízaros, arcabuceros, bombardas, etc. (en 1337 solo deberían estar las 11 de era I según TSB).
- **Estado:** `ausente` el gating (media, fuera de R7); `distinto` en atributos. Recomendación TSB-2: añadir `era`/`available_from`/`requires` a `units.json` y filtrar en `recruit_screen`/`recruit`/IA; no es R7 pero afecta la coherencia histórica de la campaña 1337.

---

## 7. Priorización final (backlog)

### 7.1 Alta — cubierto por R7 y esperado en esta ronda

| # | Ítem | R7 | Dirección sugerida | Precedente TSB |
|---|---|---|---|---|
| A1 | **Música de fondo**: 6 pistas TSB en manifest SHA-256, loop por pantalla (mapa, menús, batalla, fin de año, fin), volumen y Opciones | §1 | Copia literal; mapear contextos `menu/map/battle_n2/battle_n3/year_end/end`; un solo reproductor con crossfade; control de volumen persistido; cuidar `loop` de year_end/end_fanfare | `audio_manager.gd`, `data/audio_tracks.json` |
| A2 | **Consejero-personaje**: retrato desde mapa + propuesta accionable por menú principal + botón "Hacerlo" | §2 | Retrato del pool R6 (`court_portraits.json`, fallback documentado); propuestas: educar heredero (`Family.educate`), alianza (`Diplomacy.propose_alliance`), expedición (`Economy.send_expedition`), reclutar/entrenar; en dificultad alta, solo consejo; tests de efecto | No hay equivalente; UI de tutorial (`advisor_panel.gd`) y consejo comercial |
| A3 | **Reparto de población por actividad** con impacto en producción y save v6 | §4 | Adoptar 4 clases de TSB (campesinos/artesanos/comerciantes/reclutas) o justificar 3 oficios; sliders/porcentajes que sumen 100 por región; fórmula documentada; migración; test 100 % agricultura vs 100 % comercio | `economy_system.gd` (`WORKER_CLASSES`, `allocate`, `_region_output`), `region_panel.gd` |
| A4 | **Ejército inicial en la capital** y batallones 200 con conteo `N/200` | §5 | Sembrar ≥1 ejército de batallones de 200 en la capital (Francia y resto); quitar el `% de salud` de tropas en Ejércitos/Atacar; `tipo · N/200 · moral · estado`; tests de nueva partida | `data/scenarios/scenario_1337.json` + `game_state._build_armies` (35 ejércitos/23.100 hombres) |
| A5 | **Reclutamiento 4/provincia/trimestre** + menús con sprites y conteo por tipo | §6 | Subir el tope a 4/provincia/trimestre (hoy 3 por orden y 1 orden/región); 5.º rechazado con motivo; reinicio por trimestre; sprites de `units.json` y "N batallones de tipo X"; tests | `army_management.gd` (sprite + conteos), `military_system.recruit` (sin tope) |
| A6 | **Entrenamiento** de tropas con efecto medible | §7 | Acción por batallón/tipo (oro+PG, tiempo), subir `training`/`experience` con tope; efecto en `_unit_power`/N3; UI y docs de costes | `train_unit`/`train_army` (+10 exp, 100 tope, 10 oro/bloque+1 PG) |
| A7 | **Armería/municiones**: stock por ejército/batallón; flechas consumidas en batalla; penalización sin munición | §7 | Stock inicial y compra; consumo por ronda/volea; penalización definida (p. ej. −50 % daño a distancia o conversión a melee); UI de armería; tests | Precedente de consumo de bienes al reclutar (`recruit_goods`), **no** de munición (TSB no la tiene) |

### 7.2 Media — R7-adyacente o R8/TSB-2

| # | Ítem | R7 | Nota |
|---|---|---|---|
| M1 | **Alianza §3**: estado "Aliados (N años restantes)" en ficha/listado por objetivo, botón deshabilitado con motivo si aliado o oferta pendiente, expiración comprobada, tests | §3 | Backend r6 ya tiene años (1–5, defecto 3) y `already_allied`; falta estado por objetivo y gating de ofertas pendientes. TSB no tiene años |
| M2 | **Eventos históricos** (al menos los 18 de 1337) con triggers `year_reached`/`war`, efectos y noticias | — | GDD_TSB2 §3.1 los promete; hoy 0. Portar `data/events_1337.json` a `content/tsb/data/events_1337.json` + resolver en turn engine; tests por año/guerra |
| M3 | **Victoria/derrota de campaña**: prestigio 500/10 años, conquista ≥70 %, supervivencia a 1399; extinción/last region; pantalla | — | Sin fin de campaña en r6. Reutilizar `victory_screen` de TSB como referencia funcional (no copiar código/arte) |
| M4 | **Facciones jugables**: 8 de 1337 (GDD_TSB2 §3.1) y selector de facción/dificultad | — | Hoy solo Francia/Principiante. Cambio de UI `new_game` + `factions.json` `playable` + tests |
| M5 | **1402/1453**: descongelar con datos de TSB o retirar stubs del selector | — | TSB tiene 21 facciones/36-35 ejércitos/eventos; GK2F solo metadatos |
| M6 | **Pacto comercial y espionaje** | — | TSB los tiene; GK2F no. Si no entran, documentar que no son paridad GK2 (el GDD motor no los lista) |
| M7 | **Gating por eras/`available_from`/`requires`** de unidades | — | TSB: 11 unidades en era I; GK2F permite todas en 1337. Añadir campos a `units.json` y filtro en recluta/IA; avisar si cambia balance |
| M8 | **Opciones**: pantalla con volumen música/SFX, pantalla completa, tinte estacional | §1 (parcial) | R7 §1 pide control de volumen "en Opciones si no existe"; no hay pantalla en r6 |
| M9 | **Tutorial de 9 pasos** con resaltado y consejero | — (o §2) | Hoy solo textos de consejero; TSB tiene `tutorial_script.json` + highlight |
| M10 | **Consorte** ("pasar tiempo", bonus fertilidad) y claims por matrimonio | — | TSB sí; GK2F no. Valorar coste/beneficio frente a GK2 |
| M11 | **Campaña N3**: documentar 2.5D vs cartas y actualizar `GDD_TSB2 §7` | — | Evitar contradicción documental; no reintroducir cartas sin decisión |

### 7.3 Baja — GK2F ya igual o superior

- Mercado/precios por zona×clima, expediciones con riesgo, cola de construcción, gobernadores/comandantes, apoyo de facción, educación 3 vías, tributo/vasallaje/soborno, IA estratégica, heridas/retirada/navegación N3, retratos de corte (140), intro, ayuda contextual.
- Guardado multi-slot (igual); mapa/regiones (GK2F con polígonos y animación).
- Ajustes de documentación: `GDD_TSB2 §2` sobrestima "70-75 regiones" (hay 47) y "8 facciones jugables" (hoy 1); `§7` describe N3 por cartas (hoy 2.5D); `§11` R5 promete eventos/tutorial no presentes. Actualizar al estado real.

### 7.4 Recomendación de secuencia

1. **Cerrar R7 §1–§7** con foco en no romper lo que ya funciona (mercado/IA/N3) y en reutilizar arte/datos existentes (directiva de ahorro: no generar arte nuevo para §2/§6; sprites y retratos ya existen).
2. **R8/TSB-2 (contenido y cierre de campaña):** eventos históricos 1337, victoria/derrota, 8 facciones jugables, gating de eras, tutorial, opciones; después 1402/1453.
3. **No perseguir paridad literal con TSB v1:** donde TSB está por detrás (mercado, IA, heridas, retirada, retratos, guardado) GK2F ya es mejor; donde TSB tiene diseño propio valioso (población/trabajadores, eventos, victoria, facciones) conviene portarlo con las fórmulas propias de GK2F y tests de paridad.

---

## 8. Recomendaciones transversales alineadas a R7

1. **§1 Música:** usar las 6 pistas TSB (ya seleccionadas, CC0) sin regenerar; registrar SHA-256 y `approved:false` mientras no haya aprobación explícita; mapear contextos y evitar solapamiento con el audio de intro; volumen −14 LUFS de referencia y control en Opciones. Verificar `loop` de `year_end`/`end_fanfare`.
2. **§2 Consejero:** reutilizar retrato del pool R6 (cero coste de arte); diseñar propuestas como datos (por pantalla/contexto) con una "acción ejecutable" que llame a la API real y devuelva resultado; en dificultades altas desactivar ejecución directa y dejar solo consejo; tests de efecto (p. ej. `Family.educate` sube atributo).
3. **§3 Alianza:** mantener el modelo de años de GK2F (defecto 3, rango 1–5); mostrar "Aliados (N años restantes)" por objetivo y en el listado; bloquear propuesta si aliado u oferta pendiente; expiración ya existente; tests de los tres flujos.
4. **§4 Población:** documentar fórmula y migración; decidir 4 clases (TSB, incluye reclutas) vs 3 oficios; evitar duplicar el oficio único (`craft`) con el reparto porcentual o definir cómo conviven (p. ej. `craft` como oficio dominante y porcentajes como reparto); tests 100 % agricultura vs 100 % comercio con producción distinta; save v6.
5. **§5 Ejércitos iniciales:** crear ejército(s) en la capital con batallones de 200; documentar composición y coste (Francia 8.000 oro); mostrar `N/200` y no `%`; no usar `% de salud` para tropas; tests de nueva partida y de bajas 200→134.
6. **§6 Reclutamiento:** tope 4/provincia/trimestre (revisar el 3 actual y el `order_id` único por región); 5.º rechazado con motivo; contador por trimestre; UI con sprites y conteo por tipo (reutilizar `sprite_sheet` existente); tests.
7. **§7 Entrenamiento/armas:** efectos medibles (exp/training) en la fórmula de poder; armería con stock por ejército/batallón; flechas consumidas en batalla y penalización documentada; UI con costes/efectos; no tocar escenarios congelados salvo bug.
8. **§9 REA:** fuera de este MD; cualquier hallazgo de GK2 (REA) debe contrastarse con este inventario, pero **no** copiarse a `content/tsb/` ni a la documentación como material REA. Este documento no contiene material REA.
9. **§8 (este MD):** mantenerlo vivo: cuando R7 cierre, actualizar los estados "ausente" que hayan pasado a "parcial/mejor" y enlazar los reportes/evidencias de R7 (`docs/qa/evidence/r7/`).

---

## 9. Evidencia, reproducibilidad y trazabilidad

- **Índice de evidencia y comandos de solo lectura:** `docs/qa/evidence/r7/tsb_compare_evidence.md` (rutas, comandos, métricas, snapshot del árbol R7, integridad TSB).
- **Cifras:** todas las tablas de §4/§5 salen de los JSON citados en §3 y de los GDScript citados; los conteos se obtuvieron con Python (`json.load`) y no se transcriben volcados masivos de código.
- **Integridad TSB:** `files=6053`, `bytes=2571107754`, sin altas/bajas/cambios frente al baseline de R6; sin `.git` nuevo en la raíz de TSB; sin escrituras en `C:\Proyectos\TSB`.
- **Sin REA:** no se ejecutó REA ni se leyó contenido de `docs/rea/` o del binario GK2.
- **Sin commits/tags:** este MD y su nota de evidencia son los únicos artefactos nuevos de este encargo; `tests/run_r7_tests.gd` y el código no se tocaron.
- **Pendiente de verificación de runtime:** las afirmaciones "ausente/parcial" de música, consejero, población, ejércitos iniciales, reclutamiento, entrenamiento y munición deben re-verificarse con la suite y capturas de R7 cuando cierre el WIP.

---

*Análisis R7 §8 elaborado por el agente `tsb-compare` (DSH) el 2026-12-30. Base `gk2f-r6` (`e467e68`); TSB v1 en `C:\Proyectos\TSB\sovereigns-blood`; solo lectura. Documento de diseño/QA, sin material REA.*
