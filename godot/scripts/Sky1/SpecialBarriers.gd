@tool
class_name SpecialBarriers
extends StaticBody2D

const Loc = preload("res://integration/loc.gd")

## Editor-visible special barrier extracted from campaign/world_2d.gd.
##
## glass:     body is blocked, soul passes.       Runtime collision_layer = 4.
## soul_wall: soul is blocked, body passes.       Runtime collision_layer = 8.
## block_all: both body and soul are blocked.     Runtime collision_layer = 1.
## danger:    red block; touching it kills.       Runtime uses a child Area2D.
##
## _draw() is pure presentation and also runs in the editor. All collision,
## Area2D creation and signal work only happens at runtime.

signal player_hit

@export_enum("glass", "soul_wall", "block_all", "danger") var barrier_type := "glass":
	set(value):
		barrier_type = value
		queue_redraw()
		if is_node_ready() and not Engine.is_editor_hint():
			_apply_type()

@export var size := Vector2(160, 240):
	set(value):
		size = Vector2(maxf(1.0, value.x), maxf(1.0, value.y))
		queue_redraw()
		if is_node_ready() and not Engine.is_editor_hint():
			_apply_size()

func _ready() -> void:
	queue_redraw()
	if Engine.is_editor_hint():
		return
	add_to_group("special_barriers")
	_ensure_danger_area()
	_apply_type()
	_apply_size()

func _apply_type() -> void:
	var is_danger := barrier_type == "danger"
	match barrier_type:
		"danger":
			collision_layer = 0
		"glass":
			collision_layer = 4
		"soul_wall":
			collision_layer = 8
		_:
			# block_all uses the normal solid layer (1), which is present in
			# both the body mask (5) and the soul mask (9).
			collision_layer = 1
	collision_mask = 0
	var area := _ensure_danger_area()
	if area != null:
		area.monitoring = is_danger
		_apply_size()

func _ensure_danger_area() -> Area2D:
	var area := get_node_or_null("DangerArea") as Area2D
	if area == null:
		area = Area2D.new()
		area.name = "DangerArea"
		add_child(area)
		area.body_entered.connect(_on_danger_body_entered)
	area.collision_layer = 0
	area.collision_mask = 2
	return area

func _apply_size() -> void:
	_set_rect_shape(self, "CollisionShape2D", size)
	if barrier_type == "danger":
		var area := _ensure_danger_area()
		if area != null:
			_set_rect_shape(area, "DangerShape", size)

func _set_rect_shape(parent: Node, node_name: String, shape_size: Vector2) -> void:
	var shape_node := parent.get_node_or_null(node_name) as CollisionShape2D
	if shape_node == null:
		shape_node = CollisionShape2D.new()
		shape_node.name = node_name
		parent.add_child(shape_node)
	var rect := RectangleShape2D.new()
	rect.size = shape_size
	shape_node.shape = rect

func _on_danger_body_entered(body: Node) -> void:
	if Engine.is_editor_hint():
		return
	if body.is_in_group("player"):
		player_hit.emit()

func _draw() -> void:
	var rect := Rect2(-size * 0.5, size)
	if barrier_type == "glass":
		draw_rect(rect, Color(0.61, 0.43, 0.73, 0.18))
		draw_rect(rect, Color("a980b6"), false, 2.0)
		if size.x < size.y:
			var y := rect.position.y + 7.0
			while y < rect.end.y - 5.0:
				draw_line(
					Vector2(rect.get_center().x, y),
					Vector2(rect.get_center().x, y + 6.0),
					Color("b295e0"),
					2.0
				)
				y += 14.0
		else:
			var x := rect.position.x + 7.0
			while x < rect.end.x - 5.0:
				draw_line(
					Vector2(x, rect.get_center().y),
					Vector2(x + 6.0, rect.get_center().y),
					Color("b295e0"),
					2.0
				)
				x += 14.0
	elif barrier_type == "soul_wall":
		draw_rect(rect, Color(0.38, 0.64, 0.66, 0.2))
		draw_rect(rect, Color("a8d8d0"), false, 2.0)
		var y2 := rect.position.y + 8.0
		while y2 < rect.end.y:
			draw_line(
				Vector2(rect.position.x, y2),
				Vector2(rect.end.x, y2 + 10.0),
				Color("8bbab5"),
				1.0
			)
			y2 += 22.0
		draw_string(
			ThemeDB.fallback_font,
			rect.get_center() + Vector2(-20, 0),
			"魂封" if Engine.is_editor_hint() else Loc.t("魂封"),
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			14,
			Color("f5ecd8")
		)
	elif barrier_type == "block_all":
		# Dirt-colored solid barrier: blocks body and soul alike.
		draw_rect(rect, Color("6b4a32"))
		draw_rect(rect, Color("9a7652"), false, 2.0)
		var x3 := rect.position.x + 8.0
		while x3 < rect.end.x - 4.0:
			var y3 := rect.position.y + 8.0 + fmod(x3 * 0.37, maxf(4.0, rect.size.y - 16.0))
			draw_circle(Vector2(x3, y3), 1.2, Color("b08a62"))
			x3 += 17.0
	else:
		draw_rect(rect, Color("a62f39"))
		draw_rect(rect, Color("ff8a7a"), false, 2.0)
		var x2 := rect.position.x + 10.0
		while x2 < rect.end.x:
			draw_line(
				Vector2(x2, rect.position.y),
				Vector2(x2 - 22.0, rect.end.y),
				Color(1.0, 0.35, 0.3, 0.35),
				3.0
			)
			x2 += 28.0
		draw_string(
			ThemeDB.fallback_font,
			rect.get_center() + Vector2(-27, 0),
			"DANGER",
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			16,
			Color("ffe1d6")
		)
