extends RefCounted

static func draw_body(canvas: CanvasItem, ink: Color, cream: Color, shade: Color) -> void:
	var outline := _round_corners(PackedVector2Array([
		Vector2(-16, -19), Vector2(16, -19), Vector2(21, 7),
		Vector2(15, 14), Vector2(-15, 14), Vector2(-21, 7)
	]), 3.1)
	var base := _round_corners(PackedVector2Array([
		Vector2(-15, -16), Vector2(15, -16), Vector2(18, 6),
		Vector2(13, 11), Vector2(-13, 11), Vector2(-18, 6)
	]), 2.6)
	var cap := _round_corners(PackedVector2Array([
		Vector2(-14, -16), Vector2(14, -16), Vector2(16, 3),
		Vector2(12, 7), Vector2(-12, 7), Vector2(-16, 3)
	]), 2.3)
	canvas.draw_colored_polygon(outline, ink)
	canvas.draw_colored_polygon(base, shade)
	canvas.draw_colored_polygon(cap, cream)
	canvas.draw_line(Vector2(-11, -14), Vector2(11, -14), Color("fff8e8b3"), 1.3, true)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(0, -13), Vector2(6, -5), Vector2(-6, -5)]), ink)

static func _round_corners(polygon: PackedVector2Array, radius: float) -> PackedVector2Array:
	var rounded := PackedVector2Array()
	for index in polygon.size():
		var corner := polygon[index]
		var previous := polygon[posmod(index - 1, polygon.size())]
		var next := polygon[(index + 1) % polygon.size()]
		var from := corner + (previous - corner).normalized() * radius
		var to := corner + (next - corner).normalized() * radius
		for step in 5:
			var progress := step / 4.0
			rounded.append(from.lerp(corner, progress).lerp(corner.lerp(to, progress), progress))
	return rounded
