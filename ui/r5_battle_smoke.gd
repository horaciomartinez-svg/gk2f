class_name R5BattleSmoke
extends Control
## R5 — Humo procedural ligero para la batalla táctica N3 (río/puente/villa).
##
## Columnas de humo dibujadas con `_draw` sobre el tablero: una textura de
## bocanada radial se genera por código (sin assets externos) y se reutiliza en
## todas las partículas. Cada columna nace en un tile con villa, puente o río;
## ~11 bocanadas por columna, 3–4 columnas => ~33–44 draw calls de textura, sin
## nodos extra ni física. `set_enabled(false)` lo apaga por completo (se usa en
## el benchmark con/sin humo).

const PUFF_TEXTURE_SIZE := 96
const PUFFS_PER_COLUMN := 11
const MAX_COLUMNS := 4
const RISE_RATIO := 0.66
const LIFETIME := 5.6
const WIND := 0.055

var enabled: bool = true
var _columns: Array = []
var _time: float = 0.0
var _texture: Texture2D = null
var _draw_puff_count: int = 0
var _configured: bool = false
static var _cached_texture: Texture2D = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_texture = _get_puff_texture()
	set_process(enabled)
	queue_redraw()


## Configura las columnas a partir de los tiles reales del tablero N3. Si no hay
## tiles de villa/puente/río, usa tres columnas por defecto.
func configure(tiles: Array, cols: int, rows: int) -> void:
	_columns.clear()
	var col_count: int = maxi(cols, 1)
	var row_count: int = maxi(rows, 1)
	var candidates: Array = []
	for tv in tiles:
		if typeof(tv) != TYPE_DICTIONARY:
			continue
		var t: Dictionary = tv
		var tname: String = str(t.get("tile", ""))
		var prio: int = -1
		if tname.contains("villa"):
			prio = 3
		elif tname.contains("puente"):
			prio = 2
		elif tname.contains("rio"):
			prio = 1
		if prio < 0:
			continue
		var c: int = clampi(int(t.get("col", 0)), 0, col_count - 1)
		var r: int = clampi(int(t.get("row", 0)), 0, row_count - 1)
		candidates.append({
			"prio": prio,
			"col": c,
			"row": r,
			"tile": tname,
			# La base nace en la mitad inferior del tile y el humo asciende.
			"pos": Vector2((float(c) + 0.56) / float(col_count), (float(r) + 0.82) / float(row_count)),
			"strength": 1.0 if prio >= 3 else (0.86 if prio == 2 else 0.7),
			"scale": 1.0 if prio >= 3 else 0.86,
		})
	candidates.sort_custom(func(x: Variant, y: Variant) -> bool:
		var dx: Dictionary = x
		var dy: Dictionary = y
		if int(dx.get("prio", 0)) != int(dy.get("prio", 0)):
			return int(dx.get("prio", 0)) > int(dy.get("prio", 0))
		if int(dx.get("row", 0)) != int(dy.get("row", 0)):
			return int(dx.get("row", 0)) > int(dy.get("row", 0))
		return int(dx.get("col", 0)) < int(dy.get("col", 0)))
	for cv in candidates:
		if _columns.size() >= MAX_COLUMNS:
			break
		_columns.append(cv)
	if _columns.is_empty():
		var defaults: Array = [
			Vector2(0.80, 0.62),
			Vector2(0.26, 0.56),
			Vector2(0.54, 0.82),
		]
		for i in range(defaults.size()):
			_columns.append({
				"pos": defaults[i],
				"strength": 0.95 if i == 0 else 0.82,
				"scale": 1.0 if i == 0 else 0.9,
				"tile": "",
			})
	_configured = true
	queue_redraw()


func _process(delta: float) -> void:
	if not enabled:
		return
	_time += delta
	queue_redraw()


