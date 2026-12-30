extends BaseScreen
## R3 — Atacar región: flujo guiado en 4 pasos con estado.
## PASO 1 destino → PASO 2 declaración de guerra (si procede) → PASO 3 ejércitos
## y estimación → PASO 4 confirmar (llama a Military.attack_region).

var _mil: MilitarySystem
var _state: GameState
var _engine: TurnEngine
var _step: int = 1
var _target_rid: String = ""
var _target: Dictionary = {}
var _targets: Array = []
var _selected: Array[String] = []
var _war_confirmed: bool = false
var _message: String = ""
var _message_ok: bool = true
var _army_buttons: Dictionary = {}
var _estimate_line: Label = null
var _estimate_battle: Label = null
var _estimate_defenders: Label = null
var _estimate_note: Label = null
var _review_button: Button = null


func get_help_context() -> String:
	return "attack"


func build() -> void:
	_mil = self.mil()
	_state = get_node_or_null("/root/State") as GameState
	_engine = get_node_or_null("/root/Engine") as TurnEngine
	if _mil == null or _state == null:
		return
	_step = clampi(int(params.get("step", 1)), 1, 4)
	_target_rid = str(params.get("target", ""))
	_war_confirmed = bool(params.get("war_confirmed", false))
	_message = str(params.get("message", ""))
	_message_ok = bool(params.get("message_ok", true))
	_selected = []
	var selected_value: Variant = params.get("selected", [])
	if typeof(selected_value) == TYPE_ARRAY:
		for aid_var in (selected_value as Array):
			var aid: String = str(aid_var)
			if not _selected.has(aid):
				_selected.append(aid)

	_targets = _mil.get_attack_targets(_state.player_faction)
	_target = {}
	for tv in _targets:
		if typeof(tv) == TYPE_DICTIONARY and str((tv as Dictionary).get("region_id", "")) == _target_rid:
			_target = tv
			break
	if _target.is_empty():
		_target_rid = ""
		if _step >= 2:
			_step = 1
	if _step >= 3:
		if not _war_confirmed and not bool(_target.get("at_war", false)):
			_step = 2
	# Sólo ejércitos adyacentes al objetivo y aún disponibles.
	var valid_selected: Array[String] = []
	if not _target.is_empty():
		var adjacent: Array = _target.get("adjacent_from", []) if typeof(_target.get("adjacent_from", [])) == TYPE_ARRAY else []
		for aid2 in _selected:
			if adjacent.has(aid2):
				valid_selected.append(aid2)
	_selected = valid_selected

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
	title_box.add_child(UIStyle.make_label(mil_text("screens.attack.title"), 42, UIStyle.COLOR_TEXT))
	title_box.add_child(UIStyle.make_label(mil_text("screens.attack.subtitle"), 21, UIStyle.COLOR_MUTED))
	var header_spacer: Control = Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	header.add_child(make_help_button("attack", "?"))

	# Barra de paso: indicador + título del paso + objetivo elegido.
	var step_row: HBoxContainer = HBoxContainer.new()
	step_row.add_theme_constant_override("separation", 16)
	page.add_child(step_row)
	var step_indicator: Label = UIStyle.make_label(mil_text("screens.attack.step_indicator", {"step": _step}), 23, UIStyle.COLOR_GOLD)
	step_indicator.name = "StepIndicator"
	step_row.add_child(step_indicator)
	var step_title: Label = UIStyle.make_label(mil_text("screens.attack.step%d" % _step), 28, UIStyle.COLOR_TEXT, true)
	step_title.name = "AttackStepTitle"
	step_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	step_row.add_child(step_title)
	if not _target.is_empty():
		var target_summary: Label = UIStyle.make_label(_target_line(_target), 18, UIStyle.COLOR_MUTED, true)
		target_summary.name = "AttackTargetSummary"
		target_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		step_row.add_child(target_summary)

	# R4: aviso de ruptura de paz forzosa (C3). Se muestra antes de confirmar el
	# ataque a una facción con la que hay una paz forzosa activa.
	if not _target.is_empty():
		var peace_warning: String = _peace_warning_for(str(_target.get("owner", "")))
		if peace_warning != "":
			var warn: Label = UIStyle.make_label(peace_warning, 21, UIStyle.COLOR_DANGER, true)
			warn.name = "AttackPeaceWarning"
			warn.add_theme_color_override("font_outline_color", Color(0.04, 0.07, 0.1, 0.9))
			warn.add_theme_constant_override("outline_size", 4)
			page.add_child(warn)

	if _message != "":
		var feedback: Label = UIStyle.make_label(_message, 21, UIStyle.COLOR_GOOD if _message_ok else UIStyle.COLOR_DANGER, true)
		feedback.name = "AttackFeedback"
		feedback.add_theme_color_override("font_outline_color", Color(0.04, 0.07, 0.1, 0.9))
		feedback.add_theme_constant_override("outline_size", 4)
		page.add_child(feedback)

	var content: HBoxContainer = HBoxContainer.new()
	content.add_theme_constant_override("separation", 22)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(content)

	var center_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER, 1, 14, 24))
	center_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(center_panel)
	var center_box: VBoxContainer = VBoxContainer.new()
	center_box.name = "AttackStepBody"
	center_box.add_theme_constant_override("separation", 10)
	center_panel.add_child(center_box)

	match _step:
		1:
			_build_step_one(center_box)
		2:
			_build_step_two(center_box)
		3:
			_build_step_three(center_box)
		_:
			_build_step_four(center_box)

	var right: VBoxContainer = VBoxContainer.new()
	right.custom_minimum_size.x = 440
	right.add_theme_constant_override("separation", 12)
	content.add_child(right)
	add_advisor("attack", right)

	var info_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_BORDER_SOFT, 1, 14, 18))
	right.add_child(info_panel)
	var info_box: VBoxContainer = VBoxContainer.new()
	info_box.add_theme_constant_override("separation", 6)
	info_panel.add_child(info_box)
	info_box.add_child(UIStyle.make_label(mil_text("military.title").to_upper(), 14, UIStyle.COLOR_GOLD))
	var resources: Label = UIStyle.make_label(mil_text("military.treasury_line", {
		"gold": _state.treasury,
		"pg": _engine.get_pg_remaining() if _engine != null else 0,
		"pg_max": _engine.get_pg_max() if _engine != null else 0,
	}), 20, UIStyle.COLOR_GOLD, true)
	resources.name = "AttackResourcesLabel"
	info_box.add_child(resources)
	var wars: Array = _mil.get_wars(_state.player_faction)
	if wars.is_empty():
		info_box.add_child(UIStyle.make_label(mil_text("military.peace"), 18, UIStyle.COLOR_MUTED, true))
	else:
		for wv in wars:
			if typeof(wv) != TYPE_DICTIONARY:
				continue
			var war: Dictionary = wv
			info_box.add_child(UIStyle.make_label(mil_text("bulletin.lines.military_war", {
				"a": _state.get_faction_name(str(war.get("a", ""))),
				"b": _state.get_faction_name(str(war.get("b", ""))),
			}), 17, UIStyle.COLOR_MUTED, true))

	var fill: Control = Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(fill)
	match _step:
		1:
			var back_one: Button = make_close_button("BackButton", eco_text("common.back_to_council"), _on_back_pressed)
			back_one.custom_minimum_size.x = 0
			right.add_child(back_one)
		3:
			var back_three: Button = make_close_button("BackButton", eco_text("screens.expedition.prev"), _on_back_pressed)
			back_three.custom_minimum_size.x = 0
			right.add_child(back_three)
		4:
			var back_four: Button = make_close_button("BackButton", eco_text("screens.expedition.prev"), _on_back_pressed)
			back_four.custom_minimum_size.x = 0
			right.add_child(back_four)
		_:
			pass

	if _step == 3 or _step == 4:
		_update_estimate()


