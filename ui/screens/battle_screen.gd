extends BaseScreen
## R3–R6 — Batalla.
## - N1/N2 y resultado: informe (rondas, bajas, ocupación, botín, prestigio).
## - N3: campo táctico 2.5D estilo GK2 (`R6BattleField`): batallones de 200
##   miembros con contador de vivos SIEMPRE visible sobre cada batallón, sprites
##   animados del pack, movimiento continuo por `x,y` (o malla 4×3 legacy),
##   VFX nativos (polvo, volea, impacto, flash de acero, screenshake) y audio
##   posicional por batallón (loops con fade 0.2 s, polifonía máx. 8).
## - R6: la pantalla NO se reconstruye tras cada orden: el campo sigue vivo,
##   anima la trayectoria y sincroniza número + VFX + SFX con cada impacto.
##   La crónica, el roster, los comandos y el modo ataque se refrescan en sitio.
## - La trompeta de victoria (SFX global de UI) suena al ganar una batalla N1.

const MILITARY_PATH := "res://content/tsb/data/military.json"
const R6BattleFieldScript := preload("res://ui/r6_battle_field.gd")
const R6BattleAudioScript := preload("res://ui/r6_battle_audio.gd")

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

# R6 — estado vivo de la pantalla táctica.
var _field: Control = null
var _audio: Node = null
var _info_box: VBoxContainer = null
var _roster_box: VBoxContainer = null
var _log_list: VBoxContainer = null
var _log_scroll: ScrollContainer = null
var _round_label: Label = null
var _turn_label: Label = null
var _feedback_label: Label = null
var _effects_toggle: Button = null
var _sound_toggle: Button = null
var _effects_enabled: bool = true
var _sound_enabled: bool = true
var _panel_sig: String = ""
var _command_side: String = "attacker"
var _redirecting: bool = false
var _last_melee_cue_ms: int = -2000
var _last_retreat_horn_ms: int = -2000
static var _trumpet_report_ids: Dictionary = {}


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
	_field = null
	_audio = null
	_info_box = null
	_roster_box = null
	_log_list = null
	_log_scroll = null
	_round_label = null
	_turn_label = null
	_feedback_label = null
	_effects_toggle = null
	_sound_toggle = null
	_panel_sig = ""
	_redirecting = false
	_command_side = "attacker"
	_effects_enabled = true
	_sound_enabled = true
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

	if _mode == "tactical":
		var att: String = str(_battle.get("attacker", ""))
		var dfd: String = str(_battle.get("defender", ""))
		if _state.player_faction != "" and _state.player_faction == dfd and _state.player_faction != att:
			_command_side = "defender"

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

	_feedback_label = Label.new()
	_feedback_label.name = "BattleFeedback"
	_feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback_label.add_theme_font_size_override("font_size", 21)
	_feedback_label.add_theme_color_override("font_outline_color", Color(0.04, 0.07, 0.1, 0.9))
	_feedback_label.add_theme_constant_override("outline_size", 4)
	_feedback_label.visible = _message != ""
	page.add_child(_feedback_label)
	_refresh_feedback()

	if _mode == "tactical":
		_build_tactical_body(page)
	elif _mode == "report":
		_build_report_body(page)
	else:
		_build_no_battle_body(page)


func _refresh_feedback() -> void:
	if _feedback_label == null or not is_instance_valid(_feedback_label):
		return
	_feedback_label.text = _message
	_feedback_label.visible = _message != ""
	_feedback_label.add_theme_color_override("font_color", UIStyle.COLOR_GOOD if _message_ok else UIStyle.COLOR_DANGER)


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
	# R6 — generales/heridas si el informe los trae.
	var gen_lines: Array = _report_general_lines(_report)
	for gl in gen_lines:
		var gd: Dictionary = gl
		var gline: Label = UIStyle.make_label(str(gd.get("text", "")), 18, UIStyle.COLOR_MUTED, true)
		gline.name = "BattleGeneral_%s" % str(gd.get("side", ""))
		main_box.add_child(gline)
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

	# R6 — trompeta de victoria (SFX global de UI) al ganar en N1.
	_maybe_play_victory_trumpet(btype, own_won)


func _lost_text(value: Variant) -> String:
	var out: Array[String] = []
	if typeof(value) == TYPE_ARRAY:
		for item in (value as Array):
			out.append(str(item))
	return ", ".join(out) if not out.is_empty() else mil_text("battles.none")


# ---------------------------------------------------------------------------
# Tablero táctico N3 (R6: campo 2.5D vivo)
# ---------------------------------------------------------------------------

