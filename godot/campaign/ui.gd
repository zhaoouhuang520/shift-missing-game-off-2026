extends CanvasLayer

const PAPER = Color("f5ecd8")
const INK = Color("332838")
const PLUM = Color("342738")
const MUTED = Color("a99c9f")
const GOLD = Color("d7b67a")
const GREEN = Color("94bd9f")
const PURPLE = Color("c9b0e0")
const TitleArt = preload("res://art/asset-title-desk.png")
const PlaytestRoutes = preload("res://playtest/routes.gd")

var game: Node
var root: Control
var panel: Control
var hud: Control
var page: String = "title"
var return_page: String = "title"
var objective: Label
var level_name: Label
var keys: Array = []
var context: Label
var spirit_info: Label
var spirit_bar: ProgressBar
var spirit_time_bar: ProgressBar
var spirit_distance: Label
var chapter_progress: Label
var relay_progress: Label
var ability_plates: Array = []
var _page_tween: Tween
var spirit_panel: Control
var notice_text: String = ""
var notice_time: float = 0.0
var comic_view: Control
var comic_starts_game: bool = false
var comic_in_progress: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_hud()

func _process(delta: float) -> void:
	if page == "game" and not get_tree().paused:
		notice_time = maxf(0,notice_time-delta)
	refresh()

func _skin(bg: Color, border: Color = GOLD, rounded: int = 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(rounded)
	return s

func _box(parent: Node, rect: Rect2, bg: Color = PLUM, border: Color = GOLD) -> Panel:
	var p := Panel.new()
	p.position = rect.position; p.size = rect.size
	p.add_theme_stylebox_override("panel",_skin(bg,border))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p

func _label(parent: Node, text: String, rect: Rect2, size: int = 18, color: Color = PAPER) -> Label:
	var n := Label.new()
	n.text = text; n.position = rect.position; n.size = rect.size
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.add_theme_font_size_override("font_size",size)
	n.add_theme_color_override("font_color",color)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(n)
	return n

func _button(parent: Node, text: String, rect: Rect2, action: Callable, primary: bool = false) -> Button:
	var n := Button.new()
	n.text = text; n.position = rect.position; n.size = rect.size
	n.add_theme_font_size_override("font_size",18)
	n.add_theme_color_override("font_color",INK if primary else PAPER)
	n.add_theme_color_override("font_hover_color",INK)
	n.add_theme_color_override("font_pressed_color",INK)
	n.add_theme_stylebox_override("normal",_skin(GOLD if primary else Color("493749")))
	n.add_theme_stylebox_override("hover",_skin(PAPER))
	n.add_theme_stylebox_override("pressed",_skin(Color("c3a36c")))
	n.add_theme_stylebox_override("focus",_skin(Color(0,0,0,0),PAPER,10))
	n.pressed.connect(action)
	parent.add_child(n)
	n.mouse_entered.connect(func():
		if not game.options.get("reduced_motion",false):
			var t := n.create_tween()
			t.tween_property(n,"modulate",Color("fff0ce"),0.12))
	n.mouse_exited.connect(func(): n.modulate=Color.WHITE)
	return n

func _build_hud() -> void:
	hud = Control.new()
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud)
	_box(hud,Rect2(20,14,704,101),Color("302535f2"),Color("c49d65"))
	_box(hud,Rect2(28,22,5,85),GOLD,GOLD)
	chapter_progress = _label(hud,"",Rect2(48,24,430,20),12,MUTED)
	level_name = _label(hud,"",Rect2(48,44,655,27),21,GOLD)
	objective = _label(hud,"",Rect2(48,78,655,28),17)
	relay_progress = _label(hud,"",Rect2(537,24,165,20),12,GREEN)
	relay_progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for i in range(3):
		var x: int = 816+i*147
		var plate := _box(hud,Rect2(x,18,136,80),Color("40303fee"),Color("8f7557"))
		ability_plates.append(plate)
		_box(hud,Rect2(x+9,27,29,28),PAPER,GOLD)
		var letter := _label(hud,["G","Q","F"][i],Rect2(x+11,27,25,27),18,INK)
		letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label(hud,["⇅ 重力","◉ 离体","◇ 维度"][i],Rect2(x+46,28,85,27),16,GOLD)
		keys.append(_label(hud,"",Rect2(x+12,64,113,26),15))
	_box(hud,Rect2(24,653,1232,49),Color("302535f2"),Color("8f7557"))
	context = _label(hud,"",Rect2(42,665,1196,28),16)
	spirit_panel = _box(hud,Rect2(862,605,380,97),Color("302535f5"),Color("937aa7"))
	spirit_info = _label(hud,"",Rect2(875,613,355,23),14,PURPLE)
	spirit_distance = _label(hud,"",Rect2(875,650,355,22),13,PAPER)
	spirit_bar = ProgressBar.new()
	spirit_bar.position = Vector2(875,693); spirit_bar.size = Vector2(355,4)
	spirit_bar.show_percentage = false; spirit_bar.max_value = 1
	spirit_bar.add_theme_font_size_override("font_size",1)
	spirit_bar.add_theme_stylebox_override("background",_skin(Color("302535"),Color("302535"),4))
	spirit_bar.add_theme_stylebox_override("fill",_skin(PURPLE,PURPLE,4))
	spirit_bar.size=Vector2(355,4)
	spirit_bar.position.y=685
	hud.add_child(spirit_bar)
	spirit_time_bar = ProgressBar.new()
	spirit_time_bar.position = Vector2(875,641); spirit_time_bar.size = Vector2(355,4)
	spirit_time_bar.show_percentage=false;spirit_time_bar.max_value=7
	spirit_time_bar.add_theme_font_size_override("font_size",1)
	spirit_time_bar.add_theme_stylebox_override("background",_skin(INK,INK,2))
	spirit_time_bar.add_theme_stylebox_override("fill",_skin(GOLD,GOLD,2))
	spirit_time_bar.size=Vector2(355,4)
	hud.add_child(spirit_time_bar)
	hud.hide()

