extends Node3D

const Player = preload("res://campaign/player_3d.gd")
const Rules = preload("res://campaign/rules.gd")
const CabinetRearArt = preload("res://campaign/cabinet_rear_art.gd")
const WorldLocale = preload("res://integration/loc.gd")
const INK := Color("302838")
const WOOD := Color("493a31")
const GOLD := Color("a08356")
const EDGE := Color("705b40")
const CREAM := Color("f4e5c7")
const PURPLE := Color("b298df")
const GREEN := Color("8ed0ae")
const RED := Color("dc7f75")

var game: Node
var layout: Dictionary = {}
var mode_name := "3D"
var player: CharacterBody3D
var held_flags: Dictionary = {}
var door_nodes: Array = []
var object_nodes: Array = []
var camera: Camera3D
var camera_focus := Vector3.ZERO
var clock := 0.0
var occluded: Node3D
var wire_material: StandardMaterial3D
var player_marker: Label3D
var periodic_hazards: Array = []
var _language_labels: Array[Label3D] = []
var vault_lower_art: Array[Node3D] = []
var vault_upper_art: Array[Node3D] = []
var vault_paths: Dictionary = {}
var vault_pin: Label3D

class RailMover extends AnimatableBody3D:
	var start := Vector3.ZERO
	var finish := Vector3.ZERO
	var travel := 3.0
	var wait := 1.5
	var elapsed := 0.0
	func _physics_process(delta: float) -> void:
		elapsed += delta
		var period := travel * 2.0 + wait * 2.0
		var phase := fmod(elapsed, period)
		var fraction := 0.0
		if phase < wait:
			fraction = 0.0
		elif phase < wait + travel:
			fraction = (phase - wait) / travel
		elif phase < wait * 2.0 + travel:
			fraction = 1.0
		else:
			fraction = 1.0 - (phase - wait * 2.0 - travel) / travel
		position = start.lerp(finish, fraction)

func _ready() -> void:
	name = "Campaign3D"
	_build_environment()
	for entry in layout.get("platforms", []):
		_build_solid(entry)
	for entry in layout.get("glass", []):
		_build_glass(entry)
	for entry in layout.get("soul_walls", []):
		var body := StaticBody3D.new()
		body.position = _box_pos(entry)
		body.collision_layer = 8
		_collision(body,_box_size(entry))
		add_child(body)
		_mesh_box(body,Vector3.ZERO,_box_size(entry),Color(0.35,0.7,0.7,0.2))
		_frame_box(body,_box_size(entry),Color("98d5d0"),true)
		_label(body,"魂封 · 本体可过",Vector3(0,_box_size(entry).y*0.5+0.3,0),Color("98d5d0"),20)
	for entry in layout.get("movers", []):
		_build_mover(entry)
	for entry in layout.get("hazards", []):
		_build_hazard(entry)
	for entry in layout.get("doors", []):
		_build_door(entry)
	for obj in layout.get("objects", []):
		_build_object(obj)
	_build_landmarks()
	if is_vault_route():
		_build_vault_guide()
	else:
		_build_wires()
	player = Player.new()
	player.name = "Courier3D"
	player.position = vec(layout.get("spawn", [1, 0.38, 0]))
	player.gravity_sign = float(layout.get("gravity", 1.0))
	add_child(player)
	player_marker = _label(self, "⇧", player.position + Vector3(0, 0.85, 0), CREAM, 38)
	player_marker.name = "PlayerLocator"
	player_marker.no_depth_test = true
	camera_focus = _focus_position()
	camera.position = camera_focus + Vector3(7.0, 8.5, 12.0)
	camera.look_at(camera_focus)
	_refresh_doors()
	if is_vault_route():
		_update_vault_guide()

func refresh_language() -> void:
	for label in _language_labels:
		if is_instance_valid(label):
			label.text = WorldLocale.t(str(label.get_meta("locale_source")))
	for hazard in periodic_hazards:
		_refresh_hazard_text(hazard, Rules.hazard_active(hazard.data,clock))
	for item in object_nodes:
		item.caption = _object_caption(item.data)
	if is_instance_valid(player):
		_update_object_states(0.0)

func vec(v: Variant, fallback := Vector3.ZERO) -> Vector3:
	if v is Array and v.size() >= 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	if v is Vector3:
		return v
	return fallback

func _box(entry: Dictionary) -> Array:
	return entry.get("box", [0, -0.4, 0, 1, 0.8, 1])

func _box_pos(entry: Dictionary) -> Vector3:
	var b := _box(entry)
	return Vector3(float(b[0]), float(b[1]), float(b[2]))

func _box_size(entry: Dictionary) -> Vector3:
	var b := _box(entry)
	return Vector3(maxf(0.01, float(b[3])), maxf(0.01, float(b[4])), maxf(0.01, float(b[5])))

func _build_environment() -> void:
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	var skies: Array = [Color("292738"),Color("3c2826"),Color("233641"),Color("2d2343"),Color("4b403a"),Color("2f3045")]
	env.background_color = skies[clampi(int(layout.get("theme",4)),0,5)]
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c3abc9")
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.environment = env
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -31.0, 0.0)
	sun.light_color = Color("ffe0ac")
	sun.light_energy = 0.8
	sun.shadow_enabled = true
	add_child(sun)
	camera = Camera3D.new()
	camera.name = "WorkSurfaceCamera"
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = float(layout.get("camera_size", 13.0))
	camera.near = 0.1
	camera.far = 120.0
	add_child(camera)
	camera.current = true
	wire_material = _material(GOLD, true)
	wire_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var bounds: Array = layout.get("bounds", [-2, -3, -6, 28, 9, 6])
	var center_x := (float(bounds[0]) + float(bounds[3])) * 0.5
	for x in [float(bounds[0]) + 1.0, center_x, float(bounds[3]) - 1.0]:
		var light := OmniLight3D.new()
		light.position = Vector3(x, 4.4, 3.8)
		light.light_color = Color("ffd39b")
		light.light_energy = 0.25
		light.omni_range = 8.0
		add_child(light)
		var lamp := _model("lamp")
		if lamp != null:
			lamp.position = Vector3(x, 0.0, 4.6)
			lamp.rotation.y = PI
			add_child(lamp)

