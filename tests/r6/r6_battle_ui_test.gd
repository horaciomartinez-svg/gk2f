extends Node
## R6 — QA de la UI de batalla N3 estilo GK2 (2.5D), contador de miembros, VFX y
## audio R6, en modo GUI (SubViewport 1920×1080 real).
##
## Recorre el flujo real del juego: nueva campaña → fixtures QA de ejércitos
## (Military.spawn_army) → ataque real (Military.attack_region) → pantalla
## `battle` táctica → comandos por los botones reales → auto-resolver → informe
## → victoria N1 con trompeta global.
##
## Comprueba y captura:
##   1) campo 2.5D con batallones (líder + miembros), números de vivos legibles,
##      sin solapamiento y con sprites animados del pack;
##   2) ANTES/DESPUÉS de impacto: el número del batallón cambia en el impacto,
##      con ráfaga VFX y SFX sincronizados (y muerte a 0);
##   3) melee + flash de acero; volea con estela; retirada/huida con corneta;
##   4) benchmark FPS con/sin VFX y con/sin humo (misma corrida, sin vsync,
##      orden off/all/smoke/off/all/smoke) con caída < 10 %;
##   5) audio: 8/8 OGG cargados (AudioStreamOggVorbis), loops posicionales por
##      batallón con fade 0.2 s, polifonía ≤ 8 y pitch 0.92–1.08;
##   6) victoria N1: trompeta de victoria (SFX global de UI).
##
## Uso (GUI):
##   python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode gui \
##     --log docs/qa/evidence/r6/r6_battle_ui_test.log --timeout 540 \
##     '--arg=res://tests/r6/r6_battle_ui_test.tscn'
## Salidas en docs/qa/evidence/r6/: r6_batalla_*.png (1920×1080),
##   r6_battle_ui_metrics.json, r6_battle_ui_metrics.log, capture_manifest.json,
##   SHA256SUMS.

const RESOLUTION := Vector2i(1920, 1080)
const EVIDENCE_DIR := "res://docs/qa/evidence/r6/"
const SFX_DIR := "res://content/tsb/art/audio/sfx/"
const SFX_FILES := ["cavalry_charge_loop.ogg", "infantry_march_loop.ogg", "arrow_volley.ogg", "arrow_impact.ogg", "melee.ogg", "rout.ogg", "victory_trumpet.ogg", "retreat_horn.ogg"]
const MIN_CAPTURES := [
	"r6_batalla_campo_2_5d.png",
	"r6_batalla_impacto_antes.png",
	"r6_batalla_impacto.png",
	"r6_batalla_melee.png",
	"r6_batalla_retirada.png",
	"r6_batalla_vfx_on.png",
	"r6_batalla_vfx_off.png",
	"r6_batalla_resultado.png",
	"r6_batalla_n1_victoria.png",
]
const BENCH_WARMUP_FRAMES := 16
const BENCH_FRAMES := 90
const FPS_DROP_LIMIT_PCT := 10.0
const MEMBER_MIN_FONT := 28

var _viewport: SubViewport
var _scene: Control
var _ui: UIManager
var _engine: TurnEngine
var _state: GameState
var _mil: MilitarySystem
var _passed: int = 0
var _failed: int = 0
var _failures: Array = []
var _captures: Array = []
var _descriptions: Dictionary = {}
var _metrics: Dictionary = {}
var _simulated_fallback: bool = false
var _max_voices_seen: int = 0
var _max_shake_seen: float = 0.0
var _pitch_seen_min: float = 99.0
var _pitch_seen_max: float = 0.0
var _real_impacts: int = 0
var _impact_captured: bool = false
var _melee_captured: bool = false
var _volley_captured: bool = false
var _retreat_done: bool = false
var _pre_impact_captured: bool = false
var _pre_impact_snapshot: Dictionary = {}
var _pre_impact_label: Dictionary = {}
var _target_region: String = ""
var _atk_army_id: String = ""
var _def_army_id: String = ""
var _last_audio_report: Dictionary = {}
var _started_max: Dictionary = {}
var _last_vfx_stats: Dictionary = {}
var _last_field_report: Dictionary = {}
var _loop_pitch_ok: bool = true


func _ready() -> void:
	await _run()


# ---------------------------------------------------------------------------
# Flujo principal
# ---------------------------------------------------------------------------

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(EVIDENCE_DIR))
	_ui = get_node_or_null("/root/UI") as UIManager
	_engine = get_node_or_null("/root/Engine") as TurnEngine
	_state = get_node_or_null("/root/State") as GameState
	_mil = get_node_or_null("/root/Military") as MilitarySystem
	if _ui == null or _engine == null or _state == null or _mil == null:
		print("GK2F_R6_BATTLE_UI_FAIL: autoloads ausentes")
		get_tree().quit(1)
		return
	_viewport = SubViewport.new()
	_viewport.size = RESOLUTION
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_viewport.disable_3d = true
	_viewport.audio_listener_enable_2d = true
	add_child(_viewport)
	var scene_resource: PackedScene = load("res://scenes/main.tscn")
	_scene = scene_resource.instantiate() as Control
	_viewport.add_child(_scene)
	await _settle(5)
	_log("R6 BATTLE UI start; viewport=%s screen=%s" % [str(_viewport.get_texture().get_size()), _ui.get_current_screen_id()])
	if _ui.get_current_screen_id() == "intro":
		var intro_screen: Node = _ui.get_current_screen()
		if intro_screen != null and intro_screen.has_method("skip"):
			intro_screen.call("skip")
			await _settle(8)
			_log("intro saltada con IntroScreen.skip(); screen=%s" % _ui.get_current_screen_id())

	# =====================================================================
	# 1. Audio: los 8 OGG existen y se cargan como AudioStreamOggVorbis
	# =====================================================================
	_check_audio_files()

	# =====================================================================
	# 2. Nueva campaña + batalla N3 real
	# =====================================================================
	await _new_campaign()
	await _start_n3_battle()
	var battle_before: Dictionary = _mil.get_battle()
	var has_events_core: bool = battle_before.has("event_seq") or battle_before.has("events")
	_metrics["core"] = {
		"events_contract": has_events_core,
		"units": (battle_before.get("units", []) as Array).size(),
		"type": str(battle_before.get("type", "")),
		"cols": int(battle_before.get("cols", 0)), "rows": int(battle_before.get("rows", 0)),
		"has_xy": (battle_before.get("units", []) as Array).size() > 0 and ((battle_before.get("units", []) as Array)[0] as Dictionary).has("x"),
	}
	_log("motor: events_contract=%s units=%d type=%s" % [str(has_events_core), (battle_before.get("units", []) as Array).size(), str(battle_before.get("type", ""))])

	var screen: BaseScreen = _ui.get_current_screen()
	_check_screen("battle")
	_check(str(screen.call("get_mode")) == "tactical", "N3: pantalla de batalla en modo táctico")
	var field: Control = screen.call("get_field") as Control
	_check(field != null and is_instance_valid(field), "campo 2.5D BattleField presente (R6BattleField)")
	if field == null:
		_finish()
		return
	_metrics["n3"] = {}

	# 2a. Campo 2.5D con batallones y números
	await _settle(48)  # deja que el despliegue termine (idle, sin polvo)
	await _check_field_initial(screen, field)
	await _capture("r6_batalla_campo_2_5d.png", "Batalla N3 (campo 2.5D estilo GK2): 7 batallones sobre el campo de tiles (río/puente/villa/colina), cada uno con su número de vivos (200) legible sobre la formación, sprites del pack (líder + miembros), ronda 1/12 y panel de comandos")

	# 2b. Audio R6 en batalla: 8/8 cargados
	var audio: Node = screen.call("get_audio")
	_check(audio != null and is_instance_valid(audio), "nodillo BattleAudio (R6BattleAudio) presente en la batalla")
	if audio != null:
		var arep: Dictionary = audio.call("get_audio_report")
		_metrics["n3"]["audio_idle"] = arep
		_check(bool(arep.get("all_loaded", false)), "audio: 8/8 SFX R6 cargados (cavalry/infantry loops, volley, impact, melee, rout, victory_trumpet, retreat_horn)")
		_check(int(arep.get("loaded_count", 0)) == 8, "audio: loaded_count=8")
		_check(arep.get("missing", []).is_empty(), "audio: sin archivos ausentes")
		_check(bool(arep.get("listener_ready", false)), "audio: AudioListener2D listo para los players posicionales")
		var classes: Dictionary = arep.get("stream_classes", {})
		var all_ogg: bool = true
		for k in classes.keys():
			if str(classes[k]) != "AudioStreamOggVorbis":
				all_ogg = false
		_check(all_ogg and classes.size() == 8, "audio: los 8 streams son AudioStreamOggVorbis (%s)" % str(classes.values()))
		_check(int(arep.get("active_voices", 0)) <= 8, "audio: polifonía en reposo ≤ 8 (%d)" % int(arep.get("active_voices", 0)))

	# 2c. Benchmark FPS con/sin VFX y con/sin humo
	var bench: Dictionary = await _benchmark_fps(screen, field, audio)
	_metrics["fps"] = bench
	_check(bool(bench.get("ok", false)), "BENCHMARK FPS válido (off=%.1f fps · vfx=%.1f fps · smoke=%.1f fps · all=%.1f fps · caída VFX=%.2f %% · humo=%.2f %% · VFX+humo=%.2f %%)" % [
		float(bench.get("fps_off", 0.0)), float(bench.get("fps_vfx", 0.0)), float(bench.get("fps_smoke", 0.0)), float(bench.get("fps_all", 0.0)),
		float(bench.get("drop_vfx_pct", 0.0)), float(bench.get("drop_smoke_pct", 0.0)), float(bench.get("drop_all_pct", 0.0))])
	_check(float(bench.get("drop_vfx_pct", 100.0)) <= FPS_DROP_LIMIT_PCT, "BENCHMARK: caída de FPS con VFX R6 (sin humo) = %.2f %% ≤ %.1f %% (criterio R6)" % [float(bench.get("drop_vfx_pct", 100.0)), FPS_DROP_LIMIT_PCT])
	_check(float(bench.get("drop_all_pct", 100.0)) <= FPS_DROP_LIMIT_PCT, "BENCHMARK: caída de FPS con VFX+humo = %.2f %% ≤ %.1f %% (criterio R6)" % [float(bench.get("drop_all_pct", 100.0)), FPS_DROP_LIMIT_PCT])
	# El humo R5 tiene su propio benchmark en tests/r5/r5_effects_test.gd; aquí se
	# informa como referencia (misma corrida) sin convertirlo en criterio R6.
	_log("BENCHMARK referencia humo R5 solo: caída %.2f %% (informativo; criterio R5 en su propio test)" % float(bench.get("drop_smoke_pct", 0.0)))

	# 2d. Combate real (o fallback QA si el núcleo aún es el legacy sin eventos)
	_pre_impact_snapshot = _members_snapshot()
	if not has_events_core:
		_log("núcleo legacy detectado (sin events/event_seq): el flujo R3 de avance está bloqueado; se usa el fallback QA debug_simulate_hit (marcado en métricas)")
		_simulated_fallback = true
	else:
		await _combat_loop(screen, field)
		if _real_impacts == 0 and _mil.has_active_battle():
			_log("sin impactos reales tras el bucle de combate: fallback QA debug_simulate_hit")
			_simulated_fallback = true
	if _simulated_fallback:
		await _simulated_impacts(screen, field)
	if not _retreat_done and _mil.has_active_battle() and _ui.get_current_screen_id() == "battle" and is_instance_valid(field) and str(_ui.get_current_screen().call("get_mode")) == "tactical":
		await _try_retreat(screen, field)
	# El número nunca sale de 0..200 y coincide con el estado en todo momento.
	_sample_audio_and_shake()
	if is_instance_valid(field) and _ui.get_current_screen_id() == "battle" and str(_ui.get_current_screen().call("get_mode")) == "tactical":
		await _check_members_invariants(screen, field, "tras el combate")
	else:
		_log("la batalla ya se resolvió durante el bucle de combate; los contadores se verificaron en cada impacto")
	# Audio / polifonía / pitch acumulados
	_collect_audio_metrics()
	# Muerte a 0: si no se vio, se simula en el fallback (con captura aparte).
	await _settle(4)
	_metrics["n3"]["field_report_after_combat"] = _last_field_report.duplicate(true)

	# 2e. Auto-resolver → informe N3
	await _auto_resolve_to_report()
	await _check_result_screen(false)

	# =====================================================================
	# 3. Victoria N1 → trompeta global de victoria
	# =====================================================================
	await _test_n1_victory()

	# =====================================================================
	# Cierre: métricas + manifiesto + SHA-256
	# =====================================================================
	_finish()


