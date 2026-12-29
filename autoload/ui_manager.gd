class_name UIManager
extends Node
## Pila de pantallas, HUD, ayuda contextual y Consejero (autoload `UI`).

const HELP_PATH := "res://data/context_help.json"
const HUD_HEIGHT := 84
const SCREEN_PATHS := {
	"main_menu": "res://ui/screens/main_menu.gd",
	"new_game": "res://ui/screens/new_game.gd",
	"map": "res://ui/screens/map_screen.gd",
	"council": "res://ui/screens/council_screen.gd",
	"confirm": "res://ui/screens/confirm_screen.gd",
	"bulletin": "res://ui/screens/bulletin_screen.gd",
	"chronicle": "res://ui/screens/chronicle_screen.gd",
	"save_load": "res://ui/screens/save_load_screen.gd",
}

var advisor_enabled: bool = true
var in_game: bool = false
var help_contexts: Dictionary = {}

var _root: Control = null
var _screen_holder: Control = null
var _tint_rect: ColorRect = null
var _hud_root: PanelContainer = null
var _hud_label: Label = null
var _hud_buttons: Dictionary = {}
var _overlay_layer: Control = null
var _help_overlay: Control = null
var _help_open_key: String = ""
var _stack: Array[Dictionary] = []
var _current_screen: BaseScreen = null
var _current_id: String = ""


func _ready() -> void:
	_load_help()


func _load_help() -> void:
	if not FileAccess.file_exists(HELP_PATH):
		push_error("UIManager: falta %s" % HELP_PATH)
		help_contexts = {}
		return
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(HELP_PATH))
	if typeof(raw) != TYPE_DICTIONARY:
		push_error("UIManager: JSON inválido en %s" % HELP_PATH)
		help_contexts = {}
		return
	var data: Dictionary = raw
	var contexts_value: Variant = data.get("contexts", {})
	help_contexts = (contexts_value as Dictionary).duplicate(true) if typeof(contexts_value) == TYPE_DICTIONARY else {}


func get_help_keys() -> Array:
	var keys: Array = help_contexts.keys()
	keys.sort()
	return keys


func get_help_title(context_id: String) -> String:
	var ctx: Dictionary = _help_context(context_id)
	return str(ctx.get("title", "Ayuda"))


func get_help_text(context_id: String) -> String:
	var ctx: Dictionary = _help_context(context_id)
	return str(ctx.get("text", ""))


func get_advisor_text(context_id: String) -> String:
	var ctx: Dictionary = _help_context(context_id)
	return str(ctx.get("advisor", ""))


func _help_context(context_id: String) -> Dictionary:
	var value: Variant = help_contexts.get(context_id, {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


func attach(root_control: Control) -> void:
	_root = root_control
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# La escena arranca vacía; cualquier hijo previo de UI sería de una carga
	# anterior de la escena principal.
	for child in _root.get_children():
		child.queue_free()
	_build_shell()
	go_to("main_menu")


func _build_shell() -> void:
	var background: ColorRect = ColorRect.new()
	background.name = "Background"
	background.color = UIStyle.COLOR_BG
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_screen_holder = Control.new()
	_screen_holder.name = "ScreenHolder"
	_root.add_child(_screen_holder)
	_screen_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_tint_rect = ColorRect.new()
	_tint_rect.name = "SeasonTint"
	_tint_rect.color = Color(0, 0, 0, 0)
	_tint_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_tint_rect)
	_tint_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_build_hud()

	_overlay_layer = Control.new()
	_overlay_layer.name = "OverlayLayer"
	_overlay_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_overlay_layer)
	_overlay_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_hud() -> void:
	_hud_root = PanelContainer.new()
	_hud_root.name = "GameHud"
	_hud_root.visible = false
	var hud_style: StyleBoxFlat = StyleBoxFlat.new()
	hud_style.bg_color = Color("#172632")
	hud_style.border_color = Color("#5c4a2f")
	hud_style.border_width_bottom = 2
	hud_style.content_margin_left = 24
	hud_style.content_margin_right = 24
	hud_style.content_margin_top = 12
	hud_style.content_margin_bottom = 12
	_hud_root.add_theme_stylebox_override("panel", hud_style)
	_root.add_child(_hud_root)
	_hud_root.anchor_left = 0.0
	_hud_root.anchor_right = 1.0
	_hud_root.anchor_top = 0.0
	_hud_root.anchor_bottom = 0.0
	_hud_root.offset_left = 0.0
	_hud_root.offset_right = 0.0
	_hud_root.offset_top = 0.0
	_hud_root.offset_bottom = HUD_HEIGHT

	var row: HBoxContainer = HBoxContainer.new()
	row.name = "HudRow"
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	_hud_root.add_child(row)

	_hud_label = UIStyle.make_label("", 26, UIStyle.COLOR_TEXT)
	_hud_label.name = "HUDLabel"
	_hud_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_hud_label)

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	var specs: Array = [
		["map", "Mapa", 76, "HudMapButton"],
		["council", "Consejo", 96, "HudCouncilButton"],
		["chronicle", "Crónica", 96, "HudChronicleButton"],
		["save", "Guardar", 94, "HudSaveButton"],
		["load", "Cargar", 88, "HudLoadButton"],
		["advisor", "Consejero: ON", 168, "HudAdvisorButton"],
		["help", "?", 42, "HudHelpButton"],
		["end_turn", "Terminar turno", 164, "HudEndTurnButton"],
	]
	for spec in specs:
		var key: String = str(spec[0])
		var label_text: String = str(spec[1])
		var width: int = int(spec[2])
		var node_name: String = str(spec[3])
		var button: Button = Button.new()
		button.name = node_name
		button.text = label_text
		UIStyle.apply_button(button, "secondary", true)
		button.custom_minimum_size.x = width
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(button)
		_hud_buttons[key] = button
	_hud_buttons["map"].pressed.connect(_on_hud_map_pressed)
	_hud_buttons["council"].pressed.connect(_on_hud_council_pressed)
	_hud_buttons["chronicle"].pressed.connect(_on_hud_chronicle_pressed)
	_hud_buttons["save"].pressed.connect(_on_hud_save_pressed)
	_hud_buttons["load"].pressed.connect(_on_hud_load_pressed)
	_hud_buttons["advisor"].pressed.connect(_on_hud_advisor_pressed)
	_hud_buttons["help"].pressed.connect(_on_hud_help_pressed)
	_hud_buttons["end_turn"].pressed.connect(_on_hud_end_turn_pressed)


