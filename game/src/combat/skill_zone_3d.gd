class_name SkillZone3D
extends Node3D
## Something a skill leaves standing on the floor.
##   mine       arms, then blows up when an enemy comes close or time runs out
##   pillar     sends out `count` shockwaves spread over its lifetime
##   implosion  drags enemies in, then bursts
##   beacon     zaps the nearest enemy and feeds the player energy while they stand near it

const ARM_SECONDS: float = 0.4
const MINE_TRIGGER: float = 1.9
const ZAP_EVERY: float = 0.7
const BEACON_FEED_RADIUS: float = 5.5
const STONE := Color(0.70, 0.62, 0.52)

var effects: SkillEffects
var cast: SkillEffects.Cast
var kind: String = "mine"
var radius: float = 3.0
var seconds: float = 3.0
var count: int = 1
var mult: float = 1.0

var _age: float = 0.0
var _pulses_done: int = 0
var _tick: float = 0.0
var _feed: float = 0.0
var _body: MeshInstance3D
var _ring: MeshInstance3D


func _ready() -> void:
	add_to_group("skill_zones")
	match kind:
		"mine":
			var shell := SphereMesh.new()
			shell.radius = 0.26
			shell.height = 0.34
			shell.radial_segments = 8
			shell.rings = 4
			_body = _add(shell, 0.16, _glow(cast.color, 1.2))
			if GameState.get_skill_modifier(cast.skill_id, "instant_arm") > 0.0:
				_age = ARM_SECONDS
		"pillar":
			var spar := CylinderMesh.new()
			spar.top_radius = 0.10
			spar.bottom_radius = 0.52
			spar.height = 2.3
			spar.radial_segments = 6
			_body = _add(spar, 1.0, CombatVFX3D._get_limestone_mat(cast.color))
			AudioManager.play_sfx("hit_stone", 0.06, -1.0, 100)
			CombatVFX3D.spawn_hit_burst(get_parent(), global_position + Vector3(0.0, 0.4, 0.0), STONE, true)
		"implosion":
			var core := SphereMesh.new()
			core.radius = 0.42
			core.height = 0.84
			_body = _add(core, 1.0, _glow(cast.color, 3.0))
			CombatVFX3D.spawn_self_pulse(get_parent(), global_position, radius, cast.color)
			for enemy in effects.get_living(global_position, radius):
				(enemy.get("status") as EnemyStatus).apply_slow(0.45, 2.5)
			effects.pull(global_position, radius)
		"beacon":
			var obelisk := PrismMesh.new()
			obelisk.size = Vector3(0.62, 2.5, 0.62)
			_body = _add(obelisk, 1.25, _glow(cast.color, 1.6))
			var light := OmniLight3D.new()
			light.light_color = cast.color
			light.light_energy = 1.6
			light.omni_range = 5.0
			light.position.y = 1.8
			add_child(light)
			AudioManager.play_sfx("skill_cast_crystal", 0.05, -2.0, 100)
	_ring = _add(_make_ring(), 0.05, _glow(Color(cast.color, 0.30), 0.9))
	if kind == "beacon":
		_ring.scale = Vector3.ONE * (BEACON_FEED_RADIUS / radius)


func _make_ring() -> TorusMesh:
	var ring := TorusMesh.new()
	ring.inner_radius = radius - 0.08
	ring.outer_radius = radius
	ring.rings = 32
	ring.ring_segments = 4
	return ring


func _add(mesh: Mesh, height: float, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position.y = height
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


static func _glow(color: Color, energy: float) -> StandardMaterial3D:
	return FloorInteractable3D.glow_material(color, energy)


func _physics_process(delta: float) -> void:
	_age += delta
	match kind:
		"mine":
			_body.scale = Vector3.ONE * (1.0 + 0.18 * sin(_age * 18.0))
			if _age >= seconds or (_age >= ARM_SECONDS and effects.get_nearest(global_position, MINE_TRIGGER) != null):
				_burst(0.25, 5.0)
				queue_free()
		"pillar":
			if _age >= seconds / count * (_pulses_done + 0.35):
				_pulses_done += 1
				_burst(0.0, 2.0)
				if _pulses_done >= count:
					queue_free()
		"implosion":
			_body.scale = Vector3.ONE * lerpf(1.0, 0.25, clampf(_age / seconds, 0.0, 1.0))
			if _age >= seconds:
				_burst(0.0, 3.0)
				queue_free()
		"beacon":
			_body.rotate_y(delta * 1.6)
			_update_beacon(delta)
			if _age >= seconds:
				queue_free()


func _burst(crit_bonus: float, push: float) -> void:
	var sharp := kind == "mine"
	CombatVFX3D.spawn_self_pulse(get_parent(), global_position, radius, cast.color)
	if kind != "implosion":
		CombatVFX3D.spawn_ground_scorch(get_parent(), global_position, radius * 0.7, cast.color)
	CombatVFX3D.spawn_hit_burst(get_parent(), global_position + Vector3(0.0, 0.6, 0.0), cast.color, true)
	AudioManager.play_sfx("seismic_slam" if kind != "implosion" else "skill_cast_crystal", 0.08, -4.0, 80)
	effects.player.screen_shake_requested.emit(0.16)
	BreakableProp3D.check_skill_impact(get_parent(), "self", global_position, Vector3.FORWARD, radius * 0.8, false)
	effects.strike_around(global_position, radius, cast, {"mult": mult, "crit_bonus": crit_bonus if sharp else 0.0, "heavy": kind != "mine", "push": push})


func _update_beacon(delta: float) -> void:
	_tick -= delta
	_feed -= delta
	if _feed <= 0.0 and effects.player.global_position.distance_to(global_position) <= BEACON_FEED_RADIUS:
		_feed = 0.5
		GameState.apply_stacking_buff("tuning_spire", "Tuning Spire", 0.8, [{"key": "energy_regen_pct", "value": 0.2}], 1, 1)
	if _tick > 0.0:
		return
	var target := effects.get_nearest(global_position, radius)
	if target == null:
		return
	_tick = ZAP_EVERY
	CombatVFX3D.spawn_arc(get_parent(), global_position + Vector3(0.0, 2.4, 0.0), target.global_position + Vector3(0.0, 1.2, 0.0), cast.color)
	AudioManager.play_sfx("skill_cast_crystal", 0.14, -12.0, 90)
	effects.strike(target, cast, {"mult": mult})
