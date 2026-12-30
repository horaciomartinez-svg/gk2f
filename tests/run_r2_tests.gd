extends SceneTree
## Harness R2 — Economía jugable GK2F. Aserciones numeradas R2-001…
## Uso: Godot --headless --path . --script res://tests/run_r2_tests.gd
## No modifica el harness R1 (tests/run_tests.gd); instancia las clases reales
## de los autoloads (incluido Economy) en /root.

const STATE_SCRIPT := preload("res://autoload/game_state.gd")
const SAVE_SCRIPT := preload("res://autoload/save_manager.gd")
const ENGINE_SCRIPT := preload("res://autoload/turn_engine.gd")
const ECONOMY_SCRIPT := preload("res://autoload/economy_system.gd")
const UI_SCRIPT := preload("res://autoload/ui_manager.gd")
const VALIDATOR_SCRIPT := preload("res://tests/r2/schema_validator.gd")

const DATA_DIR := "res://content/tsb/data/"
const SCHEMA_DIR := "res://content/tsb/schema/"
const TEXT_PATH := "res://content/tsb/text/es.json"
const MANIFEST_PATH := "res://content/tsb/IMPORT_MANIFEST.md"
const TSB_SRC_DIR := "C:/Proyectos/TSB/sovereigns-blood/data/"
const ANCHORS := {"grano": 10, "pescado": 12, "sal": 15, "madera": 15, "lana": 25, "vino": 30, "hierro": 35, "pieles": 40, "armas": 60, "caballos": 60, "seda": 70, "especias": 80}
const ERROR_CODES := ["no_game", "invalid_faction", "invalid_region", "invalid_good", "invalid_craft", "invalid_quantity", "invalid_improvement", "invalid_destination", "same_region", "foreign_region", "same_craft", "already_built", "in_queue", "no_merchants", "market_closed", "insufficient_gold", "insufficient_stock", "insufficient_pg", "order_used", "volume_exceeded", "insufficient_capital", "not_built", "pending_build", "disabled", "campaign_only", "invalid_argument"]

var state: GameState
var save: SaveManager
var engine: TurnEngine
var eco: EconomySystem
var ui: UIManager
var validator: RefCounted

var _num: int = 0
var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _begin(title: String) -> void:
	print("\n=== R2 TEST: %s ===" % title)


func _emit(ok: bool, name: String, detail: String = "") -> void:
	_num += 1
	if ok:
		_passed += 1
		print("  PASS [R2-%03d] %s" % [_num, name])
	else:
		_failed += 1
		var line: String = "[R2-%03d] %s%s" % [_num, name, (" — " + detail) if detail != "" else ""]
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
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _validate_file(data_name: String, schema_name: String) -> Array:
	var data: Variant = _read_json(DATA_DIR + data_name)
	var schema: Variant = _read_json(SCHEMA_DIR + schema_name)
	return validator.validate(data, schema)


func _reset_campaign(seed_value: int = 1337) -> void:
	engine.start_new_game("france", seed_value, "principiante")


func _get_regions_raw() -> Array:
	var raw: Variant = _read_json(DATA_DIR + "regions.json")
	if typeof(raw) == TYPE_DICTIONARY:
		var value: Variant = (raw as Dictionary).get("regions", [])
		if typeof(value) == TYPE_ARRAY:
			return value
	return []


func _get_factions_raw() -> Array:
	var raw: Variant = _read_json(DATA_DIR + "factions.json")
	if typeof(raw) == TYPE_DICTIONARY:
		var value: Variant = (raw as Dictionary).get("factions", [])
		if typeof(value) == TYPE_ARRAY:
			return value
	return []


