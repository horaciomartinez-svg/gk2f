class_name FamilySystem
extends Node
## R4 — Sistema de familia y dinastía (autoload `Family`).
##
## Ministerio de Familia: árbol dinástico de las 14 casas, matrimonios (1 PG),
## educación de hijos (1 PG), consulta del árbol (0 PG), mayoría de edad,
## peste, muerte por edad/enfermedad, herencia (con regencia y fallback sin
## cónyuge, regla D-068f) y educación de la IA. Los eventos anuales se
## resuelven al cierre del año (trimestre 4) con el RNG persistido del motor
## (`Engine.rng_float()`), en orden determinista por facción (fid ordenado).
##
## Estado persistente: `GameState.dynasty` (ver docs/plans/r4_ag0_plan.md §4.1).
## Datos: `content/tsb/data/family.json` (reglas + 14 facciones; gobernantes =
## comandantes de military.json en nombre/Mando/retrato, más vigor/vigor_max).
##
## Fórmulas (documentadas en D-094 y en docs/plans/r4_ag0_plan.md §3.1):
## - Mayoría (16): command = 50 + education.command_bonus; vigor_max += vigor_bonus;
##   vigor = min(vigor_max, vigor + vigor_bonus); prestigio += prestige_on_majority.
## - Herencia adulta: command = 50 + bonus + min(edad - 16, 12);
##   prestigio += prestige_on_inherit. Regencia (heredero menor):
##   command = max(20, 50 + bonus - 12); prestigio -= 5; al cumplir 16:
##   command = 50 + bonus (sin experiencia) y prestigio += prestige_on_majority.
## - Sucesión (D-068f): hijos adultos (mayor edad) > hijos menores (mayor edad)
##   > pariente adulto de la casa (mayor edad) > cortesano adulto (mayor edad);
##   el cónyuge nunca hereda; empate de edad: id alfabético.
## - Mortalidad anual: rate = tabla[edad] + plague.mortality_add si hay peste;
##   rate >= 1.0 muere sin tirada; si no, rng_float() < rate.
## - Vigor: desde los 55 años se pierde annual_loss (2)/año; desde los 70,
##   old_age_loss (4)/año (el tramo de vejez sustituye al normal, no se suma);
##   mínimo 0; vigor 0 al cierre del año = muerte por enfermedad.
## - Peste: una tirada por facción y año (solo con gobernante vivo);
##   si toca, +mortality_add a la mortalidad de todos sus personajes ese año.
## - Nacimientos: gobernante y cónyuge vivos, hijos vivos < 6, cónyuge en
##   [18, 45] años; rng_float() < fertility de la facción. Sexo alterno por
##   índice del hijo (par = varón, impar = hembra); nombre del pool `names`
##   del sexo con índice = nº de hijos previos de ese sexo (módulo longitud).
## - Matrimonio: el +25 de relación, el registro en diplomacy.marriages y el
##   +4 de apoyo los aplica `Diplomacy.apply_marriage`; Family solo marca al
##   hijo/a como casado/a (o crea el cónyuge del gobernante viudo), emite el
##   evento y devuelve la relación resultante.

const FAMILY_PATH := "res://content/tsb/data/family.json"
const TEXT_PATH := "res://content/tsb/text/es.json"
const ART_DIR := "res://content/tsb/art/"
const ORDER_MARRIAGE_PREFIX := "family_marriage:"
const ORDER_EDUCATE_PREFIX := "family_educate:"
const MARRIAGE_PG_COST := 1
const EDUCATE_PG_COST := 1
const MIN_COMMAND := 20
const MARRIAGE_SELECTOR_RULER := "ruler"
const SUCCESSION_DEFAULT_ORDER := ["adult_children", "minor_children", "relatives", "courtiers"]
## Educación que asigna la IA a sus hijos menores según `military_posture`
## de la facción (la IA nunca pisa la educación del jugador: solo actúa con
## facciones distintas de la del jugador).
const AI_POSTURE_EDUCATION := {
	"agresiva": "marcial",
	"defensiva": "eclesiastica",
	"equilibrada": "cortesana",
}
## Claves de evento que van a "Eventos" del boletín (la educación va a "Acciones").
const EVENT_LINE_KINDS := ["marriage", "birth", "death", "majority", "plague", "ruler_death", "succession", "regency_end", "no_heir"]
## Edad fija del nuevo cónyuge que se crea al casar a un gobernante viudo/soltero.
const NEW_SPOUSE_AGE := 24
const NEW_SPOUSE_VIGOR := 64
const NEW_SPOUSE_VIGOR_MAX := 70
const NEW_SPOUSE_COMMAND := 50

var _loaded: bool = false
var _data: Dictionary = {}
var _rules: Dictionary = {}
var _factions: Dictionary = {}
var _text_sections: Dictionary = {}


func _ready() -> void:
	_ensure_loaded()


func _state() -> GameState:
	return get_node_or_null("/root/State") as GameState


func _engine() -> TurnEngine:
	return get_node_or_null("/root/Engine") as TurnEngine


func _diplomacy() -> Node:
	return get_node_or_null("/root/Diplomacy")


func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(FAMILY_PATH)) if FileAccess.file_exists(FAMILY_PATH) else null
	if typeof(raw) == TYPE_DICTIONARY:
		_data = raw
		var rules_value: Variant = _data.get("rules", {})
		if typeof(rules_value) == TYPE_DICTIONARY:
			_rules = rules_value
		var factions_value: Variant = _data.get("factions", {})
		if typeof(factions_value) == TYPE_DICTIONARY:
			_factions = factions_value
	var traw: Variant = JSON.parse_string(FileAccess.get_file_as_string(TEXT_PATH)) if FileAccess.file_exists(TEXT_PATH) else null
	if typeof(traw) == TYPE_DICTIONARY:
		var sections_value: Variant = (traw as Dictionary).get("sections", {})
		if typeof(sections_value) == TYPE_DICTIONARY:
			_text_sections = sections_value


func _cfg(path: String, default_value: Variant = null) -> Variant:
	_ensure_loaded()
	var current: Variant = _data
	for part in path.split("."):
		if typeof(current) != TYPE_DICTIONARY or not (current as Dictionary).has(part):
			return default_value
		current = (current as Dictionary)[part]
	return current


# ---------------------------------------------------------------------------
# Textos
# ---------------------------------------------------------------------------

func text(key: String, vars: Dictionary = {}) -> String:
	_ensure_loaded()
	var current: Variant = _text_sections
	for part in key.split("."):
		if typeof(current) != TYPE_DICTIONARY or not (current as Dictionary).has(part):
			return key
		current = (current as Dictionary)[part]
	if current == null or typeof(current) in [TYPE_DICTIONARY, TYPE_ARRAY]:
		return key
	var value: String = str(current)
	for k in vars.keys():
		value = value.replace("{%s}" % str(k), str(vars[k]))
	return value


## Texto de error para un código de rechazo: `sections.errors.<reason>`;
## si no existe, devuelve el propio código (el lead externaliza todos los
## códigos en es.json; el fallback evita romper la UI si falta alguno).
func error_text(reason: String) -> String:
	var key: String = "errors." + reason
	var value: String = text(key)
	return value if value != key else reason


func is_campaign() -> bool:
	var state: GameState = _state()
	return state != null and state.is_campaign


## Gating común de órdenes: "" si `fid` es el jugador de una campaña en curso;
## si no, `no_game`, `campaign_only` o `invalid_faction`.
func _player_only(fid: String) -> String:
	var state: GameState = _state()
	if state == null or not state.has_game:
		return "no_game"
	if not state.is_campaign:
		return "campaign_only"
	if not state.factions.has(fid):
		return "invalid_faction"
	if fid != state.player_faction:
		return "invalid_faction"
	return ""


