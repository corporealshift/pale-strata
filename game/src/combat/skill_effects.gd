class_name SkillEffects
extends Node
## Everything a skill does beyond its basic swing, and everything feats add to it. The player
## owns one. Three things live here:
##   strike()   one hit on one enemy, with crits, affinities and what the hit leaves behind
##   perform()  skills with an "effect" block in skills.json: charges, chains, zones, mines ...
##   feats      "triggers" and "fusions" in perks.json, which run the effects in run_effect()
##
## A Cast follows a skill from button press to its last delayed hit, so XP is given once and
## feats know where a hit came from. Hits caused by feats are marked `proc` and never cause
## "hit", "crit" or "cast" triggers themselves, only kills, and those have cooldowns.

class Cast extends RefCounted:
	var skill_id: String = ""
	var dir: Vector3 = Vector3.FORWARD
	var color: Color = Color.WHITE
	## Energy the player had, as a part of the maximum, before paying
	var energy_ratio: float = 0.0
	var energy_cost: float = 0.0
	var sure_crit: bool = false
	var learned: bool = false
	var proc: bool = false
	var hits: int = 0
	var damage: float = 0.0
	var crits: int = 0
	## Where the action is: the last enemy struck, or the point aimed at
	var focus: Vector3 = Vector3.ZERO
	var fusions: Array[Dictionary] = []
	## Trigger rules that already fired for this cast
	var fired: Array = []


const TRIGGER_EVENTS: Array[String] = [
	"cast", "hit", "crit", "kill", "stagger", "dash", "guard", "guarded_hit", "hurt", "ward_break",
]
const EFFECT_TYPES: Array[String] = [
	"nova", "chain", "bolts", "mines", "pull", "pillar", "beacon",
	"refund", "cooldowns", "buff", "ward", "invuln", "next_crit", "gold",
]
## "effect" types of skills.json
const SKILL_EFFECTS: Array[String] = ["charge", "chain", "implosion", "pillar", "beacon", "mine", "vault", "barrage"]
const SLOW_SECONDS: float = 2.5
const SUNDER_SECONDS: float = 5.0
const BLEED_SECONDS: float = 3.0
const FUSION_WINDOW: float = 3.0

var player: Player3D
## Blows that will be swallowed whole
var ward_hits: int = 0

var _clock: float = 0.0
## skill id -> clock of its last cast
var _last_cast: Dictionary = {}
var _cast_count: int = 0
## rule key -> clock when it may fire again
var _ready_at: Dictionary = {}
var _next_crit: bool = false
var _charge: Cast
var _charge_hit: Array[Node3D] = []
var _zones: Array[SkillZone3D] = []


func _physics_process(delta: float) -> void:
	_clock += delta
	if _charge != null:
		_update_charge()


## For a new floor: nothing planted on the last one follows.
func reset() -> void:
	for zone in _zones:
		if is_instance_valid(zone):
			zone.queue_free()
	_zones.clear()
	_charge = null
	_last_cast.clear()
	_next_crit = false
	ward_hits = 0


# --- Casts ---------------------------------------------------------------------------------

func begin_cast(skill_id: String, dir: Vector3, color: Color, energy_ratio: float, energy_cost: float) -> Cast:
	var cast := Cast.new()
	cast.skill_id = skill_id
	cast.dir = dir
	cast.color = color
	cast.energy_ratio = energy_ratio
	cast.energy_cost = energy_cost
	cast.sure_crit = _next_crit
	cast.focus = player.global_position + dir * 2.0
	_next_crit = false
	_cast_count += 1
	for rule: Dictionary in GameState.get_feat_rules("fusions"):
		if _matches(rule["then"], skill_id) and _was_cast_recently(rule["first"], skill_id):
			cast.fusions.append(rule)
	_last_cast[skill_id] = _clock
	return cast


## `what` is a skill id, or a tag that many skills share.
static func _matches(what: String, skill_id: String) -> bool:
	return what == skill_id or DataLoader.get_skill_def(skill_id).get("tags", []).has(what)


func _was_cast_recently(what: String, except: String) -> bool:
	for skill_id: String in _last_cast:
		if skill_id != except and _matches(what, skill_id) and _clock - float(_last_cast[skill_id]) <= FUSION_WINDOW:
			return true
	return false


