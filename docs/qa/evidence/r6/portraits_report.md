# R6 §10 — Retratos de corte (140) · Informe de cableado UI

- **Fecha:** 2026-12-29 (America/Mexico_City)
- **Repo:** `C:\Proyectos\gk2f` — baseline `e4e0e84` (tag `gk2f-r5`); **sin commit ni tag nuevos**
- **Alcance:** R6 §10 (cableado UI de los 140 retratos del pool) y §11 (aceptación de retratos: «Todos los personajes con retrato del pool; sin placeholders de iniciales»)
- **Decisión del usuario:** **APROBADO** (todos los personajes del juego muestran un retrato del pool `content/tsb/art/portraits/court/<faction>_<role>.png`, sustituyendo placeholders de iniciales)
- **Estado:** implementado y verificado — R6 headless **121/0**, R6 UI smoke GUI **161/0** (14 capturas), R4 UI smoke **508/0/31**, R4 harness **553/0**, R5 UI smoke **240/0**, R5 harness **191/0**. Todo verde en la pasada final (ver §6 y §8: la incidencia transitoria R5 de la primera pasada la resolvió el root actualizando las expectativas de intro y el contrato R5-189).

---

## 1. Resumen de la solución

1. **Mapeo en datos, no en UI:** `content/tsb/data/court_portraits.json` declara las 14 facciones, los 10 roles del pool, los alias de rol (es/en), las pistas de sexo por alias y **28 reglas ordenadas** (`when` → `pool_role`). La UI solo llama a `ui/court_portrait_map.gd`.
2. **Helper único:** `ui/court_portrait_map.gd` (`class_name CourtPortraitMap`, sin autoload nuevo) carga el JSON y `content/tsb/art/manifest.json` (assets `kind: court_portrait`, `approved:true`, PNG existente), resuelve `(facción, personaje, rol de contexto) → ruta`, cachea resoluciones y texturas, y construye marcos `PanelContainer + TextureRect` de 96 px (+8 de marco = 104) con borde del color de la Casa. Nunca usa iniciales; fallback en cadena y sin errores.
3. **Pantallas cableadas:**
   - `ui/screens/family_screen.gd`: árbol (gobernante TSB 256×256 + pool para cónyuge, heredero, hijos, parientes y cortesanos), pestaña Matrimonio (candidato/a con retrato junto a su botón) y pestaña Educación (hijo/a menor con retrato). Se eliminaron `PortraitInitials`, `PortraitPlaceholder` e `initials_of` de esta pantalla.
   - `ui/screens/governors_screen.gd`: candidatos a gobernador (contexto `governor`), candidatos a comandante (contexto `commander`), región con gobernador, resumen de gobernadores activos, ejército con comandante asignado o con el gobernante por defecto (TSB), y ficha de selección con retrato.
   - `ui/screens/diplomacy_screen.gd`: el soberano de la Casa conserva su retrato TSB (`get_ruler_portrait_path`, nodo `PortraitTexture`); si no hay TSB (p. ej. tras heredar) cae al pool (`ruler`). Se añaden cónyuge y heredero de la Casa con el pool (`spouse`/`heir`), que no tienen retrato TSB. Se eliminó `PortraitInitials` de esta pantalla.
   - `ui/screens/army_screen.gd`: cada ejército muestra a quien lo manda — comandante asignado con retrato del pool (contexto `commander`) o gobernante por defecto con su TSB (`get_commander_portrait_path`) — y la línea `military.commander_line` («Comandante: … · Mando …»).
   - `ui/screens/council_screen.gd`: **sin cambios**; no muestra personajes del juego (solo el Consejero de UI y acciones de ministerio). No usa iniciales.
4. **Convivencia TSB + pool:** los retratos TSB de los 14 gobernantes (y el del comandante por defecto) se conservan tal cual; el pool cubre a todos los demás personajes y hace de fallback del gobernante cuando no hay TSB. Detalle en §5.
5. **`map_screen.gd` / `map_view.gd` no se tocaron** (fuera de propiedad). El mapa sigue mostrando el placeholder de iniciales del gobernante heredado, que el UI smoke R4 exige (`PortraitInitialsLabel` = «J», `PortraitPlaceholder`); ver §7 y §9.
6. **QA:** test headless `tests/r6/r6_portraits_test.gd/.tscn` y UI smoke GUI `tests/r6/r6_portraits_ui_smoke.gd/.tscn`; evidencias y logs en `docs/qa/evidence/r6/portraits_*`.

---

## 2. Archivos

### Nuevos (propiedad de esta tarea)

| Archivo | Contenido |
|---|---|
| `content/tsb/data/court_portraits.json` | Mapeo determinista: 14 facciones, 10 roles del pool, 28 reglas ordenadas, alias es/en, pistas de sexo, template de ruta, fallback, overrides por facción (vacío, soportado por el helper). |
| `ui/court_portrait_map.gd` (+ `.uid` generado por Godot) | Helper `CourtPortraitMap`: carga JSON+manifest, `resolve_info/resolve_pool_role/resolve_path`, `asset_path`, `portrait_for`, `texture_for_path` (caché), `make_portrait_frame`, `make_texture_frame`, `load_texture`, `reset_cache/reload`. |
| `tests/r6/r6_portraits_test.gd` + `.tscn` | Test headless (121 checks): datos/manifest, 14×10 assets reales, reglas/alias/determinismo, 14 árboles, gobernadores/comandantes, fallback/R1, estático de pantallas; escribe `portraits_test_metrics.json`. |
| `tests/r6/r6_portraits_ui_smoke.gd` + `.tscn` | UI smoke GUI (SubViewport 1920×1080, escena real): 161 checks, 14 capturas `portraits_*.png`, `portraits_capture_manifest.json`, `portraits_SHA256SUMS`. |
| `docs/qa/evidence/r6/portraits_*` | Capturas, logs, métricas, manifiesto y este informe. |

### Modificados (propiedad de esta tarea)

