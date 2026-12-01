extends Node2D
## K4 paint layers. Shapes follow the authored bodies; none adds collision.

enum Surface { MASONRY, CARRIAGE, TRACK }

const STONE_EDGE := Color("#8b8276")
const STONE_FACE := Color("#55545b")
const STONE_JOINT := Color("#32333d")
const IRON_EDGE := Color("#302c37")
const IRON_FACE := Color("#635b5e")
const IRON_LIP := Color("#b2a097")
const BRASS := Color("#b89468")
const SHADOW := Color("#32303d")
const RAIL_RECESS := Color("#584d5c")
const RAIL_HIGHLIGHT := Color("#9a7e72")

var surface: int = Surface.MASONRY
var footprint := Vector2.ZERO
var stroke := Vector2.ZERO


func _init(style: int, size: Vector2, travel := Vector2.ZERO) -> void:
	surface = style
	footprint = size
	stroke = travel


func _draw() -> void:
	match surface:
		Surface.MASONRY:
			_draw_masonry()
		Surface.CARRIAGE:
			_draw_carriage()
		Surface.TRACK:
			_draw_tracks()


func _draw_masonry() -> void:
	var left := -footprint.x * 0.5
	var right := footprint.x * 0.5
	var top := -footprint.y * 0.5
	draw_rect(Rect2(Vector2(left, top), footprint), STONE_JOINT)
	var course := 0
	var x := left
	while x < right:
		var width := minf(28.0 + float(course * 11 % 17), right - x)
		if right - x - width < 16.0:
			width = right - x
		var slab := PackedVector2Array([
			Vector2(x, top), Vector2(x + width - 1.0, top),
			Vector2(x + width - 2.0, top + 6.0), Vector2(x + width - 5.0, top + 14.0),
			Vector2(x + 3.0, top + 15.0), Vector2(x + 1.0, top + 9.0)
		])
		draw_colored_polygon(slab, STONE_FACE.lightened(float(course * 7 % 4) * 0.025))
		draw_line(Vector2(x, top + 1.0), Vector2(x + width - 1.0, top + 1.0), STONE_EDGE, 2.0)
		draw_line(Vector2(x + 5.0, top + 8.0), Vector2(x + width - 5.0, top + 6.5), STONE_EDGE.darkened(0.27))
		course += 1
		x += width


func _draw_carriage() -> void:
	var half := footprint * 0.5
	var bevel := minf(6.0, minf(half.x, half.y) * 0.42)
	var outline := PackedVector2Array([
		Vector2(-half.x + bevel, -half.y), Vector2(half.x - bevel, -half.y),
		Vector2(half.x, -half.y + bevel), Vector2(half.x, half.y - bevel),
		Vector2(half.x - bevel, half.y), Vector2(-half.x + bevel, half.y),
		Vector2(-half.x, half.y - bevel), Vector2(-half.x, -half.y + bevel)
	])
	draw_colored_polygon(outline, IRON_EDGE)
	var plate := Rect2(-half + Vector2(3, 3), footprint - Vector2(6, 6))
	draw_rect(plate, IRON_FACE)
	draw_line(outline[0] + Vector2(0, 1), outline[1] + Vector2(0, 1), IRON_LIP, 2.0, true)
	draw_line(outline[7] + Vector2(1, 0), outline[6] + Vector2(1, 0), BRASS.darkened(0.17), 2.0, true)
	var axis := Vector2.DOWN if footprint.y > footprint.x else Vector2.RIGHT
	var cross := axis.orthogonal()
	var length := footprint.dot(axis)
	var width := absf(footprint.dot(cross))
	draw_line(axis * (9.0 - length * 0.5), axis * (length * 0.5 - 9.0), SHADOW, 4.0)
	for i in range(int(length / 26.0)):
		var middle := axis * (float(i) * 26.0 + 13.0 - length * 0.5)
		draw_line(middle - cross * (width * 0.5 - 4.0), middle + cross * (width * 0.5 - 4.0), BRASS, 3.0, true)
		draw_line(middle - axis * 4.0, middle + cross * 7.0 - axis * 5.0, IRON_LIP.darkened(0.16))
	for direction: float in [-1.0, 1.0]:
		var bolt := axis * (length * 0.5 - 8.0) * direction
		draw_circle(bolt, 3.3, IRON_EDGE)
		draw_circle(bolt - Vector2(0.6, 0.6), 1.8, BRASS.lightened(0.14))


func _draw_tracks() -> void:
	var axis := stroke.normalized()
	var cross := axis.orthogonal()
	var half_length := absf(footprint.dot(axis)) * 0.5
	var spread := absf(footprint.dot(cross)) * 0.5 + 4.0
	var origin := -axis * half_length
	var end := stroke + axis * half_length
	for side: float in [-1.0, 1.0]:
		var seam := cross * spread * side
		draw_line(origin + seam, end + seam, RAIL_RECESS, 4.0, true)
		draw_line(origin + seam - cross, end + seam - cross, RAIL_HIGHLIGHT, 1.0, true)
	for mount: Vector2 in [origin, end]:
		draw_line(mount - cross * (spread + 2.0), mount + cross * (spread + 2.0), RAIL_RECESS, 3.0, true)
		draw_circle(mount + cross * spread, 2.4, RAIL_HIGHLIGHT.darkened(0.2))
		draw_circle(mount - cross * spread, 2.4, RAIL_HIGHLIGHT.darkened(0.2))
