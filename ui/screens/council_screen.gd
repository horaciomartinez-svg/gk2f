extends BaseScreen

const COUNCIL_PATH := "res://data/council_actions.json"
const AdvisorUI := preload("res://ui/r7_advisor_ui.gd")

var _ministries: Dictionary = {}
var _ministry_order: Array[String] = []
var _current_id: String = "family"
var _tabs: Dictionary = {}
var _title_label: Label
var _phase_label: Label
var _summary_label: Label
var _actions_heading: Label
var _actions_box: VBoxContainer
var _ministry_help_button: Button
var _advisor_label: Label
var _feedback_label: Label
## R7 §2 — Panel del Consejero con la propuesta accionable del ministerio actual.
var _r7_panel: PanelContainer = null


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
	title_box.add_child(UIStyle.make_label(eco_text("council.title"), 42, UIStyle.COLOR_TEXT))
	title_box.add_child(UIStyle.make_label(eco_text("council.subtitle"), 21, UIStyle.COLOR_MUTED))
	var header_spacer: Control = Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	var general_help: Button = Button.new()
	general_help.name = "HelpButton"
	general_help.text = eco_text("council.help_button")
	UIStyle.apply_button(general_help, "secondary", true)
	general_help.custom_minimum_size.x = 250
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
	_actions_heading = UIStyle.make_label("", 15, UIStyle.COLOR_GOLD)
	_actions_heading.name = "ActionsHeading"
	left_box.add_child(_actions_heading)
	# R7 §2: la lista de acciones vive en un ScrollContainer para que la
	# propuesta del Consejero (con retrato) quepa siempre sin recortar el panel
	# (Diplomacia tiene 6 acciones). Sin scroll en Familia/Economía/Militar.
	var actions_scroll: ScrollContainer = ScrollContainer.new()
	actions_scroll.name = "ActionsScroll"
	actions_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	actions_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_box.add_child(actions_scroll)
	_actions_box = VBoxContainer.new()
	_actions_box.name = "ActionsList"
	_actions_box.add_theme_constant_override("separation", 8)
	_actions_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions_scroll.add_child(_actions_box)
	# R7 §2 — Consejero: propuesta concreta y botón «Hacerlo» que ejecuta la
	# orden real del ministerio (mismas APIs y gating; ver ui/r7_advisor.gd).
	_r7_panel = AdvisorUI.create("R7", _current_id, 84, self)
	left_box.add_child(_r7_panel)
	AdvisorUI.wire(_r7_panel, ui)
	_feedback_label = UIStyle.make_label("", 20, UIStyle.COLOR_DANGER, true)
	_feedback_label.name = "EconomyFeedback"
	_feedback_label.visible = false
	left_box.add_child(_feedback_label)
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
	var footer_note: Label = UIStyle.make_label("", 19, UIStyle.COLOR_MUTED, true)
	footer_note.text = eco_text("council.footer_note")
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
	# La hoja de ruta vive en un ScrollContainer: con el retrato del Consejero de
	# Economía (R2) la columna derecha puede quedarse corta y antes se recortaba.
	var plan_scroll: ScrollContainer = ScrollContainer.new()
	plan_scroll.name = "RoadmapScroll"
	plan_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plan_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	plan_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	plan_panel.add_child(plan_scroll)
	var plan_box: VBoxContainer = VBoxContainer.new()
	plan_box.name = "RoadmapBox"
	plan_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plan_box.add_theme_constant_override("separation", 12)
	plan_scroll.add_child(plan_box)
	plan_box.add_child(UIStyle.make_label(eco_text("council.roadmap.title"), 14, UIStyle.COLOR_GOLD))
	plan_box.add_child(UIStyle.make_label(eco_text("council.roadmap.economy_title"), 23, UIStyle.COLOR_TEXT))
	plan_box.add_child(UIStyle.make_label(eco_text("council.roadmap.economy_text"), 19, UIStyle.COLOR_MUTED, true))
	plan_box.add_child(UIStyle.make_rule())
	plan_box.add_child(UIStyle.make_label(eco_text("council.roadmap.military_title"), 23, UIStyle.COLOR_TEXT))
	plan_box.add_child(UIStyle.make_label(eco_text("council.roadmap.military_text"), 19, UIStyle.COLOR_MUTED, true))
	plan_box.add_child(UIStyle.make_rule())
	plan_box.add_child(UIStyle.make_label(eco_text("council.roadmap.family_title"), 23, UIStyle.COLOR_TEXT))
	plan_box.add_child(UIStyle.make_label(eco_text("council.roadmap.family_text"), 19, UIStyle.COLOR_MUTED, true))
	plan_box.add_child(UIStyle.make_rule())
	plan_box.add_child(UIStyle.make_label(eco_text("council.roadmap.note"), 19, UIStyle.COLOR_GOLD, true))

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
		var ministry: Dictionary = (item as Dictionary).duplicate(true)
		var ministry_id: String = str(ministry.get("id", ""))
		if ministry_id == "":
			continue
		if ministry_id == "economy":
			ministry["summary"] = eco_text("council.economy.summary")
		elif ministry_id == "military":
			ministry["summary"] = mil_text("council.military.summary")
		elif ministry_id == "family":
			ministry["summary"] = fam_text("council.family.summary")
		elif ministry_id == "diplomacy":
			ministry["summary"] = dip_text("council.diplomacy.summary")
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
	_feedback_label.visible = false
	_refresh_content()
	_refresh_r7_advisor(true)
	_refresh_advisor_text()


