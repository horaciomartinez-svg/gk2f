extends BaseScreen

var _seed_input: LineEdit
var _error_label: Label


func get_help_context() -> String:
	return "new_game"


func build() -> void:
	var margin: MarginContainer = make_root_margin(44, 96, 96, 44)
	var page: VBoxContainer = VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	margin.add_child(page)

	var top: HBoxContainer = HBoxContainer.new()
	page.add_child(top)
	top.add_child(UIStyle.make_label("GK2F  /  NUEVA PARTIDA", 17, UIStyle.COLOR_GOLD))
	var top_spacer: Control = Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(top_spacer)
	top.add_child(make_help_button("new_game", "?"))

	var outer_spacer: Control = Control.new()
	outer_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(outer_spacer)

	var center: CenterContainer = CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(center)
	var card: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_GOLD_DARK, 1, 20, 40))
	card.custom_minimum_size = Vector2(1040, 0)
	center.add_child(card)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	card.add_child(box)
	box.add_child(UIStyle.make_label("CASA GOBERNANTE", 15, UIStyle.COLOR_GOLD))
	box.add_child(UIStyle.make_label("Francia", 56, UIStyle.COLOR_TEXT))
	box.add_child(UIStyle.make_label(eco_text("campaigns.dos_coronas_1337.new_game_subtitle"), 23, UIStyle.COLOR_MUTED, true))
	box.add_child(UIStyle.make_label(eco_text("campaigns.dos_coronas_1337.description"), 20, UIStyle.COLOR_GOLD, true))
	box.add_child(UIStyle.make_rule())

	var stats: HBoxContainer = HBoxContainer.new()
	stats.add_theme_constant_override("separation", 16)
	box.add_child(stats)
	stats.add_child(_stat_box("TESORO INICIAL", "8000 oro"))
	stats.add_child(_stat_box("PRESTIGIO INICIAL", "80  →  38 PG"))
	stats.add_child(_stat_box("CONSEJERO", "Activado"))

	var seed_row: HBoxContainer = HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 16)
	box.add_child(seed_row)
	var seed_label_box: VBoxContainer = VBoxContainer.new()
	seed_label_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seed_row.add_child(seed_label_box)
	seed_label_box.add_child(UIStyle.make_label("Semilla de la partida", 23, UIStyle.COLOR_TEXT))
	seed_label_box.add_child(UIStyle.make_label("Determina el generador pseudoaleatorio de esta partida.", 18, UIStyle.COLOR_MUTED, true))
	_seed_input = LineEdit.new()
	_seed_input.name = "SeedInput"
	_seed_input.text = "1337"
	_seed_input.max_length = 9
	_seed_input.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UIStyle.apply_input(_seed_input)
	_seed_input.custom_minimum_size = Vector2(240, 52)
	_seed_input.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	seed_row.add_child(_seed_input)

	_error_label = UIStyle.make_label("", 20, UIStyle.COLOR_DANGER)
	_error_label.name = "ErrorLabel"
	_error_label.visible = false
	box.add_child(_error_label)

	box.add_child(UIStyle.make_rule())
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 14)
	box.add_child(buttons)
	var back_button: Button = make_close_button("BackButton", "Volver", _on_back_pressed)
	buttons.add_child(back_button)
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(spacer)
	var start_button: Button = Button.new()
	start_button.name = "StartGameButton"
	start_button.text = "Comenzar partida"
	UIStyle.apply_button(start_button, "primary", false)
	start_button.custom_minimum_size.x = 290
	buttons.add_child(start_button)
	start_button.pressed.connect(_on_start_pressed)

	var lower_spacer: Control = Control.new()
	lower_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(lower_spacer)


func _stat_box(title: String, value: String) -> PanelContainer:
	var panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_BORDER_SOFT, 1, 12, 18))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	box.add_child(UIStyle.make_label(title, 14, UIStyle.COLOR_GOLD))
	box.add_child(UIStyle.make_label(value, 25, UIStyle.COLOR_TEXT))
	return panel


func _on_back_pressed() -> void:
	ui.go_to("main_menu")


func _on_start_pressed() -> void:
	var seed_text: String = _seed_input.text.strip_edges()
	var seed_value: int = 1337
	if seed_text != "":
		if not seed_text.is_valid_int():
			_error_label.text = "Introduce un número entero válido para la semilla."
			_error_label.visible = true
			return
		seed_value = seed_text.to_int()
	var engine: TurnEngine = get_node_or_null("/root/Engine") as TurnEngine
	if engine == null:
		_error_label.text = "El motor de turno no está disponible."
		_error_label.visible = true
		return
	engine.start_new_game("france", seed_value, "principiante")
	ui.enter_game()
	ui.go_to("map")
