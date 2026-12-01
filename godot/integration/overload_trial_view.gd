extends Control

signal action_requested(action: String, index: int)
signal touch_attack(pressed: bool)
signal loadout_requested(skill: String, target: String)

const DispatchSkin = preload("res://integration/dispatch_skin.gd")
const Loc = preload("res://integration/loc.gd")
const FX = preload("res://integration/overload_trial_fx.gd")
const ART = preload("res://campaign/art-v06/background-atlas-v06.png")
const BASE := Vector2(1280, 720)
const FLOOR := Color("201923")
const FLOOR_LINE := Color("352937")
const BORDER := Color("725746")
const HAZARD := Color("e57d78")
const TAP := Color("d7b477")
const SLOT_IDS := ["tap", "combo", "short", "hold"]
const PAD := Vector2(120, 578)
const ATTACK := Vector2(1160, 578)
const TOUCH_RADIUS := 62.0

var model: RefCounted
var reduced_motion := false
var touch_movement := Vector2.ZERO

var _page := "ready"
var _mode := "story"
var _details: Dictionary = {}
var _logical: Control
var _hud: Control
var _overlay: ColorRect
var _wave: Label
var _health: Label
var _ledger: Label
var _health_fill: ColorRect
var _experience_fill: ColorRect
var _pause: Button
var _wave_hint: Label
var _hint_plate: Panel
var _boss_plate: Panel
var _boss_fill: ColorRect
var _boss_name: Label
var _hint_until := 0.0
var _previous_wave := -2
var _slot_widgets: Array[Dictionary] = []
var _touch_controls := false
var _move_touch := -1
var _attack_touch := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_touch_controls = DisplayServer.is_touchscreen_available()
	_logical = Control.new()
	_logical.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logical.size = BASE
	add_child(_logical)
	_build_hud()
	resized.connect(_fit)
	_fit()
	show_screen(_page, _details)


func _fit() -> void:
	var frame := _frame()
	_logical.position = frame.position
	_logical.scale = Vector2.ONE * frame.size.x / BASE.x
	queue_redraw()


func _frame() -> Rect2:
	var available := size
	if available.x < 1.0 or available.y < 1.0:
		available = BASE
	var ratio := minf(available.x / BASE.x, available.y / BASE.y)
	var scaled := BASE * ratio
	return Rect2((available - scaled) * 0.5, scaled)


func arena_point(point: Vector2) -> Vector2:
	var frame := _frame()
	var local := get_global_transform_with_canvas().affine_inverse() * point
	return ((local - frame.position) / frame.size * BASE).clamp(Vector2.ZERO, BASE)


func show_screen(page: String, details: Dictionary = {}) -> void:
	_page = page
	_details = details.duplicate()
	_mode = str(details.get("mode", _mode))
	_release_touch()
	if not is_instance_valid(_logical):
		return
	if is_instance_valid(_overlay):
		_logical.remove_child(_overlay)
		_overlay.queue_free()
		_overlay = null
	_hud.visible = page != "ready"
	_pause.visible = page == "play"
	_pause.text = Loc.pick("暂停", "Pause")
	_boss_name.text = Loc.pick("总机清理核心", "Mainframe Cleanup Core")
	if page != "play":
		_overlay = ColorRect.new()
		_overlay.color = Color(DispatchSkin.INK, 0.74)
		_overlay.size = BASE
		_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
		_logical.add_child(_overlay)
		match page:
			"ready":
				_show_ready()
			"pause":
				_show_pause()
			"upgrade":
				_show_upgrade()
			"loadout":
				_show_loadout()
			"result":
				_show_result()
	refresh()


func refresh() -> void:
	queue_redraw()
	if not is_instance_valid(_hud) or model == null:
		return
	var elapsed := maxf(0.0, float(_value("elapsed", 0.0)))
	var duration := 480.0 if _mode == "classic" else 210.0
	var overtime := elapsed > duration
	var seconds := maxi(0, ceili(absf(duration - elapsed)))
	var wave_index := int(_value("wave_index", 0))
	var index := clampi(wave_index + 1, 1, 10)
	if wave_index != _previous_wave:
		_previous_wave = wave_index
		_hint_until = elapsed + 4.25
	var name := str(_value("wave_name", ""))
	var hp := clampf(float(_value("hp", 0.0)), 0.0, float(_value("max_hp", 1.0)))
	var max_hp := maxf(1.0, float(_value("max_hp", 1.0)))
	var xp := clampf(float(_value("xp", 0.0)) / maxf(1.0, float(_value("xp_needed", 1.0))), 0.0, 1.0)
	_health.text = Loc.pick("耐久  %d / %d", "Integrity  %d / %d") % [roundi(hp), roundi(max_hp)]
	_health_fill.size.x = 204.0 * hp / max_hp
	_health_fill.color = HAZARD if hp / max_hp < 0.28 else DispatchSkin.READY
	_wave.text = Loc.pick("第 %d / 10 波  ·  %s", "Wave %d / 10  ·  %s") % [index, ("%s%d:%02d" % ["+" if overtime else "", floori(seconds / 60.0), seconds % 60])]
	if not name.is_empty():
		_wave.text += "    " + name
	_ledger.text = Loc.pick("Lv. %d  ·  击退 %d", "Lv. %d  ·  %d cleared") % [int(_value("level", 1)), int(_value("kills", 0))]
	_experience_fill.size.x = 165.0 * xp
	var boss_max := float(_value("boss_max_hp", 0.0))
	var boss_hp := float(_value("boss_hp", 0.0))
	_boss_plate.visible = boss_max > 0.0 and boss_hp > 0.0
	if _boss_plate.visible:
		_boss_fill.size.x = 442.0 * clampf(boss_hp / boss_max, 0.0, 1.0)
	_wave_hint.text = str(_value("wave_tip", ""))
	_hint_plate.visible = _page == "play" and not _boss_plate.visible and not _wave_hint.text.is_empty() and elapsed < _hint_until
	var slot_data: Dictionary = _value("slots", {})
	for i in SLOT_IDS.size():
		var widget := _slot_widgets[i]
		var data: Dictionary = slot_data.get(SLOT_IDS[i], {})
		var unlocked := bool(data.get("unlocked", false))
		var tint := _tint(data.get("color"), TAP)
		var cd := float(data.get("cd", 0.0))
		var cd_max := maxf(float(data.get("cd_max", 1.0)), 0.001)
		var slots: Array = data.get("skills", [])
		var heading: Label = widget.heading
		var info: Label = widget.info
		var bar: ColorRect = widget.fill
		heading.text = str(data.get("name", _slot_name(i)))
		heading.add_theme_color_override("font_color", tint if unlocked else DispatchSkin.QUIET)
		if not unlocked:
			info.text = Loc.pick("未解锁", "Locked")
		elif SLOT_IDS[i] == "hold" and int(data.get("max_charges", 0)) > 1:
			info.text = Loc.pick("充能 %d / %d", "Charge %d / %d") % [int(data.get("charges", 0)), int(data.get("max_charges", 0))]
		elif cd > 0.04:
			info.text = "%.1f s" % cd
		elif not slots.is_empty():
			var equipped: Variant = slots[0]
			info.text = str(equipped.get("name", _pattern(i))) if equipped is Dictionary else _skill_title(str(equipped))
			if slots.size() > 1:
				info.text += "  +%d" % (slots.size() - 1)
		else:
			info.text = _pattern(i)
		bar.color = Color(tint, 0.88 if unlocked else 0.28)
		bar.size.x = (146.0 * (1.0 - clampf(cd / cd_max, 0.0, 1.0))) if unlocked else 0.0