func _refresh_content() -> void:
	var ministry: Dictionary = _ministries.get(_current_id, {})
	if ministry.is_empty():
		return
	var eco: EconomySystem = self.eco()
	_title_label.text = str(ministry.get("name", _current_id))
	_phase_label.text = "Disponible en %s" % str(ministry.get("phase", "—"))
	_summary_label.text = str(ministry.get("summary", ""))
	_ministry_help_button.text = "? Ayuda de %s" % str(ministry.get("name", ""))
	_free_children(_actions_box)
	if _current_id == "economy" and eco != null:
		var campaign: bool = _is_campaign()
		_actions_heading.text = eco_text("council.actions_enabled_label") if campaign else eco_text("council.actions_label")
		if not campaign:
			var note: Label = UIStyle.make_label(eco_text("council.economy_unavailable"), 18, UIStyle.COLOR_MUTED, true)
			note.name = "EconomyUnavailableNote"
			_actions_box.add_child(note)
		for action in eco.get_council_actions():
			if typeof(action) != TYPE_DICTIONARY:
				continue
			var data: Dictionary = action
			var action_id: String = str(data.get("id", "economy_action"))
			var row: VBoxContainer = VBoxContainer.new()
			row.name = "Action_" + action_id
			row.add_theme_constant_override("separation", 2)
			_actions_box.add_child(row)
			var button: Button = Button.new()
			button.name = "Action_%s_Button" % action_id
			button.focus_mode = Control.FOCUS_NONE
			button.tooltip_text = str(data.get("description", ""))
			if campaign:
				button.text = str(data.get("label", action_id))
				UIStyle.apply_button(button, "primary", false)
				button.pressed.connect(_on_economy_action_pressed.bind(str(data.get("action", ""))))
			else:
				button.text = eco_text("council.disabled_campaign", {"label": str(data.get("label", action_id))})
				button.disabled = true
				UIStyle.apply_button(button, "secondary", false)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(button)
			row.add_child(UIStyle.make_label(str(data.get("description", "")), 18, UIStyle.COLOR_MUTED, true))
		return
	if _current_id == "military" and mil() != null:
		var campaign_mil: bool = _is_campaign()
		_actions_heading.text = eco_text("council.actions_enabled_label") if campaign_mil else eco_text("council.actions_label")
		if not campaign_mil:
			var unavailable_note: Label = UIStyle.make_label(mil_text("council.military.unavailable"), 18, UIStyle.COLOR_MUTED, true)
			unavailable_note.name = "MilitaryUnavailableNote"
			_actions_box.add_child(unavailable_note)
		for action in mil().get_council_actions():
			if typeof(action) != TYPE_DICTIONARY:
				continue
			var mil_data: Dictionary = action
			var mil_id: String = str(mil_data.get("id", "military_action"))
			var mil_row: VBoxContainer = VBoxContainer.new()
			mil_row.name = "Action_" + mil_id
			mil_row.add_theme_constant_override("separation", 2)
			_actions_box.add_child(mil_row)
			var mil_button: Button = Button.new()
			mil_button.name = "Action_%s_Button" % mil_id
			mil_button.focus_mode = Control.FOCUS_NONE
			mil_button.tooltip_text = str(mil_data.get("description", ""))
			if campaign_mil:
				mil_button.text = str(mil_data.get("label", mil_id))
				UIStyle.apply_button(mil_button, "primary", false)
				mil_button.pressed.connect(_on_military_action_pressed.bind(str(mil_data.get("action", ""))))
			else:
				mil_button.text = eco_text("council.disabled_campaign", {"label": str(mil_data.get("label", mil_id))})
				mil_button.disabled = true
				UIStyle.apply_button(mil_button, "secondary", false)
			mil_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			mil_row.add_child(mil_button)
			mil_row.add_child(UIStyle.make_label(str(mil_data.get("description", "")), 18, UIStyle.COLOR_MUTED, true))
		return
	if _current_id == "family" and fam() != null:
		var campaign_fam: bool = _is_campaign()
		_actions_heading.text = eco_text("council.actions_enabled_label") if campaign_fam else eco_text("council.actions_label")
		if not campaign_fam:
			var fam_note: Label = UIStyle.make_label(fam_text("council.family.unavailable"), 18, UIStyle.COLOR_MUTED, true)
			fam_note.name = "FamilyUnavailableNote"
			_actions_box.add_child(fam_note)
		for action in (fam().call("get_council_actions") as Array):
			if typeof(action) != TYPE_DICTIONARY:
				continue
			var fam_data: Dictionary = action
			var fam_id: String = str(fam_data.get("id", "family_action"))
			var fam_row: VBoxContainer = VBoxContainer.new()
			fam_row.name = "Action_" + fam_id
			fam_row.add_theme_constant_override("separation", 2)
			_actions_box.add_child(fam_row)
			var fam_button: Button = Button.new()
			fam_button.name = "Action_%s_Button" % fam_id
			fam_button.focus_mode = Control.FOCUS_NONE
			fam_button.tooltip_text = str(fam_data.get("description", ""))
			if campaign_fam:
				fam_button.text = str(fam_data.get("label", fam_id))
				UIStyle.apply_button(fam_button, "primary", false)
				fam_button.pressed.connect(_on_family_action_pressed.bind(str(fam_data.get("action", ""))))
			else:
				fam_button.text = eco_text("council.disabled_campaign", {"label": str(fam_data.get("label", fam_id))})
				fam_button.disabled = true
				UIStyle.apply_button(fam_button, "secondary", false)
			fam_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			fam_row.add_child(fam_button)
			fam_row.add_child(UIStyle.make_label(str(fam_data.get("description", "")), 18, UIStyle.COLOR_MUTED, true))
		return
	if _current_id == "diplomacy" and dip() != null:
		var campaign_dip: bool = _is_campaign()
		_actions_heading.text = eco_text("council.actions_enabled_label") if campaign_dip else eco_text("council.actions_label")
		if not campaign_dip:
			var dip_note: Label = UIStyle.make_label(dip_text("council.diplomacy.unavailable"), 18, UIStyle.COLOR_MUTED, true)
			dip_note.name = "DiplomacyUnavailableNote"
			_actions_box.add_child(dip_note)
		for action in (dip().call("get_council_actions") as Array):
			if typeof(action) != TYPE_DICTIONARY:
				continue
			var dip_data: Dictionary = action
			var dip_id: String = str(dip_data.get("id", "diplomacy_action"))
			var dip_row: VBoxContainer = VBoxContainer.new()
			dip_row.name = "Action_" + dip_id
			dip_row.add_theme_constant_override("separation", 2)
			_actions_box.add_child(dip_row)
			var dip_button: Button = Button.new()
			dip_button.name = "Action_%s_Button" % dip_id
			dip_button.focus_mode = Control.FOCUS_NONE
			dip_button.tooltip_text = str(dip_data.get("description", ""))
			if campaign_dip:
				dip_button.text = str(dip_data.get("label", dip_id))
				UIStyle.apply_button(dip_button, "primary", false)
				dip_button.pressed.connect(_on_diplomacy_action_pressed.bind(str(dip_data.get("action", ""))))
			else:
				dip_button.text = eco_text("council.disabled_campaign", {"label": str(dip_data.get("label", dip_id))})
				dip_button.disabled = true
				UIStyle.apply_button(dip_button, "secondary", false)
			dip_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			dip_row.add_child(dip_button)
			dip_row.add_child(UIStyle.make_label(str(dip_data.get("description", "")), 18, UIStyle.COLOR_MUTED, true))
		var government_row: VBoxContainer = VBoxContainer.new()
		government_row.name = "GovernmentAction"
		government_row.add_theme_constant_override("separation", 2)
		_actions_box.add_child(government_row)
		var government_button: Button = Button.new()
		government_button.name = "GovernmentButton"
		government_button.focus_mode = Control.FOCUS_NONE
		government_button.text = dip_text("council.diplomacy.government_label")
		government_button.tooltip_text = dip_text("council.diplomacy.government_description")
		government_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		government_button.pressed.connect(_on_government_pressed)
		if campaign_dip:
			UIStyle.apply_button(government_button, "primary", false)
		else:
			government_button.disabled = true
			UIStyle.apply_button(government_button, "secondary", false)
		government_row.add_child(government_button)
		government_row.add_child(UIStyle.make_label(dip_text("council.diplomacy.government_description"), 18, UIStyle.COLOR_MUTED, true))
		return
	_actions_heading.text = eco_text("council.actions_label")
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
			button.text = eco_text("council.disabled_action", {"label": str(action.get("label", action_id)), "phase": phase})
			button.disabled = true
			button.focus_mode = Control.FOCUS_NONE
			button.tooltip_text = str(action.get("description", "Disponible en %s." % phase))
			UIStyle.apply_button(button, "secondary", false)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(button)
			row.add_child(UIStyle.make_label(str(action.get("description", "")), 18, UIStyle.COLOR_MUTED, true))


