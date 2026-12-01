class_name FlowController
extends Node

## Generic level-flow tracker.
##
## Configure:
## - collectible_type: the Collections.collection_type that counts as a pickup.
## - required_count: how many unique pickups are needed.
## - exit_collection: optional Collections node with collection_type "exit".
##
## The exit stays non-interactable until required_count is reached. Pickup
## controllers call collect(item) when the player actually picks something up;
## this script does not poll the world by itself.

signal item_collected(item: Collections, collected: int, required: int)
signal progress_changed(collected: int, required: int)
signal exit_unlocked
signal flow_completed

@export var collectible_type := "soul"
@export var required_count := 1
@export var exit_collection: Collections
@export var auto_disable_exit := true

var collected_count := 0
var completed := false
var _collected_ids: Dictionary = {}
var _unlock_announced := false
var pickup_condition: Callable
var exit_condition: Callable

func _ready() -> void:
	add_to_group("flow_controller")
	# Explicit assignment wins. If none was assigned, use the first exit in the
	# scene so the generic flow still has a destination to unlock.
	if not is_instance_valid(exit_collection):
		for node in get_tree().get_nodes_in_group("collections"):
			if node is Collections and node.collection_type == "exit":
				exit_collection = node
				break
	if is_instance_valid(exit_collection):
		var callback := Callable(self, "_on_exit_interacted")
		if not exit_collection.is_connected("interacted", callback):
			exit_collection.interacted.connect(callback)
	_refresh_exit()

## A room instance can start with feathers that were banked in other rooms.
func restore_progress(count: int) -> void:
	collected_count = clampi(count, 0, required_count)
	_collected_ids.clear()
	progress_changed.emit(collected_count, required_count)
	_refresh_exit()

func can_collect(item: Collections) -> bool:
	return is_instance_valid(item) and (not pickup_condition.is_valid() or pickup_condition.call(item))

## Called by a puzzle controller after the player touches a collectible.
## Returns true only when this is a new item of the configured type.
func collect(item: Collections) -> bool:
	if not can_collect(item):
		return false
	if item.collection_type != collectible_type:
		push_warning("FlowController: ignored '%s' (expected '%s')." % [item.collection_type, collectible_type])
		return false
	if _collected_ids.has(item.get_instance_id()):
		return false

	_collected_ids[item.get_instance_id()] = true
	collected_count += 1
	item_collected.emit(item, collected_count, required_count)
	progress_changed.emit(collected_count, required_count)
	_refresh_exit()
	print("[FlowController] %s %d/%d" % [collectible_type, collected_count, required_count])
	return true

func is_exit_unlocked() -> bool:
	return collected_count >= required_count

func get_progress() -> String:
	return "%d/%d" % [collected_count, required_count]

func reset_flow() -> void:
	collected_count = 0
	completed = false
	_unlock_announced = false
	_collected_ids.clear()
	progress_changed.emit(collected_count, required_count)
	_refresh_exit()

func _refresh_exit() -> void:
	if not is_instance_valid(exit_collection):
		return
	var unlocked := is_exit_unlocked()
	if auto_disable_exit:
		exit_collection.interaction_enabled = unlocked
	# Locked exit is black; once enough souls are collected it returns to white.
	exit_collection.self_modulate = Color(1, 1, 1, 1) if unlocked else Color(0, 0, 0, 1)
	if unlocked and not _unlock_announced:
		_unlock_announced = true
		exit_unlocked.emit()

func _on_exit_interacted(kind: String, _data: Dictionary) -> void:
	if kind != "exit" or completed:
		return
	if not is_exit_unlocked() or (exit_condition.is_valid() and not exit_condition.call()):
		print("[FlowController] exit locked · ", get_progress())
		return
	completed = true
	flow_completed.emit()
	print("[FlowController] flow completed.")
