class_name Sky1_Puzzle1Controller
extends Node2D

## Puzzle 1 under Sky1/Flow/Puzzle1.
##
## - Lever toggles the configured Wall between soul_wall and glass.
## - The wall starts as soul_wall.
## - The player's soul must touch Soul; that hides the soul and reports the
##   pickup to FlowController.

@export var lever: Collections
@export var wall: SpecialBarriers
@export var soul: Collections
@export var flow_controller_path: NodePath = ^"../../FlowController"

var _flow: FlowController
var _collected := false

func _ready() -> void:
	_resolve_nodes()

	if is_instance_valid(wall):
		# The puzzle always starts closed to the soul.
		wall.barrier_type = "soul_wall"

	if is_instance_valid(lever):
		var callback := Callable(self, "_on_lever_interacted")
		if not lever.is_connected("interacted", callback):
			lever.interacted.connect(callback)

	_flow = get_node_or_null(flow_controller_path) as FlowController
	# The FlowController may be attached directly to the parent Flow node.
	if _flow == null and get_parent() is FlowController:
		_flow = get_parent() as FlowController
	if _flow == null:
		_flow = get_tree().get_first_node_in_group("flow_controller") as FlowController
	if _flow == null:
		push_warning("Sky1_Puzzle1Controller: FlowController not found.")

func _process(_delta: float) -> void:
	if _collected or not is_instance_valid(soul):
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if not is_instance_valid(player):
		return
	if player.get("ghost") != true:
		return
	if player.global_position.distance_to(soul.global_position) <= soul.radius:
		_collect_soul()

func _resolve_nodes() -> void:
	if lever == null:
		lever = get_node_or_null("Lever") as Collections
	if wall == null:
		wall = get_node_or_null("SoulWall1") as SpecialBarriers
	if soul == null:
		soul = get_node_or_null("Soul") as Collections

func _on_lever_interacted(kind: String, _data: Dictionary) -> void:
	if kind != "lever" or not is_instance_valid(wall):
		return
	wall.barrier_type = "glass" if wall.barrier_type == "soul_wall" else "soul_wall"
	print("[Puzzle1] wall -> ", wall.barrier_type)

func _collect_soul() -> void:
	if _flow != null and not _flow.can_collect(soul):
		return
	_collected = true
	soul.visible = false
	soul.interaction_enabled = false
	soul.queue_redraw()
	print("[Puzzle1] soul collected")
	if _flow != null:
		_flow.collect(soul)
	else:
		push_warning("Sky1_Puzzle1Controller: cannot report soul, FlowController missing.")

func reset_puzzle() -> void:
	_collected = false
	if is_instance_valid(soul):
		soul.visible = true
		soul.interaction_enabled = true
		soul.queue_redraw()
	if is_instance_valid(wall):
		wall.barrier_type = "soul_wall"
	if _flow != null:
		_flow.reset_flow()
