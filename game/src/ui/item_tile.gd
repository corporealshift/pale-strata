extends Button
class_name ItemTile
## One bag or equipment slot: rarity-colored frame with a simple drawn icon per gear slot.

const TILE_SIZE: float = 74.0

## Outlines in a 0..1 box, scaled to the tile.
const ICONS: Dictionary = {
	"weapon": [[Vector2(.22, .86), Vector2(.66, .34)], [Vector2(.44, .18), Vector2(.70, .30), Vector2(.86, .56)]],
	"helm": [[Vector2(.22, .74), Vector2(.22, .46), Vector2(.36, .24), Vector2(.64, .24), Vector2(.78, .46), Vector2(.78, .74), Vector2(.60, .74), Vector2(.60, .54), Vector2(.40, .54), Vector2(.40, .74), Vector2(.22, .74)]],
	"chest": [[Vector2(.34, .20), Vector2(.42, .30), Vector2(.58, .30), Vector2(.66, .20), Vector2(.84, .34), Vector2(.74, .48), Vector2(.72, .82), Vector2(.28, .82), Vector2(.26, .48), Vector2(.16, .34), Vector2(.34, .20)]],
	"gloves": [[Vector2(.36, .84), Vector2(.36, .62), Vector2(.22, .46), Vector2(.30, .40), Vector2(.40, .48), Vector2(.40, .20), Vector2(.70, .20), Vector2(.72, .60), Vector2(.66, .84), Vector2(.36, .84)]],
	"boots": [[Vector2(.34, .18), Vector2(.58, .18), Vector2(.58, .54), Vector2(.82, .68), Vector2(.82, .82), Vector2(.34, .82), Vector2(.34, .18)]],
	"talisman": [[Vector2(.28, .16), Vector2(.50, .42), Vector2(.72, .16)], [Vector2(.50, .42), Vector2(.68, .62), Vector2(.50, .86), Vector2(.32, .62), Vector2(.50, .42)]],
}

var _slot: String = ""
var _icon_color: Color = Color.TRANSPARENT


func _init() -> void:
	custom_minimum_size = Vector2(TILE_SIZE, TILE_SIZE)
	focus_mode = Control.FOCUS_NONE


## `empty_slot` names the gear slot to hint at when the tile holds no item.
func show_item(item: Dictionary, selected: bool, usable: bool, empty_slot: String = "") -> void:
	var fill := Color(0.10, 0.11, 0.14)
	var border := Color(0.22, 0.24, 0.29)
	_slot = String(item.get("slot", empty_slot))
	_icon_color = Color(0.30, 0.32, 0.38)
	if not item.is_empty():
		_icon_color = ItemText.rarity_color(item)
		border = _icon_color.darkened(0.35)
		fill = Color(0.13, 0.145, 0.18) if usable else Color(0.22, 0.10, 0.10)
	if selected:
		border = Color.WHITE
		fill = fill.lightened(0.10)
	UiKit.set_button_colors(self, fill, border)
	queue_redraw()


func _draw() -> void:
	for line: Array in ICONS.get(_slot, []):
		var points := PackedVector2Array()
		for point: Vector2 in line:
			points.append(point * size)
		draw_polyline(points, _icon_color, 3.0, true)
