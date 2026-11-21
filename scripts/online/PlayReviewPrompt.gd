extends Node

const SETTINGS_PATH := "user://play_review_prompt.cfg"
const COMPLETIONS_BEFORE_PROMPT := 3
const STORE_URL := "https://play.google.com/store/apps/details?id=com.savethebaby.game"

var _settings := ConfigFile.new()

func _ready() -> void:
	_settings.load(SETTINGS_PATH)


func seed_existing_case_history(completed_cases: int) -> void:
	if _settings.has_section_key("review", "history_seeded"):
		return
	_settings.set_value("review", "case_completions", mini(COMPLETIONS_BEFORE_PROMPT, maxi(0, completed_cases)))
	_settings.set_value("review", "history_seeded", true)
	_save()


func record_case_completed() -> void:
	if preload("res://scripts/debug/DeveloperTools.gd").enabled():
		return
	if bool(_settings.get_value("review", "request_attempted", false)):
		return
	var completed := int(_settings.get_value("review", "case_completions", 0)) + 1
	_settings.set_value("review", "case_completions", completed)
	if completed >= COMPLETIONS_BEFORE_PROMPT:
		_settings.set_value("review", "prompt_pending", true)
	_save()


func request_if_pending() -> void:
	if not bool(_settings.get_value("review", "prompt_pending", false)) or bool(_settings.get_value("review", "request_attempted", false)):
		return
	if not Engine.has_singleton("PlayReview"):
		return
	_settings.set_value("review", "prompt_pending", false)
	_settings.set_value("review", "request_attempted", true)
	_save()
	Engine.get_singleton("PlayReview").requestReview()


func open_store_listing() -> void:
	if Engine.has_singleton("PlayReview"):
		Engine.get_singleton("PlayReview").openStoreListing()
	else:
		OS.shell_open(STORE_URL)


func _save() -> void:
	var error := _settings.save(SETTINGS_PATH)
	if error != OK:
		push_warning("Could not save local Play Store review prompt state: " + error_string(error))
