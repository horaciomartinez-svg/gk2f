extends SceneTree
## Harness R4 — Familia, Diplomacia y Gobernadores.
## Uso: Godot --headless --path . --script res://tests/run_r4_tests.gd
## No modifica los harnesses R1/R2/R3. Autoloads reales State/Save/Engine/Economy/
## Military/Family/Diplomacy/UI. Aserciones numeradas R4-001…R4-NNN.

const DATA_DIR := "res://content/tsb/data/"
const SCHEMA_DIR := "res://content/tsb/schema/"
const TEXT_PATH := "res://content/tsb/text/es.json"
const FAMILY_PATH := "res://content/tsb/data/family.json"
const DIPLOMACY_PATH := "res://content/tsb/data/diplomacy.json"
const MILITARY_PATH := "res://content/tsb/data/military.json"
const ART_DIR := "res://content/tsb/art/"
const R4_ERROR_CODES := ["no_suitor", "no_children", "relation_too_low", "already_allied", "treaty_active", "peace_forced", "vassal_too_weak", "at_war", "invalid_character", "character_busy", "no_governor", "no_commander"]
const R4_FAMILY_KINDS := ["marriage", "education", "plague", "death", "majority", "regency_end", "no_heir", "ruler_death", "succession", "birth"]
const R4_DIPLOMACY_KINDS := ["alliance", "tribute", "vassal", "bribe", "peace", "peace_broken", "peace_offer", "alliance_offer", "tribute_offer", "governor", "governor_removed", "commander", "commander_removed", "treaty_expired", "tribute_paid", "tribute_received", "tribute_default", "vassal_tribute"]
const R4_HELP_KEYS := ["family", "family_marriage", "family_educate", "family_tree", "diplomacy", "diplomacy_alliance", "diplomacy_tribute", "diplomacy_vassal", "diplomacy_bribe", "diplomacy_peace", "governors", "governors_governor", "governors_commander"]

var state: GameState
var save: SaveManager
var engine: TurnEngine
var eco: EconomySystem
var mil: MilitarySystem
var fam: FamilySystem
var dip: DiplomacySystem
var ui: UIManager
var validator: RefCounted
var _rules_backup: Dictionary = {}

var _num: int = 0
var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _begin(title: String) -> void:
	print("\n=== R4 TEST: %s ===" % title)


func _emit(ok: bool, name: String, detail: String = "") -> void:
	_num += 1
	if ok:
		_passed += 1
		print("  PASS [R4-%03d] %s" % [_num, name])
	else:
		_failed += 1
		var line: String = "[R4-%03d] %s%s" % [_num, name, (" — " + detail) if detail != "" else ""]
		_failures.append(line)
		print("  FAIL %s" % line)


func _check(condition: bool, name: String) -> void:
	_emit(condition, name)


func _check_eq(actual: Variant, expected: Variant, name: String) -> void:
	_emit(_equal(actual, expected), name, "esperado=%s actual=%s" % [str(expected), str(actual)])


func _check_close(actual: float, expected: float, tolerance: float, name: String) -> void:
	_emit(absf(actual - expected) <= tolerance, name, "esperado≈%s actual=%s tol=%s" % [str(expected), str(actual), str(tolerance)])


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


func _reset(seed_value: int = 1337) -> void:
	engine.start_new_game("france", seed_value, "principiante")


func _ti() -> int:
	return (state.year - 1337) * 4 + (state.quarter - 1)


func _cat_text(result: Dictionary, cat_id: String) -> String:
	var out: String = ""
	for cv in (result.get("categories", []) as Array):
		if typeof(cv) == TYPE_DICTIONARY and str((cv as Dictionary).get("id", "")) == cat_id:
			for line in ((cv as Dictionary).get("lines", []) as Array):
				out += str(line) + "\n"
	return out


func _cat_lines(result: Dictionary, cat_id: String) -> Array:
	for cv in (result.get("categories", []) as Array):
		if typeof(cv) == TYPE_DICTIONARY and str((cv as Dictionary).get("id", "")) == cat_id:
			return ((cv as Dictionary).get("lines", []) as Array).duplicate(true)
	return []


func _freeze_dynasty() -> void:
	# Fixture de sucesión: sin muertes aleatorias (solo edad >= 85), sin peste y
	# sin nacimientos (fertility 0.0). Se modifica rules en _data["rules"] (la
	# misma referencia que usa _cfg) y se restaura al terminar.
	var data: Dictionary = fam.get("_data") if typeof(fam.get("_data")) == TYPE_DICTIONARY else {}
	var rules: Dictionary = data.get("rules", {}) if typeof(data.get("rules")) == TYPE_DICTIONARY else {}
	if rules.is_empty():
		return
	_rules_backup = rules.duplicate(true)
	fam.set("_rules", rules)
	for band_v in (rules.get("mortality", []) as Array):
		if typeof(band_v) == TYPE_DICTIONARY:
			var band: Dictionary = band_v
			if int(band.get("min_age", 0)) < 85:
				band["rate"] = 0.0
	if typeof(rules.get("plague")) == TYPE_DICTIONARY:
		(rules["plague"] as Dictionary)["annual_chance"] = 0.0
	for fid in state.dynasty.get("factions", {}).keys():
		(state.dynasty["factions"][str(fid)] as Dictionary)["fertility"] = 0.0


func _thaw_dynasty() -> void:
	if _rules_backup.is_empty():
		return
	var data: Dictionary = fam.get("_data") if typeof(fam.get("_data")) == TYPE_DICTIONARY else {}
	var restored: Dictionary = _rules_backup.duplicate(true)
	data["rules"] = restored
	fam.set("_rules", restored)
	_rules_backup = {}


