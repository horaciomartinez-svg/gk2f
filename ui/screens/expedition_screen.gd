extends BaseScreen
## Expedición comercial guiada en 3 pasos (R2): destino → mercaderes/capital → confirmar.
## La estimación usa la función determinista de mejor comercio del motor.

var _eco: EconomySystem
var _state: GameState
var _engine: TurnEngine
var _step: int = 1
var _origin: String = ""
var _dest: String = ""
var _sent: bool = false
var _merchants_spin: SpinBox
var _capital_spin: SpinBox
var _estimate_labels: Dictionary = {}
var _estimate_error: Label


func get_help_context() -> String:
	return "expedition"


func build() -> void:
	_eco = self.eco()
	_state = get_node("/root/State") as GameState
	_engine = get_node("/root/Engine") as TurnEngine
	if _eco == null or _state == null:
		return
	_step = clampi(int(params.get("step", 1)), 1, 3)
	_sent = bool(params.get("sent", false))
	if _sent:
		_step = 3
	_origin = _eco.get_market_hub(_state.player_faction)
	_dest = str(params.get("dest", ""))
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
	title_box.add_child(UIStyle.make_label(eco_text("screens.expedition.title"), 42, UIStyle.COLOR_TEXT))
	title_box.add_child(UIStyle.make_label(eco_text("screens.expedition.subtitle", {"quarters": _return_quarters()}), 21, UIStyle.COLOR_MUTED))
	var header_spacer: Control = Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	header.add_child(make_help_button("expedition", "?"))

	# Barra de paso.
	var step_row: HBoxContainer = HBoxContainer.new()
	step_row.add_theme_constant_override("separation", 18)
	page.add_child(step_row)
	var step_title_key: String = "screens.expedition.step_%d" % _step
	var step_indicator: Label = UIStyle.make_label(eco_text("screens.expedition.step_indicator", {"step": _step}), 22, UIStyle.COLOR_GOLD)
	step_indicator.name = "StepIndicator"
	step_row.add_child(step_indicator)
	step_row.add_child(UIStyle.make_label(eco_text(step_title_key), 28, UIStyle.COLOR_TEXT))
	var step_spacer: Control = Control.new()
	step_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	step_row.add_child(step_spacer)
	if _step == 2 and _dest != "" and _state.regions.has(_dest):
		step_row.add_child(UIStyle.make_label(eco_text("screens.expedition.destination_line", {"destination": _state.get_region_name(_dest), "faction": _state.get_faction_name(str(_state.get_region(_dest).get("faction", "")))}), 20, UIStyle.COLOR_MUTED, true))

	var feedback_text: String = str(params.get("message", ""))
	var feedback_ok: bool = bool(params.get("message_ok", true))
	var feedback: Label = UIStyle.make_label(feedback_text, 20, UIStyle.COLOR_GOOD if feedback_ok else UIStyle.COLOR_DANGER, true)
	feedback.name = "ExpeditionFeedback"
	feedback.visible = feedback_text != ""
	page.add_child(feedback)

	var content: HBoxContainer = HBoxContainer.new()
	content.add_theme_constant_override("separation", 22)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(content)

	var left: VBoxContainer = VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 12)
	content.add_child(left)
	if _sent:
		_build_step_three(left)
	else:
		match _step:
			1:
				_build_step_one(left)
			2:
				_build_step_two(left)
			_:
				_build_step_three(left)

	var right: VBoxContainer = VBoxContainer.new()
	right.custom_minimum_size.x = 400
	right.add_theme_constant_override("separation", 14)
	content.add_child(right)
	var advice_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_GOLD_DARK, 1, 14, 20))
	# Tras enviar la expedición, la guía de los pasos ya no aplica: manda el panel de éxito.
	advice_panel.visible = not _sent
	right.add_child(advice_panel)
	var advice_box: VBoxContainer = VBoxContainer.new()
	advice_box.add_theme_constant_override("separation", 8)
	advice_panel.add_child(advice_box)
	advice_box.add_child(UIStyle.make_label(eco_text("screens.expedition.step_advice_title"), 14, UIStyle.COLOR_GOLD))
	var advice_key: String = "screens.expedition.advisor_step_%d" % (3 if _sent else _step)
	var advice: Label = UIStyle.make_label(eco_text(advice_key), 20, UIStyle.COLOR_TEXT, true)
	advice.name = "StepAdvice"
	advice_box.add_child(advice)
	add_advisor("expedition", right)
	var fill: Control = Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(fill)
	if _step == 1 and not _sent:
		var back_button: Button = make_close_button("BackButton", eco_text("screens.expedition.back_council"), _on_cancel_pressed)
		back_button.custom_minimum_size.x = 0
		right.add_child(back_button)
	elif _step == 2 and not _sent:
		var prev_right: Button = make_close_button("PrevButton", eco_text("screens.expedition.prev"), _on_prev_pressed)
		prev_right.custom_minimum_size.x = 0
		right.add_child(prev_right)
		var cancel_button: Button = make_close_button("CancelButton", eco_text("screens.expedition.cancel"), _on_cancel_pressed)
		cancel_button.custom_minimum_size.x = 0
		right.add_child(cancel_button)
	elif _step == 3 and not _sent:
		var prev_right3: Button = make_close_button("PrevButton", eco_text("screens.expedition.prev"), _on_prev_pressed)
		prev_right3.custom_minimum_size.x = 0
		right.add_child(prev_right3)
		var cancel_button3: Button = make_close_button("CancelButton", eco_text("screens.expedition.cancel"), _on_cancel_pressed)
		cancel_button3.custom_minimum_size.x = 0
		right.add_child(cancel_button3)


