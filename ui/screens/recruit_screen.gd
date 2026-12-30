extends BaseScreen
## R3–R7 — Reclutar tropas: región propia, 17 unidades, coste oro/PG.
## R7 §6 — Hasta 4 batallones por provincia y trimestre de juego; cada fila de
## unidad muestra su sprite aprobado, coste, cuántos batallones tengo de ese
## tipo (ejércitos + guarniciones) y cuántos puedo reclutar aún en la
## provincia/trimestre. Toda la UI lee del motor `Military`; las etiquetas R7
## nuevas son internas (no se edita es.json).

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
	var max_qty: int = _cfg_int("recruitment.max_per_order", 4)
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
	# R7 §6: subtítulo interno (4 batallones/provincia/trimestre y 1 PG por lote).
	title_box.add_child(UIStyle.make_label("Regiones propias · hasta 4 batallones por provincia y trimestre · 1 PG por lote · coste = factor × M × 15 oro", 21, UIStyle.COLOR_MUTED))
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
		var used: int = _mil.get_recruit_used(faction_id, _region_id)
		var limit: int = _mil.get_recruit_limit()
		region_line_text = "%s · %s · guarnición %d/%d · reclutados %d/%d este trimestre (quedan %d)" % [
			_state.get_region_name(_region_id), terrain_text,
			_mil.get_garrison_count(faction_id, _region_id), int(_cfg_int("recruitment.max_garrison_per_region", 6)),
			used, limit, maxi(0, limit - used),
		]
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
	units_box.add_child(UIStyle.make_label("Selecciona una región propia y una unidad. Cada lote cuesta 1 PG y hasta 4 batallones; el total por provincia y trimestre es 4 (el 5.º se rechaza).", 18, UIStyle.COLOR_MUTED, true))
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
	var counts: Dictionary = _mil.get_battalion_counts(faction_id)
	var remaining: int = _mil.get_recruit_remaining(faction_id, _region_id) if _region_id != "" else 0
	for uid_var in unit_ids:
		rows.add_child(_make_unit_row(str(uid_var), counts, remaining))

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
	var selected_row: HBoxContainer = HBoxContainer.new()
	selected_row.add_theme_constant_override("separation", 12)
	order_box.add_child(selected_row)
	var selected_sprite: Control = _make_sprite(_unit_id, 84)
	selected_sprite.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	selected_row.add_child(selected_sprite)
	var selected_name: Label = UIStyle.make_label(str(selected_unit.get("name", _unit_id)), 30, UIStyle.COLOR_TEXT, true)
	selected_name.name = "RecruitSelectedUnit"
	selected_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selected_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	selected_row.add_child(selected_name)
	if not selected_unit.is_empty():
		order_box.add_child(UIStyle.make_label("Ataque %d · Defensa %d · Miembros %d/%d · Moral %d · Entrenamiento %d" % [
			int(selected_unit.get("attack", 0)), int(selected_unit.get("defense", 0)),
			_mil.get_members_per_unit(), _mil.get_members_per_unit(),
			int(selected_unit.get("morale", 0)), int(selected_unit.get("training", 0)),
		], 17, UIStyle.COLOR_MUTED, true))
		var sel_counts: Dictionary = counts.get(_unit_id, {}) if typeof(counts.get(_unit_id, {})) == TYPE_DICTIONARY else {}
		order_box.add_child(UIStyle.make_label("Tienes %d batallones de este tipo (%d en ejércitos · %d en guarniciones)." % [
			int(sel_counts.get("total", 0)), int(sel_counts.get("armies", 0)), int(sel_counts.get("garrisons", 0)),
		], 17, UIStyle.COLOR_TEXT, true))
		if str(selected_unit.get("type", "")) == "ranged" or str(selected_unit.get("type", "")) == "artillery":
			order_box.add_child(UIStyle.make_label("Arqueros/artillería: 40 flechas por batallón; consumen 5 por volea (N3) y 20 por batalla (N1/N2); sin flechas ×0,5. Armería en Ejércitos.", 15, UIStyle.COLOR_MUTED, true))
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

## Sprite aprobado del pack con fallback sin generar arte.
func _make_sprite(unit_id: String, size_px: int) -> Control:
	var tex: Texture2D = _mil.get_unit_texture(unit_id)
	if tex != null:
		var tr: TextureRect = TextureRect.new()
		tr.name = "UnitSprite_" + unit_id
		tr.texture = tex
		tr.custom_minimum_size = Vector2(size_px, size_px)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return tr
	var fallback: PanelContainer = UIStyle.make_panel(UIStyle.box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER_SOFT, 1, 4, 4, 4))
	fallback.name = "UnitSpriteFallback_" + unit_id
	fallback.custom_minimum_size = Vector2(size_px, size_px)
	var ch: Label = UIStyle.make_label(_mil.get_unit_name(unit_id).substr(0, 1).to_upper(), 18, UIStyle.COLOR_MUTED, false)
	ch.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ch.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fallback.add_child(ch)
	return fallback


