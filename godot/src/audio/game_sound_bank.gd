class_name GameSoundBank
extends Node
## Live-recorded audio & haptic feedback controller for Snow Cleaners.
## Loads organic OGG foley (snow footsteps, snow scoop, ice crust crack, coins, hearth, blower, wind, UI)
## and drives smooth continuous loops + randomized one-shots + Android haptics.

var sound_enabled: bool = true
var haptics_enabled: bool = true

var _snow_steps: Array[AudioStream] = []
var _snow_scoops: Array[AudioStream] = []
var _crust_cracks: Array[AudioStream] = []
var _coins: Array[AudioStream] = []

var _shovel_hit: AudioStream = null
var _station_latch: AudioStream = null
var _ui_click: AudioStream = null
var _ui_open: AudioStream = null
var _ui_close: AudioStream = null
var _upgrade_buy: AudioStream = null
var _station_unlock: AudioStream = null
var _district_clear: AudioStream = null

var _wind_loop: AudioStream = null
var _blower_loop: AudioStream = null
var _hearth_loop: AudioStream = null

var _blower_player: AudioStreamPlayer = null
var _hearth_player: AudioStreamPlayer = null
var _rng := RandomNumberGenerator.new()

var _step_cd: float = 0.0
var _scoop_cd: float = 0.0
var _crust_cd: float = 0.0
var _coin_cd: float = 0.0
var _last_step_idx: int = -1
var _last_scoop_idx: int = -1


func _ready() -> void:
	_rng.randomize()
	_load_streams()
	_setup_loop_players()
	_apply_sound_state()


func _load_stream(path: String, looping: bool = false) -> AudioStream:
	if not ResourceLoader.exists(path):
		return null
	var st: AudioStream = load(path) as AudioStream
	if looping and st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	return st


func _load_streams() -> void:
	for i in range(5):
		var s: AudioStream = _load_stream("res://assets/audio/snow_step_%d.ogg" % i)
		if s != null:
			_snow_steps.append(s)
	for i in range(3):
		var s: AudioStream = _load_stream("res://assets/audio/snow_scoop_%d.ogg" % i)
		if s != null:
			_snow_scoops.append(s)
	for i in range(2):
		var s: AudioStream = _load_stream("res://assets/audio/crust_crack_%d.ogg" % i)
		if s != null:
			_crust_cracks.append(s)
	for i in range(2):
		var s: AudioStream = _load_stream("res://assets/audio/coin_%d.ogg" % i)
		if s != null:
			_coins.append(s)

	_shovel_hit = _load_stream("res://assets/audio/shovel_hit.ogg")
	_station_latch = _load_stream("res://assets/audio/station_latch.ogg")
	_ui_click = _load_stream("res://assets/audio/ui_click.ogg")
	_ui_open = _load_stream("res://assets/audio/ui_open.ogg")
	_ui_close = _load_stream("res://assets/audio/ui_close.ogg")
	_upgrade_buy = _load_stream("res://assets/audio/upgrade_buy.ogg")
	_station_unlock = _load_stream("res://assets/audio/station_unlock.ogg")
	_district_clear = _load_stream("res://assets/audio/district_clear.ogg")

	_wind_loop = _load_stream("res://assets/audio/winter_wind_loop.ogg", true)
	_blower_loop = _load_stream("res://assets/audio/blower_loop.ogg", true)
	_hearth_loop = _load_stream("res://assets/audio/stove_hearth_loop.ogg", true)


func _setup_loop_players() -> void:
	_blower_player = AudioStreamPlayer.new()
	_blower_player.name = "BlowerLoopPlayer"
	_blower_player.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") != -1 else &"Master"
	_blower_player.stream = _blower_loop
	_blower_player.volume_db = -42.0
	add_child(_blower_player)

	_hearth_player = AudioStreamPlayer.new()
	_hearth_player.name = "HearthLoopPlayer"
	_hearth_player.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") != -1 else &"Master"
	_hearth_player.stream = _hearth_loop
	_hearth_player.volume_db = -42.0
	add_child(_hearth_player)


func set_sound_enabled(enabled: bool) -> void:
	sound_enabled = enabled
	_apply_sound_state()


func set_haptics_enabled(enabled: bool) -> void:
	haptics_enabled = enabled


func _apply_sound_state() -> void:
	if AudioManager == null:
		return
	if sound_enabled and _wind_loop != null:
		AudioManager.play_ambient(_wind_loop, 0, 1.4)
	else:
		AudioManager.play_ambient(null, 0, 0.3)
		if _blower_player != null and _blower_player.playing:
			_blower_player.stop()
		if _hearth_player != null and _hearth_player.playing:
			_hearth_player.stop()


