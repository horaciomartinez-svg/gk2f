extends BaseScreen
## R4 — Consejo → Diplomacia: resumen (relaciones, tratados con cuenta regresiva,
## ofertas recibidas y apoyo), alianza, tributo, vasallaje, soborno y paz.
## Todos los textos vía dip_text; el acceso a Gobernadores y comandantes vive aquí.
## R6 §10 — Convivencia de retratos: el soberano de cada Casa conserva su
## retrato TSB (`get_ruler_portrait_path`); si no existe (p. ej. tras heredar)
## se usa el pool de corte (`ruler`). El cónyuge y el heredero de la Casa, que
## no tienen retrato TSB, se muestran con el pool vía `CourtPortraitMap`.

const TABS: Array = ["treaties", "alliance", "tribute", "vassal", "bribe", "peace"]
const Portraits := preload("res://ui/court_portrait_map.gd")
const Advisor := preload("res://ui/r7_advisor.gd")

var _fam: Node
var _dip: Node
var _mil: MilitarySystem
var _state: GameState
var _tab: String = "treaties"
var _message: String = ""
var _message_ok: bool = true
var _selected_target: String = ""
var _years: int = 3
var _gold: int = 200
var _content: VBoxContainer
var _preview_label: Label = null
var _alliance_years_spin: SpinBox = null
var _tribute_gold_spin: SpinBox = null
var _tribute_years_spin: SpinBox = null
## R7 §3: botón «Proponer alianza» y motivo visible del bloqueo (alianza vigente
## o propuesta pendiente), recalculados desde el estado en cada build().
var _alliance_button: Button = null
var _alliance_gate_label: Label = null
var _alliance_status_label: Label = null


func get_help_context() -> String:
	return "diplomacy"


func build() -> void:
	_fam = fam()
	_dip = dip()
	_mil = mil()
	_state = get_node_or_null("/root/State") as GameState
	if _dip == null or _state == null:
		return
	_tab = str(params.get("tab", "treaties"))
	if not TABS.has(_tab):
		_tab = "treaties"
	_message = str(params.get("message", ""))
	_message_ok = bool(params.get("message_ok", true))
	_selected_target = str(params.get("target", ""))
	_years = clampi(int(params.get("years", 3)), 1, 5)
	_gold = clampi(int(params.get("gold", 200)), 100, 400)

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
	title_box.add_child(UIStyle.make_label(dip_text("screens.diplomacy.title"), 42, UIStyle.COLOR_TEXT))
	title_box.add_child(UIStyle.make_label(dip_text("screens.diplomacy.subtitle"), 21, UIStyle.COLOR_MUTED))
	var header_spacer: Control = Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	var player: String = _state.player_faction
	var support_value: int = int(_dip.call("get_support", player))
	var support_delta: int = int(_dip.call("get_support_delta", player))
	var support_card_text: String = dip_text("screens.diplomacy.support_card", {
		"value": support_value,
		"delta": support_delta,
		"sign": "+" if support_delta >= 0 else "",
	})
	if support_card_text == "screens.diplomacy.support_card":
		support_card_text = dip_text("diplomacy.support.line", {
			"value": support_value,
			"delta": support_delta,
			"sign": "+" if support_delta >= 0 else "",
		})
	var support_label: Label = UIStyle.make_label(support_card_text, 19, UIStyle.COLOR_GOLD, true)
	support_label.name = "SupportLabel"
	support_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	support_label.custom_minimum_size.x = 330
	header.add_child(support_label)
	var prestige_label: Label = UIStyle.make_label(dip_text("screens.diplomacy.prestige", {"prestige": _state.prestige}), 19, UIStyle.COLOR_GOLD)
	prestige_label.name = "PrestigeLabel"
	prestige_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(prestige_label)
	header.add_child(make_help_button("diplomacy", "?"))
	var back_button: Button = _make_button("BackButton", dip_text("screens.diplomacy.back"), "secondary", true, _on_back_pressed)
	back_button.custom_minimum_size.x = 230
	header.add_child(back_button)

	# ---------------------------------------------------------------- pestañas
	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.name = "DiplomacyTabs"
	tabs.add_theme_constant_override("separation", 8)
	page.add_child(tabs)
	for tab_id in TABS:
		var tab_button: Button = _make_button("DiplomacyTab_" + str(tab_id), dip_text("screens.diplomacy.tab_" + str(tab_id)), "primary" if str(tab_id) == _tab else "secondary", true, _on_tab_pressed.bind(str(tab_id)))
		tab_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab_button.custom_minimum_size.y = 46
		tabs.add_child(tab_button)
	var government_button: Button = _make_button("GovernmentButton", dip_text("screens.diplomacy.government_button"), "primary", true, _on_government_pressed)
	government_button.custom_minimum_size.x = 300
	government_button.tooltip_text = dip_text("council.diplomacy.government_description")
	government_button.disabled = not _state.is_campaign
	tabs.add_child(government_button)

	if _message != "":
		var feedback: Label = UIStyle.make_label(_message, 21, UIStyle.COLOR_GOOD if _message_ok else UIStyle.COLOR_DANGER, true)
		feedback.name = "DiplomacyFeedback"
		feedback.add_theme_color_override("font_outline_color", Color(0.04, 0.07, 0.1, 0.9))
		feedback.add_theme_constant_override("outline_size", 4)
		page.add_child(feedback)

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
	scroll.name = "DiplomacyScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	_content = VBoxContainer.new()
	_content.name = "DiplomacyContent"
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 8)
	scroll.add_child(_content)

	# Pie fijo: ayuda de la pestaña y acción principal.
	var footer: HBoxContainer = HBoxContainer.new()
	footer.name = "DiplomacyFooter"
	footer.add_theme_constant_override("separation", 12)
	left.add_child(footer)
	match _tab:
		"treaties":
			footer.visible = false
			_build_treaties()
		"alliance":
			_build_alliance()
			footer.add_child(_make_help_button("DiplomacyHelpButton_Alliance", "diplomacy_alliance"))
			_add_footer_spacer(footer)
			_alliance_button = _make_button("AllianceProposeButton", dip_text("screens.diplomacy.propose_alliance"), "primary", false, _on_alliance_pressed)
			footer.add_child(_alliance_button)
			_refresh_alliance_gate()
		"tribute":
			_build_tribute()
			footer.add_child(_make_help_button("DiplomacyHelpButton_Tribute", "diplomacy_tribute"))
			_add_footer_spacer(footer)
			footer.add_child(_make_button("TributeProposeButton", dip_text("screens.diplomacy.propose_tribute"), "primary", false, _on_tribute_pressed))
		"vassal":
			_build_vassal()
			footer.add_child(_make_help_button("DiplomacyHelpButton_Vassal", "diplomacy_vassal"))
			_add_footer_spacer(footer)
			footer.add_child(_make_button("VassalProposeButton", dip_text("screens.diplomacy.propose_vassal"), "primary", false, _on_vassal_pressed))
		"bribe":
			_build_bribe()
			footer.add_child(_make_help_button("DiplomacyHelpButton_Bribe", "diplomacy_bribe"))
			_add_footer_spacer(footer)
			var bribe_button: Button = _make_button("BribeButton", dip_text("screens.diplomacy.propose_bribe"), "primary", false, _on_bribe_pressed)
			bribe_button.custom_minimum_size.x = 320
			footer.add_child(bribe_button)
		_:
			_build_peace()
			footer.add_child(_make_help_button("DiplomacyHelpButton_Peace", "diplomacy_peace"))
			_add_footer_spacer(footer)
			var peace_button: Button = _make_button("PeaceProposeButton", dip_text("screens.diplomacy.propose_peace"), "primary", false, _on_peace_pressed)
			peace_button.custom_minimum_size.x = 320
			peace_button.disabled = _war_parties().is_empty()
			footer.add_child(peace_button)

	# ---------------------------------------------------------------- columna derecha
	var right: VBoxContainer = VBoxContainer.new()
	right.custom_minimum_size.x = 440
	right.add_theme_constant_override("separation", 12)
	content.add_child(right)
	add_advisor("diplomacy", right)
	_build_house_panel(right)
	_build_relation_card(right)
	_build_right_panel(right)


