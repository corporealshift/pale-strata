class_name UiKit
extends RefCounted
## Shared Pale Strata carved-limestone & tarnished-brass UI theme kit:
## custom typography, 9-patch stone/brass panels, tactile buttons, glossy bars,
## ornate dividers, and painted hero/NPC portrait frames.

const TEXT := Color(0.94, 0.91, 0.84)
const DIM := Color(0.65, 0.67, 0.72)
const GOLD := Color(0.98, 0.82, 0.44)
const BRASS := Color(0.76, 0.62, 0.36)
const CYAN := Color(0.46, 0.90, 0.98)
const GOOD := Color(0.52, 0.88, 0.54)
const BAD := Color(0.96, 0.48, 0.44)

const _FONT_DISPLAY_PATH := "res://assets/fonts/NotoSerifDisplay-Bold.ttf"
const _FONT_SERIF_PATH := "res://assets/fonts/NotoSerif-Regular.ttf"
const _FONT_SERIF_BOLD_PATH := "res://assets/fonts/NotoSerif-Bold.ttf"
const _FONT_BODY_PATH := "res://assets/fonts/NotoSans-Medium.ttf"
const _FONT_BOLD_PATH := "res://assets/fonts/NotoSans-Bold.ttf"

const _FRAME_DIR := "res://assets/ui/frames/"
const _PORTRAIT_DIR := "res://assets/ui/portraits/"

static var _cache: Dictionary = {}


static func _load_cached(path: String) -> Resource:
	if _cache.has(path):
		return _cache[path] as Resource
	var res: Resource = load(path) if ResourceLoader.exists(path) else null
	_cache[path] = res
	return res


static func font_display() -> Font:
	return _load_cached(_FONT_DISPLAY_PATH) as Font


static func font_serif() -> Font:
	return _load_cached(_FONT_SERIF_PATH) as Font


static func font_serif_bold() -> Font:
	return _load_cached(_FONT_SERIF_BOLD_PATH) as Font


static func font_body() -> Font:
	return _load_cached(_FONT_BODY_PATH) as Font


static func font_bold() -> Font:
	return _load_cached(_FONT_BOLD_PATH) as Font


static func frame_tex(name: String) -> Texture2D:
	return _load_cached(_FRAME_DIR + name + ".png") as Texture2D


static func portrait_tex(id: String) -> Texture2D:
	if id.is_empty():
		return null
	var key := id.to_lower().strip_edges()
	var path := _PORTRAIT_DIR + key + ".png"
	return _load_cached(path) as Texture2D


static func icon_tex(path: String) -> Texture2D:
	return _load_cached(path) as Texture2D


# --- Typography ----------------------------------------------------------------------------

static func label(text: String, font_size: int, color: Color) -> Label:
	var result := Label.new()
	result.text = text
	var f := font_body()
	if f != null:
		result.add_theme_font_override("font", f)
	result.add_theme_font_size_override("font_size", font_size)
	result.add_theme_color_override("font_color", color)
	result.add_theme_color_override("font_shadow_color", Color(0.02, 0.025, 0.04, 0.82))
	result.add_theme_constant_override("shadow_offset_x", 1)
	result.add_theme_constant_override("shadow_offset_y", 1)
	return result


## Carved display-serif heading for titles, modal headers, boss names, and section banners.
static func heading(text: String, font_size: int, color: Color = GOLD) -> Label:
	var result := Label.new()
	result.text = text
	var f := font_display()
	if f != null:
		result.add_theme_font_override("font", f)
	result.add_theme_font_size_override("font_size", font_size)
	result.add_theme_color_override("font_color", color)
	result.add_theme_color_override("font_shadow_color", Color(0.01, 0.015, 0.025, 0.94))
	result.add_theme_constant_override("shadow_offset_x", 2)
	result.add_theme_constant_override("shadow_offset_y", 2)
	return result


## Warm readable serif prose for NPC spoken quotes, quest stories, and codex journals.
static func prose(text: String, font_size: int, color: Color = TEXT) -> Label:
	var result := Label.new()
	result.text = text
	var f := font_serif()
	if f != null:
		result.add_theme_font_override("font", f)
	result.add_theme_font_size_override("font_size", font_size)
	result.add_theme_color_override("font_color", color)
	result.add_theme_color_override("font_shadow_color", Color(0.01, 0.015, 0.025, 0.78))
	result.add_theme_constant_override("shadow_offset_x", 1)
	result.add_theme_constant_override("shadow_offset_y", 1)
	return result


# --- 9-Patch StyleBoxes --------------------------------------------------------------------

static func _nine_patch(
	tex_name: String,
	margin: float,
	pad_h: float,
	pad_v: float,
	modulate: Color = Color.WHITE
) -> StyleBox:
	var tex := frame_tex(tex_name)
	if tex == null:
		var fallback := box(Color(0.08, 0.095, 0.125, 0.96), BRASS, 2, 10)
		fallback.content_margin_left = pad_h
		fallback.content_margin_right = pad_h
		fallback.content_margin_top = pad_v
		fallback.content_margin_bottom = pad_v
		return fallback
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = margin
	sb.texture_margin_right = margin
	sb.texture_margin_top = margin
	sb.texture_margin_bottom = margin
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.modulate_color = modulate
	return sb


