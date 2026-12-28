extends CharacterBody3D
class_name Player3D
## Real-time 3D Delver controller: isometric camera-aligned movement, Blender skeletal
## animations (Idle/Run/AttackCleave/CastSlam/Hit/Death), flickering shadow-casting
## amber hip lantern, 3D ground aim previews, and live combat hitboxes + Skill XP.

signal skill_cast_feedback(message: String, accent: Color)
signal screen_shake_requested(intensity: float)
signal hit_landed(world_pos: Vector3, amount: float, crit: bool, heavy: bool, affinity_tag: String)
signal hurt(world_pos: Vector3, amount: float)
signal hitstop_requested(seconds: float)
signal died

const MOVE_SPEED: float = 5.4
const TURN_SPEED: float = 14.0
const GRAVITY: float = 22.0
const HITSTOP_HEAVY: float = 0.09
const HITSTOP_CRIT: float = 0.045
## Short on purpose: being surrounded has to hurt more than fighting one enemy.
const HURT_GRACE: float = 0.18

var external_move_vector: Vector2 = Vector2.ZERO
var facing_dir: Vector3 = Vector3(0.707, 0.0, -0.707).normalized()
var spawn_position: Vector3 = Vector3(-5.0, 0.2, 4.5)

var _model_root: Node3D
var _anim_player: AnimationPlayer
var _lantern: OmniLight3D
var _aim_mesh: MeshInstance3D
var _aim_imm: ImmediateMesh
var _vfx_root: Node3D
var _brace_shield: MeshInstance3D

var _flicker_time: float = 0.0
var _footstep_timer: float = 0.0
var _action_lock_timer: float = 0.0
var _current_anim: String = ""
var _brace_timer: float = 0.0
var _guard_damage_mult: float = 1.0
var _dash_timer: float = 0.0
var _dash_velocity: Vector3 = Vector3.ZERO
var _invuln_timer: float = 0.0
var _is_dead: bool = false
## Set while floors change: no moving, casting or taking damage.
var locked: bool = false

var _is_aiming: bool = false
var _aim_skill_def: Dictionary = {}
var _aim_dir_3d: Vector3 = Vector3.FORWARD
var _aim_strength: float = 0.0

var _active_vfx: Array[Dictionary] = []
var _enemies: Array[Node3D] = []
## The floor being played, so thrown skills land on it
var floor_map: StratumFloor
var effects := SkillEffects.new()
var _equip_kit: Node3D
var _parts_kit: Node3D
var _hero_inst: Node3D
var _loaded_class_id: String = ""
var _default_weapon_mesh: Node3D
var _bone_sockets: Dictionary = {}
var _equip_instances: Dictionary = {}

# Camera basis projected onto XZ plane (45-degree isometric view)
var _iso_right: Vector3 = Vector3(0.7071, 0.0, 0.7071)
var _iso_forward: Vector3 = Vector3(-0.7071, 0.0, 0.7071)


func _ready() -> void:
	effects.name = "SkillEffects"
	effects.player = self
	add_child(effects)
	collision_layer = 2
	collision_mask = StratumFloor.CHARACTER_MASK

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.75
	col.shape = cap
	col.position = Vector3(0.0, 0.88, 0.0)
	add_child(col)

	_model_root = Node3D.new()
	_model_root.name = "ModelRoot"
	_model_root.rotation.y = atan2(facing_dir.x, facing_dir.z)
	add_child(_model_root)

	var kit_scene := load("res://assets/models/equipment_kit.glb") as PackedScene
	if kit_scene != null:
		_equip_kit = kit_scene.instantiate()
	var parts_scene := load("res://assets/models/equipment_parts.glb") as PackedScene
	if parts_scene != null:
		_parts_kit = parts_scene.instantiate()

	_load_class_model(GameState.active_class_id)

	GameState.inventory.equipment_changed.connect(_sync_equipment_visuals)
	GameState.progression_changed.connect(_on_game_state_changed)
	_sync_equipment_visuals()

	# Warm flickering amber hip lantern casting real-time 3D shadows across stone!
	_lantern = OmniLight3D.new()
	_lantern.light_color = Color(1.0, 0.66, 0.28)
	_lantern.light_energy = 3.4
	_lantern.omni_range = 14.5
	_lantern.omni_attenuation = 1.25
	_lantern.shadow_enabled = true
	_lantern.shadow_bias = 0.06
	_lantern.shadow_normal_bias = 1.2
	_lantern.position = Vector3(-0.65, 1.48, 0.35)
	_model_root.add_child(_lantern)

	# 3D ground aim preview mesh
	_aim_imm = ImmediateMesh.new()
	_aim_mesh = MeshInstance3D.new()
	_aim_mesh.mesh = _aim_imm
	var aim_mat := StandardMaterial3D.new()
	aim_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aim_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aim_mat.vertex_color_use_as_albedo = true
	aim_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_aim_mesh.material_override = aim_mat
	_aim_mesh.position = Vector3(0.0, 0.08, 0.0)
	add_child(_aim_mesh)

	# Iron Brace shimmering bronze shield shell
	_brace_shield = MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 1.15
	sph.height = 2.1
	_brace_shield.mesh = sph
	var sh_mat := StandardMaterial3D.new()
	sh_mat.albedo_color = Color(0.85, 0.72, 0.45, 0.22)
	sh_mat.emission_enabled = true
	sh_mat.emission = Color(0.95, 0.75, 0.35)
	sh_mat.emission_energy_multiplier = 1.6
	sh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sh_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_brace_shield.material_override = sh_mat
	_brace_shield.position = Vector3(0.0, 1.0, 0.0)
	_brace_shield.visible = false
	add_child(_brace_shield)

	_vfx_root = Node3D.new()
	add_child(_vfx_root)


