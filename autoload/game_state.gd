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
const FAMILY_DATA_PATH := "res://content/tsb/data/family.json"
const DIPLOMACY_DATA_PATH := "res://content/tsb/data/diplomacy.json"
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
# R4: dinastía (personajes, edades, vigor, educaciones, sucesión) y diplomacia
# (relaciones, tratados con cuenta regresiva, vasallajes, apoyo, gobernadores,
# comandantes). Ver docs/plans/r4_ag0_plan.md §4.1 y §4.2.
var dynasty: Dictionary = {}
var diplomacy: Dictionary = {}
## R5: simulación sin jugador. Con `ai_only = true` las 14 facciones (incluida
## la facción `player_faction`) se comportan como IA en economía, ejército,
## diplomacia y gobierno. Se activa desde `Engine.start_new_game(..., true)` o
## `State.new_campaign_game(..., true)`; se persiste en el save (v5). Por
## defecto false (partida normal: el jugador controla `player_faction`).
var ai_only: bool = false

## Estado efímero de sesión (no se serializa en el estado del mundo).
var has_game: bool = false


func _ready() -> void:
	# Deja un mundo de muestra válido desde el arranque; UI.in_game decide si
	# ya hay una partida iniciada.
	new_game(START_FACTION, START_SEED, START_DIFFICULTY)


func new_game(faction_id: String = START_FACTION, seed_value: int = START_SEED, difficulty_value: String = START_DIFFICULTY, ai_only_value: bool = false) -> void:
	if _is_campaign_faction(faction_id):
		new_campaign_game(faction_id, seed_value, difficulty_value, ai_only_value)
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
	ai_only = ai_only_value
	enabled_campaigns = ENABLED_CAMPAIGNS.duplicate()
	rng_state = ""
	rng_position = 0
	economy = {}
	military = {}
	dynasty = {}
	diplomacy = {}
	_ensure_economy_state()
	_ensure_military_state()
	_ensure_dynasty_state(0)
	_ensure_diplomacy_state(0)
	has_game = true