# ---------------------------------------------------------------------------
# Paso 1 — destino
# ---------------------------------------------------------------------------

func _build_step_one(parent: VBoxContainer) -> void:
	var eco: EconomySystem = _eco
	var available: int = eco.get_available_merchants(_state.player_faction)
	var capital_ref: int = clampi(_state.treasury, 100, 1000)
	var merchants_ref: int = maxi(1, available)
	if available <= 0:
		var warning: Label = UIStyle.make_label(eco_text("screens.expedition.no_available"), 21, UIStyle.COLOR_DANGER, true)
		warning.name = "NoMerchantsWarning"
		parent.add_child(warning)
	var panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER, 1, 14, 22))
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var intro_row: HBoxContainer = HBoxContainer.new()
	intro_row.add_theme_constant_override("separation", 12)
	box.add_child(intro_row)
	intro_row.add_child(UIStyle.make_label(eco_text("screens.expedition.destinations_title"), 15, UIStyle.COLOR_GOLD))
	var list_spacer: Control = Control.new()
	list_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intro_row.add_child(list_spacer)
	intro_row.add_child(UIStyle.make_label(eco_text("screens.expedition.dest_intro"), 17, UIStyle.COLOR_MUTED, true))

	# Candidatos: regiones ajenas ordenadas por beneficio esperado.
	var candidates: Array = []
	for rid_var in _state.regions.keys():
		var rid: String = str(rid_var)
		var region: Dictionary = _state.get_region(rid)
		if str(region.get("faction", "")) == _state.player_faction or rid == _origin:
			continue
		var best: Dictionary = eco.get_best_trade(_origin, rid, merchants_ref, capital_ref)
		candidates.append({"rid": rid, "best": best})
	candidates.sort_custom(func(a: Variant, b: Variant) -> bool:
		var ea: int = int((a as Dictionary).get("best", {}).get("expected_profit", -999999)) if bool((a as Dictionary).get("best", {}).get("ok", false)) else -999999
		var eb: int = int((b as Dictionary).get("best", {}).get("expected_profit", -999999)) if bool((b as Dictionary).get("best", {}).get("ok", false)) else -999999
		if ea != eb:
			return ea > eb
		return str((a as Dictionary).get("rid", "")) < str((b as Dictionary).get("rid", "")))
	var count_label: Label = UIStyle.make_label(eco_text("screens.expedition.destinations_count", {"count": candidates.size()}), 17, UIStyle.COLOR_MUTED)
	count_label.name = "DestinationsCount"
	box.add_child(count_label)
	box.add_child(UIStyle.make_rule())

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 3)
	scroll.add_child(rows)

	# Cabecera.
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	rows.add_child(head)
	head.add_child(_cell(eco_text("screens.expedition.destination"), 200, 13, UIStyle.COLOR_GOLD))
	head.add_child(_cell(eco_text("screens.expedition.owner"), 130, 13, UIStyle.COLOR_GOLD))
	head.add_child(_cell(eco_text("screens.expedition.culture"), 110, 13, UIStyle.COLOR_GOLD))
	head.add_child(_cell(eco_text("screens.expedition.terrain"), 100, 13, UIStyle.COLOR_GOLD))
	head.add_child(_cell(eco_text("screens.expedition.best_good"), 120, 13, UIStyle.COLOR_GOLD))
	head.add_child(_cell(eco_text("screens.expedition.est_profit"), 130, 13, UIStyle.COLOR_GOLD))
	head.add_child(_cell("", 105, 13, UIStyle.COLOR_GOLD))
	rows.add_child(UIStyle.make_rule())

	for cand_value in candidates:
		var cand: Dictionary = cand_value
		var rid: String = str(cand.get("rid", ""))
		var region: Dictionary = _state.get_region(rid)
		var best: Dictionary = cand.get("best", {})
		var row: HBoxContainer = HBoxContainer.new()
		row.name = "DestRow_" + rid
		row.add_theme_constant_override("separation", 10)
		row.custom_minimum_size.y = 42
		rows.add_child(row)
		row.add_child(_cell(str(region.get("name", rid)), 200, 19, UIStyle.COLOR_TEXT))
		row.add_child(_cell(_short_faction_name(str(region.get("faction", ""))), 130, 17, UIStyle.COLOR_MUTED))
		row.add_child(_cell(eco.get_zone_name(str(region.get("culture", ""))), 110, 17, UIStyle.COLOR_MUTED))
		var terrain_text: String = eco_text("terrain." + str(region.get("terrain", "")))
		if terrain_text == "terrain." + str(region.get("terrain", "")):
			terrain_text = str(region.get("terrain", ""))
		row.add_child(_cell(terrain_text, 100, 17, UIStyle.COLOR_MUTED))
		if bool(best.get("ok", false)):
			row.add_child(_cell(eco.get_good_name(str(best.get("good_id", ""))), 120, 18, UIStyle.COLOR_TEXT))
			row.add_child(_cell(eco_text("screens.expedition.expected", {"gold": int(best.get("expected_profit", 0))}), 130, 18, UIStyle.COLOR_GOLD))
		else:
			row.add_child(_cell(eco_text("common.unknown"), 120, 18, UIStyle.COLOR_MUTED))
			row.add_child(_cell(eco_text("screens.expedition.expected", {"gold": 0}), 130, 18, UIStyle.COLOR_MUTED))
		var choose: Button = Button.new()
		choose.name = "ChooseDest_" + rid
		choose.text = eco_text("screens.expedition.choose")
		UIStyle.apply_button(choose, "secondary", true)
		choose.custom_minimum_size.x = 105
		choose.pressed.connect(_on_choose_dest.bind(rid))
		row.add_child(choose)