# ---------------------------------------------------------------------------
# PASO 1 — destino
# ---------------------------------------------------------------------------

func _build_step_one(parent: VBoxContainer) -> void:
	parent.add_child(UIStyle.make_label(mil_text("screens.attack.step1_hint"), 21, UIStyle.COLOR_MUTED, true))
	var armies: Array = _mil.get_armies(_state.player_faction)
	var available: Array = []
	for av in armies:
		if typeof(av) == TYPE_DICTIONARY and not bool((av as Dictionary).get("moved", false)) and not ((av as Dictionary).get("units", []) as Array).is_empty():
			available.append(av)
	if _targets.is_empty():
		var no_targets: Label = UIStyle.make_label(mil_text("screens.attack.no_targets"), 24, UIStyle.COLOR_DANGER, true)
		no_targets.name = "NoAttackTargetsLabel"
		parent.add_child(no_targets)
	if available.is_empty():
		var no_armies: Label = UIStyle.make_label(mil_text("screens.attack.no_armies"), 21, UIStyle.COLOR_MUTED, true)
		no_armies.name = "NoAttackArmiesLabel"
		parent.add_child(no_armies)
	if _targets.is_empty():
		return
	parent.add_child(UIStyle.make_rule())
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.name = "AttackTargetsList"
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 8)
	scroll.add_child(rows)
	for tv in _targets:
		if typeof(tv) != TYPE_DICTIONARY:
			continue
		var target: Dictionary = tv
		var rid: String = str(target.get("region_id", ""))
		var row: PanelContainer = UIStyle.make_panel(UIStyle.box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_BORDER_SOFT, 1, 12, 16, 10))
		row.name = "AttackTargetRow_" + rid
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rows.add_child(row)
		var row_box: HBoxContainer = HBoxContainer.new()
		row_box.add_theme_constant_override("separation", 14)
		row.add_child(row_box)
		var text_box: VBoxContainer = VBoxContainer.new()
		text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_box.add_theme_constant_override("separation", 2)
		row_box.add_child(text_box)
		var name_label: Label = UIStyle.make_label(str(target.get("region_name", rid)), 26, UIStyle.COLOR_TEXT, true)
		name_label.name = "AttackTargetName_" + rid
		text_box.add_child(name_label)
		var line_label: Label = UIStyle.make_label(_target_line(target), 19, UIStyle.COLOR_GOLD, true)
		line_label.name = "AttackTargetLine_" + rid
		text_box.add_child(line_label)
		var from_regions: Array[String] = []
		for from_rid in (target.get("adjacent_from_regions", []) if typeof(target.get("adjacent_from_regions", [])) == TYPE_ARRAY else []):
			from_regions.append(_state.get_region_name(str(from_rid)))
		text_box.add_child(UIStyle.make_label(mil_text("screens.attack.adjacent_from", {"regions": ", ".join(from_regions)}), 17, UIStyle.COLOR_MUTED, true))
		var row_peace_warning: String = _peace_warning_for(str(target.get("owner", "")))
		if row_peace_warning != "":
			var row_warn: Label = UIStyle.make_label(row_peace_warning, 16, UIStyle.COLOR_DANGER, true)
			row_warn.name = "AttackTargetPeace_" + rid
			text_box.add_child(row_warn)
		var choose: Button = Button.new()
		choose.name = "AttackTarget_%s_Button" % rid
		choose.text = eco_text("screens.expedition.choose")
		choose.focus_mode = Control.FOCUS_NONE
		UIStyle.apply_button(choose, "primary" if bool(target.get("at_war", false)) else "secondary", false)
		choose.custom_minimum_size.x = 150
		choose.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		choose.pressed.connect(_on_target_pressed.bind(rid))
		row_box.add_child(choose)


