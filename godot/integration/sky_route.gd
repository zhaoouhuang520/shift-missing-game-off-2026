extends Node2D

signal room_requested(destination: String)
signal feather_collected(id: String)
signal flight_awarded
signal shortcut_unlocked(id: String)
signal guard_broken(id: String)
signal sound_requested(cue: String)
signal station_unlocked(id: String)
signal tram_requested
signal bench_requested(room_id: String)
signal hud_notice(speaker: String, text: String, duration: float)

const SKY := preload("res://scenes/Sky1/sky1.tscn")
const Loc = preload("res://integration/loc.gd")
const TOWER_ART := preload("res://integration/sky_tower_art.gd")
const ROOM_ART := preload("res://integration/sky_room_art.gd")
const MAINTENANCE_ART := preload("res://campaign/hub_maintenance_art.gd")
const OVERLAY := preload("res://integration/sky_overlay.gd")
const COMBAT := preload("res://integration/combat.gd")
const TARGET := preload("res://integration/combat_target.gd")
const ROOM_IDS := ["K1", "K2", "K3", "K4", "K5"]
const ROOM_NAMES := {
	"K1":"键缝破云井", "K2":"盆栽藤蔓桥", "K3":"定时云风廊",
	"K4":"变墙风车塔", "K5":"黄昏云端王座",
}
const ROOM_AREAS := {
	"K1":Rect2(16, 368, 992, 1072), "K2":Rect2(16, -608, 672, 512),
	"K3":Rect2(-1152, 144, 768, 560), "K4":Rect2(2576, -688, 1184, 688),
	"K5":Rect2(4176, -384, 704, 464),
}
const SPAWNS := {
	"K1":Vector2(592, 1402), "K2":Vector2(350, -292), "K3":Vector2(-1038, 669),
	"K4":Vector2(2701, -452), "K5":Vector2(4481, -40),
}
const ARRIVALS := {
	"K2:S2":Vector2(594,-131), "K2:K3":Vector2(609,-292),
	"K3:K4":Vector2(-462,669), "K4:K5":Vector2(3307,-323), "K4:H0":Vector2(3230,-323)
}
const CLOUD_BENCH := Vector2(-508, 651)
const PUZZLE_NAMES := {"K1":"Puzzle5", "K2":"Puzzle1", "K3":"Puzzle2", "K4":"Puzzle3", "K5":"Puzzle4"}
const SKY_LINES := {
	"SKY-01":"“终于有人上来了。我把五缕魂羽留在了风道里，顺着风收齐，我在桌角绿植那边。”",
	"SKY-02":"牵引已松开。外头有风，收齐五缕魂羽。",
	"SKY-03":"“键盘角上居然长了这么大一盆绿萝。”",
	"SKY-04":"“谢了，刚才那只虫子一直在桥上转。”",
	"SKY-05":"“窗边风真凉快。难怪不想回角落蹲着。”",
	"SKY-06":"“以后要是能轮班，周末上来吹风，平时回去上班，挺好。”",
	"SKY-07":"“五缕齐了，白门亮了。印拿好，咱们飞回总机。”",
	"SKY-08":"“五印齐了，回站吧。”\n按住 W 或 ↑ 起飞（S / ↓ / C 下降），高空邮车站已开。",
}
const INTRO_LINES := {
	"K2":"本体挥斩清理藤桥报错虫。拉开灵魂墙，把身体停在绕过横梁的缺口旁。",
	"K3":"踩住风道感应器，用风道信标赶到上层。倒计时结束前，让魂影接住风里的魂羽。",
	"K4":"用 G 在塔内换面。三支拉杆交替移砖和切换墙体，给魂影留出缝隙。",
	"K5":"晚风把最后一缕魂羽留在云端座。出窍收下它，白色交接门就会亮起。",
}
const LAST_FEATHER_NOTES := {
	"K1": "还差一缕。键缝破云井上层，藤桥风门左上方。",
	"K2": "还差一缕。盆栽藤蔓桥右侧，横梁下方。",
	"K3": "还差一缕。定时云风廊上层，高处信标右上方。",
	"K4": "还差一缕。变墙风车塔上层右侧，窗后。",
	"K5": "还差一缕。黄昏云端王座平台上方，交接门左侧。",
}
const CAMERA_ZOOM := {"K2": 1.12, "K5": 1.16}