func _clear_page() -> void:
	if is_instance_valid(panel):
		root.remove_child(panel)
		panel.queue_free()
	panel = Control.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(panel)
	hud.hide()
	if is_instance_valid(_page_tween): _page_tween.kill()
	if not game.options.get("reduced_motion",false):
		panel.modulate.a=0.75
		_page_tween=create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_page_tween.tween_property(panel,"modulate:a",1.0,0.16)

func _backdrop(dim: float = 0.67) -> void:
	var art := TextureRect.new()
	var cover_path: String = "res://campaign/art-v06/cover-v06.png"
	art.texture = load(cover_path) if ResourceLoader.exists(cover_path) else TitleArt
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.position = Vector2.ZERO; art.size = Vector2(1280,720)
	panel.add_child(art)
	var shade := ColorRect.new()
	shade.color = Color(0.16,0.10,0.17,dim)
	shade.size = Vector2(1280,720)
	panel.add_child(shade)

func show_title() -> void:
	page = "title"
	get_tree().paused = true
	_clear_page(); _backdrop(0.13)
	_box(panel,Rect2(32,50,408,624),Color("302535ed"))
	_label(panel,"黄昏维修站  /  值班登记",Rect2(66,82,344,30),16,GOLD)
	_label(panel,"SHIFT\nMISSING",Rect2(62,132,350,162),54,PAPER)
	_label(panel,"Shift 失踪事件",Rect2(66,301,344,42),28,GOLD)
	_label(panel,"所有 Shift 一夜失踪。\n两个空键槽，一张未签的交接单。\n沿着线索，去键盘背面找答案。",Rect2(66,364,344,92),18)
	var title: String = "回到工单柜" if game.campaign_complete else ("继续值班" if game.save_found else "开始寻找")
	_button(panel,title,Rect2(66,477,342,52),show_book if game.campaign_complete else game.continue_game,true)
	_button(panel,"设置",Rect2(66,546,104,42),func(): show_settings("title"))
	_button(panel,"试玩首页",Rect2(304,546,104,42),_return_to_playtest_home).name = "PlaytestHomeButton"
	if game.save_found:
		_button(panel,"重新开始",Rect2(66,607,342,38),show_new_confirm)
		_button(panel,"工单柜",Rect2(185,546,104,42),show_book)
	_box(panel,Rect2(632,480,133,29),Color("302535ed"))
	_label(panel,"左 Shift · 空",Rect2(643,482,118,25),15)
	_box(panel,Rect2(1094,399,145,29),Color("302535ed"))
	_label(panel,"右 Shift · 空",Rect2(1106,401,130,25),15)
	_label(panel,"G 上下换班  ·  Q 留下身体  ·  F 展开世界",Rect2(735,568,500,32),18,PAPER)
	_label(panel,"31 张工单  /  故事解谜冒险",Rect2(735,606,470,30),17)
	_button(panel,"重读序章漫画",Rect2(930,652,305,44),func(): show_comic(false))
	if not game.save_error.is_empty():
		_label(panel,game.save_error,Rect2(735,432,470,70),17,Color("efb7a2"))

