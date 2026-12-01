class_name ScreenControllerConfig
extends Area2D

## Per-boundary configuration read by ScreenController.
## Attach this to a Boundary Area2D and edit `screen_offset` there.
##
## `opposite_boundary` is the boundary that should be re-armed after this
## boundary finishes a screen transition. The setter refuses to point at
## itself, because that would immediately re-trigger the same transition.

@export var screen_offset := Vector2(640, 0)
@export var transition_time := 0.45

var _opposite_boundary: ScreenControllerConfig

## The "other direction" boundary. Assign another Boundary's
## ScreenControllerConfig in the Inspector; self-assignment is rejected.
@export var opposite_boundary: ScreenControllerConfig:
	get:
		return _opposite_boundary
	set(value):
		if value == self:
			push_warning("ScreenControllerConfig: opposite_boundary cannot point to itself.")
			_opposite_boundary = null
			return
		_opposite_boundary = value
		# A paired boundary is bidirectional by definition. Force one_way off
		# here as well, so assigning opposite_boundary after one_way = true
		# cannot leave the two properties in an invalid state.
		if value != null:
			_one_way = false

var _one_way := false
## True means this boundary is a one-way transition. It must be false whenever
## opposite_boundary is set; the setter rejects true in that case.
@export var one_way : bool:
	get:
		return _one_way
	set(value):
		if value and _opposite_boundary != null:
			push_warning("ScreenControllerConfig: one_way must be false while opposite_boundary is set.")
			_one_way = false
			return
		_one_way = value

## Optional physical wall used by one-way boundaries. Assign a StaticBody2D
## that contains the CollisionShape2D you want to use. It stays disabled until
## the player has crossed this boundary and left its Area2D.
@export var one_way_blocker: StaticBody2D

func get_screen_offset() -> Vector2:
	return screen_offset

func get_transition_time() -> float:
	return transition_time
	
func get_one_way() -> bool:
	return one_way
	
func get_opposite_boundary() -> ScreenControllerConfig:
	return _opposite_boundary

func get_one_way_blocker() -> StaticBody2D:
	return one_way_blocker
