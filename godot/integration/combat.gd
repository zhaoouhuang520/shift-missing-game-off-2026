extends Node

const Effects = preload("res://integration/combat_effects.gd")
const ATTACK := &"shift_attack"
const BUFFER := 0.08
const CHARGE := 0.14
const LINK_WINDOW := 0.04
const WAVE_REACH := 260.0
const WAVE_SPEED := 1450.0
const FREEZE_SCALE := 0.001
const B := {"start": 0.045, "active": 0.100, "recover": 0.110, "cooldown": 0.26, "reach": Vector2(84, 64), "damage": 1, "knockback": 220.0}
const A := {"start": 0.035, "active": 0.115, "recover": 0.095, "cooldown": 0.20, "reach": Vector2(102, 76), "damage": 2, "knockback": 280.0}
const S := {"start": 0.035, "active": 0.120, "recover": 0.085, "cooldown": 0.18, "reach": Vector2(102, 76), "damage": 2, "knockback": 280.0}

enum Phase { IDLE, CHARGING, STARTUP, ACTIVE, RECOVERY }

var actor: Node
var context: Node
var auto_tick := true
var effects: Node
var _phase := Phase.IDLE
var _remaining := 0.0
var _cooldown := 0.0
var _buffer := 0.0
var _buffer_released := false
var _tier := 0
var _heavy := false
var _facing: Variant = Vector2.RIGHT
var _profile := {}
var _combo := 0
var _combo_time := 0.0
var _hits := {}
var _wave := {}
var _local_stop := 0.0
var _global_stop_end := 0
var _old_scale := 1.0
var _recoil := 0.0
var _hang_time := 0.0
var _hurt_cooldown := 0.0
var _squash := 0.0

func configure(player: Node, settings_owner: Node, tick_automatically: bool = true) -> void:
	actor = player
	context = settings_owner
	auto_tick = tick_automatically

func _ready() -> void:
	name = "ShiftCombat"
	_register_attack()
	actor.add_to_group("shift_attack_actor")
	effects = _make_effects()
	effects.combat = self
	add_child(effects)
	set_physics_process(auto_tick)

func _make_effects() -> Node:
	return Effects.new()

static func _register_attack() -> void:
	if InputMap.has_action(ATTACK):
		return
	InputMap.add_action(ATTACK)
	for key in [KEY_SHIFT, KEY_J]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		InputMap.action_add_event(ATTACK, event)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event(ATTACK, click)

static func attack_profile(tier: int, heavy: bool = false) -> Dictionary:
	if tier < 1 or tier > 3:
		return {}
	var rule := [B, A, S][tier - 1] as Dictionary
	if not heavy or tier == 1:
		return rule.duplicate()
	return {
		"start": CHARGE, "active": rule.active, "recover": rule.recover, "cooldown": 0.45,
		"reach": Vector2(140, 96), "damage": 3, "knockback": 380.0
	}

func _physics_process(delta: float) -> void:
	advance(delta)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_action_pressed(ATTACK) or not enabled():
		return
	_buffer = BUFFER
	_buffer_released = false
	get_viewport().set_input_as_handled()

func enabled() -> bool:
	if not is_instance_valid(context) or not is_instance_valid(actor) or actor.get("ghost") == true:
		return false
	if _attack_tier() == 0:
		return false
	return not context.has_method("combat_input_enabled") or context.combat_input_enabled()

func _attack_tier() -> int:
	var value: Variant = context.get("attack_tier")
	return clampi(int(value), 0, 3) if value != null else 0

func reduced_motion() -> bool:
	return _option("reduced_motion")

func muted() -> bool:
	return _option("muted")

func _option(key: String) -> bool:
	var options: Variant = context.get("options") if is_instance_valid(context) else null
	return bool(options.get(key, false)) if options is Dictionary else false

