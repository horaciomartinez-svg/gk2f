extends SceneTree
## Harness R6 — núcleo backend de batallas: campo táctico 2.5D, batallones de
## 200 miembros, generales (calidad/heridas/recuperación), retirada con
## persecución, navegación A* (río/puente/villa/muros/vegetación), bloqueo
## frontal/melee/rout y disparador de victoria N1.
## Uso: Godot --headless --path . --script res://tests/r6/r6_battle_core_test.gd
## Determinista (semillas fijas); no modifica UI ni textos.
## Aserciones numeradas R6-CORE-NNN; métricas -> docs/qa/evidence/r6/battle_core_metrics.json

const MILITARY_PATH := "res://content/tsb/data/military.json"
const SCHEMA_DIR := "res://content/tsb/schema/"
const DATA_DIR := "res://content/tsb/data/"
const EVIDENCE_JSON := "res://docs/qa/evidence/r6/battle_core_metrics.json"

var state: GameState
var save: SaveManager
var engine: TurnEngine
var mil: MilitarySystem
var validator: RefCounted

var _num: int = 0
var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _metrics: Dictionary = {}
var _t_start: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _begin(title: String) -> void:
	print("\n=== R6-CORE TEST: %s ===" % title)


func _emit(ok: bool, name: String, detail: String = "") -> void:
	_num += 1
	if ok:
		_passed += 1
		print("  PASS [R6-CORE-%03d] %s" % [_num, name])
	else:
		_failed += 1
		var line: String = "[R6-CORE-%03d] %s%s" % [_num, name, (" — " + detail) if detail != "" else ""]
		_failures.append(line)
		print("  FAIL %s" % line)


func _check(condition: bool, name: String) -> void:
	_emit(condition, name)


func _check_eq(actual: Variant, expected: Variant, name: String) -> void:
	_emit(_equal(actual, expected), name, "esperado=%s actual=%s" % [str(expected), str(actual)])


func _check_approx(actual: float, expected: float, tol: float, name: String) -> void:
	_emit(absf(actual - expected) <= tol, name, "esperado≈%s (tol %s) actual=%s" % [str(expected), str(tol), str(actual)])


func _check_between(actual: float, minimum: float, maximum: float, name: String) -> void:
	_emit(actual >= minimum and actual <= maximum, name, "banda=[%s, %s] actual=%s" % [str(minimum), str(maximum), str(actual)])


func _equal(a: Variant, b: Variant) -> bool:
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		return is_equal_approx(float(a), float(b))
	if typeof(a) == TYPE_ARRAY and typeof(b) == TYPE_ARRAY:
		var aa: Array = a
		var bb: Array = b
		if aa.size() != bb.size():
			return false
		for i in range(aa.size()):
			if not _equal(aa[i], bb[i]):
				return false
		return true
	if typeof(a) == TYPE_DICTIONARY and typeof(b) == TYPE_DICTIONARY:
		var da: Dictionary = a
		var db: Dictionary = b
		if da.size() != db.size():
			return false
		for k in da.keys():
			if not db.has(k) or not _equal(da[k], db[k]):
				return false
		return true
	return a == b


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return {}
	return JSON.parse_string(FileAccess.get_file_as_string(path))


# ---------------------------------------------------------------------------
# Fixtures y utilidades
# ---------------------------------------------------------------------------

func _reset(seed_value: int = 1337) -> void:
	engine.start_new_game("france", seed_value, "principiante")


## Crea una batalla N3: Francia (jugador) ataca Sur de Inglaterra desde
## Normandía con `atk_units`; Inglaterra defiende con `def_units` (si está
## vacío no hay ejército defensor -> N1). `assign` = {"attacker": char_id,
## "defender": char_id} asigna comandantes R4 antes del ataque.
func _start_battle(seed_value: int, atk_units: Array, def_units: Array, assign: Dictionary = {}) -> Dictionary:
	_reset(seed_value)
	var a: Dictionary = mil.spawn_army("france", "region_normandia", atk_units)
	if not bool(a.get("ok", false)):
		return {"ok": false, "reason": "spawn_atk"}
	var atk_army: String = str(a.get("army_id", ""))
	var def_army: String = ""
	if not def_units.is_empty():
		var d: Dictionary = mil.spawn_army("england", "region_inglaterra_sur", def_units)
		def_army = str(d.get("army_id", ""))
	if assign.has("attacker"):
		state.diplomacy["commanders"][atk_army] = str(assign["attacker"])
	if assign.has("defender") and def_army != "":
		state.diplomacy["commanders"][def_army] = str(assign["defender"])
	var res: Dictionary = mil.attack_region("france", "region_inglaterra_sur", [atk_army])
	return {"ok": bool(res.get("ok", false)), "res": res, "atk_army": atk_army, "def_army": def_army, "battle": mil.get_battle()}


func _battle() -> Dictionary:
	return mil.get_battle()


func _units(b: Dictionary = {}) -> Array:
	var bb: Dictionary = b if not b.is_empty() else _battle()
	return bb.get("units", []) if typeof(bb.get("units", [])) == TYPE_ARRAY else []


func _u(b: Dictionary, idx: int) -> Dictionary:
	var us: Array = _units(b)
	if idx < 0 or idx >= us.size() or typeof(us[idx]) != TYPE_DICTIONARY:
		return {}
	return us[idx]


## Índice en `battle.units` de la n-ésima unidad de un bando.
func _side_idx(side: String, n: int = 0, b: Dictionary = {}) -> int:
	var us: Array = _units(b)
	var k: int = 0
	for i in range(us.size()):
		if typeof(us[i]) == TYPE_DICTIONARY and str((us[i] as Dictionary).get("side", "")) == side:
			if k == n:
				return i
			k += 1
	return -1


## Coloca una unidad en (col,row) con desplazamiento opcional en celdas
## (off_x/off_y): p.ej. off_x=0.38 la sitúa a 0.62 celdas del centro siguiente
## (contacto). Sincroniza col/row/tile con x,y.
func _place(idx: int, col: int, row: int, off_x: float = 0.0, off_y: float = 0.0) -> void:
	var b: Dictionary = state.military["battle"]
	var cols: int = int(b.get("cols", 4))
	var rows: int = int(b.get("rows", 3))
	var u: Dictionary = (b.get("units", []) as Array)[idx]
	u["x"] = (float(col) + 0.5 + off_x) / float(cols)
	u["y"] = (float(row) + 0.5 + off_y) / float(rows)
	u["col"] = clampi(int(floor(float(u["x"]) * float(cols))), 0, cols - 1)
	u["row"] = clampi(int(floor(float(u["y"]) * float(rows))), 0, rows - 1)
	u["prev_x"] = u["x"]
	u["prev_y"] = u["y"]
	u["tile"] = str(mil._tile_at(b, int(u["col"]), int(u["row"])).get("tile", ""))


func _ready_unit(idx: int) -> void:
	var b: Dictionary = state.military["battle"]
	var u: Dictionary = (b.get("units", []) as Array)[idx]
	u["acted"] = false
	u["moved"] = false
	u["holding"] = false
	u["state"] = "idle"
	u["anim"] = "idle"


func _ready_all() -> void:
	var b: Dictionary = state.military["battle"]
	for i in range(_units(b).size()):
		_ready_unit(i)


func _set_members(idx: int, members: int) -> void:
	var b: Dictionary = state.military["battle"]
	var u: Dictionary = (b.get("units", []) as Array)[idx]
	var mm: int = maxi(1, int(u.get("members_max", 200)))
	var hp_max: int = maxi(1, int(u.get("hp_max", 100)))
	var m: int = clampi(members, 0, mm)
	u["members"] = m
	u["hp"] = 0 if m <= 0 else maxi(1, int(roundf(float(m) * float(hp_max) / float(mm))))
	u["alive"] = m > 0


func _set_morale(idx: int, morale: int) -> void:
	var b: Dictionary = state.military["battle"]
	var u: Dictionary = (b.get("units", []) as Array)[idx]
	u["morale"] = clampi(morale, 0, 100)


func _tile_name_at(b: Dictionary, x: float, y: float) -> String:
	var cols: int = int(b.get("cols", 4))
	var rows: int = int(b.get("rows", 3))
	var c: int = clampi(int(floor(x * float(cols))), 0, cols - 1)
	var r: int = clampi(int(floor(y * float(rows))), 0, rows - 1)
	return str(mil._tile_at(b, c, r).get("tile", ""))


func _nav_blocked_at(b: Dictionary, x: float, y: float) -> bool:
	var nav: Dictionary = b.get("nav", {})
	if nav.is_empty():
		return false
	var ncols: int = int(nav.get("cols", 12))
	var nrows: int = int(nav.get("rows", 9))
	var c: int = clampi(int(floor(x * float(ncols))), 0, ncols - 1)
	var r: int = clampi(int(floor(y * float(nrows))), 0, nrows - 1)
	var blocked: Array = nav.get("blocked", [])
	if r * ncols + c >= blocked.size():
		return false
	return int(blocked[r * ncols + c]) != 0


func _nav_cell(b: Dictionary, nc: int, nr: int) -> bool:
	var nav: Dictionary = b.get("nav", {})
	var ncols: int = int(nav.get("cols", 12))
	var blocked: Array = nav.get("blocked", [])
	if nr < 0 or nr * ncols + nc < 0 or nr * ncols + nc >= blocked.size():
		return true
	return int(blocked[nr * ncols + nc]) != 0


func _dist_cells(b: Dictionary, a: Dictionary, c: Dictionary) -> float:
	var cols: float = float(b.get("cols", 4))
	var rows: float = float(b.get("rows", 3))
	var dx: float = (float(a.get("x", 0.5)) - float(c.get("x", 0.5))) * cols
	var dy: float = (float(a.get("y", 0.5)) - float(c.get("y", 0.5))) * rows
	return sqrt(dx * dx + dy * dy)


## Recorre los eventos "move" de una lista y devuelve sus muestras [t,x,y].
func _move_samples(events: Array, unit_idx: int = -1) -> Array:
	var out: Array = []
	for ev in events:
		if typeof(ev) != TYPE_DICTIONARY or str((ev as Dictionary).get("type", "")) != "move":
			continue
		if unit_idx >= 0 and int((ev as Dictionary).get("unit", -1)) != unit_idx:
			continue
		var tr: Variant = (ev as Dictionary).get("track", [])
		if typeof(tr) == TYPE_ARRAY:
			for p in (tr as Array):
				if typeof(p) == TYPE_ARRAY and (p as Array).size() >= 3:
					out.append(p)
	return out


func _events_of_type(events: Array, type: String) -> Array:
	var out: Array = []
	for ev in events:
		if typeof(ev) == TYPE_DICTIONARY and str((ev as Dictionary).get("type", "")) == type:
			out.append(ev)
	return out


func _max_members_seen(events: Array) -> int:
	var m: int = 0
	for ev in events:
		if typeof(ev) == TYPE_DICTIONARY:
			var d: Dictionary = ev
			if d.has("members_after"):
				m = maxi(m, int(d.get("members_after", 0)))
			if d.has("members_before"):
				m = maxi(m, int(d.get("members_before", 0)))
	return m


# ---------------------------------------------------------------------------
# Ejecución
# ---------------------------------------------------------------------------

func _run() -> void:
	await process_frame
	_t_start = Time.get_ticks_msec()
	validator = preload("res://tests/r2/schema_validator.gd").new()
	state = root.get_node("State") as GameState
	save = root.get_node("Save") as SaveManager
	engine = root.get_node("Engine") as TurnEngine
	mil = root.get_node("Military") as MilitarySystem
	if state == null or save == null or engine == null or mil == null:
		print("R6_CORE_FATAL: autoloads ausentes")
		quit(1)
		return
	_metrics = {"phase": "R6", "seed": 1337, "groups": {}, "checks": 0, "passed": 0, "failed": 0}
	_test_config_and_state()
	_test_movement_2_5d()
	_test_battalions_200()
	_test_generals()
	_test_retreat()
	_test_navigation()
	_test_front_block_flank_melee_rout()
	_test_n1_victory_trigger()
	_test_persistence_roundtrip()
	_test_determinism()
	_test_r6_integration_contract()
	_metrics["checks"] = _num
	_metrics["passed"] = _passed
	_metrics["failed"] = _failed
	_metrics["elapsed_ms"] = Time.get_ticks_msec() - _t_start
	_write_metrics()
	print("\n=== R6 BATTLE CORE SUMMARY ===")
	print("PASS=%d FAIL=%d ELAPSED_MS=%d" % [_passed, _failed, Time.get_ticks_msec() - _t_start])
	if _failed > 0:
		print("R6_CORE_FAILURES:")
		for f in _failures:
			print("  " + f)
		print("R6_BATTLE_CORE_FAILED")
		quit(1)
	else:
		print("R6_BATTLE_CORE_OK")
		quit(0)


func _write_metrics() -> void:
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("res://docs/qa/evidence/r6")):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/qa/evidence/r6"))
	var f: FileAccess = FileAccess.open(EVIDENCE_JSON, FileAccess.WRITE)
	if f == null:
		print("  [R6-CORE-METRIC] AVISO: no se pudo escribir %s" % EVIDENCE_JSON)
		return
	f.store_string(JSON.stringify(_metrics, "  ") + "\n")
	f.close()
	print("  [R6-CORE-METRIC] métricas en %s" % EVIDENCE_JSON)


# ---------------------------------------------------------------------------
# C1 — configuración, esquema y estado táctico 2.5D
# ---------------------------------------------------------------------------

