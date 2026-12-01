extends Control

const Loc = preload("res://integration/loc.gd")

const Rooms = preload("res://integration/rooms.gd")
const HubArt = preload("res://campaign/hub_maintenance_art.gd")
const DispatchSkin = preload("res://integration/dispatch_skin.gd")
const FONT = preload("res://integration/fonts/ChillRoundF.ttf")
const PAPER := Color("f1e5ca")
const INK := Color("312336")
const BRASS := Color("977d59")
const PASSAGE := Color("715a51")
const OPEN := Color("376c67")
const STOP := Color("9b5759")
var game: Node
var clock := 0.0
var paper := DispatchSkin.surface(PAPER,BRASS,1)

func _process(delta: float) -> void:
	if not game.options.reduced_motion:
		clock += delta
		queue_redraw()

func _position(id: String) -> Vector2:
	var grid: Array = Rooms.ROOMS[id][1]
	return Vector2(size.x*0.5+size.x*0.084*int(grid[0]),175+49*int(grid[1]))

func _draw() -> void:
	if not is_instance_valid(game):
		return
	draw_style_box(paper,Rect2(Vector2.ZERO,size))
	draw_rect(Rect2(3,4,size.x-6,4),Color("f8edd6"))
	draw_rect(Rect2(3,size.y-6,size.x-6,3),Color("c7ac91"))
	draw_line(Vector2(20,13),Vector2(20,size.y-14),Color("bf8b7c84"),1)
	for x in range(30,int(size.x)-20,24):
		draw_line(Vector2(x,21),Vector2(x,size.y-87),Color(0.36,0.40,0.34,0.064))
	for y in range(22,int(size.y)-86,24):
		draw_line(Vector2(22,y),Vector2(size.x-22,y),Color(0.36,0.40,0.34,0.064))
	for i in range(35):
		var point := Vector2(24+float((i*173)%int(size.x-50)),12+float((i*131)%int(size.y-26)))
		draw_line(point,point+Vector2(4+float(i%4),0.4),Color("98644820"),1.0,true)
	if game.room_id == "H0" and game.visited_rooms.size() == 1 and is_instance_valid(game.world):
		_draw_hub_entry()
		_legend()
		return
	for chain in Rooms.CHAINS:
		for index in range(chain.size()-1):
			_route(chain[index],chain[index+1])
	_route("H0","K1")
	_flight_drop()
	for inner in Rooms.SHORTCUTS:
		_shortcut(inner,Rooms.SHORTCUTS[inner])
	for id in Rooms.ROOMS:
		if game.visited_rooms.has(id):
			_room(id)
	_local_fixtures()
	_legend()

func _hub_lane_x(x: float) -> float:
	return lerpf(85.0,size.x-54.0,clampf((x-game.world.bounds.position.x)/game.world.bounds.size.x,0.0,1.0))

