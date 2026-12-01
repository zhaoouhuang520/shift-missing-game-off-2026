extends Control

signal finished
signal returned_to_title
signal panel_changed(index: int)

const StoryArt = preload("res://campaign/art-v06/comic-v06.png")
const DispatchSkin = preload("res://integration/dispatch_skin.gd")
const Loc = preload("res://integration/loc.gd")
const PAPER := Color("f5ecd8")
const INK := Color("312336")
const GOLD := Color("d6b17b")
const TITLES := ["凌晨", "早班", "顶班", "工单", "键缝", "天花板", "Shift 失踪事件"]
const SPEAKERS := ["", "", "Caps Lock", "空格站站长", "", "重力 Shift（倒班王）", ""]
const CAPTIONS := [
	"半夜响了两下。两颗 Shift 飘出键槽，没了。",
	"天亮了。轮值这两颗键的五个 Shift，一个没来。",
	"“我来！！我真能顶！！就是关不掉大写！！”",
	"“拿着。下面五个都联系不上，你先下去找一圈。”",
	"从键缝钻下去。底下还有一排亮着灯的旧房间。",
	"“别老仰着头了。先上来，茶刚倒好。”",
	"空着两个槽，少了五个人。你先顶上。"
]

var current_panel: int = 0
var reduced_motion: bool = false
var highest_seen: int = 0
var _closing: bool = false
var _picture: TextureRect
var _caption_title: Label
var _caption: Label
var _speaker: Label
var _counter: Label
var _next_button: Button
var _back_button: Button
var _pips: Array[Button] = []
var _fade: Tween
var _event_frame: int = -10
var can_return_to_title := false
var _choices: Control
var _overview_button: Button
var _options_button: Button

func _ready() -> void:
	name = "ComicPrologue"
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ensure_action("comic_next", [KEY_E, KEY_SPACE, KEY_RIGHT])
	_ensure_action("comic_back", [KEY_LEFT])
	_ensure_action("comic_skip", [KEY_ESCAPE])
	_build()
	show_panel(0)

func _ensure_action(action: String, codes: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for code in codes:
		var event := InputEventKey.new()
		event.physical_keycode = int(code)
		if not InputMap.action_has_event(action,event):
			InputMap.action_add_event(action,event)

func _input(event: InputEvent) -> void:
	if _closing or not is_visible_in_tree():
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.is_action("comic_skip"):
		get_viewport().set_input_as_handled()
		_event_frame = Engine.get_process_frames()
		_toggle_choices()
		return
	if is_instance_valid(_choices):
		return
	if event.is_action("comic_next") or event.is_action("comic_back"):
		get_viewport().set_input_as_handled()
		_event_frame = Engine.get_process_frames()
		if event.is_action("comic_back"):
			previous_panel()
		else:
			next_panel()

func _process(_delta: float) -> void:
	if _closing or not is_visible_in_tree() or Engine.get_process_frames()-_event_frame <= 1:
		return
	if _pressed("comic_skip") or _pressed("pause_game"):
		_toggle_choices()
	elif not is_instance_valid(_choices):
		if _pressed("comic_back"):
			previous_panel()
		elif _pressed("comic_next") or _pressed("interact") or _pressed("jump"):
			next_panel()

func _pressed(action: String) -> bool:
	return InputMap.has_action(action) and Input.is_action_just_pressed(action)

func _label(text: String, rect: Rect2, font_size: int, color: Color = PAPER) -> Label:
	var n := Label.new()
	n.text = text
	n.position = rect.position
	n.size = rect.size
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.add_theme_font_size_override("font_size",font_size)
	n.add_theme_color_override("font_color",color)
	add_child(n)
	return n

func _button(text: String, rect: Rect2, action: Callable, primary: bool = false) -> Button:
	var button := Button.new()
	button.text = text
	button.position = rect.position
	button.size = rect.size
	DispatchSkin.style_button(button,primary)
	button.add_theme_font_size_override("font_size",17)
	button.pressed.connect(action)
	add_child(button)
	return button

func _build() -> void:
	var backing := ColorRect.new()
	backing.color = Color("211a26")
	backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backing)
	backing.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label(Loc.t("序章"),Rect2(168,27,190,35),25)
	_options_button = _button(Loc.t("序章选项   Esc"),Rect2(927,23,181,45),_toggle_choices)
	DispatchSkin.style_link(_options_button)
	_picture = TextureRect.new()
	_picture.name = "ComicImage"
	_picture.position = Vector2(159,73)
	_picture.size = Vector2(962,429)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_picture)
	DispatchSkin.rule(self,Rect2(168,526,944,1),Color("8a6d79"))
	_caption_title = _label("",Rect2(169,545,272,52),28)
	_caption_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_speaker = _label("",Rect2(433,535,678,23),15,GOLD)
	_caption = _label("",Rect2(433,538,678,77),20,Color("e1d3d5"))
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_back_button = _button(Loc.t("← 上一格"),Rect2(157,634,142,44),previous_panel)
	DispatchSkin.style_link(_back_button)
	_counter = _label("",Rect2(350,639,111,32),14,GOLD)
	_counter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for i in range(6):
		var index := i
		var pip := _button(str(i+1),Rect2(477+i*30,638,28,32),func(): show_panel(index))
		pip.focus_mode = Control.FOCUS_NONE
		DispatchSkin.style_link(pip)
		pip.add_theme_font_size_override("font_size",13)
		_pips.append(pip)
	_overview_button = _button(Loc.t("查看整页"),Rect2(729,634,146,44),func(): show_panel(6))
	DispatchSkin.style_link(_overview_button)
	_next_button = _button(Loc.t("下一格  →"),Rect2(905,631,204,49),next_panel,true)
	_next_button.grab_focus()

