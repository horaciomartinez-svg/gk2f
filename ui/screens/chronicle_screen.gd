extends BaseScreen

const TEXTS_PATH := "res://data/bulletin_texts.json"


func get_help_context() -> String:
	return "year_end" if int(params.get("highlight_year", 0)) > 0 else "chronicle"


func build() -> void:
	var state: GameState = get_node("/root/State") as GameState
	var highlight_year: int = int(params.get("highlight_year", 0))
	var year_end_mode: bool = bool(params.get("year_end", false)) or highlight_year > 0
	var title_text: String = "Crónica del año %d" % highlight_year if highlight_year > 0 else "Crónica del reino"
	var margin: MarginContainer = make_root_margin(104, 36, 36, 28)
	var page: VBoxContainer = VBoxContainer.new()
	page.add_theme_constant_override("separation", 14)
	margin.add_child(page)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	page.add_child(header)
	var title_box: VBoxContainer = VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 2)
	header.add_child(title_box)
	var title_label: Label = UIStyle.make_label(title_text, 46, UIStyle.COLOR_GOLD, true)
	title_label.name = "ChronicleTitle"
	title_box.add_child(title_label)
	title_box.add_child(UIStyle.make_label("Memoria anual de la corona · %s · año actual %d" % [state.get_faction_name(state.player_faction), state.year], 22, UIStyle.COLOR_MUTED))
	var header_spacer: Control = Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	header.add_child(make_help_button(get_help_context(), "?"))

	var content: HBoxContainer = HBoxContainer.new()
	content.add_theme_constant_override("separation", 22)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(content)

	var main_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER, 1, 16, 28))
	main_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(main_panel)
	var main_box: VBoxContainer = VBoxContainer.new()
	main_box.add_theme_constant_override("separation", 14)
	main_panel.add_child(main_box)
	var entries: Array = state.chronicle
	if entries.is_empty():
		main_box.add_child(UIStyle.make_label("SIN CRÓNICAS TODAVÍA", 15, UIStyle.COLOR_GOLD))
		var empty_label: Label = UIStyle.make_label(_empty_text(), 25, UIStyle.COLOR_MUTED, true)
		empty_label.name = "ChronicleEmptyLabel"
		main_box.add_child(empty_label)
	else:
		main_box.add_child(UIStyle.make_label("ARCHIVO DE AÑOS CERRADOS", 15, UIStyle.COLOR_GOLD))
		for index in range(entries.size() - 1, -1, -1):
			var item: Variant = entries[index]
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = item
			var entry_year: int = int(entry.get("year", 0))
			var entry_style: StyleBoxFlat = UIStyle.box(
				Color("#1d3140"),
				UIStyle.COLOR_GOLD if entry_year == highlight_year else UIStyle.COLOR_BORDER_SOFT,
				2 if entry_year == highlight_year else 1,
				12,
				22,
				18
			)
			var entry_panel: PanelContainer = UIStyle.make_panel(entry_style)
			entry_panel.name = "ChronicleEntry_%d" % entry_year
			main_box.add_child(entry_panel)
			var entry_box: VBoxContainer = VBoxContainer.new()
			entry_box.add_theme_constant_override("separation", 7)
			entry_panel.add_child(entry_box)
			entry_box.add_child(UIStyle.make_label(str(entry.get("title", "Crónica del año %d" % entry_year)), 30, UIStyle.COLOR_GOLD))
			var lines_value: Variant = entry.get("lines", [])
			if typeof(lines_value) == TYPE_ARRAY:
				for line in (lines_value as Array):
					entry_box.add_child(UIStyle.make_label(str(line), 22, UIStyle.COLOR_TEXT, true))
			var spacer: Control = Control.new()
			spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
			main_box.add_child(spacer)

	var side: VBoxContainer = VBoxContainer.new()
	side.custom_minimum_size.x = 430
	side.add_theme_constant_override("separation", 16)
	content.add_child(side)
	var summary_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_BORDER_SOFT, 1, 16, 24))
	side.add_child(summary_panel)
	var summary_box: VBoxContainer = VBoxContainer.new()
	summary_box.add_theme_constant_override("separation", 8)
	summary_panel.add_child(summary_box)
	summary_box.add_child(UIStyle.make_label("RESUMEN DEL ARCHIVO", 14, UIStyle.COLOR_GOLD))
	summary_box.add_child(UIStyle.make_label("Años registrados: %d" % entries.size(), 26, UIStyle.COLOR_TEXT))
	var engine: TurnEngine = get_node("/root/Engine") as TurnEngine
	summary_box.add_child(UIStyle.make_label("Estado actual: %s  ·  Tesoro %d oro  ·  Prestigio %d" % [engine.get_season_label(), state.treasury, state.prestige], 21, UIStyle.COLOR_MUTED, true))
	if year_end_mode:
		var close_note: Label = UIStyle.make_label("El año %d está cerrado y guardado en la crónica. El siguiente turno comienza con el gating limpio." % (highlight_year if highlight_year > 0 else state.year - 1), 22, UIStyle.COLOR_GOLD, true)
		close_note.name = "YearEndNote"
		summary_box.add_child(close_note)

	add_advisor(get_help_context(), side)
	var actions: VBoxContainer = VBoxContainer.new()
	actions.size_flags_vertical = Control.SIZE_EXPAND_FILL
	actions.alignment = BoxContainer.ALIGNMENT_END
	side.add_child(actions)
	var continue_button: Button = Button.new()
	continue_button.name = "ContinueButton"
	continue_button.text = "Continuar al año %d" % state.year if year_end_mode else "Volver al mapa"
	UIStyle.apply_button(continue_button, "primary", false)
	continue_button.custom_minimum_size = Vector2(0, 56)
	actions.add_child(continue_button)
	continue_button.pressed.connect(_on_continue_pressed)


func _empty_text() -> String:
	var text: String = "Aún no hay crónicas cerradas. La primera se escribirá al finalizar el año."
	if FileAccess.file_exists(TEXTS_PATH):
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(TEXTS_PATH))
		if typeof(raw) == TYPE_DICTIONARY:
			text = str((raw as Dictionary).get("chronicle_empty", text))
	return text


func _on_continue_pressed() -> void:
	ui.go_to("map")
