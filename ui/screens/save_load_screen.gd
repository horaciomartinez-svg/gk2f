extends BaseScreen

const SLOT_DEFS := [
	{"slot": "slot_1", "label": "Ranura 1"},
	{"slot": "slot_2", "label": "Ranura 2"},
	{"slot": "slot_3", "label": "Ranura 3"},
	{"slot": "autosave", "label": "Autosave"},
]

var _mode: String = "save"
var _from_main: bool = false
var _toast: String = ""
var _toast_is_error: bool = false


func get_help_context() -> String:
	return "save_load"


func build() -> void:
	_mode = str(params.get("mode", "save"))
	_from_main = bool(params.get("from_main", false))
	_toast = str(params.get("toast", ""))
	_toast_is_error = bool(params.get("toast_is_error", false))
	if not ui.in_game or _mode == "":
		_mode = "load"
	if _mode != "save" and _mode != "load":
		_mode = "load"
	var state: GameState = get_node("/root/State") as GameState
	var engine: TurnEngine = get_node("/root/Engine") as TurnEngine
	var save: SaveManager = get_node("/root/Save") as SaveManager
	var top_margin: int = 104 if ui.in_game else 44
	var margin: MarginContainer = make_root_margin(top_margin, 80, 80, 36)
	var page: VBoxContainer = VBoxContainer.new()
	page.add_theme_constant_override("separation", 14)
	margin.add_child(page)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	page.add_child(header)
	var title_box: VBoxContainer = VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 2)
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_box)
	var heading: String = "Guardar partida" if _mode == "save" else "Cargar partida"
	title_box.add_child(UIStyle.make_label(heading, 44, UIStyle.COLOR_TEXT))
	title_box.add_child(UIStyle.make_label("Tres ranuras manuales y una ranura automática · %s" % SaveManager.SAVE_DIR, 21, UIStyle.COLOR_MUTED))
	header.add_child(make_help_button("save_load", "?"))

	if _toast != "":
		var toast_label: Label = UIStyle.make_label(_toast, 22, UIStyle.COLOR_DANGER if _toast_is_error else UIStyle.COLOR_GOOD, true)
		toast_label.name = "ToastLabel"
		page.add_child(toast_label)

	var existing: Dictionary = {}
	for info in save.get_save_slots():
		if typeof(info) == TYPE_DICTIONARY:
			existing[str((info as Dictionary).get("slot", ""))] = info

	var slots_box: VBoxContainer = VBoxContainer.new()
	slots_box.name = "SlotsList"
	slots_box.add_theme_constant_override("separation", 12)
	slots_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(slots_box)
	for definition in SLOT_DEFS:
		var slot_id: String = str(definition["slot"])
		var slot_label: String = str(definition["label"])
		var info: Dictionary = existing.get(slot_id, {})
		var is_auto: bool = slot_id == "autosave"
		var card: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_GOLD_DARK if _mode == "save" and slot_id == "slot_1" else UIStyle.COLOR_BORDER, 1, 14, 22))
		card.name = "SlotCard_" + slot_id
		slots_box.add_child(card)
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		card.add_child(row)
		var badge: VBoxContainer = VBoxContainer.new()
		badge.custom_minimum_size.x = 170
		badge.add_theme_constant_override("separation", 2)
		row.add_child(badge)
		badge.add_child(UIStyle.make_label(slot_label, 27, UIStyle.COLOR_GOLD))
		badge.add_child(UIStyle.make_label("AUTOSAVE" if is_auto else "RANURA MANUAL", 13, UIStyle.COLOR_MUTED))
		var info_box: VBoxContainer = VBoxContainer.new()
		info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_box.add_theme_constant_override("separation", 3)
		row.add_child(info_box)
		if info.is_empty():
			var empty_title: Label = UIStyle.make_label("Vacía", 25, UIStyle.COLOR_MUTED)
			empty_title.name = "SlotEmptyLabel_" + slot_id
			info_box.add_child(empty_title)
			info_box.add_child(UIStyle.make_label("No hay datos guardados en esta ranura.", 19, UIStyle.COLOR_MUTED, true))
		else:
			var q: int = int(info.get("quarter", 1))
			var y: int = int(info.get("year", 1337))
			var faction_id: String = str(info.get("player_faction", ""))
			var season_name: String = engine.get_season_name(q) if engine != null else "—"
			var meta: Label = UIStyle.make_label("%s %d  ·  %s  ·  semilla %d" % [season_name, y, state.get_faction_name(faction_id), int(info.get("seed", 0))], 24, UIStyle.COLOR_TEXT, true)
			meta.name = "SlotMetaLabel_" + slot_id
			info_box.add_child(meta)
			var detail: Label = UIStyle.make_label("Versión %d  ·  guardado %s" % [int(info.get("version", 0)), _format_timestamp(str(info.get("saved_at_utc", "")))], 18, UIStyle.COLOR_MUTED, true)
			detail.name = "SlotDetailLabel_" + slot_id
			info_box.add_child(detail)
		if is_auto and _mode == "save":
			var auto_note: Label = UIStyle.make_label("Automática", 20, UIStyle.COLOR_MUTED)
			auto_note.custom_minimum_size.x = 178
			auto_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			auto_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(auto_note)
		else:
			var slot_button: Button = Button.new()
			slot_button.name = "SlotButton_" + slot_id
			if _mode == "save":
				slot_button.text = "Sobrescribir" if not info.is_empty() else "Guardar"
				UIStyle.apply_button(slot_button, "primary" if slot_id == "slot_1" else "secondary", false)
				slot_button.disabled = not ui.in_game
				slot_button.pressed.connect(_on_save_slot_pressed.bind(slot_id, slot_label))
			else:
				slot_button.text = "Cargar"
				UIStyle.apply_button(slot_button, "primary" if not info.is_empty() else "secondary", false)
				slot_button.disabled = info.is_empty()
				slot_button.pressed.connect(_on_load_slot_pressed.bind(slot_id, slot_label))
			slot_button.custom_minimum_size.x = 178
			slot_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(slot_button)

	var footer_row: HBoxContainer = HBoxContainer.new()
	footer_row.add_theme_constant_override("separation", 14)
	page.add_child(footer_row)
	var cancel_button: Button = make_close_button("CancelButton", "Volver", _on_cancel_pressed)
	cancel_button.custom_minimum_size.x = 180
	footer_row.add_child(cancel_button)
	var footer_note: Label = UIStyle.make_label("El autosave se escribe automáticamente después de cada turno confirmado. Las ranuras manuales conservan la versión, semilla y facción en su cabecera.", 18, UIStyle.COLOR_MUTED, true)
	footer_row.add_child(footer_note)


