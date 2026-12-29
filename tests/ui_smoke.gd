extends Node
## Recorrido automático de UI + capturas 1920×1080.
## Uso: Godot --path . res://tests/ui_smoke.tscn
## La escena se renderiza en un SubViewport de 1920×1080 para que las capturas
## tengan ese tamaño exacto con independencia de la ventana anfitriona.

const RESOLUTION := Vector2i(1920, 1080)
const EVIDENCE_DIR := "res://docs/qa/evidence/r1/"
const REQUIRED_HELP_KEYS := ["main_menu", "world_map", "council", "family", "military", "economy", "diplomacy", "year_end"]

var _viewport: SubViewport
var _scene: Control
var _ui: UIManager
var _engine: TurnEngine
var _state: GameState
var _save: SaveManager
var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _captures: Array[String] = []


func _ready() -> void:
	await _run()


func _run() -> void:
	var abs_dir: String = ProjectSettings.globalize_path(EVIDENCE_DIR)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	_ui = get_node_or_null("/root/UI") as UIManager
	_engine = get_node_or_null("/root/Engine") as TurnEngine
	_state = get_node_or_null("/root/State") as GameState
	_save = get_node_or_null("/root/Save") as SaveManager
	if _ui == null or _engine == null or _state == null or _save == null:
		print("GK2F_R1_UI_SMOKE_FAIL: autoloads ausentes")
		get_tree().quit(1)
		return
	_save.clear_all_saves()
	_viewport = SubViewport.new()
	_viewport.size = RESOLUTION
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_viewport.disable_3d = true
	add_child(_viewport)
	# R5: el arranque real muestra la intro antes del menú; este smoke R1 valida
	# el menú como pantalla inicial, así que desactiva la intro explícitamente
	# (sin relajar ninguna aserción).
	_ui.intro_enabled = false
	var scene_resource: PackedScene = load("res://scenes/main.tscn")
	_scene = scene_resource.instantiate() as Control
	_viewport.add_child(_scene)
	await _settle(4)
	_log("UI_SMOKE start; viewport=%s screen=%s" % [str(_viewport.get_texture().get_size()), _ui.get_current_screen_id()])
	_check(_ui.get_current_screen_id() == "main_menu", "pantalla inicial main_menu")
	_check(not _ui.in_game, "HUD oculto fuera de partida")
	_audit_enabled_buttons(_ui.get_current_screen(), "main_menu")

	# Ayuda del menú principal.
	await _press("HelpButton")
	_check_help("main_menu")
	await _press("HelpCloseButton", _scene)
	_check(not _ui.is_help_open(), "ayuda del menú se cierra")

	# Ruta Cargar desde el menú (sin saves): pantalla vacía y vuelta.
	await _press("LoadGameButton")
	_check_screen("save_load")
	_check(not _ui.in_game, "Cargar desde menú no activa HUD")
	var empty_slot_button: Button = _find_node(_ui.get_current_screen(), "SlotButton_slot_1") as Button
	_check(empty_slot_button != null and empty_slot_button.disabled, "slot vacío deshabilitado en Cargar")
	_audit_enabled_buttons(_ui.get_current_screen(), "save_load_vacio")
	await _press("CancelButton")
	_check_screen("main_menu")

	# Nueva partida.
	await _press("NewGameButton")
	_check_screen("new_game")
	_audit_enabled_buttons(_ui.get_current_screen(), "new_game")
	var seed_input: LineEdit = _find_node(_ui.get_current_screen(), "SeedInput") as LineEdit
	_check(seed_input != null and seed_input.text == "1337", "semilla inicial 1337")

	# Verificar que los datos de ayuda mínimos existen antes de recorrer.
	var missing_help: Array[String] = []
	for help_key in REQUIRED_HELP_KEYS:
		if not _ui.help_contexts.has(help_key):
			missing_help.append(str(help_key))
	_check(_ui.get_help_keys().size() >= 8 and missing_help.is_empty(), "data/context_help.json ≥8 claves mínimas")

	# Esperar un frame virtual para que el SubViewport complete el layout.
	await _settle(2)
	var start_button: Button = _find_node(_ui.get_current_screen(), "StartGameButton") as Button
	await _press("StartGameButton")
	_check_screen("map")
	_check(_ui.in_game, "partida iniciada activa HUD")
	_check(_state.year == 1337 and _state.quarter == 1, "nueva partida en Primavera 1337")
	_check(_state.treasury == 8000 and _state.prestige == 80, "tesoro inicial 8000 y prestigio 80")
	_expect_hud("Primavera 1337 — Tesoro: 8000 oro — PG: 38/38")
	_audit_enabled_buttons(_ui.get_hud(), "HUD")
	_audit_enabled_buttons(_ui.get_current_screen(), "map")
	await _capture("r1_season_1_primavera_1337.png")
	_log("captured spring map")

	# Ayuda contextual del mapa + captura.
	await _press("HelpButton")
	_check_help("world_map")
	_check(not _ui.is_help_open() or _ui.get_open_help_context() == "world_map", "ayuda de mapa abierta en contexto world_map")
	await _capture("r1_ayuda_mapa.png")
	await _press("HelpCloseButton", _scene)
	_check(not _ui.is_help_open(), "ayuda de mapa se cierra")

	# Consejero conmutable y efecto visible.
	var advisor_before: PanelContainer = _find_node(_ui.get_current_screen(), "AdvisorPanel") as PanelContainer
	_check(advisor_before != null and advisor_before.visible, "Consejero visible por defecto en el mapa")
	await _press("HudAdvisorButton", _ui.get_hud())
	_check(_ui.advisor_enabled == false and _state.advisor_enabled == false, "HUD toggle desactiva Consejero en UI y State")
	var advisor_off: PanelContainer = _find_node(_ui.get_current_screen(), "AdvisorPanel") as PanelContainer
	_check(advisor_off != null and not advisor_off.visible, "panel de Consejero se oculta al desactivarlo")
	await _capture("r1_consejero_desactivado.png")
	await _press("HudAdvisorButton", _ui.get_hud())
	_check(_ui.advisor_enabled == true and _state.advisor_enabled == true, "HUD toggle reactiva Consejero en UI y State")
	var advisor_on: PanelContainer = _find_node(_ui.get_current_screen(), "AdvisorPanel") as PanelContainer
	_check(advisor_on != null and advisor_on.visible, "panel de Consejero reaparece")

	# Clic real por geometría en el mapa (Berry propia; Aquitania ajena).
	var map_screen: BaseScreen = _ui.get_current_screen()
	var map_view: MapView = _find_node(map_screen, "MapView") as MapView
	_check(map_view != null, "MapView presente en la pantalla de mapa")
	await _settle(2)
	if map_view != null:
		var aquitania_pos: Vector2 = map_view.get_region_view_center("aquitania")
		await _click_map_region(map_view, aquitania_pos)
		_check(map_screen.call("get_selected_region_id") == "aquitania", "clic en mapa selecciona Aquitania")
		var faction_label: Label = _find_node(map_screen, "RegionFactionLabel") as Label
		_check(faction_label != null and faction_label.text == "Facción: Inglaterra", "ficha muestra la facción de la región clicada")
		var treasure_enemy: Label = _find_node(map_screen, "RegionTreasureLabel") as Label
		_check(treasure_enemy != null and not treasure_enemy.visible, "tesoro oculto en región no propia")
		var berry_pos: Vector2 = map_view.get_region_view_center("berry")
		await _click_map_region(map_view, berry_pos)
		_check(map_screen.call("get_selected_region_id") == "berry", "clic en mapa selecciona Berry")
		var region_name: Label = _find_node(map_screen, "RegionNameLabel") as Label
		_check(region_name != null and region_name.text == "Berry", "panel lateral muestra el nombre Berry")
		var faction_own: Label = _find_node(map_screen, "RegionFactionLabel") as Label
		_check(faction_own != null and faction_own.text == "Facción: Francia", "panel lateral muestra Francia")
		var treasure_own: Label = _find_node(map_screen, "RegionTreasureLabel") as Label
		_check(treasure_own != null and treasure_own.visible and treasure_own.text.contains("8000 oro"), "tesoro propio 8000 oro visible en ficha")
		await _capture("r1_mapa_region_seleccionada.png")
	else:
		_fail("no se pudo probar el clic del mapa")

	# Consejo: 4 ministerios navegables; ayuda general y de cada ministerio.
	await _press("HudCouncilButton", _ui.get_hud())
	_check_screen("council")
	_audit_enabled_buttons(_ui.get_current_screen(), "council_inicial")
	await _press("HelpButton")
	_check_help("council")
	await _press("HelpCloseButton", _scene)
	var ministry_specs: Array = [
		["family", "Familia", "R4", "r1_consejo_familia.png"],
		["military", "Militar", "R3", "r1_consejo_militar.png"],
		["economy", "Economía", "R2", "r1_consejo_economia.png"],
		["diplomacy", "Diplomacia", "R4", "r1_consejo_diplomacia.png"],
	]
	for spec in ministry_specs:
		var ministry_id: String = str(spec[0])
		var ministry_name: String = str(spec[1])
		var phase: String = str(spec[2])
		var filename: String = str(spec[3])
		if _ui.get_current_screen().call("get_active_ministry_id") != ministry_id:
			await _press("MinistryTab_" + ministry_id)
		_check_screen("council")
		_check(_ui.get_current_screen().call("get_active_ministry_id") == ministry_id, "pestaña %s activa" % ministry_name)
		var ministry_title: Label = _find_node(_ui.get_current_screen(), "MinistryTitle") as Label
		_check(ministry_title != null and ministry_title.text == ministry_name, "título del ministerio %s" % ministry_name)
		var action_buttons: Array = []
		_collect_future_buttons(_find_node(_ui.get_current_screen(), "ActionsList"), action_buttons)
		_check(not action_buttons.is_empty(), "%s lista acciones futuras" % ministry_name)
		var disabled_ok: bool = true
		for entry in action_buttons:
			var action_button: Button = entry as Button
			if action_button == null or not action_button.disabled or not action_button.text.contains(phase) or not action_button.text.contains("Deshabilitada en R1"):
				disabled_ok = false
		_check(disabled_ok, "acciones de %s deshabilitadas, con fase %s visible" % [ministry_name, phase])
		_audit_enabled_buttons(_ui.get_current_screen(), "council_" + ministry_id)
		await _press("MinistryHelpButton")
		_check_help(ministry_id)
		await _press("HelpCloseButton", _scene)
		await _capture(filename)
		_log("captured council %s (%d acciones futuras)" % [ministry_name, action_buttons.size()])

	# Confirmar / corregir / confirmar de verdad.
	await _press("HudEndTurnButton", _ui.get_hud())
	_check_screen("confirm")
	_audit_enabled_buttons(_ui.get_current_screen(), "confirm")
	var confirm_title: Label = _find_node(_ui.get_current_screen(), "ConfirmTitle") as Label
	_check(confirm_title != null and confirm_title.text == "¿Confirmas tus órdenes?", "título exacto ¿Confirmas tus órdenes?")
	var empty_log_label: Label = _find_node(_ui.get_current_screen(), "OrderLogEmptyLabel") as Label
	_check(empty_log_label != null, "registro del trimestre muestra estado sin órdenes")
	await _capture("r1_confirmar_ordenes.png")
	await _press("CorrectButton")
	_check_screen("council")
	_check(_state.quarter == 1, "Corregir no avanza el trimestre")
	await _press("HudEndTurnButton", _ui.get_hud())
	_check_screen("confirm")
	await _press("ConfirmButton")
	_check_screen("bulletin")
	_check(_state.year == 1337 and _state.quarter == 2, "Confirmar avanza a Verano 1337")
	_check_bulletin_categories()
	_expect_hud("Verano 1337 — Tesoro: 8000 oro — PG: 38/38")
	await _capture("r1_boletin_trimestral.png")
	_audit_enabled_buttons(_ui.get_current_screen(), "bulletin_q1")
	await _press("ContinueButton")
	_check_screen("map")
	_expect_hud("Verano 1337 — Tesoro: 8000 oro — PG: 38/38")
	await _capture("r1_season_2_verano_1337.png")

	# Q2 → Otoño.
	await _press("HudEndTurnButton", _ui.get_hud())
	_check_screen("confirm")
	await _press("ConfirmButton")
	_check_screen("bulletin")
	await _press("ContinueButton")
	_check_screen("map")
	_check(_state.year == 1337 and _state.quarter == 3, "Otoño 1337 alcanzado")
	_expect_hud("Otoño 1337 — Tesoro: 8000 oro — PG: 38/38")
	await _capture("r1_season_3_otono_1337.png")

	# Q3 → Invierno.
	await _press("HudEndTurnButton", _ui.get_hud())
	_check_screen("confirm")
	await _press("ConfirmButton")
	_check_screen("bulletin")
	await _press("ContinueButton")
	_check_screen("map")
	_check(_state.year == 1337 and _state.quarter == 4, "Invierno 1337 alcanzado")
	_expect_hud("Invierno 1337 — Tesoro: 8000 oro — PG: 38/38")
	await _capture("r1_season_4_invierno_1337.png")

	# Q4 → cierre de año → boletín anual → Crónica del año 1337 → año 2.
	await _press("HudEndTurnButton", _ui.get_hud())
	_check_screen("confirm")
	await _press("ConfirmButton")
	_check_screen("bulletin")
	_check(_state.year == 1338 and _state.quarter == 1, "Invierno cierra 1337 y abre 1338")
	_check(_state.chronicle.size() == 1, "crónica anual añadida al estado")
	var annual_continue: Button = _find_node(_ui.get_current_screen(), "ContinueButton") as Button
	_check(annual_continue != null and annual_continue.text == "Ver crónica del año 1337", "boletín anual ofrece Ver crónica del año 1337")
	await _capture("r1_boletin_anual.png")
	_audit_enabled_buttons(_ui.get_current_screen(), "bulletin_q4")
	await _press("ContinueButton")
	_check_screen("chronicle")
	var chronicle_title: Label = _find_node(_ui.get_current_screen(), "ChronicleTitle") as Label
	_check(chronicle_title != null and chronicle_title.text == "Crónica del año 1337", "pantalla de cierre titulada Crónica del año 1337")
	var chronicle_entry: Node = _find_node(_ui.get_current_screen(), "ChronicleEntry_1337")
	_check(chronicle_entry != null, "entrada persistida Crónica del año 1337 visible")
	await _press("HelpButton")
	_check_help("year_end")
	await _press("HelpCloseButton", _scene)
	_audit_enabled_buttons(_ui.get_current_screen(), "chronicle_year_end")
	await _capture("r1_cronica_1337.png")
	await _press("ContinueButton")
	_check_screen("map")
	_check(_state.year == 1338 and _state.quarter == 1, "año 2 · Primavera 1338 en mapa")
	_expect_hud("Primavera 1338 — Tesoro: 8000 oro — PG: 38/38")
	await _capture("r1_mapa_ano_2_primavera_1338.png")

	# Guardar en las 3 ranuras manuales y capturar la pantalla.
	await _press("HudSaveButton", _ui.get_hud())
	_check_screen("save_load")
	var save_heading: Node = _find_node(_ui.get_current_screen(), "ToastLabel")
	_check(_ui.get_current_screen() != null, "pantalla de guardado abierta")
	for slot_id in ["slot_1", "slot_2", "slot_3"]:
		var slot_button: Button = _find_node(_ui.get_current_screen(), "SlotButton_" + str(slot_id)) as Button
		_check(slot_button != null and not slot_button.disabled, "botón Guardar disponible en %s" % str(slot_id))
		if slot_button != null and not slot_button.disabled:
			slot_button.pressed.emit()
			await _settle(3)
		var toast: Label = _find_node(_ui.get_current_screen(), "ToastLabel") as Label
		_check(toast != null and toast.text.contains("Partida guardada"), "feedback tras guardar %s" % str(slot_id))
	var slot_meta: Node = _find_node(_ui.get_current_screen(), "SlotMetaLabel_slot_3")
	_check(slot_meta != null, "ranura 3 muestra metadatos tras guardar")
	_check(_save.get_save_slots().size() >= 4, "3 ranuras manuales + autosave listados")
	_audit_enabled_buttons(_ui.get_current_screen(), "save_load_save")
	await _capture("r1_guardar_partida.png")

	# Cargar: pantalla con las 4 ranuras; cargar slot_2 por UI; luego autosave.
	await _press("HudLoadButton", _ui.get_hud())
	_check_screen("save_load")
	var load_buttons_ok: bool = true
	for slot_id in ["slot_1", "slot_2", "slot_3", "autosave"]:
		var load_button: Button = _find_node(_ui.get_current_screen(), "SlotButton_" + str(slot_id)) as Button
		if load_button == null or load_button.disabled:
			load_buttons_ok = false
	_check(load_buttons_ok, "las 4 ranuras tienen botón Cargar habilitado")
	_audit_enabled_buttons(_ui.get_current_screen(), "save_load_load")
	await _capture("r1_cargar_partida.png")
	# Alterar el estado en memoria para demostrar que Cargar restaura realmente.
	_state.year = 1400
	_state.quarter = 2
	_state.treasury = 1234
	var load_slot_2: Button = _find_node(_ui.get_current_screen(), "SlotButton_slot_2") as Button
	_check(load_slot_2 != null and not load_slot_2.disabled, "botón Cargar de Ranura 2 habilitado")
	if load_slot_2 != null:
		load_slot_2.pressed.emit()
		await _settle(4)
	_check_screen("map")
	_check(_state.year == 1338 and _state.quarter == 1, "Cargar Ranura 2 restaura año 1338 y trimestre 1")
	_check(_state.treasury == 8000, "Cargar Ranura 2 restaura tesoro 8000")
	_expect_hud("Primavera 1338 — Tesoro: 8000 oro — PG: 38/38")

	# La crónica persistida sigue accesible por la pestaña Crónica tras cargar.
	await _press("HudChronicleButton", _ui.get_hud())
	_check_screen("chronicle")
	_check(_find_node(_ui.get_current_screen(), "ChronicleEntry_1337") != null, "crónica 1337 persiste tras cargar desde UI")
	_audit_enabled_buttons(_ui.get_current_screen(), "chronicle_tab")
	await _press("ContinueButton")
	_check_screen("map")

	# Cargar autosave por UI.
	await _press("HudLoadButton", _ui.get_hud())
	_check_screen("save_load")
	var load_auto: Button = _find_node(_ui.get_current_screen(), "SlotButton_autosave") as Button
	_check(load_auto != null and not load_auto.disabled, "botón Cargar de autosave habilitado")
	if load_auto != null:
		load_auto.pressed.emit()
		await _settle(4)
	_check_screen("map")
	_check(_state.year == 1338 and _state.quarter == 1, "Cargar autosave restaura año 1338 y trimestre 1")
	_expect_hud("Primavera 1338 — Tesoro: 8000 oro — PG: 38/38")

	# Estado final del smoke.
	print("")
	print("=== UI SMOKE SUMMARY ===")
	print("PASS=%d FAIL=%d CAPTURES=%d" % [_passed, _failed, _captures.size()])
	if _failed > 0:
		for failure in _failures:
			print("FAILED: " + failure)
		print("GK2F_R1_UI_SMOKE_FAILED")
		get_tree().quit(1)
		return
	print("GK2F_R1_UI_SMOKE_OK captures=%d" % _captures.size())
	get_tree().quit(0)


