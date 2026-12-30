extends BaseScreen
## R4 — Gobernadores y comandantes: cargos de la Casa. Gobernador de región
## (+10 % producción) y comandante de ejército (Mando del personaje). 1 PG por
## asignación o cese; un personaje = un cargo. Textos vía dip_text/eco_text/mil_text.
## R6 §10 — Cada candidato, gobernador y comandante muestra su retrato del pool
## de corte (`CourtPortraitMap`); el gobernante conserva su retrato TSB cuando
## actúa como comandante por defecto (`get_commander_portrait_path`).

const TABS: Array = ["governors", "commanders"]
const Portraits := preload("res://ui/court_portrait_map.gd")
const POWER_COMMAND_BASE := 50.0
const POWER_COMMAND_PER_POINT := 0.004
const POWER_COMMAND_MIN := 0.90
const POWER_COMMAND_MAX := 1.15

## Caché de producción base por región (antes de tener gobernador). La usa la
## ficha para mostrar "base vs con gobernador" cuando el bonus ya está aplicado.
static var _base_cache: Dictionary = {}

var _dip: Node
var _fam: Node
var _eco: EconomySystem
var _mil: MilitarySystem
var _state: GameState
var _engine: TurnEngine
var _tab: String = "governors"
var _message: String = ""
var _message_ok: bool = true
var _selected_region: String = ""
var _selected_candidate: String = ""
var _selected_army: String = ""
var _content: VBoxContainer


func get_help_context() -> String:
	return "governors"


func build() -> void:
	_dip = dip()
	_fam = fam()
	_eco = eco()
	_mil = mil()
	_state = get_node_or_null("/root/State") as GameState
	_engine = get_node_or_null("/root/Engine") as TurnEngine
	if _dip == null or _state == null or _mil == null:
		return
	_tab = str(params.get("tab", "governors"))
	if not TABS.has(_tab):
		_tab = "governors"
	_message = str(params.get("message", ""))
	_message_ok = bool(params.get("message_ok", true))
	_selected_region = str(params.get("region", ""))
	_selected_candidate = str(params.get("candidate", ""))
	_selected_army = str(params.get("army", ""))
	if not _governable_regions().has(_selected_region):
		_selected_region = ""
	if not _player_armies().has(_selected_army):
		_selected_army = ""

	var margin: MarginContainer = make_root_margin(104, 36, 36, 28)
	var page: VBoxContainer = VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	margin.add_child(page)

	# ---------------------------------------------------------------- cabecera
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	page.add_child(header)
	var title_box: VBoxContainer = VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 2)
	header.add_child(title_box)
	title_box.add_child(UIStyle.make_label(dip_text("screens.governors.title"), 42, UIStyle.COLOR_TEXT))
	title_box.add_child(UIStyle.make_label(dip_text("screens.governors.subtitle"), 21, UIStyle.COLOR_MUTED))
	var header_spacer: Control = Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	header.add_child(make_help_button("governors", "?"))
	var back_button: Button = _make_button("BackButton", dip_text("screens.governors.back"), "secondary", true, _on_back_pressed)
	back_button.custom_minimum_size.x = 250
	header.add_child(back_button)

	# ---------------------------------------------------------------- pestañas
	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.name = "GovernorTabs"
	tabs.add_theme_constant_override("separation", 10)
	page.add_child(tabs)
	for tab_id in TABS:
		var tab_button: Button = _make_button("GovTab_" + str(tab_id), dip_text("screens.governors.tab_" + str(tab_id)), "primary" if str(tab_id) == _tab else "secondary", true, _on_tab_pressed.bind(str(tab_id)))
		tab_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab_button.custom_minimum_size.y = 46
		tabs.add_child(tab_button)

	# ---------------------------------------------------------------- contenido
	var content: HBoxContainer = HBoxContainer.new()
	content.add_theme_constant_override("separation", 22)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(content)

	var left: VBoxContainer = VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 8)
	content.add_child(left)

	var panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER, 1, 14, 22))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(panel)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "GovernorsScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	_content = VBoxContainer.new()
	_content.name = "GovernorsContent"
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 10)
	scroll.add_child(_content)

	# Panel fijo de selección y acciones (siempre visible en 1920×1080).
	var action_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_GOLD_DARK, 1, 12, 16))
	action_panel.name = "GovernorActionPanel"
	left.add_child(action_panel)
	var action_box: VBoxContainer = VBoxContainer.new()
	action_box.add_theme_constant_override("separation", 6)
	action_panel.add_child(action_box)

	if _tab == "governors":
		_build_governors(action_box)
	else:
		_build_commanders(action_box)

	# ---------------------------------------------------------------- columna derecha
	var right: VBoxContainer = VBoxContainer.new()
	right.custom_minimum_size.x = 440
	right.add_theme_constant_override("separation", 12)
	content.add_child(right)
	add_advisor("governors", right)
	_build_summary(right)


