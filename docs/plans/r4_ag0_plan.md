# Plan AG-0 — GK2F Fase R4: Familia, Diplomacia y Gobernadores

**Fecha:** 2026-12-29 · **Base:** `gk2f-r3` (`87e0ca1c…`) · **Tag de cierre:** `gk2f-r4` (anotado, `main` en el mismo commit)
**Documento rector:** `docs/gdd/prompt_DSH_GK2F_R4_familia_diplomacia_v1.md` · **GDD:** `docs/gdd/GDD_Motor_GK2_Fiel_v1.md`, `docs/gdd/GDD_TSB2_Sobre_Motor_GK2F_v1.md`
**Resultado esperado:** ministerios Familia y Diplomacia jugables, gobernadores y comandantes asignables, apoyo popular, paz/tratados, save v4, tag `gk2f-r4`, con R1 194/0, R2 308/0 y R3 412/0 verdes.

## 1. Alcance y reglas

- **Familia:** árbol dinástico por facción (14), matrimonio (1 PG), educación de hijos (1 PG), consulta de árbol (0 PG); nacimientos, mayoría de edad, peste, muerte por edad/enfermedad, herencia y regencia; usan `Engine.rng` persistido y entran en boletín/crónica. El gobernante inicial de cada facción es el comandante de `military.json` (mismo nombre, Mando, retrato y vigor).
- **Diplomacia:** relaciones continuas [-100, +100] por pares; alianza (1–5 años, cuenta regresiva, bloquea ataques mutuos), tributo anual, vasallaje (ratio mínimo de potencia, tributo anual, gobernador del señor en regiones del vasallo, el vasallo acompaña al señor en sus guerras), soborno (200 oro, rendimiento decreciente), **paz** (1 PG; solo en guerra; paz forzosa N años; romperla = penalización), casus belli, ofertas de la IA.
- **Gobernadores y comandantes:** slot de gobernador por región (1 PG asignar/quitar; +10 % producción de la región; +1 apoyo al asignar y +1 por región gobernada y trimestre hasta +3); comandante por ejército (1 PG; el factor de mando de ese ejército pasa a ser el del personaje; la fórmula R3 y sus constantes no cambian). Personajes asignables: cónyuge, hijos adultos, parientes y cortesanos (el gobernante es el comandante por defecto; no se asigna como gobernador). Un personaje, un solo cargo.
- **Apoyo popular:** 0–100 por facción (inicial 50) derivado de eventos; visible en el boletín (categoría «Apoyo», línea propia) y en la crónica; apoyo < 25 ⇒ −2 PG máximos; apoyo > 75 ⇒ +3 prestigio al cierre de año.
- **IA:** diplomática determinista (tabla de aceptación por relación/potencia/postura, sin RNG), propone paz cuando está agotada, ofrece alianzas/tributo según postura, firma paz/alianzas IA–IA; familia: educa a sus hijos según postura y hereda gobernantes con actualización de Mando; gobierno: asigna gobernador (personaje de más vigor a la región más rentable). Sin IA estratégica completa.
- **Save v4:** `SAVE_VERSION = 4`; estado `dynasty` y `diplomacy`; migraciones v3→v4 (dinastía mínima: gobernantes con edad/vigor de datos; relaciones 0; sin tratados), v2→v4, v1/v0 → muestra R1 (`campaign_only`); roundtrip con diplomacia/dinastía compleja, batalla R3 activa y herencia pendiente (gobernante en edad de muerte programada).
- **Arte:** 0 generación esperada. Se usan los 14 retratos TSB ya transferidos (R3) para gobernantes y casas; hijos/cónyuge/cortesanos sin retrato usan iniciales (placeholder plano documentado). `docs/qa/evidence/r4/art_audit.md`; `manifest.transferred` sin altas. **No** se genera ni transfiere arte nuevo.
- **Reglas inmutables:** TSB solo lectura e inventario idéntico; sin REA; escenarios 1402/1453 congelados (`ENABLED_CAMPAIGNS=["dos_coronas_1337"]`); sin claves; R1 (`tests/run_tests.gd`) intacto; R2 solo las 2 aserciones de versión de save; R3 **solo** las 3 aserciones de versión de save de `_test_save_v3` (938/949/954) adaptadas a v4 (mismo mandato que R3 aplicó a R2; el resto de R3-001…R3-412 intacto); sin modificar `C:\Godot` ni OMG; sin MCP `godot` ajeno.
- **Exclusiones:** sin IA estratégica/conspiraciones/objetivos largos (R5), sin refinamiento N3, sin audio/exportación/1.0 (R6), sin 1402/1453, sin anexión formal, sin cambiar fórmulas de batalla R3 ni economía R2, sin impuestos nuevos.

## 2. Reparto AG-1…AG-5

| Rol | Responsable | Archivos (scope) |
|---|---|---|
| AG-0 | lead | plan, contrato, `game_state.gd`, `turn_engine.gd`, `save_manager.gd`, `economy_system.gd`, `military_system.gd`, `ui_manager.gd`, `es.json` (todas las secciones R4), `data/council_actions.json` (no cambiar fases), `tests/run_r4_tests.gd`, `tests/loop_smoke_r4.*`, evidencia, reporte, README, STATUS, decisiones, skill, auditoría AG-4, commit/tag |
| AG-1 | `core-family` (subagente) | `content/tsb/data/family.json`, `content/tsb/schema/family.schema.json`, `autoload/family_system.gd` (+`.uid` no hace falta crearlo; lo genera la importación), según §3 y §4 |
| AG-2 | `core-diplomacy` (subagente) | `content/tsb/data/diplomacy.json`, `content/tsb/schema/diplomacy.schema.json`, `autoload/diplomacy_system.gd`, según §3 y §4 |
| AG-3 | `ui-r4` (subagente) | `ui/screens/{family,diplomacy,governors}_screen.gd` (nuevos), `ui/screens/{council,map}_screen.gd`, `ui/screens/base_screen.gd` (helpers), `tests/ui_smoke_r4.gd/.tscn`, `docs/qa/evidence/r4/r4_*.png`, `capture_manifest.json`, `SHA256SUMS`; contrato en `C:\Proyectos\gk2f_r4_evidence\r4_ui_contract.md` |
| AG-4 | `ag4-r4` (subagente) | auditoría independiente solo lectura + copia temporal propia, antes del tag; dictamen y hallazgos B/M/m |
| AG-5 | lead | arte: 0 generación; `art_audit.md` (r4); manifiestos; evidencia OMG/MCP; KIMI |

