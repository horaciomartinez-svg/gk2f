class_name TurnEngine
extends Node
## Motor de turno GK2F (autoload `Engine`).
##
## El autoload se llama literalmente `Engine`, pero el identificador global
## `Engine` pertenece a la clase nativa de Godot; por eso los scripts usan
## `get_node("/root/Engine")`. No se renombra el autoload.

const BULLETIN_PATH := "res://data/bulletin_texts.json"
const AUTOSAVE_SLOT := "autosave"

const TINT_SPRING := Color(0.55, 0.84, 0.65, 0.12)
const TINT_SUMMER := Color(1.0, 0.78, 0.35, 0.12)
const TINT_AUTUMN := Color(0.92, 0.54, 0.28, 0.12)
const TINT_WINTER := Color(0.52, 0.72, 0.96, 0.12)

const SEASON_NAMES := {
	1: "Primavera",
	2: "Verano",
	3: "Otoño",
	4: "Invierno",
}

var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _game_started: bool = false
var _bulletin_texts: Dictionary = {}


func _ready() -> void:
	_load_bulletin_texts()


func _load_bulletin_texts() -> void:
	if not FileAccess.file_exists(BULLETIN_PATH):
		push_error("TurnEngine: falta %s" % BULLETIN_PATH)
		_bulletin_texts = {}
		return
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(BULLETIN_PATH))
	if typeof(raw) == TYPE_DICTIONARY:
		_bulletin_texts = raw
	else:
		push_error("TurnEngine: JSON inválido en %s" % BULLETIN_PATH)
		_bulletin_texts = {}


func _state() -> GameState:
	return get_node("/root/State") as GameState


## R5: `ai_only_value = true` inicia una simulación sin jugador en la que las
## 14 facciones (incluida `faction_id`) se comportan como IA (ver
## `GameState.ai_only`). El harness R5 la usa para la simulación de 100 años.
func start_new_game(faction_id: String = "francia", seed_value: int = 1337, difficulty_value: String = "principiante", ai_only_value: bool = false) -> void:
	var state: GameState = _state()
	state.new_game(faction_id, seed_value, difficulty_value, ai_only_value)
	_reset_rng(state.seed)
	_game_started = true
	begin_turn()


func on_state_loaded() -> void:
	var state: GameState = _state()
	if state.rng_state != "":
		rng.seed = state.seed
		rng.state = int(state.rng_state)
	else:
		# Saves v1 (o anteriores): sin estado de RNG persistido, se re-siembra.
		_reset_rng(state.seed)
	_game_started = true


func _reset_rng(seed_value: int) -> void:
	var state: GameState = _state()
	rng.seed = seed_value
	state.rng_state = str(rng.state)
	state.rng_position = 0


## Extrae un float [0, 1) del RNG persistido. Cada llamada actualiza
## State.rng_state/rng_position, de modo que save→load continúa la secuencia.
func rng_float() -> float:
	var state: GameState = _state()
	if state.rng_state == "":
		_reset_rng(state.seed)
	else:
		rng.state = int(state.rng_state)
	var value: float = rng.randf()
	state.rng_state = str(rng.state)
	state.rng_position += 1
	return value


func rng_int_range(from_value: int, to_value: int) -> int:
	var state: GameState = _state()
	if state.rng_state == "":
		_reset_rng(state.seed)
	else:
		rng.state = int(state.rng_state)
	var value: int = rng.randi_range(from_value, to_value)
	state.rng_state = str(rng.state)
	state.rng_position += 1
	return value


func begin_turn() -> void:
	var state: GameState = _state()
	state.used_orders = {}
	state.pg_spent = 0
	state.order_log = []
	var economy: EconomySystem = get_node_or_null("/root/Economy") as EconomySystem
	if economy != null and state.is_campaign:
		economy.reset_quarter_ledger()
	var military: MilitarySystem = get_node_or_null("/root/Military") as MilitarySystem
	if military != null and state.is_campaign:
		military.on_turn_begin()
	# R4: gating limpio y eventos del trimestre para Familia y Diplomacia.
	var family_node: Node = get_node_or_null("/root/Family")
	if family_node != null and state.is_campaign and family_node.has_method("on_turn_begin"):
		family_node.call("on_turn_begin")
	var diplomacy_node: Node = get_node_or_null("/root/Diplomacy")
	if diplomacy_node != null and state.is_campaign and diplomacy_node.has_method("on_turn_begin"):
		diplomacy_node.call("on_turn_begin")


