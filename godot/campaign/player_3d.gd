extends CharacterBody3D

const HeroVisual = preload("res://campaign/hero_visual_3d.gd")
const Combat = preload("res://integration/combat_3d.gd")

## The 3D actor uses the same ability rules as the campaign's 2D actor.
## A frozen physical shell remains when the soul flies away.
var world: Node
var game: Node
var ghost := false
var gravity_sign := 1.0
var flip_ready := true
var shell := Vector3.ZERO
var ghost_age := 0.0
var ghost_distance := 0.0
var support_frames := 0
var recharge_lock := 0
var coyote := 0.0
var jump_buffer := 0.0
var clock := 0.0
var visual: Node3D
var shell_proxy: StaticBody3D
var shell_shape: CollisionShape3D
var soul_line: MeshInstance3D
var body_shape: CollisionShape3D
var facing := 0.0
var attack_heading := Vector3.BACK
var combat: Node
var shell_gravity := 1.0
var shell_visual: Node3D
var arrival_anim := 0.36
var takeoff_anim := 0.0
var landing_anim := 0.0
var flip_anim := 0.0
var separation_anim := 0.0
var recall_anim := 0.0
var celebration_anim := 0.0
var visual_angle := 0.0
var animation_state := "arrival_fold"
var animation_phase := 0.0
var _was_supported := false
var _recall_origin := Vector3.ZERO

const WALK_SPEED := 5.5
const SOUL_SPEED := 5.5
const SOUL_VERTICAL := 4.0
const GRAVITY := 21.0
const JUMP_SPEED := 8.0
const SOUL_SECONDS := 7.0
const SOUL_RADIUS := 7.2

func _ready() -> void:
	world = get_parent()
	game = world.game
	collision_layer = 2
	collision_mask = 5
	floor_snap_length = 0.12
	safe_margin = 0.005
	platform_floor_layers = 1
	platform_wall_layers = 0
	platform_on_leave = CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING
	up_direction = Vector3.UP * gravity_sign
	body_shape = CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.58, 0.68, 0.5)
	body_shape.shape = shape
	add_child(body_shape)
	visual = _courier_model()
	add_child(visual)
	shell_proxy = StaticBody3D.new()
	shell_proxy.name = "FrozenBody"
	shell_proxy.collision_layer = 0
	shell_proxy.collision_mask = 0
	add_child(shell_proxy)
	shell_proxy.set_as_top_level(true)
	shell_shape = CollisionShape3D.new()
	shell_shape.shape = shape.duplicate()
	shell_shape.disabled = true
	shell_proxy.add_child(shell_shape)
	shell_visual = _courier_model()
	shell_proxy.add_child(shell_visual)
	shell_proxy.hide()
	soul_line = MeshInstance3D.new()
	add_child(soul_line)
	soul_line.set_as_top_level(true)
	soul_line.position = Vector3.ZERO
	soul_line.material_override = _soul_material(0.82)
	soul_line.hide()
	combat = Combat.new()
	combat.configure(self, game, false)
	add_child(combat)
	visual_angle = PI if gravity_sign < 0 else 0.0
	_update_visual()

func _physics_process(delta: float) -> void:
	var frozen: bool = combat.is_hitstopped()
	combat.advance(delta)
	if frozen or combat.is_hitstopped():
		return
	clock += delta
	arrival_anim=maxf(0.0,arrival_anim-delta)
	takeoff_anim=maxf(0.0,takeoff_anim-delta)
	landing_anim=maxf(0.0,landing_anim-delta)
	flip_anim=maxf(0.0,flip_anim-delta)
	separation_anim=maxf(0.0,separation_anim-delta)
	recall_anim=maxf(0.0,recall_anim-delta)
	celebration_anim=maxf(0.0,celebration_anim-delta)
	if not is_instance_valid(game):
		return
	up_direction = Vector3.UP * gravity_sign
	if Input.is_action_just_pressed("spirit"):
		toggle_ghost()
	if ghost:
		_process_soul(delta)
	else:
		_process_body(delta)
	_update_animation(delta)
	_update_visual()

