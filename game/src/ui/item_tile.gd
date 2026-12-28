extends Button
class_name ItemTile
## One bag or equipment slot: dark-fantasy rarity frame displaying the item's actual
## studio-rendered 3D artwork (`res://assets/icons/items/<base_id>.png`) with rarity glow,
## item level badge, and subtle muted slot guide for empty equipment slots.

const TILE_SIZE: float = 74.0
const ICON_DIR: String = "res://assets/icons/items/"

## Subtle fallback guides shown ONLY when an equipment slot is empty.
const EMPTY_ICONS: Dictionary = {
	"weapon": [[Vector2(.22, .86), Vector2(.66, .34)], [Vector2(.44, .18), Vector2(.70, .30), Vector2(.86, .56)]],
	"helm": [[Vector2(.22, .74), Vector2(.22, .46), Vector2(.36, .24), Vector2(.64, .24), Vector2(.78, .46), Vector2(.78, .74), Vector2(.60, .74), Vector2(.60, .54), Vector2(.40, .54), Vector2(.40, .74), Vector2(.22, .74)]],
	"chest": [[Vector2(.34, .20), Vector2(.42, .30), Vector2(.58, .30), Vector2(.66, .20), Vector2(.84, .34), Vector2(.74, .48), Vector2(.72, .82), Vector2(.28, .82), Vector2(.26, .48), Vector2(.16, .34), Vector2(.34, .20)]],
	"gloves": [[Vector2(.36, .84), Vector2(.36, .62), Vector2(.22, .46), Vector2(.30, .40), Vector2(.40, .48), Vector2(.40, .20), Vector2(.70, .20), Vector2(.72, .60), Vector2(.66, .84), Vector2(.36, .84)]],
	"boots": [[Vector2(.34, .18), Vector2(.58, .18), Vector2(.58, .54), Vector2(.82, .68), Vector2(.82, .82), Vector2(.34, .82), Vector2(.34, .18)]],
	"talisman": [[Vector2(.28, .16), Vector2(.50, .42), Vector2(.72, .16)], [Vector2(.50, .42), Vector2(.68, .62), Vector2(.50, .86), Vector2(.32, .62), Vector2(.50, .42)]],
}

static var _tex_cache: Dictionary = {}

var _slot: String = ""
var _base_id: String = ""
var _rarity: String = ""
var _has_item: bool = false
var _usable: bool = true
var _icon_color: Color = Color.TRANSPARENT
var _level: int = 0
var _temper: int = 0
var _icon_tex: Texture2D = null


func _init() -> void:
	custom_minimum_size = Vector2(TILE_SIZE, TILE_SIZE)
	focus_mode = Control.FOCUS_NONE


static func _get_icon_texture(base_id: String) -> Texture2D:
	if base_id.is_empty():
		return null
	if _tex_cache.has(base_id):
		return _tex_cache[base_id] as Texture2D
	var path := ICON_DIR + base_id + ".png"
	var tex: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	_tex_cache[base_id] = tex
	return tex


## `empty_slot` names the gear slot to hint at when the tile holds no item.
func show_item(item: Dictionary, selected: bool, usable: bool, empty_slot: String = "") -> void:
	var fill := Color(0.09, 0.10, 0.13)
	var border := Color(0.22, 0.24, 0.29)
	_slot = String(item.get("slot", empty_slot))
	_base_id = String(item.get("base_id", ""))
	_rarity = String(item.get("rarity", ""))
	_has_item = not item.is_empty()
	_usable = usable
	_icon_color = Color(0.28, 0.30, 0.36)
	_level = int(item.get("item_level", 0))
	_temper = ItemServices.get_temper(item)
	_icon_tex = _get_icon_texture(_base_id) if _has_item else null

	if _has_item:
		_icon_color = ItemText.rarity_color(item)
		border = _icon_color.darkened(0.22)
		fill = Color(0.11, 0.125, 0.16) if usable else Color(0.22, 0.095, 0.095)
	if selected:
		border = Color.WHITE
		fill = fill.lightened(0.12)
	UiKit.set_button_colors(self, fill, border)
	queue_redraw()


func _draw() -> void:
	if _has_item and _icon_tex != null:
		# Subtle rarity aura wash behind the 3D item artwork
		if _rarity != "normal" and _rarity != "common" and not _rarity.is_empty():
			var glow_a := 0.24 if _rarity == "unique" else (0.18 if _rarity == "rare" else 0.12)
			draw_circle(size * 0.5, size.x * 0.42, Color(_icon_color.r, _icon_color.g, _icon_color.b, glow_a))
		# Draw actual studio-rendered 3D item icon cleanly padded inside tile frame!
		var pad := 5.0
		var dest := Rect2(Vector2(pad, pad), size - Vector2(pad * 2.0, pad * 2.0))
		var tint := Color.WHITE if _usable else Color(1.0, 0.62, 0.62, 0.92)
		draw_texture_rect(_icon_tex, dest, false, tint)
		# Crisp rarity accent corner dot (top-left)
		if _rarity in ["magic", "rare", "unique"]:
			draw_circle(Vector2(10.0, 10.0), 3.6, _icon_color)
	else:
		# Empty slot muted outline guide
		var lines: Array = EMPTY_ICONS.get(_slot, [])
		for line: Array in lines:
			var points := PackedVector2Array()
			for point: Vector2 in line:
				points.append(point * size)
			draw_polyline(points, _icon_color, 2.2, true)

	if _temper > 0:
		draw_rect(Rect2(size.x - 28.0, 4.0, 24.0, 16.0), Color(0.04, 0.05, 0.07, 0.82), true)
		draw_string(
			get_theme_default_font(), Vector2(0.0, 17.0), "+%d" % _temper,
			HORIZONTAL_ALIGNMENT_RIGHT, size.x - 7.0, 13, Color(1.0, 0.62, 0.42)
		)
	if _level > 0:
		# Subtle dark pill behind item level badge for crisp legibility over bright metal icons
		var pill := Rect2(size.x - 24.0, size.y - 20.0, 20.0, 16.0)
		draw_rect(pill, Color(0.04, 0.05, 0.07, 0.82), true)
		draw_string(
			get_theme_default_font(), Vector2(0.0, size.y - 7.0), str(_level),
			HORIZONTAL_ALIGNMENT_RIGHT, size.x - 7.0, 13, _icon_color if _has_item else UiKit.TEXT
		)