# ---------------------------------------------------------------------------
# Resumen (tratados)
# ---------------------------------------------------------------------------

func _build_treaties() -> void:
	var player: String = _state.player_faction

	# --- relaciones con las 13 casas ---
	_content.add_child(UIStyle.make_label(dip_text("screens.diplomacy.relations_title"), 14, UIStyle.COLOR_GOLD))
	var relations_grid: GridContainer = GridContainer.new()
	relations_grid.name = "RelationsList"
	relations_grid.columns = 2
	relations_grid.add_theme_constant_override("h_separation", 10)
	relations_grid.add_theme_constant_override("v_separation", 4)
	relations_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(relations_grid)
	for fid in _other_factions():
		var row: PanelContainer = UIStyle.make_panel(UIStyle.box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_BORDER_SOFT, 1, 8, 12, 4))
		row.name = "RelationRow_" + fid
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		relations_grid.add_child(row)
		var text: String = _target_line(fid)
		# R7 §3: «Aliados (X años restantes)» / «Propuesta pendiente» calculado
		# desde el estado (get_alliance_status), nunca de una variable local.
		var ally_state: String = str((_dip.call("get_alliance_status", player, fid) as Dictionary).get("state", "none"))
		if ally_state == "allied" or ally_state == "pending":
			text += " \u00b7 " + Advisor.alliance_status_text(player, fid, self)
		if _mil != null and _mil.are_at_war(player, fid):
			text += " \u00b7 " + dip_text("screens.diplomacy.war_tag")
		elif bool(_dip.call("are_peace_forced", player, fid)):
			text += " \u00b7 " + dip_text("screens.diplomacy.peace_tag")
		var rel_label: Label = UIStyle.make_label(text, 17, UIStyle.COLOR_TEXT, true)
		rel_label.name = "Relation_%s_Label" % fid
		row.add_child(rel_label)

	# --- tratados activos ---
	_content.add_child(UIStyle.make_label(dip_text("screens.diplomacy.treaties_title"), 14, UIStyle.COLOR_GOLD))
	var treaties: Array = _dip.call("get_treaties", player)
	var treaties_list: VBoxContainer = VBoxContainer.new()
	treaties_list.name = "TreatiesList"
	treaties_list.add_theme_constant_override("separation", 4)
	_content.add_child(treaties_list)
	if treaties.is_empty():
		var empty: Label = UIStyle.make_label(dip_text("screens.diplomacy.treaties_empty"), 19, UIStyle.COLOR_MUTED, true)
		empty.name = "TreatiesEmptyLabel"
		treaties_list.add_child(empty)
	else:
		var index: int = 0
		for treaty_value in treaties:
			if typeof(treaty_value) != TYPE_DICTIONARY:
				continue
			var treaty: Dictionary = treaty_value
			var row_box: HBoxContainer = HBoxContainer.new()
			row_box.name = "TreatyRow_%d" % index
			row_box.add_theme_constant_override("separation", 8)
			treaties_list.add_child(row_box)
			var line: String = str(treaty.get("label", ""))
			var indefinite: bool = bool(treaty.get("indefinite", false))
			var years_left: int = int(treaty.get("years_remaining", 0))
			if not indefinite and years_left > 0:
				line += " \u00b7 " + (dip_text("diplomacy.treaties.years_one") if years_left == 1 else dip_text("diplomacy.treaties.years", {"years": years_left}))
			var treaty_label: Label = UIStyle.make_label(line, 19, UIStyle.COLOR_TEXT, true)
			treaty_label.name = "TreatyLabel_%d" % index
			row_box.add_child(treaty_label)
			index += 1

	# --- ofertas recibidas ---
	_content.add_child(UIStyle.make_label(dip_text("screens.diplomacy.offers_title"), 14, UIStyle.COLOR_GOLD))
	var offers: Array = _dip.call("get_offers_to", player)
	var offers_list: VBoxContainer = VBoxContainer.new()
	offers_list.name = "OffersList"
	offers_list.add_theme_constant_override("separation", 6)
	_content.add_child(offers_list)
	if offers.is_empty():
		var no_offer: Label = UIStyle.make_label(dip_text("screens.diplomacy.no_offer"), 19, UIStyle.COLOR_MUTED, true)
		no_offer.name = "OffersEmptyLabel"
		offers_list.add_child(no_offer)
	else:
		for offer_value in offers:
			if typeof(offer_value) != TYPE_DICTIONARY:
				continue
			var offer: Dictionary = offer_value
			var offer_id: String = str(offer.get("id", ""))
			var offer_row: PanelContainer = UIStyle.make_panel(UIStyle.box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_GOLD_DARK, 1, 8, 12, 8))
			offer_row.name = "OfferRow_" + offer_id
			offer_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			offers_list.add_child(offer_row)
			var row_inner: HBoxContainer = HBoxContainer.new()
			row_inner.add_theme_constant_override("separation", 10)
			offer_row.add_child(row_inner)
			var offer_label: Label = UIStyle.make_label(_offer_text(offer), 19, UIStyle.COLOR_TEXT, true)
			offer_label.name = "OfferText_" + offer_id
			offer_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row_inner.add_child(offer_label)
			var accept_button: Button = _make_button("OfferAccept_%s_Button" % offer_id, dip_text("screens.diplomacy.accept"), "primary", true, _on_offer_accept_pressed.bind(offer_id))
			accept_button.custom_minimum_size.x = 110
			row_inner.add_child(accept_button)
			var reject_button: Button = _make_button("OfferReject_%s_Button" % offer_id, dip_text("screens.diplomacy.reject"), "secondary", true, _on_offer_reject_pressed.bind(offer_id))
			reject_button.custom_minimum_size.x = 110
			row_inner.add_child(reject_button)


