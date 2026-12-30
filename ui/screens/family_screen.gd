extends BaseScreen
## R4 — Consejo → Familia: árbol dinástico (consulta gratuita), matrimonio (1 PG)
## y educación de los hijos menores (1 PG). Todos los textos vía fam_text/dip_text.
## R6 §10 — Todos los personajes muestran retrato: el gobernante conserva su
## retrato TSB (`get_ruler_portrait_path`) y el resto (cónyuge, heredero, hijos,
## parientes y cortesanos) usa el pool de corte vía `CourtPortraitMap` (JSON
## `content/tsb/data/court_portraits.json`). Sin placeholders de iniciales.

const TABS: Array = ["tree", "marriage", "educate"]
const Portraits := preload("res://ui/court_portrait_map.gd")

var _fam: Node
var _dip: Node
var _state: GameState
var _tab: String = "tree"
var _message: String = ""
var _message_ok: bool = true
var _selected_child: String = ""
var _selected_target: String = ""
var _selected_edu_child: String = ""
var _selected_edu: String = ""
var _content: VBoxContainer


func get_help_context() -> String:
	return "family"


func build() -> void:
	_fam = fam()
	_dip = dip()
	_state = get_node_or_null("/root/State") as GameState
	if _fam == null or _state == null:
		return
	_tab = str(params.get("tab", "tree"))
	if not TABS.has(_tab):
		_tab = "tree"
	_message = str(params.get("message", ""))
	_message_ok = bool(params.get("message_ok", true))
	_selected_child = str(params.get("child", ""))
	_selected_target = str(params.get("target", ""))
	_selected_edu_child = str(params.get("edu_child", ""))
	_selected_edu = str(params.get("edu", ""))

	var margin: MarginContainer = make_root_margin(104, 36, 36, 28)
	var page: VBoxContainer = VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	margin.add_child(page)

	# ---------------------------------------------------------------- cabecera
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	page.add_child(header)
	var title_box: VBoxContainer = VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 2)
	header.add_child(title_box)
	title_box.add_child(UIStyle.make_label(fam_text("screens.family.title"), 42, UIStyle.COLOR_TEXT))
	title_box.add_child(UIStyle.make_label(fam_text("screens.family.subtitle"), 21, UIStyle.COLOR_MUTED))
	var header_spacer: Control = Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	header.add_child(make_help_button("family", "?"))
	var back_button: Button = _make_button("BackButton", fam_text("screens.family.back"), "secondary", true, _on_back_pressed)
	back_button.custom_minimum_size.x = 230
	header.add_child(back_button)

	# ---------------------------------------------------------------- pestañas
	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.name = "FamilyTabs"
	tabs.add_theme_constant_override("separation", 10)
	page.add_child(tabs)
	for tab_id in TABS:
		var tab_button: Button = _make_button("FamilyTab_" + str(tab_id), fam_text("screens.family.tab_" + str(tab_id)), "primary" if str(tab_id) == _tab else "secondary", true, _on_tab_pressed.bind(str(tab_id)))
		tab_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab_button.custom_minimum_size.y = 46
		tabs.add_child(tab_button)

	# ---------------------------------------------------------------- contenido
	var content: HBoxContainer = HBoxContainer.new()
	content.add_theme_constant_override("separation", 22)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(content)

	var left: VBoxContainer = VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 8)
	content.add_child(left)

	var panel: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL, UIStyle.COLOR_BORDER, 1, 14, 22))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(panel)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "FamilyScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	_content = VBoxContainer.new()
	_content.name = "FamilyContent"
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 10)
	scroll.add_child(_content)

	# Aviso de la pestaña (éxito/rechazo); queda fijo bajo el panel con scroll.
	if _tab != "tree":
		var feedback: Label = UIStyle.make_label(_message, 21, UIStyle.COLOR_GOOD if _message_ok else UIStyle.COLOR_DANGER, true)
		feedback.name = "MarriageFeedback" if _tab == "marriage" else "EducateFeedback"
		feedback.visible = _message != ""
		feedback.add_theme_color_override("font_outline_color", Color(0.04, 0.07, 0.1, 0.9))
		feedback.add_theme_constant_override("outline_size", 4)
		left.add_child(feedback)

	# Pie fijo con la ayuda de la pestaña y la acción principal.
	var footer: HBoxContainer = HBoxContainer.new()
	footer.name = "FamilyFooter"
	footer.add_theme_constant_override("separation", 12)
	left.add_child(footer)

	match _tab:
		"marriage":
			_build_marriage()
			footer.add_child(_make_help_button("FamilyHelpButton_Marriage", "family_marriage"))
			var spacer_m: Control = Control.new()
			spacer_m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			footer.add_child(spacer_m)
			var marry_button: Button = _make_button("MarryButton", fam_text("screens.family.marry_button"), "primary", false, _on_marry_pressed)
			marry_button.custom_minimum_size.x = 320
			footer.add_child(marry_button)
		"educate":
			_build_educate()
			footer.add_child(_make_help_button("FamilyHelpButton_Educate", "family_educate"))
			var spacer_e: Control = Control.new()
			spacer_e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			footer.add_child(spacer_e)
			var educate_button: Button = _make_button("EducateButton", fam_text("screens.family.educate_button"), "primary", false, _on_educate_pressed)
			educate_button.custom_minimum_size.x = 320
			footer.add_child(educate_button)
		_:
			_build_tree()
			footer.add_child(_make_help_button("FamilyHelpButton_Tree", "family_tree"))
			var spacer_t: Control = Control.new()
			spacer_t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			footer.add_child(spacer_t)

	# ---------------------------------------------------------------- columna derecha
	var right: VBoxContainer = VBoxContainer.new()
	right.custom_minimum_size.x = 440
	right.add_theme_constant_override("separation", 12)
	content.add_child(right)
	add_advisor("family", right)
	_build_summary(right)