## Call once the skill's own impact is done.
func finish_cast(cast: Cast) -> void:
	var sdef := DataLoader.get_skill_def(cast.skill_id)
	for rule in cast.fusions:
		player.skill_cast_feedback.emit("%s!" % rule["name"], Color(1.0, 0.86, 0.46))
		AudioManager.play_sfx("crucible_transmute", 0.05, -5.0, 100)
		for effect: Dictionary in rule["effects"]:
			run_effect(effect, cast, int(rule["rank"]))
	fire("cast", cast)
	if sdef.has("guard"):
		fire("guard", cast)
	if sdef.has("dash") or String(sdef.get("effect", {}).get("type", "")) in ["charge", "vault"]:
		fire("dash", cast)
	var echo := GameState.get_skill_modifier(cast.skill_id, "echo")
	if echo > 0.0:
		run_effect({"type": "nova", "damage": echo, "radius": 3.4, "at": "target", "delay": 0.32}, cast, 1)


## Hits one enemy with a skill. Options: mult, crit_bonus, heavy, knock (Vector3), slow, sunder,
## bleed. Returns { amount, crit, tag }.
func strike(enemy: Node3D, cast: Cast, options: Dictionary = {}) -> Dictionary:
	var sdef := DataLoader.get_skill_def(cast.skill_id)
	var status: EnemyStatus = enemy.get("status")
	var on_hit: Dictionary = {} if cast.proc else sdef.get("on_hit", {})
	var heavy := bool(options.get("heavy", false))
	var crit_bonus := float(options.get("crit_bonus", 0.0)) + float(sdef.get("crit_bonus", 0.0))
	var roll := GameState.roll_skill_hit(cast.skill_id, crit_bonus, cast.sure_crit)
	var affinity := DamageAffinities.evaluate(cast.skill_id, enemy)
	var amount := float(roll["amount"]) * float(affinity["mult"]) * float(options.get("mult", 1.0))
	if status.is_staggered() or status.get_health_ratio() < 0.5:
		amount *= 1.0 + float(sdef.get("execute", 0.0)) + GameState.get_skill_modifier(cast.skill_id, "execute_pct")
	var crit: bool = roll["crit"]
	cast.hits += 1
	cast.damage += amount
	cast.crits += int(crit)
	cast.focus = enemy.global_position

	player.hit_landed.emit(enemy.global_position + Vector3(0.0, 2.1, 0.0), amount * (1.0 + status.get_sunder()), crit, heavy, affinity["tag"])
	CombatVFX3D.spawn_hit_burst(player.get_parent(), enemy.global_position + Vector3(0.0, 1.3, 0.0), cast.color, heavy or crit or affinity["tag"] == "WEAK")
	status.chip_ward(affinity["type"])
	var was_staggered := status.is_staggered()
	enemy.call("take_damage", amount, options.get("knock", Vector3.ZERO), cast.color, heavy)
	GameState.register_hit(cast.skill_id)
	if not cast.learned and not cast.proc:
		cast.learned = true
		GameState.record_skill_use(cast.skill_id)

	if enemy.call("is_alive"):
		var slow := float(options.get("slow", on_hit.get("slow", 0.0))) + _on_hit_bonus(cast, "slow_on_hit")
		var sunder := float(options.get("sunder", on_hit.get("sunder", 0.0))) + _on_hit_bonus(cast, "sunder_on_hit")
		var bleed := float(options.get("bleed", on_hit.get("bleed", 0.0))) + _on_hit_bonus(cast, "bleed_on_hit")
		if slow > 0.0:
			status.apply_slow(minf(slow, 0.7), SLOW_SECONDS)
		if sunder > 0.0:
			status.apply_sunder(sunder, SUNDER_SECONDS)
		if bleed > 0.0:
			status.apply_bleed(amount * bleed, BLEED_SECONDS)
		if heavy and status.is_staggered() and not was_staggered:
			fire("stagger", cast, enemy)
	else:
		fire("kill", cast, enemy)
	if not cast.proc:
		fire("hit", cast, enemy)
		if crit:
			fire("crit", cast, enemy)
	return {"amount": amount, "crit": crit, "tag": affinity["tag"]}