Tareas compartidas: `task-r4-family` (AG-1), `task-r4-diplomacy` (AG-2), `task-r4-ui` (AG-3), `task-r4-audit` (AG-4).

## 3. Datos y cifras calibradas

### 3.1 `content/tsb/data/family.json`

Estructura (validada por `family.schema.json`, JSON Schema 2020-12):

```json
{
  "version": 1, "campaign_id": "dos_coronas_1337",
  "rules": {
    "majority_age": 16, "marriage_min_age": 16, "max_children": 6,
    "birth_base_chance": 0.16, "birth_spouse_min_age": 18, "birth_spouse_max_age": 45,
    "mortality": [{"min_age":0,"max_age":4,"rate":0.03}, {"min_age":5,"max_age":14,"rate":0.01},
                  {"min_age":15,"max_age":29,"rate":0.015}, {"min_age":30,"max_age":44,"rate":0.02},
                  {"min_age":45,"max_age":54,"rate":0.03}, {"min_age":55,"max_age":64,"rate":0.06},
                  {"min_age":65,"max_age":74,"rate":0.12}, {"min_age":75,"max_age":84,"rate":0.25},
                  {"min_age":85,"max_age":120,"rate":1.0}],
    "plague": {"annual_chance": 0.05, "mortality_add": 0.08},
    "vigor": {"annual_loss_from_age": 55, "annual_loss": 2, "old_age_from_age": 70, "old_age_loss": 4},
    "education": {
      "marcial":     {"command_bonus": 6, "vigor_bonus": 2, "prestige_on_majority": 1, "prestige_on_inherit": 0},
      "cortesana":   {"command_bonus": 2, "vigor_bonus": 1, "prestige_on_majority": 2, "prestige_on_inherit": 5},
      "eclesiastica":{"command_bonus": 0, "vigor_bonus": 3, "prestige_on_majority": 3, "prestige_on_inherit": 8}
    },
    "education_default": "cortesana",
    "adult_base_command": 50, "command_experience_cap": 12,
    "regency": {"command_penalty": 12, "prestige_penalty": 5},
    "succession": {"order": ["adult_children", "minor_children", "relatives", "courtiers"], "spouse_excluded": true,
                   "note": "Regla D-068f: el cónyuge nunca hereda; sin hijos hereda el pariente adulto de la casa."},
    "marriage": {"relation_bonus": 25, "duration_years": 3}
  },
  "factions": {
    "<fid>": {
      "fertility": 0.16,
      "ruler": {"id": "<fid>_ruler", "name": "<igual que military.json>", "command": 74, "age": 44, "gender": "male",
                 "vigor": 78, "vigor_max": 80, "portrait": "portraits/philippe_vi_de_valois.png"},
      "spouse": {"id": "<fid>_spouse", "name": "...", "age": 40, "gender": "female", "vigor": 66, "vigor_max": 70} | null,
      "children": [{"id": "<fid>_child_1", "name": "...", "age": 18, "gender": "female", "education": "cortesana",
                     "vigor": 72, "vigor_max": 76, "married": false}],
      "relatives": [{"id": "<fid>_rel_1", "name": "<hermano/a>", "age": 38, "gender": "male", "relation": "hermano",
                      "command": 66, "vigor": 68, "vigor_max": 72}],
      "courtiers": [{"id": "<fid>_courtier_1", "name": "...", "age": 34, "gender": "male", "command": 68,
                      "vigor": 70, "vigor_max": 74}, {"id": "<fid>_courtier_2", ...}]
    }
  }
}
```

- **14 facciones**: aragon, bohemia, byzantium, castile, england, france, golden_horde, granada, hre, hungary, mamluks, papacy, poland, scotland. `ruler.name`, `ruler.command`, `ruler.portrait` copiados de `military.json`; `ruler.vigor`/`vigor_max` (p. ej. 70–88) se añaden también a `military.json` → `commanders.<fid>` (`vigor`, `vigor_max`) y a `military.schema.json` como propiedades opcionales, para cumplir «mismo nombre/Mando/vigor».
- **Francia** (fixture de juego/loop): Felipe VI de Valois (Mando 74, edad 44, vigor 78/80, retrato `portraits/philippe_vi_de_valois.png`); cónyuge Juana de Borgoña (40, 66/70); hijos: Juana (18, cortesana, casadera, 72/76) y Juan (12, educación inicial `cortesana`, menor, 70/76); pariente: Carlos de Valois (38, hermano, Mando 66); cortesanos: 2 (Mando 84 y 60; vigor 74/78 y 60/66) para probar comandante/gobernador. Edad de mayoría 16.
- **Resto de facciones:** gobernante con edad plausible (18–62), cónyuge (alguno `null`, p. ej. `granada` como en TSB, para probar fallback), 1–2 hijos (al menos uno menor en varias), 1 pariente adulto de la casa, 2 cortesanos. La coherencia con `military.json` se valida en harness.
- **Educación:** `marcial` Mando +6, vigor +2, prestigio +1 al llegar a mayoría / +0 al heredar; `cortesana` +2, +1, +2 / +5; `eclesiastica` 0, +3, +3 / +8.
  - Mayoría (16): `command = adult_base_command + education.command_bonus` (marcial 56, cortesana 52, eclesiástica 50); `vigor_max += vigor_bonus`, `vigor = min(vigor_max, vigor + vigor_bonus)`; `faction.prestige += prestige_on_majority`; `educated=true`.
  - Herencia adulta: `ruler.command = 50 + command_bonus + min(age − 16, 12)` (Juana, 18, cortesana ⇒ 52+2 = 54; a los 20 ⇒ 56); `faction.prestige += prestige_on_inherit`; el retrato del heredero es `""` (sin retrato TSB propio; el mapa muestra iniciales).
  - Regencia (heredero menor): `ruler.command = max(20, 50 + command_bonus − 12)` (marcial ⇒ 44; cortesana ⇒ 40; eclesiástica ⇒ 38); `regency=true`; `faction.prestige −= 5`; al alcanzar 16 termina la regencia: `command = 50 + command_bonus` (marcial 56) y `+prestige_on_majority`.