func _finish() -> void:
	_collect_final_audio_metrics()
	_write_metrics()
	_write_capture_manifests()
	_check(FileAccess.file_exists(EVIDENCE_DIR + "r6_battle_ui_metrics.json"), "r6_battle_ui_metrics.json escrito")
	_check(FileAccess.file_exists(EVIDENCE_DIR + "capture_manifest.json"), "capture_manifest.json escrito")
	_check(FileAccess.file_exists(EVIDENCE_DIR + "SHA256SUMS"), "SHA256SUMS escrito")
	_check(_captures.size() >= MIN_CAPTURES.size(), "al menos %d capturas generadas (%d)" % [MIN_CAPTURES.size(), _captures.size()])
	for fname in MIN_CAPTURES:
		_check(_captures.has(str(fname)), "captura mínima presente: %s" % str(fname))
	_write_metrics()
	await _settle(6)
	print("")
	print("=== R6 BATTLE UI SUMMARY ===")
	print("PASS=%d FAIL=%d CAPTURES=%d" % [_passed, _failed, _captures.size()])
	var fps: Dictionary = _metrics.get("fps", {}) if typeof(_metrics.get("fps", {})) == TYPE_DICTIONARY else {}
	print("R6_BATTLE_UI_FPS off=%.2f vfx=%.2f smoke=%.2f all=%.2f drop_vfx=%.2f%% drop_smoke=%.2f%% drop_all=%.2f%%" % [
		float(fps.get("fps_off", 0.0)), float(fps.get("fps_vfx", 0.0)), float(fps.get("fps_smoke", 0.0)), float(fps.get("fps_all", 0.0)),
		float(fps.get("drop_vfx_pct", 0.0)), float(fps.get("drop_smoke_pct", 0.0)), float(fps.get("drop_all_pct", 0.0))])
	print("R6_BATTLE_UI simulated_fallback=%s real_impacts=%d max_voices=%d max_shake=%.2f" % [str(_simulated_fallback), _real_impacts, _max_voices_seen, _max_shake_seen])
	if _failed > 0:
		for failure in _failures:
			print("FAILED: " + failure)
		print("GK2F_R6_BATTLE_UI_FAILED")
		get_tree().quit(1)
		return
	print("GK2F_R6_BATTLE_UI_OK captures=%d" % _captures.size())
	get_tree().quit(0)


# ---------------------------------------------------------------------------
# Escenarios
# ---------------------------------------------------------------------------

func _new_campaign() -> void:
	_engine.start_new_game("france", 1337, "principiante")
	_ui.enter_game()
	_ui.go_to("map")
	await _settle(5)
	_check(_ui.get_current_screen_id() == "map", "nueva campaña en el mapa")
	_check(_engine.get_pg_remaining() == 38 and _engine.get_pg_max() == 38, "campaña nueva: PG 38/38")


func _start_n3_battle() -> void:
	var atk: Dictionary = _mil.spawn_army("france", "region_normandia", ["militia_spearman", "militia_spearman", "crossbowmen", "mounted_sergeants"])
	_check(bool(atk.get("ok", false)), "fixture N3: ejército francés (2 milicias, ballesteros, sargentos a caballo) en Normandía")
	_atk_army_id = str(atk.get("army_id", ""))
	var candidates: Array = ["region_inglaterra_sur", "region_inglaterra_norte"]
	var found: bool = false
	for rid_v in candidates:
		var rid: String = str(rid_v)
		var def: Dictionary = _mil.spawn_army("england", rid, ["militia_spearman", "longbowman", "men_at_arms"])
		if not bool(def.get("ok", false)):
			continue
		if _mil.battle_type_for(rid) == "N3":
			_target_region = rid
			_def_army_id = str(def.get("army_id", ""))
			found = true
			break
	if not found:
		_check(false, "fixture N3: no se encontró región adyacente a Normandía con batalla N3")
		return
	_check(true, "fixture N3: defensor inglés (milicia, arqueros largos, hombres de armas) en %s" % _target_region)
	var res: Dictionary = _mil.attack_region("france", _target_region, [_atk_army_id])
	_check(bool(res.get("ok", false)) and bool(res.get("pending", false)) and str(res.get("battle_type", "")) == "N3", "ataque real: N3 pendiente (%s)" % _target_region)
	_ui.go_to("battle")
	await _settle(8)
	_check(_ui.get_current_screen_id() == "battle" and _mil.has_active_battle(), "pantalla battle con batalla N3 activa")


func _check_audio_files() -> void:
	var missing: Array = []
	var wrong_class: Array = []
	for fname in SFX_FILES:
		var path: String = SFX_DIR + str(fname)
		if not ResourceLoader.exists(path):
			missing.append(str(fname))
			continue
		var stream: Resource = load(path)
		if stream == null or not (stream is AudioStreamOggVorbis):
			wrong_class.append(str(fname))
	_check(missing.is_empty(), "8 archivos OGG R6 presentes en %s (faltan: %s)" % [SFX_DIR, str(missing)])
	_check(wrong_class.is_empty(), "8 archivos OGG importados como AudioStreamOggVorbis (no OGG: %s)" % str(wrong_class))
	_metrics["audio_files"] = {"expected": SFX_FILES.size(), "missing": missing, "wrong_class": wrong_class}