func _on_economy_action_pressed(action: String) -> void:
	var eco: EconomySystem = self.eco()
	var state: GameState = get_node_or_null("/root/State") as GameState
	if eco == null or state == null:
		_show_feedback("errors.no_game")
		return
	if not state.is_campaign:
		_show_feedback("campaign_only")
		return
	var faction_id: String = state.player_faction
	match action:
		"market":
			var res: Dictionary = eco.open_market(faction_id)
			if bool(res.get("ok", false)):
				ui.go_to("market")
				return
			_show_feedback(str(res.get("reason", "invalid_argument")))
		"crafts":
			ui.go_to("crafts")
		"expedition":
			if eco.get_available_merchants(faction_id) <= 0:
				_show_feedback("no_merchants")
				return
			ui.go_to("expedition", {"step": 1})
		"build":
			ui.go_to("build")
		_:
			_show_feedback("invalid_argument")


func _on_military_action_pressed(action: String) -> void:
	var military: MilitarySystem = self.mil()
	var state: GameState = get_node_or_null("/root/State") as GameState
	if military == null or state == null:
		_show_feedback("no_game")
		return
	if not state.is_campaign:
		_show_feedback("campaign_only")
		return
	match action:
		"recruit":
			ui.go_to("recruit")
		"armies":
			ui.go_to("armies")
		"move":
			ui.go_to("army_move")
		"attack":
			ui.go_to("attack")
		_:
			_show_feedback("invalid_argument")


