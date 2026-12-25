extends Node3D
class_name HDPuppet3D
## Articulated HD 2.5D-in-3D normal-mapped, shadow-casting character puppet.
## Renders crisp high-res painted character parts (torso, arms, legs, weapon, lantern)
## with real 3D PBR lighting, normal maps, HDR emission bloom, and smooth procedural
## Diablo-style combat stances & attack swings inside a real-time 3D world.

var _body_root: Node3D
var _torso_pivot: Node3D
var _arm_l_pivot: Node3D
var _arm_r_pivot: Node3D
var _leg_l_pivot: Node3D
var _leg_r_pivot: Node3D
var _weapon_pivot: Node3D
var _lantern_pivot: Node3D
var _mesh_nodes: Array[MeshInstance3D] = []

var _height_m: float = 2.05
var _is_husk: bool = false
var _facing_sign: float = 1.0
var _anim_state: String = "Idle"
var _anim_time: float = 0.0
var _action_duration: float = 0.4
var _flash_timer: float = 0.0


func build_delver(height_m: float = 2.15) -> void:
	_height_m = height_m
	_is_husk = false
	_build_common("delver_hd", false, 0.36, 0.42, 0.24, 0.36, 0.64, 0.62)

	# Attach the actual HD engraved Monolith Pick-Hammer to the right hand!
	_weapon_pivot = Node3D.new()
	_weapon_pivot.position = Vector3(0.56, -0.58, 0.03)
	_arm_r_pivot.add_child(_weapon_pivot)

	var weap_mesh := _make_part_quad(
		"res://assets/hd_sprites/pickhammer_hd.png",
		"res://assets/hd_sprites/pickhammer_hd_normal.png",
		"",
		1.55,
		1.55,
		0.40,
		0.45
	)
	# Hold weapon near lower haft so the stone hammer head swings in a big arc
	weap_mesh.position = Vector3(0.0, 0.42, 0.0)
	_weapon_pivot.add_child(weap_mesh)

	# Attach glowing wrought-iron Amber Hip Lantern to the Delver's belt!
	_lantern_pivot = Node3D.new()
	_lantern_pivot.position = Vector3(-0.34, -0.34, 0.04)
	_torso_pivot.add_child(_lantern_pivot)

	var lantern_mesh := _make_part_quad(
		"res://assets/hd_sprites/lantern_hd.png",
		"",
		"res://assets/hd_sprites/lantern_hd_emission.png",
		0.46,
		0.46,
		0.35,
		0.35,
		4.8
	)
	lantern_mesh.position = Vector3(0.0, -0.18, 0.0)
	_lantern_pivot.add_child(lantern_mesh)


func build_husk(height_m: float = 2.28) -> void:
	_height_m = height_m
	_is_husk = true
	_build_common("calcified_husk_hd", true, 0.08, 0.78, 0.25, 0.38, 0.62, 0.55)


