extends RefCounted

const PREFS_PATH := "user://shift-missing-prefs.json"
const _DICTIONARIES := [
	"res://integration/loc-story-en.json",
	"res://integration/loc-world-en.json",
	"res://integration/loc-station-en.json",
	"res://integration/loc-sky-en.json",
	"res://integration/loc-ui-en.json",
	"res://integration/loc-trial-en.json",
]
static var lang := "zh"
static var _chosen := false
static var _loaded_preferences := false
static var _loaded_english := false
static var _english: Dictionary = {}
static var _reported: Dictionary = {}

static func initialize() -> void:
	if _loaded_preferences:
		return
	_loaded_preferences = true
	var locale := OS.get_locale()
	if OS.has_feature("web"):
		var navigator := JavaScriptBridge.get_interface("navigator")
		if navigator != null and navigator.language is String:
			locale = navigator.language
		var window := JavaScriptBridge.get_interface("window")
		if window != null:
			var query: JavaScriptObject = JavaScriptBridge.create_object("URLSearchParams", window.location.search)
			var hosted_language: Variant = query.get("lang")
			if hosted_language in ["en", "zh"]:
				locale = str(hosted_language)
	lang = "zh" if locale.to_lower().begins_with("zh") else "en"
	for filename in [PREFS_PATH, PREFS_PATH + ".bak"]:
		if not FileAccess.file_exists(filename):
			continue
		var entry: Variant = JSON.parse_string(FileAccess.get_file_as_string(filename))
		if entry is Dictionary and entry.get("language_chosen", false) == true and entry.get("lang", "") in ["en", "zh"]:
			lang = str(entry.lang)
			_chosen = true
			return

static func has_choice() -> bool:
	initialize()
	return _chosen

static func is_en() -> bool:
	initialize()
	return lang == "en"

static func choose(language: String) -> bool:
	initialize()
	if language not in ["en", "zh"]:
		return false
	if _chosen and lang == language:
		return true
	var temporary := PREFS_PATH + ".tmp-%d" % OS.get_process_id()
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"version": 1, "lang": language, "language_chosen": true}) + "\n")
	file.flush()
	var saved := file.get_error() == OK
	file.close()
	if not saved or DirAccess.rename_absolute(temporary, PREFS_PATH) != OK:
		return false
	lang = language
	_chosen = true
	if OS.has_feature("web"):
		var storage := JavaScriptBridge.get_interface("localStorage")
		if storage != null:
			storage.setItem("shift.language", lang)
	return true

static func toggle() -> bool:
	return choose("zh" if is_en() else "en")

static func snapshot() -> Dictionary:
	return {"lang": lang, "language_chosen": _chosen}

static func pick(zh: String, en: String) -> String:
	return en if is_en() else zh

static func _load_english() -> void:
	if _loaded_english:
		return
	_loaded_english = true
	for filename in _DICTIONARIES:
		if not FileAccess.file_exists(filename):
			continue
		var entries: Variant = JSON.parse_string(FileAccess.get_file_as_string(filename))
		if not entries is Dictionary:
			push_warning("Invalid localization dictionary: " + filename)
			continue
		_english.merge(entries, true)

static func text(key: String, fallback: String) -> String:
	if not is_en():
		return fallback
	_load_english()
	return str(_english[key]) if _english.has(key) else t(fallback)

static func t(source: String) -> String:
	return english(source) if is_en() else source

static func english(source: String) -> String:
	if source.is_empty():
		return source
	_load_english()
	if _english.has(source):
		return str(_english[source])
	if source.contains("\n"):
		var parts := source.split("\n", true)
		for i in parts.size():
			parts[i] = english(parts[i])
		return "\n".join(parts)
	_record_missing(source)
	return source

static func room(id: String, fallback := "") -> String:
	if fallback.is_empty():
		var rooms_script: GDScript = load("res://integration/rooms.gd")
		fallback = str(rooms_script.ROOMS.get(id, [id])[0])
	return text("room." + id, fallback)

static func line_text(id: String, fallback: String) -> String:
	return text("line." + id, fallback)

static func line(id: String) -> String:
	var lines_script: GDScript = load("res://integration/lines.gd")
	return lines_script.say(id)

static func _record_missing(source: String) -> void:
	if not "--shift-loc-audit" in OS.get_cmdline_user_args() or _reported.has(source):
		return
	for i in source.length():
		var point := source.unicode_at(i)
		if point >= 0x3400 and point <= 0x9FFF:
			_reported[source] = true
			print("LOC MISSING | ", source)
			return
