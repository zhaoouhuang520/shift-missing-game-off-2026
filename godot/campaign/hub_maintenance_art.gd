extends RefCounted

const SWITCH_BOX = preload("res://art/h0-repair-station/switch-box.png")
const SWITCH_LEVER = preload("res://art/h0-repair-station/switch-lever.png")
const WEST_FRAME = preload("res://art/h0-repair-station/west-frame.png")
const WEST_SHUTTER = preload("res://art/h0-repair-station/west-shutter.png")
const MAIL_CABINET = preload("res://art/h0-repair-station/mail-cabinet.png")
const MAIL_COVER = preload("res://art/h0-repair-station/mail-cover.png")

const SHADOW := Color("1d1725")
const EMBER := Color("d5864e")
const LIVE := Color("ffe7a7")
const TINT := Color("f0e4de")
const IRON := Color("343641")
const EDGE := Color("65707b")
const MORTAR := Color("211c28")

var power_amount := 0.0

func sync_power(powered: bool, reduced_motion: bool, delta := 0.0) -> void:
	var target := 1.0 if powered else 0.0
	power_amount = target if reduced_motion else move_toward(power_amount,target,delta/0.32)

func draw_switch(canvas: CanvasItem, floor_anchor: Vector2) -> void:
	var box := Rect2(floor_anchor+Vector2(-29,-82),Vector2(58,82))
	_draw_contact(canvas,floor_anchor,29.0)
	canvas.draw_texture_rect(SWITCH_BOX,box,false,TINT)
	var amount := smoothstep(0.0,1.0,power_amount)
	var pivot := box.position+Vector2(29,52)
	canvas.draw_set_transform(pivot,lerpf(-0.20,1.00,amount))
	canvas.draw_texture_rect(SWITCH_LEVER,Rect2(-4,-26,25,30),false)
	canvas.draw_set_transform(Vector2.ZERO)
	_draw_signal(canvas,box.position+Vector2(47,15),2.9,true,amount)

func draw_west_gate(canvas: CanvasItem, floor_anchor: Vector2) -> void:
	var frame := Rect2(floor_anchor+Vector2(-43,-114),Vector2(86,114))
	_draw_contact(canvas,floor_anchor,42.0)
	var opening := Rect2(frame.position+Vector2(21,22),Vector2(44,87))
	var amount := smoothstep(0.0,1.0,power_amount)
	canvas.draw_rect(opening,Color("201b298f"))
	if amount > 0.0:
		var passage := Rect2(opening.end-Vector2(opening.size.x,opening.size.y*amount),Vector2(opening.size.x,opening.size.y*amount))
		canvas.draw_rect(passage,Color("e5b78018"))
		canvas.draw_line(passage.end-Vector2(passage.size.x,0),passage.end,Color("bd9772"),2.0,true)
	if amount < 0.995:
		# Crop the upper part as the shutter travels into its lintel.
		var visible_fraction := 1.0-amount
		var source_size := WEST_SHUTTER.get_size()
		var src := Rect2(0,source_size.y*amount,source_size.x,source_size.y*visible_fraction)
		var dst := Rect2(opening.position,Vector2(opening.size.x,opening.size.y*visible_fraction))
		canvas.draw_texture_rect_region(WEST_SHUTTER,dst,src,TINT)
	canvas.draw_texture_rect(WEST_FRAME,frame,false,TINT)
	_draw_signal(canvas,frame.position+Vector2(12,18),4.1,false,amount)

