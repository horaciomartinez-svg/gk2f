extends Control
## R6 — Campo de batalla 2.5D estilo GK2.
##
## Dibuja el campo en perspectiva suave (filas lejanas más estrechas), pinta los
## tiles existentes (río/puente/villa/colina/...), y sobre ellos los batallones:
## un líder + hasta 10 miembros en formación cohesiva con offset propio, sprites
## animados del pack (marcha/idle/ataque/impacto/muerte), espejado horizontal y
## profundidad por Y (los batallones más cercanos se dibujan encima).
##
## El estado táctico se LEE de `Military.get_battle()` con tolerancia:
##   - posición: `x`/`y` normalizados 0..1, o `pos`, o `col`/`row` de la malla 4×3.
##   - miembros: `members` (0..200) o, si falta, derivado de `hp`/`hp_max` × 200.
##   - estado/anim: `anim`/`state` opcionales; si faltan se deduce de `acted`,
##     `in_melee`/`engaged`, `retreated`/`routed`, `alive` y del desplazamiento.
##   - eventos: si el estado expone `events`/`last_events` con type impact/volley/
##     melee/charge/retreat, se consumen; si no, los impactos se detectan por
##     diferencia de `members`/`hp` entre dos lecturas consecutivas.
##
## VFX nativos (todo desactivable con `set_effects_enabled(false)`):
##   - polvo bajo caballería (denso) / infantería-arqueros (poco),
##   - estela de volea 0.5–0.8 s,
##   - ráfaga de impacto sincronizada con número de vivos y SFX,
##   - screenshake 2–4 px / 0.15 s solo al entrar en contacto una carga,
##   - flash de acero (1 frame lógico, ~0.12 s de ventana para poderlo leer) al
##     entrar en melee.
## Los avisos de sonido salen por la señal `cue(kind, data)`; el número de vivos
## se actualiza en el mismo instante que la ráfaga y el aviso.

signal unit_pressed(idx: int)
signal background_clicked(norm_pos: Vector2)
signal cue(kind: String, data: Dictionary)

const SmokeScript := preload("res://ui/r5_battle_smoke.gd")

const BATTALION_SIZE := 200
const MAX_FOLLOWERS := 10
const FAR_WIDTH := 0.93
const NEAR_WIDTH := 1.0
const UNIT_Y_FAR := 0.18
const UNIT_Y_NEAR := 0.94
const MEMBER_FONT_SIZE := 34
const MEMBER_MIN_FONT_SIZE := 28
const MEMBER_TICK_TIME := 0.30
const IMPACT_ANIM_TIME := 0.30
const MELEE_FLASH_TIME := 0.12
const SHAKE_TIME := 0.15
const SHAKE_MIN_PX := 2.4
const SHAKE_MAX_PX := 4.0
const RETREAT_FADE_TIME := 0.60
const DUST_MAX := 340
const SPARK_MAX := 220
const DEATH_ANIM_TIME := 0.62
const DEFAULT_TEXTURE_SIZE := Vector2(64, 64)
const DUST_TEXTURE_SIZE := 64

# Slots de los seguidores respecto al ancla del batallón (px con unit_scale=1).
# Los dos primeros son los más centrados para que, al reducir miembros, quede
# una formación compacta y no un hueco.
const FOLLOWER_SLOTS: Array = [
	Vector2(-19, -24), Vector2(19, -24), Vector2(0, -29),
	Vector2(-38, -21), Vector2(38, -21),
	Vector2(-12, -5), Vector2(12, -5), Vector2(-32, -1), Vector2(32, -1), Vector2(0, 1),
]

const COLOR_ATTACKER_NUM := Color("#fff0c8")
const COLOR_DEFENDER_NUM := Color("#ffd3c6")
const COLOR_NUM_HIT := Color("#ff7a55")
const COLOR_NUM_DEAD := Color("#b9c2c8")

var effects_enabled: bool = true
var smoke_enabled: bool = true
var demo_mode: bool = false
var command_side: String = "attacker"
var time_scale: float = 1.0

var _mil: Node = null
var _units: Dictionary = {}          # idx -> runtime dict
var _unit_order: Array = []          # idx estables en orden de batalla
var _tiles: Array = []
var _tile_sig: String = ""
var _cols: int = 4
var _rows: int = 3
var _unit_xy_grid_space: bool = false
var _has_unit_xy: bool = false
var _coord_space: Vector2 = Vector2.ZERO
var _unit_count: int = 0
var _stage: Rect2 = Rect2()
var _stage_size: Vector2 = Vector2.ZERO
var _unit_scale: float = 1.0
var _selected_idx: int = -1
var _battle_seen: bool = false

var _smoke: Control = null
var _legacy_tiles: Control = null
var _tile_hints: Dictionary = {}     # "c,r" -> Label
var _hide_labels: bool = false

var _particles: Array = []
var _volleys: Array = []
var _flashes: Array = []
var _scheduled: Array = []           # {at, pos, unit_idx, kind}
var _shake_t: float = 0.0
var _shake_amp: float = 3.0
var _shake_off: Vector2 = Vector2.ZERO
var _melee_flash_active: bool = false
var _last_melee_flash_time: float = -100.0
var _last_impact_time: float = -100.0
var _time: float = 0.0

var _dust_tex: Texture2D = null
var _anim_cache: Dictionary = {}     # unit_id -> {frames, anim, fps...}
var _unit_defs: Dictionary = {}      # unit_id -> def
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _next_demo_effect: float = 0.5
var _demo_count: int = 0
var _hover_idx: int = -1
var _last_event_seq: int = 0
var _events_mode: bool = false
var _rules: Dictionary = {"melee_reach": 1.45, "ranged_reach": 2.0, "contact_gap": 0.62, "block_range": 1.15, "block_half_width": 0.75, "catch": 0.75, "pursuit": 1.75}
var _melee_cue_pairs: Dictionary = {}
var _debug_hold: Dictionary = {}     # QA: idx -> members forzados (simular impactos sin núcleo R6)

var _stats: Dictionary = {
	"dust_emitted": 0,
	"impact_bursts": 0,
	"volleys": 0,
	"melee_flashes": 0,
	"shakes": 0,
	"member_drops": 0,
	"impacts_on_death": 0,
	"max_particles": 0,
	"events_consumed": 0,
}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	set_process(true)
	_mil = get_node_or_null("/root/Military")
	_rng.seed = 0x5EED7337
	if _mil != null and _mil.has_method("get_tactical_rules"):
		var rv: Variant = _mil.call("get_tactical_rules")
		if typeof(rv) == TYPE_DICTIONARY:
			for rk in (rv as Dictionary).keys():
				_rules[rk] = (rv as Dictionary)[rk]
	_dust_tex = _make_dust_texture()
	_smoke = SmokeScript.new()
	_smoke.name = "BattleSmokeOverlay"
	add_child(_smoke)
	_legacy_tiles = Control.new()
	_legacy_tiles.name = "BattleLegacyTiles"
	_legacy_tiles.visible = false
	_legacy_tiles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_legacy_tiles)
	resized.connect(_mark_stage_dirty)
	_mark_stage_dirty()


func _mark_stage_dirty() -> void:
	_stage_size = Vector2.ZERO


# ---------------------------------------------------------------------------
# API pública
# ---------------------------------------------------------------------------

## Actualiza el campo con una lectura de `Military.get_battle()`. Barato: se
## llama cada frame desde la pantalla táctica.
func set_battle(battle: Dictionary) -> void:
	if battle.is_empty():
		return
	var first_read: bool = not _battle_seen
	_battle_seen = true
	_events_mode = battle.has("event_seq") or battle.has("events") or battle.has("event_log")
	_cols = maxi(1, int(battle.get("cols", _cols)))
	_rows = maxi(1, int(battle.get("rows", _rows)))
	_detect_coord_space(battle)
	_sync_tiles(battle.get("tiles", []) if typeof(battle.get("tiles", [])) == TYPE_ARRAY else [])
	var units: Array = battle.get("units", []) if typeof(battle.get("units", [])) == TYPE_ARRAY else []
	# 1) Pre-paso: detectar quién atacó en esta lectura (para atribuir SFX/VFX).
	var attacked_now: Dictionary = {}
	var seen: Dictionary = {}
	for i in range(units.size()):
		if typeof(units[i]) != TYPE_DICTIONARY:
			continue
		var u: Dictionary = units[i]
		var idx: int = _unit_idx(u, i)
		seen[idx] = true
		var e: Dictionary = _units.get(idx, {})
		var state_now: String = _state_string(u)
		var now_attack: bool = _state_is_attack(state_now) or bool(u.get("attacking", false)) or (bool(u.get("acted", false)) and not bool(e.get("acted_prev", false)))
		attacked_now[idx] = now_attack and not _state_is_attack(str(e.get("state_prev", "")))
	# 2) Aplicar estado.
	for i in range(units.size()):
		if typeof(units[i]) != TYPE_DICTIONARY:
			continue
		var u: Dictionary = units[i]
		var idx: int = _unit_idx(u, i)
		var e2: Dictionary = _units.get(idx, {})
		if e2.is_empty():
			e2 = _create_unit(idx, u, i)
		_apply_unit_state(e2, u, attacked_now)
	# 3) Unidades que desaparecen de la lista: se consideran fuera del campo.
	for idx3 in _units.keys():
		if not seen.has(idx3):
			var e3: Dictionary = _units[idx3]
			if not bool(e3.get("gone", false)):
				_on_unit_left(e3)
			e3["gone"] = true
			e3["target_alpha"] = 0.0
	# 4) Eventos nuevos del núcleo (después de tener las unidades creadas).
	if first_read:
		# Al entrar a una batalla ya en curso no se reproducen eventos antiguos.
		var mx: int = int(battle.get("event_seq", 0))
		if typeof(battle.get("events", null)) == TYPE_ARRAY:
			for dv in (battle.get("events", []) as Array):
				if typeof(dv) == TYPE_DICTIONARY:
					mx = maxi(mx, int((dv as Dictionary).get("seq", 0)))
		_last_event_seq = mx
	else:
		_consume_core_events(battle)
	_unit_count = seen.size()
	queue_redraw()


func set_selected(idx: int) -> void:
	if _selected_idx == idx:
		return
	_selected_idx = idx
	queue_redraw()


func set_effects_enabled(value: bool) -> void:
	effects_enabled = value
	if not value:
		_particles.clear()
		_volleys.clear()
		_flashes.clear()
		_scheduled.clear()
		_shake_t = 0.0
		_shake_off = Vector2.ZERO
		_melee_flash_active = false
	queue_redraw()


func is_effects_enabled() -> bool:
	return effects_enabled


func set_smoke_enabled(value: bool) -> void:
	smoke_enabled = value
	if _smoke != null and _smoke.has_method("set_enabled"):
		_smoke.call("set_enabled", value)


func is_smoke_enabled() -> bool:
	return smoke_enabled


func set_demo_mode(value: bool) -> void:
	demo_mode = value
	_next_demo_effect = _time + 0.35
	if not value:
		_particles.clear()
		_volleys.clear()
		_flashes.clear()
		_scheduled.clear()
	queue_redraw()


## QA: escala el tiempo propio del campo (VFX, animaciones, trayectorias) para
## poder capturar flashes de 0.12 s sin depender de la tasa de frames.
func set_time_scale(value: float) -> void:
	time_scale = clampf(value, 0.05, 4.0)


func get_time_scale() -> float:
	return time_scale


func get_smoke_overlay() -> Control:
	return _smoke


func get_tile_count() -> int:
	return _tiles.size()


func get_unit_count() -> int:
	return _units.size()


func get_display_members(idx: int) -> int:
	if _units.has(idx):
		return int((_units[idx] as Dictionary).get("members", 0))
	return 0


func get_members_label(idx: int) -> Label:
	if _units.has(idx):
		return (_units[idx] as Dictionary).get("label", null) as Label
	return null


func get_unit_visual_rect(idx: int) -> Rect2:
	if not _units.has(idx):
		return Rect2()
	var e: Dictionary = _units[idx]
	if bool(e.get("gone", false)) or float(e.get("alpha", 1.0)) < 0.08:
		return Rect2()
	var s: float = float(e.get("unit_scale", 1.0)) * _depth(e)
	var p: Vector2 = get_unit_screen_position(idx)
	var half_w: float = 78.0 * s
	return Rect2(p.x - half_w, p.y - 116.0 * s, half_w * 2.0, 132.0 * s)


func get_unit_screen_position(idx: int) -> Vector2:
	if not _units.has(idx):
		return Vector2.ZERO
	var e: Dictionary = _units[idx]
	return _project_unit(float(e.get("x", 0.5)), float(e.get("y", 0.5))) + _shake_off


func get_unit_anchor_norm(idx: int) -> Vector2:
	if _units.has(idx):
		var e: Dictionary = _units[idx]
		return Vector2(float(e.get("x", 0.5)), float(e.get("y", 0.5)))
	return Vector2.ZERO


func is_unit_moving(idx: int) -> bool:
	if not _units.has(idx):
		return false
	var e: Dictionary = _units[idx]
	if bool(e.get("gone", false)) or not bool(e.get("alive", true)):
		return false
	return float(e.get("move_speed", 0.0)) > 0.018


func get_unit_kind(idx: int) -> String:
	if _units.has(idx):
		return str((_units[idx] as Dictionary).get("kind", "infantry"))
	return "infantry"


func get_unit_side(idx: int) -> String:
	if _units.has(idx):
		return str((_units[idx] as Dictionary).get("side", "attacker"))
	return "attacker"


func is_unit_retreated(idx: int) -> bool:
	if _units.has(idx):
		return bool((_units[idx] as Dictionary).get("retreated", false))
	return false


func is_unit_alive(idx: int) -> bool:
	if _units.has(idx):
		var e: Dictionary = _units[idx]
		return bool(e.get("alive", true)) and not bool(e.get("gone", false))
	return false


