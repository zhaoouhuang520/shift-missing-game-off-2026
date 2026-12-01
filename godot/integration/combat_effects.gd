extends Node2D

const BRASS := Color("#e5be83")
const CREAM := Color("#f5ecd8")
const ROSE := Color("#e086c8")
const RED := Color("#eb5a64")
const SAMPLE_RATE := 22050

var combat: Node
var swings: Array[Dictionary] = []
var sparks: Array[Dictionary] = []
var streaks: Array[Dictionary] = []
var _voices := {}
var _shake_camera: Camera2D
var _shake_applied := Vector2.ZERO
var _shake_direction := Vector2.ZERO
var _shake_time := 0.0
var _shake_duration := 0.0
var _shake_amount := 0.0
var _hurt_time := 0.0
var _vignette: ColorRect

func _ready() -> void:
	z_index = 12

func swing(origin: Vector2, direction: Vector2, reach: Vector2, tier: int, heavy: bool, combo: int) -> void:
	swings.append({"origin": origin, "direction": direction, "reach": reach, "tier": tier, "heavy": heavy, "combo": combo, "age": 0.0})
	_sound("swing")

func launch_streak(origin: Vector2, direction: Vector2) -> void:
	streaks.append({"origin": origin, "direction": direction, "age": 0.0})

func impact(origin: Vector2, direction: Vector2, major: bool, crystal: bool) -> void:
	_spark_burst(origin, direction, 14 if major else 6, major, RED if crystal else CREAM)
	_sound("break" if major else "hit")
	_shake(direction, 6.0 if major else 2.5, 0.14 if major else 0.08)

func hurt(origin: Vector2, direction: Vector2) -> void:
	_spark_burst(origin, direction, 8, false, RED)
	_sound("hit")
	_shake(direction, 8.0, 0.18)
	if combat.reduced_motion():
		return
	_make_vignette()
	_hurt_time = 0.22

func _spark_burst(origin: Vector2, direction: Vector2, count: int, heavy: bool, accent: Color) -> void:
	for index in count:
		var theta := randf_range(-1.8, 1.8)
		var speed := randf_range(70.0, 240.0) if heavy else randf_range(95.0, 170.0)
		var velocity := direction.rotated(theta) * speed
		var fall := 1.0 if combat.actor.get("gravity_sign") != -1.0 else -1.0
		if heavy:
			velocity.y -= randf_range(65.0, 165.0) * fall
		sparks.append({
			"position": origin, "velocity": velocity, "age": 0.0,
			"life": 0.5 if heavy else 0.26, "size": randf_range(2.0, 5.0) if heavy else 2.2,
			"color": accent if index % 3 == 0 else BRASS, "heavy": heavy,
			"floor": origin.y + 24.0 * fall, "fall": fall, "bounced": false,
		})

func _process(delta: float) -> void:
	if combat.reduced_motion():
		_shake_time = 0.0
		_hurt_time = 0.0
	_update_shake(delta)
	if is_instance_valid(_vignette):
		_hurt_time = maxf(0.0, _hurt_time - delta)
		_vignette.visible = _hurt_time > 0.0
		(_vignette.material as ShaderMaterial).set_shader_parameter("strength", _hurt_time / 0.22)
	for index in range(swings.size() - 1, -1, -1):
		swings[index].age += delta
		if swings[index].age >= 0.14:
			swings.remove_at(index)
	for index in range(streaks.size() - 1, -1, -1):
		streaks[index].age += delta
		if streaks[index].age >= 0.23:
			streaks.remove_at(index)
	for index in range(sparks.size() - 1, -1, -1):
		var spark := sparks[index]
		spark.age += delta
		if spark.age >= spark.life:
			sparks.remove_at(index)
			continue
		spark.velocity *= exp(-3.6 * delta)
		if spark.heavy:
			spark.velocity.y += spark.fall * 550.0 * delta
		spark.position += spark.velocity * delta
		if spark.heavy and (spark.position.y - spark.floor) * spark.fall > 0.0:
			spark.position.y = spark.floor
			spark.velocity.y = -spark.velocity.y * 0.38 if not spark.bounced else 0.0
			spark.bounced = true
	if not swings.is_empty() or not sparks.is_empty() or not streaks.is_empty() or _visible_last_frame:
		queue_redraw()
	_visible_last_frame = not swings.is_empty() or not sparks.is_empty() or not streaks.is_empty()

var _visible_last_frame := false

func _draw() -> void:
	for arc in swings:
		_draw_swing(arc)
	for streak in streaks:
		var age: float = streak.age / 0.23
		var direction: Vector2 = streak.direction
		var head := to_local(streak.origin + direction * age * 260.0)
		var tail := head - direction * lerpf(30.0, 80.0, age)
		draw_line(tail, head, Color(ROSE, (1.0 - age) * 0.7), 11.0, true)
		draw_line(tail, head, Color(BRASS, 1.0 - age), 5.0, true)
		draw_line(tail.lerp(head, 0.4), head, Color(CREAM, 1.0 - age), 2.2, true)
	for spark in sparks:
		var origin := to_local(spark.position)
		var alpha: float = 1.0 - spark.age / spark.life
		var size: float = spark.size
		var color := Color(spark.color, alpha)
		if spark.heavy:
			draw_colored_polygon(PackedVector2Array([
				origin + Vector2(-size, -size * 0.5), origin + Vector2(size * 0.7, -size),
				origin + Vector2(size, size * 0.8), origin + Vector2(-size * 0.65, size)
			]), color)
		else:
			draw_line(origin, origin - Vector2(spark.velocity).normalized() * 8.0, color, size, true)

