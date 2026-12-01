extends RefCounted

const CABINET = preload("res://art/h0-repair-station/mail-cabinet.png")
const CABINET_NUMBER := Rect2(52,8,40,16)
const INK := Color("241b24")
const BRASS := Color("bc9165")
const LIGHT := Color("e5c69c")
const WOOD := Color("715044")
const PAPER := Color("dec7a4")

var cage_shadow: GradientTexture2D

func darken_background_cage(canvas: CanvasItem, tile_x: float) -> void:
	if cage_shadow == null:
		var wash := Gradient.new()
		wash.offsets = PackedFloat32Array([0.0,0.46,0.72,1.0])
		wash.colors = PackedColorArray([Color("241d2bd6"),Color("241d2bbd"),Color("241d2b82"),Color("241d2b00")])
		cage_shadow = GradientTexture2D.new()
		cage_shadow.gradient = wash
		cage_shadow.fill = GradientTexture2D.FILL_RADIAL
		cage_shadow.fill_from = Vector2(0.5,0.5)
		cage_shadow.fill_to = Vector2(1.0,0.5)
	canvas.draw_texture_rect(cage_shadow,Rect2(tile_x+825,211,289,351),false)

func draw_freight_track(canvas: CanvasItem, start: Vector2, end: Vector2) -> void:
	var a := start+Vector2(0,7)
	var b := end+Vector2(0,7)
	canvas.draw_line(a,b,Color("26262f"),5.0,true)
	canvas.draw_line(a-Vector2(0,1),b-Vector2(0,1),Color("a38972"),1.4,true)
	for pin: Vector2 in [a,b]:
		canvas.draw_rect(Rect2(pin-Vector2(8,4),Vector2(16,9)),Color("473642"))
		_rivet(canvas,pin-Vector2(5,0),BRASS)
		_rivet(canvas,pin+Vector2(5,0),BRASS)

func draw_freight_deck(canvas: CanvasItem, deck: Rect2) -> void:
	var p := deck.position
	var width := deck.size.x
	var metal := Color("35404b")
	var body := PackedVector2Array([p,p+Vector2(width,0),p+Vector2(width,9),p+Vector2(width-7,17),p+Vector2(7,17),p+Vector2(0,9)])
	canvas.draw_colored_polygon(body,Color("201b24"))
	_face(canvas,Rect2(p+Vector2(2,3),Vector2(width-4,10)),metal,Color("674941"),Color("788892"),5)
	for x in range(19,int(width)-14,23):
		canvas.draw_colored_polygon(PackedVector2Array([p+Vector2(x,3),p+Vector2(x+8,3),p+Vector2(x+4,13),p+Vector2(x-4,13)]),Color("ac9277"))
		canvas.draw_line(p+Vector2(x,4),p+Vector2(x-3,10),Color("d6b693"),0.9,true)
	canvas.draw_line(p+Vector2(2,0.5),p+Vector2(width-2,0.5),Color("e5c9a1"),2.0,true)
	canvas.draw_line(p+Vector2(11,15),p+Vector2(width-11,15),Color("716270"),1.35,true)
	for x in [8.0,width-8.0]:
		canvas.draw_rect(Rect2(p+Vector2(x-5,4),Vector2(10,9)),Color("46333b"))
		canvas.draw_arc(p+Vector2(x,8),3.6,0,TAU,14,BRASS,1.4,true)
		canvas.draw_circle(p+Vector2(x,8),1.5,INK)