func _build_common(
	stem: String,
	has_emission: bool,
	metallic: float,
	roughness: float,
	sh_v: float,
	sh_ul: float,
	sh_ur: float,
	hip_v: float
) -> void:
	# Always face the 45-degree isometric camera cleanly with slight heroic tilt
	rotation_degrees = Vector3(-11.0, 45.0, 0.0)

	# Soft dark contact shadow right under boots so character feels planted on stone
	var shadow_disc := MeshInstance3D.new()
	var sq := QuadMesh.new()
	sq.size = Vector2(1.25, 1.25)
	shadow_disc.mesh = sq
	shadow_disc.rotation_degrees = Vector3(-90.0 + 11.0, 0.0, 0.0)
	shadow_disc.position = Vector3(0.0, 0.04, 0.0)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.albedo_color = Color(0.02, 0.03, 0.05, 0.52)
	smat.albedo_texture = load("res://assets/sprites/light_radial.png")
	shadow_disc.material_override = smat
	shadow_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow_disc)

	_body_root = Node3D.new()
	add_child(_body_root)

	var s := _height_m
	var base_dir := "res://assets/hd_sprites/parts/"
	var em_energy := 4.4 if has_emission else 0.0

	# Helper to create a part quad pivoted cleanly at UV (pivot_u, pivot_v)
	var make_pivoted := func(part: String, pu: float, pv: float, z_off: float, parent_node: Node3D) -> Node3D:
		var pivot := Node3D.new()
		# Convert normalized top-left UV (pu, pv) to local meters relative to feet (0.5, 1.0)
		var px := (pu - 0.5) * s
		var py := (1.0 - pv) * s
		pivot.position = Vector3(px, py, z_off)
		parent_node.add_child(pivot)

		var em_path := ("%s%s_%s_emission.png" % [base_dir, stem, part]) if has_emission else ""
		var q := _make_part_quad(
			"%s%s_%s.png" % [base_dir, stem, part],
			"%s%s_%s_normal.png" % [base_dir, stem, part],
			em_path,
			s,
			s,
			metallic,
			roughness,
			em_energy
		)
		# Offset quad center (0.5, 0.5) relative to the pivot point!
		q.position = Vector3((0.5 - pu) * s, (pv - 0.5) * s, 0.0)
		pivot.add_child(q)
		return pivot

	# Layer order: back leg, front leg, back arm, torso, front arm (clean zero-Z-fight!)
	_leg_l_pivot = make_pivoted.call("leg_l", 0.42, hip_v, -0.02, _body_root)
	_leg_r_pivot = make_pivoted.call("leg_r", 0.58, hip_v, -0.01, _body_root)

	# Torso pivots at waist/hips so breathing, leaning, and smashing feel grounded
	_torso_pivot = make_pivoted.call("torso", 0.50, hip_v, 0.0, _body_root)

	# Arms parented to torso so they move with upper-body lean and swings!
	var add_arm := func(part: String, pu: float, pv: float, z_off: float) -> Node3D:
		var pivot := Node3D.new()
		pivot.position = Vector3((pu - 0.50) * s, (hip_v - pv) * s, z_off)
		_torso_pivot.add_child(pivot)
		var em_path := ("%s%s_%s_emission.png" % [base_dir, stem, part]) if has_emission else ""
		var q := _make_part_quad(
			"%s%s_%s.png" % [base_dir, stem, part],
			"%s%s_%s_normal.png" % [base_dir, stem, part],
			em_path,
			s,
			s,
			metallic,
			roughness,
			em_energy
		)
		q.position = Vector3((0.5 - pu) * s, (pv - 0.5) * s, 0.0)
		pivot.add_child(q)
		return pivot

	_arm_l_pivot = add_arm.call("arm_l", sh_ul, sh_v, -0.025)
	_arm_r_pivot = add_arm.call("arm_r", sh_ur, sh_v, 0.035)


