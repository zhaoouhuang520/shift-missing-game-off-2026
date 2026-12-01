extends CharacterBody2D

const Combat = preload("res://integration/combat.gd")
const KeycapShape = preload("res://integration/keycap_shape.gd")
const WALK_SPEED := 275.0
const SOUL_SPEED := 240.0
const GRAVITY_FORCE := 1050.0
const JUMP_SPEED := 410.0
const LAND_TIME := 0.14
const MIN_LAND_SPEED := 140.0
const HURT_TIME := 0.18
const SOLE_Y := 21.5
const CEILING_STRIDE_CYCLE := 100.0
const SOUL_RADIUS := 360.0
const SOUL_SECONDS := 7.0
const FLIGHT_SPEED := 305.0
const FLIGHT_UP := &"shift_flight_up"
const FLIGHT_DOWN := &"shift_flight_down"

var game: Node
var world: Node2D
var ghost := false
var gravity_sign := 1.0
var flip_ready := true
var shell := Vector2.ZERO
var ghost_age := 0.0
var shell_gravity := 1.0
var shell_proxy: StaticBody2D
var coyote := 0.0
var jump_buffer := 0.0
var support_frames := 0
var clock := 0.0
var flip_anim := 0.0
var facing := 1.0
var recall_flash := 0.0
var _started := false
var arrival_anim := 0.36
var takeoff_anim := 0.0
var landing_anim := 0.0
var landing_strength := 0.0
var hurt_anim := 0.0
var hurt_direction := 0.0
var separation_anim := 0.0
var celebration_anim := 0.0
var visual_angle := 0.0
var ceiling_walk_distance := 0.0
var animation_state := "arrival_fold"
var animation_phase := 0.0
var _was_supported := false
var _trail: Array[Vector2] = []
var _trail_clock := 0.0
var _recall_origin := Vector2.ZERO
var combat: Node
var flying := false
var _ascended_on_this_flight := false

func _ready() -> void:
	game = get_parent().game
	world = get_parent()
	collision_layer = 2
	collision_mask = 5
	floor_snap_length = 5.0
	floor_max_angle = 0.8
	platform_floor_layers = 1
	platform_on_leave = CharacterBody2D.PLATFORM_ON_LEAVE_DO_NOTHING
	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(30, 34)
	collider.shape = shape
	add_child(collider)
	up_direction = Vector2(0, -gravity_sign)
	shell = position
	combat = Combat.new()
	combat.configure(self, game, false)
	add_child(combat)
	_register_flight(FLIGHT_UP, [KEY_UP, KEY_W])
	_register_flight(FLIGHT_DOWN, [KEY_DOWN, KEY_S, KEY_C])
	_started = true
	visual_angle = PI if gravity_sign < 0 else 0.0

