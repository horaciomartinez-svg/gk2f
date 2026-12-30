extends BaseScreen
## R3 — Ejércitos del reino: ejércitos propios con unidades (salud/moral), poder,
## guarniciones por región y órdenes Formar (1 PG) / Disolver (1 PG) / Mover.
## R6 §10 — Cada ejército muestra el retrato de quien lo manda: el comandante
## asignado (pool de corte, contexto `commander`) o, si no hay asignación, el
## gobernante (retrato TSB vía `get_commander_portrait_path`, con fallback pool).

const Portraits := preload("res://ui/court_portrait_map.gd")

var _mil: MilitarySystem
var _state: GameState
var _engine: TurnEngine
var _fam: Node
var _dip: Node
var _message: String = ""
var _message_ok: bool = true


func get_help_context() -> String:
	return "military_armies"


func build() -> void:
	_mil = self.mil()
	_fam = fam()
	_dip = dip()
	_state = get_node_or_null("/root/State") as GameState
	_engine = get_node_or_null("/root/Engine") as TurnEngine
	if _mil == null or _state == null:
		return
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
	title_box.add_child(UIStyle.make_label(mil_text("screens.armies.title"), 42, UIStyle.COLOR_TEXT))
	title_box.add_child(UIStyle.make_label(mil_text("screens.armies.subtitle"), 21, UIStyle.COLOR_MUTED))
	var header_spacer: Control = Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	header.add_child(make_help_button("military_armies", "?"))

	if _message != "":
		var feedback: Label = UIStyle.make_label(_message, 21, UIStyle.COLOR_GOOD if _message_ok else UIStyle.COLOR_DANGER, true)
		feedback.name = "ArmiesFeedback"
		feedback.add_theme_color_override("font_outline_color", Color(0.04, 0.07, 0.1, 0.9))
		feedback.add_theme_constant_override("outline_size", 4)
		page.add_child(feedback)

	var content: HBoxContainer = HBoxContainer.new()
	content.add_theme_constant_override("separation", 22)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(content)

	# ------------------------------------------------------------ ejércitos
	var armies_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER, 1, 14, 22))
	armies_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	armies_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(armies_panel)
	var armies_box: VBoxContainer = VBoxContainer.new()
	armies_box.add_theme_constant_override("separation", 10)
	armies_panel.add_child(armies_box)
	var armies_heading_row: HBoxContainer = HBoxContainer.new()
	armies_heading_row.add_theme_constant_override("separation", 14)
	armies_box.add_child(armies_heading_row)
	armies_heading_row.add_child(UIStyle.make_label(mil_text("screens.armies.list_title"), 15, UIStyle.COLOR_GOLD))
	var armies_spacer: Control = Control.new()
	armies_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	armies_heading_row.add_child(armies_spacer)
	var pg_label: Label = UIStyle.make_label(mil_text("military.treasury_line", {
		"gold": _state.treasury,
		"pg": _engine.get_pg_remaining() if _engine != null else 0,
		"pg_max": _engine.get_pg_max() if _engine != null else 0,
	}), 19, UIStyle.COLOR_GOLD)
	pg_label.name = "ArmiesResourcesLabel"
	armies_heading_row.add_child(pg_label)
	armies_box.add_child(UIStyle.make_rule())

	var armies: Array = _mil.get_armies(_state.player_faction)
	if armies.is_empty():
		var empty: Label = UIStyle.make_label(mil_text("screens.armies.no_armies"), 23, UIStyle.COLOR_MUTED, true)
		empty.name = "ArmiesEmptyLabel"
		armies_box.add_child(empty)
	else:
		var scroll: ScrollContainer = ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		armies_box.add_child(scroll)
		var list_box: VBoxContainer = VBoxContainer.new()
		list_box.name = "ArmyList"
		list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list_box.add_theme_constant_override("separation", 10)
		scroll.add_child(list_box)
		for army_value in armies:
			if typeof(army_value) == TYPE_DICTIONARY:
				list_box.add_child(_make_army_entry(army_value))

	# ------------------------------------------------------------ guarniciones
	var right: VBoxContainer = VBoxContainer.new()
	right.custom_minimum_size.x = 490
	right.add_theme_constant_override("separation", 12)
	content.add_child(right)

	var garrison_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_GOLD_DARK, 1, 14, 20))
	garrison_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(garrison_panel)
	var garrison_outer: VBoxContainer = VBoxContainer.new()
	garrison_outer.add_theme_constant_override("separation", 8)
	garrison_panel.add_child(garrison_outer)
	garrison_outer.add_child(UIStyle.make_label(mil_text("screens.armies.garrison_title"), 14, UIStyle.COLOR_GOLD))
	garrison_outer.add_child(UIStyle.make_label(mil_text("screens.armies.form_title"), 22, UIStyle.COLOR_TEXT))
	garrison_outer.add_child(UIStyle.make_label(mil_text("screens.armies.form_hint"), 17, UIStyle.COLOR_MUTED, true))
	garrison_outer.add_child(UIStyle.make_rule())
	var garrison_scroll: ScrollContainer = ScrollContainer.new()
	garrison_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	garrison_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	garrison_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	garrison_outer.add_child(garrison_scroll)
	var garrison_list: VBoxContainer = VBoxContainer.new()
	garrison_list.name = "GarrisonList"
	garrison_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	garrison_list.add_theme_constant_override("separation", 8)
	garrison_scroll.add_child(garrison_list)
	var garrison_rows: int = 0
	var owned: Array = _mil.get_owned_region_ids(_state.player_faction)
	owned.sort_custom(_sort_regions)
	for rid_var in owned:
		var rid: String = str(rid_var)
		var count: int = _mil.get_garrison_count(_state.player_faction, rid)
		if count <= 0:
			continue
		garrison_rows += 1
		garrison_list.add_child(_make_garrison_row(rid, count))
	if garrison_rows == 0:
		var no_garrison: Label = UIStyle.make_label(mil_text("screens.armies.empty_garrisons"), 20, UIStyle.COLOR_MUTED, true)
		no_garrison.name = "GarrisonsEmptyLabel"
		garrison_list.add_child(no_garrison)

	add_advisor("military_armies", right)
	var back_button: Button = make_close_button("BackButton", eco_text("common.back_to_council"), _on_back_pressed)
	back_button.custom_minimum_size.x = 0
	right.add_child(back_button)


