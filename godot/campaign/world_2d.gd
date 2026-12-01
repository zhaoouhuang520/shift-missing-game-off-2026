extends Node2D

const PlayerScript = preload("res://campaign/player_2d.gd")
const WorkshopArt = preload("res://art/asset-world-2d.png")
const Rules = preload("res://campaign/rules.gd")
const HubMaintenanceArt = preload("res://campaign/hub_maintenance_art.gd")
const MapPropArt = preload("res://campaign/map_prop_art.gd")
const WorldLocale = preload("res://integration/loc.gd")
const GOLD := Color("c99759")
const CREAM := Color("f5e4c6")
const PLUM := Color("483146")
const SOUL := Color("c49ae9")
const MINT := Color("9ac6af")

var game: Node
var layout: Dictionary = {}
var mode_name := "2D"
var player: CharacterBody2D
var held_flags: Dictionary = {}
var objects: Array = []
var doors: Array = []
var movers: Array = []
var camera: Camera2D
var clock := 0.0
var bounds := Rect2(0, 80, 1280, 640)
var _labels: Dictionary = {}
var _proximity_cache: Dictionary = {}
var backdrop: Texture2D
var _maintenance_art: HubMaintenanceArt
var _map_props: MapPropArt
var _freight_scene := false
var _archive_window := false

func _ready() -> void:
	var room := str(game.get("room_id"))
	_freight_scene = room == "G3" and game.section_id() == "G07"
	_archive_window = room == "D3" and game.section_id() == "D03"
	if room in ["H0","R0"] or _freight_scene or _archive_window:
		_map_props = MapPropArt.new()
	var b: Array = layout.get("bounds", [0, 80, 1280, 720])
	bounds = Rect2(float(b[0]), float(b[1]), float(b[2]) - float(b[0]), float(b[3]) - float(b[1]))
	for item in layout.get("platforms", []):
		make_solid(item, false)
	for item in layout.get("glass", []):
		make_solid(item, true)
	for item in layout.get("soul_walls", []):
		var wall := make_solid(item, false)
		wall.collision_layer = 8
	var atlas_path: String = "res://campaign/art-v06/background-atlas-v06.png"
	if ResourceLoader.exists(atlas_path):
		var source: Texture2D = load(atlas_path)
		var atlas := AtlasTexture.new()
		atlas.atlas = source
		var cell: Vector2 = source.get_size()/Vector2(2,3)
		var theme: int = clampi(int(layout.get("theme",0)),0,5)
		# The tea room is the first warm interior, not a repeat of the station exterior.
		if room == "G1" and int(game.get("section")) == 0:
			theme = 5
		atlas.region = Rect2(Vector2(theme%2,theme/2)*cell+Vector2.ONE,cell-Vector2(2,2))
		atlas.filter_clip = true
		backdrop = atlas
	for item in layout.get("doors", []):
		make_door(item)
	for item in layout.get("movers", []):
		make_mover(item)
	objects = layout.get("objects", []).duplicate(true)
	for object in objects:
		make_object_label(object)
	player = CharacterBody2D.new()
	player.set_script(PlayerScript)
	player.name = "Courier2D"
	player.position = vector(layout.get("spawn", [100, 600]))
	player.gravity_sign = float(layout.get("gravity", 1.0))
	add_child(player)
	camera = Camera2D.new()
	camera.name = "CampaignCamera"
	camera.position = Vector2(player.position.x, 360)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 7.0
	camera.limit_left = int(bounds.position.x)
	camera.limit_right = maxi(int(bounds.end.x), int(bounds.position.x) + 1280)
	camera.limit_top = 0
	camera.limit_bottom = 720
	add_child(camera)
	if room == "H0":
		_maintenance_art = HubMaintenanceArt.new()
		_maintenance_art.sync_power(game.flags.get("night_door",false),true)
	_update_doors()
	queue_redraw()

func vector(value: Array) -> Vector2:
	return Vector2(float(value[0]), float(value[1]))

func rect(value: Array) -> Rect2:
	return Rect2(float(value[0]), float(value[1]), float(value[2]), float(value[3]))

func make_solid(item: Dictionary, is_glass: bool) -> StaticBody2D:
	var body := StaticBody2D.new()
	var r := rect(item.get("rect", [0, 620, 1280, 80]))
	body.position = r.get_center()
	body.collision_layer = 4 if is_glass else 1
	body.collision_mask = 2
	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = r.size
	collider.shape = shape
	body.add_child(collider)
	add_child(body)
	return body

func make_door(item: Dictionary) -> void:
	var body := make_solid(item, false)
	body.name = "Gate_" + str(item.get("id", doors.size()))
	doors.append({"data": item, "body": body, "open": false})

func make_mover(item: Dictionary) -> void:
	var r := rect(item["rect"])
	var body := AnimatableBody2D.new()
	body.position = r.position + r.size * 0.5
	body.collision_layer = 1
	body.collision_mask = 2
	body.sync_to_physics = true
	body.set_meta("moving_platform", true)
	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = r.size
	collider.shape = shape
	body.add_child(collider)
	add_child(body)
	var endpoint := vector(item.get("to", [r.position.x + 300, r.position.y])) + r.size * 0.5
	movers.append({"data": item, "body": body, "start": body.position, "end": endpoint, "size": r.size, "clock": 0.0})

func make_object_label(object: Dictionary) -> void:
	var kind := str(object.get("kind", "notice"))
	if kind == "checkpoint":
		return
	var label := Label.new()
	label.name = "Caption_" + str(object.get("id", _labels.size()))
	var p := vector(object.get("pos", [100, 600]))
	var g := float(object.get("gravity", 1.0))
	label.position = p + Vector2(-92, 28 if g < 0 else -61)
	if object.get("id") == "cabinet" and object.get("route") == "shortcut":
		label.position.y -= 78.0
	label.size = Vector2(184, 26)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", CREAM)
	label.add_theme_color_override("font_shadow_color", Color("241a2b"))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)
	var backing := StyleBoxFlat.new()
	backing.bg_color=Color("302535c9")
	backing.set_corner_radius_all(5)
	backing.content_margin_left=5;backing.content_margin_right=5
	label.add_theme_stylebox_override("normal",backing)
	if object.get("kind","") == "anchor" and is_instance_valid(game.get("station_ui")):
		label.position = p+Vector2(-16,23 if g < 0 else -47)
		label.size = Vector2(32,20)
		label.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = _short_caption(object)
	add_child(label)
	_labels[str(object.get("id", ""))] = label