func set_camera_basis(cam_right: Vector3, cam_forward: Vector3) -> void:
	_iso_right = Vector3(cam_right.x, 0.0, cam_right.z).normalized()
	_iso_forward = Vector3(cam_forward.x, 0.0, cam_forward.z).normalized()


## Puts the Delver somewhere new and makes it the place they reform after falling.
func place_at(pos: Vector3, facing: Vector3) -> void:
	spawn_position = pos
	global_position = pos
	velocity = Vector3.ZERO
	_dash_timer = 0.0
	effects.reset()
	facing_dir = facing
	_model_root.rotation.y = atan2(facing.x, facing.z)


func is_alive() -> bool:
	return not _is_dead


func set_enemies(list: Array[Node3D]) -> void:
	_enemies = list


func get_enemies() -> Array[Node3D]:
	return _enemies


func is_dashing() -> bool:
	return _dash_timer > 0.0


## Moves fast in a straight line, untouchable on the way.
func dash_along(dir: Vector3, distance: float, seconds: float) -> void:
	_dash_timer = maxf(0.05, seconds)
	_dash_velocity = dir * (distance / _dash_timer)
	make_untouchable(_dash_timer + 0.12)


func make_untouchable(seconds: float) -> void:
	_invuln_timer = maxf(_invuln_timer, seconds)


func _physics_process(delta: float) -> void:
	_flicker_time += delta
	var flicker := sin(_flicker_time * 7.5) * 0.20 + sin(_flicker_time * 17.3) * 0.12
	_lantern.light_energy = 3.4 + flicker
	_lantern.omni_range = (13.5 + flicker * 0.35) * (1.0 + GameState.get_modifier("light_radius_pct"))

	if _invuln_timer > 0.0:
		_invuln_timer = maxf(0.0, _invuln_timer - delta)
	if _brace_timer > 0.0:
		_brace_timer = maxf(0.0, _brace_timer - delta)
		_brace_shield.visible = _brace_timer > 0.0
		_brace_shield.rotate_y(delta * 1.4)
	if _action_lock_timer > 0.0:
		_action_lock_timer = maxf(0.0, _action_lock_timer - delta)

	_update_vfx(delta)
	_rebuild_aim_mesh()

	if _is_dead or locked:
		velocity = Vector3.ZERO
		return

	var kb_vec := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var stick := external_move_vector if external_move_vector.length() > 0.05 else kb_vec
	if stick.length() > 1.0:
		stick = stick.normalized()

	# Map 2D screen-space stick onto isometric XZ ground plane
	var move_world := _iso_right * stick.x + _iso_forward * (-stick.y)
	var speed_mult := 0.32 if _action_lock_timer > 0.0 else 1.0

	speed_mult *= 1.0 + GameState.get_modifier("move_speed_pct")

	var is_dashing := _dash_timer > 0.0
	if is_dashing:
		_dash_timer = maxf(0.0, _dash_timer - delta)
		velocity.x = _dash_velocity.x
		velocity.z = _dash_velocity.z
	elif move_world.length() > 0.08:
		var dir := move_world.normalized()
		velocity.x = dir.x * MOVE_SPEED * speed_mult
		velocity.z = dir.z * MOVE_SPEED * speed_mult
		if _action_lock_timer <= 0.0:
			facing_dir = dir
			_play_anim("Run")
			_footstep_timer -= delta
			if is_on_floor() and _footstep_timer <= 0.0:
				_footstep_timer = 0.30
				AudioManager.play_sfx("footstep", 0.10, -13.5, 220)
				CombatVFX3D.spawn_footstep_dust(get_parent(), global_position)
	else:
		_footstep_timer = 0.08
		velocity.x = move_toward(velocity.x, 0.0, 26.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 26.0 * delta)
		if _action_lock_timer <= 0.0:
			_play_anim("Idle")

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	move_and_slide()

	# After the last dash tick, drop to run speed so momentum does not double the distance.
	if is_dashing and _dash_timer <= 0.0:
		velocity = velocity.limit_length(MOVE_SPEED)

	# Safety catch if somehow pushed off the chasm edge
	if global_position.y < -4.0:
		global_position = spawn_position
		velocity = Vector3.ZERO

	# Smoothly rotate 3D model to face movement/target direction (full 360°!)
	var target_yaw := atan2(facing_dir.x, facing_dir.z)
	_model_root.rotation.y = lerp_angle(_model_root.rotation.y, target_yaw, minf(1.0, TURN_SPEED * delta))


func start_aim(skill_id: String) -> void:
	_aim_skill_def = DataLoader.get_skill_def(skill_id)
	_is_aiming = not _aim_skill_def.is_empty()
	_aim_dir_3d = _resolve_smart_direction(_skill_range_m(_aim_skill_def))
	_aim_strength = 0.0


func update_aim(dir_2d: Vector2, strength: float) -> void:
	if not _is_aiming:
		return
	_aim_strength = clampf(strength, 0.0, 1.0)
	if dir_2d.length() > 0.15:
		var world_dir := (_iso_right * dir_2d.x + _iso_forward * (-dir_2d.y)).normalized()
		if world_dir.length() > 0.1:
			_aim_dir_3d = world_dir
			facing_dir = world_dir


func cancel_aim() -> void:
	_is_aiming = false
	_aim_skill_def = {}
	_aim_strength = 0.0