func draw_trial_chair(canvas: CanvasItem, floor: Vector2, ready: bool) -> void:
	_contact(canvas,floor,44.0)
	var p := floor
	var feed := PackedVector2Array([p+Vector2(-23,-78),p+Vector2(-37,-61),p+Vector2(-40,-32),p+Vector2(-39,-10),p+Vector2(-24,-7)])
	canvas.draw_polyline(feed,INK,7,true)
	canvas.draw_polyline(feed,Color("986d52"),2.2,true)
	var shell := PackedVector2Array([p+Vector2(-29,-82),p+Vector2(-14,-86),p+Vector2(3,-74),p+Vector2(12,-45),p+Vector2(29,-40),p+Vector2(31,-30),p+Vector2(21,-24),p+Vector2(-11,-27),p+Vector2(-23,-44),p+Vector2(-34,-69)])
	canvas.draw_colored_polygon(shell,Color("271d2a"))
	canvas.draw_polyline(shell,Color("ab7d62"),2.3,true)
	var padding := PackedVector2Array([p+Vector2(-26,-74),p+Vector2(-15,-78),p+Vector2(-5,-70),p+Vector2(4,-47),p+Vector2(14,-40),p+Vector2(-5,-41),p+Vector2(-15,-52)])
	canvas.draw_colored_polygon(padding,Color("653747"))
	canvas.draw_polyline(padding,Color("9b645c"),1.8,true)
	for k in range(4):
		canvas.draw_line(p+Vector2(-25+k*2,-68+k*6),p+Vector2(-13+k*3,-71+k*6),Color("ce917569"),1.1,true)
	var seat := PackedVector2Array([p+Vector2(-9,-41),p+Vector2(25,-42),p+Vector2(35,-36),p+Vector2(31,-31),p+Vector2(-7,-32)])
	canvas.draw_colored_polygon(seat,Color("875048"))
	canvas.draw_polyline(seat,Color("c49270"),1.65,true)
	for x in [-16.0,20.0]:
		canvas.draw_line(p+Vector2(x,-26),p+Vector2(x+signf(x)*10,-2),INK,9,true)
		canvas.draw_line(p+Vector2(x,-23),p+Vector2(x+signf(x)*8,-4),Color("675750"),2.0,true)
		canvas.draw_line(p+Vector2(x+signf(x)*13,-2),p+Vector2(x-4,-2),Color("45303a"),4,true)
	var arm := PackedVector2Array([p+Vector2(17,-31),p+Vector2(13,-55),p+Vector2(31,-57),p+Vector2(34,-52)])
	canvas.draw_polyline(arm,INK,7,true)
	canvas.draw_polyline(arm,BRASS,2.8,true)
	canvas.draw_rect(Rect2(p+Vector2(24,-61),Vector2(14,9)),Color("493943"))
	_lamp(canvas,p+Vector2(32,-57),ready)
	_rivet(canvas,p+Vector2(-12,-39),BRASS)

func draw_receipt_desk(canvas: CanvasItem, floor: Vector2, ready: bool) -> void:
	_contact(canvas,floor,41.0)
	for x in [-25.0,25.0]:
		canvas.draw_line(floor+Vector2(x,-33),floor+Vector2(x,-1),INK,8,true)
		canvas.draw_line(floor+Vector2(x-1,-30),floor+Vector2(x-1,-4),Color("95836d"),2,true)
	canvas.draw_line(floor+Vector2(-25,-11),floor+Vector2(25,-11),Color("62505b"),5)
	_face(canvas,Rect2(floor+Vector2(-37,-52),Vector2(74,23)),WOOD,Color("3f303e"),Color("b48362"),7)
	canvas.draw_colored_polygon(PackedVector2Array([floor+Vector2(-37,-51),floor+Vector2(-29,-62),floor+Vector2(30,-62),floor+Vector2(38,-51)]),Color("876451"))
	canvas.draw_line(floor+Vector2(-34,-51),floor+Vector2(36,-51),Color("c9a079"),1.9,true)
	var docket := floor+Vector2(-24,-55)
	canvas.draw_colored_polygon(PackedVector2Array([docket,docket+Vector2(37,0),docket+Vector2(39,-9),docket+Vector2(7,-11)]),PAPER)
	for y in [-3.0,-6.0,-9.0]:
		canvas.draw_line(docket+Vector2(10,y),docket+Vector2(29,y),Color("836551"),0.9,true)
	var hold := floor+Vector2(18,-59)
	canvas.draw_rect(Rect2(hold-Vector2(3,10),Vector2(16,11)),Color("302433"))
	canvas.draw_line(hold+Vector2(5,0),hold+Vector2(5,-15),Color("a77d62"),4.2,true)
	canvas.draw_line(hold+Vector2(1,-15),hold+Vector2(10,-15),Color("674a50"),4.0,true)
	var slot := Rect2(floor+Vector2(-22,-43),Vector2(42,8))
	canvas.draw_rect(slot,INK)
	if ready:
		canvas.draw_rect(Rect2(slot.position+Vector2(5,2),Vector2(30,3)),Color("a9a490"))
	else:
		canvas.draw_line(slot.get_center()-Vector2(4,2),slot.get_center()+Vector2(4,2),Color("ac8072"),1.8,true)
	_lamp(canvas,floor+Vector2(29,-39),ready)

