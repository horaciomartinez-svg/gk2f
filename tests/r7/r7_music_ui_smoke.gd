extends Node
## R7 §1 — UI smoke de música de fondo y volumen en modo GUI (SubViewport
## 1920×1080, escena real `scenes/main.tscn` + autoloads reales).
##
## Uso (GUI, render real):
##   python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode gui \
##     --log docs/qa/evidence/r7/music_ui_smoke.log --timeout 540 \
##     --arg=res://tests/r7/r7_music_ui_smoke.tscn
##
## Verifica:
##   - main_menu suena menu_consort; HSlider "Volumen música" visible, 0..100,
##     etiqueta "70 %" y persistencia al moverlo (35 / 0 / 85 / 70);
##   - volumen 0 silencia (player.volume_db ≤ -60 dB) sin detener el stream;
##     AudioServer (driver/mix rate) y dB del player coherentes;
##   - new_game conserva menu_consort; map suena map_estampie;
##   - pantallas de gestión (council, family, diplomacy, armies, governors,
##     market, crafts, expedition, build, recruit) mantienen map_estampie;
##   - chronicle y bulletin suenan year_end;
##   - end_fanfare se puede invocar (play_for("campaign_end", true));
##   - batalla activa simulada en State.military.battle (N3/N2) cambia
##     automáticamente a battle_n3_combat / battle_n2_march sin navegar;
##   - un único AudioStreamPlayer (BgmPlayer) en todo momento.
## Captura docs/qa/evidence/r7/music_menu_volumen.png (slider visible) y
## escribe docs/qa/evidence/r7/r7_music_metrics.json.
## Restaura el estado de batalla y los settings de música previos al terminar.

const RESOLUTION := Vector2i(1920, 1080)
const EVIDENCE_DIR := "res://docs/qa/evidence/r7/"
const SCREENSHOT := "music_menu_volumen.png"
const METRICS := "r7_music_metrics.json"
const TRACK_LENGTHS := {
	"menu_consort": 80.0,
	"map_estampie": 72.0,
	"battle_n2_march": 64.286,
	"battle_n3_combat": 65.455,
	"year_end": 43.636,
	"end_fanfare": 36.0,
}
const MANAGEMENT_SCREENS := [
	"council", "family", "diplomacy", "armies", "governors",
	"market", "crafts", "expedition", "build", "recruit",
]

var _viewport: SubViewport
var _scene: Control
var _ui: UIManager
var _state: GameState
var _save: SaveManager
var _music: Node
var _player: AudioStreamPlayer
var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _checks: Array[Dictionary] = []
var _steps: Array[Dictionary] = []
var _volume_steps: Array[Dictionary] = []
var _captures: Array[Dictionary] = []
var _old_volume: float = 70.0
var _old_enabled: bool = true