# ---------------------------------------------------------------------------
# Árbol dinástico
# ---------------------------------------------------------------------------

func _build_tree() -> void:
	var player: String = _state.player_faction
	var tree: Dictionary = _fam.call("get_tree_data", player)
	var ruler: Dictionary = tree.get("ruler", {})
	var spouse: Dictionary = tree.get("spouse", {})
	var children: Array = tree.get("children", [])
	var relatives: Array = tree.get("relatives", [])
	var courtiers: Array = tree.get("courtiers", [])
	var heir: Dictionary = tree.get("heir", {})
	var majority: int = int(tree.get("majority_age", 16))
	var ruler_name: String = str(ruler.get("name", ""))
	var ruler_color: Color = _state.get_faction_color(player)

	var top: HBoxContainer = HBoxContainer.new()
	top.name = "TreeTop"
	top.add_theme_constant_override("separation", 20)
	_content.add_child(top)

	# R6 §10 — Retrato TSB del gobernante (256×256). Si la Casa no tiene retrato
	# TSB (p. ej. un heredero que accede al trono), se usa el retrato del pool de
	# corte para el rol `ruler`; nunca iniciales. El marco/nodo se conserva.
	var portrait_path: String = str(_fam.call("get_ruler_portrait_path", player))
	var portrait_texture: Texture2D = Portraits.load_texture(portrait_path)
	if portrait_texture == null:
		portrait_texture = Portraits.portrait_for(player, ruler, "ruler")
	var frame: PanelContainer = UIStyle.make_panel(UIStyle.box(ruler_color.darkened(0.24), UIStyle.COLOR_GOLD, 2, 12, 6, 6))
	frame.name = "RulerPortraitFrame"
	frame.custom_minimum_size = Vector2(268, 268)
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(frame)
	if portrait_texture != null:
		var rect: TextureRect = TextureRect.new()
		rect.name = "RulerPortrait"
		rect.texture = portrait_texture
		rect.custom_minimum_size = Vector2(256, 256)
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.tooltip_text = fam_text("screens.family.portrait_alt", {"name": ruler_name})
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(rect)
	else:
		# Último recurso (sin TSB y sin ningún asset del pool legible): marca
		# neutra, nunca iniciales.
		var mark: Label = UIStyle.make_label("\u00b7", 68, UIStyle.COLOR_GOLD)
		mark.name = "PortraitFallbackMark"
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		frame.add_child(mark)

	# Datos del gobernante.
	var info: VBoxContainer = VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 4)
	top.add_child(info)
	info.add_child(UIStyle.make_label(fam_text("family.tree.eyebrow"), 14, UIStyle.COLOR_GOLD))
	var ruler_name_label: Label = UIStyle.make_label(ruler_name, 34, UIStyle.COLOR_TEXT, true)
	ruler_name_label.name = "RulerNameLabel"
	info.add_child(ruler_name_label)
	var ruler_meta: Label = UIStyle.make_label(fam_text("screens.family.ruler_meta", {
		"age": int(ruler.get("age", 0)),
		"command": int(ruler.get("command", 0)),
		"vigor": int(ruler.get("vigor", 0)),
		"vigor_max": int(ruler.get("vigor_max", 0)),
	}), 20, UIStyle.COLOR_GOLD, true)
	ruler_meta.name = "RulerMetaLabel"
	info.add_child(ruler_meta)
	var ruler_edu: Label = UIStyle.make_label(fam_text("screens.family.ruler_education", {"education": _education_name(ruler)}), 19, UIStyle.COLOR_MUTED, true)
	ruler_edu.name = "RulerEducationLabel"
	info.add_child(ruler_edu)

	# Cónyuge y heredero.
	var cards: VBoxContainer = VBoxContainer.new()
	cards.custom_minimum_size.x = 380
	cards.add_theme_constant_override("separation", 8)
	top.add_child(cards)
	var spouse_card: VBoxContainer = _card(cards, "SpouseCard", fam_text("family.tree.spouse_title"))
	if spouse.is_empty():
		spouse_card.add_child(_label("SpouseNameLabel", fam_text("screens.family.no_spouse"), 21, UIStyle.COLOR_MUTED, true))
	else:
		var spouse_row: HBoxContainer = HBoxContainer.new()
		spouse_row.name = "SpouseRow"
		spouse_row.add_theme_constant_override("separation", 12)
		spouse_card.add_child(spouse_row)
		spouse_row.add_child(_portrait_frame(spouse, "spouse", "SpousePortraitFrame"))
		var spouse_info: VBoxContainer = VBoxContainer.new()
		spouse_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spouse_info.add_theme_constant_override("separation", 2)
		spouse_row.add_child(spouse_info)
		spouse_info.add_child(_label("SpouseNameLabel", str(spouse.get("name", "")), 22, UIStyle.COLOR_TEXT, true))
		spouse_info.add_child(_label("SpouseMetaLabel", fam_text("screens.family.spouse_meta", {
			"age": int(spouse.get("age", 0)),
			"vigor": int(spouse.get("vigor", 0)),
			"vigor_max": int(spouse.get("vigor_max", 0)),
		}), 17, UIStyle.COLOR_MUTED, true))
	var heir_card: VBoxContainer = _card(cards, "HeirCard", fam_text("family.tree.heir_title"))
	if heir.is_empty():
		heir_card.add_child(_label("HeirNameLabel", fam_text("screens.family.no_heir"), 21, UIStyle.COLOR_MUTED, true))
		heir_card.add_child(_label("HeirMetaLabel", "", 17, UIStyle.COLOR_MUTED, true))
	else:
		var heir_name: String = str(heir.get("name", ""))
		var heir_row: HBoxContainer = HBoxContainer.new()
		heir_row.name = "HeirRow"
		heir_row.add_theme_constant_override("separation", 12)
		heir_card.add_child(heir_row)
		heir_row.add_child(_portrait_frame(heir, "heir", "HeirPortraitFrame"))
		var heir_info: VBoxContainer = VBoxContainer.new()
		heir_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		heir_info.add_theme_constant_override("separation", 2)
		heir_row.add_child(heir_info)
		heir_info.add_child(_label("HeirNameLabel", heir_name, 22, UIStyle.COLOR_TEXT, true))
		var is_regency: bool = bool(heir.get("regency", false))
		var heir_meta_text: String = fam_text("screens.family.heir_meta_regency" if is_regency else "screens.family.heir_meta", {
			"name": heir_name,
			"command": int(heir.get("command", 0)),
		})
		heir_info.add_child(_label("HeirMetaLabel", heir_meta_text, 17, UIStyle.COLOR_GOLD, true))
		if is_regency:
			heir_info.add_child(_label("HeirRegencyTag", fam_text("family.tree.regency"), 16, UIStyle.COLOR_DANGER, true))

	# Orden de sucesión y regencia.
	var succession_names: Array[String] = _succession_names(tree, majority)
	var order_text: String = " \u2192 ".join(succession_names) if not succession_names.is_empty() else fam_text("screens.family.no_heir")
	var succession_text: String = fam_text("screens.family.succession_order", {"order": order_text})
	if bool(heir.get("regency", false)):
		succession_text += " \u00b7 " + fam_text("screens.family.succession_regency", {"age": majority})
	var succession_label: Label = UIStyle.make_label(succession_text, 19, UIStyle.COLOR_TEXT, true)
	succession_label.name = "SuccessionLabel"
	_content.add_child(succession_label)
	var regency_note: Label = UIStyle.make_label(fam_text("screens.family.regency_note", {"age": majority}), 18, UIStyle.COLOR_DANGER, true)
	regency_note.name = "RegencyNote"
	regency_note.visible = bool(tree.get("regency", false)) or bool(heir.get("regency", false))
	_content.add_child(regency_note)

	# Tres columnas: hijos, parientes y cortesanos.
	var lists: HBoxContainer = HBoxContainer.new()
	lists.name = "FamilyLists"
	lists.add_theme_constant_override("separation", 16)
	_content.add_child(lists)

	var children_col: VBoxContainer = _list_column(fam_text("family.tree.children_title"))
	lists.add_child(children_col)
	var children_list: VBoxContainer = VBoxContainer.new()
	children_list.name = "ChildrenList"
	children_list.add_theme_constant_override("separation", 6)
	children_col.add_child(children_list)
	if children.is_empty():
		children_list.add_child(UIStyle.make_label(fam_text("screens.family.no_children"), 18, UIStyle.COLOR_MUTED, true))
	for child_value in children:
		if typeof(child_value) == TYPE_DICTIONARY:
			children_list.add_child(_make_child_row(child_value, majority))

	var relatives_col: VBoxContainer = _list_column(fam_text("family.tree.relatives_title"))
	lists.add_child(relatives_col)
	var relatives_list: VBoxContainer = VBoxContainer.new()
	relatives_list.name = "RelativesList"
	relatives_list.add_theme_constant_override("separation", 6)
	relatives_col.add_child(relatives_list)
	if relatives.is_empty():
		relatives_list.add_child(UIStyle.make_label(fam_text("screens.family.no_relatives"), 18, UIStyle.COLOR_MUTED, true))
	for rel_value in relatives:
		if typeof(rel_value) == TYPE_DICTIONARY:
			relatives_list.add_child(_make_relative_row(rel_value))

	var courtiers_col: VBoxContainer = _list_column(fam_text("family.tree.courtiers_title"))
	lists.add_child(courtiers_col)
	var courtiers_list: VBoxContainer = VBoxContainer.new()
	courtiers_list.name = "CourtiersList"
	courtiers_list.add_theme_constant_override("separation", 6)
	courtiers_col.add_child(courtiers_list)
	if courtiers.is_empty():
		courtiers_list.add_child(UIStyle.make_label(fam_text("screens.family.no_courtiers"), 18, UIStyle.COLOR_MUTED, true))
	for courtier_value in courtiers:
		if typeof(courtier_value) == TYPE_DICTIONARY:
			courtiers_list.add_child(_make_courtier_row(courtier_value))