static func panel_ornate(padding: float = 22.0) -> StyleBox:
	return _nine_patch("panel_ornate", 34.0, padding, padding)


static func card_recessed(padding: float = 12.0, tint: Color = Color.WHITE) -> StyleBox:
	return _nine_patch("card_recessed", 18.0, padding, padding, tint)


static func hud_plate(pad_h: float = 12.0, pad_v: float = 9.0) -> StyleBox:
	return _nine_patch("hud_plate", 20.0, pad_h, pad_v)


static func divider() -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = frame_tex("divider_brass")
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.custom_minimum_size = Vector2(0.0, 14.0)
	tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


# --- Buttons & Progress Bars ---------------------------------------------------------------

static func button(text: String, min_size: Vector2, font_size: int = 16) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = min_size
	btn.focus_mode = Control.FOCUS_NONE
	var f := font_bold()
	if f != null:
		btn.add_theme_font_override("font", f)
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", TEXT)
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.86))
	btn.add_theme_color_override("font_pressed_color", GOLD)
	btn.add_theme_color_override("font_disabled_color", Color(0.46, 0.48, 0.52))
	btn.add_theme_stylebox_override("disabled", _nine_patch("btn_disabled", 18.0, 12.0, 6.0))
	set_highlight(btn, false)
	return btn


static func set_highlight(btn: Button, highlighted: bool) -> void:
	if highlighted:
		btn.add_theme_stylebox_override("normal", _nine_patch("btn_brass", 18.0, 12.0, 6.0))
		btn.add_theme_stylebox_override("hover", _nine_patch("btn_brass", 18.0, 12.0, 6.0, Color(1.10, 1.08, 1.04)))
		btn.add_theme_stylebox_override("pressed", _nine_patch("btn_pressed", 18.0, 12.0, 6.0, Color(1.12, 1.02, 0.82)))
		btn.add_theme_color_override("font_color", Color(1.0, 0.95, 0.82))
	else:
		btn.add_theme_stylebox_override("normal", _nine_patch("btn_stone", 18.0, 12.0, 6.0))
		btn.add_theme_stylebox_override("hover", _nine_patch("btn_stone", 18.0, 12.0, 6.0, Color(1.12, 1.12, 1.12)))
		btn.add_theme_stylebox_override("pressed", _nine_patch("btn_pressed", 18.0, 12.0, 6.0))
		btn.add_theme_color_override("font_color", TEXT)


static func set_button_colors(btn: Button, fill: Color, border: Color) -> void:
	var style := box(fill, border, 2, 8)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	style.shadow_size = 3
	style.shadow_offset = Vector2(0.0, 2.0)
	var hover := box(fill.lightened(0.08), border.lightened(0.10), 2, 8)
	hover.shadow_color = style.shadow_color
	hover.shadow_size = 3
	hover.shadow_offset = Vector2(0.0, 2.0)
	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", box(fill.darkened(0.12), border, 2, 8))


static func box(fill: Color, border: Color, border_width: int, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	return style


static func make_bar(fill_col: Color, min_size: Vector2 = Vector2(220.0, 16.0)) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = min_size
	bar.show_percentage = false
	var well_tex := frame_tex("bar_well")
	var fill_tex := frame_tex("bar_fill_gloss")
	if well_tex != null and fill_tex != null:
		var bg := StyleBoxTexture.new()
		bg.texture = well_tex
		bg.texture_margin_left = 10.0
		bg.texture_margin_right = 10.0
		bg.texture_margin_top = 8.0
		bg.texture_margin_bottom = 8.0
		var fg := StyleBoxTexture.new()
		fg.texture = fill_tex
		fg.texture_margin_left = 8.0
		fg.texture_margin_right = 8.0
		fg.texture_margin_top = 6.0
		fg.texture_margin_bottom = 6.0
		fg.modulate_color = fill_col
		bar.add_theme_stylebox_override("background", bg)
		bar.add_theme_stylebox_override("fill", fg)
	else:
		bar.add_theme_stylebox_override("background", box(Color(0.06, 0.07, 0.09, 0.92), BRASS, 1, 4))
		bar.add_theme_stylebox_override("fill", box(fill_col, Color.TRANSPARENT, 0, 3))
	return bar


## Ornate square portrait frame (painted portrait if found, else carved monogram emblem).
static func make_portrait_badge(
	portrait_id: String,
	display_name: String,
	px_size: float = 84.0,
	accent: Color = GOLD
) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(px_size, px_size)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := box(Color(0.07, 0.08, 0.11, 0.96), accent.lerp(BRASS, 0.45), 2, 8)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(0.0, 2.0)
	sb.set_content_margin_all(3.0)
	frame.add_theme_stylebox_override("panel", sb)

	var tex := portrait_tex(portrait_id)
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(tr)
	else:
		var bg := ColorRect.new()
		bg.color = Color(accent.r * 0.16, accent.g * 0.16, accent.b * 0.18, 0.95)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(bg)
		var initials := ""
		for part in display_name.split(" ", false):
			if not part.is_empty():
				initials += part.substr(0, 1).to_upper()
				if initials.length() >= 2:
					break
		if initials.is_empty():
			initials = "?"
		var mono := heading(initials, int(px_size * 0.38), accent)
		mono.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mono.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		mono.set_anchors_preset(Control.PRESET_FULL_RECT)
		mono.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.add_child(mono)
	return frame