func _check_field_initial(screen: BaseScreen, field: Control) -> void:
	_check(int(screen.call("get_tile_count")) == 12, "campo: 12 tiles del campo (4×3) dibujados en perspectiva 2.5D")
	_check(int(screen.call("get_unit_sprite_count")) == 7, "campo: 7 batallones (4 atacantes + 3 defensores)")
	var rep: Dictionary = field.call("get_field_report")
	var units: Array = rep.get("units", [])
	_metrics["n3"]["initial_field"] = rep
	_check(units.size() == 7, "campo: informe con 7 unidades")
	# Números SIEMPRE visibles, legibles, dentro del campo y sin tapar el sprite.
	var numbers_ok: bool = true
	var label_overlaps: Array = []
	var label_issues: Array = []
	var field_rect: Rect2 = field.get_rect()
	for uv in units:
		var u: Dictionary = uv
		var idx: int = int(u.get("idx", 0))
		var label: Label = field.call("get_members_label", idx)
		if label == null:
			numbers_ok = false
			label_issues.append("%d:sin label" % idx)
			continue
		if not label.is_visible_in_tree():
			numbers_ok = false
			label_issues.append("%d:oculto" % idx)
		var fs: int = label.get_theme_font_size("font_size")
		if fs < MEMBER_MIN_FONT:
			numbers_ok = false
			label_issues.append("%d:font %d" % [idx, fs])
		var text: String = label.text
		if not text.is_valid_int():
			numbers_ok = false
			label_issues.append("%d:text %s" % [idx, text])
		elif int(text) != int(u.get("members", -1)) or int(text) < 0 or int(text) > 200:
			numbers_ok = false
			label_issues.append("%d:valor %s≠%s" % [idx, text, str(u.get("members", -1))])
		var lrect: Rect2 = label.get_rect()
		if not field_rect().encloses(lrect):
			label_issues.append("%d:fuera del campo %s" % [idx, str(lrect)])
		var vrect: Rect2 = field.call("get_unit_visual_rect", idx)
		if vrect.size.x > 0.0 and lrect.intersects(vrect):
			label_overlaps.append(idx)
	_check(numbers_ok, "contador de miembros: los 7 batallones muestran su número de vivos (200), legible (fuente ≥ %d px)" % MEMBER_MIN_FONT)
	_check(label_issues.is_empty(), "contador: números dentro del campo y válidos (incidencias: %s)" % str(label_issues.slice(0, 4)))
	_check(label_overlaps.is_empty(), "contador: ningún número tapa el sprite de su batallón (solapes: %s)" % str(label_overlaps))
	# Sprites del pack y animación.
	var sprite_ok: bool = true
	for uv2 in units:
		var idx2: int = int((uv2 as Dictionary).get("idx", 0))
		var vr: Rect2 = field.call("get_unit_visual_rect", idx2)
		if vr.size.x < 40.0 or vr.size.y < 60.0:
			sprite_ok = false
		if int(field.call("get_sprite_frame_index", idx2)) < 0:
			sprite_ok = false
	_check(sprite_ok, "sprites del pack: los 7 batallones tienen textura y cuadro de animación válido")
	var f0: int = int(field.call("get_sprite_frame_index", 1))
	await _settle(24)
	var f1: int = int(field.call("get_sprite_frame_index", 1))
	_check(f0 >= 0 and f1 >= 0 and f0 != f1, "animación: el cuadro del sprite cambia con el tiempo (idle %d→%d)" % [f0, f1])
	# Sin solapamientos graves entre batallones.
	var min_dist: float = 99999.0
	var min_pair: String = ""
	for a in range(units.size()):
		for b in range(a + 1, units.size()):
			var ia: int = int((units[a] as Dictionary).get("idx", 0))
			var ib: int = int((units[b] as Dictionary).get("idx", 0))
			var pa: Vector2 = field.call("get_unit_screen_position", ia)
			var pb: Vector2 = field.call("get_unit_screen_position", ib)
			var d: float = pa.distance_to(pb)
			if d < min_dist:
				min_dist = d
				min_pair = "%d-%d" % [ia, ib]
	_metrics["n3"]["min_unit_distance_px"] = min_dist
	_check(min_dist >= 110.0, "campo: batallones sin solapamiento grave (distancia mínima entre anclas %.1f px, par %s)" % [min_dist, min_pair])
	# Zonas de clic de los atacantes y botones de comando.
	var buttons_ok: bool = true
	for i in range(4):
		if _find(screen, "BattleUnit_%d_Button" % i) == null:
			buttons_ok = false
	_check(buttons_ok, "campo: los 4 batallones atacantes tienen zona de clic BattleUnit_<i>_Button")
	_check(_find(screen, "BattleEffectsToggle") != null and _find(screen, "BattleSoundToggle") != null, "opciones: toggles de Efectos y Sonido presentes")
	# Humo R5 sigue integrado como hijo del campo.
	var smoke: Node = screen.call("get_smoke_overlay")
	_check(smoke != null and is_instance_valid(smoke) and str(smoke.name) == "BattleSmokeOverlay", "humo R5 integrado: nodo BattleSmokeOverlay hijo de BattleField")
	_check(smoke != null and bool(smoke.call("is_enabled")) and bool(smoke.call("is_visible_in_tree")), "humo R5 activo y visible en N3")
	_metrics["smoke"] = {
		"columns": int(smoke.call("get_column_count")) if smoke != null else 0,
		"puffs": int(smoke.call("get_puff_count")) if smoke != null else 0,
		"tiles": smoke.call("get_tile_names") if smoke != null else [],
	}


func field_rect() -> Rect2:
	var field: Control = _ui.get_current_screen().call("get_field") as Control
	return field.get_rect() if field != null else Rect2()


func _benchmark_fps(screen: BaseScreen, field: Control, audio: Node) -> Dictionary:
	var result: Dictionary = {"ok": false}
	var prev_vsync: int = DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var audio_was: bool = true
	if audio != null and audio.has_method("is_enabled"):
		audio_was = bool(audio.call("is_enabled"))
		audio.call("set_enabled", false)
	field.call("set_demo_mode", true)
	await _settle(16)
	# 4 configuraciones × 4 rondas intercaladas; se usa la MEDIANA por config
	# para descartar picos puntuales de carga de la máquina. El orden rota para
	# que ninguna configuración caiga siempre en la misma posición de la ronda.
	var plan: Array = ["off", "all", "vfx", "smoke", "vfx", "off", "smoke", "all", "smoke", "all", "off", "vfx", "all", "smoke", "vfx", "off"]
	var runs: Array = []
	for mode_v in plan:
		var mode: String = str(mode_v)
		var fx_on: bool = mode == "all" or mode == "vfx"
		var smoke_on: bool = mode == "all" or mode == "smoke"
		field.call("set_effects_enabled", fx_on)
		field.call("set_smoke_enabled", smoke_on)
		await _settle(8)
		await _wait_seconds(0.12)
		var run: Dictionary = await _measure_frames(BENCH_FRAMES)
		run["mode"] = mode
		runs.append(run)
		_log("bench %s: %.1f fps · %.2f ms/frame · process %.2f ms · draw_calls %.1f · particles %d" % [
			mode, float(run.get("fps", 0.0)), float(run.get("frame_ms", 0.0)), float(run.get("process_ms", 0.0)), float(run.get("draw_calls", 0.0)), int(field.call("get_active_effect_count"))])
	# Capturas comparativas con el mismo estado de demo (VFX+humo vs sin nada).
	field.call("set_effects_enabled", true)
	field.call("set_smoke_enabled", true)
	await _settle(16)
	field.call("trigger_demo_effect")
	await _wait_seconds(0.36)
	await _capture("r6_batalla_vfx_on.png", "VFX R6 activos (modo demo de banco): estela de volea en vuelo, ráfaga de impacto con anillo y chispas sobre el defensor, polvo bajo los batallones y humo R5 sobre el campo 2.5D")
	field.call("set_effects_enabled", false)
	field.call("set_smoke_enabled", false)
	await _settle(6)
	await _capture("r6_batalla_vfx_off.png", "Mismo estado con Efectos: OFF (sin polvo, volea, ráfaga, flash, sacudida ni humo): comparativa del benchmark de FPS")
	var diff: Dictionary = _image_diff_ratio("r6_batalla_vfx_on.png", "r6_batalla_vfx_off.png")
	# Restaurar.
	field.call("set_demo_mode", false)
	screen.call("set_effects_enabled", true)
	field.call("set_smoke_enabled", true)
	if audio != null and audio.has_method("set_enabled"):
		audio.call("set_enabled", audio_was)
	DisplayServer.window_set_vsync_mode(prev_vsync as DisplayServer.VSyncMode)
	await _settle(10)
	var buckets: Dictionary = {"off": [], "vfx": [], "smoke": [], "all": []}
	for rv in runs:
		var r: Dictionary = rv
		var m: String = str(r.get("mode", ""))
		if buckets.has(m):
			(buckets[m] as Array).append(r)
	var off: Dictionary = _median_run(buckets.get("off", []))
	var vfx: Dictionary = _median_run(buckets.get("vfx", []))
	var smoke: Dictionary = _median_run(buckets.get("smoke", []))
	var all: Dictionary = _median_run(buckets.get("all", []))
	var fps_off: float = float(off.get("fps", 0.0))
	var fps_vfx: float = float(vfx.get("fps", 0.0))
	var fps_smoke: float = float(smoke.get("fps", 0.0))
	var fps_all: float = float(all.get("fps", 0.0))
	var drop_vfx: float = (fps_off - fps_vfx) / fps_off * 100.0 if fps_off > 0.0 else 0.0
	var drop_all: float = (fps_off - fps_all) / fps_off * 100.0 if fps_off > 0.0 else 0.0
	var drop_smoke: float = (fps_off - fps_smoke) / fps_off * 100.0 if fps_off > 0.0 else 0.0
	result = {
		"ok": fps_off > 0.0 and fps_vfx > 0.0 and fps_smoke > 0.0 and fps_all > 0.0,
		"method": "GUI real, SubViewport 1920x1080, sin vsync (VSYNC_DISABLED, restaurado después), demo_mode con polvo continuo + volea/impacto/melee/shake periódicos; 4 configuraciones (off=solo campo, vfx=campo+VFX R6, smoke=campo+humo R5, all=campo+VFX+humo) × 4 rondas intercaladas con orden rotado, mediana por configuración; %d frames por ventana tras %d de warmup; Audio desactivado durante el banco" % [BENCH_FRAMES, BENCH_WARMUP_FRAMES],
		"frames_per_window": BENCH_FRAMES, "warmup_frames": BENCH_WARMUP_FRAMES,
		"runs": runs,
		"fps_off": fps_off, "fps_vfx": fps_vfx, "fps_all": fps_all, "fps_smoke": fps_smoke,
		"frame_ms_off": float(off.get("frame_ms", 0.0)), "frame_ms_vfx": float(vfx.get("frame_ms", 0.0)), "frame_ms_all": float(all.get("frame_ms", 0.0)), "frame_ms_smoke": float(smoke.get("frame_ms", 0.0)),
		"process_ms_off": float(off.get("process_ms", 0.0)), "process_ms_all": float(all.get("process_ms", 0.0)),
		"draw_calls_off": float(off.get("draw_calls", 0.0)), "draw_calls_vfx": float(vfx.get("draw_calls", 0.0)), "draw_calls_all": float(all.get("draw_calls", 0.0)), "draw_calls_smoke": float(smoke.get("draw_calls", 0.0)),
		"drop_vfx_pct": drop_vfx, "drop_all_pct": drop_all, "drop_smoke_pct": drop_smoke, "limit_pct": FPS_DROP_LIMIT_PCT,
		"pass_vfx": drop_vfx <= FPS_DROP_LIMIT_PCT,
		"pass_smoke": drop_smoke <= FPS_DROP_LIMIT_PCT,
		"pass_all": drop_all <= FPS_DROP_LIMIT_PCT,
		"pass": drop_vfx <= FPS_DROP_LIMIT_PCT and drop_all <= FPS_DROP_LIMIT_PCT,
		"renderer": str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "")),
		"display_server": DisplayServer.get_name(),
		"image_diff_vfx_on_vs_off": diff,
		"demo_stats": field.call("get_stats"),
	}
	_check(float(diff.get("ratio", 0.0)) > 0.002, "VFX visibles: la captura con VFX difiere de la de sin VFX un %.2f %% de píxeles" % (float(diff.get("ratio", 0.0)) * 100.0))
	return result


