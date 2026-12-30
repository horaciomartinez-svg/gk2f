class_name EconomySystem
extends Node
## Economía jugable de GK2F (autoload `Economy`), Fase R2.
##
## Consume el content pack `content/tsb/` (datos + textos). Todas las órdenes
## del jugador pasan por `TurnEngine.can_issue_order`/`issue_order` (gating y PG).
## Las funciones devuelven códigos de error (`reason`); la UI los traduce con
## `errors.<codigo>` de `content/tsb/text/es.json`.

const GOODS_PATH := "res://content/tsb/data/goods.json"
const ZONES_PATH := "res://content/tsb/data/culture_zones.json"
const ECONOMY_PATH := "res://content/tsb/data/economy.json"
const TEXT_PATH := "res://content/tsb/text/es.json"
const BULLETIN_PATH := "res://data/bulletin_texts.json"
const EXPEDITION_VOLUME_PER_MERCHANT := 4

var _loaded: bool = false
var _goods: Dictionary = {}
var _good_order: Array[String] = []
var _zones: Dictionary = {}
var _surcharge: float = 0.20
var _economy: Dictionary = {}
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
	var goods_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(GOODS_PATH))
	if typeof(goods_raw) == TYPE_DICTIONARY:
		var list_value: Variant = (goods_raw as Dictionary).get("goods", [])
		if typeof(list_value) == TYPE_ARRAY:
			for item in (list_value as Array):
				if typeof(item) != TYPE_DICTIONARY:
					continue
				var g: Dictionary = item
				var gid: String = str(g.get("id", ""))
				if gid != "":
					_goods[gid] = g
					_good_order.append(gid)
	var zones_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(ZONES_PATH))
	if typeof(zones_raw) == TYPE_DICTIONARY:
		_surcharge = float((zones_raw as Dictionary).get("interzonal_surcharge", 0.20))
		var zones_list: Variant = (zones_raw as Dictionary).get("zones", [])
		if typeof(zones_list) == TYPE_ARRAY:
			for item in (zones_list as Array):
				if typeof(item) == TYPE_DICTIONARY:
					var z: Dictionary = item
					_zones[str(z.get("id", ""))] = z
	var econ_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(ECONOMY_PATH))
	if typeof(econ_raw) == TYPE_DICTIONARY:
		_economy = econ_raw
	var text_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(TEXT_PATH))
	if typeof(text_raw) == TYPE_DICTIONARY:
		var sections_value: Variant = (text_raw as Dictionary).get("sections", {})
		if typeof(sections_value) == TYPE_DICTIONARY:
			_text_sections = sections_value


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


func get_good_ids() -> Array:
	return _good_order.duplicate()


func get_good(good_id: String) -> Dictionary:
	_ensure_loaded()
	var value: Variant = _goods.get(good_id, {})
	return (value as Dictionary).duplicate(true) if typeof(value) == TYPE_DICTIONARY else {}


func get_good_name(good_id: String) -> String:
	return text("goods.%s.name" % good_id)


func get_good_category_name(category: String) -> String:
	return text("categories.%s" % category)


func get_craft_ids() -> Array:
	_ensure_loaded()
	var out: Array = []
	var order: Variant = _economy.get("craft_order", [])
	if typeof(order) == TYPE_ARRAY:
		for c in (order as Array):
			out.append(str(c))
	return out


func get_craft_name(craft_id: String) -> String:
	return text("crafts.%s.name" % craft_id)


func get_improvement_ids() -> Array:
	_ensure_loaded()
	var out: Array = []
	var order: Variant = _economy.get("improvement_order", [])
	if typeof(order) == TYPE_ARRAY:
		for i in (order as Array):
			out.append(str(i))
	return out


func get_improvement(improvement_id: String) -> Dictionary:
	_ensure_loaded()
	var improvements: Dictionary = _economy.get("improvements", {})
	var value: Variant = improvements.get(improvement_id, {})
	return (value as Dictionary).duplicate(true) if typeof(value) == TYPE_DICTIONARY else {}


func get_improvement_name(improvement_id: String) -> String:
	return text("improvements.%s.name" % improvement_id)


func get_improvement_effect_text(improvement_id: String) -> String:
	return text("improvements.%s.effect" % improvement_id)


func get_terrain_name(terrain: String) -> String:
	return text("terrain.%s" % terrain)


func get_zone_name(zone_id: String) -> String:
	_ensure_loaded()
	var z: Variant = _zones.get(zone_id, {})
	if typeof(z) == TYPE_DICTIONARY:
		return str((z as Dictionary).get("name", zone_id))
	return zone_id


func get_council_actions() -> Array:
	_ensure_loaded()
	return [
		{"id": "economy_market", "action": "market", "label": text("council.economy.actions.market.label"), "description": text("council.economy.actions.market.description")},
		{"id": "economy_jobs", "action": "crafts", "label": text("council.economy.actions.crafts.label"), "description": text("council.economy.actions.crafts.description")},
		{"id": "economy_expedition", "action": "expedition", "label": text("council.economy.actions.expedition.label"), "description": text("council.economy.actions.expedition.description")},
		{"id": "economy_build", "action": "build", "label": text("council.economy.actions.build.label"), "description": text("council.economy.actions.build.description")},
	]


# ---------------------------------------------------------------------------
# Tesoro, stock y mercaderes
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


func _player_only(faction_id: String) -> String:
	var state: GameState = _state()
	if state == null or not state.has_game:
		return "no_game"
	# La economía solo existe en la campaña TSB-2; la muestra R1 y los saves v1
	# conservan sus acciones deshabilitadas y no deben gastar PG ni oro.
	if not state.is_campaign:
		return "campaign_only"
	if not state.factions.has(faction_id):
		return "invalid_faction"
	if faction_id != state.player_faction:
		return "invalid_faction"
	return ""


func get_stock(faction_id: String, good_id: String) -> int:
	var state: GameState = _state()
	if state == null:
		return 0
	var stock: Dictionary = state.economy.get("stock", {})
	var fac_stock: Variant = stock.get(faction_id, {})
	if typeof(fac_stock) != TYPE_DICTIONARY:
		return 0
	return int((fac_stock as Dictionary).get(good_id, 0))


func _set_stock(faction_id: String, good_id: String, qty: int) -> void:
	var state: GameState = _state()
	if state == null:
		return
	var stock: Dictionary = state.economy.get("stock", {})
	if not stock.has(faction_id) or typeof(stock[faction_id]) != TYPE_DICTIONARY:
		stock[faction_id] = {}
	(stock[faction_id] as Dictionary)[good_id] = maxi(0, qty)


func get_merchants_total(faction_id: String) -> int:
	var state: GameState = _state()
	if state == null:
		return 0
	return int(state.get_faction(faction_id).get("merchants", 0))


func get_active_expeditions(faction_id: String = "") -> Array:
	var state: GameState = _state()
	if state == null:
		return []
	var out: Array = []
	var list_value: Variant = state.economy.get("expeditions", [])
	if typeof(list_value) == TYPE_ARRAY:
		for item in (list_value as Array):
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var exp: Dictionary = item
			if faction_id != "" and str(exp.get("faction", "")) != faction_id:
				continue
			out.append(exp.duplicate(true))
	return out


func get_available_merchants(faction_id: String) -> int:
	var state: GameState = _state()
	if state == null:
		return 0
	var total: int = get_merchants_total(faction_id)
	var reserved: int = 0
	for exp in get_active_expeditions(faction_id):
		reserved += int(exp.get("merchants", 0))
	return maxi(0, total - reserved)


func get_market_hub(faction_id: String) -> String:
	var state: GameState = _state()
	if state == null:
		return ""
	var faction: Dictionary = state.get_faction(faction_id)
	var capital: String = str(faction.get("capital", ""))
	if capital != "" and str(state.get_region(capital).get("faction", "")) == faction_id:
		return capital
	var owned: Array = state.get_owned_region_ids(faction_id)
	return str(owned[0]) if not owned.is_empty() else ""


# ---------------------------------------------------------------------------
# Precios (M-05 / M-06)
# ---------------------------------------------------------------------------

func _factor(table: Variant, key: String) -> float:
	if typeof(table) != TYPE_DICTIONARY:
		return 1.0
	var value: Variant = (table as Dictionary).get(key, 1.0)
	return float(value) if typeof(value) in [TYPE_INT, TYPE_FLOAT] else 1.0


func _round2(value: float) -> float:
	return roundf(value * 100.0) / 100.0


func _price(good_id: String, region_id: String, origin_zone: String) -> float:
	var state: GameState = _state()
	if state == null:
		return 0.0
	var good: Dictionary = get_good(good_id)
	var region: Dictionary = state.get_region(region_id)
	if good.is_empty() or region.is_empty():
		return 0.0
	var zone_id: String = str(region.get("culture", ""))
	var koeppen: String = str(region.get("koeppen", ""))
	var base: float = float(good.get("base_price", 1))
	var zone_obj: Variant = _zones.get(zone_id, {})
	var zone_factor: float = 1.0
	if typeof(zone_obj) == TYPE_DICTIONARY:
		zone_factor = _factor((zone_obj as Dictionary).get("goods_factors", {}), good_id)
	var climate_table: Dictionary = _economy.get("price_climate_factors", {})
	var climate_factor: float = _factor(climate_table.get(koeppen, {}), good_id)
	var multiplier: float = 1.0
	if origin_zone != "" and origin_zone != zone_id:
		multiplier = 1.0 + _surcharge
	return _round2(base * zone_factor * climate_factor * multiplier)