| Archivo | Cambio |
|---|---|
| `ui/screens/family_screen.gd` | `const Portraits`; gobernante TSB→pool fallback; marcos de 96 px en cónyuge/heredero/filas; botones con retrato en Matrimonio/Educación; helpers `_portrait_frame`, `_add_character_button`; sin `initials_of`/`PortraitInitials`/`PortraitPlaceholder`. |
| `ui/screens/governors_screen.gd` | `_fam`; marcos en candidatos, regiones con gobernador, resumen de gobernadores, ejércitos (TSB gobernante o pool comandante) y ficha de selección; helpers `_portrait_frame`, `_add_character_button`, `_add_selected_row`, `_governor_person`, `_army_commander_info`. |
| `ui/screens/diplomacy_screen.gd` | Soberano TSB con fallback pool; cónyuge/heredero de la Casa con pool (96 px) en `HouseFamilyRow`; `_house_mini_portrait`; sin `initials_of`/`PortraitInitials`. |
| `ui/screens/army_screen.gd` | `_fam`/`_dip`; fila de comandante por ejército (`ArmyCommanderRow_<id>`, retrato 96 px + `military.commander_line`); helpers `_army_commander_info`, `_make_commander_row`. |

### No tocados (verificado)

`autoload/**`, `content/tsb/art/**`, `content/tsb/art/manifest.json`, `content/tsb/text/es.json`, `ui/screens/battle_screen.gd`, `ui/screens/map_screen.gd`, `ui/map_view.gd`, `tests/run_r6_tests.gd`, archivos de audio/batalla, `tests/ui_smoke_r5.gd`, `tests/run_r5_tests.gd`.

> Nota: el árbol de trabajo es compartido con otros agentes R6; durante esta tarea aparecieron cambios concurrentes en `autoload/military_system.gd`, `content/tsb/data/military.json`, `content/tsb/art/manifest.json`, `content/tsb/text/es.json`, `ui/screens/battle_screen.gd`, `ui/r6_battle_*`, `content/tsb/art/audio/**`, etc. No forman parte de esta entrega. Ejecutar `tests/ui_smoke_r4` y `tests/ui_smoke_r5` regeneró sus capturas/manifiestos en `docs/qa/evidence/r4/` y `docs/qa/evidence/r5/` (comportamiento normal de esos smokes).

---

## 3. Mapeo (vive en `content/tsb/data/court_portraits.json`)

### 3.1 Estructura del JSON

- `kind: "court_portrait"`, `asset_kind: "court_portrait"`, `require_approved: true`, `manifest: "res://content/tsb/art/manifest.json"`, `art_dir: "res://content/tsb/art/"`, `path_template: "portraits/court/{faction}_{role}.png"`.
- `factions[14]`: `aragon, bohemia, byzantium, castile, england, france, golden_horde, granada, hre, hungary, mamluks, papacy, poland, scotland`.
- `pool_roles[10]`: `general_veteran, general_joven, capitan, consejero, noble_hombre, dama, cortesana_joven, heredero, heredera, nino` (con descripción del rol).
- `game_roles[9]`: `ruler, spouse, child, heir, relative, courtier, governor, commander, advisor`.
- `role_aliases`: alias es/en → rol canónico (ver §3.3).
- `role_gender_hints`: p. ej. `hija→female`, `reina→female`, `heredero→male`, `gobernadora→female` (solo se usa si el personaje no trae `gender`).
- `fallback_faction: "france"`, `default_gender: "male"`, `minor_age: 16`, `default_role_by_gender: {male: noble_hombre, female: dama, any: noble_hombre}`.
- `faction_overrides: {}` (soporte futuro de reglas por facción; el helper lo lee antes que `rules`).
- `rules[28]`: lista ordenada; **gana la primera regla que casa**. Condiciones soportadas: `roles` (canónicos), `gender` (`male|female`, omitido = cualquiera), `age_min`, `age_max`, `command_min`, `command_max` (si el dato falta, la condición de edad/mando no casa y se cae a una regla sin ella).

### 3.2 Reglas (en orden; primera que casa)

| # | id | roles | género | edad | mando | → rol del pool |
|---|---|---|---|---|---|---|
| 1 | `child_or_heir_minor` | child, heir | * | <=15 | — | `nino` |
| 2 | `child_or_heir_male` | child, heir | male | — | — | `heredero` |
| 3 | `child_or_heir_female` | child, heir | female | — | — | `heredera` |
| 4 | `commander_male_veteran` | commander | male | >=45 | — | `general_veteran` |
| 5 | `commander_male_young` | commander | male | <=34 | — | `general_joven` |
| 6 | `commander_male_captain` | commander | male | — | — | `capitan` |
| 7 | `commander_female` | commander | female | — | — | `dama` |
| 8 | `advisor_male` | advisor | male | — | — | `consejero` |
| 9 | `advisor_female` | advisor | female | — | — | `dama` |
| 10 | `governor_male` | governor | male | — | — | `noble_hombre` |
| 11 | `governor_female` | governor | female | — | — | `dama` |
| 12 | `ruler_male` | ruler | male | — | — | `noble_hombre` |
| 13 | `ruler_female` | ruler | female | — | — | `dama` |
| 14 | `spouse_male` | spouse | male | — | — | `noble_hombre` |
| 15 | `spouse_female_young` | spouse | female | <=29 | — | `cortesana_joven` |
| 16 | `spouse_female` | spouse | female | — | — | `dama` |
| 17 | `relative_male_elder` | relative | male | >=50 | — | `consejero` |
| 18 | `relative_male` | relative | male | — | — | `noble_hombre` |
| 19 | `relative_female_young` | relative | female | <=27 | — | `cortesana_joven` |
| 20 | `relative_female` | relative | female | — | — | `dama` |
| 21 | `courtier_male_elder` | courtier | male | >=55 | — | `consejero` |
| 22 | `courtier_male` | courtier | male | — | — | `noble_hombre` |
| 23 | `courtier_female_young` | courtier | female | <=27 | — | `cortesana_joven` |
| 24 | `courtier_female` | courtier | female | — | — | `dama` |
| 25 | `minor_any` | * | * | <=15 | — | `nino` |
| 26 | `female_young_any` | * | female | <=27 | — | `cortesana_joven` |
| 27 | `female_any` | * | female | — | — | `dama` |
| 28 | `male_any` | * | male | — | — | `noble_hombre` |