func new_campaign_game(faction_id: String = "france", seed_value: int = START_SEED, difficulty_value: String = START_DIFFICULTY, ai_only_value: bool = false) -> void:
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
	ai_only = ai_only_value
	enabled_campaigns = ENABLED_CAMPAIGNS.duplicate()
	rng_state = ""
	rng_position = 0
	economy = {}
	military = {}
	dynasty = {}
	diplomacy = {}
	_ensure_economy_state()
	_ensure_military_state()
	_ensure_dynasty_state(1)
	_ensure_diplomacy_state(1)
	has_game = true
	# R7 §5: ejército(s) inicial(es) en la capital (sin coste ni PG). Se
	# siembran aquí, ya con regiones/facciones cargadas; si Military aún no
	# existe (arranque temprano), on_turn_begin lo reintenta porque la marca
	# initial_armies_seeded queda en false.
	military["initial_armies_seeded"] = false
	var mil_seed: Node = get_node_or_null("/root/Military")
	if mil_seed != null and mil_seed.has_method("seed_initial_armies"):
		mil_seed.call("seed_initial_armies")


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
		"diplomacy_gold": 0,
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
					# R7 §7: entrenamiento y munición por batallón. -1 = no
					# especificado (saves v6 o anteriores): Military resuelve el
					# valor base del tipo (training de units.json / ammo 40).
					"training": int(u.get("training", -1)),
					"ammo": int(u.get("ammo", -1)),
					"ammo_max": int(u.get("ammo_max", 0)),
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
	# R7 §6: contador de batallones reclutados por facción+provincia en el
	# trimestre de juego en curso. Forma: {"fid|region": {"turn": int, "count": int}}.
	# on_turn_begin lo limpia; el turno almacenado evita contar de más si un
	# save se carga en otro trimestre. Los saves v6 o anteriores no lo traen: {}.
	var rc_out: Dictionary = {}
	if typeof(military.get("recruit_counts")) == TYPE_DICTIONARY:
		for key_v in (military["recruit_counts"] as Dictionary).keys():
			var rv: Variant = (military["recruit_counts"] as Dictionary)[key_v]
			if typeof(rv) != TYPE_DICTIONARY:
				continue
			rc_out[str(key_v)] = {
				"turn": int((rv as Dictionary).get("turn", -1)),
				"count": maxi(0, int((rv as Dictionary).get("count", 0))),
			}
	# R7 §6 (migración): saves anteriores a R7 sin recruit_counts pero con
	# órdenes de reclutamiento en used_orders. El formato antiguo
	# "military_recruit:<region>" podía reclutar hasta 3 batallones: se cuenta
	# como 3 (tope seguro). El formato nuevo "...:<region>:<n>" cuenta al menos n.
	if rc_out.is_empty() and typeof(used_orders) == TYPE_DICTIONARY:
		var prefix_r: String = "military_recruit:"
		var turn_now: int = (year - START_YEAR) * 4 + (quarter - 1)
		for okey_v in used_orders.keys():
			var okey: String = str(okey_v)
			if not okey.begins_with(prefix_r):
				continue
			var rest: String = okey.substr(prefix_r.length())
			var parts: PackedStringArray = rest.split(":")
			var rid_m: String = str(parts[0]) if parts.size() > 0 else ""
			if rid_m == "":
				continue
			var cnt: int = 3
			if parts.size() > 1 and str(parts[1]).is_valid_int():
				cnt = maxi(1, int(parts[1]))
			var key_m: String = "%s|%s" % [player_faction, rid_m]
			var prev_m: int = int((rc_out[key_m] as Dictionary).get("count", 0)) if rc_out.has(key_m) else 0
			rc_out[key_m] = {"turn": turn_now, "count": maxi(prev_m, cnt)}
	military["recruit_counts"] = rc_out
	# R7 §5: los ejércitos iniciales solo se siembran en partida nueva. En
	# saves v6 o anteriores (sin la marca) se asume true para no sembrar de más.
	military["initial_armies_seeded"] = bool(military.get("initial_armies_seeded", true))
	if typeof(military.get("quarter_reports", [])) != TYPE_ARRAY:
		military["quarter_reports"] = []
	if typeof(military.get("quarter_wars", [])) != TYPE_ARRAY:
		military["quarter_wars"] = []
	if typeof(military.get("last_battle", {})) != TYPE_DICTIONARY:
		military["last_battle"] = {}
	if typeof(military.get("ai_last", {})) != TYPE_DICTIONARY:
		military["ai_last"] = {}
	# R5: memoria anual de la IA militar (ataques/guerras por facción y año);
	# se reinicia al cambiar de año. Los saves v4 no traen el campo: {}.
	var ai_year_out: Dictionary = {}
	if typeof(military.get("ai_year")) == TYPE_DICTIONARY:
		for fid_var in (military["ai_year"] as Dictionary).keys():
			var yv: Variant = (military["ai_year"] as Dictionary)[fid_var]
			if typeof(yv) != TYPE_DICTIONARY:
				continue
			ai_year_out[str(fid_var)] = {
				"year": int((yv as Dictionary).get("year", -1)),
				"attacks": int((yv as Dictionary).get("attacks", 0)),
				"wars": int((yv as Dictionary).get("wars", 0)),
			}
	military["ai_year"] = ai_year_out
	# R5: registro persistente de conquistas (para el tope de botín por guerra
	# de la IA y para auditoría). Los saves v4 no traen el campo: [].
	var clog_out: Array = []
	if typeof(military.get("conquest_log")) == TYPE_ARRAY:
		for item in (military["conquest_log"] as Array):
			if typeof(item) != TYPE_DICTIONARY:
				continue
			clog_out.append({
				"by": str((item as Dictionary).get("by", "")),
				"from": str((item as Dictionary).get("from", "")),
				"region": str((item as Dictionary).get("region", "")),
				"turn": int((item as Dictionary).get("turn", 0)),
				"year": int((item as Dictionary).get("year", START_YEAR)),
			})
	military["conquest_log"] = clog_out
	# --- batalla táctica en curso ---
	# R6: la batalla N3 2.5D conserva todo su estado (posiciones continuas,
	# miembros, navegación, eventos, generales, retirada) al guardar/cargar.
	if not military.has("battle") or typeof(military["battle"]) != TYPE_DICTIONARY:
		military["battle"] = {}
	elif not (military["battle"] as Dictionary).is_empty():
		military["battle"] = _normalize_tactical_battle(military["battle"] as Dictionary)