func _test_config_and_state() -> void:
	_begin("C1 · Configuración R6, esquema, estado 2.5D y contrato de unidades")
	var e1: Array = validator.validate(_read_json(DATA_DIR + "military.json"), _read_json(SCHEMA_DIR + "military.schema.json"))
	_check(e1.is_empty(), "military.json válido contra military.schema.json%s" % ("" if e1.is_empty() else " — " + str(e1[0])))
	var md: Dictionary = _read_json(MILITARY_PATH)
	var n3: Dictionary = (md.get("battle", {}) as Dictionary).get("n3", {})
	_check_eq(str(n3.get("mode", "")), "tactical_2_5d", "battle.n3.mode = tactical_2_5d")
	_check_eq(int(n3.get("members_per_unit", 0)), 200, "battle.n3.members_per_unit = 200")
	_check_eq(int(n3.get("cols", 0)), 4, "malla 4 columnas (compat R3/R5)")
	_check_eq(int(n3.get("rows", 0)), 3, "malla 3 filas (compat R3/R5)")
	var grid: Array = md.get("tactical_grid", [])
	_check_eq(str((grid[0] as Array)[1]), "puente", "(1,0) sigue siendo 'puente'")
	_check_eq(str((grid[1] as Array)[1]), "rio", "(1,1) sigue siendo 'rio'")
	_check_eq(str((grid[2] as Array)[1]), "puente_villa", "(1,2) sigue siendo 'puente_villa'")
	_check(str((grid[2] as Array)[3]) == "villa" and not bool(mil._tile_def("villa").get("passable", true)), "'villa' en (3,2) es obstáculo real (passable=false)")
	_check(not bool(mil._tile_def("rio").get("passable", true)) and not bool(mil._tile_def("bosque").get("passable", true)), "'rio' y 'bosque' infranqueables")
	_check(bool(mil._tile_def("puente").get("passable", false)) and bool(mil._tile_def("puente_villa").get("passable", false)), "puente y puente_villa pasables")
	var rules: Dictionary = mil.get_tactical_rules()
	var rules_ok: bool = true
	for rk in ["melee_reach", "ranged_reach", "contact_gap", "block_range", "block_half_width", "catch_range", "pursuit_range", "accel", "decel", "tick", "speed_cells_s", "move_budget_cells", "members_per_unit"]:
		if not rules.has(rk):
			rules_ok = false
	_check(rules_ok, "get_tactical_rules() expone alcances/tiempos/velocidades a la UI")
	_check_approx(float(rules.get("contact_gap", 0.0)), 0.62, 0.0001, "contact_gap = 0.62 celdas")
	_check_approx(float(rules.get("melee_reach", 0.0)), 1.45, 0.0001, "melee_reach = 1.45 celdas")
	var sp: Dictionary = rules.get("speed_cells_s", {})
	_check(float(sp.get("cavalry", 0.0)) > float(sp.get("infantry", 0.0)) and float(sp.get("infantry", 0.0)) > float(sp.get("ranged", 0.0)), "velocidades por tipo: caballería > infantería > arqueros (%s)" % str(sp))
	# --- batalla N3 real
	var f: Dictionary = _start_battle(1337, ["militia_spearman", "militia_spearman"], ["militia_spearman", "crossbowmen"])
	var res: Dictionary = f.get("res", {})
	_check(bool(res.get("ok", false)) and bool(res.get("pending", false)) and str(res.get("battle_type", "")) == "N3", "ataque con ejército defensor -> N3 pendiente")
	var b: Dictionary = _battle()
	_check_eq(str(b.get("mode", "")), "tactical_2_5d", "battle.mode = tactical_2_5d")
	_check_eq(int(b.get("version", 0)), 6, "battle.version = 6")
	_check_eq(str(b.get("type", "")), "N3", "battle.type = N3")
	_check_eq((b.get("tiles", []) as Array).size(), 12, "12 tiles expuestos (compat R5)")
	_check_eq((b.get("grid", []) as Array).size(), 3, "battle.grid [row][col] con 3 filas")
	var units: Array = _units(b)
	_check_eq(units.size(), 4, "4 batallones en batalla (2 atacantes + 2 defensores)")
	_check_eq(str((b.get("field", {}) as Dictionary).get("unit", "")), "cells", "battle.field describe el campo en celdas (normalizado x,y 0..1)")
	var unit_ok: bool = true
	var bad: Array = []
	for uv in units:
		var u: Dictionary = uv
		var x: float = float(u.get("x", -1.0))
		var y: float = float(u.get("y", -1.0))
		if x < 0.0 or x > 1.0 or y < 0.0 or y > 1.0:
			unit_ok = false
			bad.append("x/y fuera de 0..1")
		var expect_col: int = clampi(int(floor(x * 4.0)), 0, 3)
		var expect_row: int = clampi(int(floor(y * 3.0)), 0, 2)
		if int(u.get("col", -1)) != expect_col or int(u.get("row", -1)) != expect_row:
			unit_ok = false
			bad.append("col/row no coinciden con x,y")
		var tile: Dictionary = mil._tile_at(b, expect_col, expect_row)
		if tile.is_empty() or not bool(tile.get("passable", true)):
			unit_ok = false
			bad.append("unidad sobre tile no pasable")
		if int(u.get("col", -1)) != (0 if str(u.get("side", "")) == "attacker" else 3):
			unit_ok = false
			bad.append("spawn fuera de columna 0/3")
		if int(u.get("members", -1)) != 200 or int(u.get("members_max", -1)) != 200:
			unit_ok = false
			bad.append("members/members_max != 200")
		if str(u.get("tile", "")) != str(tile.get("tile", "")):
			unit_ok = false
			bad.append("tile no coincide")
		for k in ["unit_name", "unit_type", "speed_max", "accel", "decel", "prev_x", "prev_y", "facing", "dir_x", "range_cells", "move_track", "move_path", "last_hit", "hit_count", "members_lost_total", "anim_seq", "retreating", "routed", "retreated", "retreat_failed", "retreat_progress", "state", "anim"]:
			if not u.has(k):
				unit_ok = false
				bad.append("falta campo " + k)
	_check(unit_ok, "unidades: x,y continuos 0..1, col/row coherentes, spawls legales, members=200 y campos R6 completos%s" % ("" if bad.is_empty() else " — " + str(bad.slice(0, 4))))
	var reach_ok: bool = true
	for uv in units:
		var u2: Dictionary = uv
		var expect_reach: float = 2.0 if str(u2.get("unit_type", "")) == "ranged" else 1.45
		if absf(float(u2.get("range_cells", 0.0)) - expect_reach) > 0.0001:
			reach_ok = false
	_check(reach_ok, "range_cells por tipo: ranged 2.0 / melee 1.45")
	# --- 3 defensores en 2 filas: se separan al desplegar (no solapan)
	_reset(1338)
	mil.spawn_army("france", "region_normandia", ["militia_spearman"])
	var d3: Dictionary = mil.spawn_army("england", "region_inglaterra_sur", ["militia_spearman", "militia_spearman", "militia_spearman"])
	mil.attack_region("france", "region_inglaterra_sur", ["army_1"])
	var b3: Dictionary = _battle()
	var d_idx: Array = []
	for i in range(_units(b3).size()):
		if str((_units(b3)[i] as Dictionary).get("side", "")) == "defender":
			d_idx.append(i)
	var min_sep: float = 99.0
	for i in range(d_idx.size()):
		for j in range(i + 1, d_idx.size()):
			min_sep = minf(min_sep, _dist_cells(b3, _u(b3, int(d_idx[i])), _u(b3, int(d_idx[j]))))
	_check(d_idx.size() == 3 and d_idx.size() >= 2, "3 defensores desplegados en 2 filas pasables")
	_check(min_sep >= 0.55, "despliegue con duplicados: separación mínima %.3f celdas (>= 0.55, sin solaparse)" % min_sep)
	_metrics["groups"]["c1"] = {"units": units.size(), "min_sep_spawn": min_sep, "quality": b.get("quality", {})}


# ---------------------------------------------------------------------------
# C2 — campo 2.5D: movimiento continuo, 8 direcciones, aceleración, cohesión
# ---------------------------------------------------------------------------

func _test_movement_2_5d() -> void:
	_begin("C2 · Campo 2.5D: velocidades por tipo, movimiento continuo (sin teleport), 8 direcciones y cohesión")
	var f: Dictionary = _start_battle(5001, ["men_at_arms", "militia_spearman", "longbowman"], ["militia_spearman"])
	var b: Dictionary = _battle()
	var cav: Dictionary = _u(b, 0)
	var inf: Dictionary = _u(b, 1)
	var rng_u: Dictionary = _u(b, 2)
	_check(str(cav.get("unit_type", "")) == "cavalry" and str(inf.get("unit_type", "")) == "infantry" and str(rng_u.get("unit_type", "")) == "ranged", "tipos de unidad: caballería / infantería / arqueros")
	_check(float(cav.get("speed_max", 0.0)) > float(inf.get("speed_max", 0.0)) and float(inf.get("speed_max", 0.0)) > float(rng_u.get("speed_max", 0.0)), "speed_max: caballería(%s) > infantería(%s) > arqueros(%s)" % [str(cav.get("speed_max")), str(inf.get("speed_max")), str(rng_u.get("speed_max"))])
	_check_approx(float(cav.get("speed_max", 0.0)), 2.4, 0.001, "velocidad caballería = 2.4 celdas/s")
	_check_approx(float(inf.get("speed_max", 0.0)), 1.7, 0.001, "velocidad infantería = 1.7 celdas/s")
	_check_approx(float(rng_u.get("speed_max", 0.0)), 1.3, 0.001, "velocidad arqueros = 1.3 celdas/s")
	# --- avance en continuo: caballería (fila 0), infantería (fila 1), arqueros (fila 2)
	var c0: Dictionary = mil.tactical_command(0, "advance")
	_check(bool(c0.get("ok", false)) and not bool(c0.get("finished", true)), "avance de caballería aceptado")
	var after0: Dictionary = _battle()
	var u0: Dictionary = _u(after0, 0)
	_check_eq(int(u0.get("col", -1)), 1, "caballería avanza de columna 0 a 1")
	_check_eq(int(u0.get("row", -1)), 0, "caballería conserva fila 0")
	_check_approx(float(u0.get("x", 0.0)), 0.375, 0.002, "posición final x = centro de celda 0.375 (no teletransporte)")
	_check_approx(float(u0.get("prev_x", 0.0)), 0.125, 0.001, "prev_x = 0.125 (inicio del movimiento)")
	var tr0: Array = u0.get("move_track", [])
	_check(tr0.size() >= 8, "move_track muestreado (%d puntos, dt=0.05 s)" % tr0.size())
	var dur_cav: float = float(u0.get("move_duration", 0.0))
	_check(dur_cav > 0.3, "duración del avance > 0.3 s (%.2f s)" % dur_cav)
	var steps0: Array = []
	var max_step0: float = 0.0
	for i in range(1, tr0.size()):
		var p: Array = tr0[i]
		var q: Array = tr0[i - 1]
		var ds: float = sqrt(pow((float(p[1]) - float(q[1])) * 4.0, 2.0) + pow((float(p[2]) - float(q[2])) * 3.0, 2.0))
		steps0.append(ds)
		max_step0 = maxf(max_step0, ds)
	_check(tr0.size() >= 4 and float((tr0[0] as Array)[1]) == 0.125 and absf(float((tr0[tr0.size() - 1] as Array)[1]) - 0.375) <= 0.002, "move_track: primer punto = origen, último = destino")
	_check(steps0.size() >= 4 and float(steps0[0]) < max_step0 * 0.35, "aceleración: primer paso (%.4f) << paso máximo (%.4f celdas)" % [float(steps0[0]), max_step0])
	_check(steps0.size() >= 4 and float(steps0[steps0.size() - 1]) < max_step0 * 0.35, "desaceleración: último paso (%.4f) << paso máximo (%.4f celdas)" % [float(steps0[steps0.size() - 1]), max_step0])
	var continuous: bool = true
	for ds2 in steps0:
		if float(ds2) > 2.7 * 0.05 * 1.05:
			continuous = false
	_check(continuous, "sin teleport: ningún paso supera v_max·dt (%.3f celdas)" % (2.7 * 0.05 * 1.05))
	var peak0: float = max_step0 / 0.05
	# infantería
	var c1: Dictionary = mil.tactical_command(1, "advance")
	var u1: Dictionary = _u(_battle(), 1)
	var tr1: Array = u1.get("move_track", [])
	var max_step1: float = 0.0
	for i in range(1, tr1.size()):
		var p1: Array = tr1[i]
		var q1: Array = tr1[i - 1]
		max_step1 = maxf(max_step1, sqrt(pow((float(p1[1]) - float(q1[1])) * 4.0, 2.0) + pow((float(p1[2]) - float(q1[2])) * 3.0, 2.0)))
	var dur_inf: float = float(u1.get("move_duration", 0.0))
	_check(bool(c1.get("ok", false)), "avance de infantería aceptado")
	_check(int(u1.get("col", -1)) == 0 and int(u1.get("row", -1)) == 0, "infantería en (0,1) sube a (0,0) rodeando el río por BFS de compatibilidad")
	# arqueros
	var c2: Dictionary = mil.tactical_command(2, "advance")
	var u2: Dictionary = _u(_battle(), 2)
	var tr2: Array = u2.get("move_track", [])
	var max_step2: float = 0.0
	for i in range(1, tr2.size()):
		var p2: Array = tr2[i]
		var q2: Array = tr2[i - 1]
		max_step2 = maxf(max_step2, sqrt(pow((float(p2[1]) - float(q2[1])) * 4.0, 2.0) + pow((float(p2[2]) - float(q2[2])) * 3.0, 2.0)))
	var dur_rng: float = float(u2.get("move_duration", 0.0))
	_check(bool(c2.get("ok", false)), "avance de arqueros aceptado")
	_check_eq(int(u2.get("col", -1)), 1, "arqueros de fila 2 cruzan a columna 1 por puente_villa")
	var peak1: float = max_step1 / 0.05
	var peak2: float = max_step2 / 0.05
	_check(peak0 > peak1 + 0.05 and peak1 > peak2 + 0.05, "velocidad punta medida por tipo: caballería %.3f > infantería %.3f > arqueros %.3f celdas/s" % [peak0, peak1, peak2])
	_check(dur_cav < dur_rng and dur_inf < dur_rng, "duración por tipo: caballería %.2fs / infantería %.2fs < arqueros %.2fs" % [dur_cav, dur_inf, dur_rng])
	# --- movimiento libre en 8 direcciones con presupuesto (fixture limpio)
	var fd: Dictionary = _start_battle(5002, ["militia_spearman", "militia_spearman"], ["crossbowmen"])
	var mv: Dictionary = mil.tactical_move_to(1, 0.70, 0.80, "attacker")
	_check(bool(mv.get("ok", false)), "tactical_move_to diagonal aceptado")
	var bm: Dictionary = _battle()
	var um: Dictionary = _u(bm, 1)
	var trm: Array = um.get("move_track", [])
	var diag_ok: bool = false
	var dx_tot: float = 0.0
	var dy_tot: float = 0.0
	if not trm.is_empty():
		dx_tot = (float(um.get("x", 0.0)) - float((trm[0] as Array)[1])) * 4.0
		dy_tot = (float(um.get("y", 0.0)) - float((trm[0] as Array)[2])) * 3.0
	for i in range(1, trm.size()):
		var pm: Array = trm[i]
		var qm: Array = trm[i - 1]
		if absf(float(pm[1]) - float(qm[1])) > 0.0004 and absf(float(pm[2]) - float(qm[2])) > 0.0004:
			diag_ok = true
	_check(diag_ok and dx_tot > 0.05 and dy_tot > 0.05, "movimiento en 8 direcciones: componente diagonal (Δx=%.3f, Δy=%.3f)" % [dx_tot, dy_tot])
	_check(bool(um.get("acted", false)) and not bool(mv.get("reached", true)), "move_to consume la acción y respeta el presupuesto (reached=false al quedar lejos)")
	var tramo: float = 0.0
	var prev_c: Vector2 = Vector2(float((trm[0] as Array)[1]) * 4.0, float((trm[0] as Array)[2]) * 3.0)
	for i in range(1, trm.size()):
		var cur_c: Vector2 = Vector2(float((trm[i] as Array)[1]) * 4.0, float((trm[i] as Array)[2]) * 3.0)
		tramo += prev_c.distance_to(cur_c)
		prev_c = cur_c
	_check_between(tramo, 1.5, 1.95, "presupuesto de infantería: recorre ~1.8 celdas (%.2f)" % tramo)
	var path_ok: bool = not (um.get("move_path", []) as Array).is_empty()
	_check(path_ok, "move_path expone los waypoints A* recorridos/en cola")
	# --- cohesión y no solapamiento entre batallones (mismo bando)
	var f2: Dictionary = _start_battle(5003, ["militia_spearman", "militia_spearman"], ["crossbowmen"])
	var b2: Dictionary = _battle()
	var mv2: Dictionary = mil.tactical_move_to(0, float(_u(b2, 1).get("x", 0.125)), float(_u(b2, 1).get("y", 0.5)), "attacker")
	var b2b: Dictionary = _battle()
	var sep_after: float = _dist_cells(b2b, _u(b2b, 0), _u(b2b, 1))
	_check(bool(mv2.get("ok", false)) and sep_after >= 0.55, "cohesión: dos batallones propios no se solapan (separación %.3f celdas >= 0.55)" % sep_after)
	_check(sep_after <= 0.9, "empuje suave: se detienen en ~separación mínima (%.3f celdas)" % sep_after)
	var offs: Array = mil.get_battalion_member_positions(0)
	var offs_ok: bool = offs.size() == int(_u(b2b, 0).get("members", 0))
	var max_off: float = 0.0
	for ov in offs:
		if typeof(ov) != TYPE_DICTIONARY:
			offs_ok = false
			continue
		var ox: float = float((ov as Dictionary).get("dx", 0.0)) * 4.0
		var oy: float = float((ov as Dictionary).get("dy", 0.0)) * 3.0
		max_off = maxf(max_off, sqrt(ox * ox + oy * oy))
	_check(offs_ok and offs.size() == 200, "get_battalion_member_positions(): 200 offsets cohesivos (%d)" % offs.size())
	_check(max_off <= 0.75, "formación de miembros compacta alrededor del ancla (radio máx %.3f celdas)" % max_off)
	_metrics["groups"]["c2"] = {"dur_cav": dur_cav, "dur_inf": dur_inf, "dur_rng": dur_rng, "peak_cav": peak0, "peak_inf": peak1, "peak_rng": peak2, "diag_dx": dx_tot, "diag_dy": dy_tot, "tramo_m": tramo, "sep_after": sep_after}