func get_sprite_frame_index(idx: int) -> int:
	if not _units.has(idx):
		return -1
	var e: Dictionary = _units[idx]
	var anim: Dictionary = e.get("anim_data", {})
	var frame_idx: int = int(e.get("frame_index", 0))
	var frames: Array = anim.get("frames", []) if typeof(anim.get("frames", [])) == TYPE_ARRAY else []
	if frames.is_empty():
		return -1
	return clampi(frame_idx, 0, frames.size() - 1)


## Índice de la unidad en el array de la batalla (para botones/roster).
func get_unit_index_list() -> Array:
	return _unit_order.duplicate()


func is_melee_flash_active() -> bool:
	return _melee_flash_active


func get_last_melee_flash_time() -> float:
	return _last_melee_flash_time


func get_last_impact_time() -> float:
	return _last_impact_time


func get_active_effect_count() -> int:
	return _particles.size() + _volleys.size() + _flashes.size()


func get_stats() -> Dictionary:
	var out: Dictionary = _stats.duplicate()
	out["particles"] = _particles.size()
	out["volleys_active"] = _volleys.size()
	out["flashes_active"] = _flashes.size()
	out["shake_off"] = _shake_off
	out["demo_mode"] = demo_mode
	out["effects_enabled"] = effects_enabled
	return out


## Dispara manualmente una ráfaga de volea+impacto para benchmark/capturas.
func trigger_demo_effect() -> void:
	if _unit_order.size() < 2:
		return
	var atk: Dictionary = {}
	var dfd: Dictionary = {}
	for idx_v in _unit_order:
		var e: Dictionary = _units[idx_v]
		if bool(e.get("gone", false)):
			continue
		if str(e.get("side", "")) == "attacker" and atk.is_empty():
			atk = e
		elif str(e.get("side", "")) == "defender" and dfd.is_empty():
			dfd = e
	if atk.is_empty() or dfd.is_empty():
		return
	var from_pos: Vector2 = get_unit_screen_position(int(atk.get("idx", 0)))
	var to_pos: Vector2 = get_unit_screen_position(int(dfd.get("idx", 0)))
	_spawn_volley(from_pos, to_pos, 0.65)
	_scheduled.append({"at": _time + 0.34, "idx": int(dfd.get("idx", 0)), "kind": "impact"})
	_demo_count += 1
	if _demo_count % 4 == 0:
		_scheduled.append({"at": _time + 0.40, "idx": int(dfd.get("idx", 0)), "kind": "melee"})


## Inyecta un evento de impacto (QA): actualiza número/VFX/SFX como un golpe real.
func debug_apply_members_drop(idx: int, new_members: int) -> void:
	if not _units.has(idx):
		return
	var e: Dictionary = _units[idx]
	var before: int = int(e.get("members", BATTALION_SIZE))
	var clamped: int = clampi(new_members, 0, BATTALION_SIZE)
	if clamped >= before:
		return
	e["members"] = clamped
	_refresh_label(e)
	_on_members_lost(e, before - clamped, false, {})


## QA: mantiene un valor de miembros y dispara el impacto como si el núcleo lo
## hubiera reportado (útil para probar número/VFX/SFX antes de que el núcleo R6
## esté en disco). `debug_clear_hold()` devuelve el control al estado real.
func debug_simulate_hit(idx: int, new_members: int) -> void:
	if not _units.has(idx):
		return
	var clamped: int = clampi(new_members, 0, BATTALION_SIZE)
	_debug_hold[idx] = clamped
	debug_apply_members_drop(idx, clamped)
	var e: Dictionary = _units[idx]
	if clamped <= 0:
		e["alive"] = false
		_start_death(e)


func debug_clear_hold() -> void:
	_debug_hold.clear()


# ---------------------------------------------------------------------------
# Creación / actualización de unidades
# ---------------------------------------------------------------------------

func _unit_idx(u: Dictionary, fallback: int) -> int:
	if u.has("idx"):
		return int(u.get("idx", fallback))
	return fallback


func _create_unit(idx: int, u: Dictionary, order: int) -> Dictionary:
	var unit_id: String = str(u.get("unit_id", ""))
	var def: Dictionary = _unit_def(unit_id)
	var side: String = str(u.get("side", "attacker"))
	var anim_data: Dictionary = _anim_for(unit_id)
	var kind: String = _classify(def)
	var slots: Array = []
	for k in range(MAX_FOLLOWERS):
		var base: Vector2 = FOLLOWER_SLOTS[k] if k < FOLLOWER_SLOTS.size() else Vector2.ZERO
		slots.append({
			"off": base + Vector2(_rng.randf_range(-2.6, 2.6), _rng.randf_range(-1.8, 1.8)),
			"phase": _rng.randf_range(0.0, 1.0),
			"face_jit": _rng.randf_range(-0.5, 0.5),
		})
	var label: Label = Label.new()
	label.name = "BattleMembers_%d" % idx
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", MEMBER_FONT_SIZE)
	label.add_theme_constant_override("outline_size", 10)
	label.add_theme_color_override("font_outline_color", Color(0.025, 0.04, 0.055, 0.96))
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.55))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 3)
	label.text = str(BATTALION_SIZE)
	label.size = Vector2(176, 54)
	label.pivot_offset = Vector2(88, 27)
	label.z_index = 8
	add_child(label)

	var button: Button = null
	if side == command_side:
		button = Button.new()
		button.name = "BattleUnit_%d_Button" % idx
		button.flat = true
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.mouse_filter = Control.MOUSE_FILTER_STOP
		var empty: StyleBoxEmpty = StyleBoxEmpty.new()
		for style_name in ["normal", "hover", "pressed", "focus", "disabled"]:
			button.add_theme_stylebox_override(style_name, empty)
		button.pressed.connect(_on_unit_button_pressed.bind(idx))
		button.z_index = 4
		add_child(button)

	var legend: TextureRect = TextureRect.new()
	legend.name = "BattleUnitSprite_%d" % idx
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	legend.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	legend.visible = false
	legend.size = Vector2(64, 64)
	add_child(legend)

	var e: Dictionary = {
		"idx": idx, "order": order, "side": side, "unit_id": unit_id, "kind": kind,
		"anim_data": anim_data,
		"x": 0.5, "y": 0.5, "tx": 0.5, "ty": 0.5, "base_tx": 0.5, "base_ty": 0.5,
		"members": BATTALION_SIZE, "raw_members": BATTALION_SIZE,
		"hp": 1.0, "hp_max": 1.0,
		"alive": true, "was_alive": true, "retreated": false, "was_retreated": false,
		"in_melee": false, "was_melee": false,
		"acted_prev": false, "state_prev": "",
		"anim_name": "idle", "anim_t": _rng.randf_range(0.0, 1.0), "frame_index": 0,
		"impact_t": 0.0, "death_t": 0.0, "death_started": false,
		"face": 1.0 if side == "attacker" else -1.0,
		"tick_t": 0.0, "alpha": 1.0, "target_alpha": 1.0,
		"move_speed": 0.0, "vel": Vector2.ZERO, "has_disp": false,
		"sep": Vector2.ZERO, "raw_tx": 0.5, "raw_ty": 0.5,
		"dust_acc": 0.0, "gone": false, "left": false, "init_done": false,
		"slots": slots, "unit_scale": 1.0, "depth": 1.0,
		"label": label, "button": button, "legend": legend,
		"label_text": str(BATTALION_SIZE), "label_color": COLOR_ATTACKER_NUM if side == "attacker" else COLOR_DEFENDER_NUM,
	}
	_units[idx] = e
	_unit_order.append(idx)
	return e


func _apply_unit_state(e: Dictionary, u: Dictionary, attacked_now: Dictionary) -> void:
	var idx: int = int(e.get("idx", 0))
	# --- posición objetivo
	var raw_pos: Vector2 = _unit_pos(u, e)
	var sep: Vector2 = e.get("sep", Vector2.ZERO)
	var tgt_x: float = clampf(raw_pos.x + sep.x, 0.02, 0.98)
	var tgt_y: float = clampf(raw_pos.y + sep.y, 0.02, 0.98)
	e["raw_tx"] = raw_pos.x
	e["raw_ty"] = raw_pos.y
	e["base_tx"] = tgt_x
	e["base_ty"] = tgt_y
	if not bool(e.get("init_done", false)):
		e["tx"] = tgt_x
		e["ty"] = tgt_y
		e["x"] = tgt_x
		e["y"] = tgt_y
		e["has_disp"] = true
	elif not demo_mode:
		e["tx"] = tgt_x
		e["ty"] = tgt_y
	# --- salud / miembros
	var hp: float = float(u.get("hp", e.get("hp", 0.0)))
	var hp_max: float = float(u.get("hp_max", e.get("hp_max", 1.0)))
	if hp_max <= 0.0:
		hp_max = 1.0
	e["hp"] = hp
	e["hp_max"] = hp_max
	var raw_members: int = _raw_members(u)
	var derived: int = clampi(int(round(hp / hp_max * float(BATTALION_SIZE))), 0, BATTALION_SIZE)
	var members: int = derived
	if raw_members >= 0:
		members = raw_members
	members = clampi(members, 0, BATTALION_SIZE)
	if _debug_hold.has(int(e.get("idx", -1))):
		members = clampi(int(_debug_hold[int(e.get("idx", -1))]), 0, BATTALION_SIZE)
	var alive: bool = bool(u.get("alive", true))
	var retreated_now: bool = bool(u.get("retreated", false)) or bool(u.get("fled", false))
	if retreated_now:
		alive = alive and true
	elif not alive:
		members = 0
	elif members <= 0:
		alive = false
	var prev_members: int = int(e.get("members", BATTALION_SIZE))
	var was_init: bool = bool(e.get("init_done", false))
	var was_retreated: bool = bool(e.get("was_retreated", false))
	var was_alive: bool = bool(e.get("was_alive", true))
	var state_now: String = _state_string(u)
	var melee_now: bool = _unit_in_melee(u, e)
	var routing_now: bool = retreated_now or _state_is_rout(state_now) or bool(u.get("routed", false)) or bool(u.get("retreating", false))

	e["raw_members"] = raw_members
	e["alive"] = alive
	e["retreated"] = retreated_now
	e["routing"] = routing_now
	e["in_melee"] = melee_now
	e["state_prev"] = state_now
	e["acted_prev"] = bool(u.get("acted", false)) or _state_is_attack(state_now)

	# --- transiciones
	if was_init:
		if members < prev_members and not retreated_now and was_alive and not _events_mode:
			# Impacto: número + VFX + SFX en el mismo instante.
			_stats["member_drops"] = int(_stats.get("member_drops", 0)) + 1
			_on_members_lost(e, prev_members - members, not alive, attacked_now)
		if not alive and was_alive:
			_start_death(e)
		if retreated_now and not was_retreated:
			_on_retreat_started(e)
		elif not retreated_now and was_retreated:
			# La unidad vuelve a estar en el campo (no debería ocurrir).
			e["target_alpha"] = 1.0
			e["gone"] = false
	e["members"] = members
	e["was_alive"] = alive
	e["was_retreated"] = retreated_now
	e["init_done"] = true

	# --- orientación / espejado
	var explicit_face: float = _explicit_facing(u)
	if explicit_face != 0.0:
		e["face"] = explicit_face
		e["facing_explicit"] = true
	else:
		e["facing_explicit"] = false

	# --- animación pedida por el estado (o deducida en _process)
	var wanted: String = _wanted_anim(e, u, state_now, melee_now, routing_now)
	e["wanted_anim"] = wanted

	# --- desvanecimiento al salir del campo
	if retreated_now or bool(e.get("gone", false)):
		e["target_alpha"] = 0.0
	else:
		e["target_alpha"] = 1.0
	# --- tooltip / leyenda
	_refresh_label(e, u)


func _refresh_label(e: Dictionary, u: Dictionary = {}) -> void:
	var label: Label = e.get("label", null) as Label
	if label == null:
		return
	var text: String = str(clampi(int(e.get("members", 0)), 0, BATTALION_SIZE))
	if text != str(e.get("label_text", "")):
		e["label_text"] = text
		label.text = text
	var button: Button = e.get("button", null) as Button
	if button != null and not u.is_empty():
		var unit_name: String = _unit_name(str(e.get("unit_id", "")))
		button.tooltip_text = "%s · %s miembros" % [unit_name, text]
	var legend: TextureRect = e.get("legend", null) as TextureRect
	if legend != null and legend.texture == null:
		legend.texture = _frame_texture(e, "idle", 0)


func _raw_members(u: Dictionary) -> int:
	for key in ["members", "alive_members", "member_count", "strength", "troops", "soldiers"]:
		if u.has(key):
			var v: Variant = u.get(key)
			if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
				return clampi(int(round(float(v))), 0, BATTALION_SIZE)
	return -1


func _unit_in_melee(u: Dictionary, e: Dictionary) -> bool:
	if bool(u.get("in_melee", false)) or bool(u.get("engaged", false)) or bool(u.get("melee", false)) or bool(u.get("in_contact", false)):
		return true
	var st: String = _state_string(u)
	if _state_is_attack(st):
		return true
	# Deducción por contacto (solo si el estado trae coordenadas continuas; con
	# la malla 4×3 las celdas adyacentes están a 0.25 y el melee se detecta por
	# el ataque/impacto).
	if _has_unit_xy:
		var my_pos: Vector2 = Vector2(float(e.get("tx", 0.5)), float(e.get("ty", 0.5)))
		var gap: float = float(_rules.get("contact_gap", 0.62)) + 0.12
		for other_v in _units.values():
			var o: Dictionary = other_v
			if int(o.get("idx", -1)) == int(e.get("idx", -2)):
				continue
			if str(o.get("side", "")) == str(e.get("side", "")):
				continue
			if not bool(o.get("alive", true)) or bool(o.get("retreated", false)) or bool(o.get("gone", false)):
				continue
			var op: Vector2 = Vector2(float(o.get("tx", 0.5)), float(o.get("ty", 0.5)))
			var dxc: float = (my_pos.x - op.x) * float(maxi(_cols, 1))
			var dyc: float = (my_pos.y - op.y) * float(maxi(_rows, 1))
			if sqrt(dxc * dxc + dyc * dyc) <= gap:
				return true
	return false