# ---------------------------------------------------------------------------
# Gobernadores
# ---------------------------------------------------------------------------

func _build_governors(action_box: VBoxContainer) -> void:
	var player: String = _state.player_faction
	var regions: Array[String] = _governable_regions()
	var candidates: Array = _dip.call("get_governor_candidates", player)

	# Aviso de resultado de la última orden.
	var feedback: Label = UIStyle.make_label(_message, 21, UIStyle.COLOR_GOOD if _message_ok else UIStyle.COLOR_DANGER, true)
	feedback.name = "GovernorFeedback"
	feedback.visible = _message != ""
	feedback.add_theme_color_override("font_outline_color", Color(0.04, 0.07, 0.1, 0.9))
	feedback.add_theme_constant_override("outline_size", 4)
	_content.add_child(feedback)

	_content.add_child(UIStyle.make_label(dip_text("screens.governors.governor_title"), 27, UIStyle.COLOR_GOLD))
	_content.add_child(UIStyle.make_label(dip_text("screens.governors.governor_hint"), 19, UIStyle.COLOR_MUTED, true))

	var lists: HBoxContainer = HBoxContainer.new()
	lists.name = "GovernorLists"
	lists.add_theme_constant_override("separation", 20)
	_content.add_child(lists)
	var regions_col: VBoxContainer = VBoxContainer.new()
	regions_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	regions_col.add_theme_constant_override("separation", 6)
	lists.add_child(regions_col)
	regions_col.add_child(UIStyle.make_label(dip_text("screens.governors.regions_title"), 14, UIStyle.COLOR_GOLD))
	var region_list: VBoxContainer = VBoxContainer.new()
	region_list.name = "GovRegionList"
	region_list.add_theme_constant_override("separation", 6)
	regions_col.add_child(region_list)
	if regions.is_empty():
		var empty_regions: Label = UIStyle.make_label(dip_text("screens.governors.no_regions"), 19, UIStyle.COLOR_MUTED, true)
		empty_regions.name = "GovRegionsEmptyLabel"
		region_list.add_child(empty_regions)
	for rid in regions:
		var region_button: Button = _make_button("GovRegion_%s_Button" % rid, _region_button_text(rid), "primary" if _selected_region == rid else "secondary", true, _on_region_pressed.bind(rid))
		region_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		region_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var region_governor: Dictionary = _governor_person(rid)
		if region_governor.is_empty():
			region_list.add_child(region_button)
		else:
			_add_character_button(region_list, "GovRegion_%s" % rid, region_governor, "governor", region_button)

	var cand_col: VBoxContainer = VBoxContainer.new()
	cand_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cand_col.add_theme_constant_override("separation", 6)
	lists.add_child(cand_col)
	cand_col.add_child(UIStyle.make_label(dip_text("screens.governors.candidates_title"), 14, UIStyle.COLOR_GOLD))
	var cand_list: VBoxContainer = VBoxContainer.new()
	cand_list.name = "GovCandidateList"
	cand_list.add_theme_constant_override("separation", 6)
	cand_col.add_child(cand_list)
	if candidates.is_empty():
		var empty_cands: Label = UIStyle.make_label(dip_text("screens.governors.no_candidates"), 19, UIStyle.COLOR_MUTED, true)
		empty_cands.name = "GovCandidatesEmptyLabel"
		cand_list.add_child(empty_cands)
	for cv in candidates:
		if typeof(cv) != TYPE_DICTIONARY:
			continue
		var cand: Dictionary = cv
		var cid: String = str(cand.get("id", ""))
		var cand_button: Button = _make_button("GovCandidate_%s_Button" % cid, _candidate_text(cand), "primary" if _selected_candidate == cid else "secondary", true, _on_candidate_pressed.bind(cid))
		cand_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cand_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_add_character_button(cand_list, "GovCandidate_%s" % cid, cand, "governor", cand_button)

	# Resumen de gobernadores activos en las regiones gobernables.
	_content.add_child(UIStyle.make_label(dip_text("screens.governors.tab_governors").to_upper(), 14, UIStyle.COLOR_GOLD))
	var governor_list: VBoxContainer = VBoxContainer.new()
	governor_list.name = "GovernorList"
	governor_list.add_theme_constant_override("separation", 4)
	_content.add_child(governor_list)
	var active: int = 0
	for rid in regions:
		var governor_name: String = str(_dip.call("get_governor_name", rid))
		if governor_name == "":
			continue
		active += 1
		var line: String = dip_text("screens.governors.region_line_governor", {
			"region": _state.get_region_name(rid),
			"owner": _owner_name(rid),
			"governor": governor_name,
		}) + " \u00b7 " + dip_text("screens.governors.bonus_line")
		var current_label: Label = UIStyle.make_label(line, 19, UIStyle.COLOR_TEXT, true)
		current_label.name = "GovCurrent_" + rid
		var governor_person: Dictionary = _governor_person(rid)
		if governor_person.is_empty():
			governor_list.add_child(current_label)
		else:
			var governor_row: HBoxContainer = HBoxContainer.new()
			governor_row.name = "GovCurrentRow_" + rid
			governor_row.add_theme_constant_override("separation", 10)
			governor_list.add_child(governor_row)
			governor_row.add_child(_portrait_frame(governor_person, "governor", "GovCurrentPortrait_" + rid))
			current_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			current_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			governor_row.add_child(current_label)
	if active == 0:
		governor_list.add_child(UIStyle.make_label(dip_text("screens.governors.selected_none"), 19, UIStyle.COLOR_MUTED, true))

	# --- panel de selección / acciones ---
	var selected_candidate: Dictionary = {}
	if _selected_candidate != "":
		selected_candidate = _dip.call("_character_for_assignment", player, _selected_candidate)
	var region_text: String = dip_text("screens.governors.selected_none")
	if _selected_region != "":
		region_text = dip_text("screens.governors.regions_title") + ": " + _region_button_text(_selected_region)
	var selected_region_label: Label = UIStyle.make_label(region_text, 20, UIStyle.COLOR_TEXT, true)
	selected_region_label.name = "GovSelectedRegion"
	action_box.add_child(selected_region_label)
	var candidate_text: String = dip_text("screens.governors.selected_none")
	if not selected_candidate.is_empty():
		candidate_text = dip_text("screens.governors.candidates_title") + ": " + _candidate_text(selected_candidate)
	var selected_candidate_label: Label = UIStyle.make_label(candidate_text, 20, UIStyle.COLOR_TEXT, true)
	selected_candidate_label.name = "GovSelectedCandidate"
	_add_selected_row(action_box, "GovSelectedRow", "GovSelectedPortrait", selected_candidate_label, selected_candidate, "governor")
	var production_label: Label = UIStyle.make_label(_production_text(), 21, UIStyle.COLOR_GOLD, true)
	production_label.name = "GovernorProductionLabel"
	action_box.add_child(production_label)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.name = "GovernorButtons"
	buttons.add_theme_constant_override("separation", 10)
	action_box.add_child(buttons)
	var assign_button: Button = _make_button("AssignGovernorButton", dip_text("screens.governors.assign_governor"), "primary", true, _on_assign_governor_pressed)
	buttons.add_child(assign_button)
	var remove_button: Button = _make_button("RemoveGovernorButton", dip_text("screens.governors.remove_governor"), "secondary", true, _on_remove_governor_pressed)
	remove_button.disabled = _selected_region == "" or str(_dip.call("get_governor_name", _selected_region)) == ""
	buttons.add_child(remove_button)
	buttons.add_child(_make_help_button("HelpButton_Governor", "governors_governor"))


