extends Node3D
## Milestone 1 True Real-Time 3D Isometric Arena ("Stratum I — Chalk Foundations")
## Mirrors our locked visual target: weathered limestone pillar hall, broken flagstone
## bridge spanning an abyssal misty chasm, glowing phosphor-cyan quartz clusters,
## real-time lantern shadows, drifting subterranean dust, and Calcified Husk combat.

var _player: Player3D
var _camera: Camera3D
var _camera_pivot: Node3D
var _crystal_lights: Array[OmniLight3D] = []
var _time: float = 0.0
var _shake_amount: float = 0.0

var _flagstone_mat: StandardMaterial3D
var _pillar_mat: StandardMaterial3D
var _kit_root: Node3D


func _ready() -> void:
	_build_environment()
	_build_materials()
	_load_kit()
	_build_arena()
	if _kit_root != null:
		_kit_root.free()
		_kit_root = null
	_spawn_dust_particles()

	# Spawn animated 3D Delver on the southwest pillared ruin landing
	_player = Player3D.new()
	_player.name = "Player3D"
	_player.spawn_position = Vector3(-5.2, 0.05, 4.4)
	_player.position = _player.spawn_position
	add_child(_player)

	# Isometric 3/4 Diablo II: Resurrected style camera rig
	_camera_pivot = Node3D.new()
	_camera_pivot.position = _player.position
	add_child(_camera_pivot)

	_camera = Camera3D.new()
	_camera.fov = 26.0
	_camera.near = 0.5
	_camera.far = 90.0
	_camera.position = Vector3(13.5, 16.5, 13.5)
	_camera_pivot.add_child(_camera)
	_camera.look_at(_camera_pivot.position + Vector3(0.0, 0.9, 0.0), Vector3.UP)
	_camera.current = true

	var cam_basis := _camera.global_transform.basis
	_player.set_camera_basis(cam_basis.x, -cam_basis.z)
	_player.screen_shake_requested.connect(func(strength: float) -> void:
		_shake_amount = maxf(_shake_amount, strength)
	)

	# Spawn 3 animated Calcified Husks across the bridge and shadowed crypt landing
	var enemies: Array[Node3D] = []
	var husk_spawns: Array[Vector3] = [
		Vector3(3.2, 0.05, -2.4),
		Vector3(6.8, 0.05, -5.2),
		Vector3(4.5, 0.05, -6.8),
	]
	for i in range(husk_spawns.size()):
		var husk := CalcifiedHusk3D.new()
		husk.name = "CalcifiedHusk_%d" % i
		husk.position = husk_spawns[i]
		husk.target_player = _player
		add_child(husk)
		enemies.append(husk)
	_player.set_enemies(enemies)

	# Attach existing multi-touch Android HUD
	var hud := MobileHUD.new()
	hud.name = "MobileHUD"
	add_child(hud)
	hud.setup(_player)


func _process(delta: float) -> void:
	_time += delta
	for i in range(_crystal_lights.size()):
		var l := _crystal_lights[i]
		l.light_energy = 1.9 + sin(_time * 2.4 + float(i) * 1.5) * 0.25

	if is_instance_valid(_player) and is_instance_valid(_camera_pivot):
		var desired := _player.global_position
		_camera_pivot.position = _camera_pivot.position.lerp(desired, minf(1.0, delta * 7.5))
		if _shake_amount > 0.005:
			_shake_amount = maxf(0.0, _shake_amount - delta * 1.8)
			_camera_pivot.position += Vector3(
				randf_range(-_shake_amount, _shake_amount),
				randf_range(-_shake_amount * 0.5, _shake_amount * 0.5),
				randf_range(-_shake_amount, _shake_amount)
			)


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.035, 0.048, 0.072)

	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.14, 0.20, 0.29)
	env.ambient_light_energy = 0.52

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.12

	# Crisp glow/bloom so warm amber lantern & phosphor-cyan quartz pop
	env.glow_enabled = true
	env.glow_intensity = 0.58
	env.glow_bloom = 0.22
	env.glow_hdr_threshold = 1.05

	# Deep subterranean chasm mist
	env.fog_enabled = true
	env.fog_light_color = Color(0.06, 0.095, 0.14)
	env.fog_density = 0.016
	env.fog_height = -1.2
	env.fog_height_density = 0.48

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# Cool subterranean shaft rim light from upper-left (like our visual target!)
	var dir_light := DirectionalLight3D.new()
	dir_light.light_color = Color(0.56, 0.72, 0.92)
	dir_light.light_energy = 0.42
	dir_light.shadow_enabled = true
	dir_light.directional_shadow_max_distance = 36.0
	dir_light.rotation_degrees = Vector3(-52.0, -32.0, 0.0)
	add_child(dir_light)


