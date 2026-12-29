extends Node
## Smoke MCP R2: simula DOS AÑOS (8 trimestres) de la campaña «Dos Coronas»
## con la economía real (producción, eventos, IA, expedición) y autosave.
## Uso: godot --headless --path . res://tests/loop_smoke_r2.tscn
## o vía MCP godot_run {scene:"res://tests/loop_smoke_r2.tscn", frames:240}.


func _ready() -> void:
	await get_tree().process_frame
	var engine: TurnEngine = get_node_or_null("/root/Engine") as TurnEngine
	var state: GameState = get_node_or_null("/root/State") as GameState
	var save: SaveManager = get_node_or_null("/root/Save") as SaveManager
	var eco: EconomySystem = get_node_or_null("/root/Economy") as EconomySystem
	if engine == null or state == null or save == null or eco == null:
		print("GK2F_R2_LOOP_SMOKE_FAIL: autoloads ausentes")
		get_tree().quit(1)
		return
	save.delete_save("autosave")
	engine.start_new_game("france", 1337, "principiante")
	print("LOOP_R2 initial_hud=%s regions=%d events=%d" % [engine.get_hud_text(), state.regions.size(), state.economy.get("event_log", []).size()])
	var failed: bool = false
	if state.regions.size() != 47 or not state.is_campaign:
		print("GK2F_R2_LOOP_SMOKE_FAIL: campaña no cargada (regiones=%d)" % state.regions.size())
		failed = true
	var origin: String = eco.get_market_hub("france")
	var sent: Dictionary = eco.send_expedition("france", origin, "region_burgos", 2, 500)
	if not bool(sent.get("ok", false)):
		print("GK2F_R2_LOOP_SMOKE_FAIL: no se pudo enviar la expedición inicial (%s)" % str(sent.get("reason", "")))
		failed = true
	var resolved_at_turn: int = 0
	for i in range(8):
		var quarter_label: String = engine.get_season_label()
		var result: Dictionary = engine.end_turn()
		var econ: Dictionary = result.get("economy_result", {})
		var exp_count: int = (econ.get("expeditions", []) as Array).size()
		if exp_count > 0 and resolved_at_turn == 0:
			resolved_at_turn = i + 1
		var events: Array = econ.get("events", [])
		var event_id: String = str((events[0] as Dictionary).get("id", "")) if not events.is_empty() else ""
		print("LOOP_R2 turn_%d %s resolved=%s next=%s year_ended=%s chronicle=%d autosaved=%s events=%s exp_resolved=%d treasury=%d" % [
			i + 1,
			quarter_label,
			str(result.get("season_label", "")),
			str(result.get("next_season_label", "")),
			str(result.get("year_ended", false)),
			state.chronicle.size(),
			str(result.get("autosaved", false)),
			event_id,
			exp_count,
			state.treasury,
		])
		if not bool(result.get("autosaved", false)):
			print("GK2F_R2_LOOP_SMOKE_FAIL: autosave ausente en turno %d" % (i + 1))
			failed = true
	if resolved_at_turn != 3:
		print("GK2F_R2_LOOP_SMOKE_FAIL: la expedición debía resolverse en el turno 3 y se resolvió en %d" % resolved_at_turn)
		failed = true
	if state.year != 1339 or state.quarter != 1:
		print("GK2F_R2_LOOP_SMOKE_FAIL: estado final año=%d trimestre=%d" % [state.year, state.quarter])
		failed = true
	if state.chronicle.size() != 2:
		print("GK2F_R2_LOOP_SMOKE_FAIL: crónica anual=%d (esperadas 2)" % state.chronicle.size())
		failed = true
	if state.economy.get("event_log", []).size() != 8:
		print("GK2F_R2_LOOP_SMOKE_FAIL: event_log=%d (esperados 8)" % state.economy.get("event_log", []).size())
		failed = true
	if state.rng_position <= 0:
		print("GK2F_R2_LOOP_SMOKE_FAIL: rng_position no avanzó")
		failed = true
	if not FileAccess.file_exists(save.get_save_path("autosave")):
		print("GK2F_R2_LOOP_SMOKE_FAIL: no existe autosave")
		failed = true
	else:
		var autosave_info: Dictionary = save._read_header("autosave")
		if int(autosave_info.get("version", -1)) != SaveManager.SAVE_VERSION:
			print("GK2F_R2_LOOP_SMOKE_FAIL: autosave con versión %s" % str(autosave_info.get("version", -1)))
			failed = true
	if failed:
		print("GK2F_R2_LOOP_SMOKE_FAILED")
		get_tree().quit(1)
		return
	print("GK2F_R2_LOOP_SMOKE_OK year=%d quarter=%d chronicle=%d events=%d rng_position=%d treasury=%d hud=%s state_sha256=%s" % [
		state.year,
		state.quarter,
		state.chronicle.size(),
		state.economy.get("event_log", []).size(),
		state.rng_position,
		state.treasury,
		engine.get_hud_text(),
		state.canonical_hash(),
	])
	get_tree().quit(0)