## Precio regional del bien en una región (mercado local): si la zona del
## mercado no es zona de origen del bien se aplica el recargo interzonal.
func get_market_price(good_id: String, region_id: String) -> float:
	_ensure_loaded()
	var state: GameState = _state()
	if state == null:
		return 0.0
	var good: Dictionary = get_good(good_id)
	if good.is_empty():
		return 0.0
	var region: Dictionary = state.get_region(region_id)
	if region.is_empty():
		return 0.0
	var zone_id: String = str(region.get("culture", ""))
	var origin_zone: String = ""
	if not (good.get("origin_zones", []) as Array).has(zone_id):
		var origins: Array = good.get("origin_zones", [])
		origin_zone = str(origins[0]) if not origins.is_empty() else "otra"
	return _price(good_id, region_id, origin_zone)


## Precio de comercio entre dos regiones: el destino aplica el recargo si su
## zona cultural difiere de la del origen.
func get_trade_price(good_id: String, origin_region_id: String, destination_region_id: String) -> float:
	_ensure_loaded()
	var state: GameState = _state()
	if state == null:
		return 0.0
	var origin: Dictionary = state.get_region(origin_region_id)
	if origin.is_empty():
		return 0.0
	return _price(good_id, destination_region_id, str(origin.get("culture", "")))


# ---------------------------------------------------------------------------
# R7 §4 — Asignación de población por actividad económica
# ---------------------------------------------------------------------------
## Estado persistente (save v6): `state.economy.population_assignments` =
##   {region_id: {agriculture: int, crafts: int, commerce: int}} con suma 100.
##
## Defaults por región (`population.default_policy = "historical_craft_100"` en
## economy.json): el 100 % de la población en el oficio histórico de la región
## (`region.craft`, derivado del terreno por `default_craft_by_terrain`). Así la
## producción por defecto es EXACTAMENTE la de R2–R6 (sin romper sus valores
## exactos). Un default mixto (p. ej. 50/30/20) fue evaluado y descartado:
## cambiaría los rendimientos base de todas las regiones y los tests R2–R5.
##
## Los getters (`get_population_assignment`, `get_region_production`, ...) NO
## escriben estado: un save v5/R1 sin el mapa conserva su hash canónico. Solo
## mutan `apply_population_assignment` (jugador), `set_population_assignment`
## (núcleo/QA), `assign_craft` (oficio = 100 % de esa actividad) y
## `materialize_population_assignments` (QA/export explícito). Al cargar,
## `normalize_population_assignments_on_load()` (llamada desde SaveManager)
## normaliza las entradas existentes; las ausentes usan su default implícito.

const POPULATION_ACTIVITIES_FALLBACK := ["agriculture", "crafts", "commerce"]


func get_population_activity_ids() -> Array:
	_ensure_loaded()
	var out: Array = []
	var cfg: Variant = _economy.get("population", {})
	if typeof(cfg) == TYPE_DICTIONARY:
		var acts: Variant = (cfg as Dictionary).get("activities", [])
		if typeof(acts) == TYPE_ARRAY:
			for a in (acts as Array):
				var aid: String = str(a)
				if aid != "" and not out.has(aid):
					out.append(aid)
	if out.is_empty():
		out = get_craft_ids()
	if out.is_empty():
		out = POPULATION_ACTIVITIES_FALLBACK.duplicate()
	return out


func _population_config() -> Dictionary:
	_ensure_loaded()
	var cfg: Variant = _economy.get("population", {})
	return cfg if typeof(cfg) == TYPE_DICTIONARY else {}


func _base_craft_for_region(region: Dictionary) -> String:
	var craft_id: String = str(region.get("craft", ""))
	if craft_id == "":
		craft_id = str((_economy.get("default_craft_by_terrain", {}) as Dictionary).get(str(region.get("terrain", "")), "agriculture"))
	return craft_id


func _zero_assignment() -> Dictionary:
	var out: Dictionary = {}
	for aid_value in get_population_activity_ids():
		out[str(aid_value)] = 0
	return out


func _pure_assignment(craft_id: String) -> Dictionary:
	var out: Dictionary = {}
	for aid_value in get_population_activity_ids():
		out[str(aid_value)] = 100 if str(aid_value) == craft_id else 0
	return out


## Reparto por defecto de una región: preset `population.defaults_by_craft`
## para su oficio histórico (hoy 100 % en ese oficio), normalizado. No escribe
## estado ni depende del mapa guardado.
func _defaults_for_region(region: Dictionary) -> Dictionary:
	var activities: Array = get_population_activity_ids()
	var base: String = _base_craft_for_region(region)
	var fallback: Dictionary = {}
	for aid_value in activities:
		fallback[str(aid_value)] = 0
	if fallback.has(base):
		fallback[base] = 100
	elif not fallback.is_empty():
		fallback[str(activities[0])] = 100
	var cfg: Dictionary = _population_config()
	var by_craft: Variant = cfg.get("defaults_by_craft", {})
	if typeof(by_craft) == TYPE_DICTIONARY:
		var preset: Variant = (by_craft as Dictionary).get(base, null)
		if typeof(preset) == TYPE_DICTIONARY:
			return _normalize_against(preset, activities, fallback)
	return fallback


## Normaliza a enteros 0..100 que suman 100 (método del mayor resto):
##  - valores ausentes = 0; se recortan a [0, 100]; NaN/inf = 0;
##  - si la suma es 0 se usa `fallback` (defaults de la región) o, sin él,
##    reparto equitativo determinista;
##  - empates de resto se resuelven por el orden de `activities`.
func _normalize_against(value: Variant, activities: Array, fallback: Dictionary) -> Dictionary:
	var values: Array = []
	var total: float = 0.0
	for aid_value in activities:
		var aid: String = str(aid_value)
		var raw: Variant = null
		if typeof(value) == TYPE_DICTIONARY:
			raw = (value as Dictionary).get(aid, null)
		var v: float = 0.0
		if typeof(raw) in [TYPE_INT, TYPE_FLOAT]:
			v = float(raw)
			if is_nan(v) or is_inf(v):
				v = 0.0
		v = clampf(v, 0.0, 100.0)
		values.append(v)
		total += v
	if total <= 0.000001:
		var fb_total: float = 0.0
		for aid_value in activities:
			var fv: Variant = fallback.get(str(aid_value), null)
			if typeof(fv) in [TYPE_INT, TYPE_FLOAT]:
				var ff: float = float(fv)
				if not is_nan(ff) and not is_inf(ff):
					fb_total += clampf(ff, 0.0, 100.0)
		if fb_total > 0.000001:
			return _normalize_against(fallback, activities, {})
		var equal_out: Dictionary = {}
		var n: int = activities.size()
		if n <= 0:
			return equal_out
		var base_q: int = 100 / n
		var extra: int = 100 - base_q * n
		for i in range(n):
			equal_out[str(activities[i])] = base_q + (1 if i < extra else 0)
		return equal_out
	var scaled: Array = []
	var floors_sum: int = 0
	for i in range(activities.size()):
		var exact: float = float(values[i]) * 100.0 / total
		var fl: int = int(floor(exact))
		scaled.append({"id": str(activities[i]), "floor": fl, "frac": exact - float(fl)})
		floors_sum += fl
	var remaining: int = 100 - floors_sum
	var order: Array = []
	for i in range(scaled.size()):
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		var fa: float = float((scaled[a] as Dictionary)["frac"])
		var fb: float = float((scaled[b] as Dictionary)["frac"])
		if absf(fa - fb) > 0.0000001:
			return fa > fb
		return a < b
	)
	var out: Dictionary = {}
	for i in range(scaled.size()):
		out[str((scaled[i] as Dictionary)["id"])] = int((scaled[i] as Dictionary)["floor"])
	for i in range(remaining):
		var idx: int = int(order[i % order.size()])
		var oid: String = str((scaled[idx] as Dictionary)["id"])
		out[oid] = int(out[oid]) + 1
	return out


## Normaliza un reparto arbitrario para una región (o equitativo si no se da
## región). Público para UI/tests; no muta estado.
func normalize_population_assignment(assignment: Dictionary, region_id: String = "") -> Dictionary:
	_ensure_loaded()
	var activities: Array = get_population_activity_ids()
	var fallback: Dictionary = {}
	if region_id != "":
		fallback = get_population_defaults(region_id)
	return _normalize_against(assignment, activities, fallback)


func get_population_defaults(region_id: String) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	if state == null:
		return _zero_assignment()
	var region: Dictionary = state.get_region(region_id)
	if region.is_empty():
		return _zero_assignment()
	return _defaults_for_region(region)


## Reparto efectivo de una región: mapa guardado normalizado si existe y es
## válido; si no, defaults de la región. NUNCA escribe estado.
func get_population_assignment(region_id: String) -> Dictionary:
	_ensure_loaded()
	return _effective_assignment_for_region(region_id)


func _effective_assignment_for_region(region_id: String, region: Dictionary = {}) -> Dictionary:
	var r: Dictionary = region
	var state: GameState = _state()
	if r.is_empty():
		if state == null:
			return {}
		r = state.get_region(region_id)
	if r.is_empty():
		return {}
	var defaults: Dictionary = _defaults_for_region(r)
	if state == null:
		return defaults
	var raw_map: Variant = state.economy.get("population_assignments", null)
	if typeof(raw_map) != TYPE_DICTIONARY:
		return defaults
	var raw: Variant = (raw_map as Dictionary).get(region_id, null)
	if typeof(raw) != TYPE_DICTIONARY:
		return defaults
	var activities: Array = get_population_activity_ids()
	var total: float = 0.0
	for aid_value in activities:
		var v: Variant = (raw as Dictionary).get(str(aid_value), 0)
		if typeof(v) in [TYPE_INT, TYPE_FLOAT]:
			var fv: float = float(v)
			if not is_nan(fv) and not is_inf(fv):
				total += clampf(fv, 0.0, 100.0)
	if total <= 0.000001:
		return defaults
	return _normalize_against(raw, activities, defaults)