func _draw() -> void:
	_draw_puff_count = 0
	if not enabled or _texture == null:
		return
	var w: float = size.x
	var h: float = size.y
	if w < 8.0 or h < 8.0:
		return
	var col_total: int = _columns.size()
	if col_total <= 0:
		return
	for ci in range(col_total):
		var col: Dictionary = _columns[ci]
		var anchor: Vector2 = col.get("pos", Vector2(0.5, 0.6))
		var strength: float = float(col.get("strength", 0.9))
		var col_scale: float = float(col.get("scale", 1.0))
		var col_phase: float = float(ci) * 0.37 + 0.11
		var base_x: float = anchor.x * w
		var base_y: float = anchor.y * h
		# El penacho nunca sale del tablero: en filas superiores asciende menos.
		var rise_px: float = minf(h * RISE_RATIO * col_scale, maxf(48.0, base_y - h * 0.035))
		# Resplandor cálido tenue en la base (hogar/villa incendiada).
		var ember_pulse: float = 0.72 + 0.28 * sin(_time * 5.2 + col_phase * 9.0)
		draw_circle(Vector2(base_x + 2.0, base_y - 2.0), 9.0 * col_scale, Color(0.95, 0.55, 0.22, 0.20 * strength * ember_pulse))
		draw_circle(Vector2(base_x, base_y - 3.0), 4.0 * col_scale, Color(1.0, 0.74, 0.36, 0.42 * strength * ember_pulse))
		for i in range(PUFFS_PER_COLUMN):
			var age: float = fposmod(_time / LIFETIME + float(i) / float(PUFFS_PER_COLUMN) + col_phase, 1.0)
			# Entrada suave, salida larga: la columna se lee como humo continuo.
			var fade_in: float = smoothstep(0.0, 0.16, age)
			var fade_out: float = 1.0 - smoothstep(0.52, 1.0, age)
			var env: float = fade_in * fade_out
			if env <= 0.004:
				continue
			var sway: float = sin(age * TAU * 1.35 + float(i) * 1.7 + col_phase * 6.0) * (w * 0.012 + age * w * 0.030)
			var drift: float = age * w * WIND * (0.6 + 0.4 * col_scale)
			var x: float = base_x + sway + drift
			var y: float = base_y - age * rise_px + sin(age * TAU * 2.1 + col_phase) * h * 0.008
			var puff_size: float = lerpf(50.0, 126.0, pow(age, 0.82)) * col_scale
			# Tono: más oscuro/cálido abajo, más claro y disperso arriba.
			var tone: float = lerpf(0.76, 0.99, age)
			var alpha: float = env * (0.44 - 0.14 * age) * strength
			var tint: Color = Color(tone, tone * 0.975, tone * 0.925, alpha)
			draw_texture_rect(_texture, Rect2(Vector2(x - puff_size * 0.5, y - puff_size * 0.5), Vector2(puff_size, puff_size)), false, tint)
			_draw_puff_count += 1


## Apaga/enciende el humo por completo (el benchmark compara sin/con humo).
func set_enabled(value: bool) -> void:
	enabled = value
	visible = value
	set_process(value and is_inside_tree())
	queue_redraw()


func is_enabled() -> bool:
	return enabled


func get_puff_count() -> int:
	return _columns.size() * PUFFS_PER_COLUMN


func get_column_count() -> int:
	return _columns.size()


func get_drawn_puff_count() -> int:
	return _draw_puff_count


func get_tile_names() -> Array:
	var names: Array = []
	for cv in _columns:
		names.append(str((cv as Dictionary).get("tile", "")))
	return names


static func _get_puff_texture() -> Texture2D:
	if _cached_texture != null:
		return _cached_texture
	var n: int = PUFF_TEXTURE_SIZE
	var img: Image = Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in range(n):
		for x in range(n):
			var uv: Vector2 = (Vector2(float(x) + 0.5, float(y) + 0.5) / float(n)) * 2.0 - Vector2.ONE
			var d: float = uv.length()
			var falloff: float = clampf(1.0 - d, 0.0, 1.0)
			falloff = falloff * falloff * (3.0 - 2.0 * falloff)
			var ang: float = atan2(uv.y, uv.x)
			# Lóbulos deterministas para que el borde no sea un círculo perfecto.
			var lobes: float = 0.80 + 0.14 * sin(ang * 3.0 + 1.3) * sin(ang * 5.0 - 0.7) + 0.06 * sin(ang * 7.0 + 0.4)
			var a: float = clampf((falloff - (1.0 - lobes)) / maxf(lobes, 0.05), 0.0, 1.0)
			var grain: float = 0.035 * sin(uv.x * 9.0 + uv.y * 6.0 + 1.1) + 0.025 * sin(uv.y * 11.0 - uv.x * 4.0)
			var shade: float = clampf(0.78 + 0.20 * falloff + grain, 0.0, 1.0)
			img.set_pixel(x, y, Color(shade, shade * 0.985, shade * 0.94, a))
	_cached_texture = ImageTexture.create_from_image(img)
	return _cached_texture
