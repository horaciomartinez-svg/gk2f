extends Node
## UI smoke R4 — recorrido real de la UI (Familia, Diplomacia, Gobernadores y
## comandantes, mapa con tratados/apoyo, herencia y boletín) con capturas
## 1920×1080 en docs/qa/evidence/r4/.
## Uso: Godot --path . --resolution 640x360 --position 40,40 res://tests/ui_smoke_r4.tscn

const RESOLUTION := Vector2i(1920, 1080)
const EVIDENCE_DIR := "res://docs/qa/evidence/r4/"
const MIN_CAPTURES: Array = [
	"r4_mapa_campana_1337.png",
	"r4_consejo_familia.png",
	"r4_consejo_diplomacia.png",
	"r4_familia_arbol.png",
	"r4_familia_matrimonio.png",
	"r4_matrimonio_aceptado.png",
	"r4_matrimonio_rechazado.png",
	"r4_familia_educar.png",
	"r4_diplomacia_resumen.png",
	"r4_diplomacia_alianza.png",
	"r4_diplomacia_tributo.png",
	"r4_diplomacia_vasallaje.png",
	"r4_diplomacia_soborno.png",
	"r4_diplomacia_paz.png",
	"r4_paz_rota.png",
	"r4_gobernadores.png",
	"r4_comandantes.png",
	"r4_herencia_mapa.png",
	"r4_boletin_apoyo.png",
	"r4_ayuda_familia.png",
	"r4_ayuda_diplomacia.png",
	"r4_consejo_muestra_r1.png",
	"r4_tratados_mapa.png",
]

