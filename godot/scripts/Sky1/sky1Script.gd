extends Node2D

## Host for scenes/Sky1/sky1.tscn.
##
## Map geometry, background, MainCharacter and TestMonster instances are now
## authored in the scene. This script only supplies the small facade expected
## by campaign/player_2d.gd, registers the shared input actions, and wires
## monsters placed in the map to a simple respawn.
##
## The upward movement is deliberately not here; attach TestRise.gd to an
## Area2D in the map instead.

const PLAYER_GROUP := "player"
const MONSTER_GROUP := "test_monster"
const BARRIER_GROUP := "special_barriers"

@export var grant_test_abilities := false
var integrated := false
var attack_tier := 0

var game: Node
var options: Dictionary = {
	"unlimited_spirit": false,
	"reduced_motion": false,
	"muted": false,
}
var abilities: Dictionary = {}
var player: CharacterBody2D
var camera: Camera2D
var screen_controller: ScreenController
var puzzle3: Sky1_Puzzle3Controller
var spawn_position := Vector2.ZERO
var spawn_camera_position := Vector2.ZERO
## Last touched CheckPoint position. Until one is touched, respawn uses
## spawn_position.
var checkpoint_position := Vector2.ZERO
## Camera position taken from the checkpoint's camera_target_path.
var checkpoint_camera_position := Vector2.ZERO
var has_checkpoint := false
var has_checkpoint_camera := false
signal notice_requested(text: String)
signal respawning

func _enter_tree() -> void:
	# MainCharacter is a child scene, so its _ready() runs before this node's.
	# campaign/player_2d.gd reads get_parent().game there.
	game = self

func _ready() -> void:
	_bind_actions()
	if grant_test_abilities:
		abilities = {"gravity": true, "spirit": true, "dimension": true}
	player = get_node_or_null("MainCharacter") as CharacterBody2D
	if is_instance_valid(player):
		player.add_to_group(PLAYER_GROUP)
		spawn_position = player.position
		checkpoint_position = spawn_position
	camera = get_viewport().get_camera_2d()
	if camera == null:
		camera = get_node_or_null("Camera2D") as Camera2D
	if is_instance_valid(camera):
		spawn_camera_position = camera.global_position
	screen_controller = get_node_or_null("ScreenController") as ScreenController
	puzzle3 = get_node_or_null("Flow/Puzzle3") as Sky1_Puzzle3Controller
	_wire_damage_sources()

func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("restart"):
		_respawn_player()
	if not integrated:
		_check_checkpoint_contact()

func _check_checkpoint_contact() -> void:
	if not is_instance_valid(player):
		return
	for node in get_tree().get_nodes_in_group("collections"):
		if not node is Collections:
			continue
		var checkpoint := node as Collections
		if checkpoint.collection_type != "checkpoint":
			continue
		if not checkpoint.is_player_in_range(player):
			continue
		var position := checkpoint.global_position
		if not has_checkpoint or checkpoint_position != position:
			checkpoint_position = position
			has_checkpoint = true
			# The checkpoint can point at a CameraPoint/Marker2D through its
			# inherited camera_target_path field. Store that world position for
			# the matching respawn.
			var camera_position: Variant = _checkpoint_camera_position(checkpoint)
			if camera_position is Vector2:
				checkpoint_camera_position = camera_position
				has_checkpoint_camera = true
			print("[sky1] checkpoint -> ", checkpoint_position,
				" camera -> ", checkpoint_camera_position)

func _checkpoint_camera_position(checkpoint: Collections) -> Variant:
	if not checkpoint.camera_target_path.is_empty():
		var marker := checkpoint.get_node_or_null(checkpoint.camera_target_path) as Node2D
		if marker != null:
			return marker.global_position
	# If no explicit CameraPoint is configured, remember the camera position
	# where the checkpoint was touched.
	if is_instance_valid(camera):
		return camera.global_position
	return null

