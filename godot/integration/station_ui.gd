extends CanvasLayer

const Loc = preload("res://integration/loc.gd")

const Rooms = preload("res://integration/rooms.gd")
const Lines = preload("res://integration/lines.gd")
const MapSheet = preload("res://integration/map_sheet.gd")
const Comic = preload("res://campaign/comic_intro.gd")
const COVER = preload("res://campaign/art-v06/cover-v06.png")
const DispatchSkin = preload("res://integration/dispatch_skin.gd")
const OpeningGraphics = preload("res://integration/opening_graphics.gd")
const EndingPanel = preload("res://integration/ending_panel.gd")
const PAPER := DispatchSkin.PAPER
const PANEL := DispatchSkin.PANEL
const INK := Color("312336")
const BRASS := DispatchSkin.BRASS
const RULE := DispatchSkin.RULE
const MUTED := DispatchSkin.QUIET

var game: Node
var page := ""
var root: Control
var hud: Control
var overlay: Control
var title_label: Label
var subtitle: Label
var tools_label: Label
var notice_label: Label
var opening_ticket: Panel
var opening_tag: Label
var opening_task: Label
var notice_clock := 0.0
var notice_fixture := ""
var notice_source := ""
var notice_english := ""
var notice_tint := PAPER
var interaction_fixture := ""
var active_target_id := ""
var depth_help_seen := false
var room_plate: Panel
var context_bar: Panel
var context_cap: Panel
var context_key: Label
var context_pin: Polygon2D
var station_context := false
var common_context_skin: StyleBoxFlat
var station_context_skin: StyleBoxFlat
var station_shortcuts: Control
var status_plate: Panel
var status_tag: Label
var spirit_time: Dictionary
var spirit_tether: Dictionary
var passage_timer: Dictionary
var current_context := ""
var language_buttons: Array[Button] = []
var language_feedback: Label

func _ready() -> void:
	layer = 20
	process_mode = PROCESS_MODE_ALWAYS
	root = Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_hud()

func _process(delta: float) -> void:
	if notice_clock > 0.0 and page == "game":
		notice_clock -= delta
		if notice_clock <= 0.0:
			notice_label.get_parent().visible = false

func _skin(fill: Color, stroke: Color, radius := 7) -> StyleBoxFlat:
	return DispatchSkin.surface(fill,stroke,radius)

func _box(parent: Control, rect: Rect2, fill: Color, stroke := RULE, radius := 8) -> Panel:
	var panel := Panel.new()
	panel.position = rect.position
	panel.size = rect.size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel",_skin(fill,stroke,radius))
	parent.add_child(panel)
	return panel

