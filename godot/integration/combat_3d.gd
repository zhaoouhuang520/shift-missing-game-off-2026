extends "res://integration/combat.gd"

const Effects3D = preload("res://integration/combat_effects_3d.gd")
const PX_TO_METERS := 0.02
var _recoil_3d := Vector3.ZERO

func _make_effects() -> Node:
	return Effects3D.new()

func _heading() -> Variant:
	return actor.attack_heading

func _hit_nearby(reach: Vector2, wave: bool) -> void:
	var body := actor as CharacterBody3D
	var origin: Vector3 = _wave.origin if wave else body.global_position
	var forward: Vector3 = _facing
	var side := forward.cross(Vector3.UP)
	var depth := reach.x * PX_TO_METERS
	var width := reach.y * PX_TO_METERS * 0.5
	var scope := body.get_parent()
	for target in get_tree().get_nodes_in_group("shift_attack_target_3d"):
		if not target is Node3D or target.is_queued_for_deletion() or not scope.is_ancestor_of(target):
			continue
		if not target.has_method("take_damage") or _hits.has(target.get_instance_id()):
			continue
		var target_pos: Vector3 = target.global_position
		var offset := target_pos - origin
		var advance := offset.dot(forward)
		var lateral := absf(offset.dot(side))
		if advance < 0.0 or absf(offset.y) > width + 0.3 or lateral > width + 0.24:
			continue
		if advance > depth * (1.0 - clampf(lateral / width, 0.0, 1.0) * 0.24) + 0.28:
			continue
		var ray := PhysicsRayQueryParameters3D.create(origin, target_pos, 1 | 4 | 8, [body.get_rid()])
		if not body.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			continue
		_hit(target, wave)

func _set_recoil() -> void:
	_recoil_3d = -Vector3(_facing) * 45.0 * PX_TO_METERS
	_hang_time = 0.06

func apply_recoil(delta: float) -> void:
	var body := actor as CharacterBody3D
	body.velocity += _recoil_3d
	_recoil_3d = Vector3.ZERO
	if _hang_time <= 0.0 or body.is_on_floor():
		_hang_time = 0.0
		return
	if body.velocity.y * float(actor.gravity_sign) < 0.0:
		body.velocity.y = 0.0
	_hang_time = maxf(0.0, _hang_time - delta)