# ---------------------------------------------------------------------------
# Paso 2 — mercaderes y capital
# ---------------------------------------------------------------------------

func _build_step_two(parent: VBoxContainer) -> void:
	var eco: EconomySystem = _eco
	var available: int = eco.get_available_merchants(_state.player_faction)
	if _dest == "" or not _state.regions.has(_dest):
		parent.add_child(_error_label("ExpeditionError", eco.error_text("invalid_destination")))
		parent.add_child(make_close_button("PrevButton", eco_text("screens.expedition.prev"), _on_prev_pressed))
		return
	if available <= 0:
		var no_merchants: Label = _error_label("ExpeditionError", eco.error_text("no_merchants"))
		parent.add_child(no_merchants)
		parent.add_child(UIStyle.make_label(eco_text("screens.expedition.no_available"), 20, UIStyle.COLOR_MUTED, true))
		return

	var panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER, 1, 14, 24))
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	box.add_child(UIStyle.make_label(eco_text("screens.expedition.controls_title"), 15, UIStyle.COLOR_GOLD))

	var merchants_default: int = clampi(int(params.get("merchants", mini(2, available))), 1, available)
	var max_capital: int = maxi(50, _state.treasury)
	var capital_default: int = clampi(int(params.get("capital", mini(500, max_capital))), 50, max_capital)

	var controls: HBoxContainer = HBoxContainer.new()
	controls.add_theme_constant_override("separation", 28)
	box.add_child(controls)
	var m_box: VBoxContainer = VBoxContainer.new()
	m_box.add_theme_constant_override("separation", 4)
	controls.add_child(m_box)
	m_box.add_child(UIStyle.make_label(eco_text("screens.expedition.merchants"), 21, UIStyle.COLOR_TEXT))
	_merchants_spin = SpinBox.new()
	_merchants_spin.name = "MerchantsSpin"
	_merchants_spin.min_value = 1
	_merchants_spin.max_value = available
	_merchants_spin.step = 1
	_merchants_spin.value = merchants_default
	_style_spin(_merchants_spin)
	m_box.add_child(_merchants_spin)
	var avail_label: Label = UIStyle.make_label(eco_text("screens.expedition.available", {"n": available}), 17, UIStyle.COLOR_MUTED)
	avail_label.name = "AvailableMerchantsLabel"
	m_box.add_child(avail_label)
	var c_box: VBoxContainer = VBoxContainer.new()
	c_box.add_theme_constant_override("separation", 4)
	controls.add_child(c_box)
	c_box.add_child(UIStyle.make_label(eco_text("screens.expedition.capital"), 21, UIStyle.COLOR_TEXT))
	_capital_spin = SpinBox.new()
	_capital_spin.name = "CapitalSpin"
	_capital_spin.min_value = 50
	_capital_spin.max_value = max_capital
	_capital_spin.step = 50
	_capital_spin.value = capital_default
	_style_spin(_capital_spin)
	c_box.add_child(_capital_spin)
	c_box.add_child(UIStyle.make_label(eco_text("screens.market.treasury_line", {"gold": _state.treasury}), 17, UIStyle.COLOR_MUTED))
	box.add_child(UIStyle.make_label(eco_text("screens.expedition.capital_hint"), 17, UIStyle.COLOR_MUTED, true))
	box.add_child(UIStyle.make_rule())

	var estimate_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_BORDER_SOFT, 1, 12, 18))
	box.add_child(estimate_panel)
	var estimate_box: VBoxContainer = VBoxContainer.new()
	estimate_box.add_theme_constant_override("separation", 4)
	estimate_panel.add_child(estimate_box)
	estimate_box.add_child(UIStyle.make_label(eco_text("screens.expedition.estimated_title"), 15, UIStyle.COLOR_GOLD))
	for spec in [
		["best", "EstimateBestGood"], ["origin", "EstimateOriginPrice"], ["dest", "EstimateDestinationPrice"],
		["units", "EstimateUnits"], ["capital", "EstimateCapitalUsed"], ["revenue", "EstimateRevenue"],
		["gross", "EstimateGross"], ["risk", "EstimateRisk"], ["expected", "EstimateExpectedProfit"],
	]:
		var label: Label = UIStyle.make_label("", 20, UIStyle.COLOR_TEXT, true)
		label.name = str(spec[1])
		estimate_box.add_child(label)
		_estimate_labels[str(spec[0])] = label
	_estimate_error = UIStyle.make_label("", 19, UIStyle.COLOR_DANGER, true)
	_estimate_error.name = "EstimateError"
	_estimate_error.visible = false
	box.add_child(_estimate_error)

	var footer: HBoxContainer = HBoxContainer.new()
	footer.add_theme_constant_override("separation", 14)
	footer.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(footer)
	var next_button: Button = Button.new()
	next_button.name = "NextButton"
	next_button.text = eco_text("screens.expedition.next")
	UIStyle.apply_button(next_button, "primary", false)
	next_button.custom_minimum_size.x = 200
	next_button.pressed.connect(_on_next_pressed)
	footer.add_child(next_button)

	_merchants_spin.value_changed.connect(_on_params_changed)
	_capital_spin.value_changed.connect(_on_params_changed)
	_update_estimate()