func _pip(x: float, y: float, poly: Array) -> bool:
	var inside: bool = false
	var n: int = poly.size()
	var j: int = n - 1
	for i in range(n):
		var pi: Array = poly[i]
		var pj: Array = poly[j]
		var xi: float = float(pi[0])
		var yi: float = float(pi[1])
		var xj: float = float(pj[0])
		var yj: float = float(pj[1])
		if ((yi > y) != (yj > y)) and (x < (xj - xi) * (y - yi) / (yj - yi + 0.0000000001) + xi):
			inside = not inside
		j = i
	return inside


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
	var ui_node: Node = UI_SCRIPT.new()
	ui_node.name = "UI"
	root.add_child(ui_node)
	await process_frame
	state = root.get_node("State") as GameState
	save = root.get_node("Save") as SaveManager
	engine = root.get_node("Engine") as TurnEngine
	eco = root.get_node("Economy") as EconomySystem
	ui = root.get_node("UI") as UIManager
	if state == null or save == null or engine == null or eco == null or ui == null:
		print("R2_HARNESS_FATAL: autoloads ausentes")
		quit(1)
		return

	_test_content_pack()
	_test_prices_and_production()
	_test_market()
	_test_crafts()
	_test_best_trade()
	_test_end_to_end()
	_test_expedition()
	_test_build()
	_test_ai_economy()
	_test_rng_save_v2()
	_test_v1_migration()
	_test_legacy_no_economy()
	_test_art()
	_test_governance()

	print("\n=== R2 HARNESS SUMMARY ===")
	print("PASS=%d FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		for failure in _failures:
			print("FAILED: %s" % failure)
		print("R2_HARNESS_FAILED")
		quit(1)
		return
	print("R2_HARNESS_OK")
	quit(0)


# ---------------------------------------------------------------------------
# C1 — content pack, schemas, manifiesto
# ---------------------------------------------------------------------------

func _test_content_pack() -> void:
	_begin("C1/C7 · content pack TSB-2, schemas 2020-12, textos y manifiesto")
	var schemas: Dictionary = {
		"goods.json": "goods.schema.json",
		"culture_zones.json": "culture_zones.schema.json",
		"economy.json": "economy.schema.json",
		"factions.json": "factions.schema.json",
		"regions.json": "regions.schema.json",
		"campaigns.json": "campaigns.schema.json",
	}
	for data_name in schemas.keys():
		var errors: Array = _validate_file(str(data_name), str(schemas[data_name]))
		_check(errors.is_empty(), "schema 2020-12 válido para %s%s" % [str(data_name), "" if errors.is_empty() else " — " + str(errors[0])])
	var text_raw: Variant = _read_json(TEXT_PATH)
	var text_schema: Variant = _read_json(SCHEMA_DIR + "text.schema.json")
	var text_errors: Array = validator.validate(text_raw, text_schema)
	_check(text_errors.is_empty(), "schema 2020-12 válido para text/es.json%s" % ("" if text_errors.is_empty() else " — " + str(text_errors[0])))
	_check(FileAccess.file_exists(SCHEMA_DIR + "art_manifest.schema.json"), "schema art_manifest.schema.json presente")

	# Goods: 12 anclas exactas
	var goods_raw: Dictionary = _read_json(DATA_DIR + "goods.json")
	var goods: Array = goods_raw.get("goods", [])
	_check_eq(goods.size(), 12, "12 bienes en goods.json")
	var seen: Dictionary = {}
	for gv in goods:
		var g: Dictionary = gv
		var gid: String = str(g.get("id", ""))
		seen[gid] = true
		_check_eq(int(g.get("base_price", -1)), int(ANCHORS.get(gid, -2)), "precio base ancla de %s = %s" % [gid, str(ANCHORS.get(gid, "?"))])
	_check_eq(seen.size(), 12, "los 12 ids de bien son únicos")
	var expected_order: Array = ["grano", "pescado", "sal", "madera", "lana", "vino", "hierro", "pieles", "armas", "caballos", "seda", "especias"]
	_check_eq(eco.get_good_ids(), expected_order, "orden de bienes estable y determinista")

	# Zonas culturales
	var zones_raw: Dictionary = _read_json(DATA_DIR + "culture_zones.json")
	_check_close(float(zones_raw.get("interzonal_surcharge", 0.0)), 0.20, 0.0001, "recargo interzonal 0,20 en culture_zones.json")
	var zones: Array = zones_raw.get("zones", [])
	_check_eq(zones.size(), 6, "6 zonas culturales")
	var zones_ok: bool = true
	for zv in zones:
		var z: Dictionary = zv
		if (z.get("goods_factors", {}) as Dictionary).size() != 12:
			zones_ok = false
	_check(zones_ok, "cada zona cultural define los 12 factores de bien")

	# Facciones
	var factions_raw: Array = _get_factions_raw()
	_check_eq(factions_raw.size(), 14, "14 facciones activas en la campaña 1337")
	var playable: Array = []
	var faction_ids: Dictionary = {}
	var faction_capital_ok: bool = true
	var faction_econ_ok: bool = true
	for fv in factions_raw:
		var f: Dictionary = fv
		var fid: String = str(f.get("id", ""))
		faction_ids[fid] = true
		if bool(f.get("playable", false)):
			playable.append(fid)
		if int(f.get("merchants", 0)) < 1 or int(f.get("treasury", 0)) <= 0:
			faction_econ_ok = false
	_check_eq(playable, ["france"], "única facción jugable: Francia")
	_check(faction_econ_ok, "todas las facciones tienen tesoro y mercaderes iniciales positivos")

	# Regiones
	var regions: Array = _get_regions_raw()
	_check_eq(regions.size(), 47, "47 regiones en el mapa de campaña")
	var by_id: Dictionary = {}
	for rv in regions:
		var r: Dictionary = rv
		by_id[str(r.get("id", ""))] = r
	_check_eq(by_id.size(), 47, "ids de región únicos")
	var owners_ok: bool = true
	var capital_ok: bool = true
	for fv in factions_raw:
		var f: Dictionary = fv
		var cap: String = str(f.get("capital", ""))
		var fid: String = str(f.get("id", ""))
		if not by_id.has(cap) or str((by_id[cap] as Dictionary).get("faction", "")) != fid:
			capital_ok = false
		for rv in regions:
			var r: Dictionary = rv
			if str(r.get("faction", "")) == fid:
				owners_ok = true
	_check(capital_ok, "la capital de cada facción es una región propia")
	var symmetric: bool = true
	var refs_ok: bool = true
	var no_self: bool = true
	var adjacency_total: int = 0
	for rv in regions:
		var r: Dictionary = rv
		for av in (r.get("adjacent", []) as Array):
			adjacency_total += 1
			var a: String = str(av)
			if a == str(r.get("id", "")):
				no_self = false
			if not by_id.has(a):
				refs_ok = false
			elif not ((by_id[a] as Dictionary).get("adjacent", []) as Array).has(r.get("id", "")):
				symmetric = false
	_check(symmetric, "todas las adyacencias son simétricas")
	_check(refs_ok and no_self, "adyacencias válidas y sin auto-referencias")
	_check_eq(adjacency_total, 130, "130 referencias de adyacencia (65 enlaces)")
	# conectividad
	var visited: Dictionary = {}
	var stack: Array = [str((regions[0] as Dictionary).get("id", ""))]
	while not stack.is_empty():
		var cur: String = str(stack.pop_back())
		if visited.has(cur):
			continue
		visited[cur] = true
		for av in ((by_id[cur] as Dictionary).get("adjacent", []) as Array):
			if not visited.has(str(av)):
				stack.append(str(av))
	_check_eq(visited.size(), 47, "grafo de regiones conexo")
	var polygons_ok: bool = true
	var labels_ok: bool = true
	var fields_ok: bool = true
	var buildings_ok: bool = true
	var map_info: Dictionary = (_read_json(DATA_DIR + "regions.json") as Dictionary).get("map", {})
	var map_w: float = float(map_info.get("width", 1000))
	var map_h: float = float(map_info.get("height", 760))
	for rv in regions:
		var r: Dictionary = rv
		if not ["plains", "forest", "mountain", "coast", "city"].has(str(r.get("terrain", ""))):
			fields_ok = false
		if not ["occidental", "iberica", "italiana", "balcanica", "esteparia", "mameluca"].has(str(r.get("culture", ""))):
			fields_ok = false
		if not ["cfb", "dfb", "dfc", "csa", "bsk", "bwh"].has(str(r.get("koeppen", ""))):
			fields_ok = false
		if not faction_ids.has(str(r.get("faction", ""))):
			fields_ok = false
		var poly: Array = r.get("polygon", [])
		if poly.size() < 3:
			polygons_ok = false
		for pt in poly:
			var p: Array = pt
			if float(p[0]) < 0.0 or float(p[0]) > map_w or float(p[1]) < 0.0 or float(p[1]) > map_h:
				polygons_ok = false
		var lp: Array = r.get("label_pos", [])
		if lp.size() != 2 or not _pip(float(lp[0]), float(lp[1]), poly):
			labels_ok = false
		for b in (r.get("initial_buildings", []) as Array):
			if not ["granary", "market", "workshops"].has(str(b)):
				buildings_ok = false
	_check(fields_ok, "terreno, cultura, Köppen y facción válidos en las 47 regiones")
	_check(polygons_ok, "polígonos completos y dentro del lienzo 1000×760")
	_check(labels_ok, "label_pos de cada región cae dentro de su polígono")
	_check(buildings_ok, "initial_buildings solo usa mejoras R2")

	# Campañas
	var campaigns_raw: Dictionary = _read_json(DATA_DIR + "campaigns.json")
	_check_eq(campaigns_raw.get("enabled_campaigns", []), ["dos_coronas_1337"], "campaigns.json: enabled_campaigns = [dos_coronas_1337]")
	_check_eq(GameState.ENABLED_CAMPAIGNS, ["dos_coronas_1337"], "GameState.ENABLED_CAMPAIGNS = [dos_coronas_1337]")
	_check_eq(eco._economy.get("enabled_campaigns", []), ["dos_coronas_1337"], "economy.json: enabled_campaigns coherente")
	var frozen_ok: bool = true
	var enabled_count: int = 0
	for cv in (campaigns_raw.get("campaigns", []) as Array):
		var c: Dictionary = cv
		if bool(c.get("enabled", false)):
			enabled_count += 1
		if int(c.get("start_year", 0)) in [1402, 1453] and (bool(c.get("enabled", false)) or not bool(c.get("frozen", false))):
			frozen_ok = false
	_check_eq(enabled_count, 1, "solo una campaña está habilitada")
	_check(frozen_ok, "escenarios 1402 y 1453 congelados (enabled=false, frozen=true)")

	# Textos y claves
	var sections: Dictionary = (text_raw as Dictionary).get("sections", {})
	var required_sections: Array = ["common", "council", "screens", "goods", "crafts", "improvements", "terrain", "bulletin", "events", "errors", "help", "campaigns"]
	var missing_sections: Array = []
	for s in required_sections:
		if not sections.has(s):
			missing_sections.append(s)
	_check(missing_sections.is_empty(), "text/es.json tiene todas las secciones requeridas%s" % ("" if missing_sections.is_empty() else " — faltan " + str(missing_sections)))
	var goods_text_ok: bool = true
	for gid in expected_order:
		if str(eco.text("goods.%s.name" % gid)) == "goods.%s.name" % gid:
			goods_text_ok = false
	_check(goods_text_ok, "nombres de los 12 bienes externalizados en es.json")
	var crafts_text_ok: bool = true
	for cid in ["agriculture", "crafts", "commerce"]:
		if eco.text("crafts.%s.name" % cid) == "crafts.%s.name" % cid:
			crafts_text_ok = false
	_check(crafts_text_ok, "nombres de los 3 oficios externalizados en es.json")
	var improvements_text_ok: bool = true
	for iid in ["granary", "market", "workshops", "roads"]:
		if eco.text("improvements.%s.name" % iid) == "improvements.%s.name" % iid or eco.text("improvements.%s.effect" % iid) == "improvements.%s.effect" % iid:
			improvements_text_ok = false
	_check(improvements_text_ok, "nombres y efectos de las 4 mejoras externalizados")
	var errors_text_ok: bool = true
	for code in ERROR_CODES:
		var value: String = eco.text("errors.%s" % code)
		if value == "errors.%s" % code or value.strip_edges() == "":
			errors_text_ok = false
	_check(errors_text_ok, "todos los códigos de error del motor tienen texto en es.json")
	var help_keys: Array = ["economy", "market", "crafts", "expedition", "build"]
	var help_ok: bool = true
	for hk in help_keys:
		if eco.text("help.%s.title" % hk) == "help.%s.title" % hk or eco.text("help.%s.text" % hk) == "help.%s.text" % hk or eco.text("help.%s.advisor" % hk) == "help.%s.advisor" % hk:
			help_ok = false
	_check(help_ok, "ayuda y Consejero externalizados para economía, mercado, oficios, expedición y construcción")
	var expedition_help: String = eco.text("help.expedition.text")
	_check(expedition_help.contains("PASO 1") and expedition_help.contains("PASO 2") and expedition_help.contains("PASO 3"), "la ayuda «?» de expedición es un paso a paso (PASO 1/2/3)")
	var council_actions_ok: bool = true
	for a in ["market", "crafts", "expedition", "build"]:
		if eco.text("council.economy.actions.%s.label" % a) == "council.economy.actions.%s.label" % a or eco.text("council.economy.actions.%s.description" % a) == "council.economy.actions.%s.description" % a:
			council_actions_ok = false
	_check(council_actions_ok, "etiquetas y descripciones de las 4 acciones de Economía externalizadas")

	# Manifiesto de importación
	_check(FileAccess.file_exists(MANIFEST_PATH), "content/tsb/IMPORT_MANIFEST.md existe")
	var manifest: String = FileAccess.get_file_as_string(MANIFEST_PATH) if FileAccess.file_exists(MANIFEST_PATH) else ""
	var dest_hashes_ok: bool = true
	for data_name in ["regions.json", "factions.json", "goods.json", "economy.json", "culture_zones.json", "campaigns.json"]:
		var actual_hash: String = FileAccess.get_sha256(DATA_DIR + data_name)
		if not manifest.contains(actual_hash):
			dest_hashes_ok = false
	_check(dest_hashes_ok, "IMPORT_MANIFEST.md contiene el SHA-256 actual de los 6 datasets")
	var source_checked: bool = false
	var source_hashes_ok: bool = true
	for name in ["regions.json", "map_borders.json", "factions.json"]:
		var src_path: String = TSB_SRC_DIR + name
		if FileAccess.file_exists(src_path):
			source_checked = true
			if not manifest.contains(FileAccess.get_sha256(src_path)):
				source_hashes_ok = false
	if source_checked:
		_check(source_hashes_ok, "IMPORT_MANIFEST.md contiene el SHA-256 de origen de los 3 archivos TSB transferidos")
	else:
		_check(manifest.contains("SHA-256 origen"), "IMPORT_MANIFEST.md declara hashes de origen (TSB no accesible en este entorno)")
	_check(not manifest.contains("REA_GK2_report.md") or manifest.contains("No se leyó"), "el manifiesto deja constancia de que no se leyó REA")
	var ui_files_ok: bool = true
	for ui_path in ["res://ui/screens/market_screen.gd", "res://ui/screens/crafts_screen.gd", "res://ui/screens/expedition_screen.gd", "res://ui/screens/build_screen.gd"]:
		if not FileAccess.file_exists(ui_path):
			ui_files_ok = false
	_check(ui_files_ok, "existen las 4 pantallas nuevas de Economía")


# ---------------------------------------------------------------------------
# C2 — precios, producción, mejor comercio
# ---------------------------------------------------------------------------

func _test_prices_and_production() -> void:
	_begin("C2 · paridad económica: precios, recargo interzonal, producción, mejor comercio")
	_reset_campaign(1337)
	_check(state.is_campaign, "start_new_game('france') inicia la campaña TSB-2")
	_check_eq(state.campaign_id, "dos_coronas_1337", "campaign_id = dos_coronas_1337")
	_check_eq(state.regions.size(), 47, "estado de campaña con 47 regiones")
	_check_eq(state.get_owned_region_count(), 6, "Francia posee 6 regiones en 1337")
	_check_eq(state.treasury, 8000, "tesoro inicial de Francia = 8000")
	_check_eq(state.prestige, 80, "prestigio inicial de Francia = 80")
	_check_eq(engine.get_pg_remaining(), 38, "PG iniciales = 38/38")
	_check_eq(engine.get_hud_text(), "Primavera 1337 — Tesoro: 8000 oro — PG: 38/38", "HUD inicial de campaña idéntico a R1")
	var hub: String = eco.get_market_hub("france")
	_check_eq(hub, "region_ile_de_france", "centro de mercado de Francia = Isla de Francia")
	var expected_prices: Dictionary = {"grano": 10.0, "pescado": 13.2, "sal": 15.0, "madera": 15.0, "lana": 28.75, "vino": 34.65, "hierro": 36.75, "pieles": 40.0, "armas": 69.0, "caballos": 60.0, "seda": 75.6, "especias": 86.4}
	for gid in expected_prices.keys():
		_check_close(eco.get_market_price(str(gid), hub), float(expected_prices[gid]), 0.001, "precio regional de %s en Isla de Francia = %.2f" % [str(gid), float(expected_prices[gid])])
	_check(absf(eco.get_market_price("seda", hub) - eco.get_market_price("seda", "region_roma")) > 0.01, "seda importada cotiza distinto según zona de mercado")
	_check_close(eco.get_market_price("grano", "region_burgos"), 8.55, 0.001, "grano en Burgos (ibérica, bsk) = 8,55 oro")
	_check_close(eco.get_trade_price("grano", "region_ile_de_france", "region_burgos"), 10.26, 0.001, "grano interzonal occidental→ibérica = 10,26 oro")
	_check_close(eco.get_trade_price("grano", "region_toledo", "region_burgos"), 8.55, 0.001, "grano intrazonal ibérica→ibérica = 8,55 oro (sin recargo)")
	_check_close(eco.get_trade_price("grano", "region_ile_de_france", "region_burgos") / eco.get_trade_price("grano", "region_toledo", "region_burgos"), 1.2, 0.0001, "recargo interzonal exacto = ×1,20 con cifras")

	# Producción por oficios × terreno × cultura × Köppen × mejoras
	_check_eq(eco.get_region_production("region_ile_de_france"), {"goods": {"seda": 2, "especias": 1}, "gold": 18, "craft": "commerce"}, "producción de Isla de Francia: comercio (2 seda, 1 especias, 18 oro con mercado)")
	_check_eq(eco.get_region_production("region_normandia"), {"goods": {"grano": 14, "sal": 1, "lana": 6, "vino": 4}, "gold": 0, "craft": "agriculture"}, "producción de Normandía: agricultura + granero (+25 % grano)")
	_check_eq(eco.get_region_production("region_borgona"), {"goods": {"madera": 10, "hierro": 2, "pieles": 5, "armas": 2, "caballos": 1}, "gold": 0, "craft": "crafts"}, "producción de Borgoña: artesanía (bosque, occidental, cfb)")

	# Mejor comercio
	var best: Dictionary = eco.get_best_trade("region_ile_de_france", "region_burgos", 4, 1000)
	_check(bool(best.get("ok", false)), "get_best_trade devuelve una operación para Isla de Francia → Burgos")
	_check_eq(str(best.get("good_id", "")), "caballos", "mejor bien determinista: caballos")
	_check_close(float(best.get("origin_price", 0.0)), 60.0, 0.001, "precio origen de caballos = 60 oro")
	_check_close(float(best.get("destination_price", 0.0)), 91.08, 0.001, "precio destino de caballos = 91,08 oro (ibérica, bsk, ×1,20)")
	_check_eq(int(best.get("units", 0)), 16, "unidades: 4 mercaderes × 4 = 16")
	_check_eq(int(best.get("capital_used", 0)), 960, "capital usado = 960 oro")
	_check_eq(int(best.get("revenue", 0)), 1457, "ingreso estimado = 1457 oro")
	_check_eq(int(best.get("gross_profit", 0)), 497, "margen bruto = 497 oro")
	_check_close(float(best.get("risk", 0.0)), 0.2, 0.0001, "riesgo Isla de Francia → Burgos = 0,20")
	_check_eq(int(best.get("expected_profit", 0)), 302, "beneficio esperado = 302 oro")
	var same: Dictionary = eco.get_best_trade("region_ile_de_france", "region_ile_de_france", 4, 1000)
	_check_eq(str(same.get("reason", "")), "same_region", "get_best_trade rechaza origen = destino")
	var poor: Dictionary = eco.get_best_trade("region_ile_de_france", "region_burgos", 4, 5)
	_check_eq(str(poor.get("reason", "")), "insufficient_capital", "get_best_trade rechaza capital insuficiente")
	var estimate: Dictionary = eco.estimate_expedition("france", "region_ile_de_france", "region_burgos", 4, 1000)
	_check_eq(int(estimate.get("expected_profit", -1)), 302, "estimate_expedition coincide con get_best_trade")
	_check_eq(int(estimate.get("available_merchants", 0)), 4, "estimate_expedition informa 4 mercaderes disponibles")


# ---------------------------------------------------------------------------
# C2/C3 — mercado
# ---------------------------------------------------------------------------

func _test_market() -> void:
	_begin("C2/C3 · mercado bloqueado sin mercaderes, compra/venta real, gating y PG")
	_reset_campaign(1337)
	var hub: String = eco.get_market_hub("france")
	# Mercado cerrado antes de abrir
	var closed: Dictionary = eco.buy_good("france", hub, "grano", 1)
	_check_eq(str(closed.get("reason", "")), "market_closed", "comprar con el mercado cerrado se rechaza (market_closed)")
	# Sin mercaderes: no se gasta PG
	var faction: Dictionary = state.get_faction("france")
	var saved_merchants: int = int(faction.get("merchants", 0))
	faction["merchants"] = 0
	var blocked: Dictionary = eco.open_market("france")
	_check_eq(str(blocked.get("reason", "")), "no_merchants", "abrir mercado sin mercaderes devuelve no_merchants")
	_check_eq(engine.get_pg_remaining(), 38, "el intento bloqueado no gasta PG")
	_check(not engine.is_order_used("economy_market"), "el intento bloqueado no marca la orden")
	faction["merchants"] = saved_merchants

	var opened: Dictionary = eco.open_market("france")
	_check(bool(opened.get("ok", false)), "abrir mercado con mercaderes y PG suficientes funciona")
	_check_eq(engine.get_pg_remaining(), 37, "abrir mercado consume 1 PG (38→37)")
	_check(engine.is_order_used("economy_market"), "la orden economy_market queda marcada en el trimestre")
	_check(eco.is_market_open("france"), "el mercado queda abierto para el trimestre")
	var again: Dictionary = eco.open_market("france")
	_check_eq(str(again.get("reason", "")), "order_used", "segunda apertura en el mismo trimestre rechazada por gating")
	_check_eq(engine.get_pg_remaining(), 37, "el rechazo de gating no gasta PG adicional")

	var stock_before: int = eco.get_stock("france", "grano")
	var treasury_before: int = state.treasury
	var buy: Dictionary = eco.buy_good("france", hub, "grano", 2)
	_check(bool(buy.get("ok", false)), "comprar 2 grano en el mercado abierto funciona")
	_check_eq(int(buy.get("cost", 0)), 20, "coste de compra: 2 × 10 = 20 oro")
	_check_eq(state.treasury, treasury_before - 20, "la compra resta 20 oro al tesoro")
	_check_eq(eco.get_stock("france", "grano"), stock_before + 2, "la compra suma 2 al stock de grano")
	var sell: Dictionary = eco.sell_good("france", hub, "grano", 3)
	_check(bool(sell.get("ok", false)), "vender 3 grano en el mercado abierto funciona")
	_check_eq(int(sell.get("income", 0)), 30, "ingreso de venta: 3 × 10 = 30 oro")
	_check_eq(state.treasury, treasury_before - 20 + 30, "la venta suma 30 oro al tesoro")
	_check_eq(eco.get_stock("france", "grano"), stock_before + 2 - 3, "la venta resta 3 al stock de grano")
	var too_many: Dictionary = eco.buy_good("france", hub, "grano", 21)
	_check_eq(str(too_many.get("reason", "")), "volume_exceeded", "volumen máximo = mercaderes × 5 = 20: 21 se rechaza")
	var too_few: Dictionary = eco.sell_good("france", hub, "grano", 20)
	_check_eq(str(too_few.get("reason", "")), "insufficient_stock", "vender más que el stock se rechaza (insufficient_stock)")
	var foreign: Dictionary = eco.buy_good("france", "region_londres", "grano", 1)
	_check_eq(str(foreign.get("reason", "")), "foreign_region", "operar en región ajena se rechaza (foreign_region)")
	var bad_good: Dictionary = eco.buy_good("france", hub, "oro", 1)
	_check_eq(str(bad_good.get("reason", "")), "invalid_good", "bien inexistente se rechaza (invalid_good)")
	var zero: Dictionary = eco.buy_good("france", hub, "grano", 0)
	_check_eq(str(zero.get("reason", "")), "invalid_quantity", "cantidad 0 se rechaza (invalid_quantity)")
	var ledger: Dictionary = eco.get_ledger()
	_check_eq(int(ledger.get("market_buy_gold", 0)), 20, "ledger: compras de mercado = 20 oro")
	_check_eq(int(ledger.get("market_sell_gold", 0)), 30, "ledger: ventas de mercado = 30 oro")
	# La venta de caballos importados: precio 60 en origen (occidental) y 60 en mercado (occidental no nativo? caballos origin occidental sí)
	_check_close(eco.get_market_price("caballos", hub), 60.0, 0.001, "precio de caballos en el mercado de Francia = 60 oro")


# ---------------------------------------------------------------------------
# C3 — oficios
# ---------------------------------------------------------------------------

func _test_crafts() -> void:
	_begin("C3 · asignar oficios: solo regiones propias, coste PG y efecto en producción")
	_reset_campaign(1337)
	var prod_before: Dictionary = eco.get_region_production("region_borgona")
	_check_eq(int(prod_before.get("gold", -1)), 0, "Borgoña antes: artesanía sin oro de comercio")
	var r: Dictionary = eco.assign_craft("france", "region_borgona", "agriculture")
	_check(bool(r.get("ok", false)), "asignar agricultura a Borgoña funciona")
	_check_eq(engine.get_pg_remaining(), 37, "asignar oficio consume 1 PG (38→37)")
	_check_eq(str(state.get_region("region_borgona").get("craft", "")), "agriculture", "el oficio de Borgoña queda en agriculture")
	_check(engine.is_order_used("economy_jobs:region_borgona"), "gating por región: economy_jobs:region_borgona marcado")
	var prod_after: Dictionary = eco.get_region_production("region_borgona")
	_check_eq(prod_after, {"goods": {"grano": 7, "sal": 1, "lana": 3, "vino": 2}, "gold": 0, "craft": "agriculture"}, "producción de Borgoña tras asignar agricultura (bosque/cfb, granero +25 %)")
	var second: Dictionary = eco.assign_craft("france", "region_borgona", "crafts")
	_check_eq(str(second.get("reason", "")), "order_used", "segunda asignación en la misma región y trimestre se rechaza por gating")
	_check_eq(engine.get_pg_remaining(), 37, "el rechazo por gating no gasta PG")
	var foreign: Dictionary = eco.assign_craft("france", "region_londres", "crafts")
	_check_eq(str(foreign.get("reason", "")), "foreign_region", "reasignar una región de facción ajena se rechaza (foreign_region)")
	_check_eq(engine.get_pg_remaining(), 37, "el rechazo en región ajena no gasta PG")
	_check_eq(str(state.get_region("region_londres").get("craft", "")), "commerce", "la región ajena conserva su oficio original")
	var same: Dictionary = eco.assign_craft("france", "region_normandia", "agriculture")
	_check_eq(str(same.get("reason", "")), "same_craft", "asignar el mismo oficio actual se rechaza (same_craft)")
	var invalid: Dictionary = eco.assign_craft("france", "region_normandia", "mineria")
	_check_eq(str(invalid.get("reason", "")), "invalid_craft", "oficio inexistente se rechaza (invalid_craft)")
	_check_eq(engine.get_pg_remaining(), 37, "los rechazos no consumen PG")
	# Cambiar en otra región propia sí funciona dentro de las PG
	var other: Dictionary = eco.assign_craft("france", "region_flandes", "crafts")
	_check(bool(other.get("ok", false)), "asignar artesanía a Flandes funciona en el mismo trimestre")
	_check_eq(engine.get_pg_remaining(), 36, "cada región propia consume su propio PG (37→36)")


# ---------------------------------------------------------------------------
# C2/C3 — mejor comercio y flujo end-to-end
# ---------------------------------------------------------------------------

func _test_best_trade() -> void:
	_begin("C2 · función de mejor comercio y estimación de expedición")
	_reset_campaign(1337)
	var best: Dictionary = eco.get_best_trade("region_ile_de_france", "region_el_cairo", 4, 1000)
	_check(bool(best.get("ok", false)), "mejor comercio Isla de Francia → El Cairo calculable")
	_check_eq(str(best.get("good_id", "")), "especias", "mejor bien hacia El Cairo: especias")
	_check_eq(int(best.get("expected_profit", 0)), 810, "beneficio esperado hacia El Cairo = 810 oro")
	_check_close(float(best.get("risk", 0.0)), 0.22, 0.0001, "riesgo hacia El Cairo = 0,22")
	var unknown: Dictionary = eco.get_best_trade("region_ile_de_france", "region_inexistente", 4, 1000)
	_check_eq(str(unknown.get("reason", "")), "invalid_region", "get_best_trade rechaza destino inexistente")
	# Caminos: el riesgo baja un 20 % por región con caminos
	state.get_region("region_ile_de_france")["buildings"].append("roads")
	var risk_origin_road: float = eco._expedition_risk("region_ile_de_france", "region_burgos")
	_check_close(risk_origin_road, 0.16, 0.0001, "un camino en origen reduce el riesgo un 20 % (0,20→0,16)")
	state.get_region("region_burgos")["buildings"].append("roads")
	var risk_both: float = eco._expedition_risk("region_ile_de_france", "region_burgos")
	_check_close(risk_both, 0.128, 0.0001, "caminos en origen y destino aplican ambos factores (0,16×0,8=0,128)")
	state.get_region("region_ile_de_france")["buildings"].erase("roads")
	state.get_region("region_burgos")["buildings"].erase("roads")


func _test_end_to_end() -> void:
	_begin("C3/C4 · trimestre completo: mercado + producción + mantenimiento + boletín + eventos")
	_reset_campaign(1337)
	var hub: String = eco.get_market_hub("france")
	_check(bool(eco.open_market("france").get("ok", false)), "abrir mercado en el trimestre")
	_check(bool(eco.buy_good("france", hub, "grano", 2).get("ok", false)), "comprar grano antes de cerrar el trimestre")
	_check(bool(eco.sell_good("france", hub, "grano", 3).get("ok", false)), "vender grano antes de cerrar el trimestre")
	var stock_before: Dictionary = {}
	for gid in eco.get_good_ids():
		stock_before[gid] = eco.get_stock("france", str(gid))
	var treasury_before_end: int = state.treasury
	var result: Dictionary = engine.end_turn()
	_check(not result.is_empty(), "end_turn devuelve boletín")
	var econ: Dictionary = result.get("economy_result", {})
	_check(not econ.is_empty(), "el boletín incluye economy_result")
	var categories: Array = result.get("categories", [])
	_check_eq(categories.size(), 5, "boletín conserva 5 categorías")
	var titles: Array = []
	var income_lines: Array = []
	var event_lines: Array = []
	for cv in categories:
		var c: Dictionary = cv
		titles.append(str(c.get("title", "")))
		if str(c.get("id", "")) == "income_expenses":
			income_lines = c.get("lines", [])
		if str(c.get("id", "")) == "events":
			event_lines = c.get("lines", [])
	_check_eq(titles, ["Ingresos y gastos", "Apoyo", "Acciones", "Corte", "Eventos"], "títulos de las 5 categorías del boletín R2")
	var income_text: String = "\n".join(income_lines)
	_check(income_text.contains("Producción del trimestre:"), "«Ingresos y gastos» muestra la producción real de bienes")
	_check(income_text.contains("Oro de comercio producido: +18 oro"), "«Ingresos y gastos» muestra el oro de comercio (18)")
	_check(income_text.contains("Mercado: ventas +30 oro · compras −20 oro"), "«Ingresos y gastos» desglosa compras y ventas de mercado")
	# R7 §5: Francia arranca con un ejército inicial (army_home_france, 3 batallones);
	# su mantenimiento (10 oro/ejército + 2 oro/unidad = 16) se suma a los 134 de economía.
	_check(income_text.contains("Salarios y mantenimiento: −150 oro"), "«Ingresos y gastos» descuenta salarios/mantenimiento (150 = 134 economía + 16 ejército inicial R7)")
	_check(income_text.contains("Construcción: −0 oro"), "«Ingresos y gastos» incluye construcción")
	_check(income_text.contains("Resultado del trimestre:"), "«Ingresos y gastos» incluye resultado y tesoro")
	var events: Array = econ.get("events", [])
	_check_eq(events.size(), 1, "un evento económico por trimestre")
	_check(["abundancia", "escasez", "feria", "calma"].has(str(events[0].get("id", ""))), "evento económico válido del catálogo RNG")
	_check_eq(event_lines.size(), 1, "«Eventos» del boletín contiene el evento del trimestre")
	_check(str(event_lines[0]) != "", "el texto del evento no está vacío")
	_check_eq(state.economy.get("event_log", []).size(), 1, "event_log registra el evento")
	# Producción entra al stock
	var produced: Dictionary = econ.get("production", {})
	_check_eq(int(produced.get("seda", 0)), 2, "producción total: seda +2")
	_check_eq(int(produced.get("especias", 0)), 1, "producción total: especias +1")
	_check_eq(int(produced.get("grano", 0)), 37, "producción total: grano +37")
	var stock_ok: bool = true
	for gid in produced.keys():
		var expected_stock: int = int(stock_before.get(gid, 0)) + int(produced.get(gid, 0))
		if eco.get_stock("france", str(gid)) != expected_stock:
			stock_ok = false
	_check(stock_ok, "cada bien producido se suma al stock de Francia")
	# Tesoro = tesoro previo + resultado neto del ledger
	var ledger: Dictionary = econ.get("ledger", {})
	var net: int = int(ledger.get("production_gold", 0)) + int(ledger.get("market_sell_gold", 0)) - int(ledger.get("market_buy_gold", 0)) + int(ledger.get("expedition_income", 0)) - int(ledger.get("expedition_capital", 0)) - int(ledger.get("construction_gold", 0)) - int(ledger.get("upkeep_gold", 0)) + int(ledger.get("event_gold", 0))
	_check_eq(state.treasury, 8000 + net, "tesoro = tesoro inicial del trimestre (8000) + resultado del ledger")
	_check_eq(int(ledger.get("upkeep_gold", 0)), 150, "R7: mantenimiento del trimestre = 150 oro (134 economía + 16 ejército inicial)")
	_check_eq(int(econ.get("production_gold", -1)), 18, "oro de comercio de producción = 18")
	_check(bool(result.get("autosaved", false)), "autosave tras resolver el trimestre")
	_check_eq(state.used_orders.size(), 0, "begin_turn limpia el gating tras el trimestre")
	_check_eq(engine.get_pg_remaining(), 38, "los PG se renuevan al trimestre siguiente")
	_check_eq(int(eco.get_ledger().get("production_gold", 0)), 0, "el ledger se reinicia para el trimestre nuevo")


# ---------------------------------------------------------------------------
# C3 — expedición
# ---------------------------------------------------------------------------

func _test_expedition() -> void:
	_begin("C3/C4 · expedición guiada en 3 pasos y resolución a los N=2 trimestres")
	_reset_campaign(1337)
	var origin: String = eco.get_market_hub("france")
	var dest: String = "region_burgos"
	var estimate: Dictionary = eco.estimate_expedition("france", origin, dest, 2, 500)
	_check(bool(estimate.get("ok", false)), "estimación de expedición con 2 mercaderes y 500 oro")
	_check_eq(str(estimate.get("good_id", "")), "caballos", "mejor bien para 2 mercaderes/500 oro: caballos")
	_check_eq(int(estimate.get("units", 0)), 8, "unidades estimadas = 8")
	_check_eq(int(estimate.get("capital_used", 0)), 480, "capital usado estimado = 480 oro")
	_check_eq(int(estimate.get("expected_profit", 0)), 151, "beneficio esperado = 151 oro")
	var treasury_before: int = state.treasury
	var sent: Dictionary = eco.send_expedition("france", origin, dest, 2, 500)
	_check(bool(sent.get("ok", false)), "enviar expedición funciona")
	_check_eq(engine.get_pg_remaining(), 36, "enviar expedición consume 2 PG (38→36)")
	_check_eq(state.treasury, treasury_before - 480, "el capital usado (480) se descuenta del tesoro")
	_check(engine.is_order_used("economy_expedition"), "gating economy_expedition marcado")
	_check_eq(eco.get_available_merchants("france"), 2, "2 mercaderes quedan reservados (4→2 disponibles)")
	_check_eq(eco.get_active_expeditions("france").size(), 1, "1 expedición activa")
	var exp: Dictionary = eco.get_active_expeditions("france")[0]
	_check_eq(int(exp.get("return_turn", -1)), 2, "return_turn = turno actual (0) + 2")
	_check_eq(str(sent.get("return_label", "")), "Otoño 1337", "retorno indicado: Otoño 1337")
	var second: Dictionary = eco.send_expedition("france", origin, dest, 1, 200)
	_check_eq(str(second.get("reason", "")), "order_used", "segunda expedición en el mismo trimestre rechazada por gating")
	_check_eq(eco.get_available_merchants("france"), 2, "el rechazo no reserva mercaderes adicionales")

	var r1: Dictionary = engine.end_turn()
	_check_eq((r1.get("economy_result", {}) as Dictionary).get("expeditions", []).size(), 0, "tras Q1 la expedición sigue activa (no resuelve aún)")
	_check_eq(eco.get_active_expeditions("france").size(), 1, "expedición activa tras Q1")
	var r2: Dictionary = engine.end_turn()
	_check_eq((r2.get("economy_result", {}) as Dictionary).get("expeditions", []).size(), 0, "tras Q2 la expedición sigue activa")
	_check_eq(eco.get_active_expeditions("france").size(), 1, "expedición activa tras Q2")
	var r3: Dictionary = engine.end_turn()
	var exp_results: Array = (r3.get("economy_result", {}) as Dictionary).get("expeditions", [])
	_check_eq(exp_results.size(), 1, "tras Q3 (N=2) la expedición se resuelve")
	_check_eq(eco.get_active_expeditions("france").size(), 0, "no quedan expediciones activas")
	_check_eq(eco.get_available_merchants("france"), 4, "los 2 mercaderes quedan libres al retorno")
	var outcome: Dictionary = exp_results[0]
	var outcome_kind: String = str(outcome.get("outcome", ""))
	_check(["gold", "goods", "failure"].has(outcome_kind), "resultado de expedición en {oro, mercancías, pérdida}")
	var returned_gold: int = int(outcome.get("gold_returned", 0))
	var returned_goods: Dictionary = outcome.get("goods_returned", {})
	if outcome_kind == "goods":
		_check(int(returned_goods.get("caballos", 0)) == 8, "retorno en mercancías: +8 caballos al stock")
	else:
		_check(returned_gold > 0, "retorno en oro: tesoro incrementado")
	var ledger3: Dictionary = (r3.get("economy_result", {}) as Dictionary).get("ledger", {})
	_check_eq(int(ledger3.get("expedition_income", -1)), returned_gold, "ledger de Q3: retornos de expedición = oro devuelto")
	var bull3: Array = r3.get("categories", [])
	var exp_line: String = ""
	for cv in bull3:
		var c: Dictionary = cv
		if str(c.get("id", "")) == "income_expenses":
			for line in (c.get("lines", []) as Array):
				if str(line).contains("Expediciones:"):
					exp_line = str(line)
	_check(exp_line.contains("Expediciones: capital −0 oro · retornos +%d oro" % returned_gold), "el boletín de Q3 muestra capital −0 y el retorno de la expedición")
	# La orden vuelve a estar disponible en Q4
	_check(not engine.is_order_used("economy_expedition"), "gating de expedición limpio para el trimestre siguiente")


# ---------------------------------------------------------------------------
# C3 — construcción
# ---------------------------------------------------------------------------

func _test_build() -> void:
	_begin("C3 · construir: coste oro+PG, cola visible, gating y efecto al terminar")
	_reset_campaign(1337)
	# Rechazos
	var foreign: Dictionary = eco.queue_build("france", "region_londres", "granary")
	_check_eq(str(foreign.get("reason", "")), "foreign_region", "construir en región ajena se rechaza (foreign_region)")
	var built: Dictionary = eco.queue_build("france", "region_ile_de_france", "market")
	_check_eq(str(built.get("reason", "")), "already_built", "mejora ya construida se rechaza (already_built)")
	var invalid: Dictionary = eco.queue_build("france", "region_borgona", "castle")
	_check_eq(str(invalid.get("reason", "")), "invalid_improvement", "mejora fuera de R2 se rechaza (invalid_improvement)")
	var saved_treasury: int = state.treasury
	state.treasury = 100
	var poor: Dictionary = eco.queue_build("france", "region_bretana", "granary")
	state.treasury = saved_treasury
	_check_eq(str(poor.get("reason", "")), "insufficient_gold", "oro insuficiente se rechaza (insufficient_gold)")
	_check_eq(engine.get_pg_remaining(), 38, "los rechazos de construcción no consumen PG")
	var prod_before: Dictionary = eco.get_region_production("region_borgona")
	_check_eq(int((prod_before.get("goods", {}) as Dictionary).get("madera", 0)), 10, "Borgoña antes de talleres: madera 10")
	var treasury_before: int = state.treasury
	var queued: Dictionary = eco.queue_build("france", "region_borgona", "workshops")
	_check(bool(queued.get("ok", false)), "iniciar talleres en Borgoña funciona")
	_check_eq(engine.get_pg_remaining(), 35, "construir talleres consume 3 PG (38→35)")
	_check_eq(state.treasury, treasury_before - 500, "construir talleres descuenta 500 oro")
	var region: Dictionary = state.get_region("region_borgona")
	_check_eq((region.get("build_queue", []) as Array).size(), 1, "la cola de obra de Borgoña tiene 1 entrada")
	_check_eq(int((region.get("build_queue", [])[0] as Dictionary).get("remaining_quarters", 0)), 3, "talleres: 3 trimestres de obra")
	_check(not (region.get("buildings", []) as Array).has("workshops"), "la mejora aún no está activa mientras está en cola")
	var dup: Dictionary = eco.queue_build("france", "region_borgona", "workshops")
	_check_eq(str(dup.get("reason", "")), "in_queue", "repetir la misma mejora en cola se rechaza (in_queue)")
	_check_eq(engine.get_pg_remaining(), 35, "el rechazo in_queue no gasta PG")
	var ledger: Dictionary = eco.get_ledger()
	_check_eq(int(ledger.get("construction_gold", 0)), 500, "ledger: construcción = 500 oro en el trimestre")

	var q1: Dictionary = engine.end_turn()
	region = state.get_region("region_borgona")
	_check_eq(int(((region.get("build_queue", []) as Array)[0] as Dictionary).get("remaining_quarters", 0)), 2, "tras Q1 quedan 2 trimestres de talleres")
	_check(not (region.get("buildings", []) as Array).has("workshops"), "tras Q1 talleres aún no está activo")
	_check_eq(int((((q1.get("economy_result", {}) as Dictionary).get("production", {}) as Dictionary)).get("madera", 0)), 10, "Q1: madera de Borgoña sigue en 10 (sin talleres)")
	var q2: Dictionary = engine.end_turn()
	region = state.get_region("region_borgona")
	_check_eq(int(((region.get("build_queue", []) as Array)[0] as Dictionary).get("remaining_quarters", 0)), 1, "tras Q2 queda 1 trimestre de talleres")
	_check_eq(int((((q2.get("economy_result", {}) as Dictionary).get("production", {}) as Dictionary)).get("madera", 0)), 10, "Q2: madera sigue en 10 (obra sin terminar)")
	var q3: Dictionary = engine.end_turn()
	region = state.get_region("region_borgona")
	_check_eq((region.get("build_queue", []) as Array).size(), 0, "tras Q3 la cola de talleres queda vacía")
	_check((region.get("buildings", []) as Array).has("workshops"), "tras Q3 talleres pasa a edificios construidos")
	var completed: Array = (q3.get("economy_result", {}) as Dictionary).get("completed_builds", [])
	_check_eq(completed.size(), 1, "Q3 informa 1 obra terminada")
	_check_eq(str((completed[0] as Dictionary).get("improvement", "")), "workshops", "obra terminada: workshops")
	var q3_prod: Dictionary = (q3.get("economy_result", {}) as Dictionary).get("production", {})
	_check_eq(int(q3_prod.get("madera", 0)), 12, "Q3: madera pasa a 12 con talleres activos (9,9×1,25=12,375→12)")
	_check_eq(int(q3_prod.get("hierro", 0)), 3, "Q3: hierro pasa a 3 (2×1,25=2,5→3)")
	_check_eq(int(q3_prod.get("pieles", 0)), 6, "Q3: pieles pasa a 6 (5×1,25=6,25→6)")
	var q3_event: Array = []
	for cv in (q3.get("categories", []) as Array):
		var c: Dictionary = cv
		if str(c.get("id", "")) == "events":
			q3_event = c.get("lines", [])
	var q3_events_text: String = "\n".join(q3_event)
	_check(q3_events_text.contains("Obras terminadas: Talleres (Borgoña)"), "el boletín de Q3 anuncia la obra terminada con el nombre de la región")


# ---------------------------------------------------------------------------
# C8 — IA económica mínima
# ---------------------------------------------------------------------------

func _test_ai_economy() -> void:
	_begin("C8 · facciones IA: economía mínima automática (producen y comercian)")
	_reset_campaign(1337)
	var ai_ids: Array = []
	for fid in state.factions.keys():
		if str(fid) != "france" and not state.get_owned_region_ids(str(fid)).is_empty():
			ai_ids.append(str(fid))
	_check(ai_ids.size() >= 10, "hay al menos 10 facciones IA con regiones")
	var initial_treasury: Dictionary = {}
	var initial_stock_total: Dictionary = {}
	for fid in ai_ids:
		initial_treasury[fid] = int(state.get_faction(fid).get("treasury", 0))
		var total: int = 0
		for gid in eco.get_good_ids():
			total += eco.get_stock(fid, str(gid))
		initial_stock_total[fid] = total
	var last_result: Dictionary = {}
	for i in range(6):
		last_result = engine.end_turn()
	var ai_report: Dictionary = (last_result.get("economy_result", {}) as Dictionary).get("ai", {})
	_check(ai_report.size() == ai_ids.size(), "el reporte de IA cubre todas las facciones con regiones")
	var treasury_changed: int = 0
	var stock_changed: int = 0
	for fid in ai_ids:
		if int(state.get_faction(fid).get("treasury", 0)) != int(initial_treasury[fid]):
			treasury_changed += 1
		var total: int = 0
		for gid in eco.get_good_ids():
			total += eco.get_stock(fid, str(gid))
		if total != int(initial_stock_total[fid]):
			stock_changed += 1
	_check(treasury_changed >= 3, "tras 6 trimestres al menos 3 facciones IA cambian su tesoro")
	_check(stock_changed >= 3, "tras 6 trimestres al menos 3 facciones IA cambian su stock")
	_check_eq(state.player_faction, "france", "la IA no cambia la facción jugadora")
	var england_report: Dictionary = ai_report.get("england", {})
	_check(int(england_report.get("upkeep", 0)) > 0, "la IA paga mantenimiento según sus regiones/edificios")
	_check(int(england_report.get("production", {}).get("gold", -1)) >= 0, "la IA produce bienes y/o oro con la misma función")
	# Determinismo: reiniciar y repetir 6 turnos da los mismos tesoros IA
	_reset_campaign(1337)
	for i in range(6):
		engine.end_turn()
	_check_eq(int(initial_treasury.get("england", 0)), 9000, "tesoro inicial de Inglaterra = 9000")
	# Comprobar que las reglas IA son deterministas comparando dos partidas frescas
	_reset_campaign(1337)
	for i in range(4):
		engine.end_turn()
	var treasury_a: Dictionary = {}
	for fid in ai_ids:
		treasury_a[fid] = int(state.get_faction(fid).get("treasury", 0))
	_reset_campaign(1337)
	for i in range(4):
		engine.end_turn()
	var deterministic: bool = true
	for fid in ai_ids:
		if int(state.get_faction(fid).get("treasury", 0)) != int(treasury_a[fid]):
			deterministic = false
	_check(deterministic, "la economía IA es determinista: dos partidas con la misma semilla dan los mismos tesoros")


# ---------------------------------------------------------------------------
# C5 — RNG persistido y save v2
# ---------------------------------------------------------------------------

func _test_rng_save_v2() -> void:
	_begin("C5 · RNG persistido, save v2, secuencia idéntica tras save→load")
	save.clear_all_saves()
	_reset_campaign(2027)
	# R3: el prompt exige SAVE_VERSION = 3; la comprobación de versión se adapta
	# al contrato vigente (el resto del harness R2 permanece intacto).
	# R7: el contrato vigente es v6 (asignación de población por región).
	_check_eq(SaveManager.SAVE_VERSION, 6, "SAVE_VERSION = 6 (R7)")
	_check(state.rng_state != "", "nueva partida inicializa rng_state")
	var events_no_load: Array = []
	for i in range(3):
		var r: Dictionary = engine.end_turn()
		var evs: Array = (r.get("economy_result", {}) as Dictionary).get("events", [])
		events_no_load.append(str(evs[0].get("id", "")) if not evs.is_empty() else "")
	var saved_hash: String = state.canonical_hash()
	var saved_rng_state: String = state.rng_state
	var saved_rng_pos: int = state.rng_position
	_check(saved_rng_pos > 0, "rng_position avanza con eventos/expediciones (pos=%d)" % saved_rng_pos)
	_check(bool(save.save_game("r2_rng")), "guardar partida con RNG y economía")
	var header_info: Dictionary = save._read_header("r2_rng")
	_check_eq(int(header_info.get("version", -1)), 6, "cabecera del save nuevo: versión 6 (R7)")
	for i in range(4):
		var r: Dictionary = engine.end_turn()
		var evs: Array = (r.get("economy_result", {}) as Dictionary).get("events", [])
		events_no_load.append(str(evs[0].get("id", "")) if not evs.is_empty() else "")
	var hash_no_load: String = state.canonical_hash()
	# Cargar el save y continuar
	_check(bool(save.load_game("r2_rng")), "cargar el save v2")
	_check_eq(state.canonical_hash(), saved_hash, "roundtrip save→load del estado R2: hash canónico idéntico")
	_check_eq(state.rng_state, saved_rng_state, "load restaura rng_state exacto")
	_check_eq(state.rng_position, saved_rng_pos, "load restaura rng_position exacto")
	_check_eq(state.quarter, 4, "save cargado en el trimestre esperado (Invierno 1337)")
	_check_eq(engine.get_hud_text(), "Invierno 1337 — Tesoro: %d oro — PG: 38/38" % state.treasury, "estado restaurado en Invierno 1337 con HUD coherente con el tesoro")
	var events_after_load: Array = []
	for i in range(4):
		var r: Dictionary = engine.end_turn()
		var evs: Array = (r.get("economy_result", {}) as Dictionary).get("events", [])
		events_after_load.append(str(evs[0].get("id", "")) if not evs.is_empty() else "")
	var hash_after_load: String = state.canonical_hash()
	_check_eq(events_after_load, events_no_load.slice(3), "continuar tras cargar reproduce la misma secuencia de eventos que sin cargar")
	_check_eq(hash_after_load, hash_no_load, "hash final idéntico: cargar y continuar = no cargar")
	_check_eq(state.economy.get("event_log", []).size(), 7, "event_log acumula 7 eventos tras 3+4 trimestres")
	_check_eq(int(state.economy.get("event_log", []).size()), 7, "el event_log sobrevive al save→load")

	# RNG transversal: dos extracciones seguidas tras cargar = mismas que sin cargar
	save.delete_save("r2_rng")
	save.delete_save("autosave")
	_reset_campaign(2027)
	for i in range(3):
		engine.end_turn()
	save.save_game("r2_rng")
	var a1: float = engine.rng_float()
	var a2: float = engine.rng_float()
	save.load_game("r2_rng")
	var b1: float = engine.rng_float()
	var b2: float = engine.rng_float()
	_check(a1 == b1 and a2 == b2, "rng_float reproduce la misma secuencia tras recargar")
	save.delete_save("r2_rng")
	save.delete_save("autosave")


func _test_v1_migration() -> void:
	_begin("C5 · migración v1→v2 con un save v1 real archivado de gk2f-r1 (cabecera 1, sin campos R2)")
	save.clear_all_saves()
	var fixture_path: String = "res://tests/fixtures/r2_save_v1_real.json"
	_check(FileAccess.file_exists(fixture_path), "fixture de save v1 real archivado (generado con el tag gk2f-r1)")
	var fixture_raw: Variant = _read_json(fixture_path)
	var fixture_payload: Dictionary = fixture_raw if typeof(fixture_raw) == TYPE_DICTIONARY else {}
	var fixture_header: Dictionary = fixture_payload.get("header", {}) if typeof(fixture_payload.get("header", {})) == TYPE_DICTIONARY else {}
	_check_eq(int(fixture_header.get("version", -1)), 1, "el fixture v1 real declara cabecera versión 1")
	# Guardar la secuencia inicial del RNG para semilla 777 en el camino R1.
	engine.start_new_game("francia", 777, "principiante")
	var fresh_rng_state: String = state.rng_state
	var path: String = save.get_save_path("r2_v1_real")
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	_check(file != null, "puede escribirse el fixture de save v1 real")
	if file != null:
		file.store_string(FileAccess.get_file_as_string(fixture_path))
		file.close()
	var slots: Array = save.get_save_slots()
	var listed_version: int = -1
	for s in slots:
		if str((s as Dictionary).get("slot", "")) == "r2_v1_real":
			listed_version = int((s as Dictionary).get("version", -1))
	_check_eq(listed_version, 1, "el save v1 real aparece listado con versión 1")
	_check(bool(save.load_game("r2_v1_real")), "un save v1 real carga en R2")
	_check_eq(state.campaign_id, "muestra_r1", "save v1 sin campaign_id → camino de muestra R1")
	_check_eq(state.is_campaign, false, "save v1 no se convierte en campaña TSB-2")
	_check_eq(state.rng_state, fresh_rng_state, "save v1: RNG re-sembrado con la semilla 777")
	_check_eq(state.rng_position, 0, "save v1: rng_position inicial = 0")
	_check(state.economy.has("stock"), "save v1: economy.stock inicializado por defaults")
	var stock_ok: bool = true
	for gid in eco.get_good_ids():
		if eco.get_stock("francia", str(gid)) != 12:
			stock_ok = false
	_check(stock_ok, "save v1: stock inicial de 12 unidades por bien para la facción jugadora")
	var craft_defaults_ok: bool = true
	for rid in state.get_owned_region_ids("francia"):
		var r: Dictionary = state.get_region(str(rid))
		if str(r.get("craft", "")) == "" or not r.has("buildings") or not r.has("build_queue"):
			craft_defaults_ok = false
	_check(craft_defaults_ok, "save v1: regiones propias reciben oficio, edificios y cola por defecto")
	_check_eq(int(state.quarter), 3, "save v1: el trimestre guardado se conserva")
	_check_eq(state.treasury, 8000, "save v1: el tesoro guardado se conserva")
	save.delete_save("r2_v1_real")
	save.delete_save("autosave")


func _test_legacy_no_economy() -> void:
	_begin("C5/C3 · partida de muestra R1 / save v1: Economía deshabilitada, sin gasto de PG ni oro")
	save.clear_all_saves()
	engine.start_new_game("francia", 777, "principiante")
	_check_eq(state.is_campaign, false, "la partida de muestra R1 no es campaña TSB-2")
	var faction_id: String = state.player_faction
	var owned: Array = state.get_owned_region_ids(faction_id)
	var region_id: String = str(owned[0]) if owned.size() > 0 else ""
	var other_region: String = ""
	for rid in state.regions.keys():
		if str(rid) != region_id:
			other_region = str(rid)
			break
	var pg_before: int = engine.get_pg_remaining()
	var gold_before: int = state.treasury
	var craft_before: String = str(state.get_region(region_id).get("craft", ""))
	var queue_before: int = (state.get_region(region_id).get("build_queue", []) as Array).size()
	var target_craft: String = "commerce" if craft_before != "commerce" else "agriculture"
	var res_market: Dictionary = eco.open_market(faction_id)
	var res_craft: Dictionary = eco.assign_craft(faction_id, region_id, target_craft)
	var res_exp: Dictionary = eco.send_expedition(faction_id, region_id, other_region, 1, 50)
	var res_build: Dictionary = eco.queue_build(faction_id, region_id, "roads")
	_check_eq(str(res_market.get("reason", "")), "campaign_only", "muestra R1: abrir mercado se rechaza con campaign_only")
	_check_eq(str(res_craft.get("reason", "")), "campaign_only", "muestra R1: asignar oficio se rechaza con campaign_only")
	_check_eq(str(res_exp.get("reason", "")), "campaign_only", "muestra R1: enviar expedición se rechaza con campaign_only")
	_check_eq(str(res_build.get("reason", "")), "campaign_only", "muestra R1: construir se rechaza con campaign_only")
	_check_eq(engine.get_pg_remaining(), pg_before, "muestra R1: ninguna acción de Economía gasta PG")
	_check_eq(state.treasury, gold_before, "muestra R1: ninguna acción de Economía gasta oro")
	_check_eq(str(state.get_region(region_id).get("craft", "")), craft_before, "muestra R1: no se reasigna el oficio")
	_check_eq((state.get_region(region_id).get("build_queue", []) as Array).size(), queue_before, "muestra R1: no se encola ninguna obra")
	save.delete_save("autosave")


# ---------------------------------------------------------------------------
# C6 — arte OMG, manifiesto y aprobación
# ---------------------------------------------------------------------------

func _image_size(abs_path: String) -> Vector2i:
	var image: Image = Image.new()
	var err: int = image.load(abs_path)
	if err != OK:
		return Vector2i.ZERO
	return Vector2i(image.get_width(), image.get_height())


func _test_art() -> void:
	_begin("C6/C10 · arte original OMG: 14 assets, manifiesto, aprobación y uso en UI")
	var art_dir: String = "res://content/tsb/art/"
	var manifest_path: String = art_dir + "manifest.json"
	_check(FileAccess.file_exists(manifest_path), "content/tsb/art/manifest.json existe")
	var manifest_raw: Variant = _read_json(manifest_path)
	var manifest_schema: Variant = _read_json(SCHEMA_DIR + "art_manifest.schema.json")
	var errors: Array = validator.validate(manifest_raw, manifest_schema)
	_check(errors.is_empty(), "manifiesto de arte válido contra art_manifest.schema.json%s" % ("" if errors.is_empty() else " — " + str(errors[0])))
	if typeof(manifest_raw) != TYPE_DICTIONARY or not errors.is_empty():
		return
	var manifest: Dictionary = manifest_raw
	var assets: Array = manifest.get("assets", [])
	var r2_assets: Array = []
	var extra_assets: Array = []
	for av0 in assets:
		if typeof(av0) == TYPE_DICTIONARY and str((av0 as Dictionary).get("kind", "")) == "court_portrait":
			extra_assets.append(av0)
		else:
			r2_assets.append(av0)
	# R2: los 14 assets originales siguen siendo 14; los court_portrait del encargo
	# de arte posterior (encargo R4-retratos-corte) se validan aparte y no alteran R2.
	_check_eq(r2_assets.size(), 14, "manifiesto con 14 assets aprobados de R2 (+ %d court_portrait del encargo de arte)" % extra_assets.size())
	_check_eq((manifest.get("rejected", []) as Array).size(), 0, "sin assets rechazados en R2")
	var kind_counts: Dictionary = {}
	var batch_counts: Dictionary = {}
	var all_approved: bool = true
	var all_author: bool = true
	var files_ok: bool = true
	var sha_ok: bool = true
	var dims_ok: bool = true
	var prompt_ok: bool = true
	var no_forbidden: bool = true
	var model_ok: bool = true
	var icons_cover: Dictionary = {}
	var icon_ids_expected: Array = ["grano", "pescado", "sal", "madera", "lana", "vino", "hierro", "pieles", "armas", "caballos", "seda", "especias"]
	for av in assets:
		var a: Dictionary = av
		var kind: String = str(a.get("kind", ""))
		# Validación común a todos los assets OMG (R2 + court_portrait).
		if str(a.get("author", "")) != "OMG generado":
			all_author = false
		if str(a.get("model", "")) != "openrouter/openai/gpt-image-2.5-flare":
			model_ok = false
		var rel_path: String = str(a.get("path", ""))
		var abs_path: String = ProjectSettings.globalize_path(art_dir + rel_path)
		if not FileAccess.file_exists(abs_path):
			files_ok = false
		else:
			if FileAccess.get_sha256(abs_path) != str(a.get("sha256", "")):
				sha_ok = false
			var size: Vector2i = _image_size(abs_path)
			if size.x != int(a.get("width", -1)) or size.y != int(a.get("height", -1)):
				dims_ok = false
		var prompt: String = str(a.get("prompt", ""))
		if prompt.length() < 40:
			prompt_ok = false
		var lower_prompt: String = prompt.to_lower()
		for forbidden in ["koei", "genghis", "gk2", "khan", "firaxis", "sid meier"]:
			if lower_prompt.contains(forbidden):
				no_forbidden = false
		if kind == "court_portrait":
			continue
		kind_counts[kind] = int(kind_counts.get(kind, 0)) + 1
		var batch: String = str(a.get("batch", ""))
		batch_counts[batch] = int(batch_counts.get(batch, 0)) + 1
		if not bool(a.get("approved", false)):
			all_approved = false
		if kind == "goods_icon":
			icons_cover[str(a.get("good_id", ""))] = true
	_check_eq(kind_counts, {"goods_icon": 12, "market_background": 1, "advisor_portrait": 1}, "reparto de assets: 12 íconos + 1 fondo + 1 retrato")
	_check_eq(batch_counts, {"a": 12, "b": 1, "c": 1}, "lotes aprobados a=12, b=1, c=1")
	_check(all_approved and all_author, "los 14 assets de R2 están aprobados y firmados como «OMG generado»")
	_check(model_ok, "todos los assets OMG usan el modelo aprobado openrouter/openai/gpt-image-2.5-flare")
	_check(files_ok, "los archivos de arte OMG existen en content/tsb/art/")
	_check(sha_ok, "el SHA-256 de los archivos de arte OMG coincide con el manifiesto")
	_check(dims_ok, "dimensiones de los archivos de arte OMG coinciden con el manifiesto")
	_check(prompt_ok and no_forbidden, "prompts completos y sin referencias a Koei/GK2/franquicias")
	var goods_raw: Dictionary = _read_json(DATA_DIR + "goods.json")
	var goods_ids: Array = []
	if typeof(goods_raw.get("goods", [])) == TYPE_ARRAY:
		for g in (goods_raw.get("goods", []) as Array):
			if typeof(g) == TYPE_DICTIONARY:
				goods_ids.append(str((g as Dictionary).get("id", "")))
	goods_ids.sort()
	var icon_ids: Array = icons_cover.keys()
	icon_ids.sort()
	_check(icon_ids == goods_ids, "los 12 íconos cubren exactamente los 12 bienes del content pack")
	_check_eq(_image_size(ProjectSettings.globalize_path(art_dir + "market_bg.png")), Vector2i(1920, 1080), "fondo de mercado final: 1920×1080")
	_check_eq(_image_size(ProjectSettings.globalize_path(art_dir + "icons/grano.png")), Vector2i(1024, 1024), "ícono de bien: 1024×1024")
	_check_eq(_image_size(ProjectSettings.globalize_path(art_dir + "advisor_economy.png")), Vector2i(1024, 1024), "retrato del Consejero: 1024×1024")
	var approvals_ok: bool = true
	for lot in ["lot_a", "lot_b", "lot_c"]:
		var approval_path: String = "res://docs/qa/evidence/r2/art_previews/%s/approval.json" % lot
		if not FileAccess.file_exists(approval_path):
			approvals_ok = false
			continue
		var approval: Variant = _read_json(approval_path)
		if typeof(approval) != TYPE_DICTIONARY or not bool((approval as Dictionary).get("approved", false)):
			approvals_ok = false
		if not FileAccess.file_exists("res://docs/qa/evidence/r2/art_previews/%s/prompts.json" % lot):
			approvals_ok = false
	_check(approvals_ok, "art_previews/ conserva prompts.json y approval.json con aprobado=true para los 3 lotes")
	var previews_ok: bool = true
	for gid in icon_ids_expected:
		if not FileAccess.file_exists("res://docs/qa/evidence/r2/art_previews/lot_a/icons/%s.png" % gid):
			previews_ok = false
	if not FileAccess.file_exists("res://docs/qa/evidence/r2/art_previews/lot_b/market_bg.png") or not FileAccess.file_exists("res://docs/qa/evidence/r2/art_previews/lot_b/market_bg_1920x1080.png"):
		previews_ok = false
	if not FileAccess.file_exists("res://docs/qa/evidence/r2/art_previews/lot_c/advisor_economy.png"):
		previews_ok = false
	_check(previews_ok, "los previews de los 3 lotes están archivados en docs/qa/evidence/r2/art_previews/")
	# Uso real en UI: el smoke R2 comprueba fondo, 12 iconos, retrato y franja del boletín;
	# aquí se comprueba que las pantallas referencian las rutas/constantes de arte.
	var market_src: String = FileAccess.get_file_as_string("res://ui/screens/market_screen.gd")
	var bulletin_src: String = FileAccess.get_file_as_string("res://ui/screens/bulletin_screen.gd")
	var ui_src: String = FileAccess.get_file_as_string("res://autoload/ui_manager.gd")
	_check(market_src.contains("market_bg.png") and market_src.contains("icon"), "la pantalla de mercado referencia el fondo y los íconos OMG")
	_check(bulletin_src.contains("BulletinIcon_") and bulletin_src.contains("BulletinProductionIcons"), "el boletín integra los íconos OMG de producción")
	_check(ui_src.contains("ADVISOR_PORTRAIT_PATH") and ui_src.contains("advisor_economy.png"), "el Consejero de economía integra su retrato OMG")


# ---------------------------------------------------------------------------
# C10 — gobierno mínimo
# ---------------------------------------------------------------------------

func _test_governance() -> void:
	_begin("C10 · reglas inmutables (comprobaciones automatizables)")
	_check(not FileAccess.file_exists("res://REA_GK2_report.md"), "REA_GK2_report.md no está en la raíz del repo")
	_check(not FileAccess.file_exists("res://docs/REA_GK2_report.md"), "REA_GK2_report.md no está en docs/")
	var council_raw: Dictionary = _read_json("res://data/council_actions.json")
	var phases_ok: bool = true
	for mv in (council_raw.get("ministries", []) as Array):
		var m: Dictionary = mv
		var mid: String = str(m.get("id", ""))
		if mid in ["family", "military", "diplomacy"] and not str(m.get("phase", "")) in ["R3", "R4"]:
			phases_ok = false
		for av in (m.get("actions", []) as Array):
			var a: Dictionary = av
			if mid in ["family", "military", "diplomacy"] and not str(a.get("phase", "")) in ["R3", "R4"]:
				phases_ok = false
	_check(phases_ok, "Militar, Familia y Diplomacia conservan sus fases R3/R4 en council_actions.json")
	var factions_raw: Array = _get_factions_raw()
	var no_future_factions: bool = true
	for fv in factions_raw:
		if int((fv as Dictionary).get("start_year", 1337)) != 1337:
			no_future_factions = false
	_check(no_future_factions, "facciones 1402/1453 no están activas en la campaña 1337")
	_check(FileAccess.file_exists("res://.agents/skills/gk2f-godot-harness/SKILL.md"), "skill de proyecto gk2f-godot-harness presente")
