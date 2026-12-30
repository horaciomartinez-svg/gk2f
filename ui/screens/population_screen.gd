extends BaseScreen
## R7 §4 — Población: asignación porcentual de la población de cada región
## propia entre agricultura, artesanía y comercio (suma 100 con normalización
## por mayor resto). Pantalla nueva: sus etiquetas propias viven aquí (no se
## añaden claves a es.json); los nombres de actividad salen de `crafts.*.name`
## ya existentes en el content pack.
##
## Acceso: botón «Población» (`PopulationButton`) en `market_screen.gd`.
## Estado: `state.economy.population_assignments[region_id]` vía
## `Economy.apply_population_assignment` (solo regiones propias, sin PG/oro).
##
## Contrato QA (nodos estables):
##   RegionSelector, RegionTitle, RegionMeta,
##   PopAgriSlider/PopCraftsSlider/PopTradeSlider,
##   PopAgriValue/PopCraftsValue/PopTradeValue,
##   PreviewBeforeLabel/PreviewAfterLabel/PreviewDeltaLabel,
##   SummaryDefaultsLabel/SummaryCurrentLabel,
##   ApplyPopulationButton, ResetPopulationButton, BackButton,
##   PopulationFeedback.
## Métodos QA: get_selected_region_id(), get_region_ids(), select_region(),
## get_draft_assignment(), get_slider_value(), get_preview(),
## get_last_apply_result().

const BG_PATH := "res://content/tsb/art/market_bg.png"
const ACTIVITY_ORDER := ["agriculture", "crafts", "commerce"]
const SLIDER_NODE := {
	"agriculture": "PopAgriSlider",
	"crafts": "PopCraftsSlider",
	"commerce": "PopTradeSlider",
}
const VALUE_NODE := {
	"agriculture": "PopAgriValue",
	"crafts": "PopCraftsValue",
	"commerce": "PopTradeValue",
}

var _state: GameState
var _eco: EconomySystem
var _region_ids: Array = []
var _selected_region: String = ""
var _draft: Dictionary = {}
var _sliders: Dictionary = {}
var _value_labels: Dictionary = {}
var _region_select: OptionButton
var _region_title: Label
var _region_meta: Label
var _before_label: Label
var _after_label: Label
var _delta_label: Label
var _feedback_label: Label
var _defaults_label: Label
var _current_label: Label
var _suppress_signal: bool = false
var _last_apply_result: Dictionary = {}
var _last_preview: Dictionary = {}


func get_help_context() -> String:
	return "economy"