func _production_text() -> String:
	if _selected_region == "":
		return dip_text("screens.governors.selected_none")
	var base_prod: Dictionary = _base_production(_selected_region)
	var current_prod: Dictionary = _eco.get_region_production(_selected_region) if _eco != null else {"goods": {}, "gold": 0, "craft": ""}
	var has_governor: bool = str(_dip.call("get_governor_name", _selected_region)) != ""
	# Bonus real de la región según Diplomacy (+10 % por defecto); si aún no hay
	# gobernador se usa el bonus configurado como previsión.
	var bonus_mult: float = float(_dip.call("get_governor_bonus", _selected_region))
	if bonus_mult <= 0.0:
		bonus_mult = float(_dip.call("_cfg_float", "governor.bonus_production", 0.1))
	var bonus_pct: int = int(round(bonus_mult * 100.0))
	var bonus_pct_text: String = dip_text("screens.governors.bonus_pct", {"pct": bonus_pct})
	var base_text: String = _goods_text(base_prod)
	var bonus_text: String = bonus_pct_text
	if has_governor:
		bonus_text = "%s (%s)" % [_goods_text(current_prod), bonus_pct_text]
	return dip_text("screens.governors.production_line", {"base": base_text, "bonus": bonus_text})


func _goods_text(prod: Dictionary) -> String:
	var goods: Dictionary = prod.get("goods", {}) if typeof(prod.get("goods", {})) == TYPE_DICTIONARY else {}
	var parts: Array[String] = []
	for gid_var in goods.keys():
		var gid: String = str(gid_var)
		var qty: int = int(goods[gid_var])
		if qty <= 0:
			continue
		var gname: String = _eco.get_good_name(gid) if _eco != null else gid
		parts.append("%s %d" % [gname, qty])
	if parts.is_empty():
		return dip_text("screens.governors.selected_none")
	return ", ".join(parts)


