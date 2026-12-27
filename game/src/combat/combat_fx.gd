extends Node3D
class_name CombatFX
## Floating damage numbers (pooled) and hitstop. Hitstop is timed on the wall clock
## because it works by slowing Engine.time_scale.

enum Style { NORMAL, HEAVY, CRIT, HURT }

const POOL_SIZE: int = 24
const LIFETIME: float = 0.85
const HITSTOP_SCALE: float = 0.05

var _pool: Array[Label3D] = []
var _ages: PackedFloat32Array = PackedFloat32Array()
var _velocities: PackedVector3Array = PackedVector3Array()
var _base_scales: PackedFloat32Array = PackedFloat32Array()
var _next: int = 0
var _hitstop_until_ms: int = 0


func _ready() -> void:
	# Keeps running while the character modal pauses the game, so time_scale always recovers.
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in range(POOL_SIZE):
		var label := Label3D.new()
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.shaded = false
		label.double_sided = false
		label.pixel_size = 0.0085
		label.outline_size = 14
		label.render_priority = 10
		label.outline_render_priority = 9
		label.visible = false
		add_child(label)
		_pool.append(label)
	_ages.resize(POOL_SIZE)
	_velocities.resize(POOL_SIZE)
	_base_scales.resize(POOL_SIZE)


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func hitstop(seconds: float) -> void:
	_hitstop_until_ms = maxi(_hitstop_until_ms, Time.get_ticks_msec() + int(seconds * 1000.0))
	Engine.time_scale = HITSTOP_SCALE


func show_damage(world_pos: Vector3, amount: float, crit: bool, heavy: bool, affinity_tag: String = "") -> void:
	var style := Style.NORMAL
	if crit:
		style = Style.CRIT
	elif heavy:
		style = Style.HEAVY
	_spawn_number(world_pos, amount, style, affinity_tag)


func show_hurt(world_pos: Vector3, amount: float) -> void:
	_spawn_number(world_pos, amount, Style.HURT, "")


func _spawn_number(world_pos: Vector3, amount: float, style: Style, affinity_tag: String = "") -> void:
	var i := _next
	_next = (_next + 1) % POOL_SIZE
	var label := _pool[i]
	label.text = "%d" % maxi(1, roundi(amount))
	var color := Color(0.96, 0.94, 0.88)
	label.font_size = 46
	_base_scales[i] = 1.0
	match style:
		Style.HEAVY:
			color = Color(1.0, 0.62, 0.26)
			label.font_size = 64
			_base_scales[i] = 1.15
		Style.CRIT:
			label.text += "!"
			color = Color(1.0, 0.86, 0.28)
			label.font_size = 76
			_base_scales[i] = 1.25
		Style.HURT:
			label.text = "-" + label.text
			color = Color(1.0, 0.36, 0.34)
	if affinity_tag == "WEAK":
		label.text += " WEAK"
		if style == Style.NORMAL:
			color = Color(1.0, 0.78, 0.32)
			label.font_size = 56
			_base_scales[i] = 1.10
	elif affinity_tag == "RESIST":
		label.text += " RESIST"
		color = Color(0.62, 0.68, 0.78)
		label.font_size = 38
		_base_scales[i] = 0.88
	label.modulate = color
	label.outline_modulate = Color(0.05, 0.04, 0.05, 1.0)
	label.global_position = world_pos + Vector3(randf_range(-0.2, 0.2), randf_range(0.0, 0.3), 0.0)
	label.visible = true
	_ages[i] = 0.0
	# Alternate left and right so quick successive hits fan out instead of overlapping
	var side := 1.0 if i % 2 == 0 else -1.0
	_velocities[i] = Vector3(side * randf_range(1.2, 2.2), 2.6, 0.0)
	_animate(i)


func _process(delta: float) -> void:
	if _hitstop_until_ms > 0 and Time.get_ticks_msec() >= _hitstop_until_ms:
		_hitstop_until_ms = 0
		Engine.time_scale = 1.0
	if get_tree().paused:
		return
	for i in range(POOL_SIZE):
		if not _pool[i].visible:
			continue
		_ages[i] += delta
		if _ages[i] >= LIFETIME:
			_pool[i].visible = false
			continue
		_pool[i].position += _velocities[i] * delta
		_velocities[i] = _velocities[i] * maxf(0.0, 1.0 - 3.2 * delta)
		_animate(i)


func _animate(i: int) -> void:
	var t := _ages[i] / LIFETIME
	var pop := lerpf(1.5, 1.0, minf(1.0, t / 0.16))
	_pool[i].scale = Vector3.ONE * _base_scales[i] * pop
	var alpha := clampf((1.0 - t) / 0.35, 0.0, 1.0)
	_pool[i].modulate.a = alpha
	_pool[i].outline_modulate.a = alpha
