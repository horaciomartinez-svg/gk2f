extends BaseScreen
## R3 — Batalla: informe N1/N2 (rondas, bajas, ocupación, botín, prestigio) y
## tablero táctico N3 4×3 (12 tiles con arte TSB, sprites animados, comandos).
## En N3 el estado vive en `State.military.battle`; la pantalla se reconstruye
## tras cada orden (ui.go_to("battle")) hasta que el motor cierra la batalla.

const MILITARY_PATH := "res://content/tsb/data/military.json"

var _mil: MilitarySystem
var _state: GameState
var _cfg: Dictionary = {}
var _mode: String = "no_battle"
var _report: Dictionary = {}
var _battle: Dictionary = {}
var _selected_unit: int = -1
var _attack_mode: bool = false
var _message: String = ""
var _message_ok: bool = true
var _unit_sprites: Dictionary = {}
var _tile_count: int = 0
var _smoke_overlay: R5BattleSmoke = null


func get_help_context() -> String:
	return "battle"


func build() -> void:
	_mil = self.mil()
	_state = get_node_or_null("/root/State") as GameState
	_cfg = _load_military_cfg()
	if _mil == null or _state == null:
		return
	_selected_unit = int(params.get("selected_unit", -1))
	_attack_mode = bool(params.get("attack_mode", false))
	_message = str(params.get("message", ""))
	_message_ok = bool(params.get("message_ok", true))
	_report = {}
	_battle = {}
	_unit_sprites = {}
	_tile_count = 0
	_smoke_overlay = null
	var report_value: Variant = params.get("report", {})
	if typeof(report_value) == TYPE_DICTIONARY and not (report_value as Dictionary).is_empty():
		_report = report_value
	elif _mil.has_active_battle():
		_battle = _mil.get_battle()
	else:
		var last_battle: Dictionary = _mil.get_last_battle()
		if not last_battle.is_empty():
			_report = last_battle
	if not _report.is_empty():
		_mode = "report"
	elif not _battle.is_empty():
		_mode = "tactical"
	else:
		_mode = "no_battle"

	var margin: MarginContainer = make_root_margin(104, 36, 36, 28)
	var page: VBoxContainer = VBoxContainer.new()
	page.name = "BattlePage"
	page.add_theme_constant_override("separation", 10)
	margin.add_child(page)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	page.add_child(header)
	var title_box: VBoxContainer = VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 2)
	header.add_child(title_box)
	title_box.add_child(UIStyle.make_label(mil_text("screens.battle.title"), 42, UIStyle.COLOR_TEXT))
	var subtitle_text: String = _subtitle_text()
	if subtitle_text != "":
		var subtitle: Label = UIStyle.make_label(subtitle_text, 21, UIStyle.COLOR_MUTED, true)
		subtitle.name = "BattleSubtitle"
		title_box.add_child(subtitle)
	var header_spacer: Control = Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	var help_button: Button = make_help_button("battle", "?")
	help_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(help_button)

	if _message != "":
		var feedback: Label = UIStyle.make_label(_message, 21, UIStyle.COLOR_GOOD if _message_ok else UIStyle.COLOR_DANGER, true)
		feedback.name = "BattleFeedback"
		feedback.add_theme_color_override("font_outline_color", Color(0.04, 0.07, 0.1, 0.9))
		feedback.add_theme_constant_override("outline_size", 4)
		page.add_child(feedback)

	if _mode == "tactical":
		_build_tactical_body(page)
	elif _mode == "report":
		_build_report_body(page)
	else:
		_build_no_battle_body(page)


func _subtitle_text() -> String:
	if _mode == "tactical":
		return mil_text("screens.battle.subtitle", {
			"region": str(_battle.get("region_name", "")),
			"attacker": _state.get_faction_name(str(_battle.get("attacker", ""))),
			"defender": _state.get_faction_name(str(_battle.get("defender", ""))),
			"battle_name": mil_text("battles.types.n3"),
		})
	if _mode == "report":
		var btype: String = str(_report.get("type", "N1"))
		return mil_text("screens.battle.subtitle", {
			"region": str(_report.get("region_name", "")),
			"attacker": str(_report.get("attacker_name", _state.get_faction_name(str(_report.get("attacker", ""))))),
			"defender": str(_report.get("defender_name", _state.get_faction_name(str(_report.get("defender", ""))))),
			"battle_name": mil_text("battles.types." + btype.to_lower()),
		})
	return ""


# ---------------------------------------------------------------------------
# Sin batalla
# ---------------------------------------------------------------------------

func _build_no_battle_body(page: VBoxContainer) -> void:
	var center: CenterContainer = CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(center)
	var panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER, 1, 16, 36))
	panel.custom_minimum_size = Vector2(760, 0)
	center.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	panel.add_child(box)
	var message: Label = UIStyle.make_label(mil_text("screens.battle.no_battle"), 30, UIStyle.COLOR_TEXT, true)
	message.name = "BattleNoBattle"
	box.add_child(message)
	var actions: HBoxContainer = HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(actions)
	var continue_button: Button = Button.new()
	continue_button.name = "BattleContinueButton"
	continue_button.text = mil_text("screens.battle.continue_button")
	UIStyle.apply_button(continue_button, "primary", false)
	continue_button.custom_minimum_size.x = 240
	continue_button.pressed.connect(_on_continue_pressed)
	actions.add_child(continue_button)