func _build_hud() -> void:
	_hud = Control.new()
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logical.add_child(_hud)
	var integrity := _panel(_hud, Rect2(27, 23, 232, 66), DispatchSkin.HUD_INK, DispatchSkin.HUD_EDGE)
	_health = _label(integrity, "", Rect2(14, 8, 204, 31), 17)
	_box(integrity, Rect2(14, 46, 204, 5), Color("493642"))
	_health_fill = _box(integrity, Rect2(14, 46, 204, 5), DispatchSkin.READY)
	var round_panel := _panel(_hud, Rect2(405, 23, 470, 55), DispatchSkin.HUD_INK, DispatchSkin.HUD_EDGE)
	_wave = _label(round_panel, "", Rect2(14, 0, 442, 55), 20)
	_wave.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var experience := _panel(_hud, Rect2(920, 23, 192, 66), DispatchSkin.HUD_INK, DispatchSkin.HUD_EDGE)
	_ledger = _label(experience, "", Rect2(13, 8, 165, 31), 17)
	_box(experience, Rect2(13, 46, 165, 5), Color("493642"))
	_experience_fill = _box(experience, Rect2(13, 46, 0, 5), DispatchSkin.SOUL)
	_pause = _button(_hud, Loc.pick("暂停", "Pause"), Rect2(1126, 23, 127, 55), "pause")
	_hint_plate = _panel(_hud, Rect2(405, 86, 470, 44), DispatchSkin.HUD_INK, DispatchSkin.HUD_EDGE)
	_wave_hint = _label(_hint_plate, "", Rect2(14, 0, 442, 44), 16, DispatchSkin.QUIET)
	_wave_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_plate = _panel(_hud, Rect2(405, 86, 470, 52), DispatchSkin.HUD_INK, DispatchSkin.HUD_EDGE)
	_boss_name = _label(_boss_plate, Loc.pick("总机清理核心", "Mainframe Cleanup Core"), Rect2(14, 4, 442, 24), 16, DispatchSkin.WARNING)
	_box(_boss_plate, Rect2(14, 35, 442, 5), Color("493642"))
	_boss_fill = _box(_boss_plate, Rect2(14, 35, 442, 5), HAZARD)
	_boss_plate.hide()
	_hint_plate.hide()
	for i in SLOT_IDS.size():
		var slot := _panel(_hud, Rect2(303 + 174 * i, 642, 167, 61), DispatchSkin.HUD_INK, DispatchSkin.HUD_EDGE)
		var name := _label(slot, _slot_name(i), Rect2(11, 3, 145, 24), 17)
		var description := _label(slot, "", Rect2(11, 27, 145, 23), 13, DispatchSkin.QUIET)
		description.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_box(slot, Rect2(11, 51, 146, 3), Color("493642"))
		var cooldown := _box(slot, Rect2(11, 51, 0, 3), TAP)
		_slot_widgets.append({"heading": name, "info": description, "fill": cooldown})


func _show_ready() -> void:
	var card := _panel(_overlay, Rect2(300, 145, 680, 430), DispatchSkin.PANEL, DispatchSkin.RULE, 14, 18)
	_card_heading(card, Loc.pick("过载试炼", "Overload Trial"), Loc.pick("接入殿", "Jack-In Hall"), 680)
	_language_button(card, 647.0)
	var mode := Loc.pick("经典 · 8 分钟", "Classic · 8:00") if _mode == "classic" else Loc.pick("剧情 · 3 分 30 秒", "Story · 3:30")
	_button(card, mode, Rect2(440, 57, 207, 34), "toggle_mode").tooltip_text = Loc.pick("切换剧情与经典模式", "Switch between Story and Classic")
	_label(card, Loc.pick("撑过清理潮，取得能劈开红晶的铜弧。", "Survive the cleanup waves to earn an arc that cuts Red Crystal."), Rect2(33, 113, 614, 65), 25, DispatchSkin.PAPER, true)
	_label(card, Loc.pick("90 秒获铜印 · 150 秒或击破精英获银印 · 清理核心停机获金印", "Bronze at 90 s · Silver at 150 s or an elite kill · Gold for stopping the core"),
		Rect2(33, 193, 614, 58), 17, DispatchSkin.BRASS, true)
	var controls := Loc.pick("WASD / 方向键移动 · 鼠标瞄准 · Shift / 空格 / 左键 / J 攻击", "WASD / arrows to move · Mouse to aim · Shift / Space / left click / J to attack")
	if _touch_controls:
		controls = Loc.pick("左侧摇杆移动 · 右侧按钮攻击", "Move with the left stick · Hold or tap Attack on the right")
	_label(card, controls, Rect2(33, 266, 614, 42), 16, DispatchSkin.QUIET, true)
	if bool(_details.get("has_import", false)):
		_label(card, Loc.pick("旧试炼留有待登记记录，可选择在站内重新开一局。", "An earlier trial is still pending. You can start a new run here."),
			Rect2(33, 308, 614, 38), 15, DispatchSkin.QUIET, true)
	var start := _button(card, Loc.pick("接入试炼", "Jack in"), Rect2(33, 355, 293, 50), "start", true)
	_button(card, Loc.pick("返回接入殿", "Return to hall"), Rect2(354, 355, 293, 50), "return")
	start.grab_focus()


