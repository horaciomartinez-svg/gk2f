extends BaseScreen

const COUNCIL_PATH := "res://data/council_actions.json"

var _ministries: Dictionary = {}
var _ministry_order: Array[String] = []
var _current_id: String = "family"
var _tabs: Dictionary = {}
var _title_label: Label
var _phase_label: Label
var _summary_label: Label
var _actions_box: VBoxContainer
var _ministry_help_button: Button
var _advisor_label: Label


func get_help_context() -> String:
	return "council"


func build() -> void:
	_load_data()
	var requested: String = str(params.get("ministry", "family"))
	if _ministries.has(requested):
		_current_id = requested
	var margin: MarginContainer = make_root_margin(104, 36, 36, 28)
	var page: VBoxContainer = VBoxContainer.new()
	page.add_theme_constant_override("separation", 16)
	margin.add_child(page)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	page.add_child(header)
	var title_box: VBoxContainer = VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 2)
	header.add_child(title_box)
	title_box.add_child(UIStyle.make_label("Consejo de la Corona", 42, UIStyle.COLOR_TEXT))
	title_box.add_child(UIStyle.make_label("Cuatro ministerios · las acciones futuras se muestran deshabilitadas con su fase", 21, UIStyle.COLOR_MUTED))
	var header_spacer: Control = Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	var general_help: Button = Button.new()
	general_help.name = "HelpButton"
	general_help.text = "? Guía del Consejo"
	UIStyle.apply_button(general_help, "secondary", true)
	general_help.custom_minimum_size.x = 210
	general_help.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	general_help.pressed.connect(func() -> void: ui.show_help("council"))
	header.add_child(general_help)

	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.name = "MinistryTabs"
	tabs.add_theme_constant_override("separation", 12)
	page.add_child(tabs)
	for ministry_id in _ministry_order:
		var ministry: Dictionary = _ministries[ministry_id]
		var tab: Button = Button.new()
		tab.name = "MinistryTab_" + ministry_id
		tab.text = str(ministry.get("name", ministry_id))
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.custom_minimum_size.y = 56
		tab.pressed.connect(_select_ministry.bind(ministry_id))
		tabs.add_child(tab)
		_tabs[ministry_id] = tab

	var content: HBoxContainer = HBoxContainer.new()
	content.add_theme_constant_override("separation", 22)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(content)

	var left_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER, 1, 16, 28))
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(left_panel)
	var left_box: VBoxContainer = VBoxContainer.new()
	left_box.add_theme_constant_override("separation", 12)
	left_panel.add_child(left_box)
	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 14)
	left_box.add_child(title_row)
	_title_label = UIStyle.make_label("Familia", 38, UIStyle.COLOR_GOLD)
	_title_label.name = "MinistryTitle"
	title_row.add_child(_title_label)
	_phase_label = UIStyle.make_label("", 19, UIStyle.COLOR_GOLD)
	_phase_label.name = "MinistryPhaseLabel"
	_phase_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(_phase_label)
	_summary_label = UIStyle.make_label("", 23, UIStyle.COLOR_MUTED, true)
	_summary_label.name = "MinistrySummary"
	left_box.add_child(_summary_label)
	left_box.add_child(UIStyle.make_rule())
	left_box.add_child(UIStyle.make_label("ACCIONES PREVISTAS", 15, UIStyle.COLOR_GOLD))
	_actions_box = VBoxContainer.new()
	_actions_box.name = "ActionsList"
	_actions_box.add_theme_constant_override("separation", 8)
	_actions_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_box.add_child(_actions_box)
	var footer_row: HBoxContainer = HBoxContainer.new()
	footer_row.add_theme_constant_override("separation", 14)
	left_box.add_child(footer_row)
	_ministry_help_button = Button.new()
	_ministry_help_button.name = "MinistryHelpButton"
	_ministry_help_button.text = "? Ayuda del ministerio"
	UIStyle.apply_button(_ministry_help_button, "secondary", true)
	_ministry_help_button.custom_minimum_size.x = 230
	_ministry_help_button.pressed.connect(_on_ministry_help_pressed)
	footer_row.add_child(_ministry_help_button)
	var footer_note: Label = UIStyle.make_label("Las acciones de fases posteriores están deshabilitadas: R1 no las ejecuta.", 19, UIStyle.COLOR_MUTED, true)
	footer_row.add_child(footer_note)

	var right: VBoxContainer = VBoxContainer.new()
	right.custom_minimum_size.x = 440
	right.add_theme_constant_override("separation", 16)
	content.add_child(right)
	add_advisor(_current_id, right)
	if is_instance_valid(advisor_panel):
		_advisor_label = advisor_panel.find_child("AdvisorText", true, false) as Label
	var plan_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_BORDER_SOFT, 1, 16, 22))
	plan_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(plan_panel)
	var plan_box: VBoxContainer = VBoxContainer.new()
	plan_box.add_theme_constant_override("separation", 12)
	plan_panel.add_child(plan_box)
	plan_box.add_child(UIStyle.make_label("HOJA DE RUTA DE LOS MINISTERIOS", 14, UIStyle.COLOR_GOLD))
	plan_box.add_child(UIStyle.make_label("R2 · Economía", 23, UIStyle.COLOR_TEXT))
	plan_box.add_child(UIStyle.make_label("Mercado, oficios, expediciones comerciales y construcción.", 19, UIStyle.COLOR_MUTED, true))
	plan_box.add_child(UIStyle.make_rule())
	plan_box.add_child(UIStyle.make_label("R3 · Militar", 23, UIStyle.COLOR_TEXT))
	plan_box.add_child(UIStyle.make_label("Reclutamiento, ejércitos, movimiento, batallas y comandantes.", 19, UIStyle.COLOR_MUTED, true))
	plan_box.add_child(UIStyle.make_rule())
	plan_box.add_child(UIStyle.make_label("R4 · Familia y Diplomacia", 23, UIStyle.COLOR_TEXT))
	plan_box.add_child(UIStyle.make_label("Dinastía, matrimonios, herencia, alianzas, tributo y vasallaje.", 19, UIStyle.COLOR_MUTED, true))
	plan_box.add_child(UIStyle.make_rule())
	plan_box.add_child(UIStyle.make_label("En R1 solo se muestra el plan: ninguna orden de estos ministerios está habilitada. Usa «Terminar turno» en la barra superior para avanzar.", 19, UIStyle.COLOR_GOLD, true))

	_select_ministry(_current_id)