func _offer_text(offer: Dictionary) -> String:
	var kind: String = str(offer.get("kind", ""))
	var from_name: String = str(offer.get("from_name", _state.get_faction_name(str(offer.get("from", "")))))
	var years: int = int(offer.get("years", 0))
	var gold: int = int(offer.get("gold_per_year", 0))
	var key: String = "screens.diplomacy.offer_" + kind
	var text: String = dip_text(key, {"from_name": from_name, "years": years, "gold": gold, "kind": kind})
	if text == key:
		text = dip_text("screens.diplomacy.offer_line", {"from_name": from_name, "kind": kind, "years": years, "gold": gold})
	return text


# ---------------------------------------------------------------------------
# Alianza
# ---------------------------------------------------------------------------

func _build_alliance() -> void:
	_content.add_child(UIStyle.make_label(dip_text("screens.diplomacy.alliance_title"), 27, UIStyle.COLOR_GOLD))
	_content.add_child(UIStyle.make_label(dip_text("screens.diplomacy.alliance_hint"), 19, UIStyle.COLOR_MUTED, true))
	# R7 §3: estado persistente de la alianza con la Casa seleccionada.
	_alliance_status_label = UIStyle.make_label("", 20, UIStyle.COLOR_GOLD, true)
	_alliance_status_label.name = "AllianceStatusLabel"
	_content.add_child(_alliance_status_label)
	_content.add_child(UIStyle.make_label(dip_text("screens.diplomacy.relations_title"), 14, UIStyle.COLOR_GOLD))
	_add_target_grid("Target", "AllianceTargets")
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "AllianceYearsRow"
	row.add_theme_constant_override("separation", 10)
	_content.add_child(row)
	row.add_child(UIStyle.make_label(dip_text("screens.diplomacy.tribute_years"), 19, UIStyle.COLOR_TEXT))
	_alliance_years_spin = _make_spin("AllianceYearsSpin", 1, 5, 1, _years, _on_alliance_years_changed)
	row.add_child(_alliance_years_spin)
	# Motivo visible del bloqueo (botón «Proponer alianza» deshabilitado).
	_alliance_gate_label = UIStyle.make_label("", 19, UIStyle.COLOR_DANGER, true)
	_alliance_gate_label.name = "AllianceGateLabel"
	_alliance_gate_label.visible = false
	_content.add_child(_alliance_gate_label)
	_preview_label = UIStyle.make_label("", 21, UIStyle.COLOR_GOLD, true)
	_preview_label.name = "AlliancePreviewLabel"
	_content.add_child(_preview_label)
	_update_alliance_preview()
	_update_alliance_status()


## Texto de estado de la alianza con `target` (o resumen de alianzas si no hay
## objetivo seleccionado), siempre desde Diplomacy.get_alliance_status().
func _alliance_detail_text(target: String) -> String:
	var player: String = _state.player_faction
	var status: Dictionary = _dip.call("get_alliance_status", player, target)
	match str(status.get("state", "none")):
		"allied":
			return "Aliados (%s) \u00b7 Alianza vigente hasta %d" % [
				Advisor.alliance_years_text(int(status.get("years_remaining", 0))),
				int(status.get("until_year", 0)),
			]
		"pending":
			var offer: Dictionary = status.get("offer", {}) if typeof(status.get("offer", {})) == TYPE_DICTIONARY else {}
			var from_fid: String = str(offer.get("from", ""))
			var offer_years: int = int(offer.get("years", _years))
			if from_fid == player:
				return "Propuesta pendiente enviada a %s (%d años)" % [_state.get_faction_name(target), offer_years]
			return "Propuesta pendiente \u00b7 %s propone una alianza de %d años" % [_state.get_faction_name(from_fid), offer_years]
		_:
			return "Sin alianza"


## Resumen de alianzas vigentes del jugador: «Aliados (X años restantes)».
func _alliances_summary_text() -> String:
	var player: String = _state.player_faction
	var parts: Array[String] = []
	for alliance_value in (_dip.call("get_alliances", player) as Array):
		if typeof(alliance_value) != TYPE_DICTIONARY:
			continue
		var alliance: Dictionary = alliance_value
		var other: String = str(alliance.get("other", ""))
		parts.append("%s: %s" % [_state.get_faction_name(other), Advisor.alliance_status_text(player, other, self)])
	if parts.is_empty():
		return "Sin alianzas vigentes."
	return "Alianzas vigentes \u2014 " + " \u00b7 ".join(parts)


func _update_alliance_status() -> void:
	if not is_instance_valid(_alliance_status_label):
		return
	var player: String = _state.player_faction
	if _selected_target == "":
		var any_ally: bool = not (_dip.call("get_alliances", player) as Array).is_empty()
		_alliance_status_label.text = _alliances_summary_text()
		_alliance_status_label.add_theme_color_override("font_color", UIStyle.COLOR_GOLD if any_ally else UIStyle.COLOR_MUTED)
		return
	var status: Dictionary = _dip.call("get_alliance_status", player, _selected_target)
	_alliance_status_label.text = _alliance_detail_text(_selected_target)
	match str(status.get("state", "none")):
		"allied":
			_alliance_status_label.add_theme_color_override("font_color", UIStyle.COLOR_GOOD)
		"pending":
			_alliance_status_label.add_theme_color_override("font_color", UIStyle.COLOR_GOLD)
		_:
			_alliance_status_label.add_theme_color_override("font_color", UIStyle.COLOR_MUTED)