func _log(message: String) -> void:
	print("[UI_SMOKE] " + message)


func _check(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
		print("  PASS: " + message)
	else:
		_failed += 1
		_failures.append(message)
		print("  FAIL: " + message)


func _fail(message: String) -> void:
	_check(false, message)


func _settle(frames: int = 2) -> void:
	for i in range(frames):
		await get_tree().process_frame


func _capture(filename: String) -> void:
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


func _collect_buttons(root: Node, out: Array) -> void:
	if root == null:
		return
	if root is Button:
		out.append(root)
	for child in root.get_children():
		_collect_buttons(child, out)


func _collect_future_buttons(root: Node, out: Array) -> void:
	if root == null:
		return
	if root is Button and (root as Button).disabled:
		out.append(root)
	for child in root.get_children():
		_collect_future_buttons(child, out)


func _audit_enabled_buttons(scope: Node, label: String) -> void:
	var buttons: Array = []
	_collect_buttons(scope, buttons)
	var enabled_count: int = 0
	var dead: Array[String] = []
	for entry in buttons:
		var button: Button = entry as Button
		if button.disabled:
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
	print("[UI_SMOKE] press %s" % button_name)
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


func _check_bulletin_categories() -> void:
	var screen: Node = _ui.get_current_screen()
	var labels: Array = []
	_collect_labels(screen, labels)
	var text: String = "\n".join(labels)
	for title in ["Ingresos y gastos", "Apoyo", "Acciones", "Corte", "Eventos"]:
		_check(text.contains(str(title)), "boletín muestra categoría %s" % str(title))


func _collect_labels(root: Node, out: Array) -> void:
	if root == null:
		return
	if root is Label:
		out.append((root as Label).text)
	for child in root.get_children():
		_collect_labels(child, out)
