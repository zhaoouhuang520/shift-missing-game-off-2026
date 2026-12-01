extends "res://campaign/main.gd"

const Rooms = preload("res://integration/rooms.gd")
const Lines = preload("res://integration/lines.gd")
const Loc = preload("res://integration/loc.gd")
const StationUI = preload("res://integration/station_ui.gd")
const DispatchSkin = preload("res://integration/dispatch_skin.gd")
const Trial = preload("res://integration/trial.gd")
const Soundtrack = preload("res://integration/audio_director.gd")
const CHINESE_FONT = preload("res://integration/fonts/ChillRoundF.ttf")
const CABINET_HUB_POSITION := [658,600]
const CABINET_BACK_POSITION := [10.55,0.38,5.77]
const CABINET_BACK_OPEN_LABEL := "E · 推门回空格站"
const PERMIT_LINES := {"G1":"G1-01","S1":"S1-02","D1":"D1-01"}
const TRIAL_RESULT_LINES := ["OVL-06","OVL-06A","OVL-07"]
const SOUL_HATCH_HUB_POSITION := [760,600]
const SOUL_HATCH_OFFICE_POSITION := [1250,600]

var room_id := "H0"
var section := 0
var attack_tier := 0
var visited_rooms := {}
var unlocked_shortcuts := {}
var unlocked_trams := {}
var completed_sections := {}
var broken_targets := {}
var feathers := {}
var keepsakes := {}
var bench := "H0"
var player_name := ""
var default_signature := false
var postgame_exploration := false
var station_ui: CanvasLayer
var trial: Node
var soundtrack: Soundtrack
var indexed_levels := {}
var reverse_origin := ""
var shortcut_landing := ""
var desktop_trial_attempt := ""

func _ready() -> void:
	ThemeDB.fallback_font = CHINESE_FONT
	ThemeDB.get_default_theme().default_font = CHINESE_FONT
	process_mode = PROCESS_MODE_ALWAYS
	test_mode = "--shift-integration-test" in OS.get_cmdline_user_args()
	save_path = "user://shift-missing-integrated-test.json" if test_mode else "user://shift-missing-integrated.json"
	for level in Levels.all_levels():
		indexed_levels[level.id] = level
	_bind("left", [KEY_A, KEY_LEFT]); _bind("right", [KEY_D, KEY_RIGHT])
	_bind("depth_up", [KEY_W, KEY_UP]); _bind("depth_down", [KEY_S, KEY_DOWN])
	_bind("jump", [KEY_SPACE]); _bind("descend", [KEY_C])
	_bind("flip", [KEY_G]); _bind("spirit", [KEY_Q]); _bind("dimension", [KEY_F])
	_bind("interact", [KEY_E]); _bind("restart", [KEY_R])
	_bind("pause_game", [KEY_ESCAPE]); _bind("room_map", [KEY_M])
	soundtrack = Soundtrack.new()
	add_child(soundtrack)
	options.music_volume = Soundtrack.DEFAULT_MUSIC
	options.effects_volume = Soundtrack.DEFAULT_EFFECTS
	_load_save()
	trial = Trial.new()
	trial.game = self
	add_child(trial)
	station_ui = StationUI.new()
	station_ui.game = self
	add_child(station_ui)
	Loc.initialize()
	if Loc.has_choice():
		station_ui.show_title()
	else:
		station_ui.show_language_gate()

func on_language_changed() -> void:
	if is_instance_valid(world) and world.has_method("refresh_language"):
		world.refresh_language()

func _input(_event: InputEvent) -> void:
	pass

func sync_audio() -> void:
	if not is_instance_valid(station_ui) or not is_instance_valid(soundtrack):
		return
	var page: String = station_ui.page
	var zone: String = Rooms.ROOMS[room_id][2]
	var key: String = {
		"hub":"station", "gravity":"gravity", "spirit":"spirit", "dimension":"dimension",
		"overload":"overload", "flight":"sky"
	}.get(zone, "station")
	if not active or page in ["title","new"]:
		key = "title"
	elif room_id == "EP" or page in ["ending","name"]:
		key = "epilogue"
	elif room_id == "FIN":
		key = "recall"
	elif page == "comic" or (room_id == "H0" and not comic_seen):
		key = "prologue"
	soundtrack.apply_settings(options)
	soundtrack.set_scene(key)
	soundtrack.set_overlay(page in ["pause","settings","map","hint","receipt","tram"])

func play_cue(name: String) -> void:
	if is_instance_valid(soundtrack):
		soundtrack.apply_settings(options)
		soundtrack.cue(name)

func tone(hz: float) -> void:
	play_cue("fold" if is_equal_approx(hz,740.0) else "latch")

func _process(_delta: float) -> void:
	if not is_instance_valid(station_ui):
		return
	if trial.blocks_station_input():
		return
	soundtrack.apply_settings(options)
	if Input.is_action_just_pressed("pause_game"):
		station_ui.escape()
	if station_ui.page in ["game","map"] and Input.is_action_just_pressed("room_map"):
		station_ui.toggle_map()
	if station_ui.page != "game" or get_tree().paused or transitioning or not active:
		return
	if not Rooms.is_sky(room_id):
		if Input.is_action_just_pressed("restart"):
			request_respawn("返回安全工位。")
		if Input.is_action_just_pressed("interact"):
			station_ui.begin_interaction(world.nearest_interaction())
			world.try_interact()
			station_ui.end_interaction()
		if Input.is_action_just_pressed("dimension") and not transitioning:
			if not can_use("dimension"):
				notice("折页档案馆还没有签发 F 许可。")
			elif world.player.ghost or not world.player.is_on_floor():
				notice("先回身，在编号锚点站稳后按 F。")
			else:
				var anchor: Dictionary = world.nearest_anchor()
				if anchor.is_empty():
					notice("附近没有折页锚点。")
				else:
					request_dimension(str(anchor.id))
	station_ui.update_hud()

func new_game() -> void:
	station_ui.depth_help_seen = false
	abilities.clear()
	seals.clear()
	flags.clear()
	visited_rooms.clear()
	unlocked_shortcuts.clear()
	unlocked_trams.clear()
	completed_sections.clear()
	broken_targets.clear()
	feathers.clear()
	keepsakes.clear()
	checkpoints.clear()
	attack_tier = 0
	bench = "H0"
	player_name = ""
	default_signature = false
	recall_done = false
	campaign_complete = false
	postgame_exploration = false
	comic_seen = false
	room_id = "H0"
	section = 0
	shortcut_landing = ""
	desktop_trial_attempt = ""
	continue_game()

func continue_game() -> void:
	station_ui.show_game()
	var origin := "H0" if _is_s1_roof_arrival(reverse_origin) else ""
	if not shortcut_landing.is_empty():
		origin = Rooms.SHORTCUTS[shortcut_landing] if room_id == shortcut_landing else shortcut_landing
	_enter_room(room_id if save_found and _zone_open(room_id) else "H0", origin, section if save_found else 0, true)
	if not comic_seen:
		station_ui.show_comic()
	elif opens_ending_on_continue():
		station_ui.show_ending()
	elif not campaign_complete and room_id == "FIN" and recall_done:
		station_ui.show_recall()

func opens_ending_on_continue() -> bool:
	return campaign_complete and room_id == "EP" and not postgame_exploration

func continue_exploring() -> void:
	if not campaign_complete or room_id != "EP" or transitioning:
		return
	postgame_exploration = true
	station_ui.show_game()
	if not _enter_room("H0", "EP", 0, true):
		notice(Loc.pick("暂时没能保存探索位置，下次自动存档会再保存。", "Couldn't save your exploration location yet. The next autosave will try again."))
		return
	if OS.has_feature("web") and OS.is_userfs_persistent():
		JavaScriptBridge.force_fs_sync()

