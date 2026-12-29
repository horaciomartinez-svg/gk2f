extends BaseScreen
## Construir mejoras (R2): coste en oro + PG, cola de obra visible y efecto al terminar.


func get_help_context() -> String:
	return "build"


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
	title_box.add_child(UIStyle.make_label(eco_text("screens.build.title"), 42, UIStyle.COLOR_TEXT))
	title_box.add_child(UIStyle.make_label(eco_text("screens.build.subtitle"), 21, UIStyle.COLOR_MUTED))
	var header_spacer: Control = Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	header.add_child(make_help_button("build", "?"))

	var feedback_text: String = str(params.get("message", ""))
	var feedback_ok: bool = bool(params.get("message_ok", true))
	var feedback: Label = UIStyle.make_label(feedback_text, 21, UIStyle.COLOR_GOOD if feedback_ok else UIStyle.COLOR_DANGER, true)
	feedback.name = "BuildFeedback"
	feedback.visible = feedback_text != ""
	page.add_child(feedback)

	var content: HBoxContainer = HBoxContainer.new()
	content.add_theme_constant_override("separation", 22)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(content)

	var left: VBoxContainer = VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 10)
	content.add_child(left)

	# Tarjetas de mejoras disponibles.
	var imp_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_BORDER_SOFT, 1, 12, 16))
	left.add_child(imp_panel)
	var imp_box: VBoxContainer = VBoxContainer.new()
	imp_box.add_theme_constant_override("separation", 6)
	imp_panel.add_child(imp_box)
	imp_box.add_child(UIStyle.make_label(eco_text("screens.build.available_title"), 14, UIStyle.COLOR_GOLD))
	var cards: HFlowContainer = HFlowContainer.new()
	cards.name = "ImprovementCards"
	cards.add_theme_constant_override("h_separation", 10)
	cards.add_theme_constant_override("v_separation", 6)
	imp_box.add_child(cards)
	for iid_var in eco.get_improvement_ids():
		var iid: String = str(iid_var)
		var imp: Dictionary = eco.get_improvement(iid)
		var card: PanelContainer = UIStyle.make_panel(UIStyle.box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER_SOFT, 1, 8, 12, 8))
		card.name = "ImprovementCard_" + iid
		card.custom_minimum_size.x = 315
		cards.add_child(card)
		var card_box: VBoxContainer = VBoxContainer.new()
		card_box.add_theme_constant_override("separation", 2)
		card.add_child(card_box)
		card_box.add_child(UIStyle.make_label(eco.get_improvement_name(iid), 21, UIStyle.COLOR_GOLD))
		card_box.add_child(UIStyle.make_label(eco_text("screens.build.cost_line", {
			"gold": int(imp.get("cost_gold", 0)),
			"pg": int(imp.get("cost_pg", 0)),
			"quarters": int(imp.get("build_quarters", 0)),
		}), 16, UIStyle.COLOR_TEXT))
		card_box.add_child(UIStyle.make_label(eco.get_improvement_effect_text(iid), 15, UIStyle.COLOR_MUTED, true))

	# Lista de regiones propias con su cola y botones de construcción.
	var list_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER, 1, 14, 18))
	list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(list_panel)
	var list_box: VBoxContainer = VBoxContainer.new()
	list_box.add_theme_constant_override("separation", 6)
	list_panel.add_child(list_box)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_box.add_child(scroll)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 8)
	scroll.add_child(rows)
	var owned: Array = state.get_owned_region_ids(faction_id)
	owned.sort_custom(func(a: Variant, b: Variant) -> bool:
		if str(a) == str(state.get_faction(faction_id).get("capital", "")):
			return true
		if str(b) == str(state.get_faction(faction_id).get("capital", "")):
			return false
		return state.get_region_name(str(a)).naturalnocasecmp_to(state.get_region_name(str(b))) < 0)
	for rid_var in owned:
		rows.add_child(_make_region_panel(state, eco, str(rid_var)))

	var right: VBoxContainer = VBoxContainer.new()
	right.custom_minimum_size.x = 400
	right.add_theme_constant_override("separation", 14)
	content.add_child(right)
	var info_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_BORDER_SOFT, 1, 14, 20))
	right.add_child(info_panel)
	var info_box: VBoxContainer = VBoxContainer.new()
	info_box.add_theme_constant_override("separation", 8)
	info_panel.add_child(info_box)
	var resources: Label = UIStyle.make_label(eco_text("screens.build.resources", {"gold": state.treasury, "pg": pg}), 23, UIStyle.COLOR_GOLD, true)
	resources.name = "BuildResourcesLabel"
	info_box.add_child(resources)
	info_box.add_child(UIStyle.make_label(eco_text("screens.build.subtitle"), 18, UIStyle.COLOR_MUTED, true))
	add_advisor("build", right)
	var back_button: Button = make_close_button("BackButton", eco_text("screens.build.back"), _on_back_pressed)
	back_button.custom_minimum_size.x = 0
	right.add_child(back_button)
	var fill: Control = Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(fill)