func _make_part_quad(
	diff_path: String,
	norm_path: String,
	em_path: String,
	w: float,
	h: float,
	metallic: float,
	roughness: float,
	em_energy: float = 0.0
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(w, h)
	mi.mesh = quad

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(diff_path)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.34
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.metallic = metallic
	mat.roughness = roughness
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	if not norm_path.is_empty():
		mat.normal_enabled = true
		mat.normal_texture = load(norm_path)
		mat.normal_scale = 1.15

	if not em_path.is_empty() and em_energy > 0.0:
		mat.emission_enabled = true
		mat.emission_texture = load(em_path)
		mat.emission = Color(1.0, 1.0, 1.0)
		mat.emission_energy_multiplier = em_energy

	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_mesh_nodes.append(mi)
	return mi


func set_screen_facing_x(screen_x: float) -> void:
	if absf(screen_x) > 0.08:
		_facing_sign = 1.0 if screen_x >= 0.0 else -1.0


func play(state_name: String, force: bool = false) -> void:
	if not force and _anim_state == state_name:
		return
	_anim_state = state_name
	_anim_time = 0.0
	match state_name:
		"AttackCleave":
			_action_duration = 0.38
		"CastSlam":
			_action_duration = 0.52
		"Attack":
			_action_duration = 0.68
		"Hit":
			_action_duration = 0.24
		"Death":
			_action_duration = 0.55
		_:
			_action_duration = 1.0


func trigger_hit_flash(col: Color = Color(1.0, 0.78, 0.42)) -> void:
	_flash_timer = 0.14
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(1.0, 0.94, 0.84, 0.55)
	fmat.emission_enabled = true
	fmat.emission = col
	fmat.emission_energy_multiplier = 2.4
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for m in _mesh_nodes:
		m.material_overlay = fmat


func _process(delta: float) -> void:
	_anim_time += delta
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		if _flash_timer <= 0.0:
			for m in _mesh_nodes:
				m.material_overlay = null

	# Smooth horizontal facing flip (snappy without popping)
	_body_root.scale.x = lerpf(_body_root.scale.x, _facing_sign, minf(1.0, delta * 18.0))

	if _is_husk:
		_animate_husk()
	else:
		_animate_delver()


func _animate_delver() -> void:
	# Base heroic guard angles (pulls A-pose arms naturally down into combat stance!)
	var body_y := 0.0
	var body_rot := 0.0
	var torso_rot := -0.04
	var arm_l_rot := 0.36   # relaxed slightly inward
	var arm_r_rot := -0.44  # weapon arm forward-ready
	var leg_l_rot := 0.0
	var leg_r_rot := 0.0
	var weap_rot := -0.68
	var lantern_rot := 0.0

	match _anim_state:
		"Idle":
			var b := sin(_anim_time * 2.4)
			body_y = b * 0.022
			torso_rot = -0.04 + b * 0.025
			arm_r_rot = -0.44 + b * 0.05
			arm_l_rot = 0.38 - b * 0.04
			weap_rot = -0.68 + b * 0.04
			lantern_rot = sin(_anim_time * 2.0 + 0.6) * 0.14
		"Run":
			var c := _anim_time * 11.5
			var stride := sin(c)
			body_y = absf(cos(c)) * 0.085
			torso_rot = -0.15 + sin(c * 2.0) * 0.03
			leg_l_rot = stride * 0.44
			leg_r_rot = -stride * 0.44
			arm_l_rot = 0.32 - stride * 0.36
			arm_r_rot = -0.52 + stride * 0.24
			weap_rot = -0.55 + stride * 0.16
			lantern_rot = -0.22 + stride * 0.28
		"AttackCleave":
			var t := clampf(_anim_time / _action_duration, 0.0, 1.0)
			if t < 0.32:
				var w := t / 0.32
				torso_rot = lerpf(-0.04, 0.22, w)
				arm_r_rot = lerpf(-0.44, 1.15, w)
				weap_rot = lerpf(-0.68, 0.45, w)
				arm_l_rot = lerpf(0.36, 0.65, w)
			elif t < 0.68:
				var s := (t - 0.32) / 0.36
				var ease_s := 1.0 - pow(1.0 - s, 3.0)
				torso_rot = lerpf(0.22, -0.32, ease_s)
				arm_r_rot = lerpf(1.15, -1.25, ease_s)
				weap_rot = lerpf(0.45, -1.65, ease_s)
				arm_l_rot = lerpf(0.65, -0.25, ease_s)
			else:
				var r := (t - 0.68) / 0.32
				torso_rot = lerpf(-0.32, -0.04, r)
				arm_r_rot = lerpf(-1.25, -0.44, r)
				weap_rot = lerpf(-1.65, -0.68, r)
				arm_l_rot = lerpf(-0.25, 0.36, r)
			lantern_rot = -torso_rot * 1.1
		"CastSlam":
			var t := clampf(_anim_time / _action_duration, 0.0, 1.0)
			if t < 0.42:
				var w := t / 0.42
				body_y = sin(w * PI * 0.5) * 0.22
				torso_rot = lerpf(-0.04, 0.28, w)
				arm_r_rot = lerpf(-0.44, 1.65, w)
				arm_l_rot = lerpf(0.36, -1.35, w)
				weap_rot = lerpf(-0.68, 0.25, w)
			elif t < 0.65:
				var s := (t - 0.42) / 0.23
				body_y = lerpf(0.22, -0.12, s)
				torso_rot = lerpf(0.28, -0.42, s)
				arm_r_rot = lerpf(1.65, -1.15, s)
				arm_l_rot = lerpf(-1.35, 0.85, s)
				weap_rot = lerpf(0.25, -1.55, s)
			else:
				var r := (t - 0.65) / 0.35
				body_y = lerpf(-0.12, 0.0, r)
				torso_rot = lerpf(-0.42, -0.04, r)
				arm_r_rot = lerpf(-1.15, -0.44, r)
				arm_l_rot = lerpf(0.85, 0.36, r)
				weap_rot = lerpf(-1.55, -0.68, r)
			lantern_rot = -torso_rot * 1.2
		"Hit":
			var t := clampf(_anim_time / _action_duration, 0.0, 1.0)
			var recoil := sin(t * PI)
			torso_rot = recoil * 0.28
			arm_l_rot = 0.36 - recoil * 0.3
			arm_r_rot = -0.44 + recoil * 0.3
		"Death":
			var t := clampf(_anim_time / _action_duration, 0.0, 1.0)
			var e := 1.0 - pow(1.0 - t, 2.0)
			body_rot = e * 1.48
			body_y = -e * 0.32
			arm_r_rot = lerpf(-0.44, -0.95, e)
			arm_l_rot = lerpf(0.36, 0.85, e)

	_body_root.position.y = body_y
	_body_root.rotation.z = body_rot
	_torso_pivot.rotation.z = torso_rot
	_arm_l_pivot.rotation.z = arm_l_rot
	_arm_r_pivot.rotation.z = arm_r_rot
	_leg_l_pivot.rotation.z = leg_l_rot
	_leg_r_pivot.rotation.z = leg_r_rot
	if _weapon_pivot != null:
		_weapon_pivot.rotation.z = weap_rot
	if _lantern_pivot != null:
		_lantern_pivot.rotation.z = lantern_rot


func _animate_husk() -> void:
	var body_y := 0.0
	var body_rot := 0.0
	var torso_rot := -0.14  # creepy hunched forward posture
	var arm_l_rot := 0.42
	var arm_r_rot := -0.42
	var leg_l_rot := 0.0
	var leg_r_rot := 0.0

	match _anim_state:
		"Idle":
			var b := sin(_anim_time * 2.2)
			body_y = b * 0.03
			torso_rot = -0.14 + b * 0.045
			arm_l_rot = 0.42 + b * 0.08
			arm_r_rot = -0.42 - b * 0.08
		"Walk":
			var c := _anim_time * 7.8
			var stride := sin(c)
			body_y = absf(cos(c)) * 0.075
			torso_rot = -0.20 + stride * 0.06
			leg_l_rot = stride * 0.40
			leg_r_rot = -stride * 0.40
			arm_l_rot = 0.32 - stride * 0.32
			arm_r_rot = -0.32 + stride * 0.32
		"Attack":
			# Clear D1 wind-up raising BOTH jagged stone claws high -> vicious downward rake!
			var t := clampf(_anim_time / _action_duration, 0.0, 1.0)
			if t < 0.56:
				var w := t / 0.56
				body_y = w * 0.14
				torso_rot = lerpf(-0.14, 0.24, w)
				arm_l_rot = lerpf(0.42, -1.55, w)
				arm_r_rot = lerpf(-0.42, 1.55, w)
			elif t < 0.78:
				var s := (t - 0.56) / 0.22
				body_y = lerpf(0.14, -0.08, s)
				torso_rot = lerpf(0.24, -0.44, s)
				arm_l_rot = lerpf(-1.55, 0.92, s)
				arm_r_rot = lerpf(1.55, -1.10, s)
			else:
				var r := (t - 0.78) / 0.22
				body_y = lerpf(-0.08, 0.0, r)
				torso_rot = lerpf(-0.44, -0.14, r)
				arm_l_rot = lerpf(0.92, 0.42, r)
				arm_r_rot = lerpf(-1.10, -0.42, r)
		"Hit":
			var t := clampf(_anim_time / _action_duration, 0.0, 1.0)
			var recoil := sin(t * PI)
			torso_rot = -0.14 + recoil * 0.36
			arm_l_rot = 0.42 - recoil * 0.45
			arm_r_rot = -0.42 + recoil * 0.45
		"Death":
			var t := clampf(_anim_time / _action_duration, 0.0, 1.0)
			var e := 1.0 - pow(1.0 - t, 2.0)
			body_rot = -e * 1.52
			body_y = -e * 0.35
			arm_l_rot = lerpf(0.42, -0.65, e)
			arm_r_rot = lerpf(-0.42, 0.65, e)

	_body_root.position.y = body_y
	_body_root.rotation.z = body_rot
	_torso_pivot.rotation.z = torso_rot
	_arm_l_pivot.rotation.z = arm_l_rot
	_arm_r_pivot.rotation.z = arm_r_rot
	_leg_l_pivot.rotation.z = leg_l_rot
	_leg_r_pivot.rotation.z = leg_r_rot