func _physics_process(delta: float) -> void:
	if not _started:
		return
	var frozen: bool = combat.is_hitstopped()
	combat.advance(delta)
	if frozen or combat.is_hitstopped():
		return
	clock += delta
	flip_anim = maxf(0.0, flip_anim - delta)
	recall_flash = maxf(0.0, recall_flash - delta)
	arrival_anim = maxf(0.0, arrival_anim - delta)
	takeoff_anim = maxf(0.0, takeoff_anim - delta)
	landing_anim = maxf(0.0, landing_anim - delta)
	hurt_anim = maxf(0.0, hurt_anim - delta)
	var landing_speed := 0.0
	separation_anim = maxf(0.0, separation_anim - delta)
	celebration_anim = maxf(0.0, celebration_anim - delta)
	var flipped_this_frame := false
	if Input.is_action_just_pressed("flip") and combat.permits_flip():
		flipped_this_frame = attempt_flip()
		if flipped_this_frame:
			combat.cancel_for_flip()
	if Input.is_action_just_pressed("spirit"):
		if ghost:
			recall()
		else:
			attempt_ghost()
	if ghost:
		flying = false
		_ascended_on_this_flight = false
		ghost_age += delta
		motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
		velocity = Input.get_vector("left", "right", "depth_up", "depth_down") * SOUL_SPEED
		move_and_slide()
		var unlimited: bool = bool(game.options.get("unlimited_spirit", false))
		if position.distance_to(shell) > SOUL_RADIUS:
			recall()
			game.notice("牵引线到头了，灵魂回到原来的身体。")
		elif not unlimited and ghost_age >= SOUL_SECONDS:
			recall()
			game.notice("下班铃响：已回到身体，开过的魂锁仍然有效。")
	else:
		motion_mode = CharacterBody2D.MOTION_MODE_GROUNDED
		up_direction = Vector2(0, -gravity_sign)
		# is_on_floor describes the previous move. A flip invalidates that
		# contact immediately so it cannot refill the charge in mid-flight.
		if is_on_floor() and not flipped_this_frame:
			support_frames += 1
			coyote = 0.11
			if support_frames >= 2:
				flip_ready = true
		else:
			support_frames = 0
			coyote = maxf(0.0, coyote - delta)
		jump_buffer = 0.12 if Input.is_action_just_pressed("jump") else maxf(0.0, jump_buffer - delta)
		var move_axis := Input.get_axis("left", "right")
		velocity.x = move_toward(velocity.x, move_axis * WALK_SPEED, 1850.0 * delta)
		if absf(move_axis) > 0.1:
			facing = signf(move_axis)
		var flight_axis := Input.get_axis(FLIGHT_UP, FLIGHT_DOWN)
		flying = not is_zero_approx(flight_axis) and game.can_use("flight")
		if flying:
			velocity.y = move_toward(velocity.y, flight_axis * FLIGHT_SPEED, 2700.0 * delta)
			jump_buffer = 0.0
		else:
			velocity.y += GRAVITY_FORCE * gravity_sign * delta
		if not flying and jump_buffer > 0.0 and coyote > 0.0 and not flipped_this_frame:
			velocity.y = -JUMP_SPEED * gravity_sign
			takeoff_anim = 0.18
			landing_anim = 0.0
			if game.has_method("play_cue"):
				game.play_cue("jump")
			jump_buffer = 0.0
			coyote = 0.0
			support_frames = 0
		combat.apply_recoil(delta)
		landing_speed = velocity.y * gravity_sign
		var start_height := position.y
		move_and_slide()
		if is_on_floor() or gravity_sign < 0.0 or flipped_this_frame:
			_ascended_on_this_flight = false
		elif flying and flight_axis < 0.0 and position.y < start_height:
			_ascended_on_this_flight = true
	_update_animation(delta, landing_speed)
	queue_redraw()

func can_open_wind_relay() -> bool:
	return _ascended_on_this_flight and not ghost and gravity_sign > 0.0 and not is_on_floor()