func cast_skill(skill_id: String, aim_dir_2d: Vector2, was_dragged: bool) -> bool:
	cancel_aim()
	if _is_dead or locked:
		return false
	var sdef := DataLoader.get_skill_def(skill_id)
	if sdef.is_empty():
		return false

	var energy_cost: float = GameState.get_skill_energy_cost(skill_id)
	var energy_ratio := GameState.energy / maxf(1.0, GameState.max_energy)
	if not GameState.spend_energy(energy_cost):
		skill_cast_feedback.emit("Need %d Energy for %s" % [roundi(energy_cost), String(sdef.get("name", skill_id))], Color(0.95, 0.45, 0.42))
		return false

	var is_primary := skill_id == GameState.primary_skill_id
	var wprof: Dictionary = WeaponProfiles.get_active_profile() if is_primary else {}
	var range_m := _skill_range_m(sdef)
	if sdef.has("effect"):
		range_m = float(sdef["effect"].get("reach", range_m)) * SkillEffects.get_reach_mult(skill_id)
	if is_primary:
		range_m *= float(wprof.get("range_mult", 1.0))
	var dir := facing_dir
	if was_dragged and aim_dir_2d.length() > 0.15:
		dir = (_iso_right * aim_dir_2d.x + _iso_forward * (-aim_dir_2d.y)).normalized()
	else:
		dir = _resolve_smart_direction(range_m)

	facing_dir = dir
	_model_root.rotation.y = atan2(dir.x, dir.z)

	# Heavy strikes, guards and dashes are flagged per skill in skills.json (or by heavy weapon!)
	var heavy := bool(sdef.get("heavy", false)) or (is_primary and bool(wprof.get("heavy_stagger", false)))
	var w_mode := String(wprof.get("mode", "cleave")) if is_primary else ""
	var guard: Dictionary = sdef.get("guard", {})
	var dash: Dictionary = sdef.get("dash", {})
	if heavy:
		_play_anim("CastSlam", true)
		_action_lock_timer = 0.56
		AudioManager.play_sfx("swing_heavy", 0.06, -4.0)
	elif not guard.is_empty():
		_play_anim("Hit", true)
		_action_lock_timer = 0.22
		AudioManager.play_sfx("skill_guard", 0.04, -2.5)
	elif not dash.is_empty():
		var is_blink := skill_id == "phase_blink"
		_play_anim("CastStaff" if is_blink else "AttackCleave", true)
		_action_lock_timer = 0.34
		AudioManager.play_sfx("skill_cast_crystal" if is_blink else "skill_dash", 0.07, -3.0)
	elif sdef.has("anim"):
		_play_anim(String(sdef["anim"]), true)
		_action_lock_timer = 0.36
		AudioManager.play_sfx(String(sdef.get("sfx", "skill_cast_crystal")), 0.08, -3.0)
	elif w_mode == "harpoon_bolt" or skill_id == "barbed_bolt" or String(sdef.get("aim_mode", "")) == "harpoon_bolt":
		_play_anim("ShootCrossbow", true)
		_action_lock_timer = 0.40
		AudioManager.play_sfx("arbalest_snap", 0.10, -2.5)
	elif w_mode == "harmonic_wave" or skill_id in ["quartz_lance", "resonance_nova", "hollow_bell"] or String(sdef.get("aim_mode", "cone")) == "line":
		_play_anim("CastStaff", true)
		_action_lock_timer = 0.44
		AudioManager.play_sfx("skill_cast_crystal", 0.08, -3.5)
	else:
		_play_anim("AttackCleave", true)
		_action_lock_timer = 0.48
		AudioManager.play_sfx("swing_heavy", 0.09, -4.5)
	if not guard.is_empty():
		_brace_timer = float(guard.get("seconds", 3.0)) + GameState.get_modifier("guard_seconds")
		_guard_damage_mult = float(guard.get("damage_taken_mult", 0.5))
		_brace_shield.visible = true
	if not dash.is_empty():
		dash_along(dir, float(dash.get("distance", 3.0)), float(dash.get("seconds", 0.18)))

	var active_rune := GameState.get_equipped_rune(skill_id)
	var col := (
		Color(String(active_rune["color_hex"]))
		if (not active_rune.is_empty() and active_rune.has("color_hex"))
		else (Color(String(wprof.get("color_hex", sdef.get("color_hex", "#f2a94b")))) if is_primary else GameState.get_skill_color(skill_id))
	)
	var aim_mode := String(sdef.get("aim_mode", "cone"))
	if (is_primary and w_mode == "harpoon_bolt") or skill_id == "barbed_bolt":
		aim_mode = "harpoon_bolt"
	elif is_primary and w_mode == "harmonic_wave":
		aim_mode = "line"
	var knock_force := float(sdef.get("knockback", 2.8))
	if is_primary:
		knock_force *= float(wprof.get("knockback_mult", 1.0))

	var cast := effects.begin_cast(skill_id, dir, col, energy_ratio, energy_cost)
	if sdef.has("effect"):
		effects.perform(cast, was_dragged)
		effects.finish_cast(cast)
	elif heavy:
		# Sync shockwave VFX, damage, hitstop, and screen shake to exact overhead hammer impact (0.24s)
		get_tree().create_timer(0.24, false).timeout.connect(func() -> void:
			if not is_instance_valid(self) or _is_dead or locked:
				return
			_execute_skill_impact(cast, sdef, aim_mode, range_m, knock_force, true)
		)
	else:
		_execute_skill_impact(cast, sdef, aim_mode, range_m, knock_force, false)
	return true


