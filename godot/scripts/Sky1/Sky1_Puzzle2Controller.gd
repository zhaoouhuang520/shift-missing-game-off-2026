class_name Sky1_Puzzle2Controller
extends Node2D

## Puzzle 2 under Sky1/Flow/Puzzle2.
##
## - The Ceiling starts hidden and without collision.
## - Lever toggles a persistent "on" state.
## - Sensor activates the Ceiling for sensor_duration seconds, then returns to
##   the state requested by Lever.
## - Player soul touching Soul collects it and reports to FlowController.

@export var lever: Collections
@export var sensor: Collections
@export var soul: Collections
@export var ceiling: StaticBody2D
@export var ceiling_visual: Polygon2D
@export var sensor_duration := 5.0
@export var flow_controller_path: NodePath = ^".."
var timed_only := false

var _flow: FlowController
var _lever_on := false
var _sensor_time_left := 0.0
var _sensor_player_inside := false
var _collected := false

func _ready() -> void:
	_resolve_nodes()

	if is_instance_valid(lever):
		var lever_callback := Callable(self, "_on_lever_interacted")
		if not lever.is_connected("interacted", lever_callback):
			lever.interacted.connect(lever_callback)
	# Sensor is contact-triggered, not interacted with E. Do not connect its
	# `interacted` signal; _process() checks its radius every frame instead.

	_set_ceiling_active(false)

	_flow = get_node_or_null(flow_controller_path) as FlowController
	if _flow == null:
		_flow = get_tree().get_first_node_in_group("flow_controller") as FlowController
	if _flow == null:
		push_warning("Sky1_Puzzle2Controller: FlowController not found.")

func _process(delta: float) -> void:
	if _sensor_time_left > 0.0:
		_sensor_time_left = maxf(0.0, _sensor_time_left - delta)
		if _sensor_time_left == 0.0:
			# The sensor's temporary contribution expired. Keep the ceiling on
			# only if the persistent Lever is still on.
			_set_ceiling_active(_lever_on)

	var player := get_tree().get_first_node_in_group("player") as Node2D
	_update_sensor_contact(player)

	if _collected or not is_instance_valid(soul):
		return
	if not is_instance_valid(player):
		return
	if player.get("ghost") != true:
		return
	if player.global_position.distance_to(soul.global_position) <= soul.radius:
		_collect_soul()

func _update_sensor_contact(player: Node2D) -> void:
	if not is_instance_valid(sensor) or not is_instance_valid(player):
		return
	var inside := player.global_position.distance_to(sensor.global_position) <= sensor.radius
	# Sensors only react to the grounded body, never to the soul/ghost.
	# Remember the overlap so returning to the body while still inside does
	# not count as a fresh contact until the player leaves and re-enters.
	if player.get("ghost") == true:
		_sensor_player_inside = inside
		return
	# Edge-trigger: entering the sensor radius activates it once. Standing
	# inside does not restart the 5-second timer every frame; leave and touch
	# it again to trigger another pulse.
	if inside and not _sensor_player_inside:
		_sensor_player_inside = true
		_activate_sensor()
	elif not inside:
		_sensor_player_inside = false

func _activate_sensor() -> void:
	_sensor_time_left = maxf(0.0, sensor_duration)
	_set_ceiling_active(_lever_on or _sensor_time_left > 0.0)
	print("[Puzzle2] sensor contact -> on for %.1fs" % sensor_duration)

func _resolve_nodes() -> void:
	if lever == null:
		lever = get_node_or_null("Lever") as Collections
	if sensor == null:
		sensor = get_node_or_null("Sensor") as Collections
	if soul == null:
		soul = get_node_or_null("Soul") as Collections
	if ceiling == null:
		ceiling = get_node_or_null("Ceiling") as StaticBody2D
	if ceiling_visual == null and is_instance_valid(ceiling):
		ceiling_visual = ceiling.get_node_or_null("Visual") as Polygon2D

func _on_lever_interacted(kind: String, _data: Dictionary) -> void:
	if kind != "lever":
		return
	if timed_only:
		_activate_sensor()
		return
	_lever_on = not _lever_on
	_set_ceiling_active(_lever_on or _sensor_time_left > 0.0)
	print("[Puzzle2] lever -> ", "on" if _lever_on else "off")

func _set_ceiling_active(active: bool) -> void:
	if not is_instance_valid(ceiling):
		return
	ceiling.visible = active
	ceiling.collision_layer = 1 if active else 0
	if is_instance_valid(ceiling_visual):
		ceiling_visual.visible = active
	for node in ceiling.find_children("*", "CollisionShape2D", true, false):
		if node is CollisionShape2D:
			node.set_deferred("disabled", not active)

func _collect_soul() -> void:
	if (timed_only and _sensor_time_left <= 0.0) or (_flow != null and not _flow.can_collect(soul)):
		return
	_collected = true
	soul.visible = false
	soul.interaction_enabled = false
	soul.queue_redraw()
	print("[Puzzle2] soul collected")
	if _flow != null:
		_flow.collect(soul)
	else:
		push_warning("Sky1_Puzzle2Controller: cannot report soul, FlowController missing.")

func reset_puzzle() -> void:
	_collected = false
	_lever_on = false
	_sensor_time_left = 0.0
	_sensor_player_inside = false
	if is_instance_valid(soul):
		soul.visible = true
		soul.interaction_enabled = true
		soul.queue_redraw()
	_set_ceiling_active(false)
