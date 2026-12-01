extends RefCounted

const HOME_SCENE := "res://playtest/home.tscn"
const CAMPAIGN_SCENE := "res://campaign/main.tscn"
const SKY1_SCENE := "res://playtest/sky1_entry.tscn"
const OVERLOAD_SOURCE := "res://playtest/web/overload.html"


static func go_home(tree: SceneTree) -> Error:
	return _change_scene(tree, HOME_SCENE)


static func open_campaign(tree: SceneTree) -> Error:
	return _change_scene(tree, CAMPAIGN_SCENE)


static func open_sky1(tree: SceneTree) -> Error:
	return _change_scene(tree, SKY1_SCENE)


static func overload_path() -> String:
	return ProjectSettings.globalize_path(OVERLOAD_SOURCE)


static func open_overload() -> Error:
	var path := overload_path()
	if not FileAccess.file_exists(path):
		return ERR_FILE_NOT_FOUND
	return OS.shell_open(path)


static func _change_scene(tree: SceneTree, path: String) -> Error:
	var result := tree.change_scene_to_file(path)
	if result == OK:
		tree.paused = false
	return result