var _viewport: SubViewport
var _scene: Control
var _ui: UIManager
var _engine: TurnEngine
var _state: GameState
var _save: SaveManager
var _eco: EconomySystem
var _mil: MilitarySystem
var _fam: FamilySystem
var _dip: DiplomacySystem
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
	_eco = get_node_or_null("/root/Economy") as EconomySystem
	_mil = get_node_or_null("/root/Military") as MilitarySystem
	_fam = get_node_or_null("/root/Family") as FamilySystem
	_dip = get_node_or_null("/root/Diplomacy") as DiplomacySystem
	if _ui == null or _engine == null or _state == null or _save == null or _eco == null or _mil == null or _fam == null or _dip == null:
		print("GK2F_R4_UI_SMOKE_FAIL: autoloads ausentes")
		get_tree().quit(1)
		return
	_save.clear_all_saves()
	_viewport = SubViewport.new()
	_viewport.size = RESOLUTION
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_viewport.disable_3d = true
	add_child(_viewport)
	# R5: el arranque real muestra la intro antes del menú; este smoke R4 valida
	# el menú como pantalla inicial, así que desactiva la intro explícitamente
	# (sin relajar ninguna aserción).
	_ui.intro_enabled = false
	var scene_resource: PackedScene = load("res://scenes/main.tscn")
	_scene = scene_resource.instantiate() as Control
	_viewport.add_child(_scene)
	await _settle(4)
	_log("R4 UI_SMOKE start; viewport=%s screen=%s" % [str(_viewport.get_texture().get_size()), _ui.get_current_screen_id()])
	_check(_ui.get_current_screen_id() == "main_menu", "pantalla inicial main_menu")
	_check(not _ui.in_game, "HUD oculto fuera de partida")

	# =====================================================================
	# 1. Menú → Nueva partida Francia 1337 → mapa (retrato TSB, apoyo, tratados)
	# =====================================================================
	await _press("NewGameButton")
	_check_screen("new_game")
	_audit_enabled_buttons(_ui.get_current_screen(), "new_game_r4")
	await _press("StartGameButton")
	_check_screen("map")
	_check(_ui.in_game, "partida iniciada activa HUD")
	_check(_state.is_campaign, "la nueva partida inicia la campaña TSB-2")
	_check(_state.year == 1337 and _state.quarter == 1, "nueva partida en Primavera 1337")
	_check_eq(_state.treasury, 8000, "tesoro inicial 8000")
	_check_eq(_state.prestige, 80, "prestigio inicial 80")
	_expect_hud("Primavera 1337 — Tesoro: 8000 oro — PG: 38/38")
	_audit_enabled_buttons(_ui.get_hud(), "HUD")
	_audit_enabled_buttons(_ui.get_current_screen(), "map_inicial")
	var map_view: MapView = _find_node(_ui.get_current_screen(), "MapView") as MapView
	_check(map_view != null and map_view.regions.size() == 47, "MapView con las 47 regiones de campaña")
	var portrait_tex: TextureRect = _find_node(_ui.get_current_screen(), "PortraitTexture") as TextureRect
	_check(portrait_tex != null and portrait_tex.texture != null and portrait_tex.is_visible_in_tree(), "mapa: retrato TSB de Felipe VI presente y visible")
	_check(portrait_tex != null and portrait_tex.texture != null and portrait_tex.texture.get_width() == 256 and portrait_tex.texture.get_height() == 256, "mapa: retrato del soberano 256×256")
	_expect_text_node("RulerNameLabel", "Felipe VI de Valois", "mapa: nombre del soberano")
	_expect_text_node("RulerMetaLabel", "Monarca de Reino de Francia · Mando 74", "mapa: línea de gobernante con Mando 74")
	var map_support: Label = _find_node(_ui.get_current_screen(), "SupportLabel") as Label
	_check(map_support != null and map_support.visible and map_support.text == _dip.text("screens.map.support_line", {"value": 50}), "mapa: SupportLabel con apoyo popular 50/100")
	_check(_find_node(_ui.get_current_screen(), "RegionTreatiesLabel") != null, "mapa: RegionTreatiesLabel presente en la ficha de región")
	_check_eq(_dip.get_relation("france", "scotland"), 45, "relación inicial Francia–Escocia 45")
	_check_eq(_dip.get_relation("france", "england"), -60, "relación inicial Francia–Inglaterra −60")
	_check_eq(_dip.get_relation("france", "papacy"), 10, "relación inicial Francia–Papado 10")
	_check_eq(_dip.get_support("france"), 50, "apoyo popular inicial 50")
	_check(str(_mil.get_commander_portrait_path("france")) == "res://content/tsb/art/portraits/philippe_vi_de_valois.png", "Military expone el retrato transferido de Francia")
	_check(_ui.get_help_keys().has("family_marriage") and _ui.get_help_keys().has("diplomacy_peace") and _ui.get_help_keys().has("governors_commander"), "UIManager fusiona las 13 ayudas R4 de es.json")
	await _capture("r4_mapa_campana_1337.png", "Mapa de la campaña Dos Coronas 1337: retrato TSB de Felipe VI de Valois, Mando 74, apoyo popular 50/100, tesoro 8000 y prestigio 80")

	# =====================================================================
	# 2. Consejo → Familia (3 acciones) → árbol dinástico
	# =====================================================================
	await _press("HudCouncilButton", _ui.get_hud())
	_check_screen("council")
	_check(_ui.get_current_screen().call("get_active_ministry_id") == "family", "el Consejo abre en Familia")
	var fam_actions: Array = _fam.get_council_actions()
	_check(fam_actions.size() == 3, "Family.get_council_actions() devuelve 3 acciones")
	_check(_find_node(_ui.get_current_screen(), "Action_family_tree_Button") != null, "Consejo Familia: acción Revisar árbol dinástico (family_tree)")
	_check(_find_node(_ui.get_current_screen(), "Action_family_marriage_Button") != null, "Consejo Familia: acción Contraer matrimonio (family_marriage)")
	_check(_find_node(_ui.get_current_screen(), "Action_family_educate_Button") != null, "Consejo Familia: acción Educar hijo (family_educate)")
	for key in ["family_tree", "family_marriage", "family_educate"]:
		var action_button: Button = _find_node(_ui.get_current_screen(), "Action_%s_Button" % key) as Button
		_check(action_button != null and not action_button.disabled and action_button.pressed.get_connections().size() > 0, "acción de Familia habilitada y conectada: %s" % key)
	var ministry_summary: Label = _find_node(_ui.get_current_screen(), "MinistrySummary") as Label
	_check(ministry_summary != null and ministry_summary.text == _fam.text("council.family.summary"), "Consejo Familia: resumen desde es.json")
	_check(_find_node(_ui.get_current_screen(), "AdvisorPortrait") == null, "Consejo Familia: sin retrato del Consejero de economía")
	var fam_advisor: Label = _find_node(_ui.get_current_screen(), "AdvisorText") as Label
	_check(fam_advisor != null and fam_advisor.text == _ui.get_advisor_text("family"), "Consejo Familia: Consejero con texto de help.family.advisor")
	_audit_enabled_buttons(_ui.get_current_screen(), "council_familia_r4")
	await _capture("r4_consejo_familia.png", "Consejo, ministerio Familia: las 3 acciones R4 habilitadas (Revisar árbol dinástico, Contraer matrimonio, Educar hijo), resumen y Consejero")

	await _press("Action_family_tree_Button")
	_check_screen("family")
	_check(_ui.get_current_screen().call("get_active_tab") == "tree", "pantalla Familia abre en la pestaña Árbol")
	_check(_ui.get_current_screen().call("get_help_context") == "family", "FamilyScreen.get_help_context() = family")
	var ruler_portrait: TextureRect = _find_node(_ui.get_current_screen(), "RulerPortrait") as TextureRect
	_check(ruler_portrait != null and ruler_portrait.texture != null and ruler_portrait.is_visible_in_tree(), "árbol: RulerPortrait con textura TSB")
	_check(ruler_portrait != null and ruler_portrait.texture != null and ruler_portrait.texture.get_width() == 256 and ruler_portrait.texture.get_height() == 256, "árbol: retrato del gobernante 256×256")
	_check(ruler_portrait != null and ruler_portrait.expand_mode == TextureRect.EXPAND_IGNORE_SIZE and ruler_portrait.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "árbol: RulerPortrait con EXPAND_IGNORE_SIZE y KEEP_ASPECT_CENTERED")
	_check(_find_node(_ui.get_current_screen(), "PortraitInitials") == null, "árbol: sin placeholder de iniciales cuando hay retrato TSB")
	_expect_text_node("RulerNameLabel", "Felipe VI de Valois", "árbol: nombre del gobernante")
	_expect_text_node("RulerMetaLabel", "44 años · Mando 74 · Vigor 78/80", "árbol: RulerMetaLabel con edad, Mando y vigor")
	_check_text_contains("RulerEducationLabel", "Formación:", "árbol: RulerEducationLabel con formación")
	_expect_text_node("SpouseNameLabel", "Juana de Borgoña", "árbol: cónyuge Juana de Borgoña")
	_check_text_contains("SpouseMetaLabel", "40 años", "árbol: meta del cónyuge con edad")
	_expect_text_node("HeirNameLabel", "Juana", "árbol: heredera Juana")
	_check_text_contains("HeirMetaLabel", "Heredero: Juana · Mando esperado 54", "árbol: HeirMetaLabel con Mando esperado 54")
	_check_text_contains("SuccessionLabel", "Orden de sucesión: Juana → Juan", "árbol: SuccessionLabel con orden de sucesión Juana → Juan")
	_check(_find_node(_ui.get_current_screen(), "RegencyNote") != null and not (_find_node(_ui.get_current_screen(), "RegencyNote") as Label).visible, "árbol: RegencyNote presente y oculta (sin regencia)")
	_check(_find_node(_ui.get_current_screen(), "ChildRow_france_child_1") != null and _find_node(_ui.get_current_screen(), "ChildRow_france_child_2") != null, "árbol: ChildrenList con ChildRow de Juana y Juan")
	_check(_find_node(_ui.get_current_screen(), "ChildName_france_child_1") != null and _find_node(_ui.get_current_screen(), "ChildEducation_france_child_1") != null, "árbol: ChildName/ChildEducation de Juana")
	_check_text_contains("ChildEducation_france_child_2", "Formación: Cortesana", "árbol: educación de Juan (Cortesana)")
	_check(_find_node(_ui.get_current_screen(), "RelativeRow_france_rel_1") != null, "árbol: RelativesList con RelativeRow de Carlos de Valois")
	_check_text_contains("RelativeMeta_france_rel_1", "hermano", "árbol: pariente Carlos con relación hermano")
	_check(_find_node(_ui.get_current_screen(), "CourtierRow_france_courtier_1") != null and _find_node(_ui.get_current_screen(), "CourtierRow_france_courtier_2") != null, "árbol: CourtiersList con Godofredo y Mateo")
	_check_text_contains("CourtierMeta_france_courtier_1", "Mando 84", "árbol: cortesano Godofredo con Mando 84")
	_check(_find_node(_ui.get_current_screen(), "FamilyHelpButton_Tree") != null, "árbol: FamilyHelpButton_Tree presente")
	_expect_text_node("FamilySupportLabel", "Apoyo popular: 50/100", "árbol: resumen con apoyo 50/100")
	_expect_text_node("FamilyTreatiesLabel", "Tratados activos: 0", "árbol: resumen con 0 tratados")
	_check_text_contains("FamilyHeirLabel", "Heredero: Juana", "árbol: resumen con heredera Juana")
	var tree_advisor: Label = _find_node(_ui.get_current_screen(), "AdvisorText") as Label
	_check(tree_advisor != null and tree_advisor.text == _ui.get_advisor_text("family"), "árbol: Consejero con texto de family")
	_audit_enabled_buttons(_ui.get_current_screen(), "family_arbol")
	_assert_in_viewport(_find_node(_ui.get_current_screen(), "RulerPortrait"), "RulerPortrait del árbol")
	_assert_in_viewport(_find_node(_ui.get_current_screen(), "SuccessionLabel"), "SuccessionLabel del árbol")
	_assert_in_viewport(_find_node(_ui.get_current_screen(), "BackButton"), "BackButton del árbol")
	await _capture("r4_familia_arbol.png", "Familia → Árbol dinástico: retrato TSB de Felipe VI, cónyuge Juana de Borgoña, heredera Juana (Mando esperado 54), orden de sucesión Juana → Juan, hijos, pariente Carlos, cortesanos Godofredo (84) y Mateo (60)")

	# =====================================================================
	# 3. Matrimonio: rechazo con Inglaterra (sin gasto) y aceptación con Escocia
	# =====================================================================
	await _press("FamilyTab_marriage")
	_check(_ui.get_current_screen().call("get_active_tab") == "marriage", "pestaña Matrimonio activa")
	_check(_find_node(_ui.get_current_screen(), "MarriageChild_france_child_1_Button") != null, "matrimonio: Juana (18) listada como casadera")
	_check(_find_node(_ui.get_current_screen(), "MarriageChild_france_child_2_Button") == null, "matrimonio: Juan (12) no es casadero")
	_check(_find_node(_ui.get_current_screen(), "MarriageChild_ruler_Button") == null, "matrimonio: sin botón de gobernante viudo (Felipe VI tiene cónyuge)")
	var target_count: int = 0
	for fid_var in _state.factions.keys():
		if str(fid_var) == "france":
			continue
		if _find_node(_ui.get_current_screen(), "MarriageTarget_%s_Button" % str(fid_var)) != null:
			target_count += 1
	_check_eq(target_count, 13, "matrimonio: 13 Casas objetivo (14 − Francia)")
	_check(_find_node(_ui.get_current_screen(), "MarriageTarget_france_Button") == null, "matrimonio: Francia no aparece como objetivo propio")
	_audit_enabled_buttons(_ui.get_current_screen(), "family_matrimonio_inicial")
	await _press("MarriageChild_france_child_1_Button")
	await _press("MarriageTarget_england_Button")
	_check(_ui.get_current_screen().call("get_active_tab") == "marriage", "matrimonio: sigue en la pestaña tras seleccionar Juana e Inglaterra")
	var preview_reject: Label = _find_node(_ui.get_current_screen(), "MarriagePreviewLabel") as Label
	# R7 §5: Francia arranca con army_home_france (600 soldados) → su poder diplomático
	# entra en la previsión (19 → 34). El rechazo sigue siendo relation_too_low.
	_check(preview_reject != null and preview_reject.text == _fam.text("screens.family.acceptance_no", {"score": 34, "threshold": 50}), "R7: matrimonio: previsión de rechazo 34/50 (incluye poder del ejército inicial)")
	_check_button_contains("MarriageTarget_england_Button", "Inglaterra · relación -60 (Hostil)", "matrimonio: Inglaterra mostrada con relación −60 (Hostil)")
	_audit_enabled_buttons(_ui.get_current_screen(), "family_matrimonio_rechazo_previo")
	_assert_in_viewport(_find_node(_ui.get_current_screen(), "MarryButton"), "MarryButton (rechazo)")
	await _press("MarryButton")
	_check_screen("family")
	var reject_feedback: Label = _find_node(_ui.get_current_screen(), "MarriageFeedback") as Label
	_check(reject_feedback != null and reject_feedback.visible and reject_feedback.text == _fam.error_text("relation_too_low"), "matrimonio rechazado: feedback con errors.relation_too_low")
	_check(reject_feedback != null and reject_feedback.text.contains("La propuesta no es aceptada"), "matrimonio rechazado: texto relation_too_low visible")
	_check_eq(_engine.get_pg_remaining(), 38, "matrimonio rechazado: no gasta PG (38)")
	_check_eq(_state.treasury, 8000, "matrimonio rechazado: no gasta oro (8000)")
	_check_eq(_dip.get_relation("france", "england"), -60, "matrimonio rechazado: relación con Inglaterra sigue en −60")
	_check((_dip.get_marriages("france") as Array).is_empty(), "matrimonio rechazado: sin tratado de matrimonio")
	_audit_enabled_buttons(_ui.get_current_screen(), "family_matrimonio_rechazado")
	await _capture("r4_matrimonio_rechazado.png", "Matrimonio rechazado: Juana + Inglaterra → «La propuesta no es aceptada: la relación y la potencia no alcanzan el umbral»; PG 38/38 intactos, sin gasto")

	await _press("MarriageTarget_scotland_Button")
	var preview_accept: Label = _find_node(_ui.get_current_screen(), "MarriagePreviewLabel") as Label
	_check(preview_accept != null and preview_accept.text == _fam.text("screens.family.acceptance_preview", {"score": 81, "threshold": 50}), "R7: matrimonio: previsión de aceptación 81/50 con Escocia (incluye poder del ejército inicial)")
	_check(_find_node(_ui.get_current_screen(), "MarriageChild_france_child_1_Button") != null, "matrimonio: Juana sigue seleccionada")
	_audit_enabled_buttons(_ui.get_current_screen(), "family_matrimonio_escoscia_previo")
	_assert_in_viewport(_find_node(_ui.get_current_screen(), "MarryButton"), "MarryButton (Escocia)")
	await _capture("r4_familia_matrimonio.png", "Pestaña Matrimonio: Juana (18, Cortesana) seleccionada, Escocia elegida con previsión de aceptación 81/50 (R7: incluye poder del ejército inicial) y las 13 Casas con relación/estado")
	await _press("MarryButton")
	_check_screen("family")
	var ok_feedback: Label = _find_node(_ui.get_current_screen(), "MarriageFeedback") as Label
	var marriage_ok_text: String = _fam.text("screens.family.marriage_ok", {"child": "Juana", "target": "Reino de Escocia", "years": 3, "bonus": 25})
	_check(ok_feedback != null and ok_feedback.visible and ok_feedback.text == marriage_ok_text, "matrimonio aceptado: feedback «Juana casa con la Casa de Reino de Escocia: relación +25 durante 3 años.»")
	_check_eq(_engine.get_pg_remaining(), 37, "matrimonio aceptado: 1 PG gastado (38→37)")
	_check_eq(_dip.get_relation("france", "scotland"), 70, "matrimonio aceptado: relación Francia–Escocia 45→70 (+25)")
	_check_eq(_dip.get_support("france"), 54, "matrimonio aceptado: apoyo popular 50→54 (+4)")
	_check(_fam.get_character("france", "france_child_1").get("married", false) == true, "matrimonio aceptado: Juana marcada como casada")
	var marriages: Array = _dip.get_marriages("france")
	_check(marriages.size() == 1 and str((marriages[0] as Dictionary).get("child_id", "")) == "france_child_1" and int((marriages[0] as Dictionary).get("years_remaining", 0)) == 3, "matrimonio aceptado: tratado de enlace con Juana y 3 años de cuenta regresiva")
	_check(_find_node(_ui.get_current_screen(), "MarriageChild_france_child_1_Button") == null, "matrimonio aceptado: Juana ya no figura como casadera")
	_audit_enabled_buttons(_ui.get_current_screen(), "family_matrimonio_aceptado")
	await _capture("r4_matrimonio_aceptado.png", "Matrimonio Francia–Escocia aceptado: feedback de éxito, relación 45→70 (+25), apoyo 50→54 (+4), 1 PG gastado y enlace de 3 años")

	# Ayuda de family_marriage (overlay con PASOS).
	await _press("FamilyHelpButton_Marriage")
	_check_help("family_marriage")
	var fam_help_text: Label = _find_node(_scene, "HelpText") as Label
	_check(fam_help_text != null and fam_help_text.text.contains("PASO 1") and fam_help_text.text.contains("PASO 2") and fam_help_text.text.contains("PASO 3"), "ayuda de matrimonio con PASO 1/2/3")
	_check(fam_help_text != null and fam_help_text.text.contains("relación +25") and fam_help_text.text.contains("apoyo popular +4"), "ayuda de matrimonio explica +25 relación y +4 apoyo")
	_audit_enabled_buttons(_scene, "ayuda_family_marriage")
	await _capture("r4_ayuda_familia.png", "Ayuda contextual de Familia → Matrimonio (family_marriage): PASO 1 hijo casadero, PASO 2 Casa objetivo, PASO 3 contraer matrimonio (1 PG), +25 relación / +4 apoyo y rechazo sin gasto")
	await _press("HelpCloseButton", _scene)

	# =====================================================================
	# 4. Educación: Juan (12) → formación marcial
	# =====================================================================
	await _press("FamilyTab_educate")
	_check(_ui.get_current_screen().call("get_active_tab") == "educate", "pestaña Educación activa")
	_check(_find_node(_ui.get_current_screen(), "EducateChild_france_child_2_Button") != null, "educación: Juan (12) listado como hijo menor")
	_check(_find_node(_ui.get_current_screen(), "EducateChild_france_child_1_Button") == null, "educación: Juana (18) no es menor")
	_check(_find_node(_ui.get_current_screen(), "EducateOption_marcial_Button") != null and _find_node(_ui.get_current_screen(), "EducateOption_cortesana_Button") != null and _find_node(_ui.get_current_screen(), "EducateOption_eclesiastica_Button") != null, "educación: 3 formaciones (marcial, cortesana, eclesiástica)")
	_check(_find_node(_ui.get_current_screen(), "EducateEmptyLabel") == null, "educación: sin aviso de vacío (hay menores)")
	_audit_enabled_buttons(_ui.get_current_screen(), "family_educar_inicial")
	await _press("EducateChild_france_child_2_Button")
	_check_text_contains("EducateCurrentLabel", "Formación actual: Cortesana", "educación: formación actual de Juan (Cortesana)")
	await _press("EducateOption_marcial_Button")
	_assert_in_viewport(_find_node(_ui.get_current_screen(), "EducateButton"), "EducateButton")
	await _press("EducateButton")
	_check_screen("family")
	var edu_feedback: Label = _find_node(_ui.get_current_screen(), "EducateFeedback") as Label
	_check(edu_feedback != null and edu_feedback.visible and edu_feedback.text == _fam.text("screens.family.educate_ok", {"name": "Juan", "education": "Marcial"}), "educación: feedback «Juan recibirá formación Marcial.»")
	_check_eq(_engine.get_pg_remaining(), 36, "educación: 1 PG gastado (37→36)")
	_check(str(_fam.get_character("france", "france_child_2").get("education", "")) == "marcial", "educación: Juan pasa a formación marcial")
	_check_text_contains("EducateCurrentLabel", "Formación actual: Marcial", "educación: la ficha muestra la formación aplicada (Marcial)")
	_audit_enabled_buttons(_ui.get_current_screen(), "family_educar_hecho")
	await _capture("r4_familia_educar.png", "Familia → Educación: Juan (12) educado en formación Marcial con feedback de éxito, 1 PG gastado y la ficha actualizada")

	# =====================================================================
	# 5. Consejo → Diplomacia (5 acciones + GovernmentButton) → resumen
	# =====================================================================
	await _press("BackButton")
	_check_screen("council")
	_check(_ui.get_current_screen().call("get_active_ministry_id") == "family", "volver de Familia lleva al Consejo de Familia")
	await _press("MinistryTab_diplomacy")
	_check(_ui.get_current_screen().call("get_active_ministry_id") == "diplomacy", "pestaña Diplomacia activa")
	var dip_actions: Array = _dip.get_council_actions()
	_check(dip_actions.size() == 5, "Diplomacy.get_council_actions() devuelve 5 acciones")
	for key in ["diplomacy_alliance", "diplomacy_tribute", "diplomacy_vassal", "diplomacy_bribe", "diplomacy_peace"]:
		var dip_button: Button = _find_node(_ui.get_current_screen(), "Action_%s_Button" % key) as Button
		_check(dip_button != null and not dip_button.disabled and dip_button.pressed.get_connections().size() > 0, "acción de Diplomacia habilitada y conectada: %s" % key)
	var government_button: Button = _find_node(_ui.get_current_screen(), "GovernmentButton") as Button
	_check(government_button != null and not government_button.disabled and government_button.pressed.get_connections().size() > 0, "Consejo Diplomacia: GovernmentButton habilitado y conectado")
	_check(government_button != null and government_button.text == _dip.text("council.diplomacy.government_label"), "Consejo Diplomacia: texto del botón Gobernadores y comandantes")
	var dip_summary: Label = _find_node(_ui.get_current_screen(), "MinistrySummary") as Label
	_check(dip_summary != null and dip_summary.text == _dip.text("council.diplomacy.summary"), "Consejo Diplomacia: resumen desde es.json")
	var dip_advisor: Label = _find_node(_ui.get_current_screen(), "AdvisorText") as Label
	_check(dip_advisor != null and dip_advisor.text == _ui.get_advisor_text("diplomacy"), "Consejo Diplomacia: Consejero con texto de help.diplomacy.advisor")
	_audit_enabled_buttons(_ui.get_current_screen(), "council_diplomacia_r4")
	await _capture("r4_consejo_diplomacia.png", "Consejo, ministerio Diplomacia: las 5 acciones R4 habilitadas (alianza, tributo, vasallaje, soborno, paz) + botón Gobernadores y comandantes, resumen y Consejero")

	await _press("Action_diplomacy_alliance_Button")
	_check_screen("diplomacy")
	_check(_ui.get_current_screen().call("get_active_tab") == "alliance", "Diplomacia abre en la pestaña Alianza desde la acción del Consejo")
	_check(_ui.get_current_screen().call("get_help_context") == "diplomacy", "DiplomacyScreen.get_help_context() = diplomacy")
	var dip_support_label: Label = _find_node(_ui.get_current_screen(), "SupportLabel") as Label
	_check(dip_support_label != null and dip_support_label.text.contains("Apoyo popular: 54/100"), "Diplomacia: SupportLabel con apoyo 54/100")
	_expect_text_node("PrestigeLabel", "Prestigio 80", "Diplomacia: PrestigioLabel con 80")
	var house_tex: TextureRect = _find_node(_ui.get_current_screen(), "PortraitTexture") as TextureRect
	_check(house_tex != null and house_tex.texture != null, "Diplomacia: retrato TSB de la Casa en la columna derecha")
	_audit_enabled_buttons(_ui.get_current_screen(), "diplomacy_alianza_inicial")
	await _press("DiplomacyTab_treaties")
	_check(_ui.get_current_screen().call("get_active_tab") == "treaties", "pestaña Resumen activa")
	var rel_rows: int = 0
	for fid_var in _state.factions.keys():
		if str(fid_var) == "france":
			continue
		if _find_node(_ui.get_current_screen(), "RelationRow_%s" % str(fid_var)) != null:
			rel_rows += 1
	_check_eq(rel_rows, 13, "resumen: RelationsList con las 13 Casas")
	_check_text_contains("Relation_scotland_Label", "relación 70 (Muy cordial)", "resumen: Escocia con relación 70 (Muy cordial)")
	_check_text_contains("Relation_england_Label", "relación -60 (Hostil)", "resumen: Inglaterra con relación −60 (Hostil)")
	_check(_find_node(_ui.get_current_screen(), "TreatyRow_0") != null, "resumen: TreatyRow_0 presente")
	var tre_text: String = "\n".join(_label_texts(_find_node(_ui.get_current_screen(), "TreatiesList")))
	_check(tre_text.contains("Enlace dinástico con Reino de Escocia · 3 años"), "resumen: enlace dinástico con Escocia y cuenta regresiva de 3 años")
	_check(_find_node(_ui.get_current_screen(), "OffersEmptyLabel") != null and (_find_node(_ui.get_current_screen(), "OffersEmptyLabel") as Label).text == _dip.text("screens.diplomacy.no_offer"), "resumen: sin ofertas pendientes (OffersEmptyLabel)")
	_expect_text_node("SupportDetailLabel", _dip.text("screens.diplomacy.support_neutral"), "resumen: SupportDetailLabel neutro con apoyo 54/100")
	var casus_label: Label = _find_node(_ui.get_current_screen(), "CasusBelliLabel") as Label
	_check(casus_label != null and not casus_label.visible, "resumen: CasusBelliLabel oculto sin casus belli")
	var dip_advisor2: Label = _find_node(_ui.get_current_screen(), "AdvisorText") as Label
	_check(dip_advisor2 != null and dip_advisor2.text == _ui.get_advisor_text("diplomacy"), "resumen: Consejero con texto de diplomacy")
	_audit_enabled_buttons(_ui.get_current_screen(), "diplomacy_resumen_inicial")
	await _capture("r4_diplomacia_resumen.png", "Diplomacia → Resumen: 13 relaciones (Escocia 70 Muy cordial, Inglaterra −60 Hostil), tratado de enlace con Escocia · 3 años, sin ofertas pendientes, apoyo 54/100 estable y prestigio 80")

	# =====================================================================
	# 6. Alianza con Escocia (3 años) → tributo al Papado (200/3) → soborno a Inglaterra (200)
	# =====================================================================
	await _press("DiplomacyTab_alliance")
	_check(_find_node(_ui.get_current_screen(), "AllianceYearsSpin") != null, "alianza: AllianceYearsSpin presente")
	await _press("Target_scotland_Button")
	var alliance_preview: Label = _find_node(_ui.get_current_screen(), "AlliancePreviewLabel") as Label
	# R7 §5: con la relación 70 tras el matrimonio, el poder del ejército inicial
	# (16 vs 0) suma el término de potencia máximo (+20): 35 + 0,6×70 + 20 + 5 = 102.
	_check(alliance_preview != null and alliance_preview.text == _dip.text("screens.diplomacy.preview_ok", {"score": 102, "threshold": 55}), "R7: alianza: previsión 102/55 con Escocia (relación 70 + poder del ejército inicial)")
	_assert_in_viewport(_find_node(_ui.get_current_screen(), "AllianceProposeButton"), "AllianceProposeButton")
	await _press("AllianceProposeButton")
	_check_screen("diplomacy")
	var alliance_feedback: Label = _find_node(_ui.get_current_screen(), "DiplomacyFeedback") as Label
	_check(alliance_feedback != null and alliance_feedback.visible and alliance_feedback.text == _dip.text("screens.diplomacy.alliance_ok", {"faction": "Reino de Escocia", "years": 3}), "alianza: feedback «Alianza firmada con Reino de Escocia durante 3 años.»")
	_check_eq(_engine.get_pg_remaining(), 35, "alianza: 1 PG gastado (36→35)")
	_check_eq(_dip.get_relation("france", "scotland"), 75, "alianza: relación con Escocia 70→75 (+5)")
	_check_eq(_dip.get_support("france"), 57, "alianza: apoyo popular 54→57 (+3)")
	_check(_dip.are_allied("france", "scotland"), "alianza: Francia y Escocia aliadas")
	var al_treaty: Dictionary = _dip.get_alliance("france", "scotland")
	_check(not al_treaty.is_empty() and int(al_treaty.get("years_remaining", 0)) == 3, "alianza: tratado con 3 años de cuenta regresiva")
	_audit_enabled_buttons(_ui.get_current_screen(), "diplomacy_alianza_hecha")
	await _capture("r4_diplomacia_alianza.png", "Diplomacia → Alianza: alianza Francia–Escocia firmada, feedback de éxito, 1 PG gastado, relación 70→75 y apoyo 54→57")

	await _press("DiplomacyTab_tribute")
	await _press("TributeTarget_papacy_Button")
	var tribute_preview: Label = _find_node(_ui.get_current_screen(), "TributePreviewLabel") as Label
	_check(tribute_preview != null and tribute_preview.text == _dip.text("screens.diplomacy.preview_ok", {"score": 63, "threshold": 55}), "tributo: previsión 63/55 con el Papado (200 oro/año, 3 años)")
	var gold_spin: SpinBox = _find_node(_ui.get_current_screen(), "TributeGoldSpin") as SpinBox
	var years_spin: SpinBox = _find_node(_ui.get_current_screen(), "TributeYearsSpin") as SpinBox
	_check(gold_spin != null and int(gold_spin.value) == 200 and int(gold_spin.min_value) == 100 and int(gold_spin.max_value) == 400 and is_equal_approx(gold_spin.step, 50.0), "tributo: TributeGoldSpin 200 (rango 100–400, paso 50)")
	_check(years_spin != null and int(years_spin.value) == 3 and int(years_spin.min_value) == 1 and int(years_spin.max_value) == 5, "tributo: TributeYearsSpin 3 (rango 1–5)")
	_assert_in_viewport(_find_node(_ui.get_current_screen(), "TributeProposeButton"), "TributeProposeButton")
	await _capture("r4_diplomacia_tributo_previo.png", "Diplomacia → Tributo: Papado de Aviñón seleccionado, 200 oro/año y 3 años con previsión de aceptación 63/55")
	await _press("TributeProposeButton")
	_check_screen("diplomacy")
	var tribute_feedback: Label = _find_node(_ui.get_current_screen(), "DiplomacyFeedback") as Label
	_check(tribute_feedback != null and tribute_feedback.visible and tribute_feedback.text == _dip.text("screens.diplomacy.tribute_ok", {"gold": 200, "faction": "Papado de Aviñón", "years": 3}), "tributo: feedback «Tributo de 200 oro al año a Papado de Aviñón durante 3 años.»")
	_check_eq(_engine.get_pg_remaining(), 34, "tributo: 1 PG gastado (35→34)")
	_check_eq(_dip.get_relation("france", "papacy"), 15, "tributo: relación con el Papado 10→15 (+5)")
	var tributes: Array = _dip.get_tributes("france")
	_check(tributes.size() == 1 and str((tributes[0] as Dictionary).get("other", "")) == "papacy" and int((tributes[0] as Dictionary).get("gold_per_year", 0)) == 200 and int((tributes[0] as Dictionary).get("years_remaining", 0)) == 3, "tributo: tratado 200 oro/año durante 3 años con el Papado")
	_audit_enabled_buttons(_ui.get_current_screen(), "diplomacy_tributo_hecho")
	await _capture("r4_diplomacia_tributo.png", "Diplomacia → Tributo: tributo anual de 200 oro al Papado de Aviñón durante 3 años aceptado, 1 PG gastado, relación 10→15")

	await _press("DiplomacyTab_bribe")
	await _press("BribeTarget_england_Button")
	_check_text_contains("BribeGainLabel", "Ganancia estimada: +20", "soborno: ganancia estimada +20 para Inglaterra")
	_check_text_contains("BribeGainLabel", "Coste: 200 oro", "soborno: coste 200 oro visible")
	_check_button_contains("BribeTarget_england_Button", "Inglaterra · relación -60 (Hostil)", "soborno: Inglaterra con relación −60")
	_assert_in_viewport(_find_node(_ui.get_current_screen(), "BribeButton"), "BribeButton")
	var treasury_before_bribe: int = _state.treasury
	await _press("BribeButton")
	_check_screen("diplomacy")
	var bribe_feedback: Label = _find_node(_ui.get_current_screen(), "BribeFeedback") as Label
	_check(bribe_feedback != null and bribe_feedback.visible and bribe_feedback.text == _dip.text("screens.diplomacy.bribe_ok", {"faction": "Reino de Inglaterra", "gain": 20, "cost": 200}), "soborno: feedback «Soborno a Reino de Inglaterra: +20 de relación por 200 oro.»")
	_check_eq(_engine.get_pg_remaining(), 33, "soborno: 1 PG gastado (34→33)")
	_check_eq(_state.treasury, treasury_before_bribe - 200, "soborno: tesoro −200 oro")
	_check_eq(_state.treasury, 7800, "soborno: tesoro 8000→7800")
	_check_eq(_dip.get_relation("france", "england"), -40, "soborno: relación con Inglaterra −60→−40 (+20)")
	_check(_dip.get_support_delta("france") >= 4, "soborno: delta de apoyo del trimestre acumulado")
	_audit_enabled_buttons(_ui.get_current_screen(), "diplomacy_soborno_hecho")
	await _capture("r4_diplomacia_soborno.png", "Diplomacia → Soborno: 200 oro a Inglaterra, primer soborno del año +20 de relación (−60→−40), tesoro 7800 y 1 PG gastado")

	# =====================================================================
	# 7. Mapa con tratados (Escocia) y apoyo popular
	# =====================================================================
	await _press("HudMapButton", _ui.get_hud())
	_check_screen("map")
	map_view = _find_node(_ui.get_current_screen(), "MapView") as MapView
	await _settle(2)
	await _click_map_region(map_view, map_view.get_region_view_center("region_edimburgo"))
	_check(_ui.get_current_screen().call("get_selected_region_id") == "region_edimburgo", "mapa: clic real selecciona Edimburgo (Escocia)")
	var region_treaties: Label = _find_node(_ui.get_current_screen(), "RegionTreatiesLabel") as Label
	_check(region_treaties != null and region_treaties.visible, "mapa: RegionTreatiesLabel visible al seleccionar región")
	_check(region_treaties != null and region_treaties.text.contains("Alianza con Reino de Francia · 3 años"), "mapa: tratado de alianza de Escocia (con Francia) y cuenta regresiva de 3 años")
	_check(region_treaties != null and region_treaties.text.contains("Enlace dinástico con Reino de Francia · 3 años"), "mapa: enlace dinástico de Escocia (con Francia) y cuenta regresiva de 3 años")
	var map_support2: Label = _find_node(_ui.get_current_screen(), "SupportLabel") as Label
	_check(map_support2 != null and map_support2.text.contains("Apoyo popular: 57/100"), "mapa: apoyo popular actualizado a 57/100")
	_audit_enabled_buttons(_ui.get_current_screen(), "map_tratados")
	await _capture("r4_tratados_mapa.png", "Mapa con Edimburgo (Escocia) seleccionada: RegionTreatiesLabel con los tratados de Escocia y su cuenta regresiva —«Alianza con Reino de Francia · 3 años» y «Enlace dinástico con Reino de Francia · 3 años»— y apoyo popular 57/100 en el panel del gobernante")

	# =====================================================================
	# 8. Militar: reclutar 2 milicias en Normandía, formar army_1
	# =====================================================================
	await _press("HudCouncilButton", _ui.get_hud())
	_check_screen("council")
	_check(_ui.get_current_screen().call("get_active_ministry_id") == "family", "HUD: Consejo abre en Familia con las pestañas R4")
	await _press("MinistryTab_military")
	await _press("Action_military_recruit_Button")
	_check_screen("recruit")
	await _press("RecruitRegion_region_normandia")
	var qty_spin: SpinBox = _find_node(_ui.get_current_screen(), "RecruitQtySpin") as SpinBox
	if qty_spin != null:
		qty_spin.value = 2
	await _settle(2)
	await _press("RecruitButton")
	_check_screen("recruit")
	_check(_mil.get_garrison_count("france", "region_normandia") == 2, "preparación: 2 milicias en guarnición de Normandía")
	_check_eq(_engine.get_pg_remaining(), 32, "reclutar 2 milicias: 1 PG gastado (33→32)")
	_check_eq(_state.treasury, 7710, "reclutar 2 milicias: 90 oro (7800→7710)")
	await _press("BackButton")
	_check_screen("council")
	await _press("Action_military_armies_Button")
	_check_screen("armies")
	await _press("FormArmy_region_normandia")
	_check_screen("armies")
	# R7 §5: Francia arranca con army_home_france; el formado con la orden es army_1.
	_check(_mil.get_armies("france").size() == 2 and _mil.get_army("army_1").get("units", []).size() == 2, "R7: preparación: army_1 formado en Normandía con 2 unidades (más army_home_france inicial)")
	_check_eq(_engine.get_pg_remaining(), 31, "formar army_1: 1 PG gastado (32→31)")
	var base_power: float = _mil.get_army_power(_mil.get_army("army_1"), "region_normandia", false, "N1")
	_check(is_equal_approx(base_power, 8.2), "preparación: poder base de army_1 = 8.20 (Mando del gobernante 74)")
	await _press("BackButton")
	_check_screen("council")

	# =====================================================================
	# 9. Gobernadores y comandantes: Godofredo (Mando 84) comandante de army_1
	# =====================================================================
	await _press("MinistryTab_diplomacy")
	await _press("GovernmentButton")
	_check_screen("governors")
	_check(_ui.get_current_screen().call("get_help_context") == "governors", "GovernorsScreen.get_help_context() = governors")
	_check(_ui.get_current_screen().call("get_active_tab") == "governors", "Gobernadores y comandantes abre en la pestaña Gobernadores")
	_check(_find_node(_ui.get_current_screen(), "GovRegion_region_normandia_Button") != null, "gobernadores: Normandía listada como región gobernable")
	_check(_dip.get_governor_candidates("france").size() == 5, "gobernadores: 5 personajes adultos libres (cónyuge, hija, pariente y 2 cortesanos)")
	_audit_enabled_buttons(_ui.get_current_screen(), "governors_inicial")

	await _press("GovTab_commanders")
	_check(_ui.get_current_screen().call("get_active_tab") == "commanders", "pestaña Comandantes activa")
	var cmd_army_button: Button = _find_node(_ui.get_current_screen(), "CmdArmy_army_1_Button") as Button
	_check(cmd_army_button != null and cmd_army_button.text.contains("poder 8.20") and cmd_army_button.text.contains("el gobernante (Mando 74)"), "comandantes: army_1 listado con poder 8.20 y comandante por defecto el gobernante (Mando 74)")
	_check(_find_node(_ui.get_current_screen(), "CmdCandidate_france_courtier_1_Button") != null, "comandantes: Godofredo de Charny (cortesano, Mando 84) disponible")
	var power_label: Label = _find_node(_ui.get_current_screen(), "CommanderPowerLabel") as Label
	_check(power_label != null and power_label.text == _dip.text("screens.governors.commander_power_same", {"current": "8.20"}), "comandantes: sin candidato muestra «Poder actual: 8.20»")
	await _press("CmdCandidate_france_courtier_1_Button")
	power_label = _find_node(_ui.get_current_screen(), "CommanderPowerLabel") as Label
	_check(power_label != null and power_label.text == "Poder actual: 8.20 · con el candidato: 8.50", "comandantes: previsión 8.20 → 8.50 con Godofredo (Mando 84)")
	_check_text_contains("CmdSelectedCandidate", "Godofredo de Charny", "comandantes: candidato seleccionado Godofredo de Charny")
	_check_text_contains("CmdSelectedCandidate", "Mando 84", "comandantes: Mando 84 del candidato")
	_audit_enabled_buttons(_ui.get_current_screen(), "commanders_antes")
	_assert_in_viewport(_find_node(_ui.get_current_screen(), "AssignCommanderButton"), "AssignCommanderButton")
	await _capture("r4_comandantes_antes.png", "Comandantes (antes de asignar): army_1 con poder 8.20 (gobernante, Mando 74) y candidato Godofredo de Charny (Mando 84); previsión «Poder actual: 8.20 · con el candidato: 8.50»")
	await _press("AssignCommanderButton")
	_check_screen("governors")
	_check(_ui.get_current_screen().call("get_active_tab") == "commanders", "comandantes: sigue en la pestaña tras asignar")
	var cmd_feedback: Label = _find_node(_ui.get_current_screen(), "CommanderFeedback") as Label
	_check(cmd_feedback != null and cmd_feedback.visible and cmd_feedback.text == _dip.text("screens.governors.commander_ok", {"character": "Godofredo de Charny", "army": "army_1", "command": 84}), "comandantes: feedback «Godofredo de Charny asume el mando de army_1 (Mando 84).»")
	_check_eq(_engine.get_pg_remaining(), 30, "comandante asignado: 1 PG gastado (31→30)")
	var cmd_assignment: Dictionary = _dip.get_commander_assignment("army_1")
	_check(str(cmd_assignment.get("name", "")) == "Godofredo de Charny" and int(cmd_assignment.get("command", 0)) == 84, "comandantes: get_commander_assignment(army_1) = Godofredo de Charny, Mando 84")
	var powered: float = _mil.get_army_power(_mil.get_army("army_1"), "region_normandia", false, "N1")
	_check(is_equal_approx(powered, 8.5), "comandantes: poder de army_1 8.20→8.50 con Godofredo (Mando 84)")
	cmd_army_button = _find_node(_ui.get_current_screen(), "CmdArmy_army_1_Button") as Button
	_check(cmd_army_button != null and cmd_army_button.text.contains("poder 8.50") and cmd_army_button.text.contains("Godofredo de Charny"), "comandantes: fila de army_1 con poder 8.50 y comandante Godofredo de Charny (Mando 84)")
	power_label = _find_node(_ui.get_current_screen(), "CommanderPowerLabel") as Label
	_check(power_label != null and power_label.text == "Poder actual: 8.50", "comandantes: tras asignar, «Poder actual: 8.50»")
	_check(_find_node(_ui.get_current_screen(), "CmdCandidate_france_courtier_1_Button") == null, "comandantes: Godofredo ya no figura como candidato libre")
	_audit_enabled_buttons(_ui.get_current_screen(), "commanders_asignado")
	await _capture("r4_comandantes.png", "Gobernadores y comandantes → Comandantes: Godofredo de Charny (Mando 84) asignado a army_1, feedback de éxito, poder 8.20→8.50 y 1 PG gastado")

	# Quitar comandante y asignar gobernador (un personaje = un cargo).
	await _press("RemoveCommanderButton")
	_check_screen("governors")
	var remove_feedback: Label = _find_node(_ui.get_current_screen(), "CommanderFeedback") as Label
	_check(remove_feedback != null and remove_feedback.visible and remove_feedback.text == _dip.text("screens.governors.commander_removed_ok", {"army": "army_1"}), "comandantes: feedback «army_1 vuelve al mando del gobernante.»")
	_check_eq(_engine.get_pg_remaining(), 29, "comandante cesado: 1 PG gastado (30→29)")
	_check((_dip.get_commander_assignment("army_1") as Dictionary).is_empty(), "comandantes: army_1 sin comandante asignado tras el cese")
	_check(is_equal_approx(_mil.get_army_power(_mil.get_army("army_1"), "region_normandia", false, "N1"), 8.2), "comandantes: poder de army_1 vuelve a 8.20")

	await _press("GovTab_governors")
	_check(_ui.get_current_screen().call("get_active_tab") == "governors", "pestaña Gobernadores activa")
	await _press("GovRegion_region_normandia_Button")
	var prod_label: Label = _find_node(_ui.get_current_screen(), "GovernorProductionLabel") as Label
	_check(prod_label != null and prod_label.text == "Producción base: Grano 14, Sal 1, Lana 6, Vino 4 · con gobernador: +10 % de producción", "gobernadores: Normandía seleccionada con producción base 14/1/6/4 y previsión +10 %")
	_check(_find_node(_ui.get_current_screen(), "GovCandidate_france_courtier_1_Button") != null, "gobernadores: Godofredo de Charny disponible de nuevo como candidato")
	await _press("GovCandidate_france_courtier_1_Button")
	_audit_enabled_buttons(_ui.get_current_screen(), "governors_antes")
	_assert_in_viewport(_find_node(_ui.get_current_screen(), "AssignGovernorButton"), "AssignGovernorButton")
	await _press("AssignGovernorButton")
	_check_screen("governors")
	_check(_ui.get_current_screen().call("get_active_tab") == "governors", "gobernadores: sigue en la pestaña tras asignar")
	var gov_feedback: Label = _find_node(_ui.get_current_screen(), "GovernorFeedback") as Label
	_check(gov_feedback != null and gov_feedback.visible and gov_feedback.text == _dip.text("screens.governors.governor_ok", {"character": "Godofredo de Charny", "region": "Normandía"}), "gobernadores: feedback «Godofredo de Charny es gobernador de Normandía: +10 % de producción.»")
	_check_eq(_engine.get_pg_remaining(), 28, "gobernador asignado: 1 PG gastado (29→28)")
	_check_eq(_dip.get_governor_name("region_normandia"), "Godofredo de Charny", "gobernadores: Godofredo de Charny es gobernador de Normandía")
	_check(is_equal_approx(_dip.get_governor_bonus("region_normandia"), 0.1), "gobernadores: get_governor_bonus(Normandía) = 0.10")
	var prod: Dictionary = _eco.get_region_production("region_normandia")
	var goods: Dictionary = prod.get("goods", {})
	_check_eq(int(goods.get("grano", 0)), 16, "gobernadores: producción de grano en Normandía 14→16 (+10 %)")
	_check_eq(int(goods.get("lana", 0)), 7, "gobernadores: producción de lana en Normandía 6→7 (+10 %)")
	_check_eq(int(goods.get("sal", 0)), 1, "gobernadores: producción de sal se mantiene en 1")
	_check_eq(int(goods.get("vino", 0)), 4, "gobernadores: producción de vino se mantiene en 4")
	_check_eq(_dip.get_support("france"), 58, "gobernadores: apoyo popular 57→58 (+1 por nombrar gobernador)")
	prod_label = _find_node(_ui.get_current_screen(), "GovernorProductionLabel") as Label
	_check(prod_label != null and prod_label.text.begins_with("Producción base: Grano 14, Sal 1, Lana 6, Vino 4 · con gobernador: Grano 16, Sal 1, Lana 7, Vino 4"), "gobernadores: ficha con producción base 14/1/6/4 y con gobernador 16/1/7/4")
	_check(_find_node(_ui.get_current_screen(), "GovCurrent_region_normandia") != null, "gobernadores: GovCurrent_region_normandia en el resumen")
	_check_button_contains("GovRegion_region_normandia_Button", "gobernador: Godofredo de Charny", "gobernadores: la región muestra a su gobernador")
	_audit_enabled_buttons(_ui.get_current_screen(), "governors_asignado")
	await _capture("r4_gobernadores.png", "Gobernadores y comandantes → Gobernadores: Godofredo de Charny asignado a Normandía (+10 %), producción de grano 14→16 y lana 6→7 visible, apoyo 57→58 y 1 PG gastado")

	# =====================================================================
	# 10. Vasallaje: Castilla engrandecida (fixture) → Francia se ofrece vasalla
	# =====================================================================
	await _press("BackButton")
	_check_screen("diplomacy")
	var castile_spawn: Dictionary = _mil.spawn_army("castile", "region_burgos", ["teutonic_knights", "teutonic_knights", "teutonic_knights", "teutonic_knights"])
	_check(bool(castile_spawn.get("ok", false)), "fixture vasallaje: 4 caballeros teutónicos de Castilla en Burgos")
	var power_france: int = _dip.get_power("france")
	var power_castile: int = _dip.get_power("castile")
	_check(power_castile >= power_france * 2 and power_france > 0, "fixture vasallaje: potencia de Castilla (%d) ≥ 2× Francia (%d)" % [power_castile, power_france])
	var vassal_eval: Dictionary = _dip.evaluate_vassalage("france", "castile")
	# R7 §5: el poder de Francia incluye el ejército inicial (24 en vez de 8) → el
	# ratio Castilla/Francia baja de 6,9 a 2,29 y la puntuación de 85 a 68 (sigue ≥ 55).
	_check(bool(vassal_eval.get("ok", false)) and int(vassal_eval.get("score", 0)) == 68 and int(vassal_eval.get("threshold", 0)) == 55, "R7: fixture vasallaje: evaluate_vassalage 68/55 aceptable (relación +20, ratio %.2f)" % float(vassal_eval.get("ratio", 0.0)))
	await _press("DiplomacyTab_vassal")
	_check(_find_node(_ui.get_current_screen(), "VassalStatusLabel") != null and not (_find_node(_ui.get_current_screen(), "VassalStatusLabel") as Label).visible, "vasallaje: sin VassalStatusLabel visible antes de ser vasallo")
	await _press("VassalTarget_castile_Button")
	var vassal_preview: Label = _find_node(_ui.get_current_screen(), "VassalPreviewLabel") as Label
	_check(vassal_preview != null and vassal_preview.text.begins_with("Aceptación prevista: 68/55"), "R7: vasallaje: previsión 68/55 con Castilla")
	_check_button_contains("VassalTarget_castile_Button", "potencia %d" % power_castile, "vasallaje: botón de Castilla con su potencia (%d)" % power_castile)
	_assert_in_viewport(_find_node(_ui.get_current_screen(), "VassalProposeButton"), "VassalProposeButton")
	await _press("VassalProposeButton")
	_check_screen("diplomacy")
	var vassal_feedback: Label = _find_node(_ui.get_current_screen(), "DiplomacyFeedback") as Label
	_check(vassal_feedback != null and vassal_feedback.visible and vassal_feedback.text == _dip.text("screens.diplomacy.vassal_ok", {"faction": "Reino de Castilla", "gold": 150}), "vasallaje: feedback «Vasallaje firmado: Reino de Castilla es tu señor (tributo 150 oro/año).»")
	_check_eq(_engine.get_pg_remaining(), 26, "vasallaje: 2 PG gastados (28→26)")
	_check_eq(_dip.get_liege("france"), "castile", "vasallaje: Francia es vasalla de Castilla")
	_check_eq(_dip.get_support("france"), 53, "vasallaje: apoyo popular 58→53 (−5)")
	var vassal_treaties: Array = _dip.get_treaties("france")
	var vassal_label_found: bool = false
	for tv in vassal_treaties:
		if typeof(tv) == TYPE_DICTIONARY and str((tv as Dictionary).get("kind", "")) == "vassalage" and str((tv as Dictionary).get("label", "")).contains("Vasallo de Reino de Castilla"):
			vassal_label_found = true
	_check(vassal_label_found, "vasallaje: tratado «Vasallo de Reino de Castilla (tributo 150 oro/año)» en get_treaties")
	_check(_find_node(_ui.get_current_screen(), "VassalStatusLabel") != null and (_find_node(_ui.get_current_screen(), "VassalStatusLabel") as Label).visible, "vasallaje: VassalStatusLabel visible tras el tratado")
	_audit_enabled_buttons(_ui.get_current_screen(), "diplomacy_vasallaje_hecho")
	await _capture("r4_diplomacia_vasallaje.png", "Diplomacia → Vasallaje: Francia se ofrece vasalla de Castilla (potencia 55 vs 24 con el ejército inicial; ratio 2.29), aceptada 68/55, tratado «Vasallo de Reino de Castilla (tributo 150 oro/año)», apoyo 58→53 y 2 PG gastados")

	# =====================================================================
	# 11. Atacar Sur de Inglaterra (N1 sin defensores) → victoria, ocupación, guerra
	# =====================================================================
	await _press("BackButton")
	_check_screen("council")
	await _press("MinistryTab_military")
	await _press("Action_military_attack_Button")
	_check_screen("attack")
	_audit_enabled_buttons(_ui.get_current_screen(), "attack_paso1")
	_check(_find_node(_ui.get_current_screen(), "AttackTarget_region_inglaterra_sur_Button") != null, "ataque: Sur de Inglaterra listado como objetivo (sin defensores → N1)")
	await _press("AttackTarget_region_inglaterra_sur_Button")
	_check_screen("attack")
	_check(int(_ui.get_current_screen().call("get_active_step")) == 2, "ataque: PASO 2 declaración de guerra a Inglaterra")
	_audit_enabled_buttons(_ui.get_current_screen(), "attack_paso2")
	await _press("DeclareWarButton")
	_check_screen("attack")
	_check(int(_ui.get_current_screen().call("get_active_step")) == 3, "ataque: PASO 3 selección de ejércitos")
	_check(not _mil.are_at_war("france", "england"), "ataque: la guerra aún no se declaró antes de confirmar")
	await _press("AttackArmy_army_1_Button")
	await _press("AttackReviewButton")
	_check_screen("attack")
	_check(int(_ui.get_current_screen().call("get_active_step")) == 4, "ataque: PASO 4 confirmar")
	_audit_enabled_buttons(_ui.get_current_screen(), "attack_paso4")
	await _press("ConfirmAttackButton")
	_check_screen("battle")
	var battle_screen: BaseScreen = _ui.get_current_screen()
	_check(str(battle_screen.call("get_mode")) == "report", "ataque N1: pantalla de batalla en modo informe")
	_audit_enabled_buttons(battle_screen, "battle_n1")
	var n1_report: Dictionary = _mil.get_last_battle()
	_check(str(n1_report.get("type", "")) == "N1" and str(n1_report.get("winner", "")) == "france" and bool(n1_report.get("region_captured", false)), "ataque N1: victoria de Francia con región capturada")
	_check_eq(int(n1_report.get("round_count", -1)), 0, "ataque N1: victoria en 0 rondas (0 defensores)")
	_check(is_equal_approx(float(n1_report.get("attacker_power", 0.0)), 8.2), "ataque N1: poder atacante 8.20 (ruler Mando 74; comandante retirado)")
	_check(_mil.are_at_war("france", "england"), "ataque N1: guerra declarada con Inglaterra")
	_check_eq(_mil.get_region_owner("region_inglaterra_sur"), "france", "ataque N1: Sur de Inglaterra pasa a Francia")
	_check_eq(_state.prestige, 95, "ataque N1: prestigio 80→95 (+15)")
	_check_eq(_state.treasury, 7738, "ataque N1: tesoro 7710 + botín 28 = 7738")
	_check_eq(_engine.get_pg_remaining(), 25, "ataque N1: 2 PG de coste; el prestigio 95 eleva el máximo a 39 ⇒ 39−14=25 PG restantes")
	_check_eq(_engine.get_pg_max(), 39, "ataque N1: PG máximos 38→39 con el prestigio 95")
	_check_eq(_dip.get_support("france"), 49, "ataque N1: apoyo inmediato 53→49 (−4 por declarar guerra)")
	await _press("BattleContinueButton")
	_check_screen("map")
	_check(not _mil.has_active_battle(), "ataque N1: sin batalla activa tras continuar")

	# =====================================================================
	# 12. Fin de trimestre por UI → boletín con «Apoyo» (2 líneas), 5 categorías y Continuar
	# =====================================================================
	await _press("HudEndTurnButton", _ui.get_hud())
	_check_screen("confirm")
	_audit_enabled_buttons(_ui.get_current_screen(), "confirm")
	await _press("ConfirmButton")
	_check_screen("bulletin")
	var bulletin_screen: BaseScreen = _ui.get_current_screen()
	_check_eq(_state.year, 1337, "boletín: tras resolver Primavera 1337 sigue el año 1337")
	_check_eq(_state.quarter, 2, "boletín: el trimestre avanza a Q2 1337")
	# R7 §5: el mantenimiento del ejército inicial (10 + 2×3 = 16 oro/trimestre) se
	# suma al gasto: 7624 − 16 = 7608.
	_check_eq(_state.treasury, 7608, "R7: boletín: tesoro 7608 tras el cierre de Q1 (7624 − 16 de mantenimiento del ejército inicial)")
	_check_eq(_state.prestige, 95, "boletín: prestigio 95")
	_check_eq(_dip.get_support("france"), 58, "boletín: apoyo popular 58/100 tras resolver Q1")
	_check_eq(_engine.get_pg_remaining(), 39, "boletín: PG 39/39 (máximo elevado por prestigio 95)")
	_check_bulletin_categories()
	var bulletin_result: Dictionary = _current_bulletin_result()
	var support_lines: Array = []
	for c in (bulletin_result.get("categories", []) as Array):
		if typeof(c) == TYPE_DICTIONARY and str((c as Dictionary).get("id", "")) == "support":
			support_lines = (c as Dictionary).get("lines", [])
	_check_eq(support_lines.size(), 2, "boletín: categoría «Apoyo» con 2 líneas")
	_check(support_lines.size() == 2 and str(support_lines[1]) == "Apoyo popular: 58/100 (+8 este trimestre).", "boletín: línea «Apoyo popular: 58/100 (+8 este trimestre).»")
	var bulletin_text: String = "\n".join(_label_texts(bulletin_screen))
	_check(bulletin_text.contains("Ocupación: Sur de Inglaterra pasa a Reino de Francia."), "boletín: evento de ocupación de Sur de Inglaterra")
	_check(bulletin_text.contains("Guerra declarada entre Reino de Francia y Reino de Inglaterra."), "boletín: evento de guerra con Inglaterra")
	_check(bulletin_text.contains("Enlace dinástico: Juana casa con la Casa de Reino de Escocia."), "boletín: evento de enlace dinástico con Escocia")
	_check(bulletin_text.contains("Godofredo de Charny es gobernador de Normandía."), "boletín: evento de gobernador de Normandía")
	_check(bulletin_text.contains("Vasallaje: Reino de Castilla es tu señor"), "boletín: evento de vasallaje con Castilla")
	var continue_button: Button = _find_node(bulletin_screen, "ContinueButton") as Button
	_check(continue_button != null and continue_button.is_visible_in_tree() and continue_button.text == "Continuar", "boletín: ContinueButton visible («Continuar»)")
	_assert_in_viewport(continue_button, "ContinueButton del boletín")
	_audit_enabled_buttons(bulletin_screen, "bulletin_apoyo")
	await _capture("r4_boletin_apoyo.png", "Boletín trimestral (Primavera 1337): 5 categorías, «Apoyo» con «Apoyo popular: 58/100 (+8 este trimestre)» y eventos R4 de ocupación/guerra/enlace/gobernador/vasallaje; Continuar visible")
	await _press("ContinueButton")
	_check_screen("map")

	# =====================================================================
	# 13. Avanzar hasta la oferta de paz de Inglaterra (Q4 1338 → Q1 1339) y aceptarla
	# =====================================================================
	# Fixture QA: cerrar el año 1337 resolviendo Q4 para llegar antes al Q4 1338
	# (la IA solo envía ofertas al cerrar el año).
	_state.quarter = 4
	var offer_id: String = ""
	var offer_guard: int = 0
	while offer_id == "" and offer_guard < 14:
		_engine.end_turn()
		offer_guard += 1
		for ov in (_dip.get_offers_to("france") as Array):
			if typeof(ov) == TYPE_DICTIONARY and str((ov as Dictionary).get("kind", "")) == "peace" and str((ov as Dictionary).get("from", "")) == "england":
				offer_id = str((ov as Dictionary).get("id", ""))
	_check(offer_id != "", "paz: la IA de Inglaterra envía oferta de paz (offer_id=%s; %d cierres de trimestre)" % [offer_id, offer_guard])
	_check(_state.year == 1339 and _state.quarter == 1, "paz: oferta recibida en Q1 1339 (Primavera 1339)")
	_log("oferta de paz %s recibida en %d Q%d tras %d end_turn" % [offer_id, _state.year, _state.quarter, offer_guard])
	if offer_id != "":
		_ui.go_to("diplomacy", {"tab": "treaties"})
		await _settle(4)
		_check_screen("diplomacy")
		_check(_find_node(_ui.get_current_screen(), "OfferRow_%s" % offer_id) != null, "paz: OfferRow_%s presente en el resumen" % offer_id)
		_check(_find_node(_ui.get_current_screen(), "OfferAccept_%s_Button" % offer_id) != null and _find_node(_ui.get_current_screen(), "OfferReject_%s_Button" % offer_id) != null, "paz: botones OfferAccept/OfferReject de la oferta")
		var offers_text: String = "\n".join(_label_texts(_find_node(_ui.get_current_screen(), "OffersList")))
		_check(offers_text.contains("Reino de Inglaterra propone la paz"), "paz: la oferta muestra «Reino de Inglaterra propone la paz»")
		_audit_enabled_buttons(_ui.get_current_screen(), "diplomacy_oferta_paz")
		await _capture("r4_diplomacia_oferta.png", "Diplomacia → Resumen en Q1 1339: oferta recibida «Reino de Inglaterra propone la paz» con botones Aceptar/Rechazar, tratados con cuenta regresiva y relaciones")
		await _press("OfferAccept_%s_Button" % offer_id)
		_check_screen("diplomacy")
		var peace_feedback: Label = _find_node(_ui.get_current_screen(), "DiplomacyFeedback") as Label
		_check(peace_feedback != null and peace_feedback.visible and peace_feedback.text == _dip.text("screens.diplomacy.peace_ok", {"faction": "Reino de Inglaterra", "years": 5}), "paz: feedback «Paz firmada con Reino de Inglaterra: paz forzosa durante 5 años.»")
		_check(_dip.are_peace_forced("france", "england"), "paz: paz forzosa activa entre Francia e Inglaterra")
		_check(not _mil.are_at_war("france", "england"), "paz: sin guerra con Inglaterra tras firmar")
		var peaces: Array = _dip.get_peaces("france")
		var peace_found: bool = false
		for pv in peaces:
			if typeof(pv) == TYPE_DICTIONARY and str((pv as Dictionary).get("other", "")) == "england" and int((pv as Dictionary).get("years_remaining", 0)) == 5:
				peace_found = true
		_check(peace_found, "paz: tratado de paz forzosa con Inglaterra y 5 años de cuenta regresiva")
		var treaties_after_paz: String = "\n".join(_label_texts(_find_node(_ui.get_current_screen(), "TreatiesList")))
		_check(treaties_after_paz.contains("Paz forzosa con Reino de Inglaterra · 5 años"), "paz: resumen con «Paz forzosa con Reino de Inglaterra · 5 años»")
		_check(_find_node(_ui.get_current_screen(), "OfferRow_%s" % offer_id) == null, "paz: la oferta aceptada desaparece de la lista")
		_audit_enabled_buttons(_ui.get_current_screen(), "diplomacy_paz")
		await _capture("r4_diplomacia_paz.png", "Diplomacia → Resumen tras aceptar la oferta: «Paz firmada con Reino de Inglaterra: paz forzosa durante 5 años», tratado «Paz forzosa con Reino de Inglaterra · 5 años» y resto de tratados con cuenta regresiva")
	else:
		_fail("paz: no se recibió oferta de paz de Inglaterra en 14 cierres de trimestre")

	# Ayuda de diplomacy_peace (overlay con PASOS).
	await _press("DiplomacyTab_peace")
	await _press("DiplomacyHelpButton_Peace")
	_check_help("diplomacy_peace")
	var dip_help_text: Label = _find_node(_scene, "HelpText") as Label
	_check(dip_help_text != null and dip_help_text.text.contains("PASO 1") and dip_help_text.text.contains("PASO 2"), "ayuda de paz con PASO 1/PASO 2")
	_check(dip_help_text != null and dip_help_text.text.contains("paz forzosa de 5 años") and dip_help_text.text.contains("−20 de prestigio") and dip_help_text.text.contains("−30 de relación") and dip_help_text.text.contains("−10 de apoyo"), "ayuda de paz explica la paz forzosa de 5 años y las penalizaciones por romperla")
	_audit_enabled_buttons(_scene, "ayuda_diplomacy_peace")
	await _capture("r4_ayuda_diplomacia.png", "Ayuda contextual de Diplomacia → Paz (diplomacy_peace): PASO 1 objetivo en guerra, PASO 2 proponer paz (1 PG), paz forzosa 5 años y penalizaciones por romperla (−20 prestigio, −30 relación, −10 apoyo)")
	await _press("HelpCloseButton", _scene)

	# =====================================================================
	# 14. Romper la paz: atacar una región inglesa adyacente a una francesa
	# =====================================================================
	var pair: Array = _find_attack_pair()
	_check(pair.size() == 2, "paz rota: hay región inglesa adyacente a una francesa (%s)" % str(pair))
	var from_rid: String = str(pair[0]) if pair.size() == 2 else ""
	var target_rid: String = str(pair[1]) if pair.size() == 2 else ""
	var attack_aid: String = ""
	if from_rid != "":
		var a1: Dictionary = _mil.get_army("army_1")
		if not a1.is_empty() and str(a1.get("region", "")) == from_rid and not (a1.get("units", []) as Array).is_empty() and not bool(a1.get("moved", false)):
			attack_aid = "army_1"
		else:
			var sp: Dictionary = _mil.spawn_army("france", from_rid, ["teutonic_knights", "teutonic_knights", "teutonic_knights", "teutonic_knights"])
			attack_aid = str(sp.get("army_id", ""))
	_check(attack_aid != "", "paz rota: ejército disponible en %s para atacar %s (id=%s)" % [from_rid, target_rid, attack_aid])
	var before_break: Dictionary = {
		"prestige": _state.prestige,
		"relation": int(_dip.get_relation("france", "england")),
		"support": int(_dip.get_support("france")),
		"pg": _engine.get_pg_remaining(),
	}
	_log("romper paz: ataque %s desde %s con %s; antes=%s; objetivo tipo %s" % [target_rid, from_rid, attack_aid, str(before_break), _mil.battle_type_for(target_rid)])
	var warning_text: String = _dip.text("screens.diplomacy.peace_warning", {"prestige": 20, "relation": 30, "support": 10})
	_ui.go_to("attack", {"step": 1})
	await _settle(4)
	_check_screen("attack")
	var row_warn: Label = _find_node(_ui.get_current_screen(), "AttackTargetPeace_%s" % target_rid) as Label
	_check(row_warn != null and row_warn.visible and row_warn.text == warning_text, "paz rota: PASO 1 muestra el aviso de paz forzosa en el objetivo inglés")
	_audit_enabled_buttons(_ui.get_current_screen(), "attack_paz_paso1")
	await _press("AttackTarget_%s_Button" % target_rid)
	_check_screen("attack")
	_check(int(_ui.get_current_screen().call("get_active_step")) == 2, "paz rota: PASO 2 (declaración de guerra contra Inglaterra)")
	var attack_warning: Label = _find_node(_ui.get_current_screen(), "AttackPeaceWarning") as Label
	_check(attack_warning != null and attack_warning.is_visible_in_tree() and attack_warning.text == warning_text, "paz rota: AttackPeaceWarning visible en PASO 2 con el texto de screens.diplomacy.peace_warning")
	_check(attack_warning != null and attack_warning.text.contains("−20 de prestigio") and attack_warning.text.contains("−30 de relación") and attack_warning.text.contains("−10 de apoyo"), "paz rota: el aviso detalla −20 prestigio, −30 relación y −10 apoyo")
	_audit_enabled_buttons(_ui.get_current_screen(), "attack_paz_paso2")
	await _capture("r4_paz_rota_aviso.png", "Romper la paz (PASO 2): aviso AttackPeaceWarning «Romper la paz forzosa: −20 de prestigio, −30 de relación y −10 de apoyo» antes de declarar la guerra a Inglaterra")
	await _press("DeclareWarButton")
	_check_screen("attack")
	_check(int(_ui.get_current_screen().call("get_active_step")) == 3, "paz rota: PASO 3 ejércitos")
	await _press("AttackArmy_%s_Button" % attack_aid)
	await _press("AttackReviewButton")
	_check_screen("attack")
	_check(int(_ui.get_current_screen().call("get_active_step")) == 4, "paz rota: PASO 4 confirmar")
	attack_warning = _find_node(_ui.get_current_screen(), "AttackPeaceWarning") as Label
	_check(attack_warning != null and attack_warning.is_visible_in_tree() and attack_warning.text == warning_text, "paz rota: AttackPeaceWarning visible en PASO 4 (antes de confirmar)")
	_audit_enabled_buttons(_ui.get_current_screen(), "attack_paz_paso4")
	await _capture("r4_paz_rota.png", "Romper la paz (PASO 4, confirmar): aviso AttackPeaceWarning con −20 prestigio, −30 relación y −10 apoyo; ataque a %s desde %s con %s durante la paz forzosa" % [target_rid, from_rid, attack_aid])
	await _press("ConfirmAttackButton")
	_check_screen("battle")
	if _mil.has_active_battle():
		_audit_enabled_buttons(_ui.get_current_screen(), "battle_paz_rota_tactical")
		await _press("BattleAutoButton")
		_check_screen("battle")
	battle_screen = _ui.get_current_screen()
	_audit_enabled_buttons(battle_screen, "battle_paz_rota_resultado")
	var break_report: Dictionary = _mil.get_last_battle()
	_check(str(break_report.get("id", "")) != "" and str(break_report.get("type", "")) != "", "paz rota: batalla resuelta con informe (%s)" % str(break_report.get("type", "")))
	_check(not _dip.are_peace_forced("france", "england"), "paz rota: la paz forzosa con Inglaterra desaparece")
	_check(_mil.are_at_war("france", "england"), "paz rota: guerra de nuevo activa con Inglaterra")
	_check_eq(_dip.get_relation("france", "england"), int(before_break["relation"]) - 30, "paz rota: relación con Inglaterra %d→%d (−30)" % [int(before_break["relation"]), int(before_break["relation"]) - 30])
	_check_eq(_dip.get_support("france"), int(before_break["support"]) - 14, "paz rota: apoyo popular %d→%d (−10 por romper la paz, −4 por declarar la guerra)" % [int(before_break["support"]), int(before_break["support"]) - 14])
	var break_won: bool = bool(break_report.get("attacker_won", false))
	var break_captured: bool = bool(break_report.get("region_captured", false))
	var expected_prestige_break: int = int(before_break["prestige"]) - 20 + (15 if (break_won and break_captured) else (-10 if not break_won else 0))
	_check_eq(_state.prestige, expected_prestige_break, "paz rota: prestigio %d→%d (−20 por romper la paz%s)" % [int(before_break["prestige"]), expected_prestige_break, "; +15 por capturar la región" if (break_won and break_captured) else ("; −10 por derrota" if not break_won else "")])
	var break_support: int = _dip.get_support("france")
	var break_max_base: int = 30 + int(int(_state.prestige) / 10)  # 30 + floor(prestigio/10)
	var break_pg_max_expected: int = break_max_base - (2 if break_support < 25 else 0)
	_check_eq(_engine.get_pg_max(), break_pg_max_expected, "paz rota: el apoyo %d (%s) %s PG máximos (%d→%d por la penalización)" % [break_support, "<25" if break_support < 25 else "≥25", "penaliza −2" if break_support < 25 else "no penaliza", break_max_base, break_pg_max_expected])
	_check_eq(_engine.get_pg_remaining(), break_pg_max_expected - 2, "paz rota: atacar gasta 2 PG y el máximo queda en %d ⇒ %d PG restantes (antes %d/%d)" % [break_pg_max_expected, break_pg_max_expected - 2, break_max_base, break_max_base])
	_check_eq(_engine.get_pg_remaining(), _engine.get_pg_max() - 2, "paz rota: PG gastados en el trimestre = 2 (solo el ataque)")
	_log("paz rota: informe=%s; ganó=%s capturó=%s; prestigio=%d relación=%d apoyo=%d" % [str(break_report.get("type", "")), str(break_won), str(break_captured), _state.prestige, _dip.get_relation("france", "england"), _dip.get_support("france")])
	await _press("BattleContinueButton")
	_check_screen("map")

	# Boletín del trimestre con el evento «rompe la paz con».
	await _press("HudEndTurnButton", _ui.get_hud())
	_check_screen("confirm")
	await _press("ConfirmButton")
	_check_screen("bulletin")
	var break_bulletin_text: String = "\n".join(_label_texts(_ui.get_current_screen()))
	_check(break_bulletin_text.contains("rompe la paz con Reino de Inglaterra"), "paz rota: boletín del trimestre con el evento «rompe la paz con Reino de Inglaterra»")
	_check(break_bulletin_text.contains("−20 de prestigio") and break_bulletin_text.contains("−30 de relación") and break_bulletin_text.contains("−10 de apoyo"), "paz rota: boletín con las penalizaciones −20 prestigio, −30 relación, −10 apoyo")
	_check_bulletin_categories()
	_audit_enabled_buttons(_ui.get_current_screen(), "bulletin_paz_rota")
	await _capture("r4_paz_rota_boletin.png", "Boletín tras romper la paz: evento «Reino de Francia rompe la paz con Reino de Inglaterra: −20 de prestigio, −30 de relación y −10 de apoyo», con las 5 categorías y Continuar")
	await _press("ContinueButton")
	_check_screen("map")

	# Resumen de Diplomacia tras la ruptura: relación −30 y sin tratado de paz.
	await _press("HudCouncilButton", _ui.get_hud())
	_check_screen("council")
	await _press("MinistryTab_diplomacy")
	await _press("Action_diplomacy_peace_Button")
	_check_screen("diplomacy")
	_check(_ui.get_current_screen().call("get_active_tab") == "peace", "paz rota: Diplomacia → Paz tras la ruptura")
	_audit_enabled_buttons(_ui.get_current_screen(), "diplomacy_paz_tras_ruptura")
	await _press("DiplomacyTab_treaties")
	_check_text_contains("Relation_england_Label", "relación %d" % (int(before_break["relation"]) - 30), "resumen tras ruptura: Inglaterra con la relación penalizada (%d)" % (int(before_break["relation"]) - 30))
	_check_text_contains("Relation_england_Label", "En guerra", "resumen tras ruptura: Inglaterra marcada «En guerra»")
	var treaties_after_break: String = "\n".join(_label_texts(_find_node(_ui.get_current_screen(), "TreatiesList")))
	_check(not treaties_after_break.contains("Paz forzosa con Reino de Inglaterra"), "resumen tras ruptura: ya no hay tratado de paz con Inglaterra")
	var casus_after: Label = _find_node(_ui.get_current_screen(), "CasusBelliLabel") as Label
	_check(casus_after != null and not casus_after.visible, "resumen tras ruptura: CasusBelliLabel oculto (el casus belli lo gana Inglaterra contra Francia, no el jugador)")
	_check(not (_dip.get_casus_belli("england", "france") as Dictionary).is_empty(), "paz rota: Inglaterra gana casus belli contra Francia (peace_broken)")
	_audit_enabled_buttons(_ui.get_current_screen(), "diplomacy_tras_ruptura")
	await _capture("r4_diplomacia_tras_ruptura.png", "Diplomacia → Resumen tras romper la paz: Inglaterra «En guerra» con la relación penalizada (−30), sin tratado de paz y con casus belli de Inglaterra contra Francia")

	# =====================================================================
	# 15. Herencia: Q4 con el gobernante a los 85 años → nueva gobernante Juana
	# =====================================================================
	var q4_guard: int = 0
	while _state.quarter != 4 and q4_guard < 8:
		_engine.end_turn()
		q4_guard += 1
	_check_eq(_state.quarter, 4, "herencia: en Q4 tras avanzar %d trimestres" % q4_guard)
	var old_ruler: Dictionary = _fam.get_ruler("france")
	var old_name: String = str(old_ruler.get("name", ""))
	var heir_before: Dictionary = _fam.get_heir("france")
	_check(not heir_before.is_empty() and str(heir_before.get("name", "")) == "Juana", "herencia: heredera prevista Juana (Mando esperado %d)" % int(heir_before.get("command", 0)))
	_state.dynasty["factions"]["france"]["ruler"]["age"] = 85
	var inherit_result: Dictionary = _engine.end_turn()
	var new_ruler: Dictionary = _fam.get_ruler("france")
	var new_name: String = str(new_ruler.get("name", ""))
	var new_command: int = int(new_ruler.get("command", 0))
	_check(new_name != old_name and new_name == "Juana", "herencia: el gobernante cambia de %s a Juana" % old_name)
	_check(new_name == str(heir_before.get("name", "")), "herencia: hereda la heredera prevista (Juana)")
	_check_eq(_state.year, 1340, "herencia: el año avanza a 1340")
	_check_eq(_state.quarter, 1, "herencia: el trimestre vuelve a Q1")
	_check_eq(_fam.get_ruler_portrait_path("france"), "", "herencia: Juana no tiene retrato TSB (get_ruler_portrait_path vacío)")
	_check_eq(_mil.get_commander_portrait_path("france"), "", "herencia: Military.get_commander_portrait_path vacío tras heredar")
	_check_eq(_mil.get_commander_name("france"), "Juana", "herencia: Military.get_commander_name = Juana")
	_check_eq(_mil.get_commander_command("france"), new_command, "herencia: Military.get_commander_command coincide con el Mando nuevo (%d)" % new_command)
	_check_eq(new_command, 57, "herencia: Mando nuevo de Juana = 57 (cortesana, 21 años)")
	_check(int(new_ruler.get("age", 0)) == 21, "herencia: Juana tiene 21 años en 1340")
	var inherit_events: Array = []
	for c in (inherit_result.get("categories", []) as Array):
		if typeof(c) == TYPE_DICTIONARY and str((c as Dictionary).get("id", "")) == "events":
			inherit_events = (c as Dictionary).get("lines", [])
	var inherit_events_text: String = "\n".join(inherit_events)
	_check(inherit_events_text.contains("Muere el gobernante Felipe VI de Valois de Reino de Francia a los 86 años."), "herencia: evento de muerte del gobernante (86 años)")
	_check(inherit_events_text.contains("Juana sucede en el trono de Reino de Francia con Mando 57."), "herencia: evento de sucesión «Juana sucede en el trono de Reino de Francia con Mando 57.»")

	# Mapa con la nueva gobernante: iniciales dinámicas en lugar del retrato y Mando nuevo.
	_ui.go_to("map")
	await _settle(4)
	_check_screen("map")
	_check(_find_node(_ui.get_current_screen(), "RulerPortrait") != null, "herencia/mapa: panel del gobernante presente")
	_check(_find_node(_ui.get_current_screen(), "PortraitTexture") == null, "herencia/mapa: sin retrato TSB para Juana (PortraitTexture ausente)")
	var initials_label: Label = _find_node(_ui.get_current_screen(), "PortraitInitialsLabel") as Label
	_check(initials_label != null and initials_label.text == "J", "herencia/mapa: iniciales dinámicas del nombre nuevo («J» para Juana, no «FV»)")
	_check(_find_node(_ui.get_current_screen(), "PortraitPlaceholder") != null, "herencia/mapa: placeholder de iniciales visible")
	_expect_text_node("RulerNameLabel", "Juana", "herencia/mapa: RulerNameLabel = Juana")
	_expect_text_node("RulerMetaLabel", "Monarca de Reino de Francia · Mando 57", "herencia/mapa: RulerMetaLabel con el Mando nuevo 57")
	_audit_enabled_buttons(_ui.get_current_screen(), "map_herencia")
	await _capture("r4_herencia_mapa.png", "Mapa tras la herencia (1340 Q1): nueva gobernante Juana (sin retrato TSB; iniciales dinámicas «J»), RulerMetaLabel «Monarca de Reino de Francia · Mando 57»; Felipe VI falleció a los 86 años")

	# Boletín/crónica de la sucesión.
	_ui.go_to("bulletin", {"bulletin": inherit_result})
	await _settle(4)
	_check_screen("bulletin")
	var inherit_bulletin_text: String = "\n".join(_label_texts(_ui.get_current_screen()))
	_check(inherit_bulletin_text.contains("Muere el gobernante Felipe VI de Valois"), "herencia/boletín: línea de muerte del gobernante")
	_check(inherit_bulletin_text.contains("Juana sucede en el trono de Reino de Francia con Mando 57."), "herencia/boletín: línea de sucesión de Juana")
	_check(_find_node(_ui.get_current_screen(), "ContinueButton") != null, "herencia/boletín: ContinueButton presente")
	_audit_enabled_buttons(_ui.get_current_screen(), "bulletin_herencia")
	await _capture("r4_herencia_boletin.png", "Boletín del cierre de 1339: «Muere el gobernante Felipe VI de Valois de Reino de Francia a los 86 años» y «Juana sucede en el trono de Reino de Francia con Mando 57»; 5 categorías y Continuar")

	# =====================================================================
	# 16. Muestra R1: Familia y Diplomacia deshabilitadas con aviso
	# =====================================================================
	_engine.start_new_game("francia", 1337, "principiante")
	_ui.enter_game()
	_ui.go_to("council", {"ministry": "family"})
	await _settle(4)
	_check_screen("council")
	_check(not _state.is_campaign, "muestra R1: partida fuera de la campaña")
	_check(_ui.get_current_screen().call("get_active_ministry_id") == "family", "muestra R1: pestaña Familia del Consejo")
	var fam_note: Label = _find_node(_ui.get_current_screen(), "FamilyUnavailableNote") as Label
	_check(fam_note != null and fam_note.visible and fam_note.text == _fam.text("council.family.unavailable"), "muestra R1: aviso council.family.unavailable visible")
	var fam_r1_disabled: int = 0
	for key in ["family_marriage", "family_educate", "family_tree"]:
		var r1_button: Button = _find_node(_ui.get_current_screen(), "Action_%s_Button" % key) as Button
		if r1_button != null and r1_button.disabled and r1_button.text.contains("Solo campaña Dos Coronas"):
			fam_r1_disabled += 1
	_check_eq(fam_r1_disabled, 3, "muestra R1: las 3 acciones de Familia deshabilitadas con aviso de campaña")
	_audit_enabled_buttons(_ui.get_current_screen(), "council_familia_muestra_r1")
	await _capture("r4_consejo_muestra_r1.png", "Muestra R1 (no campaña): Consejo → Familia con las 3 acciones deshabilitadas («Solo campaña Dos Coronas») y el aviso council.family.unavailable")
	await _press("MinistryTab_diplomacy")
	_check(_ui.get_current_screen().call("get_active_ministry_id") == "diplomacy", "muestra R1: pestaña Diplomacia del Consejo")
	var dip_note: Label = _find_node(_ui.get_current_screen(), "DiplomacyUnavailableNote") as Label
	_check(dip_note != null and dip_note.visible and dip_note.text == _dip.text("council.diplomacy.unavailable"), "muestra R1: aviso council.diplomacy.unavailable visible")
	var dip_r1_disabled: int = 0
	for key in ["diplomacy_alliance", "diplomacy_tribute", "diplomacy_vassal", "diplomacy_bribe", "diplomacy_peace"]:
		var r1_dip_button: Button = _find_node(_ui.get_current_screen(), "Action_%s_Button" % key) as Button
		if r1_dip_button != null and r1_dip_button.disabled and r1_dip_button.text.contains("Solo campaña Dos Coronas"):
			dip_r1_disabled += 1
	_check_eq(dip_r1_disabled, 5, "muestra R1: las 5 acciones de Diplomacia deshabilitadas con aviso de campaña")
	var gov_r1: Button = _find_node(_ui.get_current_screen(), "GovernmentButton") as Button
	_check(gov_r1 != null and gov_r1.disabled, "muestra R1: GovernmentButton deshabilitado")
	_audit_enabled_buttons(_ui.get_current_screen(), "council_diplomacia_muestra_r1")
	await _capture("r4_consejo_muestra_r1_diplomacia.png", "Muestra R1 (no campaña): Consejo → Diplomacia con las 5 acciones y GovernmentButton deshabilitados y el aviso council.diplomacy.unavailable")

	# =====================================================================
	# Cierre: manifest, SHA256SUMS y verificación de capturas mínimas
	# =====================================================================
	_write_capture_manifests()
	_check(FileAccess.file_exists(EVIDENCE_DIR + "capture_manifest.json"), "capture_manifest.json de R4 escrito")
	_check(FileAccess.file_exists(EVIDENCE_DIR + "SHA256SUMS"), "SHA256SUMS de R4 escrito")
	_check(_captures.size() >= MIN_CAPTURES.size(), "UI smoke R4 con al menos %d capturas (%d)" % [MIN_CAPTURES.size(), _captures.size()])
	for fname in MIN_CAPTURES:
		_check(_captures.has(str(fname)), "captura mínima presente: %s" % str(fname))
	await _settle(6)
	print("")
	print("=== R4 UI SMOKE SUMMARY ===")
	print("PASS=%d FAIL=%d CAPTURES=%d" % [_passed, _failed, _captures.size()])
	if _failed > 0:
		for failure in _failures:
			print("FAILED: " + failure)
		print("GK2F_R4_UI_SMOKE_FAILED")
		get_tree().quit(1)
		return
	print("GK2F_R4_UI_SMOKE_OK captures=%d" % _captures.size())
	get_tree().quit(0)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _log(message: String) -> void:
	print("[R4_UI_SMOKE] " + message)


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
	if typeof(a) == TYPE_ARRAY and typeof(b) == TYPE_ARRAY:
		var aa: Array = a
		var bb: Array = b
		if aa.size() != bb.size():
			return false
		for i in range(aa.size()):
			if not _equal(aa[i], bb[i]):
				return false
		return true
	if typeof(a) == TYPE_DICTIONARY and typeof(b) == TYPE_DICTIONARY:
		var da: Dictionary = a
		var db: Dictionary = b
		if da.size() != db.size():
			return false
		for k in da.keys():
			if not db.has(k) or not _equal(da[k], db[k]):
				return false
		return true
	return a == b