func _ready() -> void:
	await _run()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(EVIDENCE_DIR))
	_ui = get_node_or_null("/root/UI") as UIManager
	_state = get_node_or_null("/root/State") as GameState
	_save = get_node_or_null("/root/Save") as SaveManager
	_music = get_node_or_null("/root/Music")
	if _ui == null or _state == null or _save == null or _music == null:
		print("GK2F_R7_MUSIC_UI_SMOKE_FAIL: autoloads ausentes (UI=%s State=%s Save=%s Music=%s)" % [str(_ui), str(_state), str(_save), str(_music)])
		get_tree().quit(1)
		return
	_player = _music.call("get_player") as AudioStreamPlayer
	_old_volume = float(_music.call("get_volume_0_100"))
	_old_enabled = bool(_music.call("is_enabled"))
	_save.clear_all_saves()
	# Arranque directo en el menú (sin intro), igual que los smokes R4/R5.
	_ui.intro_enabled = false
	_music.call("stop")
	_music.call("set_enabled", true)
	_music.call("set_volume_0_100", 70.0)
	await _settle(3)

	_viewport = SubViewport.new()
	_viewport.size = RESOLUTION
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_viewport.disable_3d = true
	add_child(_viewport)
	var scene_resource: PackedScene = load("res://scenes/main.tscn")
	_scene = scene_resource.instantiate() as Control
	_viewport.add_child(_scene)
	await _settle(6)
	await _wait(0.9)
	_log("R7 MUSIC UI_SMOKE start; viewport=%s screen=%s driver=%s mix_rate=%s" % [
		str(_viewport.get_texture().get_size()), _ui.get_current_screen_id(),
		AudioServer.get_driver_name(), str(AudioServer.get_mix_rate())])
	_check(_ui.get_current_screen_id() == "main_menu", "pantalla inicial = main_menu")
	await _expect_track("main_menu", "menu_consort", 0.9, "menú principal")

	# ---------------------------------------------------------------------
	# 1. Control de volumen en el menú
	# ---------------------------------------------------------------------
	var menu: BaseScreen = _ui.get_current_screen()
	var slider: HSlider = _find_node(menu, "MusicVolumeSlider") as HSlider
	var label: Label = _find_node(menu, "MusicVolumeLabel") as Label
	var value_label: Label = _find_node(menu, "MusicVolumeValue") as Label
	_check(slider != null, "main_menu: HSlider MusicVolumeSlider presente")
	_check(label != null and label.text == "Volumen música", "main_menu: etiqueta «Volumen música» presente", "texto=%s" % (label.text if label != null else "<sin label>"))
	_check(value_label != null, "main_menu: etiqueta de valor MusicVolumeValue presente")
	if slider == null or label == null or value_label == null:
		await _finish()
		return
	_check(slider.is_visible_in_tree(), "slider de volumen visible en el menú")
	_check(slider.min_value == 0.0 and slider.max_value == 100.0 and slider.step == 1.0, "slider 0..100 paso 1")
	_check_eq_f(slider.value, 70.0, "slider arranca en 70 (valor por defecto)")
	_check_eq_s(value_label.text, "70 %", "etiqueta de valor = «70 %»")
	_check_eq_f(float(_music.call("get_volume_0_100")), 70.0, "Music.get_volume_0_100() = 70")
	_check_eq_i(int(_music.call("get_player_count")), 1, "un único AudioStreamPlayer (BgmPlayer)")
	_check_near(_player.volume_db, -8.10, 0.08, "player.volume_db ≈ -8.1 dB con volumen 70")
	_check_eq_i(_count_playing(), 1, "1 reproductor de música en playing")

	await _move_slider(slider, value_label, 35.0, "35 %", -14.11)
	await _move_slider(slider, value_label, 0.0, "0 %", -80.0)
	_check(_player.volume_db <= -60.0 and db_to_linear(_player.volume_db) < 0.001, "volumen 0 → silencio real (player.volume_db=%.1f, ganancia %.5f)" % [_player.volume_db, db_to_linear(_player.volume_db)])
	_check(bool(_music.call("is_playing")), "volumen 0 mantiene el stream activo (silencio, no stop)")
	_check(not AudioServer.is_bus_mute(0), "bus Master de AudioServer no se altera (mute solo de música por ganancia)")
	await _move_slider(slider, value_label, 85.0, "85 %", -6.41)
	await _capture(SCREENSHOT, "Menú principal con el control «Volumen música» (HSlider) al 85 % y música menu_consort sonando")
	await _move_slider(slider, value_label, 70.0, "70 %", -8.10)

	# ---------------------------------------------------------------------
	# 2. Menú → nueva partida → mapa
	# ---------------------------------------------------------------------
	await _press("NewGameButton")
	_check(_ui.get_current_screen_id() == "new_game", "NewGameButton → new_game")
	await _expect_track("new_game", "menu_consort", 0.7, "nueva partida (sigue menu_consort)")
	await _press("StartGameButton")
	_check(_ui.get_current_screen_id() == "map", "StartGameButton → map")
	await _expect_track("map", "map_estampie", 0.9, "mapa del reino")

	# ---------------------------------------------------------------------
	# 3. Pantallas de gestión → map_estampie
	# ---------------------------------------------------------------------
	await _press("HudCouncilButton", _ui.get_hud())
	_check(_ui.get_current_screen_id() == "council", "HudCouncilButton → council")
	await _expect_track("council", "map_estampie", 0.6, "Consejo")
	for sid in MANAGEMENT_SCREENS:
		if sid == "council":
			continue
		_ui.go_to(sid)
		await _settle(3)
		await _wait(0.45)
		_check(_ui.get_current_screen_id() == sid, "go_to(%s) muestra la pantalla" % sid)
		await _expect_track(sid, "map_estampie", 0.35, "gestión: %s" % sid)

	# ---------------------------------------------------------------------
	# 4. Crónica / boletín → year_end
	# ---------------------------------------------------------------------
	_ui.go_to("chronicle")
	await _settle(3)
	await _wait(0.8)
	_check(_ui.get_current_screen_id() == "chronicle", "go_to(chronicle) muestra la pantalla")
	await _expect_track("chronicle", "year_end", 0.3, "crónica")
	await _capture("music_cronica.png", "Crónica del reino con música year_end sonando (pantalla chronicle)")
	_ui.go_to("bulletin")
	await _settle(3)
	await _wait(0.5)
	_check(_ui.get_current_screen_id() == "bulletin", "go_to(bulletin) muestra la pantalla")
	await _expect_track("bulletin", "year_end", 0.35, "boletín")

	# ---------------------------------------------------------------------
	# 5. Mapa de nuevo; end_fanfare bajo demanda (sin pantalla de fin aún)
	# ---------------------------------------------------------------------
	_ui.go_to("map")
	await _settle(3)
	await _wait(0.9)
	await _expect_track("map", "map_estampie", 0.3, "vuelta al mapa")
	var got: String = str(_music.call("play_for", "campaign_end", true))
	_check(got == "end_fanfare", "play_for(campaign_end, true) devuelve end_fanfare")
	await _wait(0.9)
	_check(str(_music.call("get_audible_track")) == "end_fanfare" and bool(_music.call("is_playing")), "end_fanfare suena bajo demanda (hold)")
	_record_step("campaign_end", "end_fanfare")
	_check_near(_player.stream.get_length(), 36.0, 0.2, "longitud del stream end_fanfare ≈ 36 s")
	await _capture("music_mapa_fanfarria.png", "Mapa del reino con end_fanfare (play_for campaign_end, hold=true) como cierre de campaña bajo demanda")
	_music.call("play_for", "map")
	await _wait(0.9)
	await _expect_track("map", "map_estampie", 0.3, "mapa tras fanfarria")

	# ---------------------------------------------------------------------
	# 6. Batalla activa simulada (N3 / N2) sin librar una batalla real
	# ---------------------------------------------------------------------
	var old_battle: Variant = _state.military.get("battle", {})
	var old_last: Variant = _state.military.get("last_battle", {})
	_state.military["battle"] = {"id": "r7_music_fake_n3", "type": "N3", "finished": false}
	await _wait(0.9)
	_check(_ui.get_current_screen_id() == "map", "sigue en map durante la batalla activa simulada N3")
	await _expect_track("map", "battle_n3_combat", 0.3, "batalla activa N3 (detección automática)")
	_check_near(_player.stream.get_length(), 65.455, 0.2, "longitud del stream battle_n3_combat ≈ 65.5 s")
	_state.military["battle"] = {"id": "r7_music_fake_n2", "type": "N2", "finished": false}
	await _wait(0.9)
	await _expect_track("map", "battle_n2_march", 0.3, "batalla activa N2 (detección automática)")
	_check_near(_player.stream.get_length(), 64.286, 0.2, "longitud del stream battle_n2_march ≈ 64.3 s")
	_state.military["battle"] = old_battle
	_state.military["last_battle"] = old_last
	await _wait(0.9)
	await _expect_track("map", "map_estampie", 0.3, "fin de batalla simulada → vuelve map_estampie")

	# ---------------------------------------------------------------------
	# 7. set_enabled(false/true) con seguimiento automático
	# ---------------------------------------------------------------------
	_music.call("set_enabled", false)
	await _wait(0.7)
	_check(not bool(_music.call("is_playing")), "set_enabled(false) detiene la música")
	_music.call("set_enabled", true)
	await _wait(1.0)
	_check(bool(_music.call("is_playing")) and str(_music.call("get_audible_track")) == "map_estampie", "set_enabled(true) reanuda automáticamente map_estampie en map")
	_record_step("map (reenable)", "map_estampie")

	await _finish()