## Reparto efectivo de TODAS las regiones del estado (solo lectura).
func get_all_population_assignments() -> Dictionary:
	var out: Dictionary = {}
	var state: GameState = _state()
	if state == null:
		return out
	var rids: Array = state.regions.keys()
	rids.sort()
	for rid_value in rids:
		out[str(rid_value)] = get_population_assignment(str(rid_value))
	return out


func _store_population_assignment(region_id: String, norm: Dictionary) -> void:
	var state: GameState = _state()
	if state == null:
		return
	var map_value: Variant = state.economy.get("population_assignments", null)
	if typeof(map_value) != TYPE_DICTIONARY:
		map_value = {}
		state.economy["population_assignments"] = map_value
	(map_value as Dictionary)[region_id] = norm.duplicate(true)


## Núcleo/QA: fija el reparto de una región existente (campaña). Normaliza y
## persiste en `state.economy.population_assignments`. Sin coste de PG: el
## coste/gating del Consejo solo aplica a `assign_craft` (oficio).
func set_population_assignment(region_id: String, assignment: Dictionary) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	if state == null or not state.has_game:
		return {"ok": false, "reason": "no_game"}
	if not state.is_campaign:
		return {"ok": false, "reason": "campaign_only"}
	var region: Dictionary = state.get_region(region_id)
	if region.is_empty():
		return {"ok": false, "reason": "invalid_region"}
	var norm: Dictionary = _normalize_against(assignment, get_population_activity_ids(), _defaults_for_region(region))
	_store_population_assignment(region_id, norm)
	return {"ok": true, "reason": "ok", "region_id": region_id, "assignment": norm.duplicate(true)}


## Jugador (UI): aplica el reparto solo a regiones propias de la facción
## jugadora en campaña. Devuelve el reparto normalizado aplicado.
func apply_population_assignment(faction_id: String, region_id: String, assignment: Dictionary) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	var denied: String = _player_only(faction_id)
	if denied != "":
		return {"ok": false, "reason": denied}
	var region: Dictionary = state.get_region(region_id)
	if region.is_empty():
		return {"ok": false, "reason": "invalid_region"}
	if str(region.get("faction", "")) != faction_id:
		return {"ok": false, "reason": "foreign_region"}
	var norm: Dictionary = _normalize_against(assignment, get_population_activity_ids(), _defaults_for_region(region))
	_store_population_assignment(region_id, norm)
	return {
		"ok": true, "reason": "ok", "region_id": region_id,
		"assignment": norm.duplicate(true),
		"production": get_region_production(region_id),
	}


## Normalización en carga (llamada desde SaveManager.load_game). Solo toca
## entradas ya presentes en `population_assignments`: normaliza inválidas y
## descarta regiones inexistentes. Si el save no trae el mapa (v5 o anterior,
## R1) NO crea la clave: los defaults son implícitos y el hash canónico del
## roundtrip se conserva.
func normalize_population_assignments_on_load() -> void:
	_ensure_loaded()
	var state: GameState = _state()
	if state == null:
		return
	var raw_map: Variant = state.economy.get("population_assignments", null)
	if typeof(raw_map) != TYPE_DICTIONARY:
		return
	var map: Dictionary = raw_map
	var normalized: Dictionary = {}
	var rids: Array = map.keys()
	rids.sort()
	for rid_value in rids:
		var rid: String = str(rid_value)
		var region: Dictionary = state.get_region(rid)
		if region.is_empty():
			continue
		var raw: Variant = map[rid_value]
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		normalized[rid] = _normalize_against(raw, get_population_activity_ids(), _defaults_for_region(region))
	state.economy["population_assignments"] = normalized


## QA/export: materializa en el estado el reparto efectivo (defaults incluidos)
## de todas las regiones. No se llama en carga para no alterar saves v5/R1.
func materialize_population_assignments() -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	if state == null or not state.has_game:
		return {}
	var map_value: Variant = state.economy.get("population_assignments", null)
	if typeof(map_value) != TYPE_DICTIONARY:
		map_value = {}
		state.economy["population_assignments"] = map_value
	var out: Dictionary = map_value
	var rids: Array = state.regions.keys()
	rids.sort()
	for rid_value in rids:
		var rid: String = str(rid_value)
		out[rid] = get_population_assignment(rid).duplicate(true)
	return out


## Vista previa para la UI: producción actual (estado) vs. producción con el
## reparto propuesto (sin aplicarlo). `assignment` vacío = reparto actual.
func preview_population_assignment(region_id: String, assignment: Dictionary = {}) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	if state == null:
		return {"ok": false, "reason": "no_game"}
	var region: Dictionary = state.get_region(region_id)
	if region.is_empty():
		return {"ok": false, "reason": "invalid_region"}
	var activities: Array = get_population_activity_ids()
	var current: Dictionary = get_population_assignment(region_id)
	var proposed: Dictionary = current.duplicate(true)
	if not assignment.is_empty():
		proposed = _normalize_against(assignment, activities, _defaults_for_region(region))
	var before: Dictionary = _region_production_with(region_id, current)
	var after: Dictionary = _region_production_with(region_id, proposed)
	var before_goods: Dictionary = before.get("goods", {})
	var after_goods: Dictionary = after.get("goods", {})
	var delta_goods: Dictionary = {}
	var gids: Array = get_good_ids()
	for gid_value in after_goods.keys():
		if not gids.has(str(gid_value)):
			gids.append(str(gid_value))
	for gid_value in gids:
		var gid: String = str(gid_value)
		var d: int = int(after_goods.get(gid, 0)) - int(before_goods.get(gid, 0))
		if d != 0:
			delta_goods[gid] = d
	return {
		"ok": true,
		"reason": "ok",
		"region_id": region_id,
		"assignment": proposed.duplicate(true),
		"current_assignment": current.duplicate(true),
		"defaults": _defaults_for_region(region).duplicate(true),
		"before": {"goods": before_goods.duplicate(true), "gold": int(before.get("gold", 0))},
		"after": {"goods": after_goods.duplicate(true), "gold": int(after.get("gold", 0))},
		"delta": {"goods": delta_goods, "gold": int(after.get("gold", 0)) - int(before.get("gold", 0))},
	}


# ---------------------------------------------------------------------------
# Producción (oficios × terreno × cultura × Köppen × mejoras)
# ---------------------------------------------------------------------------

## R4: bonus de producción del gobernador (+10 % por defecto) antes de redondear.
func _production_bonus_mult(region_id: String) -> float:
	var prod_bonus_mult: float = 1.0
	var dip_node: Node = get_node_or_null("/root/Diplomacy")
	if dip_node != null and dip_node.has_method("get_governor_bonus"):
		prod_bonus_mult += float(dip_node.call("get_governor_bonus", region_id))
	return prod_bonus_mult


## Producción cruda (float, sin redondear) de UN oficio en una región:
## base × terreno × cultura × Köppen × mejoras × bonus de gobernador.
func _craft_raw_production(craft_id: String, region: Dictionary, prod_bonus_mult: float) -> Dictionary:
	var craft: Variant = (_economy.get("crafts", {}) as Dictionary).get(craft_id, {})
	if typeof(craft) != TYPE_DICTIONARY:
		return {"goods": {}, "gold": 0.0, "craft": craft_id}
	var craft_data: Dictionary = craft
	var terrain: String = str(region.get("terrain", ""))
	var culture: String = str(region.get("culture", ""))
	var koeppen: String = str(region.get("koeppen", ""))
	var buildings: Array = region.get("buildings", []) if typeof(region.get("buildings", [])) == TYPE_ARRAY else []
	var goods_raw: Dictionary = {}
	var outputs: Array = craft_data.get("outputs", []) if typeof(craft_data.get("outputs", [])) == TYPE_ARRAY else []
	for item in outputs:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var o: Dictionary = item
		var gid: String = str(o.get("good", ""))
		var base: float = float(o.get("base", 0.0))
		var value: float = base * _factor(o.get("terrain", {}), terrain) * _factor(o.get("culture", {}), culture) * _factor(o.get("koeppen", {}), koeppen)
		value *= _production_bonus(craft_id, gid, buildings)
		value *= prod_bonus_mult
		if value > 0.0:
			goods_raw[gid] = float(goods_raw.get(gid, 0.0)) + value
	var gold_raw: float = 0.0
	var gold_value: Variant = craft_data.get("gold", null)
	if typeof(gold_value) == TYPE_DICTIONARY:
		var g: Dictionary = gold_value
		gold_raw = float(g.get("base", 0.0)) * _factor(g.get("terrain", {}), terrain) * _factor(g.get("culture", {}), culture) * _factor(g.get("koeppen", {}), koeppen)
		gold_raw *= _production_bonus(craft_id, "_gold", buildings)
		gold_raw *= prod_bonus_mult
	return {"goods": goods_raw, "gold": gold_raw, "craft": craft_id}