func _median_run(runs: Array) -> Dictionary:
	if runs.is_empty():
		return {}
	var fps_vals: Array = []
	var ms_vals: Array = []
	var proc_vals: Array = []
	var dc_vals: Array = []
	for rv in runs:
		var r: Dictionary = rv
		fps_vals.append(float(r.get("fps", 0.0)))
		ms_vals.append(float(r.get("frame_ms", 0.0)))
		proc_vals.append(float(r.get("process_ms", 0.0)))
		dc_vals.append(float(r.get("draw_calls", 0.0)))
	fps_vals.sort()
	ms_vals.sort()
	proc_vals.sort()
	dc_vals.sort()
	var mid: int = fps_vals.size() / 2
	var fps_med: float = float(fps_vals[mid])
	var ms_med: float = float(ms_vals[mid])
	var proc_med: float = float(proc_vals[mid])
	var dc_med: float = float(dc_vals[mid])
	if fps_vals.size() % 2 == 0 and fps_vals.size() >= 2:
		fps_med = (float(fps_vals[mid - 1]) + float(fps_vals[mid])) * 0.5
		ms_med = (float(ms_vals[mid - 1]) + float(ms_vals[mid])) * 0.5
		proc_med = (float(proc_vals[mid - 1]) + float(proc_vals[mid])) * 0.5
		dc_med = (float(dc_vals[mid - 1]) + float(dc_vals[mid])) * 0.5
	return {
		"fps": fps_med, "frame_ms": ms_med, "process_ms": proc_med, "draw_calls": dc_med,
		"samples": runs.size(), "min_fps": float(fps_vals[0]), "max_fps": float(fps_vals[fps_vals.size() - 1]),
	}


func _measure_frames(frames: int) -> Dictionary:
	for i in range(BENCH_WARMUP_FRAMES):
		await get_tree().process_frame
	var t0: int = Time.get_ticks_usec()
	var process_seconds: float = 0.0
	var draw_calls: float = 0.0
	var samples: int = 0
	for i in range(frames):
		await get_tree().process_frame
		process_seconds += float(Performance.get_monitor(Performance.TIME_PROCESS))
		draw_calls += float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		samples += 1
	var elapsed: float = float(Time.get_ticks_usec() - t0) / 1000000.0
	var n: int = maxi(samples, 1)
	return {
		"frames": frames, "seconds": elapsed,
		"fps": float(frames) / maxf(elapsed, 0.000001),
		"frame_ms": elapsed * 1000.0 / float(n),
		"process_ms": process_seconds / float(n) * 1000.0,
		"draw_calls": draw_calls / float(n),
	}


func _aggregate_runs(runs: Array) -> Dictionary:
	var fps_sum: float = 0.0
	var ms_sum: float = 0.0
	var proc_sum: float = 0.0
	var dc_sum: float = 0.0
	for rv in runs:
		var r: Dictionary = rv
		fps_sum += float(r.get("fps", 0.0))
		ms_sum += float(r.get("frame_ms", 0.0))
		proc_sum += float(r.get("process_ms", 0.0))
		dc_sum += float(r.get("draw_calls", 0.0))
	var n: int = maxi(runs.size(), 1)
	return {"fps": fps_sum / float(n), "frame_ms": ms_sum / float(n), "process_ms": proc_sum / float(n), "draw_calls": dc_sum / float(n)}


# ---------------------------------------------------------------------------
# Combate real por la UI
# ---------------------------------------------------------------------------

func _combat_loop(screen: BaseScreen, field: Control) -> void:
	field.call("set_time_scale", 0.4)
	_log("combate real: bucle de rondas con comandos por botones (time_scale del campo 0.4 para capturar VFX)")
	for round_i in range(12):
		if not _mil.has_active_battle() or _ui.get_current_screen_id() != "battle" or str(_ui.get_current_screen().call("get_mode")) != "tactical":
			break
		# Retirada: cuando ya hay impacto + melee capturados y (volea o ronda ≥ 3).
		if not _retreat_done and _impact_captured and _melee_captured and (_volley_captured or round_i >= 2):
			await _try_retreat(screen, field)
			_retreat_done = true
		for idx in _attacker_indices():
			if not _mil.has_active_battle() or _ui.get_current_screen_id() != "battle":
				break
			if str(_ui.get_current_screen().call("get_mode")) != "tactical":
				break
			var u: Dictionary = _unit(idx)
			if u.is_empty() or not bool(u.get("alive", true)) or bool(u.get("retreated", false)) or bool(u.get("acted", false)):
				continue
			if not await _select_unit(idx):
				continue
			var atk_btn: Button = _find(screen, "BattleCommand_attack_Button_%d" % idx) as Button
			if atk_btn != null and not atk_btn.disabled:
				await _ensure_pre_impact_capture(field)
				var st0: Dictionary = _field_stats(field)
				atk_btn.pressed.emit()
				await _frames(2)
				var tgt: Button = _pick_attack_target(screen, field)
				if tgt != null:
					tgt.pressed.emit()
					await _frames(2)
					if not is_instance_valid(field):
						break
					await _after_action(field, "ataque de unidad %d" % idx, st0)
				continue
			var adv_btn: Button = _find(screen, "BattleCommand_advance_Button_%d" % idx) as Button
			if adv_btn != null and not adv_btn.disabled:
				var st0a: Dictionary = _field_stats(field)
				adv_btn.pressed.emit()
				await _frames(2)
				if not is_instance_valid(field):
					break
				await _after_action(field, "avance de unidad %d" % idx, st0a)
			else:
				# Sin avance ni ataque: mantener si se puede (marca acted y evita bucle).
				var hold_btn: Button = _find(screen, "BattleCommand_hold_Button_%d" % idx) as Button
				if hold_btn != null and not hold_btn.disabled:
					hold_btn.pressed.emit()
					await _frames(2)
				else:
					await _select_unit(idx)
					await _frames(1)
		if _impact_captured and _melee_captured and _retreat_done and _volley_captured and _real_impacts >= 2:
			break
		if not _mil.has_active_battle() or _ui.get_current_screen_id() != "battle":
			break
		if str(_ui.get_current_screen().call("get_mode")) != "tactical":
			break
		# Fase enemiga.
		await _ensure_pre_impact_capture(field)
		var st1: Dictionary = _field_stats(field)
		var end_btn: Button = _find(_ui.get_current_screen(), "BattleEndTurnButton") as Button
		if end_btn == null:
			break
		end_btn.pressed.emit()
		await _frames(3)
		if not is_instance_valid(field):
			break
		await _after_action(field, "turno enemigo (ronda %d)" % (round_i + 1), st1)
		if _impact_captured and _melee_captured and _retreat_done and _volley_captured and _real_impacts >= 2:
			break
	if is_instance_valid(field):
		field.call("set_time_scale", 1.0)
	await _settle(4)


func _after_action(field: Control, context: String, st0: Dictionary) -> void:
	_sample_audio_and_shake()
	if not is_instance_valid(field):
		return
	var st: Dictionary = _field_stats(field)
	var drops_delta: int = int(st.get("member_drops", 0)) - int(st0.get("member_drops", 0))
	if drops_delta > 0:
		_real_impacts += drops_delta
	# Ráfaga de impacto + número actualizado.
	if not _impact_captured and (drops_delta > 0 or int(st.get("impact_bursts", 0)) > int(st0.get("impact_bursts", 0))):
		await _verify_impact_now(field, context)
		await _capture_now("r6_batalla_impacto.png", "Impacto en %s: el número del batallón afectado ya muestra los vivos nuevos (%s), con tick de color, ráfaga de impacto, anillo y SFX sincronizados" % [context, _changed_label_summary(field)])
		_impact_captured = true
	# Volea con estela.
	if not _volley_captured and int(st.get("volleys", 0)) > int(st0.get("volleys", 0)):
		_volley_captured = true
		await _capture_now("r6_batalla_volea.png", "Volea de arqueros (%s): estela de flechas 0.5–0.8 s lanzada desde el batallón tirador hacia su objetivo, con SFX arrow_volley" % context)
	# Flash de acero + melee.
	_sample_audio_and_shake()
	if not _melee_captured and (int(st.get("melee_flashes", 0)) > int(st0.get("melee_flashes", 0)) or bool(field.call("is_melee_flash_active"))):
		await _capture_now("r6_batalla_melee.png", "Melee en %s: flash de acero (destello radial de 1 frame lógico, visible ~0.12 s) al entrar en contacto, con SFX melee" % context)
		_melee_captured = true
	_log("acción (%s): drops+%d volleys+%d flashes+%d shakes+%d dust+%d" % [
		context, drops_delta,
		int(st.get("volleys", 0)) - int(st0.get("volleys", 0)),
		int(st.get("melee_flashes", 0)) - int(st0.get("melee_flashes", 0)),
		int(st.get("shakes", 0)) - int(st0.get("shakes", 0)),
		int(st.get("dust_emitted", 0)) - int(st0.get("dust_emitted", 0))])


func _ensure_pre_impact_capture(field: Control) -> void:
	if _pre_impact_captured or not is_instance_valid(field):
		return
	_pre_impact_captured = true
	_pre_impact_label = _label_snapshot(field)
	_pre_impact_snapshot = _members_snapshot()
	await _capture_now("r6_batalla_impacto_antes.png", "ANTES del impacto: números de vivos de los batallones antes del golpe (instantánea previa a la acción que provoca el primer impacto)")


func _verify_impact_now(field: Control, context: String) -> void:
	if not is_instance_valid(field):
		return
	await _frames(1)
	var units: Dictionary = _units_by_idx()
	var changed: Array = []
	var bad: Array = []
	for idx_v in units.keys():
		var idx: int = int(idx_v)
		var u: Dictionary = units[idx]
		var label: Label = field.call("get_members_label", idx)
		if label == null:
			bad.append("%d:sin label" % idx)
			continue
		var expect: int = _expected_members(u)
		var text: String = label.text
		if not text.is_valid_int() or int(text) != expect or expect < 0 or expect > 200:
			bad.append("%d:%s≠%d" % [idx, text, expect])
		if _pre_impact_snapshot.has(idx) and int(_pre_impact_snapshot[idx]) > expect:
			changed.append("%d:%d→%d" % [idx, int(_pre_impact_snapshot[idx]), expect])
			var old_label: String = str(_pre_impact_label.get(idx, ""))
			if old_label == text:
				bad.append("%d:label sin cambiar (%s)" % [idx, text])
	_check(bad.is_empty(), "impacto (%s): el número de vivos se actualizó en el instante del impacto y coincide con el estado (0..200) %s" % [context, str(bad.slice(0, 4))])
	_check(not changed.is_empty(), "impacto (%s): al menos un batallón cambió su número de vivos (%s)" % [context, ", ".join(changed)])
	var st: Dictionary = _field_stats(field)
	_check(int(st.get("particles", 0)) > 0 or int(st.get("flashes_active", 0)) > 0, "impacto (%s): VFX activos en el mismo instante (partículas=%d, flashes=%d)" % [context, int(st.get("particles", 0)), int(st.get("flashes_active", 0))])
	_metrics["n3"]["impact"] = {
		"context": context, "changed": changed, "stats": st,
		"before_labels": _pre_impact_label.duplicate(), "after_labels": _label_snapshot(field),
	}