- **Sucesión (D-094 / D-068f):** 1) hijo/a vivo de mayor edad entre los **adultos** (≥16); 2) si no hay adultos, el hijo/a menor de mayor edad → regencia; 3) si no hay hijos: pariente adulto de la casa de mayor edad; 4) si no, cortesano adulto de mayor edad; el **cónyuge nunca hereda**; si no hay nadie, el gobernante no muere (se registra `no_heir`). Hembras y varones heredan por igual (primogenitura sin distinción de sexo).
- **Eventos anuales** (cierre de año, Q4, con `Engine.rng_float()` persistido, orden determinista por `fid` ordenado): (a) envejecimiento +1; (b) pérdida de vigor por edad (`≥55`: −2; `≥70`: −4; mínimo 0; vigor 0 ⇒ muerte por enfermedad); (c) peste: tirada anual por facción (`annual_chance`), si toca +`mortality_add` este año; (d) muerte de cada personaje: `rate = mortality[edad] + plague_add`; si `rate >= 1.0` muere sin tirada; si no, tirada `rng_float() < rate`; (e) nacimientos: si gobernante vivo y cónyuge vivo y `children < 6` y edad del cónyuge en [18,45]: tirada `rng_float() < fertility`; nombre de una lista fija por facción (`names` en datos: p. ej. 4 nombres masculinos y 4 femeninos) y sexo alterno determinista (índice del hijo); (f) mayoría/educación; (g) sucesiones y regencias (para todas las facciones, jugador e IA); (h) IA: educación de hijos menores según postura (agresiva→marcial, defensiva→eclesiástica, equilibrada→cortesana) cuando no tengan educación asignada por el jugador. Eventos del jugador al boletín/crónica; los de IA solo al estado.
- **Matrimonio (`family.marry(fid, target, child_id="")`):** requiere hijo/a vivo, soltero y con edad ≥ `marriage_min_age` (o gobernante viudo si `spouse` vacío); si no, `no_suitor`. Aceptación calculada por `Diplomacy.evaluate_marriage`. Éxito: `relation += 25` (tope 100), `diplomacy.marriages += {a,b,child_id,since_year,until_year: year+3,years:3}` (bonus revertido −25 al expirar), hijo marcado `married=true`, apoyo +4, evento. Coste 1 PG, orden `family_marriage:<target>:<child_id|ruler>`.

### 3.2 `content/tsb/data/diplomacy.json`

```json
{
  "version": 1, "campaign_id": "dos_coronas_1337",
  "relations": {"default": 0, "pairs": [["france","england",-60], ["france","scotland",45], ["france","papacy",10], ["france","castile",20], ["france","hre",-10], ...]},
  "acceptance": {
    "marriage":  {"base": 45, "relation_weight": 0.35, "power_scale": 20, "power_min": -15, "power_max": 15, "posture": {"agresiva": -5, "equilibrada": 0, "defensiva": 5}, "threshold": 50},
    "alliance":  {"base": 35, "relation_weight": 0.60, "power_scale": 20, "power_min": -10, "power_max": 20, "posture": {"agresiva": -5, "equilibrada": 0, "defensiva": 5}, "threshold": 55, "min_relation": 0},
    "tribute":   {"base": 35, "relation_weight": 0.30, "gold_divisor": 10, "gold_cap": 20, "posture": {"agresiva": -5, "equilibrada": 0, "defensiva": 5}, "threshold": 55},
    "vassal":    {"base": 50, "relation_weight": 0.25, "ratio_margin": 2.0, "ratio_scale": 10, "ratio_cap": 20, "posture": {"agresiva": 10, "equilibrada": 0, "defensiva": -5}, "threshold": 55},
    "peace":     {"base": 25, "relation_weight": 0.15, "war_quarter_weight": 5, "war_quarter_cap": 8, "power_scale": 20, "power_min": -10, "power_max": 25, "posture": {"agresiva": -10, "equilibrada": 0, "defensiva": 8}, "threshold": 50}
  },
  "alliance": {"pg_cost": 1, "min_years": 1, "max_years": 5, "default_years": 3, "order_prefix": "diplomacy_alliance:", "relation_gain": 5, "support": 3},
  "tribute": {"pg_cost": 1, "min_gold_per_year": 100, "max_gold_per_year": 400, "gold_step": 50, "default_gold_per_year": 200, "default_years": 3, "min_years": 1, "max_years": 5, "order_prefix": "diplomacy_tribute:", "relation_gain": 5, "missed_relation_penalty": -15, "support_paid": -1, "support_received": 1},
  "vassal": {"pg_cost": 2, "min_power_ratio": 2.0, "tribute_per_year": 150, "order_prefix": "diplomacy_vassal:", "support_vassal": -5, "support_lord": 2},
  "bribe": {"pg_cost": 1, "cost_gold": 200, "base_relation_gain": 20, "diminishing": 0.5, "min_gain": 1, "order_prefix": "diplomacy_bribe:"},
  "peace": {"pg_cost": 1, "forced_years": 5, "order_prefix": "diplomacy_peace:", "break_prestige_penalty": 20, "break_relation_penalty": 30, "break_support_penalty": 10, "support_signed": 5, "occupied_keep": true},
  "governor": {"pg_cost": 1, "bonus_production": 0.10, "support_on_assign": 1, "support_per_region_per_quarter": 1, "support_cap_per_quarter": 3, "assign_order_prefix": "diplomacy_governor:", "remove_order_prefix": "diplomacy_unassign_governor:"},
  "commander": {"pg_cost": 1, "assign_order_prefix": "diplomacy_commander:", "remove_order_prefix": "diplomacy_unassign_commander:"},
  "support": {"initial": 50, "min": 0, "max": 100, "low_threshold": 25, "high_threshold": 75, "low_pg_penalty": 2, "high_annual_prestige": 3, "annual_drift": 1,
              "war_declared_attacker": -4, "war_declared_defender": -2, "battle_won": 3, "battle_lost": -4, "region_captured": 5, "region_lost": -6, "shortage": -5,
              "marriage": 4, "alliance": 3, "tribute_received": 1, "tribute_paid": -1, "vassal_lord": 2, "vassal_vassal": -5, "peace_signed": 5, "peace_broken": -10, "ruler_death": -5, "plague": -6, "governor_assigned": 1},
  "ai": {"peace_min_quarters": 4, "peace_power_ratio": 0.90, "peace_max_quarters": 6, "ai_peace_min_quarters": 2, "ai_peace_power_ratio": 0.80, "alliance_relation": 45, "tribute_relation": 20, "tribute_offer_gold": 150, "offer_cooldown_years": 2, "governors_per_faction": 2},
  "casus_belli": {"tribute_default": {"relation_penalty": -15}, "peace_broken": {"relation_penalty": -30}, "ai_attack_ratio_bonus": 0.10}
}
```

