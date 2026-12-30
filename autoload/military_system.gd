class_name MilitarySystem
extends Node
## R3 — Sistema militar y batallas (autoload `Military`).
##
## Órdenes del jugador con gating/PG de R1 (`TurnEngine`), IA militar
## determinista sin RNG, batallas N1 campo abierto, N2 asedio y N3 táctica
## por turnos en malla 4x3 (12 tiles). El estado persistente vive en
## `GameState.military` (SAVE_VERSION = 3).

const UNITS_PATH := "res://content/tsb/data/units.json"
const MILITARY_PATH := "res://content/tsb/data/military.json"
const TEXT_PATH := "res://content/tsb/text/es.json"
const START_YEAR := 1337
## R5 (D-097): qué ocurre con los vasallos de una facción eliminada por
## conquista total. "liberar" (por defecto) los independiza; "transferir" los
## pasa al conquistador. Conmutable aquí o, sin tocar código, en
## military.json → "conquest": {"conquered_vassals": "transferir"}.
const CONQUERED_VASSALS := "liberar"
# Valores válidos del conmutador D-097.
const CONQUERED_VASSALS_MODES := ["liberar", "transferir"]

var _loaded: bool = false
var _units: Dictionary = {}
var _unit_order: Array[String] = []
var _military: Dictionary = {}
var _text_sections: Dictionary = {}
## R5: cachés efímeras de la IA militar (no se serializan). Se limpian al
## empezar cada resolución trimestral y tras cada conquista.
var _ai_power_cache: Dictionary = {}
var _ai_owned_cache: Dictionary = {}
var _ai_dist_cache: Dictionary = {}
var _ai_allowed_cache: Dictionary = {}
var _ai_conquest_cache: Dictionary = {}
var _ai_cand_cache: Dictionary = {}


## R5: invalida las cachés de la IA (cambio de dueño, conquista, nuevo turno).
func _ai_clear_caches() -> void:
	_ai_power_cache.clear()
	_ai_owned_cache.clear()
	_ai_dist_cache.clear()
	_ai_allowed_cache.clear()
	_ai_conquest_cache.clear()
	_ai_cand_cache.clear()


func _ready() -> void:
	_ensure_loaded()


func _state() -> GameState:
	return get_node_or_null("/root/State") as GameState


func _engine() -> TurnEngine:
	return get_node_or_null("/root/Engine") as TurnEngine


func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(UNITS_PATH)) if FileAccess.file_exists(UNITS_PATH) else null
	if typeof(raw) == TYPE_DICTIONARY:
		var list_value: Variant = (raw as Dictionary).get("units", [])
		if typeof(list_value) == TYPE_ARRAY:
			for item in (list_value as Array):
				if typeof(item) == TYPE_DICTIONARY:
					var u: Dictionary = item
					var uid: String = str(u.get("id", ""))
					if uid != "":
						_units[uid] = u
						_unit_order.append(uid)
	var mraw: Variant = JSON.parse_string(FileAccess.get_file_as_string(MILITARY_PATH)) if FileAccess.file_exists(MILITARY_PATH) else null
	if typeof(mraw) == TYPE_DICTIONARY:
		_military = mraw
	var traw: Variant = JSON.parse_string(FileAccess.get_file_as_string(TEXT_PATH)) if FileAccess.file_exists(TEXT_PATH) else null
	if typeof(traw) == TYPE_DICTIONARY:
		var sections_value: Variant = (traw as Dictionary).get("sections", {})
		if typeof(sections_value) == TYPE_DICTIONARY:
			_text_sections = sections_value


func _cfg(path: String, default_value: Variant = null) -> Variant:
	_ensure_loaded()
	var current: Variant = _military
	for part in path.split("."):
		if typeof(current) != TYPE_DICTIONARY or not (current as Dictionary).has(part):
			return default_value
		current = (current as Dictionary)[part]
	return current


func _cfg_int(path: String, default_value: int) -> int:
	return int(_cfg(path, default_value))


func _cfg_float(path: String, default_value: float) -> float:
	return float(_cfg(path, default_value))


func text(key: String, vars: Dictionary = {}) -> String:
	_ensure_loaded()
	var current: Variant = _text_sections
	for part in key.split("."):
		if typeof(current) != TYPE_DICTIONARY or not (current as Dictionary).has(part):
			return key
		current = (current as Dictionary)[part]
	var value: String = str(current) if current != null else key
	for k in vars.keys():
		value = value.replace("{%s}" % str(k), str(vars[k]))
	return value


func error_text(reason: String) -> String:
	var key: String = "errors." + reason
	var value: String = text(key)
	if value != key:
		return value
	# R7: códigos nuevos con etiqueta interna (no se edita es.json).
	var r7_labels: Dictionary = {
		"recruit_limit": "Límite de reclutamiento alcanzado: 4 batallones por provincia y trimestre. El contador se reinicia al cambiar de trimestre.",
		"already_trained": "Este batallón ya se entrenó en este trimestre.",
		"training_max": "Este batallón ya tiene el entrenamiento al máximo.",
		"ammo_full": "Este batallón ya lleva la munición completa.",
		"not_ranged": "Este batallón no usa flechas ni munición.",
	}
	if r7_labels.has(reason):
		return str(r7_labels[reason])
	return text("errors.invalid_argument")


func _round2(value: float) -> float:
	return roundf(value * 100.0) / 100.0


func _season_label() -> String:
	var engine: TurnEngine = _engine()
	return engine.get_season_label() if engine != null else ""


func _turn_index() -> int:
	var state: GameState = _state()
	if state == null:
		return 0
	return (state.year - START_YEAR) * 4 + (state.quarter - 1)


func _mil() -> Dictionary:
	var state: GameState = _state()
	if state == null:
		return {}
	if typeof(state.military) != TYPE_DICTIONARY:
		state.military = {}
	return state.military


# ---------------------------------------------------------------------------
# Datos y consultas
# ---------------------------------------------------------------------------

func get_unit_ids() -> Array:
	_ensure_loaded()
	return _unit_order.duplicate()


func get_unit(unit_id: String) -> Dictionary:
	_ensure_loaded()
	var value: Variant = _units.get(unit_id, {})
	return (value as Dictionary).duplicate(true) if typeof(value) == TYPE_DICTIONARY else {}


func get_unit_name(unit_id: String) -> String:
	var unit: Dictionary = get_unit(unit_id)
	return str(unit.get("name", unit_id))


func get_unit_category_name(category: String) -> String:
	var value: String = text("units.categories." + category)
	return category if value == "units.categories." + category else value


## R7 §6: sprite aprobado del pack para un tipo de unidad (idle 1, luego
## march 1). Devuelve "" si no hay arte: las pantallas usan fallback sin
## generar arte nuevo.
func get_unit_sprite_path(unit_id: String) -> String:
	if unit_id == "":
		return ""
	var base: String = "res://content/tsb/art/units/%s/" % unit_id
	for suffix in ["_idle_1.png", "_march_1.png"]:
		var path: String = base + unit_id + suffix
		if ResourceLoader.exists(path) or FileAccess.file_exists(path):
			return path
	return ""


func get_unit_texture(unit_id: String) -> Texture2D:
	var path: String = get_unit_sprite_path(unit_id)
	if path == "":
		return null
	var res: Resource = load(path)
	return res as Texture2D


# ---------------------------------------------------------------------------
# R7 §5–§7: batallones de 200, entrenamiento y munición
# ---------------------------------------------------------------------------

## Miembros por batallón (R6: 200). Fuente única: battle.n3.members_per_unit.
func get_members_per_unit() -> int:
	return maxi(1, _cfg_int("battle.n3.members_per_unit", 200))


## Soldados actuales de un batallón a partir de su salud legacy hp/hp_max.
## Un batallón recién creado (hp = hp_max) siempre son 200/200; tras bajas
## baja proporcionalmente (p. ej. hp 67/100 → 134/200). 0 si está destruido.
func get_unit_members(unit_inst: Dictionary) -> int:
	var hp: int = int(unit_inst.get("hp", 0))
	if hp <= 0:
		return 0
	var hp_max: int = maxi(1, int(unit_inst.get("hp_max", 1)))
	var members: int = int(roundf(float(hp) / float(hp_max) * float(get_members_per_unit())))
	return clampi(members, 1, get_members_per_unit())


## Soldados actuales/máximos de un ejército: suma de miembros de sus
## batallones. `max` = nº de batallones × 200 (p. ej. 3 batallones → 600).
## (get_army_men se conserva con la suma legacy de hp para compatibilidad R3.)
func get_army_soldiers(army: Dictionary) -> Dictionary:
	var cur: int = 0
	var max_value: int = 0
	var per: int = get_members_per_unit()
	var units_v: Variant = army.get("units", [])
	if typeof(units_v) == TYPE_ARRAY:
		for uv in (units_v as Array):
			if typeof(uv) == TYPE_DICTIONARY:
				cur += get_unit_members(uv)
				max_value += per
	return {"cur": cur, "max": max_value}


## Conteo real de batallones por tipo de unidad: ejércitos + guarniciones.
## Devuelve {unit_id: {"armies": n, "garrisons": n, "total": n}}.
func get_battalion_counts(faction_id: String = "") -> Dictionary:
	_ensure_loaded()
	var out: Dictionary = {}
	var fid: String = faction_id if faction_id != "" else _state().player_faction
	var add_one: Callable = func(uid: String, field: String) -> void:
		if uid == "":
			return
		if not out.has(uid):
			out[uid] = {"armies": 0, "garrisons": 0, "total": 0}
		out[uid][field] = int(out[uid][field]) + 1
		out[uid]["total"] = int(out[uid]["total"]) + 1
	for av in get_armies(fid):
		var units_v: Variant = (av as Dictionary).get("units", [])
		if typeof(units_v) == TYPE_ARRAY:
			for uv in (units_v as Array):
				if typeof(uv) == TYPE_DICTIONARY:
					add_one.call(str((uv as Dictionary).get("unit_id", "")), "armies")
	for rid_v in get_owned_region_ids(fid):
		for uv in _garrison_read(fid, str(rid_v)):
			if typeof(uv) == TYPE_DICTIONARY:
				add_one.call(str((uv as Dictionary).get("unit_id", "")), "garrisons")
	return out


## Total de batallones de la facción (ejércitos + guarniciones).
func get_battalion_total(faction_id: String = "") -> int:
	var total: int = 0
	var counts: Dictionary = get_battalion_counts(faction_id)
	for uid in counts.keys():
		total += int((counts[uid] as Dictionary).get("total", 0))
	return total


## R7 §6: tope de batallones por provincia y trimestre de juego (4).
func get_recruit_limit() -> int:
	return maxi(1, _cfg_int("recruitment.max_per_region_per_quarter", 4))


func _recruit_key(faction_id: String, region_id: String) -> String:
	return "%s|%s" % [faction_id, region_id]


## Batallones ya reclutados por `faction_id` en `region_id` en el trimestre de
## juego en curso (0 si el contador es de otro trimestre o no existe).
func get_recruit_used(faction_id: String, region_id: String) -> int:
	var rc: Variant = _mil().get("recruit_counts", {})
	if typeof(rc) != TYPE_DICTIONARY:
		return 0
	var key: String = _recruit_key(faction_id, region_id)
	if not (rc as Dictionary).has(key) or typeof((rc as Dictionary)[key]) != TYPE_DICTIONARY:
		return 0
	var row: Dictionary = (rc as Dictionary)[key]
	if int(row.get("turn", -1)) != _turn_index():
		return 0
	return maxi(0, int(row.get("count", 0)))


## Plazas de reclutamiento que quedan en la provincia este trimestre.
func get_recruit_remaining(faction_id: String, region_id: String) -> int:
	return maxi(0, get_recruit_limit() - get_recruit_used(faction_id, region_id))


func _register_recruit(faction_id: String, region_id: String, qty: int) -> void:
	var m: Dictionary = _mil()
	if typeof(m.get("recruit_counts")) != TYPE_DICTIONARY:
		m["recruit_counts"] = {}
	var rc: Dictionary = m["recruit_counts"]
	var key: String = _recruit_key(faction_id, region_id)
	var used: int = get_recruit_used(faction_id, region_id)
	rc[key] = {"turn": _turn_index(), "count": used + qty}


func _unit_def_training(unit_def: Dictionary) -> int:
	return int(unit_def.get("training", 50))


## Entrenamiento efectivo del batallón (0..max_training). -1/ausente = base
## del tipo en units.json (compatibilidad con saves/instancias anteriores).
func _unit_training_value(unit_inst: Dictionary, unit_def: Dictionary = {}) -> int:
	var def: Dictionary = unit_def if not unit_def.is_empty() else get_unit(str(unit_inst.get("unit_id", "")))
	var base: int = _unit_def_training(def)
	var stored: int = int(unit_inst.get("training", -1))
	if stored < 0:
		stored = base
	return clampi(stored, 0, _cfg_int("training.max_training", 100))


## Bonus multiplicativo de poder/daño por entrenamiento sobre la base del tipo:
## clamp((training - base) * power_per_point, 0, max_bonus). En la base = 0.
func _unit_training_bonus(unit_inst: Dictionary, unit_def: Dictionary = {}) -> float:
	var def: Dictionary = unit_def if not unit_def.is_empty() else get_unit(str(unit_inst.get("unit_id", "")))
	var base: float = float(_unit_def_training(def))
	var bonus: float = maxf(0.0, float(_unit_training_value(unit_inst, def)) - base) * _cfg_float("training.power_per_point", 0.004)
	return clampf(bonus, 0.0, _cfg_float("training.max_bonus", 0.20))


func _unit_is_ammo_type(unit_def: Dictionary) -> bool:
	var types: Variant = _cfg("armory.ammo_types", ["ranged", "artillery"])
	return typeof(types) == TYPE_ARRAY and (types as Array).has(str(unit_def.get("type", "")))


func _unit_ammo_max(unit_def: Dictionary) -> int:
	if not _unit_is_ammo_type(unit_def):
		return 0
	return _cfg_int("armory.max_ammo", 100)


## Munición/flechas del batallón. -1/ausente = default_ammo del tipo (40).
## Los batallones no proyectiles no usan munición (0).
func _unit_ammo_value(unit_inst: Dictionary, unit_def: Dictionary = {}) -> int:
	var def: Dictionary = unit_def if not unit_def.is_empty() else get_unit(str(unit_inst.get("unit_id", "")))
	if not _unit_is_ammo_type(def):
		return 0
	var stored: int = int(unit_inst.get("ammo", -1))
	if stored < 0:
		stored = _cfg_int("armory.default_ammo", 40)
	return clampi(stored, 0, _cfg_int("armory.max_ammo", 100))


func get_commander(faction_id: String) -> Dictionary:
	_ensure_loaded()
	var out: Dictionary = {}
	# R4: el comandante de facción es el gobernante actual de la dinastía
	# (cambia al heredar). Fallback a military.json si aún no hay dinastía.
	var state: GameState = _state()
	if state != null:
		var dyn_v: Variant = state.get("dynasty")
		if typeof(dyn_v) == TYPE_DICTIONARY:
			var facs_v: Variant = (dyn_v as Dictionary).get("factions", {})
			if typeof(facs_v) == TYPE_DICTIONARY and (facs_v as Dictionary).has(faction_id):
				var f_v: Variant = (facs_v as Dictionary)[faction_id]
				if typeof(f_v) == TYPE_DICTIONARY:
					var r_v: Variant = (f_v as Dictionary).get("ruler", {})
					if typeof(r_v) == TYPE_DICTIONARY and not (r_v as Dictionary).is_empty() and str((r_v as Dictionary).get("name", "")) != "":
						out = (r_v as Dictionary).duplicate(true)
	if out.is_empty():
		var value: Variant = _cfg("commanders." + faction_id, {})
		if typeof(value) != TYPE_DICTIONARY:
			return {}
		out = (value as Dictionary).duplicate(true)
	var portrait: String = str(out.get("portrait", ""))
	out["portrait_path"] = ("res://content/tsb/art/" + portrait) if portrait != "" else ""
	return out


func get_commander_name(faction_id: String) -> String:
	var c: Dictionary = get_commander(faction_id)
	return str(c.get("name", ""))


func get_commander_command(faction_id: String) -> int:
	var c: Dictionary = get_commander(faction_id)
	return int(c.get("command", 50))


func get_commander_portrait_path(faction_id: String) -> String:
	var c: Dictionary = get_commander(faction_id)
	return str(c.get("portrait_path", ""))


func get_faction_posture(faction_id: String) -> String:
	var state: GameState = _state()
	if state == null:
		return "equilibrada"
	var f: Dictionary = state.get_faction(faction_id)
	return str(f.get("military_posture", "equilibrada"))


func is_campaign() -> bool:
	var state: GameState = _state()
	return state != null and state.has_game and state.is_campaign


func _player_only(faction_id: String) -> String:
	var state: GameState = _state()
	if state == null or not state.has_game:
		return "no_game"
	if not state.is_campaign:
		return "campaign_only"
	if not state.factions.has(faction_id):
		return "invalid_faction"
	if faction_id != state.player_faction:
		return "invalid_faction"
	return ""


func get_council_actions() -> Array:
	_ensure_loaded()
	return [
		{"id": "military_recruit", "action": "recruit", "label": text("council.military.actions.recruit.label"), "description": text("council.military.actions.recruit.description"), "pg_cost": _cfg_int("recruitment.pg_cost", 1)},
		{"id": "military_armies", "action": "armies", "label": text("council.military.actions.armies.label"), "description": text("council.military.actions.armies.description"), "pg_cost": _cfg_int("army.form_pg_cost", 1)},
		{"id": "military_move", "action": "move", "label": text("council.military.actions.move.label"), "description": text("council.military.actions.move.description"), "pg_cost": _cfg_int("move.pg_cost", 1)},
		{"id": "military_attack", "action": "attack", "label": text("council.military.actions.attack.label"), "description": text("council.military.actions.attack.description"), "pg_cost": _cfg_int("attack.pg_cost", 2)},
	]


func get_recruit_cost(unit_id: String) -> Dictionary:
	var unit: Dictionary = get_unit(unit_id)
	if unit.is_empty():
		return {"ok": false, "reason": "invalid_unit"}
	return {
		"ok": true,
		"gold": int(unit.get("cost_gold", 0)),
		"pg": _cfg_int("recruitment.pg_cost", 1),
		"factor": int(unit.get("factor", 0)),
		"months": _cfg_int("maintenance.months", 1),
	}


# ---------------------------------------------------------------------------
# Estado: ejércitos, guarniciones, guerras, ocupaciones
# ---------------------------------------------------------------------------

func _army_ref(army_id: String) -> Dictionary:
	var armies: Variant = _mil().get("armies", [])
	if typeof(armies) != TYPE_ARRAY:
		return {}
	for av in (armies as Array):
		if typeof(av) == TYPE_DICTIONARY and str((av as Dictionary).get("id", "")) == army_id:
			return av
	return {}


func _army_index(army_id: String) -> int:
	var armies: Variant = _mil().get("armies", [])
	if typeof(armies) != TYPE_ARRAY:
		return -1
	var list_value: Array = armies
	for i in range(list_value.size()):
		if typeof(list_value[i]) == TYPE_DICTIONARY and str((list_value[i] as Dictionary).get("id", "")) == army_id:
			return i
	return -1


func _remove_army(army_id: String) -> void:
	var idx: int = _army_index(army_id)
	if idx >= 0:
		(_mil().get("armies", []) as Array).remove_at(idx)
	# R4 (AG-4 M-1): al desaparecer un ejército (disuelto o aniquilado en
	# batalla) su comandante queda libre; no debe seguir ocupando el cargo.
	var state: GameState = _state()
	if state != null:
		var dip_v: Variant = state.get("diplomacy")
		if typeof(dip_v) == TYPE_DICTIONARY:
			var cms_v: Variant = (dip_v as Dictionary).get("commanders", {})
			if typeof(cms_v) == TYPE_DICTIONARY and (cms_v as Dictionary).has(army_id):
				(cms_v as Dictionary).erase(army_id)


func get_armies(faction_id: String = "") -> Array:
	var out: Array = []
	var armies: Variant = _mil().get("armies", [])
	if typeof(armies) != TYPE_ARRAY:
		return out
	for av in (armies as Array):
		if typeof(av) != TYPE_DICTIONARY:
			continue
		var a: Dictionary = av
		if faction_id != "" and str(a.get("faction", "")) != faction_id:
			continue
		out.append(a.duplicate(true))
	return out


func get_army(army_id: String) -> Dictionary:
	var a: Dictionary = _army_ref(army_id)
	return a.duplicate(true) if not a.is_empty() else {}


func get_armies_in_region(region_id: String) -> Array:
	var out: Array = []
	for a in get_armies(""):
		if str((a as Dictionary).get("region", "")) == region_id:
			out.append(a)
	return out


func _faction_army_count(faction_id: String) -> int:
	var total: int = 0
	for a in get_armies(faction_id):
		total += 1
	return total


func _garrison_read(faction_id: String, region_id: String) -> Array:
	var g: Variant = _mil().get("garrisons", {})
	if typeof(g) != TYPE_DICTIONARY or not (g as Dictionary).has(faction_id):
		return []
	var gf: Variant = (g as Dictionary)[faction_id]
	if typeof(gf) != TYPE_DICTIONARY or not (gf as Dictionary).has(region_id):
		return []
	var arr: Variant = (gf as Dictionary)[region_id]
	return arr if typeof(arr) == TYPE_ARRAY else []


func _garrison_ref(faction_id: String, region_id: String) -> Array:
	var m: Dictionary = _mil()
	if typeof(m.get("garrisons", {})) != TYPE_DICTIONARY:
		m["garrisons"] = {}
	var g: Dictionary = m["garrisons"]
	if not g.has(faction_id) or typeof(g[faction_id]) != TYPE_DICTIONARY:
		g[faction_id] = {}
	var gf: Dictionary = g[faction_id]
	if not gf.has(region_id) or typeof(gf[region_id]) != TYPE_ARRAY:
		gf[region_id] = []
	return gf[region_id]


func get_garrison(faction_id: String, region_id: String) -> Array:
	var out: Array = []
	for uv in _garrison_read(faction_id, region_id):
		if typeof(uv) == TYPE_DICTIONARY:
			out.append((uv as Dictionary).duplicate(true))
	return out


func get_garrison_count(faction_id: String, region_id: String) -> int:
	return _garrison_read(faction_id, region_id).size()


func get_owned_region_ids(faction_id: String = "") -> Array:
	var state: GameState = _state()
	if state == null:
		return []
	var fid: String = faction_id if faction_id != "" else state.player_faction
	return state.get_owned_region_ids(fid)


func get_army_men(army: Dictionary) -> Dictionary:
	var cur: int = 0
	var max_value: int = 0
	for uv in (army.get("units", []) as Array):
		if typeof(uv) == TYPE_DICTIONARY:
			cur += int((uv as Dictionary).get("hp", 0))
			max_value += int((uv as Dictionary).get("hp_max", 0))
	return {"cur": cur, "max": max_value}


func _unit_power(unit_inst: Dictionary, region_id: String) -> float:
	var unit: Dictionary = get_unit(str(unit_inst.get("unit_id", "")))
	if unit.is_empty():
		return 0.0
	var hp: float = float(unit_inst.get("hp", 0))
	var hp_max: float = float(unit_inst.get("hp_max", 1))
	if hp <= 0.0 or hp_max <= 0.0:
		return 0.0
	var morale: float = float(unit_inst.get("morale", _cfg_int("morale.min", 10)))
	var morale_factor: float = _cfg_float("power.morale_base", 0.5) + morale * _cfg_float("power.morale_scale", 0.005)
	var fav: float = 1.0
	var state: GameState = _state()
	var terrain: String = str(state.get_region(region_id).get("terrain", "")) if state != null else ""
	var fav_list: Variant = unit.get("favorable_terrain", [])
	if typeof(fav_list) == TYPE_ARRAY and (fav_list as Array).has(terrain):
		fav = 1.0 + _cfg_float("power.favorable_terrain_bonus", 0.10)
	var power: float = float(unit.get("attack", 1)) * (hp / hp_max) * morale_factor * fav
	# R7 §7: entrenamiento (sobre la base del tipo; 1.0 en valores base).
	power *= 1.0 + _unit_training_bonus(unit_inst, unit)
	# R7 §7: arqueros/artillería sin flechas → penalización definida (×0.5).
	if _unit_is_ammo_type(unit) and _unit_ammo_value(unit_inst, unit) <= 0:
		power *= _cfg_float("armory.no_ammo_penalty", 0.5)
	return power


func _commander_factor_from_value(command_value: float) -> float:
	var base: float = float(_cfg_int("power.command_base", 50))
	var per: float = _cfg_float("power.command_factor_per_point", 0.004)
	return clampf(1.0 + (command_value - base) * per, _cfg_float("power.command_factor_min", 0.90), _cfg_float("power.command_factor_max", 1.15))


func _commander_factor(faction_id: String) -> float:
	return _commander_factor_from_value(float(get_commander_command(faction_id)))


## R4: personaje (hijo adulto, pariente, cortesano o cónyuge) por id dentro de
## la dinastía de la facción. Se lee del estado (no requiere el autoload Family).
func _state_dynasty_character(faction_id: String, character_id: String) -> Dictionary:
	if character_id == "":
		return {}
	var state: GameState = _state()
	if state == null:
		return {}
	var dyn_v: Variant = state.get("dynasty")
	if typeof(dyn_v) != TYPE_DICTIONARY:
		return {}
	var facs_v: Variant = (dyn_v as Dictionary).get("factions", {})
	if typeof(facs_v) != TYPE_DICTIONARY:
		return {}
	var f_v: Variant = (facs_v as Dictionary).get(faction_id, {})
	if typeof(f_v) != TYPE_DICTIONARY:
		return {}
	var f: Dictionary = f_v
	for key in ["children", "relatives", "courtiers"]:
		var list_v: Variant = f.get(key, [])
		if typeof(list_v) == TYPE_ARRAY:
			for pv in (list_v as Array):
				if typeof(pv) == TYPE_DICTIONARY and str((pv as Dictionary).get("id", "")) == character_id:
					if bool((pv as Dictionary).get("alive", true)):
						return pv
	var spouse_v: Variant = f.get("spouse", {})
	if typeof(spouse_v) == TYPE_DICTIONARY and not (spouse_v as Dictionary).is_empty() and str((spouse_v as Dictionary).get("id", "")) == character_id:
		return spouse_v
	return {}


func _army_commander_command(faction_id: String, army_id: String) -> int:
	if army_id == "" or army_id == "garrison":
		return 0
	var state: GameState = _state()
	if state == null:
		return 0
	var dip_v: Variant = state.get("diplomacy")
	if typeof(dip_v) != TYPE_DICTIONARY:
		return 0
	var cms_v: Variant = (dip_v as Dictionary).get("commanders", {})
	if typeof(cms_v) != TYPE_DICTIONARY or not (cms_v as Dictionary).has(army_id):
		return 0
	var cid: String = str((cms_v as Dictionary)[army_id])
	var ch: Dictionary = _find_character_dict(faction_id, cid)
	if ch.is_empty():
		return 0
	# R6: las heridas acumuladas reducen el Mando efectivo (−5 % por herida,
	# tope `wounds_max` = 3 → −15 %). Se aplica al poder N1/N2 vía
	# `_commander_factor_for_group` y a la estimación de ataque.
	var base_cmd: int = int(ch.get("command", 0))
	var wounds: int = clampi(int(ch.get("wounds", 0)), 0, _cfg_int("battle.n3.general.wounds_max", 3))
	if wounds <= 0:
		return base_cmd
	return int(roundf(float(base_cmd) * (1.0 - _cfg_float("battle.n3.general.wound_stat_penalty_per_wound", 0.05) * float(wounds))))


func _commander_factor_for_group(faction_id: String, army_id: String) -> float:
	var cmd: int = _army_commander_command(faction_id, army_id)
	if cmd > 0:
		return _commander_factor_from_value(float(cmd))
	return _commander_factor(faction_id)


func _terrain_defense(terrain: String) -> float:
	var table: Variant = _cfg("power.terrain_defense", {})
	if typeof(table) == TYPE_DICTIONARY and (table as Dictionary).has(terrain):
		return float((table as Dictionary)[terrain])
	return 1.0


func _units_power(faction_id: String, units: Array, region_id: String, is_defender: bool, battle_type: String) -> float:
	# R4: el factor de mando se aplica por grupo de ejército (`army_id`). Sin
	# comandante asignado (o guarnición) usa el gobernante de la facción; con
	# comandante asignado usa su Mando. La fórmula y sus constantes no cambian.
	var groups: Dictionary = {}
	for uv in units:
		if typeof(uv) == TYPE_DICTIONARY:
			var u: Dictionary = uv
			var aid: String = str(u.get("army_id", ""))
			groups[aid] = float(groups.get(aid, 0.0)) + _unit_power(u, region_id)
	var total: float = 0.0
	for aid_key in groups.keys():
		total += float(groups[aid_key]) * _commander_factor_for_group(faction_id, str(aid_key))
	if is_defender:
		var state: GameState = _state()
		var terrain: String = str(state.get_region(region_id).get("terrain", "")) if state != null else ""
		total *= _terrain_defense(terrain)
		if battle_type == "N2":
			total *= _cfg_float("battle.n2.wall_defense", 1.35) * _cfg_float("battle.n2.city_defense", 1.20)
	return total


func get_army_power(army: Dictionary, region_id: String, is_defender: bool = false, battle_type: String = "N1") -> float:
	var units_v: Variant = army.get("units", [])
	var units: Array = units_v if typeof(units_v) == TYPE_ARRAY else []
	var aid: String = str(army.get("id", ""))
	var tagged: Array = []
	for uv in units:
		if typeof(uv) == TYPE_DICTIONARY:
			var c: Dictionary = (uv as Dictionary).duplicate(true)
			if not c.has("army_id"):
				c["army_id"] = aid
			tagged.append(c)
	return _round2(_units_power(str(army.get("faction", "")), tagged, region_id, is_defender, battle_type))


func _defender_units_for_region(region_id: String, defender: String) -> Dictionary:
	var out: Array = []
	var army_ids: Array = []
	# R5: se itera el array persistente sin duplicarlo (camino caliente de la IA).
	var armies_v: Variant = _mil().get("armies", [])
	if typeof(armies_v) == TYPE_ARRAY:
		for av in (armies_v as Array):
			if typeof(av) != TYPE_DICTIONARY:
				continue
			var a: Dictionary = av
			if str(a.get("faction", "")) == defender and str(a.get("region", "")) == region_id:
				var units: Variant = a.get("units", [])
				if typeof(units) == TYPE_ARRAY and not (units as Array).is_empty():
					army_ids.append(str(a.get("id", "")))
					for uv in (units as Array):
						if typeof(uv) == TYPE_DICTIONARY:
							out.append(_unit_copy(uv, str(a.get("id", ""))))
	for uv in _garrison_read(defender, region_id):
		if typeof(uv) == TYPE_DICTIONARY:
			out.append(_unit_copy(uv, "garrison"))
	return {"units": out, "army_ids": army_ids}


func get_region_defender_units(region_id: String) -> Array:
	var state: GameState = _state()
	if state == null:
		return []
	var owner: String = str(state.get_region(region_id).get("faction", ""))
	var info: Dictionary = _defender_units_for_region(region_id, owner)
	return (info.get("units", []) as Array).duplicate(true)


# ---------------------------------------------------------------------------
# Guerras
# ---------------------------------------------------------------------------

func _war_index(a: String, b: String) -> int:
	var wars: Variant = _mil().get("wars", [])
	if typeof(wars) != TYPE_ARRAY:
		return -1
	var list_value: Array = wars
	for i in range(list_value.size()):
		if typeof(list_value[i]) != TYPE_DICTIONARY:
			continue
		var w: Dictionary = list_value[i]
		var wa: String = str(w.get("a", ""))
		var wb: String = str(w.get("b", ""))
		if (wa == a and wb == b) or (wa == b and wb == a):
			return i
	return -1


func are_at_war(faction_a: String, faction_b: String) -> bool:
	if faction_a == "" or faction_b == "" or faction_a == faction_b:
		return false
	return _war_index(faction_a, faction_b) >= 0


func get_wars(faction_id: String = "") -> Array:
	var out: Array = []
	var wars: Variant = _mil().get("wars", [])
	if typeof(wars) != TYPE_ARRAY:
		return out
	for wv in (wars as Array):
		if typeof(wv) != TYPE_DICTIONARY:
			continue
		var w: Dictionary = wv
		if faction_id == "" or str(w.get("a", "")) == faction_id or str(w.get("b", "")) == faction_id:
			out.append(w.duplicate(true))
	return out


func get_occupations() -> Dictionary:
	var value: Variant = _mil().get("occupations", {})
	return (value as Dictionary).duplicate(true) if typeof(value) == TYPE_DICTIONARY else {}


func get_region_owner(region_id: String) -> String:
	var state: GameState = _state()
	return str(state.get_region(region_id).get("faction", "")) if state != null else ""


func _declare_war(a: String, b: String) -> Dictionary:
	_ensure_loaded()
	if a == "" or b == "" or a == b:
		return {"ok": false, "reason": "invalid_faction"}
	var state_w: GameState = _state()
	if state_w != null and (not state_w.is_faction_active(a) or not state_w.is_faction_active(b)):
		# R5 (D-097): una facción eliminada no puede declarar ni recibir guerra.
		return {"ok": false, "reason": "invalid_faction"}
	if are_at_war(a, b):
		return {"ok": false, "reason": "already_at_war"}
	var m: Dictionary = _mil()
	if typeof(m.get("wars")) != TYPE_ARRAY:
		m["wars"] = []
	var war: Dictionary = {
		"a": a, "b": b,
		"since_turn": _turn_index(),
		"since_year": _state().year,
		"since_quarter": _state().quarter,
	}
	(m["wars"] as Array).append(war)
	if typeof(m.get("quarter_wars")) != TYPE_ARRAY:
		m["quarter_wars"] = []
	(m["quarter_wars"] as Array).append(war.duplicate(true))
	# R4: ganchos diplomáticos (vasallos que acompañan al señor, apoyo por guerra).
	var dip_hook: Node = get_node_or_null("/root/Diplomacy")
	if dip_hook != null and dip_hook.has_method("on_war_declared"):
		dip_hook.call("on_war_declared", a, b)
	var cost_gold: int = _cfg_int("war.declare_gold_cost", 0)
	if cost_gold > 0 and a == _state().player_faction:
		_change_treasury(a, -cost_gold)
	var cost_prestige: int = _cfg_int("war.declare_prestige_cost", 0)
	if cost_prestige > 0:
		_change_prestige(a, -cost_prestige)
	return {"ok": true, "reason": "ok", "war": war.duplicate(true)}


# ---------------------------------------------------------------------------
# Tesoro y prestigio (jugador y facciones IA)
# ---------------------------------------------------------------------------

func _faction_treasury(faction_id: String) -> int:
	var state: GameState = _state()
	if state == null:
		return 0
	if faction_id == state.player_faction:
		return state.treasury
	return int(state.get_faction(faction_id).get("treasury", 0))


func _set_faction_treasury(faction_id: String, amount: int) -> void:
	var state: GameState = _state()
	if state == null:
		return
	var value: int = maxi(0, amount)
	if faction_id == state.player_faction:
		state.treasury = value
	var faction: Dictionary = state.get_faction(faction_id)
	if not faction.is_empty():
		faction["treasury"] = value
		state.factions[faction_id] = faction


func _change_treasury(faction_id: String, delta: int) -> void:
	_set_faction_treasury(faction_id, _faction_treasury(faction_id) + delta)


func _change_prestige(faction_id: String, delta: int) -> void:
	var state: GameState = _state()
	if state == null:
		return
	if faction_id == state.player_faction:
		state.prestige = maxi(0, state.prestige + delta)
		return
	var faction: Dictionary = state.get_faction(faction_id)
	if not faction.is_empty():
		faction["prestige"] = maxi(0, int(faction.get("prestige", 0)) + delta)
		state.factions[faction_id] = faction


func _add_ledger_military_gold(amount: int) -> void:
	if amount == 0:
		return
	var state: GameState = _state()
	if state == null or typeof(state.economy) != TYPE_DICTIONARY:
		return
	var ledger: Variant = state.economy.get("quarter_ledger", null)
	if typeof(ledger) == TYPE_DICTIONARY:
		(ledger as Dictionary)["military_gold"] = int((ledger as Dictionary).get("military_gold", 0)) + amount