func _build_tactical_body(page: VBoxContainer) -> void:
	# Fila de ronda y turno.
	var round_row: HBoxContainer = HBoxContainer.new()
	round_row.add_theme_constant_override("separation", 16)
	page.add_child(round_row)
	_round_label = UIStyle.make_label("", 26, UIStyle.COLOR_GOLD)
	_round_label.name = "BattleRoundLabel"
	_round_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	round_row.add_child(_round_label)
	var region_label: Label = UIStyle.make_label(str(_battle.get("region_name", "")), 22, UIStyle.COLOR_TEXT)
	region_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	round_row.add_child(region_label)
	var round_spacer: Control = Control.new()
	round_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	round_row.add_child(round_spacer)
	_turn_label = UIStyle.make_label("", 21, UIStyle.COLOR_GOOD)
	_turn_label.name = "BattleTurnLabel"
	_turn_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	round_row.add_child(_turn_label)
	_effects_toggle = Button.new()
	_effects_toggle.name = "BattleEffectsToggle"
	_effects_toggle.focus_mode = Control.FOCUS_NONE
	UIStyle.apply_button(_effects_toggle, "secondary", true)
	_effects_toggle.pressed.connect(_on_effects_toggle_pressed)
	round_row.add_child(_effects_toggle)
	_sound_toggle = Button.new()
	_sound_toggle.name = "BattleSoundToggle"
	_sound_toggle.focus_mode = Control.FOCUS_NONE
	UIStyle.apply_button(_sound_toggle, "secondary", true)
	_sound_toggle.pressed.connect(_on_sound_toggle_pressed)
	round_row.add_child(_sound_toggle)
	_refresh_toggle_labels()

	var content: HBoxContainer = HBoxContainer.new()
	content.add_theme_constant_override("separation", 16)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(content)

	# ------------------------------------------------------------ campo + crónica
	var left: VBoxContainer = VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 8)
	content.add_child(left)

	var arena_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(Color("#0c151d"), UIStyle.COLOR_BORDER, 2, 12, 6))
	arena_panel.name = "BattleArena"
	arena_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arena_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(arena_panel)

	_field = R6BattleFieldScript.new()
	_field.name = "BattleField"
	_field.command_side = _command_side
	_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_field.custom_minimum_size = Vector2(0, 430)
	arena_panel.add_child(_field)
	if _field.has_signal("unit_pressed"):
		_field.connect("unit_pressed", _on_field_unit_pressed)
		_field.connect("background_clicked", _on_field_background_clicked)
		_field.connect("cue", _on_battle_cue)
	# Audio posicional: hijo del campo para compartir su espacio de coordenadas.
	_audio = R6BattleAudioScript.new()
	_audio.name = "BattleAudio"
	_field.add_child(_audio)
	_audio.set_enabled(_sound_enabled)
	if _audio.has_method("ensure_listener"):
		_audio.call("ensure_listener")

	var log_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER_SOFT, 1, 12, 10))
	log_panel.custom_minimum_size.y = 112
	left.add_child(log_panel)
	var log_box: VBoxContainer = VBoxContainer.new()
	log_box.add_theme_constant_override("separation", 2)
	log_panel.add_child(log_box)
	log_box.add_child(UIStyle.make_label(mil_text("screens.battle.log_title"), 13, UIStyle.COLOR_GOLD))
	_log_scroll = ScrollContainer.new()
	_log_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	log_box.add_child(_log_scroll)
	_log_list = VBoxContainer.new()
	_log_list.name = "BattleLogList"
	_log_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_list.add_theme_constant_override("separation", 1)
	_log_scroll.add_child(_log_list)

	# ------------------------------------------------------------ panel lateral
	var right: VBoxContainer = VBoxContainer.new()
	right.custom_minimum_size.x = 492
	right.add_theme_constant_override("separation", 10)
	content.add_child(right)

	var info_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_GOLD_DARK, 1, 14, 16))
	right.add_child(info_panel)
	_info_box = VBoxContainer.new()
	_info_box.name = "BattleInfoBox"
	_info_box.add_theme_constant_override("separation", 7)
	info_panel.add_child(_info_box)

	var roster_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER_SOFT, 1, 12, 12))
	roster_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(roster_panel)
	var roster_scroll: ScrollContainer = ScrollContainer.new()
	roster_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roster_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roster_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roster_panel.add_child(roster_scroll)
	_roster_box = VBoxContainer.new()
	_roster_box.name = "BattleRosterBox"
	_roster_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roster_box.add_theme_constant_override("separation", 2)
	roster_scroll.add_child(_roster_box)

	add_advisor("battle", right)

	# Primera sincronización.
	_sync_now()


