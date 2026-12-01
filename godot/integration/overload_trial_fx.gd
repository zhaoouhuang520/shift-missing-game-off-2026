extends RefCounted

const INK := Color("211a26")
const PAPER := Color("f5ecd8")

# These marks communicate the path, source and contact of a hit at arena scale.
# They use the model's angles and radii and never feed data back into combat.

static func corners(center: Vector2, radius: float, count: int, angle: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in count:
		points.append(center + Vector2.from_angle(angle + index * TAU / count) * radius)
	return points


static func polygon(canvas: CanvasItem, points: PackedVector2Array, fill: Color, edge: Color, width := 1.5) -> void:
	canvas.draw_colored_polygon(points, fill)
	points.append(points[0])
	canvas.draw_polyline(points, edge, width, true)


static func gear(canvas: CanvasItem, center: Vector2, radius: float, angle: float, ink: Color) -> void:
	var teeth := PackedVector2Array()
	for index in 24:
		var step := index % 4
		var tooth := radius if step == 1 or step == 2 else radius * 0.74
		teeth.append(center + Vector2.from_angle(angle + TAU * float(index) / 24.0) * tooth)
	polygon(canvas, teeth, Color(INK, ink.a), ink, 1.7)
	canvas.draw_arc(center, radius * 0.50, 0, TAU, 12, Color(ink, ink.a * 0.65), 1.5, true)
	for spoke in 3:
		var ray := Vector2.from_angle(angle + spoke * TAU / 3.0)
		canvas.draw_line(center + ray * radius * 0.16, center + ray * radius * 0.68, ink, 1.6, true)
	canvas.draw_circle(center, maxf(1.5, radius * 0.16), Color(PAPER, ink.a), true, -1, true)


static func turret(canvas: CanvasItem, center: Vector2, radius: float, angle: float, ink: Color) -> void:
	var direction := Vector2.from_angle(angle)
	var tangent := direction.orthogonal()
	canvas.draw_circle(center + Vector2(0, radius * 0.18), radius * 1.12, Color(INK, ink.a * 0.78), true, -1, true)
	polygon(canvas, corners(center, radius, 6, PI * 0.5), Color(INK, ink.a), ink, 2.0)
	for foot in 3:
		var ray := Vector2.from_angle(PI * 0.5 + foot * TAU / 3.0)
		canvas.draw_line(center + ray * radius * 0.80, center + ray * radius * 1.27, ink, 2.1, true)
	canvas.draw_circle(center, radius * 0.43, Color(ink, ink.a * 0.25), true, -1, true)
	canvas.draw_line(center, center + direction * radius * 1.45, Color(INK, ink.a), 6.0, true)
	canvas.draw_line(center, center + direction * radius * 1.45, ink, 3.0, true)
	canvas.draw_line(center + direction * radius * 1.25 - tangent * radius * 0.16,
		center + direction * radius * 1.25 + tangent * radius * 0.16, Color(PAPER, ink.a), 2.2, true)
	canvas.draw_circle(center, maxf(1.5, radius * 0.16), Color(PAPER, ink.a), true, -1, true)


static func arc_cut(canvas: CanvasItem, center: Vector2, radius: float, heading: float, half: float,
		color: Color, fade: float, reduced: bool, heavy := false) -> void:
	var start := heading - half
	var end := heading + half
	var shape := PackedVector2Array([center])
	for index in 17:
		shape.append(center + Vector2.from_angle(lerpf(start, end, index / 16.0)) * radius)
	if not reduced:
		canvas.draw_colored_polygon(shape, Color(color, fade * 0.16))
	canvas.draw_arc(center, radius, start, end, 24, Color(color, fade * 0.40), 9.0 if heavy else 6.0, true)
	canvas.draw_arc(center, radius, start, end, 24, Color(PAPER if not reduced else color, fade), 2.5, true)
	if heavy:
		canvas.draw_arc(center, radius * 0.77, start + half * 0.17, end - half * 0.17,
			16, Color(color, fade * 0.55), 2.1, true)


static func halo(canvas: CanvasItem, center: Vector2, radius: float, tint: Color, phase: float, count := 6) -> void:
	for index in count:
		var start := phase + index * TAU / count
		canvas.draw_arc(center, radius, start, start + TAU / count * 0.59, 5, tint, 2.0, true)


static func bolt(canvas: CanvasItem, start: Vector2, end: Vector2, width: float, tint: Color, reduced: bool) -> void:
	var path := PackedVector2Array([start])
	var side := start.direction_to(end).orthogonal()
	var offset := minf(start.distance_to(end) * 0.045, 11.0)
	if not reduced:
		path.append(start.lerp(end, 0.24) + side * offset)
		path.append(start.lerp(end, 0.49) - side * offset)
		path.append(start.lerp(end, 0.74) + side * offset * 0.60)
	path.append(end)
	canvas.draw_polyline(path, Color(tint, tint.a * 0.26), width * 3.0, true)
	canvas.draw_polyline(path, tint, width, true)


static func hit_mark(canvas: CanvasItem, center: Vector2, radius: float, heading: float,
		tint: Color, age: float, style: String, reduced: bool) -> void:
	var direction := Vector2.from_angle(heading)
	var side := direction.orthogonal()
	if reduced:
		for sign_value in [-1.0, 1.0]:
			var sign_f := float(sign_value)
			var tip := center + side * radius * sign_f
			canvas.draw_line(tip, tip - direction * 6.0, Color(tint, tint.a * 0.70), 1.4, true)
		return
	match style:
		"slash", "heavy", "wave":
			for offset in [-0.45, 0.0, 0.45]:
				var ray := Vector2.from_angle(heading + float(offset))
				var start := center + ray * (radius * 0.56 + age * 9.0)
				canvas.draw_line(start, start + ray * (7.0 + radius * 0.34), tint, 1.8, true)
		"blade", "orbit", "ricochet", "boomer":
			halo(canvas, center, radius + age * 11.0, tint, heading + age * 0.5, 4)
		"turret", "knife", "lance", "seeker":
			var tip := center + direction * (radius * 0.72 + age * 8.0)
			canvas.draw_polyline(PackedVector2Array([tip - direction * 6.0 + side * 5.0,
				tip, tip - direction * 6.0 - side * 5.0]), tint, 2, true)
		"chain", "storm", "beam":
			bolt(canvas, center - side * radius * 0.8, center + side * radius * 0.9, 1.3, tint, false)
		_:
			polygon(canvas, corners(center, radius + age * 7.0, 4, heading),
				Color.TRANSPARENT, tint, 1.2)


static func emblem(canvas: CanvasItem, id: String, center: Vector2, tint: Color) -> void:
	match id:
		"slash", "heavy":
			arc_cut(canvas, center - Vector2(4, 2), 19, 0.18, 1.03, tint, 0.96, false, id == "heavy")
		"orbit", "ricochet", "boomer":
			if id == "orbit":
				gear(canvas, center, 19.0, 0.2, tint)
			else:
				canvas.draw_arc(center, 15.0, -2.3, 2.55, 22, tint, 2.4, true)
				var point := center + Vector2.from_angle(2.55) * 15.0
				canvas.draw_polyline(PackedVector2Array([point + Vector2(-4, 7), point, point + Vector2(7, 1)]), tint, 2.2, true)
				polygon(canvas, corners(center, 7.0, 4, 0.0), Color(tint, 0.35), tint)
		"turret":
			turret(canvas, center, 14.5, -0.62, tint)
		"nova", "aura", "spark", "frost", "void", "timewarp":
			var facets := 4 if id in ["nova", "spark"] else 6
			halo(canvas, center, 19.0, tint, 0.2, facets)
			canvas.draw_arc(center, 13.0, 0, TAU, 24, Color(tint, 0.63), 1.5, true)
			if id == "frost":
				for index in 6:
					canvas.draw_line(center, center + Vector2.from_angle(index * TAU / 6.0) * 10.5, tint, 1.7, true)
			elif id == "timewarp":
				canvas.draw_polyline(PackedVector2Array([center + Vector2(0, -9), center, center + Vector2(8, 4)]), tint, 2.0, true)
			else:
				polygon(canvas, corners(center, 7.3, facets, 0.0), Color(tint, 0.25), tint)
		"knife", "lance", "dash":
			for band in [-1.0, 0.0, 1.0]:
				var lateral := float(band) * 7.5
				var left := center + Vector2(-16.0 + absf(lateral) * 0.45, lateral)
				var limit := center + Vector2(16.0 - absf(lateral) * 0.45, lateral)
				canvas.draw_line(left, limit, tint, 2.0 if lateral != 0.0 else 3.0, true)
				canvas.draw_polyline(PackedVector2Array([limit + Vector2(-4, -3), limit, limit + Vector2(-4, 3)]), tint, 1.7, true)
		"chain", "beam", "storm":
			var marker := Vector2(6, -15) if id == "storm" else Vector2(-17, -9)
			bolt(canvas, center + marker, center - marker, 2.2, tint, id == "beam")
			for where in [center + marker, center - marker]:
				canvas.draw_circle(where, 3.4, tint, true, -1, true)
		"seek", "seeker", "hunt", "mine", "execute":
			var sides := 4 if id != "mine" else 6
			polygon(canvas, corners(center, 17.0, sides, 0.0), Color(tint, 0.10), tint, 2.0)
			polygon(canvas, corners(center, 6.0, 4, 0.0), Color(tint, 0.30), tint)
			for delta in [Vector2(13, 0), Vector2(-13, 0), Vector2(0, 13), Vector2(0, -13)]:
				canvas.draw_line(center + delta * 0.69, center + delta * 1.27, tint, 1.7, true)
		"poison", "meteor", "swarm", "ubw":
			var wings := 5 if id == "ubw" else 3
			for index in wings:
				var angle := -PI * 0.5 + index * TAU / wings
				var at := center + Vector2.from_angle(angle) * (12.0 if wings == 5 else 10.0)
				polygon(canvas, corners(at, 7.5 if wings == 3 else 5.1, 3, angle), Color(tint, 0.16), tint, 1.7)
		"tap", "combo", "short", "hold":
			var count := 1 if id == "tap" else 3
			for index in count:
				var at := center + Vector2((float(index) - (count - 1) / 2.0) * 12.0, 0.0)
				var radius: float = 4.0 if id in ["tap", "combo"] else [5.0, 8.0, 11.0][index]
				canvas.draw_line(at - Vector2(0, radius), at + Vector2(0, radius), tint, 3.4, true)
		_:
			polygon(canvas, corners(center, 13.0, 4, 0.0), Color(tint, 0.18), tint)
