extends SceneTree
## Harness R3 — Militar y batallas (N1 campo, N2 asedio, N3 táctica).
## Uso: Godot --headless --path . --script res://tests/run_r3_tests.gd
## No modifica el harness R1 (tests/run_tests.gd) ni el R2 (tests/run_r2_tests.gd);
## instancia las clases reales de los autoloads (incluidos Economy y Military).
## Aserciones numeradas R3-001…R3-NNN.

const STATE_SCRIPT := preload("res://autoload/game_state.gd")
const SAVE_SCRIPT := preload("res://autoload/save_manager.gd")
const ENGINE_SCRIPT := preload("res://autoload/turn_engine.gd")
const ECONOMY_SCRIPT := preload("res://autoload/economy_system.gd")
const MILITARY_SCRIPT := preload("res://autoload/military_system.gd")
const UI_SCRIPT := preload("res://autoload/ui_manager.gd")
const VALIDATOR_SCRIPT := preload("res://tests/r2/schema_validator.gd")

const DATA_DIR := "res://content/tsb/data/"
const SCHEMA_DIR := "res://content/tsb/schema/"
const TEXT_PATH := "res://content/tsb/text/es.json"
const UNITS_PATH := "res://content/tsb/data/units.json"
const MILITARY_PATH := "res://content/tsb/data/military.json"
const ART_DIR := "res://content/tsb/art/"
const ERROR_CODES := ["no_game", "campaign_only", "invalid_faction", "invalid_region", "invalid_army", "invalid_unit", "invalid_quantity", "foreign_region", "not_adjacent", "at_peace_required", "already_at_war", "not_at_war", "insufficient_gold", "insufficient_pg", "order_used", "no_army", "no_units", "army_already_moved", "army_limit", "garrison_full", "battle_active", "invalid_target", "invalid_command", "not_in_range", "unit_cannot_act", "blocked", "no_battle", "same_faction", "own_region", "not_enough_units", "invalid_argument"]

var state: GameState
var save: SaveManager
var engine: TurnEngine
var eco: EconomySystem
var mil: MilitarySystem
var ui: UIManager
var validator: RefCounted

var _num: int = 0
var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _begin(title: String) -> void:
	print("\n=== R3 TEST: %s ===" % title)


func _emit(ok: bool, name: String, detail: String = "") -> void:
	_num += 1
	if ok:
		_passed += 1
		print("  PASS [R3-%03d] %s" % [_num, name])
	else:
		_failed += 1
		var line: String = "[R3-%03d] %s%s" % [_num, name, (" — " + detail) if detail != "" else ""]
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


func _reset_campaign(seed_value: int = 1337) -> void:
	engine.start_new_game("france", seed_value, "principiante")


func _setup_attack_fixture(seed_value: int = 1337) -> String:
	# Francia: 2 milicias en Normandía -> ejército_1; Inglaterra: guarnición de 1 milicia en Sur de Inglaterra.
	_reset_campaign(seed_value)
	mil.recruit("france", "region_normandia", "militia_spearman", 2)
	mil.form_army("france", "region_normandia")
	mil.spawn_garrison("england", "region_inglaterra_sur", ["militia_spearman"])
	return "army_1"