func _round_raw_production(raw: Dictionary, craft_id: String) -> Dictionary:
	var goods_out: Dictionary = {}
	var raw_goods: Dictionary = raw.get("goods", {})
	for gid in raw_goods.keys():
		var qty: int = int(roundf(float(raw_goods[gid])))
		if qty > 0:
			goods_out[gid] = qty
	return {"goods": goods_out, "gold": maxi(0, int(roundf(float(raw.get("gold", 0.0))))), "craft": craft_id}


## R7 §4: producción de la región con un reparto concreto (porcentajes 0..100,
## normalizados por el llamador). Fórmula:
##   producción(región) = Σ_actividad (peso_actividad / 100) × producción_cruda(actividad)
## redondeando UNA sola vez al final por bien y por oro. Con el reparto por
## defecto (100 % en el oficio histórico de la región) los pesos de los otros
## oficios son 0 y el resultado redondeado es idéntico al de R2–R6.
func _region_production_with(region_id: String, assignment: Dictionary) -> Dictionary:
	var state: GameState = _state()
	if state == null:
		return {"goods": {}, "gold": 0, "craft": ""}
	var region: Dictionary = state.get_region(region_id)
	if region.is_empty():
		return {"goods": {}, "gold": 0, "craft": ""}
	var prod_bonus_mult: float = _production_bonus_mult(region_id)
	var base_craft_id: String = _base_craft_for_region(region)
	var activities: Array = get_population_activity_ids()
	if not activities.has(base_craft_id):
		activities.append(base_craft_id)
	# Optimización: si el reparto es puro (un solo oficio con peso), calcular
	# solo ese oficio. Mantiene el coste y los valores exactos del modelo previo.
	var active: Array = []
	for cid_value in activities:
		var cid: String = str(cid_value)
		if float(assignment.get(cid, 0)) > 0.0:
			active.append(cid)
	if active.size() <= 1:
		var solo: String = str(active[0]) if active.size() == 1 else base_craft_id
		# `craft` del resultado = oficio histórico/principal de la región
		# (region.craft), no la actividad elegida: conserva el contrato R2–R6.
		return _round_raw_production(_craft_raw_production(solo, region, prod_bonus_mult), base_craft_id)
	var goods_acc: Dictionary = {}
	var gold_acc: float = 0.0
	for cid_value in active:
		var cid: String = str(cid_value)
		var share: float = float(assignment.get(cid, 0)) / 100.0
		var raw: Dictionary = _craft_raw_production(cid, region, prod_bonus_mult)
		var raw_goods: Dictionary = raw.get("goods", {})
		for gid in raw_goods.keys():
			goods_acc[str(gid)] = float(goods_acc.get(str(gid), 0.0)) + share * float(raw_goods[gid])
		gold_acc += share * float(raw.get("gold", 0.0))
	var goods_out: Dictionary = {}
	for gid in goods_acc.keys():
		var qty: int = int(roundf(float(goods_acc[gid])))
		if qty > 0:
			goods_out[gid] = qty
	return {"goods": goods_out, "gold": maxi(0, int(roundf(gold_acc))), "craft": base_craft_id}


func get_region_production(region_id: String) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	if state == null:
		return {"goods": {}, "gold": 0, "craft": ""}
	var region: Dictionary = state.get_region(region_id)
	if region.is_empty():
		return {"goods": {}, "gold": 0, "craft": ""}
	var assignment: Dictionary = _effective_assignment_for_region(region_id, region)
	return _region_production_with(region_id, assignment)


func _production_bonus(craft_id: String, good_id: String, buildings: Array) -> float:
	_ensure_loaded()
	var multiplier: float = 1.0
	var improvements: Dictionary = _economy.get("improvements", {})
	for bid in buildings:
		var imp: Variant = improvements.get(str(bid), {})
		if typeof(imp) != TYPE_DICTIONARY:
			continue
		var effect: Variant = (imp as Dictionary).get("effect", {})
		if typeof(effect) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = effect
		if str(e.get("type", "")) != "production_bonus":
			continue
		if str(e.get("craft", "")) != craft_id:
			continue
		var target: String = str(e.get("good", ""))
		if target != "*" and target != good_id:
			continue
		multiplier *= 1.0 + float(e.get("bonus", 0.0))
	return multiplier


func _produce_faction(faction_id: String) -> Dictionary:
	var state: GameState = _state()
	if state == null:
		return {"goods": {}, "gold": 0}
	var totals: Dictionary = {}
	var total_gold: int = 0
	for rid in state.get_owned_region_ids(faction_id):
		var prod: Dictionary = get_region_production(str(rid))
		var goods: Dictionary = prod.get("goods", {})
		for gid in goods.keys():
			var qty: int = int(goods[gid])
			totals[gid] = int(totals.get(gid, 0)) + qty
			_set_stock(faction_id, str(gid), get_stock(faction_id, str(gid)) + qty)
		total_gold += int(prod.get("gold", 0))
	if total_gold > 0:
		_set_faction_treasury(faction_id, _faction_treasury(faction_id) + total_gold)
	return {"goods": totals, "gold": total_gold}


# ---------------------------------------------------------------------------
# Mercado
# ---------------------------------------------------------------------------

func is_market_open(faction_id: String) -> bool:
	var state: GameState = _state()
	var engine: TurnEngine = _engine()
	if state == null or engine == null:
		return false
	if faction_id != state.player_faction:
		return false
	return engine.is_order_used(str((_economy.get("market", {}) as Dictionary).get("order_id", "economy_market")))


func open_market(faction_id: String) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	var engine: TurnEngine = _engine()
	var denied: String = _player_only(faction_id)
	if denied != "":
		return {"ok": false, "reason": denied}
	if engine == null:
		return {"ok": false, "reason": "no_game"}
	var market: Dictionary = _economy.get("market", {})
	var order_id: String = str(market.get("order_id", "economy_market"))
	var cost: int = int(market.get("pg_cost", 1))
	if get_available_merchants(faction_id) <= 0:
		return {"ok": false, "reason": "no_merchants"}
	if engine.is_order_used(order_id):
		return {"ok": false, "reason": "order_used"}
	if engine.get_pg_remaining() < cost:
		return {"ok": false, "reason": "insufficient_pg"}
	if not engine.issue_order(order_id, cost, text("council.economy.actions.market.label")):
		return {"ok": false, "reason": "order_used"}
	return {"ok": true, "reason": "ok", "order_id": order_id, "pg_cost": cost, "hub": get_market_hub(faction_id)}


func _trade_volume(faction_id: String) -> int:
	var market: Dictionary = _economy.get("market", {})
	return get_available_merchants(faction_id) * int(market.get("volume_per_merchant", 5))


func get_market_volume(faction_id: String) -> int:
	return _trade_volume(faction_id)


func buy_good(faction_id: String, region_id: String, good_id: String, qty: int) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	var denied: String = _player_only(faction_id)
	if denied != "":
		return {"ok": false, "reason": denied}
	if qty <= 0:
		return {"ok": false, "reason": "invalid_quantity"}
	if get_good(good_id).is_empty():
		return {"ok": false, "reason": "invalid_good"}
	var region: Dictionary = state.get_region(region_id)
	if region.is_empty():
		return {"ok": false, "reason": "invalid_region"}
	if str(region.get("faction", "")) != faction_id:
		return {"ok": false, "reason": "foreign_region"}
	if not is_market_open(faction_id):
		return {"ok": false, "reason": "market_closed"}
	if get_available_merchants(faction_id) <= 0:
		return {"ok": false, "reason": "no_merchants"}
	if qty > _trade_volume(faction_id):
		return {"ok": false, "reason": "volume_exceeded"}
	var price: float = get_market_price(good_id, region_id)
	var cost: int = int(ceilf(price * float(qty)))
	var treasury: int = _faction_treasury(faction_id)
	if treasury < cost:
		return {"ok": false, "reason": "insufficient_gold", "price": price, "cost": cost, "treasury": treasury}
	_set_faction_treasury(faction_id, treasury - cost)
	_set_stock(faction_id, good_id, get_stock(faction_id, good_id) + qty)
	var ledger: Dictionary = state.economy.get("quarter_ledger", {})
	ledger["market_buy_gold"] = int(ledger.get("market_buy_gold", 0)) + cost
	return {"ok": true, "reason": "ok", "good_id": good_id, "qty": qty, "price": price, "cost": cost, "treasury": _faction_treasury(faction_id)}


func sell_good(faction_id: String, region_id: String, good_id: String, qty: int) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	var denied: String = _player_only(faction_id)
	if denied != "":
		return {"ok": false, "reason": denied}
	if qty <= 0:
		return {"ok": false, "reason": "invalid_quantity"}
	if get_good(good_id).is_empty():
		return {"ok": false, "reason": "invalid_good"}
	var region: Dictionary = state.get_region(region_id)
	if region.is_empty():
		return {"ok": false, "reason": "invalid_region"}
	if str(region.get("faction", "")) != faction_id:
		return {"ok": false, "reason": "foreign_region"}
	if not is_market_open(faction_id):
		return {"ok": false, "reason": "market_closed"}
	if get_available_merchants(faction_id) <= 0:
		return {"ok": false, "reason": "no_merchants"}
	if qty > _trade_volume(faction_id):
		return {"ok": false, "reason": "volume_exceeded"}
	if get_stock(faction_id, good_id) < qty:
		return {"ok": false, "reason": "insufficient_stock"}
	var price: float = get_market_price(good_id, region_id)
	var income: int = int(floorf(price * float(qty)))
	_set_stock(faction_id, good_id, get_stock(faction_id, good_id) - qty)
	_set_faction_treasury(faction_id, _faction_treasury(faction_id) + income)
	var ledger: Dictionary = state.economy.get("quarter_ledger", {})
	ledger["market_sell_gold"] = int(ledger.get("market_sell_gold", 0)) + income
	return {"ok": true, "reason": "ok", "good_id": good_id, "qty": qty, "price": price, "income": income, "treasury": _faction_treasury(faction_id)}