func _on_hit_bonus(cast: Cast, key: String) -> float:
	return 0.0 if cast.proc else GameState.get_skill_modifier(cast.skill_id, key)


func get_living(center: Vector3, radius: float) -> Array[Node3D]:
	var found: Array[Node3D] = []
	for enemy in player.get_enemies():
		if is_instance_valid(enemy) and enemy.has_method("is_alive") and enemy.call("is_alive") and _flat(enemy.global_position - center).length() <= radius:
			found.append(enemy)
	return found


func get_nearest(center: Vector3, radius: float, except: Array = []) -> Node3D:
	var best: Node3D = null
	for enemy in get_living(center, radius):
		if not except.has(enemy) and (
			best == null or _flat(enemy.global_position - center).length() < _flat(best.global_position - center).length()
		):
			best = enemy
	return best


static func _flat(offset: Vector3) -> Vector3:
	return Vector3(offset.x, 0.0, offset.z)


## Strikes everyone around a point, pushing them away from it. Returns how many.
func strike_around(center: Vector3, radius: float, cast: Cast, options: Dictionary) -> int:
	var targets := get_living(center, radius + 0.5)
	for enemy in targets:
		var push := _flat(enemy.global_position - center).normalized() * float(options.get("push", 2.0))
		strike(enemy, cast, options.merged({"knock": push}))
	return targets.size()


# --- Skills with an "effect" -----------------------------------------------------------------

## The number a skill's effect uses, with what feats add to it.
static func get_count(skill_id: String, fallback: int = 1) -> int:
	var base := int(DataLoader.get_skill_def(skill_id).get("effect", {}).get("count", fallback))
	return base + roundi(GameState.get_skill_modifier(skill_id, "effect_count"))


static func get_seconds(skill_id: String, fallback: float) -> float:
	var base := float(DataLoader.get_skill_def(skill_id).get("effect", {}).get("seconds", fallback))
	return base + GameState.get_skill_modifier(skill_id, "effect_seconds")


static func get_reach_mult(skill_id: String) -> float:
	return 1.0 + GameState.get_skill_modifier(skill_id, "range_pct")


func perform(cast: Cast, dragged: bool) -> void:
	var sdef := DataLoader.get_skill_def(cast.skill_id)
	var effect: Dictionary = sdef["effect"]
	var reach := float(effect.get("reach", 5.0)) * get_reach_mult(cast.skill_id)
	var radius := float(effect.get("radius", 3.0)) * get_reach_mult(cast.skill_id)
	var parent := player.get_parent()
	var origin := player.global_position
	var spot := _aim_spot(cast.dir, reach, dragged)
	cast.focus = spot
	match String(effect["type"]):
		"charge":
			_charge = cast
			_charge_hit.clear()
			player.dash_along(cast.dir, reach, 0.28)
			CombatVFX3D.spawn_ground_scorch(parent, origin, 1.8, cast.color)
			BreakableProp3D.check_skill_impact(parent, "line", origin, cast.dir, reach, true)
			SecretWall3D.check_heavy_impact(parent, origin, cast.dir, reach, true)
		"chain":
			chain(cast, get_nearest_ahead(cast.dir, reach), get_count(cast.skill_id), radius, 1.0, float(effect.get("energy_per_target", 0.0)))
			BreakableProp3D.check_skill_impact(parent, "line", origin, cast.dir, 4.0, false)
		"barrage":
			for i in range(get_count(cast.skill_id)):
				_barrage_bolt(cast, reach, i, get_count(cast.skill_id))
		"vault":
			_vault(cast, reach)
		"mine":
			var count := get_count(cast.skill_id)
			for i in range(count):
				var offset := Vector3.ZERO if i == 0 else Vector3.RIGHT.rotated(Vector3.UP, TAU * i / count) * 1.9
				plant("mine", cast, spot + offset, {"radius": radius, "seconds": get_seconds(cast.skill_id, 3.0)})
		"pillar":
			plant("pillar", cast, spot, {"radius": radius, "seconds": float(effect["seconds"]), "count": get_count(cast.skill_id)})
		"implosion":
			plant("implosion", cast, spot, {"radius": radius, "seconds": float(effect["seconds"])})
		"beacon":
			for i in range(get_count(cast.skill_id)):
				var beside := origin + cast.dir.rotated(Vector3.UP, 0.9 * i) * 1.8
				plant("beacon", cast, beside, {"radius": radius, "seconds": get_seconds(cast.skill_id, 6.0)})


