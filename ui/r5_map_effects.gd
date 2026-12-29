class_name R5MapEffects
extends RefCounted
## R5 — Capa de dibujo del mapa N2: iconos de ejército/guarnición en miniatura y
## marcha animada (ruta, estandarte, columna y placa) sobre `MapView._draw()`.
##
## Sin assets externos: todo se dibuja con primitivas 2D y texto del tema. Los
## datos salen siempre de `state.military.armies`, `garrisons` y de los planes
## de `R5MarchPlanner`; no se inventan ejércitos.

const ICON_SPACING_X := 66.0
const ICON_OFFSET_Y := -36.0
const GARRISON_OFFSET_Y := 20.0


# ---------------------------------------------------------------------------
# Datos de iconos
# ---------------------------------------------------------------------------

static func collect_army_icons(state: GameState, military: MilitarySystem) -> Array:
	var icons: Array = []
	if state == null or not state.is_campaign:
		return icons
	var mil: Dictionary = state.military if typeof(state.military) == TYPE_DICTIONARY else {}
	var per_region: Dictionary = {}
	var armies: Array = mil.get("armies", []) if typeof(mil.get("armies", [])) == TYPE_ARRAY else []
	for av in armies:
		if typeof(av) != TYPE_DICTIONARY:
			continue
		var a: Dictionary = av
		var rid: String = str(a.get("region", ""))
		var fid: String = str(a.get("faction", ""))
		if rid == "" or state.get_region(rid).is_empty():
			continue
		var units: Array = a.get("units", []) if typeof(a.get("units", [])) == TYPE_ARRAY else []
		if units.is_empty():
			continue
		var men: int = 0
		if military != null and military.has_method("get_army_men"):
			var men_info: Dictionary = military.get_army_men(a)
			men = int(men_info.get("cur", 0))
		if men <= 0:
			for uv in units:
				if typeof(uv) == TYPE_DICTIONARY:
					men += int((uv as Dictionary).get("hp", 0))
		var slot: int = int(per_region.get(rid, 0))
		per_region[rid] = slot + 1
		icons.append({
			"kind": "army",
			"region_id": rid,
			"faction": fid,
			"army_id": str(a.get("id", "")),
			"units": units.size(),
			"men": men,
			"slot": slot,
		})
	# Guarniciones (badges de fortaleza más pequeños) para regiones con tropas.
	var garrisons: Dictionary = mil.get("garrisons", {}) if typeof(mil.get("garrisons", {})) == TYPE_DICTIONARY else {}
	var g_slot: Dictionary = {}
	for fid_var in garrisons.keys():
		var gfid: String = str(fid_var)
		var gv: Variant = garrisons[fid_var]
		if typeof(gv) != TYPE_DICTIONARY:
			continue
		for rid_var in (gv as Dictionary).keys():
			var grid: String = str(rid_var)
			var glist: Variant = (gv as Dictionary)[rid_var]
			if typeof(glist) != TYPE_ARRAY or (glist as Array).is_empty():
				continue
			if state.get_region(grid).is_empty():
				continue
			var slot_g: int = int(g_slot.get(grid, 0))
			g_slot[grid] = slot_g + 1
			var men_g: int = 0
			for uv2 in (glist as Array):
				if typeof(uv2) == TYPE_DICTIONARY:
					men_g += int((uv2 as Dictionary).get("hp", 0))
			icons.append({
				"kind": "garrison",
				"region_id": grid,
				"faction": gfid,
				"army_id": "",
				"units": (glist as Array).size(),
				"men": men_g,
				"slot": slot_g,
			})
	# Orden estable: por región, ejércitos antes que guarniciones.
	icons.sort_custom(func(x: Variant, y: Variant) -> bool:
		var dx: Dictionary = x
		var dy: Dictionary = y
		var rx: String = str(dx.get("region_id", ""))
		var ry: String = str(dy.get("region_id", ""))
		if rx != ry:
			return rx < ry
		var kx: int = 0 if str(dx.get("kind", "")) == "army" else 1
		var ky: int = 0 if str(dy.get("kind", "")) == "army" else 1
		if kx != ky:
			return kx < ky
		return int(dx.get("slot", 0)) < int(dy.get("slot", 0)))
	return icons


