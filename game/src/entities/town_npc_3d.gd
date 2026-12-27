extends Node3D
class_name TownNpc3D
## Living 3D Town & Camp NPC driven by real skeletal Rigify animations:
##   - "Idle"  : natural breathing, subtle head look-around & role-specific posture
##   - "Walk"  : full bipedal leg stride, knee bend, hip shift & natural arm swing synced to ground speed
##   - "Smith" : weighty overhead blacksmith hammer wind-up, anvil strike impact + forge spark bursts!

const NPC_MODELS_DIR := "res://assets/models/npcs/"
static var _npc_scene_cache: Dictionary = {}

var _model: Node3D
var _anim: AnimationPlayer
var _current_anim: String = ""
var _base_yaw: float = 0.0
var _time: float = 0.0
var _phase: float = 0.0
var _work_style: String = "idle"
var _player: Node3D

# Optional gentle town-street stroll waypoints
var _waypoints: Array[Vector3] = []
var _wp_idx: int = 0
var _walk_speed: float = 1.45
var _pause_timer: float = 0.0

# Forge anvil spark burst & 3D ringing strike audio synced to Sera's hammer impact!
var _strike_sparks: GPUParticles3D
var _strike_sfx: AudioStreamPlayer3D
var _prev_smith_pos: float = -1.0


static func instantiate_npc_model(npc_name: String, fallback_kit: Node3D = null) -> Node3D:
	var path := NPC_MODELS_DIR + npc_name + ".glb"
	if ResourceLoader.exists(path):
		var scene: PackedScene = _npc_scene_cache.get(path, null) as PackedScene
		if scene == null:
			scene = load(path) as PackedScene
			if scene != null:
				_npc_scene_cache[path] = scene
		if scene != null:
			return scene.instantiate() as Node3D
	if fallback_kit != null:
		var src := fallback_kit.find_child(npc_name, true, false) as Node3D
		if src != null:
			return src.duplicate() as Node3D
	return null


func setup(npc_mesh: Node3D, base_yaw_deg: float, work_style: String = "idle", phase: float = 0.0) -> void:
	_base_yaw = deg_to_rad(base_yaw_deg)
	rotation.y = _base_yaw
	_work_style = work_style
	_phase = phase
	if npc_mesh != null:
		_model = npc_mesh
		_model.position = Vector3.ZERO
		_model.rotation = Vector3.ZERO
		add_child(_model)
		_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if _anim != null:
			for anim_name: String in _anim.get_animation_list():
				var clip := _anim.get_animation(anim_name)
				if clip != null:
					clip.loop_mode = Animation.LOOP_LINEAR
			var initial_clip := "Smith" if (_work_style == "smith" and _anim.has_animation("Smith")) else "Idle"
			if _anim.has_animation(initial_clip):
				_play_anim(initial_clip, 0.92 if initial_clip == "Smith" else 0.90, 0.0)
				_anim.advance(fmod(absf(_phase) * 0.73, 1.25))
		if _work_style == "smith":
			_build_strike_sparks()
			_build_strike_sfx()


func set_patrol_points(points: Array[Vector3], speed: float = 1.45) -> void:
	_waypoints = points
	_walk_speed = speed
	_wp_idx = 0
	# Short initial pause so strolling townsfolk are actively walking right away!
	_pause_timer = fmod(absf(_phase) * 0.85, 1.1)


func set_anim_for_inspect(anim_name: String, seek_sec: float = 0.0) -> void:
	if _anim != null and _anim.has_animation(anim_name):
		_anim.play(anim_name, 0.0, 0.0)
		_anim.seek(seek_sec, true)
		_current_anim = anim_name


func _play_anim(anim_name: String, speed_scale: float = 1.0, blend: float = 0.22) -> void:
	if _anim == null or not _anim.has_animation(anim_name):
		return
	if _current_anim != anim_name:
		_anim.play(anim_name, blend, speed_scale)
		_current_anim = anim_name
	else:
		_anim.speed_scale = speed_scale


func _build_strike_sparks() -> void:
	_strike_sparks = GPUParticles3D.new()
	_strike_sparks.amount = 18
	_strike_sparks.lifetime = 0.42
	_strike_sparks.one_shot = true
	_strike_sparks.explosiveness = 0.92
	_strike_sparks.emitting = false
	_strike_sparks.position = Vector3(0.0, 1.12, 0.78)

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pmat.emission_sphere_radius = 0.08
	pmat.direction = Vector3(0.0, 1.0, 0.25)
	pmat.spread = 68.0
	pmat.initial_velocity_min = 1.6
	pmat.initial_velocity_max = 3.8
	pmat.gravity = Vector3(0.0, -7.8, 0.0)
	pmat.scale_min = 0.035
	pmat.scale_max = 0.075
	pmat.color = Color(1.0, 0.68, 0.20, 1.0)
	_strike_sparks.process_material = pmat

	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.04, 0.04, 0.04)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.82, 0.34)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.56, 0.14)
	mat.emission_energy_multiplier = 4.2
	mesh.material = mat
	_strike_sparks.draw_pass_1 = mesh
	add_child(_strike_sparks)


