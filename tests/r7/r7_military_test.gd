extends SceneTree
## Harness R7 §5–§7 — ejércitos iniciales y conteo de soldados (200/batallón),
## reclutamiento 4/provincia/trimestre, entrenamiento, armería/flechas y
## persistencia v6. Determinista (semilla 1337). No toca es.json ni escenarios.
## Uso: godot --headless --path . --script res://tests/r7/r7_military_test.gd
## Aserciones numeradas R7-MIL-NNN; métricas -> docs/qa/evidence/r7/military_metrics.json

const DATA_DIR := "res://content/tsb/data/"
const SCHEMA_DIR := "res://content/tsb/schema/"
const EVIDENCE_JSON := "res://docs/qa/evidence/r7/military_metrics.json"
const HOME_ARMY := "army_home_france"
const HOME_REGION := "region_ile_de_france"
const NORMANDIA := "region_normandia"

var state: GameState
var save: SaveManager
var engine: TurnEngine
var mil: MilitarySystem
var validator: RefCounted

var _num: int = 0
var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _metrics: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _begin(title: String) -> void:
	print("\n=== R7 MILITARY TEST: %s ===" % title)


func _emit(ok: bool, name: String, detail: String = "") -> void:
	_num += 1
	if ok:
		_passed += 1
		print("  PASS [R7-MIL-%03d] %s" % [_num, name])
	else:
		_failed += 1
		var line: String = "[R7-MIL-%03d] %s%s" % [_num, name, (" — " + detail) if detail != "" else ""]
		_failures.append(line)
		print("  FAIL %s" % line)


func _check(condition: bool, name: String) -> void:
	_emit(condition, name)


func _check_eq(actual: Variant, expected: Variant, name: String) -> void:
	_emit(_equal(actual, expected), name, "esperado=%s actual=%s" % [str(expected), str(actual)])


func _check_close(actual: float, expected: float, tol: float, name: String) -> void:
	_emit(absf(actual - expected) <= tol, name, "esperado≈%s (tol %s) actual=%s" % [str(expected), str(tol), str(actual)])


func _check_between(actual: float, minimum: float, maximum: float, name: String) -> void:
	_emit(actual >= minimum and actual <= maximum, name, "banda=[%s, %s] actual=%s" % [str(minimum), str(maximum), str(actual)])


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


func _reset_ai_only(seed_value: int = 1337) -> void:
	engine.start_new_game("france", seed_value, "principiante", true)


## Referencia viva al ejército dentro de state.military (para inspeccionar o
## retocar campos en los tests).
func _ref(army_id: String) -> Dictionary:
	var armies_v: Variant = state.military.get("armies", [])
	if typeof(armies_v) == TYPE_ARRAY:
		for av in (armies_v as Array):
			if typeof(av) == TYPE_DICTIONARY and str((av as Dictionary).get("id", "")) == army_id:
				return av
	return {}