## R6: normaliza la batalla táctica N3 (2.5D) tras cargar de JSON. Conserva
## posiciones continuas, miembros, eventos, navegación, generales y retirada;
## completa defaults para saves v5 (malla 4x3 legacy sin estos campos).
func _normalize_tactical_battle(src: Dictionary) -> Dictionary:
	var out: Dictionary = src.duplicate(true)
	var cols: int = maxi(1, int(out.get("cols", 4)))
	var rows: int = maxi(1, int(out.get("rows", 3)))
	for key in ["version", "round", "max_rounds", "cols", "rows", "attacker_start_hp", "defender_start_hp", "attacker_start_members", "defender_start_members", "event_seq", "phase_seq", "turn"]:
		if out.has(key):
			out[key] = int(out[key])
	out["id"] = str(out.get("id", ""))
	out["type"] = str(out.get("type", "N3"))
	out["mode"] = str(out.get("mode", "tactical_2_5d"))
	out["phase"] = str(out.get("phase", ""))
	out["attacker"] = str(out.get("attacker", ""))
	out["defender"] = str(out.get("defender", ""))
	out["region_id"] = str(out.get("region_id", ""))
	out["region_name"] = str(out.get("region_name", ""))
	out["defender_army_id"] = str(out.get("defender_army_id", ""))
	out["winner"] = str(out.get("winner", ""))
	out["attacker_armies"] = _string_array(out.get("attacker_armies", []))
	out["finished"] = bool(out.get("finished", false))
	out["war_declared"] = bool(out.get("war_declared", false))
	out["season_label"] = str(out.get("season_label", ""))
	out["log"] = _string_array(out.get("log", []))
	# rejilla de nombres de tile [row][col]
	if typeof(out.get("grid")) != TYPE_ARRAY:
		var grid_out: Array = []
		var by_cell: Dictionary = {}
		if typeof(out.get("tiles")) == TYPE_ARRAY:
			for tv in (out.get("tiles") as Array):
				if typeof(tv) == TYPE_DICTIONARY:
					by_cell["%d,%d" % [int((tv as Dictionary).get("col", 0)), int((tv as Dictionary).get("row", 0))]] = str((tv as Dictionary).get("tile", "pastizal"))
		for r in range(rows):
			var row_arr: Array = []
			for c in range(cols):
				row_arr.append(str(by_cell.get("%d,%d" % [c, r], "pastizal")))
			grid_out.append(row_arr)
		out["grid"] = grid_out
	var tiles_out: Array = []
	if typeof(out.get("tiles")) == TYPE_ARRAY:
		for tv2 in (out.get("tiles") as Array):
			if typeof(tv2) != TYPE_DICTIONARY:
				continue
			var t: Dictionary = tv2
			tiles_out.append({
				"col": int(t.get("col", 0)), "row": int(t.get("row", 0)),
				"tile": str(t.get("tile", "")), "file": str(t.get("file", "")),
				"move_cost": float(t.get("move_cost", 1)), "defense": int(t.get("defense", 0)),
				"passable": bool(t.get("passable", true)),
			})
	out["tiles"] = tiles_out
	if typeof(out.get("nav")) == TYPE_DICTIONARY:
		var nav_in: Dictionary = out["nav"]
		var blocked_out: Array = []
		if typeof(nav_in.get("blocked")) == TYPE_ARRAY:
			for bv in (nav_in["blocked"] as Array):
				blocked_out.append(1 if int(bv) != 0 else 0)
		out["nav"] = {
			"cols": int(nav_in.get("cols", cols * 3)), "rows": int(nav_in.get("rows", rows * 3)),
			"scale": int(nav_in.get("scale", 3)),
			"cell_cols": int(nav_in.get("cell_cols", cols)), "cell_rows": int(nav_in.get("cell_rows", rows)),
			"blocked": blocked_out,
		}
	var units_out: Array = []
	if typeof(out.get("units")) == TYPE_ARRAY:
		for uv in (out["units"] as Array):
			if typeof(uv) != TYPE_DICTIONARY:
				continue
			var u: Dictionary = (uv as Dictionary).duplicate(true)
			var hp_max: int = maxi(1, int(u.get("hp_max", 1)))
			var hp: int = clampi(int(u.get("hp", 0)), 0, hp_max)
			var mm: int = maxi(1, int(u.get("members_max", 200)))
			var mem_v: int = int(u.get("members", int(roundf(float(hp) / float(hp_max) * float(mm)))))
			var col: int = clampi(int(u.get("col", 0)), 0, cols - 1)
			var row: int = clampi(int(u.get("row", 0)), 0, rows - 1)
			var x: float = clampf(float(u.get("x", (float(col) + 0.5) / float(cols))), 0.0, 1.0)
			var y: float = clampf(float(u.get("y", (float(row) + 0.5) / float(rows))), 0.0, 1.0)
			u["idx"] = int(u.get("idx", 0))
			u["side"] = str(u.get("side", ""))
			u["unit_id"] = str(u.get("unit_id", ""))
			u["unit_name"] = str(u.get("unit_name", ""))
			u["unit_type"] = str(u.get("unit_type", "infantry"))
			u["army_id"] = str(u.get("army_id", ""))
			u["hp"] = hp
			u["hp_max"] = hp_max
			u["members"] = clampi(mem_v, 0, mm)
			u["members_max"] = mm
			u["attack"] = int(u.get("attack", 1))
			u["defense"] = int(u.get("defense", 1))
			u["morale"] = int(u.get("morale", 70))
			u["training"] = int(u.get("training", 50))
			# R7 §7: base de entrenamiento del tipo y munición del batallón.
			# ammo = -1 en saves anteriores sin el campo: Military resuelve el
			# valor por defecto del tipo (no penaliza a arqueros de saves viejos).
			u["training_base"] = int(u.get("training_base", 50))
			u["ammo"] = int(u.get("ammo", -1))
			u["ammo_max"] = int(u.get("ammo_max", 0))
			u["x"] = x
			u["y"] = y
			u["prev_x"] = clampf(float(u.get("prev_x", x)), 0.0, 1.0)
			u["prev_y"] = clampf(float(u.get("prev_y", y)), 0.0, 1.0)
			u["col"] = col
			u["row"] = row
			u["tile"] = str(u.get("tile", ""))
			u["vx"] = float(u.get("vx", 0.0))
			u["vy"] = float(u.get("vy", 0.0))
			u["speed"] = float(u.get("speed", 1.7))
			u["speed_max"] = float(u.get("speed_max", u["speed"]))
			u["accel"] = float(u.get("accel", 4.0))
			u["decel"] = float(u.get("decel", 5.0))
			u["facing"] = str(u.get("facing", "E" if str(u.get("side", "")) == "attacker" else "W"))
			u["dir_x"] = 1 if int(u.get("dir_x", 1 if str(u.get("side", "")) == "attacker" else -1)) >= 0 else -1
			u["range_cells"] = float(u.get("range_cells", 2.0 if str(u.get("unit_type", "")) in ["ranged", "artillery"] else 1.45))
			for bk in ["moved", "acted", "holding", "retreated", "alive", "routed", "retreating", "retreat_failed"]:
				u[bk] = bool(u.get(bk, bk == "alive"))
			u["retreat_progress"] = clampf(float(u.get("retreat_progress", 0.0)), 0.0, 1.0)
			u["state"] = str(u.get("state", "idle"))
			u["anim"] = str(u.get("anim", "idle"))
			u["anim_seq"] = int(u.get("anim_seq", 0))
			u["hit_count"] = int(u.get("hit_count", 0))
			u["members_lost_total"] = int(u.get("members_lost_total", 0))
			if typeof(u.get("last_hit")) != TYPE_DICTIONARY:
				u["last_hit"] = {}
			u["move_duration"] = float(u.get("move_duration", 0.0))
			var track_out: Array = []
			if typeof(u.get("move_track")) == TYPE_ARRAY:
				for p in (u["move_track"] as Array):
					if typeof(p) == TYPE_ARRAY and (p as Array).size() >= 3:
						track_out.append([float((p as Array)[0]), float((p as Array)[1]), float((p as Array)[2])])
			u["move_track"] = track_out
			var path_out: Array = []
			if typeof(u.get("move_path")) == TYPE_ARRAY:
				for p2 in (u["move_path"] as Array):
					if typeof(p2) == TYPE_ARRAY and (p2 as Array).size() >= 2:
						path_out.append([float((p2 as Array)[0]), float((p2 as Array)[1])])
			u["move_path"] = path_out
			units_out.append(u)
	out["units"] = units_out
	for ek in ["events", "phase_events"]:
		var ev_out: Array = []
		if typeof(out.get(ek)) == TYPE_ARRAY:
			for ev in (out.get(ek) as Array):
				if typeof(ev) != TYPE_DICTIONARY:
					continue
				var e: Dictionary = (ev as Dictionary).duplicate(true)
				e["seq"] = int(e.get("seq", 0))
				e["phase"] = int(e.get("phase", 0))
				e["round"] = int(e.get("round", 0))
				e["t"] = float(e.get("t", 0.0))
				e["type"] = str(e.get("type", ""))
				ev_out.append(e)
		out[ek] = ev_out
	for dk in ["field", "rules", "generals", "side_generals", "quality", "retreat_exit"]:
		if out.has(dk) and typeof(out[dk]) != TYPE_DICTIONARY:
			out[dk] = {}
	var norm_v: Variant = _normalize_value(out)
	return norm_v if typeof(norm_v) == TYPE_DICTIONARY else out