func tick(delta: float, is_moving: bool, is_blowing: bool, is_unloading: bool) -> void:
	_step_cd = maxf(_step_cd - delta, 0.0)
	_scoop_cd = maxf(_scoop_cd - delta, 0.0)
	_crust_cd = maxf(_crust_cd - delta, 0.0)
	_coin_cd = maxf(_coin_cd - delta, 0.0)

	if not sound_enabled:
		return

	if is_moving and _step_cd <= 0.0 and not _snow_steps.is_empty():
		_step_cd = _rng.randf_range(0.27, 0.34)
		var idx: int = _pick_varied_index(_snow_steps.size(), _last_step_idx)
		_last_step_idx = idx
		_play_one_shot(_snow_steps[idx], &"SFX", -11.5, _rng.randf_range(0.90, 1.12))

	_update_continuous_loop(_blower_player, _blower_loop, is_blowing, -8.5, delta)
	_update_continuous_loop(_hearth_player, _hearth_loop, is_unloading, -7.5, delta)


func _update_continuous_loop(
	player: AudioStreamPlayer,
	stream: AudioStream,
	active: bool,
	target_db: float,
	delta: float
) -> void:
	if player == null or stream == null:
		return
	if active:
		if not player.playing:
			player.volume_db = -36.0
			player.play()
		player.volume_db = lerpf(player.volume_db, target_db, minf(delta * 8.0, 1.0))
	elif player.playing:
		player.volume_db = lerpf(player.volume_db, -42.0, minf(delta * 7.0, 1.0))
		if player.volume_db <= -38.0:
			player.stop()


func play_snow_scoop(is_crust_broken: bool) -> void:
	if is_crust_broken and _crust_cd <= 0.0:
		_crust_cd = 0.14
		if not _crust_cracks.is_empty():
			var c_idx: int = _rng.randi_range(0, _crust_cracks.size() - 1)
			_play_one_shot(_crust_cracks[c_idx], &"SFX", -7.0, _rng.randf_range(0.92, 1.14))
		if _shovel_hit != null:
			_play_one_shot(_shovel_hit, &"SFX", -12.0, _rng.randf_range(0.95, 1.12))
		vibrate(14)
	elif _scoop_cd <= 0.0 and not _snow_scoops.is_empty():
		_scoop_cd = _rng.randf_range(0.18, 0.25)
		var idx: int = _pick_varied_index(_snow_scoops.size(), _last_scoop_idx)
		_last_scoop_idx = idx
		_play_one_shot(_snow_scoops[idx], &"SFX", -6.5, _rng.randf_range(0.88, 1.14))


func play_coin_clink() -> void:
	if _coin_cd > 0.0 or _coins.is_empty():
		return
	_coin_cd = 0.14
	var idx: int = _rng.randi_range(0, _coins.size() - 1)
	_play_one_shot(_coins[idx], &"SFX", -8.0, _rng.randf_range(0.96, 1.12))
	vibrate(8)


func play_ui_click() -> void:
	_play_one_shot(_ui_click, &"UI", -5.0, _rng.randf_range(0.97, 1.04))
	vibrate(6)


func play_ui_open() -> void:
	_play_one_shot(_ui_open, &"UI", -6.0, 1.0)


func play_ui_close() -> void:
	_play_one_shot(_ui_close, &"UI", -6.0, 1.0)


func play_upgrade_buy() -> void:
	_play_one_shot(_upgrade_buy, &"UI", -3.0, 1.04)
	vibrate(18)


func play_station_unlock() -> void:
	_play_one_shot(_station_latch, &"SFX", -4.0, 1.0)
	_play_one_shot(_station_unlock, &"UI", -3.5, 1.0)
	vibrate(32)


func play_district_clear() -> void:
	_play_one_shot(_district_clear, &"UI", -2.0, 1.0)
	vibrate(45)


func vibrate(duration_ms: int) -> void:
	if not haptics_enabled:
		return
	if OS.has_feature("android") or OS.has_feature("ios"):
		Input.vibrate_handheld(duration_ms)


func _play_one_shot(stream: AudioStream, bus: StringName, volume_db: float, pitch: float) -> void:
	if not sound_enabled or stream == null or AudioManager == null:
		return
	AudioManager.play_sfx(stream, bus, volume_db, pitch)


func _pick_varied_index(count: int, last_idx: int) -> int:
	if count <= 1:
		return 0
	var idx: int = _rng.randi_range(0, count - 1)
	if idx == last_idx:
		idx = (idx + 1) % count
	return idx