func _wanted_anim(e: Dictionary, u: Dictionary, state_now: String, melee_now: bool, routing_now: bool) -> String:
	if not bool(e.get("alive", true)):
		return "death"
	var explicit: String = _anim_alias(state_now)
	if explicit != "":
		if explicit == "attack" and not melee_now and routing_now:
			return "march"
		return explicit
	if melee_now:
		return "attack"
	if routing_now:
		return "march"
	if bool(u.get("charging", false)):
		return "march"
	return ""


func _anim_alias(state: String) -> String:
	if state == "":
		return ""
	match state:
		"march", "move", "moving", "walk", "advance", "advancing", "charge", "charging", "retreat", "retreating", "rout", "routing", "flee", "fleeing":
			return "march"
		"attack", "attacking", "melee", "combat", "fight", "fighting", "shoot", "shooting", "volley":
			return "attack"
		"impact", "hit", "hurt", "struck", "recoil":
			return "impact"
		"idle", "hold", "holding", "wait", "waiting", "ready":
			return "idle"
		"death", "dead", "die", "dying", "fallen":
			return "death"
	return ""


func _state_string(u: Dictionary) -> String:
	for key in ["state", "anim", "mode", "status", "behavior"]:
		if u.has(key):
			var v: Variant = u.get(key)
			if typeof(v) == TYPE_STRING or typeof(v) == TYPE_STRING_NAME:
				return str(v).to_lower()
	return ""


func _state_is_attack(state: String) -> bool:
	match state:
		"attack", "attacking", "melee", "combat", "fight", "fighting", "shoot", "shooting", "volley":
			return true
	return false


func _state_is_rout(state: String) -> bool:
	match state:
		"rout", "routing", "retreat", "retreating", "flee", "fleeing", "fled":
			return true
	return false


func _explicit_facing(u: Dictionary) -> float:
	for key in ["facing", "facing_x", "face", "dir_x", "direction"]:
		if u.has(key):
			var v: Variant = u.get(key)
			if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
				var f: float = float(v)
				if absf(f) > 0.01:
					return 1.0 if f > 0.0 else -1.0
			elif typeof(v) == TYPE_STRING or typeof(v) == TYPE_STRING_NAME:
				var s: String = str(v).to_lower()
				if s in ["e", "east", "right", "r", "+x"]:
					return 1.0
				if s in ["w", "west", "left", "l"]:
					return -1.0
				if s == "ne" or s == "se":
					return 1.0
				if s == "nw" or s == "sw":
					return -1.0
	return 0.0


func _on_unit_button_pressed(idx: int) -> void:
	unit_pressed.emit(idx)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		background_clicked.emit(screen_to_norm((event as InputEventMouseButton).position))


# ---------------------------------------------------------------------------
# Posición / espacio de coordenadas
# ---------------------------------------------------------------------------

func _detect_coord_space(battle: Dictionary) -> void:
	_coord_space = Vector2.ZERO
	for key in ["field_width", "field_w", "world_width", "arena_width", "width"]:
		if battle.has(key) and float(battle.get(key, 0.0)) > 1.0:
			_coord_space.x = float(battle.get(key, 0.0))
			break
	for key in ["field_height", "field_h", "world_height", "arena_height", "height"]:
		if battle.has(key) and float(battle.get(key, 0.0)) > 1.0:
			_coord_space.y = float(battle.get(key, 0.0))
			break
	_has_unit_xy = false
	_unit_xy_grid_space = false
	var units: Array = battle.get("units", []) if typeof(battle.get("units", [])) == TYPE_ARRAY else []
	var max_x: float = -1e9
	var max_y: float = -1e9
	var all_int: bool = true
	for uv in units:
		if typeof(uv) != TYPE_DICTIONARY:
			continue
		var u: Dictionary = uv
		if u.has("pos") or u.has("position"):
			_has_unit_xy = true
			continue
		var has_x: bool = false
		for key in ["x", "pos_x", "px", "fx"]:
			if u.has(key):
				has_x = true
				var xv: float = float(u.get(key, 0.0))
				max_x = maxf(max_x, xv)
				if absf(xv - roundf(xv)) > 0.0001:
					all_int = false
				break
		var has_y: bool = false
		for key in ["y", "pos_y", "py", "fy"]:
			if u.has(key):
				has_y = true
				max_y = maxf(max_y, float(u.get(key, 0.0)))
				break
		if has_x and has_y:
			_has_unit_xy = true
	if _has_unit_xy and max_x <= 1.001 and max_y <= 1.001 and _coord_space == Vector2.ZERO:
		_unit_xy_grid_space = false
	elif _has_unit_xy and _coord_space == Vector2.ZERO:
		# Coordenadas en celdas (0..cols-1, 0..rows-1) o continuas 0..cols.
		_unit_xy_grid_space = all_int and max_x <= float(_cols) and max_y <= float(_rows)


func _normalize_xy(x: float, y: float) -> Vector2:
	if _coord_space.x > 0.0 and _coord_space.y > 0.0:
		return Vector2(clampf(x / _coord_space.x, 0.0, 1.0), clampf(y / _coord_space.y, 0.0, 1.0))
	if _unit_xy_grid_space:
		var nx: float = (x + 0.5) / float(maxi(_cols, 1))
		var ny: float = (y + 0.5) / float(maxi(_rows, 1))
		return Vector2(clampf(nx, 0.0, 1.0), clampf(ny, 0.0, 1.0))
	if x >= -0.001 and x <= 1.001 and y >= -0.001 and y <= 1.001:
		return Vector2(clampf(x, 0.0, 1.0), clampf(y, 0.0, 1.0))
	# Coordenadas continuas en celdas (0..cols, 0..rows).
	return Vector2(clampf(x / float(maxi(_cols, 1)), 0.0, 1.0), clampf(y / float(maxi(_rows, 1)), 0.0, 1.0))


func _unit_pos(u: Dictionary, e: Dictionary) -> Vector2:
	if u.has("pos"):
		var pv: Variant = u.get("pos")
		if typeof(pv) == TYPE_VECTOR2:
			return _normalize_xy((pv as Vector2).x, (pv as Vector2).y)
		if typeof(pv) == TYPE_ARRAY and (pv as Array).size() >= 2:
			return _normalize_xy(float((pv as Array)[0]), float((pv as Array)[1]))
	if u.has("position"):
		var pv2: Variant = u.get("position")
		if typeof(pv2) == TYPE_VECTOR2:
			return _normalize_xy((pv2 as Vector2).x, (pv2 as Vector2).y)
		if typeof(pv2) == TYPE_ARRAY and (pv2 as Array).size() >= 2:
			return _normalize_xy(float((pv2 as Array)[0]), float((pv2 as Array)[1]))
	var xv: float = NAN
	var yv: float = NAN
	for key in ["x", "pos_x", "px", "fx"]:
		if u.has(key):
			xv = float(u.get(key, 0.0))
			break
	for key in ["y", "pos_y", "py", "fy"]:
		if u.has(key):
			yv = float(u.get(key, 0.0))
			break
	if not is_nan(xv) and not is_nan(yv):
		return _normalize_xy(xv, yv)
	# Malla clásica 4×3: centro de celda.
	var col: int = int(u.get("col", 0))
	var row: int = int(u.get("row", 0))
	return Vector2(clampf((float(col) + 0.5) / float(maxi(_cols, 1)), 0.0, 1.0), clampf((float(row) + 0.5) / float(maxi(_rows, 1)), 0.0, 1.0))


# ---------------------------------------------------------------------------
# Tiles
# ---------------------------------------------------------------------------

func _sync_tiles(tiles: Array) -> void:
	var parts: Array = []
	for tv in tiles:
		if typeof(tv) != TYPE_DICTIONARY:
			continue
		var t: Dictionary = tv
		parts.append("%s:%s:%s:%s" % [str(t.get("col", 0)), str(t.get("row", 0)), str(t.get("tile", "")), str(t.get("file", ""))])
	var sig: String = "|".join(parts)
	if sig == _tile_sig:
		return
	_tile_sig = sig
	_tiles.clear()
	for tv2 in tiles:
		if typeof(tv2) != TYPE_DICTIONARY:
			continue
		var t2: Dictionary = tv2
		var file: String = str(t2.get("file", ""))
		var tex: Texture2D = null
		if file != "" and ResourceLoader.exists(file):
			tex = load(file) as Texture2D
		_tiles.append({
			"col": int(t2.get("col", 0)), "row": int(t2.get("row", 0)),
			"tile": str(t2.get("tile", "")), "file": file, "texture": tex,
			"defense": int(t2.get("defense", 0)), "passable": bool(t2.get("passable", true)),
		})
	# Nodos ocultos con nombres estables (compatibilidad con el smoke R3) + pistas.
	for child in _legacy_tiles.get_children():
		child.queue_free()
	for key in _tile_hints.keys():
		var old: Label = _tile_hints[key]
		if is_instance_valid(old):
			old.queue_free()
	_tile_hints.clear()
	for tv3 in _tiles:
		var t3: Dictionary = tv3
		var c: int = int(t3.get("col", 0))
		var r: int = int(t3.get("row", 0))
		var panel: Panel = Panel.new()
		panel.name = "BattleTile_%d_%d" % [c, r]
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.size = Vector2(64, 64)
		_legacy_tiles.add_child(panel)
		var tr: TextureRect = TextureRect.new()
		tr.name = "TileTexture_%d_%d" % [c, r]
		tr.texture = t3.get("texture", null) as Texture2D
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.size = Vector2(64, 64)
		panel.add_child(tr)
		var show_hint: bool = int(t3.get("defense", 0)) > 0 or not bool(t3.get("passable", true)) or str(t3.get("tile", "")) in ["villa", "villa_calle", "rio", "puente", "puente_villa", "colina", "bosque", "montana"]
		if not show_hint:
			continue
		var hint: Label = Label.new()
		hint.name = "TileHint_%d_%d" % [c, r]
		hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hint.text = _text("screens.battle.tile_hint", {"tile": str(t3.get("tile", "")), "defense": int(t3.get("defense", 0))})
		hint.add_theme_font_size_override("font_size", 14)
		hint.add_theme_color_override("font_color", Color(0.94, 0.9, 0.8, 0.82))
		hint.add_theme_color_override("font_outline_color", Color(0.02, 0.035, 0.05, 0.92))
		hint.add_theme_constant_override("outline_size", 5)
		hint.z_index = 2
		add_child(hint)
		_tile_hints["%d,%d" % [c, r]] = hint
	if _smoke != null and _smoke.has_method("configure"):
		_smoke.call("configure", _tiles.duplicate(true), _cols, _rows)
		if _smoke.has_method("set_enabled"):
			_smoke.call("set_enabled", smoke_enabled)
	queue_redraw()


func _tile_center_norm(col: int, row: int) -> Vector2:
	return Vector2((float(col) + 0.5) / float(maxi(_cols, 1)), (float(row) + 0.72) / float(maxi(_rows, 1)))


# ---------------------------------------------------------------------------
# Frame loop
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not _battle_seen:
		return
	var dt: float = clampf(delta, 0.0, 0.05) * time_scale
	_time += dt
	_update_stage()
	_update_shake(dt)
	_update_units(dt)
	_update_particles(dt)
	_update_labels()
	_update_demo(dt)
	queue_redraw()


func _update_stage() -> void:
	if _stage_size == size and _stage.position != Vector2.ZERO:
		return
	_stage_size = size
	var pad_x: float = 10.0
	var pad_y: float = 8.0
	var avail_w: float = maxf(64.0, size.x - pad_x * 2.0)
	var avail_h: float = maxf(64.0, size.y - pad_y * 2.0)
	var w: float = avail_w
	var h: float = avail_h
	var max_h: float = w * 0.615
	if h > max_h:
		h = max_h
	# Si el alto manda, mantenemos un mínimo de aspecto 1.35.
	if w / maxf(h, 1.0) < 1.35:
		w = minf(avail_w, h * 1.35)
	var x: float = (size.x - w) * 0.5
	var y: float = (size.y - h) * 0.5
	_stage = Rect2(x, y, w, h)
	_unit_scale = clampf(h / 640.0, 0.72, 1.35)


func _project(xn: float, yn: float) -> Vector2:
	if _stage.size.x < 8.0 or _stage.size.y < 8.0:
		_update_stage()
	var yy: float = clampf(yn, 0.0, 1.0)
	var hw: float = _stage.size.x * 0.5 * lerpf(FAR_WIDTH, NEAR_WIDTH, yy)
	var cx: float = _stage.position.x + _stage.size.x * 0.5
	return Vector2(cx + (xn * 2.0 - 1.0) * hw, _stage.position.y + yy * _stage.size.y)


func _project_unit(xn: float, yn: float) -> Vector2:
	return _project(clampf(xn, 0.0, 1.0), lerpf(UNIT_Y_FAR, UNIT_Y_NEAR, clampf(yn, 0.0, 1.0)))


