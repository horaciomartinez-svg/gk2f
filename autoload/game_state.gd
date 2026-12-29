class_name GameState
extends Node
## Estado serializable del mundo GK2F (autoload `State`).
##
## `Engine` es una clase nativa de Godot, por lo que el autoload `Engine` se
## referencia desde los scripts mediante `/root/Engine`; el resto de autoloads
## se acceden igualmente por ruta para que el harness `--script` pueda
## instanciarlos sin depender de la carga automática de autoloads.
##
## R2: la campaña «Dos Coronas» 1337 carga el content pack `content/tsb/`;
## `new_game("francia", …)` conserva el camino de muestra R1 para el harness R1.
## R3: estado militar (`military`) en la campaña, con save v3.

const REGIONS_PATH := "res://data/regions.json"
const CAMPAIGN_REGIONS_PATH := "res://content/tsb/data/regions.json"
const CAMPAIGN_FACTIONS_PATH := "res://content/tsb/data/factions.json"
const GOODS_PATH := "res://content/tsb/data/goods.json"
const ECONOMY_DATA_PATH := "res://content/tsb/data/economy.json"
const CAMPAIGN_ID := "dos_coronas_1337"
const SAMPLE_CAMPAIGN_ID := "muestra_r1"
const ENABLED_CAMPAIGNS: Array[String] = ["dos_coronas_1337"]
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

## R2 — campaña, RNG persistido y economía.
var campaign_id: String = SAMPLE_CAMPAIGN_ID
var is_campaign: bool = false
var enabled_campaigns: Array = ["dos_coronas_1337"]
var rng_state: String = ""
var rng_position: int = 0
var economy: Dictionary = {}
## R3 — estado militar: ejércitos, guarniciones, guerras, ocupaciones, batalla.
var military: Dictionary = {}

## Estado efímero de sesión (no se serializa en el estado del mundo).
var has_game: bool = false


func _ready() -> void:
	# Deja un mundo de muestra válido desde el arranque; UI.in_game decide si
	# ya hay una partida iniciada.
	new_game(START_FACTION, START_SEED, START_DIFFICULTY)


func new_game(faction_id: String = START_FACTION, seed_value: int = START_SEED, difficulty_value: String = START_DIFFICULTY) -> void:
	if _is_campaign_faction(faction_id):
		new_campaign_game(faction_id, seed_value, difficulty_value)
		return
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
	campaign_id = SAMPLE_CAMPAIGN_ID
	is_campaign = false
	enabled_campaigns = ENABLED_CAMPAIGNS.duplicate()
	rng_state = ""
	rng_position = 0
	economy = {}
	military = {}
	_ensure_economy_state()
	_ensure_military_state()
	has_game = true


func new_campaign_game(faction_id: String = "france", seed_value: int = START_SEED, difficulty_value: String = START_DIFFICULTY) -> void:
	var dataset: Dictionary = _load_campaign_dataset()
	factions = dataset.get("factions", {}).duplicate(true)
	regions = dataset.get("regions", {}).duplicate(true)
	if not factions.has(faction_id) or not bool((factions.get(faction_id, {}) as Dictionary).get("playable", false)):
		faction_id = "france" if factions.has("france") else str(factions.keys()[0])
	var faction: Dictionary = factions.get(faction_id, {})
	year = START_YEAR
	quarter = START_QUARTER
	treasury = int(faction.get("treasury", START_TREASURY))
	prestige = int(faction.get("prestige", START_PRESTIGE))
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
	campaign_id = CAMPAIGN_ID
	is_campaign = true
	enabled_campaigns = ENABLED_CAMPAIGNS.duplicate()
	rng_state = ""
	rng_position = 0
	economy = {}
	military = {}
	_ensure_economy_state()
	_ensure_military_state()
	has_game = true