func _execute_skill_impact(
	cast: SkillEffects.Cast,
	sdef: Dictionary,
	aim_mode: String,
	range_m: float,
	knock_force: float,
	heavy: bool,
) -> void:
	var skill_id := cast.skill_id
	var dir := cast.dir
	var col := cast.color
	if skill_id == "volley_shot":
		# Surveyor Volley Shot: 3-bolt fanned emerald harpoon spread!
		for deg in [-14.0, 0.0, 14.0]:
			CombatVFX3D.spawn_harpoon_bolt(get_parent(), global_position, dir.rotated(Vector3.UP, deg_to_rad(deg)), range_m, col)
		BreakableProp3D.check_skill_impact(get_parent(), "line", global_position, dir, range_m, heavy)
	elif skill_id == "whirlwind_cleave":
		# Delver Whirlwind: twin sweeping 360° golden arcs!
		CombatVFX3D.spawn_cleave_arc(get_parent(), global_position, dir, range_m, col)
		CombatVFX3D.spawn_cleave_arc(get_parent(), global_position, -dir, range_m, col)
		CombatVFX3D.spawn_self_pulse(get_parent(), global_position, range_m, col)
		BreakableProp3D.check_skill_impact(get_parent(), "self", global_position, dir, range_m, heavy)
	else:
		CombatVFX3D.spawn_skill_vfx(get_parent(), aim_mode, global_position, dir, range_m, col, heavy)
	if heavy:
		if aim_mode == "cone":
			AudioManager.play_sfx("seismic_slam", 0.05, -0.5, 120)
		else:
			AudioManager.play_sfx("skill_cast_crystal", 0.06, -2.0, 120)

	var is_primary := skill_id == GameState.primary_skill_id
	var wprof: Dictionary = WeaponProfiles.get_active_profile() if is_primary else {}
	var arc_min := float(wprof.get("arc_dot", 0.42)) if is_primary else 0.42
	var w_en_gain := float(wprof.get("energy_on_hit", 0.0)) if is_primary else 0.0

	# A copy: a boss may call reinforcements while it is being hit.
	for enemy in _enemies.duplicate():
		if not is_instance_valid(enemy) or not enemy.has_method("is_alive") or not enemy.call("is_alive"):
			continue
		var delta_vec: Vector3 = enemy.global_position - global_position
		delta_vec.y = 0.0
		var dist := delta_vec.length()
		var hit := false
		if aim_mode == "self":
			hit = dist <= range_m + 0.8
		elif dist <= range_m + 0.9:
			var align := delta_vec.normalized().dot(dir) if dist > 0.05 else 1.0
			hit = align >= arc_min or dist < 1.5
		if hit:
			var knock := delta_vec.normalized() if dist > 0.05 else dir
			effects.strike(enemy, cast, {"heavy": heavy, "knock": knock * knock_force})
			if w_en_gain > 0.0:
				GameState.restore_energy(w_en_gain)

	var hits := cast.hits
	if hits > 0 or heavy:
		if hits > 0:
			AudioManager.play_sfx("hit_crit" if cast.crits > 0 else "hit_stone", 0.09, -1.5 if cast.crits > 0 else -2.5, 65)
		screen_shake_requested.emit(0.32 if heavy else (0.20 if cast.crits > 0 else 0.14))
		if heavy and hits > 0:
			hitstop_requested.emit(HITSTOP_HEAVY)
		elif cast.crits > 0:
			hitstop_requested.emit(HITSTOP_CRIT)
	var total_dmg := cast.damage
	effects.finish_cast(cast)

	var updated := GameState.get_skill_state(skill_id)
	var label := String(sdef.get("name", skill_id))
	var hit_txt := " · %d HIT (%.0f dmg)" % [hits, total_dmg] if hits > 0 else ""
	skill_cast_feedback.emit(
		"%s R%d (%d/%d XP)%s" % [label, int(updated["rank"]), int(updated["xp"]), int(updated["xp_needed"]), hit_txt],
		col
	)


func take_damage(amount: float) -> void:
	if _is_dead or locked or _invuln_timer > 0.0:
		return
	if effects.ward_hits > 0:
		effects.ward_hits -= 1
		_invuln_timer = HURT_GRACE
		AudioManager.play_sfx("hit_crit", 0.08, -4.0, 100)
		if effects.ward_hits == 0:
			effects.fire_reaction("ward_break")
		return
	var mult := _guard_damage_mult if _brace_timer > 0.0 else 1.0
	mult *= maxf(0.2, 1.0 + GameState.get_modifier("damage_taken_pct"))
	var dmg := amount * mult
	hurt.emit(global_position + Vector3(0.0, 2.0, 0.0), dmg)
	GameState.health = maxf(0.0, GameState.health - dmg)
	GameState.stats_changed.emit()
	_invuln_timer = HURT_GRACE
	AudioManager.play_sfx("player_hurt", 0.08, -2.5, 180)
	screen_shake_requested.emit(0.22)

	if GameState.health <= 0.0:
		_is_dead = true
		_play_anim("Death", true)
		skill_cast_feedback.emit("YOU FELL — All carried gear & pack lost! Returning to Camp...", Color(0.95, 0.35, 0.35))
		get_tree().create_timer(2.2, false).timeout.connect(func() -> void:
			if is_instance_valid(self) and _is_dead:
				died.emit()
		)
	else:
		if _action_lock_timer <= 0.0:
			_play_anim("Hit", true)
			_action_lock_timer = 0.22
		skill_cast_feedback.emit("Struck for %.0f" % dmg, Color(0.96, 0.46, 0.40))
		effects.fire_reaction("guarded_hit" if _brace_timer > 0.0 else "hurt")


func revive_at(pos: Vector3, facing: Vector3) -> void:
	_is_dead = false
	_brace_timer = 0.0
	_brace_shield.visible = false
	_invuln_timer = 0.5
	_action_lock_timer = 0.0
	place_at(pos, facing)
	_play_anim("Idle", true)


func _skill_range_m(sdef: Dictionary) -> float:
	# Convert JSON design range (~70..190) into clean 3D meters (2.6m..5.6m)
	return clampf(float(sdef.get("range", 96.0)) * 0.032, 2.5, 5.8) * SkillEffects.get_reach_mult(String(sdef.get("id", "")))


func _resolve_smart_direction(max_range: float) -> Vector3:
	var best_dir := facing_dir
	var best_dist := max_range * 1.9
	for enemy in _enemies:
		if not is_instance_valid(enemy) or not enemy.has_method("is_alive") or not enemy.call("is_alive"):
			continue
		var delta_vec := enemy.global_position - global_position
		delta_vec.y = 0.0
		var d := delta_vec.length()
		if d > 0.1 and d < best_dist:
			best_dist = d
			best_dir = delta_vec / d
	return best_dir