# ---------------------------------------------------------------------------
# C3 — batallones de 200: bajas en el impacto, 0 = muerte, eventos
# ---------------------------------------------------------------------------

func _test_battalions_200() -> void:
	_begin("C3 · Batallones de 200: members baja en el impacto, 0 = muerte (animación), eventos y topes")
	var f: Dictionary = _start_battle(6001, ["teutonic_knights"], ["militia_spearman", "militia_spearman"])
	var b: Dictionary = _battle()
	var a_idx: int = _side_idx("attacker", 0, b)
	var d_idx: int = _side_idx("defender", 0, b)
	var d2_idx: int = _side_idx("defender", 1, b)
	_check(int(_u(b, d_idx).get("members", 0)) == 200 and int(_u(b, d_idx).get("hp", 0)) == 100, "defensor inicial: 200 miembros / 100 hp")
	# acercarse: avance (col 1) + turno enemigo (defensores avanzan a col 2)
	var adv: Dictionary = mil.tactical_command(a_idx, "advance")
	_check(bool(adv.get("ok", false)), "caballería avanza a columna 1")
	var et: Dictionary = mil.tactical_end_turn()
	_check(bool(et.get("ok", false)) and not bool(et.get("finished", true)), "turno enemigo resuelto (ronda 2)")
	var b2: Dictionary = _battle()
	_check(int(_u(b2, d_idx).get("col", -1)) == 2 and int(_u(b2, d_idx).get("row", -1)) == 0, "defensor 0 avanza a (2,0); queda a 1.0 celda (en alcance melee)")
	_check(int(_u(b2, d2_idx).get("col", -1)) == 2, "defensor 1 avanza a columna 2")
	var before_members: int = int(_u(b2, d_idx).get("members", 0))
	var before_morale: int = int(_u(b2, d_idx).get("morale", 0))
	var atk_res: Dictionary = mil.tactical_command(a_idx, "attack", d_idx)
	_check(bool(atk_res.get("ok", false)), "orden de ataque melee aceptada")
	var phase_events: Array = atk_res.get("events", [])
	var melee_evs: Array = _events_of_type(phase_events, "melee")
	var hit_evs: Array = _events_of_type(phase_events, "hit")
	_check(melee_evs.size() == 1 and hit_evs.size() == 1, "fase de ataque: 1 evento 'melee' + 1 'hit' (%d/%d)" % [melee_evs.size(), hit_evs.size()])
	var hit: Dictionary = hit_evs[0] if not hit_evs.is_empty() else {}
	_check(str(hit.get("kind", "")) == "melee" and str(hit.get("dir", "")) == "front" and int(hit.get("attacker", -1)) == a_idx and int(hit.get("target", -1)) == d_idx, "evento hit: kind=melee, dir=front, atacante=%d, objetivo=%d" % [a_idx, d_idx])
	_check(int(hit.get("members_before", -1)) == 200 and int(hit.get("members_after", -1)) < 200 and int(hit.get("members_lost", 0)) >= 1, "hit: members_before=200 -> members_after=%d (bajas=%d) en el impacto" % [int(hit.get("members_after", -1)), int(hit.get("members_lost", 0))])
	_check(int(hit.get("members_before", 0)) - int(hit.get("members_lost", 0)) == int(hit.get("members_after", -1)), "hit coherente: members_before − members_lost = members_after")
	_check(float(hit.get("t", -1.0)) >= 0.0 and hit.has("x") and hit.has("y") and hit.has("morale_after"), "hit con t, x, y, morale_after para UI (VFX/SFX/número)")
	var b3: Dictionary = _battle()
	var d_after: Dictionary = _u(b3, d_idx)
	var a_after: Dictionary = _u(b3, a_idx)
	var mem_after: int = int(d_after.get("members", -1))
	_check(mem_after == int(hit.get("members_after", -2)) and mem_after == before_members - int(hit.get("members_lost", 0)), "battle.units[%d].members == %d tras el impacto (sincronizado con el evento)" % [d_idx, mem_after])
	_check(int(d_after.get("hp", -1)) == maxi(1, int(roundf(float(mem_after) * float(d_after.get("hp_max", 100)) / float(d_after.get("members_max", 200))))), "hp espejo legacy coherente con members (%d hp / %d members)" % [int(d_after.get("hp", 0)), mem_after])
	_check(int(d_after.get("morale", 99)) < before_morale, "moral del objetivo baja con el impacto (%d -> %d)" % [before_morale, int(d_after.get("morale", 0))])
	_check(str(d_after.get("state", "")) == "impact" and str(d_after.get("anim", "")) == "impact" and int(d_after.get("anim_seq", 0)) >= 1, "objetivo en estado/animación 'impact' con anim_seq incrementado")
	_check(str(a_after.get("state", "")) == "attack" and str(a_after.get("anim", "")) == "attack", "atacante en estado/animación 'attack'")
	var lh: Dictionary = d_after.get("last_hit", {})
	_check(int(lh.get("members_after", -1)) == mem_after and int(lh.get("members_before", -1)) == 200 and str(lh.get("kind", "")) == "melee" and int(lh.get("attacker", -1)) == a_idx, "last_hit observable en la unidad (members_after/kind/attacker)")
	_check(int(d_after.get("hit_count", 0)) == 1 and int(d_after.get("members_lost_total", 0)) == 200 - mem_after, "hit_count=1 y members_lost_total=%d" % (200 - mem_after))
	var gap_after: float = _dist_cells(b3, a_after, d_after)
	_check_approx(gap_after, 0.62, 0.03, "melee: el atacante cierra a contacto (gap %.3f ≈ 0.62 celdas)" % gap_after)
	_check(mem_after >= 0 and mem_after <= 200, "members en rango 0..200 (%d)" % mem_after)
	# --- get_battle_events
	var seq_last: int = int(b3.get("event_seq", 0))
	_check(mil.get_battle_events(0).size() == seq_last and seq_last >= 6, "get_battle_events(0) devuelve los %d eventos acumulados (seq monótono)" % seq_last)
	_check(mil.get_battle_events(seq_last).is_empty(), "get_battle_events(event_seq) vacío (sin eventos nuevos)")
	var post_ev: Array = mil.get_battle_events(seq_last - 2)
	var post_ok: bool = post_ev.size() == 2 and int((post_ev[post_ev.size() - 1] as Dictionary).get("seq", 0)) == seq_last
	_check(post_ok, "get_battle_events(since_seq) filtra por seq (últimos 2)")
	var all_evs: Array = mil.get_battle_events(0)
	var seq_ok: bool = true
	for i in range(1, all_evs.size()):
		if int((all_evs[i] as Dictionary).get("seq", 0)) <= int((all_evs[i - 1] as Dictionary).get("seq", 0)):
			seq_ok = false
	_check(seq_ok, "secuencia de eventos estrictamente creciente")
	# --- cohesión tras bajas
	var offs_hit: Array = mil.get_battalion_member_positions(d_idx)
	_check(offs_hit.size() == mem_after, "get_battalion_member_positions() = %d tras bajas (se recompone sin superposición)" % offs_hit.size())
	# --- 0 = muerte: forzar últimos 7 miembros del defensor 1 y golpear (la batalla sigue: defensor 0 vive)
	_ready_unit(a_idx)
	_set_members(d2_idx, 7)
	var b_pre: Dictionary = _battle()
	_check(int(_u(b_pre, d2_idx).get("members", 0)) == 7 and bool(_u(b_pre, d2_idx).get("alive", false)), "defensor 1 preparado con 7 miembros")
	var kill_res: Dictionary = mil.tactical_command(a_idx, "attack", d2_idx)
	_check(bool(kill_res.get("ok", false)), "golpe letal aceptado")
	var kevs: Array = kill_res.get("events", [])
	var khits: Array = _events_of_type(kevs, "hit")
	var kdeaths: Array = _events_of_type(kevs, "death")
	_check(khits.size() == 1 and int((khits[0] as Dictionary).get("members_after", -1)) == 0 and int((khits[0] as Dictionary).get("members_lost", -1)) == 7, "golpe letal: members_after=0, members_lost=7 (nunca <0)")
	_check(kdeaths.size() == 1 and int((kdeaths[0] as Dictionary).get("unit", -1)) == d2_idx and float((kdeaths[0] as Dictionary).get("duration", 0.0)) > 0.0, "evento 'death' emitido para el batallón (duración de animación)")
	var b_dead: Dictionary = _battle()
	var dd: Dictionary = _u(b_dead, d2_idx)
	_check(not bool(dd.get("alive", true)) and int(dd.get("members", -1)) == 0 and int(dd.get("hp", -1)) == 0, "batallón muerto: alive=false, members=0, hp=0")
	_check(str(dd.get("state", "")) == "dead" and str(dd.get("anim", "")) == "death", "estado 'dead' y animación 'death' (sin parpadeo)")
	_check(str(_u(b_dead, d_idx).get("state", "")) == "impact" and bool(mil.has_active_battle()), "la batalla sigue activa con el otro defensor vivo")
	_check(int(dd.get("members", 0)) >= 0 and int(dd.get("members", 0)) <= 200, "members del muerto = 0, nunca negativo")
	# --- muerte natural hasta 0 en un duelo 1 vs 1 (avance + ataque repetido)
	var f2: Dictionary = _start_battle(6002, ["teutonic_knights"], ["militia_spearman"])
	var guard: int = 0
	var max_seen: int = 0
	var min_seen: int = 200
	var total_hits: int = 0
	var final_events: Array = []
	while mil.has_active_battle() and guard < 24:
		guard += 1
		var bb: Dictionary = _battle()
		if bb.is_empty():
			break
		var ua: Dictionary = _u(bb, 0)
		var ud: Dictionary = _u(bb, 1)
		if bool(ud.get("alive", true)):
			max_seen = maxi(max_seen, int(ud.get("members", 0)))
			min_seen = mini(min_seen, int(ud.get("members", 0)))
			if not bool(ua.get("acted", false)):
				var r: Dictionary = mil.tactical_command(0, "attack", 1)
				if not bool(r.get("ok", false)):
					mil.tactical_command(0, "advance")
				final_events = r.get("events", final_events)
				for h in _events_of_type(r.get("events", []), "hit"):
					total_hits += 1
					max_seen = maxi(max_seen, int((h as Dictionary).get("members_before", 0)))
					min_seen = mini(min_seen, int((h as Dictionary).get("members_after", 0)))
		if mil.has_active_battle():
			var et2: Dictionary = mil.tactical_end_turn()
			if bool(et2.get("finished", false)):
				final_events = et2.get("events", final_events)
				break
	_check(not mil.has_active_battle(), "duelo 1 vs 1 se resuelve hasta el final (guard=%d)" % guard)
	var rep: Dictionary = mil.get_last_battle()
	_check(str(rep.get("winner", "")) == "france", "gana el atacante (caballeros teutónicos) en el duelo")
	_check(int(rep.get("defender_remaining_members", -1)) == 0 and int(rep.get("defender_start_members", 0)) == 200, "informe: defensor 200 -> 0 miembros")
	_check(total_hits >= 1 and min_seen == 0 and max_seen <= 200, "a lo largo del duelo: members 200 -> 0, nunca >200 ni <0 (hits=%d, max=%d, min=%d)" % [total_hits, max_seen, min_seen])
	var rep_events: Array = rep.get("events", [])
	var rep_hits: Array = _events_of_type(rep_events, "hit")
	var rep_deaths: Array = _events_of_type(rep_events, "death")
	var lethal_ok: bool = false
	for h2 in rep_hits:
		if int((h2 as Dictionary).get("members_after", -1)) == 0:
			lethal_ok = true
	_check(lethal_ok and rep_deaths.size() >= 1, "informe final: hit letal con members_after=0 y evento 'death'")
	var last_hit_ev: Dictionary = rep_hits[rep_hits.size() - 1] if not rep_hits.is_empty() else {}
	_check(int(last_hit_ev.get("members_before", 0)) > 0 and int(last_hit_ev.get("members_lost", 0)) == int(last_hit_ev.get("members_before", 0)), "último golpe: members_lost == members_before (sin bajar de 0)")
	_check(str(rep.get("result", "")) == "victory" and bool(rep.get("player_won", false)) and not bool(rep.get("victory_trigger", true)), "N3 ganado por el jugador: result=victory, player_won=true, victory_trigger=false (solo N1)")
	_check(_max_members_seen(rep_events) <= 200, "ningún evento rebasa 200 miembros")
	_metrics["groups"]["c3"] = {"first_hit_lost": int(hit.get("members_lost", 0)), "first_hit_members_after": mem_after, "duel_hits": total_hits, "duel_rounds": int(rep.get("round_count", 0)), "defender_members_end": int(rep.get("defender_remaining_members", -1))}


# ---------------------------------------------------------------------------
# C4 — generales: asignación, atributos, calidad ±20 %, heridas y recuperación
# ---------------------------------------------------------------------------

