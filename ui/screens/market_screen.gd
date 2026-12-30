extends BaseScreen
## Mercado del reino (R2): 12 bienes, precio regional, stock y compra/venta real.
## Fondo de mercado e iconos OMG condicionales (si los assets existen).

const MARKET_BG_PATH := "res://content/tsb/art/market_bg.png"
const ICON_DIR := "res://content/tsb/art/icons/"


func get_help_context() -> String:
	return "market"


func build() -> void:
	var state: GameState = get_node("/root/State") as GameState
	var engine: TurnEngine = get_node("/root/Engine") as TurnEngine
	var eco: EconomySystem = self.eco()
	if eco == null or state == null:
		return
	var faction_id: String = state.player_faction
	var hub: String = eco.get_market_hub(faction_id)
	var available: int = eco.get_available_merchants(faction_id)
	var total_merchants: int = eco.get_merchants_total(faction_id)
	var is_open: bool = eco.is_market_open(faction_id)
	var season_label: String = engine.get_season_label() if engine != null else ""
	var volume: int = eco.get_market_volume(faction_id)

	# Fondo de pantalla OMG (atenuado) cuando existe.
	if ResourceLoader.exists(MARKET_BG_PATH):
		var background: TextureRect = TextureRect.new()
		background.name = "MarketBackground"
		background.texture = load(MARKET_BG_PATH) as Texture2D
		background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		background.modulate = Color(1, 1, 1, 0.55)
		background.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(background)
		background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var shade: ColorRect = ColorRect.new()
		shade.name = "MarketShade"
		shade.color = Color(0.035, 0.055, 0.075, 0.38)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(shade)
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var margin: MarginContainer = make_root_margin(104, 36, 36, 28)
	var page: VBoxContainer = VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	margin.add_child(page)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	page.add_child(header)
	var title_box: VBoxContainer = VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 2)
	header.add_child(title_box)
	title_box.add_child(UIStyle.make_label(eco_text("screens.market.title"), 42, UIStyle.COLOR_TEXT))
	title_box.add_child(UIStyle.make_label(eco_text("screens.market.subtitle", {
		"region": state.get_region_name(hub),
		"season": season_label,
		"faction": state.get_faction_name(faction_id),
	}), 21, UIStyle.COLOR_MUTED))
	var header_spacer: Control = Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	# R7 §4: acceso a la nueva pantalla de asignación de población.
	var population_button: Button = Button.new()
	population_button.name = "PopulationButton"
	population_button.text = "Población"
	UIStyle.apply_button(population_button, "secondary", true)
	population_button.custom_minimum_size.x = 170
	population_button.pressed.connect(_on_population_pressed)
	header.add_child(population_button)
	header.add_child(make_help_button("market", "?"))

	var feedback_text: String = str(params.get("message", ""))
	var feedback_ok: bool = bool(params.get("message_ok", true))
	var feedback: Label = UIStyle.make_label(feedback_text, 21, UIStyle.COLOR_GOOD if feedback_ok else UIStyle.COLOR_DANGER, true)
	feedback.name = "MarketFeedback"
	feedback.visible = feedback_text != ""
	page.add_child(feedback)

	var content: HBoxContainer = HBoxContainer.new()
	content.add_theme_constant_override("separation", 22)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(content)

	var right: VBoxContainer = VBoxContainer.new()
	right.custom_minimum_size.x = 400
	right.add_theme_constant_override("separation", 14)
	content.add_child(right)

	if not is_open or available <= 0:
		_build_blocked(content, right, state, eco, hub, available, total_merchants, is_open)
		return

	# Panel izquierdo: tabla de bienes.
	var table_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER, 1, 14, 22))
	table_panel.name = "MarketTable"
	table_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(table_panel)
	var table_box: VBoxContainer = VBoxContainer.new()
	table_box.add_theme_constant_override("separation", 4)
	table_panel.add_child(table_box)

	# Cabecera de columnas.
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	table_box.add_child(head)
	head.add_child(_fixed_label("", 48, 13, UIStyle.COLOR_GOLD))
	head.add_child(_fixed_label(eco_text("screens.market.column_good"), 190, 14, UIStyle.COLOR_GOLD))
	head.add_child(_fixed_label(eco_text("screens.market.column_category"), 160, 14, UIStyle.COLOR_GOLD))
	head.add_child(_fixed_label(eco_text("screens.market.column_price"), 128, 14, UIStyle.COLOR_GOLD, HORIZONTAL_ALIGNMENT_RIGHT))
	head.add_child(_fixed_label(eco_text("screens.market.column_stock"), 84, 14, UIStyle.COLOR_GOLD, HORIZONTAL_ALIGNMENT_RIGHT))
	head.add_child(_fixed_label("", 270, 14, UIStyle.COLOR_GOLD))
	table_box.add_child(UIStyle.make_rule())

	for gid_var in eco.get_good_ids():
		var gid: String = str(gid_var)
		table_box.add_child(_make_goods_row(state, eco, gid, hub, faction_id))

	var right_summary: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_BORDER_SOFT, 1, 14, 20))
	right.add_child(right_summary)
	var summary_box: VBoxContainer = VBoxContainer.new()
	summary_box.add_theme_constant_override("separation", 8)
	right_summary.add_child(summary_box)
	var treasury_label: Label = UIStyle.make_label(eco_text("screens.market.treasury_line", {"gold": state.treasury}), 24, UIStyle.COLOR_GOLD)
	treasury_label.name = "MarketTreasuryLabel"
	summary_box.add_child(treasury_label)
	summary_box.add_child(UIStyle.make_label(eco_text("screens.market.merchants_line", {"available": available, "total": total_merchants}), 20, UIStyle.COLOR_TEXT, true))
	summary_box.add_child(UIStyle.make_label(eco_text("screens.market.volume_line", {"volume": volume}), 20, UIStyle.COLOR_TEXT, true))
	summary_box.add_child(UIStyle.make_label(eco_text("screens.market.hint"), 17, UIStyle.COLOR_MUTED, true))

	add_advisor("market", right)
	var back_button: Button = make_close_button("BackButton", eco_text("common.back_to_council"), _on_back_pressed)
	back_button.custom_minimum_size.x = 0
	right.add_child(back_button)
	var fill: Control = Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(fill)


