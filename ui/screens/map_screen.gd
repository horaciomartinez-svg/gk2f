extends BaseScreen

const CAMPAIGN_REGIONS_PATH := "res://content/tsb/data/regions.json"
const SAMPLE_REGIONS_PATH := "res://data/regions.json"
const AdvisorUI := preload("res://ui/r7_advisor_ui.gd")

var selected_region_id: String = ""
var _map_view: MapView
var _region_name_label: Label
var _region_faction_label: Label
var _region_terrain_label: Label
var _region_treasure_label: Label
var _region_adjacent_label: Label
var _region_treaties_label: Label
var _region_hint_label: Label
## R7 §2 — Panel del Consejero en el mapa (retrato grande + propuesta accionable).
var _r7_panel: PanelContainer = null


func get_help_context() -> String:
	return "world_map"


func build() -> void:
	var state: GameState = get_node("/root/State") as GameState
	var eco: EconomySystem = self.eco()
	var military: MilitarySystem = self.mil()
	var margin: MarginContainer = make_root_margin(104, 36, 36, 28)
	var page: VBoxContainer = VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	margin.add_child(page)

	# Cabecera con título y ayuda local.
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	page.add_child(header)
	var title_box: VBoxContainer = VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 2)
	header.add_child(title_box)
	title_box.add_child(UIStyle.make_label(eco_text("screens.map.title"), 42, UIStyle.COLOR_TEXT))
	title_box.add_child(UIStyle.make_label(eco_text("screens.map.subtitle", {"count": state.regions.size()}), 21, UIStyle.COLOR_MUTED))
	var header_spacer: Control = Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	header.add_child(make_help_button("world_map", "?"))

	# Leyenda compacta de facciones (14 en la campaña; 3 en la muestra R1).
	var legend: HFlowContainer = HFlowContainer.new()
	legend.name = "FactionLegend"
	legend.add_theme_constant_override("h_separation", 14)
	legend.add_theme_constant_override("v_separation", 4)
	page.add_child(legend)
	# R5/D-097: la leyenda solo muestra facciones activas (las eliminadas no son fantasmas).
	var faction_ids: Array = state.get_active_faction_ids() if state.is_campaign and state.has_method("get_active_faction_ids") else state.factions.keys()
	faction_ids.sort_custom(func(a: Variant, b: Variant) -> bool:
		var fa: Dictionary = state.get_faction(str(a))
		var fb: Dictionary = state.get_faction(str(b))
		return str(fa.get("short_name", fa.get("name", str(a)))).naturalnocasecmp_to(str(fb.get("short_name", fb.get("name", str(b))))) < 0)
	for fid_var in faction_ids:
		var fid: String = str(fid_var)
		var faction: Dictionary = state.get_faction(fid)
		legend.add_child(UIStyle.make_swatch(state.get_faction_color(fid), 14))
		legend.add_child(UIStyle.make_label(str(faction.get("short_name", faction.get("name", fid))), 15, UIStyle.COLOR_TEXT))

	# Aviso de batalla en curso (R3): botón que lleva al tablero táctico.
	if military != null and military.has_active_battle():
		var active_battle: Dictionary = military.get_battle()
		var battle_banner: Button = Button.new()
		battle_banner.name = "BattleBannerButton"
		battle_banner.text = eco_text("screens.battle.battle_active_banner", {"region": str(active_battle.get("region_name", ""))})
		UIStyle.apply_button(battle_banner, "primary", false)
		battle_banner.pressed.connect(_on_battle_banner_pressed)
		page.add_child(battle_banner)

	var content: HBoxContainer = HBoxContainer.new()
	content.add_theme_constant_override("separation", 22)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(content)

	# Mapa plano data-driven.
	var map_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(Color("#142333"), UIStyle.COLOR_BORDER, 1, 16, 10))
	map_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(map_panel)
	_map_view = MapView.new()
	_map_view.name = "MapView"
	_map_view.dataset_path = CAMPAIGN_REGIONS_PATH if state.is_campaign else SAMPLE_REGIONS_PATH
	map_panel.add_child(_map_view)
	_map_view.region_clicked.connect(_on_region_clicked)
	# R5 — al abrir el mapa se detectan guerras nuevas o ejércitos movidos y se
	# lanza la marcha animada (Tween) sobre el mapa N2. No bloquea la UI.
	_map_view.sync_effects(state, military)

	# Panel lateral: gobernante, región y Consejero.
	var side: VBoxContainer = VBoxContainer.new()
	side.custom_minimum_size.x = 482
	side.add_theme_constant_override("separation", 10)
	content.add_child(side)

	var ruler_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER, 1, 14, 12))
	side.add_child(ruler_panel)
	var ruler_box: HBoxContainer = HBoxContainer.new()
	ruler_box.add_theme_constant_override("separation", 18)
	ruler_panel.add_child(ruler_box)
	# Nombre visible del gobernante (dinastía vía Military; tras una herencia ya
	# es el nombre nuevo). Se calcula antes del retrato para las iniciales.
	var commander_name: String = military.get_commander_name(state.player_faction) if military != null else ""
	if commander_name == "":
		commander_name = eco_text("screens.map.ruler_name")
	# Retrato real del soberano (arte TSB transferido); si no existe, iniciales.
	var portrait_path: String = military.get_commander_portrait_path(state.player_faction) if military != null else ""
	var portrait_texture: Texture2D = null
	if portrait_path != "" and FileAccess.file_exists(portrait_path):
		portrait_texture = load(portrait_path) as Texture2D
	var portrait: PanelContainer = UIStyle.make_panel(UIStyle.box(state.get_faction_color(state.player_faction).darkened(0.22), UIStyle.COLOR_GOLD, 2, 12, 8, 8))
	portrait.name = "RulerPortrait"
	portrait.custom_minimum_size = Vector2(106, 106)
	portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	ruler_box.add_child(portrait)
	if portrait_texture != null:
		var portrait_rect: TextureRect = TextureRect.new()
		portrait_rect.name = "PortraitTexture"
		portrait_rect.texture = portrait_texture
		portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait_rect.custom_minimum_size = Vector2(90, 90)
		portrait_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		portrait.add_child(portrait_rect)
	else:
		var fallback_box: VBoxContainer = VBoxContainer.new()
		fallback_box.name = "PortraitPlaceholder"
		fallback_box.alignment = BoxContainer.ALIGNMENT_CENTER
		fallback_box.add_theme_constant_override("separation", 2)
		portrait.add_child(fallback_box)
		# Iniciales dinámicas del gobernante actual (p. ej. "FV" para Felipe VI de
		# Valois); tras una herencia sin retrato TSB muestran las del nuevo nombre.
		var initials_text: String = initials_of(commander_name)
		if initials_text == "":
			initials_text = eco_text("screens.map.ruler_initials")
		var initials: Label = UIStyle.make_label(initials_text, 38, UIStyle.COLOR_GOLD)
		initials.name = "PortraitInitialsLabel"
		initials.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		initials.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		fallback_box.add_child(initials)
		var no_portrait: Label = UIStyle.make_label(eco_text("screens.map.ruler_no_portrait"), 12, UIStyle.COLOR_MUTED, true)
		no_portrait.name = "NoPortraitLabel"
		no_portrait.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fallback_box.add_child(no_portrait)
	var ruler_text: VBoxContainer = VBoxContainer.new()
	ruler_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ruler_text.add_theme_constant_override("separation", 2)
	ruler_box.add_child(ruler_text)
	ruler_text.add_child(UIStyle.make_label(eco_text("screens.map.ruler_eyebrow", {"faction": state.get_faction_name(state.player_faction).to_upper()}), 13, UIStyle.COLOR_GOLD))
	var commander_command: int = military.get_commander_command(state.player_faction) if military != null else 0
	var ruler_name: Label = UIStyle.make_label(commander_name, 24, UIStyle.COLOR_TEXT, true)
	ruler_name.name = "RulerNameLabel"
	ruler_text.add_child(ruler_name)
	var ruler_meta: Label = UIStyle.make_label(eco_text("screens.map.ruler_meta", {
		"faction": state.get_faction_name(state.player_faction),
		"command": commander_command,
	}), 18, UIStyle.COLOR_GOLD, true)
	ruler_meta.name = "RulerMetaLabel"
	ruler_text.add_child(ruler_meta)
	if military != null:
		var armies_count: int = military.get_armies(state.player_faction).size()
		var garrison_count: int = 0
		for owned_rid in state.get_owned_region_ids(state.player_faction):
			garrison_count += military.get_garrison_count(state.player_faction, str(owned_rid))
		var armies_badge: Label = UIStyle.make_label(eco_text("screens.map.army_badge", {"count": armies_count, "garrison": garrison_count}), 15, UIStyle.COLOR_MUTED, true)
		armies_badge.name = "RulerArmyBadgeLabel"
		ruler_text.add_child(armies_badge)
	var merchants: int = eco.get_merchants_total(state.player_faction) if eco != null else 0
	var ruler_stats: Label = UIStyle.make_label(eco_text("screens.map.ruler_stats", {
		"prestige": state.prestige,
		"territories": state.get_owned_region_count(),
		"merchants": merchants,
	}), 17, UIStyle.COLOR_GOLD, true)
	ruler_stats.name = "RulerStatsLabel"
	ruler_text.add_child(ruler_stats)
	# R4: apoyo popular del reino (solo campaña; en la muestra R1 no aplica).
	if state.is_campaign and dip() != null:
		var support_line: Label = UIStyle.make_label(dip_text("screens.map.support_line", {"value": int(dip().call("get_support", state.player_faction))}), 16, UIStyle.COLOR_GOLD, true)
		support_line.name = "SupportLabel"
		ruler_text.add_child(support_line)

	var region_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_GOLD_DARK, 1, 14, 16))
	region_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(region_panel)
	var region_box: VBoxContainer = VBoxContainer.new()
	region_box.add_theme_constant_override("separation", 5)
	region_panel.add_child(region_box)
	region_box.add_child(UIStyle.make_label(eco_text("screens.map.region_panel_title"), 14, UIStyle.COLOR_GOLD))
	_region_name_label = UIStyle.make_label(eco_text("screens.map.select_region"), 28, UIStyle.COLOR_TEXT, true)
	_region_name_label.name = "RegionNameLabel"
	region_box.add_child(_region_name_label)
	region_box.add_child(UIStyle.make_rule())
	_region_faction_label = UIStyle.make_label(eco_text("screens.map.select_hint"), 18, UIStyle.COLOR_MUTED, true)
	_region_faction_label.name = "RegionFactionLabel"
	region_box.add_child(_region_faction_label)
	_region_terrain_label = UIStyle.make_label("", 17, UIStyle.COLOR_TEXT, true)
	_region_terrain_label.name = "RegionTerrainLabel"
	region_box.add_child(_region_terrain_label)
	_region_treasure_label = UIStyle.make_label("", 19, UIStyle.COLOR_GOLD, true)
	_region_treasure_label.name = "RegionTreasureLabel"
	_region_treasure_label.visible = false
	region_box.add_child(_region_treasure_label)
	_region_adjacent_label = UIStyle.make_label("", 16, UIStyle.COLOR_MUTED, true)
	_region_adjacent_label.name = "RegionAdjacentLabel"
	region_box.add_child(_region_adjacent_label)
	# R4: tratados activos de la facción dueña de la región (cuenta regresiva).
	_region_treaties_label = UIStyle.make_label("", 17, UIStyle.COLOR_GOLD, true)
	_region_treaties_label.name = "RegionTreatiesLabel"
	_region_treaties_label.visible = false
	region_box.add_child(_region_treaties_label)
	_region_hint_label = UIStyle.make_label("", 15, UIStyle.COLOR_MUTED, true)
	_region_hint_label.name = "RegionHintLabel"
	region_box.add_child(_region_hint_label)

	_build_advisor_panel(side)