# ---------------------------------------------------------------------------
# Selección de tipo de batalla, objetivos y estimaciones
# ---------------------------------------------------------------------------

func battle_type_for(target_region_id: String) -> String:
	_ensure_loaded()
	var state: GameState = _state()
	if state == null:
		return "N1"
	var region: Dictionary = state.get_region(target_region_id)
	var terrain: String = str(region.get("terrain", ""))
	if terrain == str(_cfg("battle.selector.siege_terrain", "city")):
		return "N2"
	var owner: String = str(region.get("faction", ""))
	if bool(_cfg("battle.selector.tactical_with_defender_army", true)):
		for av in (get_armies("") as Array):
			var a: Dictionary = av
			if str(a.get("faction", "")) == owner and str(a.get("region", "")) == target_region_id and not (a.get("units", []) as Array).is_empty():
				return "N3"
	return "N1"


func get_attack_targets(faction_id: String) -> Array:
	_ensure_loaded()
	var state: GameState = _state()
	var out: Array = []
	if state == null:
		return out
	var seen: Dictionary = {}
	for av in (get_armies(faction_id) as Array):
		var a: Dictionary = av
		if bool(a.get("moved", false)):
			continue
		if (a.get("units", []) as Array).is_empty():
			continue
		var from_rid: String = str(a.get("region", ""))
		var from_region: Dictionary = state.get_region(from_rid)
		for nb in (from_region.get("adjacent", []) as Array):
			var rid: String = str(nb)
			var region: Dictionary = state.get_region(rid)
			if region.is_empty():
				continue
			var owner: String = str(region.get("faction", ""))
			if owner == "" or owner == faction_id:
				continue
			if not seen.has(rid):
				seen[rid] = {
					"region_id": rid,
					"region_name": state.get_region_name(rid),
					"owner": owner,
					"owner_name": state.get_faction_name(owner),
					"battle_type": battle_type_for(rid),
					"at_war": are_at_war(faction_id, owner),
					"adjacent_from": [],
					"adjacent_from_regions": [],
				}
			var entry: Dictionary = seen[rid]
			if not (entry["adjacent_from"] as Array).has(str(a.get("id", ""))):
				(entry["adjacent_from"] as Array).append(str(a.get("id", "")))
			if not (entry["adjacent_from_regions"] as Array).has(from_rid):
				(entry["adjacent_from_regions"] as Array).append(from_rid)
	for rid in seen.keys():
		out.append(seen[rid])
	out.sort_custom(func(x: Variant, y: Variant) -> bool: return str((x as Dictionary).get("region_name", "")) < str((y as Dictionary).get("region_name", "")))
	return out


func get_attack_estimate(faction_id: String, target_region_id: String, army_ids: Array) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	if state == null:
		return {"ok": false, "reason": "no_game"}
	var target: Dictionary = state.get_region(target_region_id)
	if target.is_empty():
		return {"ok": false, "reason": "invalid_region"}
	var owner: String = str(target.get("faction", ""))
	if owner == faction_id:
		return {"ok": false, "reason": "own_region"}
	if army_ids.is_empty():
		return {"ok": false, "reason": "no_army"}
	var battle_type: String = battle_type_for(target_region_id)
	var atk_units: Array = []
	for aid in army_ids:
		var a: Dictionary = _army_ref(str(aid))
		if a.is_empty() or str(a.get("faction", "")) != faction_id:
			return {"ok": false, "reason": "invalid_army"}
		if not (target.get("adjacent", []) as Array).has(str(a.get("region", ""))):
			return {"ok": false, "reason": "not_adjacent"}
		for uv in (a.get("units", []) as Array):
			if typeof(uv) == TYPE_DICTIONARY:
				atk_units.append(_unit_copy(uv, str(aid)))
	var info: Dictionary = _defender_units_for_region(target_region_id, owner)
	var def_units: Array = info.get("units", [])
	var atk_power: float = _units_power(faction_id, atk_units, target_region_id, false, battle_type)
	var def_power: float = _units_power(owner, def_units, target_region_id, true, battle_type)
	var ratio: float = atk_power / maxf(def_power, 0.01) if def_power > 0.0 else 999.0
	return {
		"ok": true,
		"reason": "ok",
		"target_region_id": target_region_id,
		"region_name": state.get_region_name(target_region_id),
		"owner": owner,
		"owner_name": state.get_faction_name(owner),
		"battle_type": battle_type,
		"battle_name": text("battles.types.%s" % battle_type.to_lower()),
		"at_war": are_at_war(faction_id, owner),
		"attacker_power": _round2(atk_power),
		"defender_power": _round2(def_power),
		"ratio": _round2(ratio),
		"attacker_units": atk_units.size(),
		"defender_units": def_units.size(),
		"defender_army_present": not (info.get("army_ids", []) as Array).is_empty(),
		"defender_units_detail": def_units.duplicate(true),
	}


func get_move_targets(army_id: String) -> Array:
	_ensure_loaded()
	var state: GameState = _state()
	var out: Array = []
	if state == null:
		return out
	var army: Dictionary = _army_ref(army_id)
	if army.is_empty():
		return out
	var fid: String = str(army.get("faction", ""))
	var from_region: Dictionary = state.get_region(str(army.get("region", "")))
	for nb in (from_region.get("adjacent", []) as Array):
		var rid: String = str(nb)
		var region: Dictionary = state.get_region(rid)
		if region.is_empty():
			continue
		var owner: String = str(region.get("faction", ""))
		var relation: String = "own"
		var allowed: bool = true
		if owner != fid:
			relation = "enemy" if are_at_war(fid, owner) else "peace"
			allowed = relation == "enemy"
		out.append({
			"region_id": rid,
			"region_name": state.get_region_name(rid),
			"owner": owner,
			"owner_name": state.get_faction_name(owner),
			"relation": relation,
			"allowed": allowed,
			"gold": _cfg_int("move.gold_per_region", 30),
			"pg": _cfg_int("move.pg_cost", 1),
		})
	out.sort_custom(func(x: Variant, y: Variant) -> bool: return str((x as Dictionary).get("region_name", "")) < str((y as Dictionary).get("region_name", "")))
	return out


func get_move_cost(army_id: String, to_region_id: String) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	if state == null:
		return {"ok": false, "reason": "no_game"}
	var army: Dictionary = _army_ref(army_id)
	if army.is_empty():
		return {"ok": false, "reason": "invalid_army"}
	var fid: String = str(army.get("faction", ""))
	if bool(army.get("moved", false)):
		return {"ok": false, "reason": "army_already_moved"}
	var from_region: Dictionary = state.get_region(str(army.get("region", "")))
	var target: Dictionary = state.get_region(to_region_id)
	if target.is_empty():
		return {"ok": false, "reason": "invalid_region"}
	if not (from_region.get("adjacent", []) as Array).has(to_region_id):
		return {"ok": false, "reason": "not_adjacent"}
	var owner: String = str(target.get("faction", ""))
	if owner != fid and not are_at_war(fid, owner):
		return {"ok": false, "reason": "at_peace_required"}
	return {"ok": true, "reason": "ok", "pg": _cfg_int("move.pg_cost", 1), "gold": _cfg_int("move.gold_per_region", 30), "owner": owner}


# ---------------------------------------------------------------------------
# Órdenes del jugador
# ---------------------------------------------------------------------------

func _new_unit_instance(unit_id: String) -> Dictionary:
	var unit: Dictionary = get_unit(unit_id)
	var health: Dictionary = {}
	if typeof(unit.get("health", {})) == TYPE_DICTIONARY:
		health = unit.get("health", {})
	var hp_max: int = int(health.get("max", 100))
	var out: Dictionary = {
		"unit_id": unit_id,
		"hp": int(health.get("cur", hp_max)),
		"hp_max": hp_max,
		"morale": int(unit.get("morale", 70)),
		# R7 §7: entrenamiento arranca en la base del tipo; munición por defecto
		# para arqueros/artillería (el resto no consume flechas).
		"training": int(unit.get("training", 50)),
		"ammo": 0,
		"ammo_max": 0,
	}
	if _unit_is_ammo_type(unit):
		out["ammo"] = _cfg_int("armory.default_ammo", 40)
		out["ammo_max"] = _cfg_int("armory.max_ammo", 100)
	return out


func recruit(faction_id: String, region_id: String, unit_id: String, qty: int = 1) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	var engine: TurnEngine = _engine()
	var denied: String = _player_only(faction_id)
	if denied != "":
		return {"ok": false, "reason": denied}
	if engine == null:
		return {"ok": false, "reason": "no_game"}
	if has_active_battle():
		return {"ok": false, "reason": "battle_active"}
	var region: Dictionary = state.get_region(region_id)
	if region.is_empty():
		return {"ok": false, "reason": "invalid_region"}
	if str(region.get("faction", "")) != faction_id:
		return {"ok": false, "reason": "foreign_region"}
	var unit: Dictionary = get_unit(unit_id)
	if unit.is_empty():
		return {"ok": false, "reason": "invalid_unit"}
	if qty < 1 or qty > _cfg_int("recruitment.max_per_order", 4):
		return {"ok": false, "reason": "invalid_quantity"}
	# R7 §6: hasta 4 batallones por provincia y trimestre de juego. El 5.º (o
	# cualquier orden que supere el tope) se rechaza con recruit_limit y sin gasto.
	var used: int = get_recruit_used(faction_id, region_id)
	var limit: int = get_recruit_limit()
	if used + qty > limit:
		return {"ok": false, "reason": "recruit_limit", "used": used, "limit": limit, "remaining": maxi(0, limit - used)}
	var garrison: Array = _garrison_ref(faction_id, region_id)
	if garrison.size() + qty > _cfg_int("recruitment.max_garrison_per_region", 6):
		return {"ok": false, "reason": "garrison_full"}
	var cost_gold: int = int(unit.get("cost_gold", 0)) * qty
	var cost_pg: int = _cfg_int("recruitment.pg_cost", 1)
	# R7: una orden por lote (hasta 4 batallones); el sufijo secuencial permite
	# varios lotes en la misma provincia/trimestre hasta agotar las 4 plazas.
	var order_id: String = "%s%s:%d" % [str(_cfg("recruitment.order_prefix", "military_recruit:")), region_id, used + 1]
	if engine.is_order_used(order_id):
		return {"ok": false, "reason": "order_used"}
	if engine.get_pg_remaining() < cost_pg:
		return {"ok": false, "reason": "insufficient_pg"}
	if state.treasury < cost_gold:
		return {"ok": false, "reason": "insufficient_gold", "cost_gold": cost_gold, "treasury": state.treasury}
	var label: String = "%s · %s (%s)" % [text("council.military.actions.recruit.label"), str(region.get("name", region_id)), str(unit.get("name", unit_id))]
	if not engine.issue_order(order_id, cost_pg, label):
		return {"ok": false, "reason": "order_used"}
	state.treasury -= cost_gold
	for i in range(qty):
		garrison.append(_new_unit_instance(unit_id))
	_register_recruit(faction_id, region_id, qty)
	return {
		"ok": true, "reason": "ok", "unit_id": unit_id, "qty": qty, "gold": cost_gold, "pg_cost": cost_pg, "region_id": region_id,
		"used": used + qty, "limit": limit, "remaining": maxi(0, limit - used - qty),
	}


## R7 §5: ejército(s) inicial(es) en la capital de cada facción, sin coste ni PG.
## Idempotente: solo actúa si `initial_armies_seeded` es false (partida nueva).
## El id `army_home_<faccion>` no consume `army_counter`, de modo que las
## órdenes normales siguen produciendo army_1, army_2… (compatibilidad R3–R6).
func seed_initial_armies() -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	var m: Dictionary = _mil()
	if state == null or m.is_empty() or not state.has_game or not state.is_campaign:
		return {"ok": false, "reason": "no_game", "created": []}
	if bool(m.get("initial_armies_seeded", true)):
		return {"ok": true, "reason": "already_seeded", "created": []}
	m["initial_armies_seeded"] = true
	if not bool(_cfg("initial.enabled", true)):
		return {"ok": true, "reason": "disabled", "created": []}
	# R7 §5: ai_only es el modo de calibración/simulación (R5, 400 trimestres).
	# No siembra ejércitos iniciales salvo que initial.ai_only=true, para no
	# alterar las bandas económicas calibradas en R5.
	if state.ai_only and not bool(_cfg("initial.ai_only", false)):
		return {"ok": true, "reason": "ai_only_skipped", "created": []}
	var prefix: String = str(_cfg("initial.army_id_prefix", "army_home_"))
	var ai_factions: bool = bool(_cfg("initial.ai_factions", true))
	var per_faction: Variant = _cfg("initial.factions", {})
	var default_units: Variant = _cfg("initial.default_units", ["militia_spearman", "crossbowmen"])
	var fids: Array = state.factions.keys()
	fids.sort()
	var created: Array = []
	for fid_v in fids:
		var fid: String = str(fid_v)
		if fid != state.player_faction and not ai_factions:
			continue
		if not state.is_faction_active(fid):
			continue
		if _faction_army_count(fid) > 0:
			continue
		var capital: String = str(state.get_faction(fid).get("capital", ""))
		var rid: String = capital
		if rid == "" or state.get_region(rid).is_empty() or str(state.get_region(rid).get("faction", "")) != fid:
			var owned: Array = state.get_owned_region_ids(fid)
			owned.sort()
			rid = str(owned[0]) if not owned.is_empty() else ""
		if rid == "":
			continue
		var unit_ids: Array = []
		if typeof(per_faction) == TYPE_DICTIONARY and (per_faction as Dictionary).has(fid) and typeof((per_faction as Dictionary)[fid]) == TYPE_ARRAY:
			unit_ids = ((per_faction as Dictionary)[fid] as Array).duplicate()
		elif typeof(default_units) == TYPE_ARRAY:
			unit_ids = (default_units as Array).duplicate()
		var units: Array = []
		for uid_v in unit_ids:
			var uid: String = str(uid_v)
			if not get_unit(uid).is_empty():
				units.append(_new_unit_instance(uid))
		if units.is_empty():
			continue
		var army_id: String = prefix + fid
		var army: Dictionary = {
			"id": army_id,
			"faction": fid,
			"region": rid,
			"units": units,
			"moved": false,
			"morale": _cfg_int("army.base_morale", 70),
			"created_turn": _turn_index(),
		}
		if typeof(m.get("armies")) != TYPE_ARRAY:
			m["armies"] = []
		(m["armies"] as Array).append(army)
		created.append({
			"faction": fid, "army_id": army_id, "region": rid,
			"units": units.size(), "members": units.size() * get_members_per_unit(),
		})
	return {"ok": true, "reason": "ok", "created": created}


## R7 §7: entrena un batallón de un ejército propio. Coste: 40 oro + 1 PG;
## efecto: +8 entrenamiento y +6 moral (topes 100); 1 uso por batallón y
## trimestre (used_orders military_train:<army>:<idx>). Devuelve métricas
## antes/después (entrenamiento, moral, bonus de poder/daño).
func train_unit(faction_id: String, army_id: String, unit_index: int) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	var engine: TurnEngine = _engine()
	var denied: String = _player_only(faction_id)
	if denied != "":
		return {"ok": false, "reason": denied}
	if engine == null:
		return {"ok": false, "reason": "no_game"}
	if has_active_battle():
		return {"ok": false, "reason": "battle_active"}
	var army: Dictionary = _army_ref(army_id)
	if army.is_empty() or str(army.get("faction", "")) != faction_id:
		return {"ok": false, "reason": "invalid_army"}
	var units_v: Variant = army.get("units", [])
	if typeof(units_v) != TYPE_ARRAY or unit_index < 0 or unit_index >= (units_v as Array).size() or typeof((units_v as Array)[unit_index]) != TYPE_DICTIONARY:
		return {"ok": false, "reason": "invalid_unit"}
	var unit_inst: Dictionary = (units_v as Array)[unit_index]
	var unit_id: String = str(unit_inst.get("unit_id", ""))
	var unit_def: Dictionary = get_unit(unit_id)
	if unit_def.is_empty() or int(unit_inst.get("hp", 0)) <= 0:
		return {"ok": false, "reason": "invalid_unit"}
	var cost_gold: int = _cfg_int("training.gold_cost", 40)
	var cost_pg: int = _cfg_int("training.pg_cost", 1)
	var order_id: String = "%s%s:%d" % [str(_cfg("training.order_prefix", "military_train:")), army_id, unit_index]
	if engine.is_order_used(order_id):
		return {"ok": false, "reason": "already_trained"}
	if _unit_training_value(unit_inst, unit_def) >= _cfg_int("training.max_training", 100):
		return {"ok": false, "reason": "training_max"}
	if engine.get_pg_remaining() < cost_pg:
		return {"ok": false, "reason": "insufficient_pg"}
	if state.treasury < cost_gold:
		return {"ok": false, "reason": "insufficient_gold", "cost_gold": cost_gold, "treasury": state.treasury}
	var label: String = "Entrenar · %s · %s" % [army_id, get_unit_name(unit_id)]
	if not engine.issue_order(order_id, cost_pg, label):
		return {"ok": false, "reason": "order_used"}
	state.treasury -= cost_gold
	var base_training: int = _unit_def_training(unit_def)
	var before_training: int = _unit_training_value(unit_inst, unit_def)
	var before_morale: int = int(unit_inst.get("morale", 70))
	var before_bonus: float = _unit_training_bonus(unit_inst, unit_def)
	var max_training: int = _cfg_int("training.max_training", 100)
	var max_morale: int = mini(_cfg_int("training.max_morale", 100), _cfg_int("morale.max", 100))
	unit_inst["training"] = clampi(before_training + _cfg_int("training.training_gain", 8), 0, max_training)
	unit_inst["morale"] = clampi(before_morale + _cfg_int("training.morale_gain", 6), _cfg_int("morale.min", 10), max_morale)
	return {
		"ok": true, "reason": "ok", "army_id": army_id, "unit_index": unit_index, "unit_id": unit_id,
		"training_base": base_training,
		"training_before": before_training, "training_after": int(unit_inst["training"]),
		"morale_before": before_morale, "morale_after": int(unit_inst["morale"]),
		"power_bonus_before": _r4(before_bonus), "power_bonus_after": _r4(_unit_training_bonus(unit_inst, unit_def)),
		"gold": cost_gold, "pg_cost": cost_pg,
	}


## R7 §7: armería. Compra `packs` de flechas/munición para un batallón de
## proyectiles de un ejército propio: +20 por 25 oro (sin PG), tope 100.
func buy_ammo(faction_id: String, army_id: String, unit_index: int, packs: int = 1) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	var denied: String = _player_only(faction_id)
	if denied != "":
		return {"ok": false, "reason": denied}
	if state == null:
		return {"ok": false, "reason": "no_game"}
	if has_active_battle():
		return {"ok": false, "reason": "battle_active"}
	var army: Dictionary = _army_ref(army_id)
	if army.is_empty() or str(army.get("faction", "")) != faction_id:
		return {"ok": false, "reason": "invalid_army"}
	var units_v: Variant = army.get("units", [])
	if typeof(units_v) != TYPE_ARRAY or unit_index < 0 or unit_index >= (units_v as Array).size() or typeof((units_v as Array)[unit_index]) != TYPE_DICTIONARY:
		return {"ok": false, "reason": "invalid_unit"}
	if packs < 1:
		return {"ok": false, "reason": "invalid_quantity"}
	var unit_inst: Dictionary = (units_v as Array)[unit_index]
	var unit_id: String = str(unit_inst.get("unit_id", ""))
	var unit_def: Dictionary = get_unit(unit_id)
	if unit_def.is_empty():
		return {"ok": false, "reason": "invalid_unit"}
	if not _unit_is_ammo_type(unit_def):
		return {"ok": false, "reason": "not_ranged"}
	var ammo_max: int = _unit_ammo_max(unit_def)
	var before: int = _unit_ammo_value(unit_inst, unit_def)
	if before >= ammo_max:
		return {"ok": false, "reason": "ammo_full", "ammo": before, "ammo_max": ammo_max}
	var cost_gold: int = _cfg_int("armory.gold_cost_per_pack", 25) * packs
	if state.treasury < cost_gold:
		return {"ok": false, "reason": "insufficient_gold", "cost_gold": cost_gold, "treasury": state.treasury}
	state.treasury -= cost_gold
	var after: int = mini(ammo_max, before + _cfg_int("armory.arrows_per_pack", 20) * packs)
	unit_inst["ammo"] = after
	unit_inst["ammo_max"] = ammo_max
	return {
		"ok": true, "reason": "ok", "army_id": army_id, "unit_index": unit_index, "unit_id": unit_id,
		"ammo_before": before, "ammo_after": after, "ammo_max": ammo_max, "packs": packs, "gold": cost_gold,
	}


func _next_army_id() -> String:
	var m: Dictionary = _mil()
	var n: int = int(m.get("army_counter", 0)) + 1
	m["army_counter"] = n
	return "army_%d" % n


## Constructor de mundo (IA y QA): crea un ejército sin coste ni PG. Los
## jugadores reclutan/forman con las órdenes normales; las pruebas y la IA
## pueden preparar escenarios con este método.
func spawn_army(faction_id: String, region_id: String, unit_ids: Array) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	if state == null or not state.has_game:
		return {"ok": false, "reason": "no_game"}
	if state.get_region(region_id).is_empty():
		return {"ok": false, "reason": "invalid_region"}
	if not state.factions.has(faction_id):
		return {"ok": false, "reason": "invalid_faction"}
	var units: Array = []
	for uid_var in unit_ids:
		var uid: String = str(uid_var)
		if get_unit(uid).is_empty():
			continue
		units.append(_new_unit_instance(uid))
	if units.is_empty():
		return {"ok": false, "reason": "invalid_unit"}
	var army_id: String = _next_army_id()
	var army: Dictionary = {
		"id": army_id,
		"faction": faction_id,
		"region": region_id,
		"units": units,
		"moved": false,
		"morale": _cfg_int("army.base_morale", 70),
		"created_turn": _turn_index(),
	}
	if typeof(_mil().get("armies")) != TYPE_ARRAY:
		_mil()["armies"] = []
	(_mil()["armies"] as Array).append(army)
	return {"ok": true, "reason": "ok", "army_id": army_id, "units": units.size()}


## Constructor de mundo (IA y QA): añade unidades a la guarnición de una región.
func spawn_garrison(faction_id: String, region_id: String, unit_ids: Array) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	if state == null or not state.has_game:
		return {"ok": false, "reason": "no_game"}
	if state.get_region(region_id).is_empty():
		return {"ok": false, "reason": "invalid_region"}
	var garrison: Array = _garrison_ref(faction_id, region_id)
	var added: int = 0
	for uid_var in unit_ids:
		var uid: String = str(uid_var)
		if get_unit(uid).is_empty():
			continue
		garrison.append(_new_unit_instance(uid))
		added += 1
	return {"ok": added > 0, "reason": "ok" if added > 0 else "invalid_unit", "added": added, "count": garrison.size()}


func form_army(faction_id: String, region_id: String) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	var engine: TurnEngine = _engine()
	var denied: String = _player_only(faction_id)
	if denied != "":
		return {"ok": false, "reason": denied}
	if engine == null:
		return {"ok": false, "reason": "no_game"}
	if has_active_battle():
		return {"ok": false, "reason": "battle_active"}
	var region: Dictionary = state.get_region(region_id)
	if region.is_empty():
		return {"ok": false, "reason": "invalid_region"}
	if str(region.get("faction", "")) != faction_id:
		return {"ok": false, "reason": "foreign_region"}
	var garrison: Array = _garrison_ref(faction_id, region_id)
	if garrison.is_empty():
		return {"ok": false, "reason": "no_units"}
	if _faction_army_count(faction_id) >= _cfg_int("recruitment.max_armies_per_faction", 4):
		return {"ok": false, "reason": "army_limit"}
	var cost_pg: int = _cfg_int("army.form_pg_cost", 1)
	var order_id: String = str(_cfg("army.form_order_prefix", "military_form:")) + region_id
	if engine.is_order_used(order_id):
		return {"ok": false, "reason": "order_used"}
	if engine.get_pg_remaining() < cost_pg:
		return {"ok": false, "reason": "insufficient_pg"}
	var label: String = "%s · %s" % [text("council.military.actions.armies.label"), str(region.get("name", region_id))]
	if not engine.issue_order(order_id, cost_pg, label):
		return {"ok": false, "reason": "order_used"}
	var take: int = mini(garrison.size(), _cfg_int("recruitment.max_units_per_army", 8))
	var units: Array = []
	for i in range(take):
		var uv: Variant = garrison.pop_front()
		if typeof(uv) == TYPE_DICTIONARY:
			units.append((uv as Dictionary).duplicate(true))
	var army_id: String = _next_army_id()
	var army: Dictionary = {
		"id": army_id,
		"faction": faction_id,
		"region": region_id,
		"units": units,
		"moved": false,
		"morale": _cfg_int("army.base_morale", 70),
		"created_turn": _turn_index(),
	}
	var armies: Variant = _mil().get("armies", [])
	if typeof(armies) != TYPE_ARRAY:
		_mil()["armies"] = []
	(_mil()["armies"] as Array).append(army)
	return {"ok": true, "reason": "ok", "army_id": army_id, "region_id": region_id, "units": units.size(), "pg_cost": cost_pg}


func disband_army(faction_id: String, army_id: String) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	var engine: TurnEngine = _engine()
	var denied: String = _player_only(faction_id)
	if denied != "":
		return {"ok": false, "reason": denied}
	if engine == null:
		return {"ok": false, "reason": "no_game"}
	if has_active_battle():
		return {"ok": false, "reason": "battle_active"}
	var army: Dictionary = _army_ref(army_id)
	if army.is_empty() or str(army.get("faction", "")) != faction_id:
		return {"ok": false, "reason": "invalid_army"}
	if _garrison_read(faction_id, str(army.get("region", ""))).size() + (army.get("units", []) as Array).size() > _cfg_int("recruitment.max_garrison_per_region", 6):
		return {"ok": false, "reason": "garrison_full"}
	var cost_pg: int = _cfg_int("army.disband_pg_cost", 1)
	var order_id: String = str(_cfg("army.disband_order_prefix", "military_disband:")) + army_id
	if engine.is_order_used(order_id):
		return {"ok": false, "reason": "order_used"}
	if engine.get_pg_remaining() < cost_pg:
		return {"ok": false, "reason": "insufficient_pg"}
	var region_id: String = str(army.get("region", ""))
	var label: String = "%s · %s" % [text("council.military.actions.armies.label"), str(army_id)]
	if not engine.issue_order(order_id, cost_pg, label):
		return {"ok": false, "reason": "order_used"}
	var garrison: Array = _garrison_ref(faction_id, region_id)
	for uv in (army.get("units", []) as Array):
		if typeof(uv) == TYPE_DICTIONARY:
			garrison.append((uv as Dictionary).duplicate(true))
	_remove_army(army_id)
	return {"ok": true, "reason": "ok", "army_id": army_id, "region_id": region_id, "pg_cost": cost_pg}


func move_army(faction_id: String, army_id: String, to_region_id: String) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	var engine: TurnEngine = _engine()
	var denied: String = _player_only(faction_id)
	if denied != "":
		return {"ok": false, "reason": denied}
	if engine == null:
		return {"ok": false, "reason": "no_game"}
	if has_active_battle():
		return {"ok": false, "reason": "battle_active"}
	var army: Dictionary = _army_ref(army_id)
	if army.is_empty() or str(army.get("faction", "")) != faction_id:
		return {"ok": false, "reason": "invalid_army"}
	var cost: Dictionary = get_move_cost(army_id, to_region_id)
	if not bool(cost.get("ok", false)):
		return {"ok": false, "reason": str(cost.get("reason", "invalid_argument"))}
	var cost_pg: int = int(cost.get("pg", 1))
	var cost_gold: int = int(cost.get("gold", 0))
	var order_id: String = str(_cfg("move.order_prefix", "military_move:")) + army_id
	if engine.is_order_used(order_id):
		return {"ok": false, "reason": "army_already_moved"}
	if engine.get_pg_remaining() < cost_pg:
		return {"ok": false, "reason": "insufficient_pg"}
	if state.treasury < cost_gold:
		return {"ok": false, "reason": "insufficient_gold", "cost_gold": cost_gold, "treasury": state.treasury}
	var label: String = "%s · %s → %s" % [text("council.military.actions.move.label"), str(army_id), state.get_region_name(to_region_id)]
	if not engine.issue_order(order_id, cost_pg, label):
		return {"ok": false, "reason": "army_already_moved"}
	state.treasury -= cost_gold
	army["region"] = to_region_id
	army["moved"] = true
	return {"ok": true, "reason": "ok", "army_id": army_id, "region_id": to_region_id, "gold": cost_gold, "pg_cost": cost_pg}


func attack_region(faction_id: String, target_region_id: String, army_ids: Array) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	var engine: TurnEngine = _engine()
	var denied: String = _player_only(faction_id)
	if denied != "":
		return {"ok": false, "reason": denied}
	if engine == null:
		return {"ok": false, "reason": "no_game"}
	if has_active_battle():
		return {"ok": false, "reason": "battle_active"}
	var target: Dictionary = state.get_region(target_region_id)
	if target.is_empty():
		return {"ok": false, "reason": "invalid_region"}
	var owner: String = str(target.get("faction", ""))
	if owner == faction_id:
		return {"ok": false, "reason": "own_region"}
	if owner == "":
		return {"ok": false, "reason": "invalid_target"}
	# R4: una alianza bloquea ataques mutuos (rechazo sin gasto).
	var dip_ally: Node = get_node_or_null("/root/Diplomacy")
	if dip_ally != null and dip_ally.has_method("are_allied") and bool(dip_ally.call("are_allied", faction_id, owner)):
		return {"ok": false, "reason": "already_allied"}
	# R4 (AG-4 m-5): un vasallo no ataca a su señor ni un señor a su vasallo.
	if dip_ally != null:
		if dip_ally.has_method("get_liege") and str(dip_ally.call("get_liege", faction_id)) == owner:
			return {"ok": false, "reason": "invalid_target"}
		if dip_ally.has_method("is_vassal_of") and bool(dip_ally.call("is_vassal_of", owner, faction_id)):
			return {"ok": false, "reason": "invalid_target"}
	if army_ids.is_empty():
		return {"ok": false, "reason": "no_army"}
	var selected: Array = []
	for aid_var in army_ids:
		var aid: String = str(aid_var)
		if selected.has(aid):
			continue
		var a: Dictionary = _army_ref(aid)
		if a.is_empty() or str(a.get("faction", "")) != faction_id:
			return {"ok": false, "reason": "invalid_army"}
		if bool(a.get("moved", false)):
			return {"ok": false, "reason": "army_already_moved"}
		if (a.get("units", []) as Array).is_empty():
			return {"ok": false, "reason": "no_army"}
		if not (target.get("adjacent", []) as Array).has(str(a.get("region", ""))):
			return {"ok": false, "reason": "not_adjacent"}
		selected.append(aid)
	if selected.size() > _cfg_int("attack.max_armies_per_attack", 4):
		return {"ok": false, "reason": "invalid_argument"}
	var order_id: String = str(_cfg("attack.order_id", "military_attack"))
	if engine.is_order_used(order_id):
		return {"ok": false, "reason": "order_used"}
	var pg_cost: int = _cfg_int("attack.pg_cost", 2)
	if engine.get_pg_remaining() < pg_cost:
		return {"ok": false, "reason": "insufficient_pg"}
	var war_declared: bool = false
	if not are_at_war(faction_id, owner):
		# R4: atacar dentro de una paz forzosa está permitido, pero rompe la paz
		# con penalización (prestigio/relación/apoyo) antes de declarar guerra.
		var dip_break: Node = get_node_or_null("/root/Diplomacy")
		if dip_break != null and dip_break.has_method("are_peace_forced") and bool(dip_break.call("are_peace_forced", faction_id, owner)):
			dip_break.call("break_peace", faction_id, owner)
		var war_result: Dictionary = _declare_war(faction_id, owner)
		war_declared = bool(war_result.get("ok", false))
	var label: String = "%s · %s" % [text("council.military.actions.attack.label"), str(target.get("name", target_region_id))]
	if not engine.issue_order(order_id, pg_cost, label):
		return {"ok": false, "reason": "order_used"}
	for aid in selected:
		var a: Dictionary = _army_ref(str(aid))
		if not a.is_empty():
			a["moved"] = true
	var battle_type: String = battle_type_for(target_region_id)
	if battle_type == "N3":
		var battle: Dictionary = _create_tactical_battle(faction_id, owner, target_region_id, selected, war_declared)
		_mil()["battle"] = battle
		return {"ok": true, "reason": "ok", "pending": true, "battle_type": "N3", "war_declared": war_declared, "target_region_id": target_region_id, "battle_id": str(battle.get("id", ""))}
	var report: Dictionary = _resolve_field_battle(faction_id, owner, target_region_id, selected, battle_type, true, war_declared)
	return {"ok": true, "reason": "ok", "pending": false, "battle_type": battle_type, "war_declared": war_declared, "result": report, "target_region_id": target_region_id}


# ---------------------------------------------------------------------------
# Batallas de campo (N1) y asedio (N2)
# ---------------------------------------------------------------------------

func _unit_copy(uv: Dictionary, army_id: String) -> Dictionary:
	var unit_def: Dictionary = get_unit(str(uv.get("unit_id", "")))
	return {
		"unit_id": str(uv.get("unit_id", "")),
		"hp": int(uv.get("hp", 0)),
		"hp_max": int(uv.get("hp_max", 1)),
		"morale": int(uv.get("morale", 10)),
		# R7 §7: entrenamiento y munición viajan con la copia de batalla.
		"training": _unit_training_value(uv, unit_def),
		"ammo": _unit_ammo_value(uv, unit_def),
		"ammo_max": _unit_ammo_max(unit_def),
		"army_id": army_id,
	}


func _copy_units(units: Array) -> Array:
	var out: Array = []
	for uv in units:
		if typeof(uv) == TYPE_DICTIONARY:
			out.append((uv as Dictionary).duplicate(true))
	return out


func _units_hp(units: Array) -> int:
	var total: int = 0
	for uv in units:
		if typeof(uv) == TYPE_DICTIONARY:
			total += int((uv as Dictionary).get("hp", 0))
	return total


func _units_avg_morale(units: Array) -> float:
	if units.is_empty():
		return 0.0
	var total: float = 0.0
	var count: int = 0
	for uv in units:
		if typeof(uv) == TYPE_DICTIONARY:
			total += float((uv as Dictionary).get("morale", 0))
			count += 1
	return _round2(total / float(maxi(1, count)))


func _units_broken(units: Array) -> bool:
	if units.is_empty():
		return true
	return _units_avg_morale(units) < float(_cfg_int("morale.break_threshold", 25))


func _apply_loss_fraction(units: Array, fraction: float) -> void:
	if fraction <= 0.0 or units.is_empty():
		return
	var min_morale: int = _cfg_int("morale.min", 10)
	var loss_drop: int = _cfg_int("morale.loss_drop", 30)
	for uv in units:
		if typeof(uv) != TYPE_DICTIONARY:
			continue
		var u: Dictionary = uv
		var hp_max: int = maxi(1, int(u.get("hp_max", 1)))
		var loss: int = int(roundf(float(hp_max) * fraction))
		if loss < 1:
			loss = 1
		u["hp"] = maxi(0, int(u.get("hp", 0)) - loss)
		var drop: int = int(roundf(float(loss_drop) * fraction))
		u["morale"] = maxi(min_morale, int(u.get("morale", 70)) - drop)
	var i: int = units.size() - 1
	while i >= 0:
		if typeof(units[i]) != TYPE_DICTIONARY or int((units[i] as Dictionary).get("hp", 0)) <= 0:
			units.remove_at(i)
		i -= 1


func _apply_attrition(units: Array, ratio: float) -> void:
	if ratio <= 0.0 or units.is_empty():
		return
	for uv in units:
		if typeof(uv) != TYPE_DICTIONARY:
			continue
		var u: Dictionary = uv
		var hp_max: int = maxi(1, int(u.get("hp_max", 1)))
		var loss: int = maxi(1, int(roundf(float(hp_max) * ratio)))
		u["hp"] = maxi(0, int(u.get("hp", 0)) - loss)
	var i: int = units.size() - 1
	while i >= 0:
		if typeof(units[i]) != TYPE_DICTIONARY or int((units[i] as Dictionary).get("hp", 0)) <= 0:
			units.remove_at(i)
		i -= 1