func _draw_hub_entry() -> void:
	var y := 227.0
	var west_open: bool = game.map_passage_open("H0","G1")
	var west_tint := OPEN if west_open else STOP
	var lower_caption := Loc.t("已通电" if west_open else "未通电")
	draw_string(FONT,Vector2(32,53),Loc.t("大厅地面"),HORIZONTAL_ALIGNMENT_LEFT,-1,21,INK)
	draw_line(Vector2(52,y),Vector2(size.x-55.0,y),Color("ab967c"),8.0,true)
	for fixture in game.world.objects:
		var at := Vector2(_hub_lane_x(float(fixture.pos[0])),y)
		match str(fixture.id):
			"west":
				draw_line(Vector2(49,y),at,west_tint,3.5,true)
				if west_open:
					draw_polyline(PackedVector2Array([Vector2(60,y-7),Vector2(49,y),Vector2(60,y+7)]),west_tint,2.4,true)
				else:
					_blocked(at,Vector2.RIGHT)
				draw_string(FONT,at+Vector2(-40,66),Loc.t("西侧闸门"),HORIZONTAL_ALIGNMENT_LEFT,-1,17,INK)
				draw_string(FONT,at+Vector2(-40,90),lower_caption,HORIZONTAL_ALIGNMENT_LEFT,-1,15,west_tint)
			"night_door":
				_diamond(at,OPEN if west_open else PASSAGE,true)
				draw_string(FONT,at+Vector2(-40,42),Loc.t("拉闸工位"),HORIZONTAL_ALIGNMENT_LEFT,-1,17,INK)
			"cabinet":
				_prop_icon("cabinet",at,PASSAGE)
			"final_lift":
				_prop_icon("lift",at,PASSAGE)
	var actor: Vector2 = game.world.player.position
	var current_x := _hub_lane_x(actor.x)
	var p := Vector2(current_x,y-22.0)
	draw_line(p,p+Vector2(0,17),INK,1.5,true)
	draw_circle(p,10.0,PAPER)
	draw_arc(p,7.5,0.0,TAU,24,INK,1.8,true)
	draw_circle(p,3.0,INK,true,-1.0,true)
	draw_string(FONT,Vector2(clampf(current_x-39.0,33.0,size.x-128.0),y-48.0),Loc.t("你在这里"),HORIZONTAL_ALIGNMENT_LEFT,-1,19,INK)

func _room(id: String) -> void:
	var here := _position(id)
	var tint := Color(Rooms.COLORS[Rooms.ROOMS[id][2]])
	var body := Rect2(here-Vector2(32,16),Vector2(64,32))
	draw_rect(body.grow(2),PASSAGE)
	draw_rect(body,PAPER.lerp(tint,0.64))
	draw_rect(Rect2(body.position,Vector2(4,32)),tint.darkened(0.20))
	draw_string(FONT,here+Vector2(-23,6),id,HORIZONTAL_ALIGNMENT_LEFT,-1,16,INK)
	if game.unlocked_trams.has(id):
		_tram_icon(here+Vector2(16,8))
	if id == game.room_id:
		draw_rect(body.grow(5),INK,false,2.4)
		var alpha := 1.0 if game.options.reduced_motion else 0.8+0.2*sin(clock*4.0)
		draw_colored_polygon(PackedVector2Array([here+Vector2(-6,-32),here+Vector2(6,-32),here+Vector2(0,-23)]),Color(INK,alpha))

func _route(from: String, to: String) -> void:
	var from_known: bool = game.visited_rooms.has(from)
	var to_known: bool = game.visited_rooms.has(to)
	if not from_known and not to_known:
		return
	var a := _position(from)
	var b := _position(to)
	var open_from: bool = game.map_passage_open(from,to)
	var open_to: bool = game.map_passage_open(to,from)
	if from_known != to_known:
		var start := a if from_known else b
		var destination := b if from_known else a
		var edge := start + start.direction_to(destination)*48.0
		var traversable := open_from if from_known else open_to
		draw_dashed_line(start,edge,OPEN if traversable else PASSAGE,2.0,4.0)
		if traversable:
			draw_circle(edge,3.0,OPEN,false,1.3,true)
		else:
			_blocked(edge,start.direction_to(destination))
		return
	var open := open_to if game.room_id == to else (open_from if game.room_id == from else (open_from or open_to))
	var middle := Vector2(b.x,a.y)
	if from == "H0" and to == "FIN":
		middle = Vector2(a.x-39,a.y+20)
	var path := PackedVector2Array([a,middle,Vector2(middle.x,b.y),b])
	if open:
		draw_polyline(path,OPEN,2.35,true)
	else:
		for i in range(path.size()-1):
			draw_dashed_line(path[i],path[i+1],STOP,1.7,4.0)
		var point := a.lerp(b,0.5) if a.x == b.x or a.y == b.y else middle
		_blocked(point,a.direction_to(b))
	if from == "H0" and to in ["K1","FIN"]:
		var section := a.lerp(b,0.50) if to == "K1" else Vector2(middle.x,a.y).lerp(Vector2(middle.x,b.y),0.55)
		var glyph := section+Vector2(13,0)
		_prop_icon("vent" if to == "K1" else "lift",glyph,OPEN if open else STOP)