func _clear_container(container: Node) -> void:
	if container == null:
		return
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _unit_kind_of(unit: Dictionary) -> String:
	var t: String = str(unit.get("unit_type", "")).to_lower()
	if t == "":
		var def: Dictionary = _mil.get_unit(str(unit.get("unit_id", "")))
		t = str(def.get("type", "")).to_lower()
	if t.contains("cavalry") or t.contains("caballer"):
		return "cavalry"
	if t.contains("ranged") or t == "artillery" or t == "special":
		return "ranged"
	return "infantry"


func _enemy_target_indices(unit_idx: int) -> Array:
	var out: Array = []
	var units: Array = _battle.get("units", []) if typeof(_battle.get("units", [])) == TYPE_ARRAY else []
	if unit_idx < 0 or unit_idx >= units.size() or typeof(units[unit_idx]) != TYPE_DICTIONARY:
		return out
	var unit: Dictionary = units[unit_idx]
	# Lista explícita si el núcleo la expone.
	for key in ["attack_targets", "targets", "in_range"]:
		if typeof(unit.get(key, null)) == TYPE_ARRAY:
			for tv in (unit.get(key, []) as Array):
				if (typeof(tv) == TYPE_INT or typeof(tv) == TYPE_FLOAT) and int(tv) != unit_idx:
					out.append(int(tv))
			out.sort()
			return out
	var cols: int = maxi(1, int(_battle.get("cols", 4)))
	var rows: int = maxi(1, int(_battle.get("rows", 3)))
	var continuous: bool = unit.has("x") and unit.has("y")
	var range_cells: float = float(unit.get("range_cells", 2.0 if _unit_kind_of(unit) == "ranged" else 1.45))
	for i in range(units.size()):
		if i == unit_idx or typeof(units[i]) != TYPE_DICTIONARY:
			continue
		var other: Dictionary = units[i]
		if not bool(other.get("alive", true)) or bool(other.get("retreated", false)):
			continue
		if str(other.get("side", "")) == str(unit.get("side", "")):
			continue
		if continuous:
			var dx: float = (float(unit.get("x", 0.0)) - float(other.get("x", 0.0))) * float(cols)
			var dy: float = (float(unit.get("y", 0.0)) - float(other.get("y", 0.0))) * float(rows)
			if sqrt(dx * dx + dy * dy) <= range_cells + 0.03:
				out.append(i)
		else:
			var dist: int = absi(int(other.get("col", 0)) - int(unit.get("col", 0))) + absi(int(other.get("row", 0)) - int(unit.get("row", 0)))
			if dist == 1:
				out.append(i)
	out.sort()
	return out


func _validate_selection() -> void:
	var units: Array = _battle.get("units", []) if typeof(_battle.get("units", [])) == TYPE_ARRAY else []
	if _selected_unit < 0 or _selected_unit >= units.size() or typeof(units[_selected_unit]) != TYPE_DICTIONARY:
		_selected_unit = -1
	else:
		var sel: Dictionary = units[_selected_unit]
		if str(sel.get("side", "")) != _command_side or not bool(sel.get("alive", true)) or bool(sel.get("retreated", false)) or bool(sel.get("acted", false)):
			_selected_unit = -1
	if _selected_unit < 0:
		_attack_mode = false


func _state_signature() -> String:
	var parts: Array = []
	parts.append("r=%d" % int(_battle.get("round", 1)))
	parts.append("sel=%d" % _selected_unit)
	parts.append("atk=%s" % str(_attack_mode))
	parts.append("msg=%s" % _message)
	var units: Array = _battle.get("units", []) if typeof(_battle.get("units", [])) == TYPE_ARRAY else []
	for uv in units:
		if typeof(uv) != TYPE_DICTIONARY:
			continue
		var u: Dictionary = uv
		parts.append("%s|%s|%s|%s|%s|%s|%s|%s|%s" % [
			str(u.get("idx", 0)), str(u.get("alive", true)), str(u.get("retreated", false)),
			str(u.get("acted", false)), str(u.get("holding", false)), str(u.get("moved", false)),
			str(u.get("hp", 0)), str(u.get("members", 0)), str(u.get("state", "")),
		])
	if typeof(_battle.get("log", [])) == TYPE_ARRAY:
		parts.append("log=%d" % (_battle.get("log", []) as Array).size())
	else:
		parts.append("log=0")
	return ";".join(parts)


## Sincroniza estado del núcleo → campo/audio/panel (tras una orden o selección).
func _sync_now() -> void:
	if _redirecting or _mil == null or _field == null:
		return
	if not _mil.has_active_battle():
		_go_report()
		return
	var live: Dictionary = _mil.get_battle()
	if live.is_empty():
		_go_report()
		return
	_battle = live
	if _field.has_method("set_battle"):
		_field.call("set_battle", _battle)
	_update_audio_loop()
	_rebuild_panel()
	_refresh_feedback()