func build() -> void:
	_state = get_node_or_null("/root/State") as GameState
	_eco = self.eco()
	if _state == null or _eco == null:
		return
	if ResourceLoader.exists(BG_PATH):
		var background: TextureRect = TextureRect.new()
		background.name = "PopulationBackground"
		background.texture = load(BG_PATH) as Texture2D
		background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		background.modulate = Color(1, 1, 1, 0.55)
		background.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(background)
		background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var shade: ColorRect = ColorRect.new()
		shade.name = "PopulationShade"
		shade.color = Color(0.035, 0.055, 0.075, 0.38)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(shade)
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var margin: MarginContainer = make_root_margin(104, 36, 36, 28)
	var page: VBoxContainer = VBoxContainer.new()
	page.name = "PopulationPage"
	page.add_theme_constant_override("separation", 12)
	margin.add_child(page)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	page.add_child(header)
	var title_box: VBoxContainer = VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 2)
	header.add_child(title_box)
	title_box.add_child(UIStyle.make_label("Población", 42, UIStyle.COLOR_TEXT))
	var season_label: String = ""
	var engine: TurnEngine = get_node_or_null("/root/Engine") as TurnEngine
	if engine != null:
		season_label = engine.get_season_label()
	title_box.add_child(UIStyle.make_label("Asignación de población por actividad económica · %s · %s" % [str(_state.get_faction_name(_state.player_faction)), season_label], 21, UIStyle.COLOR_MUTED))
	var header_spacer: Control = Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	header.add_child(make_help_button("economy", "?"))

	var feedback_text: String = str(params.get("message", ""))
	_feedback_label = UIStyle.make_label(feedback_text, 21, UIStyle.COLOR_GOOD, true)
	_feedback_label.name = "PopulationFeedback"
	_feedback_label.visible = feedback_text != ""
	page.add_child(_feedback_label)

	var content: HBoxContainer = HBoxContainer.new()
	content.add_theme_constant_override("separation", 22)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(content)

	var left_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER, 1, 14, 22))
	left_panel.name = "PopulationPanel"
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(left_panel)
	var left: VBoxContainer = VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	left_panel.add_child(left)

	var select_row: HBoxContainer = HBoxContainer.new()
	select_row.add_theme_constant_override("separation", 12)
	left.add_child(select_row)
	var select_label: Label = UIStyle.make_label("Región", 22, UIStyle.COLOR_GOLD)
	select_label.custom_minimum_size.x = 90
	select_row.add_child(select_label)
	_region_select = OptionButton.new()
	_region_select.name = "RegionSelector"
	_region_select.custom_minimum_size = Vector2(420, 46)
	_region_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_region_select.add_theme_font_size_override("font_size", 20)
	select_row.add_child(_region_select)

	_region_title = UIStyle.make_label("", 30, UIStyle.COLOR_TEXT)
	_region_title.name = "RegionTitle"
	left.add_child(_region_title)
	_region_meta = UIStyle.make_label("", 18, UIStyle.COLOR_MUTED, true)
	_region_meta.name = "RegionMeta"
	left.add_child(_region_meta)
	left.add_child(UIStyle.make_rule())
	left.add_child(UIStyle.make_label("Reparto de la población", 22, UIStyle.COLOR_GOLD))

	for activity_value in ACTIVITY_ORDER:
		left.add_child(_make_slider_row(str(activity_value)))

	var hint: Label = UIStyle.make_label("Los porcentajes siempre suman 100 %: al mover un control, el resto se reparte proporcionalmente. Aplicar no consume PG ni oro; el reparto queda guardado en la partida (save v6).", 17, UIStyle.COLOR_MUTED, true)
	hint.name = "PopulationHint"
	left.add_child(hint)
	left.add_child(UIStyle.make_rule())
	left.add_child(UIStyle.make_label("Vista previa de producción e ingresos (antes → después)", 22, UIStyle.COLOR_GOLD))
	_before_label = _make_preview_row(left, "Actual", "PreviewBeforeLabel")
	_after_label = _make_preview_row(left, "Prevista", "PreviewAfterLabel")
	_delta_label = _make_preview_row(left, "Diferencia", "PreviewDeltaLabel")

	var right: VBoxContainer = VBoxContainer.new()
	right.custom_minimum_size.x = 430
	right.add_theme_constant_override("separation", 12)
	content.add_child(right)

	var summary_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_BORDER_SOFT, 1, 14, 18))
	summary_panel.name = "PopulationSummaryPanel"
	right.add_child(summary_panel)
	var summary_box: VBoxContainer = VBoxContainer.new()
	summary_box.add_theme_constant_override("separation", 8)
	summary_panel.add_child(summary_box)
	summary_box.add_child(UIStyle.make_label("Resumen de la región", 22, UIStyle.COLOR_GOLD))
	_defaults_label = UIStyle.make_label("", 18, UIStyle.COLOR_MUTED, true)
	_defaults_label.name = "SummaryDefaultsLabel"
	summary_box.add_child(_defaults_label)
	_current_label = UIStyle.make_label("", 18, UIStyle.COLOR_MUTED, true)
	_current_label.name = "SummaryCurrentLabel"
	summary_box.add_child(_current_label)

	var apply_button: Button = Button.new()
	apply_button.name = "ApplyPopulationButton"
	apply_button.text = "Aplicar asignación"
	UIStyle.apply_button(apply_button, "primary", false)
	apply_button.pressed.connect(_on_apply_pressed)
	right.add_child(apply_button)

	var reset_button: Button = Button.new()
	reset_button.name = "ResetPopulationButton"
	reset_button.text = "Restablecer al reparto por defecto"
	UIStyle.apply_button(reset_button, "secondary", false)
	reset_button.pressed.connect(_on_reset_pressed)
	right.add_child(reset_button)

	var back_button: Button = make_close_button("BackButton", "Volver al mercado", _on_back_pressed)
	back_button.custom_minimum_size.x = 0
	right.add_child(back_button)

	# Regiones propias del jugador (orden por nombre; desempate por id).
	var owned: Array = _state.get_owned_region_ids(_state.player_faction)
	owned.sort_custom(func(a: Variant, b: Variant) -> bool:
		var na: String = _state.get_region_name(str(a))
		var nb: String = _state.get_region_name(str(b))
		if na != nb:
			return na < nb
		return str(a) < str(b)
	)
	_region_ids = owned
	for rid_value in _region_ids:
		var rid: String = str(rid_value)
		_region_select.add_item(_state.get_region_name(rid), _region_select.item_count)
		_region_select.set_item_metadata(_region_select.item_count - 1, rid)
	if _region_ids.is_empty():
		_region_select.disabled = true
		_region_title.text = "Sin regiones propias"
		return
	_region_select.item_selected.connect(_on_region_selected)
	var initial_region: String = str(params.get("region", ""))
	if initial_region == "" or not _region_ids.has(initial_region):
		initial_region = str(_region_ids[0])
	_select_region_internal(initial_region, false)