func _run() -> void:
	await process_frame
	validator = preload("res://tests/r2/schema_validator.gd").new()
	state = root.get_node("State") as GameState
	save = root.get_node("Save") as SaveManager
	engine = root.get_node("Engine") as TurnEngine
	mil = root.get_node("Military") as MilitarySystem
	if state == null or save == null or engine == null or mil == null:
		print("R7_MILITARY_FATAL: autoloads ausentes")
		quit(1)
		return
	save.clear_all_saves()

	_test_config()
	_test_initial_armies()
	_test_recruit_limit()
	_test_battalion_counts_and_sprites()
	_test_training()
	_test_ammo_penalty_and_armory()
	_test_field_battle_ammo()
	_test_n3_ammo_and_training()
	_test_save_roundtrip()
	_test_legacy_normalization()
	_test_error_texts()

	_metrics["generated_by"] = "tests/r7/r7_military_test.gd"
	_metrics["date_utc"] = Time.get_datetime_string_from_system(true) + "Z"
	_metrics["passed"] = _passed
	_metrics["failed"] = _failed
	_metrics["assertions"] = _num
	var f: FileAccess = FileAccess.open(EVIDENCE_JSON, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_metrics, "  "))
		f.close()

	print("\n=== R7 MILITARY SUMMARY ===")
	print("PASS=%d FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		print("R7_MILITARY_FAILURES:")
		for line in _failures:
			print("  " + line)
		print("R7_MILITARY_FAILED")
		quit(1)
	else:
		print("R7_MILITARY_OK")
		quit(0)


# ---------------------------------------------------------------------------
# C1 — configuración y schema
# ---------------------------------------------------------------------------

func _test_config() -> void:
	_begin("C1 · military.json/schema: límite 4, ejército inicial, entrenamiento y armería")
	var me: Array = _validate_file("military.json", "military.schema.json")
	_check(me.is_empty(), "military.json válido contra military.schema.json%s" % ("" if me.is_empty() else " — " + str(me[0])))
	var ue: Array = _validate_file("units.json", "units.schema.json")
	_check(ue.is_empty(), "units.json válido contra units.schema.json%s" % ("" if ue.is_empty() else " — " + str(ue[0])))
	var data: Dictionary = _read_json(DATA_DIR + "military.json")
	var rec: Dictionary = data.get("recruitment", {})
	_check_eq(int(rec.get("max_per_region_per_quarter", -1)), 4, "recruitment.max_per_region_per_quarter = 4")
	_check_eq(int(rec.get("max_per_order", -1)), 4, "recruitment.max_per_order = 4 (un lote puede reclutar los 4)")
	_check_eq(int(rec.get("max_garrison_per_region", -1)), 6, "tope de guarnición por región = 6 (sin cambios)")
	var init: Dictionary = data.get("initial", {})
	_check(bool(init.get("enabled", false)), "initial.enabled = true")
	var fr_units: Array = (init.get("factions", {}) as Dictionary).get("france", [])
	_check_eq(fr_units.size(), 3, "initial.factions.france = 3 batallones")
	_check_eq(str(fr_units[0]), "militia_spearman", "composición inicial: 1.º milicia de lanza")
	_check_eq(str(fr_units[2]), "crossbowmen", "composición inicial: 3.º ballesteros")
	_check_eq(bool(init.get("ai_factions", true)), false, "initial.ai_factions = false (fixtures R3–R6/calibración R5)")
	_check_eq(bool(init.get("ai_only", true)), false, "initial.ai_only = false (simulación R5 sin ejércitos iniciales)")
	var tr: Dictionary = data.get("training", {})
	_check_eq(int(tr.get("gold_cost", 0)), 40, "entrenamiento: 40 oro")
	_check_eq(int(tr.get("pg_cost", 0)), 1, "entrenamiento: 1 PG")
	_check_eq(int(tr.get("training_gain", 0)), 8, "entrenamiento: +8 puntos")
	_check_eq(int(tr.get("morale_gain", 0)), 6, "entrenamiento: +6 moral")
	_check_close(float(tr.get("power_per_point", 0.0)), 0.004, 0.00001, "entrenamiento: +0,4 % poder/daño por punto")
	_check_close(float(tr.get("max_bonus", 0.0)), 0.20, 0.00001, "entrenamiento: tope +20 %")
	var arm: Dictionary = data.get("armory", {})
	_check_eq(int(arm.get("gold_cost_per_pack", 0)), 25, "armería: 25 oro por cesta")
	_check_eq(int(arm.get("arrows_per_pack", 0)), 20, "armería: +20 flechas por cesta")
	_check_eq(int(arm.get("default_ammo", 0)), 40, "flechas por defecto por batallón = 40")
	_check_eq(int(arm.get("max_ammo", 0)), 100, "tope de flechas = 100")
	_check_eq(int(arm.get("arrows_per_volley_n3", 0)), 5, "consumo N3: 5 flechas por volea")
	_check_eq(int(arm.get("arrows_per_battle_n1_n2", 0)), 20, "consumo N1/N2: 20 flechas por batalla")
	_check_close(float(arm.get("no_ammo_penalty", 0.0)), 0.5, 0.00001, "penalización sin flechas = ×0,5")
	_check_eq(mil.get_members_per_unit(), 200, "members_per_unit = 200")
	_metrics["config"] = {"recruit_limit": 4, "initial_france": fr_units, "training": {"gold": 40, "pg": 1, "training_gain": 8, "morale_gain": 6, "power_per_point": 0.004, "max_bonus": 0.2}, "armory": {"pack_arrows": 20, "pack_gold": 25, "default_ammo": 40, "max_ammo": 100, "no_ammo_penalty": 0.5}}


# ---------------------------------------------------------------------------
# C2 — ejércitos iniciales y conteo real (200/batallón)
# ---------------------------------------------------------------------------

func _test_initial_armies() -> void:
	_begin("C2 · nueva partida: ejército inicial en la capital, 3 batallones de 200 = 600/600")
	_reset()
	var capital: String = str(state.get_faction("france").get("capital", ""))
	_check_eq(capital, HOME_REGION, "capital de Francia (factions.json) = region_ile_de_france")
	var armies: Array = mil.get_armies("france")
	_check_eq(armies.size(), 1, "nueva partida: Francia tiene 1 ejército inicial")
	var home: Dictionary = mil.get_army(HOME_ARMY)
	_check(not home.is_empty(), "ejército inicial army_home_france presente")
	_check_eq(str(home.get("region", "")), capital, "ejército inicial en la región capital")
	var units: Array = home.get("units", [])
	_check_eq(units.size(), 3, "ejército inicial: 3 batallones")
	var all_full_200: bool = true
	var ids: Array = []
	for uv in units:
		if typeof(uv) != TYPE_DICTIONARY:
			all_full_200 = false
			continue
		var u: Dictionary = uv
		ids.append(str(u.get("unit_id", "")))
		if int(u.get("hp", 0)) != int(u.get("hp_max", -1)) or mil.get_unit_members(u) != 200:
			all_full_200 = false
	_check(all_full_200, "los 3 batallones iniciales están a 200/200 (hp = hp_max → members 200)")
	_check_eq(ids, ["militia_spearman", "militia_spearman", "crossbowmen"], "composición: 2 milicia de lanza + 1 ballesteros")
	var soldiers: Dictionary = mil.get_army_soldiers(home)
	_check_eq(int(soldiers.get("cur", 0)), 600, "soldados actuales del ejército inicial = 600")
	_check_eq(int(soldiers.get("max", 0)), 600, "soldados máximos = nº batallones × 200 = 600")
	var men: Dictionary = mil.get_army_men(home)
	_check_eq(int(men.get("cur", 0)), 290, "get_army_men legacy = suma hp (100+100+90=290), no soldados")
	_check_eq(mil.get_battalion_total("france"), 3, "total de batallones de Francia = 3")
	_check_eq(int(mil.get_battalion_counts("france").get("militia_spearman", {}).get("armies", 0)), 2, "conteo: 2 milicias en ejércitos")
	_check_eq(int(mil.get_battalion_counts("france").get("crossbowmen", {}).get("total", 0)), 1, "conteo: 1 ballesteros en ejércitos")
	# idempotencia y contador de ids
	_check_eq(int(state.military.get("army_counter", -1)), 0, "el ejército inicial NO consume army_counter (queda 0)")
	var again: Dictionary = mil.seed_initial_armies()
	_check_eq(str(again.get("reason", "")), "already_seeded", "seed_initial_armies es idempotente (already_seeded)")
	_check_eq(mil.get_armies("france").size(), 1, "sembrar de nuevo no duplica el ejército inicial")
	# las órdenes siguen produciendo army_1
	var r: Dictionary = mil.recruit("france", NORMANDIA, "militia_spearman", 1)
	_check(bool(r.get("ok", false)), "reclutar 1 milicia en Normandía")
	var f: Dictionary = mil.form_army("france", NORMANDIA)
	_check_eq(str(f.get("army_id", "")), "army_1", "formar ejército produce army_1 (el inicial no consume el contador)")
	_check_eq(mil.get_armies("france").size(), 2, "Francia tiene 2 ejércitos (inicial + army_1)")
	# facciones IA: sin ejército inicial por defecto (documentado)
	_check(mil.get_armies("england").is_empty(), "IA (Inglaterra) sin ejército inicial sembrado (ai_factions=false)")
	# muestra R1 sin ejércitos
	engine.start_new_game("francia", 1337, "principiante")
	_check(mil.get_armies("").is_empty(), "muestra R1: sin ejércitos iniciales (solo campaña)")
	# ai_only (calibración R5) sin ejército inicial
	_reset_ai_only()
	_check(mil.get_armies("").is_empty(), "ai_only (calibración R5): sin ejércitos iniciales")
	# new_campaign_game directo (sin engine.begin_turn) también siembra
	state.new_campaign_game("france", 1337, "principiante")
	_check_eq(mil.get_armies("france").size(), 1, "new_campaign_game directo siembra el ejército inicial")
	_check(not mil.get_army(HOME_ARMY).is_empty(), "new_campaign_game: army_home_france presente")
	_reset()
	_metrics["initial_army"] = {"army_id": HOME_ARMY, "region": HOME_REGION, "units": ids, "soldiers": soldiers.duplicate(true)}


# ---------------------------------------------------------------------------
# C3 — reclutamiento 4/provincia/trimestre
# ---------------------------------------------------------------------------

func _test_recruit_limit() -> void:
	_begin("C3 · reclutar 4 en una provincia/trimestre OK; 5.º rechazado (recruit_limit); reset al cambiar trimestre")
	_reset()
	var gold0: int = state.treasury
	var pg0: int = engine.get_pg_remaining()
	_check_eq(pg0, 38, "PG iniciales = 38")
	var r4: Dictionary = mil.recruit("france", NORMANDIA, "militia_spearman", 4)
	_check(bool(r4.get("ok", false)), "reclutar 4 milicias en Normandía en un solo lote: OK")
	_check_eq(int(r4.get("qty", 0)), 4, "lote de 4 batallones")
	_check_eq(int(r4.get("gold", 0)), 180, "coste 4 × 45 = 180 oro")
	_check_eq(int(r4.get("used", -1)), 4, "contador provincia = 4/4")
	_check_eq(int(r4.get("remaining", -1)), 0, "plazas restantes = 0")
	_check_eq(mil.get_recruit_used("france", NORMANDIA), 4, "get_recruit_used = 4")
	_check_eq(mil.get_recruit_remaining("france", NORMANDIA), 0, "get_recruit_remaining = 0")
	_check_eq(mil.get_garrison_count("france", NORMANDIA), 4, "guarnición de Normandía = 4 batallones")
	_check_eq(state.treasury, gold0 - 180, "tesoro 8000 → 7820")
	_check_eq(engine.get_pg_remaining(), pg0 - 1, "1 PG por lote (38 → 37)")
	var r5: Dictionary = mil.recruit("france", NORMANDIA, "militia_spearman", 1)
	_check_eq(str(r5.get("reason", "")), "recruit_limit", "5.º batallón en la misma provincia/trimestre → recruit_limit")
	_check_eq(str(r5.get("limit", -1)), "4", "el rechazo informa limit=4")
	_check_eq(int(r5.get("used", -1)), 4, "el rechazo informa used=4")
	_check_eq(mil.get_garrison_count("france", NORMANDIA), 4, "el 5.º rechazado no añade batallón")
	_check_eq(state.treasury, gold0 - 180, "el 5.º rechazado no gasta oro")
	_check_eq(engine.get_pg_remaining(), pg0 - 1, "el 5.º rechazado no gasta PG")
	_check(mil.error_text("recruit_limit").contains("4 batallones") and mil.error_text("recruit_limit").contains("trimestre"), "mensaje de recruit_limit claro («4 batallones… trimestre»)")
	# la misma orden no queda marcada al rechazar
	_check(not engine.is_order_used("military_recruit:" + NORMANDIA + ":5"), "el rechazo no marca orden usada")
	# otra provincia sí puede reclutar en el mismo trimestre
	var rb: Dictionary = mil.recruit("france", "region_bretana", "militia_spearman", 1)
	_check(bool(rb.get("ok", false)), "otra provincia (Bretaña) puede reclutar el mismo trimestre")
	_check_eq(mil.get_recruit_used("france", "region_bretana"), 1, "contador de Bretaña = 1")
	_check_eq(mil.get_recruit_used("france", NORMANDIA), 4, "el contador es por provincia (Normandía sigue 4)")
	# cantidad fuera de rango
	var rq: Dictionary = mil.recruit("france", "region_borgona", "militia_spearman", 5)
	_check_eq(str(rq.get("reason", "")), "invalid_quantity", "qty 5 > max_per_order 4 → invalid_quantity")
	var rq0: Dictionary = mil.recruit("france", "region_borgona", "militia_spearman", 0)
	_check_eq(str(rq0.get("reason", "")), "invalid_quantity", "qty 0 → invalid_quantity")

	# Varios lotes en la misma provincia: 2 + 2 = 4 OK; el siguiente se rechaza.
	_reset()
	var a2: Dictionary = mil.recruit("france", NORMANDIA, "militia_spearman", 2)
	var b2: Dictionary = mil.recruit("france", NORMANDIA, "crossbowmen", 2)
	_check(bool(a2.get("ok", false)) and bool(b2.get("ok", false)), "dos lotes de 2 en la misma provincia/trimestre: OK (2+2=4)")
	_check_eq(mil.get_recruit_used("france", NORMANDIA), 4, "contador = 4 tras 2+2")
	_check_eq(mil.get_garrison_count("france", NORMANDIA), 4, "guarnición = 4 tras 2+2")
	var c1: Dictionary = mil.recruit("france", NORMANDIA, "militia_spearman", 1)
	_check_eq(str(c1.get("reason", "")), "recruit_limit", "tras 2+2, el 5.º → recruit_limit")

	# Un lote que supera las plazas restantes se rechaza entero sin gasto.
	_reset()
	var d3: Dictionary = mil.recruit("france", NORMANDIA, "militia_spearman", 3)
	_check(bool(d3.get("ok", false)), "lote de 3: OK (3/4)")
	var gold3: int = state.treasury
	var pg3: int = engine.get_pg_remaining()
	var d2: Dictionary = mil.recruit("france", NORMANDIA, "militia_spearman", 2)
	_check_eq(str(d2.get("reason", "")), "recruit_limit", "lote de 2 con 3/4 usadas → recruit_limit (no parcial)")
	_check_eq(mil.get_recruit_used("france", NORMANDIA), 3, "el lote rechazado no altera el contador (3)")
	_check_eq(state.treasury, gold3, "el lote rechazado no gasta oro")
	_check_eq(engine.get_pg_remaining(), pg3, "el lote rechazado no gasta PG")

	# Reset al cambiar de trimestre de juego.
	_reset()
	mil.recruit("france", NORMANDIA, "militia_spearman", 4)
	_check_eq(mil.get_recruit_used("france", NORMANDIA), 4, "preparación: 4/4 en 1337 Q1")
	engine.end_turn()
	_check_eq(state.year, 1337, "tras cerrar Q1 seguimos en 1337")
	_check_eq(state.quarter, 2, "trimestre actual = 2")
	_check_eq(mil.get_recruit_used("france", NORMANDIA), 0, "contador reiniciado en el trimestre nuevo (0)")
	_check_eq(mil.get_recruit_remaining("france", NORMANDIA), 4, "plazas restantes = 4 en Q2")
	var nx: Dictionary = mil.recruit("france", NORMANDIA, "militia_spearman", 1)
	_check(bool(nx.get("ok", false)), "se puede volver a reclutar en Normandía en el trimestre siguiente (5.º acumulado de la partida)")
	_check_eq(mil.get_garrison_count("france", NORMANDIA), 5, "guarnición = 5 (4 de Q1 + 1 de Q2)")
	_check_eq(mil.get_recruit_used("france", NORMANDIA), 1, "contador Q2 = 1")

	# La IA conserva su cupo R5 calibrado (2/4/6 global; tope opcional por región 6).
	_reset()
	var rq_ai: Dictionary = mil.resolve_quarter()
	var ai_summary: Dictionary = rq_ai.get("ai", {})
	var rows: Dictionary = state.military.get("recruit_counts", {})
	var ai_rows: int = 0
	var ai_cap_ok: bool = true
	var ai_max_count: int = 0
	for key_v in rows.keys():
		var key: String = str(key_v)
		if key.begins_with("france|"):
			continue
		var row: Dictionary = rows[key_v]
		ai_rows += 1
		ai_max_count = maxi(ai_max_count, int(row.get("count", 0)))
		if int(row.get("count", 0)) > 6:
			ai_cap_ok = false
	_check(not (ai_summary as Dictionary).is_empty(), "resolve_quarter devuelve resumen de IA")
	_check(ai_rows > 0, "la IA registra sus reclutamientos en recruit_counts (%d regiones)" % ai_rows)
	_check(ai_cap_ok, "la IA respeta su cupo por región/trimestre (máx observado %d ≤ 6)" % ai_max_count)
	_check_eq(int((mil._cfg("ai", {}) as Dictionary).get("recruit_max_per_region_per_quarter", -1)), 6, "ai.recruit_max_per_region_per_quarter = 6 (cupo R5 calibrado; 4 movería la simulación de 100 años)")
	_metrics["recruit_limit"] = {"player_per_region_per_quarter": 4, "max_per_order": 4, "ai_per_region_per_quarter": 6, "ai_regions_recruited": ai_rows}


# ---------------------------------------------------------------------------
# C4 — conteo real por tipo y sprites
# ---------------------------------------------------------------------------

func _test_battalion_counts_and_sprites() -> void:
	_begin("C4 · conteo real de batallones (ejércitos + guarniciones), soldados y sprites del pack")
	_reset()
	var counts: Dictionary = mil.get_battalion_counts("france")
	_check_eq(int(counts.get("militia_spearman", {}).get("total", 0)), 2, "inicio: 2 milicias (ejército inicial)")
	_check_eq(int(counts.get("militia_spearman", {}).get("garrisons", 0)), 0, "inicio: 0 milicias en guarnición")
	_check_eq(int(counts.get("crossbowmen", {}).get("total", 0)), 1, "inicio: 1 ballesteros")
	mil.recruit("france", NORMANDIA, "militia_spearman", 4)
	var counts2: Dictionary = mil.get_battalion_counts("france")
	_check_eq(int(counts2["militia_spearman"]["armies"]), 2, "tras reclutar: 2 milicias siguen en ejércitos")
	_check_eq(int(counts2["militia_spearman"]["garrisons"]), 4, "tras reclutar: 4 milicias en guarniciones")
	_check_eq(int(counts2["militia_spearman"]["total"]), 6, "conteo real milicias = 6 (2 ejércitos + 4 guarniciones)")
	_check_eq(mil.get_battalion_total("france"), 7, "total de batallones de Francia = 7")
	# soldados de un batallón dañado: hp 67/100 → 134/200
	var damaged: Dictionary = {"unit_id": "militia_spearman", "hp": 67, "hp_max": 100, "morale": 70, "training": 50, "ammo": 0, "ammo_max": 0}
	_check_eq(mil.get_unit_members(damaged), 134, "batallón con hp 67/100 → 134/200 soldados")
	damaged["hp"] = 0
	_check_eq(mil.get_unit_members(damaged), 0, "batallón con hp 0 → 0 soldados")
	damaged["hp"] = 100
	damaged["hp_max"] = 100
	_check_eq(mil.get_unit_members(damaged), 200, "batallón sano (hp 100/100) → 200/200")
	var army_damaged: Dictionary = {"units": [damaged, {"unit_id": "crossbowmen", "hp": 45, "hp_max": 90, "morale": 70}]}
	var s_dam: Dictionary = mil.get_army_soldiers(army_damaged)
	_check_eq(int(s_dam.get("cur", 0)), 300, "ejército dañado: 200 + 100 = 300 soldados actuales")
	_check_eq(int(s_dam.get("max", 0)), 400, "ejército de 2 batallones: máximo 400")
	# sprites: los 17 tipos tienen PNG aprobado del pack (idle 1; si no, march 1).
	var unit_ids: Array = mil.get_unit_ids()
	_check_eq(unit_ids.size(), 17, "units.json: 17 tipos de unidad")
	var sprites_ok: bool = true
	var sprite_missing: Array = []
	for uid_v in unit_ids:
		var uid: String = str(uid_v)
		var path: String = mil.get_unit_sprite_path(uid)
		if path == "" or not FileAccess.file_exists(path) or not path.ends_with("/%s_idle_1.png" % uid):
			sprites_ok = false
			sprite_missing.append(uid)
	_check(sprites_ok, "los 17 tipos tienen sprite del pack (units/<id>/<id>_idle_1.png)%s" % ("" if sprites_ok else " — faltan " + str(sprite_missing)))
	_check_eq(str(mil.get_unit_sprite_path("no_existe")), "", "tipo inexistente → sprite '' (fallback sin generar arte)")
	_check(mil.get_unit_texture("militia_spearman") != null, "la textura de milicia carga en Godot (get_unit_texture)")
	_check(mil.get_unit_texture("longbowman") != null, "la textura de arqueros largos carga en Godot")
	_metrics["counts"] = {"france_militia_total": 6, "france_total": 7, "sprites_ok": sprites_ok}


# ---------------------------------------------------------------------------
# C5 — entrenamiento
# ---------------------------------------------------------------------------

func _test_training() -> void:
	_begin("C5 · entrenar: 40 oro + 1 PG → +8 entrenamiento, +6 moral; mejora poder/daño; 1 uso/batallón/trimestre")
	_reset()
	var gold0: int = state.treasury
	var pg0: int = engine.get_pg_remaining()
	var p0: float = mil.get_army_power(mil.get_army(HOME_ARMY), HOME_REGION, false, "N1")
	var home_ref: Dictionary = _ref(HOME_ARMY)
	var u0: Dictionary = (home_ref["units"] as Array)[0]
	var def_militia: Dictionary = mil.get_unit("militia_spearman")
	_check_eq(mil._unit_training_value(u0, def_militia), 50, "milicia inicial: entrenamiento = base 50")
	_check_close(mil._unit_training_bonus(u0, def_militia), 0.0, 0.00001, "sin entrenar: bonus de poder = 0 (fórmula base intacta)")
	var base_unit: Dictionary = u0.duplicate(true)
	var p_unit_base: float = mil._unit_power(base_unit, HOME_REGION)
	var res: Dictionary = mil.train_unit("france", HOME_ARMY, 0)
	_check(bool(res.get("ok", false)), "train_unit(milicia 0 de army_home_france): OK")
	_check_eq(int(res.get("training_before", -1)), 50, "entrenamiento antes = 50")
	_check_eq(int(res.get("training_after", -1)), 58, "entrenamiento después = 58 (+8)")
	_check_eq(int(res.get("morale_before", -1)), 70, "moral antes = 70")
	_check_eq(int(res.get("morale_after", -1)), 76, "moral después = 76 (+6)")
	_check_close(float(res.get("power_bonus_before", -1.0)), 0.0, 0.00001, "bonus de poder antes = 0")
	_check_close(float(res.get("power_bonus_after", -1.0)), 0.032, 0.00001, "bonus de poder después = (58−50)×0,004 = 0,032 (+3,2 %)")
	_check_eq(int(res.get("gold", 0)), 40, "coste 40 oro")
	_check_eq(int(res.get("pg_cost", 0)), 1, "coste 1 PG")
	_check_eq(state.treasury, gold0 - 40, "tesoro 8000 → 7960")
	_check_eq(engine.get_pg_remaining(), pg0 - 1, "PG 38 → 37")
	_check_eq(int(u0.get("training", 0)), 58, "el batallón guarda training = 58")
	_check_eq(int(u0.get("morale", 0)), 76, "el batallón guarda morale = 76")
	_check(engine.is_order_used("military_train:%s:0" % HOME_ARMY), "orden military_train:<army>:0 marcada")
	var p_unit_after: float = mil._unit_power(u0, HOME_REGION)
	_check(p_unit_after > p_unit_base, "el poder del batallón entrenado sube (%.4f → %.4f)" % [p_unit_base, p_unit_after])
	# El entrenamiento sube training (+3,2 % de bonus) y moral 70→76 (factor de
	# moral 0,85→0,88), así que el ratio conjunto = 1,032 × (0,88/0,85) = 1,06842.
	var morale_ratio: float = (0.5 + 76.0 * 0.005) / (0.5 + 70.0 * 0.005)
	var expected_ratio: float = 1.032 * morale_ratio
	_check_close(p_unit_after / p_unit_base, expected_ratio, 0.0005, "ratio de poder del batallón = 1,032 × (0,88/0,85) = 1,0684 (+6,8 %)")
	# Aislar el efecto del entrenamiento (misma moral 70): 58 vs 50 → ×1,032.
	var only_training: Dictionary = base_unit.duplicate(true)
	only_training["training"] = 58
	_check_close(mil._unit_power(only_training, HOME_REGION) / p_unit_base, 1.032, 0.0005, "solo entrenamiento (50→58, moral 70): ratio de poder = 1,032 (+3,2 %)")
	var p1: float = mil.get_army_power(mil.get_army(HOME_ARMY), HOME_REGION, false, "N1")
	_check(p1 > p0, "el poder del ejército sube tras entrenar (%.2f → %.2f)" % [p0, p1])
	var delta_expected: float = p_unit_base * (expected_ratio - 1.0) * mil._commander_factor_for_group("france", HOME_ARMY)
	_check_close(p1 - p0, delta_expected, 0.02, "incremento del poder del ejército = contribución del batallón × bonus (≈%.2f)" % delta_expected)
	# 1 uso por batallón y trimestre
	var gold1: int = state.treasury
	var res2: Dictionary = mil.train_unit("france", HOME_ARMY, 0)
	_check_eq(str(res2.get("reason", "")), "already_trained", "2.º entrenamiento del mismo batallón en el trimestre → already_trained")
	_check_eq(state.treasury, gold1, "el rechazo already_trained no gasta oro")
	_check_eq(engine.get_pg_remaining(), pg0 - 1, "el rechazo already_trained no gasta PG")
	# otro batallón sí puede entrenarse
	var res3: Dictionary = mil.train_unit("france", HOME_ARMY, 1)
	_check(bool(res3.get("ok", false)), "otro batallón del mismo ejército se puede entrenar en el trimestre")
	_check_eq(state.treasury, gold0 - 80, "2 entrenamientos = 80 oro (8000 → 7920)")
	var res4: Dictionary = mil.train_unit("france", HOME_ARMY, 2)
	_check(bool(res4.get("ok", false)), "el ballesteros también se entrena (+8 entr., +6 moral)")
	_check_eq(int(res4.get("training_after", 0)), 70, "ballesteros: 62 → 70 de entrenamiento")

	# Topes: 100 de entrenamiento y bonus máx +20 %.
	_reset()
	var home_ref2: Dictionary = _ref(HOME_ARMY)
	var ut: Dictionary = (home_ref2["units"] as Array)[0]
	ut["training"] = 98
	var rt: Dictionary = mil.train_unit("france", HOME_ARMY, 0)
	_check_eq(int(rt.get("training_after", 0)), 100, "entrenamiento topado en 100 (98+8 → 100)")
	_check_close(float(rt.get("power_bonus_after", 0.0)), 0.20, 0.00001, "bonus topado en +20 % con entrenamiento 100")
	# Equivale a un trimestre nuevo (se limpia la marca de orden usada): con el
	# entrenamiento ya al máximo, train_unit rechaza con training_max sin gastar.
	state.used_orders.erase("military_train:%s:0" % HOME_ARMY)
	var gold_max: int = state.treasury
	var rt2: Dictionary = mil.train_unit("france", HOME_ARMY, 0)
	_check_eq(str(rt2.get("reason", "")), "training_max", "con entrenamiento al máximo → training_max (no gasta)")
	_check_eq(state.treasury, gold_max, "training_max no gasta oro")
	_check_eq(mil._unit_training_bonus({"training": 100}, def_militia), 0.2, "bonus(100) = 0,2")
	_check_close(mil._unit_training_bonus({"training": 54}, def_militia), 0.016, 0.00001, "bonus(54) = 0,016")

	# Gating: oro, PG, ejército/unidad inválidos
	_reset()
	state.treasury = 10
	var rg: Dictionary = mil.train_unit("france", HOME_ARMY, 0)
	_check_eq(str(rg.get("reason", "")), "insufficient_gold", "sin oro → insufficient_gold")
	_check_eq(state.treasury, 10, "rechazo insufficient_gold no gasta oro")
	_reset()
	state.pg_spent = engine.get_pg_max()
	var rpg: Dictionary = mil.train_unit("france", HOME_ARMY, 0)
	_check_eq(str(rpg.get("reason", "")), "insufficient_pg", "sin PG → insufficient_pg")
	_check_eq(_ref(HOME_ARMY)["units"][0]["training"], 50, "rechazo insufficient_pg no entrena")
	state.pg_spent = 0
	var ra: Dictionary = mil.train_unit("france", "army_99", 0)
	_check_eq(str(ra.get("reason", "")), "invalid_army", "ejército inexistente → invalid_army")
	var ru: Dictionary = mil.train_unit("france", HOME_ARMY, 9)
	_check_eq(str(ru.get("reason", "")), "invalid_unit", "índice de batallón inválido → invalid_unit")
	var rf: Dictionary = mil.train_unit("england", HOME_ARMY, 0)
	_check_eq(str(rf.get("reason", "")), "invalid_faction", "facción ajena → invalid_faction")
	_metrics["training"] = {"p_unit_base": p_unit_base, "p_unit_after": p_unit_after, "ratio": p_unit_after / p_unit_base, "army_power_before": p0, "army_power_after": p1, "delta_expected": delta_expected}


# ---------------------------------------------------------------------------
# C6 — flechas: penalización ×0,5 y armería
# ---------------------------------------------------------------------------

func _test_ammo_penalty_and_armory() -> void:
	_begin("C6 · arqueros sin flechas ×0,5; armería +20 flechas/25 oro; sin flechas no se compra a no-arqueros")
	_reset()
	var cross_def: Dictionary = mil.get_unit("crossbowmen")
	var militia_def: Dictionary = mil.get_unit("militia_spearman")
	var home_ref: Dictionary = _ref(HOME_ARMY)
	var cross: Dictionary = (home_ref["units"] as Array)[2]
	var mil_unit: Dictionary = (home_ref["units"] as Array)[0]
	_check_eq(int(cross.get("ammo", -1)), 40, "ballesteros inicial: 40 flechas")
	_check_eq(int(cross.get("ammo_max", -1)), 100, "ballesteros inicial: tope 100")
	_check_eq(mil._unit_ammo_value(mil_unit, militia_def), 0, "milicia (melee): sin flechas (0)")
	_check_eq(mil._unit_ammo_max(militia_def), 0, "milicia: ammo_max 0")
	var full_unit: Dictionary = cross.duplicate(true)
	full_unit["ammo"] = 40
	full_unit["training"] = 50
	var zero_unit: Dictionary = full_unit.duplicate(true)
	zero_unit["ammo"] = 0
	var p_full: float = mil._unit_power(full_unit, HOME_REGION)
	var p_zero: float = mil._unit_power(zero_unit, HOME_REGION)
	_check_close(p_zero, p_full * 0.5, 0.00001, "ballesteros con 0 flechas: poder = ×0,5 exacto (%.4f → %.4f)" % [p_full, p_zero])
	# la penalización se refleja en el poder del ejército
	var p_army_full: float = mil.get_army_power(mil.get_army(HOME_ARMY), HOME_REGION, false, "N1")
	cross["ammo"] = 0
	var p_army_zero: float = mil.get_army_power(mil.get_army(HOME_ARMY), HOME_REGION, false, "N1")
	_check(p_army_zero < p_army_full, "ejército con ballesteros sin flechas: poder baja (%.2f → %.2f)" % [p_army_full, p_army_zero])
	# carne/melee no se ve afectada
	mil_unit["ammo"] = 0
	_check_close(mil._unit_power(mil_unit, HOME_REGION), mil._unit_power(full_unit.duplicate(true).merged({"unit_id": "militia_spearman", "ammo": 0, "training": 50, "hp": 100, "hp_max": 100, "morale": 70}, true), HOME_REGION), 0.00001, "unidades melee no se penalizan por ammo 0")
	# armería: compra repone y elimina la penalización
	var gold0: int = state.treasury
	var buy: Dictionary = mil.buy_ammo("france", HOME_ARMY, 2)
	_check(bool(buy.get("ok", false)), "buy_ammo(ballesteros con 0 flechas): OK")
	_check_eq(int(buy.get("ammo_before", -1)), 0, "flechas antes = 0")
	_check_eq(int(buy.get("ammo_after", -1)), 20, "flechas después = 20 (+20)")
	_check_eq(int(buy.get("ammo_max", -1)), 100, "tope 100")
	_check_eq(int(buy.get("gold", 0)), 25, "coste 25 oro")
	_check_eq(state.treasury, gold0 - 25, "tesoro 8000 → 7975")
	_check_eq(int(cross.get("ammo", -1)), 20, "el batallón guarda ammo = 20")
	var p_army_restored: float = mil.get_army_power(mil.get_army(HOME_ARMY), HOME_REGION, false, "N1")
	_check_close(p_army_restored, p_army_full, 0.00001, "con flechas repuestas (20>0) el poder vuelve al 100 %% (%.2f)" % p_army_restored)
	# comprar hasta el tope
	var gold1: int = state.treasury
	var buy4: Dictionary = mil.buy_ammo("france", HOME_ARMY, 2, 4)
	_check(bool(buy4.get("ok", false)), "buy_ammo 4 cestas (20 → 100): OK")
	_check_eq(int(buy4.get("ammo_after", -1)), 100, "tope de flechas = 100")
	_check_eq(state.treasury, gold1 - 100, "4 cestas = 100 oro")
	var buyfull: Dictionary = mil.buy_ammo("france", HOME_ARMY, 2)
	_check_eq(str(buyfull.get("reason", "")), "ammo_full", "con 100/100 → ammo_full")
	_check_eq(state.treasury, gold1 - 100, "ammo_full no gasta oro")
	# no-arqueros no compran flechas
	var gold2: int = state.treasury
	var buy_melee: Dictionary = mil.buy_ammo("france", HOME_ARMY, 0)
	_check_eq(str(buy_melee.get("reason", "")), "not_ranged", "milicia (melee) → not_ranged")
	_check_eq(state.treasury, gold2, "not_ranged no gasta oro")
	# gating restante
	var buy_bad_unit: Dictionary = mil.buy_ammo("france", HOME_ARMY, 9)
	_check_eq(str(buy_bad_unit.get("reason", "")), "invalid_unit", "índice inválido → invalid_unit")
	var buy_bad_army: Dictionary = mil.buy_ammo("france", "army_99", 0)
	_check_eq(str(buy_bad_army.get("reason", "")), "invalid_army", "ejército inválido → invalid_army")
	var buy_packs0: Dictionary = mil.buy_ammo("france", HOME_ARMY, 2, 0)
	_check_eq(str(buy_packs0.get("reason", "")), "invalid_quantity", "packs 0 → invalid_quantity")
	cross["ammo"] = 0
	state.treasury = 10
	var buy_nogold: Dictionary = mil.buy_ammo("france", HOME_ARMY, 2)
	_check_eq(str(buy_nogold.get("reason", "")), "insufficient_gold", "sin oro → insufficient_gold")
	_check_eq(state.treasury, 10, "rechazo insufficient_gold no gasta oro")
	# compatibilidad: ammo ausente/-1 = 40 por defecto
	var legacy: Dictionary = {"unit_id": "longbowman", "hp": 90, "hp_max": 90, "morale": 70}
	_check_eq(mil._unit_ammo_value(legacy, mil.get_unit("longbowman")), 40, "instancia sin ammo (save viejo): default 40")
	legacy["ammo"] = -1
	_check_eq(mil._unit_ammo_value(legacy, mil.get_unit("longbowman")), 40, "ammo = -1 (normalización): default 40")
	legacy["ammo"] = 999
	_check_eq(mil._unit_ammo_value(legacy, mil.get_unit("longbowman")), 100, "ammo fuera de rango: se limita a 100")
	_metrics["ammo"] = {"unit_power_full": p_full, "unit_power_zero": p_zero, "ratio_zero": p_zero / p_full, "army_power_full": p_army_full, "army_power_zero": p_army_zero, "army_power_restored": p_army_restored}


# ---------------------------------------------------------------------------
# C7 — consumo de flechas en N1/N2
# ---------------------------------------------------------------------------

func _test_field_battle_ammo() -> void:
	_begin("C7 · N1/N2: los batallones de proyectiles consumen 20 flechas por batalla y sin flechas pegan ×0,5")
	_reset()
	var sp: Dictionary = mil.spawn_army("france", NORMANDIA, ["longbowman"])
	_check(bool(sp.get("ok", false)), "fixture: ejército con 1 arquero largo en Normandía")
	var aid: String = str(sp.get("army_id", ""))
	var army: Dictionary = mil.get_army(aid)
	_check_eq(int((army.get("units", []) as Array)[0].get("ammo", -1)), 40, "arquero largo arranca con 40 flechas")
	var est_full: Dictionary = mil.get_attack_estimate("france", "region_inglaterra_sur", [aid])
	var p_full: float = float(est_full.get("attacker_power", 0.0))
	# sin flechas, el poder de ataque cae a la mitad
	var ref: Dictionary = _ref(aid)
	ref["units"][0]["ammo"] = 0
	var est_zero: Dictionary = mil.get_attack_estimate("france", "region_inglaterra_sur", [aid])
	var p_zero: float = float(est_zero.get("attacker_power", 0.0))
	_check_close(p_zero, p_full * 0.5, 0.02, "estimación de ataque sin flechas = ×0,5 (%.2f → %.2f)" % [p_full, p_zero])
	# ataque N1 real con flechas: consume 20 (40 → 20)
	ref["units"][0]["ammo"] = 40
	var atk: Dictionary = mil.attack_region("france", "region_inglaterra_sur", [aid])
	_check(bool(atk.get("ok", false)), "ataque N1 a Sur de Inglaterra (sin defensores): OK")
	var rep: Dictionary = atk.get("result", {})
	_check(bool(rep.get("attacker_won", false)), "N1 sin defensores: gana el atacante")
	var survivors: Array = mil.get_army(aid).get("units", [])
	_check_eq(survivors.size(), 1, "el ejército atacante conserva su batallón")
	_check_eq(int((survivors[0] as Dictionary).get("ammo", -1)), 20, "N1 consume 20 flechas (40 → 20)")
	# N1 con 0 flechas: consume hasta 0 y no baja de 0
	_reset()
	var sp0: Dictionary = mil.spawn_army("france", NORMANDIA, ["crossbowmen"])
	var aid0: String = str(sp0.get("army_id", ""))
	_ref(aid0)["units"][0]["ammo"] = 0
	mil.attack_region("france", "region_inglaterra_sur", [aid0])
	var after0: Array = mil.get_army(aid0).get("units", [])
	_check(int((after0[0] as Dictionary).get("ammo", -1)) == 0, "N1 sin flechas: ammo permanece en 0 (no negativo)")
	_check(str(state.get_region("region_inglaterra_sur").get("faction", "")) == "france", "N1 sin flechas: el atacante igualmente vence a un defensor inexistente")
	_metrics["field_ammo"] = {"attacker_power_full": p_full, "attacker_power_zero": p_zero, "ratio": p_zero / p_full, "ammo_after_n1": 20}


# ---------------------------------------------------------------------------
# C8 — N3: volea consume 5 flechas, sin flechas ×0,5 y entrenamiento +daño
# ---------------------------------------------------------------------------

func _test_n3_ammo_and_training() -> void:
	_begin("C8 · N3: volea −5 flechas; sin flechas daño ×0,5; entrenamiento +16 % daño con 90 (base 50)")
	_reset()
	var sp_a: Dictionary = mil.spawn_army("france", NORMANDIA, ["crossbowmen"])
	var sp_d: Dictionary = mil.spawn_army("england", "region_inglaterra_sur", ["militia_spearman"])
	var aid: String = str(sp_a.get("army_id", ""))
	_check(bool(sp_a.get("ok", false)) and bool(sp_d.get("ok", false)), "fixture N3: ballesteros atacante vs milicia defensora")
	var atk_res: Dictionary = mil.attack_region("france", "region_inglaterra_sur", [aid])
	_check_eq(str(atk_res.get("battle_type", "")), "N3", "el ataque con ejército defensor se resuelve como N3")
	_check(bool(atk_res.get("pending", false)), "batalla N3 pendiente")
	var battle: Dictionary = state.military.get("battle", {})
	_check(not battle.is_empty(), "state.military.battle contiene la batalla activa")
	var atk_unit: Dictionary = {}
	var def_unit: Dictionary = {}
	for uv in (battle.get("units", []) as Array):
		if typeof(uv) != TYPE_DICTIONARY:
			continue
		var u: Dictionary = uv
		if str(u.get("side", "")) == "attacker" and str(u.get("unit_id", "")) == "crossbowmen":
			atk_unit = u
		elif str(u.get("side", "")) == "defender":
			def_unit = u
	_check(not atk_unit.is_empty() and not def_unit.is_empty(), "unidades localizadas en la batalla (atacante ballesteros, defensora milicia)")
	_check_eq(int(atk_unit.get("training", -1)), 62, "ballesteros en batalla: training 62 (base del tipo)")
	_check_eq(int(atk_unit.get("training_base", -1)), 62, "ballesteros en batalla: training_base 62")
	_check_eq(int(atk_unit.get("ammo", -1)), 40, "ballesteros en batalla: ammo 40")
	var def_snap: Dictionary = def_unit.duplicate(true)
	# (a) entrenamiento base, con flechas
	engine._reset_rng(4242)
	var r_base: Dictionary = mil._tactical_attack(battle, atk_unit, def_unit, {"ranged": true, "phase_t": 0.0})
	var dmg_base: int = int(r_base.get("damage", 0))
	_check(dmg_base > 0, "volea con flechas: daño > 0 (%d)" % dmg_base)
	_check_eq(int(atk_unit.get("ammo", -1)), 35, "volea N3 consume 5 flechas (40 → 35)")
	var trained_ok: bool = false
	for e in (battle.get("events", []) as Array):
		if typeof(e) == TYPE_DICTIONARY and str((e as Dictionary).get("type", "")) == "hit":
			var hit: Dictionary = e
			if int(hit.get("ammo_before", -1)) == 40 and int(hit.get("ammo_after", -1)) == 35 and not bool(hit.get("no_ammo", true)):
				trained_ok = true
	_check(trained_ok, "evento hit registra ammo_before=40, ammo_after=35, no_ammo=false")
	# (b) entrenado a 90 (base 62 → +28 × 0,004 = +11,2 %): daño sube
	atk_unit["ammo"] = 40
	atk_unit["training"] = 90
	engine._reset_rng(4242)
	for k in def_snap.keys():
		def_unit[k] = def_snap[k]
	var r_tr: Dictionary = mil._tactical_attack(battle, atk_unit, def_unit, {"ranged": true, "phase_t": 0.0})
	var dmg_tr: int = int(r_tr.get("damage", 0))
	_check(dmg_tr > dmg_base, "entrenamiento 90 mejora el daño N3 (%d → %d)" % [dmg_base, dmg_tr])
	_check_close(float(dmg_tr) / float(maxi(1, dmg_base)), 1.112, 0.035, "ratio de daño con entrenamiento 90 = 1 + 28×0,004 = 1,112 (±0,035 por redondeo)")
	# (c) sin flechas: ×0,5 con el mismo RNG y la misma base
	atk_unit["ammo"] = 0
	atk_unit["training"] = 62
	engine._reset_rng(4242)
	for k in def_snap.keys():
		def_unit[k] = def_snap[k]
	var r_no: Dictionary = mil._tactical_attack(battle, atk_unit, def_unit, {"ranged": true, "phase_t": 0.0})
	var dmg_no: int = int(r_no.get("damage", 0))
	_check(dmg_no < dmg_base, "sin flechas el daño N3 baja (%d → %d)" % [dmg_base, dmg_no])
	_check_close(float(dmg_no) / float(maxi(1, dmg_base)), 0.5, 0.035, "sin flechas: daño N3 ×0,5 (±0,035 por redondeo)")
	_check_eq(int(atk_unit.get("ammo", -1)), 0, "sin flechas: ammo sigue en 0")
	var no_ammo_event: bool = false
	for e2 in (battle.get("events", []) as Array):
		if typeof(e2) == TYPE_DICTIONARY and str((e2 as Dictionary).get("type", "")) == "hit":
			var hit2: Dictionary = e2
			if bool(hit2.get("no_ammo", false)):
				no_ammo_event = true
	_check(no_ammo_event, "evento hit marca no_ammo=true cuando el batallón dispara sin flechas")
	# (d) melee de no-arqueros no consume flechas ni se penaliza
	_reset()
	var sp_m: Dictionary = mil.spawn_army("france", NORMANDIA, ["militia_spearman"])
	var sp_e: Dictionary = mil.spawn_army("england", "region_inglaterra_sur", ["militia_spearman"])
	mil.attack_region("france", "region_inglaterra_sur", [str(sp_m.get("army_id", ""))])
	var battle2: Dictionary = state.military.get("battle", {})
	var mu: Dictionary = {}
	var du: Dictionary = {}
	for uv2 in (battle2.get("units", []) as Array):
		if typeof(uv2) == TYPE_DICTIONARY:
			if str((uv2 as Dictionary).get("side", "")) == "attacker":
				mu = uv2
			else:
				du = uv2
	_check(not mu.is_empty() and int(mu.get("ammo", -1)) == 0, "milicia en batalla: ammo 0 (no usa flechas)")
	_check(not du.is_empty(), "defensora localizada en batalla N3 de melee")
	engine._reset_rng(4242)
	var r_melee: Dictionary = mil._tactical_attack(battle2, mu, du, {"phase_t": 0.0})
	_check(int(r_melee.get("damage", 0)) > 0, "ataque melee de milicia: daño > 0")
	_check(int(mu.get("ammo", -1)) == 0, "melee no altera ammo")
	_metrics["n3"] = {"damage_base": dmg_base, "damage_trained_90": dmg_tr, "damage_no_ammo": dmg_no, "training_ratio": float(dmg_tr) / float(maxi(1, dmg_base)), "no_ammo_ratio": float(dmg_no) / float(maxi(1, dmg_base))}


# ---------------------------------------------------------------------------
# C9 — persistencia: roundtrip v6 con ejércitos iniciales, entrenamiento, flechas y contadores
# ---------------------------------------------------------------------------

func _test_save_roundtrip() -> void:
	_begin("C9 · save v6: roundtrip de ejército inicial, entrenamiento, flechas y recruit_counts")
	save.clear_all_saves()
	_reset()
	mil.recruit("france", NORMANDIA, "militia_spearman", 4)
	var f: Dictionary = mil.form_army("france", NORMANDIA)
	_check_eq(str(f.get("army_id", "")), "army_1", "fixture: army_1 formado con 4 milicias")
	var tr: Dictionary = mil.train_unit("france", HOME_ARMY, 0)
	_check(bool(tr.get("ok", false)), "fixture: milicia 0 del ejército inicial entrenada")
	var buy: Dictionary = mil.buy_ammo("france", HOME_ARMY, 2)
	_check(bool(buy.get("ok", false)), "fixture: +20 flechas al ballesteros del ejército inicial")
	_ref("army_1")["units"][0]["ammo"] = 7
	_ref("army_1")["units"][0]["training"] = 90
	var hash_before: String = state.canonical_hash()
	_check(bool(save.save_game("r7_military")), "guardar partida en slot r7_military")
	var header: Dictionary = save._read_header("r7_military")
	_check_eq(int(header.get("version", -1)), 6, "cabecera del save = versión 6 (R7)")
	_reset(999)
	_check_eq(mil.get_recruit_used("france", NORMANDIA), 0, "reset a otra partida limpia (contador 0)")
	_check(bool(save.load_game("r7_military")), "cargar save r7_military")
	_check_eq(state.canonical_hash(), hash_before, "roundtrip: hash canónico idéntico")
	_check_eq(mil.get_armies("france").size(), 2, "roundtrip: 2 ejércitos (inicial + army_1)")
	var home: Dictionary = mil.get_army(HOME_ARMY)
	_check(not home.is_empty(), "roundtrip: army_home_france restaurado")
	_check_eq(str(home.get("region", "")), HOME_REGION, "roundtrip: ejército inicial en la capital")
	var hu: Array = home.get("units", [])
	_check_eq(int((hu[0] as Dictionary).get("training", -1)), 58, "roundtrip: training 58 de la milicia entrenada")
	_check_eq(int((hu[0] as Dictionary).get("morale", -1)), 76, "roundtrip: moral 76 de la milicia entrenada")
	_check_eq(int((hu[2] as Dictionary).get("ammo", -1)), 60, "roundtrip: ammo 60 del ballesteros (40+20)")
	var a1: Dictionary = mil.get_army("army_1")
	var a1u: Array = a1.get("units", [])
	_check_eq(a1u.size(), 4, "roundtrip: army_1 conserva 4 batallones")
	_check_eq(int((a1u[0] as Dictionary).get("ammo", -1)), 7, "roundtrip: ammo 7 de army_1[0]")
	_check_eq(int((a1u[0] as Dictionary).get("training", -1)), 90, "roundtrip: training 90 de army_1[0]")
	_check_eq(mil.get_recruit_used("france", NORMANDIA), 4, "roundtrip: recruit_counts de Normandía = 4")
	var r5: Dictionary = mil.recruit("france", NORMANDIA, "militia_spearman", 1)
	_check_eq(str(r5.get("reason", "")), "recruit_limit", "tras cargar, el 5.º de Normandía sigue rechazado (contador persistido)")
	_check_eq(int(mil.get_army_soldiers(a1).get("max", 0)), 800, "roundtrip: 4 batallones = 800/800 soldados máximos")
	engine.end_turn()
	_check_eq(mil.get_recruit_used("france", NORMANDIA), 0, "tras cargar y cerrar trimestre, el contador se reinicia")
	var nx: Dictionary = mil.recruit("france", NORMANDIA, "militia_spearman", 1)
	_check(bool(nx.get("ok", false)), "tras cargar, se puede reclutar de nuevo en el trimestre siguiente")
	save.delete_save("r7_military")
	_metrics["roundtrip"] = {"hash": hash_before.substr(0, 16), "home_training": 58, "home_morale": 76, "home_ammo": 60, "army1_ammo": 7, "army1_training": 90, "recruit_used": 4}


# ---------------------------------------------------------------------------
# C10 — normalización de saves anteriores (campos nuevos con defaults)
# ---------------------------------------------------------------------------

func _test_legacy_normalization() -> void:
	_begin("C10 · normalización: save sin initial_armies_seeded/recruit_counts/training/ammo recibe defaults sin resembrar")
	_reset()
	mil.recruit("france", NORMANDIA, "militia_spearman", 2)
	var snap: Dictionary = state.to_dict()
	var mil_snap: Dictionary = snap.get("military", {})
	mil_snap.erase("initial_armies_seeded")
	mil_snap.erase("recruit_counts")
	# Simula un save R6: la orden de reclutamiento usaba el formato antiguo
	# "military_recruit:<region>" (sin sufijo secuencial y sin recruit_counts).
	snap["used_orders"] = {"military_recruit:" + NORMANDIA: true}
	snap["order_log"] = [{"id": "military_recruit:" + NORMANDIA, "label": "Reclutar tropas · Normandía", "pg_cost": 1}]
	var armies_v: Variant = mil_snap.get("armies", [])
	if typeof(armies_v) == TYPE_ARRAY:
		for av in (armies_v as Array):
			if typeof(av) == TYPE_DICTIONARY:
				for uv in ((av as Dictionary).get("units", []) as Array):
					if typeof(uv) == TYPE_DICTIONARY:
						(uv as Dictionary).erase("training")
						(uv as Dictionary).erase("ammo")
						(uv as Dictionary).erase("ammo_max")
	# unidad dañada para comprobar soldados (50/100 → 100/200) y arqueros sin campo ammo
	var home_units: Array = (mil_snap["armies"] as Array)[0]["units"]
	(home_units[0] as Dictionary)["hp"] = 50
	(home_units[0] as Dictionary)["hp_max"] = 100
	var payload: Dictionary = {"header": {"version": 6, "seed": state.seed, "player_faction": "france", "year": state.year, "quarter": state.quarter}, "state": snap}
	var fa: FileAccess = FileAccess.open(save.get_save_path("r7_legacy"), FileAccess.WRITE)
	_check(fa != null, "puede escribirse el fixture legacy (sin campos R7)")
	if fa != null:
		fa.store_string(JSON.stringify(payload))
		fa.close()
	_check(bool(save.load_game("r7_legacy")), "carga el save legacy sin campos R7")
	_check(bool(state.military.get("initial_armies_seeded", false)), "legacy: initial_armies_seeded default = true (no resiembra)")
	_check_eq(mil.get_armies("france").size(), 1, "legacy: no se añade un ejército inicial extra al cargar")
	_check_eq(int(mil.get_army(HOME_ARMY).get("units", []).size()), 3, "legacy: el ejército existente conserva sus 3 batallones")
	_check(typeof(state.military.get("recruit_counts")) == TYPE_DICTIONARY, "legacy: recruit_counts normalizado a diccionario")
	_check_eq(mil.get_recruit_used("france", NORMANDIA), 3, "legacy: orden antigua 'military_recruit:<region>' cuenta como 3 batallones (tope antiguo max_per_order)")
	_check_eq(mil.get_recruit_remaining("france", NORMANDIA), 1, "legacy: quedan 1 plaza en Normandía este trimestre")
	_check_eq(mil.get_recruit_used("france", "region_borgona"), 0, "legacy: provincia sin orden antigua → contador 0")
	var lu: Dictionary = (_ref(HOME_ARMY)["units"] as Array)[0]
	_check_eq(int(lu.get("training", 0)), -1, "legacy: training normalizado a -1 (no especificado)")
	_check_eq(int(lu.get("ammo", 0)), -1, "legacy: ammo normalizado a -1 (no especificado)")
	_check_eq(mil._unit_training_value(lu, mil.get_unit("militia_spearman")), 50, "legacy: training resuelto a la base del tipo (50)")
	_check_close(mil._unit_training_bonus(lu, mil.get_unit("militia_spearman")), 0.0, 0.00001, "legacy: sin bonus de entrenamiento (base)")
	var cross_legacy: Dictionary = (_ref(HOME_ARMY)["units"] as Array)[2]
	_check_eq(mil._unit_ammo_value(cross_legacy, mil.get_unit("crossbowmen")), 40, "legacy: ballesteros sin ammo → default 40 (sin penalización)")
	_check_eq(mil.get_unit_members(lu), 100, "legacy: batallón dañado hp 50/100 → 100/200 soldados")
	_check_eq(mil._unit_ammo_value(cross_legacy, mil.get_unit("crossbowmen")), 40, "legacy: arqueros no penalizados tras cargar")
	var rec_over: Dictionary = mil.recruit("france", NORMANDIA, "militia_spearman", 2)
	_check_eq(str(rec_over.get("reason", "")), "recruit_limit", "legacy: 3 migrados + lote de 2 → recruit_limit (no supera 4)")
	var rec_ok: Dictionary = mil.recruit("france", NORMANDIA, "militia_spearman", 1)
	_check(bool(rec_ok.get("ok", false)), "legacy: cabe 1 batallón más (3+1=4) → OK")
	_check_eq(mil.get_recruit_used("france", NORMANDIA), 4, "legacy: contador = 4 tras reclutar (tope 4/trimestre)")
	var rec5: Dictionary = mil.recruit("france", NORMANDIA, "militia_spearman", 1)
	_check_eq(str(rec5.get("reason", "")), "recruit_limit", "legacy: 5.º → recruit_limit")
	save.delete_save("r7_legacy")


# ---------------------------------------------------------------------------
# C11 — códigos de error nuevos
# ---------------------------------------------------------------------------

func _test_error_texts() -> void:
	_begin("C11 · textos de error R7 (recruit_limit, already_trained, training_max, ammo_full, not_ranged)")
	_check(mil.error_text("recruit_limit").contains("4 batallones") and mil.error_text("recruit_limit").contains("trimestre"), "error_text(recruit_limit) explica el tope de 4 por provincia/trimestre")
	_check(mil.error_text("already_trained").contains("trimestre"), "error_text(already_trained) indica el uso por trimestre")
	_check(mil.error_text("training_max").contains("máximo"), "error_text(training_max) indica entrenamiento máximo")
	_check(mil.error_text("ammo_full").contains("munición"), "error_text(ammo_full) indica munición completa")
	_check(mil.error_text("not_ranged").contains("flechas"), "error_text(not_ranged) indica que el batallón no usa flechas")
	_check(mil.error_text("order_used") != "errors.order_used" and mil.error_text("order_used") != mil.error_text("recruit_limit"), "mensajes existentes de es.json siguen funcionando (order_used)")
	_check_eq(str(mil.error_text("codigo_inexistente_xyz")), str(mil.error_text("invalid_argument")), "código desconocido cae a invalid_argument")