## Where a thrown skill lands: on the nearest enemy ahead, or at arm's length when aimed.
func _aim_spot(dir: Vector3, reach: float, dragged: bool) -> Vector3:
	var origin := player.global_position
	var target := get_nearest_ahead(dir, reach)
	var spot := origin + dir * reach * (0.8 if dragged else 0.5)
	if target != null:
		spot = _flat(target.global_position)
	return _on_floor(spot)


func _on_floor(spot: Vector3) -> Vector3:
	var flat := Vector3(spot.x, 0.0, spot.z)
	return flat if not is_instance_valid(player.floor_map) else player.floor_map.clamp_to_floor(flat, 0.6)


func get_nearest_ahead(dir: Vector3, reach: float) -> Node3D:
	var best: Node3D = null
	var best_distance := INF
	for enemy in get_living(player.global_position, reach + 0.5):
		var offset := _flat(enemy.global_position - player.global_position)
		if offset.length() < best_distance and (offset.length() < 1.5 or offset.normalized().dot(dir) >= 0.6):
			best_distance = offset.length()
			best = enemy
	return best


func plant(kind: String, cast: Cast, spot: Vector3, info: Dictionary) -> SkillZone3D:
	_zones = _zones.filter(func(zone: Variant) -> bool: return is_instance_valid(zone))
	var zone := SkillZone3D.new()
	zone.effects = self
	zone.cast = cast
	zone.kind = kind
	zone.radius = float(info.get("radius", 3.0))
	zone.seconds = float(info.get("seconds", 3.0))
	zone.count = int(info.get("count", 1))
	zone.mult = float(info.get("mult", 1.0))
	zone.position = _on_floor(spot)
	player.get_parent().add_child(zone)
	_zones.append(zone)
	return zone


func _update_charge() -> void:
	for enemy in get_living(player.global_position, 1.9):
		if not _charge_hit.has(enemy):
			_charge_hit.append(enemy)
			var side := _flat(enemy.global_position - player.global_position)
			var knock := (_charge.dir + side.normalized() * 0.7).normalized() * 7.5
			strike(enemy, _charge, {"heavy": true, "knock": knock})
			player.screen_shake_requested.emit(0.22)
			AudioManager.play_sfx("hit_stone", 0.09, -2.0, 65)
	if not player.is_dashing():
		CombatVFX3D.spawn_seismic_slam(player.get_parent(), player.global_position - _charge.dir * 1.15, _charge.dir, 3.4, _charge.color)
		_charge = null


## Jumps from enemy to enemy, never twice to the same one, 15% weaker each time.
func chain(cast: Cast, first: Node3D, jumps: int, radius: float, mult: float, energy_each: float = 0.0) -> void:
	var from := player.global_position + Vector3(0.0, 1.3, 0.0)
	var struck: Array = []
	var target := first
	if target == null:
		CombatVFX3D.spawn_arc(player.get_parent(), from, from + cast.dir * 4.0, cast.color)
		return
	for i in range(jumps + 1):
		var to := target.global_position + Vector3(0.0, 1.2, 0.0)
		CombatVFX3D.spawn_arc(player.get_parent(), from, to, cast.color)
		struck.append(target)
		strike(target, cast, {"mult": mult * pow(0.85, i), "knock": (to - from).normalized() * 1.5})
		if energy_each > 0.0:
			GameState.restore_energy(energy_each)
		from = to
		target = get_nearest(to, radius, struck)
		if target == null:
			return


