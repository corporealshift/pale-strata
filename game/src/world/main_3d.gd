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
var _inspect_mode: bool = false
var _hud: MobileHUD
var _fx: CombatFX
var _loot: GroundLoot

## Test pickups placed near the start: one a new Delver can use, one that needs a stat.
const STARTER_TABLETS: Dictionary = {
	"fissure_snare": Vector3(-10.2, 0.0, 1.6),
	"fault_line": Vector3(-6.2, 0.0, -2.6),
}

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

	# Spawn animated 3D Delver in the West Ruined Pillar Hall facing East across the bridge
	_player = Player3D.new()
	_player.name = "Player3D"
	_player.spawn_position = Vector3(-7.5, 0.08, 0.0)
	_player.position = _player.spawn_position
	_player.facing_dir = Vector3(1.0, 0.0, 0.0)
	add_child(_player)

	# Isometric 3/4 Diablo II: Resurrected style camera rig (looking NW->SE diagonal so X-bridge spans cleanly across screen!)
	_camera_pivot = Node3D.new()
	_camera_pivot.position = _player.position
	add_child(_camera_pivot)

	_camera = Camera3D.new()
	_camera.fov = 26.0
	_camera.near = 0.5
	_camera.far = 90.0
	_camera.position = Vector3(11.5, 16.5, 14.5)
	_camera_pivot.add_child(_camera)
	_camera.look_at(_camera_pivot.position + Vector3(0.0, 0.9, 0.0), Vector3.UP)
	_camera.current = true

	var cam_basis := _camera.global_transform.basis
	_player.set_camera_basis(cam_basis.x, -cam_basis.z)
	_player.screen_shake_requested.connect(func(strength: float) -> void:
		_shake_amount = maxf(_shake_amount, strength)
	)

	_fx = CombatFX.new()
	_fx.name = "CombatFX"
	add_child(_fx)
	_player.hit_landed.connect(_fx.show_damage)
	_player.hurt.connect(_fx.show_hurt)
	_player.hitstop_requested.connect(_fx.hitstop)

	_loot = GroundLoot.new()
	_loot.name = "GroundLoot"
	_loot.player = _player

	# Spawn mixed Stratum I enemy pack in the East Crypt (bruisers + fast flankers + ranged crystal spitter!)
	var enemies: Array[Node3D] = []
	var husk_spawns: Array[Vector3] = [
		Vector3(6.0, 0.08, 0.0),
		Vector3(10.4, 0.08, -2.8),
	]
	for i in range(husk_spawns.size()):
		var husk := CalcifiedHusk3D.new()
		husk.name = "CalcifiedHusk_%d" % i
		husk.position = husk_spawns[i]
		husk.target_player = _player
		add_child(husk)
		husk.killed.connect(_on_enemy_killed)
		enemies.append(husk)

	var stalker_spawns: Array[Dictionary] = [
		{"pos": Vector3(7.6, 0.08, -2.6), "side": -1.0},
		{"pos": Vector3(7.6, 0.08, 2.6), "side": 1.0},
	]
	for i in range(stalker_spawns.size()):
		var stalker := ChalkStalker3D.new()
		stalker.name = "ChalkStalker_%d" % i
		stalker.position = stalker_spawns[i]["pos"]
		stalker.flank_side = float(stalker_spawns[i]["side"])
		stalker.target_player = _player
		add_child(stalker)
		stalker.killed.connect(_on_enemy_killed)
		enemies.append(stalker)

	var spitter := QuartzSpitter3D.new()
	spitter.name = "QuartzSpitter_0"
	spitter.position = Vector3(10.0, 0.08, 0.6)
	spitter.target_player = _player
	add_child(spitter)
	spitter.killed.connect(_on_enemy_killed)
	enemies.append(spitter)

	_player.set_enemies(enemies)

	# Attach existing multi-touch Android HUD
	_hud = MobileHUD.new()
	_hud.name = "MobileHUD"
	add_child(_hud)
	_hud.setup(_player)

	# Added after the HUD so it sees taps first and can keep them from the joystick
	_loot.is_touch_blocked = _hud.blocks_touch
	_loot.message.connect(_hud.show_toast.bind(MobileHUD.ToastPriority.PICKUP))
	add_child(_loot)
	for skill_id: String in STARTER_TABLETS:
		_loot.spawn_tablet(skill_id, STARTER_TABLETS[skill_id])

	_check_visual_inspect_arg()