func refresh_language() -> void:
	if is_instance_valid(player):
		_update_labels()
	queue_redraw()

func _short_caption(object: Dictionary) -> String:
	var kind := str(object.get("kind", "notice"))
	if object.get("toggle",false):
		var main_route := bool(game.flags.get(str(object.get("flag",object.get("id",""))),false))
		return WorldLocale.t("E 切换 · 主路" if main_route else "E 切换 · 支路")
	if object.has("sequence"):
		var index: int = (object.sequence as Array).find(str(object.get("flag",object.get("id",""))))
		return "%d / %d · %s" % [index + 1, object.sequence.size(), WorldLocale.t("顺序签入")]
	var names := {"permit":"E 领取许可", "lever":"E 拉闸", "soul":"魂锁", "sensor":"重力签入", "plate":"肉身工位", "anchor":"F 展开工作面", "exit":"E 下一张工单", "notice":"E 查看", "checkpoint":"暖灯存档点", "recall":"E 召回 Shift", "epilogue":"E 确认明日班表"}
	var caption := WorldLocale.t(str(object.get("label", names.get(kind, kind))))
	if kind in ["soul", "sensor", "plate"]:
		caption += " · " + str(object.get("id", ""))
	if kind == "anchor":
		caption += " " + str(object.get("id", ""))
	return caption

func _physics_process(delta: float) -> void:
	clock += delta
	_update_movers(delta)
	if not is_instance_valid(player):
		return
	camera.position.x = player.position.x
	_update_plates()
	_update_automatic_objects()
	_update_doors()
	if _maintenance_art != null:
		_maintenance_art.sync_power(game.flags.get("night_door",false),game.options.get("reduced_motion",false),delta)
	_check_hazards()
	_update_labels()
	queue_redraw()

func _motion_time() -> float:
	return 0.0 if game.options.get("reduced_motion",false) else clock

func _polished_opening() -> bool:
	return str(game.get("room_id")) in ["H0", "G1"]

func _update_labels() -> void:
	var opening := _polished_opening()
	var station_hud := is_instance_valid(game.get("station_ui"))
	var active_target: String = game.station_ui.active_target_id if station_hud else ""
	var focused := nearest_interaction() if opening else {}
	for object in objects:
		var id: String=str(object.get("id",""))
		if not _labels.has(id): continue
		var label: Label=_labels[id]
		var kind: String=str(object.get("kind",""))
		var done: bool=bool(game.flags.get(str(object.get("flag",id)),false))
		if kind=="plate": done=held_flags.has(str(object.get("flag",id)))
		if kind=="permit": done=game.can_use(str(object.get("ability","")))
		var near: bool=player.position.distance_to(vector(object.pos))<float(object.get("radius",42))
		if station_hud:
			label.visible = (near and kind in ["soul","sensor","plate","checkpoint"]) or object.has("sequence") or (kind == "anchor" and id != active_target)
		elif opening:
			# Match the exact object E will interact with. Mechanism markers retain their own identification.
			var passive := kind in ["soul", "sensor", "plate", "checkpoint"]
			label.visible = (passive and near) or (not passive and not focused.is_empty() and id == str(focused.get("id","")))
			near = label.visible
		label.text=("✓ " if done and kind in ["soul","sensor","permit"] else "")+_short_caption(object)
		if station_hud and kind == "anchor":
			label.text = id
		label.modulate=MINT if done else (CREAM if _requirements_met(object) else Color("a593a7"))
		label.add_theme_font_size_override("font_size",15 if near else 14)

func _update_movers(delta: float) -> void:
	for mover in movers:
		mover["clock"] = float(mover["clock"]) + delta
		var data: Dictionary = mover["data"]
		var duration := maxf(float(data.get("duration", 3.0)), 0.25)
		var pause_time := maxf(float(data.get("pause", 1.5)), 0.0)
		var phase := fmod(float(mover["clock"]), (duration + pause_time) * 2.0)
		var amount := 0.0
		if phase < pause_time:
			amount = 0.0
		elif phase < pause_time + duration:
			amount = (phase - pause_time) / duration
		elif phase < 2.0 * pause_time + duration:
			amount = 1.0
		else:
			amount = 1.0 - (phase - 2.0 * pause_time - duration) / duration
		mover["body"].position = (mover["start"] as Vector2).lerp(mover["end"], amount)

func _update_plates() -> void:
	held_flags.clear()
	var body_pos: Vector2 = player.body_position()
	for object in objects:
		if str(object.get("kind", "")) != "plate":
			continue
		var p := vector(object["pos"])
		var radius := float(object.get("radius", 42.0))
		var g_ok: bool = not object.has("gravity") or is_equal_approx(float(object["gravity"]), player.body_gravity())
		var supported: bool = player.ghost or player.is_on_floor()
		if supported and absf(body_pos.y-p.y) < 14.0 and body_pos.distance_to(p) < radius and g_ok and _has_clear_reach(body_pos, p, false):
			held_flags[str(object.get("flag", object.get("id", "")))] = true

func _requirements_met(object: Dictionary) -> bool:
	return Rules.satisfied(game,object,held_flags)

func _update_automatic_objects() -> void:
	for object in objects:
		var kind := str(object.get("kind", ""))
		if kind not in ["sensor", "soul", "checkpoint"]:
			continue
		if not _requirements_met(object):
			continue
		var pos := vector(object["pos"])
		var radius := float(object.get("radius", 42.0))
		if player.position.distance_to(pos) > radius:
			continue
		if not _has_clear_reach(player.position, pos, player.ghost):
			continue
		if kind == "soul":
			if player.ghost:
				_activate(object)
		elif not player.ghost:
			var g_ok: bool = not object.has("gravity") or is_equal_approx(float(object["gravity"]), player.gravity_sign)
			if not g_ok:
				continue
			if kind == "sensor":
				if player.is_on_floor():
					_activate(object)
			elif kind == "checkpoint" and player.is_on_floor():
				game.checkpoint_reached(object, mode_name)

