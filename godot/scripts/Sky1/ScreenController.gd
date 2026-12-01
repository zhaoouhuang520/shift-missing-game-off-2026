class_name ScreenController
extends Node

## Moves the Camera2D when the player enters any configured Boundary Area2D.
## Attach this to a Node named ScreenController under sky1.
##
## By default every Area2D child is treated as a boundary. Each boundary can
## carry ScreenControllerConfig, whose `screen_offset` is applied to the camera.
## Set ScreenControllerConfig.opposite_boundary on A -> B and B -> A so crossing
## one boundary re-arms the other; an unpaired boundary re-arms itself after
## the player leaves it. Boundaries marked one_way never re-arm; configuring
## opposite_boundary forces one_way to false.
##
## Monitoring is intentionally kept enabled. Instead of switching monitoring
## off (which can re-fire body_entered while the player is still standing in the
## area and make the camera bounce), each boundary has an "armed" flag.
##
## A paired boundary is re-armed after the tween even when the player's body is
## still inside the used boundary. In that case the opposite direction is
## triggered by the player's velocity pointing against the used boundary's
## screen_offset, not by body_entered (which cannot fire again while the body
## stays inside). This fixes walking back across a seam without first leaving
## the trigger area.

@export var screen_offset := Vector2(640, 0)
@export var transition_time := 0.45
@export var camera_path: NodePath = ^"../Camera2D"
@export var boundary_paths: Array[NodePath] = []
@export var player_group := "player"
@export_flags_2d_physics var player_mask := 2

var _camera: Camera2D
var _boundaries: Array[Area2D] = []
var _armed: Dictionary = {}
var _inside: Dictionary = {}
var _rearm_direction: Dictionary = {}
var _rearm_on_exit: Dictionary = {}
var _block_on_exit: Dictionary = {}
var _player: Node2D
var _moving := false
var _active_tween: Tween
var _transition_id := 0

func _ready() -> void:
	_camera = get_node_or_null(camera_path) as Camera2D
	if _camera == null and is_instance_valid(get_parent()):
		_camera = get_parent().get_node_or_null("Camera2D") as Camera2D

	_boundaries = _collect_boundaries()
	for boundary in _boundaries:
		_armed[boundary] = true
		_inside[boundary] = false
		_rearm_on_exit[boundary] = false
		_block_on_exit[boundary] = false
		_setup_boundary(boundary)
	_prepare_one_way_blockers()

func _physics_process(_delta: float) -> void:
	if _moving or not is_instance_valid(_camera) or not is_instance_valid(_player):
		return
	# The body can still be inside the used boundary after a screen switch.
	# In that case body_entered will not fire again. The paired boundary is
	# armed for a velocity-direction trigger instead: its required direction is
	# the reverse of the screen_offset that was just used.
	for boundary in _boundaries:
		if _is_one_way_of(boundary):
			continue
		var wanted: Vector2 = _rearm_direction.get(boundary, Vector2.ZERO)
		if wanted == Vector2.ZERO:
			continue
		if not bool(_armed.get(boundary, false)):
			continue
		var velocity := Vector2.ZERO
		if _player is CharacterBody2D:
			velocity = _player.velocity
		if velocity.dot(wanted) <= 10.0:
			continue
		_rearm_direction.erase(boundary)
		_begin_transition(boundary)
		return

func _collect_boundaries() -> Array[Area2D]:
	var result: Array[Area2D] = []
	for path in boundary_paths:
		var explicit := get_node_or_null(path) as Area2D
		if explicit != null and not result.has(explicit):
			result.append(explicit)
	if not result.is_empty():
		return result
	for node in find_children("*", "Area2D", true, false):
		if node is Area2D:
			result.append(node)
	return result

func _setup_boundary(boundary: Area2D) -> void:
	boundary.collision_mask |= int(player_mask)
	boundary.body_entered.connect(_on_boundary_entered.bind(boundary))
	boundary.body_exited.connect(_on_boundary_exited.bind(boundary))

func _on_boundary_entered(body: Node, boundary: Area2D) -> void:
	if not body.is_in_group(player_group):
		return
	_player = body as Node2D
	_inside[boundary] = true

	# A boundary entered during another transition (common at an overlapping
	# seam) is disarmed until the player leaves it.
	if _moving:
		_armed[boundary] = false
		_rearm_direction.erase(boundary)
		_rearm_on_exit[boundary] = true
		return
	if not bool(_armed.get(boundary, false)):
		return
	_begin_transition(boundary)

func _begin_transition(boundary: Area2D) -> void:
	if _moving or not bool(_armed.get(boundary, false)) or not is_instance_valid(_camera):
		return
	_armed[boundary] = false
	_rearm_direction.erase(boundary)
	_rearm_on_exit[boundary] = false
	_moving = true
	_transition_id += 1
	var transition_id := _transition_id

	var offset := _offset_of(boundary)
	var duration := _duration_of(boundary)
	var target := _camera.position + offset
	if duration <= 0.0:
		_camera.position = target
	else:
		_active_tween = create_tween()
		_active_tween.tween_property(_camera, "position", target, duration) \
			.set_trans(Tween.TRANS_SINE) \
			.set_ease(Tween.EASE_IN_OUT)
		await _active_tween.finished
		if transition_id != _transition_id:
			return
		_active_tween = null

	_arm_one_way_blocker(boundary)
	_rearm_after_transition(boundary)
	_moving = false

