extends Node3D
class_name TownNpc3D
## Living 3D Town & Camp NPC with gentle breathing sway, forge/staff work rhythm,
## optional leisurely street strolling between waypoints, and look-toward-player awareness.

var _model: Node3D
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


func set_patrol_points(points: Array[Vector3], speed: float = 1.45) -> void:
	_waypoints = points
	_walk_speed = speed
	_wp_idx = 0
	_pause_timer = 1.2 + fmod(absf(_phase) * 1.7, 2.5)


func _process(delta: float) -> void:
	_time += delta
	if _model == null:
		return

	if _player == null or not is_instance_valid(_player):
		var tree := get_tree()
		if tree != null and tree.current_scene != null:
			_player = tree.current_scene.find_child("Player3D", true, false) as Node3D

	var player_near := false
	var player_yaw := _base_yaw
	if _player != null and is_instance_valid(_player):
		var dp := _player.global_position - global_position
		dp.y = 0.0
		if dp.length() < 5.5 and dp.length() > 0.35:
			player_near = true
			player_yaw = atan2(dp.x, dp.z)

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
				_pause_timer = 2.4 + fmod(absf(sin(_time + _phase)) * 3.0, 3.2)
			else:
				var dir := to_goal / dist
				position += dir * minf(dist, _walk_speed * delta)
				target_yaw = atan2(dir.x, dir.z)
				is_walking = true
	else:
		if player_near:
			var diff := wrapf(player_yaw - _base_yaw, -PI, PI)
			target_yaw = _base_yaw + clampf(diff, -0.85, 0.85)

	# Organic breathing, rhythmic work, or gentle walking bob!
	var breath := sin(_time * 2.1 + _phase)
	_model.scale = Vector3(1.0 + breath * 0.012, 1.0 + breath * 0.018, 1.0 + breath * 0.012)
	if is_walking:
		_model.position.y = absf(sin(_time * 6.4 + _phase)) * 0.075
		_model.rotation.z = sin(_time * 6.4 + _phase) * 0.045
		_model.rotation.x = 0.04
	else:
		_model.position.y = lerpf(_model.position.y, 0.0, minf(1.0, delta * 8.0))
		if _work_style == "smith":
			var strike := maxf(0.0, sin(_time * 3.8 + _phase))
			_model.rotation.x = strike * strike * 0.12
			_model.rotation.z = 0.0
		elif _work_style == "archivist":
			_model.rotation.x = 0.0
			_model.rotation.z = sin(_time * 1.3 + _phase) * 0.035
		else:
			_model.rotation.x = lerpf(_model.rotation.x, 0.0, minf(1.0, delta * 6.0))
			_model.rotation.z = lerpf(_model.rotation.z, 0.0, minf(1.0, delta * 6.0))

	rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, delta * 4.0))