var options: Dictionary = {}
var room_id := "K1"
var origin := "H0"
var attack_tier := 0
var has_flight_seal := false
var feathers: Array[String] = []
var abilities: Dictionary = {}
var player: CharacterBody2D
var level: Node2D
var flow: FlowController
var puzzle: Node2D
var pickup: Collections
var overlay: CanvasLayer
var exit_port: Collections
var shared_hud := false

var _ports: Dictionary = {}
var _covers: Dictionary = {}
var _shortcuts: Dictionary = {}
var _broken: Dictionary = {}
var _markers: Array[Collections] = []
var _guardian_count := 0
var _ascent_done := false
var _checkpoint := Vector2.ZERO
var _covering_ticket := false
var _leaving := false
var _area: Rect2
var _saved_bench := ""
var _distance_art: Node2D


static func missing_feather_note(collected: Array) -> String:
	if collected.size() != ROOM_IDS.size() - 1:
		return ""
	for id in ROOM_IDS:
		if not collected.has(id):
			return LAST_FEATHER_NOTES[id]
	return ""


func configure(id: String, source: String, saved_feathers: Array, available: Dictionary, tier: int, has_seal: bool, settings: Dictionary, saved_bench := "", opened: Dictionary = {}, broken: Dictionary = {}) -> void:
	assert(id in ROOM_IDS)
	room_id = id
	origin = source
	for feather: Variant in saved_feathers:
		if feather in ROOM_IDS and not feathers.has(feather):
			feathers.append(str(feather))
	abilities = {
		"gravity": available.get("gravity", available.get("g", false)),
		"spirit": available.get("spirit", available.get("q", false)),
		"dimension": available.get("dimension", available.get("f", false)),
		"flight": has_seal,
	}
	attack_tier = clampi(tier, 0, 3)
	has_flight_seal = has_seal
	options = settings
	_saved_bench = saved_bench
	_shortcuts = opened.duplicate()
	_broken = broken


func _ready() -> void:
	_area = ROOM_AREAS[room_id]
	_checkpoint = ARRIVALS.get(room_id + ":" + origin, SPAWNS[room_id])
	if room_id == "K1" and feathers.has("K1") and origin in ["", "K2"]:
		_ascent_done = true
		_checkpoint = Vector2(557, 571)
	if room_id == "K3" and origin in ["", "bench"] and _saved_bench == "K3":
		_checkpoint = CLOUD_BENCH + Vector2(0, 10)
	level = SKY.instantiate()
	level.name = "Sky1"
	level.set("grant_test_abilities", false)
	level.set("integrated", true)
	level.set("abilities", abilities)
	level.set("attack_tier", attack_tier)
	level.set("options", options)
	player = level.get_node("MainCharacter")
	player.position = _checkpoint
	flow = level.get_node("Flow")
	puzzle = flow.get_node(PUZZLE_NAMES[room_id])
	flow.pickup_condition = _can_collect
	flow.exit_condition = func() -> bool: return room_id == "K5" and not player.get("ghost")
	_prepare_section()
	for item in flow.find_children("*", "Node2D", true, false):
		if item is Collections:
			item.managed_input = true
			if room_id == "K5" and item.collection_type == "exit":
				item.show_world_caption = false
			if room_id == "K2" and item in [_ports.west, puzzle.get_node("Lever")]:
				item.show_world_caption = false
			if item.collection_type not in ["soul", "plate", "sensor"]:
				_markers.append(item)
	add_child(level)
	var dusk := CanvasModulate.new()
	dusk.color = Color("f0d8dc")
	add_child(dusk)
	_install_background()
	_install_combat()
	level.connect("notice_requested", _show_player_notice)
	overlay = OVERLAY.new()
	overlay.shared_hud = shared_hud
	overlay.ticket_accepted.connect(_interact_nearest)
	overlay.call("configure", room_id, ROOM_NAMES[room_id], options, attack_tier)
	add_child(overlay)
	overlay.call("update_progress", feathers.size())
	if room_id == "K1":
		_show_note("飞行 Shift · 风铃", SKY_LINES["SKY-01"], 9.0)
	elif room_id == "K4" and origin == "H0" and feathers.has("K4"):
		_show_note(ROOM_NAMES[room_id], "风道已接通。沿平台朝右继续。", 4.0)
	else:
		_show_note(ROOM_NAMES[room_id], INTRO_LINES[room_id], 9.0)
	var camera: Camera2D = level.get_node("Camera2D")
	camera.position = _camera_center()
	camera.zoom = Vector2.ONE * float(CAMERA_ZOOM.get(room_id, 1.0))
	_place_distance_art(camera)
	camera.make_current()
	level.call("reset_to", _checkpoint, camera.position)
	if feathers.has(room_id):
		pickup.hide()
		pickup.interaction_enabled = false
		puzzle.set("_collected", true)
		if room_id == "K4":
			puzzle.restore_solved_route()
	flow.restore_progress(feathers.size())
	flow.item_collected.connect(_on_picked_up)
	flow.exit_unlocked.connect(_refresh_ports)
	flow.flow_completed.connect(_award_flight)
	_refresh_ports()