# ---------------------------------------------------------------------------
# R4 — Dinastía y diplomacia (estado normalizado y persistido en save v4)
# ---------------------------------------------------------------------------

func _relation_key(a: String, b: String) -> String:
	return (a + "|" + b) if a < b else (b + "|" + a)


func _empty_diplomacy_state() -> Dictionary:
	return {
		"version": 1,
		"relations": {},
		"alliances": [],
		"tributes": [],
		"vassalages": [],
		"peaces": [],
		"marriages": [],
		"governors": {},
		"commanders": {},
		"support": {},
		"support_last_delta": {},
		"casus_belli": [],
		"offers": [],
		"bribes": {},
		"quarter_events": [],
		"offer_counter": 0,
		"ai_last": {},
		# R5 (D-097): facciones eliminadas por conquista total, en orden de
		# desaparición. Cada entrada: {faction, by, year, quarter, turn,
		# regions, mode}. Los saves v4 no traen el campo: default [].
		"eliminated": [],
	}


func _normalize_person(src: Dictionary, role: String) -> Dictionary:
	var out: Dictionary = src.duplicate(true)
	out["id"] = str(out.get("id", ""))
	out["name"] = str(out.get("name", ""))
	out["age"] = int(out.get("age", 0))
	out["gender"] = str(out.get("gender", "male"))
	if out.has("vigor"):
		out["vigor"] = int(out["vigor"])
	if out.has("vigor_max"):
		out["vigor_max"] = int(out["vigor_max"])
	if role in ["ruler", "relative", "courtier", "spouse"]:
		out["command"] = int(out.get("command", 50))
	if role == "ruler":
		out["portrait"] = str(out.get("portrait", ""))
		out["education"] = str(out.get("education", ""))
		out["married"] = bool(out.get("married", false))
	if role == "child":
		out["education"] = str(out.get("education", ""))
		out["educated"] = bool(out.get("educated", false))
		out["married"] = bool(out.get("married", false))
		out["command"] = int(out.get("command", 0))
		out["alive"] = bool(out.get("alive", true))
	if role == "spouse":
		out["portrait"] = str(out.get("portrait", ""))
	if role == "relative":
		out["relation"] = str(out.get("relation", "pariente"))
		out["alive"] = bool(out.get("alive", true))
	if role == "courtier":
		out["portrait"] = str(out.get("portrait", ""))
		out["alive"] = bool(out.get("alive", true))
	return out