## R7 §2 — Consejero visible desde el mapa del reino: retrato grande del pool R6
## (120 px, facción del jugador + consejero/dama) junto a su propuesta
## accionable. Vive en la columna lateral (no tapa el mapa ni el HUD). El panel
## exterior se llama `AdvisorPanel` (lo conmuta el botón del HUD, BaseScreen) y
## el interior `AdvisorProposalPanel` / `AdvisorPortrait` / `AdvisorExecuteButton`.
func _build_advisor_panel(side: VBoxContainer) -> void:
	var style: StyleBoxFlat = UIStyle.box(Color("#1c2d39"), UIStyle.COLOR_GOLD_DARK, 1, 12, 18, 15)
	style.border_width_left = 4
	var outer: PanelContainer = UIStyle.make_panel(style)
	outer.name = "AdvisorPanel"
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.visible = ui.advisor_enabled
	var box: VBoxContainer = VBoxContainer.new()
	box.name = "AdvisorBox"
	box.add_theme_constant_override("separation", 6)
	outer.add_child(box)
	_r7_panel = AdvisorUI.create("", "", 120, self)
	box.add_child(_r7_panel)
	AdvisorUI.wire(_r7_panel, ui)
	side.add_child(outer)
	advisor_panel = outer


## Llamado por UIManager al conmutar el Consejero (HUD) o sincronizar estado.
func refresh_advisor() -> void:
	super.refresh_advisor()
	if is_instance_valid(_r7_panel):
		AdvisorUI.refresh(_r7_panel, "", self)


