@tool
class_name Collections
extends Node2D

## Editor-visible interaction object extracted from campaign/world_2d.gd.
##
## _draw() is presentation only and runs in the editor as well as at runtime.
## All gameplay logic is guarded by Engine.is_editor_hint() so inspecting or
## moving the node in the editor cannot trigger interactions or mutate state.

signal interacted(kind: String, data: Dictionary)
const Loc = preload("res://integration/loc.gd")
const CAPTION_FONT := preload("res://integration/fonts/ChillRoundF.ttf")

@export_enum(
	"permit", "lever", "anchor", "exit", "notice", "recall", "epilogue",
	"soul", "sensor", "plate", "checkpoint"
) var collection_type := "notice":
	set(value):
		collection_type = value
		queue_redraw()

@export var caption := "":
	set(value):
		caption = value
		queue_redraw()

@export var radius := 42.0:
	set(value):
		radius = maxf(1.0, value)
		queue_redraw()

## Keep interaction markers below the player while staying on the same
## world/CanvasLayer as the scene. Turn this off for foreground markers.
@export var behind_characters := true:
	set(value):
		behind_characters = value
		z_index = -1 if value else 0
		queue_redraw()

@export var flag := ""
## Optional Marker2D/Node2D used as the camera position when this anchor is the
## destination of a teleport. The path is resolved on the destination anchor.
@export var camera_target_path: NodePath = ^""
@export var ability := ""
@export var gravity := 1.0
@export var text := ""
@export var toggle := false
@export var interaction_enabled := true
var managed_input := false
var interaction_guard: Callable
var flight_exit := false
var feather_art_offset := Vector2.ZERO
var show_world_caption := true
@export var requires: Array[String] = []
@export var requires_not: Array[String] = []
@export var requires_held: Array[String] = []

var _player: Node2D

func _ready() -> void:
	z_index = -1 if behind_characters else 0
	if Engine.is_editor_hint():
		return
	add_to_group("collections")
	_find_player()

func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if not is_instance_valid(_player):
		_find_player()

func _find_player() -> void:
	_player = get_tree().get_first_node_in_group("player") as Node2D

func is_player_in_range(player: Node2D = null) -> bool:
	var target := player
	if not is_instance_valid(target):
		_find_player()
		target = _player
	return is_instance_valid(target) and global_position.distance_to(target.global_position) <= radius

func get_data() -> Dictionary:
	return {
		"kind": collection_type,
		"pos": global_position,
		"radius": radius,
		"flag": flag,
		"ability": ability,
		"gravity": gravity,
		"text": text,
		"caption": caption,
		"toggle": toggle,
		"requires": requires.duplicate(),
		"requires_not": requires_not.duplicate(),
		"requires_held": requires_held.duplicate(),
	}

func try_interact(player: Node2D = null) -> bool:
	if Engine.is_editor_hint():
		return false
	if not interaction_enabled or not is_player_in_range(player):
		return false
	if interaction_guard.is_valid() and not interaction_guard.call(player):
		return false
	if collection_type == "anchor" and not flag.is_empty():
		var target := _find_anchor_target()
		if target != null:
			_teleport_actor_to(target)
			interacted.emit(collection_type, get_data())
			return true
	interacted.emit(collection_type, get_data())
	return true

func _find_anchor_target() -> Collections:
	for node in get_tree().get_nodes_in_group("collections"):
		if node == self or not node is Collections:
			continue
		var other := node as Collections
		if other.collection_type == "anchor" and other.flag == flag and other.is_inside_tree():
			return other
	return null

func _teleport_actor_to(target: Collections) -> void:
	var actor := _player
	if not is_instance_valid(actor):
		_find_player()
		actor = _player
	if not is_instance_valid(actor):
		return
	actor.global_position = target.global_position
	if actor is CharacterBody2D:
		actor.velocity = Vector2.ZERO
	_move_camera_to(target)

func _move_camera_to(target: Collections) -> void:
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return
	var marker: Node2D = null
	if not target.camera_target_path.is_empty():
		marker = target.get_node_or_null(target.camera_target_path) as Node2D
	camera.global_position = marker.global_position if marker != null else target.global_position
	camera.reset_smoothing()

func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	if managed_input or not event.is_action_pressed("interact"):
		return
	if try_interact():
		get_viewport().set_input_as_handled()

func _draw() -> void:
	# The standalone cloud scene groups its automatic points here; the manual K3 bench is separate.
	if collection_type == "checkpoint" and not Engine.is_editor_hint() and get_parent().name == "Checkpoints":
		return
	var tint := _tint()
	draw_circle(Vector2.ZERO, radius, Color(tint, 0.08))
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(tint, 0.55), 1.5)
	_draw_icon(tint)
	if not show_world_caption:
		return
	var label := caption
	if label.is_empty():
		match collection_type:
			"soul": label = "魂羽"
			"sensor": label = "感应点"
			"plate": label = "踏板"
			"checkpoint": label = "长凳"
	if label.is_empty(): return
	if not Engine.is_editor_hint():
		label = Loc.t(label)
	draw_string(
		CAPTION_FONT,
		Vector2(-radius, radius + 18.0),
		label,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		14,
		Color("f4e5c7")
	)

