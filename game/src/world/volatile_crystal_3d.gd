class_name VolatileCrystal3D
extends BreakableProp3D
## Unstable glowing magma-amber crystal node found in deeper strata rooms.
## Strike it with any weapon or skill to trigger a violent tectonic shockwave
## blasting all nearby enemies for massive stagger & AoE damage (and chain-detonating
## adjacent volatile crystals!).

const BLAST_RADIUS: float = 5.4

var floor_level: int = 1
var _light: OmniLight3D
var _pulse_time: float = 0.0


func setup_volatile(visual_mesh: Node3D, p_floor_level: int) -> void:
	floor_level = maxi(1, p_floor_level)
	setup(visual_mesh, "volatile_crystal")

	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.46, 0.14)
	_light.light_energy = 2.4
	_light.omni_range = 7.2
	_light.omni_attenuation = 1.3
	_light.position = Vector3(0.0, 1.0, 0.0)
	add_child(_light)


func _process(delta: float) -> void:
	if _broken or _light == null:
		return
	_pulse_time += delta
	_light.light_energy = 2.2 + sin(_pulse_time * 5.2) * 0.65


func shatter(world_parent: Node, push_dir: Vector3, _heavy: bool) -> void:
	if _broken:
		return
	_broken = true
	remove_from_group("breakables")
	if _collider != null:
		_collider.set_deferred("disabled", true)
	if _visual != null:
		_visual.visible = false
	if _light != null:
		_light.visible = false

	var blast_pos := global_position
	var col := Color(1.0, 0.48, 0.14)
	CombatVFX3D.spawn_skill_vfx(world_parent, "self", blast_pos, push_dir, BLAST_RADIUS, col, true)
	CombatVFX3D.spawn_hit_burst(world_parent, blast_pos + Vector3(0.0, 1.0, 0.0), col, true)
	AudioManager.play_sfx("seismic_slam", 0.12, -1.0, 70)

	# Blast every live enemy inside the shockwave radius!
	var blast_dmg := 68.0 + float(floor_level) * 20.0
	var floor_node := get_parent() as StratumFloor
	if floor_node != null:
		for enemy in floor_node.enemies:
			if not is_instance_valid(enemy) or not enemy.has_method("is_alive") or not enemy.call("is_alive"):
				continue
			var dvec := enemy.global_position - blast_pos
			dvec.y = 0.0
			var dist := dvec.length()
			if dist <= BLAST_RADIUS:
				var falloff := lerpf(1.0, 0.55, clampf(dist / BLAST_RADIUS, 0.0, 1.0))
				var knock := (dvec.normalized() if dist > 0.05 else Vector3.FORWARD) * 6.5
				enemy.call("take_damage", blast_dmg * falloff, knock, col, true)
				CombatVFX3D.spawn_hit_burst(world_parent, enemy.global_position + Vector3(0.0, 1.2, 0.0), col, true)

	# Chain-detonate any other volatile crystals caught in the blast!
	var tree := get_tree()
	if tree != null:
		for node in tree.get_nodes_in_group("breakables"):
			var other := node as VolatileCrystal3D
			if other != null and other != self and not other._broken and other.global_position.distance_to(blast_pos) <= BLAST_RADIUS:
				other.shatter.call_deferred(world_parent, (other.global_position - blast_pos).normalized(), true)

	get_tree().create_timer(0.18, false).timeout.connect(queue_free)
