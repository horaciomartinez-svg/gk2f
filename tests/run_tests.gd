extends SceneTree
## Harness propio R1 — sin dependencias externas.
## Uso: Godot --headless --path . --script res://tests/run_tests.gd

const STATE_SCRIPT := preload("res://autoload/game_state.gd")
const SAVE_SCRIPT := preload("res://autoload/save_manager.gd")
const ENGINE_SCRIPT := preload("res://autoload/turn_engine.gd")
const UI_SCRIPT := preload("res://autoload/ui_manager.gd")

var state: GameState
var save: SaveManager
var engine: TurnEngine
var ui: UIManager
var _passed: int = 0
var _failed: int = 0
var _current_test: String = ""
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var state_node: Node = STATE_SCRIPT.new()
	state_node.name = "State"
	root.add_child(state_node)
	var save_node: Node = SAVE_SCRIPT.new()
	save_node.name = "Save"
	root.add_child(save_node)
	var engine_node: Node = ENGINE_SCRIPT.new()
	engine_node.name = "Engine"
	root.add_child(engine_node)
	var ui_node: Node = UI_SCRIPT.new()
	ui_node.name = "UI"
	root.add_child(ui_node)
	await process_frame
	state = root.get_node("State") as GameState
	save = root.get_node("Save") as SaveManager
	engine = root.get_node("Engine") as TurnEngine
	ui = root.get_node("UI") as UIManager
	if state == null or save == null or engine == null or ui == null:
		print("R1_HARNESS_FATAL: no se pudieron instanciar los autoloads de prueba")
		quit(1)
		return
	save.clear_all_saves()

	_test_project_contract()
	_test_data_contracts()
	_test_season_cycle_hud_tints()
	_test_pg_formula()
	_test_boolean_gating()
	_test_roundtrip_hash_exact()
	_test_multi_slot_and_autosave()
	_test_chronicle_and_legacy_defaults()
	_test_help_and_advisor()

	save.clear_all_saves()
	print("")
	print("=== R1 HARNESS SUMMARY ===")
	print("PASS=%d FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		for failure in _failures:
			print("FAILED: " + failure)
		print("R1_HARNESS_FAILED")
		quit(1)
	else:
		print("R1_HARNESS_OK")
		quit(0)


func _begin(test_name: String) -> void:
	_current_test = test_name
	print("")
	print("=== TEST: %s ===" % test_name)


func _check(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
		print("  PASS: " + message)
	else:
		_failed += 1
		_failures.append("%s: %s" % [_current_test, message])
		print("  FAIL: " + message)


func _check_eq(actual: Variant, expected: Variant, message: String) -> void:
	if actual == expected:
		_passed += 1
		print("  PASS: " + message)
	else:
		_failed += 1
		var entry: String = "%s: %s (esperado=%s, actual=%s)" % [_current_test, message, str(expected), str(actual)]
		_failures.append(entry)
		print("  FAIL: " + entry)


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _test_project_contract() -> void:
	_begin("C1 · contrato del proyecto Godot/OMG")
	_check(FileAccess.file_exists("res://project.godot"), "project.godot existe en la raíz")
	_check(FileAccess.file_exists("res://ohmygame.json"), "ohmygame.json existe en la raíz")
	_check(FileAccess.file_exists("res://scenes/main.tscn"), "escena principal en res://scenes/main.tscn")
	var project_text: String = FileAccess.get_file_as_string("res://project.godot")
	_check(project_text.contains("config_version=5"), "config_version=5")
	_check(project_text.contains("window/size/viewport_width=1920"), "viewport 1920")
	_check(project_text.contains("window/size/viewport_height=1080"), "viewport 1080")
	_check(project_text.contains('run/main_scene="res://scenes/main.tscn"'), "main scene declarada")
	_check(project_text.contains('State="*res://autoload/game_state.gd"'), "autoload State declarado")
	_check(project_text.contains('Save="*res://autoload/save_manager.gd"'), "autoload Save declarado")
	_check(project_text.contains('Engine="*res://autoload/turn_engine.gd"'), "autoload Engine declarado")
	_check(project_text.contains('UI="*res://autoload/ui_manager.gd"'), "autoload UI declarado")
	var ignore_text: String = FileAccess.get_file_as_string("res://.gitignore")
	_check(ignore_text.contains(".godot/"), ".godot/ ignorado por Git")


func _test_data_contracts() -> void:
	_begin("C1/C4/C5/C6/C8 · contratos de datos")
	var regions_raw: Variant = _read_json("res://data/regions.json")
	_check(typeof(regions_raw) == TYPE_DICTIONARY, "regions.json es un objeto")
	var regions_data: Dictionary = regions_raw if typeof(regions_raw) == TYPE_DICTIONARY else {}
	var factions_list: Array = regions_data.get("factions", []) if typeof(regions_data.get("factions", [])) == TYPE_ARRAY else []
	var regions_list: Array = regions_data.get("regions", []) if typeof(regions_data.get("regions", [])) == TYPE_ARRAY else []
	_check_eq(factions_list.size(), 3, "3 facciones de muestra")
	_check_eq(regions_list.size(), 12, "12 regiones de muestra")
	var faction_ids: Dictionary = {}
	for f in factions_list:
		if typeof(f) == TYPE_DICTIONARY:
			faction_ids[str((f as Dictionary).get("id", ""))] = true
	var map_info: Dictionary = regions_data.get("map", {}) if typeof(regions_data.get("map", {})) == TYPE_DICTIONARY else {}
	var map_w: float = float(map_info.get("width", 0))
	var map_h: float = float(map_info.get("height", 0))
	var by_id: Dictionary = {}
	var ids: Array = []
	var valid_fields: bool = true
	for item in regions_list:
		if typeof(item) != TYPE_DICTIONARY:
			valid_fields = false
			continue
		var region: Dictionary = item
		var rid: String = str(region.get("id", ""))
		ids.append(rid)
		by_id[rid] = region
		for required in ["id", "name", "faction", "adjacent", "terrain", "culture", "koeppen", "polygon", "label_pos"]:
			if not region.has(required):
				valid_fields = false
		if not faction_ids.has(str(region.get("faction", ""))):
			valid_fields = false
		var poly_value: Variant = region.get("polygon", [])
		if typeof(poly_value) != TYPE_ARRAY or (poly_value as Array).size() < 3:
			valid_fields = false
		else:
			for point in (poly_value as Array):
				if typeof(point) != TYPE_ARRAY or (point as Array).size() != 2:
					valid_fields = false
				elif float((point as Array)[0]) < 0.0 or float((point as Array)[0]) > map_w or float((point as Array)[1]) < 0.0 or float((point as Array)[1]) > map_h:
					valid_fields = false
	_check(valid_fields, "campos obligatorios, facción y polígonos dentro del lienzo")
	_check_eq(by_id.size(), 12, "ids de región únicos")
	var symmetric: bool = true
	var no_self: bool = true
	var all_neighbors_exist: bool = true
	for rid in ids:
		var region: Dictionary = by_id.get(rid, {})
		var adjacent: Array = region.get("adjacent", [])
		for neighbor in adjacent:
			var neighbor_id: String = str(neighbor)
			if neighbor_id == rid:
				no_self = false
			if not by_id.has(neighbor_id):
				all_neighbors_exist = false
			elif not (by_id[neighbor_id].get("adjacent", []) as Array).has(rid):
				symmetric = false
	_check(symmetric, "todas las adyacencias son simétricas")
	_check(no_self, "ninguna región es adyacente a sí misma")
	_check(all_neighbors_exist, "todas las adyacencias referencian regiones existentes")
	var visited: Dictionary = {}
	var pending: Array = []
	if not ids.is_empty():
		pending.append(str(ids[0]))
	while not pending.is_empty():
		var current: String = str(pending.pop_back())
		if visited.has(current):
			continue
		visited[current] = true
		for neighbor in (by_id.get(current, {}).get("adjacent", []) as Array):
			if not visited.has(str(neighbor)):
				pending.append(str(neighbor))
	_check_eq(visited.size(), 12, "grafo de regiones conexo")
	var labels_inside: bool = true
	for rid in ids:
		var region: Dictionary = by_id[rid]
		var poly: PackedVector2Array = PackedVector2Array()
		for point in (region.get("polygon", []) as Array):
			poly.append(Vector2(float((point as Array)[0]), float((point as Array)[1])))
		var lp: Array = region.get("label_pos", [])
		if lp.size() != 2 or not Geometry2D.is_point_in_polygon(Vector2(float(lp[0]), float(lp[1])), poly):
			labels_inside = false
	_check(labels_inside, "label_pos dentro de cada polígono")
	var schema_raw: Variant = _read_json("res://data/regions.schema.json")
	_check(typeof(schema_raw) == TYPE_DICTIONARY and str((schema_raw as Dictionary).get("$schema", "")).contains("json-schema.org"), "regions.schema.json presente y es JSON Schema")

	var council_raw: Variant = _read_json("res://data/council_actions.json")
	var council_data: Dictionary = council_raw if typeof(council_raw) == TYPE_DICTIONARY else {}
	var ministries: Array = council_data.get("ministries", []) if typeof(council_data.get("ministries", [])) == TYPE_ARRAY else []
	_check_eq(ministries.size(), 4, "4 ministerios en data/council_actions.json")
	var ministry_ids: Array = []
	var actions_ok: bool = true
	var action_count: int = 0
	for item in ministries:
		var ministry: Dictionary = item
		ministry_ids.append(str(ministry.get("id", "")))
		var actions: Array = ministry.get("actions", [])
		if actions.is_empty():
			actions_ok = false
		for action in actions:
			action_count += 1
			if typeof(action) != TYPE_DICTIONARY:
				actions_ok = false
				continue
			var phase: String = str((action as Dictionary).get("phase", ""))
			if not ["R2", "R3", "R4"].has(phase):
				actions_ok = false
	_check_eq(ministry_ids, ["family", "military", "economy", "diplomacy"], "orden y nombres de ministerios")
	_check(actions_ok and action_count >= 12, "acciones futuras presentes y etiquetadas R2/R3/R4")

	var bulletin_raw: Variant = _read_json("res://data/bulletin_texts.json")
	var bulletin_data: Dictionary = bulletin_raw if typeof(bulletin_raw) == TYPE_DICTIONARY else {}
	var categories: Array = bulletin_data.get("categories", []) if typeof(bulletin_data.get("categories", [])) == TYPE_ARRAY else []
	_check(categories.size() >= 5, "plantillas de boletín con al menos 5 categorías")
	var category_ids: Array = []
	for item in categories:
		if typeof(item) == TYPE_DICTIONARY:
			category_ids.append(str((item as Dictionary).get("id", "")))
	_check_eq(category_ids, ["ingresos_gastos", "apoyo", "acciones", "corte", "eventos"], "categorías mínimas de boletín")


func _test_season_cycle_hud_tints() -> void:
	_begin("C2/C3/M-01 · estaciones, HUD y tintes")
	engine.start_new_game("francia", 1337, "principiante")
	_check_eq(state.year, 1337, "año inicial 1337")
	_check_eq(state.quarter, 1, "trimestre inicial 1")
	_check_eq(state.treasury, 8000, "tesoro inicial 8000")
	_check_eq(state.prestige, 80, "prestigio inicial 80")
	_check_eq(state.advisor_enabled, true, "consejero activo por defecto en principiante")
	var season_names: Array = ["Primavera", "Verano", "Otoño", "Invierno"]
	var tints: Array = []
	for i in range(4):
		var expected_name: String = str(season_names[i])
		_check_eq(engine.get_season_name(state.quarter), expected_name, "nombre de estación %d = %s" % [i + 1, expected_name])
		var expected_hud: String = "%s 1337 — Tesoro: 8000 oro — PG: 38/38" % expected_name
		_check_eq(engine.get_hud_text(), expected_hud, "HUD exacto en %s" % expected_name)
		var tint: Color = engine.get_season_tint()
		tints.append(tint)
		_check(tint.a > 0.03 and tint.a <= 0.2, "tinte %s sutil (alfa=%.2f)" % [expected_name, tint.a])
		var result: Dictionary = engine.end_turn()
		_check(bool(result.get("autosaved", false)), "autosave tras terminar %s" % expected_name)
		if i < 3:
			_check_eq(state.year, 1337, "año sigue 1337 tras trimestre %d" % (i + 1))
			_check_eq(state.quarter, i + 2, "avance a trimestre %d" % (i + 2))
			_check(not bool(result.get("year_ended", true)), "sin cierre de año tras trimestre %d" % (i + 1))
		else:
			_check_eq(state.year, 1338, "cuarto trimestre avanza a 1338")
			_check_eq(state.quarter, 1, "cuarto trimestre reinicia a Primavera")
			_check(bool(result.get("year_ended", false)), "cuarto trimestre cierra el año")
			_check_eq(int(result.get("closed_year", 0)), 1337, "año cerrado = 1337")
	var distinct: bool = true
	for i in range(tints.size()):
		for j in range(i + 1, tints.size()):
			if tints[i] == tints[j]:
				distinct = false
	_check(distinct, "los 4 tintes estacionales son distintos")


func _test_pg_formula() -> void:
	_begin("C2/M-02/M-03 · fórmula PG y presupuesto")
	_check_eq(TurnEngine.calculate_pg(0), 30, "PG(0)=30")
	_check_eq(TurnEngine.calculate_pg(79), 37, "PG(79)=37 (floor)")
	_check_eq(TurnEngine.calculate_pg(80), 38, "PG(80)=38")
	_check_eq(TurnEngine.calculate_pg(123), 42, "PG(123)=42")
	_check_eq(TurnEngine.calculate_pg(80, 5, 2), 41, "PG(80,+5,-2)=41")
	engine.start_new_game("francia", 1337, "principiante")
	_check_eq(engine.get_pg_max(), 38, "PG máximo inicial 38")
	state.pg_bonus = 4
	state.pg_penalties = 1
	_check_eq(engine.get_pg_max(), 41, "bonus y penalizaciones afectan PG")
	state.pg_bonus = 0
	state.pg_penalties = 0
	_check(engine.issue_order("orden_pg", 7, "Orden con coste"), "emitir orden con coste 7")
	_check_eq(engine.get_pg_remaining(), 31, "PG restante 31/38")
	_check_eq(engine.get_hud_text(), "Primavera 1337 — Tesoro: 8000 oro — PG: 31/38", "HUD refleja PG restante")
	_check(not engine.issue_order("orden_caro", 32, "Demasiado cara"), "orden de coste 32 rechazada con 31 PG")
	engine.begin_turn()
	_check_eq(engine.get_pg_remaining(), 38, "begin_turn repone el presupuesto de PG")


func _test_boolean_gating() -> void:
	_begin("C2/M-02 · gating booleano por trimestre")
	engine.start_new_game("francia", 1337, "principiante")
	engine.begin_turn()
	_check(engine.can_use_order("accion_consorte"), "orden disponible al inicio")
	_check(engine.issue_order("accion_consorte", 5, "Acción de consorte"), "primera emisión aceptada")
	_check(engine.is_order_used("accion_consorte"), "flag booleano de la orden queda marcado")
	_check(not engine.can_use_order("accion_consorte"), "orden no disponible en el mismo trimestre")
	_check(not engine.issue_order("accion_consorte", 5, "Repetición"), "repetición en el mismo trimestre rechazada")
	_check_eq(engine.get_turn_order_log().size(), 1, "registro del trimestre conserva una orden")
	engine.end_turn()
	_check(not engine.is_order_used("accion_consorte"), "gating limpio tras avanzar de trimestre")
	_check(engine.can_use_order("accion_consorte"), "misma orden disponible en el trimestre siguiente")
	_check(engine.issue_order("accion_consorte", 5, "Acción de consorte"), "emisión en el trimestre siguiente aceptada")
	_check_eq(engine.get_turn_order_log().size(), 1, "registro del nuevo trimestre empieza limpio")
	engine.end_turn()
	_check(state.used_orders.is_empty(), "flags booleanos vacíos tras end_turn")
	_check_eq(state.pg_spent, 0, "PG gastados reiniciados tras end_turn")


func _test_roundtrip_hash_exact() -> void:
	_begin("C7/M-17 · save→load roundtrip hash-exact")
	save.clear_all_saves()
	engine.start_new_game("francia", 2468, "principiante")
	state.treasury = 7654
	state.prestige = 93
	_check(engine.issue_order("orden_persistente", 4, "Preparar archivo"), "orden emitida antes de guardar")
	state.annual_notes.append("Nota anual de prueba")
	var before_json: String = state.canonical_json()
	var before_hash: String = state.canonical_hash()
	_check(not before_hash.is_empty(), "hash canónico no vacío")
	_check(save.save_game("slot_roundtrip"), "guardar slot_roundtrip")
	state.treasury = 1
	state.prestige = 1
	state.year = 1999
	state.quarter = 4
	state.used_orders.clear()
	state.order_log.clear()
	state.chronicle.append({"year": 1999, "title": "Basura", "lines": []})
	_check(save.load_game("slot_roundtrip"), "cargar slot_roundtrip")
	_check_eq(state.canonical_json(), before_json, "JSON canónico idéntico tras ida y vuelta")
	_check_eq(state.canonical_hash(), before_hash, "SHA-256 del estado idéntico tras ida y vuelta")
	_check_eq(state.treasury, 7654, "tesoro restaurado")
	_check_eq(state.prestige, 93, "prestigio restaurado")
	_check_eq(state.year, 1337, "año restaurado")
	_check(engine.is_order_used("orden_persistente"), "flag de orden restaurado en save válido")
	_check_eq(engine.get_turn_order_log().size(), 1, "registro de orden restaurado")
	var slots: Array = save.get_save_slots()
	var found_header: Dictionary = {}
	for info in slots:
		if str(info.get("slot", "")) == "slot_roundtrip":
			found_header = info
	_check(not found_header.is_empty(), "get_save_slots encuentra la ranura")
	_check_eq(int(found_header.get("version", -1)), SaveManager.SAVE_VERSION, "cabecera con versión")
	_check_eq(int(found_header.get("seed", 0)), 2468, "cabecera con semilla")
	_check_eq(str(found_header.get("player_faction", "")), "francia", "cabecera con facción jugadora")
	_check_eq(int(found_header.get("year", 0)), 1337, "cabecera con año")
	save.delete_save("slot_roundtrip")


func _test_multi_slot_and_autosave() -> void:
	_begin("C7/M-17 · multi-slot y autosave por trimestre")
	save.clear_all_saves()
	engine.start_new_game("francia", 101, "principiante")
	state.treasury = 1111
	_check(save.save_game("slot_1"), "guardar slot_1")
	state.treasury = 2222
	_check(save.save_game("slot_2"), "guardar slot_2")
	state.treasury = 3333
	_check(save.save_game("slot_3"), "guardar slot_3")
	var listed: Dictionary = {}
	for info in save.get_save_slots():
		listed[str(info.get("slot", ""))] = true
	_check(listed.has("slot_1") and listed.has("slot_2") and listed.has("slot_3"), "get_save_slots lista las 3 ranuras")
	_check(save.load_game("slot_2"), "cargar slot_2")
	_check_eq(state.treasury, 2222, "slot_2 restaura tesoro 2222")
	_check(save.load_game("slot_1"), "cargar slot_1")
	_check_eq(state.treasury, 1111, "slot_1 restaura tesoro 1111")
	_check(save.load_game("slot_3"), "cargar slot_3")
	_check_eq(state.treasury, 3333, "slot_3 restaura tesoro 3333")

	save.delete_save("autosave")
	engine.start_new_game("francia", 3333, "principiante")
	for i in range(4):
		var result: Dictionary = engine.end_turn()
		_check(bool(result.get("autosaved", false)), "autosave reportado al final del trimestre %d" % (i + 1))
		var path: String = save.get_save_path("autosave")
		_check(FileAccess.file_exists(path), "archivo autosave existe tras trimestre %d" % (i + 1))
		var autosave_info: Dictionary = save._read_header("autosave")
		_check_eq(int(autosave_info.get("version", -1)), SaveManager.SAVE_VERSION, "autosave con versión tras trimestre %d" % (i + 1))
		_check_eq(int(autosave_info.get("seed", 0)), 3333, "autosave conserva semilla")
		_check_eq(str(autosave_info.get("player_faction", "")), "francia", "autosave conserva facción jugadora")
		_check_eq(int(autosave_info.get("year", 0)), state.year, "autosave con año actual tras trimestre %d" % (i + 1))
		_check_eq(int(autosave_info.get("quarter", 0)), state.quarter, "autosave con trimestre actual tras trimestre %d" % (i + 1))
	_check(save.get_save_slots().size() >= 4, "4 ranuras disponibles (3 + autosave)")
	_check(save.load_game("autosave"), "cargar autosave")
	_check_eq(state.year, 1338, "autosave restaura año 1338")
	_check_eq(state.quarter, 1, "autosave restaura Primavera")
	save.clear_all_saves()


func _test_chronicle_and_legacy_defaults() -> void:
	_begin("C6/C7 · crónica anual persistida y defaults de saves antiguos")
	save.clear_all_saves()
	engine.start_new_game("francia", 4444, "principiante")
	var last_result: Dictionary = {}
	for i in range(4):
		last_result = engine.end_turn()
	_check(bool(last_result.get("year_ended", false)), "end_turn del cuarto trimestre cierra año")
	var categories: Array = last_result.get("categories", [])
	_check(categories.size() >= 5, "boletín contiene al menos 5 categorías")
	var nonempty: bool = true
	for category in categories:
		if typeof(category) != TYPE_DICTIONARY:
			nonempty = false
			continue
		var lines: Array = (category as Dictionary).get("lines", [])
		if lines.is_empty() or str(lines[0]).strip_edges() == "":
			nonempty = false
	_check(nonempty, "todas las categorías del boletín tienen texto")
	_check_eq(state.chronicle.size(), 1, "state.chronicle contiene una entrada anual")
	var entry: Dictionary = state.chronicle[0] if state.chronicle.size() > 0 else {}
	_check_eq(str(entry.get("title", "")), "Crónica del año 1337", "título Crónica del año 1337")
	_check((entry.get("lines", []) as Array).size() >= 5, "crónica conserva 4 notas estacionales y resumen")
	_check_eq(state.year, 1338, "estado avanza a 1338")
	_check(save.save_game("slot_chronicle"), "guardar partida con crónica")
	engine.start_new_game("francia", 5555, "principiante")
	_check(state.chronicle.is_empty(), "nueva partida parte sin crónica")
	_check(save.load_game("slot_chronicle"), "cargar partida con crónica")
	_check_eq(state.chronicle.size(), 1, "crónica persiste tras save→load")
	_check_eq(str(state.chronicle[0].get("title", "")), "Crónica del año 1337", "crónica restaurada conserva título")
	_check_eq(state.year, 1338, "año restaurado en la carga")
	save.delete_save("slot_chronicle")

	# Save legado: versión 0, sin chronicle, advisor_enabled, annual_notes ni gating.
	var legacy_state: Dictionary = state.to_dict()
	for missing_key in ["chronicle", "advisor_enabled", "annual_notes", "used_orders", "pg_spent", "order_log", "pg_bonus", "pg_penalties", "difficulty"]:
		legacy_state.erase(missing_key)
	legacy_state["quarter"] = 2
	legacy_state["prestige"] = 95
	legacy_state["treasury"] = 7000
	var legacy_payload: Dictionary = {
		"header": {"version": 0, "seed": 777, "player_faction": "francia", "year": 1337},
		"state": legacy_state,
	}
	var legacy_path: String = save.get_save_path("legacy_sin_cronica")
	var legacy_file: FileAccess = FileAccess.open(legacy_path, FileAccess.WRITE)
	_check(legacy_file != null, "puede escribirse fixture de save legado")
	if legacy_file != null:
		legacy_file.store_string(JSON.stringify(legacy_payload))
		legacy_file.close()
	ui.set_advisor_enabled(false)
	_check(save.load_game("legacy_sin_cronica"), "save legado sin chronicle carga correctamente")
	_check_eq(state.chronicle, [], "default chronicle=[] en save legado")
	_check_eq(state.advisor_enabled, true, "default advisor_enabled=true en save legado")
	_check_eq(ui.advisor_enabled, true, "UI sincroniza Consejero en save legado")
	_check_eq(state.used_orders, {}, "gating limpio en save legado")
	_check_eq(state.pg_spent, 0, "pg_spent=0 en save legado")
	_check_eq(state.order_log, [], "order_log=[] en save legado")
	_check_eq(state.annual_notes, [], "annual_notes=[] en save legado")
	_check_eq(state.difficulty, "principiante", "default difficulty=principiante")
	_check_eq(state.quarter, 2, "datos presentes del save legado se conservan")
	_check_eq(state.treasury, 7000, "tesoro del save legado se conserva")
	_check_eq(engine.get_pg_max(), 39, "PG se recalcula con prestigio del save legado")
	save.delete_save("legacy_sin_cronica")

	# Save legado sin cabecera: el propio JSON es el estado; debe listarse y cargar.
	var headerless_state: Dictionary = state.to_dict()
	for missing_key in ["chronicle", "advisor_enabled", "annual_notes", "used_orders", "pg_spent", "order_log", "pg_bonus", "pg_penalties", "difficulty"]:
		headerless_state.erase(missing_key)
	headerless_state["quarter"] = 3
	headerless_state["prestige"] = 100
	headerless_state["treasury"] = 6000
	headerless_state["year"] = 1337
	var headerless_path: String = save.get_save_path("legacy_sin_cabecera")
	var headerless_file: FileAccess = FileAccess.open(headerless_path, FileAccess.WRITE)
	_check(headerless_file != null, "puede escribirse fixture de save legado sin cabecera")
	if headerless_file != null:
		headerless_file.store_string(JSON.stringify(headerless_state))
		headerless_file.close()
	var listed: Dictionary = {}
	for slot_info in save.get_save_slots():
		if str((slot_info as Dictionary).get("slot", "")) == "legacy_sin_cabecera":
			listed = slot_info
	_check(not listed.is_empty(), "save legado sin cabecera aparece en get_save_slots")
	_check_eq(int(listed.get("version", -1)), 0, "cabecera sintetizada con versión 0")
	_check_eq(int(listed.get("quarter", -1)), 3, "cabecera sintetizada conserva trimestre")
	_check_eq(int(listed.get("year", -1)), 1337, "cabecera sintetizada conserva año")
	_check(save.load_game("legacy_sin_cabecera"), "save legado sin cabecera carga correctamente")
	_check_eq(state.chronicle, [], "default chronicle=[] en save sin cabecera")
	_check_eq(state.treasury, 6000, "tesoro del save sin cabecera se conserva")
	_check_eq(state.quarter, 3, "trimestre del save sin cabecera se conserva")
	_check_eq(engine.get_pg_max(), 40, "PG se recalcula con prestigio 100 del save sin cabecera")
	save.delete_save("legacy_sin_cabecera")
	save.delete_save("autosave")


func _test_help_and_advisor() -> void:
	_begin("C8/M-18 · ayuda contextual y Consejero conmutable")
	var required_keys: Array = ["main_menu", "world_map", "council", "family", "military", "economy", "diplomacy", "year_end"]
	_check(ui.get_help_keys().size() >= 8, "context_help.json tiene al menos 8 claves")
	var all_present: bool = true
	var all_text: bool = true
	for key in required_keys:
		if not ui.help_contexts.has(key):
			all_present = false
			continue
		if ui.get_help_title(str(key)) == "" or ui.get_help_text(str(key)) == "" or ui.get_advisor_text(str(key)) == "":
			all_text = false
	_check(all_present, "8 claves mínimas presentes: %s" % ", ".join(required_keys))
	_check(all_text, "cada clave mínima tiene título, texto y consejo")
	engine.start_new_game("francia", 1337, "principiante")
	ui.sync_from_state()
	_check_eq(ui.advisor_enabled, true, "Consejero activado por defecto en principiante")
	ui.set_advisor_enabled(false)
	_check_eq(ui.advisor_enabled, false, "set_advisor_enabled(false)")
	_check_eq(state.advisor_enabled, false, "toggle se refleja en State")
	ui.toggle_advisor()
	_check_eq(ui.advisor_enabled, true, "toggle_advisor reactiva")
	_check_eq(state.advisor_enabled, true, "State acompaña al toggle")
	ui.set_advisor_enabled(false)
	save.delete_save("slot_advisor")
	_check(save.save_game("slot_advisor"), "guardar Consejero desactivado")
	engine.start_new_game("francia", 1337, "principiante")
	ui.sync_from_state()
	_check_eq(ui.advisor_enabled, true, "nueva partida restablece Consejero activado")
	_check(save.load_game("slot_advisor"), "cargar partida con Consejero desactivado")
	_check_eq(ui.advisor_enabled, false, "carga sincroniza UI.advisor_enabled=false")
	_check_eq(state.advisor_enabled, false, "carga restaura State.advisor_enabled=false")
	save.delete_save("slot_advisor")
	ui.sync_from_state()