# ---------------------------------------------------------------------------
# Informe N1/N2 (y resultado N3 desde last_battle)
# ---------------------------------------------------------------------------

func _build_report_body(page: VBoxContainer) -> void:
	var faction_id: String = _state.player_faction
	var attacker: String = str(_report.get("attacker", ""))
	var defender: String = str(_report.get("defender", ""))
	var attacker_won: bool = bool(_report.get("attacker_won", false))
	var winner: String = str(_report.get("winner", attacker if attacker_won else defender))
	var loser: String = defender if winner == attacker else attacker
	var btype: String = str(_report.get("type", "N1"))
	var region_id: String = str(_report.get("region_id", ""))
	var region_name: String = str(_report.get("region_name", _state.get_region_name(region_id)))
	var winner_name: String = _state.get_faction_name(winner)
	var loser_name: String = _state.get_faction_name(loser)
	var attacker_name: String = str(_report.get("attacker_name", _state.get_faction_name(attacker)))
	var defender_name: String = str(_report.get("defender_name", _state.get_faction_name(defender)))
	var own_won: bool = attacker_won if attacker == faction_id else (not attacker_won if defender == faction_id else attacker_won)
	var attacker_losses: int = int(_report.get("attacker_losses", 0))
	var defender_losses: int = int(_report.get("defender_losses", 0))
	var round_count: int = int(_report.get("round_count", 0))
	var rounds: Array = _report.get("rounds", []) if typeof(_report.get("rounds", [])) == TYPE_ARRAY else []

	var content: HBoxContainer = HBoxContainer.new()
	content.add_theme_constant_override("separation", 22)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(content)

	var main_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_GOLD_DARK if own_won else UIStyle.COLOR_BORDER, 1, 16, 26))
	main_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(main_panel)
	var main_box: VBoxContainer = VBoxContainer.new()
	main_box.add_theme_constant_override("separation", 8)
	main_panel.add_child(main_box)
	main_box.add_child(UIStyle.make_label(mil_text("screens.battle.result_title").to_upper(), 14, UIStyle.COLOR_GOLD))
	var result_title_text: String = mil_text("battles.victory", {"faction": winner_name}) if attacker_won else mil_text("battles.defeat", {"faction": loser_name})
	var result_title: Label = UIStyle.make_label(result_title_text, 46, UIStyle.COLOR_GOOD if own_won else UIStyle.COLOR_DANGER, true)
	result_title.name = "BattleResultTitle"
	main_box.add_child(result_title)
	var casualties: Label = UIStyle.make_label(mil_text("battles.casualties", {"attacker_losses": attacker_losses, "defender_losses": defender_losses}), 22, UIStyle.COLOR_TEXT, true)
	casualties.name = "BattleCasualties"
	main_box.add_child(casualties)
	var result_line: Label = UIStyle.make_label(mil_text("screens.battle.result_line", {"attacker_losses": attacker_losses, "defender_losses": defender_losses, "rounds": round_count}), 20, UIStyle.COLOR_GOLD, true)
	result_line.name = "BattleResultLine"
	main_box.add_child(result_line)
	main_box.add_child(UIStyle.make_rule())

	# Ronda a ronda (N1/N2) o crónica de comandos (N3).
	var rounds_scroll: ScrollContainer = ScrollContainer.new()
	rounds_scroll.name = "BattleRoundsScroll"
	rounds_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rounds_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rounds_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rounds_scroll.custom_minimum_size.y = 120
	main_box.add_child(rounds_scroll)
	var rounds_box: VBoxContainer = VBoxContainer.new()
	rounds_box.name = "BattleRoundsList"
	rounds_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rounds_box.add_theme_constant_override("separation", 4)
	rounds_scroll.add_child(rounds_box)
	if not rounds.is_empty():
		for rv in rounds:
			if typeof(rv) != TYPE_DICTIONARY:
				continue
			var round_data: Dictionary = rv
			var rn: int = int(round_data.get("round", 0))
			var heading: Label = UIStyle.make_label(mil_text("battles.round_heading", {"round": rn}), 17, UIStyle.COLOR_GOLD)
			heading.name = "BattleRoundHeading_%d" % rn
			rounds_box.add_child(heading)
			var line: Label = UIStyle.make_label(mil_text("battles.round_line", {
				"round": rn,
				"attacker_power": "%.2f" % float(round_data.get("attacker_power", 0.0)),
				"defender_power": "%.2f" % float(round_data.get("defender_power", 0.0)),
				"attacker_losses": int(round_data.get("attacker_losses", 0)),
				"defender_losses": int(round_data.get("defender_losses", 0)),
			}), 18, UIStyle.COLOR_TEXT, true)
			line.name = "BattleRound_%d" % rn
			rounds_box.add_child(line)
			var morale_line: Label = UIStyle.make_label("%s %.0f · %s %.0f" % [
				mil_text("battles.attacker"), float(round_data.get("attacker_morale", 0.0)),
				mil_text("battles.defender"), float(round_data.get("defender_morale", 0.0)),
			], 15, UIStyle.COLOR_MUTED, true)
			morale_line.name = "BattleRoundMorale_%d" % rn
			rounds_box.add_child(morale_line)
	else:
		var log_lines: Array = []
		for key in ["commands_log", "log"]:
			if typeof(_report.get(key, [])) == TYPE_ARRAY and not (_report.get(key, []) as Array).is_empty():
				log_lines = _report.get(key, [])
				break
		if log_lines.is_empty():
			rounds_box.add_child(UIStyle.make_label(mil_text("battles.n3_finished_rounds"), 19, UIStyle.COLOR_MUTED, true))
		else:
			rounds_box.add_child(UIStyle.make_label(mil_text("screens.battle.log_title"), 14, UIStyle.COLOR_GOLD))
			for lv in log_lines:
				rounds_box.add_child(UIStyle.make_label(str(lv), 16, UIStyle.COLOR_MUTED, true))

	main_box.add_child(UIStyle.make_rule())
	var lost_hbox: HBoxContainer = HBoxContainer.new()
	lost_hbox.add_theme_constant_override("separation", 28)
	main_box.add_child(lost_hbox)
	var attacker_lost_box: VBoxContainer = VBoxContainer.new()
	attacker_lost_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	attacker_lost_box.add_theme_constant_override("separation", 3)
	lost_hbox.add_child(attacker_lost_box)
	attacker_lost_box.add_child(UIStyle.make_label("%s · %s" % [mil_text("battles.attacker"), attacker_name], 15, UIStyle.COLOR_GOLD, true))
	var attacker_lost: Label = UIStyle.make_label(mil_text("battles.units_lost", {"list": _lost_text(_report.get("attacker_units_lost", []))}), 18, UIStyle.COLOR_TEXT, true)
	attacker_lost.name = "BattleAttackerUnitsLost"
	attacker_lost_box.add_child(attacker_lost)
	var defender_lost_box: VBoxContainer = VBoxContainer.new()
	defender_lost_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	defender_lost_box.add_theme_constant_override("separation", 3)
	lost_hbox.add_child(defender_lost_box)
	defender_lost_box.add_child(UIStyle.make_label("%s · %s" % [mil_text("battles.defender"), defender_name], 15, UIStyle.COLOR_GOLD, true))
	var defender_lost: Label = UIStyle.make_label(mil_text("battles.units_lost", {"list": _lost_text(_report.get("defender_units_lost", []))}), 18, UIStyle.COLOR_TEXT, true)
	defender_lost.name = "BattleDefenderUnitsLost"
	defender_lost_box.add_child(defender_lost)

	var captured: bool = bool(_report.get("region_captured", false))
	var owner_after: String = _mil.get_region_owner(region_id)
	if owner_after == "":
		owner_after = attacker if captured else defender
	var occupation_text: String = mil_text("screens.battle.result_occupation", {"region": region_name, "faction": _state.get_faction_name(owner_after)}) if captured else mil_text("screens.battle.result_no_occupation", {"region": region_name, "owner": _state.get_faction_name(owner_after)})
	var occupation: Label = UIStyle.make_label(occupation_text, 23, UIStyle.COLOR_GOOD if captured else UIStyle.COLOR_TEXT, true)
	occupation.name = "BattleOccupation"
	main_box.add_child(occupation)
	var loot_gold: int = int(_report.get("loot_gold", 0))
	if captured and loot_gold > 0:
		var loot: Label = UIStyle.make_label(mil_text("screens.battle.result_loot", {"gold": loot_gold, "faction": _state.get_faction_name(attacker)}), 20, UIStyle.COLOR_GOLD, true)
		loot.name = "BattleLoot"
		main_box.add_child(loot)
	var prestige_gain: int = int(_report.get("prestige_gain", 0))
	var prestige_loss: int = int(_report.get("prestige_loss", 0))
	var prestige: Label = UIStyle.make_label(mil_text("screens.battle.result_prestige", {
		"winner": winner_name,
		"gain": prestige_gain,
		"loser": loser_name,
		"loss": prestige_loss,
	}), 20, UIStyle.COLOR_TEXT, true)
	prestige.name = "BattlePrestige"
	main_box.add_child(prestige)
	if bool(_report.get("war_declared", false)):
		var war_owner: String = defender if attacker == faction_id else attacker
		var war_label: Label = UIStyle.make_label(mil_text("screens.attack.declaration_ok", {"owner": _state.get_faction_name(war_owner)}), 19, UIStyle.COLOR_GOLD, true)
		war_label.name = "BattleWarDeclared"
		main_box.add_child(war_label)

	# Panel lateral: tipo de batalla, asedio si procede, Consejero y Continuar.
	var right: VBoxContainer = VBoxContainer.new()
	right.custom_minimum_size.x = 430
	right.add_theme_constant_override("separation", 12)
	content.add_child(right)
	var info_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_BORDER_SOFT, 1, 14, 18))
	right.add_child(info_panel)
	var info_box: VBoxContainer = VBoxContainer.new()
	info_box.add_theme_constant_override("separation", 7)
	info_panel.add_child(info_box)
	info_box.add_child(UIStyle.make_label(mil_text("battles.types." + btype.to_lower()).to_upper(), 14, UIStyle.COLOR_GOLD))
	var description: Label = UIStyle.make_label(mil_text("battles.descriptions." + btype.to_lower()), 19, UIStyle.COLOR_TEXT, true)
	info_box.add_child(description)
	if btype == "N2":
		var siege: Label = UIStyle.make_label(mil_text("battles.siege_line", {
			"wall_defense": "%.2f" % _cfg_float("battle.n2.wall_defense", 1.35),
			"city_defense": "%.2f" % _cfg_float("battle.n2.city_defense", 1.20),
			"attrition": "%d%%" % int(round(_cfg_float("battle.n2.attrition_attacker", 0.03) * 100.0)),
		}), 19, UIStyle.COLOR_GOLD, true)
		siege.name = "BattleSiegeLine"
		info_box.add_child(siege)
	info_box.add_child(UIStyle.make_label("%s: %s" % [mil_text("battles.attacker"), attacker_name], 18, UIStyle.COLOR_TEXT, true))
	info_box.add_child(UIStyle.make_label("%s: %s" % [mil_text("battles.defender"), defender_name], 18, UIStyle.COLOR_TEXT, true))
	add_advisor("battle", right)
	var fill: Control = Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(fill)
	var continue_button: Button = Button.new()
	continue_button.name = "BattleContinueButton"
	continue_button.text = mil_text("screens.battle.continue_button")
	UIStyle.apply_button(continue_button, "primary", false)
	continue_button.custom_minimum_size = Vector2(0, 56)
	continue_button.pressed.connect(_on_continue_pressed)
	right.add_child(continue_button)


