class_name CombatVFX3D
extends Node3D
## Real-time 3D ARPG combat VFX spawner:
## - Sweeping curved crescent melee slash arcs (Rending Cleave & enemy claw rakes)
## - Erupting jagged 3D limestone slabs, shockwave fracture rings & flying rubble (Seismic Slam)
## - Racing ground fissure spikes & mineral lances (Fault Line / Quartz Lance / Barbed Bolt)
## - Self-centered stone/harmonic shock rings (Iron Brace / Hollow Bell)
## - Visceral directional spark & calcified-chip hit bursts on every strike!

static var _rubble_mesh: SphereMesh = null
static var _shard_mesh: CylinderMesh = null
static var _limestone_mat: StandardMaterial3D = null


static func _get_rubble_mesh() -> SphereMesh:
	if _rubble_mesh == null:
		# Low-poly faceted craggy limestone chunk (never looks like a smooth cube!)
		_rubble_mesh = SphereMesh.new()
		_rubble_mesh.radius = 0.13
		_rubble_mesh.height = 0.22
		_rubble_mesh.radial_segments = 5
		_rubble_mesh.rings = 3
	return _rubble_mesh


static func _get_shard_mesh() -> CylinderMesh:
	if _shard_mesh == null:
		# Tapered 5-sided fractured limestone spire slab
		_shard_mesh = CylinderMesh.new()
		_shard_mesh.top_radius = 0.03
		_shard_mesh.bottom_radius = 0.22
		_shard_mesh.height = 0.92
		_shard_mesh.radial_segments = 5
		_shard_mesh.rings = 1
	return _shard_mesh


static func _get_limestone_mat(accent: Color) -> StandardMaterial3D:
	if _limestone_mat == null:
		_limestone_mat = StandardMaterial3D.new()
		_limestone_mat.albedo_texture = load("res://assets/textures/stone_pillar_albedo.png")
		_limestone_mat.normal_enabled = true
		_limestone_mat.normal_texture = load("res://assets/textures/stone_pillar_normal.png")
		_limestone_mat.normal_scale = 1.25
		_limestone_mat.roughness_texture = load("res://assets/textures/stone_pillar_roughness.png")
		_limestone_mat.roughness = 0.88
		_limestone_mat.uv1_triplanar = true
		_limestone_mat.uv1_scale = Vector3(1.2, 1.2, 1.2)
		_limestone_mat.albedo_color = Color(0.76, 0.72, 0.65)
		_limestone_mat.emission_enabled = true
		_limestone_mat.emission_energy_multiplier = 0.26
	_limestone_mat.emission = accent
	return _limestone_mat


static func spawn_skill_vfx(parent: Node, aim_mode: String, origin: Vector3, dir: Vector3, range_m: float, col: Color, heavy: bool = false) -> void:
	if parent == null:
		return
	var flat_dir := Vector3(dir.x, 0.0, dir.z)
	if flat_dir.length_squared() < 0.001:
		flat_dir = Vector3.FORWARD
	else:
		flat_dir = flat_dir.normalized()

	if heavy and aim_mode == "cone":
		spawn_seismic_slam(parent, origin, flat_dir, range_m, col)
		spawn_ground_scorch(parent, origin + flat_dir * 1.2, range_m * 0.65, col)
	elif aim_mode == "harpoon_bolt":
		spawn_harpoon_bolt(parent, origin, flat_dir, range_m, col)
	elif aim_mode == "line":
		spawn_line_surge(parent, origin, flat_dir, range_m, col, heavy)
	elif aim_mode == "self":
		spawn_self_pulse(parent, origin, range_m, col)
		if heavy:
			spawn_ground_scorch(parent, origin, range_m * 0.72, col)
	else:
		spawn_cleave_arc(parent, origin, flat_dir, range_m, col)
	var break_mode := "line" if aim_mode == "harpoon_bolt" else aim_mode
	BreakableProp3D.check_skill_impact(parent, break_mode, origin, flat_dir, range_m, heavy)
	SecretWall3D.check_heavy_impact(parent, origin, flat_dir, range_m, heavy)


static func spawn_cleave_arc(parent: Node, origin: Vector3, dir: Vector3, range_m: float, col: Color, y_height: float = 1.15) -> void:
	var fx := _CleaveArcFX.new()
	fx.position = Vector3(origin.x, origin.y + y_height, origin.z)
	fx.rotation.y = atan2(dir.x, dir.z)
	fx.radius = clampf(range_m * 0.92, 1.8, 3.6)
	fx.accent = col
	parent.add_child(fx)