func _prepare_section() -> void:
	# Each room gets its original tile geometry and active puzzle, with the old
	# full-map teleports removed before their Area2Ds can register.
	_remove(level.get_node("ScreenController"))
	for child in flow.get_children():
		if child != puzzle and child.name != "Exit" and not (room_id == "K1" and child.name in ["Plate_Up", "ToNormal"]):
			if room_id == "K3" and child.name == "Teleport":
				continue
			_remove(child)
	var tiles: TileMapLayer = level.get_node("Env/TileMapLayer")
	for cell in tiles.get_used_cells():
		if not _area.grow(18.0).has_point(tiles.map_to_local(cell)):
			tiles.erase_cell(cell)
	_add_room_walls()

	exit_port = flow.get_node("Exit")
	exit_port.scale = Vector2.ONE
	exit_port.radius = 47.0
	exit_port.caption = "飞行交接门"
	exit_port.flight_exit = room_id == "K5"
	exit_port.interaction_enabled = false
	if room_id != "K5":
		exit_port.hide()
		exit_port.position = Vector2(-99999, -99999)

	match room_id:
		"K1": _prepare_ascent()
		"K2": _prepare_pots()
		"K3": _prepare_wind()
		"K4": _prepare_tower()
		"K5": _prepare_throne()


func _prepare_ascent() -> void:
	var plate: FlyToSky = flow.get_node("Plate_Up")
	plate.caption = "升空踏板 · Q"
	plate.activation_allowed = func() -> bool: return _guardian_count == 0 and attack_tier > 0
	plate.motion_reduced = func() -> bool: return bool(options.get("reduced_motion", false))
	plate.ascent_started.connect(func() -> void:
		sound_requested.emit("wind")
		_show_note("登云井广播", SKY_LINES["SKY-02"], 8.0)
	)
	plate.ascent_completed.connect(_complete_ascent)
	level.connect("respawning",func() -> void:
		if not _ascent_done:
			plate.reset_pre_ascent()
	)
	var reform: Area2D = flow.get_node("ToNormal")
	reform.position = Vector2(500, 563)
	var marker := reform.get_node("MeshInstance2D") as MeshInstance2D
	marker.hide()
	pickup = puzzle.get_node("soul5")
	puzzle.position = Vector2(399, 492)
	# The body has to take the ceiling route between the guardian and Plate_Up.
	_add_platform(Rect2(231, 1347, 112, 93), Color("#806654"))
	_add_port("up", "K2", Vector2(592, 568), "藤桥风门", "advance")
	var retreat := "H0" if origin == "H0" or has_flight_seal else "R2"
	_add_port("back", retreat, Vector2(701, 1394), "返回登云井口", "return")
	_add_port("down", retreat, Vector2(710, 661), "下行风道", "return")


func _complete_ascent() -> void:
	_ascent_done = true
	_checkpoint = Vector2(505, 568)
	level.set("checkpoint_position", _checkpoint)
	level.set("checkpoint_camera_position", Vector2(512, 670))


func _prepare_pots() -> void:
	pickup = puzzle.get_node("Soul")
	# Keep the feather art clear of the metal hatch, within reach of the pickup.
	pickup.feather_art_offset = Vector2(-38, -5)
	puzzle.get_node("Lever").caption = "藤桥玻璃拉杆"
	# Leave a body-width path around the lower beam for the tethered soul.
	puzzle.get_node("SoulWall2").scale.y = 0.7
	# Keep the portal markers on the body's side of the bridge.
	_add_port("west", "K1", Vector2(334, -292), "返回破云井", "return")
	_add_port("east", "K3", Vector2(622, -291), "通往云风廊", "advance")
	_add_port("drain", "S2", Vector2(594, -132), "盆底风闸", "shortcut")


