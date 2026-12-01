extends Node2D
## Painted distance and architecture behind the existing Sky1 floors and fixtures.
## All coordinates are room-local. These layers draw only; they do not add bodies.

const MOODS := {
	"K1": [Color("#292a3e"), Color("#4f4557"), Color("#88675f"), Color("#b88d72")],
	"K2": [Color("#282f3f"), Color("#424e57"), Color("#657564"), Color("#a08b68")],
	"K3": [Color("#2d293d"), Color("#554659"), Color("#92716d"), Color("#bf936e")],
	"K4": [Color("#282a40"), Color("#424357"), Color("#7b6776"), Color("#b59170")],
	"K5": [Color("#30283d"), Color("#584559"), Color("#97707c"), Color("#cca17f")],
}

var room_id: String
var size: Vector2
var distant: bool
var ink: Color
var frame: Color
var mid: Color
var light: Color


func _init(id: String, dimensions: Vector2, far_layer: bool) -> void:
	room_id = id
	size = dimensions
	distant = far_layer
	var mood: Array = MOODS[id]
	ink = mood[0]
	frame = mood[1]
	mid = mood[2]
	light = mood[3]
	z_index = -20 if distant else -7


static func platform_surface(id: String) -> ShaderMaterial:
	var accents := {"K1": Color("#74625a"), "K2": Color("#58615b"), "K3": Color("#766260"), "K4": Color("#696674"), "K5": Color("#7b6771")}
	var tone := Shader.new()
	tone.code = """shader_type canvas_item;
uniform vec4 face_tint : source_color = vec4(0.45, 0.40, 0.39, 1.0);
void fragment() {
	vec4 tile = texture(TEXTURE, UV);
	float luma = dot(tile.rgb, vec3(0.299, 0.587, 0.114));
	vec3 surface = mix(vec3(0.13, 0.12, 0.16), face_tint.rgb, smoothstep(0.07, 0.37, luma));
	COLOR = vec4(surface, tile.a);
}"""
	var material := ShaderMaterial.new()
	material.shader = tone
	material.set_shader_parameter("face_tint", accents[id])
	return material


func _draw() -> void:
	if distant:
		_draw_distance()
		return
	_draw_room_shell()
	match room_id:
		"K1": _draw_shaft()
		"K2": _draw_conservatory()
		"K3": _draw_pressure_gallery()
		"K4": _draw_mill()
		"K5": _draw_throne()


func _draw_distance() -> void:
	var horizon := size.y * 0.59
	var span := size.x + 1600.0
	_cloud_bank(-800.0, horizon - 100.0, span, 104.0, Color(light, 0.20))
	_cloud_bank(-800.0, horizon + 146.0, span, 145.0, Color(mid, 0.38))
	_cloud_bank(-800.0, horizon + 370.0, span, 124.0, Color(ink, 0.50))
	# An old repair outpost spans the skyline, partially erased by the cloud banks.
	for i in range(16):
		var x := float(i) * (span / 16.0) - 760.0
		var top := horizon - 103.0 - float((i * 37 + 12) % 97)
		var w := 28.0 + float((i * 13) % 40)
		var base := horizon + 124.0
		var silhouette := Color(ink, 0.26)
		draw_rect(Rect2(x, top, w, base - top), silhouette)
		draw_colored_polygon(PackedVector2Array([
			Vector2(x - 5.0, top), Vector2(x + w * 0.35, top - 17.0),
			Vector2(x + w + 6.0, top), Vector2(x + w, top + 4.0)
		]), silhouette)
		if i % 3 == 0:
			draw_line(Vector2(x + w * 0.57, top - 32.0), Vector2(x + w * 0.57, top), Color(ink, 0.48), 2.0, true)
		for slit in range(3):
			draw_rect(Rect2(x + 9.0, top + 21.0 + slit * 17.0, 3.0, 8.0), Color(light, 0.29))
	_cloud_bank(-800.0, horizon + 99.0, span, 66.0, Color(mid, 0.36))