func _is_campaign_faction(faction_id: String) -> bool:
	var raw: Variant = _read_json(CAMPAIGN_FACTIONS_PATH)
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var list_value: Variant = (raw as Dictionary).get("factions", [])
	if typeof(list_value) != TYPE_ARRAY:
		return false
	for item in (list_value as Array):
		if typeof(item) == TYPE_DICTIONARY and str((item as Dictionary).get("id", "")) == faction_id:
			return true
	return false


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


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


func _load_campaign_dataset() -> Dictionary:
	var reg_raw: Variant = _read_json(CAMPAIGN_REGIONS_PATH)
	var fac_raw: Variant = _read_json(CAMPAIGN_FACTIONS_PATH)
	if typeof(reg_raw) != TYPE_DICTIONARY or typeof(fac_raw) != TYPE_DICTIONARY:
		push_error("GameState: falta o es inválido el content pack TSB-2")
		return {}
	var default_crafts: Dictionary = _load_default_crafts()
	var factions_out: Dictionary = {}
	var factions_in: Variant = (fac_raw as Dictionary).get("factions", [])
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
				"short_name": str(f.get("short_name", f.get("name", fid))),
				"color": str(f.get("color", "#667788")),
				"capital": str(f.get("capital", "")),
				"culture": str(f.get("culture", "occidental")),
				"playable": bool(f.get("playable", false)),
				"treasury": int(f.get("treasury", 0)),
				"prestige": int(f.get("prestige", 0)),
				"merchants": int(f.get("merchants", 0)),
				"start_year": int(f.get("start_year", 1337)),
				"military_posture": str(f.get("military_posture", "equilibrada")),
			}
	var regions_out: Dictionary = {}
	var regions_in: Variant = (reg_raw as Dictionary).get("regions", [])
	if typeof(regions_in) == TYPE_ARRAY:
		for item in regions_in:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var r: Dictionary = item
			var rid: String = str(r.get("id", ""))
			if rid == "":
				continue
			var terrain: String = str(r.get("terrain", ""))
			var initial_buildings: Array = _string_array(r.get("initial_buildings", []))
			regions_out[rid] = {
				"id": rid,
				"name": str(r.get("name", rid)),
				"faction": str(r.get("faction", "")),
				"adjacent": _string_array(r.get("adjacent", [])),
				"terrain": terrain,
				"culture": str(r.get("culture", "")),
				"koeppen": str(r.get("koeppen", "")),
				"population": int(r.get("population", 100000)),
				"base_wealth": int(r.get("base_wealth", 50)),
				"has_city": bool(r.get("has_city", false)),
				"buildings": initial_buildings.duplicate(),
				"build_queue": [],
				"craft": str(default_crafts.get(terrain, "agriculture")),
			}
	return {"factions": factions_out, "regions": regions_out}


func _load_goods_ids() -> Array:
	var out: Array = []
	var raw: Variant = _read_json(GOODS_PATH)
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var list_value: Variant = (raw as Dictionary).get("goods", [])
	if typeof(list_value) == TYPE_ARRAY:
		for item in (list_value as Array):
			if typeof(item) == TYPE_DICTIONARY:
				out.append(str((item as Dictionary).get("id", "")))
	return out


func _load_default_crafts() -> Dictionary:
	var raw: Variant = _read_json(ECONOMY_DATA_PATH)
	if typeof(raw) == TYPE_DICTIONARY:
		var value: Variant = (raw as Dictionary).get("default_craft_by_terrain", {})
		if typeof(value) == TYPE_DICTIONARY:
			return (value as Dictionary).duplicate(true)
	return {"plains": "agriculture", "coast": "agriculture", "forest": "crafts", "mountain": "crafts", "city": "commerce"}


func _load_initial_stock() -> int:
	var raw: Variant = _read_json(ECONOMY_DATA_PATH)
	if typeof(raw) == TYPE_DICTIONARY:
		var value: Variant = (raw as Dictionary).get("initial_stock", {})
		if typeof(value) == TYPE_DICTIONARY:
			return int((value as Dictionary).get("default", 12))
	return 12