`relations.pairs` iniciales (14 facciones; simétricas; las no listadas = 0): Francia–Inglaterra **−60** (guerra de los Cien Años), Francia–Escocia **+45** (Auld Alliance), Francia–Papado **+10**, Francia–Castilla **+20**, Francia–HRE **−10**, Francia–Aragón **0**, Francia–Bohemia **0**, Francia–Hungría **+5**, Francia–Polonia **+5**, Francia–Granada **−20**, Francia–Mamelucos **−25**, Francia–Horda de Oro **−25**, Francia–Bizancio **−10**; Inglaterra–Escocia **−50**, Inglaterra–Francia **−60**, HRE–Papado **−15**, HRE–Bohemia **−20**, HRE–Hungría **0**, Castilla–Aragón **−15**, Castilla–Granada **−40**, Aragón–Granada **−30**, Aragón–Francia 0, Papado–Bizancio **−20**, Polonia–Horda de Oro **−35**, Hungría–Horda de Oro **−30**, Escocia–Inglaterra −50, etc. (el resto 0; el archivo contiene la lista completa y única).

**Fórmulas deterministas (documentadas en D-095):**
- `power(fid)` = `Σ get_army_power(ejército, región, false, "N1")` de todos sus ejércitos + `0,5 × Σ` poder de sus guarniciones (con `attack × (hp/hp_max) × (0,5 + moral×0,005) × (1,10 favorable) × factor de mando`, redondeado a entero). Sin RNG.
- `power_term(self, target, scale, pmin, pmax) = clamp((power(self) − power(target)) / max(1, power(target)) × scale, pmin, pmax)`.
- `score = base + relation_weight × relation(self, target) + power_term + posture_term(postura del objetivo)`; se acepta si `score ≥ threshold`; si no ⇒ `relation_too_low` (documentado: «propuesta rechazada; el puntaje no alcanza el umbral»). Para `alliance`: si `relation < min_relation` ⇒ `relation_too_low` sin calcular. Para `vassal`: si `power(target) < min_power_ratio × power(self)` ⇒ `vassal_too_weak`; `score = base + relation_weight×relation + clamp((power(target)/power(self) − ratio_margin)×ratio_scale, 0, ratio_cap) + posture`; el término de poder es 0 si el ratio es justo el mínimo.
- **Soborno:** `gain = max(min_gain, round(base_relation_gain × diminishing^count_pair_year))`: 1.º +20, 2.º +10, 3.º +5, 4.º +3, 5.º +1…; coste 200 oro/soborno; `bribes[pair] = {year, count}` se reinicia al cambiar de año; `relation += gain` con tope 100; +1 PG; sin aceptación (siempre acepta si hay oro).
- **Paz:** solo si `are_at_war(a,b)`; si no hay guerra y hay paz forzosa activa ⇒ `peace_forced`; si no hay guerra ⇒ `not_at_war`. Aceptación por fórmula `peace` con `war_quarters = turn_index − since_turn + 1` (mínimo 1). Al firmar: se eliminan las guerras entre `{a y sus vasallos}` y `{b y sus vasallos}`; `peaces += {a,b,since_year,until_year: year+5,years:5,forced:true,war_quarters}`; `support += 5`; evento. Las regiones ocupadas quedan en manos del ocupante (R3; sin anexión formal); `occupations` se conserva. **Romper la paz:** atacar a una facción con paz forzosa activa está permitido: se elimina la paz, `prestige −= 20`, `relation −= 30`, `support −= 10`, `casus_belli` del atacante contra el agredido (el agresor lo tiene contra la víctima, para la IA), evento «paz rota», y se declara la guerra. `diplomacy_peace` con paz forzosa activa ⇒ `peace_forced`.
- **Alianza:** bloquea ataques mutuos (`already_allied` sin gasto); duración 1–5 años; `until_year = since_year + years`; cuenta regresiva `until_year − year`; expira al cierre del año en que `until_year <= year+1` (una alianza de 3 años firmada en 1337 cubre 1337–1339 y expira al cerrar 1339). Al firmar: `relation += 5`; `support += 3`.
- **Tributo (voluntario):** anualidad `gold_per_year` del proponente al objetivo, 1–5 años; al cierre de cada año se paga (jugador: `treasury` + `ledger.diplomacy_gold`; IA: `factions[fid].treasury`); si el pagador no tiene oro ⇒ `relation −= 15`, `casus_belli` del acreedor contra el deudor, evento; al expirar, fin. `support`: pagador −1, receptor +1 por pago anual.
- **Vasallaje:** `vassalages += {vassal, lord, since_year, tribute_per_year: 150}` (indefinido); al cierre de año el vasallo paga 150 oro al señor (mismo tratamiento de impago: `relation −15`, casus belli); el vasallo entra en las guerras del señor (`on_war_declared`); el señor puede asignar gobernador en regiones del vasallo (`governors[rid] = {faction: lord, character: char}`); `support`: vasallo −5 al firmar (y −1 por tributo pagado), señor +2 al firmar. El vasallo no puede ofrecer vasallaje dos veces (`treaty_active`). La paz del señor con un enemigo también pacifica a sus vasallos (se eliminan las guerras casa–casa). Sin liberación voluntaria en R4.
- **Apoyo popular:** inicial 50; cambios de la tabla de `support`; reset de deltas cada trimestre (`support_last_delta`), el boletín muestra la línea «Apoyo popular: N/100 (±D este trimestre).»; crónica anual: «Apoyo popular: N/100.»; `< 25` ⇒ `get_pg_max()` resta 2; `> 75` ⇒ +3 prestigio al cierre de año; deriva anual de ±1 hacia 50. Incluye: guerra declarada (atacante −4 / defensor −2), batalla ganada +3 / perdida −4, región capturada +5 / perdida −6, escasez económica (evento `escasez`) −5, boda +4, alianza +3, tributo recibido +1 / pagado −1, vasallaje señor +2 / vasallo −5, paz firmada +5, paz rota −10, muerte del gobernante −5, peste −6, gobernador asignado +1, +1 por región gobernada y trimestre (máx. +3).
- **IA diplomática (D-096):** determinista, sin RNG; evalúa propuestas del jugador con la misma tabla; **propone paz** al jugador si `war_quarters ≥ ai.peace_min_quarters (4)` y (`power(IA)/power(enemigo) ≤ 0.90` o `war_quarters ≥ 6`), con una oferta pendiente por par (`offers`; el jugador la acepta/rechaza con `accept_offer`/`reject_offer`, 0 PG); **IA–IA:** si `war_quarters ≥ 2` y (`ratio ≤ 0.80` o `war_quarters ≥ 8`) el bando más fuerte propone y el otro acepta si `score_peace ≥ threshold` ⇒ paz firmada (cuenta regresiva 5 años). **Ofertas de alianza/tributo:** al cierre de año, facción IA no agresiva y no en guerra con el jugador, sin oferta pendiente y con `relation ≥ alliance_relation (45)` (alianza, 3 años) o `relation ≥ tribute_relation (20)` (tributo de 150 oro/año a 3 años) ⇒ oferta al jugador. **IA–IA alianzas:** al cierre de año, pares IA–IA no beligerantes, no agresivos, `relation ≥ 45`, no aliados, con probabilidad determinista (sin RNG: si la relación es ≥ 55 o `(year + idx) % 2 == 0` con relación ≥ 45) y aceptación por fórmula ⇒ alianza de 3 años. **Gobiernos IA:** al cierre de año (y en Q1 del primer año), cada facción IA asigna hasta `governors_per_faction (2)` gobernadores: personaje adulto disponible de mayor vigor a la región propia de mayor `base_wealth` sin gobernador (empate: id alfabético). **Familia IA:** educación según postura; herencia con la misma regla que el jugador.
- **Cifras de ejemplo para C2:** (1) poder con comandante: 2 milicias en llanura (2 × 4 × 0,85 × 1,10 = 7,48 de unidades) × factor de mando; Felipe VI (74): 7,48 × 1,096 = 8,20; cortesano con Mando 84: 7,48 × 1,136 = 8,50; al quitar el comandante vuelve a 8,20 (la fórmula y constantes de R3 no cambian; el 8,20 de R3 ya incluía el Mando 74 del gobernante). (2) boda Francia→Escocia (relación 45, poder similar, objetivo defensivo): `45 + 0,35×45 + power_term + 5 = 65,75 + power_term ≥ 50` ⇒ aceptada; Francia→Inglaterra (relación −60, objetivo agresivo): `45 − 21 + power_term − 5 ≈ 19 + power_term < 50` ⇒ rechazada (`relation_too_low`). (3) alianza Francia–Escocia: `35 + 0,6×45 + power_term + 5 = 67 + power_term ≥ 55` ⇒ aceptada. (4) tributo Francia→Papado (relación 10) con 200 oro/año: `35 + 3 + 20 + 0 = 58 ≥ 55` ⇒ aceptado; con 100 oro: `35 + 3 + 10 = 48 < 55` ⇒ rechazado. (5) soborno: 200 oro ⇒ +20; segundo 200 oro ⇒ +10; tercero ⇒ +5. (6) paz: ejemplo Francia vs Inglaterra tras 6 trimestres de guerra (`war_quarters = 6`), relación −60, poder Francia 2× Inglaterra, Inglaterra agresiva: `25 − 9 + 30 + 20 − 10 = 56 ≥ 50` ⇒ aceptada. (7) gobernador: producción de Normandía ×1,10 (valores redondeados tras el bonus). (8) regencia: heredero menor marcial ⇒ Mando 44; al cumplir 16 ⇒ 56.

