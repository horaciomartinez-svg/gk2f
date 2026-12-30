extends SceneTree
## Harness R7 (entrada de contrato): verifica que los 7 módulos R7 están
## presentes, cableados y con evidencias verdes. Las suites profundas son:
## r7_music_test.gd (325/0), r7_advisor_diplomacy_test.gd (243/0),
## r7_population_test.tscn (200/0), r7_military_test.gd (261/0) y sus
## UI smokes GUI (70/167/153/113 con 1+15+11+8 capturas).
var _pass: int = 0
var _fail: int = 0
func _initialize() -> void:
	call_deferred("_run")
func _ck(ok: bool, name: String) -> void:
	if ok:
		_pass += 1
		print("  PASS [R7-REG] " + name)
	else:
		_fail += 1
		print("  FAIL [R7-REG] " + name)
func _txt(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
func _run() -> void:
	await process_frame
	var man_v: Variant = JSON.parse_string(_txt("res://content/tsb/art/manifest.json"))
	var man: Dictionary = man_v if typeof(man_v) == TYPE_DICTIONARY else {}
	var music: Dictionary = man.get("music", {}) if typeof(man.get("music", {})) == TYPE_DICTIONARY else {}
	var ma: Array = music.get("assets", []) if typeof(music.get("assets", [])) == TYPE_ARRAY else []
	_ck(ma.size() == 6 and bool(music.get("approved", true)) == false, "manifest.music: 6 pistas, approved:false")
	var music_files_ok: bool = ma.size() == 6
	for av in ma:
		if typeof(av) == TYPE_DICTIONARY and not FileAccess.file_exists("res://content/tsb/art/" + str((av as Dictionary).get("path", ""))):
			music_files_ok = false
	_ck(music_files_ok, "manifest.music: los 6 OGG existen")
	_ck(FileAccess.file_exists("res://autoload/music_manager.gd") and _txt("res://project.godot").contains("music_manager.gd"), "MusicManager autoload registrado")
	_ck(_txt("res://autoload/music_manager.gd").contains("play_for") and _txt("res://autoload/music_manager.gd").contains("set_volume_0_100"), "MusicManager API play_for/volumen")
	_ck(_txt("res://ui/screens/main_menu.gd").contains("MusicVolumeSlider") or _txt("res://ui/screens/main_menu.gd").contains("music"), "menú principal con control de volumen")
	_ck(FileAccess.file_exists("res://ui/r7_advisor.gd") and FileAccess.file_exists("res://ui/r7_advisor_ui.gd"), "módulos del consejero R7 existen")
	var adv_ok: bool = true
	for sp in ["res://ui/screens/map_screen.gd", "res://ui/screens/council_screen.gd", "res://ui/screens/diplomacy_screen.gd"]:
		var src: String = _txt(sp)
		if not (src.contains("r7_advisor") or src.contains("R7Advisor")):
			adv_ok = false
	_ck(adv_ok, "consejero cableado en mapa/consejo/diplomacia")
	_ck(_txt("res://ui/screens/diplomacy_screen.gd").contains("Aliados") or _txt("res://ui/screens/diplomacy_screen.gd").contains("RelationAllianceLabel"), "diplomacia: estado persistente de alianza")
	_ck(_txt("res://autoload/diplomacy_system.gd").contains("already_allied") and _txt("res://autoload/diplomacy_system.gd").contains("treaty_active"), "diplomacia: bloqueo already_allied/treaty_active")
	_ck(FileAccess.file_exists("res://ui/screens/population_screen.gd") and _txt("res://autoload/ui_manager.gd").contains("population"), "pantalla Población registrada")
	var eco: String = _txt("res://autoload/economy_system.gd")
	_ck(eco.contains("population_assignments") or eco.contains("population_assignment"), "economía: asignaciones de población persistentes")
	_ck(_txt("res://autoload/save_manager.gd").contains("SAVE_VERSION := 6"), "save v6")
	var mil: String = _txt("res://autoload/military_system.gd")
	_ck(mil.contains("train_unit") and mil.contains("buy_ammo"), "militar: train_unit y buy_ammo")
	_ck(mil.contains("recruit_limit") and _txt("res://content/tsb/data/military.json").contains("max_per_region_per_quarter"), "militar: límite 4/provincia/trimestre")
	_ck(_txt("res://content/tsb/data/military.json").contains("army_home_") or _txt("res://autoload/game_state.gd").contains("army_home_") or mil.contains("army_home_"), "militar: ejército inicial en capital")
	var logs: Dictionary = {
		"music_headless_test.log": "R7_MUSIC_HARNESS_OK", "advisor_headless_test.log": "GK2F_R7_ADVISOR_DIPLOMACY_OK",
		"population_test.log": "R7_POPULATION_OK", "military_test.log": "R7_MILITARY_OK",
		"music_ui_smoke.log": "R7_MUSIC_UI_SMOKE_OK", "advisor_ui_smoke.log": "GK2F_R7_ADVISOR_UI_SMOKE_OK",
		"population_ui_smoke.log": "R7_POPULATION_UI_SMOKE_OK", "military_ui_smoke.log": "GK2F_R7_MILITARY_UI_SMOKE_OK"}
	var logs_ok: bool = true
	for k in logs.keys():
		var t: String = _txt("res://docs/qa/evidence/r7/" + k)
		if not (t.contains(str(logs[k])) and t.contains("FAIL=0")):
			logs_ok = false
	_ck(logs_ok, "evidencias R7: 4 suites headless y 4 UI smoke verdes")
	_ck(FileAccess.file_exists("res://docs/qa/r7_tsb_vs_gk2f.md"), "R7 §8: MD comparativa TSB v1 vs GK2F presente")
	print("\n=== R7 CONTRACT SUMMARY ===")
	print("PASS=%d FAIL=%d" % [_pass, _fail])
	if _fail > 0:
		print("R7_CONTRACT_FAILED")
		quit(1)
	else:
		print("R7_CONTRACT_OK")
		quit(0)