func _make_child_row(child: Dictionary, majority: int) -> PanelContainer:
	var child_id: String = str(child.get("id", ""))
	var age: int = int(child.get("age", 0))
	var panel: PanelContainer = UIStyle.make_panel(UIStyle.box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_BORDER_SOFT, 1, 10, 14, 8))
	panel.name = "ChildRow_" + child_id
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	row.add_child(_portrait_frame(child, "child", "ChildPortrait_" + child_id))
	var box: VBoxContainer = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 2)
	row.add_child(box)
	box.add_child(_label("ChildName_" + child_id, str(child.get("name", "")), 21, UIStyle.COLOR_TEXT, true))
	var status: String = _child_status(child, majority)
	var meta_text: String = fam_text("screens.family.child_meta", {
		"age": age,
		"status": status,
		"vigor": int(child.get("vigor", 0)),
		"vigor_max": int(child.get("vigor_max", 0)),
	})
	box.add_child(_label("ChildMeta_" + child_id, meta_text, 16, UIStyle.COLOR_MUTED, true))
	box.add_child(_label("ChildEducation_" + child_id, fam_text("screens.family.child_education", {"education": _education_name(child)}), 16, UIStyle.COLOR_GOLD, true))
	return panel


func _make_relative_row(person: Dictionary) -> PanelContainer:
	var person_id: String = str(person.get("id", ""))
	var panel: PanelContainer = UIStyle.make_panel(UIStyle.box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_BORDER_SOFT, 1, 10, 14, 8))
	panel.name = "RelativeRow_" + person_id
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	row.add_child(_portrait_frame(person, "relative", "RelativePortrait_" + person_id))
	var box: VBoxContainer = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 2)
	row.add_child(box)
	box.add_child(_label("RelativeName_" + person_id, str(person.get("name", "")), 21, UIStyle.COLOR_TEXT, true))
	var meta_text: String = fam_text("screens.family.relative_meta", {
		"relation": str(person.get("relation", "")),
		"age": int(person.get("age", 0)),
		"command": int(person.get("command", 0)),
		"vigor": int(person.get("vigor", 0)),
		"vigor_max": int(person.get("vigor_max", 0)),
	})
	box.add_child(_label("RelativeMeta_" + person_id, meta_text, 16, UIStyle.COLOR_MUTED, true))
	return panel