# ---------------------------------------------------------------------------
# Oficios
# ---------------------------------------------------------------------------

func assign_craft(faction_id: String, region_id: String, craft_id: String) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	var engine: TurnEngine = _engine()
	var denied: String = _player_only(faction_id)
	if denied != "":
		return {"ok": false, "reason": denied}
	var region: Dictionary = state.get_region(region_id)
	if region.is_empty():
		return {"ok": false, "reason": "invalid_region"}
	if str(region.get("faction", "")) != faction_id:
		return {"ok": false, "reason": "foreign_region"}
	if not get_craft_ids().has(craft_id):
		return {"ok": false, "reason": "invalid_craft"}
	if str(region.get("craft", "")) == craft_id:
		return {"ok": false, "reason": "same_craft"}
	var jobs: Dictionary = _economy.get("jobs", {})
	var cost: int = int(jobs.get("pg_cost", 1))
	var prefix: String = str(jobs.get("order_prefix", "economy_jobs:"))
	var order_id: String = prefix + region_id
	if engine.is_order_used(order_id):
		return {"ok": false, "reason": "order_used"}
	if engine.get_pg_remaining() < cost:
		return {"ok": false, "reason": "insufficient_pg"}
	var label: String = "%s · %s" % [text("council.economy.actions.crafts.label"), str(region.get("name", region_id))]
	if not engine.issue_order(order_id, cost, label):
		return {"ok": false, "reason": "order_used"}
	region["craft"] = craft_id
	# R7 §4: asignar oficio desde el Consejo equivale a dedicar el 100 % de la
	# población de la región a esa actividad (sustituye el reparto anterior).
	_store_population_assignment(region_id, _pure_assignment(craft_id))
	return {"ok": true, "reason": "ok", "region_id": region_id, "craft": craft_id, "pg_cost": cost}


# ---------------------------------------------------------------------------
# Expediciones
# ---------------------------------------------------------------------------

func _expedition_risk(origin_region_id: String, destination_region_id: String) -> float:
	var state: GameState = _state()
	var exp: Dictionary = _economy.get("expedition", {})
	var risk_cfg: Dictionary = exp.get("risk", {})
	var origin: Dictionary = state.get_region(origin_region_id)
	var dest: Dictionary = state.get_region(destination_region_id)
	var risk: float = float(risk_cfg.get("base", 0.10))
	if str(origin.get("culture", "")) != str(dest.get("culture", "")):
		risk += float(risk_cfg.get("different_zone", 0.06))
	risk += float((risk_cfg.get("terrain", {}) as Dictionary).get(str(dest.get("terrain", "")), 0.0))
	risk += float((risk_cfg.get("koeppen", {}) as Dictionary).get(str(dest.get("koeppen", "")), 0.0))
	var mult: float = 1.0
	if (origin.get("buildings", []) as Array).has("roads"):
		mult *= float(risk_cfg.get("roads_multiplier", 0.8))
	if (dest.get("buildings", []) as Array).has("roads"):
		mult *= float(risk_cfg.get("roads_multiplier", 0.8))
	risk *= mult
	return clampf(roundf(risk * 10000.0) / 10000.0, float(risk_cfg.get("min", 0.05)), float(risk_cfg.get("max", 0.50)))


## Función determinista de mejor comercio: elige el bien con mayor beneficio
## esperado para origen→destino con los mercaderes y capital dados.
func get_best_trade(origin_region_id: String, destination_region_id: String, merchants: int, capital: int) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	if state == null:
		return {"ok": false, "reason": "no_game"}
	var origin: Dictionary = state.get_region(origin_region_id)
	var dest: Dictionary = state.get_region(destination_region_id)
	if origin.is_empty() or dest.is_empty():
		return {"ok": false, "reason": "invalid_region"}
	if origin_region_id == destination_region_id:
		return {"ok": false, "reason": "same_region"}
	if merchants <= 0 or capital <= 0:
		return {"ok": false, "reason": "invalid_argument"}
	var exp: Dictionary = _economy.get("expedition", {})
	var volume_per_merchant: int = int(exp.get("volume_per_merchant", EXPEDITION_VOLUME_PER_MERCHANT))
	var loss_ratio: float = float(exp.get("loss_ratio", 0.5))
	var risk: float = _expedition_risk(origin_region_id, destination_region_id)
	var best: Dictionary = {}
	for gid in _good_order:
		var origin_price: float = _price(gid, origin_region_id, "")
		var dest_price: float = get_trade_price(gid, origin_region_id, destination_region_id)
		if origin_price <= 0.0:
			continue
		var by_capital: int = int(floor(float(capital) / origin_price))
		var units: int = mini(merchants * volume_per_merchant, by_capital)
		if units < 1:
			continue
		var cost: int = int(roundf(origin_price * float(units)))
		var revenue: int = int(roundf(dest_price * float(units)))
		var gross: int = revenue - cost
		var expected: int = int(roundf(float(gross) * (1.0 - risk) - float(cost) * risk * loss_ratio))
		if best.is_empty() or expected > int(best.get("expected_profit", -999999)):
			best = {
				"ok": true,
				"reason": "ok",
				"origin_region_id": origin_region_id,
				"destination_region_id": destination_region_id,
				"good_id": gid,
				"origin_price": origin_price,
				"destination_price": dest_price,
				"margin": _round2(dest_price - origin_price),
				"units": units,
				"volume_max": merchants * volume_per_merchant,
				"capital_used": cost,
				"revenue": revenue,
				"gross_profit": gross,
				"risk": risk,
				"expected_profit": expected,
				"return_quarters": int(exp.get("return_quarters", 2)),
			}
	if best.is_empty():
		return {"ok": false, "reason": "insufficient_capital"}
	return best


func estimate_expedition(faction_id: String, origin_region_id: String, destination_region_id: String, merchants: int, capital: int) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	var denied: String = _player_only(faction_id)
	if denied != "":
		return {"ok": false, "reason": denied}
	var available: int = get_available_merchants(faction_id)
	if available <= 0:
		return {"ok": false, "reason": "no_merchants"}
	if merchants < 1 or merchants > available:
		return {"ok": false, "reason": "no_merchants" if merchants > available else "invalid_argument"}
	var origin: Dictionary = state.get_region(origin_region_id)
	if origin.is_empty():
		return {"ok": false, "reason": "invalid_region"}
	if str(origin.get("faction", "")) != faction_id:
		return {"ok": false, "reason": "foreign_region"}
	var estimate: Dictionary = get_best_trade(origin_region_id, destination_region_id, merchants, capital)
	if not bool(estimate.get("ok", false)):
		return estimate
	estimate["available_merchants"] = available
	estimate["merchants"] = merchants
	estimate["capital"] = capital
	return estimate


func _turn_index() -> int:
	var state: GameState = _state()
	var start_year: int = int(_economy.get("start_year", 1337))
	return (state.year - start_year) * 4 + (state.quarter - 1)


func _turn_to_label(turn_index: int) -> Dictionary:
	var start_year: int = int(_economy.get("start_year", 1337))
	var year: int = start_year + int(floor(float(turn_index) / 4.0))
	var quarter: int = (turn_index % 4) + 1
	var engine: TurnEngine = _engine()
	var season: String = engine.get_season_name(quarter) if engine != null else str(quarter)
	return {"year": year, "quarter": quarter, "label": "%s %d" % [season, year]}