func _return_to_playtest_home() -> void:
	var error := PlaytestRoutes.go_home(get_tree())
	if error != OK:
		OS.alert("无法打开试玩首页。请检查试玩合辑是否完整。", "SHIFT MISSING")

func show_comic(start_game: bool = false) -> void:
	comic_starts_game = start_game
	comic_in_progress = true
	page = "comic"
	get_tree().paused = true
	_clear_page()
	var script_path: String = "res://campaign/comic_intro.gd"
	if not ResourceLoader.exists(script_path):
		push_error("Comic introduction is not installed")
		return
	comic_view = Control.new()
	comic_view.set_script(load(script_path))
	comic_view.reduced_motion = bool(game.options.get("reduced_motion",false))
	comic_view.process_mode = Node.PROCESS_MODE_ALWAYS
	comic_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	comic_view.finished.connect(_comic_finished)
	panel.add_child(comic_view)

func _comic_finished() -> void:
	if not comic_in_progress: return
	comic_in_progress = false
	for action in ["interact","jump","comic_next"]: Input.action_release(action)
	if is_instance_valid(comic_view): comic_view.queue_free()
	if comic_starts_game:
		game.comic_seen = true
		game._save()
		show_game()
		game.notice(str(game.current_level.story))
	else: show_title()

func show_game() -> void:
	page = "game"
	get_tree().paused = false
	if is_instance_valid(panel):
		panel.hide()
	hud.show()
	refresh()

func set_notice(text: String) -> void:
	notice_text = text
	notice_time = 6.0
	refresh()

func refresh() -> void:
	if page != "game" or game.current_level.is_empty():
		return
	# Godot applies the inherited theme after parenting the meters. Refit only
	# once that deferred minimum-size update has finished.
	if spirit_bar.size.y>4: spirit_bar.size=Vector2(355,4)
	if spirit_time_bar.size.y>4: spirit_time_bar.size=Vector2(355,4)
	level_name.text = str(game.current_level.id) + "  ·  " + str(game.current_level.name) + "  /  " + game.mode
	objective.text = "查看明日值班表，按 E 确认" if game.epilogue_active else str(game.current_level.objective)
	var chapter: int = maxi(0,int((game.current_index-1)/10))
	chapter_progress.text = "黄昏维修站  /  序章" if game.current_index==0 else ["倒班车间","身外办公室","折页档案馆"][mini(chapter,2)]+"  /  %02d · 10" % (1+(game.current_index-1)%10)
	var relays: int=0
	var done: int=0
	if is_instance_valid(game.world):
		for obj in game.world.layout.get("objects",[]):
			if obj.get("kind","") not in ["soul","sensor","lever"]: continue
			if obj.get("toggle",false): continue
			relays+=1
			if game.flags.get(str(obj.get("flag",obj.get("id",""))),false): done+=1
	relay_progress.text = "签入 %d / %d" % [done,relays] if relays>0 else "沿线寻找下一张工单"
	var status: Dictionary = game.world.player_status() if is_instance_valid(game.world) else {}
	var ids: Array = ["gravity","spirit","dimension"]
	var titles: Array = ["G · 上下","Q · 出窍","F · 维度"]
	for i in range(3):
		var state: String = "未获许可"
		if game.can_use(ids[i]):
			state = "已获得"
			if i == 0: state = "可翻转" if status.get("flip_ready",true) else "落稳恢复"
			if i == 1: state = "Q 回身" if status.get("ghost",false) else "站稳出窍"
			if i == 2: state = "锚点切换"
		keys[i].text = state
		keys[i].modulate = Color.WHITE if game.can_use(ids[i]) else Color("877c85")
		ability_plates[i].modulate = Color.WHITE if game.can_use(ids[i]) else Color("a59a9f")
	var is_ghost: bool = bool(status.get("ghost",false))
	context.size.x = 810 if is_ghost else 1196
	spirit_info.visible = is_ghost
	spirit_bar.visible = is_ghost
	spirit_panel.visible=is_ghost
	spirit_distance.visible=is_ghost
	spirit_time_bar.visible=is_ghost
	if is_ghost:
		spirit_info.text = ("时间 · 不限时" if game.options.unlimited_spirit else "时间 · %.1f / 7.0 秒" % float(status.get("time_left",7))) + "    Q 回身"
		spirit_distance.text = "牵引 · 已用 %d%%，保持与身体的连接" % int(clampf(float(status.get("distance_ratio",0)),0,1)*100)
		spirit_bar.value = 1.0 - float(status.get("distance_ratio",0))
		spirit_time_bar.value = 7 if game.options.unlimited_spirit else float(status.get("time_left",7))
	var hint: String = game.world.get_context_hint() if is_instance_valid(game.world) else ""
	context.text = notice_text if notice_time > 0 else (hint if not hint.is_empty() else "A/D 移动 · Space 跳跃 · E 交互 · Esc 工单/提示 · R 重试本段")
	if not game.save_error.is_empty():
		context.text = game.save_error
		context.add_theme_color_override("font_color",Color("efb7a2"))
	else:
		context.add_theme_color_override("font_color",PAPER)

