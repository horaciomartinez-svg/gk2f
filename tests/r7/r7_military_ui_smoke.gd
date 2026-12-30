extends Node
## R7 §5–§7 — UI smoke militar en modo GUI (SubViewport 1920×1080, escena real
## `scenes/main.tscn` + autoloads reales, sin mocks de pantalla).
##
## Uso (GUI, render real):
##   python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode gui \
##     --log docs/qa/evidence/r7/military_ui_smoke.log --timeout 540 \
##     '--arg=res://tests/r7/r7_military_ui_smoke.tscn'
##
## Recorre y captura (docs/qa/evidence/r7/military_*.png):
##   - Ejércitos iniciales: army_home_france en Île-de-France con 3 batallones
##     de 200 (600/600 soldados), línea «tipo · N/200 · moral · estado»,
##     sprites del pack, resumen TUS FUERZAS.
##   - Entrenar: 40 oro + 1 PG → entrenamiento 50→58, moral 70→76 (+3,2 %).
##   - Armería: sin flechas (×0,5) → compra +20 flechas/25 oro.
##   - Reclutar: sprites + conteos por tipo + plazas 0/4; reclutar 4 en
##     Normandía; 5.º rechazado (botón deshabilitado + recruit_limit API).
##   - Ejércitos tras reclutar: TUS FUERZAS 7 batallones · 1400 soldados.
## Salida: PASS/FAIL, resumen, `military_capture_manifest.json` y
## `military_SHA256SUMS` en docs/qa/evidence/r7/.

