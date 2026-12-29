extends Node
## R5 — QA de los efectos visuales estilo GK2 en la UI real (SubViewport 1920×1080):
##   1) marcha animada de ejército en el mapa N2 al declararse una guerra,
##   2) iconos en miniatura de ejércitos/guarniciones en el mapa N2,
##   3) humo procedural en la batalla táctica N3 + benchmark de FPS con/sin humo.
##
## Datos reales: state.military.armies / wars / last_battle. Los ejércitos de
## otras facciones y el defensor N3 son fixtures QA creados con Military.spawn_army
## (igual que los fixtures de R4), no maquetas visuales.
##
## Uso (GUI, render real):
##   python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode gui \
##     --log docs/qa/evidence/r5/effects_test.log --timeout 540 \
##     '--arg=res://tests/r5/r5_effects_test.tscn'
## Salidas: docs/qa/evidence/r5/{r5_mapa_iconos_ejercito.png, r5_mapa_marcha.png,
##   r5_mapa_marcha_fin.png, r5_n3_humo.png, r5_n3_sin_humo.png,
##   effects_metrics.json, effects_metrics.log, capture_manifest.json, SHA256SUMS}

const RESOLUTION := Vector2i(1920, 1080)
const EVIDENCE_DIR := "res://docs/qa/evidence/r5/"
const MIN_CAPTURES: Array = [
	"r5_mapa_iconos_ejercito.png",
	"r5_mapa_marcha.png",
	"r5_mapa_marcha_fin.png",
	"r5_n3_humo.png",
	"r5_n3_sin_humo.png",
]
const BENCH_WARMUP_FRAMES := 24
const BENCH_FRAMES := 150
const FPS_DROP_LIMIT_PCT := 10.0

var _viewport: SubViewport
var _scene: Control
var _ui: UIManager
var _engine: TurnEngine
var _state: GameState
var _save: SaveManager
var _mil: MilitarySystem
var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _captures: Array[String] = []
var _descriptions: Dictionary = {}
var _metrics: Dictionary = {}