func _prepare_wind() -> void:
	pickup = puzzle.get_node("Soul")
	puzzle.set("timed_only", true)
	puzzle.get_node("Lever").position = Vector2(-250, 639)
	puzzle.get_node("Lever").caption = "五秒风道拉杆"
	puzzle.get_node("Sensor").caption = "五秒计时接点"
	var ceiling: StaticBody2D = puzzle.get_node("Ceiling")
	ceiling.position = Vector2(-143, 562)
	ceiling.scale = Vector2(0.13, 0.52)
	var teleports := flow.get_node("Teleport")
	for child in teleports.get_children():
		if child.name != "Teleport2":
			_remove(child)
	var low: Collections = teleports.get_node("Teleport2/Anchor4")
	var high: Collections = teleports.get_node("Teleport2/Anchor3")
	_place_beacon(low, Vector2(-890, 651))
	_place_beacon(high, Vector2(-697, 471))
	_add_port("back", "K2", Vector2(-1092, 657), "返回盆栽桥", "return")
	_add_port("next", "K4", Vector2(-440, 652), "通往变墙塔", "advance")


func _prepare_tower() -> void:
	pickup = puzzle.get_node("soul")
	var first: Collections = puzzle.get_node("lever")
	first.caption = "甲 · 抬升轨砖"
	var second: Collections = puzzle.get_node("lever2")
	second.position = Vector2(333, 192)
	second.caption = "乙 · 顶轨切墙"
	second.interaction_guard = _check_tower_ceiling
	var third: Collections = puzzle.get_node("lever3")
	third.position = Vector2(429, 376)
	third.caption = "丙 · 移走风车配重"
	third.interacted.connect(func(_kind: String, _data: Dictionary) -> void:
		_show_note("风车塔检修铭牌", "配重已移位。到右侧检修位按 Q，沿铜轨右缘向上绕到窗后。", 6.0)
	)
	var block: SpecialBarriers = puzzle.get_node("Block")
	block.position = Vector2(373, 298)
	puzzle.block_move_offset = Vector2(0, -118)
	_add_tower_carriage(block, puzzle.block_move_offset)
	var axle: SpecialBarriers = puzzle.get_node("Block2")
	axle.position = Vector2(575, 282)
	axle.scale.x = 1.55
	puzzle.block2_move_offset = Vector2(-185, 0)
	_add_tower_carriage(axle, puzzle.block2_move_offset)
	var glass: Node2D = puzzle.get_node("GlassWall")
	glass.position = Vector2(638, 275)
	puzzle.get_node("plate").position = Vector2(616, 372)
	puzzle.get_node("plate").caption = "出窍检修位"
	var landing := Rect2(3040, -304, 387, 16)
	var masonry := _add_platform(landing, Color.TRANSPARENT)
	masonry.add_child(TOWER_ART.new(TOWER_ART.Surface.MASONRY, landing.size))
	_add_port("back", "K3", Vector2(2633, -461), "返回云风廊", "return")
	_add_port("next", "K5", Vector2(3332, -323), "通往云端座", "advance")
	_add_port("drop", "H0", Vector2(3230, -323), "回站风道内拉闸", "shortcut")


func _add_tower_carriage(body: SpecialBarriers, travel: Vector2) -> void:
	var footprint := body.size * body.scale.abs()
	var tracks := TOWER_ART.new(TOWER_ART.Surface.TRACK, footprint, travel)
	tracks.position = body.position
	puzzle.add_child(tracks)
	puzzle.move_child(tracks, body.get_index())

	# Keep hardware unstretched while the whole layer follows the original collision body.
	var carriage := TOWER_ART.new(TOWER_ART.Surface.CARRIAGE, footprint)
	carriage.scale = Vector2.ONE / body.scale
	body.self_modulate = Color(1.0, 1.0, 1.0, 0.0)
	body.add_child(carriage)


func _check_tower_ceiling(actor: Node2D) -> bool:
	if actor.get("ghost") or float(actor.get("gravity_sign")) >= 0.0:
		_show_note("顶轨切墙", "先用 G 倒挂在上方铜轨，再扳动乙拉杆。", 4.0)
		return false
	return true