func _lost_text(value: Variant) -> String:
	var out: Array[String] = []
	if typeof(value) == TYPE_ARRAY:
		for item in (value as Array):
			out.append(str(item))
	return ", ".join(out) if not out.is_empty() else mil_text("battles.none")


# ---------------------------------------------------------------------------
# Tablero táctico N3
# ---------------------------------------------------------------------------

func _build_tactical_body(page: VBoxContainer) -> void:
	var cols: int = int(_battle.get("cols", 4))
	var rows: int = int(_battle.get("rows", 3))
	var round_no: int = int(_battle.get("round", 1))
	var max_rounds: int = int(_battle.get("max_rounds", 12))
	var attacker: String = str(_battle.get("attacker", ""))
	var defender: String = str(_battle.get("defender", ""))
	var units: Array = _battle.get("units", []) if typeof(_battle.get("units", [])) == TYPE_ARRAY else []
	var tiles: Array = _battle.get("tiles", []) if typeof(_battle.get("tiles", [])) == TYPE_ARRAY else []

	# Validación de la unidad seleccionada (solo atacantes vivas y sin actuar).
	if _selected_unit < 0 or _selected_unit >= units.size():
		_selected_unit = -1
	elif typeof(units[_selected_unit]) != TYPE_DICTIONARY:
		_selected_unit = -1
	else:
		var sel: Dictionary = units[_selected_unit]
		if str(sel.get("side", "")) != "attacker" or not bool(sel.get("alive", true)) or bool(sel.get("retreated", false)) or bool(sel.get("acted", false)):
			_selected_unit = -1
	if _selected_unit < 0:
		_attack_mode = false

	# Fila de ronda y turno.
	var round_row: HBoxContainer = HBoxContainer.new()
	round_row.add_theme_constant_override("separation", 18)
	page.add_child(round_row)
	var round_label: Label = UIStyle.make_label(mil_text("screens.battle.round_line", {"round": round_no, "max_rounds": max_rounds}), 26, UIStyle.COLOR_GOLD)
	round_label.name = "BattleRoundLabel"
	round_row.add_child(round_label)
	var region_label: Label = UIStyle.make_label(str(_battle.get("region_name", "")), 22, UIStyle.COLOR_TEXT)
	region_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	round_row.add_child(region_label)
	var round_spacer: Control = Control.new()
	round_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	round_row.add_child(round_spacer)
	var turn_label: Label = UIStyle.make_label(mil_text("screens.battle.turn_attacker"), 21, UIStyle.COLOR_GOOD)
	turn_label.name = "BattleTurnLabel"
	turn_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	round_row.add_child(turn_label)

	var content: HBoxContainer = HBoxContainer.new()
	content.add_theme_constant_override("separation", 18)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(content)

	# ------------------------------------------------------------ tablero + crónica
	var left: VBoxContainer = VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 10)
	content.add_child(left)

	var board_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(Color("#0f1b25"), UIStyle.COLOR_BORDER, 2, 12, 8))
	board_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(board_panel)
	var grid: GridContainer = GridContainer.new()
	grid.name = "BattleBoard"
	grid.columns = cols
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	board_panel.add_child(grid)

	var units_in_cell: Dictionary = {}
	for i in range(units.size()):
		if typeof(units[i]) != TYPE_DICTIONARY:
			continue
		var u: Dictionary = units[i]
		if not bool(u.get("alive", true)) and bool(u.get("retreated", false)):
			continue
		var cell_key: Vector2i = Vector2i(int(u.get("col", 0)), int(u.get("row", 0)))
		if not units_in_cell.has(cell_key):
			units_in_cell[cell_key] = []
		(units_in_cell[cell_key] as Array).append(i)

	for r in range(rows):
		for c in range(cols):
			var tile: Dictionary = {}
			for tv in tiles:
				if typeof(tv) == TYPE_DICTIONARY and int((tv as Dictionary).get("col", -1)) == c and int((tv as Dictionary).get("row", -1)) == r:
					tile = tv
					break
			grid.add_child(_make_tile_cell(c, r, tile, units_in_cell, units))
			_tile_count += 1
	# R5 — humo procedural ligero sobre el tablero (columnas en villa/puente/río,
	# textura generada por código; no intercepta clics ni bloquea la UI).
	_smoke_overlay = R5BattleSmoke.new()
	_smoke_overlay.name = "BattleSmokeOverlay"
	board_panel.add_child(_smoke_overlay)
	_smoke_overlay.configure(tiles, cols, rows)

	var log_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER_SOFT, 1, 12, 12))
	log_panel.custom_minimum_size.y = 148
	left.add_child(log_panel)
	var log_box: VBoxContainer = VBoxContainer.new()
	log_box.add_theme_constant_override("separation", 3)
	log_panel.add_child(log_box)
	log_box.add_child(UIStyle.make_label(mil_text("screens.battle.log_title"), 13, UIStyle.COLOR_GOLD))
	var log_scroll: ScrollContainer = ScrollContainer.new()
	log_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	log_box.add_child(log_scroll)
	var log_list: VBoxContainer = VBoxContainer.new()
	log_list.name = "BattleLogList"
	log_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_list.add_theme_constant_override("separation", 1)
	log_scroll.add_child(log_list)
	var log_lines: Array = _battle.get("log", []) if typeof(_battle.get("log", [])) == TYPE_ARRAY else []
	for lv in log_lines:
		log_list.add_child(UIStyle.make_label(str(lv), 15, UIStyle.COLOR_MUTED, true))
	log_scroll.set_deferred("scroll_vertical", 1000000)

	# ------------------------------------------------------------ panel lateral
	var right: VBoxContainer = VBoxContainer.new()
	right.custom_minimum_size.x = 530
	right.add_theme_constant_override("separation", 10)
	content.add_child(right)

	var info_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_GOLD_DARK, 1, 14, 18))
	right.add_child(info_panel)
	var info_box: VBoxContainer = VBoxContainer.new()
	info_box.add_theme_constant_override("separation", 6)
	info_panel.add_child(info_box)
	var selected_label: Label = UIStyle.make_label("", 20, UIStyle.COLOR_TEXT, true)
	selected_label.name = "BattleSelectedLabel"
	info_box.add_child(selected_label)
	var can_act: bool = _selected_unit >= 0
	var selected_unit: Dictionary = units[_selected_unit] if can_act else {}
	var adjacent_enemies: Array = _adjacent_enemy_indices(_selected_unit) if can_act else []
	if can_act:
		selected_label.text = mil_text("screens.battle.unit_selected", {
			"unit": _mil.get_unit_name(str(selected_unit.get("unit_id", ""))),
			"hp": int(selected_unit.get("hp", 0)),
			"hp_max": int(selected_unit.get("hp_max", 1)),
		})
		selected_label.add_theme_color_override("font_color", UIStyle.COLOR_GOLD)
		var commands_flow: HFlowContainer = HFlowContainer.new()
		commands_flow.name = "BattleCommands"
		commands_flow.add_theme_constant_override("h_separation", 8)
		commands_flow.add_theme_constant_override("v_separation", 8)
		info_box.add_child(commands_flow)
		for spec in [["advance", "screens.battle.command_advance"], ["hold", "screens.battle.command_hold"], ["retreat", "screens.battle.command_retreat"], ["attack", "screens.battle.command_attack"]]:
			var cmd: String = str(spec[0])
			var cmd_button: Button = Button.new()
			cmd_button.name = "BattleCommand_%s_Button_%d" % [cmd, _selected_unit]
			cmd_button.text = mil_text(str(spec[1]))
			cmd_button.focus_mode = Control.FOCUS_NONE
			UIStyle.apply_button(cmd_button, "primary" if (cmd == "attack" and _attack_mode) else "secondary", true)
			cmd_button.custom_minimum_size.x = 112
			if cmd == "attack":
				cmd_button.disabled = adjacent_enemies.is_empty()
			cmd_button.pressed.connect(_on_command_pressed.bind(cmd, _selected_unit))
			commands_flow.add_child(cmd_button)
		if _attack_mode:
			var target_heading: Label = UIStyle.make_label(mil_text("screens.battle.command_attack_target"), 16, UIStyle.COLOR_GOLD)
			target_heading.name = "BattleAttackTargetHeading"
			info_box.add_child(target_heading)
			var target_flow: HFlowContainer = HFlowContainer.new()
			target_flow.name = "BattleAttackTargets"
			target_flow.add_theme_constant_override("h_separation", 8)
			target_flow.add_theme_constant_override("v_separation", 6)
			info_box.add_child(target_flow)
			for eidx in adjacent_enemies:
				var enemy: Dictionary = units[int(eidx)]
				var target_button: Button = Button.new()
				target_button.name = "BattleAttackTarget_%d_Button" % int(eidx)
				target_button.text = "%s · %d/%d" % [
					_mil.get_unit_name(str(enemy.get("unit_id", ""))),
					int(enemy.get("hp", 0)),
					int(enemy.get("hp_max", 1)),
				]
				target_button.focus_mode = Control.FOCUS_NONE
				target_button.add_theme_font_size_override("font_size", 17)
				UIStyle.apply_button(target_button, "secondary", true)
				target_button.pressed.connect(_on_attack_target_pressed.bind(_selected_unit, int(eidx)))
				target_flow.add_child(target_button)
	else:
		selected_label.text = mil_text("screens.battle.no_selection")
		selected_label.add_theme_color_override("font_color", UIStyle.COLOR_MUTED)
	var hint: Label = UIStyle.make_label(mil_text("screens.battle.tactical_hint"), 16, UIStyle.COLOR_MUTED, true)
	hint.name = "BattleTacticalHint"
	info_box.add_child(hint)
	var turn_buttons: HBoxContainer = HBoxContainer.new()
	turn_buttons.add_theme_constant_override("separation", 10)
	info_box.add_child(turn_buttons)
	var end_turn: Button = Button.new()
	end_turn.name = "BattleEndTurnButton"
	end_turn.text = mil_text("screens.battle.end_turn_button")
	end_turn.focus_mode = Control.FOCUS_NONE
	UIStyle.apply_button(end_turn, "primary", false)
	end_turn.custom_minimum_size.x = 210
	end_turn.pressed.connect(_on_end_turn_pressed)
	turn_buttons.add_child(end_turn)
	var auto_button: Button = Button.new()
	auto_button.name = "BattleAutoButton"
	auto_button.text = mil_text("screens.battle.auto_resolve_button")
	auto_button.focus_mode = Control.FOCUS_NONE
	UIStyle.apply_button(auto_button, "secondary", false)
	auto_button.custom_minimum_size.x = 190
	auto_button.pressed.connect(_on_auto_resolved_pressed)
	turn_buttons.add_child(auto_button)

	# Roster de unidades (salud y moral).
	var roster_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER_SOFT, 1, 12, 14))
	right.add_child(roster_panel)
	var roster_box: VBoxContainer = VBoxContainer.new()
	roster_box.add_theme_constant_override("separation", 2)
	roster_panel.add_child(roster_box)
	roster_box.add_child(UIStyle.make_label(mil_text("screens.battle.attackers_title", {"faction": _state.get_faction_name(attacker)}), 14, UIStyle.COLOR_GOLD))
	for i in range(units.size()):
		if typeof(units[i]) == TYPE_DICTIONARY and str((units[i] as Dictionary).get("side", "")) == "attacker":
			roster_box.add_child(_make_roster_line(int(i), units[i]))
	roster_box.add_child(UIStyle.make_rule())
	roster_box.add_child(UIStyle.make_label(mil_text("screens.battle.defenders_title", {"faction": _state.get_faction_name(defender)}), 14, UIStyle.COLOR_GOLD))
	for i in range(units.size()):
		if typeof(units[i]) == TYPE_DICTIONARY and str((units[i] as Dictionary).get("side", "")) == "defender":
			roster_box.add_child(_make_roster_line(int(i), units[i]))

	add_advisor("battle", right)