## Habilita/deshabilita «Proponer alianza» según el estado real: ya aliados,
## alianza vigente o propuesta pendiente ⇒ deshabilitado con motivo visible.
func _refresh_alliance_gate() -> void:
	if not is_instance_valid(_alliance_button):
		return
	var gate: Dictionary = Advisor.alliance_gate_reason(_state.player_faction, _selected_target, _years, self)
	var blocked: bool = bool(gate.get("blocked", false))
	_alliance_button.disabled = blocked
	_alliance_button.tooltip_text = str(gate.get("text", "")) if blocked else ""
	if is_instance_valid(_alliance_gate_label):
		_alliance_gate_label.text = str(gate.get("text", ""))
		_alliance_gate_label.visible = blocked and _alliance_gate_label.text != ""
		_alliance_gate_label.add_theme_color_override("font_color", UIStyle.COLOR_GOLD)


func _update_alliance_preview() -> void:
	if _preview_label == null:
		return
	_preview_label.text = _preview_text("evaluate_alliance", "alliance", _years)


# ---------------------------------------------------------------------------
# Tributo
# ---------------------------------------------------------------------------

func _build_tribute() -> void:
	_content.add_child(UIStyle.make_label(dip_text("screens.diplomacy.tribute_title"), 27, UIStyle.COLOR_GOLD))
	_content.add_child(UIStyle.make_label(dip_text("screens.diplomacy.tribute_hint"), 19, UIStyle.COLOR_MUTED, true))
	_content.add_child(UIStyle.make_label(dip_text("screens.diplomacy.relations_title"), 14, UIStyle.COLOR_GOLD))
	_add_target_grid("TributeTarget", "TributeTargets")
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "TributeSettingsRow"
	row.add_theme_constant_override("separation", 10)
	_content.add_child(row)
	row.add_child(UIStyle.make_label(dip_text("screens.diplomacy.tribute_gold"), 19, UIStyle.COLOR_TEXT))
	_tribute_gold_spin = _make_spin("TributeGoldSpin", 100, 400, 50, _gold, _on_tribute_gold_changed)
	row.add_child(_tribute_gold_spin)
	row.add_child(UIStyle.make_label(dip_text("screens.diplomacy.tribute_years"), 19, UIStyle.COLOR_TEXT))
	_tribute_years_spin = _make_spin("TributeYearsSpin", 1, 5, 1, _years, _on_tribute_years_changed)
	row.add_child(_tribute_years_spin)
	_preview_label = UIStyle.make_label("", 21, UIStyle.COLOR_GOLD, true)
	_preview_label.name = "TributePreviewLabel"
	_content.add_child(_preview_label)
	_update_tribute_preview()


func _update_tribute_preview() -> void:
	if _preview_label == null:
		return
	_preview_label.text = _preview_text("evaluate_tribute", "tribute", _years)


# ---------------------------------------------------------------------------
# Vasallaje
# ---------------------------------------------------------------------------

func _build_vassal() -> void:
	var player: String = _state.player_faction
	_content.add_child(UIStyle.make_label(dip_text("screens.diplomacy.vassal_title"), 27, UIStyle.COLOR_GOLD))
	_content.add_child(UIStyle.make_label(dip_text("screens.diplomacy.vassal_hint"), 19, UIStyle.COLOR_MUTED, true))
	var liege: String = str(_dip.call("get_liege", player))
	var status_label: Label = UIStyle.make_label("", 20, UIStyle.COLOR_GOLD, true)
	status_label.name = "VassalStatusLabel"
	status_label.visible = liege != ""
	if liege != "":
		status_label.text = dip_text("screens.diplomacy.vassal_is_vassal", {"faction": _state.get_faction_name(liege)})
	_content.add_child(status_label)
	_content.add_child(UIStyle.make_label(dip_text("screens.diplomacy.relations_title"), 14, UIStyle.COLOR_GOLD))
	_add_target_grid("VassalTarget", "VassalTargets", true)
	_preview_label = UIStyle.make_label("", 21, UIStyle.COLOR_GOLD, true)
	_preview_label.name = "VassalPreviewLabel"
	_content.add_child(_preview_label)
	_update_vassal_preview()


func _update_vassal_preview() -> void:
	if _preview_label == null:
		return
	_preview_label.text = _preview_text("evaluate_vassalage", "vassal", 0)


# ---------------------------------------------------------------------------
# Soborno
# ---------------------------------------------------------------------------

func _build_bribe() -> void:
	_content.add_child(UIStyle.make_label(dip_text("screens.diplomacy.bribe_title"), 27, UIStyle.COLOR_GOLD))
	_content.add_child(UIStyle.make_label(dip_text("screens.diplomacy.bribe_hint"), 19, UIStyle.COLOR_MUTED, true))
	_content.add_child(UIStyle.make_label(dip_text("screens.diplomacy.relations_title"), 14, UIStyle.COLOR_GOLD))
	_add_target_grid("BribeTarget", "BribeTargets", false, true)
	var cost: int = int(_dip.call("_cfg_int", "bribe.cost_gold", 200))
	var info: Label = UIStyle.make_label(dip_text("screens.diplomacy.bribe_cost", {"cost": cost}), 20, UIStyle.COLOR_TEXT, true)
	info.name = "BribeCostLabel"
	_content.add_child(info)
	var gate_label: Label = UIStyle.make_label(_bribe_gate_text(), 20, UIStyle.COLOR_GOLD, true)
	gate_label.name = "BribeGainLabel"
	_content.add_child(gate_label)
	var feedback: Label = UIStyle.make_label(_message, 21, UIStyle.COLOR_GOOD if _message_ok else UIStyle.COLOR_DANGER, true)
	feedback.name = "BribeFeedback"
	feedback.visible = _message != ""
	_content.add_child(feedback)


func _bribe_gate_text() -> String:
	if _selected_target == "":
		return dip_text("screens.diplomacy.target_none")
	return dip_text("screens.diplomacy.bribe_gain", {"gain": _bribe_gain(_selected_target)}) + " \u00b7 " + dip_text("screens.diplomacy.bribe_cost", {"cost": int(_dip.call("_cfg_int", "bribe.cost_gold", 200))})