# ---------------------------------------------------------------------------
# PASO 2 — declaración de guerra
# ---------------------------------------------------------------------------

func _build_step_two(parent: VBoxContainer) -> void:
	var owner_name: String = str(_target.get("owner_name", ""))
	var region_name: String = str(_target.get("region_name", _target_rid))
	var title: Label = UIStyle.make_label(mil_text("screens.attack.declaration_title", {"owner": owner_name}), 34, UIStyle.COLOR_GOLD, true)
	title.name = "WarDeclarationTitle"
	parent.add_child(title)
	var body: Label = UIStyle.make_label(mil_text("screens.attack.declaration_text", {"region": region_name, "owner": owner_name}), 23, UIStyle.COLOR_TEXT, true)
	body.name = "WarDeclarationText"
	parent.add_child(body)
	parent.add_child(UIStyle.make_rule())
	var advisor_box_panel: PanelContainer = UIStyle.make_panel(UIStyle.box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_GOLD_DARK, 1, 12, 18, 12))
	parent.add_child(advisor_box_panel)
	var advisor_outer: VBoxContainer = VBoxContainer.new()
	advisor_outer.add_theme_constant_override("separation", 6)
	advisor_box_panel.add_child(advisor_outer)
	advisor_outer.add_child(UIStyle.make_label(eco_text("common.advisor").to_upper(), 14, UIStyle.COLOR_GOLD))
	var advice: Label = UIStyle.make_label(mil_text("help.attack.advisor"), 21, UIStyle.COLOR_TEXT, true)
	advice.name = "WarAdvisorText"
	advisor_outer.add_child(advice)
	var fill: Control = Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(fill)
	var actions: HBoxContainer = HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 14)
	parent.add_child(actions)
	var cancel_button: Button = Button.new()
	cancel_button.name = "CancelButton"
	cancel_button.text = eco_text("common.cancel")
	UIStyle.apply_button(cancel_button, "secondary", false)
	cancel_button.custom_minimum_size.x = 180
	cancel_button.pressed.connect(_on_cancel_pressed)
	actions.add_child(cancel_button)
	var declare_button: Button = Button.new()
	declare_button.name = "DeclareWarButton"
	declare_button.text = mil_text("screens.attack.declare_button")
	UIStyle.apply_button(declare_button, "primary", false)
	declare_button.custom_minimum_size.x = 360
	declare_button.pressed.connect(_on_declare_pressed)
	actions.add_child(declare_button)


