extends RefCounted
class_name EnemyRigAnim
## Shared skeletal animation helpers for Pale Strata enemies:
## 1. Rig7: Exact character-space multi-bone Skeleton3D posing for 7-bone sculpted
##    monsters & Act I bosses whose GLB clips contain 0 moving bone channels.
## 2. synthesize_53_attack: Builds distinct, full-upper-body keyframed Attack clips
##    onto 53-bone Rigify enemy AnimationPlayers whose source GLB Attack was too subtle.


## Character-space bone poser for 7-bone custom rigs.
## Character space matches _model_root facing +Z, +Y up:
##   +X rotation: pitch forward (Spine/Head bow down; Quadruped Head chomps down; hanging limbs swing back)
##   -X rotation: pitch back (Spine/Head rear up; Quadruped Head lifts up; hanging limbs raise forward/up)
##   +Y rotation: yaw right (+Z toward +X)
##   +Z rotation: roll (+X toward +Y; lifts +X Arm_R outward, tucks -X Arm_L inward)
class Rig7 extends RefCounted:
	var skeleton: Skeleton3D
	var bone_ids: Dictionary = {}
	var bone_rests: Dictionary = {}
	var parent_global_rests: Dictionary = {}

	static func bind(model_root: Node) -> Rig7:
		var rig := Rig7.new()
		if model_root == null:
			return rig
		var skels := model_root.find_children("*", "Skeleton3D", true, false)
		if skels.is_empty():
			return rig
		rig.skeleton = skels[0] as Skeleton3D
		for i in range(rig.skeleton.get_bone_count()):
			var bname := rig.skeleton.get_bone_name(i)
			rig.bone_ids[bname] = i
			rig.bone_rests[bname] = rig.skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
			var p_idx := rig.skeleton.get_bone_parent(i)
			if p_idx >= 0:
				rig.parent_global_rests[bname] = rig.skeleton.get_bone_global_rest(p_idx).basis.get_rotation_quaternion()
			else:
				rig.parent_global_rests[bname] = Quaternion.IDENTITY
		return rig

	func is_valid() -> bool:
		return skeleton != null and is_instance_valid(skeleton) and not bone_ids.is_empty()

	func has_bone(bone_name: String) -> bool:
		return bone_ids.has(bone_name)

	## Smoothly poses a bone by an Euler rotation defined in clean character space (+Z forward, +Y up).
	func pose_char(bone_name: String, char_euler_rad: Vector3, blend: float = 0.28) -> void:
		if not is_valid() or not bone_ids.has(bone_name):
			return
		var idx: int = bone_ids[bone_name]
		var rest_q: Quaternion = bone_rests[bone_name]
		var p_rest: Quaternion = parent_global_rests[bone_name]
		var q_char := Quaternion.from_euler(char_euler_rad)
		var target_q := (p_rest.inverse() * q_char * p_rest) * rest_q
		var cur_q := skeleton.get_bone_pose_rotation(idx)
		skeleton.set_bone_pose_rotation(idx, cur_q.slerp(target_q, clampf(blend, 0.0, 1.0)))


