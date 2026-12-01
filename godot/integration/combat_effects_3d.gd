extends Node3D

const Effects = preload("res://integration/combat_effects.gd")
const BRASS := Color("#e5be83")
const CREAM := Color("#f5ecd8")
const ROSE := Color("#e086c8")
const RED := Color("#eb5a64")

var combat: Node
var _sound: Node2D
var _shards: Array[Dictionary] = []
var _marks: Array[Dictionary] = []
var _camera: Camera3D
var _shake_applied := Vector2.ZERO
var _shake_axis := Vector2.ZERO
var _shake_time := 0.0
var _shake_duration := 0.0
var _shake_amplitude := 0.0

func _ready() -> void:
	_sound = Effects.new()
	_sound.combat = combat
	add_child(_sound)

func swing(origin: Vector3, direction: Vector3, reach: Vector2, tier: int, heavy: bool, combo: int) -> void:
	var forward := direction.normalized()
	var sideways := forward.cross(Vector3.UP)
	var points := PackedVector3Array()
	for index in 23:
		var theta := lerpf(-1.24, 1.24, index / 22.0) + float(combo - 1) * 0.095
		var point := forward * cos(theta) * reach.x * 0.016 + sideways * sin(theta) * reach.y * 0.0115
		points.append(point + Vector3.UP * 0.045 * sin(theta))
	if tier == 3 or heavy:
		_mark(origin, points, ROSE if tier == 3 else BRASS, 0.19, 0.14)
	_mark(origin + Vector3.UP * 0.012, points, BRASS, 0.10, 0.14)
	_mark(origin + Vector3.UP * 0.026, points, CREAM, 0.027, 0.14)
	_sound._sound("swing")

func launch_streak(origin: Vector3, direction: Vector3) -> void:
	var points := PackedVector3Array([Vector3.ZERO, direction * 4.3, direction * 5.2])
	_mark(origin, points, ROSE, 0.15, 0.23)
	_mark(origin + Vector3.UP * 0.015, points, BRASS, 0.055, 0.23)

func impact(origin: Vector3, direction: Vector3, major: bool, crystal: bool) -> void:
	_burst(origin, direction, 14 if major else 6, RED if crystal else CREAM, major)
	_shake(direction, 6.0 if major else 2.5, 0.14 if major else 0.08)
	_sound._sound("break" if major else "hit")

func hurt(origin: Vector3, direction: Vector3) -> void:
	_burst(origin, direction, 8, RED, false)
	_shake(direction, 8.0, 0.18)
	_sound._sound("hit")

func _mark(origin: Vector3, points: PackedVector3Array, color: Color, width: float, life: float) -> void:
	var material := _material(color)
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, material)
	for index in points.size():
		var next := mini(points.size() - 1, index + 1)
		var previous := maxi(0, index - 1)
		var normal := (points[next] - points[previous]).cross(Vector3.UP).normalized() * width * 0.5
		mesh.surface_add_vertex(points[index] + normal)
		mesh.surface_add_vertex(points[index] - normal)
	mesh.surface_end()
	var node := MeshInstance3D.new()
	node.mesh = mesh
	add_child(node)
	node.set_as_top_level(true)
	node.global_position = origin
	_marks.append({"node": node, "material": material, "color": color, "life": life, "age": 0.0})

func _burst(origin: Vector3, direction: Vector3, count: int, accent: Color, major: bool) -> void:
	for index in count:
		var material := _material(accent if index % 3 == 0 else BRASS)
		var shard := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		var size := randf_range(0.035, 0.095) if major else 0.038
		mesh.size = Vector3(size, size, size * 1.5)
		shard.mesh = mesh
		shard.material_override = material
		add_child(shard)
		shard.set_as_top_level(true)
		shard.global_position = origin
		var velocity := direction.rotated(Vector3.UP, randf_range(-1.8, 1.8)) * randf_range(0.9, 3.0)
		velocity += Vector3.UP * randf_range(1.4, 3.1)
		_shards.append({"node": shard, "material": material, "color": material.albedo_color,
			"age": 0.0, "life": 0.5 if major else 0.26, "velocity": velocity, "floor": origin.y - 0.32, "bounced": false})

func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	return material

func _process(delta: float) -> void:
	_clear_shake()
	_shake_time = 0.0 if combat.reduced_motion() else maxf(0.0, _shake_time - delta)
	if _shake_time > 0.0 and is_instance_valid(_camera):
		var phase := 1.0 - _shake_time / _shake_duration
		_shake_applied = _shake_axis * _shake_amplitude * cos(phase * TAU * 2.4) * (1.0 - phase)
		_camera.h_offset += _shake_applied.x
		_camera.v_offset += _shake_applied.y
	for index in range(_marks.size() - 1, -1, -1):
		if _fade(_marks[index], delta):
			_marks.remove_at(index)
	for index in range(_shards.size() - 1, -1, -1):
		var piece := _shards[index]
		if _fade(piece, delta):
			_shards.remove_at(index)
			continue
		piece.velocity *= exp(-1.2 * delta)
		piece.velocity.y -= 11.0 * delta
		piece.node.global_position += piece.velocity * delta
		if piece.node.global_position.y <= piece.floor:
			piece.node.global_position.y = piece.floor
			piece.velocity.y = 0.0 if piece.bounced else -piece.velocity.y * 0.32
			piece.bounced = true

func _fade(effect: Dictionary, delta: float) -> bool:
	effect.age += delta
	if effect.age >= effect.life:
		effect.node.queue_free()
		return true
	effect.material.albedo_color = Color(effect.color, 1.0 - effect.age / effect.life)
	return false

func _shake(direction: Vector3, amount: float, duration: float) -> void:
	if combat.reduced_motion():
		return
	_clear_shake()
	_camera = get_viewport().get_camera_3d()
	if not is_instance_valid(_camera):
		return
	_shake_axis = Vector2(direction.dot(_camera.global_basis.x), direction.dot(_camera.global_basis.y)).normalized()
	_shake_amplitude = amount * _camera.size / get_viewport().get_visible_rect().size.y
	_shake_duration = duration
	_shake_time = duration

func _clear_shake() -> void:
	if is_instance_valid(_camera):
		_camera.h_offset -= _shake_applied.x
		_camera.v_offset -= _shake_applied.y
	_shake_applied = Vector2.ZERO

func _exit_tree() -> void:
	_clear_shake()
