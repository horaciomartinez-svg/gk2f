extends BaseScreen
## R3–R7 — Ejércitos del reino: ejércitos propios con batallones de 200
## soldados (tipo · N_actual/200 · moral · estado), poder, guarniciones por
## región y órdenes Formar (1 PG) / Disolver (1 PG) / Mover.
## R5 §10 — Cada ejército muestra el retrato de quien lo manda: el comandante
## asignado (pool de corte, contexto `commander`) o, si no hay asignación, el
## gobernante (retrato TSB vía `get_commander_portrait_path`, con fallback pool).
## R7 §5–§7 — Batallones con sprite + soldados/200 + entrenamiento; botones
## Entrenar (40 oro + 1 PG) y Armería/Flechas (+20 por 25 oro); resumen de
## fuerzas por tipo (ejércitos + guarniciones). Etiquetas R7 internas (no se
## edita es.json).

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
	armies_box.add_theme_constant_override("separation", 8)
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
	armies_box.add_child(UIStyle.make_label(
		"Cada batallón = 200 soldados. Entrenar: 40 oro + 1 PG → +8 entrenamiento y +6 moral (+0,4 % de poder/daño por punto sobre la base del tipo, máx. +20 %). Armería: +20 flechas por 25 oro (máx. 100); sin flechas, los arqueros combaten a ×0,5.",
		16, UIStyle.COLOR_MUTED, true))
	var forces_row: VBoxContainer = _make_forces_row()
	forces_row.name = "ArmyForcesRow"
	armies_box.add_child(forces_row)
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

## R7 §6: resumen "TUS FUERZAS" con sprite + nº de batallones por tipo (conteo
## real en ejércitos + guarniciones) y total de soldados.
func _make_forces_row() -> VBoxContainer:
	var outer: VBoxContainer = VBoxContainer.new()
	outer.add_theme_constant_override("separation", 4)
	var row: HFlowContainer = HFlowContainer.new()
	row.name = "ArmyForceChips"
	row.add_theme_constant_override("h_separation", 10)
	row.add_theme_constant_override("v_separation", 4)
	var counts: Dictionary = _mil.get_battalion_counts(_state.player_faction)
	var total_battalions: int = 0
	for uid in counts.keys():
		total_battalions += int((counts[uid] as Dictionary).get("total", 0))
	var total_soldiers: int = 0
	for av in _mil.get_armies(_state.player_faction):
		total_soldiers += int(_mil.get_army_soldiers(av).get("cur", 0))
	for rid_v in _mil.get_owned_region_ids(_state.player_faction):
		for uv in _mil.get_garrison(_state.player_faction, str(rid_v)):
			total_soldiers += _mil.get_unit_members(uv)
	var title: Label = UIStyle.make_label("TUS FUERZAS · %d batallones · %d soldados" % [total_battalions, total_soldiers], 16, UIStyle.COLOR_GOLD, false)
	title.name = "ForceSummaryLabel"
	outer.add_child(title)
	if total_battalions == 0:
		var none: Label = UIStyle.make_label("Sin tropas todavía", 16, UIStyle.COLOR_MUTED)
		outer.add_child(none)
		return outer
	var ids: Array = counts.keys()
	ids.sort()
	for uid_v in ids:
		var uid: String = str(uid_v)
		var c: Dictionary = counts[uid]
		var chip: HBoxContainer = HBoxContainer.new()
		chip.name = "ForceChip_" + uid
		chip.add_theme_constant_override("separation", 4)
		chip.tooltip_text = "%s · %d en ejércitos · %d en guarniciones" % [_mil.get_unit_name(uid), int(c.get("armies", 0)), int(c.get("garrisons", 0))]
		chip.add_child(_make_sprite(uid, 34))
		var cl: Label = UIStyle.make_label("×%d" % int(c.get("total", 0)), 18, UIStyle.COLOR_TEXT, false)
		cl.name = "ForceCount_" + uid
		cl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		chip.add_child(cl)
		row.add_child(chip)
	outer.add_child(row)
	return outer


## Sprite aprobado del pack con fallback (sin generar arte): si falta el PNG,
## muestra un recuadro con la inicial del tipo.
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
	fallback.tooltip_text = _mil.get_unit_name(unit_id)
	var ch: Label = UIStyle.make_label(_mil.get_unit_name(unit_id).substr(0, 1).to_upper(), 16, UIStyle.COLOR_MUTED, false)
	ch.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ch.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fallback.add_child(ch)
	return fallback


