extends Node
## R7 §4 — QA headless de la asignación de población por actividad económica.
##
## Uso (headless, autoloads reales):
##   Godot --headless --path . res://tests/r7/r7_population_test.tscn
##   (o vía wrapper: run_godot.py --mode headless --log ... '--arg=res://tests/r7/r7_population_test.tscn')
##
## Verifica:
##  1) Datos/schema: `economy.json.population` (3 actividades, defaults por
##     oficio, normalización) válido contra economy.schema.json.
##  2) Defaults por región: 100 % en el oficio histórico derivado del terreno
##     (plains/coast→agricultura, forest/mountain→artesanía, city→comercio);
##     los getters no escriben estado (hash/roundtrip intactos).
##  3) Normalización: 0..100, suma 100, mayor resto, entradas parciales,
##     negativas, >100, ceros, floats, claves desconocidas, determinismo.
##  4) Producción con defaults IDÉNTICA a R2–R6 (Isla de Francia, Normandía,
##     Borgoña) y 100 % agricultura vs 100 % comercio vs 100 % artesanía con
##     rendimientos medibles y distintos por región (bienes y oro).
##  5) `_produce_faction`/`resolve_quarter`: el reparto altera el boletín real
##     del trimestre (Δ grano y Δ oro de Normandía al pasarla a comercio).
##  6) Vista previa (antes/después) sin mutar estado.
##  7) Save v6: roundtrip con repartos personalizados (hash canónico idéntico).
##  8) Migración v5→v6: save sintético sin `population_assignments` → defaults
##     por región, hash intacto, al guardar cabecera v6; normalización en carga
##     de repartos inválidos (80/80/80 → 34/33/33).
##  9) `assign_craft` (Consejo) equivale a 100 % de ese oficio y conserva los
##     valores exactos de R2.
## 10) Determinismo y contrato estático de la UI (SCREEN_PATHS + botón mercado).
##
## Salida: PASS/FAIL numerados [R7-POP-xxx], resumen PASS/FAIL y
## `docs/qa/evidence/r7/population_test_metrics.json`.

const ECONOMY_PATH := "res://content/tsb/data/economy.json"
const SCHEMA_PATH := "res://content/tsb/schema/economy.schema.json"
const VALIDATOR_PATH := "res://tests/r2/schema_validator.gd"
const EVIDENCE_DIR := "res://docs/qa/evidence/r7/"
const METRICS_PATH := EVIDENCE_DIR + "population_test_metrics.json"
const ACTIVITIES := ["agriculture", "crafts", "commerce"]

var _state: GameState
var _save: SaveManager
var _engine: TurnEngine
var _eco: EconomySystem
var _validator: RefCounted

var _num: int = 0
var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _metrics: Dictionary = {}


func _ready() -> void:
	await get_tree().process_frame
	await _run()


func _emit(ok: bool, name: String, detail: String = "") -> void:
	_num += 1
	if ok:
		_passed += 1
		print("  PASS [R7-POP-%03d] %s" % [_num, name])
	else:
		_failed += 1
		var line: String = "[R7-POP-%03d] %s%s" % [_num, name, (" — " + detail) if detail != "" else ""]
		_failures.append(line)
		print("  FAIL %s" % line)


func _check(condition: bool, name: String, detail: String = "") -> void:
	_emit(condition, name, detail)


func _check_eq(actual: Variant, expected: Variant, name: String) -> void:
	_emit(actual == expected, name, "esperado=%s actual=%s" % [str(expected), str(actual)])


func _section(title: String) -> void:
	print("\n=== R7 POPULATION: %s ===" % title)


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return raw if typeof(raw) == TYPE_DICTIONARY else {}


func _reset(seed_value: int = 1337) -> void:
	_engine.start_new_game("france", seed_value, "principiante")


func _sum(assignment: Dictionary) -> int:
	var total: int = 0
	for a in ACTIVITIES:
		total += int((assignment as Dictionary).get(a, 0))
	return total