## R4: normaliza los eventos del trimestre (kind/faction/player/vars). Al cargar
## de JSON los números llegan como float (3.0) y los textos mostrarían "3.0";
## _normalize_value los convierte a int cuando son enteros, igual que el hash.
func _normalize_event_list(value: Variant) -> Array:
	var out: Array = []
	if typeof(value) != TYPE_ARRAY:
		return out
	for ev_v in (value as Array):
		if typeof(ev_v) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = (ev_v as Dictionary).duplicate(true)
		e["kind"] = str(e.get("kind", ""))
		e["faction"] = str(e.get("faction", ""))
		e["player"] = bool(e.get("player", false))
		var vars_v: Variant = e.get("vars", {})
		if typeof(vars_v) == TYPE_DICTIONARY:
			e["vars"] = _normalize_value(vars_v)
		out.append(e)
	return out


func _ensure_dynasty_state(initial_mode: int = 0) -> void:
	if typeof(dynasty) != TYPE_DICTIONARY:
		dynasty = {}
	var empty_factions: bool = typeof(dynasty.get("factions")) != TYPE_DICTIONARY or (dynasty.get("factions", {}) as Dictionary).is_empty()
	if not is_campaign:
		if empty_factions:
			dynasty = {"version": 1, "factions": {}, "counter": 0, "quarter_events": [], "ai_last": {}}
		return
	if empty_factions:
		var mode: int = initial_mode
		if mode == 0:
			# Migración v3→v4 (o save sin dinastía): dinastía mínima.
			mode = 2
		var data: Variant = _read_json(FAMILY_DATA_PATH)
		var src_factions: Dictionary = {}
		if typeof(data) == TYPE_DICTIONARY and typeof((data as Dictionary).get("factions")) == TYPE_DICTIONARY:
			src_factions = (data as Dictionary)["factions"]
		var built: Dictionary = {}
		var fids: Array = src_factions.keys()
		fids.sort()
		for fid_var in fids:
			var fid: String = str(fid_var)
			var src: Dictionary = src_factions[fid_var] if typeof(src_factions[fid_var]) == TYPE_DICTIONARY else {}
			var r: Dictionary = src.get("ruler", {}) if typeof(src.get("ruler", {})) == TYPE_DICTIONARY else {}
			var has_spouse: bool = typeof(src.get("spouse")) == TYPE_DICTIONARY
			var ruler_out: Dictionary = {
				"id": str(r.get("id", fid + "_ruler")),
				"name": str(r.get("name", "")),
				"age": int(r.get("age", 30)),
				"gender": str(r.get("gender", "male")),
				"command": int(r.get("command", 50)),
				"vigor": int(r.get("vigor", 70)),
				"vigor_max": int(r.get("vigor_max", 70)),
				"portrait": str(r.get("portrait", "")),
				"education": str(r.get("education", "")),
				"married": bool(r.get("married", has_spouse)),
			}
			var spouse_out: Dictionary = {}
			if mode == 1 and has_spouse:
				spouse_out = _normalize_person(src["spouse"], "spouse")
			var children_out: Array = []
			if mode == 1 and typeof(src.get("children")) == TYPE_ARRAY:
				for cv in (src["children"] as Array):
					if typeof(cv) == TYPE_DICTIONARY:
						children_out.append(_normalize_person(cv, "child"))
			var relatives_out: Array = []
			if typeof(src.get("relatives")) == TYPE_ARRAY:
				for rv in (src["relatives"] as Array):
					if typeof(rv) == TYPE_DICTIONARY:
						relatives_out.append(_normalize_person(rv, "relative"))
			var courtiers_out: Array = []
			if typeof(src.get("courtiers")) == TYPE_ARRAY:
				for kv in (src["courtiers"] as Array):
					if typeof(kv) == TYPE_DICTIONARY:
						courtiers_out.append(_normalize_person(kv, "courtier"))
			built[fid] = {
				"ruler": _normalize_person(ruler_out, "ruler"),
				"spouse": spouse_out,
				"children": children_out,
				"relatives": relatives_out,
				"courtiers": courtiers_out,
				"fertility": float(src.get("fertility", 0.16)),
				"regency": bool(src.get("regency", false)),
				"ruler_id": str(ruler_out["id"]),
			}
		dynasty = {"version": 1, "factions": built, "counter": 0, "quarter_events": [], "ai_last": {}}
		return
	# Normalizar un estado existente (v4) para que el roundtrip sea determinista.
	if not dynasty.has("version"):
		dynasty["version"] = 1
	dynasty["version"] = int(dynasty["version"])
	dynasty["counter"] = int(dynasty.get("counter", 0))
	dynasty["quarter_events"] = _normalize_event_list(dynasty.get("quarter_events", []))
	if typeof(dynasty.get("ai_last")) != TYPE_DICTIONARY:
		dynasty["ai_last"] = {}
	var facs: Dictionary = dynasty["factions"]
	for fid_var in facs.keys():
		var f: Dictionary = facs[fid_var]
		if typeof(f.get("ruler")) == TYPE_DICTIONARY:
			f["ruler"] = _normalize_person(f["ruler"], "ruler")
		if typeof(f.get("spouse")) == TYPE_DICTIONARY and not (f["spouse"] as Dictionary).is_empty():
			f["spouse"] = _normalize_person(f["spouse"], "spouse")
		else:
			f["spouse"] = {}
		for key in ["children", "relatives", "courtiers"]:
			var role: String = str(key).trim_suffix("s")
			var out: Array = []
			if typeof(f.get(key)) == TYPE_ARRAY:
				for pv in (f[key] as Array):
					if typeof(pv) == TYPE_DICTIONARY:
						out.append(_normalize_person(pv, role))
			f[key] = out
		f["fertility"] = float(f.get("fertility", 0.16))
		f["regency"] = bool(f.get("regency", false))
		var ruler_d: Dictionary = f.get("ruler", {}) if typeof(f.get("ruler")) == TYPE_DICTIONARY else {}
		f["ruler_id"] = str(f.get("ruler_id", str(ruler_d.get("id", ""))))


