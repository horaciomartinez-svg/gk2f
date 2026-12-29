extends BaseScreen
## R3 — Mover ejército: elige ejército y región adyacente (get_move_targets),
## coste 1 PG + 30 oro, sólo destinos `allowed`, una vez por trimestre.

var _mil: MilitarySystem
var _state: GameState
var _engine: TurnEngine
var _army_id: String = ""
var _dest_id: String = ""
var _targets: Array = []
var _dest_buttons: Dictionary = {}
var _army_buttons: Dictionary = {}
var _move_button: Button = null
var _summary_label: Label = null
var _dest_summary_label: Label = null
var _status_label: Label = null
var _message: String = ""
var _message_ok: bool = true


func get_help_context() -> String:
	return "military_move"


func build() -> void:
	_mil = self.mil()
	_state = get_node_or_null("/root/State") as GameState
	_engine = get_node_or_null("/root/Engine") as TurnEngine
	if _mil == null or _state == null:
		return
	var faction_id: String = _state.player_faction
	_message = str(params.get("message", ""))
	_message_ok = bool(params.get("message_ok", true))
	var armies: Array = _mil.get_armies(faction_id)
	_army_id = str(params.get("army_id", ""))
	var found: bool = false
	for av in armies:
		if typeof(av) == TYPE_DICTIONARY and str((av as Dictionary).get("id", "")) == _army_id:
			found = true
			break
	if not found:
		_army_id = ""
		for av in armies:
			if typeof(av) == TYPE_DICTIONARY and not bool((av as Dictionary).get("moved", false)):
				_army_id = str((av as Dictionary).get("id", ""))
				break
		if _army_id == "" and not armies.is_empty() and typeof(armies[0]) == TYPE_DICTIONARY:
			_army_id = str((armies[0] as Dictionary).get("id", ""))
	_targets = _mil.get_move_targets(_army_id) if _army_id != "" else []
	_dest_id = str(params.get("dest", ""))
	if _dest_id != "" and _find_target(_dest_id).is_empty():
		_dest_id = ""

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
	title_box.add_child(UIStyle.make_label(mil_text("screens.army_move.title"), 42, UIStyle.COLOR_TEXT))
	title_box.add_child(UIStyle.make_label(mil_text("screens.army_move.subtitle"), 21, UIStyle.COLOR_MUTED))
	var header_spacer: Control = Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	header.add_child(make_help_button("military_move", "?"))

	if _message != "":
		var feedback: Label = UIStyle.make_label(_message, 21, UIStyle.COLOR_GOOD if _message_ok else UIStyle.COLOR_DANGER, true)
		feedback.name = "ArmyMoveFeedback"
		feedback.add_theme_color_override("font_outline_color", Color(0.04, 0.07, 0.1, 0.9))
		feedback.add_theme_constant_override("outline_size", 4)
		page.add_child(feedback)

	var content: HBoxContainer = HBoxContainer.new()
	content.add_theme_constant_override("separation", 22)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(content)

	# ------------------------------------------------------------ ejércitos
	var armies_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER, 1, 14, 18))
	armies_panel.custom_minimum_size.x = 440
	armies_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(armies_panel)
	var armies_box: VBoxContainer = VBoxContainer.new()
	armies_box.add_theme_constant_override("separation", 8)
	armies_panel.add_child(armies_box)
	armies_box.add_child(UIStyle.make_label(mil_text("screens.army_move.select_army"), 15, UIStyle.COLOR_GOLD))
	armies_box.add_child(UIStyle.make_rule())
	if armies.is_empty():
		armies_box.add_child(UIStyle.make_label(mil_text("screens.army_move.no_armies"), 22, UIStyle.COLOR_MUTED, true))
	else:
		var army_scroll: ScrollContainer = ScrollContainer.new()
		army_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		army_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		armies_box.add_child(army_scroll)
		var army_rows: VBoxContainer = VBoxContainer.new()
		army_rows.name = "ArmyPickList"
		army_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		army_rows.add_theme_constant_override("separation", 7)
		army_scroll.add_child(army_rows)
		for av in armies:
			if typeof(av) != TYPE_DICTIONARY:
				continue
			var army: Dictionary = av
			var aid: String = str(army.get("id", ""))
			var units: Array = army.get("units", []) if typeof(army.get("units", [])) == TYPE_ARRAY else []
			var pick: Button = Button.new()
			pick.name = "PickArmy_" + aid
			pick.text = mil_text("screens.army_move.army_line", {
				"id": aid,
				"region": _state.get_region_name(str(army.get("region", ""))),
				"units": units.size(),
			}) + (" · " + mil_text("screens.army_move.moved") if bool(army.get("moved", false)) else "")
			pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
			pick.focus_mode = Control.FOCUS_NONE
			UIStyle.apply_button(pick, "primary" if aid == _army_id else "secondary", true)
			pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pick.pressed.connect(_on_army_pressed.bind(aid))
			army_rows.add_child(pick)
			_army_buttons[aid] = pick

	# ------------------------------------------------------------ destinos
	var dest_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_GOLD_DARK, 1, 14, 20))
	dest_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dest_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(dest_panel)
	var dest_box: VBoxContainer = VBoxContainer.new()
	dest_box.add_theme_constant_override("separation", 9)
	dest_panel.add_child(dest_box)
	var dest_title: String = mil_text("screens.army_move.select_army")
	var selected_army: Dictionary = _mil.get_army(_army_id) if _army_id != "" else {}
	if not selected_army.is_empty():
		dest_title = mil_text("screens.army_move.select_dest", {
			"army": _army_id,
			"region": _state.get_region_name(str(selected_army.get("region", ""))),
		})
	var dest_title_label: Label = UIStyle.make_label(dest_title, 26, UIStyle.COLOR_GOLD, true)
	dest_title_label.name = "MoveDestTitle"
	dest_box.add_child(dest_title_label)
	if not selected_army.is_empty() and bool(selected_army.get("moved", false)):
		var moved_note: Label = UIStyle.make_label(mil_text("screens.army_move.moved"), 20, UIStyle.COLOR_DANGER, true)
		moved_note.name = "ArmyMovedNote"
		dest_box.add_child(moved_note)
	dest_box.add_child(UIStyle.make_rule())
	var moved_army: bool = not selected_army.is_empty() and bool(selected_army.get("moved", false))
	if _army_id != "" and _targets.is_empty():
		var no_targets: Label = UIStyle.make_label(mil_text("screens.army_move.no_targets"), 22, UIStyle.COLOR_MUTED, true)
		no_targets.name = "NoMoveTargetsLabel"
		dest_box.add_child(no_targets)
	else:
		var dest_rows: VBoxContainer = VBoxContainer.new()
		dest_rows.name = "MoveDestList"
		dest_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dest_rows.add_theme_constant_override("separation", 8)
		dest_box.add_child(dest_rows)
		for tv in _targets:
			if typeof(tv) != TYPE_DICTIONARY:
				continue
			var target: Dictionary = tv
			var rid: String = str(target.get("region_id", ""))
			var relation: String = str(target.get("relation", "own"))
			var relation_text: String = mil_text("screens.army_move.relation_" + relation)
			var dest_button: Button = Button.new()
			dest_button.name = "MoveDest_" + rid
			dest_button.text = mil_text("screens.army_move.dest_line", {
				"name": str(target.get("region_name", rid)),
				"owner": str(target.get("owner_name", target.get("owner", ""))),
				"relation": relation_text,
				"gold": int(target.get("gold", 30)),
			})
			dest_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			dest_button.focus_mode = Control.FOCUS_NONE
			dest_button.disabled = moved_army or not bool(target.get("allowed", false))
			UIStyle.apply_button(dest_button, "primary" if rid == _dest_id else "secondary", true)
			dest_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			dest_button.pressed.connect(_on_dest_pressed.bind(rid))
			dest_rows.add_child(dest_button)
			_dest_buttons[rid] = dest_button

	var fill: Control = Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dest_box.add_child(fill)

	# ------------------------------------------------------------ resumen + acciones
	var right: VBoxContainer = VBoxContainer.new()
	right.custom_minimum_size.x = 430
	right.add_theme_constant_override("separation", 12)
	content.add_child(right)

	var summary_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_BORDER_SOFT, 1, 14, 20))
	right.add_child(summary_panel)
	var summary_box: VBoxContainer = VBoxContainer.new()
	summary_box.add_theme_constant_override("separation", 8)
	summary_panel.add_child(summary_box)
	summary_box.add_child(UIStyle.make_label(mil_text("screens.army_move.select_army"), 14, UIStyle.COLOR_GOLD))
	_summary_label = UIStyle.make_label("—", 20, UIStyle.COLOR_TEXT, true)
	_summary_label.name = "MoveArmySummary"
	summary_box.add_child(_summary_label)
	_status_label = UIStyle.make_label("", 18, UIStyle.COLOR_MUTED, true)
	_status_label.name = "MoveArmyStatus"
	summary_box.add_child(_status_label)
	summary_box.add_child(UIStyle.make_rule())
	_dest_summary_label = UIStyle.make_label(mil_text("screens.army_move.select_dest", {
		"army": _army_id if _army_id != "" else "—",
		"region": _state.get_region_name(str(selected_army.get("region", ""))) if not selected_army.is_empty() else "—",
	}), 20, UIStyle.COLOR_GOLD, true)
	_dest_summary_label.name = "MoveSelectedDest"
	summary_box.add_child(_dest_summary_label)
	_move_button = Button.new()
	_move_button.name = "MoveArmyButton"
	_move_button.text = mil_text("screens.army_move.move_button")
	UIStyle.apply_button(_move_button, "primary", false)
	_move_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_move_button.pressed.connect(_on_move_pressed)
	summary_box.add_child(_move_button)

	add_advisor("military_move", right)
	var back_button: Button = make_close_button("BackButton", eco_text("common.back_to_council"), _on_back_pressed)
	back_button.custom_minimum_size.x = 0
	right.add_child(back_button)

	_refresh_selection()