func _make_army_entry(army_value: Variant) -> PanelContainer:
	var army: Dictionary = army_value
	var army_id: String = str(army.get("id", ""))
	var region_id: String = str(army.get("region", ""))
	var units: Array = army.get("units", []) if typeof(army.get("units", [])) == TYPE_ARRAY else []
	var soldiers: Dictionary = _mil.get_army_soldiers(army)
	var power: float = _mil.get_army_power(army, region_id, false, "N1")
	var panel: PanelContainer = UIStyle.make_panel(UIStyle.box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_BORDER_SOFT, 1, 12, 18, 12))
	panel.name = "ArmyEntry_" + army_id
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	box.add_child(head)
	# R7 §5: conteo real — nº de batallones y soldados actuales/máximos
	# (cada batallón = 200; 3 batallones = 600/600).
	var line: Label = UIStyle.make_label("%s · %s · %d batallones · %d/%d soldados · poder %.2f" % [
		army_id, _state.get_region_name(region_id), units.size(),
		int(soldiers.get("cur", 0)), int(soldiers.get("max", 0)), power,
	], 21, UIStyle.COLOR_TEXT, true)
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
	for i in range(units.size()):
		if typeof(units[i]) != TYPE_DICTIONARY:
			continue
		box.add_child(_make_battalion_row(army_id, i, units[i], moved))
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


## R7 §5–§7: fila de batallón: sprite + «tipo · N/200 · moral · estado» +
## entrenamiento/bonus/flechas + botones Entrenar y Armería.
func _make_battalion_row(army_id: String, idx: int, unit: Dictionary, army_moved: bool) -> HBoxContainer:
	var uid: String = str(unit.get("unit_id", ""))
	var unit_def: Dictionary = _mil.get_unit(uid)
	var hp: int = int(unit.get("hp", 0))
	var members: int = _mil.get_unit_members(unit)
	var per: int = _mil.get_members_per_unit()
	var morale: int = int(unit.get("morale", 0))
	var state_text: String = "baja" if hp <= 0 else ("movido" if army_moved else "listo")
	var is_ranged: bool = _mil._unit_is_ammo_type(unit_def)
	var ammo: int = _mil._unit_ammo_value(unit, unit_def)
	var ammo_max: int = _mil._unit_ammo_max(unit_def)
	if is_ranged and hp > 0 and ammo <= 0:
		state_text = "sin flechas"
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "BattalionRow_%s_%d" % [army_id, idx]
	row.add_theme_constant_override("separation", 10)
	row.add_child(_make_sprite(uid, 46))
	var text_box: VBoxContainer = VBoxContainer.new()
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.add_theme_constant_override("separation", 0)
	row.add_child(text_box)
	var main_line: Label = UIStyle.make_label("%s · %d/%d · moral %d · %s" % [
		_mil.get_unit_name(uid), members, per, morale, state_text,
	], 18, UIStyle.COLOR_MUTED if hp <= 0 else UIStyle.COLOR_TEXT, true)
	main_line.name = "BattalionLine_%s_%d" % [army_id, idx]
	text_box.add_child(main_line)
	var training: int = _mil._unit_training_value(unit, unit_def)
	var base_training: int = _mil._unit_def_training(unit_def)
	var bonus_pct: float = _mil._unit_training_bonus(unit, unit_def) * 100.0
	var stats_text: String = "Entrenamiento %d (base %d) · bonus poder/daño +%.1f %%" % [training, base_training, bonus_pct]
	if is_ranged:
		stats_text += " · flechas %d/%d" % [ammo, ammo_max]
		if hp > 0 and ammo <= 0:
			stats_text += " (×0,5)"
	var stats_line: Label = UIStyle.make_label(stats_text, 15, UIStyle.COLOR_GOLD if (is_ranged and ammo <= 0 and hp > 0) else UIStyle.COLOR_MUTED, true)
	stats_line.name = "BattalionStats_%s_%d" % [army_id, idx]
	text_box.add_child(stats_line)
	# Botón Entrenar (1 uso por batallón y trimestre; 40 oro + 1 PG).
	var train_cost: int = _mil._cfg_int("training.gold_cost", 40)
	var train_pg: int = _mil._cfg_int("training.pg_cost", 1)
	var train_button: Button = Button.new()
	train_button.name = "TrainUnit_%s_%d" % [army_id, idx]
	train_button.focus_mode = Control.FOCUS_NONE
	train_button.custom_minimum_size.x = 190
	var train_order: String = "%s%s:%d" % [str(_mil._cfg("training.order_prefix", "military_train:")), army_id, idx]
	var trained_this_quarter: bool = _engine != null and _engine.is_order_used(train_order)
	var max_training: int = _mil._cfg_int("training.max_training", 100)
	if hp <= 0:
		train_button.text = "Sin efectivos"
		train_button.disabled = true
	elif trained_this_quarter:
		train_button.text = "Entrenado este trimestre"
		train_button.disabled = true
	elif training >= max_training:
		train_button.text = "Entrenamiento al máximo"
		train_button.disabled = true
	else:
		train_button.text = "Entrenar · %d oro + %d PG" % [train_cost, train_pg]
		train_button.tooltip_text = "+%d entrenamiento, +%d moral. +0,4 %% poder/daño por punto sobre la base (máx. +20 %%). 1 uso por batallón y trimestre." % [
			_mil._cfg_int("training.training_gain", 8), _mil._cfg_int("training.morale_gain", 6)]
	UIStyle.apply_button(train_button, "primary", true)
	train_button.pressed.connect(_on_train_pressed.bind(army_id, idx))
	row.add_child(train_button)
	# Botón Armería (solo proyectiles): +20 flechas por 25 oro.
	if is_ranged:
		var pack_gold: int = _mil._cfg_int("armory.gold_cost_per_pack", 25)
		var pack_arrows: int = _mil._cfg_int("armory.arrows_per_pack", 20)
		var buy_button: Button = Button.new()
		buy_button.name = "BuyAmmo_%s_%d" % [army_id, idx]
		buy_button.focus_mode = Control.FOCUS_NONE
		buy_button.custom_minimum_size.x = 175
		if ammo >= ammo_max:
			buy_button.text = "Flechas al máximo"
			buy_button.disabled = true
		elif hp <= 0:
			buy_button.text = "Sin efectivos"
			buy_button.disabled = true
		else:
			buy_button.text = "Flechas +%d · %d oro" % [pack_arrows, pack_gold]
			buy_button.tooltip_text = "Armería: repone +%d flechas (máx. %d) por %d oro. Sin flechas, los arqueros combaten a ×0,5." % [pack_arrows, ammo_max, pack_gold]
		UIStyle.apply_button(buy_button, "secondary", true)
		buy_button.pressed.connect(_on_buy_ammo_pressed.bind(army_id, idx))
		row.add_child(buy_button)
	return row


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
	# R7 §6: sprites de los tipos presentes en la guarnición.
	var sprites: HBoxContainer = HBoxContainer.new()
	sprites.name = "GarrisonSprites_" + rid
	sprites.add_theme_constant_override("separation", 6)
	for uid_var in order:
		var uid: String = str(uid_var)
		sprites.add_child(_make_sprite(uid, 34))
		var cl: Label = UIStyle.make_label("×%d" % int(counts[uid_var]), 16, UIStyle.COLOR_MUTED, false)
		cl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sprites.add_child(cl)
	box.add_child(sprites)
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

