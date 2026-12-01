class_name FlyToSky
extends Collections

## Plate_Up trigger: stand on the plate and press Q (spirit) to enter the soul
## state. Once the player becomes a ghost while touching the plate, control is
## disabled and the soul flies to target_position; control is then restored.
##
## Plate_Up is still a Collections node for drawing and player proximity, but
## its E interaction is disabled: Q is the trigger.

@export var target_position := Vector2(192.0, 548.0)
@export var keep_x := true
@export var fly_duration := 2.0
var activation_allowed: Callable
var motion_reduced: Callable
signal ascent_started
signal ascent_completed

var _fly_player: CharacterBody2D
var _flight_tween: Tween
var _flying := false
var _used := false
var _last_ghost_state := false
var _initialized := false

func _ready() -> void:
	super._ready()
	# E is not the trigger for this plate.
	interaction_enabled = false

func _process(_delta: float) -> void:
	if _flying or _used:
		return
	if activation_allowed.is_valid() and not activation_allowed.call():
		return

	var player := get_tree().get_first_node_in_group("player") as CharacterBody2D
	if not is_instance_valid(player):
		return

	# Mark the distance as unlimited as soon as the character touches the
	# plate, before Q creates the soul. This prevents the tether/range circle
	# from being drawn on the first ghost frame.
	if is_player_in_range(player):
		player.set("ghost_unlimited_distance", true)
	elif not player.get("ghost"):
		player.set("ghost_unlimited_distance", false)

	var ghost: bool = player.get("ghost") == true
	if not _initialized:
		# Do not fire just because the scene started with an already-ghost
		# player; wait for a real Q transition.
		_initialized = true
		_last_ghost_state = ghost
		return
	# Q is handled by TestCharacter in _physics_process. Watch the transition
	# false -> true while the player is on the plate.
	if ghost and not _last_ghost_state and is_player_in_range(player):
		_start_flight(player)
	_last_ghost_state = ghost

func _start_flight(player: CharacterBody2D) -> void:
	_fly_player = player
	_flying = true
	ascent_started.emit()

	# Q has already created the parked body/shell through attempt_ghost().
	# ghost_unlimited_distance was already set on plate contact; keep the soul
	# alive beyond the normal tether/time limits for this flight.
	_fly_player.set("ghost_unlimited_time", true)
	# FlyToSky is a one-way soul departure: Q must not recall the body.
	_fly_player.set("recall_enabled", false)

	var target := target_position
	if keep_x:
		target.x = _fly_player.global_position.x

	# The player cannot steer while physics processing is off; the tween moves
	# only the soul. The parked body stays at its shell position.
	_fly_player.set_physics_process(false)
	_fly_player.velocity = Vector2.ZERO

	var duration := 0.0 if motion_reduced.is_valid() and motion_reduced.call() else fly_duration
	if duration <= 0.0:
		_fly_player.global_position = target
		_finish_flight()
		return
	_flight_tween = create_tween()
	_flight_tween.tween_property(_fly_player, "global_position", target, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_flight_tween.finished.connect(_finish_flight,CONNECT_ONE_SHOT)

func reset_pre_ascent() -> void:
	if _flight_tween != null and _flight_tween.is_valid():
		_flight_tween.kill()
	_flight_tween = null
	if is_instance_valid(_fly_player):
		_fly_player.set_physics_process(true)
	_fly_player = null
	_flying = false
	_used = false
	_initialized = false
	_last_ghost_state = false

func _finish_flight() -> void:
	_flight_tween = null
	if is_instance_valid(_fly_player):
		_fly_player.velocity = Vector2.ZERO
		_fly_player.set_physics_process(true)
	_flying = false
	_used = true
	ascent_completed.emit()