func _show_pause() -> void:
	var card := _panel(_overlay, Rect2(322, 140, 636, 440), DispatchSkin.PANEL, DispatchSkin.RULE, 14, 18)
	_card_heading(card, Loc.pick("试炼暂停", "Trial paused"), Loc.pick("过载试炼", "Overload Trial"), 636)
	_language_button(card, 602.0)
	var bindings := Loc.pick("移动    WASD / 方向键\n瞄准    鼠标\n攻击    Shift / 空格 / 鼠标左键 / J\n暂停    Esc", "Move    WASD / arrow keys\nAim    Mouse\nAttack    Shift / Space / left click / J\nPause    Esc")
	if _touch_controls:
		bindings = Loc.pick("移动    左侧摇杆\n攻击    右侧按钮，可点按或蓄力\n暂停    右上角按钮", "Move    Left stick\nAttack    Tap or hold the right button\nPause    Upper-right button")
	_label(card, bindings, Rect2(34, 113, 565, 143), 19, DispatchSkin.QUIET, true)
	_button(card, Loc.pick("技能配置", "Skill loadout"), Rect2(34, 268, 568, 43), "loadout")
	var resume := _button(card, Loc.pick("继续试炼", "Resume"), Rect2(34, 320, 568, 47), "resume", true)
	_button(card, Loc.pick("重新开局", "Retry"), Rect2(34, 380, 274, 45), "retry")
	_button(card, Loc.pick("返回接入殿", "Return to hall"), Rect2(328, 380, 274, 45), "return")
	resume.grab_focus()


func _show_upgrade() -> void:
	var panel := _panel(_overlay, Rect2(80, 126, 1120, 468), DispatchSkin.PANEL, DispatchSkin.RULE, 14, 18)
	_card_heading(panel, Loc.pick("选择一项升级", "Choose an upgrade"), Loc.pick("过载试炼", "Overload Trial"), 1120)
	var choices: Array = _details.get("choices", _value("choices", []))
	var count := mini(choices.size(), 3)
	if count == 0:
		_button(panel, Loc.pick("继续试炼", "Resume"), Rect2(370, 235, 380, 54), "resume", true).grab_focus()
		return
	var width := (1052.0 - 18.0 * (count - 1)) / count
	var buttons: Array[Button] = []
	for index in count:
		var option := _button(panel, "", Rect2(34 + (width + 18) * index, 120, width, 292), "choose", false, index)
		_ink_choice(option, choices[index], index, width)
		buttons.append(option)
	for index in buttons.size():
		buttons[index].focus_neighbor_left = buttons[index].get_path_to(buttons[posmod(index - 1, buttons.size())])
		buttons[index].focus_neighbor_right = buttons[index].get_path_to(buttons[(index + 1) % buttons.size()])
	buttons[0].grab_focus()
	var bindings := _label(panel, Loc.pick("按 1–3 或点击卡片", "Press 1–3 or click a card"), Rect2(34, 426, 1052, 26), 16, DispatchSkin.QUIET)
	bindings.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _ink_choice(option: Button, choice: Dictionary, index: int, width: float) -> void:
	var kind := str(choice.get("kind", "skill-new"))
	var upgraded := kind.ends_with("-up")
	var is_slot := kind.begins_with("slot-")
	var title := str(choice.get("name", choice.get("title", "")))
	var body := str(choice.get("body", ""))
	var level := clampi(int(choice.get("level", 1)), 1, 5)
	var tint := _tint(choice.get("color"), DispatchSkin.BRASS).lerp(DispatchSkin.PAPER, 0.25)
	var category := Loc.pick("新技能", "NEW SKILL")
	if is_slot:
		category = Loc.pick("槽位强化", "SLOT UPGRADE") if upgraded else Loc.pick("解锁手势", "UNLOCK GESTURE")
	elif upgraded:
		category = Loc.pick("技能强化", "SKILL UPGRADE")
	option.tooltip_text = "%s · %s\n%s" % [category, title, body]
	var keycap := _panel(option, Rect2(18, 17, 29, 31), DispatchSkin.INK, DispatchSkin.HUD_EDGE, 4)
	var key := _label(keycap, str(index + 1), Rect2(0, 0, 29, 31), 15, DispatchSkin.PAPER)
	key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label(option, category, Rect2(58, 13, width - 138, 41), 15, tint)
	var stamp := Control.new()
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stamp.position = Vector2(width - 79.0, 15.0)
	stamp.size = Vector2(62.0, 62.0)
	option.add_child(stamp)
	var skill := str(choice.get("id", ""))
	stamp.draw.connect(func() -> void: _draw_choice_stamp(stamp, skill, tint, is_slot, upgraded))
	_label(option, title, Rect2(20, 76, width - 40, 60), 24, DispatchSkin.PAPER, true)
	DispatchSkin.rule(option, Rect2(20, 143, width - 40, 1), Color(tint, 0.40))
	_label(option, body, Rect2(20, 153, width - 40, 77), 18, DispatchSkin.QUIET, true)
	DispatchSkin.rule(option, Rect2(20, 238, width - 40, 1), Color(tint, 0.26))
	var footer := Loc.pick("手势槽", "Gesture slot") if is_slot else _rarity_copy(str(choice.get("rarity", "common")))
	if upgraded:
		footer = Loc.pick("%s · %d → %d 级", "%s · Lv. %d → %d") % [footer, level - 1, level]
	else:
		footer = Loc.pick("%s · %d 级", "%s · Lv. %d") % [footer, level]
	_label(option, footer, Rect2(20, 245, width - 103, 32), 15, tint)
	for rung in 5:
		_box(option, Rect2(width - 76 + rung * 11, 259, 7, 5), tint if rung < level else Color(tint, 0.25))


func _draw_choice_stamp(stamp: Control, id: String, tint: Color, is_slot: bool, upgraded: bool) -> void:
	var center := Vector2(30, 30)
	if is_slot:
		stamp.draw_rect(Rect2(6, 6, 48, 48), Color(DispatchSkin.INK, 0.80))
		stamp.draw_rect(Rect2(6, 6, 48, 48), Color(tint, 0.48), false, 1.5)
	else:
		FX.polygon(stamp, FX.corners(center, 28, 6, PI / 6.0), Color(DispatchSkin.INK, 0.80), Color(tint, 0.48))
	FX.emblem(stamp, id, center, tint)
	var origin := Vector2(52, 10)
	stamp.draw_circle(origin, 9, DispatchSkin.INK, true, -1, true)
	if upgraded:
		for offset in [-2.5, 2.5]:
			var tip := origin + Vector2(0, float(offset) - 3.5)
			stamp.draw_polyline(PackedVector2Array([tip + Vector2(-4, 4), tip, tip + Vector2(4, 4)]), tint, 1.5, true)
	else:
		stamp.draw_line(origin - Vector2(4, 0), origin + Vector2(4, 0), tint, 1.8, true)
		stamp.draw_line(origin - Vector2(0, 4), origin + Vector2(0, 4), tint, 1.8, true)