func _go_to_q4() -> void:
	var guard: int = 0
	while state.quarter != 4 and guard < 5:
		engine.end_turn()
		guard += 1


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
	ui = root.get_node("UI") as UIManager
	if state == null or save == null or engine == null or eco == null or mil == null or fam == null or dip == null or ui == null:
		print("R4_HARNESS_FATAL: autoloads ausentes")
		quit(1)
		return
	save.clear_all_saves()
	_test_data()
	_test_family_core()
	_test_inheritance()
	_test_diplomacy_core()
	_test_governors_commanders_support()
	_test_orders_rejections()
	_test_save_v4()
	_test_ai()
	_test_texts()
	_test_art()
	_test_governance()
	_test_audit_regressions()

	print("\n=== R4 HARNESS SUMMARY ===")
	print("PASS=%d FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		print("R4_FAILURES:")
		for f in _failures:
			print("  " + f)
		print("R4_HARNESS_FAILED")
		quit(1)
	else:
		print("R4_HARNESS_OK")
		quit(0)


# ---------------------------------------------------------------------------
# C1 — datos, schemas y coherencia
# ---------------------------------------------------------------------------

func _test_data() -> void:
	_begin("C1 · family.json / diplomacy.json, schemas y coherencia con military.json")
	var e1: Array = _validate_file("family.json", "family.schema.json")
	_check(e1.is_empty(), "family.json valida contra family.schema.json (%s)" % str(e1.slice(0, 3)))
	var e2: Array = _validate_file("diplomacy.json", "diplomacy.schema.json")
	_check(e2.is_empty(), "diplomacy.json valida contra diplomacy.schema.json (%s)" % str(e2.slice(0, 3)))
	var e3: Array = _validate_file("military.json", "military.schema.json")
	_check(e3.is_empty(), "military.json (con vigor en comandantes) valida contra su schema (%s)" % str(e3.slice(0, 3)))
	var fam_data: Dictionary = _read_json(FAMILY_PATH)
	var dip_data: Dictionary = _read_json(DIPLOMACY_PATH)
	var mil_data: Dictionary = _read_json(MILITARY_PATH)
	var facs_data: Dictionary = _read_json(DATA_DIR + "factions.json")
	var fac_ids: Array = []
	for fv in (facs_data.get("factions", []) as Array):
		fac_ids.append(str((fv as Dictionary).get("id", "")))
	fac_ids.sort()
	_check_eq(fac_ids.size(), 14, "14 facciones en el pack")
	var rules: Dictionary = fam_data.get("rules", {})
	_check_eq(int(rules.get("majority_age", 0)), 16, "mayoría de edad = 16")
	_check_eq(int(rules.get("marriage_min_age", 0)), 16, "edad mínima de matrimonio = 16")
	_check_eq(int(rules.get("max_children", 0)), 6, "máximo de hijos = 6")
	_check_eq(int(rules.get("adult_base_command", 0)), 50, "Mando base adulto = 50")
	_check_eq(int(rules.get("command_experience_cap", 0)), 12, "tope de experiencia de Mando = 12")
	var reg: Dictionary = rules.get("regency", {})
	_check_eq(int(reg.get("command_penalty", 0)), 12, "regencia: penalización de Mando = 12")
	_check_eq(int(reg.get("prestige_penalty", 0)), 5, "regencia: penalización de prestigio = 5")
	var mar: Dictionary = rules.get("marriage", {})
	_check_eq(int(mar.get("relation_bonus", 0)), 25, "matrimonio: +25 de relación")
	_check_eq(int(mar.get("duration_years", 0)), 3, "matrimonio: 3 años")
	_check(bool((rules.get("succession", {}) as Dictionary).get("spouse_excluded", false)), "sucesión: cónyuge excluido (D-068f)")
	var mort: Array = rules.get("mortality", [])
	_check_eq(mort.size(), 9, "tabla de mortalidad con 9 bandas")
	var mort_ok: bool = true
	var prev_max: int = -1
	var last_rate_1: bool = false
	for band_v in mort:
		var band: Dictionary = band_v
		if int(band.get("min_age", -1)) != prev_max + 1:
			mort_ok = false
		prev_max = int(band.get("max_age", -1))
		var rate: float = float(band.get("rate", 0.0))
		if rate < 0.0 or rate > 1.0:
			mort_ok = false
		if int(band.get("min_age", -1)) >= 85 and is_equal_approx(rate, 1.0):
			last_rate_1 = true
	_check(mort_ok and prev_max >= 120 and last_rate_1, "tabla de mortalidad continua 0..120 y tasa 1,0 desde los 85")
	var pl: Dictionary = rules.get("plague", {})
	_check_close(float(pl.get("annual_chance", 0.0)), 0.05, 0.0001, "peste: probabilidad anual 0,05")
	_check_close(float(pl.get("mortality_add", 0.0)), 0.08, 0.0001, "peste: +0,08 de mortalidad")
	var edu: Dictionary = rules.get("education", {})
	_check_eq(edu.size(), 3, "3 formaciones educativas")
	_check_eq(int((edu.get("marcial", {}) as Dictionary).get("command_bonus", 0)), 6, "marcial: Mando +6")
	_check_eq(int((edu.get("marcial", {}) as Dictionary).get("vigor_bonus", 0)), 2, "marcial: vigor +2")
	_check_eq(int((edu.get("marcial", {}) as Dictionary).get("prestige_on_majority", 0)), 1, "marcial: prestigio +1 a la mayoría")
	_check_eq(int((edu.get("marcial", {}) as Dictionary).get("prestige_on_inherit", 0)), 0, "marcial: prestigio +0 al heredar")
	_check_eq(int((edu.get("cortesana", {}) as Dictionary).get("command_bonus", 0)), 2, "cortesana: Mando +2")
	_check_eq(int((edu.get("cortesana", {}) as Dictionary).get("prestige_on_inherit", 0)), 5, "cortesana: prestigio +5 al heredar")
	_check_eq(int((edu.get("eclesiastica", {}) as Dictionary).get("command_bonus", 0)), 0, "eclesiástica: Mando +0")
	_check_eq(int((edu.get("eclesiastica", {}) as Dictionary).get("prestige_on_inherit", 0)), 8, "eclesiástica: prestigio +8 al heredar")
	var fam_factions: Dictionary = fam_data.get("factions", {})
	_check_eq(fam_factions.size(), 14, "family.json define las 14 facciones")
	var commanders: Dictionary = mil_data.get("commanders", {})
	var coherence: bool = true
	var coh_bad: Array = []
	var portraits_ok: bool = true
	for fid in fac_ids:
		if not fam_factions.has(fid):
			coherence = false
			coh_bad.append(fid + ":falta")
			continue
		var fac: Dictionary = fam_factions[fid]
		var r: Dictionary = fac.get("ruler", {})
		var mc: Dictionary = commanders.get(fid, {})
		if str(r.get("name", "")) != str(mc.get("name", "")) or int(r.get("command", -1)) != int(mc.get("command", -2)):
			coherence = false
			coh_bad.append(fid + ":nombre/Mando")
		if int(r.get("vigor", -1)) != int(mc.get("vigor", -2)) or int(r.get("vigor_max", -1)) != int(mc.get("vigor_max", -2)):
			coherence = false
			coh_bad.append(fid + ":vigor")
		if int(r.get("vigor", 0)) > int(r.get("vigor_max", 0)) or int(r.get("vigor_max", 0)) <= 0:
			coherence = false
			coh_bad.append(fid + ":rango vigor")
		if int(r.get("age", 0)) < 16:
			coherence = false
			coh_bad.append(fid + ":edad")
		if str(r.get("portrait", "")) != str(mc.get("portrait", "")):
			coherence = false
			coh_bad.append(fid + ":retrato")
		if str(r.get("portrait", "")) != "" and not FileAccess.file_exists("res://content/tsb/art/" + str(r.get("portrait", ""))):
			portraits_ok = false
		if (fac.get("courtiers", []) as Array).size() < 1:
			coherence = false
			coh_bad.append(fid + ":cortesanos")
		if (fac.get("relatives", []) as Array).size() < 1:
			coherence = false
			coh_bad.append(fid + ":parientes")
	_check(coherence, "los 14 gobernantes coinciden con military.json (nombre, Mando, vigor, retrato, edad, corte) %s" % str(coh_bad.slice(0, 4)))
	_check(portraits_ok, "los 14 retratos de los gobernantes existen en content/tsb/art/")
	var fr: Dictionary = fam_factions.get("france", {})
	_check(str((fr.get("ruler", {}) as Dictionary).get("name", "")) == "Felipe VI de Valois", "Francia: Felipe VI de Valois")
	_check_eq(int((fr.get("ruler", {}) as Dictionary).get("command", 0)), 74, "Francia: Mando 74")
	_check(not (fr.get("spouse", {}) as Dictionary).is_empty(), "Francia: cónyuge definido")
	_check_eq((fr.get("children", []) as Array).size(), 2, "Francia: 2 hijos")
	_check_eq(int(((fr.get("courtiers", []) as Array)[0] as Dictionary).get("command", 0)), 84, "Francia: cortesano con Mando 84")
	_check_eq(int(((fr.get("courtiers", []) as Array)[1] as Dictionary).get("command", 0)), 60, "Francia: cortesano con Mando 60")
	var no_spouse_with_rel: int = 0
	for fid in fac_ids:
		var fac2: Dictionary = fam_factions[fid]
		if typeof(fac2.get("spouse")) != TYPE_DICTIONARY and (fac2.get("relatives", []) as Array).size() > 0:
			no_spouse_with_rel += 1
	_check(no_spouse_with_rel >= 1, "hay facciones sin cónyuge con pariente de la casa para el fallback (%d)" % no_spouse_with_rel)
	# diplomacia
	var rel: Dictionary = dip_data.get("relations", {})
	var pairs: Array = rel.get("pairs", [])
	_check_eq(int(rel.get("default", 9)), 0, "relaciones por defecto = 0")
	var seen: Dictionary = {}
	var pair_ok: bool = true
	var rel_range_ok: bool = true
	for pv in pairs:
		var arr: Array = pv
		if arr.size() != 3:
			pair_ok = false
			continue
		var a: String = str(arr[0])
		var b: String = str(arr[1])
		if a == b or not fac_ids.has(a) or not fac_ids.has(b):
			pair_ok = false
		var key: String = (a + "|" + b) if a < b else (b + "|" + a)
		if seen.has(key):
			pair_ok = false
		seen[key] = true
		if int(arr[2]) < -100 or int(arr[2]) > 100:
			rel_range_ok = false
	_check(pair_ok and pairs.size() >= 20, "relations.pairs: %d pares válidos, simétricos y sin duplicados" % pairs.size())
	_check(rel_range_ok, "relaciones iniciales dentro de [-100, +100]")
	var acc: Dictionary = dip_data.get("acceptance", {})
	for k in ["marriage", "alliance", "tribute", "vassal", "peace"]:
		_check(acc.has(k) and (acc[k] as Dictionary).has("threshold") and (acc[k] as Dictionary).has("base"), "tabla de aceptación '%s' con base y umbral" % k)
	_check_eq(int((dip_data.get("alliance", {}) as Dictionary).get("min_years", 0)), 1, "alianza: mínimo 1 año")
	_check_eq(int((dip_data.get("alliance", {}) as Dictionary).get("max_years", 0)), 5, "alianza: máximo 5 años")
	_check_eq(int((dip_data.get("bribe", {}) as Dictionary).get("cost_gold", 0)), 200, "soborno: coste 200 oro")
	_check_eq(int((dip_data.get("bribe", {}) as Dictionary).get("base_relation_gain", 0)), 20, "soborno: ganancia base +20")
	_check_close(float((dip_data.get("bribe", {}) as Dictionary).get("diminishing", 0.0)), 0.5, 0.0001, "soborno: rendimiento decreciente ×0,5")
	var peace: Dictionary = dip_data.get("peace", {})
	_check_eq(int(peace.get("forced_years", 0)), 5, "paz forzosa: 5 años")
	_check_eq(int(peace.get("break_prestige_penalty", 0)), 20, "romper paz: −20 prestigio")
	_check_eq(int(peace.get("break_relation_penalty", 0)), 30, "romper paz: −30 relación")
	_check_eq(int(peace.get("break_support_penalty", 0)), 10, "romper paz: −10 apoyo")
	_check_close(float((dip_data.get("governor", {}) as Dictionary).get("bonus_production", 0.0)), 0.10, 0.0001, "gobernador: +10 % de producción")
	_check_eq(int((dip_data.get("governor", {}) as Dictionary).get("pg_cost", 0)), 1, "gobernador: 1 PG")
	_check_eq(int((dip_data.get("commander", {}) as Dictionary).get("pg_cost", 0)), 1, "comandante: 1 PG")
	_check_eq(int((dip_data.get("vassal", {}) as Dictionary).get("pg_cost", 0)), 2, "vasallaje: 2 PG")
	_check_close(float((dip_data.get("vassal", {}) as Dictionary).get("min_power_ratio", 0.0)), 2.0, 0.0001, "vasallaje: ratio mínimo de potencia 2,0")
	_check_eq(int((dip_data.get("vassal", {}) as Dictionary).get("tribute_per_year", 0)), 150, "vasallaje: tributo anual 150 oro")
	var sup: Dictionary = dip_data.get("support", {})
	_check_eq(int(sup.get("initial", 0)), 50, "apoyo inicial 50")
	_check_eq(int(sup.get("low_threshold", 0)), 25, "umbral bajo de apoyo = 25")
	_check_eq(int(sup.get("high_threshold", 0)), 75, "umbral alto de apoyo = 75")
	_check_eq(int(sup.get("low_pg_penalty", 0)), 2, "apoyo bajo: −2 PG máximos")
	_check_eq(int(sup.get("high_annual_prestige", 0)), 3, "apoyo alto: +3 prestigio anual")
	# estado inicial de campaña
	_reset()
	_check_eq(str(fam.get_ruler("france").get("name", "")), "Felipe VI de Valois", "estado: gobernante de Francia")
	_check_eq(dip.get_support("france"), 50, "estado: apoyo inicial de Francia = 50")
	_check_eq(dip.get_relation("france", "england"), -60, "estado: relación Francia–Inglaterra = −60")
	_check_eq(dip.get_relation("england", "france"), -60, "estado: relación simétrica (Inglaterra–Francia = −60)")
	_check_eq(dip.get_relation_status("france", "england"), "hostile", "estado: Francia–Inglaterra = hostil")
	_check_eq(dip.get_relation("france", "scotland"), 45, "estado: relación Francia–Escocia = +45")
	_check_eq(dip.get_relation_status("france", "scotland"), "friendly", "estado: Francia–Escocia = cordial")
	_check_eq(fam.get_children_of("france").size(), 2, "estado: 2 hijos de Francia")
	_check_eq(str(fam.get_spouse("france").get("name", "")), "Juana de Borgoña", "estado: cónyuge de Francia")
	_check_eq(fam.get_minor_children("france").size(), 1, "estado: 1 hijo menor de Francia (Juan, 12)")
	var heir: Dictionary = fam.get_heir("france")
	_check_eq(str(heir.get("name", "")), "Juana", "estado: heredera de Francia = Juana")
	_check_eq(int(heir.get("command", 0)), 54, "estado: Mando esperado de Juana (18, cortesana) = 54")
	_check(not bool(heir.get("regency", true)), "estado: Juana no es regencia")
	_check_eq(fam.get_majority_age(), 16, "estado: mayoría de edad 16")
	_check_eq(fam.get_education_ids().size(), 3, "estado: 3 formaciones")
	_check_eq(fam.get_education_name("marcial"), "Marcial", "estado: nombre de la formación marcial")
	var tree: Dictionary = fam.get_tree_data("france")
	_check(tree.has("ruler") and tree.has("heir") and tree.has("spouse"), "estado: get_tree_data devuelve ruler/heir/spouse")
	_check_eq(fam.get_council_actions().size(), 3, "Family.get_council_actions devuelve 3 acciones")
	_check_eq(dip.get_council_actions().size(), 5, "Diplomacy.get_council_actions devuelve 5 acciones")
	_check_eq(fam.get_ruler_portrait_path("france"), "res://content/tsb/art/portraits/philippe_vi_de_valois.png", "estado: retrato TSB del gobernante de Francia")


# ---------------------------------------------------------------------------
# C2/C4 — Familia (educación, matrimonio, eventos, boletín)
# ---------------------------------------------------------------------------

func _test_family_core() -> void:
	_begin("C2/C4 · Familia: educar, matrimonio aceptado/rechazado/viudo y eventos")
	_reset()
	# --- educar ---
	var pg0: int = engine.get_pg_remaining()
	var ed: Dictionary = fam.educate("france", "france_child_2", "marcial")
	_check(bool(ed.get("ok", false)), "educar a Juan (12) en marcial: aceptado")
	_check_eq(str(fam.get_character("france", "france_child_2").get("education", "")), "marcial", "Juan queda con formación marcial")
	_check_eq(engine.get_pg_remaining(), pg0 - 1, "educar consume 1 PG")
	var ed2: Dictionary = fam.educate("france", "france_child_2", "marcial")
	_check_eq(str(ed2.get("reason", "")), "order_used", "repetir la educación del mismo hijo en el trimestre: order_used")
	var ed3: Dictionary = fam.educate("france", "france_child_1", "marcial")
	_check_eq(str(ed3.get("reason", "")), "invalid_character", "educar a un hijo adulto: invalid_character")
	var ed4: Dictionary = fam.educate("france", "france_child_2", "magia")
	_check_eq(str(ed4.get("reason", "")), "invalid_argument", "formación inexistente: invalid_argument")
	var ed5: Dictionary = fam.educate("france", "no_existe", "marcial")
	_check_eq(str(ed5.get("reason", "")), "invalid_character", "hijo inexistente: invalid_character")
	# --- matrimonio rechazado: Francia → Inglaterra ---
	_reset()
	pg0 = engine.get_pg_remaining()
	var bad: Dictionary = fam.marry("france", "england", "france_child_1")
	_check_eq(str(bad.get("reason", "")), "relation_too_low", "boda Francia→Inglaterra rechazada (relation_too_low)")
	# R7 §5: Francia arranca con army_home_france (3 batallones) en Île-de-France;
	# su poder entra en la puntuación diplomática (antes 19 sin ejército inicial).
	_check_eq(int(bad.get("score", 0)), 34, "R7: puntuación de boda Francia→Inglaterra = 34 (incluye poder del ejército inicial)")
	_check_eq(int(bad.get("threshold", 0)), 50, "umbral de boda = 50")
	_check_eq(dip.get_relation("france", "england"), -60, "rechazo de boda: relación intacta (−60)")
	_check_eq(engine.get_pg_remaining(), pg0, "rechazo de boda: no gasta PG")
	_check(dip.get_marriages("france").is_empty(), "rechazo de boda: sin matrimonio registrado")
	# --- matrimonio aceptado: Francia → Escocia ---
	var ok: Dictionary = fam.marry("france", "scotland", "france_child_1")
	_check(bool(ok.get("ok", false)), "boda Francia→Escocia aceptada")
	_check_eq(int(ok.get("relation_after", 0)), 70, "boda: relation_after = 70 (45+25)")
	_check_eq(dip.get_relation("france", "scotland"), 70, "boda: relación Francia–Escocia 45→70 (+25)")
	_check_eq(dip.get_support("france"), 54, "boda: apoyo 50→54 (+4)")
	_check_eq(engine.get_pg_remaining(), pg0 - 1, "boda aceptada: consume 1 PG")
	var mars: Array = dip.get_marriages("france")
	_check_eq(mars.size(), 1, "boda: 1 matrimonio registrado")
	_check_eq(str((mars[0] as Dictionary).get("child_id", "")), "france_child_1", "boda: hijo enlazado = france_child_1")
	_check_eq(int((mars[0] as Dictionary).get("years_remaining", -1)), 3, "boda: cuenta regresiva = 3 años")
	_check_eq(int((mars[0] as Dictionary).get("until_year", -1)), 1340, "boda: until_year = 1340")
	_check(bool(fam.get_character("france", "france_child_1").get("married", false)), "boda: Juana marcada como casada")
	var again: Dictionary = fam.marry("france", "scotland", "france_child_1")
	_check_eq(str(again.get("reason", "")), "order_used", "repetir la misma boda: order_used")
	var nos: Dictionary = fam.marry("france", "papacy", "france_child_2")
	_check_eq(str(nos.get("reason", "")), "no_suitor", "hijo menor no casadero: no_suitor")
	var nos2: Dictionary = fam.marry("france", "papacy", "")
	_check_eq(str(nos2.get("reason", "")), "no_suitor", "sin hijos casaderos y con cónyuge: no_suitor")
	# --- viudo: el gobernante se casa ---
	_reset()
	state.dynasty["factions"]["france"]["spouse"] = {}
	state.dynasty["factions"]["france"]["ruler"]["married"] = false
	state.dynasty["factions"]["france"]["children"] = []
	var wid: Dictionary = fam.marry("france", "scotland", "")
	_check(bool(wid.get("ok", false)), "gobernante viudo: boda aceptada")
	_check_eq(str(wid.get("child_id", "")), "ruler", "viudo: selector = ruler")
	_check(not fam.get_spouse("france").is_empty(), "viudo: se crea nuevo cónyuge")
	_check(bool(fam.get_ruler("france").get("married", false)), "viudo: gobernante marcado como casado")
	_check_eq(dip.get_relation("france", "scotland"), 70, "viudo: relación 45→70")
	# --- Q1..Q3 no consumen RNG por familia; Q4 sí (eventos anuales) ---
	_reset()
	var rng0: int = state.rng_position
	var rq1: Dictionary = fam.resolve_quarter()
	_check(rq1.get("events", []).is_empty() or typeof(rq1.get("events", [])) == TYPE_ARRAY, "Q1: resolve_quarter devuelve events (array)")
	_check_eq(state.rng_position, rng0, "Q1: family.resolve_quarter no consume RNG")
	_check_eq(int(rq1.get("births", -1)), 0, "Q1: sin nacimientos")
	_reset()
	state.quarter = 4
	rng0 = state.rng_position
	var rq4: Dictionary = fam.resolve_quarter()
	_check(state.rng_position > rng0, "Q4: family.resolve_quarter consume el RNG persistido (%d→%d)" % [rng0, state.rng_position])
	_check(int(rq4.get("births", 0)) >= 1, "Q4 semilla 1337: nace Carlos en Francia (%d nacimientos)" % int(rq4.get("births", 0)))
	_check(fam.get_children_of("france").size() == 3, "Q4: Francia pasa a 3 hijos")
	_check_eq(str(fam.get_children_of("france")[2].get("name", "")), "Carlos", "Q4: nombre del recién nacido = Carlos (pool de nombres)")
	var juana: Dictionary = fam.get_character("france", "france_child_1")
	_check_eq(int(juana.get("command", 0)), 52, "Q4: Juana alcanza la mayoría y queda con Mando 52 (cortesana)")
	_check(bool(juana.get("educated", false)), "Q4: Juana queda educada")
	_check_eq(state.prestige, 82, "Q4: prestigio de Francia 80→82 por la mayoría de Juana")
	var fl: Dictionary = fam.build_bulletin_lines()
	var ev_text: String = "\n".join(fl.get("events", []))
	var an_text: String = "\n".join(fl.get("annual", []))
	_check(ev_text.contains("Nace Carlos"), "boletín de familia: «Nace Carlos…»")
	_check(ev_text.contains("Juana alcanza la mayoría de edad"), "boletín de familia: mayoría de Juana")
	_check(an_text.contains("Nace Carlos en Reino de Francia"), "crónica anual: nacimiento de Carlos")
	# --- boletín real vía end_turn (Q4): apoyo, familia y crónica ---
	_reset()
	_go_to_q4()
	fam.educate("france", "france_child_2", "marcial")
	var res: Dictionary = engine.end_turn()
	# (end_turn acaba de resolver Q4 y avanzar a 1338 Q1)
	var actions_text: String = _cat_text(res, "actions")
	var events_text: String = _cat_text(res, "events")
	var support_text: String = _cat_text(res, "support")
	_check(actions_text.contains("Se elige la formación Marcial para Juan."), "boletín Acciones: formación de Juan")
	_check(events_text.contains("Nace Carlos"), "boletín Eventos: nacimiento de Carlos")
	_check(events_text.contains("Juana alcanza la mayoría de edad"), "boletín Eventos: mayoría de Juana")
	_check(support_text.contains("Apoyo popular:"), "boletín Apoyo: línea propia de apoyo popular")
	_check_eq(state.chronicle.size(), 1, "crónica: 1 entrada anual tras Q4")
	if state.chronicle.size() == 1:
		var ch_text: String = "\n".join((state.chronicle[0] as Dictionary).get("lines", []))
		_check(ch_text.contains("Nace Carlos en Reino de Francia"), "crónica 1337: nacimiento de Carlos")
		_check(ch_text.contains("Formación Marcial para Juan"), "crónica 1337: formación de Juan")
		_check(ch_text.contains("Apoyo popular:"), "crónica 1337: línea de apoyo popular")
	_check(int(res.get("economy_result", {}).get("family", {}).get("births", 0)) >= 1, "economy_result.family: nacimientos registrados en el mundo (%d)" % int(res.get("economy_result", {}).get("family", {}).get("births", 0)))
	_check(state.dynasty.get("quarter_events", []).is_empty(), "quarter_events vacío tras begin_turn del trimestre siguiente")
	# --- muestra R1: campaign_only ---
	engine.start_new_game("francia", 1337, "principiante")
	var cm: Dictionary = fam.marry("francia", "france", "x")
	_check_eq(str(cm.get("reason", "")), "campaign_only", "muestra R1: family.marry → campaign_only")
	var ce: Dictionary = fam.educate("francia", "x", "marcial")
	_check_eq(str(ce.get("reason", "")), "campaign_only", "muestra R1: family.educate → campaign_only")
	_check(fam.get_ruler("francia").is_empty(), "muestra R1: sin gobernante dinástico")
	_check_eq(fam.get_council_actions().size(), 3, "muestra R1: Familia conserva 3 acciones (deshabilitadas en UI)")
	_reset()


# ---------------------------------------------------------------------------
# C2/C5 — Herencia, regencia, fallback D-068f, peste, muerte y apoyo
# ---------------------------------------------------------------------------

func _test_inheritance() -> void:
	_begin("C2/C5 · Herencia adulta (Juana 19 · Mando 55), regencia (44→56) y fallback sin cónyuge (D-068f)")
	# 1) Herencia adulta: gobernante 85; Juana 18 (→19) y Juan 12; cónyuge vivo excluido
	_reset()
	_freeze_dynasty()
	_go_to_q4()
	state.dynasty["factions"]["france"]["ruler"]["age"] = 85
	var r_before: int = state.rng_position
	var res: Dictionary = fam.resolve_quarter()
	var new_ruler: Dictionary = fam.get_ruler("france")
	_check_eq(str(new_ruler.get("name", "")), "Juana", "herencia adulta: hereda Juana (hija mayor adulta)")
	_check_eq(int(new_ruler.get("age", 0)), 19, "herencia adulta: Juana hereda con 19 años (envejece antes)")
	_check_eq(int(new_ruler.get("command", 0)), 55, "herencia adulta: Mando 50+2+min(19−16,12) = 55")
	_check_eq(str(new_ruler.get("portrait", "x")), "", "herencia adulta: el heredero no tiene retrato TSB (fallback iniciales)")
	_check_eq(mil.get_commander_name("france"), "Juana", "herencia: Military.get_commander_name = Juana")
	_check_eq(mil.get_commander_command("france"), 55, "herencia: Military.get_commander_command = 55")
	_check_eq(mil.get_commander_portrait_path("france"), "", "herencia: retrato del comandante vacío")
	_check(fam.get_spouse("france").is_empty(), "herencia: el cónyuge del difunto no pasa al heredero")
	_check(not bool(state.dynasty["factions"]["france"].get("regency", true)), "herencia adulta: sin regencia")
	_check_eq(state.prestige, 87, "herencia adulta: prestigio 80 +2 (mayoría) +5 (cortesana al heredar) = 87")
	_check(int(res.get("inheritances", []).size()) >= 1, "resolve_quarter informa de la herencia")
	# Poder con el nuevo Mando: 2 milicias en llanura = 7,48 × (1+(55−50)×0,004)=7,63
	var sp_new: Dictionary = mil.spawn_army("france", "region_normandia", ["militia_spearman", "militia_spearman"])
	var aid_new: String = str(sp_new.get("army_id", ""))
	_check(aid_new != "" and mil.get_army_power(mil.get_army(aid_new), "region_normandia", false, "N1") == 7.63, "poder con el heredero (Mando 55): 7,48×1,02 = 7,63 (id %s)" % aid_new)
	_check(state.rng_position > r_before, "Q4 de herencia: el RNG persistido avanza")
	# La herencia queda en eventos/boletín: usar un Q4 real con end_turn
	_reset()
	_freeze_dynasty()
	_go_to_q4()
	state.dynasty["factions"]["france"]["ruler"]["age"] = 85
	var res2: Dictionary = engine.end_turn()
	var ev2: String = _cat_text(res2, "events")
	_check(ev2.contains("Muere el gobernante Felipe VI de Valois"), "boletín Eventos: muerte del gobernante")
	_check(ev2.contains("Juana sucede en el trono"), "boletín Eventos: sucesión de Juana")
	var ch2: String = "\n".join((state.chronicle[state.chronicle.size() - 1] as Dictionary).get("lines", [])) if state.chronicle.size() > 0 else ""
	_check(ch2.contains("Muere el gobernante Felipe VI de Valois"), "crónica: muerte del gobernante")
	_check(ch2.contains("Juana sucede en Reino de Francia"), "crónica: sucesión")
	_thaw_dynasty()
	# 2) Regencia: solo Juan (12→13), marcial; hereda menor con Mando 44; a los 16 → 56
	_reset()
	_freeze_dynasty()
	state.dynasty["factions"]["france"]["children"] = [state.dynasty["factions"]["france"]["children"][1]]
	state.dynasty["factions"]["france"]["children"][0]["age"] = 12
	state.dynasty["factions"]["france"]["children"][0]["education"] = "marcial"
	_go_to_q4()
	state.dynasty["factions"]["france"]["ruler"]["age"] = 85
	var res_reg: Dictionary = fam.resolve_quarter()
	var reg_ruler: Dictionary = fam.get_ruler("france")
	_check_eq(str(reg_ruler.get("name", "")), "Juan", "regencia: hereda Juan (hijo menor)")
	_check_eq(int(reg_ruler.get("age", 0)), 13, "regencia: Juan hereda con 13 años")
	_check_eq(int(reg_ruler.get("command", 0)), 44, "regencia: Mando max(20, 50+6−12) = 44")
	_check(bool(state.dynasty["factions"]["france"].get("regency", false)), "regencia: indicador activo")
	_check_eq(mil.get_commander_command("france"), 44, "regencia: Mando de facción = 44")
	_check_eq(state.prestige, 75, "regencia: prestigio 80−5 = 75")
	var ev_reg: String = "\n".join(fam.build_bulletin_lines().get("events", []))
	_check(ev_reg.contains("regencia hasta los 16 años"), "regencia: el boletín indica la regencia")
	# mayoría del gobernante en regencia: Q4 con edad 15 → 16
	state.quarter = 4
	state.dynasty["factions"]["france"]["ruler"]["age"] = 15
	var rng_reg: int = state.rng_position
	fam.resolve_quarter()
	_check_eq(int(fam.get_ruler("france").get("command", 0)), 56, "fin de regencia: Mando 50+6 = 56 al cumplir 16")
	_check(not bool(state.dynasty["factions"]["france"].get("regency", true)), "fin de regencia: regencia desactivada")
	_check_eq(mil.get_commander_command("france"), 56, "fin de regencia: Mando de facción = 56")
	var ev_re: String = "\n".join(fam.build_bulletin_lines().get("events", []))
	_check(ev_re.contains("asume el gobierno"), "fin de regencia: evento en boletín")
	_check(state.rng_position >= rng_reg, "fin de regencia: RNG persistido coherente")
	_thaw_dynasty()
	# 3) Fallback sin cónyuge (D-068f): sin hijos, cónyuge vivo → hereda el pariente adulto
	_reset()
	_freeze_dynasty()
	state.dynasty["factions"]["france"]["children"] = []
	_go_to_q4()
	state.dynasty["factions"]["france"]["ruler"]["age"] = 85
	fam.resolve_quarter()
	var fb_ruler: Dictionary = fam.get_ruler("france")
	_check_eq(str(fb_ruler.get("name", "")), "Carlos de Valois", "fallback D-068f: hereda el pariente adulto (Carlos de Valois)")
	_check(str(fb_ruler.get("name", "")) != "Juana de Borgoña", "fallback D-068f: el cónyuge vivo NO hereda")
	_check_eq(int(fb_ruler.get("command", 0)), 64, "fallback: Mando del pariente (39 años, cortesana por defecto) = 64")
	_check(fam.get_spouse("france").is_empty(), "fallback: cónyuge retirado tras la sucesión")
	_thaw_dynasty()
	# 4) Hijo/a muere por edad (sin herencia): hija a 100 años fallece en Q4
	_reset()
	_freeze_dynasty()
	state.dynasty["factions"]["france"]["children"][0]["age"] = 100
	_go_to_q4()
	fam.resolve_quarter()
	var ch_names: Array = []
	for c in fam.get_children_of("france"):
		ch_names.append(str((c as Dictionary).get("name", "")))
	_check(not ch_names.has("Juana"), "muerte por edad: Juana (100) fallece y sale de get_children_of")
	var ev_death: Array = fam.build_bulletin_lines().get("events", [])
	var has_death: bool = false
	for l in ev_death:
		if str(l).contains("Fallece Juana"):
			has_death = true
	_check(has_death, "muerte por edad: evento «Fallece Juana…» en el boletín")
	_check_eq(fam.get_heir("france").get("name", ""), "Juan", "tras fallecer Juana, el heredero es Juan (menor)")
	_thaw_dynasty()
	# 5) Peste forzada: evento y apoyo (si Diplomacy lee los eventos de familia)
	_reset()
	_freeze_dynasty()
	var plague_rules: Dictionary = (fam.get("_data")["rules"] as Dictionary)["plague"]
	var old_chance: float = float(plague_rules.get("annual_chance", 0.05))
	plague_rules["annual_chance"] = 1.0
	plague_rules["mortality_add"] = 0.0
	state.quarter = 4
	fam.resolve_quarter()
	var has_plague: bool = false
	for l in fam.build_bulletin_lines().get("events", []):
		if str(l).contains("La peste azota"):
			has_plague = true
	_check(has_plague, "peste forzada: evento «La peste azota…» en el boletín")
	dip.resolve_quarter({})
	_check_eq(dip.get_support("france"), 45, "apoyo por peste: 50−6 (peste) +1 (deriva) = 45")
	_check_eq(dip.get_support_delta("france"), -5, "apoyo por peste: delta del trimestre = −5")
	plague_rules["annual_chance"] = old_chance
	_thaw_dynasty()
	# 6) Apoyo por muerte del gobernante: −5 y deriva (+1) → 46
	_reset()
	_freeze_dynasty()
	_go_to_q4()
	state.dynasty["factions"]["france"]["ruler"]["age"] = 85
	fam.resolve_quarter()
	dip.resolve_quarter({})
	_check_eq(dip.get_support("france"), 46, "apoyo por muerte del gobernante: 50−5 +1 deriva = 46")
	_check_eq(dip.get_support_delta("france"), -4, "apoyo por muerte del gobernante: delta = −4")
	_thaw_dynasty()
	# 7) Nacimiento forzado con fertility=1.0 (ya probado Q4 semilla 1337): nombre del pool y edad 0
	_reset()
	state.dynasty["factions"]["france"]["fertility"] = 1.0
	state.quarter = 4
	fam.resolve_quarter()
	var kids: Array = fam.get_children_of("france")
	_check_eq(kids.size(), 3, "fertilidad 1,0 en Q4: nace un tercer hijo")
	if kids.size() >= 3:
		_check_eq(int(kids[2].get("age", -1)), 0, "recién nacido: edad 0")
		_check(str(kids[2].get("name", "")) != "", "recién nacido: nombre del pool de la casa")
		_check_eq(str(kids[2].get("education", "")), "cortesana", "recién nacido: educación por defecto (cortesana)")
	_reset()


# ---------------------------------------------------------------------------
# C2/C4 — Diplomacia: alianza, tributo, soborno, paz, ofertas
# ---------------------------------------------------------------------------

func _test_diplomacy_core() -> void:
	_begin("C2/C4 · Diplomacia: alianza (3 años), tributo, soborno decreciente, paz forzosa y ruptura")
	# --- alianza aceptada + cuenta regresiva + expiración ---
	_reset()
	var pg0: int = engine.get_pg_remaining()
	var al: Dictionary = dip.propose_alliance("france", "scotland", 3)
	_check(bool(al.get("ok", false)), "alianza Francia–Escocia aceptada")
	_check_eq(int(al.get("score", 0)), 87, "R7: alianza: puntuación 87 ≥ 55 (incluye poder del ejército inicial)")
	_check_eq(engine.get_pg_remaining(), pg0 - 1, "alianza: 1 PG")
	_check(dip.are_allied("france", "scotland"), "alianza: are_allied = true")
	_check_eq(dip.get_relation("france", "scotland"), 50, "alianza: relación 45→50 (+5)")
	_check_eq(dip.get_support("france"), 53, "alianza: apoyo 50→53 (+3)")
	var tr: Array = dip.get_alliances("france")
	_check_eq(tr.size(), 1, "alianza registrada en get_alliances")
	_check_eq(int((tr[0] as Dictionary).get("years_remaining", -1)), 3, "alianza: 3 años restantes en 1337")
	_check_eq(int((tr[0] as Dictionary).get("until_year", -1)), 1340, "alianza: until_year = 1340")
	var al2: Dictionary = dip.propose_alliance("france", "scotland", 3)
	_check_eq(str(al2.get("reason", "")), "already_allied", "segunda alianza con la misma casa: already_allied")
	var bad_years: Dictionary = dip.propose_alliance("france", "papacy", 9)
	_check_eq(str(bad_years.get("reason", "")), "invalid_argument", "alianza con 9 años: invalid_argument")
	var bad_t: Dictionary = dip.propose_alliance("france", "france", 3)
	_check_eq(str(bad_t.get("reason", "")), "invalid_target", "alianza consigo mismo: invalid_target")
	# atacar a un aliado se rechaza sin gasto: fixture Francia–Inglaterra aliadas
	_reset()
	mil.recruit("france", "region_normandia", "militia_spearman", 2)
	mil.form_army("france", "region_normandia")
	state.diplomacy["alliances"].append({"a": "france", "b": "england", "since_year": 1337, "until_year": 1340, "years": 3})
	pg0 = engine.get_pg_remaining()
	var atk_ally: Dictionary = mil.attack_region("france", "region_inglaterra_sur", ["army_1"])
	_check_eq(str(atk_ally.get("reason", "")), "already_allied", "atacar a un aliado: already_allied")
	_check_eq(engine.get_pg_remaining(), pg0, "rechazo already_allied: no gasta PG")
	_check(not mil.are_at_war("france", "england"), "rechazo already_allied: no declara guerra")
	# cuenta regresiva año a año y expiración (alianza de 3 años firmada en 1337)
	_reset()
	dip.propose_alliance("france", "scotland", 3)
	_go_to_q4()
	engine.end_turn()
	_check_eq(state.year, 1338, "cuenta regresiva: tras Q4 1337 estamos en 1338")
	_check_eq(int(dip.get_alliances("france")[0].get("years_remaining", -1)), 2, "cuenta regresiva: 2 años restantes en 1338")
	state.quarter = 4
	engine.end_turn()
	_check_eq(state.year, 1339, "cuenta regresiva: tras Q4 1338 estamos en 1339")
	_check_eq(int(dip.get_alliances("france")[0].get("years_remaining", -1)), 1, "cuenta regresiva: 1 año restante en 1339")
	state.quarter = 4
	engine.end_turn()
	_check_eq(state.year, 1340, "cuenta regresiva: tras Q4 1339 estamos en 1340")
	_check(dip.get_alliances("france").is_empty(), "alianza de 3 años: expira al cerrar 1339")
	_check(not dip.are_allied("france", "scotland"), "alianza expirada: are_allied = false")
	# --- tributo: aceptación, rechazo, pago anual y impago ---
	_reset()
	var tr_ok: Dictionary = dip.propose_tribute("france", "papacy", 200, 3)
	_check(bool(tr_ok.get("ok", false)), "tributo Francia→Papado 200 oro/año: aceptado")
	_check_eq(int(tr_ok.get("score", 0)), 63, "tributo 200: puntuación 63 ≥ 55")
	_check_eq(dip.get_relation("france", "papacy"), 15, "tributo: relación 10→15 (+5)")
	var tr_bad: Dictionary = dip.propose_tribute("france", "england", 200, 3)
	_check(str(tr_bad.get("reason", "")) in ["at_war", "relation_too_low"], "tributo a Inglaterra rechazado (relation_too_low/at_war)")
	var tr_low: Dictionary = dip.propose_tribute("france", "castile", 100, 3)
	_check_eq(str(tr_low.get("reason", "")), "relation_too_low", "tributo 100 oro/año a Castilla: rechazado por puntuación")
	_go_to_q4()
	var paid_res: Dictionary = engine.end_turn()
	var ledger_paid: Dictionary = paid_res.get("economy_result", {}).get("ledger", {})
	_check_eq(int(ledger_paid.get("diplomacy_gold", 0)), -200, "tributo anual: ledger.diplomacy_gold = −200")
	var tr_paid_ev: String = _cat_text(paid_res, "events")
	_check(tr_paid_ev.contains("Tributo anual pagado"), "boletín Eventos: tributo anual pagado")
	# impago: tesoro a 0 antes de Q4 1338
	state.dynasty["factions"]["france"].get("fertility", 0.0)
	state.treasury = 0
	state.quarter = 4
	var def_res: Dictionary = engine.end_turn()
	_check(not dip.get_casus_belli("papacy", "france").is_empty(), "impago de tributo: casus belli del acreedor (Papado) contra Francia")
	_check_eq(str(dip.get_casus_belli("papacy", "france").get("reason", "")), "tribute_default", "impago: casus belli reason = tribute_default")
	var def_ev: String = _cat_text(def_res, "events")
	_check(def_ev.contains("no paga el tributo"), "boletín Eventos: impago de tributo")
	# --- soborno: 200 oro, +20, segundo +10 (trimestre siguiente), tercero +5, tope 100 y sin oro ---
	_reset()
	pg0 = engine.get_pg_remaining()
	var br1: Dictionary = dip.bribe("france", "england")
	_check(bool(br1.get("ok", false)), "soborno 1 a Inglaterra: aceptado")
	_check_eq(int(br1.get("gain", 0)), 20, "soborno 1: +20 de relación")
	_check_eq(int(br1.get("relation_after", 0)), -40, "soborno 1: relación −60→−40")
	_check_eq(int(br1.get("cost", 0)), 200, "soborno 1: coste 200 oro")
	_check_eq(state.treasury, 7800, "soborno 1: tesoro 8000−200 = 7800")
	_check_eq(engine.get_pg_remaining(), pg0 - 1, "soborno 1: 1 PG")
	var br1b: Dictionary = dip.bribe("france", "england")
	_check_eq(str(br1b.get("reason", "")), "order_used", "segundo soborno en el mismo trimestre: order_used")
	engine.end_turn()
	var tr_before_2: int = state.treasury
	var br2: Dictionary = dip.bribe("france", "england")
	_check_eq(int(br2.get("gain", 0)), 10, "soborno 2 (trimestre siguiente, mismo año): +10 (rendimiento decreciente)")
	_check_eq(int(br2.get("relation_after", 0)), -30, "soborno 2: relación −40→−30")
	_check_eq(state.treasury, tr_before_2 - 200, "soborno 2: tesoro −200")
	engine.end_turn()
	var br3: Dictionary = dip.bribe("france", "england")
	_check_eq(int(br3.get("gain", 0)), 5, "soborno 3: +5")
	# tope +100
	state.diplomacy["relations"]["england|france"] = 95
	state.diplomacy["bribes"].erase("england|france")
	engine.end_turn()
	var br_cap: Dictionary = dip.bribe("france", "england")
	_check_eq(int(br_cap.get("relation_after", 0)), 100, "soborno: la relación no supera +100")
	# sin oro
	_reset()
	state.treasury = 150
	pg0 = engine.get_pg_remaining()
	var br_nogold: Dictionary = dip.bribe("france", "scotland")
	_check_eq(str(br_nogold.get("reason", "")), "insufficient_gold", "soborno con 150 oro: insufficient_gold")
	_check_eq(state.treasury, 150, "rechazo insufficient_gold: no descuenta oro")
	_check_eq(engine.get_pg_remaining(), pg0, "rechazo insufficient_gold: no gasta PG")
	# --- paz: rechazo al inicio, aceptación tras guerra larga, paz forzosa y ruptura ---
	_reset()
	var no_war: Dictionary = dip.propose_peace("france", "scotland")
	_check_eq(str(no_war.get("reason", "")), "not_at_war", "paz sin guerra: not_at_war")
	mil.recruit("france", "region_normandia", "militia_spearman", 2)
	mil.form_army("france", "region_normandia")
	var atk: Dictionary = mil.attack_region("france", "region_inglaterra_sur", ["army_1"])
	_check(bool(atk.get("war_declared", false)), "ataque: declara guerra con Inglaterra")
	_check_eq(dip.get_relation("france", "england"), -60, "ataque: relación con Inglaterra sigue −60")
	var early: Dictionary = dip.propose_peace("france", "england")
	_check_eq(str(early.get("reason", "")), "relation_too_low", "paz al inicio de la guerra (1 trimestre): rechazada por puntuación")
	_check_eq(int(early.get("score", 0)), 36, "paz al inicio: puntuación 36 < 50")
	var al_war: Dictionary = dip.propose_alliance("france", "england", 3)
	_check_eq(str(al_war.get("reason", "")), "at_war", "alianza con facción en guerra: at_war")
	# guerra larga (6 trimestres): fixture since_turn = turno actual − 5
	state.military["wars"][0]["since_turn"] = _ti() - 5
	var ok_peace: Dictionary = dip.propose_peace("france", "england")
	_check(bool(ok_peace.get("ok", false)), "paz con guerra de 6 trimestres, poder 2× y relación −60: aceptada")
	_check_eq(int(ok_peace.get("score", 0)), 61, "paz: puntuación 61 ≥ 50")
	_check(not mil.are_at_war("france", "england"), "paz firmada: cese de hostilidades")
	_check(dip.are_peace_forced("france", "england"), "paz firmada: paz forzosa activa")
	var peaces: Array = dip.get_peaces("france")
	_check_eq(peaces.size(), 1, "paz: 1 paz registrada")
	_check_eq(int((peaces[0] as Dictionary).get("years_remaining", -1)), 5, "paz forzosa: 5 años de cuenta regresiva")
	_check_eq(int((peaces[0] as Dictionary).get("until_year", -1)), 1342, "paz forzosa: until_year = 1342")
	_check(str(state.get_region("region_inglaterra_sur").get("faction", "")) == "france", "paz: la región ocupada sigue en manos del ocupante")
	var pf: Dictionary = dip.propose_peace("france", "england")
	_check_eq(str(pf.get("reason", "")), "peace_forced", "proponer paz con paz forzosa activa: peace_forced")
	# romper la paz atacando: se permite y penaliza; elegir región inglesa adyacente a Francia sin defensores si es posible
	engine.end_turn()
	var pre_prestige: int = state.prestige
	var pre_rel: int = dip.get_relation("france", "england")
	var pre_support: int = dip.get_support("france")
	# colocar army_1 (en Sur de Inglaterra, ahora Francia) en una región francesa adyacente a una inglesa
	var target_rid: String = ""
	var staging_rid: String = ""
	var best_defenders: int = 99999
	for rid_v in state.regions.keys():
		var rid: String = str(rid_v)
		var reg: Dictionary = state.get_region(rid)
		if str(reg.get("faction", "")) != "england":
			continue
		for nb_v in (reg.get("adjacent", []) as Array):
			var nb: String = str(nb_v)
			if str(state.get_region(nb).get("faction", "")) == "france":
				var nd: int = (mil.get_region_defender_units(rid) as Array).size()
				if nd < best_defenders:
					best_defenders = nd
					target_rid = rid
					staging_rid = nb
	var can_break: bool = target_rid != "" and staging_rid != ""
	_check(can_break, "fixture ruptura: existe región inglesa adyacente a Francia (%s desde %s)" % [target_rid, staging_rid])
	if can_break:
		# R7 §5: el índice 0 es army_home_france; se busca army_1 por id.
		var army: Dictionary = {}
		for av in (state.military["armies"] as Array):
			if typeof(av) == TYPE_DICTIONARY and str((av as Dictionary).get("id", "")) == "army_1":
				army = av
				break
		army["region"] = staging_rid
		army["moved"] = false
		var brk: Dictionary = mil.attack_region("france", target_rid, ["army_1"])
		_check(bool(brk.get("ok", false)), "atacar durante la paz forzosa: permitido (rompe la paz)")
		_check(not dip.are_peace_forced("france", "england"), "ruptura: la paz forzosa desaparece")
		_check(mil.are_at_war("france", "england"), "ruptura: se declara guerra")
		_check_eq(dip.get_relation("france", "england"), clampi(pre_rel - 30, -100, 100), "ruptura: relación −30")
		var rep: Dictionary = brk.get("result", {})
		var won: bool = bool(rep.get("attacker_won", false))
		var exp_prestige: int = pre_prestige - 20 + (15 if won else -10)
		_check_eq(state.prestige, exp_prestige, "ruptura: prestigio = antes −20 (paz rota) %s batalla (%d→%d)" % ["+15 victoria" if won else "−10 derrota", pre_prestige, state.prestige])
		var exp_support: int = pre_support - 10 - 4
		_check_eq(dip.get_support("france"), clampi(exp_support, 0, 100), "ruptura: apoyo = antes −10 (paz rota) −4 (guerra declarada) = %d (actual %d, antes %d)" % [clampi(exp_support, 0, 100), dip.get_support("france"), pre_support])
		var pb_ev: String = _cat_text(brk, "events") if brk.has("categories") else ""
		if pb_ev == "":
			var pbl: Dictionary = dip.build_bulletin_lines()
			pb_ev = "\n".join(pbl.get("events", []))
		_check(pb_ev.contains("rompe la paz con"), "ruptura: evento «…rompe la paz con…» en el boletín")
	# --- ofertas: aceptar/rechazar (0 PG) con ofertas construidas ---
	_reset()
	state.military["wars"].append({"a": "france", "b": "england", "since_turn": _ti(), "since_year": 1337, "since_quarter": 1})
	state.diplomacy["offers"] = [
		{"id": "offer_a", "from": "england", "to": "france", "kind": "peace", "years": 0, "gold_per_year": 0, "created_year": 1337, "created_quarter": 1},
		{"id": "offer_b", "from": "scotland", "to": "france", "kind": "alliance", "years": 3, "gold_per_year": 0, "created_year": 1337, "created_quarter": 1},
		{"id": "offer_c", "from": "papacy", "to": "france", "kind": "tribute", "years": 3, "gold_per_year": 150, "created_year": 1337, "created_quarter": 1},
		{"id": "offer_d", "from": "castile", "to": "france", "kind": "alliance", "years": 3, "gold_per_year": 0, "created_year": 1337, "created_quarter": 1},
	]
	_check_eq(dip.get_offers_to("france").size(), 4, "ofertas: 4 ofertas al jugador")
	var acc_peace: Dictionary = dip.accept_offer("offer_a")
	_check(bool(acc_peace.get("ok", false)), "aceptar oferta de paz (0 PG): ok")
	_check(not mil.are_at_war("france", "england") and dip.are_peace_forced("france", "england"), "aceptar oferta de paz: paz forzosa firmada")
	var acc_all: Dictionary = dip.accept_offer("offer_b")
	_check(bool(acc_all.get("ok", false)) and dip.are_allied("france", "scotland"), "aceptar oferta de alianza: aliados")
	var acc_tr: Dictionary = dip.accept_offer("offer_c")
	_check(bool(acc_tr.get("ok", false)), "aceptar oferta de tributo: ok")
	var incoming: Array = []
	for t in dip.get_tributes("france"):
		if str((t as Dictionary).get("direction", "")) == "in" and str((t as Dictionary).get("from", "")) == "papacy":
			incoming.append(t)
	_check_eq(incoming.size(), 1, "aceptar oferta de tributo: tributo entrante del Papado (150 oro/año)")
	var rej: Dictionary = dip.reject_offer("offer_d")
	_check(bool(rej.get("ok", false)) and dip.get_offers_to("france").is_empty(), "rechazar oferta: se retira sin efectos")
	var bad_offer: Dictionary = dip.accept_offer("offer_zzz")
	_check_eq(str(bad_offer.get("reason", "")), "invalid_argument", "aceptar oferta inexistente: invalid_argument")
	_reset()


# ---------------------------------------------------------------------------
# C2/C4 — Gobernadores, comandantes y apoyo
# ---------------------------------------------------------------------------

func _test_governors_commanders_support() -> void:
	_begin("C2/C4 · Gobernador (+10 % producción), comandante (8,20→8,50), cargos y apoyo")
	# --- gobernador ---
	_reset()
	var base_prod: Dictionary = eco.get_region_production("region_normandia")
	var base_goods: Dictionary = base_prod.get("goods", {})
	_check_eq(int(base_goods.get("grano", 0)), 14, "Normandía sin gobernador: grano 14")
	var cands: Array = dip.get_governor_candidates("france")
	var cand_ids: Array = []
	for c in cands:
		cand_ids.append(str((c as Dictionary).get("id", "")))
	_check(not cand_ids.has("france_ruler"), "candidatos a gobernador: el gobernante no es asignable")
	_check(cand_ids.has("france_spouse") and cand_ids.has("france_child_1") and cand_ids.has("france_rel_1") and cand_ids.has("france_courtier_1") and cand_ids.has("france_courtier_2"), "candidatos a gobernador: cónyuge, hija adulta, pariente y cortesanos")
	_check(not cand_ids.has("france_child_2"), "candidatos a gobernador: el hijo menor (12) no es asignable")
	var pg0: int = engine.get_pg_remaining()
	var ag: Dictionary = dip.assign_governor("france", "region_normandia", "france_courtier_1")
	_check(bool(ag.get("ok", false)), "asignar a Godofredo gobernador de Normandía: ok")
	_check_eq(engine.get_pg_remaining(), pg0 - 1, "asignar gobernador: 1 PG")
	_check_eq(str(dip.get_governor("region_normandia").get("character", "")), "france_courtier_1", "gobernador de Normandía = france_courtier_1")
	_check_eq(str(dip.get_governor_name("region_normandia")), "Godofredo de Charny", "get_governor_name = Godofredo de Charny")
	_check_eq(dip.get_support("france"), 51, "asignar gobernador: apoyo 50→51 (+1)")
	_check_close(dip.get_governor_bonus("region_normandia"), 0.10, 0.0001, "get_governor_bonus = +0,10")
	var gov_prod: Dictionary = eco.get_region_production("region_normandia")
	var gov_goods: Dictionary = gov_prod.get("goods", {})
	_check_eq(int(gov_goods.get("grano", 0)), 16, "Normandía con gobernador: grano 14→16 (+10 % antes de redondear)")
	_check_eq(int(gov_goods.get("lana", 0)), 7, "Normandía con gobernador: lana 6→7")
	_check(int(gov_goods.get("grano", 0)) > int(base_goods.get("grano", 0)) and int(gov_goods.get("lana", 0)) > int(base_goods.get("lana", 0)), "producción de la región con bonus declarado (+10 %)")
	var c_ids2: Array = []
	for c in dip.get_governor_candidates("france"):
		c_ids2.append(str((c as Dictionary).get("id", "")))
	_check(not c_ids2.has("france_courtier_1"), "candidatos: Godofredo ya no está disponible (ocupa cargo)")
	# busy: no puede ser también comandante
	mil.spawn_army("france", "region_ile_de_france", ["militia_spearman", "militia_spearman"])
	var bu: Dictionary = dip.assign_commander("france", "army_1", "france_courtier_1")
	_check_eq(str(bu.get("reason", "")), "character_busy", "personaje ya gobernador no puede ser comandante: character_busy")
	# gobernador en región ajena
	var frg: Dictionary = dip.assign_governor("france", "region_inglaterra_sur", "france_courtier_2")
	_check_eq(str(frg.get("reason", "")), "foreign_region", "gobernador en región ajena: foreign_region")
	# gobernador de un señor en región de su vasallo (fixture Escocia vasalla de Francia)
	state.diplomacy["vassalages"].append({"vassal": "scotland", "lord": "france", "since_year": 1337, "tribute_per_year": 150})
	var scot_rid: String = str(state.get_owned_region_ids("scotland")[0])
	var ag_v: Dictionary = dip.assign_governor("france", scot_rid, "france_courtier_2")
	_check(bool(ag_v.get("ok", false)), "el señor (Francia) asigna gobernador en región de su vasallo (Escocia)")
	_check_close(dip.get_governor_bonus(scot_rid), 0.10, 0.0001, "región del vasallo: bonus +0,10 con gobernador del señor")
	var rg_v: Dictionary = dip.remove_governor("france", scot_rid)
	_check(bool(rg_v.get("ok", false)), "quitar gobernador de región del vasallo: ok")
	# quitar gobernador y volver a producción base
	pg0 = engine.get_pg_remaining()
	var rg: Dictionary = dip.remove_governor("france", "region_normandia")
	_check(bool(rg.get("ok", false)), "quitar gobernador de Normandía: ok")
	_check_eq(engine.get_pg_remaining(), pg0 - 1, "quitar gobernador: 1 PG")
	_check(dip.get_governor("region_normandia").is_empty(), "gobernador retirado")
	_check_eq(int((eco.get_region_production("region_normandia").get("goods", {}) as Dictionary).get("grano", 0)), 14, "sin gobernador: grano vuelve a 14")
	var rg2: Dictionary = dip.remove_governor("france", "region_normandia")
	_check_eq(str(rg2.get("reason", "")), "no_governor", "quitar gobernador inexistente: no_governor")
	# --- comandante: poder 8,20 → 8,50 con Mando 84; 7,78 con Mando 60 ---
	_reset()
	mil.recruit("france", "region_normandia", "militia_spearman", 2)
	mil.form_army("france", "region_normandia")
	var p0: float = mil.get_army_power(mil.get_army("army_1"), "region_normandia", false, "N1")
	_check_eq(p0, 8.2, "poder de 2 milicias en llanura con Felipe VI (74): 8,20")
	# R7 §5: el poder diplomático suma todos los ejércitos (inicial + army_1).
	var home_power: float = mil.get_army_power(mil.get_army("army_home_france"), "region_ile_de_france", false, "N1")
	_check_eq(dip.get_power("france"), int(round(home_power + 8.2)), "R7: get_power(Francia) = redondeo(inicial %.2f + 8,20)" % home_power)
	var c_ids3: Array = []
	for c in dip.get_commander_candidates("france"):
		c_ids3.append(str((c as Dictionary).get("id", "")))
	_check(not c_ids3.has("france_ruler"), "candidatos a comandante: el gobernante no es asignable (es el mando por defecto)")
	pg0 = engine.get_pg_remaining()
	var ac: Dictionary = dip.assign_commander("france", "army_1", "france_courtier_1")
	_check(bool(ac.get("ok", false)), "asignar a Godofredo (Mando 84) comandante de army_1: ok")
	_check_eq(engine.get_pg_remaining(), pg0 - 1, "asignar comandante: 1 PG")
	var p1: float = mil.get_army_power(mil.get_army("army_1"), "region_normandia", false, "N1")
	_check_eq(p1, 8.5, "poder con Godofredo (84): 7,48 × 1,136 = 8,50")
	_check_eq(dip.get_power("france"), int(round(home_power + 8.5)), "R7: get_power(Francia) con comandante 84 = redondeo(inicial %.2f + 8,50)" % home_power)
	var assign: Dictionary = dip.get_commander_assignment("army_1")
	_check_eq(str(assign.get("character", "")), "france_courtier_1", "get_commander_assignment: character = france_courtier_1")
	_check_eq(int(assign.get("command", 0)), 84, "get_commander_assignment: Mando = 84")
	_check_eq(str(assign.get("name", "")), "Godofredo de Charny", "get_commander_assignment: nombre")
	var est: Dictionary = mil.get_attack_estimate("france", "region_inglaterra_sur", ["army_1"])
	_check_eq(float(est.get("attacker_power", 0.0)), 8.5, "estimación de ataque con comandante asignado: 8,50")
	var rc: Dictionary = dip.remove_commander("france", "army_1")
	_check(bool(rc.get("ok", false)), "quitar comandante: ok")
	_check_eq(mil.get_army_power(mil.get_army("army_1"), "region_normandia", false, "N1"), 8.2, "sin comandante: poder vuelve a 8,20")
	_check_eq(dip.get_commander_assignment("army_1").size(), 0, "get_commander_assignment vacío tras quitar")
	var rc2: Dictionary = dip.remove_commander("france", "army_1")
	_check_eq(str(rc2.get("reason", "")), "no_commander", "quitar comandante inexistente: no_commander")
	engine.end_turn()
	var ac2: Dictionary = dip.assign_commander("france", "army_1", "france_courtier_2")
	_check(bool(ac2.get("ok", false)), "asignar a Mateo (Mando 60) en el trimestre siguiente: ok")
	_check_eq(mil.get_army_power(mil.get_army("army_1"), "region_normandia", false, "N1"), 7.78, "poder con Mateo (60): 7,48 × 1,04 = 7,78")
	var act: Dictionary = dip.assign_commander("france", "army_1", "france_courtier_1")
	_check_eq(str(act.get("reason", "")), "order_used", "reasignar el mismo ejército en el trimestre: order_used")
	# --- apoyo popular: umbrales, PG máximos y prestigio anual ---
	_reset()
	var base_pg: int = engine.get_pg_max()
	_check_eq(base_pg, 38, "apoyo 50: PG máximos = 38")
	state.diplomacy["support"]["france"] = 20
	_check_eq(dip.get_support_pg_penalty("france"), 2, "apoyo 20 (<25): penalización de 2 PG")
	_check_eq(engine.get_pg_max(), 36, "apoyo 20: PG máximos 38→36")
	state.diplomacy["support"]["france"] = 50
	_check_eq(engine.get_pg_max(), 38, "apoyo 50: PG máximos de vuelta a 38")
	state.diplomacy["support"]["france"] = 80
	var pres0: int = state.prestige
	state.quarter = 4
	dip.resolve_quarter({})
	_check_eq(state.prestige, pres0 + 3, "apoyo 80 (>75): +3 de prestigio al cierre del año")
	_check(dip.get_support("france") < 80, "apoyo 80: deriva anual hacia 50 (sin otros cambios)")
	# línea de apoyo en boletín con apoyo bajo
	_reset()
	state.diplomacy["support"]["france"] = 20
	state.diplomacy["support_last_delta"]["france"] = 0
	var bl: Dictionary = dip.build_bulletin_lines()
	_check(str(bl.get("support_line", "")).contains("20/100"), "build_bulletin_lines: línea de apoyo 20/100")
	_check(str(bl.get("support_line", "")).contains("+0") or str(bl.get("support_line", "")).contains("0 este trimestre"), "build_bulletin_lines: delta del trimestre visible")
	_reset()


# ---------------------------------------------------------------------------
# C4 — rechazos, gating y códigos (sin gastar PG ni oro)
# ---------------------------------------------------------------------------

func _test_orders_rejections() -> void:
	_begin("C4 · órdenes por gating/PG: campaña, rechazos por código y sin gasto")
	_reset()
	mil.recruit("france", "region_normandia", "militia_spearman", 2)
	mil.form_army("france", "region_normandia")
	# --- insufficient_pg ---
	state.pg_spent = engine.get_pg_max()
	var pg_before_block: int = engine.get_pg_remaining()
	var tre_before: int = state.treasury
	var r_pg1: Dictionary = dip.propose_alliance("france", "scotland", 3)
	_check_eq(str(r_pg1.get("reason", "")), "insufficient_pg", "alianza sin PG: insufficient_pg")
	var r_pg2: Dictionary = dip.propose_tribute("france", "papacy", 200, 3)
	_check_eq(str(r_pg2.get("reason", "")), "insufficient_pg", "tributo sin PG: insufficient_pg")
	var r_pg3: Dictionary = dip.bribe("france", "england")
	_check_eq(str(r_pg3.get("reason", "")), "insufficient_pg", "soborno sin PG: insufficient_pg")
	var r_pg4: Dictionary = dip.assign_governor("france", "region_normandia", "france_courtier_1")
	_check_eq(str(r_pg4.get("reason", "")), "insufficient_pg", "gobernador sin PG: insufficient_pg")
	var r_pg5: Dictionary = dip.assign_commander("france", "army_1", "france_courtier_1")
	_check_eq(str(r_pg5.get("reason", "")), "insufficient_pg", "comandante sin PG: insufficient_pg")
	var r_pg6: Dictionary = fam.marry("france", "scotland", "france_child_1")
	_check_eq(str(r_pg6.get("reason", "")), "insufficient_pg", "boda sin PG: insufficient_pg")
	var r_pg7: Dictionary = fam.educate("france", "france_child_2", "marcial")
	_check_eq(str(r_pg7.get("reason", "")), "insufficient_pg", "educación sin PG: insufficient_pg")
	_check_eq(engine.get_pg_remaining(), pg_before_block, "rechazos insufficient_pg: PG intactos")
	_check_eq(state.treasury, tre_before, "rechazos insufficient_pg: tesoro intacto")
	_check(dip.get_marriages("france").is_empty() and dip.get_alliances("france").is_empty() and dip.get_tributes("france").is_empty(), "rechazos insufficient_pg: sin tratados aplicados")
	_check(dip.get_governor("region_normandia").is_empty() and dip.get_commander_assignment("army_1").is_empty(), "rechazos insufficient_pg: sin cargos aplicados")
	# --- codes de personaje/objetivo/ejército ---
	_reset()
	mil.recruit("france", "region_normandia", "militia_spearman", 2)
	mil.form_army("france", "region_normandia")
	mil.spawn_army("england", "region_londres", ["militia_spearman"])
	var ic1: Dictionary = dip.assign_governor("france", "region_normandia", "no_existe")
	_check_eq(str(ic1.get("reason", "")), "invalid_character", "gobernador de personaje inexistente: invalid_character")
	var ic2: Dictionary = dip.assign_governor("france", "region_normandia", "france_ruler")
	_check_eq(str(ic2.get("reason", "")), "invalid_character", "gobernador = gobernante: invalid_character")
	var ic3: Dictionary = dip.assign_governor("france", "region_normandia", "france_child_2")
	_check_eq(str(ic3.get("reason", "")), "invalid_character", "gobernador = hijo menor: invalid_character")
	var ic4: Dictionary = dip.assign_commander("france", "army_1", "no_existe")
	_check_eq(str(ic4.get("reason", "")), "invalid_character", "comandante de personaje inexistente: invalid_character")
	var ia1: Dictionary = dip.assign_commander("france", "army_99", "france_courtier_1")
	_check_eq(str(ia1.get("reason", "")), "invalid_army", "comandante de ejército inexistente: invalid_army")
	var ia2: Dictionary = dip.assign_commander("france", "army_2", "france_courtier_1")
	_check_eq(str(ia2.get("reason", "")), "invalid_army", "comandante de ejército extranjero: invalid_army")
	var ir1: Dictionary = dip.assign_governor("france", "region_xx", "france_courtier_1")
	_check_eq(str(ir1.get("reason", "")), "invalid_region", "gobernador de región inexistente: invalid_region")
	# character_busy: Godofredo gobernador → no comandante; luego comandante → no gobernador
	var ag_b: Dictionary = dip.assign_governor("france", "region_normandia", "france_courtier_1")
	_check(bool(ag_b.get("ok", false)), "fixture busy: Godofredo gobernador de Normandía")
	var busy1: Dictionary = dip.assign_commander("france", "army_1", "france_courtier_1")
	_check_eq(str(busy1.get("reason", "")), "character_busy", "personaje gobernador no puede ser comandante: character_busy")
	_reset()
	mil.recruit("france", "region_normandia", "militia_spearman", 2)
	mil.form_army("france", "region_normandia")
	var ac_b: Dictionary = dip.assign_commander("france", "army_1", "france_courtier_1")
	_check(bool(ac_b.get("ok", false)), "fixture busy: Godofredo comandante de army_1")
	var busy2: Dictionary = dip.assign_governor("france", "region_normandia", "france_courtier_1")
	_check_eq(str(busy2.get("reason", "")), "character_busy", "personaje comandante no puede ser gobernador: character_busy")
	# --- campaign_only en la muestra R1 (todas las órdenes nuevas) ---
	engine.start_new_game("francia", 1337, "principiante")
	var ops: Array = [
		["family.marry", fam.marry("francia", "france", "x")],
		["family.educate", fam.educate("francia", "x", "marcial")],
		["diplomacy.propose_alliance", dip.propose_alliance("francia", "france", 3)],
		["diplomacy.propose_tribute", dip.propose_tribute("francia", "france", 200, 3)],
		["diplomacy.propose_vassalage", dip.propose_vassalage("francia", "france")],
		["diplomacy.bribe", dip.bribe("francia", "france")],
		["diplomacy.propose_peace", dip.propose_peace("francia", "france")],
		["diplomacy.assign_governor", dip.assign_governor("francia", "region_normandia", "x")],
		["diplomacy.remove_governor", dip.remove_governor("francia", "region_normandia")],
		["diplomacy.assign_commander", dip.assign_commander("francia", "army_1", "x")],
		["diplomacy.remove_commander", dip.remove_commander("francia", "army_1")],
		["diplomacy.accept_offer", dip.accept_offer("x")],
		["diplomacy.reject_offer", dip.reject_offer("x")],
	]
	var camp_ok: bool = true
	var camp_bad: Array = []
	for pair in ops:
		var res: Dictionary = pair[1]
		if str(res.get("reason", "")) != "campaign_only":
			camp_ok = false
			camp_bad.append(str(pair[0]) + ":" + str(res.get("reason", "")))
	_check(camp_ok, "muestra R1: las 13 órdenes nuevas devuelven campaign_only %s" % str(camp_bad))
	var sample_pg: int = engine.get_pg_remaining()
	_check_eq(sample_pg, 38, "muestra R1: PG intactos (38) tras los rechazos")
	_check_eq(state.diplomacy.get("support", {}).size(), 0, "muestra R1: sin apoyo/diplomacia de campaña")
	_check_eq(state.dynasty.get("factions", {}).size(), 0, "muestra R1: sin dinastía de campaña")
	# --- diccionario de errores: los 12 códigos R4 tienen texto ---
	var es_data: Dictionary = _read_json(TEXT_PATH)
	var errs: Dictionary = es_data.get("sections", {}).get("errors", {})
	var err_ok: bool = true
	var err_bad: Array = []
	for code in R4_ERROR_CODES:
		if str(errs.get(code, "")) == "":
			err_ok = false
			err_bad.append(code)
	_check(err_ok, "los 12 códigos de error R4 tienen texto en es.json %s" % str(err_bad))
	_check_eq(str(fam.error_text("no_suitor")), str(errs.get("no_suitor", "")), "Family.error_text('no_suitor') devuelve el texto")
	_check_eq(str(dip.error_text("vassal_too_weak")), str(errs.get("vassal_too_weak", "")), "Diplomacy.error_text('vassal_too_weak') devuelve el texto")
	_check_eq(str(fam.error_text("campaign_only")), str(errs.get("campaign_only", "")), "Family.error_text('campaign_only') devuelve el texto")
	_reset()


# ---------------------------------------------------------------------------
# C5 — save v4: roundtrip, batalla activa, herencia pendiente, migraciones
# ---------------------------------------------------------------------------

func _test_save_v4() -> void:
	_begin("C5 · save v4: roundtrip complejo, batalla N3 activa, herencia pendiente y migraciones v3/v2/v1/v0")
	_check_eq(SaveManager.SAVE_VERSION, 6, "SAVE_VERSION = 6 (R7)")
	save.clear_all_saves()
	# --- roundtrip complejo ---
	_reset()
	fam.marry("france", "scotland", "france_child_1")
	dip.propose_alliance("france", "scotland", 3)
	dip.propose_tribute("france", "papacy", 200, 3)
	dip.bribe("france", "england")
	fam.educate("france", "france_child_2", "marcial")
	mil.recruit("france", "region_normandia", "militia_spearman", 2)
	mil.form_army("france", "region_normandia")
	dip.assign_governor("france", "region_normandia", "france_courtier_1")
	dip.assign_commander("france", "army_1", "france_courtier_2")
	mil.attack_region("france", "region_inglaterra_sur", ["army_1"])
	_check(mil.are_at_war("france", "england") and str(state.get_region("region_inglaterra_sur").get("faction", "")) == "france", "fixture save: guerra con Inglaterra y Sur de Inglaterra ocupado")
	var hash_before: String = state.canonical_hash()
	var rng_state_before: String = state.rng_state
	var rng_pos_before: int = state.rng_position
	var support_before: int = dip.get_support("france")
	var treasury_before: int = state.treasury
	_check(bool(save.save_game("r4_v4")), "guardar partida con estado R4 complejo (r4_v4)")
	var header: Dictionary = save._read_header("r4_v4")
	_check_eq(int(header.get("version", -1)), 6, "cabecera del save nuevo: versión 6 (R7)")
	var listed: Array = save.get_save_slots()
	var listed_v4: bool = false
	for sv in listed:
		if str((sv as Dictionary).get("slot", "")) == "r4_v4":
			listed_v4 = int((sv as Dictionary).get("version", -1)) == 6
	_check(listed_v4, "el save v6 se lista con versión 6")
	var r_no_load: Dictionary = engine.end_turn()
	var hash_no_load: String = state.canonical_hash()
	_check(bool(save.load_game("r4_v4")), "cargar el save v4")
	_check_eq(state.canonical_hash(), hash_before, "roundtrip v4 complejo: hash canónico idéntico")
	_check_eq(state.rng_state, rng_state_before, "roundtrip v4: rng_state exacto")
	_check_eq(state.rng_position, rng_pos_before, "roundtrip v4: rng_position exacto")
	_check_eq(str(fam.get_character("france", "france_child_2").get("education", "")), "marcial", "roundtrip v4: educación de Juan restaurada")
	_check_eq(dip.get_marriages("france").size(), 1, "roundtrip v4: matrimonio restaurado")
	_check(dip.are_allied("france", "scotland"), "roundtrip v4: alianza con Escocia restaurada")
	_check_eq(dip.get_tributes("france").size(), 1, "roundtrip v4: tributo restaurado")
	_check_eq(dip.get_relation("france", "england"), -40, "roundtrip v4: relación Francia–Inglaterra (−40) restaurada")
	_check_eq(dip.get_support("france"), support_before, "roundtrip v4: apoyo popular restaurado")
	_check_eq(str(dip.get_governor("region_normandia").get("character", "")), "france_courtier_1", "roundtrip v4: gobernador de Normandía restaurado")
	_check_eq(str(dip.get_commander_assignment("army_1").get("character", "")), "france_courtier_2", "roundtrip v4: comandante de army_1 restaurado")
	_check(mil.are_at_war("france", "england") and str(state.get_region("region_inglaterra_sur").get("faction", "")) == "france", "roundtrip v4: guerra y ocupación restauradas")
	_check_eq(state.treasury, treasury_before, "roundtrip v4: tesoro restaurado")
	var r_after_load: Dictionary = engine.end_turn()
	_check_eq(state.canonical_hash(), hash_no_load, "roundtrip v4: cargar y continuar = no cargar (hash final idéntico)")
	_check(not r_after_load.is_empty() and not r_no_load.is_empty(), "roundtrip v4: end_turn tras cargar devuelve boletín")
	# --- roundtrip con batalla N3 activa + estado R4 ---
	_reset()
	fam.educate("france", "france_child_2", "marcial")
	mil.spawn_army("france", "region_normandia", ["militia_spearman", "militia_spearman"])
	mil.spawn_army("england", "region_inglaterra_sur", ["militia_spearman", "crossbowmen"])
	dip.assign_governor("france", "region_normandia", "france_courtier_1")
	var atk: Dictionary = mil.attack_region("france", "region_inglaterra_sur", ["army_1"])
	_check(bool(atk.get("pending", false)) and mil.has_active_battle(), "batalla N3 activa antes de guardar")
	mil.tactical_command(0, "advance")
	mil.tactical_end_turn()
	_check(mil.has_active_battle(), "batalla N3 sigue activa tras la ronda 1")
	var b_hash: String = state.canonical_hash()
	var b_rng: int = state.rng_position
	var b_round: int = int(mil.get_battle().get("round", -1))
	save.save_game("r4_battle")
	var auto_a: Dictionary = mil.tactical_auto_resolve()
	var rep_a: Dictionary = auto_a.get("result", {})
	var hash_a: String = state.canonical_hash()
	save.load_game("r4_battle")
	_check_eq(state.canonical_hash(), b_hash, "roundtrip batalla N3: hash canónico idéntico")
	_check(mil.has_active_battle(), "roundtrip batalla N3: batalla activa restaurada")
	_check_eq(int(mil.get_battle().get("round", -1)), b_round, "roundtrip batalla N3: ronda restaurada")
	_check_eq(state.rng_position, b_rng, "roundtrip batalla N3: rng_position exacto")
	var auto_b: Dictionary = mil.tactical_auto_resolve()
	var rep_b: Dictionary = auto_b.get("result", {})
	_check_eq(str(rep_b.get("winner", "")), str(rep_a.get("winner", "")), "roundtrip batalla N3: mismo ganador al continuar")
	_check_eq(int(rep_b.get("attacker_losses", -1)), int(rep_a.get("attacker_losses", -2)), "roundtrip batalla N3: mismas bajas atacantes")
	_check_eq(int(rep_b.get("defender_losses", -1)), int(rep_a.get("defender_losses", -2)), "roundtrip batalla N3: mismas bajas defensoras")
	_check_eq(state.canonical_hash(), hash_a, "roundtrip batalla N3: mismo hash final")
	# --- roundtrip con herencia pendiente (gobernante a 85; muerte programada por edad) ---
	_reset()
	_freeze_dynasty()
	fam.educate("france", "france_child_2", "marcial")
	_go_to_q4()
	state.dynasty["factions"]["france"]["ruler"]["age"] = 85
	_check(bool(save.save_game("r4_inh")), "guardar con herencia pendiente (gobernante a 85 años)")
	var i_hash: String = state.canonical_hash()
	var i_rng_pos: int = state.rng_position
	var i_death_ev: Array = []
	for ev in fam.build_bulletin_lines().get("events", []):
		i_death_ev.append(str(ev))
	engine.end_turn()
	var hash_no_load_i: String = state.canonical_hash()
	var ruler_no_load: Dictionary = fam.get_ruler("france")
	_check_eq(str(ruler_no_load.get("name", "")), "Juana", "herencia pendiente (sin cargar): hereda Juana")
	_check_eq(int(ruler_no_load.get("command", 0)), 55, "herencia pendiente (sin cargar): Mando 55")
	_check(bool(save.load_game("r4_inh")), "cargar save con herencia pendiente")
	_check_eq(state.canonical_hash(), i_hash, "herencia pendiente: roundtrip hash idéntico")
	_check_eq(state.rng_position, i_rng_pos, "herencia pendiente: rng_position exacto")
	_check_eq(str(fam.get_ruler("france").get("name", "")), "Felipe VI de Valois", "herencia pendiente: el gobernante sigue vivo al cargar")
	engine.end_turn()
	_check_eq(state.canonical_hash(), hash_no_load_i, "herencia pendiente: continuar tras cargar = no cargar (hash final)")
	_check_eq(str(fam.get_ruler("france").get("name", "")), "Juana", "herencia pendiente: misma heredera tras cargar")
	_check_eq(int(fam.get_ruler("france").get("command", 0)), 55, "herencia pendiente: mismo Mando tras cargar")
	_check_eq(mil.get_commander_command("france"), 55, "herencia pendiente: Military.get_commander_command = 55")
	_check_eq(mil.get_commander_portrait_path("france"), "", "herencia pendiente: retrato vacío (iniciales en el mapa)")
	_thaw_dynasty()
	# --- migración v3 → v4 (dinastía mínima, relaciones 0, sin tratados) ---
	_reset()
	mil.recruit("france", "region_normandia", "militia_spearman", 2)
	mil.form_army("france", "region_normandia")
	var v3_state: Dictionary = state.to_dict()
	v3_state.erase("dynasty")
	v3_state.erase("diplomacy")
	var v3_payload: Dictionary = {"header": {"version": 3, "seed": state.seed, "player_faction": "france", "year": state.year, "quarter": state.quarter}, "state": v3_state}
	var f3: FileAccess = FileAccess.open(save.get_save_path("r4_v3"), FileAccess.WRITE)
	_check(f3 != null, "puede escribirse el fixture v3 (sin dynasty/diplomacy)")
	if f3 != null:
		f3.store_string(JSON.stringify(v3_payload))
		f3.close()
	_check(bool(save.load_game("r4_v3")), "un save v3 (sin dynasty/diplomacy) carga en R4")
	_check_eq(state.campaign_id, "dos_coronas_1337", "v3→v4: conserva la campaña")
	_check_eq(mil.get_armies("france").size(), 2, "R7: v3→v4: conserva el estado militar (army_home_france inicial + army_1)")
	_check_eq(state.dynasty.get("factions", {}).size(), 14, "v3→v4: dinastía mínima con las 14 facciones")
	_check_eq(str(fam.get_ruler("france").get("name", "")), "Felipe VI de Valois", "v3→v4: gobernante de Francia según datos")
	_check_eq(int(fam.get_ruler("france").get("age", 0)), 44, "v3→v4: edad del gobernante de datos (44)")
	_check_eq(int(fam.get_ruler("france").get("command", 0)), 74, "v3→v4: Mando del gobernante de datos (74)")
	_check_eq(int(fam.get_ruler("france").get("vigor", 0)), 78, "v3→v4: vigor del gobernante de datos (78)")
	_check(fam.get_spouse("france").is_empty(), "v3→v4: dinastía mínima sin cónyuge")
	_check(fam.get_children_of("france").is_empty(), "v3→v4: dinastía mínima sin hijos")
	_check_eq(str(fam.get_heir("france").get("name", "")), "Carlos de Valois", "v3→v4: heredero de la dinastía mínima = pariente adulto (fallback D-068f)")
	_check_eq(dip.get_relation("france", "england"), 0, "v3→v4: relaciones neutrales (0)")
	_check_eq(dip.get_support("france"), 50, "v3→v4: apoyo inicial 50")
	_check(dip.get_treaties("france").is_empty(), "v3→v4: sin tratados")
	_check_eq(mil.get_commander_command("france"), 74, "v3→v4: Mando de facción = 74")
	_check(save.save_game("r4_v3b"), "v3→v4: el estado migrado se guarda")
	_check_eq(int(save._read_header("r4_v3b").get("version", -1)), 6, "v3→v6: al volver a guardar, cabecera versión 6")
	# --- migración v2 → v4 ---
	_reset()
	engine.end_turn()
	var rng_pos_v2: int = state.rng_position
	var v2_state: Dictionary = state.to_dict()
	v2_state.erase("military")
	v2_state.erase("dynasty")
	v2_state.erase("diplomacy")
	var v2_payload: Dictionary = {"header": {"version": 2, "seed": state.seed, "player_faction": "france", "year": state.year, "quarter": state.quarter}, "state": v2_state}
	var f2: FileAccess = FileAccess.open(save.get_save_path("r4_v2"), FileAccess.WRITE)
	if f2 != null:
		f2.store_string(JSON.stringify(v2_payload))
		f2.close()
	_check(bool(save.load_game("r4_v2")), "un save v2 (sin military/dynasty/diplomacy) carga en R4")
	_check_eq(state.campaign_id, "dos_coronas_1337", "v2→v4: conserva la campaña")
	_check(mil.get_armies("").is_empty() and mil.get_wars("").is_empty(), "v2→v4: military con defaults vacíos")
	_check_eq(state.rng_position, rng_pos_v2, "v2→v4: RNG persistido conservado")
	_check_eq(state.dynasty.get("factions", {}).size(), 14, "v2→v4: dinastía mínima con 14 facciones")
	_check_eq(str(fam.get_ruler("france").get("name", "")), "Felipe VI de Valois", "v2→v4: gobernante de Francia")
	_check_eq(dip.get_relation("france", "scotland"), 0, "v2→v4: relaciones neutrales (0)")
	_check_eq(dip.get_support("france"), 50, "v2→v4: apoyo 50")
	_check(dip.get_treaties("france").is_empty(), "v2→v4: sin tratados")
	# --- v1 real → muestra R1 con Familia/Diplomacia deshabilitadas ---
	var v1_payload: Dictionary = _read_json("res://tests/fixtures/r2_save_v1_real.json")
	var f1: FileAccess = FileAccess.open(save.get_save_path("r4_v1"), FileAccess.WRITE)
	if f1 != null:
		f1.store_string(JSON.stringify(v1_payload))
		f1.close()
	_check(bool(save.load_game("r4_v1")), "un save v1 real (de gk2f-r1) sigue cargando en R4")
	_check_eq(state.campaign_id, "muestra_r1", "v1→R1: camino de muestra R1")
	_check(not state.is_campaign, "v1→R1: no se convierte en campaña")
	_check(state.dynasty.get("factions", {}).is_empty() and state.diplomacy.get("support", {}).is_empty(), "v1→R1: dinastía y diplomacia vacías (sin campaña)")
	_check(fam.get_ruler("francia").is_empty(), "v1→R1: sin gobernante dinástico")
	_check_eq(str(fam.marry("francia", "france", "x").get("reason", "")), "campaign_only", "v1→R1: family.marry → campaign_only")
	_check_eq(str(dip.propose_alliance("francia", "france", 3).get("reason", "")), "campaign_only", "v1→R1: diplomacy.propose_alliance → campaign_only")
	_check_eq(str(dip.bribe("francia", "france").get("reason", "")), "campaign_only", "v1→R1: diplomacy.bribe → campaign_only")
	# --- v0 legado sin cabecera → muestra R1 ---
	engine.start_new_game("francia", 777, "principiante")
	var v0_state: Dictionary = state.to_dict()
	var f0: FileAccess = FileAccess.open(save.get_save_path("r4_v0"), FileAccess.WRITE)
	if f0 != null:
		f0.store_string(JSON.stringify(v0_state))
		f0.close()
	_check(bool(save.load_game("r4_v0")), "un save v0 legado sin cabecera carga en R4")
	_check_eq(state.player_faction, "francia", "v0: conserva la facción de muestra")
	_check(not state.is_campaign, "v0: muestra R1")
	_check(state.dynasty.get("factions", {}).is_empty() and state.diplomacy.get("support", {}).is_empty(), "v0: dinastía y diplomacia vacías")
	_check_eq(str(fam.educate("francia", "x", "marcial").get("reason", "")), "campaign_only", "v0: family.educate → campaign_only")
	_check_eq(str(dip.assign_governor("francia", "x", "y").get("reason", "")), "campaign_only", "v0: diplomacy.assign_governor → campaign_only")
	save.clear_all_saves()
	_reset()


# ---------------------------------------------------------------------------
# C8 — IA: determinismo, paz, alianzas, ofertas, gobiernos, familia
# ---------------------------------------------------------------------------

func _test_ai() -> void:
	_begin("C8 · IA: determinismo (sin RNG en diplomacia), paz IA–IA, ofertas, gobernadores, herencia y educación")
	# --- determinismo de 2 años (misma semilla -> mismo hash) ---
	_reset()
	for i in range(8):
		engine.end_turn()
	var hash_a: String = state.canonical_hash()
	var sup_a: int = dip.get_support("france")
	var ruler_a: String = str(fam.get_ruler("france").get("name", ""))
	var rng_a: int = state.rng_position
	_reset()
	for i in range(8):
		engine.end_turn()
	_check_eq(state.canonical_hash(), hash_a, "determinismo: 8 trimestres con semilla 1337 → mismo hash canónico")
	_check_eq(dip.get_support("france"), sup_a, "determinismo: mismo apoyo popular")
	_check_eq(str(fam.get_ruler("france").get("name", "")), ruler_a, "determinismo: mismo gobernante")
	_check_eq(state.rng_position, rng_a, "determinismo: misma posición de RNG")
	# --- dip.resolve_quarter no consume RNG ---
	_reset()
	state.quarter = 4
	var rng0: int = state.rng_position
	dip.resolve_quarter({})
	_check_eq(state.rng_position, rng0, "IA diplomática: resolve_quarter no consume RNG (Q4)")
	# --- IA propone paz al jugador: guerra larga ---
	_reset()
	mil.recruit("france", "region_normandia", "militia_spearman", 2)
	mil.form_army("france", "region_normandia")
	mil.attack_region("france", "region_inglaterra_sur", ["army_1"])
	state.military["wars"][0]["since_turn"] = _ti() - 7
	state.quarter = 4
	rng0 = state.rng_position
	dip.resolve_quarter({})
	_check_eq(state.rng_position, rng0, "IA diplomática con guerra: resolve_quarter no consume RNG")
	var offers: Array = dip.get_offers_to("france")
	var peace_offer: Dictionary = {}
	for o in offers:
		if str((o as Dictionary).get("kind", "")) == "peace" and str((o as Dictionary).get("from", "")) == "england":
			peace_offer = o
	_check(not peace_offer.is_empty(), "IA propone paz: Inglaterra (agotada / guerra larga) envía oferta de paz")
	var ev_po: String = "\n".join(dip.build_bulletin_lines().get("events", []))
	_check(ev_po.contains("te propone la paz"), "boletín: oferta de paz de la IA")
	if not peace_offer.is_empty():
		var acc: Dictionary = dip.accept_offer(str(peace_offer.get("id", "")))
		_check(bool(acc.get("ok", false)) and not mil.are_at_war("france", "england"), "aceptar la oferta de paz: termina la guerra")
		_check(dip.are_peace_forced("france", "england"), "aceptar la oferta de paz: paz forzosa activa")
	# --- IA–IA: paz (HRE fuerte vs Bohemia débil, guerra larga) ---
	_reset()
	mil.spawn_army("hre", "region_austria", ["teutonic_knights", "teutonic_knights", "teutonic_knights", "teutonic_knights"])
	mil.spawn_army("bohemia", "region_bohemia", ["militia_spearman"])
	_check(dip.get_power("hre") > dip.get_power("bohemia"), "fixture paz IA–IA: HRE (%d) más fuerte que Bohemia (%d)" % [dip.get_power("hre"), dip.get_power("bohemia")])
	mil._declare_war("hre", "bohemia")
	_check(mil.are_at_war("hre", "bohemia"), "fixture paz IA–IA: guerra HRE–Bohemia")
	var w_idx: int = -1
	for i in range(state.military["wars"].size()):
		var w: Dictionary = state.military["wars"][i]
		if (str(w.get("a", "")) == "hre" and str(w.get("b", "")) == "bohemia") or (str(w.get("a", "")) == "bohemia" and str(w.get("b", "")) == "hre"):
			w_idx = i
	if w_idx >= 0:
		state.military["wars"][w_idx]["since_turn"] = _ti() - 8
	state.quarter = 4
	rng0 = state.rng_position
	dip.resolve_quarter({})
	_check_eq(state.rng_position, rng0, "paz IA–IA: sin consumo de RNG")
	_check(not mil.are_at_war("hre", "bohemia"), "paz IA–IA: la guerra HRE–Bohemia termina en paz")
	var pe_hre: bool = false
	for pt in dip.get_peaces("hre"):
		if str((pt as Dictionary).get("with", pt.get("other", ""))) == "bohemia" or str((pt as Dictionary).get("b", "")) == "bohemia":
			pe_hre = true
	if not pe_hre:
		for p in state.diplomacy.get("peaces", []):
			var pd: Dictionary = p
			if (str(pd.get("a", "")) == "hre" and str(pd.get("b", "")) == "bohemia") or (str(pd.get("a", "")) == "bohemia" and str(pd.get("b", "")) == "hre"):
				pe_hre = true
	_check(pe_hre, "paz IA–IA: paz forzosa HRE–Bohemia registrada")
	# --- IA–IA: alianza (relación alta, posturas no agresivas) ---
	_reset()
	state.diplomacy["relations"]["bohemia|hre"] = 60
	state.quarter = 4
	dip.resolve_quarter({})
	_check(dip.are_allied("hre", "bohemia"), "IA–IA: alianza HRE–Bohemia con relación 60")
	# --- ofertas de alianza y tributo al jugador ---
	_reset()
	state.diplomacy["relations"]["france|papacy"] = 25
	state.quarter = 4
	dip.resolve_quarter({})
	var offs: Array = dip.get_offers_to("france")
	var off_alliance: Dictionary = {}
	var off_tribute: Dictionary = {}
	var kinds: Array = []
	for o in offs:
		var od: Dictionary = o
		kinds.append(str(od.get("kind", "")) + ":" + str(od.get("from", "")))
		if str(od.get("kind", "")) == "alliance":
			off_alliance = od
		if str(od.get("kind", "")) == "tribute":
			off_tribute = od
	_check(not off_alliance.is_empty() and str(off_alliance.get("from", "")) == "scotland", "oferta de alianza de Escocia (defensiva, relación 45) al jugador")
	_check(not off_tribute.is_empty() and str(off_tribute.get("from", "")) == "papacy", "oferta de tributo del Papado (defensiva, relación 25) al jugador")
	var n_offers: int = offs.size()
	dip.resolve_quarter({})
	_check_eq(dip.get_offers_to("france").size(), n_offers, "ofertas IA: no se duplican al repetir la resolución")
	if not off_alliance.is_empty():
		var aa: Dictionary = dip.accept_offer(str(off_alliance.get("id", "")))
		_check(bool(aa.get("ok", false)) and dip.are_allied("france", "scotland"), "aceptar oferta de alianza de Escocia: aliados")
	if not off_tribute.is_empty():
		var at: Dictionary = dip.accept_offer(str(off_tribute.get("id", "")))
		var has_in: bool = false
		for tt in dip.get_tributes("france"):
			if str((tt as Dictionary).get("direction", "")) == "in" and str((tt as Dictionary).get("from", "")) == "papacy":
				has_in = true
		_check(bool(at.get("ok", false)) and has_in, "aceptar oferta de tributo del Papado: tributo entrante 150 oro/año")
	# --- gobiernos IA: personaje de más vigor -> región más rentable; hasta 2 ---
	_reset()
	var expected: Dictionary = {}
	for fid_v in state.factions.keys():
		var fid: String = str(fid_v)
		if fid == "france":
			continue
		var cands: Array = dip.get_governor_candidates(fid)
		cands.sort_custom(func(a: Variant, b: Variant) -> bool:
			var va: int = int((a as Dictionary).get("vigor", 0))
			var vb: int = int((b as Dictionary).get("vigor", 0))
			if va != vb:
				return va > vb
			return str((a as Dictionary).get("id", "")) < str((b as Dictionary).get("id", "")))
		var regs: Array = state.get_owned_region_ids(fid)
		regs.sort_custom(func(a: Variant, b: Variant) -> bool:
			var wa: int = int(state.get_region(str(a)).get("base_wealth", 0))
			var wb: int = int(state.get_region(str(b)).get("base_wealth", 0))
			if wa != wb:
				return wa > wb
			return str(a) < str(b))
		var picks: Array = []
		for k in range(mini(mini(2, cands.size()), regs.size())):
			picks.append({"region": str(regs[k]), "character": str((cands[k] as Dictionary).get("id", ""))})
		expected[fid] = picks
	state.quarter = 4
	dip.resolve_quarter({})
	var gov_ok: bool = true
	var gov_bad: Array = []
	var gov_total: int = 0
	for fid_v in expected.keys():
		var fid: String = str(fid_v)
		var picks_e: Array = expected[fid]
		for pk in picks_e:
			var p: Dictionary = pk
			gov_total += 1
			var gv: Dictionary = dip.get_governor(str(p.get("region", "")))
			if str(gv.get("character", "")) != str(p.get("character", "")) or str(gv.get("faction", "")) != fid:
				gov_ok = false
				gov_bad.append("%s:%s" % [fid, str(p.get("region", ""))])
		var n_gov: int = dip.get_governed_regions(fid).size()
		if n_gov != picks_e.size():
			gov_ok = false
			gov_bad.append("%s: count %d != %d" % [fid, n_gov, picks_e.size()])
	_check(gov_ok, "IA de gobierno: cada facción IA asigna hasta 2 gobernadores (más vigor -> región más rentable) [%d gobernadores] %s" % [gov_total, str(gov_bad.slice(0, 4))])
	_check_eq(gov_total, 26, "IA de gobierno: 13 facciones IA × 2 gobernadores = 26")
	# --- IA: herencia (HRE a 85) y educación por postura ---
	_reset()
	_freeze_dynasty()
	var old_hre_name: String = str(fam.get_ruler("hre").get("name", ""))
	var hre_children: Array = fam.get_children_of("hre")
	state.dynasty["factions"]["hre"]["ruler"]["age"] = 85
	_go_to_q4()
	var ai_res: Dictionary = engine.end_turn()
	var new_hre: Dictionary = fam.get_ruler("hre")
	_check(str(new_hre.get("name", "")) != old_hre_name, "IA hereda gobernante: HRE (%s → %s)" % [old_hre_name, str(new_hre.get("name", ""))])
	_check_eq(mil.get_commander_name("hre"), str(new_hre.get("name", "")), "IA hereda: Military.get_commander_name de HRE actualizado")
	_check_eq(mil.get_commander_command("hre"), int(new_hre.get("command", -1)), "IA hereda: Military.get_commander_command = Mando del heredero (%d)" % int(new_hre.get("command", -1)))
	_check(fam.get_spouse("hre").is_empty(), "IA hereda: cónyuge del difunto retirado")
	var posture_edu: Dictionary = {"agresiva": "marcial", "equilibrada": "cortesana", "defensiva": "eclesiastica"}
	var edu_ok: bool = true
	var edu_bad: Array = []
	for fid_v in state.factions.keys():
		var fid: String = str(fid_v)
		if fid == "france":
			continue
		var posture: String = str(state.get_faction(fid).get("military_posture", "equilibrada"))
		var want: String = str(posture_edu.get(posture, "cortesana"))
		for c in fam.get_minor_children(fid):
			if str((c as Dictionary).get("education", "")) != want:
				edu_ok = false
				edu_bad.append("%s:%s(%s)" % [fid, str((c as Dictionary).get("name", "")), posture])
	_check(edu_ok, "IA de familia: hijos menores educados según postura (agresiva→marcial, equilibrada→cortesana, defensiva→eclesiástica) %s" % str(edu_bad.slice(0, 4)))
	var ev_ai: String = _cat_text(ai_res, "events")
	_check(not ev_ai.contains("Luis IV de Baviera") and not ev_ai.contains("sucede en el trono de Sacro Imperio"), "herencia IA: el evento de HRE (player=false) no aparece en el boletín del jugador")
	_check(int(ai_res.get("economy_result", {}).get("family", {}).get("ai", {}).get("inheritances", 0)) >= 1, "herencia IA: economy_result.family.ai.inheritances >= 1 (%d)" % int(ai_res.get("economy_result", {}).get("family", {}).get("ai", {}).get("inheritances", 0)))
	_thaw_dynasty()
	_reset()


# ---------------------------------------------------------------------------
# C7 — textos, errores y pantallas
# ---------------------------------------------------------------------------

func _test_texts() -> void:
	_begin("C7 · textos (es.json, schema, claves R4), errores y pantallas nuevas")
	var text_data: Variant = _read_json(TEXT_PATH)
	var schema: Variant = _read_json(SCHEMA_DIR + "text.schema.json")
	var e: Array = validator.validate(text_data, schema)
	_check(e.is_empty(), "es.json valida contra text.schema.json (%s)" % str(e.slice(0, 3)))
	var es: Dictionary = text_data
	var sec: Dictionary = es.get("sections", {})
	_check(sec.has("family") and sec.has("diplomacy"), "es.json tiene secciones family y diplomacy")
	_check(sec.get("family", {}).has("lines") and sec.get("family", {}).has("annual"), "es.json: family.lines y family.annual")
	var fam_missing: Array = []
	for kind in R4_FAMILY_KINDS:
		if str(sec.get("family", {}).get("lines", {}).get(kind, "")) == "":
			fam_missing.append("lines." + kind)
		if str(sec.get("family", {}).get("annual", {}).get(kind, "")) == "":
			fam_missing.append("annual." + kind)
	_check(fam_missing.is_empty(), "family.lines/annual cubren los 10 tipos de evento %s" % str(fam_missing))
	var dip_missing: Array = []
	for kind in R4_DIPLOMACY_KINDS:
		if str(sec.get("diplomacy", {}).get("lines", {}).get(kind, "")) == "":
			dip_missing.append("lines." + kind)
		if str(sec.get("diplomacy", {}).get("annual", {}).get(kind, "")) == "":
			dip_missing.append("annual." + kind)
	_check(dip_missing.is_empty(), "diplomacy.lines/annual cubren los 18 tipos de evento %s" % str(dip_missing))
	var help_missing: Array = []
	for key in R4_HELP_KEYS:
		var h: Dictionary = sec.get("help", {}).get(key, {}) if typeof(sec.get("help", {}).get(key, {})) == TYPE_DICTIONARY else {}
		if str(h.get("title", "")) == "" or str(h.get("text", "")).length() < 80 or str(h.get("advisor", "")) == "":
			help_missing.append(key)
	_check(help_missing.is_empty(), "help: 13 contextos R4 con title/text/advisor completos %s" % str(help_missing))
	var council_ok: bool = true
	for a in ["marriage", "educate", "tree"]:
		if str(sec.get("council", {}).get("family", {}).get("actions", {}).get(a, {}).get("label", "")) == "":
			council_ok = false
	for a in ["alliance", "tribute", "vassal", "bribe", "peace"]:
		if str(sec.get("council", {}).get("diplomacy", {}).get("actions", {}).get(a, {}).get("label", "")) == "":
			council_ok = false
	_check(council_ok, "council.family (3) y council.diplomacy (5) acciones con etiqueta/descripción")
	for scr in ["family", "diplomacy", "governors"]:
		_check(sec.get("screens", {}).has(scr) and str(sec.get("screens", {}).get(scr, {}).get("title", "")) != "", "screens.%s con title" % scr)
	_check(str(sec.get("bulletin", {}).get("lines", {}).get("diplomacy_gold", "")) != "", "bulletin.lines.diplomacy_gold definido")
	var errs: Dictionary = sec.get("errors", {})
	var err_ok: bool = true
	for code in R4_ERROR_CODES:
		if str(errs.get(code, "")) == "":
			err_ok = false
	_check(err_ok, "12 códigos de error R4 con texto (total errores: %d)" % errs.size())
	_check(errs.size() >= 59, "es.json conserva los 47 códigos previos + 12 R4 (59)")
	# fan-out de textos: familia/diplomacia usan claves existentes
	_check_eq(fam.text("family.educations.marcial.name"), "Marcial", "Family.text lee family.educations.marcial.name")
	_check(fam.text("family.lines.marriage", {"child": "Juana", "target_name": "Reino de Escocia", "years": 3, "bonus": 25}).contains("Juana casa con la Casa de Reino de Escocia"), "Family.text sustituye variables")
	_check(dip.text("diplomacy.lines.alliance", {"target_name": "Reino de Escocia", "years": 3}).contains("Reino de Escocia"), "Diplomacy.text sustituye variables")
	_check(ui.get_help_text("diplomacy_peace").contains("PASO 1"), "UI.get_help_text('diplomacy_peace') con PASOS")
	_check(ui.get_help_text("family_educate").contains("marcial"), "UI.get_help_text('family_educate') con formaciones")
	_check(ui.get_help_keys().has("governors_commander") and ui.get_help_keys().has("family_tree"), "UI fusiona las ayudas R4 de es.json")
	# --- comprobación estática de pantallas nuevas ---
	var files: Array = ["res://ui/screens/family_screen.gd", "res://ui/screens/diplomacy_screen.gd", "res://ui/screens/governors_screen.gd"]
	var forbidden: Array = ["Reclutar", "Atacar", "Batalla", "Volver", "Avanzar", "Mantener", "Retirarse"]
	var sf_ok: bool = true
	var sf_bad: Array = []
	for fpath in files:
		if not FileAccess.file_exists(fpath):
			sf_ok = false
			sf_bad.append(fpath + ":ausente")
			continue
		var src: String = FileAccess.get_file_as_string(fpath)
		if not src.contains("get_help_context"):
			sf_ok = false
			sf_bad.append(fpath + ":help")
		if not (src.contains("eco_text") or src.contains("mil_text") or src.contains("fam_text") or src.contains("dip_text")):
			sf_ok = false
			sf_bad.append(fpath + ":textos")
		for lit in forbidden:
			if src.contains("\"" + lit):
				sf_ok = false
				sf_bad.append(fpath + ":" + lit)
	_check(sf_ok, "pantallas R4 presentes, con ayuda y textos externalizados, sin literales prohibidos %s" % str(sf_bad.slice(0, 5)))
	var fam_src: String = FileAccess.get_file_as_string("res://ui/screens/family_screen.gd") if FileAccess.file_exists("res://ui/screens/family_screen.gd") else ""
	_check(fam_src.contains("get_ruler_portrait_path") or fam_src.contains("RulerPortrait") or fam_src.contains("PortraitTexture"), "familia usa el retrato TSB del gobernante (get_ruler_portrait_path/PortraitTexture) con fallback")
	_check(fam_src.contains("get_children_of") and fam_src.contains("get_tree_data"), "familia usa get_children_of/get_tree_data")
	var dip_src: String = FileAccess.get_file_as_string("res://ui/screens/diplomacy_screen.gd") if FileAccess.file_exists("res://ui/screens/diplomacy_screen.gd") else ""
	_check(dip_src.contains("get_treaties") and dip_src.contains("get_offers_to"), "diplomacia muestra tratados con cuenta regresiva y ofertas")
	_check(dip_src.contains("get_ruler_portrait_path") or dip_src.contains("PortraitTexture") or dip_src.contains("portrait"), "diplomacia usa retratos TSB de las casas")
	var gov_src: String = FileAccess.get_file_as_string("res://ui/screens/governors_screen.gd") if FileAccess.file_exists("res://ui/screens/governors_screen.gd") else ""
	_check(gov_src.contains("assign_governor") and gov_src.contains("assign_commander") and gov_src.contains("get_governor_bonus"), "gobernadores/comandantes usan assign_governor/assign_commander/get_governor_bonus")
	var ui_src: String = FileAccess.get_file_as_string("res://autoload/ui_manager.gd")
	_check(ui_src.contains("\"family\"") and ui_src.contains("\"diplomacy\"") and ui_src.contains("\"governors\""), "ui_manager registra family/diplomacy/governors")
	_check(ui_src.contains("ADVISOR_PORTRAIT_PATH") and ui_src.contains("advisor_economy.png"), "ui_manager conserva el retrato del Consejero de Economía (R2)")
	var council_src: String = FileAccess.get_file_as_string("res://ui/screens/council_screen.gd")
	_check(council_src.contains("family") and council_src.contains("diplomacy") and council_src.contains("GovernmentButton"), "Consejo integra Familia/Diplomacia y el botón de Gobernadores y comandantes")
	var map_src: String = FileAccess.get_file_as_string("res://ui/screens/map_screen.gd")
	_check(map_src.contains("get_treaties") or map_src.contains("RegionTreatiesLabel"), "mapa muestra tratados con cuenta regresiva en la ficha de facción")
	_check(map_src.contains("get_commander_portrait_path") or map_src.contains("portrait_path") or map_src.contains("PortraitTexture"), "mapa sigue usando el retrato del soberano (dinámico)")


# ---------------------------------------------------------------------------
# C6 — arte: 0 generación, retratos TSB, manifiesto sin altas
# ---------------------------------------------------------------------------

func _test_art() -> void:
	_begin("C6 · arte: 0 generación en R4, 14 retratos TSB usados, manifest.transferred sin altas")
	var manifest: Dictionary = _read_json(ART_DIR + "manifest.json")
	var transferred: Array = manifest.get("transferred", [])
	var assets: Array = manifest.get("assets", [])
	_check_eq(transferred.size(), 264, "manifest.transferred conserva 264 assets de TSB (sin altas en R4)")
	var r4_r2_assets: int = 0
	for av4 in assets:
		if typeof(av4) == TYPE_DICTIONARY and str((av4 as Dictionary).get("kind", "")) != "court_portrait":
			r4_r2_assets += 1
	_check_eq(r4_r2_assets, 14, "manifest.assets conserva los 14 assets OMG de R2 (más los court_portrait del encargo de arte)")
	var bad_tr: int = 0
	for tv in transferred:
		var t: Dictionary = tv
		var p: String = ART_DIR + str(t.get("path", ""))
		if not FileAccess.file_exists(p):
			bad_tr += 1
	_check_eq(bad_tr, 0, "los 264 assets transferidos existen en content/tsb/art/")
	var portraits: Array = []
	for tv in transferred:
		if str((tv as Dictionary).get("kind", "")) == "ruler_portrait":
			portraits.append(tv)
	_check_eq(portraits.size(), 14, "14 retratos de soberanos transferidos (R3)")
	_check(FileAccess.file_exists("res://docs/qa/evidence/r4/art_audit.md"), "docs/qa/evidence/r4/art_audit.md existe")
	var audit: String = FileAccess.get_file_as_string("res://docs/qa/evidence/r4/art_audit.md") if FileAccess.file_exists("res://docs/qa/evidence/r4/art_audit.md") else ""
	_check(audit.contains("Transferido") and (audit.contains("0 generación") or audit.contains("0 generados") or audit.contains("0 assets generados")), "art_audit.md (R4) documenta decisión por necesidad y 0 generación")
	_check(audit.contains("iniciales") or audit.contains("placeholder"), "art_audit.md documenta el fallback de iniciales para personajes sin retrato TSB")
	var preview_dir: String = "res://docs/qa/evidence/r4/art_previews"
	_check(not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(preview_dir)) or DirAccess.open(ProjectSettings.globalize_path(preview_dir)).get_files().is_empty(), "sin art_previews nuevas en R4 (no hubo generación que aprobar)")
	var fam_src: String = FileAccess.get_file_as_string("res://ui/screens/family_screen.gd") if FileAccess.file_exists("res://ui/screens/family_screen.gd") else ""
	_check(fam_src.contains("get_ruler_portrait_path"), "pantalla de familia usa get_ruler_portrait_path (retrato TSB)")
	var dip_src: String = FileAccess.get_file_as_string("res://ui/screens/diplomacy_screen.gd") if FileAccess.file_exists("res://ui/screens/diplomacy_screen.gd") else ""
	_check(dip_src.contains("get_ruler_portrait_path") or dip_src.contains("get_commander_portrait_path"), "pantalla de diplomacia usa retratos TSB de las casas")


