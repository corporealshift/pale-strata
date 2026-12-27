class_name RuinWater
extends RefCounted
## Real-time 3D leaking water, reflective flooded puddles, and slanted outdoor sky-light
## shafts pouring through broken castle walls (lightweight for Android Forward Mobile).

static var _puddle_mask: ImageTexture = null
static var _water_normal: ImageTexture = null
static var _stream_tex: ImageTexture = null
static var _shaft_tex: ImageTexture = null
static var _cobweb_tex: ImageTexture = null
static var _dust_tex: ImageTexture = null


static func _get_cobweb_texture() -> ImageTexture:
	if _cobweb_tex != null:
		return _cobweb_tex
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	# Draw delicate radial anchor strands + drooping concentric silk rings from top-left corner (0, 0)
	var spokes := 7
	for y in range(size):
		var v := float(y) / float(size - 1)
		for x in range(size):
			var u := float(x) / float(size - 1)
			var r := sqrt(u * u + v * v)
			if r > 0.96 or r < 0.03:
				continue
			var ang := atan2(v, u)  # 0..PI/2
			# Radial strands
			var spoke_f := ang / (PI * 0.5) * float(spokes)
			var spoke_dist := absf(spoke_f - roundf(spoke_f)) * r
			var radial_line := clampf(1.0 - spoke_dist * 42.0, 0.0, 1.0)
			# Concentric scalloped catenary silk rings
			var droop := 0.035 * sin((spoke_f - floorf(spoke_f)) * PI)
			var ring_f := (r + droop) * 7.5
			var ring_dist := absf(ring_f - roundf(ring_f))
			var ring_line := clampf(1.0 - ring_dist * 11.5, 0.0, 1.0) * clampf(1.0 - r * 0.45, 0.0, 1.0)
			# Soft dusty gossamer film near the anchor corner
			var film := clampf((0.55 - r) * 0.42, 0.0, 0.24)
			var fade := clampf((0.96 - r) * 4.5, 0.0, 1.0)
			var alpha := clampf((maxf(radial_line * 0.85, ring_line * 0.68) + film) * fade * 0.78, 0.0, 0.85)
			if alpha > 0.01:
				img.set_pixel(x, y, Color(0.84, 0.87, 0.90, alpha))
	_cobweb_tex = ImageTexture.create_from_image(img)
	return _cobweb_tex


static func _get_dust_texture() -> ImageTexture:
	if _dust_tex != null:
		return _dust_tex
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = 761
	noise.frequency = 0.075
	noise.fractal_octaves = 3
	var half := float(size) * 0.5
	for y in range(size):
		for x in range(size):
			var dx := (float(x) + 0.5 - half) / half
			var dy := (float(y) + 0.5 - half) / half
			var n := 0.5 + 0.5 * noise.get_noise_2d(float(x), float(y))
			var r := sqrt(dx * dx + dy * dy)
			var a := clampf((0.92 - r) * 1.4, 0.0, 1.0) * (0.35 + n * 0.65) * 0.36
			img.set_pixel(x, y, Color(0.76, 0.74, 0.68, a))
	_dust_tex = ImageTexture.create_from_image(img)
	return _dust_tex


static func _get_stream_texture() -> ImageTexture:
	if _stream_tex != null:
		return _stream_tex
	var w := 64
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = 733
	noise.frequency = 0.09
	noise.fractal_octaves = 2
	for y in range(h):
		var v := float(y) / float(h - 1)
		for x in range(w):
			var u := (float(x) / float(w - 1)) * 2.0 - 1.0
			var core := pow(maxf(0.0, 1.0 - u * u), 1.4)
			# Vertical foaming water streaks that tile cleanly when UV scrolls in Y
			var streak := 0.5 + 0.5 * noise.get_noise_2d(float(x) * 2.4, sin(v * TAU) * 8.0 + cos(v * TAU) * 8.0)
			var foam := clampf(core * (0.45 + streak * 0.75), 0.0, 1.0)
			var bright := lerpf(0.62, 0.98, clampf(streak * 1.15, 0.0, 1.0))
			img.set_pixel(x, y, Color(bright * 0.80, bright * 0.94, bright, foam * 0.88))
	_stream_tex = ImageTexture.create_from_image(img)
	return _stream_tex


static func _get_puddle_mask() -> ImageTexture:
	if _puddle_mask != null:
		return _puddle_mask
	var size := 96
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = 701
	noise.frequency = 0.045
	noise.fractal_octaves = 3
	var half := float(size) * 0.5
	for y in range(size):
		for x in range(size):
			var dx := (float(x) + 0.5 - half) / half
			var dy := (float(y) + 0.5 - half) / half
			var warp := noise.get_noise_2d(float(x), float(y)) * 0.28
			var r := sqrt(dx * dx + dy * dy) + warp
			var alpha := clampf((0.86 - r) * 3.8, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.14, 0.30, 0.38, alpha * 0.72))
	_puddle_mask = ImageTexture.create_from_image(img)
	return _puddle_mask


