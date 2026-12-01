class_name TestRise
extends Area2D

## Attach to an Area2D. The area may contain one trigger shape, or two shapes
## named Begin and Stop (the current RiseArea setup). Entering a Begin shape
## starts the rise; entering a Stop shape stops it and restores the player's
## ghost state.
##
## Ghost players are moved with move_and_collide() so their WASD soul movement
## is preserved. Normal CharacterBody2D bodies are ignored by default; set
## ghost_only = false if a non-soul body should also be lifted.

@export var rise_speed := 10.0
@export var player_gravity := 1050.0
@export var compensate_gravity := true
@export var restore_ghost_on_stop := true
@export var ghost_rise_enabled := true
## Only the player's soul/ghost state may start or stop the rise.
@export var ghost_only := true
@export var player_group := "player"
@export_flags_2d_physics var player_mask := 2

var _bodies: Array[CharacterBody2D] = []
var _shape_names: Array[String] = []

func _ready() -> void:
	monitoring = true
	collision_mask |= int(player_mask)
	add_to_group("rise_areas")
	_cache_shape_names()
	body_shape_entered.connect(_on_body_shape_entered)

## Stops all active lifts without restoring ghost state. Called when the host
## respawns the player before reaching the Stop shape.
func reset_rise() -> void:
	_bodies.clear()

func _cache_shape_names() -> void:
	_shape_names.clear()
	for child in get_children():
		if child is CollisionShape2D:
			_shape_names.append(str(child.name))

func _on_body_shape_entered(_body_rid: RID, body: Node, _body_shape_index: int, local_shape_index: int) -> void:
	if not body is CharacterBody2D or not body.is_in_group(player_group):
		return
	# Normal-state players must not trigger RiseArea. This also keeps a normal
	# body from entering the Stop shape and being converted to ghost state.
	if ghost_only and body.get("ghost") != true:
		return
	if _is_stop_shape(local_shape_index):
		_stop(body)
	else:
		_start(body)

func _is_stop_shape(local_shape_index: int) -> bool:
	var shape_name := ""
	if local_shape_index >= 0 and local_shape_index < _shape_names.size():
		shape_name = _shape_names[local_shape_index]
	var own_name := str(name)
	return shape_name.to_lower().contains("stop") or own_name.to_lower().contains("stop")

func _start(body: CharacterBody2D) -> void:
	if not _bodies.has(body):
		_bodies.append(body)

func _stop(body: CharacterBody2D) -> void:
	_bodies.erase(body)
	if restore_ghost_on_stop:
		_restore_ghost(body)

func _restore_ghost(body: CharacterBody2D) -> void:
	if body.has_method("enter_ghost_state"):
		body.enter_ghost_state()
		return
	if body.get("ghost") == null:
		return
	body.set("ghost", true)
	body.set("collision_mask", 9)
	body.set("motion_mode", CharacterBody2D.MOTION_MODE_FLOATING)
	body.set("ghost_age", 0.0)
	body.set("shell", body.position)
	body.queue_redraw()

func _physics_process(delta: float) -> void:
	for i in range(_bodies.size() - 1, -1, -1):
		var body := _bodies[i]
		if not is_instance_valid(body) or not body.is_inside_tree():
			_bodies.remove_at(i)
			continue
		# If the soul expires mid-rise, drop it from the lift instead of
		# falling back to the normal-body lifting path.
		if ghost_only and body.get("ghost") != true:
			_bodies.remove_at(i)
			continue
		if ghost_rise_enabled and body.get("ghost") == true:
			# Preserve the player's own WASD soul movement and add a small
			# upward displacement through the physics engine.
			body.move_and_collide(Vector2(0, -rise_speed * delta))
			continue
		var gravity_sign := 1.0
		var raw_sign: Variant = body.get("gravity_sign")
		if raw_sign is float or raw_sign is int:
			gravity_sign = float(raw_sign)
		var compensation := player_gravity * delta * gravity_sign if compensate_gravity else 0.0
		body.velocity.y = -rise_speed - compensation