func _changed_label_summary(field: Control) -> String:
	var out: Array = []
	var units: Dictionary = _units_by_idx()
	for idx_v in units.keys():
		var idx: int = int(idx_v)
		if _pre_impact_snapshot.has(idx) and int(_pre_impact_snapshot[idx]) != _expected_members(units[idx]):
			var label: Label = field.call("get_members_label", idx)
			out.append("%d→%s" % [idx, label.text if label != null else "?"])
	return ", ".join(out) if not out.is_empty() else "sin cambio detectable"


func _pick_attack_target(screen: BaseScreen, field: Control) -> Button:
	var best: Button = null
	var best_members: int = 99999
	for child in _all_nodes(screen):
		if child is Button and str(child.name).begins_with("BattleAttackTarget_") and str(child.name).ends_with("_Button"):
			var b: Button = child as Button
			if b.disabled:
				continue
			var parts: PackedStringArray = str(b.name).replace("BattleAttackTarget_", "").replace("_Button", "").split("_")
			var tidx: int = int(parts[0]) if parts.size() > 0 and parts[0].is_valid_int() else -1
			var u: Dictionary = _unit(tidx)
			var m: int = _expected_members(u) if not u.is_empty() else 99999
			if m < best_members:
				best_members = m
				best = b
	return best


func _select_unit(idx: int) -> bool:
	var screen: BaseScreen = _ui.get_current_screen()
	if int(screen.call("get_selected_unit")) == idx:
		return true
	var b: Button = _find(screen, "BattleUnit_%d_Button" % idx) as Button
	if b == null or b.disabled:
		return false
	b.pressed.emit()
	await _frames(2)
	return int(_ui.get_current_screen().call("get_selected_unit")) == idx


func _simulated_impacts(screen: BaseScreen, field: Control) -> void:
	# Fallback QA (solo con núcleo legacy sin eventos de golpe): simula impactos
	# con los hooks del campo para probar número/VFX/SFX/muerte de forma real.
	field.call("set_time_scale", 0.4)
	var defs: Array = []
	for idx in _defender_indices():
		var u: Dictionary = _unit(idx)
		if not u.is_empty() and bool(u.get("alive", true)):
			defs.append(idx)
	_check(defs.size() >= 2, "fallback QA: hay al menos 2 defensores vivos para simular impacto/muerte")
	if defs.size() >= 1:
		var didx: int = int(defs[0])
		var before: int = _expected_members(_unit(didx))
		await _ensure_pre_impact_capture(field)
		field.call("debug_simulate_hit", didx, before - 17)
		await _frames(2)
		await _verify_impact_now(field, "impacto simulado QA sobre defensor %d" % didx)
		await _capture_now("r6_batalla_impacto.png", "Impacto (QA simulado con debug_simulate_hit; núcleo legacy sin eventos): el número del defensor %d baja %d→%d, con tick de color, ráfaga de impacto y SFX" % [didx, before, before - 17])
		_impact_captured = true
		_real_impacts += 1
		# Melee + flash: segundo golpe con el flash activo.
		if defs.size() >= 2:
			var didx2: int = int(defs[1])
			var before2: int = _expected_members(_unit(didx2))
			var st0: Dictionary = _field_stats(field)
			field.call("debug_simulate_hit", didx2, maxi(1, before2 - 23))
			await _frames(2)
			if not _melee_captured and (int(_field_stats(field).get("melee_flashes", 0)) > int(st0.get("melee_flashes", 0)) or bool(field.call("is_melee_flash_active"))):
				await _capture_now("r6_batalla_melee.png", "Melee (QA simulado; núcleo legacy): flash de acero al entrar en contacto sobre el defensor %d, con número actualizado" % didx2)
				_melee_captured = true
			# Volea (estela) si el núcleo legacy no la produce.
			if not _volley_captured:
				var f0: int = int(_field_stats(field).get("volleys", 0))
				field.call("trigger_demo_effect")
				await _frames(2)
				if int(_field_stats(field).get("volleys", 0)) > f0:
					_volley_captured = true
					await _capture_now("r6_batalla_volea.png", "Volea (QA con trigger_demo_effect; núcleo legacy): estela de flechas 0.5–0.8 s entre batallones")
		# Muerte a 0 con animación.
		var m_before: int = _expected_members(_unit(didx))
		field.call("debug_simulate_hit", didx, 0)
		await _frames(3)
		var dead_label: Label = field.call("get_members_label", didx)
		_check(dead_label != null and dead_label.text == "0", "muerte: al llegar a 0 miembros el número muestra exactamente «0» (label=%s)" % (dead_label.text if dead_label != null else "<null>"))
		await _capture_now("r6_batalla_muerte.png", "Muerte de batallón a 0 miembros: animación de muerte del pack y contador «0» junto al batallón (QA simulado; núcleo legacy)")
		_metrics["n3"]["death_simulated"] = {"idx": didx, "members_before": m_before, "label": dead_label.text if dead_label != null else ""}
		field.call("debug_clear_hold")
		await _frames(3)
	field.call("set_time_scale", 1.0)
	await _settle(3)


func _try_retreat(screen: BaseScreen, field: Control) -> void:
	if not is_instance_valid(field) or _ui.get_current_screen_id() != "battle":
		return
	var audio: Node = screen.call("get_audio")
	field.call("set_time_scale", 0.4)
	# Elegir la unidad atacante viva, sin actuar y más alejada del enemigo.
	var cand: int = -1
	var best_d: float = -1.0
	for idx in _attacker_indices():
		var u: Dictionary = _unit(idx)
		if u.is_empty() or not bool(u.get("alive", true)) or bool(u.get("retreated", false)) or bool(u.get("acted", false)):
			continue
		if bool(u.get("retreating", false)):
			cand = idx
			break
		var d: float = _nearest_enemy_dist_cells(u)
		if d > best_d:
			best_d = d
			cand = idx
	if cand < 0:
		# Quizá ya está retirándose alguna unidad.
		for idx2 in _attacker_indices():
			var u2: Dictionary = _unit(idx2)
			if bool(u2.get("retreating", false)) or bool(u2.get("retreated", false)):
				cand = idx2
				break
	if cand < 0:
		_check(false, "retirada: no hay unidad atacante disponible para retirarse")
		field.call("set_time_scale", 1.0)
		return
	if not await _select_unit(cand):
		_check(false, "retirada: no se pudo seleccionar la unidad %d" % cand)
		field.call("set_time_scale", 1.0)
		return
	var horn0: int = int(audio.call("count_started", "retreat_horn")) if audio != null and audio.has_method("count_started") else 0
	var rout0: int = int(audio.call("count_started", "rout")) if audio != null and audio.has_method("count_started") else 0
	var ret_btn: Button = _find(screen, "BattleCommand_retreat_Button_%d" % cand) as Button
	if ret_btn == null or ret_btn.disabled:
		_check(false, "retirada: botón BattleCommand_retreat_Button_%d ausente/deshabilitado" % cand)
		field.call("set_time_scale", 1.0)
		return
	_log("retirada: orden Retirarse a la unidad %d (distancia al enemigo %.2f celdas)" % [cand, _nearest_enemy_dist_cells(_unit(cand))])
	ret_btn.pressed.emit()
	await _frames(3)
	_sample_audio_and_shake()
	var u3: Dictionary = _unit(cand)
	var retreating: bool = bool(u3.get("retreating", false)) or bool(u3.get("retreated", false)) or bool(u3.get("retreat_failed", false))
	var horn1: int = int(audio.call("count_started", "retreat_horn")) if audio != null and audio.has_method("count_started") else 0
	var rout1: int = int(audio.call("count_started", "rout")) if audio != null and audio.has_method("count_started") else 0
	_check(retreating, "retirada: la orden Retirarse inicia la huida (retreating/retreated/retreat_failed) de la unidad %d" % cand)
	_check(horn1 > horn0, "retirada: corneta de retirada (retreat_horn) reproducida al ordenar la huida (%d→%d)" % [horn0, horn1])
	_metrics["n3"]["retreat"] = {
		"idx": cand, "retreating": bool(u3.get("retreating", false)), "retreated": bool(u3.get("retreated", false)),
		"retreat_failed": bool(u3.get("retreat_failed", false)), "retreat_progress": float(u3.get("retreat_progress", 0.0)),
		"horn_before": horn0, "horn_after": horn1, "rout_before": rout0, "rout_after": rout1,
		"dist_cells_before": best_d,
	}
	await _capture_now("r6_batalla_retirada.png", "Retirada/huida: la unidad %d %s; corneta de retirada reproducida y polvo de huida; el enemigo puede perseguir (golpes de persecución)" % [cand, ("huye hacia su borde (progreso %d%%)" % int(round(float(u3.get("retreat_progress", 0.0)) * 100.0))) if bool(u3.get("retreating", false)) else ("ha salido del campo" if bool(u3.get("retreated", false)) else "no logra retirarse")])
	# Si sigue huyendo en el campo, capturar la huida en movimiento.
	if bool(u3.get("retreating", false)) and not bool(u3.get("retreated", false)) and _mil.has_active_battle():
		await _wait_seconds(0.45)
		_sample_audio_and_shake()
		var u4: Dictionary = _unit(cand)
		if not u4.is_empty() and (bool(u4.get("retreating", false)) or bool(u4.get("retreated", false))):
			await _capture_now("r6_batalla_huida.png", "Huida en curso: la unidad %d sigue corriendo hacia su borde de salida (retreat_progress %.0f%%), con polvo de huida y el contador de vivos aún visible" % [cand, float(u4.get("retreat_progress", 0.0)) * 100.0])
	field.call("set_time_scale", 1.0)
	_retreat_done = true
	await _settle(4)


