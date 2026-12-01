class_name ShiftSaveStore
extends RefCounted

const VERSION := 1
const KING_IDS := ["gravity", "spirit", "dimension"]
const ROOM_IDS := ["hub", "gravity", "spirit", "dimension", "finale"]
const COMPLETION_IDS := ["gravity", "spirit", "dimension", "finale"]
const RELAY_IDS := ["final_gravity", "final_spirit", "final_dimension"]
const MAX_BYTES := 65536

static func read(path: String) -> Dictionary:
	if not _safe_path(path):
		return _failure("unsafe_path")
	var primary := _read_one(path)
	if primary.ok:
		primary["recovered"] = false
		return primary
	# Reading never rewrites the primary. has_save() therefore remains read-only.
	for suffix in [".bak", ".swap"]:
		var fallback := _read_one(path + suffix)
		if fallback.ok:
			fallback["recovered"] = true
			fallback["error"] = "primary_" + str(primary.error) + "_used_" + suffix.trim_prefix(".")
			return fallback
	return primary

static func write(path: String, payload: Dictionary) -> Dictionary:
	if not _safe_path(path):
		return _failure("unsafe_path")
	var checked := validate(payload)
	if not checked.ok:
		return checked
	var temp_path := path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return _failure("write_open_" + str(FileAccess.get_open_error()))
	file.store_string(JSON.stringify(checked.data, "\t", true))
	file.flush()
	var store_error := file.get_error()
	file.close()
	if store_error != OK:
		return _failure("write_" + str(store_error))
	if not _read_one(temp_path).ok:
		return _failure("temp_validation_failed")
	var absolute := ProjectSettings.globalize_path(path)
	var absolute_temp := ProjectSettings.globalize_path(temp_path)
	# Preserve the most recent readable primary before replacing it. If the
	# primary is corrupt, an existing good backup remains untouched.
	if _read_one(path).ok:
		var backup_error := DirAccess.copy_absolute(absolute, absolute + ".bak")
		if backup_error != OK:
			return _failure("backup_" + str(backup_error))
	var rename_error := DirAccess.rename_absolute(absolute_temp, absolute)
	if rename_error == OK:
		return {"ok": true, "error": "", "data": checked.data}
	# Some filesystems refuse replacement by rename. Keep a recoverable swap
	# until the new primary has landed; no old save is deleted before that.
	if not FileAccess.file_exists(path):
		return _failure("rename_" + str(rename_error))
	var swap_path := absolute + ".swap"
	if FileAccess.file_exists(path + ".swap"):
		return _failure("pending_swap_requires_recovery")
	var swap_error := DirAccess.rename_absolute(absolute, swap_path)
	if swap_error != OK:
		return _failure("swap_" + str(swap_error))
	rename_error = DirAccess.rename_absolute(absolute_temp, absolute)
	if rename_error != OK:
		DirAccess.rename_absolute(swap_path, absolute)
		return _failure("commit_" + str(rename_error))
	DirAccess.remove_absolute(swap_path)
	return {"ok": true, "error": "", "data": checked.data}

static func validate(payload: Variant) -> Dictionary:
	if not payload is Dictionary:
		return _failure("root_must_be_object")
	if not _integer(payload.get("version"), VERSION, VERSION):
		return _failure("unsupported_version")
	for field in ["collected", "completed_rooms", "relay_flags"]:
		if not payload.has(field) or not payload[field] is Array:
			return _failure("invalid_" + field)
	var kings: Variant = _ids(payload.collected, KING_IDS)
	var rooms: Variant = _ids(payload.completed_rooms, COMPLETION_IDS)
	var relays: Variant = _ids(payload.relay_flags, RELAY_IDS)
	if kings == null or rooms == null or relays == null:
		return _failure("unknown_or_duplicate_id")
	var stage: Variant = payload.get("stage_id")
	if not stage is String or not ROOM_IDS.has(stage):
		return _failure("invalid_stage")
	if (kings.has("spirit") and not kings.has("gravity")) or (kings.has("dimension") and not kings.has("spirit")):
		return _failure("inconsistent_king_order")
	for room in ["gravity", "spirit", "dimension"]:
		if rooms.has(room) and not kings.has(room):
			return _failure("completion_without_king")
	if rooms.has("spirit") and not rooms.has("gravity"):
		return _failure("inconsistent_completion_order")
	if rooms.has("dimension") and not rooms.has("spirit"):
		return _failure("inconsistent_completion_order")
	if (not relays.is_empty() or rooms.has("finale")) and not rooms.has("dimension"):
		return _failure("finale_before_trials")
	if rooms.has("finale") and relays.size() != RELAY_IDS.size():
		return _failure("incomplete_finale")
	for field in ["muted", "won"]:
		if payload.has(field) and not payload[field] is bool:
			return _failure("invalid_" + field)
	for field in ["style_2d", "style_3d"]:
		if not _integer(payload.get(field, 0), 0, 1):
			return _failure("invalid_" + field)
	if not _integer(payload.get("deaths", 0), 0, 1000000):
		return _failure("invalid_deaths")
	var won: bool = payload.get("won", false)
	if won and not rooms.has("finale"):
		return _failure("victory_without_finale")
	# Entry is the only persisted checkpoint; never restore a velocity, a
	# spirit's position, or an in-flight dimension transition from arbitrary JSON.
	if not _can_enter(stage, rooms):
		stage = "hub"
	return {"ok": true, "error": "", "data": {
		"version": VERSION, "stage_id": stage, "anchor_id": "entry",
		"collected": kings, "completed_rooms": rooms, "relay_flags": relays,
		"won": won, "muted": payload.get("muted", false),
		"deaths": int(payload.get("deaths", 0)),
		"style_2d": int(payload.get("style_2d", 0)), "style_3d": int(payload.get("style_3d", 0))
	}}

static func _read_one(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return _failure("not_found")
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _failure("read_open_" + str(FileAccess.get_open_error()))
	if file.get_length() > MAX_BYTES:
		file.close()
		return _failure("oversize")
	var text := file.get_as_text()
	var read_error := file.get_error()
	file.close()
	if read_error != OK and read_error != ERR_FILE_EOF:
		return _failure("read_" + str(read_error))
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return _failure("invalid_json")
	return validate(parser.data)

static func _ids(values: Array, allowed: Array) -> Variant:
	var result: Array[String] = []
	for value in values:
		if not value is String or not allowed.has(value) or result.has(value):
			return null
		result.append(value)
	result.sort()
	return result

static func _integer(value: Variant, low: int, high: int) -> bool:
	if not (value is int or value is float):
		return false
	return is_finite(float(value)) and float(value) == floor(float(value)) and value >= low and value <= high

static func _safe_path(path: String) -> bool:
	if not path.begins_with("user://"):
		return false
	var relative := path.trim_prefix("user://")
	return not relative.is_empty() and not relative.contains("..") and not relative.contains(":") and not relative.contains("\\") and not relative.begins_with("/") and not relative.ends_with("/")

static func _can_enter(stage: String, rooms: Array) -> bool:
	match stage:
		"hub", "gravity": return true
		"spirit": return rooms.has("gravity")
		"dimension": return rooms.has("spirit")
		"finale": return rooms.has("gravity") and rooms.has("spirit") and rooms.has("dimension")
	return false

static func _failure(error: String) -> Dictionary:
	return {"ok": false, "error": error, "data": {}}