# ---------------------------------------------------------------------------
# Construcción
# ---------------------------------------------------------------------------

func _make_army_entry(army_value: Variant) -> PanelContainer:
	var army: Dictionary = army_value
	var army_id: String = str(army.get("id", ""))
	var faction_id: String = _state.player_faction
	var region_id: String = str(army.get("region", ""))
	var units: Array = army.get("units", []) if typeof(army.get("units", [])) == TYPE_ARRAY else []
	var men: Dictionary = _mil.get_army_men(army)
	var power: float = _mil.get_army_power(army, region_id, false, "N1")
	var panel: PanelContainer = UIStyle.make_panel(UIStyle.box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_BORDER_SOFT, 1, 12, 18, 12))
	panel.name = "ArmyEntry_" + army_id
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	panel.add_child(box)
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	box.add_child(head)
	var line: Label = UIStyle.make_label(mil_text("screens.armies.army_entry", {
		"id": army_id,
		"region": _state.get_region_name(region_id),
		"units": units.size(),
		"cur": int(men.get("cur", 0)),
		"max": int(men.get("max", 0)),
		"power": "%.2f" % power,
	}), 21, UIStyle.COLOR_TEXT, true)
	line.name = "ArmyLine_" + army_id
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(line)
	var moved: bool = bool(army.get("moved", false))
	var status: Label = UIStyle.make_label(mil_text("military.army_moved") if moved else mil_text("military.army_ready"), 17, UIStyle.COLOR_DANGER if moved else UIStyle.COLOR_GOOD)
	status.name = "ArmyStatus_" + army_id
	status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(status)
	# R6 §10 — comandante del ejército con retrato (TSB del gobernante por
	# defecto o pool de corte para el comandante asignado).
	var commander_info: Dictionary = _army_commander_info(army_id)
	if not commander_info.is_empty():
		box.add_child(_make_commander_row(army_id, commander_info))
	for uv in units:
		if typeof(uv) != TYPE_DICTIONARY:
			continue
		var unit: Dictionary = uv
		var unit_line: Label = UIStyle.make_label(mil_text("screens.armies.unit_entry", {
			"name": _mil.get_unit_name(str(unit.get("unit_id", ""))),
			"cur": int(unit.get("hp", 0)),
			"max": int(unit.get("hp_max", 1)),
			"morale": int(unit.get("morale", 0)),
		}), 18, UIStyle.COLOR_MUTED, true)
		box.add_child(unit_line)
	box.add_child(UIStyle.make_rule())
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	box.add_child(buttons)
	var move_button: Button = Button.new()
	move_button.name = "MoveArmy_" + army_id
	move_button.text = mil_text("screens.armies.move_button")
	move_button.focus_mode = Control.FOCUS_NONE
	UIStyle.apply_button(move_button, "secondary", true)
	move_button.custom_minimum_size.x = 150
	move_button.pressed.connect(_on_move_pressed.bind(army_id))
	buttons.add_child(move_button)
	var disband_button: Button = Button.new()
	disband_button.name = "DisbandArmy_" + army_id
	disband_button.text = mil_text("screens.armies.disband_button")
	disband_button.focus_mode = Control.FOCUS_NONE
	UIStyle.apply_button(disband_button, "secondary", true)
	disband_button.custom_minimum_size.x = 150
	disband_button.pressed.connect(_on_disband_pressed.bind(army_id))
	buttons.add_child(disband_button)
	return panel