func _build_blocked(content: HBoxContainer, right: VBoxContainer, state: GameState, eco: EconomySystem, hub: String, available: int, total_merchants: int, is_open: bool) -> void:
	var panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_DANGER, 1, 16, 32))
	panel.name = "MarketBlockedPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	box.add_child(UIStyle.make_label(eco_text("screens.market.blocked_title"), 34, UIStyle.COLOR_GOLD))
	box.add_child(UIStyle.make_rule())
	var text: String = eco_text("screens.market.blocked_no_merchants") if available <= 0 else eco_text("screens.market.blocked_not_open")
	var message: Label = UIStyle.make_label(text, 25, UIStyle.COLOR_TEXT, true)
	message.name = "MarketBlockedMessage"
	box.add_child(message)
	box.add_child(UIStyle.make_label(eco_text("screens.market.blocked_hint"), 21, UIStyle.COLOR_MUTED, true))
	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(spacer)
	box.add_child(UIStyle.make_label(eco_text("screens.market.treasury_line", {"gold": state.treasury}), 22, UIStyle.COLOR_GOLD))
	box.add_child(UIStyle.make_label(eco_text("screens.market.merchants_line", {"available": available, "total": total_merchants}), 20, UIStyle.COLOR_MUTED))

	add_advisor("market", right)
	var back_button: Button = make_close_button("BackButton", eco_text("common.back_to_council"), _on_back_pressed)
	back_button.custom_minimum_size.x = 0
	right.add_child(back_button)