const RESOLUTION := Vector2i(1920, 1080)
const EVIDENCE_DIR := "res://docs/qa/evidence/r7/"
const HOME_ARMY := "army_home_france"
const HOME_REGION := "region_ile_de_france"
const NORMANDIA := "region_normandia"
const MIN_CAPTURES: Array = [
	"military_ejercitos_iniciales.png",
	"military_entrenar.png",
	"military_armeria_sin_flechas.png",
	"military_armeria.png",
	"military_reclutar_antes.png",
	"military_reclutar_4.png",
	"military_reclutar_limite.png",
	"military_ejercitos_con_reclutas.png",
]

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
		print("GK2F_R7_MILITARY_UI_SMOKE_FAIL: autoloads ausentes")
		get_tree().quit(1)
		return
	_save.clear_all_saves()
	_viewport = SubViewport.new()
	_viewport.size = RESOLUTION
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_viewport.disable_3d = true
	add_child(_viewport)
	_ui.intro_enabled = false
	var scene_resource: PackedScene = load("res://scenes/main.tscn")
	_scene = scene_resource.instantiate() as Control
	_viewport.add_child(_scene)
	await _settle(4)
	_log("R7 MILITARY UI SMOKE start; viewport=%s screen=%s" % [str(_viewport.get_texture().get_size()), _ui.get_current_screen_id()])

	# Campaña Francia 1337 (misma semilla que los smokes R4/R5/R6).
	_engine.start_new_game("france", 1337, "principiante")
	await _settle(4)
	_ui.enter_game()
	_check(_state.is_campaign and _state.player_faction == "france", "campaña Francia 1337 iniciada")
	_check(_ui.in_game, "UI en partida (HUD activo)")

	# =====================================================================
	# 1. Ejércitos iniciales: army_home_france en la capital, 3 × 200 = 600
	# =====================================================================
	var capital: String = str(_state.get_faction("france").get("capital", ""))
	_check_eq(capital, HOME_REGION, "capital de Francia = region_ile_de_france")
	var armies: Array = _mil.get_armies("france")
	_check_eq(armies.size(), 1, "nueva partida: 1 ejército inicial de Francia")
	var home: Dictionary = _mil.get_army(HOME_ARMY)
	_check(not home.is_empty() and str(home.get("region", "")) == capital, "army_home_france en la región capital")
	_check_eq((home.get("units", []) as Array).size(), 3, "ejército inicial: 3 batallones")

	_ui.go_to("armies")
	await _settle(5)
	_check_screen("armies")
	var entry: Node = _find_node(_ui.get_current_screen(), "ArmyEntry_" + HOME_ARMY)
	_check(entry != null, "ArmyEntry_army_home_france presente")
	_check_text_contains("ArmyLine_" + HOME_ARMY, "3 batallones", "línea del ejército: 3 batallones")
	_check_text_contains("ArmyLine_" + HOME_ARMY, "600/600 soldados", "línea del ejército: 600/600 soldados (3 × 200)")
	# Poder del ejército inicial en ciudad: milicias 4×0,85×2 + ballesteros 8×0,85×1,10 = 14,28 × Mando 1,096 = 15,65.
	_check_text_contains("ArmyLine_" + HOME_ARMY, "poder 15.65", "línea del ejército: poder 15.65 (ciudad, Mando 74)")
	_check_text_contains("BattalionLine_army_home_france_0", "Milicia de lanza · 200/200 · moral 70 · listo", "batallón 0: «Milicia de lanza · 200/200 · moral 70 · listo»")
	_check_text_contains("BattalionLine_army_home_france_1", "Milicia de lanza · 200/200 · moral 70 · listo", "batallón 1: «Milicia de lanza · 200/200 · moral 70 · listo»")
	_check_text_contains("BattalionLine_army_home_france_2", "Ballesteros · 200/200 · moral 70 · listo", "batallón 2: «Ballesteros · 200/200 · moral 70 · listo»")
	_check_text_contains("BattalionStats_army_home_france_0", "Entrenamiento 50 (base 50)", "stats batallón 0: entrenamiento 50 (base 50)")
	_check_text_contains("BattalionStats_army_home_france_0", "+0.0 %", "stats batallón 0: bonus inicial +0.0 %")
	_check_text_contains("BattalionStats_army_home_france_2", "flechas 40/100", "stats batallón 2: flechas 40/100")
	# sprites del pack visibles junto a los batallones
	var sprite_militia: TextureRect = _find_node(entry, "UnitSprite_militia_spearman") as TextureRect
	var sprite_crossbow: TextureRect = _find_node(entry, "UnitSprite_crossbowmen") as TextureRect
	_check(sprite_militia != null and sprite_militia.texture != null and sprite_militia.texture.get_width() > 0, "sprite de milicia visible en la fila de batallón (textura real)")
	_check(sprite_crossbow != null and sprite_crossbow.texture != null and sprite_crossbow.texture.get_width() > 0, "sprite de ballesteros visible en la fila de batallón (textura real)")
	_check(sprite_militia != null and sprite_militia.is_visible_in_tree() and sprite_militia.get_global_rect().size.x >= 40.0, "sprite de milicia visible en viewport (≥ 40 px)")
	# resumen TUS FUERZAS (conteo real)
	_check_text_contains("ForceSummaryLabel", "3 batallones · 600 soldados", "TUS FUERZAS: 3 batallones · 600 soldados")
	_check(_find_node(_ui.get_current_screen(), "ForceChip_militia_spearman") != null, "TUS FUERZAS: chip de milicia presente")
	_check(_find_node(_ui.get_current_screen(), "ForceChip_crossbowmen") != null, "TUS FUERZAS: chip de ballesteros presente")
	# botones de entrenamiento/armería
	var train_btn: Button = _find_node(_ui.get_current_screen(), "TrainUnit_army_home_france_0") as Button
	var buy_btn: Button = _find_node(_ui.get_current_screen(), "BuyAmmo_army_home_france_2") as Button
	_check(train_btn != null and not train_btn.disabled and train_btn.text == "Entrenar · 40 oro + 1 PG", "botón Entrenar visible: «Entrenar · 40 oro + 1 PG»")
	_check(buy_btn != null and not buy_btn.disabled and buy_btn.text == "Flechas +20 · 25 oro", "botón Armería visible: «Flechas +20 · 25 oro»")
	_assert_in_viewport(_find_node(_ui.get_current_screen(), "ArmyEntry_" + HOME_ARMY), "ArmyEntry_army_home_france")
	await _capture("military_ejercitos_iniciales.png", "Ejércitos iniciales (R7 §5): army_home_france en Île-de-France con 3 batallones de 200 (600/600 soldados), cada uno «tipo · 200/200 · moral 70 · listo» con sprite del pack; TUS FUERZAS 3 batallones · 600 soldados; botones Entrenar (40 oro + 1 PG) y Flechas +20 (25 oro)")

	# =====================================================================
	# 2. Entrenamiento: 40 oro + 1 PG → +8 entrenamiento, +6 moral
	# =====================================================================
	var gold_before: int = _state.treasury
	var pg_before: int = _engine.get_pg_remaining()
	await _press("TrainUnit_army_home_france_0")
	_check_screen("armies")
	var feedback: Label = _find_node(_ui.get_current_screen(), "ArmiesFeedback") as Label
	_check(feedback != null and feedback.visible, "entrenar: feedback visible")
	_check(feedback != null and feedback.text.contains("entrenamiento 50→58") and feedback.text.contains("moral 70→76"), "entrenar: feedback con entrenamiento 50→58 y moral 70→76")
	_check(feedback != null and feedback.text.contains("+3.2 %") and feedback.text.contains("40 oro + 1 PG"), "entrenar: feedback con bonus +3.2 % y coste 40 oro + 1 PG")
	_check_eq(_state.treasury, gold_before - 40, "entrenar: tesoro −40 oro (8000→7960)")
	_check_eq(_engine.get_pg_remaining(), pg_before - 1, "entrenar: 1 PG gastado (38→37)")
	_check_eq(int(_mil._army_ref(HOME_ARMY)["units"][0]["training"]), 58, "estado: training 58")
	_check_eq(int(_mil._army_ref(HOME_ARMY)["units"][0]["morale"]), 76, "estado: moral 76")
	_check_text_contains("BattalionLine_army_home_france_0", "moral 76", "fila del batallón: moral 76 tras entrenar")
	_check_text_contains("BattalionStats_army_home_france_0", "Entrenamiento 58 (base 50)", "stats: Entrenamiento 58 (base 50)")
	_check_text_contains("BattalionStats_army_home_france_0", "+3.2 %", "stats: bonus de poder/daño +3.2 %")
	var train_btn2: Button = _find_node(_ui.get_current_screen(), "TrainUnit_army_home_france_0") as Button
	_check(train_btn2 != null and train_btn2.disabled and train_btn2.text == "Entrenado este trimestre", "botón Entrenar deshabilitado: «Entrenado este trimestre»")
	_check_text_contains("ArmyLine_" + HOME_ARMY, "600/600 soldados", "poder del ejército actualizado sin alterar soldados (600/600)")
	await _capture("military_entrenar.png", "Entrenar (R7 §7): milicia 0 de army_home_france entrenada — feedback «entrenamiento 50→58, moral 70→76 (bonus +0.0 % → +3.2 %). Coste: 40 oro + 1 PG», tesoro 7960 y PG 37; batallón «Milicia de lanza · 200/200 · moral 76 · listo»; botón Entrenar deshabilitado este trimestre")

	# =====================================================================
	# 3. Armería: sin flechas ×0,5 → comprar +20 por 25 oro
	# =====================================================================
	_mil._army_ref(HOME_ARMY)["units"][2]["ammo"] = 0
	_ui.go_to("armies")
	await _settle(5)
	_check_screen("armies")
	_check_text_contains("BattalionLine_army_home_france_2", "Ballesteros · 200/200 · moral 70 · sin flechas", "sin flechas: batallón «Ballesteros · 200/200 · moral 70 · sin flechas»")
	_check_text_contains("BattalionStats_army_home_france_2", "flechas 0/100", "sin flechas: stats flechas 0/100")
	_check_text_contains("BattalionStats_army_home_france_2", "(×0,5)", "sin flechas: stats indican penalización (×0,5)")
	var buy_btn0: Button = _find_node(_ui.get_current_screen(), "BuyAmmo_army_home_france_2") as Button
	_check(buy_btn0 != null and not buy_btn0.disabled, "sin flechas: botón Armería habilitado")
	await _capture("military_armeria_sin_flechas.png", "Armería (R7 §7) — ballesteros de army_home_france sin flechas (0/100): estado «sin flechas» y bonus «(×0,5)» visibles; el botón «Flechas +20 · 25 oro» permite reponer")
	var gold_ammo: int = _state.treasury
	await _press("BuyAmmo_army_home_france_2")
	_check_screen("armies")
	var fb_ammo: Label = _find_node(_ui.get_current_screen(), "ArmiesFeedback") as Label
	_check(fb_ammo != null and fb_ammo.visible and fb_ammo.text.contains("flechas 0→20/100") and fb_ammo.text.contains("25 oro"), "armería: feedback «flechas 0→20/100 por 25 oro»")
	_check_eq(_state.treasury, gold_ammo - 25, "armería: tesoro −25 oro")
	_check_eq(int(_mil._army_ref(HOME_ARMY)["units"][2]["ammo"]), 20, "estado: ammo 20")
	_check_text_contains("BattalionLine_army_home_france_2", "Ballesteros · 200/200 · moral 70 · listo", "tras comprar: batallón vuelve a «listo»")
	_check_text_contains("BattalionStats_army_home_france_2", "flechas 20/100", "tras comprar: stats flechas 20/100")
	await _capture("military_armeria.png", "Armería (R7 §7): compradas +20 flechas al ballesteros (0→20/100) por 25 oro; el batallón vuelve a estado «listo» y desaparece la penalización ×0,5; tesoro 7935")

	# =====================================================================
	# 4. Reclutar: sprites + conteos por tipo + plazas 0/4
	# =====================================================================
	_ui.go_to("recruit", {"region": NORMANDIA, "unit": "militia_spearman", "qty": 4})
	await _settle(5)
	_check_screen("recruit")
	_check_text_contains("RecruitRegionLine", "reclutados 0/4 este trimestre (quedan 4)", "reclutar: línea de región «reclutados 0/4 este trimestre (quedan 4)»")
	_check_text_contains("RecruitCostLine", "plazas 0/4 (quedan 4)", "reclutar: coste «plazas 0/4 (quedan 4)»")
	_check_text_contains("RecruitUnitCount_militia_spearman", "Tienes 2 batallones de este tipo (2 en ejércitos · 0 en guarniciones)", "conteo milicia: «Tienes 2 batallones (2 en ejércitos · 0 en guarniciones)»")
	_check_text_contains("RecruitUnitCount_militia_spearman", "puedes reclutar 4 más en esta provincia/trimestre", "conteo milicia: «puedes reclutar 4 más en esta provincia/trimestre»")
	_check_text_contains("RecruitUnitCount_crossbowmen", "Tienes 1 batallones de este tipo (1 en ejércitos · 0 en guarniciones)", "conteo ballesteros: 1 batallón")
	_check_text_contains("RecruitUnitStats_militia_spearman", "Miembros 200/200", "stats de unidad: Miembros 200/200 (no salud en %)")
	var r_row: Node = _find_node(_ui.get_current_screen(), "RecruitUnitRow_militia_spearman")
	var r_row2: Node = _find_node(_ui.get_current_screen(), "RecruitUnitRow_crossbowmen")
	var r_sprite: TextureRect = _find_node(r_row, "UnitSprite_militia_spearman") as TextureRect
	var r_sprite2: TextureRect = _find_node(r_row2, "UnitSprite_crossbowmen") as TextureRect
	_check(r_sprite != null and r_sprite.texture != null and r_sprite.is_visible_in_tree(), "reclutar: sprite de milicia visible en la lista (textura real)")
	_check(r_sprite2 != null and r_sprite2.texture != null and r_sprite2.is_visible_in_tree(), "reclutar: sprite de ballesteros visible en la lista (textura real)")
	var sel_sprite: TextureRect = _find_node(_ui.get_current_screen(), "UnitSprite_militia_spearman") as TextureRect
	_check(_find_node(_ui.get_current_screen(), "RecruitSelectedUnit") != null, "reclutar: ficha de unidad seleccionada presente")
	_check(sel_sprite != null, "reclutar: sprite del pack presente en la pantalla")
	_assert_in_viewport(_find_node(_ui.get_current_screen(), "RecruitButton"), "RecruitButton")
	await _capture("military_reclutar_antes.png", "Reclutar tropas (R7 §6) antes de reclutar: sprites del pack en cada fila, conteo real (Milicia: 2 batallones, 2 en ejércitos · Ballesteros: 1), «puedes reclutar 4 más en esta provincia/trimestre», coste 4 × 45 = 180 oro y plazas 0/4; Miembros 200/200")

	await _press("RecruitButton")
	_check_screen("recruit")
	var fb_rec: Label = _find_node(_ui.get_current_screen(), "RecruitFeedback") as Label
	_check(fb_rec != null and fb_rec.visible and fb_rec.text.contains("Reclutadas 4 × Milicia de lanza en Normandía por 180 oro"), "reclutar 4: feedback «Reclutadas 4 × Milicia de lanza en Normandía por 180 oro…»")
	_check(fb_rec != null and fb_rec.text.contains("Quedan 0 plazas en Normandía"), "reclutar 4: feedback «Quedan 0 plazas en Normandía este trimestre»")
	_check_text_contains("RecruitRegionLine", "reclutados 4/4 este trimestre (quedan 0)", "reclutar 4: línea de región «reclutados 4/4 (quedan 0)»")
	_check_text_contains("RecruitCostLine", "plazas 4/4 (quedan 0)", "reclutar 4: coste «plazas 4/4 (quedan 0)»")
	_check_text_contains("RecruitUnitCount_militia_spearman", "Tienes 6 batallones de este tipo (2 en ejércitos · 4 en guarniciones)", "reclutar 4: conteo milicia 6 (2 ejércitos + 4 guarniciones)")
	_check_text_contains("RecruitUnitCount_militia_spearman", "puedes reclutar 0 más en esta provincia/trimestre", "reclutar 4: «puedes reclutar 0 más»")
	_check_eq(_mil.get_recruit_used("france", NORMANDIA), 4, "estado: contador de Normandía = 4/4")
	_check_eq(_mil.get_garrison_count("france", NORMANDIA), 4, "estado: guarnición de Normandía = 4 batallones")
	_check_eq(_state.treasury, 7935 - 180, "estado: tesoro 7935→7755 tras reclutar 4 (180 oro)")
	_check_text_contains("RecruitGarrisonLabel_0", "Milicia de lanza · 200/200 · moral 70", "guarnición: entrada con 200/200 soldados y moral 70")
	await _capture("military_reclutar_4.png", "Reclutar (R7 §6): reclutados 4 batallones de milicia en Normandía el mismo trimestre — feedback «Reclutadas 4 × Milicia de lanza en Normandía por 180 oro… Quedan 0 plazas», contador 4/4, guarnición con 4 batallones «Milicia de lanza · 200/200 · moral 70» y conteo total 6 (2 ejércitos + 4 guarniciones)")

	# 5.º rechazado: botón deshabilitado en UI y mensaje claro en API
	var rec_btn: Button = _find_node(_ui.get_current_screen(), "RecruitButton") as Button
	_check(rec_btn != null and rec_btn.disabled and rec_btn.text == "Límite alcanzado este trimestre (4/4)", "límite: botón deshabilitado con «Límite alcanzado este trimestre (4/4)»")
	_check(rec_btn != null and not rec_btn.pressed.get_connections().is_empty(), "límite: el botón conserva su conexión pero está deshabilitado")
	var gold_lim: int = _state.treasury
	var pg_lim: int = _engine.get_pg_remaining()
	var r5: Dictionary = _mil.recruit("france", NORMANDIA, "militia_spearman", 1)
	_check_eq(str(r5.get("reason", "")), "recruit_limit", "API: 5.º batallón en Normandía/trimestre → recruit_limit")
	_check(_mil.error_text("recruit_limit").contains("4 batallones") and _mil.error_text("recruit_limit").contains("trimestre"), "API: mensaje claro «Límite de reclutamiento alcanzado: 4 batallones por provincia y trimestre…»")
	_check_eq(_state.treasury, gold_lim, "API: rechazo recruit_limit no gasta oro (7755)")
	_check_eq(_engine.get_pg_remaining(), pg_lim, "API: rechazo recruit_limit no gasta PG")
	_check_eq(_mil.get_garrison_count("france", NORMANDIA), 4, "API: la guarnición sigue con 4 batallones")
	await _capture("military_reclutar_limite.png", "Reclutar (R7 §6) — límite alcanzado: botón «Límite alcanzado este trimestre (4/4)» deshabilitado; el 5.º batallón en Normandía se rechaza por API con recruit_limit sin gastar oro ni PG (tesoro 7755, guarnición 4)")

	# Otra provincia conserva sus 4 plazas (el contador es por provincia).
	_ui.go_to("recruit", {"region": "region_bretana", "unit": "crossbowmen", "qty": 1})
	await _settle(5)
	_check_screen("recruit")
	_check_text_contains("RecruitRegionLine", "reclutados 0/4 este trimestre (quedan 4)", "otra provincia: Bretaña conserva 4 plazas (0/4)")
	_check_text_contains("RecruitUnitCount_crossbowmen", "puedes reclutar 4 más en esta provincia/trimestre", "otra provincia: ballesteros muestran 4 plazas disponibles en Bretaña")

	# =====================================================================
	# 5. Ejércitos tras reclutar: TUS FUERZAS 7 batallones · 1400 soldados
	# =====================================================================
	_ui.go_to("armies")
	await _settle(5)
	_check_screen("armies")
	_check_text_contains("ForceSummaryLabel", "7 batallones · 1400 soldados", "tras reclutar: TUS FUERZAS 7 batallones · 1400 soldados (3 iniciales + 4 en guarnición)")
	_check_text_contains("ForceCount_militia_spearman", "×6", "tras reclutar: chip milicia ×6")
	_check(_find_node(_ui.get_current_screen(), "GarrisonRow_" + NORMANDIA) != null, "tras reclutar: guarnición de Normandía listada")
	var g_row: Node = _find_node(_ui.get_current_screen(), "GarrisonRow_" + NORMANDIA)
	var g_sprite: TextureRect = _find_node(g_row, "UnitSprite_militia_spearman") as TextureRect
	_check(g_sprite != null and g_sprite.texture != null, "tras reclutar: sprite de milicia en la guarnición de Normandía")
	_check(_find_node(_ui.get_current_screen(), "FormArmy_" + NORMANDIA) != null, "tras reclutar: botón Formar ejército (Normandía) presente")
	await _capture("military_ejercitos_con_reclutas.png", "Ejércitos tras reclutar (R7 §5–§6): TUS FUERZAS 7 batallones · 1400 soldados (3 iniciales + 4 reclutados en guarnición); chip Milicia ×6 y Ballesteros ×1; guarnición de Normandía con sprites y botón Formar ejército")

	# =====================================================================
	# Cierre: capturas mínimas, manifiesto y SHA256SUMS
	# =====================================================================
	for fname_v in MIN_CAPTURES:
		var fname: String = str(fname_v)
		_check(_captures.has(fname) and _real_file(ProjectSettings.globalize_path(EVIDENCE_DIR + fname)), "captura mínima presente: %s" % fname)
	_write_manifests()
	for fname2 in _captures:
		var path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + str(fname2))
		_check(_real_file(path) and FileAccess.get_file_as_bytes(path).size() > 10000, "captura con contenido real: %s" % str(fname2))

	print("\n=== R7 MILITARY UI SMOKE SUMMARY ===")
	print("PASS=%d FAIL=%d CAPTURES=%d" % [_passed, _failed, _captures.size()])
	if _failed > 0:
		print("R7_MILITARY_UI_SMOKE_FAILURES:")
		for f in _failures:
			print("  " + f)
		print("GK2F_R7_MILITARY_UI_SMOKE_FAILED")
		get_tree().quit(1)
	else:
		print("GK2F_R7_MILITARY_UI_SMOKE_OK captures=%d" % _captures.size())
		get_tree().quit(0)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _settle(frames: int = 3) -> void:
	for i in range(frames):
		await get_tree().process_frame