func _tint() -> Color:
	match collection_type:
		"permit": return Color("d7b36a")
		"lever": return Color("e1b078")
		"anchor": return Color("8ed0ae")
		"soul": return Color("b295e0")
		"sensor": return Color("e8b66d")
		"plate": return Color("9ed0b2")
		"checkpoint": return Color("e0bf7a")
		"exit", "recall", "epilogue": return Color("#fff8e8") if flight_exit else Color("#e5be83")
		_: return Color("e8ddc2")

func _draw_icon(tint: Color) -> void:
	match collection_type:
		"checkpoint":
			draw_rect(Rect2(Vector2(-22, 10), Vector2(44, 8)), Color("483146"))
			draw_line(Vector2(-22, 10), Vector2(22, 10), tint, 2)
			draw_line(Vector2(0, 10), Vector2(0, -12), tint, 3)
			draw_circle(Vector2(0, -16), 9, Color(tint, 0.18))
			draw_circle(Vector2(0, -16), 4, Color("f4e5c7"))
		"plate":
			draw_rect(Rect2(Vector2(-27, 10), Vector2(54, 6)), tint)
			draw_rect(Rect2(Vector2(-15, 2), Vector2(30, 5)), Color("f4e5c7"))
			draw_circle(Vector2(-22, 13), 2, Color("f4e5c7"))
			draw_circle(Vector2(22, 13), 2, Color("f4e5c7"))
		"exit", "recall", "epilogue":
			draw_circle(Vector2.ZERO, 30, Color(tint, 0.12))
			draw_rect(Rect2(Vector2(-18, -26), Vector2(36, 52)), Color("513747"))
			draw_rect(Rect2(Vector2(-18, -26), Vector2(36, 52)), tint, false, 2.5)
			draw_arc(Vector2(0, -23), 18, PI, TAU, 16, tint, 2.5)
			draw_rect(Rect2(Vector2(-12, -20), Vector2(24, 38)), Color("#f5ecd8") if flight_exit and interaction_enabled else Color("#211627"))
		"anchor":
			draw_circle(Vector2.ZERO, 28, Color(tint, 0.12))
			draw_arc(Vector2.ZERO, 21, 0, TAU, 32, tint, 2.5)
			draw_polyline(PackedVector2Array([
				Vector2(-12, 0), Vector2(0, -10), Vector2(12, 0),
				Vector2(0, 10), Vector2(-12, 0)
			]), Color("f4e5c7"), 2)
			draw_polyline(PackedVector2Array([
				Vector2(-12, 0), Vector2(-12, 11), Vector2(0, 21),
				Vector2(12, 11), Vector2(12, 0)
			]), tint, 2)
		"soul":
			draw_set_transform(feather_art_offset)
			draw_circle(Vector2.ZERO, 28, Color(tint, 0.28), true, -1.0, true)
			draw_arc(Vector2.ZERO, 27, 0, TAU, 40, Color("d8baee"), 1.8, true)
			var feather := PackedVector2Array([
				Vector2(-10, 14), Vector2(-13, 4), Vector2(-9, -8),
				Vector2(-1, -15), Vector2(12, -20), Vector2(15, -13),
				Vector2(12, -2), Vector2(7, 4), Vector2(3, 5), Vector2(2, 9),
				Vector2(-10, 14)
			])
			draw_colored_polygon(feather.slice(0, feather.size() - 1), Color("f4e5c7"))
			draw_polyline(feather, Color("3c2a44"), 2.4, true)
			draw_line(Vector2(-13, 19), Vector2(9, -14), Color("5b406d"), 2.0, true)
			draw_line(Vector2(-3, 4), Vector2(-7, -2), Color("806099"), 1.3, true)
			draw_line(Vector2(2, -3), Vector2(8, -4), Color("806099"), 1.3, true)
			draw_set_transform(Vector2.ZERO)
		"sensor":
			draw_rect(Rect2(Vector2(-18, -22), Vector2(36, 44)), Color("483146"))
			draw_rect(Rect2(Vector2(-18, -22), Vector2(36, 44)), tint, false, 2)
			draw_line(Vector2(0, -10), Vector2(0, 10), tint, 3)
			draw_polyline(PackedVector2Array([
				Vector2(-8, 3), Vector2(0, 11), Vector2(8, 3)
			]), tint, 2.5)
		"permit":
			draw_circle(Vector2.ZERO, 30, Color(tint, 0.16))
			draw_rect(Rect2(Vector2(-18, -22), Vector2(36, 44)), Color("f5ecd8"))
			draw_rect(Rect2(Vector2(-18, -22), Vector2(36, 44)), tint, false, 2)
			draw_circle(Vector2(0, 7), 7, Color("a55b53"))
			draw_line(Vector2(-10, -13), Vector2(10, -13), tint, 2)
		"lever":
			draw_rect(Rect2(Vector2(-14, -19), Vector2(28, 38)), Color("483146"))
			draw_rect(Rect2(Vector2(-14, -19), Vector2(28, 38)), tint, false, 2)
			draw_line(Vector2(0, 9), Vector2(10, -12), Color("f4e5c7"), 3)
			draw_circle(Vector2(10, -12), 4, tint)
		_:
			draw_rect(Rect2(Vector2(-15, -20), Vector2(30, 38)), Color("f5ecd8"))
			for y in [-9, -2, 5]:
				draw_line(Vector2(-8, y), Vector2(8, y), Color("967650"), 1.5)