func _fixed_label(text: String, width: int, font_size: int, color: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label: Label = UIStyle.make_label(text, font_size, color)
	label.custom_minimum_size.x = width
	label.horizontal_alignment = align
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return label


func _make_goods_row(state: GameState, eco: EconomySystem, gid: String, hub: String, faction_id: String) -> HBoxContainer:
	var good: Dictionary = eco.get_good(gid)
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "MarketRow_" + gid
	row.add_theme_constant_override("separation", 10)
	row.custom_minimum_size.y = 46
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# Icono OMG si existe; si no, marcador plano discreto (se sustituye al llegar el arte).
	var icon_holder: Control = Control.new()
	icon_holder.custom_minimum_size = Vector2(48, 40)
	icon_holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon_holder)
	var icon_path: String = ICON_DIR + gid + ".png"
	if ResourceLoader.exists(icon_path):
		var texture: Texture2D = load(icon_path) as Texture2D
		if texture != null:
			var icon: TextureRect = TextureRect.new()
			icon.name = "MarketIcon_" + gid
			icon.texture = texture
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.custom_minimum_size = Vector2(40, 38)
			icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon_holder.add_child(icon)
	else:
		var fallback: ColorRect = ColorRect.new()
		fallback.name = "MarketIconFallback_" + gid
		fallback.color = UIStyle.COLOR_BORDER_SOFT
		fallback.custom_minimum_size = Vector2(34, 34)
		fallback.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		fallback.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_holder.add_child(fallback)

	var name_label: Label = _fixed_label(eco.get_good_name(gid), 190, 21, UIStyle.COLOR_TEXT)
	name_label.name = "MarketName_" + gid
	row.add_child(name_label)
	row.add_child(_fixed_label(eco.get_good_category_name(str(good.get("category", ""))), 160, 16, UIStyle.COLOR_MUTED))
	var price: float = eco.get_market_price(gid, hub)
	var price_label: Label = _fixed_label("%.2f %s" % [price, eco_text("common.gold")], 128, 20, UIStyle.COLOR_GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	price_label.name = "MarketPrice_" + gid
	row.add_child(price_label)
	var stock_label: Label = _fixed_label(str(eco.get_stock(faction_id, gid)), 84, 21, UIStyle.COLOR_TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	stock_label.name = "MarketStock_" + gid
	row.add_child(stock_label)

	var buy_button: Button = Button.new()
	buy_button.name = "Buy_" + gid
	buy_button.text = eco_text("screens.market.buy")
	UIStyle.apply_button(buy_button, "secondary", true)
	buy_button.custom_minimum_size.x = 128
	buy_button.pressed.connect(_on_buy_pressed.bind(gid))
	row.add_child(buy_button)
	var sell_button: Button = Button.new()
	sell_button.name = "Sell_" + gid
	sell_button.text = eco_text("screens.market.sell")
	UIStyle.apply_button(sell_button, "secondary", true)
	sell_button.custom_minimum_size.x = 128
	sell_button.pressed.connect(_on_sell_pressed.bind(gid))
	row.add_child(sell_button)
	return row


func _on_buy_pressed(gid: String) -> void:
	var state: GameState = get_node("/root/State") as GameState
	var eco: EconomySystem = self.eco()
	if eco == null or state == null:
		return
	var res: Dictionary = eco.buy_good(state.player_faction, eco.get_market_hub(state.player_faction), gid, 1)
	if bool(res.get("ok", false)):
		ui.go_to("market", {"message": eco_text("screens.market.bought", {"good": eco.get_good_name(gid), "qty": 1, "cost": int(res.get("cost", 0))}), "message_ok": true})
	else:
		ui.go_to("market", {"message": eco.error_text(str(res.get("reason", "invalid_argument"))), "message_ok": false})


func _on_sell_pressed(gid: String) -> void:
	var state: GameState = get_node("/root/State") as GameState
	var eco: EconomySystem = self.eco()
	if eco == null or state == null:
		return
	var res: Dictionary = eco.sell_good(state.player_faction, eco.get_market_hub(state.player_faction), gid, 1)
	if bool(res.get("ok", false)):
		ui.go_to("market", {"message": eco_text("screens.market.sold", {"good": eco.get_good_name(gid), "qty": 1, "income": int(res.get("income", 0))}), "message_ok": true})
	else:
		ui.go_to("market", {"message": eco.error_text(str(res.get("reason", "invalid_argument"))), "message_ok": false})


func _on_back_pressed() -> void:
	ui.go_to("council", {"ministry": "economy"})


## R7 §4: abre la pantalla de asignación de población por actividad.
func _on_population_pressed() -> void:
	ui.go_to("population", {})