func _ensure_diplomacy_state(initial_mode: int = 0) -> void:
	if typeof(diplomacy) != TYPE_DICTIONARY:
		diplomacy = {}
	var has_state: bool = typeof(diplomacy.get("support")) == TYPE_DICTIONARY and not (diplomacy.get("support", {}) as Dictionary).is_empty()
	if not is_campaign:
		if not has_state:
			diplomacy = _empty_diplomacy_state()
		return
	if not has_state:
		var mode: int = initial_mode
		if mode == 0:
			mode = 2
		diplomacy = _empty_diplomacy_state()
		var support_out: Dictionary = {}
		var relations_out: Dictionary = {}
		var fids: Array = factions.keys()
		fids.sort()
		for fid_var in fids:
			support_out[str(fid_var)] = 50
		var data: Variant = _read_json(DIPLOMACY_DATA_PATH)
		if typeof(data) == TYPE_DICTIONARY:
			var s: Dictionary = (data as Dictionary).get("support", {}) if typeof((data as Dictionary).get("support")) == TYPE_DICTIONARY else {}
			var initial_support: int = clampi(int(s.get("initial", 50)), 0, 100)
			for k in support_out.keys():
				support_out[k] = initial_support
			if mode == 1:
				var rel: Dictionary = (data as Dictionary).get("relations", {}) if typeof((data as Dictionary).get("relations")) == TYPE_DICTIONARY else {}
				if typeof(rel.get("pairs")) == TYPE_ARRAY:
					for pv in (rel["pairs"] as Array):
						if typeof(pv) == TYPE_ARRAY and (pv as Array).size() >= 3:
							var a: String = str(pv[0])
							var b: String = str(pv[1])
							if a != "" and b != "" and a != b and factions.has(a) and factions.has(b):
								relations_out[_relation_key(a, b)] = clampi(int(pv[2]), -100, 100)
		diplomacy["support"] = support_out
		diplomacy["relations"] = relations_out
		for k in support_out.keys():
			(diplomacy["support_last_delta"] as Dictionary)[k] = 0
		return
	# Normalizar un estado existente (v4).
	if not diplomacy.has("version"):
		diplomacy["version"] = 1
	diplomacy["version"] = int(diplomacy["version"])
	var rel_out: Dictionary = {}
	if typeof(diplomacy.get("relations")) == TYPE_DICTIONARY:
		for k in (diplomacy["relations"] as Dictionary).keys():
			rel_out[str(k)] = clampi(int((diplomacy["relations"] as Dictionary)[k]), -100, 100)
	diplomacy["relations"] = rel_out
	for key in ["alliances", "peaces", "marriages"]:
		var out: Array = []
		if typeof(diplomacy.get(key)) == TYPE_ARRAY:
			for item in (diplomacy[key] as Array):
				if typeof(item) != TYPE_DICTIONARY:
					continue
				var d: Dictionary = (item as Dictionary).duplicate(true)
				d["a"] = str(d.get("a", ""))
				d["b"] = str(d.get("b", ""))
				for ik in ["since_year", "until_year", "years", "war_quarters"]:
					if d.has(ik):
						d[ik] = int(d[ik])
				if key == "marriages":
					d["child_id"] = str(d.get("child_id", ""))
				if key == "peaces":
					d["forced"] = bool(d.get("forced", true))
				out.append(d)
		diplomacy[key] = out
	var tr_out: Array = []
	if typeof(diplomacy.get("tributes")) == TYPE_ARRAY:
		for item in (diplomacy["tributes"] as Array):
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var d: Dictionary = (item as Dictionary).duplicate(true)
			d["from"] = str(d.get("from", ""))
			d["to"] = str(d.get("to", ""))
			for ik in ["gold_per_year", "since_year", "until_year", "years"]:
				if d.has(ik):
					d[ik] = int(d[ik])
			tr_out.append(d)
	diplomacy["tributes"] = tr_out
	var va_out: Array = []
	if typeof(diplomacy.get("vassalages")) == TYPE_ARRAY:
		for item in (diplomacy["vassalages"] as Array):
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var d: Dictionary = (item as Dictionary).duplicate(true)
			d["vassal"] = str(d.get("vassal", ""))
			d["lord"] = str(d.get("lord", ""))
			for ik in ["since_year", "tribute_per_year"]:
				if d.has(ik):
					d[ik] = int(d[ik])
			va_out.append(d)
	diplomacy["vassalages"] = va_out
	var gov_out: Dictionary = {}
	if typeof(diplomacy.get("governors")) == TYPE_DICTIONARY:
		for rid in (diplomacy["governors"] as Dictionary).keys():
			var gv: Variant = (diplomacy["governors"] as Dictionary)[rid]
			if typeof(gv) == TYPE_DICTIONARY:
				gov_out[str(rid)] = {"faction": str((gv as Dictionary).get("faction", "")), "character": str((gv as Dictionary).get("character", ""))}
	diplomacy["governors"] = gov_out
	var cmd_out: Dictionary = {}
	if typeof(diplomacy.get("commanders")) == TYPE_DICTIONARY:
		for aid in (diplomacy["commanders"] as Dictionary).keys():
			cmd_out[str(aid)] = str((diplomacy["commanders"] as Dictionary)[aid])
	diplomacy["commanders"] = cmd_out
	var sup_out: Dictionary = {}
	if typeof(diplomacy.get("support")) == TYPE_DICTIONARY:
		for fid in (diplomacy["support"] as Dictionary).keys():
			sup_out[str(fid)] = clampi(int((diplomacy["support"] as Dictionary)[fid]), 0, 100)
	for fid in factions.keys():
		if not sup_out.has(str(fid)):
			sup_out[str(fid)] = 50
	diplomacy["support"] = sup_out
	var delta_out: Dictionary = {}
	var raw_delta: Dictionary = diplomacy.get("support_last_delta", {}) if typeof(diplomacy.get("support_last_delta")) == TYPE_DICTIONARY else {}
	for fid in sup_out.keys():
		delta_out[fid] = int(raw_delta.get(fid, 0))
	diplomacy["support_last_delta"] = delta_out
	var cb_out: Array = []
	if typeof(diplomacy.get("casus_belli")) == TYPE_ARRAY:
		for item in (diplomacy["casus_belli"] as Array):
			if typeof(item) == TYPE_DICTIONARY:
				cb_out.append({
					"by": str((item as Dictionary).get("by", "")),
					"against": str((item as Dictionary).get("against", "")),
					"reason": str((item as Dictionary).get("reason", "")),
					"since_year": int((item as Dictionary).get("since_year", START_YEAR)),
				})
	diplomacy["casus_belli"] = cb_out
	var of_out: Array = []
	if typeof(diplomacy.get("offers")) == TYPE_ARRAY:
		for item in (diplomacy["offers"] as Array):
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var d: Dictionary = (item as Dictionary).duplicate(true)
			d["id"] = str(d.get("id", ""))
			d["from"] = str(d.get("from", ""))
			d["to"] = str(d.get("to", ""))
			d["kind"] = str(d.get("kind", ""))
			for ik in ["years", "gold_per_year", "created_year", "created_quarter"]:
				if d.has(ik):
					d[ik] = int(d[ik])
			of_out.append(d)
	diplomacy["offers"] = of_out
	var br_out: Dictionary = {}
	if typeof(diplomacy.get("bribes")) == TYPE_DICTIONARY:
		for pk in (diplomacy["bribes"] as Dictionary).keys():
			var bv: Variant = (diplomacy["bribes"] as Dictionary)[pk]
			if typeof(bv) == TYPE_DICTIONARY:
				br_out[str(pk)] = {"year": int((bv as Dictionary).get("year", 0)), "count": int((bv as Dictionary).get("count", 0))}
	diplomacy["bribes"] = br_out
	diplomacy["quarter_events"] = _normalize_event_list(diplomacy.get("quarter_events", []))
	diplomacy["offer_counter"] = int(diplomacy.get("offer_counter", 0))
	if typeof(diplomacy.get("ai_last")) != TYPE_DICTIONARY:
		diplomacy["ai_last"] = {}
	# R5 (D-097): facciones eliminadas. Los saves v4 no traen el campo: [].
	var elim_out: Array = []
	if typeof(diplomacy.get("eliminated")) == TYPE_ARRAY:
		for item in (diplomacy["eliminated"] as Array):
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var d: Dictionary = (item as Dictionary).duplicate(true)
			d["faction"] = str(d.get("faction", ""))
			d["by"] = str(d.get("by", ""))
			d["mode"] = str(d.get("mode", "liberar"))
			for ik in ["year", "quarter", "turn", "regions"]:
				if d.has(ik):
					d[ik] = int(d[ik])
			if d["faction"] != "":
				elim_out.append(d)
	diplomacy["eliminated"] = elim_out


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
		"dynasty": dynasty.duplicate(true),
		"diplomacy": diplomacy.duplicate(true),
		"ai_only": ai_only,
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
	# R4: dinastía y diplomacia. Los saves v3/v2/v1/v0 no traen estos campos:
	# la campaña recibe los defaults de migración (gobernante de datos, relaciones
	# 0, sin tratados); la muestra R1 los recibe vacíos (Familia/Diplomacia
	# deshabilitadas con campaign_only).
	var raw_dynasty: Variant = data.get("dynasty", null)
	dynasty = (raw_dynasty as Dictionary).duplicate(true) if typeof(raw_dynasty) == TYPE_DICTIONARY else {}
	_ensure_dynasty_state(0)
	var raw_diplomacy: Variant = data.get("diplomacy", null)
	diplomacy = (raw_diplomacy as Dictionary).duplicate(true) if typeof(raw_diplomacy) == TYPE_DICTIONARY else {}
	_ensure_diplomacy_state(0)
	# R5: modo sin jugador (save v5). Los saves v4/v3 no traen el campo: false.
	ai_only = bool(data.get("ai_only", false))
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