func _modal(title: String, description: String = "") -> void:
	get_tree().paused = true
	_clear_page()
	var shade := ColorRect.new()
	shade.color = Color(0.12,0.08,0.14,0.84); shade.size = Vector2(1280,720)
	panel.add_child(shade)
	_box(panel,Rect2(300,90,680,550),Color("342939"))
	_label(panel,title,Rect2(346,120,594,54),32,GOLD)
	if not description.is_empty():
		_label(panel,description,Rect2(346,188,590,125),20)
	if not game.save_error.is_empty():
		_label(panel,game.save_error,Rect2(346,607,588,25),14,Color("efb7a2"))

func show_pause() -> void:
	page = "pause"
	_modal("暂时歇一会儿",str(game.current_level.id) + " · " + str(game.current_level.name))
	_button(panel,"继续值班",Rect2(346,264,588,49),show_game,true)
	_button(panel,"工单提示",Rect2(346,329,282,48),show_hints)
	_button(panel,"重试本段",Rect2(650,329,284,48),show_retry)
	_button(panel,"工单柜",Rect2(346,393,282,48),show_book)
	_button(panel,"设置",Rect2(650,393,284,48),func(): show_settings("pause"))
	_button(panel,"回到标题",Rect2(346,478,282,48),show_title)
	_button(panel,"试玩首页",Rect2(650,478,284,48),_return_to_playtest_home)
	_label(panel,"安全工位与已完成的交接会自动保存。",Rect2(346,561,588,28),16,MUTED)

func show_retry() -> void:
	page = "retry"
	_modal("重试这一段？","回到最近的安全工位，重置当前段机关。\n已经完成的段落、能力与王印会保留。")
	_button(panel,"重试本段",Rect2(346,367,282,52),game.retry_checkpoint,true)
	_button(panel,"继续当前尝试",Rect2(650,367,284,52),show_game)

func show_new_confirm() -> void:
	page = "new_confirm"
	_modal("重新开始寻找？","这会新建本次长篇进度，从空键槽重新开始。\n原型的旧存档不受影响。")
	_button(panel,"重新开始",Rect2(346,367,282,52),game.new_game,true)
	_button(panel,"保留进度",Rect2(650,367,284,52),show_title)

func show_settings(from: String = "pause") -> void:
	page = "settings"; return_page = from
	_modal("值班偏好","辅助设置不会改变主线结局。")
	_button(panel,"声音："+("关闭" if game.options.muted else "开启"),Rect2(346,283,588,49),func(): game.options.muted=not game.options.muted; game._save(); show_settings(return_page))
	_button(panel,"灵魂计时："+("不限时" if game.options.unlimited_spirit else "标准 7 秒"),Rect2(346,351,588,49),func(): game.options.unlimited_spirit=not game.options.unlimited_spirit; game._save(); show_settings(return_page))
	_button(panel,"动态效果："+("简化" if game.options.get("reduced_motion",false) else "完整"),Rect2(346,419,588,49),func(): game.options.reduced_motion=not game.options.get("reduced_motion",false); game._save(); show_settings(return_page))
	_label(panel,"不限时仍保留活动距离。简化动态不会改变碰撞与解法。",Rect2(346,489,588,44),16,MUTED)
	_button(panel,"返回",Rect2(346,538,588,49),show_title if return_page=="title" else show_pause,true)

