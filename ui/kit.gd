class_name UIStyle
extends RefCounted
## Paleta y estilos planos de GK2F. Sin texturas, fuentes externas ni arte.

const COLOR_BG := Color("#101922")
const COLOR_PANEL := Color("#1b2a37")
const COLOR_PANEL_ALT := Color("#223746")
const COLOR_INPUT := Color("#14222e")
const COLOR_BORDER := Color("#3d5567")
const COLOR_BORDER_SOFT := Color("#2b3d4c")
const COLOR_TEXT := Color("#f4ecdc")
const COLOR_MUTED := Color("#a9b9c6")
const COLOR_GOLD := Color("#e3b96e")
const COLOR_GOLD_DARK := Color("#8d6a37")
const COLOR_TEAL := Color("#5bb8a7")
const COLOR_DARK_TEXT := Color("#172029")
const COLOR_DANGER := Color("#cf6a5e")
const COLOR_GOOD := Color("#7ac690")


static func box(
	bg: Color,
	border: Color = COLOR_BORDER,
	border_width: int = 1,
	radius: int = 12,
	pad_h: int = 18,
	pad_v: int = 12
) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.border_width_left = border_width
	style.border_width_top = border_width
	style.border_width_right = border_width
	style.border_width_bottom = border_width
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	style.content_margin_left = pad_h
	style.content_margin_right = pad_h
	style.content_margin_top = pad_v
	style.content_margin_bottom = pad_v
	return style


static func panel_box(
	bg: Color = COLOR_PANEL,
	border: Color = COLOR_BORDER,
	border_width: int = 1,
	radius: int = 16,
	pad: int = 24
) -> StyleBoxFlat:
	return box(bg, border, border_width, radius, pad, pad)


static func apply_button(button: Button, variant: String = "secondary", compact: bool = false) -> void:
	var height: int = 40 if compact else 50
	var font_size: int = 17 if compact else 20
	var pad_h: int = 14 if compact else 22
	var pad_v: int = 7 if compact else 11
	button.custom_minimum_size.y = height
	button.add_theme_font_size_override("font_size", font_size)
	button.focus_mode = Control.FOCUS_ALL
	var normal_style: StyleBoxFlat
	var hover_style: StyleBoxFlat
	var pressed_style: StyleBoxFlat
	var disabled_style: StyleBoxFlat
	var normal_font: Color = COLOR_TEXT
	if variant == "primary":
		normal_style = box(COLOR_GOLD, Color("#f4d391"), 1, 10, pad_h, pad_v)
		hover_style = box(Color("#f0c97d"), Color("#fff0c4"), 2, 10, pad_h, pad_v)
		pressed_style = box(Color("#c69b54"), Color("#f4d391"), 2, 10, pad_h, pad_v)
		disabled_style = box(Color("#3b423f"), Color("#4d5651"), 1, 10, pad_h, pad_v)
		normal_font = COLOR_DARK_TEXT
	else:
		normal_style = box(Color("#213645"), Color("#486277"), 1, 10, pad_h, pad_v)
		hover_style = box(Color("#2b495c"), COLOR_GOLD, 1, 10, pad_h, pad_v)
		pressed_style = box(Color("#172b39"), COLOR_GOLD, 1, 10, pad_h, pad_v)
		disabled_style = box(Color("#192731"), Color("#2b3d4a"), 1, 10, pad_h, pad_v)
	button.add_theme_stylebox_override("normal", normal_style)
	button.add_theme_stylebox_override("hover", hover_style)
	button.add_theme_stylebox_override("pressed", pressed_style)
	button.add_theme_stylebox_override("disabled", disabled_style)
	button.add_theme_stylebox_override("focus", box(Color(0, 0, 0, 0), COLOR_GOLD, 2, 10, pad_h, pad_v))
	button.add_theme_color_override("font_color", normal_font)
	button.add_theme_color_override("font_hover_color", normal_font)
	button.add_theme_color_override("font_pressed_color", normal_font)
	button.add_theme_color_override("font_focus_color", normal_font)
	button.add_theme_color_override("font_disabled_color", Color("#78858d"))


static func apply_input(line_edit: LineEdit) -> void:
	line_edit.custom_minimum_size = Vector2(240, 52)
	line_edit.add_theme_font_size_override("font_size", 22)
	line_edit.add_theme_color_override("font_color", COLOR_TEXT)
	line_edit.add_theme_color_override("font_placeholder_color", Color("#7f919f"))
	line_edit.add_theme_color_override("caret_color", COLOR_GOLD)
	line_edit.add_theme_stylebox_override("normal", box(COLOR_INPUT, COLOR_BORDER, 1, 8, 14, 10))
	line_edit.add_theme_stylebox_override("focus", box(COLOR_INPUT, COLOR_GOLD, 2, 8, 14, 10))


static func make_label(text: String, size: int = 22, color: Color = COLOR_TEXT, wrap: bool = false) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


static func make_panel(style: StyleBoxFlat) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style)
	return panel


static func make_margin(child: Control, left: int, top: int, right: int, bottom: int) -> MarginContainer:
	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", left)
	margin.add_theme_constant_override("margin_top", top)
	margin.add_theme_constant_override("margin_right", right)
	margin.add_theme_constant_override("margin_bottom", bottom)
	if child != null:
		margin.add_child(child)
	return margin


static func make_spacer(min_width: int = 0, min_height: int = 0) -> Control:
	var spacer: Control = Control.new()
	spacer.custom_minimum_size = Vector2(min_width, min_height)
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL if min_width == 0 else Control.SIZE_SHRINK_BEGIN
	return spacer


static func make_rule(color: Color = COLOR_BORDER_SOFT, height: int = 1) -> ColorRect:
	var rule: ColorRect = ColorRect.new()
	rule.color = color
	rule.custom_minimum_size = Vector2(0, height)
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return rule


static func make_swatch(color: Color, size: int = 18) -> ColorRect:
	var swatch: ColorRect = ColorRect.new()
	swatch.color = color
	swatch.custom_minimum_size = Vector2(size, size)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return swatch