# ---------------------------------------------------------------------------
# PASO 3 — ejércitos y estimación
# ---------------------------------------------------------------------------

func _build_step_three(parent: VBoxContainer) -> void:
	var region_name: String = str(_target.get("region_name", _target_rid))
	var battle_type: String = str(_target.get("battle_type", "N1"))
	parent.add_child(UIStyle.make_label(mil_text("screens.attack.step3_hint", {
		"region": region_name,
		"battle_type": mil_text("battles.types." + battle_type.to_lower()),
	}), 20, UIStyle.COLOR_MUTED, true))
	var armies_box: VBoxContainer = VBoxContainer.new()
	armies_box.name = "AttackArmyOptions"
	armies_box.add_theme_constant_override("separation", 7)
	parent.add_child(armies_box)
	var adjacent: Array = _target.get("adjacent_from", []) if typeof(_target.get("adjacent_from", [])) == TYPE_ARRAY else []
	if adjacent.is_empty():
		var empty: Label = UIStyle.make_label(mil_text("screens.attack.no_armies"), 22, UIStyle.COLOR_DANGER, true)
		empty.name = "NoAttackArmiesLabel"
		armies_box.add_child(empty)
	for aid_var in adjacent:
		var aid: String = str(aid_var)
		var army: Dictionary = _mil.get_army(aid)
		if army.is_empty():
			continue
		var units: Array = army.get("units", []) if typeof(army.get("units", [])) == TYPE_ARRAY else []
		var power: float = _mil.get_army_power(army, str(army.get("region", "")), false, battle_type)
		var option: Button = Button.new()
		option.name = "AttackArmy_%s_Button" % aid
		option.text = mil_text("screens.attack.army_option", {
			"id": aid,
			"region": _state.get_region_name(str(army.get("region", ""))),
			"units": units.size(),
			"power": "%.2f" % power,
		})
		option.alignment = HORIZONTAL_ALIGNMENT_LEFT
		option.focus_mode = Control.FOCUS_NONE
		option.set_meta("army_text", option.text)
		UIStyle.apply_button(option, "primary" if _selected.has(aid) else "secondary", true)
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option.pressed.connect(_on_army_toggled.bind(aid))
		armies_box.add_child(option)
		_army_buttons[aid] = option
		var unit_names: Array[String] = []
		for uv in units:
			if typeof(uv) == TYPE_DICTIONARY:
				var inst: Dictionary = uv
				# R7 §5: soldados actuales/200 por batallón (no salud hp/hp_max).
				unit_names.append("%s · %d/%d · moral %d" % [
					_mil.get_unit_name(str(inst.get("unit_id", ""))),
					_mil.get_unit_members(inst), _mil.get_members_per_unit(),
					int(inst.get("morale", 70)),
				])
		var detail: Label = UIStyle.make_label(" · ".join(unit_names), 16, UIStyle.COLOR_MUTED, true)
		detail.name = "AttackArmyDetail_" + aid
		armies_box.add_child(detail)
	_refresh_army_buttons()
	parent.add_child(UIStyle.make_rule())
	_build_estimate(parent)
	var fill: Control = Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(fill)
	var actions: HBoxContainer = HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 14)
	parent.add_child(actions)
	_review_button = Button.new()
	_review_button.name = "AttackReviewButton"
	_review_button.text = eco_text("screens.expedition.next")
	UIStyle.apply_button(_review_button, "primary", false)
	_review_button.custom_minimum_size.x = 240
	_review_button.pressed.connect(_on_review_pressed)
	actions.add_child(_review_button)


