extends Node
## Centralized audio manager for Pale Strata (autoload `AudioManager`).
## Manages pooled one-shot combat/UI SFX on a dynamic acoustic SFX bus (crisp dry
## outdoors in Town & Overworld, cavernous stone reverb inside underground dungeons!),
## environment-aware seamless ambience loops, and automatic hooks onto GameState signals.

const AUDIO_DIR := "res://assets/audio/"
const SFX_POOL_SIZE: int = 14
const SFX_BUS_NAME := "SFX"

const SOUND_FILES: Dictionary = {
	"swing_heavy": ["swing_heavy.wav"],
	"hit_stone": ["hit_stone_1.wav", "hit_stone_2.wav"],
	"hit_crit": ["hit_crit.wav"],
	"seismic_slam": ["seismic_slam.wav"],
	"skill_guard": ["skill_guard.wav"],
	"skill_cast_crystal": ["skill_cast_crystal.wav"],
	"skill_dash": ["skill_dash.wav"],
	"player_hurt": ["player_hurt.wav"],
	"footstep": ["player_footstep_1.wav", "player_footstep_2.wav"],
	"husk_swipe": ["husk_swipe.wav"],
	"husk_creak": ["husk_creak.wav"],
	"stalker_lunge": ["stalker_lunge.wav"],
	"spitter_charge": ["spitter_charge.wav"],
	"spitter_fire": ["spitter_fire.wav"],
	"enemy_death": ["enemy_death.wav"],
	"flask_drink": ["flask_drink.wav"],
	"loot_drop": ["loot_drop.wav"],
	"tablet_pickup": ["tablet_pickup.wav"],
	"level_up": ["level_up.wav"],
	"crucible_transmute": ["crucible_transmute.wav"],
	"colossus_slam": ["colossus_slam.wav"],
	"acolyte_chant": ["acolyte_chant.wav"],
	"arbalest_snap": ["arbalest_snap.wav"],
	"anvil_strike": ["anvil_strike.wav"],
	"skitterer_scurry": ["skitterer_scurry.wav"],
	"skitterer_burst": ["skitterer_burst.wav"],
	"wraith_drain": ["wraith_drain.wav"],
	"cantor_chime": ["cantor_chime.wav"],
	"hound_lunge": ["hound_lunge.wav"],
}

## Ruin biome ids that own a dedicated ambience bed (keys of AMBIENCE_FILES).
const BIOME_ENVIRONMENT: Dictionary = {
	"sluice_vaults": "sluice",
	"collapsed_cistern": "sluice",
	"sunken_spillway": "sluice",
	"singing_ossuary": "ossuary",
	"kiln_shaft": "kiln",
}

const AMBIENCE_FILES: Dictionary = {
	"town": "ambience_town.wav",
	"overworld": "ambience_overworld.wav",
	"camp": "ambience_town.wav",
	"dungeon": "ambience_stratum1.wav",
	"stratum2": "ambience_stratum2.wav",
	"sluice": "ambience_sluice.wav",
	"ossuary": "ambience_ossuary.wav",
	"kiln": "ambience_kiln.wav",
}

var _streams: Dictionary = {}
var _ambience_streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_cursor: int = 0
var _last_play_ms: Dictionary = {}
var _ambience_player: AudioStreamPlayer
var _current_env: String = ""
var _sfx_bus_idx: int = -1
var _reverb: AudioEffectReverb
var _prev_hp_flasks: int = -1
var _prev_en_flasks: int = -1
var _ready_settled: bool = false


func _ready() -> void:
	# Skip audio playback during automated headless/visual-inspect runs
	if DisplayServer.get_name() == "headless":
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--visual-inspect="):
			return

	_setup_sfx_bus()

	for key: String in SOUND_FILES:
		var arr: Array[AudioStream] = []
		for fname: String in SOUND_FILES[key]:
			var st: AudioStream = load(AUDIO_DIR + fname)
			if st != null:
				arr.append(st)
		if not arr.is_empty():
			_streams[key] = arr

	for env_key: String in AMBIENCE_FILES:
		var amb_raw: AudioStream = load(AUDIO_DIR + String(AMBIENCE_FILES[env_key]))
		if amb_raw != null:
			var amb := amb_raw.duplicate()
			if amb is AudioStreamWAV:
				var wav := amb as AudioStreamWAV
				wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
				wav.loop_begin = 0
				wav.loop_end = int(wav.get_length() * float(wav.mix_rate))
			_ambience_streams[env_key] = amb

	for i in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "SfxVoice_%d" % i
		p.bus = SFX_BUS_NAME if _sfx_bus_idx >= 0 else "Master"
		add_child(p)
		_pool.append(p)

	_ambience_player = AudioStreamPlayer.new()
	_ambience_player.name = "AmbiencePlayer"
	_ambience_player.bus = "Master"
	_ambience_player.volume_db = -13.0
	add_child(_ambience_player)

	# Default to Town outdoor acoustics at startup (title screen sits in Chalkhead Town!)
	set_environment(-2)

	# Wire global progression/RPG feedback signals cleanly without modifying GameState
	_prev_hp_flasks = GameState.health_flask_charges
	_prev_en_flasks = GameState.energy_flask_charges
	if GameState.has_signal("leveled_up"):
		GameState.leveled_up.connect(func(_lvl: int) -> void:
			play_sfx("level_up", 0.02, -1.5, 400)
		)
	if GameState.has_signal("skill_unlocked"):
		GameState.skill_unlocked.connect(func(_sid: String, _slot: int) -> void:
			if _ready_settled:
				play_sfx("tablet_pickup", 0.03, -2.5, 250)
		)
	if GameState.has_signal("skill_xp_gained"):
		GameState.skill_xp_gained.connect(func(_sid: String, _r: int, _xp: int, _need: int, ranked_up: bool) -> void:
			if ranked_up and _ready_settled:
				play_sfx("tablet_pickup", 0.05, -5.0, 300)
		)
	if GameState.has_signal("inventory_changed"):
		GameState.inventory_changed.connect(func() -> void:
			if _ready_settled:
				play_sfx("loot_drop", 0.08, -4.5, 140)
		)
	if GameState.has_signal("flasks_changed"):
		GameState.flasks_changed.connect(_on_flasks_changed)

	get_tree().create_timer(0.25, false).timeout.connect(func() -> void:
		_ready_settled = true
	)