func _barrage_bolt(cast: Cast, reach: float, index: int, count: int) -> void:
	await player.get_tree().create_timer(0.075 * index, false).timeout
	if not is_instance_valid(player) or not player.is_alive():
		return
	var spread := 0.0 if count < 2 else lerpf(-0.17, 0.17, float(index) / (count - 1))
	var dir := cast.dir.rotated(Vector3.UP, spread)
	CombatVFX3D.spawn_harpoon_bolt(player.get_parent(), player.global_position, dir, reach, cast.color)
	AudioManager.play_sfx("arbalest_snap", 0.12, -6.0, 40)
	BreakableProp3D.check_skill_impact(player.get_parent(), "line", player.global_position, dir, reach * 0.6, false)
	for enemy in get_living(player.global_position, reach):
		var offset := _flat(enemy.global_position - player.global_position)
		var along := offset.dot(dir)
		if offset.length() < 1.3 or (along > 0.0 and (offset - dir * along).length() < 1.05):
			strike(enemy, cast, {"knock": dir * 0.8})


func _vault(cast: Cast, reach: float) -> void:
	var target := get_nearest_ahead(cast.dir, reach)
	var end := player.global_position + cast.dir * reach
	var is_close := false
	if target != null:
		end = target.global_position
		is_close = _flat(end - player.global_position).length() < 3.0
	CombatVFX3D.spawn_harpoon_bolt(player.get_parent(), player.global_position, cast.dir, reach, cast.color)
	CombatVFX3D.spawn_arc(player.get_parent(), player.global_position + Vector3(0.0, 1.2, 0.0), end + Vector3(0.0, 1.2, 0.0), Color(0.86, 0.80, 0.66))
	BreakableProp3D.check_skill_impact(player.get_parent(), "line", player.global_position, cast.dir, reach * 0.6, false)
	for enemy in get_living(end, 1.6):
		strike(enemy, cast, {"knock": cast.dir * 1.2})
	player.dash_along(cast.dir if is_close else -cast.dir, 5.2 if is_close else 4.2, 0.2)


# --- Feats -----------------------------------------------------------------------------------

## Runs every feat that listens to this event. `enemy` is who it happened to, if anyone.
func fire(event: String, cast: Cast, enemy: Node3D = null) -> void:
	for rule: Dictionary in GameState.get_feat_rules("triggers"):
		if rule["on"] != event or cast.fired.has(rule["key"]):
			continue
		if rule.has("with") and not _matches(rule["with"], cast.skill_id):
			continue
		if cast.energy_ratio < float(rule.get("min_energy", 0.0)) or _cast_count % int(rule.get("every_nth", 1)) != 0:
			continue
		if rule.has("bleeding") and (enemy == null or not (enemy.get("status") as EnemyStatus).is_bleeding()):
			continue
		if _clock < float(_ready_at.get(rule["key"], 0.0)) or randf() >= float(rule.get("chance", 1.0)):
			continue
		_ready_at[rule["key"]] = _clock + float(rule.get("cooldown", 0.0))
		if event != "kill":
			cast.fired.append(rule["key"])
		if enemy != null:
			cast.focus = enemy.global_position
		for effect: Dictionary in rule["effects"]:
			run_effect(effect, cast, int(rule["rank"]))


## For events without a skill of their own: being struck, or losing a ward.
func fire_reaction(event: String) -> void:
	var guard_skill := GameState.primary_skill_id
	for skill_id: String in GameState.active_skill_slots:
		if DataLoader.get_skill_def(skill_id).has("guard"):
			guard_skill = skill_id
	var cast := Cast.new()
	cast.skill_id = guard_skill
	cast.dir = player.facing_dir
	cast.color = Color(String(DataLoader.get_skill_def(guard_skill).get("color_hex", "#ffffff")))
	cast.focus = player.global_position
	fire(event, cast)


## Enemies that bled out were still the player's kill.
func report_bleed_kill(enemy: Node3D) -> void:
	var cast := Cast.new()
	cast.skill_id = GameState.primary_skill_id
	cast.color = Color(0.86, 0.30, 0.26)
	fire("kill", cast, enemy)