func _on_hud_map_pressed() -> void:
	if in_game:
		go_to("map")


func _on_hud_council_pressed() -> void:
	if in_game:
		go_to("council", {"ministry": "family"})


func _on_hud_chronicle_pressed() -> void:
	if in_game:
		go_to("chronicle")


func _on_hud_save_pressed() -> void:
	if in_game:
		push_screen("save_load", {"mode": "save"})


func _on_hud_load_pressed() -> void:
	if in_game:
		push_screen("save_load", {"mode": "load"})


func _on_hud_advisor_pressed() -> void:
	toggle_advisor()


func _on_hud_help_pressed() -> void:
	show_help(get_help_context())


func _on_hud_end_turn_pressed() -> void:
	if in_game:
		push_screen("confirm")


func get_hud() -> Control:
	return _hud_root


func get_current_screen() -> BaseScreen:
	return _current_screen


func get_current_screen_id() -> String:
	return _current_id


func get_screen_stack() -> Array:
	var copy: Array = []
	for entry in _stack:
		copy.append({"id": str(entry.get("id", "")), "params": (entry.get("params", {}) as Dictionary).duplicate(true)})
	return copy


func go_to(screen_id: String, params: Dictionary = {}) -> void:
	_stack = [{"id": screen_id, "params": params.duplicate(true)}]
	_render_stack()


func push_screen(screen_id: String, params: Dictionary = {}) -> void:
	_stack.append({"id": screen_id, "params": params.duplicate(true)})
	_render_stack()


func pop_screen() -> bool:
	if _stack.size() <= 1:
		return false
	_stack.pop_back()
	_render_stack()
	return true


func _render_stack() -> void:
	_close_help()
	if is_instance_valid(_current_screen):
		_current_screen.visible = false
		_current_screen.queue_free()
		_current_screen = null
	_current_id = ""
	if _stack.is_empty() or _screen_holder == null:
		return
	var entry: Dictionary = _stack[_stack.size() - 1]
	var screen_id: String = str(entry.get("id", "main_menu"))
	var params: Dictionary = entry.get("params", {})
	if not SCREEN_PATHS.has(screen_id):
		push_error("UIManager: pantalla desconocida '%s'" % screen_id)
		return
	var script_path: String = str(SCREEN_PATHS[screen_id])
	if not ResourceLoader.exists(script_path):
		push_error("UIManager: script de pantalla no encontrado: %s" % script_path)
		return
	var screen_script: Script = load(script_path)
	var screen_instance: BaseScreen = screen_script.new() as BaseScreen
	if screen_instance == null:
		push_error("UIManager: la pantalla %s no extiende BaseScreen" % script_path)
		return
	screen_instance.ui = self
	screen_instance.params = params.duplicate(true)
	screen_instance.name = "Screen_" + screen_id
	_current_screen = screen_instance
	_current_id = screen_id
	_screen_holder.add_child(screen_instance)
	screen_instance.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_refresh_hud()