func _make_tile_cell(col: int, row: int, tile: Dictionary, units_in_cell: Dictionary, units: Array) -> Panel:
	var cell: Panel = Panel.new()
	cell.name = "BattleTile_%d_%d" % [col, row]
	cell.custom_minimum_size = Vector2(220, 150)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cell.add_theme_stylebox_override("panel", UIStyle.box(Color("#101c26"), Color("#3d5567"), 2, 8, 0, 0))
	var file: String = str(tile.get("file", ""))
	if file != "" and ResourceLoader.exists(file):
		var tile_rect: TextureRect = TextureRect.new()
		tile_rect.name = "TileTexture_%d_%d" % [col, row]
		tile_rect.texture = load(file) as Texture2D
		tile_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tile_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tile_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(tile_rect)
		tile_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade: ColorRect = ColorRect.new()
	shade.name = "TileShade_%d_%d" % [col, row]
	shade.color = Color(0.03, 0.06, 0.09, 0.22)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var hint: Label = UIStyle.make_label(mil_text("screens.battle.tile_hint", {
		"tile": str(tile.get("tile", "")),
		"defense": int(tile.get("defense", 0)),
	}), 13, UIStyle.COLOR_TEXT)
	hint.name = "TileHint_%d_%d" % [col, row]
	hint.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.06, 0.95))
	hint.add_theme_constant_override("outline_size", 5)
	hint.anchor_left = 0.0
	hint.anchor_top = 1.0
	hint.anchor_right = 0.0
	hint.anchor_bottom = 1.0
	hint.offset_left = 8
	hint.offset_top = -26
	hint.offset_right = 250
	hint.offset_bottom = -5
	hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	cell.add_child(hint)
	var cell_units: Array = units_in_cell.get(Vector2i(col, row), []) if units_in_cell.has(Vector2i(col, row)) else []
	if cell_units.is_empty():
		return cell
	var center: CenterContainer = CenterContainer.new()
	center.name = "BattleCellUnits_%d_%d" % [col, row]
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_bottom = -20
	cell.add_child(center)
	var token_row: HBoxContainer = HBoxContainer.new()
	token_row.alignment = BoxContainer.ALIGNMENT_CENTER
	token_row.add_theme_constant_override("separation", 2)
	token_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(token_row)
	for idx_value in cell_units:
		var idx: int = int(idx_value)
		if idx >= 0 and idx < units.size() and typeof(units[idx]) == TYPE_DICTIONARY:
			token_row.add_child(_make_unit_token(idx, units[idx]))
	return cell