func _bribe_gain(target: String) -> int:
	var base: float = float(_dip.call("_cfg_int", "bribe.base_relation_gain", 20))
	var diminishing: float = float(_dip.call("_cfg_float", "bribe.diminishing", 0.5))
	var min_gain: int = int(_dip.call("_cfg_int", "bribe.min_gain", 1))
	var count: int = 0
	var d: Variant = _dip.call("_dip")
	if typeof(d) == TYPE_DICTIONARY:
		var bribes: Variant = (d as Dictionary).get("bribes", {})
		if typeof(bribes) == TYPE_DICTIONARY:
			var pair: String = _state.player_faction + "|" + target if _state.player_faction < target else target + "|" + _state.player_faction
			var rec: Variant = (bribes as Dictionary).get(pair, null)
			if typeof(rec) == TYPE_DICTIONARY and int((rec as Dictionary).get("year", -1)) == _state.year:
				count = int((rec as Dictionary).get("count", 0))
	return maxi(min_gain, int(round(base * pow(diminishing, float(count)))))


# ---------------------------------------------------------------------------
# Paz
# ---------------------------------------------------------------------------

func _build_peace() -> void:
	_content.add_child(UIStyle.make_label(dip_text("screens.diplomacy.peace_title"), 27, UIStyle.COLOR_GOLD))
	_content.add_child(UIStyle.make_label(dip_text("screens.diplomacy.peace_hint"), 19, UIStyle.COLOR_MUTED, true))
	var parties: Array = _war_parties()
	if parties.is_empty():
		var empty: Label = UIStyle.make_label(dip_text("screens.diplomacy.peace_none"), 22, UIStyle.COLOR_MUTED, true)
		empty.name = "PeaceEmptyLabel"
		_content.add_child(empty)
		_preview_label = UIStyle.make_label(dip_text("screens.diplomacy.target_none"), 21, UIStyle.COLOR_GOLD, true)
		_preview_label.name = "PeacePreviewLabel"
		_content.add_child(_preview_label)
		return
	if not parties.has(_selected_target):
		_selected_target = str(parties[0])
	_content.add_child(UIStyle.make_label(dip_text("screens.diplomacy.relations_title"), 14, UIStyle.COLOR_GOLD))
	var list: VBoxContainer = VBoxContainer.new()
	list.name = "PeaceTargets"
	list.add_theme_constant_override("separation", 6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(list)
	for fid_value in parties:
		var fid: String = str(fid_value)
		var quarters: int = int(_dip.call("get_war_quarters", _state.player_faction, fid))
		var text: String = _target_line(fid) + " \u00b7 " + dip_text("screens.diplomacy.war_length", {"quarters": quarters})
		var button: Button = _make_button("PeaceTarget_%s_Button" % fid, text, "primary" if _selected_target == fid else "secondary", true, _on_target_pressed.bind(fid))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		list.add_child(button)
	_preview_label = UIStyle.make_label("", 21, UIStyle.COLOR_GOLD, true)
	_preview_label.name = "PeacePreviewLabel"
	_content.add_child(_preview_label)
	_update_peace_preview()


func _update_peace_preview() -> void:
	if _preview_label == null:
		return
	_preview_label.text = _preview_text("evaluate_peace", "peace", 0)


# ---------------------------------------------------------------------------
# Columna derecha
# ---------------------------------------------------------------------------

## Retrato TSB del soberano de la Casa seleccionada (o de la propia si no hay
## objetivo): misma fuente de arte que el mapa y la pantalla de Familia.
## R6 §10 — el soberano conserva el retrato TSB; cónyuge y heredero usan el
## pool de corte del sello de la Casa (nunca iniciales).
func _build_house_panel(right: VBoxContainer) -> void:
	var fid: String = _selected_target if _selected_target != "" else _state.player_faction
	if _fam == null or not _state.factions.has(fid):
		return
	var ruler: Dictionary = _fam.call("get_ruler", fid)
	if ruler.is_empty():
		return
	var ruler_name: String = str(ruler.get("name", ""))
	var panel: PanelContainer = UIStyle.make_panel(UIStyle.box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER_SOFT, 1, 12, 14, 10))
	panel.name = "HousePortraitPanel"
	right.add_child(panel)
	var panel_box: VBoxContainer = VBoxContainer.new()
	panel_box.name = "HousePortraitContent"
	panel_box.add_theme_constant_override("separation", 10)
	panel.add_child(panel_box)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel_box.add_child(row)
	var portrait_path: String = str(_fam.call("get_ruler_portrait_path", fid))
	var tsb_texture: Texture2D = Portraits.load_texture(portrait_path)
	var portrait_texture: Texture2D = tsb_texture
	var used_tsb: bool = tsb_texture != null
	if portrait_texture == null:
		# Sin retrato TSB (p. ej. gobernante heredado): pool de corte, rol ruler.
		portrait_texture = Portraits.portrait_for(fid, ruler, "ruler")
	var frame: PanelContainer = UIStyle.make_panel(UIStyle.box(_state.get_faction_color(fid).darkened(0.24), UIStyle.COLOR_GOLD, 2, 8, 4, 4))
	frame.name = "HouseRulerPortraitFrame"
	frame.custom_minimum_size = Vector2(92, 92)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(frame)
	if portrait_texture != null:
		var rect: TextureRect = TextureRect.new()
		rect.name = "PortraitTexture"
		rect.texture = portrait_texture
		rect.custom_minimum_size = Vector2(84, 84)
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.tooltip_text = dip_text("screens.family.portrait_alt", {"name": ruler_name})
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(rect)
		if used_tsb:
			frame.set_meta("court_portrait_path", portrait_path)
			frame.set_meta("court_pool_role", "")
			frame.set_meta("court_portrait_faction", fid)
		else:
			var ruler_info: Dictionary = Portraits.resolve_info(fid, ruler, "ruler")
			frame.set_meta("court_portrait_path", str(ruler_info.get("path", "")))
			frame.set_meta("court_pool_role", str(ruler_info.get("pool_role", "")))
			frame.set_meta("court_portrait_faction", str(ruler_info.get("faction", "")))
	else:
		# Último recurso sin TSB ni pool legible: marca neutra, nunca iniciales.
		var mark: Label = UIStyle.make_label("\u00b7", 32, UIStyle.COLOR_GOLD)
		mark.name = "PortraitFallbackMark"
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		frame.add_child(mark)
	var info: VBoxContainer = VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	row.add_child(info)
	info.add_child(UIStyle.make_label(dip_text("family.tree.eyebrow"), 13, UIStyle.COLOR_GOLD))
	info.add_child(UIStyle.make_label(ruler_name, 21, UIStyle.COLOR_TEXT, true))
	info.add_child(UIStyle.make_label(_state.get_faction_name(fid), 17, UIStyle.COLOR_MUTED, true))

	# R6 §10 — cónyuge y heredero de la Casa con retratos del pool (no tienen TSB).
	var spouse_value: Variant = _fam.call("get_spouse", fid)
	var heir_value: Variant = _fam.call("get_heir", fid)
	var spouse: Dictionary = spouse_value if typeof(spouse_value) == TYPE_DICTIONARY else {}
	var heir: Dictionary = heir_value if typeof(heir_value) == TYPE_DICTIONARY else {}
	if not spouse.is_empty() or not heir.is_empty():
		var family_row: HBoxContainer = HBoxContainer.new()
		family_row.name = "HouseFamilyRow"
		family_row.add_theme_constant_override("separation", 18)
		panel_box.add_child(family_row)
		if not spouse.is_empty():
			family_row.add_child(_house_mini_portrait(fid, spouse, "spouse", "HouseSpousePortrait", fam_text("family.tree.spouse_title")))
		if not heir.is_empty():
			family_row.add_child(_house_mini_portrait(fid, heir, "heir", "HouseHeirPortrait", fam_text("family.tree.heir_title")))