func enter_game() -> void:
	in_game = true
	var state_node: GameState = get_node_or_null("/root/State") as GameState
	if state_node != null:
		advisor_enabled = state_node.advisor_enabled
	_refresh_hud()
	if is_instance_valid(_current_screen) and _current_screen.has_method("refresh_advisor"):
		_current_screen.call("refresh_advisor")


func sync_from_state() -> void:
	var state_node: GameState = get_node_or_null("/root/State") as GameState
	if state_node != null:
		advisor_enabled = state_node.advisor_enabled
	_refresh_hud()
	if is_instance_valid(_current_screen) and _current_screen.has_method("refresh_advisor"):
		_current_screen.call("refresh_advisor")


func set_advisor_enabled(enabled: bool) -> void:
	advisor_enabled = enabled
	var state_node: GameState = get_node_or_null("/root/State") as GameState
	if state_node != null:
		state_node.advisor_enabled = enabled
	_refresh_hud()
	if is_instance_valid(_current_screen) and _current_screen.has_method("refresh_advisor"):
		_current_screen.call("refresh_advisor")


func toggle_advisor() -> bool:
	set_advisor_enabled(not advisor_enabled)
	return advisor_enabled


func _refresh_hud() -> void:
	if _hud_root == null:
		return
	_hud_root.visible = in_game
	var state_node: GameState = get_node_or_null("/root/State") as GameState
	var engine_node: TurnEngine = get_node_or_null("/root/Engine") as TurnEngine
	if in_game and state_node != null and engine_node != null:
		_hud_label.text = engine_node.get_hud_text()
		_tint_rect.color = engine_node.get_season_tint()
		if _hud_buttons.has("advisor"):
			_hud_buttons["advisor"].text = "Consejero: ON" if advisor_enabled else "Consejero: OFF"
	else:
		_tint_rect.color = Color(0, 0, 0, 0)


func get_help_context() -> String:
	if is_instance_valid(_current_screen):
		return _current_screen.get_help_context()
	return "main_menu"


func create_advisor_panel(context_id: String) -> PanelContainer:
	var style: StyleBoxFlat = UIStyle.box(Color("#1c2d39"), UIStyle.COLOR_GOLD_DARK, 1, 12, 18, 15)
	style.border_width_left = 4
	var panel: PanelContainer = UIStyle.make_panel(style)
	panel.name = "AdvisorPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.visible = advisor_enabled
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	var eyebrow: Label = UIStyle.make_label("CONSEJERO", 14, UIStyle.COLOR_GOLD)
	box.add_child(eyebrow)
	var text: Label = UIStyle.make_label(get_advisor_text(context_id), 19, UIStyle.COLOR_TEXT, true)
	text.name = "AdvisorText"
	box.add_child(text)
	return panel


func show_help(context_id: String) -> void:
	if _overlay_layer == null:
		return
	_close_help()
	var ctx: Dictionary = _help_context(context_id)
	if ctx.is_empty():
		ctx = {"title": "Ayuda", "text": "No hay ayuda disponible para este contexto."}
	var overlay: Control = Control.new()
	overlay.name = "HelpOverlay"
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay_layer.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_help_overlay = overlay
	_help_open_key = context_id

	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.025, 0.045, 0.065, 0.78)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center: CenterContainer = CenterContainer.new()
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var card: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_GOLD_DARK, 1, 18, 38))
	card.custom_minimum_size = Vector2(980, 0)
	center.add_child(card)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	card.add_child(box)
	var eyebrow: Label = UIStyle.make_label("AYUDA CONTEXTUAL", 15, UIStyle.COLOR_GOLD)
	box.add_child(eyebrow)
	var title: Label = UIStyle.make_label(str(ctx.get("title", "Ayuda")), 36, UIStyle.COLOR_GOLD)
	title.name = "HelpTitle"
	box.add_child(title)
	box.add_child(UIStyle.make_rule())
	var body: Label = UIStyle.make_label(str(ctx.get("text", "")), 24, UIStyle.COLOR_TEXT, true)
	body.name = "HelpText"
	body.custom_minimum_size = Vector2(880, 0)
	box.add_child(body)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(buttons)
	var close_button: Button = Button.new()
	close_button.name = "HelpCloseButton"
	close_button.text = "Cerrar"
	UIStyle.apply_button(close_button, "primary", false)
	close_button.custom_minimum_size.x = 150
	buttons.add_child(close_button)
	close_button.pressed.connect(_close_help)


func is_help_open() -> bool:
	return is_instance_valid(_help_overlay)


func get_open_help_context() -> String:
	return _help_open_key if is_instance_valid(_help_overlay) else ""


func _close_help() -> void:
	if is_instance_valid(_help_overlay):
		_help_overlay.visible = false
		_help_overlay.queue_free()
	_help_overlay = null
	_help_open_key = ""