func _activate(object: Dictionary) -> void:
	var flag := str(object.get("flag", object.get("id", "")))
	if object.has("sequence"):
		game.advance_sequence(object.sequence,flag,str(object.get("sequence_done","sequence_complete")))
		return
	if object.get("toggle",false):
		game.toggle_flag(flag)
		return
	if flag.is_empty() or bool(game.flags.get(flag, false)):
		return
	game.activate_flag(flag)
	if not str(object.get("text", "")).is_empty():
		game.notice(str(object["text"]))

func _update_doors() -> void:
	for door in doors:
		var data: Dictionary = door["data"]
		var opened: bool = Rules.gate_open(game,data,held_flags)
		if opened != bool(door["open"]):
			door["open"] = opened
			door["body"].collision_layer = 0 if opened else 1
			var shape: CollisionShape2D = door["body"].get_child(0)
			shape.set_deferred("disabled", opened)

func _check_hazards() -> void:
	var body_pos: Vector2 = player.body_position()
	var body_rect := Rect2(body_pos - Vector2(14, 16), Vector2(28, 32))
	if not bounds.grow(48).has_point(body_pos):
		game.request_respawn("越过维修边界，返回最近安全工位。")
		return
	for hazard in layout.get("hazards", []):
		if not Rules.hazard_active(hazard,clock): continue
		if rect(hazard["rect"]).intersects(body_rect):
			game.request_respawn("碰到断路带，返回最近安全工位。")
			return

func _has_clear_reach(from: Vector2, to: Vector2, soul_actor: bool) -> bool:
	if from.distance_squared_to(to) < 1.0:
		return true
	var query := PhysicsRayQueryParameters2D.create(from, to, 9 if soul_actor else 5)
	query.exclude = [player.get_rid()]
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	return hit.is_empty()

func nearest_interaction() -> Dictionary:
	if not is_instance_valid(player) or player.ghost:
		return {}
	var best: Dictionary = {}
	var best_score := INF
	for object in objects:
		var kind := str(object.get("kind", ""))
		if kind not in ["permit", "lever", "anchor", "exit", "notice", "recall", "epilogue"]:
			continue
		var p := vector(object["pos"])
		var distance := player.position.distance_to(p)
		if distance > float(object.get("radius", 42.0)) or not _has_clear_reach(player.position, p, false):
			continue
		if object.has("gravity") and not is_equal_approx(float(object["gravity"]), player.gravity_sign):
			continue
		var score := distance
		if kind in ["exit", "recall", "epilogue", "permit"]:
			score -= 25.0
		elif kind == "lever":
			score -= 12.0
		elif kind == "anchor":
			score += 60.0
		elif kind == "notice":
			score += 30.0
		if score < best_score:
			best = object
			best_score = score
	return best

func nearest_anchor() -> Dictionary:
	if not is_instance_valid(player) or player.ghost:
		return {}
	var best: Dictionary = {}
	var best_distance := INF
	for object in objects:
		if str(object.get("kind", "")) != "anchor" or not _requirements_met(object):
			continue
		var p := vector(object["pos"])
		var distance := player.position.distance_to(p)
		if distance > float(object.get("radius",42.0)) or distance >= best_distance:
			continue
		if object.has("gravity") and not is_equal_approx(float(object["gravity"]),player.gravity_sign):
			continue
		if _has_clear_reach(player.position,p,false):
			best=object
			best_distance=distance
	return best

func try_interact() -> void:
	if player.ghost:
		game.notice("灵魂只能接触眼形魂锁；按 Q 回身再交付工单。")
		return
	var object := nearest_interaction()
	if object.is_empty():
		return
	if not _requirements_met(object):
		game.notice(Rules.missing_description(game,object,held_flags,false), Rules.missing_description(game,object,held_flags))
		return
	if object.has("route") and game.has_method("interact_route"):
		game.interact_route(object)
		return
	match str(object.get("kind", "")):
		"permit":
			game.grant_ability(str(object.get("ability", "")))
			game.notice(str(object.get("text", "许可已签发，请试试新的工作方法。")))
		"lever":
			_activate(object)
		"anchor":
			game.notice("落稳锚点后按 F，进入装置的另一个工作面。")
		"exit":
			game.complete_level()
		"notice":
			game.notice(str(object.get("text", "")))
			if object.has("flag"):
				_activate(object)
		"recall":
			game.finish_recall()
		"epilogue":
			game.finish_campaign()

func get_context_hint() -> String:
	if not is_instance_valid(player):
		return ""
	if player.ghost:
		return WorldLocale.t("WASD 控制灵魂 · Q 回到原身体 · 只能穿过紫线玻璃")
	var object := nearest_interaction()
	if not object.is_empty():
		return _short_caption(object)
	if game.can_use("gravity"):
		var gravity_hint := WorldLocale.t("A/D 移动 · Space 跳跃 · G 翻转" if player.flip_ready else "A/D 移动 · Space 跳跃 · G 落稳后恢复")
		return gravity_hint + (WorldLocale.t(" · Q 出窍") if game.can_use("spirit") else "")
	return WorldLocale.t("A/D 移动 · Space 跳跃 · 靠近工单按 E")

func player_status() -> Dictionary:
	if not is_instance_valid(player):
		return {"ghost":false,"gravity":1,"flip_ready":true,"time_left":7.0,"distance_ratio":0.0}
	return {"ghost":player.ghost,"gravity":player.gravity_sign,"flip_ready":player.flip_ready,"time_left":maxf(0,7.0-player.ghost_age),"distance_ratio":player.position.distance_to(player.shell)/360.0 if player.ghost else 0.0}

func capture_view(path: String) -> void:
	get_viewport().get_texture().get_image().save_png(path)