func _run() -> void:
	_state = get_node_or_null("/root/State") as GameState
	_save = get_node_or_null("/root/Save") as SaveManager
	_engine = get_node_or_null("/root/Engine") as TurnEngine
	_eco = get_node_or_null("/root/Economy") as EconomySystem
	if _state == null or _save == null or _engine == null or _eco == null:
		print("R7_POPULATION_FATAL: autoloads ausentes")
		get_tree().quit(1)
		return
	var validator_script: Script = load(VALIDATOR_PATH) as Script
	_validator = validator_script.new() if validator_script != null else null
	_save.clear_all_saves()
	_metrics = {
		"phase": "R7",
		"test": "r7_population_test",
		"save_version": SaveManager.SAVE_VERSION,
		"activities": ACTIVITIES.duplicate(),
		"production": {},
		"turn_delta": {},
		"defaults": {},
	}

	_test_data_and_schema()
	_test_defaults()
	_test_normalization()
	_test_production_defaults_and_impact()
	_test_turn_production()
	_test_preview()
	_test_apply_api_and_gating()
	await _test_save_v6_roundtrip()
	await _test_v5_migration()
	await _test_malformed_load_normalization()
	_test_assign_craft_equivalence()
	_test_determinism()
	_test_static_ui_contract()
	_write_metrics()
	_save.clear_all_saves()

	print("\n=== R7 POPULATION SUMMARY ===")
	print("PASS=%d FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		print("R7_POPULATION_FAILURES:")
		for failure in _failures:
			print("  " + failure)
		print("R7_POPULATION_FAILED")
		get_tree().quit(1)
	else:
		print("R7_POPULATION_OK")
		get_tree().quit(0)


# ---------------------------------------------------------------------------
# 1) Datos + schema
# ---------------------------------------------------------------------------

func _test_data_and_schema() -> void:
	_section("C1 · datos economy.json + schema")
	var eco_data: Dictionary = _read_json(ECONOMY_PATH)
	var schema: Dictionary = _read_json(SCHEMA_PATH)
	_check(not eco_data.is_empty(), "economy.json existe y parsea")
	_check(not schema.is_empty(), "economy.schema.json existe y parsea")
	var pop: Variant = eco_data.get("population", null)
	_check(typeof(pop) == TYPE_DICTIONARY, "economy.json tiene bloque population")
	if typeof(pop) != TYPE_DICTIONARY:
		return
	var popd: Dictionary = pop
	_check_eq(popd.get("activities", []), ACTIVITIES, "population.activities = agricultura, artesanía, comercio (3)")
	_check_eq(str(popd.get("default_policy", "")), "historical_craft_100", "política de defaults = 100 % en el oficio histórico")
	_check_eq(str(popd.get("normalization", "")), "largest_remainder", "normalización = mayor resto")
	_check(str(popd.get("note", "")).length() > 80, "population.note documenta la fórmula y el criterio de defaults")
	var dbc: Variant = popd.get("defaults_by_craft", {})
	_check(typeof(dbc) == TYPE_DICTIONARY and (dbc as Dictionary).size() == 3, "defaults_by_craft define los 3 oficios")
	if typeof(dbc) == TYPE_DICTIONARY:
		for craft_id in ACTIVITIES:
			var preset: Variant = (dbc as Dictionary).get(craft_id, null)
			var ok_preset: bool = typeof(preset) == TYPE_DICTIONARY and int((preset as Dictionary).get(craft_id, -1)) == 100 and _sum(preset as Dictionary) == 100
			_check(ok_preset, "default de %s = 100 %% en %s (suma 100)" % [craft_id, craft_id])
	_check_eq(eco_data.get("craft_order", []), ACTIVITIES, "craft_order contiene las 3 actividades del modelo")
	if _validator != null:
		var errs: Array = _validator.call("validate", eco_data, schema)
		_check(errs.is_empty(), "economy.json válido contra economy.schema.json", str(errs[0]) if not errs.is_empty() else "")
		_check((schema.get("properties", {}) as Dictionary).has("population"), "economy.schema.json declara population")
	else:
		_check(false, "validador de schema disponible")
	# Actividades del modelo = oficios con producción real
	_reset(1337)
	_check_eq(_eco.get_population_activity_ids(), ACTIVITIES, "Economy.get_population_activity_ids() = las 3 actividades")
	var all_crafts_have_outputs: bool = true
	for cid in ACTIVITIES:
		var craft: Variant = (eco_data.get("crafts", {}) as Dictionary).get(cid, {})
		if typeof(craft) != TYPE_DICTIONARY or ((craft as Dictionary).get("outputs", []) as Array).is_empty():
			all_crafts_have_outputs = false
	_check(all_crafts_have_outputs, "las 3 actividades tienen outputs y por tanto impacto real en producción")


# ---------------------------------------------------------------------------
# 2) Defaults por región
# ---------------------------------------------------------------------------

func _test_defaults() -> void:
	_section("C2 · defaults por región (100 % oficio histórico) y getters sin efectos")
	_reset(1337)
	_check(not _state.economy.has("population_assignments"), "partida nueva: sin population_assignments (defaults implícitos)")
	_check_eq(_state.regions.size(), 47, "campaña con 47 regiones")
	# Muestras esperadas por terreno (regions.json no trae craft; lo deriva State
	# de default_craft_by_terrain).
	_check_eq(_state.get_region("region_normandia").get("craft", ""), "agriculture", "Normandía (plains) → agriculture")
	_check_eq(_state.get_region("region_borgona").get("craft", ""), "crafts", "Borgoña (forest) → crafts")
	_check_eq(_state.get_region("region_ile_de_france").get("craft", ""), "commerce", "Isla de Francia (city) → commerce")
	_check_eq(_eco.get_population_defaults("region_normandia"), {"agriculture": 100, "crafts": 0, "commerce": 0}, "default de Normandía = 100 % agricultura")
	_check_eq(_eco.get_population_defaults("region_borgona"), {"agriculture": 0, "crafts": 100, "commerce": 0}, "default de Borgoña = 100 % artesanía")
	_check_eq(_eco.get_population_defaults("region_ile_de_france"), {"agriculture": 0, "crafts": 0, "commerce": 100}, "default de Isla de Francia = 100 % comercio")
	var all_defaults_ok: bool = true
	var bad_region: String = ""
	for rid_value in _state.regions.keys():
		var rid: String = str(rid_value)
		var region: Dictionary = _state.get_region(rid)
		var base: String = str(region.get("craft", ""))
		var d: Dictionary = _eco.get_population_defaults(rid)
		var expected: Dictionary = {"agriculture": 0, "crafts": 0, "commerce": 0}
		expected[base] = 100
		if d != expected or _sum(d) != 100:
			all_defaults_ok = false
			bad_region = rid
	_check(all_defaults_ok, "las 47 regiones: default = 100 % en su oficio histórico y suma 100", bad_region)
	var all_assign: Dictionary = _eco.get_all_population_assignments()
	_check_eq(all_assign.size(), 47, "get_all_population_assignments() cubre las 47 regiones")
	var all_effective_ok: bool = true
	for rid_value in all_assign.keys():
		var a: Dictionary = all_assign[rid_value]
		if _sum(a) != 100 or a != _eco.get_population_defaults(str(rid_value)):
			all_effective_ok = false
	_check(all_effective_ok, "reparto efectivo por defecto de cada región = su default (suma 100)")
	_check(not _state.economy.has("population_assignments"), "leer defaults/repartos NO escribe population_assignments en el estado")
	var hash_before: String = _state.canonical_hash()
	_eco.get_population_assignment("region_normandia")
	_eco.get_all_population_assignments()
	_eco.preview_population_assignment("region_normandia", {"agriculture": 0, "crafts": 0, "commerce": 100})
	_check_eq(_state.canonical_hash(), hash_before, "getters y preview dejan el hash canónico intacto")
	_metrics["defaults"] = {
		"count": 47,
		"region_normandia": _eco.get_population_defaults("region_normandia"),
		"region_borgona": _eco.get_population_defaults("region_borgona"),
		"region_ile_de_france": _eco.get_population_defaults("region_ile_de_france"),
	}


# ---------------------------------------------------------------------------
# 3) Normalización
# ---------------------------------------------------------------------------

func _test_normalization() -> void:
	_section("C3 · normalización a enteros 0..100 que suman 100 (mayor resto)")
	_reset(1337)
	_check_eq(_eco.normalize_population_assignment({"agriculture": 50, "crafts": 30, "commerce": 20}, "region_normandia"), {"agriculture": 50, "crafts": 30, "commerce": 20}, "50/30/20 se conserva")
	_check_eq(_eco.normalize_population_assignment({"agriculture": 10, "crafts": 10, "commerce": 10}, "region_normandia"), {"agriculture": 34, "crafts": 33, "commerce": 33}, "10/10/10 → 34/33/33 (mayor resto, empate por orden)")
	_check_eq(_eco.normalize_population_assignment({"agriculture": 1, "crafts": 1, "commerce": 1}, "region_normandia"), {"agriculture": 34, "crafts": 33, "commerce": 33}, "1/1/1 → 34/33/33")
	_check_eq(_eco.normalize_population_assignment({"agriculture": 150, "crafts": 50}, "region_normandia"), {"agriculture": 67, "crafts": 33, "commerce": 0}, "150/50 → recorte 100/50 → 67/33/0")
	_check_eq(_eco.normalize_population_assignment({"agriculture": -10, "crafts": 60, "commerce": 60}, "region_normandia"), {"agriculture": 0, "crafts": 50, "commerce": 50}, "negativo se recorta a 0 → 0/50/50")
	_check_eq(_eco.normalize_population_assignment({"agriculture": 0, "crafts": 0, "commerce": 0}, "region_normandia"), {"agriculture": 100, "crafts": 0, "commerce": 0}, "todo ceros → default de la región (Normandía: 100 agricultura)")
	_check_eq(_eco.normalize_population_assignment({}, "region_ile_de_france"), {"agriculture": 0, "crafts": 0, "commerce": 100}, "dict vacío → default de la región (Isla de Francia: 100 comercio)")
	_check_eq(_eco.normalize_population_assignment({"agriculture": 40}, "region_normandia"), {"agriculture": 100, "crafts": 0, "commerce": 0}, "entrada parcial {agricultura:40} → 100 agricultura")
	_check_eq(_eco.normalize_population_assignment({"agriculture": 33.3, "crafts": 33.3, "commerce": 33.4}, "region_normandia"), {"agriculture": 33, "crafts": 33, "commerce": 34}, "floats 33,3/33,3/33,4 → 33/33/34")
	_check_eq(_eco.normalize_population_assignment({"agriculture": "cuarenta", "crafts": 60, "commerce": 40}, "region_normandia"), {"agriculture": 0, "crafts": 60, "commerce": 40}, "valor no numérico se ignora y se normaliza el resto")
	_check_eq(_eco.normalize_population_assignment({"agriculture": 50, "crafts": 50, "commerce": 0, "mineria": 99}, "region_normandia"), {"agriculture": 50, "crafts": 50, "commerce": 0}, "clave desconocida se ignora")
	_check_eq(_eco.normalize_population_assignment({"agriculture": 70, "crafts": 40, "commerce": 30}, "region_normandia"), {"agriculture": 50, "crafts": 29, "commerce": 21}, "70/40/30 (suma 140) → 50/29/21")
	# Propiedad: cualquier entrada aleatoria determinista produce enteros que suman 100.
	var rng_state: int = 123456789
	var sum_ok: bool = true
	var int_ok: bool = true
	for i in range(60):
		rng_state = (1103515245 * rng_state + 12345) & 0x7fffffff
		var a: int = (rng_state >> 8) % 141 - 20
		rng_state = (1103515245 * rng_state + 12345) & 0x7fffffff
		var b: int = (rng_state >> 8) % 141 - 20
		rng_state = (1103515245 * rng_state + 12345) & 0x7fffffff
		var c: int = (rng_state >> 8) % 141 - 20
		var n: Dictionary = _eco.normalize_population_assignment({"agriculture": a, "crafts": b, "commerce": c}, "region_normandia")
		if _sum(n) != 100:
			sum_ok = false
		for act in ACTIVITIES:
			var v: Variant = n.get(act, null)
			if typeof(v) != TYPE_INT or int(v) < 0 or int(v) > 100:
				int_ok = false
	_check(sum_ok, "60 entradas aleatorias (incl. negativas y >100): la normalización suma siempre 100")
	_check(int_ok, "60 entradas aleatorias: todos los valores son enteros 0..100")
	# Determinismo de la normalización
	var a1: Dictionary = _eco.normalize_population_assignment({"agriculture": 70, "crafts": 40, "commerce": 30}, "region_normandia")
	var a2: Dictionary = _eco.normalize_population_assignment({"agriculture": 70, "crafts": 40, "commerce": 30}, "region_normandia")
	_check_eq(a1, a2, "normalización determinista (misma entrada → mismo reparto)")
	# Sin región: ceros → reparto equitativo determinista 34/33/33
	_check_eq(_eco.normalize_population_assignment({"agriculture": 0, "crafts": 0, "commerce": 0}), {"agriculture": 34, "crafts": 33, "commerce": 33}, "sin región y todo ceros → reparto equitativo 34/33/33")


# ---------------------------------------------------------------------------
# 4) Producción: defaults idénticos a R2–R6 e impacto real
# ---------------------------------------------------------------------------

func _prod_summary(prod: Dictionary) -> Dictionary:
	return {"goods": (prod.get("goods", {}) as Dictionary).duplicate(true), "gold": int(prod.get("gold", 0)), "craft": str(prod.get("craft", ""))}


func _test_production_defaults_and_impact() -> void:
	_section("C4 · producción: defaults = R2–R6 y 100 % agricultura vs 100 % comercio vs 100 % artesanía")
	_reset(1337)
	# Valores exactos de R2 con el reparto por defecto (100 % oficio histórico).
	var norm_default: Dictionary = _eco.get_region_production("region_normandia")
	var idf_default: Dictionary = _eco.get_region_production("region_ile_de_france")
	var bor_default: Dictionary = _eco.get_region_production("region_borgona")
	_check_eq(norm_default, {"goods": {"grano": 14, "sal": 1, "lana": 6, "vino": 4}, "gold": 0, "craft": "agriculture"}, "default Normandía = valores exactos R2 (grano 14, sal 1, lana 6, vino 4, oro 0)")
	_check_eq(idf_default, {"goods": {"seda": 2, "especias": 1}, "gold": 18, "craft": "commerce"}, "default Isla de Francia = valores exactos R2 (seda 2, especias 1, oro 18)")
	_check_eq(bor_default, {"goods": {"madera": 10, "hierro": 2, "pieles": 5, "armas": 2, "caballos": 1}, "gold": 0, "craft": "crafts"}, "default Borgoña = valores exactos R2 (madera 10, hierro 2, pieles 5, armas 2, caballos 1)")
	_metrics["production"]["default_normandia"] = _prod_summary(norm_default)
	_metrics["production"]["default_ile_de_france"] = _prod_summary(idf_default)
	_metrics["production"]["default_borgona"] = _prod_summary(bor_default)

	# 100 % agricultura vs 100 % comercio vs 100 % artesanía en Normandía.
	_check(bool(_eco.set_population_assignment("region_normandia", {"agriculture": 100, "crafts": 0, "commerce": 0}).get("ok", false)), "Normandía → 100 % agricultura aplicado")
	var norm_agri: Dictionary = _eco.get_region_production("region_normandia")
	_check_eq(norm_agri, norm_default, "100 % agricultura en Normandía = producción por defecto (agricultura)")
	_eco.set_population_assignment("region_normandia", {"agriculture": 0, "crafts": 0, "commerce": 100})
	var norm_commerce: Dictionary = _eco.get_region_production("region_normandia")
	_check_eq(norm_commerce, {"goods": {"seda": 1}, "gold": 9, "craft": "agriculture"}, "100 % comercio en Normandía: seda 1, oro 9, sin grano")
	_check(norm_commerce != norm_agri, "Normandía: 100 % agricultura ≠ 100 % comercio (bienes y oro distintos)")
	_check(int((norm_commerce.get("goods", {}) as Dictionary).get("grano", 0)) == 0 and int((norm_commerce.get("goods", {}) as Dictionary).get("seda", 0)) == 1, "100 % comercio elimina el grano y produce seda")
	_check(int(norm_agri.get("gold", 0)) == 0 and int(norm_commerce.get("gold", 0)) == 9, "el oro de producción (comercio) pasa de 0 a 9 en Normandía")
	_eco.set_population_assignment("region_normandia", {"agriculture": 0, "crafts": 100, "commerce": 0})
	var norm_crafts: Dictionary = _eco.get_region_production("region_normandia")
	_check_eq(norm_crafts, {"goods": {"madera": 2, "hierro": 1, "pieles": 1, "armas": 1, "caballos": 3}, "gold": 0, "craft": "agriculture"}, "100 % artesanía en Normandía: madera 2, hierro 1, pieles 1, armas 1, caballos 3, oro 0")
	_check(norm_crafts != norm_commerce and norm_crafts != norm_agri, "Normandía: los 3 repartos puros dan producciones distintas")

	# Reparto mixto 50/30/20 en Normandía (mezcla ponderada de los 3 oficios).
	_eco.set_population_assignment("region_normandia", {"agriculture": 50, "crafts": 30, "commerce": 20})
	var norm_blend: Dictionary = _eco.get_region_production("region_normandia")
	var blend_expected: Dictionary = {"goods": {"grano": 7, "lana": 3, "vino": 2, "madera": 1, "caballos": 1}, "gold": 2, "craft": "agriculture"}
	_check_eq(norm_blend, blend_expected, "50/30/20 en Normandía = mezcla ponderada (grano 7, lana 3, vino 2, madera 1, caballos 1, oro 2)")
	_check(norm_blend != norm_agri and norm_blend != norm_commerce and norm_blend != norm_crafts, "el reparto mixto produce un resultado propio distinto de los 3 puros")

	# Isla de Francia: 100 % agricultura vs 100 % comercio (distinto por región).
	_eco.set_population_assignment("region_ile_de_france", {"agriculture": 100, "crafts": 0, "commerce": 0})
	var idf_agri: Dictionary = _eco.get_region_production("region_ile_de_france")
	_check_eq(idf_agri, {"goods": {"grano": 2, "pescado": 2, "sal": 1, "lana": 1, "vino": 2}, "gold": 0, "craft": "commerce"}, "100 % agricultura en Isla de Francia: grano 2, pescado 2, sal 1, lana 1, vino 2, oro 0")
	_check(idf_agri != norm_agri, "100 % agricultura es distinto por región (Isla de Francia ≠ Normandía)")
	_eco.set_population_assignment("region_ile_de_france", {"agriculture": 0, "crafts": 0, "commerce": 100})
	var idf_commerce: Dictionary = _eco.get_region_production("region_ile_de_france")
	_check_eq(idf_commerce, idf_default, "100 % comercio en Isla de Francia = su producción por defecto (seda 2, especias 1, oro 18)")
	_check(int(idf_commerce.get("gold", 0)) == 18 and int(norm_commerce.get("gold", 0)) == 9, "el mismo 100 % comercio rinde oro distinto por región (18 en Isla de Francia vs 9 en Normandía)")
	_check(int(idf_agri.get("gold", 0)) == 0 and int(idf_commerce.get("gold", 0)) == 18, "Isla de Francia: 100 % agricultura (oro 0) vs 100 % comercio (oro 18)")
	_metrics["production"]["normandia_100_agriculture"] = _prod_summary(norm_agri)
	_metrics["production"]["normandia_100_crafts"] = _prod_summary(norm_crafts)
	_metrics["production"]["normandia_100_commerce"] = _prod_summary(norm_commerce)
	_metrics["production"]["normandia_blend_50_30_20"] = _prod_summary(norm_blend)
	_metrics["production"]["ile_de_france_100_agriculture"] = _prod_summary(idf_agri)
	_metrics["production"]["ile_de_france_100_commerce"] = _prod_summary(idf_commerce)

	# Borgoña (artesanía por defecto): 100 % agricultura vs 100 % comercio.
	_eco.set_population_assignment("region_borgona", {"agriculture": 100, "crafts": 0, "commerce": 0})
	var bor_agri: Dictionary = _eco.get_region_production("region_borgona")
	_check_eq(bor_agri, {"goods": {"grano": 7, "sal": 1, "lana": 3, "vino": 2}, "gold": 0, "craft": "crafts"}, "100 % agricultura en Borgoña = valores exactos R2 de assign_craft (grano 7, sal 1, lana 3, vino 2)")
	_eco.set_population_assignment("region_borgona", {"agriculture": 0, "crafts": 0, "commerce": 100})
	var bor_commerce: Dictionary = _eco.get_region_production("region_borgona")
	_check(bor_commerce != bor_agri and int(bor_commerce.get("gold", 0)) > 0, "Borgoña: 100 % comercio produce oro y bienes distintos de 100 % agricultura")
	_metrics["production"]["borgona_100_agriculture"] = _prod_summary(bor_agri)
	_metrics["production"]["borgona_100_commerce"] = _prod_summary(bor_commerce)


# ---------------------------------------------------------------------------
# 5) Impacto en la producción real del trimestre (`_produce_faction`)
# ---------------------------------------------------------------------------

func _test_turn_production() -> void:
	_section("C5 · resolve_quarter/_produce_faction: el reparto cambia el boletín real")
	_reset(1337)
	var baseline: Dictionary = _engine.end_turn()
	var base_econ: Dictionary = baseline.get("economy_result", {}) as Dictionary
	var base_goods: Dictionary = base_econ.get("production", {}) as Dictionary
	var base_gold: int = int(base_econ.get("production_gold", 0))
	_check(int(base_goods.get("grano", 0)) > 0, "línea base Q1: Francia produce grano (defaults)")
	_reset(1337)
	_eco.apply_population_assignment("france", "region_normandia", {"agriculture": 0, "crafts": 0, "commerce": 100})
	var changed: Dictionary = _engine.end_turn()
	var ch_econ: Dictionary = changed.get("economy_result", {}) as Dictionary
	var ch_goods: Dictionary = ch_econ.get("production", {}) as Dictionary
	var ch_gold: int = int(ch_econ.get("production_gold", 0))
	var d_grain: int = int(ch_goods.get("grano", 0)) - int(base_goods.get("grano", 0))
	var d_seda: int = int(ch_goods.get("seda", 0)) - int(base_goods.get("seda", 0))
	var d_gold: int = ch_gold - base_gold
	_check_eq(d_grain, -14, "Normandía a 100 % comercio: el grano producido por Francia baja exactamente 14 en el trimestre")
	_check_eq(d_seda, 1, "Normandía a 100 % comercio: la seda producida por Francia sube exactamente 1")
	_check_eq(d_gold, 9, "Normandía a 100 % comercio: el oro de producción de Francia sube exactamente 9")
	_check(d_gold > 0 and d_grain < 0, "el reparto altera de forma medible la producción del trimestre (oro +9, grano −14)")
	_metrics["turn_delta"] = {"grano": d_grain, "seda": d_seda, "production_gold": d_gold, "base_gold": base_gold, "changed_gold": ch_gold}


# ---------------------------------------------------------------------------
# 6) Vista previa sin mutar estado
# ---------------------------------------------------------------------------

func _test_preview() -> void:
	_section("C6 · preview antes/después sin efectos")
	_reset(1337)
	var hash_before: String = _state.canonical_hash()
	var pv: Dictionary = _eco.preview_population_assignment("region_normandia", {"agriculture": 0, "crafts": 0, "commerce": 100})
	_check(bool(pv.get("ok", false)), "preview devuelve ok")
	_check_eq(pv.get("before", {}).get("goods", {}), {"grano": 14, "sal": 1, "lana": 6, "vino": 4}, "preview.before = producción actual (default) de Normandía")
	_check_eq(int(pv.get("before", {}).get("gold", -1)), 0, "preview.before.gold = 0")
	_check_eq(pv.get("after", {}).get("goods", {}), {"seda": 1}, "preview.after = producción propuesta (100 % comercio) de Normandía")
	_check_eq(int(pv.get("after", {}).get("gold", -1)), 9, "preview.after.gold = 9")
	_check_eq(int(pv.get("delta", {}).get("gold", 0)), 9, "preview.delta.gold = +9")
	_check_eq(int(pv.get("delta", {}).get("goods", {}).get("grano", 0)), -14, "preview.delta.goods.grano = −14")
	_check_eq(pv.get("delta", {}).get("goods", {}).get("seda", 0), 1, "preview.delta.goods.seda = +1")
	_check_eq(pv.get("assignment", {}), {"agriculture": 0, "crafts": 0, "commerce": 100}, "preview.assignment = reparto normalizado propuesto")
	_check_eq(pv.get("current_assignment", {}), {"agriculture": 100, "crafts": 0, "commerce": 0}, "preview.current_assignment = reparto vigente (default)")
	_check_eq(pv.get("defaults", {}), {"agriculture": 100, "crafts": 0, "commerce": 0}, "preview.defaults = default de la región")
	_check_eq(_state.canonical_hash(), hash_before, "preview NO muta el estado (hash canónico idéntico)")
	_check(not _state.economy.has("population_assignments"), "preview NO crea population_assignments")
	var pv2: Dictionary = _eco.preview_population_assignment("region_normandia", {})
	_check_eq(pv2.get("before", {}), pv2.get("after", {}), "preview sin reparto propuesto: before == after")
	_check((pv2.get("delta", {}).get("goods", {}) as Dictionary).is_empty() and int(pv2.get("delta", {}).get("gold", 0)) == 0, "preview sin cambios: delta vacío")
	var pv_sum: Dictionary = _eco.preview_population_assignment("region_normandia", {"agriculture": 50, "crafts": 30, "commerce": 20})
	_check_eq(pv_sum.get("assignment", {}), {"agriculture": 50, "crafts": 30, "commerce": 20}, "preview normaliza el reparto propuesto (50/30/20)")
	_check_eq(pv_sum.get("after", {}).get("goods", {}), {"grano": 7, "lana": 3, "vino": 2, "madera": 1, "caballos": 1}, "preview 50/30/20: bienes de la mezcla ponderada")
	_check_eq(int(pv_sum.get("after", {}).get("gold", -1)), 2, "preview 50/30/20: oro 2")
	var bad: Dictionary = _eco.preview_population_assignment("region_inexistente", {"agriculture": 100})
	_check_eq(str(bad.get("reason", "")), "invalid_region", "preview de región inexistente → invalid_region")


# ---------------------------------------------------------------------------
# 7) API de aplicación y gating
# ---------------------------------------------------------------------------

func _test_apply_api_and_gating() -> void:
	_section("C7 · aplicar/gating (solo región propia, sin PG; R1 deshabilitado)")
	_reset(1337)
	var pg_before: int = _engine.get_pg_remaining()
	var treasury_before: int = _state.treasury
	var res: Dictionary = _eco.apply_population_assignment("france", "region_normandia", {"agriculture": 0, "crafts": 0, "commerce": 100})
	_check(bool(res.get("ok", false)), "apply del jugador en región propia funciona")
	_check_eq(res.get("assignment", {}), {"agriculture": 0, "crafts": 0, "commerce": 100}, "apply devuelve el reparto normalizado")
	_check_eq(_state.economy.get("population_assignments", {}).get("region_normandia", {}), {"agriculture": 0, "crafts": 0, "commerce": 100}, "el reparto queda en state.economy.population_assignments[region_normandia]")
	_check_eq(_engine.get_pg_remaining(), pg_before, "aplicar el reparto no consume PG")
	_check_eq(_state.treasury, treasury_before, "aplicar el reparto no consume oro")
	_check_eq(_eco.get_population_assignment("region_normandia"), {"agriculture": 0, "crafts": 0, "commerce": 100}, "get_population_assignment refleja el reparto aplicado")
	_check_eq((res.get("production", {}) as Dictionary).get("goods", {}), {"seda": 1}, "apply devuelve la producción resultante")
	# Normalización al aplicar: 10/10/10 → 34/33/33
	_eco.apply_population_assignment("france", "region_normandia", {"agriculture": 10, "crafts": 10, "commerce": 10})
	_check_eq(_eco.get_population_assignment("region_normandia"), {"agriculture": 34, "crafts": 33, "commerce": 33}, "apply normaliza 10/10/10 → 34/33/33")
	_check_eq(_sum(_eco.get_population_assignment("region_normandia")), 100, "tras aplicar, la suma es 100")
	# Rechazos
	var foreign: Dictionary = _eco.apply_population_assignment("france", "region_londres", {"agriculture": 100})
	_check_eq(str(foreign.get("reason", "")), "foreign_region", "región ajena se rechaza (foreign_region)")
	var invalid_region: Dictionary = _eco.apply_population_assignment("france", "region_inexistente", {"agriculture": 100})
	_check_eq(str(invalid_region.get("reason", "")), "invalid_region", "región inexistente se rechaza (invalid_region)")
	var other_faction: Dictionary = _eco.apply_population_assignment("england", "region_normandia", {"agriculture": 100})
	_check_eq(str(other_faction.get("reason", "")), "invalid_faction", "facción no jugadora se rechaza (invalid_faction)")
	_check_eq(_state.get_region("region_londres").get("craft", ""), "commerce", "la región ajena conserva su oficio")
	_check_eq(_eco.get_population_assignment("region_normandia"), {"agriculture": 34, "crafts": 33, "commerce": 33}, "los rechazos no alteran el reparto aplicado")
	# set_population_assignment (núcleo/QA) sin gating de propiedad
	var core_foreign: Dictionary = _eco.set_population_assignment("region_londres", {"agriculture": 100})
	_check(bool(core_foreign.get("ok", false)), "set_population_assignment (núcleo/QA) permite región no jugadora")
	_check_eq(_eco.get_population_assignment("region_londres"), {"agriculture": 100, "crafts": 0, "commerce": 0}, "set_population_assignment persiste el reparto normalizado")
	# R1: sin campaña, deshabilitado
	_engine.start_new_game("francia", 777, "principiante")
	var r1_res: Dictionary = _eco.apply_population_assignment("francia", "region_normandia", {"agriculture": 100})
	_check_eq(str(r1_res.get("reason", "")), "campaign_only", "muestra R1/sin campaña: apply → campaign_only")
	var r1_set: Dictionary = _eco.set_population_assignment("region_normandia", {"agriculture": 100})
	_check_eq(str(r1_set.get("reason", "")), "campaign_only", "muestra R1/sin campaña: set → campaign_only")
	_check(not _state.economy.has("population_assignments"), "muestra R1: no se crea population_assignments")


# ---------------------------------------------------------------------------
# 8) Save v6 roundtrip
# ---------------------------------------------------------------------------

func _test_save_v6_roundtrip() -> void:
	_section("C8 · SAVE_VERSION 6 y roundtrip de repartos personalizados")
	_check_eq(SaveManager.SAVE_VERSION, 6, "SAVE_VERSION = 6")
	_reset(1337)
	_eco.apply_population_assignment("france", "region_normandia", {"agriculture": 0, "crafts": 0, "commerce": 100})
	_eco.apply_population_assignment("france", "region_ile_de_france", {"agriculture": 50, "crafts": 30, "commerce": 20})
	_eco.apply_population_assignment("france", "region_borgona", {"agriculture": 100, "crafts": 0, "commerce": 0})
	_eco.apply_population_assignment("france", "region_flandes", {"agriculture": 20, "crafts": 20, "commerce": 60})
	var stored: Dictionary = _state.economy.get("population_assignments", {}) as Dictionary
	_check_eq(stored.size(), 4, "4 repartos personalizados persistidos en state.economy")
	var hash_before: String = _state.canonical_hash()
	var prod_before: Dictionary = {}
	for rid in ["region_normandia", "region_ile_de_france", "region_borgona", "region_flandes", "region_bretana", "region_languedoc"]:
		prod_before[rid] = _eco.get_region_production(rid)
	_check(bool(_save.save_game("r7_v6")), "guardar partida v6 (r7_v6)")
	var header: Dictionary = _save._read_header("r7_v6")
	_check_eq(int(header.get("version", -1)), 6, "cabecera del save nuevo: versión 6")
	var listed_ok: bool = false
	for sv in _save.get_save_slots():
		if str((sv as Dictionary).get("slot", "")) == "r7_v6":
			listed_ok = int((sv as Dictionary).get("version", -1)) == 6
	_check(listed_ok, "get_save_slots lista r7_v6 con versión 6")
	# Cambiar el estado en memoria y cargar.
	_reset(999)
	_check(bool(_save.load_game("r7_v6")), "cargar save v6 (r7_v6)")
	_check_eq(_state.canonical_hash(), hash_before, "roundtrip v6: hash canónico idéntico (repartos incluidos)")
	_check_eq(_state.economy.get("population_assignments", {}), stored, "roundtrip v6: population_assignments restaurado exactamente")
	_check_eq(_eco.get_population_assignment("region_normandia"), {"agriculture": 0, "crafts": 0, "commerce": 100}, "roundtrip v6: Normandía sigue 100 % comercio")
	_check_eq(_eco.get_population_assignment("region_ile_de_france"), {"agriculture": 50, "crafts": 30, "commerce": 20}, "roundtrip v6: Isla de Francia sigue 50/30/20")
	_check_eq(_eco.get_population_assignment("region_borgona"), {"agriculture": 100, "crafts": 0, "commerce": 0}, "roundtrip v6: Borgoña sigue 100 % agricultura")
	_check_eq(_eco.get_population_assignment("region_bretana"), {"agriculture": 100, "crafts": 0, "commerce": 0}, "roundtrip v6: región sin entrada conserva su default (Bretaña 100 % agricultura)")
	var prod_same: bool = true
	for rid_value in prod_before.keys():
		if _eco.get_region_production(str(rid_value)) != prod_before[rid_value]:
			prod_same = false
	_check(prod_same, "roundtrip v6: la producción de las 6 regiones de Francia es idéntica tras cargar")
	_check_eq(int(_eco.get_region_production("region_normandia").get("gold", -1)), 9, "roundtrip v6: Normandía produce 9 de oro (100 % comercio)")
	_save.delete_save("r7_v6")
	_save.delete_save("autosave")


# ---------------------------------------------------------------------------
# 9) Migración v5 → v6
# ---------------------------------------------------------------------------

func _write_fixture(slot: String, version: int, state_data: Dictionary) -> void:
	var payload: Dictionary = {
		"header": {
			"version": version,
			"seed": int(state_data.get("seed", 1337)),
			"player_faction": str(state_data.get("player_faction", "france")),
			"year": int(state_data.get("year", 1337)),
			"quarter": int(state_data.get("quarter", 1)),
			"slot": slot,
		},
		"state": state_data,
	}
	var path: String = _save.get_save_path(slot)
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload))
		f.close()