func _roll(use_rng: bool, roll_min: float = 0.85, roll_max: float = 1.15) -> float:
	if not use_rng:
		return 1.0
	var engine: TurnEngine = _engine()
	if engine == null:
		return 1.0
	return roll_min + (roll_max - roll_min) * engine.rng_float()


func _next_battle_id() -> String:
	var m: Dictionary = _mil()
	var n: int = int(m.get("battle_counter", 0)) + 1
	m["battle_counter"] = n
	return "battle_%d" % n


func _units_lost_summary(start_units: Array, survivors: Array) -> Array:
	var start_counts: Dictionary = {}
	for uv in start_units:
		if typeof(uv) == TYPE_DICTIONARY:
			var uid: String = str((uv as Dictionary).get("unit_id", ""))
			start_counts[uid] = int(start_counts.get(uid, 0)) + 1
	for uv in survivors:
		if typeof(uv) == TYPE_DICTIONARY:
			var uid2: String = str((uv as Dictionary).get("unit_id", ""))
			if start_counts.has(uid2):
				start_counts[uid2] = int(start_counts[uid2]) - 1
	var out: Array = []
	var keys: Array = start_counts.keys()
	keys.sort()
	for uid3 in keys:
		var lost: int = int(start_counts[uid3])
		if lost > 0:
			out.append("%d × %s" % [lost, get_unit_name(str(uid3))])
	return out


func _retreat_army_target(army_id: String, owner: String, from_region_id: String) -> String:
	var state: GameState = _state()
	var from_region: Dictionary = state.get_region(from_region_id)
	var candidates: Array = []
	for nb in (from_region.get("adjacent", []) as Array):
		var rid: String = str(nb)
		if rid == from_region_id:
			continue
		var region: Dictionary = state.get_region(rid)
		if str(region.get("faction", "")) == owner and region.size() > 0:
			candidates.append(rid)
	candidates.sort()
	if candidates.is_empty():
		return ""
	return str(candidates[0])


func _apply_conquest_and_prestige(attacker: String, defender: String, region_id: String, attacker_won: bool) -> Dictionary:
	var state: GameState = _state()
	var region: Dictionary = state.get_region(region_id)
	var gain: int = int(_cfg_int("occupation.prestige_gain", 15))
	var loss: int = int(_cfg_int("occupation.prestige_loss", 10))
	var captured: bool = false
	var loot: int = 0
	if attacker_won:
		captured = true
		loot = int(roundf(float(region.get("base_wealth", 0)) * _cfg_float("occupation.loot_factor", 0.5)))
		region["faction"] = attacker
		if typeof(_mil().get("occupations")) != TYPE_DICTIONARY:
			_mil()["occupations"] = {}
		(_mil()["occupations"] as Dictionary)[region_id] = {
			"by": attacker,
			"from": defender,
			"since_turn": _turn_index(),
			"since_year": state.year,
			"since_quarter": state.quarter,
		}
		# R5: historial de conquistas (tope de botín por guerra de la IA).
		if typeof(_mil().get("conquest_log")) != TYPE_ARRAY:
			_mil()["conquest_log"] = []
		(_mil()["conquest_log"] as Array).append({
			"by": attacker,
			"from": defender,
			"region": region_id,
			"turn": _turn_index(),
			"year": state.year,
		})
		_change_treasury(attacker, loot)
		if attacker == state.player_faction:
			_add_ledger_military_gold(loot)
		_change_prestige(attacker, gain)
		_change_prestige(defender, -loss)
		# R5 (D-097): si el defensor se queda sin regiones, desaparece del juego
		# (ejércitos disueltos, guerras/tratados finiquitados, crónica).
		if state.get_owned_region_ids(defender).is_empty():
			_eliminate_faction(defender, attacker)
	else:
		_change_prestige(defender, gain)
		_change_prestige(attacker, -loss)
	return {"captured": captured, "loot": loot, "gain": gain, "loss": loss, "winner": attacker if attacker_won else defender, "loser": defender if attacker_won else attacker}


## R5 (D-097): modo vigente para vasallos de una facción conquistada.
## Prioridad: military.json → conquest.conquered_vassals; si falta o es
## inválido, la constante CONQUERED_VASSALS ("liberar").
func get_conquered_vassals_mode() -> String:
	var value: String = str(_cfg("conquest.conquered_vassals", CONQUERED_VASSALS))
	return value if CONQUERED_VASSALS_MODES.has(value) else CONQUERED_VASSALS


## R5 (D-097): eliminación por conquista total de `defender` a manos de
## `conqueror` (que acaba de tomar su última región). Pasos:
##   1) disuelve sus ejércitos y borra sus guarniciones;
##   2) finiquita sus guerras (state.military.wars/quarter_wars);
##   3) Diplomacy.eliminate_faction limpia tratados, ofertas, casus belli,
##      gobernadores, relaciones y libera/transfiere vasallos;
##   4) +conquest.prestige_gain (50 por defecto) al conquistador;
##   5) marca la facción como eliminada (factions[fid].eliminated=true) y la
##      registra en diplomacy.eliminated (orden de desaparición);
##   6) entrada inmediata en la crónica (kind="conquest").
## Devuelve el acta de la eliminación o {"ok": false}.
func _eliminate_faction(defender: String, conqueror: String, mode_override: String = "") -> Dictionary:
	var state: GameState = _state()
	if state == null or defender == "" or conqueror == "" or defender == conqueror:
		return {"ok": false, "reason": "invalid_faction"}
	if not state.factions.has(defender) or not state.factions.has(conqueror):
		return {"ok": false, "reason": "invalid_faction"}
	if not state.get_owned_region_ids(defender).is_empty():
		return {"ok": false, "reason": "still_has_regions"}
	if state.is_faction_eliminated(defender):
		return {"ok": false, "reason": "already_eliminated"}
	var m: Dictionary = _mil()
	var mode: String = get_conquered_vassals_mode()
	if mode_override != "" and CONQUERED_VASSALS_MODES.has(mode_override):
		mode = mode_override
	# 1) ejércitos y guarniciones
	var armies_removed: int = 0
	for av in get_armies(defender):
		var aid: String = str((av as Dictionary).get("id", ""))
		if aid != "" and not _army_ref(aid).is_empty():
			_remove_army(aid)
			armies_removed += 1
	if typeof(m.get("garrisons")) == TYPE_DICTIONARY:
		(m["garrisons"] as Dictionary).erase(defender)
	# 2) guerras (y su reflejo del trimestre)
	var wars_ended: Array = []
	for key in ["wars", "quarter_wars"]:
		if typeof(m.get(key)) != TYPE_ARRAY:
			continue
		var kept: Array = []
		for wv in (m[key] as Array):
			if typeof(wv) != TYPE_DICTIONARY:
				kept.append(wv)
				continue
			var w: Dictionary = wv
			var wa: String = str(w.get("a", ""))
			var wb: String = str(w.get("b", ""))
			if wa == defender or wb == defender:
				var other: String = wb if wa == defender else wa
				if key == "wars" and other != "" and not wars_ended.has(other):
					wars_ended.append(other)
				continue
			kept.append(wv)
		m[key] = kept
	wars_ended.sort()
	# 4) prestigio al conquistador (se calcula antes de la limpieza diplomática
	# para dejarlo registrado también en diplomacy.eliminated).
	var prestige_gain: int = _cfg_int("conquest.prestige_gain", 50)
	# 3) diplomacia (tratados, ofertas, vasallos, gobernadores…)
	var dip_result: Dictionary = {"ok": true, "removed": {}, "vassals_released": [], "vassals_transferred": []}
	var dip: Node = get_node_or_null("/root/Diplomacy")
	if dip != null and dip.has_method("eliminate_faction"):
		dip_result = dip.call("eliminate_faction", defender, conqueror, mode, {"prestige_gain": prestige_gain})
	# 4) prestigio al conquistador
	if prestige_gain != 0:
		_change_prestige(conqueror, prestige_gain)
	# 5) marca de facción eliminada
	var faction: Dictionary = state.get_faction(defender)
	if not faction.is_empty():
		faction["eliminated"] = true
		faction["eliminated_year"] = state.year
		faction["eliminated_by"] = conqueror
		faction["eliminated_mode"] = mode
		state.factions[defender] = faction
	# 6) crónica (entrada inmediata; no espera al cierre del año)
	var defender_name: String = state.get_faction_name(defender)
	var conqueror_name: String = state.get_faction_name(conqueror)
	var released: Array = dip_result.get("vassals_released", [])
	var transferred: Array = dip_result.get("vassals_transferred", [])
	var lines: Array = []
	lines.append("El %s desaparece del mapa: sus últimas tierras pasan a %s." % [defender_name, conqueror_name])
	if armies_removed > 0:
		lines.append("Se disuelven sus ejércitos (%d)." % armies_removed)
	if not wars_ended.is_empty():
		var war_names: Array = []
		for other_fid in wars_ended:
			war_names.append(state.get_faction_name(str(other_fid)))
		lines.append("Terminan sus guerras con %s." % ", ".join(war_names))
	if not released.is_empty():
		var rel_names: Array = []
		for vfid in released:
			rel_names.append(state.get_faction_name(str(vfid)))
		lines.append("Sus vasallos quedan liberados: %s." % ", ".join(rel_names))
	if not transferred.is_empty():
		var tr_names: Array = []
		for vfid2 in transferred:
			tr_names.append(state.get_faction_name(str(vfid2)))
		lines.append("Sus vasallos pasan a %s: %s." % [conqueror_name, ", ".join(tr_names)])
	if prestige_gain != 0:
		lines.append("%s recibe +%d de prestigio por la conquista total." % [conqueror_name, prestige_gain])
	state.add_chronicle_entry("Desaparición de %s" % defender_name, lines, {
		"kind": "conquest",
		"faction": defender,
		"by": conqueror,
		"prestige_gain": prestige_gain,
		"armies_removed": armies_removed,
		"wars_ended": wars_ended.duplicate(),
		"vassals_released": released.duplicate(),
		"vassals_transferred": transferred.duplicate(),
	})
	return {
		"ok": true,
		"faction": defender,
		"by": conqueror,
		"mode": mode,
		"armies_removed": armies_removed,
		"wars_ended": wars_ended,
		"vassals_released": released,
		"vassals_transferred": transferred,
		"prestige_gain": prestige_gain,
		"diplomacy": dip_result,
	}


func _record_battle(report: Dictionary) -> void:
	var m: Dictionary = _mil()
	m["last_battle"] = report.duplicate(true)
	if _player_involved(str(report.get("attacker", "")), str(report.get("defender", ""))):
		if typeof(m.get("quarter_reports")) != TYPE_ARRAY:
			m["quarter_reports"] = []
		(m["quarter_reports"] as Array).append(report.duplicate(true))
	# R6: disparador de victoria N1 para la UI (trompeta). Queda un único evento
	# pendiente en military.victory_event; la UI lo lee con get_victory_event()
	# (o last_battle["victory_trigger"]) y lo consume con acknowledge_victory_event().
	if bool(report.get("victory_trigger", false)):
		var state: GameState = _state()
		var seq: int = int(m.get("victory_seq", 0)) + 1
		m["victory_seq"] = seq
		m["victory_event"] = {
			"seq": seq,
			"kind": str(_cfg("battle.victory_trigger.event", "victory")),
			"battle_id": str(report.get("id", "")),
			"battle_type": str(report.get("type", "")),
			"winner": str(report.get("winner", "")),
			"faction": state.player_faction if state != null else "",
			"region_id": str(report.get("region_id", "")),
			"year": int(state.year) if state != null else 0,
			"quarter": int(state.quarter) if state != null else 0,
			"turn": _turn_index(),
		}


func _player_involved(attacker: String, defender: String) -> bool:
	var state: GameState = _state()
	if state == null:
		return false
	return attacker == state.player_faction or defender == state.player_faction


func _resolve_field_battle(attacker: String, defender: String, region_id: String, attacker_army_ids: Array, battle_type: String, use_rng: bool, war_declared: bool) -> Dictionary:
	var state: GameState = _state()
	var atk_units: Array = []
	for aid in attacker_army_ids:
		var a: Dictionary = _army_ref(str(aid))
		for uv in (a.get("units", []) as Array):
			if typeof(uv) == TYPE_DICTIONARY:
				atk_units.append(_unit_copy(uv, str(aid)))
	var def_info: Dictionary = _defender_units_for_region(region_id, defender)
	var def_units: Array = def_info.get("units", [])
	var atk_start: Array = _copy_units(atk_units)
	var def_start: Array = _copy_units(def_units)
	var start_atk_hp: int = _units_hp(atk_units)
	var start_def_hp: int = _units_hp(def_units)
	var cfg: Dictionary = {}
	if battle_type == "N2":
		cfg = _cfg("battle.n2", {})
	else:
		cfg = _cfg("battle.n1", {})
	var rounds_max: int = int(cfg.get("rounds", 5))
	var loss_coef: float = float(cfg.get("loss_coefficient", 0.28))
	var max_loss: float = float(cfg.get("max_loss_fraction", 0.45))
	var roll_min: float = float(cfg.get("roll_min", 0.85))
	var roll_max: float = float(cfg.get("roll_max", 1.15))
	var attrition: float = float(cfg.get("attrition_attacker", 0.0)) if battle_type == "N2" else 0.0
	var rounds_log: Array = []
	var winner: String = ""
	var atk_power_start: float = _units_power(attacker, atk_units, region_id, false, battle_type)
	var def_power_start: float = _units_power(defender, def_units, region_id, true, battle_type)
	# R7 §7: la ronda inicial usa las flechas de entrada; después cada batallón
	# de proyectiles del JUGADOR consume `arrows_per_battle_n1_n2` (20) al inicio
	# del combate. Si se queda a 0, las rondas siguientes lo penalizan (×0.5).
	# La IA no gestiona armería: sus arqueros no consumen en N1/N2 (cupo
	# abstracto), para no alterar la calibración de la simulación de 100 años R5.
	if not bool(state.get("ai_only")):
		if attacker == state.player_faction:
			_consume_field_ammo(atk_units)
		if defender == state.player_faction:
			_consume_field_ammo(def_units)
	var r: int = 0
	while r < rounds_max:
		r += 1
		if atk_units.is_empty() or def_units.is_empty():
			break
		var atk_power: float = _units_power(attacker, atk_units, region_id, false, battle_type)
		var def_power: float = _units_power(defender, def_units, region_id, true, battle_type)
		var roll_a: float = _roll(use_rng, roll_min, roll_max)
		var roll_d: float = _roll(use_rng, roll_min, roll_max)
		var def_frac: float = clampf(atk_power * roll_a / maxf(def_power, 1.0) * loss_coef, 0.0, max_loss)
		var atk_frac: float = clampf(def_power * roll_d / maxf(atk_power, 1.0) * loss_coef, 0.0, max_loss)
		var atk_before: int = _units_hp(atk_units)
		var def_before: int = _units_hp(def_units)
		_apply_loss_fraction(def_units, def_frac)
		_apply_loss_fraction(atk_units, atk_frac)
		if attrition > 0.0:
			_apply_attrition(atk_units, attrition)
		var atk_lost: int = atk_before - _units_hp(atk_units)
		var def_lost: int = def_before - _units_hp(def_units)
		rounds_log.append({
			"round": r,
			"attacker_power": _round2(atk_power),
			"defender_power": _round2(def_power),
			"attacker_losses": atk_lost,
			"defender_losses": def_lost,
			"attacker_morale": _units_avg_morale(atk_units),
			"defender_morale": _units_avg_morale(def_units),
		})
		var atk_broken: bool = _units_broken(atk_units)
		var def_broken: bool = _units_broken(def_units)
		if def_broken and not atk_broken:
			winner = attacker
			break
		if atk_broken:
			winner = defender
			break
	if winner == "":
		# Sin defensores vivos (p. ej. N2 contra una ciudad sin guarnición ni
		# ejército) el atacante vencedor ocupa la plaza: la regla de «si el
		# defensor resiste todas las rondas conserva la plaza» exige defensores.
		if def_units.is_empty() and not atk_units.is_empty():
			winner = attacker
		elif atk_units.is_empty() and not def_units.is_empty():
			winner = defender
		elif battle_type == "N2":
			winner = defender
		else:
			var atk_ratio: float = float(_units_hp(atk_units)) / float(maxi(1, start_atk_hp))
			var def_ratio: float = float(_units_hp(def_units)) / float(maxi(1, start_def_hp))
			winner = attacker if atk_ratio > def_ratio else defender
	return _apply_field_outcome(attacker, defender, region_id, attacker_army_ids, battle_type, winner, war_declared, atk_units, def_units, atk_start, def_start, start_atk_hp, start_def_hp, atk_power_start, def_power_start, rounds_log)


## R7 §7 (N1/N2): consume flechas/munición a los batallones de proyectiles de
## una lista de unidades de batalla. No hace nada con melee/caballería.
func _consume_field_ammo(units: Array) -> void:
	var cost: int = _cfg_int("armory.arrows_per_battle_n1_n2", 20)
	if cost <= 0:
		return
	for uv in units:
		if typeof(uv) != TYPE_DICTIONARY:
			continue
		var u: Dictionary = uv
		var unit_def: Dictionary = get_unit(str(u.get("unit_id", "")))
		if not _unit_is_ammo_type(unit_def):
			continue
		u["ammo"] = maxi(0, _unit_ammo_value(u, unit_def) - cost)


func _apply_field_outcome(attacker: String, defender: String, region_id: String, attacker_army_ids: Array, battle_type: String, winner: String, war_declared: bool, atk_units: Array, def_units: Array, atk_start: Array, def_start: Array, start_atk_hp: int, start_def_hp: int, atk_power_start: float, def_power_start: float, rounds_log: Array) -> Dictionary:
	var state: GameState = _state()
	var attacker_won: bool = winner == attacker
	# --- atacantes: escribir supervivientes en sus ejércitos ---
	for aid in attacker_army_ids:
		var a: Dictionary = _army_ref(str(aid))
		if a.is_empty():
			continue
		var survivors: Array = []
		for uv in atk_units:
			if typeof(uv) == TYPE_DICTIONARY and str((uv as Dictionary).get("army_id", "")) == str(aid):
				var su: Dictionary = uv
				survivors.append({
					"unit_id": str(su.get("unit_id", "")), "hp": int(su.get("hp", 0)), "hp_max": int(su.get("hp_max", 1)), "morale": int(su.get("morale", 10)),
					"training": int(su.get("training", -1)), "ammo": int(su.get("ammo", -1)), "ammo_max": int(su.get("ammo_max", 0)),
				})
		if survivors.is_empty():
			_remove_army(str(aid))
		else:
			a["units"] = survivors
			a["moved"] = true
			if attacker_won:
				a["region"] = region_id
	# --- defensores: ejércitos y guarnición ---
	var def_groups: Dictionary = {}
	var def_garrison: Array = []
	for uv in def_units:
		if typeof(uv) != TYPE_DICTIONARY:
			continue
		var u: Dictionary = uv
		var rec: Dictionary = {
			"unit_id": str(u.get("unit_id", "")), "hp": int(u.get("hp", 0)), "hp_max": int(u.get("hp_max", 1)), "morale": int(u.get("morale", 10)),
			"training": int(u.get("training", -1)), "ammo": int(u.get("ammo", -1)), "ammo_max": int(u.get("ammo_max", 0)),
		}
		var aid2: String = str(u.get("army_id", "garrison"))
		if aid2 == "garrison":
			def_garrison.append(rec)
		else:
			if not def_groups.has(aid2):
				def_groups[aid2] = []
			(def_groups[aid2] as Array).append(rec)
	# Los ejércitos defensores que participaron se toman de la plantilla inicial:
	# si un ejército entero cayó, sus unidades ya no están en def_units y el
	# ejército debe eliminarse igualmente (no puede quedar un «ejército fantasma»).
	var def_army_ids: Array = []
	for uv0 in def_start:
		if typeof(uv0) == TYPE_DICTIONARY:
			var aid0: String = str((uv0 as Dictionary).get("army_id", "garrison"))
			if aid0 != "garrison" and not def_army_ids.has(aid0):
				def_army_ids.append(aid0)
	def_army_ids.sort()
	for aid3 in def_army_ids:
		var a2: Dictionary = _army_ref(str(aid3))
		if a2.is_empty():
			continue
		var surv: Array = def_groups.get(str(aid3), [])
		if surv.is_empty():
			_remove_army(str(aid3))
		else:
			a2["units"] = surv
			if attacker_won:
				var retreat_to: String = _retreat_army_target(str(aid3), defender, region_id)
				if retreat_to == "":
					_remove_army(str(aid3))
				else:
					a2["region"] = retreat_to
	var g: Array = _garrison_ref(defender, region_id)
	g.clear()
	if not attacker_won:
		for gu in def_garrison:
			g.append(gu)
	# --- consecuencia: ocupación, botín, prestigio ---
	var outcome: Dictionary = _apply_conquest_and_prestige(attacker, defender, region_id, attacker_won)
	var report: Dictionary = {
		"id": _next_battle_id(),
		"type": battle_type,
		"attacker": attacker,
		"defender": defender,
		"region_id": region_id,
		"region_name": state.get_region_name(region_id),
		"attacker_name": state.get_faction_name(attacker),
		"defender_name": state.get_faction_name(defender),
		"attacker_power": _round2(atk_power_start),
		"defender_power": _round2(def_power_start),
		"rounds": rounds_log.duplicate(true),
		"round_count": rounds_log.size(),
		"winner": winner,
		"attacker_won": attacker_won,
		"attacker_start_hp": start_atk_hp,
		"defender_start_hp": start_def_hp,
		"attacker_remaining_hp": _units_hp(atk_units),
		"defender_remaining_hp": _units_hp(def_units),
		"attacker_losses": start_atk_hp - _units_hp(atk_units),
		"defender_losses": start_def_hp - _units_hp(def_units),
		"attacker_units_lost": _units_lost_summary(atk_start, atk_units),
		"defender_units_lost": _units_lost_summary(def_start, def_units),
		"region_captured": bool(outcome.get("captured", false)),
		"loot_gold": int(outcome.get("loot", 0)),
		"prestige_gain": int(outcome.get("gain", 0)),
		"prestige_loss": int(outcome.get("loss", 0)),
		"war_declared": war_declared,
		"turn": _turn_index(),
		"season_label": _season_label(),
		"commands_log": [],
	}
	# --- R6 (N1/N2): generales por ejército, heridas deterministas y resultado/victoria
	var r6_def_army_ids: Array = []
	var r6_has_garrison: bool = false
	for uv0 in def_start:
		if typeof(uv0) == TYPE_DICTIONARY:
			var aid0: String = str((uv0 as Dictionary).get("army_id", "garrison"))
			if aid0 == "garrison":
				r6_has_garrison = true
			elif not r6_def_army_ids.has(aid0):
				r6_def_army_ids.append(aid0)
	r6_def_army_ids.sort()
	if r6_has_garrison or r6_def_army_ids.is_empty():
		r6_def_army_ids.append("garrison")
	var gen_info: Dictionary = _build_side_generals(attacker, defender, attacker_army_ids, r6_def_army_ids)
	var ctx: Dictionary = {
		"attacker": attacker, "defender": defender,
		"generals": gen_info.get("generals", {"attacker": [], "defender": []}),
		"side_generals": gen_info.get("side_generals", {"attacker": {}, "defender": {}}),
		"quality": gen_info.get("quality", {}),
		"events": [], "event_seq": 0, "phase_seq": 0, "round": 0,
	}
	report["generals"] = ctx["generals"]
	report["side_generals"] = ctx["side_generals"]
	report["quality"] = ctx["quality"]
	var atk_rem_hp2: int = _units_hp(atk_units)
	var def_rem_hp2: int = _units_hp(def_units)
	_finalize_battle_generals(ctx, report, winner, start_atk_hp, atk_rem_hp2, start_def_hp, def_rem_hp2, {"attacker": atk_units.is_empty(), "defender": def_units.is_empty()}, false)
	_apply_victory_fields(report, battle_type)
	if bool(report.get("victory_trigger", false)):
		# Evento explícito de victoria N1 (la UI puede disparar la trompeta al
		# leer last_battle/events o get_victory_event()).
		var evs_v: Variant = ctx.get("events", [])
		if typeof(evs_v) != TYPE_ARRAY:
			evs_v = []
		var evs: Array = evs_v
		evs.append({
			"seq": evs.size() + 1, "phase": 0, "round": 0, "t": 0.0,
			"type": "victory", "kind": "victory", "battle_type": battle_type,
			"winner": winner, "faction": state.player_faction if state != null else "",
		})
		ctx["events"] = evs
	report["events"] = (ctx["events"] as Array).duplicate(true)
	report["event_seq"] = (ctx["events"] as Array).size()
	_record_battle(report)
	return report


# ---------------------------------------------------------------------------
# Batalla táctica N3 (R6): campo 2.5D libre sobre malla 4x3, batallones de 200
# miembros, generales con heridas/calidad, retirada con persecución, navegación
# A* (río/puente/villa/muros/vegetación), bloqueo frontal y melee.
# La malla 4x3, sus `col`/`row` y `_try_tactical_move` se conservan para
# compatibilidad R3/R4/R5; el movimiento real es continuo (x,y normalizados).
# ---------------------------------------------------------------------------

const R6_NAV_DEFAULT_BLOCKED: Array = ["rio", "villa", "bosque", "montana"]


func _r4(value: float) -> float:
	return roundf(value * 10000.0) / 10000.0


func _r2(value: float) -> float:
	return roundf(value * 100.0) / 100.0


func _tile_def(tile_name: String) -> Dictionary:
	var list_value: Variant = _cfg("tactical_tiles", [])
	if typeof(list_value) == TYPE_ARRAY:
		for tv in (list_value as Array):
			if typeof(tv) == TYPE_DICTIONARY and str((tv as Dictionary).get("tile", "")) == tile_name:
				return tv
	return {"tile": tile_name, "file": "", "move_cost": 1, "defense": 0, "passable": true}


func _tile_at(battle: Dictionary, col: int, row: int) -> Dictionary:
	for tv in (battle.get("tiles", []) as Array):
		if typeof(tv) == TYPE_DICTIONARY and int((tv as Dictionary).get("col", -1)) == col and int((tv as Dictionary).get("row", -1)) == row:
			return tv
	return {}


func _battle_cols(battle: Dictionary) -> int:
	return maxi(1, int(battle.get("cols", _cfg_int("battle.n3.cols", 4))))


func _battle_rows(battle: Dictionary) -> int:
	return maxi(1, int(battle.get("rows", _cfg_int("battle.n3.rows", 3))))


func _members_max() -> int:
	return maxi(1, _cfg_int("battle.n3.members_per_unit", 200))


## Resumen de reglas tácticas para la UI (conos, alcances, tiempos). Claves
## cortas (`melee_reach`, `contact_gap`, ...) más las de configuración.
func get_tactical_rules() -> Dictionary:
	_ensure_loaded()
	var c: Dictionary = _cfg("battle.n3.combat", {}) if typeof(_cfg("battle.n3.combat", {})) == TYPE_DICTIONARY else {}
	var r: Dictionary = _cfg("battle.n3.retreat", {}) if typeof(_cfg("battle.n3.retreat", {})) == TYPE_DICTIONARY else {}
	var m: Dictionary = _cfg("battle.n3.movement", {}) if typeof(_cfg("battle.n3.movement", {})) == TYPE_DICTIONARY else {}
	var speed_map: Variant = m.get("speed_cells_s", {})
	var budget_map: Variant = m.get("move_budget_cells", {})
	var vtypes: Variant = _cfg("battle.victory_trigger.types", ["N1"])
	var rtypes: Variant = c.get("ranged_types", ["ranged", "artillery"])
	return {
		"mode": "tactical_2_5d",
		"members_per_unit": _members_max(),
		"cols": _cfg_int("battle.n3.cols", 4),
		"rows": _cfg_int("battle.n3.rows", 3),
		"nav_scale": _cfg_int("battle.n3.field.nav_scale", 3),
		"melee_reach": float(c.get("melee_reach_cells", 1.45)),
		"ranged_reach": float(c.get("ranged_reach_cells", 2.0)),
		"contact_gap": float(c.get("contact_gap_cells", 0.62)),
		"block_range": float(c.get("block_range_cells", 1.15)),
		"block_half_width": float(c.get("block_half_width_cells", 0.75)),
		"ranged_types": (rtypes as Array).duplicate() if typeof(rtypes) == TYPE_ARRAY else ["ranged", "artillery"],
		"ranged_damage_mult": float(c.get("ranged_damage_mult", 0.9)),
		"rear_damage_mult": float(c.get("rear_damage_mult", 1.5)),
		"pursuit_defense_mult": float(c.get("pursuit_defense_mult", 0.5)),
		"morale_damage_mult": float(c.get("morale_damage_mult", 2.0)),
		"rout_morale": _cfg_int("battle.n3.combat.rout_morale", 30),
		"catch_range": float(r.get("catch_range_cells", 0.75)),
		"pursuit_range": float(r.get("pursuit_range_cells", 1.75)),
		"pursuit_move": float(r.get("pursuit_move_cells", 0.55)),
		"retreat_order_cells": float(r.get("order_budget_cells", 1.0)),
		"retreat_phase_cells": float(r.get("phase_budget_cells", 1.6)),
		"exit_margin_cells": float(r.get("exit_margin_cells", 0.12)),
		"retreat_morale_penalty": _cfg_int("battle.n3.retreat.morale_penalty", 10),
		"retreat_prestige_penalty": _cfg_int("battle.n3.retreat.prestige_penalty", 2),
		"accel": float(m.get("accel", 4.0)),
		"decel": float(m.get("decel", 5.0)),
		"tick": float(m.get("tick", 0.05)),
		"speed_cells_s": (speed_map as Dictionary).duplicate() if typeof(speed_map) == TYPE_DICTIONARY else {},
		"move_budget_cells": (budget_map as Dictionary).duplicate() if typeof(budget_map) == TYPE_DICTIONARY else {},
		"separation": float(m.get("separation_cells", 0.6)),
		"body_sep": float(m.get("body_sep_cells", 0.5)),
		"victory_trigger_types": (vtypes as Array).duplicate() if typeof(vtypes) == TYPE_ARRAY else ["N1"],
	}


# ---------------------------------------------------------------------------
# Unidades: coordenadas (celda <-> normalizado), celdas, eventos
# ---------------------------------------------------------------------------

func _case_center(col: int, row: int, cols: int, rows: int) -> Dictionary:
	return {"x": (float(col) + 0.5) / float(maxi(1, cols)), "y": (float(row) + 0.5) / float(maxi(1, rows))}


func _sync_cell(u: Dictionary, cols: int, rows: int, battle: Dictionary) -> void:
	u["x"] = clampf(float(u.get("x", 0.5)), 0.0, 1.0)
	u["y"] = clampf(float(u.get("y", 0.5)), 0.0, 1.0)
	u["col"] = clampi(int(floor(float(u["x"]) * float(cols))), 0, cols - 1)
	u["row"] = clampi(int(floor(float(u["y"]) * float(rows))), 0, rows - 1)
	var tile: Dictionary = _tile_at(battle, int(u["col"]), int(u["row"]))
	u["tile"] = str(tile.get("tile", ""))


func _u_center(u: Dictionary, cols: int, rows: int) -> Vector2:
	return Vector2(float(u.get("x", 0.5)) * float(cols), float(u.get("y", 0.5)) * float(rows))


func _unit_dist_cells(battle: Dictionary, a: Dictionary, b: Dictionary) -> float:
	var cols: float = float(_battle_cols(battle))
	var rows: float = float(_battle_rows(battle))
	var dx: float = (float(a.get("x", 0.5)) - float(b.get("x", 0.5))) * cols
	var dy: float = (float(a.get("y", 0.5)) - float(b.get("y", 0.5))) * rows
	return sqrt(dx * dx + dy * dy)


func _forward_dir(u: Dictionary) -> float:
	return 1.0 if str(u.get("side", "")) == "attacker" else -1.0


func _is_ranged_unit(u: Dictionary) -> bool:
	var rtypes: Variant = _cfg("battle.n3.combat.ranged_types", ["ranged", "artillery"])
	if typeof(rtypes) != TYPE_ARRAY:
		return false
	return (rtypes as Array).has(str(u.get("unit_type", "")))


func _attack_reach_cells(battle: Dictionary, u: Dictionary) -> float:
	if _is_ranged_unit(u):
		return _cfg_float("battle.n3.combat.ranged_reach_cells", 2.0)
	return _cfg_float("battle.n3.combat.melee_reach_cells", 1.45)


func _tile_name_at_cells(battle: Dictionary, cx: float, cy: float) -> String:
	var cols: int = _battle_cols(battle)
	var rows: int = _battle_rows(battle)
	var c: int = clampi(int(floor(cx)), 0, cols - 1)
	var r: int = clampi(int(floor(cy)), 0, rows - 1)
	return str(_tile_at(battle, c, r).get("tile", ""))


func _begin_phase(battle: Dictionary) -> int:
	var ph: int = int(battle.get("phase_seq", 0)) + 1
	battle["phase_seq"] = ph
	battle["phase_events"] = []
	return ph


func _phase_events(battle: Dictionary) -> Array:
	var v: Variant = battle.get("phase_events", [])
	return (v as Array).duplicate(true) if typeof(v) == TYPE_ARRAY else []


## Emite un evento estructurado (acumulado en battle.events y battle.phase_events).
func _emit(battle: Dictionary, type: String, data: Dictionary, t: float) -> Dictionary:
	var seq: int = int(battle.get("event_seq", 0)) + 1
	battle["event_seq"] = seq
	var ev: Dictionary = {
		"seq": seq,
		"phase": int(battle.get("phase_seq", 0)),
		"round": int(battle.get("round", 1)),
		"t": _r2(maxf(0.0, t)),
		"type": type,
	}
	for k in data.keys():
		ev[str(k)] = data[k]
	if typeof(battle.get("events")) != TYPE_ARRAY:
		battle["events"] = []
	(battle["events"] as Array).append(ev)
	if typeof(battle.get("phase_events")) != TYPE_ARRAY:
		battle["phase_events"] = []
	(battle["phase_events"] as Array).append(ev)
	return ev


## Eventos estructurados de la batalla activa con `seq > since_seq`.
func get_battle_events(since_seq: int = 0) -> Array:
	var out: Array = []
	var battle_value: Variant = _mil().get("battle", {})
	if typeof(battle_value) != TYPE_DICTIONARY or (battle_value as Dictionary).is_empty():
		return out
	var evs: Variant = (battle_value as Dictionary).get("events", [])
	if typeof(evs) != TYPE_ARRAY:
		return out
	for ev in (evs as Array):
		if typeof(ev) == TYPE_DICTIONARY and int((ev as Dictionary).get("seq", 0)) > since_seq:
			out.append((ev as Dictionary).duplicate(true))
	return out


# ---------------------------------------------------------------------------
# Navegación: subrejilla 3x3 por tile (12x9), obstáculos reales y A*
# ---------------------------------------------------------------------------