func draw_north_vent(canvas: CanvasItem, port: Vector2, ready: bool) -> void:
	var r := Rect2(port-Vector2(29,19),Vector2(58,56))
	_doorframe(canvas,r,Color("4c5661"))
	var throat := r.grow(-7)
	_face(canvas,throat,Color("252633"),Color("191b28"),Color("4b555c"))
	for i in range(5):
		var x := throat.position.x+5+i*8.0
		var reach := 7.0 if ready else throat.size.y-8
		canvas.draw_line(Vector2(x,throat.position.y+3),Vector2(x,throat.position.y+reach),Color("465465"),4.3,true)
		canvas.draw_line(Vector2(x-0.7,throat.position.y+3),Vector2(x-0.7,throat.position.y+reach),Color("9ca7a3"),1.0,true)
	var hinge := r.get_center()+Vector2(0,10)
	var position := hinge+Vector2(14,-11) if ready else hinge
	canvas.draw_line(hinge-Vector2(12,0),position,BRASS,4.6,true)
	_rivet(canvas,hinge-Vector2(12,0),LIGHT)
	if not ready:
		canvas.draw_rect(Rect2(hinge-Vector2(3,-1),Vector2(7,8)),BRASS)
		canvas.draw_arc(hinge+Vector2(0,1),3,PI,TAU,12,LIGHT,1.2,true)
	_lamp(canvas,r.position+Vector2(r.size.x-10,5),ready)
	var leaf := r.position+Vector2(10,32 if ready else 41)
	canvas.draw_colored_polygon(PackedVector2Array([leaf-Vector2(3,0),leaf+Vector2(6,-2),leaf+Vector2(2,4)]),Color("7e8c78"))

func draw_lift(canvas: CanvasItem, floor: Vector2, ready: bool, seals: Array[bool]) -> void:
	_contact(canvas,floor,52.0)
	var frame := Rect2(floor-Vector2(44,116),Vector2(88,116))
	_doorframe(canvas,frame,Color("69554a"))
	var shaft := Rect2(floor-Vector2(33,82),Vector2(66,81))
	_face(canvas,shaft,Color("33232d"),Color("191822"),Color("484151"))
	if ready:
		canvas.draw_rect(Rect2(shaft.position+Vector2(1,1),Vector2(12,78)),Color("60515b"))
		canvas.draw_rect(Rect2(shaft.end-Vector2(12,80),Vector2(11,78)),Color("3c3547"))
		canvas.draw_line(floor+Vector2(-23,-2),floor+Vector2(23,-2),Color("d7a879"),2.3,true)
		canvas.draw_line(shaft.position+Vector2(14,18),shaft.position+Vector2(14,72),Color("88684e"),1.2)
	else:
		for side in range(2):
			var leaf := Rect2(shaft.position+Vector2(2+float(side)*32.0,1),Vector2(30,78))
			_face(canvas,leaf,Color("524452"),Color("35303e"),Color("77626a"),7)
			canvas.draw_line(leaf.position+Vector2(4,4),leaf.end-Vector2(4,4),Color("8f746127"),1.5,true)
			canvas.draw_line(leaf.end-Vector2(4,73),leaf.end-Vector2(4,6),Color("957c70"),1.0)
		canvas.draw_rect(Rect2(floor+Vector2(-10,-44),Vector2(20,10)),Color("8c6c59"))
		_rivet(canvas,floor+Vector2(0,-39),LIGHT)
	var tray := Rect2(frame.position+Vector2(9,11),Vector2(70,18))
	_face(canvas,tray,Color("7e5548"),INK,Color("ae8565"))
	for i in seals.size():
		var at := tray.position+Vector2(9.0+13.0*i,9)
		canvas.draw_circle(at,5.2,INK,true,-1,true)
		canvas.draw_arc(at,5.1,0,TAU,19,BRASS,1.3,true)
		if seals[i]:
			canvas.draw_colored_polygon(PackedVector2Array([at+Vector2(-3,0),at+Vector2(0,-3),at+Vector2(3,0),at+Vector2(0,3)]),LIGHT)
	_lamp(canvas,frame.position+Vector2(77,7),ready)