func _prepare_throne() -> void:
	pickup = puzzle.get_node("soul4")
	pickup.feather_art_offset = Vector2(22, -29)
	exit_port.position = Vector2(4589, -42)
	_add_platform(Rect2(4458, -16, 156, 16), Color("#98726d"))
	_add_port("back", "K4", Vector2(4482, -42), "返回变墙塔", "return")
	_add_port("tram", "K5", Vector2(4525, -42), "高空黄铜邮车站", "tram")
	if origin == "tram" and has_flight_seal:
		_checkpoint = Vector2(4525, -41)
		player.position = _checkpoint


func _place_beacon(beacon: Collections, mark: Vector2) -> void:
	beacon.position = mark
	beacon.caption = "风道信标"
	beacon.camera_target_path = ^""


func _remove(node: Node) -> void:
	node.get_parent().remove_child(node)
	node.free()


func _add_room_walls() -> void:
	_add_platform(Rect2(_area.position - Vector2(16, 0), Vector2(16, _area.size.y)), Color.TRANSPARENT)
	_add_platform(Rect2(Vector2(_area.end.x, _area.position.y), Vector2(16, _area.size.y)), Color.TRANSPARENT)
	_add_platform(Rect2(_area.position - Vector2(16, 16), Vector2(_area.size.x + 32, 16)), Color.TRANSPARENT)
	_add_platform(Rect2(Vector2(_area.position.x - 16, _area.end.y), Vector2(_area.size.x + 32, 16)), Color.TRANSPARENT)


func _add_platform(rect: Rect2, tint: Color) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = rect.get_center()
	body.collision_layer = 1
	body.collision_mask = 0
	var hitbox := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	hitbox.shape = shape
	body.add_child(hitbox)
	if tint.a > 0.0:
		var banner := Polygon2D.new()
		var h := rect.size * 0.5
		banner.polygon = PackedVector2Array([Vector2(-h.x,-h.y), Vector2(h.x,-h.y), Vector2(h.x,h.y), Vector2(-h.x,h.y)])
		banner.color = tint
		body.add_child(banner)
	level.get_node("Env").add_child(body)
	return body


func _add_port(id: String, destination: String, mark: Vector2, caption: String, kind: String) -> void:
	var port := Collections.new()
	port.name = id.capitalize()
	port.collection_type = "exit"
	port.caption = caption
	port.radius = 43.0
	port.position = mark
	port.behind_characters = true
	port.add_to_group("sky_route_port")
	_ports[id] = port
	port.interacted.connect(_interact_port.bind(id, destination, kind))
	flow.add_child(port)
	if kind == "shortcut":
		port.self_modulate = Color(1.0,1.0,1.0,0.0)
		_add_cover(id,mark)


func _add_cover(id: String, mark: Vector2) -> void:
	var rail := StaticBody2D.new()
	rail.position = mark + Vector2(0,-48)
	rail.collision_mask = 0
	var shape := RectangleShape2D.new()
	shape.size = Vector2(60,51)
	var hitbox := CollisionShape2D.new()
	hitbox.shape = shape
	rail.add_child(hitbox)
	rail.draw.connect(func() -> void:
		MAINTENANCE_ART.draw_ceiling_hatch(rail,Rect2(-34,-26,68,53),_shortcuts.has(room_id),true)
	)
	flow.add_child(rail)
	_covers[id] = rail


func _install_combat() -> void:
	var combat := COMBAT.new()
	combat.call("configure", player, level, true)
	player.set("combat", combat)
	player.add_child(combat)
	if feathers.has(room_id) or _broken.has(room_id + "_guard"):
		return
	match room_id:
		"K1": _add_guard(Vector2(390, 1405), 55.0)
		"K2": _add_guard(Vector2(535, -293), 52.0)
		"K3": _add_guard(Vector2(-550, 459), 33.0, true)
		"K4": _add_guard(Vector2(2659, -451), 18.0)


func _add_guard(mark: Vector2, distance: float, airborne := false) -> void:
	var guard := TARGET.new()
	guard.name = "TestMonster"
	guard.position = mark
	guard.call("configure", "%s_guard" % room_id, "patrol", Vector2(44, 34), distance)
	if airborne:
		guard.set("patrol_axis", Vector2(0.98, 0.20))
	guard.connect("destroyed", _on_guard_defeated)
	guard.connect("player_hit", _on_guard_touched)
	level.add_child(guard)
	_guardian_count += 1