func _base_production(rid: String) -> Dictionary:
	var has_governor: bool = str(_dip.call("get_governor_name", rid)) != ""
	if not has_governor:
		var prod: Dictionary = _eco.get_region_production(rid) if _eco != null else {"goods": {}, "gold": 0, "craft": ""}
		_base_cache[rid] = prod.duplicate(true)
		return prod
	if _base_cache.has(rid):
		return _base_cache[rid]
	# Sin caché previa (p. ej. gobernador ya existente al abrir la pantalla): se
	# muestra la producción actual como base para no inventar cifras.
	var current: Dictionary = _eco.get_region_production(rid) if _eco != null else {"goods": {}, "gold": 0, "craft": ""}
	return current


func _region_button_text(rid: String) -> String:
	var region: Dictionary = _state.get_region(rid)
	var region_name: String = _state.get_region_name(rid)
	var owner_name: String = _owner_name(rid)
	var governor_name: String = str(_dip.call("get_governor_name", rid))
	var text: String = ""
	if governor_name == "":
		text = dip_text("screens.governors.region_line_none", {"region": region_name, "owner": owner_name})
	else:
		text = dip_text("screens.governors.region_line_governor", {"region": region_name, "owner": owner_name, "governor": governor_name})
	var owner: String = str(region.get("faction", ""))
	if owner != "" and owner != _state.player_faction:
		text += " \u00b7 " + dip_text("screens.governors.vassal_region_tag")
	return text


func _owner_name(rid: String) -> String:
	var region: Dictionary = _state.get_region(rid)
	var owner: String = str(region.get("faction", ""))
	if owner == "":
		return ""
	return _state.get_faction_name(owner)


func _candidate_text(cand: Dictionary) -> String:
	var role: String = str(cand.get("role", ""))
	var role_key: String = "screens.governors.role_" + role
	var role_text: String = dip_text(role_key)
	if role_text == role_key:
		role_text = role.capitalize()
	return dip_text("screens.governors.candidate_line", {
		"name": str(cand.get("name", "")),
		"role": role_text,
		"command": int(cand.get("command", 0)),
		"vigor": int(cand.get("vigor", 0)),
		"vigor_max": int(cand.get("vigor_max", 0)),
	})


# ---------------------------------------------------------------------------
# Comandantes
# ---------------------------------------------------------------------------