Resumen legible del mapeo de roles del juego → pool:

| Rol del juego | Condición | Rol del pool | Nota |
|---|---|---|---|
| gobernante / rey / reina (`ruler`) | varón / mujer | `noble_hombre` / `dama` | **Solo fallback sin retrato TSB**; con TSB se conserva el TSB. |
| cónyuge (`spouse`) | varón / mujer ≤29 / mujer ≥30 | `noble_hombre` / `cortesana_joven` / `dama` | |
| hijo varón / hija (`child`) | <16 / ≥16 varón / ≥16 mujer | `nino` / `heredero` / `heredera` | El pool solo tiene `nino` infantil (sirve para ambos sexos). |
| heredero/a (`heir`) | <16 / varón / mujer | `nino` / `heredero` / `heredera` | La tarjeta «Heredero» pasa contexto `heir`; el árbol usa `child`. |
| pariente (`relative`) | varón ≥50 / varón / mujer ≤27 / mujer | `consejero` / `noble_hombre` / `cortesana_joven` / `dama` | |
| cortesano/a (`courtier`) | varón ≥55 / varón / mujer ≤27 / mujer | `consejero` / `noble_hombre` / `cortesana_joven` / `dama` | |
| gobernador/a (`governor`, contexto) | varón / mujer | `noble_hombre` / `dama` | El candidato se muestra con su contexto de cargo. |
| comandante / general (`commander`, contexto) | varón ≥45 / varón ≤34 / varón 35–44 / mujer | `general_veteran` / `general_joven` / `capitan` / `dama` | Sin edad conocida: `capitan`. El pool no tiene rol militar femenino; se usa `dama`. |
| consejero/a (`advisor`, contexto) | varón / mujer | `consejero` / `dama` | Reservado para futuros personajes consejeros (hoy no hay en los datos). |
| rol desconocido o vacío | varón / mujer ≤27 / mujer / <16 | `noble_hombre` / `cortesana_joven` / `dama` / `nino` | Reglas 25–28. |

### 3.3 Alias y pistas de sexo

- `ruler`: ruler, gobernante, rey, reina, monarca, soberano/a, king, queen, sovereign, monarch.
- `spouse`: spouse, consort, consorte, conyuge, cónyuge, esposa, esposo, wife, husband.
- `child`: child, hijo, hija, son, daughter, hijo_varon/varón, hija_mujer, principe/príncipe, princesa, infante, infanta.
- `heir`: heir, heredero, heredera, sucesor, sucesora.
- `relative`: relative, pariente, familiar, hermano/a, primo/a, tio/tío/tia/tía, brother, sister, cousin, uncle, aunt.
- `courtier`: courtier, cortesano, cortesana, noble, courtier_male/female.
- `governor`: governor, gobernador, gobernadora.
- `commander`: commander, comandante, general, capitan/capitán, militar, military, mariscal, marshal, almirante, admiral.
- `advisor`: advisor, adviser, consejero/a, counsellor/counselor, ministro/a, minister.

`role_gender_hints` cubre alias con sexo implícito (`rey/reina`, `hijo/hija`, `heredero/heredera`, `gobernador/gobernadora`, `hermano/hermana`, etc.); solo actúa si `person.gender` está vacío. Si no hay ni sexo ni pista, `default_gender = male`.

### 3.4 Algoritmo determinista del helper

1. Normaliza facción (desconocida o vacía → `fallback_faction = france`).
2. Rol de presentación = `context_role` si no está vacío; si no, `person.role`; se normaliza por alias.
3. Sexo = `person.gender` → pista por alias → `default_gender`.
4. Edad y mando de `person.age`/`person.command` (o `-1` si faltan).
5. Recorre `rules` (o `faction_overrides[facción].rules`) y devuelve el `pool_role` de la primera regla que casa; si ninguna, `default_role_by_gender[sexo]`.
6. Ruta = `asset_path(facción, pool_role)` del manifest (`kind court_portrait`, `approved`, archivo existente). Si falta: (a) mismo sello, rol por sexo; (b) sello de respaldo, mismo rol; (c) sello de respaldo, rol por sexo; (d) primer asset disponible.
7. Caché: `resolve_info` por `facción|rol|sexo|edad|mando|rol_contexto`; `texture_for_path` por ruta (misma instancia `Texture2D`). `reset_cache()`/`reload()` para tests.
8. Sin RNG, sin hora, sin estado de partida. El resultado no depende del orden de llamadas (probado en orden directo e inverso y tras `reset_cache()`/`reload()`).

---

## 4. Resultados reales con los datos del juego

`tests/r6/r6_portraits_test.gd` (headless, autoloads reales, `Engine.start_new_game`) verificó:

- **140/140** assets `court_portrait` del manifest: `approved:true`, ruta `portraits/court/<faction>_<role>.png`, PNG real de 256×256, textura cargable; 15 312 772 bytes totales; exactamente 14 facciones × 10 roles = 140 claves únicas.
- **14/14 árboles dinásticos**: **75** personajes no gobernantes (cónyuge 11, hijos 22, parientes 14, cortesanos 28) resueltos a retratos existentes del propio sello; 0 fallos.
- **58** candidatos a gobernador y **53** a comandante de las 14 facciones: todos resuelven (58/58, 53/53). En Francia (única facción jugable) se asignó realmente 1 gobernador y 1 comandante: ambos resuelven al mismo retrato que su candidato (1/1, 1/1).
- **Los 10 roles del pool se usan con datos reales** (árboles + candidatos): `noble_hombre, dama, heredero, nino, cortesana_joven, heredera, consejero, capitan, general_joven, general_veteran`.
- Retratos TSB de los gobernantes: los 14 existen y `Family.get_ruler_portrait_path` == `Military.get_commander_portrait_path` en las 14 facciones; el fallback pool del gobernante (sin TSB) da `noble_hombre`/`dama` correctamente.
- **40 casos × 14 facciones = 560** resoluciones de la tabla de mapeo (rol/sexo/edad/contexto) → rol y ruta esperados; determinismo en orden inverso (560), tras `reset_cache()` y tras `reload()`.

Distribución por rol en los 14 árboles (contexto familiar, sin cargos):