func _build_nav(tiles: Array, cols: int, rows: int) -> Dictionary:
	var scale: int = maxi(1, _cfg_int("battle.n3.field.nav_scale", 3))
	var ncols: int = cols * scale
	var nrows: int = rows * scale
	var names: Array = []
	for r in range(rows):
		var row_names: Array = []
		for c in range(cols):
			row_names.append("pastizal")
		names.append(row_names)
	for tv in tiles:
		if typeof(tv) == TYPE_DICTIONARY:
			var c2: int = int((tv as Dictionary).get("col", 0))
			var r2: int = int((tv as Dictionary).get("row", 0))
			if r2 >= 0 and r2 < rows and c2 >= 0 and c2 < cols:
				names[r2][c2] = str((tv as Dictionary).get("tile", "pastizal"))
	var blocked_tiles: Variant = _cfg("battle.n3.nav.blocked_tiles", R6_NAV_DEFAULT_BLOCKED)
	var sub_obs: Variant = _cfg("battle.n3.nav.sub_obstacles", [])
	var blocked: Array = []
	blocked.resize(ncols * nrows)
	for nr in range(nrows):
		for nc in range(ncols):
			var c3: int = int(floor(float(nc) / float(scale)))
			var r3: int = int(floor(float(nr) / float(scale)))
			var tname: String = str(names[r3][c3])
			var tdef: Dictionary = _tile_def(tname)
			var blk: int = 0
			if not bool(tdef.get("passable", true)):
				blk = 1
			elif typeof(blocked_tiles) == TYPE_ARRAY and (blocked_tiles as Array).has(tname):
				blk = 1
			elif typeof(sub_obs) == TYPE_ARRAY:
				for sov in (sub_obs as Array):
					if typeof(sov) != TYPE_DICTIONARY or str((sov as Dictionary).get("tile", "")) != tname:
						continue
					var cells_v: Variant = (sov as Dictionary).get("cells", [])
					if typeof(cells_v) != TYPE_ARRAY:
						continue
					for cell_v in (cells_v as Array):
						if typeof(cell_v) == TYPE_ARRAY and (cell_v as Array).size() >= 2 and int((cell_v as Array)[0]) == (nc % scale) and int((cell_v as Array)[1]) == (nr % scale):
							blk = 1
			blocked[nr * ncols + nc] = blk
	return {"cols": ncols, "rows": nrows, "scale": scale, "cell_cols": cols, "cell_rows": rows, "blocked": blocked}


func _nav_cell_blocked(nav: Dictionary, nc: int, nr: int) -> bool:
	var ncols: int = int(nav.get("cols", 12))
	var nrows: int = int(nav.get("rows", 9))
	if nc < 0 or nc >= ncols or nr < 0 or nr >= nrows:
		return true
	var b: Variant = nav.get("blocked", [])
	if typeof(b) != TYPE_ARRAY or nr * ncols + nc >= (b as Array).size():
		return false
	return int((b as Array)[nr * ncols + nc]) != 0


func _nav_to_cell(nav: Dictionary, x: float, y: float) -> Vector2i:
	var ncols: int = maxi(1, int(nav.get("cols", 12)))
	var nrows: int = maxi(1, int(nav.get("rows", 9)))
	return Vector2i(clampi(int(floor(x * float(ncols))), 0, ncols - 1), clampi(int(floor(y * float(nrows))), 0, nrows - 1))


func _nav_cell_to_world(nav: Dictionary, cell: Vector2i) -> Vector2:
	var ncols: float = float(maxi(1, int(nav.get("cols", 12))))
	var nrows: float = float(maxi(1, int(nav.get("rows", 9))))
	return Vector2((float(cell.x) + 0.5) / ncols, (float(cell.y) + 0.5) / nrows)


func _nav_nearest_free(nav: Dictionary, cell: Vector2i) -> Vector2i:
	var ncols: int = int(nav.get("cols", 12))
	var nrows: int = int(nav.get("rows", 9))
	if not _nav_cell_blocked(nav, cell.x, cell.y):
		return cell
	var best: Vector2i = Vector2i(-1, -1)
	var best_d: float = 1.0e12
	for r in range(nrows):
		for c in range(ncols):
			if _nav_cell_blocked(nav, c, r):
				continue
			var ddx: float = float(c - cell.x)
			var ddy: float = float(r - cell.y)
			var d: float = ddx * ddx + ddy * ddy
			if d < best_d - 0.000001:
				best_d = d
				best = Vector2i(c, r)
	return best


## A* en 8 direcciones (sin cortar esquinas) con coste 1 / 1.414. Devuelve la
## lista de celdas desde la siguiente a `start` hasta `goal` (incluida).
func _nav_find_path(nav: Dictionary, start: Vector2i, goal: Vector2i) -> Array:
	var ncols: int = int(nav.get("cols", 12))
	var nrows: int = int(nav.get("rows", 9))
	if start == goal:
		return []
	var open: Array = [[0.0, 0.0, start]]
	var g_score: Dictionary = {start: 0.0}
	var came: Dictionary = {}
	var closed: Dictionary = {}
	var dirs: Array = [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [1, -1], [-1, 1], [-1, -1]]
	var guard: int = 0
	while not open.is_empty() and guard < 8192:
		guard += 1
		var best_i: int = 0
		for k in range(1, open.size()):
			var fk: float = float((open[k] as Array)[0])
			var fb: float = float((open[best_i] as Array)[0])
			if fk < fb - 0.0001 or (absf(fk - fb) <= 0.0001 and float((open[k] as Array)[1]) > float((open[best_i] as Array)[1])):
				best_i = k
		var cur: Array = open[best_i]
		open.remove_at(best_i)
		var cc: Vector2i = cur[2]
		if closed.has(cc):
			continue
		closed[cc] = true
		if cc == goal:
			var path: Array = []
			var node: Vector2i = cc
			while came.has(node):
				path.push_front(node)
				node = came[node]
			return path
		for dv in dirs:
			var nx: int = cc.x + int(dv[0])
			var ny: int = cc.y + int(dv[1])
			if _nav_cell_blocked(nav, nx, ny):
				continue
			var ncell: Vector2i = Vector2i(nx, ny)
			var diag: bool = int(dv[0]) != 0 and int(dv[1]) != 0
			if diag and (_nav_cell_blocked(nav, nx, cc.y) or _nav_cell_blocked(nav, cc.x, ny)):
				continue
			if closed.has(ncell):
				continue
			var step: float = 1.41421356 if diag else 1.0
			var ng: float = float(g_score.get(cc, 0.0)) + step
			if not g_score.has(ncell) or ng < float(g_score[ncell]) - 0.0001:
				g_score[ncell] = ng
				came[ncell] = cc
				var hx: float = float(goal.x - nx)
				var hy: float = float(goal.y - ny)
				open.append([ng + sqrt(hx * hx + hy * hy), ng, ncell])
	return []


## Camino en coordenadas normalizadas (centros de celda de la subrejilla + punto
## objetivo exacto si la celda destino es libre). Si el objetivo cae en un
## obstáculo se ajusta a la celda libre más cercana (snap).
func _build_world_path(battle: Dictionary, from_x: float, from_y: float, target_x: float, target_y: float) -> Dictionary:
	var tx: float = clampf(target_x, 0.0, 1.0)
	var ty: float = clampf(target_y, 0.0, 1.0)
	var nav: Dictionary = battle.get("nav", {}) if typeof(battle.get("nav", {})) == TYPE_DICTIONARY else {}
	if nav.is_empty():
		return {"waypoints": [Vector2(tx, ty)], "snapped": false, "blocked": false}
	var sc_raw: Vector2i = _nav_to_cell(nav, from_x, from_y)
	var tc_raw: Vector2i = _nav_to_cell(nav, tx, ty)
	var sc: Vector2i = _nav_nearest_free(nav, sc_raw)
	var tc: Vector2i = _nav_nearest_free(nav, tc_raw)
	var snapped: bool = tc != tc_raw
	if sc.x < 0 or tc.x < 0:
		return {"waypoints": [], "snapped": snapped, "blocked": true}
	var cells: Array = _nav_find_path(nav, sc, tc)
	var waypoints: Array = []
	for cell_v in cells:
		waypoints.append(_nav_cell_to_world(nav, cell_v as Vector2i))
	if waypoints.is_empty():
		if sc == tc:
			waypoints.append(_nav_cell_to_world(nav, tc))
		else:
			return {"waypoints": [], "snapped": snapped, "blocked": true}
	if not snapped:
		waypoints[waypoints.size() - 1] = Vector2(tx, ty)
	return {"waypoints": waypoints, "snapped": snapped, "blocked": false, "path_cells": cells, "target_cell": tc}


## ¿Está libre (sin obstáculos de nav y dentro del campo) la posición en celdas?
func _pos_free(battle: Dictionary, cx: float, cy: float) -> bool:
	var cols: float = float(_battle_cols(battle))
	var rows: float = float(_battle_rows(battle))
	var margin: float = _cfg_float("battle.n3.movement.field_margin_cells", 0.04)
	if cx < margin or cx > cols - margin or cy < margin or cy > rows - margin:
		return false
	var nav: Dictionary = battle.get("nav", {}) if typeof(battle.get("nav", {})) == TYPE_DICTIONARY else {}
	if nav.is_empty():
		return true
	var ncols: int = int(nav.get("cols", 12))
	var nrows: int = int(nav.get("rows", 9))
	var radius: float = _cfg_float("battle.n3.movement.body_radius_nav", 0.30)
	var nx: float = (cx / cols) * float(ncols)
	var ny: float = (cy / rows) * float(nrows)
	var diag: float = radius * 0.70710678
	var samples: Array = [[0.0, 0.0], [radius, 0.0], [-radius, 0.0], [0.0, radius], [0.0, -radius], [diag, diag], [-diag, diag], [diag, -diag], [-diag, -diag]]
	for sv in samples:
		var cc: int = clampi(int(floor(nx + float((sv as Array)[0]))), 0, ncols - 1)
		var rr: int = clampi(int(floor(ny + float((sv as Array)[1]))), 0, nrows - 1)
		if _nav_cell_blocked(nav, cc, rr):
			return false
	return true


# ---------------------------------------------------------------------------
# Cohesión / separación suave entre batallones
# ---------------------------------------------------------------------------

func _soft_separate_pass(battle: Dictionary) -> void:
	var units: Array = _battle_units(battle)
	var cols: int = _battle_cols(battle)
	var rows: int = _battle_rows(battle)
	var sep: float = _cfg_float("battle.n3.movement.separation_cells", 0.6)
	if sep <= 0.0:
		return
	for i in range(units.size()):
		if typeof(units[i]) != TYPE_DICTIONARY:
			continue
		var a: Dictionary = units[i]
		if not bool(a.get("alive", true)) or bool(a.get("retreated", false)):
			continue
		for j in range(i + 1, units.size()):
			if typeof(units[j]) != TYPE_DICTIONARY:
				continue
			var b: Dictionary = units[j]
			if not bool(b.get("alive", true)) or bool(b.get("retreated", false)):
				continue
			var ax: float = float(a.get("x", 0.5)) * float(cols)
			var ay: float = float(a.get("y", 0.5)) * float(rows)
			var bx: float = float(b.get("x", 0.5)) * float(cols)
			var by: float = float(b.get("y", 0.5)) * float(rows)
			var dx: float = bx - ax
			var dy: float = by - ay
			var ox: float = sep - absf(dx)
			var oy: float = sep - absf(dy)
			if ox <= 0.0 or oy <= 0.0:
				continue
			var sgnx: float = 1.0 if dx > 0.0 else (-1.0 if dx < 0.0 else (1.0 if j > i else -1.0))
			var sgny: float = 1.0 if dy > 0.0 else (-1.0 if dy < 0.0 else (1.0 if j > i else -1.0))
			var nax: float = ax
			var nay: float = ay
			var nbx: float = bx
			var nby: float = by
			if ox <= oy:
				var pushx: float = ox * 0.5
				nax = ax - sgnx * pushx
				nbx = bx + sgnx * pushx
			else:
				var pushy: float = oy * 0.5
				nay = ay - sgny * pushy
				nby = by + sgny * pushy
			if not _pos_free(battle, nax, nay) or not _pos_free(battle, nbx, nby):
				continue
			a["x"] = clampf(nax / float(cols), 0.0, 1.0)
			a["y"] = clampf(nay / float(rows), 0.0, 1.0)
			b["x"] = clampf(nbx / float(cols), 0.0, 1.0)
			b["y"] = clampf(nby / float(rows), 0.0, 1.0)
			_sync_cell(a, cols, rows, battle)
			_sync_cell(b, cols, rows, battle)


func _soft_separate_all(battle: Dictionary, iterations: int = 4) -> void:
	for _k in range(maxi(0, iterations)):
		_soft_separate_pass(battle)


## ¿Solaparía el punto (cx,cy) en celdas con otro batallón vivo (margen de
## separación)? Usado para el ajuste exacto al waypoint final.
func _overlaps_other(battle: Dictionary, u: Dictionary, cx: float, cy: float) -> bool:
	var cols: float = float(_battle_cols(battle))
	var rows: float = float(_battle_rows(battle))
	var sep: float = _cfg_float("battle.n3.movement.separation_cells", 0.6)
	for ov in _battle_units(battle):
		if typeof(ov) != TYPE_DICTIONARY:
			continue
		var o: Dictionary = ov
		if int(o.get("idx", -1)) == int(u.get("idx", -2)):
			continue
		if not bool(o.get("alive", true)) or bool(o.get("retreated", false)):
			continue
		var ox: float = float(o.get("x", 0.5)) * cols
		var oy: float = float(o.get("y", 0.5)) * rows
		if absf(ox - cx) < sep * 0.99 and absf(oy - cy) < sep * 0.99:
			return true
	return false


## Mínima distancia (en celdas) entre dos batallones vivos del campo.
func _min_unit_separation_cells(battle: Dictionary) -> float:
	var units: Array = _battle_units(battle)
	var best: float = 1.0e9
	for i in range(units.size()):
		if typeof(units[i]) != TYPE_DICTIONARY:
			continue
		var a: Dictionary = units[i]
		if not bool(a.get("alive", true)) or bool(a.get("retreated", false)):
			continue
		for j in range(i + 1, units.size()):
			if typeof(units[j]) != TYPE_DICTIONARY:
				continue
			var b: Dictionary = units[j]
			if not bool(b.get("alive", true)) or bool(b.get("retreated", false)):
				continue
			best = minf(best, _unit_dist_cells(battle, a, b))
	return best if best < 1.0e8 else 0.0


# ---------------------------------------------------------------------------
# Consultas espaciales: alcance de ataque, bloqueo frontal, persecución
# ---------------------------------------------------------------------------

## Enemigos atacables por `unit` (alcance melee o a distancia según su tipo),
## en orden de índice. Sustituye a la adyacencia 4-vecina de R3/R5: las celdas
## adyacentes (distancia 1.0) quedan dentro de melee_reach (1.45).
func _alive_enemies(battle: Dictionary, unit: Dictionary) -> Array:
	var out: Array = []
	var units: Array = _battle_units(battle)
	var reach: float = _attack_reach_cells(battle, unit)
	var side: String = str(unit.get("side", ""))
	for i in range(units.size()):
		if typeof(units[i]) != TYPE_DICTIONARY:
			continue
		var o: Dictionary = units[i]
		if not bool(o.get("alive", true)) or bool(o.get("retreated", false)):
			continue
		if str(o.get("side", "")) == side:
			continue
		if _unit_dist_cells(battle, unit, o) <= reach + 0.0001:
			out.append(i)
	out.sort()
	return out


## Enemigo vivo en el cono frontal corto (bloqueo frontal), o -1.
func _front_blocker(battle: Dictionary, u: Dictionary) -> int:
	var cols: float = float(_battle_cols(battle))
	var rows: float = float(_battle_rows(battle))
	var units: Array = _battle_units(battle)
	var ux: float = float(u.get("x", 0.5)) * cols
	var uy: float = float(u.get("y", 0.5)) * rows
	var fdir: float = _forward_dir(u)
	var side: String = str(u.get("side", ""))
	var b_range: float = _cfg_float("battle.n3.combat.block_range_cells", 1.15)
	var b_half: float = _cfg_float("battle.n3.combat.block_half_width_cells", 0.75)
	var best: int = -1
	var best_d: float = 1.0e9
	for i in range(units.size()):
		if typeof(units[i]) != TYPE_DICTIONARY:
			continue
		var o: Dictionary = units[i]
		if not bool(o.get("alive", true)) or bool(o.get("retreated", false)):
			continue
		if str(o.get("side", "")) == side:
			continue
		var ox: float = float(o.get("x", 0.5)) * cols
		var oy: float = float(o.get("y", 0.5)) * rows
		var fwd: float = (ox - ux) * fdir
		var lat: float = absf(oy - uy)
		if fwd < -0.05:
			continue
		if lat > b_half:
			continue
		if fwd > b_range:
			continue
		var dist: float = sqrt(fwd * fwd + lat * lat)
		if dist < best_d:
			best_d = dist
			best = i
	return best


func _nearest_enemy_within(battle: Dictionary, u: Dictionary, range_cells: float) -> int:
	var units: Array = _battle_units(battle)
	var side: String = str(u.get("side", ""))
	var best: int = -1
	var best_d: float = range_cells + 0.0001
	for i in range(units.size()):
		if typeof(units[i]) != TYPE_DICTIONARY:
			continue
		var o: Dictionary = units[i]
		if not bool(o.get("alive", true)) or bool(o.get("retreated", false)) or str(o.get("side", "")) == side:
			continue
		var d: float = _unit_dist_cells(battle, u, o)
		if d <= best_d:
			best_d = d
			best = i
	return best


func _enemies_within(battle: Dictionary, u: Dictionary, range_cells: float) -> Array:
	var out: Array = []
	var units: Array = _battle_units(battle)
	var side: String = str(u.get("side", ""))
	for i in range(units.size()):
		if typeof(units[i]) != TYPE_DICTIONARY:
			continue
		var o: Dictionary = units[i]
		if not bool(o.get("alive", true)) or bool(o.get("retreated", false)) or str(o.get("side", "")) == side:
			continue
		if _unit_dist_cells(battle, u, o) <= range_cells + 0.0001:
			out.append(i)
	out.sort()
	return out


# ---------------------------------------------------------------------------
# Generales: asignación, atributos, calidad, heridas y recuperación
# ---------------------------------------------------------------------------

func _all_faction_characters(faction_dyn: Variant) -> Array:
	var out: Array = []
	if typeof(faction_dyn) != TYPE_DICTIONARY:
		return out
	var f: Dictionary = faction_dyn
	for key in ["ruler", "spouse"]:
		var pv: Variant = f.get(key, {})
		if typeof(pv) == TYPE_DICTIONARY and not (pv as Dictionary).is_empty():
			out.append(pv)
	for key in ["children", "relatives", "courtiers"]:
		var lv: Variant = f.get(key, [])
		if typeof(lv) == TYPE_ARRAY:
			for cv in (lv as Array):
				if typeof(cv) == TYPE_DICTIONARY and not (cv as Dictionary).is_empty():
					out.append(cv)
	return out


## Referencia (no copia) al personaje dentro de state.dynasty para poder
## escribir heridas/vigor. Busca gobernante, cónyuge, hijos, parientes y corte.
func _find_character_dict(faction_id: String, character_id: String) -> Dictionary:
	if character_id == "":
		return {}
	var state: GameState = _state()
	if state == null:
		return {}
	var dyn_v: Variant = state.get("dynasty")
	if typeof(dyn_v) != TYPE_DICTIONARY:
		return {}
	var facs_v: Variant = (dyn_v as Dictionary).get("factions", {})
	if typeof(facs_v) != TYPE_DICTIONARY:
		return {}
	var fv: Variant = (facs_v as Dictionary).get(faction_id, {})
	if typeof(fv) != TYPE_DICTIONARY:
		return {}
	for ch in _all_faction_characters(fv):
		if str((ch as Dictionary).get("id", "")) == character_id:
			return ch
	return {}


func _faction_ruler(faction_id: String) -> Dictionary:
	var state: GameState = _state()
	if state == null:
		return {}
	var dyn_v: Variant = state.get("dynasty")
	if typeof(dyn_v) != TYPE_DICTIONARY:
		return {}
	var facs_v: Variant = (dyn_v as Dictionary).get("factions", {})
	if typeof(facs_v) != TYPE_DICTIONARY:
		return {}
	var fv: Variant = (facs_v as Dictionary).get(faction_id, {})
	if typeof(fv) != TYPE_DICTIONARY:
		return {}
	var rv: Variant = (fv as Dictionary).get("ruler", {})
	if typeof(rv) == TYPE_DICTIONARY and not (rv as Dictionary).is_empty() and str((rv as Dictionary).get("name", "")) != "":
		return rv
	# Respaldo sin dinastía: comandante de military.json (no persistente).
	var cv: Variant = _cfg("commanders." + faction_id, {})
	if typeof(cv) == TYPE_DICTIONARY and not (cv as Dictionary).is_empty():
		return {"id": faction_id + "_ruler", "name": str((cv as Dictionary).get("name", "")), "command": int((cv as Dictionary).get("command", 50)), "vigor": int((cv as Dictionary).get("vigor", 70)), "vigor_max": int((cv as Dictionary).get("vigor_max", 70)), "portrait": str((cv as Dictionary).get("portrait", ""))}
	return {}


## Perfil efectivo de general a partir del personaje (mando/fuerza/inteligencia/
## vigor/heridas). `strength` e `intelligence` se derivan de forma determinista
## de command, vigor y edad (ver docs/qa/evidence/r6/battle_core_report.md).
func _general_from_character(faction_id: String, army_id: String, ch: Dictionary, source: String) -> Dictionary:
	if ch.is_empty():
		return {}
	var gcfg: Dictionary = _cfg("battle.n3.general", {}) if typeof(_cfg("battle.n3.general", {})) == TYPE_DICTIONARY else {}
	var max_wounds: int = int(gcfg.get("wounds_max", 3))
	var command_v: int = int(ch.get("command", 50))
	var vigor_max: int = int(ch.get("vigor_max", maxi(70, int(ch.get("vigor", 70)))))
	var vigor_v: int = int(ch.get("vigor", vigor_max))
	var wounds: int = clampi(int(ch.get("wounds", 0)), 0, max_wounds)
	var s_val: float = float(gcfg.get("strength_base", 50)) + float(command_v - 50) * float(gcfg.get("strength_command_weight", 0.5)) + float(vigor_v - 70) * float(gcfg.get("strength_vigor_weight", 0.25))
	var strength_v: int = clampi(int(roundf(s_val)), int(gcfg.get("strength_min", 20)), int(gcfg.get("strength_max", 95)))
	var i_val: float = float(gcfg.get("intelligence_base", 50)) + float(command_v - 50) * float(gcfg.get("intelligence_command_weight", 0.5))
	var intel_v: int = clampi(int(roundf(i_val)), int(gcfg.get("intelligence_min", 20)), int(gcfg.get("intelligence_max", 95)))
	var mult: float = 1.0 - float(gcfg.get("wound_stat_penalty_per_wound", 0.05)) * float(wounds)
	var cmd_eff: float = float(command_v) * mult
	var str_eff: float = float(strength_v) * mult
	var int_eff: float = float(intel_v) * mult
	var w: Dictionary = gcfg.get("weights", {}) if typeof(gcfg.get("weights", {})) == TYPE_DICTIONARY else {}
	var rating: float = float(w.get("command", 0.5)) * cmd_eff + float(w.get("strength", 0.25)) * str_eff + float(w.get("intelligence", 0.25)) * int_eff
	var portrait: String = str(ch.get("portrait", ""))
	return {
		"faction": faction_id,
		"army_id": army_id,
		"character_id": str(ch.get("id", "")),
		"name": str(ch.get("name", "")),
		"portrait": portrait,
		"portrait_path": ("res://content/tsb/art/" + portrait) if portrait != "" else "",
		"source": source,
		"command": command_v,
		"strength": strength_v,
		"intelligence": intel_v,
		"vigor": vigor_v,
		"vigor_max": vigor_max,
		"wounds": wounds,
		"wounded": wounds > 0,
		"status": "wounded" if wounds > 0 else "healthy",
		"command_effective": _r2(cmd_eff),
		"strength_effective": _r2(str_eff),
		"intelligence_effective": _r2(int_eff),
		"rating": _r2(rating),
		"quality_bonus": 0.0,
	}


## General de un ejército: comandante asignado (R4) si existe y está vivo; si
## no, el gobernante de la facción (mando por defecto). `garrison` usa el
## gobernante.
func _general_for_army(faction_id: String, army_id: String) -> Dictionary:
	var state: GameState = _state()
	var cid: String = ""
	if state != null and army_id != "" and army_id != "garrison":
		var dip_v: Variant = state.get("diplomacy")
		if typeof(dip_v) == TYPE_DICTIONARY:
			var cms_v: Variant = (dip_v as Dictionary).get("commanders", {})
			if typeof(cms_v) == TYPE_DICTIONARY:
				cid = str((cms_v as Dictionary).get(army_id, ""))
	if cid != "":
		var ch: Dictionary = _find_character_dict(faction_id, cid)
		if not ch.is_empty() and bool(ch.get("alive", true)):
			return _general_from_character(faction_id, army_id, ch, "commander")
	var r: Dictionary = _faction_ruler(faction_id)
	if not r.is_empty():
		return _general_from_character(faction_id, army_id, r, "ruler")
	return {}


## Construye generales por ejército de ambos bandos + bonus de calidad.
## `atk_army_ids` / `def_army_ids` en orden; "garrison" es válido.
func _build_side_generals(atk_faction: String, def_faction: String, atk_army_ids: Array, def_army_ids: Array) -> Dictionary:
	var gens: Dictionary = {"attacker": [], "defender": []}
	var atk_seen: Array = []
	for aid_v in atk_army_ids:
		var aid: String = str(aid_v)
		if aid == "" or atk_seen.has(aid):
			continue
		atk_seen.append(aid)
		var ga: Dictionary = _general_for_army(atk_faction, aid)
		if not ga.is_empty():
			(gens["attacker"] as Array).append(ga)
	var def_seen: Array = []
	for aid_v in def_army_ids:
		var aid2: String = str(aid_v)
		if aid2 == "" or def_seen.has(aid2):
			continue
		def_seen.append(aid2)
		var gd: Dictionary = _general_for_army(def_faction, aid2)
		if not gd.is_empty():
			(gens["defender"] as Array).append(gd)
	if (gens["attacker"] as Array).is_empty():
		var ga2: Dictionary = _general_for_army(atk_faction, "garrison")
		if not ga2.is_empty():
			(gens["attacker"] as Array).append(ga2)
	if (gens["defender"] as Array).is_empty():
		var gd2: Dictionary = _general_for_army(def_faction, "garrison")
		if not gd2.is_empty():
			(gens["defender"] as Array).append(gd2)
	var side_g: Dictionary = {
		"attacker": (gens["attacker"] as Array)[0] if not (gens["attacker"] as Array).is_empty() else {},
		"defender": (gens["defender"] as Array)[0] if not (gens["defender"] as Array).is_empty() else {},
	}
	var rating_a: float = float((side_g["attacker"] as Dictionary).get("rating", 50.0)) if not (side_g["attacker"] as Dictionary).is_empty() else 50.0
	var rating_d: float = float((side_g["defender"] as Dictionary).get("rating", 50.0)) if not (side_g["defender"] as Dictionary).is_empty() else 50.0
	var cap: float = _cfg_float("battle.n3.general.quality_cap", 0.20)
	var scale: float = _cfg_float("battle.n3.general.quality_scale", 1.25)
	var bonus_a: float = clampf((rating_a - rating_d) / 100.0 * scale, -cap, cap)
	var bonus_d: float = clampf((rating_d - rating_a) / 100.0 * scale, -cap, cap)
	for gv in (gens["attacker"] as Array):
		if typeof(gv) == TYPE_DICTIONARY:
			(gv as Dictionary)["quality_bonus"] = _r4(bonus_a)
	for gv2 in (gens["defender"] as Array):
		if typeof(gv2) == TYPE_DICTIONARY:
			(gv2 as Dictionary)["quality_bonus"] = _r4(bonus_d)
	if not (side_g["attacker"] as Dictionary).is_empty():
		(side_g["attacker"] as Dictionary)["quality_bonus"] = _r4(bonus_a)
	if not (side_g["defender"] as Dictionary).is_empty():
		(side_g["defender"] as Dictionary)["quality_bonus"] = _r4(bonus_d)
	return {
		"generals": gens,
		"side_generals": side_g,
		"quality": {
			"attacker": {"rating": _r2(rating_a), "opponent_rating": _r2(rating_d), "bonus": _r4(bonus_a)},
			"defender": {"rating": _r2(rating_d), "opponent_rating": _r2(rating_a), "bonus": _r4(bonus_d)},
			"scale": scale,
			"cap": cap,
		},
	}


func _quality_bonus_for_side(battle: Dictionary, side: String) -> float:
	var qv: Variant = battle.get("quality", {})
	if typeof(qv) != TYPE_DICTIONARY:
		return 0.0
	var sv: Variant = (qv as Dictionary).get(side, {})
	if typeof(sv) != TYPE_DICTIONARY:
		return 0.0
	return float((sv as Dictionary).get("bonus", 0.0))


## Aplica una herida al personaje (referencia en state.dynasty): +1 wound
## (tope wounds_max) y −wound_vigor_loss de vigor (mínimo 1).
func _apply_wound_to_general(faction_id: String, character_id: String) -> Dictionary:
	var ch: Dictionary = _find_character_dict(faction_id, character_id)
	if ch.is_empty():
		return {"applied": false, "reason": "no_character"}
	var max_w: int = _cfg_int("battle.n3.general.wounds_max", 3)
	var before: int = int(ch.get("wounds", 0))
	if before >= max_w:
		return {"applied": false, "reason": "max_wounds", "wounds": before, "vigor": int(ch.get("vigor", 0)), "vigor_max": int(ch.get("vigor_max", 70))}
	var nw: int = before + 1
	ch["wounds"] = nw
	ch["wounded"] = true
	if not ch.has("vigor_max"):
		ch["vigor_max"] = maxi(70, int(ch.get("vigor", 70)))
	var vmax: int = int(ch.get("vigor_max", 70))
	ch["vigor"] = maxi(1, int(ch.get("vigor", vmax)) - _cfg_int("battle.n3.general.wound_vigor_loss", 8))
	if not ch.has("wound_heal_progress"):
		ch["wound_heal_progress"] = 0
	# En convalecencia: +1 vigor por trimestre hasta vigor_max (aunque las
	# heridas ya hayan cerrado) y 1 herida curada cada `wound_heal_quarters`.
	ch["convalescing"] = true
	return {"applied": true, "wounds": nw, "vigor": int(ch["vigor"]), "vigor_max": vmax, "wounded": true}


## Recuperación trimestral (llamada desde on_turn_begin): +1 vigor por trimestre
## mientras haya heridas (hasta vigor_max) y 1 herida curada cada N trimestres.
func _recover_generals() -> Array:
	var changed: Array = []
	var state: GameState = _state()
	if state == null:
		return changed
	var dyn_v: Variant = state.get("dynasty")
	if typeof(dyn_v) != TYPE_DICTIONARY:
		return changed
	var facs_v: Variant = (dyn_v as Dictionary).get("factions", {})
	if typeof(facs_v) != TYPE_DICTIONARY:
		return changed
	var heal_q: int = maxi(1, _cfg_int("battle.n3.general.wound_heal_quarters", 2))
	var rec: int = _cfg_int("battle.n3.general.vigor_recover_per_quarter", 1)
	var fids: Array = (facs_v as Dictionary).keys()
	fids.sort()
	for fid_v in fids:
		var fid: String = str(fid_v)
		for ch_v in _all_faction_characters((facs_v as Dictionary)[fid_v]):
			var ch: Dictionary = ch_v
			var w: int = int(ch.get("wounds", 0))
			var conval: bool = bool(ch.get("convalescing", false))
			if w <= 0 and not conval:
				continue
			var vmax: int = int(ch.get("vigor_max", 70))
			ch["vigor"] = mini(vmax, int(ch.get("vigor", 0)) + rec)
			var prog: int = int(ch.get("wound_heal_progress", 0))
			if w > 0:
				prog += 1
				if prog >= heal_q:
					w = maxi(0, w - 1)
					prog = 0
			ch["wounds"] = w
			ch["wound_heal_progress"] = prog
			ch["wounded"] = w > 0
			if w <= 0 and int(ch.get("vigor", 0)) >= vmax:
				ch["convalescing"] = false
				ch["wound_heal_progress"] = 0
			changed.append({"faction": fid, "character_id": str(ch.get("id", "")), "name": str(ch.get("name", "")), "wounds": w, "vigor": int(ch.get("vigor", 0)), "vigor_max": vmax})
	return changed


## Estado observable de un general (por defecto el gobernante de la facción).
func get_general_status(faction_id: String, character_id: String = "") -> Dictionary:
	_ensure_loaded()
	var ch: Dictionary = _find_character_dict(faction_id, character_id) if character_id != "" else _faction_ruler(faction_id)
	if ch.is_empty():
		return {}
	var w: int = int(ch.get("wounds", 0))
	return {
		"faction": faction_id,
		"character_id": str(ch.get("id", "")),
		"name": str(ch.get("name", "")),
		"wounds": w,
		"wounded": w > 0 or bool(ch.get("wounded", false)),
		"status": "wounded" if w > 0 else "healthy",
		"vigor": int(ch.get("vigor", 70)),
		"vigor_max": int(ch.get("vigor_max", 70)),
		"command": int(ch.get("command", 50)),
	}


func _faction_lost_units(battle: Dictionary, side: String) -> Dictionary:
	var total: int = 0
	var standing: int = 0
	for uv in _battle_units(battle):
		if typeof(uv) != TYPE_DICTIONARY:
			continue
		var u: Dictionary = uv
		if str(u.get("side", "")) != side:
			continue
		total += 1
		if bool(u.get("alive", true)) and not bool(u.get("retreated", false)):
			standing += 1
	return {"total": total, "standing": standing, "routed_out": total > 0 and standing == 0}


## Cierra generales al terminar la batalla: heridas deterministas (solo el
## bando perdedor; condición garantizada por bajas + tirada RNG persistida para
## el resto), actualiza el personaje en state.dynasty y rellena el informe.
## `ctx` es la batalla (N3) o un diccionario equivalente para N1/N2.
func _finalize_battle_generals(ctx: Dictionary, report: Dictionary, winner: String, atk_start: int, atk_rem: int, def_start: int, def_rem: int, routed_out: Dictionary, use_rng: bool = true) -> void:
	var gcfg: Dictionary = _cfg("battle.n3.general", {}) if typeof(_cfg("battle.n3.general", {})) == TYPE_DICTIONARY else {}
	var max_w: int = int(gcfg.get("wounds_max", 3))
	var base_chance: float = float(gcfg.get("wound_chance_base", 0.35))
	var loss_bonus: float = float(gcfg.get("wound_chance_loss_bonus", 0.25))
	var rout_bonus: float = float(gcfg.get("wound_chance_rout_bonus", 0.15))
	var loss_threshold: float = float(gcfg.get("wound_loss_threshold", 0.5))
	var guaranteed_fraction: float = float(gcfg.get("wound_guaranteed_loss_fraction", 0.6))
	var side_generals: Dictionary = ctx.get("side_generals", {}) if typeof(ctx.get("side_generals", {})) == TYPE_DICTIONARY else {}
	var generals: Dictionary = ctx.get("generals", {}) if typeof(ctx.get("generals", {})) == TYPE_DICTIONARY else {}
	var attacker: String = str(ctx.get("attacker", ""))
	var defender: String = str(ctx.get("defender", ""))
	var per_wound: float = float(gcfg.get("wound_stat_penalty_per_wound", 0.05))
	var wound_list: Array = []
	var roll_list: Array = []
	var atk_won: bool = winner == attacker
	for side in ["attacker", "defender"]:
		if (side == "attacker") == atk_won:
			continue
		var gen_v: Variant = side_generals.get(side, {})
		if typeof(gen_v) != TYPE_DICTIONARY or (gen_v as Dictionary).is_empty():
			continue
		var gen: Dictionary = gen_v
		var cid: String = str(gen.get("character_id", ""))
		if cid == "":
			continue
		var start_hp: int = atk_start if side == "attacker" else def_start
		var rem_hp: int = atk_rem if side == "attacker" else def_rem
		var loss_frac: float = clampf(float(maxi(0, start_hp - rem_hp)) / float(maxi(1, start_hp)), 0.0, 1.0)
		var faction: String = attacker if side == "attacker" else defender
		var rout_side: bool = bool(routed_out.get(side, false))
		# N3 usa tirada con el RNG persistido del jugador; N1/N2 son una regla
		# puramente determinista (sin consumir RNG: roll fijo 1.0 → solo la
		# condición garantizada por bajas puede herir al general perdedor).
		var roll: float = _roll(true, 0.0, 1.0) if use_rng else 1.0
		var chance: float = base_chance
		if loss_frac >= loss_threshold:
			chance += loss_bonus
		if rout_side:
			chance += rout_bonus
		chance = clampf(chance, 0.0, 1.0)
		var guaranteed: bool = loss_frac >= guaranteed_fraction
		var cur_wounds: int = int(gen.get("wounds", 0))
		var wound: bool = (guaranteed or roll < chance) and cur_wounds < max_w
		var roll_rec: Dictionary = {
			"side": side, "faction": faction, "general": str(gen.get("name", "")), "character_id": cid,
			"loss_fraction": _r4(loss_frac), "roll": _r4(roll), "chance": _r4(chance), "guaranteed": guaranteed,
			"routed_out": rout_side, "wounded": wound, "wounds_before": cur_wounds,
		}
		if wound:
			var applied: Dictionary = _apply_wound_to_general(faction, cid)
			if bool(applied.get("applied", false)):
				var nw: int = int(applied.get("wounds", cur_wounds + 1))
				var nv: int = int(applied.get("vigor", int(gen.get("vigor", 0))))
				var nvm: int = int(applied.get("vigor_max", int(gen.get("vigor_max", 70))))
				gen["wounds"] = nw
				gen["wounded"] = true
				gen["status"] = "wounded"
				gen["vigor"] = nv
				gen["vigor_max"] = nvm
				var mult2: float = 1.0 - per_wound * float(nw)
				var ce: float = float(gen.get("command", 50)) * mult2
				var se: float = float(gen.get("strength", 50)) * mult2
				var ie2: float = float(gen.get("intelligence", 50)) * mult2
				gen["command_effective"] = _r2(ce)
				gen["strength_effective"] = _r2(se)
				gen["intelligence_effective"] = _r2(ie2)
				var w2: Dictionary = gcfg.get("weights", {}) if typeof(gcfg.get("weights", {})) == TYPE_DICTIONARY else {}
				gen["rating_after"] = _r2(float(w2.get("command", 0.5)) * ce + float(w2.get("strength", 0.25)) * se + float(w2.get("intelligence", 0.25)) * ie2)
				wound_list.append({"side": side, "faction": faction, "general": str(gen.get("name", "")), "character_id": cid, "wounds": nw, "vigor": nv, "vigor_max": nvm, "status": "wounded"})
				roll_rec["wounds_after"] = nw
				roll_rec["vigor_after"] = nv
				_emit(ctx, "general_wounded", {"side": side, "faction": faction, "general": str(gen.get("name", "")), "character_id": cid, "wounds": nw, "vigor": nv, "vigor_max": nvm, "status": "wounded"}, 0.0)
				var garr: Variant = generals.get(side, [])
				if typeof(garr) == TYPE_ARRAY:
					for gv in (garr as Array):
						if typeof(gv) == TYPE_DICTIONARY and str((gv as Dictionary).get("character_id", "")) == cid:
							(gv as Dictionary)["wounds"] = nw
							(gv as Dictionary)["wounded"] = true
							(gv as Dictionary)["status"] = "wounded"
							(gv as Dictionary)["vigor"] = nv
							(gv as Dictionary)["vigor_max"] = nvm
							(gv as Dictionary)["command_effective"] = gen["command_effective"]
							(gv as Dictionary)["strength_effective"] = gen["strength_effective"]
							(gv as Dictionary)["intelligence_effective"] = gen["intelligence_effective"]
							(gv as Dictionary)["rating_after"] = gen["rating_after"]
		else:
			roll_rec["wounds_after"] = cur_wounds
		roll_list.append(roll_rec)
	report["wounds"] = wound_list
	report["general_rolls"] = roll_list
	report["generals"] = generals.duplicate(true)
	report["side_generals"] = side_generals.duplicate(true)