func send_expedition(faction_id: String, origin_region_id: String, destination_region_id: String, merchants: int, capital: int) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	var engine: TurnEngine = _engine()
	var denied: String = _player_only(faction_id)
	if denied != "":
		return {"ok": false, "reason": denied}
	var origin: Dictionary = state.get_region(origin_region_id)
	if origin.is_empty():
		return {"ok": false, "reason": "invalid_region"}
	if str(origin.get("faction", "")) != faction_id:
		return {"ok": false, "reason": "foreign_region"}
	var dest: Dictionary = state.get_region(destination_region_id)
	if dest.is_empty():
		return {"ok": false, "reason": "invalid_region"}
	if origin_region_id == destination_region_id:
		return {"ok": false, "reason": "same_region"}
	var available: int = get_available_merchants(faction_id)
	if available <= 0 or merchants > available:
		return {"ok": false, "reason": "no_merchants"}
	if merchants < 1:
		return {"ok": false, "reason": "invalid_argument"}
	var exp_cfg: Dictionary = _economy.get("expedition", {})
	var order_id: String = str(exp_cfg.get("order_id", "economy_expedition"))
	var pg_cost: int = int(exp_cfg.get("pg_cost", 2))
	if engine.is_order_used(order_id):
		return {"ok": false, "reason": "order_used"}
	if engine.get_pg_remaining() < pg_cost:
		return {"ok": false, "reason": "insufficient_pg"}
	var estimate: Dictionary = get_best_trade(origin_region_id, destination_region_id, merchants, capital)
	if not bool(estimate.get("ok", false)):
		return estimate
	var cost: int = int(estimate.get("capital_used", 0))
	if _faction_treasury(faction_id) < cost:
		return {"ok": false, "reason": "insufficient_gold", "capital_used": cost}
	var label: String = "%s · %s" % [text("council.economy.actions.expedition.label"), str(dest.get("name", destination_region_id))]
	if not engine.issue_order(order_id, pg_cost, label):
		return {"ok": false, "reason": "order_used"}
	_set_faction_treasury(faction_id, _faction_treasury(faction_id) - cost)
	var ledger: Dictionary = state.economy.get("quarter_ledger", {})
	ledger["expedition_capital"] = int(ledger.get("expedition_capital", 0)) + cost
	var counter: int = int(state.economy.get("expedition_counter", 0)) + 1
	state.economy["expedition_counter"] = counter
	var sent_turn: int = _turn_index()
	var return_quarters: int = int(exp_cfg.get("return_quarters", 2))
	var return_turn: int = sent_turn + return_quarters
	var expedition: Dictionary = {
		"id": "exp_%d" % counter,
		"faction": faction_id,
		"origin_region_id": origin_region_id,
		"destination_region_id": destination_region_id,
		"good_id": str(estimate.get("good_id", "")),
		"units": int(estimate.get("units", 0)),
		"merchants": merchants,
		"capital": cost,
		"expected_profit": int(estimate.get("expected_profit", 0)),
		"risk": float(estimate.get("risk", 0.0)),
		"sent_turn": sent_turn,
		"return_turn": return_turn,
	}
	var expeditions: Array = state.economy.get("expeditions", [])
	expeditions.append(expedition.duplicate(true))
	state.economy["expeditions"] = expeditions
	var label_info: Dictionary = _turn_to_label(return_turn)
	return {
		"ok": true, "reason": "ok", "order_id": order_id, "pg_cost": pg_cost,
		"expedition": expedition.duplicate(true), "return_turn": return_turn,
		"return_year": int(label_info.get("year", 0)), "return_quarter": int(label_info.get("quarter", 1)),
		"return_label": str(label_info.get("label", "")),
		"capital_used": cost, "treasury": _faction_treasury(faction_id),
	}


func process_expeditions(turn_index: int) -> Array:
	_ensure_loaded()
	var state: GameState = _state()
	if state == null:
		return []
	var exp_cfg: Dictionary = _economy.get("expedition", {})
	var goods_chance: float = float(exp_cfg.get("goods_chance", 0.35))
	var loss_ratio: float = float(exp_cfg.get("loss_ratio", 0.5))
	var active_value: Variant = state.economy.get("expeditions", [])
	var active: Array = active_value if typeof(active_value) == TYPE_ARRAY else []
	var remaining: Array = []
	var results: Array = []
	for item in active:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var exp: Dictionary = item
		if int(exp.get("return_turn", 0)) > turn_index:
			remaining.append(exp)
			continue
		var faction_id: String = str(exp.get("faction", ""))
		var good_id: String = str(exp.get("good_id", ""))
		var capital: int = int(exp.get("capital", 0))
		var expected: int = int(exp.get("expected_profit", 0))
		var risk: float = float(exp.get("risk", 0.1))
		var units: int = int(exp.get("units", 0))
		var roll: float = _engine().rng_float() if _engine() != null else 0.5
		var outcome: String = "gold"
		var gold_returned: int = 0
		var goods_returned: Dictionary = {}
		if roll < risk:
			outcome = "failure"
			gold_returned = int(roundf(float(capital) * (1.0 - loss_ratio)))
		elif roll < risk + goods_chance:
			outcome = "goods"
			goods_returned[good_id] = units
			_set_stock(faction_id, good_id, get_stock(faction_id, good_id) + units)
		else:
			outcome = "gold"
			gold_returned = maxi(0, capital + expected)
		if gold_returned > 0:
			_set_faction_treasury(faction_id, _faction_treasury(faction_id) + gold_returned)
		var ledger: Dictionary = state.economy.get("quarter_ledger", {})
		ledger["expedition_income"] = int(ledger.get("expedition_income", 0)) + gold_returned
		results.append({
			"id": str(exp.get("id", "")),
			"faction": faction_id,
			"origin_region_id": str(exp.get("origin_region_id", "")),
			"destination_region_id": str(exp.get("destination_region_id", "")),
			"good_id": good_id,
			"outcome": outcome,
			"gold_returned": gold_returned,
			"goods_returned": goods_returned,
			"capital": capital,
			"units": units,
			"roll": roundf(roll * 10000.0) / 10000.0,
			"risk": risk,
		})
	state.economy["expeditions"] = remaining
	return results


# ---------------------------------------------------------------------------
# Construcción
# ---------------------------------------------------------------------------

func queue_build(faction_id: String, region_id: String, improvement_id: String) -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	var engine: TurnEngine = _engine()
	var denied: String = _player_only(faction_id)
	if denied != "":
		return {"ok": false, "reason": denied}
	var region: Dictionary = state.get_region(region_id)
	if region.is_empty():
		return {"ok": false, "reason": "invalid_region"}
	if str(region.get("faction", "")) != faction_id:
		return {"ok": false, "reason": "foreign_region"}
	var imp: Dictionary = get_improvement(improvement_id)
	if imp.is_empty():
		return {"ok": false, "reason": "invalid_improvement"}
	var buildings: Array = region.get("buildings", []) if typeof(region.get("buildings", [])) == TYPE_ARRAY else []
	if buildings.has(improvement_id):
		return {"ok": false, "reason": "already_built"}
	var queue: Array = region.get("build_queue", []) if typeof(region.get("build_queue", [])) == TYPE_ARRAY else []
	for qv in queue:
		if typeof(qv) == TYPE_DICTIONARY and str((qv as Dictionary).get("improvement", "")) == improvement_id:
			return {"ok": false, "reason": "in_queue"}
	var cost_gold: int = int(imp.get("cost_gold", 0))
	var cost_pg: int = int(imp.get("cost_pg", 0))
	var treasury: int = _faction_treasury(faction_id)
	if treasury < cost_gold:
		return {"ok": false, "reason": "insufficient_gold", "cost_gold": cost_gold, "treasury": treasury}
	var build_cfg: Dictionary = _economy.get("build", {})
	var prefix: String = str(build_cfg.get("order_prefix", "economy_build:"))
	var order_id: String = "%s%s:%s" % [prefix, region_id, improvement_id]
	if engine.is_order_used(order_id):
		return {"ok": false, "reason": "order_used"}
	if engine.get_pg_remaining() < cost_pg:
		return {"ok": false, "reason": "insufficient_pg"}
	var label: String = "%s · %s · %s" % [text("council.economy.actions.build.label"), str(region.get("name", region_id)), get_improvement_name(improvement_id)]
	if not engine.issue_order(order_id, cost_pg, label):
		return {"ok": false, "reason": "order_used"}
	_set_faction_treasury(faction_id, treasury - cost_gold)
	var ledger: Dictionary = state.economy.get("quarter_ledger", {})
	ledger["construction_gold"] = int(ledger.get("construction_gold", 0)) + cost_gold
	var entry: Dictionary = {
		"improvement": improvement_id,
		"remaining_quarters": int(imp.get("build_quarters", 1)),
		"cost_gold": cost_gold,
		"cost_pg": cost_pg,
		"started_year": state.year,
		"started_quarter": state.quarter,
	}
	queue.append(entry)
	region["build_queue"] = queue
	return {"ok": true, "reason": "ok", "region_id": region_id, "improvement": improvement_id, "entry": entry.duplicate(true), "cost_gold": cost_gold, "cost_pg": cost_pg, "treasury": _faction_treasury(faction_id)}


func process_build_queue() -> Array:
	_ensure_loaded()
	var state: GameState = _state()
	var completed: Array = []
	if state == null:
		return completed
	for rid_var in state.regions.keys():
		var rid: String = str(rid_var)
		var region: Dictionary = state.get_region(rid)
		if region.is_empty():
			continue
		var queue: Array = region.get("build_queue", []) if typeof(region.get("build_queue", [])) == TYPE_ARRAY else []
		if queue.is_empty():
			continue
		var remaining_queue: Array = []
		var buildings: Array = region.get("buildings", []) if typeof(region.get("buildings", [])) == TYPE_ARRAY else []
		for item in queue:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = item
			entry["remaining_quarters"] = int(entry.get("remaining_quarters", 0)) - 1
			if int(entry["remaining_quarters"]) <= 0:
				var imp_id: String = str(entry.get("improvement", ""))
				if imp_id != "" and not buildings.has(imp_id):
					buildings.append(imp_id)
				completed.append({"region_id": rid, "improvement": imp_id})
			else:
				remaining_queue.append(entry)
		region["buildings"] = buildings
		region["build_queue"] = remaining_queue
	return completed


# ---------------------------------------------------------------------------
# Boletín y eventos
# ---------------------------------------------------------------------------

