extends RefCounted
## R7 §2 — Panel del Consejero (UI) reutilizable en mapa y Consejo.
##
## `create(prefix, area, portrait_size)` construye el PanelContainer con portrait
## + propuesta + botón «Hacerlo» + feedback; `refresh()` lo recalcula desde el
## estado (nunca desde variables locales) y `wire()` conecta el botón, que llama
## a R7Advisor.execute() (mismas APIs/gating que los ministerios) y refresca HUD.
##
## Prefijos de nodos:
##   mapa   (prefix ""):   AdvisorProposalPanel / AdvisorPortrait /
##                         AdvisorExecuteButton / AdvisorFeedbackLabel ...
##   consejo(prefix "R7"): R7AdvisorProposalPanel / R7AdvisorPortrait / ...
## El prefijo R7 evita chocar con las aserciones R1-R5 sobre `AdvisorPortrait`
## (retrato OMG del Consejero de economía) dentro del Consejo.
##
## `area == ""` (o "map") usa la propuesta destacada del mapa
## (R7Advisor.build_map_proposal: primera área ejecutable Familia → Diplomacia →
## Economía → Militar).

const Advisor := preload("res://ui/r7_advisor.gd")
const Portraits := preload("res://ui/court_portrait_map.gd")


## Construye el panel. `portrait_size` ≈ 88 (Consejo) o 120 (mapa).
## `host`: nodo en el árbol (la pantalla) desde el que resolver los autoloads.
static func create(prefix: String, area: String, portrait_size: int = 120, host: Node = null) -> PanelContainer:
	Advisor.set_host(host)
	var style: StyleBoxFlat = UIStyle.box(Color("#1c2d39"), UIStyle.COLOR_GOLD_DARK, 1, 12, 16, 10)
	style.border_width_left = 4
	# En el mapa el panel comparte columna con el gobernante y la ficha de región:
	# tipografía un punto más compacta para que quepa siempre con el HUD visible.
	var compact: bool = prefix == ""
	var panel: PanelContainer = UIStyle.make_panel(style)
	panel.name = prefix + "AdvisorProposalPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.set_meta("r7_prefix", prefix)
	panel.set_meta("r7_area", area)
	panel.set_meta("r7_map_mode", area == "" or area == "map")
	panel.set_meta("r7_portrait_size", portrait_size)

	var box: VBoxContainer = VBoxContainer.new()
	box.name = prefix + "AdvisorProposalBox"
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)

	var head: HBoxContainer = HBoxContainer.new()
	head.name = prefix + "AdvisorHead"
	head.add_theme_constant_override("separation", 12)
	box.add_child(head)

	# --- retrato grande del Consejero (pool R6; consejero/dama del sello) ------
	var info: Dictionary = Advisor.get_advisor_portrait()
	var state: GameState = Advisor._state_node()
	var accent: Color = Color(0, 0, 0, 0)
	if state != null and state.has_game:
		accent = state.get_faction_color(state.player_faction)
	var frame_colors: Array = Portraits._frame_colors(accent)
	var frame: PanelContainer = UIStyle.make_panel(UIStyle.box(frame_colors[0], frame_colors[1], 2, 8, 5, 5))
	frame.name = prefix + "AdvisorPortraitFrame"
	frame.custom_minimum_size = Vector2(portrait_size, portrait_size)
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	frame.set_meta("court_portrait_path", str(info.get("path", "")))
	frame.set_meta("court_pool_role", str(info.get("pool_role", "")))
	frame.set_meta("court_portrait_faction", str(info.get("faction", "")))
	frame.set_meta("court_advisor_source", str(info.get("source", "")))
	frame.set_meta("court_advisor_fallback", bool(info.get("fallback", false)))
	frame.set_meta("court_game_role", "advisor")
	head.add_child(frame)
	var texture: Texture2D = Advisor.advisor_texture(info)
	if texture != null:
		var portrait: TextureRect = TextureRect.new()
		portrait.name = prefix + "AdvisorPortrait"
		portrait.texture = texture
		portrait.custom_minimum_size = Vector2(portrait_size - 10, portrait_size - 10)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		portrait.tooltip_text = "Consejero del reino"
		frame.add_child(portrait)
	else:
		var mark: Label = UIStyle.make_label("·", 32, UIStyle.COLOR_GOLD)
		mark.name = prefix + "AdvisorPortraitFallbackMark"
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		frame.add_child(mark)

	var text_col: VBoxContainer = VBoxContainer.new()
	text_col.name = prefix + "AdvisorTextColumn"
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 2 if compact else 3)
	head.add_child(text_col)
	var eyebrow: Label = UIStyle.make_label("CONSEJERO", 11 if compact else 12, UIStyle.COLOR_GOLD)
	eyebrow.name = prefix + "AdvisorEyebrow"
	text_col.add_child(eyebrow)
	var title: Label = UIStyle.make_label("", 19 if compact else 20, UIStyle.COLOR_TEXT, true)
	title.name = prefix + "AdvisorTitle"
	text_col.add_child(title)
	var body: Label = UIStyle.make_label("", 14 if compact else 15, UIStyle.COLOR_MUTED, true)
	body.name = prefix + "AdvisorBody"
	text_col.add_child(body)
	var effect: Label = UIStyle.make_label("", 13 if compact else 14, UIStyle.COLOR_GOLD, true)
	effect.name = prefix + "AdvisorEffect"
	text_col.add_child(effect)

	var actions: HBoxContainer = HBoxContainer.new()
	actions.name = prefix + "AdvisorActions"
	actions.add_theme_constant_override("separation", 10)
	box.add_child(actions)
	var button: Button = Button.new()
	button.name = prefix + "AdvisorExecuteButton"
	button.text = Advisor.BUTTON_TEXT
	button.focus_mode = Control.FOCUS_NONE
	UIStyle.apply_button(button, "primary", false)
	button.custom_minimum_size = Vector2(170, 42)
	actions.add_child(button)
	var hint: Label = UIStyle.make_label("", 13 if compact else 14, UIStyle.COLOR_MUTED, true)
	hint.name = prefix + "AdvisorHint"
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.add_child(hint)

	var feedback: Label = UIStyle.make_label("", 14 if compact else 15, UIStyle.COLOR_GOOD, true)
	feedback.name = prefix + "AdvisorFeedbackLabel"
	feedback.visible = false
	box.add_child(feedback)

	refresh(panel, area, host)
	return panel