func draw_cabinet(canvas: CanvasItem, collision_panel: Rect2, opened: bool) -> void:
	var floor_anchor := Vector2(collision_panel.get_center().x,620.0)
	var cabinet := Rect2(floor_anchor+Vector2(-55,-136),Vector2(110,136))
	_draw_contact(canvas,floor_anchor,47.0)
	canvas.draw_texture_rect(MAIL_CABINET,cabinet,false,TINT)
	var cubby := Rect2(cabinet.position+Vector2(17,101),Vector2(74,25))
	if opened:
		# The hatch turns beside the cubby; the shelf and numbered drawers stay fixed.
		canvas.draw_set_transform(cubby.position+Vector2(0,2),0.12)
		canvas.draw_texture_rect(MAIL_COVER,Rect2(-18,0,19,cubby.size.y),false,Color("bbaea9"))
		canvas.draw_set_transform(Vector2.ZERO)
		var ledge := cubby.end-Vector2(cubby.size.x,1)
		canvas.draw_line(ledge+Vector2(5,0),ledge+Vector2(cubby.size.x-2,0),Color("e6ab7288"),2.0,true)
	else:
		canvas.draw_texture_rect(MAIL_COVER,cubby,false,TINT)

func draw_station_beam(canvas: CanvasItem, beam: Rect2) -> void:
	canvas.draw_rect(beam,MORTAR)
	if beam.size.x < 80.0 and beam.size.y > beam.size.x:
		canvas.draw_rect(beam.grow(-4),IRON)
		canvas.draw_line(beam.position+Vector2(4,0),beam.position+Vector2(4,beam.size.y),Color("78665b"),2)
		canvas.draw_line(beam.end-Vector2(3,beam.size.y),beam.end-Vector2(3,0),MORTAR,3)
		for y in range(int(beam.position.y)+24,int(beam.end.y)-8,60):
			_rivet(canvas,Vector2(beam.get_center().x,y))
		return
	var y := beam.position.y
	var inset := minf(6.0,beam.size.y*0.24)
	canvas.draw_rect(Rect2(beam.position+Vector2(0,inset),Vector2(beam.size.x,beam.size.y-inset*2)),IRON)
	canvas.draw_line(beam.position+Vector2(0,1.0),beam.position+Vector2(beam.size.x,1.0),Color("9b846d"),2)
	canvas.draw_line(beam.end-Vector2(beam.size.x,3),beam.end-Vector2(0,3),Color("645549"),2)
	var render_x := int(beam.position.x)
	var end_x := int(beam.end.x)
	for x in range(render_x+16,end_x-5,108):
		var lit := sin(float(x)*0.010)*0.5+0.5
		var length := minf(61.0+lit*23.0,beam.end.x-x)
		canvas.draw_line(Vector2(x,y+3),Vector2(x+length,y+3),Color("cdab7c").lerp(EDGE,1.0-lit),1.4,true)
		if beam.size.y <= 22.0: continue
		var remaining := minf(89.0,beam.end.x-x)
		canvas.draw_line(Vector2(x,y+7),Vector2(x+remaining,y+7),Color("53535b"),1)
		canvas.draw_line(Vector2(x-4,y+5),Vector2(x-4,beam.end.y-5),MORTAR,4)
		canvas.draw_line(Vector2(x-2,y+5),Vector2(x-2,beam.end.y-5),Color("50434a"),1)
		_rivet(canvas,Vector2(x+5,y+minf(19,beam.size.y-10)))
		for j in range(4):
			var scuff_x := x+13+float((x+j*19)%65)
			if scuff_x+8.0 >= beam.end.x: break
			var scuff_y := y+11+float((x+j*13)%maxi(4,int(beam.size.y)-24))
			canvas.draw_line(Vector2(scuff_x,scuff_y),Vector2(scuff_x+8,scuff_y-0.8),Color("b49b7e29"),1)

