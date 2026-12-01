extends Node

const Levels = preload("res://campaign/levels.gd")
const CampaignWorld2D = preload("res://campaign/world_2d.gd")
const CampaignWorld3D = preload("res://campaign/world_3d.gd")
const GameUI = preload("res://campaign/ui.gd")
const CircuitRules = preload("res://campaign/rules.gd")
const FeedbackFX = preload("res://campaign/fx_director.gd")
const WorldLocale = preload("res://integration/loc.gd")
const ABILITY_IDS = ["gravity", "spirit", "dimension"]

var levels: Array = []
var current_level: Dictionary = {}
var current_index: int = 0
var frontier: int = 0
var mode: String = "2D"
var flags: Dictionary = {}
var abilities: Dictionary = {}
var seals: Dictionary = {}
var completed_levels: Dictionary = {}
var checkpoint_state: Dictionary = {}
var checkpoints: Dictionary = {}
var options: Dictionary = {"unlimited_spirit": false, "muted": false,"reduced_motion":false}
var world: Node
var ui: CanvasLayer
var audio: AudioStreamPlayer
var fx: CanvasLayer
var active: bool = false
var transitioning: bool = false
var recall_done: bool = false
var epilogue_active: bool = false
var campaign_complete: bool = false
var pending_advance: bool = false
var save_found: bool = false
var failures: int = 0
var last_notice: String = ""
var save_error: String = ""
var save_path: String = "user://campaign-v05.json"
var test_mode: bool = false
var comic_seen: bool = false
var sequence_warning: float = -10.0
var completion_space_armed: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	test_mode = "--campaign-test" in OS.get_cmdline_user_args()
	if test_mode:
		save_path = "user://campaign-v05-review.json"
	levels = Levels.all_levels()
	_bind("left", [KEY_A, KEY_LEFT]); _bind("right", [KEY_D, KEY_RIGHT])
	_bind("depth_up", [KEY_W, KEY_UP]); _bind("depth_down", [KEY_S, KEY_DOWN])
	_bind("jump", [KEY_SPACE]); _bind("descend", [KEY_C])
	_bind("next_level", [KEY_SPACE])
	_bind("flip", [KEY_G]); _bind("spirit", [KEY_Q]); _bind("dimension", [KEY_F])
	_bind("interact", [KEY_E]); _bind("restart", [KEY_R])
	_bind("pause_game", [KEY_ESCAPE]); _bind("mute_game", [KEY_M])
	audio = AudioStreamPlayer.new()
	add_child(audio)
	_load_save()
	ui = GameUI.new()
	ui.game = self
	add_child(ui)
	fx = FeedbackFX.new()
	fx.game = self
	add_child(fx)
	ui.show_title()