# ---------------------------------------------------------------------------
# Handlers
# ---------------------------------------------------------------------------

func _on_army_pressed(army_id: String) -> void:
	ui.go_to("army_move", {"army_id": army_id})


func _on_dest_pressed(rid: String) -> void:
	_dest_id = rid
	_refresh_selection()


func _on_move_pressed() -> void:
	if _mil == null or _state == null or _army_id == "" or _dest_id == "":
		return
	var res: Dictionary = _mil.move_army(_state.player_faction, _army_id, _dest_id)
	if bool(res.get("ok", false)):
		var message: String = mil_text("screens.army_move.order_ok", {
			"army": _army_id,
			"region": _state.get_region_name(str(res.get("region_id", _dest_id))),
			"gold": int(res.get("gold", 0)),
		})
		ui.go_to("army_move", {"army_id": _army_id, "message": message, "message_ok": true})
		return
	ui.go_to("army_move", {
		"army_id": _army_id, "dest": _dest_id,
		"message": mil_error(str(res.get("reason", "invalid_argument"))), "message_ok": false,
	})


func _on_back_pressed() -> void:
	ui.go_to("council", {"ministry": "military"})


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _find_target(rid: String) -> Dictionary:
	for tv in _targets:
		if typeof(tv) == TYPE_DICTIONARY and str((tv as Dictionary).get("region_id", "")) == rid:
			return tv
	return {}