static func spawn_claw_slash(parent: Node, origin: Vector3, dir: Vector3, range_m: float, col: Color) -> void:
	var fx := _CleaveArcFX.new()
	fx.position = Vector3(origin.x, origin.y + 1.32, origin.z)
	fx.rotation.y = atan2(dir.x, dir.z)
	fx.radius = clampf(range_m * 0.85, 1.5, 2.8)
	fx.accent = col
	fx.arc_span = 1.75
	fx.duration = 0.22
	fx.band_width = 0.42
	fx.tilt_rad = -0.34
	parent.add_child(fx)


static func spawn_seismic_slam(parent: Node, origin: Vector3, dir: Vector3, range_m: float, col: Color) -> void:
	var impact_pt := origin + dir * 1.15
	var fx := _SeismicSlamFX.new()
	fx.position = Vector3(impact_pt.x, origin.y, impact_pt.z)
	fx.rotation.y = atan2(dir.x, dir.z)
	fx.radius = clampf(range_m * 0.92, 2.4, 5.0)
	fx.accent = col
	parent.add_child(fx)


static func spawn_line_surge(parent: Node, origin: Vector3, dir: Vector3, range_m: float, col: Color, heavy: bool) -> void:
	var fx := _LineSurgeFX.new()
	fx.position = origin
	fx.rotation.y = atan2(dir.x, dir.z)
	fx.length = clampf(range_m, 3.0, 6.5)
	fx.accent = col
	fx.heavy = heavy
	parent.add_child(fx)


static func spawn_harpoon_bolt(parent: Node, origin: Vector3, dir: Vector3, range_m: float, col: Color) -> void:
	var fx := _HarpoonBoltFX.new()
	fx.position = Vector3(origin.x, origin.y + 1.26, origin.z) + dir * 0.65
	fx.rotation.y = atan2(dir.x, dir.z)
	fx.length = clampf(range_m, 4.5, 11.5)
	fx.accent = col
	parent.add_child(fx)


static func spawn_self_pulse(parent: Node, origin: Vector3, range_m: float, col: Color) -> void:
	var fx := _SelfPulseFX.new()
	fx.position = Vector3(origin.x, origin.y + 0.14, origin.z)
	fx.radius = clampf(range_m * 0.95, 2.0, 4.4)
	fx.accent = col
	parent.add_child(fx)


## A jagged crackle between two points, for chains and beacons.
static func spawn_arc(parent: Node, from: Vector3, to: Vector3, col: Color) -> void:
	var fx := _ArcFX.new()
	fx.from = from
	fx.to = to
	fx.accent = col
	parent.add_child(fx)


class _ArcFX extends MeshInstance3D:
	const DURATION: float = 0.26
	const STEPS: int = 9
	var from: Vector3
	var to: Vector3
	var accent: Color
	var _age: float = 0.0
	var _points: PackedVector3Array = []
	var _material: StandardMaterial3D

	func _ready() -> void:
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in range(STEPS + 1):
			var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.24
			_points.append(from.lerp(to, float(i) / STEPS) + (jitter if i > 0 and i < STEPS else Vector3.ZERO))
		_material = StandardMaterial3D.new()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_material.albedo_color = accent.lightened(0.45)
		mesh = _make_ribbon(0.10)
		material_override = _material

	## Two crossed ribbons, so it never disappears when seen edge on.
	func _make_ribbon(width: float) -> ArrayMesh:
		var vertices: PackedVector3Array = []
		for side: Vector3 in [Vector3.UP, Vector3(0.7, 0.0, 0.7)]:
			for i in range(STEPS):
				var a := side * width * (1.0 - absf(i * 2.0 / STEPS - 1.0) * 0.6)
				var p := _points[i]
				var q := _points[i + 1]
				vertices.append_array([p - a, p + a, q + a, p - a, q + a, q - a])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		var ribbon := ArrayMesh.new()
		ribbon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return ribbon

	func _process(delta: float) -> void:
		_age += delta
		_material.albedo_color.a = 1.0 - _age / DURATION
		if _age >= DURATION:
			queue_free()


static func spawn_hit_burst(parent: Node, world_pos: Vector3, col: Color, heavy: bool = false) -> void:
	if parent == null:
		return
	var fx := _HitBurstFX.new()
	fx.position = world_pos
	fx.accent = col
	fx.heavy = heavy
	parent.add_child(fx)