func _new_ledger() -> Dictionary:
	return {
		"production_gold": 0,
		"market_buy_gold": 0,
		"market_sell_gold": 0,
		"expedition_capital": 0,
		"expedition_income": 0,
		"construction_gold": 0,
		"upkeep_gold": 0,
		"event_gold": 0,
		"military_gold": 0,
	}


func _ensure_economy_state() -> void:
	var goods_ids: Array = _load_goods_ids()
	var stock_initial: int = _load_initial_stock()
	var default_crafts: Dictionary = _load_default_crafts()
	if typeof(economy) != TYPE_DICTIONARY:
		economy = {}
	for key in ["stock", "expeditions", "event_log", "last_events", "last_production", "last_expedition_results"]:
		if not economy.has(key):
			economy[key] = {}
	if not economy.has("expedition_counter"):
		economy["expedition_counter"] = 0
	if typeof(economy.get("stock", {})) != TYPE_DICTIONARY:
		economy["stock"] = {}
	if typeof(economy.get("expeditions", [])) != TYPE_ARRAY:
		economy["expeditions"] = []
	if typeof(economy.get("event_log", [])) != TYPE_ARRAY:
		economy["event_log"] = []
	if typeof(economy.get("last_events", [])) != TYPE_ARRAY:
		economy["last_events"] = []
	if typeof(economy.get("last_production", {})) != TYPE_DICTIONARY:
		economy["last_production"] = {}
	if typeof(economy.get("last_expedition_results", [])) != TYPE_ARRAY:
		economy["last_expedition_results"] = []
	var ledger: Variant = economy.get("quarter_ledger", null)
	if typeof(ledger) != TYPE_DICTIONARY:
		economy["quarter_ledger"] = _new_ledger()
	else:
		for key in _new_ledger().keys():
			if not (ledger as Dictionary).has(key):
				(ledger as Dictionary)[key] = 0
	var stock: Dictionary = economy["stock"]
	for fid_var in factions.keys():
		var fid: String = str(fid_var)
		if not stock.has(fid) or typeof(stock[fid]) != TYPE_DICTIONARY:
			stock[fid] = {}
		var fac_stock: Dictionary = stock[fid]
		for gid_var in goods_ids:
			var gid: String = str(gid_var)
			if not fac_stock.has(gid):
				fac_stock[gid] = stock_initial
	for rid_var in regions.keys():
		var rid: String = str(rid_var)
		var r: Variant = regions[rid_var]
		if typeof(r) != TYPE_DICTIONARY:
			continue
		var region: Dictionary = r
		if not region.has("buildings") or typeof(region["buildings"]) != TYPE_ARRAY:
			var initial: Variant = region.get("initial_buildings", [])
			region["buildings"] = (initial as Array).duplicate(true) if typeof(initial) == TYPE_ARRAY else []
		if not region.has("build_queue") or typeof(region["build_queue"]) != TYPE_ARRAY:
			region["build_queue"] = []
		if not region.has("craft") or str(region.get("craft", "")) == "":
			region["craft"] = str(default_crafts.get(str(region.get("terrain", "")), "agriculture"))


func _string_array(value: Variant) -> Array:
	var out: Array = []
	if typeof(value) == TYPE_ARRAY:
		for v in value:
			out.append(str(v))
	return out


func _normalize_unit_list(value: Variant) -> Array:
	var out: Array = []
	if typeof(value) == TYPE_ARRAY:
		for uv in (value as Array):
			if typeof(uv) == TYPE_DICTIONARY:
				var u: Dictionary = uv
				out.append({
					"unit_id": str(u.get("unit_id", "")),
					"hp": int(u.get("hp", 0)),
					"hp_max": int(u.get("hp_max", 1)),
					"morale": int(u.get("morale", 70)),
				})
	return out


