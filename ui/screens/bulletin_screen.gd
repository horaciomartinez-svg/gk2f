extends BaseScreen

const BULLETIN_PATH := "res://data/bulletin_texts.json"

var _result: Dictionary = {}


func get_help_context() -> String:
	return "bulletin"


func build() -> void:
	_result = params.get("bulletin", {}) if typeof(params.get("bulletin", {})) == TYPE_DICTIONARY else {}
	var state: GameState = get_node("/root/State") as GameState
	var margin: MarginContainer = make_root_margin(104, 36, 36, 28)
	var page: VBoxContainer = VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	margin.add_child(page)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	page.add_child(header)
	var title_box: VBoxContainer = VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 2)
	header.add_child(title_box)
	title_box.add_child(UIStyle.make_label("Boletín trimestral", 36, UIStyle.COLOR_TEXT))
	var season_label: String = str(_result.get("season_label", "—"))
	var faction_name: String = str(_result.get("faction_name", state.get_faction_name(state.player_faction)))
	title_box.add_child(UIStyle.make_label("%s  ·  Resultado de %s" % [str(_result.get("title", "Resolución")), faction_name], 20, UIStyle.COLOR_MUTED))
	var header_spacer: Control = Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	header.add_child(make_help_button("bulletin", "?"))

	var content: HBoxContainer = HBoxContainer.new()
	content.add_theme_constant_override("separation", 22)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(content)

	var main_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER, 1, 16, 22))
	main_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(main_panel)
	var main_box: VBoxContainer = VBoxContainer.new()
	main_box.add_theme_constant_override("separation", 4)
	main_panel.add_child(main_box)
	main_box.add_child(UIStyle.make_label("RESOLUCIÓN DEL TRIMESTRE", 13, UIStyle.COLOR_GOLD))
	_add_economy_icons(main_box)
	# R3: las categorías (con las líneas militares añadidas) viven en un scroll para
	# que las 5 categorías y el botón Continuar quepan siempre en 1920×1080.
	var categories_scroll: ScrollContainer = ScrollContainer.new()
	categories_scroll.name = "BulletinCategoriesScroll"
	categories_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	categories_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	categories_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	main_box.add_child(categories_scroll)
	var categories_box: VBoxContainer = VBoxContainer.new()
	categories_box.name = "BulletinCategories"
	categories_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	categories_box.add_theme_constant_override("separation", 4)
	categories_scroll.add_child(categories_box)
	var categories_value: Variant = _result.get("categories", [])
	if typeof(categories_value) == TYPE_ARRAY and not (categories_value as Array).is_empty():
		var category_index: int = 0
		for item in (categories_value as Array):
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var category: Dictionary = item
			if category_index > 0:
				categories_box.add_child(UIStyle.make_rule())
			var heading: HBoxContainer = HBoxContainer.new()
			heading.add_theme_constant_override("separation", 12)
			categories_box.add_child(heading)
			var number_label: Label = UIStyle.make_label("%02d" % (category_index + 1), 16, UIStyle.COLOR_GOLD)
			heading.add_child(number_label)
			heading.add_child(UIStyle.make_label(str(category.get("title", "")), 20, UIStyle.COLOR_GOLD))
			var lines_value: Variant = category.get("lines", [])
			if typeof(lines_value) == TYPE_ARRAY:
				for text in (lines_value as Array):
					categories_box.add_child(UIStyle.make_label(str(text), 18, UIStyle.COLOR_TEXT, true))
			category_index += 1
	else:
		categories_box.add_child(UIStyle.make_label("No hay un boletín disponible para mostrar.", 24, UIStyle.COLOR_MUTED, true))

	var right: VBoxContainer = VBoxContainer.new()
	right.custom_minimum_size.x = 470
	right.add_theme_constant_override("separation", 16)
	content.add_child(right)
	var next_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_GOLD_DARK, 1, 16, 24))
	right.add_child(next_panel)
	var next_box: VBoxContainer = VBoxContainer.new()
	next_box.add_theme_constant_override("separation", 8)
	next_panel.add_child(next_box)
	next_box.add_child(UIStyle.make_label("SIGUIENTE ESTACIÓN", 14, UIStyle.COLOR_GOLD))
	var next_label: Label = UIStyle.make_label(str(_result.get("next_season_label", "—")), 33, UIStyle.COLOR_TEXT, true)
	next_label.name = "NextSeasonLabel"
	next_box.add_child(next_label)
	next_box.add_child(UIStyle.make_label("Tesoro: %d oro  ·  Prestigio: %d  ·  PG: %d/%d" % [state.treasury, state.prestige, _pg_remaining(), _pg_max()], 20, UIStyle.COLOR_MUTED, true))
	var year_ended: bool = bool(_result.get("year_ended", false))
	var closed_year: int = int(_result.get("closed_year", 0))
	if year_ended:
		var notice: Label = UIStyle.make_label(_year_notice(closed_year), 21, UIStyle.COLOR_GOLD, true)
		notice.name = "YearClosedNotice"
		next_box.add_child(notice)
	next_box.add_child(UIStyle.make_label("Autosave: %s" % ("actualizado" if bool(_result.get("autosaved", false)) else "no disponible"), 18, UIStyle.COLOR_GOOD if bool(_result.get("autosaved", false)) else UIStyle.COLOR_DANGER))

	add_advisor("bulletin", right)

	var actions: VBoxContainer = VBoxContainer.new()
	actions.size_flags_vertical = Control.SIZE_EXPAND_FILL
	actions.alignment = BoxContainer.ALIGNMENT_END
	right.add_child(actions)
	var continue_button: Button = Button.new()
	continue_button.name = "ContinueButton"
	continue_button.text = "Ver crónica del año %d" % closed_year if year_ended else "Continuar"
	UIStyle.apply_button(continue_button, "primary", false)
	continue_button.custom_minimum_size = Vector2(0, 56)
	actions.add_child(continue_button)
	continue_button.pressed.connect(_on_continue_pressed.bind(year_ended, closed_year))