## --- Sweeping 3D Curved Crescent Slash Ribbon + Sparks ---
class _CleaveArcFX extends Node3D:
	var radius: float = 2.4
	var accent: Color = Color(0.95, 0.66, 0.30)
	var arc_span: float = 2.35
	var duration: float = 0.30
	var band_width: float = 0.88
	var tilt_rad: float = 0.18

	var _age: float = 0.0
	var _imm: ImmediateMesh
	var _mat: StandardMaterial3D
	var _light: OmniLight3D
	var _sparks: Array[Dictionary] = []

	func _ready() -> void:
		rotation.z = tilt_rad
		_imm = ImmediateMesh.new()
		var mi := MeshInstance3D.new()
		mi.mesh = _imm
		_mat = StandardMaterial3D.new()
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_mat.vertex_color_use_as_albedo = true
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mi.material_override = _mat
		add_child(mi)

		_light = OmniLight3D.new()
		_light.light_color = accent
		_light.light_energy = 4.2
		_light.omni_range = radius * 2.2
		_light.position = Vector3(0.0, 0.1, radius * 0.65)
		add_child(_light)

		# Directional spark chips flying off the strike arc
		var spark_mat := StandardMaterial3D.new()
		spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		spark_mat.albedo_color = accent.lightened(0.35)
		spark_mat.emission_enabled = true
		spark_mat.emission = accent
		spark_mat.emission_energy_multiplier = 3.5
		for i in range(10):
			var sp := MeshInstance3D.new()
			sp.mesh = CombatVFX3D._get_rubble_mesh()
			sp.scale = Vector3(0.28, 0.22, 0.55)
			sp.material_override = spark_mat
			var ang := lerpf(-arc_span * 0.42, arc_span * 0.42, float(i) / 9.0)
			var r := radius * randf_range(0.68, 1.02)
			sp.position = Vector3(sin(ang) * r, randf_range(-0.18, 0.22), cos(ang) * r)
			add_child(sp)
			var vel := Vector3(sin(ang) * randf_range(2.8, 5.5), randf_range(1.2, 3.2), cos(ang) * randf_range(2.8, 5.5))
			_sparks.append({"node": sp, "vel": vel})

	func _process(delta: float) -> void:
		_age += delta
		var t := clampf(_age / duration, 0.0, 1.0)
		if t >= 1.0:
			queue_free()
			return

		# Lead angle sweeps rapidly right->left across the cone; tail follows smoothly behind!
		var lead := lerpf(-arc_span * 0.55, arc_span * 0.58, minf(1.0, t * 1.65))
		var tail := lerpf(-arc_span * 0.58, arc_span * 0.50, pow(t, 1.55))
		var alpha_fade := (1.0 - t) * (1.0 - t * 0.35)
		_light.light_energy = 4.2 * (1.0 - t)

		_imm.clear_surfaces()
		var steps := 14
		var r_outer := radius * (0.94 + 0.14 * t)
		var r_inner := maxf(0.35, r_outer - band_width * (1.0 - 0.35 * t))

		_imm.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(steps):
			var u0 := float(i) / float(steps)
			var u1 := float(i + 1) / float(steps)
			var a0 := lerpf(tail, lead, u0)
			var a1 := lerpf(tail, lead, u1)
			# Taper width near trailing tail and brighten toward white-hot leading edge
			var w0 := sin(u0 * PI * 0.88 + 0.12)
			var w1 := sin(u1 * PI * 0.88 + 0.12)
			var ri0 := lerpf(r_outer, r_inner, w0)
			var ri1 := lerpf(r_outer, r_inner, w1)

			var c_out0 := accent.lerp(Color(1.0, 0.96, 0.82), u0 * 0.68) * 1.9
			c_out0.a = alpha_fade * pow(u0, 0.55) * 0.96
			var c_out1 := accent.lerp(Color(1.0, 0.96, 0.82), u1 * 0.68) * 1.9
			c_out1.a = alpha_fade * pow(u1, 0.55) * 0.96
			var c_in0 := Color(accent.r, accent.g, accent.b, alpha_fade * u0 * 0.16)
			var c_in1 := Color(accent.r, accent.g, accent.b, alpha_fade * u1 * 0.16)

			var p_in0 := Vector3(sin(a0) * ri0, 0.0, cos(a0) * ri0)
			var p_out0 := Vector3(sin(a0) * r_outer, 0.0, cos(a0) * r_outer)
			var p_in1 := Vector3(sin(a1) * ri1, 0.0, cos(a1) * ri1)
			var p_out1 := Vector3(sin(a1) * r_outer, 0.0, cos(a1) * r_outer)

			_imm.surface_set_color(c_in0)
			_imm.surface_add_vertex(p_in0)
			_imm.surface_set_color(c_out0)
			_imm.surface_add_vertex(p_out0)
			_imm.surface_set_color(c_out1)
			_imm.surface_add_vertex(p_out1)

			_imm.surface_set_color(c_in0)
			_imm.surface_add_vertex(p_in0)
			_imm.surface_set_color(c_out1)
			_imm.surface_add_vertex(p_out1)
			_imm.surface_set_color(c_in1)
			_imm.surface_add_vertex(p_in1)
		_imm.surface_end()

		for sp_d in _sparks:
			var n: MeshInstance3D = sp_d["node"]
			var v: Vector3 = sp_d["vel"]
			v.y -= 14.0 * delta
			sp_d["vel"] = v
			n.position += v * delta
			n.rotate_x(delta * 9.0)
			n.scale = Vector3.ONE * (0.35 * (1.0 - t))