func _expected_general(ch_command: int, ch_vigor: int, ch_wounds: int) -> Dictionary:
	var max_w: int = 3
	var w: int = clampi(ch_wounds, 0, max_w)
	var strength: int = clampi(int(roundf(50.0 + float(ch_command - 50) * 0.5 + float(ch_vigor - 70) * 0.25)), 20, 95)
	var intel: int = clampi(int(roundf(50.0 + float(ch_command - 50) * 0.5)), 20, 95)
	var mult: float = 1.0 - 0.05 * float(w)
	var ce: float = float(ch_command) * mult
	var se: float = float(strength) * mult
	var ie: float = float(intel) * mult
	var rating: float = 0.5 * ce + 0.25 * se + 0.25 * ie
	return {"strength": strength, "intelligence": intel, "command_effective": roundf(ce * 100.0) / 100.0, "rating": roundf(rating * 100.0) / 100.0}


func _test_generals() -> void:
	_begin("C4 · Generales: uno por ejército, atributos, ventaja de calidad ±20 %, heridas y recuperación")
	# --- asignación por defecto (gobernante) y estructura
	var f: Dictionary = _start_battle(7001, ["militia_spearman", "militia_spearman"], ["militia_spearman", "militia_spearman"])
	var b: Dictionary = _battle()
	var gens: Dictionary = b.get("generals", {})
	var sg: Dictionary = b.get("side_generals", {})
	_check((gens.get("attacker", []) as Array).size() == 1 and (gens.get("defender", []) as Array).size() == 1, "un general por ejército (1 atacante + 1 defensor)")
	var ga: Dictionary = sg.get("attacker", {})
	var gd: Dictionary = sg.get("defender", {})
	_check(str(ga.get("character_id", "")) == "france_ruler" and str(ga.get("source", "")) == "ruler" and str(ga.get("name", "")) == "Felipe VI de Valois", "sin comandante R4: general = gobernante (Felipe VI, source=ruler)")
	_check(str(gd.get("character_id", "")) == "england_ruler" and str(gd.get("name", "")) == "Eduardo III", "defensor: general = gobernante (Eduardo III)")
	var gfields_ok: bool = true
	for gk in ["name", "character_id", "command", "strength", "intelligence", "vigor", "vigor_max", "wounds", "wounded", "status", "command_effective", "rating", "quality_bonus", "portrait_path", "army_id", "faction"]:
		if not ga.has(gk) or not gd.has(gk):
			gfields_ok = false
	_check(gfields_ok, "generales con mando/fuerza/inteligencia/vigor/heridas/estado/rating/quality_bonus")
	_check(str(ga.get("status", "")) == "healthy" and not bool(ga.get("wounded", true)) and int(ga.get("wounds", -1)) == 0, "general sano: status=healthy, wounded=false, wounds=0")
	# fórmula exacta
	var ea: Dictionary = _expected_general(74, 78, 0)
	var ed: Dictionary = _expected_general(88, 84, 0)
	_check(int(ga.get("strength", -1)) == int(ea.get("strength", -2)) and int(ga.get("intelligence", -1)) == int(ea.get("intelligence", -2)), "Francia: fuerza=%d (50+24·0.5+8·0.25) e inteligencia=%d (50+24·0.5)" % [int(ga.get("strength", 0)), int(ga.get("intelligence", 0))])
	_check(int(gd.get("strength", -1)) == int(ed.get("strength", -2)) and int(gd.get("intelligence", -1)) == int(ed.get("intelligence", -2)), "Inglaterra: fuerza=%d e inteligencia=%d" % [int(gd.get("strength", 0)), int(gd.get("intelligence", 0))])
	_check_approx(float(ga.get("rating", 0.0)), float(ea.get("rating", 0.0)), 0.011, "rating Francia = 0.5·74 + 0.25·64 + 0.25·62 = %.2f" % float(ea.get("rating", 0.0)))
	_check_approx(float(gd.get("rating", 0.0)), float(ed.get("rating", 0.0)), 0.011, "rating Inglaterra = 0.5·88 + 0.25·73 + 0.25·69 = %.2f" % float(ed.get("rating", 0.0)))
	var exp_bonus_a: float = clampf((float(ea.get("rating", 0.0)) - float(ed.get("rating", 0.0))) / 100.0 * 1.25, -0.2, 0.2)
	var exp_bonus_d: float = clampf((float(ed.get("rating", 0.0)) - float(ea.get("rating", 0.0))) / 100.0 * 1.25, -0.2, 0.2)
	_check_approx(float(ga.get("quality_bonus", 9.0)), exp_bonus_a, 0.0005, "quality_bonus atacante = clamp((rating_a−rating_d)/100·1.25, ±0.20) = %.4f" % exp_bonus_a)
	_check_approx(float(gd.get("quality_bonus", 9.0)), exp_bonus_d, 0.0005, "quality_bonus defensor = %.4f (simétrico)" % exp_bonus_d)
	_check(float(ga.get("quality_bonus", 9.0)) >= -0.2 and float(ga.get("quality_bonus", -9.0)) <= 0.2 and float(ga.get("quality_bonus", 0.0)) < 0.0, "Francia con peor general: bonus negativo dentro de ±20 %% (%.4f)" % float(ga.get("quality_bonus", 0.0)))
	_check(mil.get_battle_general("attacker").get("character_id", "") == "france_ruler", "get_battle_general('attacker') devuelve el general principal")
	var q: Dictionary = b.get("quality", {})
	_check_approx(float((q.get("attacker", {}) as Dictionary).get("bonus", 9.0)), exp_bonus_a, 0.0005, "battle.quality.attacker.bonus = %.4f" % exp_bonus_a)
	# --- comandante R4 asignado
	var f2: Dictionary = _start_battle(7002, ["militia_spearman"], ["militia_spearman"], {"attacker": "france_courtier_1"})
	var b2: Dictionary = _battle()
	var ga2: Dictionary = (b2.get("side_generals", {}) as Dictionary).get("attacker", {})
	_check(str(ga2.get("character_id", "")) == "france_courtier_1" and str(ga2.get("source", "")) == "commander" and str(ga2.get("name", "")) == "Godofredo de Charny", "comandante R4 asignado: general = france_courtier_1 (Godofredo), source=commander")
	_check(int(ga2.get("command", 0)) == 84 and int(ga2.get("strength", 0)) == 68 and int(ga2.get("intelligence", 0)) == 67, "atributos del comandante: mando 84, fuerza 68, inteligencia 67")
	_check_approx(float(ga2.get("rating", 0.0)), 75.75, 0.011, "rating comandante Godofredo = 0.5·84 + 0.25·68 + 0.25·67 = 75.75")
	# --- tope ±20 % con generales muy dispares
	var f3: Dictionary = _start_battle(7003, ["militia_spearman"], ["militia_spearman"], {"attacker": "france_courtier_1", "defender": "england_courtier_2"})
	var b3: Dictionary = _battle()
	var sg3: Dictionary = b3.get("side_generals", {})
	_check_approx(float((sg3.get("attacker", {}) as Dictionary).get("quality_bonus", 0.0)), 0.2, 0.0005, "tope +20 %: Godofredo (84/74) vs Hugo (58/64) -> +0.20")
	_check_approx(float((sg3.get("defender", {}) as Dictionary).get("quality_bonus", 0.0)), -0.2, 0.0005, "tope −20 % para el general débil -> −0.20")
	# --- efecto medible en daño con la MISMA tirada (misma semilla, mismas órdenes)
	var dmg_a: int = _first_melee_damage(7100, "france_courtier_1", "england_courtier_1")
	var dmg_b: int = _first_melee_damage(7100, "france_courtier_2", "england_courtier_1")
	_check(dmg_a > dmg_b, "mismo dado y mismas órdenes: general fuerte (Godofredo) hace %d de daño vs general débil (Mateo) %d" % [dmg_a, dmg_b])
	_check(float(dmg_a) / float(maxi(1, dmg_b)) >= 1.15 and float(dmg_a) / float(maxi(1, dmg_b)) <= 1.40, "diferencia de daño por calidad en rango esperado (x%.2f; bonus +0.078 vs −0.156)" % (float(dmg_a) / float(maxi(1, dmg_b))))
	# --- efecto en resultado de batalla (auto-resolución, misma semilla y mismas unidades)
	var out_a: Dictionary = _auto_quality_run(7200, "france_courtier_1", "england_courtier_2")
	var out_b: Dictionary = _auto_quality_run(7200, "france_courtier_2", "england_courtier_1")
	var margin_a: int = int(out_a.get("defender_losses", 0)) - int(out_a.get("attacker_losses", 0))
	var margin_b: int = int(out_b.get("defender_losses", 0)) - int(out_b.get("attacker_losses", 0))
	_check(margin_a > margin_b, "resultado con generales de distinta calidad: margen (bajas defensoras−atacantes) A=%d > B=%d (misma semilla)" % [margin_a, margin_b])
	_check(int(out_a.get("attacker_losses", 999)) <= int(out_b.get("attacker_losses", 0)) and int(out_a.get("defender_losses", 0)) >= int(out_b.get("defender_losses", 999)), "el bando con mejor general sufre ≤ bajas y causa ≥ bajas (A: %d/%d, B: %d/%d)" % [int(out_a.get("attacker_losses", 0)), int(out_a.get("defender_losses", 0)), int(out_b.get("attacker_losses", 0)), int(out_b.get("defender_losses", 0))])
	# --- heridas: derrota clara del defensor -> general herido (garantizado por bajas >= 60 %)
	var wstate: Dictionary = _wound_battle(7300)
	var rep: Dictionary = wstate.get("report", {})
	var wounds_list: Array = rep.get("wounds", [])
	var eng_pre: Dictionary = wstate.get("eng_pre", {})
	_check(str(rep.get("winner", "")) == "france" and wounds_list.size() >= 1, "derrota clara del defensor: informe con generales heridos (%d)" % wounds_list.size())
	var w_eng: Dictionary = {}
	for wv in wounds_list:
		if typeof(wv) == TYPE_DICTIONARY and str((wv as Dictionary).get("character_id", "")) == "england_ruler":
			w_eng = wv
	_check(not w_eng.is_empty() and int(w_eng.get("wounds", 0)) == 1 and int(w_eng.get("vigor", 0)) == int(eng_pre.get("vigor", 0)) - 8 and str(w_eng.get("status", "")) == "wounded", "Eduardo III herido: wounds=1, vigor %d -> %d, status=wounded" % [int(eng_pre.get("vigor", 0)), int(eng_pre.get("vigor", 0)) - 8])
	var w_fr_ok: bool = true
	for wv2 in wounds_list:
		if typeof(wv2) == TYPE_DICTIONARY and str((wv2 as Dictionary).get("faction", "")) == "france":
			w_fr_ok = false
	_check(w_fr_ok and int((rep.get("side_generals", {}) as Dictionary).get("attacker", {}).get("wounds", -1)) == 0, "el general ganador no resulta herido (Francia wounds=0)")
	var rolls: Array = rep.get("general_rolls", [])
	var roll_eng: Dictionary = {}
	for rv in rolls:
		if typeof(rv) == TYPE_DICTIONARY and str((rv as Dictionary).get("character_id", "")) == "england_ruler":
			roll_eng = rv
	_check(not roll_eng.is_empty() and bool(roll_eng.get("guaranteed", false)) and float(roll_eng.get("loss_fraction", 0.0)) >= 0.6 and bool(roll_eng.get("wounded", false)), "regla determinista: loss_fraction=%.2f >= 0.60 -> herida garantizada (roll=%.4f, chance=%.2f)" % [float(roll_eng.get("loss_fraction", 0.0)), float(roll_eng.get("roll", 0.0)), float(roll_eng.get("chance", 0.0))])
	var gws: Dictionary = mil.get_general_status("england")
	_check(int(gws.get("wounds", 0)) == 1 and bool(gws.get("wounded", false)) and str(gws.get("status", "")) == "wounded" and int(gws.get("vigor", 0)) == int(eng_pre.get("vigor", 0)) - 8, "get_general_status('england') observable: wounded=true, status=wounded, wounds=1")
	var ruler: Dictionary = ((state.dynasty["factions"] as Dictionary)["england"] as Dictionary)["ruler"]
	_check(int(ruler.get("wounds", 0)) == 1 and bool(ruler.get("wounded", false)) and int(ruler.get("vigor", 0)) == int(eng_pre.get("vigor", 0)) - 8, "state.dynasty.factions.england.ruler expone wounds/wounded/vigor para el retrato/panel")
	var gw_evs: Array = _events_of_type(rep.get("events", []), "general_wounded")
	_check(gw_evs.size() >= 1 and str((gw_evs[0] as Dictionary).get("faction", "")) == "england" and int((gw_evs[0] as Dictionary).get("wounds", 0)) == 1, "evento 'general_wounded' con facción/carácter/herida para la UI")
	# --- herida acumulativa: −5 % Mando por herida (tope 3) y efecto en poder N1/N2
	var army_e: Dictionary = mil.spawn_army("england", "region_inglaterra_norte", ["militia_spearman", "militia_spearman"])
	var e_aid: String = str(army_e.get("army_id", ""))
	state.diplomacy["commanders"][e_aid] = "england_ruler"
	var pow_wounded: float = mil.get_army_power(mil.get_army(e_aid), "region_inglaterra_norte", false, "N1")
	var cmd_eff: int = mil._army_commander_command("england", e_aid)
	_check(cmd_eff == 84, "Mando efectivo con 1 herida: round(88·0.95) = 84 (base 88)")
	var gen_now: Dictionary = mil._general_for_army("england", e_aid)
	var e_wounded: Dictionary = _expected_general(88, 76, 1)
	_check(int(gen_now.get("wounds", 0)) == 1 and str(gen_now.get("status", "")) == "wounded" and absf(float(gen_now.get("command_effective", 0.0)) - float(e_wounded.get("command_effective", 0.0))) <= 0.011 and absf(float(gen_now.get("rating", 0.0)) - float(e_wounded.get("rating", 0.0))) <= 0.021, "próxima batalla: general herido command_effective=%.2f y rating=%.2f (antes 88.0 / 79.5)" % [float(e_wounded.get("command_effective", 0.0)), float(e_wounded.get("rating", 0.0))])
	ruler["wounds"] = 0
	ruler["wounded"] = false
	ruler["convalescing"] = false
	ruler["wound_heal_progress"] = 0
	ruler["vigor"] = int(eng_pre.get("vigor", 84))
	var pow_healthy: float = mil.get_army_power(mil.get_army(e_aid), "region_inglaterra_norte", false, "N1")
	var gen_sano: Dictionary = mil._general_for_army("england", e_aid)
	_check(pow_wounded < pow_healthy, "poder N1 con general herido (%.2f) < poder con general sano (%.2f)" % [pow_wounded, pow_healthy])
	_check(float(gen_sano.get("command_effective", 0.0)) == 88.0 and float(gen_sano.get("rating", 0.0)) == 79.5, "sin heridas: command_effective=88.0 y rating=79.5 (control)")
	state.diplomacy["commanders"].erase(e_aid)
	# --- recuperación trimestral: +1 vigor/trimestre hasta vigor_max; 1 herida cada 2 trimestres
	ruler["wounds"] = 1
	ruler["wounded"] = true
	ruler["convalescing"] = true
	ruler["wound_heal_progress"] = 0
	ruler["vigor"] = 76
	ruler["vigor_max"] = 86
	mil.on_turn_begin()
	_check(int(ruler.get("vigor", 0)) == 77 and int(ruler.get("wounds", 0)) == 1 and int(ruler.get("wound_heal_progress", 0)) == 1 and bool(ruler.get("wounded", false)), "trimestre 1 de convalecencia: vigor 76->77, wounds=1, progreso 1/2")
	mil.on_turn_begin()
	_check(int(ruler.get("vigor", 0)) == 78 and int(ruler.get("wounds", 0)) == 0 and not bool(ruler.get("wounded", true)) and int(ruler.get("wound_heal_progress", -1)) == 0, "trimestre 2: vigor 77->78, herida curada (wounds=0, wounded=false)")
	_check(str(mil.get_general_status("england").get("status", "")) == "healthy", "get_general_status: status=healthy tras cerrar la herida")
	_check(bool(ruler.get("convalescing", false)) and int(ruler.get("vigor", 0)) == 78, "sigue en convalecencia (vigor 78 < 86): +1/trimestre hasta vigor_max")
	var q_guard: int = 0
	while int(ruler.get("vigor", 0)) < 86 and q_guard < 12:
		q_guard += 1
		mil.on_turn_begin()
	_check(int(ruler.get("vigor", 0)) == 86 and bool(ruler.get("wounded", true)) == false and not bool(ruler.get("convalescing", true)), "recuperación completa: vigor 86/86, sin heridas, convalecencia cerrada (%d trimestres extra)" % q_guard)
	_check(int(ruler.get("wounds", -1)) == 0 and int((state.dynasty["factions"]["england"] as Dictionary)["ruler"].get("wounds", -1)) == 0, "estado persistente de heridas coherente (wounds=0)")
	# --- heridas acumulativas y tope (3 heridas -> −15 % Mando)
	_reset(7301)
	mil.spawn_army("france", "region_normandia", ["militia_spearman"])
	var w1: Dictionary = mil._apply_wound_to_general("france", "france_courtier_1")
	var w2: Dictionary = mil._apply_wound_to_general("france", "france_courtier_1")
	var w3: Dictionary = mil._apply_wound_to_general("france", "france_courtier_1")
	var w4: Dictionary = mil._apply_wound_to_general("france", "france_courtier_1")
	_check(bool(w1.get("applied", false)) and bool(w2.get("applied", false)) and bool(w3.get("applied", false)) and not bool(w4.get("applied", true)), "heridas acumulativas: 3 aplicadas, la 4.ª rechazada (tope wounds_max=3)")
	_check(int(w3.get("wounds", 0)) == 3 and int(w3.get("vigor", 0)) == 74 - 24, "3 heridas: wounds=3 y vigor 74 -> 50 (−8 por herida)")
	var g3: Dictionary = mil._general_from_character("france", "army_x", mil._find_character_dict("france", "france_courtier_1"), "commander")
	var e3g: Dictionary = _expected_general(84, 50, 3)
	_check(absf(float(g3.get("command_effective", 0.0)) - float(e3g.get("command_effective", 0.0))) <= 0.011, "3 heridas -> Mando efectivo 84·0.85 = %.1f (−5 %% por herida, tope −15 %%)" % float(e3g.get("command_effective", 0.0)))
	_check_approx(float(g3.get("rating", 0.0)), float(e3g.get("rating", 0.0)), 0.021, "rating con 3 heridas = %.2f (fuerza 62 por vigor 50, ×0.85)" % float(e3g.get("rating", 0.0)))
	_metrics["groups"]["c4"] = {"quality_rating_fr": float(ga.get("rating", 0.0)), "quality_rating_en": float(gd.get("rating", 0.0)), "bonus_fr": float(ga.get("quality_bonus", 0.0)), "dmg_godofredo": dmg_a, "dmg_mateo": dmg_b, "margin_A": margin_a, "margin_B": margin_b, "wound_vigor": int(w_eng.get("vigor", 0)), "recovery_quarters_extra": q_guard}