func draw_bench(canvas: CanvasItem, floor: Vector2) -> void:
	_draw_contact(canvas,floor,34.0)
	var p := floor-Vector2(0,2)
	for x in [-23,23]:
		canvas.draw_line(p+Vector2(x,-1),p+Vector2(x,-31),MORTAR,5.0,true)
		canvas.draw_line(p+Vector2(x+1,-3),p+Vector2(x+1,-30),EDGE,1.35,true)
	var back := Rect2(p+Vector2(-28,-33),Vector2(56,16))
	canvas.draw_rect(back,MORTAR)
	for y in [1.0,8.0]:
		canvas.draw_rect(Rect2(back.position+Vector2(1,y),Vector2(54,6)),Color("745444"))
		canvas.draw_line(back.position+Vector2(2,y+1),back.position+Vector2(53,y+1),Color("ad7951"),1)
	canvas.draw_colored_polygon(PackedVector2Array([p+Vector2(-26,-14),p+Vector2(25,-14),p+Vector2(31,-9),p+Vector2(-30,-9)]),Color("946749"))
	canvas.draw_rect(Rect2(p+Vector2(-30,-9),Vector2(61,4)),Color("49343a"))
	_draw_signal(canvas,p+Vector2(0,-47),4.0,false,1.0)

func draw_post(canvas: CanvasItem, floor: Vector2) -> void:
	_draw_contact(canvas,floor,26.0)
	var p := floor-Vector2(0,4)
	var shell := PackedVector2Array([p+Vector2(-26,-7),p+Vector2(-24,-26),p+Vector2(-16,-36),p+Vector2(16,-36),p+Vector2(25,-24),p+Vector2(26,-7)])
	canvas.draw_colored_polygon(shell,MORTAR)
	var face := Rect2(p+Vector2(-21,-29),Vector2(42,22))
	canvas.draw_rect(face,Color("4b5055"))
	canvas.draw_line(face.position,face.position+Vector2(face.size.x,0),Color("a88b6f"),2)
	canvas.draw_rect(Rect2(p+Vector2(-14,-25),Vector2(28,8)),Color("29242b"))
	canvas.draw_line(p+Vector2(-13,-24),p+Vector2(4,-24),Color("b28c5e"),1)
	canvas.draw_rect(Rect2(p+Vector2(-8,-14),Vector2(16,5)),Color("bca88c"))
	for x in [-15,15]:
		canvas.draw_circle(p+Vector2(x,-5),6,MORTAR,true,-1,true)
		canvas.draw_circle(p+Vector2(x,-5),3,Color("69616a"),true,-1,true)
	_rivet(canvas,p+Vector2(19,-14))

func draw_soul_grille(canvas: CanvasItem, panel: Rect2, opened: bool) -> void:
	var frame := Rect2(panel.position,Vector2(panel.size.x,620.0-panel.position.y))
	var foot := Vector2(frame.get_center().x,frame.end.y)
	_draw_contact(canvas,foot,frame.size.x*0.5)
	canvas.draw_rect(frame.grow(2),MORTAR)
	canvas.draw_rect(frame,IRON)
	var mouth := frame.grow(-6)
	canvas.draw_rect(mouth,Color("1f1a29") if not opened else Color("4160695e"))
	for x in [frame.position.x+2,frame.end.x-4]:
		canvas.draw_line(Vector2(x,frame.position.y+6),Vector2(x,frame.end.y-2),Color("858080"),1.6)
		for y in [frame.position.y+10,frame.end.y-11]:
			_rivet(canvas,Vector2(x,y))
	var bar_y := mouth.position.y+5.0
	var bar_end := mouth.end.y-5.0
	for j in range(5):
		var x := mouth.position.x+6.0+j*11.0
		var stop := lerpf(bar_y,bar_end,0.20) if opened else bar_end
		canvas.draw_line(Vector2(x,bar_y),Vector2(x,stop),Color("544a61"),4.0,true)
		canvas.draw_line(Vector2(x-0.8,bar_y),Vector2(x-0.8,stop),Color("a792b1"),1.2)
	var clasp := frame.get_center()
	if not opened:
		var ceramic := PackedVector2Array([clasp+Vector2(0,-10),clasp+Vector2(10,0),clasp+Vector2(0,10),clasp+Vector2(-10,0)])
		canvas.draw_colored_polygon(ceramic,Color("b3a1be"))
		canvas.draw_circle(clasp,3.8,MORTAR,true,-1,true)
	_draw_signal(canvas,frame.position+Vector2(frame.size.x-12.0,8.0),2.5,false,1.0 if opened else 0.0)