## Normaliza el estado militar (R3). Idempotente: se llama tras cargar y en
## partidas nuevas; los saves v2/v1/v0 sin `military` reciben defaults vacíos.
func _ensure_military_state() -> void:
	if typeof(military) != TYPE_DICTIONARY:
		military = {}
	# --- ejércitos ---
	var armies_out: Array = []
	if military.has("armies") and typeof(military["armies"]) == TYPE_ARRAY:
		for av in (military["armies"] as Array):
			if typeof(av) != TYPE_DICTIONARY:
				continue
			var a: Dictionary = av
			armies_out.append({
				"id": str(a.get("id", "")),
				"faction": str(a.get("faction", "")),
				"region": str(a.get("region", "")),
				"units": _normalize_unit_list(a.get("units", [])),
				"moved": bool(a.get("moved", false)),
				"morale": int(a.get("morale", 70)),
				"created_turn": int(a.get("created_turn", 0)),
			})
	military["armies"] = armies_out
	# --- guarniciones ---
	var g_out: Dictionary = {}
	if military.has("garrisons") and typeof(military["garrisons"]) == TYPE_DICTIONARY:
		for fid_var in (military["garrisons"] as Dictionary).keys():
			var fid: String = str(fid_var)
			var gv: Variant = (military["garrisons"] as Dictionary)[fid_var]
			if typeof(gv) != TYPE_DICTIONARY:
				continue
			var regions_out: Dictionary = {}
			for rid_var in (gv as Dictionary).keys():
				regions_out[str(rid_var)] = _normalize_unit_list((gv as Dictionary)[rid_var])
			g_out[fid] = regions_out
	military["garrisons"] = g_out
	# --- guerras ---
	var wars_out: Array = []
	if military.has("wars") and typeof(military["wars"]) == TYPE_ARRAY:
		for wv in (military["wars"] as Array):
			if typeof(wv) != TYPE_DICTIONARY:
				continue
			var w: Dictionary = wv
			wars_out.append({
				"a": str(w.get("a", "")),
				"b": str(w.get("b", "")),
				"since_turn": int(w.get("since_turn", 0)),
				"since_year": int(w.get("since_year", START_YEAR)),
				"since_quarter": int(w.get("since_quarter", 1)),
			})
	military["wars"] = wars_out
	# --- ocupaciones ---
	var occ_out: Dictionary = {}
	if military.has("occupations") and typeof(military["occupations"]) == TYPE_DICTIONARY:
		for rid_var in (military["occupations"] as Dictionary).keys():
			var ov: Variant = (military["occupations"] as Dictionary)[rid_var]
			if typeof(ov) != TYPE_DICTIONARY:
				continue
			occ_out[str(rid_var)] = {
				"by": str((ov as Dictionary).get("by", "")),
				"from": str((ov as Dictionary).get("from", "")),
				"since_turn": int((ov as Dictionary).get("since_turn", 0)),
				"since_year": int((ov as Dictionary).get("since_year", START_YEAR)),
				"since_quarter": int((ov as Dictionary).get("since_quarter", 1)),
			}
	military["occupations"] = occ_out
	# --- contadores y listas del trimestre ---
	for key in ["army_counter", "battle_counter", "war_counter"]:
		if not military.has(key):
			military[key] = 0
		else:
			military[key] = int(military[key])
	if typeof(military.get("quarter_reports", [])) != TYPE_ARRAY:
		military["quarter_reports"] = []
	if typeof(military.get("quarter_wars", [])) != TYPE_ARRAY:
		military["quarter_wars"] = []
	if typeof(military.get("last_battle", {})) != TYPE_DICTIONARY:
		military["last_battle"] = {}
	if typeof(military.get("ai_last", {})) != TYPE_DICTIONARY:
		military["ai_last"] = {}
	# --- batalla táctica en curso ---
	if not military.has("battle") or typeof(military["battle"]) != TYPE_DICTIONARY:
		military["battle"] = {}
	else:
		var bv: Dictionary = military["battle"]
		if not bv.is_empty():
			for key2 in ["round", "max_rounds", "cols", "rows", "attacker_start_hp", "defender_start_hp", "turn"]:
				if bv.has(key2):
					bv[key2] = int(bv[key2])
			bv["id"] = str(bv.get("id", ""))
			bv["attacker"] = str(bv.get("attacker", ""))
			bv["defender"] = str(bv.get("defender", ""))
			bv["region_id"] = str(bv.get("region_id", ""))
			bv["attacker_armies"] = _string_array(bv.get("attacker_armies", []))
			bv["finished"] = bool(bv.get("finished", false))
			bv["war_declared"] = bool(bv.get("war_declared", false))
			bv["winner"] = str(bv.get("winner", ""))
			var units_out: Array = []
			if typeof(bv.get("units", [])) == TYPE_ARRAY:
				for uv in (bv["units"] as Array):
					if typeof(uv) != TYPE_DICTIONARY:
						continue
					var u: Dictionary = uv
					units_out.append({
						"idx": int(u.get("idx", 0)),
						"side": str(u.get("side", "")),
						"unit_id": str(u.get("unit_id", "")),
						"army_id": str(u.get("army_id", "")),
						"hp": int(u.get("hp", 0)),
						"hp_max": int(u.get("hp_max", 1)),
						"attack": int(u.get("attack", 1)),
						"defense": int(u.get("defense", 1)),
						"morale": int(u.get("morale", 70)),
						"training": int(u.get("training", 50)),
						"col": int(u.get("col", 0)),
						"row": int(u.get("row", 0)),
						"moved": bool(u.get("moved", false)),
						"acted": bool(u.get("acted", false)),
						"holding": bool(u.get("holding", false)),
						"retreated": bool(u.get("retreated", false)),
						"alive": bool(u.get("alive", true)),
					})
			bv["units"] = units_out
			var tiles_out: Array = []
			if typeof(bv.get("tiles", [])) == TYPE_ARRAY:
				for tv in (bv["tiles"] as Array):
					if typeof(tv) != TYPE_DICTIONARY:
						continue
					var t: Dictionary = tv
					tiles_out.append({
						"col": int(t.get("col", 0)),
						"row": int(t.get("row", 0)),
						"tile": str(t.get("tile", "")),
						"file": str(t.get("file", "")),
						"move_cost": float(t.get("move_cost", 1)),
						"defense": int(t.get("defense", 0)),
						"passable": bool(t.get("passable", true)),
					})
			bv["tiles"] = tiles_out
			bv["log"] = _string_array(bv.get("log", []))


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
		"campaign_id": campaign_id,
		"enabled_campaigns": enabled_campaigns.duplicate(true),
		"rng_state": rng_state,
		"rng_position": rng_position,
		"economy": economy.duplicate(true),
		"military": military.duplicate(true),
	}


