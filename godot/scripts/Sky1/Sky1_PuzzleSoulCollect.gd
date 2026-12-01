extends Node2D

@export var soul: Collections
@export var flow_controller_path: NodePath = ^".."

var _flow: FlowController
var _collected := false

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	if soul == null:
		soul = _find_soul_child()
	if soul == null:
		push_warning("Sky1_PuzzleSoulCollect: no child soul Collection found.")

	_flow = get_node_or_null(flow_controller_path) as FlowController
	if _flow == null:
		_flow = get_tree().get_first_node_in_group("flow_controller") as FlowController
	if _flow == null:
		push_warning("Sky1_PuzzleSoulCollect: FlowController not found.")

func _find_soul_child() -> Collections:
	# Child names differ per puzzle (soul4, soul5, ...), so find by type
	# instead of requiring an exact node name.
	for node in find_children("*", "Node2D", true, false):
		if node is Collections and node.collection_type == "soul":
			return node as Collections
	return null

# Called every frame. 'delta' is the elapsed time since the previous frame.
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

func _collect_soul() -> void:
	if _flow != null and not _flow.can_collect(soul):
		return
	_collected = true
	soul.visible = false
	soul.interaction_enabled = false
	soul.queue_redraw()
	print("[SoulCollect] soul collected")
	if _flow != null:
		_flow.collect(soul)
	else:
		push_warning("Sky1_PuzzleSoulCollect: cannot report soul, FlowController missing.")