# ---------------------------------------------------------------------------
# Movimiento continuo: aceleración/desaceleración, colisión, deslizamiento
# ---------------------------------------------------------------------------

## Un tick de movimiento con colisión: clamp frontal contra enemigo, empuje
## fuera de cuerpos enemigos y deslizamiento en ejes contra obstáculos de nav.
func _resolve_step(battle: Dictionary, u: Dictionary, from_cx: float, from_cy: float, to_cx: float, to_cy: float, opts: Dictionary) -> Dictionary:
	var cols: float = float(_battle_cols(battle))
	var rows: float = float(_battle_rows(battle))
	var margin: float = _cfg_float("battle.n3.movement.field_margin_cells", 0.04)
	var ncx: float = clampf(to_cx, margin, cols - margin)
	var ncy: float = clampf(to_cy, margin, rows - margin)
	var front_blocked: bool = false
	var blocker: int = -1
	var obstacle: bool = false
	# 1) bloqueo frontal (contacto): no se avanza más allá de contact_gap del enemigo
	if not bool(opts.get("retreat", false)) and not bool(opts.get("ignore_front", false)):
		var bi: int = _front_blocker(battle, u)
		if bi >= 0:
			var units: Array = _battle_units(battle)
			var bunit: Dictionary = units[bi] if bi < units.size() else {}
			if not bunit.is_empty():
				var fdir: float = _forward_dir(u)
				var b_cx: float = float(bunit.get("x", 0.5)) * cols
				var contact: float = _cfg_float("battle.n3.combat.contact_gap_cells", 0.62)
				var max_c: float = b_cx - fdir * contact
				if fdir * (ncx - max_c) > 0.0:
					front_blocked = true
					blocker = bi
					if fdir * (from_cx - max_c) <= 0.0:
						ncx = max_c
					else:
						ncx = from_cx
	# 2) separación de cuerpos enemigos (no atravesar al rival)
	var body_sep: float = _cfg_float("battle.n3.movement.body_sep_cells", 0.5)
	var units2: Array = _battle_units(battle)
	for k in range(units2.size()):
		if typeof(units2[k]) != TYPE_DICTIONARY:
			continue
		var o: Dictionary = units2[k]
		if int(o.get("idx", -1)) == int(u.get("idx", -2)):
			continue
		if not bool(o.get("alive", true)) or bool(o.get("retreated", false)) or str(o.get("side", "")) == str(u.get("side", "")):
			continue
		var ox: float = float(o.get("x", 0.5)) * cols
		var oy: float = float(o.get("y", 0.5)) * rows
		var ddx: float = ncx - ox
		var ddy: float = ncy - oy
		var dd: float = sqrt(ddx * ddx + ddy * ddy)
		if dd < body_sep:
			if dd > 0.0001:
				var push: float = body_sep - dd
				ncx = clampf(ncx + (ddx / dd) * push, margin, cols - margin)
				ncy = clampf(ncy + (ddy / dd) * push, margin, rows - margin)
			else:
				ncx = from_cx
				ncy = from_cy
			obstacle = true
	# 3) obstáculos de navegación con deslizamiento en un eje
	if not _pos_free(battle, ncx, ncy):
		obstacle = true
		if _pos_free(battle, ncx, from_cy):
			ncy = from_cy
		elif _pos_free(battle, from_cx, ncy):
			ncx = from_cx
		else:
			ncx = from_cx
			ncy = from_cy
	return {"x": ncx, "y": ncy, "front_blocked": front_blocked, "blocker": blocker, "obstacle": obstacle}


## Simula un desplazamiento continuo por `waypoints` (Vector2 normalizados) con
## aceleración/desaceleración, presupuesto en celdas y colisiones. Escribe en `u`:
## x,y,prev_x,prev_y,move_track,move_duration,speed/vx/vy,facing,move_path...
func _simulate_path(battle: Dictionary, u: Dictionary, waypoints: Array, budget_cells: float, opts: Dictionary) -> Dictionary:
	var cols: int = _battle_cols(battle)
	var rows: int = _battle_rows(battle)
	var cols_f: float = float(cols)
	var rows_f: float = float(rows)
	var start_x: float = clampf(float(u.get("x", 0.5)), 0.0, 1.0)
	var start_y: float = clampf(float(u.get("y", 0.5)), 0.0, 1.0)
	var cx: float = start_x * cols_f
	var cy: float = start_y * rows_f
	var vmax: float = float(u.get("speed_max", u.get("speed", 1.7)))
	var acc: float = float(u.get("accel", _cfg_float("battle.n3.movement.accel", 4.0)))
	var dec: float = float(u.get("decel", _cfg_float("battle.n3.movement.decel", 5.0)))
	var dt: float = maxf(0.01, _cfg_float("battle.n3.movement.tick", 0.05))
	var max_ticks: int = maxi(8, int(_cfg_float("battle.n3.movement.max_ticks", 240)))
	var speed: float = 0.0
	var traveled: float = 0.0
	var t: float = 0.0
	var track: Array = [[0.0, _r4(start_x), _r4(start_y)]]
	var wp_i: int = 0
	var blocked_front: bool = false
	var blocker_idx: int = -1
	var blocked_obstacle: bool = false
	var stuck: int = 0
	var last_dirx: float = 0.0
	var last_diry: float = 0.0
	var guard: int = 0
	var budget: float = maxf(0.001, budget_cells)
	while wp_i < waypoints.size() and guard < max_ticks:
		guard += 1
		var wv: Vector2 = waypoints[wp_i]
		var tx: float = float(wv.x) * cols_f
		var ty: float = float(wv.y) * rows_f
		var dx: float = tx - cx
		var dy: float = ty - cy
		var dist: float = sqrt(dx * dx + dy * dy)
		if dist < 0.015:
			wp_i += 1
			continue
		var dirx: float = dx / dist
		var diry: float = dy / dist
		last_dirx = dirx
		last_diry = diry
		var remaining_budget: float = budget - traveled
		if remaining_budget <= 0.0001:
			break
		var step_dist: float = minf(dist, remaining_budget)
		var v_stop: float = sqrt(maxf(0.0, 2.0 * dec * maxf(0.0, step_dist - 0.02)))
		var desired: float = minf(vmax, v_stop)
		if speed < desired:
			speed = minf(desired, speed + acc * dt)
		else:
			speed = maxf(desired, speed - dec * dt)
			# No ir más rápido que la curva de frenado ideal + 1 tick de decel:
			# garantiza llegar al waypoint con un último paso pequeño (desacelera
			# de forma suave en vez de "clavar" el último tramo).
			speed = minf(speed, desired + dec * dt)
		var move: float = minf(speed * dt, step_dist)
		if move <= 0.00001:
			break
		var res: Dictionary = _resolve_step(battle, u, cx, cy, cx + dirx * move, cy + diry * move, opts)
		var ncx: float = float(res.get("x", cx))
		var ncy: float = float(res.get("y", cy))
		var actual: float = sqrt((ncx - cx) * (ncx - cx) + (ncy - cy) * (ncy - cy))
		if bool(res.get("front_blocked", false)):
			blocked_front = true
			blocker_idx = int(res.get("blocker", -1))
		if bool(res.get("obstacle", false)) and actual < move * 0.5:
			blocked_obstacle = true
		if actual <= 0.0003:
			stuck += 1
			t += dt
			if stuck >= 3:
				break
			continue
		stuck = 0
		traveled += actual
		cx = ncx
		cy = ncy
		if bool(opts.get("separate", true)):
			u["x"] = clampf(cx / cols_f, 0.0, 1.0)
			u["y"] = clampf(cy / rows_f, 0.0, 1.0)
			_soft_separate_pass(battle)
			cx = float(u.get("x", 0.5)) * cols_f
			cy = float(u.get("y", 0.5)) * rows_f
		t += dt
		track.append([_r2(t), _r4(cx / cols_f), _r4(cy / rows_f)])
		var rem: float = sqrt((tx - cx) * (tx - cx) + (ty - cy) * (ty - cy))
		if rem < 0.02:
			wp_i += 1
		if traveled >= budget - 0.001:
			break
	# Si se alcanzó el último waypoint sin bloqueo, ajustar exactamente a él
	# (si el punto está libre y no solapa a otro batallón; evita derivas de 0.02).
	if wp_i >= waypoints.size() and not blocked_front and not waypoints.is_empty():
		var last_wp: Vector2 = waypoints[waypoints.size() - 1]
		var lcx: float = float(last_wp.x) * cols_f
		var lcy: float = float(last_wp.y) * rows_f
		if _pos_free(battle, lcx, lcy) and not _overlaps_other(battle, u, lcx, lcy):
			var snap_dist: float = sqrt((lcx - cx) * (lcx - cx) + (lcy - cy) * (lcy - cy))
			if snap_dist > 0.001:
				# Muestra final del ajuste (paso residual pequeño): el track conserva
				# la desaceleración real en vez de "clavar" el último tramo.
				cx = lcx
				cy = lcy
				t += dt
				track.append([_r2(t), _r4(cx / cols_f), _r4(cy / rows_f)])
	var end_x: float = clampf(cx / cols_f, 0.0, 1.0)
	var end_y: float = clampf(cy / rows_f, 0.0, 1.0)
	var moved: bool = sqrt((cx - start_x * cols_f) * (cx - start_x * cols_f) + (cy - start_y * rows_f) * (cy - start_y * rows_f)) > 0.001
	u["prev_x"] = _r4(start_x)
	u["prev_y"] = _r4(start_y)
	u["x"] = _r4(end_x)
	u["y"] = _r4(end_y)
	_sync_cell(u, cols, rows, battle)
	u["move_track"] = track
	u["move_duration"] = _r2(t)
	var wp_out: Array = []
	for wv2 in waypoints:
		wp_out.append([_r4((wv2 as Vector2).x), _r4((wv2 as Vector2).y)])
	u["move_path"] = wp_out
	u["vx"] = _r4(last_dirx * speed / cols_f)
	u["vy"] = _r4(last_diry * speed / rows_f)
	u["move_reached"] = wp_i >= waypoints.size()
	u["move_blocked_front"] = blocked_front
	u["move_blocked_by"] = blocker_idx
	u["move_blocked_obstacle"] = blocked_obstacle
	# orientación: mira al enemigo más cercano si está cerca; si no, al sentido del movimiento
	if not _update_facing_from_enemies(battle, u):
		if absf(last_dirx) > 0.05:
			u["facing"] = "E" if last_dirx > 0.0 else "W"
			u["dir_x"] = 1 if last_dirx > 0.0 else -1
	return {
		"moved": moved, "reached": wp_i >= waypoints.size(), "duration": _r2(t),
		"track": track, "from": [start_x, start_y], "to": [end_x, end_y],
		"blocked_front": blocked_front, "blocked_by": blocker_idx, "blocked_obstacle": blocked_obstacle,
		"traveled": _r2(traveled),
	}


func _update_facing_from_enemies(battle: Dictionary, u: Dictionary) -> bool:
	var cols: int = _battle_cols(battle)
	var rows: int = _battle_rows(battle)
	var units: Array = _battle_units(battle)
	var best: int = -1
	var best_d: float = 2.2
	for i in range(units.size()):
		if typeof(units[i]) != TYPE_DICTIONARY:
			continue
		var o: Dictionary = units[i]
		if not bool(o.get("alive", true)) or bool(o.get("retreated", false)) or str(o.get("side", "")) == str(u.get("side", "")):
			continue
		var d: float = _unit_dist_cells(battle, u, o)
		if d < best_d:
			best_d = d
			best = i
	if best < 0:
		return false
	var o2: Dictionary = units[best]
	var dx: float = (float(o2.get("x", 0.5)) - float(u.get("x", 0.5))) * float(cols)
	if absf(dx) < 0.05:
		return false
	u["facing"] = "E" if dx > 0.0 else "W"
	u["dir_x"] = 1 if dx > 0.0 else -1
	return true


func _emit_move_event(battle: Dictionary, u: Dictionary, sim: Dictionary, reason: String, t0: float) -> void:
	_emit(battle, "move", {
		"unit": int(u.get("idx", -1)), "side": str(u.get("side", "")),
		"from": [(sim.get("from", [0.5, 0.5]) as Array)[0], (sim.get("from", [0.5, 0.5]) as Array)[1]],
		"to": [float(u.get("x", 0.5)), float(u.get("y", 0.5))],
		"duration": float(sim.get("duration", 0.0)),
		"track": sim.get("track", []),
		"reason": reason,
		"blocked": bool(sim.get("blocked_front", false)) or bool(sim.get("blocked_obstacle", false)),
		"blocked_by": int(sim.get("blocked_by", -1)),
	}, t0)


## Siguiente celda de un avance de 1 paso legacy (BFS 4-vecino por terreno
## pasable; los enemigos no bloquean el plan, pero no se pisa su celda).
## Devuelve [col,row] o [] si no hay paso / ya está en el borde.
func _advance_step_target(battle: Dictionary, u: Dictionary, forward: bool) -> Array:
	var cols: int = _battle_cols(battle)
	var rows: int = _battle_rows(battle)
	var side: String = str(u.get("side", ""))
	var goal_col: int = (cols - 1) if ((side == "attacker") == forward) else 0
	var sc: int = clampi(int(u.get("col", 0)), 0, cols - 1)
	var sr: int = clampi(int(u.get("row", 0)), 0, rows - 1)
	if sc == goal_col:
		return []
	var units: Array = _battle_units(battle)
	var enemy_cells: Dictionary = {}
	for ov in units:
		if typeof(ov) != TYPE_DICTIONARY:
			continue
		var o: Dictionary = ov
		if str(o.get("side", "")) == side:
			continue
		if not bool(o.get("alive", true)) or bool(o.get("retreated", false)):
			continue
		enemy_cells["%d,%d" % [int(o.get("col", -1)), int(o.get("row", -1))]] = true
	var dc: int = 1 if forward else -1
	if side == "defender":
		dc = -dc
	var dirs: Array = [[dc, 0], [0, -1], [0, 1], [-dc, 0]]
	var start_key: String = "%d,%d" % [sc, sr]
	var queue: Array = [[sc, sr]]
	var parent: Dictionary = {start_key: ""}
	var found_key: String = ""
	var guard: int = 0
	while not queue.is_empty() and guard < 1024:
		guard += 1
		var cur: Array = queue.pop_front()
		var cc: int = int(cur[0])
		var cr: int = int(cur[1])
		var ckey: String = "%d,%d" % [cc, cr]
		if ckey != start_key and cc == goal_col:
			found_key = ckey
			break
		for d_v in dirs:
			var nc: int = cc + int((d_v as Array)[0])
			var nr: int = cr + int((d_v as Array)[1])
			if nc < 0 or nc >= cols or nr < 0 or nr >= rows:
				continue
			var nkey: String = "%d,%d" % [nc, nr]
			if parent.has(nkey):
				continue
			var tile: Dictionary = _tile_at(battle, nc, nr)
			if tile.is_empty() or not bool(tile.get("passable", true)):
				continue
			parent[nkey] = ckey
			queue.append([nc, nr])
	if found_key == "":
		return []
	var node: String = found_key
	while str(parent[node]) != start_key:
		node = str(parent[node])
	var parts: PackedStringArray = node.split(",")
	var step_cell: int = int(parts[0])
	var step_row: int = int(parts[1])
	if enemy_cells.has("%d,%d" % [step_cell, step_row]):
		return []
	return [step_cell, step_row]


## Utilidad de QA/IA: mueve `u` (por índice) a un punto normalizado con la
## misma lógica que `tactical_move_to`, permitiendo elegir el bando (`actor`).
func _move_unit_free(battle: Dictionary, unit_index: int, x: float, y: float, actor: String = "", opts: Dictionary = {}) -> Dictionary:
	_ensure_loaded()
	if bool(battle.get("finished", false)):
		return {"ok": false, "reason": "no_battle"}
	var units: Array = _battle_units(battle)
	if unit_index < 0 or unit_index >= units.size() or typeof(units[unit_index]) != TYPE_DICTIONARY:
		return {"ok": false, "reason": "invalid_target"}
	var u: Dictionary = units[unit_index]
	if not bool(u.get("alive", true)) or bool(u.get("retreated", false)):
		return {"ok": false, "reason": "unit_cannot_act"}
	if actor != "" and str(u.get("side", "")) != actor:
		return {"ok": false, "reason": "unit_cannot_act"}
	if bool(u.get("acted", false)) and not bool(opts.get("ignore_acted", false)):
		return {"ok": false, "reason": "unit_cannot_act"}
	if bool(u.get("retreating", false)) or bool(u.get("routed", false)):
		return {"ok": false, "reason": "unit_retreating"}
	var cols: int = _battle_cols(battle)
	var rows: int = _battle_rows(battle)
	var tx: float = clampf(x, 0.02, 0.98)
	var ty: float = clampf(y, 0.02, 0.98)
	var t0: float = float(opts.get("t0", 0.0))
	var reason: String = str(opts.get("reason", "move"))
	var path_info: Dictionary = _build_world_path(battle, float(u.get("x", 0.5)), float(u.get("y", 0.5)), tx, ty)
	if bool(path_info.get("blocked", false)) or (path_info.get("waypoints", []) as Array).is_empty():
		return {"ok": false, "reason": "blocked", "events": _phase_events(battle)}
	var waypoints: Array = path_info.get("waypoints", [])
	# longitud del camino en celdas
	var path_len: float = 0.0
	var prev_c: Vector2 = Vector2(float(u.get("x", 0.5)) * cols, float(u.get("y", 0.5)) * rows)
	for wv in waypoints:
		var wc: Vector2 = Vector2((wv as Vector2).x * float(cols), (wv as Vector2).y * float(rows))
		path_len += prev_c.distance_to(wc)
		prev_c = wc
	var budget: float = minf(path_len + 0.01, float(opts.get("budget_cells", _unit_move_budget_cells(u))))
	var sim: Dictionary = _simulate_path(battle, u, waypoints, budget, {"reason": reason, "phase_t": t0, "retreat": bool(opts.get("retreat", false)), "separate": not bool(opts.get("separate", false))})
	var moved: bool = bool(sim.get("moved", false))
	var blocked_front: bool = bool(sim.get("blocked_front", false))
	var ok: bool = moved or bool(sim.get("blocked_obstacle", false))
	if not moved and blocked_front:
		# En contacto: no avanza; no consume la acción.
		_emit(battle, "blocked", {"unit": unit_index, "by": int(sim.get("blocked_by", -1)), "reason": "front", "x": float(u.get("x", 0.5)), "y": float(u.get("y", 0.5))}, t0)
		u["state"] = "blocked"
		u["anim"] = "idle"
		return {"ok": false, "reason": "blocked", "blocked": true, "events": _phase_events(battle)}
	if not ok:
		return {"ok": false, "reason": "blocked", "events": _phase_events(battle)}
	_emit_move_event(battle, u, sim, reason, t0)
	if blocked_front:
		_emit(battle, "blocked", {"unit": unit_index, "by": int(sim.get("blocked_by", -1)), "reason": "front", "x": float(u.get("x", 0.5)), "y": float(u.get("y", 0.5))}, t0 + float(sim.get("duration", 0.0)))
	if not bool(opts.get("no_action", false)):
		u["moved"] = true
		u["acted"] = true
	if bool(u.get("retreating", false)) or bool(u.get("routed", false)):
		u["state"] = "retreating"
		u["anim"] = "march"
	else:
		u["state"] = "idle"
		u["anim"] = "idle"
	if not bool(opts.get("no_log", false)):
		(battle["log"] as Array).append(text("battles.log_advance", {"round": int(battle.get("round", 1)), "unit": get_unit_name(str(u.get("unit_id", ""))), "col": int(u.get("col", 0)), "row": int(u.get("row", 0))}))
	return {"ok": true, "reason": "ok", "moved": moved, "reached": bool(sim.get("reached", false)), "blocked": blocked_front, "duration": float(sim.get("duration", 0.0)), "events": _phase_events(battle)}


func _unit_move_budget_cells(u: Dictionary) -> float:
	var bmap: Variant = _cfg("battle.n3.movement.move_budget_cells", {})
	var utype: String = str(u.get("unit_type", "infantry"))
	if typeof(bmap) == TYPE_DICTIONARY and (bmap as Dictionary).has(utype):
		return float((bmap as Dictionary)[utype])
	return 1.8


## Movimiento libre del jugador (o de `actor` para QA/IA) a un punto
## normalizado: A* por la navegación, 8 direcciones, aceleración y presupuesto.
func tactical_move_to(unit_index: int, x: float, y: float, actor: String = "attacker") -> Dictionary:
	_ensure_loaded()
	var m: Dictionary = _mil()
	var battle_value: Variant = m.get("battle", {})
	if typeof(battle_value) != TYPE_DICTIONARY or (battle_value as Dictionary).is_empty():
		return {"ok": false, "reason": "no_battle"}
	var battle: Dictionary = battle_value
	if bool(battle.get("finished", false)):
		return {"ok": false, "reason": "no_battle"}
	var units: Array = _battle_units(battle)
	if unit_index < 0 or unit_index >= units.size() or typeof(units[unit_index]) != TYPE_DICTIONARY:
		return {"ok": false, "reason": "invalid_target"}
	var u: Dictionary = units[unit_index]
	if not bool(u.get("alive", true)) or bool(u.get("retreated", false)) or str(u.get("side", "")) != actor or bool(u.get("acted", false)):
		return {"ok": false, "reason": "unit_cannot_act"}
	if bool(u.get("retreating", false)) or bool(u.get("routed", false)):
		return {"ok": false, "reason": "unit_cannot_act"}
	_begin_phase(battle)
	var res: Dictionary = _move_unit_free(battle, unit_index, x, y, actor, {"reason": "move", "t0": 0.0})
	if not bool(res.get("ok", false)):
		return res
	# ¿victoria?
	var winner: String = _tactical_winner(battle)
	if winner != "":
		battle["winner"] = winner
		var report: Dictionary = _finish_tactical(battle)
		res["finished"] = true
		res["winner"] = winner
		res["result"] = report
		res["events"] = _phase_events(battle)
		return res
	res["finished"] = false
	return res


# ---------------------------------------------------------------------------
# Combate: melee/ranged/persecución, bajas de miembros, moral y rout
# ---------------------------------------------------------------------------

func _hit_direction(battle: Dictionary, attacker_unit: Dictionary, target_unit: Dictionary) -> String:
	var cols: float = float(_battle_cols(battle))
	var rows: float = float(_battle_rows(battle))
	var dx: float = (float(attacker_unit.get("x", 0.5)) - float(target_unit.get("x", 0.5))) * cols
	var dy: float = (float(attacker_unit.get("y", 0.5)) - float(target_unit.get("y", 0.5))) * rows
	var t_forward: float = _forward_dir(target_unit)
	var fwd: float = dx * t_forward
	if fwd < -0.30:
		return "rear"
	if absf(dy) > 0.5:
		return "flank"
	return "front"


## Ataque táctico (melee con acercamiento a contacto, a distancia o
## persecución). Devuelve el resultado del impacto. Aplica bajas a `members`
## (salud del batallón), hp espejo, moral, rout/muerte y emite eventos.
func _tactical_attack(battle: Dictionary, attacker_unit: Dictionary, target_unit: Dictionary, opts: Dictionary = {}) -> Dictionary:
	var att_def: Dictionary = get_unit(str(attacker_unit.get("unit_id", "")))
	var tgt_def: Dictionary = get_unit(str(target_unit.get("unit_id", "")))
	if att_def.is_empty() or tgt_def.is_empty():
		return {"damage": 0}
	if not bool(attacker_unit.get("alive", true)) or bool(attacker_unit.get("retreated", false)):
		return {"damage": 0}
	if not bool(target_unit.get("alive", true)) or bool(target_unit.get("retreated", false)):
		return {"damage": 0}
	var cols: int = _battle_cols(battle)
	var rows: int = _battle_rows(battle)
	var cols_f: float = float(cols)
	var rows_f: float = float(rows)
	var aidx: int = int(attacker_unit.get("idx", -1))
	var tidx: int = int(target_unit.get("idx", -1))
	var side_a: String = str(attacker_unit.get("side", ""))
	var t0: float = float(opts.get("phase_t", 0.0))
	var kind: String = "melee"
	var is_pursuit: bool = bool(opts.get("pursuit", false))
	var is_ranged: bool = bool(opts.get("ranged", false))
	if is_pursuit:
		kind = "pursuit"
	elif is_ranged:
		kind = "ranged"
	var attack_t: float = t0
	var close_dur: float = 0.0
	# 1) Acercamiento en melee hasta contacto (queda en contacto con el rival)
	if kind == "melee":
		var dist_pre: float = _unit_dist_cells(battle, attacker_unit, target_unit)
		var contact: float = _cfg_float("battle.n3.combat.contact_gap_cells", 0.62)
		if dist_pre > contact + 0.03:
			var tc: Vector2 = Vector2(float(target_unit.get("x", 0.5)) * cols_f, float(target_unit.get("y", 0.5)) * rows_f)
			var ac: Vector2 = Vector2(float(attacker_unit.get("x", 0.5)) * cols_f, float(attacker_unit.get("y", 0.5)) * rows_f)
			var dirv: Vector2 = tc - ac
			if dirv.length() > 0.0001:
				dirv = dirv.normalized()
				var contact_c: Vector2 = tc - dirv * contact
				var sim_close: Dictionary = _simulate_path(battle, attacker_unit, [Vector2(clampf(contact_c.x / cols_f, 0.0, 1.0), clampf(contact_c.y / rows_f, 0.0, 1.0))], 99.0, {"reason": "attack", "ignore_front": true, "phase_t": t0, "separate": false})
				close_dur = float(sim_close.get("duration", 0.0))
		attacker_unit["state"] = "attack"
		attacker_unit["anim"] = "attack"
		attacker_unit["anim_seq"] = int(attacker_unit.get("anim_seq", 0)) + 1
		_emit(battle, "melee", {"attacker": aidx, "target": tidx, "from": [float(attacker_unit.get("x", 0.5)), float(attacker_unit.get("y", 0.5))], "to": [float(target_unit.get("x", 0.5)), float(target_unit.get("y", 0.5))], "duration": 0.35, "side": side_a}, t0)
		attack_t = t0 + close_dur + 0.15
	elif kind == "ranged":
		attacker_unit["state"] = "attack"
		attacker_unit["anim"] = "attack"
		attacker_unit["anim_seq"] = int(attacker_unit.get("anim_seq", 0)) + 1
		var travel: float = 0.6
		_emit(battle, "volley", {"attacker": aidx, "target": tidx, "from": [float(attacker_unit.get("x", 0.5)), float(attacker_unit.get("y", 0.5))], "to": [float(target_unit.get("x", 0.5)), float(target_unit.get("y", 0.5))], "travel": travel, "side": side_a}, t0)
		attack_t = t0 + travel
	# 2) Cálculo de daño (fórmula legacy R3/R5 + calidad de general R6 + modificadores)
	var roll_min: float = _cfg_float("battle.n3.roll_min", 0.85)
	var roll_max: float = _cfg_float("battle.n3.roll_max", 1.15)
	var roll: float = _roll(true, roll_min, roll_max)
	var hp_ratio: float = float(attacker_unit.get("hp", 0)) / maxf(1.0, float(attacker_unit.get("hp_max", 1)))
	# R7 §7: el entrenamiento por encima de la base del tipo aumenta el daño
	# (mismo bonus que el poder N1/N2; 1.0 en valores base).
	var training_base_f: float = float(_unit_def_training(att_def))
	var training_now_f: float = float(_unit_training_value(attacker_unit, att_def))
	var training_mult: float = 1.0 + clampf(maxf(0.0, training_now_f - training_base_f) * _cfg_float("training.power_per_point", 0.004), 0.0, _cfg_float("training.max_bonus", 0.20))
	var base: float = float(att_def.get("attack", 1)) * (_cfg_float("battle.n3.damage_base", 3.0) + _cfg_float("battle.n3.damage_hp_scale", 2.0) * hp_ratio) * roll * training_mult
	var tile_defense: int = _tactical_tile_defense(battle, target_unit)
	var def_factor: float = 1.0 + float(tgt_def.get("defense", 1)) * _cfg_float("battle.n3.defense_scale", 0.05) + float(tile_defense) * _cfg_float("battle.n3.terrain_defense_scale", 0.15)
	var hold_bonus: float = _cfg_float("battle.n3.hold_bonus", 0.20)
	var q_bonus: float = _quality_bonus_for_side(battle, side_a)
	var mult: float = 1.0
	# R7 §7: consumo de flechas en voleas N3 y penalización sin munición.
	var ammo_before: int = 0
	var ammo_after: int = 0
	var no_ammo: bool = false
	var dir: String = _hit_direction(battle, attacker_unit, target_unit)
	if kind == "ranged":
		def_factor += hold_bonus if bool(target_unit.get("holding", false)) else 0.0
		mult = _cfg_float("battle.n3.combat.ranged_damage_mult", 0.9)
		if _unit_is_ammo_type(att_def):
			ammo_before = _unit_ammo_value(attacker_unit, att_def)
			ammo_after = ammo_before
			if ammo_before <= 0:
				no_ammo = true
			else:
				ammo_after = maxi(0, ammo_before - _cfg_int("armory.arrows_per_volley_n3", 5))
			attacker_unit["ammo"] = ammo_after
			if no_ammo:
				mult *= _cfg_float("armory.no_ammo_penalty", 0.5)
	elif kind == "pursuit":
		dir = "rear"
		def_factor = 1.0 + float(tgt_def.get("defense", 1)) * _cfg_float("battle.n3.defense_scale", 0.05) * _cfg_float("battle.n3.combat.pursuit_defense_mult", 0.5)
		mult = _cfg_float("battle.n3.combat.rear_damage_mult", 1.5)
	else:
		if dir == "front" and bool(target_unit.get("holding", false)):
			def_factor += hold_bonus
	var dmg_hp: int = maxi(1, int(roundf(base / maxf(0.1, def_factor) * (1.0 + q_bonus) * mult)))
	# 3) Bajas de miembros (members = salud del batallón; hp espejo legacy)
	var hp_before: int = int(target_unit.get("hp", 0))
	var members_before: int = int(target_unit.get("members", 0))
	var members_max: int = maxi(1, int(target_unit.get("members_max", _members_max())))
	var hp_max: int = maxi(1, int(target_unit.get("hp_max", 100)))
	var requested: int = maxi(1, int(roundf(float(dmg_hp) * float(members_max) / float(hp_max))))
	var members_lost: int = mini(members_before, requested)
	var members_after: int = clampi(members_before - members_lost, 0, members_max)
	target_unit["members"] = members_after
	if members_after <= 0:
		target_unit["hp"] = 0
	else:
		target_unit["hp"] = maxi(1, int(roundf(float(members_after) * float(hp_max) / float(members_max))))
	var hp_after: int = int(target_unit.get("hp", 0))
	# 4) Moral y rout
	var morale_before: int = int(target_unit.get("morale", 70))
	var morale_drop: int = int(roundf(25.0 * float(members_lost) / float(members_max) * _cfg_float("battle.n3.combat.morale_damage_mult", 2.0)))
	var extra_morale: int = 0
	if kind == "pursuit":
		extra_morale = _cfg_int("battle.n3.retreat.pursuit_morale_penalty", 5)
	elif dir == "rear":
		extra_morale = _cfg_int("battle.n3.retreat.pursuit_morale_penalty", 5)
	elif dir == "flank":
		extra_morale = 3
	var morale_min: int = _cfg_int("morale.min", 10)
	target_unit["morale"] = maxi(morale_min, maxi(0, morale_before - morale_drop - extra_morale))
	var morale_after: int = int(target_unit.get("morale", 70))
	var killed: bool = members_after <= 0
	if killed:
		target_unit["alive"] = false
		target_unit["state"] = "dead"
		target_unit["anim"] = "death"
		target_unit["anim_seq"] = int(target_unit.get("anim_seq", 0)) + 1
		target_unit["holding"] = false
		target_unit["retreating"] = false
		target_unit["routed"] = false
	else:
		target_unit["state"] = "impact"
		target_unit["anim"] = "impact"
		target_unit["anim_seq"] = int(target_unit.get("anim_seq", 0)) + 1
		var rout_morale: int = _cfg_int("battle.n3.combat.rout_morale", 30)
		if morale_after <= rout_morale and not bool(target_unit.get("retreating", false)):
			target_unit["routed"] = true
			target_unit["retreating"] = true
			target_unit["retreat_penalty_applied"] = true
			target_unit["retreat_start_dist"] = maxf(0.001, _dist_to_exit_cells(battle, target_unit))
			_emit(battle, "rout", {"unit": tidx, "side": str(target_unit.get("side", "")), "morale": morale_after, "x": float(target_unit.get("x", 0.5)), "y": float(target_unit.get("y", 0.5))}, attack_t)
	# 5) Eventos de impacto y muerte + last_hit
	var hit_data: Dictionary = {
		"attacker": aidx, "attacker_side": side_a, "target": tidx, "kind": kind, "dir": dir,
		"damage": dmg_hp, "members_before": members_before, "members_after": members_after, "members_lost": members_lost,
		"hp_before": hp_before, "hp_after": hp_after, "morale_before": morale_before, "morale_after": morale_after,
		"x": float(target_unit.get("x", 0.5)), "y": float(target_unit.get("y", 0.5)),
		"quality_bonus": _r4(q_bonus), "roll": _r4(roll),
		"training_mult": _r4(training_mult), "ammo_before": ammo_before, "ammo_after": ammo_after, "no_ammo": no_ammo,
	}
	_emit(battle, "hit", hit_data, attack_t)
	if killed:
		_emit(battle, "death", {"unit": tidx, "x": float(target_unit.get("x", 0.5)), "y": float(target_unit.get("y", 0.5)), "duration": 0.8}, attack_t + 0.05)
	target_unit["last_hit"] = {
		"round": int(battle.get("round", 1)), "phase": int(battle.get("phase_seq", 0)), "t": _r2(attack_t),
		"kind": kind, "dir": dir, "damage": dmg_hp, "members_before": members_before, "members_after": members_after,
		"members_lost": members_lost, "hp_before": hp_before, "hp_after": hp_after,
		"morale_before": morale_before, "morale_after": morale_after, "attacker": aidx, "attacker_side": side_a,
	}
	target_unit["hit_count"] = int(target_unit.get("hit_count", 0)) + 1
	target_unit["members_lost_total"] = int(target_unit.get("members_lost_total", 0)) + members_lost
	# 6) Crónica legible (claves de texto existentes)
	var unit_name: String = get_unit_name(str(attacker_unit.get("unit_id", "")))
	var target_name: String = get_unit_name(str(target_unit.get("unit_id", "")))
	(battle["log"] as Array).append(text("battles.log_attack", {"round": int(battle.get("round", 1)), "unit": unit_name, "target": target_name, "damage": members_lost}))
	if killed:
		(battle["log"] as Array).append(text("battles.log_death", {"unit": target_name}))
	return {"damage": dmg_hp, "members_lost": members_lost, "members_before": members_before, "members_after": members_after, "killed": killed, "kind": kind, "dir": dir, "t": _r2(attack_t), "quality_bonus": _r4(q_bonus)}