func _draw() -> void:
	# Split the established illustration at its actual walkable rail and
	# floor, then repeat only the background composition for wide rooms.
	var texture_size := WorkshopArt.get_size()
	var rail_y := 239.0 / 941.0 * texture_size.y
	var floor_y := 765.0 / 941.0 * texture_size.y
	var left := floorf(bounds.position.x / 1280.0) * 1280.0
	var end_x := maxf(bounds.end.x, left + 1280)
	var x := left
	while x < end_x:
		if backdrop != null:
			var height: float = 1280*backdrop.get_height()/float(backdrop.get_width())
			draw_rect(Rect2(x,0,1280,720),Color("211627"))
			draw_texture_rect(backdrop,Rect2(x,(720-height)*0.5,1280,height),false)
		else:
			draw_texture_rect_region(WorkshopArt, Rect2(x, 0, 1280, 140), Rect2(0,0,texture_size.x,rail_y))
			draw_texture_rect_region(WorkshopArt, Rect2(x,140,1280,480),Rect2(0,rail_y,texture_size.x,floor_y-rail_y))
			draw_texture_rect_region(WorkshopArt, Rect2(x,620,1280,100),Rect2(0,floor_y,texture_size.x,texture_size.y-floor_y))
		draw_rect(Rect2(x,140,1280,480),Color(0.15,0.08,0.15,0.35))
		if _freight_scene:
			_map_props.darken_background_cage(self,x)
		x += 1280
	if _archive_window:
		_map_props.draw_archive_cabinet(self,Vector2(724,337),game.unlocked_shortcuts.has("D3"))
	_draw_scenery()
	_draw_wires()
	for item in layout.get("platforms", []):
		_draw_wood(rect(item["rect"]), false)
	for item in layout.get("glass", []):
		_draw_glass(rect(item["rect"]))
	for item in layout.get("soul_walls", []):
		var r := rect(item.rect)
		draw_rect(r,Color(0.38,0.64,0.66,0.2))
		draw_rect(r,Color("a8d8d0"),false,2)
		for y in range(int(r.position.y)+8,int(r.end.y),22):
			draw_line(Vector2(r.position.x,y),Vector2(r.end.x,y+10),Color("8bbab5"),1)
		draw_string(ThemeDB.fallback_font,r.get_center()+Vector2(-20,0),WorldLocale.t("魂封"),HORIZONTAL_ALIGNMENT_LEFT,-1,14,CREAM)
	for mover in movers:
		if _freight_scene:
			_map_props.draw_freight_track(self,mover.start,mover.end)
		else:
			draw_line(mover["start"],mover["end"],Color(0.8,0.65,0.4,0.7),3)
			draw_circle(mover["start"],5,GOLD)
			draw_circle(mover["end"],5,GOLD)
			var r := Rect2(mover["body"].position-mover["size"]*0.5,mover["size"])
			_draw_wood(r,true)
	for door in doors:
		_draw_door(door)
	for hazard in layout.get("hazards", []):
		if Rules.hazard_active(hazard,clock): _draw_hazard(rect(hazard["rect"]))
		else:
			var r := rect(hazard.rect)
			draw_rect(r,Color(0.21,0.39,0.38,0.12))
			draw_rect(r,MINT,false,1)
			draw_line(r.position,r.position+Vector2(r.size.x,0),MINT,2)
			draw_string(ThemeDB.fallback_font,r.get_center()+Vector2(-32,0),WorldLocale.pick("休止 %.1f", "Idle %.1f") % Rules.hazard_remaining(hazard,clock),HORIZONTAL_ALIGNMENT_LEFT,-1,15,MINT)
	if _freight_scene:
		for mover in movers:
			var deck := Rect2(mover.body.position-mover.size*0.5,mover.size)
			_map_props.draw_freight_deck(self,deck)
	var focus_id := str(nearest_interaction().get("id","")) if _polished_opening() or is_instance_valid(game.get("station_ui")) else ""
	for object in objects:
		_draw_object(object,focus_id)
	if is_instance_valid(player) and str(game.get("room_id")) == "H0" and not game.seals.get("gravity",false):
		_draw_first_work_order()

func _draw_first_work_order() -> void:
	var target_id := "west" if game.completed_sections.get("P00",false) else "night_door"
	for object in objects:
		if str(object.get("id","")) != target_id:
			continue
		var p := vector(object.pos)
		var pulse := 0.72+0.16*sin(_motion_time()*3.1)
		var lamp := p+Vector2(0,-101 if target_id == "west" else -70)
		draw_circle(lamp,12.0,Color(GOLD,pulse*0.23))
		draw_circle(lamp,4.0,Color(CREAM,pulse))
		draw_line(lamp+Vector2(-8,9),lamp+Vector2(8,9),Color(GOLD,pulse*0.66),2.0,true)
		break

func _draw_scenery() -> void:
	var theme: int = int(layout.get("theme",0))
	var variant: int = int(layout.get("variant",0))
	var colors: Array = [Color("6c677e"),Color("ac6841"),Color("527e8a"),Color("735d91"),Color("b19d75"),Color("9a7f59")]
	var tint: Color = colors[clampi(theme,0,5)]
	var spacing: int = 220+(variant%4)*35
	for px in range(100+variant%3*50,int(bounds.end.x),spacing):
		var base := Vector2(px,280+(variant%4)*38)
		match theme:
			0:
				draw_rect(Rect2(base-Vector2(50,100),Vector2(100,215)),Color(tint,0.16),true)
				for k in range(5): draw_line(base+Vector2(k*17-40,-95),base+Vector2(k*17-66,102),Color(tint,0.35),1)
			1:
				draw_polyline(PackedVector2Array([base+Vector2(-75,-105),base+Vector2(0,-105),base+Vector2(0,90),base+Vector2(75,90)]),Color(tint,0.3),9)
				draw_circle(base+Vector2(0,65),26,Color(tint,0.13))
			2:
				draw_rect(Rect2(base-Vector2(65,90),Vector2(130,180)),Color(tint,0.25),false,3)
				draw_line(base+Vector2(0,-90),base+Vector2(0,90),Color(tint,0.3),2)
			3:
				for k in range(4): draw_arc(base+Vector2(k*10,0),70+k*13,0.3,2.8,24,Color(tint,0.28),3)
			4:
				for k in range(7): draw_rect(Rect2(base+Vector2(-60+k*18,-70+(k%2)*16),Vector2(14,155)),Color(tint,0.22),false,2)
			5:
				for k in range(4):
					draw_line(base+Vector2(-65,k*30-70),base+Vector2(65,k*30-70),Color(tint,0.3),3)
					draw_circle(base+Vector2(65,k*30-70),6,Color(tint,0.3))
	var caption: String = str(layout.get("landmark",""))
	if not caption.is_empty(): draw_string(ThemeDB.fallback_font,Vector2(74,220),WorldLocale.t(caption),HORIZONTAL_ALIGNMENT_LEFT,-1,24,Color(tint,0.72))