| Rol del pool | n | Ejemplos |
|---|---:|---|
| `noble_hombre` | 41 | Carlos de Valois (38, pariente), Godofredo de Charny (42, cortesano), Bernardo de Cabrera (42) |
| `nino` | 17 | Juan (12, Francia), María (6, Bizancio), Isabel (5, Inglaterra), Roberto (3, Escocia) |
| `dama` | 7 | Juana de Borgoña (40, Francia), Beatriz de Borbón (37), Taidula (44) |
| `cortesana_joven` | 4 | María de Portugal (26), Felipa de Henao (27), Ana de Lituania (26), Margarita de Strathearn (21) |
| `heredero` | 4 | Wenceslao (21, Bohemia), Luis (20, HRE), Tinibek (18, Horda de Oro), Salih (16, Mamelucos) |
| `heredera` | 1 | Juana (18, Francia) |
| `consejero` | 1 | Pedro Fournier (50, pariente del Papa, Papado) |
| **Total** | **75** | 0 sin retrato / 0 fallos |

Candidatos: gobernadores **58** (46 `noble_hombre` + 12 `dama`); comandantes **53** (`capitan` 29, `dama` 11, `general_joven` 7, `general_veteran` 6). Ejemplos de comandantes: `general_veteran` — Guillermo de Bohun (45), Mamay (46), Husayin (48), Enrique de Baviera (45), Gasbert de Valle (46), Pedro Fournier (50); `general_joven` — Jaime de Aragón (24), Juan de Eltham (21), Enrique de Borgoña (32), Eduardo de Luxemburgo (34); `capitan` — Godofredo de Charny (42), Bernardo de Cabrera (42), Mateo de Montmorency (35), Carlos de Valois (38). Mujeres comandantes candidatas (p. ej. Juana de Borgoña 40, Felipa de Henao 27, Juana 18) → `dama`.

### 4.1 Mapeo aplicado a los 14 árboles (estado inicial 1337)

| Facción | Cónyuge | Hijos | Parientes | Cortesanos |
|---|---|---|---|---|
| aragon | — | — | Jaime de Aragón (`noble_hombre`) | Bernardo de Cabrera (`noble_hombre`), Lope de Luna (`noble_hombre`) |
| bohemia | Beatriz de Borbón (`dama`) | Wenceslao (`heredero`), Juan Enrique (`nino`) | Eduardo de Luxemburgo (`noble_hombre`) | Enrique de Lipá (`noble_hombre`), Nicolás de Ústí (`noble_hombre`) |
| byzantium | Ana de Saboya (`dama`) | Juan (`nino`), María (`nino`) | Demetrio Paleólogo (`noble_hombre`) | Juan Cantacuceno (`noble_hombre`), Alejo Apocauco (`noble_hombre`) |
| castile | María de Portugal (`cortesana_joven`) | Pedro (`nino`), Enrique (`nino`) | Enrique de Borgoña (`noble_hombre`) | Diego de Haro (`noble_hombre`), Martín Fernández de Toledo (`noble_hombre`) |
| england | Felipa de Henao (`cortesana_joven`) | Eduardo (`nino`), Isabel (`nino`) | Juan de Eltham (`noble_hombre`) | Guillermo de Bohun (`noble_hombre`), Hugo de Audley (`noble_hombre`) |
| france | Juana de Borgoña (`dama`) | Juana (`heredera`), Juan (`nino`) | Carlos de Valois (`noble_hombre`) | Godofredo de Charny (`noble_hombre`), Mateo de Montmorency (`noble_hombre`) |
| golden_horde | Taidula (`dama`) | Tinibek (`heredero`), Jani Beg (`nino`) | Husayin (`noble_hombre`) | Mamay (`noble_hombre`), Tulunbek (`noble_hombre`) |
| granada | — | — | Muhammad de Granada (`noble_hombre`) | Ridwan (`noble_hombre`), Ali de Málaga (`noble_hombre`) |
| hre | Margarita de Holanda (`dama`) | Luis (`heredero`), Esteban (`nino`), Ana (`nino`) | Enrique de Baviera (`noble_hombre`) | Walram de Jülich (`noble_hombre`), Conrado de Hohenlohe (`noble_hombre`) |
| hungary | Isabel de Polonia (`dama`) | Luis (`nino`), Andrés (`nino`) | Andrés de Anjou (`noble_hombre`) | Juan de Garai (`noble_hombre`), Esteban de Lackfi (`noble_hombre`) |
| mamluks | Aisha (`dama`) | Salih (`heredero`), Kujuk (`nino`) | Muzaffar (`noble_hombre`) | Qawsun (`noble_hombre`), Baktamur (`noble_hombre`) |
| papacy | — | — | Pedro Fournier (`consejero`) | Gasbert de Valle (`noble_hombre`), Arnaldo de Via (`noble_hombre`) |
| poland | Ana de Lituania (`cortesana_joven`) | Isabel (`nino`), Elena (`nino`) | Boleslao de Piast (`noble_hombre`) | Pedro de Szafraniec (`noble_hombre`), Juan de Tęczyn (`noble_hombre`) |
| scotland | Margarita de Strathearn (`cortesana_joven`) | Roberto (`nino`) | Alejandro de Bruce (`noble_hombre`) | Guillermo Douglas (`noble_hombre`), Roberto Stewart (`noble_hombre`) |

La lista completa personaje a personaje (75 filas) y los 111 candidatos con su rol están en `docs/qa/evidence/r6/portraits_test_metrics.json` (`trees_characters_detail`, `candidates_detail`).

---

## 5. Convivencia de retratos TSB y pool