func _rebuild_panel() -> void:
	if _info_box == null or _battle.is_empty():
		return
	_validate_selection()
	if _field != null and _field.has_method("set_selected"):
		_field.call("set_selected", _selected_unit)
	var units: Array = _battle.get("units", []) if typeof(_battle.get("units", [])) == TYPE_ARRAY else []
	if _round_label != null:
		_round_label.text = mil_text("screens.battle.round_line", {"round": int(_battle.get("round", 1)), "max_rounds": int(_battle.get("max_rounds", 12))})
	if _turn_label != null:
		var player_turn: bool = _command_side == "attacker" if str(_battle.get("attacker", "")) == _state.player_faction else _command_side == "defender"
		_turn_label.text = mil_text("screens.battle.turn_attacker") if player_turn else mil_text("screens.battle.turn_defender")

	# --- panel de información / comandos
	_clear_container(_info_box)
	var selected_label: Label = UIStyle.make_label("", 20, UIStyle.COLOR_TEXT, true)
	selected_label.name = "BattleSelectedLabel"
	_info_box.add_child(selected_label)
	var can_act: bool = _selected_unit >= 0
	var selected_unit: Dictionary = units[_selected_unit] if can_act else {}
	var target_indices: Array = _enemy_target_indices(_selected_unit) if can_act else []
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
		_info_box.add_child(commands_flow)
		for spec in [["advance", "screens.battle.command_advance"], ["hold", "screens.battle.command_hold"], ["retreat", "screens.battle.command_retreat"], ["attack", "screens.battle.command_attack"]]:
			var cmd: String = str(spec[0])
			var cmd_button: Button = Button.new()
			cmd_button.name = "BattleCommand_%s_Button_%d" % [cmd, _selected_unit]
			cmd_button.text = mil_text(str(spec[1]))
			cmd_button.focus_mode = Control.FOCUS_NONE
			UIStyle.apply_button(cmd_button, "primary" if (cmd == "attack" and _attack_mode) else "secondary", true)
			cmd_button.custom_minimum_size.x = 108
			if cmd == "attack":
				cmd_button.disabled = target_indices.is_empty()
			cmd_button.pressed.connect(_on_command_pressed.bind(cmd, _selected_unit))
			commands_flow.add_child(cmd_button)
		if _attack_mode:
			var target_heading: Label = UIStyle.make_label(mil_text("screens.battle.command_attack_target"), 16, UIStyle.COLOR_GOLD)
			target_heading.name = "BattleAttackTargetHeading"
			_info_box.add_child(target_heading)
			var target_flow: HFlowContainer = HFlowContainer.new()
			target_flow.name = "BattleAttackTargets"
			target_flow.add_theme_constant_override("h_separation", 8)
			target_flow.add_theme_constant_override("v_separation", 6)
			_info_box.add_child(target_flow)
			for eidx in target_indices:
				var enemy: Dictionary = units[int(eidx)]
				var target_button: Button = Button.new()
				target_button.name = "BattleAttackTarget_%d_Button" % int(eidx)
				# R7 §5: objetivo con soldados actuales/200 (members/members_max), no hp.
				target_button.text = "%s · %d/%d · moral %d" % [
					_mil.get_unit_name(str(enemy.get("unit_id", ""))),
					int(enemy.get("members", 0)),
					int(enemy.get("members_max", _mil.get_members_per_unit())),
					int(enemy.get("morale", 0)),
				]
				target_button.focus_mode = Control.FOCUS_NONE
				target_button.add_theme_font_size_override("font_size", 16)
				UIStyle.apply_button(target_button, "secondary", true)
				target_button.pressed.connect(_on_attack_target_pressed.bind(_selected_unit, int(eidx)))
				target_flow.add_child(target_button)
	else:
		selected_label.text = mil_text("screens.battle.no_selection")
		selected_label.add_theme_color_override("font_color", UIStyle.COLOR_MUTED)
	var hint: Label = UIStyle.make_label(mil_text("screens.battle.tactical_hint"), 16, UIStyle.COLOR_MUTED, true)
	hint.name = "BattleTacticalHint"
	_info_box.add_child(hint)
	if _mil.has_method("tactical_move_to"):
		var move_hint: Label = UIStyle.make_label(mil_text("screens.battle.move_hint"), 15, UIStyle.COLOR_MUTED, true)
		move_hint.name = "BattleMoveHint"
		_info_box.add_child(move_hint)
	# Generales (R6): nombre y estado «Herido».
	for gl in _battle_general_lines():
		var gd: Dictionary = gl
		var gtext: String = str(gd.get("text", ""))
		if gtext == "":
			continue
		var glabel: Label = UIStyle.make_label(gtext, 16, UIStyle.COLOR_TEXT if not bool(gd.get("wounded", false)) else UIStyle.COLOR_DANGER, true)
		glabel.name = "BattleGeneral_%s" % str(gd.get("side", ""))
		_info_box.add_child(glabel)
	var turn_buttons: HBoxContainer = HBoxContainer.new()
	turn_buttons.add_theme_constant_override("separation", 10)
	_info_box.add_child(turn_buttons)
	var end_turn: Button = Button.new()
	end_turn.name = "BattleEndTurnButton"
	end_turn.text = mil_text("screens.battle.end_turn_button")
	end_turn.focus_mode = Control.FOCUS_NONE
	UIStyle.apply_button(end_turn, "primary", false)
	end_turn.custom_minimum_size.x = 200
	end_turn.pressed.connect(_on_end_turn_pressed)
	turn_buttons.add_child(end_turn)
	var auto_button: Button = Button.new()
	auto_button.name = "BattleAutoButton"
	auto_button.text = mil_text("screens.battle.auto_resolve_button")
	auto_button.focus_mode = Control.FOCUS_NONE
	UIStyle.apply_button(auto_button, "secondary", false)
	auto_button.custom_minimum_size.x = 180
	auto_button.pressed.connect(_on_auto_resolved_pressed)
	turn_buttons.add_child(auto_button)
	# Nota de retirada si algún batallón huye.
	var retreat_note: String = _retreat_note_text(units)
	if retreat_note != "":
		var rn: Label = UIStyle.make_label(retreat_note, 15, UIStyle.COLOR_GOLD, true)
		rn.name = "BattleRetreatNote"
		_info_box.add_child(rn)

	# --- roster
	if _roster_box != null:
		_clear_container(_roster_box)
		_roster_box.add_child(UIStyle.make_label(mil_text("screens.battle.attackers_title", {"faction": _state.get_faction_name(str(_battle.get("attacker", "")))}), 14, UIStyle.COLOR_GOLD))
		for i in range(units.size()):
			if typeof(units[i]) == TYPE_DICTIONARY and str((units[i] as Dictionary).get("side", "")) == "attacker":
				_roster_box.add_child(_make_roster_line(int(i), units[i]))
		_roster_box.add_child(UIStyle.make_rule())
		_roster_box.add_child(UIStyle.make_label(mil_text("screens.battle.defenders_title", {"faction": _state.get_faction_name(str(_battle.get("defender", "")))}), 14, UIStyle.COLOR_GOLD))
		for i in range(units.size()):
			if typeof(units[i]) == TYPE_DICTIONARY and str((units[i] as Dictionary).get("side", "")) == "defender":
				_roster_box.add_child(_make_roster_line(int(i), units[i]))

	# --- crónica
	if _log_list != null:
		_clear_container(_log_list)
		var log_lines: Array = _battle.get("log", []) if typeof(_battle.get("log", [])) == TYPE_ARRAY else []
		var start: int = maxi(0, log_lines.size() - 60)
		for li in range(start, log_lines.size()):
			_log_list.add_child(UIStyle.make_label(str(log_lines[li]), 15, UIStyle.COLOR_MUTED, true))
		if _log_scroll != null:
			_log_scroll.set_deferred("scroll_vertical", 1000000)
	_panel_sig = _state_signature()