func _roll_event() -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	var events: Array = _economy.get("events", []) if typeof(_economy.get("events", [])) == TYPE_ARRAY else []
	var roll: float = _engine().rng_float() if _engine() != null else 0.5
	var total: float = 0.0
	for item in events:
		if typeof(item) == TYPE_DICTIONARY:
			total += float((item as Dictionary).get("weight", 0.0))
	var threshold: float = roll * maxf(total, 0.0001)
	var acc: float = 0.0
	var chosen: Dictionary = {}
	for item in events:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		acc += float((item as Dictionary).get("weight", 0.0))
		if threshold <= acc:
			chosen = (item as Dictionary).duplicate(true)
			break
	if chosen.is_empty() and not events.is_empty() and typeof(events[0]) == TYPE_DICTIONARY:
		chosen = (events[0] as Dictionary).duplicate(true)
	var event_id: String = str(chosen.get("id", "calma"))
	var effect: Dictionary = chosen.get("effect", {}) if typeof(chosen.get("effect", {})) == TYPE_DICTIONARY else {}
	var etype: String = str(effect.get("type", "none"))
	var delta: int = int(effect.get("delta", 0))
	if etype == "stock":
		var good_id: String = str(effect.get("good", ""))
		_set_stock(state.player_faction, good_id, get_stock(state.player_faction, good_id) + delta)
		delta = int(effect.get("delta", 0))
	elif etype == "gold":
		_set_faction_treasury(state.player_faction, _faction_treasury(state.player_faction) + delta)
		var ledger: Dictionary = state.economy.get("quarter_ledger", {})
		ledger["event_gold"] = int(ledger.get("event_gold", 0)) + delta
	var event_info: Dictionary = {
		"id": event_id,
		"type": etype,
		"delta": delta,
		"good_id": str(effect.get("good", "")),
		"turn": _turn_index(),
	}
	var log_value: Variant = state.economy.get("event_log", [])
	if typeof(log_value) == TYPE_ARRAY:
		(log_value as Array).append({
			"year": state.year, "quarter": state.quarter, "event_id": event_id, "type": etype, "delta": delta, "good_id": str(effect.get("good", "")),
		})
		state.economy["event_log"] = log_value
	return event_info


func _apply_upkeep(faction_id: String) -> int:
	_ensure_loaded()
	var state: GameState = _state()
	var cfg: Dictionary = _economy.get("upkeep", {})
	var owned: Array = state.get_owned_region_ids(faction_id)
	var buildings_count: int = 0
	for rid in owned:
		var region: Dictionary = state.get_region(str(rid))
		buildings_count += (region.get("buildings", []) as Array).size() if typeof(region.get("buildings", [])) == TYPE_ARRAY else 0
	var merchants: int = get_merchants_total(faction_id)
	var gross: int = int(cfg.get("per_region_gold", 0)) * owned.size() + int(cfg.get("per_building_gold", 0)) * buildings_count + int(cfg.get("per_merchant_gold", 0)) * merchants
	var treasury: int = _faction_treasury(faction_id)
	var deducted: int = mini(gross, treasury)
	_set_faction_treasury(faction_id, treasury - deducted)
	return deducted


func resolve_ai_economy() -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	if state == null:
		return {}
	var ai_cfg: Dictionary = _economy.get("ai", {})
	if not bool(ai_cfg.get("enabled", true)):
		return {}
	var reserve: int = int(ai_cfg.get("sell_reserve", 8))
	var sell_fraction: float = float(ai_cfg.get("sell_fraction", 0.5))
	var sell_factor: float = float(ai_cfg.get("sell_price_factor", 0.85))
	var grain_reserve: int = int(ai_cfg.get("grain_reserve", 11))
	# R5: en modo sin jugador (`State.ai_only`) la facción del jugador recibe
	# exactamente el mismo trato que el resto de facciones IA.
	var include_player: bool = bool(state.get("ai_only"))
	var mil_node: Node = get_node_or_null("/root/Military")
	var report: Dictionary = {}
	var fids: Array = state.factions.keys()
	fids.sort()
	for fid_var in fids:
		var fid: String = str(fid_var)
		if fid == state.player_faction and not include_player:
			continue
		var owned: Array = state.get_owned_region_ids(fid)
		if owned.is_empty():
			continue
		var treasury_before: int = _faction_treasury(fid)
		var production: Dictionary = _produce_faction(fid)
		var upkeep: int = _apply_upkeep(fid)
		# R5 — política fiscal de la IA según tesoro (paridad GK2: impuestos y
		# limosna). Si el tesoro está bajo, sube impuestos (+tax_low_bonus sobre
		# el oro producido); si está alto, los baja (−tax_high_relief). No es
		# un privilegio: es una decisión de la IA documentada en economy.json.
		var treasury_now: int = _faction_treasury(fid)
		var tax_adjust: int = 0
		var tax_policy: String = "neutral"
		var production_gold: int = int(production.get("gold", 0))
		if treasury_now < int(ai_cfg.get("tax_low_threshold", 1500)):
			tax_adjust = int(round(float(production_gold) * float(ai_cfg.get("tax_low_bonus", 0.15))))
			tax_policy = "subir"
		elif treasury_now > int(ai_cfg.get("tax_high_threshold", 6000)):
			tax_adjust = -int(round(float(production_gold) * float(ai_cfg.get("tax_high_relief", 0.10))))
			tax_policy = "bajar"
		if tax_adjust != 0:
			_set_faction_treasury(fid, treasury_now + tax_adjust)
		var sold_gold: int = 0
		for gid in _good_order:
			var stock: int = get_stock(fid, gid)
			if stock > reserve:
				var surplus: int = stock - reserve
				var qty: int = int(floor(float(surplus) * sell_fraction))
				if qty > 0:
					var base_price: float = float(get_good(gid).get("base_price", 0))
					sold_gold += int(roundf(float(qty) * base_price * sell_factor))
					_set_stock(fid, gid, stock - qty)
		if sold_gold > 0:
			_set_faction_treasury(fid, _faction_treasury(fid) + sold_gold)
		var bought_grain: int = 0
		var grain_stock: int = get_stock(fid, "grano")
		if grain_stock < grain_reserve:
			var hub: String = get_market_hub(fid)
			var missing: int = grain_reserve - grain_stock
			if hub != "":
				var price: float = get_market_price("grano", hub)
				var cost: int = int(ceilf(price * float(missing)))
				var treasury_buy_grain: int = _faction_treasury(fid)
				if treasury_buy_grain >= cost:
					_set_faction_treasury(fid, treasury_buy_grain - cost)
					_set_stock(fid, "grano", grain_stock + missing)
					bought_grain = missing
		# R5 — mantenimiento de ejércitos IA: misma fórmula que el jugador
		# (10 oro/ejército + 2 oro/unidad por trimestre, military.json).
		var army_upkeep: int = 0
		if mil_node != null and mil_node.has_method("apply_army_upkeep"):
			army_upkeep = int(mil_node.call("apply_army_upkeep", fid))
		# R5 — obras públicas: la IA invierte parte del superávit en mejoras.
		var built: String = _ai_try_build(fid, ai_cfg)
		# R5 — limosna/corte: en Q4 la IA gasta una fracción del exceso sobre el
		# colchón de riqueza (evita tesoros irreversibles; documentado en
		# economy.json `ai.wealth_soft_cap` / `alms_fraction`).
		var alms: int = 0
		if state.quarter == 4:
			alms = _ai_apply_alms(fid, ai_cfg)
		report[fid] = {
			"production": production,
			"upkeep": upkeep,
			"tax_adjust": tax_adjust,
			"tax_policy": tax_policy,
			"sold_gold": sold_gold,
			"bought_grain": bought_grain,
			"army_upkeep": army_upkeep,
			"built": built,
			"alms": alms,
			"treasury_before": treasury_before,
			"treasury_after": _faction_treasury(fid),
		}
	return report


## R5: la IA encola una mejora si su tesoro supera `ai.build_threshold`.
## Elige la mejora más barata aún no construida ni en cola, en la región de
## mayor `base_wealth` (empates por id). Misma relación coste/efecto que el
## jugador (`economy.json.improvements`); la IA no usa PG. Devuelve el id de la
## mejora encolada o "".
func _ai_try_build(fid: String, ai_cfg: Dictionary) -> String:
	var state: GameState = _state()
	if state == null:
		return ""
	var threshold: int = int(ai_cfg.get("build_threshold", 5000))
	if _faction_treasury(fid) < threshold:
		return ""
	var owned: Array = state.get_owned_region_ids(fid)
	if owned.is_empty():
		return ""
	var improvements: Dictionary = _economy.get("improvements", {})
	var order: Array = _economy.get("improvement_order", [])
	for imp_var in order:
		var imp_id: String = str(imp_var)
		var imp_v: Variant = improvements.get(imp_id, {})
		if typeof(imp_v) != TYPE_DICTIONARY:
			continue
		var cost: int = int((imp_v as Dictionary).get("cost_gold", 0))
		if cost <= 0 or _faction_treasury(fid) < threshold + cost:
			continue
		# Región determinista: mayor riqueza base; empate por id alfabético.
		var best_rid: String = ""
		var best_wealth: int = -1
		for rid_var in owned:
			var rid: String = str(rid_var)
			var region: Dictionary = state.get_region(rid)
			var buildings: Array = region.get("buildings", []) if typeof(region.get("buildings", [])) == TYPE_ARRAY else []
			if buildings.has(imp_id):
				continue
			var queued: bool = false
			var queue: Array = region.get("build_queue", []) if typeof(region.get("build_queue", [])) == TYPE_ARRAY else []
			for qv in queue:
				if typeof(qv) == TYPE_DICTIONARY and str((qv as Dictionary).get("improvement", "")) == imp_id:
					queued = true
					break
			if queued:
				continue
			var wealth: int = int(region.get("base_wealth", 0))
			if wealth > best_wealth or (wealth == best_wealth and (best_rid == "" or rid < best_rid)):
				best_wealth = wealth
				best_rid = rid
		if best_rid == "":
			continue
		var region_ref: Dictionary = state.get_region(best_rid)
		var queue2: Array = region_ref.get("build_queue", []) if typeof(region_ref.get("build_queue", [])) == TYPE_ARRAY else []
		queue2.append({
			"improvement": imp_id,
			"remaining_quarters": int((imp_v as Dictionary).get("build_quarters", 1)),
			"cost_gold": cost,
			"cost_pg": 0,
			"started_year": state.year,
			"started_quarter": state.quarter,
		})
		region_ref["build_queue"] = queue2
		_set_faction_treasury(fid, _faction_treasury(fid) - cost)
		return imp_id
	return ""