func abandon_to_title() -> void:
	_save()
	active = false
	get_tree().paused = false
	if is_instance_valid(world):
		remove_child(world)
		world.queue_free()
		world = null
	station_ui.show_title()

func notice(text: String, display_text: String = "") -> void:
	if not text.is_empty() and is_instance_valid(station_ui):
		last_notice = text
		var permit := str(PERMIT_LINES.get(room_id,""))
		if not permit.is_empty() and text == Lines.raw(permit) and station_ui.interaction_fixture.begins_with("permit_"):
			var body := display_text if not display_text.is_empty() else Loc.english(text)
			station_ui.set_notice("✓ 许可已签发 · " + text,DispatchSkin.READY,6.0,false,"✓ Permit issued · " + body)
		else:
			station_ui.set_notice(text,StationUI.PAPER,-1.0,true,display_text)

func grant_ability(id: String) -> void:
	var allowed := {"gravity":"G1", "spirit":"S1", "dimension":"D1"}
	if allowed.get(id, "") != room_id or can_use(id):
		return
	abilities[id] = true
	play_cue("permit")
	_save()

func activate_flag(id: String) -> void:
	super.activate_flag(id)
	if room_id == "H0" and id == "night_door":
		completed_sections.P00 = true
		_save()

func section_id() -> String:
	return str(current_level.get("id", room_id))

func _has_seal(id: String) -> bool:
	if id == "overload" and attack_tier == 0:
		return false
	return seals.get(id, false) and can_use(id)

func seal_count() -> int:
	var count := 0
	for id in Rooms.SEALS:
		count += int(_has_seal(id))
	return count

func _zone_open(id: String) -> bool:
	if not Rooms.ROOMS.has(id):
		return false
	match Rooms.ROOMS[id][2]:
		"spirit": return _has_seal("gravity")
		"dimension": return _has_seal("gravity") and _has_seal("spirit")
		"overload":
			return _has_seal("gravity") and _has_seal("spirit") and _has_seal("dimension") and (id == "R0" or _has_seal("overload"))
		"flight":
			return _has_seal("overload") and _has_seal("dimension") and _has_seal("spirit") and _has_seal("gravity")
	if id == "FIN" or id == "EP":
		return seal_count() == Rooms.SEALS.size() and (id != "EP" or recall_done)
	return true

func can_travel(source: String, destination: String, shortcut := "") -> bool:
	if not shortcut.is_empty():
		if not _zone_open(destination):
			return false
		var inner: String = shortcut
		var outer: String = Rooms.SHORTCUTS.get(inner, "")
		if shortcut == "D3" and not can_use("dimension"):
			return false
		if shortcut == "S3" and not can_use("spirit"):
			return false
		return unlocked_shortcuts.get(shortcut, false) and visited_rooms.has(inner) and outer in [source, destination] and inner in [source, destination] and source != destination
	if not map_passage_open(source,destination):
		return false
	if [source, destination] == ["H0","S1"]:
		return mode == "2D" and is_instance_valid(world) and is_equal_approx(float(world.player.gravity_sign), -1.0) and world.player.is_on_floor() and not world.player.ghost
	if [source, destination] == ["D5","R0"]:
		return section_id() == "D09" and mode == "3D"
	return true

func map_passage_open(source: String, destination: String) -> bool:
	if not _zone_open(destination):
		return false
	if [source, destination] == ["H0","G1"]:
		return completed_sections.get("P00",false) or (room_id == "H0" and flags.get("night_door",false))
	if [source, destination] == ["H0","S1"]:
		return _has_seal("gravity")
	if [source, destination] == ["S5","D1"]:
		return _has_seal("spirit")
	if [source, destination] == ["D5","R0"]:
		return _has_seal("dimension")
	if [source, destination] == ["R0","R1"]:
		return attack_tier >= 1 and broken_targets.has("r0_crystal")
	if [source, destination] == ["R1","R2"]:
		return _trial_corridor_cleared()
	if source in ["H0","R2"] and destination == "K1":
		return attack_tier >= 1 and can_use("gravity") and can_use("spirit") and _trial_corridor_cleared() and broken_targets.has("r2_north") and (source == "R2" or broken_targets.has("h0_north"))
	if [source, destination] == ["K5","H0"]:
		return _has_seal("flight")
	if [source, destination] == ["K1","H0"]:
		return broken_targets.has("h0_north") or _has_seal("flight")
	for chain in Rooms.CHAINS:
		var index: int = chain.find(source)
		if index < 0:
			continue
		if index > 0 and chain[index - 1] == destination:
			return visited_rooms.has(destination)
		if index < chain.size() - 1 and chain[index + 1] == destination:
			if Rooms.is_sky(source):
				return feathers.has(source)
			if source == "H0" and destination == "FIN":
				return seal_count() == Rooms.SEALS.size()
			if source == "FIN":
				return recall_done
			var sublevels: Array = Rooms.sections(source)
			return not sublevels.is_empty() and completed_sections.get(sublevels.back(), false)
	return false

func _trial_corridor_cleared() -> bool:
	return broken_targets.has("r1_crystal") and broken_targets.has("r1_bug_1") and broken_targets.has("r1_bug_2") and broken_targets.has("r1_bug_3") and broken_targets.has("r1_bug_4")

func _branch(id: String) -> Array:
	for chain in Rooms.CHAINS:
		if id in chain and id != "H0":
			return chain
	return []

func _return_to(destination: String) -> void:
	if not can_travel(room_id, destination):
		notice("通道还未联通。")
		return
	var destination_section := 0
	if visited_rooms.has(destination) and destination not in ["H0","FIN","EP"] and not Rooms.is_sky(destination):
		destination_section = Rooms.sections(destination).size() - 1
	_go(destination, destination_section, true)

func _go(destination: String, next_section := 0, use_checkpoint := false, from_tram := false, previous_workbench := false) -> void:
	if transitioning:
		return
	transitioning = true
	var origin := "tram" if from_tram else ("workbench" if previous_workbench else room_id)
	call_deferred("_enter_room", destination, origin, next_section, use_checkpoint)