func _retreat_note_text(units: Array) -> String:
	for uv in units:
		if typeof(uv) != TYPE_DICTIONARY:
			continue
		var u: Dictionary = uv
		if bool(u.get("retreat_failed", false)):
			var uname_f: String = _mil.get_unit_name(str(u.get("unit_id", "")))
			return mil_text("screens.battle.retreat_failed", {"unit": uname_f})
		if not bool(u.get("retreating", false)):
			continue
		var uname: String = _mil.get_unit_name(str(u.get("unit_id", "")))
		return mil_text("screens.battle.retreating", {"unit": uname, "progress": int(round(float(u.get("retreat_progress", 0.0)) * 100.0))})
	return ""


func _battle_general_lines() -> Array:
	var out: Array = []
	var sg: Variant = _battle.get("side_generals", null)
	if typeof(sg) != TYPE_DICTIONARY:
		sg = _battle.get("generals", {})
	if typeof(sg) != TYPE_DICTIONARY:
		return out
	for side in ["attacker", "defender"]:
		var g: Variant = (sg as Dictionary).get(side, null)
		if typeof(g) == TYPE_ARRAY and not (g as Array).is_empty():
			g = (g as Array)[0]
		if typeof(g) != TYPE_DICTIONARY:
			continue
		var gd: Dictionary = g
		if gd.is_empty() or str(gd.get("name", "")) == "":
			continue
		var wounded: bool = bool(gd.get("wounded", false)) or str(gd.get("status", "")) == "wounded" or int(gd.get("wounds", 0)) > 0
		out.append({
			"side": side, "wounded": wounded,
			"text": mil_text("screens.battle.general_line", {
				"side": mil_text("battles." + side),
				"name": str(gd.get("name", "")),
				"status": mil_text("screens.battle.general_wounded", {"wounds": int(gd.get("wounds", 0))}) if wounded else mil_text("screens.battle.general_healthy"),
			}),
		})
	return out