func _make_courtier_row(person: Dictionary) -> PanelContainer:
	var person_id: String = str(person.get("id", ""))
	var panel: PanelContainer = UIStyle.make_panel(UIStyle.box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_BORDER_SOFT, 1, 10, 14, 8))
	panel.name = "CourtierRow_" + person_id
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	row.add_child(_portrait_frame(person, "courtier", "CourtierPortrait_" + person_id))
	var box: VBoxContainer = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 2)
	row.add_child(box)
	box.add_child(_label("CourtierName_" + person_id, str(person.get("name", "")), 21, UIStyle.COLOR_TEXT, true))
	var meta_text: String = fam_text("screens.family.courtier_meta", {
		"age": int(person.get("age", 0)),
		"command": int(person.get("command", 0)),
		"vigor": int(person.get("vigor", 0)),
		"vigor_max": int(person.get("vigor_max", 0)),
	})
	box.add_child(_label("CourtierMeta_" + person_id, meta_text, 16, UIStyle.COLOR_MUTED, true))
	return panel


func _child_status(child: Dictionary, majority: int) -> String:
	var age: int = int(child.get("age", 0))
	if age < majority:
		return fam_text("family.tree.minor")
	if not bool(child.get("married", false)):
		return fam_text("family.tree.unmarried")
	var other_name: String = _married_faction_name(str(child.get("id", "")))
	if other_name != "":
		return fam_text("family.tree.married", {"faction": other_name})
	return fam_text("family.tree.adult")