func _make_garrison_row(rid: String, count: int) -> PanelContainer:
	var garrison: Array = _mil.get_garrison(_state.player_faction, rid)
	var counts: Dictionary = {}
	var order: Array = []
	for uv in garrison:
		if typeof(uv) != TYPE_DICTIONARY:
			continue
		var uid: String = str((uv as Dictionary).get("unit_id", ""))
		if not counts.has(uid):
			counts[uid] = 0
			order.append(uid)
		counts[uid] = int(counts[uid]) + 1
	var parts: Array[String] = []
	for uid_var in order:
		parts.append("%d × %s" % [int(counts[uid_var]), _mil.get_unit_name(str(uid_var))])
	var panel: PanelContainer = UIStyle.make_panel(UIStyle.box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER_SOFT, 1, 10, 14, 10))
	panel.name = "GarrisonRow_" + rid
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var line: Label = UIStyle.make_label(mil_text("screens.armies.garrison_line", {
		"region": _state.get_region_name(rid),
		"count": count,
		"units": ", ".join(parts) if not parts.is_empty() else mil_text("screens.armies.no_garrison"),
	}), 19, UIStyle.COLOR_TEXT, true)
	line.name = "GarrisonLine_" + rid
	box.add_child(line)
	var form_button: Button = Button.new()
	form_button.name = "FormArmy_" + rid
	form_button.text = mil_text("screens.armies.form_button", {"region": _state.get_region_name(rid)})
	form_button.focus_mode = Control.FOCUS_NONE
	UIStyle.apply_button(form_button, "primary", true)
	form_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form_button.pressed.connect(_on_form_pressed.bind(rid))
	box.add_child(form_button)
	return panel


# ---------------------------------------------------------------------------
# Handlers
# ---------------------------------------------------------------------------

## Información de quien manda un ejército: comandante asignado (rol de
## presentación `commander`) o el gobernante por defecto (retrato TSB).
func _army_commander_info(army_id: String) -> Dictionary:
	var faction: String = _state.player_faction if _state != null else ""
	var assignment: Dictionary = _dip.call("get_commander_assignment", army_id) if _dip != null else {}
	if not assignment.is_empty():
		var assigned_faction: String = str(assignment.get("faction", faction))
		var person: Dictionary = {}
		if _fam != null:
			var cv: Variant = _fam.call("get_character", assigned_faction, str(assignment.get("character", "")))
			if typeof(cv) == TYPE_DICTIONARY:
				person = cv
		if person.is_empty():
			person = {"name": str(assignment.get("name", "")), "role": "commander", "command": int(assignment.get("command", 0))}
		return {
			"person": person,
			"context": "commander",
			"tsb_path": "",
			"faction": assigned_faction,
			"name": str(assignment.get("name", "")),
			"command": int(assignment.get("command", 0)),
		}
	var ruler: Dictionary = {}
	if _fam != null:
		var rv: Variant = _fam.call("get_ruler", faction)
		if typeof(rv) == TYPE_DICTIONARY:
			ruler = rv
	if ruler.is_empty():
		return {}
	return {
		"person": ruler,
		"context": "ruler",
		"tsb_path": str(_mil.get_commander_portrait_path(faction)) if _mil != null else "",
		"faction": faction,
		"name": str(ruler.get("name", "")),
		"command": int(_mil.get_commander_command(faction)) if _mil != null else int(ruler.get("command", 0)),
	}