| Pantalla | Personaje | Fuente | Nodo / tamaño |
|---|---|---|---|
| Familia → Árbol | gobernante | TSB `Family.get_ruler_portrait_path`; si falta → pool `ruler` | `RulerPortraitFrame` > `RulerPortrait` 256×256 (marco 268) |
| Familia → Árbol | cónyuge, heredero, hijos, parientes, cortesanos | pool (`CourtPortraitMap`) | `SpousePortraitFrame`, `HeirPortraitFrame`, `ChildPortrait_<id>`, `RelativePortrait_<id>`, `CourtierPortrait_<id>` (96 px, marco 104) |
| Familia → Matrimonio | hijo/a casadero/a o gobernante viudo | pool `child`/`ruler`; si es el gobernante y hay TSB, TSB | `<key>_Portrait` 96 px junto al botón `<key>_Button` |
| Familia → Educación | hijo/a menor | pool `child` (`nino`) | `EducateChild_<id>_Portrait` 96 px junto al botón |
| Gobernadores → Gobernadores | candidatos; gobernador activo; región con gobernador; ficha de selección | pool (`governor`) | `GovCandidate_<id>_Portrait`, `GovCurrentPortrait_<region>`, `GovRegion_<region>_Portrait`, `GovSelectedPortrait` (96 px) |
| Gobernadores → Comandantes | ejército sin asignar / ficha del ejército; candidatos; ficha de selección | gobernante: TSB `Military.get_commander_portrait_path` (fallback pool `ruler`); candidatos/asignados: pool (`commander`) | `CmdArmy_<id>_Portrait`, `CmdSelectedArmyPortrait` (TSB), `CmdCandidate_<id>_Portrait`, `CmdSelectedCandidatePortrait` (96 px) |
| Diplomacia | soberano de la Casa | TSB `Family.get_ruler_portrait_path`; si falta → pool `ruler` | `HouseRulerPortraitFrame` > `PortraitTexture` 84×84 (marco 92; textura TSB 256×256) |
| Diplomacia | cónyuge y heredero de la Casa | pool (`spouse`/`heir`) | `HouseSpousePortrait`, `HouseHeirPortrait` (96 px, marco 104) + nombre |
| Ejércitos | comandante asignado o gobernante por defecto | asignado: pool (`commander`); por defecto: TSB `get_commander_portrait_path` (fallback pool `ruler`) | `ArmyCommanderPortrait_<army>` 96 px + `ArmyCommanderLabel_<army>` (`military.commander_line`) |
| Mapa | gobernante | TSB; si falta, placeholder de iniciales (`map_screen.gd`, **no tocado**) | `PortraitTexture` / `PortraitInitialsLabel` (contrato R4) |
| Consejo | — | no muestra personajes del juego | — |

Reglas de convivencia:

- **Los retratos TSB de los 14 gobernantes no se sustituyen** en Familia/Diplomacia/Gobernadores/Comandantes/Ejércitos; se usan las APIs existentes (`get_ruler_portrait_path`, `get_commander_portrait_path`), que los harness R4 verifican estáticamente (se conservan las llamadas y los nodos `RulerPortrait`, `PortraitTexture`).
- El pool actúa como **fallback del gobernante** cuando no hay TSB (caso real: herencia de Juana en R4; en Familia ya mostraría `dama`, en Diplomacia `dama`, en Comandantes/Ejércitos `dama`; el mapa sigue con iniciales por contrato R4).
- Los marcos del pool y los TSB comparten estilo (borde dorado/color de Casa, fondo oscuro, `TextureRect` con `EXPAND_IGNORE_SIZE` + `STRETCH_KEEP_ASPECT_CENTERED`) y tamaño 96 px (+8 de marco) en listas/fichas, salvo el retrato grande del gobernante en el árbol (256, heredado de R4).
- Metadatos de QA en cada marco del pool: `court_portrait_path`, `court_pool_role`, `court_portrait_faction`, `court_game_role`; los marcos TSB llevan `court_portrait_path` y `court_pool_role=""`. Los tests los usan para comprobar ruta/rol sin leer píxeles.
- Las texturas se cargan una vez por ruta (caché estática) y se comparten entre marcos; las 140 se cargan en el test headless.

---

## 6. Pruebas y resultados

Comandos (wrapper `C:\Proyectos\gk2f_r3_evidence\run_godot.py`; logs en `docs/qa/evidence/r6/`):

| Prueba | Comando (resumen) | Resultado | Log |
|---|---|---|---|
| R6 retratos headless | `run_godot.py --mode headless --log docs\qa\evidence\r6\portraits_headless_test.log --timeout 300 '--arg=res://tests/r6/r6_portraits_test.tscn'` | **PASS=121 FAIL=0**, `R6_PORTRAITS_OK` | `portraits_headless_test.log` |
| R6 retratos UI smoke (GUI) | `run_godot.py --mode gui --log docs\qa\evidence\r6\portraits_ui_smoke.log --timeout 540 '--arg=res://tests/r6/r6_portraits_ui_smoke.tscn'` | **PASS=161 FAIL=0 CAPTURES=14**, `GK2F_R6_PORTRAITS_UI_SMOKE_OK` | `portraits_ui_smoke.log` |
| R4 UI smoke (GUI) | `run_godot.py --mode gui --log docs\qa\evidence\r6\portraits_regression_ui_smoke_r4.log --timeout 540 '--arg=res://tests/ui_smoke_r4.tscn'` | **PASS=508 FAIL=0 CAPTURES=31**, `GK2F_R4_UI_SMOKE_OK` | `portraits_regression_ui_smoke_r4.log` |
| R4 harness | `run_godot.py --mode headless --log docs\qa\evidence\r6\portraits_regression_r4_harness.log --timeout 540 '--arg=--script' '--arg=res://tests/run_r4_tests.gd'` | **PASS=553 FAIL=0**, `R4_HARNESS_OK` | `portraits_regression_r4_harness.log` |
| R5 UI smoke (GUI) | `run_godot.py --mode gui --log docs\qa\evidence\r6\portraits_regression_ui_smoke_r5.log --timeout 540 '--arg=res://tests/ui_smoke_r5.tscn'` | **PASS=240 FAIL=0 CAPTURES=7**, `GK2F_R5_UI_SMOKE_OK` (tras actualización del root de las 4 expectativas de intro; ver §8) | `portraits_regression_ui_smoke_r5.log` |
| R5 harness | `run_godot.py --mode headless --log docs\qa\evidence\r6\portraits_regression_r5_harness.log --timeout 540 '--arg=--script' '--arg=res://tests/run_r5_tests.gd'` | **PASS=191 FAIL=0**, `R5_HARNESS_OK` (tras actualización del root del contrato R5-189; ver §8) | `portraits_regression_r5_harness.log` |