func _test_v5_migration() -> void:
	_section("C9 · migración v5→v6 (save sin population_assignments → defaults por región)")
	_reset(1337)
	# Personalizar algo de estado para que el fixture sea realista, sin mapa de población.
	_engine.end_turn()
	var v5_state: Dictionary = _state.to_dict()
	(v5_state["economy"] as Dictionary).erase("population_assignments")
	_check(not (v5_state["economy"] as Dictionary).has("population_assignments"), "fixture v5 sintético: economy sin population_assignments")
	var v5_hash: String = _state.canonical_hash()
	_write_fixture("r7_v5_fixture", 5, v5_state)
	var header: Dictionary = _save._read_header("r7_v5_fixture")
	_check_eq(int(header.get("version", -1)), 5, "fixture v5 declara cabecera versión 5")
	_reset(999)
	_check(bool(_save.load_game("r7_v5_fixture")), "un save v5 (sin population_assignments) carga en v6 sin ruptura")
	if _state.canonical_hash() != v5_hash:
		_dbg_diff(v5_state, _state.to_dict(), "$")
	_check_eq(_state.canonical_hash(), v5_hash, "migración v5→v6: hash canónico idéntico (no se materializan defaults ni se altera el estado)")
	_check(not _state.economy.has("population_assignments"), "migración v5→v6: no se crea population_assignments en carga (defaults implícitos)")
	_check_eq(_eco.get_population_assignment("region_normandia"), {"agriculture": 100, "crafts": 0, "commerce": 0}, "migración v5→v6: Normandía recibe default 100 % agricultura")
	_check_eq(_eco.get_population_assignment("region_ile_de_france"), {"agriculture": 0, "crafts": 0, "commerce": 100}, "migración v5→v6: Isla de Francia recibe default 100 % comercio")
	_check_eq(_eco.get_population_assignment("region_borgona"), {"agriculture": 0, "crafts": 100, "commerce": 0}, "migración v5→v6: Borgoña recibe default 100 % artesanía")
	var all_ok: bool = true
	for rid_value in _state.regions.keys():
		var d: Dictionary = _eco.get_population_assignment(str(rid_value))
		if _sum(d) != 100:
			all_ok = false
	_check(all_ok, "migración v5→v6: las 47 regiones tienen reparto efectivo con suma 100")
	_check_eq(_eco.get_region_production("region_normandia"), {"goods": {"grano": 14, "sal": 1, "lana": 6, "vino": 4}, "gold": 0, "craft": "agriculture"}, "migración v5→v6: producción de Normandía idéntica a la previa")
	# Volver a guardar tras migrar → cabecera v6; y aplicar un reparto → persiste.
	_check(bool(_save.save_game("r7_v5_after")), "volver a guardar tras migrar v5→v6")
	_check_eq(int(_save._read_header("r7_v5_after").get("version", -1)), 6, "v5→v6: al volver a guardar, cabecera versión 6")
	_eco.apply_population_assignment("france", "region_normandia", {"agriculture": 0, "crafts": 0, "commerce": 100})
	var hash_custom: String = _state.canonical_hash()
	_check(bool(_save.save_game("r7_v5_custom")), "guardar v6 con reparto personalizado sobre estado migrado")
	_reset(999)
	_check(bool(_save.load_game("r7_v5_custom")), "cargar ese save v6")
	_check_eq(_state.canonical_hash(), hash_custom, "roundtrip tras migración: hash idéntico con reparto personalizado")
	_check_eq(_eco.get_population_assignment("region_normandia"), {"agriculture": 0, "crafts": 0, "commerce": 100}, "roundtrip tras migración: el reparto personalizado se conserva")
	# Materialización explícita de defaults (QA/export): 47 entradas persistidas.
	var materialized: Dictionary = _eco.materialize_population_assignments()
	_check_eq(materialized.size(), 47, "materialize_population_assignments() escribe las 47 regiones")
	var mat_all_ok: bool = true
	for rid_value in _state.regions.keys():
		var rid: String = str(rid_value)
		var a: Dictionary = materialized.get(rid, {}) as Dictionary
		if _sum(a) != 100 or a != _eco.get_population_defaults(rid) and rid != "region_normandia":
			mat_all_ok = false
	_check(mat_all_ok, "materialización: cada región conserva su reparto efectivo (defaults; Normandía su 100 % comercio)")
	_check_eq(materialized.get("region_normandia", {}), {"agriculture": 0, "crafts": 0, "commerce": 100}, "materialización: no pisa el reparto personalizado de Normandía")
	var hash_mat: String = _state.canonical_hash()
	_check(bool(_save.save_game("r7_v5_mat")), "guardar v6 con los defaults materializados")
	_check_eq(int(_save._read_header("r7_v5_mat").get("version", -1)), 6, "save materializado: cabecera versión 6")
	_reset(999)
	_check(bool(_save.load_game("r7_v5_mat")), "cargar save v6 materializado")
	_check_eq(_state.canonical_hash(), hash_mat, "roundtrip del save materializado: hash canónico idéntico")
	_check_eq((_state.economy.get("population_assignments", {}) as Dictionary).size(), 47, "roundtrip materializado: 47 repartos persistidos")
	_check_eq(_eco.get_population_assignment("region_ile_de_france"), {"agriculture": 0, "crafts": 0, "commerce": 100}, "roundtrip materializado: default de Isla de Francia intacto")
	_save.delete_save("r7_v5_fixture")
	_save.delete_save("r7_v5_after")
	_save.delete_save("r7_v5_custom")
	_save.delete_save("r7_v5_mat")
	_save.delete_save("autosave")