func show_hints() -> void:
	page = "hints"
	_modal("这一张工单",str(game.current_level.objective))
	var hints: Array = game.current_level.get("hints",[])
	var content := RichTextLabel.new()
	content.name = "HintBody"
	content.position = Vector2(346,275); content.size = Vector2(588,180)
	content.add_theme_font_size_override("normal_font_size",18)
	content.add_theme_color_override("default_color",PAPER)
	content.scroll_active = true
	content.selection_enabled = true
	content.text = "先看电线连接的对象，再选一种能改变路线的能力。"
	panel.add_child(content)
	for i in range(3):
		var index: int = mini(i,hints.size()-1)
		_button(panel,str(i+1)+" 级提示",Rect2(346+i*201,475,186,45),func(): content.text = str(hints[index]) if index>=0 else str(game.current_level.objective))
	_button(panel,"继续尝试",Rect2(346,550,588,48),show_game,true)

func show_book() -> void:
	page = "book"
	get_tree().paused = true
	_clear_page(); _backdrop()
	_box(panel,Rect2(40,28,1200,664),Color("302535f7"))
	_label(panel,"黄昏维修站 · 工单柜",Rect2(72,46,800,43),30,GOLD)
	_label(panel,"完成盖章，当前夹签，后续封存。选择已开放的工单继续或重玩。",Rect2(74,98,1000,31),17)
	_button(panel,"P00 · 空了两个位置",Rect2(74,146,338,43),func(): game.select_level(0))
	var names: Array = ["倒班车间 · G","身外办公室 · Q","折页档案馆 · F"]
	for c in range(3):
		_label(panel,names[c],Rect2(74+c*386,211,365,32),21,GOLD)
		for j in range(10):
			var index: int = 1+c*10+j
			var l: Dictionary = game.levels[index]
			var completed: bool = game.completed_levels.has(str(l.id))
			var unlocked: bool = index <= game.frontier
			var text: String = ("✓ " if completed else ("▸ " if index==game.current_index else "○ "))+str(l.id)+" "+str(l.name)
			if not unlocked: text = str(l.id)+" · 封存"
			var b: Button = _button(panel,text,Rect2(74+c*386,251+j*35,365,31),func(): game.select_level(index))
			b.add_theme_font_size_override("font_size",15)
			b.disabled = not unlocked
	_button(panel,"继续当前工单" if game.active else "回到标题",Rect2(856,625,338,43),game.continue_game if game.active else show_title,true)
	_label(panel,"王印："+str(game.seals.size())+" / 3",Rect2(74,632,500,30),17,GREEN)

func show_complete() -> void:
	page = "complete"
	var seal: String = str(game.current_level.get("seal",""))
	_modal("工单已完成" if seal.is_empty() else "王者签下了交接单",str(game.current_level.name)+"\n"+("新的王印已装入总机。下一章的门通电了。" if not seal.is_empty() else "接通了一段回家的路，继续下一张工单。"))
	_button(panel,"下一张工单",Rect2(346,373,588,54),game.advance_next,true)
	_button(panel,"看看工单柜",Rect2(346,450,588,47),show_book)
	_label(panel,"已完成 "+str(game.completed_levels.size())+" / 31",Rect2(346,552,588,30),17,GREEN)
	_label(panel,"空格 Space · 下一张工单",Rect2(346,505,588,32),20,GOLD)
	var stamp := _box(panel,Rect2(754,290,174,53),Color("342939"),GREEN)
	stamp.pivot_offset=Vector2(87,26)
	stamp.rotation=-0.11
	var ink := _label(stamp,"交接完成  ✓",Rect2(8,8,158,36),22,GREEN)
	ink.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	if not game.options.get("reduced_motion",false):
		stamp.scale=Vector2(1.28,1.28);stamp.modulate.a=0
		var t:=create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		t.set_parallel(true)
		t.tween_property(stamp,"scale",Vector2.ONE,0.27).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(stamp,"modulate:a",1.0,0.18)

func show_ending() -> void:
	page = "ending"
	_modal("明日照常，但有人轮班","Shift 全部归位。\n班表上也有了备用键帽自己的名字。\n\n“今天到这里，明天有人接班。”")
	_button(panel,"回到工单柜",Rect2(346,463,588,54),show_book,true)
	_button(panel,"回到标题",Rect2(346,542,588,47),show_title)

func escape() -> void:
	match page:
		"comic": _comic_finished()
		"game": show_pause()
		"pause","retry","hints": show_game()
		"settings": show_title() if return_page=="title" else show_pause()
		"book": show_game() if game.active else show_title()
		"new_confirm": show_title()
		"complete": pass
		"ending": show_title()
