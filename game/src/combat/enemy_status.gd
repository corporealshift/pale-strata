class_name EnemyStatus
extends Node
## Everything temporary or special about one enemy: slows, sundered armor, bleeding,
## staggering, and what its elite modifiers do. Every enemy owns one as `status` and asks it
## for its speed, for how much a hit hurts, and to deliver its own blows.

const STAGGER_SECONDS: float = 1.6
const BLEED_TICK: float = 0.5
## Bosses shrug off most of a slow.
const BOSS_SLOW: float = 0.35

## Elite modifier definitions from encounters.json, by id. See EliteModifiers.
var modifiers: Dictionary = {}
var xp_mult: float = 1.0
## Fixed speed bonus from elite modifiers and the floor's anomaly.
var haste: float = 1.0
## Extra damage taken per damage type, e.g. a boss with its core exposed.
var weak_to: Dictionary = {}
## Drawn over the meshes whenever no hit flash is showing.
var overlay: Material = null
var ward_up: bool = false

var _enemy: Node3D
var _slow: float = 0.0
var _slow_left: float = 0.0
var _sunder: float = 0.0
var _sunder_left: float = 0.0
var _stagger_left: float = 0.0
var _bleed_per_second: float = 0.0
var _bleed_left: float = 0.0
var _bleed_tick: float = 0.0
var _heavy_hits: int = 0
var _ward_hits: int = 0
var _ward_timer: float = 0.0
var _ward_shell: MeshInstance3D
var _shock_timer: float = 3.0
var _shock_ring: MeshInstance3D


func _enter_tree() -> void:
	_enemy = get_parent() as Node3D


func _physics_process(delta: float) -> void:
	_slow_left = maxf(0.0, _slow_left - delta)
	_sunder_left = maxf(0.0, _sunder_left - delta)
	_stagger_left = maxf(0.0, _stagger_left - delta)
	if not _enemy.call("is_alive"):
		_hide_effects()
		set_physics_process(false)
		return
	_update_bleed(delta)
	if modifiers.has("harmonic_ward"):
		_update_ward(delta)
	if modifiers.has("earthshaker"):
		_update_shock(delta)


# --- What the enemy asks -------------------------------------------------------------------

func get_move_mult() -> float:
	return haste * (1.0 - _slow if _slow_left > 0.0 else 1.0)


## How fast attacks and recoveries run. Slows weigh half as much here as on the legs.
func get_tempo() -> float:
	var tempo := haste * (1.0 - _slow * 0.5 if _slow_left > 0.0 else 1.0)
	var player := _enemy.get("_anim_player") as AnimationPlayer
	if player != null:
		player.speed_scale = tempo
	return tempo


## The damage that gets through. `interrupt` is whether the hit was heavy.
func take_hit(amount: float, interrupt: bool) -> float:
	if interrupt:
		_heavy_hits += 1
	var result := amount * (1.0 + get_sunder())
	if interrupt and staggers():
		_stagger_left = STAGGER_SECONDS
	return result


## Whether the latest heavy hit breaks this enemy's stance.
func staggers() -> bool:
	return not modifiers.has("calcified") or _heavy_hits % int(modifiers["calcified"]["hits_per_stagger"]) == 0


## Deals damage to the player and drinks from it if this enemy leeches.
func strike(player: Player3D, damage: float) -> void:
	var before := GameState.health
	player.take_damage(damage)
	if modifiers.has("leeching") and _enemy.call("is_alive"):
		heal((before - GameState.health) * float(modifiers["leeching"]["leech"]))


# --- What the player does to it ------------------------------------------------------------

func is_boss() -> bool:
	return _enemy is StratumGuardian3D


func apply_slow(amount: float, seconds: float) -> void:
	var strength := amount * (BOSS_SLOW if is_boss() else 1.0)
	_slow = maxf(strength, _slow if _slow_left > 0.0 else 0.0)
	_slow_left = maxf(_slow_left, seconds)


func is_slowed() -> bool:
	return _slow_left > 0.0


## Armor sunder: extra damage taken from everything.
func apply_sunder(amount: float, seconds: float) -> void:
	_sunder = maxf(amount, get_sunder())
	_sunder_left = maxf(_sunder_left, seconds)


func get_sunder() -> float:
	return _sunder if _sunder_left > 0.0 else 0.0


func apply_bleed(total: float, seconds: float) -> void:
	_bleed_per_second = maxf(total / seconds, _bleed_per_second if _bleed_left > 0.0 else 0.0)
	_bleed_left = maxf(_bleed_left, seconds)


func is_bleeding() -> bool:
	return _bleed_left > 0.0


func is_staggered() -> bool:
	return _stagger_left > 0.0


func get_health_ratio() -> float:
	return float(_enemy.get("_hp")) / maxf(1.0, float(_enemy.get("_max_hp")))


## Drags it so that it comes to rest `distance` metres along `dir`. Bosses do not budge.
func shove(dir: Vector3, distance: float) -> void:
	if not is_boss():
		# Knockback fades by 16 m/s every second, so v^2 / 32 metres are covered.
		_enemy.set("_knockback_vel", dir * sqrt(32.0 * maxf(0.0, distance)))