func _ready() -> void:
	await _run()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(EVIDENCE_DIR))
	_ui = get_node_or_null("/root/UI") as UIManager
	_engine = get_node_or_null("/root/Engine") as TurnEngine
	_state = get_node_or_null("/root/State") as GameState
	_save = get_node_or_null("/root/Save") as SaveManager
	_mil = get_node_or_null("/root/Military") as MilitarySystem
	if _ui == null or _engine == null or _state == null or _save == null or _mil == null:
		print("GK2F_R5_EFFECTS_FAIL: autoloads ausentes")
		get_tree().quit(1)
		return
	R5MarchPlanner.reset_tracking()
	_save.clear_all_saves()
	_viewport = SubViewport.new()
	_viewport.size = RESOLUTION
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_viewport.disable_3d = true
	add_child(_viewport)
	var scene_resource: PackedScene = load("res://scenes/main.tscn")
	_scene = scene_resource.instantiate() as Control
	_viewport.add_child(_scene)
	await _settle(4)
	_log("R5 EFFECTS start; viewport=%s screen=%s" % [str(_viewport.get_texture().get_size()), _ui.get_current_screen_id()])
	# R5: la intro cinemática puede estar activa al arrancar; se salta con su API
	# pública (skip) para llegar al menú principal, igual que haría el usuario.
	if _ui.get_current_screen_id() == "intro":
		var intro_screen: Node = _ui.get_current_screen()
		if intro_screen != null and intro_screen.has_method("skip"):
			intro_screen.call("skip")
			await _settle(6)
			_log("intro saltada con IntroScreen.skip(); screen=%s" % _ui.get_current_screen_id())
	_check_screen("main_menu")

	# =====================================================================
	# 1. Nueva partida campaña → mapa N2
	# =====================================================================
	await _press("NewGameButton")
	_check_screen("new_game")
	await _press("StartGameButton")
	_check_screen("map")
	_check(_state.is_campaign, "la nueva partida inicia la campaña Dos Coronas 1337")
	_check(_state.year == 1337 and _state.quarter == 1, "nueva partida en Primavera 1337")
	_check(_ui.in_game, "HUD visible en partida")
	var map_view: MapView = _find_node(_ui.get_current_screen(), "MapView") as MapView
	_check(map_view != null and map_view.regions.size() == 47, "MapView con las 47 regiones de campaña")
	_check(map_view != null and not map_view.is_marching(), "sin marcha al abrir el mapa por primera vez (no hay guerras nuevas)")
	var resync: Array = map_view.sync_effects() if map_view != null else []
	_check(resync.is_empty(), "sync_effects es idempotente sin cambios de estado (%d planes)" % resync.size())

	# =====================================================================
	# 2. Iconos de ejército en miniatura: fixtures QA + recluta/formación real por UI
	# =====================================================================
	await _press("HudCouncilButton", _ui.get_hud())
	_check_screen("council")
	await _press("MinistryTab_military")
	await _press("Action_military_recruit_Button")
	_check_screen("recruit")
	# Guarnición en Isla de Francia (icono de fortaleza) + 2 milicias en Normandía.
	await _press("RecruitRegion_region_ile_de_france")
	var qty_spin: SpinBox = _find_node(_ui.get_current_screen(), "RecruitQtySpin") as SpinBox
	if qty_spin != null:
		qty_spin.value = 1
	await _settle(1)
	await _press("RecruitButton")
	_check_screen("recruit")
	await _press("RecruitRegion_region_normandia")
	qty_spin = _find_node(_ui.get_current_screen(), "RecruitQtySpin") as SpinBox
	if qty_spin != null:
		qty_spin.value = 2
	await _settle(1)
	await _press("RecruitButton")
	_check_screen("recruit")
	_check_eq(_mil.get_garrison_count("france", "region_normandia"), 2, "reclutadas 2 milicias en Normandía")
	_check_eq(_mil.get_garrison_count("france", "region_ile_de_france"), 1, "reclutada 1 milicia en Isla de Francia (guarnición)")
	await _press("BackButton")
	_check_screen("council")
	await _press("Action_military_armies_Button")
	_check_screen("armies")
	await _press("FormArmy_region_normandia")
	_check_screen("armies")
	var army_1_data: Dictionary = _mil.get_army("army_1")
	_check(not army_1_data.is_empty() and (army_1_data.get("units", []) as Array).size() == 2, "formado army_1 en Normandía con 2 unidades reales")
	# Fixtures QA (datos reales en state.military.armies) de otras facciones para
	# que la capa muestre varios estandartes con color de facción y número. Se
	# crean después de formar army_1 para que el ejército del jugador sea army_1.
	var sp_castile: Dictionary = _mil.spawn_army("castile", "region_burgos", ["militia_spearman", "militia_spearman", "crossbowmen"])
	var sp_hre: Dictionary = _mil.spawn_army("hre", "region_renania", ["teutonic_knights", "militia_spearman"])
	var sp_eng: Dictionary = _mil.spawn_army("england", "region_londres", ["longbowman", "longbowman", "militia_spearman"])
	_check(bool(sp_castile.get("ok", false)) and bool(sp_hre.get("ok", false)) and bool(sp_eng.get("ok", false)), "fixtures QA: ejércitos de Castilla (Burgos), HRE (Renania) e Inglaterra (Londres)")
	await _press("BackButton")
	_check_screen("council")
	await _press("HudMapButton", _ui.get_hud())
	_check_screen("map")
	await _settle(3)
	map_view = _find_node(_ui.get_current_screen(), "MapView") as MapView
	_check(map_view != null, "MapView presente tras formar el ejército")
	_check(map_view != null and not map_view.is_marching(), "formar un ejército no dispara marcha (solo guerras nuevas o movimientos)")
	var icons: Array = R5MapEffects.collect_army_icons(_state, _mil)
	var army_icons: Array = []
	var player_icon_ok: bool = false
	for iv in icons:
		if typeof(iv) != TYPE_DICTIONARY:
			continue
		var icon: Dictionary = iv
		if str(icon.get("kind", "")) == "army":
			army_icons.append(icon)
		if str(icon.get("army_id", "")) == "army_1" and str(icon.get("faction", "")) == "france" and int(icon.get("units", 0)) == 2 and int(icon.get("men", 0)) > 0:
			player_icon_ok = true
	_check(icons.size() >= 5, "iconos de ejército/guarnición con datos reales: %d iconos" % icons.size())
	_check(army_icons.size() >= 4, "iconos de ejército de varias facciones: %d" % army_icons.size())
	_check(player_icon_ok, "icono de army_1: facción Francia, 2 unidades y hombres reales")
	_check(map_view != null and map_view.get_drawn_army_icon_count() == icons.size(), "MapView dibuja los %d iconos (drawn=%s)" % [icons.size(), str(map_view.get_drawn_army_icon_count() if map_view != null else -1)])
	_metrics["icons"] = {
		"total": icons.size(),
		"armies": army_icons.size(),
		"descriptors": icons.duplicate(true),
		"drawn_by_map_view": map_view.get_drawn_army_icon_count() if map_view != null else 0,
	}
	await _capture("r5_mapa_iconos_ejercito.png", "Mapa N2: iconos en miniatura de ejército (escudo/estandarte con color de facción + número de unidades + pastilla de hombres) junto a cada región; guarnición como torre. army_1 en Normandía junto a ejércitos de Castilla, HRE e Inglaterra")

	# =====================================================================
	# 3. Declarar la guerra atacando Sur de Inglaterra (N1) → marcha visible en N2
	# =====================================================================
	await _press("HudCouncilButton", _ui.get_hud())
	_check_screen("council")
	await _press("MinistryTab_military")
	await _press("Action_military_attack_Button")
	_check_screen("attack")
	_check(_find_node(_ui.get_current_screen(), "AttackTarget_region_inglaterra_sur_Button") != null, "ataque: Sur de Inglaterra listado como objetivo (N1 sin defensores)")
	await _press("AttackTarget_region_inglaterra_sur_Button")
	_check_screen("attack")
	_check(int(_ui.get_current_screen().call("get_active_step")) == 2, "ataque: PASO 2 declaración de guerra a Inglaterra")
	_check(not _mil.are_at_war("france", "england"), "antes de declarar no hay guerra con Inglaterra")
	await _press("DeclareWarButton")
	_check_screen("attack")
	_check(int(_ui.get_current_screen().call("get_active_step")) == 3, "ataque: PASO 3 selección de ejércitos")
	await _press("AttackArmy_army_1_Button")
	await _press("AttackReviewButton")
	_check_screen("attack")
	_check(int(_ui.get_current_screen().call("get_active_step")) == 4, "ataque: PASO 4 confirmar")
	await _press("ConfirmAttackButton")
	_check_screen("battle")
	var battle_screen: BaseScreen = _ui.get_current_screen()
	_check(str(battle_screen.call("get_mode")) == "report", "ataque N1: pantalla de batalla en modo informe")
	var n1_report: Dictionary = _mil.get_last_battle()
	_check(str(n1_report.get("type", "")) == "N1" and str(n1_report.get("winner", "")) == "france" and bool(n1_report.get("region_captured", false)), "ataque N1: victoria de Francia con Sur de Inglaterra capturada")
	_check(_mil.are_at_war("france", "england"), "ataque N1: guerra declarada con Inglaterra")
	_check_eq(_mil.get_region_owner("region_inglaterra_sur"), "france", "ataque N1: Sur de Inglaterra pasa a Francia")
	await _press("BattleContinueButton")
	_check_screen("map")
	map_view = _find_node(_ui.get_current_screen(), "MapView") as MapView
	_check(map_view != null, "MapView reconstruido al volver de la batalla")
	_check(map_view != null and map_view.is_marching(), "MARCHA: arranca sola al abrir el mapa tras declarar la guerra")
	_check_eq(map_view.get_active_march_count() if map_view != null else -1, 1, "MARCHA: una marcha activa (guerra nueva Francia→Inglaterra)")
	var march_plans: Array = map_view.get_last_march_plans() if map_view != null else []
	_check(march_plans.size() == 1, "MARCHA: un plan generado desde state.military.wars/last_battle/armies")
	var plan: Dictionary = march_plans[0] if march_plans.size() == 1 else {}
	_check(str(plan.get("reason", "")) == "war", "MARCHA: motivo = guerra declarada (%s)" % str(plan.get("reason", "")))
	_check_eq(str(plan.get("army_id", "")), "army_1", "MARCHA: ejército real army_1")
	_check_eq(str(plan.get("origin", "")), "region_normandia", "MARCHA: origen = Normandía (posición previa registrada de army_1)")
	_check_eq(str(plan.get("target", "")), "region_inglaterra_sur", "MARCHA: objetivo = Sur de Inglaterra (región atacada, last_battle.region_id)")
	_check_eq(str(plan.get("other", "")), "england", "MARCHA: rival = Inglaterra (war France|England)")
	_check_eq(int(plan.get("units", 0)), 2, "MARCHA: 2 unidades reales")
	_check(int(plan.get("men", 0)) > 0, "MARCHA: hombres reales > 0 (%d)" % int(plan.get("men", 0)))
	# Esperar ~1,15 s de los 3,0 s de marcha y capturar el estandarte a mitad de ruta.
	await _wait_seconds(1.15)
	var visual: Dictionary = map_view.get_march_visual_state() if map_view != null else {}
	_check(not visual.is_empty(), "MARCHA: estado visual disponible durante la animación")
	var progress_mid: float = float(visual.get("progress", 0.0))
	_check(progress_mid > 0.12 and progress_mid < 0.92, "MARCHA: progreso a mitad de ruta = %.3f (0 < p < 1)" % progress_mid)
	var marker_pos: Vector2 = visual.get("marker_pos", Vector2.ZERO)
	var origin_pos: Vector2 = visual.get("origin_pos", Vector2.ZERO)
	var target_pos: Vector2 = visual.get("target_pos", Vector2.ZERO)
	_check(marker_pos.distance_to(origin_pos) > 2.0 and marker_pos.distance_to(target_pos) > 2.0, "MARCHA: el estandarte está entre origen %s y objetivo %s (marcador %s)" % [str(origin_pos), str(target_pos), str(marker_pos)])
	_metrics["march"] = {
		"plan": plan.duplicate(true),
		"progress_at_capture": progress_mid,
		"marker_pos": [marker_pos.x, marker_pos.y],
		"origin_pos": [origin_pos.x, origin_pos.y],
		"target_pos": [target_pos.x, target_pos.y],
		"duration_s": 3.0,
	}
	await _capture("r5_mapa_marcha.png", "Mapa N2: marcha visible al declarar la guerra. Ruta dorada Normandía→Sur de Inglaterra, estandarte de Francia con army_1 y columna de soldados avanzando (progreso %.2f), con anillo de origen y retícula de objetivo" % progress_mid)
	# Dejar que la marcha termine sola (Tween) y capturar el estado final.
	var guard: int = 0
	while map_view != null and map_view.is_marching() and guard < 900:
		await get_tree().process_frame
		guard += 1
	_check(map_view != null and not map_view.is_marching(), "MARCHA: termina sola y no bloquea la UI (esperados %d frames)" % guard)
	await _settle(3)
	await _capture("r5_mapa_marcha_fin.png", "Mapa N2 tras completarse la marcha: la ruta y el estandarte desaparecen; permanecen los iconos de ejército y la región Sur de Inglaterra ya en poder de Francia")
	var map_diff: Dictionary = _image_diff_ratio("r5_mapa_marcha.png", "r5_mapa_marcha_fin.png")
	_check(float(map_diff.get("ratio", 0.0)) > 0.002, "MARCHA: la captura en ruta difiere de la final un %.2f %% de píxeles (efecto visible)" % (float(map_diff.get("ratio", 0.0)) * 100.0))
	_metrics["march"]["image_diff_vs_final"] = map_diff
	_metrics["march"]["frames_waited"] = guard

	# =====================================================================
	# 4. Batalla N3 con humo: defensor inglés en Norte de Inglaterra + ataque real
	# =====================================================================
	# Fixture QA: limpia órdenes/`moved` sin avanzar el mundo (mismo trimestre) para
	# poder lanzar el segundo ataque en esta corrida.
	_engine.begin_turn()
	_check(not bool(_mil.get_army("army_1").get("moved", true)), "fixture QA: army_1 disponible de nuevo tras begin_turn() (sin avanzar el mundo)")
	var eng_spawn: Dictionary = _mil.spawn_army("england", "region_inglaterra_norte", ["militia_spearman", "longbowman", "men_at_arms"])
	_check(bool(eng_spawn.get("ok", false)), "fixture N3: ejército inglés defensor en Norte de Inglaterra")
	_check_eq(_mil.battle_type_for("region_inglaterra_norte"), "N3", "Norte de Inglaterra (bosque) con defensor ⇒ batalla N3")
	_ui.go_to("attack", {"step": 1})
	await _settle(4)
	_check_screen("attack")
	_check(_find_node(_ui.get_current_screen(), "AttackTarget_region_inglaterra_norte_Button") != null, "N3: Norte de Inglaterra listado como objetivo (Francia ya en guerra con Inglaterra)")
	await _press("AttackTarget_region_inglaterra_norte_Button")
	_check_screen("attack")
	_check(int(_ui.get_current_screen().call("get_active_step")) == 3, "N3: PASO 3 directo (ya en guerra)")
	await _press("AttackArmy_army_1_Button")
	await _press("AttackReviewButton")
	_check_screen("attack")
	_check(int(_ui.get_current_screen().call("get_active_step")) == 4, "N3: PASO 4 confirmar")
	await _press("ConfirmAttackButton")
	_check_screen("battle")
	battle_screen = _ui.get_current_screen()
	_check(str(battle_screen.call("get_mode")) == "tactical", "N3: tablero táctico activo")
	_check(_mil.has_active_battle(), "N3: batalla táctica pendiente en state.military.battle")
	_check_eq(int(battle_screen.call("get_tile_count")), 12, "N3: tablero 4×3 con 12 tiles")
	var smoke: R5BattleSmoke = battle_screen.call("get_smoke_overlay") as R5BattleSmoke
	_check(smoke != null and is_instance_valid(smoke), "N3: capa de humo BattleSmokeOverlay presente")
	_check(smoke != null and smoke.name == "BattleSmokeOverlay", "N3: nodo BattleSmokeOverlay con el nombre estable")
	_check(smoke != null and smoke.is_enabled() and smoke.is_visible_in_tree(), "N3: humo activo y visible en el árbol")
	_check(smoke != null and smoke.get_column_count() >= 3, "N3: humo con %s columnas (villa/puente/río)" % str(smoke.get_column_count() if smoke != null else -1))
	_check(smoke != null and smoke.get_puff_count() >= 30, "N3: humo con %s bocanadas ligeras (pufts)" % str(smoke.get_puff_count() if smoke != null else -1))
	_metrics["smoke"] = {
		"columns": smoke.get_column_count() if smoke != null else 0,
		"tiles": smoke.get_tile_names() if smoke != null else [],
		"puffs_per_column": R5BattleSmoke.PUFFS_PER_COLUMN,
		"puff_count": smoke.get_puff_count() if smoke != null else 0,
		"texture_size": R5BattleSmoke.PUFF_TEXTURE_SIZE,
	}
	await _wait_seconds(0.95)
	_check(smoke != null and smoke.get_drawn_puff_count() > 0, "N3: el humo dibuja %s bocanadas en el último frame" % str(smoke.get_drawn_puff_count() if smoke != null else -1))
	await _capture("r5_n3_humo.png", "Batalla táctica N3 (Norte de Inglaterra): columnas de humo procedural sobre las villas y el puente del tablero 4×3, con unidades, ronda y registro de combate")

	# =====================================================================
	# 5. Benchmark FPS con/sin humo (misma corrida GUI, sin vsync, orden A/B/A/B)
	# =====================================================================
	var bench: Dictionary = await _benchmark_smoke(smoke)
	_metrics["fps"] = bench
	_check(bool(bench.get("ok", false)), "BENCHMARK: medición FPS válida (sin=%s fps, con=%s fps, caída=%.2f %%)" % ["%.1f" % float(bench.get("fps_without", 0.0)), "%.1f" % float(bench.get("fps_with", 0.0)), float(bench.get("drop_pct", 0.0))])
	_check(float(bench.get("drop_pct", 100.0)) <= FPS_DROP_LIMIT_PCT, "BENCHMARK: caída de FPS con humo = %.2f %% ≤ %.1f %% (criterio R5)" % [float(bench.get("drop_pct", 0.0)), FPS_DROP_LIMIT_PCT])

	# Captura comparativa sin humo (mismo estado de batalla) y diff de imagen.
	if smoke != null:
		smoke.set_enabled(false)
	await _settle(4)
	_check(smoke != null and not smoke.is_enabled() and not smoke.is_visible_in_tree(), "N3: humo desactivado para la captura comparativa")
	await _capture("r5_n3_sin_humo.png", "Batalla táctica N3 sin humo (comparativa del benchmark): mismo tablero y unidades, capa BattleSmokeOverlay desactivada")
	if smoke != null:
		smoke.set_enabled(true)
	await _settle(4)
	_check(smoke != null and smoke.is_enabled() and smoke.is_visible_in_tree(), "N3: humo reactivado tras el benchmark")
	var smoke_diff: Dictionary = _image_diff_ratio("r5_n3_humo.png", "r5_n3_sin_humo.png")
	_check(float(smoke_diff.get("ratio", 0.0)) > 0.002, "HUMO: la captura con humo difiere de la comparativa sin humo un %.2f %% de píxeles (efecto visible)" % (float(smoke_diff.get("ratio", 0.0)) * 100.0))
	_metrics["smoke"]["image_diff_vs_no_smoke"] = smoke_diff

	# =====================================================================
	# Cierre: métricas, manifest y SHA-256
	# =====================================================================
	_write_metrics()
	_write_capture_manifests()
	_check(FileAccess.file_exists(EVIDENCE_DIR + "effects_metrics.json"), "effects_metrics.json escrito")
	_check(FileAccess.file_exists(EVIDENCE_DIR + "capture_manifest.json"), "capture_manifest.json escrito")
	_check(FileAccess.file_exists(EVIDENCE_DIR + "SHA256SUMS"), "SHA256SUMS escrito")
	_check(_captures.size() >= MIN_CAPTURES.size(), "al menos %d capturas generadas (%d)" % [MIN_CAPTURES.size(), _captures.size()])
	for fname in MIN_CAPTURES:
		_check(_captures.has(str(fname)), "captura mínima presente: %s" % str(fname))
	# Refrescar métricas con el PASS/FAIL final (incluye las comprobaciones de cierre).
	_write_metrics()
	await _settle(6)
	print("")
	print("=== R5 EFFECTS SUMMARY ===")
	print("PASS=%d FAIL=%d CAPTURES=%d" % [_passed, _failed, _captures.size()])
	print("R5_EFFECTS_FPS smoke_off=%.2f smoke_on=%.2f drop_pct=%.2f draw_calls_off=%.1f draw_calls_on=%.1f puffs=%d" % [
		float(bench.get("fps_without", 0.0)),
		float(bench.get("fps_with", 0.0)),
		float(bench.get("drop_pct", 0.0)),
		float(bench.get("draw_calls_without", 0.0)),
		float(bench.get("draw_calls_with", 0.0)),
		int(smoke.get_puff_count()) if smoke != null else 0,
	])
	if _failed > 0:
		for failure in _failures:
			print("FAILED: " + failure)
		print("GK2F_R5_EFFECTS_FAILED")
		get_tree().quit(1)
		return
	print("GK2F_R5_EFFECTS_OK captures=%d" % _captures.size())
	get_tree().quit(0)