### 6.1 Cobertura del test headless (121 checks)

- Datos/manifest: 140 assets reales 256×256, `approved`, ruta, textura; `asset_count()==140`; facciones/roles coincidentes.
- Reglas: 28 reglas válidas, alias y pistas de sexo, 40 casos × 14 facciones, determinismo (orden inverso, `reset_cache`, `reload`), contexto vs rol familiar (Juana: hija→`heredera`, comandante→`dama`, gobernadora→`dama`).
- 14 árboles: 75 personajes no gobernantes, todos con ruta real del sello; TSB de gobernantes conservado; fallback pool del gobernante; tarjeta de heredero (`heir`→`heredero`/`heredera`/`nino`).
- 58 candidatos a gobernador + 53 a comandante; asignación real en Francia (gobernador y comandante) con retrato idéntico al candidato; los 10 roles usados.
- Fallback: facción desconocida (`atlantis`→`france`), facción vacía/personaje vacío (muestra R1), sin rol, sin sexo, sin edad, rol desconocido, `asset_path` inexistente, `texture_for_path("")`, `make_portrait_frame` para 10 roles y para R1, caché de texturas/resolución.
- Estático: family/governors/diplomacy/army/council sin `initials_of(`, `PortraitInitials` ni `PortraitPlaceholder`; ningún rol del pool hardcodeado en pantallas; family/governors/diplomacy/army usan `court_portrait_map.gd` + `Portraits.`; APIs TSB conservadas (`get_ruler_portrait_path`, `get_commander_portrait_path`, `get_commander_assignment`); JSON con reglas/alias; `es.json` conserva `screens.family.portrait_alt` (no se editó).

### 6.2 Cobertura del UI smoke GUI (161 checks, 14 capturas)

- **Familia → Árbol (Francia 1337):** `RulerPortrait` TSB 256×256; 7 marcos del pool con rol y textura esperados (`SpousePortraitFrame` dama, `HeirPortraitFrame` heredera, `ChildPortrait_france_child_1` heredera, `ChildPortrait_france_child_2` nino, `RelativePortrait_france_rel_1` noble, `CourtierPortrait_france_courtier_1/2` noble); 96–160 px; sin `PortraitInitials`/`PortraitPlaceholder`/etiquetas «FV»/«J»; `SpouseNameLabel`, `HeirNameLabel`, `SuccessionLabel` y posiciones en viewport.
- **Familia → Matrimonio:** `MarriageChild_france_child_1_Portrait` (heredera) + botón conservado; sin iniciales.
- **Familia → Educación:** `EducateChild_france_child_2_Portrait` (nino) + botón conservado; sin iniciales.
- **Gobernadores:** 5 candidatos con retrato del pool (`GovCandidate_<id>_Portrait`) y botón; selección de Godofredo → `GovSelectedPortrait` (noble) y `GovSelectedCandidate`; asignación a Normandía → `GovCurrentPortrait_region_normandia` y `GovRegion_region_normandia_Portrait` (noble), `GovCurrent_region_normandia` conservado; sin iniciales.
- **Comandantes:** `CmdArmy_army_1_Portrait` TSB del gobernante (Philippe VI) y `CmdSelectedArmyPortrait` TSB; candidatos con retrato del pool (`capitan` para Mateo 35 y Carlos 38, `dama` para Juana de Borgoña 40); selección de Mateo → `CmdSelectedCandidatePortrait` (capitan); asignación → `CmdArmy_army_1_Portrait` pool `capitan`; sin iniciales.
- **Diplomacia:** Francia (TSB Felipe VI 256×256 + `HouseSpousePortrait` dama + `HouseHeirPortrait` heredera); Inglaterra seleccionada (TSB Eduardo III en `HouseRulerPortraitFrame` + `HouseSpousePortrait` cortesana_joven + `HouseHeirPortrait` nino); sin iniciales.
- **Ejércitos:** `ArmyCommanderRow_army_1`, `ArmyCommanderPortrait_army_1` (pool capitan), `ArmyCommanderLabel_army_1` = «Comandante: Mateo de Montmorency · Mando 60»; sin iniciales.
- **Muestra R1 (sin campaña, `start_new_game("francia")`):** Consejo → Familia con las 3 acciones deshabilitadas, sin iniciales; Árbol sin dinastía de campaña → `RulerPortrait` con textura de respaldo del pool (france/`noble_hombre`), sin TSB ni iniciales, sin errores; helper con facción/personaje vacíos devuelve textura de respaldo; `make_portrait_frame("", {})` sin iniciales.

### 6.3 Capturas (`docs/qa/evidence/r6/portraits_*.png`, 1920×1080)

| Archivo | Contenido |
|---|---|
| `portraits_familia_arbol.png` | Familia → Árbol: TSB de Felipe VI + pool para cónyuge (dama), heredera, hijo (nino), pariente y 2 cortesanos (noble); sin iniciales. |
| `portraits_familia_matrimonio.png` | Familia → Matrimonio: Juana casadera con retrato (heredera) junto a su botón. |
| `portraits_familia_educar.png` | Familia → Educación: Juan (12) con retrato (nino); formaciones. |
| `portraits_gobernadores.png` | Gobernadores: 5 candidatos con retrato del pool; regiones y producción. |
| `portraits_gobernadores_seleccion.png` | Godofredo seleccionado: retrato en ficha de selección y lista. |
| `portraits_gobernadores_asignado.png` | Normandía con gobernador Godofredo: retrato en fila de región, resumen y +10 %. |
| `portraits_comandantes.png` | Comandantes: army_1 con TSB del gobernante; candidatos con pool (Mateo/Carlos capitan, Juana dama). |
| `portraits_comandantes_seleccion.png` | Mateo seleccionado: retrato capitan en ficha y lista. |
| `portraits_comandantes_asignado.png` | army_1 con Mateo asignado: retrato capitan en ejército y ficha. |
| `portraits_diplomacia_resumen.png` | Diplomacia (Francia): TSB Felipe VI + pool Juana de Borgoña (dama) y Juana (heredera). |
| `portraits_diplomacia_casa.png` | Diplomacia (Inglaterra): TSB Eduardo III + pool Felipa (cortesana_joven) y Eduardo (nino). |
| `portraits_ejercitos.png` | Ejércitos: comandante Mateo con retrato capitan y línea de Mando 60. |
| `portraits_muestra_r1_consejo.png` | Muestra R1: Consejo → Familia con acciones deshabilitadas; sin iniciales. |
| `portraits_muestra_r1_familia.png` | Muestra R1: árbol sin dinastía de campaña; marco del gobernante con retrato de respaldo del pool (sin iniciales). |