## --- Erupting Jagged Stone Fissure Slabs + Molten Shockwave Ring + Tumbling Rubble ---
class _SeismicSlamFX extends Node3D:
	var radius: float = 3.8
	var accent: Color = Color(0.95, 0.50, 0.22)
	var duration: float = 0.72

	var _age: float = 0.0
	var _ring_imm: ImmediateMesh
	var _light: OmniLight3D
	var _slabs: Array[Dictionary] = []
	var _rubble: Array[Dictionary] = []

	func _ready() -> void:
		# 1. Expanding molten shockwave ring flush on flagstones
		_ring_imm = ImmediateMesh.new()
		var rmi := MeshInstance3D.new()
		rmi.mesh = _ring_imm
		rmi.position.y = 0.09
		var rmat := StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		rmat.vertex_color_use_as_albedo = true
		rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		rmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		rmi.material_override = rmat
		add_child(rmi)

		# 2. Bright amber impact light flash
		_light = OmniLight3D.new()
		_light.light_color = accent
		_light.light_energy = 7.5
		_light.omni_range = radius * 2.5
		_light.position = Vector3(0.0, 0.8, 0.2)
		add_child(_light)

		# 3. 9 jagged PBR limestone fissure spires erupting in a forward shock cone!
		var stone_mat := CombatVFX3D._get_limestone_mat(accent)

		for i in range(9):
			var ang := lerpf(-1.05, 1.05, float(i) / 8.0) + randf_range(-0.08, 0.08)
			var dist := radius * (0.42 + 0.46 * (float(i % 3) / 2.0))
			var slab := MeshInstance3D.new()
			slab.mesh = CombatVFX3D._get_shard_mesh()
			slab.material_override = stone_mat
			var target_scale := Vector3(randf_range(1.1, 1.8), randf_range(0.95, 1.65), randf_range(1.1, 1.8))
			slab.position = Vector3(sin(ang) * dist, -0.55, cos(ang) * dist)
			slab.rotation = Vector3(randf_range(0.22, 0.48), ang, randf_range(-0.22, 0.22))
			slab.scale = Vector3(target_scale.x, 0.05, target_scale.z)
			add_child(slab)
			_slabs.append({
				"node": slab,
				"target_y": target_scale.y * 0.34,
				"target_scale": target_scale,
				"delay": dist / (radius * 7.0),
			})

		# 4. 16 tumbling limestone rubble chunks & glowing ember splinters
		var ember_mat := StandardMaterial3D.new()
		ember_mat.albedo_color = accent.lightened(0.25)
		ember_mat.emission_enabled = true
		ember_mat.emission = accent
		ember_mat.emission_energy_multiplier = 2.8

		for i in range(16):
			var chunk := MeshInstance3D.new()
			chunk.mesh = CombatVFX3D._get_rubble_mesh()
			chunk.material_override = ember_mat if (i % 3 == 0) else stone_mat
			var sc := randf_range(0.45, 1.15)
			chunk.scale = Vector3(sc, sc * 0.85, sc)
			var a := randf_range(-1.35, 1.35)
			var r := randf_range(0.2, radius * 0.45)
			chunk.position = Vector3(sin(a) * r, 0.15, cos(a) * r)
			add_child(chunk)
			var spd := randf_range(2.2, 5.8)
			_rubble.append({
				"node": chunk,
				"vel": Vector3(sin(a) * spd, randf_range(3.8, 7.2), cos(a) * spd),
				"spin": Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9)),
				"base_scale": chunk.scale,
			})

	func _process(delta: float) -> void:
		_age += delta
		var t := clampf(_age / duration, 0.0, 1.0)
		if t >= 1.0:
			queue_free()
			return

		_light.light_energy = 7.5 * pow(1.0 - t, 1.8)

		# Expanding fiery shockwave ring across the cone/circle
		var ring_t := clampf(_age / 0.36, 0.0, 1.0)
		_ring_imm.clear_surfaces()
		if ring_t < 1.0:
			var r_out := lerpf(0.45, radius * 1.04, 1.0 - pow(1.0 - ring_t, 2.2))
			var r_in := maxf(0.15, r_out - lerpf(0.55, 0.22, ring_t))
			var alpha := (1.0 - ring_t) * 0.88
			var c_hot := accent.lerp(Color(1.0, 0.68, 0.25), 0.45) * 1.6
			c_hot.a = alpha
			var c_edge := Color(accent.r, accent.g, accent.b, 0.0)
			var segs := 24
			_ring_imm.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			for i in range(segs):
				var a0 := TAU * float(i) / float(segs)
				var a1 := TAU * float(i + 1) / float(segs)
				var pi0 := Vector3(sin(a0) * r_in, 0.0, cos(a0) * r_in)
				var po0 := Vector3(sin(a0) * r_out, 0.0, cos(a0) * r_out)
				var pi1 := Vector3(sin(a1) * r_in, 0.0, cos(a1) * r_in)
				var po1 := Vector3(sin(a1) * r_out, 0.0, cos(a1) * r_out)
				_ring_imm.surface_set_color(c_edge)
				_ring_imm.surface_add_vertex(pi0)
				_ring_imm.surface_set_color(c_hot)
				_ring_imm.surface_add_vertex(po0)
				_ring_imm.surface_set_color(c_hot)
				_ring_imm.surface_add_vertex(po1)
				_ring_imm.surface_set_color(c_edge)
				_ring_imm.surface_add_vertex(pi0)
				_ring_imm.surface_set_color(c_hot)
				_ring_imm.surface_add_vertex(po1)
				_ring_imm.surface_set_color(c_edge)
				_ring_imm.surface_add_vertex(pi1)
			_ring_imm.surface_end()

		# Erupt stone slabs violently upward, hold briefly, then sink cleanly back into stone!
		for sl in _slabs:
			var n: MeshInstance3D = sl["node"]
			var local_age := _age - float(sl["delay"])
			if local_age <= 0.0:
				continue
			var ts: Vector3 = sl["target_scale"]
			var ty: float = sl["target_y"]
			var rise: float = 0.0
			if local_age < 0.10:
				rise = clampf(local_age / 0.10, 0.0, 1.0)
			elif local_age < 0.34:
				rise = 1.0
			else:
				rise = clampf(1.0 - (local_age - 0.34) / 0.32, 0.0, 1.0)
			n.position.y = lerpf(-0.55, ty, rise)
			n.scale = Vector3(ts.x, maxf(0.05, ts.y * rise), ts.z)

		# Ballistic stone rubble chunks
		for rb in _rubble:
			var n: MeshInstance3D = rb["node"]
			var v: Vector3 = rb["vel"]
			v.y -= 19.0 * delta
			rb["vel"] = v
			n.position += v * delta
			if n.position.y < 0.08:
				n.position.y = 0.08
				v.y = absf(v.y) * 0.25
				v.x *= 0.65
				v.z *= 0.65
				rb["vel"] = v
			var sp: Vector3 = rb["spin"]
			n.rotation += sp * delta
			if t > 0.65:
				var shrink := clampf(1.0 - (t - 0.65) / 0.35, 0.0, 1.0)
				n.scale = (rb["base_scale"] as Vector3) * shrink