func _log(message: String) -> void:
	print("[R7_MILITARY_UI] " + message)


func _real_file(path: String) -> bool:
	return path != "" and FileAccess.file_exists(path)


func _check(condition: bool, name: String, detail: String = "") -> void:
	if condition:
		_passed += 1
		print("  PASS: " + name)
	else:
		_failed += 1
		var line: String = name + ((" — " + detail) if detail != "" else "")
		_failures.append(line)
		print("  FAIL: " + line)


func _check_eq(actual: Variant, expected: Variant, name: String) -> void:
	_check(actual == expected, name, "esperado=%s actual=%s" % [str(expected), str(actual)])


func _check_screen(screen_id: String) -> void:
	_check(_ui.get_current_screen_id() == screen_id, "pantalla actual = %s (fue %s)" % [screen_id, _ui.get_current_screen_id()])


func _check_text_contains(node_name: String, needle: String, message: String) -> void:
	var node: Label = _find_node(_ui.get_current_screen(), node_name) as Label
	_check(node != null and node.text.contains(needle), message, ("nodo=%s texto=%s" % [str(node != null), (node.text if node != null else "<ausente>")]))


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
	_log("press " + button_name)
	button.pressed.emit()
	await _settle(4)
	return true


func _assert_in_viewport(node: Node, label: String) -> void:
	if node == null or not (node is Control):
		_check(false, "viewport: nodo %s ausente" % label)
		return
	var c: Control = node as Control
	var in_tree_visible: bool = c.is_visible_in_tree()
	var rect: Rect2 = c.get_global_rect()
	var inside: bool = rect.position.x >= -1.0 and rect.position.y >= -1.0 and rect.end.x <= float(RESOLUTION.x) + 1.0 and rect.end.y <= float(RESOLUTION.y) + 1.0
	_check(in_tree_visible and inside and rect.size.x > 4.0 and rect.size.y > 4.0, "viewport: %s visible y dentro de 1920×1080 (rect=%s%s)" % [label, str(rect), "" if in_tree_visible else ", oculto"])