func _add_economy_icons(parent: VBoxContainer) -> void:
	var econ_value: Variant = _result.get("economy_result", {})
	if typeof(econ_value) != TYPE_DICTIONARY:
		return
	var production_value: Variant = (econ_value as Dictionary).get("production", {})
	if typeof(production_value) != TYPE_DICTIONARY or (production_value as Dictionary).is_empty():
		return
	var economy: EconomySystem = get_node_or_null("/root/Economy") as EconomySystem
	if economy == null:
		return
	var flow: HFlowContainer = HFlowContainer.new()
	flow.name = "BulletinProductionIcons"
	flow.add_theme_constant_override("h_separation", 12)
	flow.add_theme_constant_override("v_separation", 2)
	var items: int = 0
	for gid_var in (production_value as Dictionary).keys():
		var gid: String = str(gid_var)
		var qty: int = int((production_value as Dictionary)[gid_var])
		if qty <= 0:
			continue
		var good: Dictionary = economy.get_good(gid)
		var icon_path: String = str(good.get("icon", ""))
		if icon_path == "" or not ResourceLoader.exists(icon_path):
			continue
		var texture: Texture2D = load(icon_path) as Texture2D
		if texture == null:
			continue
		var item: HBoxContainer = HBoxContainer.new()
		item.add_theme_constant_override("separation", 7)
		var icon: TextureRect = TextureRect.new()
		icon.name = "BulletinIcon_" + gid
		icon.texture = texture
		icon.custom_minimum_size = Vector2(26, 26)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		item.add_child(icon)
		var label_text: String = "%s +%d" % [economy.get_good_name(gid), qty]
		item.add_child(UIStyle.make_label(label_text, 15, UIStyle.COLOR_TEXT))
		flow.add_child(item)
		items += 1
	if items == 0:
		# Sin arte todavía: no dejar el contenedor huérfano (leak de CanvasItem).
		flow.free()
		return
	var title: Label = UIStyle.make_label(economy.text("bulletin.production_icons"), 13, UIStyle.COLOR_GOLD)
	title.name = "BulletinProductionIconsTitle"
	parent.add_child(title)
	parent.add_child(flow)


func _pg_max() -> int:
	var engine: TurnEngine = get_node("/root/Engine") as TurnEngine
	return engine.get_pg_max() if engine != null else 0


func _pg_remaining() -> int:
	var engine: TurnEngine = get_node("/root/Engine") as TurnEngine
	return engine.get_pg_remaining() if engine != null else 0


func _year_notice(closed_year: int) -> String:
	var template: String = "El año {year} ha quedado registrado en la crónica."
	if FileAccess.file_exists(BULLETIN_PATH):
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(BULLETIN_PATH))
		if typeof(raw) == TYPE_DICTIONARY:
			template = str((raw as Dictionary).get("year_ended_notice", template))
	return template.replace("{year}", str(closed_year))


func _on_continue_pressed(year_ended: bool, closed_year: int) -> void:
	if year_ended:
		ui.go_to("chronicle", {"highlight_year": closed_year, "year_end": true})
	else:
		ui.go_to("map")