func from_dict(data: Dictionary) -> void:
	# Carga tolerante: campos ausentes (saves R1/v1) toman defaults documentados.
	campaign_id = str(data.get("campaign_id", SAMPLE_CAMPAIGN_ID))
	is_campaign = campaign_id == CAMPAIGN_ID
	enabled_campaigns = ENABLED_CAMPAIGNS.duplicate()
	var dataset: Dictionary = _load_campaign_dataset() if is_campaign else _load_dataset()
	factions = dataset.get("factions", {}).duplicate(true)
	regions = dataset.get("regions", {}).duplicate(true)
	var raw_factions: Variant = data.get("factions", null)
	if typeof(raw_factions) == TYPE_DICTIONARY and not (raw_factions as Dictionary).is_empty():
		var normalized_factions: Dictionary = {}
		for fid_var in (raw_factions as Dictionary).keys():
			var fid: String = str(fid_var)
			var fv: Variant = (raw_factions as Dictionary)[fid_var]
			if typeof(fv) != TYPE_DICTIONARY:
				continue
			var fd: Dictionary = (fv as Dictionary).duplicate(true)
			fd["id"] = fid
			if fd.has("name"):
				fd["name"] = str(fd["name"])
			if fd.has("color"):
				fd["color"] = str(fd["color"])
			for int_key in ["treasury", "prestige", "merchants", "start_year"]:
				if fd.has(int_key):
					fd[int_key] = int(fd[int_key])
			if fd.has("playable"):
				fd["playable"] = bool(fd["playable"])
			if fd.has("military_posture"):
				fd["military_posture"] = str(fd["military_posture"])
			normalized_factions[fid] = fd
		if not normalized_factions.is_empty():
			factions = normalized_factions
	var raw_regions: Variant = data.get("regions", null)
	if typeof(raw_regions) == TYPE_DICTIONARY and not (raw_regions as Dictionary).is_empty():
		var normalized_regions: Dictionary = {}
		for rid_var in (raw_regions as Dictionary).keys():
			var rid: String = str(rid_var)
			var rv: Variant = (raw_regions as Dictionary)[rid_var]
			if typeof(rv) != TYPE_DICTIONARY:
				continue
			var rd: Dictionary = rv
			var out: Dictionary = {
				"id": rid,
				"name": str(rd.get("name", rid)),
				"faction": str(rd.get("faction", "")),
				"adjacent": _string_array(rd.get("adjacent", [])),
				"terrain": str(rd.get("terrain", "")),
				"culture": str(rd.get("culture", "")),
				"koeppen": str(rd.get("koeppen", "")),
			}
			# Campos económicos R2: solo se copian si estaban presentes (roundtrip R1).
			if rd.has("population"):
				out["population"] = int(rd["population"])
			if rd.has("base_wealth"):
				out["base_wealth"] = int(rd["base_wealth"])
			if rd.has("has_city"):
				out["has_city"] = bool(rd["has_city"])
			if rd.has("buildings") and typeof(rd["buildings"]) == TYPE_ARRAY:
				out["buildings"] = _string_array(rd["buildings"])
			if rd.has("build_queue") and typeof(rd["build_queue"]) == TYPE_ARRAY:
				out["build_queue"] = (rd["build_queue"] as Array).duplicate(true)
			if rd.has("craft"):
				out["craft"] = str(rd["craft"])
			if rd.has("initial_buildings") and typeof(rd["initial_buildings"]) == TYPE_ARRAY:
				out["initial_buildings"] = _string_array(rd["initial_buildings"])
			normalized_regions[rid] = out
		if not normalized_regions.is_empty():
			regions = normalized_regions
	year = int(data.get("year", START_YEAR))
	quarter = clampi(int(data.get("quarter", START_QUARTER)), 1, 4)
	treasury = int(data.get("treasury", START_TREASURY))
	prestige = int(data.get("prestige", START_PRESTIGE))
	player_faction = str(data.get("player_faction", "france" if is_campaign else START_FACTION))
	if not factions.has(player_faction):
		if is_campaign and factions.has("france"):
			player_faction = "france"
		else:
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
	# R2: RNG y economía. Un save v1 no trae estos campos: defaults y RNG se
	# re-siembra en TurnEngine.on_state_loaded().
	var raw_rng: Variant = data.get("rng_state", "")
	rng_state = str(raw_rng) if raw_rng != null else ""
	rng_position = int(data.get("rng_position", 0))
	var raw_economy: Variant = data.get("economy", {})
	economy = (raw_economy as Dictionary).duplicate(true) if typeof(raw_economy) == TYPE_DICTIONARY else {}
	_ensure_economy_state()
	# R3: estado militar. Los saves v2/v1/v0 no traen `military`: defaults vacíos.
	var raw_military: Variant = data.get("military", {})
	military = (raw_military as Dictionary).duplicate(true) if typeof(raw_military) == TYPE_DICTIONARY else {}
	_ensure_military_state()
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


func get_owned_region_ids(owner: String = "") -> Array:
	var wanted: String = owner if owner != "" else player_faction
	var out: Array = []
	for rid_var in regions.keys():
		var region: Dictionary = get_region(str(rid_var))
		if str(region.get("faction", "")) == wanted:
			out.append(str(rid_var))
	out.sort()
	return out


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