func _setup_sfx_bus() -> void:
	_sfx_bus_idx = AudioServer.get_bus_index(SFX_BUS_NAME)
	if _sfx_bus_idx < 0:
		AudioServer.add_bus()
		_sfx_bus_idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(_sfx_bus_idx, SFX_BUS_NAME)
		AudioServer.set_bus_send(_sfx_bus_idx, "Master")
	_reverb = AudioEffectReverb.new()
	_reverb.room_size = 0.62
	_reverb.damping = 0.56
	_reverb.spread = 0.72
	_reverb.dry = 0.92
	_reverb.wet = 0.26
	AudioServer.add_bus_effect(_sfx_bus_idx, _reverb, 0)
	AudioServer.set_bus_effect_enabled(_sfx_bus_idx, 0, false)


## Switches outdoor vs subterranean ambient loops AND dynamic acoustic reverb per zone!
##   -2 = Chalkhead Town (warm village hearth + dry outdoor SFX)
##   -1 = The Pale Shelf Overworld (open steppe wind + dry outdoor SFX, zero echo!)
##    0 = Cliffside Delve Camp (open twilight hearth + whisper-light canyon air)
##   1+ = Underground Dungeon Strata (subterranean cavern ambience + cavernous stone reverb!)
func set_environment(floor_number: int, biome_id: String = "") -> void:
	if _ambience_player == null:
		return
	var env_key := "dungeon"
	var target_vol := -13.5
	# Underground, the current ruin's biome picks the soundscape; the strata
	# curves stay the fallback for ruins without their own bed.
	if floor_number >= 1:
		var biome_env: String = String(BIOME_ENVIRONMENT.get(biome_id, ""))
		if not biome_env.is_empty() and _ambience_streams.has(biome_env):
			env_key = biome_env
			target_vol = -13.0
			floor_number = 1
	if floor_number == -2:
		env_key = "town"
		target_vol = -12.5
	elif floor_number == -1:
		env_key = "overworld"
		target_vol = -12.0
	elif floor_number == 0:
		env_key = "camp"
		target_vol = -13.0
	elif floor_number >= 5:
		env_key = "stratum2"
		target_vol = -13.0

	# Toggle real-time cavern reverb ONLY when underground (and whisper-light at cliffside camp)
	if _sfx_bus_idx >= 0 and _reverb != null:
		if env_key == "dungeon" or env_key == "stratum2" or BIOME_ENVIRONMENT.has(biome_id):
			_reverb.room_size = 0.72 if env_key == "stratum2" else 0.62
			_reverb.damping = 0.48 if env_key == "stratum2" else 0.56
			_reverb.wet = 0.28 if env_key == "stratum2" else 0.25
			_reverb.dry = 0.92
			AudioServer.set_bus_effect_enabled(_sfx_bus_idx, 0, true)
		elif env_key == "camp":
			_reverb.room_size = 0.22
			_reverb.damping = 0.72
			_reverb.wet = 0.06
			_reverb.dry = 1.0
			AudioServer.set_bus_effect_enabled(_sfx_bus_idx, 0, true)
		else:
			AudioServer.set_bus_effect_enabled(_sfx_bus_idx, 0, false)

	if env_key == _current_env and _ambience_player.playing:
		return
	_current_env = env_key
	var next_stream: AudioStream = _ambience_streams.get(env_key)
	if next_stream == null:
		return
	_ambience_player.stream = next_stream
	_ambience_player.volume_db = target_vol
	_ambience_player.play()


func _on_flasks_changed() -> void:
	var consumed := (GameState.health_flask_charges < _prev_hp_flasks) or (GameState.energy_flask_charges < _prev_en_flasks)
	_prev_hp_flasks = GameState.health_flask_charges
	_prev_en_flasks = GameState.energy_flask_charges
	if consumed and _ready_settled:
		play_sfx("flask_drink", 0.05, -2.5, 180)


func play_sfx(cue: String, pitch_jitter: float = 0.07, volume_db: float = -3.0, min_cooldown_ms: int = 55) -> void:
	if _pool.is_empty() or not _streams.has(cue):
		return
	var now := Time.get_ticks_msec()
	var prev := int(_last_play_ms.get(cue, -10000))
	if now - prev < min_cooldown_ms:
		return
	_last_play_ms[cue] = now

	var variants: Array = _streams[cue]
	var stream: AudioStream = variants[randi() % variants.size()]

	var voice: AudioStreamPlayer = null
	for i in range(_pool.size()):
		var idx := (_pool_cursor + i) % _pool.size()
		if not _pool[idx].playing:
			voice = _pool[idx]
			_pool_cursor = (idx + 1) % _pool.size()
			break
	if voice == null:
		voice = _pool[_pool_cursor]
		_pool_cursor = (_pool_cursor + 1) % _pool.size()

	voice.stream = stream
	voice.volume_db = volume_db + randf_range(-0.8, 0.6)
	voice.pitch_scale = randf_range(maxf(0.5, 1.0 - pitch_jitter), 1.0 + pitch_jitter)
	voice.play()