# ---------------------------------------------------------------------------
# C10 — reglas inmutables y no regresión
# ---------------------------------------------------------------------------

func _test_governance() -> void:
	_begin("C10 · reglas inmutables y no regresión (campañas, fases R4, economía R2, fórmula R3)")
	_check(not FileAccess.file_exists("res://REA_GK2_report.md"), "REA_GK2_report.md no está en la raíz")
	_check(not FileAccess.file_exists("res://docs/REA_GK2_report.md"), "REA_GK2_report.md no está en docs/")
	_check_eq(state.enabled_campaigns, ["dos_coronas_1337"], "ENABLED_CAMPAIGNS = [dos_coronas_1337]")
	var council_raw: Dictionary = _read_json("res://data/council_actions.json")
	var phases_ok: bool = true
	for mv in (council_raw.get("ministries", []) as Array):
		var m: Dictionary = mv
		if str(m.get("id", "")) in ["family", "diplomacy"]:
			if str(m.get("phase", "")) != "R4":
				phases_ok = false
			for av in (m.get("actions", []) as Array):
				if str((av as Dictionary).get("phase", "")) != "R4":
					phases_ok = false
	_check(phases_ok, "council_actions.json conserva Familia y Diplomacia en fase R4 (R3-1187)")
	var facs_raw: Array = _read_json(DATA_DIR + "factions.json").get("factions", [])
	var only_1337: bool = true
	for fv in facs_raw:
		if int((fv as Dictionary).get("start_year", 1337)) != 1337:
			only_1337 = false
	_check(only_1337 and facs_raw.size() == 14, "solo facciones de 1337 (sin 1402/1453)")
	_check(not FileAccess.file_exists("res://content/tsb/data/scenarios_1402.json") and not FileAccess.file_exists("res://content/tsb/data/scenarios_1453.json"), "sin escenarios 1402/1453 nuevos")
	# autoloads: 8 (State, Save, Engine, Economy, Military, Family, Diplomacy, UI)
	var autoload_ok: bool = true
	for nm in ["State", "Save", "Engine", "Economy", "Military", "Family", "Diplomacy", "UI"]:
		if root.get_node_or_null(nm) == null:
			autoload_ok = false
	_check(autoload_ok, "autoloads R4 registrados (Family y Diplomacy) sin retirar los R1-R3")
	# R2 economía sin regresión con 0 gobernadores: producción base de Normandía y Anjou/Isla de Francia
	_reset()
	var p_norm: Dictionary = eco.get_region_production("region_normandia")
	_check_eq(int((p_norm.get("goods", {}) as Dictionary).get("grano", 0)), 14, "R2 sin regresión: Normandía grano 14 sin gobernador")
	_check_eq(int((p_norm.get("goods", {}) as Dictionary).get("lana", 0)), 6, "R2 sin regresión: Normandía lana 6 sin gobernador")
	var p_idf: Dictionary = eco.get_region_production("region_ile_de_france")
	_check_eq(int(p_idf.get("gold", 0)), 18, "R2 sin regresión: Isla de Francia oro base 18 sin gobernador")
	var ledger: Dictionary = state.economy.get("quarter_ledger", {})
	if ledger.is_empty():
		ledger = state._new_ledger()
	_check(ledger.has("military_gold") and ledger.has("diplomacy_gold") and int(ledger.get("diplomacy_gold", -1)) == 0, "ledger: military_gold y diplomacy_gold (0) conservados")
	# R3 fórmula de poder sin regresión (constantes y resultado 8,20 con Felipe VI)
	mil.recruit("france", "region_normandia", "militia_spearman", 2)
	mil.form_army("france", "region_normandia")
	_check_eq(mil.get_army_power(mil.get_army("army_1"), "region_normandia", false, "N1"), 8.2, "R3 sin regresión: 2 milicias en llanura con Mando 74 = 8,20")
	_check_eq(mil.get_unit("militia_spearman").get("cost_gold", 0), 45, "R2/R3 sin regresión: coste de milicia = 45 oro")
	var mdata: Dictionary = _read_json(MILITARY_PATH)
	var pw: Dictionary = mdata.get("power", {})
	_check_close(float(pw.get("command_factor_per_point", 0.0)), 0.004, 0.0001, "R3 sin regresión: power.command_factor_per_point = 0,004")
	_check_close(float(pw.get("command_factor_min", 0.0)), 0.90, 0.0001, "R3 sin regresión: power.command_factor_min = 0,90")
	_check_close(float(pw.get("command_factor_max", 0.0)), 1.15, 0.0001, "R3 sin regresión: power.command_factor_max = 1,15")
	# 47 regiones / 17 unidades / 14 comandantes
	_check_eq(state.regions.size(), 47, "campaña: 47 regiones")
	_check_eq(mil.get_unit_ids().size(), 17, "17 unidades")
	_check_eq((mdata.get("commanders", {}) as Dictionary).size(), 14, "14 comandantes")
	_check(mil.get_commander_command("france") == 74 and mil.get_commander_portrait_path("france") != "", "comandante de Francia (retrato TSB) intacto")
	# sin audio ni exportación web en R4
	_check(not FileAccess.file_exists("res://export_presets.cfg"), "sin exportación web/configuración de export en R4")
	_reset()