func draw_archive_cabinet(canvas: CanvasItem, rise: Vector2, opened: bool) -> void:
	# The recess meets the next pier and stays behind the room's collision art.
	var frame := PackedVector2Array([rise+Vector2(0,13),rise+Vector2(16,0),rise+Vector2(77,1),rise+Vector2(77,113),rise+Vector2(6,117)])
	canvas.draw_colored_polygon(frame,Color("59434bd0"))
	canvas.draw_colored_polygon(PackedVector2Array([rise+Vector2(6,18),rise+Vector2(19,9),rise+Vector2(72,12),rise+Vector2(72,108),rise+Vector2(12,110)]),Color("402e3bab"))
	canvas.draw_line(rise+Vector2(9,109),rise+Vector2(77,104),Color("a1807077"),2.0,true)
	var cabinet := Rect2(rise+Vector2(22,18),Vector2(48,91))
	_face(canvas,cabinet,Color("625044"),Color("41313c"),Color("876958"))
	var gap := Rect2(cabinet.position+Vector2(6,15),Vector2(37,70))
	if opened:
		canvas.draw_rect(gap,Color("312632"))
		canvas.draw_colored_polygon(PackedVector2Array([gap.position,gap.position+Vector2(13,5),gap.position+Vector2(13,62),gap.position+Vector2(0,69)]),Color("785746"))
	else:
		canvas.draw_texture_rect_region(CABINET,gap,Rect2(24,30,26,19),Color("9a8591"))
		for y in [13.0,38.0,59.0]:
			canvas.draw_line(gap.position+Vector2(2,y),gap.position+Vector2(35,y+1.5),Color("46333a"),1.8,true)
	var plate := Rect2(cabinet.position+Vector2(11,3),Vector2(25,10))
	canvas.draw_texture_rect_region(CABINET,plate,CABINET_NUMBER,Color("c9ac9e"))
	var paper_corner := cabinet.position+Vector2(33,65)
	canvas.draw_colored_polygon(PackedVector2Array([paper_corner,paper_corner+Vector2(9,-4),paper_corner+Vector2(8,5)]),Color("b59e88"))

func _doorframe(canvas: CanvasItem, r: Rect2, face: Color) -> void:
	canvas.draw_rect(r.grow(3),INK)
	_face(canvas,r,face,Color("35303e"),Color("9e816e"),8)
	canvas.draw_line(r.position+Vector2(1,2),r.position+Vector2(r.size.x-1,2),BRASS,2.0,true)
	canvas.draw_rect(Rect2(r.position,r.size),Color("53434b"),false,1.2)
	for x in [r.position.x+4,r.end.x-4]:
		_rivet(canvas,Vector2(x,r.position.y+7),LIGHT)
		_rivet(canvas,Vector2(x,r.end.y-5),BRASS)

func _contact(canvas: CanvasItem, floor: Vector2, half_width: float) -> void:
	canvas.draw_set_transform(floor,0.0,Vector2(1,0.12))
	canvas.draw_circle(Vector2.ZERO,half_width,Color("211b2872"),true,-1,true)
	canvas.draw_circle(Vector2.ZERO,half_width*0.72,Color("211b2866"),true,-1,true)
	canvas.draw_set_transform(Vector2.ZERO)

func _face(canvas: CanvasItem, r: Rect2, base: Color, shadow: Color, edge: Color, grain := 0) -> void:
	canvas.draw_rect(r,base)
	canvas.draw_rect(Rect2(r.position+Vector2(0,r.size.y*0.66),Vector2(r.size.x,r.size.y*0.34)),Color(shadow,0.3))
	canvas.draw_line(r.position+Vector2(1,1),r.position+Vector2(r.size.x-1,1),edge,1.3,true)
	canvas.draw_line(r.end-Vector2(r.size.x,1),r.end-Vector2(0,1),shadow,1.6,true)
	for i in grain:
		var at := r.position+Vector2(4+fposmod(float(i)*19.0,r.size.x-9),3+fposmod(float(i)*8.5,r.size.y-5))
		canvas.draw_line(at,at+Vector2(4.0+float(i%3),0.5),Color(edge,0.28),1.0,true)

func _rivet(canvas: CanvasItem, at: Vector2, tint: Color) -> void:
	canvas.draw_circle(at,2.9,INK,true,-1,true)
	canvas.draw_circle(at-Vector2(0.55,0.55),1.6,tint,true,-1,true)

func _lamp(canvas: CanvasItem, at: Vector2, ready: bool) -> void:
	var tint := Color("d8cb9b") if ready else Color("896551")
	canvas.draw_rect(Rect2(at-Vector2(4,3),Vector2(8,6)),INK)
	canvas.draw_circle(at,2.15,tint,true,-1,true)
	if ready:
		canvas.draw_line(at+Vector2(-2,-1),at+Vector2(2,-1),LIGHT,1.0,true)