# ---------------------------------------------------------------------------
# Estado de dinastía
# ---------------------------------------------------------------------------

func _dynasty() -> Dictionary:
	var state: GameState = _state()
	if state == null:
		return {}
	var value: Variant = state.get("dynasty")
	var usable: bool = typeof(value) == TYPE_DICTIONARY \
		and typeof((value as Dictionary).get("factions")) == TYPE_DICTIONARY \
		and not ((value as Dictionary).get("factions", {}) as Dictionary).is_empty()
	if not usable:
		# Salvaguarda: si el estado aún no construyó la dinastía en campaña,
		# se usa la inicialización completa del estado (modo 1) sin pisar un
		# estado existente (si `factions` ya trae datos, no se entra aquí).
		if state.is_campaign and state.has_method("_ensure_dynasty_state"):
			state.call("_ensure_dynasty_state", 1)
			value = state.get("dynasty")
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	return value


func _faction_dyn(fid: String) -> Dictionary:
	var dyn: Dictionary = _dynasty()
	if dyn.is_empty():
		return {}
	var facs_value: Variant = dyn.get("factions", {})
	if typeof(facs_value) != TYPE_DICTIONARY:
		return {}
	var fv: Variant = (facs_value as Dictionary).get(fid, {})
	if typeof(fv) != TYPE_DICTIONARY:
		return {}
	return fv


func _spouse_of(fac: Dictionary) -> Dictionary:
	var value: Variant = fac.get("spouse", {})
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	var spouse: Dictionary = value
	if spouse.is_empty() or not _alive(spouse):
		return {}
	return spouse


func _alive(person: Dictionary) -> bool:
	return bool(person.get("alive", true))


func _alive_list(fac: Dictionary, key: String) -> Array:
	var out: Array = []
	var arr_value: Variant = fac.get(key, [])
	if typeof(arr_value) != TYPE_ARRAY:
		return out
	for pv in (arr_value as Array):
		if typeof(pv) == TYPE_DICTIONARY and bool((pv as Dictionary).get("alive", true)):
			out.append(pv)
	return out


func _faction_names(fid: String) -> Dictionary:
	_ensure_loaded()
	var fv: Variant = _factions.get(fid, {})
	if typeof(fv) != TYPE_DICTIONARY:
		return {}
	var nv: Variant = (fv as Dictionary).get("names", {})
	return nv if typeof(nv) == TYPE_DICTIONARY else {}