func _check_visual_inspect_arg() -> void:
	var out_dir := ""
	var shot_idx := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--visual-inspect="):
			out_dir = arg.substr("--visual-inspect=".length())
		elif arg.begins_with("--shot="):
			shot_idx = int(arg.substr("--shot=".length()))
	if not out_dir.is_empty():
		_run_visual_inspect(out_dir, shot_idx)


func _run_visual_inspect(out_dir: String, only_shot: int = -1) -> void:
	_inspect_mode = true
	DirAccess.make_dir_recursive_absolute(out_dir)
	var shots: Array[Dictionary] = [
		{"name": "01_quartz_spitter_closeup.png", "pivot": Vector3(10.8, 0.08, 0.3), "cam": Vector3(-2.6, 2.0, 3.4), "look": Vector3(0.0, 0.95, 0.0), "hud": false, "node_anim": "QuartzSpitter_0", "anim": "Idle", "seek": 0.4},
		{"name": "02_chalk_stalker_closeup.png", "pivot": Vector3(7.6, 0.08, 2.6), "cam": Vector3(-2.4, 1.8, 3.0), "look": Vector3(0.0, 0.80, 0.0), "hud": false, "node_anim": "ChalkStalker_1", "anim": "Idle", "seek": 0.4},
		{"name": "03_cleave_vfx_closeup.png", "pivot": _player.position, "cam": Vector3(-0.8, 4.4, 5.0), "look": Vector3(0.8, 0.85, 0.0), "hud": false, "player_anim": "AttackCleave", "seek": 0.58, "vfx": "cleave"},
		{"name": "04_slam_vfx_closeup.png", "pivot": _player.position, "cam": Vector3(-0.8, 4.6, 5.4), "look": Vector3(1.1, 0.75, 0.0), "hud": false, "player_anim": "CastSlam", "seek": 0.375, "vfx": "slam"},
		{"name": "05_mixed_pack_overview.png", "pivot": Vector3(4.5, 0.0, 0.0), "cam": Vector3(11.5, 16.5, 14.5), "look": Vector3(0.0, 0.9, 0.0), "hud": true, "player_anim": "Idle", "seek": 0.4, "move_player": Vector3(0.5, 0.0, 0.0)},
	]
	for idx in range(shots.size()):
		if only_shot >= 0 and idx != only_shot:
			continue
		var s := shots[idx]
		_hud.visible = bool(s["hud"])
		if s.has("move_player"):
			_player.position = s["move_player"]
		var p_anim := String(s.get("player_anim", ""))
		if not p_anim.is_empty():
			_player.set_physics_process(false)
			var ap: AnimationPlayer = _player.get("_anim_player")
			var seek_t := float(s.get("seek", -1.0))
			if ap != null:
				ap.stop(true)
				ap.play(p_anim, 0.0)
				if seek_t >= 0.0:
					ap.seek(seek_t, true)
					ap.pause()
		var n_name := String(s.get("node_anim", ""))
		if not n_name.is_empty():
			var target_n := get_node_or_null(n_name)
			if target_n != null:
				target_n.set_physics_process(false)
				var nap: AnimationPlayer = target_n.get("_anim_player")
				var seek_t := float(s.get("seek", -1.0))
				if nap != null:
					nap.stop(true)
					nap.play(String(s.get("anim", "Idle")), 0.0)
					if seek_t >= 0.0:
						nap.seek(seek_t, true)
						nap.pause()
		_camera_pivot.position = s["pivot"]
		_camera.position = s["cam"]
		_camera.look_at(_camera_pivot.global_position + s["look"], Vector3.UP)
		# Let Godot finish initial swapchain frames before spawning transient VFX so we capture mid-effect!
		for _f in range(8):
			await get_tree().process_frame
		var vfx_kind := String(s.get("vfx", ""))
		if vfx_kind == "cleave":
			CombatVFX3D.spawn_cleave_arc(self, _player.position, Vector3(1.0, 0.0, 0.0), 2.8, Color("#f2a94b"))
			CombatVFX3D.spawn_hit_burst(self, _player.position + Vector3(1.9, 1.15, 0.0), Color("#f2a94b"), false)
		elif vfx_kind == "slam":
			CombatVFX3D.spawn_seismic_slam(self, _player.position, Vector3(1.0, 0.0, 0.0), 4.2, Color("#e87838"))
		if not vfx_kind.is_empty():
			for _f2 in range(5):
				await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		var path := out_dir.path_join(String(s["name"]))
		img.save_png(path)
		print("VISUAL_INSPECT_SAVED: ", path)
	get_tree().quit()


