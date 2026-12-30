extends Node
## R7 §4 — UI smoke de la pantalla `population` en modo GUI (SubViewport
## 1920×1080, escena real `scenes/main.tscn` + autoloads reales, sin mocks).
##
## Uso (GUI, render real):
##   python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode gui \
##     --log docs/qa/evidence/r7/population_ui_smoke.log --timeout 540 \
##     --arg=res://tests/r7/r7_population_ui_smoke.tscn
##
## Recorre y captura (docs/qa/evidence/r7/population_*.png):
##  1) Mercado con el botón «Población» (PopulationButton) y sus nodos previos.
##  2) Pantalla Población: selector de región, 3 sliders, valores, vista previa
##     y botones; defaults por región (Normandía 100/0/0; Isla de Francia
##     0/0/100).
##  3) Mover sliders a 0/0/100 (100 % comercio) → aplicar → estado + producción
##     (seda 1, oro 9; sin grano).
##  4) Mover sliders a 100/0/0 (100 % agricultura) → aplicar → estado +
##     producción (grano 14, sal 1, lana 6, vino 4; oro 0), distinta de comercio.
##  5) Reparto mixto (normalización proporcional de los otros dos al mover uno),
##     restablecer defaults y aplicar sobre Isla de Francia (100 % agricultura:
##     grano 2, pescado 2, sal 1, lana 1, vino 2, oro 0).
##  6) Volver al mercado (BackButton) sin perder el botón y reentrar.
## Salida: PASS/FAIL, resumen, `population_ui_metrics.json`,
## `population_capture_manifest.json` y `population_SHA256SUMS`.

const RESOLUTION := Vector2i(1920, 1080)
const EVIDENCE_DIR := "res://docs/qa/evidence/r7/"
const MIN_CAPTURES: Array = [
	"population_01_mercado_boton.png",
	"population_02_inicial_normandia.png",
	"population_03_isla_de_francia_default.png",
	"population_04_borrador_comercio.png",
	"population_05_aplicado_comercio.png",
	"population_06_borrador_agricultura.png",
	"population_07_aplicado_agricultura.png",
	"population_08_borrador_mixto.png",
	"population_09_restablecido.png",
	"population_10_isla_de_francia_agricultura.png",
	"population_11_mercado_con_boton.png",
]

var _viewport: SubViewport
var _scene: Control
var _ui: UIManager
var _engine: TurnEngine
var _state: GameState
var _save: SaveManager
var _eco: EconomySystem
var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _captures: Array[String] = []
var _descriptions: Dictionary = {}
var _metrics: Dictionary = {}
var _default_norm: Dictionary = {}
var _commerce_norm: Dictionary = {}
var _agri_norm: Dictionary = {}