## Clear in-flight transitions and re-arm every boundary. Call after a respawn
## so stale opposite-direction state cannot pick the wrong screen offset.
func reset_controller() -> void:
	_transition_id += 1
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = null
	_moving = false
	_player = null
	_rearm_direction.clear()
	for boundary in _boundaries:
		_armed[boundary] = true
		_inside[boundary] = false
		_rearm_on_exit[boundary] = false
		_block_on_exit[boundary] = false
	_prepare_one_way_blockers()

func _rearm_after_transition(used_boundary: Area2D) -> void:
	# A one-way transition never re-arms anything.
	if _is_one_way_of(used_boundary):
		return
	# A paired boundary becomes available again only after the opposite
	# boundary is crossed. This preserves the A -> B -> A cycle.
	var opposite := _opposite_of(used_boundary)
	if opposite == null:
		return

	_armed[opposite] = true
	# If the player is still inside the used boundary (or the opposite one),
	# body_entered cannot fire again for the return direction. Arm a velocity
	# trigger instead: walking against the offset just used means "go back".
	var still_near := bool(_inside.get(used_boundary, false)) or bool(_inside.get(opposite, false))
	var back_direction := -_offset_of(used_boundary)
	if still_near and back_direction.length_squared() > 0.01:
		_rearm_direction[opposite] = back_direction.normalized()

func _on_boundary_exited(body: Node, boundary: Area2D) -> void:
	if not body.is_in_group(player_group):
		return
	_inside[boundary] = false
	_rearm_direction.erase(boundary)
	if bool(_block_on_exit.get(boundary, false)):
		_block_on_exit[boundary] = false
		_activate_one_way_blocker(boundary)
	# Drop stale return-direction entries once the player has left the seam.
	# Keep them only while that opposite boundary still contains the player.
	for candidate in _boundaries:
		if candidate == boundary:
			continue
		if _rearm_direction.has(candidate) and not bool(_inside.get(candidate, false)):
			_rearm_direction.erase(candidate)
	# A boundary skipped during transition is re-armed after the player leaves.
	if bool(_rearm_on_exit.get(boundary, false)):
		_rearm_on_exit[boundary] = false
		_armed[boundary] = true
		return
	# A one-way boundary stays used. Only a non-one-way, unpaired boundary
	# re-arms after the player leaves.
	if _opposite_of(boundary) == null and not _is_one_way_of(boundary):
		_armed[boundary] = true

func _prepare_one_way_blockers() -> void:
	# A one-way blocker must not collide before its boundary is crossed.
	for boundary in _boundaries:
		if not _is_one_way_of(boundary):
			continue
		var blocker := _blocker_of(boundary)
		if blocker != null:
			_set_blocker_shapes(blocker, true)

func _arm_one_way_blocker(boundary: Area2D) -> void:
	if not _is_one_way_of(boundary):
		return
	if _blocker_of(boundary) == null:
		return
	# If the player is still inside the Area2D when the camera finishes moving,
	# wait for body_exited so the wall cannot spawn on top of the player.
	if bool(_inside.get(boundary, false)):
		_block_on_exit[boundary] = true
	else:
		_activate_one_way_blocker(boundary)

func _activate_one_way_blocker(boundary: Area2D) -> void:
	var blocker := _blocker_of(boundary)
	if blocker == null:
		return
	blocker.collision_layer |= 1
	_set_blocker_shapes(blocker, false)

func _blocker_of(boundary: Area2D) -> StaticBody2D:
	if boundary.has_method("get_one_way_blocker"):
		return boundary.get_one_way_blocker()
	return null

func _set_blocker_shapes(blocker: StaticBody2D, disabled: bool) -> void:
	for node in blocker.find_children("*", "CollisionShape2D", true, false):
		if node is CollisionShape2D:
			node.set_deferred("disabled", disabled)

func _offset_of(boundary: Area2D) -> Vector2:
	if boundary.has_method("get_screen_offset"):
		return boundary.get_screen_offset()
	return screen_offset

func _duration_of(boundary: Area2D) -> float:
	if boundary.has_method("get_transition_time"):
		return boundary.get_transition_time()
	return transition_time

func _is_one_way_of(boundary: Area2D) -> bool:
	if boundary.has_method("get_one_way"):
		return boundary.get_one_way()
	return false

func _opposite_of(boundary: Area2D) -> ScreenControllerConfig:
	if not boundary.has_method("get_opposite_boundary"):
		return null
	var opposite: ScreenControllerConfig = boundary.get_opposite_boundary()
	if opposite == null or opposite == boundary or not is_instance_valid(opposite):
		return null
	return opposite
