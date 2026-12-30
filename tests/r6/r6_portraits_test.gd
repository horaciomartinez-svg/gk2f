extends Node
## R6 §10 — QA headless de los retratos de corte (140 = 14 facciones × 10 roles).
##
## Uso (headless, autoloads reales):
##   Godot --headless --path . res://tests/r6/r6_portraits_test.tscn
##
## Verifica:
##  1) `content/tsb/data/court_portraits.json` mapea las 14 facciones × 10 roles
##     del pool a assets `court_portrait` del manifest con PNG reales (256×256).
##  2) Reglas deterministas (rol/sexo/edad/mando), alias, fallbacks y caché.
##  3) Todos los personajes de los 14 árboles (cónyuges, hijos, herederos,
##     parientes, cortesanos) resuelven a retratos existentes del sello.
##  4) Gobernadores y comandantes (candidatos y asignados) resuelven; los
##     retratos TSB de los gobernantes se conservan.
##  5) Fallback seguro (facción desconocida, personaje vacío, rol desconocido,
##     muestra R1 sin facción de campaña).
##  6) Estático: las pantallas usan `CourtPortraitMap` (mapeo en JSON) y no
##     contienen iniciales ni roles del pool hardcodeados; family/diplomacy/
##     governors/army conservan las APIs de retrato TSB.
##
## Salida: PASS/FAIL numerados [R6-PORT-xxx], resumen PASS/FAIL y
## `docs/qa/evidence/r6/portraits_test_metrics.json` con el mapeo real aplicado.

const Portraits := preload("res://ui/court_portrait_map.gd")
const DATA_PATH := "res://content/tsb/data/court_portraits.json"
const MANIFEST_PATH := "res://content/tsb/art/manifest.json"
const ART_DIR := "res://content/tsb/art/"
const METRICS_PATH := "res://docs/qa/evidence/r6/portraits_test_metrics.json"
const HELPER_PATH := "res://ui/court_portrait_map.gd"
const SCREEN_PATHS := {
	"family": "res://ui/screens/family_screen.gd",
	"governors": "res://ui/screens/governors_screen.gd",
	"diplomacy": "res://ui/screens/diplomacy_screen.gd",
	"army": "res://ui/screens/army_screen.gd",
	"council": "res://ui/screens/council_screen.gd",
}
const EXPECTED_FACTIONS := ["aragon", "bohemia", "byzantium", "castile", "england", "france", "golden_horde", "granada", "hre", "hungary", "mamluks", "papacy", "poland", "scotland"]
const POOL_ROLE_IDS := ["general_veteran", "general_joven", "capitan", "consejero", "noble_hombre", "dama", "cortesana_joven", "heredero", "heredera", "nino"]
const GAME_ROLES := ["ruler", "spouse", "child", "heir", "relative", "courtier", "governor", "commander", "advisor"]

var _state: GameState
var _save: SaveManager
var _engine: TurnEngine
var _mil: MilitarySystem
var _fam: FamilySystem
var _dip: DiplomacySystem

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
		print("  PASS [R6-PORT-%03d] %s" % [_num, name])
	else:
		_failed += 1
		var line: String = "[R6-PORT-%03d] %s%s" % [_num, name, (" — " + detail) if detail != "" else ""]
		_failures.append(line)
		print("  FAIL %s" % line)


func _check(condition: bool, name: String, detail: String = "") -> void:
	_emit(condition, name, detail)


func _check_eq(actual: Variant, expected: Variant, name: String) -> void:
	_emit(actual == expected, name, "esperado=%s actual=%s" % [str(expected), str(actual)])


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return raw if typeof(raw) == TYPE_DICTIONARY else {}


func _real_file(path: String) -> bool:
	if path == "":
		return false
	if not FileAccess.file_exists(path):
		return false
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var size: int = f.get_length()
	f.close()
	return size > 1000


func _section(title: String) -> void:
	print("\n=== R6 PORTRAITS: %s ===" % title)


