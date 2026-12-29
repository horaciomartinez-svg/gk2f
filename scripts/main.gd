extends Control
## Escena principal: entrega el Control raíz a UIManager, que construye el shell
## y navega a la primera pantalla.


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ui: UIManager = get_node_or_null("/root/UI") as UIManager
	if ui == null:
		push_error("Main: autoload UI no disponible")
		return
	ui.attach(self)