func _make_unit_token(idx: int, unit: Dictionary) -> VBoxContainer:
	var token: VBoxContainer = VBoxContainer.new()
	token.name = "BattleToken_%d" % idx
	token.add_theme_constant_override("separation", 0)
	token.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var alive: bool = bool(unit.get("alive", true))
	var retreated: bool = bool(unit.get("retreated", false))
	var is_attacker: bool = str(unit.get("side", "")) == "attacker"
	var selected: bool = idx == _selected_unit
	var frames: Array[Texture2D] = []
	var anim_name: String = "idle"
	var anim_fps: float = 6.0
	var start_index: int = 0
	var unit_def: Dictionary = _mil.get_unit(str(unit.get("unit_id", "")))
	if not unit_def.is_empty():
		var sheet: Dictionary = unit_def.get("sprite_sheet", {}) if typeof(unit_def.get("sprite_sheet", {})) == TYPE_DICTIONARY else {}
		var all_frames: Array = sheet.get("frames", []) if typeof(sheet.get("frames", [])) == TYPE_ARRAY else []
		var anim: Dictionary = sheet.get("anim", {}) if typeof(sheet.get("anim", {})) == TYPE_DICTIONARY else {}
		if not alive:
			anim_name = "death"
		elif retreated:
			anim_name = "idle"
		elif selected:
			anim_name = "attack"
		elif bool(unit.get("acted", false)) or bool(unit.get("holding", false)):
			anim_name = "idle"
		else:
			anim_name = "march"
		var frame_indices: Array = anim.get(anim_name, []) if typeof(anim.get(anim_name, [])) == TYPE_ARRAY else []
		if frame_indices.is_empty():
			frame_indices = anim.get("idle", []) if typeof(anim.get("idle", [])) == TYPE_ARRAY else []
		for fi in frame_indices:
			var fi_int: int = int(fi)
			if fi_int >= 0 and fi_int < all_frames.size():
				var frame_path: String = str(all_frames[fi_int])
				if ResourceLoader.exists(frame_path):
					var frame_tex: Texture2D = load(frame_path) as Texture2D
					if frame_tex != null:
						frames.append(frame_tex)
		anim_fps = float(anim.get("fps_attack" if anim_name == "attack" else "fps", 6.0))
		if not alive:
			anim_fps = 0.0
			start_index = maxi(0, frames.size() - 1)
	var first_tex: Texture2D = frames[start_index] if not frames.is_empty() else null
	if is_attacker and alive and not retreated:
		var button: Button = Button.new()
		button.name = "BattleUnit_%d_Button" % idx
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.custom_minimum_size = Vector2(76, 76)
		button.tooltip_text = mil_text("screens.battle.unit_line", {
			"name": _mil.get_unit_name(str(unit.get("unit_id", ""))),
			"hp": int(unit.get("hp", 0)),
			"hp_max": int(unit.get("hp_max", 1)),
			"morale": int(unit.get("morale", 0)),
		})
		button.add_theme_stylebox_override("normal", UIStyle.box(Color(0.05, 0.08, 0.11, 0.42), UIStyle.COLOR_GOLD if selected else Color(0.05, 0.08, 0.11, 0.0), 2 if selected else 0, 8, 2, 2))
		button.add_theme_stylebox_override("hover", UIStyle.box(Color(0.06, 0.1, 0.14, 0.55), UIStyle.COLOR_GOLD, 2, 8, 2, 2))
		button.add_theme_stylebox_override("pressed", UIStyle.box(Color(0.06, 0.1, 0.14, 0.75), UIStyle.COLOR_GOLD, 2, 8, 2, 2))
		button.add_theme_stylebox_override("focus", UIStyle.box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 8, 2, 2))
		button.pressed.connect(_on_unit_pressed.bind(idx))
		token.add_child(button)
		var button_rect: TextureRect = TextureRect.new()
		button_rect.name = "BattleUnitTexture_%d" % idx
		button_rect.texture = first_tex
		button_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		button_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		button_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(button_rect)
		button_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_unit_sprites[idx] = {"rect": button_rect, "frames": frames, "fps": anim_fps, "t": 0.0, "index": start_index}
	else:
		var sprite_rect: TextureRect = TextureRect.new()
		sprite_rect.name = "BattleUnitSprite_%d" % idx
		sprite_rect.texture = first_tex
		sprite_rect.custom_minimum_size = Vector2(76, 76)
		sprite_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sprite_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sprite_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not alive:
			sprite_rect.modulate = Color(1, 1, 1, 0.45)
		token.add_child(sprite_rect)
		_unit_sprites[idx] = {"rect": sprite_rect, "frames": frames, "fps": anim_fps, "t": 0.0, "index": start_index}
	var hp_label: Label = UIStyle.make_label("%d/%d" % [int(unit.get("hp", 0)), int(unit.get("hp_max", 1))], 15, UIStyle.COLOR_GOOD if is_attacker else UIStyle.COLOR_DANGER)
	hp_label.name = "BattleUnitHp_%d" % idx
	hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hp_label.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.06, 0.95))
	hp_label.add_theme_constant_override("outline_size", 5)
	token.add_child(hp_label)
	return token


