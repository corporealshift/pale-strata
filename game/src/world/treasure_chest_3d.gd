extends FloorInteractable3D
class_name TreasureChest3D
## Iron-bound ancient reliquary chest. Tap INTERACT to pop open and spray gold, loot & tonics!
## A cursed one locks instead and only opens once the guards it calls are dead.

const CURSED_COLOR := Color(0.80, 0.46, 1.0)

var opened: bool = false
var is_secret: bool = false
var cursed: bool = false
var _guards_left: int = -1
var _pulse: float = 0.0
var _aura: MeshInstance3D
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
	if opened or _guards_left > 0:
		return ""
	return "BREAK THE SEAL" if cursed else "OPEN CHEST"


func curse() -> void:
	cursed = true
	_set_label("Cursed Reliquary · Ambush", CURSED_COLOR)
	_light.light_color = CURSED_COLOR
	_light.light_energy = 2.0
	var ring := TorusMesh.new()
	ring.inner_radius = 0.95
	ring.outer_radius = 1.12
	ring.rings = 24
	ring.ring_segments = 6
	# Violet ring, amber light on the lid
	_aura = _add_mesh(ring, Vector3(0.0, 0.07, 0.0), glow_material(Color(CURSED_COLOR, 0.8), 2.2))
	var amber := OmniLight3D.new()
	amber.light_color = Color(1.0, 0.68, 0.28)
	amber.light_energy = 0.8
	amber.omni_range = 2.4
	amber.position.y = 1.3
	_aura.add_child(amber)
	set_process(true)


func is_sealed() -> bool:
	return cursed and not opened and _guards_left < 0


## Locks the chest and spawns its guards around it. The caller reports each one that falls.
func begin_ambush(floor_map: StratumFloor) -> Array[Node3D]:
	var config: Dictionary = DataLoader.encounters["cursed_chest"]
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var count := rng.randi_range(int(config["guards"][0]), int(config["guards"][1]))
	var guards := FloorPopulation.spawn_wave(floor_map, FloorPopulation.pick_guards(floor_map.floor_number, count, rng), position, 3.4)
	_guards_left = guards.size()
	_set_label("Sealed · %d guardians" % _guards_left, CURSED_COLOR)
	AudioManager.play_sfx("acolyte_chant", 0.04, 0.0, 100)
	AudioManager.play_sfx("seismic_slam", 0.05, -5.0, 100)
	CombatVFX3D.spawn_self_pulse(get_parent(), global_position, 4.4, CURSED_COLOR)
	return guards


## True when that was the last one.
func count_guard_fallen() -> bool:
	_guards_left -= 1
	_set_label("Sealed · %d guardian%s" % [_guards_left, "" if _guards_left == 1 else "s"], CURSED_COLOR)
	return _guards_left == 0


func _process(delta: float) -> void:
	if _aura == null or opened:
		set_process(false)
		return
	_pulse += delta * (6.0 if _guards_left > 0 else 2.0)
	_light.light_energy = 2.0 + sin(_pulse) * 0.7
	_aura.scale = Vector3.ONE * (1.0 + sin(_pulse) * 0.06)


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
	if cursed:
		return _burst_open(world_parent, loot, rng)
	var bonus_gold := GameState.scale_found_gold(rng.randi_range(16, 32) if is_secret else rng.randi_range(8, 18))
	GameState.add_gold(bonus_gold)
	var extra_shards := GameState.scale_found_shards(3 if is_secret else 1)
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


func _burst_open(world_parent: Node, loot: GroundLoot, rng: RandomNumberGenerator) -> Dictionary:
	var config: Dictionary = DataLoader.encounters["cursed_chest"]
	_aura.visible = false
	AudioManager.play_sfx("level_up", 0.03, -3.0)
	CombatVFX3D.spawn_self_pulse(world_parent, global_position, 4.4, Color(1.0, 0.82, 0.36))
	CombatVFX3D.spawn_hit_burst(world_parent, global_position + Vector3(0.0, 1.2, 0.0), CURSED_COLOR, true)
	var floor_bonus := 1.0 + 0.25 * maxi(0, loot.floor_map.floor_number - 2)
	var found_gold := GameState.scale_found_gold(roundi(rng.randi_range(int(config["gold"][0]), int(config["gold"][1])) * floor_bonus))
	var found_shards := GameState.scale_found_shards(rng.randi_range(int(config["shards"][0]), int(config["shards"][1])))
	GameState.add_gold(found_gold)
	GameState.inventory.shards += found_shards
	GameState.inventory.changed.emit()
	var rarity := "unique" if rng.randf() < float(config["relic_chance"]) else "rare"
	loot.spawn_item(ItemGenerator.roll(loot.floor_map.item_level + 1, rng, rarity), global_position + Vector3(0.0, 0.0, 1.1))
	loot.spawn_item(ItemGenerator.roll(loot.floor_map.item_level, rng, "magic"), global_position + Vector3(1.1, 0.0, 1.1))
	return {
		"text": "The Cursed Reliquary bursts open: +%dg, +%d Shards & %s gear!" % [found_gold, found_shards, "relic" if rarity == "unique" else "rare"],
		"color": Color(1.0, 0.82, 0.34),
	}