## R5: limosna/corte anual de la IA. Gasta `alms_fraction` del tesoro que
## exceda `wealth_soft_cap` y lo registra en el reporte (`alms`). Mantiene la
## banda de riqueza acotada sin tocar las reglas del jugador.
func _ai_apply_alms(fid: String, ai_cfg: Dictionary) -> int:
	var soft_cap: int = int(ai_cfg.get("wealth_soft_cap", 12000))
	var fraction: float = float(ai_cfg.get("alms_fraction", 0.4))
	if fraction <= 0.0:
		return 0
	var treasury: int = _faction_treasury(fid)
	if treasury <= soft_cap:
		return 0
	var spend: int = int(floor(float(treasury - soft_cap) * fraction))
	if spend <= 0:
		return 0
	_set_faction_treasury(fid, treasury - spend)
	return spend


func _resolve_events_and_ai(summary: Dictionary) -> void:
	var state: GameState = _state()
	var events: Array = []
	# R5: en modo sin jugador no hay eventos del jugador (la facción del
	# jugador es una IA más); se conserva la misma secuencia determinista.
	if not bool(state.get("ai_only")):
		events.append(_roll_event())
	state.economy["last_events"] = events.duplicate(true)
	summary["events"] = events
	summary["ai"] = resolve_ai_economy()


func reset_quarter_ledger() -> void:
	var state: GameState = _state()
	if state == null:
		return
	state.economy["quarter_ledger"] = {
		"production_gold": 0, "market_buy_gold": 0, "market_sell_gold": 0,
		"expedition_capital": 0, "expedition_income": 0,
		"construction_gold": 0, "upkeep_gold": 0, "event_gold": 0, "military_gold": 0,
		"diplomacy_gold": 0,
	}
	state.economy["last_events"] = []
	state.economy["last_production"] = {}
	state.economy["last_expedition_results"] = []


func resolve_quarter() -> Dictionary:
	_ensure_loaded()
	var state: GameState = _state()
	if state == null or not state.has_game or not state.is_campaign:
		return {}
	if not state.economy.has("quarter_ledger"):
		reset_quarter_ledger()
	var turn_index: int = _turn_index()
	var summary: Dictionary = {}
	summary["turn_index"] = turn_index
	# R5: las obras de la IA también se completan, pero el boletín del jugador
	# solo anuncia las terminadas en regiones del jugador (como antes de R5).
	var completed_all: Array = process_build_queue()
	var completed_player: Array = []
	for item in completed_all:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var completed_rid: String = str((item as Dictionary).get("region_id", ""))
		if str(state.get_region(completed_rid).get("faction", "")) == state.player_faction:
			completed_player.append(item)
	summary["completed_builds"] = completed_player
	var production: Dictionary = {}
	var upkeep: int = 0
	# R5: con `ai_only` la facción del jugador se resuelve en el bloque IA
	# (producción, mantenimiento, impuestos, ejército), igual que las demás.
	if not bool(state.get("ai_only")):
		production = _produce_faction(state.player_faction)
		upkeep = _apply_upkeep(state.player_faction)
	summary["production"] = production.get("goods", {})
	summary["production_gold"] = int(production.get("gold", 0))
	summary["upkeep"] = upkeep
	summary["expeditions"] = process_expeditions(turn_index)
	_resolve_events_and_ai(summary)
	var ledger: Dictionary = state.economy.get("quarter_ledger", {})
	ledger["production_gold"] = int(ledger.get("production_gold", 0)) + int(summary.get("production_gold", 0))
	ledger["upkeep_gold"] = int(ledger.get("upkeep_gold", 0)) + upkeep
	state.economy["last_production"] = {"goods": (summary.get("production", {}) as Dictionary).duplicate(true), "gold": int(summary.get("production_gold", 0))}
	state.economy["last_expedition_results"] = (summary.get("expeditions", []) as Array).duplicate(true)
	summary["ledger"] = ledger.duplicate(true)
	summary["treasury_after"] = state.treasury
	summary["prestige"] = state.prestige
	return summary


func build_bulletin_categories(vars: Dictionary, summary: Dictionary) -> Array:
	_ensure_loaded()
	var ledger: Dictionary = summary.get("ledger", {}) if typeof(summary.get("ledger", {})) == TYPE_DICTIONARY else {}
	var production: Dictionary = summary.get("production", {}) if typeof(summary.get("production", {})) == TYPE_DICTIONARY else {}
	var goods_parts: Array = []
	for gid in _good_order:
		if production.has(gid) and int(production[gid]) > 0:
			goods_parts.append("%s +%d" % [get_good_name(gid), int(production[gid])])
	var income_lines: Array = []
	if goods_parts.is_empty():
		income_lines.append(text("bulletin.lines.no_production"))
	else:
		income_lines.append(text("bulletin.lines.production", {"goods": ", ".join(goods_parts)}))
	var prod_gold: int = int(summary.get("production_gold", 0))
	if prod_gold > 0:
		income_lines.append(text("bulletin.lines.production_gold", {"gold": prod_gold}))
	income_lines.append(text("bulletin.lines.market", {"sales": int(ledger.get("market_sell_gold", 0)), "buys": int(ledger.get("market_buy_gold", 0))}))
	income_lines.append(text("bulletin.lines.expeditions", {"capital": int(ledger.get("expedition_capital", 0)), "income": int(ledger.get("expedition_income", 0))}))
	income_lines.append(text("bulletin.lines.upkeep", {"upkeep": int(ledger.get("upkeep_gold", 0))}))
	income_lines.append(text("bulletin.lines.construction", {"construction": int(ledger.get("construction_gold", 0))}))
	var event_gold: int = int(ledger.get("event_gold", 0))
	if event_gold != 0:
		income_lines.append(text("bulletin.lines.events_gold", {"sign": "+" if event_gold >= 0 else "-", "amount": absi(event_gold)}))
	var military_gold: int = int(ledger.get("military_gold", 0))
	if military_gold != 0:
		income_lines.append(text("bulletin.lines.military_gold", {"sign": "+" if military_gold >= 0 else "-", "amount": absi(military_gold)}))
	var diplomacy_gold: int = int(ledger.get("diplomacy_gold", 0))
	if diplomacy_gold != 0:
		income_lines.append(text("bulletin.lines.diplomacy_gold", {"sign": "+" if diplomacy_gold >= 0 else "-", "amount": absi(diplomacy_gold)}))
	var net: int = int(ledger.get("production_gold", 0)) + int(ledger.get("market_sell_gold", 0)) - int(ledger.get("market_buy_gold", 0)) + int(ledger.get("expedition_income", 0)) - int(ledger.get("expedition_capital", 0)) - int(ledger.get("construction_gold", 0)) - int(ledger.get("upkeep_gold", 0)) + int(ledger.get("event_gold", 0)) + military_gold + diplomacy_gold
	income_lines.append(text("bulletin.lines.result", {"sign": "+" if net >= 0 else "-", "net": absi(net), "treasury": int(vars.get("treasury", 0))}))
	var events_out: Array = []
	for ev in summary.get("events", []):
		if typeof(ev) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = ev
		var eid: String = str(e.get("id", "calma"))
		var etext: String = text("events.%s.text" % eid)
		events_out.append(etext)
	if events_out.is_empty():
		events_out.append(text("bulletin.lines.no_events"))
	var completed: Array = summary.get("completed_builds", []) if typeof(summary.get("completed_builds", [])) == TYPE_ARRAY else []
	if not completed.is_empty():
		var done_parts: Array = []
		for item in completed:
			if typeof(item) == TYPE_DICTIONARY:
				var completed_region: String = str(item.get("region_id", ""))
				done_parts.append("%s (%s)" % [get_improvement_name(str(item.get("improvement", ""))), str(_state().get_region_name(completed_region))])
		if not done_parts.is_empty():
			events_out.append(text("bulletin.lines.completed_builds", {"list": ", ".join(done_parts)}))
	return [
		{"id": "income_expenses", "title": text("bulletin.categories.income_expenses"), "lines": income_lines},
		{"id": "support", "title": text("bulletin.categories.support"), "lines": [text("bulletin.lines.support", vars)]},
		{"id": "actions", "title": text("bulletin.categories.actions"), "lines": [text("bulletin.lines.actions", {"summary": str(vars.get("order_summary", ""))}) if text("bulletin.lines.actions") != "bulletin.lines.actions" else str(vars.get("order_summary", ""))]},
		{"id": "court", "title": text("bulletin.categories.court"), "lines": [text("bulletin.lines.court", vars)]},
		{"id": "events", "title": text("bulletin.categories.events"), "lines": events_out},
	]


func get_stock_summary(faction_id: String) -> Dictionary:
	var out: Dictionary = {}
	for gid in get_good_ids():
		out[gid] = get_stock(faction_id, gid)
	return out


func get_ledger() -> Dictionary:
	var state: GameState = _state()
	if state == null:
		return {}
	var value: Variant = state.economy.get("quarter_ledger", {})
	return (value as Dictionary).duplicate(true) if typeof(value) == TYPE_DICTIONARY else {}
