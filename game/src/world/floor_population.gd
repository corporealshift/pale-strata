class_name FloorPopulation
extends RefCounted
## Fills a built floor with enemy packs from strata.json, scaled to its depth.


static func populate(built: StratumFloor, run_seed: int, player: Player3D) -> void:
	built.player = player
	# Completed delves remain permanently cleared — no monsters or bosses respawn inside.
	if GameState.delve != null and GameState.delve.is_cleared(GameState.delve.current_ruin_id):
		return
	var config := StratumGenerator.get_config()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, built.floor_number, "packs"])
	var quiet_rooms := 0
	for room in range(built.rooms.size()):
		if room == built.start_room:
			continue
		if room == built.exit_room and StratumGenerator.is_guardian_floor(built.floor_number):
			var guardian := StratumGuardian3D.new()
			guardian.boss = StratumGuardian3D.get_boss(GameState.delve.current_ruin_id, built.floor_number)
			built.guardian = guardian
			spawn(built, guardian, "StratumGuardian", built.get_room_center(room))
			continue
		var is_side := room > built.exit_room
		var members := DungeonEcology.pick_room_members(
			GameState.delve.current_ruin_id,
			built.floor_number,
			StratumGenerator.get_max_floor(),
			room,
			is_side,
			quiet_rooms,
			int(config.get("max_enemies_per_room", 8)),
			rng
		)
		if members.size() <= 1:
			quiet_rooms += 1
		for idx in range(members.size()):
			var member: String = members[idx]
			var spot := _find_spot(built, built.rooms[room]["rect"], rng)
			if spot != Vector3.INF:
				spawn_kind(built, member, spot)
	_promote_elites(built, rng)


static func _promote_elites(built: StratumFloor, rng: RandomNumberGenerator) -> void:
	var count := EliteModifiers.roll_count(built.floor_number, rng) + int(StrataAnomalies.get_value("extra_elites", 0.0))
	var candidates := built.enemies.filter(func(enemy: Node3D) -> bool: return enemy != built.guardian)
	for i in range(mini(count, candidates.size())):
		var chosen: Node3D = candidates.pop_at(rng.randi_range(0, candidates.size() - 1))
		EliteModifiers.promote(chosen, rng, EliteModifiers.get_modifier_count(built.floor_number))


## Kinds for a sudden fight on this floor, picked from the floor's active ecology curve.
static func pick_guards(floor_number: int, count: int, rng: RandomNumberGenerator) -> Array[String]:
	return DungeonEcology.pick_wave(GameState.delve.current_ruin_id, floor_number, StratumGenerator.get_max_floor(), count, rng)


## Adds a group in a ring around a point of a floor that is already being played. Whoever
## calls this connects their `killed` signals.
static func spawn_wave(built: StratumFloor, kinds: Array, center: Vector3, distance: float) -> Array[Node3D]:
	var spawned: Array[Node3D] = []
	var start := randf() * TAU
	for i in range(kinds.size()):
		var spot := Vector3.INF
		for attempt in range(12):
			var angle := start + TAU * i / kinds.size() + attempt * 0.55
			var candidate := center + Vector3.RIGHT.rotated(Vector3.UP, angle) * distance * (1.0 - 0.05 * attempt)
			if built.is_clear_for_spawn(candidate, 0.7):
				spot = Vector3(candidate.x, 0.0, candidate.z)
				break
		if spot == Vector3.INF:
			spot = built.clamp_to_floor(center + Vector3(1.6, 0.0, 0.0).rotated(Vector3.UP, start + i), 0.9)
		var enemy := spawn_kind(built, kinds[i], spot)
		CombatVFX3D.spawn_self_pulse(built, spot, 1.8, Color(0.72, 0.42, 1.0))
		spawned.append(enemy)
	return spawned


static func get_hp_multiplier(floor_number: int) -> float:
	return _scale("enemy_hp", floor_number)


static func get_damage_multiplier(floor_number: int) -> float:
	return _scale("enemy_damage", floor_number)


static func _scale(key: String, floor_number: int) -> float:
	var config := StratumGenerator.get_config()
	return float(config[key + "_base"]) * (1.0 + float(config[key + "_per_floor"]) * (floor_number - 1))