func _enter_room(destination: String, origin: String, next_section: int, use_checkpoint: bool) -> bool:
	if not _zone_open(destination):
		transitioning = false
		return false
	station_ui.clear_notice()
	room_id = destination
	reverse_origin = origin
	visited_rooms[destination] = true
	section = clampi(next_section, 0, maxi(0, Rooms.sections(destination).size() - 1))
	shortcut_landing = _linked_shortcut(origin)
	active = true
	if Rooms.is_sky(room_id):
		current_level = {"id":room_id,"name":Rooms.ROOMS[room_id][0],"hints":[]}
		_enter_sky(origin)
	else:
		var key := str(Rooms.sections(room_id)[section])
		current_level = indexed_levels.get(key, Rooms.hall(room_id))
		if room_id == "H0":
			current_level = _hub_level()
		elif key == "D03":
			current_level = current_level.duplicate()
			current_level.story = "收件柜的铜铰链露在廊桥后面。沿折页锚点绕到背面。"
			current_level.hints = [
				"绕到收件柜背面，接通廊桥。",
				"从锚点 A 展开，沿左廊和后廊绕到 B。收件柜就在 B 旁边。",
				"从柜背查看便条并拉闸。沿接通的廊桥走到 C，折回平面继续下一工位。"
			]
		var start := _room_checkpoint()
		if use_checkpoint and not _has_linked_entry() and checkpoints.has(_checkpoint_key()):
			start = checkpoints[_checkpoint_key()].duplicate(true)
		checkpoint_state = start
		flags = start.flags.duplicate(true)
		_load_world(start.mode, start.pos, float(start.gravity))
		var wording := Lines.raw(Rooms.INTRO.get(room_id, "")) if section == 0 else ""
		if wording.is_empty():
			wording = str(current_level.get("story", ""))
		if room_id == "H0" and origin == "G5":
			wording = "这里就是空格站的顶街。铜轨往东伸，红晶挡住了上层。"
		elif room_id == "S1" and origin == "H0":
			wording = Lines.raw("S1-01") + "\n按 G 落到下层，找灵魂许可。"
		elif shortcut_landing == "D3":
			wording = "从里侧推开的，是空格站那只夹着纸角的收件柜。" if room_id == "H0" else "收件柜背面 · 沿接通的廊桥走到锚点 C，再按 F 折回档案馆。"
		elif shortcut_landing == "S3":
			wording = "东下的魂锁闸通到了空格站。按 E 可以从同一道闸返回紫网气闸。" if room_id == "H0" else "紫网气闸还通着。沿近路门旁的通道继续交接。"
		elif shortcut_landing == "K2":
			wording = "从藤桥的盆底风闸，回到了玻璃廊那道透风的顶缝。"
		elif shortcut_landing == "K4":
			wording = "风车塔的风道接上了空格站的顶盖。"
		elif room_id == "H0" and origin == "K5":
			wording = "晚风落向空格站中央井。五格王印都亮了，五印电梯就在井口西侧。"
		elif origin == "tram" and unlocked_shortcuts.has(room_id):
			if room_id == "S3":
				wording = "气闸廊邮车站。回空格站的魂锁闸在前一工位。"
			elif room_id == "D3":
				wording = "维修环邮车站。回空格站的收件柜在前一工位的柜背。"
		notice(wording if not wording.is_empty() else str(Rooms.ROOMS[room_id][0]))
	station_ui.update_hud()
	sync_audio()
	if not origin.is_empty():
		play_cue("door")
	return _save()

func _checkpoint_key() -> String:
	return room_id + ":" + section_id()

func _has_linked_entry() -> bool:
	return not shortcut_landing.is_empty() or (room_id == "H0" and reverse_origin in ["G1","S1","K1","K5"]) or (room_id == "S1" and section == 0 and reverse_origin == "H0") or (room_id == "R2" and reverse_origin == "K1") or _returning_to_completed_workbench()

func _linked_shortcut(origin: String) -> String:
	for inner in Rooms.SHORTCUTS:
		var outer: String = Rooms.SHORTCUTS[inner]
		if not unlocked_shortcuts.has(inner) or not can_travel(origin,room_id,inner):
			continue
		if (room_id == outer and origin == inner) or (room_id == inner and origin == outer and section == (1 if inner == "G5" else 0)):
			return inner
	return ""

func _returning_to_completed_workbench() -> bool:
	if not completed_sections.get(section_id(),false):
		return false
	if reverse_origin == "workbench":
		return true
	var chain := _branch(room_id)
	var index := chain.find(room_id)
	return section == Rooms.sections(room_id).size()-1 and index >= 0 and index + 1 < chain.size() and reverse_origin == chain[index+1]

func _solved_workbench_flags(exit: Dictionary = {}) -> Dictionary:
	var state: Dictionary = checkpoints.get(_checkpoint_key(),{}).get("flags",{}).duplicate(true)
	if completed_sections.get(section_id(),false):
		for flag in current_level.get("goal_flags",[]):
			state[flag] = true
		for flag in exit.get("requires",[]):
			state[flag] = true
		for flag in exit.get("requires_not",[]):
			state.erase(flag)
	return state

func _workbench_exit_checkpoint() -> Dictionary:
	if section_id() == "S10":
		return {"id":"stairs","mode":"2D","pos":[2960,600],"gravity":1.0,"flags":_solved_workbench_flags()}
	if section_id() == "D09":
		return {"id":"archive_door","mode":"3D","pos":[17.0,5.62,5.6],"gravity":-1.0,"flags":_solved_workbench_flags()}
	for view in current_level.maps:
		for object in current_level.maps[view].get("objects",[]):
			if object.kind == "exit":
				return {"id":"previous_exit","mode":view,"pos":object.pos.duplicate(),"gravity":float(object.get("gravity",current_level.maps[view].get("gravity",1))),"flags":_solved_workbench_flags(object)}
	return {}

func _cabinet_checkpoint() -> Dictionary:
	if room_id == "H0":
		return {"id":"cabinet","mode":"2D","pos":CABINET_HUB_POSITION.duplicate(),"gravity":1.0,"flags":{}}
	return {"id":"cabinet","mode":"3D","pos":CABINET_BACK_POSITION.duplicate(),"gravity":1.0,"flags":{"M3":true,"d3_cabinet":true}}

func _is_s1_roof_arrival(source: String) -> bool:
	return room_id == "S1" and section == 0 and source == "H0" and visited_rooms.has("H0") and _has_seal("gravity")


func _room_checkpoint() -> Dictionary:
	if room_id == "EP":
		return {"id":"epilogue","mode":"epilogue","pos":current_level.epilogue.spawn.duplicate(),"gravity":1,"flags":{}}
	if shortcut_landing == "D3":
		return _cabinet_checkpoint()
	if shortcut_landing == "S3":
		var pos := SOUL_HATCH_HUB_POSITION if room_id == "H0" else SOUL_HATCH_OFFICE_POSITION
		var solved := {} if room_id == "H0" else {"R4":true,"power4":true}
		return {"id":"soul_hatch","mode":"2D","pos":pos.duplicate(),"gravity":1.0,"flags":solved}
	if shortcut_landing == "K2":
		return {"id":"pot_hatch","mode":"2D","pos":[760,159],"gravity":-1.0,"flags":_solved_workbench_flags()}
	if shortcut_landing == "K4":
		return {"id":"wind_cover","mode":"2D","pos":[680,159],"gravity":-1.0,"flags":{}}
	if _returning_to_completed_workbench():
		var exit := _workbench_exit_checkpoint()
		if not exit.is_empty():
			return exit
	var start: Dictionary = current_level.maps["2D"]
	var state := {"id":"entry","mode":"2D","pos":start.spawn.duplicate(),"gravity":float(start.get("gravity",1)),"flags":{}}
	if room_id == "H0" and not reverse_origin.is_empty():
		var arrivals := {"G1":[101,600], "G5":[438,159], "S1":[1772,159], "K1":[1125,159], "K5":[970,600], "R2":[800,600], "FIN":[930,600]}
		state.pos = arrivals.get(reverse_origin, state.pos)
		if reverse_origin in ["G5","S1","K1"]:
			state.gravity = -1.0
	elif room_id == "G5" and section == 1 and reverse_origin == "H0" and unlocked_shortcuts.has("G5"):
		state.pos = [2546,159]
		state.gravity = -1.0
		state.flags = _solved_workbench_flags({"requires_not":["route10"]})
	elif room_id == "S1" and section == 0 and reverse_origin == "H0":
		state.pos = [103,159]
		state.gravity = -1.0
	elif room_id == "R2" and reverse_origin == "K1":
		state.pos = [1100,159]
		state.gravity = -1.0
	return state