func _bind(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for code in keys:
		var key := InputEventKey.new()
		key.physical_keycode = code
		if not InputMap.action_has_event(action, key):
			InputMap.action_add_event(action, key)

func _input(event: InputEvent) -> void:
	if is_instance_valid(ui) and ui.page == "complete" and event is InputEventKey and event.is_action("next_level"):
		# Space belongs to the completion page, not a focused menu button.
		get_viewport().set_input_as_handled()
		if not event.pressed:
			completion_space_armed = true
		elif not event.echo and completion_space_armed:
			advance_next()

func _process(_delta: float) -> void:
	if not is_instance_valid(ui):
		return
	if ui.page == "complete":
		if not Input.is_action_pressed("next_level"):
			completion_space_armed = true
		if completion_space_armed and Input.is_action_just_pressed("next_level"):
			advance_next()
		return
	if Input.is_action_just_pressed("pause_game"):
		ui.escape()
	if Input.is_action_just_pressed("mute_game"):
		options.muted = not bool(options.muted)
		_save()
		ui.refresh()
	if ui.page != "game" or get_tree().paused or transitioning:
		return
	if Input.is_action_just_pressed("restart"):
		ui.show_retry()
	if Input.is_action_just_pressed("interact") and is_instance_valid(world):
		world.try_interact()
	if Input.is_action_just_pressed("dimension") and is_instance_valid(world):
		if not can_use("dimension"):
			notice("第三章借到维度能力后，F 锚点才会回应。")
		elif world.player.ghost:
			notice("先按 Q 回到身体，再使用锚点。")
		elif not world.player.is_on_floor():
			notice("请先在锚点站稳。")
		else:
			var nearest: Dictionary = world.nearest_anchor()
			if nearest.get("kind", "") == "anchor":
				request_dimension(str(nearest.id))
			else:
				notice("找到有编号的黄铜锚点，站稳后按 F。")
	ui.refresh()

func can_use(id: String) -> bool:
	return bool(abilities.get(id, false))

func grant_ability(id: String) -> void:
	if id not in ABILITY_IDS or can_use(id):
		return
	abilities[id] = true
	var names: Dictionary = {"gravity":"重力许可 · G 翻转上下，落稳后可再次翻转。", "spirit":"灵魂许可 · 固定地面 Q 出窍，再 Q 回到原身体。", "dimension":"维度许可 · 站稳编号锚点，F 展开另一工作面。"}
	notice(names[id])
	tone(660.0)
	_save()

func notice(text: String, display_text: String = "") -> void:
	last_notice = text
	if is_instance_valid(ui):
		ui.set_notice(WorldLocale.t(text) if display_text.is_empty() else display_text)

func activate_flag(id: String) -> void:
	if id.is_empty() or flags.get(id, false):
		return
	flags[id] = true
	tone(520.0)
	if is_instance_valid(ui):
		ui.refresh()

func toggle_flag(id: String) -> void:
	flags[id] = not bool(flags.get(id,false))
	notice("线路已切换 · 黄铜主路" if flags[id] else "线路已切换 · 梅紫支路")
	tone(460 if flags[id] else 350)

func advance_sequence(order: Array, step: String, done: String) -> void:
	if bool(flags.get(done,false)) or bool(flags.get(step,false)): return
	var next: String = ""
	for key in order:
		if not bool(flags.get(str(key),false)):
			next = str(key); break
	if step != next:
		for key in order: flags.erase(str(key))
		var now: float = Time.get_ticks_msec()/1000.0
		if now-sequence_warning>1.0:
			notice("接线顺序不对，先前签入已复位。按编号从第一处重新接通。")
			sequence_warning = now
		return
	activate_flag(step)
	if flags_satisfied(order):
		activate_flag(done)
		notice("顺序继电器已接通，整条线路保持开启。")
	else:
		var progress := [order.find(step) + 1, order.size()]
		var source := "签入 %d / %d · 继续找下一个编号。"
		var pattern := WorldLocale.pick(source, "Stamped %d / %d · Find the next number.")
		notice(source % progress, pattern % progress)

func flags_satisfied(ids: Array) -> bool:
	for id in ids:
		if not bool(flags.get(str(id), false)):
			return false
	return true

func new_game() -> void:
	abilities.clear(); seals.clear(); completed_levels.clear(); checkpoints.clear(); flags.clear()
	current_index = 0; frontier = 0
	recall_done = false; epilogue_active = false; campaign_complete = false
	pending_advance = false
	comic_seen = false
	failures = 0
	current_level = levels[0]
	checkpoint_state = _initial_checkpoint()
	checkpoints[current_level.id] = checkpoint_state.duplicate(true)
	_save(true)
	active = true
	_load_world("2D", checkpoint_state.pos, 1.0)
	ui.show_comic(true)

func continue_game() -> void:
	if not save_found:
		new_game()
		return
	current_level = levels[current_index]
	checkpoint_state = checkpoints.get(current_level.id, _initial_checkpoint()).duplicate(true)
	flags = checkpoint_state.get("flags", {}).duplicate(true)
	active = true
	_load_world(str(checkpoint_state.get("mode", "2D")), checkpoint_state.pos, float(checkpoint_state.get("gravity",1)))
	if pending_advance and completed_levels.has(str(current_level.id)):
		completion_space_armed = not Input.is_action_pressed("next_level")
		get_tree().paused = true
		ui.show_complete()
	else:
		if current_index==0 and not comic_seen: ui.show_comic(true)
		else:
			ui.show_game()
			var level_name := str(current_level.name)
			notice("交接记录已恢复 · " + level_name, WorldLocale.t("交接记录已恢复") + " · " + WorldLocale.t(level_name))

func _initial_checkpoint() -> Dictionary:
	var map: Dictionary = current_level.maps["2D"]
	return {"id":"entry", "mode":"2D", "pos":map.spawn.duplicate(), "gravity":float(map.get("gravity",1)), "flags":{}}

func _load_world(new_mode: String, spawn: Array, gravity: float) -> void:
	get_tree().paused = false
	if is_instance_valid(world):
		remove_child(world)
		world.queue_free()
	mode = "2D" if new_mode == "epilogue" else new_mode
	var map: Dictionary = current_level.get("epilogue", {}) if new_mode == "epilogue" else current_level.maps.get(mode,{})
	if map.is_empty():
		push_error("Missing campaign map: " + str(current_level.id) + " / " + new_mode)
		return
	world = CampaignWorld2D.new() if mode == "2D" else CampaignWorld3D.new()
	world.game = self
	world.layout = map.duplicate(true)
	world.layout.spawn = spawn.duplicate()
	world.layout.gravity = gravity
	world.mode_name = mode
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	transitioning = false
	if is_instance_valid(ui):
		ui.refresh()

func checkpoint_reached(obj: Dictionary, checkpoint_mode: String) -> void:
	if not flags_satisfied(obj.get("requires", [])):
		return
	var cp_id: String = str(obj.id)
	if checkpoint_state.get("id", "") == cp_id and checkpoint_state.get("mode", "") == checkpoint_mode:
		return
	var signature: String = str(obj.get("seal", ""))
	if signature in ABILITY_IDS:
		seals[signature] = true
	checkpoint_state = {"id":cp_id,"mode":checkpoint_mode,"pos":obj.pos.duplicate(),"gravity":float(obj.get("gravity",1)),"flags":flags.duplicate(true)}
	checkpoints[current_level.id] = checkpoint_state.duplicate(true)
	failures = 0
	if not _save():
		notice(save_error)
	elif signature == "dimension":
		var story := "折页王签下了第三枚王印。"
		notice(story, WorldLocale.pick(story, "The Fold King signed the third seal."))

func request_respawn(reason: String) -> void:
	if transitioning or not active:
		return
	transitioning = true
	failures += 1
	call_deferred("_restore_checkpoint", reason)

func _restore_checkpoint(reason: String = "回到本段安全工位。") -> void:
	flags = checkpoint_state.get("flags", {}).duplicate(true)
	_load_world(str(checkpoint_state.get("mode","2D")), checkpoint_state.pos, float(checkpoint_state.get("gravity",1)))
	ui.show_game()
	var hint := " · 工单中有分级提示，可随时查看。" if failures >= 3 else ""
	notice(reason + hint, WorldLocale.t(reason) + WorldLocale.t(hint))

func retry_checkpoint() -> void:
	ui.show_game()
	request_respawn("本段机关已复位；已完成的交接保留。")

func request_dimension(anchor_id: String) -> void:
	if transitioning or not can_use("dimension") or epilogue_active:
		return
	if not is_instance_valid(world) or world.player.ghost or not world.player.is_on_floor():
		notice("锚点需要站稳的肉身；请先回身。")
		return
	var source: Dictionary = world.nearest_anchor()
	if source.is_empty() or str(source.get("id","")) != anchor_id:
		notice("请先走到这个编号的锚点。")
		return
	if not is_equal_approx(float(source.get("gravity",1)),float(world.player.gravity_sign)):
		notice("请按锚点箭头调整站立方向。")
		return
	var opposite: String = "3D" if mode == "2D" else "2D"
	var target_map: Dictionary = current_level.maps.get(opposite,{})
	var target: Dictionary = {}
	for obj in target_map.get("objects",[]):
		if obj.get("kind","") == "anchor" and str(obj.id) == anchor_id:
			target = obj
			break
	if target.is_empty():
		notice("这处标记没有可用的另一面。")
		return
	var g: float = float(world.player.gravity_sign)
	if not is_equal_approx(g,float(target.get("gravity",1))):
		notice("这个锚点需要相同方向的支撑，请先调整重力。")
		return
	if not _target_clear(target_map, target.pos, opposite):
		notice("另一面的落点被占用；先检查相连机关。")
		return
	transitioning = true
	call_deferred("_enter_other_mode", opposite, target.pos, g, anchor_id)

func _target_clear(map: Dictionary, pos: Array, target_mode: String) -> bool:
	for door in map.get("doors",[]):
		if CircuitRules.gate_open(self,door,{}):
			continue
		if target_mode == "2D":
			var r: Array = door.rect
			if Rect2(r[0]-16,r[1]-18,r[2]+32,r[3]+36).has_point(Vector2(pos[0],pos[1])):
				return false
		else:
			var b: Array = door.box
			if absf(float(pos[0])-float(b[0])) < float(b[3])/2+0.32 and absf(float(pos[1])-float(b[1])) < float(b[4])/2+0.36 and absf(float(pos[2])-float(b[2])) < float(b[5])/2+0.32:
				return false
	return true

func _enter_other_mode(opposite: String, pos: Array, gravity: float, anchor_id: String) -> void:
	_load_world(opposite,pos,gravity)
	var detail := "W/S 走进纵深；F 从同号锚点返回。" if opposite == "3D" else "回到平面工作面，已接通的机关仍然有效。"
	var prefix := "锚点 %s · "
	notice(prefix % anchor_id + detail, WorldLocale.pick(prefix, "Anchor %s · ") % anchor_id + WorldLocale.t(detail))
	tone(740.0)

func complete_level() -> void:
	if transitioning or str(current_level.id) == "D10":
		return
	transitioning = true
	completed_levels[current_level.id] = true
	pending_advance = true
	var seal: String = str(current_level.get("seal",""))
	if seal in ABILITY_IDS:
		seals[seal] = true
	frontier = maxi(frontier, mini(current_index+1,levels.size()-1))
	_save()
	call_deferred("_show_completion")

func _show_completion() -> void:
	if is_instance_valid(world) and world.player.has_method("play_celebration"):
		world.player.play_celebration()
		await get_tree().physics_frame
		await get_tree().physics_frame
	transitioning = false
	completion_space_armed = not Input.is_action_pressed("next_level")
	get_tree().paused = true
	ui.show_complete()
	tone(880.0)

func advance_next() -> void:
	if not is_instance_valid(ui) or ui.page != "complete" or not pending_advance or transitioning:
		return
	completion_space_armed = false
	transitioning = true
	Input.action_release("next_level")
	Input.action_release("jump")
	call_deferred("_advance_after_key_frame",current_index)

func _advance_after_key_frame(expected_index: int) -> void:
	# A released action can remain just_pressed in its original physics tick.
	# Keep that tick on the paused completion page before spawning the player.
	await get_tree().physics_frame
	await get_tree().physics_frame
	if current_index != expected_index or not pending_advance or ui.page != "complete":
		if current_index == expected_index and pending_advance:
			transitioning = false
		return
	Input.action_release("jump")
	current_index = mini(current_index+1,levels.size()-1)
	_enter_level(current_index)

func select_level(index: int) -> void:
	if index < 0 or index > frontier:
		return
	if epilogue_active:
		continue_game()
		return
	if completed_levels.has(str(levels[index].id)):
		checkpoints.erase(str(levels[index].id))
	_enter_level(index)

func _enter_level(index: int) -> void:
	pending_advance = false
	current_index = index
	current_level = levels[index]
	checkpoint_state = checkpoints.get(current_level.id, _initial_checkpoint()).duplicate(true)
	flags = checkpoint_state.get("flags",{}).duplicate(true)
	checkpoints[current_level.id] = checkpoint_state.duplicate(true)
	active = true
	transitioning = false
	_save()
	_load_world(str(checkpoint_state.get("mode","2D")),checkpoint_state.pos,float(checkpoint_state.get("gravity",1)))
	ui.show_game()
	notice(str(current_level.story))

func finish_recall() -> void:
	if transitioning:
		return
	if seals.size() < 3 or not flags_satisfied(["final_g","final_s","final_d"]):
		notice("总机还在等待三位王者的签名，以及三路继电器。")
		return
	recall_done = true
	epilogue_active = true
	var ending: Dictionary = current_level.epilogue
	checkpoint_state = {"id":"epilogue","mode":"epilogue","pos":ending.spawn.duplicate(),"gravity":1,"flags":flags.duplicate(true)}
	checkpoints[current_level.id] = checkpoint_state.duplicate(true)
	_save()
	transitioning = true
	call_deferred("_enter_epilogue")

func _enter_epilogue() -> void:
	_load_world("epilogue",checkpoint_state.pos,1)
	ui.show_game()
	notice("交接完成。Shift 正沿黄铜线路回家。走到原来的空键槽，按 E 查看明日班表。")

func finish_campaign() -> void:
	if not recall_done:
		return
	epilogue_active = false
	campaign_complete = true
	pending_advance = false
	completed_levels["D10"] = true
	_save()
	get_tree().paused = true
	ui.show_ending()

func _save(seed_backup: bool = false) -> bool:
	var packet: Dictionary = {"version":1,"layout_revision":2,"comic_seen":comic_seen,"campaign":"shift-missing-v05","index":current_index,"frontier":frontier,"abilities":abilities,"seals":seals,"completed":completed_levels,"checkpoints":checkpoints,"options":options,"recall_done":recall_done,"epilogue_active":epilogue_active,"campaign_complete":campaign_complete,"pending_advance":pending_advance}
	var text: String = JSON.stringify(packet, "\t")
	var file := FileAccess.open(save_path+".tmp",FileAccess.WRITE)
	if file == null:
		save_error = "存档写入失败，当前内存进度保留。"
		return false
	file.store_string(text)
	file.close()
	if FileAccess.file_exists(save_path):
		var previous: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
		if previous is Dictionary and _valid_packet(previous):
			DirAccess.copy_absolute(save_path,save_path+".bak")
		elif seed_backup:
			DirAccess.copy_absolute(save_path,save_path+".unreadable-"+str(int(Time.get_unix_time_from_system())))
	var result: Error = DirAccess.rename_absolute(save_path+".tmp",save_path)
	if result != OK:
		save_error = "存档替换失败，备份与内存进度保留。"
		return false
	save_found = true
	save_error = ""
	if seed_backup:
		DirAccess.copy_absolute(save_path,save_path+".bak")
	return true

func _load_save() -> void:
	for path in [save_path,save_path+".bak"]:
		if not FileAccess.file_exists(path):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not parsed is Dictionary or not _valid_packet(parsed):
			continue
		var p: Dictionary = parsed
		current_index = clampi(int(p.get("index",0)),0,levels.size()-1)
		frontier = clampi(int(p.get("frontier",0)),current_index,levels.size()-1)
		for id in ABILITY_IDS:
			if p.abilities.get(id,false): abilities[id] = true
			if p.get("seals",{}).get(id,false): seals[id] = true
		completed_levels = p.get("completed",{}).duplicate(true)
		checkpoints = p.checkpoints.duplicate(true)
		options.merge(p.get("options",{}),true)
		recall_done = bool(p.get("recall_done",false))
		epilogue_active = bool(p.get("epilogue_active",false))
		campaign_complete = bool(p.get("campaign_complete",false))
		pending_advance = bool(p.get("pending_advance",false))
		comic_seen = bool(p.get("comic_seen",current_index>0 or not completed_levels.is_empty()))
		if int(p.get("layout_revision",1))<2:
			_migrate_old_layout()
		save_found = true
		if path.ends_with(".bak"):
			save_error = "主记录损坏，已从上一次交接记录恢复。"
		return
	if FileAccess.file_exists(save_path):
		save_error = "存档记录无法读取。可开始新的寻找；旧文件保留。"

func _valid_packet(p: Dictionary) -> bool:
	if p.get("version",0) != 1 or p.get("campaign","") != "shift-missing-v05": return false
	if not _finite_number(p.get("layout_revision",1)) or int(p.get("layout_revision",1))>2: return false
	for field in ["abilities","seals","completed","checkpoints","options"]:
		if not p.get(field) is Dictionary: return false
	for field in ["index","frontier"]:
		if not _finite_number(p.get(field)): return false
		if float(p[field]) != floor(float(p[field])): return false
	if int(p.index)<0 or int(p.index)>=levels.size() or int(p.frontier)<int(p.index) or int(p.frontier)>=levels.size(): return false
	var old_layout: bool = int(p.get("layout_revision",1))<2
	for field in ["recall_done","epilogue_active","campaign_complete","pending_advance","comic_seen"]:
		if p.has(field) and not p[field] is bool: return false
	for field in ["abilities","seals"]:
		for id in p[field]:
			if id not in ABILITY_IDS or not p[field][id] is bool: return false
	var known: Dictionary = {}
	for l in levels: known[str(l.id)] = l
	for id in p.completed:
		if not known.has(id) or not p.completed[id] is bool: return false
	for key in p.options:
		if key not in ["muted","unlimited_spirit","reduced_motion"] or not p.options[key] is bool: return false
	for id in p.checkpoints:
		if not known.has(id) or not p.checkpoints[id] is Dictionary: return false
		var cp: Dictionary = p.checkpoints[id]
		if not cp.get("id") is String or not cp.get("mode") is String or not cp.get("pos") is Array or not cp.get("flags") is Dictionary: return false
		var map_mode: String = str(cp.mode)
		var level: Dictionary = known[id]
		var map: Dictionary = {}
		if map_mode == "epilogue":
			if id != "D10" or not p.get("recall_done",false): return false
			map = level.get("epilogue",{})
		else: map = level.maps.get(map_mode,{})
		if map.is_empty(): return false
		var dimensions: int = 3 if map_mode == "3D" else 2
		if cp.pos.size()!=dimensions or not _finite_number(cp.get("gravity")): return false
		if not is_equal_approx(absf(float(cp.gravity)),1): return false
		for coordinate in cp.pos:
			if not _finite_number(coordinate): return false
		var limits: Array = map.bounds
		for axis in range(dimensions):
			if not old_layout and (float(cp.pos[axis]) < float(limits[axis]) or float(cp.pos[axis]) > float(limits[axis+dimensions])): return false
		var authored: bool = str(cp.id) in ["entry","epilogue"]
		for obj in map.get("objects",[]):
			if obj.get("kind","") == "checkpoint" and str(obj.id)==str(cp.id): authored=true; break
		if not authored and not old_layout: return false
		for flag in cp.flags:
			if not flag is String or not cp.flags[flag] is bool: return false
	if p.get("epilogue_active",false) and (not p.get("recall_done",false) or int(p.index)!=levels.size()-1): return false
	if p.get("pending_advance",false) and not p.completed.get(str(levels[int(p.index)].id),false): return false
	return true

func _migrate_old_layout() -> void:
	var replacement: Dictionary = {}
	for level in levels:
		if not checkpoints.has(str(level.id)): continue
		var map: Dictionary = level.maps["2D"]
		replacement[str(level.id)]={"id":"entry","mode":"2D","pos":map.spawn.duplicate(),"gravity":float(map.get("gravity",1)),"flags":{}}
	if epilogue_active:
		var map: Dictionary = levels[levels.size()-1].epilogue
		replacement["D10"]={"id":"epilogue","mode":"epilogue","pos":map.spawn.duplicate(),"gravity":1,"flags":{}}
	checkpoints = replacement
	save_error = "工单布局已更新：保留能力与完成记录，当前关从新版安全入口继续。"

func _finite_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))

func tone(hz: float) -> void:
	if options.get("muted",false) or not is_instance_valid(audio):
		return
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = 22050
	var data := PackedByteArray()
	data.resize(4410)
	for i in range(2205):
		var v: int = int(sin(TAU*hz*float(i)/22050.0)*2600.0*(1.0-float(i)/2205.0))
		data.encode_s16(i*2,v)
	sample.data = data
	audio.stop()
	audio.stream = sample
	audio.play()

func _exit_tree() -> void:
	if is_instance_valid(audio):
		audio.stop()
		audio.stream = null