static func spawn_kind(built: StratumFloor, kind: String, pos: Vector3) -> Node3D:
	var count := built.enemies.size()
	var enemy: Node3D = null
	var node_name := ""
	match kind:
		"husk":
			enemy = CalcifiedHusk3D.new()
			node_name = "CalcifiedHusk_%d" % count
		"stalker":
			var stalker := ChalkStalker3D.new()
			stalker.flank_side = 1.0 if count % 2 == 0 else -1.0
			enemy = stalker
			node_name = "ChalkStalker_%d" % count
		"spitter":
			enemy = QuartzSpitter3D.new()
			node_name = "QuartzSpitter_%d" % count
		"dredger":
			enemy = VerdigrisDredger3D.new()
			node_name = "VerdigrisDredger_%d" % count
		"acolyte":
			enemy = ChalkAcolyte3D.new()
			node_name = "ChalkAcolyte_%d" % count
		"colossus":
			enemy = ShaleColossus3D.new()
			node_name = "ShaleColossus_%d" % count
		"arbalest":
			enemy = MarrowArbalest3D.new()
			node_name = "MarrowArbalest_%d" % count
		"skitterer":
			var sk := SaltSkitterer3D.new()
			sk.flank_side = 1.0 if count % 2 == 0 else -1.0
			enemy = sk
			node_name = "SaltSkitterer_%d" % count
		"wraith":
			enemy = CisternWraith3D.new()
			node_name = "CisternWraith_%d" % count
		"cantor":
			enemy = ChoirCantor3D.new()
			node_name = "ChoirCantor_%d" % count
		"hound":
			enemy = KilnHound3D.new()
			node_name = "KilnHound_%d" % count
		_:
			push_error("FloorPopulation: unknown enemy '%s'" % kind)
			return null
	return spawn(built, enemy, node_name, pos)


static func spawn(built: StratumFloor, enemy: Node3D, node_name: String, pos: Vector3) -> Node3D:
	enemy.name = node_name
	enemy.position = pos + Vector3(0.0, 0.08, 0.0)
	enemy.set("target_player", built.player)
	enemy.set("floor_map", built)
	enemy.set("hp_mult", get_hp_multiplier(built.floor_number))
	enemy.set("damage_mult", get_damage_multiplier(built.floor_number))
	(enemy.get("status") as EnemyStatus).haste *= StrataAnomalies.get_value("enemy_speed", 1.0)
	built.add_child(enemy)
	built.enemies.append(enemy)
	return enemy


## Varied room encounters: eerie quiet/sentinel chambers (0-1), light skirmishes (2-3),
## standard packs (3-5), and dense ambush/swarm rooms (5-8) so rooms never feel uniform!
static func _pick_members(
	config: Dictionary, floor_number: int, room_index: int, is_side: bool, quiet_rooms: int, rng: RandomNumberGenerator
) -> Array[String]:
	var packs: Array = config["packs"].filter(func(pack: Dictionary) -> bool:
		return int(pack["min_floor"]) <= floor_number
	)
	var weights: PackedFloat32Array = []
	for pack: Dictionary in packs:
		weights.append(float(pack["weight"]))
	var base: Array = packs[rng.rand_weighted(weights)]["members"]

	# Roll room density band (avoid making the very first room after entry empty, and cap quiet rooms to 2/floor)
	var roll := rng.randf()
	var target_count := 3
	var depth_bonus := floor_number - 1
	if room_index > 1 and quiet_rooms < 2 and roll < (0.14 if is_side else 0.18):
		# Eerie quiet room or lone sentinel
		target_count = 0 if rng.randf() < 0.35 else 1
	elif roll < 0.46:
		# Light skirmish
		target_count = rng.randi_range(2, 3 + mini(1, depth_bonus))
	elif roll < 0.78:
		# Standard mixed hall
		target_count = rng.randi_range(3 + mini(1, depth_bonus), 5 + mini(2, depth_bonus))
	else:
		# Dense ambush / swarm chamber!
		target_count = rng.randi_range(5 + mini(2, depth_bonus), 7 + mini(1, depth_bonus))

	var max_cap := maxi(int(config["max_enemies_per_room"]), 8)
	target_count = clampi(target_count, 0, max_cap)
	if target_count == 0:
		return []

	var members: Array[String] = []
	var pool_kinds: Array[String] = ["husk", "stalker", "spitter", "arbalest", "acolyte"]
	if floor_number >= 2:
		pool_kinds.append("dredger")
	if floor_number >= 3:
		pool_kinds.append("colossus")
	for i in range(target_count):
		if i < base.size():
			members.append(String(base[i]))
		elif rng.randf() < 0.72:
			members.append(String(base[rng.randi_range(0, base.size() - 1)]))
		else:
			# Occasional wildcard reinforcement for unpredictable tactics
			members.append(pool_kinds[rng.randi_range(0, pool_kinds.size() - 1)])
	return members


static func _find_spot(built: StratumFloor, rect: Rect2, rng: RandomNumberGenerator) -> Vector3:
	var inner := rect.grow(-1.6)
	for spacing: float in [1.0, 0.7]:
		for attempt in range(20):
			var spot := Vector3(
				rng.randf_range(inner.position.x, inner.end.x), 0.0, rng.randf_range(inner.position.y, inner.end.y)
			)
			if built.is_clear_for_spawn(spot, spacing) and _is_apart(built, spot, spacing * 1.8):
				return spot
	return Vector3.INF


static func _is_apart(built: StratumFloor, spot: Vector3, distance: float) -> bool:
	for enemy in built.enemies:
		if Vector2(enemy.position.x - spot.x, enemy.position.z - spot.z).length() < distance:
			return false
	return true