## Inversa de `_project_unit`: punto del campo (local) -> posición normalizada.
func screen_to_norm(pos: Vector2) -> Vector2:
	if _stage.size.x < 8.0 or _stage.size.y < 8.0:
		_update_stage()
	var ny: float = clampf((pos.y - _stage.position.y) / maxf(_stage.size.y, 1.0), 0.0, 1.0)
	var hw: float = _stage.size.x * 0.5 * lerpf(FAR_WIDTH, NEAR_WIDTH, ny)
	var cx: float = _stage.position.x + _stage.size.x * 0.5
	var nx: float = clampf(((pos.x - cx) / maxf(hw, 1.0) + 1.0) * 0.5, 0.0, 1.0)
	var yn: float = clampf((ny - UNIT_Y_FAR) / (UNIT_Y_NEAR - UNIT_Y_FAR), 0.0, 1.0)
	return Vector2(nx, yn)


func _depth(e: Dictionary) -> float:
	return lerpf(0.86, 1.12, clampf(float(e.get("y", 0.5)), 0.0, 1.0))


func _update_shake(dt: float) -> void:
	if _shake_t > 0.0:
		_shake_t = maxf(0.0, _shake_t - dt)
		var k: float = _shake_t / SHAKE_TIME
		var amp: float = _shake_amp * k
		# Dirección aleatoria unitaria × amplitud: el desplazamiento nunca supera
		# la amplitud sorteada (2.4–4.0 px), a diferencia de un vector por ejes.
		var dir: Vector2 = Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))
		if dir.length() > 0.0001:
			dir = dir.normalized()
		_shake_off = dir * amp * _rng.randf_range(0.92, 1.0)
		if _shake_t <= 0.0:
			_shake_off = Vector2.ZERO
	else:
		_shake_off = Vector2.ZERO


func _update_units(dt: float) -> void:
	var list: Array = []
	for idx_v in _unit_order:
		var e: Dictionary = _units[idx_v]
		var old_x: float = float(e.get("x", 0.5))
		var old_y: float = float(e.get("y", 0.5))
		var track: Array = e.get("track", []) if typeof(e.get("track", [])) == TYPE_ARRAY else []
		if not track.is_empty():
			# Reproducción de la trayectoria del núcleo (aceleración/desaceleración).
			var elapsed: float = _time - float(e.get("track_start", _time))
			var sampled: Array = _sample_track(track, elapsed)
			var sx: float = float(sampled[0])
			var sy: float = float(sampled[1])
			var last_t: float = float(sampled[2])
			e["x"] = clampf(sx, 0.0, 1.0)
			e["y"] = clampf(sy, 0.0, 1.0)
			e["tx"] = e["x"]
			e["ty"] = e["y"]
			if elapsed >= last_t:
				e["track"] = []
		elif demo_mode and bool(e.get("alive", true)) and not bool(e.get("retreated", false)) and not bool(e.get("gone", false)) and (int(e.get("idx", 0)) % 2 == 0 or str(e.get("kind", "")) == "cavalry"):
			# En la demo de banco se mueven 5 de los 7 batallones (los 2 de
			# caballería + 3 alternos): carga representativa, no extrema.
			var ph: float = float(int(e.get("idx", 0))) * 1.73 + 0.4
			e["tx"] = clampf(float(e.get("base_tx", 0.5)) + sin(_time * 1.25 + ph) * 0.045, 0.05, 0.95)
			e["ty"] = clampf(float(e.get("base_ty", 0.5)) + cos(_time * 0.95 + ph * 1.3) * 0.03, 0.07, 0.93)
			if not bool(e.get("has_disp", false)):
				e["x"] = float(e.get("tx", 0.5))
				e["y"] = float(e.get("ty", 0.5))
				e["has_disp"] = true
			var follow: float = 1.0 - exp(-dt * 5.2)
			e["x"] = lerpf(float(e.get("x", 0.5)), float(e.get("tx", 0.5)), follow)
			e["y"] = lerpf(float(e.get("y", 0.5)), float(e.get("ty", 0.5)), follow)
		else:
			if not bool(e.get("has_disp", false)):
				e["x"] = float(e.get("tx", 0.5))
				e["y"] = float(e.get("ty", 0.5))
				e["has_disp"] = true
			var follow2: float = 1.0 - exp(-dt * 5.2)
			e["x"] = lerpf(float(e.get("x", 0.5)), float(e.get("tx", 0.5)), follow2)
			e["y"] = lerpf(float(e.get("y", 0.5)), float(e.get("ty", 0.5)), follow2)
		var nx: float = float(e.get("x", 0.5))
		var ny: float = float(e.get("y", 0.5))
		var inv_dt: float = 1.0 / maxf(dt, 0.0001)
		var vel: Vector2 = Vector2(nx - old_x, ny - old_y) * inv_dt
		e["vel"] = vel
		e["move_speed"] = vel.length()
		list.append(e)
	# Separación suave entre batallones: se aplica sobre la POSICIÓN OBJETIVO
	# (raw + sep) para que los batallones no se solapen y la formación converja
	# (sin oscilar) cuando están quietos. Durante una trayectoria o la demo no
	# se separa: manda el núcleo.
	var min_dist_x: float = 0.145
	for a_i in range(list.size()):
		var ea: Dictionary = list[a_i]
		if not bool(ea.get("alive", true)) or bool(ea.get("retreated", false)) or bool(ea.get("gone", false)):
			continue
		if demo_mode or not (ea.get("track", []) as Array).is_empty():
			continue
		for b_i in range(a_i + 1, list.size()):
			var eb: Dictionary = list[b_i]
			if not bool(eb.get("alive", true)) or bool(eb.get("retreated", false)) or bool(eb.get("gone", false)):
				continue
			if not (eb.get("track", []) as Array).is_empty():
				continue
			var ddx: float = float(eb.get("tx", 0.5)) - float(ea.get("tx", 0.5))
			var ddy: float = (float(eb.get("ty", 0.5)) - float(ea.get("ty", 0.5))) * 0.62
			var d: float = sqrt(ddx * ddx + ddy * ddy)
			if d >= min_dist_x:
				continue
			var push: float = (min_dist_x - d) * 0.4
			var ddxn: float = ddx
			var ddyn: float = ddy
			if d < 0.0001:
				ddxn = -1.0 if int(ea.get("idx", 0)) < int(eb.get("idx", 0)) else 1.0
				ddyn = 0.3
				d = sqrt(ddxn * ddxn + ddyn * ddyn)
			var ux: float = ddxn / d
			var uy: float = ddyn / d
			var sep_a: Vector2 = ea.get("sep", Vector2.ZERO)
			var sep_b: Vector2 = eb.get("sep", Vector2.ZERO)
			var delta_a: Vector2 = Vector2(-ux * push, -(uy * push) / 0.62)
			var delta_b: Vector2 = Vector2(ux * push, (uy * push) / 0.62)
			# Límite de desplazamiento para no expulsar un batallón de su celda.
			if (sep_a + delta_a).length() > 0.18:
				delta_a = Vector2.ZERO
			if (sep_b + delta_b).length() > 0.18:
				delta_b = Vector2.ZERO
			if delta_a == Vector2.ZERO and delta_b == Vector2.ZERO:
				continue
			ea["sep"] = sep_a + delta_a
			eb["sep"] = sep_b + delta_b
			ea["tx"] = clampf(float(ea.get("tx", 0.5)) + delta_a.x, 0.02, 0.98)
			ea["ty"] = clampf(float(ea.get("ty", 0.5)) + delta_a.y, 0.02, 0.98)
			eb["tx"] = clampf(float(eb.get("tx", 0.5)) + delta_b.x, 0.02, 0.98)
			eb["ty"] = clampf(float(eb.get("ty", 0.5)) + delta_b.y, 0.02, 0.98)
			ea["base_tx"] = ea["tx"]
			ea["base_ty"] = ea["ty"]
			eb["base_tx"] = eb["tx"]
			eb["base_ty"] = eb["ty"]
	# Animación, tiempos y polvo.
	for ev in _units.values():
		var e2: Dictionary = ev
		e2["anim_t"] = float(e2.get("anim_t", 0.0)) + dt
		if float(e2.get("impact_t", 0.0)) > 0.0:
			e2["impact_t"] = maxf(0.0, float(e2["impact_t"]) - dt)
		if float(e2.get("tick_t", 0.0)) > 0.0:
			e2["tick_t"] = maxf(0.0, float(e2["tick_t"]) - dt)
		var alpha: float = float(e2.get("alpha", 1.0))
		var target_alpha: float = float(e2.get("target_alpha", 1.0))
		if target_alpha < alpha:
			e2["alpha"] = maxf(target_alpha, alpha - dt / RETREAT_FADE_TIME)
		elif target_alpha > alpha:
			e2["alpha"] = minf(target_alpha, alpha + dt / RETREAT_FADE_TIME)
		_update_animation(e2, dt)
		# Polvo bajo el batallón en movimiento (más denso en caballería).
		if effects_enabled and not bool(e2.get("gone", false)) and bool(e2.get("alive", true)) and not bool(e2.get("retreated", false)):
			var spd: float = float(e2.get("move_speed", 0.0))
			var moving: bool = spd > 0.02 or demo_mode
			if moving:
				var kind: String = str(e2.get("kind", "infantry"))
				var rate: float = 22.0 if kind == "cavalry" else (8.0 if kind == "infantry" else 4.5)
				if demo_mode:
					# Carga representativa (no extrema) para medir el coste de VFX.
					rate = rate * 0.5
				e2["dust_acc"] = float(e2.get("dust_acc", 0.0)) + rate * dt
				var guard: int = 0
				while float(e2.get("dust_acc", 0.0)) >= 1.0 and guard < 8:
					guard += 1
					e2["dust_acc"] = float(e2["dust_acc"]) - 1.0
					if _particles.size() < DUST_MAX:
						_spawn_dust(e2, spd, kind)
					else:
						break
			elif float(e2.get("dust_acc", 0.0)) > 1.0:
				e2["dust_acc"] = 1.0
		# Facing horizontal: hacia el enemigo si está quieto; hacia donde corre.
		if not bool(e2.get("facing_explicit", false)):
			var vel2: Vector2 = e2.get("vel", Vector2.ZERO)
			var facing: float = 1.0 if str(e2.get("side", "attacker")) == "attacker" else -1.0
			if bool(e2.get("routing", false)):
				facing = -facing
			if absf(vel2.x) > 0.012:
				facing = 1.0 if vel2.x > 0.0 else -1.0
			if bool(e2.get("routing", false)) and absf(vel2.x) <= 0.012:
				facing = -1.0 if str(e2.get("side", "attacker")) == "attacker" else 1.0
			e2["face"] = facing


func _update_animation(e: Dictionary, dt: float) -> void:
	var anim_data: Dictionary = e.get("anim_data", {})
	var anim_dict: Dictionary = anim_data.get("anim", {}) if typeof(anim_data.get("anim", {})) == TYPE_DICTIONARY else {}
	var frames: Array = anim_data.get("frames", []) if typeof(anim_data.get("frames", [])) == TYPE_ARRAY else []
	if frames.is_empty():
		e["frame_index"] = 0
		return
	var name_str: String = "idle"
	if not bool(e.get("alive", true)):
		name_str = "death"
	elif float(e.get("impact_t", 0.0)) > 0.0:
		name_str = "impact"
	else:
		var wanted: String = str(e.get("wanted_anim", ""))
		if wanted != "":
			name_str = wanted
		elif bool(e.get("in_melee", false)):
			name_str = "attack"
		elif bool(e.get("routing", false)) or float(e.get("move_speed", 0.0)) > 0.018:
			name_str = "march"
		else:
			name_str = "idle"
	if name_str != str(e.get("anim_name", "")):
		e["anim_name"] = name_str
		e["anim_t"] = 0.0
		if name_str == "death":
			e["death_started"] = true
		if name_str == "impact":
			e["impact_t"] = maxf(float(e.get("impact_t", 0.0)), 0.0)
	var indices: Array = anim_dict.get(name_str, []) if typeof(anim_dict.get(name_str, [])) == TYPE_ARRAY else []
	if indices.is_empty():
		indices = anim_dict.get("idle", []) if typeof(anim_dict.get("idle", [])) == TYPE_ARRAY else []
	if indices.is_empty():
		e["frame_index"] = 0
		return
	var fps: float = float(anim_dict.get("fps", 6.0))
	if name_str == "attack":
		fps = float(anim_dict.get("fps_attack", 9.0))
	elif name_str == "impact":
		fps = float(anim_dict.get("fps_impact", 8.0))
	elif name_str == "death":
		fps = float(anim_dict.get("fps_death", 6.0))
	fps = maxf(fps, 0.1)
	var t: float = float(e.get("anim_t", 0.0))
	var raw_index: int = int(t * fps)
	if name_str == "death" and name_str != str(e.get("death_anim_name", "")):
		e["death_anim_name"] = name_str
		e["death_first_time"] = _time
	# El líder usa un índice de cuadro común (con desfase por miembro al dibujar).
	var idx: int = raw_index % indices.size()
	if name_str == "death" and bool(anim_dict.get("death_hold", true)):
		var start_t: float = float(e.get("death_first_time", _time))
		if _time - start_t >= (float(indices.size()) / fps):
			idx = indices.size() - 1
	e["frame_index"] = clampi(int(indices[idx]), 0, frames.size() - 1)
	var legend: TextureRect = e.get("legend", null) as TextureRect
	if legend != null:
		legend.texture = frames[int(e["frame_index"])] as Texture2D