func _test_malformed_load_normalization() -> void:
	_section("C10 · normalización en carga de repartos inválidos")
	_reset(1337)
	var bad_state: Dictionary = _state.to_dict()
	(bad_state["economy"] as Dictionary)["population_assignments"] = {
		"region_normandia": {"agriculture": 80, "crafts": 80, "commerce": 80},
		"region_borgona": {"agriculture": -5, "crafts": 60, "commerce": 45},
		"region_ile_de_france": {"agriculture": 0, "crafts": 0, "commerce": 0},
		"region_inexistente": {"agriculture": 100, "crafts": 0, "commerce": 0},
		"region_bretana": "corrupto",
	}
	_write_fixture("r7_v6_bad", 6, bad_state)
	_reset(999)
	_check(bool(_save.load_game("r7_v6_bad")), "save v6 con repartos inválidos carga sin ruptura")
	var loaded: Dictionary = _state.economy.get("population_assignments", {}) as Dictionary
	_check_eq(loaded.get("region_normandia", {}), {"agriculture": 34, "crafts": 33, "commerce": 33}, "80/80/80 se normaliza en carga → 34/33/33")
	_check_eq(loaded.get("region_borgona", {}), {"agriculture": 0, "crafts": 57, "commerce": 43}, "−5/60/45 se normaliza en carga → 0/57/43")
	_check_eq(loaded.get("region_ile_de_france", {}), {"agriculture": 0, "crafts": 0, "commerce": 100}, "0/0/0 en carga → default de la región (Isla de Francia 100 comercio)")
	_check(not loaded.has("region_inexistente"), "entrada de región inexistente se descarta en carga")
	_check(not loaded.has("region_bretana"), "entrada corrupta (no diccionario) se descarta en carga")
	var sums_ok: bool = true
	for rid_value in loaded.keys():
		if _sum(loaded[rid_value] as Dictionary) != 100:
			sums_ok = false
	_check(sums_ok, "tras la normalización en carga, todos los repartos suman 100")
	_check_eq(_eco.get_region_production("region_normandia").get("goods", {}), {"grano": 5, "lana": 2, "vino": 1, "madera": 1, "caballos": 1}, "la producción usa el reparto normalizado (34/33/33 en Normandía)")
	_save.delete_save("r7_v6_bad")
	_save.delete_save("autosave")