func _load_world(new_mode: String, spawn: Array, gravity: float) -> void:
	_remove_world()
	mode = "2D" if new_mode == "epilogue" else new_mode
	epilogue_active = room_id == "EP"
	var source: Dictionary = current_level.epilogue if new_mode == "epilogue" else current_level.maps.get(mode, {})
	world = CampaignWorld2D.new() if mode == "2D" else CampaignWorld3D.new()
	world.game = self
	world.layout = source.duplicate(true)
	world.layout.spawn = spawn.duplicate()
	world.layout.gravity = gravity
	world.mode_name = mode
	world.process_mode = PROCESS_MODE_PAUSABLE
	_prepare_routes(world.layout)
	add_child(world)
	if mode == "2D":
		_add_targets()
	elif section_id() == "D02" and not broken_targets.has("d2_guardian"):
		_add_archive_guard()
	transitioning = false
	get_tree().paused = false

func _remove_world() -> void:
	if is_instance_valid(world):
		remove_child(world)
		world.queue_free()
		world = null

func _enter_sky(origin: String) -> void:
	_remove_world()
	mode = "2D"
	var script: GDScript = load("res://integration/sky_route.gd")
	if script == null:
		notice("风道暂时无法接通。")
		transitioning = false
		return
	world = script.new()
	world.configure(room_id, origin, feathers.keys(), abilities, attack_tier, _has_seal("flight"), options, bench, unlocked_shortcuts, broken_targets)
	world.shared_hud = true
	world.hud_notice.connect(station_ui.set_sky_notice)
	world.room_requested.connect(_sky_transition)
	world.feather_collected.connect(_feather_collected)
	world.flight_awarded.connect(_award_flight)
	world.shortcut_unlocked.connect(_unlock_shortcut)
	world.guard_broken.connect(_target_broken)
	world.sound_requested.connect(play_cue)
	world.station_unlocked.connect(_unlock_station)
	world.tram_requested.connect(station_ui.show_tram)
	world.bench_requested.connect(_save_sky_checkpoint)
	world.process_mode = PROCESS_MODE_PAUSABLE
	add_child(world)
	transitioning = false
	get_tree().paused = false

func _sky_transition(destination: String) -> void:
	if Rooms.SHORTCUTS.get(room_id, "") == destination and can_travel(room_id, destination, room_id):
		_go(destination)
	elif can_travel(room_id, destination):
		_go(destination)

func _feather_collected(id: String) -> void:
	if id != room_id or not Rooms.is_sky(id):
		return
	feathers[id] = true
	play_cue("feather")
	_save()
	station_ui.update_hud()

func _award_flight() -> void:
	if room_id != "K5" or feathers.size() != 5 or not _zone_open("K5"):
		return
	if not seals.get("flight",false):
		play_cue("seal")
	abilities.flight = true
	seals.flight = true
	unlocked_trams.K5 = true
	_save()
	station_ui.update_hud()

func _unlock_shortcut(id: String) -> void:
	if room_id != id or not Rooms.SHORTCUTS.has(id) or unlocked_shortcuts.has(id):
		return
	if Rooms.is_sky(id) and not feathers.has(id):
		return
	unlocked_shortcuts[id] = true
	play_cue("door")
	_save()

func _unlock_station(id: String) -> void:
	if room_id == id and id in Rooms.TRAMS and (id != "K5" or _has_seal("flight")):
		unlocked_trams[id] = true
		_save()

func _save_sky_checkpoint(id: String) -> void:
	if id == room_id and id in Rooms.BENCHES:
		bench = id
		_save()

func checkpoint_reached(obj: Dictionary, checkpoint_mode: String) -> void:
	var rest_point := str(obj.id) == "bench"
	var same_point: bool = checkpoint_state.get("id", "") == obj.id and checkpoint_state.get("mode", "") == checkpoint_mode
	if same_point and (not rest_point or (bench == room_id and checkpoint_state.get("flags", {}) == flags)):
		return
	if rest_point:
		bench = room_id
	checkpoint_state = {"id":obj.id,"mode":checkpoint_mode,"pos":obj.pos.duplicate(),"gravity":float(obj.get("gravity",1)),"flags":flags.duplicate(true)}
	checkpoints[_checkpoint_key()] = checkpoint_state.duplicate(true)
	shortcut_landing = ""
	_save()

func _restore_checkpoint(reason: String = "回到安全工位。") -> void:
	flags = checkpoint_state.flags.duplicate(true)
	_load_world(checkpoint_state.mode, checkpoint_state.pos, float(checkpoint_state.gravity))
	last_notice = reason
	station_ui.set_notice(reason,DispatchSkin.WARNING,4.0,false)
	play_cue("respawn")

func complete_level() -> void:
	pass

func recall_ready() -> bool:
	return room_id == "FIN" and seal_count() == Rooms.SEALS.size() and flags_satisfied(["final_g","final_s","final_d","final_flight"]) and broken_targets.has("fin_crystal") and broken_targets.has("fin_bug")

func finish_recall() -> void:
	if not recall_ready():
		play_cue("locked")
		if not flags_satisfied(["final_g","final_s","final_d"]):
			notice("总机还在等三路交接。")
		elif not broken_targets.has("fin_crystal") or not broken_targets.has("fin_bug"):
			notice("先清除总机前的红晶和故障虫。")
		else:
			notice("上方风道尚未接通。")
		return
	if not recall_done:
		play_cue("finale")
	recall_done = true
	_save()
	station_ui.show_recall()

func finish_campaign() -> void:
	if room_id != "EP" or not recall_done:
		return
	if campaign_complete:
		station_ui.show_ending()
	else:
		station_ui.show_name_entry()

func sign_roster(value: String) -> void:
	if room_id != "EP" or not recall_done or campaign_complete:
		return
	player_name = value.strip_edges().substr(0,24)
	default_signature = player_name.is_empty()
	if default_signature:
		player_name = "备用键帽"
	play_cue("seal")
	campaign_complete = true
	_save()
	station_ui.show_ending()

func signature_name() -> String:
	return Loc.pick("备用键帽","Spare Keycap") if default_signature else player_name

func remember_comic() -> void:
	if comic_seen:
		return
	comic_seen = true
	sync_audio()
	_save()
	if room_id == "H0":
		notice(Lines.raw("H0-01"))

func _hub_level() -> Dictionary:
	var hub := Rooms.hall("H0")
	hub.id = "P00"
	var layout: Dictionary = hub.maps["2D"]
	var prologue: Dictionary = indexed_levels.P00.maps["2D"]
	layout.objects = prologue.objects.filter(func(obj): return obj.id == "night_door")
	layout.objects[0] = layout.objects[0].duplicate(true)
	layout.objects[0].pos = [276,600]
	layout.objects[0].label = "E · 接下夜班工单"
	layout.objects[0].text = "西侧闸门已通电。"
	layout.spawn = [190,600]
	layout.doors.append({"rect":[1265,140,37,480],"requires":["power_east"],"id":"east_supply"})
	layout.hazards.append({"rect":[1340,606,360,14]})
	layout.doors.append({"rect":[470,140,12,66],"requires":["top_street_open"],"id":"top_street_grille"})
	# The sealed panel sits above the lobby's through lane.
	layout.doors.append({"rect":[615,493,86,81],"requires":["d3_cabinet"],"id":"sealed_cabinet"})
	layout.doors.append({"rect":[724,509,72,65],"requires":["soul_hatch_open"],"id":"soul_hatch"})
	layout.doors.append({"rect":[646,179,68,53],"requires":["wind_cover_open"],"id":"wind_hatch"})
	layout.platforms.append({"rect":[1040,255,190,20]})
	layout.platforms.append({"rect":[1220,140,20,135]})
	layout.objects.append_array([
		Rooms.fixture("west","E · 前往倒班车间",[74,600],"travel","G1"),
		Rooms.bench_checkpoint([465,600]),
		Rooms.fixture("h0_post","E · 黄铜邮车",[558,600],"tram","H0"),
		Rooms.fixture("cabinet","E · 从收件柜去档案馆" if unlocked_shortcuts.has("D3") else "E · 封条收件柜",CABINET_HUB_POSITION,"shortcut","D3",1),
		Rooms.fixture("soul_return","E · 东下魂锁闸",SOUL_HATCH_HUB_POSITION,"shortcut","S3",1),
		Rooms.fixture("final_lift","E · 五印主电梯",[905,600],"travel","FIN"),
		Rooms.fixture("top_run","E · 顶街铜闸 · 往高炉王座" if unlocked_shortcuts.has("G5") else "E · 查看顶街铜闸",[412,160],"shortcut","G5",-1),
		Rooms.fixture("wind_cover","E · 回站风闸 · 往风车塔" if unlocked_shortcuts.has("K4") else "E · 查看顶盖风闸",[680,160],"shortcut","K4",-1),
		Rooms.fixture("north","E · 北门 登云口",[1125,160],"travel","K1",-1),
		Rooms.fixture("east_switch","E · 东门供电铭牌",[1204,600],"east_notice"),
		Rooms.fixture("east_roof","E · 东门 身外办公室",[1744,160],"travel","S1",-1),
	])
	if _has_seal("flight"):
		layout.objects.append(Rooms.fixture("cloud_arrival","E · 云端落井",[980,600],"cloud_arrival"))
	return hub