## 4. Estado y contratos de sistemas

### 4.1 `GameState.dynasty` (inicializado por `_ensure_dynasty_state(modo)` en `game_state.gd`)

```
{ "version": 1,
  "factions": { "<fid>": {
      "ruler": {"id","name","age","gender","command","vigor","vigor_max","portrait","education","married"},
      "spouse": { ... } | {},
      "children": [ {"id","name","age","gender","education","educated","married","command","vigor","vigor_max"} ],
      "relatives": [ {"id","name","age","gender","relation","command","vigor","vigor_max"} ],
      "courtiers": [ {"id","name","age","gender","command","vigor","vigor_max"} ],
      "fertility": 0.16, "regency": false, "ruler_id": "<fid>_ruler" } },
  "counter": 0, "quarter_events": [ {"kind":"birth|death|majority|plague|ruler_death|succession|regency_end|education|marriage|no_heir","faction":"fid","player":true,"vars":{...}} ],
  "ai_last": {} }
```
`modo`: 1 = inicial completa (campaña nueva); 2 = migración (gobernante con edad/vigor/ Mando de datos + parientes y cortesanos de `family.json`; cónyuge e hijos vacíos); 0 = normalizar lo existente (si falta/vacío en campaña ⇒ modo 2). Muestra R1 (`not is_campaign`): `{"version":1,"factions":{},"counter":0,"quarter_events":[],"ai_last":{}}`.

### 4.2 `GameState.diplomacy` (inicializado por `_ensure_diplomacy_state(modo)`)

```
{ "version": 1,
  "relations": { "france|england": -60, ... },          # clave "a|b" con a<b alfabético; simétrico
  "alliances": [ {"a","b","since_year","until_year","years"} ],
  "tributes": [ {"from","to","gold_per_year","since_year","until_year","years"} ],
  "vassalages": [ {"vassal","lord","since_year","tribute_per_year"} ],
  "peaces": [ {"a","b","since_year","until_year","years","forced":true,"war_quarters"} ],
  "marriages": [ {"a","b","child_id","since_year","until_year","years"} ],
  "governors": { "<region_id>": {"faction":"<fid que asigna>", "character":"<char_id>"} },
  "commanders": { "<army_id>": "<char_id>" },
  "support": { "<fid>": 50, ... }, "support_last_delta": { "<fid>": 0, ... },
  "casus_belli": [ {"by":"fid","against":"fid","reason":"tribute_default|peace_broken","since_year":1337} ],
  "offers": [ {"id":"offer_1","from":"fid","to":"fid","kind":"peace|alliance|tribute","years":3,"gold_per_year":0,"created_year":1337,"created_quarter":4} ],
  "bribes": { "a|b": {"year": 1337, "count": 2} },
  "quarter_events": [ {"kind":"marriage|alliance|tribute|vassal|bribe|peace|peace_broken|peace_offer|alliance_offer|tribute_offer|governor|governor_removed|commander|commander_removed|treaty_expired|tribute_paid|tribute_received|tribute_default|vassal_tribute|casus_belli|support","faction":"fid","player":true,"vars":{...}} ],
  "offer_counter": 0, "ai_last": {} }
```
`modo`: 1 = campaña nueva (relaciones iniciales de `diplomacy.json`, apoyo 50 en las 14); 2 = migración (relaciones 0, apoyo 50, sin tratados); 0 = normalizar. Muestra R1: estructura vacía (`factions` no; `support {}`, etc.).

