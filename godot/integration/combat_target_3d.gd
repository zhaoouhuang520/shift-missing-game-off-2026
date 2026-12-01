extends Node3D

signal destroyed(id: String)
signal player_hit(player: CharacterBody3D)

const INK := Color("#2d2234")
const GOLD := Color("#d6b17b")
const CREAM := Color("#fff8e8")
const CRYSTAL := Color("#eb5a64")

var hp := 3
var broken := false
var target_id := ""
var travel := 0.0
var _origin := Vector3.ZERO
var _clock := 0.0
var _impact := 0.0
var _flash_end_usec := 0
var _hitstop := 0.0
var _recoil := Vector3.ZERO
var _drift := Vector3.ZERO
var _reduced := false
var _visual: Node3D
var _metal: StandardMaterial3D
var _alarm: StandardMaterial3D
var _contact_actor: CharacterBody3D
var _contact_timer := 0.0
var contact_enabled := true

func configure(id: String, patrol_distance := 0.38) -> void:
	target_id = id
	travel = patrol_distance

func _ready() -> void:
	_origin = position
	add_to_group("shift_attack_target_3d")
	_visual = Node3D.new()
	add_child(_visual)
	_metal = _material(INK)
	_alarm = _material(CRYSTAL, true)
	var frame := _material(GOLD)
	_box(Vector3.ZERO, Vector3(0.72, 0.46, 0.61), _metal, 0.0)
	for sign_value in [-1.0, 1.0]:
		var side: float = sign_value
		_box(Vector3(side * 0.23, 0.24, 0.0), Vector3(0.14, 0.15, 0.62), frame, 0.0)
		_box(Vector3(0.0, 0.03, side * 0.33), Vector3(0.20, 0.20, 0.09), _alarm, PI * 0.25)
		for index in [-1.0, 0.0, 1.0]:
			_box(Vector3(side * 0.35, -0.20, float(index) * 0.21), Vector3(0.22, 0.10, 0.075), frame, side * 0.4)

func take_damage(hit: Dictionary) -> Dictionary:
	var tier := int(hit.get("tier", 0))
	var damage := int(hit.get("damage", 0))
	if broken or tier < 1 or damage < 1:
		return {"accepted": false}
	hp = maxi(0, hp - damage)
	broken = hp == 0
	_reduced = bool(hit.get("reduced_motion", false))
	var heavy := bool(hit.get("heavy", false))
	_flash_end_usec = 0 if _reduced else Time.get_ticks_usec() + (80000 if broken or heavy else 60000)
	_impact = 0.10
	_hitstop = 0.0 if broken or heavy else 0.035
	if _reduced:
		_visual.scale = Vector3.ONE
	_recoil = Vector3(hit.get("direction", Vector3.RIGHT)) * minf(3.2, float(hit.get("knockback", 0.0)) * 0.02)
	if broken:
		destroyed.emit(target_id)
	return {"accepted": true, "broken": broken, "position": global_position}

func _process(_delta: float) -> void:
	# Material feedback must start and end independently of hitstop.
	var flash := _flash_end_usec > Time.get_ticks_usec()
	_metal.albedo_color = CREAM if flash else INK
	_alarm.albedo_color = CREAM if flash else (GOLD if _reduced and _impact > 0.0 else CRYSTAL)
	_alarm.emission = CREAM if flash else CRYSTAL

func _physics_process(delta: float) -> void:
	if _hitstop > 0.0:
		_hitstop = maxf(0.0, _hitstop - delta)
		return
	_clock += delta
	_impact = maxf(0.0, _impact - delta)
	if not _reduced:
		var f := _impact / 0.10
		_visual.scale = Vector3(1.0 - f * 0.24, 1.0 + f * 0.24, 1.0 - f * 0.18)
		_visual.rotation.y = sin(_clock * 3.5) * 0.16
	if broken:
		if _impact <= 0.0:
			queue_free()
		return
	_recoil = _recoil.move_toward(Vector3.ZERO, 16.0 * delta)
	_drift = (_drift + _recoil * delta).limit_length(0.35).move_toward(Vector3.ZERO, 0.3 * delta)
	position = _origin + Vector3.RIGHT * sin(_clock * 1.5) * travel + _drift
	_check_contact(delta)

func _check_contact(delta: float) -> void:
	if is_instance_valid(_contact_actor):
		_contact_timer -= delta
		if _contact_timer <= 0.0:
			var courier := _contact_actor
			_contact_actor = null
			player_hit.emit(courier)
		return
	if not contact_enabled:
		return
	for actor in get_tree().get_nodes_in_group("shift_attack_actor"):
		if not actor is CharacterBody3D or actor.is_queued_for_deletion() or actor.get("ghost"):
			continue
		if actor.global_position.distance_to(global_position) > 0.64 or not actor.has_node("ShiftCombat"):
			continue
		var direction: Vector3 = (actor.global_position - global_position).normalized()
		if actor.get_node("ShiftCombat").hurt(direction):
			_contact_actor = actor
			_contact_timer = 0.08

func _material(color: Color, glow := false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.45 if not glow else 0.05
	material.roughness = 0.58
	material.emission_enabled = glow
	material.emission = color
	return material

func _box(point: Vector3, dimensions: Vector3, material: StandardMaterial3D, tilt: float) -> void:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.material_override = material
	item.position = point
	item.rotation.z = tilt
	_visual.add_child(item)