func _married_faction_name(child_id: String) -> String:
	if _dip == null or child_id == "":
		return ""
	var player: String = _state.player_faction
	for mv in (_dip.call("get_marriages", player) as Array):
		if typeof(mv) != TYPE_DICTIONARY:
			continue
		var treaty: Dictionary = mv
		if str(treaty.get("child_id", "")) != child_id:
			continue
		var other: String = str(treaty.get("other", ""))
		if other == "":
			var a: String = str(treaty.get("a", ""))
			var b: String = str(treaty.get("b", ""))
			other = b if a == player else a
		if other != "":
			return _state.get_faction_name(other)
	return ""


func _succession_names(tree: Dictionary, majority: int) -> Array[String]:
	var out: Array[String] = []
	var info: Dictionary = _fam.call("get_succession_info", _state.player_faction)
	var order: Array = info.get("order", []) if typeof(info.get("order", [])) == TYPE_ARRAY else []
	if order.is_empty():
		order = ["adult_children", "minor_children", "relatives", "courtiers"]
	var children: Array = tree.get("children", [])
	var relatives: Array = tree.get("relatives", [])
	var courtiers: Array = tree.get("courtiers", [])
	for slot_value in order:
		match str(slot_value):
			"adult_children":
				_append_sorted_people(out, children, majority, -1)
			"minor_children":
				_append_sorted_people(out, children, 0, majority - 1)
			"relatives":
				_append_sorted_people(out, relatives, majority, -1)
			"courtiers":
				_append_sorted_people(out, courtiers, majority, -1)
			_:
				pass
	return out


func _append_sorted_people(out: Array[String], people: Array, min_age: int, max_age: int) -> void:
	var picked: Array = []
	for pv in people:
		if typeof(pv) != TYPE_DICTIONARY:
			continue
		var person: Dictionary = pv
		var age: int = int(person.get("age", 0))
		if age < min_age or (max_age >= 0 and age > max_age):
			continue
		if not bool(person.get("alive", true)):
			continue
		picked.append(person)
	picked.sort_custom(func(a: Variant, b: Variant) -> bool:
		var pa: Dictionary = a
		var pb: Dictionary = b
		if int(pa.get("age", 0)) != int(pb.get("age", 0)):
			return int(pa.get("age", 0)) > int(pb.get("age", 0))
		return str(pa.get("id", "")) < str(pb.get("id", "")))
	for pv in picked:
		var person: Dictionary = pv
		out.append(str(person.get("name", "")))


# ---------------------------------------------------------------------------
# Matrimonio
# ---------------------------------------------------------------------------

func _build_marriage() -> void:
	var player: String = _state.player_faction
	var min_age: int = int(_fam.call("_cfg", "rules.marriage_min_age", 16))
	_content.add_child(UIStyle.make_label(fam_text("screens.family.marriage_title"), 27, UIStyle.COLOR_GOLD))
	_content.add_child(UIStyle.make_label(fam_text("screens.family.marriage_hint"), 19, UIStyle.COLOR_MUTED, true))

	# --- hijos casaderos (o gobernante viudo) ---
	_content.add_child(UIStyle.make_label(fam_text("family.tree.children_title").to_upper(), 14, UIStyle.COLOR_GOLD))
	var suitors: HFlowContainer = HFlowContainer.new()
	suitors.name = "MarriageSuitors"
	suitors.add_theme_constant_override("h_separation", 10)
	suitors.add_theme_constant_override("v_separation", 6)
	_content.add_child(suitors)
	var eligible: Array = []
	for cv in (_fam.call("get_children_of", player) as Array):
		if typeof(cv) != TYPE_DICTIONARY:
			continue
		var child: Dictionary = cv
		if int(child.get("age", 0)) >= min_age and not bool(child.get("married", false)) and bool(child.get("alive", true)):
			eligible.append(child)
	var spouse: Dictionary = _fam.call("get_spouse", player)
	var ruler: Dictionary = _fam.call("get_ruler", player)
	var ruler_widower: bool = spouse.is_empty() and not bool(ruler.get("married", false))
	if _selected_child == "" and not eligible.is_empty():
		_selected_child = str((eligible[0] as Dictionary).get("id", ""))
	for child_value in eligible:
		var child: Dictionary = child_value
		var cid: String = str(child.get("id", ""))
		var child_button: Button = _make_button("MarriageChild_%s_Button" % cid, fam_text("screens.family.child_line", {
			"name": str(child.get("name", "")),
			"age": int(child.get("age", 0)),
			"education": _education_name(child),
		}), "primary" if _selected_child == cid else "secondary", true, _on_marriage_child_pressed.bind(cid))
		_add_character_button(suitors, "MarriageChild_%s" % cid, child, "child", child_button)
	if ruler_widower:
		var ruler_button: Button = _make_button("MarriageChild_ruler_Button", fam_text("screens.family.child_line", {
			"name": str(ruler.get("name", "")),
			"age": int(ruler.get("age", 0)),
			"education": _education_name(ruler),
		}), "primary" if _selected_child == "ruler" else "secondary", true, _on_marriage_child_pressed.bind("ruler"))
		_add_character_button(suitors, "MarriageChild_ruler", ruler, "ruler", ruler_button, str(_fam.call("get_ruler_portrait_path", player)))
	if eligible.is_empty() and not ruler_widower:
		var no_suitor: Label = UIStyle.make_label(fam_error("no_suitor"), 18, UIStyle.COLOR_MUTED, true)
		no_suitor.name = "NoSuitorLabel"
		suitors.add_child(no_suitor)

	# --- casas objetivo ---
	_content.add_child(UIStyle.make_label(fam_text("screens.diplomacy.relations_title"), 14, UIStyle.COLOR_GOLD))
	var grid: GridContainer = GridContainer.new()
	grid.name = "MarriageTargets"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(grid)
	for fid in _other_factions():
		var target_button: Button = _make_button("MarriageTarget_%s_Button" % fid, _target_line(fid), "primary" if _selected_target == fid else "secondary", true, _on_marriage_target_pressed.bind(fid))
		target_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		target_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		target_button.custom_minimum_size.x = 300
		grid.add_child(target_button)

	# --- previsión de aceptación ---
	var preview_text: String = fam_text("screens.family.selected_none")
	if _selected_target != "":
		var selector: String = "" if _selected_child == "ruler" else _selected_child
		var ev: Dictionary = _dip.call("evaluate_marriage", player, _selected_target, selector)
		preview_text = _acceptance_text(ev, "screens.family.acceptance_preview", "screens.family.acceptance_no")
	var preview_label: Label = UIStyle.make_label(preview_text, 21, UIStyle.COLOR_GOLD, true)
	preview_label.name = "MarriagePreviewLabel"
	_content.add_child(preview_label)