func get_season_name(season_number: int = -1) -> String:
	var number: int = season_number
	if number < 0:
		number = _state().quarter
	if not SEASON_NAMES.has(number):
		push_error("TurnEngine: trimestre inválido %d" % number)
		return ""
	return str(SEASON_NAMES[number])


func get_season_label() -> String:
	var state: GameState = _state()
	return "%s %d" % [get_season_name(state.quarter), state.year]


func get_season_tint() -> Color:
	return get_season_tint_for(_state().quarter)


func get_season_tint_for(season_number: int) -> Color:
	match season_number:
		1:
			return TINT_SPRING
		2:
			return TINT_SUMMER
		3:
			return TINT_AUTUMN
		4:
			return TINT_WINTER
		_:
			return Color(0, 0, 0, 0)


static func calculate_pg(prestige_value: int, bonus: int = 0, penalties: int = 0) -> int:
	return 30 + int(floorf(float(prestige_value) / 10.0)) + bonus - penalties


func get_pg_max() -> int:
	var state: GameState = _state()
	var total: int = calculate_pg(state.prestige, state.pg_bonus, state.pg_penalties)
	# R4: apoyo popular bajo (< 25) penaliza los PG máximos (tabla en diplomacy.json).
	if state.is_campaign:
		var dip: Node = get_node_or_null("/root/Diplomacy")
		if dip != null and dip.has_method("get_support_pg_penalty"):
			total = maxi(1, total - int(dip.call("get_support_pg_penalty", state.player_faction)))
	return total


func get_pg_remaining() -> int:
	var state: GameState = _state()
	return maxi(0, get_pg_max() - state.pg_spent)


func get_hud_text() -> String:
	var state: GameState = _state()
	return "%s — Tesoro: %d oro — PG: %d/%d" % [
		get_season_label(),
		state.treasury,
		get_pg_remaining(),
		get_pg_max(),
	]


func is_order_used(order_id: String) -> bool:
	var state: GameState = _state()
	return bool(state.used_orders.get(order_id, false))


func can_use_order(order_id: String) -> bool:
	return order_id != "" and not is_order_used(order_id)


func can_issue_order(order_id: String, pg_cost: int) -> bool:
	return can_use_order(order_id) and pg_cost >= 0 and pg_cost <= get_pg_remaining()


func issue_order(order_id: String, pg_cost: int, label: String) -> bool:
	if not can_issue_order(order_id, pg_cost):
		return false
	var state: GameState = _state()
	state.used_orders[order_id] = true
	state.pg_spent += pg_cost
	state.order_log.append({
		"id": order_id,
		"label": label,
		"pg_cost": pg_cost,
	})
	return true


func get_turn_order_log() -> Array:
	return _state().order_log.duplicate(true)


