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
	return value if value != key else text("errors.invalid_argument")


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
	return float(unit.get("attack", 1)) * (hp / hp_max) * morale_factor * fav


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
	var ch: Dictionary = _state_dynasty_character(faction_id, cid)
	if ch.is_empty():
		return 0
	return int(ch.get("command", 0))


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
	return {"unit_id": unit_id, "hp": int(health.get("cur", hp_max)), "hp_max": hp_max, "morale": int(unit.get("morale", 70))}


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
	if qty < 1 or qty > _cfg_int("recruitment.max_per_order", 3):
		return {"ok": false, "reason": "invalid_quantity"}
	var garrison: Array = _garrison_ref(faction_id, region_id)
	if garrison.size() + qty > _cfg_int("recruitment.max_garrison_per_region", 6):
		return {"ok": false, "reason": "garrison_full"}
	var cost_gold: int = int(unit.get("cost_gold", 0)) * qty
	var cost_pg: int = _cfg_int("recruitment.pg_cost", 1)
	var order_id: String = str(_cfg("recruitment.order_prefix", "military_recruit:")) + region_id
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
	return {"ok": true, "reason": "ok", "unit_id": unit_id, "qty": qty, "gold": cost_gold, "pg_cost": cost_pg, "region_id": region_id}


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
	return {
		"unit_id": str(uv.get("unit_id", "")),
		"hp": int(uv.get("hp", 0)),
		"hp_max": int(uv.get("hp_max", 1)),
		"morale": int(uv.get("morale", 10)),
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
				survivors.append({"unit_id": str((uv as Dictionary).get("unit_id", "")), "hp": int((uv as Dictionary).get("hp", 0)), "hp_max": int((uv as Dictionary).get("hp_max", 1)), "morale": int((uv as Dictionary).get("morale", 10))})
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
		var rec: Dictionary = {"unit_id": str(u.get("unit_id", "")), "hp": int(u.get("hp", 0)), "hp_max": int(u.get("hp_max", 1)), "morale": int(u.get("morale", 10))}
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
	_record_battle(report)
	return report


# ---------------------------------------------------------------------------
# Batalla táctica N3 (malla 4x3 = 12 tiles)
# ---------------------------------------------------------------------------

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


func _create_tactical_battle(attacker: String, defender: String, region_id: String, attacker_army_ids: Array, war_declared: bool) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	var cols: int = _cfg_int("battle.n3.cols", 4)
	var rows: int = _cfg_int("battle.n3.rows", 3)
	var grid: Variant = _cfg("tactical_grid", [])
	var tiles: Array = []
	for r in range(rows):
		for c in range(cols):
			var tile_name: String = "pastizal"
			if typeof(grid) == TYPE_ARRAY and r < (grid as Array).size() and typeof((grid as Array)[r]) == TYPE_ARRAY and c < ((grid as Array)[r] as Array).size():
				tile_name = str(((grid as Array)[r] as Array)[c])
			var tdef: Dictionary = _tile_def(tile_name)
			tiles.append({
				"col": c, "row": r, "tile": tile_name,
				"file": "res://content/tsb/art/" + str(tdef.get("file", "")),
				"move_cost": float(tdef.get("move_cost", 1)),
				"defense": int(tdef.get("defense", 0)),
				"passable": bool(tdef.get("passable", true)),
			})
	# R5: filas de despliegue válidas (solo celdas pasables) para cada bando.
	# Nunca se despliega una unidad sobre agua/montaña.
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
	var units: Array = []
	var idx: int = 0
	var atk_idx: int = 0
	for aid in attacker_army_ids:
		var a: Dictionary = _army_ref(str(aid))
		for uv in (a.get("units", []) as Array):
			if typeof(uv) != TYPE_DICTIONARY:
				continue
			var unit: Dictionary = get_unit(str((uv as Dictionary).get("unit_id", "")))
			if unit.is_empty():
				continue
			units.append({
				"idx": idx, "side": "attacker", "unit_id": str(unit.get("id", "")), "army_id": str(aid),
				"hp": int((uv as Dictionary).get("hp", 0)), "hp_max": int((uv as Dictionary).get("hp_max", 1)),
				"attack": int(unit.get("attack", 1)), "defense": int(unit.get("defense", 1)),
				"morale": int((uv as Dictionary).get("morale", 70)),
				"training": int(unit.get("training", 50)),
				"col": 0, "row": atk_spawn_rows[atk_idx % atk_spawn_rows.size()],
				"moved": false, "acted": false, "holding": false, "retreated": false, "alive": true,
			})
			idx += 1
			atk_idx += 1
	var def_idx: int = 0
	var def_army_id: String = ""
	for av in (get_armies(defender) as Array):
		var a2: Dictionary = av
		if str(a2.get("region", "")) != region_id:
			continue
		var aunits: Variant = a2.get("units", [])
		if typeof(aunits) != TYPE_ARRAY or (aunits as Array).is_empty():
			continue
		if def_army_id == "":
			def_army_id = str(a2.get("id", ""))
		for uv in (aunits as Array):
			if typeof(uv) != TYPE_DICTIONARY:
				continue
			var unit2: Dictionary = get_unit(str((uv as Dictionary).get("unit_id", "")))
			if unit2.is_empty():
				continue
			units.append({
				"idx": idx, "side": "defender", "unit_id": str(unit2.get("id", "")), "army_id": str(a2.get("id", "")),
				"hp": int((uv as Dictionary).get("hp", 0)), "hp_max": int((uv as Dictionary).get("hp_max", 1)),
				"attack": int(unit2.get("attack", 1)), "defense": int(unit2.get("defense", 1)),
				"morale": int((uv as Dictionary).get("morale", 70)),
				"training": int(unit2.get("training", 50)),
				"col": cols - 1, "row": def_spawn_rows[def_idx % def_spawn_rows.size()],
				"moved": false, "acted": false, "holding": false, "retreated": false, "alive": true,
			})
			idx += 1
			def_idx += 1
	for uv in _garrison_read(defender, region_id):
		if typeof(uv) != TYPE_DICTIONARY:
			continue
		var unit3: Dictionary = get_unit(str((uv as Dictionary).get("unit_id", "")))
		if unit3.is_empty():
			continue
		units.append({
			"idx": idx, "side": "defender", "unit_id": str(unit3.get("id", "")), "army_id": "garrison",
			"hp": int((uv as Dictionary).get("hp", 0)), "hp_max": int((uv as Dictionary).get("hp_max", 1)),
			"attack": int(unit3.get("attack", 1)), "defense": int(unit3.get("defense", 1)),
			"morale": int((uv as Dictionary).get("morale", 70)),
			"training": int(unit3.get("training", 50)),
			"col": cols - 1, "row": def_spawn_rows[def_idx % def_spawn_rows.size()],
			"moved": false, "acted": false, "holding": false, "retreated": false, "alive": true,
		})
		idx += 1
		def_idx += 1
	var start_atk_hp: int = 0
	var start_def_hp: int = 0
	for uv in units:
		if str((uv as Dictionary).get("side", "")) == "attacker":
			start_atk_hp += int((uv as Dictionary).get("hp", 0))
		else:
			start_def_hp += int((uv as Dictionary).get("hp", 0))
	var battle: Dictionary = {
		"id": _next_battle_id(),
		"type": "N3",
		"attacker": attacker,
		"defender": defender,
		"region_id": region_id,
		"region_name": state.get_region_name(region_id),
		"attacker_armies": attacker_army_ids.duplicate(),
		"defender_army_id": def_army_id,
		"round": 1,
		"max_rounds": _cfg_int("battle.n3.max_rounds", 12),
		"cols": cols,
		"rows": rows,
		"tiles": tiles,
		"units": units,
		"log": [],
		"winner": "",
		"finished": false,
		"attacker_start_hp": start_atk_hp,
		"defender_start_hp": start_def_hp,
		"war_declared": war_declared,
		"turn": _turn_index(),
		"season_label": _season_label(),
	}
	(battle["log"] as Array).append(text("battles.log_deploy", {
		"attacker": state.get_faction_name(attacker),
		"defender": state.get_faction_name(defender),
		"region": state.get_region_name(region_id),
	}))
	return battle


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


func _battle_units(battle: Dictionary) -> Array:
	var value: Variant = battle.get("units", [])
	return value if typeof(value) == TYPE_ARRAY else []


func _alive_enemies(battle: Dictionary, unit: Dictionary) -> Array:
	var out: Array = []
	var units: Array = _battle_units(battle)
	for i in range(units.size()):
		if typeof(units[i]) != TYPE_DICTIONARY:
			continue
		var o: Dictionary = units[i]
		if not bool(o.get("alive", true)) or bool(o.get("retreated", false)):
			continue
		if str(o.get("side", "")) == str(unit.get("side", "")):
			continue
		var dist: int = absi(int(o.get("col", 0)) - int(unit.get("col", 0))) + absi(int(o.get("row", 0)) - int(unit.get("row", 0)))
		if dist >= 1 and dist <= 1:
			out.append(i)
	out.sort()
	return out


func _tactical_tile_defense(battle: Dictionary, unit: Dictionary) -> int:
	var tile: Dictionary = _tile_at(battle, int(unit.get("col", 0)), int(unit.get("row", 0)))
	return int(tile.get("defense", 0))


func _tactical_attack(battle: Dictionary, attacker_unit: Dictionary, target_unit: Dictionary) -> int:
	var att_def: Dictionary = get_unit(str(attacker_unit.get("unit_id", "")))
	var tgt_def: Dictionary = get_unit(str(target_unit.get("unit_id", "")))
	if att_def.is_empty() or tgt_def.is_empty():
		return 0
	var roll_min: float = _cfg_float("battle.n3.roll_min", 0.85)
	var roll_max: float = _cfg_float("battle.n3.roll_max", 1.15)
	var roll: float = _roll(true, roll_min, roll_max)
	var hp_ratio: float = float(attacker_unit.get("hp", 0)) / maxf(1.0, float(attacker_unit.get("hp_max", 1)))
	var base: float = float(att_def.get("attack", 1)) * (_cfg_float("battle.n3.damage_base", 3.0) + _cfg_float("battle.n3.damage_hp_scale", 2.0) * hp_ratio) * roll
	var def_factor: float = 1.0 + float(tgt_def.get("defense", 1)) * _cfg_float("battle.n3.defense_scale", 0.05) + float(_tactical_tile_defense(battle, target_unit)) * _cfg_float("battle.n3.terrain_defense_scale", 0.15)
	if bool(target_unit.get("holding", false)):
		def_factor += _cfg_float("battle.n3.hold_bonus", 0.20)
	var dmg: int = maxi(1, int(roundf(base / def_factor)))
	target_unit["hp"] = maxi(0, int(target_unit.get("hp", 0)) - dmg)
	var morale_drop: int = int(roundf(25.0 * float(dmg) / maxf(1.0, float(target_unit.get("hp_max", 1)))))
	target_unit["morale"] = maxi(_cfg_int("morale.min", 10), int(target_unit.get("morale", 70)) - morale_drop)
	var target_name: String = get_unit_name(str(target_unit.get("unit_id", "")))
	var unit_name: String = get_unit_name(str(attacker_unit.get("unit_id", "")))
	(battle["log"] as Array).append(text("battles.log_attack", {"round": int(battle.get("round", 1)), "unit": unit_name, "target": target_name, "damage": dmg}))
	if int(target_unit.get("hp", 0)) <= 0:
		target_unit["alive"] = false
		(battle["log"] as Array).append(text("battles.log_death", {"unit": target_name}))
	return dmg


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


func _try_tactical_move(battle: Dictionary, u: Dictionary, forward: bool) -> String:
	# R5 (N3): avance/retirada con enrutado BFS de 4 vecinos por la malla.
	# Motivo: con el río en la columna 1, las filas sin puente no pueden cruzar
	# en línea recta; la unidad debe rodear hasta el puente (1,0) o el
	# puente-villa (1,2). Orden de vecinos determinista: primero el paso hacia
	# el frente, luego vertical (arriba, abajo) y por último el paso atrás.
	# Reglas heredadas de R3: una celda infranqueable o con enemigo vivo bloquea;
	# las unidades propias pueden compartir celda (no bloquean).
	var cols: int = int(battle.get("cols", 4))
	var rows: int = int(battle.get("rows", 3))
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
	# Primer paso del camino encontrado.
	var node: String = found_key
	while str(parent[node]) != start_key:
		node = str(parent[node])
	var parts: PackedStringArray = node.split(",")
	u["col"] = int(parts[0])
	u["row"] = int(parts[1])
	return "moved"


func _log_move(battle: Dictionary, u: Dictionary, command: String, note: String = "") -> void:
	var unit_name: String = get_unit_name(str(u.get("unit_id", "")))
	if command == "advance":
		(battle["log"] as Array).append(text("battles.log_advance", {"round": int(battle.get("round", 1)), "unit": unit_name, "col": int(u.get("col", 0)), "row": int(u.get("row", 0))}))
	elif command == "hold":
		(battle["log"] as Array).append(text("battles.log_hold", {"round": int(battle.get("round", 1)), "unit": unit_name}))
	elif command == "retreat":
		(battle["log"] as Array).append(text("battles.log_retreat", {"round": int(battle.get("round", 1)), "unit": unit_name, "out": note}))


func _order_retreat(battle: Dictionary, u: Dictionary, side_prefix: String = "") -> void:
	var started_col: int = int(u.get("col", 0))
	var res: String = _try_tactical_move(battle, u, false)
	if res == "moved":
		_log_move(battle, u, "retreat", "")
	else:
		u["retreated"] = true
		_log_move(battle, u, "retreat", " " + text("battles.log_retreat_out"))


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
	match command:
		"advance":
			var res: String = _try_tactical_move(battle, u, true)
			if res != "moved":
				return {"ok": false, "reason": "blocked" if res == "blocked" else "blocked"}
			u["moved"] = true
			u["acted"] = true
			_log_move(battle, u, "advance")
		"hold":
			u["holding"] = true
			u["moved"] = true
			u["acted"] = true
			_log_move(battle, u, "hold")
		"retreat":
			_order_retreat(battle, u)
			u["moved"] = true
			u["acted"] = true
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
			u["moved"] = true
			u["acted"] = true
			_tactical_attack(battle, u, t)
		_:
			return {"ok": false, "reason": "invalid_command"}
	var winner: String = _tactical_winner(battle)
	if winner != "":
		battle["winner"] = winner
		var report: Dictionary = _finish_tactical(battle)
		return {"ok": true, "reason": "ok", "finished": true, "winner": winner, "result": report}
	return {"ok": true, "reason": "ok", "finished": false}


func tactical_end_turn() -> Dictionary:
	_ensure_loaded()
	var battle_value: Variant = _mil().get("battle", {})
	if typeof(battle_value) != TYPE_DICTIONARY or (battle_value as Dictionary).is_empty():
		return {"ok": false, "reason": "no_battle"}
	var battle: Dictionary = battle_value
	if bool(battle.get("finished", false)):
		return {"ok": false, "reason": "no_battle"}
	var units: Array = _battle_units(battle)
	(battle["log"] as Array).append(text("battles.log_enemy_turn"))
	# Fase defensora determinista en la elección; el daño usa RNG del jugador.
	for i in range(units.size()):
		if typeof(units[i]) != TYPE_DICTIONARY:
			continue
		var u: Dictionary = units[i]
		if str(u.get("side", "")) != "defender" or not bool(u.get("alive", true)) or bool(u.get("retreated", false)):
			continue
		var enemies: Array = _alive_enemies(battle, u)
		if not enemies.is_empty():
			var best_idx: int = int(enemies[0])
			var best_hp: int = 999999
			for e in enemies:
				var ev: Dictionary = units[int(e)]
				if int(ev.get("hp", 0)) < best_hp:
					best_hp = int(ev.get("hp", 0))
					best_idx = int(e)
			_tactical_attack(battle, u, units[best_idx] as Dictionary)
		else:
			var ratio: float = float(u.get("hp", 0)) / maxf(1.0, float(u.get("hp_max", 1)))
			if ratio <= _cfg_float("battle.n3.retreat_hp_ratio", 0.25):
				_order_retreat(battle, u)
			else:
				var res: String = _try_tactical_move(battle, u, true)
				if res == "moved":
					_log_move(battle, u, "advance")
				else:
					u["holding"] = true
					_log_move(battle, u, "hold")
		var winner: String = _tactical_winner(battle)
		if winner != "":
			battle["winner"] = winner
			var report: Dictionary = _finish_tactical(battle)
			return {"ok": true, "reason": "ok", "finished": true, "winner": winner, "result": report}
	# Siguiente ronda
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
		var report2: Dictionary = _finish_tactical(battle)
		return {"ok": true, "reason": "ok", "finished": true, "winner": win, "result": report2}
	battle["round"] = next_round
	for uv in units:
		if typeof(uv) != TYPE_DICTIONARY:
			continue
		var u3: Dictionary = uv
		if bool(u3.get("alive", true)) and not bool(u3.get("retreated", false)):
			u3["acted"] = false
			u3["moved"] = false
			u3["holding"] = false
	(battle["log"] as Array).append(text("battles.log_round", {"round": next_round}))
	return {"ok": true, "reason": "ok", "finished": false, "round": next_round}


func tactical_auto_resolve() -> Dictionary:
	_ensure_loaded()
	var guard: int = 0
	var report: Dictionary = {}
	while has_active_battle() and guard < 40:
		guard += 1
		var battle_value: Variant = _mil().get("battle", {})
		if typeof(battle_value) != TYPE_DICTIONARY or (battle_value as Dictionary).is_empty():
			break
		var battle: Dictionary = battle_value
		var units: Array = _battle_units(battle)
		for i in range(units.size()):
			if typeof(units[i]) != TYPE_DICTIONARY:
				continue
			var u: Dictionary = units[i]
			if str(u.get("side", "")) != "attacker" or not bool(u.get("alive", true)) or bool(u.get("retreated", false)):
				continue
			var enemies: Array = _alive_enemies(battle, u)
			if not enemies.is_empty():
				var best_idx: int = int(enemies[0])
				var best_hp: int = 999999
				for e in enemies:
					var ev: Dictionary = units[int(e)]
					if int(ev.get("hp", 0)) < best_hp:
						best_hp = int(ev.get("hp", 0))
						best_idx = int(e)
				_tactical_attack(battle, u, units[best_idx] as Dictionary)
			else:
				var res: String = _try_tactical_move(battle, u, true)
				if res == "moved":
					_log_move(battle, u, "advance")
				else:
					u["holding"] = true
					_log_move(battle, u, "hold")
			var winner: String = _tactical_winner(battle)
			if winner != "":
				battle["winner"] = winner
				report = _finish_tactical(battle)
				return {"ok": true, "finished": true, "winner": winner, "result": report}
		var end_result: Dictionary = tactical_end_turn()
		if bool(end_result.get("finished", false)):
			return end_result
	return {"ok": true, "finished": true, "result": report if not report.is_empty() else get_last_battle()}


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
	for uv in units:
		if typeof(uv) != TYPE_DICTIONARY:
			continue
		var u: Dictionary = uv
		if not bool(u.get("alive", true)):
			continue
		var rec: Dictionary = {"unit_id": str(u.get("unit_id", "")), "hp": maxi(1, int(u.get("hp", 1))), "hp_max": int(u.get("hp_max", 1)), "morale": int(u.get("morale", 10))}
		if str(u.get("side", "")) == "attacker":
			atk_hp += int(u.get("hp", 0))
			var aid: String = str(u.get("army_id", ""))
			if not atk_groups.has(aid):
				atk_groups[aid] = []
			(atk_groups[aid] as Array).append(rec)
		else:
			def_hp += int(u.get("hp", 0))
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
	# Igual que en N1/N2: se parte de todos los ejércitos defensores que estaban
	# en la batalla (aunque todas sus unidades hayan causado baja) para eliminar
	# los que se quedaron sin supervivientes.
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
	var report: Dictionary = {
		"id": str(battle.get("id", "")),
		"type": "N3",
		"attacker": attacker,
		"defender": defender,
		"region_id": region_id,
		"region_name": state.get_region_name(region_id),
		"attacker_name": state.get_faction_name(attacker),
		"defender_name": state.get_faction_name(defender),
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
		"attacker_units_lost": atk_lost_list,
		"defender_units_lost": def_lost_list,
		"region_captured": bool(outcome.get("captured", false)),
		"loot_gold": int(outcome.get("loot", 0)),
		"prestige_gain": int(outcome.get("gain", 0)),
		"prestige_loss": int(outcome.get("loss", 0)),
		"war_declared": bool(battle.get("war_declared", false)),
		"turn": _turn_index(),
		"season_label": _season_label(),
		"commands_log": (battle.get("log", []) as Array).duplicate(true),
		"log": (battle.get("log", []) as Array).duplicate(true),
	}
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
	var armies: Variant = m.get("armies", [])
	if typeof(armies) == TYPE_ARRAY:
		for av in (armies as Array):
			if typeof(av) == TYPE_DICTIONARY:
				(av as Dictionary)["moved"] = false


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
			if _garrison_read(fid, str(rid2)).size() < cap_garrison:
				recruit_region = str(rid2)
				break
		if recruit_region == "":
			break
		_change_treasury(fid, -cost)
		_garrison_ref(fid, recruit_region).append(_new_unit_instance(uid))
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
