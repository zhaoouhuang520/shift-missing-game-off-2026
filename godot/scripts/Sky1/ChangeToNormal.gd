class_name ChangeToNormal
extends Area2D

## Place on the ToNormal Area2D. When the ghost player enters, switch it back
## to the ordinary grounded body state at its current position.

@export var player_group := "player"
@export_flags_2d_physics var player_mask := 2
@export var ground_gravity := 1.0

func _ready() -> void:
	monitoring = true
	collision_mask |= int(player_mask)
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node) -> void:
	if not body is CharacterBody2D or not body.is_in_group(player_group):
		return
	_change_to_normal(body)

func _change_to_normal(body: CharacterBody2D) -> void:
	if body.has_method("exit_ghost_state"):
		body.exit_ghost_state()
		_reset_soul_limits(body)
		print("[sky1] ToNormal · player switched to ground")
		return
	var current := body.position
	if body.get("ghost") == true and body.has_method("recall"):
		body.recall()
		body.position = current
	body.set("ghost", false)
	body.set("collision_mask", 5)
	body.set("motion_mode", CharacterBody2D.MOTION_MODE_GROUNDED)
	body.set("gravity_sign", ground_gravity)
	body.set("up_direction", Vector2(0, -ground_gravity))
	body.set("velocity", Vector2.ZERO)
	body.set("ghost_age", 0.0)
	body.set("shell", current)
	body.set("flip_ready", true)
	body.set("support_frames", 0)
	body.set("coyote", 0.0)
	body.set("jump_buffer", 0.0)
	_reset_soul_limits(body)
	var proxy: Variant = body.get("shell_proxy")
	if proxy is Node and is_instance_valid(proxy):
		proxy.queue_free()
	body.set("shell_proxy", null)
	body.queue_redraw()
	print("[sky1] ToNormal · player switched to ground")

## Clear FlyToSky's one-way soul overrides when the player reaches ToNormal.
func _reset_soul_limits(body: CharacterBody2D) -> void:
	body.set("ghost_unlimited_distance", false)
	body.set("ghost_unlimited_time", false)
	body.set("recall_enabled", true)