func _fail(message: String) -> void:
	_check(false, message)


func _settle(frames: int = 2) -> void:
	for i in range(frames):
		await get_tree().process_frame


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


func _is_internal_button(node: Node, scope: Node) -> bool:
	var p: Node = node.get_parent()
	while p != null and p != scope:
		if p is SpinBox or p is OptionButton:
			return true
		p = p.get_parent()
	return false


func _collect_buttons(root: Node, out: Array) -> void:
	if root == null:
		return
	if root is Button and not (root is OptionButton):
		out.append(root)
	for child in root.get_children():
		_collect_buttons(child, out)


func _audit_enabled_buttons(scope: Node, label: String) -> void:
	var buttons: Array = []
	_collect_buttons(scope, buttons)
	var enabled_count: int = 0
	var dead: Array[String] = []
	for entry in buttons:
		var button: Button = entry as Button
		if button == null or button.disabled:
			continue
		if _is_internal_button(button, scope):
			continue
		enabled_count += 1
		if button.pressed.get_connections().is_empty():
			dead.append(str(button.name))
	_check(dead.is_empty(), "%s: cero botones habilitados sin conexión (%d habilitados%s)" % [label, enabled_count, "" if dead.is_empty() else "; muertos=" + ", ".join(dead)])


func _check_screen(screen_id: String) -> void:
	var actual: String = _ui.get_current_screen_id()
	_check(actual == screen_id, "pantalla actual = %s (fue %s)" % [screen_id, actual])


