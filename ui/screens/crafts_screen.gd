extends BaseScreen
## Asignar oficios (R2): solo regiones propias; 1 PG por asignación y región/trimestre.


func get_help_context() -> String:
	return "crafts"


func build() -> void:
	var state: GameState = get_node("/root/State") as GameState
	var engine: TurnEngine = get_node("/root/Engine") as TurnEngine
	var eco: EconomySystem = self.eco()
	if eco == null or state == null:
		return
	var faction_id: String = state.player_faction
	var pg: int = engine.get_pg_remaining() if engine != null else 0
	var margin: MarginContainer = make_root_margin(104, 36, 36, 28)
	var page: VBoxContainer = VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	margin.add_child(page)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	page.add_child(header)
	var title_box: VBoxContainer = VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 2)
	header.add_child(title_box)
	title_box.add_child(UIStyle.make_label(eco_text("screens.crafts.title"), 42, UIStyle.COLOR_TEXT))
	title_box.add_child(UIStyle.make_label(eco_text("screens.crafts.subtitle"), 21, UIStyle.COLOR_MUTED))
	var header_spacer: Control = Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	header.add_child(make_help_button("crafts", "?"))

	var feedback_text: String = str(params.get("message", ""))
	var feedback_ok: bool = bool(params.get("message_ok", true))
	var feedback: Label = UIStyle.make_label(feedback_text, 21, UIStyle.COLOR_GOOD if feedback_ok else UIStyle.COLOR_DANGER, true)
	feedback.name = "CraftsFeedback"
	feedback.visible = feedback_text != ""
	page.add_child(feedback)

	var content: HBoxContainer = HBoxContainer.new()
	content.add_theme_constant_override("separation", 22)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(content)

	var list_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER, 1, 14, 22))
	list_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(list_panel)
	var list_box: VBoxContainer = VBoxContainer.new()
	list_box.add_theme_constant_override("separation", 8)
	list_panel.add_child(list_box)
	list_box.add_child(UIStyle.make_label(eco_text("screens.crafts.hint"), 19, UIStyle.COLOR_MUTED, true))
	list_box.add_child(UIStyle.make_rule())

	var owned: Array = state.get_owned_region_ids(faction_id)
	owned.sort_custom(func(a: Variant, b: Variant) -> bool:
		var na: String = state.get_region_name(str(a))
		var nb: String = state.get_region_name(str(b))
		if str(a) == str(state.get_faction(faction_id).get("capital", "")):
			return true
		if str(b) == str(state.get_faction(faction_id).get("capital", "")):
			return false
		return na.naturalnocasecmp_to(nb) < 0)
	if owned.is_empty():
		list_box.add_child(UIStyle.make_label(eco_text("screens.crafts.empty"), 24, UIStyle.COLOR_MUTED, true))
	else:
		var scroll: ScrollContainer = ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		list_box.add_child(scroll)
		var rows: VBoxContainer = VBoxContainer.new()
		rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rows.add_theme_constant_override("separation", 8)
		scroll.add_child(rows)
		for rid_var in owned:
			rows.add_child(_make_region_row(state, eco, str(rid_var)))

	var right: VBoxContainer = VBoxContainer.new()
	right.custom_minimum_size.x = 400
	right.add_theme_constant_override("separation", 14)
	content.add_child(right)
	var info_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_BORDER_SOFT, 1, 14, 20))
	right.add_child(info_panel)
	var info_box: VBoxContainer = VBoxContainer.new()
	info_box.add_theme_constant_override("separation", 8)
	info_panel.add_child(info_box)
	var pg_label: Label = UIStyle.make_label(eco_text("screens.crafts.pg_line", {"pg": pg}), 24, UIStyle.COLOR_GOLD)
	pg_label.name = "CraftsPGLabel"
	info_box.add_child(pg_label)
	info_box.add_child(UIStyle.make_label(eco_text("screens.crafts.cost_line"), 19, UIStyle.COLOR_TEXT, true))
	info_box.add_child(UIStyle.make_label(eco_text("screens.crafts.hint"), 17, UIStyle.COLOR_MUTED, true))
	add_advisor("crafts", right)
	if is_instance_valid(advisor_panel):
		var advisor_text_label: Label = advisor_panel.find_child("AdvisorText", true, false) as Label
		if advisor_text_label != null:
			advisor_text_label.text = eco_text("screens.crafts.advisor")
	var back_button: Button = make_close_button("BackButton", eco_text("screens.crafts.back"), _on_back_pressed)
	back_button.custom_minimum_size.x = 0
	right.add_child(back_button)
	var fill: Control = Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(fill)