## Synthesizes a keyframed upper-body Attack (or secondary cast) Animation onto a
## 53-bone Rigify enemy AnimationPlayer by duplicating Idle and solving exact
## model-space spine, head, upper-arm, and forearm rotations at each keyframe.
##
## Each keyframe Dictionary supports:
##   "t": float           - timestamp in seconds
##   "spine": Vector3     - total character-space spine Euler (radians), split across spine.001/.002/.003
##   "head": Vector3      - character-space head Euler (radians)
##   "arm_r": Vector3     - desired model-space direction for DEF-upper_arm.R (shoulder -> elbow)
##   "fore_r": Vector3    - desired model-space direction for DEF-forearm.R (elbow -> wrist)
##   "arm_l": Vector3     - desired model-space direction for DEF-upper_arm.L
##   "fore_l": Vector3    - desired model-space direction for DEF-forearm.L
##   "idle": bool         - if true, restores all modified bones cleanly to Idle pose
static func synthesize_53_attack(
	anim_player: AnimationPlayer,
	model_root: Node,
	anim_name: String,
	duration: float,
	keyframes: Array
) -> void:
	if anim_player == null or model_root == null or not anim_player.has_animation("Idle"):
		return
	var skels := model_root.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return
	var skel := skels[0] as Skeleton3D
	var idle_anim := anim_player.get_animation("Idle")
	if idle_anim == null:
		return

	var clip := idle_anim.duplicate(true) as Animation
	clip.length = duration
	clip.loop_mode = Animation.LOOP_NONE

	# Extract Idle key-0 local quaternions and rotation track indices by bone name.
	var idle_quats: Dictionary = {}
	var track_by_bone: Dictionary = {}
	for ti in range(clip.get_track_count()):
		if clip.track_get_type(ti) != Animation.TYPE_ROTATION_3D:
			continue
		var tpath := String(clip.track_get_path(ti))
		var bname := tpath.get_slice(":", 1) if tpath.contains(":") else ""
		if not bname.is_empty() and clip.track_get_key_count(ti) > 0:
			idle_quats[bname] = clip.track_get_key_value(ti, 0) as Quaternion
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

	var basis_from_y_up := func(y_dir: Vector3, preferred_up: Vector3) -> Basis:
		var y := y_dir.normalized()
		var up := preferred_up
		if absf(y.dot(up.normalized())) > 0.92:
			up = Vector3.BACK if absf(y.dot(Vector3.BACK)) < 0.92 else Vector3.RIGHT
		var z := up.cross(y).normalized()
		var x := y.cross(z).normalized()
		return Basis(x, y, z)

	var touched_bones: Array[String] = [
		"DEF-spine.001", "DEF-spine.002", "DEF-spine.003", "DEF-head",
		"DEF-upper_arm.R", "DEF-forearm.R", "DEF-upper_arm.L", "DEF-forearm.L",
	]
	for bn in touched_bones:
		if track_by_bone.has(bn):
			var ti: int = track_by_bone[bn]
			while clip.track_get_key_count(ti) > 0:
				clip.track_remove_key(ti, 0)

	# Trim any other idle keys beyond duration so clip ends cleanly.
	for ti in range(clip.get_track_count()):
		var kc := clip.track_get_key_count(ti)
		for ki in range(kc - 1, -1, -1):
			if clip.track_get_key_time(ti, ki) > duration + 0.001:
				clip.track_remove_key(ti, ki)

	for kf_var in keyframes:
		var kf: Dictionary = kf_var
		var t: float = float(kf.get("t", 0.0))
		var ov: Dictionary = {}

		if bool(kf.get("idle", false)):
			for bn in touched_bones:
				if idle_quats.has(bn):
					ov[bn] = idle_quats[bn]
		else:
			var spine_euler: Vector3 = kf.get("spine", Vector3.ZERO)
			var spine_splits := [
				["DEF-spine.001", 0.25],
				["DEF-spine.002", 0.35],
				["DEF-spine.003", 0.40],
			]
			for sp in spine_splits:
				var sname: String = sp[0]
				var frac: float = float(sp[1])
				var bi := skel.find_bone(sname)
				if bi < 0 or not idle_quats.has(sname):
					continue
				var pi := skel.get_bone_parent(bi)
				var p_gb: Basis = calc_global_basis.call(skel.get_bone_name(pi), ov) if pi >= 0 else Basis.IDENTITY
				var p_q := p_gb.orthonormalized().get_rotation_quaternion()
				var q_delta := Quaternion.from_euler(spine_euler * frac)
				var base_q: Quaternion = idle_quats[sname]
				ov[sname] = ((p_q.inverse() * q_delta * p_q) * base_q).normalized()

			var head_euler: Vector3 = kf.get("head", Vector3.ZERO)
			var h_idx := skel.find_bone("DEF-head")
			if h_idx >= 0 and idle_quats.has("DEF-head"):
				var h_pi := skel.get_bone_parent(h_idx)
				var hp_gb: Basis = calc_global_basis.call(skel.get_bone_name(h_pi), ov) if h_pi >= 0 else Basis.IDENTITY
				var hp_q := hp_gb.orthonormalized().get_rotation_quaternion()
				var hq_delta := Quaternion.from_euler(head_euler)
				var h_base: Quaternion = idle_quats["DEF-head"]
				ov["DEF-head"] = ((hp_q.inverse() * hq_delta * hp_q) * h_base).normalized()

			var arm_specs := [
				["DEF-upper_arm.R", "arm_r", Vector3.UP],
				["DEF-forearm.R", "fore_r", Vector3.UP],
				["DEF-upper_arm.L", "arm_l", Vector3.DOWN],
				["DEF-forearm.L", "fore_l", Vector3.DOWN],
			]
			for spec in arm_specs:
				var bn: String = spec[0]
				var key: String = spec[1]
				var up_hint: Vector3 = spec[2]
				if not kf.has(key):
					if idle_quats.has(bn):
						ov[bn] = idle_quats[bn]
					continue
				var bi := skel.find_bone(bn)
				if bi < 0:
					continue
				var target_gb: Basis = basis_from_y_up.call(kf[key] as Vector3, up_hint)
				var pi := skel.get_bone_parent(bi)
				var parent_gb: Basis = calc_global_basis.call(skel.get_bone_name(pi), ov) if pi >= 0 else Basis.IDENTITY
				ov[bn] = (parent_gb.inverse() * target_gb).orthonormalized().get_rotation_quaternion()

		for bn in touched_bones:
			if track_by_bone.has(bn) and ov.has(bn):
				clip.rotation_track_insert_key(int(track_by_bone[bn]), t, ov[bn] as Quaternion)

	var lib := anim_player.get_animation_library("")
	if lib != null:
		if lib.has_animation(anim_name):
			lib.remove_animation(anim_name)
		lib.add_animation(anim_name, clip)