# ---------------------------------------------------------------------------
# Pasos y comprobaciones
# ---------------------------------------------------------------------------

func _expect_track(screen_id: String, expected: String, wait_s: float, label: String) -> void:
	await _wait(wait_s)
	var current: String = str(_music.call("get_current_track"))
	var audible: String = str(_music.call("get_audible_track"))
	var playing: bool = bool(_music.call("is_playing"))
	var players: int = _count_playing()
	var n_players: int = int(_music.call("get_player_count"))
	var loop_ok: bool = _player.stream is AudioStreamOggVorbis and bool((_player.stream as AudioStreamOggVorbis).loop)
	var len_ok: bool = _player.stream is AudioStreamOggVorbis and absf((_player.stream as AudioStreamOggVorbis).get_length() - float(TRACK_LENGTHS.get(expected, 0.0))) <= 0.2
	var ok: bool = _ui.get_current_screen_id() == screen_id and current == expected and audible == expected and playing and players == 1 and n_players == 1 and loop_ok and len_ok
	_log("STATE %s: screen=%s current=%s audible=%s playing=%s players=%d/%d loop=%s len_ok=%s vol=%s%% db=%.2f" % [
		label, _ui.get_current_screen_id(), current, audible, str(playing), players, n_players, str(loop_ok), str(len_ok),
		str(_music.call("get_volume_0_100")), _player.volume_db])
	_check(ok, "%s: suena %s (un solo player, loop, pantalla %s)" % [label, expected, screen_id],
		"screen=%s current=%s audible=%s playing=%s playing_players=%d players=%d loop=%s len_ok=%s" % [
			_ui.get_current_screen_id(), current, audible, str(playing), players, n_players, str(loop_ok), str(len_ok)])
	_steps.append({
		"label": label, "screen": screen_id, "expected_track": expected,
		"current_track": current, "audible_track": audible, "is_playing": playing,
		"playing_players": players, "player_count": n_players, "loop": loop_ok,
		"stream_length_s": _player.stream.get_length() if _player.stream != null else -1.0,
		"volume_0_100": float(_music.call("get_volume_0_100")), "player_volume_db": _player.volume_db,
		"ok": ok,
	})