### 4.3 `FamilySystem` (`autoload/family_system.gd`, `class_name FamilySystem`, autoload `/root/Family`)

- `text(key, vars={}) -> String`, `error_text(reason) -> String` (lee `content/tsb/text/es.json`: `sections.family.*`, `sections.errors.*`; `_ensure_loaded` de `family.json`).
- `is_campaign()`, `_player_only(fid) -> String` (`no_game|invalid_faction|campaign_only`), `_state()`, `_engine()`.
- Consultas: `get_ruler(fid)`, `get_spouse(fid)`, `get_children_of(fid, include_dead=false)`, `get_relatives(fid)`, `get_courtiers(fid)`, `get_characters(fid, include_ruler=true, exclude_dead=true) -> Array` (cada dict con `role`: `ruler|spouse|child|relative|courtier`), `get_character(fid, char_id) -> Dictionary` (con `role`), `get_character_name(fid, char_id) -> String`, `get_heir(fid) -> Dictionary` (con `command` esperado si heredara hoy; `regency` bool), `get_succession_info(fid) -> Dictionary` (`heir`, `order`, `regency`, `spouse_excluded`), `get_tree_data(fid) -> Dictionary` (`ruler`, `spouse`, `children`, `relatives`, `courtiers`, `heir`, `regency`, `majority_age`, `education`), `get_minor_children(fid)`, `get_majority_age() -> int`, `get_education_ids() -> Array`, `get_education_name(edu) -> String`, `get_education_info(edu) -> Dictionary`, `get_ruler_command(fid) -> int`, `get_ruler_name(fid) -> String`, `get_ruler_portrait_path(fid) -> String` (`res://content/tsb/art/<portrait>` o `""`), `get_council_actions() -> Array` (3 acciones: `family_marriage`, `family_educate`, `family_tree`; cada una `{id, action, label, description, pg_cost}`).
- Órdenes del jugador (por `TurnEngine.issue_order`; devuelven `{ok, reason, ...}`; rechazos sin gastar PG/oro): `marry(fid, target_fid, child_id="") -> Dictionary` (1 PG; orden `family_marriage:<target>:<child_id|ruler>`; aceptación vía `Diplomacy.evaluate_marriage(fid,target,child_id)` — si el autoload no está, `relation_too_low`; éxito ⇒ aplica relación/boda/apoyo/evento), `educate(fid, child_id, education) -> Dictionary` (1 PG; orden `family_educate:<child_id>`; errores `no_children`, `invalid_character`, `invalid_argument`), `get_tree` (consulta libre, 0 PG). `error_text`.
- Resolución: `on_turn_begin()` (nada o limpia eventos del trimestre), `resolve_quarter() -> Dictionary` (eventos anuales en Q4 con RNG del motor; educación IA; devuelve `{events, births, deaths, inheritances, ai}`), `build_bulletin_lines() -> Dictionary` (`{actions: [], events: [], annual: []}` solo eventos con `player=true`, usando `text("family.lines.<kind>")`/`text("family.annual.<kind>")`; los de IA no salen). Helper `add_event(kind, faction, is_player, vars)`.

### 4.4 `DiplomacySystem` (`autoload/diplomacy_system.gd`, `class_name DiplomacySystem`, autoload `/root/Diplomacy`)

- `text`, `error_text`, `is_campaign`, `_player_only`, `_state`, `_engine`, `_family` (`get_node_or_null("/root/Family")`), `get_player()`.
- Consultas: `get_relation(a,b) -> int` (simétrica; 0 si no existe), `get_relation_status(a,b) -> String` (`hostile|cool|neutral|friendly|close`: ≤−40 hostil, <0 fría, <25 neutral, <60 cordial, ≥60 muy cordial), `get_power(fid) -> int`, `are_allied(a,b) -> bool`, `get_alliance(a,b) -> Dictionary`, `are_peace_forced(a,b) -> bool`, `get_peace(a,b) -> Dictionary`, `get_liege(fid) -> String`, `get_vassals(lord) -> Array`, `is_vassal_of(vassal, lord) -> bool`, `get_alliances(fid) -> Array` (con `other`, `years_remaining`), `get_tributes(fid) -> Array` (con `direction`: `out|in`, `other`, `years_remaining`), `get_vassalages(fid) -> Array`, `get_peaces(fid) -> Array` (con `other`, `years_remaining`), `get_marriages(fid) -> Array` (con `other`, `years_remaining`), `get_treaties(fid) -> Array` (lista combinada `{kind, other, other_name, years_remaining, label}` para UI/mapa), `get_casus_belli(by, against) -> Dictionary|{}`, `get_support(fid) -> int`, `get_support_delta(fid) -> int`, `get_support_pg_penalty(fid) -> int`, `get_offers_to(fid) -> Array` (con `id, from, from_name, kind, years, gold_per_year`), `get_governor(region_id) -> Dictionary`, `get_governor_name(region_id) -> String`, `get_governor_bonus(region_id) -> float` (`governor.bonus_production` si hay gobernador válido en región de la facción que lo asignó o de su vasallo; si no 0.0), `get_governed_regions(fid) -> Array`, `get_commander_assignment(army_id) -> Dictionary` (`{army_id, faction, character, name, command}` o `{}`), `get_governor_candidates(fid) -> Array`, `get_commander_candidates(fid) -> Array` (personajes adultos asignables no ocupados: cónyuge, hijos adultos, parientes, cortesanos; nunca el gobernante), `get_council_actions() -> Array` (5: `diplomacy_alliance`, `diplomacy_tribute`, `diplomacy_vassal`, `diplomacy_bribe`, `diplomacy_peace`).
- Evaluación: `evaluate_marriage(self_fid, target, child_id) -> {ok, reason, score, threshold}`, `evaluate_alliance(self_fid, target, years)`, `evaluate_tribute(self_fid, target, gold_per_year, years)`, `evaluate_vassalage(self_fid, target)`, `evaluate_peace(self_fid, target)` — deterministas, sin RNG ni efectos.
- Órdenes del jugador (gating/PG; rechazos sin gastar PG/oro; devuelven `{ok, reason, ...}`): `propose_alliance(fid, target, years=3)` (1 PG, `diplomacy_alliance:<target>`), `propose_tribute(fid, target, gold_per_year=200, years=3)` (1 PG, `diplomacy_tribute:<target>`), `propose_vassalage(fid, target)` (2 PG, `diplomacy_vassal:<target>`), `bribe(fid, target)` (1 PG, `diplomacy_bribe:<target>`, 200 oro), `propose_peace(fid, target)` (1 PG, `diplomacy_peace:<target>`), `accept_offer(offer_id)` (0 PG, solo ofertas dirigidas al jugador), `reject_offer(offer_id)` (0 PG), `assign_governor(fid, region_id, character_id)` (1 PG, `diplomacy_governor:<region_id>`), `remove_governor(fid, region_id)` (1 PG, `diplomacy_unassign_governor:<region_id>`), `assign_commander(fid, army_id, character_id)` (1 PG, `diplomacy_commander:<army_id>`), `remove_commander(fid, army_id)` (1 PG, `diplomacy_unassign_commander:<army_id>`).
- Rechazos: `campaign_only`, `no_game`, `invalid_faction`, `invalid_target` (target == self o desconocido), `at_war` (alianza/tributo/vasallaje en guerra), `already_allied` (alianza existente o atacar a un aliado), `treaty_active` (tributo/vasallaje ya activo), `peace_forced` (paz con paz forzosa activa), `not_at_war` (paz sin guerra), `vassal_too_weak`, `relation_too_low` (rechazo de aceptación), `insufficient_gold` (soborno < 200; antes de PG), `insufficient_pg`, `order_used`, `invalid_argument` (años/oro/educación fuera de rango), `invalid_character`, `character_busy` (ya gobernador o comandante), `foreign_region` (región no propia ni de vasallo), `invalid_army` (ejército ajeno/inexistente), `invalid_region`, `no_governor`, `no_commander`, `no_children`, `no_suitor` (los dos últimos desde Family).
- Efectos laterales para integración: `on_war_declared(a, b)` (vasallos entran en guerra; apoyo; casus belli/ruptura ya gestionada antes), `break_peace(a, b)` (penalizaciones: prestigio/relación/apoyo/casus belli/evento; elimina la paz), `add_support(fid, delta, reason="")`, `_add_diplomacy_gold(delta)` (solo jugador: `state.treasury`, `ledger.diplomacy_gold`; IA: `factions[fid].treasury`), `_change_faction_treasury(fid, delta)`.
- Resolución: `on_turn_begin()`, `resolve_quarter(econ_result: Dictionary = {}) -> Dictionary` (apoyo por batallas/eventos; cierre de año: tributos, expiraciones, deriva/prestigio por apoyo, IA diplomática, ofertas, gobiernos IA; NO consume RNG), `build_bulletin_lines() -> Dictionary` (`{support_line: String, actions: [], events: [], annual: []}`: `support_line` siempre en campaña; eventos con `player=true`; `annual` incluye línea de apoyo y eventos del jugador del trimestre), `ai_last`.