func _install_background() -> void:
	var backdrop: TextureRect = level.get_node("Env/Background/TextureRect")
	var tint := ShaderMaterial.new()
	var shade := Shader.new()
	shade.code = """shader_type canvas_item;
uniform float cloud_stage : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	vec3 source = texture(TEXTURE, UV).rgb;
	float value = dot(source, vec3(0.299, 0.587, 0.114));
	vec3 plum = vec3(0.20, 0.18, 0.27);
	vec3 upper_cloud = mix(vec3(0.58, 0.38, 0.43), vec3(0.43, 0.38, 0.55), cloud_stage);
	vec3 lit_air = mix(vec3(0.74, 0.53, 0.39), vec3(0.66, 0.47, 0.42), cloud_stage);
	vec3 dusk = mix(upper_cloud, lit_air, UV.y);
	vec3 cloud = mix(plum, dusk, smoothstep(0.13, 0.95, value));
	COLOR = vec4(cloud, 1.0);
}"""
	tint.shader = shade
	tint.set_shader_parameter("cloud_stage", float(ROOM_IDS.find(room_id)) / 4.0)
	backdrop.material = tint
	level.get_node("Env/TileMapLayer").material = ROOM_ART.platform_surface(room_id)
	_distance_art = ROOM_ART.new(room_id, _area.size, true)
	_distance_art.name = "DistantScenery"
	add_child(_distance_art)
	var architecture := ROOM_ART.new(room_id, _area.size, false)
	architecture.name = "RoomScenery"
	architecture.position = _area.position
	add_child(architecture)


func _place_distance_art(camera: Camera2D) -> void:
	var drift := Vector2.ZERO
	if not bool(options.get("reduced_motion", false)):
		drift = (camera.position - _area.get_center()) * Vector2(0.18, 0.30)
	_distance_art.position = _area.position + drift


func _process(delta: float) -> void:
	if _leaving or not is_instance_valid(player):
		return
	if Input.is_action_just_pressed("interact"):
		_interact_nearest()
		if _leaving:
			return
	var camera: Camera2D = level.get_node("Camera2D")
	var target := _camera_center()
	if bool(options.get("reduced_motion", false)):
		camera.position = target
	else:
		camera.position = camera.position.lerp(target, 1.0 - exp(-13.0 * delta))
	if not _area.grow(22.0).has_point(player.position):
		level.call("reset_to", _checkpoint, target)
	_place_distance_art(camera)
	_touch_cloud_checkpoint()
	_update_status()

func _touch_cloud_checkpoint() -> void:
	if room_id != "K3" or player.get("ghost") or not player.is_on_floor():
		return
	var position := CLOUD_BENCH + Vector2(0, 10)
	if _checkpoint == position or player.position.distance_to(CLOUD_BENCH) > 43.0:
		return
	_checkpoint = position
	level.set("checkpoint_position", _checkpoint)
	level.set("checkpoint_camera_position", _camera_center())
	bench_requested.emit(room_id)


func _camera_center() -> Vector2:
	if room_id == "K1":
		return Vector2(512, clampf(player.position.y, 670.0, 1220.0))
	if room_id == "K3":
		return Vector2(-768, 504)
	if room_id == "K5":
		return Vector2(4528, -150)
	return _area.get_center()


func _can_collect(item: Collections) -> bool:
	if item != pickup or feathers.has(room_id) or _guardian_count != 0 or not player.get("ghost"):
		return false
	if room_id == "K2":
		return puzzle.get_node("SoulWall1").get("barrier_type") == "glass"
	if room_id == "K4":
		return int(puzzle.get("_lever_count")) % 2 == 1 and int(puzzle.get("_lever3_count")) % 2 == 1 and puzzle.get_node("Barrier").get("barrier_type") == "glass"
	return room_id != "K1" or _ascent_done


func _on_picked_up(_item: Collections, _collected: int, _required: int) -> void:
	feathers.append(room_id)
	overlay.call("update_progress", feathers.size())
	var dialogue_id := "SKY-%02d" % (3 + ROOM_IDS.find(room_id))
	var line: String = SKY_LINES[dialogue_id]
	if room_id == "K2":
		line += "\n要开盆底风闸，先按 Q 回身，复位拉杆，从桥左侧下到盆底。"
	var speaker := "飞行 Shift（压轴王）" if room_id == "K5" else "乘风魂羽 · %d / 5" % feathers.size()
	_show_note(speaker, line, 8.5)
	feather_collected.emit(room_id)
	_refresh_ports()