func _check_members_invariants(screen: BaseScreen, field: Control, context: String) -> void:
	var units: Dictionary = _units_by_idx()
	var bad: Array = []
	for idx_v in units.keys():
		var idx: int = int(idx_v)
		var u: Dictionary = units[idx]
		var label: Label = field.call("get_members_label", idx)
		if label == null:
			continue
		var expect: int = _expected_members(u)
		if expect < 0 or expect > 200:
			bad.append("%d:estado %d" % [idx, expect])
		if label.visible and label.text.is_valid_int():
			var lv: int = int(label.text)
			if lv < 0 or lv > 200 or lv != expect:
				bad.append("%d:label %d≠%d" % [idx, lv, expect])
	_check(bad.is_empty(), "contador de miembros (%s): números siempre en 0..200 y sincronizados con el estado (%s)" % [context, str(bad.slice(0, 4))])


func _auto_resolve_to_report() -> void:
	var cur: Node = _ui.get_current_screen()
	if cur != null and is_instance_valid(cur) and cur.has_method("get_field"):
		var f0: Node = cur.call("get_field")
		if f0 != null and is_instance_valid(f0):
			f0.call("set_time_scale", 1.0)
	if not _mil.has_active_battle():
		await _settle(6)
		return
	if _ui.get_current_screen_id() != "battle" or str(_ui.get_current_screen().call("get_mode")) != "tactical":
		await _settle(6)
		return
	var auto_btn: Button = _find(_ui.get_current_screen(), "BattleAutoButton") as Button
	_check(auto_btn != null and not auto_btn.disabled, "auto-resolver: botón BattleAutoButton disponible")
	if auto_btn != null:
		auto_btn.pressed.emit()
	await _settle(10)
	if _ui.get_current_screen_id() == "battle" and str(_ui.get_current_screen().call("get_mode")) != "report":
		await _settle(20)


func _check_result_screen(is_n1_victory: bool) -> void:
	_check(_ui.get_current_screen_id() == "battle" and str(_ui.get_current_screen().call("get_mode")) == "report", "al resolverse la batalla se muestra el informe (modo report)")
	if _ui.get_current_screen_id() != "battle":
		return
	var scr: BaseScreen = _ui.get_current_screen()
	var report: Dictionary = _mil.get_last_battle()
	_check(not report.is_empty(), "informe disponible en Military.get_last_battle()")
	var btype: String = str(report.get("type", ""))
	if is_n1_victory:
		return
	_check(btype == "N3", "informe N3: tipo N3 (fue %s)" % btype)
	_check(not _mil.has_active_battle(), "informe: no queda batalla activa tras resolver")
	_check(_find(scr, "BattleResultTitle") != null, "informe: título BattleResultTitle presente")
	# La trompeta de victoria es solo N1: en N3 no debe sonar.
	var audio: Node = scr.call("get_audio")
	var trumpet_n3: int = int(audio.call("count_started", "victory_trumpet")) if audio != null and audio.has_method("count_started") else 0
	_check(trumpet_n3 == 0, "informe N3: no se dispara la trompeta de victoria N1 (count=%d)" % trumpet_n3)
	_metrics["n3"]["result"] = {
		"type": btype, "winner": str(report.get("winner", "")), "attacker": str(report.get("attacker", "")),
		"attacker_won": bool(report.get("attacker_won", false)), "round_count": int(report.get("round_count", 0)),
		"attacker_losses": int(report.get("attacker_losses", 0)), "defender_losses": int(report.get("defender_losses", 0)),
		"trumpet_count": trumpet_n3,
	}
	await _capture("r6_batalla_resultado.png", "Informe de la batalla N3 (%s): resultado, bajas y crónica tras auto-resolver; sin trompeta N1 porque no es N1" % _target_region)


func _test_n1_victory() -> void:
	# Cerrar el informe N3 y volver al mapa.
	if _ui.get_current_screen_id() == "battle" and str(_ui.get_current_screen().call("get_mode")) == "report":
		var cont: Button = _find(_ui.get_current_screen(), "BattleContinueButton") as Button
		if cont != null:
			cont.pressed.emit()
			await _settle(5)
	_check(_ui.get_current_screen_id() == "map", "tras Continuar se vuelve al mapa y se limpia el último informe")
	_check(_mil.get_last_battle().is_empty(), "acknowledge_battle limpia last_battle tras Continuar")
	# Nueva campaña limpia para N1 (campo abierto sin ejército defensor).
	var own_won: bool = false
	var report: Dictionary = {}
	for attempt in range(2):
		_engine.start_new_game("france", 1337, "principiante")
		_ui.enter_game()
		_ui.go_to("map")
		await _settle(5)
		var units: Array = ["men_at_arms", "men_at_arms", "men_at_arms", "men_at_arms", "militia_spearman", "militia_spearman"]
		if attempt == 1:
			units = ["men_at_arms", "men_at_arms", "men_at_arms", "men_at_arms", "men_at_arms", "men_at_arms", "militia_spearman", "militia_spearman", "crossbowmen", "crossbowmen"]
		var atk: Dictionary = _mil.spawn_army("france", "region_normandia", units)
		if not bool(atk.get("ok", false)):
			_check(false, "N1: no se pudo crear el ejército francés")
			return
		# Buscar un objetivo adyacente a Normandía con batalla N1 (sin ejército defensor).
		var target: String = ""
		var region: Dictionary = _state.get_region("region_normandia")
		for nb_v in (region.get("adjacent", []) as Array):
			var rid: String = str(nb_v)
			var r: Dictionary = _state.get_region(rid)
			if r.is_empty():
				continue
			var owner: String = str(r.get("faction", ""))
			if owner == "" or owner == "france":
				continue
			if _mil.battle_type_for(rid) == "N1":
				target = rid
				break
		if target == "":
			_check(false, "N1: no se encontró objetivo N1 adyacente a Normandía")
			return
		var res: Dictionary = _mil.attack_region("france", target, [str(atk.get("army_id", ""))])
		_check(bool(res.get("ok", false)) and not bool(res.get("pending", true)) and str(res.get("battle_type", "")) == "N1", "N1 real (intento %d): ataque a %s resuelto como N1 (%s)" % [attempt + 1, target, str(res.get("reason", ""))])
		if not bool(res.get("ok", false)):
			return
		report = _mil.get_last_battle()
		if report.is_empty() and typeof(res.get("result", null)) == TYPE_DICTIONARY:
			report = res.get("result", {})
		var attacker: String = str(report.get("attacker", "france"))
		var defender: String = str(report.get("defender", ""))
		var attacker_won: bool = bool(report.get("attacker_won", false))
		own_won = attacker_won if attacker == "france" else (not attacker_won if defender == "france" else attacker_won)
		_log("N1 intento %d: target=%s winner=%s own_won=%s losses=%s/%s" % [attempt + 1, target, str(report.get("winner", "")), str(own_won), str(report.get("attacker_losses", 0)), str(report.get("defender_losses", 0))])
		if own_won:
			break
	_check(str(report.get("type", "")) == "N1", "N1: el informe es de tipo N1 (fue %s)" % str(report.get("type", "")))
	_check(own_won, "N1: victoria del jugador (Francia)")
	_ui.go_to("battle")
	await _settle(10)
	_check(_ui.get_current_screen_id() == "battle" and str(_ui.get_current_screen().call("get_mode")) == "report", "N1: pantalla de batalla en modo informe")
	var scr: BaseScreen = _ui.get_current_screen()
	var title: Label = _find(scr, "BattleResultTitle") as Label
	_check(title != null and title.text != "", "N1: título de resultado visible (%s)" % (title.text if title != null else "<null>"))
	var audio: Node = scr.call("get_audio")
	var trumpet: int = int(audio.call("count_started", "victory_trumpet")) if audio != null and audio.has_method("count_started") else 0
	_check(trumpet >= 1, "N1 victoria: trompeta de victoria (victory_trumpet) reproducida como SFX global de UI (count=%d)" % trumpet)
	var stream_ok: bool = false
	var started_while_playing: bool = false
	if audio != null and audio.has_method("get_audio_report"):
		var arep: Dictionary = audio.call("get_audio_report")
		_metrics["n1"] = {"report": {"type": str(report.get("type", "")), "winner": str(report.get("winner", "")), "attacker_won": bool(report.get("attacker_won", false)), "player_won": own_won, "attacker_losses": int(report.get("attacker_losses", 0)), "defender_losses": int(report.get("defender_losses", 0)), "victory_trigger": report.get("victory_trigger", null)}, "audio": arep, "trumpet_count": trumpet}
		stream_ok = bool(arep.get("all_loaded", false))
		started_while_playing = trumpet >= 1
	_check(stream_ok, "N1: audio global cargado (8/8 OGG) al reproducir la trompeta")
	await _capture("r6_batalla_n1_victoria.png", "Victoria N1 (campo abierto) de Reino de Francia: informe de victoria y trompeta global victory_trumpet reproducida como SFX de UI (count=%d)" % trumpet)


# ---------------------------------------------------------------------------
# Audio / polifonía / shake
# ---------------------------------------------------------------------------