func _build_materials() -> void:
	_flagstone_mat = StandardMaterial3D.new()
	_flagstone_mat.albedo_texture = load("res://assets/textures/stone_flagstone_albedo.png")
	_flagstone_mat.normal_enabled = true
	_flagstone_mat.normal_texture = load("res://assets/textures/stone_flagstone_normal.png")
	_flagstone_mat.normal_scale = 1.15
	_flagstone_mat.roughness_texture = load("res://assets/textures/stone_flagstone_roughness.png")
	_flagstone_mat.roughness = 0.88
	_flagstone_mat.uv1_triplanar = true
	_flagstone_mat.uv1_scale = Vector3(0.32, 0.32, 0.32)

	_pillar_mat = StandardMaterial3D.new()
	_pillar_mat.albedo_texture = load("res://assets/textures/stone_pillar_albedo.png")
	_pillar_mat.normal_enabled = true
	_pillar_mat.normal_texture = load("res://assets/textures/stone_pillar_normal.png")
	_pillar_mat.normal_scale = 1.1
	_pillar_mat.roughness_texture = load("res://assets/textures/stone_pillar_roughness.png")
	_pillar_mat.roughness = 0.90
	_pillar_mat.uv1_triplanar = true
	_pillar_mat.uv1_scale = Vector3(0.30, 0.30, 0.30)


func _load_kit() -> void:
	var kit_scene: PackedScene = load("res://assets/models/stratum1_kit.glb")
	if kit_scene != null:
		_kit_root = kit_scene.instantiate()


func _build_arena() -> void:
	# 1. Southwest Pillared Hall Landing (where the Delver starts)
	_add_stone_slab(Vector3(-5.2, -1.5, 4.4), Vector3(11.0, 3.0, 10.5), _flagstone_mat)
	# Organic sculpted cliff rock skirts hiding sharp slab edges over the chasm!
	_place_kit_prop("CliffLedge", Vector3(-5.2, -2.55, -0.85), 0.0, false)
	_place_kit_prop("CliffLedge", Vector3(0.35, -2.55, 4.4), 90.0, false)

	# 2. Sculpted Central Stone Bridge spanning the abyssal chasm!
	_place_kit_prop("CliffBridge", Vector3(-0.2, 0.0, 0.0), -45.0, false)
	# Smooth invisible walkable bridge collision deck matching the sculpted bridge
	_add_invisible_blocker(Vector3(-0.2, -0.5, 0.0), Vector3(4.6, 1.0, 6.6), -45.0)

	# 3. Northeast Shadowed Crypt Landing (where Calcified Husks emerge!)
	_add_stone_slab(Vector3(5.2, -1.5, -5.0), Vector3(11.5, 3.0, 10.5), _flagstone_mat)
	_place_kit_prop("CliffLedge", Vector3(5.2, -2.55, 0.25), 180.0, false)
	_place_kit_prop("CliffLedge", Vector3(-0.55, -2.55, -5.0), -90.0, false)

	# 4. Distant dark chasm floor far below (catches fog & abyssal depth)
	_add_stone_slab(Vector3(0.0, -7.5, 0.0), Vector3(52.0, 1.0, 52.0), _pillar_mat, 0.0, false)

	# 5. Ruined perimeter walls & megalithic archways framing the hall
	_add_stone_slab(Vector3(-10.6, 1.9, 4.4), Vector3(0.9, 4.2, 10.8), _pillar_mat)
	_add_stone_slab(Vector3(-5.2, 1.9, 9.6), Vector3(11.2, 4.2, 0.9), _pillar_mat)
	_add_stone_slab(Vector3(10.8, 1.9, -5.0), Vector3(0.9, 4.2, 10.8), _pillar_mat)
	_add_stone_slab(Vector3(5.2, 1.9, -10.2), Vector3(11.6, 4.2, 0.9), _pillar_mat)

	# Invisible safety rails over open chasm drops (leaving bridge mouths wide open)
	_add_invisible_blocker(Vector3(-6.2, 1.0, -0.9), Vector3(7.4, 2.5, 0.4))
	_add_invisible_blocker(Vector3(0.4, 1.0, 6.0), Vector3(0.4, 2.5, 7.0))
	_add_invisible_blocker(Vector3(-0.6, 1.0, -6.2), Vector3(0.4, 2.5, 7.0))
	_add_invisible_blocker(Vector3(6.4, 1.0, 0.4), Vector3(7.4, 2.5, 0.4))

	# 6. Modular Blender Stratum I Kit props: Carved Pillars, Megalith Arches, Quartz & Rubble
	for p_pos in [
		Vector3(-8.4, 0.0, 1.2),
		Vector3(-8.4, 0.0, 7.2),
		Vector3(-2.6, 0.0, 7.4),
		Vector3(2.4, 0.0, -8.2),
		Vector3(8.6, 0.0, -8.0),
		Vector3(8.6, 0.0, -1.8),
	]:
		_place_kit_prop("CarvedPillar", p_pos, 0.0, true, 0.65)

	_place_kit_prop("MegalithArch", Vector3(-6.8, 0.0, 0.8), -45.0, false)
	_place_kit_prop("MegalithArch", Vector3(6.8, 0.0, -2.2), -45.0, false)

	# Glowing phosphor-cyan quartz clusters with dynamic cyan point lights!
	for q_pos in [
		Vector3(-9.0, 0.0, 5.2),
		Vector3(-3.0, 0.0, -0.2),
		Vector3(2.2, 0.0, 0.2),
		Vector3(8.8, 0.0, -4.6),
		Vector3(3.4, 0.0, -8.8),
	]:
		_place_crystal_cluster(q_pos)

	# Warm flickering iron braziers framing the Southwest expedition hall
	for b_pos in [Vector3(-7.6, 0.0, 4.2), Vector3(-2.8, 0.0, 3.4)]:
		_place_kit_prop("AncientBrazier", b_pos, 0.0, true, 0.45)
		var bl := OmniLight3D.new()
		bl.light_color = Color(1.0, 0.62, 0.24)
		bl.light_energy = 2.8
		bl.omni_range = 8.5
		bl.omni_attenuation = 1.4
		bl.position = b_pos + Vector3(0.0, 1.45, 0.0)
		add_child(bl)

	# Scattered broken stone rubble
	for r_data in [
		[Vector3(-7.4, 0.0, 8.2), 25.0],
		[Vector3(-2.2, 0.0, 5.6), 110.0],
		[Vector3(2.8, 0.0, -1.0), -35.0],
		[Vector3(7.8, 0.0, -6.6), 60.0],
	]:
		_place_kit_prop("StoneRubble", r_data[0], r_data[1], false)


