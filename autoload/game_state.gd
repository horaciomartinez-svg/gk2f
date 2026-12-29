class_name GameState
extends Node
## Estado serializable del mundo GK2F (autoload `State`).
##
## `Engine` es una clase nativa de Godot, por lo que el autoload `Engine` se
## referencia desde los scripts mediante `/root/Engine`; el resto de autoloads
## se acceden igualmente por ruta para que el harness `--script` pueda
## instanciarlos sin depender de la carga automática de autoloads.

const REGIONS_PATH := "res://data/regions.json"
const START_YEAR := 1337
const START_QUARTER := 1
const START_TREASURY := 8000
const START_PRESTIGE := 80
const START_FACTION := "francia"
const START_DIFFICULTY := "principiante"
const START_SEED := 1337

var year: int = START_YEAR
var quarter: int = START_QUARTER
var treasury: int = START_TREASURY
var prestige: int = START_PRESTIGE
var player_faction: String = START_FACTION
var seed: int = START_SEED
var difficulty: String = START_DIFFICULTY
var advisor_enabled: bool = true
var factions: Dictionary = {}
var regions: Dictionary = {}
var chronicle: Array = []
var annual_notes: Array = []
var used_orders: Dictionary = {}
var pg_spent: int = 0
var order_log: Array = []
var pg_bonus: int = 0
var pg_penalties: int = 0

## Estado efímero de sesión (no se serializa en el estado del mundo).
var has_game: bool = false


func _ready() -> void:
	# Deja un mundo de muestra válido desde el arranque; UI.in_game decide si
	# ya hay una partida iniciada.
	new_game(START_FACTION, START_SEED, START_DIFFICULTY)


func new_game(faction_id: String = START_FACTION, seed_value: int = START_SEED, difficulty_value: String = START_DIFFICULTY) -> void:
	var dataset: Dictionary = _load_dataset()
	factions = dataset.get("factions", {}).duplicate(true)
	regions = dataset.get("regions", {}).duplicate(true)
	if not factions.has(faction_id):
		faction_id = START_FACTION if factions.has(START_FACTION) else str(factions.keys()[0])
	year = START_YEAR
	quarter = START_QUARTER
	treasury = START_TREASURY
	prestige = START_PRESTIGE
	player_faction = faction_id
	seed = seed_value
	difficulty = difficulty_value if difficulty_value != "" else START_DIFFICULTY
	advisor_enabled = difficulty == START_DIFFICULTY
	chronicle = []
	annual_notes = []
	used_orders = {}
	pg_spent = 0
	order_log = []
	pg_bonus = 0
	pg_penalties = 0
	has_game = true


func _load_dataset() -> Dictionary:
	if not FileAccess.file_exists(REGIONS_PATH):
		push_error("GameState: falta %s" % REGIONS_PATH)
		return {}
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(REGIONS_PATH))
	if typeof(raw) != TYPE_DICTIONARY:
		push_error("GameState: JSON inválido en %s" % REGIONS_PATH)
		return {}
	var parsed: Dictionary = raw
	var factions_out: Dictionary = {}
	var factions_in: Variant = parsed.get("factions", [])
	if typeof(factions_in) == TYPE_ARRAY:
		for item in factions_in:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var f: Dictionary = item
			var fid: String = str(f.get("id", ""))
			if fid == "":
				continue
			factions_out[fid] = {
				"id": fid,
				"name": str(f.get("name", fid)),
				"color": str(f.get("color", "#667788")),
			}
	var regions_out: Dictionary = {}
	var regions_in: Variant = parsed.get("regions", [])
	if typeof(regions_in) == TYPE_ARRAY:
		for item in regions_in:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var r: Dictionary = item
			var rid: String = str(r.get("id", ""))
			if rid == "":
				continue
			regions_out[rid] = {
				"id": rid,
				"name": str(r.get("name", rid)),
				"faction": str(r.get("faction", "")),
				"adjacent": _string_array(r.get("adjacent", [])),
				"terrain": str(r.get("terrain", "")),
				"culture": str(r.get("culture", "")),
				"koeppen": str(r.get("koeppen", "")),
			}
	return {"factions": factions_out, "regions": regions_out}


func _string_array(value: Variant) -> Array:
	var out: Array = []
	if typeof(value) == TYPE_ARRAY:
		for v in value:
			out.append(str(v))
	return out


func to_dict() -> Dictionary:
	return {
		"year": year,
		"quarter": quarter,
		"treasury": treasury,
		"prestige": prestige,
		"player_faction": player_faction,
		"seed": seed,
		"difficulty": difficulty,
		"advisor_enabled": advisor_enabled,
		"pg_bonus": pg_bonus,
		"pg_penalties": pg_penalties,
		"factions": factions.duplicate(true),
		"regions": regions.duplicate(true),
		"chronicle": chronicle.duplicate(true),
		"annual_notes": annual_notes.duplicate(true),
		"used_orders": used_orders.duplicate(true),
		"pg_spent": pg_spent,
		"order_log": order_log.duplicate(true),
	}