# ---------------------------------------------------------------------------
# 11) assign_craft = 100 % del oficio (compatibilidad R2)
# ---------------------------------------------------------------------------

func _test_assign_craft_equivalence() -> void:
	_section("C11 · assign_craft (Consejo, 1 PG) = 100 % de ese oficio")
	_reset(1337)
	var pg_before: int = _engine.get_pg_remaining()
	var res: Dictionary = _eco.assign_craft("france", "region_borgona", "agriculture")
	_check(bool(res.get("ok", false)), "assign_craft de Borgoña a agricultura funciona")
	_check_eq(_engine.get_pg_remaining(), pg_before - 1, "assign_craft sigue consumiendo 1 PG")
	_check_eq(_eco.get_population_assignment("region_borgona"), {"agriculture": 100, "crafts": 0, "commerce": 0}, "assign_craft fija el reparto de la región al 100 % del oficio")
	_check_eq(_eco.get_region_production("region_borgona"), {"goods": {"grano": 7, "sal": 1, "lana": 3, "vino": 2}, "gold": 0, "craft": "agriculture"}, "producción tras assign_craft = valor exacto de R2")
	var hash_after_craft: String = _state.canonical_hash()
	_check(bool(_save.save_game("r7_craft")), "guardar tras assign_craft")
	_reset(999)
	_check(bool(_save.load_game("r7_craft")), "cargar tras assign_craft")
	_check_eq(_state.canonical_hash(), hash_after_craft, "roundtrip: assign_craft + reparto 100 % persisten con hash idéntico")
	_check_eq(_state.get_region("region_borgona").get("craft", ""), "agriculture", "roundtrip: oficio de Borgoña restaurado")
	_check_eq(_eco.get_population_assignment("region_borgona"), {"agriculture": 100, "crafts": 0, "commerce": 0}, "roundtrip: reparto 100 % agricultura restaurado")
	_save.delete_save("r7_craft")
	_save.delete_save("autosave")


