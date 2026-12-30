class_name CourtPortraitMap
extends RefCounted
## R6 §10 — Retratos de corte del pool (140 = 14 facciones × 10 roles).
##
## Fuente de verdad del mapeo: `content/tsb/data/court_portraits.json`.
## Catálogo de arte: `content/tsb/art/manifest.json` (assets kind
## `court_portrait`, `approved:true`). Este helper NO contiene reglas de
## asignación: solo las interpreta, resuelve la ruta, cachea texturas y
## construye un marco visible para la UI.
##
## Uso típico desde una pantalla:
##   const Portraits := preload("res://ui/court_portrait_map.gd")
##   var frame: PanelContainer = Portraits.make_portrait_frame(
##       _state.player_faction, person, "child", 96, "ChildPortrait_" + id,
##       "PortraitTexture", tooltip)
##
## `person` es el diccionario de personaje del juego (name, role, gender,
## age, command, ...). `context_role` permite forzar el rol de presentación
## (p. ej. "governor"/"commander"/"advisor"/"heir") cuando el personaje se
## muestra en el contexto de un cargo y no en su rol familiar.
##
## Determinismo: la resolución depende solo de (facción, rol, sexo, edad,
## mando) y de la primera regla que casa en el JSON. Sin RNG, sin estado de
## partida, sin hora. Fallback seguro: facción desconocida -> facción de
## respaldo; rol inexistente -> rol por sexo; textura ilegible -> textura de
## respaldo; nunca devuelve una ruta inexistente ni lanza error.

const DATA_PATH := "res://content/tsb/data/court_portraits.json"
const MANIFEST_PATH := "res://content/tsb/art/manifest.json"
const ART_DIR := "res://content/tsb/art/"
const DEFAULT_ASSET_KIND := "court_portrait"
const DEFAULT_FALLBACK_FACTION := "france"
const DEFAULT_FALLBACK_MALE := "noble_hombre"
const DEFAULT_FALLBACK_FEMALE := "dama"

static var _data: Dictionary = {}
static var _data_loaded: bool = false
static var _manifest_loaded: bool = false
static var _assets: Dictionary = {}          # "faction|pool_role" -> res://...png
static var _manifest_factions: Array = []
static var _manifest_roles: Array = []
static var _textures: Dictionary = {}        # path -> Texture2D
static var _texture_failures: Dictionary = {}  # path -> true
static var _resolve_cache: Dictionary = {}   # clave -> Dictionary


# ---------------------------------------------------------------------------
# Carga y catálogo
# ---------------------------------------------------------------------------

static func _ensure_data() -> void:
	if _data_loaded:
		return
	_data_loaded = true
	_data = {}
	if not FileAccess.file_exists(DATA_PATH):
		return
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if typeof(raw) == TYPE_DICTIONARY:
		_data = raw


static func _ensure_manifest() -> void:
	_ensure_data()
	if _manifest_loaded:
		return
	_manifest_loaded = true
	_assets.clear()
	_manifest_factions.clear()
	_manifest_roles.clear()
	var manifest_path: String = str(_data.get("manifest", MANIFEST_PATH))
	var art_dir: String = str(_data.get("art_dir", ART_DIR))
	var kind: String = str(_data.get("asset_kind", DEFAULT_ASSET_KIND))
	var require_approved: bool = bool(_data.get("require_approved", true))
	if not FileAccess.file_exists(manifest_path):
		return
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	if typeof(raw) != TYPE_DICTIONARY:
		return
	var assets_value: Variant = (raw as Dictionary).get("assets", [])
	if typeof(assets_value) != TYPE_ARRAY:
		return
	for asset_value in (assets_value as Array):
		if typeof(asset_value) != TYPE_DICTIONARY:
			continue
		var asset: Dictionary = asset_value
		if str(asset.get("kind", "")) != kind:
			continue
		if require_approved and not bool(asset.get("approved", false)):
			continue
		var faction: String = str(asset.get("faction", ""))
		var role: String = str(asset.get("role", ""))
		var rel_path: String = str(asset.get("path", ""))
		if faction == "" or role == "" or rel_path == "":
			continue
		var path: String = art_dir + rel_path
		if not FileAccess.file_exists(path):
			continue
		_assets[faction + "|" + role] = path
		if not _manifest_factions.has(faction):
			_manifest_factions.append(faction)
		if not _manifest_roles.has(role):
			_manifest_roles.append(role)
	_manifest_factions.sort()
	_manifest_roles.sort()