func _cloud_bank(left: float, height: float, width: float, depth: float, tint: Color) -> void:
	var shape := PackedVector2Array()
	for i in range(65):
		var x := float(i) / 64.0
		var contour := sin(x * 25.0) * 0.52 + sin(x * 64.0 + 0.7) * 0.19 + cos(x * 129.0) * 0.05
		shape.append(Vector2(left + x * width, height + contour * depth * 0.60))
	for i in range(64, -1, -1):
		var x := float(i) / 64.0
		shape.append(Vector2(left + x * width, height + depth + sin(x * 37.0 + 0.3) * depth * 0.28))
	draw_colored_polygon(shape, tint)


func _draw_room_shell() -> void:
	# Keep near-play space calm. The opaque trim starts outside the playfield.
	draw_rect(Rect2(Vector2.ZERO, size), Color(frame, 0.24))
	for side in [-1, 1]:
		var x := -56.0 if side < 0 else size.x
		var cheek := Rect2(x, -86.0, 56.0, size.y + 294.0)
		draw_rect(cheek, Color(ink, 0.96))
		draw_rect(cheek.grow(-7.0), Color(frame, 0.92))
		var edge := x + (54.0 if side < 0 else 2.0)
		draw_line(Vector2(edge, -64.0), Vector2(edge, size.y + 170.0), Color(mid, 0.7), 3.0, true)
		for i in range(1, int((size.y + 153.0) / 78.0)):
			var y := i * 78.0 - 28.0
			draw_line(Vector2(x + 6.0, y), Vector2(x + 42.0, y - 4.0), Color(ink, 0.70), 2.0, true)
			_rivet(Vector2(x + 13.0, y + 9.0))
	var apron := Rect2(-64.0, size.y, size.x + 128.0, 142.0)
	draw_colored_polygon(PackedVector2Array([
		apron.position, apron.position + Vector2(apron.size.x, 0.0),
		apron.end - Vector2(74.0, 0.0), apron.end - Vector2(74.0, 24.0) - Vector2(apron.size.x - 148.0, 0.0)
	]), Color(ink, 0.92))
	draw_rect(Rect2(-64.0, size.y, size.x + 128.0, 18.0), Color(mid, 0.72))
	draw_line(Vector2(-60.0, size.y + 20.0), Vector2(size.x + 62.0, size.y + 20.0), Color(ink, 0.84), 4.0)
	for i in range(5):
		var x := size.x * (float(i) + 0.5) / 5.0
		_bracket(Vector2(x, size.y + 20.0), 72.0, float(i % 2) * 2.0 - 1.0)
	draw_rect(Rect2(-65.0, -23.0, size.x + 130.0, 23.0), Color(ink, 0.94))
	draw_line(Vector2(-63.0, -20.0), Vector2(size.x + 63.0, -20.0), Color(mid, 0.82), 3.0, true)


func _draw_shaft() -> void:
	var shaft := Rect2(size.x * 0.35, 112.0, size.x * 0.30, size.y - 135.0)
	draw_colored_polygon(PackedVector2Array([
		shaft.position, shaft.position + Vector2(shaft.size.x, 0.0),
		shaft.end - Vector2(28.0, 0.0), shaft.end - Vector2(shaft.size.x - 28.0, 0.0)
	]), Color(ink, 0.40))
	for fraction in [0.18, 0.82]:
		var x: float = size.x * fraction
		_pipe(PackedVector2Array([Vector2(x, 8.0), Vector2(x, size.y - 85.0), Vector2(lerpf(x, size.x * 0.5, 0.10), size.y)]), 14.0)
		for y in [148.0, 374.0, 570.0, 797.0, 980.0]:
			_bracket(Vector2(x, y), 38.0, 1.0 if fraction < 0.5 else -1.0)
	# The recessed intake gives the long middle of the ascent a landmark.
	_rotor(Vector2(size.x * 0.5, 555.0), 91.0, 6, 0.18, 0.66)
	_rotor(Vector2(105.0, 815.0), 42.0, 5, -0.14, 0.52)
	_slats(Rect2(size.x * 0.39, 826.0, size.x * 0.22, 116.0), 8)
	_pipe(PackedVector2Array([Vector2(-130.0, 218.0), Vector2(66.0, 218.0), Vector2(106.0, 260.0), Vector2(106.0, 643.0)]), 12.0)