static func _register_flight(action: StringName, keys: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key
		InputMap.action_add_event(action, event)

func attempt_flip() -> bool:
	if ghost:
		game.notice("先按 Q 回到身体，再改变重力。")
		return false
	if not game.can_use("gravity"):
		game.notice("重力许可尚未签发。找到倒班王的签发台。")
		return false
	if not flip_ready:
		game.notice("这次翻转已使用；落稳地面或天花板后恢复。")
		return false
	gravity_sign *= -1.0
	up_direction = Vector2(0, -gravity_sign)
	velocity.y = 0.0
	flip_ready = false
	support_frames = 0
	coyote = 0.0
	jump_buffer = 0.0
	flip_anim = 0.32
	landing_anim = 0.0
	takeoff_anim = 0.0
	if game.has_method("play_cue"):
		game.play_cue("gravity")
	return true

func on_fixed_support() -> bool:
	if not is_on_floor() or support_frames < 2:
		return false
	for i in range(get_slide_collision_count()):
		var hit := get_slide_collision(i)
		if hit.get_normal().dot(up_direction) > 0.7:
			var collider = hit.get_collider()
			if collider is Node and collider.get_meta("moving_platform", false):
				return false
	return true

func attempt_ghost() -> bool:
	if not game.can_use("spirit"):
		game.notice("灵魂许可尚未签发。先完成倒班车间。")
		return false
	if not on_fixed_support():
		game.notice("请先落稳固定工位；升降机和半空不能留下身体。")
		return false
	ghost = true
	shell = position
	shell_gravity = gravity_sign
	ghost_age = 0.0
	velocity = Vector2.ZERO
	collision_mask = 9
	separation_anim = 0.34
	_trail.clear()
	shell_proxy = StaticBody2D.new()
	shell_proxy.name = "ParkedBody"
	shell_proxy.position = shell
	shell_proxy.collision_layer = 2
	shell_proxy.collision_mask = 0
	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(30, 34)
	collider.shape = shape
	shell_proxy.add_child(collider)
	world.add_child(shell_proxy)
	if game.has_method("play_cue"):
		game.play_cue("spirit")
	game.notice("身体已停好。WASD 出窍，Q 随时回身。")
	return true

func recall() -> void:
	if not ghost:
		return
	_recall_origin = position
	if game.has_method("play_cue"):
		game.play_cue("return")
	ghost = false
	position = shell
	gravity_sign = shell_gravity
	up_direction = Vector2(0, -gravity_sign)
	velocity = Vector2.ZERO
	collision_mask = 5
	motion_mode = CharacterBody2D.MOTION_MODE_GROUNDED
	support_frames = 0
	coyote = 0.0
	jump_buffer = 0.0
	recall_flash = 0.3
	landing_anim = 0.0
	takeoff_anim = 0.0
	if is_instance_valid(shell_proxy):
		shell_proxy.queue_free()
	shell_proxy = null
	_trail.clear()

func body_position() -> Vector2:
	return shell if ghost else position

func body_gravity() -> float:
	return shell_gravity if ghost else gravity_sign

func _update_animation(delta: float, landing_speed: float) -> void:
	var supported: bool = is_on_floor() and not ghost
	if not supported:
		landing_anim = 0.0
	elif not _was_supported and arrival_anim <= 0.0 and landing_speed >= MIN_LAND_SPEED:
		landing_anim = LAND_TIME
		landing_strength = clampf(landing_speed/JUMP_SPEED,0.45,1.0)
		if game.has_method("play_cue"):
			game.play_cue("land")
	_was_supported = supported
	var travel := absf(get_position_delta().x)
	if supported and gravity_sign < 0.0 and absf(velocity.x) > 20.0 and travel > 0.0:
		ceiling_walk_distance = fmod(ceiling_walk_distance + travel, CEILING_STRIDE_CYCLE)
		arrival_anim = 0.0
	else:
		ceiling_walk_distance = 0.0
	var target_angle: float = PI if gravity_sign < 0 and not ghost else 0.0
	if supported or _reduced_motion() or flip_anim <= 0.0:
		visual_angle = target_angle
	else:
		visual_angle = lerp_angle(visual_angle, target_angle, minf(delta * 15.0, 1.0))
	if ghost and not _reduced_motion():
		_trail_clock += delta
		if _trail_clock >= 0.045:
			_trail_clock = 0.0
			_trail.push_front(position)
			if _trail.size() > 9: _trail.pop_back()
	elif _reduced_motion():
		_trail.clear()
	if hurt_anim > 0.0:
		animation_state = "hurt"; animation_phase = 1.0-hurt_anim/HURT_TIME
	elif celebration_anim > 0:
		animation_state = "celebrate"; animation_phase = 1.0-celebration_anim/0.9
	elif arrival_anim > 0:
		animation_state = "arrival_fold"; animation_phase = 1.0-arrival_anim/0.36
	elif recall_flash > 0:
		animation_state = "recall_join"; animation_phase = 1.0-recall_flash/0.3
	elif separation_anim > 0 and ghost:
		animation_state = "soul_separate"; animation_phase = 1.0-separation_anim/0.34
	elif ghost:
		animation_state = "soul_drift"; animation_phase = fmod(clock*1.3,1.0)
	elif landing_anim > 0:
		animation_state = "land_squash"; animation_phase = 1.0-landing_anim/LAND_TIME
	elif flip_anim > 0:
		animation_state = "gravity_flip"; animation_phase = 1.0-flip_anim/0.32
	elif takeoff_anim > 0:
		animation_state = "jump_takeoff"; animation_phase = 1.0-takeoff_anim/0.18
	elif not supported:
		animation_state = "jump_rise" if velocity.y*gravity_sign < -25 else "fall"
		animation_phase = clampf(absf(velocity.y)/600.0,0,1)

	elif absf(velocity.x)>20:
		animation_state = "walk"; animation_phase = fmod(clock*2.7,1.0)
	else:
		animation_state = "idle_blink" if fmod(clock,3.6)>3.43 else "idle_breathe"
		animation_phase = fmod(clock/3.6,1.0)

func animation_status() -> Dictionary:
	return {"state":animation_state,"phase":animation_phase,"clock":clock,"mode":"2D","ghost":ghost,"reduced_motion":_reduced_motion()}

func play_hurt_feedback(direction: Vector2) -> void:
	hurt_anim = HURT_TIME
	hurt_direction = signf(direction.x)
	animation_state = "hurt"
	animation_phase = 0.0
	queue_redraw()


func play_celebration() -> void:
	celebration_anim = 0.9

func _reduced_motion() -> bool:
	return is_instance_valid(game) and bool(game.options.get("reduced_motion",false))

func _draw() -> void:
	var motion: float = 0.25 if _reduced_motion() else 1.0
	if ghost:
		var parked: Vector2 = shell-position
		draw_circle(parked,365,Color(0.7,0.53,0.85,0.025))
		draw_arc(parked,SOUL_RADIUS,0,TAU,96,Color(0.75,0.58,0.91,0.26),1.5)
		draw_line(parked,Vector2.ZERO,Color(0.8,0.66,0.96,0.56),1.5)
		draw_set_transform(parked,PI if shell_gravity<0 else 0.0)
		_draw_keycap(false,true,0.0,0.0)
		draw_set_transform(Vector2.ZERO)
		if not _reduced_motion():
			for i in range(_trail.size()-1,0,-1):
				var alpha: float = (1.0-float(i)/10.0)*0.19
				draw_circle(_trail[i]-position,15.0-float(i)*0.8,Color(0.72,0.53,1.0,alpha))
		draw_circle(Vector2.ZERO,27.0+sin(clock*5.0)*1.4*motion,Color(0.72,0.5,0.92,0.14))
		var split_scale: float = 1.0+sin((1.0-separation_anim/0.34)*PI)*0.12 if separation_anim>0 else 1.0
		draw_set_transform(Vector2(0,sin(clock*4)*2.0*motion),sin(clock*2)*0.05*motion,Vector2(split_scale,1.0))
		_draw_keycap(true,false,0.0,0.0)
		draw_set_transform(Vector2.ZERO)
		return
	var stride: float = sin(clock*17.0) if animation_state=="walk" else 0.0
	var bob: float = -absf(stride)*1.6*motion if animation_state=="walk" else sin(clock*2.3)*0.65*motion
	var ceiling_step := 0.0
	if gravity_sign < 0.0 and is_on_floor():
		stride = sin(ceiling_walk_distance / CEILING_STRIDE_CYCLE * TAU)
		ceiling_step = absf(stride)*3.0*motion
		bob = ceiling_step if ceiling_walk_distance > 0.0 else -bob
	# Facing is measured on screen; the cap is drawn in its rotating local space.
	var horizontal_orientation := cos(visual_angle)
	var lean: float = clampf(velocity.x/WALK_SPEED,-1,1)*0.07*motion*horizontal_orientation
	var squash := Vector2.ONE
	if animation_state == "hurt":
		var recoil := (hurt_anim/HURT_TIME)*motion
		lean += hurt_direction*gravity_sign*0.23*recoil
		squash = Vector2(1.0-0.09*recoil,1.0+0.07*recoil)
	elif animation_state == "land_squash":
		var weight := (landing_anim/LAND_TIME)*landing_strength*motion
		squash = Vector2(1.0+0.17*weight,1.0-0.20*weight)
	elif animation_state == "jump_takeoff":
		var stretch: float = sin((1.0-takeoff_anim/0.18)*PI)*motion
		squash=Vector2(1.0-stretch*0.10,1.0+stretch*0.14)
	elif animation_state=="fall":
		squash=Vector2(0.94,1.08)
	if arrival_anim>0 and not _reduced_motion():
		var unfold: float = smoothstep(0.0,1.0,1.0-arrival_anim/0.36)
		var folded_width := 0.68 if gravity_sign < 0.0 and is_on_floor() else 0.08
		squash.x*=lerpf(folded_width,1.0,unfold)
		lean+=(1.0-unfold)*0.16
	if celebration_anim>0:
		bob-=absf(sin((0.9-celebration_anim)*12))*5.0*motion
	squash *= Vector2(combat.swing_squash())
	var draw_y := bob
	if animation_state == "land_squash":
		# Keep the unscaled sole on the same line while the shell compresses.
		draw_y = (1.0-squash.y)*SOLE_Y*gravity_sign + ceiling_step*squash.y
	draw_set_transform(Vector2(0,draw_y),visual_angle+lean,squash)
	_draw_keycap(false,false,stride*motion,1.0 if not is_on_floor() else 0.0,horizontal_orientation)
	draw_set_transform(Vector2.ZERO)
	if flip_anim>0 and not _reduced_motion():
		var progress: float = 1.0-flip_anim/0.32
		draw_arc(Vector2.ZERO,26.0,progress*TAU,progress*TAU+PI*0.8,20,Color(0.98,0.78,0.36,(1.0-progress)*0.75),2.0)
	if recall_flash>0 and not _reduced_motion():
		var progress: float = 1.0-recall_flash/0.3
		var returning: Vector2 = (_recall_origin-position)*(1.0-progress)
		draw_circle(returning,8+progress*10,Color(0.8,0.62,1.0,(1.0-progress)*0.7))
		draw_arc(Vector2.ZERO,19+progress*23,0,TAU,36,Color(0.88,0.71,1,1.0-progress),2)
	if flip_ready and is_instance_valid(game) and game.can_use("gravity"):
		draw_circle(Vector2(-23,-23),3.1,Color("e7c279"))
	if flying:
		var exhaust := Vector2(0, 18.0 * gravity_sign)
		draw_arc(exhaust, 10.0, PI * 0.10, PI * 0.90, 16, Color("#9ed0d2"), 1.6)
		draw_arc(exhaust + Vector2(0, 4.0 * gravity_sign), 6.0, PI * 0.15, PI * 0.85, 12, Color("#f5ecd8"), 1.2)

func _draw_keycap(soul: bool, parked: bool, stride: float, airborne: float, horizontal_orientation := 1.0) -> void:
	var ink := Color("312336")
	var cream := Color("f5ecd8")
	var shade := Color("b89a72")
	var gold := Color("b98e43")
	if soul:
		ink=Color("4e3a75");cream=Color(0.86,0.75,1.0,0.88);shade=Color(0.62,0.47,0.85,0.80);gold=Color("eddfff")
	var bounce: float = absf(stride)
	var arm_l: float = -stride*5.0
	var arm_r: float = stride*5.0
	if airborne>0:
		arm_l=-7.0;arm_r=-7.0
	if parked:
		arm_l=2.0;arm_r=2.0
	if celebration_anim>0 and not parked:
		arm_l=-14.0;arm_r=-14.0
	# The amber tool pouch and brass clasp match the comic's courier.
	var pouch_swing := Vector2(stride*1.8,-absf(stride)*1.2) if not parked else Vector2.ZERO
	draw_colored_polygon(PackedVector2Array([Vector2(13,-7),Vector2(24,-5)+pouch_swing,Vector2(24,10)+pouch_swing,Vector2(16,12)]),ink)
	draw_colored_polygon(PackedVector2Array([Vector2(16,-4),Vector2(22,-3)+pouch_swing,Vector2(22,8)+pouch_swing,Vector2(17,9)]),Color("a8743d") if not soul else Color("b597da"))
	draw_rect(Rect2(Vector2(18,1)+pouch_swing,Vector2(4,3)),gold)
	_round_line(Vector2(-15,0),Vector2(-24,5+arm_l),ink,4.0)
	_round_line(Vector2(15,0),Vector2(24,5+arm_r),ink,4.0)
	draw_circle(Vector2(-24,5+arm_l),3.5,cream)
	draw_circle(Vector2(24,5+arm_r),3.5,cream)
	if not soul:
		var knee: float = 5.0 if airborne>0 else 0.0
		_round_line(Vector2(-9,10),Vector2(-10-stride*2.5,17-stride*3-knee),ink,4.0)
		_round_line(Vector2(9,10),Vector2(10+stride*2.5,17+stride*3-knee),ink,4.0)
		_oval(Vector2(-10-stride*2.5,18-stride*3-knee),6,3.5,gold)
		_oval(Vector2(10+stride*2.5,18+stride*3-knee),6,3.5,gold)
	else:
		for i in range(3):
			var x: float = float(i-1)*8
			draw_colored_polygon(PackedVector2Array([Vector2(x-4,9),Vector2(x+4,9),Vector2(x+sin(clock*5+i)*4,22+sin(clock*4+i)*2)]),Color(0.72,0.55,0.95,0.46))
	if not parked and not soul and hurt_anim > 0.0:
		var strike := hurt_anim/HURT_TIME
		cream = cream.lerp(Color("fff9ed"),strike*0.8)
		shade = shade.lerp(Color("af6f5c"),strike*0.7)
	KeycapShape.draw_body(self, ink, cream, shade)
	var blink: bool = parked or (not soul and (hurt_anim>0.0 or fmod(clock,3.6)>3.43))
	var pupil: float = facing*1.2*horizontal_orientation if not parked else 0.0
	if blink:
		draw_line(Vector2(-9,-1),Vector2(-4,-1),ink,1.8)
		draw_line(Vector2(4,-1),Vector2(9,-1),ink,1.8)
	else:
		_oval(Vector2(-6+pupil,-1),1.7,3.0 if airborne<=0 else 3.6,ink)
		_oval(Vector2(6+pupil,-1),1.7,3.0 if airborne<=0 else 3.6,ink)
	if airborne>0:
		_oval(Vector2(0,5),1.8,2.0,ink)
	else:
		draw_arc(Vector2(0,2),3.5,0.25,PI-0.25,10,ink,1.2)
	if not parked:
		draw_circle(Vector2(-10,3),2,Color(0.86,0.58,0.48,0.32))
		draw_circle(Vector2(10,3),2,Color(0.86,0.58,0.48,0.32))

func _oval(center: Vector2, rx: float, ry: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in range(16):
		var angle: float = TAU*float(i)/16.0
		points.append(center+Vector2(cos(angle)*rx,sin(angle)*ry))
	draw_colored_polygon(points,color)

func _round_line(a: Vector2, b: Vector2, color: Color, width: float) -> void:
	draw_line(a,b,color,width,true)
	draw_circle(a,width*0.5,color)
	draw_circle(b,width*0.5,color)