# ---------------------------------------------------------------------------
# Iconos en miniatura
# ---------------------------------------------------------------------------

static func draw_army_icons(canvas: CanvasItem, map_view, state: GameState, military: MilitarySystem) -> int:
	if state == null or not state.is_campaign:
		return 0
	var icons: Array = collect_army_icons(state, military)
	if icons.is_empty():
		return 0
	var font: Font = ThemeDB.fallback_font
	var map_size: Vector2 = map_view.size
	var groups: Dictionary = {}
	for icon_value in icons:
		var icon: Dictionary = icon_value
		var rid: String = str(icon.get("region_id", ""))
		if not groups.has(rid):
			groups[rid] = {"armies": [], "garrisons": []}
		if str(icon.get("kind", "")) == "army":
			(groups[rid]["armies"] as Array).append(icon)
		else:
			(groups[rid]["garrisons"] as Array).append(icon)
	var drawn: int = 0
	for rid_var in groups.keys():
		var rid2: String = str(rid_var)
		var center: Vector2 = map_view.get_region_view_center(rid2)
		if center == Vector2.ZERO:
			continue
		var group: Dictionary = groups[rid_var]
		var armies: Array = group.get("armies", [])
		var garrisons: Array = group.get("garrisons", [])
		for i in range(armies.size()):
			var a_icon: Dictionary = armies[i]
			var pos: Vector2 = center + Vector2((float(i) - float(armies.size() - 1) * 0.5) * ICON_SPACING_X, ICON_OFFSET_Y)
			pos.x = clampf(pos.x, 34.0, maxf(34.0, map_size.x - 34.0))
			pos.y = clampf(pos.y, 24.0, maxf(24.0, map_size.y - 24.0))
			var fcol: Color = state.get_faction_color(str(a_icon.get("faction", "")))
			var is_player: bool = str(a_icon.get("faction", "")) == state.player_faction
			_draw_army_shield(canvas, font, pos, fcol, int(a_icon.get("units", 0)), int(a_icon.get("men", 0)), is_player)
			drawn += 1
		for j in range(garrisons.size()):
			var g_icon: Dictionary = garrisons[j]
			var gpos: Vector2 = center + Vector2((float(j) - float(garrisons.size() - 1) * 0.5) * 30.0, GARRISON_OFFSET_Y)
			gpos.x = clampf(gpos.x, 22.0, maxf(22.0, map_size.x - 22.0))
			gpos.y = clampf(gpos.y, 18.0, maxf(18.0, map_size.y - 18.0))
			var gcol: Color = state.get_faction_color(str(g_icon.get("faction", "")))
			_draw_garrison_keep(canvas, font, gpos, gcol, int(g_icon.get("units", 0)))
			drawn += 1
	return drawn


static func _shield_points(center: Vector2, w: float, h: float) -> PackedVector2Array:
	var hw: float = w * 0.5
	var hh: float = h * 0.5
	return PackedVector2Array([
		center + Vector2(-hw, -hh),
		center + Vector2(hw, -hh),
		center + Vector2(hw, -hh + h * 0.40),
		center + Vector2(hw * 0.72, hh * 0.52),
		center + Vector2(0.0, hh),
		center + Vector2(-hw * 0.72, hh * 0.52),
		center + Vector2(-hw, -hh + h * 0.40),
	])


static func _draw_shield(canvas: CanvasItem, center: Vector2, w: float, h: float, faction_color: Color, border: Color) -> void:
	var outer: PackedVector2Array = _shield_points(center, w + 5.0, h + 5.0)
	canvas.draw_colored_polygon(outer, Color(0.03, 0.05, 0.07, 0.94))
	var inner: PackedVector2Array = _shield_points(center, w, h)
	canvas.draw_colored_polygon(inner, faction_color.lightened(0.14))
	# Brillo superior para dar volumen al escudo.
	var shine: PackedVector2Array = PackedVector2Array([
		center + Vector2(-w * 0.5 + 2.0, -h * 0.5 + 2.5),
		center + Vector2(w * 0.5 - 2.0, -h * 0.5 + 2.5),
		center + Vector2(w * 0.5 - 2.0, -h * 0.5 + h * 0.24),
		center + Vector2(-w * 0.5 + 2.0, -h * 0.5 + h * 0.24),
	])
	canvas.draw_colored_polygon(shine, Color(1.0, 1.0, 1.0, 0.10))
	var outline: PackedVector2Array = _shield_points(center, w + 1.0, h + 1.0)
	outline.append(outline[0])
	canvas.draw_polyline(outline, border, 1.9, true)