func _make_region_panel(state: GameState, eco: EconomySystem, rid: String) -> PanelContainer:
	var region: Dictionary = state.get_region(rid)
	var panel: PanelContainer = UIStyle.make_panel(UIStyle.box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_BORDER_SOFT, 1, 10, 16, 10))
	panel.name = "BuildRegion_" + rid
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)

	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	box.add_child(head)
	var region_name: Label = UIStyle.make_label(str(region.get("name", rid)), 23, UIStyle.COLOR_TEXT)
	region_name.name = "BuildRegionName_" + rid
	region_name.custom_minimum_size.x = 250
	head.add_child(region_name)

	var buildings: Array = region.get("buildings", []) if typeof(region.get("buildings", [])) == TYPE_ARRAY else []
	var building_parts: Array[String] = []
	for b in buildings:
		building_parts.append(eco.get_improvement_name(str(b)))
	var building_text: String = ", ".join(building_parts) if not building_parts.is_empty() else eco_text("screens.build.none")
	var building_label: Label = UIStyle.make_label(eco_text("screens.build.buildings", {"buildings": building_text}), 18, UIStyle.COLOR_MUTED, true)
	building_label.name = "BuildBuildings_" + rid
	building_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(building_label)

	var queue: Array = region.get("build_queue", []) if typeof(region.get("build_queue", [])) == TYPE_ARRAY else []
	var queue_parts: Array[String] = []
	var queued_ids: Dictionary = {}
	for qv in queue:
		if typeof(qv) == TYPE_DICTIONARY:
			var q: Dictionary = qv
			var imp_id: String = str(q.get("improvement", ""))
			queued_ids[imp_id] = int(q.get("remaining_quarters", 0))
			queue_parts.append(eco_text("screens.build.in_queue", {"improvement": eco.get_improvement_name(imp_id), "remaining": int(q.get("remaining_quarters", 0))}))
	var queue_label: Label = UIStyle.make_label(", ".join(queue_parts) if not queue_parts.is_empty() else eco_text("screens.build.queue_empty"), 18, UIStyle.COLOR_GOLD if not queue_parts.is_empty() else UIStyle.COLOR_MUTED, true)
	queue_label.name = "BuildQueue_" + rid
	head.add_child(queue_label)

	var button_flow: HFlowContainer = HFlowContainer.new()
	button_flow.name = "BuildOptions_" + rid
	button_flow.add_theme_constant_override("h_separation", 8)
	button_flow.add_theme_constant_override("v_separation", 6)
	box.add_child(button_flow)
	var built_ids: Dictionary = {}
	for b in buildings:
		built_ids[str(b)] = true
	for iid_var in eco.get_improvement_ids():
		var iid: String = str(iid_var)
		var imp: Dictionary = eco.get_improvement(iid)
		var button: Button = Button.new()
		button.name = "Build_%s_%s" % [rid, iid]
		button.custom_minimum_size = Vector2(330, 36)
		button.add_theme_font_size_override("font_size", 15)
		var is_disabled: bool = false
		if built_ids.has(iid):
			button.text = eco_text("screens.build.built_button", {"name": eco.get_improvement_name(iid)})
			is_disabled = true
		elif queued_ids.has(iid):
			button.text = eco_text("screens.build.in_queue", {"improvement": eco.get_improvement_name(iid), "remaining": int(queued_ids[iid])})
			is_disabled = true
		else:
			button.text = eco_text("screens.build.build_button", {
				"name": eco.get_improvement_name(iid),
				"gold": int(imp.get("cost_gold", 0)),
				"pg": int(imp.get("cost_pg", 0)),
				"quarters": int(imp.get("build_quarters", 0)),
			})
		UIStyle.apply_button(button, "secondary", true)
		button.disabled = is_disabled
		button.tooltip_text = eco.get_improvement_effect_text(iid)
		button.pressed.connect(_on_build_pressed.bind(rid, iid))
		button_flow.add_child(button)
	return panel


func _on_build_pressed(rid: String, iid: String) -> void:
	var state: GameState = get_node("/root/State") as GameState
	var eco: EconomySystem = self.eco()
	if eco == null or state == null:
		return
	var res: Dictionary = eco.queue_build(state.player_faction, rid, iid)
	if bool(res.get("ok", false)):
		ui.go_to("build", {"message": eco_text("screens.build.feedback_queued", {
			"region": state.get_region_name(rid),
			"improvement": eco.get_improvement_name(iid),
			"quarters": int(res.get("entry", {}).get("remaining_quarters", 0)),
		}), "message_ok": true})
	else:
		ui.go_to("build", {"message": eco.error_text(str(res.get("reason", "invalid_argument"))), "message_ok": false})


func _on_back_pressed() -> void:
	ui.go_to("council", {"ministry": "economy"})