func _rarity_copy(rarity: String) -> String:
	match rarity:
		"rare": return Loc.pick("稀有", "Rare")
		"epic": return Loc.pick("史诗", "Epic")
		"legend": return Loc.pick("传说", "Legendary")
		_: return Loc.pick("普通", "Common")


func _show_loadout() -> void:
	var card := _panel(_overlay, Rect2(180, 105, 920, 510), DispatchSkin.PANEL, DispatchSkin.RULE, 14, 18)
	_card_heading(card, Loc.pick("技能配置", "Skill loadout"), Loc.pick("过载试炼", "Overload Trial"), 920)
	_label(card, Loc.pick("已获得", "Acquired"), Rect2(34, 108, 405, 29), 16, DispatchSkin.BRASS)
	_label(card, Loc.pick("移动到", "Move to"), Rect2(474, 108, 412, 29), 16, DispatchSkin.BRASS)
	var inventory: Dictionary = _value("skills", {})
	var sockets: Dictionary = _value("slots", {})
	var ids: Array[String] = []
	var slots := SLOT_IDS + ["stash"]
	for key in inventory:
		ids.append(str(key))
	var list := ItemList.new()
	list.position = Vector2(34, 145)
	list.size = Vector2(409, 244)
	list.allow_reselect = true
	list.add_theme_font_size_override("font_size", 18)
	list.add_theme_color_override("font_color", DispatchSkin.PAPER)
	list.add_theme_stylebox_override("panel", DispatchSkin.surface(DispatchSkin.INK, DispatchSkin.RULE, 7))
	list.add_theme_stylebox_override("selected", DispatchSkin.surface(Color("433147"), DispatchSkin.RULE, 4))
	list.add_theme_stylebox_override("selected_focus", DispatchSkin.surface(Color("553d50"), DispatchSkin.BRASS, 4))
	card.add_child(list)
	var place_buttons: Array[Button] = []
	for i in slots.size():
		var slot: String = slots[i]
		var button := _button(card, "", Rect2(474, 145 + i * 50, 412, 42), "")
		button.pressed.connect(func():
			var selected := list.get_selected_items()
			if not selected.is_empty():
				loadout_requested.emit(ids[selected[0]], slot)
		)
		place_buttons.append(button)
	var changed := func(index: int):
		var id := ids[index] if index >= 0 and index < ids.size() else ""
		var home := _skill_location(id, sockets)
		for i in slots.size():
			var slot: String = slots[i]
			var button := place_buttons[i]
			if slot == "stash":
				button.text = Loc.pick("移入仓库", "Move to stash")
				if home == slot:
					button.text += Loc.pick(" · 当前", " · Current")
				button.disabled = id.is_empty() or home == slot
				continue
			var data: Dictionary = sockets.get(slot, {})
			var current: Array = data.get("skills", [])
			var capacity := int(data.get("capacity", 0))
			var unlocked := bool(data.get("unlocked", false))
			button.text = str(data.get("name", _slot_name(i))) + "  ·  "
			button.text += "%d / %d" % [current.size(), capacity] if unlocked else Loc.pick("未解锁", "Locked")
			if home == slot:
				button.text += Loc.pick(" · 当前", " · Current")
			button.disabled = id.is_empty() or not unlocked or home == slot or current.size() >= capacity
	list.item_selected.connect(changed)
	for id in ids:
		var location := _skill_location(id, sockets)
		var wording := Loc.pick("仓库", "Stash")
		var slot_index := SLOT_IDS.find(location)
		if slot_index >= 0:
			var data: Dictionary = sockets.get(location, {})
			wording = str(data.get("name", _slot_name(slot_index)))
		list.add_item(_skill_title(id) + "  ·  " + wording)
	var back := _button(card, Loc.pick("返回暂停", "Back to pause"), Rect2(619, 445, 267, 48), "back_to_pause", true)
	if ids.is_empty():
		_label(card, Loc.pick("升级后获得的技能会显示在这里。", "Skills will appear here as you earn upgrades."),
			Rect2(48, 166, 380, 71), 17, DispatchSkin.QUIET, true)
		changed.call(-1)
		back.grab_focus()
	else:
		var index := maxi(0, ids.find(str(_details.get("active_skill", ""))))
		list.select(index)
		list.ensure_current_is_visible()
		changed.call(index)
		list.grab_focus()
	if bool(_details.get("assignment_failed", false)):
		_label(card, Loc.pick("这个槽位无法放入该技能，请选其他位置。", "Choose a different slot for this skill."),
			Rect2(34, 445, 557, 48), 17, DispatchSkin.WARNING, true)


func _skill_title(id: String) -> String:
	return str(model.call("skill_name", id)) if model != null and model.has_method("skill_name") else id


func _skill_location(id: String, sockets: Dictionary) -> String:
	for slot: String in SLOT_IDS:
		var data: Dictionary = sockets.get(slot, {})
		if id in data.get("skills", []):
			return slot
	return "stash"

func _show_result() -> void:
	var tier := clampi(int(_details.get("tier", 0)), 0, 3)
	var saved := bool(_details.get("saved", false))
	var failed := bool(_details.get("failed", false))
	var card := _panel(_overlay, Rect2(270, 134, 740, 452), DispatchSkin.PANEL, DispatchSkin.RULE, 14, 18)
	_card_heading(card, Loc.pick("试炼结算", "Trial results"), Loc.pick("过载试炼", "Overload Trial"), 740)
	var rank := [
		Loc.pick("本轮收工", "Run ended"),
		Loc.pick("B 级 · 铜印 · 铜弧斩击", "Rank B · Bronze Seal · Copper Arc"),
		Loc.pick("A 级 · 银印 · 三连与重斩", "Rank A · Silver Seal · Chain and Heavy Slash"),
		Loc.pick("S 级 · 金印 · 总机清理核心已停机", "Rank S · Gold Seal · Cleanup Core Stopped"),
	]
	var tint := [DispatchSkin.QUIET, DispatchSkin.BRASS, DispatchSkin.READY, Color("f6d892")]
	_box(card, Rect2(34, 134, 4, 55), tint[tier])
	_label(card, rank[tier], Rect2(51, 130, 652, 63), 25, tint[tier], true)
	var elapsed := maxf(0.0, float(_value("elapsed", 0.0)))
	var stats := Loc.pick("坚持 %d:%02d     击退 %d     Lv. %d", "Survived %d:%02d     %d cleared     Lv. %d")
	_label(card, stats % [floori(elapsed / 60.0), floori(elapsed) % 60, int(_value("kills", 0)), int(_value("level", 1))],
		Rect2(51, 200, 652, 42), 19, DispatchSkin.QUIET)
	var line_id: String = ["OVL-05", "OVL-06", "OVL-06A", "OVL-07"][tier]
	var summary := Loc.line(line_id)
	if tier > 0 and not saved:
		summary = Loc.pick("维修印保存失败，可以重试保存。", "Couldn't save the seal. Retry saving to keep this result.") if failed else Loc.pick("王印等待保存。", "Shift Seal awaiting a save.")
	_label(card, summary, Rect2(34, 244, 672, 75), 18, DispatchSkin.WARNING if tier > 0 and not saved else DispatchSkin.PAPER, true)
	if tier > 0 and saved:
		_label(card, Loc.pick("王印已登记", "Shift Seal recorded"), Rect2(34, 322, 672, 26), 15, DispatchSkin.READY)
	if tier > 0 and not saved:
		_button(card, Loc.pick("重试保存", "Retry save"), Rect2(34, 323, 672, 46), "retry_save", true).grab_focus()
		var unsuccessful_return := _button(card, Loc.pick("放弃本局并返回", "Discard run and return"), Rect2(34, 379, 672, 46), "discard")
		unsuccessful_return.tooltip_text = summary
	else:
		var leave := _button(card, Loc.pick("返回接入殿", "Return to hall"), Rect2(34, 366, 325, 49), "return", true)
		_button(card, Loc.pick("再试一轮", "Try again"), Rect2(381, 366, 325, 49), "retry")
		leave.grab_focus()