# ---------------------------------------------------------------------------
# Benchmark FPS con/sin humo
# ---------------------------------------------------------------------------

func _benchmark_smoke(smoke: R5BattleSmoke) -> Dictionary:
	var result: Dictionary = {"ok": false}
	if smoke == null:
		return result
	var prev_vsync: int = DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _settle(6)
	var runs: Array = []
	var plan: Array = ["off", "on", "off", "on"]
	for mode in plan:
		smoke.set_enabled(str(mode) == "on")
		await _settle(12)
		var run: Dictionary = await _measure_frames(BENCH_FRAMES)
		run["smoke"] = str(mode) == "on"
		runs.append(run)
		_log("bench %s: %.1f fps · %.2f ms/frame · process %.2f ms · draw_calls %.1f" % [
			str(mode), float(run.get("fps", 0.0)), float(run.get("frame_ms", 0.0)), float(run.get("process_ms", 0.0)), float(run.get("draw_calls", 0.0))])
	DisplayServer.window_set_vsync_mode(prev_vsync as DisplayServer.VSyncMode)
	smoke.set_enabled(true)
	await _settle(4)
	var off_runs: Array = []
	var on_runs: Array = []
	for rv in runs:
		var r: Dictionary = rv
		if bool(r.get("smoke", false)):
			on_runs.append(r)
		else:
			off_runs.append(r)
	if off_runs.is_empty() or on_runs.is_empty():
		return result
	var off: Dictionary = _aggregate_runs(off_runs)
	var on: Dictionary = _aggregate_runs(on_runs)
	var fps_off: float = float(off.get("fps", 0.0))
	var fps_on: float = float(on.get("fps", 0.0))
	var drop_pct: float = 0.0
	if fps_off > 0.0:
		drop_pct = (fps_off - fps_on) / fps_off * 100.0
	result = {
		"ok": fps_off > 0.0 and fps_on > 0.0,
		"method": "GUI real, SubViewport 1920x1080, sin vsync (DisplayServer.VSYNC_DISABLED); max_fps del proyecto=%s; orden off/on/off/on; %d frames por ventana tras %d de warmup" % [str(ProjectSettings.get_setting("application/run/max_fps", 0)), BENCH_FRAMES, BENCH_WARMUP_FRAMES],
		"frames_per_window": BENCH_FRAMES,
		"warmup_frames": BENCH_WARMUP_FRAMES,
		"vsync": "disabled during benchmark (restored after)",
		"runs": runs,
		"fps_without": fps_off,
		"fps_with": fps_on,
		"frame_ms_without": float(off.get("frame_ms", 0.0)),
		"frame_ms_with": float(on.get("frame_ms", 0.0)),
		"process_ms_without": float(off.get("process_ms", 0.0)),
		"process_ms_with": float(on.get("process_ms", 0.0)),
		"draw_calls_without": float(off.get("draw_calls", 0.0)),
		"draw_calls_with": float(on.get("draw_calls", 0.0)),
		"drop_pct": drop_pct,
		"drop_ms_pct": (float(off.get("frame_ms", 0.0)) - float(on.get("frame_ms", 0.0))) / maxf(float(off.get("frame_ms", 0.001)), 0.001) * 100.0,
		"limit_pct": FPS_DROP_LIMIT_PCT,
		"pass": drop_pct <= FPS_DROP_LIMIT_PCT,
		"renderer": str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "")),
		"display_server": DisplayServer.get_name(),
		"puff_count": smoke.get_puff_count(),
		"columns": smoke.get_column_count(),
	}
	return result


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