# ---------------------------------------------------------------------------
# Paso 3 — confirmar / enviada
# ---------------------------------------------------------------------------

func _build_step_three(parent: VBoxContainer) -> void:
	var eco: EconomySystem = _eco
	var merchants: int = int(params.get("merchants", 0))
	var capital: int = int(params.get("capital", 0))
	if _sent:
		var dest_name: String = _state.get_region_name(_dest) if _dest != "" else "—"
		var panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_GOOD, 1, 16, 32))
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		parent.add_child(panel)
		var box: VBoxContainer = VBoxContainer.new()
		box.add_theme_constant_override("separation", 16)
		panel.add_child(box)
		var heading: Label = UIStyle.make_label(eco_text("screens.expedition.success_title"), 36, UIStyle.COLOR_GOOD)
		heading.name = "ExpeditionSuccessTitle"
		box.add_child(heading)
		box.add_child(UIStyle.make_rule())
		var text: Label = UIStyle.make_label(eco_text("screens.expedition.success_text", {
			"destination": dest_name,
			"merchants": merchants,
			"capital": int(params.get("capital", 0)),
			"return_label": str(params.get("return_label", "—")),
		}), 24, UIStyle.COLOR_TEXT, true)
		text.name = "ExpeditionSuccessText"
		box.add_child(text)
		box.add_child(UIStyle.make_label(eco_text("screens.expedition.advisor_step_3"), 19, UIStyle.COLOR_MUTED, true))
		var spacer: Control = Control.new()
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.add_child(spacer)
		var done: Button = Button.new()
		done.name = "ExpeditionDoneButton"
		done.text = eco_text("screens.expedition.back_map")
		UIStyle.apply_button(done, "primary", false)
		done.custom_minimum_size.x = 260
		done.size_flags_horizontal = Control.SIZE_SHRINK_END
		done.pressed.connect(_on_done_pressed)
		box.add_child(done)
		return

	var estimate: Dictionary = eco.estimate_expedition(_state.player_faction, _origin, _dest, merchants, capital)
	var panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER, 1, 14, 24))
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	box.add_child(UIStyle.make_label(eco_text("screens.expedition.summary_title"), 15, UIStyle.COLOR_GOLD))
	box.add_child(UIStyle.make_rule())
	var dest_name: String = _state.get_region_name(_dest) if _dest != "" else "—"
	var dest_faction: String = _state.get_faction_name(str(_state.get_region(_dest).get("faction", ""))) if _dest != "" and _state.regions.has(_dest) else "—"
	box.add_child(UIStyle.make_label(eco_text("screens.expedition.destination_line", {"destination": dest_name, "faction": dest_faction}), 24, UIStyle.COLOR_TEXT, true))
	box.add_child(UIStyle.make_label(eco_text("screens.expedition.merchants_line", {"merchants": merchants}), 22, UIStyle.COLOR_TEXT))
	box.add_child(UIStyle.make_label(eco_text("screens.expedition.capital_line", {"capital": capital}), 22, UIStyle.COLOR_TEXT))
	box.add_child(UIStyle.make_label(eco_text("screens.expedition.return_line", {"label": _preview_return_label()}), 22, UIStyle.COLOR_TEXT))
	box.add_child(UIStyle.make_rule())
	if bool(estimate.get("ok", false)):
		var rows: VBoxContainer = VBoxContainer.new()
		rows.add_theme_constant_override("separation", 4)
		box.add_child(rows)
		rows.add_child(UIStyle.make_label(eco_text("screens.expedition.best_good") + ": " + eco.get_good_name(str(estimate.get("good_id", ""))), 22, UIStyle.COLOR_GOLD))
		rows.add_child(UIStyle.make_label(eco_text("screens.expedition.origin_price", {"price": "%.2f" % float(estimate.get("origin_price", 0.0))}), 21, UIStyle.COLOR_TEXT))
		rows.add_child(UIStyle.make_label(eco_text("screens.expedition.destination_price", {"price": "%.2f" % float(estimate.get("destination_price", 0.0))}), 21, UIStyle.COLOR_TEXT))
		rows.add_child(UIStyle.make_label(eco_text("screens.expedition.units", {"n": int(estimate.get("units", 0))}), 21, UIStyle.COLOR_TEXT))
		rows.add_child(UIStyle.make_label(eco_text("screens.expedition.capital_used", {"gold": int(estimate.get("capital_used", 0))}), 21, UIStyle.COLOR_TEXT))
		rows.add_child(UIStyle.make_label(eco_text("screens.expedition.revenue", {"gold": int(estimate.get("revenue", 0))}), 21, UIStyle.COLOR_TEXT))
		rows.add_child(UIStyle.make_label(eco_text("screens.expedition.gross", {"gold": int(estimate.get("gross_profit", 0))}), 21, UIStyle.COLOR_TEXT))
		rows.add_child(UIStyle.make_label(eco_text("screens.expedition.risk", {"risk": _risk_percent(float(estimate.get("risk", 0.0))), "label": _risk_label(float(estimate.get("risk", 0.0)))}), 21, UIStyle.COLOR_TEXT))
		rows.add_child(UIStyle.make_label(eco_text("screens.expedition.expected", {"gold": int(estimate.get("expected_profit", 0))}), 24, UIStyle.COLOR_GOLD))
	else:
		box.add_child(_error_label("EstimateError", eco.error_text(str(estimate.get("reason", "invalid_argument")))))
	var confirm_error: Label = _error_label("ConfirmError", "")
	confirm_error.visible = false
	box.add_child(confirm_error)
	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(spacer)
	var actions: HBoxContainer = HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 14)
	box.add_child(actions)
	var confirm: Button = Button.new()
	confirm.name = "ConfirmExpeditionButton"
	confirm.text = eco_text("screens.expedition.confirm")
	UIStyle.apply_button(confirm, "primary", false)
	confirm.custom_minimum_size.x = 280
	confirm.disabled = not bool(estimate.get("ok", false))
	confirm.pressed.connect(_on_confirm_pressed.bind(merchants, capital))
	actions.add_child(confirm)