func _update_labels() -> void:
	for idx_v in _unit_order:
		var e: Dictionary = _units[idx_v]
		var label: Label = e.get("label", null) as Label
		if label == null:
			continue
		var alpha: float = float(e.get("alpha", 1.0))
		var visible_now: bool = alpha > 0.06 and not bool(e.get("gone", false)) and not _hide_labels
		label.visible = visible_now
		if not visible_now:
			continue
		var s: float = _unit_scale * _depth(e)
		var anchor: Vector2 = _project_unit(float(e.get("x", 0.5)), float(e.get("y", 0.5)))
		var font_size: int = clampi(int(round(lerpf(MEMBER_MIN_FONT_SIZE, MEMBER_FONT_SIZE + 2.0, clampf((s - 0.72) / 0.4, 0.0, 1.0)))), MEMBER_MIN_FONT_SIZE, MEMBER_FONT_SIZE + 2)
		if label.get_theme_font_size("font_size") != font_size:
			label.add_theme_font_size_override("font_size", font_size)
		var ly: float = anchor.y - (128.0 * s) - 22.0
		var lx: float = anchor.x
		# No dejar el número fuera del campo/panel.
		lx = clampf(lx, _stage.position.x + 46.0, _stage.position.x + _stage.size.x - 46.0)
		ly = maxf(ly, _stage.position.y + 28.0)
		label.position = Vector2(lx - 88.0, ly - 27.0) + _shake_off
		# Tick de daño: color + escala sobrios.
		var base_color: Color = COLOR_ATTACKER_NUM if str(e.get("side", "")) == "attacker" else COLOR_DEFENDER_NUM
		if not bool(e.get("alive", true)) or int(e.get("members", 0)) <= 0:
			base_color = COLOR_NUM_DEAD
		var tick: float = float(e.get("tick_t", 0.0))
		if tick > 0.0:
			var p: float = clampf(1.0 - tick / MEMBER_TICK_TIME, 0.0, 1.0)
			label.add_theme_color_override("font_color", base_color.lerp(COLOR_NUM_HIT, 1.0 - p))
			var sc: float = 1.0 + 0.20 * sin(p * PI) + 0.08 * (1.0 - p)
			label.scale = Vector2(sc, sc)
		else:
			label.add_theme_color_override("font_color", base_color)
			label.scale = Vector2.ONE
		label.modulate = Color(1, 1, 1, clampf(alpha, 0.0, 1.0))
		# Botón (zona de clic) y leyenda oculta.
		var button: Button = e.get("button", null) as Button
		if button != null:
			var bw: float = 178.0 * s
			var bh: float = 146.0 * s
			button.position = Vector2(anchor.x - bw * 0.5, anchor.y - 130.0 * s) + _shake_off
			button.size = Vector2(bw, bh)
			button.disabled = not (bool(e.get("alive", true)) and not bool(e.get("retreated", false)) and not bool(e.get("gone", false)))
		var legend2: TextureRect = e.get("legend", null) as TextureRect
		if legend2 != null:
			var frames: Array = (e.get("anim_data", {}) as Dictionary).get("frames", []) if typeof((e.get("anim_data", {}) as Dictionary).get("frames", [])) == TYPE_ARRAY else []
			if not frames.is_empty():
				legend2.texture = frames[get_sprite_frame_index(int(e.get("idx", 0)))] as Texture2D
	# Pistas de tiles: posición según la perspectiva actual.
	for key in _tile_hints.keys():
		var hint: Label = _tile_hints[key]
		if not is_instance_valid(hint):
			continue
		var parts: PackedStringArray = str(key).split(",")
		if parts.size() < 2:
			continue
		var c: int = int(parts[0])
		var r: int = int(parts[1])
		var pos: Vector2 = _project((float(c) + 0.06) / float(maxi(_cols, 1)), (float(r) + 0.93) / float(maxi(_rows, 1))) + _shake_off
		hint.position = Vector2(pos.x, pos.y - 22.0)


# ---------------------------------------------------------------------------
# Impactos, muerte, retirada
# ---------------------------------------------------------------------------

func _on_members_lost(e: Dictionary, lost: int, killed: bool, attacked_now: Dictionary) -> void:
	var pos: Vector2 = _unit_anchor_px(e)
	e["tick_t"] = MEMBER_TICK_TIME
	e["impact_t"] = IMPACT_ANIM_TIME
	_last_impact_time = _time
	e["last_impact_time"] = _time
	var is_ranged: bool = _attribute_ranged(e, attacked_now)
	if effects_enabled:
		_spawn_impact_burst(e, pos)
		if is_ranged:
			var shooter: Dictionary = _nearest_enemy_of_kind(e, "ranged")
			if not shooter.is_empty():
				_spawn_volley(_unit_anchor_px(shooter), pos, _rng.randf_range(0.52, 0.72))
		else:
			_trigger_melee_flash(pos + Vector2(_rng.randf_range(-14.0, 14.0), -18.0), 1.0)
	if killed:
		_stats["impacts_on_death"] = int(_stats.get("impacts_on_death", 0)) + 1
		# La muerte se dispara en _apply cuando alive pasa a false.
	cue.emit("arrow_impact" if is_ranged else "melee", {
		"idx": int(e.get("idx", 0)), "side": str(e.get("side", "")), "pos": pos, "lost": lost, "killed": killed,
	})


func _on_retreat_started(e: Dictionary) -> void:
	var pos: Vector2 = _unit_anchor_px(e)
	if effects_enabled:
		for i in range(6):
			_spawn_dust_puff(pos + Vector2(_rng.randf_range(-34.0, 34.0), _rng.randf_range(-10.0, 4.0)), Vector2(_rng.randf_range(-40.0, -10.0) if str(e.get("side", "")) == "attacker" else _rng.randf_range(10.0, 40.0), _rng.randf_range(-16.0, -4.0)), 1.25)
	cue.emit("rout", {"idx": int(e.get("idx", 0)), "side": str(e.get("side", "")), "pos": pos})


func _on_unit_left(e: Dictionary) -> void:
	if bool(e.get("retreated", false)):
		_on_retreat_started(e)
	else:
		_start_death(e)


func _start_death(e: Dictionary) -> void:
	if bool(e.get("death_started", false)):
		return
	e["death_started"] = true
	e["alive"] = false
	e["anim_name"] = "death"
	e["anim_t"] = 0.0
	e["death_first_time"] = _time
	e["impact_t"] = 0.0
	e["tick_t"] = maxf(float(e.get("tick_t", 0.0)), 0.0)
	var label: Label = e.get("label", null) as Label
	if label != null:
		label.text = "0"
	e["members"] = 0
	e["label_text"] = "0"
	if effects_enabled:
		_spawn_dust_burst(_unit_anchor_px(e), 8)
	cue.emit("death", {"idx": int(e.get("idx", 0)), "side": str(e.get("side", "")), "pos": _unit_anchor_px(e)})


func _attribute_ranged(victim: Dictionary, attacked_now: Dictionary) -> bool:
	var side: String = str(victim.get("side", ""))
	var any_ranged_attack: bool = false
	var any_melee_attack: bool = false
	for idx_v in _unit_order:
		var o: Dictionary = _units[idx_v]
		if str(o.get("side", "")) == side or not bool(o.get("alive", true)) or bool(o.get("retreated", false)) or bool(o.get("gone", false)):
			continue
		if not bool(attacked_now.get(int(o.get("idx", 0)), false)):
			continue
		if str(o.get("kind", "")) == "ranged":
			any_ranged_attack = true
		else:
			any_melee_attack = true
	if any_ranged_attack and not any_melee_attack:
		return true
	if any_melee_attack:
		return false
	# Sin señal de ataque en esta lectura: si hay un arquero enemigo a distancia
	# de tiro, se atribuye a volea; si no, melee.
	for idx_v2 in _unit_order:
		var o2: Dictionary = _units[idx_v2]
		if str(o2.get("side", "")) == side or str(o2.get("kind", "")) != "ranged" or not bool(o2.get("alive", true)) or bool(o2.get("retreated", false)) or bool(o2.get("gone", false)):
			continue
		var dx: float = absf(float(o2.get("tx", 0.5)) - float(victim.get("tx", 0.5)))
		var dy: float = absf(float(o2.get("ty", 0.5)) - float(victim.get("ty", 0.5)))
		if dx <= 0.62 and dy <= 0.5 and (dx > 0.09 or dy > 0.18):
			return true
	return false


func _nearest_enemy_of_kind(e: Dictionary, kind: String) -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = 1e9
	for idx_v in _unit_order:
		var o: Dictionary = _units[idx_v]
		if str(o.get("side", "")) == str(e.get("side", "")) or str(o.get("kind", "")) != kind:
			continue
		if not bool(o.get("alive", true)) or bool(o.get("retreated", false)) or bool(o.get("gone", false)):
			continue
		var dx: float = float(o.get("tx", 0.5)) - float(e.get("tx", 0.5))
		var dy: float = float(o.get("ty", 0.5)) - float(e.get("ty", 0.5))
		var d: float = dx * dx + dy * dy
		if d < best_d:
			best_d = d
			best = o
	return best


func _trigger_melee_flash(pos: Vector2, strength: float) -> void:
	if not effects_enabled:
		return
	_flashes.append({"pos": pos, "t": 0.0, "dur": MELEE_FLASH_TIME, "strength": strength})
	_melee_flash_active = true
	_last_melee_flash_time = _time
	_stats["melee_flashes"] = int(_stats.get("melee_flashes", 0)) + 1


func _start_shake() -> void:
	if not effects_enabled:
		return
	_shake_t = SHAKE_TIME
	_shake_amp = _rng.randf_range(SHAKE_MIN_PX, SHAKE_MAX_PX)
	_stats["shakes"] = int(_stats.get("shakes", 0)) + 1


func _consume_core_events(battle: Dictionary) -> void:
	# R6: el núcleo acumula `battle["events"]` con `seq` creciente y expone
	# `get_battle_events(since_seq)`. Consumimos solo los nuevos, en orden.
	var has_events: bool = battle.has("event_seq") or battle.has("events") or battle.has("event_log")
	if not has_events:
		_events_mode = false
		return
	_events_mode = true
	var evs: Array = []
	if _mil != null and _mil.has_method("get_battle_events"):
		var v: Variant = _mil.call("get_battle_events", _last_event_seq)
		if typeof(v) == TYPE_ARRAY:
			evs = v
	if evs.is_empty() and typeof(battle.get("events", null)) == TYPE_ARRAY:
		for dv in (battle.get("events", []) as Array):
			if typeof(dv) == TYPE_DICTIONARY and int((dv as Dictionary).get("seq", 0)) > _last_event_seq:
				evs.append(dv)
	if evs.is_empty():
		return
	_melee_cue_pairs.clear()
	for ev in evs:
		if typeof(ev) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = ev
		var seq: int = int(d.get("seq", 0))
		if seq <= _last_event_seq:
			continue
		_last_event_seq = seq
		_stats["events_consumed"] = int(_stats.get("events_consumed", 0)) + 1
		_handle_event(d)


func _handle_event(d: Dictionary) -> void:
	var t: String = str(d.get("type", d.get("kind", ""))).to_lower()
	match t:
		"move":
			var mi: int = _event_unit_idx(d, ["unit", "idx", "source"])
			if _units.has(mi):
				var me: Dictionary = _units[mi]
				var track: Array = d.get("track", []) if typeof(d.get("track", [])) == TYPE_ARRAY else []
				if not track.is_empty():
					_start_track(me, track, float(d.get("duration", 0.0)))
				if str(d.get("reason", "")) == "retreat":
					cue.emit("retreat", {"idx": mi})
		"volley":
			var si: int = _event_unit_idx(d, ["attacker", "source", "unit"])
			var ti: int = _event_unit_idx(d, ["target", "victim"])
			var from_n: Vector2 = _event_norm_pos(d, ["from"], si)
			var to_n: Vector2 = _event_norm_pos(d, ["to"], ti)
			var travel: float = clampf(float(d.get("travel", 0.62)), 0.5, 0.8)
			_spawn_volley(_project_unit(from_n.x, from_n.y) + Vector2(0, -20), _project_unit(to_n.x, to_n.y) + Vector2(0, -10), travel)
			cue.emit("arrow_volley", {"idx": si, "target": ti})
		"melee":
			var si2: int = _event_unit_idx(d, ["attacker", "source", "unit"])
			var ti2: int = _event_unit_idx(d, ["target", "victim"])
			var to_n2: Vector2 = _event_norm_pos(d, ["to"], ti2)
			var p2: Vector2 = _project_unit(to_n2.x, to_n2.y) + Vector2(0, -46)
			_melee_cue_pairs["%d:%d" % [si2, ti2]] = true
			if effects_enabled:
				_trigger_melee_flash(p2, 1.0)
				if _units.has(si2) and str((_units[si2] as Dictionary).get("kind", "")) == "cavalry":
					_start_shake()
			cue.emit("melee", {"idx": si2, "target": ti2})
		"hit":
			var si3: int = _event_unit_idx(d, ["attacker", "source"])
			var ti3: int = _event_unit_idx(d, ["target", "victim"])
			var kind: String = str(d.get("kind", "melee")).to_lower()
			var xyn: Vector2 = _event_norm_pos(d, ["x", "y"], ti3)
			if _units.has(ti3):
				var te: Dictionary = _units[ti3]
				if d.has("members_after"):
					te["members"] = clampi(int(d.get("members_after", 0)), 0, BATTALION_SIZE)
				elif d.has("members_lost"):
					te["members"] = clampi(int(te.get("members", BATTALION_SIZE)) - int(d.get("members_lost", 0)), 0, BATTALION_SIZE)
				_refresh_label(te)
				te["tick_t"] = MEMBER_TICK_TIME
				te["impact_t"] = IMPACT_ANIM_TIME
				te["last_impact_time"] = _time
				_last_impact_time = _time
				_stats["member_drops"] = int(_stats.get("member_drops", 0)) + 1
				var burst_pos: Vector2 = _project_unit(clampf(xyn.x, 0.0, 1.0), clampf(xyn.y, 0.0, 1.0)) if (d.has("x") and d.has("y")) else _unit_anchor_px(te)
				if effects_enabled:
					_spawn_impact_burst(te, burst_pos + Vector2(0, -40))
				if kind == "ranged":
					cue.emit("arrow_impact", {"idx": ti3, "side": str(te.get("side", "")), "pos": burst_pos, "lost": int(d.get("members_lost", 0))})
				else:
					if effects_enabled:
						_trigger_melee_flash(burst_pos + Vector2(_rng.randf_range(-12.0, 12.0), -44.0), 0.8)
						if _units.has(si3) and str((_units[si3] as Dictionary).get("kind", "")) == "cavalry":
							_start_shake()
					if not _melee_cue_pairs.has("%d:%d" % [si3, ti3]):
						# Sin evento "melee" previo (p. ej. persecución): un solo SFX.
						if kind == "pursuit" or not _units.has(si3) or str((_units[si3] as Dictionary).get("kind", "")) != "cavalry":
							cue.emit("melee", {"idx": si3, "target": ti3})
		"death":
			var di: int = _event_unit_idx(d, ["unit", "target", "idx"])
			if _units.has(di):
				_start_death(_units[di])
		"retreat_start":
			var ri: int = _event_unit_idx(d, ["unit", "idx"])
			if _units.has(ri):
				_on_retreat_started(_units[ri])
			cue.emit("retreat_start", {"idx": ri})
		"retreat_escape":
			var ri2: int = _event_unit_idx(d, ["unit", "idx"])
			if _units.has(ri2):
				var re: Dictionary = _units[ri2]
				re["target_alpha"] = 0.0
				re["routing"] = true
				if effects_enabled:
					_spawn_dust_burst(_unit_anchor_px(re), 5)
		"retreat_failed":
			pass
		"rout":
			var ri3: int = _event_unit_idx(d, ["unit", "idx"])
			if _units.has(ri3):
				(_units[ri3] as Dictionary)["routing"] = true
			cue.emit("rout", {"idx": ri3})
		"blocked":
			pass
		"general_wounded":
			cue.emit("general_wounded", d.duplicate())
		_:
			pass