func _draw_wood(r: Rect2, moving: bool) -> void:
	if _maintenance_art != null and not moving:
		_maintenance_art.draw_station_beam(self,r)
		return
	if _polished_opening() and not moving:
		_draw_opening_rail(r)
		return
	var palettes: Array = [Color("544655"),Color("75503d"),Color("3c5860"),Color("514461"),Color("7d6a4e"),Color("665140")]
	var base: Color = palettes[clampi(int(layout.get("theme",0)),0,5)]
	draw_rect(r,base.darkened(0.25) if not moving else Color("754d3c"))
	draw_rect(r.grow(-3),base if not moving else Color("a77a4d"))
	draw_rect(r,false_color(),false,2.0)
	draw_line(r.position+Vector2(0,3),r.position+Vector2(r.size.x,3),GOLD,3)
	draw_line(r.position+Vector2(0,r.size.y-3),r.end-Vector2(0,3),Color("ac7a49"),2)
	var x := r.position.x + 30
	while x < r.end.x:
		draw_line(Vector2(x,r.position.y+8),Vector2(x+12,minf(r.end.y-5,r.position.y+10)),Color(0.88,0.67,0.42,0.22),1)
		if r.size.y >= 16:
			draw_circle(Vector2(x,r.position.y+8),2,Color("c79a5e"))
		x+=80
	if r.size.x < 80 and r.size.y > 150:
		for y in range(int(r.position.y)+30,int(r.end.y),70):
			draw_line(Vector2(r.position.x+8,y),Vector2(r.end.x-8,y),Color("a27951"),1)

func _draw_opening_rail(r: Rect2) -> void:
	var wall := r.size.y > r.size.x
	draw_rect(r, Color("251a2b"))
	draw_rect(r.grow(-3.0), Color("3e2d39"))
	if wall or r.size.y < 12.0:
		draw_rect(r, Color("836044"), false, 2.0)
		return
	var rail_y := r.position.y + 3.0
	draw_line(Vector2(r.position.x, rail_y), Vector2(r.end.x, rail_y), Color("d6b17b"), 3.0)
	draw_line(Vector2(r.position.x, rail_y + 4.0), Vector2(r.end.x, rail_y + 4.0), Color("7c5542"), 2.0)
	if r.position.y < 400.0:
		draw_line(Vector2(r.position.x, r.end.y - 2.0), Vector2(r.end.x, r.end.y - 2.0), Color("d6b17b"), 3.0)
	var panel_height := r.size.y - 14.0
	if panel_height < 7.0:
		return
	var left := r.position.x + 8.0
	while left + 30.0 < r.end.x:
		var width := minf(126.0, r.end.x - left - 7.0)
		var panel := Rect2(left, rail_y + 6.0, width, panel_height)
		draw_rect(panel, Color("302333"))
		draw_line(panel.position, panel.position + Vector2(panel.size.x, 0.0), Color("564052"))
		for screw_x in [panel.position.x + 6.0, panel.end.x - 6.0]:
			var screw := Vector2(screw_x, panel.get_center().y)
			draw_circle(screw, 2.4, Color("92694d"), true, -1.0, true)
			draw_line(screw - Vector2(1.5, 0.5), screw + Vector2(1.5, 0.5), Color("382838"), 1.0, true)
		left += 136.0

func false_color() -> Color:
	return Color("bc955f")

func _draw_glass(r: Rect2) -> void:
	draw_rect(r,Color(0.61,0.43,0.73,0.18))
	draw_rect(r,Color("a980b6"),false,2)
	if r.size.x < r.size.y:
		for y in range(int(r.position.y)+7,int(r.end.y)-5,14):
			draw_line(Vector2(r.get_center().x,y),Vector2(r.get_center().x,y+6),SOUL,2)
	else:
		for x in range(int(r.position.x)+7,int(r.end.x)-5,14):
			draw_line(Vector2(x,r.get_center().y),Vector2(x+6,r.get_center().y),SOUL,2)

func _draw_door(door: Dictionary) -> void:
	var r := rect(door["data"]["rect"])
	if door.data.get("id") == "sealed_cabinet":
		if _maintenance_art != null:
			_maintenance_art.draw_cabinet(self,r,bool(door.open))
		else:
			_draw_mail_cabinet(r,bool(door.open))
		return
	if door.data.get("id") == "soul_hatch":
		if _maintenance_art != null:
			_maintenance_art.draw_soul_grille(self,r,bool(door.open))
		else:
			_draw_soul_hatch(r,bool(door.open))
		return
	if door.data.get("id") == "wind_hatch":
		for x in [r.position.x+4.0,r.end.x-4.0]:
			draw_line(Vector2(x,140.0),Vector2(x,r.position.y),Color("4a3b43"),4.0,true)
		HubMaintenanceArt.draw_ceiling_hatch(self,r,bool(door.open),true)
		return
	var tint: Color=MINT if bool(door["open"]) else GOLD
	draw_circle(r.position+Vector2(r.size.x*0.5,-7),5,tint)
	if door["data"].has("requires_not"):
		draw_line(r.position+Vector2(-6,10),r.position+Vector2(r.size.x+6,10),SOUL,3)
	if bool(door["open"]):
		draw_rect(r,Color(0.6,0.78,0.65,0.06))
		draw_line(r.position,r.position+Vector2(r.size.x,0),MINT,3)
		draw_line(r.end-Vector2(r.size.x,0),r.end,MINT,3)
		return
	draw_rect(r,Color("3a293b"))
	draw_rect(r.grow(-4),Color("765444"))
	draw_rect(r,GOLD,false,3)
	for y in range(int(r.position.y)+16,int(r.end.y),24):
		draw_line(Vector2(r.position.x+6,y),Vector2(r.end.x-6,y),Color("bc8d50"),2)
	draw_circle(r.get_center(),minf(r.size.x*0.25,9.0),Color("eed2a1"))

