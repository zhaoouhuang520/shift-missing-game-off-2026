extends StaticBody2D

signal destroyed(id: String)
signal player_hit(player: CharacterBody2D)

const INK := Color("#312336")
const PLUM := Color("#2d2234")
const CREAM := Color("#fff8e8")
const COPPER := Color("#d6b17b")
const AMBER := Color("#e5be83")
const CRYSTAL := Color("#eb5a64")

var target_id := ""
var kind := "patrol"
var size := Vector2(46, 36)
var travel := 0.0
var patrol_axis := Vector2.RIGHT
var gravity_sign := 1.0
var contact_enabled := true
var custom_collision := 0
var hp := 2
var broken := false
var _origin := Vector2.ZERO
var _drift := Vector2.ZERO
var _recoil := Vector2.ZERO
var _clock := 0.0
var _flash_end_usec := 0
var _hitstop := 0.0
var _impact := 0.0
var _contact_cooldown := 0.0
var _contact_actor: CharacterBody2D
var _contact_timer := 0.0
var _reduced := false

func configure(id: String, target_kind: String, target_size: Vector2, patrol_distance: float = 0.0) -> void:
	target_id = id
	kind = target_kind
	size = target_size
	travel = maxf(0.0, patrol_distance)
	hp = 2
	if kind == "high_pressure" or kind == "guardian":
		hp = 3

func _ready() -> void:
	_origin = position
	add_to_group("shift_attack_target")
	collision_layer = 0
	collision_mask = 0
	if _is_crystal():
		collision_layer = (4 | 8) if custom_collision == 0 else custom_collision
		var shape := RectangleShape2D.new()
		shape.size = size
		var collider := CollisionShape2D.new()
		collider.shape = shape
		add_child(collider)
	queue_redraw()

func take_damage(hit: Dictionary) -> Dictionary:
	var tier := int(hit.get("tier", 0))
	var damage := int(hit.get("damage", 0))
	if broken or tier < 1 or damage < 1:
		return {"accepted": false}
	if tier == 3 and _is_crystal():
		damage = maxi(hp, damage)
	hp = maxi(hp - damage, 0)
	broken = hp == 0
	_reduced = bool(hit.get("reduced_motion", false))
	_impact = 0.10
	var heavy := bool(hit.get("heavy", false))
	_flash_end_usec = 0 if _reduced else Time.get_ticks_usec() + (80000 if broken or heavy else 60000)
	_hitstop = 0.0 if broken or heavy else 0.035
	if not _is_crystal():
		var direction: Vector2 = hit.get("direction", Vector2.RIGHT)
		_recoil = direction * float(hit.get("knockback", 0.0))
	if broken:
		set_deferred("collision_layer", 0)
		destroyed.emit(target_id)
	queue_redraw()
	return {"accepted": true, "broken": broken, "position": global_position, "crystal": _is_crystal()}

func hit_rect() -> Rect2:
	return Rect2(global_position - size * 0.5, size)

func _is_crystal() -> bool:
	return kind == "crystal" or kind == "high_pressure"

func _process(_delta: float) -> void:
	# Colour recovers in real time even while the target or world is stopped.
	if _flash_end_usec > 0 and Time.get_ticks_usec() >= _flash_end_usec:
		_flash_end_usec = 0
		queue_redraw()

func _physics_process(delta: float) -> void:
	if _hitstop > 0.0:
		_hitstop = maxf(0.0, _hitstop - delta)
		return
	_impact = maxf(0.0, _impact - delta)
	if broken:
		if _impact <= 0.0:
			queue_free()
		queue_redraw()
		return
	if _is_crystal():
		queue_redraw()
		return
	_clock += delta
	_contact_cooldown = maxf(0.0, _contact_cooldown - delta)
	_recoil = _recoil.move_toward(Vector2.ZERO, 1800.0 * delta)
	_drift += _recoil * delta
	_drift = _drift.move_toward(Vector2.ZERO, 34.0 * delta)
	position = _origin + patrol_axis.normalized() * sin(_clock * 1.55) * travel + _drift
	_check_contact(delta)
	queue_redraw()

func _check_contact(delta: float) -> void:
	if is_instance_valid(_contact_actor):
		_contact_timer -= delta
		if _contact_timer <= 0.0:
			var courier := _contact_actor
			_contact_actor = null
			player_hit.emit(courier)
		return
	if not contact_enabled or _contact_cooldown > 0.0:
		return
	for node in get_tree().get_nodes_in_group("shift_attack_actor"):
		if not node is CharacterBody2D or node.is_queued_for_deletion():
			continue
		if node.get("ghost") == true or not node.has_node("ShiftCombat"):
			continue
		var player_pos: Vector2 = node.global_position
		if not hit_rect().intersects(Rect2(player_pos - Vector2(12,13), Vector2(24,26))):
			continue
		var direction := Vector2(signf(player_pos.x - global_position.x), 0.0)
		if node.get_node("ShiftCombat").hurt(direction):
			_contact_actor = node
			_contact_cooldown = 0.7
			_contact_timer = 0.08
		return