func _make_slider_row(activity: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "PopRow_" + activity
	row.add_theme_constant_override("separation", 12)
	var name_label: Label = UIStyle.make_label(_eco.get_craft_name(activity), 21, UIStyle.COLOR_TEXT)
	name_label.name = str(VALUE_NODE.get(activity, "PopValue")) + "Name"
	name_label.custom_minimum_size.x = 190
	row.add_child(name_label)
	var slider: HSlider = HSlider.new()
	slider.name = str(SLIDER_NODE.get(activity, "PopSlider"))
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = 1.0
	slider.value = 0.0
	slider.custom_minimum_size.y = 34
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(_on_slider_changed.bind(activity))
	row.add_child(slider)
	_sliders[activity] = slider
	var value_label: Label = UIStyle.make_label("0 %", 22, UIStyle.COLOR_GOLD)
	value_label.name = str(VALUE_NODE.get(activity, "PopValue"))
	value_label.custom_minimum_size.x = 72
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)
	_value_labels[activity] = value_label
	return row


func _make_preview_row(parent: VBoxContainer, title: String, node_name: String) -> Label:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var title_label: Label = UIStyle.make_label(title, 18, UIStyle.COLOR_MUTED)
	title_label.custom_minimum_size.x = 108
	title_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(title_label)
	var value: Label = UIStyle.make_label("", 18, UIStyle.COLOR_TEXT, true)
	value.name = node_name
	row.add_child(value)
	return value


func _select_region_internal(region_id: String, notify: bool = true) -> void:
	if not _region_ids.has(region_id):
		return
	_selected_region = region_id
	for i in range(_region_ids.size()):
		if str(_region_ids[i]) == region_id:
			if _region_select.selected != i:
				_region_select.select(i)
			break
	_draft = _eco.get_population_assignment(region_id)
	_last_apply_result = {}
	_refresh_region_meta()
	_refresh_sliders_from_draft()
	_update_preview()
	if notify:
		_set_feedback("", true)


func _on_region_selected(index: int) -> void:
	if _region_select == null or index < 0 or index >= _region_select.item_count:
		return
	var rid: String = str(_region_select.get_item_metadata(index))
	_select_region_internal(rid, true)


func _refresh_region_meta() -> void:
	if _selected_region == "":
		return
	var region: Dictionary = _state.get_region(_selected_region)
	_region_title.text = _state.get_region_name(_selected_region)
	var base: String = str(_eco.get_region_production(_selected_region).get("craft", ""))
	_region_meta.text = "Oficio histórico: %s · terreno: %s · cultura: %s · Köppen: %s · población: %s hab." % [
		_eco.get_craft_name(base),
		_eco.get_terrain_name(str(region.get("terrain", ""))),
		str(region.get("culture", "")),
		str(region.get("koeppen", "")),
		_format_int(int(region.get("population", 0))),
	]


