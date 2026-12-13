extends Node

var _checked := false


func start_session() -> void:
	if OS.get_name() != "Android" or preload("res://scripts/debug/DeveloperTools.gd").enabled():
		return
	if _checked:
		return
	_checked = true
	if Engine.has_singleton("PlayInAppUpdate"):
		Engine.get_singleton("PlayInAppUpdate").checkForUpdate()