func _build_strike_sfx() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--visual-inspect="):
			return
	var wav_path := "res://assets/audio/anvil_strike.wav"
	if not ResourceLoader.exists(wav_path):
		return
	_strike_sfx = AudioStreamPlayer3D.new()
	_strike_sfx.name = "AnvilStrikeSFX"
	_strike_sfx.stream = load(wav_path) as AudioStream
	_strike_sfx.position = Vector3(0.0, 1.12, 0.78)
	_strike_sfx.unit_size = 4.6
	_strike_sfx.max_distance = 22.0
	_strike_sfx.volume_db = -3.0
	_strike_sfx.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	add_child(_strike_sfx)


func _process(delta: float) -> void:
	_time += delta
	if _model == null:
		return

	if _player == null or not is_instance_valid(_player):
		var tree := get_tree()
		if tree != null and tree.current_scene != null:
			_player = tree.current_scene.find_child("Player3D", true, false) as Node3D

	var player_near := false
	var player_very_close := false
	var player_yaw := _base_yaw
	if _player != null and is_instance_valid(_player):
		var dp := _player.global_position - global_position
		dp.y = 0.0
		var dlen := dp.length()
		if dlen < 4.8 and dlen > 0.35:
			player_near = true
			player_yaw = atan2(dp.x, dp.z)
		if dlen < 2.1 and dlen > 0.35:
			player_very_close = true

	var is_walking := false
	var target_yaw := _base_yaw

	if not _waypoints.is_empty():
		if player_near:
			# Politely pause & turn to face the player when they walk up!
			target_yaw = player_yaw
		elif _pause_timer > 0.0:
			_pause_timer -= delta
			target_yaw = rotation.y
		else:
			var goal: Vector3 = _waypoints[_wp_idx]
			var to_goal := goal - position
			to_goal.y = 0.0
			var dist := to_goal.length()
			if dist < 0.35:
				_wp_idx = (_wp_idx + 1) % _waypoints.size()
				_pause_timer = 1.8 + fmod(absf(sin(_time + _phase)) * 2.4, 2.6)
			else:
				var dir := to_goal / dist
				position += dir * minf(dist, _walk_speed * delta)
				target_yaw = atan2(dir.x, dir.z)
				is_walking = true
	else:
		# Keep smiths facing their anvil while hammering unless the player walks right up to chat!
		if _work_style == "smith":
			if player_very_close:
				var diff := wrapf(player_yaw - _base_yaw, -PI, PI)
				target_yaw = _base_yaw + clampf(diff, -0.75, 0.75)
		elif player_near:
			var diff := wrapf(player_yaw - _base_yaw, -PI, PI)
			target_yaw = _base_yaw + clampf(diff, -0.85, 0.85)

	if _anim != null:
		# Real skeletal animation — zero bouncy fake hopping!
		_model.position = Vector3.ZERO
		_model.rotation = Vector3.ZERO
		_model.scale = Vector3.ONE
		if is_walking and _anim.has_animation("Walk"):
			# 24f @ 24fps = 1.00s cycle covering ~1.04m -> exact 1:1 foot-locked stride speed!
			var walk_rate := clampf(_walk_speed / 1.04, 0.92, 1.50)
			_play_anim("Walk", walk_rate, 0.20)
		elif _work_style == "smith" and not player_very_close and _anim.has_animation("Smith"):
			_play_anim("Smith", 0.96, 0.24)
			# Sync forge spark bursts & ringing anvil clang with heavy hammer blow (~0.54s) & shaping tap (~1.04s)!
			var cur_pos := _anim.current_animation_position
			if _prev_smith_pos >= 0.0:
				var crossed_main := (_prev_smith_pos < 0.54 and cur_pos >= 0.54)
				var crossed_tap := (_prev_smith_pos < 1.04 and cur_pos >= 1.04)
				if crossed_main or crossed_tap:
					if _strike_sparks != null:
						_strike_sparks.restart()
						_strike_sparks.emitting = true
					if _strike_sfx != null:
						_strike_sfx.volume_db = -2.5 if crossed_main else -7.5
						_strike_sfx.pitch_scale = randf_range(0.94, 1.03) if crossed_main else randf_range(1.04, 1.12)
						_strike_sfx.play()
			_prev_smith_pos = cur_pos
		else:
			_prev_smith_pos = -1.0
			_play_anim("Idle", 0.86 + fmod(absf(_phase) * 0.13, 0.24), 0.24)
	else:
		# Legacy static-mesh fallback
		var breath := sin(_time * 2.1 + _phase)
		_model.scale = Vector3(1.0 + breath * 0.012, 1.0 + breath * 0.018, 1.0 + breath * 0.012)
		if is_walking:
			_model.position.y = absf(sin(_time * 6.4 + _phase)) * 0.075
			_model.rotation.z = sin(_time * 6.4 + _phase) * 0.045
			_model.rotation.x = 0.04
		else:
			_model.position.y = lerpf(_model.position.y, 0.0, minf(1.0, delta * 8.0))
			_model.rotation.x = lerpf(_model.rotation.x, 0.0, minf(1.0, delta * 6.0))
			_model.rotation.z = lerpf(_model.rotation.z, 0.0, minf(1.0, delta * 6.0))

	rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, delta * 4.2))