func _on_marriage_child_pressed(child_id: String) -> void:
	ui.go_to("family", {"tab": "marriage", "child": child_id, "target": _selected_target})


func _on_marriage_target_pressed(target_fid: String) -> void:
	ui.go_to("family", {"tab": "marriage", "child": _selected_child, "target": target_fid})


func _on_marry_pressed() -> void:
	var player: String = _state.player_faction
	var selector: String = "" if _selected_child == "ruler" else _selected_child
	var res: Dictionary = _fam.call("marry", player, _selected_target, selector)
	if bool(res.get("ok", false)):
		var key: String = "screens.family.marriage_ok_widow" if _selected_child == "ruler" else "screens.family.marriage_ok"
		var msg: String = fam_text(key, {
			"child": str(res.get("child", "")),
			"target": str(res.get("target_name", "")),
			"years": int(res.get("years", 0)),
			"bonus": int(res.get("bonus", 0)),
		})
		ui.go_to("family", {"tab": "marriage", "message": msg, "message_ok": true})
		return
	ui.go_to("family", {
		"tab": "marriage",
		"message": fam_error(str(res.get("reason", "invalid_argument"))),
		"message_ok": false,
		"child": _selected_child,
		"target": _selected_target,
	})


# ---------------------------------------------------------------------------
# Educación
# ---------------------------------------------------------------------------