func _measure_frames(frames: int) -> Dictionary:
	# Warmup.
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
		"frames": frames,
		"seconds": elapsed,
		"fps": float(frames) / maxf(elapsed, 0.000001),
		"frame_ms": elapsed * 1000.0 / float(n),
		"process_ms": process_seconds / float(n) * 1000.0,
		"draw_calls": draw_calls / float(n),
	}


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _log(message: String) -> void:
	print("[R5_EFFECTS] " + message)


func _check(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
		print("  PASS: " + message)
	else:
		_failed += 1
		_failures.append(message)
		print("  FAIL: " + message)


func _check_eq(actual: Variant, expected: Variant, message: String) -> void:
	_check(_equal(actual, expected), message + (" (actual=%s esperado=%s)" % [str(actual), str(expected)] if not _equal(actual, expected) else ""))


func _equal(a: Variant, b: Variant) -> bool:
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		return is_equal_approx(float(a), float(b))
	return a == b


func _fail(message: String) -> void:
	_check(false, message)


func _settle(frames: int = 2) -> void:
	for i in range(frames):
		await get_tree().process_frame


func _wait_seconds(seconds: float) -> void:
	await get_tree().create_timer(maxf(seconds, 0.01)).timeout


func _capture(filename: String, description: String) -> void:
	await _settle(3)
	await RenderingServer.frame_post_draw
	var image: Image = _viewport.get_texture().get_image()
	if image == null:
		_fail("captura %s sin imagen" % filename)
		return
	if image.get_width() != RESOLUTION.x or image.get_height() != RESOLUTION.y:
		_fail("captura %s con tamaño %dx%d (se exige 1920x1080)" % [filename, image.get_width(), image.get_height()])
		return
	var path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + filename)
	var err: int = image.save_png(path)
	if err != OK:
		_fail("no se pudo guardar %s (%s)" % [filename, error_string(err)])
		return
	_passed += 1
	_captures.append(filename)
	_descriptions[filename] = description
	print("  CAPTURE: %s (%dx%d)" % [filename, image.get_width(), image.get_height()])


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


