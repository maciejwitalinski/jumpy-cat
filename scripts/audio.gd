class_name AudioBus
extends Node

signal sfx_played(name: String)

const SFX_PATH: String = "res://assets/audio/sfx/%s.ogg"
const MUSIC_PATH: String = "res://assets/audio/music/%s.ogg"
const SETTINGS_PATH: String = "user://audio.cfg"
const POOL_SIZE: int = 8
const PITCH_JITTER: float = 0.05
const MUSIC_DB: float = -9.0
const MUSIC_DUCKED_DB: float = -22.0
const MUSIC_FADE: float = 0.9
const FAST_MUSIC_FROM_BAND: int = 2  # every 100 floors is one band
const SFX_DB: Dictionary = {"land": -3.0, "ui_pause": -6.0, "game_over": -4.0, "breakable_crack": -2.0}
const TODO_SFX: Array[String] = [
	"jump_release",
	"land",
	"bounce",
	"slide_complete",
	"breakable_crack",
	"breakable_break",
	"combo_bump",
	"death",
	"game_over",
	"ui_start",
	"ui_pause",
]

var _pool: Array[AudioStreamPlayer] = []
var _next_voice: int = 0
var _streams: Dictionary = {}
var _music: Array[AudioStreamPlayer] = []
var _music_active: int = 0
var _music_id: String = ""
var _fades: Array[Dictionary] = []  # {player, from, to, start_us, dur}; wall-clock driven (Engine.time_scale is 0 while paused)
var _band: int = 0
var music_on: bool = true
var sound_on: bool = true
var ad_muted: bool = false  # everything silent while an ad plays (Ads autoload)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # keep fading/ducking while the game is paused (time_scale 0)
	_setup_buses()
	for i in POOL_SIZE:
		var voice := AudioStreamPlayer.new()
		voice.bus = "SFX"
		add_child(voice)
		_pool.append(voice)
	for i in 2:
		var player := AudioStreamPlayer.new()
		player.volume_db = -80.0
		player.bus = "Music"
		add_child(player)
		_music.append(player)
	GameFlow.state_changed.connect(_on_flow_state_changed)
	_on_flow_state_changed(GameFlow.state)


func _setup_buses() -> void:
	for bus_name: String in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK:
		music_on = bool(config.get_value("audio", "music", true))
		sound_on = bool(config.get_value("audio", "sound", true))
	_apply_mute()


func set_music_on(value: bool) -> void:
	music_on = value
	_apply_mute()
	_save_settings()


func set_sound_on(value: bool) -> void:
	sound_on = value
	_apply_mute()
	_save_settings()


# "Sound off" silences everything (Master); "music off" silences only the music bus.
func _apply_mute() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), not sound_on or ad_muted)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), not music_on)


func set_ad_muted(value: bool) -> void:
	ad_muted = value
	_apply_mute()


func _save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("audio", "music", music_on)
	config.set_value("audio", "sound", sound_on)
	config.save(SETTINGS_PATH)


func sfx(name: String, pitch: float = 1.0) -> void:
	if not name in TODO_SFX:
		return
	sfx_played.emit(name)
	var stream: AudioStream = _load(SFX_PATH % name, false)
	if stream == null:
		return
	var voice: AudioStreamPlayer = _pool[_next_voice]
	_next_voice = (_next_voice + 1) % POOL_SIZE
	voice.stream = stream
	voice.volume_db = float(SFX_DB.get(name, 0.0))
	voice.pitch_scale = pitch * randf_range(1.0 - PITCH_JITTER, 1.0 + PITCH_JITTER)
	voice.play()


# Tower band the hero has reached; from FAST_MUSIC_FROM_BAND on the game track switches to the fast one.
func set_band(band: int) -> void:
	_band = band
	if GameFlow.state == GameFlow.State.PLAY:
		_play_music(_game_track())


func _game_track() -> String:
	return "music_game_fast" if _band >= FAST_MUSIC_FROM_BAND else "music_game"


func _on_flow_state_changed(new_state: int) -> void:
	match new_state:
		GameFlow.State.MENU:
			_play_music("music_menu")
		GameFlow.State.PLAY:
			if _music_id == "jingle_game_over" or _music_id == "music_menu":
				_band = 0
			_play_music(_game_track())
		GameFlow.State.PAUSED, GameFlow.State.REVIVE_OFFER, GameFlow.State.AD:
			_fade_active(MUSIC_DUCKED_DB, 0.25)
		GameFlow.State.GAME_OVER:
			_play_music("jingle_game_over", false)


func _play_music(id: String, loop: bool = true) -> void:
	if id == _music_id:
		_fade_active(MUSIC_DB, 0.25)  # same track (e.g. resume after pause): just un-duck
		return
	var stream: AudioStream = _load(MUSIC_PATH % id, loop)
	if stream == null:
		return
	_music_id = id
	var old: AudioStreamPlayer = _music[_music_active]
	_music_active = 1 - _music_active
	var incoming: AudioStreamPlayer = _music[_music_active]
	incoming.stream = stream
	incoming.volume_db = -80.0
	incoming.play()
	_start_fade(incoming, MUSIC_DB, MUSIC_FADE)
	_start_fade(old, -80.0, MUSIC_FADE, true)


func _fade_active(db: float, seconds: float) -> void:
	var player: AudioStreamPlayer = _music[_music_active]
	if player.playing:
		_start_fade(player, db, seconds)


func _start_fade(player: AudioStreamPlayer, to_db: float, seconds: float, stop_after: bool = false) -> void:
	_fades = _fades.filter(func(f: Dictionary) -> bool: return f.player != player)
	_fades.append({"player": player, "from": player.volume_db, "to": to_db, "start_us": Time.get_ticks_usec(), "dur": seconds, "stop": stop_after})


func _process(_delta: float) -> void:
	if _fades.is_empty():
		return
	var now: int = Time.get_ticks_usec()
	var running: Array[Dictionary] = []
	for f: Dictionary in _fades:
		var player: AudioStreamPlayer = f.player
		var k: float = clampf(float(now - int(f.start_us)) / 1000000.0 / maxf(float(f.dur), 0.001), 0.0, 1.0)
		player.volume_db = lerpf(float(f.from), float(f.to), k)
		if k >= 1.0:
			if f.stop:
				player.stop()
		else:
			running.append(f)
	_fades = running


func _load(path: String, loop: bool) -> AudioStream:
	var key: String = "%s|%s" % [path, loop]
	if _streams.has(key):
		return _streams[key]
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		var loaded: Resource = load(path)
		if loaded is AudioStreamOggVorbis:
			stream = (loaded as AudioStreamOggVorbis).duplicate()
			(stream as AudioStreamOggVorbis).loop = loop
	_streams[key] = stream
	return stream
