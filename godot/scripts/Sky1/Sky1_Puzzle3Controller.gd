class_name Sky1_Puzzle3Controller
extends Node2D

## Puzzle 3 under Sky1/Flow/Puzzle3.
##
## - Barrier starts as block_all and cycles glass -> soul_wall -> block_all
##   through Lever2.
## - GlassWall starts as glass and toggles glass <-> soul_wall whenever Lever
##   or Lever2 is used.
## - Lever moves Block: odd use applies block_move_offset, even use returns
##   to its base position.
## - Lever3 moves Block2: odd use applies block2_move_offset, even use returns
##   to its base position.
## - Player soul touching Soul collects it and reports to FlowController.

const BARRIER_STATES := ["block_all", "glass", "soul_wall"]

@export var lever: Collections
@export var lever2: Collections
@export var lever3: Collections
@export var soul: Collections
@export var barrier: SpecialBarriers
@export var glass_wall: SpecialBarriers
@export var block: Node2D
@export var block2: Node2D
## Offset applied to Block on odd Lever uses. Configure this in the Inspector.
@export var block_move_offset := Vector2(0.0, 100.0)
## Offset applied to Block2 on odd Lever3 uses. Configure this in the Inspector.
@export var block2_move_offset := Vector2(100.0, 0.0)
@export var flow_controller_path: NodePath = ^".."

var _flow: FlowController
var _barrier_index := 0
var _lever_count := 0
var _lever3_count := 0
var _glass_is_glass := true
var _block_base := Vector2.ZERO
var _block2_base := Vector2.ZERO
var _collected := false

func _ready() -> void:
	_resolve_nodes()

	if is_instance_valid(block):
		_block_base = block.position
	if is_instance_valid(block2):
		_block2_base = block2.position

	_connect_lever(lever, "_on_lever_interacted")
	_connect_lever(lever2, "_on_lever2_interacted")
	_connect_lever(lever3, "_on_lever3_interacted")

	_set_glass_glass()
	_set_barrier_state("block_all")
	_apply_block_position()
	_apply_block2_position()

	_flow = get_node_or_null(flow_controller_path) as FlowController
	if _flow == null:
		_flow = get_tree().get_first_node_in_group("flow_controller") as FlowController
	if _flow == null:
		push_warning("Sky1_Puzzle3Controller: FlowController not found.")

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
		lever = get_node_or_null("lever") as Collections
	if lever2 == null:
		lever2 = get_node_or_null("lever2") as Collections
	if lever2 == null:
		lever2 = get_node_or_null("Lever2") as Collections
	if lever3 == null:
		lever3 = get_node_or_null("lever3") as Collections
	if lever3 == null:
		lever3 = get_node_or_null("Lever3") as Collections
	if soul == null:
		soul = get_node_or_null("soul") as Collections
	if barrier == null:
		barrier = get_node_or_null("Barrier") as SpecialBarriers
	if glass_wall == null:
		glass_wall = get_node_or_null("GlassWall") as SpecialBarriers
	if block == null:
		block = get_node_or_null("Block") as Node2D
	if block2 == null:
		block2 = get_node_or_null("Block2") as Node2D

func _connect_lever(node: Collections, method: String) -> void:
	if not is_instance_valid(node):
		return
	var callback := Callable(self, method)
	if not node.is_connected("interacted", callback):
		node.interacted.connect(callback)

func _on_lever_interacted(kind: String, _data: Dictionary) -> void:
	if kind != "lever":
		return
	_lever_count += 1
	_toggle_glass_wall()
	_apply_block_position()
	print("[Puzzle3] lever: glass=", glass_wall.barrier_type if glass_wall else "?",
		" block_y=", block.position.y if block else 0.0)

func _on_lever2_interacted(kind: String, _data: Dictionary) -> void:
	if kind != "lever":
		return
	_barrier_index = (_barrier_index + 1) % BARRIER_STATES.size()
	if is_instance_valid(barrier):
		barrier.barrier_type = BARRIER_STATES[_barrier_index]
	_toggle_glass_wall()
	print("[Puzzle3] lever2: barrier=", barrier.barrier_type if barrier else "?",
		" glass=", glass_wall.barrier_type if glass_wall else "?")

func _on_lever3_interacted(kind: String, _data: Dictionary) -> void:
	if kind != "lever":
		return
	_lever3_count += 1
	_apply_block2_position()
	print("[Puzzle3] lever3: block2_x=", block2.position.x if block2 else 0.0)

func _toggle_glass_wall() -> void:
	_glass_is_glass = not _glass_is_glass
	if is_instance_valid(glass_wall):
		glass_wall.barrier_type = "glass" if _glass_is_glass else "soul_wall"

func _set_glass_glass() -> void:
	_glass_is_glass = true
	if is_instance_valid(glass_wall):
		glass_wall.barrier_type = "glass"

func _set_barrier_state(type: String) -> void:
	if is_instance_valid(barrier):
		barrier.barrier_type = type

func _apply_block_position() -> void:
	if not is_instance_valid(block):
		return
	var offset := block_move_offset if _lever_count % 2 == 1 else Vector2.ZERO
	block.position = _block_base + offset

func _apply_block2_position() -> void:
	if not is_instance_valid(block2):
		return
	var offset := block2_move_offset if _lever3_count % 2 == 1 else Vector2.ZERO
	block2.position = _block2_base + offset

func is_soul_collected() -> bool:
	return _collected

func restore_solved_route() -> void:
	_lever_count = 1
	_lever3_count = 1
	_barrier_index = 1
	_set_glass_glass()
	_set_barrier_state(BARRIER_STATES[_barrier_index])
	_apply_block_position()
	_apply_block2_position()

func _collect_soul() -> void:
	if _flow != null and not _flow.can_collect(soul):
		return
	_collected = true
	soul.visible = false
	soul.interaction_enabled = false
	soul.queue_redraw()
	print("[Puzzle3] soul collected")
	if _flow != null:
		_flow.collect(soul)
	else:
		push_warning("Sky1_Puzzle3Controller: cannot report soul, FlowController missing.")

func reset_puzzle() -> void:
	_collected = false
	_barrier_index = 0
	_lever_count = 0
	_lever3_count = 0
	_glass_is_glass = true
	if is_instance_valid(soul):
		soul.visible = true
		soul.interaction_enabled = true
		soul.queue_redraw()
	_set_glass_glass()
	_set_barrier_state("block_all")
	_apply_block_position()
	_apply_block2_position()