func _label(parent: Control, text: String, rect: Rect2, points: int, color := PAPER) -> Label:
	var label := Label.new()
	label.position = rect.position
	label.size = rect.size
	label.text = Loc.t(text)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	DispatchSkin.label_ink(label,points,color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func _button(parent: Control, text: String, rect: Rect2, callback: Callable, primary := false) -> Button:
	var button := Button.new()
	button.position = rect.position
	button.size = rect.size
	button.text = Loc.t(text)
	DispatchSkin.style_button(button,primary)
	button.pressed.connect(func():
		game.play_cue("tap")
		callback.call()
	)
	parent.add_child(button)
	return button

func _build_hud() -> void:
	hud = Control.new()
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room_plate = _box(hud,Rect2(27,19,276,63),DispatchSkin.HUD_INK,Color.TRANSPARENT,5)
	DispatchSkin.rule(room_plate,Rect2(0,12,2,25),BRASS)
	title_label = _label(room_plate,"",Rect2(14,5,248,31),22)
	title_label.max_lines_visible = 1
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	subtitle = _label(room_plate,"",Rect2(14,36,248,20),14,MUTED)
	subtitle.max_lines_visible = 1
	subtitle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	opening_ticket = _box(hud,Rect2(31,15,480,64),Color.TRANSPARENT,Color.TRANSPARENT)
	DispatchSkin.rule(opening_ticket,Rect2(0,4,2,35),Color("c59666"))
	opening_tag = _label(opening_ticket,"",Rect2(13,0,405,21),14,Color("cba885"))
	opening_task = _label(opening_ticket,"",Rect2(12,20,440,35),24,Color("f4e0bf"))
	station_shortcuts = OpeningGraphics.ShortcutRail.new()
	station_shortcuts.position = Vector2(1090,684)
	station_shortcuts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(station_shortcuts)
	common_context_skin = _skin(DispatchSkin.HUD_INK,DispatchSkin.HUD_EDGE,5)
	station_context_skin = _skin(Color("211d24f7"),Color("ac845e"),2)
	station_context_skin.border_width_left = 2
	context_bar = _box(hud,Rect2(26,651,450,38),DispatchSkin.HUD_INK,DispatchSkin.HUD_EDGE,5)
	context_pin = Polygon2D.new()
	context_pin.polygon = PackedVector2Array([Vector2(-5,-1),Vector2(0,5),Vector2(5,-1)])
	context_pin.color = Color("ac845e")
	context_pin.hide()
	context_bar.add_child(context_pin)
	context_cap = _box(context_bar,Rect2(7,6,32,26),BRASS,Color.TRANSPARENT,4)
	context_key = _label(context_cap,"",Rect2(0,0,32,26),14,INK)
	context_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tools_label = _label(context_bar,"",Rect2(13,0,410,38),17)
	var notice := _box(hud,Rect2(27,93,500,52),DispatchSkin.HUD_INK,Color.TRANSPARENT,5)
	notice_label = _label(notice,"",Rect2(13,5,474,42),17)
	notice_label.add_theme_constant_override("line_spacing",4)
	notice.hide()
	status_plate = _box(hud,Rect2(1031,19,222,67),DispatchSkin.HUD_INK,Color.TRANSPARENT,5)
	status_tag = _label(status_plate,"",Rect2(12,4,198,21),14,BRASS)
	spirit_time = _status_meter()
	spirit_tether = _status_meter()
	passage_timer = _status_meter()
	status_plate.hide()

func _status_meter() -> Dictionary:
	var line := _label(status_plate,"",Rect2(12,0,198,23),15)
	var track := ColorRect.new()
	track.position = Vector2(12,0)
	track.size = Vector2(198,3)
	track.color = Color("57495b")
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_plate.add_child(track)
	var fill := ColorRect.new()
	fill.size = track.size
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(fill)
	return {"label":line,"track":track,"fill":fill}

func _place_meter(meter: Dictionary, wording: String, y: float, ratio: float, tint: Color, visible: bool) -> float:
	meter.label.visible = visible
	meter.track.visible = visible and ratio >= 0.0
	if not visible:
		return y
	meter.label.text = wording
	meter.label.position.y = y
	meter.track.position.y = y+23.0
	meter.fill.color = tint
	meter.fill.size.x = meter.track.size.x * clampf(ratio,0.0,1.0)
	return y + (33.0 if ratio >= 0.0 else 25.0)

func _clear(next: String, pause: bool) -> void:
	language_feedback = null
	if is_instance_valid(overlay):
		root.remove_child(overlay)
		overlay.queue_free()
		overlay = null
	page = next
	get_tree().paused = pause
	hud.visible = page == "game"
	game.sync_audio()

func _overlay(next: String, opacity := 0.75) -> Control:
	_clear(next,true)
	overlay = Control.new()
	root.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var veil := ColorRect.new()
	veil.color = Color(0.085,0.057,0.10,opacity)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return overlay

func _ticket(next: String, title: String, width := 572.0, height := 380.0) -> Panel:
	var parent := _overlay(next,0.56)
	var panel := _box(parent,Rect2((1280-width)*0.5,(720-height)*0.5,width,height),PANEL,RULE,9)
	panel.add_theme_stylebox_override("panel",DispatchSkin.surface(PANEL,RULE,9,13))
	DispatchSkin.rule(panel,Rect2(0,19,3,33),BRASS)
	_label(panel,title,Rect2(24,11,width-48,48),25)
	DispatchSkin.rule(panel,Rect2(24,63,width-48,1),Color("6b5664"))
	return panel

func _cover(front: Control) -> void:
	var cover := TextureRect.new()
	cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.texture = COVER
	front.add_child(cover)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var falloff := Gradient.new()
	falloff.offsets = PackedFloat32Array([0.0,0.24,0.39,0.58,1.0])
	falloff.colors = PackedColorArray([Color("21142170"),Color("21142148"),Color("21142115"),Color("21142100"),Color("21142100")])
	var texture := GradientTexture2D.new()
	texture.gradient = falloff
	texture.fill_from = Vector2.ZERO
	texture.fill_to = Vector2(1,0)
	var shade := TextureRect.new()
	shade.texture = texture
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	front.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func show_language_gate() -> void:
	var front := _overlay("language",1.0)
	_cover(front)
	var wash := ColorRect.new()
	wash.color = Color("211624a9")
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	front.add_child(wash)
	wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := _box(front,Rect2(360,206,560,308),PANEL,RULE,9)
	DispatchSkin.rule(card,Rect2(0,19,3,41),BRASS)
	_label(card,"SHIFT MISSING",Rect2(26,12,508,39),27)
	_label(card,"",Rect2(26,52,508,32),19,BRASS).text = "选择语言   /   Select Language"
	DispatchSkin.rule(card,Rect2(26,88,508,1),Color("6b5664"))
	var english := _button(card,"English",Rect2(26,101,246,84),func(): _choose_language("en"))
	var chinese := _button(card,"简体中文",Rect2(288,101,246,84),func(): _choose_language("zh"))
	english.name = "ChooseEnglish"
	chinese.name = "ChooseChinese"
	english.focus_neighbor_left = chinese.get_path()
	english.focus_neighbor_right = chinese.get_path()
	chinese.focus_neighbor_left = english.get_path()
	chinese.focus_neighbor_right = english.get_path()
	language_buttons.assign([english,chinese])
	_label(card,"Night Shift Dispatch",Rect2(30,185,235,28),15,MUTED)
	_label(card,"",Rect2(292,185,235,28),15,MUTED).text = "完整简体中文 · 黄昏维修站"
	_label(card,"← / →   A / D     ·     Enter / Space",Rect2(26,221,508,24),15,BRASS)
	_label(card,"",Rect2(26,249,508,27),14,MUTED).text = "可在标题或设置随时切换   /   Switch anytime on Title or Settings"
	language_feedback = _label(card,"",Rect2(26,279,508,23),14,DispatchSkin.WARNING)
	language_buttons[0 if Loc.is_en() else 1].grab_focus()

func _input(event: InputEvent) -> void:
	if page != "language" or not event is InputEventKey or not event.pressed:
		return
	var key: Key = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if key not in [KEY_A,KEY_D,KEY_LEFT,KEY_RIGHT,KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
		return
	get_viewport().set_input_as_handled()
	if event.is_echo():
		return
	match key:
		KEY_A, KEY_LEFT: language_buttons[0].grab_focus()
		KEY_D, KEY_RIGHT: language_buttons[1].grab_focus()
		_: _choose_language("en" if language_buttons[0].has_focus() else "zh")

func _choose_language(code: String) -> void:
	if Loc.choose(code):
		_language_changed()
		show_title()
	else:
		_language_save_error()

func _toggle_language() -> void:
	if not Loc.toggle():
		_language_save_error()
		return
	_language_changed()
	match page:
		"pause": show_pause("language")
		"settings": show_settings("language")
		_: show_title("language")

func _language_changed() -> void:
	current_context = ""
	if notice_clock > 0.0 and not notice_source.is_empty(): _render_notice()
	station_shortcuts.queue_redraw()
	if game.has_method("on_language_changed"):
		game.on_language_changed()

func _language_save_error() -> void:
	if is_instance_valid(language_feedback):
		language_feedback.text = Loc.pick("语言设置无法保存。","Could not save language.")
		if page == "language":
			language_feedback.text = "语言设置无法保存。 / Could not save language."

func show_title(focus_action := "") -> void:
	var front := _overlay("title",1.0)
	_cover(front)
	if not Loc.is_en():
		var nameplate := _label(front,"S H I F T   M I S S I N G",Rect2(80,131,345,32),17,Color("d9b48b"))
		nameplate.autowrap_mode = TextServer.AUTOWRAP_OFF
	var wordmark := OpeningGraphics.Wordmark.new()
	wordmark.english = Loc.is_en()
	wordmark.position = Vector2(73,174)
	wordmark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	front.add_child(wordmark)
	DispatchSkin.rule(front,Rect2(81,268,315,1),Color("b48a6b82"))
	DispatchSkin.rule(front,Rect2(81,267,28,2),Color("d7ad7e"))
	var continuing: bool = game.save_found and game.visited_rooms.has("H0")
	var entry_copy := "今晚你值班。"
	if continuing:
		entry_copy = Loc.t("续档 · ") + Loc.room(game.room_id)
		if game.opens_ending_on_continue():
			entry_copy = "续档 · 已签收的值班簿"
	_label(front,entry_copy,Rect2(81,278,325,48),17,Color("d6c1bc"))
	var enter := _button(front,"继续值班" if continuing else "开始值班",Rect2(81,339,263,53),game.continue_game if continuing else game.new_game,true)
	enter.name = "PrimaryTitleAction"
	var flat := StyleBoxEmpty.new()
	for state in ["normal","hover","pressed","focus","disabled"]:
		enter.add_theme_stylebox_override(state,flat)
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		enter.add_theme_color_override(state,Color.TRANSPARENT)
	enter.add_child(OpeningGraphics.OrderFace.new())
	enter.grab_focus()
	var settings := _button(front,"设置",Rect2(69,414,230,43),show_settings)
	settings.name = "TitleSettings"
	DispatchSkin.style_link(settings)
	settings.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if focus_action == "settings": settings.grab_focus()
	if continuing:
		var restart := _button(front,"重新开始…",Rect2(69,460,230,43),_confirm_new)
		DispatchSkin.style_link(restart)
		restart.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if focus_action == "restart": restart.grab_focus()
	var language := _button(front,Loc.pick("语言 · 简体中文","Language · English"),Rect2(69,506 if continuing else 460,230,43),_toggle_language)
	language.tooltip_text = Loc.pick("切换为 English","Switch to 简体中文")
	language.name = "TitleLanguage"
	DispatchSkin.style_link(language)
	language.alignment = HORIZONTAL_ALIGNMENT_LEFT
	language_feedback = _label(front,"",Rect2(81,552,325,35),15,DispatchSkin.WARNING)
	if focus_action == "language": language.grab_focus()

func _confirm_new() -> void:
	var ticket := _ticket("new","重新开始值班？",544,259)
	_label(ticket,Loc.t("开始新工单会覆盖「%s」的当前进度。") % Loc.room(game.room_id),Rect2(24,79,496,53),19)
	var keep := _button(ticket,"保留当前进度",Rect2(24,173,238,50),show_title,true)
	_button(ticket,"开始新工单",Rect2(282,173,238,50),game.new_game)
	keep.grab_focus()

func show_game() -> void:
	_clear("game",false)
	update_hud()
	if is_instance_valid(game.world) and Rooms.is_sky(game.room_id):
		game.world.focus_handoff()

func show_comic() -> void:
	var parent := _overlay("comic",1)
	var comic := Comic.new()
	comic.reduced_motion = game.options.reduced_motion
	comic.can_return_to_title = true
	comic.returned_to_title.connect(game.abandon_to_title)
	comic.panel_changed.connect(func(index: int):
		game.play_cue("comic" if index == 0 else "page")
	)
	comic.finished.connect(func():
		show_game()
		game.remember_comic()
	)
	parent.add_child(comic)

func clear_notice() -> void:
	notice_clock = 0.0
	notice_fixture = ""
	notice_source = ""
	notice_english = ""
	notice_label.get_parent().hide()

func begin_interaction(candidate: Dictionary) -> void:
	interaction_fixture = str(candidate.get("id",""))

func end_interaction() -> void:
	interaction_fixture = ""

func set_sky_notice(speaker: String, text: String, duration: float) -> void:
	var use_speaker := speaker != str(Rooms.ROOMS[game.room_id][0])
	var wording := speaker + " · " + text if use_speaker else text
	var translated := Loc.english(speaker) + " · " + Loc.english(text) if use_speaker else Loc.english(text)
	set_notice(wording,PAPER,duration,false,translated)

func set_notice(text: String, tint := PAPER, duration := -1.0, local := true, english_override := "") -> void:
	var title: String = Rooms.title(game.room_id)
	if text in [title,Loc.room(game.room_id)]:
		return
	if text in ["身体已停好。WASD 出窍，Q 随时回身。",Loc.t("身体已停好。WASD 出窍，Q 随时回身。")]:
		return
	if text.ends_with("W/S 走进纵深；F 从同号锚点返回。") or text.ends_with(Loc.t("W/S 走进纵深；F 从同号锚点返回。")):
		clear_notice()
		if depth_help_seen:
			return
		depth_help_seen = true
		text = "W/S 走进纵深。"
		english_override = ""
		duration = 4.0
	elif text.ends_with("回到平面工作面，已接通的机关仍然有效。") or text.ends_with(Loc.t("回到平面工作面，已接通的机关仍然有效。")):
		clear_notice()
		return
	notice_source = text
	notice_english = english_override
	notice_tint = tint
	var text_width := _render_notice()
	var compact := text_width <= 480.0 if Loc.is_en() else text.length() <= 38
	notice_fixture = interaction_fixture if local and compact and not notice_label.text.contains("\n") else ""
	var long_notice := text_width > 595.0 if Loc.is_en() else text.length() > 55
	var reading_time := 6.5 if long_notice or notice_label.text.contains("\n") else 4.5
	notice_clock = minf(duration,reading_time) if duration > 0.0 else reading_time
	if not notice_fixture.is_empty():
		notice_clock = 2.5 if notice_label.text in [Loc.t("西侧闸门已通电。"),Loc.t("暖灯长凳 · 交接记录已保存。")] else 4.5

func _render_notice() -> float:
	var shown := notice_english if Loc.is_en() and not notice_english.is_empty() else Loc.t(notice_source)
	var face := notice_label.get_theme_font("font")
	var text_width := face.get_string_size(shown,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x
	notice_label.text = shown
	notice_label.add_theme_color_override("font_color",notice_tint)
	var panel := notice_label.get_parent() as Panel
	var width := clampf(text_width+32.0,140.0,548.0)
	notice_label.size = Vector2(width-26.0,0)
	var lines := maxi(1,notice_label.get_line_count())
	var height := lines*notice_label.get_line_height()+(lines-1)*4
	notice_label.position = Vector2(13,7)
	notice_label.size.y = height
	panel.size = Vector2(width,maxf(40.0,height+14.0))
	panel.show()
	return text_width

func refresh() -> void:
	update_hud()

func update_hud() -> void:
	if not game.active or not is_instance_valid(game.world):
		return
	var id: String = game.room_id
	var local_tag := id == "H0"
	station_shortcuts.visible = (local_tag and not game.seals.get("gravity",false)) or (id == "G1" and game.section == 0)
	if local_tag != station_context:
		station_context = local_tag
		context_bar.add_theme_stylebox_override("panel",station_context_skin if local_tag else common_context_skin)
	var sky: bool = Rooms.is_sky(id)
	var opening: bool = id == "G1" or (id == "H0" and not bool(game.seals.get("gravity",false)))
	var player_state: Dictionary = game.world.hud_state() if sky else game.world.player_status()
	hud.visible = page == "game" and not bool(player_state.get("ticket",false))
	var on_ceiling := float(player_state.get("gravity",1.0)) < 0.0
	var ghost := bool(player_state.get("ghost",false))
	room_plate.visible = not opening
	opening_ticket.visible = opening
	opening_task.visible = opening
	if opening:
		opening_tag.text = Loc.room(id)
		if id == "H0":
			opening_task.text = Loc.t("从左侧闸门出发" if game.completed_sections.get("P00",false) else "到拉闸工位接下夜班工单")
		elif game.section == 0:
			opening_task.text = Loc.t("领取重力许可")
			if game.can_use("gravity"):
				opening_task.text = Loc.t("沿顶轨走到出口" if on_ceiling else "走上顶轨")
		else:
			opening_task.text = Loc.t("沿顶轨越过断口，再落回地面")
	var notice := notice_label.get_parent() as Panel
	notice.visible = notice_clock > 0.0
	title_label.text = Loc.room(id)
	var sublevels: Array = Rooms.sections(id)
	var conditions: PackedStringArray = []
	if game.mode == "3D": conditions.append(Loc.pick("立体","Folded"))
	if on_ceiling and not ghost: conditions.append(Loc.t("倒挂"))
	var vault: bool = game.mode == "3D" and game.section_id() == "D09"
	if vault:
		conditions.clear()
		conditions.append(Loc.pick("下层已签" if game.flags.get("L9", false) else "下层待签", "Lower signed" if game.flags.get("L9", false) else "Lower pending"))
		conditions.append(Loc.pick("上层已签" if game.flags.get("H9", false) else "上层待签", "Upper signed" if game.flags.get("H9", false) else "Upper pending"))
	elif sublevels.size() > 1:
		conditions.append("%d / %d" % [game.section+1,sublevels.size()])
	subtitle.text = "   ·   ".join(conditions)
	subtitle.visible = not conditions.is_empty()
	room_plate.size.y = 63.0 if subtitle.visible else 42.0
	_update_status(player_state)
	var hint := ""
	var point := Vector2.INF
	var inverted := on_ceiling
	active_target_id = ""
	if sky:
		hint = str(player_state.get("action",""))
		point = player_state.get("point",Vector2.INF)
		if ghost:
			hint = ""
	elif ghost:
		if not notice_fixture.is_empty(): clear_notice()
	else:
		var candidate: Dictionary = game.world.nearest_interaction()
		if not notice_fixture.is_empty() and str(candidate.get("id","")) != notice_fixture:
			clear_notice()
		var anchor: Dictionary = game.world.nearest_anchor() if game.can_use("dimension") else {}
		if not candidate.is_empty():
			if candidate.get("kind","") == "anchor":
				if not anchor.is_empty(): hint = _anchor_label(anchor)
			else:
				hint = _opening_action(candidate)
				var ready: bool = game.world._requirements_met(candidate)
				if not ready and game.mode != "3D" and id not in ["H0","G1"]:
					hint = "E 查看联锁状态"
				elif not hint.is_empty() and not hint.begins_with("E "):
					hint = "E " + hint
			if not hint.is_empty():
				var target: Dictionary = anchor if candidate.get("kind","") == "anchor" else candidate
				active_target_id = str(target.id)
				point = _fixture_point(target)
		elif not anchor.is_empty():
			hint = _anchor_label(anchor)
			active_target_id = str(anchor.id)
			point = _fixture_point(anchor)
		elif opening and id == "H0" and not game.completed_sections.get("P00",false):
			hint = "A/D 移动"
		if hint.is_empty() and opening and id == "G1" and game.can_use("gravity"):
			if game.section == 0 and not on_ceiling: hint = "G 翻转重力"
			if game.section == 1: hint = "Space 跳过断口"
		if opening:
			var key := str(candidate.get("id",""))
			var focused_task: bool = (id == "H0" and key == ("west" if game.completed_sections.get("P00",false) else "night_door")) or (id == "G1" and candidate.get("kind","") == "permit" and not hint.is_empty())
			opening_task.visible = not focused_task
		if not notice_fixture.is_empty() and notice_clock > 0.0:
			point = _fixture_point(candidate)
			hint = ""
	if vault and not ghost:
		hint = game.world.vault_route_hint()
		point = Vector2.INF
	elif game.section_id() == "D09" and not ghost and game._has_seal("dimension"):
		var at: Vector2 = game.world.player.global_position
		if at.x > 1270.0 and not on_ceiling:
			hint = Loc.pick("G 倒挂，回 D 盘按 F 找暗门", "G Invert, then press F at D to reach the archive door")
			point = Vector2.INF
	_show_context(hint,point,inverted,game.mode == "3D")
	notice.visible = notice_clock > 0.0
	_place_notice(notice,point,inverted,opening)

func _place_notice(panel: Panel, point: Vector2, inverted: bool, opening: bool) -> void:
	if not panel.visible:
		return
	panel.position = Vector2(27.0,81.0 if opening or subtitle.visible else 70.0)
	if notice_fixture.is_empty() or not Rect2(10,80,hud.size.x-20,hud.size.y-110).has_point(point):
		return
	var x := clampf(point.x-panel.size.x*0.5,16.0,hud.size.x-panel.size.x-16.0)
	var y := point.y+40.0 if inverted else point.y-42.0-panel.size.y
	panel.position = Vector2(x,clampf(y,80.0,hud.size.y-panel.size.y-14.0))

func _anchor_label(anchor: Dictionary) -> String:
	if not game.world.player.is_on_floor():
		return Loc.t("在 %s 锚点站稳") % anchor.id
	return Loc.t("F %s 锚点 · %s") % [anchor.id,Loc.t("折回平面" if game.mode == "3D" else "展开立体")]

func _fixture_point(candidate: Dictionary) -> Vector2:
	if game.mode == "3D":
		var at: Vector3 = game.world.vec(candidate.pos)
		if game.world.camera.is_position_behind(at):
			return Vector2.INF
		var projected: Vector2 = game.world.camera.unproject_position(at)
		if candidate.get("id","") == "cabinet_back":
			projected.y -= 36.0
		return projected
	var fixture: Vector2 = game.world.vector(candidate.pos)
	if game.room_id == "H0":
		match str(candidate.id):
			"night_door": fixture.y -= 26.0
			"west": fixture.y -= 53.0
			"cabinet": fixture.y -= 72.0
			"final_lift": fixture.y -= 57.0
	elif game.room_id == "R0":
		match str(candidate.id):
			"trial_chair": fixture.y -= 30.0
			"trial_receipt": fixture.y -= 19.0
	return game.world.get_global_transform_with_canvas() * fixture

func _update_status(state: Dictionary) -> void:
	var timer := float(state.get("timer",0.0))
	var ghost := bool(state.get("ghost",false))
	status_plate.visible = timer > 0.0 or ghost
	if not status_plate.visible:
		return
	var can_recall := bool(state.get("can_recall",true))
	var unlimited := bool(state.get("unlimited_time",game.options.get("unlimited_spirit",false)))
	var bounded := not bool(state.get("unlimited_distance",false))
	var remaining := float(state.get("time_left",7.0))
	var distance := clampf(float(state.get("distance_ratio",0.0)),0.0,1.0)
	status_tag.visible = ghost
	status_tag.text = Loc.t(("WASD · Space/C · Q 回身" if game.mode == "3D" else "WASD 移动 · Q 回身") if can_recall else "WASD 驾驭风向")
	var time_copy := Loc.t("魂行不限时") if unlimited else Loc.t("魂行剩余 %.1f 秒") % remaining
	var time_ratio := -1.0 if unlimited else remaining / maxf(0.1,float(state.get("time_limit",7.0)))
	var y := 27.0 if ghost else 7.0
	y = _place_meter(spirit_time,time_copy,y,time_ratio,DispatchSkin.WARNING if remaining < 2.0 else DispatchSkin.SOUL,ghost and (can_recall or not unlimited))
	var tether_copy := Loc.t("牵引将尽 · %d%%" if distance > 0.85 else "牵引距离 · %d%%") % roundi(distance*100.0)
	y = _place_meter(spirit_tether,tether_copy,y,distance,DispatchSkin.WARNING if distance > 0.85 else DispatchSkin.SOUL,ghost and bounded)
	var passage_copy := Loc.t("上层通道 · %.1f 秒") % timer
	y = _place_meter(passage_timer,passage_copy,y,timer/5.0,DispatchSkin.WARNING if timer < 1.5 else BRASS,timer > 0.0)
	status_plate.size.y = y + 5.0

func _opening_action(candidate: Dictionary) -> String:
	if game.room_id == "H0":
		match str(candidate.id):
			"night_door": return "E 接下夜班工单" if not game.completed_sections.get("P00",false) else ""
			"west": return "E 前往倒班车间" if game.fixture_ready(candidate) else "E 查看未通电的闸门"
			"cabinet": return "E 穿过收件柜" if game.fixture_ready(candidate) else "E 查看收件柜"
			"final_lift": return "E 乘电梯" if game.fixture_ready(candidate) else "E 查看电梯"
			"east_switch": return "E 查看检修牌"
			"soul_return", "wind_cover", "top_run", "north", "east_roof":
				if not game.fixture_ready(candidate): return "E 查看封闭通道"
	if candidate.get("route","") == "archive_door" and game.fixture_ready(candidate):
		return "E 通过折页暗门" if game._has_seal("dimension") else "E 签发维度王印"
	if candidate.get("kind","") == "recall" and game.has_method("recall_ready") and not game.recall_ready():
		return "E 查看总机联锁"
	if candidate.get("kind","") == "permit" and game.can_use(str(candidate.get("ability",""))):
		return ""
	return game.world.get_context_hint()

func _show_context(hint: String, point := Vector2.INF, inverted := false, folded := false) -> void:
	hint = Loc.t(hint)
	context_bar.visible = not hint.is_empty()
	if hint != current_context:
		current_context = hint
		var action := ""
		var words := hint
		for prefix in ["A/D","WASD","Space","E","F","G","Q","J"]:
			if hint.begins_with(prefix+" "):
				action = prefix
				words = hint.substr(prefix.length()).strip_edges().trim_prefix("·").strip_edges()
				break
		var cap_width := maxf(29.0,context_key.get_theme_font("font").get_string_size(action,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x+14.0)
		context_cap.visible = not action.is_empty()
		context_cap.size.x = cap_width
		context_key.size.x = cap_width
		context_key.text = action
		var inset := 13.0 if action.is_empty() else cap_width+16.0
		var width := minf(490.0-inset,ceilf(tools_label.get_theme_font("font").get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x)+6.0)
		context_bar.size.x = maxf(75.0,width+inset+10.0)
		tools_label.position.x = inset
		tools_label.text = words
		tools_label.size = Vector2(width,0.0)
		var lines := maxi(1,tools_label.get_line_count())
		var height := maxf(38.0,float(lines*tools_label.get_line_height()+(lines-1)*3)+12.0)
		context_bar.size.y = height
		tools_label.size.y = height
		context_cap.position.y = (height-context_cap.size.y)*0.5
	var anchored := Rect2(10,85,hud.size.x-20,hud.size.y-116).has_point(point)
	context_pin.visible = station_context and anchored and not hint.is_empty()
	if not anchored:
		context_bar.position = Vector2(26,hud.size.y-context_bar.size.y-29.0)
	else:
		var y := point.y+42.0 if inverted else point.y-context_bar.size.y-(24.0 if folded else 46.0)
		context_bar.position = Vector2(clampf(point.x-context_bar.size.x*0.5,16.0,hud.size.x-context_bar.size.x-16.0),clampf(y,85.0,hud.size.y-context_bar.size.y-15.0))
		context_pin.position = Vector2(clampf(point.x-context_bar.position.x,8.0,context_bar.size.x-8.0),0.0 if inverted else context_bar.size.y)
		context_pin.rotation = PI if inverted else 0.0

func toggle_map() -> void:
	if page == "map":
		show_game()
		return
	var parent := _overlay("map",0.45)
	var board := _box(parent,Rect2(59,55,1162,610),Color("2d252d"),Color("7c6454"),3)
	DispatchSkin.rule(board,Rect2(8,9,2,590),Color("694f49"))
	DispatchSkin.rule(board,Rect2(26,22,2,32),Color("c89967"))
	_label(board,"线路图",Rect2(39,14,220,49),30,Color("f4dfbd"))
	var close := _button(board,"关闭地图   M",Rect2(979,19,149,40),show_game)
	DispatchSkin.style_link(close)
	close.grab_focus()
	DispatchSkin.rule(board,Rect2(26,74,1102,1),Color("896954"))
	_label(board,"当前位置",Rect2(27,104,238,24),15,BRASS)
	_label(board,Loc.room(game.room_id),Rect2(25,132,242,68),29)
	if game.seal_count() > 0:
		DispatchSkin.rule(board,Rect2(27,340,203,1),Color("746178"))
		_label(board,Loc.t("王印  %d / 5") % game.seal_count(),Rect2(27,354,229,29),17,BRASS)
		var stamps: PackedStringArray = []
		for seal in Rooms.SEALS:
			if game.seals.get(seal,false): stamps.append(Loc.t(Rooms.TITLES[seal]))
		_label(board," · ".join(stamps),Rect2(27,387,227,64),16,MUTED)
	if Rooms.is_sky(game.room_id) or not game.feathers.is_empty():
		_label(board,Loc.t("魂羽  %d / 5") % game.feathers.size(),Rect2(27,463,228,32),17,BRASS)
		var last_feather := _missing_feather_note()
		if not last_feather.is_empty():
			var guidance := _label(board,last_feather,Rect2(27,501,220,82),16)
			guidance.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	var sheet := MapSheet.new()
	sheet.game = game
	sheet.position = Vector2(274,93)
	sheet.size = Vector2(856,488)
	board.add_child(sheet)

func show_pause(focus_key := "") -> void:
	var parent := _overlay("pause",0.37)
	var card := _box(parent,Rect2(658,96,558,529),PANEL,Color("725d73"),8)
	_label(card,"值班暂停",Rect2(24,16,290,46),29)
	var settings := _button(card,"设置",Rect2(343,18,191,42),show_settings)
	settings.name = "PauseSettings"
	_label(card,Loc.room(game.room_id),Rect2(25,66,495,29),17,BRASS)
	var resume := _button(card,"继续值班",Rect2(24,108,510,49),show_game,true)
	resume.alignment = HORIZONTAL_ALIGNMENT_LEFT
	DispatchSkin.rule(card,Rect2(24,178,510,1),Color("725d73"))
	_volume_row(card,"配乐","music_volume",0.72,198)
	_volume_row(card,"音效","effects_volume",0.82,240)
	var mute := _button(card,_setting_caption("muted"),Rect2(17,289,185,40),func(): _toggle_in_pause("muted"))
	var motion := _button(card,_setting_caption("reduced_motion"),Rect2(205,289,293,40),func(): _toggle_in_pause("reduced_motion"))
	var spirit := _button(card,_setting_caption("unlimited_spirit"),Rect2(17,331,244,40),func(): _toggle_in_pause("unlimited_spirit"))
	var language := _button(card,Loc.pick("切换为 English","Switch to 简体中文"),Rect2(268,331,244,40),_toggle_language)
	language.name = "PauseLanguage"
	for setting in [mute,motion,spirit,language]:
		DispatchSkin.style_link(setting)
		setting.alignment = HORIZONTAL_ALIGNMENT_LEFT
	DispatchSkin.rule(card,Rect2(24,379,510,1),Color("725d73"))
	var hint := _button(card,"查看当前提示",Rect2(17,395,219,42),show_hint)
	var leave := _button(card,"返回标题",Rect2(268,395,227,42),game.abandon_to_title)
	for action in [hint,leave]:
		DispatchSkin.style_link(action)
		action.alignment = HORIZONTAL_ALIGNMENT_LEFT
	language_feedback = _label(card,"",Rect2(26,437,497,26),15,DispatchSkin.WARNING)
	_label(card,"续档会回到最近的保存点。",Rect2(26,469,497,28),15,MUTED)
	match focus_key:
		"muted": mute.grab_focus()
		"reduced_motion": motion.grab_focus()
		"unlimited_spirit": spirit.grab_focus()
		"language": language.grab_focus()
		"hint": hint.grab_focus()
		"settings": settings.grab_focus()
		_: resume.grab_focus()

func _toggle_in_pause(key: String) -> void:
	game.options[key] = not game.options[key]
	game.sync_audio()
	game._save()
	show_pause(key)

func _missing_feather_note() -> String:
	if game.feathers.size() != 4:
		return ""
	return load("res://integration/sky_route.gd").missing_feather_note(game.feathers.keys())


func show_hint() -> void:
	var card := _ticket("hint","当前工单",680,375)
	var hints: Array = game.current_level.get("hints",[])
	var copy: String = game.work_order()
	if copy.is_empty():
		var translated_hints := PackedStringArray()
		for hint in hints: translated_hints.append(Loc.t(str(hint)))
		copy = "\n".join(translated_hints)
	if Rooms.is_sky(game.room_id):
		copy = game.world.route_hint()
		var last_feather := _missing_feather_note()
		if not last_feather.is_empty():
			copy += "\n\n" + Loc.t(last_feather)
	if copy.is_empty():
		copy = game.last_notice if not game.last_notice.is_empty() else "查看房间里的交接铭牌。"
	_label(card,copy,Rect2(21,77,629,162),18)
	var keys := Loc.t("M 地图   ·   Esc 暂停")
	if not Rooms.is_sky(game.room_id): keys += Loc.t("   ·   R 回安全工位")
	if game.mode == "3D": keys += Loc.t("   ·   W/S 纵深")
	DispatchSkin.rule(card,Rect2(24,248,632,1),Color("6b5664"))
	_label(card,keys,Rect2(24,253,632,34),15,MUTED)
	_button(card,"返回",Rect2(22,300,636,48),func(): show_pause("hint")).grab_focus()

func show_settings(focus_key := "category-game") -> void:
	var categories := {"game":"游戏","audio":"声音与画面","controls":"操作"}
	var category := focus_key.trim_prefix("category-")
	if focus_key in ["muted","reduced_motion"]:
		category = "audio"
	if not categories.has(category):
		category = "game"

	var parent := _overlay("settings",0.64)
	var panel := _box(parent,Rect2(0,0,900,538),PANEL,Color("725d73"),10)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.offset_left = -450
	panel.offset_right = 450
	panel.offset_top = -269
	panel.offset_bottom = 269
	panel.add_theme_stylebox_override("panel",DispatchSkin.surface(PANEL,Color("725d73"),10,16))
	DispatchSkin.rule(panel,Rect2(0,23,3,36),BRASS)
	_label(panel,"设置",Rect2(28,18,350,51),29)
	DispatchSkin.rule(panel,Rect2(26,83,848,1),Color("6b5664"))
	DispatchSkin.rule(panel,Rect2(239,104,1,342),Color("6b5664"))
	DispatchSkin.rule(panel,Rect2(26,466,848,1),Color("6b5664"))

	var tabs: Array[Button] = []
	for id: String in categories:
		var selected := id == category
		var y := 105.0 + 60.0 * tabs.size()
		var tab := _button(panel,str(categories[id]),Rect2(26,y,192,48),show_settings.bind("category-" + id))
		DispatchSkin.style_link(tab)
		tab.name = "SettingsTab-" + id
		tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if selected:
			var tab_skin := DispatchSkin.surface(Color("4b384b"),Color("8e6e64"),6)
			tab_skin.content_margin_left = 12
			tab_skin.content_margin_right = 12
			tab.add_theme_stylebox_override("normal",tab_skin)
			DispatchSkin.rule(tab,Rect2(0,7,3,34),BRASS)
		tabs.append(tab)

	var content := Control.new()
	content.position = Vector2(263,107)
	content.size = Vector2(609,344)
	panel.add_child(content)
	var controls: Array[Control] = []
	var selected_control: Control
	match category:
		"game":
			_label(content,"语言",Rect2(0,4,257,49),20)
			var language := _button(content,Loc.pick("简体中文","English"),Rect2(396,9,213,39),_toggle_language)
			language.name = "SettingsLanguage"
			language.tooltip_text = Loc.pick("切换为 English","Switch to 简体中文")
			language_feedback = _label(content,"",Rect2(0,152,609,30),15,DispatchSkin.WARNING)
			controls.append(language)
			controls.append(_settings_toggle_row(content,"魂行不限时","关闭魂行倒计时，保留牵引范围。","unlimited_spirit",76))
			if focus_key == "language":
				selected_control = language
		"audio":
			controls.append(_volume_row(content,"配乐","music_volume",0.72,13,609))
			controls.append(_volume_row(content,"音效","effects_volume",0.82,73,609))
			controls.append(_settings_toggle_row(content,"静音","同时关闭配乐与音效。","muted",130))
			controls.append(_settings_toggle_row(content,"减少动态效果","降低部分动画与闪光。","reduced_motion",209))
			if focus_key == "muted":
				selected_control = controls[2]
			elif focus_key == "reduced_motion":
				selected_control = controls[3]
		"controls":
			_settings_bindings(content)

	var back := _button(panel,"返回",Rect2(26,482,150,39),_back_from_settings)
	back.name = "BackSettings"
	var active_tab: Button = tabs[categories.keys().find(category)]
	for i in tabs.size():
		var current := tabs[i]
		current.focus_neighbor_top = current.get_path_to(tabs[posmod(i-1,tabs.size())])
		current.focus_neighbor_bottom = current.get_path_to(tabs[(i+1)%tabs.size()])
		current.focus_neighbor_right = current.get_path_to(controls[0] if not controls.is_empty() else back)
	for control in controls:
		if control is Button:
			control.focus_neighbor_left = control.get_path_to(active_tab)
	if is_instance_valid(selected_control):
		selected_control.grab_focus()
	else:
		active_tab.grab_focus()


func _settings_toggle_row(parent: Control, title: String, detail: String, key: String, y: float) -> Button:
	DispatchSkin.rule(parent,Rect2(0,y,609,1),Color("584554"))
	_label(parent,title,Rect2(0,y+10,367,29),20)
	_label(parent,detail,Rect2(0,y+41,380,26),15,MUTED)
	var toggle := _button(parent,"开启" if game.options[key] else "关闭",Rect2(396,y+21,213,39),_toggle.bind(key))
	toggle.name = "Option" + key.to_pascal_case()
	toggle.tooltip_text = Loc.t(title)
	return toggle


func _settings_bindings(parent: Control) -> void:
	var bindings := [
		["移动 / 纵深","A / D  ·  W / S"],
		["跳跃 / 飞行升降","Space  ·  W / S / C"],
		["互动","E"],
		["翻转重力 / 魂行 / 折页","G / Q / F"],
		["攻击","Shift / J / 左键"],
		["地图 / 暂停 / 安全工位","M / Esc / R"],
	]
	for i in bindings.size():
		var y := 9.0 + i * 48.0
		if i != 0:
			DispatchSkin.rule(parent,Rect2(0,y-2,609,1),Color("584554"))
		_label(parent,str(bindings[i][0]),Rect2(0,y,350,41),18)
		var keys := _box(parent,Rect2(366,y+4,243,33),Color("211a26"),Color("655160"),5)
		var key_text := _label(keys,str(bindings[i][1]),Rect2(6,0,231,33),16,BRASS)
		key_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label(parent,"能力键在取得许可后可用。",Rect2(0,300,609,31),15,MUTED)


func _setting_caption(key: String) -> String:
	if key == "muted":
		return Loc.t("全部声音   ") + Loc.t("关闭" if game.options.muted else "开启")
	if key == "unlimited_spirit":
		return Loc.t("魂行不限时   ") + Loc.t("开启" if game.options.unlimited_spirit else "关闭")
	return Loc.t("减少动态效果   ") + Loc.t("开启" if game.options.reduced_motion else "关闭")

func _volume_row(card: Control, title: String, key: String, default: float, y: float, settings_width := 0.0) -> HSlider:
	_label(card,title,Rect2(0 if settings_width > 0.0 else 25,y,110 if settings_width > 0.0 else 92,28),19)
	var percent := _label(card,"",Rect2(settings_width-56 if settings_width > 0.0 else 480,y,56,28),16,BRASS)
	percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var slider := HSlider.new()
	slider.name = key
	slider.position = Vector2(200 if settings_width > 0.0 else 126,y+4)
	slider.size = Vector2(settings_width-282 if settings_width > 0.0 else 330,24)
	slider.focus_mode = Control.FOCUS_ALL
	slider.add_theme_stylebox_override("focus",DispatchSkin.focus_ring())
	var track := _skin(Color("201825"),Color("645165"),4)
	track.content_margin_top = 3.0
	track.content_margin_bottom = 3.0
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = BRASS
	fill.border_color = BRASS
	slider.add_theme_stylebox_override("slider",track)
	slider.add_theme_stylebox_override("grabber_area",fill)
	slider.add_theme_stylebox_override("grabber_area_highlight",fill)
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = float(game.options.get(key,default))
	slider.tooltip_text = Loc.t(title) + Loc.t("音量 · 方向键调整")
	percent.text = "%d%%" % roundi(slider.value*100)
	slider.value_changed.connect(func(value: float):
		percent.text = "%d%%" % roundi(value*100)
		game.options[key] = value
		game.sync_audio()
		game._save()
	)
	slider.drag_ended.connect(func(changed: bool):
		if changed and key == "effects_volume":
			game.play_cue("tap")
	)
	card.add_child(slider)
	return slider

func _toggle(id: String) -> void:
	game.options[id] = not game.options[id]
	game.sync_audio()
	game._save()
	var button := overlay.find_child("Option" + id.to_pascal_case(),true,false) as Button
	if is_instance_valid(button):
		button.text = Loc.t("开启" if game.options[id] else "关闭")

func _back_from_settings() -> void:
	if game.active:
		show_pause("settings")
	else:
		show_title("settings")

func show_tram() -> void:
	var station: String = game.room_id
	var card := _ticket("tram",Loc.t("黄铜邮车 · ") + Loc.room(station),600,470)
	var count := 0
	for id in Rooms.TRAMS:
		if id == station or not game.unlocked_trams.has(id):
			continue
		var destination: String = id
		var title: String = Loc.room(id)
		if id == "S3": title += Loc.t(" · 气闸廊站台")
		if id == "D3": title += Loc.t(" · 维修环站台")
		var stop := _button(card,title,Rect2(24,80+count*54,552,43),func(): game.activate_tram(destination),count==0)
		if count == 0:
			stop.grab_focus()
		count += 1
	if count == 0:
		_label(card,"沿途登记其他邮车站后，可以在已登记的站台之间乘车。",Rect2(23,100,552,95),19)
	var leave := _button(card,"离开站台",Rect2(24,396,552,46),show_game)
	if count == 0:
		leave.grab_focus()

func show_recall() -> void:
	var card := _ticket("recall","五印合流 · 换班总闸",705,342)
	var chorus := Loc.line_text("FIN-02",str(Lines.TEXT["FIN-02"][1]))
	var transcript := _label(card,"",Rect2(25,80,650,148),19)
	transcript.add_theme_constant_override("line_spacing",4)
	transcript.text = chorus.replace("／","\n").replace(" / ","\n")
	_button(card,"乘电梯回书桌",Rect2(25,243,655,55),func():
		show_game()
		game._go("EP")
	,true).grab_focus()

func show_name_entry() -> void:
	var card := _ticket("name","明日五班轮值表",653,345)
	_label(card,Lines.say("EP-01"),Rect2(24,74,602,64),19)
	var input := LineEdit.new()
	input.position = Vector2(24,154)
	input.size = Vector2(604,48)
	input.max_length = 24
	input.placeholder_text = Loc.t("留空时签作「备用键帽」")
	DispatchSkin.style_field(input)
	card.add_child(input)
	input.text_submitted.connect(game.sign_roster)
	_button(card,"签入轮值表",Rect2(24,243,604,53),func(): game.sign_roster(input.text),true)
	input.grab_focus()

func show_ending() -> void:
	var card := _ticket("ending","明天有人接班",760,500)
	EndingPanel.build(card, {
		"signature": game.signature_name(),
		"seals": game.seal_count(),
		"attack_tier": game.attack_tier,
		"shortcuts": game.unlocked_shortcuts.size(),
	}, game.continue_exploring, game.abandon_to_title)


func escape() -> void:
	match page:
		"game": show_pause()
		"map","tram","pause","name": show_game()
		"settings": _back_from_settings()
		"hint": show_pause("hint")
		"new": show_title("restart")