# ---------------------------------------------------------------------------
# PASO 4 — confirmar
# ---------------------------------------------------------------------------

func _build_step_four(parent: VBoxContainer) -> void:
	if _target.is_empty():
		parent.add_child(UIStyle.make_label(mil_text("screens.attack.step1_hint"), 21, UIStyle.COLOR_MUTED, true))
		return
	var summary: HBoxContainer = HBoxContainer.new()
	summary.add_theme_constant_override("separation", 20)
	parent.add_child(summary)
	var target_box: VBoxContainer = VBoxContainer.new()
	target_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	target_box.add_theme_constant_override("separation", 4)
	summary.add_child(target_box)
	target_box.add_child(UIStyle.make_label(mil_text("screens.attack.step1").to_upper(), 14, UIStyle.COLOR_GOLD))
	var region_name: String = str(_target.get("region_name", _target_rid))
	var region_title: Label = UIStyle.make_label(region_name, 34, UIStyle.COLOR_TEXT, true)
	region_title.name = "AttackConfirmRegion"
	target_box.add_child(region_title)
	var line: Label = UIStyle.make_label(_target_line(_target), 19, UIStyle.COLOR_GOLD, true)
	line.name = "AttackConfirmTargetLine"
	target_box.add_child(line)
	var war_box: VBoxContainer = VBoxContainer.new()
	war_box.custom_minimum_size.x = 430
	war_box.add_theme_constant_override("separation", 4)
	summary.add_child(war_box)
	war_box.add_child(UIStyle.make_label(mil_text("screens.attack.step2").to_upper(), 14, UIStyle.COLOR_GOLD))
	if bool(_target.get("at_war", false)):
		war_box.add_child(UIStyle.make_label(mil_text("screens.attack.war_already"), 21, UIStyle.COLOR_GOOD, true))
	else:
		war_box.add_child(UIStyle.make_label(mil_text("screens.attack.declaration_text", {
			"region": region_name,
			"owner": str(_target.get("owner_name", "")),
		}), 19, UIStyle.COLOR_TEXT, true))
	parent.add_child(UIStyle.make_rule())
	parent.add_child(UIStyle.make_label(mil_text("screens.attack.step3").to_upper(), 14, UIStyle.COLOR_GOLD))
	var units_box: VBoxContainer = VBoxContainer.new()
	units_box.name = "AttackConfirmArmies"
	units_box.add_theme_constant_override("separation", 3)
	parent.add_child(units_box)
	var battle_type: String = str(_target.get("battle_type", "N1"))
	for aid_var in _selected:
		var aid: String = str(aid_var)
		var army: Dictionary = _mil.get_army(aid)
		if army.is_empty():
			continue
		var units: Array = army.get("units", []) if typeof(army.get("units", [])) == TYPE_ARRAY else []
		var power: float = _mil.get_army_power(army, str(army.get("region", "")), false, battle_type)
		units_box.add_child(UIStyle.make_label(mil_text("screens.attack.army_option", {
			"id": aid,
			"region": _state.get_region_name(str(army.get("region", ""))),
			"units": units.size(),
			"power": "%.2f" % power,
		}), 21, UIStyle.COLOR_TEXT, true))
	parent.add_child(UIStyle.make_rule())
	_build_estimate(parent)
	var fill: Control = Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(fill)
	var actions: HBoxContainer = HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 14)
	parent.add_child(actions)
	var confirm_button: Button = Button.new()
	confirm_button.name = "ConfirmAttackButton"
	confirm_button.text = mil_text("screens.attack.confirm_button", {"region": region_name})
	UIStyle.apply_button(confirm_button, "primary", false)
	confirm_button.custom_minimum_size.x = 320
	confirm_button.pressed.connect(_on_confirm_pressed)
	actions.add_child(confirm_button)


