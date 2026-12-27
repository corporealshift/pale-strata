class_name WorldParticles
extends RefCounted
## Lightweight GPU particle atmospheres for Chalkhead Town, The Pale Shelf Overworld,
## and Underground Strata (chimney smoke, forge sparks, sunlit wind pollen, cavern spores).


static func create_chimney_smoke() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 22
	p.lifetime = 3.8
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.25
	pm.direction = Vector3(0.28, 1.0, 0.15).normalized()
	pm.spread = 14.0
	pm.gravity = Vector3(0.08, 0.14, 0.05)
	pm.initial_velocity_min = 0.45
	pm.initial_velocity_max = 0.85
	pm.scale_min = 0.45
	pm.scale_max = 1.25
	pm.color = Color(0.76, 0.74, 0.72, 0.26)
	p.process_material = pm
	p.draw_pass_1 = _make_soft_quad(0.55)
	return p


static func create_forge_sparks(tint: Color = Color(1.0, 0.68, 0.24)) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 26
	p.lifetime = 1.6
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.35
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 38.0
	pm.gravity = Vector3(0.0, 0.35, 0.0)
	pm.initial_velocity_min = 0.65
	pm.initial_velocity_max = 1.45
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	pm.color = Color(tint.r, tint.g, tint.b, 0.92)
	p.process_material = pm
	p.draw_pass_1 = _make_glow_quad(0.09, tint, 3.2)
	return p


static func create_surface_pollen() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 75
	p.lifetime = 6.0
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(16.0, 3.2, 16.0)
	pm.direction = Vector3(1.0, 0.05, 0.35).normalized()
	pm.spread = 22.0
	pm.gravity = Vector3(0.0, -0.02, 0.0)
	pm.initial_velocity_min = 0.45
	pm.initial_velocity_max = 1.10
	pm.color = Color(0.98, 0.92, 0.74, 0.45)
	p.process_material = pm
	p.draw_pass_1 = _make_soft_quad(0.08)
	return p


static func create_dungeon_spores(tint: Color) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 42
	p.lifetime = 5.2
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(6.5, 2.4, 6.5)
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 45.0
	pm.gravity = Vector3(0.0, 0.04, 0.0)
	pm.initial_velocity_min = 0.08
	pm.initial_velocity_max = 0.25
	pm.color = Color(tint.r, tint.g, tint.b, 0.72)
	p.process_material = pm
	p.draw_pass_1 = _make_glow_quad(0.09, tint, 2.6)
	return p


static func _make_soft_quad(sz: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(sz, sz)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	q.material = m
	return q


static func _make_glow_quad(sz: float, col: Color, energy: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(sz, sz)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(col.r, col.g, col.b, 0.85)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	q.material = m
	return q
