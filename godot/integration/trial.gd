extends Node

const Combat = preload("res://integration/overload_trial_combat.gd")
const BattleView = preload("res://integration/overload_trial_view.gd")
const Loc = preload("res://integration/loc.gd")
const ATTACK_KEYS := [KEY_SHIFT, KEY_SPACE, KEY_J]
const MIN_PRESS_GAP := 0.08
const COMBO_WINDOW := 0.20
const SHORT_PRESS := 0.12

var game: Node
var _layer: CanvasLayer
var _view: BattleView
var _model: Combat
var _page := ""
var _mode := "story"
var _pressed := {}
var _gesture_time := 0.0
var _last_press := -10.0
var _press_started := -1.0
var _short_fired := false
var _mouse_target := Vector2.ZERO
var _follow_mouse := false
var _pending_tier := 0
var _result_saved := true
var _last_blocked_frame := -1

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func is_active() -> bool:
	return is_instance_valid(_layer)

func blocks_station_input() -> bool:
	return is_active() or Engine.get_process_frames() <= _last_blocked_frame

func start() -> void:
	if is_active() or not game.active or game.room_id != "R0" or not game._zone_open("R0"):
		return
	_mode = "story"
	_layer = CanvasLayer.new()
	_layer.layer = 50
	add_child(_layer)
	_view = BattleView.new()
	_view.reduced_motion = game.options.get("reduced_motion", false)
	_view.action_requested.connect(_on_action)
	_view.loadout_requested.connect(_assign_skill)
	_view.touch_attack.connect(func(pressed: bool): _set_button("touch", pressed))
	_layer.add_child(_view)
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.station_ui.hide()
	get_tree().paused = true
	_new_run("ready")

func _new_run(page: String) -> void:
	_model = Combat.new()
	_model.configure({"blessings": ["g", "q", "f"], "language": Loc.lang, "mode": _mode})
	_view.model = _model
	_mouse_target = _model.position
	_follow_mouse = false
	_pending_tier = 0
	_result_saved = true
	_gesture_time = 0.0
	_clear_gestures()
	_set_screen(page)

func _set_screen(page: String, details: Dictionary = {}) -> void:
	_page = page
	if page != "play":
		_clear_gestures()
	game.soundtrack.set_overlay(page != "play")
	var metadata := details.duplicate()
	metadata["mode"] = _mode
	metadata["has_import"] = not OS.has_feature("web") and not game.desktop_trial_attempt.is_empty()
	_view.show_screen(page, metadata)

func _on_action(action: String, index: int) -> void:
	if not is_active():
		return
	match action:
		"start":
			if _page == "ready":
				_new_run("play")
				game.play_cue("permit")
		"toggle_mode":
			if _page == "ready":
				_mode = "story" if _mode == "classic" else "classic"
				_new_run("ready")
		"loadout":
			if _page == "pause":
				_set_screen("loadout")
		"back_to_pause":
			if _page == "loadout":
				_set_screen("pause")
		"pause":
			if _page == "play":
				_set_screen("pause")
		"resume":
			if _page == "pause":
				_model.resume_grace()
				_set_screen("play")
		"choose":
			if _page == "upgrade" and index >= 0 and index < _model.choices.size():
				_model.choose(index)
				game.play_cue("page")
				_model.resume_grace()
				_set_screen("play" if _model.choices.is_empty() else "upgrade")
		"retry":
			if _page in ["pause", "result"] and _result_saved:
				_new_run("play")
		"retry_save":
			if _page == "result" and not _result_saved:
				_record_result()
		"language":
			if _page in ["ready", "pause", "result"]:
				if Loc.toggle():
					game.on_language_changed()
					_model.set_language(Loc.lang)
				if _page == "result":
					_show_result()
				else:
					_set_screen(_page)
		"return":
			if _page in ["ready", "pause", "result"] and _result_saved:
				_close()
		"discard":
			if _page == "result" and not _result_saved:
				_close()

func _assign_skill(skill: String, target: String) -> void:
	if _page != "loadout":
		return
	var assigned := _model.assign_skill(skill, target)
	game.play_cue("latch" if assigned else "locked")
	_set_screen("loadout", {"active_skill": skill, "assignment_failed": not assigned})

func _close() -> void:
	_last_blocked_frame = Engine.get_process_frames() + 1
	_clear_gestures()
	_layer.hide()
	_layer.queue_free()
	_layer = null
	_view = null
	_model = null
	_page = ""
	game.station_ui.show()
	game.station_ui.show_game()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_active() and _page == "play":
		_set_screen("pause")

