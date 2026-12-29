extends Node
## UI smoke R2 — recorrido real de la economía jugable + capturas 1920×1080.
## Uso: Godot --path . --resolution 640x360 res://tests/ui_smoke_r2.tscn
## Escribe SOLO en docs/qa/evidence/r2/ (nunca en r1).

const RESOLUTION := Vector2i(1920, 1080)
const EVIDENCE_DIR := "res://docs/qa/evidence/r2/"
const ICON_DIR := "res://content/tsb/art/icons/"
const MARKET_BG := "res://content/tsb/art/market_bg.png"
const ADVISOR_PORTRAIT := "res://content/tsb/art/advisor_economy.png"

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
		print("GK2F_R2_UI_SMOKE_FAIL: autoloads ausentes")
		get_tree().quit(1)
		return
	_save.clear_all_saves()
	_viewport = SubViewport.new()
	_viewport.size = RESOLUTION
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_viewport.disable_3d = true
	add_child(_viewport)
	# R5: el arranque real muestra la intro antes del menú; este smoke R2 valida
	# el menú como pantalla inicial, así que desactiva la intro explícitamente
	# (sin relajar ninguna aserción).
	_ui.intro_enabled = false
	var scene_resource: PackedScene = load("res://scenes/main.tscn")
	_scene = scene_resource.instantiate() as Control
	_viewport.add_child(_scene)
	await _settle(4)
	_log("R2 UI_SMOKE start; viewport=%s screen=%s" % [str(_viewport.get_texture().get_size()), _ui.get_current_screen_id()])
	_check(_ui.get_current_screen_id() == "main_menu", "pantalla inicial main_menu")
	_check(not _ui.in_game, "HUD oculto fuera de partida")

	# ------------------------------------------------------------------ Nueva partida de campaña
	await _press("NewGameButton")
	_check_screen("new_game")
	_audit_enabled_buttons(_ui.get_current_screen(), "new_game_r2")
	var seed_input: LineEdit = _find_node(_ui.get_current_screen(), "SeedInput") as LineEdit
	_check(seed_input != null and seed_input.text == "1337", "semilla inicial 1337")
	await _press("StartGameButton")
	_check_screen("map")
	_check(_ui.in_game, "partida iniciada activa HUD")
	_check(_state.is_campaign, "la nueva partida inicia la campaña TSB-2")
	_check(_state.regions.size() == 47, "campaña con 47 regiones")
	_check(_state.get_owned_region_count() == 6, "Francia posee 6 regiones")
	_check(_state.year == 1337 and _state.quarter == 1, "nueva partida en Primavera 1337")
	_check(_state.treasury == 8000 and _state.prestige == 80, "tesoro inicial 8000 y prestigio 80")
	_expect_hud("Primavera 1337 — Tesoro: 8000 oro — PG: 38/38")
	_audit_enabled_buttons(_ui.get_hud(), "HUD")
	_audit_enabled_buttons(_ui.get_current_screen(), "map")
	var map_view: MapView = _find_node(_ui.get_current_screen(), "MapView") as MapView
	_check(map_view != null, "MapView presente en el mapa de campaña")
	_check(map_view != null and map_view.regions.size() == 47, "MapView carga las 47 regiones de campaña")
	_check(map_view != null and map_view.factions.size() == 14, "MapView carga las 14 facciones de campaña")
	await _capture("r2_mapa_campana_1337.png", "Mapa de la campaña Dos Coronas 1337 con 47 regiones coloreadas por facción")

	# Clic real por geometría en el mapa: región ajena y región propia.
	var map_screen: BaseScreen = _ui.get_current_screen()
	if map_view != null:
		await _settle(2)
		var londres_pos: Vector2 = map_view.get_region_view_center("region_londres")
		await _click_map_region(map_view, londres_pos)
		_check(map_screen.call("get_selected_region_id") == "region_londres", "clic real en el mapa selecciona Londres (Inglaterra)")
		var faction_enemy: Label = _find_node(map_screen, "RegionFactionLabel") as Label
		_check(faction_enemy != null and faction_enemy.text.contains("Inglaterra"), "ficha muestra la facción ajena (Inglaterra)")
		var treasure_enemy: Label = _find_node(map_screen, "RegionTreasureLabel") as Label
		_check(treasure_enemy != null and not treasure_enemy.visible, "tesoro oculto en región no propia")
		var borgona_pos: Vector2 = map_view.get_region_view_center("region_borgona")
		await _click_map_region(map_view, borgona_pos)
		_check(map_screen.call("get_selected_region_id") == "region_borgona", "clic real en el mapa selecciona Borgoña (Francia)")
		var region_name: Label = _find_node(map_screen, "RegionNameLabel") as Label
		_check(region_name != null and region_name.text == "Borgoña", "ficha muestra el nombre Borgoña")
		var faction_own: Label = _find_node(map_screen, "RegionFactionLabel") as Label
		_check(faction_own != null and faction_own.text.contains("Francia"), "ficha muestra Francia como dueña")
		var treasure_own: Label = _find_node(map_screen, "RegionTreasureLabel") as Label
		_check(treasure_own != null and treasure_own.visible and treasure_own.text.contains("8000 oro"), "tesoro propio 8000 oro visible en la ficha")
		var hint_own: Label = _find_node(map_screen, "RegionHintLabel") as Label
		_check(hint_own != null and hint_own.text.contains("Oficio:") and hint_own.text.contains("Artesanía"), "ficha de región propia muestra oficio y mejoras")
		await _capture("r2_mapa_region_propia.png", "Mapa de campaña con Borgoña seleccionada: ficha económica de región propia (tesoro 8000, oficio Artesanía)")
	else:
		_fail("no se pudo probar el clic del mapa")

	# Consejero ON/OFF en mapa.
	var advisor_before: PanelContainer = _find_node(_ui.get_current_screen(), "AdvisorPanel") as PanelContainer
	_check(advisor_before != null and advisor_before.visible, "Consejero visible por defecto en el mapa")
	await _press("HudAdvisorButton", _ui.get_hud())
	_check(_ui.advisor_enabled == false and _state.advisor_enabled == false, "HUD toggle desactiva Consejero en UI y State")
	var advisor_off: PanelContainer = _find_node(_ui.get_current_screen(), "AdvisorPanel") as PanelContainer
	_check(advisor_off != null and not advisor_off.visible, "panel de Consejero se oculta al desactivarlo")
	await _press("HudAdvisorButton", _ui.get_hud())
	_check(_ui.advisor_enabled == true and _state.advisor_enabled == true, "HUD toggle reactiva Consejero")

	# ------------------------------------------------------------------ Consejo: pestaña Economía
	await _press("HudCouncilButton", _ui.get_hud())
	_check_screen("council")
	_audit_enabled_buttons(_ui.get_current_screen(), "council_familia")
	await _press("MinistryTab_economy")
	_check(_ui.get_current_screen().call("get_active_ministry_id") == "economy", "pestaña Economía activa")
	var ministry_title: Label = _find_node(_ui.get_current_screen(), "MinistryTitle") as Label
	_check(ministry_title != null and ministry_title.text == "Economía", "título del ministerio Economía")
	var enabled_actions: Array[String] = []
	for spec in [["economy_market"], ["economy_jobs"], ["economy_expedition"], ["economy_build"]]:
		var button: Button = _find_node(_ui.get_current_screen(), "Action_%s_Button" % str(spec[0])) as Button
		_check(button != null and not button.disabled and button.pressed.get_connections().size() > 0, "acción de Economía habilitada: %s" % str(spec[0]))
		if button != null:
			enabled_actions.append(str(spec[0]))
	_check(enabled_actions.size() == 4, "las 4 acciones de Economía están habilitadas")
	_audit_enabled_buttons(_ui.get_current_screen(), "council_economia")
	await _press("HelpButton")
	_check_help("council")
	_check(_ui.get_help_text("council").contains("Economía"), "ayuda del Consejo menciona R2/Economía")
	await _press("HelpCloseButton", _scene)
	await _press("MinistryHelpButton")
	_check_help("economy")
	_check(_ui.get_help_text("economy").contains("Abrir mercado") and _ui.get_help_text("economy").contains("Enviar expedición"), "ayuda de Economía explica las 4 órdenes")
	await _press("HelpCloseButton", _scene)
	await _capture("r2_consejo_economia.png", "Consejo, ministerio de Economía: las 4 acciones habilitadas en R2 y hoja de ruta")
	# Otros ministerios: acciones deshabilitadas con fase.
	for spec in [["family", "R4"], ["military", "R3"], ["diplomacy", "R4"]]:
		await _press("MinistryTab_" + str(spec[0]))
		_check(_ui.get_current_screen().call("get_active_ministry_id") == str(spec[0]), "pestaña %s activa" % str(spec[0]))
		var buttons: Array = []
		_collect_buttons(_find_node(_ui.get_current_screen(), "ActionsList"), buttons)
		_check(buttons.size() >= 3, "%s lista al menos 3 acciones" % str(spec[0]))
		var disabled_ok: bool = true
		for entry in buttons:
			var action_button: Button = entry as Button
			if action_button == null or not action_button.disabled or not action_button.text.contains("Deshabilitada en R1") or not action_button.text.contains(str(spec[1])):
				disabled_ok = false
		_check(disabled_ok, "acciones de %s siguen deshabilitadas y etiquetadas %s" % [str(spec[0]), str(spec[1])])
		_audit_enabled_buttons(_ui.get_current_screen(), "council_" + str(spec[0]))
	await _press("MinistryTab_economy")
	_check(_ui.get_current_screen().call("get_active_ministry_id") == "economy", "vuelta a la pestaña Economía")

	# ------------------------------------------------------------------ Mercado bloqueado sin mercaderes
	var saved_merchants: int = int(_state.get_faction("france").get("merchants", 4))
	_state.factions["france"]["merchants"] = 0
	await _press("Action_economy_market_Button")
	_check_screen("council")
	_check(not _eco.is_market_open("france"), "mercado NO se abre sin mercaderes")
	_check(_engine.get_pg_remaining() == 38, "el intento bloqueado no gasta PG (38/38)")
	var feedback: Label = _find_node(_ui.get_current_screen(), "EconomyFeedback") as Label
	_check(feedback != null and feedback.visible and feedback.text.contains("mercaderes"), "EconomyFeedback muestra el motivo sin mercaderes")
	var advisor_text: Label = _find_node(_ui.get_current_screen(), "AdvisorText") as Label
	_check(advisor_text != null and advisor_text.text.contains("mercaderes"), "el Consejero explica el bloqueo por falta de mercaderes")
	await _capture("r2_mercado_bloqueado_sin_mercaderes.png", "Consejo: intento de abrir mercado sin mercaderes; aviso en EconomíaFeedback y en el Consejero; PG intactos")
	_state.factions["france"]["merchants"] = saved_merchants

	# ------------------------------------------------------------------ Abrir mercado + compra/venta
	await _press("Action_economy_market_Button")
	_check_screen("market")
	_check(_engine.get_pg_remaining() == 37, "abrir mercado consume 1 PG (38→37)")
	_check(_eco.is_market_open("france"), "mercado abierto para el trimestre")
	_audit_enabled_buttons(_ui.get_current_screen(), "market")
	_check(_find_node(_ui.get_current_screen(), "MarketTreasuryLabel") != null, "panel de tesoro presente en el mercado")
	var rows_ok: bool = true
	for gid in _eco.get_good_ids():
		if _find_node(_ui.get_current_screen(), "Buy_" + str(gid)) == null or _find_node(_ui.get_current_screen(), "Sell_" + str(gid)) == null:
			rows_ok = false
	_check(rows_ok, "el mercado lista los 12 bienes con botones Comprar/Vender")
	var price_grano: Label = _find_node(_ui.get_current_screen(), "MarketPrice_grano") as Label
	_check(price_grano != null and price_grano.text == "10.00 oro", "precio regional de grano en el mercado: 10.00 oro")
	var price_seda: Label = _find_node(_ui.get_current_screen(), "MarketPrice_seda") as Label
	_check(price_seda != null and price_seda.text == "75.60 oro", "precio regional de seda importada: 75.60 oro (recargo interzonal)")
	var stock_grano_0: int = _eco.get_stock("france", "grano")
	_check(stock_grano_0 == 12, "stock inicial de grano = 12")
	if ResourceLoader.exists(MARKET_BG):
		_check(_find_node(_ui.get_current_screen(), "MarketBackground") != null, "fondo de mercado OMG integrado en la pantalla")
	if ResourceLoader.exists(ICON_DIR + "grano.png"):
		var icons_ok: bool = true
		for gid in _eco.get_good_ids():
			if _find_node(_ui.get_current_screen(), "MarketIcon_" + str(gid)) == null:
				icons_ok = false
		_check(icons_ok, "los 12 iconos de bienes OMG se muestran en el mercado")
	if ResourceLoader.exists(ADVISOR_PORTRAIT):
		_check(_find_node(_ui.get_current_screen(), "AdvisorPortrait") != null, "retrato OMG del Consejero de economía integrado en el mercado")
	await _capture("r2_mercado_bienes.png", "Mercado del reino: 12 bienes con icono, precio regional, stock y botones Comprar/Vender")
	await _press("Buy_grano")
	_check_screen("market")
	_check(_state.treasury == 7990, "comprar 1 grano: tesoro 8000→7990")
	_check(_eco.get_stock("france", "grano") == 13, "comprar 1 grano: stock 12→13")
	var feedback_buy: Label = _find_node(_ui.get_current_screen(), "MarketFeedback") as Label
	_check(feedback_buy != null and feedback_buy.visible and feedback_buy.text.contains("Comprado: Grano"), "feedback de compra visible")
	await _capture("r2_mercado_operacion.png", "Mercado tras comprar 1 grano: tesoro 7990 oro, stock 13, feedback real de la operación")
	await _press("Sell_grano")
	_check_screen("market")
	_check(_state.treasury == 8000, "vender 1 grano: tesoro 7990→8000")
	_check(_eco.get_stock("france", "grano") == 12, "vender 1 grano: stock 13→12")
	var feedback_sell: Label = _find_node(_ui.get_current_screen(), "MarketFeedback") as Label
	_check(feedback_sell != null and feedback_sell.visible and feedback_sell.text.contains("Vendido: Grano"), "feedback de venta visible")
	await _press("BackButton")
	_check_screen("council")
	_check(_ui.get_current_screen().call("get_active_ministry_id") == "economy", "volver del mercado lleva al Consejo de Economía")

	# ------------------------------------------------------------------ Oficios (región propia; Bretaña → comercio)
	if ResourceLoader.exists(ADVISOR_PORTRAIT):
		_check(_find_node(_ui.get_current_screen(), "AdvisorPortrait") != null, "retrato del Consejero de economía visible en el Consejo de Economía")
	await _press("Action_economy_jobs_Button")
	_check_screen("crafts")
	_audit_enabled_buttons(_ui.get_current_screen(), "crafts")
	_check(_find_node(_ui.get_current_screen(), "CraftOption_region_bretana") != null, "Bretaña (propia) aparece con selector de oficio")
	_check(_find_node(_ui.get_current_screen(), "CraftOption_region_londres") == null, "una región ajena no aparece en la lista de oficios")
	var advisor_crafts: Label = _find_node(_ui.get_current_screen(), "AdvisorText") as Label
	_check(advisor_crafts != null and advisor_crafts.text.contains("ajenas"), "Consejero de oficios explica que las regiones ajenas se rechazan")
	var option: OptionButton = _find_node(_ui.get_current_screen(), "CraftOption_region_bretana") as OptionButton
	_check(option != null, "OptionButton de Bretaña encontrado")
	if option != null:
		option.select(2) # agriculture, crafts, commerce
	await _settle(1)
	var pg_before_craft: int = _engine.get_pg_remaining()
	await _press("AssignCraft_region_bretana")
	_check_screen("crafts")
	_check(_state.get_region("region_bretana").get("craft") == "commerce", "Bretaña queda asignada a comercio")
	_check(_engine.get_pg_remaining() == pg_before_craft - 1, "asignar oficio consume 1 PG (%d→%d)" % [pg_before_craft, _engine.get_pg_remaining()])
	var feedback_craft: Label = _find_node(_ui.get_current_screen(), "CraftsFeedback") as Label
	_check(feedback_craft != null and feedback_craft.visible and feedback_craft.text.contains("Oficio asignado"), "feedback de oficio asignado visible")
	await _capture("r2_oficios.png", "Asignar oficios: Bretaña (región propia) cambia a Comercio; coste 1 PG y producción futura")
	await _press("BackButton")
	_check_screen("council")
	await _press("Action_economy_expedition_Button")
	_check_screen("expedition")

	# ------------------------------------------------------------------ Expedición paso 1
	_check(_ui.get_current_screen().call("get_active_step") == 1, "expedición en paso 1")
	var step_ind: Label = _find_node(_ui.get_current_screen(), "StepIndicator") as Label
	_check(step_ind != null and step_ind.text == "Paso 1 de 3", "StepIndicator = Paso 1 de 3")
	_check(_find_node(_ui.get_current_screen(), "ChooseDest_region_burgos") != null and _find_node(_ui.get_current_screen(), "ChooseDest_region_el_cairo") != null, "destinos incluyen Burgos y El Cairo")
	_audit_enabled_buttons(_ui.get_current_screen(), "expedition_step1")
	await _capture("r2_expedicion_paso_1_destinos.png", "Expedición paso 1: destinos ajenos ordenados por beneficio esperado con la función de mejor comercio")
	# Ayuda paso a paso
	await _press("HelpButton")
	_check_help("expedition")
	var help_text: Label = _find_node(_scene, "HelpText") as Label
	_check(help_text != null and help_text.text.contains("PASO 1") and help_text.text.contains("PASO 2") and help_text.text.contains("PASO 3"), "la ayuda «?» de expedición contiene PASO 1, PASO 2 y PASO 3")
	await _capture("r2_ayuda_expedicion.png", "Ayuda contextual «?» de expedición: flujo paso a paso (PASO 1 destino, PASO 2 mercaderes/capital, PASO 3 confirmar)")
	await _press("HelpCloseButton", _scene)
	_check(not _ui.is_help_open(), "ayuda de expedición se cierra")

	# ------------------------------------------------------------------ Expedición paso 2
	await _press("ChooseDest_region_burgos")
	_check_screen("expedition")
	_check(_ui.get_current_screen().call("get_active_step") == 2, "expedición en paso 2 tras elegir Burgos")
	var step_ind2: Label = _find_node(_ui.get_current_screen(), "StepIndicator") as Label
	_check(step_ind2 != null and step_ind2.text == "Paso 2 de 3", "StepIndicator = Paso 2 de 3")
	var advice2: Label = _find_node(_ui.get_current_screen(), "StepAdvice") as Label
	_check(advice2 != null and advice2.text.contains("Paso 2"), "Consejero de paso 2 visible")
	_audit_enabled_buttons(_ui.get_current_screen(), "expedition_step2")
	var mspin: SpinBox = _find_node(_ui.get_current_screen(), "MerchantsSpin") as SpinBox
	var cspin: SpinBox = _find_node(_ui.get_current_screen(), "CapitalSpin") as SpinBox
	_check(mspin != null and int(mspin.value) == 2, "MerchantsSpin por defecto = 2")
	_check(cspin != null and int(cspin.value) == 500, "CapitalSpin por defecto = 500 oro")
	if mspin != null:
		mspin.value = 2
	if cspin != null:
		cspin.value = 500
	await _settle(2)
	var est_best: Label = _find_node(_ui.get_current_screen(), "EstimateBestGood") as Label
	var est_cap: Label = _find_node(_ui.get_current_screen(), "EstimateCapitalUsed") as Label
	var est_exp: Label = _find_node(_ui.get_current_screen(), "EstimateExpectedProfit") as Label
	var est_risk: Label = _find_node(_ui.get_current_screen(), "EstimateRisk") as Label
	_check(est_best != null and est_best.text.contains("Caballos"), "estimación: mejor bien = Caballos")
	_check(est_cap != null and est_cap.text.contains("480"), "estimación: capital usado = 480 oro")
	_check(est_exp != null and est_exp.text.contains("151"), "estimación: beneficio esperado = 151 oro")
	_check(est_risk != null and est_risk.text.contains("20%") and est_risk.text.contains("medio"), "estimación: riesgo = 20 % (medio)")
	await _capture("r2_expedicion_paso_2_estimacion.png", "Expedición paso 2: destino Burgos, 2 mercaderes y 500 oro; mejor bien Caballos, capital 480, beneficio esperado 151 y riesgo 20 %")
	await _press("NextButton")
	_check_screen("expedition")
	_check(_ui.get_current_screen().call("get_active_step") == 3, "expedición en paso 3")
	var step_ind3: Label = _find_node(_ui.get_current_screen(), "StepIndicator") as Label
	_check(step_ind3 != null and step_ind3.text == "Paso 3 de 3", "StepIndicator = Paso 3 de 3")
	var advice3: Label = _find_node(_ui.get_current_screen(), "StepAdvice") as Label
	_check(advice3 != null and advice3.text.contains("Paso 3"), "Consejero de paso 3 visible")
	_audit_enabled_buttons(_ui.get_current_screen(), "expedition_step3")
	await _capture("r2_expedicion_paso_3_confirmar.png", "Expedición paso 3: resumen completo (destino, mercaderes, capital, retorno, riesgo y beneficio esperado) y confirmación")
	var treasury_before_send: int = _state.treasury
	var pg_before_send: int = _engine.get_pg_remaining()
	await _press("ConfirmExpeditionButton")
	_check_screen("expedition")
	_check(_engine.get_pg_remaining() == pg_before_send - 2, "enviar expedición consume 2 PG (%d→%d)" % [pg_before_send, _engine.get_pg_remaining()])
	_check(_state.treasury == treasury_before_send - 480, "el capital usado (480) se descuenta del tesoro")
	_check(_eco.get_active_expeditions("france").size() == 1, "la expedición queda activa")
	_check(_eco.get_available_merchants("france") == 2, "2 mercaderes quedan reservados (4→2 disponibles)")
	var success_title: Label = _find_node(_ui.get_current_screen(), "ExpeditionSuccessTitle") as Label
	var success_text: Label = _find_node(_ui.get_current_screen(), "ExpeditionSuccessText") as Label
	_check(success_title != null and success_title.text == "Expedición enviada", "pantalla de éxito de expedición")
	_check(success_text != null and success_text.text.contains("Burgos") and success_text.text.contains("Otoño 1337"), "texto de éxito: destino Burgos y retorno Otoño 1337")
	_audit_enabled_buttons(_ui.get_current_screen(), "expedition_enviada")
	await _capture("r2_expedicion_enviada.png", "Expedición enviada a Burgos: 2 mercaderes y 480 oro comprometidos; retorno al final del trimestre Otoño 1337")
	await _press("ExpeditionDoneButton")
	_check_screen("map")
	_check(_state.year == 1337 and _state.quarter == 1, "el mapa sigue en Primavera 1337 tras enviar la expedición")

	# ------------------------------------------------------------------ Construir talleres en Borgoña
	await _press("HudCouncilButton", _ui.get_hud())
	_check_screen("council")
	await _press("MinistryTab_economy")
	await _press("Action_economy_build_Button")
	_check_screen("build")
	_audit_enabled_buttons(_ui.get_current_screen(), "build")
	_check(_find_node(_ui.get_current_screen(), "BuildRegion_region_borgona") != null, "Borgoña aparece en la lista de construcción")
	_check(_find_node(_ui.get_current_screen(), "Build_region_londres_granary") == null, "una región ajena no aparece en la lista de construcción")
	var build_btn: Button = _find_node(_ui.get_current_screen(), "Build_region_borgona_workshops") as Button
	_check(build_btn != null and not build_btn.disabled, "botón Construir Talleres en Borgoña disponible")
	var pg_before_build: int = _engine.get_pg_remaining()
	var treasury_before_build: int = _state.treasury
	await _press("Build_region_borgona_workshops")
	_check_screen("build")
	_check(_engine.get_pg_remaining() == pg_before_build - 3, "construir talleres consume 3 PG (%d→%d)" % [pg_before_build, _engine.get_pg_remaining()])
	_check(_state.treasury == treasury_before_build - 500, "construir talleres descuenta 500 oro")
	var build_region: Dictionary = _state.get_region("region_borgona")
	_check((build_region.get("build_queue", []) as Array).size() == 1, "la cola de obra de Borgoña tiene 1 entrada")
	_check(int(((build_region.get("build_queue", []) as Array)[0] as Dictionary).get("remaining_quarters", 0)) == 3, "talleres: 3 trimestres de obra")
	_check(not (build_region.get("buildings", []) as Array).has("workshops"), "talleres aún no está activo en la obra")
	var build_feedback: Label = _find_node(_ui.get_current_screen(), "BuildFeedback") as Label
	_check(build_feedback != null and build_feedback.visible and build_feedback.text.contains("Obra iniciada en Borgoña"), "feedback de obra iniciada visible")
	var queue_label: Label = _find_node(_ui.get_current_screen(), "BuildQueue_region_borgona") as Label
	_check(queue_label != null and queue_label.text.contains("En obra: Talleres"), "cola visible en la ficha de Borgoña")
	var build_btn_after: Button = _find_node(_ui.get_current_screen(), "Build_region_borgona_workshops") as Button
	_check(build_btn_after != null and build_btn_after.disabled and build_btn_after.text.contains("En obra: Talleres"), "el botón de talleres queda deshabilitado mientras está en cola")
	await _capture("r2_construccion_cola.png", "Construir: Talleres en cola en Borgoña (500 oro, 3 PG, 3 trimestres); cola visible y botón deshabilitado durante la obra")
	await _press("BackButton")
	_check_screen("council")

	# ------------------------------------------------------------------ Q1 1337
	await _end_turn_via_ui()
	_check(_state.year == 1337 and _state.quarter == 2, "Q1 resuelto: Verano 1337")
	var bull1: Dictionary = _current_bulletin_result()
	_check_bulletin_categories()
	_check_bulletin_economic_texts(500)
	var er1: Dictionary = bull1.get("economy_result", {})
	_check(int((er1.get("production", {}) as Dictionary).get("madera", -1)) == 10, "Q1: madera de Borgoña = 10 (talleres aún en obra)")
	_check(int((er1.get("production", {}) as Dictionary).get("seda", 0)) >= 3, "Q1: Bretaña en comercio produce seda además de Isla de Francia")
	_check((er1.get("completed_builds", []) as Array).is_empty(), "Q1: ninguna obra terminada")
	_check((er1.get("expeditions", []) as Array).is_empty(), "Q1: la expedición no se resuelve todavía")
	_check(_eco.get_active_expeditions("france").size() == 1, "Q1: expedición activa")
	_check(int(((state_region_build_queue("region_borgona"))[0] as Dictionary).get("remaining_quarters", 0)) == 2, "Q1: talleres quedan en 2 trimestres")
	_audit_enabled_buttons(_ui.get_current_screen(), "bulletin_q1")
	await _capture("r2_boletin_trimestral_q1.png", "Boletín de Primavera 1337: desglose económico real, evento RNG y construcción de 500 oro")
	await _press("ContinueButton")
	_check_screen("map")

	# ------------------------------------------------------------------ Q2 1337
	await _end_turn_via_ui()
	_check(_state.year == 1337 and _state.quarter == 3, "Q2 resuelto: Otoño 1337")
	var bull2: Dictionary = _current_bulletin_result()
	var er2: Dictionary = bull2.get("economy_result", {})
	_check(int((er2.get("production", {}) as Dictionary).get("madera", -1)) == 10, "Q2: madera sigue en 10 (talleres sin terminar)")
	_check((er2.get("expeditions", []) as Array).is_empty(), "Q2: la expedición sigue activa")
	_check(int(((state_region_build_queue("region_borgona"))[0] as Dictionary).get("remaining_quarters", 0)) == 1, "Q2: talleres quedan en 1 trimestre")
	_audit_enabled_buttons(_ui.get_current_screen(), "bulletin_q2")
	await _press("ContinueButton")
	_check_screen("map")

	# ------------------------------------------------------------------ Q3 1337: resolución de expedición + taller + boletín económico
	await _end_turn_via_ui()
	_check(_state.year == 1337 and _state.quarter == 4, "Q3 resuelto: Invierno 1337")
	var bull3: Dictionary = _current_bulletin_result()
	var er3: Dictionary = bull3.get("economy_result", {})
	var exp_results: Array = er3.get("expeditions", [])
	_check(exp_results.size() == 1, "Q3: la expedición se resuelve al tercer trimestre (N=2)")
	_check(_eco.get_active_expeditions("france").size() == 0, "Q3: no quedan expediciones activas")
	_check(_eco.get_available_merchants("france") == 4, "Q3: los mercaderes quedan libres (4 disponibles)")
	var outcome: String = str((exp_results[0] as Dictionary).get("outcome", "")) if not exp_results.is_empty() else ""
	_check(["gold", "goods", "failure"].has(outcome), "Q3: resultado de la expedición en {oro, mercancías, pérdida}: %s" % outcome)
	if outcome == "goods":
		_check(int(((exp_results[0] as Dictionary).get("goods_returned", {}) as Dictionary).get("caballos", 0)) == 8, "Q3: retorno en mercancías con 8 caballos")
	elif outcome == "gold":
		_check(int((exp_results[0] as Dictionary).get("gold_returned", 0)) > 0, "Q3: retorno en oro con tesoro incrementado")
	else:
		_check(int((exp_results[0] as Dictionary).get("gold_returned", 0)) > 0, "Q3: pérdida parcial con retorno de oro")
	var completed: Array = er3.get("completed_builds", [])
	_check(completed.size() == 1 and str((completed[0] as Dictionary).get("improvement", "")) == "workshops", "Q3: talleres termina la obra")
	_check((state_region_buildings("region_borgona") as Array).has("workshops"), "Q3: talleres pasa a edificios construidos")
	_check((state_region_build_queue("region_borgona") as Array).is_empty(), "Q3: la cola de obra de Borgoña queda vacía")
	var q3_prod: Dictionary = er3.get("production", {})
	_check(int(q3_prod.get("madera", 0)) == 12, "Q3: la producción de madera pasa a 12 con talleres activos")
	_check(int(q3_prod.get("hierro", 0)) == 3, "Q3: la producción de hierro pasa a 3 con talleres activos")
	_check_bulletin_categories()
	_check_bulletin_economic_texts(0)
	var labels3: Array = []
	_collect_labels(_ui.get_current_screen(), labels3)
	var text3: String = "\n".join(labels3)
	_check(text3.contains("Obras terminadas: Talleres (Borgoña)"), "Q3: el boletín anuncia la obra terminada")
	_check(text3.contains("Expediciones:"), "Q3: el boletín muestra el desglose de expediciones")
	if ResourceLoader.exists(ICON_DIR + "grano.png"):
		_check(_find_node(_ui.get_current_screen(), "BulletinProductionIcons") != null, "Q3: el boletín muestra la franja de iconos OMG de producción")
	_audit_enabled_buttons(_ui.get_current_screen(), "bulletin_q3")
	await _capture("r2_boletin_economico.png", "Boletín de Otoño 1337: ingresos/gastos reales, evento RNG, expedición resuelta y obra de talleres terminada (madera 10→12)")
	await _press("ContinueButton")
	_check_screen("map")
	await _capture("r2_mapa_campana_invierno_1337.png", "Mapa de la campaña en Invierno 1337 tras resolver expedición y taller; tesoro y stock actualizados")

	# ------------------------------------------------------------------ Q4 1337 → año 1338
	await _end_turn_via_ui()
	_check(_state.year == 1338 and _state.quarter == 1, "Q4 resuelto: Invierno cierra 1337 y abre 1338")
	_check(_state.chronicle.size() == 1, "crónica anual añadida al estado")
	var annual_continue: Button = _find_node(_ui.get_current_screen(), "ContinueButton") as Button
	_check(annual_continue != null and annual_continue.text == "Ver crónica del año 1337", "boletín anual ofrece Ver crónica del año 1337")
	_audit_enabled_buttons(_ui.get_current_screen(), "bulletin_q4")
	await _press("ContinueButton")
	_check_screen("chronicle")
	var chronicle_title: Label = _find_node(_ui.get_current_screen(), "ChronicleTitle") as Label
	_check(chronicle_title != null and chronicle_title.text == "Crónica del año 1337", "pantalla Crónica del año 1337")
	_audit_enabled_buttons(_ui.get_current_screen(), "chronicle")
	await _press("ContinueButton")
	_check_screen("map")
	_check(_state.year == 1338 and _state.quarter == 1, "año 1338 en Primavera")
	await _capture("r2_mapa_campana_1338.png", "Mapa de la campaña en Primavera 1338 con el estado económico de Francia (47 regiones)")

	# ------------------------------------------------------------------ Guardar / cargar por UI
	await _press("HudSaveButton", _ui.get_hud())
	_check_screen("save_load")
	_audit_enabled_buttons(_ui.get_current_screen(), "save_load_save")
	await _press("SlotButton_slot_1")
	_check_screen("save_load")
	var toast: Label = _find_node(_ui.get_current_screen(), "ToastLabel") as Label
	_check(toast != null and toast.text.contains("Partida guardada"), "feedback de guardado en Ranura 1")
	var saved_year: int = _state.year
	var saved_quarter: int = _state.quarter
	var saved_treasury: int = _state.treasury
	var saved_rng_state: String = _state.rng_state
	var saved_rng_pos: int = _state.rng_position
	var saved_grano: int = _eco.get_stock("france", "grano")
	var saved_caballos: int = _eco.get_stock("france", "caballos")
	var saved_buildings: Array = (state_region_buildings("region_borgona") as Array).duplicate()
	var saved_expeditions: int = _eco.get_active_expeditions("france").size()
	var saved_event_log: int = _state.economy.get("event_log", []).size()
	var saved_hud: String = _engine.get_hud_text()
	var slot_versions: Dictionary = {}
	for s in _save.get_save_slots():
		slot_versions[str((s as Dictionary).get("slot", ""))] = int((s as Dictionary).get("version", -1))
	_check_eq(int(slot_versions.get("slot_1", -1)), 2, "Ranura 1 guardada con SAVE_VERSION 2")
	await _capture("r2_guardar_partida.png", "Guardar partida: Ranura 1 guardada con metadatos de la campaña (versión 2)")
	await _press("CancelButton")
	_check_screen("map")

	# Avanzar un trimestre para demostrar que Cargar restaura el estado anterior.
	await _end_turn_via_ui()
	_check(_state.year == 1338 and _state.quarter == 2, "un trimestre después: Verano 1338")
	await _press("ContinueButton")
	_check_screen("map")
	await _press("HudLoadButton", _ui.get_hud())
	_check_screen("save_load")
	_audit_enabled_buttons(_ui.get_current_screen(), "save_load_load")
	await _press("SlotButton_slot_1")
	_check_screen("map")
	_check(_state.year == saved_year and _state.quarter == saved_quarter, "Cargar Ranura 1 restaura año/trimestre (1338 Primavera)")
	_check(_state.treasury == saved_treasury, "Cargar Ranura 1 restaura tesoro (%d oro)" % saved_treasury)
	_check(_state.rng_state == saved_rng_state, "Cargar Ranura 1 restaura el estado del RNG")
	_check(_state.rng_position == saved_rng_pos, "Cargar Ranura 1 restaura rng_position")
	_check(_eco.get_stock("france", "grano") == saved_grano, "Cargar Ranura 1 restaura stock de grano")
	_check(_eco.get_stock("france", "caballos") == saved_caballos, "Cargar Ranura 1 restaura stock de caballos")
	_check_eq(state_region_buildings("region_borgona"), saved_buildings, "Cargar Ranura 1 restaura edificios construidos (talleres)")
	_check(_eco.get_active_expeditions("france").size() == saved_expeditions, "Cargar Ranura 1 restaura expediciones activas")
	_check(_state.economy.get("event_log", []).size() == saved_event_log, "Cargar Ranura 1 restaura event_log")
	_check(_engine.get_hud_text() == saved_hud, "HUD idéntico tras cargar Ranura 1")
	_audit_enabled_buttons(_ui.get_current_screen(), "map_after_load")
	await _capture("r2_cargar_partida.png", "Cargar partida: Ranura 1 restaura tesoro, stock, edificios, expediciones, RNG y HUD")

	# ------------------------------------------------------------------ Cierre y manifiestos de capturas
	_write_capture_manifests()
	_check(_captures.size() >= 8, "UI smoke R2 con al menos 8 capturas nuevas (%d)" % _captures.size())
	_check(FileAccess.file_exists(EVIDENCE_DIR + "capture_manifest.json"), "capture_manifest.json de R2 escrito")
	_check(FileAccess.file_exists(EVIDENCE_DIR + "SHA256SUMS"), "SHA256SUMS de R2 escrito")
	# Deja que se procesen los queue_free pendientes antes de cerrar el árbol.
	await _settle(8)
	print("")
	print("=== R2 UI SMOKE SUMMARY ===")
	print("PASS=%d FAIL=%d CAPTURES=%d" % [_passed, _failed, _captures.size()])
	if _failed > 0:
		for failure in _failures:
			print("FAILED: " + failure)
		print("GK2F_R2_UI_SMOKE_FAILED")
		get_tree().quit(1)
		return
	print("GK2F_R2_UI_SMOKE_OK captures=%d" % _captures.size())
	get_tree().quit(0)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _log(message: String) -> void:
	print("[R2_UI_SMOKE] " + message)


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
	print("[R2_UI_SMOKE] press %s" % button_name)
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