## --- Racing Line Surge (Fault Line / Marrow Spike / Quartz Lance / Barbed Bolt) ---
class _LineSurgeFX extends Node3D:
	var length: float = 5.0
	var accent: Color = Color(0.38, 0.86, 1.0)
	var heavy: bool = false
	var duration: float = 0.58

	var _age: float = 0.0
	var _spikes: Array[Dictionary] = []
	var _beam: MeshInstance3D
	var _beam_mat: StandardMaterial3D
	var _light: OmniLight3D

	func _ready() -> void:
		_beam = MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.32 if heavy else 0.18, 0.16, length)
		_beam.mesh = box
		_beam.position = Vector3(0.0, 0.18 if heavy else 1.05, length * 0.5)
		_beam_mat = StandardMaterial3D.new()
		_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_beam_mat.albedo_color = Color(accent.r, accent.g, accent.b, 0.85)
		_beam.material_override = _beam_mat
		add_child(_beam)

		_light = OmniLight3D.new()
		_light.light_color = accent
		_light.light_energy = 5.0
		_light.omni_range = 6.5
		_light.position = Vector3(0.0, 0.8, 0.5)
		add_child(_light)

		if heavy:
			var sp_mat := StandardMaterial3D.new()
			sp_mat.albedo_color = accent.darkened(0.25)
			sp_mat.emission_enabled = true
			sp_mat.emission = accent
			sp_mat.emission_energy_multiplier = 2.4
			var count := 7
			for i in range(count):
				var z_pos := lerpf(0.9, length, float(i) / float(count - 1))
				var sp := MeshInstance3D.new()
				sp.mesh = CombatVFX3D._get_shard_mesh()
				sp.material_override = sp_mat
				var sc := Vector3(1.15, randf_range(1.1, 1.9), 1.15)
				sp.position = Vector3(randf_range(-0.22, 0.22), -0.5, z_pos)
				sp.rotation = Vector3(randf_range(0.12, 0.35), randf_range(-0.4, 0.4), randf_range(-0.2, 0.2))
				sp.scale = Vector3(sc.x, 0.05, sc.z)
				add_child(sp)
				_spikes.append({"node": sp, "scale": sc, "delay": 0.032 * float(i)})

	func _process(delta: float) -> void:
		_age += delta
		var t := clampf(_age / duration, 0.0, 1.0)
		if t >= 1.0:
			queue_free()
			return
		_light.position.z = lerpf(0.5, length, minf(1.0, t * 2.2))
		_light.light_energy = 5.0 * (1.0 - t)
		_beam_mat.albedo_color.a = (1.0 - t) * 0.82
		_beam.scale.x = 1.0 + t * 0.8
		for sp_d in _spikes:
			var local_t := _age - float(sp_d["delay"])
			if local_t <= 0.0:
				continue
			var n: MeshInstance3D = sp_d["node"]
			var sc: Vector3 = sp_d["scale"]
			var rise := clampf(local_t / 0.08, 0.0, 1.0) if local_t < 0.26 else clampf(1.0 - (local_t - 0.26) / 0.25, 0.0, 1.0)
			n.position.y = lerpf(-0.5, sc.y * 0.36, rise)
			n.scale = Vector3(sc.x, maxf(0.05, sc.y * rise), sc.z)


