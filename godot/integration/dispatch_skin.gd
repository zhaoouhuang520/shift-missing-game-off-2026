extends RefCounted

const INK := Color("211a26")
const PANEL := Color("2d2234")
const PAPER := Color("f5ecd8")
const BRASS := Color("d6b17b")
const RULE := Color("977d59")
const QUIET := Color("d2c3cd")
const HUD_INK := Color("211a26e8")
const HUD_EDGE := Color("786354")
const READY := Color("aed8ca")
const WARNING := Color("ffc3ad")
const SOUL := Color("d6c7f9")

static func label_ink(label: Label, points: int, tint := PAPER) -> void:
	label.add_theme_font_size_override("font_size",points)
	label.add_theme_color_override("font_color",tint)

static func surface(fill: Color, edge: Color, radius := 6, depth := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.shadow_size = depth
	style.shadow_color = Color(INK,0.54)
	style.shadow_offset = Vector2(0,3) if depth > 0 else Vector2.ZERO
	return style

static func focus_ring(dark := false) -> StyleBoxFlat:
	var ring := surface(Color.TRANSPARENT,INK if dark else PAPER,7)
	ring.set_border_width_all(2)
	ring.set_expand_margin_all(3)
	return ring

static func style_button(button: Button, primary := false) -> void:
	var normal := surface(BRASS if primary else Color("302638"),Color("ddbd8d") if primary else RULE)
	normal.content_margin_left = 16.0
	normal.content_margin_right = 16.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("edcc98") if primary else Color("49364b")
	hover.border_color = BRASS
	var down := hover.duplicate() as StyleBoxFlat
	down.bg_color = Color("c49a66") if primary else Color("261a2e")
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color("251d2d")
	disabled.border_color = Color("584858")
	button.add_theme_stylebox_override("normal",normal)
	button.add_theme_stylebox_override("hover",hover)
	button.add_theme_stylebox_override("pressed",down)
	button.add_theme_stylebox_override("focus",focus_ring())
	button.add_theme_stylebox_override("disabled",disabled)
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		button.add_theme_color_override(state,INK if primary else PAPER)
	button.add_theme_color_override("font_disabled_color",Color("a594a5"))
	button.add_theme_font_size_override("font_size",19)

static func style_field(field: LineEdit) -> void:
	var field_box := surface(Color("201926"),RULE)
	field_box.content_margin_left = 15.0
	field_box.content_margin_right = 15.0
	field.add_theme_stylebox_override("normal",field_box)
	field.add_theme_stylebox_override("focus",focus_ring())
	field.add_theme_color_override("font_color",PAPER)
	field.add_theme_color_override("font_placeholder_color",Color("b5a3b4"))
	field.add_theme_color_override("caret_color",BRASS)
	field.add_theme_font_size_override("font_size",19)

static func style_link(button: Button) -> void:
	style_button(button)
	var rest := surface(Color.TRANSPARENT, Color.TRANSPARENT,5)
	rest.content_margin_left = 12.0
	rest.content_margin_right = 12.0
	button.add_theme_stylebox_override("normal",rest)
	button.add_theme_stylebox_override("disabled",rest)
	button.add_theme_font_size_override("font_size",17)

static func rule(parent: Control, rect: Rect2, tint: Color) -> void:
	var line := ColorRect.new()
	line.position = rect.position
	line.size = rect.size
	line.color = tint
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)