func _succession_rules() -> Dictionary:
	var value: Variant = _cfg("rules.succession", {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


func _effective_education(person: Dictionary) -> String:
	var edu: String = str(person.get("education", ""))
	if edu != "" and get_education_ids().has(edu):
		return edu
	return str(_cfg("rules.education_default", "cortesana"))


# ---------------------------------------------------------------------------
# Consultas
# ---------------------------------------------------------------------------

func get_ruler(fid: String) -> Dictionary:
	_ensure_loaded()
	var fac: Dictionary = _faction_dyn(fid)
	if fac.is_empty():
		return {}
	var rv: Variant = fac.get("ruler", {})
	if typeof(rv) != TYPE_DICTIONARY:
		return {}
	var ruler: Dictionary = rv
	if ruler.is_empty():
		return {}
	return ruler.duplicate(true)


func get_spouse(fid: String) -> Dictionary:
	_ensure_loaded()
	var fac: Dictionary = _faction_dyn(fid)
	if fac.is_empty():
		return {}
	var spouse: Dictionary = _spouse_of(fac)
	if spouse.is_empty():
		return {}
	return spouse.duplicate(true)


func get_children_of(fid: String, include_dead: bool = false) -> Array:
	_ensure_loaded()
	var out: Array = []
	var fac: Dictionary = _faction_dyn(fid)
	if fac.is_empty():
		return out
	var arr_value: Variant = fac.get("children", [])
	if typeof(arr_value) != TYPE_ARRAY:
		return out
	for cv in (arr_value as Array):
		if typeof(cv) != TYPE_DICTIONARY:
			continue
		var child: Dictionary = cv
		if not include_dead and not _alive(child):
			continue
		out.append(child.duplicate(true))
	return out


func get_relatives(fid: String, include_dead: bool = false) -> Array:
	_ensure_loaded()
	return _person_list(fid, "relatives", include_dead)


func get_courtiers(fid: String, include_dead: bool = false) -> Array:
	_ensure_loaded()
	return _person_list(fid, "courtiers", include_dead)


func _person_list(fid: String, key: String, include_dead: bool) -> Array:
	var out: Array = []
	var fac: Dictionary = _faction_dyn(fid)
	if fac.is_empty():
		return out
	var arr_value: Variant = fac.get(key, [])
	if typeof(arr_value) != TYPE_ARRAY:
		return out
	for pv in (arr_value as Array):
		if typeof(pv) != TYPE_DICTIONARY:
			continue
		var p: Dictionary = pv
		if not include_dead and not _alive(p):
			continue
		out.append(p.duplicate(true))
	return out


func get_minor_children(fid: String) -> Array:
	var majority: int = get_majority_age()
	var out: Array = []
	for child in get_children_of(fid):
		if int(child.get("age", 0)) < majority:
			out.append(child)
	return out


## Todos los personajes de la casa: gobernante (opcional), cónyuge, hijos,
## parientes y cortesanos; cada dict lleva `role` (`ruler|spouse|child|relative|courtier`).
func get_characters(fid: String, include_ruler: bool = true, exclude_dead: bool = true) -> Array:
	_ensure_loaded()
	var out: Array = []
	var fac: Dictionary = _faction_dyn(fid)
	if fac.is_empty():
		return out
	if include_ruler:
		var rv: Variant = fac.get("ruler", {})
		if typeof(rv) == TYPE_DICTIONARY and not (rv as Dictionary).is_empty():
			out.append(_with_role(rv, "ruler"))
	var spouse: Dictionary = _spouse_of(fac)
	if not spouse.is_empty() and (not exclude_dead or _alive(spouse)):
		out.append(_with_role(spouse, "spouse"))
	var groups: Array = [["children", "child"], ["relatives", "relative"], ["courtiers", "courtier"]]
	for group in groups:
		var key: String = str(group[0])
		var role: String = str(group[1])
		var arr_value: Variant = fac.get(key, [])
		if typeof(arr_value) != TYPE_ARRAY:
			continue
		for pv in (arr_value as Array):
			if typeof(pv) != TYPE_DICTIONARY:
				continue
			var p: Dictionary = pv
			if exclude_dead and not _alive(p):
				continue
			out.append(_with_role(p, role))
	return out


func _with_role(person: Dictionary, role: String) -> Dictionary:
	var out: Dictionary = person.duplicate(true)
	out["role"] = role
	return out


## Busca un personaje por id (incluye fallecidos para crónica/eventos);
## devuelve una copia con `role`, o {} si no existe.
func get_character(fid: String, char_id: String) -> Dictionary:
	_ensure_loaded()
	if char_id == "":
		return {}
	var fac: Dictionary = _faction_dyn(fid)
	if fac.is_empty():
		return {}
	var rv: Variant = fac.get("ruler", {})
	if typeof(rv) == TYPE_DICTIONARY and str((rv as Dictionary).get("id", "")) == char_id:
		return _with_role(rv, "ruler")
	var spouse: Dictionary = _spouse_of(fac)
	if not spouse.is_empty() and str(spouse.get("id", "")) == char_id:
		return _with_role(spouse, "spouse")
	var groups: Array = [["children", "child"], ["relatives", "relative"], ["courtiers", "courtier"]]
	for group in groups:
		var arr_value: Variant = fac.get(str(group[0]), [])
		if typeof(arr_value) != TYPE_ARRAY:
			continue
		for pv in (arr_value as Array):
			if typeof(pv) != TYPE_DICTIONARY:
				continue
			var p: Dictionary = pv
			if str(p.get("id", "")) == char_id:
				return _with_role(p, str(group[1]))
	return {}


func get_character_name(fid: String, char_id: String) -> String:
	var person: Dictionary = get_character(fid, char_id)
	return str(person.get("name", ""))


## Hijo/a de mayor edad que cumpla `min_age <= edad <= max_age` (max_age < 0
## = sin tope). Empate de edad: id alfabético. Devuelve la referencia interna
## del personaje (no una copia) o {}.
func _oldest_person(list_value: Array, min_age: int, max_age: int) -> Dictionary:
	var best: Dictionary = {}
	for pv in list_value:
		if typeof(pv) != TYPE_DICTIONARY:
			continue
		var p: Dictionary = pv
		var age: int = int(p.get("age", 0))
		if age < min_age:
			continue
		if max_age >= 0 and age > max_age:
			continue
		if best.is_empty():
			best = p
			continue
		var best_age: int = int(best.get("age", 0))
		if age > best_age or (age == best_age and str(p.get("id", "")) < str(best.get("id", ""))):
			best = p
	return best


## Mando esperado de un heredero según educación y edad (si heredara hoy).
func _heir_command(person: Dictionary) -> int:
	var majority: int = get_majority_age()
	var age: int = int(person.get("age", 0))
	var info: Dictionary = get_education_info(_effective_education(person))
	var bonus: int = int(info.get("command_bonus", 0))
	var base: int = int(_cfg("rules.adult_base_command", 50))
	if age >= majority:
		var exp_cap: int = int(_cfg("rules.command_experience_cap", 12))
		return base + bonus + mini(age - majority, exp_cap)
	return maxi(MIN_COMMAND, base + bonus - int(_cfg("rules.regency.command_penalty", 12)))


## Elige heredero según `rules.succession.order` (cónyuge excluido siempre).
## Devuelve la referencia interna al personaje elegido + su rol, o {}.
func _pick_heir(fid: String, fac: Dictionary) -> Dictionary:
	var majority: int = get_majority_age()
	var rule: Dictionary = _succession_rules()
	var order: Array = []
	var raw_order: Variant = rule.get("order", [])
	if typeof(raw_order) == TYPE_ARRAY and not (raw_order as Array).is_empty():
		order = raw_order
	else:
		order = SUCCESSION_DEFAULT_ORDER
	var children: Array = _alive_list(fac, "children")
	var relatives: Array = _alive_list(fac, "relatives")
	var courtiers: Array = _alive_list(fac, "courtiers")
	for slot_var in order:
		var slot: String = str(slot_var)
		var chosen: Dictionary = {}
		var role: String = ""
		match slot:
			"adult_children":
				chosen = _oldest_person(children, majority, -1)
				role = "child"
			"minor_children":
				chosen = _oldest_person(children, 0, majority - 1)
				role = "child"
			"relatives":
				chosen = _oldest_person(relatives, majority, -1)
				role = "relative"
			"courtiers":
				chosen = _oldest_person(courtiers, majority, -1)
				role = "courtier"
			_:
				continue
		if not chosen.is_empty():
			return {"person": chosen, "role": role}
	return {}


## Heredero que tomaría el mando si el gobernante muriera hoy: copia del
## personaje con `role`, `command` esperado (fórmula de herencia) y `regency`
## (true si es menor de `majority_age`). {} si no hay heredero.
func get_heir(fid: String) -> Dictionary:
	_ensure_loaded()
	var fac: Dictionary = _faction_dyn(fid)
	if fac.is_empty():
		return {}
	var picked: Dictionary = _pick_heir(fid, fac)
	if picked.is_empty():
		return {}
	var person: Dictionary = picked["person"]
	var out: Dictionary = person.duplicate(true)
	var majority: int = get_majority_age()
	out["role"] = str(picked["role"])
	out["command"] = _heir_command(person)
	out["regency"] = int(person.get("age", 0)) < majority
	out["portrait"] = ""
	return out


func get_succession_info(fid: String) -> Dictionary:
	_ensure_loaded()
	var fac: Dictionary = _faction_dyn(fid)
	var heir: Dictionary = get_heir(fid)
	var rule: Dictionary = _succession_rules()
	var order: Array = []
	var raw_order: Variant = rule.get("order", [])
	if typeof(raw_order) == TYPE_ARRAY:
		order = (raw_order as Array).duplicate()
	else:
		order = SUCCESSION_DEFAULT_ORDER.duplicate()
	return {
		"heir": heir,
		"order": order,
		"regency": bool(heir.get("regency", false)),
		"spouse_excluded": bool(rule.get("spouse_excluded", true)),
		"current_regency": bool(fac.get("regency", false)),
		"majority_age": get_majority_age(),
	}


## Árbol completo para la pantalla de Familia: gobernante, cónyuge, hijos,
## parientes, cortesanos, heredero esperado, regencia actual, mayoría de edad
## y catálogo de educaciones (id -> info con name/description).
func get_tree_data(fid: String) -> Dictionary:
	_ensure_loaded()
	var fac: Dictionary = _faction_dyn(fid)
	return {
		"faction": fid,
		"ruler": get_ruler(fid),
		"spouse": get_spouse(fid),
		"children": get_children_of(fid),
		"relatives": get_relatives(fid),
		"courtiers": get_courtiers(fid),
		"heir": get_heir(fid),
		"regency": bool(fac.get("regency", false)),
		"majority_age": get_majority_age(),
		"education": _education_catalog(),
	}


func _education_catalog() -> Dictionary:
	var out: Dictionary = {}
	for edu_var in get_education_ids():
		var edu: String = str(edu_var)
		out[edu] = get_education_info(edu)
	return out


func get_majority_age() -> int:
	return int(_cfg("rules.majority_age", 16))


func get_education_ids() -> Array:
	_ensure_loaded()
	var out: Array = []
	var edu_value: Variant = _rules.get("education", {})
	if typeof(edu_value) != TYPE_DICTIONARY:
		return out
	for k in (edu_value as Dictionary).keys():
		out.append(str(k))
	return out


## Nombre visible de una educación: `family.educations.<id>.name` si existe
## en es.json; si no, el id capitalizado (p. ej. "marcial" -> "Marcial").
func get_education_name(edu: String) -> String:
	var key: String = "family.educations.%s.name" % edu
	var value: String = text(key)
	if value != key:
		return value
	return edu.capitalize()


func get_education_info(edu: String) -> Dictionary:
	_ensure_loaded()
	var edu_value: Variant = _rules.get("education", {})
	if typeof(edu_value) != TYPE_DICTIONARY:
		return {}
	if not (edu_value as Dictionary).has(edu):
		return {}
	var ev: Variant = (edu_value as Dictionary)[edu]
	if typeof(ev) != TYPE_DICTIONARY:
		return {}
	var out: Dictionary = (ev as Dictionary).duplicate(true)
	out["id"] = edu
	out["name"] = get_education_name(edu)
	var dkey: String = "family.educations.%s.description" % edu
	var desc: String = text(dkey)
	out["description"] = "" if desc == dkey else desc
	return out


func get_ruler_command(fid: String) -> int:
	return int(get_ruler(fid).get("command", 0))


func get_ruler_name(fid: String) -> String:
	return str(get_ruler(fid).get("name", ""))


## Ruta del retrato TSB del gobernante: `res://content/tsb/art/<portrait>` o "".
func get_ruler_portrait_path(fid: String) -> String:
	var portrait: String = str(get_ruler(fid).get("portrait", ""))
	return (ART_DIR + portrait) if portrait != "" else ""


## Acciones del Consejo → Familia (3): matrimonio (1 PG), educación (1 PG) y
## árbol (0 PG). Etiquetas y descripciones desde `council.family.actions.*`.
func get_council_actions() -> Array:
	_ensure_loaded()
	return [
		_make_action("family_marriage", "marriage", MARRIAGE_PG_COST),
		_make_action("family_educate", "educate", EDUCATE_PG_COST),
		_make_action("family_tree", "tree", 0),
	]


func _make_action(action_id: String, action: String, pg_cost: int) -> Dictionary:
	var label: String = _action_text("council.family.actions.%s.label" % action, "family.actions.%s.label" % action)
	if label == "":
		label = action.capitalize()
	var description: String = _action_text("council.family.actions.%s.description" % action, "family.actions.%s.description" % action)
	return {
		"id": action_id,
		"action": action,
		"label": label,
		"description": description,
		"pg_cost": pg_cost,
	}


func _action_text(primary_key: String, fallback_key: String) -> String:
	var value: String = text(primary_key)
	if value != primary_key:
		return value
	var fallback: String = text(fallback_key)
	if fallback != fallback_key:
		return fallback
	return ""


# ---------------------------------------------------------------------------
# Órdenes del jugador
# ---------------------------------------------------------------------------

## Matrimonio dinástico (1 PG; orden `family_marriage:<target>:<child_id|ruler>`).
## Candidatos: hijos vivos no casados con edad >= marriage_min_age (el mayor
## primero); si no hay, el gobernante sin cónyuge (viudo/soltero). La
## aceptación la decide `Diplomacy.evaluate_marriage`; si es aceptada,
## `Diplomacy.apply_marriage` aplica relación +25, marriages y apoyo +4, y
## Family marca `married=true` al hijo/a (o crea `spouse` si es el gobernante)
## y registra el evento "marriage". Sin Diplomacia (o rechazo) no se gasta PG.
func marry(fid: String, target_fid: String, child_id: String = "") -> Dictionary:
	_ensure_loaded()
	var denied: String = _player_only(fid)
	if denied != "":
		return {"ok": false, "reason": denied}
	var state: GameState = _state()
	var engine: TurnEngine = _engine()
	if state == null or engine == null:
		return {"ok": false, "reason": "no_game"}
	if target_fid == "" or target_fid == fid or not state.factions.has(target_fid):
		return {"ok": false, "reason": "invalid_target"}
	var fac: Dictionary = _faction_dyn(fid)
	if fac.is_empty():
		return {"ok": false, "reason": "invalid_faction"}
	var min_age: int = int(_cfg("rules.marriage_min_age", 16))
	var children_value: Variant = fac.get("children", [])
	var children: Array = children_value if typeof(children_value) == TYPE_ARRAY else []
	var spouse: Dictionary = _spouse_of(fac)
	# Referencia al gobernante en estado (get_ruler devuelve una copia): el
	# matrimonio del gobernante viudo/soltero debe marcar `married=true` en el
	# estado persistido; solo se muta tras aceptar y emitir la orden.
	var ruler: Dictionary = {}
	var ruler_value: Variant = fac.get("ruler", {})
	if typeof(ruler_value) == TYPE_DICTIONARY and not (ruler_value as Dictionary).is_empty():
		ruler = ruler_value
	var selector: String = ""
	var suitor_name: String = ""
	var suitor_is_ruler: bool = false
	# --- Resolver el candidato -------------------------------------------------
	# Si el candidato que corresponde ya consumió su orden en este trimestre
	# (p. ej. se repite la misma boda), se devuelve `order_used` antes que
	# `no_suitor`: el gating de 1 uso/trimestre queda observable aunque el
	# hijo/a acabe de quedar casado/a con la primera orden.
	if child_id == MARRIAGE_SELECTOR_RULER:
		# El llamante pide explícitamente al gobernante (viudo/soltero).
		if spouse.is_empty() and not bool(ruler.get("married", false)):
			selector = MARRIAGE_SELECTOR_RULER
			suitor_is_ruler = true
			suitor_name = str(ruler.get("name", ""))
		elif engine.is_order_used(ORDER_MARRIAGE_PREFIX + target_fid + ":" + MARRIAGE_SELECTOR_RULER):
			return {"ok": false, "reason": "order_used"}
		else:
			return {"ok": false, "reason": "no_suitor"}
	elif child_id != "":
		var found: Dictionary = {}
		for cv in children:
			if typeof(cv) == TYPE_DICTIONARY and str((cv as Dictionary).get("id", "")) == child_id:
				found = cv
				break
		if found.is_empty() or not _alive(found):
			return {"ok": false, "reason": "invalid_character"}
		if bool(found.get("married", false)) or int(found.get("age", 0)) < min_age:
			if engine.is_order_used(ORDER_MARRIAGE_PREFIX + target_fid + ":" + child_id):
				return {"ok": false, "reason": "order_used"}
			return {"ok": false, "reason": "no_suitor"}
		selector = child_id
		suitor_name = str(found.get("name", ""))
	else:
		# Candidatos: hijos vivos, solteros y con edad >= marriage_min_age (el mayor).
		var eligible: Array = []
		var aged: Array = []
		for cv in _alive_list(fac, "children"):
			var child_ref: Dictionary = cv
			if int(child_ref.get("age", 0)) < min_age:
				continue
			aged.append(child_ref)
			if not bool(child_ref.get("married", false)):
				eligible.append(child_ref)
		var best: Dictionary = _oldest_person(eligible, min_age, -1)
		if not best.is_empty():
			selector = str(best.get("id", ""))
			suitor_name = str(best.get("name", ""))
		else:
			var oldest_aged: Dictionary = _oldest_person(aged, min_age, -1)
			if not oldest_aged.is_empty() and engine.is_order_used(ORDER_MARRIAGE_PREFIX + target_fid + ":" + str(oldest_aged.get("id", ""))):
				return {"ok": false, "reason": "order_used"}
			if spouse.is_empty() and not bool(ruler.get("married", false)):
				selector = MARRIAGE_SELECTOR_RULER
				suitor_is_ruler = true
				suitor_name = str(ruler.get("name", ""))
			else:
				return {"ok": false, "reason": "no_suitor"}
	if selector == "" or suitor_name == "":
		return {"ok": false, "reason": "no_suitor"}
	# --- Gating (orden y PG) ---------------------------------------------------
	var order_id: String = ORDER_MARRIAGE_PREFIX + target_fid + ":" + selector
	if engine.is_order_used(order_id):
		return {"ok": false, "reason": "order_used"}
	if engine.get_pg_remaining() < MARRIAGE_PG_COST:
		return {"ok": false, "reason": "insufficient_pg"}
	# --- Aceptación (Diplomacy) ------------------------------------------------
	var dip: Node = _diplomacy()
	if dip == null or not dip.has_method("evaluate_marriage"):
		return {"ok": false, "reason": "relation_too_low"}
	var eval_value: Variant = dip.call("evaluate_marriage", fid, target_fid, selector)
	var eval_ok: bool = false
	var eval_reason: String = "relation_too_low"
	var eval_extra: Dictionary = {}
	if typeof(eval_value) == TYPE_DICTIONARY:
		var eval: Dictionary = eval_value
		eval_ok = bool(eval.get("ok", false))
		eval_reason = str(eval.get("reason", "relation_too_low"))
		if eval_reason == "":
			eval_reason = "relation_too_low"
		for extra_key in ["score", "threshold"]:
			if eval.has(extra_key):
				eval_extra[extra_key] = eval[extra_key]
	if not eval_ok:
		var rejected: Dictionary = {"ok": false, "reason": eval_reason}
		for extra_key in eval_extra.keys():
			rejected[extra_key] = eval_extra[extra_key]
		return rejected
	# --- Emitir orden y aplicar -------------------------------------------------
	var target_name: String = state.get_faction_name(target_fid)
	var duration: int = int(_cfg("rules.marriage.duration_years", 3))
	var relation_bonus: int = int(_cfg("rules.marriage.relation_bonus", 25))
	var action_label: String = _action_text("council.family.actions.marriage.label", "family.actions.marriage.label")
	if action_label == "":
		action_label = text("council.family.actions.marriage.label")
	var order_label: String = "%s · %s → %s" % [action_label, suitor_name, target_name]
	if not engine.issue_order(order_id, MARRIAGE_PG_COST, order_label):
		return {"ok": false, "reason": "order_used" if engine.is_order_used(order_id) else "insufficient_pg"}
	# Diplomacy aplica relación +25, marriages y apoyo +4 (no lo duplica Family).
	if dip.has_method("apply_marriage"):
		dip.call("apply_marriage", fid, target_fid, selector)
	# Marcar al suitor: hijo/a casado/a o nuevo cónyuge del gobernante.
	if suitor_is_ruler:
		ruler["married"] = true
		if spouse.is_empty():
			fac["spouse"] = _make_new_spouse(fid, target_fid, ruler, state, _dynasty())
	else:
		for cv in children:
			if typeof(cv) == TYPE_DICTIONARY and str((cv as Dictionary).get("id", "")) == selector:
				(cv as Dictionary)["married"] = true
				break
	add_event("marriage", fid, true, {
		"child": suitor_name,
		"target": target_fid,
		"target_name": target_name,
		"years": duration,
		"bonus": relation_bonus,
	})
	return {
		"ok": true,
		"reason": "ok",
		"target": target_fid,
		"target_name": target_name,
		"relation_after": _relation_between(fid, target_fid, dip),
		"years": duration,
		"bonus": relation_bonus,
		"child_id": selector,
		"child": suitor_name,
		"order_id": order_id,
		"pg_cost": MARRIAGE_PG_COST,
	}


## Cónyuge nuevo para un gobernante viudo/soltero: nombre del pool `names`
## del sexo opuesto al gobernante en la casa objetivo; edad 24; vigor 64/70;
## id `<fid>_spouse` (el cónyuge anterior ya no está en estado).
func _make_new_spouse(fid: String, target_fid: String, ruler: Dictionary, state: GameState, dyn: Dictionary) -> Dictionary:
	var gender: String = "female" if str(ruler.get("gender", "male")) == "male" else "male"
	var names: Dictionary = _faction_names(target_fid)
	var pool_value: Variant = names.get(gender, [])
	var pool: Array = pool_value if typeof(pool_value) == TYPE_ARRAY else []
	var spouse_name: String = text("family.default_spouse_name")
	if not pool.is_empty():
		spouse_name = str(pool[int(dyn.get("counter", 0)) % pool.size()])
	dyn["counter"] = int(dyn.get("counter", 0)) + 1
	return {
		"id": fid + "_spouse",
		"name": spouse_name,
		"age": NEW_SPOUSE_AGE,
		"gender": gender,
		"vigor": NEW_SPOUSE_VIGOR,
		"vigor_max": NEW_SPOUSE_VIGOR_MAX,
		"portrait": "",
		"command": NEW_SPOUSE_COMMAND,
	}


func _relation_between(a: String, b: String, dip: Node) -> int:
	if dip != null and dip.has_method("get_relation"):
		return int(dip.call("get_relation", a, b))
	var state: GameState = _state()
	if state == null:
		return 0
	var dip_value: Variant = state.get("diplomacy")
	if typeof(dip_value) != TYPE_DICTIONARY:
		return 0
	var rel_value: Variant = (dip_value as Dictionary).get("relations", {})
	if typeof(rel_value) != TYPE_DICTIONARY:
		return 0
	var key: String = (a + "|" + b) if a < b else (b + "|" + a)
	return int((rel_value as Dictionary).get(key, 0))


## Educación de un hijo menor (1 PG; orden `family_educate:<child_id>`).
## Rechazos: `no_children` (no hay hijos vivos), `invalid_character` (no es
## hijo vivo o ya es mayor de edad), `invalid_argument` (educación fuera de
## `education_ids`), `order_used`, `insufficient_pg`. Sin gasto si rechaza.
func educate(fid: String, child_id: String, education: String) -> Dictionary:
	_ensure_loaded()
	var denied: String = _player_only(fid)
	if denied != "":
		return {"ok": false, "reason": denied}
	var state: GameState = _state()
	var engine: TurnEngine = _engine()
	if state == null or engine == null:
		return {"ok": false, "reason": "no_game"}
	var fac: Dictionary = _faction_dyn(fid)
	if fac.is_empty():
		return {"ok": false, "reason": "invalid_faction"}
	var majority: int = get_majority_age()
	var alive_children: Array = _alive_list(fac, "children")
	if alive_children.is_empty():
		return {"ok": false, "reason": "no_children"}
	var child: Dictionary = {}
	for cv in alive_children:
		if str((cv as Dictionary).get("id", "")) == child_id:
			child = cv
			break
	if child_id == "" or child.is_empty():
		return {"ok": false, "reason": "invalid_character"}
	if int(child.get("age", 0)) >= majority:
		return {"ok": false, "reason": "invalid_character"}
	if not get_education_ids().has(education):
		return {"ok": false, "reason": "invalid_argument"}
	var order_id: String = ORDER_EDUCATE_PREFIX + child_id
	if engine.is_order_used(order_id):
		return {"ok": false, "reason": "order_used"}
	if engine.get_pg_remaining() < EDUCATE_PG_COST:
		return {"ok": false, "reason": "insufficient_pg"}
	var edu_name: String = get_education_name(education)
	var action_label: String = _action_text("council.family.actions.educate.label", "family.actions.educate.label")
	if action_label == "":
		action_label = text("council.family.actions.educate.label")
	var child_name: String = str(child.get("name", child_id))
	var order_label: String = "%s · %s (%s)" % [action_label, child_name, edu_name]
	if not engine.issue_order(order_id, EDUCATE_PG_COST, order_label):
		return {"ok": false, "reason": "order_used" if engine.is_order_used(order_id) else "insufficient_pg"}
	child["education"] = education
	add_event("education", fid, true, {
		"child": child_name,
		"education": education,
		"education_name": edu_name,
	})
	return {
		"ok": true,
		"reason": "ok",
		"child_id": child_id,
		"child": child_name,
		"education": education,
		"education_name": edu_name,
		"order_id": order_id,
		"pg_cost": EDUCATE_PG_COST,
	}


# ---------------------------------------------------------------------------
# Eventos y boletín
# ---------------------------------------------------------------------------

## Añade un evento a `dynasty.quarter_events` con `player` = is_player.
## `vars` se enriquece con `faction` y `faction_name` si no venían.
func add_event(kind: String, faction: String, is_player: bool, vars: Dictionary = {}) -> void:
	_ensure_loaded()
	var state: GameState = _state()
	if state == null:
		return
	var dyn_value: Variant = state.get("dynasty")
	if typeof(dyn_value) != TYPE_DICTIONARY:
		return
	var dyn: Dictionary = dyn_value
	if typeof(dyn.get("factions")) != TYPE_DICTIONARY:
		return
	if typeof(dyn.get("quarter_events")) != TYPE_ARRAY:
		dyn["quarter_events"] = []
	var ev_vars: Dictionary = vars.duplicate(true)
	if not ev_vars.has("faction"):
		ev_vars["faction"] = faction
	if not ev_vars.has("faction_name"):
		ev_vars["faction_name"] = state.get_faction_name(faction)
	(dyn["quarter_events"] as Array).append({
		"kind": kind,
		"faction": faction,
		"player": is_player,
		"vars": ev_vars,
	})


func _player_events(dyn: Dictionary) -> Array:
	var out: Array = []
	var raw_value: Variant = dyn.get("quarter_events", [])
	if typeof(raw_value) != TYPE_ARRAY:
		return out
	for ev_var in (raw_value as Array):
		if typeof(ev_var) == TYPE_DICTIONARY and bool((ev_var as Dictionary).get("player", false)):
			out.append((ev_var as Dictionary).duplicate(true))
	return out


## Líneas del boletín del trimestre: solo eventos con `player == true`.
## `actions`: eventos de educación; `events`: resto de kinds (matrimonio,
## nacimiento, muerte, mayoría, peste, muerte del gobernante, sucesión, fin
## de regencia, sin heredero); `annual`: una línea `family.annual.<kind>` por
## evento (se vuelca en la crónica anual). Si falta una clave en es.json,
## `text()` devuelve la clave.
func build_bulletin_lines() -> Dictionary:
	_ensure_loaded()
	var out: Dictionary = {"actions": [], "events": [], "annual": []}
	var dyn: Dictionary = _dynasty()
	if dyn.is_empty():
		return out
	var raw_value: Variant = dyn.get("quarter_events", [])
	if typeof(raw_value) != TYPE_ARRAY:
		return out
	var state: GameState = _state()
	for ev_var in (raw_value as Array):
		if typeof(ev_var) != TYPE_DICTIONARY:
			continue
		var ev: Dictionary = ev_var
		if not bool(ev.get("player", false)):
			continue
		var kind: String = str(ev.get("kind", ""))
		var vars: Dictionary = {}
		var vars_value: Variant = ev.get("vars", {})
		if typeof(vars_value) == TYPE_DICTIONARY:
			vars = (vars_value as Dictionary).duplicate(true)
		var faction: String = str(ev.get("faction", ""))
		if not vars.has("faction"):
			vars["faction"] = faction
		if not vars.has("faction_name"):
			vars["faction_name"] = state.get_faction_name(faction) if state != null else faction
		var line: String = text("family.lines." + kind, vars)
		var annual: String = text("family.annual." + kind, vars)
		if kind == "education":
			out["actions"].append(line)
		else:
			out["events"].append(line)
		out["annual"].append(annual)
	return out


## Limpieza al inicio de cada trimestre: el lead llama `family.on_turn_begin()`
## desde `TurnEngine.begin_turn()`; los eventos del trimestre ya se volcaron al
## boletín/crónica en `end_turn` antes del `begin_turn` siguiente.
func on_turn_begin() -> void:
	var state: GameState = _state()
	if state == null:
		return
	var dyn_value: Variant = state.get("dynasty")
	if typeof(dyn_value) != TYPE_DICTIONARY:
		return
	var dyn: Dictionary = dyn_value
	if dyn.has("quarter_events"):
		dyn["quarter_events"] = []


# ---------------------------------------------------------------------------
# Resolución anual (Q4)
# ---------------------------------------------------------------------------

## Resolución del trimestre. Solo campaña (si no, {}). Los eventos anuales
## (envejecimiento, vigor, peste, muertes, nacimientos, mayoría, sucesión,
## educación IA) se resuelven únicamente cuando `state.quarter == 4`; en
## Q1–Q3 no se consume RNG ni se tocan personajes.
## Devuelve `{events: [solo eventos del jugador], births, deaths,
## inheritances: [{faction, old, new, command, regency}], ai: {educated, inheritances}}`.
func resolve_quarter() -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	var engine: TurnEngine = _engine()
	if state == null or engine == null or not state.has_game or not state.is_campaign:
		return {}
	var dyn: Dictionary = _dynasty()
	if dyn.is_empty():
		return {}
	var result: Dictionary = {
		"events": [],
		"births": 0,
		"deaths": 0,
		"inheritances": [],
		"ai": {"educated": 0, "inheritances": 0},
	}
	if int(state.quarter) != 4:
		result["events"] = _player_events(dyn)
		return result
	var player: String = state.player_faction
	var facs_value: Variant = dyn.get("factions", {})
	if typeof(facs_value) != TYPE_DICTIONARY:
		return result
	var fids: Array = (facs_value as Dictionary).keys()
	fids.sort()
	var births: int = 0
	var deaths: int = 0
	var inheritances: Array = []
	var ai_educated: int = 0
	var ai_inheritances: int = 0
	for fid_var in fids:
		var fid: String = str(fid_var)
		var fv: Variant = (facs_value as Dictionary)[fid_var]
		if typeof(fv) != TYPE_DICTIONARY:
			continue
		var fac: Dictionary = fv
		var rv: Variant = fac.get("ruler", {})
		if typeof(rv) != TYPE_DICTIONARY or (rv as Dictionary).is_empty():
			continue
		var stats: Dictionary = _resolve_faction_year(fid, fac, dyn, state, engine, fid == player)
		births += int(stats.get("births", 0))
		deaths += int(stats.get("deaths", 0))
		ai_educated += int(stats.get("ai_educated", 0))
		if bool(stats.get("ai_inheritance", false)):
			ai_inheritances += 1
		var inh_value: Variant = stats.get("inheritances", [])
		if typeof(inh_value) == TYPE_ARRAY:
			for inh in (inh_value as Array):
				inheritances.append(inh)
	result["births"] = births
	result["deaths"] = deaths
	result["inheritances"] = inheritances
	result["ai"] = {"educated": ai_educated, "inheritances": ai_inheritances}
	result["events"] = _player_events(dyn)
	return result


## Resuelve el cierre de año de una facción (pasos 1..8 del plan §3.1).
## `stats` devuelve {births, deaths, inheritances, ai_educated, ai_inheritance}.
func _resolve_faction_year(fid: String, fac: Dictionary, dyn: Dictionary, state: GameState, engine: TurnEngine, is_player: bool) -> Dictionary:
	var stats: Dictionary = {"births": 0, "deaths": 0, "inheritances": [], "ai_educated": 0, "ai_inheritance": false}
	var majority: int = get_majority_age()
	var base_command: int = int(_cfg("rules.adult_base_command", 50))
	var ruler: Dictionary = fac.get("ruler", {})
	var spouse: Dictionary = _spouse_of(fac)
	# (1) Envejecer +1 a todos los personajes vivos.
	ruler["age"] = int(ruler.get("age", 0)) + 1
	if not spouse.is_empty():
		spouse["age"] = int(spouse.get("age", 0)) + 1
	for key in ["children", "relatives", "courtiers"]:
		for p in _alive_list(fac, str(key)):
			p["age"] = int(p.get("age", 0)) + 1
	# (2) Pérdida de vigor por edad; vigor <= 0 => muerte por enfermedad.
	var ill: Dictionary = {}
	if _apply_age_vigor(ruler):
		ill[_pkey("ruler", ruler)] = true
	if not spouse.is_empty() and _apply_age_vigor(spouse):
		ill[_pkey("spouse", spouse)] = true
	for key in ["children", "relatives", "courtiers"]:
		for p in _alive_list(fac, str(key)):
			if _apply_age_vigor(p):
				ill[_pkey(str(key), p)] = true
	# (3) Peste: una tirada anual por facción con gobernante vivo.
	var plague_this_year: bool = false
	var plague_chance: float = float(_cfg("rules.plague.annual_chance", 0.05))
	var plague_add: float = float(_cfg("rules.plague.mortality_add", 0.08))
	var ruler_ill_key: String = _pkey("ruler", ruler)
	if not ill.has(ruler_ill_key):
		if engine.rng_float() < plague_chance:
			plague_this_year = true
			add_event("plague", fid, is_player, {"mortality_add": plague_add, "annual_chance": plague_chance})
	# (4) Muertes: gobernante, cónyuge, hijos, parientes y cortesanos vivos.
	var ruler_died: bool = false
	var ruler_cause: String = ""
	var deaths_here: int = 0
	if _roll_death(engine, ruler, ruler_ill_key, ill, plague_this_year):
		ruler_died = true
		ruler_cause = _cause_of(ill.has(ruler_ill_key), plague_this_year)
	var spouse_dead: bool = false
	if not spouse.is_empty():
		var spouse_key: String = _pkey("spouse", spouse)
		if _roll_death(engine, spouse, spouse_key, ill, plague_this_year):
			spouse_dead = true
			deaths_here += 1
			add_event("death", fid, is_player, {
				"name": str(spouse.get("name", "")),
				"role": "spouse",
				"age": int(spouse.get("age", 0)),
				"cause": _cause_of(ill.has(spouse_key), plague_this_year),
			})
	var role_by_key: Dictionary = {"children": "child", "relatives": "relative", "courtiers": "courtier"}
	for key in ["children", "relatives", "courtiers"]:
		var role_name: String = str(role_by_key.get(str(key), str(key)))
		for p in _alive_list(fac, str(key)):
			var person_key: String = _pkey(str(key), p)
			if _roll_death(engine, p, person_key, ill, plague_this_year):
				p["alive"] = false
				deaths_here += 1
				add_event("death", fid, is_player, {
					"name": str(p.get("name", "")),
					"role": role_name,
					"age": int(p.get("age", 0)),
					"cause": _cause_of(ill.has(person_key), plague_this_year),
				})
	if spouse_dead:
		fac["spouse"] = {}
		ruler["married"] = false
		spouse = {}
	# (5) Nacimientos (solo con gobernante y cónyuge vivos; tras las muertes).
	if not ruler_died and not spouse.is_empty():
		var living_children: Array = _alive_list(fac, "children")
		if living_children.size() < int(_cfg("rules.max_children", 6)):
			var spouse_age: int = int(spouse.get("age", 0))
			if spouse_age >= int(_cfg("rules.birth_spouse_min_age", 18)) and spouse_age <= int(_cfg("rules.birth_spouse_max_age", 45)):
				var fertility: float = float(fac.get("fertility", float(_cfg("rules.birth_base_chance", 0.16))))
				if engine.rng_float() < fertility:
					if _birth_child(fid, fac, dyn, is_player):
						stats["births"] = int(stats.get("births", 0)) + 1
	# (6) Mayoría de edad de hijos y fin de regencia del gobernante.
	for c in _alive_list(fac, "children"):
		if int(c.get("age", 0)) >= majority and not bool(c.get("educated", false)):
			var edu_key: String = _effective_education(c)
			var info: Dictionary = get_education_info(edu_key)
			c["education"] = edu_key
			c["command"] = base_command + int(info.get("command_bonus", 0))
			c["vigor_max"] = int(c.get("vigor_max", 70)) + int(info.get("vigor_bonus", 0))
			c["vigor"] = mini(int(c.get("vigor_max", 70)), int(c.get("vigor", 0)) + int(info.get("vigor_bonus", 0)))
			c["educated"] = true
			_add_prestige(state, fid, int(info.get("prestige_on_majority", 0)))
			add_event("majority", fid, is_player, {
				"child": str(c.get("name", "")),
				"education": edu_key,
				"education_name": get_education_name(edu_key),
				"command": int(c.get("command", 0)),
				"age": int(c.get("age", 0)),
			})
	if not ruler_died and bool(fac.get("regency", false)) and int(ruler.get("age", 0)) >= majority:
		var redu_key: String = _effective_education(ruler)
		var rinfo: Dictionary = get_education_info(redu_key)
		ruler["education"] = redu_key
		ruler["command"] = base_command + int(rinfo.get("command_bonus", 0))
		fac["regency"] = false
		_add_prestige(state, fid, int(rinfo.get("prestige_on_majority", 0)))
		add_event("regency_end", fid, is_player, {
			"name": str(ruler.get("name", "")),
			"ruler": str(ruler.get("name", "")),
			"education": redu_key,
			"education_name": get_education_name(redu_key),
			"command": int(ruler.get("command", 0)),
			"age": int(ruler.get("age", 0)),
		})
	# (7) Sucesión si el gobernante murió (o su vigor quedó a 0).
	if ruler_died:
		var old_name: String = str(ruler.get("name", ""))
		var old_age: int = int(ruler.get("age", 0))
		var heir: Dictionary = get_heir(fid)
		if heir.is_empty():
			# Sin heredero: el gobernante no muere (revive con vigor 1).
			ruler["vigor"] = 1
			add_event("no_heir", fid, is_player, {
				"ruler": old_name,
				"name": old_name,
				"age": old_age,
			})
		else:
			add_event("ruler_death", fid, is_player, {
				"old_name": old_name,
				"name": old_name,
				"age": old_age,
				"cause": ruler_cause,
			})
			var heir_id: String = str(heir.get("id", ""))
			var heir_role: String = str(heir.get("role", "child"))
			var list_key: String = "children"
			if heir_role == "relative":
				list_key = "relatives"
			elif heir_role == "courtier":
				list_key = "courtiers"
			_take_from_list(fac, list_key, heir_id)
			var heir_edu: String = _effective_education(heir)
			var heir_info: Dictionary = get_education_info(heir_edu)
			var heir_age: int = int(heir.get("age", 0))
			var heir_regency: bool = bool(heir.get("regency", false))
			var heir_command: int = int(heir.get("command", 0))
			var new_ruler: Dictionary = {
				"id": heir_id,
				"name": str(heir.get("name", "")),
				"age": heir_age,
				"gender": str(heir.get("gender", "male")),
				"command": heir_command,
				"vigor": int(heir.get("vigor", 70)),
				"vigor_max": int(heir.get("vigor_max", 70)),
				"portrait": "",
				"education": heir_edu,
				"married": bool(heir.get("married", false)),
			}
			fac["ruler"] = new_ruler
			fac["ruler_id"] = heir_id
			fac["regency"] = heir_regency
			# El cónyuge del gobernante fallecido no es el cónyuge del heredero.
			fac["spouse"] = {}
			if heir_regency:
				_add_prestige(state, fid, -int(_cfg("rules.regency.prestige_penalty", 5)))
			else:
				_add_prestige(state, fid, int(heir_info.get("prestige_on_inherit", 0)))
			_clear_diplomacy_assignments(state, heir_id)
			var inheritance: Dictionary = {
				"faction": fid,
				"old": old_name,
				"new": str(new_ruler.get("name", "")),
				"command": heir_command,
				"regency": heir_regency,
			}
			stats["inheritances"] = [inheritance]
			if not is_player:
				stats["ai_inheritance"] = true
			add_event("succession", fid, is_player, {
				"new_name": str(new_ruler.get("name", "")),
				"command": heir_command,
				"regency": heir_regency,
				"regency_note": text("family.regency_note", {"age": majority}) if heir_regency else "",
				"old_name": old_name,
				"age": heir_age,
			})
	# (8) IA: educación de hijos menores según postura (sobrescribe la actual).
	if not is_player:
		var target_edu: String = _ai_education_for_posture(state, fid)
		if not get_education_ids().has(target_edu):
			target_edu = str(_cfg("rules.education_default", "cortesana"))
		for c in _alive_list(fac, "children"):
			if int(c.get("age", 0)) < majority and str(c.get("education", "")) != target_edu:
				c["education"] = target_edu
				stats["ai_educated"] = int(stats.get("ai_educated", 0)) + 1
				add_event("education", fid, false, {
					"child": str(c.get("name", "")),
					"education": target_edu,
					"education_name": get_education_name(target_edu),
				})
	# Recuento de muertes: no gobernante + gobernante solo si hubo sucesión.
	stats["deaths"] = int(stats.get("deaths", 0)) + deaths_here
	if ruler_died and not (stats.get("inheritances", []) as Array).is_empty():
		stats["deaths"] = int(stats.get("deaths", 0)) + 1
	return stats


func _pkey(key: String, person: Dictionary) -> String:
	return key + "|" + str(person.get("id", ""))


func _mortality_rate(age: int) -> float:
	var bands_value: Variant = _cfg("rules.mortality", [])
	if typeof(bands_value) != TYPE_ARRAY:
		return 0.0
	var last_rate: float = 0.0
	for band_var in (bands_value as Array):
		if typeof(band_var) != TYPE_DICTIONARY:
			continue
		var band: Dictionary = band_var
		last_rate = float(band.get("rate", 0.0))
		if age >= int(band.get("min_age", 0)) and age <= int(band.get("max_age", 999)):
			return last_rate
	return last_rate


## Pérdida anual de vigor por edad (tramos: >=70 usa old_age_loss; >=55, annual_loss).
## Devuelve true si el vigor queda a 0 (muerte por enfermedad).
func _apply_age_vigor(person: Dictionary) -> bool:
	var age: int = int(person.get("age", 0))
	var loss: int = 0
	if age >= int(_cfg("rules.vigor.old_age_from_age", 70)):
		loss = int(_cfg("rules.vigor.old_age_loss", 4))
	elif age >= int(_cfg("rules.vigor.annual_loss_from_age", 55)):
		loss = int(_cfg("rules.vigor.annual_loss", 2))
	if loss > 0:
		person["vigor"] = maxi(0, int(person.get("vigor", 0)) - loss)
	return int(person.get("vigor", 0)) <= 0


## Tirada de muerte: si venía de vigor 0 muere por enfermedad sin tirada;
## si no, rate = mortalidad(edad) + add de peste; rate >= 1 muere sin tirada;
## si no, rng_float() < rate (única fuente de azar: RNG persistido del motor).
func _roll_death(engine: TurnEngine, person: Dictionary, person_key: String, ill: Dictionary, plague_this_year: bool) -> bool:
	if ill.has(person_key):
		return true
	var rate: float = _mortality_rate(int(person.get("age", 0)))
	if plague_this_year:
		rate += float(_cfg("rules.plague.mortality_add", 0.08))
	if rate >= 1.0:
		return true
	if rate <= 0.0:
		return false
	return engine.rng_float() < rate


func _cause_of(illness: bool, plague_this_year: bool) -> String:
	if illness:
		return "illness"
	if plague_this_year:
		return "plague"
	return "age"


func _birth_child(fid: String, fac: Dictionary, dyn: Dictionary, is_player: bool) -> bool:
	var children_value: Variant = fac.get("children", [])
	var children: Array = []
	if typeof(children_value) == TYPE_ARRAY:
		children = children_value
	else:
		fac["children"] = children
	var index: int = children.size()
	var gender: String = "male" if (index % 2) == 0 else "female"
	var names: Dictionary = _faction_names(fid)
	var pool_value: Variant = names.get(gender, [])
	var pool: Array = pool_value if typeof(pool_value) == TYPE_ARRAY else []
	var same_gender: int = 0
	for cv in children:
		if typeof(cv) == TYPE_DICTIONARY and str((cv as Dictionary).get("gender", "")) == gender:
			same_gender += 1
	var child_name: String = text("family.default_child_name.%s" % gender)
	if not pool.is_empty():
		child_name = str(pool[same_gender % pool.size()])
	var child: Dictionary = {
		"id": _next_child_id(fid, children),
		"name": child_name,
		"age": 0,
		"gender": gender,
		"education": str(_cfg("rules.education_default", "cortesana")),
		"educated": false,
		"married": false,
		"command": 0,
		"vigor": 60,
		"vigor_max": 70,
		"alive": true,
	}
	children.append(child)
	dyn["counter"] = int(dyn.get("counter", 0)) + 1
	add_event("birth", fid, is_player, {"child": child_name, "gender": gender, "age": 0})
	return true


func _next_child_id(fid: String, children: Array) -> String:
	var best: int = 0
	var prefix: String = fid + "_child_"
	for cv in children:
		if typeof(cv) != TYPE_DICTIONARY:
			continue
		var cid: String = str((cv as Dictionary).get("id", ""))
		if cid.begins_with(prefix):
			var suffix: String = cid.substr(prefix.length())
			if suffix.is_valid_int():
				best = maxi(best, int(suffix))
	return "%s_child_%d" % [fid, best + 1]


func _ai_education_for_posture(state: GameState, fid: String) -> String:
	var posture: String = "equilibrada"
	var fv: Variant = state.factions.get(fid, {})
	if typeof(fv) == TYPE_DICTIONARY:
		posture = str((fv as Dictionary).get("military_posture", "equilibrada"))
	return str(AI_POSTURE_EDUCATION.get(posture, _cfg("rules.education_default", "cortesana")))


func _add_prestige(state: GameState, fid: String, delta: int) -> void:
	if delta == 0 or state == null:
		return
	# Igual que MilitarySystem._change_prestige: el prestigio del jugador vive en
	# state.prestige; el de la IA, en factions[fid].prestige.
	if fid == state.player_faction:
		state.prestige = maxi(0, state.prestige + delta)
		return
	var fv: Variant = state.factions.get(fid, {})
	if typeof(fv) != TYPE_DICTIONARY:
		return
	(fv as Dictionary)["prestige"] = int((fv as Dictionary).get("prestige", 0)) + delta


## Quita al heredero (que pasa a gobernante) de las asignaciones de
## diplomacia: gobernador de alguna región o comandante de algún ejército.
func _clear_diplomacy_assignments(state: GameState, char_id: String) -> void:
	if state == null or char_id == "":
		return
	var dip_value: Variant = state.get("diplomacy")
	if typeof(dip_value) != TYPE_DICTIONARY:
		return
	var dip: Dictionary = dip_value
	var govs_value: Variant = dip.get("governors", {})
	if typeof(govs_value) == TYPE_DICTIONARY:
		var govs: Dictionary = govs_value
		var remove_regions: Array = []
		for rid in govs.keys():
			var g: Variant = govs[rid]
			if typeof(g) == TYPE_DICTIONARY and str((g as Dictionary).get("character", "")) == char_id:
				remove_regions.append(rid)
		for rid in remove_regions:
			govs.erase(rid)
	var cmds_value: Variant = dip.get("commanders", {})
	if typeof(cmds_value) == TYPE_DICTIONARY:
		var cmds: Dictionary = cmds_value
		var remove_armies: Array = []
		for aid in cmds.keys():
			if str(cmds[aid]) == char_id:
				remove_armies.append(aid)
		for aid in remove_armies:
			cmds.erase(aid)


func _take_from_list(fac: Dictionary, key: String, char_id: String) -> Dictionary:
	var arr_value: Variant = fac.get(key, [])
	if typeof(arr_value) != TYPE_ARRAY:
		return {}
	var arr: Array = arr_value
	for i in range(arr.size()):
		if typeof(arr[i]) == TYPE_DICTIONARY and str((arr[i] as Dictionary).get("id", "")) == char_id:
			var out: Dictionary = arr[i]
			arr.remove_at(i)
			return out
	return {}