func _make_region_row(state: GameState, eco: EconomySystem, rid: String) -> PanelContainer:
	var region: Dictionary = state.get_region(rid)
	var panel: PanelContainer = UIStyle.make_panel(UIStyle.box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_BORDER_SOFT, 1, 10, 16, 10))
	panel.name = "CraftRow_" + rid
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)

	var name_box: VBoxContainer = VBoxContainer.new()
	name_box.custom_minimum_size.x = 300
	name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_box.add_theme_constant_override("separation", 1)
	row.add_child(name_box)
	var region_name: Label = UIStyle.make_label(str(region.get("name", rid)), 23, UIStyle.COLOR_TEXT)
	region_name.name = "CraftRegionName_" + rid
	name_box.add_child(region_name)
	var terrain_text: String = eco_text("terrain." + str(region.get("terrain", "")))
	if terrain_text == "terrain." + str(region.get("terrain", "")):
		terrain_text = str(region.get("terrain", ""))
	name_box.add_child(UIStyle.make_label(eco_text("screens.crafts.region_meta", {
		"terrain": terrain_text,
		"culture": eco.get_zone_name(str(region.get("culture", ""))),
		"climate": str(region.get("koeppen", "")).to_upper(),
	}), 17, UIStyle.COLOR_MUTED))

	var craft_ids: Array = eco.get_craft_ids()
	var current_craft: String = str(region.get("craft", ""))
	var current_label: Label = UIStyle.make_label(eco_text("screens.crafts.current_craft", {"craft": eco.get_craft_name(current_craft)}), 19, UIStyle.COLOR_GOLD)
	current_label.name = "CraftCurrent_" + rid
	current_label.custom_minimum_size.x = 230
	current_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(current_label)

	var option: OptionButton = OptionButton.new()
	option.name = "CraftOption_" + rid
	option.custom_minimum_size = Vector2(190, 44)
	option.add_theme_font_size_override("font_size", 18)
	var selected_index: int = 0
	for i in range(craft_ids.size()):
		var cid: String = str(craft_ids[i])
		option.add_item(eco.get_craft_name(cid), i)
		if cid == current_craft:
			selected_index = i
	option.select(selected_index)
	UIStyle.apply_button(option, "secondary", true)
	option.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(option)

	var assign_button: Button = Button.new()
	assign_button.name = "AssignCraft_" + rid
	assign_button.text = eco_text("screens.crafts.assign")
	UIStyle.apply_button(assign_button, "primary", true)
	assign_button.custom_minimum_size.x = 130
	assign_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	assign_button.pressed.connect(_on_assign_pressed.bind(rid))
	row.add_child(assign_button)
	return panel


func _on_assign_pressed(rid: String) -> void:
	var state: GameState = get_node("/root/State") as GameState
	var eco: EconomySystem = self.eco()
	if eco == null or state == null:
		return
	var option: OptionButton = find_child("CraftOption_" + rid, true, false) as OptionButton
	if option == null:
		return
	var craft_ids: Array = eco.get_craft_ids()
	var idx: int = option.selected
	if idx < 0 or idx >= craft_ids.size():
		return
	var craft_id: String = str(craft_ids[idx])
	var res: Dictionary = eco.assign_craft(state.player_faction, rid, craft_id)
	if bool(res.get("ok", false)):
		ui.go_to("crafts", {"message": eco_text("screens.crafts.assigned", {"region": state.get_region_name(rid), "craft": eco.get_craft_name(craft_id)}), "message_ok": true})
	else:
		ui.go_to("crafts", {"message": eco.error_text(str(res.get("reason", "invalid_argument"))), "message_ok": false})


func _on_back_pressed() -> void:
	ui.go_to("council", {"ministry": "economy"})
