extends Node3D
class_name TownNpc3D
## Living 3D Town & Camp NPC with gentle breathing sway, forge/staff work rhythm,
## and subtle look-toward-player awareness when the Delver walks nearby.

var _model: Node3D
var _base_yaw: float = 0.0
var _time: float = 0.0
var _phase: float = 0.0
var _work_style: String = "idle"
var _player: Node3D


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


func _process(delta: float) -> void:
	_time += delta
	if _model == null:
		return

	# Subtle organic breathing & working motion
	var breath := sin(_time * 2.1 + _phase)
	_model.scale = Vector3(1.0 + breath * 0.012, 1.0 + breath * 0.018, 1.0 + breath * 0.012)
	if _work_style == "smith":
		# Rhythmic forge hammering tilt!
		var strike := maxf(0.0, sin(_time * 3.8 + _phase))
		_model.rotation.x = strike * strike * 0.12
	elif _work_style == "archivist":
		# Gentle contemplative sway
		_model.rotation.z = sin(_time * 1.3 + _phase) * 0.035

	# Smoothly turn slightly toward the Delver when they walk up to chat!
	if _player == null or not is_instance_valid(_player):
		var tree := get_tree()
		if tree != null and tree.current_scene != null:
			_player = tree.current_scene.find_child("Player3D", true, false) as Node3D
	var target_yaw := _base_yaw
	if _player != null and is_instance_valid(_player):
		var d := _player.global_position - global_position
		d.y = 0.0
		if d.length() < 6.0 and d.length() > 0.35:
			var to_p := atan2(d.x, d.z)
			var diff := wrapf(to_p - _base_yaw, -PI, PI)
			target_yaw = _base_yaw + clampf(diff, -0.75, 0.75)
	rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, delta * 3.5))