# ---------------------------------------------------------------------------
# Handlers
# ---------------------------------------------------------------------------

func _on_choose_dest(rid: String) -> void:
	if _eco == null or _state == null:
		return
	if _eco.get_available_merchants(_state.player_faction) <= 0:
		ui.go_to("expedition", {"step": 1, "message": _eco.error_text("no_merchants"), "message_ok": false})
		return
	ui.go_to("expedition", {"step": 2, "dest": rid})


func _on_params_changed(_value: float) -> void:
	_update_estimate()


func _on_next_pressed() -> void:
	if _merchants_spin == null or _capital_spin == null:
		return
	var merchants: int = int(round(_merchants_spin.value))
	var capital: int = int(round(_capital_spin.value))
	var res: Dictionary = _eco.estimate_expedition(_state.player_faction, _origin, _dest, merchants, capital)
	if not bool(res.get("ok", false)):
		if is_instance_valid(_estimate_error):
			_estimate_error.text = _eco.error_text(str(res.get("reason", "invalid_argument")))
			_estimate_error.visible = true
		return
	ui.go_to("expedition", {"step": 3, "dest": _dest, "merchants": merchants, "capital": capital})


func _on_prev_pressed() -> void:
	if _step == 3 and not _sent:
		ui.go_to("expedition", {"step": 2, "dest": _dest, "merchants": int(params.get("merchants", 2)), "capital": int(params.get("capital", 500))})
	elif _step == 2:
		ui.go_to("expedition", {"step": 1})
	else:
		ui.go_to("council", {"ministry": "economy"})


