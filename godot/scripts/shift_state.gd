extends Node

const Store = preload("res://scripts/save_store.gd")

signal changed
signal notice(text: String)

var collected: Dictionary = {}
var dimension := "2D"
var gravity_sign := 1.0
var ghost := false
var won := false
var muted := false
var deaths := 0
var style_2d := 0
var style_3d := 0
var stage_id := "hub"
var completed_rooms: Dictionary = {}
var relay_flags: Dictionary = {}
var save_path := "user://shift-save-v1.json"
var save_found := false
var save_error := ""

func reset() -> void:
	collected.clear()
	completed_rooms.clear()
	relay_flags.clear()
	stage_id = "hub"
	dimension = "2D"
	gravity_sign = 1.0
	ghost = false
	won = false
	deaths = 0
	changed.emit()

func collect(id: String) -> void:
	if not Store.KING_IDS.has(id) or collected.has(id):
		return
	collected[id] = true
	var names := {"gravity": "找到重力王！到出口按 E 返回维修站。", "spirit": "找到灵魂王！Q 回身，再到出口返回维修站。", "dimension": "找到维度王！回到锚点，返回维修站。"}
	notice.emit(names[id])
	changed.emit()

func flip() -> void:
	gravity_sign *= -1.0
	changed.emit()

func can_ghost() -> bool:
	return collected.has("gravity")

func can_shift() -> bool:
	return collected.has("spirit")

func can_enter(id: String) -> bool:
	match id:
		"hub", "gravity": return true
		"spirit": return completed_rooms.has("gravity")
		"dimension": return completed_rooms.has("spirit")
		"finale": return completed_rooms.has("gravity") and completed_rooms.has("spirit") and completed_rooms.has("dimension")
	return false

func begin_stage(id: String) -> bool:
	if not can_enter(id):
		return false
	stage_id = id
	dimension = "2D"
	gravity_sign = 1.0
	ghost = false
	changed.emit()
	return true

func complete_stage(id: String) -> bool:
	if completed_rooms.has(id):
		return true
	if not can_enter(id):
		return false
	if id == "finale":
		for relay in Store.RELAY_IDS:
			if not relay_flags.has(relay):
				return false
		won = true
	elif Store.KING_IDS.has(id):
		if not collected.has(id):
			return false
	else:
		return false
	completed_rooms[id] = true
	changed.emit()
	return true

func record_relay(id: String) -> void:
	if stage_id != "finale" or not Store.RELAY_IDS.has(id) or relay_flags.has(id):
		return
	relay_flags[id] = true
	notice.emit({"final_gravity": "重力继电器已接通。", "final_spirit": "灵魂继电器已接通。", "final_dimension": "维度继电器已接通，返回总机召回 Shift。"}[id])
	changed.emit()

func save_progress() -> bool:
	var result: Dictionary = Store.write(save_path, _payload())
	save_error = result.error
	if result.ok:
		save_found = true
	else:
		notice.emit("进度未能写入磁盘；本局进度仍然保留。")
	return result.ok

func has_save() -> bool:
	var result: Dictionary = Store.read(save_path)
	save_found = result.ok
	save_error = result.error
	return save_found

func load_progress() -> bool:
	var result: Dictionary = Store.read(save_path)
	save_error = result.error
	if not result.ok:
		save_found = false
		notice.emit("存档暂时无法读取；当前进度未改变。")
		return false
	var data: Dictionary = result.data
	collected = _dictionary(data.collected)
	completed_rooms = _dictionary(data.completed_rooms)
	relay_flags = _dictionary(data.relay_flags)
	stage_id = data.stage_id
	won = data.won
	muted = data.muted
	deaths = data.deaths
	style_2d = data.style_2d
	style_3d = data.style_3d
	dimension = "2D"
	gravity_sign = 1.0
	ghost = false
	save_found = true
	changed.emit()
	if result.get("recovered", false):
		notice.emit("已从备份恢复进度，将从安全入口继续。")
	return true

func _payload() -> Dictionary:
	return {
		"version": Store.VERSION, "stage_id": stage_id, "anchor_id": "entry",
		"collected": collected.keys(), "completed_rooms": completed_rooms.keys(),
		"relay_flags": relay_flags.keys(), "won": won, "muted": muted,
		"deaths": deaths, "style_2d": style_2d, "style_3d": style_3d
	}

func _dictionary(ids: Array) -> Dictionary:
	var result := {}
	for id in ids:
		result[id] = true
	return result