func _blocked(point: Vector2, direction: Vector2) -> void:
	var cross := direction.orthogonal()*6.0
	draw_circle(point,6.0,PAPER)
	draw_line(point-cross,point+cross,STOP,2.8,true)

func _flight_drop() -> void:
	if not game.visited_rooms.has("K5") or not game.visited_rooms.has("H0") or not game.map_passage_open("K5","H0"):
		return
	var crown := _position("K5") + Vector2(22,16)
	var lobby := _position("H0") + Vector2(22,-16)
	var shelf_y := lobby.y-17.0
	draw_polyline(PackedVector2Array([
		crown, Vector2(crown.x,shelf_y), Vector2(lobby.x,shelf_y), lobby
	]), OPEN, 2.35, true)
	draw_polyline(PackedVector2Array([
		lobby+Vector2(-5,-6), lobby, lobby+Vector2(5,-6)
	]),OPEN,2.35,true)


func _shortcut(from: String, to: String) -> void:
	if not game.visited_rooms.has(from) or not game.visited_rooms.has(to):
		return
	var a := _position(from)
	var b := _position(to)
	var lane_y := a.y
	match from:
		"G5":
			a.y -= 16.0
			b += Vector2(-25,-16)
			lane_y = a.y-21.0
		"S3":
			a.y += 16.0
			b += Vector2(25,16)
			lane_y = a.y+9.0
		"D3":
			a.y += 16.0
			b += Vector2(8,16)
			lane_y = a.y+10.0
		"K2":
			a.y += 16.0
			b += Vector2(6,-16)
			lane_y = a.y+14.0
		"K4":
			a += Vector2(6,16)
			b += Vector2(-15,-16)
			lane_y = a.y+30.0
	var corner := Vector2(a.x,lane_y)
	var bend := Vector2(b.x,lane_y)
	var opened: bool = game.unlocked_shortcuts.get(from,false)
	var tint := OPEN if opened else STOP
	var path := PackedVector2Array([a,corner,bend,b])
	var spot := corner.lerp(bend,0.53)
	if opened:
		draw_polyline(path,tint,2.25,true)
	else:
		for i in range(path.size()-1):
			draw_dashed_line(path[i],path[i+1],tint,1.6,4.0)
		_blocked(spot+corner.direction_to(bend)*20.0,corner.direction_to(bend))
	match from:
		"D3":
			_prop_icon("cabinet",spot,tint)
		"G5", "K2", "K4":
			draw_circle(spot,10.0,PAPER)
			HubArt.draw_roof_mark(self,spot,from != "G5",tint)
		_:
			_diamond(spot,tint,opened)


func _local_fixtures() -> void:
	if game.room_id == "G3" and game.section_id() == "G07":
		_prop_icon("trolley",Vector2(46,33),PASSAGE)
		draw_string(FONT,Vector2(61,39),Loc.t("移动车台"),HORIZONTAL_ALIGNMENT_LEFT,-1,15,INK)
	if game.room_id == "R0":
		_prop_icon("chair",Vector2(46,33),PASSAGE)
		draw_string(FONT,Vector2(61,39),Loc.t("接入椅"),HORIZONTAL_ALIGNMENT_LEFT,-1,15,INK)
		if not OS.has_feature("web") and not game.desktop_trial_attempt.is_empty():
			var receipt_x := 171.0 if Loc.is_en() else 141.0
			_prop_icon("receipt",Vector2(receipt_x,33),PASSAGE)
			draw_string(FONT,Vector2(receipt_x+15,39),Loc.t("旧战绩"),HORIZONTAL_ALIGNMENT_LEFT,-1,15,INK)

