extends BaseScreen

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
	var margin: MarginContainer = make_root_margin(104, 36, 36, 28)
	var page: VBoxContainer = VBoxContainer.new()
	page.add_theme_constant_override("separation", 14)
	margin.add_child(page)

	# Cabecera con título, leyenda de facciones y ayuda local.
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	page.add_child(header)
	var title_box: VBoxContainer = VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 2)
	header.add_child(title_box)
	title_box.add_child(UIStyle.make_label("Mapa del reino", 42, UIStyle.COLOR_TEXT))
	title_box.add_child(UIStyle.make_label("Francia · 12 regiones de muestra · clic en una región para inspeccionarla", 21, UIStyle.COLOR_MUTED))
	var header_spacer: Control = Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	var legend: HBoxContainer = HBoxContainer.new()
	legend.name = "FactionLegend"
	legend.add_theme_constant_override("separation", 8)
	legend.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(legend)
	for faction_var in state.factions.values():
		if typeof(faction_var) != TYPE_DICTIONARY:
			continue
		var faction: Dictionary = faction_var
		legend.add_child(UIStyle.make_swatch(State.get_faction_color(str(faction.get("id", ""))), 18))
		legend.add_child(UIStyle.make_label(str(faction.get("name", "")), 20, UIStyle.COLOR_TEXT))
		var legend_gap: Control = Control.new()
		legend_gap.custom_minimum_size.x = 10
		legend.add_child(legend_gap)
	header.add_child(make_help_button("world_map", "?"))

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
	map_panel.add_child(_map_view)
	_map_view.region_clicked.connect(_on_region_clicked)

	# Panel lateral: gobernante, región y Consejero.
	var side: VBoxContainer = VBoxContainer.new()
	side.custom_minimum_size.x = 462
	side.add_theme_constant_override("separation", 16)
	content.add_child(side)

	var ruler_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER, 1, 16, 22))
	side.add_child(ruler_panel)
	var ruler_box: HBoxContainer = HBoxContainer.new()
	ruler_box.add_theme_constant_override("separation", 20)
	ruler_panel.add_child(ruler_box)
	var portrait: PanelContainer = UIStyle.make_panel(UIStyle.box(State.get_faction_color(state.player_faction).darkened(0.22), UIStyle.COLOR_GOLD, 2, 12, 10, 10))
	portrait.name = "PortraitPlaceholder"
	portrait.custom_minimum_size = Vector2(116, 138)
	ruler_box.add_child(portrait)
	var initials: Label = UIStyle.make_label("FV", 44, UIStyle.COLOR_GOLD)
	initials.name = "PortraitInitialsLabel"
	initials.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	initials.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	portrait.add_child(initials)
	var ruler_text: VBoxContainer = VBoxContainer.new()
	ruler_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ruler_text.add_theme_constant_override("separation", 3)
	ruler_box.add_child(ruler_text)
	ruler_text.add_child(UIStyle.make_label("GOBIERNO DE %s" % state.get_faction_name(state.player_faction).to_upper(), 14, UIStyle.COLOR_GOLD))
	var ruler_name: Label = UIStyle.make_label("Felipe VI de Valois", 28, UIStyle.COLOR_TEXT, true)
	ruler_name.name = "RulerNameLabel"
	ruler_text.add_child(ruler_name)
	ruler_text.add_child(UIStyle.make_label("Monarca de Francia · Casa de Valois", 19, UIStyle.COLOR_MUTED, true))
	ruler_text.add_child(UIStyle.make_label("Retrato: iniciales del soberano (sin arte generado)", 16, UIStyle.COLOR_MUTED, true))
	var ruler_stats: Label = UIStyle.make_label("Prestigio %d  ·  Territorios %d" % [state.prestige, state.get_owned_region_count()], 20, UIStyle.COLOR_GOLD)
	ruler_stats.name = "RulerStatsLabel"
	ruler_text.add_child(ruler_stats)

	var region_panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_GOLD_DARK, 1, 16, 24))
	region_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(region_panel)
	var region_box: VBoxContainer = VBoxContainer.new()
	region_box.add_theme_constant_override("separation", 10)
	region_panel.add_child(region_box)
	region_box.add_child(UIStyle.make_label("FICHA DE REGIÓN", 14, UIStyle.COLOR_GOLD))
	_region_name_label = UIStyle.make_label("Selecciona una región", 34, UIStyle.COLOR_TEXT, true)
	_region_name_label.name = "RegionNameLabel"
	region_box.add_child(_region_name_label)
	region_box.add_child(UIStyle.make_rule())
	_region_faction_label = UIStyle.make_label("Haz clic sobre una región del mapa para consultar su nombre, facción, terreno y adyacencias.", 21, UIStyle.COLOR_MUTED, true)
	_region_faction_label.name = "RegionFactionLabel"
	region_box.add_child(_region_faction_label)
	_region_terrain_label = UIStyle.make_label("", 21, UIStyle.COLOR_TEXT, true)
	_region_terrain_label.name = "RegionTerrainLabel"
	region_box.add_child(_region_terrain_label)
	_region_treasure_label = UIStyle.make_label("", 22, UIStyle.COLOR_GOLD, true)
	_region_treasure_label.name = "RegionTreasureLabel"
	_region_treasure_label.visible = false
	region_box.add_child(_region_treasure_label)
	_region_adjacent_label = UIStyle.make_label("", 20, UIStyle.COLOR_MUTED, true)
	_region_adjacent_label.name = "RegionAdjacentLabel"
	region_box.add_child(_region_adjacent_label)
	_region_hint_label = UIStyle.make_label("", 18, UIStyle.COLOR_MUTED, true)
	_region_hint_label.name = "RegionHintLabel"
	region_box.add_child(_region_hint_label)

	add_advisor("world_map", side)


func _on_region_clicked(region_id: String) -> void:
	selected_region_id = region_id
	var state: GameState = get_node("/root/State") as GameState
	var region: Dictionary = state.get_region(region_id)
	if region.is_empty():
		return
	_map_view.set_selected_region(region_id)
	_region_name_label.text = str(region.get("name", region_id))
	_region_name_label.add_theme_color_override("font_color", UIStyle.COLOR_TEXT)
	_region_faction_label.text = "Facción: %s" % state.get_faction_name(str(region.get("faction", "")))
	var terrain: String = str(region.get("terrain", ""))
	var adjacent_names: Array[String] = []
	for adjacent in region.get("adjacent", []):
		adjacent_names.append(state.get_region_name(str(adjacent)))
	_region_terrain_label.text = "Terreno: %s  ·  Cultura: %s  ·  Clima: %s" % [
		terrain,
		str(region.get("culture", "—")),
		str(region.get("koeppen", "—")).to_upper(),
	]
	_region_adjacent_label.text = "Adyacentes: %s" % ", ".join(adjacent_names)
	var own_region: bool = str(region.get("faction", "")) == state.player_faction
	_region_treasure_label.visible = own_region
	if own_region:
		_region_treasure_label.text = "Tesoro de tu facción: %d oro" % state.treasury
		_region_hint_label.text = "Región propia: su tesoro está disponible en la ficha."
	else:
		_region_treasure_label.text = ""
		_region_hint_label.text = "Región no propia: su tesoro no se muestra en R1."
	var faction_box: StyleBoxFlat = _region_panel_style_for(str(region.get("faction", "")))
	var region_panel_node: PanelContainer = _region_name_label.get_parent().get_parent() as PanelContainer
	if region_panel_node != null:
		region_panel_node.add_theme_stylebox_override("panel", faction_box)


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