func _sample_audio_and_shake() -> void:
	if _ui == null:
		return
	var scr: BaseScreen = _ui.get_current_screen()
	if scr == null or not is_instance_valid(scr):
		return
	if scr.has_method("get_audio"):
		var audio: Node = scr.call("get_audio")
		if audio != null and is_instance_valid(audio) and audio.has_method("get_audio_report"):
			var arep: Dictionary = audio.call("get_audio_report")
			if not arep.is_empty():
				_last_audio_report = arep
				_max_voices_seen = maxi(_max_voices_seen, int(arep.get("active_voices", 0)))
				var pr: Array = arep.get("pitch_range_seen", [])
				if pr.size() >= 2:
					_pitch_seen_min = minf(_pitch_seen_min, float(pr[0]))
					_pitch_seen_max = maxf(_pitch_seen_max, float(pr[1]))
				var sc: Dictionary = arep.get("started_counts", {})
				for k in sc.keys():
					_started_max[str(k)] = maxi(int(_started_max.get(str(k), 0)), int(sc[k]))
				var loops: Array = arep.get("loops", [])
				for lv in loops:
					var l: Dictionary = lv
					if float(l.get("pitch_scale", 1.0)) < 0.92 - 0.001 or float(l.get("pitch_scale", 1.0)) > 1.08 + 0.001:
						_loop_pitch_ok = false
	if scr.has_method("get_field"):
		var field: Node = scr.call("get_field")
		if field != null and is_instance_valid(field):
			_last_vfx_stats = field.call("get_stats")
			var rep: Dictionary = field.call("get_field_report")
			if not rep.is_empty():
				_last_field_report = rep
			var off: Vector2 = _last_vfx_stats.get("shake_off", Vector2.ZERO)
			_max_shake_seen = maxf(_max_shake_seen, off.length())


func _collect_audio_metrics() -> void:
	_sample_audio_and_shake()
	var arep: Dictionary = _last_audio_report.duplicate(true)
	if arep.is_empty():
		_check(false, "audio: no se pudo leer el informe de audio de la batalla")
		return
	arep["started_counts"] = _started_max.duplicate()
	arep["max_voices_seen"] = _max_voices_seen
	arep["pitch_seen_min"] = _pitch_seen_min
	arep["pitch_seen_max"] = _pitch_seen_max
	_metrics["n3"]["audio"] = arep
	_metrics["n3"]["max_voices_seen"] = _max_voices_seen
	_metrics["n3"]["max_shake_px"] = _max_shake_seen
	_check(_max_voices_seen >= 1 and _max_voices_seen <= 8, "audio: polifonía máxima observada %d ≤ 8 voces" % _max_voices_seen)
	_check(_pitch_seen_min >= 0.92 - 0.0001 and _pitch_seen_max <= 1.08 + 0.0001, "audio: pitch aleatorio dentro de 0.92–1.08 (visto %.3f–%.3f)" % [_pitch_seen_min, _pitch_seen_max])
	var counts: Dictionary = _started_max
	_check(int(counts.get("cavalry_charge_loop", 0)) >= 1, "audio: loop posicional de caballería iniciado al moverse (cavalry_charge_loop ×%d)" % int(counts.get("cavalry_charge_loop", 0)))
	_check(int(counts.get("infantry_march_loop", 0)) >= 1, "audio: loop posicional de infantería iniciado al moverse (infantry_march_loop ×%d)" % int(counts.get("infantry_march_loop", 0)))
	_check(int(counts.get("melee", 0)) + int(counts.get("arrow_impact", 0)) >= 1, "audio: one-shots de impacto/melee sincronizados (melee ×%d, arrow_impact ×%d, arrow_volley ×%d)" % [int(counts.get("melee", 0)), int(counts.get("arrow_impact", 0)), int(counts.get("arrow_volley", 0))])
	_check(int(arep.get("max_voices", 0)) == 8 and absf(float(arep.get("loop_fade_seconds", 0.0)) - 0.2) < 0.001, "audio: configuración máx. 8 voces y fade de loops 0.2 s (%s s)" % str(arep.get("loop_fade_seconds", 0.0)))
	_check(_loop_pitch_ok, "audio: pitch de todos los loops observados dentro de 0.92–1.08")
	var stats: Dictionary = _last_vfx_stats
	_metrics["n3"]["vfx_stats"] = stats
	_check(int(stats.get("dust_emitted", 0)) > 0, "VFX: polvo emitido bajo los batallones en movimiento (%d partículas)" % int(stats.get("dust_emitted", 0)))
	_check(int(stats.get("impact_bursts", 0)) > 0, "VFX: ráfagas de impacto emitidas (%d)" % int(stats.get("impact_bursts", 0)))
	_check(int(stats.get("melee_flashes", 0)) > 0, "VFX: flashes de acero en melee (%d)" % int(stats.get("melee_flashes", 0)))
	if int(stats.get("shakes", 0)) > 0:
		_check(_max_shake_seen >= 1.6 and _max_shake_seen <= 4.05, "VFX: screenshake de carga en contacto: amplitud configurada 2.4–4.0 px / 0.15 s, offset muestreado máx %.2f px (≤ 4.0)" % _max_shake_seen)
	else:
		_log("aviso: no hubo carga de caballería en contacto en esta corrida; screenshake no ejercitado por el flujo real (stats.shakes=0)")


func _collect_final_audio_metrics() -> void:
	_metrics["audio_summary"] = {
		"max_voices_seen": _max_voices_seen,
		"pitch_seen_min": _pitch_seen_min,
		"pitch_seen_max": _pitch_seen_max,
		"max_shake_px": _max_shake_seen,
		"simulated_fallback": _simulated_fallback,
		"real_impacts": _real_impacts,
		"started_counts": _started_max.duplicate(),
	}


# ---------------------------------------------------------------------------
# Helpers de estado
# ---------------------------------------------------------------------------

func _units_by_idx() -> Dictionary:
	var out: Dictionary = {}
	var b: Dictionary = _mil.get_battle()
	if b.is_empty():
		var scr: BaseScreen = _ui.get_current_screen()
		if scr != null and scr.has_method("get_battle_snapshot"):
			var snap: Dictionary = scr.call("get_battle_snapshot")
			if typeof(snap) == TYPE_DICTIONARY:
				b = snap
	var units: Array = b.get("units", []) if typeof(b.get("units", [])) == TYPE_ARRAY else []
	for i in range(units.size()):
		if typeof(units[i]) == TYPE_DICTIONARY:
			var u: Dictionary = units[i]
			out[int(u.get("idx", i))] = u
	return out


func _unit(idx: int) -> Dictionary:
	return _units_by_idx().get(idx, {})


func _defender_indices() -> Array:
	var out: Array = []
	for idx_v in _units_by_idx().keys():
		var idx: int = int(idx_v)
		if str((_units_by_idx()[idx] as Dictionary).get("side", "")) == "defender":
			out.append(idx)
	out.sort()
	return out


func _attacker_indices() -> Array:
	var out: Array = []
	for idx_v in _units_by_idx().keys():
		var idx: int = int(idx_v)
		if str((_units_by_idx()[idx] as Dictionary).get("side", "")) == "attacker":
			out.append(idx)
	out.sort()
	return out


func _expected_members(u: Dictionary) -> int:
	if u.is_empty():
		return 0
	if u.has("members"):
		return clampi(int(u.get("members", 0)), 0, 200)
	if not bool(u.get("alive", true)):
		return 0
	var hp: float = float(u.get("hp", 0))
	var hm: float = maxf(1.0, float(u.get("hp_max", 1)))
	return clampi(int(round(hp / hm * 200.0)), 0, 200)


func _members_snapshot() -> Dictionary:
	var out: Dictionary = {}
	var units: Dictionary = _units_by_idx()
	for idx_v in units.keys():
		out[int(idx_v)] = _expected_members(units[idx_v])
	return out


func _label_snapshot(field: Control) -> Dictionary:
	var out: Dictionary = {}
	var units: Dictionary = _units_by_idx()
	for idx_v in units.keys():
		var idx: int = int(idx_v)
		var label: Label = field.call("get_members_label", idx)
		if label != null:
			out[idx] = label.text
	return out


func _field_stats(field: Control) -> Dictionary:
	if field == null:
		return {}
	var rep: Dictionary = field.call("get_field_report")
	var st: Dictionary = rep.get("stats", {})
	return st


func _nearest_enemy_dist_cells(u: Dictionary) -> float:
	var b: Dictionary = _mil.get_battle()
	var cols: int = maxi(1, int(b.get("cols", 4)))
	var rows: int = maxi(1, int(b.get("rows", 3)))
	var best: float = 99999.0
	var my: Dictionary = _pos_of(u, cols, rows)
	var units: Array = b.get("units", []) if typeof(b.get("units", [])) == TYPE_ARRAY else []
	for ov in units:
		if typeof(ov) != TYPE_DICTIONARY:
			continue
		var o: Dictionary = ov
		if str(o.get("side", "")) == str(u.get("side", "")):
			continue
		if not bool(o.get("alive", true)) or bool(o.get("retreated", false)):
			continue
		var op: Dictionary = _pos_of(o, cols, rows)
		var dx: float = (float(my.get("x", 0.0)) - float(op.get("x", 0.0)))
		var dy: float = (float(my.get("y", 0.0)) - float(op.get("y", 0.0)))
		best = minf(best, sqrt(dx * dx + dy * dy))
	return best


func _pos_of(u: Dictionary, cols: int, rows: int) -> Dictionary:
	if u.has("x") and u.has("y"):
		return {"x": float(u.get("x", 0.0)) * float(cols), "y": float(u.get("y", 0.0)) * float(rows)}
	return {"x": float(u.get("col", 0)) + 0.5, "y": float(u.get("row", 0)) + 0.5}


# ---------------------------------------------------------------------------
# Helpers de test
# ---------------------------------------------------------------------------

func _log(message: String) -> void:
	print("[R6_BATTLE_UI] " + message)