func end_turn() -> Dictionary:
	var state: GameState = _state()
	if not _game_started or not state.has_game:
		push_error("TurnEngine: no hay partida iniciada")
		return {}
	if _bulletin_texts.is_empty():
		_load_bulletin_texts()
	var resolved_year: int = state.year
	var resolved_quarter: int = state.quarter
	var resolved_label: String = get_season_label()
	var faction_name: String = state.get_faction_name(state.player_faction)
	var order_labels: Array[String] = []
	for item in state.order_log:
		if typeof(item) == TYPE_DICTIONARY:
			var entry: Dictionary = item
			order_labels.append(str(entry.get("label", entry.get("id", "Orden"))))
	var order_summary: String = "Sin órdenes este trimestre."
	if not order_labels.is_empty():
		order_summary = "Órdenes: %s." % ", ".join(order_labels)
	# R2: resolver la economía antes de construir el boletín (sin Economy o en
	# partidas de muestra R1 se conserva el camino R1).
	var economy: EconomySystem = get_node_or_null("/root/Economy") as EconomySystem
	var military: MilitarySystem = get_node_or_null("/root/Military") as MilitarySystem
	# R3: si quedara una batalla táctica activa al cerrar el trimestre, se
	# auto-resuelve para no dejar estado militar inconsistente.
	if military != null and state.is_campaign and military.has_active_battle():
		military.tactical_auto_resolve()
	var econ_result: Dictionary = {}
	if economy != null and state.is_campaign:
		econ_result = economy.resolve_quarter()
	var mil_result: Dictionary = {}
	var mil_annual: Array = []
	if military != null and state.is_campaign:
		mil_result = military.resolve_quarter()
		econ_result["military"] = mil_result
	# R4: Familia (eventos anuales en Q4 con el RNG persistido) y Diplomacia
	# (apoyo, tratados, tributos, IA diplomática y de gobierno). Determinista
	# salvo los eventos familiares, que usan Engine.rng.
	var family: Node = get_node_or_null("/root/Family")
	var diplomacy: Node = get_node_or_null("/root/Diplomacy")
	var fam_result: Dictionary = {}
	var dip_result: Dictionary = {}
	if family != null and state.is_campaign and family.has_method("resolve_quarter"):
		fam_result = family.call("resolve_quarter")
		econ_result["family"] = fam_result
	if diplomacy != null and state.is_campaign and diplomacy.has_method("resolve_quarter"):
		dip_result = diplomacy.call("resolve_quarter", econ_result)
		econ_result["diplomacy"] = dip_result
	if economy != null and state.is_campaign:
		var ledger_value: Variant = state.economy.get("quarter_ledger", {}) if typeof(state.economy) == TYPE_DICTIONARY else {}
		if typeof(ledger_value) == TYPE_DICTIONARY:
			econ_result["ledger"] = (ledger_value as Dictionary).duplicate(true)
		econ_result["treasury_after"] = state.treasury
		econ_result["prestige"] = state.prestige
	var vars: Dictionary = {
		"season_label": resolved_label,
		"year": resolved_year,
		"quarter": resolved_quarter,
		"treasury": state.treasury,
		"prestige": state.prestige,
		"pg_remaining": get_pg_remaining(),
		"pg_max": get_pg_max(),
		"faction_name": faction_name,
		"order_count": state.order_log.size(),
		"order_summary": order_summary,
	}
	var categories: Array = []
	if not econ_result.is_empty() and economy != null:
		categories = economy.build_bulletin_categories(vars, econ_result)
	else:
		var raw_categories: Variant = _bulletin_texts.get("categories", [])
		if typeof(raw_categories) == TYPE_ARRAY:
			for item in raw_categories:
				if typeof(item) != TYPE_DICTIONARY:
					continue
				var category: Dictionary = item
				var templates: Variant = category.get("templates", [])
				var lines: Array = []
				if typeof(templates) == TYPE_ARRAY:
					for template in templates:
						lines.append(_format_text(str(template), vars))
				categories.append({
					"id": str(category.get("id", "")),
					"title": str(category.get("title", "")),
					"lines": lines,
				})
	# R3: las batallas del jugador y las guerras del trimestre se añaden a
	# «Acciones» y «Eventos»; las batallas IA vs IA no alteran el boletín.
	if military != null and state.is_campaign and not mil_result.is_empty():
		var mil_lines: Dictionary = military.build_bulletin_lines(mil_result)
		_merge_category_lines(categories, "actions", mil_lines.get("actions", []))
		_merge_category_lines(categories, "events", mil_lines.get("events", []))
		mil_annual = mil_lines.get("annual", [])
	# R4: líneas de Familia y Diplomacia (solo eventos del jugador) + línea
	# propia de apoyo popular en la categoría «Apoyo».
	var fam_annual: Array = []
	var dip_annual: Array = []
	if family != null and state.is_campaign and family.has_method("build_bulletin_lines"):
		var fam_lines: Dictionary = family.call("build_bulletin_lines")
		_merge_category_lines(categories, "actions", fam_lines.get("actions", []))
		_merge_category_lines(categories, "events", fam_lines.get("events", []))
		fam_annual = fam_lines.get("annual", [])
	if diplomacy != null and state.is_campaign and diplomacy.has_method("build_bulletin_lines"):
		var dip_lines: Dictionary = diplomacy.call("build_bulletin_lines")
		_merge_category_lines(categories, "actions", dip_lines.get("actions", []))
		_merge_category_lines(categories, "events", dip_lines.get("events", []))
		dip_annual = dip_lines.get("annual", [])
		var support_line: String = str(dip_lines.get("support_line", ""))
		if support_line != "":
			for cv in categories:
				if typeof(cv) == TYPE_DICTIONARY and str((cv as Dictionary).get("id", "")) == "support":
					var s_lines_v: Variant = (cv as Dictionary).get("lines", [])
					var s_lines: Array = s_lines_v if typeof(s_lines_v) == TYPE_ARRAY else []
					s_lines.append(support_line)
					(cv as Dictionary)["lines"] = s_lines
	var bulletin_title: String = _format_text(str(_bulletin_texts.get("bulletin_title", "Boletín de {season_label}")), vars)
	# Nota anual: se conserva durante el año y se vuelca en la crónica al cerrarlo.
	state.annual_notes.append(_format_text(str(_bulletin_texts.get("annual_line", "{season_label}: Tesoro {treasury} oro.")), vars))
	for note in mil_annual:
		state.annual_notes.append(str(note))
	for note in fam_annual:
		state.annual_notes.append(str(note))
	for note in dip_annual:
		state.annual_notes.append(str(note))
	var year_ended: bool = resolved_quarter >= 4
	var chronicle_entry: Dictionary = {}
	if year_ended:
		var entry_lines: Array = []
		for note in state.annual_notes:
			entry_lines.append(str(note))
		var summary: String = _format_text(str(_bulletin_texts.get("annual_summary", "")), vars)
		if summary != "":
			entry_lines.append(summary)
		var entry: Dictionary = {
			"year": resolved_year,
			"title": _format_text(str(_bulletin_texts.get("chronicle_title", "Crónica del año {year}")), vars),
			"lines": entry_lines,
			"treasury": state.treasury,
			"prestige": state.prestige,
		}
		state.chronicle.append(entry.duplicate(true))
		chronicle_entry = entry.duplicate(true)
		state.annual_notes = []
	# Avance de estación / año.
	if resolved_quarter < 4:
		state.quarter = resolved_quarter + 1
	else:
		state.quarter = 1
		state.year = resolved_year + 1
	# Gating limpio para el trimestre nuevo.
	begin_turn()
	# Autosave tras cada resolución de trimestre.
	var save_node: SaveManager = get_node_or_null("/root/Save") as SaveManager
	var autosaved: bool = false
	# R5: las simulaciones sin jugador (`State.ai_only`) no autoguardan cada
	# trimestre (no hay UI que lo consuma y acelera el harness de 100 años).
	if save_node != null and not bool(state.get("ai_only")):
		autosaved = save_node.save_game(AUTOSAVE_SLOT)
	elif save_node == null:
		push_error("TurnEngine: autoload Save no disponible para autosave")
	return {
		"title": bulletin_title,
		"season_label": resolved_label,
		"year": resolved_year,
		"quarter": resolved_quarter,
		"categories": categories,
		"year_ended": year_ended,
		"closed_year": resolved_year if year_ended else 0,
		"chronicle_entry": chronicle_entry,
		"next_season_label": get_season_label(),
		"next_year": state.year,
		"next_quarter": state.quarter,
		"autosaved": autosaved,
		"hud": get_hud_text(),
		"faction_name": faction_name,
		"economy_result": econ_result.duplicate(true),
	}


func _format_text(template: String, vars: Dictionary) -> String:
	var text: String = template
	for key in vars.keys():
		text = text.replace("{%s}" % str(key), str(vars[key]))
	return text


func _merge_category_lines(categories: Array, category_id: String, lines: Variant) -> void:
	if typeof(lines) != TYPE_ARRAY or (lines as Array).is_empty():
		return
	for cv in categories:
		if typeof(cv) == TYPE_DICTIONARY and str((cv as Dictionary).get("id", "")) == category_id:
			var current: Variant = (cv as Dictionary).get("lines", [])
			if typeof(current) == TYPE_ARRAY:
				for line in (lines as Array):
					(current as Array).append(str(line))
			return