func _on_family_action_pressed(action: String) -> void:
	if not _is_campaign():
		_show_feedback("campaign_only")
		return
	match action:
		"marriage", "educate", "tree":
			ui.go_to("family", {"tab": action})
		_:
			ui.go_to("family", {"tab": "tree"})


func _on_diplomacy_action_pressed(action: String) -> void:
	if not _is_campaign():
		_show_feedback("campaign_only")
		return
	match action:
		"alliance", "tribute", "vassal", "bribe", "peace":
			ui.go_to("diplomacy", {"tab": action})
		_:
			ui.go_to("diplomacy", {"tab": "treaties"})


func _on_government_pressed() -> void:
	if not _is_campaign():
		_show_feedback("campaign_only")
		return
	ui.go_to("governors")


func _is_campaign() -> bool:
	var state: GameState = get_node_or_null("/root/State") as GameState
	return state != null and state.has_game and state.is_campaign


func _show_feedback(reason: String) -> void:
	var eco: EconomySystem = self.eco()
	var message: String = eco.error_text(reason) if eco != null else reason
	_feedback_label.text = message
	_feedback_label.visible = true
	_feedback_label.add_theme_color_override("font_color", UIStyle.COLOR_DANGER)
	if is_instance_valid(_advisor_label):
		_advisor_label.text = message
	refresh_advisor()


func _refresh_advisor_text() -> void:
	if is_instance_valid(_advisor_label):
		_advisor_label.text = ui.get_advisor_text(_current_id)
	if is_instance_valid(advisor_panel):
		ui.sync_advisor_portrait(advisor_panel, _current_id)
	refresh_advisor()


## R7 §2: recalcula la propuesta del Consejero para el ministerio activo.
func _refresh_r7_advisor(clear_feedback: bool = false) -> void:
	if not is_instance_valid(_r7_panel):
		return
	AdvisorUI.refresh(_r7_panel, _current_id, self)
	if clear_feedback:
		AdvisorUI.clear_feedback(_r7_panel)


## Llamado por UIManager al entrar/sincronizar o conmutar el Consejero (HUD):
## mantiene la visibilidad del panel y refresca la propuesta desde el estado.
func refresh_advisor() -> void:
	super.refresh_advisor()
	if is_instance_valid(_r7_panel):
		AdvisorUI.refresh(_r7_panel, _current_id, self)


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