# ---------------------------------------------------------------------------
# 12) Determinismo
# ---------------------------------------------------------------------------

func _test_determinism() -> void:
	_section("C12 · determinismo")
	var results: Array = []
	for run_i in range(2):
		_reset(1337)
		_eco.apply_population_assignment("france", "region_normandia", {"agriculture": 40, "crafts": 35, "commerce": 25})
		_eco.apply_population_assignment("france", "region_ile_de_france", {"agriculture": 20, "crafts": 30, "commerce": 50})
		var prod: Dictionary = {}
		for rid in ["region_normandia", "region_ile_de_france", "region_borgona", "region_flandes", "region_bretana", "region_languedoc"]:
			prod[rid] = _eco.get_region_production(rid)
		var turn: Dictionary = _engine.end_turn()
		var econ: Dictionary = turn.get("economy_result", {}) as Dictionary
		results.append({
			"assign": _state.economy.get("population_assignments", {}).duplicate(true),
			"prod": prod,
			"turn_goods": (econ.get("production", {}) as Dictionary).duplicate(true),
			"turn_gold": int(econ.get("production_gold", 0)),
		})
	_check_eq(results[0].get("assign"), results[1].get("assign"), "determinismo: mismos repartos aplicados → mismo estado")
	_check_eq(results[0].get("prod"), results[1].get("prod"), "determinismo: misma producción regional en dos partidas con semilla 1337")
	_check_eq(results[0].get("turn_goods"), results[1].get("turn_goods"), "determinismo: mismo boletín de bienes tras un trimestre")
	_check_eq(int(results[0].get("turn_gold", -1)), int(results[1].get("turn_gold", -2)), "determinismo: mismo oro de producción tras un trimestre")