func _report_general_lines(report: Dictionary) -> Array:
	var out: Array = []
	var sg: Variant = report.get("side_generals", null)
	if typeof(sg) != TYPE_DICTIONARY:
		sg = report.get("generals", {})
	if typeof(sg) != TYPE_DICTIONARY:
		return out
	for side in ["attacker", "defender"]:
		var g: Variant = (sg as Dictionary).get(side, null)
		if typeof(g) == TYPE_ARRAY and not (g as Array).is_empty():
			g = (g as Array)[0]
		if typeof(g) != TYPE_DICTIONARY or (g as Dictionary).is_empty():
			continue
		var gd: Dictionary = g
		var name_str: String = str(gd.get("name", ""))
		if name_str == "":
			continue
		var wounded: bool = bool(gd.get("wounded", false)) or str(gd.get("status", "")) == "wounded" or int(gd.get("wounds", 0)) > 0
		out.append({
			"side": side,
			"text": mil_text("screens.battle.general_line", {
				"side": mil_text("battles." + side),
				"name": name_str,
				"status": mil_text("screens.battle.general_wounded", {"wounds": int(gd.get("wounds", 0))}) if wounded else mil_text("screens.battle.general_healthy"),
			}),
		})
	return out


func _make_roster_line(idx: int, unit: Dictionary) -> Label:
	var alive: bool = bool(unit.get("alive", true))
	var retreated: bool = bool(unit.get("retreated", false))
	var unit_name: String = _mil.get_unit_name(str(unit.get("unit_id", "")))
	var text: String = ""
	if not alive:
		text = mil_text("screens.battle.unit_dead", {"name": unit_name})
	elif retreated:
		text = mil_text("screens.battle.unit_retreated", {"name": unit_name, "members": int(unit.get("members", 0))})
	else:
		# R7 §5: roster con soldados actuales/200 · moral · flechas (proyectiles).
		text = "%s · %d/%d · moral %d" % [
			unit_name,
			int(unit.get("members", 0)),
			int(unit.get("members_max", _mil.get_members_per_unit())),
			int(unit.get("morale", 0)),
		]
		if str(unit.get("unit_type", "")) == "ranged" or str(unit.get("unit_type", "")) == "artillery":
			text += " · flechas %d/%d" % [int(unit.get("ammo", 0)), int(unit.get("ammo_max", 0))]
	var color: Color = UIStyle.COLOR_TEXT
	if idx == _selected_unit:
		color = UIStyle.COLOR_GOLD
	elif not alive or retreated:
		color = UIStyle.COLOR_MUTED
	elif str(unit.get("side", "")) == _command_side and bool(unit.get("acted", false)):
		color = UIStyle.COLOR_MUTED
	var label: Label = UIStyle.make_label(text, 15, color, false)
	label.name = "BattleRoster_%d" % idx
	return label


func _process(_delta: float) -> void:
	if _mode != "tactical" or _field == null or _redirecting or _mil == null:
		return
	if not _mil.has_active_battle():
		_go_report()
		return
	var live: Dictionary = _mil.get_battle()
	if live.is_empty():
		_go_report()
		return
	_battle = live
	if _field.has_method("set_battle"):
		_field.call("set_battle", _battle)
	_update_audio_loop()
	var sig: String = _state_signature()
	if sig != _panel_sig:
		_rebuild_panel()


func _go_report() -> void:
	if _redirecting:
		return
	_redirecting = true
	if _audio != null and _audio.has_method("stop_all_loops"):
		_audio.call("stop_all_loops")
	ui.go_to("battle")


func _update_audio_loop() -> void:
	if _audio == null or _field == null:
		return
	if not _audio.has_method("update_loop"):
		return
	if _audio.has_method("ensure_listener"):
		_audio.call("ensure_listener")
	if _audio.has_method("set_listener"):
		_audio.call("set_listener", _field.size * 0.5)
	for idx_v in _field.call("get_unit_index_list"):
		var idx: int = int(idx_v)
		var moving: bool = bool(_field.call("is_unit_moving", idx)) and bool(_field.call("is_unit_alive", idx))
		_audio.call("update_loop", idx, str(_field.call("get_unit_kind", idx)), _field.call("get_unit_screen_position", idx), moving)