func _language_button(parent: Control, right: float) -> void:
	var button := _button(parent, Loc.pick("语言 / Language", "Language / 语言"), Rect2(right - 158, 15, 158, 34), "language")
	button.add_theme_font_size_override("font_size", 15)


func _card_heading(parent: Control, heading: String, station: String, width: float) -> void:
	_box(parent, Rect2(0, 21, 3, 48), DispatchSkin.BRASS)
	_label(parent, station, Rect2(31, 17, width - 62, 24), 15, DispatchSkin.BRASS)
	_label(parent, heading, Rect2(31, 43, width - 62, 50), 34)
	DispatchSkin.rule(parent, Rect2(32, 99, width - 64, 1), DispatchSkin.RULE)


func _panel(parent: Control, area: Rect2, fill: Color, edge: Color, radius := 8, shadow := 0) -> Panel:
	var panel := Panel.new()
	panel.position = area.position
	panel.size = area.size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", DispatchSkin.surface(fill, edge, radius, shadow))
	parent.add_child(panel)
	return panel


func _box(parent: Control, area: Rect2, tint: Color) -> ColorRect:
	var box := ColorRect.new()
	box.position = area.position
	box.size = area.size
	box.color = tint
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)
	return box


func _label(parent: Control, copy: String, area: Rect2, points: int, tint := DispatchSkin.PAPER, wrap := false) -> Label:
	var label := Label.new()
	label.position = area.position
	label.size = area.size
	label.text = copy
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	DispatchSkin.label_ink(label, points, tint)
	parent.add_child(label)
	return label


func _button(parent: Control, copy: String, area: Rect2, action: String, primary := false, index := -1) -> Button:
	var button := Button.new()
	button.position = area.position
	button.size = area.size
	button.text = copy
	DispatchSkin.style_button(button, primary)
	if not action.is_empty():
		button.pressed.connect(func(): action_requested.emit(action, index))
	parent.add_child(button)
	return button


func _slot_name(index: int) -> String:
	return [
		Loc.pick("点按", "Tap"), Loc.pick("连点", "Combo"), Loc.pick("短按", "Short hold"), Loc.pick("长按", "Hold"),
	][index]


func _pattern(index: int) -> String:
	return [
		Loc.pick("立即挥击", "Quick attack"),
		Loc.pick("快速连点", "Tap twice"),
		Loc.pick("短暂按住后松开", "Hold briefly and release"),
		Loc.pick("蓄力后松开", "Charge and release"),
	][index]


func _value(key: String, fallback: Variant) -> Variant:
	if model == null:
		return fallback
	var raw: Variant = model.get(key)
	return fallback if raw == null else raw


func _tint(raw: Variant, fallback: Color) -> Color:
	if raw is Color:
		return raw
	return Color.from_string(str(raw), fallback) if raw is String else fallback


func _input(event: InputEvent) -> void:
	if _page != "play" or not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var position := arena_point(event.position)
		if event.pressed:
			_touch_controls = true
			if _move_touch < 0 and position.distance_to(PAD) <= TOUCH_RADIUS + 24.0:
				_move_touch = event.index
				_move_pad(position)
				get_viewport().set_input_as_handled()
			elif _attack_touch < 0 and position.distance_to(ATTACK) <= TOUCH_RADIUS + 24.0:
				_attack_touch = event.index
				touch_attack.emit(true)
				get_viewport().set_input_as_handled()
			queue_redraw()
		elif event.index == _move_touch:
			_move_touch = -1
			touch_movement = Vector2.ZERO
			get_viewport().set_input_as_handled()
		elif event.index == _attack_touch:
			_attack_touch = -1
			touch_attack.emit(false)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if event.index == _move_touch:
			_move_pad(arena_point(event.position))
			get_viewport().set_input_as_handled()
		elif event.index == _attack_touch:
			get_viewport().set_input_as_handled()


func _move_pad(position: Vector2) -> void:
	touch_movement = ((position - PAD) / (TOUCH_RADIUS - 13.0)).limit_length()
	if touch_movement.length() < 0.12:
		touch_movement = Vector2.ZERO
	queue_redraw()