func _spawn_3d_vfx(aim_mode: String, dir: Vector3, range_m: float, col: Color) -> void:
	var mesh_inst := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col.r, col.g, col.b, 0.85)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.2
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	if aim_mode == "line":
		var box := BoxMesh.new()
		box.size = Vector3(0.45, 0.12, range_m)
		mesh_inst.mesh = box
		mesh_inst.position = global_position + dir * (range_m * 0.5) + Vector3(0.0, 0.25, 0.0)
		mesh_inst.rotation.y = atan2(dir.x, dir.z)
	else:
		var cyl := CylinderMesh.new()
		cyl.top_radius = range_m * 0.65
		cyl.bottom_radius = range_m * 0.85
		cyl.height = 0.14
		cyl.radial_segments = 24
		mesh_inst.mesh = cyl
		var offset := dir * (range_m * 0.42) if aim_mode != "self" else Vector3.ZERO
		mesh_inst.position = global_position + offset + Vector3(0.0, 0.16, 0.0)

	mesh_inst.material_override = mat
	get_parent().add_child(mesh_inst)

	# Brief bright spell light flash
	var flash := OmniLight3D.new()
	flash.light_color = col
	flash.light_energy = 5.0
	flash.omni_range = range_m * 1.8
	mesh_inst.add_child(flash)

	_active_vfx.append({
		"node": mesh_inst,
		"mat": mat,
		"light": flash,
		"age": 0.0,
		"duration": 0.34,
	})


func _update_vfx(delta: float) -> void:
	var i := _active_vfx.size() - 1
	while i >= 0:
		var fx := _active_vfx[i]
		fx["age"] = float(fx["age"]) + delta
		var t := clampf(float(fx["age"]) / float(fx["duration"]), 0.0, 1.0)
		var node: Node3D = fx["node"]
		var mat: StandardMaterial3D = fx["mat"]
		var light: OmniLight3D = fx["light"]
		if is_instance_valid(node):
			node.scale = Vector3(0.55 + 0.75 * t, 1.0, 0.55 + 0.75 * t)
			mat.albedo_color.a = (1.0 - t) * 0.78
			light.light_energy = (1.0 - t) * 5.0
		if t >= 1.0:
			if is_instance_valid(node):
				node.queue_free()
			_active_vfx.remove_at(i)
		i -= 1


func _rebuild_aim_mesh() -> void:
	_aim_imm.clear_surfaces()
	if not _is_aiming or _aim_skill_def.is_empty():
		return

	var col := Color(String(_aim_skill_def.get("color_hex", "#f2a94b")))
	var fill := Color(col.r, col.g, col.b, 0.34)
	var rng := _skill_range_m(_aim_skill_def)
	var mode := String(_aim_skill_def.get("aim_mode", "cone"))
	if _aim_skill_def.has("effect"):
		rng = float(_aim_skill_def["effect"].get("reach", rng)) * SkillEffects.get_reach_mult(_aim_skill_def["id"])
	var dir := _aim_dir_3d.normalized()

	_aim_imm.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_aim_imm.surface_set_color(fill)

	if mode == "self":
		var segs := 20
		for i in range(segs):
			var a0 := TAU * float(i) / float(segs)
			var a1 := TAU * float(i + 1) / float(segs)
			_aim_imm.surface_add_vertex(Vector3.ZERO)
			_aim_imm.surface_add_vertex(Vector3(cos(a0) * rng, 0.0, sin(a0) * rng))
			_aim_imm.surface_add_vertex(Vector3(cos(a1) * rng, 0.0, sin(a1) * rng))
	elif mode == "ground_point" and _aim_skill_def.has("effect"):
		var center := dir * rng * 0.8
		var radius := float(_aim_skill_def["effect"].get("radius", 2.0))
		for i in range(20):
			var a0 := TAU * float(i) / 20.0
			var a1 := TAU * float(i + 1) / 20.0
			_aim_imm.surface_add_vertex(center)
			_aim_imm.surface_add_vertex(center + Vector3(cos(a0), 0.0, sin(a0)) * radius)
			_aim_imm.surface_add_vertex(center + Vector3(cos(a1), 0.0, sin(a1)) * radius)
	elif mode == "line" or mode == "harpoon_bolt":
		var perp := Vector3(-dir.z, 0.0, dir.x) * 0.45
		var end_pt := dir * rng
		_aim_imm.surface_add_vertex(perp)
		_aim_imm.surface_add_vertex(-perp)
		_aim_imm.surface_add_vertex(end_pt - perp)
		_aim_imm.surface_add_vertex(perp)
		_aim_imm.surface_add_vertex(end_pt - perp)
		_aim_imm.surface_add_vertex(end_pt + perp)
	else:
		var base_yaw := atan2(dir.x, dir.z)
		var spread := 0.50
		var steps := 10
		for i in range(steps):
			var a0 := lerpf(base_yaw - spread, base_yaw + spread, float(i) / float(steps))
			var a1 := lerpf(base_yaw - spread, base_yaw + spread, float(i + 1) / float(steps))
			_aim_imm.surface_add_vertex(Vector3.ZERO)
			_aim_imm.surface_add_vertex(Vector3(sin(a0) * rng, 0.0, cos(a0) * rng))
			_aim_imm.surface_add_vertex(Vector3(sin(a1) * rng, 0.0, cos(a1) * rng))

	_aim_imm.surface_end()


func _find_animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for child in root.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null


func _configure_looping_anims() -> void:
	for anim_name in ["Idle", "Run"]:
		if _anim_player.has_animation(anim_name):
			_anim_player.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR


## Synthesizes a dedicated ranged ShootCrossbow animation directly on the Rigify skeleton
## using exact model-space basis solving so the right arm raises dead-straight forward,
## the crossbow sits horizontally aligned with the bolt trajectory, the left arm braces,
## and firing triggers a sharp upward muzzle recoil kick!
func _build_crossbow_animation(skel: Skeleton3D) -> void:
	if _anim_player == null or skel == null or not _anim_player.has_animation("Idle"):
		return
	var idle_anim := _anim_player.get_animation("Idle")
	var cb := idle_anim.duplicate(true) as Animation
	cb.length = 0.42
	cb.loop_mode = Animation.LOOP_NONE

	# Capture Idle's key-0 local rotations across the full skeleton so we know exact parent global orientations!
	var idle_quats: Dictionary = {}
	var track_by_bone: Dictionary = {}
	for ti in range(cb.get_track_count()):
		if cb.track_get_type(ti) != Animation.TYPE_ROTATION_3D:
			continue
		var tpath := String(cb.track_get_path(ti))
		var bname := tpath.get_slice(":", 1) if tpath.contains(":") else ""
		if not bname.is_empty() and cb.track_get_key_count(ti) > 0:
			idle_quats[bname] = cb.track_get_key_value(ti, 0) as Quaternion
			track_by_bone[bname] = ti

	# Helper: compute model-space Basis of any bone from a local-rotation dictionary
	var calc_global_basis := func(bname: String, overrides: Dictionary) -> Basis:
		var chain: Array[int] = []
		var bi := skel.find_bone(bname)
		while bi >= 0:
			chain.push_front(bi)
			bi = skel.get_bone_parent(bi)
		var b := Basis.IDENTITY
		for idx in chain:
			var nm := skel.get_bone_name(idx)
			var q: Quaternion
			if overrides.has(nm):
				q = overrides[nm] as Quaternion
			elif idle_quats.has(nm):
				q = idle_quats[nm] as Quaternion
			else:
				q = skel.get_bone_rest(idx).basis.get_rotation_quaternion()
			b = b * Basis(q)
		return b

	# Helper: build right-handed orthonormal Basis with Y along bone_dir (shoulder->elbow / elbow->wrist)
	var basis_from_y_up := func(y_dir: Vector3, up_hint: Vector3) -> Basis:
		var y := y_dir.normalized()
		var z := up_hint.cross(y).normalized()
		var x := y.cross(z).normalized()
		return Basis(x, y, z)

	# Helper: build exact hand.R Basis where +Z = crossbow muzzle dir, +X = crossbow UP, +Y = left/right prod!
	var hand_r_basis := func(muzzle_dir: Vector3, up_hint: Vector3) -> Basis:
		var z := muzzle_dir.normalized()
		var y := z.cross(up_hint).normalized()
		var x := y.cross(z).normalized()
		return Basis(x, y, z)

	# Compute exact Aim (t=0.00, 0.06) and Recoil (t=0.14) local quaternions in hierarchy order!
	var solve_pose := func(aim_muzzle: Vector3, arm_r_y: Vector3, fore_r_y: Vector3, arm_l_y: Vector3, fore_l_y: Vector3) -> Dictionary:
		var ov: Dictionary = {}
		var targets: Array = [
			["DEF-upper_arm.R", basis_from_y_up.call(arm_r_y, Vector3.UP)],
			["DEF-forearm.R", basis_from_y_up.call(fore_r_y, Vector3.UP)],
			["DEF-hand.R", hand_r_basis.call(aim_muzzle, Vector3.UP)],
			["DEF-upper_arm.L", basis_from_y_up.call(arm_l_y, Vector3.DOWN)],
			["DEF-forearm.L", basis_from_y_up.call(fore_l_y, Vector3.DOWN)],
		]
		for pair in targets:
			var bn: String = pair[0]
			var target_gb: Basis = pair[1]
			var bi := skel.find_bone(bn)
			if bi < 0:
				continue
			var pi := skel.get_bone_parent(bi)
			var parent_gb: Basis = calc_global_basis.call(skel.get_bone_name(pi), ov) if pi >= 0 else Basis.IDENTITY
			ov[bn] = (parent_gb.inverse() * target_gb).orthonormalized().get_rotation_quaternion()
		return ov

	var pose_aim: Dictionary = solve_pose.call(
		Vector3(0.0, 0.04, 1.0),    # crossbow muzzle aimed dead straight forward!
		Vector3(0.08, -0.06, 0.99), # right upper arm raised cleanly forward
		Vector3(0.06, 0.06, 0.99),  # right forearm extended level forward
		Vector3(-0.34, -0.14, 0.93),# left upper arm reaching inward toward stock
		Vector3(-0.54, 0.10, 0.83)  # left forearm bracing crossbow forend
	)
	var pose_recoil: Dictionary = solve_pose.call(
		Vector3(0.0, 0.34, 0.94),   # crisp upward crossbow muzzle kick!
		Vector3(0.06, 0.18, 0.98),  # right arm kicks up
		Vector3(0.04, 0.32, 0.95),  # right forearm kicks up
		Vector3(-0.30, 0.02, 0.95), # left arm absorbs kick
		Vector3(-0.48, 0.24, 0.84)
	)

	for bn: String in pose_aim:
		if not track_by_bone.has(bn):
			continue
		var ti: int = track_by_bone[bn]
		while cb.track_get_key_count(ti) > 0:
			cb.track_remove_key(ti, 0)
		var q_aim: Quaternion = pose_aim[bn]
		var q_rec: Quaternion = pose_recoil[bn]
		var q_end: Quaternion = idle_quats.get(bn, q_aim)
		cb.rotation_track_insert_key(ti, 0.00, q_aim)
		cb.rotation_track_insert_key(ti, 0.10, q_aim)
		cb.rotation_track_insert_key(ti, 0.20, q_rec)
		cb.rotation_track_insert_key(ti, 0.42, q_end)

	var lib := _anim_player.get_animation_library("")
	if lib != null:
		lib.add_animation("ShootCrossbow", cb)


