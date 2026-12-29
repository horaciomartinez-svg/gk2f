extends Node
## Smoke MCP R3: simula DOS AÑOS (8 trimestres) de la campaña «Dos Coronas» con la
## economía y la IA militar reales (recluta, ejércitos, guerras, batallas headless)
## y autosave v3. El jugador ataca una vez en el primer trimestre y luego observa
## cómo evoluciona el mundo.
## Uso: godot --headless --path . res://tests/loop_smoke_r3.tscn
## o vía MCP godot_run {scene:"res://tests/loop_smoke_r3.tscn", frames:300}.


func _ready() -> void:
	await get_tree().process_frame
	var engine: TurnEngine = get_node_or_null("/root/Engine") as TurnEngine
	var state: GameState = get_node_or_null("/root/State") as GameState
	var save: SaveManager = get_node_or_null("/root/Save") as SaveManager
	var eco: EconomySystem = get_node_or_null("/root/Economy") as EconomySystem
	var mil: MilitarySystem = get_node_or_null("/root/Military") as MilitarySystem
	if engine == null or state == null or save == null or eco == null or mil == null:
		print("GK2F_R3_LOOP_SMOKE_FAIL: autoloads ausentes")
		get_tree().quit(1)
		return
	save.delete_save("autosave")
	engine.start_new_game("france", 1337, "principiante")
	print("LOOP_R3 initial_hud=%s regions=%d units=%d armies=%d" % [engine.get_hud_text(), state.regions.size(), mil.get_unit_ids().size(), mil.get_armies("").size()])
	var failed: bool = false
	if state.regions.size() != 47 or not state.is_campaign:
		print("GK2F_R3_LOOP_SMOKE_FAIL: campaña no cargada (regiones=%d)" % state.regions.size())
		failed = true
	if mil.get_unit_ids().size() != 17:
		print("GK2F_R3_LOOP_SMOKE_FAIL: unidades militares=%d (esperadas 17)" % mil.get_unit_ids().size())
		failed = true
	# --- Primer trimestre: el jugador recluta, forma y ataca Sur de Inglaterra (N1) ---
	var r1: Dictionary = mil.recruit("france", "region_normandia", "militia_spearman", 2)
	var r2: Dictionary = mil.form_army("france", "region_normandia")
	var atk: Dictionary = mil.attack_region("france", "region_inglaterra_sur", ["army_1"])
	print("LOOP_R3 player recruit=%s form=%s attack=%s type=%s war=%s pending=%s" % [
		str(r1.get("ok", false)), str(r2.get("ok", false)), str(atk.get("ok", false)),
		str(atk.get("battle_type", "")), str(atk.get("war_declared", false)), str(atk.get("pending", false)),
	])
	if not (bool(r1.get("ok", false)) and bool(r2.get("ok", false)) and bool(atk.get("ok", false))):
		print("GK2F_R3_LOOP_SMOKE_FAIL: el jugador no pudo reclutar/formar/atacar")
		failed = true
	if str(atk.get("battle_type", "")) != "N1":
		print("GK2F_R3_LOOP_SMOKE_FAIL: ataque inicial debía ser N1 y fue %s" % str(atk.get("battle_type", "")))
		failed = true
	var player_battle: Dictionary = atk.get("result", {})
	var player_battles: int = 1 if not player_battle.is_empty() else 0
	if player_battles != 1 or not bool(player_battle.get("attacker_won", false)):
		print("GK2F_R3_LOOP_SMOKE_FAIL: batalla inicial N1 no ganada")
		failed = true
	if str(state.get_region("region_inglaterra_sur").get("faction", "")) != "france":
		print("GK2F_R3_LOOP_SMOKE_FAIL: Sur de Inglaterra no quedó ocupada por Francia tras la batalla inicial")
		failed = true
	var reports: Array = state.military.get("quarter_reports", [])
	print("LOOP_R3 player battle type=%s winner=%s losses=%d/%d captured=%s" % [
		str(player_battle.get("type", "")), str(player_battle.get("winner", "")),
		int(player_battle.get("attacker_losses", 0)), int(player_battle.get("defender_losses", 0)),
		str(player_battle.get("region_captured", false)),
	])
	# --- 8 trimestres (2 años) con IA militar real ---
	for i in range(8):
		var quarter_label: String = engine.get_season_label()
		var result: Dictionary = engine.end_turn()
		var econ: Dictionary = result.get("economy_result", {})
		var mil_res: Dictionary = econ.get("military", {})
		var ai_armies: int = 0
		for a in mil.get_armies(""):
			if str((a as Dictionary).get("faction", "")) != "france":
				ai_armies += 1
		var wars: Array = mil.get_wars("")
		var occ: Dictionary = mil.get_occupations()
		var evs: Array = econ.get("events", [])
		var ev_id: String = str((evs[0] as Dictionary).get("id", "")) if not evs.is_empty() else ""
		var rep: Array = mil_res.get("reports", []) if typeof(mil_res.get("reports", [])) == TYPE_ARRAY else []
		print("LOOP_R3 turn_%d %s resolved=%s next=%s year_ended=%s chronicle=%d autosaved=%s events=%s reports=%d ai_armies=%d wars=%d occupations=%d treasury=%d" % [
			i + 1, quarter_label, str(result.get("season_label", "")), str(result.get("next_season_label", "")),
			str(result.get("year_ended", false)), state.chronicle.size(), str(result.get("autosaved", false)),
			ev_id, rep.size(), ai_armies, wars.size(), occ.size(), state.treasury,
		])
		if not bool(result.get("autosaved", false)):
			print("GK2F_R3_LOOP_SMOKE_FAIL: autosave ausente en turno %d" % (i + 1))
			failed = true
		if mil.has_active_battle():
			print("GK2F_R3_LOOP_SMOKE_FAIL: batalla táctica sin resolver al cerrar el turno %d" % (i + 1))
			failed = true
		for rid in occ.keys():
			var o: Dictionary = occ[rid]
			if str(state.get_region(str(rid)).get("faction", "")) != str(o.get("by", "")):
				print("GK2F_R3_LOOP_SMOKE_FAIL: ocupación inconsistente en %s" % str(rid))
				failed = true
	if state.year != 1339 or state.quarter != 1:
		print("GK2F_R3_LOOP_SMOKE_FAIL: estado final año=%d trimestre=%d" % [state.year, state.quarter])
		failed = true
	if state.chronicle.size() != 2:
		print("GK2F_R3_LOOP_SMOKE_FAIL: crónica anual=%d (esperadas 2)" % state.chronicle.size())
		failed = true
	if state.economy.get("event_log", []).size() != 8:
		print("GK2F_R3_LOOP_SMOKE_FAIL: event_log=%d (esperados 8)" % state.economy.get("event_log", []).size())
		failed = true
	if state.rng_position <= 0:
		print("GK2F_R3_LOOP_SMOKE_FAIL: rng_position no avanzó")
		failed = true
	var final_ai_armies: int = 0
	for a in mil.get_armies(""):
		if str((a as Dictionary).get("faction", "")) != "france":
			final_ai_armies += 1
	if final_ai_armies < 5:
		print("GK2F_R3_LOOP_SMOKE_FAIL: ejércitos IA=%d (esperados >=5)" % final_ai_armies)
		failed = true
	if mil.get_wars("").size() < 1:
		print("GK2F_R3_LOOP_SMOKE_FAIL: sin guerras tras 2 años")
		failed = true
	# En dos años la IA puede reconquistar o atacar al jugador: no se exige un
	# mapa concreto, pero Francia debe seguir existiendo y el mundo ser coherente.
	if state.get_owned_region_count("france") < 1:
		print("GK2F_R3_LOOP_SMOKE_FAIL: Francia se quedó sin regiones")
		failed = true
	if mil.get_occupations().is_empty():
		print("GK2F_R3_LOOP_SMOKE_FAIL: sin ocupaciones tras 2 años")
		failed = true
	if not FileAccess.file_exists(save.get_save_path("autosave")):
		print("GK2F_R3_LOOP_SMOKE_FAIL: no existe autosave")
		failed = true
	else:
		var autosave_info: Dictionary = save._read_header("autosave")
		if int(autosave_info.get("version", -1)) != SaveManager.SAVE_VERSION:
			print("GK2F_R3_LOOP_SMOKE_FAIL: autosave con versión %s" % str(autosave_info.get("version", -1)))
			failed = true
	# El autosave debe cargar con el estado militar intacto
	var before_hash: String = state.canonical_hash()
	var before_armies: int = mil.get_armies("").size()
	var before_wars: int = mil.get_wars("").size()
	var before_occ: int = mil.get_occupations().size()
	if not save.load_game("autosave"):
		print("GK2F_R3_LOOP_SMOKE_FAIL: el autosave v3 no carga")
		failed = true
	else:
		if state.canonical_hash() != before_hash or mil.get_armies("").size() != before_armies or mil.get_wars("").size() != before_wars or mil.get_occupations().size() != before_occ:
			print("GK2F_R3_LOOP_SMOKE_FAIL: el autosave no restaura el estado militar")
			failed = true
	if failed:
		print("GK2F_R3_LOOP_SMOKE_FAILED")
		get_tree().quit(1)
		return
	var ai_armies_final: int = 0
	for a in mil.get_armies(""):
		if str((a as Dictionary).get("faction", "")) != "france":
			ai_armies_final += 1
	print("GK2F_R3_LOOP_SMOKE_OK year=%d quarter=%d chronicle=%d events=%d rng_position=%d treasury=%d ai_armies=%d wars=%d occupations=%d player_regions=%d hud=%s state_sha256=%s" % [
		state.year, state.quarter, state.chronicle.size(), state.economy.get("event_log", []).size(),
		state.rng_position, state.treasury, ai_armies_final, mil.get_wars("").size(), mil.get_occupations().size(),
		state.get_owned_region_count("france"), engine.get_hud_text(), state.canonical_hash(),
	])
	get_tree().quit(0)