static func _draw_swords(canvas: CanvasItem, center: Vector2, size: float, color: Color) -> void:
	# Dos espadas cruzadas esquemáticas (hoja + guarda).
	for sign_x in [-1.0, 1.0]:
		var a: Vector2 = center + Vector2(-size * sign_x, -size)
		var b: Vector2 = center + Vector2(size * sign_x, size)
		canvas.draw_line(a, b, Color(0.03, 0.05, 0.07, 0.9), 2.6, true)
		canvas.draw_line(a, b, color, 1.4, true)
		var guard_center: Vector2 = b.lerp(a, 0.22)
		var perp: Vector2 = (b - a).normalized().orthogonal() * size * 0.45
		canvas.draw_line(guard_center - perp, guard_center + perp, Color(0.03, 0.05, 0.07, 0.9), 2.2, true)
		canvas.draw_line(guard_center - perp, guard_center + perp, color, 1.1, true)


static func _draw_text_centered(canvas: CanvasItem, font: Font, center: Vector2, text: String, font_size: int, color: Color, outline: Color = Color(0.03, 0.05, 0.07, 0.92)) -> void:
	if text == "":
		return
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var pos: Vector2 = Vector2(center.x - w * 0.5, center.y + float(font_size) * 0.36)
	canvas.draw_string(font, pos + Vector2(1.1, 1.2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline)
	canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


static func _draw_army_shield(canvas: CanvasItem, font: Font, pos: Vector2, faction_color: Color, units: int, men: int, is_player: bool) -> void:
	var border: Color = UIStyle.COLOR_GOLD if is_player else Color("#e6dcc2")
	# Halo tenue para despegar el icono del polígono del mapa.
	canvas.draw_circle(pos + Vector2(0.0, 2.0), 21.0, Color(0.02, 0.04, 0.06, 0.26))
	# Mástil y banderín pequeños sobre el escudo (estandarte de ejército).
	canvas.draw_line(pos + Vector2(-11.0, -9.0), pos + Vector2(-11.0, -25.0), Color(0.03, 0.05, 0.07, 0.95), 3.2, true)
	canvas.draw_line(pos + Vector2(-11.0, -9.0), pos + Vector2(-11.0, -25.0), Color("#efe4c8"), 1.8, true)
	var pennant: PackedVector2Array = PackedVector2Array([
		pos + Vector2(-10.0, -25.0),
		pos + Vector2(-10.0, -15.0),
		pos + Vector2(4.0, -20.0),
	])
	canvas.draw_colored_polygon(pennant, faction_color.lightened(0.18))
	canvas.draw_polyline(PackedVector2Array([pennant[0], pennant[1], pennant[2], pennant[0]]), Color("#efe4c8"), 1.2, true)
	_draw_shield(canvas, pos, 24.0, 30.0, faction_color, border)
	_draw_swords(canvas, pos + Vector2(0.0, -6.5), 5.0, Color("#fff6e2"))
	# Número de unidades dentro del escudo.
	_draw_text_centered(canvas, font, pos + Vector2(0.0, 6.5), str(units), 15, Color("#fffaf0"))
	# Pastilla con los hombres (hp actual) a la derecha.
	var men_text: String = str(men)
	if men > 0:
		var tw: float = font.get_string_size(men_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		var pill: Rect2 = Rect2(pos.x + 17.0, pos.y - 7.0, tw + 12.0, 16.0)
		canvas.draw_rect(pill, Color(0.03, 0.06, 0.09, 0.94), true)
		canvas.draw_rect(pill, Color(border.r, border.g, border.b, 0.85), false, 1.1)
		canvas.draw_string(font, Vector2(pill.position.x + 6.0, pill.position.y + 12.2), men_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#f4e7c8"))


static func _draw_garrison_keep(canvas: CanvasItem, font: Font, pos: Vector2, faction_color: Color, units: int) -> void:
	# Torre/fortaleza en miniatura: color de facción + número de unidades en guarnición.
	canvas.draw_circle(pos + Vector2(0.0, 1.0), 18.0, Color(0.02, 0.04, 0.06, 0.22))
	canvas.draw_rect(Rect2(pos.x - 12.5, pos.y - 8.5, 25.0, 21.0), Color(0.03, 0.05, 0.07, 0.94), true)
	for k in range(3):
		var bx: float = pos.x - 12.0 + float(k) * 8.5
		canvas.draw_rect(Rect2(bx, pos.y - 13.5, 6.5, 7.0), Color(0.03, 0.05, 0.07, 0.94), true)
		canvas.draw_rect(Rect2(bx + 1.2, pos.y - 12.4, 4.1, 6.0), faction_color.lightened(0.12), true)
	canvas.draw_rect(Rect2(pos.x - 10.2, pos.y - 6.5, 20.4, 17.2), faction_color.lightened(0.10), true)
	canvas.draw_rect(Rect2(pos.x - 12.5, pos.y - 8.5, 25.0, 21.0), Color("#e6dcc2"), false, 1.4)
	_draw_text_centered(canvas, font, pos + Vector2(0.0, 2.5), str(units), 12, Color("#fffaf0"))


# ---------------------------------------------------------------------------
# Marcha animada
# ---------------------------------------------------------------------------

static func march_geometry(map_view, origin: String, target: String) -> Dictionary:
	var a: Vector2 = map_view.get_region_view_center(origin)
	var b: Vector2 = map_view.get_region_view_center(target)
	var dist: float = a.distance_to(b)
	if dist < 1.0:
		return {"a": a, "b": b, "ctrl": (a + b) * 0.5, "arc": 0.0, "dist": dist, "valid": false}
	var arc: float = clampf(dist * 0.85, 36.0, 96.0)
	var dir: Vector2 = (b - a).normalized()
	var perp: Vector2 = Vector2(-dir.y, dir.x)
	var mid: Vector2 = (a + b) * 0.5 + perp * arc
	var map_size: Vector2 = map_view.size
	if mid.x < 18.0 or mid.x > map_size.x - 18.0 or mid.y < 18.0 or mid.y > map_size.y - 18.0:
		arc = -arc
		mid = (a + b) * 0.5 + perp * arc
	var ctrl: Vector2 = mid * 2.0 - (a + b) * 0.5
	return {"a": a, "b": b, "ctrl": ctrl, "arc": arc, "dist": dist, "valid": true}


static func bezier_point(a: Vector2, ctrl: Vector2, b: Vector2, t: float) -> Vector2:
	var tt: float = clampf(t, 0.0, 1.0)
	var u: float = 1.0 - tt
	return a * (u * u) + ctrl * (2.0 * u * tt) + b * (tt * tt)


static func bezier_tangent(a: Vector2, ctrl: Vector2, b: Vector2, t: float) -> Vector2:
	var tt: float = clampf(t, 0.0, 1.0)
	return ((ctrl - a) * (2.0 * (1.0 - tt)) + (b - ctrl) * (2.0 * tt)).normalized()


static func draw_marches(canvas: CanvasItem, map_view, state: GameState, marchers: Array, fx_time: float) -> void:
	if state == null or marchers.is_empty():
		return
	var font: Font = ThemeDB.fallback_font
	var map_size: Vector2 = map_view.size
	# Pasada 1: rutas, anillos de origen/objetivo y flechas de dirección.
	for mv in marchers:
		if typeof(mv) != TYPE_DICTIONARY:
			continue
		var m: Dictionary = mv
		var plan: Dictionary = m.get("plan", {}) if typeof(m.get("plan", {})) == TYPE_DICTIONARY else {}
		if plan.is_empty():
			continue
		var alpha: float = clampf(float(m.get("alpha", 1.0)), 0.0, 1.0)
		if alpha <= 0.01:
			continue
		var origin: String = str(plan.get("origin", ""))
		var target: String = str(plan.get("target", ""))
		var geo: Dictionary = march_geometry(map_view, origin, target)
		if not bool(geo.get("valid", false)):
			continue
		var a: Vector2 = geo.get("a", Vector2.ZERO)
		var b: Vector2 = geo.get("b", Vector2.ZERO)
		var ctrl: Vector2 = geo.get("ctrl", Vector2.ZERO)
		var faction: String = str(plan.get("faction", state.player_faction))
		var fcol: Color = state.get_faction_color(faction)
		var target_owner: String = str(state.get_region(target).get("faction", ""))
		var target_color: Color = UIStyle.COLOR_DANGER if (target_owner != "" and target_owner != faction) else UIStyle.COLOR_GOLD
		# Ruta: sombra + línea dorada + núcleo claro.
		var route: PackedVector2Array = PackedVector2Array()
		for k in range(41):
			route.append(bezier_point(a, ctrl, b, float(k) / 40.0))
		canvas.draw_polyline(route, Color(0.02, 0.04, 0.06, 0.55 * alpha), 9.0, true)
		canvas.draw_polyline(route, Color(UIStyle.COLOR_GOLD.r, UIStyle.COLOR_GOLD.g, UIStyle.COLOR_GOLD.b, 0.92 * alpha), 3.2, true)
		canvas.draw_polyline(route, Color(1.0, 0.95, 0.82, 0.45 * alpha), 1.2, true)
		# Guiones luminosos que avanzan hacia el objetivo.
		for s in range(8):
			var t0: float = fposmod(fx_time * 0.32 + float(s) * 0.125, 1.0)
			var t1: float = minf(t0 + 0.04, 1.0)
			if t1 - t0 < 0.005:
				continue
			canvas.draw_line(bezier_point(a, ctrl, b, t0), bezier_point(a, ctrl, b, t1), Color(1.0, 0.98, 0.9, 0.95 * alpha), 4.0, true)
		# Punta de flecha cerca del objetivo.
		var tip_t: float = 0.9
		var tip: Vector2 = bezier_point(a, ctrl, b, tip_t)
		var tangent: Vector2 = bezier_tangent(a, ctrl, b, tip_t)
		for side in [-1.0, 1.0]:
			var wing: Vector2 = tip - tangent.rotated(0.55 * side) * 10.0
			canvas.draw_line(tip, wing, Color(1.0, 0.96, 0.85, 0.92 * alpha), 2.6, true)
		# Anillo de origen (latido).
		var pulse_o: float = 10.0 + 2.0 * sin(fx_time * 5.0)
		canvas.draw_circle(a, 5.5, Color(0.03, 0.05, 0.07, 0.9 * alpha))
		canvas.draw_circle(a, 4.0, Color(fcol.r, fcol.g, fcol.b, alpha))
		canvas.draw_arc(a, pulse_o, 0.0, TAU, 28, Color(UIStyle.COLOR_GOLD.r, UIStyle.COLOR_GOLD.g, UIStyle.COLOR_GOLD.b, 0.85 * alpha), 2.0, true)
		# Anillo de objetivo (retícula pulsante).
		var pulse_t: float = 14.0 + 2.6 * sin(fx_time * 6.0)
		canvas.draw_circle(b, 5.0, Color(0.03, 0.05, 0.07, 0.9 * alpha))
		canvas.draw_circle(b, 3.4, Color(target_color.r, target_color.g, target_color.b, alpha))
		canvas.draw_arc(b, pulse_t, 0.0, TAU, 32, Color(target_color.r, target_color.g, target_color.b, 0.95 * alpha), 2.4, true)
		canvas.draw_arc(b, pulse_t + 4.5, 0.0, TAU, 32, Color(target_color.r, target_color.g, target_color.b, 0.40 * alpha), 1.3, true)
		for ang in [0.0, PI * 0.5, PI, PI * 1.5]:
			var d: Vector2 = Vector2(cos(ang), sin(ang))
			canvas.draw_line(b + d * (pulse_t + 1.0), b + d * (pulse_t + 7.0), Color(target_color.r, target_color.g, target_color.b, 0.85 * alpha), 2.0, true)

	# Pasada 2: polvo, columna y estandarte con placa.
	for mv2 in marchers:
		if typeof(mv2) != TYPE_DICTIONARY:
			continue
		var m2: Dictionary = mv2
		var plan2: Dictionary = m2.get("plan", {}) if typeof(m2.get("plan", {})) == TYPE_DICTIONARY else {}
		if plan2.is_empty():
			continue
		var alpha2: float = clampf(float(m2.get("alpha", 1.0)), 0.0, 1.0)
		if alpha2 <= 0.01:
			continue
		var origin2: String = str(plan2.get("origin", ""))
		var target2: String = str(plan2.get("target", ""))
		var geo2: Dictionary = march_geometry(map_view, origin2, target2)
		if not bool(geo2.get("valid", false)):
			continue
		var a2: Vector2 = geo2.get("a", Vector2.ZERO)
		var b2: Vector2 = geo2.get("b", Vector2.ZERO)
		var ctrl2: Vector2 = geo2.get("ctrl", Vector2.ZERO)
		var dist2: float = float(geo2.get("dist", 1.0))
		var faction2: String = str(plan2.get("faction", state.player_faction))
		var fcol2: Color = state.get_faction_color(faction2)
		var progress: float = clampf(float(m2.get("progress", 0.0)), 0.0, 1.0)
		var phase: float = float(m2.get("phase", 0.0))
		var bob: float = sin(fx_time * 6.5 + phase) * 1.6
		var p: Vector2 = bezier_point(a2, ctrl2, b2, progress) + Vector2(0.0, bob)
		var px: float = p.x
		var py: float = p.y
		# Polvo de la marcha (atrás del estandarte).
		for j in range(1, 5):
			var tj: float = clampf(progress - 0.035 * float(j), 0.0, 1.0)
			var pj: Vector2 = bezier_point(a2, ctrl2, b2, tj)
			canvas.draw_circle(pj + Vector2(-2.0 * float(j), 6.0 + 1.2 * float(j)), 5.0 + 1.5 * float(j), Color(0.84, 0.80, 0.70, (0.15 - 0.028 * float(j)) * alpha2))
		# Columna de soldados (mini escudos con lanza) detrás del estandarte.
		var step_t: float = clampf(16.0 / maxf(dist2, 40.0), 0.035, 0.2)
		for j in range(1, 4):
			var tj2: float = progress - step_t * float(j)
			if tj2 <= 0.012:
				continue
			var pj2: Vector2 = bezier_point(a2, ctrl2, b2, tj2) + Vector2(0.0, sin(fx_time * 7.0 + float(j) * 0.8 + phase) * 1.2)
			canvas.draw_line(pj2 + Vector2(-1.5, -3.0), pj2 + Vector2(-2.5, -12.0), Color(0.03, 0.05, 0.07, 0.9 * alpha2), 2.2, true)
			canvas.draw_line(pj2 + Vector2(-1.5, -3.0), pj2 + Vector2(-2.5, -12.0), Color("#efe4c8"), 1.2 * alpha2)
			canvas.draw_circle(pj2, 5.6, Color(0.03, 0.05, 0.07, 0.9 * alpha2))
			canvas.draw_circle(pj2, 4.2, Color(fcol2.r, fcol2.g, fcol2.b, alpha2))
			canvas.draw_arc(pj2, 4.2, 0.0, TAU, 14, Color(UIStyle.COLOR_GOLD.r, UIStyle.COLOR_GOLD.g, UIStyle.COLOR_GOLD.b, 0.9 * alpha2), 1.2, true)
		# Sombra en el suelo.
		canvas.draw_circle(Vector2(px - 5.0, py + 27.0), 10.0, Color(0.02, 0.03, 0.04, 0.20 * alpha2))
		canvas.draw_circle(Vector2(px + 5.0, py + 27.0), 9.0, Color(0.02, 0.03, 0.04, 0.20 * alpha2))
		# Mástil.
		canvas.draw_line(Vector2(px + 1.8, py + 26.0), Vector2(px + 1.8, py - 40.0), Color(0.03, 0.05, 0.07, 0.92 * alpha2), 4.0, true)
		canvas.draw_line(Vector2(px, py + 26.0), Vector2(px, py - 41.0), Color(1.0, 0.96, 0.86, alpha2), 2.4, true)
		canvas.draw_circle(Vector2(px, py - 42.0), 3.8, Color(0.03, 0.05, 0.07, 0.95 * alpha2))
		canvas.draw_circle(Vector2(px, py - 42.0), 2.6, Color(UIStyle.COLOR_GOLD.r, UIStyle.COLOR_GOLD.g, UIStyle.COLOR_GOLD.b, alpha2))
		# Banderín (pennant) con color de facción.
		var pen_outer: PackedVector2Array = PackedVector2Array([Vector2(px, py - 42.0), Vector2(px, py - 18.0), Vector2(px + 40.0, py - 29.0)])
		canvas.draw_colored_polygon(pen_outer, Color(0.03, 0.05, 0.07, 0.94 * alpha2))
		var pen_inner: PackedVector2Array = PackedVector2Array([Vector2(px + 2.5, py - 38.0), Vector2(px + 2.5, py - 22.0), Vector2(px + 34.0, py - 29.5)])
		canvas.draw_colored_polygon(pen_inner, Color(fcol2.lightened(0.16).r, fcol2.lightened(0.16).g, fcol2.lightened(0.16).b, alpha2))
		var pen_line: PackedVector2Array = PackedVector2Array([pen_inner[0], pen_inner[1], pen_inner[2], pen_inner[0]])
		canvas.draw_polyline(pen_line, Color(UIStyle.COLOR_GOLD.r, UIStyle.COLOR_GOLD.g, UIStyle.COLOR_GOLD.b, 0.95 * alpha2), 1.6, true)
		canvas.draw_circle(Vector2(px + 12.0, py - 29.5), 4.6, Color(0.03, 0.05, 0.07, 0.9 * alpha2))
		canvas.draw_circle(Vector2(px + 12.0, py - 29.5), 2.2, Color(UIStyle.COLOR_GOLD.r, UIStyle.COLOR_GOLD.g, UIStyle.COLOR_GOLD.b, alpha2))
		# Escudo de armas del estandarte.
		_draw_shield(canvas, Vector2(px, py + 3.0), 27.0, 32.0, Color(fcol2.r, fcol2.g, fcol2.b, 1.0), Color(UIStyle.COLOR_GOLD.r, UIStyle.COLOR_GOLD.g, UIStyle.COLOR_GOLD.b, alpha2))
		_draw_swords(canvas, Vector2(px, py - 4.0), 5.2, Color(1.0, 0.96, 0.88, alpha2))
		_draw_text_centered(canvas, font, Vector2(px, py + 9.5), str(int(plan2.get("units", 0))), 15, Color(1.0, 0.98, 0.94, alpha2))
		# Hombres (hp actual) en pastilla a la derecha del escudo.
		var men_text: String = str(int(plan2.get("men", 0)))
		if int(plan2.get("men", 0)) > 0:
			var tw: float = font.get_string_size(men_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			var pill: Rect2 = Rect2(px + 19.0, py - 6.0, tw + 12.0, 16.0)
			canvas.draw_rect(pill, Color(0.03, 0.06, 0.09, 0.94 * alpha2), true)
			canvas.draw_rect(pill, Color(UIStyle.COLOR_GOLD.r, UIStyle.COLOR_GOLD.g, UIStyle.COLOR_GOLD.b, 0.9 * alpha2), false, 1.1)
			canvas.draw_string(font, Vector2(pill.position.x + 6.0, pill.position.y + 12.2), men_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.96, 0.91, 0.79, alpha2))
		# Placa con id del ejército y región objetivo (datos reales; sin literales nuevos).
		var label_text: String = "%s → %s" % [str(plan2.get("army_id", "")), str(state.get_region_name(target2))]
		var lw: float = font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var plate: Rect2 = Rect2(px - lw * 0.5 - 9.0, py + 36.0, lw + 18.0, 22.0)
		plate.position.x = clampf(plate.position.x, 6.0, maxf(6.0, map_size.x - plate.size.x - 6.0))
		plate.position.y = clampf(plate.position.y, 6.0, maxf(6.0, map_size.y - plate.size.y - 6.0))
		canvas.draw_rect(Rect2(plate.position + Vector2(2.0, 2.5), plate.size), Color(0.0, 0.0, 0.0, 0.35 * alpha2), true)
		canvas.draw_rect(plate, Color(0.04, 0.07, 0.10, 0.93 * alpha2), true)
		canvas.draw_rect(plate, Color(UIStyle.COLOR_GOLD.r, UIStyle.COLOR_GOLD.g, UIStyle.COLOR_GOLD.b, 0.95 * alpha2), false, 1.5)
		canvas.draw_string(font, Vector2(plate.position.x + 9.0, plate.position.y + 15.6), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.96, 0.87, alpha2))
