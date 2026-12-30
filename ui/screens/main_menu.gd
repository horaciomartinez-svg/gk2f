extends BaseScreen
## Menú principal. R7 §1: incluye el control «Volumen música» (HSlider 0..100)
## persistido por el autoload `Music` en user://settings.cfg. Los textos son
## constantes internas de este script para no depender de es.json.

const MUSIC_VOLUME_LABEL := "Volumen música"
const MUSIC_VOLUME_VALUE_FMT := "%d %%"
const MUSIC_DEFAULT_VOLUME := 70


func get_help_context() -> String:
	return "main_menu"


func build() -> void:
	var margin: MarginContainer = make_root_margin(44, 90, 90, 40)
	var page: VBoxContainer = VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	margin.add_child(page)

	var top: HBoxContainer = HBoxContainer.new()
	page.add_child(top)
	var phase_label: Label = UIStyle.make_label("GK2F  ·  FASE R1  ·  NÚCLEO JUGABLE", 17, UIStyle.COLOR_GOLD)
	top.add_child(phase_label)
	var top_spacer: Control = Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(top_spacer)
	top.add_child(make_help_button("main_menu", "?"))

	var upper_spacer: Control = Control.new()
	upper_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(upper_spacer)

	var brand: Label = UIStyle.make_label("GK2F", 132, UIStyle.COLOR_GOLD)
	brand.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(brand)
	var subtitle: Label = UIStyle.make_label("CRÓNICA DE LOS REINOS  ·  1337", 32, UIStyle.COLOR_TEXT)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(subtitle)
	var tagline: Label = UIStyle.make_label("Un motor de gran estrategia por turnos", 24, UIStyle.COLOR_MUTED)
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tagline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(tagline)

	var ornament: ColorRect = ColorRect.new()
	ornament.color = UIStyle.COLOR_GOLD
	ornament.custom_minimum_size = Vector2(110, 3)
	ornament.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	page.add_child(ornament)

	var gap: Control = Control.new()
	gap.custom_minimum_size.y = 26
	page.add_child(gap)

	var menu_center: CenterContainer = CenterContainer.new()
	menu_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(menu_center)
	var menu: VBoxContainer = VBoxContainer.new()
	menu.add_theme_constant_override("separation", 16)
	menu_center.add_child(menu)
	var new_button: Button = Button.new()
	new_button.name = "NewGameButton"
	new_button.text = "Nueva partida"
	UIStyle.apply_button(new_button, "primary", false)
	new_button.custom_minimum_size.x = 460
	menu.add_child(new_button)
	new_button.pressed.connect(_on_new_game_pressed)
	var load_button: Button = Button.new()
	load_button.name = "LoadGameButton"
	load_button.text = "Cargar partida"
	UIStyle.apply_button(load_button, "secondary", false)
	load_button.custom_minimum_size.x = 460
	menu.add_child(load_button)
	load_button.pressed.connect(_on_load_game_pressed)
	var quit_button: Button = Button.new()
	quit_button.name = "QuitButton"
	quit_button.text = "Salir"
	UIStyle.apply_button(quit_button, "secondary", false)
	quit_button.custom_minimum_size.x = 460
	menu.add_child(quit_button)
	quit_button.pressed.connect(_on_quit_pressed)

	# R7 §1 — control de volumen de música (persistido por el autoload Music).
	var volume_center: CenterContainer = CenterContainer.new()
	volume_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(volume_center)
	var volume_row: HBoxContainer = HBoxContainer.new()
	volume_row.name = "MusicVolumeRow"
	volume_row.add_theme_constant_override("separation", 12)
	volume_center.add_child(volume_row)
	var volume_label: Label = UIStyle.make_label(MUSIC_VOLUME_LABEL, 20, UIStyle.COLOR_MUTED)
	volume_label.name = "MusicVolumeLabel"
	volume_row.add_child(volume_label)
	var volume_slider: HSlider = HSlider.new()
	volume_slider.name = "MusicVolumeSlider"
	volume_slider.min_value = 0.0
	volume_slider.max_value = 100.0
	volume_slider.step = 1.0
	volume_slider.tooltip_text = MUSIC_VOLUME_LABEL
	volume_slider.custom_minimum_size = Vector2(260, 28)
	volume_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	volume_slider.value = _music_volume()
	volume_row.add_child(volume_slider)
	var volume_value: Label = UIStyle.make_label(MUSIC_VOLUME_VALUE_FMT % int(round(volume_slider.value)), 20, UIStyle.COLOR_GOLD)
	volume_value.name = "MusicVolumeValue"
	volume_value.custom_minimum_size.x = 64
	volume_row.add_child(volume_value)
	volume_slider.value_changed.connect(_on_music_volume_changed.bind(volume_slider, volume_value))

	var lower_spacer: Control = Control.new()
	lower_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(lower_spacer)
	var footer: Label = UIStyle.make_label("FASE R1  ·  SIN ARTE GENERADO  ·  GODOT 4.7.2  ·  OMG + MCP", 17, UIStyle.COLOR_MUTED)
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(footer)


func _on_new_game_pressed() -> void:
	ui.go_to("new_game")


func _on_load_game_pressed() -> void:
	ui.push_screen("save_load", {"mode": "load", "from_main": true})


func _on_quit_pressed() -> void:
	get_tree().quit()


func _music() -> Node:
	return get_node_or_null("/root/Music")


func _music_volume() -> float:
	var music: Node = _music()
	if music != null and music.has_method("get_volume_0_100"):
		return float(music.call("get_volume_0_100"))
	return float(MUSIC_DEFAULT_VOLUME)


func _on_music_volume_changed(value: float, _slider: HSlider, value_label: Label) -> void:
	var music: Node = _music()
	if music != null and music.has_method("set_volume_0_100"):
		music.call("set_volume_0_100", value)
	if is_instance_valid(value_label):
		value_label.text = MUSIC_VOLUME_VALUE_FMT % int(round(value))