func _first_melee_damage(seed_value: int, atk_cmd: String, def_cmd: String) -> int:
	var f: Dictionary = _start_battle(seed_value, ["militia_spearman"], ["militia_spearman"], {"attacker": atk_cmd, "defender": def_cmd})
	if _battle().is_empty():
		return -1
	mil.tactical_command(0, "advance")
	mil.tactical_end_turn()
	var r: Dictionary = mil.tactical_command(0, "attack", 1)
	var hits: Array = _events_of_type(r.get("events", []), "hit")
	if hits.is_empty():
		return -1
	return int((hits[0] as Dictionary).get("damage", -1))


func _auto_quality_run(seed_value: int, atk_cmd: String, def_cmd: String) -> Dictionary:
	var f: Dictionary = _start_battle(seed_value, ["militia_spearman", "militia_spearman", "militia_spearman"], ["militia_spearman", "militia_spearman", "militia_spearman"], {"attacker": atk_cmd, "defender": def_cmd})
	var auto: Dictionary = mil.tactical_auto_resolve()
	var rep: Dictionary = auto.get("result", {})
	if rep.is_empty():
		rep = mil.get_last_battle()
	return rep


func _wound_battle(seed_value: int) -> Dictionary:
	var pre: Dictionary = {}
	_reset(seed_value)
	pre = mil.get_general_status("england")
	mil.spawn_army("france", "region_normandia", ["teutonic_knights", "teutonic_knights", "teutonic_knights", "teutonic_knights"])
	mil.spawn_army("england", "region_inglaterra_sur", ["militia_spearman", "militia_spearman"])
	mil.attack_region("france", "region_inglaterra_sur", ["army_1"])
	var auto: Dictionary = mil.tactical_auto_resolve()
	var rep: Dictionary = auto.get("result", {})
	if rep.is_empty():
		rep = mil.get_last_battle()
	return {"report": rep, "eng_pre": pre}


# ---------------------------------------------------------------------------
# C5 — retirada: huida al borde, persecución por la espalda, retirada fallida
# ---------------------------------------------------------------------------

func _test_retreat() -> void:
	_begin("C5 · Retirada: no instantánea hasta el borde, persecución con bajas, fallo si te alcanzan, moral/prestigio y IA")
	# --- R1: retirada exitosa del jugador (multi-fase, sale por su borde)
	var f: Dictionary = _start_battle(8001, ["militia_spearman"], ["militia_spearman"])
	var b: Dictionary = _battle()
	_place(0, 1, 0, 0.0, 0.0)
	_place(1, 3, 0, 0.0, 0.0)
	var prestige_before: int = state.prestige
	var rr: Dictionary = mil.tactical_command(0, "retreat")
	_check(bool(rr.get("ok", false)) and str(rr.get("retreat", "")) == "fleeing", "orden de retirada aceptada; primer segmento 'fleeing' (no instantánea)")
	var b1: Dictionary = _battle()
	var u0: Dictionary = _u(b1, 0)
	_check(bool(u0.get("retreating", false)) and not bool(u0.get("retreated", true)) and bool(u0.get("alive", true)), "tras la orden: retreating=true, retreated=false (aún en el campo)")
	_check(float(u0.get("x", 1.0)) < 0.30, "huye hacia su borde propio: x 0.375 -> %.3f" % float(u0.get("x", 1.0)))
	_check(float(u0.get("move_duration", 0.0)) > 0.3 and (u0.get("move_track", []) as Array).size() >= 8, "huida en continuo: duración %.2f s y track de %d muestras" % [float(u0.get("move_duration", 0.0)), (u0.get("move_track", []) as Array).size()])
	_check_approx(float(u0.get("morale", 0)), 60.0, 0.01, "penalización de moral por ordenar retirada: 70 -> 60 (−10)")
	_check(bool(u0.get("retreat_penalty_applied", false)) and float(u0.get("retreat_progress", 0.0)) > 0.0 and float(u0.get("retreat_progress", 1.0)) < 1.0, "penalización aplicada una vez y progreso de huida 0<%.2f<1" % float(u0.get("retreat_progress", 0.0)))
	var r_evs: Array = rr.get("events", [])
	var r_moves: Array = _events_of_type(r_evs, "move")
	_check(_events_of_type(r_evs, "retreat_start").size() == 1 and r_moves.size() == 1 and str((r_moves[0] as Dictionary).get("reason", "")) == "retreat" and bool((r_moves[0] as Dictionary).get("blocked", true)) == false, "eventos: retreat_start + move(reason=retreat, blocked=false)")
	# la huida se completa en la fase de retirada del turno enemigo (no en la orden)
	var guard: int = 0
	var et1_ok: bool = false
	while mil.has_active_battle() and guard < 6:
		guard += 1
		var etm: Dictionary = mil.tactical_end_turn()
		et1_ok = et1_ok or bool(etm.get("ok", false))
	_check(et1_ok and not mil.has_active_battle(), "la huida se completa en la fase de retirada del turno enemigo (guard=%d)" % guard)
	var rep: Dictionary = mil.get_last_battle()
	var ret: Dictionary = rep.get("retreat", {})
	_check(str(rep.get("winner", "")) == "england" and bool(rep.get("attacker_won", true)) == false, "sin unidades atacantes en el campo, gana el defensor (Inglaterra)")
	_check(str(rep.get("result", "")) == "defeat" and bool(rep.get("player_won", true)) == false, "informe desde el jugador: result=defeat, player_won=false")
	_check_eq(int(((ret.get("by_side", {}) as Dictionary).get("attacker", {}) as Dictionary).get("escaped", -1)), 1, "retirada: 1 batallón atacante escapado por su borde")
	_check(str(ret.get("loser", "")) == "france" and int(ret.get("loser_escaped", 0)) == 1, "el perdedor que huyó queda registrado (loser=france, loser_escaped=1)")
	_check_eq(int(ret.get("prestige_loss", -1)), 2, "consecuencia: −2 prestigio por retirada del perdedor")
	_check_eq(state.prestige, prestige_before - 12, "prestigio de Francia: −10 (derrota) −2 (retirada) = −12 (%d -> %d)" % [prestige_before, state.prestige])
	_check(mil.get_armies("france").size() >= 1, "el ejército atacante sobrevive (unidad retirada conservada)")
	_check(int(rep.get("attacker_remaining_members", 0)) == 200 and int(rep.get("attacker_losses", -1)) == 0, "retirada limpia sin persecución: 200 miembros conservados, 0 bajas")
	var r_esc: Array = _events_of_type(rep.get("events", []), "retreat_escape")
	_check(r_esc.size() == 1 and int((r_esc[0] as Dictionary).get("unit", -1)) == 0, "evento 'retreat_escape' del batallón 0 al salir del campo")
	# --- R2: persecución causa bajas por la espalda durante la huida
	var f2: Dictionary = _start_battle(8002, ["light_horseman"], ["militia_spearman"])
	_place(0, 1, 0, 0.0, 0.0)
	_place(1, 3, 0, -0.4, 0.0)
	var rr2: Dictionary = mil.tactical_command(0, "retreat")
	var b2: Dictionary = _battle()
	var u2: Dictionary = _u(b2, 0)
	var lh2: Dictionary = u2.get("last_hit", {})
	var evs2: Array = rr2.get("events", [])
	var hits2: Array = _events_of_type(evs2, "hit")
	var pursuit_hits: Array = []
	for hv in hits2:
		if str((hv as Dictionary).get("kind", "")) == "pursuit" and str((hv as Dictionary).get("dir", "")) == "rear":
			pursuit_hits.append(hv)
	_check(bool(rr2.get("ok", false)) and bool(u2.get("retreating", false)), "a 1.0 celda del enemigo (> catch 0.75): la retirada arranca")
	_check(pursuit_hits.size() == 1 and int((pursuit_hits[0] as Dictionary).get("members_lost", 0)) >= 1 and int((pursuit_hits[0] as Dictionary).get("target", -1)) == 0, "persecución por la espalda: 1 impacto 'pursuit' dir='rear' con %d bajas" % int((pursuit_hits[0] as Dictionary).get("members_lost", 0)))
	_check(str(lh2.get("kind", "")) == "pursuit" and str(lh2.get("dir", "")) == "rear" and int(lh2.get("members_after", 200)) < 200, "last_hit del fugitivo: kind=pursuit, dir=rear, members %d" % int(lh2.get("members_after", 200)))
	_check(int(u2.get("members", 200)) < 200 and int(lh2.get("members_lost", 0)) == 200 - int(u2.get("members", 200)), "members del fugitivo baja en el impacto de persecución (200 -> %d)" % int(u2.get("members", 200)))
	_check(int(u2.get("morale", 99)) < 60 and int(lh2.get("morale_after", -1)) == int(u2.get("morale", -2)), "moral extra por persecución: %d (< 60 tras −10 de orden y −5 de persecución)" % int(u2.get("morale", 0)))
	var guard2: int = 0
	while mil.has_active_battle() and guard2 < 6:
		guard2 += 1
		mil.tactical_end_turn()
	var rep2: Dictionary = mil.get_last_battle()
	_check(not mil.has_active_battle() and str(rep2.get("winner", "")) == "england", "el fugitivo perseguido acaba saliendo; gana Inglaterra")
	var fr_side: Dictionary = ((rep2.get("retreat", {}) as Dictionary).get("by_side", {}) as Dictionary).get("attacker", {})
	_check(int(fr_side.get("escaped", 0)) == 1 and int(rep2.get("attacker_members_lost", 0)) >= 2 and int(rep2.get("attacker_losses", 0)) > 0, "retirada con persecución: escapa pero con bajas reales (%d miembros perdidos)" % int(rep2.get("attacker_members_lost", 0)))
	var all_pursuit_hits: int = 0
	var pursuit_members_lost: int = 0
	for h2 in _events_of_type(rep2.get("events", []), "hit"):
		if str((h2 as Dictionary).get("kind", "")) == "pursuit" and str((h2 as Dictionary).get("dir", "")) == "rear":
			all_pursuit_hits += 1
			pursuit_members_lost += int((h2 as Dictionary).get("members_lost", 0))
	_check(all_pursuit_hits >= 1 and pursuit_members_lost == int(rep2.get("attacker_members_lost", -1)), "bajas de la huida = suma de impactos de persecución (%d impactos, %d bajas)" % [all_pursuit_hits, pursuit_members_lost])
	# --- R3: retirada fallida si el enemigo está a <= catch (0.75) -> sigue combatiendo
	var f3: Dictionary = _start_battle(8003, ["militia_spearman"], ["militia_spearman"])
	_place(0, 2, 1, 0.38, 0.0)
	_place(1, 3, 1, 0.0, 0.0)
	var dist_c: float = _dist_cells(_battle(), _u(_battle(), 0), _u(_battle(), 1))
	var rr3: Dictionary = mil.tactical_command(0, "retreat")
	_check(bool(rr3.get("ok", false)) and str(rr3.get("retreat", "")) == "failed", "a %.2f celdas (<= catch 0.75): la retirada falla" % dist_c)
	var b3: Dictionary = _battle()
	var u3: Dictionary = _u(b3, 0)
	_check(not bool(u3.get("retreating", true)) and not bool(u3.get("retreated", true)) and bool(u3.get("retreat_failed", false)) and bool(u3.get("alive", true)), "retirada fallida: retreating=false, retreated=false, retreat_failed=true, alive=true")
	_check_approx(float(u3.get("x", 0.0)), 0.72, 0.01, "no se mueve del contacto (x=%.3f): sigue en combate" % float(u3.get("x", 0.0)))
	var rf_evs: Array = _events_of_type(rr3.get("events", []), "retreat_failed")
	_check(rf_evs.size() == 1 and str((rf_evs[0] as Dictionary).get("reason", "")) == "caught" and int((rf_evs[0] as Dictionary).get("by", -1)) == 1, "evento 'retreat_failed' reason='caught' by=1")
	_check(_events_of_type(rr3.get("events", []), "retreat_escape").is_empty(), "sin evento retreat_escape en retirada fallida")
	var et3: Dictionary = mil.tactical_end_turn()
	var b3b: Dictionary = _battle()
	_check(bool(et3.get("ok", false)) and mil.has_active_battle() and int(b3b.get("round", 0)) == 2, "la batalla continúa (ronda 2) tras la retirada fallida")
	var u3b: Dictionary = _u(b3b, 0)
	_check(int(u3b.get("members", 200)) < 200, "el enemigo en contacto golpea en su fase (la unidad sigue combatiendo: %d miembros)" % int(u3b.get("members", 200)))
	_check(not bool(u3b.get("acted", true)), "ronda 2: la unidad puede volver a actuar")
	var atk3: Dictionary = mil.tactical_command(0, "attack", 1)
	_check(bool(atk3.get("ok", false)) and _events_of_type(atk3.get("events", []), "hit").size() == 1, "sigue combatiendo: ataca en la ronda 2 y golpea al enemigo")
	# --- R4: la IA ordena retirada en derrota clara (hp <= 25 %) y sale si no la alcanzan
	var f4: Dictionary = _start_battle(8004, ["militia_spearman"], ["militia_spearman"])
	_place(0, 0, 0, 0.0, 0.0)
	_place(1, 3, 0, 0.0, 0.0)
	_set_members(1, 40)
	var b4: Dictionary = _battle()
	_set_morale(1, 60)
	var et4: Dictionary = mil.tactical_end_turn()
	_check(bool(et4.get("finished", false)), "IA en derrota clara (40/200 miembros = 20 % <= 25 %): ordena retirada y la batalla acaba")
	var rep4: Dictionary = mil.get_last_battle()
	var ret4: Dictionary = rep4.get("retreat", {})
	_check(str(rep4.get("winner", "")) == "france" and bool(rep4.get("attacker_won", false)), "gana Francia al quedar el defensor fuera del campo")
	_check_eq(int(((ret4.get("by_side", {}) as Dictionary).get("defender", {}) as Dictionary).get("escaped", -1)), 1, "IA: 1 batallón defensor escapa por su borde (x→1)")
	_check(str(ret4.get("loser", "")) == "england" and int(ret4.get("loser_escaped", 0)) == 1 and int(ret4.get("prestige_loss", -1)) == 2, "IA: perdedor que huye registrado con −2 prestigio")
	var ev4: Array = rep4.get("events", [])
	_check(_events_of_type(ev4, "retreat_start").size() >= 1 and _events_of_type(ev4, "retreat_escape").size() == 1, "IA: eventos retreat_start/retreat_escape emitidos")
	_check(int(rep4.get("attacker_losses", -1)) == 0 and int(rep4.get("defender_remaining_members", 0)) == 40, "sin persecución al estar lejos: defensor escapa con 40 miembros, atacante sin bajas")
	_metrics["groups"]["c5"] = {"escape_x": float(u0.get("x", 0.0)), "order_duration": float(u0.get("move_duration", 0.0)), "pursuit_lost_r2": 200 - int(u2.get("members", 200)), "pursuit_total_lost": int(rep2.get("attacker_members_lost", 0)), "failed_dist": dist_c, "ai_retreat_escaped": int(((ret4.get("by_side", {}) as Dictionary).get("defender", {}) as Dictionary).get("escaped", 0))}


