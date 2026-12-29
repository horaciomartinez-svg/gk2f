class_name BaseScreen
extends Control
## Base de las pantallas de GK2F. Construye su árbol en `_ready` una vez que
## UIManager ha asignado `ui` y `params`.

var ui: UIManager
var params: Dictionary = {}
var advisor_panel: PanelContainer = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	build()


func build() -> void:
	pass


func get_help_context() -> String:
	return "main_menu"


func refresh_advisor() -> void:
	if is_instance_valid(advisor_panel):
		advisor_panel.visible = ui.advisor_enabled


func add_advisor(context_id: String, parent: VBoxContainer) -> void:
	advisor_panel = ui.create_advisor_panel(context_id)
	parent.add_child(advisor_panel)


func eco() -> EconomySystem:
	return get_node_or_null("/root/Economy") as EconomySystem


func eco_text(key: String, vars: Dictionary = {}) -> String:
	var e: EconomySystem = eco()
	return e.text(key, vars) if e != null else key


func eco_error(reason: String) -> String:
	var e: EconomySystem = eco()
	return e.error_text(reason) if e != null else reason


func mil() -> MilitarySystem:
	return get_node_or_null("/root/Military") as MilitarySystem


func mil_text(key: String, vars: Dictionary = {}) -> String:
	var m: MilitarySystem = mil()
	return m.text(key, vars) if m != null else key


func mil_error(reason: String) -> String:
	var m: MilitarySystem = mil()
	return m.error_text(reason) if m != null else reason


func fam() -> Node:
	return get_node_or_null("/root/Family")


func fam_text(key: String, vars: Dictionary = {}) -> String:
	var f: Node = fam()
	if f == null or not f.has_method("text"):
		return key
	return str(f.call("text", key, vars))


func fam_error(reason: String) -> String:
	var f: Node = fam()
	if f == null or not f.has_method("error_text"):
		return reason
	return str(f.call("error_text", reason))


func dip() -> Node:
	return get_node_or_null("/root/Diplomacy")


func dip_text(key: String, vars: Dictionary = {}) -> String:
	var d: Node = dip()
	if d == null or not d.has_method("text"):
		return key
	return str(d.call("text", key, vars))


func dip_error(reason: String) -> String:
	var d: Node = dip()
	if d == null or not d.has_method("error_text"):
		return reason
	return str(d.call("error_text", reason))


## Iniciales de un nombre: 1–2 letras de las dos primeras palabras ("Felipe VI
## de Valois" -> "FV", "Juana" -> "J"). Se usa como fallback cuando no hay
## retrato TSB (herederos, personajes sin arte).
func initials_of(full_name: String) -> String:
	var words: PackedStringArray = full_name.strip_edges().split(" ", false)
	var out: String = ""
	for i in range(mini(2, words.size())):
		var word: String = words[i]
		if word.is_empty():
			continue
		out += word.substr(0, 1).to_upper()
	return out


func make_root_margin(top: int = 104, left: int = 36, right: int = 36, bottom: int = 28) -> MarginContainer:
	var margin: MarginContainer = MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", left)
	margin.add_theme_constant_override("margin_top", top)
	margin.add_theme_constant_override("margin_right", right)
	margin.add_theme_constant_override("margin_bottom", bottom)
	return margin


func make_help_button(context_id: String, text: String = "?") -> Button:
	var button: Button = Button.new()
	button.name = "HelpButton"
	button.text = text
	UIStyle.apply_button(button, "secondary", true)
	button.custom_minimum_size.x = 54 if text == "?" else 210
	button.pressed.connect(func() -> void: ui.show_help(context_id))
	return button


func make_close_button(button_name: String, text: String, on_pressed: Callable) -> Button:
	var button: Button = Button.new()
	button.name = button_name
	button.text = text
	UIStyle.apply_button(button, "secondary", false)
	button.custom_minimum_size.x = 160
	button.pressed.connect(on_pressed)
	return button
