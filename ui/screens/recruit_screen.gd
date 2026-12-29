extends BaseScreen
## R3 — Reclutar tropas: región propia, 17 unidades, cantidad 1..3 y coste oro/PG.
## Toda la UI lee del motor `Military` y externaliza los textos (mil_text/eco_text).

const MILITARY_PATH := "res://content/tsb/data/military.json"

var _mil: MilitarySystem
var _state: GameState
var _cfg: Dictionary = {}
var _owned: Array = []
var _region_id: String = ""
var _unit_id: String = ""
var _qty: int = 1
var _qty_spin: SpinBox = null
var _cost_label: Label = null
var _recruit_button: Button = null
var _garrison_box: VBoxContainer = null
var _message: String = ""
var _message_ok: bool = true


func get_help_context() -> String:
	return "military_recruit"


func build() -> void:
	_mil = self.mil()
	_state = get_node_or_null("/root/State") as GameState
	_cfg = _load_military_cfg()
	if _mil == null or _state == null:
		return
	var faction_id: String = _state.player_faction
	_owned = _mil.get_owned_region_ids(faction_id)
	_owned.sort_custom(_sort_regions)
	_region_id = str(params.get("region", ""))
	if _region_id == "" or not _owned.has(_region_id):
		_region_id = str(_owned[0]) if not _owned.is_empty() else ""
	var unit_ids: Array = _mil.get_unit_ids()
	_unit_id = str(params.get("unit", ""))
	if _unit_id == "" or not unit_ids.has(_unit_id):
		_unit_id = "militia_spearman" if unit_ids.has("militia_spearman") else (str(unit_ids[0]) if not unit_ids.is_empty() else "")
	var max_qty: int = int(_cfg_int("recruitment.max_per_order", 3))
	_qty = clampi(int(params.get("qty", 1)), 1, max_qty)
	_message = str(params.get("message", ""))
	_message_ok = bool(params.get("message_ok", true))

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
	title_box.add_child(UIStyle.make_label(mil_text("screens.recruit.title"), 42, UIStyle.COLOR_TEXT))
	title_box.add_child(UIStyle.make_label(mil_text("screens.recruit.subtitle"), 21, UIStyle.COLOR_MUTED))
	var header_spacer: Control = Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	header.add_child(make_help_button("military_recruit", "?"))

	if _message != "":
		var feedback: Label = UIStyle.make_label(_message, 21, UIStyle.COLOR_GOOD if _message_ok else UIStyle.COLOR_DANGER, true)
		feedback.name = "RecruitFeedback"
		feedback.add_theme_color_override("font_outline_color", Color(0.04, 0.07, 0.1, 0.9))
		feedback.add_theme_constant_override("outline_size", 4)
		page.add_child(feedback)

	var content: HBoxContainer = HBoxContainer.new()
	content.add_theme_constant_override("separation", 22)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(content)

	# ------------------------------------------------------------ columna izquierda
	var left: VBoxContainer = VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 12)
	content.add_child(left)

	var region_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER, 1, 14, 18))
	region_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(region_panel)
	var region_box: VBoxContainer = VBoxContainer.new()
	region_box.add_theme_constant_override("separation", 8)
	region_panel.add_child(region_box)
	region_box.add_child(UIStyle.make_label(mil_text("screens.recruit.region_panel_title"), 14, UIStyle.COLOR_GOLD))
	var region_flow: HFlowContainer = HFlowContainer.new()
	region_flow.name = "RecruitRegionFlow"
	region_flow.add_theme_constant_override("h_separation", 8)
	region_flow.add_theme_constant_override("v_separation", 6)
	region_box.add_child(region_flow)
	for rid_var in _owned:
		var rid: String = str(rid_var)
		var region_button: Button = Button.new()
		region_button.name = "RecruitRegion_" + rid
		region_button.text = _state.get_region_name(rid)
		region_button.focus_mode = Control.FOCUS_NONE
		UIStyle.apply_button(region_button, "primary" if rid == _region_id else "secondary", true)
		region_button.custom_minimum_size.x = 158
		region_button.pressed.connect(_on_region_pressed.bind(rid))
		region_flow.add_child(region_button)
	if _owned.is_empty():
		region_box.add_child(UIStyle.make_label(mil_text("screens.recruit.select_region"), 20, UIStyle.COLOR_MUTED, true))
	var region_line_text: String = mil_text("screens.recruit.select_region")
	if _region_id != "":
		var region: Dictionary = _state.get_region(_region_id)
		var terrain: String = str(region.get("terrain", ""))
		var terrain_text: String = eco_text("terrain." + terrain)
		if terrain_text == "terrain." + terrain:
			terrain_text = terrain
		region_line_text = mil_text("screens.recruit.region_line", {
			"region": _state.get_region_name(_region_id),
			"terrain": terrain_text,
			"garrison": _mil.get_garrison_count(faction_id, _region_id),
			"max": int(_cfg_int("recruitment.max_garrison_per_region", 6)),
		})
	var region_line: Label = UIStyle.make_label(region_line_text, 20, UIStyle.COLOR_GOLD, true)
	region_line.name = "RecruitRegionLine"
	region_box.add_child(region_line)

	var units_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER, 1, 14, 18))
	units_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	units_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(units_panel)
	var units_box: VBoxContainer = VBoxContainer.new()
	units_box.add_theme_constant_override("separation", 8)
	units_panel.add_child(units_box)
	units_box.add_child(UIStyle.make_label(mil_text("screens.recruit.hint"), 18, UIStyle.COLOR_MUTED, true))
	units_box.add_child(UIStyle.make_rule())
	var units_scroll: ScrollContainer = ScrollContainer.new()
	units_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	units_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	units_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	units_box.add_child(units_scroll)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.name = "RecruitUnitsList"
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 6)
	units_scroll.add_child(rows)
	for uid_var in unit_ids:
		rows.add_child(_make_unit_row(str(uid_var)))

	# ------------------------------------------------------------ columna derecha
	var right: VBoxContainer = VBoxContainer.new()
	right.custom_minimum_size.x = 500
	right.add_theme_constant_override("separation", 12)
	content.add_child(right)

	var order_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_GOLD_DARK, 1, 14, 20))
	right.add_child(order_panel)
	var order_box: VBoxContainer = VBoxContainer.new()
	order_box.add_theme_constant_override("separation", 8)
	order_panel.add_child(order_box)
	order_box.add_child(UIStyle.make_label(mil_text("military.attrs.cost").to_upper(), 14, UIStyle.COLOR_GOLD))
	var selected_unit: Dictionary = _mil.get_unit(_unit_id)
	var selected_name: Label = UIStyle.make_label(str(selected_unit.get("name", _unit_id)), 30, UIStyle.COLOR_TEXT, true)
	selected_name.name = "RecruitSelectedUnit"
	order_box.add_child(selected_name)
	if not selected_unit.is_empty():
		var health: Dictionary = selected_unit.get("health", {}) if typeof(selected_unit.get("health", {})) == TYPE_DICTIONARY else {}
		order_box.add_child(UIStyle.make_label(mil_text("screens.recruit.unit_stats", {
			"attack": int(selected_unit.get("attack", 0)),
			"defense": int(selected_unit.get("defense", 0)),
			"hp": int(health.get("cur", 0)),
			"hp_max": int(health.get("max", 0)),
			"morale": int(selected_unit.get("morale", 0)),
			"training": int(selected_unit.get("training", 0)),
		}), 17, UIStyle.COLOR_MUTED, true))
	order_box.add_child(UIStyle.make_rule())
	_cost_label = UIStyle.make_label("", 20, UIStyle.COLOR_GOLD, true)
	_cost_label.name = "RecruitCostLine"
	order_box.add_child(_cost_label)
	var qty_row: HBoxContainer = HBoxContainer.new()
	qty_row.add_theme_constant_override("separation", 14)
	order_box.add_child(qty_row)
	var qty_text: Label = UIStyle.make_label(mil_text("screens.recruit.qty_label"), 20, UIStyle.COLOR_TEXT)
	qty_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	qty_row.add_child(qty_text)
	_qty_spin = SpinBox.new()
	_qty_spin.name = "RecruitQtySpin"
	_qty_spin.min_value = 1
	_qty_spin.max_value = max_qty
	_qty_spin.step = 1
	_qty_spin.value = _qty
	_style_spin(_qty_spin)
	qty_row.add_child(_qty_spin)
	_recruit_button = Button.new()
	_recruit_button.name = "RecruitButton"
	_recruit_button.text = mil_text("screens.recruit.button", {"qty": _qty})
	UIStyle.apply_button(_recruit_button, "primary", false)
	_recruit_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_recruit_button.pressed.connect(_on_recruit_pressed)
	order_box.add_child(_recruit_button)
	_qty_spin.value_changed.connect(_on_qty_changed)

	var garrison_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_BORDER_SOFT, 1, 14, 18))
	garrison_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(garrison_panel)
	var garrison_outer: VBoxContainer = VBoxContainer.new()
	garrison_outer.add_theme_constant_override("separation", 6)
	garrison_panel.add_child(garrison_outer)
	garrison_outer.add_child(UIStyle.make_label(mil_text("screens.recruit.garrison_title"), 14, UIStyle.COLOR_GOLD))
	_garrison_box = VBoxContainer.new()
	_garrison_box.name = "RecruitGarrisonList"
	_garrison_box.add_theme_constant_override("separation", 3)
	garrison_outer.add_child(_garrison_box)
	_fill_garrison()

	add_advisor("military_recruit", right)
	var back_button: Button = make_close_button("BackButton", eco_text("common.back_to_council"), _on_back_pressed)
	back_button.custom_minimum_size.x = 0
	right.add_child(back_button)

	_refresh_order_labels()