func _draw_swing(arc: Dictionary) -> void:
	var points := PackedVector2Array()
	var origin := to_local(arc.origin)
	var progress: float = arc.age / 0.14
	var direction: Vector2 = arc.direction
	var reach: Vector2 = arc.reach
	var flourish := 0.0 if combat.reduced_motion() else 0.24 * progress
	var arc_tilt := (float(arc.combo) - 1.0) * 0.095
	for index in 23:
		var angle := lerpf(-1.28, 1.28, index / 22.0) + flourish + arc_tilt
		points.append(origin + Vector2(reach.x * 0.90 * cos(angle) * direction.x, reach.y * 0.57 * sin(angle)))
	var alpha := 1.0 - progress
	if arc.tier == 3:
		draw_polyline(points, Color(ROSE, alpha * 0.48), 19.0, true)
	elif arc.heavy:
		draw_polyline(points, Color(BRASS, alpha * 0.28), 21.0, true)
	draw_polyline(points, Color(BRASS, alpha * 0.8), 10.0, true)
	draw_polyline(points, Color(CREAM, alpha), 3.0, true)

func _shake(direction: Vector2, amount: float, seconds: float) -> void:
	if combat.reduced_motion() or not is_inside_tree():
		return
	_clear_shake()
	_shake_camera = get_viewport().get_camera_2d()
	_shake_direction = direction.normalized() if direction.length_squared() > 0.01 else Vector2.RIGHT
	_shake_amount = amount
	_shake_duration = seconds
	_shake_time = seconds
	_update_shake(0.0)

func _update_shake(delta: float) -> void:
	_clear_shake()
	_shake_time = maxf(0.0, _shake_time - delta)
	if _shake_time <= 0.0 or not is_instance_valid(_shake_camera):
		return
	var phase := 1.0 - _shake_time / _shake_duration
	_shake_applied = _shake_direction * _shake_amount * cos(phase * TAU * 2.4) * (1.0 - phase)
	_shake_camera.offset += _shake_applied

func _clear_shake() -> void:
	if is_instance_valid(_shake_camera):
		_shake_camera.offset -= _shake_applied
	_shake_applied = Vector2.ZERO

func _exit_tree() -> void:
	_clear_shake()

func _make_vignette() -> void:
	if is_instance_valid(_vignette):
		return
	var overlay := CanvasLayer.new()
	overlay.layer = 16
	add_child(overlay)
	_vignette = ColorRect.new()
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(_vignette)
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shader := Shader.new()
	shader.code = "shader_type canvas_item; uniform float strength = 0.0; void fragment(){ vec2 edge = abs(UV - vec2(0.5)) * 2.0; float rim = smoothstep(0.55,1.0,max(edge.x,edge.y)); COLOR = vec4(0.92,0.35,0.39,rim * strength * 0.47); }"
	var shader_material := ShaderMaterial.new()
	shader_material.shader = shader
	_vignette.material = shader_material

func _sound(kind: String) -> void:
	if combat.muted() or DisplayServer.get_name() == "headless":
		return
	var voice: AudioStreamPlayer = _voices.get(kind)
	if voice == null:
		voice = AudioStreamPlayer.new()
		voice.bus = &"ShiftEffects"
		voice.max_polyphony = 2
		voice.volume_db = -5.0
		voice.stream = _build_sample(kind)
		_voices[kind] = voice
		add_child(voice)
	voice.pitch_scale = randf_range(0.94,1.06)
	voice.play()

func _build_sample(kind: String) -> AudioStreamWAV:
	var duration := 0.090 if kind == "swing" else 0.060 if kind == "hit" else 0.195
	var length := int(duration * SAMPLE_RATE)
	var pcm := PackedByteArray()
	pcm.resize(length * 2)
	var phase := 0.0
	for sample in length:
		var t := float(sample) / SAMPLE_RATE
		var u := t / duration
		var noise := randf_range(-1.0, 1.0)
		var sound := 0.0
		match kind:
			"swing":
				phase += TAU * lerpf(520.0, 260.0, u) / SAMPLE_RATE
				var click := maxf(0.0, 1.0 - t / 0.018)
				sound = 0.38 * noise * click * click + 0.18 * (2.0 / PI) * asin(sin(phase)) * exp(-35.0 * t)
			"hit":
				phase += TAU * lerpf(130.0, 75.0, u) / SAMPLE_RATE
				var knock := maxf(0.0, 1.0 - t / 0.040)
				sound = 0.54 * sin(phase) * knock + (0.22 * noise + 0.12 * sin(TAU * 1480.0 * t)) * exp(-160.0 * t)
			_:
				var glass := noise * sin(TAU * 3100.0 * t) * exp(-38.0 * t)
				sound = glass * 0.35 + sin(TAU * 880.0 * t) * exp(-21.0 * t) * 0.28 + sin(TAU * 90.0 * t) * exp(-31.0 * t) * 0.48
		var envelope := minf(1.0, t / 0.0015) * minf(1.0, (duration - t) / 0.009)
		pcm.encode_s16(sample * 2, int(clampf(sound * envelope, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.mix_rate = SAMPLE_RATE
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.data = pcm
	return wav