func _move_slider(slider: HSlider, value_label: Label, value: float, expected_text: String, expected_db: float) -> void:
	slider.value = value
	await _settle(3)
	var db: float = _player.volume_db
	var silent: bool = value <= 0.0
	var db_ok: bool = (db <= -60.0) if silent else absf(db - expected_db) <= 0.06
	var ok: bool = absf(float(_music.call("get_volume_0_100")) - value) <= 0.01 and value_label.text == expected_text and db_ok
	_check(ok, "slider → %s: Music.volume=%s, player.volume_db=%.2f (esperado %.2f), etiqueta «%s»" % [
		expected_text, str(_music.call("get_volume_0_100")), db, expected_db, value_label.text],
		"value=%s music_vol=%s label=«%s» db=%.2f" % [str(slider.value), str(_music.call("get_volume_0_100")), value_label.text, db])
	_volume_steps.append({
		"slider_value": slider.value, "volume_0_100": float(_music.call("get_volume_0_100")),
		"value_label": value_label.text, "player_volume_db": db,
		"expected_db": expected_db, "silent": silent, "is_playing": bool(_music.call("is_playing")),
		"linear_gain": db_to_linear(db), "ok": ok,
	})


func _press(node_name: String, scope: Node = null) -> void:
	var root_node: Node = scope if scope != null else _ui.get_current_screen()
	var button: Button = _find_node(root_node, node_name) as Button
	_check(button != null and not button.disabled, "botón %s presente y habilitado" % node_name)
	if button != null:
		button.pressed.emit()
	await _settle(4)


func _capture(filename: String, description: String) -> void:
	await _settle(4)
	await RenderingServer.frame_post_draw
	var image: Image = _viewport.get_texture().get_image()
	if image == null:
		_check(false, "captura %s sin imagen" % filename)
		return
	var size_ok: bool = image.get_width() == RESOLUTION.x and image.get_height() == RESOLUTION.y
	_check(size_ok, "captura %s a 1920×1080" % filename, "size=%dx%d" % [image.get_width(), image.get_height()])
	var path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + filename)
	var err: int = image.save_png(path)
	_check(err == OK, "captura %s guardada" % filename, error_string(err) if err != OK else "")
	if err == OK:
		var sha: String = FileAccess.get_sha256(path)
		_captures.append({"file": filename, "description": description, "width": image.get_width(), "height": image.get_height(), "sha256": sha, "bytes": FileAccess.get_file_as_bytes(path).size()})
		print("  CAPTURE: %s (%dx%d) sha256=%s" % [filename, image.get_width(), image.get_height(), sha.substr(0, 16)])


func _record_step(label: String, expected: String) -> void:
	var current: String = str(_music.call("get_current_track"))
	var audible: String = str(_music.call("get_audible_track"))
	var playing: bool = bool(_music.call("is_playing"))
	_steps.append({
		"label": label, "screen": _ui.get_current_screen_id(), "expected_track": expected,
		"current_track": current, "audible_track": audible, "is_playing": playing,
		"playing_players": _count_playing(), "player_count": int(_music.call("get_player_count")),
		"stream_length_s": _player.stream.get_length() if _player.stream != null else -1.0,
		"volume_0_100": float(_music.call("get_volume_0_100")), "player_volume_db": _player.volume_db,
		"ok": current == expected and audible == expected and playing,
	})


func _count_playing() -> int:
	var n: int = 0
	for child in _music.get_children():
		if child is AudioStreamPlayer and (child as AudioStreamPlayer).playing:
			n += 1
	return n


func _check(condition: bool, name: String, detail: String = "") -> void:
	if condition:
		_passed += 1
		print("  PASS %s" % name)
	else:
		_failed += 1
		var line: String = name + ((" — " + detail) if detail != "" else "")
		_failures.append(line)
		print("  FAIL %s" % line)
	_checks.append({"name": name, "ok": condition, "detail": detail})