func _build_commanders(action_box: VBoxContainer) -> void:
	var player: String = _state.player_faction
	var armies: Array = _player_army_dicts()
	var candidates: Array = _dip.call("get_commander_candidates", player)

	var feedback: Label = UIStyle.make_label(_message, 21, UIStyle.COLOR_GOOD if _message_ok else UIStyle.COLOR_DANGER, true)
	feedback.name = "CommanderFeedback"
	feedback.visible = _message != ""
	feedback.add_theme_color_override("font_outline_color", Color(0.04, 0.07, 0.1, 0.9))
	feedback.add_theme_constant_override("outline_size", 4)
	_content.add_child(feedback)

	_content.add_child(UIStyle.make_label(dip_text("screens.governors.commander_title"), 27, UIStyle.COLOR_GOLD))
	_content.add_child(UIStyle.make_label(dip_text("screens.governors.commander_hint"), 19, UIStyle.COLOR_MUTED, true))

	_content.add_child(UIStyle.make_label(dip_text("screens.governors.armies_title"), 14, UIStyle.COLOR_GOLD))
	var army_list: VBoxContainer = VBoxContainer.new()
	army_list.name = "CmdArmyList"
	army_list.add_theme_constant_override("separation", 6)
	_content.add_child(army_list)
	if armies.is_empty():
		var no_armies: Label = UIStyle.make_label(dip_text("screens.governors.no_armies"), 20, UIStyle.COLOR_MUTED, true)
		no_armies.name = "CmdArmiesEmptyLabel"
		army_list.add_child(no_armies)
	if _selected_army == "" and not armies.is_empty():
		_selected_army = str((armies[0] as Dictionary).get("id", ""))
	for av in armies:
		var army: Dictionary = av
		var aid: String = str(army.get("id", ""))
		var army_button: Button = _make_button("CmdArmy_%s_Button" % aid, _army_button_text(army), "primary" if _selected_army == aid else "secondary", true, _on_army_pressed.bind(aid))
		army_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		army_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var army_commander: Dictionary = _army_commander_info(army)
		if army_commander.is_empty():
			army_list.add_child(army_button)
		else:
			_add_character_button(army_list, "CmdArmy_%s" % aid, army_commander.get("person", {}), str(army_commander.get("context", "")), army_button, str(army_commander.get("tsb_path", "")))

	_content.add_child(UIStyle.make_label(dip_text("screens.governors.candidates_title"), 14, UIStyle.COLOR_GOLD))
	var cand_list: VBoxContainer = VBoxContainer.new()
	cand_list.name = "CmdCandidateList"
	cand_list.add_theme_constant_override("separation", 6)
	_content.add_child(cand_list)
	if candidates.is_empty():
		var no_cands: Label = UIStyle.make_label(dip_text("screens.governors.no_candidates"), 20, UIStyle.COLOR_MUTED, true)
		no_cands.name = "CmdCandidatesEmptyLabel"
		cand_list.add_child(no_cands)
	for cv in candidates:
		if typeof(cv) != TYPE_DICTIONARY:
			continue
		var cand: Dictionary = cv
		var cid: String = str(cand.get("id", ""))
		var cand_button: Button = _make_button("CmdCandidate_%s_Button" % cid, _candidate_text(cand), "primary" if _selected_candidate == cid else "secondary", true, _on_candidate_pressed.bind(cid))
		cand_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cand_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_add_character_button(cand_list, "CmdCandidate_%s" % cid, cand, "commander", cand_button)

	# --- panel de selección / acciones ---
	var selected_army: Dictionary = _mil.get_army(_selected_army) if _selected_army != "" else {}
	var selected_candidate: Dictionary = {}
	if _selected_candidate != "":
		selected_candidate = _dip.call("_character_for_assignment", player, _selected_candidate)
	var army_text: String = dip_text("screens.governors.selected_none")
	if not selected_army.is_empty():
		army_text = dip_text("screens.governors.armies_title") + ": " + _army_button_text(selected_army)
	var selected_army_label: Label = UIStyle.make_label(army_text, 20, UIStyle.COLOR_TEXT, true)
	selected_army_label.name = "CmdSelectedArmy"
	var selected_army_commander: Dictionary = _army_commander_info(selected_army) if not selected_army.is_empty() else {}
	_add_selected_row(action_box, "CmdSelectedArmyRow", "CmdSelectedArmyPortrait", selected_army_label, selected_army_commander.get("person", {}), str(selected_army_commander.get("context", "")), str(selected_army_commander.get("tsb_path", "")))
	var cand_text: String = dip_text("screens.governors.selected_none")
	if not selected_candidate.is_empty():
		cand_text = dip_text("screens.governors.candidates_title") + ": " + _candidate_text(selected_candidate)
	var selected_candidate_label: Label = UIStyle.make_label(cand_text, 20, UIStyle.COLOR_TEXT, true)
	selected_candidate_label.name = "CmdSelectedCandidate"
	_add_selected_row(action_box, "CmdSelectedCandidateRow", "CmdSelectedCandidatePortrait", selected_candidate_label, selected_candidate, "commander")
	var power_label: Label = UIStyle.make_label(_power_text(selected_army, selected_candidate), 21, UIStyle.COLOR_GOLD, true)
	power_label.name = "CommanderPowerLabel"
	action_box.add_child(power_label)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.name = "CommanderButtons"
	buttons.add_theme_constant_override("separation", 10)
	action_box.add_child(buttons)
	var assign_button: Button = _make_button("AssignCommanderButton", dip_text("screens.governors.assign_commander"), "primary", true, _on_assign_commander_pressed)
	buttons.add_child(assign_button)
	var remove_button: Button = _make_button("RemoveCommanderButton", dip_text("screens.governors.remove_commander"), "secondary", true, _on_remove_commander_pressed)
	remove_button.disabled = _selected_army == "" or (_dip.call("get_commander_assignment", _selected_army) as Dictionary).is_empty()
	buttons.add_child(remove_button)
	buttons.add_child(_make_help_button("HelpButton_Commander", "governors_commander"))


