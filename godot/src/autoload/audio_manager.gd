extends Node
## AudioManager autoload with 12-channel pooled SFX (4 priority slots),
## crossfading music playback, and dual ambient bed channels with low-pass control.

const SFX_POOL_SIZE: int = 12
const PRIORITY_SFX_SLOTS: int = 4
const AMBIENT_CHANNELS: int = 2

var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _priority_cursor: int = 0
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _active_music_is_a: bool = true
var _ambient_players: Array[AudioStreamPlayer] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in range(SFX_POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "SfxPlayer_%d" % i
		player.bus = &"UI" if i >= (SFX_POOL_SIZE - PRIORITY_SFX_SLOTS) else &"SFX"
		add_child(player)
		_sfx_pool.append(player)

	_music_a = AudioStreamPlayer.new()
	_music_a.name = "MusicPlayerA"
	_music_a.bus = &"Music"
	add_child(_music_a)

	_music_b = AudioStreamPlayer.new()
	_music_b.name = "MusicPlayerB"
	_music_b.bus = &"Music"
	add_child(_music_b)

	for ch in range(AMBIENT_CHANNELS):
		var amb := AudioStreamPlayer.new()
		amb.name = "AmbientPlayer_%d" % ch
		amb.bus = &"Ambient" if AudioServer.get_bus_index(&"Ambient") != -1 else &"Master"
		add_child(amb)
		_ambient_players.append(amb)

	EventBus.audio_sfx_requested.connect(play_sfx)
	EventBus.audio_music_requested.connect(play_music)
	if EventBus.has_signal("audio_ambient_requested"):
		EventBus.audio_ambient_requested.connect(play_ambient)


func play_sfx(
	stream: AudioStream,
	bus: StringName = &"SFX",
	volume_db: float = 0.0,
	pitch_scale: float = 1.0
) -> void:
	if stream == null or _sfx_pool.is_empty():
		return
	var regular_count: int = SFX_POOL_SIZE - PRIORITY_SFX_SLOTS
	var player: AudioStreamPlayer
	if bus == &"UI":
		var idx: int = regular_count + _priority_cursor
		_priority_cursor = (_priority_cursor + 1) % PRIORITY_SFX_SLOTS
		player = _sfx_pool[idx]
	else:
		player = _sfx_pool[_sfx_cursor]
		_sfx_cursor = (_sfx_cursor + 1) % regular_count
	player.stop()
	player.stream = stream
	player.bus = bus if AudioServer.get_bus_index(bus) != -1 else &"Master"
	player.volume_db = volume_db
	player.pitch_scale = maxf(0.05, pitch_scale)
	player.play()


func play_music(stream: AudioStream, fade_duration: float = 0.6) -> void:
	var incoming: AudioStreamPlayer = _music_b if _active_music_is_a else _music_a
	var outgoing: AudioStreamPlayer = _music_a if _active_music_is_a else _music_b
	_active_music_is_a = not _active_music_is_a

	incoming.stop()
	incoming.stream = stream
	if stream != null:
		incoming.volume_db = -40.0 if fade_duration > 0.0 else 0.0
		incoming.play()

	if fade_duration <= 0.0:
		outgoing.stop()
		return

	var tween: Tween = create_tween()
	tween.set_parallel(true)
	if stream != null:
		tween.tween_property(incoming, "volume_db", 0.0, fade_duration)
	if outgoing.playing:
		tween.tween_property(outgoing, "volume_db", -40.0, fade_duration)
		tween.chain().tween_callback(outgoing.stop)


func play_ambient(stream: AudioStream, channel: int = 0, fade_duration: float = 1.2) -> void:
	if _ambient_players.is_empty():
		return
	var ch: int = clampi(channel, 0, _ambient_players.size() - 1)
	var player: AudioStreamPlayer = _ambient_players[ch]
	if stream == null:
		if fade_duration <= 0.0 or not player.playing:
			player.stop()
			player.stream = null
			return
		var fade_out: Tween = create_tween()
		fade_out.tween_property(player, "volume_db", -40.0, fade_duration)
		fade_out.tween_callback(player.stop)
		return

	player.stop()
	player.stream = stream
	player.bus = &"Ambient" if AudioServer.get_bus_index(&"Ambient") != -1 else &"Master"
	player.volume_db = -40.0 if fade_duration > 0.0 else 0.0
	player.play()
	if fade_duration > 0.0:
		var fade_in: Tween = create_tween()
		fade_in.tween_property(player, "volume_db", 0.0, fade_duration)


func set_ambient_lowpass_cutoff(cutoff_hz: float) -> void:
	var bus_idx: int = AudioServer.get_bus_index(&"Ambient")
	if bus_idx == -1 or AudioServer.get_bus_effect_count(bus_idx) <= 0:
		return
	var fx: AudioEffect = AudioServer.get_bus_effect(bus_idx, 0)
	if fx is AudioEffectLowPassFilter:
		(fx as AudioEffectLowPassFilter).cutoff_hz = clampf(cutoff_hz, 400.0, 20000.0)


func set_bus_volume_linear(bus_name: StringName, linear: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	var clamped: float = clampf(linear, 0.0, 1.5)
	AudioServer.set_bus_mute(idx, clamped <= 0.0001)
	if clamped > 0.0001:
		AudioServer.set_bus_volume_db(idx, linear_to_db(clamped))


func get_bus_volume_linear(bus_name: StringName) -> float:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx == -1 or AudioServer.is_bus_mute(idx):
		return 0.0
	return db_to_linear(AudioServer.get_bus_volume_db(idx))
