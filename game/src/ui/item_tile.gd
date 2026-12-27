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

const WEAPON_ICONS: Dictionary = {
	"survey_pick": [[Vector2(.22, .86), Vector2(.66, .34)], [Vector2(.44, .18), Vector2(.70, .30), Vector2(.86, .56)]],
	"breach_maul": [[Vector2(.22, .86), Vector2(.62, .42)], [Vector2(.46, .20), Vector2(.78, .50), Vector2(.86, .38), Vector2(.56, .12), Vector2(.46, .20)]],
	"tuning_stave": [[Vector2(.24, .86), Vector2(.56, .48)], [Vector2(.48, .22), Vector2(.56, .48), Vector2(.80, .38)], [Vector2(.64, .16), Vector2(.76, .28), Vector2(.64, .38), Vector2(.54, .28), Vector2(.64, .16)]],
	"harpoon_bow": [[Vector2(.24, .78), Vector2(.78, .24)], [Vector2(.28, .24), Vector2(.54, .34), Vector2(.66, .50), Vector2(.76, .74)], [Vector2(.28, .24), Vector2(.34, .68), Vector2(.76, .74)]],
	"monolith_hammer": [[Vector2(.22, .86), Vector2(.58, .46)], [Vector2(.38, .24), Vector2(.66, .14), Vector2(.88, .40), Vector2(.68, .62), Vector2(.38, .24)]],
	"fissure_glaive": [[Vector2(.18, .88), Vector2(.70, .36)], [Vector2(.56, .20), Vector2(.86, .16), Vector2(.82, .48), Vector2(.64, .38)]],
	"runed_waraxe": [[Vector2(.22, .86), Vector2(.72, .32)], [Vector2(.46, .18), Vector2(.66, .34), Vector2(.42, .44), Vector2(.46, .18)], [Vector2(.76, .42), Vector2(.62, .34), Vector2(.86, .56), Vector2(.76, .42)]],
}

var _slot: String = ""
var _base_id: String = ""
var _icon_color: Color = Color.TRANSPARENT
var _level: int = 0


func _init() -> void:
	custom_minimum_size = Vector2(TILE_SIZE, TILE_SIZE)
	focus_mode = Control.FOCUS_NONE


## `empty_slot` names the gear slot to hint at when the tile holds no item.
func show_item(item: Dictionary, selected: bool, usable: bool, empty_slot: String = "") -> void:
	var fill := Color(0.10, 0.11, 0.14)
	var border := Color(0.22, 0.24, 0.29)
	_slot = String(item.get("slot", empty_slot))
	_base_id = String(item.get("base_id", ""))
	_icon_color = Color(0.30, 0.32, 0.38)
	_level = int(item.get("item_level", 0))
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
	var lines: Array = WEAPON_ICONS.get(_base_id, ICONS.get(_slot, [])) if _slot == "weapon" and not _base_id.is_empty() else ICONS.get(_slot, [])
	for line: Array in lines:
		var points := PackedVector2Array()
		for point: Vector2 in line:
			points.append(point * size)
		draw_polyline(points, _icon_color, 3.0, true)
	if _level > 0:
		draw_string(
			get_theme_default_font(), Vector2(0.0, size.y - 7.0), str(_level),
			HORIZONTAL_ALIGNMENT_RIGHT, size.x - 8.0, 15, UiKit.TEXT
		)
