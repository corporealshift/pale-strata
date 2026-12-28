extends FloorInteractable3D
class_name CampStation3D
## Interactive hub station inside Chalkhead Camp (Enchanter, Stash, Archivist, or Descent Gate).

var station_id: String = ""
var prompt_text: String = "INTERACT"
var linked_npc: TownNpc3D = null


func setup(p_id: String, title: String, prompt: String, color: Color, label_y: float = 2.4, p_reach: float = 2.9) -> void:
	station_id = p_id
	prompt_text = prompt
	reach = p_reach
	interact_point = position
	_add_label(title, color, label_y)


func get_prompt() -> String:
	return prompt_text