func _capture(filename: String, description: String) -> void:
	await _settle(3)
	await RenderingServer.frame_post_draw
	var image: Image = _viewport.get_texture().get_image()
	if image == null:
		_check(false, "captura %s sin imagen" % filename)
		return
	if image.get_width() != RESOLUTION.x or image.get_height() != RESOLUTION.y:
		_check(false, "captura %s con tamaño %dx%d (se exige 1920×1080)" % [filename, image.get_width(), image.get_height()])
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


func _write_manifests() -> void:
	var entries: Array = []
	var sums: Array = []
	for fname_value in _captures:
		var fname: String = str(fname_value)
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
		"phase": "R7",
		"test": "r7_military_ui_smoke",
		"captured_by": "tests/r7/r7_military_ui_smoke.gd (SubViewport 1920×1080 del árbol real de escena y autoloads)",
		"campaign": "dos_coronas_1337 / france / seed 1337",
		"timestamp_utc": utc_now,
		"timestamp_local": local_now,
		"count": entries.size(),
		"screenshots": entries,
	}
	var manifest_path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + "military_capture_manifest.json")
	var mf: FileAccess = FileAccess.open(manifest_path, FileAccess.WRITE)
	if mf != null:
		mf.store_string(JSON.stringify(manifest, "  ") + "\n")
		mf.close()
	var sums_path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + "military_SHA256SUMS")
	var sf: FileAccess = FileAccess.open(sums_path, FileAccess.WRITE)
	if sf != null:
		sf.store_string("\n".join(sums) + "\n")
		sf.close()
	print("[R7_MILITARY_UI] manifest: %d captures; UTC=%s" % [entries.size(), utc_now])