func _build_solid(entry: Dictionary) -> void:
	var size := _box_size(entry)
	var pos := _box_pos(entry)
	var body := StaticBody3D.new()
	body.name = "Solid_" + str(entry.get("id", get_child_count()))
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	_collision(body, size)
	add_child(body)
	var visual := Node3D.new()
	body.add_child(visual)
	body.set_meta("fade_visual", visual)
	var decor: String = str(entry.get("decor", ""))
	var is_roof := decor == "ceiling" or (pos.y > 5.9 and size.y < 1.0 and size.x >= 8.0)
	var is_floor := decor == "floor" or (pos.y <= 0.0 and size.y < 1.2 and size.x >= 8.0 and size.z >= 4.0)
	# The full-height collision remains, but the camera looks into an authored
	# cutaway. A ray fading one wall cannot reveal rooms enclosed by several walls.
	if decor == "boundary":
		if not is_vault_route():
			_cutaway_wall(visual, size, true)
		return
	if is_roof:
		if is_vault_route():
			vault_upper_art.append(visual)
		_roof_grid(visual, size)
		return
	if is_vault_route() and decor == "cabinet" and pos.y > 3.2:
		vault_upper_art.append(visual)
		_mesh_box(visual, Vector3.ZERO, size, Color(0.32, 0.27, 0.23, 0.12)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var rim := Vector3(size.x, 0.26, size.z)
		_mesh_box(visual, Vector3(0.0, (size.y - rim.y) * 0.5, 0.0), rim, WOOD)
		return
	if is_vault_route() and ((is_floor and pos.y > 0.6) or decor == "cabinet"):
		vault_lower_art.append(visual)
	if is_floor:
		if pos.y > 0.6:
			# Upper decks show both levels without a second opaque tabletop.
			_mesh_box(visual, Vector3.ZERO, size, Color(0.27, 0.22, 0.19, 0.24))
			_floor_edge(visual, size)
		else:
			var table := _model("workbench")
			if table != null:
				table.position.y = size.y * 0.5
				table.scale = Vector3(size.x / 25.0, 0.45, size.z / 12.2)
				_tone_table(table)
				visual.add_child(table)
			else:
				_mesh_box(visual, Vector3.ZERO, size, WOOD)
		_add_floor_inlays(visual, size)
	elif size.y >= 1.2:
		_cutaway_wall(visual, size, false)
		if minf(size.x, size.z) >= 0.65:
			_label(visual, "实体柜壁 · 绕行", Vector3(0, -size.y * 0.5 + 0.9, 0), Color("bdaa8d"), 20)
	else:
		_mesh_box(visual, Vector3.ZERO, size, Color(0.28, 0.23, 0.19, 0.24) if decor == "cabinet" else WOOD)
		_frame_box(visual, size, EDGE, false)

func _cutaway_wall(visual: Node3D, size: Vector3, boundary: bool) -> void:
	var bottom := -size.y * 0.5
	var rim_height := minf(size.y, 0.22 if boundary else 0.38)
	_mesh_box(visual, Vector3(0, bottom + rim_height * 0.5, 0), Vector3(size.x, rim_height, size.z), WOOD)
	var silhouette := Color(0.38, 0.32, 0.27, 0.025 if boundary else 0.055)
	_mesh_box(visual, Vector3.ZERO, size, silhouette)
	# Full collision extent is readable as a thin non-emissive section drawing.
	var outline := Color(0.48, 0.41, 0.31, 0.25 if boundary else 0.42)
	_frame_box(visual, size, outline, false)
	var top_rail := Vector3(0, bottom + rim_height, 0)
	_mesh_box(visual, top_rail, Vector3(size.x, 0.025, size.z), EDGE)
	if not boundary:
		# Small ivory drawer faces make cabinets look crafted rather than solid blocks.
		var count := mini(6, maxi(1, int(size.z / 0.9)))
		for n in count:
			var z := -size.z * 0.5 + (float(n) + 0.5) * size.z / float(count)
			_mesh_box(visual, Vector3(size.x * 0.5 + 0.012, bottom + 0.19, z), Vector3(0.018, 0.17, size.z / float(count) * 0.70), Color("756b59"))

func _roof_grid(visual: Node3D, size: Vector3) -> void:
	# No filled roof plane: inverted feet still have visible rails and markers.
	var color := Color(0.48, 0.41, 0.32, 0.25)
	var y := -size.y * 0.5
	for z in [-size.z * 0.5, size.z * 0.5]:
		_mesh_box(visual, Vector3(0, y, z), Vector3(size.x, 0.025, 0.025), color)
	for x in [-size.x * 0.5, size.x * 0.5]:
		_mesh_box(visual, Vector3(x, y, 0), Vector3(0.025, 0.025, size.z), color)
	var count := maxi(1, int(size.x / 3.5))
	for n in count:
		var x := -size.x * 0.5 + (float(n) + 0.5) * size.x / float(count)
		_mesh_box(visual, Vector3(x, y, 0), Vector3(0.014, 0.014, size.z), Color(0.45, 0.38, 0.30, 0.11))

func _floor_edge(visual: Node3D, size: Vector3) -> void:
	var color := Color("776247")
	for z in [-size.z * 0.5, size.z * 0.5]:
		_mesh_box(visual, Vector3(0, 0, z), Vector3(size.x, 0.06, 0.04), color)
	for x in [-size.x * 0.5, size.x * 0.5]:
		_mesh_box(visual, Vector3(x, 0, 0), Vector3(0.04, 0.06, size.z), color)

func _tone_table(node: Node) -> void:
	if node is MeshInstance3D:
		var title := str(node.name)
		if "Walnut" in title:
			var variation := float(abs(title.hash()) % 5) * 0.015
			node.material_override = _material(Color("514235").lightened(variation))
		elif "Brass" in title or "Fixing" in title or "Rivet" in title:
			node.material_override = _material(Color("806a47"))
		elif "Fascia" in title:
			node.material_override = _material(Color("342c2b"))
	for child in node.get_children(): _tone_table(child)

func _add_floor_inlays(visual: Node3D, size: Vector3) -> void:
	var count := mini(16, maxi(2, int(size.x / 1.7)))
	for n in count:
		var x := -size.x * 0.5 + (float(n) + 0.5) * size.x / float(count)
		_mesh_box(visual, Vector3(x, size.y * 0.5 + 0.009, 0.0), Vector3(0.018, 0.01, size.z * 0.95), Color("766248"))
	_mesh_box(visual, Vector3(0.0, size.y * 0.5 + 0.015, size.z * 0.5 - 0.08), Vector3(size.x, 0.025, 0.04), EDGE)

func _build_glass(entry: Dictionary) -> void:
	var size := _box_size(entry)
	var body := StaticBody3D.new()
	body.name = "SoulGlass_" + str(entry.get("id", get_child_count()))
	body.position = _box_pos(entry)
	body.collision_layer = 4
	body.collision_mask = 0
	_collision(body, size)
	add_child(body)
	var visuals := Node3D.new()
	body.add_child(visuals)
	if is_vault_route():
		vault_lower_art.append(visuals)
	var cabinet := _model("cabinet") if size.y >= 1.2 else null
	if cabinet != null:
		cabinet.position.y = -size.y * 0.5
		cabinet.scale = Vector3(size.x / 0.7, size.y / 3.0, size.z / 5.0)
		visuals.add_child(cabinet)
	_mesh_box(visuals, Vector3.ZERO, size, Color(0.57, 0.43, 0.78, 0.18))
	_frame_box(visuals, size, PURPLE, false)
	var y := size.y * 0.5 + 0.15
	_label(visuals, "◈ 灵魂检修窗", Vector3(0.0, y, 0.0), PURPLE, 22)
	# Purple dotted mullions explicitly mark soul-only permeability.
	for n in range(6):
		_mesh_box(visuals, Vector3(size.x * 0.5 + 0.022, -size.y * 0.42 + n * size.y * 0.17, 0.0), Vector3(0.04, size.y * 0.06, 0.09), PURPLE, true)

func _build_mover(entry: Dictionary) -> void:
	var body := RailMover.new()
	body.name = "RailPlatform_" + str(entry.get("id", get_child_count()))
	body.start = _box_pos(entry)
	body.finish = vec(entry.get("to", []), body.start)
	body.position = body.start
	body.travel = maxf(0.3, float(entry.get("duration", 3.0)))
	body.wait = maxf(0.0, float(entry.get("pause", 1.5)))
	body.collision_layer = 1
	body.collision_mask = 0
	body.sync_to_physics = true
	body.set_meta("moving_platform", true)
	var size := _box_size(entry)
	_collision(body, size)
	_mesh_box(body, Vector3.ZERO, size, Color("916c48"))
	_frame_box(body, size, GOLD, false)
	add_child(body)
	_line([body.start, body.finish], Color("9c8b72"))
	for p in [body.start, body.finish]:
		_label(self, "停靠", p + Vector3(0.0, 0.9, 0.0), GOLD, 18)

func _build_hazard(entry: Dictionary) -> void:
	var p := _box_pos(entry)
	var size := _box_size(entry)
	var holder := Node3D.new()
	holder.position = p
	add_child(holder)
	if float(entry.get("period",0))>0:
		var status := _label(self,"喷流",p+Vector3(0,size.y*0.5+0.3,0),RED,20)
		periodic_hazards.append({"data":entry,"node":holder,"label":status})
		var vent:=Node3D.new();vent.position=p;add_child(vent)
		_frame_box(vent,size,Color(0.8,0.6,0.43,0.35),true)
	_mesh_box(holder, Vector3.ZERO, size, Color(0.75, 0.25, 0.25, 0.82), true)
	var count := mini(18, maxi(2, int(maxf(size.x, size.z) / 0.55)))
	for n in count:
		var frac := (float(n) + 0.5) / float(count)
		var offset := Vector3((-0.5 + frac) * size.x, size.y * 0.5 + 0.055, 0.0)
		if size.z > size.x:
			offset = Vector3(0.0, size.y * 0.5 + 0.055, (-0.5 + frac) * size.z)
		var spike := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.15
		cone.height = 0.17
		spike.mesh = cone
		spike.position = offset
		spike.material_override = _material(RED, true)
		holder.add_child(spike)

func _build_door(entry: Dictionary) -> void:
	var size := _box_size(entry)
	var body := StaticBody3D.new()
	body.position = _box_pos(entry)
	body.name = "Door_" + str(entry.get("id", get_child_count()))
	body.collision_layer = 1
	body.collision_mask = 0
	_collision(body, size)
	add_child(body)
	var moving_visual := Node3D.new()
	body.add_child(moving_visual)
	if entry.get("id") == "sealed_cabinet":
		var frame := Node3D.new()
		frame.position = body.position
		add_child(frame)
		CabinetRearArt.build(frame,moving_visual,size)
		door_nodes.append({"data":entry,"body":body,"visual":moving_visual,"open":false,"faded":false})
		return
	var gate := _model("gate")
	if gate != null:
		gate.position.y = -size.y * 0.5
		gate.scale = Vector3(size.x / 1.8, size.y / 2.57, size.z / 0.48)
		moving_visual.add_child(gate)
	else:
		_mesh_box(moving_visual, Vector3.ZERO, size, GOLD)
	var frame := Node3D.new()
	frame.position = body.position
	add_child(frame)
	if not is_vault_route():
		_frame_box(frame, size + Vector3(0.07, 0.07, 0.07), GOLD, false)
	var caption := _label(self, "◇ 反相支路门" if not entry.get("requires_not",[]).is_empty() else "◇ 联锁门", body.position + Vector3(0.0, size.y * 0.5 + 0.35, 0.0), GOLD, 20)
	if is_vault_route():
		caption.hide()
	door_nodes.append({"data":entry,"body":body,"visual":moving_visual,"label":caption,"open":false})

func _build_object(obj: Dictionary) -> void:
	var holder := Node3D.new()
	holder.name = "Object_" + str(obj.get("id", get_child_count()))
	holder.position = vec(obj.get("pos", []))
	add_child(holder)
	var kind: String = str(obj.get("kind", "notice"))
	var sign: float = float(obj.get("gravity", 1.0))
	if kind == "checkpoint":
		holder.hide()
	elif is_vault_route():
		if obj.id == "H9":
			holder.hide()
		elif holder.position.y > 3.2:
			vault_upper_art.append(holder)
		else:
			vault_lower_art.append(holder)
	var vault_anchor := is_vault_route() and kind == "anchor"
	var vault_door := is_vault_route() and str(obj.id) == "d5_dark_door"
	var color := _object_color(kind)
	var handle: MeshInstance3D
	var icon := MeshInstance3D.new()
	var icon_mesh := CylinderMesh.new()
	icon_mesh.top_radius = 0.35
	icon_mesh.bottom_radius = 0.38
	icon_mesh.height = 0.07
	icon.mesh = icon_mesh
	icon.position.y = -0.32 * sign
	icon.material_override = _material(color, kind in ["anchor", "soul", "sensor"])
	holder.add_child(icon)
	if vault_anchor or vault_door:
		icon.hide()
	match kind:
		"anchor":
			var ring := TorusMesh.new()
			ring.inner_radius = 0.51
			ring.outer_radius = 0.57
			var circle := MeshInstance3D.new()
			circle.mesh = ring
			circle.position.y = -0.29 * sign
			circle.material_override = _material(Color(0.48, 0.75, 0.64, 0.78) if vault_anchor else GREEN, not vault_anchor)
			holder.add_child(circle)
		"soul":
			var eye := _ring(holder,0.23,PURPLE)
			eye.scale=Vector3(1.5,1,0.62);eye.position.y=0.05
			var diamond := _mesh_box(holder, Vector3.ZERO, Vector3(0.25, 0.25, 0.12), PURPLE, true)
			diamond.rotation.z = PI * 0.25
		"sensor":
			_mesh_box(holder, Vector3(0.0, -0.23 * sign, 0.0), Vector3(0.5, 0.07, 0.48), GOLD, true)
		"plate":
			_mesh_box(holder, Vector3(0.0, -0.25 * sign, 0.0), Vector3(0.65, 0.08, 0.65), GOLD)
		"checkpoint":
			var lamp := _model("lamp")
			if lamp != null:
				lamp.scale = Vector3.ONE * 0.25
				lamp.position = Vector3(0.5, -0.35 * sign, 0.0)
				if sign < 0.0:
					lamp.rotation.z = PI
				holder.add_child(lamp)
		"lever":
			_mesh_box(holder,Vector3(0,-0.25,0),Vector3(0.55,0.12,0.5),INK)
			_mesh_box(holder,Vector3(0,-0.21,0),Vector3(0.43,0.05,0.38),GOLD)
			handle = _mesh_box(holder, Vector3(0.0, 0.0, 0.0), Vector3(0.1, 0.5, 0.1), GOLD)
			handle.rotation.z = -0.3
			_mesh_box(handle,Vector3(0,0.26,0),Vector3(0.25,0.12,0.16),CREAM)
		"permit":
			var relic := _model("relic")
			if relic != null:
				relic.scale = Vector3.ONE * 0.65
				holder.add_child(relic)
		"exit":
			if obj.get("id") != "cabinet_back":
				var gate := _model("gate")
				if gate != null:
					gate.position.y = -0.35
					if vault_door:
						# The model stands to the side of its E point so the courier stays visible.
						gate.position = Vector3(0.65, 0.35, -0.50)
						gate.rotation.z = PI
					gate.scale = Vector3.ONE * 0.58
					holder.add_child(gate)
		"recall":
			_mesh_box(holder, Vector3(0.0, -0.12, 0.0), Vector3(1.0, 0.4, 0.65), GOLD)
	var caption := _object_caption(obj)
	var label := _label(holder, caption, Vector3(0.0, 0.7 * sign, 0.0), color, 23)
	var contour:=_ring(holder,0.48 if kind!="anchor" else 0.69,color)
	contour.position.y=-0.29*sign
	if vault_anchor or vault_door:
		contour.hide()
	if kind=="sensor":
		_label(holder,"⇧" if sign<0 else "⇩",Vector3(0,0.1*sign,0),CREAM,29)
	elif kind=="plate":
		_label(holder,"▣",Vector3(0,0.02,0),CREAM,28)
	elif kind in ["exit","recall","epilogue"] and not is_vault_route():
		_label(holder,"→",Vector3(0,0.08,0),GREEN,32)
	object_nodes.append({"data":obj,"holder":holder,"icon":icon,"label":label,"caption":caption,"contour":contour,"handle":handle,"visual_active":0.0})

func _object_caption(obj: Dictionary) -> String:
	var id := str(obj.get("id", ""))
	if obj.has("sequence"):
		var index: int = (obj.sequence as Array).find(str(obj.get("flag", id)))
		return "%d / %d · %s" % [index + 1, obj.sequence.size(), WorldLocale.t("编号签入")]
	if obj.get("toggle",false):
		return WorldLocale.t("E 切换线路")
	match str(obj.get("kind", "notice")):
		"anchor":
			return WorldLocale.pick("[%s]  F 换面", "[%s]  F Change view") % id
		"soul":
			return "◈ " + id
		"sensor":
			return ("↑ " if float(obj.get("gravity", 1.0)) < 0.0 else "↓ ") + id
		"plate":
			return WorldLocale.pick("▣ %s 本体", "▣ %s · Body") % id
		"checkpoint":
			return WorldLocale.t("◇ 安全工位")
		"lever":
			return WorldLocale.t("E 拉闸")
		"permit":
			return WorldLocale.t("E  借用许可")
		"exit":
			return WorldLocale.t(str(obj.text) if id == "cabinet_back" else "E  完成工单")
		"recall":
			return WorldLocale.t("E  召回 Shift")
		"epilogue":
			return WorldLocale.t("E  明日值班表")
	return WorldLocale.pick("E  " + str(obj.get("text", obj.get("id", "便条"))).substr(0, 12), "E  Read note")

func _ring(parent: Node3D,radius: float,color: Color) -> MeshInstance3D:
	var ring:=MeshInstance3D.new()
	var mesh:=TorusMesh.new()
	mesh.inner_radius=radius-0.025;mesh.outer_radius=radius
	mesh.rings=24;mesh.ring_segments=8
	ring.mesh=mesh;ring.material_override=_material(Color(color,0.65),true)
	parent.add_child(ring)
	return ring

func _object_color(kind: String) -> Color:
	if kind == "soul": return PURPLE
	if kind == "anchor": return GREEN
	if kind == "checkpoint": return Color("d5cca2")
	if kind in ["exit", "recall", "epilogue"]: return GREEN
	return GOLD

func _build_wires() -> void:
	var flag_points: Dictionary = {}
	for obj in layout.get("objects", []):
		flag_points[str(obj.get("flag", obj.get("id", "")))] = vec(obj.get("pos", []))
		if obj.has("sequence_done") and str(obj.get("flag",obj.get("id","")))==str(obj.sequence[-1]):
			flag_points[str(obj.sequence_done)] = vec(obj.pos)
	for obj in layout.get("objects", []):
		if obj.has("sequence"):
			var order: Array = obj.sequence
			var index: int = order.find(str(obj.get("flag",obj.get("id",""))))
			if index>0 and flag_points.has(str(order[index-1])): _wire(flag_points[str(order[index-1])],vec(obj.pos),PURPLE)
		for source in obj.get("requires_held", []):
			if flag_points.has(str(source)):
				_wire(flag_points[str(source)], vec(obj.get("pos", [])), PURPLE)
	for door in layout.get("doors", []):
		for source in door.get("requires", [])+door.get("requires_not",[]):
			if flag_points.has(str(source)):
				_wire(flag_points[str(source)], _box_pos(door), PURPLE if source in door.get("requires_not",[]) else GOLD)

func _wire(a: Vector3, b: Vector3, color: Color) -> void:
	var offset := Vector3(0.0, -0.22, 0.0)
	_line([a + offset, Vector3(b.x, a.y, a.z) + offset, Vector3(b.x, a.y, b.z) + offset, b + offset], color)

func _line(points: Array, color: Color) -> void:
	if points.size() < 2: return
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for point in points:
		mesh.surface_add_vertex(point)
	mesh.surface_end()
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = _material(color, true)
	add_child(visual)

func _physics_process(_delta: float) -> void:
	for hazard in periodic_hazards:
		var active: bool=Rules.hazard_active(hazard.data,clock)
		hazard.node.visible = active
		_refresh_hazard_text(hazard, active)
	if not is_instance_valid(player): return
	held_flags.clear()
	var body_pos: Vector3 = player.body_position()
	var body_stable: bool = player.is_stable_body()
	var body_g: float = player.body_gravity()
	for item in object_nodes:
		var obj: Dictionary = item.data
		if str(obj.get("kind", "")) != "plate": continue
		var plate_pos := vec(obj.get("pos", []))
		var delta_pos := body_pos - plate_pos
		var on_plate := absf(delta_pos.y) <= 0.28 and Vector2(delta_pos.x, delta_pos.z).length() <= float(obj.get("radius", 1.0))
		if body_stable and on_plate and _gravity_matches(body_g, obj):
			held_flags[str(obj.id)] = true
	for item in object_nodes:
		var obj: Dictionary = item.data
		var kind: String = str(obj.get("kind", ""))
		if not _requirements_met(obj): continue
		if kind == "soul" and player.ghost and _in_range(player.global_position, obj) and _line_clear(player.global_position, vec(obj.pos), 9):
			_trigger_flag(obj)
		elif kind == "sensor" and not player.ghost and body_stable and _in_range(body_pos, obj) and _gravity_matches(body_g, obj):
			_trigger_flag(obj)
		elif kind == "checkpoint" and not player.ghost and body_stable and _in_range(body_pos, obj) and _gravity_matches(body_g, obj):
			game.checkpoint_reached(obj, mode_name)
	_refresh_doors()
	_update_object_states(_delta)
	_check_hazards(body_pos)

func _refresh_hazard_text(hazard: Dictionary, active: bool) -> void:
	var idle_pattern := WorldLocale.pick("休止 · %.1f 秒", "Idle · %.1f s")
	hazard.label.text = WorldLocale.t("喷流 · 危险") if active else idle_pattern % Rules.hazard_remaining(hazard.data,clock)
	hazard.label.modulate = RED if active else GREEN

func _process(delta: float) -> void:
	clock += delta
	if not is_instance_valid(player): return
	camera_focus = camera_focus.lerp(_focus_position(), minf(delta * 5.0, 1.0))
	camera.position = camera_focus + Vector3(7.0, 8.5, 12.0)
	camera.look_at(camera_focus)
	if is_instance_valid(player_marker):
		var offset := Vector3(0, -0.85 if player.gravity_sign < 0 and not player.ghost else 0.85, 0)
		player_marker.position = player.global_position + offset
		player_marker.modulate = PURPLE if player.ghost else CREAM
	_update_occlusion()
	_update_cabinet_visibility()
	if is_vault_route():
		_update_vault_guide()

func is_vault_route() -> bool:
	return str(layout.get("challenge_family", "")) == "four_anchor_reversible_network" and game.has_method("fixture_ready")

func _vault_upper() -> bool:
	return player.body_position().y > 3.2

func _vault_target() -> String:
	var lower_done := bool(game.flags.get("L9", false))
	var upper_open := bool(game.flags.get("route9", false))
	if not _vault_upper():
		if lower_done:
			return "A" if upper_open else "B"
		return "B" if upper_open else "P9"
	if not upper_open:
		return "C"
	if not bool(game.flags.get("H9", false)):
		var at: Vector3 = player.body_position()
		return "corner" if at.x < 6.15 and at.z < 4.15 else "D"
	return "d5_dark_door" if lower_done else "D"

func _build_vault_guide() -> void:
	# A faint ceiling-side footing makes the marks read as a walkable strip.
	var strip := Color(0.23, 0.38, 0.34, 0.34)
	var side := _mesh_box(self, Vector3(2.0, 5.84, 0.0), Vector3(1.05, 0.018, 10.0), strip)
	var edge := _mesh_box(self, Vector3(9.0, 5.84, 5.0), Vector3(15.0, 0.018, 1.05), strip)
	for footing in [side, edge]:
		footing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vault_upper_art.append(footing)
	_vault_mark_path("corner", Vector3(2.0, 5.89, -3.8), Vector3(2.0, 5.89, 4.65), 6)
	_vault_mark_path("D", Vector3(3.7, 5.89, 5.0), Vector3(14.5, 5.89, 5.0), 7)
	vault_pin = _label(self, "", Vector3.ZERO, GREEN, 27)
	vault_pin.no_depth_test = true

func _vault_mark_path(id: String, start: Vector3, finish: Vector3, count: int) -> void:
	var route := Node3D.new()
	add_child(route)
	vault_paths[id] = route
	route.visible = false
	var length := Vector3(0.34, 0.032, 0.13) if id == "D" else Vector3(0.15, 0.032, 0.30)
	for index in count:
		var at := start.lerp(finish, float(index) / float(count - 1))
		_mesh_box(route, at, length, Color("619d88"), true).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _update_vault_guide() -> void:
	var upper := _vault_upper()
	for art in vault_lower_art:
		art.visible = not upper
	for art in vault_upper_art:
		art.visible = upper
	for gate in door_nodes:
		gate.visual.visible = not gate.open and (gate.data.id == ("upper_route9" if upper else "lower_route9"))
	var target := _vault_target()
	for item in object_nodes:
		if item.data.id == "d5_dark_door":
			item.holder.visible = upper and game.fixture_ready(item.data)
	for id in vault_paths:
		vault_paths[id].visible = not player.ghost and id == target
	if player.ghost:
		vault_pin.hide()
		return
	var at := Vector3(2.0, 5.62, 4.65)
	var caption := WorldLocale.pick("绕柜转角", "Turn here")
	for obj in layout.get("objects", []):
		if str(obj.id) != target:
			continue
		at = vec(obj.pos)
		match target:
			"D": caption = WorldLocale.pick("D · 上层签章", "D · Upper stamp") if not game.flags.get("H9", false) else "D"
			"d5_dark_door": caption = WorldLocale.pick("折页暗门", "Archive door")
			"P9": caption = WorldLocale.pick("下层压板", "Lower plate")
			_: caption = target
		break
	var label_offset := Vector3(0.0, -0.52 if upper else 0.58, 0.0)
	if target == "D":
		label_offset += Vector3(-0.38, 0.0, 0.26)
	vault_pin.position = at + label_offset
	vault_pin.text = caption
	var screen := camera.unproject_position(vault_pin.position)
	var actor := camera.unproject_position(player.global_position)
	var size := get_viewport().get_visible_rect().size
	vault_pin.visible = Rect2(75.0, 100.0, size.x - 150.0, size.y - 195.0).has_point(screen) and actor.distance_to(screen) > 60.0

func vault_route_hint() -> String:
	var target := _vault_target()
	var nearest := nearest_interaction()
	var anchor := nearest_anchor()
	if nearest.get("id") == "d5_dark_door":
		if not game.fixture_ready(nearest):
			if not game.flags.get("route9", false):
				return WorldLocale.pick("回 C 按 F，在 B 开通上层线路", "Return to C. Fold to 2D and open the upper route at B.")
			if not game.flags.get("H9", false):
				return WorldLocale.pick("暗门未开 · 先到 D 签上层班表", "Door locked · stamp the upper roster at D first")
			return WorldLocale.pick("暗门未开 · 回 D 按 F 补下层签章", "Door locked · fold back at D for the lower stamp")
		if not player.is_on_floor():
			return WorldLocale.pick("在暗门旁站稳，再按 E。", "Land by the archive door, then press E.")
		if game._has_seal("dimension"):
			return WorldLocale.pick("E 穿过暗门，进入过载接入殿", "E Enter the Overload Hall")
		return WorldLocale.pick("E 在暗门签发维度王印", "E Receive the Dimension Seal")
	if nearest.get("id") == "H9" and game.flags.get("route9", false):
		return WorldLocale.pick("E 在 D 签上层班表", "E Stamp the upper roster at D")
	if target == "d5_dark_door":
		var at: Vector3 = player.body_position()
		if at.x < 12.0:
			return WorldLocale.pick("沿顶面铜绿标记绕柜，暗门在 D 盘后", "Follow the green trail around the cabinet. The door is past D.")
		return WorldLocale.pick("从 D 盘短按 D、S，靠近暗门", "From anchor D, tap D and S to reach the door")
	if target == "corner":
		return WorldLocale.pick("按 S 沿柜外侧走到转角", "Hold S along the outside of the cabinet to the turn")
	if target == "D" and not game.flags.get("H9", false):
		return WorldLocale.pick("按 D 沿外沿走到上层签章盘", "Hold D along the outside edge to the upper stamp")
	if anchor.get("id") == target:
		match target:
			"B": return WorldLocale.pick("F 回平面，在 B 用 E 切换线路", "F Fold to 2D. Press E at B to switch routes.")
			"A": return WorldLocale.pick("F 回平面，再倒挂到 C", "F Fold to 2D, then invert to reach C")
			"C": return WorldLocale.pick("F 回平面，在 B 开通上层线路", "F Fold to 2D. Switch on the upper route at B.")
			"D": return WorldLocale.pick("F 回平面 · 下层尚未签章", "F Fold to 2D · lower stamp still missing")
	match target:
		"B": return WorldLocale.pick("返回左侧 B 锚点切换线路", "Return to anchor B on the left to switch routes")
		"A": return WorldLocale.pick("沿柜外侧回到 A 锚点", "Walk around the cabinet to anchor A")
		"C": return WorldLocale.pick("返回 C 锚点 · 上层线路未开", "Return to C · upper route is closed")
		"D": return WorldLocale.pick("摸到 D 盘按 F，补下层签章", "Reach anchor D and press F to return for the lower stamp")
	if held_flags.get("P9", false):
		return WorldLocale.pick("Q 离体，按顺序通过两扇紫窗", "Q Leave your body and enter the two purple windows in order")
	return WorldLocale.pick("从 A 沿下层走到压板，再按 Q", "From A, walk to the lower plate, then press Q")

func _update_cabinet_visibility() -> void:
	for item in door_nodes:
		if item.data.get("id") != "sealed_cabinet":
			continue
		# The fixed camera views the cabinet's near face while the courier stands on the back landing.
		var local: Vector3 = item.body.to_local(player.global_position)
		var apron := local.z < 0.0 and local.z > -1.38 and absf(local.x) < 0.78 and local.y < 0.5
		var faded: bool = apron and not item.open
		if faded != item.faded:
			item.faded = faded
			_fade(item.visual,faded,true)

func _focus_position() -> Vector3:
	if not is_instance_valid(player): return Vector3(8.0, 2.4, 0.0)
	var bounds: Array = layout.get("bounds", [-2, -3, -6, 28, 9, 6])
	var min_x := float(bounds[0]) + 5.5
	var max_x := maxf(min_x, float(bounds[3]) - 5.5)
	var min_z := float(bounds[2]) + 2.5
	var max_z := maxf(min_z, float(bounds[5]) - 2.5)
	var follow: Vector3 = player.global_position
	if is_vault_route():
		follow = player.body_position()
		if _vault_upper() and _vault_target() == "corner":
			follow.z += 2.4
	var focus_y := clampf(follow.y, 1.1, 4.8)
	return Vector3(clampf(follow.x, min_x, max_x), focus_y, clampf(follow.z, min_z, max_z))

func _update_occlusion() -> void:
	var query := PhysicsRayQueryParameters3D.create(camera.global_position,player.global_position)
	query.collision_mask = 1
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var next: Node3D = null
	if not hit.is_empty() and is_instance_valid(hit.get("collider")) and bool(hit.collider.get_meta("occluder", false)):
		next = hit.collider
	if is_instance_valid(occluded) and occluded != next:
		_fade(occluded.get_meta("fade_visual"), false)
	if is_instance_valid(next) and next != occluded:
		_fade(next.get_meta("fade_visual"), true)
	occluded = next

func _fade(node: Node, active: bool, keep_material := false) -> void:
	if node is MeshInstance3D:
		if not node.has_meta("original_material"):
			node.set_meta("original_material", node.material_override)
		if active:
			var material: StandardMaterial3D
			if keep_material:
				material = node.get_meta("original_material").duplicate() as StandardMaterial3D
				material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				material.albedo_color.a = 0.32
			else:
				material = _material(Color(0.61, 0.46, 0.34, 0.22))
			node.material_override = material
		else:
			node.material_override = node.get_meta("original_material")
	for child in node.get_children(): _fade(child,active,keep_material)

func _trigger_flag(obj: Dictionary) -> void:
	var flag: String = str(obj.get("flag", obj.get("id", "")))
	if obj.has("sequence"):
		game.advance_sequence(obj.sequence,flag,str(obj.get("sequence_done","sequence_complete")))
		return
	if obj.get("toggle",false):
		game.toggle_flag(flag)
		return
	if not bool(game.flags.get(flag, false)):
		game.activate_flag(flag)
		var source := str(obj.get("text", "签章 %s 已接通。" % flag))
		var display := WorldLocale.t(str(obj.text)) if obj.has("text") else WorldLocale.pick("签章 %s 已接通。", "Stamp %s connected.") % flag
		game.notice(source, display)

func _requirements_met(obj: Dictionary) -> bool:
	return Rules.satisfied(game,obj,held_flags)

func _gravity_matches(value: float, obj: Dictionary) -> bool:
	return not obj.has("gravity") or is_equal_approx(value, float(obj.gravity))

func _in_range(position_value: Vector3, obj: Dictionary) -> bool:
	return position_value.distance_to(vec(obj.get("pos", []))) <= float(obj.get("radius", 1.0))

func _line_clear(a: Vector3, b: Vector3, mask: int) -> bool:
	if a.distance_squared_to(b) < 0.002: return true
	var query := PhysicsRayQueryParameters3D.create(a, b)
	query.collision_mask = mask
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _refresh_doors() -> void:
	for item in door_nodes:
		var open: bool = Rules.gate_open(game,item.data,held_flags)
		if bool(item.open) == open: continue
		item.open = open
		item.body.collision_layer = 0 if open else 1
		if item.data.get("id") == "sealed_cabinet":
			item.visual.rotation.y = -1.43 if open else 0.0
			continue
		item.visual.visible = not open
		var caption := ("✓ 已接通" if open else "◇ 未接通") + (" · 反相支路" if not item.data.get("requires_not",[]).is_empty() else "")
		_set_label_source(item.label, caption)
		item.label.modulate = GREEN if open else GOLD

func _update_object_states(delta: float) -> void:
	var station_hud := is_instance_valid(game.get("station_ui"))
	for item in object_nodes:
		var obj: Dictionary = item.data
		var kind: String = str(obj.get("kind", ""))
		var flag: String = str(obj.get("flag", obj.get("id", "")))
		var active := bool(game.flags.get(flag, false)) if kind != "plate" else bool(held_flags.get(flag, false))
		var available := _requirements_met(obj)
		if kind == "permit":
			active = game.can_use(str(obj.get("ability", "")))
		var reduced: bool=bool(game.options.get("reduced_motion",false))
		var t: float=0.0 if reduced else clock
		var near: bool=player.global_position.distance_to(vec(obj.pos))<float(obj.get("radius",1.0))
		item.visual_active=(1.0 if active else 0.0) if reduced else move_toward(float(item.visual_active),1.0 if active else 0.0,delta*8)
		item.label.modulate = GREEN if active else (_object_color(kind) if available else Color("817584"))
		item.label.text=("✓ " if active and kind in ["soul","sensor","permit"] else "")+str(item.caption)
		if obj.get("id") == "cabinet_back":
			item.label.text = WorldLocale.t(str(obj.text))
		if obj.get("toggle",false):
			item.label.text = WorldLocale.t("E 切换 · 主路" if active else "E 切换 · 支路")
		if station_hud:
			item.label.visible = kind in ["anchor","soul","sensor","plate","checkpoint"] or obj.has("sequence")
			if kind == "anchor":
				item.label.text = str(obj.id)
				item.label.visible = str(obj.id) != game.station_ui.active_target_id
		item.contour.scale=Vector3.ONE*(1.1+sin(t*2.2)*0.025 if near else 1.0)
		item.contour.rotation.y=t*0.2 if kind=="anchor" else 0.0
		if is_vault_route():
			item.label.visible = kind == "soul" and not game.flags.get("L9", false) and str(obj.id) == ("L9B" if game.flags.get("L9A", false) else "L9A")
		if is_instance_valid(item.handle): item.handle.rotation.z=lerpf(-0.3,0.75,float(item.visual_active))
		if kind in ["soul", "sensor", "plate", "lever"]:
			item.icon.scale = Vector3(1.0, 0.65 if active else 1.0, 1.0)

func _check_hazards(body_pos: Vector3) -> void:
	var bounds: Array = layout.get("bounds", [-2, -3, -6, 28, 9, 6])
	if body_pos.x < float(bounds[0]) or body_pos.x > float(bounds[3]) or body_pos.y < float(bounds[1]) or body_pos.y > float(bounds[4]) or body_pos.z < float(bounds[2]) or body_pos.z > float(bounds[5]):
		game.request_respawn("离开维修区，回到最近安全工位。")
		return
	for hazard in layout.get("hazards", []):
		if not Rules.hazard_active(hazard,clock): continue
		var size := _box_size(hazard) * 0.5 + Vector3(0.27, 0.32, 0.23)
		var distance := (body_pos - _box_pos(hazard)).abs()
		if distance.x < size.x and distance.y < size.y and distance.z < size.z:
			game.request_respawn("碰到红色断路带，已回安全工位。")
			return

func nearest_interaction() -> Dictionary:
	if not is_instance_valid(player) or player.ghost: return {}
	var best: Dictionary = {}
	var best_score := INF
	for obj in layout.get("objects", []):
		var kind: String = str(obj.get("kind", ""))
		if kind not in ["permit", "lever", "anchor", "exit", "notice", "recall", "epilogue"]: continue
		if is_vault_route() and obj.id == "H9" and game.flags.get("H9", false): continue
		if kind == "permit" and game.can_use(str(obj.get("ability", ""))): continue
		if not _in_range(player.global_position, obj) or not _gravity_matches(player.gravity_sign, obj): continue
		if not _line_clear(player.global_position, vec(obj.pos), 5): continue
		if is_vault_route():
			if obj.id == "d5_dark_door" and game.fixture_ready(obj): return obj
			if obj.id == "H9" and _requirements_met(obj): return obj
		var distance := player.global_position.distance_to(vec(obj.pos))
		var priority := -0.15 if kind in ["exit", "recall", "epilogue", "permit"] else (1.2 if kind == "anchor" else 0.0)
		if kind == "notice": priority = 0.5
		if distance + priority < best_score:
			best_score = distance + priority
			best = obj
	return best

func nearest_anchor() -> Dictionary:
	if not is_instance_valid(player) or player.ghost: return {}
	var nearest: Dictionary = {}
	var distance := INF
	for obj in layout.get("objects", []):
		if str(obj.get("kind", "")) != "anchor": continue
		if not _requirements_met(obj) or not _gravity_matches(player.gravity_sign, obj): continue
		if not _in_range(player.global_position, obj): continue
		if not _line_clear(player.global_position, vec(obj.pos), 5): continue
		var score := player.global_position.distance_to(vec(obj.pos))
		if score < distance:
			distance = score
			nearest = obj
	return nearest

func try_interact() -> void:
	if not is_instance_valid(player): return
	if player.ghost:
		game.notice("灵魂不能交付工单或拉闸；Q 先回到身体。")
		return
	var obj := nearest_interaction()
	if obj.is_empty():
		if is_vault_route():
			game.notice("还没到工位。请沿当前路标靠近。", WorldLocale.pick("还没到工位。请沿当前路标靠近。", "No station in reach. Follow the current marker."))
		else:
			game.notice("靠近有 E 标记的工位；W/S 可走入纵深。")
		return
	if not _requirements_met(obj):
		game.notice(Rules.missing_description(game,obj,held_flags,false), Rules.missing_description(game,obj,held_flags))
		return
	if obj.has("route") and game.has_method("interact_route"):
		game.interact_route(obj)
		return
	match str(obj.get("kind", "")):
		"permit": game.grant_ability(str(obj.get("ability", "")))
		"lever": _trigger_flag(obj)
		"notice":
			game.notice(str(obj.get("text", "工单还在等下一班人。")))
			if obj.has("flag"): game.activate_flag(str(obj.flag))
		"anchor":
			var source := "锚点 %s · 站稳按 F 预备另一工作面。"
			var pattern := WorldLocale.pick(source, "Anchor %s · Stand steady and press F to switch views.")
			game.notice(source % str(obj.id), pattern % str(obj.id))
		"exit": game.complete_level()
		"recall": game.finish_recall()
		"epilogue": game.finish_campaign()

func get_context_hint() -> String:
	if not is_instance_valid(player): return ""
	if player.ghost:
		return WorldLocale.t("WASD 飞行 · Space/C 升降 · Q 回到原身体")
	var obj := nearest_interaction()
	if not obj.is_empty():
		if str(obj.kind) == "anchor":
			return WorldLocale.pick("[%s] F 切换工作面 · 同号锚点可返回", "[%s] F Change view · Return at the matching anchor") % str(obj.id)
		if not _requirements_met(obj): return Rules.missing_description(game,obj,held_flags)
		if obj.has("text"):
			return WorldLocale.t(str(obj.text))
		return WorldLocale.t("E 交互") + " · " + WorldLocale.t(str(obj.get("id", "工位")))
	return WorldLocale.t("A/D 左右 · W/S 纵深 · Space 跳跃 · 观察同号黄铜连线")

func player_status() -> Dictionary:
	return player.status() if is_instance_valid(player) else {}

func capture_view(path: String) -> void:
	if DisplayServer.get_name() == "headless": return
	var image := get_viewport().get_texture().get_image()
	image.save_png(path)

func _build_landmarks() -> void:
	var limits: Array = layout.get("bounds",[-2,-3,-6,18,9,6])
	var theme: int = clampi(int(layout.get("theme",4)),0,5)
	var variant: int = int(layout.get("variant",0))
	var center: float = (float(limits[0])+float(limits[3]))*0.5
	var width: float = float(limits[3])-float(limits[0])+2
	var back: float = float(limits[2])-1.4
	var image_path: String = "res://campaign/art-v06/background-atlas-v06.png"
	if ResourceLoader.exists(image_path):
		var source: Texture2D = load(image_path)
		var source_size: Vector2 = source.get_size()
		var picture := MeshInstance3D.new()
		var plane := QuadMesh.new()
		plane.size = Vector2(width+6,(width+6)*(source_size.y/3)/(source_size.x/2))
		picture.mesh = plane
		picture.position = Vector3(center,3.7,back-0.7)
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = source
		mat.uv1_scale = Vector3(0.5-2/source_size.x,1.0/3.0-2/source_size.y,1)
		mat.uv1_offset = Vector3((theme%2)*0.5+1/source_size.x,(theme/2)/3.0+1/source_size.y,0)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.65,0.65,0.72,0.42)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		picture.material_override = mat
		add_child(picture)
	var accents: Array = [Color("84778d"),Color("b07445"),Color("6b9da4"),Color("a080b5"),Color("d2bf95"),Color("d3b278")]
	var accent: Color = accents[theme]
	var count: int = 4+variant%4
	for i in range(count):
		var x: float = float(limits[0])+1.5+float(i)*(width-3)/maxf(count-1,1)
		var h: float = 1.4+float((variant+i)%4)*0.45
		if theme in [2,4]:
			for page in range(3+(i+variant)%4):
				var size := Vector3(0.72+(page%2)*0.15,0.11,0.62)
				_mesh_box(self,Vector3(x,0.08+page*0.13,back),size,accent.darkened(page*0.04))
			_mesh_box(self,Vector3(x,1.3+h*0.25,back),Vector3(0.15,h,0.2),accent.darkened(0.4))
		elif theme in [1,5]:
			_mesh_box(self,Vector3(x,h*0.5,back),Vector3(0.85,h,0.35),accent.darkened(0.55))
			for line in range(4):
				_wire(Vector3(x-0.25,0.3+line*0.32,back+0.19),Vector3(x+0.25,0.3+line*0.32,back+0.19),accent)
		else:
			var points: Array = []
			for n in range(14): points.append(Vector3(x+sin(n*0.23)*0.4,h+cos(n*0.23)*0.7,back+0.3))
			_line(points,accent)
	var caption: String = str(layout.get("landmark",""))
	if not caption.is_empty(): _label(self,caption,Vector3(center,6.7,back),accent,24)