# ---------------------------------------------------------------------------
# R5 (D-097): facciones activas / eliminadas
# ---------------------------------------------------------------------------

## ¿La facción sigue en el juego? Activa = existe en `factions`, no figura en
## `diplomacy.eliminated` y conserva al menos una región. Una facción sin
## regiones (p. ej. fantasma de un save v4) nunca cuenta como activa.
func is_faction_active(faction_id: String) -> bool:
	if faction_id == "" or not factions.has(faction_id):
		return false
	if is_faction_eliminated(faction_id):
		return false
	return not get_owned_region_ids(faction_id).is_empty()


## ¿La facción fue eliminada formalmente por conquista total (D-097)?
func is_faction_eliminated(faction_id: String) -> bool:
	if faction_id == "":
		return false
	var list_value: Variant = diplomacy.get("eliminated", []) if typeof(diplomacy) == TYPE_DICTIONARY else []
	if typeof(list_value) == TYPE_ARRAY:
		for item in (list_value as Array):
			if typeof(item) == TYPE_DICTIONARY and str((item as Dictionary).get("faction", "")) == faction_id:
				return true
	return false


## Ids de facciones activas, en orden alfabético (determinista). API para que
## UI (leyenda, diplomacia, listados) deje de mostrar facciones desaparecidas.
func get_active_faction_ids() -> Array:
	var out: Array = []
	for fid_var in factions.keys():
		var fid: String = str(fid_var)
		if is_faction_active(fid):
			out.append(fid)
	out.sort()
	return out


## Ids de facciones eliminadas, en orden de desaparición.
func get_eliminated_faction_ids() -> Array:
	var out: Array = []
	var list_value: Variant = diplomacy.get("eliminated", []) if typeof(diplomacy) == TYPE_DICTIONARY else []
	if typeof(list_value) == TYPE_ARRAY:
		for item in (list_value as Array):
			if typeof(item) == TYPE_DICTIONARY:
				var fid: String = str((item as Dictionary).get("faction", ""))
				if fid != "" and not out.has(fid):
					out.append(fid)
	return out


## Añade una entrada inmediata a la crónica (D-097: desaparición de facción,
## conquista total). Mantiene las claves de las entradas anuales (year, title,
## lines, treasury, prestige) y añade `kind` para distinguirla.
func add_chronicle_entry(title: String, lines: Array, extra: Dictionary = {}) -> Dictionary:
	var entry: Dictionary = {
		"year": year,
		"title": title,
		"lines": lines.duplicate(true),
		"treasury": treasury,
		"prestige": prestige,
		"kind": str(extra.get("kind", "event")),
	}
	for key in extra.keys():
		if key != "kind":
			entry[str(key)] = extra[key]
	chronicle.append(entry.duplicate(true))
	return entry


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
