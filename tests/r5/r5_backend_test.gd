extends SceneTree
## Harness R5 — núcleo backend: IA estratégica, calibración economía/combate,
## refinamiento N3, eliminación por conquista total (D-097) y save v5 con
## migración desde v4.
## Uso: Godot --headless --path . --script res://tests/r5/r5_backend_test.gd
## No modifica UI ni textos; determinista con semilla fija (1337).
## Aserciones numeradas R5-001…R5-NNN. Métricas -> docs/qa/evidence/r5/ai_calibration.json

const DATA_DIR := "res://content/tsb/data/"
const SCHEMA_DIR := "res://content/tsb/schema/"
const MILITARY_PATH := "res://content/tsb/data/military.json"
const DIPLOMACY_PATH := "res://content/tsb/data/diplomacy.json"
const ECONOMY_PATH := "res://content/tsb/data/economy.json"
const EVIDENCE_JSON := "res://docs/qa/evidence/r5/ai_calibration.json"
const SIM_SEED := 1337
const SIM_TURNS := 400
const SIM_FACTIONS := ["aragon", "bohemia", "byzantium", "castile", "england", "france", "golden_horde", "granada", "hre", "hungary", "mamluks", "papacy", "poland", "scotland"]
## Banda económica R5 (documentada en docs/qa/evidence/r5/reporte_r5_backend.md):
##  - año 5 (1342 Q1, tras cerrar 1341 Q4): todas las facciones activas con
##    tesoro >= 3000, al menos 1 región y capacidad militar (unidades > 0);
##    ninguna facción eliminada antes del año 5.
##  - año 50 (1387 Q1): activas en [3000, 30000], ninguna con > 25 % del total.
##  - año 100 (1437 Q1): activas en [3000, 40000], ninguna con > 25 % del total.
const BAND_Y5_MIN := 3000
const BAND_Y50_MIN := 3000
const BAND_Y50_MAX := 30000
const BAND_Y100_MIN := 3000
const BAND_Y100_MAX := 40000
const BAND_MAX_SHARE := 0.25

var state: GameState
var save: SaveManager
var engine: TurnEngine
var eco: EconomySystem
var mil: MilitarySystem
var fam: FamilySystem
var dip: DiplomacySystem
var validator: RefCounted

var _num: int = 0
var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _metrics: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _begin(title: String) -> void:
	print("\n=== R5 TEST: %s ===" % title)


func _emit(ok: bool, name: String, detail: String = "") -> void:
	_num += 1
	if ok:
		_passed += 1
		print("  PASS [R5-%03d] %s" % [_num, name])
	else:
		_failed += 1
		var line: String = "[R5-%03d] %s%s" % [_num, name, (" — " + detail) if detail != "" else ""]
		_failures.append(line)
		print("  FAIL %s" % line)


func _check(condition: bool, name: String) -> void:
	_emit(condition, name)


func _check_eq(actual: Variant, expected: Variant, name: String) -> void:
	_emit(_equal(actual, expected), name, "esperado=%s actual=%s" % [str(expected), str(actual)])


func _check_ge(actual: int, minimum: int, name: String) -> void:
	_emit(actual >= minimum, name, "mínimo=%d actual=%d" % [minimum, actual])


func _check_between(actual: int, minimum: int, maximum: int, name: String) -> void:
	_emit(actual >= minimum and actual <= maximum, name, "banda=[%d, %d] actual=%d" % [minimum, maximum, actual])


func _equal(a: Variant, b: Variant) -> bool:
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		return is_equal_approx(float(a), float(b))
	if typeof(a) == TYPE_ARRAY and typeof(b) == TYPE_ARRAY:
		var aa: Array = a
		var bb: Array = b
		if aa.size() != bb.size():
			return false
		for i in range(aa.size()):
			if not _equal(aa[i], bb[i]):
				return false
		return true
	if typeof(a) == TYPE_DICTIONARY and typeof(b) == TYPE_DICTIONARY:
		var da: Dictionary = a
		var db: Dictionary = b
		if da.size() != db.size():
			return false
		for k in da.keys():
			if not db.has(k) or not _equal(da[k], db[k]):
				return false
		return true
	return a == b


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return {}
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _validate_file(data_name: String, schema_name: String) -> Array:
	var data: Variant = _read_json(DATA_DIR + data_name)
	var schema: Variant = _read_json(SCHEMA_DIR + schema_name)
	return validator.validate(data, schema)


func _reset(seed_value: int = SIM_SEED) -> void:
	engine.start_new_game("france", seed_value, "principiante")


func _reset_ai_only(seed_value: int = SIM_SEED) -> void:
	engine.start_new_game("france", seed_value, "principiante", true)


func _pair(a: String, b: String) -> String:
	return (a + "|" + b) if a < b else (b + "|" + a)


func _turn_now() -> int:
	return (state.year - 1337) * 4 + (state.quarter - 1)


## ---------------------------------------------------------------- ejecución