func _find_node(root: Node, node_name: String) -> Node:
	if root == null:
		return null
	if root.name == node_name:
		return root
	for child in root.get_children():
		var found: Node = _find_node(child, node_name)
		if found != null:
			return found
	return null


func _press(button_name: String, scope: Node = null) -> bool:
	var search_root: Node = scope if scope != null else _ui.get_current_screen()
	var node: Node = _find_node(search_root, button_name)
	if node == null:
		_fail("botón no encontrado: %s" % button_name)
		return false
	if not (node is Button):
		_fail("nodo %s no es Button" % button_name)
		return false
	var button: Button = node as Button
	if button.disabled:
		_fail("botón deshabilitado: %s" % button_name)
		return false
	if button.pressed.get_connections().is_empty():
		_fail("botón sin conexión pressed: %s" % button_name)
		return false
	print("[R5_EFFECTS] press %s" % button_name)
	button.pressed.emit()
	await _settle(3)
	return true


func _check_screen(screen_id: String) -> void:
	var actual: String = _ui.get_current_screen_id()
	_check(actual == screen_id, "pantalla actual = %s (fue %s)" % [screen_id, actual])


func _write_metrics() -> void:
	var payload: Dictionary = {
		"phase": "R5",
		"scope": "Efectos estilo GK2: marcha de ejército N2, iconos de ejército N2, humo N3 + benchmark FPS",
		"generated_by": "tests/r5/r5_effects_test.gd",
		"timestamp_utc": Time.get_datetime_string_from_system(true) + "Z",
		"timestamp_local": Time.get_datetime_string_from_system(false),
		"viewport": [RESOLUTION.x, RESOLUTION.y],
		"engine": OS.get_version(),
		"metrics": _metrics,
		"passed": _passed,
		"failed": _failed,
		"captures": _captures.duplicate(),
	}
	var path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + "effects_metrics.json")
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload, "  ") + "\n")
		f.close()
	var log_path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + "effects_metrics.log")
	var lf: FileAccess = FileAccess.open(log_path, FileAccess.WRITE)
	if lf != null:
		var fps: Dictionary = _metrics.get("fps", {}) if typeof(_metrics.get("fps", {})) == TYPE_DICTIONARY else {}
		lf.store_line("R5 EFFECTS METRICS — %s" % str(payload.get("timestamp_utc", "")))
		lf.store_line("viewport=%dx%d engine=%s" % [RESOLUTION.x, RESOLUTION.y, str(payload.get("engine", ""))])
		var march: Dictionary = _metrics.get("march", {}) if typeof(_metrics.get("march", {})) == TYPE_DICTIONARY else {}
		lf.store_line("march_plan=%s" % JSON.stringify(march.get("plan", {})))
		lf.store_line("march_progress_at_capture=%.4f marker=%s" % [float(march.get("progress_at_capture", 0.0)), str(march.get("marker_pos", []))])
		var icons: Dictionary = _metrics.get("icons", {}) if typeof(_metrics.get("icons", {})) == TYPE_DICTIONARY else {}
		lf.store_line("icons_total=%d icons_armies=%d drawn=%d" % [int(icons.get("total", 0)), int(icons.get("armies", 0)), int(icons.get("drawn_by_map_view", 0))])
		var smoke: Dictionary = _metrics.get("smoke", {}) if typeof(_metrics.get("smoke", {})) == TYPE_DICTIONARY else {}
		lf.store_line("smoke_columns=%d smoke_puffs=%d smoke_tiles=%s" % [int(smoke.get("columns", 0)), int(smoke.get("puff_count", 0)), str(smoke.get("tiles", []))])
		lf.store_line("fps_without=%.3f fps_with=%.3f drop_pct=%.3f frame_ms_without=%.4f frame_ms_with=%.4f process_ms_without=%.4f process_ms_with=%.4f draw_calls_without=%.2f draw_calls_with=%.2f" % [
			float(fps.get("fps_without", 0.0)), float(fps.get("fps_with", 0.0)), float(fps.get("drop_pct", 0.0)),
			float(fps.get("frame_ms_without", 0.0)), float(fps.get("frame_ms_with", 0.0)),
			float(fps.get("process_ms_without", 0.0)), float(fps.get("process_ms_with", 0.0)),
			float(fps.get("draw_calls_without", 0.0)), float(fps.get("draw_calls_with", 0.0)),
		])
		lf.store_line("fps_pass=%s limit_pct=%.1f method=%s" % [str(fps.get("pass", false)), FPS_DROP_LIMIT_PCT, str(fps.get("method", ""))])
		var md: Dictionary = march.get("image_diff_vs_final", {}) if typeof(march.get("image_diff_vs_final", {})) == TYPE_DICTIONARY else {}
		var sd: Dictionary = smoke.get("image_diff_vs_no_smoke", {}) if typeof(smoke.get("image_diff_vs_no_smoke", {})) == TYPE_DICTIONARY else {}
		lf.store_line("image_diff_march_vs_final=%.5f (%d px) image_diff_smoke_vs_no_smoke=%.5f (%d px)" % [float(md.get("ratio", 0.0)), int(md.get("changed", 0)), float(sd.get("ratio", 0.0)), int(sd.get("changed", 0))])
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
			"file": fname,
			"description": str(_descriptions.get(fname, "")),
			"width": RESOLUTION.x,
			"height": RESOLUTION.y,
			"bytes": bytes.size(),
			"sha256": sha,
		})
		sums.append("%s  %s" % [sha, fname])
	entries.sort_custom(func(a: Variant, b: Variant) -> bool: return str((a as Dictionary).get("file", "")) < str((b as Dictionary).get("file", "")))
	sums.sort()
	var utc_now: String = Time.get_datetime_string_from_system(true) + "Z"
	var local_now: String = Time.get_datetime_string_from_system(false)
	var manifest: Dictionary = {
		"phase": "R5",
		"captured_by": "tests/r5/r5_effects_test.gd (SubViewport 1920x1080 del árbol real de escena y autoloads)",
		"campaign": "dos_coronas_1337 / france / seed 1337",
		"timestamp_utc": utc_now,
		"timestamp_local": local_now,
		"count": entries.size(),
		"screenshots": entries,
	}
	var manifest_path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + "capture_manifest.json")
	var mf: FileAccess = FileAccess.open(manifest_path, FileAccess.WRITE)
	if mf != null:
		mf.store_string(JSON.stringify(manifest, "  ") + "\n")
		mf.close()
	var sums_path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + "SHA256SUMS")
	var sf: FileAccess = FileAccess.open(sums_path, FileAccess.WRITE)
	if sf != null:
		sf.store_string("\n".join(sums) + "\n")
		sf.close()
	print("[R5_EFFECTS] manifest: %d captures; UTC=%s" % [entries.size(), utc_now])
