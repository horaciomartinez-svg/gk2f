class_name MapView
extends Control
## Mapa de regiones dibujado con polígonos planos (sin sprites).
## R2: por defecto carga la campaña TSB-2 (47 regiones + facciones aparte);
## si el dataset es el de muestra R1, usa sus facciones embebidas.

signal region_clicked(region_id: String)

const CAMPAIGN_REGIONS_PATH := "res://content/tsb/data/regions.json"
const CAMPAIGN_FACTIONS_PATH := "res://content/tsb/data/factions.json"
const SAMPLE_REGIONS_PATH := "res://data/regions.json"

var dataset_path: String = CAMPAIGN_REGIONS_PATH
var map_width: float = 1000.0
var map_height: float = 760.0
var regions: Array = []
var factions: Dictionary = {}
var selected_region_id: String = ""
var _last_origin: Vector2 = Vector2.ZERO
var _last_scale: float = 1.0


func _ready() -> void:
	custom_minimum_size = Vector2(900, 600)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_load_dataset()
	resized.connect(queue_redraw)
	queue_redraw()


func _load_dataset() -> void:
	var path: String = dataset_path
	if not FileAccess.file_exists(path):
		path = SAMPLE_REGIONS_PATH
	if not FileAccess.file_exists(path):
		push_error("MapView: falta %s" % str(path))
		return
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(raw) != TYPE_DICTIONARY:
		push_error("MapView: JSON inválido en %s" % str(path))
		return
	var data: Dictionary = raw
	var map_info: Variant = data.get("map", {})
	if typeof(map_info) == TYPE_DICTIONARY:
		map_width = float((map_info as Dictionary).get("width", 1000))
		map_height = float((map_info as Dictionary).get("height", 760))
	var factions_in: Variant = data.get("factions", [])
	if typeof(factions_in) == TYPE_ARRAY and not (factions_in as Array).is_empty():
		_add_factions(factions_in as Array)
	else:
		# El content pack R2 separa facciones y regiones en dos datasets.
		var fpath: String = CAMPAIGN_FACTIONS_PATH
		if FileAccess.file_exists(fpath):
			var f_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(fpath))
			if typeof(f_raw) == TYPE_DICTIONARY:
				var f_list: Variant = (f_raw as Dictionary).get("factions", [])
				if typeof(f_list) == TYPE_ARRAY:
					_add_factions(f_list as Array)
	var regions_in: Variant = data.get("regions", [])
	if typeof(regions_in) == TYPE_ARRAY:
		regions = (regions_in as Array).duplicate(true)


func _add_factions(list_value: Array) -> void:
	for item in list_value:
		if typeof(item) == TYPE_DICTIONARY:
			var f: Dictionary = item
			factions[str(f.get("id", ""))] = f


func _update_transform() -> void:
	var pad: float = 24.0
	var available: Vector2 = size - Vector2(pad * 2.0, pad * 2.0)
	if available.x <= 1.0 or available.y <= 1.0 or map_width <= 0.0 or map_height <= 0.0:
		_last_scale = 1.0
		_last_origin = Vector2.ZERO
		return
	_last_scale = minf(available.x / map_width, available.y / map_height)
	_last_origin = Vector2(
		(size.x - map_width * _last_scale) * 0.5,
		(size.y - map_height * _last_scale) * 0.5
	)


func _to_view(point: Array) -> Vector2:
	return Vector2(float(point[0]), float(point[1])) * _last_scale + _last_origin


func _region_by_id(region_id: String) -> Dictionary:
	for item in regions:
		if typeof(item) == TYPE_DICTIONARY and str((item as Dictionary).get("id", "")) == region_id:
			return item
	return {}


func _short_label(region_name: String) -> String:
	if regions.size() <= 20:
		return region_name
	# Nombres compactos para las 47 etiquetas del mapa de campaña.
	var base: String = region_name.split(" y ")[0].strip_edges()
	if base != "":
		region_name = base
	return region_name