## --- Self-Centered Shock Ring (Iron Brace / Hollow Bell / Harmonic Ward) ---
class _SelfPulseFX extends Node3D:
	var radius: float = 2.8
	var accent: Color = Color(0.82, 0.85, 0.90)
	var duration: float = 0.42

	var _age: float = 0.0
	var _imm: ImmediateMesh
	var _light: OmniLight3D

	func _ready() -> void:
		_imm = ImmediateMesh.new()
		var mi := MeshInstance3D.new()
		mi.mesh = _imm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.vertex_color_use_as_albedo = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mi.material_override = mat
		add_child(mi)

		_light = OmniLight3D.new()
		_light.light_color = accent
		_light.light_energy = 5.0
		_light.omni_range = radius * 2.2
		_light.position.y = 0.8
		add_child(_light)

	func _process(delta: float) -> void:
		_age += delta
		var t := clampf(_age / duration, 0.0, 1.0)
		if t >= 1.0:
			queue_free()
			return
		_light.light_energy = 5.0 * (1.0 - t)
		var r_out := lerpf(0.5, radius, 1.0 - pow(1.0 - t, 2.0))
		var r_in := maxf(0.2, r_out - 0.55 * (1.0 - t * 0.4))
		var c_out := Color(accent.r, accent.g, accent.b, (1.0 - t) * 0.85)
		var c_in := Color(accent.r, accent.g, accent.b, 0.0)
		var segs := 24
		_imm.clear_surfaces()
		_imm.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(segs):
			var a0 := TAU * float(i) / float(segs)
			var a1 := TAU * float(i + 1) / float(segs)
			_imm.surface_set_color(c_in)
			_imm.surface_add_vertex(Vector3(sin(a0) * r_in, 0.0, cos(a0) * r_in))
			_imm.surface_set_color(c_out)
			_imm.surface_add_vertex(Vector3(sin(a0) * r_out, 0.22 * (1.0 - t), cos(a0) * r_out))
			_imm.surface_set_color(c_out)
			_imm.surface_add_vertex(Vector3(sin(a1) * r_out, 0.22 * (1.0 - t), cos(a1) * r_out))
			_imm.surface_set_color(c_in)
			_imm.surface_add_vertex(Vector3(sin(a0) * r_in, 0.0, cos(a0) * r_in))
			_imm.surface_set_color(c_out)
			_imm.surface_add_vertex(Vector3(sin(a1) * r_out, 0.22 * (1.0 - t), cos(a1) * r_out))
			_imm.surface_set_color(c_in)
			_imm.surface_add_vertex(Vector3(sin(a1) * r_in, 0.0, cos(a1) * r_in))
		_imm.surface_end()


