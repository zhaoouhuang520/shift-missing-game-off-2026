extends RefCounted

const Loc = preload("res://integration/loc.gd")

# Original display lettering for the four-character title. Menu copy stays native text.
class Wordmark extends Control:
	const PIGMENT := Color("f4dcb3")
	var english := false
	const STROKES := [
		[[[21,8],[16,17],[8,25]], [[17,20],[52,19]], [[33,6],[33,30],[29,42],[21,51],[7,59]], [[7,34],[58,32]], [[34,35],[43,49],[58,58]]],
		[[[7,12],[23,12],[23,26],[7,27],[7,12]], [[15,27],[15,52]], [[16,40],[25,39]], [[7,37],[7,51],[13,56],[26,53]], [[42,7],[46,11]], [[31,22],[32,15],[60,15],[57,22]], [[35,27],[55,26]], [[30,36],[59,35]], [[45,36],[44,55],[38,58]], [[35,44],[29,53]], [[52,44],[60,51]]],
		[[[6,13],[59,12]], [[14,21],[51,21],[50,29],[14,30],[14,21]], [[13,37],[52,36],[51,51]], [[5,44],[59,43]], [[13,51],[51,50]], [[32,5],[32,57],[25,61]]],
		[[[22,7],[15,21],[5,30]], [[16,22],[15,58]], [[37,11],[34,22],[28,29]], [[34,22],[59,21]], [[26,37],[61,36]], [[47,7],[46,58]]],
	]

	func _draw() -> void:
		if english:
			var face := FontVariation.new()
			face.base_font = ThemeDB.fallback_font
			face.variation_embolden = 0.65
			draw_string(face,Vector2(6,24),"SHIFT",HORIZONTAL_ALIGNMENT_LEFT,-1,41,PIGMENT)
			draw_string(face,Vector2(5,76),"MISSING",HORIZONTAL_ALIGNMENT_LEFT,-1,52,PIGMENT)
			draw_string(face,Vector2(8,89),"FIVE-SHIFT DISPATCH",HORIZONTAL_ALIGNMENT_LEFT,-1,11,Color("d9b48b"))
			return
		for i in STROKES.size():
			var left := float(i)*68.0
			for path: Array in STROKES[i]:
				var line := PackedVector2Array()
				for point: Array in path:
					line.append(Vector2(float(point[0])+left,float(point[1]))*1.24)
				for j in range(1,line.size()):
					var from := line[j-1]
					var to := line[j]
					var edge := from.direction_to(to).orthogonal()
					var horizontal := absf(to.x-from.x) > absf(to.y-from.y)*1.55
					var width := 2.25 if horizontal else 3.3
					var stroke := PackedVector2Array([from-edge*width,to-edge*(width+0.65),to+edge*(width-0.28),from+edge*width])
					draw_colored_polygon(stroke,PIGMENT)
					stroke.append(stroke[0])
					draw_polyline(stroke,Color(PIGMENT,0.66),1.0,true)
				var first := line[0]
				draw_line(first+Vector2(-2.6,0.5),first+Vector2(2.3,-0.8),PIGMENT,1.0,true)
		# A few short pigment gaps suggest print wear.
		for chip: Vector2 in [Vector2(24,32),Vector2(54,31),Vector2(76,15),Vector2(111,36),Vector2(157,22),Vector2(181,42),Vector2(219,24),Vector2(247,37)]:
			var at := chip*1.24
			draw_line(at,at+Vector2(1.5,-0.3),Color("705045b0"),0.85,true)

class OrderFace extends Control:
	var button: Button

	func _ready() -> void:
		button = get_parent() as Button
		mouse_filter = MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		button.focus_entered.connect(queue_redraw)
		button.focus_exited.connect(queue_redraw)
		button.mouse_entered.connect(queue_redraw)
		button.mouse_exited.connect(queue_redraw)
		button.button_down.connect(queue_redraw)
		button.button_up.connect(queue_redraw)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var face := PackedVector2Array([Vector2(0,0),Vector2(w-11,0),Vector2(w,11),Vector2(w,h),Vector2(9,h),Vector2(0,h-9)])
		var dark := Color("382718")
		var paper := Color("e5c495")
		if button.is_pressed():
			paper = Color("cfa973")
		elif button.is_hovered():
			paper = Color("f4d8ad")
		draw_colored_polygon(face,paper)
		face.append(face[0])
		if button.has_focus():
			draw_polyline(face,Color("fff3d2"),2.5,true)
		var rule_x := w-52.0
		draw_dashed_line(Vector2(rule_x,8),Vector2(rule_x,h-8),Color("9a754f"),1.25,3.0,true)
		draw_circle(Vector2(rule_x,0),3.0,Color("352030"),true,-1,true)
		draw_circle(Vector2(rule_x,h),3.0,Color("352030"),true,-1,true)
		var font := button.get_theme_font("font")
		draw_string(font,Vector2(17,roundf(h*0.5+font.get_ascent(21)*0.56)),button.text,HORIZONTAL_ALIGNMENT_LEFT,-1,21,dark)
		var center := Vector2(w-27.0,h*0.5)
		draw_polyline(PackedVector2Array([center+Vector2(-10,0),center+Vector2(8,0),center+Vector2(3,-5),center+Vector2(8,0),center+Vector2(3,5)]),dark,2.2,true)

class ShortcutRail extends Control:
	const TINT := Color("c1a68b")
	const PAPER := Color("efdbc6")

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		for item in [["M","地图",0.0],["Esc","暂停",92.0]]:
			var x: float = item[2]
			var key_width := 19.0 if x == 0.0 else 32.0
			var outline := Rect2(x,1,key_width,20)
			draw_rect(outline,TINT,false,1.0)
			draw_line(Vector2(x+2,18),Vector2(x+key_width-2,18),Color(TINT,0.52),1.0)
			draw_string(font,Vector2(x+4,15),item[0],HORIZONTAL_ALIGNMENT_LEFT,-1,13,PAPER)
			draw_string(font,Vector2(x+key_width+9,15),Loc.t(item[1]),HORIZONTAL_ALIGNMENT_LEFT,-1,14,PAPER)
