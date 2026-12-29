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
# R5 — efectos del mapa N2: marcha de ejércitos e iconos en miniatura.
var _marchers: Array = []
var _march_seq: int = 0
var _fx_time: float = 0.0
var _drawn_army_icon_count: int = 0
var _last_march_plans: Array = []


func _ready() -> void:
	custom_minimum_size = Vector2(900, 600)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_load_dataset()
	resized.connect(queue_redraw)
	set_process(false)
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
	# R5 — iconos de ejército/guarnición y marchas (encima de etiquetas y polígonos).
	var state: GameState = get_node_or_null("/root/State") as GameState
	var military: MilitarySystem = get_node_or_null("/root/Military") as MilitarySystem
	_drawn_army_icon_count = R5MapEffects.draw_army_icons(self, self, state, military)
	if state != null and not _marchers.is_empty():
		R5MapEffects.draw_marches(self, self, state, _marchers, _fx_time)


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


# ---------------------------------------------------------------------------
# R5 — Marcha de ejércitos e iconos en el mapa N2
# ---------------------------------------------------------------------------

## Sincroniza con el estado real y lanza las marchas nuevas (guerra declarada o
## ejército movido). Se llama al construir la pantalla del mapa; es idempotente
## dentro de la misma partida (R5MarchPlanner recuerda guerras y posiciones).
func sync_effects(state_override: GameState = null, military_override: MilitarySystem = null) -> Array:
	var state: GameState = state_override if state_override != null else get_node_or_null("/root/State") as GameState
	var military: MilitarySystem = military_override if military_override != null else get_node_or_null("/root/Military") as MilitarySystem
	if state == null or military == null:
		return []
	var plans: Array = R5MarchPlanner.sync(state, military)
	_last_march_plans = plans
	for i in range(plans.size()):
		play_march(plans[i], 0.10 + 0.22 * float(i))
	queue_redraw()
	return plans


## Anima una marcha concreta con un Tween (0→1 en `duration` s), la mantiene un
## instante en el destino y la desvanece. No bloquea la UI ni modifica el estado.
func play_march(plan: Dictionary, delay: float = 0.0, duration: float = 3.0) -> int:
	if plan.is_empty():
		return -1
	_march_seq += 1
	var march_id: int = _march_seq
	var marcher: Dictionary = {
		"id": march_id,
		"plan": plan.duplicate(true),
		"progress": 0.0,
		"alpha": 1.0,
		"phase": float(march_id) * 1.7,
		"done": false,
	}
	_marchers.append(marcher)
	var tween: Tween = create_tween()
	if delay > 0.0:
		tween.tween_interval(delay)
	tween.tween_method(_set_march_progress.bind(march_id), 0.0, 1.0, maxf(0.1, duration)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_interval(0.9)
	tween.tween_method(_set_march_alpha.bind(march_id), 1.0, 0.0, 0.5)
	tween.tween_callback(_finish_march.bind(march_id))
	_fx_time = 0.0
	set_process(true)
	queue_redraw()
	return march_id


func _set_march_progress(value: float, march_id: int) -> void:
	for mv in _marchers:
		if int((mv as Dictionary).get("id", -1)) == march_id:
			(mv as Dictionary)["progress"] = clampf(value, 0.0, 1.0)
			queue_redraw()
			return


func _set_march_alpha(value: float, march_id: int) -> void:
	for mv in _marchers:
		if int((mv as Dictionary).get("id", -1)) == march_id:
			(mv as Dictionary)["alpha"] = clampf(value, 0.0, 1.0)
			queue_redraw()
			return


func _finish_march(march_id: int) -> void:
	for i in range(_marchers.size() - 1, -1, -1):
		if int((_marchers[i] as Dictionary).get("id", -1)) == march_id:
			_marchers.remove_at(i)
	if _marchers.is_empty():
		set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	if _marchers.is_empty():
		set_process(false)
		return
	_fx_time += delta
	queue_redraw()


func is_marching() -> bool:
	return not _marchers.is_empty()


func get_active_march_count() -> int:
	return _marchers.size()


func get_active_march_plans() -> Array:
	var out: Array = []
	for mv in _marchers:
		var m: Dictionary = mv
		out.append({
			"plan": (m.get("plan", {}) as Dictionary).duplicate(true),
			"progress": float(m.get("progress", 0.0)),
			"alpha": float(m.get("alpha", 1.0)),
		})
	return out


func get_march_progress() -> float:
	if _marchers.is_empty():
		return 0.0
	return float((_marchers[0] as Dictionary).get("progress", 0.0))


## Estado visual de la primera marcha activa: progreso y posiciones (para QA).
func get_march_visual_state() -> Dictionary:
	if _marchers.is_empty():
		return {}
	var m: Dictionary = _marchers[0]
	var plan: Dictionary = m.get("plan", {}) if typeof(m.get("plan", {})) == TYPE_DICTIONARY else {}
	var origin: String = str(plan.get("origin", ""))
	var target: String = str(plan.get("target", ""))
	var geo: Dictionary = R5MapEffects.march_geometry(self, origin, target)
	if not bool(geo.get("valid", false)):
		return {}
	var progress: float = float(m.get("progress", 0.0))
	var marker: Vector2 = R5MapEffects.bezier_point(geo.get("a", Vector2.ZERO), geo.get("ctrl", Vector2.ZERO), geo.get("b", Vector2.ZERO), progress)
	return {
		"progress": progress,
		"alpha": float(m.get("alpha", 1.0)),
		"marker_pos": marker,
		"origin_pos": geo.get("a", Vector2.ZERO),
		"target_pos": geo.get("b", Vector2.ZERO),
		"origin": origin,
		"target": target,
		"army_id": str(plan.get("army_id", "")),
		"units": int(plan.get("units", 0)),
		"men": int(plan.get("men", 0)),
		"reason": str(plan.get("reason", "")),
	}


func get_last_march_plans() -> Array:
	return _last_march_plans.duplicate(true)


func get_drawn_army_icon_count() -> int:
	return _drawn_army_icon_count