Manifiesto con descripciones, bytes y SHA-256: `portraits_capture_manifest.json`; sumas: `portraits_SHA256SUMS`.

---

## 7. Notas de compatibilidad R4/R5 y alcance

- Se conservan **todos los nombres de nodos y textos** que usan los smokes R4/R5: `RulerPortraitFrame`, `RulerPortrait`, `SpouseNameLabel`, `SpouseMetaLabel`, `HeirNameLabel`, `HeirMetaLabel`, `ChildRow_*`, `ChildName_*`, `RelativeRow_*`, `CourtierRow_*`, `MarriageChild_*_Button`, `MarriageTarget_*_Button`, `EducateChild_*_Button`, `GovRegion_*_Button`, `GovCandidate_*_Button`, `GovCurrent_*`, `GovSelectedCandidate`, `CmdArmy_*_Button`, `CmdCandidate_*_Button`, `CmdSelectedArmy`, `CmdSelectedCandidate`, `HousePortraitPanel`, `PortraitTexture`, `FormArmy_*`, `BackButton`, etc. Los retratos se añaden como filas/elementos hermanos o dentro de los marcos existentes; los botones siguen teniendo el mismo nombre y texto.
- En Familia, `RulerPortrait` mantiene exactamente `EXPAND_IGNORE_SIZE` + `STRETCH_KEEP_ASPECT_CENTERED` y textura 256×256 para el TSB (checks R4 líneas 149–153).
- En Diplomacia, el primer `PortraitTexture` del árbol sigue siendo el del soberano (`HouseRulerPortraitFrame` va antes que `HouseFamilyRow`); R4 lo comprueba con textura no nula.
- En Gobernadores/Comandantes, las filas nuevas no impiden que `AssignGovernorButton`/`AssignCommanderButton` sigan dentro del viewport 1920×1080 (R4 lo verifica y pasa).
- **`map_screen.gd` no se tocó:** el mapa mantiene `PortraitTexture`/`PortraitPlaceholder`/`PortraitInitialsLabel` y, tras una herencia sin TSB, muestra las iniciales («J»). Es el único punto del juego que aún usa `initials_of` (además de la definición en `base_screen.gd`, ya no usada por las pantallas de esta tarea). Cambiarlo requiere editar `map_screen.gd` y actualizar las expectativas de herencia del UI smoke R4 (líneas 833–859); queda como seguimiento si el root lo considera necesario para R6 §11.
- **`council_screen.gd` no se modificó:** no muestra personajes del juego (solo el Consejero de UI, con su `AdvisorPortrait` propio de `ui_manager`, y las acciones de ministerio); no había iniciales que sustituir.
- **`es.json` no se editó:** se usan claves existentes (`screens.family.portrait_alt`, `family.tree.*`, `screens.governors.*`, `military.commander_line`, `family.tree.command`, etc.). No se añadió texto nuevo.

---

## 8. Regresiones R5: incidencia transitoria en árbol compartido (resuelta por el root)

En la **primera pasada** de regresiones R5 (mientras el root y el equipo de batalla aún actualizaban R5 al nuevo baseline) aparecieron dos fallos **ajenos a retratos**, que el root resolvió:

1. **`tests/ui_smoke_r5.tscn` → PASS=236 FAIL=4 en la primera pasada.** Los 4 fallos eran expectativas de aprobación del intro:
   - `manifest: video_intro.approved = false (pendiente de preview del usuario) (actual=true esperado=false)`
   - `manifest: todos los assets de video_intro siguen approved:false`
   - `manifest intro_final.approved = false (actual=true esperado=false)`
   - `manifest intro_playable.approved = false (actual=true esperado=false)`
   
   Evidencia: ya en el baseline `e4e0e84` (`Arte: aprueba el video de intro…`), `content/tsb/art/manifest.json` tiene `video_intro.approved = true` y los 12 assets `approved:true`; `tests/ui_smoke_r5.gd` de `e4e0e84` seguía exigiendo `false` (desfase preexistente). El root actualizó `tests/ui_smoke_r5.gd` a `approved:true` (4 expectativas) y la repetición final da **240/0**.

2. **`tests/run_r5_tests.gd` → PASS=190 FAIL=1 en la primera pasada.** Fallaba `[R5-189] batalla N3 integra el humo (R5)`: comprueba que `ui/screens/battle_screen.gd` contiene `r5_battle_smoke` o `BattleSmokeOverlay`; el equipo R6 de batalla había reescrito `battle_screen.gd` y esos literales ya no estaban. El root actualizó el contrato R5-189 para el nuevo módulo de humo R6 y la repetición final da **191/0**.

No se modificaron `tests/ui_smoke_r5.gd`, `tests/run_r5_tests.gd`, `content/tsb/art/manifest.json` ni `es.json` desde esta tarea. Los logs finales en `docs/qa/evidence/r6/` corresponden a la pasada verde: `portraits_regression_ui_smoke_r5.log` (240/0) y `portraits_regression_r5_harness.log` (191/0).

---

## 9. Propuesta para el GDD (texto listo para §10/§11)