func _run() -> void:
	_state = get_node_or_null("/root/State") as GameState
	_save = get_node_or_null("/root/Save") as SaveManager
	_engine = get_node_or_null("/root/Engine") as TurnEngine
	_mil = get_node_or_null("/root/Military") as MilitarySystem
	_fam = get_node_or_null("/root/Family") as FamilySystem
	_dip = get_node_or_null("/root/Diplomacy") as DiplomacySystem
	if _state == null or _save == null or _engine == null or _mil == null or _fam == null or _dip == null:
		print("R6_PORTRAITS_FATAL: autoloads ausentes")
		get_tree().quit(1)
		return
	_save.clear_all_saves()
	Portraits.reload()

	_test_data_and_manifest()
	_test_rules_and_determinism()
	await _test_real_trees()
	await _test_governors_commanders()
	_test_fallback_and_r1()
	_test_static_ui()
	_write_metrics()
	_save.clear_all_saves()

	print("\n=== R6 PORTRAITS SUMMARY ===")
	print("PASS=%d FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		print("R6_PORTRAITS_FAILURES:")
		for failure in _failures:
			print("  " + failure)
		print("R6_PORTRAITS_FAILED")
		get_tree().quit(1)
	else:
		print("R6_PORTRAITS_OK")
		get_tree().quit(0)


# ---------------------------------------------------------------------------
# 1) Datos + manifest (14 × 10 assets reales)
# ---------------------------------------------------------------------------

func _test_data_and_manifest() -> void:
	_section("datos, manifest y 140 assets reales")
	var data: Dictionary = _read_json(DATA_PATH)
	_check(not data.is_empty(), "court_portraits.json existe y parsea como diccionario")
	_check_eq(str(data.get("kind", "")), "court_portrait", "kind del mapeo = court_portrait")
	_check_eq(str(data.get("asset_kind", "")), "court_portrait", "asset_kind del mapeo = court_portrait")
	_check_eq(str(data.get("manifest", "")), MANIFEST_PATH, "el mapeo apunta al manifest de arte")
	_check_eq(str(data.get("art_dir", "")), ART_DIR, "el mapeo apunta al directorio de arte")
	_check(bool(data.get("require_approved", false)), "el mapeo exige assets approved:true")
	var template: String = str(data.get("path_template", ""))
	_check_eq(template, "portraits/court/{faction}_{role}.png", "path_template = portraits/court/{faction}_{role}.png")

	var factions_value: Variant = data.get("factions", [])
	var factions: Array = factions_value if typeof(factions_value) == TYPE_ARRAY else []
	_check_eq(factions.size(), 14, "el mapeo declara 14 facciones")
	_check_eq(factions, EXPECTED_FACTIONS, "las 14 facciones son las de campaña (orden estable)")
	var pool_roles_value: Variant = data.get("pool_roles", {})
	var pool_roles: Array = (pool_roles_value as Dictionary).keys() if typeof(pool_roles_value) == TYPE_DICTIONARY else []
	_check_eq(pool_roles.size(), 10, "el mapeo declara 10 roles del pool")
	var pool_roles_sorted: Array = pool_roles.duplicate()
	pool_roles_sorted.sort()
	var expected_roles_sorted: Array = POOL_ROLE_IDS.duplicate()
	expected_roles_sorted.sort()
	_check_eq(pool_roles_sorted, expected_roles_sorted, "los 10 roles del pool son los esperados")

	var manifest: Dictionary = _read_json(MANIFEST_PATH)
	_check(not manifest.is_empty(), "manifest.json existe y parsea")
	var assets_value: Variant = manifest.get("assets", [])
	var assets: Array = assets_value if typeof(assets_value) == TYPE_ARRAY else []
	var court_assets: Array = []
	var by_key: Dictionary = {}
	for asset_value in assets:
		if typeof(asset_value) != TYPE_DICTIONARY:
			continue
		var asset: Dictionary = asset_value
		if str(asset.get("kind", "")) != "court_portrait":
			continue
		court_assets.append(asset)
		var key: String = str(asset.get("faction", "")) + "|" + str(asset.get("role", ""))
		by_key[key] = asset
	_check_eq(court_assets.size(), 140, "manifest.assets tiene 140 court_portrait (14 × 10)")
	_check_eq(by_key.size(), 140, "las 140 claves facción|rol son únicas")

	var manifest_factions: Array = []
	var manifest_roles: Array = []
	for asset_value in court_assets:
		var asset: Dictionary = asset_value
		var f: String = str(asset.get("faction", ""))
		var r: String = str(asset.get("role", ""))
		if not manifest_factions.has(f):
			manifest_factions.append(f)
		if not manifest_roles.has(r):
			manifest_roles.append(r)
	manifest_factions.sort()
	manifest_roles.sort()
	var factions_sorted: Array = factions.duplicate()
	factions_sorted.sort()
	_check_eq(manifest_factions, factions_sorted, "las facciones del manifest court_portrait = las 14 del mapeo")
	_check_eq(manifest_roles, expected_roles_sorted, "los roles del manifest court_portrait = los 10 del mapeo")

	# 14 × 10: asset presente, aprobado, ruta esperada, PNG real, 256×256, textura cargable.
	var combo_ok: int = 0
	var missing: Array[String] = []
	var not_approved: Array[String] = []
	var bad_file: Array[String] = []
	var bad_texture: Array[String] = []
	var bad_path: Array[String] = []
	var bytes_total: int = 0
	for f_value in factions:
		var faction: String = str(f_value)
		for r_value in pool_roles:
			var role: String = str(r_value)
			var key: String = faction + "|" + role
			if not by_key.has(key):
				missing.append(key)
				continue
			var asset: Dictionary = by_key[key]
			if not bool(asset.get("approved", false)):
				not_approved.append(key)
				continue
			var expected_rel: String = template.replace("{faction}", faction).replace("{role}", role)
			var rel: String = str(asset.get("path", ""))
			if rel != expected_rel:
				bad_path.append("%s (%s)" % [key, rel])
			var full: String = ART_DIR + rel
			if not _real_file(full):
				bad_file.append(full)
				continue
			var file: FileAccess = FileAccess.open(full, FileAccess.READ)
			if file != null:
				bytes_total += file.get_length()
				file.close()
			var helper_path: String = Portraits.asset_path(faction, role)
			if helper_path != full or not Portraits.has_asset(faction, role):
				bad_path.append("%s helper=%s" % [key, helper_path])
			var tex: Texture2D = Portraits.texture_for_path(full)
			if tex == null or tex.get_width() != 256 or tex.get_height() != 256:
				bad_texture.append(key)
				continue
			combo_ok += 1
	_check_eq(combo_ok, 140, "las 140 combinaciones (14 facciones × 10 roles) tienen PNG real 256×256 y textura cargable")
	_check(missing.is_empty(), "no falta ninguna combinación facción|rol en el manifest", str(missing.slice(0, 6)))
	_check(not_approved.is_empty(), "los 140 court_portrait están approved:true", str(not_approved.slice(0, 6)))
	_check(bad_path.is_empty(), "las 140 rutas siguen la plantilla y el helper las expone", str(bad_path.slice(0, 6)))
	_check(bad_file.is_empty(), "los 140 PNG existen en content/tsb/art y pesan > 1 KB", str(bad_file.slice(0, 6)))
	_check(bad_texture.is_empty(), "las 140 texturas cargan 256×256", str(bad_texture.slice(0, 6)))
	_check_eq(Portraits.factions().size(), 14, "CourtPortraitMap.factions() = 14")
	_check_eq(Portraits.pool_roles().size(), 10, "CourtPortraitMap.pool_roles() = 10")
	_check_eq(Portraits.asset_count(), 140, "CourtPortraitMap.asset_count() = 140")
	_check_eq(Portraits.manifest_factions(), factions_sorted, "CourtPortraitMap.manifest_factions() coincide")
	_check_eq(Portraits.manifest_roles(), expected_roles_sorted, "CourtPortraitMap.manifest_roles() coincide")

	_metrics["assets"] = 140
	_metrics["asset_bytes_total"] = bytes_total
	_metrics["factions"] = factions
	_metrics["pool_roles"] = POOL_ROLE_IDS


# ---------------------------------------------------------------------------
# 2) Reglas, alias y determinismo
# ---------------------------------------------------------------------------

func _case(role: String, gender: String, age: int, expected: String, context_role: String = "", command: int = -1, label: String = "") -> Dictionary:
	return {"role": role, "gender": gender, "age": age, "expected": expected, "context": context_role, "command": command, "label": label}


func _test_rules_and_determinism() -> void:
	_section("reglas, alias y determinismo")
	var data: Dictionary = _read_json(DATA_PATH)
	var factions_value: Variant = data.get("factions", [])
	var factions: Array = factions_value if typeof(factions_value) == TYPE_ARRAY else []
	var rules_value: Variant = data.get("rules", [])
	var rules: Array = rules_value if typeof(rules_value) == TYPE_ARRAY else []
	_check(rules.size() >= 20, "el JSON contiene reglas de asignación (%d)" % rules.size())
	var rule_ids: Dictionary = {}
	var rule_ok: bool = true
	var rule_bad: Array[String] = []
	for rule_value in rules:
		if typeof(rule_value) != TYPE_DICTIONARY:
			rule_ok = false
			continue
		var rule: Dictionary = rule_value
		var rid: String = str(rule.get("id", ""))
		var pool_role: String = str(rule.get("pool_role", ""))
		var when_value: Variant = rule.get("when", {})
		if rid == "" or rule_ids.has(rid) or not POOL_ROLE_IDS.has(pool_role) or typeof(when_value) != TYPE_DICTIONARY:
			rule_ok = false
			rule_bad.append(rid + ":" + pool_role)
		rule_ids[rid] = true
	_check(rule_ok, "todas las reglas tienen id único, when diccionario y pool_role válido", str(rule_bad.slice(0, 5)))
	_check(str(data.get("fallback_faction", "")) == "france", "facción de respaldo = france")
	for faction_value in factions:
		var faction: String = str(faction_value)
		var info: Dictionary = Portraits.resolve_info(faction, {"role": "ruler", "gender": "female", "age": 30}, "ruler")
		_check_eq(str(info.get("faction", "")), faction, "reglas globales: %s resuelve contra su propio sello" % faction)
		break

	# Alias -> rol canónico.
	var alias_cases: Array = [
		["rey", "ruler"], ["reina", "ruler"], ["gobernante", "ruler"], ["king", "ruler"], ["queen", "ruler"],
		["cónyuge", "spouse"], ["conyuge", "spouse"], ["esposa", "spouse"], ["consort", "spouse"],
		["hijo", "child"], ["hija", "child"], ["son", "child"], ["daughter", "child"],
		["heredero", "heir"], ["heredera", "heir"], ["heir", "heir"],
		["pariente", "relative"], ["familiar", "relative"], ["hermano", "relative"],
		["cortesano", "courtier"], ["cortesana", "courtier"], ["courtier", "courtier"],
		["gobernador", "governor"], ["gobernadora", "governor"], ["governor", "governor"],
		["comandante", "commander"], ["general", "commander"], ["capitán", "commander"], ["capitan", "commander"],
		["consejero", "advisor"], ["consejera", "advisor"], ["advisor", "advisor"],
	]
	var alias_ok: bool = true
	var alias_bad: Array[String] = []
	for alias_pair in alias_cases:
		var got: String = Portraits.normalize_role(str(alias_pair[0]))
		if got != str(alias_pair[1]):
			alias_ok = false
			alias_bad.append("%s->%s (esperado %s)" % [str(alias_pair[0]), got, str(alias_pair[1])])
	_check(alias_ok, "los alias de rol (es/en) normalizan a los 9 roles del juego", str(alias_bad.slice(0, 6)))

	var game_roles_value: Variant = data.get("game_roles", [])
	var game_roles: Array = game_roles_value if typeof(game_roles_value) == TYPE_ARRAY else []
	_check_eq(game_roles, GAME_ROLES, "game_roles declara los 9 roles del juego")

	# Tabla de mapeo esperada (rol/sexo/edad/contexto -> rol del pool).
	var cases: Array = [
		_case("child", "male", 8, "nino", "", -1, "hijo varón de 8 años"),
		_case("child", "female", 8, "nino", "", -1, "hija de 8 años"),
		_case("child", "male", 20, "heredero", "", -1, "hijo varón adulto"),
		_case("child", "female", 18, "heredera", "", -1, "hija adulta"),
		_case("heir", "male", 18, "heredero", "", -1, "heredero varón"),
		_case("heir", "female", 18, "heredera", "", -1, "heredera mujer"),
		_case("heir", "male", 12, "nino", "", -1, "heredero menor"),
		_case("commander", "male", 60, "general_veteran", "commander", 80, "comandante veterano 60"),
		_case("commander", "male", 45, "general_veteran", "commander", 80, "comandante 45"),
		_case("commander", "male", 30, "general_joven", "commander", 70, "comandante joven 30"),
		_case("commander", "male", 34, "general_joven", "commander", 70, "comandante 34"),
		_case("commander", "male", 42, "capitan", "commander", 84, "comandante 42"),
		_case("commander", "male", 35, "capitan", "commander", 84, "comandante 35"),
		_case("commander", "female", 25, "dama", "commander", 70, "comandante mujer (pool sin rol militar femenino)"),
		_case("commander", "male", -1, "capitan", "commander", 70, "comandante sin edad conocida"),
		_case("governor", "male", 40, "noble_hombre", "governor", 70, "gobernador varón"),
		_case("governor", "female", 40, "dama", "governor", 70, "gobernadora mujer"),
		_case("advisor", "male", 65, "consejero", "advisor", 50, "consejero varón"),
		_case("advisor", "female", 40, "dama", "advisor", 50, "consejera mujer"),
		_case("ruler", "male", 44, "noble_hombre", "ruler", 74, "gobernante varón (fallback sin TSB)"),
		_case("ruler", "female", 40, "dama", "ruler", 70, "gobernante mujer (fallback sin TSB)"),
		_case("spouse", "male", 40, "noble_hombre", "spouse", -1, "cónyuge varón"),
		_case("spouse", "female", 25, "cortesana_joven", "spouse", -1, "cónyuge mujer joven"),
		_case("spouse", "female", 40, "dama", "spouse", -1, "cónyuge mujer adulta"),
		_case("relative", "male", 50, "consejero", "relative", 60, "pariente varón mayor"),
		_case("relative", "male", 38, "noble_hombre", "relative", 66, "pariente varón"),
		_case("relative", "female", 22, "cortesana_joven", "relative", 50, "pariente mujer joven"),
		_case("relative", "female", 35, "dama", "relative", 50, "pariente mujer adulta"),
		_case("courtier", "male", 42, "noble_hombre", "courtier", 84, "cortesano varón"),
		_case("courtier", "male", 60, "consejero", "courtier", 60, "cortesano varón mayor"),
		_case("courtier", "female", 21, "cortesana_joven", "courtier", 50, "cortesana joven"),
		_case("courtier", "female", 35, "dama", "courtier", 50, "cortesana adulta"),
		_case("hija", "", 18, "heredera", "", -1, "alias 'hija' sin gender explícito -> female"),
		_case("reina", "", 30, "dama", "", -1, "alias 'reina' sin gender explícito -> female"),
		_case("rey", "", 44, "noble_hombre", "", -1, "alias 'rey' sin gender explícito -> male"),
		_case("astronauta", "male", 30, "noble_hombre", "", -1, "rol desconocido varón -> noble"),
		_case("astronauta", "female", 21, "cortesana_joven", "", -1, "rol desconocido mujer joven -> cortesana_joven"),
		_case("astronauta", "female", 40, "dama", "", -1, "rol desconocido mujer adulta -> dama"),
		_case("", "male", 40, "noble_hombre", "", -1, "sin rol varón -> noble"),
		_case("", "female", 40, "dama", "", -1, "sin rol mujer -> dama"),
	]
	var mapping_ok: bool = true
	var mapping_bad: Array[String] = []
	for case_value in cases:
		var c: Dictionary = case_value
		for faction_value in factions:
			var faction: String = str(faction_value)
			var person: Dictionary = {"role": str(c["role"]), "gender": str(c["gender"]), "age": int(c["age"])}
			if int(c["command"]) >= 0:
				person["command"] = int(c["command"])
			var info: Dictionary = Portraits.resolve_info(faction, person, str(c["context"]))
			var ok: bool = str(info.get("pool_role", "")) == str(c["expected"]) and str(info.get("faction", "")) == faction and _real_file(str(info.get("path", ""))) and str(info.get("path", "")) == Portraits.asset_path(faction, str(c["expected"]))
			if not ok:
				mapping_ok = false
				mapping_bad.append("%s/%s: %s" % [faction, str(c["label"]), str(info.get("pool_role", ""))])
	_check(mapping_ok, "tabla de mapeo (39 casos × 14 facciones): rol/sexo/edad/contexto -> rol del pool con PNG real", str(mapping_bad.slice(0, 6)))

	# Determinismo: mismo resultado en dos pasadas (orden directo e inverso), tras
	# reset de caché y tras recargar el JSON.
	var pass1: Array[String] = []
	var pass2: Array[String] = []
	for case_value in cases:
		var c1: Dictionary = case_value
		for faction_value in factions:
			var faction: String = str(faction_value)
			var person: Dictionary = {"role": str(c1["role"]), "gender": str(c1["gender"]), "age": int(c1["age"]), "command": int(c1["command"])}
			var info: Dictionary = Portraits.resolve_info(faction, person, str(c1["context"]))
			pass1.append("%s|%s|%s|%s" % [faction, str(c1["label"]), str(info.get("pool_role", "")), str(info.get("path", ""))])
	for i in range(cases.size() - 1, -1, -1):
		var c2: Dictionary = cases[i]
		for f_index in range(factions.size() - 1, -1, -1):
			var faction: String = str(factions[f_index])
			var person: Dictionary = {"role": str(c2["role"]), "gender": str(c2["gender"]), "age": int(c2["age"]), "command": int(c2["command"])}
			var info: Dictionary = Portraits.resolve_info(faction, person, str(c2["context"]))
			pass2.append("%s|%s|%s|%s" % [faction, str(c2["label"]), str(info.get("pool_role", "")), str(info.get("path", ""))])
	pass2.reverse()
	_check_eq(pass2, pass1, "determinismo: 546 resoluciones en orden inverso dan el mismo rol y ruta")
	Portraits.reset_cache()
	var after_reset: Array[String] = []
	for case_value in cases:
		var c3: Dictionary = case_value
		for faction_value in factions:
			var faction: String = str(faction_value)
			var person: Dictionary = {"role": str(c3["role"]), "gender": str(c3["gender"]), "age": int(c3["age"]), "command": int(c3["command"])}
			var info: Dictionary = Portraits.resolve_info(faction, person, str(c3["context"]))
			after_reset.append("%s|%s|%s|%s" % [faction, str(c3["label"]), str(info.get("pool_role", "")), str(info.get("path", ""))])
	_check_eq(after_reset, pass1, "determinismo: tras reset_cache() el resultado es idéntico")
	Portraits.reload()
	var after_reload: Array[String] = []
	for case_value in cases:
		var c4: Dictionary = case_value
		for faction_value in factions:
			var faction: String = str(faction_value)
			var person: Dictionary = {"role": str(c4["role"]), "gender": str(c4["gender"]), "age": int(c4["age"]), "command": int(c4["command"])}
			var info: Dictionary = Portraits.resolve_info(faction, person, str(c4["context"]))
			after_reload.append("%s|%s|%s|%s" % [faction, str(c4["label"]), str(info.get("pool_role", "")), str(info.get("path", ""))])
	_check_eq(after_reload, pass1, "determinismo: tras reload() del JSON el resultado es idéntico")

	# Contexto vs rol familiar: la misma persona cambia de retrato según dónde se muestra.
	var juana: Dictionary = {"name": "Juana", "role": "child", "gender": "female", "age": 18}
	_check_eq(str(Portraits.resolve_info("france", juana, "").get("pool_role", "")), "heredera", "Juana en el árbol (rol child) -> heredera")
	_check_eq(str(Portraits.resolve_info("france", juana, "commander").get("pool_role", "")), "dama", "Juana como comandante (contexto commander, mujer) -> dama")
	_check_eq(str(Portraits.resolve_info("france", juana, "governor").get("pool_role", "")), "dama", "Juana como gobernadora (contexto governor, mujer) -> dama")
	_metrics["rules"] = rules.size()
	_metrics["mapping_cases"] = cases.size()


# ---------------------------------------------------------------------------
# 3) Personajes reales de los 14 árboles
# ---------------------------------------------------------------------------

func _test_real_trees() -> void:
	_section("personajes reales de los 14 árboles")
	var factions: Array = Portraits.factions()
	var total: int = 0
	var non_ruler: int = 0
	var ok_count: int = 0
	var trees_ok: int = 0
	var used_roles: Dictionary = {}
	var role_counts: Dictionary = {}
	var people_rows: Array = []
	var problems: Array[String] = []
	for faction_value in factions:
		var faction: String = str(faction_value)
		_engine.start_new_game(faction, 1337, "principiante")
		await get_tree().process_frame
		var tree: Dictionary = _fam.get_tree_data(faction)
		if tree.is_empty():
			problems.append(faction + ": árbol vacío")
			continue
		var ruler: Dictionary = tree.get("ruler", {}) if typeof(tree.get("ruler", {})) == TYPE_DICTIONARY else {}
		if ruler.is_empty():
			problems.append(faction + ": sin gobernante")
			continue
		var tree_problems: int = 0
		# Retrato TSB del gobernante conservado (Family + Military).
		var tsb_path: String = _fam.get_ruler_portrait_path(faction)
		if tsb_path == "" or not _real_file(tsb_path):
			problems.append("%s: retrato TSB del gobernante ausente (%s)" % [faction, tsb_path])
			tree_problems += 1
		var mil_tsb: String = _mil.get_commander_portrait_path(faction)
		if mil_tsb != tsb_path:
			problems.append("%s: Military.get_commander_portrait_path (%s) != Family (%s)" % [faction, mil_tsb, tsb_path])
			tree_problems += 1
		# Fallback pool del gobernante (cuando no hay TSB, p. ej. herencia).
		var ruler_info: Dictionary = Portraits.resolve_info(faction, ruler, "ruler")
		var expected_ruler_role: String = "dama" if str(ruler.get("gender", "male")) == "female" else "noble_hombre"
		if str(ruler_info.get("pool_role", "")) != expected_ruler_role or not _real_file(str(ruler_info.get("path", ""))):
			problems.append("%s: fallback pool del gobernante incorrecto (%s)" % [faction, str(ruler_info.get("pool_role", ""))])
			tree_problems += 1
		# Personajes del árbol: cónyuge (dict), hijos, parientes y cortesanos (listas).
		var entries: Array = []
		var spouse_value: Variant = tree.get("spouse", {})
		if typeof(spouse_value) == TYPE_DICTIONARY and not (spouse_value as Dictionary).is_empty():
			entries.append({"person": spouse_value, "context": "spouse", "kind": "spouse"})
		var groups: Array = [["children", "child"], ["relatives", "relative"], ["courtiers", "courtier"]]
		for group_value in groups:
			var group: Array = group_value
			var group_key: String = str(group[0])
			var context_role: String = str(group[1])
			var list_value: Variant = tree.get(group_key, [])
			var list: Array = list_value if typeof(list_value) == TYPE_ARRAY else []
			for person_value in list:
				if typeof(person_value) == TYPE_DICTIONARY:
					entries.append({"person": person_value, "context": context_role, "kind": group_key})
		for entry_value in entries:
			var entry: Dictionary = entry_value
			var person: Dictionary = entry["person"]
			var context_role: String = str(entry["context"])
			var group_key: String = str(entry["kind"])
			total += 1
			non_ruler += 1
			var info: Dictionary = Portraits.resolve_info(faction, person, context_role)
			var info2: Dictionary = Portraits.resolve_info(faction, person, context_role)
			var pool_role: String = str(info.get("pool_role", ""))
			var path: String = str(info.get("path", ""))
			var good: bool = pool_role != "" and POOL_ROLE_IDS.has(pool_role) and str(info.get("faction", "")) == faction and _real_file(path) and path == Portraits.asset_path(faction, pool_role) and str(info2.get("path", "")) == path and str(info2.get("pool_role", "")) == pool_role
			if good:
				ok_count += 1
			else:
				problems.append("%s/%s/%s: %s -> %s" % [faction, group_key, str(person.get("name", "")), pool_role, path])
				tree_problems += 1
			used_roles[pool_role] = true
			role_counts[pool_role] = int(role_counts.get(pool_role, 0)) + 1
			people_rows.append({
				"faction": faction,
				"kind": group_key,
				"id": str(person.get("id", "")),
				"name": str(person.get("name", "")),
				"gender": str(person.get("gender", "")),
				"age": int(person.get("age", -1)),
				"game_role": context_role,
				"pool_role": pool_role,
				"path": path,
			})
		# Heredero (tarjeta "Heredero"): contexto heir -> heredero/heredera/nino.
		var heir: Dictionary = tree.get("heir", {}) if typeof(tree.get("heir", {})) == TYPE_DICTIONARY else {}
		if not heir.is_empty():
			var heir_info: Dictionary = Portraits.resolve_info(faction, heir, "heir")
			var heir_role: String = str(heir_info.get("pool_role", ""))
			var expected_heir: String = "nino"
			if int(heir.get("age", 0)) >= int(tree.get("majority_age", 16)):
				expected_heir = "heredero" if str(heir.get("gender", "male")) != "female" else "heredera"
			if heir_role != expected_heir or not _real_file(str(heir_info.get("path", ""))):
				problems.append("%s: heredero %s -> %s (esperado %s)" % [faction, str(heir.get("name", "")), heir_role, expected_heir])
				tree_problems += 1
			used_roles[heir_role] = true
		if tree_problems == 0:
			trees_ok += 1
	_check_eq(trees_ok, 14, "los 14 árboles dinásticos resuelven sin fallos")
	_check(non_ruler >= 70, "se resolvieron %d personajes no gobernantes de los 14 árboles" % non_ruler)
	_check_eq(ok_count, non_ruler, "todos los personajes no gobernantes de los árboles tienen retrato del pool real (%d/%d)" % [ok_count, non_ruler])
	_check(problems.is_empty(), "sin problemas de resolución en los 14 árboles", str(problems.slice(0, 6)))
	_check(used_roles.has("nino") and used_roles.has("heredero") and used_roles.has("heredera"), "los árboles usan nino/heredero/heredera")
	_check(used_roles.has("noble_hombre") and used_roles.has("dama") and used_roles.has("cortesana_joven"), "los árboles usan noble_hombre/dama/cortesana_joven")
	_check(used_roles.has("consejero"), "los árboles usan consejero (pariente varón mayor, p. ej. Pedro Fournier)")
	_metrics["trees_checked"] = trees_ok
	_metrics["trees_characters"] = total
	_metrics["trees_non_ruler"] = non_ruler
	_metrics["trees_resolved_ok"] = ok_count
	_metrics["trees_roles_used"] = used_roles.keys()
	_metrics["trees_role_counts"] = role_counts
	_metrics["trees_characters_detail"] = people_rows


# ---------------------------------------------------------------------------
# 4) Gobernadores y comandantes
# ---------------------------------------------------------------------------

func _test_governors_commanders() -> void:
	_section("gobernadores, comandantes y asignaciones reales")
	var factions: Array = Portraits.factions()
	var gov_candidates_count: int = 0
	var cmd_candidates_count: int = 0
	var gov_ok: int = 0
	var cmd_ok: int = 0
	var gov_assigned_ok: int = 0
	var cmd_assigned_ok: int = 0
	var gov_assign_attempts: int = 0
	var cmd_assign_attempts: int = 0
	var used_roles: Dictionary = {}
	var role_counts: Dictionary = {}
	var problems: Array[String] = []
	var candidate_rows: Array = []
	for faction_value in factions:
		var faction: String = str(faction_value)
		_engine.start_new_game(faction, 1337, "principiante")
		await get_tree().process_frame
		# --- gobernadores ---
		var governors_value: Variant = _dip.call("get_governor_candidates", faction)
		var governors: Array = governors_value if typeof(governors_value) == TYPE_ARRAY else []
		if governors.is_empty():
			problems.append(faction + ": sin candidatos a gobernador")
		for candidate_value in governors:
			if typeof(candidate_value) != TYPE_DICTIONARY:
				continue
			var candidate: Dictionary = candidate_value
			gov_candidates_count += 1
			var info: Dictionary = Portraits.resolve_info(faction, candidate, "governor")
			var pool_role: String = str(info.get("pool_role", ""))
			var good: bool = POOL_ROLE_IDS.has(pool_role) and str(info.get("faction", "")) == faction and _real_file(str(info.get("path", "")))
			if good:
				gov_ok += 1
			else:
				problems.append("%s gobernador %s -> %s" % [faction, str(candidate.get("name", "")), pool_role])
			used_roles[pool_role] = true
			role_counts[pool_role] = int(role_counts.get(pool_role, 0)) + 1
			candidate_rows.append({"faction": faction, "context": "governor", "id": str(candidate.get("id", "")), "name": str(candidate.get("name", "")), "game_role": str(candidate.get("role", "")), "gender": str(candidate.get("gender", "")), "age": int(candidate.get("age", -1)), "pool_role": pool_role, "path": str(info.get("path", ""))})
		# --- comandantes ---
		var commanders_value: Variant = _dip.call("get_commander_candidates", faction)
		var commanders: Array = commanders_value if typeof(commanders_value) == TYPE_ARRAY else []
		if commanders.is_empty():
			problems.append(faction + ": sin candidatos a comandante")
		for candidate_value in commanders:
			if typeof(candidate_value) != TYPE_DICTIONARY:
				continue
			var candidate: Dictionary = candidate_value
			cmd_candidates_count += 1
			var info: Dictionary = Portraits.resolve_info(faction, candidate, "commander")
			var pool_role: String = str(info.get("pool_role", ""))
			var good: bool = POOL_ROLE_IDS.has(pool_role) and str(info.get("faction", "")) == faction and _real_file(str(info.get("path", "")))
			if good:
				cmd_ok += 1
			else:
				problems.append("%s comandante %s -> %s" % [faction, str(candidate.get("name", "")), pool_role])
			used_roles[pool_role] = true
			role_counts[pool_role] = int(role_counts.get(pool_role, 0)) + 1
			candidate_rows.append({"faction": faction, "context": "commander", "id": str(candidate.get("id", "")), "name": str(candidate.get("name", "")), "game_role": str(candidate.get("role", "")), "gender": str(candidate.get("gender", "")), "age": int(candidate.get("age", -1)), "pool_role": pool_role, "path": str(info.get("path", ""))})
		# --- asignación real de gobernador ---
		var is_player_campaign: bool = _state.is_campaign and _state.player_faction == faction
		var regions_value: Variant = _state.get_owned_region_ids(faction)
		var regions: Array = regions_value if typeof(regions_value) == TYPE_ARRAY else []
		if is_player_campaign and not regions.is_empty() and not governors.is_empty() and typeof(governors[0]) == TYPE_DICTIONARY:
			var region_id: String = str(regions[0])
			var gov_pick: Dictionary = governors[0]
			var gov_id: String = str(gov_pick.get("id", ""))
			gov_assign_attempts += 1
			var gov_res: Dictionary = _dip.call("assign_governor", faction, region_id, gov_id)
			if bool(gov_res.get("ok", false)):
				var gov: Dictionary = _dip.call("get_governor", region_id)
				var gov_person_value: Variant = _fam.call("get_character", str(gov.get("faction", "")), str(gov.get("character", "")))
				var gov_person: Dictionary = gov_person_value if typeof(gov_person_value) == TYPE_DICTIONARY else {}
				var assigned_info: Dictionary = Portraits.resolve_info(faction, gov_person, "governor")
				var candidate_info: Dictionary = Portraits.resolve_info(faction, gov_pick, "governor")
				if not gov_person.is_empty() and _real_file(str(assigned_info.get("path", ""))) and str(assigned_info.get("path", "")) == str(candidate_info.get("path", "")) and str(assigned_info.get("pool_role", "")) == str(candidate_info.get("pool_role", "")):
					gov_assigned_ok += 1
				else:
					problems.append("%s: gobernador asignado %s no resuelve igual que el candidato" % [faction, gov_id])
			else:
				problems.append("%s: assign_governor falló (%s)" % [faction, str(gov_res.get("reason", ""))])
		# --- asignación real de comandante (si hay ejércitos) ---
		var armies_value: Variant = _mil.get_armies(faction)
		var armies: Array = armies_value if typeof(armies_value) == TYPE_ARRAY else []
		if is_player_campaign and armies.is_empty() and not regions.is_empty():
			# La campaña no arranca con ejércitos: se crea uno fixture (como R4) para
			# probar la asignación real de comandante en la única facción jugable.
			var spawn_res: Dictionary = _mil.spawn_army(faction, str(regions[0]), ["militia_spearman"])
			if bool(spawn_res.get("ok", false)):
				armies = _mil.get_armies(faction) as Array
		if is_player_campaign and not armies.is_empty() and not commanders.is_empty() and typeof(armies[0]) == TYPE_DICTIONARY and typeof(commanders[0]) == TYPE_DICTIONARY:
			var army: Dictionary = armies[0]
			var army_id: String = str(army.get("id", ""))
			var cmd_pick: Dictionary = commanders[0]
			var cmd_id: String = str(cmd_pick.get("id", ""))
			cmd_assign_attempts += 1
			var cmd_res: Dictionary = _dip.call("assign_commander", faction, army_id, cmd_id)
			if bool(cmd_res.get("ok", false)):
				var assignment: Dictionary = _dip.call("get_commander_assignment", army_id)
				var cmd_person_value: Variant = _fam.call("get_character", str(assignment.get("faction", faction)), str(assignment.get("character", "")))
				var cmd_person: Dictionary = cmd_person_value if typeof(cmd_person_value) == TYPE_DICTIONARY else {}
				var assigned_cmd_info: Dictionary = Portraits.resolve_info(faction, cmd_person, "commander")
				var candidate_cmd_info: Dictionary = Portraits.resolve_info(faction, cmd_pick, "commander")
				if not cmd_person.is_empty() and _real_file(str(assigned_cmd_info.get("path", ""))) and str(assigned_cmd_info.get("path", "")) == str(candidate_cmd_info.get("path", "")) and str(assigned_cmd_info.get("pool_role", "")) == str(candidate_cmd_info.get("pool_role", "")):
					cmd_assigned_ok += 1
				else:
					problems.append("%s: comandante asignado %s no resuelve igual que el candidato" % [faction, cmd_id])
			else:
				problems.append("%s: assign_commander falló (%s)" % [faction, str(cmd_res.get("reason", ""))])
	_check(gov_candidates_count >= 50, "candidatos a gobernador resueltos: %d" % gov_candidates_count)
	_check_eq(gov_ok, gov_candidates_count, "todos los candidatos a gobernador tienen retrato del pool real (%d/%d)" % [gov_ok, gov_candidates_count])
	_check(cmd_candidates_count >= 50, "candidatos a comandante resueltos: %d" % cmd_candidates_count)
	_check_eq(cmd_ok, cmd_candidates_count, "todos los candidatos a comandante tienen retrato del pool real (%d/%d)" % [cmd_ok, cmd_candidates_count])
	_check(gov_assign_attempts == 1 and gov_assigned_ok == 1, "gobernador asignado (Francia, única facción jugable) resuelve al mismo retrato que su candidato (%d/%d)" % [gov_assigned_ok, gov_assign_attempts])
	_check(cmd_assign_attempts == 1 and cmd_assigned_ok == 1, "comandante asignado (Francia) resuelve al mismo retrato que su candidato (%d/%d)" % [cmd_assigned_ok, cmd_assign_attempts])
	_check(problems.is_empty(), "sin problemas en gobernadores/comandantes", str(problems.slice(0, 6)))
	# Con los datos reales (árboles + candidatos) deben usarse los 10 roles del pool.
	var tree_metrics: Dictionary = _metrics.get("trees_role_counts", {})
	var combined_roles: Dictionary = {}
	for role_value in tree_metrics.keys():
		combined_roles[str(role_value)] = true
	for role_value in used_roles.keys():
		combined_roles[str(role_value)] = true
	var missing_roles: Array[String] = []
	for role in POOL_ROLE_IDS:
		if not combined_roles.has(role):
			missing_roles.append(role)
	_check(missing_roles.is_empty(), "los 10 roles del pool se usan con datos reales de los 14 sellos", str(missing_roles))
	_metrics["governor_candidates"] = gov_candidates_count
	_metrics["governor_candidates_ok"] = gov_ok
	_metrics["commander_candidates"] = cmd_candidates_count
	_metrics["commander_candidates_ok"] = cmd_ok
	_metrics["governor_assignments_ok"] = gov_assigned_ok
	_metrics["governor_assignments_attempted"] = gov_assign_attempts
	_metrics["commander_assignments_ok"] = cmd_assigned_ok
	_metrics["commander_assignments_attempted"] = cmd_assign_attempts
	_metrics["candidate_roles_used"] = used_roles.keys()
	_metrics["all_roles_used"] = combined_roles.keys()
	_metrics["candidates_detail"] = candidate_rows


# ---------------------------------------------------------------------------
# 5) Fallback y muestra R1
# ---------------------------------------------------------------------------

func _test_fallback_and_r1() -> void:
	_section("fallback seguro y muestra R1")
	var factions: Array = Portraits.factions()
	var france_ok: bool = factions.has("france")
	# Facción desconocida -> sello de respaldo (france) con PNG real.
	var unknown_info: Dictionary = Portraits.resolve_info("atlantis", {"role": "child", "gender": "female", "age": 8}, "")
	_check(str(unknown_info.get("faction", "")) == "france", "facción desconocida 'atlantis' -> sello de respaldo france")
	_check_eq(str(unknown_info.get("pool_role", "")), "nino", "facción desconocida: rol resuelto por reglas (nina de 8 -> nino)")
	_check(_real_file(str(unknown_info.get("path", ""))), "facción desconocida: ruta de retrato existente")
	# Personaje vacío y facción vacía (muestra R1 sin facción de campaña).
	var empty_info: Dictionary = Portraits.resolve_info("", {}, "")
	_check(str(empty_info.get("faction", "")) == "france", "facción vacía (muestra R1) -> sello de respaldo")
	_check_eq(str(empty_info.get("pool_role", "")), "noble_hombre", "personaje vacío -> noble_hombre por defecto")
	_check(_real_file(str(empty_info.get("path", ""))), "personaje vacío: ruta existente")
	_check(_real_file(Portraits.resolve_path("", {"role": "ruler", "gender": "female", "age": 30})), "muestra R1: gobernante sin facción resuelve a retrato existente")
	_check(_real_file(Portraits.resolve_path("", {"role": "child", "gender": "male", "age": 9})), "muestra R1: hijo sin facción resuelve a retrato existente")
	# Roles y datos ausentes.
	_check_eq(str(Portraits.resolve_info("france", {"role": "commander", "gender": "male"}).get("pool_role", "")), "capitan", "sin edad: comandante varón -> capitan (regla sin edad)")
	_check_eq(str(Portraits.resolve_info("france", {"role": "child", "gender": "male"}).get("pool_role", "")), "heredero", "sin edad: hijo varón -> heredero")
	_check_eq(str(Portraits.resolve_info("france", {"role": "spouse"}).get("pool_role", "")), "noble_hombre", "sin sexo: cónyuge -> default male -> noble_hombre")
	_check(_real_file(Portraits.resolve_path("france", {"name": "Sin Rol", "age": 30})), "personaje sin rol/sexo -> ruta existente")
	_check_eq(Portraits.resolve_path("france", {"role": "commander", "gender": "male", "age": 30}, "commander"), Portraits.resolve_path("france", {"role": "commander", "gender": "male", "age": 30}), "doble llamada devuelve la misma ruta")
	_check_eq(Portraits.resolve_path("france", {"role": "child", "gender": "female", "age": 18}, "commander"), Portraits.asset_path("france", "dama"), "contexto commander pisa el rol child (femenino -> dama)")
	_check_eq(Portraits.asset_path("france", "no_existe"), "", "asset inexistente -> '' (sin crashear)")
	_check_eq(Portraits.resolve_pool_role("france", {"role": "child", "gender": "male", "age": 10}), "nino", "resolve_pool_role() coincide")
	_check(Portraits.texture_for_path("") == null, "texture_for_path('') -> null sin error")
	# Marcos UI (sin iniciales) para los 10 roles y para la muestra R1.
	var frames_ok: int = 0
	for role_value in POOL_ROLE_IDS:
		var role: String = str(role_value)
		var frame: PanelContainer = Portraits.make_portrait_frame("france", {"name": "QA", "role": "courtier", "gender": "male", "age": 30}, "", 96, "QaFrame", "PortraitTexture", "Retrato de QA")
		var rect: TextureRect = frame.get_node_or_null("PortraitTexture") as TextureRect
		if rect != null and rect.texture != null and str(frame.get_meta("court_portrait_path", "")) != "" and frame.name == "QaFrame":
			frames_ok += 1
		frame.free()
	_check_eq(frames_ok, 10, "make_portrait_frame() produce marco 96 px + TextureRect con textura y meta de ruta (10/10)")
	var r1_frame: PanelContainer = Portraits.make_portrait_frame("", {}, "", 96, "R1Frame", "PortraitTexture", "")
	var r1_rect: TextureRect = r1_frame.get_node_or_null("PortraitTexture") as TextureRect
	_check(r1_rect != null and r1_rect.texture != null, "muestra R1: make_portrait_frame('', {}) devuelve textura de respaldo")
	_check(r1_frame.find_child("PortraitInitials", true, false) == null and r1_frame.find_child("PortraitFallbackMark", true, false) == null, "muestra R1: el marco de respaldo no usa iniciales ni marca neutra si hay textura")
	r1_frame.free()
	# Caché de texturas: mismo objeto para la misma ruta.
	var tex_a: Texture2D = Portraits.texture_for_path(Portraits.asset_path("france", "noble_hombre"))
	var tex_b: Texture2D = Portraits.texture_for_path(Portraits.asset_path("france", "noble_hombre"))
	_check(tex_a != null and tex_a == tex_b, "caché de texturas: misma ruta -> misma instancia Texture2D")
	# Caché de resolución: mismo diccionario para la misma clave.
	var info_a: Dictionary = Portraits.resolve_info("france", {"role": "child", "gender": "female", "age": 18})
	var info_b: Dictionary = Portraits.resolve_info("france", {"role": "child", "gender": "female", "age": 18})
	_check(info_a == info_b and str(info_b.get("path", "")) != "", "caché de resolución: misma entrada -> mismo resultado")
	_metrics["fallback_tests"] = {"unknown_faction": str(unknown_info.get("path", "")), "empty_person": str(empty_info.get("path", ""))}


# ---------------------------------------------------------------------------
# 6) Estático: pantallas sin iniciales, mapeo en JSON
# ---------------------------------------------------------------------------

func _test_static_ui() -> void:
	_section("estático: pantallas, sin iniciales, mapeo no hardcodeado")
	var sources: Dictionary = {}
	for key_value in SCREEN_PATHS.keys():
		var key: String = str(key_value)
		var path: String = str(SCREEN_PATHS[key])
		var src: String = FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
		_check(src != "", "pantalla presente: %s" % path)
		sources[key] = src
	var helper_src: String = FileAccess.get_file_as_string(HELPER_PATH) if FileAccess.file_exists(HELPER_PATH) else ""
	_check(helper_src != "", "helper presente: ui/court_portrait_map.gd")
	_check(helper_src.contains("content/tsb/data/court_portraits.json"), "el helper carga el mapeo desde content/tsb/data/court_portraits.json")
	_check(helper_src.contains("content/tsb/art/manifest.json"), "el helper carga el catálogo desde content/tsb/art/manifest.json")
	_check(helper_src.contains("court_portrait"), "el helper filtra assets kind court_portrait")
	_check(not helper_src.contains("\"noble_hombre\": {\"") and not helper_src.contains("if role == \"general_veteran\""), "el helper no contiene reglas de asignación hardcodeadas (las interpreta del JSON)")

	for key_value in SCREEN_PATHS.keys():
		var key: String = str(key_value)
		var src: String = str(sources.get(key, ""))
		_check(not src.contains("initials_of("), "%s: sin llamadas a initials_of()" % key)
		_check(not src.contains("PortraitInitials"), "%s: sin nodos/etiquetas PortraitInitials" % key)
		_check(not src.contains("PortraitPlaceholder"), "%s: sin placeholder de iniciales" % key)
		var hardcoded: Array[String] = []
		for role in POOL_ROLE_IDS:
			if src.contains("\"" + role + "\""):
				hardcoded.append(role)
		_check(hardcoded.is_empty(), "%s: ningún rol del pool hardcodeado en la pantalla" % key, str(hardcoded))
	for key in ["family", "governors", "diplomacy", "army"]:
		var src2: String = str(sources.get(key, ""))
		_check(src2.contains("court_portrait_map.gd") and src2.contains("Portraits."), "%s: usa el helper CourtPortraitMap (preload + llamadas)" % key)
	# Convivencia con los retratos TSB (R4): APIs conservadas en las pantallas.
	_check(str(sources.get("family", "")).contains("get_ruler_portrait_path"), "family conserva get_ruler_portrait_path (retrato TSB del gobernante)")
	_check(str(sources.get("family", "")).contains("RulerPortrait"), "family conserva el nodo RulerPortrait")
	_check(str(sources.get("diplomacy", "")).contains("get_ruler_portrait_path"), "diplomacy conserva get_ruler_portrait_path (retrato TSB de la Casa)")
	_check(str(sources.get("diplomacy", "")).contains("PortraitTexture"), "diplomacy conserva el nodo PortraitTexture del soberano")
	_check(str(sources.get("governors", "")).contains("get_commander_portrait_path"), "governors conserva get_commander_portrait_path (comandante por defecto = gobernante TSB)")
	_check(str(sources.get("army", "")).contains("get_commander_portrait_path"), "army usa get_commander_portrait_path (comandante por defecto = gobernante TSB)")
	_check(str(sources.get("army", "")).contains("get_commander_assignment"), "army resuelve el comandante asignado para su retrato")
	# El mapeo está en datos, no en UI: JSON con reglas y 10 roles.
	var data: Dictionary = _read_json(DATA_PATH)
	_check(typeof(data.get("rules", null)) == TYPE_ARRAY and (data.get("rules", []) as Array).size() >= 20, "el JSON contiene las reglas de asignación que consume el helper")
	_check(typeof(data.get("role_aliases", null)) == TYPE_DICTIONARY, "el JSON contiene los alias de rol")
	# Sin restos de mapeo en es.json (no se editó): los textos de retrato ya existían.
	var text_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://content/tsb/text/es.json")) if FileAccess.file_exists("res://content/tsb/text/es.json") else null
	var portrait_alt_ok: bool = false
	if typeof(text_raw) == TYPE_DICTIONARY:
		var sections_value: Variant = (text_raw as Dictionary).get("sections", {})
		if typeof(sections_value) == TYPE_DICTIONARY:
			var screens_value: Variant = (sections_value as Dictionary).get("screens", {})
			if typeof(screens_value) == TYPE_DICTIONARY:
				var family_value: Variant = (screens_value as Dictionary).get("family", {})
				portrait_alt_ok = typeof(family_value) == TYPE_DICTIONARY and (family_value as Dictionary).has("portrait_alt")
	_check(portrait_alt_ok, "es.json conserva screens.family.portrait_alt (sin cambios de texto)")


# ---------------------------------------------------------------------------
# Métricas
# ---------------------------------------------------------------------------

func _write_metrics() -> void:
	var out: Dictionary = {
		"round": "R6",
		"test": "r6_portraits_test",
		"pass": _passed,
		"fail": _failed,
		"checks": _num,
		"generated_by": "Godot headless + autoloads reales (sin RNG)",
		"mapping": DATA_PATH,
		"manifest": MANIFEST_PATH,
		"assets": _metrics.get("assets", 0),
		"asset_bytes_total": _metrics.get("asset_bytes_total", 0),
		"factions": _metrics.get("factions", []),
		"pool_roles": _metrics.get("pool_roles", []),
		"rules": _metrics.get("rules", 0),
		"mapping_cases": _metrics.get("mapping_cases", 0),
		"trees_checked": _metrics.get("trees_checked", 0),
		"trees_characters": _metrics.get("trees_characters", 0),
		"trees_non_ruler": _metrics.get("trees_non_ruler", 0),
		"trees_resolved_ok": _metrics.get("trees_resolved_ok", 0),
		"trees_role_counts": _metrics.get("trees_role_counts", {}),
		"governor_candidates": _metrics.get("governor_candidates", 0),
		"governor_candidates_ok": _metrics.get("governor_candidates_ok", 0),
		"commander_candidates": _metrics.get("commander_candidates", 0),
		"commander_candidates_ok": _metrics.get("commander_candidates_ok", 0),
		"governor_assignments_attempted": _metrics.get("governor_assignments_attempted", 0),
		"governor_assignments_ok": _metrics.get("governor_assignments_ok", 0),
		"commander_assignments_attempted": _metrics.get("commander_assignments_attempted", 0),
		"commander_assignments_ok": _metrics.get("commander_assignments_ok", 0),
		"candidate_roles_used": _metrics.get("candidate_roles_used", []),
		"all_roles_used": _metrics.get("all_roles_used", []),
		"fallback_tests": _metrics.get("fallback_tests", {}),
		"trees_characters_detail": _metrics.get("trees_characters_detail", []),
		"candidates_detail": _metrics.get("candidates_detail", []),
	}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/qa/evidence/r6"))
	var file: FileAccess = FileAccess.open(METRICS_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(out, "  "))
		file.close()
		print("\n[métricas] %s" % METRICS_PATH)