func _expect_hud(expected: String) -> void:
	var hud_label: Label = _find_node(_ui.get_hud(), "HUDLabel") as Label
	_check(hud_label != null and hud_label.text == expected, "HUD exacto: %s" % expected)


func _expect_text_node(node_name: String, expected: String, message: String) -> void:
	var node: Label = _find_node(_ui.get_current_screen(), node_name) as Label
	_check(node != null, "%s: nodo %s presente" % [message, node_name])
	if node != null:
		_check(node.text == expected, "%s%s" % [message, "" if node.text == expected else " (actual=%s esperado=%s)" % [node.text, expected]])


func _check_text_contains(node_name: String, needle: String, message: String) -> void:
	var node: Label = _find_node(_ui.get_current_screen(), node_name) as Label
	_check(node != null and node.text.contains(needle), "%s%s" % [message, "" if node != null and node.text.contains(needle) else " (nodo=%s texto=%s)" % [str(node != null), (node.text if node != null else "<ausente>")]])


func _check_button_contains(button_name: String, needle: String, message: String) -> void:
	var node: Button = _find_node(_ui.get_current_screen(), button_name) as Button
	_check(node != null and node.text.contains(needle), "%s%s" % [message, "" if node != null and node.text.contains(needle) else " (botón=%s texto=%s)" % [str(node != null), (node.text if node != null else "<ausente>")]])