func _prepare_routes(layout: Dictionary) -> void:
	if room_id == "H0":
		flags.night_door = completed_sections.get("P00",false)
		flags.power_east = _has_seal("gravity")
		flags.top_street_open = unlocked_shortcuts.has("G5")
		flags.d3_cabinet = unlocked_shortcuts.has("D3")
		flags.soul_hatch_open = unlocked_shortcuts.has("S3")
		flags.wind_cover_open = unlocked_shortcuts.has("K4")
		return
	if room_id == "EP":
		return
	var objects: Array = layout.objects
	if room_id == "FIN":
		if mode == "2D":
			var wind_switch := Rooms.fixture("final_flight","E · 乘风接通风道",[2690,185],"final_wind","",1)
			wind_switch.requires = ["final_g","final_s","final_d"]
			objects.append(wind_switch)
		return
	var key := section_id()
	if key == "D03":
		flags.d3_cabinet = unlocked_shortcuts.has("D3")
		if flags.d3_cabinet:
			flags.M3 = true
	var sublevels: Array = Rooms.sections(room_id)
	var chain := _branch(room_id)
	var index: int = chain.find(room_id)
	if mode == "2D" and index > 0:
		var previous: String = chain[index-1]
		var return_pos := [maxf(44.0,float(current_level.maps["2D"].spawn[0])-53.0), float(current_level.maps["2D"].spawn[1])]
		if room_id == "S1" and section == 0:
			objects.append(Rooms.fixture("reverse","E · 屋顶检修道 · 回空格站",[50,159],"reverse","H0",-1))
		else:
			objects.append(Rooms.fixture("reverse","E · 返回" + (Rooms.ROOMS[previous][0] if section == 0 else "前一工位"),return_pos,"reverse",previous))
	if key == "R0":
		var legacy_desk := Rooms.fixture("trial_receipt","E · 导入已复制的旧战绩",[762,600],"receipt")
		if OS.has_feature("web") or desktop_trial_attempt.is_empty():
			legacy_desk.kind = "decoration"
			legacy_desk.text = ""
		objects.append_array([
			Rooms.bench_checkpoint([375,600]),
			Rooms.fixture("r0_tram","E · 黄铜邮车",[506,600],"tram","R0"),
			Rooms.fixture("trial_chair","E · 试炼接入椅",[640,600],"trial"),
			legacy_desk,
			Rooms.fixture("r0_egress","E · 铜轨试刀廊",[1115,600],"travel","R1"),
		])
		return
	if key == "R1":
		objects.append(Rooms.fixture("r1_egress","E · 高压破障井",[1410,600],"travel","R2"))
		return
	if key == "R2":
		objects.append(Rooms.fixture("r2_egress","E · 登云口",[1100,160],"travel","K1",-1))
		objects.append(Rooms.fixture("r2_return","E · 井下归站",[1120,600],"well_return","H0"))
		layout.platforms.append({"rect":[870,255,410,22]})
		return
	for object in objects:
		if key == "D03" and object.id == "M3":
			object.text = "廊桥供电已接通。"
			object.label = "E · 接通廊桥"
		if object.kind != "exit" or object.has("route"):
			continue
		if key == "D03":
			object.requires.append("d3_cabinet")
		object.route = "section"
		object.destination = ""
		object.label = "E · 通过工位"
		object.text = object.label
		if section == sublevels.size()-1 and room_id in Rooms.CHAPTER_SEALS:
			object.label = "E · 交接王印"
	if mode == "2D":
		if room_id in Rooms.BENCHES and section == sublevels.size()-1:
			var start: Array = current_level.maps["2D"].spawn
			var rest_gravity := float(current_level.maps["2D"].get("gravity", 1.0))
			objects.append(Rooms.bench_checkpoint([float(start[0])+94.0,float(start[1])], rest_gravity))
			objects.append(Rooms.fixture(room_id+"_tram","E · 黄铜邮车",[float(start[0])+205.0,float(start[1])],"tram",room_id))
		if key == "G10":
			objects.append(Rooms.fixture("g5_shortcut","E · 顶街铜闸 · 回空格站" if unlocked_shortcuts.has("G5") else "E · 顶街铜闸 · 拉开内闸",[2570,160],"unlock","G5",-1))
			flags.top_street_open = unlocked_shortcuts.has("G5")
			layout.doors.append({"rect":[2630,140,12,66],"requires":["top_street_open"],"id":"top_street_grille"})
		if key == "S04":
			flags.soul_hatch_open = unlocked_shortcuts.has("S3")
			if flags.soul_hatch_open:
				flags.power4 = true
				flags.R4 = true
			objects.append(Rooms.fixture("s3_shortcut","E · 东下魂锁闸",SOUL_HATCH_OFFICE_POSITION,"unlock","S3",1))
			layout.doors.append({"rect":[1214,509,66,65],"requires":["soul_hatch_open"],"id":"soul_hatch"})
		if key == "S10":
			objects.append(Rooms.fixture("s5_door","E · 下行档案馆",[2960,600],"travel","D1"))
		if key == "S03":
			objects.append(Rooms.fixture("s2_cover","E · 盆底风闸 · 往藤桥" if unlocked_shortcuts.has("K2") else "E · 查看扣紧的风闸",[760,160],"shortcut","K2",-1))
			flags.pot_cover_open = unlocked_shortcuts.has("K2")
			layout.doors.append({"rect":[726,179,68,53],"requires":["pot_cover_open"],"id":"wind_hatch"})
			objects.append(Rooms.fixture("s2_keepsake","E · 替身王的眼罩",[1080,430],"keepsake","S2",-1))
			layout.platforms.append({"rect":[945,389,164,22]})
		if key == "G07":
			objects.append({"id":"tea_window","kind":"soul","pos":[1563,207],"flag":"tea_window","requires":["freight7"],"text":"紫窗后的活板闸已打开。"})
			objects.append(Rooms.fixture("tea_tin","E · 倒班王的茶叶罐",[1700,160],"keepsake","G3",-1))
			layout.glass.append({"rect":[1520,140,18,107]})
			layout.platforms.append({"rect":[1600,245,160,18]})
			layout.doors.append({"rect":[1538,245,62,18],"requires":["tea_window"],"id":"tea_return_hatch"})
	elif key == "D03":
		var label := CABINET_BACK_OPEN_LABEL if flags.d3_cabinet else "E · 读背面便条，拉开内闸"
		var latch := Rooms.fixture("cabinet_back",label,CABINET_BACK_POSITION,"unlock","D3",1)
		latch.radius = 0.88
		objects.append(latch)
		layout.doors.append({"box":[10.55,0.82,6.62,1.44,1.64,0.24],"requires":["d3_cabinet"],"id":"sealed_cabinet"})
	elif key == "D09":
		var door := Rooms.fixture("d5_dark_door","E · 折页背面暗门",[17.0,5.62,5.6],"archive_door","R0",-1)
		door.radius = 0.90
		objects.append(door)
	elif key == "D02":
		objects.append(Rooms.fixture("d2_keepsake","E · 折页王的金书签",[13.25,0.38,-4.25],"keepsake","D2"))
		objects.append(Rooms.fixture("d2_reverse","E · 返回锚点前厅",[1.5,0.38,-3.5],"reverse","D1"))
	# Keep the permit and its exact story line on the existing in-world markers.
	for object in objects:
		if object.kind == "permit":
			var id := str(object.ability)
			object.text = Lines.raw({"gravity":"G1-01","spirit":"S1-02","dimension":"D1-01"}.get(id,""))