func _input(event: InputEvent) -> void:
	if not is_active():
		return
	if event is InputEventKey:
		var code: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		if code == KEY_ESCAPE and event.pressed and not event.echo:
			match _page:
				"play": _on_action("pause", -1)
				"pause": _on_action("resume", -1)
				"loadout": _on_action("back_to_pause", -1)
				"ready", "result": _on_action("return", -1)
			get_viewport().set_input_as_handled()
		elif _page == "upgrade" and not event.echo and event.pressed and code >= KEY_1 and code <= KEY_3:
			_on_action("choose", code - KEY_1)
			get_viewport().set_input_as_handled()
		elif _page == "play" and code in ATTACK_KEYS:
			if not event.echo:
				_set_button(code, event.pressed)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _page == "play":
		_mouse_target = _view.arena_point(event.position).clamp(Vector2.ZERO, _model.arena)
		_follow_mouse = true

func _unhandled_input(event: InputEvent) -> void:
	if not is_active() or _page != "play":
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_set_button("mouse", event.pressed)
		get_viewport().set_input_as_handled()

func _set_button(identity: Variant, pressed: bool) -> void:
	if _page != "play":
		return
	var was_pressed := not _pressed.is_empty()
	if pressed:
		_pressed[identity] = true
	else:
		_pressed.erase(identity)
	if pressed and not was_pressed:
		var gap := _gesture_time - _last_press
		if gap < MIN_PRESS_GAP:
			return
		_press_started = _gesture_time
		_short_fired = false
		_cast("tap")
		if gap <= COMBO_WINDOW:
			_cast("combo")
		_last_press = _gesture_time
	elif not pressed and was_pressed and _pressed.is_empty() and _press_started >= 0.0:
		_update_hold()
		_model.set_holding(false)
		_press_started = -1.0

func _clear_gestures() -> void:
	_pressed.clear()
	_press_started = -1.0
	_last_press = -10.0
	_short_fired = false
	if is_instance_valid(_model):
		_model.cancel_holding()

func _update_hold() -> void:
	if _press_started >= 0.0 and not _short_fired and _gesture_time - _press_started >= SHORT_PRESS:
		_short_fired = true
		_cast("short")
		_model.set_holding(true)

func _cast(slot: String) -> void:
	if _model.cast(slot):
		game.play_cue("tap" if slot == "tap" else "latch")

func _process(delta: float) -> void:
	if not is_active():
		return
	if _page == "play":
		var dt := minf(delta, 0.034)
		_gesture_time += dt
		_update_hold()
		var movement := Input.get_vector("left", "right", "depth_up", "depth_down")
		if _view.touch_movement.length_squared() > 0.0:
			movement = _view.touch_movement
			_follow_mouse = false
		elif movement.length_squared() > 0.0:
			_follow_mouse = false
			_mouse_target = _model.position + movement * 180.0
		elif _follow_mouse:
			movement = ((_mouse_target - _model.position) / 43.75).limit_length()
		var previous_hp := _model.hp
		var previous_wave := _model.wave_index
		_model.advance(dt, movement, _mouse_target)
		if _model.hp < previous_hp:
			game.play_cue("respawn")
		if _model.wave_index > previous_wave:
			game.play_cue("wind" if _model.wave_index == 9 else "latch")
		if not _model.result.is_empty():
			_pending_tier = _model.result_tier()
			_record_result()
		elif not _model.choices.is_empty():
			game.play_cue("permit")
			_set_screen("upgrade")
	_view.refresh()

func _record_result() -> void:
	_result_saved = _pending_tier == 0 or game.accept_trial_result(_pending_tier)
	_show_result()

func _show_result() -> void:
	_set_screen("result", {
		"tier": _pending_tier,
		"saved": _result_saved,
		"failed": _model.result == "dead",
	})

# Older Windows runs kept the attempt in the save and showed the signed result in their own window.
# The attempt alone cannot distinguish a qualifying run. Read the credential only on player action.
func import_legacy_result() -> bool:
	if not OS.has_feature("web") and submit_receipt(DisplayServer.clipboard_get()):
		return true
	game.notice(Loc.pick("找不到这份工单的旧战绩。可在接入椅直接再试。", "No saved result for this work order. You can retry at the jack-in chair."))
	return false

func submit_receipt(code: String) -> bool:
	if OS.has_feature("web") or game.room_id != "R0" or game.desktop_trial_attempt.is_empty():
		return false
	var normalized := code.strip_edges().to_upper()
	var attempt: String = game.desktop_trial_attempt
	for tier in range(1, 4):
		if normalized == desktop_receipt(attempt, tier):
			return game.accept_trial_result(tier, true)
	return false

func desktop_receipt(attempt: String, tier: int) -> String:
	var digest := ("%s:%d" % [attempt, tier]).sha256_text().left(6).to_upper()
	return "ARC%d-%s" % [tier, digest]