## --- Visceral Hit Impact Sparks & Calcified Bone/Stone Chips ---
class _HitBurstFX extends Node3D:
	var accent: Color = Color(1.0, 0.72, 0.35)
	var heavy: bool = false
	var duration: float = 0.34

	var _age: float = 0.0
	var _chips: Array[Dictionary] = []
	var _light: OmniLight3D

	func _ready() -> void:
		_light = OmniLight3D.new()
		_light.light_color = accent
		_light.light_energy = 5.5 if heavy else 3.2
		_light.omni_range = 4.5 if heavy else 2.8
		add_child(_light)

		var spark_mat := StandardMaterial3D.new()
		spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		spark_mat.albedo_color = accent.lightened(0.45)
		spark_mat.emission_enabled = true
		spark_mat.emission = accent
		spark_mat.emission_energy_multiplier = 4.0

		var chip_mat := StandardMaterial3D.new()
		chip_mat.albedo_color = Color(0.74, 0.72, 0.66)
		chip_mat.roughness = 0.85

		var count := 14 if heavy else 9
		for i in range(count):
			var m := MeshInstance3D.new()
			m.mesh = CombatVFX3D._get_rubble_mesh()
			m.material_override = spark_mat if (i % 2 == 0) else chip_mat
			var sc := randf_range(0.24, 0.55) * (1.25 if heavy else 1.0)
			m.scale = Vector3(sc, sc * 0.75, sc * 1.4)
			add_child(m)
			var a := randf() * TAU
			var spd := randf_range(2.2, 6.2) * (1.25 if heavy else 1.0)
			_chips.append({
				"node": m,
				"vel": Vector3(cos(a) * spd, randf_range(1.8, 5.2), sin(a) * spd),
				"base_scale": m.scale,
			})

	func _process(delta: float) -> void:
		_age += delta
		var t := clampf(_age / duration, 0.0, 1.0)
		if t >= 1.0:
			queue_free()
			return
		_light.light_energy = (5.5 if heavy else 3.2) * (1.0 - t)
		for ch in _chips:
			var n: MeshInstance3D = ch["node"]
			var v: Vector3 = ch["vel"]
			v.y -= 17.0 * delta
			ch["vel"] = v
			n.position += v * delta
			n.rotation += Vector3(delta * 10.0, delta * 8.0, delta * 6.0)
			n.scale = (ch["base_scale"] as Vector3) * (1.0 - t)


## --- High-Velocity 3D Piercing Harpoon Bolt + Muzzle Snap + Kinetic Streak ---
class _HarpoonBoltFX extends Node3D:
	var length: float = 8.5
	var accent: Color = Color(0.62, 0.90, 0.44)
	var speed: float = 34.0

	var _age: float = 0.0
	var _flight_time: float = 0.25
	var _duration: float = 0.42
	var _bolt_root: Node3D
	var _trail: MeshInstance3D
	var _trail_mat: StandardMaterial3D
	var _muzzle_light: OmniLight3D
	var _bolt_light: OmniLight3D

	func _ready() -> void:
		_flight_time = maxf(0.14, length / speed)
		_duration = _flight_time + 0.18

		# 1. Sleek 3D metallic harpoon bolt (shaft + barbed glowing tip + fletching)
		_bolt_root = Node3D.new()
		add_child(_bolt_root)

		var steel_mat := StandardMaterial3D.new()
		steel_mat.albedo_color = Color(0.84, 0.88, 0.92)
		steel_mat.metallic = 0.85
		steel_mat.roughness = 0.28

		var tip_mat := StandardMaterial3D.new()
		tip_mat.albedo_color = accent.lightened(0.45)
		tip_mat.emission_enabled = true
		tip_mat.emission = accent
		tip_mat.emission_energy_multiplier = 4.0

		var shaft := MeshInstance3D.new()
		var scyl := CylinderMesh.new()
		scyl.top_radius = 0.025
		scyl.bottom_radius = 0.030
		scyl.height = 0.85
		shaft.mesh = scyl
		shaft.rotation_degrees.x = 90.0
		shaft.material_override = steel_mat
		_bolt_root.add_child(shaft)

		var head := MeshInstance3D.new()
		var hcone := CylinderMesh.new()
		hcone.top_radius = 0.004
		hcone.bottom_radius = 0.085
		hcone.height = 0.26
		head.mesh = hcone
		head.rotation_degrees.x = 90.0
		head.position = Vector3(0.0, 0.0, 0.48)
		head.material_override = tip_mat
		_bolt_root.add_child(head)

		_bolt_light = OmniLight3D.new()
		_bolt_light.light_color = accent
		_bolt_light.light_energy = 3.2
		_bolt_light.omni_range = 4.2
		_bolt_root.add_child(_bolt_light)

		# 2. Bright fading kinetic streak along the bolt's flight line
		_trail = MeshInstance3D.new()
		var tbox := BoxMesh.new()
		tbox.size = Vector3(0.09, 0.06, 1.0)
		_trail.mesh = tbox
		_trail_mat = StandardMaterial3D.new()
		_trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_trail_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_trail_mat.albedo_color = Color(accent.r, accent.g, accent.b, 0.90)
		_trail.material_override = _trail_mat
		add_child(_trail)

		# 3. Quick crossbow muzzle flash light
		_muzzle_light = OmniLight3D.new()
		_muzzle_light.light_color = Color(1.0, 0.92, 0.65)
		_muzzle_light.light_energy = 5.5
		_muzzle_light.omni_range = 4.5
		add_child(_muzzle_light)

	func _process(delta: float) -> void:
		_age += delta
		if _age >= _duration:
			queue_free()
			return
		var ft := clampf(_age / _flight_time, 0.0, 1.0)
		var dist_now := ft * length
		_bolt_root.position.z = dist_now
		_bolt_root.visible = ft < 1.0
		_bolt_light.light_energy = 3.2 * (1.0 - ft)
		_muzzle_light.light_energy = 5.5 * clampf(1.0 - _age / 0.10, 0.0, 1.0)

		var tail_len := maxf(0.2, dist_now)
		_trail.scale.z = tail_len
		_trail.position.z = tail_len * 0.5
		var fade := 1.0 - clampf((_age - _flight_time * 0.4) / (_duration - _flight_time * 0.4), 0.0, 1.0)
		_trail_mat.albedo_color.a = fade * 0.85