# ---------------------------------------------------------------------------
# AG-4 R4 — regresiones de la auditoría independiente (M-1, m-2…m-6)
# ---------------------------------------------------------------------------

func _test_audit_regressions() -> void:
	_begin("AG-4 · regresiones R4: comandante huérfano (M-1), heredera casada (m-2), Mando 0 (m-3), gobernador de región perdida (m-4), vasallaje/paz (m-5) y tope de apoyo (m-6)")
	# --- M-1: comandante de ejército disuelto queda libre y no bloquea ---
	_reset()
	mil.recruit("france", "region_normandia", "militia_spearman", 2)
	mil.form_army("france", "region_normandia")
	var asg1: Dictionary = dip.assign_commander("france", "army_1", "france_courtier_1")
	_check(bool(asg1.get("ok", false)), "AG-4 M-1: asignar comandante a army_1: ok")
	var dis1: Dictionary = mil.disband_army("france", "army_1")
	_check(bool(dis1.get("ok", false)), "AG-4 M-1: disolver army_1: ok")
	_check(not (state.diplomacy.get("commanders", {}) as Dictionary).has("army_1"), "AG-4 M-1: al disolver el ejército se limpia su comandante en diplomacy.commanders")
	_check(dip.get_commander_assignment("army_1").is_empty(), "AG-4 M-1: get_commander_assignment(army_1) vacío")
	var cands_free: Array = []
	for c in dip.get_governor_candidates("france"):
		cands_free.append(str((c as Dictionary).get("id", "")))
	_check(cands_free.has("france_courtier_1"), "AG-4 M-1: el comandante liberado vuelve a ser candidato")
	var ag1: Dictionary = dip.assign_governor("france", "region_normandia", "france_courtier_1")
	_check(bool(ag1.get("ok", false)), "AG-4 M-1: el comandante liberado puede ser gobernador (sin character_busy)")
	# --- m-3: Mando 0 no es candidato a comandante ni gasta PG ---
	_reset()
	mil.recruit("france", "region_normandia", "militia_spearman", 2)
	mil.form_army("france", "region_normandia")
	var cmd_ids: Array = []
	for c in dip.get_commander_candidates("france"):
		cmd_ids.append(str((c as Dictionary).get("id", "")))
	_check(not cmd_ids.has("france_child_1"), "AG-4 m-3: Juana (Mando 0 antes del primer Q4) no es candidata a comandante")
	_check(not cmd_ids.has("france_child_2"), "AG-4 m-3: Juan (menor) no es candidato a comandante")
	var pg_m3: int = engine.get_pg_remaining()
	var ac_m3: Dictionary = dip.assign_commander("france", "army_1", "france_child_1")
	_check(not bool(ac_m3.get("ok", false)) and str(ac_m3.get("reason", "")) == "invalid_character", "AG-4 m-3: asignar comandante con Mando 0 → invalid_character")
	_check_eq(engine.get_pg_remaining(), pg_m3, "AG-4 m-3: el rechazo no gasta PG")
	var gov_ids: Array = []
	for c in dip.get_governor_candidates("france"):
		gov_ids.append(str((c as Dictionary).get("id", "")))
	_check(gov_ids.has("france_child_1"), "AG-4 m-3: Juana sigue siendo candidata a gobernadora (el bonus no depende del Mando)")
	# --- m-6: support_last_delta acumula el cambio real en los topes ---
	_reset()
	state.diplomacy["support"]["france"] = 98
	state.diplomacy["support_last_delta"]["france"] = 0
	dip.add_support("france", 5, "test_cap")
	_check_eq(dip.get_support("france"), 100, "AG-4 m-6: apoyo 98+5 se recorta a 100")
	_check_eq(dip.get_support_delta("france"), 2, "AG-4 m-6: support_last_delta refleja el cambio real (+2, no +5)")
	state.diplomacy["support"]["france"] = 3
	state.diplomacy["support_last_delta"]["france"] = 0
	dip.add_support("france", -10, "test_cap")
	_check_eq(dip.get_support("france"), 0, "AG-4 m-6: apoyo 3−10 se recorta a 0")
	_check_eq(dip.get_support_delta("france"), -3, "AG-4 m-6: support_last_delta refleja el cambio real (−3, no −10)")
	# --- m-4: gobernador de región perdida no da bonus ni apoyo ---
	_reset()
	mil.recruit("france", "region_normandia", "militia_spearman", 2)
	var ag2: Dictionary = dip.assign_governor("france", "region_normandia", "france_courtier_1")
	_check(bool(ag2.get("ok", false)), "AG-4 m-4: gobernador en Normandía: ok")
	_check_close(dip.get_governor_bonus("region_normandia"), 0.10, 0.0001, "AG-4 m-4: bonus 0,10 con la región propia")
	state.get_region("region_normandia")["faction"] = "england"
	_check_close(dip.get_governor_bonus("region_normandia"), 0.0, 0.0001, "AG-4 m-4: región perdida → bonus 0,0")
	state.diplomacy["support"]["france"] = 50
	state.diplomacy["support_last_delta"]["france"] = 0
	dip.resolve_quarter({})
	_check_eq(dip.get_support("france"), 50, "AG-4 m-4: el gobernador de región perdida no suma +1 de apoyo")
	_check_eq(dip.get_support_delta("france"), 0, "AG-4 m-4: delta de apoyo 0 con el gobernador caducado")
	# --- m-5: no se puede atacar al propio señor ni al propio vasallo ---
	_reset()
	state.diplomacy["vassalages"].append({"vassal": "france", "lord": "castile", "since_year": 1337, "tribute_per_year": 150})
	var atk_liege: Dictionary = mil.attack_region("france", "region_burgos", ["army_1"])
	_check(not bool(atk_liege.get("ok", false)) and str(atk_liege.get("reason", "")) == "invalid_target", "AG-4 m-5: atacar al propio señor → invalid_target")
	state.diplomacy["vassalages"] = []
	state.diplomacy["vassalages"].append({"vassal": "scotland", "lord": "france", "since_year": 1337, "tribute_per_year": 150})
	var atk_vassal: Dictionary = mil.attack_region("france", "region_edimburgo", ["army_1"])
	_check(not bool(atk_vassal.get("ok", false)) and str(atk_vassal.get("reason", "")) == "invalid_target", "AG-4 m-5: atacar al propio vasallo → invalid_target")
	# --- m-5: la paz se propaga a los vasallos de ambas casas ---
	_reset()
	state.diplomacy["vassalages"].append({"vassal": "scotland", "lord": "france", "since_year": 1337, "tribute_per_year": 150})
	state.military["wars"] = [
		{"a": "france", "b": "england", "since_turn": 0, "since_year": 1337, "since_quarter": 1},
		{"a": "scotland", "b": "england", "since_turn": 0, "since_year": 1337, "since_quarter": 1},
	]
	var sp: Dictionary = dip._sign_peace("france", "england", 6, 61)
	_check(not sp.is_empty(), "AG-4 m-5: _sign_peace Francia–Inglaterra con Escocia vasalla: ok")
	_check(dip.are_peace_forced("france", "england") and dip.are_peace_forced("scotland", "england"), "AG-4 m-5: la paz forzosa cubre también al vasallo (Escocia–Inglaterra)")
	_check((state.military.get("wars", []) as Array).is_empty(), "AG-4 m-5: cesan las guerras de ambos bandos y de sus vasallos")
	# --- m-2: la heredera casada no puede volver a casarse como "ruler" ---
	_reset()
	var wed: Dictionary = fam.marry("france", "scotland", "france_child_1")
	_check(bool(wed.get("ok", false)), "AG-4 m-2: Juana casa con Escocia siendo hija: ok")
	_freeze_dynasty()
	state.dynasty["factions"]["france"]["ruler"]["age"] = 85
	_go_to_q4()
	engine.end_turn()
	_thaw_dynasty()
	var m2_ruler: Dictionary = fam.get_ruler("france")
	var m2_spouse: Dictionary = fam.get_spouse("france")
	_check(str(m2_ruler.get("name", "")) == "Juana" and bool(m2_ruler.get("married", false)) and m2_spouse.is_empty(), "AG-4 m-2: Juana hereda casada (married=true y spouse vacío)")
	var m2_eval: Dictionary = dip.evaluate_marriage("france", "scotland", "ruler")
	_check(not bool(m2_eval.get("ok", false)) and str(m2_eval.get("reason", "")) == "no_suitor", "AG-4 m-2: evaluate_marriage(..., \"ruler\") de gobernante casada → no_suitor")
	var m2_marry: Dictionary = fam.marry("france", "scotland", "ruler")
	_check(not bool(m2_marry.get("ok", false)) and str(m2_marry.get("reason", "")) == "no_suitor", "AG-4 m-2: marry(..., \"ruler\") de gobernante casada → no_suitor")
	state.dynasty["factions"]["france"]["ruler"]["married"] = false
	var m2_widow: Dictionary = dip.evaluate_marriage("france", "scotland", "ruler")
	_check(bool(m2_widow.get("ok", false)), "AG-4 m-2: gobernante viuda de verdad (married=false, sin cónyuge) sí puede casarse")

	# --- O-1: la IA (señor) nombra gobernador en región de su vasallo ---
	_reset()
	var hre_regions: Array = state.get_owned_region_ids("hre")
	for hrid in hre_regions:
		state.get_region(str(hrid))["faction"] = "bohemia"
	state.diplomacy["vassalages"].append({"vassal": "bohemia", "lord": "hre", "since_year": 1337, "tribute_per_year": 150})
	dip._ai_governments({})
	var hre_govs: Array = dip.get_governed_regions("hre")
	var hre_vassal_govs: int = 0
	var hre_vassal_bonus: float = 0.0
	for gr in hre_govs:
		if str(state.get_region(str(gr)).get("faction", "")) == "bohemia":
			hre_vassal_govs += 1
			hre_vassal_bonus = maxf(hre_vassal_bonus, dip.get_governor_bonus(str(gr)))
	_check(hre_vassal_govs >= 1, "AG-4 O-1: la IA (HRE) nombra gobernador(es) en regiones de su vasallo Bohemia (%d)" % hre_vassal_govs)
	_check(hre_vassal_bonus > 0.0, "AG-4 O-1: el gobernador del señor en región del vasallo da bonus (+0,10)")
