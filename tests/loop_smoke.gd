extends Node
## Smoke MCP: simula un año completo (4 trimestres) sin UI, usando los
## autoloads reales del proyecto. Se ejecuta con:
##   godot --headless --path . res://tests/loop_smoke.tscn
## o vía MCP `godot_run --scene res://tests/loop_smoke.tscn`.


func _ready() -> void:
	await get_tree().process_frame
	var engine: TurnEngine = get_node_or_null("/root/Engine") as TurnEngine
	var state: GameState = get_node_or_null("/root/State") as GameState
	var save: SaveManager = get_node_or_null("/root/Save") as SaveManager
	if engine == null or state == null or save == null:
		print("GK2F_R1_LOOP_SMOKE_FAIL: autoloads ausentes")
		get_tree().quit(1)
		return
	save.delete_save("autosave")
	engine.start_new_game("francia", 1337, "principiante")
	print("LOOP_SMOKE initial_hud=%s" % engine.get_hud_text())
	var expected_names: Array = ["Primavera", "Verano", "Otoño", "Invierno"]
	var failed: bool = false
	if engine.get_hud_text() != "Primavera 1337 — Tesoro: 8000 oro — PG: 38/38":
		print("GK2F_R1_LOOP_SMOKE_FAIL: HUD inicial inesperado")
		failed = true
	for i in range(4):
		var expected_hud: String = "%s 1337 — Tesoro: 8000 oro — PG: 38/38" % str(expected_names[i])
		if engine.get_hud_text() != expected_hud:
			print("GK2F_R1_LOOP_SMOKE_FAIL: HUD inesperado: %s" % engine.get_hud_text())
			failed = true
		var result: Dictionary = engine.end_turn()
		print("LOOP_SMOKE turn_%d resolved=%s next=%s year_ended=%s chronicle=%d autosaved=%s" % [
			i + 1,
			str(result.get("season_label", "")),
			str(result.get("next_season_label", "")),
			str(result.get("year_ended", false)),
			state.chronicle.size(),
			str(result.get("autosaved", false)),
		])
		if not bool(result.get("autosaved", false)):
			print("GK2F_R1_LOOP_SMOKE_FAIL: autosave ausente en turno %d" % (i + 1))
			failed = true
	if state.year != 1338 or state.quarter != 1:
		print("GK2F_R1_LOOP_SMOKE_FAIL: estado final año=%d trimestre=%d" % [state.year, state.quarter])
		failed = true
	if state.chronicle.size() != 1:
		print("GK2F_R1_LOOP_SMOKE_FAIL: crónica anual=%d" % state.chronicle.size())
		failed = true
	if not FileAccess.file_exists(save.get_save_path("autosave")):
		print("GK2F_R1_LOOP_SMOKE_FAIL: no existe autosave")
		failed = true
	if failed:
		get_tree().quit(1)
		return
	print("GK2F_R1_LOOP_SMOKE_OK year=%d quarter=%d chronicle=%d hud=%s state_sha256=%s" % [
		state.year,
		state.quarter,
		state.chronicle.size(),
		engine.get_hud_text(),
		state.canonical_hash(),
	])
	get_tree().quit(0)