static func draw_ceiling_hatch(canvas: CanvasItem, frame: Rect2, opened: bool, wind: bool) -> void:
	var accent := Color("8fa0aa") if wind else Color("aa876d")
	canvas.draw_rect(frame.grow(2),MORTAR)
	canvas.draw_rect(frame,IRON)
	var slot := frame.grow(-6)
	canvas.draw_rect(slot,Color("182029") if opened else Color("262630"))
	canvas.draw_line(frame.position+Vector2(2,2),frame.position+Vector2(frame.size.x-3,2),accent,1.5)
	for side in [frame.position.x+3,frame.end.x-4]:
		_rivet(canvas,Vector2(side,frame.position.y+8))
		_rivet(canvas,Vector2(side,frame.end.y-8))
	var top := slot.position.y+5
	var bottom := top+4.0 if opened else slot.end.y-4.0
	for i in range(6):
		var x := slot.position.x+6+i*8.0
		canvas.draw_line(Vector2(x,top),Vector2(x,bottom),Color("4c5058"),4.0,true)
		canvas.draw_line(Vector2(x-0.8,top),Vector2(x-0.8,bottom),accent,1.1,true)
	if not opened:
		var center := frame.get_center()
		canvas.draw_rect(Rect2(center-Vector2(8,1),Vector2(16,11)),MORTAR)
		canvas.draw_arc(center,4.0,PI,TAU,14,accent,1.5,true)
		canvas.draw_rect(Rect2(center-Vector2(5,0),Vector2(10,7)),accent)
	_draw_signal(canvas,Vector2(frame.end.x-11,frame.position.y+8),2.4,false,1.0 if opened else 0.0)
	var plate_center := Vector2(frame.get_center().x,frame.position.y+4)
	canvas.draw_rect(Rect2(plate_center-Vector2(12,6),Vector2(24,12)),MORTAR)
	draw_roof_mark(canvas,plate_center,wind,accent.lightened(0.35))


static func draw_roof_mark(canvas: CanvasItem, point: Vector2, wind: bool, tint: Color) -> void:
	if wind:
		for x in [-5.0,0.0,5.0]:
			canvas.draw_line(point+Vector2(x-1.0,3),point+Vector2(x+1.0,-3),tint,1.5,true)
	else:
		canvas.draw_polyline(PackedVector2Array([
			point+Vector2(-8,3),point+Vector2(-8,-3),point+Vector2(8,-3),point+Vector2(8,3)
		]),tint,1.6,true)
		canvas.draw_line(point+Vector2(-3,1),point+Vector2(3,1),tint,1.6,true)

static func _rivet(canvas: CanvasItem, point: Vector2) -> void:
	canvas.draw_circle(point,2.7,MORTAR,true,-1,true)
	canvas.draw_circle(point-Vector2(0.6,0.7),1.4,Color("9a8472"),true,-1,true)

func _draw_contact(canvas: CanvasItem, p: Vector2, half_width: float) -> void:
	canvas.draw_set_transform(p-Vector2(0,1),0.0,Vector2(1.0,0.17))
	canvas.draw_circle(Vector2.ZERO,half_width+5.0,Color(SHADOW,0.25))
	canvas.draw_circle(Vector2.ZERO,half_width*0.83,Color(SHADOW,0.27))
	canvas.draw_set_transform(Vector2.ZERO)

static func _draw_signal(canvas: CanvasItem, point: Vector2, radius: float, booth: bool, amount: float) -> void:
	var rest := Color("5b382d") if booth else EMBER
	var core := rest.lerp(LIVE,amount)
	var halo_alpha := lerpf(0.07,0.21,amount)
	canvas.draw_circle(point,radius+4.0,Color(core,halo_alpha),true,-1.0,true)
	canvas.draw_circle(point,radius,Color(core,0.86),true,-1.0,true)
	canvas.draw_circle(point-Vector2(0.6,0.9),maxf(1.7,radius*0.39),core.lightened(0.26),true,-1.0,true)