func _on_enemy_killed(enemy: Node3D) -> void:
	_loot.on_enemy_killed(enemy)


func _process(delta: float) -> void:
	_time += delta
	for i in range(_crystal_lights.size()):
		var l := _crystal_lights[i]
		l.light_energy = 1.9 + sin(_time * 2.4 + float(i) * 1.5) * 0.25

	if not _inspect_mode and is_instance_valid(_player) and is_instance_valid(_camera_pivot):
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
	# Clean, non-overlapping floorplan (all walkable tops flush at EXACT Y = 0.0):
	#   West Pillar Hall:  X in [-14.0, -3.5], Z in [-5.5, +5.5]
	#   Open Chasm Gap:    X in [-3.5, +3.5] (7.0m deep misty abyss!)
	#   Stone Bridge:      X in [-3.6, +3.6], Z in [-2.2, +2.2] (flush at Y = 0.0)
	#   East Crypt Hall:   X in [+3.5, +14.0], Z in [-5.5, +5.5]

	# 1. West Ruined Pillar Hall (Delver start)
	_add_stone_slab(Vector3(-8.75, -1.5, 0.0), Vector3(10.5, 3.0, 11.0), _flagstone_mat)
	# Flank chasm cliff skirts ONLY outside the bridge mouth (Z in [-5.5,-2.1] and [+2.1,+5.5])
	_place_kit_prop("CliffLedge", Vector3(-3.3, -2.6, -3.85), 0.0, false)
	_place_kit_prop("CliffLedge", Vector3(-3.3, -2.6, 3.85), 0.0, false)

	# 2. Flush Central Stone Bridge spanning the 7.0m chasm (X in [-3.6, +3.6], Z in [-2.2, +2.2])
	_place_kit_prop("CliffBridge", Vector3(0.0, 0.0, 0.0), 0.0, false)
	# Exact flush walkable deck collider (top at Y = 0.0)
	_add_invisible_blocker(Vector3(0.0, -0.5, 0.0), Vector3(7.4, 1.0, 4.4))
	# Solid bridge parapet curb colliders so characters NEVER clip through the stone rails or fall off!
	_add_invisible_blocker(Vector3(0.0, 0.85, -2.02), Vector3(7.2, 1.7, 0.56))
	_add_invisible_blocker(Vector3(0.0, 0.85, 2.02), Vector3(7.2, 1.7, 0.56))

	# 3. East Shadowed Crypt Landing (Calcified Husks emerge here)
	_add_stone_slab(Vector3(8.75, -1.5, 0.0), Vector3(10.5, 3.0, 11.0), _flagstone_mat)
	_place_kit_prop("CliffLedge", Vector3(3.3, -2.6, -3.85), 180.0, false)
	_place_kit_prop("CliffLedge", Vector3(3.3, -2.6, 3.85), 180.0, false)

	# 4. Distant dark chasm floor far below (catches blue-slate fog & abyssal depth)
	_add_stone_slab(Vector3(0.0, -8.5, 0.0), Vector3(56.0, 1.0, 48.0), _pillar_mat, 0.0, false)

	# 5. Ruined perimeter walls framing West & East halls (low ruined curbs on camera-facing South side so sightline stays open!)
	_add_stone_slab(Vector3(-14.2, 1.9, 0.0), Vector3(0.9, 4.4, 11.8), _pillar_mat)
	_add_stone_slab(Vector3(-8.75, 1.9, -5.8), Vector3(11.4, 4.4, 0.9), _pillar_mat)
	_add_stone_slab(Vector3(-8.75, 0.34, 5.8), Vector3(11.4, 0.68, 0.9), _pillar_mat)

	_add_stone_slab(Vector3(14.2, 1.9, 0.0), Vector3(0.9, 4.4, 11.8), _pillar_mat)
	_add_stone_slab(Vector3(8.75, 1.9, -5.8), Vector3(11.4, 4.4, 0.9), _pillar_mat)
	_add_stone_slab(Vector3(8.75, 0.34, 5.8), Vector3(11.4, 0.68, 0.9), _pillar_mat)

	# Exact safety rails along the 4 open chasm flank edges (bridge mouth Z in [-1.75, +1.75] stays 100% open!)
	_add_invisible_blocker(Vector3(-3.35, 1.0, -3.95), Vector3(0.45, 2.2, 3.8))
	_add_invisible_blocker(Vector3(-3.35, 1.0, 3.95), Vector3(0.45, 2.2, 3.8))
	_add_invisible_blocker(Vector3(3.35, 1.0, -3.95), Vector3(0.45, 2.2, 3.8))
	_add_invisible_blocker(Vector3(3.35, 1.0, 3.95), Vector3(0.45, 2.2, 3.8))

	# 6. Modular Blender Stratum I Kit props: Carved Pillars, Vaulted Arches, Quartz & Braziers
	for p_pos in [
		Vector3(-11.8, 0.0, -3.6),
		Vector3(-11.8, 0.0, 3.6),
		Vector3(-4.6, 0.0, -4.2),
		Vector3(-4.6, 0.0, 4.2),
		Vector3(4.6, 0.0, -4.2),
		Vector3(4.6, 0.0, 4.2),
		Vector3(11.8, 0.0, -3.6),
		Vector3(11.8, 0.0, 3.6),
	]:
		_place_kit_prop("CarvedPillar", p_pos, 0.0, true, 0.65)

	# Monumental stone archways framing both ends of the bridge (rotated 90° so opening faces X-bridge!)
	_place_kit_prop("MegalithArch", Vector3(-4.1, 0.0, 0.0), 90.0, false)
	_place_kit_prop("MegalithArch", Vector3(4.1, 0.0, 0.0), 90.0, false)
	for arch_x in [-4.1, 4.1]:
		for arch_z in [-2.15, 2.15]:
			_add_invisible_blocker(Vector3(arch_x, 1.5, arch_z), Vector3(1.30, 3.0, 1.30))

	# Glowing phosphor-cyan quartz clusters along chasm ledges and crypt corners
	for q_pos in [
		Vector3(-12.2, 0.0, 0.0),
		Vector3(-4.2, 0.0, -3.4),
		Vector3(-4.2, 0.0, 3.4),
		Vector3(4.2, 0.0, -3.4),
		Vector3(4.2, 0.0, 3.4),
		Vector3(12.2, 0.0, 0.0),
	]:
		_place_crystal_cluster(q_pos)

	# Warm flickering iron braziers framing the West hall entrance toward the bridge
	for b_pos in [Vector3(-8.2, 0.0, -3.4), Vector3(-8.2, 0.0, 3.4)]:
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
		[Vector3(-10.4, 0.0, 4.4), 25.0],
		[Vector3(-6.2, 0.0, -4.4), 110.0],
		[Vector3(6.8, 0.0, -4.3), -35.0],
		[Vector3(10.6, 0.0, 4.2), 60.0],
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
	light.light_color = Color(0.26, 0.88, 1.0)
	light.light_energy = 1.75
	light.omni_range = 6.2
	light.omni_attenuation = 1.5
	light.position = pos + Vector3(0.0, 0.85, 0.0)
	add_child(light)
	_crystal_lights.append(light)
	var haze := CrystalHaze.create_cluster_haze()
	haze.position = pos + Vector3(0.0, 0.62, 0.0)
	add_child(haze)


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