func _run() -> void:
	await process_frame
	validator = VALIDATOR_SCRIPT.new()
	var state_node: Node = STATE_SCRIPT.new()
	state_node.name = "State"
	root.add_child(state_node)
	var save_node: Node = SAVE_SCRIPT.new()
	save_node.name = "Save"
	root.add_child(save_node)
	var engine_node: Node = ENGINE_SCRIPT.new()
	engine_node.name = "Engine"
	root.add_child(engine_node)
	var eco_node: Node = ECONOMY_SCRIPT.new()
	eco_node.name = "Economy"
	root.add_child(eco_node)
	var mil_node: Node = MILITARY_SCRIPT.new()
	mil_node.name = "Military"
	root.add_child(mil_node)
	var ui_node: Node = UI_SCRIPT.new()
	ui_node.name = "UI"
	root.add_child(ui_node)
	await process_frame
	state = root.get_node("State") as GameState
	save = root.get_node("Save") as SaveManager
	engine = root.get_node("Engine") as TurnEngine
	eco = root.get_node("Economy") as EconomySystem
	mil = root.get_node("Military") as MilitarySystem
	ui = root.get_node("UI") as UIManager
	if state == null or save == null or engine == null or eco == null or mil == null or ui == null:
		print("R3_HARNESS_FATAL: autoloads ausentes")
		quit(1)
		return
	save.clear_all_saves()

	_test_data()
	_test_power_formula()
	_test_recruit()
	_test_army_ops()
	_test_attack_flow_and_bulletin()
	_test_n1_battle()
	_test_n2_siege()
	_test_n3_tactical()
	_test_ai_military()
	_test_save_v3()
	_test_texts()
	_test_art()
	_test_governance()
	_test_audit_regressions()

	print("\n=== R3 HARNESS SUMMARY ===")
	print("PASS=%d FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		print("R3_FAILURES:")
		for f in _failures:
			print("  " + f)
		print("R3_HARNESS_FAILED")
		quit(1)
	else:
		print("R3_HARNESS_OK")
		quit(0)


# ---------------------------------------------------------------------------
# C1 — datos militares
# ---------------------------------------------------------------------------

func _test_data() -> void:
	_begin("C1 · units.json (17 unidades), military.json, posturas y schemas")
	var ue: Array = _validate_file("units.json", "units.schema.json")
	_check(ue.is_empty(), "units.json válido contra units.schema.json%s" % ("" if ue.is_empty() else " — " + str(ue[0])))
	var me: Array = _validate_file("military.json", "military.schema.json")
	_check(me.is_empty(), "military.json válido contra military.schema.json%s" % ("" if me.is_empty() else " — " + str(me[0])))
	var fe: Array = _validate_file("factions.json", "factions.schema.json")
	_check(fe.is_empty(), "factions.json válido contra factions.schema.json%s" % ("" if fe.is_empty() else " — " + str(fe[0])))
	var units: Dictionary = _read_json(UNITS_PATH)
	var list_value: Array = units.get("units", [])
	_check_eq(list_value.size(), 17, "units.json contiene 17 unidades")
	var expected_factors: Dictionary = {
		"militia_spearman": 3, "scottish_schiltron": 4, "almogavar": 4, "swiss_pikeman": 5,
		"dismounted_men_at_arms": 8, "mounted_sergeants": 5, "light_horseman": 6, "men_at_arms": 10,
		"mamluk": 9, "teutonic_knights": 15, "crossbowmen": 6, "longbowman": 6, "arquebusier": 11,
		"janissary": 12, "steppe_cavalry": 8, "bombarda": 13, "hussite_war_wagon": 14,
	}
	var months: int = int(units.get("maintenance_months", 0))
	_check_eq(months, 1, "maintenance_months = 1 (M = 1 mes)")
	var factor_ok: bool = true
	var cost_ok: bool = true
	var health_ok: bool = true
	var fav_ok: bool = true
	var frames_ok: bool = true
	var total_frames: int = 0
	var factors_seen: Dictionary = {}
	for uv in list_value:
		var u: Dictionary = uv
		var uid: String = str(u.get("id", ""))
		if not expected_factors.has(uid):
			factor_ok = false
			continue
		var factor: int = int(u.get("factor", 0))
		factors_seen[factor] = true
		if factor != int(expected_factors[uid]):
			factor_ok = false
		if int(u.get("cost_gold", 0)) != factor * months * 15:
			cost_ok = false
		var health: Dictionary = u.get("health", {})
		if int(health.get("cur", -1)) != int(health.get("max", -2)) or int(health.get("max", 0)) <= 0:
			health_ok = false
		var fav: Array = u.get("favorable_terrain", []) if typeof(u.get("favorable_terrain")) == TYPE_ARRAY else []
		if fav.is_empty():
			fav_ok = false
		var frames: Array = u.get("sprite_sheet", {}).get("frames", [])
		total_frames += frames.size()
		if frames.size() < 13:
			frames_ok = false
		for fr in frames:
			if not str(fr).begins_with("res://content/tsb/art/units/"):
				frames_ok = false
	_check(factor_ok, "factores de coste exactos según la tabla del GDD TSB-2 §6 (3–15); 17.ª unidad de melé = 10")
	_check(cost_ok, "coste exacto factor × M × 15 en las 17 unidades (M = 1)")
	_check(factors_seen.has(3) and factors_seen.has(15), "rango de factores 3..15 presente")
	_check(health_ok, "cada unidad declara salud cur/max con cur == max > 0")
	_check(fav_ok, "cada unidad declara terrenos favorables")
	_check(frames_ok and total_frames == 235, "235 cuadros de sprite asignados (51 marcha + 184 animación de combate)")
	_check_eq(mil.get_unit_ids().size(), 17, "Military expone las 17 unidades")
	var unit: Dictionary = mil.get_unit("militia_spearman")
	_check_eq(int(unit.get("cost_gold", 0)), 45, "Milicia de lanza: coste 3 × 1 × 15 = 45 oro")
	_check_eq(int(unit.get("attack", 0)), 4, "Milicia de lanza: ataque 4 (fuerza TSB)")
	var military: Dictionary = _read_json(MILITARY_PATH)
	for block in ["recruitment", "army", "move", "attack", "war", "occupation", "maintenance", "power", "morale", "battle", "ai", "commanders"]:
		_check(military.has(block), "military.json contiene el bloque '%s'" % block)
	_check_eq(int(military.get("maintenance", {}).get("gold_per_army_per_quarter", -1)), 10, "mantenimiento: 10 oro/ejército/trimestre")
	_check_eq(int(military.get("maintenance", {}).get("gold_per_unit_per_quarter", -1)), 2, "mantenimiento: 2 oro/unidad/trimestre")
	_check_eq(int(military.get("move", {}).get("gold_per_region", -1)), 30, "movimiento: 30 oro/región")
	_check_eq(int(military.get("move", {}).get("pg_cost", -1)), 1, "movimiento: 1 PG")
	_check_eq(int(military.get("attack", {}).get("pg_cost", -1)), 2, "ataque: 2 PG")
	_check_eq(int(military.get("recruitment", {}).get("pg_cost", -1)), 1, "reclutamiento: 1 PG")
	_check(military.get("battle", {}).has("n1") and military.get("battle", {}).has("n2") and military.get("battle", {}).has("n3"), "military.json define N1, N2 y N3")
	var n3: Dictionary = military.get("battle", {}).get("n3", {})
	_check_eq(int(n3.get("cols", 0)) * int(n3.get("rows", 0)), 12, "N3: malla 4×3 = 12 tiles")
	_check_eq((military.get("tactical_tiles", []) as Array).size(), 12, "12 tipos de tile táctico definidos")
	_check_eq((military.get("commanders", {}) as Dictionary).size(), 14, "comandantes de las 14 facciones definidos")
	var factions: Array = _read_json(DATA_DIR + "factions.json").get("factions", [])
	var postures_ok: bool = true
	for fv in factions:
		var p: String = str((fv as Dictionary).get("military_posture", ""))
		if not ["defensiva", "equilibrada", "agresiva"].has(p):
			postures_ok = false
	_check(postures_ok and factions.size() == 14, "las 14 facciones declaran postura militar inicial válida")
	_reset_campaign(1337)
	_check(state.is_campaign, "la campaña arranca en modo campaña")
	_check_eq(str(state.get_faction("france").get("military_posture", "")), "equilibrada", "Francia = postura equilibrada")
	_check_eq(mil.get_commander_command("france"), 74, "Mando de Felipe VI = 74")
	_check_eq(mil.get_commander_name("france"), "Felipe VI de Valois", "comandante de Francia = Felipe VI de Valois")
	_check_eq(mil.get_commander_portrait_path("france"), "res://content/tsb/art/portraits/philippe_vi_de_valois.png", "retrato de Francia apunta al arte transferido de TSB")


# ---------------------------------------------------------------------------
# C2 — fórmula de poder
# ---------------------------------------------------------------------------

func _test_power_formula() -> void:
	_begin("C2 · fórmula de poder del GDD con cifras")
	_reset_campaign(1337)
	var army: Dictionary = {
		"faction": "france",
		"units": [{"unit_id": "militia_spearman", "hp": 100, "hp_max": 100, "morale": 70}],
	}
	# unit_power = 4 * 1.0 * (0.5 + 70*0.005) = 3.4 ; comandante Francia 74 -> 1 + 24*0.004 = 1.096
	var p_city: float = mil.get_army_power(army, "region_ile_de_france", false, "N1")
	_check_close(p_city, 3.73, 0.005, "poder atacante: milicia 100/100 moral 70 en ciudad (no favorable) = 3,4 × 1,096 = 3,73")
	var p_plains: float = mil.get_army_power(army, "region_normandia", false, "N1")
	_check_close(p_plains, 4.10, 0.005, "terreno favorable: milicia en llanura = 3,4 × 1,10 × 1,096 = 4,10")
	var p_def_city: float = mil.get_army_power(army, "region_ile_de_france", true, "N1")
	_check_close(p_def_city, 4.47, 0.005, "defensor en ciudad: 3,73 × 1,20 = 4,47")
	var p_def_siege: float = mil.get_army_power(army, "region_ile_de_france", true, "N2")
	_check_close(p_def_siege, 7.24, 0.01, "asedio: defensor en ciudad × murallas 1,35 × ciudad 1,20 = 7,24")
	var damaged: Dictionary = {
		"faction": "france",
		"units": [{"unit_id": "militia_spearman", "hp": 50, "hp_max": 100, "morale": 70}],
	}
	_check_close(mil.get_army_power(damaged, "region_ile_de_france", false, "N1"), 1.86, 0.005, "salud al 50 %: el poder se reduce a la mitad (1,86)")
	var english: Dictionary = {
		"faction": "england",
		"units": [{"unit_id": "militia_spearman", "hp": 100, "hp_max": 100, "morale": 70}],
	}
	# Mando inglés 88 -> 1 + 38*0.004 = 1.152 -> clamp 1.15
	_check_close(mil.get_army_power(english, "region_ile_de_france", false, "N1"), 3.91, 0.005, "Mando: Inglaterra 88 -> factor 1,15 (tope) => 3,4 × 1,15 = 3,91")
	var low_morale: Dictionary = {
		"faction": "france",
		"units": [{"unit_id": "militia_spearman", "hp": 100, "hp_max": 100, "morale": 10}],
	}
	_check_close(mil.get_army_power(low_morale, "region_ile_de_france", false, "N1"), 2.41, 0.01, "moral 10: (0,5 + 0,05) × 4 × 1,096 = 2,41")
	var heavy: Dictionary = {
		"faction": "france",
		"units": [{"unit_id": "teutonic_knights", "hp": 85, "hp_max": 85, "morale": 70}],
	}
	# 13 * 0.85 * 1.096 = 12.11 (en ciudad no favorable) ; 13*0.85*1.10*1.096 = 13.32 en llanura (favorable)
	var p_knights: float = mil.get_army_power(heavy, "region_ile_de_france", false, "N1")
	_check_close(p_knights, 12.11, 0.01, "caballeros teutónicos (ataque 13): 13 × 0,85 × 1,096 = 12,11")
	# Fuerza del ejército: 2 milicias = 7,45 en ciudad
	var two: Dictionary = {"faction": "france", "units": [{"unit_id": "militia_spearman", "hp": 100, "hp_max": 100, "morale": 70}, {"unit_id": "militia_spearman", "hp": 100, "hp_max": 100, "morale": 70}]}
	_check_close(mil.get_army_power(two, "region_ile_de_france", false, "N1"), 7.45, 0.01, "2 milicias en ciudad = 2 × 3,73 = 7,45")


# ---------------------------------------------------------------------------
# C4 — reclutamiento con gating/PG
# ---------------------------------------------------------------------------

func _test_recruit() -> void:
	_begin("C4/C1 · Reclutar: coste factor×M×15, PG, gating y rechazos sin gasto")
	_reset_campaign(1337)
	var pg0: int = engine.get_pg_remaining()
	var gold0: int = state.treasury
	var r: Dictionary = mil.recruit("france", "region_normandia", "militia_spearman", 2)
	_check(bool(r.get("ok", false)), "reclutar 2 milicias en Normandía")
	_check_eq(int(r.get("gold", 0)), 90, "coste 2 × 45 = 90 oro")
	_check_eq(engine.get_pg_remaining(), pg0 - 1, "la orden consume 1 PG")
	_check_eq(state.treasury, gold0 - 90, "el tesoro baja 90 oro")
	_check_eq(mil.get_garrison_count("france", "region_normandia"), 2, "guarnición de Normandía = 2 unidades")
	# R7 §6: hasta 4 batallones por provincia y trimestre de juego; el 5.º se
	# rechaza con recruit_limit y sin gasto. (Antes: 1 orden por región/trimestre.)
	var r2: Dictionary = mil.recruit("france", "region_normandia", "crossbowmen", 1)
	_check(bool(r2.get("ok", false)), "R7: 2.º lote en la misma región/trimestre (crossbowmen ×1) se permite")
	_check_eq(engine.get_pg_remaining(), pg0 - 2, "R7: el 2.º lote consume 1 PG (total 2)")
	_check_eq(state.treasury, gold0 - 180, "R7: el 2.º lote cuesta 90 oro (total 180)")
	var r2b: Dictionary = mil.recruit("france", "region_normandia", "militia_spearman", 1)
	_check(bool(r2b.get("ok", false)), "R7: 4.º batallón en la misma provincia/trimestre se permite")
	_check_eq(mil.get_recruit_used("france", "region_normandia"), 4, "R7: contador de la provincia = 4/4")
	_check_eq(mil.get_garrison_count("france", "region_normandia"), 4, "R7: guarnición de Normandía = 4 batallones")
	var r2c: Dictionary = mil.recruit("france", "region_normandia", "militia_spearman", 1)
	_check_eq(str(r2c.get("reason", "")), "recruit_limit", "R7: el 5.º batallón en la misma provincia/trimestre se rechaza (recruit_limit)")
	_check_eq(engine.get_pg_remaining(), pg0 - 3, "R7: el rechazo recruit_limit no gasta PG")
	_check_eq(state.treasury, gold0 - 225, "R7: el rechazo recruit_limit no gasta oro")
	var r3: Dictionary = mil.recruit("france", "region_londres", "militia_spearman", 1)
	_check_eq(str(r3.get("reason", "")), "foreign_region", "reclutar en región ajena se rechaza (foreign_region)")
	_check_eq(engine.get_pg_remaining(), pg0 - 3, "rechazo foreign_region sin gasto de PG")
	var r4: Dictionary = mil.recruit("france", "region_borgona", "no_existe", 1)
	_check_eq(str(r4.get("reason", "")), "invalid_unit", "unidad inexistente se rechaza (invalid_unit)")
	var r5: Dictionary = mil.recruit("france", "region_borgona", "militia_spearman", 0)
	_check_eq(str(r5.get("reason", "")), "invalid_quantity", "cantidad 0 se rechaza (invalid_quantity)")
	var r6: Dictionary = mil.recruit("france", "region_borgona", "militia_spearman", 5)
	_check_eq(str(r6.get("reason", "")), "invalid_quantity", "cantidad > 4 se rechaza (invalid_quantity)")
	# Oro insuficiente
	var saved_treasury: int = state.treasury
	state.treasury = 10
	var r7: Dictionary = mil.recruit("france", "region_borgona", "crossbowmen", 1)
	_check_eq(str(r7.get("reason", "")), "insufficient_gold", "oro insuficiente se rechaza (insufficient_gold)")
	_check_eq(engine.get_pg_remaining(), pg0 - 3, "rechazo insufficient_gold sin gasto de PG")
	state.treasury = saved_treasury
	# PG insuficientes
	var saved_spent: int = state.pg_spent
	state.pg_spent = engine.get_pg_max()
	var r8: Dictionary = mil.recruit("france", "region_borgona", "militia_spearman", 1)
	_check_eq(str(r8.get("reason", "")), "insufficient_pg", "PG insuficientes se rechaza (insufficient_pg)")
	_check_eq(state.treasury, saved_treasury, "rechazo insufficient_pg sin gasto de oro")
	state.pg_spent = saved_spent
	# Guarnición llena
	_reset_campaign(1337)
	mil.spawn_garrison("france", "region_flandes", ["militia_spearman", "militia_spearman", "militia_spearman", "militia_spearman", "militia_spearman", "militia_spearman"])
	var r9: Dictionary = mil.recruit("france", "region_flandes", "militia_spearman", 1)
	_check_eq(str(r9.get("reason", "")), "garrison_full", "guarnición llena se rechaza (garrison_full)")
	_check_eq(engine.get_pg_remaining(), 38, "rechazo garrison_full no gasta PG")
	# Fuera de campaña (muestra R1)
	engine.start_new_game("francia", 1337, "principiante")
	var rc: Dictionary = mil.recruit("francia", "region_normandia", "militia_spearman", 1)
	_check_eq(str(rc.get("reason", "")), "campaign_only", "muestra R1: reclutar se rechaza con campaign_only")
	_check_eq(engine.get_pg_remaining(), 38, "muestra R1: sin gasto de PG")
	_check_eq(state.treasury, 8000, "muestra R1: sin gasto de oro")
	_reset_campaign(1337)


# ---------------------------------------------------------------------------
# C3/C4 — formar, mover y disolver
# ---------------------------------------------------------------------------

func _test_army_ops() -> void:
	_begin("C3/C4 · Formar/Disolver ejército y Mover con gating, coste y rechazos")
	_reset_campaign(1337)
	mil.recruit("france", "region_normandia", "militia_spearman", 2)
	var pg_before: int = engine.get_pg_remaining()
	var f: Dictionary = mil.form_army("france", "region_normandia")
	_check(bool(f.get("ok", false)), "formar ejército en Normandía")
	_check_eq(str(f.get("army_id", "")), "army_1", "id del ejército = army_1")
	_check_eq(int(f.get("units", 0)), 2, "el ejército reúne 2 unidades")
	_check_eq(engine.get_pg_remaining(), pg_before - 1, "formar consume 1 PG")
	_check_eq(mil.get_garrison_count("france", "region_normandia"), 0, "la guarnición queda vacía")
	var army: Dictionary = mil.get_army("army_1")
	_check_eq(str(army.get("region", "")), "region_normandia", "ejército en Normandía")
	_check_eq(mil.get_army_men(army).get("cur", 0), 200, "hombres actuales = 200")
	_check_eq(mil.get_army_men(army).get("max", 0), 200, "hombres máximos = 200")
	var f2: Dictionary = mil.form_army("france", "region_normandia")
	_check_eq(str(f2.get("reason", "")), "no_units", "formar sin guarnición se rechaza (no_units)")
	# Mover a región adyacente propia: Normandía -> Bretaña
	var gold_before: int = state.treasury
	var m: Dictionary = mil.move_army("france", "army_1", "region_bretana")
	_check(bool(m.get("ok", false)), "mover army_1 Normandía -> Bretaña")
	_check_eq(str(mil.get_army("army_1").get("region", "")), "region_bretana", "el ejército está en Bretaña")
	_check_eq(state.treasury, gold_before - 30, "mover cuesta 30 oro")
	var m2: Dictionary = mil.move_army("france", "army_1", "region_aquitania")
	_check_eq(str(m2.get("reason", "")), "army_already_moved", "segundo movimiento del trimestre se rechaza (army_already_moved)")
	_check_eq(state.treasury, gold_before - 30, "el rechazo no gasta oro")
	# No adyacente (Bretaña -> Borgoña)
	_reset_campaign(1337)
	mil.recruit("france", "region_normandia", "militia_spearman", 1)
	mil.form_army("france", "region_normandia")
	var m3: Dictionary = mil.move_army("france", "army_1", "region_borgona")
	_check_eq(str(m3.get("reason", "")), "not_adjacent", "mover a región no adyacente se rechaza (not_adjacent)")
	# Región ajena en paz
	var m4: Dictionary = mil.move_army("france", "army_1", "region_inglaterra_sur")
	_check_eq(str(m4.get("reason", "")), "at_peace_required", "entrar en región ajena en paz se rechaza (at_peace_required)")
	_check_eq(mil.get_army("army_1").get("region", ""), "region_normandia", "el ejército no se movió")
	# Mover a región propia y disolver
	mil.recruit("france", "region_bretana", "crossbowmen", 2)
	mil.form_army("france", "region_bretana")
	# R7 §5: Francia arranca con 1 ejército inicial (army_home_france); los
	# formados con órdenes siguen siendo army_1/army_2.
	_check_eq(mil.get_armies("france").size(), 3, "R7: Francia tiene 3 ejércitos (inicial + army_1 + army_2)")
	var d: Dictionary = mil.disband_army("france", "army_2")
	_check(bool(d.get("ok", false)), "disolver army_2 (Bretaña)")
	_check_eq(mil.get_garrison_count("france", "region_bretana"), 2, "disolver devuelve 2 unidades a la guarnición")
	_check_eq(mil.get_armies("france").size(), 2, "R7: quedan 2 ejércitos (inicial + army_1)")
	# Sin ejército
	var pg_before_no_army: int = engine.get_pg_remaining()
	var a: Dictionary = mil.attack_region("france", "region_inglaterra_sur", [])
	_check_eq(str(a.get("reason", "")), "no_army", "atacar sin ejércitos se rechaza (no_army)")
	_check_eq(engine.get_pg_remaining(), pg_before_no_army, "rechazo no_army no gasta PG")


# ---------------------------------------------------------------------------
# C3/C4 — atacar: declaración de guerra, ocupación, boletín y crónica
# ---------------------------------------------------------------------------

func _test_attack_flow_and_bulletin() -> void:
	_begin("C3/C4 · Atacar: guerra automática, ocupación, botín, prestigio, boletín y crónica")
	_reset_campaign(1337)
	mil.recruit("france", "region_normandia", "militia_spearman", 2)
	mil.form_army("france", "region_normandia")
	mil.spawn_garrison("england", "region_inglaterra_sur", ["militia_spearman"])
	_check(not mil.are_at_war("france", "england"), "Francia e Inglaterra no están en guerra al inicio")
	_check_eq(mil.battle_type_for("region_inglaterra_sur"), "N1", "Sur de Inglaterra (llanura, sin ejército defensor) -> N1 campo abierto")
	_check_eq(mil.battle_type_for("region_avignon"), "N2", "Aviñón (terreno ciudad) -> N2 asedio")
	var targets: Array = mil.get_attack_targets("france")
	var found: bool = false
	for tv in targets:
		if str((tv as Dictionary).get("region_id", "")) == "region_inglaterra_sur":
			found = true
			_check_eq(str((tv as Dictionary).get("owner", "")), "england", "objetivo Sur de Inglaterra: dueño Inglaterra")
			_check_eq(bool((tv as Dictionary).get("at_war", true)), false, "el objetivo indica que aún no hay guerra")
			_check_eq(str((tv as Dictionary).get("battle_type", "")), "N1", "el objetivo indica N1")
	_check(found, "get_attack_targets incluye Sur de Inglaterra desde Normandía con army_1")
	var est: Dictionary = mil.get_attack_estimate("france", "region_inglaterra_sur", ["army_1"])
	_check(bool(est.get("ok", false)), "estimación de ataque disponible")
	_check_eq(str(est.get("battle_type", "")), "N1", "la estimación indica N1")
	_check(float(est.get("attacker_power", 0.0)) > float(est.get("defender_power", 0.0)), "estimación: poder atacante 2 milicias > 1 milicia defensora")
	# Atacar sin guerra: la declara
	var spent_before: int = state.pg_spent
	var gold_before: int = state.treasury
	var res: Dictionary = mil.attack_region("france", "region_inglaterra_sur", ["army_1"])
	_check(bool(res.get("ok", false)), "atacar Sur de Inglaterra con army_1")
	_check(bool(res.get("war_declared", false)), "la guerra con Inglaterra se declara automáticamente")
	_check(mil.are_at_war("france", "england"), "Francia e Inglaterra quedan en guerra")
	_check_eq(state.pg_spent - spent_before, 2, "atacar consume 2 PG (pg_spent +2)")
	var report: Dictionary = res.get("result", {})
	_check_eq(str(report.get("type", "")), "N1", "el informe es N1")
	_check(bool(report.get("attacker_won", false)), "Francia gana la batalla N1")
	_check(bool(report.get("region_captured", false)), "la región queda ocupada")
	_check_eq(str(state.get_region("region_inglaterra_sur").get("faction", "")), "france", "Sur de Inglaterra pasa a Francia (ocupación)")
	_check(mil.get_occupations().has("region_inglaterra_sur"), "occupations registra region_inglaterra_sur")
	_check_eq(str(mil.get_occupations().get("region_inglaterra_sur", {}).get("by", "")), "france", "occupations: ocupada por Francia")
	var base_wealth: int = int(state.get_region("region_inglaterra_sur").get("base_wealth", 0))
	var expected_loot: int = int(round(float(base_wealth) * 0.5))
	_check_eq(int(report.get("loot_gold", 0)), expected_loot, "botín = round(base_wealth × 0,5) = %d oro" % expected_loot)
	_check_eq(state.prestige, 95, "prestigio de Francia: 80 + 15 = 95")
	_check_eq(int(state.get_faction("england").get("prestige", 0)), 85 - 10, "prestigio de Inglaterra: 85 − 10 = 75")
	_check_eq(str(mil.get_army("army_1").get("region", "")), "region_inglaterra_sur", "el ejército vencedor entra en la región ocupada")
	_check_eq(int(report.get("attacker_losses", 0)) > 0, true, "el informe registra bajas atacantes reales")
	_check_eq(int(report.get("defender_losses", 0)) > 0, true, "el informe registra bajas defensoras reales")
	_check_eq(state.get_owned_region_count("france"), 7, "Francia controla ahora 7 regiones")
	# Segundo ataque en el mismo trimestre: order_used o army_already_moved, sin gasto
	var gold_after: int = state.treasury
	var res2: Dictionary = mil.attack_region("france", "region_inglaterra_norte", ["army_1"])
	_check(not bool(res2.get("ok", true)), "segundo ataque en el trimestre se rechaza")
	_check(["order_used", "army_already_moved"].has(str(res2.get("reason", ""))), "motivo del rechazo: %s" % str(res2.get("reason", "")))
	_check_eq(state.treasury, gold_after, "el rechazo no gasta oro")
	# Ataque a región propia
	var res_own: Dictionary = mil.attack_region("france", "region_normandia", ["army_1"])
	_check_eq(str(res_own.get("reason", "")), "own_region", "atacar una región propia se rechaza (own_region)")
	# Sin PG: no declara guerra ni gasta
	_reset_campaign(1337)
	mil.recruit("france", "region_normandia", "militia_spearman", 1)
	mil.form_army("france", "region_normandia")
	var saved_spent: int = state.pg_spent
	state.pg_spent = engine.get_pg_max()
	var res_pg: Dictionary = mil.attack_region("france", "region_inglaterra_sur", ["army_1"])
	_check_eq(str(res_pg.get("reason", "")), "insufficient_pg", "sin PG: atacar se rechaza (insufficient_pg)")
	_check(not mil.are_at_war("france", "england"), "sin PG no se declara la guerra")
	_check_eq(str(mil.get_army("army_1").get("region", "")), "region_normandia", "sin PG el ejército no se mueve")
	state.pg_spent = saved_spent
	# No adyacente: ejército en París no alcanza Sur de Inglaterra
	_reset_campaign(1337)
	mil.recruit("france", "region_ile_de_france", "militia_spearman", 1)
	mil.form_army("france", "region_ile_de_france")
	var pg_before_adj: int = engine.get_pg_remaining()
	var res_adj: Dictionary = mil.attack_region("france", "region_inglaterra_sur", ["army_1"])
	_check_eq(str(res_adj.get("reason", "")), "not_adjacent", "atacar desde región no adyacente se rechaza (not_adjacent)")
	_check_eq(engine.get_pg_remaining(), pg_before_adj, "rechazo not_adjacent no gasta PG")
	_check(not mil.are_at_war("france", "england"), "rechazo not_adjacent no declara guerra")
	# --- Boletín y crónica del ataque ganador ---
	_reset_campaign(1337)
	mil.recruit("france", "region_normandia", "militia_spearman", 2)
	mil.form_army("france", "region_normandia")
	mil.spawn_garrison("england", "region_inglaterra_sur", ["militia_spearman"])
	mil.attack_region("france", "region_inglaterra_sur", ["army_1"])
	var result: Dictionary = engine.end_turn()
	var categories: Array = result.get("categories", [])
	var titles: Array = []
	var actions_text: String = ""
	var events_text: String = ""
	for cv in categories:
		var c: Dictionary = cv
		titles.append(str(c.get("title", "")))
		if str(c.get("id", "")) == "actions":
			actions_text = "\n".join(c.get("lines", []))
		if str(c.get("id", "")) == "events":
			events_text = "\n".join(c.get("lines", []))
	_check_eq(titles, ["Ingresos y gastos", "Apoyo", "Acciones", "Corte", "Eventos"], "el boletín conserva las 5 categorías R2")
	_check(actions_text.contains("Batalla de Sur de Inglaterra"), "«Acciones» incluye la batalla: %s" % actions_text.substr(0, 120))
	_check(actions_text.contains("N1 · Campo abierto"), "«Acciones» indica el tipo N1")
	_check(actions_text.contains("Victoria de"), "«Acciones» indica la victoria")
	_check(events_text.contains("Guerra declarada entre"), "«Eventos» incluye la declaración de guerra")
	_check(events_text.contains("Ocupación: Sur de Inglaterra pasa a"), "«Eventos» incluye la ocupación")
	var annual_ok: bool = false
	for note in state.annual_notes:
		if str(note).contains("Militar: batallas 1") and str(note).contains("guerras 1"):
			annual_ok = true
	_check(annual_ok, "la nota anual (crónica) recoge el resumen militar del trimestre")
	var mil_result: Dictionary = result.get("economy_result", {}).get("military", {})
	_check(not mil_result.is_empty(), "el boletín incluye economy_result.military")
	var econ_reports: Array = mil_result.get("reports", [])
	_check(econ_reports.size() == 1, "el resultado militar del trimestre contiene 1 informe del jugador")
	# Guerra → se puede entrar en región enemiga
	_reset_campaign(1337)
	mil.recruit("france", "region_normandia", "militia_spearman", 1)
	mil.form_army("france", "region_normandia")
	mil._declare_war("france", "england")
	var mt: Array = mil.get_move_targets("army_1")
	var enemy_allowed: bool = false
	for tv in mt:
		if str((tv as Dictionary).get("region_id", "")) == "region_inglaterra_sur":
			enemy_allowed = bool((tv as Dictionary).get("allowed", false))
			_check_eq(str((tv as Dictionary).get("relation", "")), "enemy", "en guerra, Sur de Inglaterra figura como enemiga")
	_check(enemy_allowed, "en guerra se permite mover a la región enemiga adyacente")
	mil.move_army("france", "army_1", "region_inglaterra_sur")
	_check_eq(str(mil.get_army("army_1").get("region", "")), "region_inglaterra_sur", "el movimiento a región enemiga en guerra funciona")


# ---------------------------------------------------------------------------
# C2 — batalla N1 (campo abierto)
# ---------------------------------------------------------------------------

func _test_n1_battle() -> void:
	_begin("C2 · N1 campo abierto: fórmula de poder, rondas, bajas reales y salud cur/máx")
	var army_id: String = _setup_attack_fixture(1337)
	var res1: Dictionary = mil.attack_region("france", "region_inglaterra_sur", [army_id])
	var rep: Dictionary = res1.get("result", {})
	_check_eq(str(rep.get("type", "")), "N1", "el ataque se resuelve como N1")
	_check(bool(rep.get("attacker_won", false)), "2 milicias contra 1 milicia: gana el atacante")
	var rounds: Array = rep.get("rounds", [])
	_check(rounds.size() >= 2 and rounds.size() <= 5, "N1 resuelve en 2..5 rondas (rondas=%d)" % rounds.size())
	var r0: Dictionary = rounds[0]
	_check_close(float(r0.get("attacker_power", 0.0)), 8.20, 0.02, "ronda 1: poder atacante 2 milicias en llanura = 2 × 4,10 = 8,20")
	_check_close(float(r0.get("defender_power", 0.0)), 4.30, 0.02, "ronda 1: poder defensor 1 milicia inglesa en llanura = 3,74 × 1,15 = 4,30")
	_check(int(r0.get("defender_losses", 0)) > 0, "ronda 1: el defensor sufre bajas")
	_check(int(rep.get("attacker_start_hp", 0)) == 200, "salud inicial atacante = 200 (2 × 100)")
	_check(int(rep.get("defender_start_hp", 0)) == 100, "salud inicial defensora = 100")
	_check(int(rep.get("attacker_remaining_hp", 200)) < 200, "el atacante pierde hombres (salud actual < máxima)")
	_check(int(rep.get("attacker_losses", 0)) > 0, "bajas atacantes > 0")
	_check_eq(int(rep.get("defender_losses", 0)), 100, "el defensor pierde los 100 hombres (unidad eliminada al llegar a 0)")
	var lost: Array = rep.get("defender_units_lost", [])
	_check(lost.size() == 1 and str(lost[0]).contains("Milicia de lanza"), "baja capturada: 1 × Milicia de lanza")
	_check(mil.get_garrison_count("england", "region_inglaterra_sur") == 0, "la guarnición defensora queda a 0")
	var survivors: Array = mil.get_army(army_id).get("units", [])
	_check(survivors.size() == 2, "ambas unidades atacantes sobreviven")
	var damaged_ok: bool = false
	for uv in survivors:
		if int((uv as Dictionary).get("hp", 0)) < int((uv as Dictionary).get("hp_max", 0)):
			damaged_ok = true
	_check(damaged_ok, "las unidades supervivientes conservan salud cur < máx")
	_check(int(rep.get("round_count", 0)) == rounds.size(), "round_count coincide con las rondas")
	# Determinismo con la misma semilla: misma batalla
	var rep_a: Dictionary = _n1_fixture_run(4242)
	var rep_b: Dictionary = _n1_fixture_run(4242)
	_check_eq(rep_a.get("rounds", []), rep_b.get("rounds", []), "misma semilla -> mismas rondas y potencias de N1")
	_check_eq(rep_a.get("attacker_losses", 0), rep_b.get("attacker_losses", 0), "misma semilla -> mismas bajas atacantes")
	_check_eq(rep_a.get("defender_losses", 0), rep_b.get("defender_losses", 0), "misma semilla -> mismas bajas defensoras")
	_check_eq(rep_a.get("winner", ""), rep_b.get("winner", ""), "misma semilla -> mismo ganador")
	# El RNG persistido avanza con la batalla del jugador (2 tiradas por ronda)
	_reset_campaign(4242)
	var rng_before: int = state.rng_position
	mil.recruit("france", "region_normandia", "militia_spearman", 2)
	mil.form_army("france", "region_normandia")
	mil.spawn_garrison("england", "region_inglaterra_sur", ["militia_spearman"])
	var rng_pre_battle: int = state.rng_position
	var out: Dictionary = mil.attack_region("france", "region_inglaterra_sur", ["army_1"])
	var n_rounds: int = (out.get("result", {}).get("rounds", []) as Array).size()
	_check_eq(state.rng_position - rng_pre_battle, n_rounds * 2, "la batalla N1 consume 2 tiradas de RNG por ronda (persistido)")
	_check(state.rng_position > rng_before, "rng_position avanza con la batalla del jugador")


func _n1_fixture_run(seed_value: int) -> Dictionary:
	_reset_campaign(seed_value)
	mil.recruit("france", "region_normandia", "militia_spearman", 2)
	mil.form_army("france", "region_normandia")
	mil.spawn_garrison("england", "region_inglaterra_sur", ["militia_spearman"])
	var res: Dictionary = mil.attack_region("france", "region_inglaterra_sur", ["army_1"])
	return res.get("result", {})


# ---------------------------------------------------------------------------
# C2 — batalla N2 (asedio)
# ---------------------------------------------------------------------------

func _test_n2_siege() -> void:
	_begin("C2 · N2 asedio: murallas, ciudad, rondas, desgaste y defensa que resiste")
	# --- Asedio fallido: 1 milicia contra 1 milicia atrincherada en Aviñón (ciudad) ---
	_reset_campaign(1337)
	mil.recruit("france", "region_borgona", "militia_spearman", 1)
	mil.form_army("france", "region_borgona")
	mil.spawn_garrison("papacy", "region_avignon", ["militia_spearman"])
	var est: Dictionary = mil.get_attack_estimate("france", "region_avignon", ["army_1"])
	_check_eq(str(est.get("battle_type", "")), "N2", "Aviñón (ciudad) -> N2 en la estimación")
	_check_close(float(est.get("attacker_power", 0.0)), 3.73, 0.02, "asedio: atacante 1 milicia en terreno ciudad (no favorable) = 3,73")
	_check_close(float(est.get("defender_power", 0.0)), 7.19, 0.02, "asedio: defensor 1 milicia papalla en ciudad = 3,4 × 1,088 × 1,2 × 1,35 × 1,2 = 7,19")
	var res: Dictionary = mil.attack_region("france", "region_avignon", ["army_1"])
	var rep: Dictionary = res.get("result", {})
	_check_eq(str(rep.get("type", "")), "N2", "el ataque a Aviñón se resuelve como N2 asedio")
	_check_eq(str(rep.get("winner", "")), "papacy", "1 milicia no basta contra murallas: resiste el defensor (Papado)")
	_check(not bool(rep.get("attacker_won", true)), "el atacante pierde el asedio")
	_check(not bool(rep.get("region_captured", true)), "Aviñón no es ocupada")
	_check_eq(str(state.get_region("region_avignon").get("faction", "")), "papacy", "Aviñón sigue del Papado")
	_check(mil.get_army("army_1").is_empty(), "el ejército atacante queda destruido (0 supervivientes)")
	var rounds: Array = rep.get("rounds", [])
	_check(rounds.size() >= 2, "el asedio se resuelve en varias rondas (%d)" % rounds.size())
	var r0: Dictionary = rounds[0]
	_check(float(r0.get("defender_power", 0.0)) > float(r0.get("attacker_power", 0.0)), "ronda 1: poder defensor (murallas+ciudad) > poder atacante")
	_check(int(rep.get("attacker_losses", 0)) == 100, "el atacante pierde 100 hombres (unidad eliminada)")
	_check(int(rep.get("defender_losses", 0)) > 0, "el defensor sufre bajas en el asedio")
	_check(str((mil.get_garrison("papacy", "region_avignon")[0] as Dictionary).get("unit_id", "")) == "militia_spearman", "la guarnición defensora sobrevive")
	_check(int(mil.get_garrison("papacy", "region_avignon")[0].get("hp", 100)) < 100, "la guarnición superviviente conserva salud reducida")
	_check_eq(state.prestige, 70, "prestigio de Francia: 80 − 10 = 70")
	_check_eq(int(state.get_faction("papacy").get("prestige", 0)), 90 + 15, "prestigio del Papado: 90 + 15 = 105")
	# --- Asedio ganador: 3 milicias contra 1 milicia ---
	_reset_campaign(1337)
	mil.recruit("france", "region_borgona", "militia_spearman", 3)
	mil.form_army("france", "region_borgona")
	mil.spawn_garrison("papacy", "region_avignon", ["militia_spearman"])
	var res2: Dictionary = mil.attack_region("france", "region_avignon", ["army_1"])
	var rep2: Dictionary = res2.get("result", {})
	_check(bool(rep2.get("attacker_won", false)), "3 milicias contra 1 milicia: el atacante gana el asedio")
	_check(bool(rep2.get("region_captured", false)), "Aviñón es ocupada")
	_check_eq(str(state.get_region("region_avignon").get("faction", "")), "france", "Aviñón pasa a Francia")
	_check_eq(str(mil.get_occupations().get("region_avignon", {}).get("by", "")), "france", "occupations: Aviñón ocupada por Francia")
	var rounds2: Array = rep2.get("rounds", [])
	_check(rounds2.size() >= 2 and rounds2.size() <= 8, "asedio ganador resuelto en 2..8 rondas (%d)" % rounds2.size())
	var attacker_army: Dictionary = mil.get_army("army_1")
	_check(not attacker_army.is_empty(), "el ejército atacante sobrevive")
	var hp_ok: bool = false
	for uv in (attacker_army.get("units", []) as Array):
		if int((uv as Dictionary).get("hp", 0)) > 0 and int((uv as Dictionary).get("hp", 0)) < 100:
			hp_ok = true
	_check(hp_ok, "las unidades atacantes conservan salud cur < 100 tras el asedio")
	_check_eq(str(attacker_army.get("region", "")), "region_avignon", "el ejército vencedor entra en Aviñón")
	var base_wealth: int = int(state.get_region("region_avignon").get("base_wealth", 0))
	_check_eq(int(rep2.get("loot_gold", 0)), int(round(float(base_wealth) * 0.5)), "botín del asedio = round(base_wealth × 0,5)")
	# Rondas máximas: con defensa muy fuerte el asedio no se resuelve antes de 8 rondas si el defensor resiste
	_reset_campaign(1337)
	mil.recruit("france", "region_borgona", "militia_spearman", 1)
	mil.form_army("france", "region_borgona")
	mil.spawn_garrison("papacy", "region_avignon", ["teutonic_knights", "teutonic_knights"])
	var res3: Dictionary = mil.attack_region("france", "region_avignon", ["army_1"])
	var rep3: Dictionary = res3.get("result", {})
	_check_eq(str(rep3.get("type", "")), "N2", "asedio con caballería defensora sigue siendo N2")
	_check(not bool(rep3.get("attacker_won", true)), "defensa fuerte rechaza al atacante")
	_check(not bool(rep3.get("region_captured", true)), "la plaza resiste")
	_check((rep3.get("rounds", []) as Array).size() <= 8, "el asedio nunca supera las 8 rondas configuradas")


# ---------------------------------------------------------------------------
# C2/C5 — N3 táctica
# ---------------------------------------------------------------------------

func _setup_n3(seed_value: int = 2027) -> bool:
	_reset_campaign(seed_value)
	mil.recruit("france", "region_normandia", "militia_spearman", 2)
	mil.form_army("france", "region_normandia")
	mil.spawn_army("england", "region_inglaterra_sur", ["militia_spearman", "crossbowmen"])
	return mil.battle_type_for("region_inglaterra_sur") == "N3"


func _test_n3_tactical() -> void:
	_begin("C2/C5 · N3 batalla táctica: malla 4×3 (12 tiles), comandos, turnos, sprites y RNG")
	_check(_setup_n3(2027), "Sur de Inglaterra con ejército inglés -> N3 táctica")
	var res: Dictionary = mil.attack_region("france", "region_inglaterra_sur", ["army_1"])
	_check(bool(res.get("ok", false)), "atacar inicia la batalla táctica")
	_check(bool(res.get("pending", false)), "N3 deja la batalla pendiente (no se auto-resuelve)")
	_check_eq(str(res.get("battle_type", "")), "N3", "tipo de batalla = N3")
	_check(mil.has_active_battle(), "has_active_battle() = true")
	var battle: Dictionary = mil.get_battle()
	_check_eq(str(battle.get("type", "")), "N3", "estado de batalla tipo N3")
	_check_eq((battle.get("tiles", []) as Array).size(), 12, "la malla de batalla tiene 12 tiles")
	_check_eq(int(battle.get("cols", 0)), 4, "malla de 4 columnas")
	_check_eq(int(battle.get("rows", 0)), 3, "malla de 3 filas")
	var units: Array = battle.get("units", [])
	_check_eq(units.size(), 4, "4 unidades en batalla (2 atacantes + 2 defensoras)")
	var atk: Array = []
	var dfn: Array = []
	for uv in units:
		var u: Dictionary = uv
		if str(u.get("side", "")) == "attacker":
			atk.append(u)
		else:
			dfn.append(u)
	_check(atk.size() == 2 and dfn.size() == 2, "2 unidades atacantes y 2 defensoras")
	var deploy_ok: bool = true
	for uv in atk:
		if int((uv as Dictionary).get("col", -1)) != 0:
			deploy_ok = false
	for uv in dfn:
		if int((uv as Dictionary).get("col", -1)) != 3:
			deploy_ok = false
	_check(deploy_ok, "despliegue: atacantes en columna 0, defensores en columna 3")
	var tile_files_ok: bool = true
	for tv in (battle.get("tiles", []) as Array):
		var file: String = str((tv as Dictionary).get("file", ""))
		if not file.begins_with("res://content/tsb/art/tiles/tile_"):
			tile_files_ok = false
	_check(tile_files_ok, "los 12 tiles referencian arte transferido de TSB (res://content/tsb/art/tiles/)")
	# Comandos del jugador
	var c0: Dictionary = mil.tactical_command(0, "advance")
	_check(bool(c0.get("ok", false)) and not bool(c0.get("finished", true)), "orden Avanzar de la unidad 0 aceptada")
	_check_eq(int(mil.get_battle().get("units", [])[0].get("col", -1)), 1, "la unidad 0 avanza de columna 0 a 1")
	var c0b: Dictionary = mil.tactical_command(0, "advance")
	_check_eq(str(c0b.get("reason", "")), "unit_cannot_act", "la misma unidad no puede actuar dos veces por ronda")
	var c1: Dictionary = mil.tactical_command(1, "hold")
	_check(bool(c1.get("ok", false)), "orden Mantener de la unidad 1 aceptada")
	_check(bool(mil.get_battle().get("units", [])[1].get("holding", false)), "la unidad 1 queda en posición defensiva (holding)")
	var cbad: Dictionary = mil.tactical_command(0, "hackear")
	_check_eq(str(cbad.get("reason", "")), "unit_cannot_act", "unidad que ya actuó rechaza órdenes (unit_cannot_act)")
	var c1b: Dictionary = mil.tactical_command(1, "invalid_cmd")
	_check_eq(str(c1b.get("reason", "")), "unit_cannot_act", "otra orden de la misma unidad también se rechaza")
	# Terminar turno: fase enemiga + ronda 2
	var et: Dictionary = mil.tactical_end_turn()
	_check(bool(et.get("ok", false)) and not bool(et.get("finished", true)), "terminar turno no finaliza la batalla")
	_check_eq(int(mil.get_battle().get("round", 0)), 2, "la ronda avanza a 2")
	var def_advanced: bool = true
	for uv in (mil.get_battle().get("units", []) as Array):
		if str((uv as Dictionary).get("side", "")) == "defender":
			if int((uv as Dictionary).get("col", 3)) != 2:
				def_advanced = false
	_check(def_advanced, "fase enemiga: los defensores avanzan de columna 3 a 2")
	# Ataque fuera de alcance en una batalla nueva
	_reset_campaign(2027)
	_setup_n3(2027)
	mil.attack_region("france", "region_inglaterra_sur", ["army_1"])
	var far: Dictionary = mil.tactical_command(0, "attack", 2)
	_check_eq(str(far.get("reason", "")), "not_in_range", "atacar a un enemigo no adyacente se rechaza (not_in_range)")
	var adv1: Dictionary = mil.tactical_command(0, "advance")
	_check(bool(adv1.get("ok", false)), "avance previo para acercarse")
	# Resolver automáticamente desde aquí
	var auto: Dictionary = mil.tactical_auto_resolve()
	_check(bool(auto.get("finished", false)), "auto-resolver termina la batalla")
	var rep: Dictionary = auto.get("result", {})
	_check_eq(str(rep.get("type", "")), "N3", "informe de batalla táctica N3")
	_check(["france", "england"].has(str(rep.get("winner", ""))), "la batalla táctica tiene ganador válido (%s)" % str(rep.get("winner", "")))
	_check(not mil.has_active_battle(), "al terminar, no queda batalla activa")
	_check(not mil.get_last_battle().is_empty(), "last_battle conserva el informe")
	_check(int(rep.get("attacker_losses", 0)) + int(rep.get("defender_losses", 0)) > 0, "la batalla táctica produce bajas reales")
	_check((rep.get("commands_log", []) as Array).size() >= 4, "el informe conserva la crónica de comandos (%d)" % (rep.get("commands_log", []) as Array).size())
	_check(int(rep.get("round_count", 0)) >= 1, "el informe indica las rondas jugadas")
	if bool(rep.get("attacker_won", false)):
		_check_eq(str(state.get_region("region_inglaterra_sur").get("faction", "")), "france", "victoria táctica: Sur de Inglaterra ocupada por Francia")
		mil.acknowledge_battle()
		_check(mil.get_last_battle().is_empty(), "acknowledge_battle limpia last_battle")
	# Determinismo: misma semilla + mismas órdenes -> misma batalla
	var rep_a: Dictionary = _n3_auto_run(31337)
	var rep_b: Dictionary = _n3_auto_run(31337)
	_check_eq(rep_a.get("winner", ""), rep_b.get("winner", ""), "N3: misma semilla -> mismo ganador")
	_check_eq(rep_a.get("attacker_losses", 0), rep_b.get("attacker_losses", 0), "N3: misma semilla -> mismas bajas atacantes")
	_check_eq(rep_a.get("defender_losses", 0), rep_b.get("defender_losses", 0), "N3: misma semilla -> mismas bajas defensoras")
	_check_eq(rep_a.get("round_count", 0), rep_b.get("round_count", 0), "N3: misma semilla -> mismas rondas")
	# --- Roundtrip con batalla a mitad (save v3 + RNG persistido) ---
	_check(_setup_n3(4242), "fixture N3 para roundtrip a mitad de batalla")
	mil.attack_region("france", "region_inglaterra_sur", ["army_1"])
	mil.tactical_command(0, "advance")
	var et0: Dictionary = mil.tactical_end_turn()
	_check(not bool(et0.get("finished", true)), "tras la ronda 1 la batalla sigue en curso")
	mil.tactical_command(0, "attack", 2)
	var et1: Dictionary = mil.tactical_end_turn()
	_check(not bool(et1.get("finished", true)), "batalla sigue en curso tras la ronda 2 (con ataque y RNG)")
	var saved_battle: Dictionary = mil.get_battle()
	var saved_hash: String = state.canonical_hash()
	_check(bool(save.save_game("r3_midbattle")), "guardar partida con batalla a mitad")
	var saved_rng_state: String = state.rng_state
	var saved_rng_pos: int = state.rng_position
	_check(saved_rng_state != "" and saved_rng_pos > 0, "RNG persistido en la batalla a mitad (pos=%d)" % saved_rng_pos)
	var auto_a: Dictionary = mil.tactical_auto_resolve()
	var rep_a2: Dictionary = auto_a.get("result", {})
	var hash_a: String = state.canonical_hash()
	var rng_pos_a: int = state.rng_position
	_check(bool(auto_a.get("finished", false)), "la batalla a mitad se resuelve hasta el final")
	# Cargar el save y continuar
	_check(bool(save.load_game("r3_midbattle")), "cargar el save con batalla a mitad")
	_check(mil.has_active_battle(), "tras cargar, la batalla táctica sigue activa")
	_check_eq(mil.get_battle(), saved_battle, "el estado de la batalla cargada es idéntico al guardado")
	_check_eq(state.rng_state, saved_rng_state, "rng_state restaurado exacto")
	_check_eq(state.rng_position, saved_rng_pos, "rng_position restaurado exacto")
	_check_eq(state.canonical_hash(), saved_hash, "hash canónico idéntico al guardar")
	var auto_b: Dictionary = mil.tactical_auto_resolve()
	var rep_b2: Dictionary = auto_b.get("result", {})
	_check_eq(str(rep_b2.get("winner", "")), str(rep_a2.get("winner", "")), "cargar y continuar reproduce el mismo ganador")
	_check_eq(rep_b2.get("attacker_losses", 0), rep_a2.get("attacker_losses", 0), "cargar y continuar reproduce las mismas bajas atacantes")
	_check_eq(rep_b2.get("defender_losses", 0), rep_a2.get("defender_losses", 0), "cargar y continuar reproduce las mismas bajas defensoras")
	_check_eq(rep_b2.get("round_count", 0), rep_a2.get("round_count", 0), "cargar y continuar reproduce las mismas rondas")
	_check_eq((rep_b2.get("commands_log", []) as Array).size(), (rep_a2.get("commands_log", []) as Array).size(), "cargar y continuar reproduce la misma crónica de comandos")
	_check_eq(state.canonical_hash(), hash_a, "hash final idéntico: cargar y continuar = no cargar")
	_check_eq(state.rng_position, rng_pos_a, "rng_position final idéntico")
	save.delete_save("r3_midbattle")
	save.delete_save("autosave")
	# Comandos sin batalla
	var nb: Dictionary = mil.tactical_command(0, "advance")
	_check_eq(str(nb.get("reason", "")), "no_battle", "sin batalla activa, el comando táctico se rechaza (no_battle)")
	var nbt: Dictionary = mil.tactical_end_turn()
	_check_eq(str(nbt.get("reason", "")), "no_battle", "sin batalla activa, terminar turno táctico se rechaza (no_battle)")


func _n3_auto_run(seed_value: int) -> Dictionary:
	_reset_campaign(seed_value)
	mil.recruit("france", "region_normandia", "militia_spearman", 2)
	mil.form_army("france", "region_normandia")
	mil.spawn_army("england", "region_inglaterra_sur", ["militia_spearman", "crossbowmen"])
	mil.attack_region("france", "region_inglaterra_sur", ["army_1"])
	var auto: Dictionary = mil.tactical_auto_resolve()
	return auto.get("result", {})


# ---------------------------------------------------------------------------
# C8 — IA militar determinista
# ---------------------------------------------------------------------------

func _test_ai_military() -> void:
	_begin("C8 · IA militar determinista: recluta, forma, mueve y ataca sin consumir RNG")
	_reset_campaign(1337)
	var rng_before: int = state.rng_position
	var rq: Dictionary = mil.resolve_quarter()
	_check(not rq.is_empty(), "resolve_quarter devuelve resumen militar")
	_check_eq(state.rng_position, rng_before, "la resolución militar de la IA no consume RNG del jugador")
	var ai_summary: Dictionary = rq.get("ai", {})
	_check_eq(ai_summary.size(), 13, "el resumen militar cubre las 13 facciones IA con regiones")
	var any_recruited: int = 0
	var any_formed: int = 0
	for fid in ai_summary.keys():
		if int((ai_summary[fid] as Dictionary).get("recruited", 0)) > 0:
			any_recruited += 1
		if int((ai_summary[fid] as Dictionary).get("formed", 0)) > 0:
			any_formed += 1
	_check(any_recruited >= 8, "la IA recluta en la mayoría de facciones (%d/13)" % any_recruited)
	_check(any_formed >= 8, "la IA forma ejércitos (%d/13)" % any_formed)
	# 8 trimestres: ejércitos IA, guerras y ocupaciones consistentes
	_reset_campaign(1337)
	for i in range(8):
		engine.end_turn()
	_check_eq(state.year, 1339, "tras 8 trimestres el año es 1339")
	var ai_armies: int = 0
	for a in mil.get_armies(""):
		if str((a as Dictionary).get("faction", "")) != "france":
			ai_armies += 1
	_check(ai_armies >= 5, "tras 8 trimestres hay ejércitos IA (%d)" % ai_armies)
	var wars: Array = mil.get_wars("")
	_check(wars.size() >= 1, "tras 8 trimestres existe al menos una guerra (%d)" % wars.size())
	var occ: Dictionary = mil.get_occupations()
	var occ_consistent: bool = true
	for rid in occ.keys():
		var o: Dictionary = occ[rid]
		if str(state.get_region(str(rid)).get("faction", "")) != str(o.get("by", "")):
			occ_consistent = false
		if str(o.get("by", "")) == "" or str(o.get("from", "")) == "":
			occ_consistent = false
	_check(occ_consistent, "las ocupaciones son consistentes con el dueño efectivo de cada región (%d ocupaciones)" % occ.size())
	var reports: Array = state.military.get("quarter_reports", [])
	var only_player_reports: bool = true
	for rv in reports:
		var r: Dictionary = rv
		if str(r.get("attacker", "")) != "france" and str(r.get("defender", "")) != "france":
			only_player_reports = false
	_check(only_player_reports, "quarter_reports solo contiene batallas con participación del jugador")
	var army_regions_ok: bool = true
	for a in mil.get_armies(""):
		var rid2: String = str((a as Dictionary).get("region", ""))
		if state.get_region(rid2).is_empty():
			army_regions_ok = false
	_check(army_regions_ok, "todos los ejércitos IA están en regiones válidas")
	# Determinismo por semilla: dos partidas frescas con la misma semilla
	_reset_campaign(1337)
	for i in range(8):
		engine.end_turn()
	var hash_a: String = state.canonical_hash()
	var armies_a: int = mil.get_armies("").size()
	var wars_a: int = mil.get_wars("").size()
	_reset_campaign(1337)
	for i in range(8):
		engine.end_turn()
	_check_eq(state.canonical_hash(), hash_a, "determinismo: misma semilla -> mismo estado final (hash canónico)")
	_check_eq(mil.get_armies("").size(), armies_a, "determinismo: mismo número de ejércitos")
	_check_eq(mil.get_wars("").size(), wars_a, "determinismo: mismas guerras")
	_check_eq(state.player_faction, "france", "la IA no cambia la facción jugadora")
	# La IA no usa RNG en sus batallas: dos resoluciones seguidas no cambian rng_position
	_reset_campaign(1337)
	for i in range(6):
		engine.end_turn()
	var rng_ai_before: int = state.rng_position
	mil.resolve_quarter()
	mil.resolve_quarter()
	_check_eq(state.rng_position, rng_ai_before, "resolver la IA militar (incluidas batallas headless) no consume RNG")


# ---------------------------------------------------------------------------
# C5 — guardado v3 y migraciones
# ---------------------------------------------------------------------------

func _test_save_v3() -> void:
	_begin("C5 · SAVE_VERSION = 3, roundtrip militar y migraciones v2/v1/v0 con defaults")
	_check_eq(SaveManager.SAVE_VERSION, 6, "SAVE_VERSION = 6 (adaptado por R7 a v6)")
	save.clear_all_saves()
	_reset_campaign(1337)
	mil.recruit("france", "region_normandia", "militia_spearman", 2)
	mil.form_army("france", "region_normandia")
	mil._declare_war("france", "england")
	mil.spawn_garrison("england", "region_inglaterra_sur", ["militia_spearman"])
	mil.attack_region("france", "region_inglaterra_sur", ["army_1"])
	var hash_before: String = state.canonical_hash()
	_check(bool(save.save_game("r3_v3")), "guardar partida con estado militar")
	var header: Dictionary = save._read_header("r3_v3")
	_check_eq(int(header.get("version", -1)), 6, "cabecera del save nuevo: versión 6")
	var listed: Array = save.get_save_slots()
	var listed_v3: bool = false
	for sv in listed:
		if str((sv as Dictionary).get("slot", "")) == "r3_v3":
			listed_v3 = int((sv as Dictionary).get("version", -1)) == 6
	_check(listed_v3, "el save v3 se lista con versión 6 (R7)")
	_reset_campaign(999)
	_check(bool(save.load_game("r3_v3")), "cargar el save v3")
	_check_eq(state.canonical_hash(), hash_before, "roundtrip v3: hash canónico idéntico (ejércitos, guerras, ocupaciones, RNG)")
	_check_eq(mil.get_armies("france").size(), 2, "roundtrip: ejércitos de Francia restaurados (inicial + army_1)")
	_check_eq(str(mil.get_army("army_1").get("region", "")), "region_inglaterra_sur", "roundtrip: posición del ejército restaurada")
	_check(mil.are_at_war("france", "england"), "roundtrip: guerra con Inglaterra restaurada")
	_check_eq(str(state.get_region("region_inglaterra_sur").get("faction", "")), "france", "roundtrip: ocupación restaurada")
	_check(mil.get_occupations().has("region_inglaterra_sur"), "roundtrip: occupations restaurado")
	# --- Migración v2 → v3: save con cabecera 2 y sin 'military' ---
	_reset_campaign(1337)
	mil.recruit("france", "region_normandia", "militia_spearman", 1)
	mil.form_army("france", "region_normandia")
	var v2_state: Dictionary = state.to_dict()
	v2_state.erase("military")
	var v2_payload: Dictionary = {"header": {"version": 2, "seed": state.seed, "player_faction": "france", "year": state.year, "quarter": state.quarter}, "state": v2_state}
	var path2: String = save.get_save_path("r3_v2")
	var f2: FileAccess = FileAccess.open(path2, FileAccess.WRITE)
	_check(f2 != null, "puede escribirse el fixture v2 (sin military)")
	if f2 != null:
		f2.store_string(JSON.stringify(v2_payload))
		f2.close()
	_check(bool(save.load_game("r3_v2")), "un save v2 (sin military) carga en R3")
	_check_eq(state.campaign_id, "dos_coronas_1337", "save v2 conserva la campaña")
	_check(mil.get_armies("").is_empty(), "save v2 -> sin ejércitos por defecto")
	_check(mil.get_wars("").is_empty(), "save v2 -> sin guerras por defecto")
	_check(mil.get_occupations().is_empty(), "save v2 -> sin ocupaciones por defecto")
	_check(not mil.has_active_battle(), "save v2 -> sin batalla activa")
	_check(state.military.has("armies") and state.military.has("garrisons") and state.military.has("wars") and state.military.has("occupations"), "save v2 -> military inicializado con sus claves")
	_check_eq(state.get_region("region_normandia").get("faction", ""), "france", "save v2 conserva dueños de regiones")
	_check(FileAccess.file_exists("res://tests/fixtures/r2_save_v1_real.json"), "fixture v1 real archivado disponible")
	var v1_payload: Dictionary = _read_json("res://tests/fixtures/r2_save_v1_real.json")
	var path1: String = save.get_save_path("r3_v1")
	var f1: FileAccess = FileAccess.open(path1, FileAccess.WRITE)
	if f1 != null:
		f1.store_string(JSON.stringify(v1_payload))
		f1.close()
	_check(bool(save.load_game("r3_v1")), "un save v1 real (de gk2f-r1) sigue cargando en R3")
	_check_eq(state.campaign_id, "muestra_r1", "save v1 -> camino de muestra R1")
	_check(not state.is_campaign, "save v1 no se convierte en campaña")
	_check(mil.get_armies("").is_empty() and mil.get_wars("").is_empty(), "save v1 -> sin ejércitos ni guerras")
	var rc: Dictionary = mil.recruit("francia", "region_normandia", "militia_spearman", 1)
	_check_eq(str(rc.get("reason", "")), "campaign_only", "save v1: la economía/militar de campaña no se habilita (campaign_only)")
	# --- Save v0 (legado sin cabecera) ---
	engine.start_new_game("francia", 777, "principiante")
	var v0_state: Dictionary = state.to_dict()
	var path0: String = save.get_save_path("r3_v0")
	var f0: FileAccess = FileAccess.open(path0, FileAccess.WRITE)
	if f0 != null:
		f0.store_string(JSON.stringify(v0_state))
		f0.close()
	_check(bool(save.load_game("r3_v0")), "un save v0 legado sin cabecera carga en R3")
	_check_eq(state.player_faction, "francia", "save v0 conserva la facción de muestra")
	_check(not state.is_campaign, "save v0 -> muestra R1")
	_check(mil.get_armies("").is_empty() and mil.get_wars("").is_empty(), "save v0 -> defaults militares vacíos")
	# Limpieza
	save.delete_save("r3_v3")
	save.delete_save("r3_v2")
	save.delete_save("r3_v1")
	save.delete_save("r3_v0")
	save.delete_save("autosave")
	_reset_campaign(1337)


# ---------------------------------------------------------------------------
# C7 — textos
# ---------------------------------------------------------------------------

func _test_texts() -> void:
	_begin("C7 · textos militares en es.json, ayuda paso a paso y códigos de error")
	var raw: Variant = _read_json(TEXT_PATH)
	var schema: Variant = _read_json(SCHEMA_DIR + "text.schema.json")
	var terr: Array = validator.validate(raw, schema)
	_check(terr.is_empty(), "text/es.json válido contra text.schema.json%s" % ("" if terr.is_empty() else " — " + str(terr[0])))
	var sections: Dictionary = (raw as Dictionary).get("sections", {})
	for sec in ["military", "units", "battles", "council", "screens", "help", "errors", "bulletin"]:
		_check(sections.has(sec), "es.json tiene la sección '%s'" % sec)
	var council_mil: Dictionary = sections.get("council", {}).get("military", {})
	_check(council_mil.has("actions") and (council_mil.get("actions", {}) as Dictionary).size() == 4, "council.military declara las 4 acciones")
	for action in ["recruit", "armies", "move", "attack"]:
		var entry: Dictionary = council_mil.get("actions", {}).get(action, {})
		_check(not str(entry.get("label", "")).is_empty() and not str(entry.get("description", "")).is_empty(), "acción militar '%s' con etiqueta y descripción" % action)
	var screens: Dictionary = sections.get("screens", {})
	for scr in ["recruit", "armies", "army_move", "attack", "battle"]:
		_check(screens.has(scr) and (screens.get(scr, {}) as Dictionary).size() >= 8, "screens.%s con textos completos" % scr)
	var battles: Dictionary = sections.get("battles", {})
	for t in ["n1", "n2", "n3"]:
		_check(battles.get("types", {}).has(t), "battles.types.%s definido" % t)
	for cmd in ["advance", "hold", "retreat", "attack"]:
		_check(battles.get("commands", {}).has(cmd), "comando táctico '%s' traducido" % cmd)
	var help: Dictionary = sections.get("help", {})
	for hk in ["military", "military_recruit", "military_armies", "military_move", "attack", "battle"]:
		var he: Dictionary = help.get(hk, {})
		_check(not str(he.get("title", "")).is_empty() and not str(he.get("text", "")).is_empty() and not str(he.get("advisor", "")).is_empty(), "ayuda '%s' con título, texto y Consejero" % hk)
	var attack_help: String = str(help.get("attack", {}).get("text", ""))
	_check(attack_help.contains("PASO 1") and attack_help.contains("PASO 2") and attack_help.contains("PASO 3") and attack_help.contains("PASO 4"), "la ayuda de ataque es un paso a paso (PASO 1..4)")
	var errors_ok: bool = true
	var missing: Array = []
	for code in ERROR_CODES:
		var value: String = mil.text("errors.%s" % code)
		if value == "errors.%s" % code or value.strip_edges() == "":
			errors_ok = false
			missing.append(code)
	_check(errors_ok, "los %d códigos de error militares tienen texto%s" % [ERROR_CODES.size(), "" if missing.is_empty() else " — faltan " + str(missing)])
	_check(mil.error_text("no_existe_este_codigo") == mil.text("errors.invalid_argument"), "error_text cae a invalid_argument para códigos desconocidos")
	_check(mil.text("help.attack.title") != "help.attack.title", "text() resuelve claves de ayuda")
	_check(ui.help_contexts.has("military") and ui.help_contexts.has("attack") and ui.help_contexts.has("battle"), "UIManager fusiona las claves de ayuda R3 (military/attack/battle)")
	_check(str(ui.get_help_text("attack")).contains("PASO 1"), "la ayuda de ataque llega a UIManager")
	var council_src: String = FileAccess.get_file_as_string("res://ui/screens/council_screen.gd")
	_check(council_src.contains("get_council_actions") or council_src.contains("military"), "el Consejo integra las acciones militares")
	# Pantallas nuevas: sin literales nuevos de texto visible (permitidas las claves)
	var new_screens: Array = ["res://ui/screens/recruit_screen.gd", "res://ui/screens/army_screen.gd", "res://ui/screens/army_move_screen.gd", "res://ui/screens/attack_screen.gd", "res://ui/screens/battle_screen.gd"]
	var literal_bad: Array = []
	for path in new_screens:
		if not FileAccess.file_exists(path):
			literal_bad.append(str(path) + " (ausente)")
			continue
		var src: String = FileAccess.get_file_as_string(path)
		if not (src.contains("eco_text(") or src.contains("mil_text(")):
			literal_bad.append(str(path) + " (no usa eco_text/mil_text)")
		for literal in ["\"Reclutar", "\"Atacar", "\"Batalla", "\"Volver", "\"Avanzar", "\"Mantener", "\"Retirarse"]:
			if src.contains(literal):
				literal_bad.append(str(path) + " literal " + literal)
	_check(literal_bad.is_empty(), "las pantallas nuevas de R3 usan textos externalizados (eco_text/mil_text)%s" % ("" if literal_bad.is_empty() else " — " + str(literal_bad)))
	_reset_campaign(1337)
	_check(ui.help_contexts.has("military_recruit") or ui.help_contexts.has("military"), "contextos de ayuda militar disponibles en la UI")


# ---------------------------------------------------------------------------
# C6 — arte transferido de TSB
# ---------------------------------------------------------------------------

func _image_size(abs_path: String) -> Vector2i:
	var image: Image = Image.new()
	var err: int = image.load(abs_path)
	if err != OK:
		return Vector2i.ZERO
	return Vector2i(image.get_width(), image.get_height())


func _test_art() -> void:
	_begin("C6 · arte TSB transferido: 235 sprites + 3 proyectiles + 12 tiles + 14 retratos; manifiestos y auditoría")
	var manifest: Dictionary = _read_json(ART_DIR + "manifest.json")
	var schema: Dictionary = _read_json(SCHEMA_DIR + "art_manifest.schema.json")
	var merr: Array = validator.validate(manifest, schema)
	_check(merr.is_empty(), "art/manifest.json válido contra art_manifest.schema.json%s" % ("" if merr.is_empty() else " — " + str(merr[0])))
	var r3_non_court_assets: int = 0
	for av3 in (manifest.get("assets", []) as Array):
		if typeof(av3) == TYPE_DICTIONARY and str((av3 as Dictionary).get("kind", "")) != "court_portrait":
			r3_non_court_assets += 1
	_check_eq(r3_non_court_assets, 14, "los 14 assets OMG de R2 se conservan intactos en manifest.assets (los court_portrait del encargo de arte van aparte por kind)")
	_check(manifest.has("transferred") and typeof(manifest.get("transferred")) == TYPE_ARRAY, "manifest.transferred declara los assets transferidos de TSB")
	var transferred: Array = manifest.get("transferred", []) if typeof(manifest.get("transferred")) == TYPE_ARRAY else []
	_check_eq(transferred.size(), 264, "264 assets transferidos de TSB (235 sprites + 3 proyectiles + 12 tiles + 14 retratos)")
	var hashes_ok: bool = true
	var files_ok: bool = true
	var kinds: Dictionary = {}
	for av in transferred:
		var a: Dictionary = av
		var kind: String = str(a.get("kind", ""))
		kinds[kind] = int(kinds.get(kind, 0)) + 1
		var rel: String = str(a.get("path", ""))
		var abs_path: String = ProjectSettings.globalize_path(ART_DIR + rel)
		if not FileAccess.file_exists(abs_path):
			files_ok = false
			continue
		if FileAccess.get_sha256(abs_path) != str(a.get("sha256", "")):
			hashes_ok = false
		if str(a.get("author", "")) != "TSB original (KIMI)":
			hashes_ok = false
		if not a.has("source_path") or not str(a.get("source_sha256", "")).is_empty() == false:
			hashes_ok = false
	_check(files_ok, "los 264 archivos transferidos existen en content/tsb/art/")
	_check(hashes_ok, "SHA-256 destino y origen de los 264 assets transferidos coinciden con manifest.transferred")
	_check_eq(int(kinds.get("unit_sprite", 0)), 235, "235 sprites de unidades (51 marcha + 184 animación de combate)")
	_check_eq(int(kinds.get("projectile", 0)), 3, "3 proyectiles")
	_check_eq(int(kinds.get("battle_tile", 0)), 12, "12 tiles de campo de batalla N3")
	_check_eq(int(kinds.get("ruler_portrait", 0)), 14, "14 retratos de soberanos")
	# Sprites asignados a las 17 unidades (todos existen)
	var units: Dictionary = _read_json(UNITS_PATH)
	var sprite_files_ok: bool = true
	var sprite_count: int = 0
	for uv in (units.get("units", []) as Array):
		for fr in ((uv as Dictionary).get("sprite_sheet", {}).get("frames", []) as Array):
			sprite_count += 1
			if not FileAccess.file_exists(ProjectSettings.globalize_path(str(fr))):
				sprite_files_ok = false
	_check(sprite_files_ok and sprite_count == 235, "los 235 cuadros de sprite asignados a las 17 unidades existen en disco")
	_check_eq(_image_size(ProjectSettings.globalize_path(ART_DIR + "units/militia_spearman/militia_spearman_march_1.png")), Vector2i(64, 64), "sprite de unidad: 64×64")
	_check_eq(_image_size(ProjectSettings.globalize_path(ART_DIR + "tiles/tile_pastizal.png")), Vector2i(512, 512), "tile N3: 512×512")
	_check_eq(_image_size(ProjectSettings.globalize_path(ART_DIR + "portraits/philippe_vi_de_valois.png")), Vector2i(256, 256), "retrato de soberano: 256×256")
	_check_eq(_image_size(ProjectSettings.globalize_path(ART_DIR + "projectiles/proyectil_flecha.png")), Vector2i(256, 256), "proyectil: 256×256")
	# Tiles tácticos y retratos de comandantes existen
	var tiles_ok: bool = true
	for tv in (_read_json(MILITARY_PATH).get("tactical_tiles", []) as Array):
		var f: String = str((tv as Dictionary).get("file", ""))
		if f == "" or not FileAccess.file_exists(ProjectSettings.globalize_path(ART_DIR + f)):
			tiles_ok = false
	_check(tiles_ok, "los 12 tiles tácticos de military.json existen en content/tsb/art/tiles/")
	var portraits_ok: bool = true
	for fid in ["france", "england", "hre", "bohemia", "hungary", "castile", "aragon", "poland", "scotland", "papacy", "granada", "mamluks", "golden_horde", "byzantium"]:
		var pp: String = mil.get_commander_portrait_path(fid)
		if pp == "" or not FileAccess.file_exists(ProjectSettings.globalize_path(pp)):
			portraits_ok = false
	_check(portraits_ok, "los retratos de los 14 comandantes existen en content/tsb/art/portraits/")
	# Manifiesto de importación y auditoría de arte
	var import_manifest: String = FileAccess.get_file_as_string("res://content/tsb/IMPORT_MANIFEST.md") if FileAccess.file_exists("res://content/tsb/IMPORT_MANIFEST.md") else ""
	_check(import_manifest.contains("Transferencias de arte R3") and import_manifest.contains("units/militia_spearman/militia_spearman_march_1.png"), "IMPORT_MANIFEST.md documenta las transferencias de arte R3 con hashes")
	_check(FileAccess.file_exists("res://docs/qa/evidence/r3/art_audit.md"), "docs/qa/evidence/r3/art_audit.md existe")
	var audit_text: String = FileAccess.get_file_as_string("res://docs/qa/evidence/r3/art_audit.md") if FileAccess.file_exists("res://docs/qa/evidence/r3/art_audit.md") else ""
	_check(audit_text.contains("Transferido") or audit_text.contains("transferido"), "art_audit.md registra la decisión por asset (transferido/plano/generado)")
	var map_src: String = FileAccess.get_file_as_string("res://ui/screens/map_screen.gd")
	_check(map_src.contains("get_commander_portrait_path") or map_src.contains("portrait_path") or map_src.contains("PortraitTexture"), "el mapa usa el retrato transferido del soberano (sustituye el placeholder FV)")
	_reset_campaign(1337)


# ---------------------------------------------------------------------------
# C10 — reglas inmutables
# ---------------------------------------------------------------------------

func _test_governance() -> void:
	_begin("C10 · reglas inmutables (comprobaciones automatizables)")
	_check(not FileAccess.file_exists("res://REA_GK2_report.md"), "REA_GK2_report.md no está en la raíz del repo")
	_check(not FileAccess.file_exists("res://docs/REA_GK2_report.md"), "REA_GK2_report.md no está en docs/")
	var council_raw: Dictionary = _read_json("res://data/council_actions.json")
	var future_ok: bool = true
	var future_actions_ok: bool = true
	for mv in (council_raw.get("ministries", []) as Array):
		var m: Dictionary = mv
		var mid: String = str(m.get("id", ""))
		if mid in ["family", "diplomacy"] and str(m.get("phase", "")) != "R4":
			future_ok = false
		if mid in ["family", "diplomacy"]:
			for av in (m.get("actions", []) as Array):
				if str((av as Dictionary).get("phase", "")) != "R4":
					future_actions_ok = false
	_check(future_ok and future_actions_ok, "Familia y Diplomacia conservan fase R4 en council_actions.json")
	_check_eq(str(state.get_faction("france").get("military_posture", "")), "equilibrada", "postura militar de Francia cargada en el estado")
	var factions_raw: Array = _read_json(DATA_DIR + "factions.json").get("factions", [])
	var no_future_factions: bool = true
	for fv in factions_raw:
		if int((fv as Dictionary).get("start_year", 1337)) != 1337:
			no_future_factions = false
	_check(no_future_factions, "facciones 1402/1453 no están activas en la campaña 1337")
	var campaigns: Dictionary = _read_json(DATA_DIR + "campaigns.json")
	var enabled: Array = campaigns.get("enabled_campaigns", [])
	_check(enabled == ["dos_coronas_1337"], "ENABLED_CAMPAIGNS = [dos_coronas_1337]")
	var frozen_ok: bool = true
	for cv in (campaigns.get("campaigns", []) as Array):
		var c: Dictionary = cv
		if int(c.get("start_year", 0)) in [1402, 1453] and (bool(c.get("enabled", true)) or not bool(c.get("frozen", false))):
			frozen_ok = false
	_check(frozen_ok, "escenarios 1402/1453 congelados y deshabilitados")
	var gitignore: String = FileAccess.get_file_as_string("res://.gitignore")
	_check(gitignore.contains(".ohmygame/") and gitignore.contains(".godot/"), ".gitignore cubre .godot/ y .ohmygame/ (sin claves ni configuración local)")
	_check(FileAccess.file_exists("res://.gitattributes"), ".gitattributes presente (eol=lf)")
	_check(FileAccess.file_exists("res://.agents/skills/gk2f-godot-harness/SKILL.md"), "skill de proyecto gk2f-godot-harness presente")
	var skill: String = FileAccess.get_file_as_string("res://.agents/skills/gk2f-godot-harness/SKILL.md")
	_check(skill.contains("R3") or skill.contains("run_r3_tests") or skill.contains("ui_smoke_r3"), "la skill del proyecto está actualizada para R3")
	# Muestra R1: militar deshabilitado
	engine.start_new_game("francia", 1337, "principiante")
	_check(mil.get_army("army_1").is_empty(), "muestra R1 sin ejércitos")
	var tg: Array = mil.get_attack_targets("francia")
	_check(tg.is_empty(), "muestra R1 sin objetivos militares")
	var rr: Dictionary = mil.recruit("francia", "region_normandia", "militia_spearman", 1)
	_check_eq(str(rr.get("reason", "")), "campaign_only", "muestra R1: reclutar rechazado con campaign_only")
	_reset_campaign(1337)


# ---------------------------------------------------------------------------
# C2/C8/C4 — regresiones de auditoría AG-4
# ---------------------------------------------------------------------------

func _test_audit_regressions() -> void:
	_begin("C2/C8/C4 · regresiones AG-4: sin ejércitos fantasma, N2 sin defensores, IA sin capital, tope de guarnición y producción en ocupación")
	# 1) N2 contra ciudad SIN defensores: gana el atacante en 0 rondas y ocupa
	_reset_campaign(1337)
	mil.spawn_army("france", "region_borgona", ["militia_spearman", "militia_spearman", "militia_spearman"])
	var est: Dictionary = mil.get_attack_estimate("france", "region_avignon", ["army_1"])
	_check_eq(int(est.get("defender_units", -1)), 0, "N2 sin defensores: 0 unidades defensoras en la estimación")
	_check_eq(str(est.get("battle_type", "")), "N2", "Aviñón (ciudad) sin defensores sigue siendo N2")
	var res: Dictionary = mil.attack_region("france", "region_avignon", ["army_1"])
	var rep: Dictionary = res.get("result", {})
	_check_eq(str(rep.get("type", "")), "N2", "N2 sin defensores se resuelve como N2")
	_check(bool(rep.get("attacker_won", false)), "N2 sin defensores: gana el atacante (ya no es derrota automática)")
	_check_eq(int(rep.get("round_count", -1)), 0, "N2 sin defensores: 0 rondas")
	_check(bool(rep.get("region_captured", false)), "N2 sin defensores: la ciudad queda ocupada")
	_check_eq(str(state.get_region("region_avignon").get("faction", "")), "france", "N2 sin defensores: Aviñón pasa a Francia")
	_check_eq(state.prestige, 95, "N2 sin defensores: Francia gana prestigio (80→95)")
	_check_eq(int(state.get_faction("papacy").get("prestige", 0)), 80, "N2 sin defensores: Papado 90→80")
	_check_eq(int(rep.get("loot_gold", 0)), 30, "N2 sin defensores: botín 30 oro")
	_check(state.get_owned_region_ids("france").has("region_avignon"), "la región ocupada cuenta como propia del ocupante")
	var av_prod: Dictionary = eco.get_region_production("region_avignon")
	var av_goods: Dictionary = av_prod.get("goods", {})
	_check(not av_goods.is_empty(), "Aviñón produce bienes calculados (comercio) para el ocupante")
	var after_turn: Dictionary = engine.end_turn()
	var prod_after: Dictionary = (after_turn.get("economy_result", {}) as Dictionary).get("production", {})
	var included: bool = true
	for gid in av_goods.keys():
		if int(prod_after.get(str(gid), 0)) < int(av_goods[gid]):
			included = false
	_check(included, "el trimestre siguiente incluye la producción de Aviñón para Francia (produce para el ocupante)")
	# 2) N1 sin defensores
	_reset_campaign(1337)
	mil.spawn_army("france", "region_normandia", ["militia_spearman", "militia_spearman"])
	var res_n1: Dictionary = mil.attack_region("france", "region_inglaterra_sur", ["army_1"])
	var rep_n1: Dictionary = res_n1.get("result", {})
	_check(bool(rep_n1.get("attacker_won", false)) and int(rep_n1.get("round_count", -1)) == 0, "N1 sin defensores: gana el atacante en 0 rondas")
	_check_eq(state.prestige, 95, "N1 sin defensores: prestigio de Francia 80→95")
	# 3) N2 con ejército defensor aniquilado: no queda ejército fantasma
	_reset_campaign(1337)
	mil.spawn_army("france", "region_borgona", ["teutonic_knights", "teutonic_knights", "teutonic_knights", "teutonic_knights"])
	mil.spawn_army("papacy", "region_avignon", ["militia_spearman", "militia_spearman"])
	_check_eq(mil.get_armies("papacy").size(), 1, "fixture N2: ejército del Papado en Aviñón (2 milicias)")
	var res_b1: Dictionary = mil.attack_region("france", "region_avignon", ["army_1"])
	var rep_b1: Dictionary = res_b1.get("result", {})
	_check(bool(rep_b1.get("attacker_won", false)), "N2 con ejército defensor: ganan los caballeros teutónicos")
	_check_eq((rep_b1.get("defender_units_lost", []) as Array).size(), 1, "N2: el informe registra la baja de las 2 milicias del ejército defensor")
	_check_eq(mil.get_armies("papacy").size(), 0, "N2: el ejército defensor aniquilado se elimina (no queda ejército fantasma)")
	var ghost_ok: bool = true
	for a in mil.get_armies(""):
		if str((a as Dictionary).get("id", "")) == "army_2":
			ghost_ok = false
	_check(ghost_ok, "N2: no queda ningún ejército con el id del ejército defensor eliminado")
	_check_eq(str(state.get_region("region_avignon").get("faction", "")), "france", "N2: Aviñón ocupada por Francia")
	# 4) N3 con ejército defensor aniquilado
	_reset_campaign(1337)
	mil.spawn_army("france", "region_normandia", ["teutonic_knights", "teutonic_knights", "teutonic_knights", "teutonic_knights"])
	mil.spawn_army("england", "region_inglaterra_sur", ["militia_spearman", "militia_spearman"])
	_check_eq(mil.battle_type_for("region_inglaterra_sur"), "N3", "N3 con ejército defensor inglés")
	var res_n3: Dictionary = mil.attack_region("france", "region_inglaterra_sur", ["army_1"])
	_check(bool(res_n3.get("pending", false)), "N3: batalla táctica pendiente")
	var auto: Dictionary = mil.tactical_auto_resolve()
	var rep_n3: Dictionary = auto.get("result", {})
	_check(str(rep_n3.get("winner", "")) == "france", "N3 con caballeros teutónicos: gana Francia")
	_check_eq(mil.get_armies("england").size(), 0, "N3: el ejército defensor aniquilado se elimina (no queda ejército fantasma)")
	_check_eq(str(state.get_region("region_inglaterra_sur").get("faction", "")), "france", "N3: Sur de Inglaterra ocupada por Francia")
	# 5) IA con capital perdida: no recluta ni mueve a tierra ajena
	_reset_campaign(1337)
	state.get_region("region_austria")["faction"] = "france"
	state.get_region("region_avignon")["faction"] = "france"
	var rng0: int = state.rng_position
	mil.resolve_quarter()
	_check_eq(state.rng_position, rng0, "IA con capital perdida: no consume RNG")
	var positions_ok: bool = true
	var bad_positions: Array = []
	for a in mil.get_armies(""):
		var af: String = str((a as Dictionary).get("faction", ""))
		var ar: String = str((a as Dictionary).get("region", ""))
		if af != "france" and str(state.get_region(ar).get("faction", "")) != af:
			positions_ok = false
			bad_positions.append("%s@%s" % [af, ar])
	for fid in state.factions.keys():
		var fs: String = str(fid)
		if fs == "france":
			continue
		for rid in state.regions.keys():
			if not mil.get_garrison(fs, str(rid)).is_empty() and str(state.get_region(str(rid)).get("faction", "")) != fs:
				positions_ok = false
				bad_positions.append("garrison %s@%s" % [fs, str(rid)])
	_check(positions_ok, "IA con capital perdida: ningún ejército ni guarnición IA queda en región ajena%s" % ("" if positions_ok else " — " + str(bad_positions)))
	_check_eq(mil.get_garrison_count("hre", "region_austria"), 0, "HRE no recluta en su capital ocupada (Austria)")
	_check_eq(mil.get_garrison_count("papacy", "region_avignon"), 0, "el Papado no recluta en su capital ocupada (Aviñón)")
	# 6) Disolver respeta el tope de guarnición
	_reset_campaign(1337)
	mil.recruit("france", "region_normandia", "militia_spearman", 3)
	mil.form_army("france", "region_normandia")
	mil.spawn_garrison("france", "region_normandia", ["militia_spearman", "militia_spearman", "militia_spearman", "militia_spearman", "militia_spearman", "militia_spearman"])
	var pg_before_dis: int = engine.get_pg_remaining()
	var dis: Dictionary = mil.disband_army("france", "army_1")
	_check_eq(str(dis.get("reason", "")), "garrison_full", "Disolver con la guarnición llena se rechaza (garrison_full)")
	_check_eq(engine.get_pg_remaining(), pg_before_dis, "el rechazo garrison_full de Disolver no gasta PG")
	_check_eq(mil.get_armies("france").size(), 2, "R7: el ejército inicial y army_1 siguen existiendo tras el rechazo")
	_check_eq(mil.get_garrison_count("france", "region_normandia"), 6, "la guarnición no supera el máximo de 6")
	# 7) En el mundo de 8 trimestres, todo ejército/guarnición IA está en región propia
	_reset_campaign(1337)
	for i in range(8):
		engine.end_turn()
	var own_ok: bool = true
	for a in mil.get_armies(""):
		var af2: String = str((a as Dictionary).get("faction", ""))
		var ar2: String = str((a as Dictionary).get("region", ""))
		if af2 != "france" and str(state.get_region(ar2).get("faction", "")) != af2:
			own_ok = false
	for fid2 in state.factions.keys():
		var fs2: String = str(fid2)
		if fs2 == "france":
			continue
		for rid2 in state.regions.keys():
			if not mil.get_garrison(fs2, str(rid2)).is_empty() and str(state.get_region(str(rid2)).get("faction", "")) != fs2:
				own_ok = false
	_check(own_ok, "tras 8 trimestres, todo ejército y guarnición IA está en región propia")
	_reset_campaign(1337)
