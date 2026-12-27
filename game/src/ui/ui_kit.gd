class_name UiKit
extends RefCounted
## Shared look for touch menus: labels, buttons and boxes.

const TEXT := Color(0.93, 0.90, 0.83)
const DIM := Color(0.64, 0.66, 0.70)
const GOLD := Color(1.0, 0.82, 0.40)
const GOOD := Color(0.52, 0.86, 0.52)
const BAD := Color(0.96, 0.50, 0.44)


static func label(text: String, font_size: int, color: Color) -> Label:
	var result := Label.new()
	result.text = text
	result.add_theme_font_size_override("font_size", font_size)
	result.add_theme_color_override("font_color", color)
	return result


static func button(text: String, min_size: Vector2, font_size: int = 16) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = min_size
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_disabled_color", Color(0.50, 0.52, 0.56))
	btn.add_theme_stylebox_override("disabled", box(Color(0.09, 0.10, 0.125), Color(0.19, 0.20, 0.24), 1, 8))
	set_highlight(btn, false)
	return btn


static func set_highlight(btn: Button, highlighted: bool) -> void:
	var border := GOLD if highlighted else Color(0.40, 0.43, 0.50)
	var fill := Color(0.27, 0.22, 0.12) if highlighted else Color(0.15, 0.17, 0.215)
	set_button_colors(btn, fill, border)


static func set_button_colors(btn: Button, fill: Color, border: Color) -> void:
	var style := box(fill, border, 2, 8)
	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("hover", style)
	btn.add_theme_stylebox_override("pressed", box(fill.lightened(0.12), border, 2, 8))


static func box(fill: Color, border: Color, border_width: int, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	return style