func _ready() -> void:
	await _run()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(EVIDENCE_DIR))
	_ui = get_node_or_null("/root/UI") as UIManager
	_engine = get_node_or_null("/root/Engine") as TurnEngine
	_state = get_node_or_null("/root/State") as GameState
	_save = get_node_or_null("/root/Save") as SaveManager
	_eco = get_node_or_null("/root/Economy") as EconomySystem
	if _ui == null or _engine == null or _state == null or _save == null or _eco == null:
		print("R7_POPULATION_UI_SMOKE_FAIL: autoloads ausentes")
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
	_log("R7 POPULATION UI SMOKE start; viewport=%s screen=%s" % [str(_viewport.get_texture().get_size()), _ui.get_current_screen_id()])

	_engine.start_new_game("france", 1337, "principiante")
	await _settle(4)
	_ui.enter_game()
	_check(_state.is_campaign and _state.player_faction == "france", "campaña Francia 1337 iniciada")
	_check(_ui.in_game, "UI en partida (HUD activo)")

	# =====================================================================
	# 1. Mercado: botón Población (nodos previos conservados)
	# =====================================================================
	_ui.go_to("market", {})
	await _settle(4)
	_check_screen("market")
	var market_button: Button = _find_node(_ui.get_current_screen(), "PopulationButton") as Button
	_check(market_button != null, "mercado: botón PopulationButton presente")
	_check(market_button != null and market_button.text == "Población", "mercado: botón etiquetado «Población»")
	_check(market_button != null and not market_button.disabled, "mercado: botón Población habilitado")
	_check(market_button != null and not market_button.pressed.get_connections().is_empty(), "mercado: botón Población conectado a pressed")
	_check(_find_node(_ui.get_current_screen(), "MarketFeedback") != null, "mercado: MarketFeedback conservado")
	_check(_find_node(_ui.get_current_screen(), "BackButton") != null, "mercado: BackButton conservado")
	_check(_find_node(_ui.get_current_screen(), "MarketBlockedPanel") != null, "mercado cerrado: MarketBlockedPanel conservado (sin cambios en la lógica R2)")
	_assert_in_viewport(market_button, "PopulationButton del mercado")
	await _capture("population_01_mercado_boton.png", "Mercado (cerrado en Q1) con el nuevo botón «Población» en la cabecera; se conservan MarketFeedback, MarketBlockedPanel y BackButton")

	await _press("PopulationButton")
	_check_screen("population")

	# =====================================================================
	# 2. Pantalla Población: estructura y defaults por región
	# =====================================================================
	await _check_population_structure()
	await _select_region("region_normandia")
	_check_eq(str(_ui.get_current_screen().call("get_selected_region_id")), "region_normandia", "selector: Normandía seleccionada")
	_check_eq(_find_node(_ui.get_current_screen(), "RegionTitle").get("text"), "Normandía", "RegionTitle muestra Normandía")
	var meta: String = str(_find_node(_ui.get_current_screen(), "RegionMeta").get("text"))
	_check(meta.contains("Oficio histórico: Agricultura"), "RegionMeta indica el oficio histórico (Agricultura)", meta)
	_check(meta.contains("población: 520.000 hab."), "RegionMeta muestra la población formateada (520.000 hab.)", meta)
	await _check_sliders([100, 0, 0], "Normandía por defecto (100/0/0)")
	await _check_slider_labels(["100 %", "0 %", "0 %"], "etiquetas de porcentaje de Normandía (100/0/0)")
	var before_text: String = str(_find_node(_ui.get_current_screen(), "PreviewBeforeLabel").get("text"))
	var after_text: String = str(_find_node(_ui.get_current_screen(), "PreviewAfterLabel").get("text"))
	_check(before_text.contains("Grano +14") and before_text.contains("Sal +1") and before_text.contains("Lana +6") and before_text.contains("Vino +4") and before_text.contains("oro +0"), "vista previa actual de Normandía: Grano +14, Sal +1, Lana +6, Vino +4, oro +0", before_text)
	_check(before_text == after_text, "sin cambios de borrador: producción actual == prevista", "before=%s after=%s" % [before_text, after_text])
	_check_eq(str(_find_node(_ui.get_current_screen(), "PreviewDeltaLabel").get("text")), "Sin cambios", "sin cambios: diferencia = «Sin cambios»")
	_default_norm = _eco.get_region_production("region_normandia").duplicate(true)
	_metrics["default_normandia"] = _default_norm.duplicate(true)
	await _capture("population_02_inicial_normandia.png", "Población · Normandía por defecto: sliders Agricultura 100 % / Artesanía 0 % / Comercio 0 %, vista previa antes=después (Grano +14, Sal +1, Lana +6, Vino +4, oro +0), resumen con default y reparto vigente")

	await _select_region("region_ile_de_france")
	_check_eq(str(_ui.get_current_screen().call("get_selected_region_id")), "region_ile_de_france", "selector: Isla de Francia seleccionada")
	await _check_sliders([0, 0, 100], "Isla de Francia por defecto (0/0/100)")
	await _check_slider_labels(["0 %", "0 %", "100 %"], "etiquetas de porcentaje de Isla de Francia (0/0/100)")
	var idf_before: String = str(_find_node(_ui.get_current_screen(), "PreviewBeforeLabel").get("text"))
	_check(idf_before.contains("Seda +2") and idf_before.contains("Especias +1") and idf_before.contains("oro +18"), "vista previa de Isla de Francia por defecto: Seda +2, Especias +1, oro +18", idf_before)
	await _capture("population_03_isla_de_francia_default.png", "Población · Isla de Francia por defecto (ciudad → comercio): 0 % / 0 % / 100 %, vista previa Seda +2, Especias +1, oro +18")

	# =====================================================================
	# 3. Normandía: 0/0/100 (100 % comercio) → aplicar
	# =====================================================================
	await _select_region("region_normandia")
	await _set_slider("PopTradeSlider", 100, "mover PopTradeSlider (Comercio) a 100")
	await _check_sliders([0, 0, 100], "tras mover Comercio a 100: sliders 0/0/100")
	await _check_slider_labels(["0 %", "0 %", "100 %"], "etiquetas tras 0/0/100")
	_check_eq(_ui.get_current_screen().call("get_draft_assignment"), {"agriculture": 0, "crafts": 0, "commerce": 100}, "borrador normalizado = 0/0/100 (suma 100)")
	var draft_sum: int = 0
	for a in ["agriculture", "crafts", "commerce"]:
		draft_sum += int((_ui.get_current_screen().call("get_draft_assignment") as Dictionary).get(a, 0))
	_check_eq(draft_sum, 100, "el borrador suma exactamente 100")
	var after_commerce: String = str(_find_node(_ui.get_current_screen(), "PreviewAfterLabel").get("text"))
	_check(after_commerce.contains("Seda +1") and after_commerce.contains("oro +9"), "vista previa prevista con 100 % comercio: Seda +1, oro +9", after_commerce)
	var delta_commerce: String = str(_find_node(_ui.get_current_screen(), "PreviewDeltaLabel").get("text"))
	_check(delta_commerce.contains("Grano -14") and delta_commerce.contains("Seda +1") and delta_commerce.contains("oro +9"), "diferencia prevista: Grano -14, Seda +1, oro +9", delta_commerce)
	_check(not _state.economy.has("population_assignments"), "antes de aplicar: el borrador NO ha escrito estado")
	await _capture("population_04_borrador_comercio.png", "Población · Normandía con borrador 0 % / 0 % / 100 % (100 % comercio): vista previa Seda +1, oro +9; diferencia Grano -14 … Seda +1, oro +9 (aún sin aplicar)")

	await _press("ApplyPopulationButton")
	_check_eq(str(_ui.get_current_screen().call("get_selected_region_id")), "region_normandia", "tras aplicar: seguimos en Normandía")
	var apply_result: Dictionary = _ui.get_current_screen().call("get_last_apply_result")
	_check(bool(apply_result.get("ok", false)), "apply: resultado ok")
	_check_eq(_state.economy.get("population_assignments", {}).get("region_normandia", {}), {"agriculture": 0, "crafts": 0, "commerce": 100}, "estado: population_assignments[region_normandia] = 0/0/100")
	_commerce_norm = _eco.get_region_production("region_normandia").duplicate(true)
	_metrics["commerce_normandia"] = _commerce_norm.duplicate(true)
	_check_eq(_commerce_norm, {"goods": {"seda": 1}, "gold": 9, "craft": "agriculture"}, "producción tras aplicar 100 % comercio: Seda +1, oro 9, sin grano")
	_check(_commerce_norm != _default_norm, "producción de Normandía cambia respecto al default (14 grano → 1 seda, 0 → 9 oro)")
	_check(str(_find_node(_ui.get_current_screen(), "PreviewBeforeLabel").get("text")).contains("Seda +1"), "tras aplicar, la vista previa «actual» ya muestra Seda +1")
	_check(str(_find_node(_ui.get_current_screen(), "PreviewDeltaLabel").get("text")) == "Sin cambios", "tras aplicar, la diferencia vuelve a «Sin cambios»")
	var current_label: String = str(_find_node(_ui.get_current_screen(), "SummaryCurrentLabel").get("text"))
	_check(current_label.contains("Comercio 100 %") and current_label.contains("suma 100 %"), "resumen: reparto vigente = Comercio 100 % (suma 100 %)", current_label)
	var feedback: Label = _find_node(_ui.get_current_screen(), "PopulationFeedback") as Label
	_check(feedback != null and feedback.visible and feedback.text.contains("Asignación aplicada a Normandía"), "feedback visible: «Asignación aplicada a Normandía…»", (feedback.text if feedback != null else "<sin feedback>"))
	await _capture("population_05_aplicado_comercio.png", "Población · Normandía tras Aplicar 100 % comercio: estado guardado, producción Seda +1 y oro 9, feedback «Asignación aplicada», resumen con reparto vigente Comercio 100 %")

	# =====================================================================
	# 4. Normandía: 100/0/0 (100 % agricultura) → aplicar
	# =====================================================================
	await _set_slider("PopAgriSlider", 100, "mover PopAgriSlider (Agricultura) a 100")
	await _check_sliders([100, 0, 0], "tras mover Agricultura a 100: sliders 100/0/0")
	await _check_slider_labels(["100 %", "0 %", "0 %"], "etiquetas tras 100/0/0")
	_check_eq(_ui.get_current_screen().call("get_draft_assignment"), {"agriculture": 100, "crafts": 0, "commerce": 0}, "borrador normalizado = 100/0/0 (suma 100)")
	var after_agri: String = str(_find_node(_ui.get_current_screen(), "PreviewAfterLabel").get("text"))
	_check(after_agri.contains("Grano +14") and after_agri.contains("oro +0"), "vista previa prevista con 100 % agricultura: Grano +14, oro +0", after_agri)
	var delta_agri: String = str(_find_node(_ui.get_current_screen(), "PreviewDeltaLabel").get("text"))
	_check(delta_agri.contains("Grano +14") and delta_agri.contains("Seda -1") and delta_agri.contains("oro -9"), "diferencia prevista: Grano +14, Seda -1, oro -9", delta_agri)
	await _capture("population_06_borrador_agricultura.png", "Población · Normandía con borrador 100 % / 0 % / 0 % (100 % agricultura): vista previa Grano +14, Sal +1, Lana +6, Vino +4, oro +0; diferencia Grano +14 … Seda -1, oro -9")

	await _press("ApplyPopulationButton")
	_check(bool((_ui.get_current_screen().call("get_last_apply_result") as Dictionary).get("ok", false)), "apply 100 % agricultura: resultado ok")
	_check_eq(_state.economy.get("population_assignments", {}).get("region_normandia", {}), {"agriculture": 100, "crafts": 0, "commerce": 0}, "estado: population_assignments[region_normandia] = 100/0/0")
	_agri_norm = _eco.get_region_production("region_normandia").duplicate(true)
	_metrics["agriculture_normandia"] = _agri_norm.duplicate(true)
	_check_eq(_agri_norm, {"goods": {"grano": 14, "sal": 1, "lana": 6, "vino": 4}, "gold": 0, "craft": "agriculture"}, "producción tras aplicar 100 % agricultura: Grano +14, Sal +1, Lana +6, Vino +4, oro 0")
	_check_eq(_agri_norm, _default_norm, "100 % agricultura en Normandía = producción por defecto (grano 14, oro 0)")
	_check(_agri_norm != _commerce_norm, "100 % agricultura vs 100 % comercio en Normandía: rendimientos medibles y distintos (grano 14/oro 0 vs seda 1/oro 9)")
	_check(int((_commerce_norm.get("goods", {}) as Dictionary).get("grano", 0)) == 0, "100 % comercio no produce grano")
	_check(int((_agri_norm.get("goods", {}) as Dictionary).get("seda", 0)) == 0, "100 % agricultura no produce seda")
	await _capture("population_07_aplicado_agricultura.png", "Población · Normandía tras Aplicar 100 % agricultura: estado 100/0/0, producción Grano +14, Sal +1, Lana +6, Vino +4, oro 0; feedback y resumen actualizados")

	# =====================================================================
	# 5. Normalización proporcional y restablecer
	# =====================================================================
	await _set_slider("PopAgriSlider", 50, "mover PopAgriSlider (Agricultura) a 50 partiendo de 100/0/0")
	_check_eq(_ui.get_current_screen().call("get_draft_assignment"), {"agriculture": 50, "crafts": 25, "commerce": 25}, "50 % agricultura desde 100/0/0: el resto (50) se reparte 25/25")
	await _check_sliders([50, 25, 25], "sliders tras 50 % agricultura: 50/25/25")
	await _check_slider_labels(["50 %", "25 %", "25 %"], "etiquetas tras 50 % agricultura")
	await _set_slider("PopCraftsSlider", 10, "mover PopCraftsSlider (Artesanía) a 10 partiendo de 50/25/25")
	# restante 90 entre agricultura (50) y comercio (25) → 60 / 30
	_check_eq(_ui.get_current_screen().call("get_draft_assignment"), {"agriculture": 60, "crafts": 10, "commerce": 30}, "10 % artesanía desde 50/25/25: resto 90 → Agricultura 60 / Comercio 30")
	await _check_sliders([60, 10, 30], "sliders tras 10 % artesanía: 60/10/30")
	await _check_slider_labels(["60 %", "10 %", "30 %"], "etiquetas tras 60/10/30")
	var draft_mixed: Dictionary = _ui.get_current_screen().call("get_draft_assignment")
	_check_eq(int(draft_mixed.get("agriculture", 0)) + int(draft_mixed.get("crafts", 0)) + int(draft_mixed.get("commerce", 0)), 100, "reparto mixto 60/10/30 suma 100")
	var mixed_after: String = str(_find_node(_ui.get_current_screen(), "PreviewAfterLabel").get("text"))
	_check(mixed_after.contains("Grano +9") and mixed_after.contains("Lana +4") and mixed_after.contains("oro +3"), "vista previa mixta 60/10/30: Grano +9, Lana +4, Vino +2, oro +3 (10 % artesanía y 30 % comercio redondean a 0 en bienes de base baja)", mixed_after)
	_check(mixed_after != after_agri, "vista previa mixta distinta de 100 % agricultura (Grano +9 y oro +3 vs Grano +14 y oro +0)", mixed_after)
	_check(not _state.economy.get("population_assignments", {}).has("region_normandia") or _state.economy["population_assignments"]["region_normandia"] == {"agriculture": 100, "crafts": 0, "commerce": 0}, "el borrador mixto no se ha aplicado: el estado sigue 100/0/0")
	await _capture("population_08_borrador_mixto.png", "Población · Normandía con borrador mixto 60 % / 10 % / 30 % (normalización proporcional al mover los sliders): vista previa de mezcla y diferencia; sin aplicar")

	await _press("ResetPopulationButton")
	_check_eq(_ui.get_current_screen().call("get_draft_assignment"), {"agriculture": 100, "crafts": 0, "commerce": 0}, "Restablecer devuelve el borrador al default de Normandía (100/0/0)")
	await _check_sliders([100, 0, 0], "sliders tras Restablecer: 100/0/0")
	_check_eq(str(_find_node(_ui.get_current_screen(), "PreviewDeltaLabel").get("text")), "Sin cambios", "tras Restablecer (default == vigente): diferencia «Sin cambios»")
	var reset_feedback: Label = _find_node(_ui.get_current_screen(), "PopulationFeedback") as Label
	_check(reset_feedback != null and reset_feedback.visible and reset_feedback.text.contains("Reparto restablecido"), "feedback de Restablecer visible")
	await _capture("population_09_restablecido.png", "Población · Normandía tras Restablecer: sliders 100/0/0 (default), vista previa = producción actual, feedback «Reparto restablecido…»")

	# =====================================================================
	# 6. Isla de Francia: 100 % agricultura (distinto por región) → aplicar y restaurar
	# =====================================================================
	await _select_region("region_ile_de_france")
	await _set_slider("PopAgriSlider", 100, "Isla de Francia: mover Agricultura a 100")
	await _check_sliders([100, 0, 0], "Isla de Francia: sliders 100/0/0")
	var idf_after_agri: String = str(_find_node(_ui.get_current_screen(), "PreviewAfterLabel").get("text"))
	_check(idf_after_agri.contains("Grano +2") and idf_after_agri.contains("Pescado +2") and idf_after_agri.contains("oro +0"), "Isla de Francia 100 % agricultura: Grano +2, Pescado +2, …, oro +0", idf_after_agri)
	await _press("ApplyPopulationButton")
	_check_eq(_state.economy.get("population_assignments", {}).get("region_ile_de_france", {}), {"agriculture": 100, "crafts": 0, "commerce": 0}, "estado: population_assignments[region_ile_de_france] = 100/0/0")
	var idf_agri: Dictionary = _eco.get_region_production("region_ile_de_france").duplicate(true)
	_metrics["agriculture_ile_de_france"] = idf_agri.duplicate(true)
	_check_eq(idf_agri, {"goods": {"grano": 2, "pescado": 2, "sal": 1, "lana": 1, "vino": 2}, "gold": 0, "craft": "commerce"}, "Isla de Francia 100 % agricultura: Grano +2, Pescado +2, Sal +1, Lana +1, Vino +2, oro 0")
	_check(idf_agri != _agri_norm, "100 % agricultura es distinto por región (Isla de Francia ≠ Normandía)")
	_check(_state.economy.get("population_assignments", {}).get("region_normandia", {}) == {"agriculture": 100, "crafts": 0, "commerce": 0}, "aplicar en Isla de Francia no altera el reparto de Normandía")
	await _capture("population_10_isla_de_francia_agricultura.png", "Población · Isla de Francia con 100 % agricultura aplicado: Grano +2, Pescado +2, Sal +1, Lana +1, Vino +2, oro 0 (distinto de Normandía); Normandía conserva su reparto")
	# Restaurar default de Isla de Francia con Restablecer + Aplicar
	await _press("ResetPopulationButton")
	_check_eq(_ui.get_current_screen().call("get_draft_assignment"), {"agriculture": 0, "crafts": 0, "commerce": 100}, "Restablecer en Isla de Francia → default 0/0/100")
	await _press("ApplyPopulationButton")
	_check_eq(_state.economy.get("population_assignments", {}).get("region_ile_de_france", {}), {"agriculture": 0, "crafts": 0, "commerce": 100}, "Isla de Francia restaurada a su default 0/0/100")
	_check_eq(_eco.get_region_production("region_ile_de_france").get("gold", -1), 18, "Isla de Francia restaurada vuelve a producir 18 de oro (comercio + mercado)")

	# =====================================================================
	# 7. Volver al mercado (BackButton) y reentrar
	# =====================================================================
	await _press("BackButton")
	_check_screen("market")
	_check(_find_node(_ui.get_current_screen(), "PopulationButton") != null, "de vuelta en el mercado: PopulationButton sigue presente")
	await _capture("population_11_mercado_con_boton.png", "Mercado tras volver desde Población (BackButton): el botón «Población» sigue accesible y el mercado conserva sus nodos")
	await _press("PopulationButton")
	_check_screen("population")
	var final_screen: Node = _ui.get_current_screen()
	await _select_region("region_normandia")
	await _check_sliders([100, 0, 0], "al reentrar, Normandía muestra su reparto persistido (100/0/0)")
	_check_eq(_state.economy.get("population_assignments", {}).get("region_normandia", {}), {"agriculture": 100, "crafts": 0, "commerce": 0}, "estado final persistido en state.economy")

	# =====================================================================
	# 8. Capturas mínimas, métricas y manifiestos
	# =====================================================================
	for required in MIN_CAPTURES:
		_check(_captures.has(required), "captura mínima generada: %s" % str(required))
	_check(final_screen != null, "pantalla final válida")
	_write_manifests()

	print("\n=== R7 POPULATION UI SMOKE SUMMARY ===")
	print("PASS=%d FAIL=%d CAPTURES=%d" % [_passed, _failed, _captures.size()])
	if _failed > 0:
		print("R7_POPULATION_UI_SMOKE_FAILURES:")
		for failure in _failures:
			print("  " + failure)
		print("R7_POPULATION_UI_SMOKE_FAILED")
		get_tree().quit(1)
	else:
		print("R7_POPULATION_UI_SMOKE_OK")
		get_tree().quit(0)