func _draw_conservatory() -> void:
	var glass := Rect2(48.0, 40.0, size.x - 95.0, size.y - 78.0)
	_arch(glass, Color(mid, 0.40))
	_pipe(PackedVector2Array([Vector2(-114.0, size.y + 60.0), Vector2(66.0, size.y + 60.0), Vector2(102.0, size.y + 23.0), Vector2(102.0, size.y - 62.0)]), 12.0)
	_planter(Vector2(-105.0, size.y - 78.0), 122.0)
	_planter(Vector2(size.x + 113.0, size.y - 43.0), 98.0)
	_vine(PackedVector2Array([
		Vector2(-115.0, size.y - 67.0), Vector2(-130.0, size.y * 0.61),
		Vector2(-96.0, size.y * 0.39), Vector2(10.0, size.y * 0.30),
		Vector2(74.0, size.y * 0.19), Vector2(142.0, size.y * 0.12), Vector2(226.0, 52.0)
	]), 1.0)
	_vine(PackedVector2Array([
		Vector2(size.x + 98.0, size.y - 46.0), Vector2(size.x + 123.0, size.y - 177.0),
		Vector2(size.x + 89.0, size.y - 254.0), Vector2(size.x + 28.0, size.y - 288.0),
		Vector2(size.x - 42.0, 59.0), Vector2(size.x - 171.0, 34.0)
	]), -1.0)
	_slats(Rect2(53.0, size.y - 176.0, 92.0, 105.0), 7)


func _draw_pressure_gallery() -> void:
	_pipe(PackedVector2Array([
		Vector2(36.0, size.y + 63.0), Vector2(36.0, 222.0), Vector2(68.0, 190.0),
		Vector2(243.0, 190.0), Vector2(279.0, 153.0), Vector2(279.0, 83.0)
	]), 15.0)
	_pipe(PackedVector2Array([
		Vector2(size.x + 80.0, size.y - 96.0), Vector2(size.x - 81.0, size.y - 96.0),
		Vector2(size.x - 115.0, size.y - 132.0), Vector2(size.x - 115.0, 100.0),
		Vector2(size.x - 149.0, 65.0), Vector2(size.x - 310.0, 65.0)
	]), 18.0)
	_rotor(Vector2(236.0, 286.0), 65.0, 5, 0.32, 0.56)
	_rotor(Vector2(size.x + 116.0, 184.0), 94.0, 5, -0.38, 0.54)
	_slats(Rect2(size.x - 270.0, size.y - 117.0, 116.0, 78.0), 5)


func _draw_mill() -> void:
	_arch(Rect2(73.0, 75.0, 274.0, size.y - 29.0), Color(mid, 0.28))
	_arch(Rect2(size.x - 270.0, 122.0, 215.0, size.y - 12.0), Color(mid, 0.34))
	_pipe(PackedVector2Array([Vector2(117.0, size.y + 100.0), Vector2(117.0, 387.0), Vector2(190.0, 316.0)]), 14.0)
	_pipe(PackedVector2Array([Vector2(size.x - 88.0, size.y + 34.0), Vector2(size.x - 88.0, 274.0), Vector2(size.x + 95.0, 274.0)]), 18.0)
	_rotor(Vector2(size.x - 191.0, size.y - 147.0), 114.0, 4, 0.37, 0.76)
	_rotor(Vector2(size.x + 109.0, 300.0), 54.0, 6, -0.1, 0.63)
	_bracket(Vector2(381.0, size.y - 48.0), 118.0, 1.0)
	_bracket(Vector2(567.0, size.y - 66.0), 84.0, -1.0)