static func _ensure_loaded() -> void:
	_ensure_data()
	_ensure_manifest()


## Vacía las cachés (texturas y resoluciones). Útil en tests; en ejecución
## normal no hace falta: los datos y el manifest son estáticos.
static func reset_cache() -> void:
	_textures.clear()
	_texture_failures.clear()
	_resolve_cache.clear()


## Recarga datos + manifest desde disco y limpia cachés.
static func reload() -> void:
	_data = {}
	_data_loaded = false
	_manifest_loaded = false
	_assets.clear()
	_manifest_factions.clear()
	_manifest_roles.clear()
	_textures.clear()
	_texture_failures.clear()
	_resolve_cache.clear()
	_ensure_loaded()


static func data_path() -> String:
	return DATA_PATH


static func data() -> Dictionary:
	_ensure_data()
	return _data


## Facciones del mapeo (o, en su defecto, las del manifest), en orden estable.
static func factions() -> Array:
	_ensure_loaded()
	var out: Array = []
	var value: Variant = _data.get("factions", [])
	if typeof(value) == TYPE_ARRAY and not (value as Array).is_empty():
		for f in (value as Array):
			out.append(str(f))
	else:
		out = _manifest_factions.duplicate()
	return out


## Roles del pool, en el orden declarado en el JSON (o el del manifest).
static func pool_roles() -> Array:
	_ensure_loaded()
	var out: Array = []
	var value: Variant = _data.get("pool_roles", {})
	if typeof(value) == TYPE_DICTIONARY and not (value as Dictionary).is_empty():
		for key in (value as Dictionary).keys():
			out.append(str(key))
	else:
		out = _manifest_roles.duplicate()
	return out


static func rules() -> Array:
	_ensure_data()
	var value: Variant = _data.get("rules", [])
	return value if typeof(value) == TYPE_ARRAY else []


static func manifest_roles() -> Array:
	_ensure_manifest()
	return _manifest_roles.duplicate()


static func manifest_factions() -> Array:
	_ensure_manifest()
	return _manifest_factions.duplicate()


static func asset_count() -> int:
	_ensure_manifest()
	return _assets.size()


static func has_asset(faction: String, pool_role: String) -> bool:
	return asset_path(faction, pool_role) != ""


## Ruta exacta de un asset del pool ("" si no existe en el manifest o falta el
## archivo). No aplica fallback: para eso está `resolve_info`/`resolve_path`.
static func asset_path(faction: String, pool_role: String) -> String:
	_ensure_manifest()
	if faction == "" or pool_role == "":
		return ""
	return str(_assets.get(faction + "|" + pool_role, ""))


static func asset_paths() -> Dictionary:
	_ensure_manifest()
	return _assets.duplicate()


# ---------------------------------------------------------------------------
# Resolución determinista personaje -> rol del pool -> ruta
# ---------------------------------------------------------------------------

static func _fallback_faction() -> String:
	var f: String = str(_data.get("fallback_faction", DEFAULT_FALLBACK_FACTION))
	if _manifest_factions.has(f):
		return f
	if _manifest_factions.has(DEFAULT_FALLBACK_FACTION):
		return DEFAULT_FALLBACK_FACTION
	if not _manifest_factions.is_empty():
		return str(_manifest_factions[0])
	return f


static func _faction_applies(faction: String) -> bool:
	if faction == "":
		return false
	if factions().has(faction):
		return true
	var overrides: Variant = _data.get("faction_overrides", {})
	return typeof(overrides) == TYPE_DICTIONARY and (overrides as Dictionary).has(faction)


static func _normalized_faction(faction: String) -> String:
	var f: String = faction.strip_edges().to_lower()
	if _faction_applies(f):
		return f
	return _fallback_faction()


static func _default_role_for(gender: String) -> String:
	var defaults: Variant = _data.get("default_role_by_gender", {})
	var chosen: String = ""
	if typeof(defaults) == TYPE_DICTIONARY:
		var table: Dictionary = defaults
		if table.has(gender):
			chosen = str(table[gender])
		elif table.has("any"):
			chosen = str(table["any"])
	if chosen == "":
		chosen = DEFAULT_FALLBACK_FEMALE if gender == "female" else DEFAULT_FALLBACK_MALE
	if _is_pool_role(chosen):
		return chosen
	# El rol por defecto no existe en el manifest: primer rol disponible.
	if not _manifest_roles.is_empty():
		return str(_manifest_roles[0])
	return chosen