### 4.5 Integración (lead)

- `game_state.gd`: `dynasty`, `diplomacy`; helpers `_ensure_dynasty_state(modo)`, `_ensure_diplomacy_state(modo)`; `to_dict`/`from_dict`; `_new_ledger` añade `diplomacy_gold: 0`.
- `save_manager.gd`: `SAVE_VERSION := 4`.
- `turn_engine.gd`: `begin_turn` llama `family.on_turn_begin()` y `diplomacy.on_turn_begin()`; `get_pg_max` resta `diplomacy.get_support_pg_penalty(player)`; `end_turn`: tras economía y militar → `family.resolve_quarter()` → `diplomacy.resolve_quarter(econ_result)`; refresca `econ_result.ledger/treasury_after/prestige`; fusiona `family.build_bulletin_lines()` y `diplomacy.build_bulletin_lines()` en `actions`/`events`; añade `support_line` a la categoría `support`; añade `annual` de ambos a `state.annual_notes`; `econ_result["family"]`/`["diplomacy"]`.
- `economy_system.gd`: `get_region_production` aplica `(1 + Diplomacy.get_governor_bonus(rid))` antes de redondear; `build_bulletin_categories` incluye `diplomacy_gold` en el net y una línea condicional `bulletin.lines.diplomacy_gold` si ≠ 0.
- `military_system.gd`: `get_commander*` leen el gobernante de `state.dynasty` (fallback `military.json`); `_units_power` agrupa por `army_id` y aplica el factor de mando del comandante asignado (`state.diplomacy.commanders`, búsqueda del personaje en `state.dynasty`) o del gobernante; `get_army_power` usa el comandante del ejército; `attack_region` rechaza `already_allied` y rompe paz forzosa (`break_peace`) antes de declarar guerra; `_ai_faction_turn`/`_ai_attack` no atacan aliados ni rompen paz forzosa; `_declare_war` llama `diplomacy.on_war_declared`; `get_commander`/`get_commander_command` siguen funcionando sin autoload `Diplomacy`/`Family` (R3 harness instancia solo State/Save/Engine/Economy/Military/UI).
- `ui_manager.gd`: `SCREEN_PATHS` + `family`, `diplomacy`, `governors`; help fusionada de `es.json`; retrato del consejero económico intacto (`ADVISOR_PORTRAIT_PATH`, `advisor_economy.png`, `ECONOMY_HELP_CONTEXTS`, `MILITARY_HELP_CONTEXTS`).
- `council_screen.gd`: pestañas Familia (3 acciones de `Family.get_council_actions()`) y Diplomacia (5 de `Diplomacy.get_council_actions()` + botón `GovernmentButton` «Gobernadores y comandantes»); muestra R1/sample: acciones deshabilitadas + aviso (`council.family.unavailable`, `council.diplomacy.unavailable`); `Action_family_*_Button`, `Action_diplomacy_*_Button`, `GovernmentButton`.
- `map_screen.gd`: retrato/nombre/Mando del gobernante vía `mil.get_commander_*` (cambia tras herencia; sin retrato ⇒ iniciales); panel de facción con tratados activos y cuenta regresiva (`Diplomacy.get_treaties(owner)`), y apoyo si procede.

### 4.6 Textos (`content/tsb/text/es.json`) — claves que usarán sistemas y UI