func _bind_actions() -> void:
	_bind("left", [KEY_A, KEY_LEFT])
	_bind("right", [KEY_D, KEY_RIGHT])
	_bind("depth_up", [KEY_W, KEY_UP])
	_bind("depth_down", [KEY_S, KEY_DOWN])
	_bind("jump", [KEY_SPACE])
	_bind("descend", [KEY_C])
	_bind("flip", [KEY_G])
	_bind("spirit", [KEY_Q])
	_bind("dimension", [KEY_F])
	_bind("interact", [KEY_E])
	_bind("restart", [KEY_R])
	_bind("pause_game", [KEY_ESCAPE])
	if not integrated:
		_bind("mute_game", [KEY_M])

func _bind(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key
		if not InputMap.action_has_event(action, event):
			InputMap.action_add_event(action, event)

func _wire_damage_sources() -> void:
	for group_name in [MONSTER_GROUP, BARRIER_GROUP]:
		for node in get_tree().get_nodes_in_group(group_name):
			if not node.has_signal("player_hit"):
				continue
			var callback := Callable(self, "_on_damage_source_hit")
			if not node.is_connected("player_hit", callback):
				node.connect("player_hit", callback)

func _on_damage_source_hit() -> void:
	print("[sky1] damage · respawn")
	if integrated:
		# A one-way scripted ascent can only be recovered by the room adapter.
		notice_requested.emit("保险丝跳闸 · 已送回暖灯工位。")
	_respawn_player()

func _respawn_player() -> void:
	if not is_instance_valid(player):
		return
	respawning.emit()
	_reset_rise_areas()
	_reset_uncollected_puzzle3()
	var was_ghost: bool = player.get("ghost") == true
	if was_ghost and player.has_method("recall"):
		player.recall()
	player.position = checkpoint_position if has_checkpoint else spawn_position
	player.velocity = Vector2.ZERO
	player.set("gravity_sign", 1.0)
	player.up_direction = Vector2.UP
	player.set("flip_ready", true)
	player.set("support_frames", 0)
	if integrated:
		player.set("ghost_unlimited_time", false)
		player.set("ghost_unlimited_distance", false)
		player.set("recall_enabled", true)
	elif was_ghost and player.has_method("enter_ghost_state"):
		player.enter_ghost_state()
	_reset_camera()
	# The camera has jumped to a checkpoint; clear stale boundary arm/direction
	# state so the next screen edge uses the correct offset.
	if is_instance_valid(screen_controller):
		screen_controller.reset_controller()

func _reset_rise_areas() -> void:
	for node in get_tree().get_nodes_in_group("rise_areas"):
		if node.has_method("reset_rise"):
			node.reset_rise()

func _reset_uncollected_puzzle3() -> void:
	# If Puzzle3's soul has not been picked up yet, respawn should also restore
	# its levers, barriers and block positions to the initial state.
	if is_instance_valid(puzzle3) and not puzzle3.is_soul_collected():
		puzzle3.reset_puzzle()

func _reset_camera() -> void:
	if not is_instance_valid(camera):
		camera = get_viewport().get_camera_2d()
	if not is_instance_valid(camera):
		return
	var target := checkpoint_camera_position if has_checkpoint_camera else spawn_camera_position
	camera.global_position = target
	camera.reset_smoothing()

# Minimal facade used by campaign/player_2d.gd.

func can_use(id: String) -> bool:
	return bool(abilities.get(id, false))

func notice(text: String) -> void:
	if integrated:
		notice_requested.emit(text)
	else:
		print("[sky1] ", text)

func reset_to(position_value: Vector2, camera_value: Vector2) -> void:
	player.exit_ghost_state()
	player.set("ghost_unlimited_time", false)
	player.set("ghost_unlimited_distance", false)
	player.set("recall_enabled", true)
	checkpoint_position = position_value
	checkpoint_camera_position = camera_value
	has_checkpoint = true
	has_checkpoint_camera = true
	_respawn_player()

func grant_ability(id: String) -> void:
	if id in ["gravity", "spirit", "dimension"]:
		abilities[id] = true
