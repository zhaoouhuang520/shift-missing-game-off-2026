extends RefCounted

const DispatchSkin = preload("res://integration/dispatch_skin.gd")
const Loc = preload("res://integration/loc.gd")

const EDGE := 24.0
const VALUE := Color("f0d5a9")
const NOTES := Color("d3c5cf")


static func build(card: Control, summary: Dictionary, explore: Callable, title: Callable) -> void:
	var width := card.size.x - EDGE * 2.0
	var tier := clampi(int(summary.get("attack_tier", 0)), 0, 3)
	var signature := str(summary.get("signature", ""))
	_note(card, width, tier)
	_row(card, Rect2(EDGE, 164.0, width, 38.0), Loc.pick("明日值班", "Tomorrow’s roster"),
		Loc.pick("重力、灵魂、维度、肉鸽、飞行", "Gravity · Spirit · Dimension · Rogue · Flight"), 18)
	DispatchSkin.rule(card, Rect2(EDGE, 203.0, width, 1.0), Color("655161"))
	var signed := _row(card, Rect2(EDGE, 211.0, width, 42.0), Loc.pick("机动替班", "Flex cover"), signature, 23)
	signed.name = "EndingSignature"
	signed.add_theme_color_override("font_color", VALUE)
	_fit_signature(signed)
	_statistics(card, width, int(summary.get("seals", 0)), tier, int(summary.get("shortcuts", 0)))
	_credits(card, width)
	_actions(card, width, explore, title)


static func _note(card: Control, width: float, tier: int) -> void:
	var plate := Panel.new()
	plate.position = Vector2(EDGE, 81)
	plate.size = Vector2(width, 68)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_theme_stylebox_override("panel", DispatchSkin.surface(DispatchSkin.PAPER, DispatchSkin.BRASS, 6))
	card.add_child(plate)
	var note_height := 42.0 if tier == 3 else 68.0
	_label(plate, Loc.pick("今天到这儿。", "That’s it for tonight."), Rect2(18, 0, width - 36, note_height), 23, DispatchSkin.INK)
	if tier == 3:
		_label(plate, Loc.t("金印 · 总机清理核心已停机。"),
			Rect2(18, 38, width - 36, 23), 15, Color("654551"))


static func _row(card: Control, area: Rect2, caption: String, text: String, value_size: int) -> Label:
	var key_width := 176.0
	_label(card, caption, Rect2(area.position, Vector2(key_width, area.size.y)), 16, DispatchSkin.QUIET)
	var value := _label(card, text,
		Rect2(area.position + Vector2(key_width, 0), Vector2(area.size.x - key_width, area.size.y)),
		value_size, DispatchSkin.PAPER)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return value


static func _fit_signature(label: Label) -> void:
	var font := label.get_theme_font("font")
	var points := 23
	while points > 16 and font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, points).x > label.size.x - 2.0:
		points -= 1
	label.add_theme_font_size_override("font_size", points)
	label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY


static func _statistics(card: Control, width: float, seals: int, tier: int, shortcuts: int) -> void:
	var gap := 12.0
	var cell_width := (width - gap * 2.0) / 3.0
	var ranks := ["未解锁", "B · 铜弧", "A · 连斩", "S · 过载"]
	var stats := [
		[Loc.pick("王印", "Seals"), "%d/5" % seals],
		[Loc.pick("斩击", "Strike"), Loc.t(ranks[tier])],
		[Loc.pick("近路", "Shortcuts"), "%d/5" % shortcuts],
	]
	for index in stats.size():
		var at := Vector2(EDGE + float(index) * (cell_width + gap), 270)
		var plate := Panel.new()
		plate.name = ["EndingSeals", "EndingStrike", "EndingShortcuts"][index]
		plate.position = at
		plate.size = Vector2(cell_width, 64)
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plate.add_theme_stylebox_override("panel", DispatchSkin.surface(Color("281f30"), Color("645064"), 6))
		card.add_child(plate)
		var key_width := 60.0 if index == 1 else 95.0
		_label(plate, stats[index][0], Rect2(13, 0, key_width, 64), 15, DispatchSkin.QUIET)
		var value := _label(plate, stats[index][1],
			Rect2(13 + key_width, 0, cell_width - key_width - 26, 64), 17 if index == 1 else 22, VALUE)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


static func _credits(card: Control, width: float) -> void:
	DispatchSkin.rule(card, Rect2(EDGE, 351, width, 1), Color("655161"))
	var credit_line := Loc.pick(
		"关卡、程序、美术整合　SHIFT MISSING　 · 　原创音乐与音效　项目内合成",
		"Levels, code and art · SHIFT MISSING    /    Music and sound effects · Synthesized in-game")
	_label(card, credit_line, Rect2(EDGE, 362, width, 23), 14, NOTES)
	_label(card, Loc.pick("字体 · Chill Round F（SIL Open Font License）", "Font · Chill Round F (SIL Open Font License)"),
		Rect2(EDGE, 387, width, 23), 14, NOTES)


static func _actions(card: Control, width: float, explore: Callable, title: Callable) -> void:
	var gap := 17.0
	var primary_width := floorf((width - gap) * 0.62)
	var secondary_width := width - gap - primary_width
	var keep_playing := _button(card, "ContinueExploring", Loc.pick("继续探索", "Continue exploring"),
		Rect2(EDGE, 430, primary_width, 48), explore, true)
	var go_to_title := _button(card, "ReturnToTitle", Loc.t("返回标题"),
		Rect2(EDGE + primary_width + gap, 430, secondary_width, 48), title, false)
	keep_playing.focus_neighbor_left = keep_playing.get_path_to(go_to_title)
	keep_playing.focus_neighbor_right = keep_playing.get_path_to(go_to_title)
	keep_playing.focus_previous = keep_playing.get_path_to(go_to_title)
	keep_playing.focus_next = keep_playing.get_path_to(go_to_title)
	go_to_title.focus_neighbor_left = go_to_title.get_path_to(keep_playing)
	go_to_title.focus_neighbor_right = go_to_title.get_path_to(keep_playing)
	go_to_title.focus_previous = go_to_title.get_path_to(keep_playing)
	go_to_title.focus_next = go_to_title.get_path_to(keep_playing)
	keep_playing.grab_focus()


static func _label(parent: Control, text: String, area: Rect2, points: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.clip_text = true
	label.position = area.position
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	DispatchSkin.label_ink(label, points, tint)
	label.size = area.size
	parent.add_child(label)
	return label


static func _button(parent: Control, id: String, text: String, area: Rect2, callback: Callable, primary: bool) -> Button:
	var button := Button.new()
	button.name = id
	button.text = text
	button.position = area.position
	button.size = area.size
	button.focus_mode = Control.FOCUS_ALL
	DispatchSkin.style_button(button, primary)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