func _make_unit_row(uid: String, counts: Dictionary, remaining: int) -> PanelContainer:
	var unit: Dictionary = _mil.get_unit(uid)
	var cost: Dictionary = _mil.get_recruit_cost(uid)
	var selected: bool = uid == _unit_id
	var row: PanelContainer = UIStyle.make_panel(UIStyle.box(
		Color("#28414f") if selected else UIStyle.COLOR_PANEL_ALT,
		UIStyle.COLOR_GOLD if selected else UIStyle.COLOR_BORDER_SOFT,
		1, 10, 12, 7))
	row.name = "RecruitUnitRow_" + uid
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var outer: HBoxContainer = HBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	row.add_child(outer)
	outer.add_child(_make_sprite(uid, 58))
	var box: VBoxContainer = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 1)
	outer.add_child(box)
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
	# R7 §5: miembros del batallón (200), no salud en %.
	var stats: Label = UIStyle.make_label("Ataque %d · Defensa %d · Miembros %d/%d · Moral %d · Entrenamiento %d" % [
		int(unit.get("attack", 0)), int(unit.get("defense", 0)),
		_mil.get_members_per_unit(), _mil.get_members_per_unit(),
		int(unit.get("morale", 0)), int(unit.get("training", 0)),
	], 16, UIStyle.COLOR_MUTED, true)
	stats.name = "RecruitUnitStats_" + uid
	box.add_child(stats)
	# R7 §6: conteo real por tipo (ejércitos + guarniciones) y plazas restantes.
	var c: Dictionary = counts.get(uid, {}) if typeof(counts.get(uid, {})) == TYPE_DICTIONARY else {}
	var count_label: Label = UIStyle.make_label("Tienes %d batallones de este tipo (%d en ejércitos · %d en guarniciones) · puedes reclutar %d más en esta provincia/trimestre" % [
		int(c.get("total", 0)), int(c.get("armies", 0)), int(c.get("garrisons", 0)), remaining,
	], 15, UIStyle.COLOR_GOLD if int(c.get("total", 0)) > 0 else UIStyle.COLOR_MUTED, true)
	count_label.name = "RecruitUnitCount_" + uid
	box.add_child(count_label)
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
	for i in range(garrison.size()):
		if typeof(garrison[i]) != TYPE_DICTIONARY:
			continue
		var inst: Dictionary = garrison[i]
		var row: HBoxContainer = HBoxContainer.new()
		row.name = "RecruitGarrisonEntry_%d" % i
		row.add_theme_constant_override("separation", 8)
		var uid: String = str(inst.get("unit_id", ""))
		row.add_child(_make_sprite(uid, 30))
		var label: Label = UIStyle.make_label("%s · %d/%d · moral %d" % [
			_mil.get_unit_name(uid), _mil.get_unit_members(inst), _mil.get_members_per_unit(), int(inst.get("morale", 0)),
		], 19, UIStyle.COLOR_TEXT, true)
		label.name = "RecruitGarrisonLabel_%d" % i
		label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(label)
		_garrison_box.add_child(row)


# ---------------------------------------------------------------------------
# Handlers
# ---------------------------------------------------------------------------

func _on_region_pressed(rid: String) -> void:
	ui.go_to("recruit", {"region": rid, "unit": _unit_id, "qty": _current_qty()})


func _on_unit_pressed(uid: String) -> void:
	ui.go_to("recruit", {"region": _region_id, "unit": uid, "qty": _current_qty()})


func _on_qty_changed(value: float) -> void:
	_qty = clampi(int(round(value)), 1, int(_cfg_int("recruitment.max_per_order", 4)))
	_refresh_order_labels()


func _on_recruit_pressed() -> void:
	if _mil == null or _state == null or _region_id == "" or _unit_id == "":
		return
	var qty: int = _current_qty()
	var res: Dictionary = _mil.recruit(_state.player_faction, _region_id, _unit_id, qty)
	if bool(res.get("ok", false)):
		var message: String = "%s Quedan %d plazas en %s este trimestre." % [
			mil_text("screens.recruit.order_ok", {
				"qty": int(res.get("qty", qty)),
				"unit": _mil.get_unit_name(_unit_id),
				"region": _state.get_region_name(_region_id),
				"gold": int(res.get("gold", 0)),
			}),
			int(res.get("remaining", 0)), _state.get_region_name(_region_id),
		]
		ui.go_to("recruit", {"region": _region_id, "unit": _unit_id, "qty": 1, "message": message, "message_ok": true})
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
	var faction_id: String = _state.player_faction
	var garrison: int = _mil.get_garrison_count(faction_id, _region_id) if _region_id != "" else 0
	var used: int = _mil.get_recruit_used(faction_id, _region_id) if _region_id != "" else 0
	var limit: int = _mil.get_recruit_limit()
	var remaining: int = _mil.get_recruit_remaining(faction_id, _region_id) if _region_id != "" else 0
	if is_instance_valid(_cost_label):
		_cost_label.text = "Coste: %d oro + 1 PG · guarnición %d/%d · plazas %d/%d (quedan %d)" % [
			gold, garrison, int(_cfg_int("recruitment.max_garrison_per_region", 6)), used, limit, remaining,
		]
	if is_instance_valid(_recruit_button):
		_recruit_button.disabled = remaining <= 0 or _qty > remaining or _region_id == "" or _unit_id == ""
		if remaining <= 0:
			_recruit_button.text = "Límite alcanzado este trimestre (%d/%d)" % [used, limit]
		elif _qty > remaining:
			_recruit_button.text = "Solo quedan %d plazas este trimestre" % remaining
		else:
			_recruit_button.text = mil_text("screens.recruit.button", {"qty": _qty})
	if is_instance_valid(_qty_spin):
		_qty_spin.max_value = int(_cfg_int("recruitment.max_per_order", 4))


func _current_qty() -> int:
	if is_instance_valid(_qty_spin):
		return clampi(int(round(_qty_spin.value)), 1, int(_cfg_int("recruitment.max_per_order", 4)))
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