# ---------------------------------------------------------------------------
# C6 — obstáculos y navegación A*
# ---------------------------------------------------------------------------

func _test_navigation() -> void:
	_begin("C6 · Obstáculos y navegación: río solo por puente, rodeo de villa/muro/vegetación, A* y recálculo")
	var f: Dictionary = _start_battle(9001, ["men_at_arms"], ["militia_spearman"])
	var b: Dictionary = _battle()
	var nav: Dictionary = b.get("nav", {})
	_check(int(nav.get("cols", 0)) == 12 and int(nav.get("rows", 0)) == 9 and int(nav.get("scale", 0)) == 3, "subrejilla de navegación 12×9 (nav_scale=3)")
	var rio_blocked: bool = true
	for nr in range(3, 6):
		for nc in range(3, 6):
			if not _nav_cell(b, nc, nr):
				rio_blocked = false
	_check(rio_blocked, "río (1,1): sus 9 subceldas están bloqueadas")
	var villa_blocked: bool = true
	for nr in range(6, 9):
		for nc in range(9, 12):
			if not _nav_cell(b, nc, nr):
				villa_blocked = false
	_check(villa_blocked, "villa (3,2): sus 9 subceldas bloqueadas (obstáculo real)")
	var puente_ok: bool = true
	for nr in range(0, 3):
		for nc in range(3, 6):
			if _nav_cell(b, nc, nr):
				puente_ok = false
	var puente_villa_ok: bool = true
	for nr in range(6, 9):
		for nc in range(3, 6):
			if _nav_cell(b, nc, nr):
				puente_villa_ok = false
	_check(puente_ok and puente_villa_ok, "puentes (1,0) y (1,2): 9 subceldas libres cada uno (únicos cruces del río)")
	_check(_nav_cell(b, 10, 3) and _nav_cell(b, 10, 0) and _nav_cell(b, 0, 3) and _nav_cell(b, 2, 5), "subobstáculos: muro en cada 'villa_calle' (3,0)/(3,1) subcelda (1,0); vegetación en (0,1) subceldas (0,0)/(2,2)")
	var blocked_count: int = 0
	for x in (nav.get("blocked", []) as Array):
		if int(x) != 0:
			blocked_count += 1
	_check_eq(blocked_count, 22, "total de subceldas bloqueadas = 9(río)+9(villa)+2(muros)+2(vegetación) = 22")
	# --- cruce del río: solo por el puente
	var crossed: bool = false
	var samples: Array = []
	var path_wp: Array = []
	var guard: int = 0
	var unit_u: Dictionary = {}
	while mil.has_active_battle() and guard < 8 and not crossed:
		guard += 1
		var bb: Dictionary = _battle()
		var u: Dictionary = _u(bb, 0)
		if not bool(u.get("acted", false)) and bool(u.get("alive", true)) and not bool(u.get("retreated", false)):
			var mv: Dictionary = mil.tactical_move_to(0, 0.70, 0.80)
			samples.append_array(_move_samples(mv.get("events", []), 0))
			var u_after: Dictionary = _u(_battle(), 0)
			for wv in (u_after.get("move_path", []) as Array):
				if typeof(wv) == TYPE_ARRAY and (wv as Array).size() >= 2:
					path_wp.append([float((wv as Array)[0]), float((wv as Array)[1])])
		var bnow: Dictionary = _battle()
		if bnow.is_empty():
			break
		unit_u = _u(bnow, 0)
		if int(unit_u.get("col", 0)) >= 2:
			crossed = true
			break
		if mil.has_active_battle():
			mil.tactical_end_turn()
	_check(crossed and int(unit_u.get("col", 0)) >= 2, "la caballería cruza el río y alcanza la columna 2 (col=%d, fila=%d) en %d turnos" % [int(unit_u.get("col", -1)), int(unit_u.get("row", -1)), guard])
	var none_rio: bool = true
	var on_bridge: bool = false
	var nav_ok: bool = true
	var rio_samples: int = 0
	for sp in samples:
		var sx: float = float((sp as Array)[1])
		var sy: float = float((sp as Array)[2])
		if _tile_name_at(b, sx, sy) == "rio":
			none_rio = false
			rio_samples += 1
		if _tile_name_at(b, sx, sy) in ["puente", "puente_villa"]:
			on_bridge = true
		if _nav_blocked_at(b, sx, sy):
			nav_ok = false
	_check(samples.size() >= 20, "trayectoria muestreada del cruce (%d muestras)" % samples.size())
	_check(none_rio and rio_samples == 0, "ninguna muestra de la trayectoria pisa el río (0 de %d)" % samples.size())
	_check(on_bridge, "la trayectoria pasa por 'puente' o 'puente_villa' (cruce real)")
	_check(nav_ok, "ninguna muestra cae en subcelda bloqueada de la navegación")
	var wp_bridge: bool = false
	var wp_none_rio: bool = true
	for wp in path_wp:
		var tname: String = _tile_name_at(b, float((wp as Array)[0]), float((wp as Array)[1]))
		if tname in ["puente", "puente_villa"]:
			wp_bridge = true
		if tname == "rio":
			wp_none_rio = false
	_check(path_wp.size() >= 3 and wp_bridge and wp_none_rio, "waypoints A* del cruce: %d, con paso por puente y ninguno en el río" % path_wp.size())
	# --- objetivo dentro del río: se ajusta al puente más cercano y nunca lo cruza fuera de él
	var f2: Dictionary = _start_battle(9002, ["light_horseman"], ["militia_spearman"])
	_place(0, 0, 1, 0.0, 0.0)
	var r_snap: Dictionary = mil.tactical_move_to(0, 0.375, 0.5)
	var b_s: Dictionary = _battle()
	var u_s: Dictionary = _u(b_s, 0)
	var s_samples: Array = _move_samples(r_snap.get("events", []), 0)
	var s_rio: bool = false
	var s_blocked: bool = false
	for sp2 in s_samples:
		if _tile_name_at(b_s, float((sp2 as Array)[1]), float((sp2 as Array)[2])) == "rio":
			s_rio = true
		if _nav_blocked_at(b_s, float((sp2 as Array)[1]), float((sp2 as Array)[2])):
			s_blocked = true
	_check(bool(r_snap.get("ok", false)) and not s_rio and not s_blocked, "move_to al centro del río (0.375,0.5): no entra en el río ni en subceldas bloqueadas")
	_check(not _nav_blocked_at(b_s, float(u_s.get("x", 0.0)), float(u_s.get("y", 0.0))) and _tile_name_at(b_s, float(u_s.get("x", 0.0)), float(u_s.get("y", 0.0))) != "rio", "el destino en el río se ajusta a la celda libre más cercana (posición final x=%.3f y=%.3f, tile=%s)" % [float(u_s.get("x", 0.0)), float(u_s.get("y", 0.0)), _tile_name_at(b_s, float(u_s.get("x", 0.0)), float(u_s.get("y", 0.0)))])
	var s_path: Array = u_s.get("move_path", [])
	var s_last_tile: String = ""
	if not s_path.is_empty():
		s_last_tile = _tile_name_at(b_s, float((s_path[s_path.size() - 1] as Array)[0]), float((s_path[s_path.size() - 1] as Array)[1]))
	_check(s_last_tile in ["puente", "puente_villa"], "el waypoint final del ajuste es un puente ('%s')" % s_last_tile)
	# --- rodeo de villa: objetivo dentro de la villa (3,2) -> rodea y acaba en celda libre adyacente
	var f3: Dictionary = _start_battle(9003, ["militia_spearman"], ["militia_spearman"])
	_place(0, 2, 1, 0.0, 0.0)
	var r_v: Dictionary = mil.tactical_move_to(0, 0.90, 0.90)
	var b_v: Dictionary = _battle()
	var u_v: Dictionary = _u(b_v, 0)
	var v_samples: Array = _move_samples(r_v.get("events", []), 0)
	var v_bad: int = 0
	for sp3 in v_samples:
		if _nav_blocked_at(b_v, float((sp3 as Array)[1]), float((sp3 as Array)[2])):
			v_bad += 1
	_check(bool(r_v.get("ok", false)) and v_bad == 0, "rodeo de villa: la trayectoria (%d muestras) nunca pisa subceldas bloqueadas" % v_samples.size())
	_check(not _nav_blocked_at(b_v, float(u_v.get("x", 0.0)), float(u_v.get("y", 0.0))) and _tile_name_at(b_v, float(u_v.get("x", 0.0)), float(u_v.get("y", 0.0))) != "villa", "objetivo dentro de la villa (0.90,0.90) se ajusta y rodea: acaba en (%.3f, %.3f) tile=%s" % [float(u_v.get("x", 0.0)), float(u_v.get("y", 0.0)), _tile_name_at(b_v, float(u_v.get("x", 0.0)), float(u_v.get("y", 0.0)))])
	_check(bool(r_v.get("reached", false)) and int(u_v.get("col", -1)) <= 2, "la unidad rodea la villa por la columna 2 y no entra en ella (col=%d, reached=%s)" % [int(u_v.get("col", -1)), str(r_v.get("reached", false))])
	# --- rodeo de muro (villa_calle): ruta recta cruzaría (10,3); A* rodea y llega
	var f4: Dictionary = _start_battle(9004, ["militia_spearman"], ["militia_spearman"])
	_place(0, 3, 1, 0.0, 0.0)
	_place(1, 0, 0, 0.0, 0.0)
	var r_w: Dictionary = mil.tactical_move_to(0, 0.875, 0.1667)
	var b_w: Dictionary = _battle()
	var u_w: Dictionary = _u(b_w, 0)
	var w_samples: Array = _move_samples(r_w.get("events", []), 0)
	var w_in_muro: int = 0
	var w_detour: bool = false
	for sp4 in w_samples:
		var wx: float = float((sp4 as Array)[1])
		var wy: float = float((sp4 as Array)[2])
		if _nav_blocked_at(b_w, wx, wy):
			w_in_muro += 1
		var ncx: int = int(floor(wx * 12.0))
		var ncy: int = int(floor(wy * 9.0))
		if ncx != 10 and ncy >= 1 and ncy <= 4:
			w_detour = true
	_check(bool(r_w.get("ok", false)) and bool(r_w.get("reached", false)), "rodeo de muro: la unidad llega al destino al otro lado del muro (col=%d, fila=%d)" % [int(u_w.get("col", -1)), int(u_w.get("row", -1))])
	_check(w_in_muro == 0, "ninguna muestra pisa la subcelda del muro (10,3)")
	_check(w_detour, "la ruta se desvía lateralmente (subcolumna 9 u 11) para rodear el muro en lugar de la línea recta")
	_check(_nav_cell(b_w, 10, 3), "la línea recta centro (10,4)->(10,1) cruzaría la subcelda bloqueada (10,3)")
	_check_approx(float(u_w.get("x", 0.0)), 0.875, 0.003, "destino final x=0.875 (centro de la celda (3,0))")
	_check_approx(float(u_w.get("y", 0.0)), 0.1667, 0.003, "destino final y=0.1667")
	# --- recálculo al cambiar de objetivo
	var prev_path: Array = (u_w.get("move_path", []) as Array).duplicate(true)
	var seq_before: int = int(b_w.get("event_seq", 0))
	_ready_unit(0)
	var r_re: Dictionary = mil.tactical_move_to(0, 0.125, 0.5)
	var b_re: Dictionary = _battle()
	var u_re: Dictionary = _u(b_re, 0)
	var new_path: Array = u_re.get("move_path", [])
	var changed: bool = not new_path.is_empty() and new_path.size() != prev_path.size()
	if not changed and not new_path.is_empty() and not prev_path.is_empty():
		changed = not _equal(new_path[new_path.size() - 1], prev_path[prev_path.size() - 1])
	_check(bool(r_re.get("ok", false)) and changed, "recálculo al cambiar de objetivo: nuevo move_path (%d waypoints) distinto del anterior (%d)" % [new_path.size(), prev_path.size()])
	_check(mil.get_battle_events(seq_before).size() >= 1 and not bool(r_re.get("reached", true)), "nuevo objetivo lejano: eventos nuevos (%d) y reached=false (presupuesto)" % mil.get_battle_events(seq_before).size())
	_metrics["groups"]["c6"] = {"samples_cross": samples.size(), "rio_samples": rio_samples, "villa_samples": v_samples.size(), "wall_samples": w_samples.size(), "cross_turns": guard, "snap_last_tile": s_last_tile}