# ---------------------------------------------------------------------------
# Retirada: huida al borde propio, captura/persecución, escape y prestigio
# ---------------------------------------------------------------------------

func _dist_to_exit_cells(battle: Dictionary, u: Dictionary) -> float:
	var cols: float = float(_battle_cols(battle))
	var cx: float = float(u.get("x", 0.5)) * cols
	return cx if str(u.get("side", "")) == "attacker" else cols - cx


func _at_exit(battle: Dictionary, u: Dictionary) -> bool:
	return _dist_to_exit_cells(battle, u) <= _cfg_float("battle.n3.retreat.exit_margin_cells", 0.12)


func _exit_point(battle: Dictionary, u: Dictionary) -> Vector2:
	var cols: float = float(_battle_cols(battle))
	var rows: float = float(_battle_rows(battle))
	var ex: float = 0.05 / cols
	if str(u.get("side", "")) == "defender":
		ex = 1.0 - 0.05 / cols
	var ey: float = clampf(float(u.get("y", 0.5)), 0.06 / rows, 1.0 - 0.06 / rows)
	return Vector2(ex, ey)


func _fail_retreat(battle: Dictionary, unit_index: int, reason: String, by: int, t: float) -> void:
	var units: Array = _battle_units(battle)
	if unit_index < 0 or unit_index >= units.size():
		return
	var u: Dictionary = units[unit_index]
	u["retreating"] = false
	u["routed"] = false
	u["retreat_failed"] = true
	if bool(u.get("alive", true)):
		u["state"] = "idle"
		u["anim"] = "idle"
	_emit(battle, "retreat_failed", {"unit": unit_index, "side": str(u.get("side", "")), "reason": reason, "by": by, "x": float(u.get("x", 0.5)), "y": float(u.get("y", 0.5))}, t)


func _escape_unit(battle: Dictionary, unit_index: int, t: float) -> void:
	var units: Array = _battle_units(battle)
	if unit_index < 0 or unit_index >= units.size():
		return
	var u: Dictionary = units[unit_index]
	u["retreated"] = true
	u["retreating"] = false
	u["routed"] = false
	u["retreat_progress"] = 1.0
	u["state"] = "retreated"
	u["anim"] = "idle"
	u["acted"] = true
	u["moved"] = true
	_emit(battle, "retreat_escape", {"unit": unit_index, "side": str(u.get("side", "")), "x": float(u.get("x", 0.5)), "y": float(u.get("y", 0.5))}, t)


## Un segmento de huida: captura si un enemigo está a <= catch_range; golpes
## de persecución por la espalda de enemigos a <= pursuit_range; avance continuo
## hacia el borde propio; escape si lo alcanza; persecución física y captura.
func _resolve_retreat_segment(battle: Dictionary, unit_index: int, budget_cells: float, t0: float) -> Dictionary:
	var units: Array = _battle_units(battle)
	if unit_index < 0 or unit_index >= units.size() or typeof(units[unit_index]) != TYPE_DICTIONARY:
		return {"status": "invalid"}
	var u: Dictionary = units[unit_index]
	if not bool(u.get("alive", true)) or bool(u.get("retreated", false)):
		return {"status": "inactive"}
	var side: String = str(u.get("side", ""))
	var t: float = t0
	var catch_range: float = _cfg_float("battle.n3.retreat.catch_range_cells", 0.75)
	var pursuit_range: float = _cfg_float("battle.n3.retreat.pursuit_range_cells", 1.75)
	var pursuit_move: float = _cfg_float("battle.n3.retreat.pursuit_move_cells", 0.55)
	# 1) ¿alcanzado antes de salir? (enemigo en contacto/cerca) -> falla y sigue combatiendo
	if not _at_exit(battle, u):
		var catcher: int = _nearest_enemy_within(battle, u, catch_range)
		if catcher >= 0:
			_fail_retreat(battle, unit_index, "caught", catcher, t)
			return {"status": "failed", "reason": "caught", "by": catcher, "duration": 0.0}
	# 2) golpes de persecución por la espalda (antes de huir)
	var pursuers: Array = _enemies_within(battle, u, pursuit_range)
	for pv in pursuers:
		var pidx: int = int(pv)
		if not bool(u.get("alive", true)) or bool(u.get("retreated", false)):
			break
		var pu: Dictionary = units[pidx]
		if not bool(pu.get("alive", true)) or bool(pu.get("retreated", false)):
			continue
		_tactical_attack(battle, pu, u, {"pursuit": true, "phase_t": t + 0.1})
		t += 0.35
	if not bool(u.get("alive", true)):
		return {"status": "dead", "duration": 0.35}
	# 3) huida hacia el borde propio
	var duration: float = 0.0
	if _at_exit(battle, u):
		_escape_unit(battle, unit_index, t + 0.1)
		return {"status": "escaped", "duration": 0.1}
	var exit_p: Vector2 = _exit_point(battle, u)
	var path_info: Dictionary = _build_world_path(battle, float(u.get("x", 0.5)), float(u.get("y", 0.5)), exit_p.x, exit_p.y)
	var waypoints: Array = path_info.get("waypoints", [])
	if waypoints.is_empty():
		_fail_retreat(battle, unit_index, "blocked", -1, t)
		return {"status": "failed", "reason": "blocked", "duration": 0.0}
	var sim: Dictionary = _simulate_path(battle, u, waypoints, budget_cells, {"retreat": true, "reason": "retreat", "phase_t": t})
	duration = float(sim.get("duration", 0.0))
	if bool(sim.get("moved", false)):
		_emit_move_event(battle, u, sim, "retreat", t)
	t += duration + 0.15
	var start_dist: float = maxf(0.001, float(u.get("retreat_start_dist", _dist_to_exit_cells(battle, u))))
	u["retreat_progress"] = clampf(1.0 - _dist_to_exit_cells(battle, u) / start_dist, 0.0, 1.0)
	u["state"] = "retreating"
	u["anim"] = "march"
	if _at_exit(battle, u):
		_escape_unit(battle, unit_index, t)
		return {"status": "escaped", "duration": duration}
	# 4) persecución física: los enemigos que estaban en rango avanzan hacia el fugitivo
	for pv2 in pursuers:
		var cidx: int = int(pv2)
		if not bool(u.get("alive", true)) or bool(u.get("retreated", false)):
			break
		var chaser: Dictionary = units[cidx]
		if not bool(chaser.get("alive", true)) or bool(chaser.get("retreated", false)):
			continue
		if _unit_dist_cells(battle, chaser, u) > pursuit_range + pursuit_move:
			continue
		var chase_sim: Dictionary = _chase_unit(battle, cidx, unit_index, pursuit_move, t)
		t += float(chase_sim.get("duration", 0.0)) + 0.1
		if _unit_dist_cells(battle, chaser, u) <= catch_range + 0.0001:
			_fail_retreat(battle, unit_index, "chased", cidx, t)
			return {"status": "failed", "reason": "chased", "by": cidx, "duration": duration}
	if bool(u.get("alive", true)) and not bool(u.get("retreated", false)):
		u["retreat_progress"] = clampf(1.0 - _dist_to_exit_cells(battle, u) / start_dist, 0.0, 1.0)
		u["state"] = "retreating"
		u["anim"] = "march"
	return {"status": "fleeing", "duration": duration}


func _chase_unit(battle: Dictionary, chaser_idx: int, target_idx: int, max_cells: float, t0: float) -> Dictionary:
	var units: Array = _battle_units(battle)
	if chaser_idx < 0 or chaser_idx >= units.size() or target_idx < 0 or target_idx >= units.size():
		return {"moved": false, "duration": 0.0}
	var chaser: Dictionary = units[chaser_idx]
	var target: Dictionary = units[target_idx]
	if not bool(chaser.get("alive", true)) or bool(chaser.get("retreated", false)):
		return {"moved": false, "duration": 0.0}
	var cols: int = _battle_cols(battle)
	var rows: int = _battle_rows(battle)
	var cc: Vector2 = Vector2(float(chaser.get("x", 0.5)) * cols, float(chaser.get("y", 0.5)) * rows)
	var tc: Vector2 = Vector2(float(target.get("x", 0.5)) * cols, float(target.get("y", 0.5)) * rows)
	var d: float = cc.distance_to(tc)
	var stop_d: float = _cfg_float("battle.n3.movement.body_sep_cells", 0.5) + 0.02
	if d <= stop_d:
		return {"moved": false, "duration": 0.0}
	var stepv: Vector2 = (tc - cc).normalized() * minf(max_cells, d - stop_d)
	var wp: Vector2 = Vector2(clampf((cc.x + stepv.x) / float(cols), 0.0, 1.0), clampf((cc.y + stepv.y) / float(rows), 0.0, 1.0))
	var sim: Dictionary = _simulate_path(battle, chaser, [wp], maxf(0.05, stepv.length()), {"retreat": true, "ignore_front": true, "reason": "chase", "phase_t": t0, "separate": false})
	if bool(sim.get("moved", false)):
		_emit_move_event(battle, chaser, sim, "chase", t0)
	return {"moved": bool(sim.get("moved", false)), "duration": float(sim.get("duration", 0.0))}


## Ordena retirada a una unidad: penalización de moral única, evento
## retreat_start y un primer segmento de huida (`order_budget_cells`). La fase
## de retirada de fin de ronda seguirá huyendo a los que no hayan salido.
func _order_retreat(battle: Dictionary, unit_index: int, t0: float = 0.0, budget_cells: float = -1.0) -> Dictionary:
	var units: Array = _battle_units(battle)
	if unit_index < 0 or unit_index >= units.size() or typeof(units[unit_index]) != TYPE_DICTIONARY:
		return {"status": "invalid"}
	var u: Dictionary = units[unit_index]
	if not bool(u.get("alive", true)) or bool(u.get("retreated", false)):
		return {"status": "invalid"}
	var t: float = t0
	if not bool(u.get("retreating", false)):
		u["retreating"] = true
		u["retreat_failed"] = false
		u["retreat_start_dist"] = maxf(0.001, _dist_to_exit_cells(battle, u))
		if not bool(u.get("retreat_penalty_applied", false)):
			u["morale"] = maxi(_cfg_int("morale.min", 10), int(u.get("morale", 70)) - _cfg_int("battle.n3.retreat.morale_penalty", 10))
			u["retreat_penalty_applied"] = true
		u["state"] = "retreating"
		u["anim"] = "march"
		u["retreat_progress"] = clampf(1.0 - _dist_to_exit_cells(battle, u) / float(u["retreat_start_dist"]), 0.0, 1.0)
		_emit(battle, "retreat_start", {"unit": unit_index, "side": str(u.get("side", "")), "x": float(u.get("x", 0.5)), "y": float(u.get("y", 0.5)), "morale": int(u.get("morale", 70))}, t)
		var unit_name: String = get_unit_name(str(u.get("unit_id", "")))
		(battle["log"] as Array).append(text("battles.log_retreat", {"round": int(battle.get("round", 1)), "unit": unit_name, "out": ""}))
		t += 0.1
	var budget: float = budget_cells if budget_cells > 0.0 else _cfg_float("battle.n3.retreat.order_budget_cells", 1.0)
	var res: Dictionary = _resolve_retreat_segment(battle, unit_index, budget, t)
	return res


# ---------------------------------------------------------------------------
# Creación de la batalla táctica
# ---------------------------------------------------------------------------

func _make_battle_unit(idx: int, side: String, unit_id: String, army_id: String, uv: Dictionary, col: int, row: int, cols: int, rows: int, tiles: Array, members_max: int) -> Dictionary:
	var udef: Dictionary = get_unit(unit_id)
	var utype: String = str(udef.get("type", "infantry"))
	var hp_max: int = maxi(1, int(uv.get("hp_max", 100)))
	var hp: int = clampi(int(uv.get("hp", hp_max)), 0, hp_max)
	var members: int = clampi(int(roundf(float(hp) / float(hp_max) * float(members_max))), 0, members_max)
	if hp > 0 and members <= 0:
		members = 1
	var spd: float = _cfg_float("battle.n3.movement.speed_cells_s." + utype, _cfg_float("battle.n3.movement.speed_cells_s.infantry", 1.7))
	var acc: float = _cfg_float("battle.n3.movement.accel", 4.0)
	var dec: float = _cfg_float("battle.n3.movement.decel", 5.0)
	var center: Dictionary = _case_center(col, row, cols, rows)
	var tdef: Dictionary = _tile_at({"tiles": tiles}, col, row)
	var u: Dictionary = {
		"idx": idx, "side": side, "unit_id": unit_id, "unit_name": str(udef.get("name", unit_id)),
		"unit_type": utype, "army_id": army_id,
		"hp": hp, "hp_max": hp_max, "members": members, "members_max": members_max,
		"attack": int(udef.get("attack", 1)), "defense": int(udef.get("defense", 1)),
		"morale": int(uv.get("morale", 70)),
		# R7 §7: entrenamiento efectivo del batallón (base del tipo → 1.0) y
		# flechas/munición para arqueros y artillería.
		"training": _unit_training_value(uv, udef), "training_base": _unit_def_training(udef),
		"ammo": _unit_ammo_value(uv, udef), "ammo_max": _unit_ammo_max(udef),
		"x": float(center["x"]), "y": float(center["y"]),
		"prev_x": float(center["x"]), "prev_y": float(center["y"]),
		"col": col, "row": row, "tile": str(tdef.get("tile", "")),
		"vx": 0.0, "vy": 0.0, "speed": spd, "speed_max": spd, "accel": acc, "decel": dec,
		"facing": "E" if side == "attacker" else "W", "dir_x": 1 if side == "attacker" else -1,
		"range_cells": (_cfg_float("battle.n3.combat.ranged_reach_cells", 2.0) if (utype == "ranged" or utype == "artillery") else _cfg_float("battle.n3.combat.melee_reach_cells", 1.45)),
		"moved": false, "acted": false, "holding": false, "retreated": false, "alive": hp > 0 or members > 0,
		"routed": false, "retreating": false, "retreat_failed": false, "retreat_progress": 0.0,
		"state": "idle", "anim": "idle", "anim_seq": 0,
		"last_hit": {}, "hit_count": 0, "members_lost_total": 0,
		"move_track": [], "move_duration": 0.0, "move_path": [],
	}
	return u


func _create_tactical_battle(attacker: String, defender: String, region_id: String, attacker_army_ids: Array, war_declared: bool) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	var cols: int = _battle_cols({})
	var rows: int = _battle_rows({})
	var grid: Variant = _cfg("tactical_grid", [])
	var tiles: Array = []
	var grid_matrix: Array = []
	for r in range(rows):
		var row_names: Array = []
		for c in range(cols):
			var tile_name: String = "pastizal"
			if typeof(grid) == TYPE_ARRAY and r < (grid as Array).size() and typeof((grid as Array)[r]) == TYPE_ARRAY and c < ((grid as Array)[r] as Array).size():
				tile_name = str(((grid as Array)[r] as Array)[c])
			row_names.append(tile_name)
			var tdef: Dictionary = _tile_def(tile_name)
			tiles.append({
				"col": c, "row": r, "tile": tile_name,
				"file": "res://content/tsb/art/" + str(tdef.get("file", "")),
				"move_cost": float(tdef.get("move_cost", 1)),
				"defense": int(tdef.get("defense", 0)),
				"passable": bool(tdef.get("passable", true)),
			})
		grid_matrix.append(row_names)
	var atk_spawn_rows: Array = []
	var def_spawn_rows: Array = []
	for r2 in range(rows):
		var atk_tile: Dictionary = _tile_at({"tiles": tiles}, 0, r2)
		if not atk_tile.is_empty() and bool(atk_tile.get("passable", true)):
			atk_spawn_rows.append(r2)
		var def_tile: Dictionary = _tile_at({"tiles": tiles}, cols - 1, r2)
		if not def_tile.is_empty() and bool(def_tile.get("passable", true)):
			def_spawn_rows.append(r2)
	if atk_spawn_rows.is_empty():
		atk_spawn_rows = [0]
	if def_spawn_rows.is_empty():
		def_spawn_rows = [0]
	var members_max: int = _members_max()
	var units: Array = []
	var idx: int = 0
	var atk_idx: int = 0
	for aid in attacker_army_ids:
		var a: Dictionary = _army_ref(str(aid))
		for uv in (a.get("units", []) as Array):
			if typeof(uv) != TYPE_DICTIONARY:
				continue
			var unit_id: String = str((uv as Dictionary).get("unit_id", ""))
			if get_unit(unit_id).is_empty():
				continue
			var srow: int = int(atk_spawn_rows[atk_idx % atk_spawn_rows.size()])
			units.append(_make_battle_unit(idx, "attacker", unit_id, str(aid), uv, 0, srow, cols, rows, tiles, members_max))
			idx += 1
			atk_idx += 1
	var def_idx: int = 0
	var def_army_id: String = ""
	var def_army_ids: Array = []
	var has_garrison: bool = false
	for av in (get_armies(defender) as Array):
		var a2: Dictionary = av
		if str(a2.get("region", "")) != region_id:
			continue
		var aunits: Variant = a2.get("units", [])
		if typeof(aunits) != TYPE_ARRAY or (aunits as Array).is_empty():
			continue
		if def_army_id == "":
			def_army_id = str(a2.get("id", ""))
		if not def_army_ids.has(str(a2.get("id", ""))):
			def_army_ids.append(str(a2.get("id", "")))
		for uv in (aunits as Array):
			if typeof(uv) != TYPE_DICTIONARY:
				continue
			var unit_id2: String = str((uv as Dictionary).get("unit_id", ""))
			if get_unit(unit_id2).is_empty():
				continue
			var srow2: int = int(def_spawn_rows[def_idx % def_spawn_rows.size()])
			units.append(_make_battle_unit(idx, "defender", unit_id2, str(a2.get("id", "")), uv, cols - 1, srow2, cols, rows, tiles, members_max))
			idx += 1
			def_idx += 1
	for uv in _garrison_read(defender, region_id):
		if typeof(uv) != TYPE_DICTIONARY:
			continue
		var unit_id3: String = str((uv as Dictionary).get("unit_id", ""))
		if get_unit(unit_id3).is_empty():
			continue
		var srow3: int = int(def_spawn_rows[def_idx % def_spawn_rows.size()])
		units.append(_make_battle_unit(idx, "defender", unit_id3, "garrison", uv, cols - 1, srow3, cols, rows, tiles, members_max))
		idx += 1
		def_idx += 1
		has_garrison = true
	if has_garrison:
		def_army_ids.append("garrison")
	if def_army_ids.is_empty():
		def_army_ids = ["garrison"]
	var start_atk_hp: int = 0
	var start_def_hp: int = 0
	var start_atk_members: int = 0
	var start_def_members: int = 0
	for uv in units:
		if str((uv as Dictionary).get("side", "")) == "attacker":
			start_atk_hp += int((uv as Dictionary).get("hp", 0))
			start_atk_members += int((uv as Dictionary).get("members", 0))
		else:
			start_def_hp += int((uv as Dictionary).get("hp", 0))
			start_def_members += int((uv as Dictionary).get("members", 0))
	var nav: Dictionary = _build_nav(tiles, cols, rows)
	var rules_snapshot: Dictionary = get_tactical_rules()
	var battle: Dictionary = {
		"id": _next_battle_id(),
		"type": "N3",
		"version": 6,
		"mode": "tactical_2_5d",
		"attacker": attacker,
		"defender": defender,
		"region_id": region_id,
		"region_name": state.get_region_name(region_id) if state != null else region_id,
		"attacker_armies": attacker_army_ids.duplicate(),
		"defender_army_id": def_army_id,
		"round": 1,
		"max_rounds": _cfg_int("battle.n3.max_rounds", 12),
		"cols": cols,
		"rows": rows,
		"tiles": tiles,
		"grid": grid_matrix,
		"field": {"cols": cols, "rows": rows, "width": cols, "height": rows, "unit": "cells", "x": "0=atacante/izq, 1=defensor/der", "y": "0=arriba, 1=abajo"},
		"nav": nav,
		"rules": rules_snapshot,
		"units": units,
		"log": [],
		"events": [],
		"phase_events": [],
		"event_seq": 0,
		"phase_seq": 0,
		"phase": "deploy",
		"winner": "",
		"finished": false,
		"attacker_start_hp": start_atk_hp,
		"defender_start_hp": start_def_hp,
		"attacker_start_members": start_atk_members,
		"defender_start_members": start_def_members,
		"retreat_exit": {"attacker": 0.0, "defender": 1.0},
		"war_declared": war_declared,
		"turn": _turn_index(),
		"season_label": _season_label(),
	}
	# Generales por ejército + bonificación de calidad
	var gen_info: Dictionary = _build_side_generals(attacker, defender, attacker_army_ids, def_army_ids)
	battle["generals"] = gen_info.get("generals", {"attacker": [], "defender": []})
	battle["side_generals"] = gen_info.get("side_generals", {"attacker": {}, "defender": {}})
	battle["quality"] = gen_info.get("quality", {})
	# Despliegue: separar batallones que comparten celda (sin solaparse)
	_soft_separate_all(battle, 4)
	_begin_phase(battle)
	battle["phase"] = "deploy"
	_emit(battle, "deploy", {"attacker_units": (battle["attacker_armies"] as Array).size(), "attacker_battalions": _count_side(battle, "attacker"), "defender_battalions": _count_side(battle, "defender"), "attacker_members": start_atk_members, "defender_members": start_def_members}, 0.0)
	_append_deploy_log(battle, state, attacker, defender, region_id)
	return battle


func _count_side(battle: Dictionary, side: String) -> int:
	var n: int = 0
	for uv in _battle_units(battle):
		if typeof(uv) == TYPE_DICTIONARY and str((uv as Dictionary).get("side", "")) == side:
			n += 1
	return n


func _append_deploy_log(battle: Dictionary, state: GameState, attacker: String, defender: String, region_id: String) -> void:
	(battle["log"] as Array).append(text("battles.log_deploy", {
		"attacker": state.get_faction_name(attacker) if state != null else attacker,
		"defender": state.get_faction_name(defender) if state != null else defender,
		"region": state.get_region_name(region_id) if state != null else region_id,
	}))


func has_active_battle() -> bool:
	var value: Variant = _mil().get("battle", {})
	if typeof(value) != TYPE_DICTIONARY or (value as Dictionary).is_empty():
		return false
	return not bool((value as Dictionary).get("finished", false))


func get_battle() -> Dictionary:
	var value: Variant = _mil().get("battle", {})
	return (value as Dictionary).duplicate(true) if typeof(value) == TYPE_DICTIONARY else {}


func get_last_battle() -> Dictionary:
	var value: Variant = _mil().get("last_battle", {})
	return (value as Dictionary).duplicate(true) if typeof(value) == TYPE_DICTIONARY else {}


func acknowledge_battle() -> void:
	_mil()["last_battle"] = {}


## R6: evento de victoria pendiente (trompeta N1). Vacío si no hay ninguno.
func get_victory_event() -> Dictionary:
	var value: Variant = _mil().get("victory_event", {})
	return (value as Dictionary).duplicate(true) if typeof(value) == TYPE_DICTIONARY else {}


## La UI llama aquí tras disparar la trompeta/efecto de victoria.
func acknowledge_victory_event() -> void:
	_mil()["victory_event"] = {}


## General principal (el usado para la ventaja de calidad) del bando en la
## batalla activa: {"attacker": {...}, "defender": {...}}.
func get_battle_general(side: String) -> Dictionary:
	var battle_value: Variant = _mil().get("battle", {})
	if typeof(battle_value) != TYPE_DICTIONARY:
		return {}
	var sg: Variant = (battle_value as Dictionary).get("side_generals", {})
	if typeof(sg) != TYPE_DICTIONARY:
		return {}
	var gv: Variant = (sg as Dictionary).get(side, {})
	return (gv as Dictionary).duplicate(true) if typeof(gv) == TYPE_DICTIONARY else {}


## Disposición cohesiva de los miembros de un batallón (hasta 200) alrededor de
## su ancla, en coordenadas normalizadas y compactándose con las bajas. La UI
## puede usarla para dibujar la multitud; no se persiste en el estado.
func get_battalion_member_positions(unit_index: int) -> Array:
	var out: Array = []
	var battle_value: Variant = _mil().get("battle", {})
	if typeof(battle_value) != TYPE_DICTIONARY:
		return out
	var battle: Dictionary = battle_value
	var units: Array = _battle_units(battle)
	if unit_index < 0 or unit_index >= units.size() or typeof(units[unit_index]) != TYPE_DICTIONARY:
		return out
	var u: Dictionary = units[unit_index]
	if not bool(u.get("alive", true)) or bool(u.get("retreated", false)):
		return out
	var max_m: int = maxi(1, int(u.get("members_max", _members_max())))
	var n: int = clampi(int(u.get("members", max_m)), 0, max_m)
	var cols_b: int = 20
	var rows_b: int = int(ceil(float(max_m) / float(cols_b)))
	var cols_f: float = float(_battle_cols(battle))
	var rows_f: float = float(_battle_rows(battle))
	var sp_x: float = 0.040
	var sp_y: float = 0.070
	var x0: float = float(u.get("x", 0.5))
	var y0: float = float(u.get("y", 0.5))
	for i in range(n):
		var r: int = int(i / cols_b)
		var c: int = i % cols_b
		var offx: float = (float(c) - float(cols_b - 1) * 0.5) * sp_x
		var offy: float = (float(r) - float(rows_b - 1) * 0.5) * sp_y
		if r % 2 == 1:
			offx += sp_x * 0.5
		out.append({
			"dx": _r4(offx / cols_f), "dy": _r4(offy / rows_f),
			"x": _r4(clampf(x0 + offx / cols_f, 0.0, 1.0)), "y": _r4(clampf(y0 + offy / rows_f, 0.0, 1.0)),
		})
	return out


func _battle_units(battle: Dictionary) -> Array:
	var value: Variant = battle.get("units", [])
	return value if typeof(value) == TYPE_ARRAY else []


func _tactical_tile_defense(battle: Dictionary, unit: Dictionary) -> int:
	var tile: Dictionary = _tile_at(battle, clampi(int(unit.get("col", 0)), 0, _battle_cols(battle) - 1), clampi(int(unit.get("row", 0)), 0, _battle_rows(battle) - 1))
	return int(tile.get("defense", 0))


func _tactical_winner(battle: Dictionary) -> String:
	var atk_alive: int = 0
	var def_alive: int = 0
	for uv in _battle_units(battle):
		if typeof(uv) != TYPE_DICTIONARY:
			continue
		var u: Dictionary = uv
		if not bool(u.get("alive", true)) or bool(u.get("retreated", false)):
			continue
		if str(u.get("side", "")) == "attacker":
			atk_alive += 1
		else:
			def_alive += 1
	if atk_alive == 0 and def_alive == 0:
		return str(battle.get("defender", ""))
	if atk_alive == 0:
		return str(battle.get("defender", ""))
	if def_alive == 0:
		return str(battle.get("attacker", ""))
	return ""


## Compatibilidad R5: avance/retirada de 1 celda por BFS de 4 vecinos sobre la
## malla 4x3 (enemigos bloquean la celda; aliados no). Actualiza col,row,x,y.
func _try_tactical_move(battle: Dictionary, u: Dictionary, forward: bool) -> String:
	var cols: int = _battle_cols(battle)
	var rows: int = _battle_rows(battle)
	var side: String = str(u.get("side", ""))
	var start_c: int = int(u.get("col", 0))
	var start_r: int = int(u.get("row", 0))
	var goal_col: int = (cols - 1) if ((side == "attacker") == forward) else 0
	if start_c == goal_col:
		return "edge"
	var blocked: Dictionary = {}
	for ov in _battle_units(battle):
		if typeof(ov) != TYPE_DICTIONARY:
			continue
		var o: Dictionary = ov
		if int(o.get("idx", -1)) == int(u.get("idx", -2)):
			continue
		if not bool(o.get("alive", true)) or bool(o.get("retreated", false)):
			continue
		if str(o.get("side", "")) == side:
			continue
		blocked["%d,%d" % [int(o.get("col", -1)), int(o.get("row", -1))]] = true
	var dc: int = 1 if forward else -1
	if side == "defender":
		dc = -dc
	var dirs: Array = [[dc, 0], [0, -1], [0, 1], [-dc, 0]]
	var start_key: String = "%d,%d" % [start_c, start_r]
	var queue: Array = [[start_c, start_r]]
	var parent: Dictionary = {start_key: ""}
	var found_key: String = ""
	var guard: int = 0
	while not queue.is_empty() and guard < 512:
		guard += 1
		var cur: Array = queue.pop_front()
		var cc: int = int(cur[0])
		var cr: int = int(cur[1])
		var ckey: String = "%d,%d" % [cc, cr]
		if ckey != start_key and cc == goal_col:
			found_key = ckey
			break
		for d_v in dirs:
			var nc: int = cc + int((d_v as Array)[0])
			var nr: int = cr + int((d_v as Array)[1])
			if nc < 0 or nc >= cols or nr < 0 or nr >= rows:
				continue
			var nkey: String = "%d,%d" % [nc, nr]
			if parent.has(nkey):
				continue
			var tile: Dictionary = _tile_at(battle, nc, nr)
			if tile.is_empty() or not bool(tile.get("passable", true)):
				continue
			if blocked.has(nkey):
				continue
			parent[nkey] = ckey
			queue.append([nc, nr])
	if found_key == "":
		return "blocked"
	var node: String = found_key
	while str(parent[node]) != start_key:
		node = str(parent[node])
	var parts: PackedStringArray = node.split(",")
	u["col"] = int(parts[0])
	u["row"] = int(parts[1])
	u["x"] = (float(int(parts[0])) + 0.5) / float(cols)
	u["y"] = (float(int(parts[1])) + 0.5) / float(rows)
	u["prev_x"] = u["x"]
	u["prev_y"] = u["y"]
	var tile_here: Dictionary = _tile_at(battle, int(parts[0]), int(parts[1]))
	u["tile"] = str(tile_here.get("tile", ""))
	return "moved"


func _log_move(battle: Dictionary, u: Dictionary, command: String, note: String = "") -> void:
	var unit_name: String = get_unit_name(str(u.get("unit_id", "")))
	if command == "advance":
		(battle["log"] as Array).append(text("battles.log_advance", {"round": int(battle.get("round", 1)), "unit": unit_name, "col": int(u.get("col", 0)), "row": int(u.get("row", 0))}))
	elif command == "hold":
		(battle["log"] as Array).append(text("battles.log_hold", {"round": int(battle.get("round", 1)), "unit": unit_name}))
	elif command == "retreat":
		(battle["log"] as Array).append(text("battles.log_retreat", {"round": int(battle.get("round", 1)), "unit": unit_name, "out": note}))


## Acción de una unidad controlada por la IA (defensores en cada fin de turno y
## atacantes en auto-resolución): huir si está rota/en derrota clara, atacar si
## hay objetivo en alcance, o avanzar 1 paso de celda (en continuo).
func _ai_take_action(battle: Dictionary, unit_index: int, t0: float, phase_budget: float) -> float:
	var units: Array = _battle_units(battle)
	if unit_index < 0 or unit_index >= units.size() or typeof(units[unit_index]) != TYPE_DICTIONARY:
		return t0
	var u: Dictionary = units[unit_index]
	if not bool(u.get("alive", true)) or bool(u.get("retreated", false)):
		return t0
	var t: float = t0
	if not bool(u.get("acted", false)):
		if bool(u.get("retreating", false)) or bool(u.get("routed", false)):
			# Ya está huyendo: continuar la huida con el presupuesto de fase.
			var budget: float = phase_budget if bool(u.get("retreating", false)) else _cfg_float("battle.n3.retreat.order_budget_cells", 1.0)
			var r: Dictionary = _resolve_retreat_segment(battle, unit_index, budget, t)
			u["moved"] = true
			u["acted"] = true
			return t + float(r.get("duration", 0.0)) + 0.3
		var hp_ratio: float = float(u.get("hp", 0)) / maxf(1.0, float(u.get("hp_max", 1)))
		var retreat_ratio: float = _cfg_float("battle.n3.retreat_hp_ratio", 0.25)
		if hp_ratio <= retreat_ratio:
			# Derrota clara: la IA ordena retirada (puede fallar si está alcanzada).
			u["moved"] = true
			u["acted"] = true
			var r2: Dictionary = _order_retreat(battle, unit_index, t, _cfg_float("battle.n3.retreat.order_budget_cells", 1.0))
			return t + float(r2.get("duration", 0.0)) + 0.5
		var enemies: Array = _alive_enemies(battle, u)
		if not enemies.is_empty():
			var best_idx: int = int(enemies[0])
			var best_hp: int = 999999
			for e in enemies:
				var ev: Dictionary = units[int(e)]
				if int(ev.get("hp", 0)) < best_hp:
					best_hp = int(ev.get("hp", 0))
					best_idx = int(e)
			u["moved"] = true
			u["acted"] = true
			var is_ranged: bool = _direct_unit_may_use_ranged(battle, u, units[best_idx] as Dictionary)
			_tactical_attack(battle, u, units[best_idx] as Dictionary, {"ranged": is_ranged, "phase_t": t})
			return t + 0.7
		# Avance de 1 paso de celda (continuo, con carril libre de enemigos)
		var step: Array = _advance_step_target(battle, u, true)
		if not step.is_empty():
			var center: Dictionary = _case_center(int(step[0]), int(step[1]), _battle_cols(battle), _battle_rows(battle))
			var sim: Dictionary = _simulate_path(battle, u, [Vector2(float(center["x"]), float(center["y"]))], 99.0, {"reason": "advance", "phase_t": t})
			u["moved"] = true
			u["acted"] = true
			u["state"] = "idle"
			u["anim"] = "idle"
			if bool(sim.get("moved", false)):
				_emit_move_event(battle, u, sim, "advance", t)
			if bool(sim.get("blocked_front", false)):
				_emit(battle, "blocked", {"unit": unit_index, "by": int(sim.get("blocked_by", -1)), "reason": "front", "x": float(u.get("x", 0.5)), "y": float(u.get("y", 0.5))}, t + float(sim.get("duration", 0.0)))
			(battle["log"] as Array).append(text("battles.log_advance", {"round": int(battle.get("round", 1)), "unit": get_unit_name(str(u.get("unit_id", ""))), "col": int(u.get("col", 0)), "row": int(u.get("row", 0))}))
			return t + float(sim.get("duration", 0.0)) + 0.3
		u["holding"] = true
		u["moved"] = true
		u["acted"] = true
		u["state"] = "idle"
		u["anim"] = "idle"
		_emit(battle, "hold", {"unit": unit_index, "side": str(u.get("side", ""))}, t)
		(battle["log"] as Array).append(text("battles.log_hold", {"round": int(battle.get("round", 1)), "unit": get_unit_name(str(u.get("unit_id", "")))}))
		return t + 0.25
	return t


