extends Node
## UI smoke R3 — recorrido real de la UI (R1/R2 + Militar y batallas R3) y
## capturas 1920×1080 en docs/qa/evidence/r3/ (nunca en r1/r2).
## Uso: Godot --path . --resolution 640x360 --position 40,40 res://tests/ui_smoke_r3.tscn

const RESOLUTION := Vector2i(1920, 1080)
const EVIDENCE_DIR := "res://docs/qa/evidence/r3/"
const R3_PATHS := ["res://ui/screens/recruit_screen.gd", "res://ui/screens/army_screen.gd", "res://ui/screens/army_move_screen.gd", "res://ui/screens/attack_screen.gd", "res://ui/screens/battle_screen.gd"]

var _viewport: SubViewport
var _scene: Control
var _ui: UIManager
var _engine: TurnEngine
var _state: GameState
var _save: SaveManager
var _eco: EconomySystem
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
	_eco = get_node_or_null("/root/Economy") as EconomySystem
	_mil = get_node_or_null("/root/Military") as MilitarySystem
	if _ui == null or _engine == null or _state == null or _save == null or _eco == null or _mil == null:
		print("GK2F_R3_UI_SMOKE_FAIL: autoloads ausentes")
		get_tree().quit(1)
		return
	_save.clear_all_saves()
	_viewport = SubViewport.new()
	_viewport.size = RESOLUTION
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_viewport.disable_3d = true
	add_child(_viewport)
	# R5: el arranque real muestra la intro antes del menú; este smoke R3 valida
	# el menú como pantalla inicial, así que desactiva la intro explícitamente
	# (sin relajar ninguna aserción).
	_ui.intro_enabled = false
	var scene_resource: PackedScene = load("res://scenes/main.tscn")
	_scene = scene_resource.instantiate() as Control
	_viewport.add_child(_scene)
	await _settle(4)
	_log("R3 UI_SMOKE start; viewport=%s screen=%s" % [str(_viewport.get_texture().get_size()), _ui.get_current_screen_id()])
	_check(_ui.get_current_screen_id() == "main_menu", "pantalla inicial main_menu")
	_check(not _ui.in_game, "HUD oculto fuera de partida")
	_check(R3_PATHS.all(func(p: String) -> bool: return ResourceLoader.exists(p)), "las 5 pantallas nuevas de R3 existen")

	# =====================================================================
	# 1. Menú → Nueva partida → mapa (47 regiones, HUD, retrato del soberano)
	# =====================================================================
	await _press("NewGameButton")
	_check_screen("new_game")
	_audit_enabled_buttons(_ui.get_current_screen(), "new_game_r3")
	var seed_input: LineEdit = _find_node(_ui.get_current_screen(), "SeedInput") as LineEdit
	_check(seed_input != null and seed_input.text == "1337", "semilla inicial 1337")
	await _press("StartGameButton")
	_check_screen("map")
	_check(_ui.in_game, "partida iniciada activa HUD")
	_check(_state.is_campaign, "la nueva partida inicia la campaña TSB-2")
	_check(_state.regions.size() == 47, "campaña con 47 regiones")
	_check(_state.get_owned_region_count() == 6, "Reino de Francia posee 6 regiones")
	_check(_state.year == 1337 and _state.quarter == 1, "nueva partida en Primavera 1337")
	_check(_state.treasury == 8000 and _state.prestige == 80, "tesoro inicial 8000 y prestigio 80")
	_expect_hud("Primavera 1337 — Tesoro: 8000 oro — PG: 38/38")
	_audit_enabled_buttons(_ui.get_hud(), "HUD")
	_audit_enabled_buttons(_ui.get_current_screen(), "map")
	var map_view: MapView = _find_node(_ui.get_current_screen(), "MapView") as MapView
	_check(map_view != null, "MapView presente en el mapa de campaña")
	_check(map_view != null and map_view.regions.size() == 47, "MapView carga las 47 regiones de campaña")
	_check(map_view != null and map_view.factions.size() == 14, "MapView carga las 14 facciones de campaña")
	# Retrato real del soberano TSB, nombre y Mando (sin placeholder «FV»).
	var portrait_tex: TextureRect = _find_node(_ui.get_current_screen(), "PortraitTexture") as TextureRect
	_check(portrait_tex != null and portrait_tex.texture != null, "mapa: retrato TSB del soberano presente con textura")
	_check(portrait_tex != null and portrait_tex.texture != null and portrait_tex.texture.get_width() == 256 and portrait_tex.texture.get_height() == 256, "mapa: retrato del soberano 256×256")
	_check(portrait_tex != null and portrait_tex.is_visible_in_tree(), "mapa: retrato del soberano visible")
	_check(_find_node(_ui.get_current_screen(), "PortraitInitialsLabel") == null, "mapa: el placeholder de iniciales «FV» ya no está en el árbol")
	_check(_find_node(_ui.get_current_screen(), "PortraitPlaceholder") == null, "mapa: no se usa el placeholder de retrato")
	var ruler_name: Label = _find_node(_ui.get_current_screen(), "RulerNameLabel") as Label
	_check(ruler_name != null and ruler_name.text == "Felipe VI de Valois", "mapa: nombre del soberano Felipe VI de Valois")
	var ruler_meta: Label = _find_node(_ui.get_current_screen(), "RulerMetaLabel") as Label
	_check(ruler_meta != null and ruler_meta.text == "Monarca de Reino de Francia · Mando 74", "mapa: línea de gobernante con facción y Mando 74")
	var army_badge: Label = _find_node(_ui.get_current_screen(), "RulerArmyBadgeLabel") as Label
	_check(army_badge != null and army_badge.text == "Ejércitos: 0 · Guarniciones: 0", "mapa: insignia militar de ejércitos/guarniciones")
	_check(str(_mil.get_commander_portrait_path("france")) == "res://content/tsb/art/portraits/philippe_vi_de_valois.png", "Military expone el retrato transferido de Francia")
	await _capture("r3_mapa_campana_1337.png", "Mapa de la campaña Dos Coronas 1337 (47 regiones) con el retrato TSB del soberano Felipe VI de Valois, su Mando 74 y el HUD inicial")

	# Clic real por geometría: región ajena y región propia.
	var map_screen: BaseScreen = _ui.get_current_screen()
	if map_view != null:
		await _settle(2)
		await _click_map_region(map_view, map_view.get_region_view_center("region_londres"))
		_check(map_screen.call("get_selected_region_id") == "region_londres", "clic real en el mapa selecciona Londres (Inglaterra)")
		var faction_enemy: Label = _find_node(map_screen, "RegionFactionLabel") as Label
		_check(faction_enemy != null and faction_enemy.text.contains("Reino de Inglaterra"), "ficha muestra la facción ajena (Reino de Inglaterra)")
		await _click_map_region(map_view, map_view.get_region_view_center("region_borgona"))
		_check(map_screen.call("get_selected_region_id") == "region_borgona", "clic real en el mapa selecciona Borgoña (Francia)")
		var faction_own: Label = _find_node(map_screen, "RegionFactionLabel") as Label
		_check(faction_own != null and faction_own.text.contains("Reino de Francia"), "ficha muestra Reino de Francia como dueña")
		var treasure_own: Label = _find_node(map_screen, "RegionTreasureLabel") as Label
		_check(treasure_own != null and treasure_own.visible and treasure_own.text.contains("8000 oro"), "tesoro propio 8000 oro visible en la ficha")

	# Consejero ON/OFF en mapa.
	var advisor_before: PanelContainer = _find_node(_ui.get_current_screen(), "AdvisorPanel") as PanelContainer
	_check(advisor_before != null and advisor_before.visible, "Consejero visible por defecto en el mapa")
	await _press("HudAdvisorButton", _ui.get_hud())
	_check(_ui.advisor_enabled == false and _state.advisor_enabled == false, "HUD toggle desactiva Consejero en UI y State")
	await _press("HudAdvisorButton", _ui.get_hud())
	_check(_ui.advisor_enabled == true and _state.advisor_enabled == true, "HUD toggle reactiva Consejero")

	# =====================================================================
	# 2. Consejo: Militar habilitado (4 acciones), Economía operativa,
	#    Familia/Diplomacia deshabilitadas, hoja de ruta y ayuda.
	# =====================================================================
	await _press("HudCouncilButton", _ui.get_hud())
	_check_screen("council")
	_check(_ui.get_current_screen().call("get_active_ministry_id") == "family", "el Consejo abre en Familia")
	_audit_enabled_buttons(_ui.get_current_screen(), "council_familia_r3")
	var family_buttons: Array = []
	_collect_buttons(_find_node(_ui.get_current_screen(), "ActionsList"), family_buttons)
	_check(family_buttons.size() >= 3, "Familia lista al menos 3 acciones")
	var family_disabled_ok: bool = true
	for entry in family_buttons:
		var family_button: Button = entry as Button
		if family_button == null or not family_button.disabled or not family_button.text.contains("Deshabilitada en R1") or not family_button.text.contains("R4"):
			family_disabled_ok = false
	_check(family_disabled_ok, "Familia sigue deshabilitada y etiquetada R4")

	await _press("MinistryTab_military")
	_check(_ui.get_current_screen().call("get_active_ministry_id") == "military", "pestaña Militar activa")
	var ministry_title: Label = _find_node(_ui.get_current_screen(), "MinistryTitle") as Label
	_check(ministry_title != null and ministry_title.text == "Militar", "título del ministerio Militar")
	var ministry_summary: Label = _find_node(_ui.get_current_screen(), "MinistrySummary") as Label
	_check(ministry_summary != null and ministry_summary.text == _mil.text("council.military.summary"), "resumen del ministerio Militar desde es.json")
	var mil_actions: Array = _mil.get_council_actions()
	_check(mil_actions.size() == 4, "Military.get_council_actions() devuelve 4 acciones")
	var expected_mil_actions: Dictionary = {"military_recruit": "Reclutar tropas", "military_armies": "Ejércitos", "military_move": "Mover ejército", "military_attack": "Atacar"}
	var mil_enabled: int = 0
	for key in expected_mil_actions.keys():
		var action_button: Button = _find_node(_ui.get_current_screen(), "Action_%s_Button" % str(key)) as Button
		_check(action_button != null and not action_button.disabled and action_button.pressed.get_connections().size() > 0, "acción militar habilitada: %s" % str(key))
		if action_button != null:
			mil_enabled += 1
			_check(action_button.text == str(expected_mil_actions[key]), "acción militar '%s' con etiqueta '%s'" % [str(key), str(expected_mil_actions[key])])
			var row: Node = action_button.get_parent()
			var row_has_description: bool = false
			for child in row.get_children():
				if child is Label and (child as Label).text.strip_edges() != "":
					row_has_description = true
			_check(row_has_description, "acción militar '%s' muestra descripción" % str(key))
	_check(mil_enabled == 4, "las 4 acciones militares están habilitadas en campaña")
	_check(_find_node(_ui.get_current_screen(), "Action_military_train_Button") == null and _find_node(_ui.get_current_screen(), "Action_military_command_Button") == null, "no aparecen acciones militares obsoletas (entrenar/comandante)")
	_audit_enabled_buttons(_ui.get_current_screen(), "council_militar")
	var roadmap_text: String = "\n".join(_label_texts(_ui.get_current_screen()))
	_check(roadmap_text.contains("R3 · Militar (habilitado)"), "hoja de ruta menciona R3 · Militar (habilitado)")
	_check(roadmap_text.contains("R2 · Economía (habilitada)"), "hoja de ruta mantiene R2 · Economía (habilitada)")
	# Consejero militar sin retrato de economía.
	var advisor_text: Label = _find_node(_ui.get_current_screen(), "AdvisorText") as Label
	_check(advisor_text != null and advisor_text.text == _ui.get_advisor_text("military"), "Consejero muestra el texto de Military")
	_check(_find_node(_ui.get_current_screen(), "AdvisorPortrait") == null, "retrato del Consejero de economía no aparece en Militar")
	await _press("HelpButton")
	_check_help("council")
	_check(_ui.get_help_text("council").contains("Militar") and _ui.get_help_text("council").contains("Economía"), "ayuda del Consejo menciona Economía y Militar (R3)")
	_audit_enabled_buttons(_scene, "ayuda_council")
	await _press("HelpCloseButton", _scene)
	await _press("MinistryHelpButton")
	_check_help("military")
	_check(_ui.get_help_text("military").contains("Reclutar") and _ui.get_help_text("military").contains("N3"), "ayuda del ministerio Militar explica las órdenes y N1/N2/N3")
	await _press("HelpCloseButton", _scene)
	await _capture("r3_consejo_militar.png", "Consejo, ministerio Militar: las 4 acciones R3 habilitadas (Reclutar tropas, Ejércitos, Mover ejército, Atacar), Consejero y hoja de ruta con R3 habilitado")

	# Diplomacia sigue deshabilitada.
	await _press("MinistryTab_diplomacy")
	_check(_ui.get_current_screen().call("get_active_ministry_id") == "diplomacy", "pestaña Diplomacia activa")
	var dip_buttons: Array = []
	_collect_buttons(_find_node(_ui.get_current_screen(), "ActionsList"), dip_buttons)
	var dip_disabled_ok: bool = true
	for entry in dip_buttons:
		var dip_button: Button = entry as Button
		if dip_button == null or not dip_button.disabled or not dip_button.text.contains("Deshabilitada en R1") or not dip_button.text.contains("R4"):
			dip_disabled_ok = false
	_check(dip_disabled_ok, "Diplomacia sigue deshabilitada y etiquetada R4")
	_audit_enabled_buttons(_ui.get_current_screen(), "council_diplomacia_r3")

	# Economía sigue operativa: 4 acciones habilitadas y abrir mercado real.
	await _press("MinistryTab_economy")
	_check(_ui.get_current_screen().call("get_active_ministry_id") == "economy", "pestaña Economía activa")
	var eco_enabled: int = 0
	for spec in ["economy_market", "economy_jobs", "economy_expedition", "economy_build"]:
		var eco_button: Button = _find_node(_ui.get_current_screen(), "Action_%s_Button" % str(spec)) as Button
		_check(eco_button != null and not eco_button.disabled and eco_button.pressed.get_connections().size() > 0, "acción de Economía sigue habilitada: %s" % str(spec))
		if eco_button != null:
			eco_enabled += 1
	_check(eco_enabled == 4, "las 4 acciones de Economía siguen habilitadas")
	_check(_find_node(_ui.get_current_screen(), "AdvisorPortrait") != null, "retrato del Consejero de economía visible en el Consejo de Economía")
	_audit_enabled_buttons(_ui.get_current_screen(), "council_economia_r3")
	await _press("Action_economy_market_Button")
	_check_screen("market")
	_check(_engine.get_pg_remaining() == 37, "abrir mercado desde el Consejo consume 1 PG (38→37)")
	_check(_eco.is_market_open("france"), "el mercado sigue operativo en R3")
	_audit_enabled_buttons(_ui.get_current_screen(), "market_r3")
	await _press("BackButton")
	_check_screen("council")
	_check(_ui.get_current_screen().call("get_active_ministry_id") == "economy", "volver del mercado lleva al Consejo de Economía")

	# Crónica accesible desde el HUD (sin años cerrados todavía).
	await _press("HudChronicleButton", _ui.get_hud())
	_check_screen("chronicle")
	_check(_find_node(_ui.get_current_screen(), "ChronicleEmptyLabel") != null, "crónica vacía accesible desde el HUD")
	_audit_enabled_buttons(_ui.get_current_screen(), "chronicle_empty_r3")
	await _press("ContinueButton")
	_check_screen("map")

	# =====================================================================
	# 3. Reclutar → Ejércitos → Mover (campaña nueva, PG 38/38)
	# =====================================================================
	await _new_campaign()
	_check(_engine.get_pg_remaining() == 38, "campaña nueva de la secuencia militar: PG 38/38")
	await _press("HudCouncilButton", _ui.get_hud())
	await _press("MinistryTab_military")
	await _press("Action_military_recruit_Button")
	_check_screen("recruit")
	_audit_enabled_buttons(_ui.get_current_screen(), "recruit_inicial")
	_check_advisor("military_recruit")
	var unit_ids: Array = _mil.get_unit_ids()
	_check(unit_ids.size() == 17, "Military.get_unit_ids() devuelve 17 unidades")
	var units_listed: int = 0
	for uid_var in unit_ids:
		if _find_node(_ui.get_current_screen(), "RecruitUnit_%s_Button" % str(uid_var)) != null:
			units_listed += 1
	_check(units_listed == 17, "la pantalla de reclutamiento lista las 17 unidades")
	var militia_button: Button = _find_node(_ui.get_current_screen(), "RecruitUnit_militia_spearman_Button") as Button
	_check(militia_button != null and militia_button.text.contains("Milicia de lanza") and militia_button.text.contains("factor 3 × M 1 × 15 = 45 oro"), "milicia lancera: coste factor 3 × M 1 × 15 = 45 oro")
	var militia_stats: Label = _find_node(_ui.get_current_screen(), "RecruitUnitStats_militia_spearman") as Label
	_check(militia_stats != null and militia_stats.text == "Ataque 4 · Defensa 3 · Salud 100/100 · Moral 70 · Entrenamiento 50", "estadísticas de la milicia (ataque/defensa/salud/moral/entrenamiento)")
	await _press("RecruitRegion_region_normandia")
	_check_screen("recruit")
	var region_line: Label = _find_node(_ui.get_current_screen(), "RecruitRegionLine") as Label
	_check(region_line != null and region_line.text.contains("Normandía") and region_line.text.contains("guarnición 0/6"), "región de reclutamiento Normandía con guarnición 0/6")
	var qty_spin: SpinBox = _find_node(_ui.get_current_screen(), "RecruitQtySpin") as SpinBox
	_check(qty_spin != null and int(qty_spin.value) == 1 and int(qty_spin.min_value) == 1 and int(qty_spin.max_value) == 3, "cantidad 1..3 con valor inicial 1")
	if qty_spin != null:
		qty_spin.value = 2
	await _settle(2)
	var cost_line: Label = _find_node(_ui.get_current_screen(), "RecruitCostLine") as Label
	_check(cost_line != null and cost_line.text == "Coste: 90 oro + 1 PG · guarnición 0/6", "coste total de 2 milicias: 90 oro + 1 PG y guarnición 0/6")
	var recruit_button: Button = _find_node(_ui.get_current_screen(), "RecruitButton") as Button
	_check(recruit_button != null and recruit_button.text == "Reclutar ×2", "botón de reclutar con cantidad ×2")
	_audit_enabled_buttons(_ui.get_current_screen(), "recruit_normandia")
	await _capture("r3_reclutar.png", "Reclutar tropas: Normandía seleccionada, milicia lancera (factor 3 × M 1 × 15 = 45 oro), cantidad 2, coste 90 oro + 1 PG y guarnición 0/6")
	await _press("RecruitButton")
	_check_screen("recruit")
	_check(_engine.get_pg_remaining() == 37, "reclutar 2 milicias consume 1 PG (38→37)")
	_check(_state.treasury == 7910, "reclutar 2 milicias descuenta 90 oro (8000→7910)")
	_check(_mil.get_garrison_count("france", "region_normandia") == 2, "guarnición de Normandía = 2 unidades")
	var recruit_feedback: Label = _find_node(_ui.get_current_screen(), "RecruitFeedback") as Label
	_check(recruit_feedback != null and recruit_feedback.visible and recruit_feedback.text == "Reclutadas 2 × Milicia de lanza en Normandía por 90 oro (1 PG).", "feedback de reclutamiento correcto y traducido")
	var garrison_labels: Array = []
	var garrison_list: Node = _find_node(_ui.get_current_screen(), "RecruitGarrisonList")
	if garrison_list != null:
		_collect_labels(garrison_list, garrison_labels)
	_check(garrison_labels.size() == 2 and str(garrison_labels[0]).contains("Milicia de lanza · salud 100/100"), "guarnición de la región muestra las 2 milicias con salud 100/100")
	_audit_enabled_buttons(_ui.get_current_screen(), "recruit_tras_orden")
	await _capture("r3_reclutar_orden.png", "Reclutar: orden ejecutada (2 milicias en Normandía, 90 oro, 1 PG); feedback de éxito y guarnición 2/6")
	# Rechazo traducido: la misma orden no puede repetirse en el trimestre.
	await _press("RecruitButton")
	_check_screen("recruit")
	_check(_engine.get_pg_remaining() == 37 and _state.treasury == 7910, "orden rechazada no gasta PG ni oro")
	var recruit_error: Label = _find_node(_ui.get_current_screen(), "RecruitFeedback") as Label
	_check(recruit_error != null and recruit_error.visible and recruit_error.text == _mil.error_text("order_used"), "rechazo por orden usada mostrado con mil.error_text (order_used)")
	await _press("BackButton")
	_check_screen("council")
	_check(_ui.get_current_screen().call("get_active_ministry_id") == "military", "volver de Reclutar lleva al Consejo de Militar")

	await _press("Action_military_armies_Button")
	_check_screen("armies")
	_audit_enabled_buttons(_ui.get_current_screen(), "armies_inicial")
	_check_advisor("military_armies")
	_check(_find_node(_ui.get_current_screen(), "ArmiesEmptyLabel") != null, "sin ejércitos al entrar por primera vez")
	var garrison_line: Label = _find_node(_ui.get_current_screen(), "GarrisonLine_region_normandia") as Label
	_check(garrison_line != null and garrison_line.text.contains("Normandía: 2 en guarnición") and garrison_line.text.contains("2 × Milicia de lanza"), "guarnición de Normandía listada con 2 milicias")
	await _press("FormArmy_region_normandia")
	_check_screen("armies")
	_check(_engine.get_pg_remaining() == 36, "formar ejército consume 1 PG (37→36)")
	_check(_mil.get_armies("france").size() == 1, "se crea 1 ejército")
	_check(_mil.get_garrison_count("france", "region_normandia") == 0, "la guarnición de Normandía queda vacía tras formar")
	var formed_army: Dictionary = _mil.get_army("army_1")
	_check(not formed_army.is_empty() and str(formed_army.get("region", "")) == "region_normandia" and (formed_army.get("units", []) as Array).size() == 2, "army_1 en Normandía con 2 unidades")
	var formed_men: Dictionary = _mil.get_army_men(formed_army)
	_check(int(formed_men.get("cur", 0)) == 200 and int(formed_men.get("max", 0)) == 200, "army_1 con 200/200 hombres")
	_check(_mil.get_army_power(formed_army, "region_normandia", false, "N1") > 0.0, "army_1 con poder > 0")
	var armies_feedback: Label = _find_node(_ui.get_current_screen(), "ArmiesFeedback") as Label
	_check(armies_feedback != null and armies_feedback.visible and armies_feedback.text == "Ejército army_1 formado en Normandía (2 unidades).", "feedback de ejército formado")
	_check(_find_node(_ui.get_current_screen(), "ArmyEntry_army_1") != null, "ArmyEntry_army_1 presente")
	var army_line: Label = _find_node(_ui.get_current_screen(), "ArmyLine_army_1") as Label
	_check(army_line != null and army_line.text.contains("army_1 · Normandía · 2 unidades · 200/200 hombres · poder 8.20"), "línea de ejército con unidades, hombres y poder 8.20")
	var army_status: Label = _find_node(_ui.get_current_screen(), "ArmyStatus_army_1") as Label
	_check(army_status != null and army_status.text == "Listo", "ejército listo para actuar")
	var army_roster: Array = []
	_collect_labels(_find_node(_ui.get_current_screen(), "ArmyEntry_army_1"), army_roster)
	var unit_entries: int = 0
	for line in army_roster:
		if str(line).contains("Milicia de lanza · 100/100 · moral 70"):
			unit_entries += 1
	_check(unit_entries == 2, "el ejército lista sus 2 unidades con salud 100/100 y moral 70")
	_check(_find_node(_ui.get_current_screen(), "MoveArmy_army_1") != null and _find_node(_ui.get_current_screen(), "DisbandArmy_army_1") != null, "botones Mover y Disolver por ejército")
	_check(_find_node(_ui.get_current_screen(), "GarrisonsEmptyLabel") != null, "sin guarniciones pendientes tras formar")
	_audit_enabled_buttons(_ui.get_current_screen(), "armies_formado")
	await _capture("r3_ejercitos.png", "Ejércitos del reino: army_1 en Normandía con 2 milicias (100/100, moral 70), 200/200 hombres, poder 8.20, botones Mover y Disolver")

	await _press("MoveArmy_army_1")
	_check_screen("army_move")
	_audit_enabled_buttons(_ui.get_current_screen(), "army_move_inicial")
	_check_advisor("military_move")
	var move_title: Label = _find_node(_ui.get_current_screen(), "MoveDestTitle") as Label
	_check(move_title != null and move_title.text == "Destino de army_1 (desde Normandía)", "título de destinos de army_1 desde Normandía")
	var dest_breta: Button = _find_node(_ui.get_current_screen(), "MoveDest_region_bretana") as Button
	_check(dest_breta != null and dest_breta.text == "Bretaña · Reino de Francia · propia · coste 30 oro + 1 PG", "destino Bretaña (propia) con coste 30 oro + 1 PG")
	var dest_england: Button = _find_node(_ui.get_current_screen(), "MoveDest_region_inglaterra_sur") as Button
	_check(dest_england != null and dest_england.disabled and dest_england.text.contains("ajena en paz: no se puede entrar"), "destino enemigo en paz deshabilitado con at_peace_required explicado")
	_check(_find_node(_ui.get_current_screen(), "MoveDest_region_flandes") != null and _find_node(_ui.get_current_screen(), "MoveDest_region_ile_de_france") != null, "destinos adyacentes propios listados (Flandes, Isla de Francia)")
	var move_button: Button = _find_node(_ui.get_current_screen(), "MoveArmyButton") as Button
	_check(move_button != null and move_button.disabled, "botón Mover deshabilitado hasta elegir destino")
	await _press("MoveDest_region_bretana")
	_check_screen("army_move")
	var selected_dest: Label = _find_node(_ui.get_current_screen(), "MoveSelectedDest") as Label
	_check(selected_dest != null and selected_dest.text == "Bretaña · Reino de Francia · propia · coste 30 oro + 1 PG", "destino seleccionado Bretaña resumido")
	move_button = _find_node(_ui.get_current_screen(), "MoveArmyButton") as Button
	_check(move_button != null and not move_button.disabled, "botón Mover habilitado con destino válido")
	_audit_enabled_buttons(_ui.get_current_screen(), "army_move_destino")
	await _capture("r3_mover_ejercito.png", "Mover ejército: army_1 desde Normandía; destinos adyacentes con relación y coste; Bretaña (propia, 30 oro + 1 PG) seleccionada y enemigo en paz bloqueado")
	await _press("MoveArmyButton")
	_check_screen("army_move")
	_check(_engine.get_pg_remaining() == 35, "mover ejército consume 1 PG (36→35)")
	_check(_state.treasury == 7880, "mover ejército cuesta 30 oro (7910→7880)")
	var moved_army: Dictionary = _mil.get_army("army_1")
	_check(str(moved_army.get("region", "")) == "region_bretana" and bool(moved_army.get("moved", false)), "army_1 queda en Bretaña y marcado como movido")
	var move_feedback: Label = _find_node(_ui.get_current_screen(), "ArmyMoveFeedback") as Label
	_check(move_feedback != null and move_feedback.visible and move_feedback.text == "Ejército army_1 movido a Bretaña (30 oro, 1 PG).", "feedback de movimiento correcto")
	_check(_find_node(_ui.get_current_screen(), "ArmyMovedNote") != null, "aviso de ejército ya movido este trimestre")
	var all_dest_disabled: bool = true
	for rid in ["region_bretana", "region_flandes", "region_ile_de_france", "region_inglaterra_sur"]:
		var db: Button = _find_node(_ui.get_current_screen(), "MoveDest_" + str(rid)) as Button
		if db != null and not db.disabled:
			all_dest_disabled = false
	_check(all_dest_disabled, "tras mover, los destinos quedan deshabilitados hasta el próximo trimestre")
	move_button = _find_node(_ui.get_current_screen(), "MoveArmyButton") as Button
	_check(move_button != null and move_button.disabled, "botón Mover deshabilitado tras mover")
	_audit_enabled_buttons(_ui.get_current_screen(), "army_move_hecho")
	await _capture("r3_mover_ejercito_hecho.png", "Mover ejército: army_1 movido a Bretaña (30 oro, 1 PG); feedback de éxito y destinos bloqueados por el gating trimestral")
	await _press("BackButton")
	_check_screen("council")
	_check(_ui.get_current_screen().call("get_active_ministry_id") == "military", "volver de Mover lleva al Consejo de Militar")

	# =====================================================================
	# 3b. Muestra R1 (no campaña): Militar deshabilitado con aviso
	# =====================================================================
	_engine.start_new_game("francia", 1337, "principiante")
	_ui.enter_game()
	_ui.go_to("council", {"ministry": "military"})
	await _settle(4)
	_check(not _state.is_campaign, "muestra R1: partida fuera de la campaña")
	_check_screen("council")
	_check(_ui.get_current_screen().call("get_active_ministry_id") == "military", "muestra R1: pestaña Militar del Consejo")
	var unavailable_note: Label = _find_node(_ui.get_current_screen(), "MilitaryUnavailableNote") as Label
	_check(unavailable_note != null and unavailable_note.visible and unavailable_note.text == _mil.text("council.military.unavailable"), "muestra R1: aviso council.military.unavailable visible")
	var r1_mil_disabled: int = 0
	for key in ["military_recruit", "military_armies", "military_move", "military_attack"]:
		var r1_button: Button = _find_node(_ui.get_current_screen(), "Action_%s_Button" % str(key)) as Button
		if r1_button != null and r1_button.disabled and r1_button.text.contains("Solo campaña Dos Coronas"):
			r1_mil_disabled += 1
	_check(r1_mil_disabled == 4, "muestra R1: las 4 acciones militares están deshabilitadas con aviso de campaña")
	_audit_enabled_buttons(_ui.get_current_screen(), "council_militar_muestra_r1")
	await _capture("r3_consejo_militar_muestra_r1.png", "Muestra R1 (no campaña): Consejo → Militar con las 4 acciones deshabilitadas y el aviso council.military.unavailable")

	# =====================================================================
	# 4. Atacar N1 (Sur de Inglaterra) → declaración → ejércitos → informe
	#    → boletín militar → guardar/cargar → crónica con nota militar
	# =====================================================================
	await _new_campaign()
	_check(_mil.spawn_garrison("england", "region_inglaterra_sur", ["militia_spearman"]).get("ok", false), "fixture N1: guarnición inglesa de 1 milicia en Sur de Inglaterra")
	await _prepare_army_normandia(2)
	_check(_engine.get_pg_remaining() == 36, "N1: PJ preparada con 1 PG en reclutar y 1 PG en formar (PG 36)")
	_check(_state.treasury == 7910, "N1: tesoro tras reclutar 2 milicias = 7910 oro")
	await _press("Action_military_attack_Button")
	_check_screen("attack")
	_audit_enabled_buttons(_ui.get_current_screen(), "attack_paso1")
	_check_advisor("attack")
	var step_indicator: Label = _find_node(_ui.get_current_screen(), "StepIndicator") as Label
	_check(step_indicator != null and step_indicator.text == "Paso 1 de 4", "PASO 1: indicador Paso 1 de 4")
	var step_title: Label = _find_node(_ui.get_current_screen(), "AttackStepTitle") as Label
	_check(step_title != null and step_title.text == "PASO 1 · Elige la región destino", "PASO 1: título de destino")
	var n1_target_button: Button = _find_node(_ui.get_current_screen(), "AttackTarget_region_inglaterra_sur_Button") as Button
	_check(n1_target_button != null and not n1_target_button.disabled, "PASO 1: objetivo Sur de Inglaterra listado")
	var n1_target_line: Label = _find_node(_ui.get_current_screen(), "AttackTargetLine_region_inglaterra_sur") as Label
	_check(n1_target_line != null and n1_target_line.text == "Sur de Inglaterra · Reino de Inglaterra · N1 · Campo abierto · Sin guerra: se declarará", "PASO 1: línea con dueño, tipo N1 y estado de guerra")
	var n1_targets_text: String = "\n".join(_label_texts(_find_node(_ui.get_current_screen(), "AttackTargetRow_region_inglaterra_sur")))
	_check(n1_targets_text.contains("Desde: Normandía"), "PASO 1: objetivo indica el ejército/región de origen (Desde: Normandía)")
	await _press("HelpButton")
	_check_help("attack")
	var attack_help_text: Label = _find_node(_scene, "HelpText") as Label
	_check(attack_help_text != null and attack_help_text.text.contains("PASO 1") and attack_help_text.text.contains("PASO 2") and attack_help_text.text.contains("PASO 3") and attack_help_text.text.contains("PASO 4"), "ayuda «?» de ataque contiene PASO 1..4")
	_audit_enabled_buttons(_scene, "ayuda_attack")
	await _capture("r3_ayuda_ataque.png", "Ayuda contextual «?» de Atacar: flujo guiado PASO 1 destino, PASO 2 guerra, PASO 3 ejércitos, PASO 4 confirmar")
	await _press("HelpCloseButton", _scene)
	await _capture("r3_atacar_paso1_destinos.png", "Atacar PASO 1: destinos adyacentes a los ejércitos; Sur de Inglaterra (Reino de Inglaterra, N1 campo abierto, sin guerra: se declarará) y origen Normandía")

	await _press("AttackTarget_region_inglaterra_sur_Button")
	_check_screen("attack")
	_check(int(_ui.get_current_screen().call("get_active_step")) == 2, "PASO 2 tras elegir objetivo sin guerra")
	step_indicator = _find_node(_ui.get_current_screen(), "StepIndicator") as Label
	_check(step_indicator != null and step_indicator.text == "Paso 2 de 4", "PASO 2: indicador Paso 2 de 4")
	_audit_enabled_buttons(_ui.get_current_screen(), "attack_paso2")
	var war_title: Label = _find_node(_ui.get_current_screen(), "WarDeclarationTitle") as Label
	_check(war_title != null and war_title.text == "Declarar la guerra a Reino de Inglaterra", "PASO 2: título de declaración de guerra")
	var war_text: Label = _find_node(_ui.get_current_screen(), "WarDeclarationText") as Label
	_check(war_text != null and war_text.text.contains("Atacar Sur de Inglaterra (Reino de Inglaterra)") and war_text.text.contains("declara automáticamente la guerra"), "PASO 2: explicación de la declaración automática de guerra")
	var war_advisor: Label = _find_node(_ui.get_current_screen(), "WarAdvisorText") as Label
	_check(war_advisor != null and war_advisor.text == _mil.text("help.attack.advisor") and war_advisor.text.contains("guerra"), "PASO 2: explicación del Consejero visible")
	var declare_button: Button = _find_node(_ui.get_current_screen(), "DeclareWarButton") as Button
	_check(declare_button != null and not declare_button.disabled and declare_button.text == "Declarar guerra y continuar", "PASO 2: botón DeclareWarButton con texto correcto")
	_check(_find_node(_ui.get_current_screen(), "CancelButton") != null, "PASO 2: botón Cancelar presente")
	await _capture("r3_atacar_paso2_guerra.png", "Atacar PASO 2: confirmación de declaración de guerra a Reino de Inglaterra con explicación del Consejero y botones Cancelar / Declarar guerra y continuar")

	await _press("DeclareWarButton")
	_check_screen("attack")
	_check(int(_ui.get_current_screen().call("get_active_step")) == 3, "PASO 3 tras confirmar la declaración de guerra")
	_check(not _mil.are_at_war("france", "england"), "PASO 3: la guerra aún no se declara hasta lanzar el ataque (la declara el motor en attack_region)")
	step_indicator = _find_node(_ui.get_current_screen(), "StepIndicator") as Label
	_check(step_indicator != null and step_indicator.text == "Paso 3 de 4", "PASO 3: indicador Paso 3 de 4")
	_audit_enabled_buttons(_ui.get_current_screen(), "attack_paso3")
	var army_option: Button = _find_node(_ui.get_current_screen(), "AttackArmy_army_1_Button") as Button
	_check(army_option != null and not army_option.disabled and army_option.text == "army_1 · Normandía · 2 unidades · poder 8.20", "PASO 3: opción de ejército army_1 con poder 8.20")
	var estimate_line: Label = _find_node(_ui.get_current_screen(), "AttackEstimateLine") as Label
	_check(estimate_line != null and estimate_line.text == "Selecciona al menos un ejército.", "PASO 3: sin selección pide elegir al menos un ejército")
	var review_button: Button = _find_node(_ui.get_current_screen(), "AttackReviewButton") as Button
	_check(review_button != null and review_button.disabled, "PASO 3: Continuar deshabilitado sin ejércitos seleccionados")
	await _press("AttackArmy_army_1_Button")
	_check_screen("attack")
	army_option = _find_node(_ui.get_current_screen(), "AttackArmy_army_1_Button") as Button
	_check(army_option != null and army_option.text.begins_with("✓ army_1"), "PASO 3: army_1 marcado como seleccionado")
	estimate_line = _find_node(_ui.get_current_screen(), "AttackEstimateLine") as Label
	_check(estimate_line != null and estimate_line.text == "Poder atacante 8.20 · poder defensor 4.30 · proporción 1.91", "PASO 3: estimación de poder 8.20 vs 4.30 (proporción 1.91)")
	var estimate_battle: Label = _find_node(_ui.get_current_screen(), "AttackEstimateBattle") as Label
	_check(estimate_battle != null and estimate_battle.visible and estimate_battle.text == "Batalla: N1 (N1 · Campo abierto)", "PASO 3: tipo de batalla N1 en la estimación")
	var estimate_defenders: Label = _find_node(_ui.get_current_screen(), "AttackEstimateDefenders") as Label
	_check(estimate_defenders != null and estimate_defenders.visible and estimate_defenders.text == "Defensores: 1 unidades (Reino de Inglaterra)", "PASO 3: defensores estimados (1 unidad de Reino de Inglaterra)")
	review_button = _find_node(_ui.get_current_screen(), "AttackReviewButton") as Button
	_check(review_button != null and not review_button.disabled, "PASO 3: Continuar habilitado con ejército seleccionado")
	_audit_enabled_buttons(_ui.get_current_screen(), "attack_paso3_seleccion")
	await _capture("r3_atacar_paso3_ejercitos.png", "Atacar PASO 3: army_1 seleccionado; estimación poder atacante 8.20 vs defensor 4.30 (proporción 1.91), batalla N1 y 1 defensor inglés")

	await _press("AttackReviewButton")
	_check_screen("attack")
	_check(int(_ui.get_current_screen().call("get_active_step")) == 4, "PASO 4 tras continuar")
	step_indicator = _find_node(_ui.get_current_screen(), "StepIndicator") as Label
	_check(step_indicator != null and step_indicator.text == "Paso 4 de 4", "PASO 4: indicador Paso 4 de 4")
	var confirm_region: Label = _find_node(_ui.get_current_screen(), "AttackConfirmRegion") as Label
	_check(confirm_region != null and confirm_region.text == "Sur de Inglaterra", "PASO 4: resumen del objetivo Sur de Inglaterra")
	var confirm_button: Button = _find_node(_ui.get_current_screen(), "ConfirmAttackButton") as Button
	_check(confirm_button != null and not confirm_button.disabled and confirm_button.text == "Atacar Sur de Inglaterra", "PASO 4: ConfirmAttackButton con texto Atacar Sur de Inglaterra")
	_audit_enabled_buttons(_ui.get_current_screen(), "attack_paso4")
	await _capture("r3_atacar_paso4_confirmar.png", "Atacar PASO 4: resumen final (objetivo, guerra, army_1 y estimación) y ConfirmAttackButton")
	await _press("ConfirmAttackButton")

	# ---------------------------------------------------------------- Batalla N1
	_check_screen("battle")
	var battle_screen: BaseScreen = _ui.get_current_screen()
	_check(str(battle_screen.call("get_mode")) == "report", "N1: pantalla de batalla en modo informe")
	_audit_enabled_buttons(battle_screen, "battle_n1")
	_check_advisor("battle")
	_check(_engine.get_pg_remaining() == 35, "N1: atacar consume 2 PG (36→35 tras gastar 4 con PG máx. 39)")
	_check(_engine.get_pg_max() == 39, "N1: el prestigio 95 eleva el máximo de PG a 39")
	_check(_mil.are_at_war("france", "england"), "N1: Guerra declarada entre Reino de Francia y Reino de Inglaterra")
	_check(_mil.get_region_owner("region_inglaterra_sur") == "france", "N1: Sur de Inglaterra pasa a Reino de Francia")
	_check(_state.prestige == 95, "N1: prestigio 80→95")
	_check(_state.treasury == 7938, "N1: tesoro 7910 + botín 28 = 7938 oro")
	var n1_report: Dictionary = _mil.get_last_battle()
	_check(str(n1_report.get("type", "")) == "N1" and str(n1_report.get("winner", "")) == "france" and bool(n1_report.get("region_captured", false)), "N1: informe del motor (tipo N1, gana Francia, región capturada)")
	_expect_text("BattleResultTitle", _mil.text("battles.victory", {"faction": "Reino de Francia"}), "N1: título de victoria")
	_expect_text("BattleCasualties", _mil.text("battles.casualties", {"attacker_losses": 56, "defender_losses": 100}), "N1: bajas totales")
	_expect_text("BattleResultLine", _mil.text("screens.battle.result_line", {"attacker_losses": 56, "defender_losses": 100, "rounds": 3}), "N1: línea de resultado con bajas y 3 rondas")
	var rounds_text: String = "\n".join(_label_texts(_find_node(battle_screen, "BattleRoundsList")))
	_check(rounds_text.contains("Ronda 1: poder atacante 8.20 vs defensor 4.30 · bajas atacante 32 / defensor 45"), "N1: informe muestra la ronda 1 con potencias y bajas")
	_check(rounds_text.contains("Ronda 2: poder atacante 6.68 vs defensor 2.17"), "N1: informe muestra la ronda 2 con potencias")
	_check(rounds_text.contains("Ronda 3: poder atacante 5.78 vs defensor 0.36"), "N1: informe muestra la ronda 3 con potencias")
	_check(rounds_text.contains("Ronda 3: poder atacante 5.78") and rounds_text.contains("Ronda 1"), "N1: ronda a ronda visible")
	_check(rounds_text.contains("Atacante 65 · Defensor 56"), "N1: moral por ronda visible")
	_expect_text("BattleOccupation", _mil.text("screens.battle.result_occupation", {"region": "Sur de Inglaterra", "faction": "Reino de Francia"}), "N1: ocupación de Sur de Inglaterra por Reino de Francia")
	_expect_text("BattleLoot", _mil.text("screens.battle.result_loot", {"gold": 28, "faction": "Reino de Francia"}), "N1: botín +28 oro")
	_expect_text("BattlePrestige", _mil.text("screens.battle.result_prestige", {"winner": "Reino de Francia", "gain": 15, "loser": "Reino de Inglaterra", "loss": 10}), "N1: prestigio +15 / −10")
	_expect_text("BattleAttackerUnitsLost", "Bajas de unidades: —", "N1: sin bajas de unidades atacantes")
	_expect_text("BattleDefenderUnitsLost", "Bajas de unidades: 1 × Milicia de lanza", "N1: 1 milicia inglesa perdida")
	_expect_text("BattleWarDeclared", _mil.text("screens.attack.declaration_ok", {"owner": "Reino de Inglaterra"}), "N1: el informe confirma la guerra declarada")
	var conquered_army: Dictionary = _mil.get_army("army_1")
	_check(not conquered_army.is_empty() and str(conquered_army.get("region", "")) == "region_inglaterra_sur" and (conquered_army.get("units", []) as Array).size() == 2, "N1: army_1 sobrevive y se traslada a Sur de Inglaterra")
	var first_conquered_unit: Dictionary = (conquered_army.get("units", []) as Array)[0]
	_check(int(first_conquered_unit.get("hp", 0)) == 72 and int(first_conquered_unit.get("hp_max", 0)) == 100, "N1: supervivientes con salud 72/100")
	# Ayuda de batalla.
	await _press("HelpButton")
	_check_help("battle")
	var battle_help_text: Label = _find_node(_scene, "HelpText") as Label
	_check(battle_help_text != null and battle_help_text.text.contains("N1") and battle_help_text.text.contains("N2") and battle_help_text.text.contains("N3"), "ayuda «?» de batalla describe N1, N2 y N3")
	_audit_enabled_buttons(_scene, "ayuda_battle")
	await _capture("r3_ayuda_batalla.png", "Ayuda contextual «?» de Batalla: N1 campo abierto, N2 asedio y N3 táctica (malla 4×3, comandos y turno enemigo)")
	await _press("HelpCloseButton", _scene)
	await _capture("r3_batalla_n1_informe.png", "Batalla N1 (Sur de Inglaterra): victoria de Reino de Francia, 3 rondas con potencias/bajas/moral, 56/100 bajas, ocupación, botín +28, prestigio +15/−10 y guerra declarada")

	await _press("BattleContinueButton")
	_check_screen("map")
	_check(_mil.get_last_battle().is_empty(), "Continuar en N1 llama a acknowledge_battle y limpia el último informe")
	_check(not _mil.has_active_battle(), "N1: no queda batalla activa")
	# El mapa refleja la ocupación: clic en Sur de Inglaterra.
	map_view = _find_node(_ui.get_current_screen(), "MapView") as MapView
	if map_view != null:
		await _click_map_region(map_view, map_view.get_region_view_center("region_inglaterra_sur"))
		var occupied_faction: Label = _find_node(_ui.get_current_screen(), "RegionFactionLabel") as Label
		_check(occupied_faction != null and occupied_faction.text.contains("Reino de Francia"), "mapa tras N1: Sur de Inglaterra figura como Reino de Francia")
	_audit_enabled_buttons(_ui.get_current_screen(), "map_tras_n1")
	await _capture("r3_mapa_sur_ocupado.png", "Mapa tras N1: Sur de Inglaterra ocupada por Reino de Francia (ficha de región) y aviso de ejércitos/guarniciones actualizado")
	# Rama sin batalla activa.
	_ui.go_to("battle")
	await _settle(3)
	_check_screen("battle")
	_check(str(_ui.get_current_screen().call("get_mode")) == "no_battle", "batalla sin batalla activa: modo no_battle")
	var no_battle_label: Label = _find_node(_ui.get_current_screen(), "BattleNoBattle") as Label
	_check(no_battle_label != null and no_battle_label.text == "No hay ninguna batalla en curso.", "batalla sin batalla activa: mensaje screens.battle.no_battle")
	_audit_enabled_buttons(_ui.get_current_screen(), "battle_no_battle")
	await _press("BattleContinueButton")
	_check_screen("map")

	# ---------------------------------------------------------------- Guardar (estado militar)
	await _press("HudSaveButton", _ui.get_hud())
	_check_screen("save_load")
	_audit_enabled_buttons(_ui.get_current_screen(), "save_load_save_r3")
	await _press("SlotButton_slot_1")
	_check_screen("save_load")
	var save_toast: Label = _find_node(_ui.get_current_screen(), "ToastLabel") as Label
	_check(save_toast != null and save_toast.text.contains("Partida guardada en Ranura 1"), "feedback de guardado en Ranura 1")
	var slot_1: Dictionary = _slot_info("slot_1")
	_check(int(slot_1.get("version", -1)) == 3, "Ranura 1 guardada con SAVE_VERSION 3")
	var slot_meta: Label = _find_node(_ui.get_current_screen(), "SlotMetaLabel_slot_1") as Label
	var slot_detail: Label = _find_node(_ui.get_current_screen(), "SlotDetailLabel_slot_1") as Label
	_check(slot_meta != null and slot_meta.text.contains("Primavera 1337") and slot_meta.text.contains("Reino de Francia") and slot_meta.text.contains("semilla 1337"), "Ranura 1 con metadatos de la campaña (Primavera 1337, Reino de Francia, semilla 1337)")
	_check(slot_detail != null and slot_detail.text.contains("Versión 3"), "Ranura 1 muestra Versión 3")
	await _capture("r3_guardar_militar.png", "Guardar partida: Ranura 1 con estado militar (ejército en Sur de Inglaterra, guerra con Inglaterra, ocupación), SAVE_VERSION 3 y metadatos de la campaña")
	var saved_hud: String = _engine.get_hud_text()
	var saved_year: int = _state.year
	var saved_quarter: int = _state.quarter
	var saved_treasury: int = _state.treasury
	var saved_prestige: int = _state.prestige
	var saved_pg_remaining: int = _engine.get_pg_remaining()
	var saved_pg_max: int = _engine.get_pg_max()
	var saved_rng_state: String = _state.rng_state
	var saved_rng_position: int = _state.rng_position
	var saved_army: Dictionary = _mil.get_army("army_1").duplicate(true)
	var saved_occupation: Dictionary = _mil.get_occupations().duplicate(true)
	_check(saved_hud == "Primavera 1337 — Tesoro: 7938 oro — PG: 35/39", "HUD antes de guardar: Primavera 1337 — Tesoro: 7938 oro — PG: 35/39")
	await _press("CancelButton")
	_check_screen("map")

	# ---------------------------------------------------------------- Boletín militar (fin de Q1)
	await _end_turn_via_ui()
	_check(_state.year == 1337 and _state.quarter == 2, "Q1 resuelto: Verano 1337")
	_check_bulletin_categories()
	var bulletin_text: String = "\n".join(_label_texts(_ui.get_current_screen()))
	_check(bulletin_text.contains("Batalla de Sur de Inglaterra (N1 · Campo abierto): Victoria de Reino de Francia. Bajas propias 56 · enemigas 100."), "boletín: Acciones incluye la batalla N1 con resultado y bajas")
	_check(bulletin_text.contains("Ocupación: Sur de Inglaterra pasa a Reino de Francia."), "boletín: Eventos incluye la ocupación de Sur de Inglaterra")
	_check(bulletin_text.contains("Guerra declarada entre Reino de Francia y Reino de Inglaterra."), "boletín: Eventos incluye la guerra declarada")
	_audit_enabled_buttons(_ui.get_current_screen(), "bulletin_militar_q1")
	await _capture("r3_boletin_militar.png", "Boletín de Primavera 1337 con las 5 categorías: Acciones (batalla de Sur de Inglaterra, N1, victoria y bajas) y Eventos (ocupación y guerra declarada)")
	await _press("ContinueButton")
	_check_screen("map")
	_check(_engine.get_pg_remaining() == 39 and _engine.get_pg_max() == 39, "Q2 comienza con el gating limpio (PG 39/39)")

	# ---------------------------------------------------------------- Cargar (restaura estado militar)
	await _press("HudLoadButton", _ui.get_hud())
	_check_screen("save_load")
	_audit_enabled_buttons(_ui.get_current_screen(), "save_load_load_r3")
	await _press("SlotButton_slot_1")
	_check_screen("map")
	_check(_ui.in_game, "Cargar Ranura 1 mantiene la partida en curso")
	_check(_state.year == saved_year and _state.quarter == saved_quarter, "Cargar restaura año/trimestre (Primavera 1337)")
	_check(_state.treasury == saved_treasury, "Cargar restaura tesoro militar (7938 oro)")
	_check(_state.prestige == saved_prestige, "Cargar restaura prestigio (95)")
	_check(_engine.get_pg_remaining() == saved_pg_remaining and _engine.get_pg_max() == saved_pg_max, "Cargar restaura PG (35/39)")
	_check(_state.rng_state == saved_rng_state and _state.rng_position == saved_rng_position, "Cargar restaura el estado del RNG")
	_check(_engine.get_hud_text() == saved_hud, "HUD idéntico tras cargar: %s" % saved_hud)
	var loaded_army: Dictionary = _mil.get_army("army_1")
	_check(not loaded_army.is_empty() and str(loaded_army.get("region", "")) == "region_inglaterra_sur" and bool(loaded_army.get("moved", false)) and (loaded_army.get("units", []) as Array).size() == 2, "Cargar restaura army_1 en Sur de Inglaterra con 2 unidades y moved")
	_check(loaded_army == saved_army, "Cargar restaura el ejército íntegro (unidades, salud, moral)")
	_check(_mil.are_at_war("france", "england"), "Cargar restaura la guerra con Inglaterra")
	_check(_mil.get_region_owner("region_inglaterra_sur") == "france", "Cargar restaura la ocupación de Sur de Inglaterra")
	_check(_mil.get_occupations() == saved_occupation, "Cargar restaura el registro de ocupaciones")
	_check(_mil.get_garrison_count("england", "region_inglaterra_sur") == 0, "Cargar restaura la guarnición inglesa eliminada")
	_audit_enabled_buttons(_ui.get_current_screen(), "map_tras_load")
	map_view = _find_node(_ui.get_current_screen(), "MapView") as MapView
	if map_view != null:
		await _click_map_region(map_view, map_view.get_region_view_center("region_inglaterra_sur"))
		var loaded_faction: Label = _find_node(_ui.get_current_screen(), "RegionFactionLabel") as Label
		_check(loaded_faction != null and loaded_faction.text.contains("Reino de Francia"), "mapa tras cargar: Sur de Inglaterra sigue siendo Reino de Francia")
	await _capture("r3_cargar_militar.png", "Cargar Ranura 1: se restauran tesoro 7938, prestigio 95, PG 35/39, RNG, army_1 en Sur de Inglaterra, guerra con Inglaterra y ocupación (ficha de región)")

	# ---------------------------------------------------------------- Año 1337 → crónica con nota militar
	await _end_turn_via_ui()
	_check(_state.year == 1337 and _state.quarter == 2, "Q1 tras cargar resuelto: Verano 1337")
	var q1_reloaded_text: String = "\n".join(_label_texts(_ui.get_current_screen()))
	_check(q1_reloaded_text.contains("Batalla de Sur de Inglaterra") and q1_reloaded_text.contains("Ocupación: Sur de Inglaterra pasa a Reino de Francia."), "el boletín tras cargar conserva batalla y ocupación del estado guardado")
	_check(q1_reloaded_text.contains("Guerra declarada entre Reino de Francia y Reino de Inglaterra."), "el boletín tras cargar conserva la guerra declarada")
	_check_bulletin_categories()
	await _press("ContinueButton")
	_check_screen("map")
	await _end_turn_via_ui()
	_check(_state.year == 1337 and _state.quarter == 3, "Q2 resuelto: Otoño 1337")
	await _press("ContinueButton")
	_check_screen("map")
	await _end_turn_via_ui()
	_check(_state.year == 1337 and _state.quarter == 4, "Q3 resuelto: Invierno 1337")
	await _press("ContinueButton")
	_check_screen("map")
	await _end_turn_via_ui()
	_check(_state.year == 1338 and _state.quarter == 1, "Q4 resuelto: se cierra 1337 y abre 1338 en Primavera")
	_check(_state.chronicle.size() == 1, "crónica anual añadida al estado (año 1337)")
	var annual_continue: Button = _find_node(_ui.get_current_screen(), "ContinueButton") as Button
	_check(annual_continue != null and annual_continue.text == "Ver crónica del año 1337", "boletín anual ofrece Ver crónica del año 1337")
	_audit_enabled_buttons(_ui.get_current_screen(), "bulletin_anual_1337")
	await _press("ContinueButton")
	_check_screen("chronicle")
	var chronicle_title: Label = _find_node(_ui.get_current_screen(), "ChronicleTitle") as Label
	_check(chronicle_title != null and chronicle_title.text == "Crónica del año 1337", "pantalla Crónica del año 1337")
	_check(_find_node(_ui.get_current_screen(), "ChronicleEntry_1337") != null, "crónica con la entrada del año 1337")
	var chronicle_text: String = "\n".join(_label_texts(_find_node(_ui.get_current_screen(), "ChronicleEntry_1337")))
	_check(chronicle_text.contains("Militar: batallas 1; guerras 1; ocupaciones: Sur de Inglaterra."), "crónica anual incluye la nota militar (1 batalla, 1 guerra, ocupación de Sur de Inglaterra)")
	_check(chronicle_text.contains("Verano 1337") and chronicle_text.contains("Invierno 1337"), "crónica anual conserva las notas trimestrales del año")
	_audit_enabled_buttons(_ui.get_current_screen(), "chronicle_1337")
	await _capture("r3_cronica_1337.png", "Crónica del año 1337: archivo anual con la nota militar (1 batalla, 1 guerra, ocupación de Sur de Inglaterra) y las notas trimestrales")
	await _press("ContinueButton")
	_check_screen("map")
	_check(_state.year == 1338 and _state.quarter == 1, "tras la crónica, Primavera 1338")

	# =====================================================================
	# 5. Atacar N2 (Aviñón, asedio) con guarnición papal
	# =====================================================================
	await _new_campaign()
	_check(_mil.spawn_garrison("papacy", "region_avignon", ["militia_spearman"]).get("ok", false), "fixture N2: guarnición papal de 1 milicia en Aviñón")
	await _prepare_army_borgona(3)
	_check(_engine.get_pg_remaining() == 36, "N2: PJ preparada (reclutar 3 milicias en Borgoña y formar ejército, PG 36)")
	_check(_state.treasury == 7865, "N2: tesoro tras reclutar 3 milicias = 7865 oro")
	await _press("Action_military_attack_Button")
	_check_screen("attack")
	_audit_enabled_buttons(_ui.get_current_screen(), "attack_n2_paso1")
	var n2_target_button: Button = _find_node(_ui.get_current_screen(), "AttackTarget_region_avignon_Button") as Button
	_check(n2_target_button != null and not n2_target_button.disabled, "N2 PASO 1: objetivo Aviñón listado")
	var n2_target_line: Label = _find_node(_ui.get_current_screen(), "AttackTargetLine_region_avignon") as Label
	_check(n2_target_line != null and n2_target_line.text == "Aviñón y el Condado Venaissin · Papado de Aviñón · N2 · Asedio · Sin guerra: se declarará", "N2 PASO 1: Aviñón con dueño Papado de Aviñón y tipo N2 asedio")
	await _press("AttackTarget_region_avignon_Button")
	_check(int(_ui.get_current_screen().call("get_active_step")) == 2, "N2 PASO 2: declaración de guerra al Papado de Aviñón")
	await _press("DeclareWarButton")
	_check(int(_ui.get_current_screen().call("get_active_step")) == 3, "N2 PASO 3: selección de ejércitos")
	_check(_find_node(_ui.get_current_screen(), "AttackArmy_army_1_Button") != null, "N2 PASO 3: army_1 disponible")
	await _press("AttackArmy_army_1_Button")
	estimate_line = _find_node(_ui.get_current_screen(), "AttackEstimateLine") as Label
	_check(estimate_line != null and estimate_line.text == "Poder atacante 11.18 · poder defensor 7.19 · proporción 1.55", "N2 PASO 3: estimación 11.18 vs 7.19 (proporción 1.55)")
	estimate_battle = _find_node(_ui.get_current_screen(), "AttackEstimateBattle") as Label
	_check(estimate_battle != null and estimate_battle.text == "Batalla: N2 (N2 · Asedio)", "N2 PASO 3: tipo de batalla N2 asedio")
	estimate_defenders = _find_node(_ui.get_current_screen(), "AttackEstimateDefenders") as Label
	_check(estimate_defenders != null and estimate_defenders.text == "Defensores: 1 unidades (Papado de Aviñón)", "N2 PASO 3: defensor Papado de Aviñón")
	_audit_enabled_buttons(_ui.get_current_screen(), "attack_n2_paso3")
	await _capture("r3_atacar_paso3_asedio.png", "Atacar N2 (Aviñón): PASO 3 con army_1 de 3 milicias, estimación 11.18 vs 7.19 (proporción 1.55) y batalla N2 asedio contra el Papado de Aviñón")
	await _press("AttackReviewButton")
	_check(int(_ui.get_current_screen().call("get_active_step")) == 4, "N2 PASO 4: confirmar")
	await _press("ConfirmAttackButton")
	_check_screen("battle")
	battle_screen = _ui.get_current_screen()
	_check(str(battle_screen.call("get_mode")) == "report", "N2: pantalla de batalla en modo informe")
	_audit_enabled_buttons(battle_screen, "battle_n2")
	_check(_mil.get_region_owner("region_avignon") == "france", "N2: Aviñón pasa a Reino de Francia (asedio ganado)")
	_check(_mil.are_at_war("france", "papacy"), "N2: guerra con el Papado de Aviñón")
	_check(_state.prestige == 95, "N2: prestigio 80→95")
	_check(_state.treasury == 7895, "N2: tesoro 7865 + botín 30 = 7895 oro")
	var n2_report: Dictionary = _mil.get_last_battle()
	_check(str(n2_report.get("type", "")) == "N2" and str(n2_report.get("winner", "")) == "france" and bool(n2_report.get("region_captured", false)), "N2: informe del motor (tipo N2, gana Francia, Aviñón capturada)")
	_expect_text("BattleResultTitle", _mil.text("battles.victory", {"faction": "Reino de Francia"}), "N2: título de victoria")
	_expect_text("BattleSiegeLine", _mil.text("battles.siege_line", {"wall_defense": "1.35", "city_defense": "1.20", "attrition": "3%"}), "N2: línea de asedio (murallas ×1.35, ciudad ×1.20, desgaste 3%)")
	_expect_text("BattleCasualties", _mil.text("battles.casualties", {"attacker_losses": 135, "defender_losses": 100}), "N2: bajas totales 135/100")
	_expect_text("BattleResultLine", _mil.text("screens.battle.result_line", {"attacker_losses": 135, "defender_losses": 100, "rounds": 3}), "N2: resultado con 3 rondas de asedio")
	var n2_rounds_text: String = "\n".join(_label_texts(_find_node(battle_screen, "BattleRoundsList")))
	_check(n2_rounds_text.contains("Ronda 1: poder atacante 11.18 vs defensor 7.19 · bajas atacante 63 / defensor 39"), "N2: ronda 1 de asedio con potencias y bajas")
	_check(n2_rounds_text.contains("Ronda 3: poder atacante 6.67 vs defensor 1.30 · bajas atacante 24 / defensor 21"), "N2: ronda 3 de asedio con potencias y bajas")
	_expect_text("BattleOccupation", _mil.text("screens.battle.result_occupation", {"region": "Aviñón y el Condado Venaissin", "faction": "Reino de Francia"}), "N2: ocupación de Aviñón por Reino de Francia")
	_expect_text("BattleLoot", _mil.text("screens.battle.result_loot", {"gold": 30, "faction": "Reino de Francia"}), "N2: botín +30 oro")
	_expect_text("BattlePrestige", _mil.text("screens.battle.result_prestige", {"winner": "Reino de Francia", "gain": 15, "loser": "Papado de Aviñón", "loss": 10}), "N2: prestigio +15 / −10 frente al Papado")
	_expect_text("BattleDefenderUnitsLost", "Bajas de unidades: 1 × Milicia de lanza", "N2: guarnición papal destruida")
	await _capture("r3_batalla_n2_asedio.png", "Batalla N2 · Asedio de Aviñón: victoria de Reino de Francia en 3 rondas (murallas ×1.35, ciudad ×1.20, desgaste 3%), bajas 135/100, ocupación, botín +30 y prestigio")
	await _press("BattleContinueButton")
	_check_screen("map")
	_check(_mil.get_last_battle().is_empty(), "N2: Continuar limpia el último informe (acknowledge_battle)")

	# =====================================================================
	# 6. Atacar N3 (Sur de Inglaterra, batalla táctica 4×3)
	# =====================================================================
	await _new_campaign()
	await _prepare_army_normandia(2)
	_check(_engine.get_pg_remaining() == 36, "N3: PJ preparada (reclutar 2 milicias en Normandía y formar army_1, PG 36)")
	_check(_mil.spawn_army("england", "region_inglaterra_sur", ["militia_spearman", "crossbowmen"]).get("ok", false), "fixture N3: ejército inglés (milicia + ballesteros) en Sur de Inglaterra")
	_check(str(_mil.get_army("army_2").get("faction", "")) == "england" and (_mil.get_army("army_2").get("units", []) as Array).size() == 2, "fixture N3: army_2 inglés con 2 unidades")
	_check((_mil.get_army("army_1").get("units", []) as Array).size() == 2, "fixture N3: army_1 francés con 2 milicias")
	await _press("Action_military_attack_Button")
	_check_screen("attack")
	var n3_target_line: Label = _find_node(_ui.get_current_screen(), "AttackTargetLine_region_inglaterra_sur") as Label
	_check(n3_target_line != null and n3_target_line.text == "Sur de Inglaterra · Reino de Inglaterra · N3 · Batalla táctica · Sin guerra: se declarará", "N3 PASO 1: Sur de Inglaterra previsto como N3 batalla táctica")
	await _press("AttackTarget_region_inglaterra_sur_Button")
	_check(int(_ui.get_current_screen().call("get_active_step")) == 2, "N3 PASO 2: declaración de guerra")
	await _press("DeclareWarButton")
	_check(int(_ui.get_current_screen().call("get_active_step")) == 3, "N3 PASO 3: selección de ejércitos")
	await _press("AttackArmy_army_1_Button")
	estimate_line = _find_node(_ui.get_current_screen(), "AttackEstimateLine") as Label
	_check(estimate_line != null and estimate_line.text == "Poder atacante 8.20 · poder defensor 12.90 · proporción 0.64", "N3 PASO 3: estimación 8.20 vs 12.90 (proporción 0.64)")
	estimate_battle = _find_node(_ui.get_current_screen(), "AttackEstimateBattle") as Label
	_check(estimate_battle != null and estimate_battle.text == "Batalla: N3 (N3 · Batalla táctica)", "N3 PASO 3: tipo de batalla N3 táctica")
	estimate_defenders = _find_node(_ui.get_current_screen(), "AttackEstimateDefenders") as Label
	_check(estimate_defenders != null and estimate_defenders.text == "Defensores: 2 unidades (Reino de Inglaterra)", "N3 PASO 3: 2 defensores ingleses")
	_audit_enabled_buttons(_ui.get_current_screen(), "attack_n3_paso3")
	await _press("AttackReviewButton")
	await _press("ConfirmAttackButton")
	_check_screen("battle")
	battle_screen = _ui.get_current_screen()
	_check(str(battle_screen.call("get_mode")) == "tactical", "N3: pantalla de batalla en modo táctico")
	_check(_mil.has_active_battle(), "N3: batalla activa en el estado militar")
	_check(_mil.are_at_war("france", "england"), "N3: la guerra se declara al iniciar el ataque")
	_check(_engine.get_pg_remaining() == 34 and _engine.get_pg_max() == 38, "N3: atacar consume 2 PG (36→34; el prestigio aún es 80 hasta resolver la batalla)")
	_audit_enabled_buttons(battle_screen, "battle_n3_tablero")
	_check_advisor("battle")
	var n3_battle: Dictionary = _mil.get_battle()
	_check(str(n3_battle.get("type", "")) == "N3" and int(n3_battle.get("round", 0)) == 1 and int(n3_battle.get("max_rounds", 0)) == 12, "N3: batalla táctica en ronda 1/12")
	_check(int(battle_screen.call("get_tile_count")) == 12, "N3: tablero con 12 tiles (4×3)")
	var tiles_with_texture: int = 0
	var board_ok: bool = true
	for r in range(3):
		for c in range(4):
			if _find_node(battle_screen, "BattleTile_%d_%d" % [c, r]) == null:
				board_ok = false
			var tile_tex: TextureRect = _find_node(battle_screen, "TileTexture_%d_%d" % [c, r]) as TextureRect
			if tile_tex != null and tile_tex.texture != null and tile_tex.texture.get_width() == 512:
				tiles_with_texture += 1
	_check(board_ok, "N3: celdas BattleTile_<col>_<row> de 0..3 × 0..2 presentes")
	_check(tiles_with_texture == 12, "N3: los 12 tiles usan las texturas TSB de 512×512 (tile.file)")
	var tile_hint: Label = _find_node(battle_screen, "TileHint_1_0") as Label
	_check(tile_hint != null and tile_hint.text == _mil.text("screens.battle.tile_hint", {"tile": "colina", "defense": 1}), "N3: pista de tile con nombre y defensa (colina · defensa +1)")
	_check(int(battle_screen.call("get_unit_sprite_count")) == 4, "N3: 4 unidades con sprites animados")
	_check(_find_node(battle_screen, "BattleUnit_0_Button") != null and _find_node(battle_screen, "BattleUnit_1_Button") != null, "N3: unidades atacantes seleccionables (botones 0 y 1)")
	_check(_find_node(battle_screen, "BattleUnit_2_Button") == null and _find_node(battle_screen, "BattleUnit_3_Button") == null, "N3: defensores no son botones de comando")
	_check(_find_node(battle_screen, "BattleUnitSprite_2") != null and _find_node(battle_screen, "BattleUnitSprite_3") != null, "N3: sprites de los defensores presentes")
	var sprite_tex: TextureRect = _find_node(battle_screen, "BattleUnitSprite_2") as TextureRect
	_check(sprite_tex != null and sprite_tex.texture != null, "N3: sprite de la milicia defensora con textura")
	var roster_2: Label = _find_node(battle_screen, "BattleRoster_2") as Label
	var roster_3: Label = _find_node(battle_screen, "BattleRoster_3") as Label
	_check(roster_2 != null and roster_2.text == "Milicia de lanza · 100/100 · moral 70", "N3: roster defensor con salud y moral de la milicia")
	_check(roster_3 != null and roster_3.text == "Ballesteros · 90/90 · moral 70", "N3: roster defensor con salud y moral de los ballesteros")
	var round_label: Label = _find_node(battle_screen, "BattleRoundLabel") as Label
	_check(round_label != null and round_label.text == "Ronda 1/12", "N3: indicador de ronda Ronda 1/12")
	_check(_find_node(battle_screen, "BattleEndTurnButton") != null and _find_node(battle_screen, "BattleAutoButton") != null, "N3: botones Terminar turno y Auto-resolver")
	# Animación real de sprites (~6 fps): el índice de cuadro cambia con el tiempo.
	var frame_before: int = int(battle_screen.call("get_sprite_frame_index", 0))
	await _settle(30)
	var frame_after: int = int(_ui.get_current_screen().call("get_sprite_frame_index", 0))
	_check(frame_before >= 0 and frame_after >= 0 and frame_before != frame_after, "N3: los sprites de unidad animan sus cuadros (~6 fps)")
	# Aviso de batalla en curso en el mapa (botón que vuelve al tablero).
	await _press("HudMapButton", _ui.get_hud())
	_check_screen("map")
	var battle_banner: Button = _find_node(_ui.get_current_screen(), "BattleBannerButton") as Button
	_check(battle_banner != null and battle_banner.text == "Batalla en curso: Sur de Inglaterra. Pulsa para continuar.", "mapa: aviso de batalla en curso con región y botón a battle")
	_audit_enabled_buttons(_ui.get_current_screen(), "map_batalla_en_curso")
	await _capture("r3_mapa_batalla_en_curso.png", "Mapa con batalla N3 en curso: aviso «Batalla en curso: Sur de Inglaterra. Pulsa para continuar.» que devuelve al tablero táctico")
	await _press("BattleBannerButton")
	_check_screen("battle")
	battle_screen = _ui.get_current_screen()
	_check(str(battle_screen.call("get_mode")) == "tactical", "N3: el aviso del mapa devuelve al tablero táctico en curso")

	# Ronda 1: avanzar las dos milicias atacantes.
	_check(int(battle_screen.call("get_selected_unit")) == -1, "N3: sin unidad seleccionada al entrar")
	await _press("BattleUnit_0_Button")
	_check(int(_ui.get_current_screen().call("get_selected_unit")) == 0, "N3: clic en unidad 0 la selecciona")
	var selected_label: Label = _find_node(_ui.get_current_screen(), "BattleSelectedLabel") as Label
	_check(selected_label != null and selected_label.text == "Unidad seleccionada: Milicia de lanza (100/100)", "N3: panel muestra la unidad seleccionada con salud 100/100")
	var advance_button: Button = _find_node(_ui.get_current_screen(), "BattleCommand_advance_Button_0") as Button
	var hold_button: Button = _find_node(_ui.get_current_screen(), "BattleCommand_hold_Button_0") as Button
	var retreat_button: Button = _find_node(_ui.get_current_screen(), "BattleCommand_retreat_Button_0") as Button
	var attack_command_button: Button = _find_node(_ui.get_current_screen(), "BattleCommand_attack_Button_0") as Button
	_check(advance_button != null and hold_button != null and retreat_button != null and attack_command_button != null, "N3: comandos Avanzar, Mantener, Retirarse y Atacar para la unidad 0")
	_check(advance_button != null and advance_button.text == "Avanzar" and hold_button != null and hold_button.text == "Mantener" and retreat_button != null and retreat_button.text == "Retirarse" and attack_command_button != null and attack_command_button.text == "Atacar", "N3: textos de comandos externalizados (Avanzar/Mantener/Retirarse/Atacar)")
	_check(attack_command_button != null and attack_command_button.disabled, "N3: Atacar deshabilitado sin enemigo adyacente en la ronda 1")
	_audit_enabled_buttons(_ui.get_current_screen(), "battle_n3_seleccion")
	await _press("BattleCommand_advance_Button_0")
	_check_screen("battle")
	_check(int((_mil.get_battle().get("units", []) as Array)[0].get("col", -1)) == 1, "N3: unidad 0 avanza de columna 0 a 1")
	await _press("BattleUnit_1_Button")
	await _press("BattleCommand_advance_Button_1")
	_check(_find_node(_ui.get_current_screen(), "BattleUnit_0_Button") != null, "N3: tablero reconstruido tras avanzar (unidad 0 sigue en el tablero)")
	_check(int((_mil.get_battle().get("units", []) as Array)[1].get("col", -1)) == 1, "N3: unidad 1 avanza de columna 0 a 1")
	# Terminar turno: fase enemiga; los defensores avanzan a columna 2 y comienza la ronda 2.
	await _press("BattleEndTurnButton")
	_check_screen("battle")
	_check(str(_ui.get_current_screen().call("get_mode")) == "tactical", "N3: tras terminar turno sigue el tablero táctico")
	var battle_round_2: Dictionary = _mil.get_battle()
	_check(int(battle_round_2.get("round", 0)) == 2, "N3: terminar turno avanza a la ronda 2")
	_check(int((battle_round_2.get("units", []) as Array)[2].get("col", -1)) == 2 and int((battle_round_2.get("units", []) as Array)[3].get("col", -1)) == 2, "N3: los defensores avanzan a la columna 2 en la fase enemiga")
	round_label = _find_node(_ui.get_current_screen(), "BattleRoundLabel") as Label
	_check(round_label != null and round_label.text == "Ronda 2/12", "N3: indicador de ronda actualizado a Ronda 2/12")

	# Ronda 2: seleccionar unidad 0 y abrir el modo de ataque con objetivos adyacentes.
	await _press("BattleUnit_0_Button")
	attack_command_button = _find_node(_ui.get_current_screen(), "BattleCommand_attack_Button_0") as Button
	_check(attack_command_button != null and not attack_command_button.disabled, "N3: Atacar habilitado con enemigos adyacentes en la ronda 2")
	await _press("BattleCommand_attack_Button_0")
	_check_screen("battle")
	var target_heading: Label = _find_node(_ui.get_current_screen(), "BattleAttackTargetHeading") as Label
	_check(target_heading != null and target_heading.text == "Atacar objetivo", "N3: modo ataque muestra el encabezado Atacar objetivo")
	var target_2: Button = _find_node(_ui.get_current_screen(), "BattleAttackTarget_2_Button") as Button
	_check(target_2 != null and target_2.text == "Milicia de lanza · 100/100", "N3: objetivo adyacente de la unidad 0: milicia defensora (Milicia de lanza · 100/100)")
	_check(_find_node(_ui.get_current_screen(), "BattleAttackTarget_3_Button") == null, "N3: los ballesteros no están al alcance de la unidad 0 (no se listan)")
	_audit_enabled_buttons(_ui.get_current_screen(), "battle_n3_modo_ataque")
	await _capture("r3_batalla_n3_tablero.png", "Batalla N3 táctica (Sur de Inglaterra): tablero 4×3 con 12 tiles TSB, 4 unidades con sprites animados (2 milicias vs milicia + ballesteros), ronda 2/12, unidad 0 seleccionada, comandos y objetivo adyacente en el panel lateral")

	# La unidad 0 ataca a la milicia adyacente; la unidad 1 ataca a los ballesteros.
	await _press("BattleAttackTarget_2_Button")
	_check_screen("battle")
	var after_attack_units: Array = _mil.get_battle().get("units", [])
	_check(int(after_attack_units[2].get("hp", 100)) < 100, "N3: el ataque de la unidad 0 reduce la salud de la milicia defensora")
	_check(bool(after_attack_units[0].get("acted", false)), "N3: la unidad 0 queda marcada como actuada tras atacar")
	var attack_log_text: String = "\n".join(_label_texts(_find_node(_ui.get_current_screen(), "BattleLogList")))
	_check(attack_log_text.contains("Milicia de lanza ataca a Milicia de lanza por") and attack_log_text.contains("de daño"), "N3: la crónica registra el ataque de la unidad 0 con daño")
	_check(_find_node(_ui.get_current_screen(), "BattleAttackTargetHeading") == null, "N3: el modo ataque se cierra tras atacar")
	await _press("BattleUnit_1_Button")
	await _press("BattleCommand_attack_Button_1")
	_check_screen("battle")
	var target_3: Button = _find_node(_ui.get_current_screen(), "BattleAttackTarget_3_Button") as Button
	_check(target_3 != null and target_3.text == "Ballesteros · 90/90", "N3: objetivo adyacente de la unidad 1: ballesteros (Ballesteros · 90/90)")
	await _press("BattleAttackTarget_3_Button")
	_check_screen("battle")
	after_attack_units = _mil.get_battle().get("units", [])
	_check(int(after_attack_units[3].get("hp", 90)) < 90, "N3: el ataque de la unidad 1 reduce la salud de los ballesteros")
	attack_log_text = "\n".join(_label_texts(_find_node(_ui.get_current_screen(), "BattleLogList")))
	_check(attack_log_text.contains("Milicia de lanza ataca a Ballesteros por") and attack_log_text.contains("de daño"), "N3: la crónica registra el ataque de la unidad 1 con daño")
	await _press("BattleEndTurnButton")
	_check_screen("battle")
	_check(str(_ui.get_current_screen().call("get_mode")) == "tactical" and int(_mil.get_battle().get("round", 0)) == 3, "N3: tras el turno enemigo comienza la ronda 3")
	# Auto-resolver el resto de la batalla y comprobar el resultado.
	await _press("BattleAutoButton")
	_check_screen("battle")
	battle_screen = _ui.get_current_screen()
	_check(str(battle_screen.call("get_mode")) == "report", "N3: al resolverse la batalla se muestra el resultado")
	_check(not _mil.has_active_battle(), "N3: no queda batalla activa tras el resultado")
	_audit_enabled_buttons(battle_screen, "battle_n3_resultado")
	var n3_report: Dictionary = _mil.get_last_battle()
	_check(str(n3_report.get("type", "")) == "N3" and str(n3_report.get("winner", "")) == "england" and not bool(n3_report.get("region_captured", true)), "N3: informe del motor (tipo N3, gana Inglaterra, Sur de Inglaterra no capturada)")
	_check(int(n3_report.get("attacker_losses", 0)) == 200 and int(n3_report.get("defender_losses", 0)) == 126, "N3: bajas totales 200 atacantes / 126 defensoras")
	_check(int(n3_report.get("round_count", 0)) == 7, "N3: la batalla se resuelve en 7 rondas")
	_expect_text("BattleResultTitle", _mil.text("battles.defeat", {"faction": "Reino de Francia"}), "N3: título de derrota de Reino de Francia")
	_expect_text("BattleCasualties", _mil.text("battles.casualties", {"attacker_losses": 200, "defender_losses": 126}), "N3: bajas totales en el resultado")
	_expect_text("BattleResultLine", _mil.text("screens.battle.result_line", {"attacker_losses": 200, "defender_losses": 126, "rounds": 7}), "N3: línea de resultado con rondas 7")
	_expect_text("BattleOccupation", _mil.text("screens.battle.result_no_occupation", {"region": "Sur de Inglaterra", "owner": "Reino de Inglaterra"}), "N3: Sur de Inglaterra sigue en manos de Reino de Inglaterra")
	_expect_text("BattlePrestige", _mil.text("screens.battle.result_prestige", {"winner": "Reino de Inglaterra", "gain": 15, "loser": "Reino de Francia", "loss": 10}), "N3: prestigio +15 para Inglaterra / −10 para Francia")
	_expect_text("BattleAttackerUnitsLost", "Bajas de unidades: 2 × Milicia de lanza", "N3: las 2 milicias atacantes causan baja")
	_expect_text("BattleDefenderUnitsLost", "Bajas de unidades: —", "N3: Inglaterra no pierde unidades completas")
	_expect_text("BattleWarDeclared", _mil.text("screens.attack.declaration_ok", {"owner": "Reino de Inglaterra"}), "N3: guerra declarada a Reino de Inglaterra")
	_check(_find_node(battle_screen, "BattleLoot") == null, "N3: sin botín al no capturar la región")
	var n3_log_text: String = "\n".join(_label_texts(_find_node(battle_screen, "BattleRoundsList")))
	_check(n3_log_text.contains("Despliegue:") and n3_log_text.contains("Turno enemigo") and n3_log_text.contains("causa baja"), "N3: el resultado incluye la crónica de la batalla (despliegue, turnos enemigos y bajas)")
	_check(n3_log_text.contains("Victoria de Reino de Inglaterra.") or n3_log_text.contains("Se agotan las rondas") or n3_log_text.contains("causa baja"), "N3: crónica con el desenlace")
	_check(_mil.get_region_owner("region_inglaterra_sur") == "england", "N3: Sur de Inglaterra permanece en manos de Inglaterra")
	_check(_mil.get_army("army_1").is_empty(), "N3: army_1 se disuelve al causar baja sus 2 milicias")
	_check(not _mil.get_army("army_2").is_empty() and (_mil.get_army("army_2").get("units", []) as Array).size() == 2, "N3: el ejército inglés defensor sobrevive con 2 unidades")
	_check(_state.prestige == 70, "N3: prestigio 80−10 = 70")
	_check(_state.treasury == 7910, "N3: tesoro 8000−90 = 7910 oro (sin botín)")
	_check(_engine.get_pg_remaining() == 33 and _engine.get_pg_max() == 37, "N3: PG 33/37 tras la derrota (máximo por prestigio 70)")
	await _capture("r3_batalla_n3_resultado.png", "Resultado N3 (Sur de Inglaterra): derrota de Reino de Francia en 7 rondas, bajas 200/126, 2 milicias perdidas, sin ocupación ni botín, prestigio −10 y crónica de la batalla")
	await _press("BattleContinueButton")
	_check_screen("map")
	_check(_mil.get_last_battle().is_empty(), "N3: Continuar limpia el último informe (acknowledge_battle)")
	_check(_find_node(_ui.get_current_screen(), "BattleBannerButton") == null, "N3: sin batalla activa, el mapa no muestra aviso de batalla")
	_audit_enabled_buttons(_ui.get_current_screen(), "map_tras_n3")

	# =====================================================================
	# Cierre y manifiestos de capturas
	# =====================================================================
	_write_capture_manifests()
	_check(_captures.size() >= 10, "UI smoke R3 con al menos 10 capturas nuevas (%d)" % _captures.size())
	for fname in ["r3_mapa_campana_1337.png", "r3_consejo_militar.png", "r3_reclutar.png", "r3_ejercitos.png", "r3_mover_ejercito.png", "r3_atacar_paso1_destinos.png", "r3_atacar_paso2_guerra.png", "r3_atacar_paso3_ejercitos.png", "r3_batalla_n1_informe.png", "r3_batalla_n2_asedio.png", "r3_batalla_n3_tablero.png", "r3_batalla_n3_resultado.png", "r3_ayuda_ataque.png", "r3_boletin_militar.png", "r3_guardar_militar.png", "r3_cargar_militar.png"]:
		_check(_captures.has(fname), "captura mínima presente: %s" % fname)
	_check(FileAccess.file_exists(EVIDENCE_DIR + "capture_manifest.json"), "capture_manifest.json de R3 escrito")
	_check(FileAccess.file_exists(EVIDENCE_DIR + "SHA256SUMS"), "SHA256SUMS de R3 escrito")
	await _settle(8)
	print("")
	print("=== R3 UI SMOKE SUMMARY ===")
	print("PASS=%d FAIL=%d CAPTURES=%d" % [_passed, _failed, _captures.size()])
	if _failed > 0:
		for failure in _failures:
			print("FAILED: " + failure)
		print("GK2F_R3_UI_SMOKE_FAILED")
		get_tree().quit(1)
		return
	print("GK2F_R3_UI_SMOKE_OK captures=%d" % _captures.size())
	get_tree().quit(0)