## Damage multiplier for one damage type. Harmonic strikes also crack a ward.
func get_type_mult(damage_type: String) -> float:
	var mult := float(weak_to.get(damage_type, 1.0))
	if ward_up and damage_type != "harmonic":
		mult *= float(modifiers["harmonic_ward"]["ward_mult"])
	return mult


func chip_ward(damage_type: String) -> void:
	if not ward_up:
		return
	_ward_hits -= 3 if damage_type == "harmonic" else 1
	if _ward_hits <= 0:
		ward_up = false
		_ward_timer = float(modifiers["harmonic_ward"]["ward_down_seconds"])
		_stagger_left = STAGGER_SECONDS
		_ward_shell.visible = false
		AudioManager.play_sfx("hit_crit", 0.05, -2.0, 100)
		CombatVFX3D.spawn_hit_burst(_enemy.get_parent(), _enemy.global_position + Vector3(0.0, 1.4, 0.0), Color(0.4, 0.95, 1.0), true)


func heal(amount: float) -> void:
	if amount <= 0.0:
		return
	_enemy.set("_hp", minf(float(_enemy.get("_max_hp")), float(_enemy.get("_hp")) + amount))
	if _enemy.has_method("_update_hp_bar"):
		_enemy.call("_update_hp_bar")


# --- Over time -----------------------------------------------------------------------------

func _update_bleed(delta: float) -> void:
	if _bleed_left <= 0.0:
		return
	_bleed_left -= delta
	_bleed_tick += delta
	if _bleed_tick >= BLEED_TICK:
		_bleed_tick -= BLEED_TICK
		CombatVFX3D.spawn_hit_burst(_enemy.get_parent(), _enemy.global_position + Vector3(0.0, 1.1, 0.0), Color(0.86, 0.30, 0.26), false)
		_enemy.call("take_damage", _bleed_per_second * BLEED_TICK, Vector3.ZERO, Color(0.86, 0.30, 0.26), false)
		var player := _enemy.get("target_player") as Player3D
		if not _enemy.call("is_alive") and is_instance_valid(player):
			player.effects.report_bleed_kill(_enemy)


func _update_ward(delta: float) -> void:
	if ward_up:
		_ward_shell.rotate_y(delta * 0.9)
		return
	_ward_timer -= delta
	if _ward_timer > 0.0:
		return
	ward_up = true
	_ward_hits = int(modifiers["harmonic_ward"]["ward_hits"])
	if _ward_shell == null:
		_ward_shell = MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 1.05
		sphere.height = 2.7
		sphere.radial_segments = 8
		sphere.rings = 4
		_ward_shell.mesh = sphere
		_ward_shell.material_override = EliteModifiers.make_rim_material(Color(0.26, 0.90, 1.0), 1.4)
		_ward_shell.position.y = 1.3
		_ward_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_enemy.add_child(_ward_shell)
	_ward_shell.visible = true


func _update_shock(delta: float) -> void:
	var player := _enemy.get("target_player") as Player3D
	if not is_instance_valid(player):
		return
	var info: Dictionary = modifiers["earthshaker"]
	var radius := float(info["shock_radius"])
	var offset := player.global_position - _enemy.global_position
	offset.y = 0.0
	_shock_timer -= delta * haste
	if _shock_ring == null:
		if _shock_timer <= 0.0 and offset.length() <= radius + 1.5 and player.is_alive():
			_shock_timer = float(info["shock_windup"])
			_shock_ring = MeshInstance3D.new()
			var disc := CylinderMesh.new()
			disc.top_radius = radius
			disc.bottom_radius = radius
			disc.height = 0.04
			_shock_ring.mesh = disc
			_shock_ring.material_override = FloorInteractable3D.glow_material(Color(1.0, 0.62, 0.20, 0.34), 1.2)
			_shock_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Stays where the warning appeared, so stepping out of it always works.
			_enemy.get_parent().add_child(_shock_ring)
			_shock_ring.global_position = Vector3(_enemy.global_position.x, 0.07, _enemy.global_position.z)
			AudioManager.play_sfx("husk_creak", 0.05, -4.0, 200)
		return
	var progress := 1.0 - clampf(_shock_timer / float(info["shock_windup"]), 0.0, 1.0)
	_shock_ring.scale = Vector3(lerpf(0.25, 1.0, progress), 1.0, lerpf(0.25, 1.0, progress))
	if _shock_timer > 0.0:
		return
	var center := _shock_ring.global_position
	_hide_effects()
	_shock_timer = float(info["shock_every"])
	CombatVFX3D.spawn_self_pulse(_enemy.get_parent(), center, radius, Color(1.0, 0.74, 0.28))
	AudioManager.play_sfx("seismic_slam", 0.05, -4.0, 100)
	if Vector2(player.global_position.x - center.x, player.global_position.z - center.z).length() <= radius:
		strike(player, float(info["shock_damage"]) * float(_enemy.get("damage_mult")))


func _hide_effects() -> void:
	if is_instance_valid(_shock_ring):
		_shock_ring.queue_free()
	_shock_ring = null
	if _ward_shell != null:
		_ward_shell.visible = false


func _exit_tree() -> void:
	_hide_effects()