func _event_unit_idx(d: Dictionary, keys: Array) -> int:
	for k in keys:
		if d.has(k):
			var v: Variant = d.get(k)
			if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
				return int(v)
			if typeof(v) == TYPE_DICTIONARY:
				var sub: Dictionary = v
				for kk in ["idx", "index", "id"]:
					if sub.has(kk) and (typeof(sub.get(kk)) == TYPE_INT or typeof(sub.get(kk)) == TYPE_FLOAT):
						return int(sub.get(kk))
	return -1


## Posición normalizada de un evento: si trae [x,y] (claves `x`,`y`) los usa;
## si trae `from`/`to` como [x,y] los usa; si no, la posición de la unidad.
func _event_norm_pos(d: Dictionary, xy_keys: Array, fallback_idx: int) -> Vector2:
	if xy_keys.size() >= 2 and d.has(xy_keys[0]) and d.has(xy_keys[1]):
		var xv: Variant = d.get(xy_keys[0])
		var yv: Variant = d.get(xy_keys[1])
		if (typeof(xv) == TYPE_INT or typeof(xv) == TYPE_FLOAT) and (typeof(yv) == TYPE_INT or typeof(yv) == TYPE_FLOAT):
			return Vector2(clampf(float(xv), 0.0, 1.0), clampf(float(yv), 0.0, 1.0))
		if typeof(xv) == TYPE_ARRAY and (xv as Array).size() >= 2 and (typeof(yv) == TYPE_ARRAY):
			return Vector2(float((xv as Array)[0]), float((xv as Array)[1]))
		if typeof(xv) == TYPE_ARRAY and (xv as Array).size() >= 2:
			return Vector2(float((xv as Array)[0]), float((xv as Array)[1]))
	for key in ["pos", "position"]:
		if d.has(key):
			var pv: Variant = d.get(key)
			if typeof(pv) == TYPE_VECTOR2:
				return Vector2(clampf((pv as Vector2).x, 0.0, 1.0), clampf((pv as Vector2).y, 0.0, 1.0))
			if typeof(pv) == TYPE_ARRAY and (pv as Array).size() >= 2:
				return Vector2(float((pv as Array)[0]), float((pv as Array)[1]))
	if _units.has(fallback_idx):
		var e: Dictionary = _units[fallback_idx]
		return Vector2(float(e.get("tx", 0.5)), float(e.get("ty", 0.5)))
	return Vector2(0.5, 0.5)


func _start_track(e: Dictionary, track: Array, duration: float) -> void:
	var clean: Array = []
	for pv in track:
		if typeof(pv) == TYPE_ARRAY and (pv as Array).size() >= 3:
			var arr: Array = pv
			clean.append([float(arr[0]), clampf(float(arr[1]), 0.0, 1.0), clampf(float(arr[2]), 0.0, 1.0)])
		elif typeof(pv) == TYPE_DICTIONARY:
			var pd: Dictionary = pv
			if pd.has("t") and pd.has("x") and pd.has("y"):
				clean.append([float(pd.get("t", 0.0)), clampf(float(pd.get("x", 0.5)), 0.0, 1.0), clampf(float(pd.get("y", 0.5)), 0.0, 1.0)])
	if clean.is_empty():
		return
	clean.sort_custom(func(a: Variant, b: Variant) -> bool: return float((a as Array)[0]) < float((b as Array)[0]))
	if float((clean[0] as Array)[0]) > 0.001:
		clean.push_front([0.0, float(e.get("x", 0.5)), float(e.get("y", 0.5))])
	if float((clean[clean.size() - 1] as Array)[0]) <= 0.0001 and duration > 0.01:
		(clean[clean.size() - 1] as Array)[0] = duration
	e["track"] = clean
	e["track_start"] = _time


## Muestrea la trayectoria [t,x,y]; devuelve [x, y, t_final].
func _sample_track(track: Array, elapsed: float) -> Array:
	var n: int = track.size()
	if n == 0:
		return [0.5, 0.5, 0.0]
	var first: Array = track[0]
	var last: Array = track[n - 1]
	var last_t: float = float(last[0])
	if elapsed <= float(first[0]):
		return [float(first[1]), float(first[2]), last_t]
	if elapsed >= last_t:
		return [float(last[1]), float(last[2]), last_t]
	for i in range(n - 1):
		var a: Array = track[i]
		var b: Array = track[i + 1]
		var ta: float = float(a[0])
		var tb: float = float(b[0])
		if elapsed <= tb:
			var k: float = 0.0 if tb <= ta else (elapsed - ta) / (tb - ta)
			return [lerpf(float(a[1]), float(b[1]), k), lerpf(float(a[2]), float(b[2]), k), last_t]
	return [float(last[1]), float(last[2]), last_t]


# ---------------------------------------------------------------------------
# Partículas / VFX
# ---------------------------------------------------------------------------

func _unit_anchor_px(e: Dictionary) -> Vector2:
	return _project_unit(float(e.get("x", 0.5)), float(e.get("y", 0.5)))


func _spawn_dust_puff(pos: Vector2, vel: Vector2, life_mul: float = 1.0) -> void:
	if _particles.size() >= DUST_MAX:
		return
	var life: float = _rng.randf_range(0.55, 0.95) * life_mul
	_particles.append({
		"kind": "dust", "pos": pos, "vel": vel,
		"life": life, "max_life": life,
		"size": _rng.randf_range(10.0, 18.0), "size2": _rng.randf_range(30.0, 52.0),
		"color": Color(0.74 + _rng.randf_range(-0.06, 0.06), 0.66 + _rng.randf_range(-0.05, 0.05), 0.52 + _rng.randf_range(-0.05, 0.05), 0.38),
	})
	_stats["dust_emitted"] = int(_stats.get("dust_emitted", 0)) + 1


func _spawn_dust(e: Dictionary, speed: float, kind: String) -> void:
	var anchor: Vector2 = _unit_anchor_px(e)
	var s: float = _unit_scale * _depth(e)
	var lateral: float = _rng.randf_range(-44.0, 44.0) * s
	var base_pos: Vector2 = anchor + Vector2(lateral, _rng.randf_range(-16.0, 6.0) * s)
	var vx: float = -float((e.get("vel", Vector2.ZERO) as Vector2).x) * 900.0 + _rng.randf_range(-18.0, 18.0)
	var vy: float = _rng.randf_range(-26.0, -8.0)
	if kind == "cavalry":
		# Los cascos levantan más polvo: dos puffs por emisión y algo más altos.
		_spawn_dust_puff(base_pos, Vector2(vx, vy), 1.0)
		if not demo_mode and _particles.size() < DUST_MAX:
			_spawn_dust_puff(base_pos + Vector2(_rng.randf_range(-22.0, 22.0) * s, _rng.randf_range(-6.0, 6.0)), Vector2(vx * 0.8, vy * 1.2), 0.85)
	else:
		_spawn_dust_puff(base_pos, Vector2(vx, vy), 0.82 if kind == "infantry" else 0.72)


func _spawn_impact_burst(e: Dictionary, pos: Vector2) -> void:
	var s: float = _unit_scale * _depth(e)
	# Anillo de choque.
	_particles.append({"kind": "ring", "pos": pos, "vel": Vector2.ZERO, "life": 0.32, "max_life": 0.32, "size": 14.0 * s, "size2": 64.0 * s, "color": Color(1.0, 0.88, 0.62, 0.70)})
	# Chispas / polvo / astillas.
	for i in range(14):
		if _particles.size() >= SPARK_MAX + DUST_MAX:
			break
		var ang: float = _rng.randf_range(0.0, TAU)
		var speed: float = _rng.randf_range(60.0, 180.0) * s
		var life: float = _rng.randf_range(0.26, 0.52)
		_particles.append({
			"kind": "spark", "pos": pos + Vector2(_rng.randf_range(-26.0, 26.0), _rng.randf_range(-40.0, -6.0)) * s,
			"vel": Vector2(cos(ang), sin(ang) * 0.7 - 0.35) * speed,
			"life": life, "max_life": life,
			"size": _rng.randf_range(1.8, 3.6) * s, "size2": 0.0,
			"color": Color(1.0, _rng.randf_range(0.72, 0.92), _rng.randf_range(0.38, 0.62), 0.95),
		})
	for i in range(5):
		if _particles.size() >= DUST_MAX:
			break
		_spawn_dust_puff(pos + Vector2(_rng.randf_range(-30.0, 30.0), _rng.randf_range(-12.0, 8.0)) * s, Vector2(_rng.randf_range(-40.0, 40.0), _rng.randf_range(-30.0, -8.0)), 1.1)
	_stats["impact_bursts"] = int(_stats.get("impact_bursts", 0)) + 1


func _spawn_dust_burst(pos: Vector2, count: int) -> void:
	for i in range(count):
		if _particles.size() >= DUST_MAX:
			break
		_spawn_dust_puff(pos + Vector2(_rng.randf_range(-46.0, 46.0), _rng.randf_range(-14.0, 8.0)), Vector2(_rng.randf_range(-36.0, 36.0), _rng.randf_range(-30.0, -8.0)), 1.15)


func _spawn_volley(from_pos: Vector2, to_pos: Vector2, dur: float) -> void:
	var arrows: Array = []
	for i in range(7):
		arrows.append({
			"delay": _rng.randf_range(0.0, 0.22),
			"spread": Vector2(_rng.randf_range(-30.0, 30.0), _rng.randf_range(-26.0, 20.0)),
			"arc": _rng.randf_range(34.0, 86.0),
			"len": _rng.randf_range(10.0, 18.0),
		})
	_volleys.append({"from": from_pos + Vector2(0, -72.0), "to": to_pos + Vector2(0, -40.0), "t": 0.0, "dur": clampf(dur, 0.5, 0.8), "arrows": arrows})
	_stats["volleys"] = int(_stats.get("volleys", 0)) + 1


func _update_particles(dt: float) -> void:
	var i: int = 0
	while i < _particles.size():
		var p: Dictionary = _particles[i]
		p["life"] = float(p.get("life", 0.0)) - dt
		if float(p["life"]) <= 0.0:
			_particles.remove_at(i)
			continue
		var pos: Vector2 = p.get("pos", Vector2.ZERO)
		var vel: Vector2 = p.get("vel", Vector2.ZERO)
		if str(p.get("kind", "")) == "spark":
			vel.y += 240.0 * dt
			vel *= maxf(0.0, 1.0 - 2.4 * dt)
		elif str(p.get("kind", "")) == "dust":
			vel *= maxf(0.0, 1.0 - 1.8 * dt)
			vel.y -= 6.0 * dt
		p["pos"] = pos + vel * dt
		p["vel"] = vel
		i += 1
	i = 0
	while i < _volleys.size():
		var v: Dictionary = _volleys[i]
		v["t"] = float(v.get("t", 0.0)) + dt
		if float(v["t"]) >= float(v.get("dur", 0.6)):
			_volleys.remove_at(i)
			continue
		i += 1
	i = 0
	var any_flash: bool = false
	while i < _flashes.size():
		var f: Dictionary = _flashes[i]
		f["t"] = float(f.get("t", 0.0)) + dt
		if float(f["t"]) >= float(f.get("dur", MELEE_FLASH_TIME)):
			_flashes.remove_at(i)
			continue
		any_flash = true
		i += 1
	_melee_flash_active = any_flash
	# Impactos programados (demo / benchmark).
	i = 0
	while i < _scheduled.size():
		var s2: Dictionary = _scheduled[i]
		if _time >= float(s2.get("at", 0.0)):
			var idx: int = int(s2.get("idx", -1))
			if _units.has(idx):
				var e: Dictionary = _units[idx]
				var pos2: Vector2 = _unit_anchor_px(e)
				if str(s2.get("kind", "impact")) == "melee":
					_trigger_melee_flash(pos2 + Vector2(0, -20), 1.0)
					_start_shake()
					cue.emit("melee", {"idx": idx, "demo": true})
				else:
					_spawn_impact_burst(e, pos2)
					e["tick_t"] = MEMBER_TICK_TIME
					_last_impact_time = _time
					cue.emit("arrow_impact", {"idx": idx, "demo": true})
			_scheduled.remove_at(i)
			continue
		i += 1
	_stats["max_particles"] = maxi(int(_stats.get("max_particles", 0)), _particles.size())