func fixture_ready(object: Dictionary) -> bool:
	var destination := str(object.get("destination",""))
	match str(object.get("route","")):
		"shortcut": return unlocked_shortcuts.has(destination)
		"unlock":
			match destination:
				"G5": return _has_seal("gravity")
				"S3": return can_use("spirit") and (flags.get("R4",false) or completed_sections.get("S04",false))
				"D3": return mode == "3D" and can_use("dimension")
		"travel":
			if room_id == "H0" and destination == "S1":
				return _has_seal("gravity")
			return can_travel(room_id,destination)
		"archive_door": return _has_seal("dimension") or flags_satisfied(["H9","L9"])
		"final_wind": return flags_satisfied(["final_g","final_s","final_d"]) and broken_targets.has("fin_crystal") and broken_targets.has("fin_bug")
		"trial": return _zone_open("R0")
		"receipt": return not OS.has_feature("web") and not desktop_trial_attempt.is_empty()
		"keepsake": return attack_tier > 0
	return true

func interact_route(object: Dictionary) -> void:
	if transitioning or not active:
		return
	if room_id == "H0" and not _has_seal("gravity") and _inspect_unpowered_fixture(object):
		return
	var target := str(object.destination)
	match str(object.route):
		"section":
			_complete_section()
		"reverse":
			if section > 0:
				_go(room_id, section-1, true, false, true)
			else:
				_return_to(target)
		"travel":
			if can_travel(room_id, target):
				_go(target)
			else:
				_route_denied(target)
		"archive_door":
			if room_id != "D5" or section_id() != "D09" or mode != "3D" or not can_use("dimension"):
				return
			if not world.player.is_on_floor():
				var copy := "在暗门旁站稳，再按 E。"
				notice(copy, Loc.pick(copy, "Land by the archive door, then press E."))
				return
			if not _has_seal("dimension"):
				if flags_satisfied(["H9","L9"]):
					_complete_section()
				else:
					notice("暗门仍在等上下两路的签章。")
			elif can_travel(room_id,target):
				_go(target)
		"final_wind":
			if flags.get("final_flight",false):
				return
			if not fixture_ready(object):
				notice("先清除风道前的红晶和故障虫。")
			elif can_use("flight") and world.player.can_open_wind_relay():
				activate_flag("final_flight")
				notice("飞行风道已接通。")
			else:
				notice("保持正向重力，按 W 或 ↑ 飞到开关旁，再按 E。")
		"east_notice":
			notice("东区已通电。按 G 翻上天花板，越过连续的断路红带。" if _has_seal("gravity") else Lines.raw("H0-02"))
		"cloud_arrival":
			notice("云端归航口 · 五印主电梯在西侧。高空邮车可再返回云端王座。")
		"well_return":
			if broken_targets.has("r2_north"):
				_go("H0")
			else:
				notice("先清理井顶的高压红晶。")
		"unlock":
			_use_shortcut_latch(target)
		"shortcut":
			if can_travel(room_id, target, target):
				_go(target, 1 if room_id == "H0" and target == "G5" else 0)
			elif target == "D3":
				notice("封条下露出半张班表。柜门从正面推不开，铰链在另一侧。")
			elif target == "S3":
				notice("紫玻璃里的魂锁还没通电。闸只能从身外办公室那边打开。")
			elif target in ["K2","K4"]:
				notice("盖板上有风。插销扣在另一侧。")
			else:
				notice("顶街的铜闸，这一侧没有把手。" if target == "G5" else "闸杆在通道的另一侧。")
		"tram":
			_unlock_station(target)
			station_ui.show_tram()
		"trial":
			trial.start()
		"receipt":
			if fixture_ready(object) and trial.import_legacy_result():
				object.kind = "decoration"
				object.text = ""
		"keepsake":
			_collect_keepsake(target)

func _inspect_unpowered_fixture(object: Dictionary) -> bool:
	if fixture_ready(object) and object.id != "east_switch":
		return false
	var descriptions := {
		"west":"西侧闸门还没通电。",
		"cabinet":"柜门封着。这一侧没有锁孔。",
		"final_lift":"电梯停着。门楣上的五个槽都空着。",
		"east_switch":"检修牌上写着：东侧线路未通电。",
		"soul_return":"闸门上的指示灯没有亮。",
		"wind_cover":"盖板扣紧了。",
		"top_run":"铜闸在这一侧没有把手。",
		"north":"北侧通道被封住了。",
		"east_roof":"东侧闸门还没通电。",
	}
	var copy := str(descriptions.get(str(object.id),""))
	if copy.is_empty():
		return false
	if not fixture_ready(object):
		play_cue("locked")
	notice(copy)
	return true

func _complete_section() -> void:
	var key := section_id()
	completed_sections[key] = true
	var sublevels: Array = Rooms.sections(room_id)
	if section + 1 < sublevels.size():
		_go(room_id, section+1)
		return
	var signature: String = Rooms.CHAPTER_SEALS.get(room_id,"")
	if not signature.is_empty():
		if not seals.get(signature,false):
			play_cue("seal")
		seals[signature] = true
		notice(Lines.raw({"G5":"G5-01","S5":"S5-01","D5":"D5-01"}[room_id]))
		_save()
		return
	var chain := _branch(room_id)
	var index: int = chain.find(room_id)
	if index >= 0 and index+1 < chain.size() and can_travel(room_id, chain[index+1]):
		_go(chain[index+1])

func _use_shortcut_latch(inner: String) -> void:
	if inner != room_id:
		return
	match inner:
		"G5":
			if not _has_seal("gravity"):
				notice("签完重力王印，顶街才能接上。")
				return
		"S3":
			if not can_use("spirit") or section_id() != "S04" or mode != "2D" or not world.player.is_on_floor():
				return
			if not flags.get("R4",false) and not completed_sections.get("S04",false):
				notice("先出窍接通紫玻璃里的魂锁。")
				return
		"D3":
			if mode != "3D" or section_id() != "D03" or not can_use("dimension") or not world.player.is_on_floor():
				return
			if not unlocked_shortcuts.has("D3"):
				activate_flag("d3_cabinet")
				activate_flag("M3")
				shortcut_landing = "D3"
				checkpoint_state = _cabinet_checkpoint()
				for object in world.layout.objects:
					if object.id == "cabinet_back":
						object.text = CABINET_BACK_OPEN_LABEL
						break
				_unlock_shortcut(inner)
				notice(Lines.raw("D3-01") + "\n" + Lines.raw("D3-02"))
				return
	if not unlocked_shortcuts.has(inner):
		_unlock_shortcut(inner)
	var outer: String = Rooms.SHORTCUTS[inner]
	if can_travel(room_id, outer, inner):
		_go(outer)