# ---------------------------------------------------------------------------
# Escenarios
# ---------------------------------------------------------------------------

func _new_campaign() -> void:
	_engine.start_new_game("france", 1337, "principiante")
	_ui.enter_game()
	_ui.go_to("map")
	await _settle(4)
	_check_screen("map")
	_check(_engine.get_pg_remaining() == 38 and _engine.get_pg_max() == 38, "campaña nueva: PG 38/38")
	_check(_state.treasury == 8000 and _state.prestige == 80, "campaña nueva: tesoro 8000 y prestigio 80")
	_expect_hud("Primavera 1337 — Tesoro: 8000 oro — PG: 38/38")


func _prepare_army_normandia(qty: int) -> void:
	await _press("HudCouncilButton", _ui.get_hud())
	await _press("MinistryTab_military")
	await _press("Action_military_recruit_Button")
	_check_screen("recruit")
	await _press("RecruitRegion_region_normandia")
	var qty_spin: SpinBox = _find_node(_ui.get_current_screen(), "RecruitQtySpin") as SpinBox
	if qty_spin != null:
		qty_spin.value = qty
	await _settle(2)
	await _press("RecruitButton")
	_check_screen("recruit")
	_check(_mil.get_garrison_count("france", "region_normandia") == qty, "preparación: %d milicias en guarnición de Normandía" % qty)
	await _press("BackButton")
	_check_screen("council")
	await _press("Action_military_armies_Button")
	_check_screen("armies")
	await _press("FormArmy_region_normandia")
	_check_screen("armies")
	_check(_mil.get_armies("france").size() == 1 and _mil.get_army("army_1").get("units", []).size() == qty, "preparación: army_1 formado con %d unidades" % qty)
	await _press("BackButton")
	_check_screen("council")