func _on_cancel_pressed() -> void:
	ui.go_to("council", {"ministry": "economy"})


func _on_confirm_pressed(merchants: int, capital: int) -> void:
	var res: Dictionary = _eco.send_expedition(_state.player_faction, _origin, _dest, merchants, capital)
	if bool(res.get("ok", false)):
		ui.go_to("expedition", {"step": 3, "sent": true, "dest": _dest, "merchants": merchants, "capital": int(res.get("capital_used", capital)), "return_label": str(res.get("return_label", ""))})
		return
	var err: Label = find_child("ConfirmError", true, false) as Label
	if err != null:
		err.text = _eco.error_text(str(res.get("reason", "invalid_argument")))
		err.visible = true
	if is_instance_valid(advisor_panel):
		var advisor_label: Label = advisor_panel.find_child("AdvisorText", true, false) as Label
		if advisor_label != null:
			advisor_label.text = _eco.error_text(str(res.get("reason", "invalid_argument")))
		refresh_advisor()


func _on_done_pressed() -> void:
	ui.go_to("map")


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _update_estimate() -> void:
	if _eco == null or _state == null or _merchants_spin == null or _capital_spin == null:
		return
	var merchants: int = int(round(_merchants_spin.value))
	var capital: int = int(round(_capital_spin.value))
	var res: Dictionary = _eco.estimate_expedition(_state.player_faction, _origin, _dest, merchants, capital)
	if not bool(res.get("ok", false)):
		for key in _estimate_labels.keys():
			(_estimate_labels[key] as Label).text = "—"
		if is_instance_valid(_estimate_error):
			_estimate_error.text = _eco.error_text(str(res.get("reason", "invalid_argument")))
			_estimate_error.visible = true
		return
	if is_instance_valid(_estimate_error):
		_estimate_error.visible = false
	(_estimate_labels["best"] as Label).text = eco_text("screens.expedition.best_good") + ": " + _eco.get_good_name(str(res.get("good_id", "")))
	(_estimate_labels["origin"] as Label).text = eco_text("screens.expedition.origin_price", {"price": "%.2f" % float(res.get("origin_price", 0.0))})
	(_estimate_labels["dest"] as Label).text = eco_text("screens.expedition.destination_price", {"price": "%.2f" % float(res.get("destination_price", 0.0))})
	(_estimate_labels["units"] as Label).text = eco_text("screens.expedition.units", {"n": int(res.get("units", 0))})
	(_estimate_labels["capital"] as Label).text = eco_text("screens.expedition.capital_used", {"gold": int(res.get("capital_used", 0))})
	(_estimate_labels["revenue"] as Label).text = eco_text("screens.expedition.revenue", {"gold": int(res.get("revenue", 0))})
	(_estimate_labels["gross"] as Label).text = eco_text("screens.expedition.gross", {"gold": int(res.get("gross_profit", 0))})
	var risk: float = float(res.get("risk", 0.0))
	(_estimate_labels["risk"] as Label).text = eco_text("screens.expedition.risk", {"risk": _risk_percent(risk), "label": _risk_label(risk)})
	(_estimate_labels["expected"] as Label).text = eco_text("screens.expedition.expected", {"gold": int(res.get("expected_profit", 0))})