func work_order() -> String:
	return Loc.t(_raw_work_order())

func _raw_work_order() -> String:
	match room_id:
		"H0":
			if not completed_sections.get("P00",false):
				return "到拉闸工位接下夜班工单。"
			if not _has_seal("gravity"):
				return "西闸已通电，从西侧去倒班车间。"
			if _has_seal("flight"):
				return "五印已齐。到大厅中央的五印电梯交班。"
			return "打开地图查看接通的通道。靠近门锁可以查看联锁条件。"
		"R0":
			if attack_tier == 0:
				return "坐上接入椅。通过试炼后自动发放王印。"
			return "用斩击清开右侧红晶，再进入试刀廊。"
		"R1":
			if _trial_corridor_cleared():
				return "试刀廊已清理，从右端进入高压破障井。"
			return "斩开红晶，清掉试刀廊的四只故障虫。"
		"R2":
			if broken_targets.has("r2_north"):
				return "风道已接通，从右上方登云口离开。"
			return "翻转重力上顶轨，斩开挡住登云口的高压红晶。"
	return ""

func _route_denied(destination: String) -> void:
	play_cue("locked")
	match destination:
		"S1": notice(Lines.raw("H0-02"))
		"R1": notice("脆性红晶障壁 · 取得攻击能力后，用 Shift、左键或 J 劈开。")
		"R2": notice("先劈碎红晶，再清掉试刀廊的四只故障虫。")
		"K1":
			if attack_tier == 0:
				notice(Lines.raw("H0-03"))
			elif not broken_targets.has("h0_north" if room_id == "H0" else "r2_north"):
				notice("斩开高压红晶，才能通过登云口。")
			else:
				notice("北门风道的另一端还没接通。先打通试刀廊和高压破障井。")
		"FIN":
			var count := seal_count()
			notice("五印主电梯 · 已点亮 %d / 5。" % count,"Five-seal lift · %d / 5 lit." % count)
		"D1": notice("档案楼梯需要灵魂王印供电。")
		"R0": notice("需维度王印，从立体折页的背面打开暗门。")
		_: notice("先完成本区的交接工单。")

func activate_tram(destination: String) -> void:
	if room_id not in Rooms.TRAMS or not unlocked_trams.get(room_id,false) or not unlocked_trams.get(destination,false) or not visited_rooms.has(destination) or not _zone_open(destination):
		return
	station_ui.show_game()
	_go(destination, maxi(0, Rooms.sections(destination).size()-1), true, true)

func _collect_keepsake(id: String) -> void:
	if keepsakes.has(id):
		notice("纪念件已收进邮差包。")
		return
	var allowed: bool = attack_tier > 0 and (broken_targets.has("s2_cache") if id == "S2" else (flags.get("tea_window",false) and broken_targets.has("g3_cache") if id == "G3" else broken_targets.has("d2_guardian")))
	if not allowed:
		notice("先接通密室机关，清除看守。")
		return
	keepsakes[id] = true
	_save()
	notice(Lines.raw("KEEPSAKE-" + id))

func _add_targets() -> void:
	var key := section_id()
	match key:
		"P00":
			_target("h0_bug", "patrol", Vector2(1035,599), Vector2(42,34), 29)
			_target("h0_north", "high_pressure", Vector2(1055,196), Vector2(36,110))
		"G04":
			_target("g2_bug", "patrol", Vector2(935,598), Vector2(42,36), 95)
		"G07":
			_target("g3_cache", "patrol", Vector2(1652,159), Vector2(40,30), 28, -1.0)
		"S03":
			_target("s2_bug", "patrol", Vector2(980,598), Vector2(44,36), 100)
			_target("s2_cache", "crystal", Vector2(970,437), Vector2(42,86))
		"R0":
			_target("r0_crystal", "crystal", Vector2(1000,380), Vector2(50,480))
		"R1":
			_target("r1_crystal", "crystal", Vector2(252,380), Vector2(48,480))
			for index in range(4):
				_target("r1_bug_%d" % (index+1), "patrol", Vector2(390+index*240,599), Vector2(44,36), 58)
		"R2":
			_target("r2_north", "high_pressure", Vector2(890,196), Vector2(48,110))
		"D10":
			if room_id == "FIN":
				_target("fin_crystal", "high_pressure", Vector2(2488,380), Vector2(44,480))
				_target("fin_bug", "patrol", Vector2(2585,599), Vector2(42,34), 32)

func _target(id: String, kind: String, point: Vector2, target_size: Vector2, travel := 0.0, gravity := 1.0) -> void:
	if broken_targets.has(id):
		return
	var script: GDScript = load("res://integration/combat_target.gd")
	if script == null:
		return
	var target: Node2D = script.new()
	target.configure(id, kind, target_size, travel)
	target.position = point
	target.gravity_sign = gravity
	target.destroyed.connect(_target_broken)
	target.player_hit.connect(_target_contact)
	world.add_child(target)

func _add_archive_guard() -> void:
	var target: Node3D = preload("res://integration/combat_target_3d.gd").new()
	target.configure("d2_guardian",0.38)
	target.position = Vector3(12.6,0.34,-3.55)
	target.destroyed.connect(_target_broken)
	target.player_hit.connect(_target_contact)
	world.add_child(target)

func _target_broken(id: String) -> void:
	broken_targets[id] = true
	if id == "h0_bug":
		notice(Lines.raw("H0-04"))
	_save()

func _target_contact(_actor: Node) -> void:
	if transitioning or not is_instance_valid(world):
		return
	var current := world
	await get_tree().create_timer(0.36,false).timeout
	if world == current and not transitioning:
		request_respawn("故障虫撞断了接线。返回安全工位。")

func _save(_seed_backup: bool = false) -> bool:
	var packet := {
		"version":1, "room":room_id, "section":section, "comic_seen":comic_seen,
		"unlocked_abilities":abilities, "shift_seals":seals, "attack_tier":attack_tier,
		"visited_rooms":visited_rooms, "unlocked_shortcuts":unlocked_shortcuts, "unlocked_trams":unlocked_trams,
		"completed_sections":completed_sections, "broken_targets":broken_targets, "feathers":feathers, "keepsakes":keepsakes,
		"bench":bench, "checkpoints":checkpoints, "options":options, "recall_done":recall_done,
		"campaign_complete":campaign_complete, "postgame_exploration":postgame_exploration,
		"player_name":player_name, "default_signature":default_signature, "shortcut_landing":shortcut_landing,
		"s1_roof_arrival":_is_s1_roof_arrival(reverse_origin),
		"desktop_trial_attempt":desktop_trial_attempt, "language_preferences":Loc.snapshot()
	}
	var file := FileAccess.open(save_path + ".tmp", FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(packet))
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		return false
	if FileAccess.file_exists(save_path):
		var prior: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
		if prior is Dictionary and prior.get("version",0) == 1:
			DirAccess.copy_absolute(save_path,save_path+".bak")
	var success := DirAccess.rename_absolute(save_path+".tmp",save_path) == OK
	save_found = success or save_found
	return success

