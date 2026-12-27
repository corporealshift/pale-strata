extends FloorInteractable3D
class_name Shrine3D
## D1/D2-style interactive Strata Shrine: Mending Font, Altar of Fracture,
## Resonant Obelisk, or high-risk/high-reward Blood-Chalk Altar.

const SHRINE_DEFS: Dictionary = {
	"mending": {
		"title": "Mending Font",
		"prompt": "DRINK FROM FONT",
		"color": Color(0.45, 0.92, 0.62),
	},
	"fracture": {
		"title": "Altar of Fracture",
		"prompt": "TOUCH ALTAR",
		"color": Color(1.0, 0.62, 0.28),
	},
	"resonant": {
		"title": "Resonant Obelisk",
		"prompt": "COMMUNE",
		"color": Color(0.42, 0.88, 1.0),
	},
	"blood_chalk": {
		"title": "Blood-Chalk Shrine",
		"prompt": "OFFER BLOOD",
		"color": Color(0.95, 0.34, 0.42),
	},
}

var shrine_type: String = "mending"
var used: bool = false
var _light: OmniLight3D
var _visual: Node3D
var _clock: float = 0.0


func setup(visual_node: Node3D, kind: String) -> void:
	shrine_type = kind if SHRINE_DEFS.has(kind) else "mending"
	reach = 2.8
	interact_point = position
	_visual = visual_node
	_visual.position = Vector3.ZERO
	add_child(_visual)

	var def: Dictionary = SHRINE_DEFS[shrine_type]
	var col: Color = def["color"]
	_light = OmniLight3D.new()
	_light.light_color = col
	_light.light_energy = 2.6
	_light.omni_range = 7.5
	_light.position = Vector3(0.0, 2.35, 0.0)
	add_child(_light)
	_add_label(String(def["title"]), col, 3.25)


func _process(delta: float) -> void:
	if used or _light == null:
		return
	_clock += delta
	_light.light_energy = 2.4 + sin(_clock * 2.8) * 0.45


func get_prompt() -> String:
	if used:
		return ""
	return String(SHRINE_DEFS[shrine_type]["prompt"])


## Applies the shrine blessing/trade and returns { "text": String, "color": Color }
func activate(world_parent: Node, loot: GroundLoot) -> Dictionary:
	if used:
		return {}
	used = true
	var col: Color = SHRINE_DEFS[shrine_type]["color"]
	if _light != null:
		_light.light_energy = 0.35
	_set_label("%s (Spent)" % String(SHRINE_DEFS[shrine_type]["title"]), Color(0.55, 0.58, 0.64))
	AudioManager.play_sfx("level_up", 0.05, -3.0)
	CombatVFX3D.spawn_self_pulse(world_parent, global_position, 4.2, col)

	match shrine_type:
		"mending":
			GameState.rest()
			GameState.grant_tonic("stone_skin", 1)
			return {"text": "Mending Font: Restored HP/Energy/Flasks + 1 Stone-Skin Tonic", "color": col}
		"fracture":
			GameState.apply_timed_buff(
				"shrine_fracture", "FRACTURE", "#ff9e48", 45.0,
				[{"key": "damage_pct", "value": 0.35}, {"key": "move_speed_pct", "value": 0.12}]
			)
			return {"text": "Altar of Fracture: +35% Damage & +12% Speed (45s)", "color": col}
		"resonant":
			var xp_gain := 65 + GameState.current_floor * 25
			GameState.grant_character_xp(xp_gain)
			GameState.record_skill_use(GameState.primary_skill_id)
			GameState.grant_tonic("resonance_surge", 1)
			return {"text": "Resonant Obelisk: +%d XP + 1 Resonance Surge Tonic" % xp_gain, "color": col}
		"blood_chalk":
			# Classic D1 risk/reward: pay 25% current health for guaranteed Rare+ loot & strata shards!
			GameState.health = maxf(10.0, GameState.health * 0.75)
			GameState.stats_changed.emit()
			GameState.inventory.shards += 4
			GameState.inventory.changed.emit()
			if loot != null and loot.floor_map != null:
				var rng := RandomNumberGenerator.new()
				rng.randomize()
				var rarity := "unique" if rng.randf() < 0.25 else "rare"
				var item := ItemGenerator.roll(loot.floor_map.item_level + 1, rng, rarity)
				loot.spawn_item(item, global_position + Vector3(0.0, 0.0, 1.4))
			return {"text": "Blood-Chalk Shrine: Paid blood for +4 Shards & a Relic!", "color": col}
	return {}