func _draw_throne() -> void:
	var hall := Rect2(size.x * 0.20, 32.0, size.x * 0.60, size.y - 49.0)
	_arch(hall, Color(light, 0.23))
	var sun := Vector2(size.x * 0.53, 182.0)
	draw_circle(sun, 72.0, Color(light, 0.10), true, -1.0, true)
	draw_circle(sun, 57.0, Color(light, 0.30), true, -1.0, true)
	# A pane split under the setting sun reads as a distant window, not a platform.
	draw_line(Vector2(hall.get_center().x, 43.0), Vector2(hall.get_center().x, size.y + 27.0), Color(ink, 0.36), 6.0)
	for fraction in [0.33, 0.67]:
		var x: float = hall.position.x + hall.size.x * fraction
		draw_line(Vector2(x, 87.0), Vector2(x, size.y + 21.0), Color(frame, 0.65), 3.0)
	for x: float in [-108.0, size.x + 104.0]:
		draw_line(Vector2(x, -62.0), Vector2(x, 160.0), Color(ink, 0.68), 2.0, true)
		_lantern(Vector2(x, 180.0))
	_bracket(Vector2(94.0, size.y - 24.0), 113.0, 1.0)
	_bracket(Vector2(size.x - 94.0, size.y - 24.0), 113.0, -1.0)


func _arch(rect: Rect2, tint: Color) -> void:
	var arc := PackedVector2Array([Vector2(rect.position.x, rect.end.y)])
	var crown := rect.position + Vector2(rect.size.x * 0.5, rect.size.x * 0.36)
	for i in range(25):
		var angle := PI + float(i) * PI / 24.0
		arc.append(crown + Vector2(cos(angle) * rect.size.x * 0.5, sin(angle) * rect.size.x * 0.35))
	arc.append(Vector2(rect.end.x, rect.end.y))
	draw_colored_polygon(arc, tint)
	draw_polyline(arc, Color(frame, 0.70), 7.0, true)
	draw_polyline(arc, Color(mid, 0.39), 1.4, true)


func _pipe(points: PackedVector2Array, width: float) -> void:
	draw_polyline(points, Color(ink, 0.71), width + 5.0, true)
	draw_polyline(points, Color(frame, 0.87), width, true)
	var sheen := PackedVector2Array()
	for point: Vector2 in points:
		sheen.append(point + Vector2(-width * 0.20, -width * 0.20))
	draw_polyline(sheen, Color(mid, 0.60), 2.0, true)
	for point: Vector2 in [points[0], points[-1]]:
		_rivet(point)


func _bracket(top: Vector2, length: float, facing: float) -> void:
	var tail := top + Vector2(facing * length * 0.63, length)
	draw_colored_polygon(PackedVector2Array([
		top - Vector2(13.0, 0), top + Vector2(13.0, 0), tail
	]), Color(frame, 0.72))
	draw_line(top + Vector2(3.0, 5.0), tail.lerp(top, 0.13), Color(mid, 0.55), 2.0, true)
	_rivet(top + Vector2(0.0, 13.0))


func _rotor(at: Vector2, radius: float, blades: int, turn: float, opacity: float) -> void:
	draw_circle(at, radius, Color(ink, opacity * 0.74), true, -1.0, true)
	draw_arc(at, radius - 3.0, 0.0, TAU, 48, Color(mid, opacity), 3.0, true)
	draw_arc(at, radius * 0.79, 0.0, TAU, 40, Color(frame, opacity), 5.0, true)
	for i in range(blades):
		var angle := turn + float(i) * TAU / float(blades)
		var blade := PackedVector2Array([
			at + Vector2.from_angle(angle) * radius * 0.15,
			at + Vector2.from_angle(angle - 0.13) * radius * 0.47,
			at + Vector2.from_angle(angle + 0.19) * radius * 0.77,
			at + Vector2.from_angle(angle + 0.50) * radius * 0.68,
			at + Vector2.from_angle(angle + 0.53) * radius * 0.51
		])
		draw_colored_polygon(blade, Color(mid.lerp(frame, 0.42), opacity * 0.83))
		draw_line(blade[1], blade[2], Color(light, opacity * 0.44), 1.5, true)
		if blades < 6:
			_rivet(at + Vector2.from_angle(angle) * radius * 0.91)
	draw_circle(at, radius * 0.16, Color(frame, opacity))
	draw_circle(at, radius * 0.075, Color(light, opacity * 0.82))