func _army_button_text(army: Dictionary) -> String:
	var aid: String = str(army.get("id", ""))
	var region_id: String = str(army.get("region", ""))
	var units: Array = army.get("units", []) if typeof(army.get("units", [])) == TYPE_ARRAY else []
	var power: float = _mil.get_army_power(army, region_id, false, "N1")
	var assignment: Dictionary = _dip.call("get_commander_assignment", aid)
	if assignment.is_empty():
		return dip_text("screens.governors.army_line_ruler", {
			"army": aid,
			"region": _state.get_region_name(region_id),
			"units": units.size(),
			"power": "%.2f" % power,
			"command": _mil.get_commander_command(_state.player_faction),
		})
	var commander_text: String = "%s (%s)" % [
		str(assignment.get("name", "")),
		fam_text("family.tree.command", {"command": int(assignment.get("command", 0))}),
	]
	return dip_text("screens.governors.army_line", {
		"army": aid,
		"region": _state.get_region_name(region_id),
		"units": units.size(),
		"power": "%.2f" % power,
		"commander": commander_text,
	})


func _power_text(selected_army: Dictionary, selected_candidate: Dictionary) -> String:
	if selected_army.is_empty():
		return dip_text("screens.governors.selected_none")
	var region_id: String = str(selected_army.get("region", ""))
	var current: float = _mil.get_army_power(selected_army, region_id, false, "N1")
	if selected_candidate.is_empty():
		return dip_text("screens.governors.commander_power_same", {"current": "%.2f" % current})
	var next_power: float = _power_with_candidate(selected_army, region_id, int(selected_candidate.get("command", 0)))
	return dip_text("screens.governors.commander_power", {
		"current": "%.2f" % current,
		"next": "%.2f" % next_power,
	})


func _power_with_candidate(army: Dictionary, region_id: String, candidate_command: int) -> float:
	var aid: String = str(army.get("id", ""))
	var current_power: float = _mil.get_army_power(army, region_id, false, "N1")
	var assignment: Dictionary = _dip.call("get_commander_assignment", aid)
	var current_command: int = int(assignment.get("command", 0)) if not assignment.is_empty() else _mil.get_commander_command(_state.player_faction)
	var current_factor: float = _command_factor_from_value(float(current_command))
	var raw: float = current_power / maxf(0.01, current_factor)
	return snappedf(raw * _command_factor_from_value(float(candidate_command)), 0.01)


func _command_factor_from_value(command_value: float) -> float:
	return clampf(1.0 + (command_value - POWER_COMMAND_BASE) * POWER_COMMAND_PER_POINT, POWER_COMMAND_MIN, POWER_COMMAND_MAX)


# ---------------------------------------------------------------------------
# Columna derecha
# ---------------------------------------------------------------------------

func _build_summary(right: VBoxContainer) -> void:
	var player: String = _state.player_faction
	var panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_GOLD_DARK, 1, 14, 20))
	panel.name = "GovernorsSummaryPanel"
	right.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	box.add_child(UIStyle.make_label(dip_text("screens.governors.title").to_upper(), 13, UIStyle.COLOR_GOLD))
	box.add_child(UIStyle.make_rule())
	# R4 (AG-4 N-2): solo plazas efectivas (región propia o de vasallo con
	# gobernador vivo); un slot caducado no cuenta como gobernador activo.
	var governed_count: int = 0
	for grid in (_dip.call("get_governed_regions", player) as Array):
		if float(_dip.call("get_governor_bonus", str(grid))) > 0.0:
			governed_count += 1
	var gov_label: Label = UIStyle.make_label(dip_text("screens.governors.governors_summary", {"count": governed_count}), 21, UIStyle.COLOR_TEXT, true)
	gov_label.name = "GovernorsSummaryLabel"
	box.add_child(gov_label)
	var commander_count: int = 0
	for av in _player_army_dicts():
		var assignment: Dictionary = _dip.call("get_commander_assignment", str((av as Dictionary).get("id", "")))
		if not assignment.is_empty():
			commander_count += 1
	var cmd_label: Label = UIStyle.make_label(dip_text("screens.governors.commanders_summary", {"count": commander_count}), 21, UIStyle.COLOR_TEXT, true)
	cmd_label.name = "CommandersSummaryLabel"
	box.add_child(cmd_label)
	box.add_child(UIStyle.make_rule())
	var hint: Label = UIStyle.make_label(dip_text("screens.governors.governor_hint" if _tab == "governors" else "screens.governors.commander_hint"), 18, UIStyle.COLOR_MUTED, true)
	box.add_child(hint)


# ---------------------------------------------------------------------------
# Handlers
# ---------------------------------------------------------------------------

func _on_tab_pressed(tab_id: String) -> void:
	ui.go_to("governors", {"tab": tab_id})


func _on_region_pressed(rid: String) -> void:
	ui.go_to("governors", {"tab": "governors", "region": rid, "candidate": _selected_candidate})


func _on_candidate_pressed(cid: String) -> void:
	if _tab == "governors":
		ui.go_to("governors", {"tab": "governors", "region": _selected_region, "candidate": cid})
	else:
		ui.go_to("governors", {"tab": "commanders", "army": _selected_army, "candidate": cid})