# ---------------------------------------------------------------------------
# Handlers
# ---------------------------------------------------------------------------

func _on_field_unit_pressed(idx: int) -> void:
	_on_unit_pressed(idx)


func _on_unit_pressed(idx: int) -> void:
	if _mil == null or _battle.is_empty():
		return
	var units: Array = _battle.get("units", []) if typeof(_battle.get("units", [])) == TYPE_ARRAY else []
	if idx < 0 or idx >= units.size() or typeof(units[idx]) != TYPE_DICTIONARY:
		return
	var unit: Dictionary = units[idx]
	if str(unit.get("side", "")) != _command_side or not bool(unit.get("alive", true)) or bool(unit.get("retreated", false)) or bool(unit.get("acted", false)):
		_message = mil_error("unit_cannot_act")
		_message_ok = false
		_selected_unit = -1
		_attack_mode = false
		_sync_now()
		return
	_message = ""
	_message_ok = true
	if _selected_unit == idx and not _attack_mode:
		_selected_unit = -1
		_attack_mode = false
	else:
		_selected_unit = idx
		_attack_mode = false
	if _field != null and _field.has_method("set_selected"):
		_field.call("set_selected", _selected_unit)
	_sync_now()


func _on_field_background_clicked(norm_pos: Vector2) -> void:
	if _mil == null or _battle.is_empty():
		return
	if _selected_unit < 0:
		return
	if _mil.has_method("tactical_move_to"):
		var res: Variant = _mil.call("tactical_move_to", _selected_unit, clampf(norm_pos.x, 0.02, 0.98), clampf(norm_pos.y, 0.02, 0.98))
		if typeof(res) == TYPE_DICTIONARY:
			var rr: Dictionary = res
			if bool(rr.get("ok", false)):
				_message = ""
				_message_ok = true
			else:
				_message = mil_error(str(rr.get("reason", "blocked")))
				_message_ok = false
			if not _mil.has_active_battle():
				_go_report()
				return
			_sync_now()
		return
	# Núcleo legacy sin movimiento libre: clic en el campo deselecciona.
	_selected_unit = -1
	_attack_mode = false
	if _field != null and _field.has_method("set_selected"):
		_field.call("set_selected", _selected_unit)
	_sync_now()


func _on_command_pressed(command: String, unit_idx: int) -> void:
	if _mil == null:
		return
	if command == "attack":
		_attack_mode = not _attack_mode
		_message = ""
		_message_ok = true
		_sync_now()
		return
	if command == "retreat":
		# Corneta de retirada al ordenar la huida (SFX de UI, no posicional).
		_play_sfx("retreat_horn", {"gain_db": 0.0})
		_last_retreat_horn_ms = Time.get_ticks_msec()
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


func _handle_tactical_result(res: Dictionary, _selected_idx: int, _attack_mode_prev: bool) -> void:
	if not bool(res.get("ok", false)):
		_message = mil_error(str(res.get("reason", "invalid_argument")))
		_message_ok = false
		_sync_now()
		return
	_message = ""
	_message_ok = true
	if bool(res.get("finished", false)) or not _mil.has_active_battle():
		_go_report()
		return
	_sync_now()


func _on_effects_toggle_pressed() -> void:
	_effects_enabled = not _effects_enabled
	if _field != null and _field.has_method("set_effects_enabled"):
		_field.call("set_effects_enabled", _effects_enabled)
		if _field.has_method("set_smoke_enabled"):
			_field.call("set_smoke_enabled", _effects_enabled)
	_refresh_toggle_labels()


func _on_sound_toggle_pressed() -> void:
	_sound_enabled = not _sound_enabled
	if _audio != null and _audio.has_method("set_enabled"):
		_audio.call("set_enabled", _sound_enabled)
	_refresh_toggle_labels()


func _refresh_toggle_labels() -> void:
	if _effects_toggle != null:
		_effects_toggle.text = mil_text("screens.battle.effects_on" if _effects_enabled else "screens.battle.effects_off")
	if _sound_toggle != null:
		_sound_toggle.text = mil_text("screens.battle.sound_on" if _sound_enabled else "screens.battle.sound_off")


func _on_continue_pressed() -> void:
	if _mil != null:
		_mil.acknowledge_battle()
	ui.go_to("map")


# ---------------------------------------------------------------------------
# Audio (R6)
# ---------------------------------------------------------------------------