func _draw_mail_cabinet(panel: Rect2, opened: bool) -> void:
	var brass := Color("d4a36a")
	var rim := Rect2(panel.position-Vector2(6,7), panel.size+Vector2(12,40))
	draw_rect(rim.grow(3), Color("211627"))
	draw_rect(rim, Color("4a3237"))
	draw_rect(rim, brass, false, 2.0)
	draw_rect(Rect2(panel.position, panel.size+Vector2(0,27)), Color("211627") if opened else Color("69473b"))
	var ledger := panel.position+Vector2(12,23)
	if opened:
		draw_colored_polygon(PackedVector2Array([panel.position, panel.position+Vector2(-18,10), panel.position+Vector2(-18,107), panel.position+Vector2(0,108)]), Color("69473b"))
		draw_line(panel.position+Vector2(-18,10), panel.position+Vector2(-18,107), brass, 2.0)
		var arrow := panel.get_center()+Vector2(0,12)
		draw_polyline(PackedVector2Array([arrow+Vector2(-13,0),arrow+Vector2(12,0),arrow+Vector2(5,-7),arrow+Vector2(12,0),arrow+Vector2(5,7)]), CREAM, 2.5, true)
	else:
		for y in [37,68,93]:
			draw_line(panel.position+Vector2(7,y), panel.position+Vector2(79,y), Color("4a3237"), 2.0)
		draw_rect(Rect2(panel.position+Vector2(30,48),Vector2(26,16)),Color("493039"))
		draw_rect(Rect2(panel.position+Vector2(30,48),Vector2(26,16)),brass,false,2.0)
		draw_line(panel.position+Vector2(38,56),panel.position+Vector2(48,56),CREAM,2.0)
	for y in [18,78]:
		draw_rect(Rect2(panel.position+Vector2(-5,y),Vector2(12,12)),brass)
		draw_circle(panel.position+Vector2(1,y+6),2.0,Color("211627"))
	draw_colored_polygon(PackedVector2Array([ledger,ledger+Vector2(53,0),ledger+Vector2(71,-7),ledger+Vector2(68,15),ledger+Vector2(53,9),ledger+Vector2(0,9)]),CREAM)
	draw_line(ledger+Vector2(22,4),ledger+Vector2(48,4),Color("977d59"),1.0)

func _draw_soul_hatch(panel: Rect2, opened: bool) -> void:
	var center := panel.get_center()
	var frame := Rect2(panel.position, panel.size + Vector2(0,43))
	draw_rect(frame.grow(4), PLUM)
	draw_rect(frame,Color("211627"))
	draw_rect(frame,GOLD,false,2.0)
	draw_line(frame.position+Vector2(7,45),frame.end-Vector2(7,frame.size.y-45),SOUL,2.0)
	for x in [8,19,30]:
		draw_line(Vector2(center.x-x,center.y-22),Vector2(center.x-x,center.y+32),Color("bca4d4"),2.0)
		if not opened:
			draw_line(Vector2(center.x+x,center.y-22),Vector2(center.x+x,center.y+32),Color("bca4d4"),2.0)
	var clasp := center + Vector2(0,13)
	if opened:
		draw_polyline(PackedVector2Array([clasp,clasp+Vector2(22,0),clasp+Vector2(16,-5),clasp+Vector2(22,0),clasp+Vector2(16,5)]),CREAM,2.5,true)
	else:
		draw_colored_polygon(PackedVector2Array([clasp+Vector2(0,-10),clasp+Vector2(10,0),clasp+Vector2(0,10),clasp+Vector2(-10,0)]),Color("bca4d4"))
		draw_circle(clasp,3.0,PLUM)

func _draw_hazard(r: Rect2) -> void:
	if r.size.y>100:
		draw_rect(r,Color(0.72,0.22,0.24,0.2))
		draw_rect(r,Color("ee9a78"),false,1)
		for x in range(int(r.position.x)+5,int(r.end.x),14):
			var wave: float = sin(_motion_time()*6+x)*4
			draw_polyline(PackedVector2Array([Vector2(x,r.end.y),Vector2(x+wave,r.get_center().y),Vector2(x,r.position.y)]),Color(0.94,0.55,0.43,0.65),2)
		draw_string(ThemeDB.fallback_font,r.get_center()+Vector2(-28,0),WorldLocale.t("喷流"),HORIZONTAL_ALIGNMENT_LEFT,-1,15,CREAM)
		return
	draw_rect(r,Color("692c41"))
	draw_line(r.position,r.position+Vector2(r.size.x,0),Color("f28b79"),3)
	for x in range(int(r.position.x),int(r.end.x),18):
		var points:=PackedVector2Array([Vector2(x,r.position.y+3),Vector2(x+8,r.position.y-7),Vector2(x+16,r.position.y+3)])
		draw_polyline(points,Color("ee9a78"),2)