static func _is_pool_role(role: String) -> bool:
	if role == "":
		return false
	_ensure_loaded()
	var roles_value: Variant = _data.get("pool_roles", {})
	if typeof(roles_value) == TYPE_DICTIONARY and (roles_value as Dictionary).has(role):
		return true
	return _manifest_roles.has(role)


## Normaliza un rol/alias del juego al rol canónico del JSON. Un rol
## desconocido se devuelve tal cual (no casa con reglas y cae al respaldo).
static func normalize_role(raw_role: String) -> String:
	_ensure_data()
	var role: String = raw_role.strip_edges().to_lower()
	if role == "":
		return ""
	role = role.replace(" ", "_").replace("-", "_")
	var aliases_value: Variant = _data.get("role_aliases", {})
	if typeof(aliases_value) == TYPE_DICTIONARY:
		for canonical_value in (aliases_value as Dictionary).keys():
			var canonical: String = str(canonical_value)
			var list_value: Variant = (aliases_value as Dictionary)[canonical_value]
			if typeof(list_value) == TYPE_ARRAY:
				for alias_value in (list_value as Array):
					if str(alias_value).strip_edges().to_lower() == role:
						return canonical
	return role


static func _normalize_gender(raw_gender: String) -> String:
	var g: String = raw_gender.strip_edges().to_lower()
	match g:
		"male", "m", "man", "varon", "varón", "hombre", "masculino", "masculino ":
			return "male"
		"female", "f", "woman", "mujer", "femenino", "hembra":
			return "female"
		_:
			return ""


static func _resolve_gender(person: Dictionary, raw_role: String) -> String:
	var gender: String = _normalize_gender(str(person.get("gender", "")))
	if gender != "":
		return gender
	var hints_value: Variant = _data.get("role_gender_hints", {})
	var key: String = raw_role.strip_edges().to_lower()
	if typeof(hints_value) == TYPE_DICTIONARY and (hints_value as Dictionary).has(key):
		var hint: String = _normalize_gender(str((hints_value as Dictionary)[key]))
		if hint != "":
			return hint
	var default_gender: String = _normalize_gender(str(_data.get("default_gender", "male")))
	return default_gender if default_gender != "" else "male"


static func _rules_for(faction: String) -> Array:
	var overrides_value: Variant = _data.get("faction_overrides", {})
	if typeof(overrides_value) == TYPE_DICTIONARY and (overrides_value as Dictionary).has(faction):
		var override_value: Variant = (overrides_value as Dictionary)[faction]
		if typeof(override_value) == TYPE_DICTIONARY:
			var override_rules: Variant = (override_value as Dictionary).get("rules", [])
			if typeof(override_rules) == TYPE_ARRAY:
				return override_rules
	var value: Variant = _data.get("rules", [])
	return value if typeof(value) == TYPE_ARRAY else []


static func _rule_matches(when_value: Variant, role: String, gender: String, age: int, command: int) -> bool:
	if typeof(when_value) != TYPE_DICTIONARY:
		return true
	var when: Dictionary = when_value
	if when.has("roles"):
		var roles_value: Variant = when["roles"]
		if typeof(roles_value) == TYPE_ARRAY and not (roles_value as Array).is_empty():
			if role == "" or not (roles_value as Array).has(role):
				return false
	if when.has("gender"):
		var required: String = _normalize_gender(str(when["gender"]))
		if required != "" and required != gender:
			return false
	if when.has("age_min"):
		if age < 0 or age < int(when["age_min"]):
			return false
	if when.has("age_max"):
		if age < 0 or age > int(when["age_max"]):
			return false
	if when.has("command_min"):
		if command < 0 or command < int(when["command_min"]):
			return false
	if when.has("command_max"):
		if command < 0 or command > int(when["command_max"]):
			return false
	return true


