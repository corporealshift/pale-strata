extends Node2D
## Milestone 0 Test Chamber: dynamically lit isometric Chalk Foundations room
## demonstrating normal-mapped 2:1 tiles, wall LightOccluder2D shadows, glowing
## quartz clusters, two-thumb touch HUD, and use-based Skill XP.

const TILE_W: float = 64.0
const TILE_H: float = 32.0
const GRID_W: int = 12
const GRID_H: int = 12

var _floor_textures: Array[CanvasTexture] = []
var _wall_texture: CanvasTexture
var _crystal_texture: CanvasTexture
var _light_tex: Texture2D
var _crystal_lights: Array[PointLight2D] = []
var _time: float = 0.0


func _ready() -> void:
	_load_textures()

	# Deep cool subterranean darkness so PointLight2D lantern & crystals carve the scene
	var darkness := CanvasModulate.new()
	darkness.color = Color(0.11, 0.13, 0.18, 1.0)
	add_child(darkness)

	var floor_layer := Node2D.new()
	floor_layer.name = "FloorLayer"
	add_child(floor_layer)

	var entity_layer := Node2D.new()
	entity_layer.name = "EntityLayer"
	entity_layer.y_sort_enabled = true
	add_child(entity_layer)

	# Build 12x12 isometric chamber with perimeter walls and 4 interior pillars
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261224
	var pillars: Array[Vector2i] = [
		Vector2i(4, 4),
		Vector2i(7, 4),
		Vector2i(4, 7),
		Vector2i(7, 7),
	]
	var crystals: Array[Vector2i] = [
		Vector2i(2, 2),
		Vector2i(9, 2),
		Vector2i(2, 9),
		Vector2i(9, 9),
	]

	for gx in range(GRID_W):
		for gy in range(GRID_H):
			var world_pos := _iso_to_world(gx, gy)

			# Always lay floor under tiles
			var floor_sp := Sprite2D.new()
			floor_sp.texture = _floor_textures[rng.randi_range(0, _floor_textures.size() - 1)]
			floor_sp.position = world_pos
			floor_layer.add_child(floor_sp)

			var is_border := gx == 0 or gy == 0 or gx == GRID_W - 1 or gy == GRID_H - 1
			var is_pillar := pillars.has(Vector2i(gx, gy))
			if is_border or is_pillar:
				_spawn_wall(entity_layer, world_pos)
			elif crystals.has(Vector2i(gx, gy)):
				_spawn_crystal(entity_layer, world_pos)

	# Spawn Delver player near center
	var player := PlayerController.new()
	player.name = "Player"
	player.position = _iso_to_world(5, 6)
	entity_layer.add_child(player)

	# Crisp pixel-art zoom camera following the player
	var cam := Camera2D.new()
	cam.zoom = Vector2(2.6, 2.6)
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 9.0
	player.add_child(cam)
	cam.make_current()

	# Spawn 2 interactive target monoliths to test smart-target & drag-aim
	var targets: Array[Node2D] = []
	for cell in [Vector2i(6, 5), Vector2i(8, 6)]:
		var dummy := TargetMonolith.new()
		dummy.position = _iso_to_world(cell.x, cell.y)
		entity_layer.add_child(dummy)
		targets.append(dummy)
	player.set_target_nodes(targets)

	# Attach two-thumb Android HUD
	var hud := MobileHUD.new()
	hud.name = "MobileHUD"
	add_child(hud)
	hud.setup(player)


func _process(delta: float) -> void:
	_time += delta
	for i in range(_crystal_lights.size()):
		var l := _crystal_lights[i]
		l.energy = 0.88 + sin(_time * 2.6 + float(i) * 1.7) * 0.14


func _load_textures() -> void:
	_floor_textures.clear()
	for i in range(3):
		var ct := CanvasTexture.new()
		ct.diffuse_texture = load("res://assets/sprites/floor_chalk_%d.png" % i)
		ct.normal_texture = load("res://assets/sprites/floor_chalk_%d_n.png" % i)
		ct.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_floor_textures.append(ct)

	_wall_texture = CanvasTexture.new()
	_wall_texture.diffuse_texture = load("res://assets/sprites/wall_stratum.png")
	_wall_texture.normal_texture = load("res://assets/sprites/wall_stratum_n.png")
	_wall_texture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	_crystal_texture = CanvasTexture.new()
	_crystal_texture.diffuse_texture = load("res://assets/sprites/crystal_cluster.png")
	_crystal_texture.normal_texture = load("res://assets/sprites/crystal_cluster_n.png")
	_crystal_texture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	_light_tex = load("res://assets/sprites/light_radial.png")


func _iso_to_world(gx: int, gy: int) -> Vector2:
	return Vector2((gx - gy) * (TILE_W * 0.5), (gx + gy) * (TILE_H * 0.5))


func _spawn_wall(parent: Node2D, world_pos: Vector2) -> void:
	var body := StaticBody2D.new()
	body.position = world_pos
	parent.add_child(body)

	var sp := Sprite2D.new()
	sp.texture = _wall_texture
	# Offset up by 16px so the wall's base diamond aligns cleanly with the floor tile
	sp.position = Vector2(0.0, -16.0)
	body.add_child(sp)

	# Isometric diamond collision footprint
	var col := CollisionPolygon2D.new()
	col.polygon = PackedVector2Array([
		Vector2(0.0, -15.0),
		Vector2(30.0, 0.0),
		Vector2(0.0, 15.0),
		Vector2(-30.0, 0.0),
	])
	body.add_child(col)

	# Dynamic 2D light occluder casting real-time shadows from the player's lantern
	var occ := LightOccluder2D.new()
	var poly := OccluderPolygon2D.new()
	poly.polygon = PackedVector2Array([
		Vector2(0.0, -14.0),
		Vector2(28.0, 0.0),
		Vector2(0.0, 14.0),
		Vector2(-28.0, 0.0),
	])
	occ.occluder = poly
	body.add_child(occ)


func _spawn_crystal(parent: Node2D, world_pos: Vector2) -> void:
	var holder := Node2D.new()
	holder.position = world_pos
	parent.add_child(holder)

	var sp := Sprite2D.new()
	sp.texture = _crystal_texture
	sp.position = Vector2(0.0, -14.0)
	holder.add_child(sp)

	var light := PointLight2D.new()
	light.texture = _light_tex
	light.texture_scale = 1.25
	light.energy = 0.92
	light.color = Color(0.42, 0.88, 0.96, 1.0)
	light.height = 18.0
	light.position = Vector2(0.0, -12.0)
	holder.add_child(light)
	_crystal_lights.append(light)
