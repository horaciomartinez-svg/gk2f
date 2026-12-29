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

var _loaded: bool = false
var _units: Dictionary = {}
var _unit_order: Array[String] = []
var _military: Dictionary = {}
var _text_sections: Dictionary = {}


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
	for av in (get_armies("") as Array):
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
		_change_treasury(attacker, loot)
		if attacker == state.player_faction:
			_add_ledger_military_gold(loot)
		_change_prestige(attacker, gain)
		_change_prestige(defender, -loss)
	else:
		_change_prestige(defender, gain)
		_change_prestige(attacker, -loss)
	return {"captured": captured, "loot": loot, "gain": gain, "loss": loss, "winner": attacker if attacker_won else defender, "loser": defender if attacker_won else attacker}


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
	var units: Array = []
	var idx: int = 0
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
				"col": 0, "row": idx % rows,
				"moved": false, "acted": false, "holding": false, "retreated": false, "alive": true,
			})
			idx += 1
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
				"col": cols - 1, "row": def_idx % rows,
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
			"col": cols - 1, "row": def_idx % rows,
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
	var cols: int = int(battle.get("cols", 4))
	var dc: int = 1 if forward else -1
	if str(u.get("side", "")) == "defender":
		dc = -dc
	var nc: int = int(u.get("col", 0)) + dc
	var row: int = int(u.get("row", 0))
	if nc < 0 or nc >= cols:
		return "edge"
	var tile: Dictionary = _tile_at(battle, nc, row)
	if not bool(tile.get("passable", true)):
		return "blocked"
	for ov in _battle_units(battle):
		if typeof(ov) != TYPE_DICTIONARY:
			continue
		var o: Dictionary = ov
		if int(o.get("idx", -1)) == int(u.get("idx", -2)):
			continue
		if not bool(o.get("alive", true)) or bool(o.get("retreated", false)):
			continue
		if str(o.get("side", "")) != str(u.get("side", "")) and int(o.get("col", -1)) == nc and int(o.get("row", -1)) == row:
			return "blocked"
	u["col"] = nc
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


func _apply_player_army_upkeep() -> int:
	var state: GameState = _state()
	if state == null:
		return 0
	var count: int = 0
	var units: int = 0
	for a in get_armies(state.player_faction):
		count += 1
		units += (a.get("units", []) as Array).size()
	var upkeep: int = count * _cfg_int("maintenance.gold_per_army_per_quarter", 10) + units * _cfg_int("maintenance.gold_per_unit_per_quarter", 2)
	if upkeep <= 0:
		return 0
	# No se paga más oro del que hay: el ledger debe cuadrar con el tesoro real.
	var paid: int = mini(upkeep, maxi(0, state.treasury))
	state.treasury = maxi(0, state.treasury - paid)
	if typeof(state.economy) == TYPE_DICTIONARY:
		var ledger: Variant = state.economy.get("quarter_ledger", null)
		if typeof(ledger) == TYPE_DICTIONARY:
			(ledger as Dictionary)["upkeep_gold"] = int((ledger as Dictionary).get("upkeep_gold", 0)) + paid
	return paid


func _ai_unit_choice(faction_id: String, posture: String, budget: int) -> String:
	var prefs: Array = []
	if posture == "agresiva":
		prefs = ["militia_spearman", "mounted_sergeants", "crossbowmen", "men_at_arms"]
	elif posture == "defensiva":
		prefs = ["militia_spearman", "crossbowmen", "longbowman"]
	else:
		prefs = ["militia_spearman", "crossbowmen", "militia_spearman"]
	for uid in prefs:
		var unit: Dictionary = get_unit(str(uid))
		if not unit.is_empty() and int(unit.get("cost_gold", 999999)) <= budget:
			return str(unit.get("id", ""))
	return ""


func _resolve_ai_military(turn: int) -> Dictionary:
	var state: GameState = _state()
	var summary: Dictionary = {}
	if state == null:
		return summary
	var ai_ids: Array = []
	for fid_var in state.factions.keys():
		var fid: String = str(fid_var)
		if fid != state.player_faction and not state.get_owned_region_ids(fid).is_empty():
			ai_ids.append(fid)
	ai_ids.sort()
	for fid in ai_ids:
		summary[fid] = _ai_faction_turn(fid, turn)
	return summary


