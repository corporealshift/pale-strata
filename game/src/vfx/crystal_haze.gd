class_name CrystalHaze
extends RefCounted
## Procedural soft-cloud phosphor-cyan crystal haze emitter for Calcified Husks
## and Stratum I Quartz Clusters (matches pale_strata_visual_target.jpg atmospheric mist).

static var _haze_tex: ImageTexture = null


static func _get_haze_texture() -> ImageTexture:
	if _haze_tex != null:
		return _haze_tex

	var size := 96
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = 417
	noise.frequency = 0.055
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3

	var half := float(size) * 0.5
	for y in range(size):
		for x in range(size):
			var dx := (float(x) + 0.5 - half) / half
			var dy := (float(y) + 0.5 - half) / half
			var r2 := dx * dx + dy * dy
			if r2 >= 1.0:
				img.set_pixel(x, y, Color(0.32, 0.90, 1.0, 0.0))
				continue
			# Smooth radial puff falloff modulated by soft FBM smoke wisps
			var radial := pow(1.0 - r2, 2.2)
			var n := 0.58 + 0.42 * noise.get_noise_2d(float(x), float(y))
			var alpha := clampf(radial * n, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.55, 0.95, 1.0, alpha))

	_haze_tex = ImageTexture.create_from_image(img)
	return _haze_tex


static func create_husk_haze() -> GPUParticles3D:
	## Billowing ghostly cyan mineral haze rising from the Calcified Husk's crystal
	## shoulders, cracked ribcage, and forearms (trails gently in world space!).
	var p := GPUParticles3D.new()
	p.name = "CrystalHaze"
	p.amount = 22
	p.lifetime = 1.65
	p.preprocess = 1.1
	p.local_coords = false
	p.position = Vector3(0.0, 1.18, 0.06)

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(0.55, 0.42, 0.28)
	pmat.direction = Vector3(0.0, 1.0, 0.0)
	pmat.spread = 42.0
	pmat.gravity = Vector3(0.0, 0.20, 0.0)
	pmat.initial_velocity_min = 0.12
	pmat.initial_velocity_max = 0.36
	pmat.damping_min = 0.25
	pmat.damping_max = 0.50
	pmat.angular_velocity_min = -24.0
	pmat.angular_velocity_max = 24.0
	pmat.scale_min = 0.55
	pmat.scale_max = 1.15

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 0.72, 1.0])
	grad.colors = PackedColorArray([
		Color(0.24, 0.84, 1.0, 0.0),
		Color(0.26, 0.86, 1.0, 0.17),
		Color(0.18, 0.70, 0.90, 0.08),
		Color(0.14, 0.55, 0.78, 0.0),
	])
	var grad_tex := GradientTexture1D.new()
	grad_tex.gradient = grad
	pmat.color_ramp = grad_tex
	p.process_material = pmat

	var quad := QuadMesh.new()
	quad.size = Vector2(0.88, 0.88)
	var qmat := StandardMaterial3D.new()
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	qmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qmat.vertex_color_use_as_albedo = true
	qmat.albedo_texture = _get_haze_texture()
	quad.material = qmat
	p.draw_pass_1 = quad
	return p


static func create_cluster_haze() -> GPUParticles3D:
	## Soft luminous phosphor-cyan mineral mist drifting around environment Quartz Clusters.
	var p := GPUParticles3D.new()
	p.name = "QuartzHaze"
	p.amount = 14
	p.lifetime = 2.4
	p.preprocess = 1.5
	p.position = Vector3(0.0, 0.62, 0.0)

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pmat.emission_sphere_radius = 0.42
	pmat.direction = Vector3(0.0, 1.0, 0.0)
	pmat.spread = 32.0
	pmat.gravity = Vector3(0.0, 0.14, 0.0)
	pmat.initial_velocity_min = 0.08
	pmat.initial_velocity_max = 0.24
	pmat.scale_min = 0.75
	pmat.scale_max = 1.45

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.30, 0.75, 1.0])
	grad.colors = PackedColorArray([
		Color(0.30, 0.90, 1.0, 0.0),
		Color(0.32, 0.92, 1.0, 0.24),
		Color(0.22, 0.78, 0.94, 0.12),
		Color(0.16, 0.62, 0.82, 0.0),
	])
	var grad_tex := GradientTexture1D.new()
	grad_tex.gradient = grad
	pmat.color_ramp = grad_tex
	p.process_material = pmat

	var quad := QuadMesh.new()
	quad.size = Vector2(1.15, 1.15)
	var qmat := StandardMaterial3D.new()
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	qmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qmat.vertex_color_use_as_albedo = true
	qmat.albedo_texture = _get_haze_texture()
	quad.material = qmat
	p.draw_pass_1 = quad
	return p