func _refresh_sliders_from_draft() -> void:
	_suppress_signal = true
	for activity_value in ACTIVITY_ORDER:
		var activity: String = str(activity_value)
		var v: int = int(_draft.get(activity, 0))
		if _sliders.has(activity):
			(_sliders[activity] as HSlider).set_value_no_signal(float(v))
		if _value_labels.has(activity):
			(_value_labels[activity] as Label).text = "%d %%" % v
	_suppress_signal = false


## Al mover un slider, su actividad toma el valor pedido y el resto (100 − v)
## se reparte entre las otras dos proporcionalmente a lo que tenían (si ambas
## estaban a 0, en partes iguales). Todo queda en enteros que suman 100.
func _on_slider_changed(value: float, activity: String) -> void:
	if _suppress_signal or _selected_region == "":
		return
	var v: int = clampi(int(roundf(value)), 0, 100)
	var others: Array = []
	for a_value in ACTIVITY_ORDER:
		var a: String = str(a_value)
		if a != activity:
			others.append(a)
	var remaining: int = 100 - v
	var new_draft: Dictionary = {activity: v}
	var cur_total: int = 0
	for o_value in others:
		cur_total += maxi(0, int(_draft.get(str(o_value), 0)))
	if remaining <= 0:
		for o_value in others:
			new_draft[str(o_value)] = 0
	elif cur_total <= 0:
		var base_q: int = remaining / others.size()
		var extra: int = remaining - base_q * others.size()
		for i in range(others.size()):
			new_draft[str(others[i])] = base_q + (1 if i < extra else 0)
	else:
		var alloc: Array = []
		var floors: int = 0
		for i in range(others.size()):
			var oid: String = str(others[i])
			var exact: float = float(remaining) * float(maxi(0, int(_draft.get(oid, 0)))) / float(cur_total)
			var fl: int = int(floor(exact))
			alloc.append({"id": oid, "floor": fl, "frac": exact - float(fl), "order": i})
			floors += fl
		alloc.sort_custom(func(a: Variant, b: Variant) -> bool:
			var fa: float = float((a as Dictionary)["frac"])
			var fb: float = float((b as Dictionary)["frac"])
			if absf(fa - fb) > 0.0000001:
				return fa > fb
			return int((a as Dictionary)["order"]) < int((b as Dictionary)["order"])
		)
		for item in alloc:
			new_draft[str((item as Dictionary)["id"])] = int((item as Dictionary)["floor"])
		for i in range(remaining - floors):
			var oid2: String = str((alloc[i] as Dictionary)["id"])
			new_draft[oid2] = int(new_draft[oid2]) + 1
	_draft = new_draft
	_refresh_sliders_from_draft()
	_update_preview()


func _on_apply_pressed() -> void:
	if _selected_region == "" or _state == null or _eco == null:
		return
	var res: Dictionary = _eco.apply_population_assignment(_state.player_faction, _selected_region, _draft)
	_last_apply_result = res.duplicate(true)
	if bool(res.get("ok", false)):
		_draft = (res.get("assignment", _draft) as Dictionary).duplicate(true)
		_refresh_sliders_from_draft()
		_update_preview()
		_set_feedback("Asignación aplicada a %s: %s" % [_state.get_region_name(_selected_region), _format_assignment(_draft)], true)
	else:
		_set_feedback(_eco.error_text(str(res.get("reason", "invalid_argument"))), false)


func _on_reset_pressed() -> void:
	if _selected_region == "" or _eco == null:
		return
	_draft = _eco.get_population_defaults(_selected_region).duplicate(true)
	_refresh_sliders_from_draft()
	_update_preview()
	_set_feedback("Reparto restablecido a los valores por defecto de %s (pulsa Aplicar para guardarlo)." % _state.get_region_name(_selected_region), true)


func _on_back_pressed() -> void:
	ui.go_to("market", {})