# ---------------------------------------------------------------------------
# Construcción
# ---------------------------------------------------------------------------

func _make_unit_row(uid: String) -> PanelContainer:
	var unit: Dictionary = _mil.get_unit(uid)
	var cost: Dictionary = _mil.get_recruit_cost(uid)
	var selected: bool = uid == _unit_id
	var row: PanelContainer = UIStyle.make_panel(UIStyle.box(
		Color("#28414f") if selected else UIStyle.COLOR_PANEL_ALT,
		UIStyle.COLOR_GOLD if selected else UIStyle.COLOR_BORDER_SOFT,
		1, 10, 12, 7))
	row.name = "RecruitUnitRow_" + uid
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	row.add_child(box)
	var button: Button = Button.new()
	button.name = "RecruitUnit_%s_Button" % uid
	button.text = mil_text("screens.recruit.unit_line", {
		"name": str(unit.get("name", uid)),
		"category": _mil.get_unit_category_name(str(unit.get("type", ""))),
		"factor": int(cost.get("factor", 0)),
		"months": int(cost.get("months", 1)),
		"gold": int(cost.get("gold", 0)),
	})
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.focus_mode = Control.FOCUS_NONE
	UIStyle.apply_button(button, "primary" if selected else "secondary", true)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(_on_unit_pressed.bind(uid))
	box.add_child(button)
	var health: Dictionary = unit.get("health", {}) if typeof(unit.get("health", {})) == TYPE_DICTIONARY else {}
	var stats: Label = UIStyle.make_label(mil_text("screens.recruit.unit_stats", {
		"attack": int(unit.get("attack", 0)),
		"defense": int(unit.get("defense", 0)),
		"hp": int(health.get("cur", 0)),
		"hp_max": int(health.get("max", 0)),
		"morale": int(unit.get("morale", 0)),
		"training": int(unit.get("training", 0)),
	}), 16, UIStyle.COLOR_MUTED, true)
	stats.name = "RecruitUnitStats_" + uid
	box.add_child(stats)
	return row


