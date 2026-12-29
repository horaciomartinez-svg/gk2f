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