func _update_preview() -> void:
	if _selected_region == "" or _eco == null:
		return
	_last_preview = _eco.preview_population_assignment(_selected_region, _draft)
	if not bool(_last_preview.get("ok", false)):
		_before_label.text = "-"
		_after_label.text = "-"
		_delta_label.text = "-"
		return
	_before_label.text = _format_production(_last_preview.get("before", {}))
	_after_label.text = _format_production(_last_preview.get("after", {}))
	_delta_label.text = _format_delta(_last_preview.get("before", {}), _last_preview.get("after", {}))
	_defaults_label.text = "Reparto por defecto: " + _format_assignment(_last_preview.get("defaults", {}))
	_current_label.text = "Reparto vigente: " + _format_assignment(_last_preview.get("current_assignment", {}))


func _format_assignment(assignment: Dictionary) -> String:
	var parts: Array = []
	var total: int = 0
	for activity_value in ACTIVITY_ORDER:
		var activity: String = str(activity_value)
		var v: int = int(assignment.get(activity, 0))
		total += v
		parts.append("%s %d %%" % [_eco.get_craft_name(activity), v])
	return "%s (suma %d %%)" % [" · ".join(parts), total]


func _format_production(prod: Dictionary) -> String:
	var goods_value: Variant = prod.get("goods", {})
	var goods: Dictionary = goods_value if typeof(goods_value) == TYPE_DICTIONARY else {}
	var parts: Array = []
	for gid_value in _eco.get_good_ids():
		var gid: String = str(gid_value)
		if goods.has(gid) and int(goods[gid]) > 0:
			parts.append("%s +%d" % [_eco.get_good_name(gid), int(goods[gid])])
	if parts.is_empty():
		parts.append("sin bienes")
	var gold: int = int(prod.get("gold", 0))
	return "%s · oro +%d" % [", ".join(parts), gold]


func _format_delta(before: Dictionary, after: Dictionary) -> String:
	var before_value: Variant = before.get("goods", {})
	var after_value: Variant = after.get("goods", {})
	var bg: Dictionary = before_value if typeof(before_value) == TYPE_DICTIONARY else {}
	var ag: Dictionary = after_value if typeof(after_value) == TYPE_DICTIONARY else {}
	var parts: Array = []
	for gid_value in _eco.get_good_ids():
		var gid: String = str(gid_value)
		var d: int = int(ag.get(gid, 0)) - int(bg.get(gid, 0))
		if d != 0:
			parts.append("%s %s%d" % [_eco.get_good_name(gid), "+" if d > 0 else "", d])
	var dg: int = int(after.get("gold", 0)) - int(before.get("gold", 0))
	if dg != 0:
		parts.append("oro %s%d" % ["+" if dg > 0 else "", dg])
	if parts.is_empty():
		return "Sin cambios"
	return " · ".join(parts)


func _format_int(value: int) -> String:
	var s: String = str(absi(value))
	var out: String = ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	out = s + out
	return ("-" if value < 0 else "") + out


func _set_feedback(text: String, ok: bool) -> void:
	if _feedback_label == null:
		return
	_feedback_label.text = text
	_feedback_label.add_theme_color_override("font_color", UIStyle.COLOR_GOOD if ok else UIStyle.COLOR_DANGER)
	_feedback_label.visible = text != ""


# ---------------------------------------------------------------------------
# API QA (sin efectos sobre el estado)
# ---------------------------------------------------------------------------

func get_selected_region_id() -> String:
	return _selected_region


func get_region_ids() -> Array:
	return _region_ids.duplicate()


func select_region(region_id: String) -> bool:
	if not _region_ids.has(region_id):
		return false
	for i in range(_region_ids.size()):
		if str(_region_ids[i]) == region_id:
			_region_select.select(i)
			break
	_select_region_internal(region_id, true)
	return true


func get_draft_assignment() -> Dictionary:
	return _draft.duplicate(true)


func get_slider_value(activity: String) -> int:
	if not _sliders.has(activity):
		return -1
	return int(roundf((_sliders[activity] as HSlider).value))


func get_preview() -> Dictionary:
	return _last_preview.duplicate(true)


func get_last_apply_result() -> Dictionary:
	return _last_apply_result.duplicate(true)