func _fill_garrison() -> void:
	if not is_instance_valid(_garrison_box):
		return
	for child in _garrison_box.get_children():
		_garrison_box.remove_child(child)
		child.free()
	var faction_id: String = _state.player_faction
	var garrison: Array = _mil.get_garrison(faction_id, _region_id) if _region_id != "" else []
	if garrison.is_empty():
		var empty: Label = UIStyle.make_label(mil_text("screens.recruit.empty_garrison"), 19, UIStyle.COLOR_MUTED, true)
		empty.name = "RecruitGarrisonEmpty"
		_garrison_box.add_child(empty)
		return
	for entry in garrison:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var inst: Dictionary = entry
		var label: Label = UIStyle.make_label(mil_text("screens.recruit.unit_entry", {
			"name": _mil.get_unit_name(str(inst.get("unit_id", ""))),
			"hp": int(inst.get("hp", 0)),
			"hp_max": int(inst.get("hp_max", 1)),
		}), 19, UIStyle.COLOR_TEXT, true)
		_garrison_box.add_child(label)


# ---------------------------------------------------------------------------
# Handlers
# ---------------------------------------------------------------------------

func _on_region_pressed(rid: String) -> void:
	ui.go_to("recruit", {"region": rid, "unit": _unit_id, "qty": _current_qty()})