func _assert_in_viewport(node: Node, label: String) -> void:
	if node == null or not (node is Control):
		_fail("viewport: nodo %s ausente" % label)
		return
	var c: Control = node as Control
	var in_tree_visible: bool = c.is_visible_in_tree()
	var rect: Rect2 = c.get_global_rect()
	var inside: bool = rect.position.x >= -1.0 and rect.position.y >= -1.0 and rect.end.x <= float(RESOLUTION.x) + 1.0 and rect.end.y <= float(RESOLUTION.y) + 1.0
	_check(in_tree_visible and inside and rect.size.x > 4.0 and rect.size.y > 4.0, "viewport: %s visible y dentro de 1920x1080 (rect=%s%s)" % [label, str(rect), "" if in_tree_visible else ", oculto"])


func _check_help(expected_context: String) -> void:
	_check(_ui.is_help_open(), "ayuda abierta para %s" % expected_context)
	_check(_ui.get_open_help_context() == expected_context, "contexto de ayuda = %s" % expected_context)
	var title_label: Label = _find_node(_scene, "HelpTitle") as Label
	var text_label: Label = _find_node(_scene, "HelpText") as Label
	_check(title_label != null and title_label.text == _ui.get_help_title(expected_context), "título de ayuda %s" % expected_context)
	_check(text_label != null and text_label.text == _ui.get_help_text(expected_context), "texto de ayuda %s" % expected_context)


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
	print("[R4_UI_SMOKE] press %s" % button_name)
	button.pressed.emit()
	await _settle(3)
	return true


