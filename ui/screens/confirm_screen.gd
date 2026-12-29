extends BaseScreen

var _error_label: Label


func get_help_context() -> String:
	return "confirm"


func build() -> void:
	var state: GameState = get_node("/root/State") as GameState
	var engine: TurnEngine = get_node("/root/Engine") as TurnEngine
	var margin: MarginContainer = make_root_margin(104, 36, 36, 28)
	var page: VBoxContainer = VBoxContainer.new()
	page.add_theme_constant_override("separation", 14)
	margin.add_child(page)

	var top: HBoxContainer = HBoxContainer.new()
	page.add_child(top)
	top.add_child(UIStyle.make_label("GK2F  /  CONFIRMACIÓN", 17, UIStyle.COLOR_GOLD))
	var top_spacer: Control = Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(top_spacer)
	top.add_child(make_help_button("confirm", "?"))

	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(spacer)
	var center: CenterContainer = CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(center)
	var card: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_GOLD_DARK, 1, 20, 38))
	card.custom_minimum_size = Vector2(1180, 0)
	center.add_child(card)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	card.add_child(box)
	box.add_child(UIStyle.make_label("REVISIÓN DEL TRIMESTRE", 15, UIStyle.COLOR_GOLD))
	var title: Label = UIStyle.make_label("¿Confirmas tus órdenes?", 52, UIStyle.COLOR_TEXT, true)
	title.name = "ConfirmTitle"
	box.add_child(title)
	box.add_child(UIStyle.make_label("%s  ·  %s  ·  dificultad %s" % [engine.get_season_label(), state.get_faction_name(state.player_faction), state.difficulty], 24, UIStyle.COLOR_GOLD, true))
	box.add_child(UIStyle.make_label("Al confirmar se resolverá el trimestre, se publicará el boletín y avanzará la estación. Corregir vuelve atrás sin consumir el turno.", 21, UIStyle.COLOR_MUTED, true))
	box.add_child(UIStyle.make_rule())
	box.add_child(UIStyle.make_label("REGISTRO DE ÓRDENES DEL TRIMESTRE", 15, UIStyle.COLOR_GOLD))

	var log_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_INPUT, UIStyle.COLOR_BORDER_SOFT, 1, 12, 22))
	log_panel.custom_minimum_size.y = 124
	box.add_child(log_panel)
	var log_box: VBoxContainer = VBoxContainer.new()
	log_box.name = "OrderLogList"
	log_box.add_theme_constant_override("separation", 8)
	log_panel.add_child(log_box)
	var order_log: Array = engine.get_turn_order_log()
	if order_log.is_empty():
		var empty_label: Label = UIStyle.make_label("No se han emitido órdenes en este trimestre.", 23, UIStyle.COLOR_MUTED, true)
		empty_label.name = "OrderLogEmptyLabel"
		log_box.add_child(empty_label)
		log_box.add_child(UIStyle.make_label("Puedes confirmar para cerrar el trimestre sin órdenes o volver atrás.", 19, UIStyle.COLOR_MUTED, true))
	else:
		for item in order_log:
			if typeof(item) == TYPE_DICTIONARY:
				var entry: Dictionary = item
				var line: String = "%s  ·  %d PG" % [str(entry.get("label", entry.get("id", "Orden"))), int(entry.get("pg_cost", 0))]
				log_box.add_child(UIStyle.make_label("• " + line, 23, UIStyle.COLOR_TEXT, true))

	var summary: HBoxContainer = HBoxContainer.new()
	summary.add_theme_constant_override("separation", 28)
	box.add_child(summary)
	summary.add_child(UIStyle.make_label("Tesoro: %d oro" % state.treasury, 22, UIStyle.COLOR_TEXT))
	summary.add_child(UIStyle.make_label("Prestigio: %d" % state.prestige, 22, UIStyle.COLOR_TEXT))
	summary.add_child(UIStyle.make_label("PG disponibles: %d/%d" % [engine.get_pg_remaining(), engine.get_pg_max()], 22, UIStyle.COLOR_TEXT))

	var advisor_context: String = "confirm"
	add_advisor(advisor_context, box)

	_error_label = UIStyle.make_label("", 20, UIStyle.COLOR_DANGER, true)
	_error_label.name = "ErrorLabel"
	_error_label.visible = false
	box.add_child(_error_label)

	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 14)
	box.add_child(buttons)
	var correct_button: Button = make_close_button("CorrectButton", "Corregir", _on_correct_pressed)
	correct_button.custom_minimum_size.x = 200
	buttons.add_child(correct_button)
	var button_spacer: Control = Control.new()
	button_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(button_spacer)
	var confirm_button: Button = Button.new()
	confirm_button.name = "ConfirmButton"
	confirm_button.text = "Confirmar"
	UIStyle.apply_button(confirm_button, "primary", false)
	confirm_button.custom_minimum_size.x = 240
	buttons.add_child(confirm_button)
	confirm_button.pressed.connect(_on_confirm_pressed)

	var lower_spacer: Control = Control.new()
	lower_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(lower_spacer)


func _on_correct_pressed() -> void:
	if not ui.pop_screen():
		ui.go_to("map")


func _on_confirm_pressed() -> void:
	var engine: TurnEngine = get_node_or_null("/root/Engine") as TurnEngine
	if engine == null:
		_error_label.text = "El motor de turno no está disponible."
		_error_label.visible = true
		return
	var confirm_button: Button = find_child("ConfirmButton", true, false) as Button
	if confirm_button != null:
		confirm_button.disabled = true
	var result: Dictionary = engine.end_turn()
	if result.is_empty():
		_error_label.text = "No se pudo resolver el trimestre. Revisa el estado de la partida."
		_error_label.visible = true
		if confirm_button != null:
			confirm_button.disabled = false
		return
	ui.go_to("bulletin", {"bulletin": result})