func _update_demo(_dt: float) -> void:
	if not demo_mode or not effects_enabled:
		return
	if _time >= _next_demo_effect and _unit_order.size() >= 2:
		_next_demo_effect = _time + 0.8
		trigger_demo_effect()


# ---------------------------------------------------------------------------
# Dibujo
# ---------------------------------------------------------------------------

func _draw() -> void:
	if _stage.size.x < 8.0 or _stage.size.y < 8.0:
		_update_stage()
		if _stage.size.x < 8.0:
			return
	# Marco / fondo del campo.
	draw_style_box(_box(Color("#0c161f"), Color("#31485a"), 2, 14), _stage.grow(8.0))
	# Tiles en perspectiva.
	var drew_tiles: bool = false
	if not _tiles.is_empty():
		for tv in _tiles:
			var t: Dictionary = tv
			var tex: Texture2D = t.get("texture", null) as Texture2D
			if tex == null:
				continue
			var c: float = float(t.get("col", 0))
			var r: float = float(t.get("row", 0))
			var p_tl: Vector2 = _project(c / float(maxi(_cols, 1)), r / float(maxi(_rows, 1)))
			var p_tr: Vector2 = _project((c + 1.0) / float(maxi(_cols, 1)), r / float(maxi(_rows, 1)))
			var p_br: Vector2 = _project((c + 1.0) / float(maxi(_cols, 1)), (r + 1.0) / float(maxi(_rows, 1)))
			var p_bl: Vector2 = _project(c / float(maxi(_cols, 1)), (r + 1.0) / float(maxi(_rows, 1)))
			_draw_textured_quad(tex, p_tl, p_tr, p_br, p_bl)
			drew_tiles = true
	if not drew_tiles:
		# Campo procedural si no hay tiles (o faltan texturas).
		draw_colored_polygon(PackedVector2Array([_project(0, 0), _project(1, 0), _project(1, 1), _project(0, 1)]), Color("#233a2a"))
		draw_colored_polygon(PackedVector2Array([_project(0.1, 0.1), _project(0.9, 0.1), _project(0.85, 0.9), _project(0.15, 0.9)]), Color("#2d4935"))
	# Oscurecido atmosférico: más lejos = más apagado + viñeta lateral.
	var far_col: Color = Color(0.03, 0.06, 0.09, 0.34)
	var near_col: Color = Color(0.03, 0.06, 0.09, 0.02)
	draw_polygon(
		PackedVector2Array([_project(0, 0), _project(1, 0), _project(1, 1), _project(0, 1)]),
		PackedColorArray([far_col, far_col, near_col, near_col])
	)
	# Línea de horizonte sutil.
	var horizon_a: Vector2 = _project(0, 0)
	var horizon_b: Vector2 = _project(1, 0)
	draw_line(horizon_a, horizon_b, Color(0, 0, 0, 0.35), 3.0)
	draw_line(horizon_a + Vector2(0, 3), horizon_b + Vector2(0, 3), Color(0.8, 0.72, 0.55, 0.10), 1.0)

	# --- polvo bajo las unidades
	for pv in _particles:
		var p: Dictionary = pv
		if str(p.get("kind", "")) == "dust":
			_draw_dust(p)

	# --- unidades ordenadas por profundidad (Y)
	var sorted: Array = []
	for idx_v in _unit_order:
		var e: Dictionary = _units[idx_v]
		if bool(e.get("gone", false)) or float(e.get("alpha", 1.0)) <= 0.04:
			continue
		sorted.append(e)
	sorted.sort_custom(func(a: Variant, b: Variant) -> bool:
		var da: float = float((a as Dictionary).get("y", 0.5))
		var db: float = float((b as Dictionary).get("y", 0.5))
		if absf(da - db) > 0.0001:
			return da < db
		return int((a as Dictionary).get("idx", 0)) < int((b as Dictionary).get("idx", 0)))

	for ev in sorted:
		var e2: Dictionary = ev
		_draw_unit(e2)

	# --- chispas / anillos / voleas / flash de acero
	# Las chispas y las flechas se agrupan en `draw_multiline` (1 llamada por
	# pasada) para que los VFX no penalicen los draw calls del campo.
	var spark_pts: PackedVector2Array = PackedVector2Array()
	for pv2 in _particles:
		var p2: Dictionary = pv2
		var k: String = str(p2.get("kind", ""))
		if k == "spark":
			var life_s: float = maxf(float(p2.get("life", 0.0)), 0.0)
			var max_life_s: float = maxf(float(p2.get("max_life", 1.0)), 0.001)
			var ts: float = clampf(life_s / max_life_s, 0.0, 1.0)
			var pos_s: Vector2 = p2.get("pos", Vector2.ZERO) + _shake_off
			var vel_s: Vector2 = p2.get("vel", Vector2.ZERO)
			var size_s: float = maxf(1.2, float(p2.get("size", 2.5)) * ts)
			var tail_s: Vector2 = pos_s - vel_s.normalized() * size_s * 3.4 if vel_s.length() > 0.01 else pos_s - Vector2(0, size_s)
			spark_pts.append(tail_s)
			spark_pts.append(pos_s)
		elif k == "ring":
			_draw_ring(p2)
	if spark_pts.size() >= 2:
		draw_multiline(spark_pts, Color(1.0, 0.84, 0.52, 0.92), 2.4, true)
	_draw_volleys_batched()
	for fv in _flashes:
		_draw_melee_flash(fv)
	# Velo de selección sutil en los bordes del campo (sin rejilla).
	draw_rect(Rect2(_stage.position, _stage.size), Color(0.88, 0.74, 0.46, 0.16), false, 1.5)


func _box(bg: Color, border: Color, border_w: int, radius: int) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	return sb


func _draw_textured_quad(tex: Texture2D, p_tl: Vector2, p_tr: Vector2, p_br: Vector2, p_bl: Vector2) -> void:
	# Expandir ~0.8 px hacia fuera para evitar costuras entre tiles vecinos.
	var center: Vector2 = (p_tl + p_tr + p_br + p_bl) * 0.25
	var pts: PackedVector2Array = PackedVector2Array([
		_expand(p_tl, center), _expand(p_tr, center), _expand(p_br, center), _expand(p_bl, center),
	])
	var uvs: PackedVector2Array = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	var cols: PackedColorArray = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 1)])
	RenderingServer.canvas_item_add_triangle_array(
		get_canvas_item(),
		PackedInt32Array([0, 1, 2, 0, 2, 3]),
		pts, cols, uvs,
		PackedInt32Array(), PackedFloat32Array(), tex.get_rid()
	)


func _expand(p: Vector2, center: Vector2) -> Vector2:
	var d: Vector2 = p - center
	var l: float = d.length()
	if l < 0.001:
		return p
	return p + d / l * 0.8


func _draw_unit(e: Dictionary) -> void:
	var idx: int = int(e.get("idx", 0))
	var alpha: float = clampf(float(e.get("alpha", 1.0)), 0.0, 1.0)
	if alpha <= 0.04:
		return
	var anchor: Vector2 = _unit_anchor_px(e)
	var s: float = _unit_scale * _depth(e)
	var side: String = str(e.get("side", "attacker"))
	var face: float = float(e.get("face", 1.0))
	var alive: bool = bool(e.get("alive", true))
	var anim_name: String = str(e.get("anim_name", "idle"))
	var frames: Array = (e.get("anim_data", {}) as Dictionary).get("frames", []) if typeof((e.get("anim_data", {}) as Dictionary).get("frames", [])) == TYPE_ARRAY else []
	var anim_dict: Dictionary = (e.get("anim_data", {}) as Dictionary).get("anim", {}) if typeof((e.get("anim_data", {}) as Dictionary).get("anim", {})) == TYPE_DICTIONARY else {}
	var member_count: int = 0
	if alive and not bool(e.get("retreated", false)):
		member_count = clampi(int(ceil(float(int(e.get("members", 0))) / float(BATTALION_SIZE) * float(MAX_FOLLOWERS))), 0, MAX_FOLLOWERS)
	# Sombra colectiva (elipse) bajo la formación.
	_draw_shadow(anchor + Vector2(0, 2.0 * s), 64.0 * s, 20.0 * s, 0.34 * alpha)
	# Anillo de selección.
	if idx == _selected_idx and alive and not bool(e.get("retreated", false)):
		_draw_selection_ring(anchor + Vector2(0, 4.0 * s), 64.0 * s, 0.95 * alpha)
	# Orden de dibujo: seguidores de atrás (y menor) a delante + líder al final.
	var slots: Array = e.get("slots", []) if typeof(e.get("slots", [])) == TYPE_ARRAY else []
	var draw_list: Array = []
	for k in range(mini(member_count, slots.size())):
		var slot: Dictionary = slots[k]
		var off: Vector2 = slot.get("off", Vector2.ZERO) * s
		draw_list.append({"off": off, "height": 86.0 * s, "phase": float(slot.get("phase", 0.0)), "leader": false})
	draw_list.append({"off": Vector2(0.0, 16.0 * s), "height": 118.0 * s, "phase": 0.0, "leader": true})
	draw_list.sort_custom(func(a: Variant, b: Variant) -> bool:
		var oa: Vector2 = (a as Dictionary).get("off", Vector2.ZERO)
		var ob: Vector2 = (b as Dictionary).get("off", Vector2.ZERO)
		if absf(oa.y - ob.y) < 0.001:
			return not bool((a as Dictionary).get("leader", false))
		return oa.y < ob.y)
	# Jitter de respiración muy leve mientras está en idle, para dar vida.
	var breathe: float = sin(_time * 2.1 + float(idx) * 1.3) * 1.2 * s
	var death_fade: float = 1.0
	if not alive and anim_name == "death":
		var death_elapsed: float = _time - float(e.get("death_first_time", _time))
		death_fade = clampf(1.0 - maxf(0.0, death_elapsed - 0.55) / 1.4, 0.35, 1.0)
		alpha *= death_fade
	for dv in draw_list:
		var d: Dictionary = dv
		var off2: Vector2 = d.get("off", Vector2.ZERO)
		var base_pos: Vector2 = anchor + off2 + Vector2(0, breathe if float(d.get("phase", 0.0)) == 0.0 else 0.0)
		if frames.is_empty():
			_draw_fallback_soldier(base_pos, float(d.get("height", 86.0)), face, side, alpha, bool(d.get("leader", false)))
			continue
		var anim_indices: Array = anim_dict.get(anim_name, []) if typeof(anim_dict.get(anim_name, [])) == TYPE_ARRAY else []
		if anim_indices.is_empty():
			anim_indices = anim_dict.get("idle", []) if typeof(anim_dict.get("idle", [])) == TYPE_ARRAY else []
		if anim_indices.is_empty():
			continue
		var phase: float = float(d.get("phase", 0.0))
		var fi: int = 0
		if not alive and anim_name == "death" and bool(anim_dict.get("death_hold", true)):
			var death_elapsed2: float = _time - float(e.get("death_first_time", _time))
			var fps_d: float = maxf(float(anim_dict.get("fps_death", 6.0)), 0.1)
			if death_elapsed2 >= float(anim_indices.size()) / fps_d:
				fi = anim_indices.size() - 1
			else:
				fi = int(death_elapsed2 * fps_d + phase * 0.35) % anim_indices.size()
		elif anim_name == "idle":
			# Respiración: alterna idle 1/2 con desfase por miembro.
			var fps_i: float = maxf(float(anim_dict.get("fps", 6.0)), 0.1)
			fi = int(float(e.get("anim_t", 0.0)) * fps_i + phase * float(anim_indices.size()) + 0.5) % anim_indices.size()
		else:
			var fps2: float = maxf(float(anim_dict.get("fps", 6.0)), 0.1)
			if anim_name == "attack":
				fps2 = maxf(float(anim_dict.get("fps_attack", 9.0)), 0.1)
			elif anim_name == "impact":
				fps2 = maxf(float(anim_dict.get("fps_impact", 8.0)), 0.1)
			elif anim_name == "march":
				fps2 = maxf(float(anim_dict.get("fps_march", anim_dict.get("fps", 6.0))), 0.1)
			fi = int(float(e.get("anim_t", 0.0)) * fps2 + phase * float(anim_indices.size())) % anim_indices.size()
		var frame_no: int = clampi(int(anim_indices[fi]), 0, frames.size() - 1)
		var tex: Texture2D = frames[frame_no] as Texture2D
		if tex == null:
			continue
		# Sprites algo más luminosos al atacar/impactar para leer la acción.
		var mod: Color = Color(1, 1, 1, alpha)
		if anim_name == "attack":
			mod = Color(1.0, 0.97, 0.9, alpha)
		elif anim_name == "impact":
			mod = Color(1.0, 0.82, 0.74, alpha)
		elif not alive:
			mod = Color(0.86, 0.86, 0.86, alpha)
		elif bool(e.get("retreated", false)):
			mod = Color(0.9, 0.9, 0.9, alpha)
		_draw_sprite(tex, base_pos, float(d.get("height", 86.0)), face, mod, bool(d.get("leader", false)), side)