func _build_educate() -> void:
	var player: String = _state.player_faction
	var majority: int = int(_fam.call("get_majority_age"))
	_content.add_child(UIStyle.make_label(fam_text("screens.family.educate_title"), 27, UIStyle.COLOR_GOLD))
	_content.add_child(UIStyle.make_label(fam_text("screens.family.educate_hint"), 19, UIStyle.COLOR_MUTED, true))
	var minors: Array = _fam.call("get_minor_children", player)
	if minors.is_empty():
		var empty: Label = UIStyle.make_label(fam_text("screens.family.no_minor_children"), 22, UIStyle.COLOR_MUTED, true)
		empty.name = "EducateEmptyLabel"
		_content.add_child(empty)
		return
	var ids: Array = []
	for mv in minors:
		if typeof(mv) == TYPE_DICTIONARY:
			ids.append(str((mv as Dictionary).get("id", "")))
	if _selected_edu_child == "" or not ids.has(_selected_edu_child):
		_selected_edu_child = str(ids[0])

	_content.add_child(UIStyle.make_label(fam_text("family.tree.children_title").to_upper(), 14, UIStyle.COLOR_GOLD))
	var children_row: HFlowContainer = HFlowContainer.new()
	children_row.name = "EducateChildren"
	children_row.add_theme_constant_override("h_separation", 10)
	children_row.add_theme_constant_override("v_separation", 6)
	_content.add_child(children_row)
	var selected_child: Dictionary = {}
	for mv in minors:
		if typeof(mv) != TYPE_DICTIONARY:
			continue
		var child: Dictionary = mv
		var cid: String = str(child.get("id", ""))
		if cid == _selected_edu_child:
			selected_child = child
		var child_button: Button = _make_button("EducateChild_%s_Button" % cid, fam_text("screens.family.child_line", {
			"name": str(child.get("name", "")),
			"age": int(child.get("age", 0)),
			"education": _education_name(child),
		}), "primary" if cid == _selected_edu_child else "secondary", true, _on_educate_child_pressed.bind(cid))
		_add_character_button(children_row, "EducateChild_%s" % cid, child, "child", child_button)

	var current_text: String = fam_text("screens.family.educate_current", {"education": _education_name(selected_child) if not selected_child.is_empty() else ""})
	var current_label: Label = UIStyle.make_label(current_text, 20, UIStyle.COLOR_TEXT, true)
	current_label.name = "EducateCurrentLabel"
	_content.add_child(current_label)

	_content.add_child(UIStyle.make_label(fam_text("screens.family.tab_educate").to_upper(), 14, UIStyle.COLOR_GOLD))
	var edu_ids: Array = _fam.call("get_education_ids")
	if _selected_edu == "" or not edu_ids.has(_selected_edu):
		_selected_edu = str(edu_ids[0]) if not edu_ids.is_empty() else ""
	var options: GridContainer = GridContainer.new()
	options.name = "EducateOptions"
	options.columns = mini(3, maxi(1, edu_ids.size()))
	options.add_theme_constant_override("h_separation", 12)
	options.add_theme_constant_override("v_separation", 8)
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(options)
	for edu_value in edu_ids:
		var edu: String = str(edu_value)
		var info: Dictionary = _fam.call("get_education_info", edu)
		var option_box: VBoxContainer = VBoxContainer.new()
		option_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option_box.add_theme_constant_override("separation", 4)
		options.add_child(option_box)
		var option_button: Button = _make_button("EducateOption_%s_Button" % edu, str(info.get("name", edu)), "primary" if _selected_edu == edu else "secondary", true, _on_educate_option_pressed.bind(edu))
		option_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option_box.add_child(option_button)
		option_box.add_child(UIStyle.make_label(str(info.get("description", "")), 16, UIStyle.COLOR_MUTED, true))
	# Nota de mayoría de edad (informativa, desde es.json).
	_content.add_child(UIStyle.make_label(fam_text("family.majority_age", {"age": majority}), 16, UIStyle.COLOR_MUTED, true))


func _on_educate_child_pressed(child_id: String) -> void:
	ui.go_to("family", {"tab": "educate", "edu_child": child_id, "edu": _selected_edu})


func _on_educate_option_pressed(edu: String) -> void:
	ui.go_to("family", {"tab": "educate", "edu_child": _selected_edu_child, "edu": edu})


func _on_educate_pressed() -> void:
	var res: Dictionary = _fam.call("educate", _state.player_faction, _selected_edu_child, _selected_edu)
	if bool(res.get("ok", false)):
		var msg: String = fam_text("screens.family.educate_ok", {
			"name": str(res.get("child", "")),
			"education": str(res.get("education_name", "")),
		})
		ui.go_to("family", {"tab": "educate", "message": msg, "message_ok": true, "edu": _selected_edu})
		return
	ui.go_to("family", {
		"tab": "educate",
		"message": fam_error(str(res.get("reason", "invalid_argument"))),
		"message_ok": false,
		"edu_child": _selected_edu_child,
		"edu": _selected_edu,
	})


# ---------------------------------------------------------------------------
# Resumen lateral
# ---------------------------------------------------------------------------

func _build_summary(right: VBoxContainer) -> void:
	var player: String = _state.player_faction
	var summary: PanelContainer = UIStyle.make_panel(UIStyle.panel_box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_GOLD_DARK, 1, 14, 20))
	summary.name = "FamilySummaryPanel"
	right.add_child(summary)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	summary.add_child(box)
	box.add_child(UIStyle.make_label(fam_text("family.tree.eyebrow"), 14, UIStyle.COLOR_GOLD))
	box.add_child(UIStyle.make_rule())
	var support_label: Label = UIStyle.make_label(dip_text("screens.family.support_line", {"value": int(_dip.call("get_support", player))}), 21, UIStyle.COLOR_TEXT, true)
	support_label.name = "FamilySupportLabel"
	box.add_child(support_label)
	var treaties_label: Label = UIStyle.make_label(fam_text("screens.family.treaties_line", {"count": (_dip.call("get_treaties", player) as Array).size()}), 21, UIStyle.COLOR_TEXT, true)
	treaties_label.name = "FamilyTreatiesLabel"
	box.add_child(treaties_label)
	var heir: Dictionary = _fam.call("get_heir", player)
	var heir_text: String = fam_text("screens.family.no_heir")
	if not heir.is_empty():
		heir_text = fam_text("screens.family.heir_line", {
			"name": str(heir.get("name", "")),
			"command": int(heir.get("command", 0)),
		})
	var heir_label: Label = UIStyle.make_label(heir_text, 21, UIStyle.COLOR_GOLD, true)
	heir_label.name = "FamilyHeirLabel"
	box.add_child(heir_label)


# ---------------------------------------------------------------------------
# Handlers generales
# ---------------------------------------------------------------------------