func _on_region_clicked(region_id: String) -> void:
	selected_region_id = region_id
	var state: GameState = get_node("/root/State") as GameState
	var eco: EconomySystem = self.eco()
	var region: Dictionary = state.get_region(region_id)
	if region.is_empty():
		return
	_map_view.set_selected_region(region_id)
	_region_name_label.text = str(region.get("name", region_id))
	_region_name_label.add_theme_color_override("font_color", UIStyle.COLOR_TEXT)
	_region_faction_label.text = eco_text("screens.map.faction", {"faction": state.get_faction_name(str(region.get("faction", "")))})
	var terrain: String = str(region.get("terrain", ""))
	var terrain_text: String = eco_text("terrain." + terrain)
	if terrain_text == "terrain." + terrain:
		terrain_text = terrain
	var culture_text: String = eco.get_zone_name(str(region.get("culture", ""))) if eco != null else str(region.get("culture", "—"))
	_region_terrain_label.text = eco_text("screens.map.terrain_line", {
		"terrain": terrain_text,
		"culture": culture_text,
		"climate": str(region.get("koeppen", "—")).to_upper(),
	})
	var adjacent_names: Array[String] = []
	for adjacent in region.get("adjacent", []):
		adjacent_names.append(state.get_region_name(str(adjacent)))
	_region_adjacent_label.text = eco_text("screens.map.adjacent", {"names": ", ".join(adjacent_names)})
	_refresh_region_treaties(str(region.get("faction", "")))
	var own_region: bool = str(region.get("faction", "")) == state.player_faction
	_region_treasure_label.visible = own_region
	if own_region:
		_region_treasure_label.text = eco_text("screens.map.treasury", {"gold": state.treasury})
		var buildings_text: String = _buildings_text(region)
		var queue_text: String = _queue_text(region)
		var craft_name: String = eco.get_craft_name(str(region.get("craft", ""))) if eco != null else str(region.get("craft", "—"))
		_region_hint_label.text = eco_text("screens.map.own") + "\n" + eco_text("screens.map.craft_line", {
			"craft": craft_name,
			"buildings": buildings_text,
			"queue": queue_text,
		})
	else:
		_region_treasure_label.text = ""
		_region_hint_label.text = eco_text("screens.map.foreign")
	var faction_box: StyleBoxFlat = _region_panel_style_for(str(region.get("faction", "")))
	var region_panel_node: PanelContainer = _region_name_label.get_parent().get_parent() as PanelContainer
	if region_panel_node != null:
		region_panel_node.add_theme_stylebox_override("panel", faction_box)