func _release_touch() -> void:
	_move_touch = -1
	touch_movement = Vector2.ZERO
	if _attack_touch != -1:
		_attack_touch = -1
		touch_attack.emit(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_release_touch()


func _draw() -> void:
	var frame := _frame()
	draw_rect(Rect2(Vector2.ZERO, size), DispatchSkin.INK)
	draw_set_transform(frame.position, 0.0, Vector2.ONE * frame.size.x / BASE.x)
	_draw_floor()
	if model != null:
		var elapsed := float(_value("elapsed", 0.0))
		var gems: Array = _value("gems", [])
		var projectiles: Array = _value("projectiles", [])
		var enemies: Array = _value("enemies", [])
		var effects: Array = _value("effects", [])
		var zones: Array = _value("zones", [])
		for zone: Dictionary in zones:
			_draw_zone(zone)
		for gem: Dictionary in gems:
			_draw_gem(gem)
		for enemy: Dictionary in enemies:
			_draw_enemy(enemy, elapsed)
		for shot: Dictionary in projectiles:
			if not bool(shot.get("hostile", false)):
				_draw_projectile(shot)
		var actor: Vector2 = _value("position", BASE * 0.5)
		var aim: Vector2 = _value("aim", Vector2.RIGHT)
		_draw_actor(actor, aim, float(_value("player_hurt", 0.0)))
		for effect: Dictionary in effects:
			_draw_effect(effect)
		# Incoming rounds remain legible above friendly bursts.
		for shot: Dictionary in projectiles:
			if bool(shot.get("hostile", false)):
				_draw_projectile(shot)
	if _touch_controls and _page == "play":
		_draw_touch()
	_hide_offboard_ink(frame)


func _hide_offboard_ink(frame: Rect2) -> void:
	# Enemies spawn beyond the arena and must stay behind the fitted viewport.
	draw_set_transform(Vector2.ZERO)
	var left := frame.position.x
	var top := frame.position.y
	if left > 0.0:
		draw_rect(Rect2(0, 0, left, size.y), DispatchSkin.INK)
		draw_rect(Rect2(frame.end.x, 0, left, size.y), DispatchSkin.INK)
	elif top > 0.0:
		draw_rect(Rect2(0, 0, size.x, top), DispatchSkin.INK)
		draw_rect(Rect2(0, frame.end.y, size.x, top), DispatchSkin.INK)


func _draw_floor() -> void:
	draw_rect(Rect2(Vector2.ZERO, BASE), FLOOR)
	draw_rect(Rect2(15, 14, 1250, 692), Color("29202b"))
	var cell := ART.get_size() / Vector2(2.0, 3.0)
	var upper_works := Rect2(Vector2.ONE + Vector2(0.0, cell.y * 2.0), cell - Vector2(2, 2))
	draw_texture_rect_region(ART, Rect2(20, 74, 1240, 526), upper_works, Color(0.77, 0.64, 0.77, 0.17))
	draw_rect(Rect2(20, 603, 1240, 96), Color("231b27"))
	for x in range(44, 1240, 48):
		draw_line(Vector2(x, 20), Vector2(x, 700), FLOOR_LINE, 1)
	for y in range(36, 696, 48):
		draw_line(Vector2(20, y), Vector2(1260, y), FLOOR_LINE, 1)
	draw_rect(Rect2(18, 18, 1244, 684), BORDER, false, 2)
	draw_rect(Rect2(24, 24, 1232, 672), Color("42313a"), false, 1)
	draw_line(Vector2(22, 74), Vector2(1258, 74), Color("60474d"), 1)
	draw_line(Vector2(22, 603), Vector2(1258, 603), Color("86634e"), 2)
	for x in range(38, 1240, 86):
		draw_circle(Vector2(x, 18), 2.1, DispatchSkin.RULE, true, -1, true)
		draw_circle(Vector2(x, 702), 2.1, DispatchSkin.RULE, true, -1, true)
	for y in range(67, 670, 86):
		draw_circle(Vector2(18, y), 2.1, DispatchSkin.RULE, true, -1, true)
		draw_circle(Vector2(1262, y), 2.1, DispatchSkin.RULE, true, -1, true)
	var center := BASE * 0.5
	draw_arc(center, 114, 0, TAU, 48, Color("554044"), 1, true)
	_outline(center, 84.0, 4, PI / 4.0, Color("554044"), 1.0)
	for side in [-1.0, 1.0]:
		for offset in [-1.0, 1.0]:
			var base := center + Vector2(567.0 * side, 237.0 * offset)
			draw_polyline(PackedVector2Array([base + Vector2(-50.0 * side, 0), base, base + Vector2(0, -38.0 * offset)]), Color("82634d"), 3, true)


func _draw_actor(p: Vector2, direction: Vector2, hurt: float) -> void:
	var facing := direction.normalized() if direction.length_squared() > 0.01 else Vector2.RIGHT
	draw_circle(p + Vector2(0, 8), 26, Color("17121bd8"), true, -1, true)
	draw_arc(p, 22.5, facing.angle() - 0.70, facing.angle() + 0.70, 16, DispatchSkin.BRASS, 2.4, true)
	draw_line(p + facing * 24.0, p + facing * 32.0, DispatchSkin.PAPER, 2.2, true)
	draw_rect(Rect2(p + Vector2(-16, -14), Vector2(32, 31)), Color("957359"))
	var coating := DispatchSkin.PAPER.lerp(HAZARD, clampf(hurt * 2.5, 0.0, 0.48))
	draw_rect(Rect2(p + Vector2(-14, -16), Vector2(28, 29)), coating)
	draw_rect(Rect2(p + Vector2(-11, -13), Vector2(22, 23)), Color("e8d6b9"))
	draw_line(p + Vector2(-14, -16), p + Vector2(14, -16), Color("fff7e6"), 2)
	var eye := p + facing * 3.0
	draw_circle(eye + Vector2(-4, -3), 2, DispatchSkin.INK, true, -1, true)
	draw_circle(eye + Vector2(4, -3), 2, DispatchSkin.INK, true, -1, true)
	draw_arc(eye + Vector2(0, 1), 4.0, 0.35, PI - 0.35, 9, DispatchSkin.INK, 1.25, true)
	draw_rect(Rect2(p + Vector2(-8, 13), Vector2(16, 3)), DispatchSkin.BRASS)


func _draw_enemy(enemy: Dictionary, elapsed: float) -> void:
	var p: Vector2 = enemy.get("pos", Vector2.ZERO)
	var radius := maxf(3.0, float(enemy.get("r", 12.0)))
	var ink := _tint(enemy.get("color"), HAZARD)
	var kind := str(enemy.get("kind", "grunt"))
	var facets := 5
	match kind:
		"grunt":
			facets = 3
		"runner", "phaser", "mite":
			facets = 4
		"elite", "spitter", "sniper", "healer":
			facets = 6
		"boss":
			facets = 8
	draw_circle(p + Vector2(0, radius * 0.27), radius * 0.91, Color("17121bc4"), true, -1, true)
	var opacity := 0.33 if kind == "phaser" and bool(enemy.get("phase", false)) else 1.0
	if bool(enemy.get("charging", false)):
		var warning: Vector2 = enemy.get("warning", p)
		draw_dashed_line(p, warning, Color(HAZARD, 0.62), 2.0, 11.0, true, true)
		draw_arc(warning, 17.0, 0.0, TAU, 24, Color(HAZARD, 0.72), 1.5, true)
	if not reduced_motion:
		ink = ink.lerp(DispatchSkin.PAPER, clampf(float(enemy.get("flash", 0.0)) * 3.2, 0.0, 0.35))
	var corners := _corners(p, radius, facets, -PI / 2.0)
	draw_colored_polygon(corners, Color(DispatchSkin.INK, opacity))
	corners.append(corners[0])
	draw_polyline(corners, Color(ink, opacity), 2.1, true)
	draw_circle(p, maxf(2.0, radius * 0.27), Color(ink, opacity), true, -1, true)
	if bool(enemy.get("warded", false)) or bool(enemy.get("invulnerable", false)):
		draw_arc(p, radius + 5.0, 0.0, TAU, 24, Color(DispatchSkin.SOUL, 0.65), 1.1, true)
	var max_hp := maxf(1.0, float(enemy.get("max_hp", 1.0)))
	var health := clampf(float(enemy.get("hp", max_hp)) / max_hp, 0.0, 1.0)
	if kind == "boss" or kind == "elite":
		var pulse := 0.23 if reduced_motion else 0.23 + 0.10 * sin(elapsed * 3.6)
		draw_arc(p, radius + 9.0, 0.0, TAU, 35, Color(ink, pulse), 3.0, true)
	if health < 0.99 or kind == "boss" or kind == "elite":
		var width := radius * 2.1
		var origin := p + Vector2(-width * 0.5, -radius - 10.0)
		draw_rect(Rect2(origin, Vector2(width, 3)), DispatchSkin.INK)
		draw_rect(Rect2(origin, Vector2(width * health, 3)), ink)


func _draw_gem(gem: Dictionary) -> void:
	var p: Vector2 = gem.get("pos", Vector2.ZERO)
	var radius := clampf(float(gem.get("r", 5.0)), 3.0, 12.0)
	var tint := _tint(gem.get("color"), DispatchSkin.READY)
	draw_circle(p, radius * 1.8, Color(tint, 0.14), true, -1, true)
	draw_colored_polygon(_corners(p, radius, 4, 0.0), tint)
	draw_line(p - Vector2(0, radius * 0.50), p, DispatchSkin.PAPER, 1.3, true)


func _draw_projectile(shot: Dictionary) -> void:
	var p: Vector2 = shot.get("pos", Vector2.ZERO)
	var radius := clampf(float(shot.get("r", 4.0)), 2.0, 28.0)
	var hostile := bool(shot.get("hostile", false))
	var tint := _tint(shot.get("color"), HAZARD if hostile else DispatchSkin.READY)
	var velocity: Vector2 = shot.get("vel", Vector2.ZERO)
	var heading := velocity.angle() if velocity.length_squared() > 0.01 else 0.0
	var forward := Vector2.from_angle(heading)
	var side := forward.orthogonal()
	var age := float(shot.get("age", 0.0))
	var trail := forward * minf(23.0, velocity.length() * 0.038)
	var kind := str(shot.get("kind", ""))
	if hostile:
		draw_line(p - trail, p, Color(tint, 0.40), maxf(1.0, radius * 0.6), true)
		draw_circle(p, radius + 1.5, DispatchSkin.INK, true, -1, true)
		draw_circle(p, radius, tint, true, -1, true)
		draw_circle(p, maxf(1.0, radius * 0.35), Color(DispatchSkin.PAPER, 0.86), true, -1, true)
		return
	match kind:
		"blade":
			if not reduced_motion:
				draw_line(p - trail, p, Color(tint, 0.45), radius * 0.46, true)
			FX.gear(self, p, radius + 2.0, heading + (0.0 if reduced_motion else age * 12.0), tint)
		"boomer":
			var spin := heading + (0.0 if reduced_motion else age * 9.0)
			FX.polygon(self, FX.corners(p, radius + 1.5, 4, spin + PI * 0.25), Color(DispatchSkin.INK, 0.95), tint, 2.2)
			draw_line(p - Vector2.from_angle(spin) * 4.0, p + Vector2.from_angle(spin) * 4.0, tint, 2, true)
		"wave":
			FX.arc_cut(self, p - forward * (radius * 0.4), radius * 1.3, heading, 0.90, tint, 0.84, reduced_motion, radius > 20.0)
		"knife", "lance", "turret":
			var length := radius * (2.7 if kind == "lance" else 1.75)
			var tip := p + forward * length
			var base := p - forward * (length * 0.55)
			var hollow := PackedVector2Array([tip, base + side * radius * 0.64, p - forward * 2.0, base - side * radius * 0.64])
			if not reduced_motion:
				draw_line(p - trail, p, Color(tint, 0.44), radius * 0.7, true)
			FX.polygon(self, hollow, Color(tint, 0.42), tint, 1.3)
			draw_line(base + forward * 5.0, tip, DispatchSkin.PAPER if not reduced_motion else tint, 1.4, true)
		"seeker", "ricochet":
			if trail.length_squared() > 2.0 and not reduced_motion:
				draw_line(p - trail, p, Color(tint, 0.40), radius * 0.65, true)
			FX.polygon(self, FX.corners(p, radius + 1.0, 4 if kind == "seeker" else 6, heading), DispatchSkin.INK, tint, 1.4)
			draw_circle(p, radius * 0.33, tint, true, -1, true)
		_:
			draw_circle(p, radius + 2.0, Color(tint, 0.26), true, -1, true)
			draw_circle(p, radius * 0.77, tint, true, -1, true)


func _draw_zone(zone: Dictionary) -> void:
	var p: Vector2 = zone.get("pos", Vector2.ZERO)
	var radius := maxf(2.0, float(zone.get("r", 16.0)))
	var tint := _tint(zone.get("color"), DispatchSkin.SOUL)
	var max_life := float(zone.get("max_life", 1.0))
	var life := 1.0 if not is_finite(max_life) else clampf(float(zone.get("life", 1.0)) / maxf(0.001, max_life), 0.0, 1.0)
	var kind := str(zone.get("kind", ""))
	match kind:
		"turret":
			FX.turret(self, p, radius, float(zone.get("visual_heading", zone.get("angle", 0.0))), tint)
		"nova":
			var strength := maxf(0.18, 1.0 - radius / maxf(1.0, float(zone.get("limit", radius))))
			var lines := Color(tint, (0.52 if reduced_motion else 0.92) * strength)
			if not reduced_motion:
				draw_arc(p, radius, 0, TAU, 46, Color(tint, 0.27 * strength), 11.0, true)
			draw_arc(p, radius, 0, TAU, 46, lines, 2.8, true)
			draw_arc(p, maxf(1.0, radius - 8.0), 0, TAU, 40, Color(lines, lines.a * 0.54), 1.3, true)
			FX.halo(self, p, radius + 5.0, lines, 0.0 if reduced_motion else radius * 0.011, 8)
		"mine", "swarm":
			var sides := 6 if kind == "mine" else 3
			FX.polygon(self, FX.corners(p, maxf(7.0, radius), sides, float(zone.get("angle", 0.0))),
				Color(DispatchSkin.INK, 0.9), tint, 1.6)
			draw_circle(p, minf(3.5, radius * 0.3), tint, true, -1, true)
			if kind == "mine":
				FX.halo(self, p, radius + 5.0, Color(tint, 0.51), 0.0, 4)
		_:
			if not reduced_motion:
				draw_circle(p, radius, Color(tint, 0.07 + life * 0.066), true, -1, true)
			var turn := 0.0 if reduced_motion else life * 0.6
			FX.halo(self, p, radius, Color(tint, 0.30 + life * 0.25), turn, 6 if kind == "void" else 8)
			if kind == "meteor":
				draw_line(p - Vector2(11, 0), p + Vector2(11, 0), tint, 1.5, true)
				draw_line(p - Vector2(0, 11), p + Vector2(0, 11), tint, 1.5, true)
				draw_arc(p, radius * 0.62, 0, TAU, 20, Color(tint, 0.5), 1.25, true)
			elif kind == "void":
				FX.halo(self, p, radius * 0.64, Color(tint, 0.38), -turn, 4)
				draw_circle(p, minf(25.0, radius * 0.36), Color(DispatchSkin.INK, 0.86), true, -1, true)
			elif kind == "poison" or kind == "fire":
				var marker := 3 if kind == "fire" else 4
				for index in marker:
					var turn_angle := TAU * index / marker + turn
					var at := p + Vector2.from_angle(turn_angle) * radius * 0.52
					FX.polygon(self, FX.corners(at, 5.0, marker, turn_angle), Color(tint, 0.17), Color(tint, 0.50), 1.15)


func _draw_effect(effect: Dictionary) -> void:
	var p: Vector2 = effect.get("pos", Vector2.ZERO)
	var radius := maxf(1.0, float(effect.get("r", 12.0)))
	var life := clampf(float(effect.get("life", 1.0)) / maxf(0.001, float(effect.get("max_life", 1.0))), 0.0, 1.0)
	var fade := life * (0.68 if reduced_motion else 0.91)
	var age := 1.0 - life
	var tint := Color(_tint(effect.get("color"), DispatchSkin.BRASS), fade)
	var kind := str(effect.get("kind", ""))
	match kind:
		"text":
			if effect.has("impact") and life > 0.46:
				var size_px := clampf(float(effect.impact_radius) * 0.68 + 5.0, 8.0, 26.0)
				FX.hit_mark(self, effect.impact, size_px, float(effect.impact_heading),
					Color(tint, fade * 0.80), age * 2.0, str(effect.impact_style), reduced_motion)
			var copy := str(effect.get("text", ""))
			var label_pos := p - Vector2(float(copy.length()) * 3.5, 0.0 if reduced_motion else 15.0 * age)
			var font := get_theme_default_font()
			draw_string(font, label_pos, copy, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, tint)
		"arc":
			FX.arc_cut(self, p, radius, float(effect.angle), float(effect.get("spread", PI * 0.5)) * 0.5,
				tint, fade, reduced_motion, bool(effect.get("heavy", false)))
		"muzzle":
			var ray := Vector2.from_angle(float(effect.get("angle", 0.0)))
			var muzzle := p + ray * radius
			var muzzle_tip := muzzle + ray * (5.0 if reduced_motion else 19.0 * life)
			var side := ray.orthogonal() * 5.0
			draw_polyline(PackedVector2Array([muzzle + side, muzzle_tip, muzzle - side]), tint, 1.8, true)
			if not reduced_motion:
				draw_line(muzzle, muzzle_tip, Color(DispatchSkin.PAPER, fade * 0.85), 2.3, true)
		"bolt", "beam", "trail":
			var target: Vector2 = effect.get("to", p)
			var width := clampf(float(effect.get("width", 2.2)), 1.0, 22.0)
			if kind == "bolt":
				FX.bolt(self, p, target, width, tint, reduced_motion)
			else:
				var broad := width * (1.4 if reduced_motion else 2.4)
				draw_line(p, target, Color(tint, fade * 0.27), broad, true)
				draw_line(p, target, tint, width * (0.61 if reduced_motion else 1.0), true)
		"gate":
			var from_center := Vector2.from_angle(float(effect.get("angle", 0.0)))
			draw_line(p - from_center * radius * 0.8, p + from_center * radius * 0.8, tint, 2, true)
			FX.halo(self, p, radius, tint, 0.0, 5)
		"burst", "stuck":
			var r := radius * (1.0 if reduced_motion else 0.62 + 0.63 * age)
			for index in (3 if reduced_motion else 5):
				var dir := Vector2.from_angle(TAU * index / 5.0 + p.x * 0.041)
				draw_line(p + dir * r * 0.5, p + dir * r, tint, 1.5, true)
		"nova-core":
			FX.halo(self, p, radius * (1.0 if reduced_motion else 0.7 + age * 0.4), tint, 0.0, 6)
		_:
			var ring := radius * (1.0 if reduced_motion else 0.78 + age * 0.22)
			if kind == "shock":
				FX.halo(self, p, ring, Color(tint, fade * 0.82), 0.0 if reduced_motion else age * 0.6, 8)
				if not reduced_motion:
					draw_arc(p, maxf(1.0, ring - 7.0), 0, TAU, 34, Color(tint, fade * 0.22), 4.0, true)
			else:
				draw_arc(p, ring, 0, TAU, 26, Color(tint, fade * 0.67), 1.45, true)


func _draw_touch() -> void:
	for center in [PAD, ATTACK]:
		draw_circle(center, TOUCH_RADIUS, Color(DispatchSkin.INK, 0.69), true, -1, true)
		draw_arc(center, TOUCH_RADIUS, 0.0, TAU, 40, DispatchSkin.RULE, 2.0, true)
	draw_circle(PAD + touch_movement * 37.0, 22, Color(DispatchSkin.SOUL, 0.64), true, -1, true)
	var fill := DispatchSkin.BRASS if _attack_touch != -1 else DispatchSkin.PAPER
	var label := Loc.pick("攻击", "ATTACK")
	var font := get_theme_default_font()
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 19).x
	draw_string(font, ATTACK + Vector2(-width * 0.5, 6), label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 19, fill)


func _corners(center: Vector2, radius: float, points: int, phase: float) -> PackedVector2Array:
	var polygon := PackedVector2Array()
	for i in points:
		polygon.append(center + Vector2.from_angle(TAU * i / points + phase) * radius)
	return polygon


func _outline(center: Vector2, radius: float, points: int, phase: float, tint: Color, width: float) -> void:
	var polygon := _corners(center, radius, points, phase)
	polygon.append(polygon[0])
	draw_polyline(polygon, tint, width, true)