## Conecta el botón «Hacerlo»: ejecuta la propuesta (mismas APIs que el
## ministerio), sincroniza el HUD (PG/tesoro) y deja el resultado en pantalla.
static func wire(panel: PanelContainer, ui: UIManager) -> void:
	if panel == null:
		return
	var button: Button = panel.find_child(str(panel.get_meta("r7_prefix", "")) + "AdvisorExecuteButton", true, false) as Button
	if button == null:
		return
	if button.pressed.get_connections().is_empty():
		button.pressed.connect(_on_execute_pressed.bind(panel, ui))


static func _on_execute_pressed(panel: PanelContainer, ui: UIManager) -> void:
	if not is_instance_valid(panel):
		return
	Advisor.set_host(ui)
	var area: String = _area_for_execute(panel, ui)
	var result: Dictionary = Advisor.execute(area, ui)
	if ui != null and ui.has_method("sync_from_state"):
		ui.sync_from_state()
	var prefix: String = str(panel.get_meta("r7_prefix", ""))
	if prefix == "":
		refresh(panel, "", ui)
	else:
		refresh(panel, area, ui)
	show_feedback(panel, str(result.get("text", "")), bool(result.get("ok", false)))


## Área que ejecutará el botón: en el mapa, la propuesta destacada actual.
static func _area_for_execute(panel: PanelContainer, host: Node = null) -> String:
	if bool(panel.get_meta("r7_map_mode", false)):
		return str(Advisor.build_map_proposal(host).get("area", "family"))
	return str(panel.get_meta("r7_area", "family"))