static func _get_water_normal() -> ImageTexture:
	if _water_normal != null:
		return _water_normal
	var size := 96
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = 709
	noise.frequency = 0.14
	noise.fractal_octaves = 2
	for y in range(size):
		for x in range(size):
			var h_l := noise.get_noise_2d(float(x - 1), float(y))
			var h_r := noise.get_noise_2d(float(x + 1), float(y))
			var h_u := noise.get_noise_2d(float(x), float(y - 1))
			var h_d := noise.get_noise_2d(float(x), float(y + 1))
			var n := Vector3((h_l - h_r) * 1.4, (h_u - h_d) * 1.4, 1.0).normalized()
			img.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
	_water_normal = ImageTexture.create_from_image(img)
	return _water_normal


static func _get_shaft_texture() -> ImageTexture:
	if _shaft_tex != null:
		return _shaft_tex
	var w := 64
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var v := float(y) / float(h - 1)  # 0 = top at window, 1 = bottom on floor
		var v_fade := sin(clampf(v, 0.0, 1.0) * PI * 0.92) * (1.0 - v * 0.35)
		for x in range(w):
			var u := (float(x) / float(w - 1)) * 2.0 - 1.0
			var h_fade := pow(maxf(0.0, 1.0 - u * u), 1.8)
			var a := clampf(v_fade * h_fade * 0.24, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.68, 0.84, 0.98, a))
	_shaft_tex = ImageTexture.create_from_image(img)
	return _shaft_tex


static func create_puddle(size_x: float, size_z: float) -> Node3D:
	## Shimmering shallow rainwater/cistern puddle hugging the flagstones with subtle ripple drift.
	var root := _RipplePuddle.new()
	var quad := PlaneMesh.new()
	quad.size = Vector2(size_x, size_z)
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.position.y = 0.018

	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = _get_puddle_mask()
	mat.albedo_color = Color(0.68, 0.92, 1.0, 0.92)
	mat.roughness = 0.04
	mat.metallic = 0.42
	mat.emission_enabled = true
	mat.emission = Color(0.10, 0.22, 0.30)
	mat.emission_energy_multiplier = 0.48
	mat.normal_enabled = true
	mat.normal_texture = _get_water_normal()
	mat.normal_scale = 0.48
	mat.uv1_scale = Vector3(1.0, 1.0, 1.0)
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mi.material_override = mat
	root.add_child(mi)
	root.mat = mat
	return root


static func create_wall_leak(spout_height: float, yaw_deg: float) -> Node3D:
	## Animated falling water cascade + falling droplet streaks + splash mist + glistening floor pool.
	## Local +Z is inward into the room (matching WallWaterSpout / North wall yaw=0, West wall yaw=90).
	var root := _WaterLeak.new()
	root.rotation_degrees.y = yaw_deg

	# Double-crossed falling water ribbons so the cascade reads crisply from every isometric camera angle!
	var smat := StandardMaterial3D.new()
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.albedo_texture = _get_stream_texture()
	smat.albedo_color = Color(0.76, 0.94, 1.0, 0.82)
	smat.roughness = 0.06
	smat.metallic = 0.18
	smat.emission_enabled = true
	smat.emission = Color(0.36, 0.68, 0.86)
	smat.emission_energy_multiplier = 0.72
	smat.normal_enabled = true
	smat.normal_texture = _get_water_normal()
	smat.normal_scale = 0.75
	smat.cull_mode = BaseMaterial3D.CULL_DISABLED
	smat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	root.stream_mat = smat

	for rot_y: float in [0.0, 52.0, -52.0]:
		var stream := MeshInstance3D.new()
		var pm := QuadMesh.new()
		pm.size = Vector2(0.42, spout_height)
		stream.mesh = pm
		stream.position = Vector3(0.0, spout_height * 0.5, 0.72)
		stream.rotation_degrees = Vector3(-7.0, rot_y, 0.0)
		stream.material_override = smat
		root.add_child(stream)

	# Falling water droplets pouring down from the spout lip into the pool
	var drops := GPUParticles3D.new()
	drops.amount = 16
	drops.lifetime = maxf(0.45, sqrt(maxf(0.5, spout_height) * 0.24))
	drops.preprocess = 0.6
	drops.position = Vector3(0.0, spout_height - 0.08, 0.58)
	var dmat := ParticleProcessMaterial.new()
	dmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	dmat.emission_box_extents = Vector3(0.14, 0.05, 0.06)
	dmat.direction = Vector3(0.0, -1.0, 0.22)
	dmat.spread = 12.0
	dmat.gravity = Vector3(0.0, -9.8, 0.0)
	dmat.initial_velocity_min = 0.8
	dmat.initial_velocity_max = 1.6
	var dquad := QuadMesh.new()
	dquad.size = Vector2(0.07, 0.28)
	var dqmat := StandardMaterial3D.new()
	dqmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dqmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dqmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dqmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	dqmat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	dqmat.albedo_color = Color(0.75, 0.94, 1.0, 0.65)
	dquad.material = dqmat
	drops.process_material = dmat
	drops.draw_pass_1 = dquad
	root.add_child(drops)

	# Splash mist spray bouncing off the impact puddle
	var spray := GPUParticles3D.new()
	spray.amount = 24
	spray.lifetime = 0.72
	spray.preprocess = 0.5
	spray.position = Vector3(0.0, 0.12, 0.90)
	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pmat.emission_sphere_radius = 0.30
	pmat.direction = Vector3(0.0, 1.0, 0.25)
	pmat.spread = 54.0
	pmat.gravity = Vector3(0.0, -3.8, 0.0)
	pmat.initial_velocity_min = 0.75
	pmat.initial_velocity_max = 1.65
	pmat.scale_min = 0.55
	pmat.scale_max = 1.15
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.32, 1.0])
	grad.colors = PackedColorArray([
		Color(0.75, 0.94, 1.0, 0.0),
		Color(0.75, 0.94, 1.0, 0.44),
		Color(0.54, 0.82, 0.96, 0.0),
	])
	var gtex := GradientTexture1D.new()
	gtex.gradient = grad
	pmat.color_ramp = gtex
	spray.process_material = pmat

	var qm := QuadMesh.new()
	qm.size = Vector2(0.48, 0.48)
	var qmat := StandardMaterial3D.new()
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	qmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qmat.vertex_color_use_as_albedo = true
	qmat.albedo_texture = CrystalHaze._get_haze_texture()
	qm.material = qmat
	spray.draw_pass_1 = qm
	root.add_child(spray)

	# Shimmering splash puddle pooling inward from the wall base
	var pool := create_puddle(2.9, 2.6)
	pool.position = Vector3(0.0, 0.0, 1.48)
	root.add_child(pool)
	return root