func _prepare_army_borgona(qty: int) -> void:
	await _press("HudCouncilButton", _ui.get_hud())
	await _press("MinistryTab_military")
	await _press("Action_military_recruit_Button")
	_check_screen("recruit")
	await _press("RecruitRegion_region_borgona")
	var qty_spin: SpinBox = _find_node(_ui.get_current_screen(), "RecruitQtySpin") as SpinBox
	if qty_spin != null:
		qty_spin.value = qty
	await _settle(2)
	await _press("RecruitButton")
	_check_screen("recruit")
	_check(_mil.get_garrison_count("france", "region_borgona") == qty, "preparación: %d milicias en guarnición de Borgoña" % qty)
	await _press("BackButton")
	_check_screen("council")
	await _press("Action_military_armies_Button")
	_check_screen("armies")
	await _press("FormArmy_region_borgona")
	_check_screen("armies")
	_check(_mil.get_armies("france").size() == 1 and _mil.get_army("army_1").get("units", []).size() == qty, "preparación: army_1 formado en Borgoña con %d unidades" % qty)
	await _press("BackButton")
	_check_screen("council")


func _check_advisor(context_id: String) -> void:
	var panel: PanelContainer = _find_node(_ui.get_current_screen(), "AdvisorPanel") as PanelContainer
	_check(panel != null and panel.visible, "Consejero visible en pantalla (%s)" % context_id)
	var advisor_label: Label = _find_node(_ui.get_current_screen(), "AdvisorText") as Label
	var expected: String = _ui.get_advisor_text(context_id)
	_check(advisor_label != null and expected != "" and advisor_label.text == expected, "Consejero muestra el texto de %s" % context_id)
	_check(_find_node(_ui.get_current_screen(), "AdvisorPortrait") == null, "sin retrato de economía en contexto %s" % context_id)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _log(message: String) -> void:
	print("[R3_UI_SMOKE] " + message)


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


func _expect_text(node_name: String, expected: String, message: String) -> void:
	var node: Label = _find_node(_ui.get_current_screen(), node_name) as Label
	_check(node != null, "%s: nodo %s presente" % [message, node_name])
	if node != null:
		_check(node.text == expected, "%s%s" % [message, "" if node.text == expected else " (actual=%s esperado=%s)" % [node.text, expected]])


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
	print("[R3_UI_SMOKE] press %s" % button_name)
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


func _end_turn_via_ui() -> void:
	await _press("HudEndTurnButton", _ui.get_hud())
	_check_screen("confirm")
	_audit_enabled_buttons(_ui.get_current_screen(), "confirm")
	await _press("ConfirmButton")
	_check_screen("bulletin")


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


func _slot_info(slot_id: String) -> Dictionary:
	for s in _save.get_save_slots():
		if typeof(s) == TYPE_DICTIONARY and str((s as Dictionary).get("slot", "")) == slot_id:
			return s
	return {}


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
		"phase": "R3",
		"captured_by": "tests/ui_smoke_r3.gd (SubViewport 1920x1080 del árbol real de escena y autoloads)",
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
	print("[R3_UI_SMOKE] manifest: %d captures; UTC=%s" % [entries.size(), utc_now])