# ---------------------------------------------------------------------------
# Estimación (paso 3 y 4)
# ---------------------------------------------------------------------------

func _build_estimate(parent: VBoxContainer) -> void:
	var panel: PanelContainer = UIStyle.make_panel(UIStyle.box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_BORDER_SOFT, 1, 12, 18, 12))
	parent.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	box.add_child(UIStyle.make_label(mil_text("screens.attack.estimate_title"), 14, UIStyle.COLOR_GOLD))
	_estimate_line = UIStyle.make_label("", 22, UIStyle.COLOR_TEXT, true)
	_estimate_line.name = "AttackEstimateLine"
	box.add_child(_estimate_line)
	_estimate_battle = UIStyle.make_label("", 20, UIStyle.COLOR_GOLD, true)
	_estimate_battle.name = "AttackEstimateBattle"
	box.add_child(_estimate_battle)
	_estimate_defenders = UIStyle.make_label("", 20, UIStyle.COLOR_TEXT, true)
	_estimate_defenders.name = "AttackEstimateDefenders"
	box.add_child(_estimate_defenders)
	_estimate_note = UIStyle.make_label(mil_text("screens.attack.estimate_note"), 16, UIStyle.COLOR_MUTED, true)
	_estimate_note.name = "AttackEstimateNote"
	box.add_child(_estimate_note)


func _update_estimate() -> void:
	if _mil == null or _state == null or _target.is_empty():
		return
	var est: Dictionary = {}
	if not _selected.is_empty():
		est = _mil.get_attack_estimate(_state.player_faction, _target_rid, _selected)
	var ok: bool = bool(est.get("ok", false))
	if is_instance_valid(_estimate_line):
		if _selected.is_empty():
			_estimate_line.text = mil_text("screens.attack.no_armies_selected")
			_estimate_line.add_theme_color_override("font_color", UIStyle.COLOR_DANGER)
		elif not ok:
			_estimate_line.text = mil_error(str(est.get("reason", "invalid_argument")))
			_estimate_line.add_theme_color_override("font_color", UIStyle.COLOR_DANGER)
		else:
			_estimate_line.text = mil_text("screens.attack.estimate_line", {
				"attacker": "%.2f" % float(est.get("attacker_power", 0.0)),
				"defender": "%.2f" % float(est.get("defender_power", 0.0)),
				"ratio": "%.2f" % float(est.get("ratio", 0.0)),
			})
			_estimate_line.add_theme_color_override("font_color", UIStyle.COLOR_TEXT)
	if is_instance_valid(_estimate_battle):
		_estimate_battle.visible = ok
		if ok:
			_estimate_battle.text = mil_text("screens.attack.estimate_battle", {
				"battle_type": str(est.get("battle_type", _target.get("battle_type", "N1"))),
				"battle_name": str(est.get("battle_name", "")),
			})
	if is_instance_valid(_estimate_defenders):
		_estimate_defenders.visible = ok
		if ok:
			_estimate_defenders.text = mil_text("screens.attack.estimate_defenders", {
				"units": int(est.get("defender_units", 0)),
				"owner": str(est.get("owner_name", "")),
			})
	if is_instance_valid(_estimate_note):
		_estimate_note.visible = ok
	if is_instance_valid(_review_button):
		_review_button.disabled = not ok


# ---------------------------------------------------------------------------
# Handlers
# ---------------------------------------------------------------------------

