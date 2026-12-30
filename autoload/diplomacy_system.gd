class_name DiplomacySystem
extends Node
## R4 — Sistema de diplomacia, tratados, gobernadores, comandantes y apoyo
## popular (autoload `Diplomacy`).
##
## Todo el cálculo es determinista y NO consume RNG: relaciones, aceptación de
## propuestas, tratados con cuenta regresiva, apoyo popular, IA diplomática y
## IA de gobierno se derivan de `content/tsb/data/diplomacy.json` y del estado
## persistente `GameState.diplomacy` (ver docs/plans/r4_ag0_plan.md §3.2/§4.4).
##
## Estado (lo normaliza GameState._ensure_diplomacy_state):
##   relations { "a|b": int }, alliances [], tributes [], vassalages [],
##   peaces [], marriages [], governors { rid: {faction, character} },
##   commanders { army_id: char_id }, support {}, support_last_delta {},
##   casus_belli [], offers [], bribes {}, quarter_events [], offer_counter,
##   ai_last.

const DATA_PATH := "res://content/tsb/data/diplomacy.json"
const TEXT_PATH := "res://content/tsb/text/es.json"
const START_YEAR: int = 1337
const RELATION_MIN: int = -100
const RELATION_MAX: int = 100
const DEFAULT_MAJORITY_AGE: int = 16
const MARRIAGE_MIN_AGE: int = 16
## Kinds de `quarter_events` que el boletín muestra en la categoría «Acciones»
## (órdenes del jugador). El resto de kinds con player=true van a «Eventos».
const ACTION_EVENT_KINDS := ["alliance", "tribute", "vassal", "bribe", "peace", "governor", "governor_removed", "commander", "commander_removed"]

var _loaded: bool = false
var _data: Dictionary = {}
var _text_sections: Dictionary = {}
## Guard anti-recursión de on_war_declared (vasallos que entran en guerra).
var _war_hook: bool = false
## R5: caché de poder de facción durante `resolve_quarter` (la IA diplomática
## evalúa muchos tratados con el mismo estado militar). Fuera de la resolución
## no se usa, para no devolver valores obsoletos si cambian los ejércitos.
var _power_cache: Dictionary = {}
var _power_cache_enabled: bool = false


func _ready() -> void:
	_ensure_loaded()


# ---------------------------------------------------------------------------
# Acceso a nodos y carga de datos
# ---------------------------------------------------------------------------

func _state() -> GameState:
	return get_node_or_null("/root/State") as GameState


func _engine() -> TurnEngine:
	return get_node_or_null("/root/Engine") as TurnEngine


func _family() -> Node:
	return get_node_or_null("/root/Family")


func _mil() -> MilitarySystem:
	return get_node_or_null("/root/Military") as MilitarySystem


func get_player() -> String:
	var state: GameState = _state()
	return state.player_faction if state != null else ""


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


func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_data = {}
	_text_sections = {}
	var raw: Variant = null
	if FileAccess.file_exists(DATA_PATH):
		raw = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if typeof(raw) == TYPE_DICTIONARY:
		_data = raw
	var traw: Variant = null
	if FileAccess.file_exists(TEXT_PATH):
		traw = JSON.parse_string(FileAccess.get_file_as_string(TEXT_PATH))
	if typeof(traw) == TYPE_DICTIONARY:
		var sections_v: Variant = (traw as Dictionary).get("sections", {})
		if typeof(sections_v) == TYPE_DICTIONARY:
			_text_sections = sections_v


func _cfg(path: String, default_value: Variant = null) -> Variant:
	_ensure_loaded()
	var current: Variant = _data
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
	if current == null:
		return key
	var value: String = str(current)
	for k in vars.keys():
		value = value.replace("{%s}" % str(k), str(vars[k]))
	return value


func error_text(reason: String) -> String:
	if reason == "":
		return ""
	var key: String = "errors." + reason
	var value: String = text(key)
	return value if value != key else text("errors.invalid_argument")


# ---------------------------------------------------------------------------
# Helpers de estado
# ---------------------------------------------------------------------------

## Referencia al diccionario persistente `state.diplomacy` (lo crea si falta,
## para tolerar estados de prueba sin normalizar).
func _dip() -> Dictionary:
	var state: GameState = _state()
	if state == null:
		return {}
	var value: Variant = state.get("diplomacy")
	if typeof(value) != TYPE_DICTIONARY:
		value = {}
		state.set("diplomacy", value)
	return value as Dictionary


## Array mutable dentro de `d` (lo crea si falta).
func _arr(d: Dictionary, key: String) -> Array:
	if typeof(d.get(key)) != TYPE_ARRAY:
		d[key] = []
	return d[key]


## Diccionario mutable dentro de `d` (lo crea si falta).
func _dict(d: Dictionary, key: String) -> Dictionary:
	if typeof(d.get(key)) != TYPE_DICTIONARY:
		d[key] = {}
	return d[key]


## Array de solo lectura (no crea claves).
func _list_read(d: Dictionary, key: String) -> Array:
	var value: Variant = d.get(key, [])
	return value if typeof(value) == TYPE_ARRAY else []