func _check_eq_f(actual: float, expected: float, name: String) -> void:
	_check(absf(actual - expected) <= 0.011, name, "esperado=%s actual=%s" % [str(expected), str(actual)])


func _check_eq_s(actual: String, expected: String, name: String) -> void:
	_check(actual == expected, name, "esperado=%s actual=%s" % [expected, actual])


func _check_eq_i(actual: int, expected: int, name: String) -> void:
	_check(actual == expected, name, "esperado=%d actual=%d" % [expected, actual])


func _check_near(actual: float, expected: float, tol: float, name: String) -> void:
	_check(absf(actual - expected) <= tol, name, "esperado=%.3f±%.3f actual=%.3f" % [expected, tol, actual])


func _find_node(root_node: Node, node_name: String) -> Node:
	if root_node == null:
		return null
	if root_node.name == node_name:
		return root_node
	for child in root_node.get_children():
		var found: Node = _find_node(child, node_name)
		if found != null:
			return found
	return null


func _settle(frames: int = 2) -> void:
	for i in range(frames):
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _log(message: String) -> void:
	print("[R7_MUSIC_UI] " + message)


func _finish() -> void:
	# Restaurar estado del usuario y limpiar la escena.
	if _music != null:
		_music.call("stop")
		_music.call("set_volume_0_100", clampf(_old_volume, 0.0, 100.0))
		_music.call("set_enabled", _old_enabled)
	if is_instance_valid(_scene):
		_scene.queue_free()
	if is_instance_valid(_viewport):
		_viewport.queue_free()
	await _settle(3)

	var cfg: ConfigFile = ConfigFile.new()
	var cfg_err: int = cfg.load("user://settings.cfg")
	var summary: Dictionary = {
		"phase": "R7 §1 — música de fondo",
		"test": "tests/r7/r7_music_ui_smoke.gd",
		"timestamp_utc": Time.get_datetime_string_from_system(true) + "Z",
		"timestamp_local": Time.get_datetime_string_from_system(false),
		"resolution": [RESOLUTION.x, RESOLUTION.y],
		"screen_initial": "main_menu",
		"driver": AudioServer.get_driver_name(),
		"audio_server_mix_rate": AudioServer.get_mix_rate(),
		"audio_server_master_db": AudioServer.get_bus_volume_db(0),
		"audio_server_master_mute": AudioServer.is_bus_mute(0),
		"volume_formula": "player.volume_db = linear_to_db(vol/100) + (-5.0) dB; 0 → -80 dB (silencio, stream activo)",
		"fade_out_s": 0.18,
		"fade_in_s": 0.22,
		"fade_total_s": 0.40,
		"poll_interval_s": 0.2,
		"passed": _passed,
		"failed": _failed,
		"total": _passed + _failed,
		"failures": _failures,
		"checks": _checks,
		"steps": _steps,
		"volume_steps": _volume_steps,
		"captures": _captures,
		"settings_file": "user://settings.cfg",
		"settings_after_restore": {
			"loaded": cfg_err == OK,
			"music_volume": float(cfg.get_value("audio", "music_volume", -1.0)) if cfg_err == OK else -1.0,
			"music_enabled": bool(cfg.get_value("audio", "music_enabled", true)) if cfg_err == OK else true,
		},
		"notes": [
			"Batalla N3/N2: se simula State.military.battle = {type:N3|N2, finished:false} para verificar la detección automática sin librar una batalla real; se restaura al terminar.",
			"end_fanfare: no existe aún pantalla de fin de campaña; se invoca play_for('campaign_end', true) y se comprueba que suena.",
			"En GUI el driver de audio real no es Dummy; el smoke headless r7_music_test.gd valida la reproducción con driver Dummy.",
		],
	}
	var mf: FileAccess = FileAccess.open(ProjectSettings.globalize_path(EVIDENCE_DIR + METRICS), FileAccess.WRITE)
	if mf != null:
		mf.store_string(JSON.stringify(summary, "  ") + "\n")
		mf.close()
	print("[R7_MUSIC_UI] métricas: %s (%d checks, %d steps, %d volume steps, %d captures)" % [METRICS, _checks.size(), _steps.size(), _volume_steps.size(), _captures.size()])
	print("\n=== R7 MUSIC UI SMOKE SUMMARY ===")
	print("PASS=%d FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		for f in _failures:
			print("  - " + f)
		print("R7_MUSIC_UI_SMOKE_FAILED")
		get_tree().quit(1)
	else:
		print("R7_MUSIC_UI_SMOKE_OK")
		get_tree().quit(0)