func _draw() -> void:
	_update_transform()
	var compact: bool = regions.size() > 20
	for item in regions:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var region: Dictionary = item
		var region_id: String = str(region.get("id", ""))
		var polygon_in: Variant = region.get("polygon", [])
		if typeof(polygon_in) != TYPE_ARRAY or (polygon_in as Array).size() < 3:
			continue
		var points: PackedVector2Array = PackedVector2Array()
		for point in (polygon_in as Array):
			if typeof(point) == TYPE_ARRAY and (point as Array).size() >= 2:
				points.append(_to_view(point))
		if points.size() < 3:
			continue
		var faction_id: String = str(region.get("faction", ""))
		var color: Color = Color("#667788")
		if factions.has(faction_id):
			color = Color.from_string(str((factions[faction_id] as Dictionary).get("color", "#667788")), color)
		var selected: bool = region_id == selected_region_id
		var fill: Color = color.lightened(0.10) if selected else color
		draw_colored_polygon(points, fill)
		var outline: PackedVector2Array = PackedVector2Array()
		for p in points:
			outline.append(p)
		if points.size() > 0:
			outline.append(points[0])
		draw_polyline(outline, Color("#eadfc9"), 1.5 if compact else 2.0, true)
		if selected:
			draw_polyline(outline, UIStyle.COLOR_GOLD, 4.5, true)
	# Etiquetas al final para que no las tape ningún polígono.
	var font: Font = ThemeDB.fallback_font
	var font_size: int = 13 if compact else 24
	for item in regions:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var region: Dictionary = item
		var label_pos: Variant = region.get("label_pos", null)
		if typeof(label_pos) != TYPE_ARRAY or (label_pos as Array).size() < 2:
			continue
		var region_id: String = str(region.get("id", ""))
		var selected: bool = region_id == selected_region_id
		var size_now: int = (font_size + 2) if selected and compact else font_size
		var center: Vector2 = _to_view(label_pos)
		var region_name: String = _short_label(str(region.get("name", "")))
		var text_size: Vector2 = font.get_string_size(region_name, HORIZONTAL_ALIGNMENT_LEFT, -1, size_now)
		var baseline: Vector2 = Vector2(center.x - text_size.x * 0.5, center.y + float(size_now) * 0.35)
		draw_string(font, baseline + Vector2(1.5, 2.0), region_name, HORIZONTAL_ALIGNMENT_LEFT, -1, size_now, Color(0.04, 0.07, 0.1, 0.82))
		draw_string(font, baseline, region_name, HORIZONTAL_ALIGNMENT_LEFT, -1, size_now, Color("#fff7e8"))


func region_at(local_position: Vector2) -> String:
	_update_transform()
	if _last_scale <= 0.0:
		return ""
	var map_point: Vector2 = (local_position - _last_origin) / _last_scale
	for item in regions:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var region: Dictionary = item
		var polygon_in: Variant = region.get("polygon", [])
		if typeof(polygon_in) != TYPE_ARRAY:
			continue
		var points: PackedVector2Array = PackedVector2Array()
		for point in (polygon_in as Array):
			if typeof(point) == TYPE_ARRAY and (point as Array).size() >= 2:
				points.append(Vector2(float((point as Array)[0]), float((point as Array)[1])))
		if points.size() >= 3 and Geometry2D.is_point_in_polygon(map_point, points):
			return str(region.get("id", ""))
	return ""


func get_region_view_center(region_id: String) -> Vector2:
	_update_transform()
	var region: Dictionary = _region_by_id(region_id)
	var label_pos: Variant = region.get("label_pos", [])
	if typeof(label_pos) == TYPE_ARRAY and (label_pos as Array).size() >= 2:
		return _to_view(label_pos)
	return Vector2.ZERO


func set_selected_region(region_id: String) -> void:
	selected_region_id = region_id
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event
		if mouse_event.button_index == MOUSE_BUTTON_LEFT and mouse_event.pressed:
			var clicked: String = region_at(mouse_event.position)
			if clicked != "":
				selected_region_id = clicked
				queue_redraw()
				region_clicked.emit(clicked)
				accept_event()