func _refresh_ports() -> void:
	if not is_instance_valid(overlay):
		return
	for id: String in _ports:
		var port: Collections = _ports[id]
		if _covers.has(id):
			var opened := bool(_shortcuts.get(room_id,false))
			var cover: StaticBody2D = _covers[id]
			cover.set_deferred("collision_layer",0 if opened else 1)
			cover.queue_redraw()
			port.caption = ("盆底风闸" if id == "drain" else "回站风闸") + (" · 已接通" if opened else " · 内拉闸")
		port.queue_redraw()
	exit_port.caption = "飞行交接门 · E" if flow.is_exit_unlocked() else "五羽齐备后开启"
	exit_port.queue_redraw()


func _on_guard_defeated(id: String) -> void:
	_guardian_count = maxi(_guardian_count - 1, 0)
	guard_broken.emit(id)
	_show_note("故障清除", "升空踏板已通电。按 G 沿顶轨绕过铜梁，落到左边踏板上按 Q。" if room_id == "K1" else "故障虫已停机。可以用灵魂穿过机关领取魂羽了。", 5.0)
	_refresh_ports()


func _on_guard_touched(_actor: CharacterBody2D) -> void:
	level.call("reset_to", _checkpoint, _camera_center())
	_show_note("保险跳闸", "已回到安全工位。已收下的魂羽保留。", 3.5)


func _interact_port(_collection_type: String, _data: Dictionary, _id: String, destination: String, kind: String) -> void:
	if _covering_ticket or _leaving:
		return
	if player.get("ghost"):
		_show_note("请先回身", "按 Q 回到身体，再操作风闸。", 3.0)
		return
	if kind == "advance" or kind == "shortcut":
		if not feathers.has(room_id):
			_show_note("风闸关闭", "先接住本段的乘风魂羽，再打开这道风闸。", 3.5)
			return
		if kind == "shortcut":
			if not player.is_on_floor():
				_show_note("内侧风闸", "站稳之后再拉闸。", 3.0)
				return
			if not _shortcuts.has(room_id):
				_shortcuts[room_id] = true
				shortcut_unlocked.emit(room_id)
	if kind == "tram":
		if has_flight_seal:
			tram_requested.emit()
		else:
			_show_note("高空黄铜邮车站", "飞行王印签发后，邮车才会起航。", 3.0)
		return
	_deliver_room(destination)


func _deliver_room(destination: String) -> void:
	if _leaving:
		return
	_leaving = true
	room_requested.emit(destination)
	_rearm_request.call_deferred()


func _rearm_request() -> void:
	_leaving = false


func _award_flight() -> void:
	if room_id != "K5" or not ROOM_IDS.all(func(id: String) -> bool: return feathers.has(id)):
		return
	if not has_flight_seal:
		has_flight_seal = true
		abilities["flight"] = true
		flight_awarded.emit()
		station_unlocked.emit(room_id)
	_covering_ticket = true
	overlay.call("show_ticket", SKY_LINES["SKY-08"])
	player.set_physics_process(false)


func _interact_nearest() -> void:
	if _covering_ticket:
		_deliver_room("H0")
		return
	var marker := _nearest_marker()
	if marker == null:
		return
	if marker == exit_port and not flow.is_exit_unlocked():
		var last_feather := missing_feather_note(feathers)
		if last_feather.is_empty():
			_show_note("飞行交接门", "还缺 %d 缕乘风魂羽。" % (5 - feathers.size()), 3.5)
		else:
			_show_note("飞行交接门", last_feather, 5.0)
	elif marker == exit_port and player.get("ghost"):
		_show_note("飞行交接门", "按 Q 回到身体，签下最后一枚王印。", 3.5)
	else:
		marker.try_interact(player)


func _nearest_marker() -> Collections:
	var nearest: Collections
	var distance := INF
	for node in _markers:
		if not node.visible:
			continue
		var d := player.global_position.distance_to(node.global_position)
		if d <= node.radius and d < distance:
			distance = d
			nearest = node
	return nearest