func _dict_read(d: Dictionary, key: String) -> Dictionary:
	var value: Variant = d.get(key, {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


func _pair_key(a: String, b: String) -> String:
	return (a + "|" + b) if a < b else (b + "|" + a)


func _same_pair(a1: String, b1: String, a2: String, b2: String) -> bool:
	return (a1 == a2 and b1 == b2) or (a1 == b2 and b1 == a2)


func _turn_index() -> int:
	var state: GameState = _state()
	if state == null:
		return 0
	return (state.year - START_YEAR) * 4 + (state.quarter - 1)


func _faction_name(fid: String) -> String:
	var state: GameState = _state()
	return state.get_faction_name(fid) if state != null else fid


func _region_name(region_id: String) -> String:
	var state: GameState = _state()
	return state.get_region_name(region_id) if state != null else region_id


func _posture_of(fid: String) -> String:
	var mil: MilitarySystem = _mil()
	if mil != null:
		return mil.get_faction_posture(fid)
	var state: GameState = _state()
	if state != null:
		return str(state.get_faction(fid).get("military_posture", "equilibrada"))
	return "equilibrada"


func _majority_age() -> int:
	var fam: Node = _family()
	if fam != null and fam.has_method("get_majority_age"):
		return int(fam.call("get_majority_age"))
	return DEFAULT_MAJORITY_AGE


## R5 (D-097): ¿facción viva a efectos de listados diplomáticos? Existe en
## `state.factions` y no figura como eliminada. Los tratados de una facción
## eliminada se limpian en `eliminate_faction`; este filtro es la red de
## seguridad para que leyenda/listados/ofertas nunca muestren fantasmas.
func _is_live_faction(fid: String) -> bool:
	var state: GameState = _state()
	if state == null or fid == "" or not state.factions.has(fid):
		return false
	return not state.is_faction_eliminated(fid)


# ---------------------------------------------------------------------------
# Relaciones
# ---------------------------------------------------------------------------

func get_relation(a: String, b: String) -> int:
	if a == "" or b == "" or a == b:
		return 0
	var rel_v: Variant = _dip().get("relations", {})
	if typeof(rel_v) == TYPE_DICTIONARY:
		var key: String = _pair_key(a, b)
		if (rel_v as Dictionary).has(key):
			return int((rel_v as Dictionary)[key])
	return int(_cfg("relations.default", 0))


func _set_relation(a: String, b: String, rel_value: int) -> int:
	if a == "" or b == "" or a == b:
		return 0
	var rel: Dictionary = _dict(_dip(), "relations")
	var key: String = _pair_key(a, b)
	var value: int = clampi(rel_value, RELATION_MIN, RELATION_MAX)
	rel[key] = value
	return value


func _add_relation(a: String, b: String, delta: int) -> int:
	if delta == 0:
		return get_relation(a, b)
	return _set_relation(a, b, get_relation(a, b) + delta)


func get_relation_status(a: String, b: String) -> String:
	var value: int = get_relation(a, b)
	if value <= -40:
		return "hostile"
	if value < 0:
		return "cool"
	if value < 25:
		return "neutral"
	if value < 60:
		return "friendly"
	return "close"


# ---------------------------------------------------------------------------
# Poder de facción (sin RNG)
# ---------------------------------------------------------------------------

## power(fid) = Σ get_army_power(ejército, región, false, "N1") de sus ejércitos
##            + 0,5 × Σ poder de sus guarniciones (mismo cálculo, sin defensor),
## redondeado a entero. Sin RNG.
func get_power(fid: String) -> int:
	var state: GameState = _state()
	var mil: MilitarySystem = _mil()
	if state == null or mil == null or fid == "":
		return 0
	if state.is_faction_eliminated(fid):
		return 0
	if _power_cache_enabled and _power_cache.has(fid):
		return int(_power_cache[fid])
	var total: float = 0.0
	for av in mil.get_armies(fid):
		if typeof(av) != TYPE_DICTIONARY:
			continue
		var army: Dictionary = av
		var rid: String = str(army.get("region", ""))
		total += float(mil.get_army_power(army, rid, false, "N1"))
	var regions_v: Variant = state.get("regions")
	if typeof(regions_v) == TYPE_DICTIONARY:
		var rids: Array = (regions_v as Dictionary).keys()
		rids.sort()
		for rid_var in rids:
			var rid: String = str(rid_var)
			var g: Array = mil.get_garrison(fid, rid)
			if g.is_empty():
				continue
			var gp: float = 0.0
			if mil.has_method("_units_power"):
				gp = float(mil.call("_units_power", fid, g, rid, false, "N1"))
			else:
				gp = float(mil.get_army_power({"faction": fid, "units": g}, rid, false, "N1"))
			total += 0.5 * gp
	var power_value: int = int(round(total))
	if _power_cache_enabled:
		_power_cache[fid] = power_value
	return power_value


# ---------------------------------------------------------------------------
# Tratados: alianzas, treguas/paz forzosa, tributos, vasallajes, bodas
# ---------------------------------------------------------------------------

func _find_pair_index(list_value: Array, a: String, b: String, require_active: bool = false, year: int = 0) -> int:
	for i in range(list_value.size()):
		var item: Variant = list_value[i]
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var t: Dictionary = item
		if not _same_pair(str(t.get("a", "")), str(t.get("b", "")), a, b):
			continue
		if require_active and int(t.get("until_year", 0)) <= year:
			continue
		return i
	return -1


func _has_active_treaty(kind: String, a: String, b: String) -> bool:
	var state: GameState = _state()
	if state == null:
		return false
	var idx: int = _find_pair_index(_list_read(_dip(), kind), a, b, true, state.year)
	return idx >= 0


func are_allied(a: String, b: String) -> bool:
	if a == "" or b == "" or a == b:
		return false
	return _has_active_treaty("alliances", a, b)


func get_alliance(a: String, b: String) -> Dictionary:
	var state: GameState = _state()
	if state == null:
		return {}
	var list_value: Array = _list_read(_dip(), "alliances")
	var idx: int = _find_pair_index(list_value, a, b, true, state.year)
	if idx < 0:
		return {}
	var out: Dictionary = (list_value[idx] as Dictionary).duplicate(true)
	out["years_remaining"] = maxi(0, int(out.get("until_year", 0)) - state.year)
	return out


## R7 §3 — Oferta pendiente entre dos facciones (por defecto, alianza). Devuelve
## la oferta (copia) o {} si no existe. `to_fid` vacío = cualquiera.
func get_pending_offer(from_fid: String, to_fid: String, kind: String = "alliance") -> Dictionary:
	for ov in _list_read(_dip(), "offers"):
		if typeof(ov) != TYPE_DICTIONARY:
			continue
		var o: Dictionary = ov
		if str(o.get("from", "")) != from_fid:
			continue
		if to_fid != "" and str(o.get("to", "")) != to_fid:
			continue
		if kind != "" and str(o.get("kind", "")) != kind:
			continue
		return o.duplicate(true)
	return {}


## R7 §3 — Estado de alianza listo para UI/tests, SIEMPRE calculado desde el
## estado persistente (nunca de variables locales de pantalla):
##   {state: "allied"|"pending"|"none", other, years_remaining, until_year,
##    years, since_year, offer?}
## "allied" solo si la alianza está vigente (`until_year > year`); "pending" si
## hay una oferta de alianza pendiente en cualquier dirección.
func get_alliance_status(fid: String, target: String) -> Dictionary:
	var out: Dictionary = {"state": "none", "other": target, "years_remaining": 0, "until_year": 0, "years": 0, "since_year": 0}
	if fid == "" or target == "" or fid == target:
		return out
	var state: GameState = _state()
	if state == null:
		return out
	var al: Dictionary = get_alliance(fid, target)
	if not al.is_empty():
		out["state"] = "allied"
		out["years_remaining"] = maxi(0, int(al.get("years_remaining", 0)))
		out["until_year"] = int(al.get("until_year", 0))
		out["since_year"] = int(al.get("since_year", 0))
		out["years"] = int(al.get("years", 0))
		out["treaty"] = al
		return out
	var offer: Dictionary = get_pending_offer(target, fid, "alliance")
	if offer.is_empty():
		offer = get_pending_offer(fid, target, "alliance")
	if not offer.is_empty():
		out["state"] = "pending"
		out["offer"] = offer
		out["years"] = int(offer.get("years", _cfg_int("alliance.default_years", 3)))
	return out


func are_peace_forced(a: String, b: String) -> bool:
	if a == "" or b == "" or a == b:
		return false
	return not get_peace(a, b).is_empty()


func get_peace(a: String, b: String) -> Dictionary:
	var state: GameState = _state()
	if state == null:
		return {}
	var list_value: Array = _list_read(_dip(), "peaces")
	var idx: int = _find_pair_index(list_value, a, b, true, state.year)
	if idx < 0:
		return {}
	var t: Dictionary = list_value[idx]
	if not bool(t.get("forced", true)):
		return {}
	var out: Dictionary = t.duplicate(true)
	out["years_remaining"] = maxi(0, int(out.get("until_year", 0)) - state.year)
	return out


func get_liege(fid: String) -> String:
	if fid == "":
		return ""
	for vv in _list_read(_dip(), "vassalages"):
		if typeof(vv) == TYPE_DICTIONARY and str((vv as Dictionary).get("vassal", "")) == fid:
			return str((vv as Dictionary).get("lord", ""))
	return ""


func get_vassals(lord: String) -> Array:
	var out: Array = []
	if lord == "":
		return out
	for vv in _list_read(_dip(), "vassalages"):
		if typeof(vv) != TYPE_DICTIONARY:
			continue
		var v: Dictionary = vv
		if str(v.get("lord", "")) == lord:
			var vassal: String = str(v.get("vassal", ""))
			if vassal != "" and not out.has(vassal):
				out.append(vassal)
	out.sort()
	return out


func is_vassal_of(vassal: String, lord: String) -> bool:
	if vassal == "" or lord == "" or vassal == lord:
		return false
	for vv in _list_read(_dip(), "vassalages"):
		if typeof(vv) == TYPE_DICTIONARY:
			var v: Dictionary = vv
			if str(v.get("vassal", "")) == vassal and str(v.get("lord", "")) == lord:
				return true
	return false


func get_alliances(fid: String) -> Array:
	var out: Array = []
	var state: GameState = _state()
	if state == null or fid == "":
		return out
	if not _is_live_faction(fid):
		return out
	for av in _list_read(_dip(), "alliances"):
		if typeof(av) != TYPE_DICTIONARY:
			continue
		var t: Dictionary = av
		var a: String = str(t.get("a", ""))
		var b: String = str(t.get("b", ""))
		if a != fid and b != fid:
			continue
		if not _is_live_faction(b if a == fid else a):
			continue
		if int(t.get("until_year", 0)) <= state.year:
			continue
		var item: Dictionary = t.duplicate(true)
		item["other"] = b if a == fid else a
		item["years_remaining"] = maxi(0, int(t.get("until_year", 0)) - state.year)
		out.append(item)
	return out


func get_tributes(fid: String) -> Array:
	var out: Array = []
	var state: GameState = _state()
	if state == null or fid == "":
		return out
	if not _is_live_faction(fid):
		return out
	for tv in _list_read(_dip(), "tributes"):
		if typeof(tv) != TYPE_DICTIONARY:
			continue
		var t: Dictionary = tv
		var payer: String = str(t.get("from", ""))
		var payee: String = str(t.get("to", ""))
		if payer != fid and payee != fid:
			continue
		if not _is_live_faction(payee if payer == fid else payer):
			continue
		if int(t.get("until_year", 0)) <= state.year:
			continue
		var item: Dictionary = t.duplicate(true)
		if payer == fid:
			item["direction"] = "out"
			item["other"] = payee
		else:
			item["direction"] = "in"
			item["other"] = payer
		item["years_remaining"] = maxi(0, int(t.get("until_year", 0)) - state.year)
		out.append(item)
	return out


func get_vassalages(fid: String) -> Array:
	var out: Array = []
	if fid == "":
		return out
	if not _is_live_faction(fid):
		return out
	for vv in _list_read(_dip(), "vassalages"):
		if typeof(vv) != TYPE_DICTIONARY:
			continue
		var v: Dictionary = vv
		var vassal: String = str(v.get("vassal", ""))
		var lord: String = str(v.get("lord", ""))
		if vassal != fid and lord != fid:
			continue
		if not _is_live_faction(lord if vassal == fid else vassal):
			continue
		var item: Dictionary = v.duplicate(true)
		if vassal == fid:
			item["role"] = "vassal"
			item["other"] = lord
		else:
			item["role"] = "lord"
			item["other"] = vassal
		item["years_remaining"] = 0
		item["indefinite"] = true
		out.append(item)
	return out


func get_peaces(fid: String) -> Array:
	var out: Array = []
	var state: GameState = _state()
	if state == null or fid == "":
		return out
	if not _is_live_faction(fid):
		return out
	for pv in _list_read(_dip(), "peaces"):
		if typeof(pv) != TYPE_DICTIONARY:
			continue
		var t: Dictionary = pv
		var a: String = str(t.get("a", ""))
		var b: String = str(t.get("b", ""))
		if a != fid and b != fid:
			continue
		if not _is_live_faction(b if a == fid else a):
			continue
		if int(t.get("until_year", 0)) <= state.year:
			continue
		var item: Dictionary = t.duplicate(true)
		item["other"] = b if a == fid else a
		item["years_remaining"] = maxi(0, int(t.get("until_year", 0)) - state.year)
		out.append(item)
	return out


func get_marriages(fid: String) -> Array:
	var out: Array = []
	var state: GameState = _state()
	if state == null or fid == "":
		return out
	if not _is_live_faction(fid):
		return out
	for mv in _list_read(_dip(), "marriages"):
		if typeof(mv) != TYPE_DICTIONARY:
			continue
		var t: Dictionary = mv
		var a: String = str(t.get("a", ""))
		var b: String = str(t.get("b", ""))
		if a != fid and b != fid:
			continue
		if not _is_live_faction(b if a == fid else a):
			continue
		if int(t.get("until_year", 0)) <= state.year:
			continue
		var item: Dictionary = t.duplicate(true)
		item["other"] = b if a == fid else a
		item["years_remaining"] = maxi(0, int(t.get("until_year", 0)) - state.year)
		out.append(item)
	return out


## Lista combinada de tratados activos para UI/mapa:
## {kind: alliance|tribute|vassalage|peace|marriage, other, other_name,
##  years_remaining, label, role?, direction?, gold?, until_year?, indefinite?}.
func get_treaties(fid: String) -> Array:
	var out: Array = []
	var state: GameState = _state()
	if state == null or fid == "":
		return out
	if not _is_live_faction(fid):
		return out
	# Alianzas.
	for item in get_alliances(fid):
		var t: Dictionary = item
		var other: String = str(t.get("other", ""))
		var other_name: String = _faction_name(other)
		t["kind"] = "alliance"
		t["other_name"] = other_name
		t["label"] = text("diplomacy.treaties.alliance", {"faction": other_name, "years": int(t.get("years_remaining", 0)), "year": int(t.get("until_year", 0))})
		out.append(t)
	# Tributos.
	for item in get_tributes(fid):
		var t: Dictionary = item
		var other: String = str(t.get("other", ""))
		var other_name: String = _faction_name(other)
		var is_out: bool = str(t.get("direction", "out")) == "out"
		t["kind"] = "tribute"
		t["other_name"] = other_name
		t["role"] = "payer" if is_out else "receiver"
		t["gold"] = int(t.get("gold_per_year", 0))
		t["label"] = text("diplomacy.treaties.tribute" if is_out else "diplomacy.treaties.tribute_received", {"faction": other_name, "gold": int(t.get("gold_per_year", 0)), "years": int(t.get("years_remaining", 0)), "year": int(t.get("until_year", 0))})
		out.append(t)
	# Vasallajes (indefinidos).
	for item in get_vassalages(fid):
		var t: Dictionary = item
		var other: String = str(t.get("other", ""))
		var other_name: String = _faction_name(other)
		var is_vassal: bool = str(t.get("role", "vassal")) == "vassal"
		t["kind"] = "vassalage"
		t["other_name"] = other_name
		t["gold"] = int(t.get("tribute_per_year", 0))
		t["label"] = text("diplomacy.treaties.vassalage_vassal" if is_vassal else "diplomacy.treaties.vassalage_lord", {"faction": other_name, "gold": int(t.get("tribute_per_year", 0)), "years": 0, "year": 0})
		out.append(t)
	# Paz forzosa.
	for item in get_peaces(fid):
		var t: Dictionary = item
		var other: String = str(t.get("other", ""))
		var other_name: String = _faction_name(other)
		t["kind"] = "peace"
		t["other_name"] = other_name
		t["label"] = text("diplomacy.treaties.peace", {"faction": other_name, "years": int(t.get("years_remaining", 0)), "year": int(t.get("until_year", 0))})
		out.append(t)
	# Enlaces dinásticos.
	for item in get_marriages(fid):
		var t: Dictionary = item
		var other: String = str(t.get("other", ""))
		var other_name: String = _faction_name(other)
		t["kind"] = "marriage"
		t["other_name"] = other_name
		t["label"] = text("diplomacy.treaties.marriage", {"faction": other_name, "years": int(t.get("years_remaining", 0)), "year": int(t.get("until_year", 0))})
		out.append(t)
	return out


# ---------------------------------------------------------------------------
# Casus belli, apoyo popular y ofertas
# ---------------------------------------------------------------------------

func get_casus_belli(by: String, against: String) -> Dictionary:
	if by == "" or against == "":
		return {}
	# R5: prioridad de casus belli. Los hechos explícitos (paz rota, tributo
	# impagado) prevalecen sobre reclamaciones y sobre la justificación genérica
	# de debilidad del vecino ("weak_neighbor") que la IA añade al declarar.
	var priority: Dictionary = {"tribute_default": 6, "peace_broken": 6, "reclaim": 4, "casus_belli": 3, "claims": 2, "weak_neighbor": 1}
	var best: Dictionary = {}
	var best_rank: int = 0
	for cbv in _list_read(_dip(), "casus_belli"):
		if typeof(cbv) != TYPE_DICTIONARY:
			continue
		var cb: Dictionary = cbv
		if str(cb.get("by", "")) == by and str(cb.get("against", "")) == against:
			var rank: int = int(priority.get(str(cb.get("reason", "")), 2))
			if rank > best_rank:
				best_rank = rank
				best = cb
	return best.duplicate(true) if not best.is_empty() else {}


func _add_casus_belli(by: String, against: String, reason: String) -> void:
	if by == "" or against == "" or by == against:
		return
	var state: GameState = _state()
	var since_year: int = state.year if state != null else START_YEAR
	var cb: Array = _arr(_dip(), "casus_belli")
	for item in cb:
		if typeof(item) == TYPE_DICTIONARY:
			var e: Dictionary = item
			if str(e.get("by", "")) == by and str(e.get("against", "")) == against and str(e.get("reason", "")) == reason:
				return
	cb.append({"by": by, "against": against, "reason": reason, "since_year": since_year})


func get_support(fid: String) -> int:
	if fid == "":
		return 0
	var sup: Dictionary = _dict_read(_dip(), "support")
	if sup.has(fid):
		return int(sup[fid])
	return _cfg_int("support.initial", 50)


func get_support_delta(fid: String) -> int:
	if fid == "":
		return 0
	var deltas: Dictionary = _dict_read(_dip(), "support_last_delta")
	return int(deltas.get(fid, 0))


func get_support_pg_penalty(fid: String) -> int:
	if fid == "":
		return 0
	if get_support(fid) < _cfg_int("support.low_threshold", 25):
		return _cfg_int("support.low_pg_penalty", 2)
	return 0


## Suma `delta` al apoyo de `fid` (tope [min, max]) y lo acumula en
## `support_last_delta` (que se reinicia en on_turn_begin). Devuelve el nuevo
## valor. `reason` es informativo.
func add_support(fid: String, delta: int, reason: String = "") -> int:
	if fid == "":
		return 0
	var d: Dictionary = _dip()
	var sup: Dictionary = _dict(d, "support")
	var current: int = int(sup.get(fid, _cfg_int("support.initial", 50)))
	var lo: int = _cfg_int("support.min", 0)
	var hi: int = _cfg_int("support.max", 100)
	var value: int = clampi(current + delta, lo, hi)
	sup[fid] = value
	var applied: int = value - current
	if applied != 0:
		var deltas: Dictionary = _dict(d, "support_last_delta")
		deltas[fid] = int(deltas.get(fid, 0)) + applied
	return value


func get_offers_to(fid: String) -> Array:
	var out: Array = []
	if fid == "":
		return out
	if not _is_live_faction(fid):
		return out
	for ov in _list_read(_dip(), "offers"):
		if typeof(ov) != TYPE_DICTIONARY:
			continue
		var o: Dictionary = ov
		if str(o.get("to", "")) != fid:
			continue
		if not _is_live_faction(str(o.get("from", ""))):
			continue
		var item: Dictionary = o.duplicate(true)
		item["from_name"] = _faction_name(str(o.get("from", "")))
		out.append(item)
	return out


# ---------------------------------------------------------------------------
# Personajes (Familia) y asignaciones: gobernadores y comandantes
# ---------------------------------------------------------------------------

## Personaje por id en la dinastía persistente (respaldo sin autoload Family).
func _state_character(fid: String, char_id: String, require_alive: bool = true) -> Dictionary:
	if fid == "" or char_id == "":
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
	var f_v: Variant = (facs_v as Dictionary).get(fid, {})
	if typeof(f_v) != TYPE_DICTIONARY:
		return {}
	var f: Dictionary = f_v
	var ruler_v: Variant = f.get("ruler", {})
	if typeof(ruler_v) == TYPE_DICTIONARY and str((ruler_v as Dictionary).get("id", "")) == char_id:
		var r: Dictionary = (ruler_v as Dictionary).duplicate(true)
		r["role"] = "ruler"
		return r
	var spouse_v: Variant = f.get("spouse", {})
	if typeof(spouse_v) == TYPE_DICTIONARY and not (spouse_v as Dictionary).is_empty() and str((spouse_v as Dictionary).get("id", "")) == char_id:
		var s: Dictionary = (spouse_v as Dictionary).duplicate(true)
		s["role"] = "spouse"
		return s
	for key in ["children", "relatives", "courtiers"]:
		var list_v: Variant = f.get(key, [])
		if typeof(list_v) != TYPE_ARRAY:
			continue
		for pv in (list_v as Array):
			if typeof(pv) != TYPE_DICTIONARY:
				continue
			var p: Dictionary = pv
			if str(p.get("id", "")) == char_id:
				if require_alive and not bool(p.get("alive", true)):
					return {}
				var out: Dictionary = p.duplicate(true)
				out["role"] = "child" if key == "children" else ("relative" if key == "relatives" else "courtier")
				return out
	return {}


## Personaje por id: primero Family (si existe), luego el estado de dinastía.
func _character(fid: String, char_id: String) -> Dictionary:
	if fid == "" or char_id == "":
		return {}
	var fam: Node = _family()
	if fam != null and fam.has_method("get_character"):
		var cv: Variant = fam.call("get_character", fid, char_id)
		if typeof(cv) == TYPE_DICTIONARY and not (cv as Dictionary).is_empty():
			return cv
	return _state_character(fid, char_id)


func _character_name(fid: String, char_id: String) -> String:
	if char_id == "":
		return ""
	var ch: Dictionary = _state_character(fid, char_id, false)
	if not ch.is_empty():
		return str(ch.get("name", char_id))
	var fam: Node = _family()
	if fam != null and fam.has_method("get_character"):
		var cv: Variant = fam.call("get_character", fid, char_id)
		if typeof(cv) == TYPE_DICTIONARY and not (cv as Dictionary).is_empty():
			return str((cv as Dictionary).get("name", char_id))
	return char_id


## Personaje válido para un cargo: existe en Family, es adulto, no es el
## gobernante y sigue vivo. Sin autoload Family devuelve {} (invalid_character).
func _character_for_assignment(fid: String, character_id: String) -> Dictionary:
	if character_id == "":
		return {}
	var state: GameState = _state()
	if state != null:
		var dyn_v: Variant = state.get("dynasty")
		if typeof(dyn_v) == TYPE_DICTIONARY:
			var facs_v: Variant = (dyn_v as Dictionary).get("factions", {})
			if typeof(facs_v) == TYPE_DICTIONARY:
				var f_v: Variant = (facs_v as Dictionary).get(fid, {})
				if typeof(f_v) == TYPE_DICTIONARY:
					var ruler_v: Variant = (f_v as Dictionary).get("ruler", {})
					if typeof(ruler_v) == TYPE_DICTIONARY and str((ruler_v as Dictionary).get("id", "")) == character_id:
						return {}
	var fam: Node = _family()
	if fam == null or not fam.has_method("get_character"):
		return {}
	var cv: Variant = fam.call("get_character", fid, character_id)
	if typeof(cv) != TYPE_DICTIONARY or (cv as Dictionary).is_empty():
		return {}
	var ch: Dictionary = cv
	if str(ch.get("role", "")) == "ruler":
		return {}
	if not bool(ch.get("alive", true)):
		return {}
	if int(ch.get("age", 0)) < _majority_age():
		return {}
	return ch


## Personajes adultos asignables (cónyuge, hijos adultos, parientes y
## cortesanos; nunca el gobernante) que no ocupan ya gobernación ni
## comandancia. Sin autoload Family devuelve [].
## R4 (AG-4): un cargo solo ocupa al personaje si sigue siendo efectivo
## (región propia o de un vasallo con personaje vivo; ejército existente).
func _governor_slot_effective(region_id: String, gov: Dictionary) -> bool:
	var gfid: String = str(gov.get("faction", ""))
	var cid: String = str(gov.get("character", ""))
	if gfid == "" or cid == "":
		return false
	var state: GameState = _state()
	if state == null:
		return false
	var region: Dictionary = state.get_region(region_id)
	if region.is_empty():
		return false
	var owner: String = str(region.get("faction", ""))
	if owner == "":
		return false
	if owner != gfid and not is_vassal_of(owner, gfid):
		return false
	return not _state_character(gfid, cid, true).is_empty()


func _commander_slot_effective(army_id: String, character_id: String) -> bool:
	if army_id == "" or character_id == "":
		return false
	var mil: MilitarySystem = _mil()
	if mil == null:
		return false
	var army: Dictionary = mil.get_army(army_id)
	if army.is_empty():
		return false
	var cfid: String = str(army.get("faction", ""))
	if cfid == "":
		return false
	return not _state_character(cfid, character_id, true).is_empty()


func _assignable_characters(fid: String) -> Array:
	var out: Array = []
	if fid == "":
		return out
	var fam: Node = _family()
	if fam == null or not fam.has_method("get_characters"):
		return out
	var chars_v: Variant = fam.call("get_characters", fid, false)
	if typeof(chars_v) != TYPE_ARRAY:
		return out
	var majority: int = _majority_age()
	var d: Dictionary = _dip()
	var governors: Dictionary = _dict_read(d, "governors")
	var commanders: Dictionary = _dict_read(d, "commanders")
	var busy: Dictionary = {}
	for rid_var in governors.keys():
		var gv: Variant = governors[rid_var]
		if typeof(gv) == TYPE_DICTIONARY and _governor_slot_effective(str(rid_var), gv as Dictionary):
			var cid_b: String = str((gv as Dictionary).get("character", ""))
			if cid_b != "":
				busy[cid_b] = true
	for aid_var in commanders.keys():
		var cid_c: String = str(commanders[aid_var])
		if cid_c != "" and _commander_slot_effective(str(aid_var), cid_c):
			busy[cid_c] = true
	for cv in (chars_v as Array):
		if typeof(cv) != TYPE_DICTIONARY:
			continue
		var ch: Dictionary = (cv as Dictionary).duplicate(true)
		var cid: String = str(ch.get("id", ""))
		if cid == "" or busy.has(cid):
			continue
		if str(ch.get("role", "")) == "ruler":
			continue
		if not bool(ch.get("alive", true)):
			continue
		if int(ch.get("age", 0)) < majority:
			continue
		out.append(ch)
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return str(x.get("id", "")) < str(y.get("id", ""))
	)
	return out


func get_governor_candidates(fid: String) -> Array:
	return _assignable_characters(fid)


func get_commander_candidates(fid: String) -> Array:
	# R4 (AG-4 m-3): los hijos se gradúan en Q4; un comandante con Mando 0 no
	# aporta factor de mando y gastaría 1 PG sin efecto.
	var out: Array = []
	for cv in _assignable_characters(fid):
		if typeof(cv) == TYPE_DICTIONARY and int((cv as Dictionary).get("command", 0)) > 0:
			out.append(cv)
	return out


func get_governor(region_id: String) -> Dictionary:
	var govs: Dictionary = _dict_read(_dip(), "governors")
	var gv: Variant = govs.get(region_id, null)
	if typeof(gv) != TYPE_DICTIONARY:
		return {}
	var out: Dictionary = (gv as Dictionary).duplicate(true)
	out["faction"] = str(out.get("faction", ""))
	out["character"] = str(out.get("character", ""))
	return out


func get_governor_name(region_id: String) -> String:
	var gov: Dictionary = get_governor(region_id)
	if gov.is_empty():
		return ""
	return _character_name(str(gov.get("faction", "")), str(gov.get("character", "")))


## Bonus de producción de la región: `governor.bonus_production` si hay
## gobernador válido (personaje vivo) en una región de la facción que lo
## asignó o de un vasallo suyo; si no, 0.0.
func get_governor_bonus(region_id: String) -> float:
	var state: GameState = _state()
	if state == null:
		return 0.0
	var gov: Dictionary = get_governor(region_id)
	if gov.is_empty():
		return 0.0
	var region: Dictionary = state.get_region(region_id)
	if region.is_empty():
		return 0.0
	var owner: String = str(region.get("faction", ""))
	var gfid: String = str(gov.get("faction", ""))
	if owner == "" or gfid == "":
		return 0.0
	if owner != gfid and not is_vassal_of(owner, gfid):
		return 0.0
	var ch: Dictionary = _character(gfid, str(gov.get("character", "")))
	if ch.is_empty() or not bool(ch.get("alive", true)):
		return 0.0
	return _cfg_float("governor.bonus_production", 0.1)


func get_governed_regions(fid: String) -> Array:
	var out: Array = []
	if fid == "":
		return out
	var state: GameState = _state()
	if state == null:
		return out
	var govs: Dictionary = _dict_read(_dip(), "governors")
	for rid_var in govs.keys():
		var gv: Variant = govs[rid_var]
		if typeof(gv) != TYPE_DICTIONARY:
			continue
		if str((gv as Dictionary).get("faction", "")) != fid:
			continue
		var rid: String = str(rid_var)
		if state.get_region(rid).is_empty():
			continue
		if not out.has(rid):
			out.append(rid)
	out.sort()
	return out


func get_commander_assignment(army_id: String) -> Dictionary:
	var state: GameState = _state()
	var mil: MilitarySystem = _mil()
	if state == null or mil == null or army_id == "":
		return {}
	var commanders: Dictionary = _dict_read(_dip(), "commanders")
	if not commanders.has(army_id):
		return {}
	var cid: String = str(commanders[army_id])
	if cid == "":
		return {}
	var army: Dictionary = mil.get_army(army_id)
	if army.is_empty():
		return {}
	var fid: String = str(army.get("faction", ""))
	if fid == "":
		return {}
	var ch: Dictionary = _character(fid, cid)
	if ch.is_empty() or not bool(ch.get("alive", true)):
		return {}
	return {
		"army_id": army_id,
		"faction": fid,
		"character": cid,
		"name": str(ch.get("name", cid)),
		"command": int(ch.get("command", 0)),
	}


# ---------------------------------------------------------------------------
# Consejo (5 acciones de diplomacia)
# ---------------------------------------------------------------------------

func get_council_actions() -> Array:
	_ensure_loaded()
	return [
		{"id": "diplomacy_alliance", "action": "alliance", "label": text("diplomacy.council_actions.alliance.label"), "description": text("diplomacy.council_actions.alliance.description"), "pg_cost": _cfg_int("alliance.pg_cost", 1)},
		{"id": "diplomacy_tribute", "action": "tribute", "label": text("diplomacy.council_actions.tribute.label"), "description": text("diplomacy.council_actions.tribute.description"), "pg_cost": _cfg_int("tribute.pg_cost", 1)},
		{"id": "diplomacy_vassal", "action": "vassal", "label": text("diplomacy.council_actions.vassal.label"), "description": text("diplomacy.council_actions.vassal.description"), "pg_cost": _cfg_int("vassal.pg_cost", 2)},
		{"id": "diplomacy_bribe", "action": "bribe", "label": text("diplomacy.council_actions.bribe.label"), "description": text("diplomacy.council_actions.bribe.description"), "pg_cost": _cfg_int("bribe.pg_cost", 1)},
		{"id": "diplomacy_peace", "action": "peace", "label": text("diplomacy.council_actions.peace.label"), "description": text("diplomacy.council_actions.peace.description"), "pg_cost": _cfg_int("peace.pg_cost", 1)},
	]


# ---------------------------------------------------------------------------
# Evaluaciones de aceptación (deterministas, sin RNG ni efectos)
# ---------------------------------------------------------------------------

func _acceptance_cfg(key: String) -> Dictionary:
	var v: Variant = _cfg("acceptance." + key, {})
	return v if typeof(v) == TYPE_DICTIONARY else {}


func _eval_target_error(self_fid: String, target: String) -> String:
	var state: GameState = _state()
	if state == null or not state.has_game:
		return "no_game"
	if not state.factions.has(self_fid):
		return "invalid_faction"
	if target == "" or target == self_fid or not state.factions.has(target):
		return "invalid_target"
	return ""


func _reject(reason: String, threshold: int, target: String, relation_value: int, extra: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {"ok": false, "reason": reason, "score": 0, "threshold": threshold, "target": target, "relation": relation_value}
	for k in extra.keys():
		out[k] = extra[k]
	return out


func _pass_or_reject(reason_if_rejected: String, score: float, threshold: int, target: String, relation_value: int, extra: Dictionary = {}) -> Dictionary:
	var ok: bool = score >= float(threshold)
	var out: Dictionary = {
		"ok": ok,
		"reason": "ok" if ok else reason_if_rejected,
		"score": int(round(score)),
		"threshold": threshold,
		"target": target,
		"relation": relation_value,
	}
	for k in extra.keys():
		out[k] = extra[k]
	return out


## power_term = clamp((power(self) − power(target)) / max(1, power(target)) × scale, pmin, pmax).
func _power_term(self_fid: String, target: String, scale: float, pmin: float, pmax: float) -> float:
	var ps: float = float(get_power(self_fid))
	var pt: float = float(get_power(target))
	return clampf((ps - pt) / maxf(1.0, pt) * scale, pmin, pmax)


func _posture_term(cfg: Dictionary, target: String) -> float:
	var table_v: Variant = cfg.get("posture", {})
	if typeof(table_v) != TYPE_DICTIONARY:
		return 0.0
	var posture: String = _posture_of(target)
	return float((table_v as Dictionary).get(posture, 0.0))


func _dynasty_faction(fid: String) -> Dictionary:
	var state: GameState = _state()
	if state == null:
		return {}
	var dyn_v: Variant = state.get("dynasty")
	if typeof(dyn_v) != TYPE_DICTIONARY:
		return {}
	var facs_v: Variant = (dyn_v as Dictionary).get("factions", {})
	if typeof(facs_v) != TYPE_DICTIONARY:
		return {}
	var f_v: Variant = (facs_v as Dictionary).get(fid, {})
	return f_v if typeof(f_v) == TYPE_DICTIONARY else {}


func _child_of(fid: String, child_id: String) -> Dictionary:
	var fam: Node = _family()
	if fam != null and fam.has_method("get_character"):
		var cv: Variant = fam.call("get_character", fid, child_id)
		if typeof(cv) == TYPE_DICTIONARY and not (cv as Dictionary).is_empty():
			var ch: Dictionary = cv
			return ch if str(ch.get("role", "")) == "child" else {}
		return {}
	var fac: Dictionary = _dynasty_faction(fid)
	if fac.is_empty():
		return {}
	var children_v: Variant = fac.get("children", [])
	if typeof(children_v) != TYPE_ARRAY:
		return {}
	for cv2 in (children_v as Array):
		if typeof(cv2) == TYPE_DICTIONARY and str((cv2 as Dictionary).get("id", "")) == child_id:
			var out: Dictionary = (cv2 as Dictionary).duplicate(true)
			out["role"] = "child"
			return out
	return {}


func _ruler_widower(fid: String) -> bool:
	var fam: Node = _family()
	if fam != null and fam.has_method("get_ruler") and fam.has_method("get_spouse"):
		var rv: Variant = fam.call("get_ruler", fid)
		var sv: Variant = fam.call("get_spouse", fid)
		var has_ruler: bool = typeof(rv) == TYPE_DICTIONARY and not (rv as Dictionary).is_empty()
		var has_spouse: bool = typeof(sv) == TYPE_DICTIONARY and not (sv as Dictionary).is_empty()
		return has_ruler and not has_spouse and not bool((rv as Dictionary).get("married", false))
	var fac: Dictionary = _dynasty_faction(fid)
	if fac.is_empty():
		return false
	var ruler_v: Variant = fac.get("ruler", {})
	if typeof(ruler_v) != TYPE_DICTIONARY or (ruler_v as Dictionary).is_empty():
		return false
	var spouse_v: Variant = fac.get("spouse", {})
	var spouse_empty: bool = typeof(spouse_v) != TYPE_DICTIONARY or (spouse_v as Dictionary).is_empty()
	return spouse_empty and not bool((ruler_v as Dictionary).get("married", false))


## ¿Hay un cónyuge/hijo casadero? child_id vacío o "ruler" ⇒ gobernante viudo;
## si no, ese hijo/a debe existir, estar vivo, soltero y tener ≥ 16 años.
func _has_marriage_suitor(fid: String, child_id: String) -> bool:
	var wanted: String = child_id.strip_edges()
	if wanted == "" or wanted == "ruler":
		return _ruler_widower(fid)
	var ch: Dictionary = _child_of(fid, wanted)
	if ch.is_empty():
		return false
	if not bool(ch.get("alive", true)):
		return false
	if bool(ch.get("married", false)):
		return false
	if int(ch.get("age", 0)) < MARRIAGE_MIN_AGE:
		return false
	return true


## Boda: base + relation_weight×relación + power_term + postura(objetivo).
func evaluate_marriage(self_fid: String, target: String, child_id: String = "") -> Dictionary:
	var cfg: Dictionary = _acceptance_cfg("marriage")
	var threshold: int = int(cfg.get("threshold", 50))
	var denied: String = _eval_target_error(self_fid, target)
	if denied != "":
		return _reject(denied, threshold, target, get_relation(self_fid, target))
	var rel: int = get_relation(self_fid, target)
	if not _has_marriage_suitor(self_fid, child_id):
		return _reject("no_suitor", threshold, target, rel)
	var score: float = float(cfg.get("base", 45)) + float(cfg.get("relation_weight", 0.35)) * float(rel)
	score += _power_term(self_fid, target, float(cfg.get("power_scale", 20)), float(cfg.get("power_min", -15)), float(cfg.get("power_max", 15)))
	score += _posture_term(cfg, target)
	return _pass_or_reject("relation_too_low", score, threshold, target, rel)


## Alianza: base + rw×relación + power_term + postura(objetivo).
func evaluate_alliance(self_fid: String, target: String, years = 3) -> Dictionary:
	years = int(years)
	var cfg: Dictionary = _acceptance_cfg("alliance")
	var threshold: int = int(cfg.get("threshold", 55))
	var denied: String = _eval_target_error(self_fid, target)
	if denied != "":
		return _reject(denied, threshold, target, get_relation(self_fid, target))
	var rel: int = get_relation(self_fid, target)
	var min_years: int = _cfg_int("alliance.min_years", 1)
	var max_years: int = _cfg_int("alliance.max_years", 5)
	if years < min_years or years > max_years:
		return _reject("invalid_argument", threshold, target, rel)
	var mil: MilitarySystem = _mil()
	if mil != null and mil.are_at_war(self_fid, target):
		return _reject("at_war", threshold, target, rel)
	if are_allied(self_fid, target):
		return _reject("already_allied", threshold, target, rel)
	# R7 §3: con una propuesta de alianza pendiente (en cualquier dirección) no
	# se puede volver a proponer: mismo código `treaty_active` que los tratados
	# vigentes. Se comprueba en evaluate_alliance para que la previsión de la UI
	# y propose_alliance coincidan (y no se gaste PG).
	if not get_pending_offer(self_fid, target, "alliance").is_empty() or not get_pending_offer(target, self_fid, "alliance").is_empty():
		return _reject("treaty_active", threshold, target, rel)
	if rel < int(cfg.get("min_relation", 0)):
		return _reject("relation_too_low", threshold, target, rel)
	var score: float = float(cfg.get("base", 35)) + float(cfg.get("relation_weight", 0.6)) * float(rel)
	score += _power_term(self_fid, target, float(cfg.get("power_scale", 20)), float(cfg.get("power_min", -10)), float(cfg.get("power_max", 20)))
	score += _posture_term(cfg, target)
	return _pass_or_reject("relation_too_low", score, threshold, target, rel)


func _active_tribute_index(from_fid: String, to_fid: String) -> int:
	var state: GameState = _state()
	if state == null:
		return -1
	var list_value: Array = _list_read(_dip(), "tributes")
	for i in range(list_value.size()):
		var tv: Variant = list_value[i]
		if typeof(tv) != TYPE_DICTIONARY:
			continue
		var t: Dictionary = tv
		if str(t.get("from", "")) == from_fid and str(t.get("to", "")) == to_fid and int(t.get("until_year", 0)) > state.year:
			return i
	return -1


## Tributo: base + rw×relación + min(gold_cap, oro/gold_divisor) + postura(objetivo).
func evaluate_tribute(self_fid: String, target: String, gold_per_year = 200, years = 3) -> Dictionary:
	gold_per_year = int(gold_per_year)
	years = int(years)
	var cfg: Dictionary = _acceptance_cfg("tribute")
	var threshold: int = int(cfg.get("threshold", 55))
	var denied: String = _eval_target_error(self_fid, target)
	if denied != "":
		return _reject(denied, threshold, target, get_relation(self_fid, target))
	var rel: int = get_relation(self_fid, target)
	var min_years: int = _cfg_int("tribute.min_years", 1)
	var max_years: int = _cfg_int("tribute.max_years", 5)
	if years < min_years or years > max_years:
		return _reject("invalid_argument", threshold, target, rel)
	var min_gold: int = _cfg_int("tribute.min_gold_per_year", 100)
	var max_gold: int = _cfg_int("tribute.max_gold_per_year", 400)
	var step: int = maxi(1, _cfg_int("tribute.gold_step", 50))
	if gold_per_year < min_gold or gold_per_year > max_gold or (gold_per_year - min_gold) % step != 0:
		return _reject("invalid_argument", threshold, target, rel)
	var mil: MilitarySystem = _mil()
	if mil != null and mil.are_at_war(self_fid, target):
		return _reject("at_war", threshold, target, rel)
	if _active_tribute_index(self_fid, target) >= 0:
		return _reject("treaty_active", threshold, target, rel)
	var score: float = float(cfg.get("base", 35)) + float(cfg.get("relation_weight", 0.3)) * float(rel)
	score += minf(float(cfg.get("gold_cap", 20)), float(gold_per_year) / maxf(1.0, float(cfg.get("gold_divisor", 10))))
	score += _posture_term(cfg, target)
	return _pass_or_reject("relation_too_low", score, threshold, target, rel, {"gold_term": minf(float(cfg.get("gold_cap", 20)), float(gold_per_year) / maxf(1.0, float(cfg.get("gold_divisor", 10))))})


## Vasallaje: el señor propuesto debe tener power ≥ min_power_ratio × power(self).
## score = base + rw×relación + clamp((ratio − ratio_margin)×ratio_scale, 0, ratio_cap) + postura(objetivo).
func evaluate_vassalage(self_fid: String, target: String) -> Dictionary:
	var cfg: Dictionary = _acceptance_cfg("vassal")
	var threshold: int = int(cfg.get("threshold", 55))
	var denied: String = _eval_target_error(self_fid, target)
	if denied != "":
		return _reject(denied, threshold, target, get_relation(self_fid, target))
	var rel: int = get_relation(self_fid, target)
	var mil: MilitarySystem = _mil()
	if mil != null and mil.are_at_war(self_fid, target):
		return _reject("at_war", threshold, target, rel)
	if get_liege(self_fid) != "" or is_vassal_of(self_fid, target) or is_vassal_of(target, self_fid):
		return _reject("treaty_active", threshold, target, rel)
	var ps_raw: int = get_power(self_fid)
	var pt: int = get_power(target)
	var ps: float = float(maxi(1, ps_raw))
	var min_ratio: float = _cfg_float("vassal.min_power_ratio", float(cfg.get("ratio_margin", 2.0)))
	if float(pt) < min_ratio * maxf(1.0, float(ps_raw)):
		return _reject("vassal_too_weak", threshold, target, rel, {"ratio": float(pt) / maxf(1.0, float(ps_raw))})
	var ratio: float = float(pt) / ps
	var ratio_term: float = clampf((ratio - float(cfg.get("ratio_margin", 2.0))) * float(cfg.get("ratio_scale", 10)), 0.0, float(cfg.get("ratio_cap", 20)))
	var score: float = float(cfg.get("base", 50)) + float(cfg.get("relation_weight", 0.25)) * float(rel) + ratio_term
	score += _posture_term(cfg, target)
	return _pass_or_reject("relation_too_low", score, threshold, target, rel, {"ratio": ratio, "ratio_term": ratio_term})


## Trimestres de guerra entre a y b: turn_index − since_turn + 1 (mín. 1); 0 si no hay guerra.
func get_war_quarters(a: String, b: String) -> int:
	var mil: MilitarySystem = _mil()
	if mil == null or a == "" or b == "" or a == b:
		return 0
	var now: int = _turn_index()
	for wv in mil.get_wars(""):
		if typeof(wv) != TYPE_DICTIONARY:
			continue
		var w: Dictionary = wv
		var wa: String = str(w.get("a", ""))
		var wb: String = str(w.get("b", ""))
		if _same_pair(wa, wb, a, b):
			var since_turn: int = int(w.get("since_turn", now))
			return maxi(1, now - since_turn + 1)
	return 0


## Paz: solo en guerra. base + rw×relación + war_quarter_weight×min(guerra, cap)
## + power_term + postura(objetivo).
func evaluate_peace(self_fid: String, target: String) -> Dictionary:
	var cfg: Dictionary = _acceptance_cfg("peace")
	var threshold: int = int(cfg.get("threshold", 50))
	var denied: String = _eval_target_error(self_fid, target)
	if denied != "":
		return _reject(denied, threshold, target, get_relation(self_fid, target))
	var rel: int = get_relation(self_fid, target)
	var mil: MilitarySystem = _mil()
	var at_war: bool = mil != null and mil.are_at_war(self_fid, target)
	if not at_war:
		var reason: String = "peace_forced" if are_peace_forced(self_fid, target) else "not_at_war"
		return _reject(reason, threshold, target, rel)
	var wq: int = maxi(1, get_war_quarters(self_fid, target))
	var capped: int = mini(wq, int(cfg.get("war_quarter_cap", 8)))
	var score: float = float(cfg.get("base", 25)) + float(cfg.get("relation_weight", 0.15)) * float(rel)
	score += float(cfg.get("war_quarter_weight", 5)) * float(capped)
	score += _power_term(self_fid, target, float(cfg.get("power_scale", 20)), float(cfg.get("power_min", -10)), float(cfg.get("power_max", 25)))
	score += _posture_term(cfg, target)
	return _pass_or_reject("relation_too_low", score, threshold, target, rel, {"war_quarters": wq})


# ---------------------------------------------------------------------------
# Órdenes del jugador (gating/PG de R1; rechazos sin gastar PG ni oro)
# ---------------------------------------------------------------------------

func _gate_order(engine: TurnEngine, order_id: String, pg_cost: int, label: String) -> String:
	if engine == null:
		return "no_game"
	if engine.is_order_used(order_id):
		return "order_used"
	if engine.get_pg_remaining() < pg_cost:
		return "insufficient_pg"
	if not engine.issue_order(order_id, pg_cost, label):
		return "order_used"
	return ""


func _action_label(action: String, target_name: String) -> String:
	return "%s · %s" % [text("council.diplomacy.actions.%s.label" % action), target_name]


func propose_alliance(fid: String, target: String, years = 3) -> Dictionary:
	years = int(years)
	var denied: String = _player_only(fid)
	if denied != "":
		return {"ok": false, "reason": denied}
	# R7 §3: refuerzo a nivel de sistema del bloqueo de propuestas repetidas.
	# Si ya hay alianza vigente o una propuesta pendiente con ese reino se
	# devuelve el código existente (`already_allied` / `treaty_active`) sin
	# emitir orden ni gastar PG. Se comprueba antes de evaluate_alliance para que
	# el motivo sea siempre el específico del bloqueo.
	if are_allied(fid, target):
		return {"ok": false, "reason": "already_allied", "target": target}
	if target != "" and target != fid and (not get_pending_offer(fid, target, "alliance").is_empty() or not get_pending_offer(target, fid, "alliance").is_empty()):
		return {"ok": false, "reason": "treaty_active", "target": target, "pending": true}
	var ev: Dictionary = evaluate_alliance(fid, target, years)
	if not bool(ev.get("ok", false)):
		return {"ok": false, "reason": str(ev.get("reason", "relation_too_low")), "score": int(ev.get("score", 0)), "threshold": int(ev.get("threshold", 0)), "target": target}
	var state: GameState = _state()
	var engine: TurnEngine = _engine()
	if state == null or engine == null:
		return {"ok": false, "reason": "no_game"}
	var order_id: String = str(_cfg("alliance.order_prefix", "diplomacy_alliance:")) + target
	var pg_cost: int = _cfg_int("alliance.pg_cost", 1)
	var label: String = _action_label("alliance", state.get_faction_name(target))
	var gate: String = _gate_order(engine, order_id, pg_cost, label)
	if gate != "":
		return {"ok": false, "reason": gate}
	var year: int = state.year
	var treaty: Dictionary = {"a": fid, "b": target, "since_year": year, "until_year": year + years, "years": years}
	_arr(_dip(), "alliances").append(treaty)
	_add_relation(fid, target, _cfg_int("alliance.relation_gain", 5))
	add_support(fid, _cfg_int("alliance.support", _cfg_int("support.alliance", 3)), "alliance")
	add_event("alliance", fid, true, {"target_name": state.get_faction_name(target), "years": years})
	_prune_offers()
	return {
		"ok": true,
		"reason": "ok",
		"treaty": treaty.duplicate(true),
		"score": int(ev.get("score", 0)),
		"threshold": int(ev.get("threshold", 0)),
		"pg_cost": pg_cost,
		"order_id": order_id,
		"years": years,
	}


func propose_tribute(fid: String, target: String, gold_per_year = 200, years = 3) -> Dictionary:
	gold_per_year = int(gold_per_year)
	years = int(years)
	var denied: String = _player_only(fid)
	if denied != "":
		return {"ok": false, "reason": denied}
	var ev: Dictionary = evaluate_tribute(fid, target, gold_per_year, years)
	if not bool(ev.get("ok", false)):
		return {"ok": false, "reason": str(ev.get("reason", "relation_too_low")), "score": int(ev.get("score", 0)), "threshold": int(ev.get("threshold", 0)), "target": target}
	var state: GameState = _state()
	var engine: TurnEngine = _engine()
	if state == null or engine == null:
		return {"ok": false, "reason": "no_game"}
	var order_id: String = str(_cfg("tribute.order_prefix", "diplomacy_tribute:")) + target
	var pg_cost: int = _cfg_int("tribute.pg_cost", 1)
	var label: String = _action_label("tribute", state.get_faction_name(target))
	var gate: String = _gate_order(engine, order_id, pg_cost, label)
	if gate != "":
		return {"ok": false, "reason": gate}
	var year: int = state.year
	var treaty: Dictionary = {"from": fid, "to": target, "gold_per_year": gold_per_year, "since_year": year, "until_year": year + years, "years": years}
	_arr(_dip(), "tributes").append(treaty)
	_add_relation(fid, target, _cfg_int("tribute.relation_gain", 5))
	add_event("tribute", fid, true, {"target_name": state.get_faction_name(target), "gold": gold_per_year, "years": years})
	_prune_offers()
	return {
		"ok": true,
		"reason": "ok",
		"treaty": treaty.duplicate(true),
		"score": int(ev.get("score", 0)),
		"threshold": int(ev.get("threshold", 0)),
		"pg_cost": pg_cost,
		"order_id": order_id,
		"years": years,
		"gold_per_year": gold_per_year,
	}


func propose_vassalage(fid: String, target: String) -> Dictionary:
	var denied: String = _player_only(fid)
	if denied != "":
		return {"ok": false, "reason": denied}
	var ev: Dictionary = evaluate_vassalage(fid, target)
	if not bool(ev.get("ok", false)):
		return {"ok": false, "reason": str(ev.get("reason", "relation_too_low")), "score": int(ev.get("score", 0)), "threshold": int(ev.get("threshold", 0)), "target": target}
	var state: GameState = _state()
	var engine: TurnEngine = _engine()
	if state == null or engine == null:
		return {"ok": false, "reason": "no_game"}
	var order_id: String = str(_cfg("vassal.order_prefix", "diplomacy_vassal:")) + target
	var pg_cost: int = _cfg_int("vassal.pg_cost", 2)
	var label: String = _action_label("vassal", state.get_faction_name(target))
	var gate: String = _gate_order(engine, order_id, pg_cost, label)
	if gate != "":
		return {"ok": false, "reason": gate}
	var year: int = state.year
	var tribute_per_year: int = _cfg_int("vassal.tribute_per_year", 150)
	var entry: Dictionary = {"vassal": fid, "lord": target, "since_year": year, "tribute_per_year": tribute_per_year}
	_arr(_dip(), "vassalages").append(entry)
	add_support(fid, _cfg_int("vassal.support_vassal", _cfg_int("support.vassal_vassal", -5)), "vassal")
	add_support(target, _cfg_int("vassal.support_lord", _cfg_int("support.vassal_lord", 2)), "vassal")
	add_event("vassal", fid, true, {"lord_name": state.get_faction_name(target), "gold": tribute_per_year})
	return {
		"ok": true,
		"reason": "ok",
		"vassalage": entry.duplicate(true),
		"tribute_per_year": tribute_per_year,
		"score": int(ev.get("score", 0)),
		"threshold": int(ev.get("threshold", 0)),
		"pg_cost": pg_cost,
		"order_id": order_id,
	}


func bribe(fid: String, target: String) -> Dictionary:
	var denied: String = _player_only(fid)
	if denied != "":
		return {"ok": false, "reason": denied}
	var state: GameState = _state()
	if state == null:
		return {"ok": false, "reason": "no_game"}
	if target == "" or target == fid or not state.factions.has(target):
		return {"ok": false, "reason": "invalid_target"}
	var cost: int = _cfg_int("bribe.cost_gold", 200)
	if state.treasury < cost:
		return {"ok": false, "reason": "insufficient_gold", "cost": cost, "treasury": state.treasury}
	var engine: TurnEngine = _engine()
	if engine == null:
		return {"ok": false, "reason": "no_game"}
	var order_id: String = str(_cfg("bribe.order_prefix", "diplomacy_bribe:")) + target
	if engine.is_order_used(order_id):
		return {"ok": false, "reason": "order_used"}
	var pg_cost: int = _cfg_int("bribe.pg_cost", 1)
	if engine.get_pg_remaining() < pg_cost:
		return {"ok": false, "reason": "insufficient_pg"}
	var label: String = _action_label("bribe", state.get_faction_name(target))
	if not engine.issue_order(order_id, pg_cost, label):
		return {"ok": false, "reason": "order_used"}
	var pair: String = _pair_key(fid, target)
	var bribes: Dictionary = _dict(_dip(), "bribes")
	var count: int = 0
	var rec_v: Variant = bribes.get(pair, null)
	if typeof(rec_v) == TYPE_DICTIONARY and int((rec_v as Dictionary).get("year", -1)) == state.year:
		count = int((rec_v as Dictionary).get("count", 0))
	var base_gain: float = float(_cfg_int("bribe.base_relation_gain", 20))
	var diminishing: float = _cfg_float("bribe.diminishing", 0.5)
	var min_gain: int = _cfg_int("bribe.min_gain", 1)
	var gain: int = maxi(min_gain, int(round(base_gain * pow(diminishing, float(count)))))
	bribes[pair] = {"year": state.year, "count": count + 1}
	_add_relation(fid, target, gain)
	_add_diplomacy_gold(-cost)
	add_event("bribe", fid, true, {"target_name": state.get_faction_name(target), "gain": gain, "cost": cost})
	return {
		"ok": true,
		"reason": "ok",
		"gain": gain,
		"relation_after": get_relation(fid, target),
		"cost": cost,
		"pg_cost": pg_cost,
		"order_id": order_id,
		"count": count + 1,
	}


func propose_peace(fid: String, target: String) -> Dictionary:
	var denied: String = _player_only(fid)
	if denied != "":
		return {"ok": false, "reason": denied}
	var ev: Dictionary = evaluate_peace(fid, target)
	if not bool(ev.get("ok", false)):
		return {"ok": false, "reason": str(ev.get("reason", "relation_too_low")), "score": int(ev.get("score", 0)), "threshold": int(ev.get("threshold", 0)), "target": target, "war_quarters": int(ev.get("war_quarters", 0))}
	var state: GameState = _state()
	var engine: TurnEngine = _engine()
	if state == null or engine == null:
		return {"ok": false, "reason": "no_game"}
	var order_id: String = str(_cfg("peace.order_prefix", "diplomacy_peace:")) + target
	var pg_cost: int = _cfg_int("peace.pg_cost", 1)
	var label: String = _action_label("peace", state.get_faction_name(target))
	var gate: String = _gate_order(engine, order_id, pg_cost, label)
	if gate != "":
		return {"ok": false, "reason": gate}
	var wq: int = int(ev.get("war_quarters", 1))
	var signed: Dictionary = _sign_peace(fid, target, wq, int(ev.get("score", 0)))
	return {
		"ok": true,
		"reason": "ok",
		"peace": signed.get("peace", {}),
		"score": int(ev.get("score", 0)),
		"threshold": int(ev.get("threshold", 0)),
		"war_quarters": wq,
		"pg_cost": pg_cost,
		"order_id": order_id,
	}


## Acepta una oferta dirigida al jugador (0 PG). Según kind: paz (firma con
## `_sign_peace`, que emite el evento), alianza (3 años) o tributo anual.
func accept_offer(offer_id: String) -> Dictionary:
	var player: String = get_player()
	var denied: String = _player_only(player)
	if denied != "":
		return {"ok": false, "reason": denied}
	var state: GameState = _state()
	if state == null:
		return {"ok": false, "reason": "no_game"}
	if offer_id == "":
		return {"ok": false, "reason": "invalid_argument"}
	var offers: Array = _arr(_dip(), "offers")
	var idx: int = -1
	for i in range(offers.size()):
		var ov: Variant = offers[i]
		if typeof(ov) == TYPE_DICTIONARY and str((ov as Dictionary).get("id", "")) == offer_id and str((ov as Dictionary).get("to", "")) == player:
			idx = i
			break
	if idx < 0:
		return {"ok": false, "reason": "invalid_argument"}
	var offer: Dictionary = (offers[idx] as Dictionary).duplicate(true)
	offers.remove_at(idx)
	var from_fid: String = str(offer.get("from", ""))
	var kind: String = str(offer.get("kind", ""))
	var years: int = maxi(1, int(offer.get("years", _cfg_int("alliance.default_years", 3))))
	var gold: int = maxi(0, int(offer.get("gold_per_year", 0)))
	if from_fid == "" or from_fid == player or not state.factions.has(from_fid):
		return {"ok": false, "reason": "invalid_target"}
	var mil: MilitarySystem = _mil()
	if kind == "peace":
		if mil == null or not mil.are_at_war(from_fid, player):
			return {"ok": false, "reason": ("peace_forced" if are_peace_forced(from_fid, player) else "not_at_war")}
		var wq: int = maxi(1, get_war_quarters(from_fid, player))
		var signed: Dictionary = _sign_peace(from_fid, player, wq, 0)
		return {"ok": true, "reason": "ok", "kind": "peace", "peace": signed.get("peace", {}), "from": from_fid, "war_quarters": wq}
	if kind == "alliance":
		if mil != null and mil.are_at_war(from_fid, player):
			return {"ok": false, "reason": "at_war"}
		if are_allied(from_fid, player):
			return {"ok": false, "reason": "already_allied"}
		var y: int = clampi(years, _cfg_int("alliance.min_years", 1), _cfg_int("alliance.max_years", 5))
		var year: int = state.year
		var treaty: Dictionary = {"a": from_fid, "b": player, "since_year": year, "until_year": year + y, "years": y}
		_arr(_dip(), "alliances").append(treaty)
		_add_relation(from_fid, player, _cfg_int("alliance.relation_gain", 5))
		var sup: int = _cfg_int("alliance.support", _cfg_int("support.alliance", 3))
		add_support(player, sup, "alliance")
		add_support(from_fid, sup, "alliance")
		add_event("alliance", player, true, {"target_name": state.get_faction_name(from_fid), "years": y})
		_prune_offers()
		return {"ok": true, "reason": "ok", "kind": "alliance", "treaty": treaty.duplicate(true), "from": from_fid, "years": y}
	if kind == "tribute":
		if mil != null and mil.are_at_war(from_fid, player):
			return {"ok": false, "reason": "at_war"}
		var y: int = clampi(years, _cfg_int("tribute.min_years", 1), _cfg_int("tribute.max_years", 5))
		var year: int = state.year
		var treaty: Dictionary = {"from": from_fid, "to": player, "gold_per_year": gold, "since_year": year, "until_year": year + y, "years": y}
		_arr(_dip(), "tributes").append(treaty)
		var from_name: String = state.get_faction_name(from_fid)
		var to_name: String = state.get_faction_name(player)
		add_event("tribute_received", player, true, {"from_name": from_name, "to_name": to_name, "other_name": from_name, "target_name": from_name, "gold": gold, "years": y})
		_prune_offers()
		return {"ok": true, "reason": "ok", "kind": "tribute", "treaty": treaty.duplicate(true), "from": from_fid, "years": y, "gold_per_year": gold}
	return {"ok": false, "reason": "invalid_argument"}


func reject_offer(offer_id: String) -> Dictionary:
	var player: String = get_player()
	var denied: String = _player_only(player)
	if denied != "":
		return {"ok": false, "reason": denied}
	if offer_id == "":
		return {"ok": false, "reason": "invalid_argument"}
	var offers: Array = _arr(_dip(), "offers")
	for i in range(offers.size()):
		var ov: Variant = offers[i]
		if typeof(ov) == TYPE_DICTIONARY and str((ov as Dictionary).get("id", "")) == offer_id and str((ov as Dictionary).get("to", "")) == player:
			offers.remove_at(i)
			return {"ok": true, "reason": "ok", "offer_id": offer_id}
	return {"ok": false, "reason": "invalid_argument"}


func assign_governor(fid: String, region_id: String, character_id: String) -> Dictionary:
	var denied: String = _player_only(fid)
	if denied != "":
		return {"ok": false, "reason": denied}
	var state: GameState = _state()
	var engine: TurnEngine = _engine()
	if state == null or engine == null:
		return {"ok": false, "reason": "no_game"}
	var region: Dictionary = state.get_region(region_id)
	if region.is_empty():
		return {"ok": false, "reason": "invalid_region"}
	var owner: String = str(region.get("faction", ""))
	if owner != fid and not is_vassal_of(owner, fid):
		return {"ok": false, "reason": "foreign_region"}
	var ch: Dictionary = _character_for_assignment(fid, character_id)
	if ch.is_empty():
		return {"ok": false, "reason": "invalid_character"}
	var d: Dictionary = _dip()
	var governors: Dictionary = _dict(d, "governors")
	var commanders: Dictionary = _dict(d, "commanders")
	for rid_var in governors.keys():
		var gv: Variant = governors[rid_var]
		if typeof(gv) != TYPE_DICTIONARY:
			continue
		if str((gv as Dictionary).get("character", "")) != character_id:
			continue
		if not _governor_slot_effective(str(rid_var), gv as Dictionary):
			continue
		if str(rid_var) == region_id:
			return {"ok": false, "reason": "invalid_argument"}
		return {"ok": false, "reason": "character_busy"}
	for aid_var in commanders.keys():
		if str(commanders[aid_var]) == character_id and _commander_slot_effective(str(aid_var), character_id):
			return {"ok": false, "reason": "character_busy"}
	# Limpia cargos caducados del personaje (ejército disuelto o región perdida).
	for rid_var in governors.keys():
		var gv_s: Variant = governors[rid_var]
		if typeof(gv_s) == TYPE_DICTIONARY and str((gv_s as Dictionary).get("character", "")) == character_id and not _governor_slot_effective(str(rid_var), gv_s as Dictionary):
			governors.erase(rid_var)
	for aid_var in commanders.keys():
		if str(commanders[aid_var]) == character_id and not _commander_slot_effective(str(aid_var), character_id):
			commanders.erase(aid_var)
	var order_id: String = str(_cfg("governor.assign_order_prefix", "diplomacy_governor:")) + region_id
	var pg_cost: int = _cfg_int("governor.pg_cost", 1)
	var cname: String = str(ch.get("name", character_id))
	var rname: String = str(region.get("name", region_id))
	var label: String = "%s · %s → %s" % [text("council.diplomacy.government_label"), cname, rname]
	var gate: String = _gate_order(engine, order_id, pg_cost, label)
	if gate != "":
		return {"ok": false, "reason": gate}
	governors[region_id] = {"faction": fid, "character": character_id}
	add_support(fid, _cfg_int("governor.support_on_assign", 1), "governor")
	add_event("governor", fid, fid == state.player_faction, {"character": cname, "region": rname, "faction": state.get_faction_name(owner)})
	return {
		"ok": true,
		"reason": "ok",
		"governor": {"faction": fid, "character": character_id},
		"region_id": region_id,
		"character": character_id,
		"name": cname,
		"pg_cost": pg_cost,
		"order_id": order_id,
	}


func remove_governor(fid: String, region_id: String) -> Dictionary:
	var denied: String = _player_only(fid)
	if denied != "":
		return {"ok": false, "reason": denied}
	var state: GameState = _state()
	var engine: TurnEngine = _engine()
	if state == null or engine == null:
		return {"ok": false, "reason": "no_game"}
	var region: Dictionary = state.get_region(region_id)
	if region.is_empty():
		return {"ok": false, "reason": "invalid_region"}
	var governors: Dictionary = _dict(_dip(), "governors")
	var gv: Variant = governors.get(region_id, null)
	if typeof(gv) != TYPE_DICTIONARY or (gv as Dictionary).is_empty():
		return {"ok": false, "reason": "no_governor"}
	var gov: Dictionary = gv
	var owner: String = str(region.get("faction", ""))
	if str(gov.get("faction", "")) != fid and owner != fid:
		return {"ok": false, "reason": "foreign_region"}
	var cid: String = str(gov.get("character", ""))
	var gfid: String = str(gov.get("faction", ""))
	var cname: String = _character_name(gfid, cid)
	var rname: String = str(region.get("name", region_id))
	var order_id: String = str(_cfg("governor.remove_order_prefix", "diplomacy_unassign_governor:")) + region_id
	var pg_cost: int = _cfg_int("governor.pg_cost", 1)
	var label: String = "%s · %s → %s" % [text("council.diplomacy.government_label"), cname, rname]
	var gate: String = _gate_order(engine, order_id, pg_cost, label)
	if gate != "":
		return {"ok": false, "reason": gate}
	governors.erase(region_id)
	add_event("governor_removed", fid, fid == state.player_faction, {"character": cname, "region": rname, "faction": state.get_faction_name(owner)})
	return {
		"ok": true,
		"reason": "ok",
		"region_id": region_id,
		"character": cid,
		"name": cname,
		"pg_cost": pg_cost,
		"order_id": order_id,
	}


func assign_commander(fid: String, army_id: String, character_id: String) -> Dictionary:
	var denied: String = _player_only(fid)
	if denied != "":
		return {"ok": false, "reason": denied}
	var state: GameState = _state()
	var engine: TurnEngine = _engine()
	if state == null or engine == null:
		return {"ok": false, "reason": "no_game"}
	var mil: MilitarySystem = _mil()
	var army: Dictionary = mil.get_army(army_id) if mil != null else {}
	if army.is_empty() or str(army.get("faction", "")) != fid:
		return {"ok": false, "reason": "invalid_army"}
	var ch: Dictionary = _character_for_assignment(fid, character_id)
	if ch.is_empty():
		return {"ok": false, "reason": "invalid_character"}
	# R4 (AG-4 m-3): un personaje con Mando 0 (hijo aún no graduado) no puede
	# ser comandante: no aportaría factor y gastaría 1 PG sin efecto.
	if int(ch.get("command", 0)) <= 0:
		return {"ok": false, "reason": "invalid_character"}
	var d: Dictionary = _dip()
	var commanders: Dictionary = _dict(d, "commanders")
	var governors: Dictionary = _dict(d, "governors")
	if commanders.has(army_id) and str(commanders[army_id]) == character_id:
		return {"ok": false, "reason": "invalid_argument"}
	for rid_var in governors.keys():
		var gv: Variant = governors[rid_var]
		if typeof(gv) == TYPE_DICTIONARY and str((gv as Dictionary).get("character", "")) == character_id and _governor_slot_effective(str(rid_var), gv as Dictionary):
			return {"ok": false, "reason": "character_busy"}
	for aid_var in commanders.keys():
		if str(aid_var) == army_id:
			continue
		if str(commanders[aid_var]) == character_id and _commander_slot_effective(str(aid_var), character_id):
			return {"ok": false, "reason": "character_busy"}
	# Limpia cargos caducados del personaje antes de asignarle el nuevo.
	for rid_var in governors.keys():
		var gv_s: Variant = governors[rid_var]
		if typeof(gv_s) == TYPE_DICTIONARY and str((gv_s as Dictionary).get("character", "")) == character_id and not _governor_slot_effective(str(rid_var), gv_s as Dictionary):
			governors.erase(rid_var)
	for aid_var in commanders.keys():
		if str(commanders[aid_var]) == character_id and not _commander_slot_effective(str(aid_var), character_id):
			commanders.erase(aid_var)
	var order_id: String = str(_cfg("commander.assign_order_prefix", "diplomacy_commander:")) + army_id
	var pg_cost: int = _cfg_int("commander.pg_cost", 1)
	var cname: String = str(ch.get("name", character_id))
	var label: String = "%s · %s → %s" % [text("council.diplomacy.government_label"), cname, army_id]
	var gate: String = _gate_order(engine, order_id, pg_cost, label)
	if gate != "":
		return {"ok": false, "reason": gate}
	commanders[army_id] = character_id
	add_event("commander", fid, fid == state.player_faction, {"character": cname, "army": army_id})
	return {
		"ok": true,
		"reason": "ok",
		"army_id": army_id,
		"character": character_id,
		"name": cname,
		"command": int(ch.get("command", 0)),
		"pg_cost": pg_cost,
		"order_id": order_id,
	}


func remove_commander(fid: String, army_id: String) -> Dictionary:
	var denied: String = _player_only(fid)
	if denied != "":
		return {"ok": false, "reason": denied}
	var state: GameState = _state()
	var engine: TurnEngine = _engine()
	if state == null or engine == null:
		return {"ok": false, "reason": "no_game"}
	var mil: MilitarySystem = _mil()
	var army: Dictionary = mil.get_army(army_id) if mil != null else {}
	if army.is_empty() or str(army.get("faction", "")) != fid:
		return {"ok": false, "reason": "invalid_army"}
	var commanders: Dictionary = _dict(_dip(), "commanders")
	if not commanders.has(army_id) or str(commanders[army_id]) == "":
		return {"ok": false, "reason": "no_commander"}
	var cid: String = str(commanders[army_id])
	var cname: String = _character_name(fid, cid)
	var order_id: String = str(_cfg("commander.remove_order_prefix", "diplomacy_unassign_commander:")) + army_id
	var pg_cost: int = _cfg_int("commander.pg_cost", 1)
	var label: String = "%s · %s → %s" % [text("council.diplomacy.government_label"), cname, army_id]
	var gate: String = _gate_order(engine, order_id, pg_cost, label)
	if gate != "":
		return {"ok": false, "reason": gate}
	commanders.erase(army_id)
	add_event("commander_removed", fid, fid == state.player_faction, {"character": cname, "army": army_id})
	return {
		"ok": true,
		"reason": "ok",
		"army_id": army_id,
		"character": cid,
		"name": cname,
		"pg_cost": pg_cost,
		"order_id": order_id,
	}


# ---------------------------------------------------------------------------
# Efectos laterales para la integración (Family, Military, Engine)
# ---------------------------------------------------------------------------

## Llamado por FamilySystem.marry: +relation_bonus de relación (tope 100),
## registra la boda (duración `duration_years`) y +support.marriage para `a`.
## NO emite evento (lo emite Family). Devuelve el tratado creado o {}.
func apply_marriage(a: String, b: String, child_id: String = "") -> Dictionary:
	var state: GameState = _state()
	if state == null or a == "" or b == "" or a == b:
		return {}
	if not state.factions.has(a) or not state.factions.has(b):
		return {}
	var year: int = state.year
	var duration: int = _cfg_int("acceptance.marriage.duration_years", 3)
	var bonus: int = _cfg_int("acceptance.marriage.relation_bonus", 25)
	_add_relation(a, b, bonus)
	var treaty: Dictionary = {"a": a, "b": b, "child_id": child_id, "since_year": year, "until_year": year + duration, "years": duration}
	_arr(_dip(), "marriages").append(treaty)
	add_support(a, _cfg_int("support.marriage", 4), "marriage")
	return treaty.duplicate(true)


## Llamado por MilitarySystem.attack_region antes de declarar guerra cuando hay
## paz forzosa: la elimina, aplica prestigio −20 al agresor `a`, relación −30,
## apoyo −10, casus belli de la víctima `b` contra `a` y evento «paz rota».
func break_peace(a: String, b: String) -> Dictionary:
	var state: GameState = _state()
	if state == null:
		return {"ok": false, "reason": "no_game"}
	if a == "" or b == "" or a == b:
		return {"ok": false, "reason": "no_peace"}
	var year: int = state.year
	var peaces: Array = _arr(_dip(), "peaces")
	var idx: int = -1
	for i in range(peaces.size()):
		var pv: Variant = peaces[i]
		if typeof(pv) != TYPE_DICTIONARY:
			continue
		var p: Dictionary = pv
		if _same_pair(str(p.get("a", "")), str(p.get("b", "")), a, b) and int(p.get("until_year", 0)) > year and bool(p.get("forced", true)):
			idx = i
			break
	if idx < 0:
		return {"ok": false, "reason": "no_peace"}
	peaces.remove_at(idx)
	var prestige_pen: int = _cfg_int("peace.break_prestige_penalty", 20)
	var relation_pen: int = _cfg_int("peace.break_relation_penalty", 30)
	var support_pen: int = _cfg_int("peace.break_support_penalty", 10)
	_change_prestige(a, -prestige_pen)
	_add_relation(a, b, -relation_pen)
	add_support(a, -support_pen, "peace_broken")
	_add_casus_belli(b, a, "peace_broken")
	var player: String = state.player_faction
	var involved: bool = a == player or b == player
	add_event("peace_broken", a, involved, {"attacker_name": state.get_faction_name(a), "victim_name": state.get_faction_name(b)})
	return {
		"ok": true,
		"reason": "ok",
		"attacker": a,
		"victim": b,
		"prestige_penalty": prestige_pen,
		"relation_penalty": relation_pen,
		"support_penalty": support_pen,
		"relation_after": get_relation(a, b),
	}


## Llamado por MilitarySystem._declare_war tras añadir la guerra: los vasallos
## del atacante y del defensor entran en la guerra (sin recursión) y el apoyo
## del jugador cambia según sea atacante (−4) o defensor (−2). Sin evento.
func on_war_declared(a: String, b: String) -> void:
	if _war_hook:
		return
	var state: GameState = _state()
	if state == null or a == "" or b == "" or a == b:
		return
	_war_hook = true
	var mil: MilitarySystem = _mil()
	if mil != null:
		for v in get_vassals(a):
			if v != b and not mil.are_at_war(v, b):
				mil._declare_war(v, b)
		for w in get_vassals(b):
			if w != a and not mil.are_at_war(a, w):
				mil._declare_war(a, w)
	var player: String = state.player_faction
	var attacker_support: int = _cfg_int("support.war_declared_attacker", -4)
	var defender_support: int = _cfg_int("support.war_declared_defender", -2)
	if player == a:
		add_support(player, attacker_support, "war_declared")
	elif player == b:
		add_support(player, defender_support, "war_declared")
	elif mil != null and is_vassal_of(player, a) and mil.are_at_war(player, b):
		add_support(player, attacker_support, "war_declared_vassal")
	elif mil != null and is_vassal_of(player, b) and mil.are_at_war(player, a):
		add_support(player, defender_support, "war_declared_vassal")
	_war_hook = false


func _faction_treasury(fid: String) -> int:
	var state: GameState = _state()
	if state == null:
		return 0
	if fid == state.player_faction:
		return state.treasury
	return int(state.get_faction(fid).get("treasury", 0))


## Tesoro de facción: jugador ⇒ state.treasury + ledger.diplomacy_gold; IA ⇒
## factions[fid].treasury (tope 0).
func _change_faction_treasury(fid: String, delta: int) -> void:
	if fid == "" or delta == 0:
		return
	var state: GameState = _state()
	if state == null:
		return
	if fid == state.player_faction:
		_add_diplomacy_gold(delta)
		return
	var faction: Dictionary = state.get_faction(fid)
	if faction.is_empty():
		return
	faction["treasury"] = maxi(0, int(faction.get("treasury", 0)) + delta)
	state.factions[fid] = faction


## Solo jugador: suma `delta` al tesoro (tope 0) y registra el importe aplicado
## en `state.economy.quarter_ledger["diplomacy_gold"]`.
func _add_diplomacy_gold(delta: int) -> void:
	if delta == 0:
		return
	var state: GameState = _state()
	if state == null:
		return
	var before: int = state.treasury
	var after: int = maxi(0, before + delta)
	state.treasury = after
	var applied: int = after - before
	var eco_v: Variant = state.get("economy")
	if typeof(eco_v) == TYPE_DICTIONARY:
		var ledger_v: Variant = (eco_v as Dictionary).get("quarter_ledger")
		if typeof(ledger_v) == TYPE_DICTIONARY:
			var ledger: Dictionary = ledger_v
			ledger["diplomacy_gold"] = int(ledger.get("diplomacy_gold", 0)) + applied


func _change_prestige(fid: String, delta: int) -> void:
	if fid == "" or delta == 0:
		return
	var state: GameState = _state()
	if state == null:
		return
	if fid == state.player_faction:
		state.prestige = maxi(0, state.prestige + delta)
		return
	var faction: Dictionary = state.get_faction(fid)
	if not faction.is_empty():
		faction["prestige"] = maxi(0, int(faction.get("prestige", 0)) + delta)
		state.factions[fid] = faction


func add_event(kind: String, faction: String, is_player: bool, vars: Dictionary = {}) -> void:
	_arr(_dip(), "quarter_events").append({
		"kind": kind,
		"faction": faction,
		"player": is_player,
		"vars": vars.duplicate(true),
	})


# ---------------------------------------------------------------------------
# Ofertas de la IA (helpers)
# ---------------------------------------------------------------------------

func _has_pending_offer(from_fid: String, to_fid: String, kind: String) -> bool:
	for ov in _list_read(_dip(), "offers"):
		if typeof(ov) != TYPE_DICTIONARY:
			continue
		var o: Dictionary = ov
		if str(o.get("from", "")) == from_fid and str(o.get("to", "")) == to_fid and str(o.get("kind", "")) == kind:
			return true
	return false


func _create_offer(from_fid: String, to_fid: String, kind: String, years: int, gold: int, year: int, quarter: int) -> Dictionary:
	var d: Dictionary = _dip()
	var counter: int = int(d.get("offer_counter", 0)) + 1
	d["offer_counter"] = counter
	var offer: Dictionary = {
		"id": "offer_%d" % counter,
		"from": from_fid,
		"to": to_fid,
		"kind": kind,
		"years": years,
		"gold_per_year": gold,
		"created_year": year,
		"created_quarter": quarter,
	}
	_arr(d, "offers").append(offer)
	return offer.duplicate(true)


## Elimina ofertas que ya no son accionables (paz/alianza/tributo caducados por
## cambios de guerra o tratados).
func _prune_offers() -> void:
	var state: GameState = _state()
	if state == null:
		return
	var d: Dictionary = _dip()
	if typeof(d.get("offers")) != TYPE_ARRAY:
		return
	var offers: Array = d["offers"]
	if offers.is_empty():
		return
	var mil: MilitarySystem = _mil()
	var kept: Array = []
	for ov in offers:
		if typeof(ov) != TYPE_DICTIONARY:
			continue
		var o: Dictionary = ov
		var kind: String = str(o.get("kind", ""))
		var from_fid: String = str(o.get("from", ""))
		var to_fid: String = str(o.get("to", ""))
		if from_fid == "" or to_fid == "" or from_fid == to_fid or not state.factions.has(from_fid) or not state.factions.has(to_fid):
			continue
		if state.is_faction_eliminated(from_fid) or state.is_faction_eliminated(to_fid):
			continue
		var stale: bool = false
		if kind == "peace":
			if mil == null or not mil.are_at_war(from_fid, to_fid):
				stale = true
		elif kind == "alliance":
			if (mil != null and mil.are_at_war(from_fid, to_fid)) or are_allied(from_fid, to_fid):
				stale = true
		elif kind == "tribute":
			if (mil != null and mil.are_at_war(from_fid, to_fid)) or _active_tribute_index(from_fid, to_fid) >= 0:
				stale = true
		if not stale:
			kept.append(ov)
	if kept.size() != offers.size():
		d["offers"] = kept


## R5 (D-097): limpieza diplomática de una facción eliminada por conquista
## total. La llama `MilitarySystem._eliminate_faction` cuando `fid` pierde su
## última región. Hace, en este orden:
##   - vasallos propios: se liberan (mode "liberar") o pasan al conquistador
##     (mode "transferir"); si `fid` era vasalla de alguien, se deshace el
##     vasallaje;
##   - elimina TODAS las alianzas, tributos, paces, matrimonios, casus belli,
##     ofertas, sobornos y relaciones en las que participe `fid`;
##   - retira gobernadores nombrados por `fid` y comandantes de sus ejércitos
##     (o de personajes suyos);
##   - registra la desaparición en `diplomacy.eliminated` (orden de caída).
## Devuelve {ok, removed:{...}, vassals_released:[], vassals_transferred:[]}.
func eliminate_faction(fid: String, conqueror: String, mode: String = "liberar", extra: Dictionary = {}) -> Dictionary:
	var state: GameState = _state()
	var out: Dictionary = {"ok": false, "removed": {}, "vassals_released": [], "vassals_transferred": []}
	if state == null or not state.has_game or fid == "" or fid == conqueror:
		return out
	if not state.factions.has(fid) or not state.factions.has(conqueror):
		return out
	if state.is_faction_eliminated(fid):
		return out
	var year: int = state.year
	var d: Dictionary = _dip()
	var removed: Dictionary = {
		"alliances": 0, "tributes": 0, "vassalages": 0, "peaces": 0, "marriages": 0,
		"casus_belli": 0, "offers": 0, "bribes": 0, "relations": 0, "governors": 0, "commanders": 0,
	}
	# --- vasallajes: liberar o transferir -----------------------------------
	var released: Array = []
	var transferred: Array = []
	var tribute_per_year: int = _cfg_int("vassal.tribute_per_year", 150)
	var kept_vas: Array = []
	for vv in _list_read(d, "vassalages"):
		if typeof(vv) != TYPE_DICTIONARY:
			continue
		var v: Dictionary = vv
		var vassal: String = str(v.get("vassal", ""))
		var lord: String = str(v.get("lord", ""))
		if vassal == fid:
			removed["vassalages"] = int(removed["vassalages"]) + 1
			continue
		if lord == fid:
			removed["vassalages"] = int(removed["vassalages"]) + 1
			if mode == "transferir" and vassal != "" and vassal != conqueror and _is_live_faction(vassal) and _is_live_faction(conqueror):
				var item: Dictionary = v.duplicate(true)
				item["lord"] = conqueror
				item["since_year"] = year
				item["tribute_per_year"] = tribute_per_year
				item["transferred_from"] = fid
				var dup: bool = false
				for kv in kept_vas:
					if typeof(kv) == TYPE_DICTIONARY and str((kv as Dictionary).get("vassal", "")) == vassal:
						dup = true
						break
				if not dup:
					kept_vas.append(item)
					if not transferred.has(vassal):
						transferred.append(vassal)
			else:
				if vassal != "" and not released.has(vassal):
					released.append(vassal)
			continue
		kept_vas.append(vv)
	d["vassalages"] = kept_vas
	released.sort()
	transferred.sort()
	# --- alianzas / paces / matrimonios (a, b) -------------------------------
	for key in ["alliances", "peaces", "marriages"]:
		var kept: Array = []
		for item in _list_read(d, key):
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var t: Dictionary = item
			var a: String = str(t.get("a", ""))
			var b: String = str(t.get("b", ""))
			if a == fid or b == fid or not _is_live_faction(a) or not _is_live_faction(b):
				removed[key] = int(removed[key]) + 1
				continue
			kept.append(item)
		d[key] = kept
	# --- tributos (from, to) -------------------------------------------------
	var kept_tr: Array = []
	for item in _list_read(d, "tributes"):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var t2: Dictionary = item
		var payer: String = str(t2.get("from", ""))
		var payee: String = str(t2.get("to", ""))
		if payer == fid or payee == fid or not _is_live_faction(payer) or not _is_live_faction(payee):
			removed["tributes"] = int(removed["tributes"]) + 1
			continue
		kept_tr.append(item)
	d["tributes"] = kept_tr
	# --- casus belli ---------------------------------------------------------
	var kept_cb: Array = []
	for item in _list_read(d, "casus_belli"):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var cb: Dictionary = item
		if str(cb.get("by", "")) == fid or str(cb.get("against", "")) == fid:
			removed["casus_belli"] = int(removed["casus_belli"]) + 1
			continue
		kept_cb.append(item)
	d["casus_belli"] = kept_cb
	# --- ofertas -------------------------------------------------------------
	var kept_off: Array = []
	for item in _list_read(d, "offers"):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var o: Dictionary = item
		if str(o.get("from", "")) == fid or str(o.get("to", "")) == fid:
			removed["offers"] = int(removed["offers"]) + 1
			continue
		kept_off.append(item)
	d["offers"] = kept_off
	# --- sobornos y relaciones (clave "a|b") ---------------------------------
	var bribes: Dictionary = _dict_read(d, "bribes")
	for pk in bribes.keys():
		var parts: PackedStringArray = str(pk).split("|")
		if parts.has(fid):
			bribes.erase(pk)
			removed["bribes"] = int(removed["bribes"]) + 1
	var relations: Dictionary = _dict_read(d, "relations")
	for rk in relations.keys():
		var parts2: PackedStringArray = str(rk).split("|")
		if parts2.has(fid):
			relations.erase(rk)
			removed["relations"] = int(removed["relations"]) + 1
	# --- gobernadores y comandantes ------------------------------------------
	var governors: Dictionary = _dict_read(d, "governors")
	for rid in governors.keys():
		var gv: Variant = governors[rid]
		if typeof(gv) == TYPE_DICTIONARY and str((gv as Dictionary).get("faction", "")) == fid:
			governors.erase(rid)
			removed["governors"] = int(removed["governors"]) + 1
	var commanders: Dictionary = _dict_read(d, "commanders")
	var mil: MilitarySystem = _mil()
	for aid in commanders.keys():
		var cid: String = str(commanders[aid])
		var drop: bool = false
		if mil != null:
			var army: Dictionary = mil.get_army(str(aid))
			if army.is_empty() or str(army.get("faction", "")) == fid:
				drop = true
		if not drop and cid != "" and not _character(fid, cid).is_empty():
			drop = true
		if drop:
			commanders.erase(aid)
			removed["commanders"] = int(removed["commanders"]) + 1
	# --- registro de la desaparición ------------------------------------------
	var elim: Array = _arr(d, "eliminated")
	var record: Dictionary = {
		"faction": fid,
		"by": conqueror,
		"year": year,
		"quarter": state.quarter,
		"turn": _turn_index(),
		"regions": state.get_owned_region_ids(conqueror).size(),
		"mode": mode,
	}
	for ek in extra.keys():
		record[str(ek)] = extra[ek]
	elim.append(record)
	out["ok"] = true
	out["removed"] = removed
	out["vassals_released"] = released
	out["vassals_transferred"] = transferred
	return out


# ---------------------------------------------------------------------------
# Resolución trimestral (apoyo, tributos, expiraciones, deriva, IA)
# ---------------------------------------------------------------------------

func on_turn_begin() -> void:
	var state: GameState = _state()
	if state == null:
		return
	var d: Dictionary = _dip()
	if d.is_empty():
		return
	d["quarter_events"] = []
	var deltas: Dictionary = _dict(d, "support_last_delta")
	var sup: Dictionary = _dict(d, "support")
	var initial: int = _cfg_int("support.initial", 50)
	for fid_var in state.factions.keys():
		var fid: String = str(fid_var)
		if not sup.has(fid):
			sup[fid] = initial
		deltas[fid] = 0
	for key in deltas.keys():
		deltas[key] = 0


## Resuelve el trimestre: (A) apoyo del jugador por batallas/capturas,
## escasez y gobernadores; (B) en Q4: tributos y vasallajes, expiraciones,
## deriva de apoyo/prestigio, IA diplomática (paz IA–IA, alianzas IA–IA,
## ofertas al jugador) y gobiernos IA. No consume RNG.
func resolve_quarter(econ_result: Dictionary = {}) -> Dictionary:
	var state: GameState = _state()
	if state == null or not state.has_game or not state.is_campaign:
		return {}
	# R5: el poder militar no cambia durante la fase diplomática; se cachea.
	_power_cache.clear()
	_power_cache_enabled = true
	var player: String = state.player_faction
	var year: int = state.year
	var quarter: int = state.quarter
	# (A) Apoyo del jugador por el trimestre.
	# Primero los eventos de familia del trimestre (peste / muerte del gobernante);
	# después batallas/capturas, escasez y gobernadores. La deriva anual (Q4) va
	# después, en el bloque (B), así que estos cambios ya la alimentan.
	_support_from_family_events()
	_support_from_battle_reports(player)
	_support_from_shortage(player, econ_result)
	_support_from_governors(player)
	var summary: Dictionary = {
		"peace_offers": 0,
		"alliance_offers": 0,
		"tribute_offers": 0,
		"ai_peaces": 0,
		"alliances": 0,
		"governors": 0,
		# R5: métricas de la IA estratégica (sobornos, tributos y vasallajes
		# IA–IA, alianzas anti-líder, comandantes, líder en prestigio).
		"bribes": 0,
		"ai_tributes": 0,
		"ai_vassals": 0,
		"coalition_alliances": 0,
		"commanders": 0,
		"prestige_leader": "",
		"exhaustion_peaces": 0,
	}
	if quarter == 4:
		_resolve_annual_tributes(player)
		_expire_treaties(player)
		_annual_support_drift_and_prestige()
		_prune_offers()
		_ai_diplomacy(player, summary, year, quarter)
		# R5: primero mandos militares (si hay personaje con más Mando que el
		# gobernante) y después gobernadores con los candidatos restantes.
		_ai_commanders(summary)
		_ai_governments(summary)
	_dip()["ai_last"] = summary.duplicate(true)
	var player_events: Array = []
	for ev in _list_read(_dip(), "quarter_events"):
		if typeof(ev) == TYPE_DICTIONARY and bool((ev as Dictionary).get("player", false)):
			player_events.append((ev as Dictionary).duplicate(true))
	_power_cache_enabled = false
	return {
		"events": player_events,
		"support": {player: get_support(player)},
		"support_delta": {player: get_support_delta(player)},
		"ai": summary.duplicate(true),
	}


## Apoyo por eventos de familia del trimestre: `FamilySystem.resolve_quarter`
## emite `plague` y `ruler_death` en `state.dynasty.quarter_events` (para todas
## las facciones) y Family NO aplica el apoyo; aquí se traducen a
## `support.plague` / `support.ruler_death` sobre la facción del evento, una vez
## por evento. No consume RNG. Los eventos de diplomacia no se miran (filtro por
## kind sobre la lista de dinastía).
func _support_from_family_events() -> void:
	var state: GameState = _state()
	if state == null:
		return
	var dyn_v: Variant = state.get("dynasty")
	if typeof(dyn_v) != TYPE_DICTIONARY:
		return
	var events_v: Variant = (dyn_v as Dictionary).get("quarter_events", [])
	if typeof(events_v) != TYPE_ARRAY:
		return
	for ev_v in (events_v as Array):
		if typeof(ev_v) != TYPE_DICTIONARY:
			continue
		var ev: Dictionary = ev_v
		var kind: String = str(ev.get("kind", ""))
		var delta: int = 0
		if kind == "plague":
			delta = _cfg_int("support.plague", -6)
		elif kind == "ruler_death":
			delta = _cfg_int("support.ruler_death", -5)
		else:
			continue
		var fid: String = str(ev.get("faction", ""))
		if fid == "" or not state.factions.has(fid):
			continue
		add_support(fid, delta, kind)


func _support_from_battle_reports(player: String) -> void:
	var state: GameState = _state()
	if state == null:
		return
	var mil_v: Variant = state.get("military")
	if typeof(mil_v) != TYPE_DICTIONARY:
		return
	var reports_v: Variant = (mil_v as Dictionary).get("quarter_reports", [])
	if typeof(reports_v) != TYPE_ARRAY:
		return
	for rv in (reports_v as Array):
		if typeof(rv) != TYPE_DICTIONARY:
			continue
		var r: Dictionary = rv
		var attacker: String = str(r.get("attacker", ""))
		var defender: String = str(r.get("defender", ""))
		if attacker != player and defender != player:
			continue
		var attacker_won: bool = bool(r.get("attacker_won", false))
		var player_won: bool = attacker_won if attacker == player else not attacker_won
		if player_won:
			add_support(player, _cfg_int("support.battle_won", 3), "battle_won")
		else:
			add_support(player, _cfg_int("support.battle_lost", -4), "battle_lost")
		if bool(r.get("region_captured", false)):
			if attacker == player:
				add_support(player, _cfg_int("support.region_captured", 5), "region_captured")
			elif defender == player:
				add_support(player, _cfg_int("support.region_lost", -6), "region_lost")


func _support_from_shortage(player: String, econ_result: Dictionary) -> void:
	var events_v: Variant = econ_result.get("events", [])
	if typeof(events_v) != TYPE_ARRAY:
		return
	for ev in (events_v as Array):
		if typeof(ev) == TYPE_DICTIONARY and str((ev as Dictionary).get("id", "")) == "escasez":
			add_support(player, _cfg_int("support.shortage", -5), "shortage")
			return


func _support_from_governors(player: String) -> void:
	var per: int = _cfg_int("governor.support_per_region_per_quarter", 1)
	var cap: int = _cfg_int("governor.support_cap_per_quarter", 3)
	if per <= 0 or cap <= 0:
		return
	var valid: int = 0
	for rid_var in get_governed_regions(player):
		var rid: String = str(rid_var)
		# R4 (AG-4 m-4): solo cuentan gobernadores efectivos (región propia o de
		# vasallo y personaje vivo); el bonus ya codifica esa validez.
		if get_governor_bonus(rid) <= 0.0:
			continue
		valid += 1
	var gain: int = mini(cap, valid * per)
	if gain > 0:
		add_support(player, gain, "governed_regions")


## Pago de un tributo o de un vasallaje anual. `years_left` solo se informa
## para tributos (0 en vasallajes). Impago (total o parcial): se transfiere lo
## que haya, relación −missed_relation_penalty, casus belli del acreedor contra
## el deudor y evento `tribute_default` si participa el jugador.
func _pay_tribute(payer: String, payee: String, gold: int, is_vassal: bool, player: String, years_left: int) -> void:
	var state: GameState = _state()
	if state == null:
		return
	var payer_name: String = state.get_faction_name(payer)
	var payee_name: String = state.get_faction_name(payee)
	var amount: int = maxi(0, gold)
	var available: int = maxi(0, _faction_treasury(payer))
	var paid: int = mini(amount, available)
	var involved: bool = payer == player or payee == player
	var other_name: String = ""
	if payer == player:
		other_name = payee_name
	elif payee == player:
		other_name = payer_name
	var role: String = ""
	if is_vassal:
		role = "lord" if payee == player else "vassal"
	if paid > 0:
		_change_faction_treasury(payer, -paid)
		_change_faction_treasury(payee, paid)
	if paid < amount:
		var penalty: int = int(_cfg("tribute.missed_relation_penalty", _cfg("casus_belli.tribute_default.relation_penalty", -15)))
		_add_relation(payer, payee, penalty)
		_add_casus_belli(payee, payer, "tribute_default")
		if involved:
			add_event("tribute_default", player, true, {"from_name": payer_name, "to_name": payee_name, "gold": amount, "paid": paid, "other_name": other_name, "years": years_left, "role": role})
		return
	add_support(payer, _cfg_int("tribute.support_paid", -1), "tribute_paid")
	add_support(payee, _cfg_int("tribute.support_received", 1), "tribute_received")
	if not involved:
		return
	var vars: Dictionary = {"from_name": payer_name, "to_name": payee_name, "gold": amount, "other_name": other_name, "years": years_left, "role": role}
	if is_vassal:
		add_event("vassal_tribute", player, true, vars)
	elif player == payer:
		add_event("tribute_paid", player, true, vars)
	elif player == payee:
		add_event("tribute_received", player, true, vars)


func _resolve_annual_tributes(player: String) -> void:
	var state: GameState = _state()
	if state == null:
		return
	var year: int = state.year
	var d: Dictionary = _dip()
	for tv in _arr(d, "tributes"):
		if typeof(tv) != TYPE_DICTIONARY:
			continue
		var t: Dictionary = tv
		if int(t.get("until_year", 0)) <= year:
			continue
		var payer: String = str(t.get("from", ""))
		var payee: String = str(t.get("to", ""))
		if payer == "" or payee == "" or payer == payee:
			continue
		if not state.factions.has(payer) or not state.factions.has(payee):
			continue
		_pay_tribute(payer, payee, int(t.get("gold_per_year", 0)), false, player, maxi(0, int(t.get("until_year", year)) - year))
	for vv in _arr(d, "vassalages"):
		if typeof(vv) != TYPE_DICTIONARY:
			continue
		var v: Dictionary = vv
		var vassal: String = str(v.get("vassal", ""))
		var lord: String = str(v.get("lord", ""))
		if vassal == "" or lord == "" or vassal == lord:
			continue
		if not state.factions.has(vassal) or not state.factions.has(lord):
			continue
		_pay_tribute(vassal, lord, int(v.get("tribute_per_year", 0)), true, player, 0)


func _expire_event(a: String, b: String, kind: String, player: String, years: int) -> void:
	if a != player and b != player:
		return
	var other: String = b if a == player else a
	add_event("treaty_expired", player, true, {"kind": kind, "other_name": _faction_name(other), "years": years})


## Expira (al cierre del año) todo tratado con until_year <= año+1: alianzas,
## tributos, paces y bodas (estas revierten −relation_bonus de relación).
func _expire_treaties(player: String) -> void:
	var state: GameState = _state()
	if state == null:
		return
	var year: int = state.year
	var limit: int = year + 1
	var d: Dictionary = _dip()
	# Alianzas.
	var kept: Array = []
	for av in _arr(d, "alliances"):
		if typeof(av) != TYPE_DICTIONARY:
			continue
		var t: Dictionary = av
		if int(t.get("until_year", 0)) > limit:
			kept.append(av)
			continue
		_expire_event(str(t.get("a", "")), str(t.get("b", "")), "alliance", player, int(t.get("years", 0)))
	d["alliances"] = kept
	# Tributos.
	kept = []
	for tv in _arr(d, "tributes"):
		if typeof(tv) != TYPE_DICTIONARY:
			continue
		var t: Dictionary = tv
		if int(t.get("until_year", 0)) > limit:
			kept.append(tv)
			continue
		var payer: String = str(t.get("from", ""))
		var payee: String = str(t.get("to", ""))
		_expire_event(payer, payee, "tribute", player, int(t.get("years", 0)))
	d["tributes"] = kept
	# Paces forzosas.
	kept = []
	for pv in _arr(d, "peaces"):
		if typeof(pv) != TYPE_DICTIONARY:
			continue
		var t: Dictionary = pv
		if int(t.get("until_year", 0)) > limit:
			kept.append(pv)
			continue
		_expire_event(str(t.get("a", "")), str(t.get("b", "")), "peace", player, int(t.get("years", 0)))
	d["peaces"] = kept
	# Enlaces dinásticos: al expirar se revierte la bonificación de relación.
	kept = []
	var bonus: int = _cfg_int("acceptance.marriage.relation_bonus", 25)
	for mv in _arr(d, "marriages"):
		if typeof(mv) != TYPE_DICTIONARY:
			continue
		var t: Dictionary = mv
		if int(t.get("until_year", 0)) > limit:
			kept.append(mv)
			continue
		var a: String = str(t.get("a", ""))
		var b: String = str(t.get("b", ""))
		if a != "" and b != "" and a != b:
			_add_relation(a, b, -bonus)
		_expire_event(a, b, "marriage", player, int(t.get("years", 0)))
	d["marriages"] = kept


## Deriva anual del apoyo hacia 50 (±annual_drift) y +high_annual_prestige para
## quien supere high_threshold (evaluado antes de la deriva).
func _annual_support_drift_and_prestige() -> void:
	var state: GameState = _state()
	if state == null:
		return
	var fids: Array = state.factions.keys()
	fids.sort()
	var high: int = _cfg_int("support.high_threshold", 75)
	var high_prestige: int = _cfg_int("support.high_annual_prestige", 3)
	var drift: int = _cfg_int("support.annual_drift", 1)
	var neutral: int = _cfg_int("support.initial", 50)
	for fid_var in fids:
		var fid: String = str(fid_var)
		var value: int = get_support(fid)
		if value > high and high_prestige != 0:
			_change_prestige(fid, high_prestige)
		if drift > 0:
			if value < neutral:
				add_support(fid, mini(drift, neutral - value), "drift")
			elif value > neutral:
				add_support(fid, -mini(drift, value - neutral), "drift")


## IA diplomática de cierre de año: (5a) paz IA–IA, (5b) alianzas IA–IA,
## (5c) ofertas al jugador. Determinista, sin RNG.
## R5: ¿participa `fid` en la IA diplomática? En partida normal solo las
## facciones no jugadoras; con `State.ai_only` también la del jugador.
func _ai_is_diplomacy_faction(fid: String, include_player: bool, player: String) -> bool:
	if fid == "":
		return false
	if fid == player and not include_player:
		return false
	var state: GameState = _state()
	if state == null or not state.is_faction_active(fid):
		return false
	return true


## R5: soborno de la IA a otra facción. Mismo coste y rendimiento decreciente
## que el soborno del jugador (`bribe.cost_gold`, `bribe.base_relation_gain`,
## `bribe.diminishing`), pero la IA paga solo oro (la IA no usa PG en ninguna
## de sus acciones, igual que en R3/R4). Devuelve la relación ganada (0 si no
## se pudo pagar).
func _ai_bribe(fid: String, target: String, cost: int) -> int:
	var state: GameState = _state()
	if state == null or fid == "" or target == "" or fid == target:
		return 0
	if _faction_treasury(fid) < cost:
		return 0
	var pair: String = _pair_key(fid, target)
	var bribes: Dictionary = _dict(_dip(), "bribes")
	var count: int = 0
	var rec_v: Variant = bribes.get(pair, null)
	if typeof(rec_v) == TYPE_DICTIONARY and int((rec_v as Dictionary).get("year", -1)) == state.year:
		count = int((rec_v as Dictionary).get("count", 0))
	var base_gain: float = float(_cfg_int("bribe.base_relation_gain", 20))
	var diminishing: float = _cfg_float("bribe.diminishing", 0.5)
	var min_gain: int = _cfg_int("bribe.min_gain", 1)
	var gain: int = maxi(min_gain, int(round(base_gain * pow(diminishing, float(count)))))
	bribes[pair] = {"year": state.year, "count": count + 1}
	_add_relation(fid, target, gain)
	_change_faction_treasury(fid, -cost)
	return gain


## R5: construcción anual de relaciones. Cada facción IA independiente gasta
## oro en agasajar/sobornar a sus socios potenciales (hasta `max_bribes_per_year`
## por año) hasta llevar la relación a `bribe_target_relation`. Evita al líder
## en prestigio (así se preparan las alianzas anti-líder). Determinista.
func _ai_improve_relations(fids: Array, include_player: bool, player: String, summary: Dictionary, leader: String) -> void:
	var cost: int = _cfg_int("ai.bribe_cost", _cfg_int("bribe.cost_gold", 200))
	var reserve: int = _cfg_int("ai.bribe_reserve", 1200)
	var target_rel: int = _cfg_int("ai.bribe_target_relation", 35)
	var max_bribes: int = _cfg_int("ai.max_bribes_per_year", 1)
	if max_bribes <= 0 or cost <= 0:
		return
	for fv in fids:
		var fid: String = str(fv)
		if not _ai_is_diplomacy_faction(fid, include_player, player):
			continue
		if get_liege(fid) != "":
			continue
		var count: int = 0
		while count < max_bribes:
			if _faction_treasury(fid) < reserve + cost:
				break
			var best: String = ""
			var best_score: float = -9999.0
			for ov in fids:
				var other: String = str(ov)
				if other == fid or not _ai_is_diplomacy_faction(other, include_player, player):
					continue
				if get_liege(other) != "":
					continue
				if _mil().are_at_war(fid, other) or are_allied(fid, other):
					continue
				if get_liege(fid) == other or is_vassal_of(other, fid):
					continue
				var rel: int = get_relation(fid, other)
				if rel >= target_rel:
					continue
				var score: float = float(rel)
				if other == leader:
					score -= 30.0
				# Preferir socios del mismo vecindario (frontera) sin alejarse del
				# criterio de relación: desempate determinista por id.
				if score > best_score or (score == best_score and (best == "" or other < best)):
					best_score = score
					best = other
			if best == "":
				break
			var gain: int = _ai_bribe(fid, best, cost)
			if gain <= 0:
				break
			summary["bribes"] = int(summary.get("bribes", 0)) + 1
			count += 1


## R5: tratados de tributo IA–IA. Una facción independiente más débil que otra
## (en poder militar) y con relación suficiente ofrece tributo anual por
## `ai_tribute_years`; se exige `evaluate_tribute` (misma aceptación que el
## jugador). Como máximo un tributo pagado por facción y año.
func _ai_tributes(fids: Array, include_player: bool, player: String, year: int, summary: Dictionary) -> void:
	var gold: int = _cfg_int("ai.ai_tribute_gold", _cfg_int("ai.tribute_offer_gold", 150))
	var years: int = maxi(1, _cfg_int("ai.ai_tribute_years", _cfg_int("alliance.default_years", 3)))
	var reserve: int = _cfg_int("ai.tribute_reserve", 1500)
	var rel_min: int = _cfg_int("ai.ai_tribute_relation", 0)
	for fv in fids:
		var fid: String = str(fv)
		if not _ai_is_diplomacy_faction(fid, include_player, player):
			continue
		if get_liege(fid) != "":
			continue
		var already_pays: bool = false
		for tv in get_tributes(fid):
			if str((tv as Dictionary).get("direction", "")) == "out":
				already_pays = true
				break
		if already_pays:
			continue
		if _faction_treasury(fid) < reserve:
			continue
		var pf: float = float(get_power(fid))
		var best: String = ""
		var best_power: float = -1.0
		for ov in fids:
			var other: String = str(ov)
			if other == fid or not _ai_is_diplomacy_faction(other, include_player, player):
				continue
			if get_liege(other) != "":
				continue
			if _mil().are_at_war(fid, other) or are_allied(fid, other):
				continue
			if get_liege(fid) == other or is_vassal_of(other, fid):
				continue
			if get_relation(fid, other) < rel_min:
				continue
			var pw: float = float(get_power(other))
			if pw <= pf:
				continue
			if pw > best_power:
				best_power = pw
				best = other
		if best == "":
			continue
		var ev: Dictionary = evaluate_tribute(fid, best, gold, years)
		if not bool(ev.get("ok", false)):
			continue
		var treaty: Dictionary = {"from": fid, "to": best, "gold_per_year": gold, "since_year": year, "until_year": year + years, "years": years}
		_arr(_dip(), "tributes").append(treaty)
		_add_relation(fid, best, _cfg_int("tribute.relation_gain", 5))
		summary["ai_tributes"] = int(summary.get("ai_tributes", 0)) + 1


## R5: vasallajes IA–IA. Una facción independiente sin vasallos propios puede
## ofrecerse como vasalla de una potencia mucho mayor (evaluate_vassalage exige
## poder ≥ 2× y relación suficiente), con la misma aceptación que el jugador.
func _ai_vassalages(fids: Array, include_player: bool, player: String, year: int, summary: Dictionary) -> void:
	var min_rel: int = _cfg_int("ai.vassal_relation", 25)
	for fv in fids:
		var fid: String = str(fv)
		if not _ai_is_diplomacy_faction(fid, include_player, player):
			continue
		if get_liege(fid) != "" or not get_vassals(fid).is_empty():
			continue
		var pf: float = float(get_power(fid))
		if pf <= 0.0:
			continue
		var best: String = ""
		var best_power: float = -1.0
		for ov in fids:
			var other: String = str(ov)
			if other == fid or not _ai_is_diplomacy_faction(other, include_player, player):
				continue
			if get_liege(other) != "":
				continue
			if _mil().are_at_war(fid, other) or are_allied(fid, other):
				continue
			if is_vassal_of(other, fid):
				continue
			if get_relation(fid, other) < min_rel:
				continue
			var pw: float = float(get_power(other))
			if pw <= best_power:
				continue
			var ev: Dictionary = evaluate_vassalage(fid, other)
			if not bool(ev.get("ok", false)):
				continue
			best_power = pw
			best = other
		if best == "":
			continue
		var entry: Dictionary = {"vassal": fid, "lord": best, "since_year": year, "tribute_per_year": _cfg_int("vassal.tribute_per_year", 150)}
		_arr(_dip(), "vassalages").append(entry)
		add_support(fid, _cfg_int("vassal.support_vassal", _cfg_int("support.vassal_vassal", -5)), "vassal")
		add_support(best, _cfg_int("vassal.support_lord", _cfg_int("support.vassal_lord", 2)), "vassal")
		summary["ai_vassals"] = int(summary.get("ai_vassals", 0)) + 1


## IA diplomática de cierre de año (R4 + R5). Determinista, sin RNG.
##   (0) construcción de relaciones con oro (sobornos IA);
##   (1) paz IA–IA (guerra larga o ratio adverso; evaluate_peace en ambos sentidos);
##   (2) alianzas anti-líder en prestigio (nunca con el líder; evaluate_alliance
##       en ambos sentidos y relación ≥ ai.coalition_relation);
##   (3) tributos IA–IA;
##   (4) vasallajes IA–IA;
##   (5) ofertas al jugador (solo en partida normal).
## Con `State.ai_only` la facción del jugador entra como una IA más y no se
## generan ofertas al jugador.
func _ai_diplomacy(player: String, summary: Dictionary, year: int, quarter: int) -> void:
	var state: GameState = _state()
	var mil: MilitarySystem = _mil()
	if state == null or mil == null:
		return
	var include_player: bool = bool(state.get("ai_only"))
	var fids: Array = state.get_active_faction_ids()
	# Líder en prestigio (empate: id alfabético menor).
	var leader: String = ""
	var leader_prestige: int = -1
	for fv in fids:
		var fid: String = str(fv)
		if not _ai_is_diplomacy_faction(fid, include_player, player):
			continue
		var p: int = int(state.get_faction(fid).get("prestige", 0))
		if p > leader_prestige or (p == leader_prestige and (leader == "" or fid < leader)):
			leader_prestige = p
			leader = fid
	summary["prestige_leader"] = leader
	# (0) Relaciones: sobornos/agasajos con oro.
	_ai_improve_relations(fids, include_player, player, summary, leader)
	# (1) Paz IA–IA.
	var ai_peace_min: int = _cfg_int("ai.ai_peace_min_quarters", 2)
	var ai_peace_ratio: float = _cfg_float("ai.ai_peace_power_ratio", 0.8)
	var ai_peace_max: int = _cfg_int("ai.ai_peace_max_quarters", 8)
	for wv in mil.get_wars(""):
		if typeof(wv) != TYPE_DICTIONARY:
			continue
		var w: Dictionary = wv
		var a: String = str(w.get("a", ""))
		var b: String = str(w.get("b", ""))
		if a == "" or b == "" or a == b:
			continue
		if not include_player and (a == player or b == player):
			continue
		if not state.is_faction_active(a) or not state.is_faction_active(b):
			continue
		if not mil.are_at_war(a, b):
			continue
		var wq: int = get_war_quarters(a, b)
		if wq < ai_peace_min:
			continue
		# R5: paz blanca por agotamiento. Si la guerra lleva demasiado tiempo
		# sin resolverse (p. ej. ambos bandos agotados o sin ventaja), la IA
		# cesa las hostilidades al cierre del año (decisión estratégica de la
		# IA; el jugador conserva propose_peace con evaluate_peace).
		if wq >= _cfg_int("ai.ai_peace_exhaustion_quarters", 12):
			_sign_peace(a, b, wq, 0)
			summary["ai_peaces"] = int(summary.get("ai_peaces", 0)) + 1
			summary["exhaustion_peaces"] = int(summary.get("exhaustion_peaces", 0)) + 1
			continue
		var pa: float = float(get_power(a))
		var pb: float = float(get_power(b))
		var stronger: String = a if pa >= pb else b
		var weaker: String = b if stronger == a else a
		var ratio: float = minf(pa, pb) / maxf(1.0, maxf(pa, pb))
		if ratio > ai_peace_ratio and wq < ai_peace_max:
			continue
		var ev_prop: Dictionary = evaluate_peace(stronger, weaker)
		if not bool(ev_prop.get("ok", false)):
			continue
		var ev_acc: Dictionary = evaluate_peace(weaker, stronger)
		if not bool(ev_acc.get("ok", false)):
			continue
		_sign_peace(a, b, wq, int(ev_prop.get("score", 0)))
		summary["ai_peaces"] = int(summary.get("ai_peaces", 0)) + 1
	# (2) Alianzas anti-líder: los no-líderes se alían entre sí; nunca con el líder.
	var default_years: int = _cfg_int("alliance.default_years", 3)
	var coalition_relation: int = _cfg_int("ai.coalition_relation", 15)
	var max_alliances: int = _cfg_int("ai.max_alliances_per_faction", 2)
	for i in range(fids.size()):
		for j in range(i + 1, fids.size()):
			var ai: String = str(fids[i])
			var aj: String = str(fids[j])
			if not _ai_is_diplomacy_faction(ai, include_player, player) or not _ai_is_diplomacy_faction(aj, include_player, player):
				continue
			if ai == leader or aj == leader:
				continue
			if mil.are_at_war(ai, aj):
				continue
			if are_allied(ai, aj):
				continue
			if is_vassal_of(ai, aj) or is_vassal_of(aj, ai):
				continue
			if get_liege(ai) != "" or get_liege(aj) != "":
				continue
			# R5: bloques pequeños (máx. N alianzas activas por facción); evita
			# que todo el mapa acabe aliado entre sí y desaparezcan las guerras.
			if get_alliances(ai).size() >= max_alliances or get_alliances(aj).size() >= max_alliances:
				continue
			var rel: int = get_relation(ai, aj)
			if rel < coalition_relation:
				continue
			var ev1: Dictionary = evaluate_alliance(ai, aj, default_years)
			if not bool(ev1.get("ok", false)):
				continue
			var ev2: Dictionary = evaluate_alliance(aj, ai, default_years)
			if not bool(ev2.get("ok", false)):
				continue
			var treaty: Dictionary = {"a": ai, "b": aj, "since_year": year, "until_year": year + default_years, "years": default_years}
			_arr(_dip(), "alliances").append(treaty)
			_add_relation(ai, aj, _cfg_int("alliance.relation_gain", 5))
			var sup: int = _cfg_int("alliance.support", _cfg_int("support.alliance", 3))
			add_support(ai, sup, "alliance_ai")
			add_support(aj, sup, "alliance_ai")
			summary["alliances"] = int(summary.get("alliances", 0)) + 1
			summary["coalition_alliances"] = int(summary.get("coalition_alliances", 0)) + 1
	# (3) Tributos IA–IA.
	_ai_tributes(fids, include_player, player, year, summary)
	# (4) Vasallajes IA–IA.
	_ai_vassalages(fids, include_player, player, year, summary)
	# (5) Ofertas al jugador (solo partida normal).
	if not include_player:
		_ai_offers_to_player(player, mil, year, quarter, summary)


func _ai_offers_to_player(player: String, mil: MilitarySystem, year: int, quarter: int, summary: Dictionary) -> void:
	var state: GameState = _state()
	if state == null or mil == null:
		return
	# R5: en modo sin jugador no hay ofertas al jugador.
	if bool(state.get("ai_only")):
		return
	var peace_min: int = _cfg_int("ai.peace_min_quarters", 4)
	var peace_ratio: float = _cfg_float("ai.peace_power_ratio", 0.9)
	var peace_max: int = _cfg_int("ai.peace_max_quarters", 6)
	var alliance_relation: int = _cfg_int("ai.alliance_relation", 45)
	var tribute_relation: int = _cfg_int("ai.tribute_relation", 20)
	var tribute_gold: int = _cfg_int("ai.tribute_offer_gold", 150)
	var default_years: int = _cfg_int("alliance.default_years", 3)
	# (i) Ofertas de paz: IA agotada (ratio bajo) o guerra larga.
	for wv in mil.get_wars(player):
		if typeof(wv) != TYPE_DICTIONARY:
			continue
		var w: Dictionary = wv
		var wa: String = str(w.get("a", ""))
		var wb: String = str(w.get("b", ""))
		if wa == "" or wb == "" or wa == wb:
			continue
		var other: String = wb if wa == player else wa
		if other == player or not state.factions.has(other) or not mil.are_at_war(other, player):
			continue
		if not state.is_faction_active(other):
			continue
		var wq: int = get_war_quarters(other, player)
		if wq < peace_min:
			continue
		var ratio: float = float(get_power(other)) / maxf(1.0, float(get_power(player)))
		if ratio > peace_ratio and wq < peace_max:
			continue
		if _has_pending_offer(other, player, "peace"):
			continue
		_create_offer(other, player, "peace", 0, 0, year, quarter)
		add_event("peace_offer", player, true, {"from_name": state.get_faction_name(other)})
		summary["peace_offers"] = int(summary.get("peace_offers", 0)) + 1
	# (ii)/(iii) Ofertas de alianza y de tributo (solo IA no agresivas, en paz y
	# sin alianza con el jugador).
	var fids: Array = state.get_active_faction_ids()
	for fid_var in fids:
		var ai: String = str(fid_var)
		if ai == player:
			continue
		if _posture_of(ai) == "agresiva":
			continue
		if mil.are_at_war(ai, player):
			continue
		if are_allied(ai, player):
			continue
		var rel: int = get_relation(ai, player)
		if rel >= alliance_relation:
			if _has_pending_offer(ai, player, "alliance"):
				continue
			_create_offer(ai, player, "alliance", default_years, 0, year, quarter)
			add_event("alliance_offer", player, true, {"from_name": state.get_faction_name(ai), "years": default_years})
			summary["alliance_offers"] = int(summary.get("alliance_offers", 0)) + 1
		elif rel >= tribute_relation:
			if _has_pending_offer(ai, player, "tribute"):
				continue
			_create_offer(ai, player, "tribute", default_years, tribute_gold, year, quarter)
			add_event("tribute_offer", player, true, {"from_name": state.get_faction_name(ai), "gold": tribute_gold, "years": default_years})
			summary["tribute_offers"] = int(summary.get("tribute_offers", 0)) + 1


## R5: nombramientos militares básicos de la IA: cada facción asigna hasta
## `ai.commanders_per_faction` comandantes a sus ejércitos sin mando, eligiendo
## al personaje disponible con mayor Mando SOLO si supera al del gobernante
## (un comandante peor no aportaría factor de mando). Sin PG, como el resto de
## la IA; determinista (empates por id).
func _ai_commanders(summary: Dictionary) -> void:
	var state: GameState = _state()
	var mil: MilitarySystem = _mil()
	if state == null or mil == null:
		return
	var include_player: bool = bool(state.get("ai_only"))
	var player: String = state.player_faction
	var limit: int = _cfg_int("ai.commanders_per_faction", 2)
	if limit <= 0:
		return
	var commanders: Dictionary = _dict(_dip(), "commanders")
	var fids: Array = state.factions.keys()
	fids.sort()
	for fv in fids:
		var fid: String = str(fv)
		if not _ai_is_diplomacy_faction(fid, include_player, player):
			continue
		if state.is_faction_eliminated(fid):
			continue
		if get_liege(fid) != "":
			continue
		var ruler_cmd: int = mil.get_commander_command(fid)
		var armies: Array = mil.get_armies(fid)
		armies.sort_custom(func(x: Variant, y: Variant) -> bool: return str((x as Dictionary).get("id", "")) < str((y as Dictionary).get("id", "")))
		var assigned: int = 0
		for av in armies:
			if assigned >= limit:
				break
			var aid: String = str((av as Dictionary).get("id", ""))
			if aid == "":
				continue
			if commanders.has(aid) and str(commanders[aid]) != "":
				continue
			var best: Dictionary = {}
			for cv in get_commander_candidates(fid):
				if typeof(cv) != TYPE_DICTIONARY:
					continue
				var ch: Dictionary = cv
				if int(ch.get("command", 0)) <= ruler_cmd:
					continue
				if best.is_empty() or int(ch.get("command", 0)) > int(best.get("command", 0)) or (int(ch.get("command", 0)) == int(best.get("command", 0)) and str(ch.get("id", "")) < str(best.get("id", ""))):
					best = ch
			if best.is_empty():
				break
			commanders[aid] = str(best.get("id", ""))
			assigned += 1
			summary["commanders"] = int(summary.get("commanders", 0)) + 1


func _ai_governments(summary: Dictionary) -> void:
	var state: GameState = _state()
	var fam: Node = _family()
	if state == null or fam == null:
		return
	var player: String = state.player_faction
	var include_player: bool = bool(state.get("ai_only"))
	var limit: int = _cfg_int("ai.governors_per_faction", 2)
	if limit <= 0:
		return
	# R5: facciones existentes no eliminadas (un señor sin regiones propias
	# —p. ej. fixture O-1 de R4— sigue pudiendo nombrar gobernador en las
	# regiones de su vasallo); con `ai_only` también la del jugador.
	var fids: Array = state.factions.keys()
	fids.sort()
	var governors: Dictionary = _dict(_dip(), "governors")
	for fid_var in fids:
		var fid: String = str(fid_var)
		if fid == player and not include_player:
			continue
		if state.is_faction_eliminated(fid):
			continue
		var guard: int = 0
		while guard < limit + 2:
			guard += 1
			# Cuenta solo gobernadores vivos (un slot con personaje muerto puede reasignarse).
			var current: int = 0
			for rid_var2 in get_governed_regions(fid):
				# R4 (AG-4 m-4): solo plazas efectivas (región propia o de vasallo).
				if get_governor_bonus(str(rid_var2)) > 0.0:
					current += 1
			if current >= limit:
				break
			var cands: Array = _assignable_characters(fid)
			if cands.is_empty():
				break
			var best_ch: Dictionary = {}
			for cv in cands:
				if typeof(cv) != TYPE_DICTIONARY:
					continue
				var ch: Dictionary = cv
				if best_ch.is_empty():
					best_ch = ch
					continue
				var v_ch: int = int(ch.get("vigor", 0))
				var v_best: int = int(best_ch.get("vigor", 0))
				if v_ch > v_best or (v_ch == v_best and str(ch.get("id", "")) < str(best_ch.get("id", ""))):
					best_ch = ch
			var best_rid: String = ""
			var best_wealth: int = -1
			# Regiones propias + regiones de los vasallos del señor (el señor puede
			# nombrar gobernador en regiones de su vasallo; §1.3 / D-095).
			var region_ids: Array = state.get_owned_region_ids(fid)
			for vassal_id in get_vassals(fid):
				for vrid in state.get_owned_region_ids(vassal_id):
					if not region_ids.has(vrid):
						region_ids.append(vrid)
			region_ids.sort()
			for rid_var in region_ids:
				var rid: String = str(rid_var)
				if governors.has(rid):
					var gv3: Variant = governors[rid]
					var alive_gov: bool = false
					if typeof(gv3) == TYPE_DICTIONARY:
						var gch3: Dictionary = _character(fid, str((gv3 as Dictionary).get("character", "")))
						alive_gov = not gch3.is_empty() and bool(gch3.get("alive", true))
					if alive_gov:
						continue
				var w: int = int(state.get_region(rid).get("base_wealth", 0))
				if best_rid == "" or w > best_wealth:
					best_rid = rid
					best_wealth = w
			if best_ch.is_empty() or best_rid == "":
				break
			var cid: String = str(best_ch.get("id", ""))
			if cid == "":
				break
			governors[best_rid] = {"faction": fid, "character": cid}
			add_support(fid, _cfg_int("governor.support_on_assign", 1), "governor_ai")
			summary["governors"] = int(summary.get("governors", 0)) + 1


# ---------------------------------------------------------------------------
# Paz: firma (elimina guerras casa–casa y registra paz forzosa)
# ---------------------------------------------------------------------------

## Firma la paz entre las casas de `a` y `b` ({a + sus vasallos} × {b + sus
## vasallos}): elimina sus guerras de state.military.wars, añade la paz forzosa
## (forced_years), +support_signed a ambos, evento «peace» si participa el
## jugador y limpia ofertas de paz entre ambos. Devuelve {peace}.
func _sign_peace(a: String, b: String, war_quarters: int, score: int = 0) -> Dictionary:
	var state: GameState = _state()
	if state == null or a == "" or b == "" or a == b:
		return {}
	var year: int = state.year
	var forced_years: int = _cfg_int("peace.forced_years", 5)
	var side_a: Array = [a]
	for v in get_vassals(a):
		if not side_a.has(v):
			side_a.append(v)
	var side_b: Array = [b]
	for w in get_vassals(b):
		if not side_b.has(w):
			side_b.append(w)
	# Eliminar las guerras entre ambas casas (state.military.wars).
	var mil_v: Variant = state.get("military")
	if typeof(mil_v) == TYPE_DICTIONARY:
		var m: Dictionary = mil_v
		var wars_v: Variant = m.get("wars", [])
		if typeof(wars_v) == TYPE_ARRAY:
			var kept: Array = []
			for wv in (wars_v as Array):
				if typeof(wv) != TYPE_DICTIONARY:
					kept.append(wv)
					continue
				var w: Dictionary = wv
				var wa: String = str(w.get("a", ""))
				var wb: String = str(w.get("b", ""))
				if (side_a.has(wa) and side_b.has(wb)) or (side_a.has(wb) and side_b.has(wa)):
					continue
				kept.append(wv)
			m["wars"] = kept
	# Registrar la paz forzosa para el par (a, b) y para todos los pares cruzados
	# de cada casa con sus vasallos (R4, AG-4 m-5): así un vasallo no puede
	# reabrir la guerra amparándose en que la paz solo cubría a los señores.
	var d: Dictionary = _dip()
	var peaces: Array = _arr(d, "peaces")
	var pairs: Array = []
	for xv in side_a:
		for yv in side_b:
			var px: String = str(xv)
			var py: String = str(yv)
			if px == "" or py == "" or px == py:
				continue
			var dup: bool = false
			for pv in pairs:
				if (str(pv[0]) == px and str(pv[1]) == py) or (str(pv[0]) == py and str(pv[1]) == px):
					dup = true
					break
			if not dup:
				pairs.append([px, py])
	var peace: Dictionary = {}
	for pv2 in pairs:
		var qx: String = str(pv2[0])
		var qy: String = str(pv2[1])
		var idx: int = _find_pair_index(peaces, qx, qy, false, 0)
		while idx >= 0:
			peaces.remove_at(idx)
			idx = _find_pair_index(peaces, qx, qy, false, 0)
		var item: Dictionary = {
			"a": qx,
			"b": qy,
			"since_year": year,
			"until_year": year + forced_years,
			"years": forced_years,
			"forced": true,
			"war_quarters": war_quarters,
		}
		peaces.append(item)
		if qx == a and qy == b:
			peace = item
	var signed_support: int = _cfg_int("peace.support_signed", 5)
	add_support(a, signed_support, "peace_signed")
	add_support(b, signed_support, "peace_signed")
	var player: String = state.player_faction
	if a == player or b == player:
		var a_name: String = state.get_faction_name(a)
		var b_name: String = state.get_faction_name(b)
		add_event("peace", player, true, {
			"a_name": a_name,
			"b_name": b_name,
			"target_name": a_name if player == b else b_name,
			"years": forced_years,
			"war_quarters": war_quarters,
			"score": score,
		})
	_prune_offers()
	return {"peace": peace.duplicate(true)}


# ---------------------------------------------------------------------------
# Boletín
# ---------------------------------------------------------------------------

## Líneas del boletín: support_line (siempre en campaña), actions (órdenes),
## events (resto) y annual (línea anual de apoyo + resumen anual por evento
## del jugador). Solo eventos con player=true; events_count = nº de eventos.
func build_bulletin_lines() -> Dictionary:
	var out: Dictionary = {"support_line": "", "actions": [], "events": [], "annual": [], "events_count": 0}
	var state: GameState = _state()
	if state == null or not state.has_game or not state.is_campaign:
		return out
	var player: String = state.player_faction
	var value: int = get_support(player)
	var delta: int = get_support_delta(player)
	out["support_line"] = text("diplomacy.support.line", {
		"value": value,
		"sign": "−" if delta < 0 else "+",
		"delta": absi(delta),
	})
	var actions: Array = []
	var events: Array = []
	var annual: Array = []
	var count: int = 0
	for ev in _list_read(_dip(), "quarter_events"):
		if typeof(ev) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = ev
		if not bool(e.get("player", false)):
			continue
		var kind: String = str(e.get("kind", ""))
		if kind == "":
			continue
		var vars: Dictionary = {}
		var vars_v: Variant = e.get("vars", {})
		if typeof(vars_v) == TYPE_DICTIONARY:
			vars = vars_v
		var line: String = text("diplomacy.lines." + kind, vars)
		if ACTION_EVENT_KINDS.has(kind):
			actions.append(line)
		else:
			events.append(line)
		annual.append(text("diplomacy.annual." + kind, vars))
		count += 1
	if not annual.is_empty():
		annual.push_front(text("diplomacy.support.annual", {"value": value}))
	out["actions"] = actions
	out["events"] = events
	out["annual"] = annual
	out["events_count"] = count
	return out