func _format_timestamp(value: String) -> String:
	if value == "":
		return "—"
	var text: String = value.replace("T", " ").trim_suffix("Z")
	return text + " UTC"


func _on_save_slot_pressed(slot: String, slot_label: String) -> void:
	var save: SaveManager = get_node_or_null("/root/Save") as SaveManager
	if save == null:
		_reload_view("El gestor de guardado no está disponible.", true)
		return
	if save.save_game(slot):
		_reload_view("Partida guardada en %s." % slot_label, false)
	else:
		_reload_view("No se pudo guardar en %s." % slot_label, true)


func _on_load_slot_pressed(slot: String, slot_label: String) -> void:
	var save: SaveManager = get_node_or_null("/root/Save") as SaveManager
	if save == null or not save.load_game(slot):
		_reload_view("No se pudo cargar %s." % slot_label, true)
		return
	ui.enter_game()
	ui.go_to("map")


func _on_cancel_pressed() -> void:
	if not ui.pop_screen():
		ui.go_to("map" if ui.in_game else "main_menu")


func _reload_view(toast_text: String, is_error: bool) -> void:
	params["toast"] = toast_text
	params["toast_is_error"] = is_error
	for child in get_children():
		if child is Control:
			(child as Control).visible = false
		child.queue_free()
	build()