func run_effect(effect: Dictionary, source: Cast, rank: int) -> void:
	var cast := Cast.new()
	cast.skill_id = source.skill_id
	cast.dir = source.dir
	cast.color = source.color
	cast.focus = source.focus
	cast.sure_crit = source.sure_crit
	cast.proc = true
	var parent := player.get_parent()
	var damage := float(effect.get("damage", 0.6)) * rank
	var radius := float(effect.get("radius", 4.0))
	var center := cast.focus if effect.get("at", "self") == "target" else player.global_position
	match String(effect["type"]):
		"nova":
			_nova(effect, cast, center, damage, radius)
		"chain":
			chain(cast, get_nearest(center, 9.0), int(effect["jumps"]), 7.0, damage, float(effect.get("energy_each", 0.0)))
		"bolts":
			_loose_bolts(effect, cast, damage)
		"mines":
			for i in range(int(effect["count"]) * rank):
				var offset := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / int(effect["count"]) + 0.4) * 1.7
				plant("mine", cast, center + offset, {"radius": 2.8, "mult": float(effect["damage"])})
		"pull":
			CombatVFX3D.spawn_self_pulse(parent, center, radius, cast.color)
			pull(center, radius)
		"pillar":
			plant("pillar", cast, cast.focus, {"radius": 3.2, "count": int(effect["count"]), "seconds": 0.9 * int(effect["count"]), "mult": damage})
		"beacon":
			plant("beacon", cast, player.global_position + cast.dir * 1.6, {"radius": 8.0, "seconds": float(effect["seconds"]), "mult": damage})
		"refund":
			GameState.restore_energy(float(effect.get("energy", 0.0)) * rank + source.energy_cost * float(effect.get("cost_part", 0.0)))
			GameState.restore_health(float(effect.get("health", 0.0)) * rank + GameState.max_health * float(effect.get("health_part", 0.0)))
		"cooldowns":
			GameState.cooldowns_cut.emit(effect.get("skills", []), float(effect["seconds"]) * rank)
		"buff":
			GameState.apply_stacking_buff(
				effect["id"], effect["label"], float(effect["seconds"]), effect["modifiers"], int(effect.get("stacks", 1)), rank
			)
		"ward":
			ward_hits = maxi(ward_hits, int(effect["hits"]))
			CombatVFX3D.spawn_self_pulse(parent, player.global_position, 2.0, cast.color)
		"invuln":
			player.make_untouchable(float(effect["seconds"]))
		"next_crit":
			_next_crit = true
		"gold":
			GameState.add_gold(GameState.scale_found_gold(int(effect["amount"]) * rank))


func _nova(effect: Dictionary, cast: Cast, center: Vector3, damage: float, radius: float) -> void:
	var delay := float(effect.get("delay", 0.0))
	for i in range(int(effect.get("pulses", 1))):
		if delay > 0.0:
			await player.get_tree().create_timer(delay, false).timeout
			if not is_instance_valid(player) or not player.is_alive() or player.locked:
				return
		delay = 0.28
		CombatVFX3D.spawn_self_pulse(player.get_parent(), center, radius, cast.color)
		AudioManager.play_sfx("skill_cast_crystal", 0.10, -7.0, 90)
		strike_around(center, radius, cast, {
			"mult": damage, "heavy": bool(effect.get("heavy", false)), "slow": float(effect.get("slow", 0.0)),
			"bleed": float(effect.get("bleed", 0.0)), "sunder": float(effect.get("sunder", 0.0)),
		})


## Homing-sure bolts at the nearest enemies, one each while there are enough of them.
func _loose_bolts(effect: Dictionary, cast: Cast, damage: float) -> void:
	var targets := get_living(player.global_position, 10.0)
	targets.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(cast.focus) < b.global_position.distance_squared_to(cast.focus)
	)
	for i in range(int(effect["count"])):
		if targets.is_empty():
			return
		var target := targets[i % targets.size()]
		if not target.call("is_alive"):
			continue
		var offset := _flat(target.global_position - player.global_position)
		CombatVFX3D.spawn_harpoon_bolt(player.get_parent(), player.global_position, offset.normalized(), offset.length(), cast.color)
		strike(target, cast, {"mult": damage, "knock": offset.normalized(), "bleed": float(effect.get("bleed", 0.0))})


func pull(center: Vector3, radius: float) -> void:
	for enemy in get_living(center, radius):
		var offset := _flat(center - enemy.global_position)
		(enemy.get("status") as EnemyStatus).shove(offset.normalized(), maxf(0.0, offset.length() - 0.8))