func _on_tab_pressed(tab_id: String) -> void:
	ui.go_to("family", {"tab": tab_id})


func _on_back_pressed() -> void:
	ui.go_to("council", {"ministry": "family"})


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

## R6 §10 — Marco de retrato para un personaje del árbol. `tsb_path` permite
## conservar un retrato TSB cuando existe (gobernante viudo en Matrimonio); si
## no, se resuelve el rol del pool vía CourtPortraitMap (JSON de datos).
func _portrait_frame(person: Dictionary, context_role: String, node_name: String, size: int = 96, tsb_path: String = "") -> PanelContainer:
	var faction: String = _state.player_faction if _state != null else ""
	var person_name: String = str(person.get("name", ""))
	var tooltip: String = fam_text("screens.family.portrait_alt", {"name": person_name})
	var accent: Color = Color(0, 0, 0, 0)
	if _state != null and _state.factions.has(faction):
		accent = _state.get_faction_color(faction)
	if tsb_path != "":
		var tsb_texture: Texture2D = Portraits.load_texture(tsb_path)
		if tsb_texture != null:
			var tsb_frame: PanelContainer = Portraits.make_texture_frame(tsb_texture, size, node_name, "PortraitTexture", tooltip, accent)
			tsb_frame.set_meta("court_portrait_path", tsb_path)
			tsb_frame.set_meta("court_pool_role", "")
			tsb_frame.set_meta("court_portrait_faction", faction)
			return tsb_frame
	return Portraits.make_portrait_frame(faction, person, context_role, size, node_name, "PortraitTexture", tooltip, accent)


## R6 §10 — Fila [retrato 96 px] + botón existente (matrimonio/educación). El
## botón conserva su nombre y su texto para no romper los smokes R4/R5.
func _add_character_button(parent: Control, key: String, person: Dictionary, context_role: String, button: Button, tsb_path: String = "") -> Button:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = key + "_Row"
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	row.add_child(_portrait_frame(person, context_role, key + "_Portrait", 96, tsb_path))
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(button)
	return button


func _make_button(node_name: String, text: String, variant: String, compact: bool, callback: Callable) -> Button:
	var button: Button = Button.new()
	button.name = node_name
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	UIStyle.apply_button(button, variant, compact)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	return button


func _make_help_button(node_name: String, context_id: String) -> Button:
	var button: Button = _make_button(node_name, "? " + fam_text("help.%s.title" % context_id), "secondary", true, func() -> void: ui.show_help(context_id))
	button.custom_minimum_size.x = 250
	button.tooltip_text = fam_text("help.%s.title" % context_id)
	return button


func _label(node_name: String, text: String, size: int, color: Color, wrap: bool = false) -> Label:
	var label: Label = UIStyle.make_label(text, size, color, wrap)
	label.name = node_name
	return label


func _card(parent: Node, node_name: String, heading: String) -> VBoxContainer:
	var panel: PanelContainer = UIStyle.make_panel(UIStyle.box(UIStyle.COLOR_PANEL_ALT, UIStyle.COLOR_BORDER_SOFT, 1, 10, 16, 10))
	panel.name = node_name
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	panel.add_child(box)
	box.add_child(UIStyle.make_label(heading.to_upper(), 13, UIStyle.COLOR_GOLD))
	return box


func _list_column(heading: String) -> VBoxContainer:
	var col: VBoxContainer = VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 6)
	col.add_child(UIStyle.make_label(heading.to_upper(), 14, UIStyle.COLOR_GOLD))
	return col


func _other_factions() -> Array[String]:
	var out: Array[String] = []
	for fid_var in _state.factions.keys():
		var fid: String = str(fid_var)
		if fid == _state.player_faction:
			continue
		out.append(fid)
	out.sort_custom(func(a: String, b: String) -> bool:
		return _short_name(a).naturalnocasecmp_to(_short_name(b)) < 0)
	return out


func _short_name(fid: String) -> String:
	var faction: Dictionary = _state.get_faction(fid)
	return str(faction.get("short_name", faction.get("name", fid)))


func _target_line(fid: String) -> String:
	var rel: int = int(_dip.call("get_relation", _state.player_faction, fid))
	var status: String = str(_dip.call("get_relation_status", _state.player_faction, fid))
	return fam_text("screens.family.target_line", {
		"faction": _short_name(fid),
		"relation": rel,
		"status": fam_text("diplomacy.relations." + status),
	})


func _acceptance_text(ev: Dictionary, ok_key: String, no_key: String) -> String:
	var ok: bool = bool(ev.get("ok", false))
	return fam_text(ok_key if ok else no_key, {
		"score": int(ev.get("score", 0)),
		"threshold": int(ev.get("threshold", 0)),
	})


func _education_name(person: Dictionary) -> String:
	var edu: String = str(person.get("education", ""))
	if edu == "":
		edu = str(_fam.call("_cfg", "rules.education_default", "cortesana"))
	return str(_fam.call("get_education_name", edu))


func get_active_tab() -> String:
	return _tab