# ---------------------------------------------------------------------------
# Comprobaciones de la pantalla
# ---------------------------------------------------------------------------

func _check_population_structure() -> void:
	var screen: Node = _ui.get_current_screen()
	_check(screen != null, "pantalla population instanciada")
	if screen == null:
		return
	var selector: OptionButton = _find_node(screen, "RegionSelector") as OptionButton
	_check(selector != null, "RegionSelector (OptionButton) presente")
	_check(selector != null and selector.item_count == 6, "RegionSelector lista las 6 regiones propias de Francia", ("items=%d" % selector.item_count) if selector != null else "")
	var ids: Array = screen.call("get_region_ids")
	_check_eq(ids.size(), 6, "get_region_ids() devuelve 6 regiones propias")
	_check(ids.has("region_normandia") and ids.has("region_ile_de_france") and ids.has("region_borgona"), "las regiones propias incluyen Normandía, Isla de Francia y Borgoña")
	for node_name in ["PopAgriSlider", "PopCraftsSlider", "PopTradeSlider"]:
		var slider: Node = _find_node(screen, node_name)
		_check(slider != null and slider is HSlider, "%s (HSlider) presente" % node_name)
		if slider is HSlider:
			var hs: HSlider = slider as HSlider
			_check(hs.min_value == 0.0 and hs.max_value == 100.0 and hs.step == 1.0, "%s: rango 0–100 con paso 1" % node_name)
	_assert_in_viewport(_find_node(screen, "RegionSelector"), "RegionSelector")
	_assert_in_viewport(_find_node(screen, "PopAgriSlider"), "PopAgriSlider")
	_assert_in_viewport(_find_node(screen, "PopCraftsSlider"), "PopCraftsSlider")
	_assert_in_viewport(_find_node(screen, "PopTradeSlider"), "PopTradeSlider")
	_assert_in_viewport(_find_node(screen, "PreviewBeforeLabel"), "PreviewBeforeLabel")
	_assert_in_viewport(_find_node(screen, "PreviewAfterLabel"), "PreviewAfterLabel")
	_assert_in_viewport(_find_node(screen, "ApplyPopulationButton"), "ApplyPopulationButton")
	_assert_in_viewport(_find_node(screen, "BackButton"), "BackButton")
	for node_name in ["PopAgriValue", "PopCraftsValue", "PopTradeValue"]:
		_check(_find_node(screen, node_name) != null, "%s (etiqueta de porcentaje) presente" % node_name)
	for node_name in ["PreviewBeforeLabel", "PreviewAfterLabel", "PreviewDeltaLabel", "ApplyPopulationButton", "ResetPopulationButton", "BackButton", "PopulationFeedback", "SummaryDefaultsLabel", "SummaryCurrentLabel"]:
		_check(_find_node(screen, node_name) != null, "%s presente" % node_name)
	var apply_button: Button = _find_node(screen, "ApplyPopulationButton") as Button
	_check(apply_button != null and apply_button.text == "Aplicar asignación", "botón Aplicar con etiqueta «Aplicar asignación»")
	_check(apply_button != null and not apply_button.pressed.get_connections().is_empty(), "botón Aplicar conectado")
	var back_button: Button = _find_node(screen, "BackButton") as Button
	_check(back_button != null and not back_button.pressed.get_connections().is_empty(), "botón Volver al mercado conectado")
	_check(_find_node(screen, "PopulationHint") != null, "nota de ayuda de normalización/persistencia presente")