## Recalcula el panel desde el estado. `area` "" o "map" = propuesta destacada.
static func refresh(panel: PanelContainer, area: String, host: Node = null) -> void:
	if not is_instance_valid(panel):
		return
	if host != null:
		Advisor.set_host(host)
	elif panel.is_inside_tree():
		Advisor.set_host(panel)
	var prefix: String = str(panel.get_meta("r7_prefix", ""))
	var map_mode: bool = area == "" or area == "map"
	var proposal: Dictionary = Advisor.build_map_proposal(host) if map_mode else Advisor.build_proposal(area, host)
	var shown_area: String = str(proposal.get("area", area))
	panel.set_meta("r7_map_mode", map_mode)
	panel.set_meta("r7_area", shown_area)
	panel.set_meta("r7_proposal", proposal)
	panel.set_meta("r7_available", bool(proposal.get("available", false)))
	panel.set_meta("r7_executable", bool(proposal.get("executable", false)))

	var eyebrow: Label = panel.find_child(prefix + "AdvisorEyebrow", true, false) as Label
	var title: Label = panel.find_child(prefix + "AdvisorTitle", true, false) as Label
	var body: Label = panel.find_child(prefix + "AdvisorBody", true, false) as Label
	var effect: Label = panel.find_child(prefix + "AdvisorEffect", true, false) as Label
	var button: Button = panel.find_child(prefix + "AdvisorExecuteButton", true, false) as Button
	var hint: Label = panel.find_child(prefix + "AdvisorHint", true, false) as Label
	if eyebrow != null:
		eyebrow.text = str(proposal.get("eyebrow", "CONSEJERO"))
	if title != null:
		title.text = str(proposal.get("title", ""))
	if body != null:
		var parts: Array[String] = []
		var motive: String = str(proposal.get("motive", ""))
		var detail: String = str(proposal.get("detail", ""))
		if motive != "":
			parts.append(motive)
		if detail != "":
			parts.append(detail)
		body.text = "\n".join(parts)
		body.visible = not body.text.is_empty()
	if effect != null:
		var effect_text: String = str(proposal.get("effect", ""))
		effect.text = ("Efecto: " + effect_text) if effect_text != "" else ""
		effect.visible = not effect_text.is_empty()
	if button != null:
		button.text = str(proposal.get("button_text", Advisor.BUTTON_TEXT))
		var advice_only: bool = bool(proposal.get("advice_only", false))
		var executable: bool = bool(proposal.get("executable", false))
		button.disabled = not executable
		var why: String = ""
		if advice_only:
			why = Advisor.advice_only_note(str(proposal.get("difficulty", "")))
		elif not bool(proposal.get("available", false)):
			why = Advisor.proposal_blocked_text(proposal)
		button.tooltip_text = why
		if hint != null:
			if advice_only:
				hint.text = why
			elif why != "":
				hint.text = why
			elif int(proposal.get("pg_cost", 0)) > 0:
				hint.text = "Coste: %d PG · misma orden que el ministerio." % int(proposal.get("pg_cost", 0))
			else:
				hint.text = "Sin coste de PG · misma orden que el ministerio."
			hint.add_theme_color_override("font_color", UIStyle.COLOR_GOLD if bool(proposal.get("available", false)) or advice_only else UIStyle.COLOR_DANGER)


## Deja el resultado de la última ejecución en pantalla (verde/rojo).
## En el mapa (prefix "") el resultado sustituye a la línea de efecto dentro del
## mismo panel: así el panel no crece y siempre cabe encima del HUD sin tapar
## el mapa. En el Consejo usa la línea de feedback propia bajo el botón.
static func show_feedback(panel: PanelContainer, message: String, ok: bool) -> void:
	if not is_instance_valid(panel):
		return
	var prefix: String = str(panel.get_meta("r7_prefix", ""))
	panel.set_meta("r7_last_feedback", message)
	if prefix == "":
		var effect: Label = panel.find_child("AdvisorEffect", true, false) as Label
		if effect != null:
			effect.text = message
			effect.visible = message != ""
			effect.add_theme_color_override("font_color", UIStyle.COLOR_GOOD if ok else UIStyle.COLOR_DANGER)
		var hidden_feedback: Label = panel.find_child("AdvisorFeedbackLabel", true, false) as Label
		if hidden_feedback != null:
			hidden_feedback.text = ""
			hidden_feedback.visible = false
		return
	var feedback: Label = panel.find_child(prefix + "AdvisorFeedbackLabel", true, false) as Label
	if feedback == null:
		return
	feedback.text = message
	feedback.visible = message != ""
	feedback.add_theme_color_override("font_color", UIStyle.COLOR_GOOD if ok else UIStyle.COLOR_DANGER)


static func clear_feedback(panel: PanelContainer) -> void:
	show_feedback(panel, "", true)