func _prop_icon(kind: String, p: Vector2, tint: Color) -> void:
	match kind:
		"cabinet":
			draw_rect(Rect2(p-Vector2(6,9),Vector2(12,18)),PAPER)
			draw_rect(Rect2(p-Vector2(6,9),Vector2(12,18)),tint,false,1.5)
			for y in [-5.0,0.0,5.0]:
				draw_line(p+Vector2(-3,y),p+Vector2(3,y),tint,1.4)
		"lift":
			draw_rect(Rect2(p-Vector2(7,9),Vector2(14,18)),PAPER)
			draw_rect(Rect2(p-Vector2(7,9),Vector2(14,18)),tint,false,1.5)
			draw_line(p-Vector2(0,4),p+Vector2(0,8),tint,1.3)
			draw_line(p-Vector2(5,4),p+Vector2(5,-4),tint,1.25)
			for x in [-4.0,0.0,4.0]:
				draw_circle(p+Vector2(x,-6),0.75,tint,true,-1,true)
		"vent":
			draw_rect(Rect2(p-Vector2(8,7),Vector2(16,14)),PAPER)
			draw_rect(Rect2(p-Vector2(8,7),Vector2(16,14)),tint,false,1.5)
			for x in [-4.0,0.0,4.0]:
				draw_line(p+Vector2(x,-4),p+Vector2(x,4),tint,1.25)
		"trolley":
			draw_line(p-Vector2(9,4),p+Vector2(9,-4),tint,2.2)
			draw_line(p-Vector2(7,0),p+Vector2(7,0),tint,1.4)
			draw_circle(p+Vector2(-5,4),2.1,tint)
			draw_circle(p+Vector2(5,4),2.1,tint)
		"chair":
			draw_polyline(PackedVector2Array([p+Vector2(-7,-7),p+Vector2(-4,0),p+Vector2(6,0)]),tint,2.3,true)
			draw_line(p+Vector2(-3,0),p+Vector2(-5,6),tint,1.5,true)
			draw_line(p+Vector2(4,0),p+Vector2(6,6),tint,1.5,true)
		"receipt":
			draw_line(p+Vector2(-8,0),p+Vector2(8,0),tint,2.1,true)
			draw_line(p+Vector2(-6,1),p+Vector2(-6,7),tint,1.45)
			draw_line(p+Vector2(6,1),p+Vector2(6,7),tint,1.45)
			draw_rect(Rect2(p-Vector2(4,6),Vector2(8,5)),tint,false,1.2)

func _diamond(at: Vector2, tint: Color, filled: bool) -> void:
	var shape := PackedVector2Array([at+Vector2(0,-6),at+Vector2(6,0),at+Vector2(0,6),at+Vector2(-6,0)])
	draw_colored_polygon(shape,tint if filled else PAPER)
	shape.append(shape[0])
	draw_polyline(shape,tint,1.6,true)

func _legend() -> void:
	var y := size.y-70.0
	draw_line(Vector2(25,y),Vector2(size.x-25,y),Color("b7a48d"))
	y += 33.0
	draw_line(Vector2(32,y),Vector2(58,y),OPEN,2.5,true)
	draw_dashed_line(Vector2(138,y),Vector2(166,y),PASSAGE,1.8,4.0)
	_blocked(Vector2(272,y),Vector2.RIGHT)
	_diamond(Vector2(383,y),OPEN,true)
	_tram_icon(Vector2(495,y))
	for item in [[67,"可通"],[176,"未探索"],[286,"封闭"],[397,"近路"],[509,"邮车"]]:
		draw_string(FONT,Vector2(item[0],y+6),Loc.t(item[1]),HORIZONTAL_ALIGNMENT_LEFT,-1,16,INK)

func _tram_icon(at: Vector2) -> void:
	draw_rect(Rect2(at-Vector2(6,4),Vector2(12,7)),INK,false,1.2)
	draw_circle(at+Vector2(-3,4),1.5,INK)
	draw_circle(at+Vector2(3,4),1.5,INK)