func _process_body(delta: float) -> void:
	recharge_lock = maxi(0, recharge_lock - 1)
	if is_on_floor() and recharge_lock == 0:
		support_frames += 1
		if support_frames >= 2:
			flip_ready = true
	else:
		support_frames = 0
	coyote = 0.11 if is_on_floor() else maxf(0.0, coyote - delta)
	jump_buffer = 0.12 if Input.is_action_just_pressed("jump") else maxf(0.0, jump_buffer - delta)
	if Input.is_action_just_pressed("flip") and combat.permits_flip():
		if not game.can_use("gravity"):
			game.notice("重力许可还未签发，先找倒班王。")
		elif not flip_ready:
			game.notice("G：先落稳，再翻转。")
		else:
			gravity_sign *= -1.0
			velocity.y = 0.0
			flip_ready = false
			support_frames = 0
			recharge_lock = 3
			coyote = 0.0
			jump_buffer = 0.0
			up_direction = Vector3.UP * gravity_sign
			flip_anim = 0.32
			if game.has_method("play_cue"):
				game.play_cue("gravity")
			combat.cancel_for_flip()
	var direction := Input.get_vector("left", "right", "depth_up", "depth_down")
	velocity.x = direction.x * WALK_SPEED
	velocity.z = direction.y * WALK_SPEED
	velocity.y -= GRAVITY * gravity_sign * delta
	if coyote > 0.0 and jump_buffer > 0.0:
		velocity.y = JUMP_SPEED * gravity_sign
		takeoff_anim = 0.18
		coyote = 0.0
		jump_buffer = 0.0
		# Jumping leaves the one available mid-air gravity change intact.
		support_frames = 0
		recharge_lock = 2
	combat.apply_recoil(delta)
	move_and_slide()
	if direction.length_squared() > 0.04:
		attack_heading = Vector3(direction.x, 0.0, direction.y).normalized()
		facing = lerp_angle(facing, atan2(direction.x, direction.y), minf(delta * 12.0, 1.0))

func _process_soul(delta: float) -> void:
	ghost_age += delta
	if Input.is_action_just_pressed("flip"):
		game.notice("灵魂不能翻转重力；Q 先回到身体。")
	var direction := Input.get_vector("left", "right", "depth_up", "depth_down")
	velocity.x = direction.x * SOUL_SPEED
	velocity.z = direction.y * SOUL_SPEED
	velocity.y = (float(Input.is_action_pressed("jump")) - float(Input.is_action_pressed("descend"))) * SOUL_VERTICAL
	move_and_slide()
	ghost_distance = global_position.distance_to(shell)
	var no_timer: bool = bool(game.options.get("unlimited_spirit", false))
	if ghost_distance > SOUL_RADIUS or (not no_timer and ghost_age >= SOUL_SECONDS):
		var reason := "灵魂距离过远，已回到身体。" if ghost_distance > SOUL_RADIUS else "本次离体结束，已回到身体；机关签章仍保留。"
		recall()
		game.notice(reason)
		return
	var line_mesh := ImmediateMesh.new()
	line_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	line_mesh.surface_add_vertex(shell)
	line_mesh.surface_add_vertex(global_position)
	line_mesh.surface_end()
	soul_line.mesh = line_mesh

func toggle_ghost() -> void:
	if ghost:
		recall()
		return
	if not game.can_use("spirit"):
		game.notice("灵魂许可还未签发，先去身外办公室。")
		return
	if not is_on_floor() or support_frames < 2:
		game.notice("Q：请先在固定支撑面落稳。")
		return
	if not _fixed_support():
		game.notice("升降机不是工位；请先走到固定支撑面。")
		return
	shell = global_position
	shell_gravity = gravity_sign
	ghost = true
	ghost_age = 0.0
	ghost_distance = 0.0
	velocity = Vector3.ZERO
	collision_mask = 9
	separation_anim = 0.34
	shell_proxy.global_position = shell
	shell_proxy.rotation = Vector3(0.0, facing, PI if gravity_sign < 0.0 else 0.0)
	shell_proxy.collision_layer = 2
	shell_shape.set_deferred("disabled", false)
	shell_proxy.show()
	soul_line.show()
	_tint(visual, true)
	if game.has_method("play_cue"):
		game.play_cue("spirit")

func recall() -> void:
	if not ghost:
		return
	_recall_origin = global_position
	if game.has_method("play_cue"):
		game.play_cue("return")
	recall_anim = 0.30
	ghost = false
	global_position = shell
	gravity_sign = shell_gravity
	up_direction = Vector3.UP * gravity_sign
	velocity = Vector3.ZERO
	collision_mask = 5
	ghost_distance = 0.0
	ghost_age = 0.0
	support_frames = 0
	flip_ready = true
	recharge_lock = 2
	shell_proxy.collision_layer = 0
	shell_shape.set_deferred("disabled", true)
	shell_proxy.hide()
	soul_line.hide()
	_tint(visual, false)

func _fixed_support() -> bool:
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		if collision.get_normal().dot(up_direction) < 0.6:
			continue
		var support := collision.get_collider()
		if is_instance_valid(support) and bool(support.get_meta("moving_platform", false)):
			return false
	return true