> **§10 bis — Mapeo de retratos de corte (datos: `content/tsb/data/court_portraits.json`).**
> El pool tiene 14 sellos × 10 roles (`general_veteran`, `general_joven`, `capitan`, `consejero`, `noble_hombre`, `dama`, `cortesana_joven`, `heredero`, `heredera`, `nino`). La facción elige el sello (`<faction>_<role>.png`); las reglas de asignación son globales y deterministas (primera regla que casa según rol del juego, sexo, edad y, si aplica, Mando) y viven en el JSON, nunca en la UI:
>
> - `gobernante` (rey/reina): con retrato TSB se conserva; sin TSB (p. ej. herencia) → `noble_hombre` (varón) / `dama` (mujer).
> - `cónyuge`: varón → `noble_hombre`; mujer ≤29 → `cortesana_joven`; mujer ≥30 → `dama`.
> - `hijo/hija` y `heredero/a`: <16 → `nino` (único rol infantil del pool, para ambos sexos); ≥16 varón → `heredero`; ≥16 mujer → `heredera`.
> - `pariente`: varón ≥50 → `consejero`; varón → `noble_hombre`; mujer ≤27 → `cortesana_joven`; mujer → `dama`.
> - `cortesano/a`: varón ≥55 → `consejero`; varón → `noble_hombre`; mujer ≤27 → `cortesana_joven`; mujer → `dama`.
> - `gobernador/a` (contexto de cargo): varón → `noble_hombre`; mujer → `dama`.
> - `comandante/general` (contexto de cargo): varón ≥45 → `general_veteran`; varón ≤34 → `general_joven`; varón 35–44 → `capitan`; mujer → `dama` (el pool no tiene rol militar femenino; se usa el rol adulto femenino más cercano).
> - `consejero/a` (contexto): varón → `consejero`; mujer → `dama`.
> - Sin rol/sexo/edad: se aplica `default_role_by_gender` (`male → noble_hombre`, `female → dama`); menores de 16 → `nino`.
>
> Alias en español e inglés (`rey/reina`, `cónyuge`, `hijo/hija`, `heredero/a`, `pariente`, `cortesano/a`, `gobernador/a`, `comandante/general`, `consejero/a`, etc.) se normalizan en el helper. Si un personaje no encaja, se usa el rol más cercano de la tabla. El fallback es seguro: facción desconocida → `france`; rol/asset inexistente → rol por sexo; archivo/textura ilegible → textura de respaldo; nunca iniciales.
>
> **Convivencia con arte TSB:** los gobernantes y el comandante por defecto de cada ejército conservan su retrato TSB (`get_ruler_portrait_path` / `get_commander_portrait_path`); el pool cubre al resto de personajes y hace de fallback cuando el gobernante no tiene TSB. En Diplomacia, el soberano de la Casa mantiene su TSB y su cónyuge/heredero usan el pool. En Familia se muestran: gobernante (TSB 256×256; pool si no hay TSB), cónyuge, heredero, hijos, parientes y cortesanos (pool 96 px); en Matrimonio/Educación los candidatos e hijos llevan su retrato junto al botón. En Gobernadores/Comandantes, regiones con gobernador, gobernadores activos, ejércitos, candidatos y fichas de selección muestran retrato (TSB del gobernante o pool 96 px). En Ejércitos cada ejército muestra el retrato y el nombre/Mando de su comandante.
>
> **Aceptación (§11):** ningún personaje no gobernante queda con iniciales en Familia (árbol, matrimonio, educación), Gobernadores, Comandantes, Diplomacia y Ejércitos; revisión visual en capturas `docs/qa/evidence/r6/portraits_*.png`; `map_screen.gd` mantiene el placeholder de iniciales del gobernante heredado por contrato R4 (seguimiento fuera de §10 si se quiere extender el pool al mapa).

---

## 10. Limitaciones y seguimiento

- **Pool sin variantes femeninas militares ni de consejera ni de niña:** comandantes/generales mujeres → `dama`; consejeras → `dama`; menores de ambos sexos → `nino`. Documentado en el JSON (`note` de cada regla). Añadir un rol nuevo al pool solo requiere una regla en `court_portraits.json` (el helper no cambia).
- **`consejero`** no aparece hoy en candidatos a comandante (contexto `commander`); se usa en el árbol (Pedro Fournier, pariente varón de 50 años) y queda reservado para futuros personajes con rol `advisor`.
- **`map_screen.gd`:** sigue con iniciales para gobernante sin TSB (contrato R4); fuera de propiedad en esta tarea.
- **R5:** incidencia transitoria de la primera pasada resuelta por el root (expectativas de intro `approved:true` y contrato R5-189); pasada final 240/0 y 191/0 (ver §8).
- **R6 harness global:** `tests/run_r6_tests.gd` lo integra el root; esta tarea solo entrega `tests/r6/r6_portraits_test.gd/.tscn` (headless) y `tests/r6/r6_portraits_ui_smoke.gd/.tscn` (GUI).
- **Working tree compartido:** hay cambios concurrentes de otros agentes (batalla/audio/military/manifest/es.json); no se tocaron desde aquí. Sin commit ni tag.

---

## 11. Reproducción rápida

```powershell
cd C:\Proyectos\gk2f
$env:PYTHONIOENCODING='utf-8'
$W = 'C:\Proyectos\gk2f_r3_evidence\run_godot.py'

# R6 retratos (headless) -> PASS=121 FAIL=0
python $W --mode headless --log docs\qa\evidence\r6\portraits_headless_test.log --timeout 300 '--arg=res://tests/r6/r6_portraits_test.tscn'

# R6 retratos UI smoke (GUI) -> PASS=161 FAIL=0 CAPTURES=14
python $W --mode gui --log docs\qa\evidence\r6\portraits_ui_smoke.log --timeout 540 '--arg=res://tests/r6/r6_portraits_ui_smoke.tscn'

# Regresiones R4 -> 508/0/31 y 553/0
python $W --mode gui --log docs\qa\evidence\r6\portraits_regression_ui_smoke_r4.log --timeout 540 '--arg=res://tests/ui_smoke_r4.tscn'
python $W --mode headless --log docs\qa\evidence\r6\portraits_regression_r4_harness.log --timeout 540 '--arg=--script' '--arg=res://tests/run_r4_tests.gd'

# Regresiones R5 -> 240/0 y 191/0 (ver §8: incidencia transitoria resuelta por el root)
python $W --mode gui --log docs\qa\evidence\r6\portraits_regression_ui_smoke_r5.log --timeout 540 '--arg=res://tests/ui_smoke_r5.tscn'
python $W --mode headless --log docs\qa\evidence\r6\portraits_regression_r5_harness.log --timeout 540 '--arg=--script' '--arg=res://tests/run_r5_tests.gd'
```