# ---------------------------------------------------------------------------
# 13) Contrato estático de UI
# ---------------------------------------------------------------------------

func _test_static_ui_contract() -> void:
	_section("C13 · contrato estático UI (pantalla nueva + botón en mercado)")
	var paths: Dictionary = UIManager.SCREEN_PATHS
	_check(paths.has("population"), "UIManager.SCREEN_PATHS declara 'population'")
	_check_eq(str(paths.get("population", "")), "res://ui/screens/population_screen.gd", "SCREEN_PATHS.population → res://ui/screens/population_screen.gd")
	var screen_path: String = "res://ui/screens/population_screen.gd"
	_check(FileAccess.file_exists(screen_path), "ui/screens/population_screen.gd existe")
	if FileAccess.file_exists(screen_path):
		var src: String = FileAccess.get_file_as_string(screen_path)
		_check(src.contains("extends BaseScreen"), "population_screen extiende BaseScreen")
		for node_name in ["RegionSelector", "PopAgriSlider", "PopCraftsSlider", "PopTradeSlider", "PopAgriValue", "PopCraftsValue", "PopTradeValue", "ApplyPopulationButton", "ResetPopulationButton", "BackButton", "PreviewBeforeLabel", "PreviewAfterLabel", "PreviewDeltaLabel"]:
			_check(src.contains(node_name), "population_screen declara el nodo estable %s" % node_name)
		_check(src.contains("apply_population_assignment") and src.contains("preview_population_assignment"), "population_screen usa apply/preview de Economy (sin lógica de producción propia)")
		_check(not src.contains("screens.population"), "population_screen no depende de claves nuevas en es.json (etiquetas propias)")
		_check(not src.contains("population_assignments") or src.contains("apply_population_assignment"), "population_screen no escribe state.economy directamente (delega en Economy)")
	var market_path: String = "res://ui/screens/market_screen.gd"
	_check(FileAccess.file_exists(market_path), "ui/screens/market_screen.gd existe")
	if FileAccess.file_exists(market_path):
		var msrc: String = FileAccess.get_file_as_string(market_path)
		_check(msrc.contains("PopulationButton"), "market_screen añade el botón PopulationButton")
		_check(msrc.contains('ui.go_to("population"'), "el botón del mercado navega a la pantalla population")
		for keep in ["MarketTable", "MarketFeedback", "MarketTreasuryLabel", "MarketRow_", "Buy_", "Sell_", "BackButton", "MarketBlockedPanel"]:
			_check(msrc.contains(keep), "market_screen conserva el nodo/contrato existente %s" % keep)
	_check(SaveManager.SAVE_VERSION == 6, "SAVE_VERSION = 6 (contrato de save v6)")