# ---------------------------------------------------------------------------
# C7 — bloqueo frontal, flanqueo, melee, ranged y rout
# ---------------------------------------------------------------------------

func _test_front_block_flank_melee_rout() -> void:
	_begin("C7 · Bloqueo frontal, flanqueo en Y, melee/ranged, moral y rout")
	var f: Dictionary = _start_battle(10001, ["militia_spearman"], ["militia_spearman"])
	_place(0, 2, 1, 0.0, 0.0)
	_place(1, 3, 1, 0.0, 0.0)
	var b0: Dictionary = _battle()
	# advance: bloqueado por enemigo justo enfrente (misma fila, gap 1.0 <= block_range 1.15)
	var adv: Dictionary = mil.tactical_command(0, "advance")
	_check(not bool(adv.get("ok", true)) and str(adv.get("reason", "")) == "blocked" and int(adv.get("blocker", -1)) == 1, "avance con enemigo enfrente (gap 1.0): rechazado (blocked, blocker=1)")
	var b1: Dictionary = _battle()
	var u1: Dictionary = _u(b1, 0)
	_check_approx(float(u1.get("x", 0.0)), 0.625, 0.001, "no avanza: x sigue en 0.625 (posición intacta)")
	_check(not bool(u1.get("acted", true)) and str(u1.get("state", "")) == "blocked", "el intento bloqueado no consume la acción (acted=false) y deja state=blocked")
	var blk_evs: Array = _events_of_type(adv.get("events", []), "blocked")
	_check(blk_evs.size() == 1 and str((blk_evs[0] as Dictionary).get("reason", "")) == "front" and int((blk_evs[0] as Dictionary).get("by", -1)) == 1, "evento 'blocked' reason=front by=1")
	# move_to recto: se acerca hasta contacto (0.62) y se detiene; no atraviesa
	var mv: Dictionary = mil.tactical_move_to(0, 0.98, 0.5)
	var b2: Dictionary = _battle()
	var u2: Dictionary = _u(b2, 0)
	var gap2: float = _dist_cells(b2, u2, _u(b2, 1))
	_check(bool(mv.get("ok", false)) and bool(mv.get("blocked", false)) and not bool(mv.get("reached", true)), "move_to recto más allá del enemigo: avanza pero queda bloqueado (blocked=true, reached=false)")
	_check_approx(gap2, 0.62, 0.03, "queda en contacto con el enemigo (gap %.3f ≈ 0.62)" % gap2)
	_check(float(u2.get("x", 0.0)) < float(_u(b2, 1).get("x", 0.0)), "no atraviesa al enemigo (x=%.3f < x_enemigo=%.3f)" % [float(u2.get("x", 0.0)), float(_u(b2, 1).get("x", 0.0))])
	_check(_events_of_type(mv.get("events", []), "blocked").size() == 1, "evento 'blocked' al alcanzar el contacto")
	# flanqueo: moverse en Y (hacia arriba) hasta salir del cono frontal
	_ready_unit(0)
	var mv_y: Dictionary = mil.tactical_move_to(0, 0.625, 0.05)
	var b3: Dictionary = _battle()
	var u3: Dictionary = _u(b3, 0)
	var gap_y: float = _dist_cells(b3, u3, _u(b3, 1))
	var lat_y: float = absf(float(u3.get("y", 0.0)) - float(_u(b3, 1).get("y", 0.0))) * 3.0
	_check(bool(mv_y.get("ok", false)) and lat_y > 0.75, "flanqueo: se desplaza en Y (desplazamiento lateral %.2f celdas > block_half_width 0.75)" % lat_y)
	_check(mil._front_blocker(b3, u3) == -1, "tras flanquear, ya no hay bloqueo frontal (_front_blocker=-1)")
	_check(float(u3.get("x", 0.0)) < float(_u(b3, 1).get("x", 0.0)), "durante el flanqueo no ha cruzado por delante del enemigo (x=%.3f)" % float(u3.get("x", 0.0)))
	var gap_ok: bool = gap_y > 0.75
	_check(gap_ok, "el batallón se ha separado lateralmente del enemigo (distancia %.2f celdas)" % gap_y)
	_ready_unit(0)
	var adv2: Dictionary = mil.tactical_command(0, "advance")
	var b4: Dictionary = _battle()
	var u4: Dictionary = _u(b4, 0)
	_check(bool(adv2.get("ok", false)) and not bool(adv2.get("finished", true)), "tras flanquear, 'advance' ya no está bloqueado y avanza")
	_check(int(u4.get("col", -1)) == 3 and int(u4.get("row", -1)) == 0, "avance de flanqueo: alcanza (3,0), a espaldas del enemigo en (3,1) (col=%d, fila=%d)" % [int(u4.get("col", -1)), int(u4.get("row", -1))])
	_check(_events_of_type(adv2.get("events", []), "blocked").is_empty(), "sin eventos 'blocked' en el avance de flanqueo")
	# --- melee: daño, bajas, moral
	var f2: Dictionary = _start_battle(10002, ["militia_spearman"], ["militia_spearman"])
	_place(0, 2, 1, 0.0, 0.0)
	_place(1, 3, 1, 0.0, 0.0)
	var bm: Dictionary = _battle()
	var def_before: Dictionary = _u(bm, 1)
	var atk_melee: Dictionary = mil.tactical_command(0, "attack", 1)
	var bm2: Dictionary = _battle()
	var atk_u: Dictionary = _u(bm2, 0)
	var def_u: Dictionary = _u(bm2, 1)
	_check(bool(atk_melee.get("ok", false)), "melee: ataque a 1.0 celda aceptado (<= melee_reach 1.45)")
	_check(int(def_u.get("members", 200)) < 200 and int(def_u.get("morale", 99)) < int(def_before.get("morale", 0)), "melee: el objetivo pierde miembros (%d) y moral (%d -> %d)" % [200 - int(def_u.get("members", 200)), int(def_before.get("morale", 0)), int(def_u.get("morale", 0))])
	_check(_dist_cells(bm2, atk_u, def_u) <= 0.66, "melee: contacto a %.3f celdas" % _dist_cells(bm2, atk_u, def_u))
	var mhits: Array = _events_of_type(atk_melee.get("events", []), "hit")
	_check(mhits.size() == 1 and str((mhits[0] as Dictionary).get("kind", "")) == "melee" and str((mhits[0] as Dictionary).get("dir", "")) == "front", "evento hit melee dir=front")
	# --- ranged: ballesteros atacan a 2.0 celdas (volley + hit); melee a 2.0 no alcanza
	var f3: Dictionary = _start_battle(10003, ["crossbowmen", "militia_spearman"], ["militia_spearman"])
	_place(0, 0, 0, 0.0, 0.0)
	_place(1, 0, 2, 0.0, 0.0)
	_place(2, 2, 0, 0.0, 0.0)
	var br: Dictionary = _battle()
	var d_rng: float = _dist_cells(br, _u(br, 0), _u(br, 2))
	_check_approx(d_rng, 2.0, 0.01, "distancia ballesteros->objetivo = 2.0 celdas")
	var bad_r: Dictionary = mil.tactical_command(1, "attack", 2)
	_check(not bool(bad_r.get("ok", true)) and str(bad_r.get("reason", "")) == "not_in_range", "milicia a 2.83 celdas: ataque rechazado (not_in_range)")
	var rng_r: Dictionary = mil.tactical_command(0, "attack", 2)
	var br2: Dictionary = _battle()
	var shooter: Dictionary = _u(br2, 0)
	var target_r: Dictionary = _u(br2, 2)
	var rng_evs: Array = rng_r.get("events", [])
	var volleys: Array = _events_of_type(rng_evs, "volley")
	var r_hits: Array = _events_of_type(rng_evs, "hit")
	_check(bool(rng_r.get("ok", false)) and volleys.size() == 1 and r_hits.size() == 1, "ranged: 1 'volley' + 1 'hit' a 2.0 celdas (alcance 2.0)")
	_check(not r_hits.is_empty() and str((r_hits[0] as Dictionary).get("kind", "")) == "ranged" and float((r_hits[0] as Dictionary).get("t", 0.0)) >= 0.6, "hit kind='ranged' tras el vuelo (t=%.2f >= 0.6 s)" % float((r_hits[0] as Dictionary).get("t", 0.0)))
	_check(int(target_r.get("members", 200)) < 200 and _approx(float(shooter.get("x", 0.0)), 0.125, 0.001), "la volada baja miembros (%d) sin mover al tirador (x=0.125)" % (200 - int(target_r.get("members", 200))))
	_check(not volleys.is_empty() and float((volleys[0] as Dictionary).get("travel", 0.0)) > 0.0 and (volleys[0] as Dictionary).has("from") and (volleys[0] as Dictionary).has("to"), "evento volley con from/to/travel para la estela/VFX")
	_ready_unit(0)
	_place(2, 3, 0, 0.0, 0.0)
	var far_r: Dictionary = mil.tactical_command(0, "attack", 2)
	_check(not bool(far_r.get("ok", true)) and str(far_r.get("reason", "")) == "not_in_range", "ballesteros a 3.0 celdas: not_in_range (fuera de alcance 2.0)")
	# --- rout/moral: un golpe con moral baja rompe la línea; si está en contacto, la huida falla y sigue combatiendo
	var f4: Dictionary = _start_battle(10004, ["teutonic_knights"], ["militia_spearman"])
	_place(0, 2, 1, 0.0, 0.0)
	_place(1, 3, 1, 0.0, 0.0)
	var b4r: Dictionary = _battle()
	_set_morale(1, 32)
	var hit_r: Dictionary = mil.tactical_command(0, "attack", 1)
	var b_rout: Dictionary = _battle()
	var u_rout: Dictionary = _u(b_rout, 1)
	var rout_evs: Array = _events_of_type(hit_r.get("events", []), "rout")
	_check(bool(hit_r.get("ok", false)) and bool(u_rout.get("routed", false)) and bool(u_rout.get("retreating", false)) and bool(u_rout.get("alive", true)), "rout: moral <= 30 rompe la línea (routed=true, retreating=true, vivo)")
	_check(rout_evs.size() == 1 and int((rout_evs[0] as Dictionary).get("unit", -1)) == 1 and int((rout_evs[0] as Dictionary).get("morale", 99)) <= 30, "evento 'rout' con unidad y moral <= 30")
	_check(int(u_rout.get("morale", 99)) <= 30 and int((u_rout.get("last_hit", {}) as Dictionary).get("morale_after", 99)) == int(u_rout.get("morale", -1)), "moral del objetivo = %d y last_hit.morale_after coherente" % int(u_rout.get("morale", 0)))
	var et_r: Dictionary = mil.tactical_end_turn()
	var b_rout2: Dictionary = _battle()
	var rout_fail_evs: Array = []
	if not b_rout2.is_empty():
		rout_fail_evs = _events_of_type(et_r.get("events", []), "retreat_failed")
	else:
		rout_fail_evs = _events_of_type(mil.get_last_battle().get("events", []), "retreat_failed")
	_check(bool(et_r.get("ok", false)) and mil.has_active_battle(), "rout en contacto: la fase de retirada no escapa; la batalla sigue")
	var u_rout2: Dictionary = _u(_battle(), 1)
	_check(not bool(u_rout2.get("routed", true)) and not bool(u_rout2.get("retreating", true)) and bool(u_rout2.get("retreat_failed", false)) and bool(u_rout2.get("retreated", true)) == false, "rout alcanzado: retreat_failed=true, routed/retreating=false, no ha salido del campo")
	_check(rout_fail_evs.size() == 1 and str((rout_fail_evs[0] as Dictionary).get("reason", "")) == "caught", "evento retreat_failed reason=caught para el rout alcanzado")
	var hit_r2: Dictionary = mil.tactical_command(0, "attack", 1)
	_check(bool(hit_r2.get("ok", false)), "el batallón roto y alcanzado sigue combatiendo (recibe otro ataque en la ronda 2)")
	_metrics["groups"]["c7"] = {"block_x": float(u1.get("x", 0.0)), "contact_gap": gap2, "flank_lat": lat_y, "melee_hit_members_lost": 200 - int(def_u.get("members", 200)), "routed_morale": int(u_rout.get("morale", 0))}


func _approx(a: float, b: float, tol: float) -> bool:
	return absf(a - b) <= tol


# ---------------------------------------------------------------------------
# C8 — victoria N1: victory_trigger / victory_event
# ---------------------------------------------------------------------------