func advance(delta: float) -> void:
	_release_global_stop()
	if is_hitstopped():
		_local_stop = maxf(0.0, _local_stop - delta)
		return
	_hurt_cooldown = maxf(0.0, _hurt_cooldown - delta)
	_squash = maxf(0.0, _squash - delta)
	if not enabled():
		_buffer = 0.0
		_phase = Phase.IDLE
		_wave.clear()
		return
	if _buffer > 0.0 and not Input.is_action_pressed(ATTACK):
		_buffer_released = true
	_cooldown = maxf(0.0, _cooldown - delta)
	_combo_time = maxf(0.0, _combo_time - delta)
	_step_attack(delta)
	if not _wave.is_empty():
		_step_wave(delta)
	if _buffer > 0.0 and _try_press():
		_buffer = 0.0
	else:
		_buffer = maxf(0.0, _buffer - delta)

func _try_press() -> bool:
	if _phase != Phase.IDLE or _cooldown > 0.0:
		return false
	_tier = _attack_tier()
	if _tier == 1 or _buffer_released:
		_start(false)
	else:
		_phase = Phase.CHARGING
		_remaining = CHARGE
	return true

func _step_attack(delta: float) -> void:
	match _phase:
		Phase.CHARGING:
			_remaining -= delta
			if _remaining <= 0.0:
				_start(true)
			elif not Input.is_action_pressed(ATTACK):
				_start(false)
		Phase.STARTUP:
			_remaining -= delta
			if _remaining <= 0.0:
				_begin_arc(-_remaining)
		Phase.ACTIVE:
			_hit_nearby(Vector2(_profile.reach), false)
			_remaining -= delta
			if _remaining <= 0.0:
				_phase = Phase.RECOVERY
				_remaining += float(_profile.recover)
		Phase.RECOVERY:
			_remaining -= delta
			if _remaining <= 0.0:
				_phase = Phase.IDLE

func _start(heavy: bool) -> void:
	_heavy = heavy
	_profile = attack_profile(_tier, heavy)
	_cooldown = float(_profile.cooldown)
	_hits.clear()
	_wave.clear()
	_facing = _heading()
	_phase = Phase.STARTUP
	_remaining = float(_profile.start)
	if heavy:
		# Holding the key for CHARGE was the heavy attack's startup.
		_begin_arc(0.0)

func _heading() -> Variant:
	var face: Variant = actor.get("facing")
	return Vector2.LEFT if face != null and float(face) < 0.0 else Vector2.RIGHT

func _begin_arc(overshoot: float) -> void:
	_phase = Phase.ACTIVE
	_remaining = maxf(0.0, float(_profile.active) - overshoot)
	_squash = 0.10
	_combo = (_combo % 3) + 1 if _tier >= 2 and _combo_time > 0.0 and not _heavy else 1
	_combo_time = 0.58
	effects.swing(actor.global_position, _facing, _profile.reach, _tier, _heavy, _combo)
	_hit_nearby(Vector2(_profile.reach), false)
	if _tier == 3:
		_wave = {"origin": actor.global_position, "range": 0.0}
		effects.launch_streak(actor.global_position, _facing)

func _step_wave(delta: float) -> void:
	_wave.range = minf(WAVE_REACH, float(_wave.range) + WAVE_SPEED * delta)
	_hit_nearby(Vector2(float(_wave.range), 60.0), true)
	if float(_wave.range) >= WAVE_REACH:
		_wave.clear()

func _hit_nearby(reach: Vector2, wave: bool) -> void:
	var origin: Vector2 = _wave.origin if wave else actor.global_position
	var scope := actor.get_parent()
	for target in get_tree().get_nodes_in_group("shift_attack_target"):
		if not target is Node2D or target.is_queued_for_deletion() or not scope.is_ancestor_of(target):
			continue
		if not target.has_method("take_damage") or _hits.has(target.get_instance_id()):
			continue
		var bounds: Rect2 = target.hit_rect() if target.has_method("hit_rect") else Rect2(target.global_position - Vector2(15, 15), Vector2(30, 30))
		var point := Vector2(clampf(origin.x, bounds.position.x, bounds.end.x), clampf(origin.y, bounds.position.y, bounds.end.y))
		var depth: float = (point.x - origin.x) * _facing.x
		var off_axis := absf(point.y - origin.y)
		# The outer rim tapers so it reads as a swath, not a square.
		var max_depth := reach.x * (1.0 - 0.24 * off_axis / (reach.y * 0.5))
		if depth < -3.0 or depth > max_depth or off_axis > reach.y * 0.5:
			continue
		if (bounds.get_center().x - origin.x) * _facing.x < 0.0:
			continue
		if not _visible_target(origin, point + _facing * 2.0, target):
			continue
		_hit(target, wave)