func _show_player_notice(text: String) -> void:
	_show_note(ROOM_NAMES[room_id], text, 3.3)


func _show_note(speaker: String, line: String, duration: float) -> void:
	if is_instance_valid(overlay):
		overlay.call("show_note", speaker, line, duration)
	if shared_hud:
		hud_notice.emit(speaker, line, duration)

func refresh_language() -> void:
	if is_instance_valid(level):
		for node in level.find_children("*", "Node2D", true, false):
			if node is Collections or node is SpecialBarriers:
				node.queue_redraw()
	if is_instance_valid(overlay):
		overlay.refresh_language()
		_update_status()

func hud_state() -> Dictionary:
	if not is_instance_valid(player):
		return {}
	var ghost := bool(player.get("ghost"))
	var action := ""
	var point := Vector2.INF
	var marker := _nearest_marker()
	if ghost:
		if player.recall_enabled:
			action = Loc.t("Q 回到原身体")
		elif room_id == "K1":
			action = Loc.t("WASD 驾驭风向")
	elif marker != null:
		action = "E " + Loc.t(marker.caption.trim_suffix(" · E"))
		if room_id == "K5" and marker == exit_port:
			action = Loc.t("E 签发飞行王印") if flow.is_exit_unlocked() else Loc.t("还缺 %d 缕魂羽") % (5 - feathers.size())
		# The three K5 fixtures share a workbench. Lift the focused card clear of the feather.
		var anchor := Vector2(0.0, -54.0) if room_id == "K5" else Vector2.ZERO
		point = marker.get_global_transform_with_canvas() * anchor
	var timer: float = puzzle.get("_sensor_time_left") if room_id == "K3" else 0.0
	return {
		"gravity":player.gravity_sign, "ghost":ghost, "ticket":_covering_ticket, "can_recall":player.recall_enabled,
		"feathers":feathers.size(), "action":action, "point":point, "timer":timer,
		"time_limit":player.ghost_time_limit, "time_left":maxf(0.0,player.ghost_time_limit-player.ghost_age),
		"distance_ratio":player.position.distance_to(player.shell)/maxf(1.0,player.ghost_distance_limit),
		"unlimited_time":player.ghost_unlimited_time or options.get("unlimited_spirit",false),
		"unlimited_distance":player.ghost_unlimited_distance,
	}

func route_hint() -> String:
	return _route_hint()

func focus_handoff() -> void:
	if _covering_ticket and is_instance_valid(overlay):
		overlay.focus_handoff()

func _update_status() -> void:
	if _covering_ticket:
		return
	var hint := ""
	var ceiling_time: float = puzzle.get("_sensor_time_left") if room_id == "K3" else 0.0
	if ceiling_time > 0.0:
		hint = Loc.t("风道通电 · %.1f 秒") % ceiling_time
	var marker := _nearest_marker()
	if marker != null:
		var action := Loc.t("Q · 回身后操作") if player.get("ghost") and player.get("recall_enabled") else "E · " + Loc.t(marker.caption.trim_suffix(" · E"))
		hint = action if hint.is_empty() else hint + "    " + action
	if room_id == "K5" and marker != null and marker == exit_port:
		hint = Loc.t("E · 签发飞行王印") if flow.is_exit_unlocked() else Loc.t("还缺 %d 缕魂羽") % (5 - feathers.size())
	if hint.is_empty():
		hint = _route_hint()
	overlay.call("set_hint", hint)


func _route_hint() -> String:
	if _guardian_count > 0:
		return Loc.t("Shift / 左键 / J · 清除守卫，给机关通电")
	if room_id == "K1" and not _ascent_done:
		return Loc.t("G · 绕过铜梁，在左侧踏板按 Q")
	if feathers.has(room_id):
		if player.get("ghost") and player.get("recall_enabled"):
			return Loc.t("Q · 回到身体，再前往下一工位")
		return Loc.t("寻找通往下一工位的黄铜门")
	match room_id:
		"K2":
			return Loc.t("E 切换藤桥玻璃，再按 Q 让灵魂穿过")
		"K3":
			return Loc.t("取得信标后，E 启动上层五秒拉杆")
		"K4":
			return Loc.t("从两侧操作拉杆，把魂墙换成玻璃")
		"K5":
			return Loc.t("Q · 领取末枚魂羽，然后回到交接台")
	return Loc.t("沿风道寻找乘风魂羽")