static func spawn_footstep_dust(parent: Node, pos: Vector3) -> void:
	if parent == null:
		return
	var fx := _FootstepDustFX.new()
	fx.position = Vector3(pos.x, pos.y + 0.08, pos.z)
	parent.add_child(fx)


static func spawn_ground_scorch(parent: Node, pos: Vector3, radius: float, col: Color) -> void:
	if parent == null:
		return
	var fx := _GroundScorchFX.new()
	fx.position = Vector3(pos.x, pos.y + 0.03, pos.z)
	fx.radius = clampf(radius, 1.4, 5.6)
	fx.accent = col
	parent.add_child(fx)


class _FootstepDustFX extends Node3D:
	var _age: float = 0.0
	var _puffs: Array[Dictionary] = []
	const DURATION: float = 0.38

	func _ready() -> void:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.84, 0.80, 0.72, 0.44)
		for _i in range(4):
			var mi := MeshInstance3D.new()
			var sph := SphereMesh.new()
			sph.radius = 0.09
			sph.height = 0.14
			sph.radial_segments = 6
			sph.rings = 3
			mi.mesh = sph
			mi.material_override = mat
			mi.position = Vector3(randf_range(-0.18, 0.18), 0.0, randf_range(-0.18, 0.18))
			add_child(mi)
			_puffs.append({
				"node": mi,
				"mat": mat,
				"vel": Vector3(randf_range(-0.6, 0.6), randf_range(0.45, 0.95), randf_range(-0.6, 0.6)),
			})

	func _process(delta: float) -> void:
		_age += delta
		if _age >= DURATION:
			queue_free()
			return
		var t := _age / DURATION
		for p in _puffs:
			var n: Node3D = p["node"]
			n.position += (p["vel"] as Vector3) * delta
			n.scale = Vector3.ONE * (0.8 + t * 1.4)
			(p["mat"] as StandardMaterial3D).albedo_color.a = (1.0 - t) * 0.42


class _GroundScorchFX extends Node3D:
	var radius: float = 2.4
	var accent: Color = Color(1.0, 0.56, 0.18)
	var _age: float = 0.0
	var _mat: StandardMaterial3D
	const DURATION: float = 1.65

	func _ready() -> void:
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = radius
		cyl.bottom_radius = radius * 1.06
		cyl.height = 0.03
		cyl.radial_segments = 20
		mi.mesh = cyl
		_mat = StandardMaterial3D.new()
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_mat.albedo_color = Color(0.08, 0.06, 0.05, 0.55)
		_mat.emission_enabled = true
		_mat.emission = accent
		_mat.emission_energy_multiplier = 1.8
		mi.material_override = _mat
		add_child(mi)

	func _process(delta: float) -> void:
		_age += delta
		if _age >= DURATION:
			queue_free()
			return
		var t := _age / DURATION
		_mat.emission_energy_multiplier = 1.8 * pow(1.0 - t, 1.8)
		_mat.albedo_color.a = 0.55 * (1.0 - t)