func body_position() -> Vector3:
	return shell if ghost else global_position

func body_gravity() -> float:
	return shell_gravity if ghost else gravity_sign

func is_stable_body() -> bool:
	return ghost or (is_on_floor() and support_frames >= 2)

func status() -> Dictionary:
	return {"ghost": ghost, "gravity": gravity_sign, "flip_ready": flip_ready,
		"time_left": maxf(0.0, SOUL_SECONDS - ghost_age),
		"distance_ratio": clampf(ghost_distance / SOUL_RADIUS, 0.0, 1.0)}

func _update_animation(delta: float) -> void:
	var supported: bool=is_on_floor() and not ghost
	if supported and not _was_supported and arrival_anim<=0.0:landing_anim=0.20
	_was_supported=supported
	var target: float=PI if gravity_sign<0 and not ghost else 0.0
	visual_angle=lerp_angle(visual_angle,target,minf(delta*15.0,1.0)) if flip_anim>0 and not _reduced_motion() else target
	if celebration_anim>0:
		animation_state="celebrate";animation_phase=1.0-celebration_anim/0.9
	elif arrival_anim>0:
		animation_state="arrival_fold";animation_phase=1.0-arrival_anim/0.36
	elif recall_anim>0:
		animation_state="recall_join";animation_phase=1.0-recall_anim/0.3
	elif separation_anim>0 and ghost:
		animation_state="soul_separate";animation_phase=1.0-separation_anim/0.34
	elif ghost:
		animation_state="soul_drift";animation_phase=fmod(clock*1.3,1.0)
	elif flip_anim>0:
		animation_state="gravity_flip";animation_phase=1.0-flip_anim/0.32
	elif takeoff_anim>0:
		animation_state="jump_takeoff";animation_phase=1.0-takeoff_anim/0.18
	elif not supported:
		animation_state="jump_rise" if velocity.y*gravity_sign>0.4 else "fall"
		animation_phase=clampf(absf(velocity.y)/12.0,0,1)
	elif landing_anim>0:
		animation_state="land_squash";animation_phase=1.0-landing_anim/0.2
	elif Vector2(velocity.x,velocity.z).length_squared()>0.2:
		animation_state="walk";animation_phase=fmod(clock*2.7,1.0)
	else:
		animation_state="idle_blink" if fmod(clock,3.6)>3.43 else "idle_breathe"
		animation_phase=fmod(clock/3.6,1.0)

func animation_status() -> Dictionary:
	return {"state":animation_state,"phase":animation_phase,"clock":clock,"mode":"3D","ghost":ghost,"reduced_motion":_reduced_motion()}

func play_celebration() -> void:
	celebration_anim=0.9

func _reduced_motion() -> bool:
	return is_instance_valid(game) and bool(game.options.get("reduced_motion",false))

func _update_visual() -> void:
	if not is_instance_valid(visual):return
	var amount: float=0.25 if _reduced_motion() else 1.0
	visual.rotation=Vector3(0.0,facing,visual_angle)
	var walking: bool=animation_state=="walk"
	visual.position.y=absf(sin(clock*16.0))*0.022*amount if walking else 0.0
	visual.pose(animation_status())
	if not ghost:
		var attack_scale: Vector2 = combat.swing_squash()
		visual.scale = Vector3(attack_scale.x, attack_scale.y, attack_scale.x)
	if ghost and is_instance_valid(shell_visual):
		shell_visual.pose({"state":"idle_breathe","clock":clock,"phase":0,"parked":true,"reduced_motion":_reduced_motion()})
	if recall_anim>0 and not _reduced_motion():
		var p: float=1.0-recall_anim/0.3
		var line_mesh:=ImmediateMesh.new();line_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
		line_mesh.surface_add_vertex(_recall_origin.lerp(global_position,p))
		line_mesh.surface_add_vertex(global_position)
		line_mesh.surface_end();soul_line.mesh=line_mesh;soul_line.show()
	elif not ghost:soul_line.hide()

func _courier_model() -> Node3D:
	return HeroVisual.new()

func _soul_material(alpha: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.73, 0.56, 1.0, alpha)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = Color("aa82e9")
	mat.emission_energy_multiplier = 0.55
	return mat

func _tint(node: Node, active: bool) -> void:
	if node.has_method("set_soul"):
		node.set_soul(active)
		return
	if node is MeshInstance3D:
		node.material_override = _soul_material(0.68) if active else null
	for child in node.get_children():
		_tint(child, active)