## Synthesizes a dedicated CastStaff harmonic-channeling thrust animation for Resonant
## tuning staves & quartz lances: raises the glowing tuning fork forward toward the target
## while the off-hand channels resonance, then kicks smoothly on release!
func _build_staff_animation(skel: Skeleton3D) -> void:
	if _anim_player == null or skel == null or not _anim_player.has_animation("Idle"):
		return
	var idle_anim := _anim_player.get_animation("Idle")
	var st := idle_anim.duplicate(true) as Animation
	st.length = 0.42
	st.loop_mode = Animation.LOOP_NONE

	var idle_quats: Dictionary = {}
	var track_by_bone: Dictionary = {}
	for ti in range(st.get_track_count()):
		if st.track_get_type(ti) != Animation.TYPE_ROTATION_3D:
			continue
		var tpath := String(st.track_get_path(ti))
		var bname := tpath.get_slice(":", 1) if tpath.contains(":") else ""
		if not bname.is_empty() and st.track_get_key_count(ti) > 0:
			idle_quats[bname] = st.track_get_key_value(ti, 0) as Quaternion
			track_by_bone[bname] = ti

	var calc_global_basis := func(bname: String, overrides: Dictionary) -> Basis:
		var chain: Array[int] = []
		var bi := skel.find_bone(bname)
		while bi >= 0:
			chain.push_front(bi)
			bi = skel.get_bone_parent(bi)
		var b := Basis.IDENTITY
		for idx in chain:
			var nm := skel.get_bone_name(idx)
			var q: Quaternion
			if overrides.has(nm):
				q = overrides[nm] as Quaternion
			elif idle_quats.has(nm):
				q = idle_quats[nm] as Quaternion
			else:
				q = skel.get_bone_rest(idx).basis.get_rotation_quaternion()
			b = b * Basis(q)
		return b

	var basis_from_y_up := func(y_dir: Vector3, up_hint: Vector3) -> Basis:
		var y := y_dir.normalized()
		var z := up_hint.cross(y).normalized()
		var x := y.cross(z).normalized()
		return Basis(x, y, z)

	var hand_r_basis := func(tip_dir: Vector3, up_hint: Vector3) -> Basis:
		var z := tip_dir.normalized()
		var y := z.cross(up_hint).normalized()
		var x := y.cross(z).normalized()
		return Basis(x, y, z)

	var solve_pose := func(tip_dir: Vector3, arm_r_y: Vector3, fore_r_y: Vector3, arm_l_y: Vector3, fore_l_y: Vector3) -> Dictionary:
		var ov: Dictionary = {}
		var targets: Array = [
			["DEF-upper_arm.R", basis_from_y_up.call(arm_r_y, Vector3.UP)],
			["DEF-forearm.R", basis_from_y_up.call(fore_r_y, Vector3.UP)],
			["DEF-hand.R", hand_r_basis.call(tip_dir, Vector3.UP)],
			["DEF-upper_arm.L", basis_from_y_up.call(arm_l_y, Vector3.DOWN)],
			["DEF-forearm.L", basis_from_y_up.call(fore_l_y, Vector3.DOWN)],
		]
		for pair in targets:
			var bn: String = pair[0]
			var target_gb: Basis = pair[1]
			var bi := skel.find_bone(bn)
			if bi < 0:
				continue
			var pi := skel.get_bone_parent(bi)
			var parent_gb: Basis = calc_global_basis.call(skel.get_bone_name(pi), ov) if pi >= 0 else Basis.IDENTITY
			ov[bn] = (parent_gb.inverse() * target_gb).orthonormalized().get_rotation_quaternion()
		return ov

	# Windup: stave drawn high & slightly back as crystal charges
	var pose_charge: Dictionary = solve_pose.call(
		Vector3(-0.08, 0.52, 0.85),  # tuning fork angled high forward-up
		Vector3(-0.32, 0.25, 0.91),  # right arm raised high
		Vector3(-0.18, 0.48, 0.86),  # right forearm poised
		Vector3(0.24, -0.35, 0.90),  # left hand poised at chest
		Vector3(-0.18, 0.15, 0.97)
	)
	# Thrust Release: right arm drives stave forward aiming glowing crystal straight at target!
	var pose_thrust: Dictionary = solve_pose.call(
		Vector3(0.0, 0.12, 0.99),    # stave tuning fork aimed straight at target!
		Vector3(0.06, 0.14, 0.98),   # right arm extended straight forward
		Vector3(0.04, 0.16, 0.98),   # right forearm driven straight forward
		Vector3(0.46, 0.08, 0.88),   # left arm sweeps open in harmonic channeling gesture!
		Vector3(0.54, 0.22, 0.81)
	)

	for bn: String in pose_charge:
		if not track_by_bone.has(bn):
			continue
		var ti: int = track_by_bone[bn]
		while st.track_get_key_count(ti) > 0:
			st.track_remove_key(ti, 0)
		var q_chg: Quaternion = pose_charge[bn]
		var q_thr: Quaternion = pose_thrust[bn]
		var q_end: Quaternion = idle_quats.get(bn, q_thr)
		st.rotation_track_insert_key(ti, 0.00, q_chg)
		st.rotation_track_insert_key(ti, 0.08, q_thr)
		st.rotation_track_insert_key(ti, 0.22, q_thr)
		st.rotation_track_insert_key(ti, 0.42, q_end)

	var lib := _anim_player.get_animation_library("")
	if lib != null:
		lib.add_animation("CastStaff", st)


func _play_anim(anim_name: String, force: bool = false) -> void:
	if _anim_player == null or not _anim_player.has_animation(anim_name):
		return
	if not force and _current_anim == anim_name and _anim_player.is_playing():
		return
	_current_anim = anim_name
	var speed := 1.0
	match anim_name:
		"AttackCleave":
			speed = 2.4
		"ShootCrossbow":
			speed = 1.05
		"CastStaff":
			speed = 1.15
		"CastSlam":
			speed = 1.45
		"Run":
			speed = 1.25
		"Hit":
			speed = 1.3
	_anim_player.play(anim_name, 0.06 if anim_name in ["ShootCrossbow", "CastStaff"] else 0.12, speed)