func _run() -> void:
	await process_frame
	validator = preload("res://tests/r2/schema_validator.gd").new()
	state = root.get_node("State") as GameState
	save = root.get_node("Save") as SaveManager
	engine = root.get_node("Engine") as TurnEngine
	eco = root.get_node("Economy") as EconomySystem
	mil = root.get_node("Military") as MilitarySystem
	fam = root.get_node("Family") as FamilySystem
	dip = root.get_node("Diplomacy") as DiplomacySystem
	if state == null or save == null or engine == null or eco == null or mil == null or fam == null or dip == null:
		print("R5_HARNESS_FATAL: autoloads ausentes")
		quit(1)
		return
	save.clear_all_saves()

	_test_config()
	_test_strategic_ai_100y()
	_test_n3_refinement()
	_test_elimination_d097()
	_test_save_v5()
	_test_intro_effects_contract()

	print("\n=== R5 HARNESS SUMMARY ===")
	print("PASS=%d FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		print("R5_FAILURES:")
		for f in _failures:
			print("  " + f)
		print("R5_HARNESS_FAILED")
		quit(1)
	else:
		print("R5_HARNESS_OK")
		quit(0)


# ---------------------------------------------------------------------------
# C1 — configuración R5 y esquemas
# ---------------------------------------------------------------------------

func _test_config() -> void:
	_begin("C1 · configuración R5 (military/diplomacy/economy) y schemas")
	var e1: Array = _validate_file("military.json", "military.schema.json")
	_check(e1.is_empty(), "military.json válido contra military.schema.json%s" % ("" if e1.is_empty() else " — " + str(e1[0])))
	var e2: Array = _validate_file("diplomacy.json", "diplomacy.schema.json")
	_check(e2.is_empty(), "diplomacy.json válido contra diplomacy.schema.json%s" % ("" if e2.is_empty() else " — " + str(e2[0])))
	var e3: Array = _validate_file("economy.json", "economy.schema.json")
	_check(e3.is_empty(), "economy.json válido contra economy.schema.json%s" % ("" if e3.is_empty() else " — " + str(e3[0])))
	var mil_data: Dictionary = _read_json(MILITARY_PATH)
	var dip_data: Dictionary = _read_json(DIPLOMACY_PATH)
	var eco_data: Dictionary = _read_json(ECONOMY_PATH)
	var ai_mil: Dictionary = mil_data.get("ai", {})
	var ai_dip: Dictionary = dip_data.get("ai", {})
	var ai_eco: Dictionary = eco_data.get("ai", {})
	_check_eq(str(mil_data.get("conquest", {}).get("conquered_vassals", "")), "liberar", "D-097: conmutador por defecto = 'liberar'")
	_check_eq(int(mil_data.get("conquest", {}).get("prestige_gain", 0)), 50, "D-097: prestigio por conquista total = +50")
	_check_eq(MilitarySystem.CONQUERED_VASSALS, "liberar", "constante CONQUERED_VASSALS = 'liberar'")
	_check(ai_mil.has("declare_ratio_agresiva") and ai_mil.has("at_war_ratio") and ai_mil.has("max_conquests_per_war") and ai_mil.has("max_attacks_per_year"), "military.json.ai: umbrales de ataque/declaración y topes de guerra")
	_check(ai_mil.has("recruit_max_rich") and ai_mil.has("rich_treasury") and ai_mil.has("max_units_total"), "military.json.ai: reclutamiento según tesoro/guerra con tope de unidades")
	_check(ai_dip.has("coalition_relation") and ai_dip.has("max_alliances_per_faction") and ai_dip.has("ai_peace_exhaustion_quarters"), "diplomacy.json.ai: alianzas anti-líder, tope de alianzas y paz por agotamiento")
	_check(ai_dip.has("bribe_cost") and ai_dip.has("ai_tribute_gold") and ai_dip.has("vassal_relation") and ai_dip.has("commanders_per_faction"), "diplomacy.json.ai: sobornos, tributos, vasallajes y comandantes")
	_check(ai_eco.has("tax_low_bonus") and ai_eco.has("tax_high_relief") and ai_eco.has("build_threshold") and ai_eco.has("alms_fraction") and ai_eco.has("wealth_soft_cap"), "economy.json.ai: impuestos/limosna/obras públicas y colchón de riqueza")


# ---------------------------------------------------------------------------
# C2 — IA estratégica y calibración (100 años, modo sin jugador, ×2)
# ---------------------------------------------------------------------------

func _new_ai_tracking() -> Dictionary:
	var fids: Array = SIM_FACTIONS.duplicate()
	var out: Dictionary = {
		"first_war": {}, "first_treaty": {}, "wars_declared": {}, "wars_involved": {},
		"treaty_kinds": {},
		"wars_seen": {}, "peaces_seen": {}, "alliances_seen": {}, "tributes_seen": {}, "vassals_seen": {},
		"owner_changes": 0, "eliminated_before_y5": false,
		"justified_wars": 0, "unjustified_wars": 0, "casus_reasons_at_war": {},
		"snapshots": {},
		"leader_violation": false, "new_alliances_checked": 0,
		"flags": {
			"tax_subir": false, "tax_bajar": false, "alms": false, "built": false, "army_upkeep": false,
			"moves": false, "objectives": false, "attacks": false,
			"governors": 0, "commanders": 0, "bribes": 0, "ai_tributes": 0, "ai_vassals": 0,
			"coalition_alliances": 0, "ai_peaces": 0, "exhaustion_peaces": 0, "alliances": 0,
		},
	}
	for fid in fids:
		out["wars_declared"][fid] = 0
		out["wars_involved"][fid] = 0
		out["treaty_kinds"][fid] = {"peace": 0, "alliance": 0, "tribute": 0, "vassalage": 0}
	return out


func _register_treaty(tr: Dictionary, fids: Array, kind: String, turn: int) -> void:
	for fid_v in fids:
		var fid: String = str(fid_v)
		if not tr["first_treaty"].has(fid):
			tr["first_treaty"][fid] = turn
		var kinds: Dictionary = tr["treaty_kinds"][fid]
		kinds[kind] = int(kinds.get(kind, 0)) + 1


func _snapshot_factions() -> Dictionary:
	var out: Dictionary = {}
	for fid in state.factions.keys():
		var f: String = str(fid)
		var owned: int = state.get_owned_region_ids(f).size()
		var units: int = 0
		for a in mil.get_armies(f):
			units += ((a as Dictionary).get("units", []) as Array).size()
		for rid in state.get_owned_region_ids(f):
			units += mil.get_garrison_count(f, str(rid))
		out[f] = {
			"treasury": int(state.get_faction(f).get("treasury", 0)),
			"regions": owned,
			"units": units,
			"active": state.is_faction_active(f),
			"eliminated": state.is_faction_eliminated(f),
		}
	return out


func _run_ai_only_sim(seed_value: int) -> Dictionary:
	_reset_ai_only(seed_value)
	var tr: Dictionary = _new_ai_tracking()
	var factions: Array = SIM_FACTIONS.duplicate()
	var prev_owner: Dictionary = {}
	for rid in state.regions.keys():
		prev_owner[str(rid)] = str((state.regions[rid] as Dictionary).get("faction", ""))
	var t0: int = Time.get_ticks_msec()
	for turn in range(1, SIM_TURNS + 1):
		var prev_alliance_keys: Dictionary = {}
		for al in state.diplomacy.get("alliances", []):
			if typeof(al) == TYPE_DICTIONARY:
				prev_alliance_keys["A:" + _pair(str(al.get("a", "")), str(al.get("b", ""))) + ":" + str(al.get("since_year", 0))] = true
		var res: Dictionary = engine.end_turn()
		# --- decisión anual de la IA (Q4): anti-líder, nombramientos, etc.) ---
		var econ_result: Dictionary = res.get("economy_result", {}) if typeof(res.get("economy_result", {})) == TYPE_DICTIONARY else {}
		var dip_wrap_v: Variant = econ_result.get("diplomacy", {})
		var leader: String = ""
		if typeof(dip_wrap_v) == TYPE_DICTIONARY:
			var dip_ai_v: Variant = (dip_wrap_v as Dictionary).get("ai", {})
			if typeof(dip_ai_v) == TYPE_DICTIONARY:
				var dsum: Dictionary = dip_ai_v
				leader = str(dsum.get("prestige_leader", ""))
				for k in ["governors", "commanders", "bribes", "ai_tributes", "ai_vassals", "coalition_alliances", "ai_peaces", "exhaustion_peaces", "alliances"]:
					tr["flags"][k] = int(tr["flags"].get(k, 0)) + int(dsum.get(k, 0))
		# --- alianzas nuevas: nunca con el líder en prestigio (anti-líder) ---
		for al in state.diplomacy.get("alliances", []):
			if typeof(al) != TYPE_DICTIONARY:
				continue
			var aa: String = str(al.get("a", ""))
			var ab: String = str(al.get("b", ""))
			var akey: String = "A:" + _pair(aa, ab) + ":" + str(al.get("since_year", 0))
			if tr["alliances_seen"].has(akey):
				continue
			tr["alliances_seen"][akey] = turn
			_register_treaty(tr, [aa, ab], "alliance", turn)
			if leader != "":
				tr["new_alliances_checked"] = int(tr["new_alliances_checked"]) + 1
				if aa == leader or ab == leader:
					tr["leader_violation"] = true
		# --- paz nueva ---
		for p in state.diplomacy.get("peaces", []):
			if typeof(p) != TYPE_DICTIONARY:
				continue
			var pa: String = str(p.get("a", ""))
			var pb: String = str(p.get("b", ""))
			var pkey: String = "P:" + _pair(pa, pb) + ":" + str(p.get("since_year", 0))
			if tr["peaces_seen"].has(pkey):
				continue
			tr["peaces_seen"][pkey] = turn
			_register_treaty(tr, [pa, pb], "peace", turn)
		# --- tributo nuevo ---
		for tv in state.diplomacy.get("tributes", []):
			if typeof(tv) != TYPE_DICTIONARY:
				continue
			var tf: String = str(tv.get("from", ""))
			var tt: String = str(tv.get("to", ""))
			var tkey: String = "T:" + tf + "|" + tt + ":" + str(tv.get("since_year", 0))
			if tr["tributes_seen"].has(tkey):
				continue
			tr["tributes_seen"][tkey] = turn
			_register_treaty(tr, [tf, tt], "tribute", turn)
		# --- vasallaje nuevo ---
		for vv in state.diplomacy.get("vassalages", []):
			if typeof(vv) != TYPE_DICTIONARY:
				continue
			var vv_v: String = str(vv.get("vassal", ""))
			var vv_l: String = str(vv.get("lord", ""))
			var vkey: String = "V:" + vv_v + "|" + vv_l
			if tr["vassals_seen"].has(vkey):
				continue
			tr["vassals_seen"][vkey] = turn
			_register_treaty(tr, [vv_v, vv_l], "vassalage", turn)
		# --- guerras nuevas (declaradas por 'a'; incluye arrastre de vasallos) ---
		for wv in state.military.get("wars", []):
			if typeof(wv) != TYPE_DICTIONARY:
				continue
			var wa: String = str(wv.get("a", ""))
			var wb: String = str(wv.get("b", ""))
			var wkey: String = _pair(wa, wb)
			if tr["wars_seen"].has(wkey):
				continue
			tr["wars_seen"][wkey] = turn
			tr["wars_declared"][wa] = int(tr["wars_declared"].get(wa, 0)) + 1
			tr["wars_involved"][wa] = int(tr["wars_involved"].get(wa, 0)) + 1
			tr["wars_involved"][wb] = int(tr["wars_involved"].get(wb, 0)) + 1
			for wx in [wa, wb]:
				if not tr["first_war"].has(wx):
					tr["first_war"][wx] = turn
			var cb: Dictionary = dip.get_casus_belli(wa, wb)
			if cb.is_empty():
				tr["unjustified_wars"] = int(tr["unjustified_wars"]) + 1
			else:
				tr["justified_wars"] = int(tr["justified_wars"]) + 1
				var reason: String = str(cb.get("reason", ""))
				tr["casus_reasons_at_war"][reason] = int(tr["casus_reasons_at_war"].get(reason, 0)) + 1
		# --- cambios de dueño ---
		for rid in state.regions.keys():
			var own: String = str((state.regions[rid] as Dictionary).get("faction", ""))
			if own != prev_owner[str(rid)]:
				tr["owner_changes"] = int(tr["owner_changes"]) + 1
				prev_owner[str(rid)] = own
		# --- decisiones de economía militar de la IA (reporte del trimestre) ---
		var ai_econ_v: Variant = econ_result.get("ai", {})
		if typeof(ai_econ_v) == TYPE_DICTIONARY:
			for fid_v in (ai_econ_v as Dictionary).keys():
				var rep_v: Variant = (ai_econ_v as Dictionary)[fid_v]
				if typeof(rep_v) != TYPE_DICTIONARY:
					continue
				var rep: Dictionary = rep_v
				if str(rep.get("tax_policy", "")) == "subir":
					tr["flags"]["tax_subir"] = true
				if str(rep.get("tax_policy", "")) == "bajar":
					tr["flags"]["tax_bajar"] = true
				if int(rep.get("alms", 0)) > 0:
					tr["flags"]["alms"] = true
				if str(rep.get("built", "")) != "":
					tr["flags"]["built"] = true
				if int(rep.get("army_upkeep", 0)) > 0:
					tr["flags"]["army_upkeep"] = true
		var mil_wrap_v: Variant = econ_result.get("military", {})
		if typeof(mil_wrap_v) == TYPE_DICTIONARY:
			var mil_ai_v: Variant = (mil_wrap_v as Dictionary).get("ai", {})
			if typeof(mil_ai_v) == TYPE_DICTIONARY:
				for fid_v2 in (mil_ai_v as Dictionary).keys():
					var mv: Variant = (mil_ai_v as Dictionary)[fid_v2]
					if typeof(mv) != TYPE_DICTIONARY:
						continue
					var mi: Dictionary = mv
					if int(mi.get("moved", 0)) > 0:
						tr["flags"]["moves"] = true
					if str(mi.get("objective", "")) != "":
						tr["flags"]["objectives"] = true
					if int(mi.get("attacks", 0)) > 0:
						tr["flags"]["attacks"] = true
		# --- eliminaciones antes del año 5 ---
		if turn <= 20 and not state.get_eliminated_faction_ids().is_empty():
			tr["eliminated_before_y5"] = true
		# --- snapshots en Q1 de los años 5, 50 y 100 ---
		if state.quarter == 1 and state.year in [1342, 1387, 1437]:
			tr["snapshots"][int(state.year)] = _snapshot_factions()
	var elapsed_ms: int = Time.get_ticks_msec() - t0
	var eliminated_records: Array = []
	for ev in state.diplomacy.get("eliminated", []):
		if typeof(ev) == TYPE_DICTIONARY:
			eliminated_records.append((ev as Dictionary).duplicate(true))
	return {
		"elapsed_ms": elapsed_ms,
		"hash": state.canonical_hash(),
		"tracking": tr,
		"eliminated_records": eliminated_records,
		"final_armies": mil.get_armies("").size(),
		"final_wars_live": mil.get_wars("").size(),
		"final_active": state.get_active_faction_ids(),
		"final_factions": _snapshot_factions(),
		"ai_year": (state.military.get("ai_year", {}) as Dictionary).duplicate(true),
		"conquest_log_size": (state.military.get("conquest_log", []) as Array).size(),
		"ai_dip_last": (state.diplomacy.get("ai_last", {}) as Dictionary).duplicate(true),
	}


func _max_share(snapshot: Dictionary) -> float:
	var total: int = 0
	var top: int = 0
	for fid in snapshot.keys():
		var row: Dictionary = snapshot[fid]
		if not bool(row.get("active", false)):
			continue
		var t: int = int(row.get("treasury", 0))
		total += t
		top = maxi(top, t)
	if total <= 0:
		return 0.0
	return float(top) / float(total)


func _active_rows(snapshot: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for fid in snapshot.keys():
		if bool((snapshot[fid] as Dictionary).get("active", false)):
			out[fid] = snapshot[fid]
	return out


func _test_strategic_ai_100y() -> void:
	_begin("C2 · IA estratégica 100 años sin jugador (semilla 1337, ai_only, ×2 determinismo)")
	var run1: Dictionary = _run_ai_only_sim(SIM_SEED)
	var run2: Dictionary = _run_ai_only_sim(SIM_SEED)
	var tr: Dictionary = run1["tracking"]
	var fids: Array = SIM_FACTIONS.duplicate()
	print("  [R5-METRIC] sim1 ms=%d hash=%s wars=%d peaces=%d alliances=%d tributes=%d vassalages=%d owner_changes=%d eliminated=%s" % [
		int(run1["elapsed_ms"]), str(run1["hash"]).substr(0, 12), (tr["wars_seen"] as Dictionary).size(), (tr["peaces_seen"] as Dictionary).size(),
		(tr["alliances_seen"] as Dictionary).size(), (tr["tributes_seen"] as Dictionary).size(), (tr["vassals_seen"] as Dictionary).size(),
		int(tr["owner_changes"]), str(run1["eliminated_records"])])
	# --- determinismo ×2 ---
	_check_eq(str(run1["hash"]), str(run2["hash"]), "determinismo: dos simulaciones de 100 años con semilla 1337 dan el mismo hash canónico final")
	_check_eq(int((run1["tracking"] as Dictionary)["owner_changes"]), int((run2["tracking"] as Dictionary)["owner_changes"]), "determinismo: mismos cambios de dueño en ambas simulaciones")
	_check_eq((run1["tracking"]["wars_seen"] as Dictionary).size(), (run2["tracking"]["wars_seen"] as Dictionary).size(), "determinismo: mismo número de guerras únicas")
	_check_eq(run1["final_armies"], run2["final_armies"], "determinismo: mismos ejércitos al final")
	# --- cobertura de guerra y tratado en los primeros 25 años (100 turnos) ---
	var no_war: Array = []
	var no_treaty: Array = []
	var no_declared: Array = []
	var no_treaty_kind: Array = []
	for fid_v in fids:
		var fid: String = str(fid_v)
		var fw: int = int(tr["first_war"].get(fid, 9999))
		var ft: int = int(tr["first_treaty"].get(fid, 9999))
		if fw > 100:
			no_war.append(fid)
		if ft > 100:
			no_treaty.append(fid)
		if int(tr["wars_declared"].get(fid, 0)) < 1:
			no_declared.append(fid)
		var kinds: Dictionary = tr["treaty_kinds"][fid]
		if int(kinds.get("peace", 0)) + int(kinds.get("alliance", 0)) + int(kinds.get("tribute", 0)) + int(kinds.get("vassalage", 0)) < 1:
			no_treaty_kind.append(fid)
	_check(no_war.is_empty(), "cada una de las 14 facciones participa en >=1 guerra en los primeros 25 años (faltan: %s)" % str(no_war))
	_check(no_declared.is_empty(), "cada una de las 14 facciones DECLARA >=1 guerra en los primeros 25 años (faltan: %s)" % str(no_declared))
	_check(no_treaty.is_empty(), "cada una de las 14 facciones firma >=1 tratado (paz/alianza/tributo/vasallaje) en los primeros 25 años (faltan: %s)" % str(no_treaty))
	_check(no_treaty_kind.is_empty(), "el tratado de cada facción pertenece a paz/alianza/tributo/vasallaje (faltan: %s)" % str(no_treaty_kind))
	_check_ge(int(tr["owner_changes"]), 10, "cambios de dueño de región en 100 años >= 10 (hay %d)" % int(tr["owner_changes"]))
	_check_ge((tr["wars_seen"] as Dictionary).size(), 10, "guerras únicas en 100 años >= 10")
	_check_ge((tr["peaces_seen"] as Dictionary).size(), 1, "se firman paces IA–IA")
	_check_ge((tr["alliances_seen"] as Dictionary).size(), 1, "se firman alianzas IA–IA")
	_check_ge((tr["tributes_seen"] as Dictionary).size(), 1, "se firman tributos IA–IA")
	_check_ge((tr["vassals_seen"] as Dictionary).size(), 1, "se firman vasallajes IA–IA")
	# --- casus belli ligero: debilidad/reclamo/claims; guerras justificadas ---
	_check_ge(int(tr["justified_wars"]), 1, "las guerras declaradas por la IA llevan casus belli registrado (%d justificadas, %d sin casus)" % [int(tr["justified_wars"]), int(tr["unjustified_wars"])])
	var reasons: Dictionary = tr["casus_reasons_at_war"]
	var light_ok: bool = int(reasons.get("reclaim", 0)) + int(reasons.get("weak_neighbor", 0)) + int(reasons.get("claims", 0)) >= 1
	_check(light_ok, "se usan casus belli ligeros (reclamación/debilidad/claims): %s" % str(reasons))
	# --- anti-líder: las alianzas nuevas nunca incluyen al líder en prestigio ---
	_check(not bool(tr["leader_violation"]), "alianzas anti-líder: ninguna alianza nueva incluye al líder en prestigio del año")
	_check_ge(int(tr["new_alliances_checked"]), 1, "se comprobaron %d alianzas nuevas contra el líder en prestigio" % int(tr["new_alliances_checked"]))
	_check_ge(int(tr["flags"]["coalition_alliances"]), 1, "la IA registra alianzas de coalición anti-líder (%d)" % int(tr["flags"]["coalition_alliances"]))
	# --- decisiones anuales: reclutamiento, impuestos/limosna, movimiento, nombramientos ---
	_check(bool(tr["flags"]["attacks"]), "la IA ataca con objetivo (algún ataque ejecutado)")
	_check(bool(tr["flags"]["moves"]), "la IA mueve ejércitos con objetivo")
	_check(bool(tr["flags"]["objectives"]), "la IA planifica objetivos estratégicos")
	_check(bool(tr["flags"]["army_upkeep"]), "la IA paga mantenimiento de ejércitos (misma fórmula que el jugador)")
	_check(bool(tr["flags"]["tax_subir"]) and bool(tr["flags"]["tax_bajar"]), "política fiscal IA: sube impuestos con tesoro bajo y los baja con tesoro alto")
	_check(bool(tr["flags"]["alms"]), "limosna/corte IA: gasta exceso sobre el colchón de riqueza")
	_check(bool(tr["flags"]["built"]), "obras públicas IA: encola mejoras con superávit")
	_check_ge(int(tr["flags"]["governors"]) + int(tr["flags"]["commanders"]), 1, "nombramientos básicos IA: gobernadores=%d comandantes=%d" % [int(tr["flags"]["governors"]), int(tr["flags"]["commanders"])])
	# --- banda económica: año 5, 50, 100 ---
	var snaps: Dictionary = tr["snapshots"]
	_check(snaps.has(1342) and snaps.has(1387) and snaps.has(1437), "snapshots de tesoro en años 5, 50 y 100")
	var y5: Dictionary = snaps.get(1342, {})
	var y50: Dictionary = snaps.get(1387, {})
	var y100: Dictionary = snaps.get(1437, {})
	var y5_active: Dictionary = _active_rows(y5)
	_check_eq(y5_active.size(), 14, "año 5: las 14 facciones siguen activas")
	_check(not bool(tr["eliminated_before_y5"]), "ninguna facción eliminada antes del año 5")
	var y5_min: int = 999999
	var y5_units_ok: bool = true
	for fid in y5_active.keys():
		var row: Dictionary = y5_active[fid]
		y5_min = mini(y5_min, int(row.get("treasury", 0)))
		if int(row.get("units", 0)) < 1 or int(row.get("regions", 0)) < 1:
			y5_units_ok = false
	_check_ge(y5_min, BAND_Y5_MIN, "año 5: tesoro mínimo de facción activa >= %d (mín=%d)" % [BAND_Y5_MIN, y5_min])
	_check(y5_units_ok, "año 5: toda facción activa conserva regiones y capacidad militar (unidades >= 1)")
	var y50_active: Dictionary = _active_rows(y50)
	var y50_min: int = 999999
	var y50_max: int = 0
	for fid in y50_active.keys():
		y50_min = mini(y50_min, int((y50_active[fid] as Dictionary).get("treasury", 0)))
		y50_max = maxi(y50_max, int((y50_active[fid] as Dictionary).get("treasury", 0)))
	var y50_share: float = _max_share(y50)
	_check_ge(y50_active.size(), 10, "año 50: al menos 10 facciones activas (%d)" % y50_active.size())
	_check_between(y50_min, BAND_Y50_MIN, BAND_Y50_MAX, "año 50: tesoro mínimo dentro de banda (mín=%d)" % y50_min)
	_check_between(y50_max, BAND_Y50_MIN, BAND_Y50_MAX, "año 50: ningún tesoro supera %d (máx=%d)" % [BAND_Y50_MAX, y50_max])
	_check(y50_share <= BAND_MAX_SHARE, "año 50: ninguna facción domina > 25 %% del tesoro total (máx=%.1f %%)" % (y50_share * 100.0))
	var y100_active: Dictionary = _active_rows(y100)
	var y100_min: int = 999999
	var y100_max: int = 0
	for fid in y100_active.keys():
		y100_min = mini(y100_min, int((y100_active[fid] as Dictionary).get("treasury", 0)))
		y100_max = maxi(y100_max, int((y100_active[fid] as Dictionary).get("treasury", 0)))
	var y100_share: float = _max_share(y100)
	_check_ge(y100_active.size(), 8, "año 100: al menos 8 facciones activas (%d)" % y100_active.size())
	_check_between(y100_min, BAND_Y100_MIN, BAND_Y100_MAX, "año 100: tesoro mínimo dentro de banda (mín=%d)" % y100_min)
	_check_between(y100_max, BAND_Y100_MIN, BAND_Y100_MAX, "año 100: ningún tesoro supera %d (máx=%d)" % [BAND_Y100_MAX, y100_max])
	_check(y100_share <= BAND_MAX_SHARE, "año 100: ninguna facción domina > 25 %% del tesoro total (máx=%.1f %%)" % (y100_share * 100.0))
	# --- métricas a JSON ---
	var per_faction: Dictionary = {}
	for fid_v in fids:
		var fid: String = str(fid_v)
		var kinds: Dictionary = tr["treaty_kinds"][fid]
		per_faction[fid] = {
			"wars_involved": int(tr["wars_involved"].get(fid, 0)),
			"wars_declared": int(tr["wars_declared"].get(fid, 0)),
			"first_war_turn": int(tr["first_war"].get(fid, 9999)),
			"first_treaty_turn": int(tr["first_treaty"].get(fid, 9999)),
			"treaty_kinds": kinds.duplicate(true),
			"year5": (y5.get(fid, {}) as Dictionary).duplicate(true),
			"year50": (y50.get(fid, {}) as Dictionary).duplicate(true),
			"year100": (y100.get(fid, {}) as Dictionary).duplicate(true),
			"final": (run1["final_factions"].get(fid, {}) as Dictionary).duplicate(true),
		}
	var eliminated_ids: Array = []
	for e_v in (run1["eliminated_records"] as Array):
		eliminated_ids.append(str((e_v as Dictionary).get("faction", "")))
	_metrics = {
		"generated_by": "tests/r5/r5_backend_test.gd",
		"harness": "R5 backend",
		"date_utc": Time.get_datetime_string_from_system(true) + "Z",
		"config": {
			"seed": SIM_SEED,
			"player_faction": "france",
			"ai_only": true,
			"turns": SIM_TURNS,
			"years": 100,
			"bands": {
				"year5": {"min_treasury": BAND_Y5_MIN, "min_units": 1, "no_eliminated": true},
				"year50": {"min_treasury": BAND_Y50_MIN, "max_treasury": BAND_Y50_MAX, "max_share": BAND_MAX_SHARE, "min_active": 10},
				"year100": {"min_treasury": BAND_Y100_MIN, "max_treasury": BAND_Y100_MAX, "max_share": BAND_MAX_SHARE, "min_active": 8},
			},
		},
		"elapsed_ms_run1": int(run1["elapsed_ms"]),
		"elapsed_ms_run2": int(run2["elapsed_ms"]),
		"determinism": {
			"hash_run1": str(run1["hash"]),
			"hash_run2": str(run2["hash"]),
			"equal": str(run1["hash"]) == str(run2["hash"]),
			"owner_changes_equal": int(tr["owner_changes"]) == int((run2["tracking"] as Dictionary)["owner_changes"]),
		},
		"war_treaty_coverage_first_25_years": {
			"factions_without_war": no_war,
			"factions_without_treaty": no_treaty,
			"factions_without_declared_war": no_declared,
			"factions_without_treaty_kind": no_treaty_kind,
		},
		"totals": {
			"wars_unique": (tr["wars_seen"] as Dictionary).size(),
			"wars_justified": int(tr["justified_wars"]),
			"wars_unjustified": int(tr["unjustified_wars"]),
			"casus_reasons_at_war": (tr["casus_reasons_at_war"] as Dictionary).duplicate(true),
			"peaces_signed": (tr["peaces_seen"] as Dictionary).size(),
			"alliances_signed": (tr["alliances_seen"] as Dictionary).size(),
			"tributes_signed": (tr["tributes_seen"] as Dictionary).size(),
			"vassalages_signed": (tr["vassals_seen"] as Dictionary).size(),
			"owner_changes": int(tr["owner_changes"]),
			"eliminated": eliminated_ids,
			"eliminated_records": (run1["eliminated_records"] as Array).duplicate(true),
			"wars_live_end": int(run1["final_wars_live"]),
			"armies_end": int(run1["final_armies"]),
			"active_end": run1["final_active"],
			"conquest_log_size": int(run1["conquest_log_size"]),
			"ai_diplomacy_totals": {
				"bribes": int(tr["flags"]["bribes"]),
				"ai_tributes": int(tr["flags"]["ai_tributes"]),
				"ai_vassals": int(tr["flags"]["ai_vassals"]),
				"coalition_alliances": int(tr["flags"]["coalition_alliances"]),
				"governors": int(tr["flags"]["governors"]),
				"commanders": int(tr["flags"]["commanders"]),
				"ai_peaces": int(tr["flags"]["ai_peaces"]),
				"exhaustion_peaces": int(tr["flags"]["exhaustion_peaces"]),
				"alliances": int(tr["flags"]["alliances"]),
			},
			"ai_decisions": {
				"tax_subir": bool(tr["flags"]["tax_subir"]),
				"tax_bajar": bool(tr["flags"]["tax_bajar"]),
				"alms": bool(tr["flags"]["alms"]),
				"built": bool(tr["flags"]["built"]),
				"army_upkeep": bool(tr["flags"]["army_upkeep"]),
				"moves": bool(tr["flags"]["moves"]),
				"objectives": bool(tr["flags"]["objectives"]),
				"attacks": bool(tr["flags"]["attacks"]),
			},
			"anti_leader": {
				"leader_violation": bool(tr["leader_violation"]),
				"new_alliances_checked": int(tr["new_alliances_checked"]),
				"coalition_alliances": int(tr["flags"]["coalition_alliances"]),
			},
			"treasury_year5": y5,
			"treasury_year50": y50,
			"treasury_year100": y100,
			"treasury_stats": {
				"year5_min": y5_min,
				"year50_min": y50_min, "year50_max": y50_max, "year50_max_share": y50_share,
				"year100_min": y100_min, "year100_max": y100_max, "year100_max_share": y100_share,
			},
		},
		"per_faction": per_faction,
	}
	_write_metrics_json(_metrics)


func _write_metrics_json(metrics: Dictionary) -> void:
	var dir_abs: String = ProjectSettings.globalize_path("res://docs/qa/evidence/r5")
	if not DirAccess.dir_exists_absolute(dir_abs):
		DirAccess.make_dir_recursive_absolute(dir_abs)
	var f: FileAccess = FileAccess.open(EVIDENCE_JSON, FileAccess.WRITE)
	if f == null:
		print("  [R5-METRIC] AVISO: no se pudo escribir %s (%s)" % [EVIDENCE_JSON, error_string(FileAccess.get_open_error())])
		return
	f.store_string(JSON.stringify(metrics, "  ") + "\n")
	f.close()
	print("  [R5-METRIC] métricas escritas en %s" % EVIDENCE_JSON)


# ---------------------------------------------------------------------------
# C3 — refinamiento N3: río/puente, cobertura y spawns
# ---------------------------------------------------------------------------

func _n3_battle(attacker_units: Array, defender_units: Array, seed_value: int = 1337) -> Dictionary:
	_reset(seed_value)
	var atk_spawn: Dictionary = mil.spawn_army("france", "region_normandia", attacker_units)
	mil.spawn_army("england", "region_inglaterra_sur", defender_units)
	var aid: String = str(atk_spawn.get("army_id", ""))
	return mil._create_tactical_battle("france", "england", "region_inglaterra_sur", [aid], false)


func _tile_file_ok(tile: Dictionary) -> bool:
	return str(tile.get("file", "")).begins_with("res://content/tsb/art/tiles/tile_")


func _test_n3_refinement() -> void:
	_begin("C3 · N3 refinamiento: malla río/puente (4×3), rutas de cruce, cobertura y spawns")
	var mil_data: Dictionary = _read_json(MILITARY_PATH)
	var grid: Array = mil_data.get("tactical_grid", [])
	var n3: Dictionary = mil_data.get("battle", {}).get("n3", {})
	_check_eq(int(n3.get("cols", 0)), 4, "N3: 4 columnas")
	_check_eq(int(n3.get("rows", 0)), 3, "N3: 3 filas")
	_check_eq(grid.size(), 3, "tactical_grid tiene 3 filas")
	var cells_ok: bool = true
	for row_v in grid:
		if typeof(row_v) != TYPE_ARRAY or (row_v as Array).size() != 4:
			cells_ok = false
	_check(cells_ok and (grid.size() * 4) == 12, "tactical_grid = malla 4×3 = 12 tiles")
	_check_eq(str((grid[0] as Array)[1]), "puente", "cruce (col 1, fila 0) = 'puente'")
	_check_eq(str((grid[1] as Array)[1]), "rio", "río en (col 1, fila 1) = 'rio'")
	_check_eq(str((grid[2] as Array)[1]), "puente_villa", "cruce (col 1, fila 2) = 'puente_villa'")
	var tiles_def: Array = mil_data.get("tactical_tiles", [])
	_check_eq(tiles_def.size(), 12, "se conservan los 12 tipos de tile táctico")
	var bridge_def: Dictionary = mil._tile_def("puente")
	var bridge_villa_def: Dictionary = mil._tile_def("puente_villa")
	var river_def: Dictionary = mil._tile_def("rio")
	_check_eq(int(bridge_def.get("defense", 0)), 1, "cobertura del puente: 'puente' da defensa 1")
	_check_eq(int(bridge_villa_def.get("defense", 0)), 1, "cobertura del puente-villa: 'puente_villa' da defensa 1")
	_check(bool(bridge_def.get("passable", false)) and bool(bridge_villa_def.get("passable", false)), "puente y puente_villa son pasables")
	_check(not bool(river_def.get("passable", true)), "el río es infranqueable")
	# --- batalla con 3 atacantes (filas 0,1,2) y 1 defensor: ningún spawn sobre agua ---
	var ba: Dictionary = _n3_battle(["militia_spearman", "militia_spearman", "militia_spearman"], ["militia_spearman"])
	var tiles: Array = ba.get("tiles", [])
	_check_eq(tiles.size(), 12, "la batalla táctica expone 12 tiles")
	var tiles_files_ok: bool = true
	for tv in tiles:
		if not _tile_file_ok(tv as Dictionary):
			tiles_files_ok = false
	_check(tiles_files_ok, "los 12 tiles de la batalla referencian arte transferido de TSB")
	var spawn_ok: bool = true
	var def_blocked: Dictionary = {}
	var atk_units: Array = []
	for uv in (ba.get("units", []) as Array):
		var u: Dictionary = uv
		var tile: Dictionary = mil._tile_at(ba, int(u.get("col", -1)), int(u.get("row", -1)))
		if tile.is_empty() or not bool(tile.get("passable", true)):
			spawn_ok = false
		if str(u.get("side", "")) == "attacker":
			atk_units.append(u)
			if int(u.get("col", -1)) != 0:
				spawn_ok = false
		else:
			def_blocked["%d,%d" % [int(u.get("col", -1)), int(u.get("row", -1))]] = true
			if int(u.get("col", -1)) != 3:
				spawn_ok = false
	_check(spawn_ok, "spawns razonables: atacantes en col 0, defensores en col 3 y ninguno sobre agua/montaña")
	_check_eq(atk_units.size(), 3, "3 unidades atacantes desplegadas (una por fila pasable)")
	# --- rutas de cruce: cada atacante (filas 0,1,2) alcanza la columna 3 por pasables ---
	var routes_ok: bool = true
	var bridge_used: bool = false
	var route_report: Array = []
	for i in range(atk_units.size()):
		var b: Dictionary = ba.duplicate(true)
		var u: Dictionary = (b.get("units", []) as Array)[i]
		var steps: int = 0
		var reached: bool = false
		var passable_ok: bool = true
		while steps < 16:
			var res: String = mil._try_tactical_move(b, u, true)
			if res != "moved":
				break
			steps += 1
			var here: Dictionary = mil._tile_at(b, int(u.get("col", 0)), int(u.get("row", 0)))
			if here.is_empty() or not bool(here.get("passable", true)):
				passable_ok = false
			if str(here.get("tile", "")) in ["puente", "puente_villa"]:
				bridge_used = true
			if int(u.get("col", 0)) == 3:
				reached = true
				break
		route_report.append("%d pasos col=%d fila=%d" % [steps, int(u.get("col", 0)), int(u.get("row", 0))])
		if not reached or not passable_ok:
			routes_ok = false
	_check(routes_ok, "toda unidad atacante (filas 0,1,2) cruza el río y alcanza la columna 3 (%s)" % ", ".join(route_report))
	_check(bridge_used, "el cruce usa el puente o el puente-villa (no se atraviesa el río)")
	# --- rutas de defensa: cada defensor (filas 0,1,2) alcanza la columna 0 ---
	var bb: Dictionary = _n3_battle(["militia_spearman"], ["militia_spearman", "militia_spearman", "militia_spearman"])
	var def_routes_ok: bool = true
	var def_units: Array = []
	for uv in (bb.get("units", []) as Array):
		if str((uv as Dictionary).get("side", "")) == "defender":
			def_units.append(uv)
	_check_eq(def_units.size(), 3, "3 unidades defensoras desplegadas")
	for i in range(def_units.size()):
		var b2: Dictionary = bb.duplicate(true)
		var iu: int = -1
		var count: int = 0
		for j in range((b2.get("units", []) as Array).size()):
			var cand: Dictionary = (b2.get("units", []) as Array)[j]
			if str(cand.get("side", "")) == "defender":
				if count == i:
					iu = j
					break
				count += 1
		if iu < 0:
			def_routes_ok = false
			continue
		var u2: Dictionary = (b2.get("units", []) as Array)[iu]
		var steps2: int = 0
		var reached2: bool = false
		while steps2 < 16:
			var res2: String = mil._try_tactical_move(b2, u2, true)
			if res2 != "moved":
				break
			steps2 += 1
			var here2: Dictionary = mil._tile_at(b2, int(u2.get("col", 0)), int(u2.get("row", 0)))
			if here2.is_empty() or not bool(here2.get("passable", true)):
				def_routes_ok = false
			if int(u2.get("col", 0)) == 0:
				reached2 = true
				break
		if not reached2:
			def_routes_ok = false
	_check(def_routes_ok, "toda unidad defensora (filas 0,1,2) cruza el río y alcanza la columna 0")
	# --- cobertura efectiva del puente en la malla (sobre copia de la ruta) ---
	var b3: Dictionary = ba.duplicate(true)
	var u3: Dictionary = (b3.get("units", []) as Array)[0]
	var moved: String = mil._try_tactical_move(b3, u3, true)
	_check(moved == "moved" and str(mil._tile_at(b3, int(u3.get("col", 0)), int(u3.get("row", 0))).get("tile", "")) == "puente", "la unidad de la fila 0 avanza al puente (col 1, fila 0)")
	_check_eq(mil._tactical_tile_defense(b3, u3), 1, "cobertura: una unidad sobre el puente recibe defensa de tile = 1")
	# --- flujo N3 real con attack_region: pendiente, no rompe R3 ---
	_reset(1337)
	var f_army: Dictionary = mil.spawn_army("france", "region_normandia", ["militia_spearman", "crossbowmen"])
	mil.spawn_army("england", "region_inglaterra_sur", ["militia_spearman", "crossbowmen"])
	var atk: Dictionary = mil.attack_region("france", "region_inglaterra_sur", [str(f_army.get("army_id", ""))])
	_check(bool(atk.get("ok", false)) and bool(atk.get("pending", false)) and str(atk.get("battle_type", "")) == "N3", "atacar con ejército defensor inicia N3 pendiente")
	var real_battle: Dictionary = mil.get_battle()
	var real_spawn_ok: bool = true
	for uv in (real_battle.get("units", []) as Array):
		var ru: Dictionary = uv
		var rt: Dictionary = mil._tile_at(real_battle, int(ru.get("col", -1)), int(ru.get("row", -1)))
		if rt.is_empty() or not bool(rt.get("passable", true)):
			real_spawn_ok = false
	_check(real_spawn_ok, "batalla N3 real: todos los spawns sobre celdas pasables")
	var auto: Dictionary = mil.tactical_auto_resolve()
	_check(bool(auto.get("finished", false)), "N3 real se auto-resuelve hasta el final")
	_check(not mil.has_active_battle(), "tras auto-resolver no queda batalla activa")


# ---------------------------------------------------------------------------
# C4 — D-097: eliminación por conquista total
# ---------------------------------------------------------------------------

func _prepare_scotland_fixture() -> Dictionary:
	_reset(1337)
	# Vasallajes: Escocia es vasalla de Francia y señora de Polonia.
	state.diplomacy["vassalages"].append({"vassal": "scotland", "lord": "france", "since_year": 1337, "tribute_per_year": 150})
	state.diplomacy["vassalages"].append({"vassal": "poland", "lord": "scotland", "since_year": 1337, "tribute_per_year": 150})
	# Tratados y registros diplomáticos de Escocia (deben desaparecer).
	state.diplomacy["alliances"].append({"a": "scotland", "b": "poland", "since_year": 1337, "until_year": 1342, "years": 5})
	state.diplomacy["tributes"].append({"from": "scotland", "to": "poland", "gold_per_year": 100, "since_year": 1337, "until_year": 1342, "years": 5})
	state.diplomacy["peaces"].append({"a": "scotland", "b": "papacy", "since_year": 1337, "until_year": 1342, "years": 5, "forced": true})
	state.diplomacy["marriages"].append({"a": "scotland", "b": "poland", "child_id": "", "since_year": 1337, "until_year": 1342, "years": 5})
	state.diplomacy["casus_belli"].append({"by": "papacy", "against": "scotland", "reason": "tribute_default", "since_year": 1337})
	state.diplomacy["offers"].append({"id": "offer_r5_a", "from": "scotland", "to": "france", "kind": "peace", "years": 0, "gold_per_year": 0, "created_year": 1337, "created_quarter": 1})
	state.diplomacy["offers"].append({"id": "offer_r5_b", "from": "france", "to": "scotland", "kind": "tribute", "years": 3, "gold_per_year": 100, "created_year": 1337, "created_quarter": 1})
	state.diplomacy["relations"]["scotland|poland"] = 40
	state.diplomacy["bribes"]["scotland|poland"] = {"year": 1337, "count": 1}
	state.diplomacy["governors"]["region_escocia_occidental"] = {"faction": "scotland", "character": "scotland_courtier_1"}
	# Ejército escocés en su región, guarnición en Edimburgo y una reserva fuera
	# de sus tierras (para comprobar que la eliminación la disuelve).
	var s_army: Dictionary = mil.spawn_army("scotland", "region_escocia_occidental", ["militia_spearman", "militia_spearman"])
	state.diplomacy["commanders"][str(s_army.get("army_id", ""))] = "scotland_courtier_1"
	mil.spawn_garrison("scotland", "region_edimburgo", ["militia_spearman"])
	var s_reserve: Dictionary = mil.spawn_army("scotland", "region_praga", ["militia_spearman"])
	# Ejército inglés adyacente a Escocia (6 hombres de armas: victoria determinista).
	var e_army: Dictionary = mil.spawn_army("england", "region_inglaterra_norte", ["men_at_arms", "men_at_arms", "men_at_arms", "men_at_arms", "men_at_arms", "men_at_arms"])
	# Guerra Inglaterra–Escocia (arrastra a Polonia como vasalla de Escocia).
	mil._declare_war("england", "scotland")
	return {"eng_id": str(e_army.get("army_id", "")), "scot_army": str(s_army.get("army_id", "")), "scot_reserve": str(s_reserve.get("army_id", ""))}


func _test_elimination_d097() -> void:
	_begin("C4 · D-097: eliminación por conquista total (liberar por defecto / transferir)")
	_check_eq(mil.CONQUERED_VASSALS, "liberar", "constante CONQUERED_VASSALS = 'liberar'")
	_check_eq(mil.get_conquered_vassals_mode(), "liberar", "modo por defecto de vasallos conquistados = 'liberar'")
	var fx: Dictionary = _prepare_scotland_fixture()
	var england_prestige_before: int = int(state.get_faction("england").get("prestige", 0))
	_check(mil.are_at_war("england", "scotland"), "fixture: Inglaterra y Escocia en guerra")
	_check_eq(dip.get_vassals("scotland"), ["poland"], "fixture: Polonia es vasalla de Escocia")
	_check_eq(dip.get_liege("scotland"), "france", "fixture: Escocia es vasalla de Francia")
	var scot_armies_before: int = mil.get_armies("scotland").size()
	_check_ge(scot_armies_before, 1, "fixture: Escocia tiene ejércitos en el mapa")
	# --- conquista 1: Edimburgo; Escocia aún conserva Escocia Occidental ---
	var r1: Dictionary = mil._resolve_field_battle("england", "scotland", "region_edimburgo", [str(fx["eng_id"])], "N1", false, false)
	_check(bool(r1.get("attacker_won", false)) and bool(r1.get("region_captured", false)), "conquista 1: Edimburgo cae en manos de Inglaterra")
	_check_eq(state.get_owned_region_ids("scotland").size(), 1, "tras la primera conquista Escocia conserva 1 región")
	_check(not state.is_faction_eliminated("scotland") and state.is_faction_active("scotland"), "con 1 región Escocia NO está eliminada")
	_check(state.get_region("region_edimburgo").get("faction", "") == "england", "Edimburgo pasa a Inglaterra")
	# --- conquista 2: última región -> eliminación D-097 ---
	var r2: Dictionary = mil._resolve_field_battle("england", "scotland", "region_escocia_occidental", [str(fx["eng_id"])], "N1", false, false)
	_check(bool(r2.get("attacker_won", false)) and bool(r2.get("region_captured", false)), "conquista 2: Escocia Occidental cae (última región de Escocia)")
	_check(state.get_owned_region_ids("scotland").is_empty(), "Escocia se queda sin regiones")
	# 1) facción eliminada / no fantasma
	_check(state.is_faction_eliminated("scotland"), "is_faction_eliminated('scotland') = true")
	_check(not state.is_faction_active("scotland"), "is_faction_active('scotland') = false")
	_check(not state.get_active_faction_ids().has("scotland"), "get_active_faction_ids() excluye a Escocia (leyenda sin fantasmas)")
	_check(state.get_eliminated_faction_ids().has("scotland"), "get_eliminated_faction_ids() incluye a Escocia")
	_check(bool(state.get_faction("scotland").get("eliminated", false)), "factions['scotland'].eliminated = true")
	var elim_records: Array = state.diplomacy.get("eliminated", [])
	var last_rec: Dictionary = (elim_records[elim_records.size() - 1] as Dictionary) if not elim_records.is_empty() else {}
	_check_eq(str(last_rec.get("faction", "")), "scotland", "diplomacy.eliminated registra scotland")
	_check_eq(str(last_rec.get("by", "")), "england", "diplomacy.eliminated registra el conquistador (england)")
	_check_eq(str(last_rec.get("mode", "")), "liberar", "diplomacy.eliminated registra mode = 'liberar'")
	_check_eq(int(last_rec.get("prestige_gain", 0)), 50, "diplomacy.eliminated registra prestige_gain = 50")
	# 2) ejércitos y guarniciones disueltos
	_check(mil.get_armies("scotland").is_empty(), "ejércitos de Escocia disueltos (get_armies vacío)")
	_check(mil._army_ref(str(fx["scot_reserve"])).is_empty(), "el ejército de reserva escocés fue retirado del mapa")
	_check(mil.get_garrison("scotland", "region_edimburgo").is_empty() and mil.get_garrison("scotland", "region_escocia_occidental").is_empty(), "guarniciones de Escocia limpias")
	_check(not (state.military.get("garrisons", {}) as Dictionary).has("scotland"), "military.garrisons sin clave 'scotland'")
	# 3) guerras y tratados finiquitados
	_check(mil.get_wars("scotland").is_empty(), "no quedan guerras de Escocia (fin automático)")
	_check(dip.get_treaties("scotland").is_empty(), "get_treaties('scotland') vacío (desaparición diplomática)")
	_check(dip.get_alliances("scotland").is_empty() and dip.get_tributes("scotland").is_empty() and dip.get_vassalages("scotland").is_empty() and dip.get_peaces("scotland").is_empty() and dip.get_marriages("scotland").is_empty(), "listados de tratados de Escocia vacíos")
	_check(dip.get_offers_to("scotland").is_empty(), "get_offers_to('scotland') vacío")
	var offers_with_scot: bool = false
	for ov in state.diplomacy.get("offers", []):
		if typeof(ov) == TYPE_DICTIONARY and (str((ov as Dictionary).get("from", "")) == "scotland" or str((ov as Dictionary).get("to", "")) == "scotland"):
			offers_with_scot = true
	_check(not offers_with_scot, "ninguna oferta diplomática conserva a Escocia como parte")
	var raw_ok: bool = true
	for key in ["alliances", "tributes", "vassalages", "peaces", "marriages", "casus_belli"]:
		for item in state.diplomacy.get(key, []):
			if typeof(item) == TYPE_DICTIONARY:
				for vk in ["a", "b", "from", "to", "vassal", "lord", "by", "against"]:
					if str((item as Dictionary).get(vk, "")) == "scotland":
						raw_ok = false
	_check(raw_ok, "listas crudas de diplomacia sin referencias a Escocia (alianzas, tributos, vasallajes, paces, bodas, casus belli)")
	_check(not (state.diplomacy.get("relations", {}) as Dictionary).has("scotland|poland"), "relaciones con Escocia eliminadas")
	_check(not (state.diplomacy.get("bribes", {}) as Dictionary).has("scotland|poland"), "sobornos con Escocia eliminados")
	var gov_ok: bool = true
	for rid_v in (state.diplomacy.get("governors", {}) as Dictionary).keys():
		var gv: Variant = (state.diplomacy["governors"] as Dictionary)[rid_v]
		if typeof(gv) == TYPE_DICTIONARY and str((gv as Dictionary).get("faction", "")) == "scotland":
			gov_ok = false
	_check(gov_ok, "gobernadores nombrados por Escocia retirados")
	_check(not (state.diplomacy.get("commanders", {}) as Dictionary).has(str(fx["scot_army"])), "comandante del ejército escocés retirado")
	_check_eq(dip.get_power("scotland"), 0, "get_power('scotland') = 0 (sin poder fantasma)")
	# 4) vasallos: liberados (modo por defecto)
	_check_eq(dip.get_vassals("scotland").size(), 0, "Escocia no conserva vasallos")
	_check_eq(dip.get_liege("poland"), "", "Polonia queda liberada (sin señor)")
	_check_eq(dip.get_liege("scotland"), "", "el vasallaje de Escocia con Francia se deshace")
	_check_eq(dip.get_vassals("france").size(), 0, "Francia ya no tiene a Escocia como vasalla")
	_check(state.is_faction_active("poland"), "Polonia sigue activa tras la liberación")
	# 5) prestigio al conquistador (+15 por región ×2 + 50 por conquista total)
	var england_prestige_after: int = int(state.get_faction("england").get("prestige", 0))
	_check_eq(england_prestige_after - england_prestige_before, 80, "prestigio de Inglaterra: +15×2 regiones +50 conquista total = +80")
	# 6) crónica inmediata
	var chron_ok: bool = false
	var chron_entry: Dictionary = {}
	for ev in state.chronicle:
		if typeof(ev) == TYPE_DICTIONARY and str((ev as Dictionary).get("kind", "")) == "conquest" and str((ev as Dictionary).get("faction", "")) == "scotland":
			chron_ok = true
			chron_entry = ev
	_check(chron_ok, "crónica: entrada inmediata kind='conquest' para Escocia")
	_check(str(chron_entry.get("title", "")).contains("Desaparición de"), "crónica: título 'Desaparición de …'")
	_check(int(chron_entry.get("prestige_gain", 0)) == 50 and str(chron_entry.get("by", "")) == "england", "crónica: conquistador y prestigio +50 registrados")
	var chron_text: String = "\n".join(chron_entry.get("lines", []))
	_check(chron_text.contains("desaparece del mapa") and chron_text.contains("prestigio"), "crónica: texto de desaparición y prestigio")
	# 7) API de leyenda/diplomacia: el fantasma ya no aparece
	_check(not state.is_faction_active("scotland") and not state.get_active_faction_ids().has("scotland"), "API de leyenda: facción activa excluida")
	var dip_api_ok: bool = dip.get_treaties("scotland").is_empty() and dip.get_offers_to("scotland").is_empty()
	_check(dip_api_ok, "API de diplomacia: listados y ofertas filtran facciones desaparecidas")
	# 8) idempotencia
	var again: Dictionary = mil._eliminate_faction("scotland", "england")
	_check(not bool(again.get("ok", true)), "eliminar dos veces la misma facción se rechaza (already_eliminated)")
	# ====================== modo "transferir" ================================
	_reset(1338)
	for rid in ["region_edimburgo", "region_escocia_occidental"]:
		state.get_region(rid)["faction"] = "england"
	state.diplomacy["vassalages"].append({"vassal": "poland", "lord": "scotland", "since_year": 1338, "tribute_per_year": 150})
	var tr_army: Dictionary = mil.spawn_army("scotland", "region_praga", ["militia_spearman"])
	var transfer: Dictionary = mil._eliminate_faction("scotland", "england", "transferir")
	_check(bool(transfer.get("ok", false)), "modo transferir: eliminación manual válida")
	_check_eq(str(transfer.get("mode", "")), "transferir", "modo transferir aplicado")
	_check((transfer.get("vassals_transferred", []) as Array).has("poland"), "modo transferir: Polonia pasa al conquistador")
	_check_eq(dip.get_liege("poland"), "england", "modo transferir: señor de Polonia = Inglaterra")
	_check(dip.is_vassal_of("poland", "england") and dip.get_vassals("england").has("poland"), "modo transferir: vínculo de vasallaje con Inglaterra")
	_check_eq(dip.get_vassals("scotland").size(), 0, "modo transferir: Escocia sin vasallos")
	_check_ge(int(transfer.get("armies_removed", 0)), 1, "modo transferir: el ejército escocés de reserva se disuelve (%d)" % int(transfer.get("armies_removed", 0)))
	_check(mil._army_ref(str(tr_army.get("army_id", ""))).is_empty(), "modo transferir: ejército retirado del mapa")
	var elim_after: Array = state.diplomacy.get("eliminated", [])
	var tr_rec: Dictionary = (elim_after[elim_after.size() - 1] as Dictionary) if not elim_after.is_empty() else {}
	_check_eq(str(tr_rec.get("mode", "")), "transferir", "diplomacy.eliminated registra mode = 'transferir'")
	_check(bool(transfer.get("ok", false)) and state.is_faction_eliminated("scotland"), "modo transferir: Escocia eliminada")


# ---------------------------------------------------------------------------
# C5 — Save v5, roundtrip y migración desde v4
# ---------------------------------------------------------------------------

func _test_save_v5() -> void:
	_begin("C5 · SAVE_VERSION = 6, roundtrip (normal y ai_only) y migración desde v4")
	_check_eq(SaveManager.SAVE_VERSION, 6, "SAVE_VERSION = 6 (R7)")
	save.clear_all_saves()
	# --- roundtrip v5 en partida normal (con 4 trimestres: IA + diplomacia) ---
	_reset(1337)
	for i in range(4):
		engine.end_turn()
	var hash_normal: String = state.canonical_hash()
	_check(bool(save.save_game("r5_v5_normal")), "guardar partida normal en slot r5_v5_normal")
	_check_eq(int(save._read_header("r5_v5_normal").get("version", -1)), 6, "cabecera del save nuevo: versión 6 (R7)")
	_reset(999)
	_check(bool(save.load_game("r5_v5_normal")), "cargar save v5 normal")
	_check_eq(state.canonical_hash(), hash_normal, "roundtrip v5 normal: hash canónico idéntico")
	_check_eq(state.ai_only, false, "roundtrip v5: ai_only = false")
	_check(state.diplomacy.has("eliminated") and (state.diplomacy["eliminated"] as Array).is_empty(), "roundtrip v5: diplomacy.eliminated presente (vacío)")
	_check(state.military.has("ai_year") and state.military.has("conquest_log"), "roundtrip v5: military.ai_year y military.conquest_log presentes")
	# --- roundtrip v5 en modo ai_only (con diplomacia/ejército IA ya actuando) ---
	_reset_ai_only(1337)
	for i in range(8):
		engine.end_turn()
	var hash_ai: String = state.canonical_hash()
	_check(state.ai_only, "ai_only activo en la simulación")
	_check(bool(save.save_game("r5_v5_ai")), "guardar simulación ai_only en slot r5_v5_ai")
	_reset(999)
	_check(bool(save.load_game("r5_v5_ai")), "cargar save v5 ai_only")
	_check_eq(state.canonical_hash(), hash_ai, "roundtrip v5 ai_only: hash canónico idéntico")
	_check(state.ai_only, "roundtrip v5 ai_only: ai_only restaurado = true")
	_check(not (state.military.get("ai_year", {}) as Dictionary).is_empty(), "roundtrip v5 ai_only: military.ai_year restaurado")
	# continuar un trimestre tras cargar = continuar sin cargar
	engine.end_turn()
	var hash_cont_a: String = state.canonical_hash()
	_check(bool(save.load_game("r5_v5_ai")), "recargar save v5 ai_only para continuar")
	engine.end_turn()
	var hash_cont_b: String = state.canonical_hash()
	_check_eq(hash_cont_b, hash_cont_a, "ai_only: cargar y continuar un trimestre reproduce el mismo estado que no cargar")
	# --- migración v4 -> v5: save v4 sin ai_only/eliminated/ai_year/conquest_log ---
	_reset(1337)
	for i in range(2):
		engine.end_turn()
	var v4_state: Dictionary = state.to_dict()
	v4_state.erase("ai_only")
	(v4_state["diplomacy"] as Dictionary).erase("eliminated")
	(v4_state["military"] as Dictionary).erase("ai_year")
	(v4_state["military"] as Dictionary).erase("conquest_log")
	for fv in (v4_state["factions"] as Dictionary).values():
		if typeof(fv) == TYPE_DICTIONARY:
			for ek in ["eliminated", "eliminated_year", "eliminated_by", "eliminated_mode"]:
				(fv as Dictionary).erase(ek)
	# fantasma v4: una facción sin regiones que no consta como eliminada
	for rid in state.get_owned_region_ids("scotland"):
		(v4_state["regions"] as Dictionary)[str(rid)]["faction"] = "england"
	var v4_payload: Dictionary = {
		"header": {"version": 4, "seed": 1337, "player_faction": "france", "year": state.year, "quarter": state.quarter},
		"state": v4_state,
	}
	var v4_path: String = save.get_save_path("r5_v4_fixture")
	var f: FileAccess = FileAccess.open(v4_path, FileAccess.WRITE)
	_check(f != null, "puede escribirse el fixture v4 (sin campos R5)")
	if f != null:
		f.store_string(JSON.stringify(v4_payload))
		f.close()
	_reset(999)
	_check(bool(save.load_game("r5_v4_fixture")), "un save v4 (sin campos R5) carga en R5 sin ruptura")
	_check_eq(state.ai_only, false, "migración v4→v5: ai_only default = false")
	_check(state.diplomacy.has("eliminated") and (state.diplomacy["eliminated"] as Array).is_empty(), "migración v4→v5: diplomacy.eliminated default = []")
	_check(state.military.has("ai_year") and (state.military["ai_year"] as Dictionary).is_empty(), "migración v4→v5: military.ai_year default = {}")
	_check(state.military.has("conquest_log") and (state.military["conquest_log"] as Array).is_empty(), "migración v4→v5: military.conquest_log default = []")
	_check_eq(state.campaign_id, "dos_coronas_1337", "migración v4→v5: conserva la campaña")
	# fantasma v4: sin regiones no es activo, pero tampoco consta como eliminado
	_check(not state.is_faction_active("scotland"), "fantasma v4: facción sin regiones no cuenta como activa")
	_check(not state.is_faction_eliminated("scotland"), "fantasma v4: sin regiones no se marca como eliminada (no hubo conquista registrada)")
	_check(not state.get_active_faction_ids().has("scotland"), "fantasma v4: get_active_faction_ids() la excluye")
	var turn_res: Dictionary = engine.end_turn()
	_check(not turn_res.is_empty(), "migración v4→v5: el turno se resuelve tras cargar (sin ruptura)")
	_check(bool(save.save_game("r5_v5_after_v4")), "volver a guardar tras migrar")
	_check_eq(int(save._read_header("r5_v5_after_v4").get("version", -1)), 6, "v4→v6: al volver a guardar, cabecera versión 6")
	# --- roundtrip v5 con facción eliminada (D-097) ---
	var fx: Dictionary = _prepare_scotland_fixture()
	mil._resolve_field_battle("england", "scotland", "region_edimburgo", [str(fx["eng_id"])], "N1", false, false)
	mil._resolve_field_battle("england", "scotland", "region_escocia_occidental", [str(fx["eng_id"])], "N1", false, false)
	_check(state.is_faction_eliminated("scotland"), "fixture save: Escocia eliminada")
	var hash_elim: String = state.canonical_hash()
	_check(bool(save.save_game("r5_v5_elim")), "guardar save v5 con facción eliminada")
	_reset(999)
	_check(bool(save.load_game("r5_v5_elim")), "cargar save v5 con facción eliminada")
	_check_eq(state.canonical_hash(), hash_elim, "roundtrip v5 con eliminada: hash canónico idéntico")
	_check(state.is_faction_eliminated("scotland") and not state.is_faction_active("scotland"), "roundtrip v5: Escocia sigue eliminada y fuera de activas")
	_check(not state.get_active_faction_ids().has("scotland"), "roundtrip v5: lista de activas sin Escocia")
	_check(mil.get_armies("scotland").is_empty() and mil.get_wars("scotland").is_empty(), "roundtrip v5: sin ejércitos ni guerras de Escocia")
	_check((state.diplomacy.get("eliminated", []) as Array).size() == 1, "roundtrip v5: registro de eliminación conservado")
	save.clear_all_saves()


# ---------------------------------------------------------------------------
# C6 - contrato de integración: intro (textos/ventanas/assets) y efectos UI
# ---------------------------------------------------------------------------

func _test_intro_effects_contract() -> void:
	_begin("C6 · contrato R5 de intro (textos/ventanas/assets) y efectos GK2")
	var texts_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://content/tsb/text/es.json"))
	var intro_texts: Dictionary = {}
	if typeof(texts_raw) == TYPE_DICTIONARY:
		var secs: Variant = (texts_raw as Dictionary).get("sections", {})
		if typeof(secs) == TYPE_DICTIONARY:
			var intro_v: Variant = (secs as Dictionary).get("intro", {})
			if typeof(intro_v) == TYPE_DICTIONARY:
				intro_texts = intro_v
	_check_eq(str(intro_texts.get("act_1", "")), "1337 — Por la corona de Francia, dos reinos entran en guerra.", "intro.act_1 exacto en es.json")
	_check_eq(str(intro_texts.get("act_2", "")), "1346–1351 — En Crécy cae la caballería; la peste diezma ambos reinos.", "intro.act_2 exacto en es.json")
	_check_eq(str(intro_texts.get("act_3", "")), "Dos coronas exhaustas... un soberano se alza a forjar su destino.", "intro.act_3 exacto en es.json")
	_check_eq(str(intro_texts.get("hint", "")), "Pulsa cualquier tecla para continuar", "intro.hint exacto en es.json")
	var intro_src: String = FileAccess.get_file_as_string("res://ui/screens/intro_screen.gd")
	_check(intro_src.contains("VideoStreamPlayer") and intro_src.contains("intro_final.ogv"), "intro_screen usa VideoStreamPlayer con intro_final.ogv")
	_check(intro_src.contains("intro.act_1") and intro_src.contains("intro.act_2") and intro_src.contains("intro.act_3"), "intro_screen lee los tres textos desde es.json")
	_check(intro_src.contains("0.8") and intro_src.contains("7.0") and intro_src.contains("8.8") and intro_src.contains("14.8") and intro_src.contains("16.8") and intro_src.contains("22.4"), "intro_screen declara las ventanas exactas 0.8-7.0 / 8.8-14.8 / 16.8-22.4")
	_check(intro_src.contains("skip") and (intro_src.contains("KEY") or intro_src.contains("keycode")) and intro_src.contains("MouseButton"), "intro_screen implementa skip por tecla y clic")
	_check(intro_src.contains("C9A227") or intro_src.to_lower().contains("c9a227"), "intro_screen usa el dorado #C9A227")
	_check(intro_src.contains("Liberation Serif"), "intro_screen declara Liberation Serif")
	var man: Dictionary = _read_json("res://content/tsb/art/manifest.json")
	_check_eq((man.get("assets", []) as Array).size(), 154, "manifest.assets sigue en 154 (R2 + corte)")
	var vi: Variant = man.get("video_intro", {})
	var intro_final_ok: bool = false
	var intro_playable_ok: bool = false
	if typeof(vi) == TYPE_DICTIONARY:
		for av in ((vi as Dictionary).get("assets", []) as Array):
			if typeof(av) == TYPE_DICTIONARY:
				if str((av as Dictionary).get("kind", "")) == "intro_final":
					intro_final_ok = str((av as Dictionary).get("path", "")) == "video/intro/intro_final.mp4" and bool((av as Dictionary).get("approved", false)) == true and str((av as Dictionary).get("approval_note", "")).find("Apruebo el video del intro") >= 0
				if str((av as Dictionary).get("kind", "")) == "intro_playable":
					intro_playable_ok = str((av as Dictionary).get("path", "")) == "video/intro/intro_final.ogv" and bool((av as Dictionary).get("approved", false)) == true and str((av as Dictionary).get("approval_note", "")).find("Apruebo el video del intro") >= 0
	_check(intro_final_ok and intro_playable_ok and bool((vi as Dictionary).get("approved", false)) == true, "manifest.video_intro registra intro_final.mp4 y el derivado intro_final.ogv (approved:true + approval_note)")
	_check(FileAccess.file_exists("res://content/tsb/art/video/intro/intro_final.mp4") and FileAccess.file_exists("res://content/tsb/art/video/intro/intro_final.ogv"), "existen intro_final.mp4 y intro_final.ogv")
	_check(FileAccess.file_exists("res://ui/r5_map_effects.gd") and FileAccess.file_exists("res://ui/r5_march_planner.gd") and FileAccess.file_exists("res://ui/r5_battle_smoke.gd"), "módulos de efectos GK2 R5 existen")
	var map_src: String = FileAccess.get_file_as_string("res://ui/screens/map_screen.gd") + FileAccess.get_file_as_string("res://ui/map_view.gd")
	var battle_src: String = FileAccess.get_file_as_string("res://ui/screens/battle_screen.gd")
	_check(map_src.contains("play_march") and map_src.contains("R5MapEffects") and map_src.contains("R5MarchPlanner"), "mapa N2 integra marcha e iconos de ejército (R5)")
	_check(battle_src.contains("r5_battle_smoke") or battle_src.contains("BattleSmokeOverlay"), "batalla N3 integra el humo (R5)")
	var met_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://docs/qa/evidence/r5/effects_metrics.json"))
	_check(typeof(met_raw) == TYPE_DICTIONARY and int((met_raw as Dictionary).get("failed", 1)) == 0 and int((met_raw as Dictionary).get("passed", 0)) >= 90, "efectos: QA visual sin fallos (effects_metrics.json)")
	var smoke_log: String = FileAccess.get_file_as_string("res://docs/qa/evidence/r5/ui_smoke_r5.log") if FileAccess.file_exists("res://docs/qa/evidence/r5/ui_smoke_r5.log") else ""
	_check(smoke_log.contains("GK2F_R5_UI_SMOKE_OK") and smoke_log.contains("PASS=240 FAIL=0"), "intro: UI smoke R5 verde (240/0, skip y textos)")