func _click_map_region(map_view: MapView, local_position: Vector2) -> void:
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = local_position
	map_view._gui_input(click)
	await _settle(2)


func _current_bulletin_result() -> Dictionary:
	var screen: BaseScreen = _ui.get_current_screen()
	if screen == null:
		return {}
	var value: Variant = screen.get("_result")
	return value if typeof(value) == TYPE_DICTIONARY else {}


func _collect_labels(root: Node, out: Array) -> void:
	if root == null:
		return
	if root is Label:
		out.append((root as Label).text)
	for child in root.get_children():
		_collect_labels(child, out)


func _label_texts(root: Node) -> Array:
	var out: Array = []
	_collect_labels(root, out)
	return out


func _check_bulletin_categories() -> void:
	var labels: Array = []
	_collect_labels(_ui.get_current_screen(), labels)
	var text: String = "\n".join(labels)
	for title in ["Ingresos y gastos", "Apoyo", "Acciones", "Corte", "Eventos"]:
		_check(text.contains(str(title)), "boletín muestra categoría %s" % str(title))


## Busca una pareja (región francesa, región inglesa adyacente) para romper la
## paz. Prefiere objetivos N1/N2 (sin batalla táctica) si existen.
func _find_attack_pair() -> Array:
	var fallback: Array = []
	var owned: Array = _state.get_owned_region_ids("france").duplicate()
	owned.sort()
	for rid_var in owned:
		var rid: String = str(rid_var)
		var region: Dictionary = _state.get_region(rid)
		for adj_var in (region.get("adjacent", []) as Array):
			var adj: String = str(adj_var)
			var target: Dictionary = _state.get_region(adj)
			if str(target.get("faction", "")) != "england":
				continue
			if fallback.is_empty():
				fallback = [rid, adj]
			var btype: String = _mil.battle_type_for(adj)
			if btype == "N1" or btype == "N2":
				return [rid, adj]
	return fallback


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
		"phase": "R4",
		"captured_by": "tests/ui_smoke_r4.gd (SubViewport 1920x1080 del árbol real de escena y autoloads)",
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
	print("[R4_UI_SMOKE] manifest: %d captures; UTC=%s" % [entries.size(), utc_now])