func _make_roster_line(idx: int, unit: Dictionary) -> Label:
	var alive: bool = bool(unit.get("alive", true))
	var unit_name: String = _mil.get_unit_name(str(unit.get("unit_id", "")))
	var text: String = ""
	if not alive:
		text = mil_text("screens.battle.unit_dead", {"name": unit_name})
	else:
		text = mil_text("screens.battle.unit_line", {
			"name": unit_name,
			"hp": int(unit.get("hp", 0)),
			"hp_max": int(unit.get("hp_max", 1)),
			"morale": int(unit.get("morale", 0)),
		})
	var color: Color = UIStyle.COLOR_TEXT
	if idx == _selected_unit:
		color = UIStyle.COLOR_GOLD
	elif not alive:
		color = UIStyle.COLOR_MUTED
	elif str(unit.get("side", "")) == "attacker" and bool(unit.get("acted", false)):
		color = UIStyle.COLOR_MUTED
	var label: Label = UIStyle.make_label(text, 17, color, true)
	label.name = "BattleRoster_%d" % idx
	return label


func _process(delta: float) -> void:
	if _mode != "tactical" or _unit_sprites.is_empty():
		return
	for key in _unit_sprites.keys():
		var entry: Dictionary = _unit_sprites[key]
		var frames: Array = entry.get("frames", []) if typeof(entry.get("frames", [])) == TYPE_ARRAY else []
		var fps: float = float(entry.get("fps", 0.0))
		if frames.size() <= 1 or fps <= 0.0:
			continue
		var rect: TextureRect = entry.get("rect", null) as TextureRect
		if not is_instance_valid(rect):
			continue
		entry["t"] = float(entry.get("t", 0.0)) + delta
		var next_index: int = int(float(entry["t"]) * fps) % frames.size()
		if next_index != int(entry.get("index", 0)):
			entry["index"] = next_index
			rect.texture = frames[next_index] as Texture2D