## Retrato pequeño (96 px) del pool para cónyuge/heredero de una Casa, con su
## papel y nombre debajo. Usa el mismo constructor/caché que el resto de la UI.
func _house_mini_portrait(fid: String, person: Dictionary, context_role: String, frame_name: String, heading: String) -> VBoxContainer:
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	var heading_label: Label = UIStyle.make_label(heading.to_upper(), 12, UIStyle.COLOR_GOLD)
	heading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(heading_label)
	var tooltip: String = dip_text("screens.family.portrait_alt", {"name": str(person.get("name", ""))})
	var accent: Color = _state.get_faction_color(fid) if _state.factions.has(fid) else Color(0, 0, 0, 0)
	col.add_child(Portraits.make_portrait_frame(fid, person, context_role, 96, frame_name, "PortraitTexture", tooltip, accent))
	var name_label: Label = UIStyle.make_label(str(person.get("name", "")), 15, UIStyle.COLOR_TEXT, true)
	name_label.name = frame_name + "Name"
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.custom_minimum_size.x = 96
	col.add_child(name_label)
	return col


func _build_right_panel(right: VBoxContainer) -> void:
	var player: String = _state.player_faction
	var panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_GOLD_DARK, 1, 14, 20))
	panel.name = "SupportPanel"
	right.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	box.add_child(UIStyle.make_label(dip_text("screens.diplomacy.support_title"), 14, UIStyle.COLOR_GOLD))
	var support_value: int = int(_dip.call("get_support", player))
	var detail: String = ""
	if support_value < int(_dip.call("_cfg_int", "support.low_threshold", 25)):
		detail = dip_text("screens.diplomacy.support_low", {"penalty": int(_dip.call("get_support_pg_penalty", player))})
	elif support_value >= int(_dip.call("_cfg_int", "support.high_threshold", 75)):
		detail = dip_text("screens.diplomacy.support_high", {"prestige": int(_dip.call("_cfg_int", "support.high_annual_prestige", 3))})
	else:
		detail = dip_text("screens.diplomacy.support_neutral")
	var detail_label: Label = UIStyle.make_label(detail, 21, UIStyle.COLOR_TEXT, true)
	detail_label.name = "SupportDetailLabel"
	box.add_child(detail_label)
	box.add_child(UIStyle.make_rule())
	var casus_lines: Array[String] = []
	for fid in _other_factions():
		var cb: Variant = _dip.call("get_casus_belli", player, fid)
		if typeof(cb) == TYPE_DICTIONARY and not (cb as Dictionary).is_empty():
			var reason: String = str((cb as Dictionary).get("reason", ""))
			var reason_key: String = "screens.diplomacy.casus_reason_" + reason
			var reason_text: String = dip_text(reason_key)
			if reason_text == reason_key:
				reason_text = reason
			casus_lines.append(dip_text("screens.diplomacy.casus_belli_line", {"faction": _short_name(fid), "reason": reason_text}))
	var casus_label: Label = UIStyle.make_label("\n".join(casus_lines), 18, UIStyle.COLOR_DANGER, true)
	casus_label.name = "CasusBelliLabel"
	casus_label.visible = not casus_lines.is_empty()
	box.add_child(casus_label)


## R7 §3 — Ficha de relación persistente (todas las pestañas): la Casa
## seleccionada y su estado de alianza («Aliados (X años restantes)», «Propuesta
## pendiente» o «Sin alianza»), recalculado desde el estado. Sin selección
## muestra el resumen de alianzas vigentes.
func _build_relation_card(right: VBoxContainer) -> void:
	var panel: PanelContainer = UIStyle.make_panel(UIStyle.box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER_SOFT, 1, 12, 14, 10))
	panel.name = "RelationCard"
	right.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.name = "RelationCardBox"
	box.add_theme_constant_override("separation", 3)
	panel.add_child(box)
	box.add_child(UIStyle.make_label("FICHA DE RELACIÓN", 14, UIStyle.COLOR_GOLD))
	var player: String = _state.player_faction
	if _selected_target != "" and _state.factions.has(_selected_target):
		var target: String = _selected_target
		box.add_child(UIStyle.make_label(_state.get_faction_name(target), 21, UIStyle.COLOR_TEXT, true))
		var rel: int = int(_dip.call("get_relation", player, target))
		var status: String = str(_dip.call("get_relation_status", player, target))
		var power: int = int(_dip.call("get_power", target))
		box.add_child(UIStyle.make_label("Relación %d (%s) \u00b7 potencia %d" % [rel, dip_text("diplomacy.relations." + status), power], 17, UIStyle.COLOR_MUTED, true))
		var ally_status: Dictionary = _dip.call("get_alliance_status", player, target)
		var ally_line: Label = UIStyle.make_label(_alliance_detail_text(target), 19, UIStyle.COLOR_GOLD, true)
		ally_line.name = "RelationAllianceLabel"
		match str(ally_status.get("state", "none")):
			"allied":
				ally_line.add_theme_color_override("font_color", UIStyle.COLOR_GOOD)
			"pending":
				ally_line.add_theme_color_override("font_color", UIStyle.COLOR_GOLD)
			_:
				ally_line.add_theme_color_override("font_color", UIStyle.COLOR_MUTED)
		box.add_child(ally_line)
	else:
		box.add_child(UIStyle.make_label("Sin Casa seleccionada", 21, UIStyle.COLOR_TEXT))
		box.add_child(UIStyle.make_label("Elige una Casa para ver su ficha de relación.", 17, UIStyle.COLOR_MUTED, true))
		var any_ally: bool = not (_dip.call("get_alliances", player) as Array).is_empty()
		var ally_line2: Label = UIStyle.make_label(_alliances_summary_text(), 18, UIStyle.COLOR_GOLD if any_ally else UIStyle.COLOR_MUTED, true)
		ally_line2.name = "RelationAllianceLabel"
		box.add_child(ally_line2)