func _on_train_pressed(army_id: String, idx: int) -> void:
	if _mil == null or _state == null:
		return
	var res: Dictionary = _mil.train_unit(_state.player_faction, army_id, idx)
	if bool(res.get("ok", false)):
		var message: String = "Entrenado %s en %s: entrenamiento %d→%d, moral %d→%d (bonus de poder/daño +%.1f %% → +%.1f %%). Coste: %d oro + %d PG." % [
			_mil.get_unit_name(str(res.get("unit_id", ""))), army_id,
			int(res.get("training_before", 0)), int(res.get("training_after", 0)),
			int(res.get("morale_before", 0)), int(res.get("morale_after", 0)),
			float(res.get("power_bonus_before", 0.0)) * 100.0, float(res.get("power_bonus_after", 0.0)) * 100.0,
			int(res.get("gold", 0)), int(res.get("pg_cost", 0)),
		]
		ui.go_to("armies", {"message": message, "message_ok": true})
		return
	ui.go_to("armies", {"message": mil_error(str(res.get("reason", "invalid_argument"))), "message_ok": false})


func _on_buy_ammo_pressed(army_id: String, idx: int) -> void:
	if _mil == null or _state == null:
		return
	var res: Dictionary = _mil.buy_ammo(_state.player_faction, army_id, idx)
	if bool(res.get("ok", false)):
		var message: String = "Armería · %s en %s: flechas %d→%d/%d por %d oro." % [
			_mil.get_unit_name(str(res.get("unit_id", ""))), army_id,
			int(res.get("ammo_before", 0)), int(res.get("ammo_after", 0)), int(res.get("ammo_max", 0)), int(res.get("gold", 0)),
		]
		ui.go_to("armies", {"message": message, "message_ok": true})
		return
	ui.go_to("armies", {"message": mil_error(str(res.get("reason", "invalid_argument"))), "message_ok": false})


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