func _select_region(region_id: String) -> void:
	var screen: Node = _ui.get_current_screen()
	var ok: bool = bool(screen.call("select_region", region_id))
	_check(ok, "seleccionar región %s" % region_id)
	await _settle(3)


func _set_slider(node_name: String, value: int, label: String) -> void:
	var screen: Node = _ui.get_current_screen()
	var slider: HSlider = _find_node(screen, node_name) as HSlider
	if slider == null:
		_check(false, "%s: slider %s no encontrado" % [label, node_name])
		return
	_log("%s (%d → %d)" % [label, int(roundf(slider.value)), value])
	slider.value = float(value)
	await _settle(3)


func _check_sliders(expected: Array, label: String) -> void:
	var screen: Node = _ui.get_current_screen()
	var names: Array = ["agriculture", "crafts", "commerce"]
	var actual: Array = []
	for a in names:
		actual.append(int(screen.call("get_slider_value", str(a))))
	_check_eq(actual, expected, "sliders %s = %s" % [label, str(expected)])
	var s: Dictionary = screen.call("get_draft_assignment")
	var total: int = int(s.get("agriculture", 0)) + int(s.get("crafts", 0)) + int(s.get("commerce", 0))
	_check_eq(total, 100, "suma de porcentajes = 100 (%s)" % label)


