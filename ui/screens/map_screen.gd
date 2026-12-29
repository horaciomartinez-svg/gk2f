extends BaseScreen

const CAMPAIGN_REGIONS_PATH := "res://content/tsb/data/regions.json"
const SAMPLE_REGIONS_PATH := "res://data/regions.json"

var selected_region_id: String = ""
var _map_view: MapView
var _region_name_label: Label
var _region_faction_label: Label
var _region_terrain_label: Label
var _region_treasure_label: Label
var _region_adjacent_label: Label
var _region_hint_label: Label


func get_help_context() -> String:
	return "world_map"


func build() -> void:
	var state: GameState = get_node("/root/State") as GameState
	var eco: EconomySystem = self.eco()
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
	var faction_ids: Array = state.factions.keys()
	faction_ids.sort_custom(func(a: Variant, b: Variant) -> bool:
		var fa: Dictionary = state.get_faction(str(a))
		var fb: Dictionary = state.get_faction(str(b))
		return str(fa.get("short_name", fa.get("name", str(a)))).naturalnocasecmp_to(str(fb.get("short_name", fb.get("name", str(b))))) < 0)
	for fid_var in faction_ids:
		var fid: String = str(fid_var)
		var faction: Dictionary = state.get_faction(fid)
		legend.add_child(UIStyle.make_swatch(state.get_faction_color(fid), 14))
		legend.add_child(UIStyle.make_label(str(faction.get("short_name", faction.get("name", fid))), 15, UIStyle.COLOR_TEXT))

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

	# Panel lateral: gobernante, región y Consejero.
	var side: VBoxContainer = VBoxContainer.new()
	side.custom_minimum_size.x = 462
	side.add_theme_constant_override("separation", 14)
	content.add_child(side)

	var ruler_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER, 1, 16, 20))
	side.add_child(ruler_panel)
	var ruler_box: HBoxContainer = HBoxContainer.new()
	ruler_box.add_theme_constant_override("separation", 18)
	ruler_panel.add_child(ruler_box)
	var portrait: PanelContainer = UIStyle.make_panel(UIStyle.box(state.get_faction_color(state.player_faction).darkened(0.22), UIStyle.COLOR_GOLD, 2, 12, 10, 10))
	portrait.name = "PortraitPlaceholder"
	portrait.custom_minimum_size = Vector2(100, 122)
	ruler_box.add_child(portrait)
	var initials: Label = UIStyle.make_label(eco_text("screens.map.ruler_initials"), 40, UIStyle.COLOR_GOLD)
	initials.name = "PortraitInitialsLabel"
	initials.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	initials.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	portrait.add_child(initials)
	var ruler_text: VBoxContainer = VBoxContainer.new()
	ruler_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ruler_text.add_theme_constant_override("separation", 2)
	ruler_box.add_child(ruler_text)
	ruler_text.add_child(UIStyle.make_label(eco_text("screens.map.ruler_eyebrow", {"faction": state.get_faction_name(state.player_faction).to_upper()}), 13, UIStyle.COLOR_GOLD))
	var ruler_name: Label = UIStyle.make_label(eco_text("screens.map.ruler_name"), 26, UIStyle.COLOR_TEXT, true)
	ruler_name.name = "RulerNameLabel"
	ruler_text.add_child(ruler_name)
	ruler_text.add_child(UIStyle.make_label(eco_text("screens.map.ruler_house"), 17, UIStyle.COLOR_MUTED, true))
	ruler_text.add_child(UIStyle.make_label(eco_text("screens.map.ruler_portrait"), 14, UIStyle.COLOR_MUTED, true))
	var merchants: int = eco.get_merchants_total(state.player_faction) if eco != null else 0
	var ruler_stats: Label = UIStyle.make_label(eco_text("screens.map.ruler_stats", {
		"prestige": state.prestige,
		"territories": state.get_owned_region_count(),
		"merchants": merchants,
	}), 18, UIStyle.COLOR_GOLD, true)
	ruler_stats.name = "RulerStatsLabel"
	ruler_text.add_child(ruler_stats)

	var region_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_GOLD_DARK, 1, 16, 22))
	region_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(region_panel)
	var region_box: VBoxContainer = VBoxContainer.new()
	region_box.add_theme_constant_override("separation", 8)
	region_panel.add_child(region_box)
	region_box.add_child(UIStyle.make_label(eco_text("screens.map.region_panel_title"), 14, UIStyle.COLOR_GOLD))
	_region_name_label = UIStyle.make_label(eco_text("screens.map.select_region"), 32, UIStyle.COLOR_TEXT, true)
	_region_name_label.name = "RegionNameLabel"
	region_box.add_child(_region_name_label)
	region_box.add_child(UIStyle.make_rule())
	_region_faction_label = UIStyle.make_label(eco_text("screens.map.select_hint"), 20, UIStyle.COLOR_MUTED, true)
	_region_faction_label.name = "RegionFactionLabel"
	region_box.add_child(_region_faction_label)
	_region_terrain_label = UIStyle.make_label("", 19, UIStyle.COLOR_TEXT, true)
	_region_terrain_label.name = "RegionTerrainLabel"
	region_box.add_child(_region_terrain_label)
	_region_treasure_label = UIStyle.make_label("", 21, UIStyle.COLOR_GOLD, true)
	_region_treasure_label.name = "RegionTreasureLabel"
	_region_treasure_label.visible = false
	region_box.add_child(_region_treasure_label)
	_region_adjacent_label = UIStyle.make_label("", 18, UIStyle.COLOR_MUTED, true)
	_region_adjacent_label.name = "RegionAdjacentLabel"
	region_box.add_child(_region_adjacent_label)
	_region_hint_label = UIStyle.make_label("", 17, UIStyle.COLOR_MUTED, true)
	_region_hint_label.name = "RegionHintLabel"
	region_box.add_child(_region_hint_label)

	add_advisor("world_map", side)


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