func _make_commander_row(army_id: String, info: Dictionary) -> HBoxContainer:
	var faction: String = str(info.get("faction", _state.player_faction))
	var person: Dictionary = info.get("person", {}) if typeof(info.get("person", {})) == TYPE_DICTIONARY else {}
	var context_role: String = str(info.get("context", "commander"))
	var person_name: String = str(info.get("name", person.get("name", "")))
	var tooltip: String = fam_text("screens.family.portrait_alt", {"name": person_name})
	var accent: Color = _state.get_faction_color(faction) if _state != null and _state.factions.has(faction) else Color(0, 0, 0, 0)
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "ArmyCommanderRow_" + army_id
	row.add_theme_constant_override("separation", 12)
	var frame: PanelContainer = null
	var tsb_path: String = str(info.get("tsb_path", ""))
	if tsb_path != "":
		var tsb_texture: Texture2D = Portraits.load_texture(tsb_path)
		if tsb_texture != null:
			frame = Portraits.make_texture_frame(tsb_texture, 96, "ArmyCommanderPortrait_" + army_id, "PortraitTexture", tooltip, accent)
			frame.set_meta("court_portrait_path", tsb_path)
			frame.set_meta("court_pool_role", "")
			frame.set_meta("court_portrait_faction", faction)
	if frame == null:
		frame = Portraits.make_portrait_frame(faction, person, context_role, 96, "ArmyCommanderPortrait_" + army_id, "PortraitTexture", tooltip, accent)
	row.add_child(frame)
	var text_box: VBoxContainer = VBoxContainer.new()
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_box.add_theme_constant_override("separation", 2)
	row.add_child(text_box)
	var command_label: Label = UIStyle.make_label(mil_text("military.commander_line", {
		"name": person_name,
		"command": int(info.get("command", 0)),
	}), 20, UIStyle.COLOR_TEXT, true)
	command_label.name = "ArmyCommanderLabel_" + army_id
	text_box.add_child(command_label)
	var role_text: String = fam_text("family.tree.ruler_title") if context_role == "ruler" else dip_text("screens.governors.commander_title")
	text_box.add_child(UIStyle.make_label(role_text, 15, UIStyle.COLOR_GOLD, true))
	return row

func _on_form_pressed(rid: String) -> void:
	if _mil == null or _state == null:
		return
	var res: Dictionary = _mil.form_army(_state.player_faction, rid)
	if bool(res.get("ok", false)):
		var message: String = mil_text("screens.armies.form_ok", {
			"army": str(res.get("army_id", "")),
			"region": _state.get_region_name(rid),
			"units": int(res.get("units", 0)),
		})
		ui.go_to("armies", {"message": message, "message_ok": true})
		return
	ui.go_to("armies", {"message": mil_error(str(res.get("reason", "invalid_argument"))), "message_ok": false})


func _on_disband_pressed(army_id: String) -> void:
	if _mil == null or _state == null:
		return
	var army: Dictionary = _mil.get_army(army_id)
	var region_id: String = str(army.get("region", ""))
	var res: Dictionary = _mil.disband_army(_state.player_faction, army_id)
	if bool(res.get("ok", false)):
		var message: String = mil_text("screens.armies.disband_ok", {
			"army": army_id,
			"region": _state.get_region_name(str(res.get("region_id", region_id))),
		})
		ui.go_to("armies", {"message": message, "message_ok": true})
		return
	ui.go_to("armies", {"message": mil_error(str(res.get("reason", "invalid_argument"))), "message_ok": false})


func _on_move_pressed(army_id: String) -> void:
	ui.go_to("army_move", {"army_id": army_id})


func _on_back_pressed() -> void:
	ui.go_to("council", {"ministry": "military"})


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _sort_regions(a: Variant, b: Variant) -> bool:
	var capital: String = str(_state.get_faction(_state.player_faction).get("capital", ""))
	if str(a) == capital:
		return true
	if str(b) == capital:
		return false
	return _state.get_region_name(str(a)).naturalnocasecmp_to(_state.get_region_name(str(b))) < 0