func _test_n1_victory_trigger() -> void:
	_begin("C8 · N1: victory_trigger/result y evento de victoria (trompeta) + derrota")
	var f: Dictionary = _start_battle(11001, ["teutonic_knights", "teutonic_knights", "teutonic_knights", "men_at_arms"], [])
	var res: Dictionary = f.get("res", {})
	var rep: Dictionary = res.get("result", {})
	_check(bool(res.get("ok", false)) and not bool(res.get("pending", true)) and str(res.get("battle_type", "")) == "N1", "ataque sin ejército defensor -> N1 resuelto al instante")
	_check(str(rep.get("type", "")) == "N1" and bool(rep.get("attacker_won", false)) and str(rep.get("winner", "")) == "france", "N1: gana Francia")
	_check(bool(rep.get("player_involved", false)) and bool(rep.get("player_won", false)) and str(rep.get("result", "")) == "victory", "informe: player_involved=true, player_won=true, result=victory")
	_check(bool(rep.get("victory_trigger", false)) and str((rep.get("victory_event", {}) as Dictionary).get("kind", "")) == "victory" and str((rep.get("victory_event", {}) as Dictionary).get("battle_type", "")) == "N1", "victory_trigger=true y victory_event{kind=victory, battle_type=N1}")
	var vev_rep: Array = _events_of_type(rep.get("events", []), "victory")
	_check(vev_rep.size() == 1 and str((vev_rep[0] as Dictionary).get("faction", "")) == "france", "informe con evento 'victory' de Francia")
	var lb: Dictionary = mil.get_last_battle()
	_check(str(lb.get("id", "")) == str(rep.get("id", "")) and bool(lb.get("victory_trigger", false)) and str(lb.get("result", "")) == "victory", "get_last_battle() conserva victory_trigger=true y result=victory")
	var vev: Dictionary = mil.get_victory_event()
	_check(not vev.is_empty() and str(vev.get("kind", "")) == "victory" and str(vev.get("faction", "")) == "france" and str(vev.get("battle_type", "")) == "N1" and str(vev.get("battle_id", "")) == str(rep.get("id", "")) and int(vev.get("seq", 0)) >= 1, "get_victory_event(): kind=victory, faction=france, battle_type=N1, battle_id y seq")
	_check(str(vev.get("region_id", "")) == "region_inglaterra_sur" and int(vev.get("year", 0)) == 1337 and int(vev.get("quarter", 0)) == 1, "victory_event con región/año/trimestre")
	_check(int(state.military.get("victory_seq", 0)) >= 1, "military.victory_seq incrementado (persistido)")
	mil.acknowledge_victory_event()
	_check(mil.get_victory_event().is_empty(), "acknowledge_victory_event() consume el evento (vacío)")
	mil.acknowledge_battle()
	_check(mil.get_last_battle().is_empty(), "acknowledge_battle() limpia last_battle")
	# --- derrota N1: no dispara trompeta
	_reset(11002)
	mil.spawn_army("france", "region_normandia", ["militia_spearman"])
	mil.spawn_garrison("england", "region_inglaterra_sur", ["teutonic_knights", "teutonic_knights", "teutonic_knights", "teutonic_knights", "teutonic_knights", "teutonic_knights"])
	var res2: Dictionary = mil.attack_region("france", "region_inglaterra_sur", ["army_1"])
	var rep2: Dictionary = res2.get("result", {})
	_check(bool(res2.get("ok", false)) and str(res2.get("battle_type", "")) == "N1" and not bool(rep2.get("attacker_won", true)), "N1 con guarnición fuerte: Francia pierde")
	_check(bool(rep2.get("player_involved", false)) and not bool(rep2.get("player_won", true)) and str(rep2.get("result", "")) == "defeat" and not bool(rep2.get("victory_trigger", true)), "derrota: result=defeat, victory_trigger=false")
	_check(not rep2.has("victory_event") and mil.get_victory_event().is_empty() and not bool(mil.get_last_battle().get("victory_trigger", true)), "derrota: sin victory_event ni victory_trigger (no suena la trompeta)")
	_check(_events_of_type(rep2.get("events", []), "victory").is_empty(), "derrota: sin evento 'victory'")
	# --- N2 tampoco dispara (solo N1 por config)
	var vict_cfg: Dictionary = (_read_json(MILITARY_PATH).get("battle", {}) as Dictionary).get("victory_trigger", {})
	_check((vict_cfg.get("types", []) as Array) == ["N1"] and str(vict_cfg.get("event", "")) == "victory", "config battle.victory_trigger: types=[N1], event=victory")
	_metrics["groups"]["c8"] = {"victory_event": vev, "result_win": str(rep.get("result", "")), "result_loss": str(rep2.get("result", ""))}


# ---------------------------------------------------------------------------
# C9 — persistencia: guardar/cargar a mitad de batalla N3 R6
# ---------------------------------------------------------------------------

func _test_persistence_roundtrip() -> void:
	_begin("C9 · Save/load a mitad de batalla N3 (estado 2.5D completo) y continuación determinista")
	save.clear_all_saves()
	var f: Dictionary = _start_battle(12001, ["militia_spearman", "crossbowmen"], ["militia_spearman", "crossbowmen"])
	var b: Dictionary = _battle()
	_check(b.has("events") and b.has("nav") and b.has("side_generals") and b.has("grid") and int(b.get("version", 0)) == 6, "batalla R6 con estado completo (events, nav, generales, grid)")
	mil.tactical_command(0, "advance")
	mil.tactical_end_turn()
	mil.tactical_move_to(0, 0.60, 0.72)
	var saved_battle: Dictionary = _battle()
	var saved_hash: String = state.canonical_hash()
	var saved_rng: int = state.rng_position
	_check(bool(save.save_game("r6_core_mid")), "guardar partida con batalla N3 R6 a mitad")
	var auto_a: Dictionary = mil.tactical_auto_resolve()
	var rep_a: Dictionary = auto_a.get("result", {})
	var hash_a: String = state.canonical_hash()
	var rng_a: int = state.rng_position
	_check(bool(auto_a.get("finished", false)), "auto-resolver desde el guardado termina la batalla")
	_check(bool(save.load_game("r6_core_mid")), "cargar el guardado a mitad de batalla")
	var loaded: Dictionary = _battle()
	_check(mil.has_active_battle(), "tras cargar, la batalla sigue activa")
	_check(_equal(saved_battle, loaded), "estado de la batalla cargada idéntico al guardado (x,y,members,events,nav,generales,grid,historial)")
	_check(str((loaded.get("side_generals", {}) as Dictionary).get("attacker", {}).get("character_id", "")) == str((saved_battle.get("side_generals", {}) as Dictionary).get("attacker", {}).get("character_id", "")), "generales restaurados tras cargar")
	_check_eq(state.canonical_hash(), saved_hash, "hash canónico idéntico al guardar")
	_check_eq(state.rng_position, saved_rng, "rng_position restaurado exacto")
	var auto_b: Dictionary = mil.tactical_auto_resolve()
	var rep_b: Dictionary = auto_b.get("result", {})
	_check(str(rep_b.get("winner", "")) == str(rep_a.get("winner", "")) and int(rep_b.get("attacker_losses", -1)) == int(rep_a.get("attacker_losses", -2)) and int(rep_b.get("defender_losses", -1)) == int(rep_a.get("defender_losses", -2)) and int(rep_b.get("round_count", -1)) == int(rep_a.get("round_count", -2)), "cargar y continuar reproduce el mismo resultado (ganador, bajas, rondas)")
	_check_eq(state.rng_position, rng_a, "rng_position final idéntico")
	_check_eq(state.canonical_hash(), hash_a, "hash final idéntico: cargar y continuar = no cargar")
	save.delete_save("r6_core_mid")
	save.delete_save("autosave")
	_metrics["groups"]["c9"] = {"winner": str(rep_a.get("winner", "")), "losses": [int(rep_a.get("attacker_losses", 0)), int(rep_a.get("defender_losses", 0))], "rounds": int(rep_a.get("round_count", 0)), "rng_pos": rng_a}


# ---------------------------------------------------------------------------
# C10 — determinismo del motor táctico
# ---------------------------------------------------------------------------

func _auto_fixture(seed_value: int) -> Dictionary:
	var f: Dictionary = _start_battle(seed_value, ["men_at_arms", "crossbowmen", "militia_spearman"], ["militia_spearman", "longbowman", "teutonic_knights"])
	var auto: Dictionary = mil.tactical_auto_resolve()
	var rep: Dictionary = auto.get("result", {})
	if rep.is_empty():
		rep = mil.get_last_battle()
	return rep


func _test_determinism() -> void:
	_begin("C10 · Determinismo: misma semilla + mismas órdenes -> misma batalla (eventos, bajas, rondas)")
	var a: Dictionary = _auto_fixture(13001)
	var b: Dictionary = _auto_fixture(13001)
	_check(str(a.get("winner", "")) != "" and str(a.get("winner", "")) == str(b.get("winner", "")), "misma semilla -> mismo ganador (%s)" % str(a.get("winner", "")))
	_check(int(a.get("attacker_losses", -1)) == int(b.get("attacker_losses", -2)) and int(a.get("defender_losses", -1)) == int(b.get("defender_losses", -2)), "mismas bajas (atacante %d/%d, defensor %d/%d)" % [int(a.get("attacker_losses", 0)), int(b.get("attacker_losses", 0)), int(a.get("defender_losses", 0)), int(b.get("defender_losses", 0))])
	_check(int(a.get("round_count", -1)) == int(b.get("round_count", -2)), "mismo número de rondas (%d)" % int(a.get("round_count", 0)))
	var ev_a: String = JSON.stringify(a.get("events", []))
	var ev_b: String = JSON.stringify(b.get("events", []))
	_check(ev_a == ev_b and ev_a.length() > 100, "mismos eventos estructurados (%d eventos, %d chars)" % [(a.get("events", []) as Array).size(), ev_a.length()])
	_check(int(a.get("attacker_start_members", 0)) == 600 and int(a.get("defender_start_members", 0)) == 600, "miembros iniciales = 3 batallones × 200 por bando")
	_check(int(a.get("attacker_remaining_members", 0)) + int(a.get("attacker_members_lost", 0)) == int(a.get("attacker_start_members", -1)), "informe: miembros atacantes restantes + perdidos = iniciales")
	_check(int(a.get("defender_remaining_members", 0)) + int(a.get("defender_members_lost", 0)) == int(a.get("defender_start_members", -1)), "informe: miembros defensores restantes + perdidos = iniciales")
	_check(int(a.get("attacker_losses", 0)) + int(a.get("defender_losses", 0)) > 0 and ["france", "england"].has(str(a.get("winner", ""))), "la batalla produce bajas reales y un ganador válido")
	_metrics["groups"]["c10"] = {"winner": str(a.get("winner", "")), "attacker_losses": int(a.get("attacker_losses", 0)), "defender_losses": int(a.get("defender_losses", 0)), "rounds": int(a.get("round_count", 0)), "events": (a.get("events", []) as Array).size(), "attacker_members_lost": int(a.get("attacker_members_lost", 0)), "defender_members_lost": int(a.get("defender_members_lost", 0))}


# ---------------------------------------------------------------------------
# C11 - contrato de integración R6: UI batalla, audio, retratos y evidencia
# ---------------------------------------------------------------------------

func _test_r6_integration_contract() -> void:
	_begin("C11 · contrato R6: UI 2.5D/VFX, audio de batalla, retratos de corte y evidencias")
	var man: Dictionary = _read_json("res://content/tsb/art/manifest.json")
	_check_eq((man.get("assets", []) as Array).size(), 154, "manifest.assets sigue en 154 (R2 + 140 retratos de corte)")
	var vi_v: Variant = man.get("video_intro", {})
	_check(typeof(vi_v) == TYPE_DICTIONARY and bool((vi_v as Dictionary).get("approved", false)) == true and ((vi_v as Dictionary).get("assets", []) as Array).size() == 12, "manifest.video_intro sigue aprobado (12 assets)")
	_check_eq((man.get("transferred", []) as Array).size(), 264, "manifest.transferred sigue en 264")
	var ba_v: Variant = man.get("battle_audio", {})
	var ba_assets: Array = []
	if typeof(ba_v) == TYPE_DICTIONARY:
		ba_assets = (ba_v as Dictionary).get("assets", []) if typeof((ba_v as Dictionary).get("assets", [])) == TYPE_ARRAY else []
	var audio_ok: bool = ba_assets.size() == 8 and typeof(ba_v) == TYPE_DICTIONARY and bool((ba_v as Dictionary).get("approved", true)) == false
	if audio_ok:
		for av in ba_assets:
			if typeof(av) == TYPE_DICTIONARY:
				var a: Dictionary = av
				if str(a.get("kind", "")) != "battle_sfx" or bool(a.get("approved", true)) or not FileAccess.file_exists("res://content/tsb/art/" + str(a.get("path", ""))):
					audio_ok = false
	_check(audio_ok, "manifest.battle_audio: 8 SFX battle_sfx, archivos reales, approved:false pendiente de preview")
	var audio_log: String = FileAccess.get_file_as_string("res://docs/qa/evidence/r6/audio_test.log") if FileAccess.file_exists("res://docs/qa/evidence/r6/audio_test.log") else ""
	_check(audio_log.contains("R6_AUDIO_HARNESS_OK") and audio_log.contains("FAIL=0"), "audio: harness R6 verde (181/0)")
	var cp_src: String = FileAccess.get_file_as_string("res://ui/court_portrait_map.gd") if FileAccess.file_exists("res://ui/court_portrait_map.gd") else ""
	var cp_data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://content/tsb/data/court_portraits.json")) if FileAccess.file_exists("res://content/tsb/data/court_portraits.json") else null
	_check(cp_src != "" and typeof(cp_data) == TYPE_DICTIONARY, "retratos: helper y mapeo en datos court_portraits.json existen")
	var portraits_wired: bool = true
	for sp in ["res://ui/screens/family_screen.gd", "res://ui/screens/governors_screen.gd", "res://ui/screens/diplomacy_screen.gd", "res://ui/screens/army_screen.gd"]:
		var src: String = FileAccess.get_file_as_string(sp) if FileAccess.file_exists(sp) else ""
		if not (src.contains("CourtPortraitMap") or src.contains("court_portrait_map")):
			portraits_wired = false
	_check(portraits_wired, "retratos de corte cableados en family/governors/diplomacy/army")
	var p_log: String = FileAccess.get_file_as_string("res://docs/qa/evidence/r6/portraits_headless_test.log") if FileAccess.file_exists("res://docs/qa/evidence/r6/portraits_headless_test.log") else ""
	var p_ui_log: String = FileAccess.get_file_as_string("res://docs/qa/evidence/r6/portraits_ui_smoke.log") if FileAccess.file_exists("res://docs/qa/evidence/r6/portraits_ui_smoke.log") else ""
	_check(p_log.contains("FAIL=0") and p_ui_log.contains("FAIL=0"), "retratos: harness (121/0) y UI smoke (161/0) verdes")
	var bs: String = FileAccess.get_file_as_string("res://ui/screens/battle_screen.gd")
	_check(bs.contains("r6_battle_field") and bs.contains("r6_battle_audio") and bs.contains("BattleSmokeOverlay"), "battle_screen integra campo 2.5D R6, audio R6 y humo R5")
	var ui_log: String = FileAccess.get_file_as_string("res://docs/qa/evidence/r6/r6_battle_ui_test.log") if FileAccess.file_exists("res://docs/qa/evidence/r6/r6_battle_ui_test.log") else ""
	_check(ui_log.contains("GK2F_R6_BATTLE_UI_OK") and ui_log.contains("FAIL=0"), "UI batalla: QA GUI verde con 11 capturas")
	var met_v: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://docs/qa/evidence/r6/r6_battle_ui_metrics.json")) if FileAccess.file_exists("res://docs/qa/evidence/r6/r6_battle_ui_metrics.json") else null
	var fps_ok: bool = false
	if typeof(met_v) == TYPE_DICTIONARY:
		var m: Dictionary = met_v
		var mm: Variant = m.get("metrics", {})
		var f: Dictionary = (mm as Dictionary).get("fps", {}) if typeof(mm) == TYPE_DICTIONARY and typeof((mm as Dictionary).get("fps", {})) == TYPE_DICTIONARY else {}
		var d_all: float = float(f.get("drop_all_pct", 99.0))
		var d_vfx: float = float(f.get("drop_vfx_pct", 99.0))
		var caps: Variant = m.get("captures", [])
		fps_ok = d_all <= 10.0 and d_vfx <= 10.0 and typeof(caps) == TYPE_ARRAY and (caps as Array).size() >= 11
	_check(fps_ok, "VFX: caída FPS <10 % (VFX y VFX+humo) y >=11 capturas")