# ---------------------------------------------------------------------------
# Métricas
# ---------------------------------------------------------------------------

func _dbg_diff(a: Variant, b: Variant, path: String) -> void:
	if typeof(a) == TYPE_DICTIONARY and typeof(b) == TYPE_DICTIONARY:
		var da: Dictionary = a
		var db: Dictionary = b
		for k in da.keys():
			if not db.has(k):
				print("R7_DBG only-before ", path, ".", k)
			else:
				_dbg_diff(da[k], db[k], path + "." + str(k))
		for k in db.keys():
			if not da.has(k):
				print("R7_DBG only-after ", path, ".", k)
		return
	if typeof(a) == TYPE_ARRAY and typeof(b) == TYPE_ARRAY:
		var aa: Array = a
		var ab: Array = b
		if aa.size() != ab.size():
			print("R7_DBG size ", path, " ", aa.size(), " -> ", ab.size())
			return
		for i in range(aa.size()):
			_dbg_diff(aa[i], ab[i], path + "[" + str(i) + "]")
		return
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		if not is_equal_approx(float(a), float(b)):
			print("R7_DBG value ", path, " ", a, " -> ", b)
		return
	if a != b:
		print("R7_DBG value ", path, " ", str(a), " -> ", str(b))


func _write_metrics() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(EVIDENCE_DIR))
	_metrics["assertions"] = {"pass": _passed, "fail": _failed, "total": _num}
	_metrics["timestamp_utc"] = Time.get_datetime_string_from_system(true) + "Z"
	_metrics["timestamp_local"] = Time.get_datetime_string_from_system(false)
	_metrics["ok"] = _failed == 0
	var path: String = ProjectSettings.globalize_path(METRICS_PATH)
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_metrics, "  ") + "\n")
		f.close()
	print("\n[R7-POP-METRIC] métricas en %s (PASS=%d FAIL=%d)" % [METRICS_PATH, _passed, _failed])
