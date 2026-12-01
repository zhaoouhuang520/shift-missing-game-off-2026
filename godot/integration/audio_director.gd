extends Node

const AUDIO_PATH := "res://integration/audio/"
const MUSIC_DB := -8.0
const SILENT_DB := -80.0
const DEFAULT_MUSIC := 0.72
const DEFAULT_EFFECTS := 0.82

var scene_key := ""
var _decks: Array[AudioStreamPlayer] = []
var _active_deck := 0
var _fade: Tween
var _mix_fade: Tween
var _voices := {}
var _music_bus := -1
var _effects_bus := -1
var _muted := false
var _external := false
var _overlay := false
var _music_gain := DEFAULT_MUSIC
var _effects_gain := DEFAULT_EFFECTS

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music_bus = AudioServer.get_bus_index(&"ShiftMusic")
	_effects_bus = AudioServer.get_bus_index(&"ShiftEffects")
	for index in range(2):
		var deck := AudioStreamPlayer.new()
		deck.name = "MusicDeck%d" % index
		deck.bus = &"ShiftMusic"
		deck.volume_db = SILENT_DB
		_decks.append(deck)
		add_child(deck)
	_sync_mixer(false)

static func volume_option(value: Variant, default_value: float) -> float:
	if not (value is int or value is float) or not is_finite(float(value)):
		return default_value
	return clampf(float(value),0.0,1.0)

func apply_settings(options: Dictionary) -> void:
	var mute := bool(options.get("muted",false))
	var music := volume_option(options.get("music_volume"),DEFAULT_MUSIC)
	var effects := volume_option(options.get("effects_volume"),DEFAULT_EFFECTS)
	if mute == _muted and is_equal_approx(music,_music_gain) and is_equal_approx(effects,_effects_gain):
		return
	_muted = mute
	_music_gain = music
	_effects_gain = effects
	_sync_mixer(false)

func set_external_trial(value: bool) -> void:
	if _external != value:
		_external = value
		_sync_mixer(true)

func set_overlay(value: bool) -> void:
	if _overlay != value:
		_overlay = value
		_sync_mixer(true)

func _db(gain: float) -> float:
	return linear_to_db(gain) if gain > 0.0001 else SILENT_DB

func _sync_mixer(fade_music: bool) -> void:
	if _music_bus < 0 or _effects_bus < 0:
		return
	AudioServer.set_bus_mute(_music_bus,_muted or _music_gain <= 0.0)
	AudioServer.set_bus_mute(_effects_bus,_muted or _effects_gain <= 0.0)
	AudioServer.set_bus_volume_db(_effects_bus,_db(_effects_gain))
	var target := SILENT_DB if _external else _db(_music_gain) - (5.0 if _overlay else 0.0)
	if _mix_fade and _mix_fade.is_valid():
		_mix_fade.kill()
	if not fade_music:
		AudioServer.set_bus_volume_db(_music_bus,target)
		return
	_mix_fade = create_tween().set_ignore_time_scale()
	_mix_fade.tween_method(_set_music_db,AudioServer.get_bus_volume_db(_music_bus),target,0.25)

func _set_music_db(value: float) -> void:
	AudioServer.set_bus_volume_db(_music_bus,value)

func set_scene(key: String) -> void:
	if scene_key == key:
		return
	var asset := AUDIO_PATH + key + ".wav"
	if not ResourceLoader.exists(asset):
		return
	var source := load(asset) as AudioStreamWAV
	if source == null:
		return
	var loop := source.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_begin = 0
	loop.loop_end = roundi(loop.get_length()*loop.mix_rate)
	if _fade and _fade.is_valid():
		_fade.kill()
	var previous := _decks[_active_deck]
	var previous_gain := db_to_linear(previous.volume_db) if previous.playing else 0.0
	var next_gain := db_to_linear(MUSIC_DB)
	_active_deck = 1 - _active_deck
	var next := _decks[_active_deck]
	next.stop()
	next.stream = loop
	next.volume_db = SILENT_DB
	next.play()
	scene_key = key
	_fade = create_tween().set_ignore_time_scale()
	_fade.tween_method(func(amount: float):
		next.volume_db = _db(next_gain * sin(amount * PI * 0.5))
		previous.volume_db = _db(previous_gain * cos(amount * PI * 0.5))
	,0.0,1.0,0.85)
	_fade.finished.connect(previous.stop)

func cue(name: String) -> void:
	if _muted or _external or _effects_gain <= 0.0:
		return
	var voice: AudioStreamPlayer = _voices.get(name)
	if voice == null:
		var asset := AUDIO_PATH + "cue_" + name + ".wav"
		if not ResourceLoader.exists(asset):
			return
		voice = AudioStreamPlayer.new()
		voice.bus = &"ShiftEffects"
		voice.max_polyphony = 2
		voice.stream = load(asset)
		match name:
			"tap", "jump": voice.volume_db = -13.0
			"land": voice.volume_db = -12.0
			_: voice.volume_db = -9.0
		_voices[name] = voice
		add_child(voice)
	voice.play()

func _exit_tree() -> void:
	for transition in [_fade,_mix_fade]:
		if transition and transition.is_valid():
			transition.kill()
	for deck in _decks:
		deck.stop()