func _check_slider_labels(expected: Array, label: String) -> void:
	var screen: Node = _ui.get_current_screen()
	var actual: Array = []
	for node_name in ["PopAgriValue", "PopCraftsValue", "PopTradeValue"]:
		var n: Label = _find_node(screen, node_name) as Label
		actual.append(n.text if n != null else "<ausente>")
	_check_eq(actual, expected, "etiquetas %s" % label)


# ---------------------------------------------------------------------------
# Helpers de captura / escena
# ---------------------------------------------------------------------------

func _settle(frames: int = 3) -> void:
	for i in range(frames):
		await get_tree().process_frame


func _log(message: String) -> void:
	print("[R7_POPULATION_UI] " + message)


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
	await _settle(3)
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
		"test": "r7_population_ui_smoke",
		"captured_by": "tests/r7/r7_population_ui_smoke.gd (SubViewport 1920×1080 del árbol real de escena y autoloads)",
		"campaign": "dos_coronas_1337 / france / seed 1337",
		"screen": "population (acceso desde market_screen.PopulationButton)",
		"timestamp_utc": utc_now,
		"timestamp_local": local_now,
		"count": entries.size(),
		"screenshots": entries,
	}
	var manifest_path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + "population_capture_manifest.json")
	var mf: FileAccess = FileAccess.open(manifest_path, FileAccess.WRITE)
	if mf != null:
		mf.store_string(JSON.stringify(manifest, "  ") + "\n")
		mf.close()
	var sums_path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + "population_SHA256SUMS")
	var sf: FileAccess = FileAccess.open(sums_path, FileAccess.WRITE)
	if sf != null:
		sf.store_string("\n".join(sums) + "\n")
		sf.close()
	_metrics["phase"] = "R7"
	_metrics["test"] = "r7_population_ui_smoke"
	_metrics["assertions"] = {"pass": _passed, "fail": _failed, "total": _passed + _failed}
	_metrics["captures"] = entries.size()
	_metrics["capture_files"] = _captures.duplicate()
	_metrics["ok"] = _failed == 0
	_metrics["timestamp_utc"] = utc_now
	_metrics["timestamp_local"] = local_now
	var metrics_path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + "population_ui_metrics.json")
	var pf: FileAccess = FileAccess.open(metrics_path, FileAccess.WRITE)
	if pf != null:
		pf.store_string(JSON.stringify(_metrics, "  ") + "\n")
		pf.close()
	print("[R7_POPULATION_UI] manifest: %d captures; UTC=%s" % [entries.size(), utc_now])
