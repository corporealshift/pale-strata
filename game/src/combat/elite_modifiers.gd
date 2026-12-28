class_name EliteModifiers
extends RefCounted
## Promotes enemies into named Elites. Modifiers and their numbers come from encounters.json;
## what each does in a fight is in EnemyStatus. Elites stay their own enemy kind, so kills
## still count for quests and the codex.

static func get_config() -> Dictionary:
	return DataLoader.encounters.get("elites", {})


## How many elites a floor gets: one from Floor 2, with a growing chance of a second.
static func roll_count(floor_number: int, rng: RandomNumberGenerator) -> int:
	if floor_number < int(get_config()["first_floor"]):
		return 0
	return 1 + int(rng.randf() < 0.2 * (floor_number - 1))


static func get_modifier_count(floor_number: int) -> int:
	return 2 if floor_number >= int(get_config()["two_modifiers_from_floor"]) else 1


## Works before or after the enemy enters the tree. Returns the ids it was given.
static func promote(enemy: Node3D, rng: RandomNumberGenerator, modifier_count: int = 1, forced: Array = []) -> Array[String]:
	var given: Array[String] = []
	if enemy == null or is_elite(enemy):
		return given
	var config := get_config()
	var base_name := String(CodexTracker.get_beast(DamageAffinities.get_enemy_kind(enemy)).get("name", "Husk"))
	# "Calcified Calcified Husk" would tell nobody anything.
	var pool: Array = config["modifiers"].filter(func(info: Dictionary) -> bool:
		return forced.has(info["id"]) if not forced.is_empty() else not base_name.contains(info["name"])
	)
	var status: EnemyStatus = enemy.get("status")
	var hp_mult := float(config["hp_mult"])
	var title: PackedStringArray = []
	var color := Color.WHITE
	for i in range(mini(forced.size() if not forced.is_empty() else modifier_count, pool.size())):
		var info: Dictionary = pool.pop_at(rng.randi_range(0, pool.size() - 1))
		status.modifiers[info["id"]] = info
		status.haste *= float(info.get("speed", 1.0))
		hp_mult *= float(info.get("hp_mult", 1.0))
		color = Color(String(info["color_hex"])) if i == 0 else color
		title.append(info["name"])
		given.append(info["id"])
	title.append(base_name)
	status.xp_mult *= float(config["xp_mult"])
	enemy.set_meta("is_elite", true)
	enemy.set_meta("elite_title", " ".join(title))

	enemy.set("damage_mult", float(enemy.get("damage_mult")) * float(config["damage_mult"]))
	enemy.set("hp_mult", float(enemy.get("hp_mult")) * hp_mult)
	if enemy.is_node_ready():
		enemy.set("_max_hp", float(enemy.get("_max_hp")) * hp_mult)
		enemy.set("_hp", float(enemy.get("_hp")) * hp_mult)
	enemy.scale = Vector3.ONE * float(config["scale"])
	status.overlay = make_rim_material(color, 0.9)
	if enemy.is_node_ready():
		_dress(enemy, color)
	else:
		enemy.ready.connect(_dress.bind(enemy, color), CONNECT_ONE_SHOT)
	return given


static func is_elite(enemy: Node) -> bool:
	return enemy != null and bool(enemy.get_meta("is_elite", false))


static func get_title(enemy: Node) -> String:
	return String(enemy.get_meta("elite_title", ""))


static func _dress(enemy: Node3D, color: Color) -> void:
	if enemy.has_method("_clear_hit_flash"):
		enemy.call("_clear_hit_flash")
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.82
	torus.outer_radius = 1.0
	torus.rings = 24
	torus.ring_segments = 6
	ring.mesh = torus
	ring.material_override = FloorInteractable3D.glow_material(Color(color, 0.78), 2.4)
	ring.position.y = 0.08
	enemy.add_child(ring)

	var label := Label3D.new()
	label.name = "EliteTitle"
	label.text = get_title(enemy)
	label.font_size = 34
	label.pixel_size = 0.0085
	# Gold for one modifier, cyan for two.
	label.modulate = Color(1.0, 0.84, 0.42) if (enemy.get("status") as EnemyStatus).modifiers.size() < 2 else Color(0.52, 0.94, 1.0)
	label.outline_size = 10
	label.outline_modulate = Color(0.04, 0.05, 0.07, 0.95)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position.y = 3.35
	enemy.add_child(label)
	enemy.connect("killed", func(_enemy: Node3D) -> void:
		ring.visible = false
		label.visible = false
	)


## A glow that hugs a model's outline, for elites, wards and bosses.
static func make_rim_material(color: Color, strength: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = _get_rim_shader()
	material.set_shader_parameter("tint", color)
	material.set_shader_parameter("strength", strength)
	return material


static var _rim_shader: Shader


static func _get_rim_shader() -> Shader:
	if _rim_shader == null:
		_rim_shader = Shader.new()
		_rim_shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color;
uniform float strength = 1.0;
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	ALBEDO = tint.rgb;
	ALPHA = clamp((0.07 + rim * 0.9) * strength, 0.0, 1.0);
}
"""
	return _rim_shader