func _toggle_choices() -> void:
	if is_instance_valid(_choices):
		remove_child(_choices)
		_choices.queue_free()
		_choices = null
		for button in [_next_button,_back_button,_options_button,_overview_button]:
			button.focus_mode = Control.FOCUS_ALL
		_next_button.grab_focus()
		return
	var scrim := ColorRect.new()
	scrim.color = Color("1b1420bd")
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(scrim)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_choices = scrim
	for button in [_next_button,_back_button,_options_button,_overview_button]:
		button.focus_mode = Control.FOCUS_NONE
	var panel := Panel.new()
	panel.position = Vector2(375,211)
	panel.size = Vector2(530,292)
	panel.add_theme_stylebox_override("panel",DispatchSkin.surface(Color("2d2234"),Color("8a6d79"),8,10))
	scrim.add_child(panel)
	var title := _label(Loc.t("序章"),Rect2(26,19,478,46),27)
	remove_child(title)
	panel.add_child(title)
	var choices := [[Loc.t("继续阅读"),_toggle_choices],[Loc.t("跳过序章，开始值班"),skip_story]]
	if can_return_to_title: choices.append([Loc.t("返回标题"),_return_to_title])
	for index in range(choices.size()):
		var action := _button(str(choices[index][0]),Rect2(27,77+index*60,476,45),choices[index][1],index==0)
		remove_child(action)
		panel.add_child(action)
		if index==0: action.grab_focus()

func _return_to_title() -> void:
	_closing = true
	returned_to_title.emit()

func show_panel(index: int) -> void:
	if _closing:
		return
	current_panel = clampi(index,0,6)
	panel_changed.emit(current_panel)
	highest_seen = maxi(highest_seen,mini(current_panel,5))
	if current_panel == 6:
		_picture.texture = StoryArt
		_counter.text = Loc.t("全页")
		_next_button.text = Loc.t("开始值班 →")
	else:
		var atlas := AtlasTexture.new()
		atlas.atlas = StoryArt
		var cell := Vector2(float(StoryArt.get_width())/3.0,float(StoryArt.get_height())/2.0)
		atlas.region = Rect2(Vector2(current_panel%3,int(current_panel/3))*cell+Vector2(3,3),cell-Vector2(6,6))
		atlas.filter_clip = true
		_picture.texture = atlas
		_counter.text = "%d / 6" % (current_panel+1)
		_next_button.text = Loc.t("开始值班 →" if current_panel == 5 else "下一格 →")
	var line_id := "CM-%02d" % (current_panel + 1)
	_caption_title.add_theme_font_size_override("font_size",24 if Loc.is_en() else 28)
	_caption_title.text = Loc.text("comic.title." + line_id,TITLES[current_panel])
	_speaker.text = Loc.t(SPEAKERS[current_panel])
	_speaker.visible = not _speaker.text.is_empty()
	_caption.position.y = 558.0 if _speaker.visible else 538.0
	_caption.size.y = 62.0 if _speaker.visible else 77.0
	_caption.add_theme_font_size_override("font_size",18 if Loc.is_en() else 20)
	_caption.text = Loc.line_text(line_id,CAPTIONS[current_panel])
	_overview_button.visible = current_panel == 5
	_back_button.disabled = current_panel==0
	for i in range(_pips.size()):
		_pips[i].disabled = i>highest_seen
		_pips[i].modulate = Color.WHITE if current_panel==6 or i==current_panel else Color("a997a7")
	if is_instance_valid(_fade):
		_fade.kill()
	_picture.modulate.a = 1.0 if reduced_motion else 0.81
	if not reduced_motion:
		_fade = create_tween()
		_fade.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_fade.tween_property(_picture,"modulate:a",1.0,0.16)

func next_panel() -> void:
	if current_panel < 5:
		show_panel(current_panel+1)
	else:
		_finish()

func previous_panel() -> void:
	show_panel(maxi(0,current_panel-1))

func skip_story() -> void:
	_finish()

func _finish() -> void:
	if _closing:
		return
	_closing = true
	if is_instance_valid(_fade):
		_fade.kill()
	finished.emit()