func _ai_faction_turn(fid: String, turn: int) -> Dictionary:
	var state: GameState = _state()
	var posture: String = get_faction_posture(fid)
	var info: Dictionary = {"recruited": 0, "formed": 0, "moved": 0, "attacks": 0, "wars_declared": 0, "armies": 0}
	var reserve: int = _cfg_int("ai.reserve_gold", 3000)
	var recruit_min: int = _cfg_int("ai.recruit_gold_min", 3200)
	var owned: Array = state.get_owned_region_ids(fid)
	# --- recluta ---
	var target_region: String = str(state.get_faction(fid).get("capital", ""))
	if posture == "agresiva" and not owned.is_empty():
		for rid_var in owned:
			var rid: String = str(rid_var)
			var r: Dictionary = state.get_region(rid)
			var is_border: bool = false
			for nb in (r.get("adjacent", []) as Array):
				if str(state.get_region(str(nb)).get("faction", "")) != fid:
					is_border = true
					break
			if is_border:
				target_region = rid
				break
	if target_region == "" and not owned.is_empty():
		target_region = str(owned[0])
	if target_region != "" and str(state.get_region(target_region).get("faction", "")) != fid:
		# La capital puede haber sido ocupada: nunca se recluta en tierra ajena.
		target_region = ""
	if target_region == "" and not owned.is_empty():
		target_region = str(owned[0])
	if target_region != "" and state.get_region(target_region).size() > 0:
		for n in range(_cfg_int("ai.recruit_max_per_quarter", 2)):
			var treasury: int = _faction_treasury(fid)
			if treasury < recruit_min:
				break
			var garrison: Array = _garrison_ref(fid, target_region)
			if garrison.size() >= _cfg_int("recruitment.max_garrison_per_region", 6):
				break
			var uid: String = _ai_unit_choice(fid, posture, treasury - reserve)
			if uid == "":
				break
			var cost: int = int(get_unit(uid).get("cost_gold", 0))
			if cost <= 0 or cost > treasury:
				break
			_change_treasury(fid, -cost)
			garrison.append(_new_unit_instance(uid))
			info["recruited"] = int(info["recruited"]) + 1
	# --- forma ejércitos ---
	var max_armies: int = mini(_cfg_int("ai.max_armies", 3), _cfg_int("recruitment.max_armies_per_faction", 4))
	for rid_var in owned:
		var rid2: String = str(rid_var)
		if _faction_army_count(fid) >= max_armies:
			break
		var garrison2: Array = _garrison_ref(fid, rid2)
		if garrison2.is_empty():
			continue
		if garrison2.size() < 2 and _faction_army_count(fid) > 0:
			continue
		var take: int = mini(garrison2.size(), _cfg_int("ai.max_units_per_army", 6))
		var units: Array = []
		for i in range(take):
			var uv: Variant = garrison2.pop_front()
			if typeof(uv) == TYPE_DICTIONARY:
				units.append((uv as Dictionary).duplicate(true))
		if units.is_empty():
			continue
		var army_id: String = _next_army_id()
		var army: Dictionary = {"id": army_id, "faction": fid, "region": rid2, "units": units, "moved": false, "morale": _cfg_int("army.base_morale", 70), "created_turn": turn}
		if typeof(_mil().get("armies")) != TYPE_ARRAY:
			_mil()["armies"] = []
		(_mil()["armies"] as Array).append(army)
		info["formed"] = int(info["formed"]) + 1
	# --- mueve y ataca ---
	var my_armies: Array = get_armies(fid)
	my_armies.sort_custom(func(x: Variant, y: Variant) -> bool: return str((x as Dictionary).get("id", "")) < str((y as Dictionary).get("id", "")))
	for av in my_armies:
		var a: Dictionary = av
		var aid: String = str(a.get("id", ""))
		var army_ref: Dictionary = _army_ref(aid)
		if army_ref.is_empty() or bool(army_ref.get("moved", false)):
			continue
		var from_rid: String = str(army_ref.get("region", ""))
		var from_region: Dictionary = state.get_region(from_rid)
		if from_region.is_empty():
			continue
		var did_attack: bool = false
		if turn >= _cfg_int("ai.attack_min_turn", 6):
			var atk_power: float = get_army_power(army_ref, from_rid, false, "N1")
			var best_target: String = ""
			var best_ratio: float = 0.0
			var best_declare: bool = false
			var neighbors: Array = (from_region.get("adjacent", []) as Array).duplicate()
			neighbors.sort()
			for nb in neighbors:
				var rid3: String = str(nb)
				var r3: Dictionary = state.get_region(rid3)
				if r3.is_empty():
					continue
				var owner: String = str(r3.get("faction", ""))
				if owner == "" or owner == fid:
					continue
				# R4 (AG-4 m-5): la IA no ataca a su señor ni a sus propios vasallos.
				var dip_rel: Node = get_node_or_null("/root/Diplomacy")
				if dip_rel != null:
					if dip_rel.has_method("get_liege") and str(dip_rel.call("get_liege", fid)) == owner:
						continue
					if dip_rel.has_method("is_vassal_of") and bool(dip_rel.call("is_vassal_of", owner, fid)):
						continue
				# R4: la IA no ataca a sus aliados ni rompe paz forzosa.
				var dip_ai: Node = get_node_or_null("/root/Diplomacy")
				if dip_ai != null:
					if dip_ai.has_method("are_allied") and bool(dip_ai.call("are_allied", fid, owner)):
						continue
					if dip_ai.has_method("are_peace_forced") and bool(dip_ai.call("are_peace_forced", fid, owner)):
						continue
				var at_war: bool = are_at_war(fid, owner)
				if not at_war and posture == "defensiva":
					continue
				var def_units: Array = (_defender_units_for_region(rid3, owner).get("units", []) as Array)
				var btype: String = "N2" if str(r3.get("terrain", "")) == str(_cfg("battle.selector.siege_terrain", "city")) else "N1"
				var def_power: float = _units_power(owner, def_units, rid3, true, btype)
				var ratio: float = atk_power / maxf(def_power, 1.0)
				if ratio >= _cfg_float("ai.attack_ratio", 1.35) and ratio > best_ratio:
					best_ratio = ratio
					best_target = rid3
					best_declare = not at_war
			if best_target != "":
				did_attack = _ai_attack(fid, best_target, [aid], best_declare)
				if did_attack:
					info["attacks"] = int(info["attacks"]) + 1
					if best_declare:
						info["wars_declared"] = int(info["wars_declared"]) + 1
		if did_attack:
			continue
		# movimiento defensivo: hacia la capital (defensiva) o hacia una frontera (agresiva/equilibrada)
		if _faction_treasury(fid) < _cfg_int("ai.move_gold_reserve", 500):
			continue
		var dest: String = ""
		var neighbors2: Array = (from_region.get("adjacent", []) as Array).duplicate()
		neighbors2.sort()
		var want_border: bool = posture != "defensiva"
		if want_border:
			var currently_border: bool = false
			for nb2 in (from_region.get("adjacent", []) as Array):
				if str(state.get_region(str(nb2)).get("faction", "")) != fid:
					currently_border = true
					break
			if not currently_border:
				for nb3 in neighbors2:
					var rid4: String = str(nb3)
					var r4: Dictionary = state.get_region(rid4)
					if str(r4.get("faction", "")) != fid:
						continue
					var is_border2: bool = false
					for nb4 in (r4.get("adjacent", []) as Array):
						if str(state.get_region(str(nb4)).get("faction", "")) != fid:
							is_border2 = true
							break
					if is_border2:
						dest = rid4
						break
		else:
			var capital: String = str(state.get_faction(fid).get("capital", ""))
			if capital != "" and from_rid != capital and (from_region.get("adjacent", []) as Array).has(capital) and str(state.get_region(capital).get("faction", "")) == fid:
				dest = capital
		if dest != "":
			var mcost: int = _cfg_int("move.gold_per_region", 30)
			if _faction_treasury(fid) >= mcost:
				_change_treasury(fid, -mcost)
				army_ref["region"] = dest
				army_ref["moved"] = true
				info["moved"] = int(info["moved"]) + 1
	info["armies"] = (get_armies(fid) as Array).size()
	return info