func _draw_sprite(tex: Texture2D, bottom_center: Vector2, h: float, face: float, mod: Color, leader: bool, side: String) -> void:
	var tex_size: Vector2 = tex.get_size()
	if tex_size.y <= 0.0:
		return
	var w: float = h * tex_size.x / tex_size.y
	draw_set_transform(bottom_center, 0.0, Vector2(face, 1.0))
	draw_texture_rect(tex, Rect2(-w * 0.5, -h, w, h), false, mod)
	if leader:
		# Pequeño estandarte del bando para distinguir al líder del batallón.
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		_draw_banner(bottom_center + Vector2(-w * 0.30 * face, -h * 0.96), h, mod, side)
	else:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_banner(pos: Vector2, h: float, mod: Color, side: String) -> void:
	var pole_h: float = h * 0.42
	draw_line(pos, pos + Vector2(0, -pole_h), Color(0.22, 0.17, 0.11, mod.a), 2.0)
	var flag_dir: float = 1.0
	var flag_col: Color = Color(0.34, 0.52, 0.86, mod.a * 0.95) if side == "attacker" else Color(0.78, 0.32, 0.28, mod.a * 0.95)
	draw_colored_polygon(PackedVector2Array([
		pos + Vector2(0, -pole_h), pos + Vector2(flag_dir * h * 0.26, -pole_h + h * 0.07),
		pos + Vector2(flag_dir * h * 0.26, -pole_h + h * 0.24), pos + Vector2(0, -pole_h + h * 0.20),
	]), flag_col)


func _draw_shadow(center: Vector2, rx: float, ry: float, alpha: float) -> void:
	draw_set_transform(center, 0.0, Vector2(1.0, ry / maxf(rx, 0.001)))
	draw_circle(Vector2.ZERO, rx, Color(0.0, 0.0, 0.0, alpha))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_selection_ring(center: Vector2, radius: float, alpha: float) -> void:
	draw_set_transform(center, 0.0, Vector2(1.0, 0.36))
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 32, Color(0.94, 0.77, 0.45, alpha), 4.0, true)
	draw_arc(Vector2.ZERO, radius * 0.86, 0.0, TAU, 28, Color(0.94, 0.77, 0.45, alpha * 0.35), 7.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_fallback_soldier(bottom_center: Vector2, h: float, face: float, side: String, alpha: float, leader: bool) -> void:
	var w: float = h * 0.42
	var body_col: Color = Color(0.35, 0.5, 0.82, alpha) if side == "attacker" else Color(0.78, 0.33, 0.28, alpha)
	draw_set_transform(bottom_center, 0.0, Vector2(face, 1.0))
	draw_rect(Rect2(-w * 0.5, -h, w, h), body_col)
	draw_circle(Vector2(0, -h * 0.86), w * 0.42, Color(0.92, 0.8, 0.66, alpha))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if leader:
		_draw_banner(bottom_center + Vector2(-w * 0.3 * face, -h * 0.96), h, Color(1, 1, 1, alpha), side)


func _draw_dust(p: Dictionary) -> void:
	if _dust_tex == null:
		return
	var life: float = maxf(float(p.get("life", 0.0)), 0.0)
	var max_life: float = maxf(float(p.get("max_life", 1.0)), 0.001)
	var t: float = clampf(life / max_life, 0.0, 1.0)
	var age: float = 1.0 - t
	var size: float = lerpf(float(p.get("size2", 40.0)), float(p.get("size", 12.0)), t)
	var col: Color = p.get("color", Color(0.7, 0.65, 0.55, 0.35))
	col.a *= pow(t, 0.9) * 0.95
	var pos: Vector2 = p.get("pos", Vector2.ZERO) + _shake_off
	draw_texture_rect(_dust_tex, Rect2(pos - Vector2(size, size) * 0.5, Vector2(size, size)), false, col)


func _draw_ring(p: Dictionary) -> void:
	var life: float = maxf(float(p.get("life", 0.0)), 0.0)
	var max_life: float = maxf(float(p.get("max_life", 0.5)), 0.001)
	var t: float = clampf(life / max_life, 0.0, 1.0)
	var age: float = 1.0 - t
	var radius: float = lerpf(float(p.get("size", 10.0)), float(p.get("size2", 60.0)), age)
	var col: Color = p.get("color", Color(1, 0.9, 0.7, 0.6))
	col.a *= t
	var pos: Vector2 = p.get("pos", Vector2.ZERO) + _shake_off
	draw_set_transform(pos, 0.0, Vector2(1.0, 0.55))
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 26, col, maxf(1.5, 4.0 * t), true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_volleys_batched() -> void:
	var trail_pts: PackedVector2Array = PackedVector2Array()
	var shaft_pts: PackedVector2Array = PackedVector2Array()
	for vv in _volleys:
		var v: Dictionary = vv
		var t: float = float(v.get("t", 0.0))
		var dur: float = maxf(float(v.get("dur", 0.65)), 0.01)
		var from_pos: Vector2 = v.get("from", Vector2.ZERO)
		var to_pos: Vector2 = v.get("to", Vector2.ZERO)
		var arrows: Array = v.get("arrows", []) if typeof(v.get("arrows", [])) == TYPE_ARRAY else []
		var dir: Vector2 = to_pos - from_pos
		var travel: float = maxf(dir.length(), 1.0)
		var dir_n: Vector2 = dir / travel
		var perp: Vector2 = Vector2(-dir_n.y, dir_n.x)
		for av in arrows:
			var a: Dictionary = av
			var delay: float = float(a.get("delay", 0.0))
			var tt: float = (t - delay) / maxf(dur - 0.22, 0.05)
			if tt < 0.0 or tt > 1.0:
				continue
			var eased: float = tt * tt * (3.0 - 2.0 * tt)
			var spread: Vector2 = a.get("spread", Vector2.ZERO)
			var arc: float = float(a.get("arc", 50.0))
			var pos: Vector2 = from_pos + dir * eased + spread * (0.35 + 0.65 * eased) + Vector2(0, -sin(eased * PI) * arc) + _shake_off
			var len_px: float = float(a.get("len", 14.0))
			trail_pts.append(pos - dir_n * len_px * 2.8)
			trail_pts.append(pos)
			shaft_pts.append(pos - dir_n * len_px)
			shaft_pts.append(pos)
			# Puntas (dos barbas) en la misma pasada.
			shaft_pts.append(pos)
			shaft_pts.append(pos - dir_n * len_px * 0.85 + perp * len_px * 0.55)
			shaft_pts.append(pos)
			shaft_pts.append(pos - dir_n * len_px * 0.85 - perp * len_px * 0.55)
	if trail_pts.size() >= 2:
		draw_multiline(trail_pts, Color(0.92, 0.88, 0.74, 0.22), 2.0, true)
	if shaft_pts.size() >= 2:
		draw_multiline(shaft_pts, Color(0.98, 0.93, 0.78, 0.95), 2.6, true)


func _draw_melee_flash(f: Dictionary) -> void:
	var t: float = float(f.get("t", 0.0))
	var dur: float = maxf(float(f.get("dur", MELEE_FLASH_TIME)), 0.001)
	var p: float = clampf(1.0 - t / dur, 0.0, 1.0)
	var strength: float = float(f.get("strength", 1.0))
	var pos: Vector2 = f.get("pos", Vector2.ZERO) + _shake_off
	var radius: float = (34.0 + 26.0 * (1.0 - p)) * strength
	# Destello central acero/blanco.
	draw_set_transform(pos, 0.0, Vector2(1.0, 0.72))
	draw_circle(Vector2.ZERO, radius * 0.66, Color(1.0, 0.99, 0.94, 0.36 * p))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_circle(pos, radius * 0.36, Color(0.95, 0.98, 1.0, 0.70 * p))
	# 8 destellos radiales (hojas de acero) en una sola pasada multilínea.
	var lines: PackedVector2Array = PackedVector2Array()
	for k in range(8):
		var ang: float = float(k) * TAU / 8.0 + 0.35
		var inner: Vector2 = pos + Vector2(cos(ang), sin(ang) * 0.72) * radius * 0.28
		var outer: Vector2 = pos + Vector2(cos(ang), sin(ang) * 0.72) * radius * (1.15 + 0.25 * float(k % 2))
		lines.append(inner)
		lines.append(outer)
	if lines.size() >= 2:
		draw_multiline(lines, Color(0.95, 0.98, 1.0, 0.92 * p), 3.4, true)
	draw_arc(pos, radius * 0.95, 0.0, TAU, 28, Color(1.0, 0.98, 0.9, 0.75 * p), 2.5, true)


func _make_dust_texture() -> Texture2D:
	var n: int = DUST_TEXTURE_SIZE
	var img: Image = Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in range(n):
		for x in range(n):
			var uv: Vector2 = (Vector2(float(x) + 0.5, float(y) + 0.5) / float(n)) * 2.0 - Vector2.ONE
			var d: float = uv.length()
			var falloff: float = clampf(1.0 - d, 0.0, 1.0)
			falloff = falloff * falloff * (3.0 - 2.0 * falloff)
			var ang: float = atan2(uv.y, uv.x)
			var lobes: float = 0.82 + 0.12 * sin(ang * 3.0 + 0.9) * sin(ang * 4.0 - 0.5)
			var a: float = clampf((falloff - (1.0 - lobes)) / maxf(lobes, 0.05), 0.0, 1.0)
			var grain: float = 0.04 * sin(uv.x * 9.0 + uv.y * 5.0 + 0.6)
			var shade: float = clampf(0.86 + 0.12 * falloff + grain, 0.0, 1.0)
			img.set_pixel(x, y, Color(shade, shade, shade, a))
	return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------------------
# Sprites / definiciones
# ---------------------------------------------------------------------------

func _unit_def(unit_id: String) -> Dictionary:
	if _unit_defs.has(unit_id):
		return _unit_defs[unit_id]
	var def: Dictionary = {}
	if _mil != null and _mil.has_method("get_unit"):
		var v: Variant = _mil.call("get_unit", unit_id)
		if typeof(v) == TYPE_DICTIONARY:
			def = v
	_unit_defs[unit_id] = def
	return def


func _classify(def: Dictionary) -> String:
	var t: String = str(def.get("type", "")).to_lower()
	if t.contains("cavalry") or t.contains("caballer"):
		return "cavalry"
	if t.contains("ranged") or t == "artillery" or t == "special":
		return "ranged"
	return "infantry"


func _anim_for(unit_id: String) -> Dictionary:
	if _anim_cache.has(unit_id):
		return _anim_cache[unit_id]
	var def: Dictionary = _unit_def(unit_id)
	var sheet: Dictionary = def.get("sprite_sheet", {}) if typeof(def.get("sprite_sheet", {})) == TYPE_DICTIONARY else {}
	var paths: Array = sheet.get("frames", []) if typeof(sheet.get("frames", [])) == TYPE_ARRAY else []
	var frames: Array = []
	for pv in paths:
		var path: String = str(pv)
		if path != "" and ResourceLoader.exists(path):
			var tex: Texture2D = load(path) as Texture2D
			if tex != null:
				frames.append(tex)
		elif path != "" and FileAccess.file_exists(path):
			var tex2: Texture2D = load(path) as Texture2D
			if tex2 != null:
				frames.append(tex2)
	var anim: Dictionary = sheet.get("anim", {}) if typeof(sheet.get("anim", {})) == TYPE_DICTIONARY else {}
	var data: Dictionary = {
		"frames": frames, "anim": anim,
		"fps": float(anim.get("fps", 6.0)), "fps_attack": float(anim.get("fps_attack", 9.0)),
		"fps_impact": float(anim.get("fps_impact", 8.0)), "fps_death": float(anim.get("fps_death", 6.0)),
		"size": sheet.get("size", [64, 64]),
	}
	_anim_cache[unit_id] = data
	return data


func _frame_texture(e: Dictionary, anim_name: String, frame_pos: int) -> Texture2D:
	var anim_data: Dictionary = e.get("anim_data", {})
	var frames: Array = anim_data.get("frames", []) if typeof(anim_data.get("frames", [])) == TYPE_ARRAY else []
	var anim: Dictionary = anim_data.get("anim", {}) if typeof(anim_data.get("anim", {})) == TYPE_DICTIONARY else {}
	var indices: Array = anim.get(anim_name, []) if typeof(anim.get(anim_name, [])) == TYPE_ARRAY else []
	if indices.is_empty():
		indices = anim.get("idle", []) if typeof(anim.get("idle", [])) == TYPE_ARRAY else []
	if indices.is_empty() or frames.is_empty():
		return null
	var pick: int = clampi(int(indices[clampi(frame_pos, 0, indices.size() - 1)]), 0, frames.size() - 1)
	return frames[pick] as Texture2D


func _unit_name(unit_id: String) -> String:
	if _mil != null and _mil.has_method("get_unit_name"):
		return str(_mil.call("get_unit_name", unit_id))
	return unit_id


func _text(key: String, vars: Dictionary = {}) -> String:
	if _mil != null and _mil.has_method("text"):
		return str(_mil.call("text", key, vars))
	return key


## QA: estado resumido del campo para métricas.
func get_field_report() -> Dictionary:
	var unit_list: Array = []
	for idx_v in _unit_order:
		var e: Dictionary = _units[idx_v]
		unit_list.append({
			"idx": int(e.get("idx", 0)), "side": str(e.get("side", "")), "unit_id": str(e.get("unit_id", "")),
			"kind": str(e.get("kind", "")), "members": int(e.get("members", 0)), "alive": bool(e.get("alive", true)),
			"retreated": bool(e.get("retreated", false)), "anim": str(e.get("anim_name", "")),
			"x": float(e.get("x", 0.5)), "y": float(e.get("y", 0.5)), "target_x": float(e.get("tx", 0.5)), "target_y": float(e.get("ty", 0.5)),
			"shown_members": clampi(int(ceil(float(int(e.get("members", 0))) / float(BATTALION_SIZE) * float(MAX_FOLLOWERS))), 0, MAX_FOLLOWERS) if bool(e.get("alive", true)) else 0,
		})
	return {
		"tiles": _tiles.size(), "cols": _cols, "rows": _rows, "units": unit_list,
		"stage": [_stage.position.x, _stage.position.y, _stage.size.x, _stage.size.y],
		"unit_scale": _unit_scale, "has_unit_xy": _has_unit_xy,
		"coord_space": [_coord_space.x, _coord_space.y], "grid_space": _unit_xy_grid_space,
		"stats": get_stats(),
	}