func _style_spin(spin: SpinBox) -> void:
	spin.custom_minimum_size = Vector2(190, 50)
	spin.add_theme_font_size_override("font_size", 20)
	var edit: LineEdit = spin.get_line_edit()
	if edit != null:
		edit.custom_minimum_size = Vector2(160, 46)
		edit.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		edit.add_theme_font_size_override("font_size", 20)
		edit.add_theme_color_override("font_color", UIStyle.COLOR_TEXT)
		edit.add_theme_stylebox_override("normal", UIStyle.box(UIStyle.COLOR_INPUT, UIStyle.COLOR_BORDER, 1, 8, 12, 8))
		edit.add_theme_stylebox_override("focus", UIStyle.box(UIStyle.COLOR_INPUT, UIStyle.COLOR_GOLD, 2, 8, 12, 8))


func _cell(text: String, width: int, font_size: int, color: Color) -> Label:
	var label: Label = UIStyle.make_label(text, font_size, color)
	label.custom_minimum_size.x = width
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return label


func _short_faction_name(faction_id: String) -> String:
	var faction: Dictionary = _state.get_faction(faction_id)
	return str(faction.get("short_name", faction.get("name", faction_id)))


func _error_label(node_name: String, message: String) -> Label:
	var label: Label = UIStyle.make_label(message, 20, UIStyle.COLOR_DANGER, true)
	label.name = node_name
	label.visible = message != ""
	return label


func _risk_percent(risk: float) -> int:
	return int(roundf(risk * 100.0))


func _risk_label(risk: float) -> String:
	if risk < 0.15:
		return eco_text("risk.low")
	if risk < 0.30:
		return eco_text("risk.medium")
	return eco_text("risk.high")


func _return_quarters() -> int:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://content/tsb/data/economy.json"))
	if typeof(raw) == TYPE_DICTIONARY:
		var exp: Variant = (raw as Dictionary).get("expedition", {})
		if typeof(exp) == TYPE_DICTIONARY:
			return int((exp as Dictionary).get("return_quarters", 2))
	return 2


func _preview_return_label() -> String:
	var turns: int = _return_quarters()
	var start_year: int = 1337
	if _eco != null:
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://content/tsb/data/economy.json"))
		if typeof(raw) == TYPE_DICTIONARY:
			start_year = int((raw as Dictionary).get("start_year", 1337))
	var index: int = (_state.year - start_year) * 4 + (_state.quarter - 1) + turns
	var year: int = start_year + int(floor(float(index) / 4.0))
	var quarter: int = (index % 4) + 1
	var season: String = _engine.get_season_name(quarter) if _engine != null else str(quarter)
	return "%s %d" % [season, year]


func get_active_step() -> int:
	return _step