- `council.family.{summary,unavailable,actions.{marriage,educate,tree}.{label,description}}`; `council.diplomacy.{summary,unavailable,government_label,government_description,actions.{alliance,tribute,vassal,bribe,peace}.{label,description}}`.
- `family.{title,subtitle,unavailable,tree.*,educations.{marcial,cortesana,eclesiastica}.{name,description},lines.<kind>,annual.<kind>,actions.*}`.
- `diplomacy.{title,subtitle,unavailable,relations.*,treaties.*,offers.*,lines.<kind>,annual.<kind>,support.*,governors.*,commanders.*,targets.*}`.
- `screens.family.*`, `screens.diplomacy.*`, `screens.governors.*`; `help.{family,family_marriage,family_educate,family_tree,diplomacy,diplomacy_alliance,diplomacy_tribute,diplomacy_vassal,diplomacy_bribe,diplomacy_peace,governors,governors_governor,governors_commander}` (`title`, `text`, `advisor`).
- `errors.*`: nuevos `no_suitor`, `no_children`, `relation_too_low`, `already_allied`, `treaty_active`, `peace_forced`, `vassal_too_weak`, `at_war`, `invalid_character`, `character_busy`, `no_governor`, `no_commander` (y los existentes `not_at_war`, `invalid_argument`, `insufficient_gold`, `insufficient_pg`, `order_used`, `foreign_region`, `invalid_army`, `invalid_target`, `campaign_only`, `invalid_region`, `invalid_faction`). 12 códigos R4 nuevos.
- `bulletin.lines.diplomacy_gold`; `text.schema.json` requiere `family`, `diplomacy` (además de las secciones existentes).

## 5. Criterios C1–C10 y verificación

| Criterio | Verificación |
|---|---|
| C1 Datos | `run_r4_tests`: `family.json`/`diplomacy.json` contra schemas; 14 facciones; gobernantes == comandantes (nombre/Mando/vigor/retrato); 3 educaciones; tabla de mortalidad; peste; mayoría 16; 14 relaciones iniciales clave; umbrales/duraciones |
| C2 Paridad | cifras reproducidas: herencia con dos hijos (adulto+marcial menor; cónyuge excluido; fallback pariente), alianza 3 años año a año, tributo descontado, soborno 200⇒+20 y segundo⇒+10, paz aceptada + paz forzosa bloquea/rompe con penalización, gobernador ⇒ producción ×1,10, comandante ⇒ poder 8,99→9,32, regencia 44→56 |
| C3 Flujos UI | UI smoke R4 (ui-r4) con capturas 1920×1080: matrimonio aceptado y rechazado, educar, árbol, alianza, tributo, vasallaje, soborno, paz firmada, romper paz, gobernador, comandante, herencia (retrato/Mando), apoyo en boletín, cuenta regresiva; ayuda `?` y Consejero; `_audit_enabled_buttons` (0 muertos) |
| C4 Órdenes/rechazos | harness R4: cada código con texto y sin gasto; PG 1/2; prefijos de orden; 1 uso/trimestre |
| C5 Save v4 | roundtrip complejo (tratados, boda, heredero menor, gobernadores/comandantes) hash exacto + RNG; batalla N3 activa + estado R4; herencia pendiente (edad 85) idéntica con/sin cargar; migraciones v3→v4, v2→v4, v1 real/v0 → R1; cabecera 4 |
| C6 Arte | 0 generación R4 (`omg jobs`), 14 retratos TSB usados (harness estático + UI smoke), `art_audit.md` r4, `manifest.transferred` 264 sin altas, sin `art_previews` nuevas |
| C7 Textos | `es.json` válido (schema con family/diplomacy); claves R4; errores con texto; pantallas nuevas sin literales prohibidos; R3-341 verde |
| C8 IA | determinismo (2 partidas misma semilla → mismo hash; `diplomacy.resolve_quarter` no consume RNG); IA propone paz y firma tratados; hereda gobernantes (HRE fixture edad 85 en loop); asigna gobernadores; posturas visibles en loop |
| C9 Pruebas | R1 194/0; R2 308/0; R3 412/0; R4 harness numerado; UI smoke R4; loop R4 2 años exit 0 con hash; copia limpia; MCP godot_run 30/300 |
| C10 Inmutables | TSB 6053/2 571 107 754/0; sin REA; sin R5/R6; R2 economía y R3 fórmulas sin regresión; `C:\Godot`/OMG sin cambios |

## 6. Riesgos y mitigaciones

1. **R2/R3 harness y RNG:** los eventos familiares de fin de año consumen `Engine.rng` (persistido) en Q4 y desplazan eventos económicos de años posteriores; los tests R2/R3 comparan ejecuciones idénticas (no valores RNG fijos), salvo las aserciones de versión de save. Verificación temprana de R1/R2/R3 tras integrar; si algún test R2/R3 se rompe por valores fijos, revisar antes de tocar el harness (solo se permiten las 2+3 aserciones de versión).
2. **HUD/PG:** apoyo por defecto 50 ⇒ penalización 0; `Invierno 1337 … PG: 38/38` de R2 intacto.
3. **Boletín R2/R3:** solo líneas R4 con eventos del jugador; apoyo va a la categoría «Apoyo» (no a «Eventos»); R2 `event_lines.size()==1` intacto en Q1.
4. **R3 harness sin autoloads R4:** `military_system.gd` no debe requerir `/root/Family` ni `/root/Diplomacy`; lee `state.dynasty`/`state.diplomacy` si existen.
5. **Guardado:** `from_dict` normaliza tipos (int/bool/string) en `dynasty`/`diplomacy`; `canonical_hash` determinista (claves ordenadas). Roundtrip R1/R2/R3 comprueban hash exacto.
6. **Arte:** sin generación; herederos sin retrato ⇒ iniciales (cambio visible retrato/Mando tras herencia); `art_audit.md` r4 documenta cada necesidad.
7. **Alcance:** vassalaje y ofertas en UI pueden ser mínimos (una pantalla con listas y botones); el motor y el harness cubren todas las reglas; el UI smoke debe capturar todas las acciones C3 con fixtures deterministas.

## 7. Orden de ejecución

1. AG-0: plan + contrato (este documento); `family.json`/`diplomacy.json` + schemas + sistemas en paralelo (AG-1/AG-2); lead: `game_state`, `save`, `economy`, `turn_engine`, `military`, textos, `project.godot` (autoloads Family/Diplomacy) y datos de comandantes (vigor).
2. Lead: harness R4 + loop R4 + verificación R1/R2/R3 temprana; corrige integración.
3. AG-3: UI R4 + UI smoke + capturas; lead revisa.
4. Lead: evidencia (harness, ui, loop, OMG, TSB C10, copia limpia, MCP), reporte, README/STATUS/skill, D-094/095/096.
5. AG-4: auditoría independiente; lead corrige B/M/m, re-verifica; re-auditoría.
6. Commit, tag anotado `gk2f-r4`, push, clon público + verificación post-push; cierre.
