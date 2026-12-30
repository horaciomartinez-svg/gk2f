class_name SaveManager
extends Node
## Guardado JSON versionado en user://saves/ (autoload `Save`).

## R7 §4: v6 añade `economy.population_assignments` (reparto porcentual de la
## población de cada región entre `agriculture`/`crafts`/`commerce`, suma 100).
## Los saves v5 y anteriores (sin ese mapa) cargan sin ruptura: el reparto por
## defecto es implícito (100 % en el oficio histórico de cada región) y
## `Economy.normalize_population_assignments_on_load()` normaliza las entradas
## presentes (si las hay). No se materializan defaults en carga para conservar
## el hash canónico de roundtrip de saves v5/R1.
##
## R5: v5 añade al estado `ai_only` (modo sin jugador) y, en diplomacia,
## `eliminated` (facciones eliminadas por conquista total, D-097), además de
## `military.ai_year`/`military.conquest_log`. `from_dict`/`_ensure_*` dan
## defaults a los saves v4/v3/v2/v1/v0 (sin esos campos) sin ruptura.
const SAVE_VERSION := 6
const SAVE_DIR := "user://saves"


func _ready() -> void:
	_ensure_dir()


func _ensure_dir() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		var err: int = DirAccess.make_dir_recursive_absolute(SAVE_DIR)
		if err != OK:
			push_error("SaveManager: no se pudo crear %s (%d)" % [SAVE_DIR, err])


func is_valid_slot(slot: String) -> bool:
	if slot.is_empty() or slot.length() > 32:
		return false
	for i in range(slot.length()):
		var code: int = slot.unicode_at(i)
		var is_alpha: bool = (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
		var is_digit: bool = code >= 48 and code <= 57
		var is_symbol: bool = code == 95 or code == 45
		if not (is_alpha or is_digit or is_symbol):
			return false
	return true


func get_save_path(slot: String) -> String:
	if not is_valid_slot(slot):
		return ""
	return "%s/%s.json" % [SAVE_DIR, slot]


func save_game(slot: String) -> bool:
	if not is_valid_slot(slot):
		push_error("SaveManager: slot inválido: %s" % slot)
		return false
	var state_node: GameState = get_node_or_null("/root/State") as GameState
	if state_node == null:
		push_error("SaveManager: autoload State no disponible")
		return false
	_ensure_dir()
	var header: Dictionary = {
		"version": SAVE_VERSION,
		"seed": state_node.seed,
		"player_faction": state_node.player_faction,
		"year": state_node.year,
		"quarter": state_node.quarter,
		"slot": slot,
		"saved_at_utc": Time.get_datetime_string_from_system(true) + "Z",
	}
	var payload: Dictionary = {
		"header": header,
		"state": state_node.to_dict(),
	}
	var path: String = get_save_path(slot)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("SaveManager: no se pudo escribir %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return false
	file.store_string(JSON.stringify(payload, "\t") + "\n")
	file.close()
	return true


func load_game(slot: String) -> bool:
	if not is_valid_slot(slot):
		push_error("SaveManager: slot inválido: %s" % slot)
		return false
	var path: String = get_save_path(slot)
	if not FileAccess.file_exists(path):
		return false
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(raw) != TYPE_DICTIONARY:
		push_error("SaveManager: JSON inválido en %s" % path)
		return false
	var payload: Dictionary = raw
	var header: Dictionary = {}
	var state_data: Dictionary = {}
	if payload.has("header") or payload.has("state"):
		var header_value: Variant = payload.get("header", {})
		if typeof(header_value) == TYPE_DICTIONARY:
			header = header_value
		var state_value: Variant = payload.get("state", {})
		if typeof(state_value) != TYPE_DICTIONARY:
			push_error("SaveManager: payload.state inválido en %s" % path)
			return false
		state_data = state_value
	else:
		# Formato legado mínimo: el propio objeto es el estado, sin cabecera.
		header = {"version": 0}
		state_data = payload
	var version: int = int(header.get("version", 0))
	if version < 0 or version > SAVE_VERSION:
		push_error("SaveManager: versión de save no soportada (%d) en %s" % [version, path])
		return false
	var state_node: GameState = get_node_or_null("/root/State") as GameState
	if state_node == null:
		push_error("SaveManager: autoload State no disponible")
		return false
	state_node.from_dict(state_data)
	# R7 §4: normaliza el reparto de población guardado (solo si existe; los
	# saves v5/R1 no lo traen y mantienen defaults implícitos sin tocar el estado).
	var eco_node: Node = get_node_or_null("/root/Economy")
	if eco_node != null and eco_node.has_method("normalize_population_assignments_on_load"):
		eco_node.call("normalize_population_assignments_on_load")
	var engine_node: TurnEngine = get_node_or_null("/root/Engine") as TurnEngine
	if engine_node != null:
		engine_node.on_state_loaded()
	var ui_node: UIManager = get_node_or_null("/root/UI") as UIManager
	if ui_node != null:
		ui_node.sync_from_state()
	return true


func get_save_slots() -> Array:
	_ensure_dir()
	var result: Array = []
	var dir: DirAccess = DirAccess.open(SAVE_DIR)
	if dir == null:
		return result
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and file_name.ends_with(".json"):
			var slot: String = file_name.trim_suffix(".json")
			if is_valid_slot(slot):
				var info: Dictionary = _read_header(slot)
				if not info.is_empty():
					result.append(info)
		file_name = dir.get_next()
	dir.list_dir_end()
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("slot", "")) < str(b.get("slot", "")))
	return result


func _read_header(slot: String) -> Dictionary:
	var path: String = get_save_path(slot)
	if not FileAccess.file_exists(path):
		return {}
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var payload: Dictionary = raw
	var header: Dictionary = {}
	if payload.has("header") or payload.has("state"):
		var header_value: Variant = payload.get("header", {})
		if typeof(header_value) != TYPE_DICTIONARY:
			return {}
		header = header_value
	else:
		# Save legado sin cabecera: el propio objeto es el estado; se sintetiza
		# una cabecera v0 para poder listarlo en la pantalla de carga.
		header = {
			"version": 0,
			"seed": int(payload.get("seed", 0)),
			"player_faction": str(payload.get("player_faction", "")),
			"year": int(payload.get("year", 0)),
			"quarter": int(payload.get("quarter", 1)),
		}
	return {
		"slot": slot,
		"version": int(header.get("version", 0)),
		"seed": int(header.get("seed", 0)),
		"player_faction": str(header.get("player_faction", "")),
		"year": int(header.get("year", 0)),
		"quarter": int(header.get("quarter", 1)),
		"saved_at_utc": str(header.get("saved_at_utc", "")),
	}


func delete_save(slot: String) -> bool:
	if not is_valid_slot(slot):
		return false
	var path: String = get_save_path(slot)
	if not FileAccess.file_exists(path):
		return true
	var dir: DirAccess = DirAccess.open(SAVE_DIR)
	if dir == null:
		return false
	return dir.remove(slot + ".json") == OK


func clear_all_saves() -> int:
	# Utilidad de QA para partir de un user://saves limpio en cada corrida.
	_ensure_dir()
	var dir: DirAccess = DirAccess.open(SAVE_DIR)
	if dir == null:
		return 0
	var removed: int = 0
	for name in dir.get_files():
		if name.ends_with(".json"):
			if dir.remove(name) == OK:
				removed += 1
	return removed