func from_dict(data: Dictionary) -> void:
	# Carga tolerante: los campos ausentes (saves anteriores a R1) toman los
	# defaults documentados; los campos desconocidos se ignoran.
	var dataset: Dictionary = _load_dataset()
	factions = dataset.get("factions", {}).duplicate(true)
	regions = dataset.get("regions", {}).duplicate(true)
	var raw_factions: Variant = data.get("factions", null)
	if typeof(raw_factions) == TYPE_DICTIONARY and not (raw_factions as Dictionary).is_empty():
		factions = (raw_factions as Dictionary).duplicate(true)
	var raw_regions: Variant = data.get("regions", null)
	if typeof(raw_regions) == TYPE_DICTIONARY and not (raw_regions as Dictionary).is_empty():
		# Se conservan los datos del save; se normalizan los tipos básicos.
		var normalized_regions: Dictionary = {}
		for rid_var in (raw_regions as Dictionary).keys():
			var rid: String = str(rid_var)
			var rv: Variant = (raw_regions as Dictionary)[rid_var]
			if typeof(rv) != TYPE_DICTIONARY:
				continue
			var rd: Dictionary = rv
			normalized_regions[rid] = {
				"id": rid,
				"name": str(rd.get("name", rid)),
				"faction": str(rd.get("faction", "")),
				"adjacent": _string_array(rd.get("adjacent", [])),
				"terrain": str(rd.get("terrain", "")),
				"culture": str(rd.get("culture", "")),
				"koeppen": str(rd.get("koeppen", "")),
			}
		if not normalized_regions.is_empty():
			regions = normalized_regions
	year = int(data.get("year", START_YEAR))
	quarter = clampi(int(data.get("quarter", START_QUARTER)), 1, 4)
	treasury = int(data.get("treasury", START_TREASURY))
	prestige = int(data.get("prestige", START_PRESTIGE))
	player_faction = str(data.get("player_faction", START_FACTION))
	if not factions.has(player_faction):
		player_faction = START_FACTION if factions.has(START_FACTION) else str(factions.keys()[0])
	seed = int(data.get("seed", START_SEED))
	difficulty = str(data.get("difficulty", START_DIFFICULTY))
	# Compatibilidad: un save sin advisor_enabled se carga con Consejero activo.
	advisor_enabled = bool(data.get("advisor_enabled", true))
	pg_bonus = int(data.get("pg_bonus", 0))
	pg_penalties = int(data.get("pg_penalties", 0))
	var chronicle_value: Variant = data.get("chronicle", [])
	chronicle = (chronicle_value as Array).duplicate(true) if typeof(chronicle_value) == TYPE_ARRAY else []
	var annual_value: Variant = data.get("annual_notes", [])
	annual_notes = (annual_value as Array).duplicate(true) if typeof(annual_value) == TYPE_ARRAY else []
	var flags_value: Variant = data.get("used_orders", {})
	used_orders = (flags_value as Dictionary).duplicate(true) if typeof(flags_value) == TYPE_DICTIONARY else {}
	pg_spent = maxi(0, int(data.get("pg_spent", 0)))
	var log_value: Variant = data.get("order_log", [])
	order_log = (log_value as Array).duplicate(true) if typeof(log_value) == TYPE_ARRAY else []
	has_game = true


func get_region(region_id: String) -> Dictionary:
	var value: Variant = regions.get(region_id, {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


func get_region_name(region_id: String) -> String:
	var region: Dictionary = get_region(region_id)
	return str(region.get("name", region_id))


func get_faction(faction_id: String) -> Dictionary:
	var value: Variant = factions.get(faction_id, {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


func get_faction_name(faction_id: String) -> String:
	var faction: Dictionary = get_faction(faction_id)
	return str(faction.get("name", faction_id.capitalize()))


func get_faction_color(faction_id: String) -> Color:
	var faction: Dictionary = get_faction(faction_id)
	return Color.from_string(str(faction.get("color", "#667788")), Color(0.4, 0.47, 0.53))


func get_owned_region_count(owner: String = "") -> int:
	var wanted: String = owner if owner != "" else player_faction
	var total: int = 0
	for region_var in regions.values():
		if typeof(region_var) == TYPE_DICTIONARY and str((region_var as Dictionary).get("faction", "")) == wanted:
			total += 1
	return total


func canonical_json() -> String:
	return JSON.stringify(_normalize_value(to_dict()), "", true)


func canonical_hash() -> String:
	return canonical_json().sha256_text()


func _normalize_value(value: Variant) -> Variant:
	if typeof(value) == TYPE_DICTIONARY:
		var out: Dictionary = {}
		for key in (value as Dictionary).keys():
			out[str(key)] = _normalize_value((value as Dictionary)[key])
		return out
	if typeof(value) == TYPE_ARRAY:
		var arr: Array = []
		for item in (value as Array):
			arr.append(_normalize_value(item))
		return arr
	if typeof(value) == TYPE_FLOAT:
		var number: float = float(value)
		if is_finite(number) and is_equal_approx(number, roundf(number)):
			return int(roundf(number))
		return number
	return value