func _on_target_pressed(rid: String) -> void:
	var found: Dictionary = {}
	for tv in _mil.get_attack_targets(_state.player_faction):
		if typeof(tv) == TYPE_DICTIONARY and str((tv as Dictionary).get("region_id", "")) == rid:
			found = tv
			break
	if found.is_empty():
		ui.go_to("attack", {"step": 1, "message": mil_error("invalid_target"), "message_ok": false})
		return
	if bool(found.get("at_war", false)):
		ui.go_to("attack", {"step": 3, "target": rid})
	else:
		ui.go_to("attack", {"step": 2, "target": rid})


func _on_declare_pressed() -> void:
	if _target.is_empty():
		return
	ui.go_to("attack", {"step": 3, "target": _target_rid, "war_confirmed": true})


func _on_cancel_pressed() -> void:
	ui.go_to("attack", {"step": 1})


func _on_army_toggled(aid: String) -> void:
	if _selected.has(aid):
		_selected.erase(aid)
	else:
		_selected.append(aid)
	_refresh_army_buttons()
	_update_estimate()


func _refresh_army_buttons() -> void:
	for aid_var in _army_buttons.keys():
		var aid: String = str(aid_var)
		var button: Button = _army_buttons[aid] as Button
		if button == null:
			continue
		var selected: bool = _selected.has(aid)
		var base_text: String = str(button.get_meta("army_text", button.text))
		button.text = ("✓ " if selected else "") + base_text
		UIStyle.apply_button(button, "primary" if selected else "secondary", true)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.focus_mode = Control.FOCUS_NONE


func _on_review_pressed() -> void:
	if _selected.is_empty():
		_update_estimate()
		return
	ui.go_to("attack", {"step": 4, "target": _target_rid, "selected": _selected, "war_confirmed": _war_confirmed})


func _on_confirm_pressed() -> void:
	if _mil == null or _state == null or _target_rid == "":
		return
	if _selected.is_empty():
		_update_estimate()
		return
	var res: Dictionary = _mil.attack_region(_state.player_faction, _target_rid, _selected)
	if not bool(res.get("ok", false)):
		ui.go_to("attack", {
			"step": 4, "target": _target_rid, "selected": _selected, "war_confirmed": _war_confirmed,
			"message": mil_error(str(res.get("reason", "invalid_argument"))), "message_ok": false,
		})
		return
	if bool(res.get("pending", false)):
		ui.go_to("battle", {"tactical": true})
		return
	ui.go_to("battle", {
		"report": res.get("result", {}),
		"target": _target_rid,
		"battle_type": str(res.get("battle_type", "")),
		"war_declared": bool(res.get("war_declared", false)),
	})


func _on_back_pressed() -> void:
	if _step == 4:
		ui.go_to("attack", {"step": 3, "target": _target_rid, "selected": _selected, "war_confirmed": _war_confirmed})
	elif _step == 3:
		ui.go_to("attack", {"step": 1})
	elif _step == 2:
		ui.go_to("attack", {"step": 1})
	else:
		ui.go_to("council", {"ministry": "military"})


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

## R4: aviso de paz forzosa ("romper la paz") si el dueño del objetivo tiene una
## paz forzosa activa con el jugador; "" en caso contrario.
func _peace_warning_for(owner: String) -> String:
	var d: Node = dip()
	if d == null or owner == "" or _state == null or owner == _state.player_faction:
		return ""
	if not bool(d.call("are_peace_forced", _state.player_faction, owner)):
		return ""
	return dip_text("screens.diplomacy.peace_warning", {
		"prestige": int(d.call("_cfg_int", "peace.break_prestige_penalty", 20)),
		"relation": int(d.call("_cfg_int", "peace.break_relation_penalty", 30)),
		"support": int(d.call("_cfg_int", "peace.break_support_penalty", 10)),
	})


func _target_line(target: Dictionary) -> String:
	var battle_type: String = str(target.get("battle_type", "N1"))
	return mil_text("screens.attack.target_line", {
		"region": str(target.get("region_name", target.get("region_id", ""))),
		"owner": str(target.get("owner_name", target.get("owner", ""))),
		"battle_type": mil_text("battles.types." + battle_type.to_lower()),
		"war_state": mil_text("screens.attack.war_already") if bool(target.get("at_war", false)) else mil_text("screens.attack.war_none"),
	})


func get_active_step() -> int:
	return _step
