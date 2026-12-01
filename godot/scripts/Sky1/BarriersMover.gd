class_name BarriersMover
extends Collections

## Sensor-driven barrier mover.
##
## Attach to a Sensor (Collections). Every child GlassWall/SpecialBarriers is
## moved to its own `MoveTarget` Marker2D when the player touches the sensor,
## and moved back to its starting position when the player leaves.
##
## Each child destination is configured by that child's MoveTarget node. If a
## child has no MoveTarget, default_target_offset is used. move_duration can be
## overridden per target with the `move_duration` metadata value.

@export var move_duration := 2.0
@export var default_target_offset := Vector2(0, -164)

var _walls: Array[Dictionary] = []
var _tweens: Array[Tween] = []
var _active := false

func _ready() -> void:
	super._ready()
	# This sensor is contact-triggered, not an E-interactable object.
	interaction_enabled = false

	for child in get_children():
		if not child is SpecialBarriers:
			continue
		if not str(child.name).to_lower().contains("glasswall"):
			continue
		var marker := child.get_node_or_null("MoveTarget") as Node2D
		var duration := move_duration
		if marker != null and marker.has_meta("move_duration"):
			duration = float(marker.get_meta("move_duration"))
		var start := (child as Node2D).global_position
		var target := start + default_target_offset
		if marker != null:
			target = marker.global_position
		_walls.append({
			"node": child as Node2D,
			"start": start,
			"target": target,
			"duration": duration,
		})

	if _walls.is_empty():
		push_warning("BarriersMover: no GlassWall children found.")

func _process(_delta: float) -> void:
	if _walls.is_empty():
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if not is_instance_valid(player):
		return

	# The sensor is body-only: a ghost overlapping it must not move barriers.
	var inside: bool = is_player_in_range(player) and player.get("ghost") != true
	if inside and not _active:
		_active = true
		_move_all(true)
	elif not inside and _active:
		_active = false
		_move_all(false)

func _move_all(to_target: bool) -> void:
	_kill_tweens()
	for entry in _walls:
		var node: Node2D = entry["node"]
		if not is_instance_valid(node):
			continue
		var destination: Vector2 = entry["target"] if to_target else entry["start"]
		var duration: float = entry["duration"]
		if duration <= 0.0:
			node.global_position = destination
			continue
		var tween := create_tween()
		tween.tween_property(node, "global_position", destination, duration) \
			.set_trans(Tween.TRANS_SINE) \
			.set_ease(Tween.EASE_IN_OUT)
		_tweens.append(tween)

func _kill_tweens() -> void:
	for tween in _tweens:
		if tween != null and tween.is_valid():
			tween.kill()
	_tweens.clear()