## ¿Debe la unidad atacar a distancia a este objetivo? (tipo ranged/artillery y
## objetivo fuera del alcance de melee; si está en melee, golpea cuerpo a cuerpo).
func _direct_unit_may_use_ranged(battle: Dictionary, u: Dictionary, target: Dictionary) -> bool:
	if not _is_ranged_unit(u):
		return false
	var melee_reach: float = _cfg_float("battle.n3.combat.melee_reach_cells", 1.45)
	return _unit_dist_cells(battle, u, target) > melee_reach + 0.0001


func tactical_command(unit_index: int, command: String, target_index: int = -1) -> Dictionary:
	_ensure_loaded()
	var m: Dictionary = _mil()
	var battle_value: Variant = m.get("battle", {})
	if typeof(battle_value) != TYPE_DICTIONARY or (battle_value as Dictionary).is_empty():
		return {"ok": false, "reason": "no_battle"}
	var battle: Dictionary = battle_value
	if bool(battle.get("finished", false)):
		return {"ok": false, "reason": "no_battle"}
	var units: Array = _battle_units(battle)
	if unit_index < 0 or unit_index >= units.size() or typeof(units[unit_index]) != TYPE_DICTIONARY:
		return {"ok": false, "reason": "invalid_target"}
	var u: Dictionary = units[unit_index]
	if not bool(u.get("alive", true)) or bool(u.get("retreated", false)):
		return {"ok": false, "reason": "unit_cannot_act"}
	if str(u.get("side", "")) != "attacker":
		return {"ok": false, "reason": "unit_cannot_act"}
	if bool(u.get("acted", false)):
		return {"ok": false, "reason": "unit_cannot_act"}
	var cols: int = _battle_cols(battle)
	var rows: int = _battle_rows(battle)
	match command:
		"advance":
			if bool(u.get("retreating", false)) or bool(u.get("routed", false)):
				return {"ok": false, "reason": "unit_cannot_act"}
			_begin_phase(battle)
			var blocker: int = _front_blocker(battle, u)
			if blocker >= 0:
				_emit(battle, "blocked", {"unit": unit_index, "by": blocker, "reason": "front", "x": float(u.get("x", 0.5)), "y": float(u.get("y", 0.5))}, 0.0)
				u["state"] = "blocked"
				u["anim"] = "idle"
				return {"ok": false, "reason": "blocked", "blocker": blocker, "events": _phase_events(battle)}
			var step: Array = _advance_step_target(battle, u, true)
			if step.is_empty():
				u["state"] = "blocked"
				u["anim"] = "idle"
				return {"ok": false, "reason": "blocked", "events": _phase_events(battle)}
			var center: Dictionary = _case_center(int(step[0]), int(step[1]), cols, rows)
			var sim: Dictionary = _simulate_path(battle, u, [Vector2(float(center["x"]), float(center["y"]))], 99.0, {"reason": "advance", "phase_t": 0.0})
			u["moved"] = true
			u["acted"] = true
			u["state"] = "idle"
			u["anim"] = "idle"
			if bool(sim.get("moved", false)):
				_emit_move_event(battle, u, sim, "advance", 0.0)
			else:
				_emit(battle, "blocked", {"unit": unit_index, "by": int(sim.get("blocked_by", -1)), "reason": "front", "x": float(u.get("x", 0.5)), "y": float(u.get("y", 0.5))}, 0.0)
			_log_move(battle, u, "advance")
		"hold":
			_begin_phase(battle)
			u["holding"] = true
			u["moved"] = true
			u["acted"] = true
			u["state"] = "idle"
			u["anim"] = "idle"
			_emit(battle, "hold", {"unit": unit_index, "side": "attacker"}, 0.0)
			_log_move(battle, u, "hold")
		"retreat":
			_begin_phase(battle)
			var rr: Dictionary = _order_retreat(battle, unit_index, 0.0, _cfg_float("battle.n3.retreat.order_budget_cells", 1.0))
			u["moved"] = true
			u["acted"] = true
			var out_r: Dictionary = {"ok": true, "reason": "ok", "finished": false, "retreat": str(rr.get("status", ""))}
			var win_r: String = _tactical_winner(battle)
			if win_r != "":
				battle["winner"] = win_r
				var rep_r: Dictionary = _finish_tactical(battle)
				out_r["finished"] = true
				out_r["winner"] = win_r
				out_r["result"] = rep_r
				out_r["events"] = _phase_events(battle)
				return out_r
			out_r["events"] = _phase_events(battle)
			out_r["finished"] = false
			return out_r
		"attack":
			if target_index < 0 or target_index >= units.size() or typeof(units[target_index]) != TYPE_DICTIONARY:
				return {"ok": false, "reason": "invalid_target"}
			if target_index == unit_index:
				return {"ok": false, "reason": "invalid_target"}
			var t: Dictionary = units[target_index]
			if not bool(t.get("alive", true)) or bool(t.get("retreated", false)) or str(t.get("side", "")) == "attacker":
				return {"ok": false, "reason": "invalid_target"}
			if not _alive_enemies(battle, u).has(target_index):
				return {"ok": false, "reason": "not_in_range"}
			if bool(u.get("retreating", false)) or bool(u.get("routed", false)):
				return {"ok": false, "reason": "unit_cannot_act"}
			_begin_phase(battle)
			u["moved"] = true
			u["acted"] = true
			var is_ranged: bool = _direct_unit_may_use_ranged(battle, u, t)
			var atk: Dictionary = _tactical_attack(battle, u, t, {"ranged": is_ranged, "phase_t": 0.0})
			return _command_post(battle, u, {"ok": true, "reason": "ok", "attack": atk})
		_:
			return {"ok": false, "reason": "invalid_command"}
	return _command_post(battle, u, {"ok": true, "reason": "ok"})


## Cierre común de un comando: comprobar ganador y devolver eventos de la fase.
func _command_post(battle: Dictionary, _u: Dictionary, out_in: Dictionary) -> Dictionary:
	var out: Dictionary = out_in
	var winner: String = _tactical_winner(battle)
	if winner != "":
		battle["winner"] = winner
		var report: Dictionary = _finish_tactical(battle)
		out["finished"] = true
		out["winner"] = winner
		out["result"] = report
		out["events"] = _phase_events(battle)
		return out
	out["finished"] = false
	out["events"] = _phase_events(battle)
	return out


func tactical_end_turn() -> Dictionary:
	_ensure_loaded()
	var battle_value: Variant = _mil().get("battle", {})
	if typeof(battle_value) != TYPE_DICTIONARY or (battle_value as Dictionary).is_empty():
		return {"ok": false, "reason": "no_battle"}
	var battle: Dictionary = battle_value
	if bool(battle.get("finished", false)):
		return {"ok": false, "reason": "no_battle"}
	var units: Array = _battle_units(battle)
	_begin_phase(battle)
	battle["phase"] = "enemy"
	var t_phase: float = 0.0
	(battle["log"] as Array).append(text("battles.log_enemy_turn"))
	# --- fase defensora (IA): una acción por unidad
	for i in range(units.size()):
		if typeof(units[i]) != TYPE_DICTIONARY:
			continue
		var u: Dictionary = units[i]
		if str(u.get("side", "")) != "defender" or not bool(u.get("alive", true)) or bool(u.get("retreated", false)):
			continue
		var had_acted: bool = bool(u.get("acted", false))
		t_phase = _ai_take_action(battle, i, t_phase, _cfg_float("battle.n3.retreat.phase_budget_cells", 1.6))
		if not had_acted and bool(u.get("alive", true)) and not bool(u.get("retreated", false)):
			u["acted"] = true
		var winner: String = _tactical_winner(battle)
		if winner != "":
			battle["winner"] = winner
			var report: Dictionary = _finish_tactical(battle)
			return {"ok": true, "reason": "ok", "finished": true, "winner": winner, "result": report, "events": _phase_events(battle)}
	# --- fase de retirada/persecución: todos los que huyen (ambos bandos) dan otro paso
	battle["phase"] = "retreat"
	var to_flee: Array = []
	for i in range(units.size()):
		if typeof(units[i]) != TYPE_DICTIONARY:
			continue
		var u2: Dictionary = units[i]
		if not bool(u2.get("alive", true)) or bool(u2.get("retreated", false)):
			continue
		if bool(u2.get("retreating", false)) or bool(u2.get("routed", false)):
			to_flee.append(i)
	for i2 in to_flee:
		var rr: Dictionary = _resolve_retreat_segment(battle, int(i2), _cfg_float("battle.n3.retreat.phase_budget_cells", 1.6), t_phase)
		t_phase += float(rr.get("duration", 0.0)) + 0.3
		var winner2: String = _tactical_winner(battle)
		if winner2 != "":
			battle["winner"] = winner2
			var report2: Dictionary = _finish_tactical(battle)
			return {"ok": true, "reason": "ok", "finished": true, "winner": winner2, "result": report2, "events": _phase_events(battle)}
	# --- siguiente ronda
	var next_round: int = int(battle.get("round", 1)) + 1
	var max_rounds: int = int(battle.get("max_rounds", 12))
	if next_round > max_rounds:
		var atk_hp: int = 0
		var def_hp: int = 0
		for uv in units:
			if typeof(uv) != TYPE_DICTIONARY:
				continue
			var uu: Dictionary = uv
			if not bool(uu.get("alive", true)) or bool(uu.get("retreated", false)):
				continue
			if str(uu.get("side", "")) == "attacker":
				atk_hp += int(uu.get("hp", 0))
			else:
				def_hp += int(uu.get("hp", 0))
		var win: String = str(battle.get("attacker", "")) if atk_hp > def_hp else str(battle.get("defender", ""))
		(battle["log"] as Array).append(text("battles.log_exhausted"))
		battle["winner"] = win
		var report3: Dictionary = _finish_tactical(battle)
		return {"ok": true, "reason": "ok", "finished": true, "winner": win, "result": report3, "events": _phase_events(battle)}
	battle["round"] = next_round
	battle["phase"] = "player"
	for uv in units:
		if typeof(uv) != TYPE_DICTIONARY:
			continue
		var u3: Dictionary = uv
		if bool(u3.get("alive", true)) and not bool(u3.get("retreated", false)):
			u3["acted"] = false
			u3["moved"] = false
			u3["holding"] = false
			if not bool(u3.get("retreating", false)) and not bool(u3.get("routed", false)):
				if str(u3.get("state", "")) in ["attack", "impact", "blocked", "routed"]:
					u3["state"] = "idle"
					u3["anim"] = "idle"
	(battle["log"] as Array).append(text("battles.log_round", {"round": next_round}))
	_emit(battle, "round", {"round": next_round}, t_phase + 0.2)
	return {"ok": true, "reason": "ok", "finished": false, "round": next_round, "events": _phase_events(battle)}


func tactical_auto_resolve() -> Dictionary:
	_ensure_loaded()
	var guard: int = 0
	var report: Dictionary = {}
	while has_active_battle() and guard < 96:
		guard += 1
		var battle_value: Variant = _mil().get("battle", {})
		if typeof(battle_value) != TYPE_DICTIONARY or (battle_value as Dictionary).is_empty():
			break
		var battle: Dictionary = battle_value
		var units: Array = _battle_units(battle)
		_begin_phase(battle)
		battle["phase"] = "player"
		var t_phase: float = 0.0
		for i in range(units.size()):
			if typeof(units[i]) != TYPE_DICTIONARY:
				continue
			var u: Dictionary = units[i]
			if str(u.get("side", "")) != "attacker" or not bool(u.get("alive", true)) or bool(u.get("retreated", false)):
				continue
			if bool(u.get("acted", false)):
				continue
			t_phase = _ai_take_action(battle, i, t_phase, _cfg_float("battle.n3.retreat.phase_budget_cells", 1.6))
			u["acted"] = true
			var winner: String = _tactical_winner(battle)
			if winner != "":
				battle["winner"] = winner
				report = _finish_tactical(battle)
				return {"ok": true, "finished": true, "winner": winner, "result": report, "events": _phase_events(battle)}
		var end_result: Dictionary = tactical_end_turn()
		if bool(end_result.get("finished", false)):
			return end_result
	return {"ok": true, "finished": true, "result": report if not report.is_empty() else get_last_battle()}


func _apply_victory_fields(report: Dictionary, battle_type: String) -> void:
	var attacker: String = str(report.get("attacker", ""))
	var defender: String = str(report.get("defender", ""))
	var winner: String = str(report.get("winner", ""))
	var state: GameState = _state()
	var pf: String = state.player_faction if state != null else ""
	var involved: bool = _player_involved(attacker, defender)
	var player_won: bool = false
	var result: String = ""
	if involved and pf != "":
		player_won = winner == pf
		result = "victory" if player_won else "defeat"
	var types_v: Variant = _cfg("battle.victory_trigger.types", ["N1"])
	var types: Array = types_v if typeof(types_v) == TYPE_ARRAY else ["N1"]
	var trigger: bool = involved and player_won and types.has(battle_type)
	report["player_involved"] = involved
	report["player_won"] = player_won
	report["result"] = result
	report["victory_trigger"] = trigger
	if trigger:
		report["victory_event"] = {"kind": "victory", "battle_type": battle_type, "winner": winner, "faction": pf}


## Cierra la batalla táctica: supervivientes (incluidos los retirados con
## vida), conquista/prestigio, retirada (prestigio), generales (heridas),
## resultado/victoria, eventos finales e informe en last_battle.
func _finish_tactical(battle: Dictionary) -> Dictionary:
	var state: GameState = _state()
	battle["finished"] = true
	var attacker: String = str(battle.get("attacker", ""))
	var defender: String = str(battle.get("defender", ""))
	var region_id: String = str(battle.get("region_id", ""))
	var winner: String = str(battle.get("winner", ""))
	var attacker_won: bool = winner == attacker
	var units: Array = _battle_units(battle)
	var atk_groups: Dictionary = {}
	var def_groups: Dictionary = {}
	var def_garrison: Array = []
	var atk_hp: int = 0
	var def_hp: int = 0
	var atk_members: int = 0
	var def_members: int = 0
	for uv in units:
		if typeof(uv) != TYPE_DICTIONARY:
			continue
		var u: Dictionary = uv
		if not bool(u.get("alive", true)):
			continue
		var rec: Dictionary = {
			"unit_id": str(u.get("unit_id", "")), "hp": maxi(1, int(u.get("hp", 1))), "hp_max": int(u.get("hp_max", 1)), "morale": int(u.get("morale", 10)),
			"training": int(u.get("training", -1)), "ammo": int(u.get("ammo", -1)), "ammo_max": int(u.get("ammo_max", 0)),
		}
		if str(u.get("side", "")) == "attacker":
			atk_hp += int(u.get("hp", 0))
			atk_members += int(u.get("members", 0))
			var aid: String = str(u.get("army_id", ""))
			if not atk_groups.has(aid):
				atk_groups[aid] = []
			(atk_groups[aid] as Array).append(rec)
		else:
			def_hp += int(u.get("hp", 0))
			def_members += int(u.get("members", 0))
			var aid2: String = str(u.get("army_id", "garrison"))
			if aid2 == "garrison":
				def_garrison.append(rec)
			else:
				if not def_groups.has(aid2):
					def_groups[aid2] = []
				(def_groups[aid2] as Array).append(rec)
	for aid3 in (battle.get("attacker_armies", []) as Array):
		var a: Dictionary = _army_ref(str(aid3))
		if a.is_empty():
			continue
		var surv: Array = atk_groups.get(str(aid3), [])
		if surv.is_empty():
			_remove_army(str(aid3))
		else:
			a["units"] = surv
			a["moved"] = true
			if attacker_won:
				a["region"] = region_id
	var def_army_ids: Array = []
	for uv0 in units:
		if typeof(uv0) != TYPE_DICTIONARY:
			continue
		var d0: Dictionary = uv0
		if str(d0.get("side", "")) == "defender":
			var aid0: String = str(d0.get("army_id", "garrison"))
			if aid0 != "garrison" and not def_army_ids.has(aid0):
				def_army_ids.append(aid0)
	def_army_ids.sort()
	for aid4 in def_army_ids:
		var a2: Dictionary = _army_ref(str(aid4))
		if a2.is_empty():
			continue
		var surv2: Array = def_groups.get(str(aid4), [])
		if surv2.is_empty():
			_remove_army(str(aid4))
		else:
			a2["units"] = surv2
			if attacker_won:
				var to: String = _retreat_army_target(str(aid4), defender, region_id)
				if to == "":
					_remove_army(str(aid4))
				else:
					a2["region"] = to
	var g: Array = _garrison_ref(defender, region_id)
	g.clear()
	if not attacker_won:
		for gu in def_garrison:
			g.append(gu)
	var outcome: Dictionary = _apply_conquest_and_prestige(attacker, defender, region_id, attacker_won)
	var start_atk: int = int(battle.get("attacker_start_hp", 0))
	var start_def: int = int(battle.get("defender_start_hp", 0))
	var atk_lost_list: Array = []
	var def_lost_list: Array = []
	var atk_start_counts: Dictionary = {}
	var def_start_counts: Dictionary = {}
	for uv in units:
		if typeof(uv) != TYPE_DICTIONARY:
			continue
		var c: Dictionary = uv
		if str(c.get("side", "")) == "attacker":
			var u1: String = str(c.get("unit_id", ""))
			atk_start_counts[u1] = int(atk_start_counts.get(u1, 0)) + 1
		else:
			var u2: String = str(c.get("unit_id", ""))
			def_start_counts[u2] = int(def_start_counts.get(u2, 0)) + 1
	for aid5 in atk_groups.keys():
		for rec2 in (atk_groups[aid5] as Array):
			var uid: String = str((rec2 as Dictionary).get("unit_id", ""))
			if atk_start_counts.has(uid):
				atk_start_counts[uid] = int(atk_start_counts[uid]) - 1
	for aid6 in def_groups.keys():
		for rec3 in (def_groups[aid6] as Array):
			var uid2: String = str((rec3 as Dictionary).get("unit_id", ""))
			if def_start_counts.has(uid2):
				def_start_counts[uid2] = int(def_start_counts[uid2]) - 1
	for rec4 in def_garrison:
		var uid3: String = str((rec4 as Dictionary).get("unit_id", ""))
		if def_start_counts.has(uid3):
			def_start_counts[uid3] = int(def_start_counts[uid3]) - 1
	for k in atk_start_counts.keys():
		var n1: int = int(atk_start_counts[k])
		if n1 > 0:
			atk_lost_list.append("%d × %s" % [n1, get_unit_name(str(k))])
	for k2 in def_start_counts.keys():
		var n2: int = int(def_start_counts[k2])
		if n2 > 0:
			def_lost_list.append("%d × %s" % [n2, get_unit_name(str(k2))])
	# --- R6: resumen de retirada y penalización de prestigio al perdedor que huyó
	var loser: String = defender if attacker_won else attacker
	var loser_side: String = "defender" if attacker_won else "attacker"
	var winner_side: String = "attacker" if attacker_won else "defender"
	var ret_by_side: Dictionary = {}
	for side in ["attacker", "defender"]:
		var started: int = 0
		var escaped: int = 0
		var failed: int = 0
		var fleeing: int = 0
		var routed: int = 0
		var escaped_units: Array = []
		for uv2 in units:
			if typeof(uv2) != TYPE_DICTIONARY:
				continue
			var uu2: Dictionary = uv2
			if str(uu2.get("side", "")) != side:
				continue
			if bool(uu2.get("retreat_penalty_applied", false)) or bool(uu2.get("retreat_failed", false)) or bool(uu2.get("retreated", false)):
				started += 1
			if bool(uu2.get("retreated", false)):
				escaped += 1
				escaped_units.append(str(uu2.get("unit_id", "")))
			if bool(uu2.get("retreat_failed", false)) and not bool(uu2.get("retreated", false)):
				failed += 1
			if bool(uu2.get("retreating", false)) and bool(uu2.get("alive", true)):
				fleeing += 1
			if bool(uu2.get("routed", false)):
				routed += 1
		ret_by_side[side] = {"started": started, "escaped": escaped, "failed": failed, "fleeing": fleeing, "routed": routed, "escaped_units": escaped_units}
	var retreat_penalty: int = 0
	var retreat_prestige_loss: int = 0
	if int((ret_by_side[loser_side] as Dictionary).get("escaped", 0)) > 0:
		retreat_penalty = _cfg_int("battle.n3.retreat.prestige_penalty", 2)
		retreat_prestige_loss = retreat_penalty
		_change_prestige(loser, -retreat_penalty)
	var report: Dictionary = {
		"id": str(battle.get("id", "")),
		"type": "N3",
		"attacker": attacker,
		"defender": defender,
		"region_id": region_id,
		"region_name": state.get_region_name(region_id) if state != null else region_id,
		"attacker_name": state.get_faction_name(attacker) if state != null else attacker,
		"defender_name": state.get_faction_name(defender) if state != null else defender,
		"attacker_power": 0.0,
		"defender_power": 0.0,
		"rounds": [],
		"round_count": int(battle.get("round", 0)),
		"winner": winner,
		"attacker_won": attacker_won,
		"attacker_start_hp": start_atk,
		"defender_start_hp": start_def,
		"attacker_remaining_hp": atk_hp,
		"defender_remaining_hp": def_hp,
		"attacker_losses": start_atk - atk_hp,
		"defender_losses": start_def - def_hp,
		"attacker_start_members": int(battle.get("attacker_start_members", 0)),
		"defender_start_members": int(battle.get("defender_start_members", 0)),
		"attacker_remaining_members": atk_members,
		"defender_remaining_members": def_members,
		"attacker_members_lost": int(battle.get("attacker_start_members", 0)) - atk_members,
		"defender_members_lost": int(battle.get("defender_start_members", 0)) - def_members,
		"attacker_units_lost": atk_lost_list,
		"defender_units_lost": def_lost_list,
		"region_captured": bool(outcome.get("captured", false)),
		"loot_gold": int(outcome.get("loot", 0)),
		"prestige_gain": int(outcome.get("gain", 0)),
		"prestige_loss": int(outcome.get("loss", 0)),
		"retreat": {
			"by_side": ret_by_side,
			"loser": loser,
			"loser_escaped": int((ret_by_side[loser_side] as Dictionary).get("escaped", 0)),
			"prestige_loss": retreat_prestige_loss,
			"morale_penalty_per_order": _cfg_int("battle.n3.retreat.morale_penalty", 10),
			"pursuit_morale_penalty": _cfg_int("battle.n3.retreat.pursuit_morale_penalty", 5),
		},
		"war_declared": bool(battle.get("war_declared", false)),
		"turn": _turn_index(),
		"season_label": _season_label(),
		"commands_log": (battle.get("log", []) as Array).duplicate(true),
		"log": (battle.get("log", []) as Array).duplicate(true),
		"events": (battle.get("events", []) as Array).duplicate(true),
		"event_seq": int(battle.get("event_seq", 0)),
	}
	# --- R6: generales, heridas deterministas, resultado/victoria
	report["quality"] = (battle.get("quality", {}) as Dictionary).duplicate(true) if typeof(battle.get("quality", {})) == TYPE_DICTIONARY else {}
	report["generals"] = (battle.get("generals", {"attacker": [], "defender": []}) as Dictionary).duplicate(true) if typeof(battle.get("generals", {})) == TYPE_DICTIONARY else {}
	report["side_generals"] = (battle.get("side_generals", {"attacker": {}, "defender": {}}) as Dictionary).duplicate(true) if typeof(battle.get("side_generals", {})) == TYPE_DICTIONARY else {}
	var atk_standing: int = 0
	var def_standing: int = 0
	for uv3 in units:
		if typeof(uv3) != TYPE_DICTIONARY:
			continue
		var uu3: Dictionary = uv3
		if not bool(uu3.get("alive", true)) or bool(uu3.get("retreated", false)):
			continue
		if str(uu3.get("side", "")) == "attacker":
			atk_standing += 1
		else:
			def_standing += 1
	battle["phase"] = "finished"
	_finalize_battle_generals(battle, report, winner, start_atk, atk_hp, start_def, def_hp, {"attacker": atk_standing == 0, "defender": def_standing == 0})
	_apply_victory_fields(report, "N3")
	var end_t: float = 0.0
	var evs_now: Variant = battle.get("events", [])
	if typeof(evs_now) == TYPE_ARRAY and not (evs_now as Array).is_empty():
		end_t = float(((evs_now as Array)[(evs_now as Array).size() - 1] as Dictionary).get("t", 0.0)) + 0.5
	_emit(battle, "battle_end", {"winner": winner, "attacker_won": attacker_won, "result": str(report.get("result", "")), "victory_trigger": bool(report.get("victory_trigger", false))}, end_t)
	report["events"] = (battle.get("events", []) as Array).duplicate(true)
	report["event_seq"] = int(battle.get("event_seq", 0))
	battle["result"] = report.duplicate(true)
	_mil()["battle"] = {}
	_record_battle(report)
	return report


# ---------------------------------------------------------------------------
# Resolución trimestral: IA militar y mantenimiento
# ---------------------------------------------------------------------------

func on_turn_begin() -> void:
	_ensure_loaded()
	var m: Dictionary = _mil()
	if m.is_empty():
		return
	m["quarter_reports"] = []
	m["quarter_wars"] = []
	# R7 §6: el contador de reclutamiento por provincia/trimestre se reinicia
	# al comenzar cada trimestre de juego.
	m["recruit_counts"] = {}
	# R7 §5: si new_campaign_game no pudo sembrar los ejércitos iniciales
	# (Military aún no disponible), se siembran aquí una sola vez.
	if not bool(m.get("initial_armies_seeded", true)):
		seed_initial_armies()
	var armies: Variant = m.get("armies", [])
	if typeof(armies) == TYPE_ARRAY:
		for av in (armies as Array):
			if typeof(av) == TYPE_DICTIONARY:
				(av as Dictionary)["moved"] = false
	# R6: recuperación trimestral de generales heridos: +1 vigor (hasta vigor_max)
	# por trimestre y 1 herida curada cada `wound_heal_quarters` trimestres. No
	# consume RNG del jugador.
	m["general_recovery"] = _recover_generals()


## R5: mantenimiento de ejércitos de una facción (misma fórmula que el
## jugador): `gold_per_army_per_quarter` por ejército + `gold_per_unit_per_quarter`
## por unidad. Las guarniciones no pagan (igual que el jugador).
func get_army_upkeep(faction_id: String) -> int:
	var count: int = 0
	var units: int = 0
	for a in get_armies(faction_id):
		count += 1
		units += ((a as Dictionary).get("units", []) as Array).size()
	return count * _cfg_int("maintenance.gold_per_army_per_quarter", 10) + units * _cfg_int("maintenance.gold_per_unit_per_quarter", 2)


## R5: aplica el mantenimiento de ejércitos de `faction_id` (IA o jugador) con
## tope en el tesoro disponible. Devuelve lo pagado.
func apply_army_upkeep(faction_id: String) -> int:
	var state: GameState = _state()
	if state == null or faction_id == "":
		return 0
	var upkeep: int = get_army_upkeep(faction_id)
	if upkeep <= 0:
		return 0
	var available: int = maxi(0, _faction_treasury(faction_id))
	var paid: int = mini(upkeep, available)
	if paid > 0:
		_change_treasury(faction_id, -paid)
	return paid


func _apply_player_army_upkeep() -> int:
	var state: GameState = _state()
	if state == null:
		return 0
	var paid: int = apply_army_upkeep(state.player_faction)
	if paid > 0 and typeof(state.economy) == TYPE_DICTIONARY:
		var ledger: Variant = state.economy.get("quarter_ledger", null)
		if typeof(ledger) == TYPE_DICTIONARY:
			(ledger as Dictionary)["upkeep_gold"] = int((ledger as Dictionary).get("upkeep_gold", 0)) + paid
	return paid


func _ai_unit_choice(faction_id: String, posture: String, budget: int) -> String:
	# R5: preferencia por postura; elige la primera unidad asequible con el
	# presupuesto disponible (oro de reclutamiento, igual que el jugador).
	var prefs: Array = []
	if posture == "agresiva":
		if budget >= 150:
			prefs = ["men_at_arms", "mounted_sergeants", "crossbowmen", "militia_spearman"]
		else:
			prefs = ["mounted_sergeants", "militia_spearman"]
	elif posture == "defensiva":
		prefs = ["crossbowmen", "militia_spearman", "longbowman"]
	else:
		prefs = ["crossbowmen", "mounted_sergeants", "militia_spearman"]
	for uid in prefs:
		var unit: Dictionary = get_unit(str(uid))
		if not unit.is_empty() and int(unit.get("cost_gold", 999999)) <= budget:
			return str(unit.get("id", ""))
	for uid2 in _unit_order:
		var u2: Dictionary = get_unit(str(uid2))
		if not u2.is_empty() and int(u2.get("cost_gold", 999999)) <= budget:
			return str(uid2)
	return ""


## R5: facciones que juegan el turno militar de IA. En partida normal son las
## 13 facciones no jugadoras con regiones; con `State.ai_only` también la
## facción del jugador (simulación sin jugador).
func _resolve_ai_military(turn: int) -> Dictionary:
	var state: GameState = _state()
	var summary: Dictionary = {}
	if state == null:
		return summary
	_ai_clear_caches()
	var include_player: bool = bool(state.get("ai_only"))
	var ai_ids: Array = []
	for fid_v in state.factions.keys():
		var fid: String = str(fid_v)
		if not state.is_faction_active(fid):
			continue
		if fid == state.player_faction and not include_player:
			continue
		ai_ids.append(fid)
	ai_ids.sort()
	for fid2 in ai_ids:
		summary[fid2] = _ai_faction_turn(fid2, turn)
	return summary


## R5: potencia militar de la facción (ejércitos + 50 % de guarniciones, misma
## fórmula que Diplomacy.get_power). Sin RNG.
func _ai_power(faction_id: String) -> float:
	if _ai_power_cache.has(faction_id):
		return float(_ai_power_cache[faction_id])
	var total: float = 0.0
	for av in get_armies(faction_id):
		var army: Dictionary = av
		var rid: String = str(army.get("region", ""))
		total += get_army_power(army, rid, false, "N1")
	for rid_var in _ai_owned(faction_id):
		var rid2: String = str(rid_var)
		var g: Array = get_garrison(faction_id, rid2)
		if not g.is_empty():
			total += 0.5 * _units_power(faction_id, g, rid2, false, "N1")
	_ai_power_cache[faction_id] = total
	return total


## R5: regiones propias de `fid` con caché por trimestre (se invalida al
## conquistar). Devuelve el array canónico de `GameState.get_owned_region_ids`.
func _ai_owned(fid: String) -> Array:
	if _ai_owned_cache.has(fid):
		return _ai_owned_cache[fid] as Array
	var state: GameState = _state()
	var owned: Array = state.get_owned_region_ids(fid) if state != null else []
	_ai_owned_cache[fid] = owned
	return owned


## R5: distancias por territorio propio desde `from_rid` (BFS determinista con
## vecinos ordenados), cacheadas por facción y origen. {rid: pasos}.
func _ai_distances(fid: String, from_rid: String) -> Dictionary:
	if _ai_dist_cache.has(fid):
		var per_from: Dictionary = _ai_dist_cache[fid]
		if per_from.has(from_rid):
			return per_from[from_rid] as Dictionary
	var state: GameState = _state()
	var dists: Dictionary = {}
	if state == null or from_rid == "":
		return dists
	dists[from_rid] = 0
	var frontier: Array = [from_rid]
	var dist: int = 0
	while not frontier.is_empty():
		dist += 1
		var next_frontier: Array = []
		for cur_v in frontier:
			var cur: String = str(cur_v)
			var neighbors: Array = (state.get_region(cur).get("adjacent", []) as Array).duplicate()
			neighbors.sort()
			for nb_v in neighbors:
				var nb: String = str(nb_v)
				if dists.has(nb):
					continue
				if str(state.get_region(nb).get("faction", "")) != fid:
					continue
				dists[nb] = dist
				next_frontier.append(nb)
		frontier = next_frontier
	if not _ai_dist_cache.has(fid):
		_ai_dist_cache[fid] = {}
	(_ai_dist_cache[fid] as Dictionary)[from_rid] = dists
	return dists


## R5: región núcleo (capital si sigue en poder de la facción; si no, la región
## propia de mayor base_wealth, empate por id). Es el objetivo de la defensa
## del núcleo.
func _ai_capital_region(fid: String) -> String:
	var state: GameState = _state()
	if state == null:
		return ""
	var owned: Array = _ai_owned(fid)
	if owned.is_empty():
		return ""
	var cap: String = str(state.get_faction(fid).get("capital", ""))
	if cap != "" and owned.has(cap):
		return cap
	var best_rid: String = ""
	var best_wealth: int = -1
	for rid_var in owned:
		var rid: String = str(rid_var)
		var wealth: int = int(state.get_region(rid).get("base_wealth", 0))
		if wealth > best_wealth or (wealth == best_wealth and (best_rid == "" or rid < best_rid)):
			best_wealth = wealth
			best_rid = rid
	return best_rid


func _ai_is_border_region(fid: String, rid: String) -> bool:
	var state: GameState = _state()
	if state == null:
		return false
	var region: Dictionary = state.get_region(rid)
	for nb in (region.get("adjacent", []) as Array):
		var owner: String = str(state.get_region(str(nb)).get("faction", ""))
		if owner != "" and owner != fid:
			return true
	return false


## Regiones extranjeras (activas) adyacentes a `rid`, orden alfabético.
func _ai_foreign_neighbors(fid: String, rid: String) -> Array:
	var state: GameState = _state()
	var out: Array = []
	if state == null:
		return out
	var region: Dictionary = state.get_region(rid)
	for nb in (region.get("adjacent", []) as Array):
		var nrid: String = str(nb)
		var nregion: Dictionary = state.get_region(nrid)
		if nregion.is_empty():
			continue
		var owner: String = str(nregion.get("faction", ""))
		if owner == "" or owner == fid:
			continue
		if state.is_faction_eliminated(owner) or _ai_owned(owner).is_empty():
			continue
		out.append(nrid)
	out.sort()
	return out


## R5: ¿puede la IA atacar a `owner`? (no aliado, no vasallo/señor, no paz forzosa).
func _ai_target_allowed(fid: String, owner: String) -> bool:
	if owner == "" or owner == fid:
		return false
	var key: String = fid + "|" + owner
	if _ai_allowed_cache.has(key):
		return bool(_ai_allowed_cache[key])
	var state: GameState = _state()
	if state == null or not state.factions.has(owner):
		return false
	if state.is_faction_eliminated(owner) or _ai_owned(owner).is_empty():
		return false
	var allowed: bool = true
	var dip: Node = get_node_or_null("/root/Diplomacy")
	if dip != null:
		if dip.has_method("are_allied") and bool(dip.call("are_allied", fid, owner)):
			allowed = false
		if dip.has_method("are_peace_forced") and bool(dip.call("are_peace_forced", fid, owner)):
			allowed = false
		if dip.has_method("get_liege") and str(dip.call("get_liege", fid)) == owner:
			allowed = false
		if dip.has_method("is_vassal_of") and bool(dip.call("is_vassal_of", owner, fid)):
			allowed = false
	_ai_allowed_cache[key] = allowed
	return allowed