# ---------------------------------------------------------------------------
# Handlers
# ---------------------------------------------------------------------------

func _on_tab_pressed(tab_id: String) -> void:
	# R7 §3: conservar la Casa seleccionada y la configuración al cambiar de
	# pestaña; el estado de alianza se recalcula desde el estado en el build().
	ui.go_to("diplomacy", {"tab": tab_id, "target": _selected_target, "years": _years, "gold": _gold})


func _on_target_pressed(fid: String) -> void:
	ui.go_to("diplomacy", {"tab": _tab, "target": fid, "years": _years, "gold": _gold})


func _on_alliance_years_changed(value: float) -> void:
	_years = clampi(int(value), 1, 5)
	_update_alliance_preview()
	_refresh_alliance_gate()


func _on_tribute_gold_changed(value: float) -> void:
	_gold = clampi(int(value), 100, 400)
	_update_tribute_preview()


func _on_tribute_years_changed(value: float) -> void:
	_years = clampi(int(value), 1, 5)
	_update_tribute_preview()


func _on_alliance_pressed() -> void:
	# R7 §3: defensa adicional en UI (el sistema también bloquea). No se llama a
	# propose_alliance si ya sois aliados o hay propuesta pendiente.
	var gate: Dictionary = Advisor.alliance_gate_reason(_state.player_faction, _selected_target, _years, self)
	if bool(gate.get("blocked", false)):
		ui.go_to("diplomacy", {"tab": "alliance", "message": str(gate.get("text", "")), "message_ok": false, "target": _selected_target, "years": _years})
		return
	var res: Dictionary = _dip.call("propose_alliance", _state.player_faction, _selected_target, _years)
	if bool(res.get("ok", false)):
		var msg: String = dip_text("screens.diplomacy.alliance_ok", {
			"faction": _state.get_faction_name(_selected_target),
			"years": int(res.get("years", _years)),
		})
		# R7 §3: conservar el objetivo para que la ficha y el botón muestren al
		# instante «Aliados (X años restantes)» y el bloqueo con motivo.
		ui.go_to("diplomacy", {"tab": "alliance", "message": msg, "message_ok": true, "target": _selected_target, "years": _years})
		return
	ui.go_to("diplomacy", {"tab": "alliance", "message": dip_error(str(res.get("reason", "invalid_argument"))), "message_ok": false, "target": _selected_target, "years": _years})


func _on_tribute_pressed() -> void:
	var res: Dictionary = _dip.call("propose_tribute", _state.player_faction, _selected_target, _gold, _years)
	if bool(res.get("ok", false)):
		var msg: String = dip_text("screens.diplomacy.tribute_ok", {
			"gold": int(res.get("gold_per_year", _gold)),
			"faction": _state.get_faction_name(_selected_target),
			"years": int(res.get("years", _years)),
		})
		ui.go_to("diplomacy", {"tab": "tribute", "message": msg, "message_ok": true})
		return
	ui.go_to("diplomacy", {"tab": "tribute", "message": dip_error(str(res.get("reason", "invalid_argument"))), "message_ok": false, "target": _selected_target, "years": _years, "gold": _gold})


func _on_vassal_pressed() -> void:
	var res: Dictionary = _dip.call("propose_vassalage", _state.player_faction, _selected_target)
	if bool(res.get("ok", false)):
		var msg: String = dip_text("screens.diplomacy.vassal_ok", {
			"faction": _state.get_faction_name(_selected_target),
			"gold": int(res.get("tribute_per_year", 0)),
		})
		ui.go_to("diplomacy", {"tab": "vassal", "message": msg, "message_ok": true})
		return
	ui.go_to("diplomacy", {"tab": "vassal", "message": dip_error(str(res.get("reason", "invalid_argument"))), "message_ok": false, "target": _selected_target})


func _on_bribe_pressed() -> void:
	var res: Dictionary = _dip.call("bribe", _state.player_faction, _selected_target)
	if bool(res.get("ok", false)):
		var msg: String = dip_text("screens.diplomacy.bribe_ok", {
			"faction": _state.get_faction_name(_selected_target),
			"gain": int(res.get("gain", 0)),
			"cost": int(res.get("cost", 0)),
		})
		ui.go_to("diplomacy", {"tab": "bribe", "message": msg, "message_ok": true})
		return
	ui.go_to("diplomacy", {"tab": "bribe", "message": dip_error(str(res.get("reason", "invalid_argument"))), "message_ok": false, "target": _selected_target})


func _on_peace_pressed() -> void:
	var res: Dictionary = _dip.call("propose_peace", _state.player_faction, _selected_target)
	if bool(res.get("ok", false)):
		var peace: Dictionary = res.get("peace", {}) if typeof(res.get("peace", {})) == TYPE_DICTIONARY else {}
		var msg: String = dip_text("screens.diplomacy.peace_ok", {
			"faction": _state.get_faction_name(_selected_target),
			"years": int(peace.get("years", 5)),
		})
		ui.go_to("diplomacy", {"tab": "peace", "message": msg, "message_ok": true})
		return
	ui.go_to("diplomacy", {"tab": "peace", "message": dip_error(str(res.get("reason", "invalid_argument"))), "message_ok": false, "target": _selected_target})