func _load_data() -> void:
	_ministries = {}
	_ministry_order = []
	if not FileAccess.file_exists(COUNCIL_PATH):
		push_error("CouncilScreen: falta %s" % COUNCIL_PATH)
		return
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(COUNCIL_PATH))
	if typeof(raw) != TYPE_DICTIONARY:
		push_error("CouncilScreen: JSON inválido en %s" % COUNCIL_PATH)
		return
	var data: Dictionary = raw
	var list_value: Variant = data.get("ministries", [])
	if typeof(list_value) != TYPE_ARRAY:
		return
	for item in (list_value as Array):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var ministry: Dictionary = item
		var ministry_id: String = str(ministry.get("id", ""))
		if ministry_id == "":
			continue
		_ministries[ministry_id] = ministry
		_ministry_order.append(ministry_id)


func _select_ministry(ministry_id: String) -> void:
	if not _ministries.has(ministry_id):
		return
	_current_id = ministry_id
	for id in _ministry_order:
		var tab: Button = _tabs.get(id, null) as Button
		if tab != null:
			UIStyle.apply_button(tab, "primary" if id == ministry_id else "secondary", false)
	_refresh_content()
	_refresh_advisor_text()


func _refresh_content() -> void:
	var ministry: Dictionary = _ministries.get(_current_id, {})
	if ministry.is_empty():
		return
	_title_label.text = str(ministry.get("name", _current_id))
	_phase_label.text = "Disponible en %s" % str(ministry.get("phase", "—"))
	_summary_label.text = str(ministry.get("summary", ""))
	_ministry_help_button.text = "? Ayuda de %s" % str(ministry.get("name", ""))
	_free_children(_actions_box)
	var actions_value: Variant = ministry.get("actions", [])
	if typeof(actions_value) == TYPE_ARRAY:
		for item in (actions_value as Array):
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var action: Dictionary = item
			var action_id: String = str(action.get("id", "action"))
			var phase: String = str(action.get("phase", str(ministry.get("phase", "—"))))
			var row: VBoxContainer = VBoxContainer.new()
			row.name = "Action_" + action_id
			row.add_theme_constant_override("separation", 2)
			_actions_box.add_child(row)
			var button: Button = Button.new()
			button.name = "Action_%s_Button" % action_id
			button.text = "%s   ·   Deshabilitada en R1   ·   %s" % [str(action.get("label", action_id)), phase]
			button.disabled = true
			button.focus_mode = Control.FOCUS_NONE
			button.tooltip_text = str(action.get("description", "Disponible en %s." % phase))
			UIStyle.apply_button(button, "secondary", false)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(button)
			row.add_child(UIStyle.make_label(str(action.get("description", "")), 18, UIStyle.COLOR_MUTED, true))


func _refresh_advisor_text() -> void:
	if is_instance_valid(_advisor_label):
		_advisor_label.text = ui.get_advisor_text(_current_id)
	refresh_advisor()


func _on_ministry_help_pressed() -> void:
	ui.show_help(_current_id)


func _free_children(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.free()


func get_active_ministry_id() -> String:
	return _current_id


func get_ministry_ids() -> Array[String]:
	return _ministry_order.duplicate()