func _add_stone_slab(pos: Vector3, sz: Vector3, mat: Material, rot_y_deg: float = 0.0, with_col: bool = true) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation_degrees.y = rot_y_deg
	body.collision_layer = 1
	add_child(body)

	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = sz
	mi.mesh = box
	mi.material_override = mat
	body.add_child(mi)

	if with_col:
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = sz
		col.shape = shape
		body.add_child(col)


func _add_invisible_blocker(pos: Vector3, sz: Vector3, rot_y_deg: float = 0.0) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation_degrees.y = rot_y_deg
	body.collision_layer = 1
	add_child(body)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = sz
	col.shape = shape
	body.add_child(col)


func _place_kit_prop(node_name: String, pos: Vector3, rot_y_deg: float, add_collider: bool, col_radius: float = 0.6) -> void:
	if _kit_root == null:
		return
	var src := _kit_root.find_child(node_name, true, false)
	if src == null:
		return
	var copy := src.duplicate() as Node3D
	copy.position = pos
	copy.rotation_degrees.y = rot_y_deg
	add_child(copy)

	if add_collider:
		var body := StaticBody3D.new()
		body.position = pos
		body.collision_layer = 1
		add_child(body)
		var col := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = col_radius
		cyl.height = 3.5
		col.shape = cyl
		col.position = Vector3(0.0, 1.75, 0.0)
		body.add_child(col)


func _place_crystal_cluster(pos: Vector3) -> void:
	_place_kit_prop("QuartzCluster", pos, randf() * 360.0, true, 0.45)
	var light := OmniLight3D.new()
	light.light_color = Color(0.35, 0.90, 1.0)
	light.light_energy = 1.9
	light.omni_range = 6.2
	light.omni_attenuation = 1.5
	light.position = pos + Vector3(0.0, 0.85, 0.0)
	add_child(light)
	_crystal_lights.append(light)


func _spawn_dust_particles() -> void:
	var p := GPUParticles3D.new()
	p.amount = 90
	p.lifetime = 5.5
	p.position = Vector3(0.0, 1.6, 0.0)
	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(11.0, 2.2, 11.0)
	pmat.gravity = Vector3(0.0, 0.06, 0.0)
	pmat.initial_velocity_min = 0.05
	pmat.initial_velocity_max = 0.18
	pmat.color = Color(0.84, 0.90, 0.96, 0.42)
	p.process_material = pmat

	var quad := QuadMesh.new()
	quad.size = Vector2(0.06, 0.06)
	var qmat := StandardMaterial3D.new()
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qmat.vertex_color_use_as_albedo = true
	quad.material = qmat
	p.draw_pass_1 = quad
	add_child(p)