func _on_army_pressed(aid: String) -> void:
	ui.go_to("governors", {"tab": "commanders", "army": aid, "candidate": _selected_candidate})


func _on_assign_governor_pressed() -> void:
	var res: Dictionary = _dip.call("assign_governor", _state.player_faction, _selected_region, _selected_candidate)
	if bool(res.get("ok", false)):
		var msg: String = dip_text("screens.governors.governor_ok", {
			"character": str(res.get("name", "")),
			"region": _state.get_region_name(_selected_region),
		})
		ui.go_to("governors", {"tab": "governors", "region": _selected_region, "message": msg, "message_ok": true})
		return
	ui.go_to("governors", {"tab": "governors", "region": _selected_region, "candidate": _selected_candidate, "message": dip_error(str(res.get("reason", "invalid_argument"))), "message_ok": false})


func _on_remove_governor_pressed() -> void:
	var res: Dictionary = _dip.call("remove_governor", _state.player_faction, _selected_region)
	if bool(res.get("ok", false)):
		var msg: String = dip_text("screens.governors.governor_removed_ok", {"region": _state.get_region_name(_selected_region)})
		ui.go_to("governors", {"tab": "governors", "region": _selected_region, "message": msg, "message_ok": true})
		return
	ui.go_to("governors", {"tab": "governors", "region": _selected_region, "message": dip_error(str(res.get("reason", "invalid_argument"))), "message_ok": false})


func _on_assign_commander_pressed() -> void:
	var res: Dictionary = _dip.call("assign_commander", _state.player_faction, _selected_army, _selected_candidate)
	if bool(res.get("ok", false)):
		var msg: String = dip_text("screens.governors.commander_ok", {
			"character": str(res.get("name", "")),
			"army": _selected_army,
			"command": int(res.get("command", 0)),
		})
		ui.go_to("governors", {"tab": "commanders", "army": _selected_army, "message": msg, "message_ok": true})
		return
	ui.go_to("governors", {"tab": "commanders", "army": _selected_army, "candidate": _selected_candidate, "message": dip_error(str(res.get("reason", "invalid_argument"))), "message_ok": false})


func _on_remove_commander_pressed() -> void:
	var res: Dictionary = _dip.call("remove_commander", _state.player_faction, _selected_army)
	if bool(res.get("ok", false)):
		var msg: String = dip_text("screens.governors.commander_removed_ok", {"army": _selected_army})
		ui.go_to("governors", {"tab": "commanders", "army": _selected_army, "message": msg, "message_ok": true})
		return
	ui.go_to("governors", {"tab": "commanders", "army": _selected_army, "message": dip_error(str(res.get("reason", "invalid_argument"))), "message_ok": false})


func _on_back_pressed() -> void:
	ui.go_to("diplomacy", {"tab": "treaties"})


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _make_button(node_name: String, text: String, variant: String, compact: bool, callback: Callable) -> Button:
	var button: Button = Button.new()
	button.name = node_name
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	UIStyle.apply_button(button, variant, compact)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	return button


func _make_help_button(node_name: String, context_id: String) -> Button:
	var button: Button = _make_button(node_name, "? " + dip_text("help.%s.title" % context_id), "secondary", true, func() -> void: ui.show_help(context_id))
	button.custom_minimum_size.x = 240
	button.tooltip_text = dip_text("help.%s.title" % context_id)
	return button


# ---------------------------------------------------------------------------
# R6 §10 — Retratos (pool de corte + TSB del gobernante)
# ---------------------------------------------------------------------------

func _faction_color(faction: String) -> Color:
	if _state != null and _state.factions.has(faction):
		return _state.get_faction_color(faction)
	return Color(0, 0, 0, 0)


func _portrait_frame(person: Dictionary, context_role: String, node_name: String, tsb_path: String = "", faction_override: String = "") -> PanelContainer:
	var faction: String = faction_override if faction_override != "" else (_state.player_faction if _state != null else "")
	var tooltip: String = fam_text("screens.family.portrait_alt", {"name": str(person.get("name", ""))})
	var accent: Color = _faction_color(faction)
	if tsb_path != "":
		var tsb_texture: Texture2D = Portraits.load_texture(tsb_path)
		if tsb_texture != null:
			var tsb_frame: PanelContainer = Portraits.make_texture_frame(tsb_texture, 96, node_name, "PortraitTexture", tooltip, accent)
			tsb_frame.set_meta("court_portrait_path", tsb_path)
			tsb_frame.set_meta("court_pool_role", "")
			tsb_frame.set_meta("court_portrait_faction", faction)
			return tsb_frame
	return Portraits.make_portrait_frame(faction, person, context_role, 96, node_name, "PortraitTexture", tooltip, accent)