func _hit(target: Node, wave: bool) -> void:
	var result: Dictionary = target.take_damage({
		"tier": _tier, "damage": 2 if wave else int(_profile.damage), "direction": _facing,
		"knockback": 200.0 if wave else float(_profile.knockback), "heavy": _heavy and not wave,
		"source": actor, "reduced_motion": reduced_motion()
	})
	if not result.get("accepted", false):
		return
	_hits[target.get_instance_id()] = true
	var major := bool(result.get("broken", false)) or (_heavy and not wave)
	effects.impact(result.get("position", target.global_position), _facing, major, bool(result.get("crystal", false)))
	if major:
		_global_stop(0.075)
	elif not is_hitstopped():
		_local_stop = 0.035
	if not wave:
		_set_recoil()

func _set_recoil() -> void:
	_recoil = -_facing.x * 45.0
	_hang_time = 0.06

func _visible_target(origin: Vector2, point: Vector2, target: Node2D) -> bool:
	if origin.distance_squared_to(point) < 1.0:
		return true
	var ray := PhysicsRayQueryParameters2D.create(origin, point, 1 | 4 | 8, [actor.get_rid()])
	var hit: Dictionary = actor.get_world_2d().direct_space_state.intersect_ray(ray)
	return hit.is_empty() or hit.collider == target or target.is_ancestor_of(hit.collider)

func is_hitstopped() -> bool:
	return _local_stop > 0.0 or _global_stop_end > 0

func apply_recoil(delta: float) -> void:
	actor.velocity.x += _recoil
	_recoil = 0.0
	if _hang_time <= 0.0 or actor.is_on_floor():
		_hang_time = 0.0
		return
	var sign_value: Variant = actor.get("gravity_sign")
	var gravity := -1.0 if sign_value == -1.0 else 1.0
	if actor.velocity.y * gravity > 0.0:
		actor.velocity.y = 0.0
	_hang_time = maxf(0.0, _hang_time - delta)

func swing_squash() -> Vector2:
	if reduced_motion():
		return Vector2.ONE
	var intensity := _squash / 0.10
	return Vector2(1.0 + 0.16 * intensity, 1.0 - 0.12 * intensity)

func permits_flip() -> bool:
	return _phase == Phase.IDLE or (_phase == Phase.RECOVERY and _remaining <= LINK_WINDOW)

func cancel_for_flip() -> void:
	_phase = Phase.IDLE
	_remaining = 0.0
	_buffer = 0.0

func hurt(direction: Variant) -> bool:
	if _hurt_cooldown > 0.0 or not is_instance_valid(effects) or actor.get("ghost") == true:
		return false
	_hurt_cooldown = 0.45
	_global_stop(0.065)
	if direction is Vector2 and actor.has_method("play_hurt_feedback"):
		actor.play_hurt_feedback(direction)
	effects.hurt(actor.global_position, direction)
	return true

func _global_stop(duration: float) -> void:
	if _global_stop_end == 0:
		_old_scale = Engine.time_scale
		Engine.time_scale = FREEZE_SCALE
	_global_stop_end = maxi(_global_stop_end, Time.get_ticks_usec() + int(duration * 1000000.0))
	_local_stop = 0.0

func _process(_delta: float) -> void:
	_release_global_stop()

func _release_global_stop() -> void:
	if _global_stop_end > 0 and Time.get_ticks_usec() >= _global_stop_end:
		_restore_scale()

func _restore_scale() -> void:
	if _global_stop_end == 0:
		return
	Engine.time_scale = _old_scale
	_global_stop_end = 0

func _exit_tree() -> void:
	_restore_scale()