func _on_unit_pressed(uid: String) -> void:
	ui.go_to("recruit", {"region": _region_id, "unit": uid, "qty": _current_qty()})


func _on_qty_changed(value: float) -> void:
	_qty = clampi(int(round(value)), 1, int(_cfg_int("recruitment.max_per_order", 3)))
	_refresh_order_labels()


func _on_recruit_pressed() -> void:
	if _mil == null or _state == null or _region_id == "" or _unit_id == "":
		return
	var qty: int = _current_qty()
	var res: Dictionary = _mil.recruit(_state.player_faction, _region_id, _unit_id, qty)
	if bool(res.get("ok", false)):
		var message: String = mil_text("screens.recruit.order_ok", {
			"qty": int(res.get("qty", qty)),
			"unit": _mil.get_unit_name(_unit_id),
			"region": _state.get_region_name(_region_id),
			"gold": int(res.get("gold", 0)),
		})
		ui.go_to("recruit", {"region": _region_id, "unit": _unit_id, "qty": qty, "message": message, "message_ok": true})
		return
	ui.go_to("recruit", {
		"region": _region_id, "unit": _unit_id, "qty": qty,
		"message": mil_error(str(res.get("reason", "invalid_argument"))), "message_ok": false,
	})


func _on_back_pressed() -> void:
	ui.go_to("council", {"ministry": "military"})


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _refresh_order_labels() -> void:
	if _mil == null or _state == null:
		return
	var cost: Dictionary = _mil.get_recruit_cost(_unit_id)
	var gold: int = int(cost.get("gold", 0)) * _qty
	var garrison: int = _mil.get_garrison_count(_state.player_faction, _region_id) if _region_id != "" else 0
	if is_instance_valid(_cost_label):
		_cost_label.text = mil_text("screens.recruit.cost_line", {
			"gold": gold,
			"garrison": garrison,
			"max": int(_cfg_int("recruitment.max_garrison_per_region", 6)),
		})
	if is_instance_valid(_recruit_button):
		_recruit_button.text = mil_text("screens.recruit.button", {"qty": _qty})


func _current_qty() -> int:
	if is_instance_valid(_qty_spin):
		return clampi(int(round(_qty_spin.value)), 1, int(_cfg_int("recruitment.max_per_order", 3)))
	return _qty


func _style_spin(spin: SpinBox) -> void:
	spin.custom_minimum_size = Vector2(150, 46)
	spin.add_theme_font_size_override("font_size", 20)
	var edit: LineEdit = spin.get_line_edit()
	if edit != null:
		edit.custom_minimum_size = Vector2(120, 42)
		edit.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		edit.add_theme_font_size_override("font_size", 20)
		edit.add_theme_color_override("font_color", UIStyle.COLOR_TEXT)
		edit.add_theme_stylebox_override("normal", UIStyle.box(UIStyle.COLOR_INPUT, UIStyle.COLOR_BORDER, 1, 8, 12, 6))
		edit.add_theme_stylebox_override("focus", UIStyle.box(UIStyle.COLOR_INPUT, UIStyle.COLOR_GOLD, 2, 8, 12, 6))


func _sort_regions(a: Variant, b: Variant) -> bool:
	var capital: String = str(_state.get_faction(_state.player_faction).get("capital", ""))
	if str(a) == capital:
		return true
	if str(b) == capital:
		return false
	return _state.get_region_name(str(a)).naturalnocasecmp_to(_state.get_region_name(str(b))) < 0


func _load_military_cfg() -> Dictionary:
	if not FileAccess.file_exists(MILITARY_PATH):
		return {}
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(MILITARY_PATH))
	return raw if typeof(raw) == TYPE_DICTIONARY else {}


func _cfg_int(path: String, default_value: int) -> int:
	var current: Variant = _cfg
	for part in path.split("."):
		if typeof(current) != TYPE_DICTIONARY or not (current as Dictionary).has(part):
			return default_value
		current = (current as Dictionary)[part]
	return int(current)