func _refresh_selection() -> void:
	if _mil == null or _state == null:
		return
	var army: Dictionary = _mil.get_army(_army_id) if _army_id != "" else {}
	var moved: bool = not army.is_empty() and bool(army.get("moved", false))
	for rid_var in _dest_buttons.keys():
		var rid: String = str(rid_var)
		var button: Button = _dest_buttons[rid] as Button
		if button == null:
			continue
		var target: Dictionary = _find_target(rid)
		button.disabled = moved or not bool(target.get("allowed", false))
		UIStyle.apply_button(button, "primary" if rid == _dest_id else "secondary", true)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if is_instance_valid(_summary_label):
		if army.is_empty():
			_summary_label.text = mil_text("screens.army_move.no_armies")
		else:
			var units: Array = army.get("units", []) if typeof(army.get("units", [])) == TYPE_ARRAY else []
			var men: Dictionary = _mil.get_army_men(army)
			var power: float = _mil.get_army_power(army, str(army.get("region", "")), false, "N1")
			_summary_label.text = mil_text("screens.armies.army_entry", {
				"id": _army_id,
				"region": _state.get_region_name(str(army.get("region", ""))),
				"units": units.size(),
				"cur": int(men.get("cur", 0)),
				"max": int(men.get("max", 0)),
				"power": "%.2f" % power,
			})
	if is_instance_valid(_status_label):
		if army.is_empty():
			_status_label.text = ""
			_status_label.add_theme_color_override("font_color", UIStyle.COLOR_MUTED)
		elif moved:
			_status_label.text = mil_text("screens.army_move.moved")
			_status_label.add_theme_color_override("font_color", UIStyle.COLOR_DANGER)
		else:
			_status_label.text = mil_text("military.army_ready")
			_status_label.add_theme_color_override("font_color", UIStyle.COLOR_GOOD)
	var target_sel: Dictionary = _find_target(_dest_id) if _dest_id != "" else {}
	if is_instance_valid(_dest_summary_label):
		if target_sel.is_empty():
			_dest_summary_label.text = mil_text("screens.army_move.select_army")
			_dest_summary_label.add_theme_color_override("font_color", UIStyle.COLOR_MUTED)
		else:
			_dest_summary_label.text = mil_text("screens.army_move.dest_line", {
				"name": str(target_sel.get("region_name", _dest_id)),
				"owner": str(target_sel.get("owner_name", "")),
				"relation": mil_text("screens.army_move.relation_" + str(target_sel.get("relation", "own"))),
				"gold": int(target_sel.get("gold", 30)),
			})
			_dest_summary_label.add_theme_color_override("font_color", UIStyle.COLOR_GOLD)
	if is_instance_valid(_move_button):
		_move_button.disabled = army.is_empty() or moved or target_sel.is_empty() or not bool(target_sel.get("allowed", false))