# ---------------------------------------------------------------------------
# Handlers
# ---------------------------------------------------------------------------

func _on_unit_pressed(idx: int) -> void:
	if _mil == null:
		return
	var units: Array = _battle.get("units", []) if typeof(_battle.get("units", [])) == TYPE_ARRAY else []
	if idx < 0 or idx >= units.size() or typeof(units[idx]) != TYPE_DICTIONARY:
		return
	var unit: Dictionary = units[idx]
	if str(unit.get("side", "")) != "attacker" or not bool(unit.get("alive", true)) or bool(unit.get("retreated", false)) or bool(unit.get("acted", false)):
		ui.go_to("battle", {"message": mil_error("unit_cannot_act"), "message_ok": false})
		return
	if _selected_unit == idx and not _attack_mode:
		ui.go_to("battle")
		return
	ui.go_to("battle", {"selected_unit": idx})


func _on_command_pressed(command: String, unit_idx: int) -> void:
	if _mil == null:
		return
	if command == "attack":
		ui.go_to("battle", {"selected_unit": unit_idx, "attack_mode": not _attack_mode})
		return
	var res: Dictionary = _mil.tactical_command(unit_idx, command)
	_handle_tactical_result(res, unit_idx, _attack_mode)


func _on_attack_target_pressed(unit_idx: int, target_idx: int) -> void:
	if _mil == null:
		return
	var res: Dictionary = _mil.tactical_command(unit_idx, "attack", target_idx)
	_handle_tactical_result(res, unit_idx, false)