func _draw_wires() -> void:
	var source_positions: Dictionary = {}
	for object in objects:
		source_positions[str(object.get("flag",object.get("id","")))] = vector(object["pos"])
		if object.has("sequence_done") and str(object.get("flag",object.get("id","")))==str(object.sequence[-1]):
			source_positions[str(object.sequence_done)] = vector(object.pos)
	for object in objects:
		if object.has("sequence"):
			var order: Array = object.sequence
			var index: int = order.find(str(object.get("flag",object.get("id",""))))
			if index>0 and source_positions.has(str(order[index-1])):
				draw_line(source_positions[str(order[index-1])],vector(object.pos),Color(0.78,0.67,0.92,0.5),2)
	for door in layout.get("doors",[]):
		var target := rect(door["rect"]).get_center()
		for flag in door.get("requires",[])+door.get("requires_not",[]):
			if source_positions.has(str(flag)):
				var start: Vector2=source_positions[str(flag)]
				var light: bool=bool(game.flags.get(str(flag),false))
				if flag in door.get("requires_not",[]): light=not light
				var elbow := Vector2(target.x,start.y)
				var color := Color(0.62,0.81,0.65,0.8) if light else Color(0.75,0.54,0.31,0.52)
				draw_polyline(PackedVector2Array([start,elbow,target]),color,2)
				if light and not game.options.get("reduced_motion",false):
					var progress: float=fmod(clock*0.55,1)
					var point: Vector2=start.lerp(elbow,progress*2) if progress<0.5 else elbow.lerp(target,(progress-0.5)*2)
					draw_circle(point,3,MINT)
	for object in objects:
		for held in object.get("requires_held",[]):
			if source_positions.has(str(held)):
				var start: Vector2=source_positions[str(held)]
				var target:=vector(object["pos"])
				var color:=Color(0.8,0.66,1,0.85) if held_flags.has(str(held)) else Color(0.6,0.44,0.7,0.45)
				draw_line(start,target,color,2)

func _draw_object(object: Dictionary, focus_id: String) -> void:
	var kind := str(object.get("kind","notice"))
	if kind == "checkpoint":
		return
	var p := vector(object["pos"])
	var id := str(object.get("flag",object.get("id","")))
	if _maintenance_art != null:
		match id:
			"night_door":
				_maintenance_art.draw_switch(self,p+Vector2(0,20))
				return
			"west":
				_maintenance_art.draw_west_gate(self,p+Vector2(0,20))
				return
			"cabinet": return
			"h0_post":
				_maintenance_art.draw_post(self,p+Vector2(0,20))
				return
	if _map_props != null and _draw_map_prop(p,object):
		return
	var done: bool = bool(game.flags.get(id,false))
	var near := is_instance_valid(player) and player.position.distance_to(p)<float(object.get("radius",42))
	if (id == "night_door" and done) or (kind == "permit" and game.can_use(str(object.get("ability","")))):
		near = false
	var glow := 0.13 + (0.07 if near else 0.0)
	var t: float=_motion_time()
	var automatic := kind in ["soul","sensor"]
	var uses_focus := _polished_opening() or is_instance_valid(game.get("station_ui"))
	if near and kind not in ["checkpoint","plate"] and (not uses_focus or automatic or str(object.get("id","")) == focus_id):
		var selected: Color=SOUL if player.ghost else CREAM
		for corner in [Vector2(-1,-1),Vector2(1,-1),Vector2(-1,1),Vector2(1,1)]:
			var q: Vector2=p+corner*Vector2(32,35)
			draw_line(q,q-Vector2(corner.x*7,0),Color(selected,0.8),2)
			draw_line(q,q-Vector2(0,corner.y*7),Color(selected,0.8),2)
	if kind == "plate":
		var active:=held_flags.has(id)
		var g:=float(object.get("gravity",1))
		var baseline:=p+Vector2(0,17*g)
		draw_rect(Rect2(baseline-Vector2(27,3),Vector2(54,6)),MINT if active else GOLD)
		draw_rect(Rect2(baseline-Vector2(15,8*g),Vector2(30,5)),CREAM)
		for x in [-22,22]: draw_circle(baseline+Vector2(x,0),2,CREAM)
		var foot: Vector2=baseline-Vector2(0,13*g)
		draw_line(foot+Vector2(-9,0),foot+Vector2(-3,0),MINT if active else GOLD,3)
		draw_line(foot+Vector2(3,0),foot+Vector2(9,0),MINT if active else GOLD,3)
		if active: _draw_check(p-Vector2(0,13*g),MINT,0.5)
		return
	if object.has("route") and _draw_route_fixture(p, object):
		return
	if kind in ["exit","recall","epilogue"]:
		draw_circle(p,35,Color(0.84,0.65,0.35,glow))
		draw_rect(Rect2(p-Vector2(21,30),Vector2(42,57)),Color("513747"))
		draw_rect(Rect2(p-Vector2(21,30),Vector2(42,57)),GOLD,false,3)
		draw_arc(p-Vector2(0,26),21,PI,TAU,18,GOLD,3)
		draw_rect(Rect2(p-Vector2(14,23),Vector2(28,42)),Color("2c2737"))
		var ready: bool=_requirements_met(object) and (not object.has("route") or game.fixture_ready(object))
		if kind == "recall" and game.has_method("recall_ready"):
			ready = game.recall_ready()
		draw_circle(p-Vector2(0,29),4,MINT if ready else GOLD)
		if ready: draw_arc(p,32,0.3+t*0.5,1.9+t*0.5,20,Color(MINT,0.55),2)
		if not ready:
			var closed := Rect2(p+Vector2(-10,-6),Vector2(20,17))
			draw_arc(p-Vector2(0,6),6,PI,TAU,12,Color("eb5a64"),2)
			draw_rect(closed,Color("eb5a64"),false,2)
			return
		draw_line(p+Vector2(-9,-9),p+Vector2(9,-9),CREAM,3)
		draw_line(p+Vector2(4,-15),p+Vector2(11,-9),CREAM,3)
		draw_line(p+Vector2(4,-3),p+Vector2(11,-9),CREAM,3)
		return
	if kind == "anchor":
		draw_circle(p,30,Color(0.6,0.75,0.61,glow))
		draw_arc(p,23,0,TAU,32,MINT,3)
		draw_polyline(PackedVector2Array([p+Vector2(-13,0),p+Vector2(0,-11),p+Vector2(13,0),p+Vector2(0,11),p+Vector2(-13,0)]),CREAM,2)
		draw_polyline(PackedVector2Array([p+Vector2(-13,0),p+Vector2(-13,12),p+Vector2(0,23),p+Vector2(13,12),p+Vector2(13,0)]),MINT,2)
		draw_line(p,p+Vector2(0,22),MINT,2)
		draw_arc(p,28,t*0.45,t*0.45+PI*0.7,15,Color(CREAM,0.7),2)
		return
	if kind == "soul":
		var powered:=_requirements_met(object)
		var tint:=MINT if done else (SOUL if powered else Color("715e7e"))
		draw_circle(p,25+sin(t*2)*1.5,Color(tint,glow))
		draw_colored_polygon(PackedVector2Array([p+Vector2(-25,0),p+Vector2(-11,-14),p+Vector2(11,-14),p+Vector2(25,0),p+Vector2(11,14),p+Vector2(-11,14)]),PLUM)
		draw_polyline(PackedVector2Array([p+Vector2(-25,0),p+Vector2(-11,-14),p+Vector2(11,-14),p+Vector2(25,0),p+Vector2(11,14),p+Vector2(-11,14),p+Vector2(-25,0)]),tint,2)
		draw_arc(p,10,0,TAU,28,tint,2)
		draw_circle(p,4,tint)
		if done: _draw_check(p+Vector2(0,26),MINT,0.55)
		draw_line(p-Vector2(20,0),p-Vector2(10,0),tint,2)
		draw_line(p+Vector2(10,0),p+Vector2(20,0),tint,2)
		return
	if kind == "sensor":
		var g:=float(object.get("gravity",1))
		var tint:=MINT if done else GOLD
		draw_rect(Rect2(p-Vector2(19,23),Vector2(38,46)),PLUM)
		draw_rect(Rect2(p-Vector2(19,23),Vector2(38,46)),tint,false,2)
		for x in [-14,14]:
			for y in [-18,18]: draw_circle(p+Vector2(x,y),1.6,tint)
		draw_line(p-Vector2(0,10*g),p+Vector2(0,10*g),tint,3)
		draw_polyline(PackedVector2Array([p+Vector2(-8,3*g),p+Vector2(0,11*g),p+Vector2(8,3*g)]),tint,3)
		return
	if kind == "permit":
		draw_circle(p,32,Color(0.88,0.72,0.4,glow+0.03*sin(t*3)))
		draw_rect(Rect2(p-Vector2(20,22),Vector2(40,43)),CREAM)
		draw_rect(Rect2(p-Vector2(20,22),Vector2(40,43)),GOLD,false,2)
		draw_circle(p+Vector2(0,7),7,Color("a55b53"))
		draw_line(p+Vector2(-10,-13),p+Vector2(10,-13),GOLD,2)
		draw_line(p+Vector2(-10,-6),p+Vector2(5,-6),GOLD,1)
		draw_polyline(PackedVector2Array([p+Vector2(-5,13),p+Vector2(-7,25),p+Vector2(0,20),p+Vector2(6,25),p+Vector2(5,13)]),Color("b87365"),3)
		return
	if kind == "lever":
		draw_rect(Rect2(p-Vector2(15,20),Vector2(30,37)),PLUM)
		draw_rect(Rect2(p-Vector2(15,20),Vector2(30,37)),GOLD,false,2)
		draw_line(p+Vector2(0,9),p+Vector2(9,9) if done else p+Vector2(9,-13),MINT if done else CREAM,4)
		draw_circle(p+Vector2(9,9) if done else p+Vector2(9,-13),5,MINT if done else CREAM)
		for x in [-10,10]: draw_circle(p+Vector2(x,13),1.5,GOLD)
		draw_rect(Rect2(p+Vector2(-9,-16),Vector2(7,3)),MINT if done else GOLD)
		return
	draw_rect(Rect2(p-Vector2(16,21),Vector2(32,38)),CREAM)
	for y in [-10,-3,4]:
		draw_line(p+Vector2(-9,y),p+Vector2(9,y),Color("967650"),1)