func _ai_attack(fid: String, target_rid: String, army_ids: Array, declare_war: bool) -> bool:
	var state: GameState = _state()
	var target: Dictionary = state.get_region(target_rid)
	if target.is_empty():
		return false
	var owner: String = str(target.get("faction", ""))
	if owner == "" or owner == fid:
		return false
	var dip_ai2: Node = get_node_or_null("/root/Diplomacy")
	if dip_ai2 != null:
		if dip_ai2.has_method("are_allied") and bool(dip_ai2.call("are_allied", fid, owner)):
			return false
		if dip_ai2.has_method("are_peace_forced") and bool(dip_ai2.call("are_peace_forced", fid, owner)):
			return false
	var war_declared: bool = false
	if not are_at_war(fid, owner):
		if not declare_war:
			return false
		var res: Dictionary = _declare_war(fid, owner)
		war_declared = bool(res.get("ok", false))
	var btype: String = "N2" if str(target.get("terrain", "")) == str(_cfg("battle.selector.siege_terrain", "city")) else "N1"
	for aid in army_ids:
		var a: Dictionary = _army_ref(str(aid))
		if not a.is_empty():
			a["moved"] = true
	_resolve_field_battle(fid, owner, target_rid, army_ids, btype, false, war_declared)
	return true


func resolve_quarter() -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	if state == null or not state.has_game or not state.is_campaign:
		return {}
	var turn: int = _turn_index()
	var ai_summary: Dictionary = _resolve_ai_military(turn)
	_mil()["ai_last"] = ai_summary.duplicate(true)
	var upkeep: int = _apply_player_army_upkeep()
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