func _load_save() -> void:
	for path in [save_path,save_path+".bak"]:
		if not FileAccess.file_exists(path):
			continue
		var packet: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not packet is Dictionary or packet.get("version",0) != 1:
			continue
		for key in ["unlocked_abilities","shift_seals","visited_rooms","unlocked_shortcuts","unlocked_trams","completed_sections","broken_targets","feathers","checkpoints","options","keepsakes"]:
			if not packet.get(key) is Dictionary:
				packet = null
				break
		if packet == null:
			continue
		_restore_progress(packet)
		save_found = true
		return

func _restore_progress(packet: Dictionary) -> void:
	options.muted = packet.options.get("muted",false) == true
	options.reduced_motion = packet.options.get("reduced_motion",false) == true
	options.unlimited_spirit = packet.options.get("unlimited_spirit",false) == true
	options.music_volume = Soundtrack.volume_option(packet.options.get("music_volume"),Soundtrack.DEFAULT_MUSIC)
	options.effects_volume = Soundtrack.volume_option(packet.options.get("effects_volume"),Soundtrack.DEFAULT_EFFECTS)
	completed_sections = packet.completed_sections.duplicate(true)
	visited_rooms = packet.visited_rooms.duplicate(true)
	var tail_sections := ["G10","S10","D09"]
	for index in range(3):
		var id: String = Rooms.SEALS[index]
		if index > 0 and not _has_seal(Rooms.SEALS[index-1]):
			break
		if packet.unlocked_abilities.get(id, false) == true:
			abilities[id] = true
		if packet.shift_seals.get(id,false) == true and completed_sections.get(tail_sections[index],false) == true and can_use(id):
			seals[id] = true
	if _has_seal("dimension") and packet.shift_seals.get("overload",false) == true and visited_rooms.has("R0") and _finite_number(packet.get("attack_tier")):
		var tier := int(packet.attack_tier)
		if tier in [1,2,3] and tier == float(packet.attack_tier):
			attack_tier = tier
			seals.overload = true
			abilities.overload = true
	if _has_seal("overload"):
		for id in ["K1","K2","K3","K4","K5"]:
			if packet.feathers.get(id,false) != true or not visited_rooms.has(id):
				break
			feathers[id] = true
		if feathers.size() == 5 and packet.shift_seals.get("flight",false) == true:
			seals.flight = true
			abilities.flight = true
	recall_done = packet.get("recall_done",false) == true and seal_count() == 5
	campaign_complete = packet.get("campaign_complete",false) == true and recall_done
	postgame_exploration = campaign_complete and packet.get("postgame_exploration",false) == true
	player_name = str(packet.get("player_name","")).strip_edges().substr(0,24)
	default_signature = packet.get("default_signature", player_name == "备用键帽") == true
	visited_rooms = _valid_markers(visited_rooms, Rooms.ROOMS.keys())
	unlocked_shortcuts = _valid_markers(packet.unlocked_shortcuts, Rooms.SHORTCUTS.keys())
	if not can_use("dimension"):
		unlocked_shortcuts.erase("D3")
	if not can_use("spirit"):
		unlocked_shortcuts.erase("S3")
	unlocked_trams = _valid_markers(packet.unlocked_trams, Rooms.TRAMS)
	keepsakes = _valid_markers(packet.keepsakes, ["G3","S2","D2"])
	broken_targets = packet.broken_targets.duplicate(true) if attack_tier > 0 else {}
	bench = str(packet.get("bench","H0"))
	if bench not in Rooms.BENCHES or not _zone_open(bench):
		bench = "H0"
	room_id = str(packet.get("room","H0"))
	if not visited_rooms.has(room_id) or not _zone_open(room_id):
		room_id = "H0"
	section = int(packet.section) if _finite_number(packet.get("section")) else 0
	reverse_origin = "H0" if packet.get("s1_roof_arrival",false) == true and _is_s1_roof_arrival("H0") else ""
	var saved_link := str(packet.get("shortcut_landing","D3" if packet.get("cabinet_landing",false) == true else ""))
	shortcut_landing = ""
	if Rooms.SHORTCUTS.has(saved_link):
		var outer: String = Rooms.SHORTCUTS[saved_link]
		if room_id == saved_link or room_id == outer:
			shortcut_landing = _linked_shortcut(outer if room_id == saved_link else saved_link)
	var saved_attempt := str(packet.get("desktop_trial_attempt",""))
	desktop_trial_attempt = saved_attempt if _zone_open("R0") and saved_attempt.length() == 32 and saved_attempt.is_valid_hex_number() else ""
	comic_seen = packet.get("comic_seen",false) == true
	for key in packet.checkpoints:
		var parts: PackedStringArray = str(key).split(":")
		if parts.size() != 2 or not visited_rooms.has(parts[0]) or not _zone_open(parts[0]) or not parts[1] in Rooms.sections(parts[0]):
			continue
		var cp: Variant = packet.checkpoints[key]
		if _checkpoint_valid(parts[0],parts[1],cp):
			checkpoints[key] = cp.duplicate(true)

func _valid_markers(values: Dictionary, ids: Array) -> Dictionary:
	var accepted := {}
	for id in ids:
		if values.get(id,false) == true and _zone_open(id) and visited_rooms.get(id,false) == true:
			accepted[id] = true
	return accepted

func _checkpoint_valid(id: String, level_key: String, cp: Variant) -> bool:
	if not cp is Dictionary or not cp.get("flags") is Dictionary or not cp.get("pos") is Array or not cp.get("id") is String or not _finite_number(cp.get("gravity")):
		return false
	var level: Dictionary = indexed_levels.get(level_key, {})
	if id in ["H0","R0","R1","R2"]:
		level = Rooms.hall(id)
	var map: Dictionary = level.get("epilogue",{}) if cp.get("mode") == "epilogue" and id == "EP" else level.get("maps",{}).get(cp.get("mode",""),{})
	var bounds: Array = map.get("bounds",[])
	var axes := 3 if cp.get("mode") == "3D" else 2
	if cp.pos.size() != axes or bounds.size() != axes*2 or absf(float(cp.gravity)) != 1.0:
		return false
	for index in range(axes):
		if not _finite_number(cp.pos[index]) or float(cp.pos[index]) < float(bounds[index]) or float(cp.pos[index]) > float(bounds[index+axes]):
			return false
	for value in cp.flags.values():
		if not value is bool:
			return false
	return true

func confirm_trial_receipt(code: String) -> bool:
	return trial.submit_receipt(code)

func accept_trial_result(tier: int, import_legacy := false) -> bool:
	if room_id != "R0" or not _zone_open("R0") or tier not in [1,2,3]:
		return false
	if import_legacy and desktop_trial_attempt.is_empty():
		return false
	var previous_tier := attack_tier
	var previous_seal := bool(seals.get("overload", false))
	var previous_ability := bool(abilities.get("overload", false))
	var previous_attempt := desktop_trial_attempt
	var earned := tier > previous_tier or not previous_seal or not previous_ability
	if not earned and not import_legacy:
		return true
	attack_tier = maxi(attack_tier, tier)
	seals.overload = true
	abilities.overload = true
	if import_legacy:
		desktop_trial_attempt = ""
	if not _save():
		attack_tier = previous_tier
		seals.overload = previous_seal
		abilities.overload = previous_ability
		desktop_trial_attempt = previous_attempt
		return false
	if OS.has_feature("web") and OS.is_userfs_persistent():
		JavaScriptBridge.force_fs_sync()
	if not earned:
		return true
	play_cue("seal")
	var line_id: String = TRIAL_RESULT_LINES[attack_tier - 1]
	var heading: String = Lines.TRIAL_RESULT_HEADERS[line_id]
	var dialogue := Lines.raw(line_id)
	notice("%s\n%s" % [heading,dialogue])
	station_ui.update_hud()
	return true