func _draw_map_prop(p: Vector2, object: Dictionary) -> bool:
	match str(object.get("id","")):
		"final_lift":
			var stamps: Array[bool] = []
			for seal in ["gravity","spirit","dimension","overload","flight"]:
				stamps.append(game._has_seal(seal))
			_map_props.draw_lift(self,p+Vector2(0,20),game.fixture_ready(object),stamps)
		"north":
			_map_props.draw_north_vent(self,p,game.fixture_ready(object))
		"trial_chair":
			_map_props.draw_trial_chair(self,p+Vector2(0,20),game.fixture_ready(object))
		"trial_receipt":
			_map_props.draw_receipt_desk(self,p+Vector2(0,20),game.fixture_ready(object))
		_:
			return false
	return true

func _draw_route_fixture(p: Vector2, object: Dictionary) -> bool:
	var id := str(object.get("id",""))
	if id == "cabinet" and object.get("route") == "shortcut":
		return true
	if id in ["soul_return","s3_shortcut"]:
		return true
	if id in ["wind_cover","s2_cover"]:
		return true
	if id == "cloud_arrival":
		draw_arc(p+Vector2(0,-25),24.0,PI,TAU,32,Color("9ed0d2"),3.0,true)
		for x in [-19,0,19]:
			draw_line(p+Vector2(x,-25),p+Vector2(x,17),Color("d6b17b"),2.0,true)
		return true
	if id in ["top_run","g5_shortcut"]:
		HubMaintenanceArt.draw_ceiling_hatch(self,Rect2(p-Vector2(35,22),Vector2(70,51)),game.unlocked_shortcuts.has("G5"),false)
		return true
	match str(object.get("route","")):
		"tram":
			var ticket := Rect2(p+Vector2(-20,-18),Vector2(40,32))
			draw_rect(ticket,Color("302535"))
			draw_rect(ticket,GOLD,false,2)
			draw_line(p+Vector2(-13,-8),p+Vector2(13,-8),CREAM,3,true)
			for x in [-12,12]:
				draw_circle(p+Vector2(x,16),4,GOLD)
		"trial","receipt","east_notice","keepsake":
			draw_rect(Rect2(p+Vector2(-15,-21),Vector2(30,40)),CREAM)
			for y in [-12,-4,4]:
				draw_line(p+Vector2(-8,y),p+Vector2(8,y),Color("977d59"),2)
			draw_circle(p+Vector2(6,13),4,GOLD if game.fixture_ready(object) else Color("eb5a64"))
		_:
			return false
	return true

func _draw_check(p: Vector2,color: Color,s: float=1.0) -> void:
	draw_polyline(PackedVector2Array([p+Vector2(-8,0)*s,p+Vector2(-2,6)*s,p+Vector2(10,-7)*s]),color,3)