func _draw() -> void:
	var impact_progress := clampf(_impact / 0.10, 0.0, 1.0) if not _reduced else 0.0
	if broken and not _reduced:
		var burst_scale := lerpf(1.35, 0.7, impact_progress)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * burst_scale)
	elif impact_progress > 0.0:
		var spring := sin((1.0 - impact_progress) * PI * 1.5) * impact_progress
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0 - spring * 0.35, 1.0 + spring * 0.35))
	var flash := _flash_end_usec > Time.get_ticks_usec()
	var trim := AMBER if _reduced and _impact > 0.0 else COPPER
	if _is_crystal():
		_draw_crystal(flash, trim)
	else:
		_draw_patrol(flash, trim)

func _draw_crystal(flash: bool, trim: Color) -> void:
	var half := size * 0.5
	var jagged := PackedVector2Array([
		Vector2(-half.x, -half.y), Vector2(half.x * 0.45, -half.y),
		Vector2(half.x, -half.y * 0.77), Vector2(half.x * 0.76, -half.y * 0.42),
		Vector2(half.x, 0.0), Vector2(half.x * 0.80, half.y * 0.49),
		Vector2(half.x, half.y), Vector2(-half.x, half.y), Vector2(-half.x * 0.82, half.y * 0.55),
		Vector2(-half.x, half.y * 0.14), Vector2(-half.x * 0.73, -half.y * 0.30)
	])
	draw_colored_polygon(jagged, CREAM if flash else PLUM)
	jagged.append(jagged[0])
	draw_polyline(jagged, INK, 6.0, true)
	draw_line(Vector2(-half.x * 0.55, -half.y + 4.0), Vector2(half.x * 0.48, half.y - 4.0), trim, 2.0, true)
	for offset in [-0.62, 0.0, 0.62]:
		var y: float = half.y * offset
		var span := minf(half.x * 0.78, 17.0)
		var depth := minf(half.y * 0.22, 26.0)
		var gem := PackedVector2Array([Vector2(-span, y), Vector2(0.0, y - depth), Vector2(span, y), Vector2(0.0, y + depth)])
		draw_colored_polygon(gem, CREAM if flash else CRYSTAL if offset == 0.0 else Color("#9d465b"))
		gem.append(gem[0])
		draw_polyline(gem, COPPER, 1.8, true)
	var font := ThemeDB.fallback_font
	if half.y > 35.0:
		draw_string(font, Vector2(-8, 6), "×" if kind == "high_pressure" else "!", HORIZONTAL_ALIGNMENT_CENTER, 16, 18, INK)

func _draw_patrol(flash: bool, trim: Color) -> void:
	var leg := sin(_clock * 9.0) * 3.0 if not _reduced else 0.0
	var half := size * 0.5
	for index in 3:
		var x := (index - 1.0) * half.x * 0.55
		var stroke := COPPER if flash else INK
		draw_line(Vector2(x, 0), Vector2(x - 5.0, (half.y - leg) * gravity_sign), stroke, 4.0, true)
		draw_line(Vector2(-x, 0), Vector2(-x + 5.0, (half.y + leg) * gravity_sign), stroke, 4.0, true)
	var body := PackedVector2Array([
		Vector2(-half.x, 1), Vector2(-half.x * 0.72, -half.y * 0.62 * gravity_sign),
		Vector2(half.x * 0.46, -half.y * 0.82 * gravity_sign),
		Vector2(half.x, -half.y * 0.17 * gravity_sign), Vector2(half.x * 0.76, half.y * 0.38 * gravity_sign),
		Vector2(-half.x * 0.8, half.y * 0.44 * gravity_sign)
	])
	draw_colored_polygon(body, CREAM if flash else PLUM)
	body.append(body[0])
	draw_polyline(body, INK, 4.0, true)
	draw_line(body[1], body[2], trim, 2.0, true)
	var diode := Vector2(3, -2 * gravity_sign)
	draw_circle(diode, 8.0, Color("#eb5a644d"))
	draw_colored_polygon(PackedVector2Array([diode + Vector2(-4, 0), diode + Vector2(0, -5), diode + Vector2(4, 0), diode + Vector2(0, 5)]), CRYSTAL)
	if kind == "guardian":
		draw_arc(Vector2.ZERO, half.x * 0.87, -PI * 0.88, -PI * 0.14, 16, COPPER, 3.0, true)