static func _apply_rules(faction: String, role: String, gender: String, age: int, command: int) -> String:
	for rule_value in _rules_for(faction):
		if typeof(rule_value) != TYPE_DICTIONARY:
			continue
		var rule: Dictionary = rule_value
		if not _rule_matches(rule.get("when", {}), role, gender, age, command):
			continue
		var pool_role: String = str(rule.get("pool_role", ""))
		if pool_role != "" and _is_pool_role(pool_role):
			return pool_role
	return _default_role_for(gender)


static func _first_asset_for_faction(faction: String) -> String:
	var keys: Array = []
	for key_value in _assets.keys():
		var key: String = str(key_value)
		if key.begins_with(faction + "|"):
			keys.append(key)
	keys.sort()
	if keys.is_empty():
		return ""
	return str(_assets[keys[0]])


## Resuelve el rol del pool para (facción, personaje [, rol de contexto]).
## Si `context_role` no está vacío, se usa como rol de presentación (p. ej.
## "governor"/"commander"); si no, se usa `person.role`.
static func resolve_pool_role(faction: String, person: Dictionary, context_role: String = "") -> String:
	return str(resolve_info(faction, person, context_role).get("pool_role", ""))


## Resuelve la ruta `res://...png` del retrato. Nunca devuelve una ruta
## inexistente; si no hay arte devuelve "" (caso extremo: manifest vacío).
static func resolve_path(faction: String, person: Dictionary, context_role: String = "") -> String:
	return str(resolve_info(faction, person, context_role).get("path", ""))


## Resolución completa y cacheada:
## { faction, requested_faction, pool_role, path, game_role, gender, age, command }
static func resolve_info(faction: String, person: Dictionary, context_role: String = "") -> Dictionary:
	_ensure_loaded()
	var requested_faction: String = faction.strip_edges().to_lower()
	var fac: String = _normalized_faction(requested_faction)
	var raw_role: String = context_role if context_role.strip_edges() != "" else str(person.get("role", ""))
	var role: String = normalize_role(raw_role)
	var gender: String = _resolve_gender(person, raw_role)
	var age: int = int(person.get("age", -1)) if person.has("age") else -1
	var command: int = int(person.get("command", -1)) if person.has("command") else -1
	var cache_key: String = "%s|%s|%s|%d|%d|%s" % [fac, role, gender, age, command, raw_role.strip_edges().to_lower()]
	if _resolve_cache.has(cache_key):
		return _resolve_cache[cache_key]

	var pool_role: String = _apply_rules(fac, role, gender, age, command)
	var used_faction: String = fac
	var used_role: String = pool_role
	var path: String = asset_path(fac, pool_role)
	if path == "":
		# 1) mismo sello, rol por sexo; 2) sello de respaldo, mismo rol;
		# 3) sello de respaldo, rol por sexo; 4) cualquier asset disponible.
		var by_gender: String = _default_role_for(gender)
		path = asset_path(fac, by_gender)
		if path != "":
			used_role = by_gender
		else:
			used_faction = _fallback_faction()
			used_role = pool_role
			path = asset_path(used_faction, pool_role)
			if path == "":
				used_role = by_gender
				path = asset_path(used_faction, by_gender)
				if path == "":
					path = _first_asset_for_faction(used_faction)
				if path == "":
					path = _first_asset_for_faction(_fallback_faction())
				if path == "" and not _assets.is_empty():
					var keys: Array = _assets.keys()
					keys.sort()
					path = str(_assets[keys[0]])

	var info: Dictionary = {
		"faction": used_faction,
		"requested_faction": requested_faction,
		"pool_role": used_role,
		"path": path,
		"game_role": role,
		"gender": gender,
		"age": age,
		"command": command,
	}
	_resolve_cache[cache_key] = info
	return info


# ---------------------------------------------------------------------------
# Texturas (cacheadas)
# ---------------------------------------------------------------------------

## Carga (y cachea) una textura del pool. Devuelve null si no se puede leer.
static func texture_for_path(path: String) -> Texture2D:
	if path == "":
		return null
	if _textures.has(path):
		return _textures[path] as Texture2D
	if _texture_failures.has(path):
		return null
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	if tex == null:
		_texture_failures[path] = true
		return null
	_textures[path] = tex
	return tex