func _slats(box: Rect2, count: int) -> void:
	draw_rect(box.grow(5.0), Color(frame, 0.62))
	for i in range(count):
		var y := box.position.y + float(i) * box.size.y / float(count)
		var bar := Vector2(box.position.x, y)
		draw_line(bar, bar + Vector2(box.size.x - 2.0, 5.0), Color(ink, 0.48), 3.0, true)


func _rivet(at: Vector2) -> void:
	draw_circle(at, 3.1, Color(ink, 0.80), true, -1.0, true)
	draw_circle(at - Vector2(0.6, 0.6), 1.4, Color(mid, 0.86), true, -1.0, true)


func _planter(rim: Vector2, width: float) -> void:
	draw_colored_polygon(PackedVector2Array([
		rim + Vector2(-width * 0.5, 0), rim + Vector2(width * 0.50, 0),
		rim + Vector2(width * 0.29, 114), rim + Vector2(-width * 0.29, 114)
	]), Color(ink, 0.96))
	draw_colored_polygon(PackedVector2Array([
		rim + Vector2(-width * 0.46, 9), rim + Vector2(width * 0.38, 8),
		rim + Vector2(width * 0.25, 105), rim + Vector2(-width * 0.24, 105)
	]), Color("#765456") * Color(1, 1, 1, 0.83))
	draw_rect(Rect2(rim - Vector2(width * 0.56, 6), Vector2(width * 1.12, 13.0)), Color(frame, 0.96))
	draw_line(rim + Vector2(-width * 0.52, -4), rim + Vector2(width * 0.53, -4), Color(mid, 0.95), 2.0)


func _vine(stem: PackedVector2Array, facing: float) -> void:
	draw_polyline(stem, Color(ink, 0.87), 7.0, true)
	draw_polyline(stem, Color(mid, 0.70), 2.0, true)
	for i in range(stem.size() - 1):
		var vector := stem[i].direction_to(stem[i+1])
		for offset in [0.24, 0.72]:
			var fork := stem[i].lerp(stem[i+1], offset)
			var side := facing if offset < 0.5 else -facing
			var tip := fork + vector * 28.0 + vector.orthogonal() * side * (23.0 + float(i % 2) * 15.0)
			_leaf(fork, tip, mid.darkened(0.21 if side > 0.0 else 0.34))


func _leaf(root: Vector2, tip: Vector2, tone: Color) -> void:
	var axis := tip - root
	var wing := axis.orthogonal() * 0.22
	draw_colored_polygon(PackedVector2Array([
		root, root + axis * 0.32 + wing, root + axis * 0.70 + wing * 0.70,
		tip, root + axis * 0.68 - wing * 0.90, root + axis * 0.32 - wing
	]), Color(tone, 0.87))
	draw_line(root + axis * 0.10, tip - axis * 0.13, Color(light, 0.45), 1.0, true)


func _lantern(center: Vector2) -> void:
	draw_circle(center, 39.0, Color(light, 0.08), true, -1.0, true)
	draw_rect(Rect2(center - Vector2(13, 20), Vector2(26, 39)), Color(ink, 0.88))
	draw_rect(Rect2(center - Vector2(9, 15), Vector2(18, 29)), Color(light, 0.47))
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(-17, -17), center + Vector2(-8, -25), center + Vector2(8, -25), center + Vector2(17, -17)
	]), Color(frame, 0.93))
	draw_line(center + Vector2(0, -16), center + Vector2(0, 13), Color(ink, 0.70), 2.0)