func _collision(body: PhysicsBody3D, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)

func _material(color: Color, glow := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.7
	if color.a < 0.99:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if glow:
		mat.emission_enabled = true
		mat.emission = Color(color.r, color.g, color.b)
		mat.emission_energy_multiplier = 0.35
	return mat

func _mesh_box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, glow := false) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.position = pos
	instance.material_override = _material(color, glow)
	parent.add_child(instance)
	return instance

func _frame_box(parent: Node3D, size: Vector3, color: Color, transparent: bool) -> void:
	var c := color
	if transparent: c.a = 0.55
	var thickness := 0.055
	for x in [-size.x * 0.5, size.x * 0.5]:
		for z in [-size.z * 0.5, size.z * 0.5]:
			_mesh_box(parent, Vector3(x, 0.0, z), Vector3(thickness, size.y, thickness), c)
	for y in [-size.y * 0.5, size.y * 0.5]:
		for z in [-size.z * 0.5, size.z * 0.5]:
			_mesh_box(parent, Vector3(0.0, y, z), Vector3(size.x, thickness, thickness), c)
		for x in [-size.x * 0.5, size.x * 0.5]:
			_mesh_box(parent, Vector3(x, y, 0.0), Vector3(thickness, thickness, size.z), c)

func _model(id: String) -> Node3D:
	var path := "res://models/" + id + ".glb"
	if not ResourceLoader.exists(path): return null
	var model: Node3D = load(path).instantiate()
	return model

func _label(parent: Node3D, text: String, pos: Vector3, color: Color, font_size: int) -> Label3D:
	var label := Label3D.new()
	_set_label_source(label, text)
	_language_labels.append(label)
	label.position = pos
	label.font_size = font_size
	label.pixel_size = 0.009
	label.modulate = color
	label.outline_modulate = INK
	label.outline_size = 6
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = false
	parent.add_child(label)
	return label

func _set_label_source(label: Label3D, text: String) -> void:
	label.set_meta("locale_source", text)
	label.text = WorldLocale.t(text)
