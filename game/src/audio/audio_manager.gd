extends Node
## Centralized audio manager for Pale Strata (autoload `AudioManager`).
## Manages pooled one-shot combat/UI SFX with pitch variation, per-cue cooldown
## throttling, seamless looping subterranean cavern ambience, and automatic hooks
## onto GameState progression/flask/inventory signals.

const AUDIO_DIR := "res://assets/audio/"
const SFX_POOL_SIZE: int = 14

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
}

var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_cursor: int = 0
var _last_play_ms: Dictionary = {}
var _ambience_player: AudioStreamPlayer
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

	for key: String in SOUND_FILES:
		var arr: Array[AudioStream] = []
		for fname: String in SOUND_FILES[key]:
			var st: AudioStream = load(AUDIO_DIR + fname)
			if st != null:
				arr.append(st)
		if not arr.is_empty():
			_streams[key] = arr

	for i in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "SfxVoice_%d" % i
		add_child(p)
		_pool.append(p)

	# Seamless looping subterranean cavern ambience
	var amb_raw: AudioStream = load(AUDIO_DIR + "ambience_stratum1.wav")
	if amb_raw != null:
		var amb := amb_raw.duplicate()
		if amb is AudioStreamWAV:
			var wav := amb as AudioStreamWAV
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(wav.get_length() * float(wav.mix_rate))
		_ambience_player = AudioStreamPlayer.new()
		_ambience_player.name = "AmbiencePlayer"
		_ambience_player.stream = amb
		_ambience_player.volume_db = -13.5
		add_child(_ambience_player)
		_ambience_player.play()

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

	# Defer settled flag 1 frame so initial scene setup doesn't fire pickup/loot chimes
	get_tree().create_timer(0.25, false).timeout.connect(func() -> void:
		_ready_settled = true
	)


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

	# Grab an idle voice first, or steal the oldest round-robin voice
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