func _refresh_region_treaties(owner: String) -> void:
	if not is_instance_valid(_region_treaties_label):
		return
	var parts: Array[String] = []
	var d: Node = dip()
	if d != null and owner != "":
		for tv in (d.call("get_treaties", owner) as Array):
			if typeof(tv) != TYPE_DICTIONARY:
				continue
			var treaty: Dictionary = tv
			var line: String = str(treaty.get("label", ""))
			var indefinite: bool = bool(treaty.get("indefinite", false))
			var years_left: int = int(treaty.get("years_remaining", 0))
			if not indefinite and years_left > 0:
				line += " \u00b7 " + (dip_text("diplomacy.treaties.years_one") if years_left == 1 else dip_text("diplomacy.treaties.years", {"years": years_left}))
			if line != "":
				parts.append(line)
	_region_treaties_label.visible = true
	if parts.is_empty():
		_region_treaties_label.text = eco_text("screens.map.treaties_none")
		_region_treaties_label.add_theme_color_override("font_color", UIStyle.COLOR_MUTED)
	else:
		_region_treaties_label.text = eco_text("screens.map.treaties_title") + ": " + " | ".join(parts)
		_region_treaties_label.add_theme_color_override("font_color", UIStyle.COLOR_GOLD)


func _on_battle_banner_pressed() -> void:
	ui.go_to("battle", {"tactical": true})


func _buildings_text(region: Dictionary) -> String:
	var eco: EconomySystem = self.eco()
	var parts: Array[String] = []
	for b in (region.get("buildings", []) if typeof(region.get("buildings", [])) == TYPE_ARRAY else []):
		parts.append(eco.get_improvement_name(str(b)) if eco != null else str(b))
	if parts.is_empty():
		return eco_text("screens.build.none")
	return ", ".join(parts)


func _queue_text(region: Dictionary) -> String:
	var eco: EconomySystem = self.eco()
	var parts: Array[String] = []
	for qv in (region.get("build_queue", []) if typeof(region.get("build_queue", [])) == TYPE_ARRAY else []):
		if typeof(qv) == TYPE_DICTIONARY:
			var q: Dictionary = qv
			parts.append(eco_text("screens.build.in_queue", {
				"improvement": eco.get_improvement_name(str(q.get("improvement", ""))) if eco != null else str(q.get("improvement", "")),
				"remaining": int(q.get("remaining_quarters", 0)),
			}))
	if parts.is_empty():
		return eco_text("screens.build.queue_empty")
	return "; ".join(parts)


func _region_panel_style_for(faction_id: String) -> StyleBoxFlat:
	var state: GameState = get_node("/root/State") as GameState
	var color: Color = state.get_faction_color(faction_id)
	var style: StyleBoxFlat = UIStyle.panel_box(UIStyle.COLOR_PANEL, color.lightened(0.18), 2, 16, 24)
	style.border_width_left = 5
	return style


func get_map_view() -> MapView:
	return _map_view


func get_selected_region_id() -> String:
	return selected_region_id