func _on_offer_accept_pressed(offer_id: String) -> void:
	var offer: Dictionary = _find_offer(offer_id)
	var res: Dictionary = _dip.call("accept_offer", offer_id)
	if not bool(res.get("ok", false)):
		ui.go_to("diplomacy", {"tab": "treaties", "message": dip_error(str(res.get("reason", "invalid_argument"))), "message_ok": false})
		return
	var kind: String = str(res.get("kind", offer.get("kind", "")))
	var from_fid: String = str(res.get("from", offer.get("from", "")))
	var from_name: String = _state.get_faction_name(from_fid)
	var msg: String = ""
	match kind:
		"peace":
			var peace: Dictionary = res.get("peace", {}) if typeof(res.get("peace", {})) == TYPE_DICTIONARY else {}
			msg = dip_text("screens.diplomacy.peace_ok", {"faction": from_name, "years": int(peace.get("years", 5))})
		"alliance":
			msg = dip_text("screens.diplomacy.alliance_ok", {"faction": from_name, "years": int(res.get("years", offer.get("years", 3)))})
		"tribute":
			var treaty: Dictionary = res.get("treaty", {}) if typeof(res.get("treaty", {})) == TYPE_DICTIONARY else {}
			msg = dip_text("screens.diplomacy.tribute_ok", {
				"gold": int(treaty.get("gold_per_year", offer.get("gold_per_year", 0))),
				"faction": from_name,
				"years": int(treaty.get("years", offer.get("years", 3))),
			})
		_:
			msg = ""
	ui.go_to("diplomacy", {"tab": "treaties", "message": msg, "message_ok": true})


func _on_offer_reject_pressed(offer_id: String) -> void:
	var res: Dictionary = _dip.call("reject_offer", offer_id)
	if bool(res.get("ok", false)):
		ui.go_to("diplomacy", {"tab": "treaties"})
		return
	ui.go_to("diplomacy", {"tab": "treaties", "message": dip_error(str(res.get("reason", "invalid_argument"))), "message_ok": false})


func _on_government_pressed() -> void:
	if not _state.is_campaign:
		return
	ui.go_to("governors")


func _on_back_pressed() -> void:
	ui.go_to("council", {"ministry": "diplomacy"})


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
	button.custom_minimum_size.x = 250
	button.tooltip_text = dip_text("help.%s.title" % context_id)
	return button


func _make_spin(node_name: String, min_value: int, max_value: int, step: int, value: int, changed: Callable) -> SpinBox:
	var spin: SpinBox = SpinBox.new()
	spin.name = node_name
	spin.min_value = min_value
	spin.max_value = max_value
	spin.step = step
	spin.value = value
	spin.custom_minimum_size = Vector2(130, 44)
	spin.add_theme_font_size_override("font_size", 20)
	spin.value_changed.connect(changed)
	return spin


func _add_footer_spacer(footer: HBoxContainer) -> void:
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)


func _add_target_grid(prefix: String, grid_name: String, with_power: bool = false, with_bribe: bool = false) -> void:
	var player: String = _state.player_faction
	var grid: GridContainer = GridContainer.new()
	grid.name = grid_name
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(grid)
	for fid in _other_factions():
		var text: String = _target_line(fid)
		var ally_state: String = str((_dip.call("get_alliance_status", player, fid) as Dictionary).get("state", "none"))
		if ally_state == "allied" or ally_state == "pending":
			text += " \u00b7 " + Advisor.alliance_status_text(player, fid, self)
		if with_power:
			text += " \u00b7 " + dip_text("screens.diplomacy.power_line", {"power": int(_dip.call("get_power", fid))})
		if with_bribe:
			text += " \u00b7 " + dip_text("screens.diplomacy.bribe_gain", {"gain": _bribe_gain(fid)})
		var button: Button = _make_button("%s_%s_Button" % [prefix, fid], text, "primary" if _selected_target == fid else "secondary", true, _on_target_pressed.bind(fid))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.x = 300
		grid.add_child(button)


func _other_factions() -> Array[String]:
	var out: Array[String] = []
	for fid_var in _state.factions.keys():
		var fid: String = str(fid_var)
		if fid == _state.player_faction:
			continue
		out.append(fid)
	out.sort_custom(func(a: String, b: String) -> bool:
		return _short_name(a).naturalnocasecmp_to(_short_name(b)) < 0)
	return out


func _war_parties() -> Array[String]:
	var out: Array[String] = []
	if _mil == null:
		return out
	var player: String = _state.player_faction
	for wv in (_mil.get_wars(player) as Array):
		if typeof(wv) != TYPE_DICTIONARY:
			continue
		var war: Dictionary = wv
		var a: String = str(war.get("a", ""))
		var b: String = str(war.get("b", ""))
		var other: String = b if a == player else a
		if other == "" or other == player or out.has(other):
			continue
		if _state.factions.has(other):
			out.append(other)
	out.sort_custom(func(a: String, b: String) -> bool:
		return _short_name(a).naturalnocasecmp_to(_short_name(b)) < 0)
	return out


func _short_name(fid: String) -> String:
	var faction: Dictionary = _state.get_faction(fid)
	return str(faction.get("short_name", faction.get("name", fid)))


func _target_line(fid: String) -> String:
	var rel: int = int(_dip.call("get_relation", _state.player_faction, fid))
	var status: String = str(_dip.call("get_relation_status", _state.player_faction, fid))
	return dip_text("screens.diplomacy.target_line", {
		"faction": _short_name(fid),
		"relation": rel,
		"status": dip_text("diplomacy.relations." + status),
	})


func _preview_text(eval_method: String, _action: String, years: int) -> String:
	if _selected_target == "":
		return dip_text("screens.diplomacy.target_none")
	var ev: Variant = null
	match eval_method:
		"evaluate_alliance":
			ev = _dip.call(eval_method, _state.player_faction, _selected_target, years)
		"evaluate_tribute":
			ev = _dip.call(eval_method, _state.player_faction, _selected_target, _gold, years)
		_:
			ev = _dip.call(eval_method, _state.player_faction, _selected_target)
	if typeof(ev) != TYPE_DICTIONARY:
		return dip_text("screens.diplomacy.target_none")
	var eval: Dictionary = ev
	var ok: bool = bool(eval.get("ok", false))
	var text: String = dip_text("screens.diplomacy.preview_ok" if ok else "screens.diplomacy.preview_no", {
		"score": int(eval.get("score", 0)),
		"threshold": int(eval.get("threshold", 0)),
	})
	if not ok:
		var reason: String = str(eval.get("reason", ""))
		if reason == "already_allied" or reason == "treaty_active":
			# R7 §3: el motivo del bloqueo ya es específico; no hablar de «umbral».
			text = dip_error(reason)
		elif reason != "" and reason != "relation_too_low":
			text += " \u00b7 " + dip_error(reason)
	return text


func _find_offer(offer_id: String) -> Dictionary:
	for ov in (_dip.call("get_offers_to", _state.player_faction) as Array):
		if typeof(ov) == TYPE_DICTIONARY and str((ov as Dictionary).get("id", "")) == offer_id:
			return (ov as Dictionary).duplicate(true)
	return {}


func get_active_tab() -> String:
	return _tab