## R5: casus belli ligero de la IA contra `owner`:
##   - casus ya registrado en diplomacia (tributo impagado, paz rota, …);
##   - "reclaim": una región arrebatada a `fid` sigue en poder de `owner`;
##   - "weak_neighbor": nuestro poder supera al suyo por weak_neighbor_ratio.
## Devuelve "" si no hay justificación.
func _ai_casus_reason(fid: String, owner: String) -> String:
	var state: GameState = _state()
	if state == null:
		return ""
	var dip: Node = get_node_or_null("/root/Diplomacy")
	if dip != null and dip.has_method("get_casus_belli"):
		var cb: Dictionary = dip.call("get_casus_belli", fid, owner)
		if not cb.is_empty():
			return str(cb.get("reason", "casus_belli"))
	var occ_v: Variant = _mil().get("occupations", {})
	if typeof(occ_v) == TYPE_DICTIONARY:
		for rid_var in (occ_v as Dictionary).keys():
			var o: Variant = (occ_v as Dictionary)[rid_var]
			if typeof(o) != TYPE_DICTIONARY:
				continue
			if str((o as Dictionary).get("by", "")) == owner and str((o as Dictionary).get("from", "")) == fid:
				if str(state.get_region(str(rid_var)).get("faction", "")) == owner:
					return "reclaim"
	var pf: float = _ai_power(fid)
	var po: float = _ai_power(owner)
	if pf > 0.0 and po * _cfg_float("ai.weak_neighbor_ratio", 1.25) <= pf:
		return "weak_neighbor"
	# Reclamación fronteriza: un vecino con el que no hay relación cordial.
	# Es el casus belli ligero de GK2; las relaciones altas (agasajos/alianzas)
	# lo neutralizan.
	if dip != null and dip.has_method("get_relation"):
		var rel: int = int(dip.call("get_relation", fid, owner))
		if rel < _cfg_int("ai.claim_relation_threshold", 20):
			return "claims"
	return ""


## R5: ratio de ataque mínimo para DECLARAR la guerra según postura (las
## defensivas solo declaran con superioridad clara y casus belli; las agresivas
## se conforman con una ventaja ligera).
func _ai_declare_ratio(posture: String) -> float:
	if posture == "agresiva":
		return _cfg_float("ai.declare_ratio_agresiva", 1.15)
	if posture == "defensiva":
		return _cfg_float("ai.declare_ratio_defensiva", 1.60)
	return _cfg_float("ai.declare_ratio_equilibrada", 1.30)


## R5: memoria anual de la IA militar para `fid` ({year, attacks, wars}).
## Se reinicia sola al cambiar el año; persiste en `military.ai_year`.
func _ai_year_ref(fid: String) -> Dictionary:
	var state: GameState = _state()
	var m: Dictionary = _mil()
	if typeof(m.get("ai_year")) != TYPE_DICTIONARY:
		m["ai_year"] = {}
	var table: Dictionary = m["ai_year"]
	var year_now: int = state.year if state != null else START_YEAR
	if not table.has(fid) or typeof(table[fid]) != TYPE_DICTIONARY:
		table[fid] = {"year": year_now, "attacks": 0, "wars": 0}
	var ref: Dictionary = table[fid]
	if int(ref.get("year", -1)) != year_now:
		ref["year"] = year_now
		ref["attacks"] = 0
		ref["wars"] = 0
	return ref


## R5: guerras declaradas por `fid` en el año en curso (cupo anual).
func _ai_wars_declared_year(fid: String) -> int:
	return int(_ai_year_ref(fid).get("wars", 0))


## R5: ataques ejecutados por `fid` en el año en curso (cupo anual).
func _ai_attacks_year(fid: String) -> int:
	return int(_ai_year_ref(fid).get("attacks", 0))


## R5: conquistas de `fid` a `owner` en la guerra actual (ocupaciones con
## `by=fid`, `from=owner` desde `since_turn` de la guerra). Limita el botín de
## cada guerra (`ai.max_conquests_per_war`) para que la IA busque paz en vez
## de aniquilar sistemáticamente al vecino.
func _ai_conquests_in_war(fid: String, owner: String) -> int:
	var ckey: String = fid + "|" + owner
	if _ai_conquest_cache.has(ckey):
		return int(_ai_conquest_cache[ckey])
	var war_since: int = -1
	for wv in get_wars(fid):
		if typeof(wv) != TYPE_DICTIONARY:
			continue
		var w: Dictionary = wv
		var wa: String = str(w.get("a", ""))
		var wb: String = str(w.get("b", ""))
		if (wa == fid and wb == owner) or (wa == owner and wb == fid):
			war_since = int(w.get("since_turn", 0))
			break
	if war_since < 0:
		_ai_conquest_cache[ckey] = 0
		return 0
	var count: int = 0
	var state: GameState = _state()
	if state == null:
		return 0
	var clog_v: Variant = _mil().get("conquest_log", [])
	if typeof(clog_v) == TYPE_ARRAY:
		for item in (clog_v as Array):
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var e: Dictionary = item
			if str(e.get("by", "")) == fid and str(e.get("from", "")) == owner and int(e.get("turn", -1)) >= war_since:
				count += 1
	_ai_conquest_cache[ckey] = count
	return count


## R5: tipo de batalla headless que usa la IA: N2 en ciudad, N1 en campo
## (N3 queda para el jugador; la IA no deja batallas pendientes).
func _ai_battle_type(target_region_id: String) -> String:
	var state: GameState = _state()
	if state == null:
		return "N1"
	if str(state.get_region(target_region_id).get("terrain", "")) == str(_cfg("battle.selector.siege_terrain", "city")):
		return "N2"
	return "N1"


## R5: ids de ejércitos con unidades de `fid` en `rid` (orden alfabético).
func _ai_army_ids_in_region(fid: String, rid: String, only_unmoved: bool = true) -> Array:
	var out: Array = []
	for av in get_armies(fid):
		var a: Dictionary = av
		if str(a.get("region", "")) != rid:
			continue
		if only_unmoved and bool(a.get("moved", false)):
			continue
		if (a.get("units", []) as Array).is_empty():
			continue
		out.append(str(a.get("id", "")))
	out.sort()
	return out


## R5: ratio de poder atacante/defensor para `army_ids` contra `target_rid`
## (misma fórmula de poder N1/N2 que la batalla real; sin RNG).
func _ai_ratio(fid: String, target_rid: String, army_ids: Array, battle_type: String) -> float:
	var state: GameState = _state()
	if state == null:
		return 0.0
	var owner: String = str(state.get_region(target_rid).get("faction", ""))
	var atk_units: Array = []
	for aid in army_ids:
		var a: Dictionary = _army_ref(str(aid))
		for uv in (a.get("units", []) as Array):
			if typeof(uv) == TYPE_DICTIONARY:
				atk_units.append(_unit_copy(uv, str(aid)))
	if atk_units.is_empty():
		return 0.0
	var def_units: Array = (_defender_units_for_region(target_rid, owner).get("units", []) as Array)
	var atk_power: float = _units_power(fid, atk_units, target_rid, false, battle_type)
	var def_power: float = _units_power(owner, def_units, target_rid, true, battle_type)
	if def_power <= 0.001:
		return 999.0 if atk_power > 0.0 else 0.0
	return atk_power / def_power


## R5: elige el mejor ataque disponible para `fid` (guerra ya en curso con
## ratio >= at_war_ratio; guerra nueva solo con casus belli, cupo anual y ratio
## >= declare_ratio de la postura). Devuelve {} si no hay ataque rentable.
## R5: poder defensivo actual de `target_rid` (unidades defensoras + terreno +
## muro/ciudad si es N2), con la misma fórmula que la batalla real. Sin RNG.
func _ai_defense_power(target_rid: String) -> float:
	var state: GameState = _state()
	if state == null:
		return 0.01
	var owner: String = str(state.get_region(target_rid).get("faction", ""))
	var def_units: Array = (_defender_units_for_region(target_rid, owner).get("units", []) as Array)
	var btype: String = _ai_battle_type(target_rid)
	var total: float = _units_power(owner, def_units, target_rid, true, btype)
	return maxf(total, 0.01)


## R5: candidatos de ataque de `fid` (uno por región enemiga fronteriza):
##   - solo objetivos permitidos (no aliado, no vasallo/señor, no paz forzosa);
##   - guerra en curso con botín disponible (`max_conquests_per_war`) o guerra
##     nueva con casus belli y cupo anual (`max_new_wars_per_year`);
##   - `army_ids`: todos los ejércitos propios sin mover adyacentes al objetivo
##     (pueden concentrarse desde varias regiones propias);
##   - `ratio`: poder atacante / poder defensor con la fórmula N1/N2 real.
func _ai_build_attack_candidates(fid: String, turn: int, posture: String) -> Array:
	var state: GameState = _state()
	var out: Array = []
	if state == null:
		return out
	var quotas: int = _cfg_int("ai.max_new_wars_per_year_aggressive", 2) if posture == "agresiva" else _cfg_int("ai.max_new_wars_per_year", 1)
	var used_wars: int = _ai_wars_declared_year(fid)
	var min_turn: int = _cfg_int("ai.attack_min_turn", 6)
	var conquest_cap: int = _cfg_int("ai.max_conquests_per_war", 1)
	var seen: Dictionary = {}
	for rid_v in _ai_owned(fid):
		var rid: String = str(rid_v)
		for tgt_v in _ai_foreign_neighbors(fid, rid):
			var tgt: String = str(tgt_v)
			if seen.has(tgt):
				continue
			var owner: String = str(state.get_region(tgt).get("faction", ""))
			if not _ai_target_allowed(fid, owner):
				continue
			# R5: la IA no mueve tropas ofensivas en los primeros trimestres
			# (attack_min_turn); así no altera los escenarios cortos de R2/R3.
			if turn < min_turn:
				continue
			var at_war: bool = are_at_war(fid, owner)
			var casus: String = ""
			if at_war:
				if _ai_conquests_in_war(fid, owner) >= conquest_cap:
					continue
			else:
				if used_wars >= quotas:
					continue
				casus = _ai_casus_reason(fid, owner)
				if casus == "":
					continue
			seen[tgt] = true
			# Regiones propias adyacentes al objetivo (zonas de concentración).
			var adj_own: Array = []
			var tgt_adj: Array = state.get_region(tgt).get("adjacent", []) if typeof(state.get_region(tgt).get("adjacent", [])) == TYPE_ARRAY else []
			for r2_v in _ai_owned(fid):
				var r2: String = str(r2_v)
				if tgt_adj.has(r2):
					adj_own.append(r2)
			adj_own.sort()
			var ids: Array = []
			for r3_v in adj_own:
				for aid_v in _ai_army_ids_in_region(fid, str(r3_v), true):
					var aid: String = str(aid_v)
					if not ids.has(aid):
						ids.append(aid)
			ids.sort()
			var btype: String = _ai_battle_type(tgt)
			out.append({
				"target": tgt,
				"owner": owner,
				"at_war": at_war,
				"casus": casus,
				"btype": btype,
				"adjacent_regions": adj_own,
				"army_ids": ids,
				"ratio": _ai_ratio(fid, tgt, ids, btype),
				"defense": _ai_defense_power(tgt),
				"wealth": float(state.get_region(tgt).get("base_wealth", 0)),
			})
	return out


## R5: candidatos de ataque con caché por facción (se invalida al conquistar
## o al empezar el trimestre). Evita recalcular el poder defensor en el mismo
## turno para la fase de ataque y la de movimiento.
func _ai_attack_candidates(fid: String, turn: int, posture: String) -> Array:
	if _ai_cand_cache.has(fid):
		return _ai_cand_cache[fid] as Array
	var out: Array = _ai_build_attack_candidates(fid, turn, posture)
	_ai_cand_cache[fid] = out
	return out


## R5: elige el mejor ataque disponible para `fid`:
##   - guerra ya en curso con ratio >= at_war_ratio;
##   - guerra nueva solo con casus belli, cupo anual y ratio >= declare_ratio.
## El ataque concentra todos los ejércitos sin mover adyacentes al objetivo.
func _ai_choose_attack(fid: String, turn: int, posture: String) -> Dictionary:
	if _ai_attacks_year(fid) >= _cfg_int("ai.max_attacks_per_year", 2):
		return {}
	var declare_ratio: float = _ai_declare_ratio(posture)
	var at_war_ratio: float = _cfg_float("ai.at_war_ratio", 1.3)
	var best: Dictionary = {}
	for c_v in _ai_attack_candidates(fid, turn, posture):
		var c: Dictionary = c_v
		if (c.get("army_ids", []) as Array).is_empty():
			continue
		var at_war: bool = bool(c.get("at_war", false))
		var threshold: float = at_war_ratio if at_war else declare_ratio
		var ratio: float = float(c.get("ratio", 0.0))
		if ratio < threshold:
			continue
		var score: float = ratio + float(c.get("wealth", 0)) * 0.005 + (0.35 if at_war else 0.0)
		var casus: String = str(c.get("casus", ""))
		if casus == "reclaim":
			score += 0.5
		elif casus == "weak_neighbor":
			score += 0.25
		if best.is_empty() or score > float(best.get("score", -999.0)):
			best = c.duplicate(true)
			best["score"] = score
	return best


## R5: plan de movimiento del turno. Prioridades:
##   1) defensa del núcleo si un ejército enemigo amenaza la capital (las
##      defensivas concentran todo; el resto envía al menos un ejército);
##   2) reparto greedy de ejércitos entre los objetivos más débiles (menor
##      poder defensivo), hasta `ai.armies_per_objective` por objetivo, para
##      concentrar fuerzas y no apelotonar todo el ejército en una sola plaza;
##   3) ejércitos sobrantes: frontera más cercana (defensivas, la más cercana
##      al núcleo).
## Devuelve {moves: {army_id: region_destino}, objective: region_id}.
func _ai_plan_movements(fid: String, turn: int, posture: String) -> Dictionary:
	var state: GameState = _state()
	var plan: Dictionary = {}
	var result: Dictionary = {"moves": plan, "objective": ""}
	if state == null:
		return result
	var core: String = _ai_capital_region(fid)
	var threatened: String = _ai_core_threatened(fid)
	var my_armies: Array = get_armies(fid)
	my_armies.sort_custom(func(x: Variant, y: Variant) -> bool: return str((x as Dictionary).get("id", "")) < str((y as Dictionary).get("id", "")))
	var movable: Array = []
	var sent_to_core: bool = false
	for av in my_armies:
		var a: Dictionary = av
		if bool(a.get("moved", false)) or (a.get("units", []) as Array).is_empty():
			continue
		movable.append(a)
		if str(a.get("region", "")) == core:
			sent_to_core = true
	var reserved: Dictionary = {}
	if threatened != "":
		for av in movable:
			var a: Dictionary = av
			var aid: String = str(a.get("id", ""))
			if str(a.get("region", "")) == threatened:
				sent_to_core = true
				continue
			if posture == "defensiva" or not sent_to_core:
				var step: String = _ai_path_next(fid, str(a.get("region", "")), threatened)
				if step != "":
					plan[aid] = step
					reserved[aid] = true
				sent_to_core = true
	# --- reparto greedy entre objetivos (más débiles primero) ----------------
	var candidates: Array = _ai_attack_candidates(fid, turn, posture)
	candidates.sort_custom(func(x: Variant, y: Variant) -> bool:
		var dx: float = float((x as Dictionary).get("defense", 0.0))
		var dy: float = float((y as Dictionary).get("defense", 0.0))
		if absf(dx - dy) > 0.001:
			return dx < dy
		var wx: float = float((x as Dictionary).get("wealth", 0.0))
		var wy: float = float((y as Dictionary).get("wealth", 0.0))
		if wx != wy:
			return wx > wy
		return str((x as Dictionary).get("target", "")) < str((y as Dictionary).get("target", ""))
	)
	if not candidates.is_empty():
		result["objective"] = str((candidates[0] as Dictionary).get("target", ""))
	var max_per_target: int = maxi(1, _cfg_int("ai.armies_per_objective", 3))
	var free_ids: Array = []
	for av in movable:
		var aid2: String = str((av as Dictionary).get("id", ""))
		if not reserved.has(aid2) and not plan.has(aid2):
			free_ids.append(aid2)
	for c_v in candidates:
		if free_ids.is_empty():
			break
		var c: Dictionary = c_v
		var adj: Array = c.get("adjacent_regions", [])
		var adjacent_count: int = 0
		for av in movable:
			var a2: Dictionary = av
			if free_ids.has(str(a2.get("id", ""))) and adj.has(str(a2.get("region", ""))):
				adjacent_count += 1
		var capacity: int = max_per_target - adjacent_count
		if capacity <= 0:
			continue
		# Ejércitos libres más cercanos a alguna región de concentración del objetivo.
		var pool: Array = []
		for av in movable:
			var a3: Dictionary = av
			var aid3: String = str(a3.get("id", ""))
			if not free_ids.has(aid3):
				continue
			var from: String = str(a3.get("region", ""))
			if adj.has(from):
				continue
			var best_stage: String = ""
			var best_dist: int = 9999
			for r_v in adj:
				var d: int = _ai_region_distance(fid, from, str(r_v))
				if d >= 0 and (d < best_dist or (d == best_dist and (best_stage == "" or str(r_v) < best_stage))):
					best_dist = d
					best_stage = str(r_v)
			if best_stage != "":
				pool.append({"aid": aid3, "from": from, "stage": best_stage, "dist": best_dist})
		pool.sort_custom(func(x: Variant, y: Variant) -> bool:
			if int((x as Dictionary).get("dist", 0)) != int((y as Dictionary).get("dist", 0)):
				return int((x as Dictionary).get("dist", 0)) < int((y as Dictionary).get("dist", 0))
			return str((x as Dictionary).get("aid", "")) < str((y as Dictionary).get("aid", ""))
		)
		var take: int = mini(capacity, pool.size())
		for i in range(take):
			var p: Dictionary = pool[i]
			var step2: String = _ai_path_next(fid, str(p.get("from", "")), str(p.get("stage", "")))
			if step2 != "":
				plan[str(p.get("aid", ""))] = step2
				free_ids.erase(str(p.get("aid", "")))
	# --- sobrantes: apostarse en frontera --------------------------------------
	for av in movable:
		var a4: Dictionary = av
		var aid4: String = str(a4.get("id", ""))
		if not free_ids.has(aid4) or plan.has(aid4):
			continue
		var from4: String = str(a4.get("region", ""))
		if threatened != "" and from4 == threatened:
			continue
		var border_dest: String = _ai_nearest_border(fid, from4, core if posture == "defensiva" else "")
		if border_dest != "" and border_dest != from4:
			var step3: String = _ai_path_next(fid, from4, border_dest)
			if step3 != "":
				plan[aid4] = step3
	return result


func _ai_region_distance(fid: String, from_rid: String, to_rid: String) -> int:
	if from_rid == to_rid:
		return 0
	return int(_ai_distances(fid, from_rid).get(to_rid, -1))


## R5: primer paso del camino más corto por territorio propio de `from_rid` a
## `dest_rid` ("" si ya está o no hay camino).
func _ai_path_next(fid: String, from_rid: String, dest_rid: String) -> String:
	if from_rid == dest_rid:
		return ""
	var state: GameState = _state()
	if state == null:
		return ""
	var dists: Dictionary = _ai_distances(fid, dest_rid)
	if not dists.has(from_rid):
		return ""
	var wanted: int = int(dists[from_rid]) - 1
	var neighbors: Array = (state.get_region(from_rid).get("adjacent", []) as Array).duplicate()
	neighbors.sort()
	for nb_v in neighbors:
		var nb: String = str(nb_v)
		if dists.has(nb) and int(dists[nb]) == wanted:
			return nb
	return ""


## R5: región propia adyacente al objetivo donde debe apostarse el ejército
## (mínima distancia por territorio propio desde `from_rid`; empate por id).
func _ai_staging_region(fid: String, target_rid: String, from_rid: String) -> String:
	var state: GameState = _state()
	if state == null:
		return ""
	var target: Dictionary = state.get_region(target_rid)
	var target_adj: Array = target.get("adjacent", []) if typeof(target.get("adjacent", [])) == TYPE_ARRAY else []
	var best: String = ""
	var best_dist: int = 9999
	var dists: Dictionary = _ai_distances(fid, from_rid)
	for rid_v in _ai_owned(fid):
		var rid: String = str(rid_v)
		if not target_adj.has(rid):
			continue
		var d: int = int(dists.get(rid, -1))
		if d < 0:
			continue
		if d < best_dist or (d == best_dist and (best == "" or rid < best)):
			best_dist = d
			best = rid
	return best


## R5: frontera propia más cercana. Defensiva: la más cercana al núcleo
## (`prefer_core`); resto: la más cercana a `from_rid`.
func _ai_nearest_border(fid: String, from_rid: String, prefer_core: String = "") -> String:
	var state: GameState = _state()
	if state == null:
		return ""
	var best: String = ""
	var best_dist: int = 9999
	var origin: String = prefer_core if prefer_core != "" else from_rid
	var dists: Dictionary = _ai_distances(fid, origin)
	for rid_v in _ai_owned(fid):
		var rid: String = str(rid_v)
		if not _ai_is_border_region(fid, rid):
			continue
		var d: int = int(dists.get(rid, -1))
		if d < 0:
			continue
		if d < best_dist or (d == best_dist and (best == "" or rid < best)):
			best_dist = d
			best = rid
	return best


## R5: ¿el núcleo está amenazado? Devuelve su id si hay algún ejército enemigo
## (de una facción en guerra) en una región adyacente; "" si no.
func _ai_core_threatened(fid: String) -> String:
	var state: GameState = _state()
	if state == null:
		return ""
	var core: String = _ai_capital_region(fid)
	if core == "":
		return ""
	var war_fids: Array = []
	for wv in get_wars(fid):
		if typeof(wv) != TYPE_DICTIONARY:
			continue
		var w: Dictionary = wv
		var wa: String = str(w.get("a", ""))
		var wb: String = str(w.get("b", ""))
		var other: String = wb if wa == fid else wa
		if other != "" and not war_fids.has(other):
			war_fids.append(other)
	if war_fids.is_empty():
		return ""
	var core_adj: Array = (state.get_region(core).get("adjacent", []) as Array)
	var armies_v: Variant = _mil().get("armies", [])
	if typeof(armies_v) == TYPE_ARRAY:
		for av in (armies_v as Array):
			if typeof(av) != TYPE_DICTIONARY:
				continue
			var a: Dictionary = av
			if not war_fids.has(str(a.get("faction", ""))):
				continue
			if (a.get("units", []) as Array).is_empty():
				continue
			if core_adj.has(str(a.get("region", ""))):
				return core
	return ""


## R5 — turno estratégico trimestral de una facción IA. Prioridades:
##   1) tesoro/ejército: recluta según tesoro y guerra (reserva, cupo, tope de
##      unidades), forma ejércitos hasta el máximo;
##   2) guerra: ataca si el ratio local supera el umbral (más exigente para
##      declarar; con casus belli y cupo anual de guerras nuevas);
##   3) defensa del núcleo: si un ejército enemigo amenaza el núcleo, las
##      defensivas concentran fuerzas allí y el resto deja al menos un ejército;
##   4) movimiento con objetivo: los ejércitos marchan por territorio propio
##      hacia la región de concentración frente al objetivo elegido;
##   5) sin objetivo: se aposta en la frontera (defensivas cerca del núcleo).
## Determinista: sin RNG; desempates por id/orden alfabético.
func _ai_faction_turn(fid: String, turn: int) -> Dictionary:
	var state: GameState = _state()
	var info: Dictionary = {"recruited": 0, "formed": 0, "moved": 0, "attacks": 0, "wars_declared": 0, "armies": 0, "objective": ""}
	if state == null or not state.is_faction_active(fid):
		return info
	var posture: String = get_faction_posture(fid)
	var owned: Array = _ai_owned(fid)
	if owned.is_empty():
		return info
	var reserve: int = _cfg_int("ai.reserve_gold", 800)
	var recruit_min: int = _cfg_int("ai.recruit_gold_min", 1000)
	var at_war: bool = not get_wars(fid).is_empty()
	var rich: bool = _faction_treasury(fid) >= _cfg_int("ai.rich_treasury", 5000)
	# --- 1) reclutamiento -----------------------------------------------------
	var max_recruit: int = _cfg_int("ai.recruit_max_per_quarter", 2)
	if at_war:
		max_recruit = maxi(max_recruit, _cfg_int("ai.recruit_max_war", 4))
	if rich:
		max_recruit = maxi(max_recruit, _cfg_int("ai.recruit_max_rich", 6))
	var total_units: int = 0
	for a0 in get_armies(fid):
		total_units += ((a0 as Dictionary).get("units", []) as Array).size()
	for rid0 in owned:
		total_units += _garrison_read(fid, str(rid0)).size()
	var unit_cap: int = _cfg_int("ai.max_units_total", 36)
	# Orden de preferencia: regiones fronterizas primero, luego interiores;
	# dentro de cada grupo, orden alfabético.
	var recruit_regions: Array = []
	var inner_regions: Array = []
	for rid_v in owned:
		var rid: String = str(rid_v)
		if _ai_is_border_region(fid, rid):
			recruit_regions.append(rid)
		else:
			inner_regions.append(rid)
	recruit_regions.sort()
	inner_regions.sort()
	recruit_regions.append_array(inner_regions)
	var cap_garrison: int = _cfg_int("recruitment.max_garrison_per_region", 6)
	# R7 §6: la IA tiene su propio cupo calibrado en R5 (recruit_max_per_quarter
	# /war/rich = 2/4/6 globales; tope de guarnición 6). `ai.recruit_max_per_region_per_quarter`
	# permite topar también por región/trimestre (4 = límite del jugador); por
	# defecto 6 (= sin restricción adicional) para no mover la simulación de
	# 100 años calibrada en R5 (probado con 4: mamluks quedaba sin guerra en 25 años).
	var region_limit: int = _cfg_int("ai.recruit_max_per_region_per_quarter", 6)
	var guard_recruit: int = 0
	while int(info["recruited"]) < max_recruit and total_units < unit_cap and guard_recruit < max_recruit * 4:
		guard_recruit += 1
		var treasury: int = _faction_treasury(fid)
		if treasury < recruit_min or treasury - reserve <= 0:
			break
		var uid: String = _ai_unit_choice(fid, posture, treasury - reserve)
		if uid == "":
			break
		var cost: int = int(get_unit(uid).get("cost_gold", 0))
		if cost <= 0 or cost > treasury - reserve:
			break
		var recruit_region: String = ""
		for rid2 in recruit_regions:
			if _garrison_read(fid, str(rid2)).size() < cap_garrison and get_recruit_used(fid, str(rid2)) < region_limit:
				recruit_region = str(rid2)
				break
		if recruit_region == "":
			break
		_change_treasury(fid, -cost)
		_garrison_ref(fid, recruit_region).append(_new_unit_instance(uid))
		_register_recruit(fid, recruit_region, 1)
		info["recruited"] = int(info["recruited"]) + 1
		total_units += 1
	# --- 2) formación de ejércitos --------------------------------------------
	var max_armies: int = _cfg_int("ai.max_armies", 3)
	if rich:
		max_armies = maxi(max_armies, _cfg_int("ai.max_armies_rich", 4))
	max_armies = mini(max_armies, _cfg_int("recruitment.max_armies_per_faction", 4))
	var max_units_army: int = _cfg_int("ai.max_units_per_army", 6)
	if rich:
		max_units_army = maxi(max_units_army, _cfg_int("ai.max_units_per_army_rich", 8))
	max_units_army = mini(max_units_army, _cfg_int("recruitment.max_units_per_army", 8))
	for rid3_v in recruit_regions:
		if _faction_army_count(fid) >= max_armies:
			break
		var rid3: String = str(rid3_v)
		var garrison2: Array = _garrison_ref(fid, rid3)
		if garrison2.is_empty():
			continue
		if garrison2.size() < 2 and _faction_army_count(fid) > 0:
			continue
		var take: int = mini(garrison2.size(), max_units_army)
		var units: Array = []
		for i in range(take):
			var uv: Variant = garrison2.pop_front()
			if typeof(uv) == TYPE_DICTIONARY:
				units.append((uv as Dictionary).duplicate(true))
		if units.is_empty():
			continue
		var army_id: String = _next_army_id()
		var army: Dictionary = {"id": army_id, "faction": fid, "region": rid3, "units": units, "moved": false, "morale": _cfg_int("army.base_morale", 70), "created_turn": turn}
		if typeof(_mil().get("armies")) != TYPE_ARRAY:
			_mil()["armies"] = []
		(_mil()["armies"] as Array).append(army)
		info["formed"] = int(info["formed"]) + 1
	# --- 3) ataques (guerra en curso o declaración con casus belli) -----------
	var attack_cap: int = _cfg_int("ai.max_attacks_per_quarter", 2)
	var attack_guard: int = 0
	while attack_guard < attack_cap:
		attack_guard += 1
		var plan: Dictionary = _ai_choose_attack(fid, turn, posture)
		if plan.is_empty():
			break
		var was_at_war: bool = bool(plan.get("at_war", false))
		if not was_at_war:
			var dip_cb: Node = get_node_or_null("/root/Diplomacy")
			if dip_cb != null and dip_cb.has_method("_add_casus_belli"):
				dip_cb.call("_add_casus_belli", fid, str(plan.get("owner", "")), str(plan.get("casus", "weak_neighbor")))
		var ok_atk: bool = _ai_attack(fid, str(plan.get("target", "")), plan.get("army_ids", []), not was_at_war)
		if not ok_atk:
			break
		info["attacks"] = int(info["attacks"]) + 1
		_ai_year_ref(fid)["attacks"] = int(_ai_year_ref(fid).get("attacks", 0)) + 1
		if not was_at_war:
			info["wars_declared"] = int(info["wars_declared"]) + 1
			_ai_year_ref(fid)["wars"] = int(_ai_year_ref(fid).get("wars", 0)) + 1
		info["objective"] = str(plan.get("target", ""))
	# --- 4) movimiento con objetivo / defensa del núcleo ----------------------
	var plan_info: Dictionary = _ai_plan_movements(fid, turn, posture)
	if str(plan_info.get("objective", "")) != "":
		info["objective"] = str(plan_info.get("objective", ""))
	var moves: Dictionary = plan_info.get("moves", {})
	var move_reserve: int = _cfg_int("ai.move_gold_reserve", 200)
	var move_cost: int = _cfg_int("move.gold_per_region", 30)
	var move_ids: Array = moves.keys()
	move_ids.sort()
	for aid_v in move_ids:
		var aid: String = str(aid_v)
		var army_ref: Dictionary = _army_ref(aid)
		if army_ref.is_empty() or bool(army_ref.get("moved", false)):
			continue
		var from_rid: String = str(army_ref.get("region", ""))
		var dest: String = str(moves[aid_v])
		if dest == "" or dest == from_rid:
			continue
		if str(state.get_region(dest).get("faction", "")) != fid:
			continue
		if _faction_treasury(fid) < move_reserve + move_cost:
			continue
		_change_treasury(fid, -move_cost)
		army_ref["region"] = dest
		army_ref["moved"] = true
		info["moved"] = int(info["moved"]) + 1
	info["armies"] = (get_armies(fid) as Array).size()
	return info


## R5: resuelve el ataque IA de forma headless (N1/N2, sin RNG). Si la facción
## no estaba en guerra, declara la guerra (auto-declare, como el jugador).
func _ai_attack(fid: String, target_rid: String, army_ids: Array, declare_war: bool) -> bool:
	var state: GameState = _state()
	if state == null:
		return false
	var target: Dictionary = state.get_region(target_rid)
	if target.is_empty():
		return false
	var owner: String = str(target.get("faction", ""))
	if owner == "" or owner == fid or not state.is_faction_active(fid) or not state.is_faction_active(owner):
		return false
	var dip_ai2: Node = get_node_or_null("/root/Diplomacy")
	if dip_ai2 != null:
		if dip_ai2.has_method("are_allied") and bool(dip_ai2.call("are_allied", fid, owner)):
			return false
		if dip_ai2.has_method("are_peace_forced") and bool(dip_ai2.call("are_peace_forced", fid, owner)):
			return false
		if dip_ai2.has_method("get_liege") and str(dip_ai2.call("get_liege", fid)) == owner:
			return false
		if dip_ai2.has_method("is_vassal_of") and bool(dip_ai2.call("is_vassal_of", owner, fid)):
			return false
	var war_declared: bool = false
	if not are_at_war(fid, owner):
		if not declare_war:
			return false
		var res: Dictionary = _declare_war(fid, owner)
		war_declared = bool(res.get("ok", false))
		if not war_declared:
			return false
	var btype: String = _ai_battle_type(target_rid)
	for aid in army_ids:
		var a: Dictionary = _army_ref(str(aid))
		if not a.is_empty():
			a["moved"] = true
	_resolve_field_battle(fid, owner, target_rid, army_ids, btype, false, war_declared)
	# R5: la conquista cambia dueños y poderes; se invalidan las cachés IA.
	_ai_clear_caches()
	return true

func resolve_quarter() -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	if state == null or not state.has_game or not state.is_campaign:
		return {}
	var turn: int = _turn_index()
	var ai_summary: Dictionary = _resolve_ai_military(turn)
	_mil()["ai_last"] = ai_summary.duplicate(true)
	# R5: con `ai_only` la facción del jugador es una IA más; su mantenimiento
	# de ejércitos se aplicó en `Economy.resolve_ai_economy` (apply_army_upkeep),
	# igual que el del resto de facciones. Sin duplicar cargos.
	var upkeep: int = 0 if bool(state.get("ai_only")) else _apply_player_army_upkeep()
	var reports: Array = []
	var qr: Variant = _mil().get("quarter_reports", [])
	if typeof(qr) == TYPE_ARRAY:
		reports = (qr as Array).duplicate(true)
	return {"turn": turn, "ai": ai_summary, "upkeep": upkeep, "reports": reports, "ledger": _ledger_snapshot()}


func _ledger_snapshot() -> Dictionary:
	var state: GameState = _state()
	if state == null or typeof(state.economy) != TYPE_DICTIONARY:
		return {}
	var value: Variant = state.economy.get("quarter_ledger", {})
	return (value as Dictionary).duplicate(true) if typeof(value) == TYPE_DICTIONARY else {}


func build_bulletin_lines(_econ_result: Dictionary = {}) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	var out: Dictionary = {"actions": [], "events": [], "annual": []}
	if state == null:
		return out
	var player: String = state.player_faction
	var reports: Variant = _mil().get("quarter_reports", [])
	var battles: int = 0
	var wars_player: int = 0
	var occupations: Array = []
	if typeof(reports) == TYPE_ARRAY:
		for rv in (reports as Array):
			if typeof(rv) != TYPE_DICTIONARY:
				continue
			var r: Dictionary = rv
			var attacker: String = str(r.get("attacker", ""))
			var defender: String = str(r.get("defender", ""))
			if attacker != player and defender != player:
				continue
			battles += 1
			var attacker_won: bool = bool(r.get("attacker_won", false))
			var own_won: bool = attacker_won if attacker == player else not attacker_won
			var btype_name: String = text("battles.types.%s" % str(r.get("type", "N1")).to_lower())
			var winner_name: String = str(r.get("attacker_name", attacker)) if attacker_won else str(r.get("defender_name", defender))
			var result_text: String = text("battles.victory", {"faction": winner_name}) if own_won else text("battles.defeat", {"faction": state.get_faction_name(player)})
			var own_losses: int = int(r.get("attacker_losses", 0)) if attacker == player else int(r.get("defender_losses", 0))
			var enemy_losses: int = int(r.get("defender_losses", 0)) if attacker == player else int(r.get("attacker_losses", 0))
			out["actions"].append(text("bulletin.lines.military_battle", {
				"region": str(r.get("region_name", r.get("region_id", ""))),
				"battle_type": btype_name,
				"result": result_text,
				"own_losses": own_losses,
				"enemy_losses": enemy_losses,
			}))
			if bool(r.get("region_captured", false)):
				var captured_region: String = str(r.get("region_name", r.get("region_id", "")))
				var occupier: String = str(r.get("attacker_name", attacker)) if attacker_won else str(r.get("defender_name", defender))
				occupations.append(captured_region)
				out["events"].append(text("bulletin.lines.military_occupation", {"region": captured_region, "faction": occupier}))
			elif defender == player and own_won:
				out["events"].append(text("bulletin.lines.military_defense", {"region": str(r.get("region_name", r.get("region_id", "")))}))
	var qw: Variant = _mil().get("quarter_wars", [])
	if typeof(qw) == TYPE_ARRAY:
		for wv in (qw as Array):
			if typeof(wv) != TYPE_DICTIONARY:
				continue
			var w: Dictionary = wv
			var a: String = str(w.get("a", ""))
			var b: String = str(w.get("b", ""))
			if a != player and b != player:
				continue
			wars_player += 1
			out["events"].append(text("bulletin.lines.military_war", {"a": state.get_faction_name(a), "b": state.get_faction_name(b)}))
	if battles > 0 or wars_player > 0:
		out["annual"].append(text("bulletin.lines.military_annual", {
			"battles": battles,
			"wars": wars_player,
			"occupations": ", ".join(occupations) if not occupations.is_empty() else text("battles.none"),
		}))
	return out