static func _fallback_texture(exclude_path: String = "") -> Texture2D:
	var candidates: Array = []
	var fac: String = _fallback_faction()
	for role_value in pool_roles():
		candidates.append(asset_path(fac, str(role_value)))
	for key_value in _assets.keys():
		candidates.append(str(_assets[key_value]))
	for candidate_value in candidates:
		var candidate: String = str(candidate_value)
		if candidate == "" or candidate == exclude_path:
			continue
		var tex: Texture2D = texture_for_path(candidate)
		if tex != null:
			return tex
	return null


## Textura del retrato de un personaje (con fallback y caché).
static func portrait_for(faction: String, person: Dictionary, context_role: String = "") -> Texture2D:
	var info: Dictionary = resolve_info(faction, person, context_role)
	var tex: Texture2D = texture_for_path(str(info.get("path", "")))
	if tex != null:
		return tex
	return _fallback_texture(str(info.get("path", "")))


# ---------------------------------------------------------------------------
# Construcción de UI
# ---------------------------------------------------------------------------

static func _frame_colors(accent: Color) -> Array:
	if accent.a <= 0.0:
		return [UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_GOLD]
	return [accent.darkened(0.55), accent.lightened(0.2)]


## Marco cuadrado con textura del pool para un personaje. Devuelve un
## PanelContainer con meta `court_portrait_path` / `court_pool_role` /
## `court_portrait_faction` / `court_game_role` (útil para QA) y un
## TextureRect `texture_node_name` dentro. Nunca usa iniciales.
static func make_portrait_frame(
	faction: String,
	person: Dictionary,
	context_role: String = "",
	size: int = 96,
	node_name: String = "CourtPortraitFrame",
	texture_node_name: String = "PortraitTexture",
	tooltip: String = "",
	accent: Color = Color(0, 0, 0, 0)
) -> PanelContainer:
	var info: Dictionary = resolve_info(faction, person, context_role)
	var path: String = str(info.get("path", ""))
	var tex: Texture2D = texture_for_path(path)
	if tex == null:
		tex = _fallback_texture(path)
	var colors: Array = _frame_colors(accent)
	var frame: PanelContainer = UIStyle.make_panel(UIStyle.box(colors[0], colors[1], 2, 10, 4, 4))
	frame.name = node_name
	frame.custom_minimum_size = Vector2(size + 8, size + 8)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.tooltip_text = tooltip
	frame.set_meta("court_portrait_path", path)
	frame.set_meta("court_pool_role", str(info.get("pool_role", "")))
	frame.set_meta("court_portrait_faction", str(info.get("faction", "")))
	frame.set_meta("court_game_role", str(info.get("game_role", "")))
	if tex != null:
		var rect: TextureRect = TextureRect.new()
		rect.name = texture_node_name
		rect.texture = tex
		rect.custom_minimum_size = Vector2(size, size)
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(rect)
	else:
		# Último recurso si ni siquiera el arte de respaldo se puede cargar:
		# marca neutra, nunca iniciales.
		var mark: Label = UIStyle.make_label("\u00b7", 28, UIStyle.COLOR_GOLD)
		mark.name = "PortraitFallbackMark"
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		frame.add_child(mark)
	return frame


## Marco cuadrado con una textura ya cargada (retrato TSB de gobernante,
## comandante por defecto, etc.). Mantiene el mismo aspecto que los marcos
## del pool para que la convivencia TSB + pool sea homogénea.
static func make_texture_frame(
	texture: Texture2D,
	size: int = 96,
	node_name: String = "CourtPortraitFrame",
	texture_node_name: String = "PortraitTexture",
	tooltip: String = "",
	accent: Color = Color(0, 0, 0, 0)
) -> PanelContainer:
	var colors: Array = _frame_colors(accent)
	var frame: PanelContainer = UIStyle.make_panel(UIStyle.box(colors[0], colors[1], 2, 10, 4, 4))
	frame.name = node_name
	frame.custom_minimum_size = Vector2(size + 8, size + 8)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.tooltip_text = tooltip
	if texture != null:
		var rect: TextureRect = TextureRect.new()
		rect.name = texture_node_name
		rect.texture = texture
		rect.custom_minimum_size = Vector2(size, size)
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(rect)
	return frame


## Carga una textura TSB (ruta `res://...`) si existe; null si no.
static func load_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if not (ResourceLoader.exists(path) or FileAccess.file_exists(path)):
		return null
	return load(path) as Texture2D