func _play_sfx(name: String, opts: Dictionary = {}) -> bool:
	if _audio == null or not _sound_enabled or not is_instance_valid(_audio):
		return false
	if _audio.has_method("play_one_shot"):
		return bool(_audio.call("play_one_shot", name, opts))
	return false


func _on_battle_cue(kind: String, data: Dictionary) -> void:
	if _audio == null or not _sound_enabled:
		return
	match kind:
		"arrow_volley":
			_play_sfx("arrow_volley", {"gain_db": -1.0})
		"arrow_impact":
			_play_sfx("arrow_impact", {"gain_db": 0.0})
		"melee", "charge":
			var now: int = Time.get_ticks_msec()
			if now - _last_melee_cue_ms >= 70:
				_last_melee_cue_ms = now
				_play_sfx("melee", {"gain_db": 0.0})
		"rout":
			_play_sfx("rout", {"gain_db": -1.0})
		"retreat_start":
			var now2: int = Time.get_ticks_msec()
			if now2 - _last_retreat_horn_ms >= 450:
				_play_sfx("rout", {"gain_db": -3.0})
		"general_wounded":
			var general_name: String = str(data.get("general", ""))
			if general_name != "":
				_message = mil_text("screens.battle.general_wounded_alert", {"name": general_name})
				_message_ok = false
				_refresh_feedback()
		_:
			pass


func _maybe_play_victory_trumpet(btype: String, own_won: bool) -> void:
	if not own_won or btype != "N1":
		return
	var rid: String = str(_report.get("id", ""))
	if rid == "":
		rid = "%s|%s|%s" % [btype, str(_report.get("attacker", "")), str(_report.get("turn", ""))]
	var key: String = "N1|" + rid
	if _trumpet_report_ids.has(key):
		return
	_trumpet_report_ids[key] = true
	if _audio == null or not is_instance_valid(_audio):
		_audio = R6BattleAudioScript.new()
		_audio.name = "BattleAudio"
		add_child(_audio)
	if _audio.has_method("play_ui_sound"):
		_audio.call("play_ui_sound", "victory_trumpet", {"gain_db": 0.0})


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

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
	if _field != null and _field.has_method("get_tile_count"):
		return int(_field.call("get_tile_count"))
	return _tile_count


func get_unit_sprite_count() -> int:
	if _field != null and _field.has_method("get_unit_count"):
		return int(_field.call("get_unit_count"))
	return _unit_sprites.size()


func get_sprite_frame_index(unit_idx: int) -> int:
	if _field != null and _field.has_method("get_sprite_frame_index"):
		return int(_field.call("get_sprite_frame_index", unit_idx))
	return -1


func get_selected_unit() -> int:
	return _selected_unit


## R5 — capa de humo de la batalla táctica (null fuera de N3).
## Integración R6: el humo procedural de `res://ui/r5_battle_smoke.gd` sigue
## siendo el nodo `BattleSmokeOverlay` (hijo de `BattleField`, el campo 2.5D
## `R6BattleField`), configurado con los tiles reales de la batalla y
## desactivable con el toggle de efectos; aquí solo se delega el acceso.
func get_smoke_overlay() -> R5BattleSmoke:
	if _field != null and _field.has_method("get_smoke_overlay"):
		return _field.call("get_smoke_overlay") as R5BattleSmoke
	return _smoke_overlay


# ---------------------------------------------------------------------------
# Accesores R6 para QA / test
# ---------------------------------------------------------------------------

func get_field() -> Control:
	return _field


func get_audio() -> Node:
	return _audio


func set_effects_enabled(value: bool) -> void:
	_effects_enabled = value
	if _field != null and _field.has_method("set_effects_enabled"):
		_field.call("set_effects_enabled", value)
		if _field.has_method("set_smoke_enabled"):
			_field.call("set_smoke_enabled", value)
	_refresh_toggle_labels()


func are_effects_enabled() -> bool:
	return _effects_enabled


func set_sound_enabled(value: bool) -> void:
	_sound_enabled = value
	if _audio != null and _audio.has_method("set_enabled"):
		_audio.call("set_enabled", value)
	_refresh_toggle_labels()


func is_sound_enabled() -> bool:
	return _sound_enabled


func get_member_label(idx: int) -> Label:
	if _field != null and _field.has_method("get_members_label"):
		return _field.call("get_members_label", idx) as Label
	return null


func get_display_members(idx: int) -> int:
	if _field != null and _field.has_method("get_display_members"):
		return int(_field.call("get_display_members", idx))
	return -1


func get_command_side() -> String:
	return _command_side


func get_battle_snapshot() -> Dictionary:
	return _battle.duplicate(true)