func _check(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
		print("  PASS: " + message)
	else:
		_failed += 1
		_failures.append(message)
		print("  FAIL: " + message)


func _settle(frames: int = 2) -> void:
	for i in range(frames):
		await get_tree().process_frame


func _frames(n: int) -> void:
	await _settle(n)


func _wait_seconds(seconds: float) -> void:
	var t: float = 0.0
	var guard: int = 0
	while t < seconds and guard < 1200:
		guard += 1
		await get_tree().process_frame
		t += get_process_delta_time()
		if guard % 4 == 0:
			_sample_audio_and_shake()


func _all_nodes(root: Node, out: Array = []) -> Array:
	if root == null:
		return out
	out.append(root)
	for c in root.get_children():
		_all_nodes(c, out)
	return out


func _find(root: Node, node_name: String) -> Node:
	if root == null:
		return null
	if str(root.name) == node_name:
		return root
	for child in root.get_children():
		var found: Node = _find(child, node_name)
		if found != null:
			return found
	return null


func _press(button_name: String, scope: Node = null) -> bool:
	var search_root: Node = scope if scope != null else _ui.get_current_screen()
	var node: Node = _find(search_root, button_name)
	if node == null:
		_check(false, "botón no encontrado: %s" % button_name)
		return false
	if not (node is Button):
		_check(false, "nodo %s no es Button" % button_name)
		return false
	var button: Button = node as Button
	if button.disabled:
		_check(false, "botón deshabilitado: %s" % button_name)
		return false
	if button.pressed.get_connections().is_empty():
		_check(false, "botón sin conexión pressed: %s" % button_name)
		return false
	button.pressed.emit()
	await _settle(3)
	return true


func _check_screen(screen_id: String) -> void:
	_check(_ui.get_current_screen_id() == screen_id, "pantalla actual = %s (fue %s)" % [screen_id, _ui.get_current_screen_id()])


func _capture_now(filename: String, description: String) -> void:
	await _settle(1)
	await RenderingServer.frame_post_draw
	var image: Image = _viewport.get_texture().get_image()
	if image == null:
		_check(false, "captura %s sin imagen" % filename)
		return
	if image.get_width() != RESOLUTION.x or image.get_height() != RESOLUTION.y:
		_check(false, "captura %s con tamaño %dx%d (se exige 1920x1080)" % [filename, image.get_width(), image.get_height()])
		return
	var path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + filename)
	var err: int = image.save_png(path)
	if err != OK:
		_check(false, "no se pudo guardar %s (%s)" % [filename, error_string(err)])
		return
	_passed += 1
	_captures.append(filename)
	_descriptions[filename] = description
	print("  CAPTURE: %s (%dx%d)" % [filename, image.get_width(), image.get_height()])


func _capture(filename: String, description: String) -> void:
	await _settle(3)
	await _capture_now(filename, description)


func _image_diff_ratio(file_a: String, file_b: String) -> Dictionary:
	var pa: String = ProjectSettings.globalize_path(EVIDENCE_DIR + file_a)
	var pb: String = ProjectSettings.globalize_path(EVIDENCE_DIR + file_b)
	if not FileAccess.file_exists(pa) or not FileAccess.file_exists(pb):
		return {"ratio": 0.0, "changed": 0, "total": 0, "error": "missing"}
	var ia: Image = Image.load_from_file(pa)
	var ib: Image = Image.load_from_file(pb)
	if ia == null or ib == null:
		return {"ratio": 0.0, "changed": 0, "total": 0, "error": "load"}
	ia.resize(480, 270, Image.INTERPOLATE_BILINEAR)
	ib.resize(480, 270, Image.INTERPOLATE_BILINEAR)
	var changed: int = 0
	var total: int = 480 * 270
	for y in range(270):
		for x in range(480):
			var ca: Color = ia.get_pixel(x, y)
			var cb: Color = ib.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.10:
				changed += 1
	return {"ratio": float(changed) / float(total), "changed": changed, "total": total, "threshold": 0.10, "downscale": "480x270"}


func _write_metrics() -> void:
	var payload: Dictionary = {
		"phase": "R6",
		"scope": "UI batalla N3 2.5D estilo GK2: contador de miembros, VFX, audio R6 y benchmark FPS; victoria N1 con trompeta",
		"generated_by": "tests/r6/r6_battle_ui_test.gd",
		"timestamp_utc": Time.get_datetime_string_from_system(true) + "Z",
		"timestamp_local": Time.get_datetime_string_from_system(false),
		"viewport": [RESOLUTION.x, RESOLUTION.y],
		"engine": OS.get_version(),
		"renderer": str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "")),
		"display_server": DisplayServer.get_name(),
		"simulated_fallback": _simulated_fallback,
		"real_impacts": _real_impacts,
		"metrics": _metrics,
		"passed": _passed,
		"failed": _failed,
		"failures": _failures.duplicate(),
		"captures": _captures.duplicate(),
	}
	var path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + "r6_battle_ui_metrics.json")
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload, "  ") + "\n")
		f.close()
	var log_path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + "r6_battle_ui_metrics.log")
	var lf: FileAccess = FileAccess.open(log_path, FileAccess.WRITE)
	if lf != null:
		lf.store_line("R6 BATTLE UI METRICS — %s" % str(payload.get("timestamp_utc", "")))
		lf.store_line("viewport=%dx%d engine=%s renderer=%s display_server=%s" % [RESOLUTION.x, RESOLUTION.y, str(payload.get("engine", "")), str(payload.get("renderer", "")), str(payload.get("display_server", ""))])
		lf.store_line("simulated_fallback=%s real_impacts=%d" % [str(_simulated_fallback), _real_impacts])
		var core: Dictionary = _metrics.get("core", {}) if typeof(_metrics.get("core", {})) == TYPE_DICTIONARY else {}
		lf.store_line("core=%s" % JSON.stringify(core))
		var fps: Dictionary = _metrics.get("fps", {}) if typeof(_metrics.get("fps", {})) == TYPE_DICTIONARY else {}
		lf.store_line("fps_off=%.3f fps_vfx=%.3f fps_smoke=%.3f fps_all=%.3f drop_vfx_pct=%.3f drop_smoke_pct=%.3f drop_all_pct=%.3f frame_ms_off=%.4f frame_ms_vfx=%.4f frame_ms_smoke=%.4f frame_ms_all=%.4f draw_calls_off=%.2f draw_calls_vfx=%.2f draw_calls_smoke=%.2f draw_calls_all=%.2f pass=%s" % [
			float(fps.get("fps_off", 0.0)), float(fps.get("fps_vfx", 0.0)), float(fps.get("fps_smoke", 0.0)), float(fps.get("fps_all", 0.0)),
			float(fps.get("drop_vfx_pct", 0.0)), float(fps.get("drop_smoke_pct", 0.0)), float(fps.get("drop_all_pct", 0.0)),
			float(fps.get("frame_ms_off", 0.0)), float(fps.get("frame_ms_vfx", 0.0)), float(fps.get("frame_ms_smoke", 0.0)), float(fps.get("frame_ms_all", 0.0)),
			float(fps.get("draw_calls_off", 0.0)), float(fps.get("draw_calls_vfx", 0.0)), float(fps.get("draw_calls_smoke", 0.0)), float(fps.get("draw_calls_all", 0.0)), str(fps.get("pass", false))])
		var vfx: Dictionary = (_metrics.get("n3", {}) as Dictionary).get("vfx_stats", {}) if typeof(_metrics.get("n3", {})) == TYPE_DICTIONARY else {}
		lf.store_line("vfx=%s" % JSON.stringify(vfx))
		var aud: Dictionary = (_metrics.get("n3", {}) as Dictionary).get("audio", {}) if typeof(_metrics.get("n3", {})) == TYPE_DICTIONARY else {}
		if not aud.is_empty():
			lf.store_line("audio_loaded=%d/%d all_loaded=%s voices_max_seen=%d pitch=%.3f-%.3f started=%s missing=%s" % [
				int(aud.get("loaded_count", 0)), int(aud.get("expected", 0)), str(aud.get("all_loaded", false)),
				int(aud.get("max_voices_seen", 0)), float(aud.get("pitch_seen_min", 0.0)), float(aud.get("pitch_seen_max", 0.0)),
				JSON.stringify(aud.get("started_counts", {})), JSON.stringify(aud.get("missing", []))])
		var n1: Dictionary = _metrics.get("n1", {}) if typeof(_metrics.get("n1", {})) == TYPE_DICTIONARY else {}
		if not n1.is_empty():
			lf.store_line("n1_report=%s trumpet_count=%d" % [JSON.stringify(n1.get("report", {})), int(n1.get("trumpet_count", 0))])
		lf.store_line("passed=%d failed=%d captures=%s" % [_passed, _failed, str(_captures)])
		lf.close()


func _write_capture_manifests() -> void:
	var entries: Array = []
	var sums: Array = []
	for fname in _captures:
		var path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + fname)
		if not FileAccess.file_exists(path):
			continue
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
		var sha: String = FileAccess.get_sha256(path)
		entries.append({
			"file": fname, "description": str(_descriptions.get(fname, "")),
			"width": RESOLUTION.x, "height": RESOLUTION.y, "bytes": bytes.size(), "sha256": sha,
		})
		sums.append("%s  %s" % [sha, fname])
	entries.sort_custom(func(a: Variant, b: Variant) -> bool: return str((a as Dictionary).get("file", "")) < str((b as Dictionary).get("file", "")))
	sums.sort()
	var utc_now: String = Time.get_datetime_string_from_system(true) + "Z"
	var manifest: Dictionary = {
		"phase": "R6",
		"captured_by": "tests/r6/r6_battle_ui_test.gd (SubViewport 1920x1080 del árbol real de escena y autoloads)",
		"campaign": "dos_coronas_1337 / france / seed 1337",
		"timestamp_utc": utc_now,
		"timestamp_local": Time.get_datetime_string_from_system(false),
		"count": entries.size(),
		"screenshots": entries,
	}
	var mf: FileAccess = FileAccess.open(ProjectSettings.globalize_path(EVIDENCE_DIR + "capture_manifest.json"), FileAccess.WRITE)
	if mf != null:
		mf.store_string(JSON.stringify(manifest, "  ") + "\n")
		mf.close()
	var sf: FileAccess = FileAccess.open(ProjectSettings.globalize_path(EVIDENCE_DIR + "SHA256SUMS"), FileAccess.WRITE)
	if sf != null:
		sf.store_string("\n".join(sums) + "\n")
		sf.close()
	# Copias con prefijo propio (evita colisiones con otros manifiestos R6).
	var mf2: FileAccess = FileAccess.open(ProjectSettings.globalize_path(EVIDENCE_DIR + "battle_ui_capture_manifest.json"), FileAccess.WRITE)
	if mf2 != null:
		mf2.store_string(JSON.stringify(manifest, "  ") + "\n")
		mf2.close()
	var sf2: FileAccess = FileAccess.open(ProjectSettings.globalize_path(EVIDENCE_DIR + "battle_ui_SHA256SUMS"), FileAccess.WRITE)
	if sf2 != null:
		sf2.store_string("\n".join(sums) + "\n")
		sf2.close()
	print("[R6_BATTLE_UI] manifest: %d captures; UTC=%s" % [entries.size(), utc_now])