func _check_bulletin_categories() -> void:
	var labels: Array = []
	_collect_labels(_ui.get_current_screen(), labels)
	var text: String = "\n".join(labels)
	for title in ["Ingresos y gastos", "Apoyo", "Acciones", "Corte", "Eventos"]:
		_check(text.contains(str(title)), "boletín muestra categoría %s" % str(title))


func _check_bulletin_economic_texts(construction_amount: int) -> void:
	var labels: Array = []
	_collect_labels(_ui.get_current_screen(), labels)
	var text: String = "\n".join(labels)
	_check(text.contains("Producción del trimestre:"), "boletín: «Producción del trimestre»")
	_check(text.contains("Oro de comercio producido: +"), "boletín: «Oro de comercio producido»")
	_check(text.contains("Mercado: ventas +"), "boletín: «Mercado:» con ventas y compras")
	_check(text.contains("Salarios y mantenimiento: −"), "boletín: «Salarios y mantenimiento»")
	_check(text.contains("Construcción: −%d oro" % construction_amount), "boletín: «Construcción» con el importe del trimestre")
	_check(text.contains("Resultado del trimestre:"), "boletín: «Resultado del trimestre»")
	_check(text.contains("Tesoro:"), "boletín: tesoro tras el resultado")


func state_region_buildings(rid: String) -> Array:
	if _state == null:
		return []
	var region: Dictionary = _state.get_region(rid)
	var value: Variant = region.get("buildings", [])
	return (value as Array).duplicate() if typeof(value) == TYPE_ARRAY else []


func state_region_build_queue(rid: String) -> Array:
	if _state == null:
		return []
	var region: Dictionary = _state.get_region(rid)
	var value: Variant = region.get("build_queue", [])
	return (value as Array).duplicate() if typeof(value) == TYPE_ARRAY else []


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
		"phase": "R2",
		"captured_by": "tests/ui_smoke_r2.gd (SubViewport 1920x1080 del árbol real de escena y autoloads)",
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
	print("[R2_UI_SMOKE] manifest: %d captures; UTC=%s" % [entries.size(), utc_now])
