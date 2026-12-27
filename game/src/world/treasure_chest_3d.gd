extends FloorInteractable3D
class_name TreasureChest3D
## Iron-bound ancient reliquary chest. Tap INTERACT to pop open and spray gold, loot & tonics!

var opened: bool = false
var is_secret: bool = false
var _closed_vis: Node3D
var _open_vis: Node3D
var _light: OmniLight3D


func setup(closed_node: Node3D, open_node: Node3D, secret_chest: bool = false) -> void:
	is_secret = secret_chest
	reach = 2.6
	interact_point = position
	_closed_vis = closed_node
	_closed_vis.position = Vector3.ZERO
	add_child(_closed_vis)

	_open_vis = open_node
	_open_vis.position = Vector3.ZERO
	_open_vis.visible = false
	add_child(_open_vis)

	var col := Color(1.0, 0.78, 0.30) if not secret_chest else Color(0.95, 0.52, 1.0)
	_light = OmniLight3D.new()
	_light.light_color = col
	_light.light_energy = 1.65 if secret_chest else 1.15
	_light.omni_range = 5.5
	_light.position = Vector3(0.0, 1.05, 0.0)
	add_child(_light)
	_add_label("Hidden Reliquary" if secret_chest else "Reliquary Chest", col, 1.65)


func get_prompt() -> String:
	return "" if opened else "OPEN CHEST"


func open_chest(world_parent: Node, loot: GroundLoot) -> Dictionary:
	if opened:
		return {}
	opened = true
	if _closed_vis != null:
		_closed_vis.visible = false
	if _open_vis != null:
		_open_vis.visible = true
	if _light != null:
		_light.light_energy = 0.45
	_set_label("Opened Chest", Color(0.55, 0.56, 0.60))

	AudioManager.play_sfx("loot_drop", 0.08, -2.0)
	AudioManager.play_sfx("hit_stone", 0.12, -7.0)
	CombatVFX3D.spawn_hit_burst(world_parent, global_position + Vector3(0.0, 0.85, 0.0), Color(1.0, 0.80, 0.30), true)

	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var bonus_gold := rng.randi_range(16, 32) if is_secret else rng.randi_range(8, 18)
	GameState.add_gold(bonus_gold)
	var extra_shards := 3 if is_secret else 1
	GameState.inventory.shards += extra_shards
	GameState.inventory.changed.emit()

	if loot != null and loot.floor_map != null:
		var rarity := "rare" if is_secret else ("magic" if rng.randf() < 0.72 else "rare")
		if is_secret and rng.randf() < 0.25:
			rarity = "unique"
		var item := ItemGenerator.roll(loot.floor_map.item_level + (1 if is_secret else 0), rng, rarity)
		loot.spawn_item(item, global_position + Vector3(0.0, 0.0, 1.1))
		if is_secret or rng.randf() < 0.45:
			var tids := ["stone_skin", "resonance_surge", "piercing_sight"]
			GameState.grant_tonic(tids[rng.randi_range(0, tids.size() - 1)], 1)
			return {"text": "Found +%dg, +%d Shards, gear & a Strata Tonic!" % [bonus_gold, extra_shards], "color": Color(1.0, 0.82, 0.34)}

	return {"text": "Opened chest: +%dg, +%d Shards & gear!" % [bonus_gold, extra_shards], "color": Color(1.0, 0.82, 0.34)}