func _on_end_turn_pressed() -> void:
	if _mil == null:
		return
	var res: Dictionary = _mil.tactical_end_turn()
	_handle_tactical_result(res, -1, false)


func _on_auto_resolved_pressed() -> void:
	if _mil == null:
		return
	var res: Dictionary = _mil.tactical_auto_resolve()
	_handle_tactical_result(res, -1, false)


func _handle_tactical_result(res: Dictionary, selected_idx: int, attack_mode: bool) -> void:
	if not bool(res.get("ok", false)):
		ui.go_to("battle", {
			"selected_unit": selected_idx, "attack_mode": attack_mode,
			"message": mil_error(str(res.get("reason", "invalid_argument"))), "message_ok": false,
		})
		return
	ui.go_to("battle")


func _on_continue_pressed() -> void:
	if _mil != null:
		_mil.acknowledge_battle()
	ui.go_to("map")


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _adjacent_enemy_indices(unit_idx: int) -> Array:
	var out: Array = []
	var units: Array = _battle.get("units", []) if typeof(_battle.get("units", [])) == TYPE_ARRAY else []
	if unit_idx < 0 or unit_idx >= units.size() or typeof(units[unit_idx]) != TYPE_DICTIONARY:
		return out
	var unit: Dictionary = units[unit_idx]
	for i in range(units.size()):
		if i == unit_idx or typeof(units[i]) != TYPE_DICTIONARY:
			continue
		var other: Dictionary = units[i]
		if not bool(other.get("alive", true)) or bool(other.get("retreated", false)):
			continue
		if str(other.get("side", "")) == str(unit.get("side", "")):
			continue
		var dist: int = absi(int(other.get("col", 0)) - int(unit.get("col", 0))) + absi(int(other.get("row", 0)) - int(unit.get("row", 0)))
		if dist == 1:
			out.append(i)
	out.sort()
	return out


func _load_military_cfg() -> Dictionary:
	if not FileAccess.file_exists(MILITARY_PATH):
		return {}
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(MILITARY_PATH))
	return raw if typeof(raw) == TYPE_DICTIONARY else {}


func _cfg_float(path: String, default_value: float) -> float:
	var current: Variant = _cfg
	for part in path.split("."):
		if typeof(current) != TYPE_DICTIONARY or not (current as Dictionary).has(part):
			return default_value
		current = (current as Dictionary)[part]
	return float(current)


# Accesores de sólo lectura para el UI smoke / QA.
func get_mode() -> String:
	return _mode


func get_tile_count() -> int:
	return _tile_count


func get_unit_sprite_count() -> int:
	return _unit_sprites.size()


func get_sprite_frame_index(unit_idx: int) -> int:
	if _unit_sprites.has(unit_idx):
		return int((_unit_sprites[unit_idx] as Dictionary).get("index", -1))
	return -1


func get_selected_unit() -> int:
	return _selected_unit


## R5 — capa de humo de la batalla táctica (null fuera de N3).
func get_smoke_overlay() -> R5BattleSmoke:
	return _smoke_overlay