## Fila [retrato 96 px] + botón existente; el botón conserva su nombre y texto
## para no romper los smokes R4/R5.
func _add_character_button(parent: Control, key: String, person: Dictionary, context_role: String, button: Button, tsb_path: String = "") -> Button:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = key + "_Row"
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	row.add_child(_portrait_frame(person, context_role, key + "_Portrait", tsb_path))
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(button)
	return button


## Fila [retrato 96 px] + etiqueta de la ficha de selección. Sin personaje, la
## etiqueta se añade sola (no queda hueco de retrato).
func _add_selected_row(parent: Control, row_name: String, frame_name: String, label: Label, person: Dictionary, context_role: String, tsb_path: String = "") -> void:
	if person.is_empty():
		parent.add_child(label)
		return
	var row: HBoxContainer = HBoxContainer.new()
	row.name = row_name
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	row.add_child(_portrait_frame(person, context_role, frame_name, tsb_path))
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)


## Personaje gobernador de una región ({} si no hay gobernador o no se puede leer).
func _governor_person(rid: String) -> Dictionary:
	if _dip == null or _fam == null or rid == "":
		return {}
	var gov: Dictionary = _dip.call("get_governor", rid)
	if gov.is_empty():
		return {}
	var fid: String = str(gov.get("faction", ""))
	var cid: String = str(gov.get("character", ""))
	if fid == "" or cid == "":
		return {}
	var cv: Variant = _fam.call("get_character", fid, cid)
	return cv if typeof(cv) == TYPE_DICTIONARY else {}


## Personaje que manda un ejército: el asignado (contexto `commander`) o, si no
## hay asignación, el gobernante (retrato TSB vía Military). Devuelve
## { person, context, tsb_path, faction } o {}.
func _army_commander_info(army: Dictionary) -> Dictionary:
	if army.is_empty() or _dip == null:
		return {}
	var aid: String = str(army.get("id", ""))
	var assignment: Dictionary = _dip.call("get_commander_assignment", aid)
	if not assignment.is_empty():
		var assigned_fid: String = str(assignment.get("faction", _state.player_faction))
		var person: Dictionary = {}
		if _fam != null:
			var cv: Variant = _fam.call("get_character", assigned_fid, str(assignment.get("character", "")))
			if typeof(cv) == TYPE_DICTIONARY:
				person = cv
		if person.is_empty():
			person = {"name": str(assignment.get("name", "")), "role": "commander", "command": int(assignment.get("command", 0))}
		return {"person": person, "context": "commander", "tsb_path": "", "faction": assigned_fid}
	var player: String = _state.player_faction if _state != null else ""
	var ruler: Dictionary = {}
	if _fam != null:
		var rv: Variant = _fam.call("get_ruler", player)
		if typeof(rv) == TYPE_DICTIONARY:
			ruler = rv
	if ruler.is_empty():
		return {}
	var tsb_path: String = str(_mil.get_commander_portrait_path(player)) if _mil != null else ""
	return {"person": ruler, "context": "ruler", "tsb_path": tsb_path, "faction": player}


func _governable_regions() -> Array[String]:
	var out: Array[String] = []
	var player: String = _state.player_faction
	for rid in _state.get_owned_region_ids(player):
		var rid_s: String = str(rid)
		if not out.has(rid_s):
			out.append(rid_s)
	for vassal in (_dip.call("get_vassals", player) as Array):
		for rid in _state.get_owned_region_ids(str(vassal)):
			var rid_s2: String = str(rid)
			if not out.has(rid_s2):
				out.append(rid_s2)
	out.sort_custom(func(a: String, b: String) -> bool:
		var capital: String = str(_state.get_faction(player).get("capital", ""))
		if a == capital:
			return true
		if b == capital:
			return false
		return _state.get_region_name(a).naturalnocasecmp_to(_state.get_region_name(b)) < 0)
	return out


func _player_army_dicts() -> Array:
	var out: Array = []
	for av in (_mil.get_armies(_state.player_faction) as Array):
		if typeof(av) == TYPE_DICTIONARY:
			out.append(av)
	out.sort_custom(func(a: Variant, b: Variant) -> bool: return str((a as Dictionary).get("id", "")) < str((b as Dictionary).get("id", "")))
	return out


func _player_armies() -> Array[String]:
	var out: Array[String] = []
	for av in _player_army_dicts():
		out.append(str((av as Dictionary).get("id", "")))
	return out


func get_active_tab() -> String:
	return _tab