# --- Live 3D Equipment Visuals (Weapons, Helms, Chests, Gloves & Boots) ---------------

func _exit_tree() -> void:
	if is_instance_valid(_equip_kit):
		_equip_kit.free()
	if is_instance_valid(_parts_kit):
		_parts_kit.free()


func _on_game_state_changed() -> void:
	if _loaded_class_id != GameState.active_class_id:
		_load_class_model(GameState.active_class_id)
		_sync_equipment_visuals()


func _load_class_model(class_id: String) -> void:
	var cid := class_id if class_id in ["delver", "surveyor", "resonant"] else "delver"
	var model_path := "res://assets/models/%s.glb" % cid
	if not ResourceLoader.exists(model_path):
		model_path = "res://assets/models/delver.glb"
	if is_instance_valid(_hero_inst):
		_hero_inst.queue_free()
		_hero_inst = null
	_bone_sockets.clear()
	_equip_instances.clear()
	_default_weapon_mesh = null
	_anim_player = null
	_current_anim = ""
	_loaded_class_id = cid

	var scene: PackedScene = load(model_path)
	if scene == null:
		return
	var inst := scene.instantiate() as Node3D
	_hero_inst = inst
	_model_root.add_child(inst)
	_anim_player = _find_animation_player(inst)
	if _anim_player != null:
		_configure_looping_anims()
		var skel := _find_skeleton(inst)
		_build_crossbow_animation(skel)
		_build_staff_animation(skel)
		_play_anim("Idle")
	_setup_equipment_sockets(inst)


func _setup_equipment_sockets(delver_inst: Node) -> void:
	_default_weapon_mesh = delver_inst.find_child("MonolithPickHammer", true, false) as Node3D
	var skel := _find_skeleton(delver_inst)
	if skel == null:
		return

	for bone_name in ["DEF-hand.R", "DEF-head", "DEF-spine.003", "DEF-forearm.L", "DEF-forearm.R", "DEF-shin.L", "DEF-shin.R"]:
		if skel.find_bone(bone_name) >= 0:
			var att := BoneAttachment3D.new()
			att.name = "Socket_" + bone_name
			att.bone_name = bone_name
			skel.add_child(att)
			_bone_sockets[bone_name] = att


func _sync_equipment_visuals() -> void:
	if _loaded_class_id != GameState.active_class_id:
		_load_class_model(GameState.active_class_id)
	if _equip_kit == null or _bone_sockets.is_empty():
		return
	for key: String in _equip_instances:
		var old_n: Node = _equip_instances[key]
		if is_instance_valid(old_n):
			old_n.queue_free()
	_equip_instances.clear()

	var eq: Dictionary = GameState.inventory.equipped
	# 1. Procedural 3D Weapon (assembled from shafts, guards, heads, pommels & elemental affix crests!)
	var w_item: Dictionary = eq.get("weapon", {})
	if _default_weapon_mesh != null:
		_default_weapon_mesh.visible = false
	if not w_item.is_empty():
		var wn := _attach_procedural_item(w_item, "DEF-hand.R", Vector3(0.0, 0.04, 0.0))
		if wn != null:
			_equip_instances["weapon"] = wn

	# 2. Procedural 3D Helm (aligned to exact cranium center above DEF-head — zero forehead clipping!)
	var h_item: Dictionary = eq.get("helm", {})
	if not h_item.is_empty():
		var hn := _attach_procedural_item(h_item, "DEF-head", Vector3(0.0, 0.034, 0.044))
		if hn != null:
			hn.scale = Vector3(1.10, 1.10, 1.10)
			_equip_instances["helm"] = hn

	# 3. Procedural 3D Chest Armor (tailored anatomical cuirass + layered pauldrons)
	var c_item: Dictionary = eq.get("chest", {})
	if not c_item.is_empty():
		var cn := _attach_procedural_item(c_item, "DEF-spine.003", Vector3(0.0, 0.045, 0.015))
		if cn != null:
			_equip_instances["chest"] = cn

	# 4. Gloves (fitted snugly onto both forearms)
	var g_item: Dictionary = eq.get("gloves", {})
	if not g_item.is_empty():
		var gl := _attach_procedural_item(g_item, "DEF-forearm.L", Vector3(-0.024, 0.02, -0.020))
		var gr := _attach_procedural_item(g_item, "DEF-forearm.R", Vector3(0.024, 0.02, -0.020))
		if gl != null:
			_equip_instances["glove_l"] = gl
		if gr != null:
			_equip_instances["glove_r"] = gr

	# 5. Boots (fitted to exact shin mesh center relative to DEF-shin.L/R — zero floating buckets!)
	var b_item: Dictionary = eq.get("boots", {})
	if not b_item.is_empty():
		var bl := _attach_procedural_item(b_item, "DEF-shin.L", Vector3(0.105, -0.01, 0.078))
		var br := _attach_procedural_item(b_item, "DEF-shin.R", Vector3(-0.105, -0.01, 0.078))
		if bl != null:
			_equip_instances["boot_l"] = bl
		if br != null:
			_equip_instances["boot_r"] = br


func _attach_procedural_item(item: Dictionary, bone_name: String, local_offset: Vector3) -> Node3D:
	if not _bone_sockets.has(bone_name):
		return null
	var built := ProceduralGear3D.build_item_node(item, _equip_kit, _parts_kit)
	if built == null:
		return null
	built.position = local_offset
	built.rotation = Vector3.ZERO
	(_bone_sockets[bone_name] as Node3D).add_child(built)
	return built


func _find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root as Skeleton3D
	for child in root.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null