static func create_sky_shaft(yaw_deg: float, width: float = 2.4) -> Node3D:
	## Soft slanted pale overcast/moonlit mist shaft pouring inward through a broken castle wall.
	var root := Node3D.new()
	root.rotation_degrees.y = yaw_deg

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = _get_shaft_texture()
	mat.albedo_color = Color(0.74, 0.88, 1.0, 0.72)

	for offset_y in [-0.15, 0.15]:
		var beam := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(width, 5.4)
		beam.mesh = qm
		beam.material_override = mat
		beam.position = Vector3(0.0, 1.85, 1.75)
		beam.rotation_degrees = Vector3(-42.0, offset_y * 22.0, 0.0)
		root.add_child(beam)

	var spill := OmniLight3D.new()
	spill.light_color = Color(0.56, 0.74, 0.94)
	spill.light_energy = 1.45
	spill.omni_range = 7.5
	spill.omni_attenuation = 1.35
	spill.position = Vector3(0.0, 2.2, 1.9)
	root.add_child(spill)
	return root


static func create_cobweb(size: float, yaw_deg: float, tilt_deg: float = 16.0) -> Node3D:
	## Delicate lacy cobweb curtain draped across wall corners, archways, or ancient furniture!
	var root := Node3D.new()
	root.rotation_degrees.y = yaw_deg
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	mi.mesh = qm
	mi.rotation_degrees.x = tilt_deg
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_texture = _get_cobweb_texture()
	mat.albedo_color = Color(0.86, 0.90, 0.94, 0.74)
	mi.material_override = mat
	root.add_child(mi)
	return root


static func create_dust_patch(size_x: float, size_z: float) -> Node3D:
	## Soft accumulated chalk-dust drift clinging to quiet castle corners and abandoned furniture.
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(size_x, size_z)
	mi.mesh = pm
	mi.position.y = 0.015
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.roughness = 0.96
	mat.albedo_texture = _get_dust_texture()
	mat.albedo_color = Color(0.82, 0.80, 0.74, 0.85)
	mi.material_override = mat
	root.add_child(mi)
	return root


static func create_fountain_water() -> Node3D:
	## Shimmering octagonal basin water + gentle trickle overflowing from a RuinedFountain!
	var root := Node3D.new()
	var pool := create_puddle(2.25, 2.25)
	pool.position.y = 0.44
	root.add_child(pool)
	# Overflowing spill puddle on the flagstones beside the cracked basin wall
	var spill := create_puddle(2.3, 1.9)
	spill.position = Vector3(0.45, 0.0, 1.55)
	root.add_child(spill)
	# Gentle trickling stream down the pedestal column
	var leak := create_wall_leak(1.15, 0.0)
	leak.position = Vector3(0.0, 0.36, -0.45)
	leak.scale = Vector3(0.65, 1.0, 0.65)
	root.add_child(leak)
	return root


class _RipplePuddle extends Node3D:
	var mat: StandardMaterial3D
	func _process(delta: float) -> void:
		if mat != null:
			mat.uv1_offset.x = fmod(mat.uv1_offset.x + delta * 0.035, 1.0)
			mat.uv1_offset.y = fmod(mat.uv1_offset.y + delta * 0.022, 1.0)


class _WaterLeak extends Node3D:
	var stream_mat: StandardMaterial3D
	func _process(delta: float) -> void:
		if stream_mat != null:
			stream_mat.uv1_offset.y = fmod(stream_mat.uv1_offset.y - delta * 1.45, 1.0)
