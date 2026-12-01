extends CanvasLayer

signal ticket_accepted

const DispatchSkin = preload("res://integration/dispatch_skin.gd")
const Loc = preload("res://integration/loc.gd")
const PLUM := Color("#211627")
const CREAM := Color("#f5ecd8")
const BRASS := Color("#d6b17b")
const TEAL := Color("#9ed0d2")

var _room := "K1"
var _room_name := ""
var _options: Dictionary = {}
var _tier := 0
var _subtitle: PanelContainer
var _speaker: Label
var _line: Label
var _intent: Label
var _progress: Label
var _progress_count := 0
var _note_speaker := ""
var _note_words := ""
var _time_left := 0.0
var _root: Control
var shared_hud := false
var _handoff: Button


func configure(id: String, caption: String, settings: Dictionary, tier: int) -> void:
	_room = id
	_room_name = caption
	_options = settings
	_tier = tier


func _ready() -> void:
	layer = 11
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	_add_dusk_edges()
	var panel := _panel(Color("261e2aee"),Color("786350"),8,14)
	panel.position = Vector2(24,20)
	_root.add_child(panel)
	panel.visible = not shared_hud
	var labels := VBoxContainer.new()
	labels.add_theme_constant_override("separation",3)
	panel.add_child(labels)
	labels.add_child(_label("%s  /  窗台盆栽云廊" % _room, 14, BRASS))
	labels.add_child(_label(_room_name, 22, CREAM))
	_progress = _label("", 16, TEAL)
	labels.add_child(_progress)
	if _tier > 0:
		labels.add_child(_label("G  重力     Q  灵魂     Shift / 左键 / J  斩击",13,Color("d2c3cd")))

	_subtitle = _panel(CREAM,BRASS,9,14)
	_subtitle.position = Vector2(24,154)
	_subtitle.custom_minimum_size.x = 515
	_root.add_child(_subtitle)
	var transcript := VBoxContainer.new()
	transcript.add_theme_constant_override("separation",4)
	_subtitle.add_child(transcript)
	_speaker = _label("",14,Color("764f58"))
	_line = _label("",16,PLUM)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	transcript.add_child(_speaker)
	transcript.add_child(_line)
	_subtitle.hide()

	var context := _panel(Color("261e2aef"),Color("786350"),8,14)
	context.position = Vector2(24,653)
	context.custom_minimum_size = Vector2(494,45)
	_root.add_child(context)
	_intent = _label("",15,CREAM)
	context.add_child(_intent)
	context.hide()

func update_progress(count: int) -> void:
	_progress_count = count
	var dots := ""
	for i in range(5):
		dots += " ◆" if i < count else " ◇"
	_progress.text = Loc.t("乘风魂羽 · %d / 5    %s") % [count, dots]


func show_note(speaker: String, words: String, seconds: float) -> void:
	_time_left = seconds
	_note_speaker = speaker
	_note_words = words
	_speaker.text = Loc.t(speaker)
	_line.text = Loc.t(words)
	_subtitle.visible = not shared_hud


func set_hint(words: String) -> void:
	_intent.text = words
	_intent.get_parent().visible = not shared_hud and not words.is_empty()


func _process(delta: float) -> void:
	if _time_left <= 0.0:
		return
	_time_left -= delta
	if _time_left <= 0.0:
		_subtitle.hide()


func show_ticket(flight_instructions: String) -> void:
	_subtitle.hide()
	_intent.get_parent().hide()
	var cover := ColorRect.new()
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.color = Color(PLUM, 0.84)
	_root.add_child(cover)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.add_child(center)
	var paper := _panel(CREAM, BRASS, 32, 46)
	paper.custom_minimum_size = Vector2(472, 0)
	center.add_child(paper)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 12)
	paper.add_child(stack)
	for entry in [
		["窗台盆栽云廊   /   交接小票", 15, Color("#764f58")],
		["⑤  飞行王印已签发", 30, PLUM],
		["乘风魂羽  ◆ ◆ ◆ ◆ ◆    5 / 5", 18, Color("#386c73")],
		[flight_instructions, 16, PLUM],
	]:
		var label := _label(entry[0], entry[1], entry[2])
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stack.add_child(label)
	_handoff = Button.new()
	_handoff.text = Loc.t("乘风返回空格站   E")
	_handoff.custom_minimum_size.y = 43
	DispatchSkin.style_button(_handoff,true)
	_handoff.add_theme_stylebox_override("focus",DispatchSkin.focus_ring(true))
	_handoff.pressed.connect(func(): ticket_accepted.emit())
	stack.add_child(_handoff)
	focus_handoff()
	if not bool(_options.get("reduced_motion", false)):
		paper.modulate.a = 0.6
		var tween := create_tween()
		tween.tween_property(paper, "modulate:a", 1.0, 0.22)

func focus_handoff() -> void:
	if is_instance_valid(_handoff):
		_handoff.grab_focus()

func refresh_language() -> void:
	if not is_instance_valid(_root):
		return
	for label in _root.find_children("*", "Label", true, false):
		if label.has_meta("loc_source"):
			label.text = Loc.t(label.get_meta("loc_source"))
	update_progress(_progress_count)
	_speaker.text = Loc.t(_note_speaker)
	_line.text = Loc.t(_note_words)
	if is_instance_valid(_handoff):
		_handoff.text = Loc.t("乘风返回空格站   E")

func _add_dusk_edges() -> void:
	var shade := ColorRect.new()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mat := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = """shader_type canvas_item;
void fragment() {
	float top = 0.22 * (1.0 - smoothstep(0.0, 0.4, UV.y));
	float bottom = 0.10 * smoothstep(0.62, 1.0, UV.y);
	vec3 violet = vec3(0.227, 0.149, 0.282);
	vec3 brass = vec3(0.839, 0.694, 0.482);
	vec3 hue = mix(violet, brass, bottom / max(top + bottom, 0.0001));
	COLOR = vec4(hue, top + bottom);
}"""
	mat.shader = shader
	shade.material = mat
	_root.add_child(shade)


func _panel(color: Color, edge: Color, v_padding: int, h_padding: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := DispatchSkin.surface(color,edge,6,4)
	style.content_margin_left = h_padding
	style.content_margin_right = h_padding
	style.content_margin_top = v_padding
	style.content_margin_bottom = v_padding
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _label(text: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.set_meta("loc_source",text)
	label.text = Loc.t(text)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	DispatchSkin.label_ink(label,font_size,tint)
	return label

