extends Node2D
class_name Game

const DISPLAY_FONT: FontFile = preload("res://assets/fonts/Baloo2-Variable.ttf")

const OPENING_STORY_PATH := "res://stories/opening_story.json"
const CAMPAIGN_PROGRESS_PATH := "user://campaign_progress.cfg"

var _daily_rewards_layer: CanvasLayer
var _feature_spotlight: FeatureSpotlight
var _feature_spotlights_this_visit := 0
const MAX_FEATURE_SPOTLIGHTS_PER_VISIT := 7
var _chapter_layer: CanvasLayer
var _portrait_layer: CanvasLayer
var _portrait_puzzle: PortraitPuzzle
var _restoration_invite: Control
var _portrait_continuation := Callable()
var _portrait_gallery: Node
var _completed_portrait_id := ""
var _progress_transaction := false
var _last_daily_stamp: Dictionary = {}

var _ads: AdManager
var _ad_attempt := 0
var _ad_revived := false
var _result_ad_shown := false
var _network_gate_busy := false

var _coin_shop: Node
var _paid_revived := false
var _attempt_coins_start := 0
var _last_recorded_coins := -1
var _attempt_failure_recorded := false
const Recovery = preload("res://scripts/game/LevelRecovery.gd")
const Serial = preload("res://scripts/story/StoryCampaign.gd")
var _account_panel: Node

var _board_manager: Node
var _economy_manager: EconomyManager
var _reward_manager: RewardManager
var _board: Board
var _story: Dictionary = {}
var _story_manager: StoryManager
var _story_layer: CanvasLayer
var _tutorial_overlay: TutorialOverlay
var _dialogue_label: Label
var _speaker_label: Label
var _story_continue_button: Button
var _story_skip_button: Button
var _story_previous_button: Button
var _launch_layer: CanvasLayer
var _story_portrait: TextureRect
var _story_dialogue_panel: PanelContainer
var _story_scroll_top_roll: Panel
var _pause_layer: CanvasLayer
var _briefing_layer: CanvasLayer
var _campaign_layer: CanvasLayer
var _campaign_map: Control
var _pending_level_id := 0
var _pending_route_id := ""
var _pending_story_id := ""
var _pending_story_queue: Array[String] = []
var _chosen_route_label: String = "Go after Victor alone"
var _dialogue_tween: Tween
var _is_dialogue_typing: bool = false
var _last_typing_tick_character: int = 0
var _choice_box: VBoxContainer
var _moves_label: Label
var _objective_label: Label
var _objective_title_label: Label
var _blocker_label: Label
var _reward_label: Label
var _lives_label: Label
var _objective_target_icon: TextureRect
var _level_number_label: Label
var _objective_description_label: Label
var _hint_label: Label
var _pause_button: TextureButton
var _case_file_button: BaseButton
var _case_file_layer: CanvasLayer
var _case_file_was_board_locked := false
var _booster_dock: PanelContainer
var _booster_buttons: Dictionary = {}
var _result_layer: CanvasLayer
var _result_in_progress := false
var _result_stars_earned := 1
var _current_level_points := 0
var _victory_settled := false
var _victory_animating := false
var _victory_bonus_points := 0
signal victory_bonus_step(kind: String, points: int)
var _clear_bonus_coins := 0
var _evidence_count: int = 0
var _evidence_goal: int = 10
var _objective_target := "KEY"
var _objective_type := "COLLECT_ITEMS"
var _hud_profile := "investigation"
var _status_panel: Panel
var _mission_panel: Panel
var _moves_remaining: int = 0
var _current_level_id := 1
var _current_route_id := "alone"
var _booster_inventory: Dictionary = {}
var _obstacles_goal := 0
var _obstacles_cleared := 0
var _displayed_coins := 0
var _coin_count_tween: Tween
var _selected_booster := ""
var _booster_confirm: IllustratedPopup
var _booster_confirm_layer: CanvasLayer
var _academy_pending_level: Dictionary = {}
var _academy_lesson_id := ""
var _detail_layer: CanvasLayer
var _tutorial_active := false
var _tutorial_skip_pending := false
var _tutorial_action := ""
var _tutorial_mechanic := ""
var _tutorial_pause_open := false
var _tutorial_booster_kind := ""
var _tutorial_target_cell := Vector2i(-1, -1)
var _campaign_coach_shown := false
var _idle_hint_timer: Timer
var _campaign_progress := ConfigFile.new()
var _highest_unlocked_level := 1
var _turn_reward_notices: Array[String] = []
var _victor_warning_pending := false
var _completed_levels: Dictionary = {}
var _gameplay_effects: GameplayEffects
var _turn_praise_rank := 0
var _suppress_character_rewards_this_turn := false
var _last_character_rewards := {"ethan": 0, "detective": 0, "victor": 0}
var _waiting_for_collection := false
var _special_moves_created := 0
var _tray_recovery_used := false
var _booster_hint_arrow: Line2D
var _obstacle_resistance_counts := {}
var _case_file_obstacle := {}
var _restore_tutorial_after_pause := false


func _notification(what: int) -> void:
	if not is_node_ready():
		return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		Recovery.touch(_campaign_progress,TimeHelper.current_unix_time())
		# A screen switch can cancel a touch while a board tween is still active.
		# Always clear that gesture and persist, even when a full-screen ad owns
		# the foreground; only the ad provider should manage its own pause UI.
		if _board != null:
			_board.cancel_pointer_gesture()
		_persist_campaign_progress()
		if not is_instance_valid(_portrait_layer) and (_ads == null or not _ads.busy) and not CloudAccount.login_in_progress() and _board != null and _launch_layer == null and _story_layer == null and _campaign_layer == null and _result_layer == null:
			_show_pause_menu(true)
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		Recovery.begin_session(_campaign_progress,TimeHelper.current_unix_time())
		_persist_campaign_progress()
		if _board != null:
			_board.cancel_pointer_gesture()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back_request()


func _handle_back_request() -> void:
	if _victory_animating: return
	var developer := get_node_or_null("DeveloperTools")
	if developer != null and developer._panel.visible:
		developer.close()
		return
	var dialogs := find_children("*", "AcceptDialog", true, false)
	for index in range(dialogs.size() - 1, -1, -1):
		var dialog := dialogs[index] as AcceptDialog
		if dialog.visible:
			dialog.hide()
			return
	if is_instance_valid(_feature_spotlight):
		_on_feature_spotlight_dismissed(str(_feature_spotlight.opportunity.get("key", "")))
	elif is_instance_valid(_chapter_layer):
		_chapter_layer.queue_free()
		_chapter_layer = null
		if not is_instance_valid(_campaign_layer):
			_show_campaign_map(_current_route_id)
	elif _detail_layer != null and is_instance_valid(_detail_layer):
		_close_detail()
	elif _case_file_layer != null and is_instance_valid(_case_file_layer):
		_close_case_file()
	elif _daily_rewards_layer != null and is_instance_valid(_daily_rewards_layer):
		var hub := _daily_rewards_layer.get_node_or_null("RewardsHub")
		if hub != null: hub.go_back()
		else: _close_daily_rewards()
		return
	elif _portrait_layer != null and is_instance_valid(_portrait_layer):
		if is_instance_valid(_portrait_puzzle): _portrait_puzzle.go_back()
		else: _close_portrait_puzzle()
		return
	elif _pause_layer != null:
		_close_pause_menu()
	elif _result_layer != null and is_instance_valid(_result_layer):
		_return_to_campaign_map()
	elif _campaign_layer != null and is_instance_valid(_campaign_layer):
		if _tutorial_action == "campaign_map_intro" and _tutorial_overlay != null:
			_tutorial_overlay.hide_tip()
			_on_tutorial_acknowledged()
		else:
			_campaign_layer.queue_free()
			_campaign_layer = null
			_campaign_map = null
			if _tutorial_overlay != null:
				_tutorial_overlay.hide_tip()
			_tutorial_action = ""
			_show_launch_screen()
	elif _story_layer != null and is_instance_valid(_story_layer):
		_story_layer.queue_free()
		_story_layer = null
		_show_launch_screen()
	elif _board != null and _launch_layer == null:
		_show_pause_menu(true)
	else:
		get_tree().quit()


func _ready() -> void:
	preload("res://scripts/debug/DeveloperTools.gd").restore_clock()
	_ads = AdManager.new()
	add_child(_ads)
	if not SignalBus.board_shuffled.is_connected(_on_board_shuffled):
		SignalBus.board_shuffled.connect(_on_board_shuffled)
	var provider := get_node_or_null("/root/AdProvider")
	if provider != null:
		_ads.configure(provider)
	_load_campaign_progress()
	PlayReviewPrompt.seed_existing_case_history(_completed_levels.size())
	Serial.compact_history(_campaign_progress)
	Recovery.begin_session(_campaign_progress,TimeHelper.current_unix_time())
	_campaign_coach_shown = bool(_campaign_progress.get_value("tutorials", "campaign_map_intro", false))
	_special_moves_created = int(_campaign_progress.get_value("campaign", "special_moves_created", 0))
	_economy_manager = get_node_or_null("Managers/EconomyManager") as EconomyManager
	_reward_manager = get_node_or_null("Managers/RewardManager") as RewardManager
	if _economy_manager != null:
		var game_config: Dictionary = ConfigLoader.load_config(Constants.ConfigPaths.GAME)
		_economy_manager.set_coins(int(_campaign_progress.get_value("campaign", "coins", int(game_config.get("starting_coins", 0)))))
		var initial_lives := int(_campaign_progress.get_value("campaign", "lives", int(game_config.get("max_lives", 5))))
		_economy_manager.set_lives(initial_lives)
		_economy_manager.restore_life_clock(int(_campaign_progress.get_value("campaign", "life_regeneration_time", TimeHelper.current_unix_time())))
		var economy_config: Dictionary = ConfigLoader.load_config(Constants.ConfigPaths.ECONOMY)
		var saved_boosters: Dictionary = _campaign_progress.get_value("campaign", "boosters", {})
		var starting_boosters: Dictionary = economy_config.get("starting_boosters", {})
		for kind in ["rocket", "bomb", "thunder"]:
			var count := int(saved_boosters.get(kind, starting_boosters.get(kind, 0)))
			_economy_manager.set_booster_count(kind, count)
			_booster_inventory[kind] = count
		_economy_manager.set_ethan_count(int(_campaign_progress.get_value("campaign", "ethan", economy_config.get("starting_ethan", 0))))
	_board_manager = get_node_or_null("Managers/BoardManager")
	if _board_manager != null:
		if not _board_manager.board_created.is_connected(_on_board_created):
			_board_manager.board_created.connect(_on_board_created)
		# Child managers can load Level 001 before this parent node enters _ready.
		# Hook that already-created board as well as future board_created signals.
		if _board_manager.get_board() != null:
			_on_board_created()
	_build_gameplay_hud()
	if _economy_manager != null:
		_economy_manager.coins_changed.connect(_on_coins_changed)
		_economy_manager.lives_changed.connect(_on_lives_changed)
		_economy_manager.boosters_changed.connect(_on_boosters_changed)
		_economy_manager.ethan_changed.connect(_on_ethan_changed)
		_on_coins_changed(_economy_manager.get_coins())
		_on_lives_changed(_economy_manager.get_lives())
		_on_ethan_changed(_economy_manager.get_ethan_count())
	_load_game_art()
	_prepare_opening_story()
	_show_loading_screen()
	if _board != null:
		_board.lock()

	_account_panel = preload("res://scripts/online/AccountPanel.gd").new()
	add_child(_account_panel)
	_account_panel.initialize(self)
	_coin_shop = preload("res://scripts/online/ShopPanel.gd").new()
	_coin_shop.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_coin_shop)
	_portrait_gallery = preload("res://scripts/rewards/PortraitGallery.gd").new()
	add_child(_portrait_gallery)
	_portrait_gallery.status_changed.connect(func(message: String):
		if is_instance_valid(_portrait_puzzle):
			_portrait_puzzle.show_gallery_status(message)
	)
	get_node("/root/CloudAccount").changed.connect(_refresh_available_coins)
	if preload("res://scripts/debug/DeveloperTools.gd").enabled():
		var developer = preload("res://scripts/debug/DeveloperTools.gd").new()
		developer.name = "DeveloperTools"
		add_child(developer)
		developer.initialize(self)


func _load_game_art() -> void:
	var background := get_node_or_null("BackgroundLayer/Background") as ColorRect
	if background == null:
		return
	var art := TextureRect.new()
	art.name = "InvestigationBackground"
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.texture = _load_full_bleed_background("res://assets/sprites/backgrounds/riverside_landscape.jpeg")
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_apply_opening_background_blur(art)
	background.add_child(art)
	var tint := ColorRect.new()
	tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tint.color = Color(0.015, 0.045, 0.055, 0.38)
	background.add_child(tint)


func _set_level_background(level_data: Dictionary) -> void:
	var background := get_node_or_null("BackgroundLayer/Background/InvestigationBackground") as TextureRect
	if background == null:
		return
	var path := str(level_data.get("background", {}).get("image", "")).strip_edges()
	if path.is_empty() or not path.begins_with("res://"):
		return
	var texture := _load_full_bleed_background(path)
	if texture != null:
		background.texture = texture


func _load_full_bleed_background(path: String) -> Texture2D:
	var source := ResourceManager.load_texture(path)
	if source == null:
		return null
	var filename := path.get_file()
	var crop_regions := {
		"riverside_landscape.jpeg": Rect2(90, 90, 900, 900),
		"garden_map_tile.jpeg": Rect2(170, 130, 750, 830)
	}
	if not crop_regions.has(filename):
		return source
	var cropped := AtlasTexture.new()
	cropped.atlas = source
	cropped.region = crop_regions[filename]
	return cropped


func _apply_opening_background_blur(target: TextureRect) -> void:
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
void fragment() {
	vec2 px = vec2(0.055);
	vec4 color = textureLod(TEXTURE, UV, 6.5) * 0.28;
	color += textureLod(TEXTURE, clamp(UV + vec2(px.x, 0.0), vec2(0.0), vec2(1.0)), 6.5) * 0.12;
	color += textureLod(TEXTURE, clamp(UV - vec2(px.x, 0.0), vec2(0.0), vec2(1.0)), 6.5) * 0.12;
	color += textureLod(TEXTURE, clamp(UV + vec2(0.0, px.y), vec2(0.0), vec2(1.0)), 6.5) * 0.12;
	color += textureLod(TEXTURE, clamp(UV - vec2(0.0, px.y), vec2(0.0), vec2(1.0)), 6.5) * 0.12;
	color += textureLod(TEXTURE, clamp(UV + px, vec2(0.0), vec2(1.0)), 6.5) * 0.06;
	color += textureLod(TEXTURE, clamp(UV - px, vec2(0.0), vec2(1.0)), 6.5) * 0.06;
	color += textureLod(TEXTURE, clamp(UV + vec2(px.x, -px.y), vec2(0.0), vec2(1.0)), 6.5) * 0.06;
	color += textureLod(TEXTURE, clamp(UV + vec2(-px.x, px.y), vec2(0.0), vec2(1.0)), 6.5) * 0.06;
	COLOR = vec4(color.rgb, 1.0);
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	target.material = material
	target.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _show_loading_screen() -> void:
	var layer := CanvasLayer.new()
	layer.name = "LoadingScreen"
	layer.layer = 9
	add_child(layer)
	var background := TextureRect.new()
	background.texture = _load_full_bleed_background("res://assets/sprites/backgrounds/riverside_landscape.jpeg")
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply_opening_background_blur(background)
	layer.add_child(background)
	var wash := ColorRect.new()
	wash.color = Color(0.015, 0.055, 0.075, 0.56)
	wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(wash)
	var stack := VBoxContainer.new()
	stack.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var logo_side := minf(get_viewport_rect().size.x * 0.9, 560.0)
	stack.size = Vector2(logo_side + 40.0, logo_side + 100.0)
	stack.position = -stack.size * 0.5
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_theme_constant_override("separation", 12)
	wash.add_child(stack)
	var logo := TextureRect.new()
	logo.texture = ResourceManager.load_texture("res://assets/sprites/ui/game_logo_cutout.png")
	logo.custom_minimum_size = Vector2.ONE * logo_side
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stack.add_child(logo)
	var loading := _make_label("PREPARING THE SEARCH", 20)
	loading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(loading)
	var progress := ProgressBar.new()
	progress.custom_minimum_size = Vector2(270, 22)
	progress.show_percentage = false
	progress.max_value = 100
	progress.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stack.add_child(progress)
	_idle_hint_timer = Timer.new()
	_idle_hint_timer.name = "IdleMoveHintTimer"
	_idle_hint_timer.one_shot = true
	_idle_hint_timer.wait_time = 14.0
	_idle_hint_timer.timeout.connect(_show_idle_move_hint)
	add_child(_idle_hint_timer)
	var tween := create_tween()
	tween.tween_property(progress, "value", 100.0, 1.6)
	tween.tween_callback(func():
		layer.queue_free()
		_show_launch_screen()
	)


func _show_launch_screen() -> void:
	SignalBus.play_music.emit("case_investigation")
	_launch_layer = CanvasLayer.new()
	_wire_screen_audio(_launch_layer)
	_launch_layer.name = "LaunchScreen"
	_launch_layer.layer = 10
	add_child(_launch_layer)
	var background := TextureRect.new()
	background.texture = _load_full_bleed_background("res://assets/sprites/backgrounds/riverside_landscape.jpeg")
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply_opening_background_blur(background)
	_launch_layer.add_child(background)
	var veil := ColorRect.new()
	veil.color = Color(0.008, 0.025, 0.055, 0.58)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_launch_layer.add_child(veil)
	var content := Control.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.add_child(content)
	var viewport_size := get_viewport_rect().size
	var logo := TextureRect.new()
	logo.position = Vector2(viewport_size.x * 0.14, viewport_size.y * 0.035)
	logo.size = Vector2(viewport_size.x * 0.72, viewport_size.y * 0.28)
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.texture = ResourceManager.load_texture("res://assets/sprites/ui/game_logo_cutout.png")
	content.add_child(logo)
	var family := TextureRect.new()
	family.position = Vector2(viewport_size.x * 0.13, viewport_size.y * 0.33)
	family.size = Vector2(viewport_size.x * 0.74, viewport_size.y * 0.33)
	family.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	family.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	family.texture = ResourceManager.load_portrait("res://assets/sprites/characters/amara_and_ethan_portrait_cutout.png")
	content.add_child(family)
	var quest_title := _make_label("THE QUEST FOR ETHAN", 21)
	quest_title.position = Vector2(viewport_size.x * 0.08, viewport_size.y * 0.68)
	quest_title.size = Vector2(viewport_size.x * 0.84, 48)
	quest_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(quest_title)
	var tagline := _make_label("ONE NIGHT. THREE CHOICES. FIND ETHAN.", 15)
	tagline.position = Vector2(viewport_size.x * 0.08, viewport_size.y * 0.725)
	tagline.size = Vector2(viewport_size.x * 0.84, 36)
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tagline.add_theme_color_override("font_color", Color("#f2ce7c"))
	content.add_child(tagline)
	var start := _make_texture_button("play", Vector2(minf(300.0, get_viewport_rect().size.x * 0.66), 92))
	start.position = Vector2((viewport_size.x - minf(300.0, viewport_size.x * 0.66)) * 0.5, minf(viewport_size.y * 0.78, viewport_size.y - 268.0))
	start.size = Vector2(minf(300.0, viewport_size.x * 0.66), 92)
	start.pressed.connect(_start_opening_story)
	content.add_child(start)
	var settings_size := Vector2(minf(184.0, viewport_size.x * 0.30), 92.0)
	var settings_button := _make_texture_button("settings", settings_size)
	settings_button.position = Vector2(viewport_size.x - settings_size.x - 18.0, 18.0)
	settings_button.size = settings_size
	settings_button.pressed.connect(_show_title_settings)
	content.add_child(settings_button)
	var close_button := MobileGameUI.button(content, "Close", _request_exit, MobileGameUI.PURPLE)
	close_button.name = "CloseGameButton"
	close_button.position = Vector2(18, 18)
	close_button.size = Vector2(132, 92)
	close_button.add_theme_font_size_override("font_size", 30)
	family.modulate.a = 0.0
	family.scale = Vector2(0.97, 0.97)
	var entrance := create_tween().set_parallel(true)
	entrance.tween_property(family, "modulate:a", 1.0, 0.55)
	entrance.tween_property(family, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	logo.modulate.a = 0.0
	var logo_tween := create_tween()
	logo_tween.tween_property(logo, "modulate:a", 1.0, 0.4)
	start.modulate.a = 0.0
	var button_entrance := create_tween()
	button_entrance.tween_interval(0.3)
	button_entrance.tween_property(start, "modulate:a", 1.0, 0.3)
	var idle := _launch_layer.create_tween().set_loops()
	idle.tween_property(family, "position:y", family.position.y - 7.0, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	idle.tween_property(family, "position:y", family.position.y, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _show_title_settings() -> void:
	_show_audio_settings(_launch_layer)


func _start_opening_story() -> void:
	if _launch_layer != null:
		_launch_layer.queue_free()
		_launch_layer = null
	var saved_route := str(_campaign_progress.get_value("campaign", "route", ""))
	if saved_route in ["alone", "police", "signal"]:
		_chosen_route_label = str(_campaign_progress.get_value("campaign", "route_label", _chosen_route_label))
		_show_campaign_map(saved_route)
		return
	_show_story_overlay()
	if _story_manager != null:
		SignalBus.play_sfx.emit("case_open")
		var music_id := str(_story.get("background_music", ""))
		if not music_id.is_empty():
			SignalBus.play_music.emit(music_id)
		_story_manager.start_story("opening_story")


func _build_gameplay_hud() -> void:
	var hud := get_node_or_null("HUD") as CanvasLayer
	if hud == null:
		hud = CanvasLayer.new()
		hud.name = "HUD"
		add_child(hud)
	hud.layer = 2
	hud.visible = true
	var hud_scale := clampf(get_viewport_rect().size.x / 720.0, 0.72, 1.0)
	_build_level_objective_row(hud)
	var status_row := Control.new()
	status_row.name = "StatusRow"
	status_row.anchor_left = 0.025
	status_row.anchor_right = 0.975
	status_row.anchor_top = 0.0
	status_row.offset_top = 124
	status_row.anchor_bottom = 0.0
	status_row.offset_bottom = 224
	_status_panel = Panel.new()
	_status_panel.name = "StatusRowBacking"
	_status_panel.anchor_left = 0.025
	_status_panel.anchor_right = 0.975
	_status_panel.anchor_top = 0.0
	_status_panel.offset_top = 120
	_status_panel.anchor_bottom = 0.0
	_status_panel.offset_bottom = 228
	_apply_hud_profile_style()
	hud.add_child(_status_panel)
	hud.add_child(status_row)
	_moves_label = _make_compact_hud_panel(status_row, "MovesCounter", "0", Vector2(124, 94) * hud_scale, roundi(31 * hud_scale), Color("#38c8e5"))
	var moves_panel := _moves_label.get_parent().get_parent() as Control
	moves_panel.anchor_left = 0.0
	moves_panel.anchor_right = 0.22
	moves_panel.anchor_top = 0.0
	moves_panel.anchor_bottom = 1.0
	_lives_label = _make_compact_hud_panel(status_row, "LifeHearts", "0/5", Vector2(170, 46) * hud_scale, roundi(26 * hud_scale), Color("#f06c9b"))
	_reward_label = _make_compact_hud_panel(status_row, "CoinCounter", "0", Vector2(188, 46) * hud_scale, roundi(26 * hud_scale), Color("#e9bd55"))
	var lives_panel := _lives_label.get_parent().get_parent() as Control
	lives_panel.anchor_left = 0.22
	lives_panel.anchor_right = 0.54
	lives_panel.anchor_top = 0.12
	lives_panel.anchor_bottom = 0.85
	lives_panel.custom_minimum_size = Vector2(0, 46 * hud_scale)
	var coins_panel := _reward_label.get_parent().get_parent() as Control
	coins_panel.anchor_left = 0.55
	coins_panel.anchor_right = 0.85
	coins_panel.anchor_top = 0.12
	coins_panel.anchor_bottom = 0.85
	coins_panel.custom_minimum_size = Vector2(0, 46 * hud_scale)
	_pause_button = TextureButton.new()
	_pause_button.name = "SettingsButton"
	_pause_button.ignore_texture_size = true
	_pause_button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	_pause_button.custom_minimum_size = Vector2(92, 92) * hud_scale
	var pause_icon := _load_hud_asset("res://assets/sprites/ui/hud/pause_button.png")
	_pause_button.texture_normal = pause_icon
	_pause_button.texture_hover = pause_icon
	_pause_button.texture_pressed = pause_icon
	_pause_button.tooltip_text = "PAUSE AND SETTINGS"
	_pause_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_pause_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pause_button.pressed.connect(_play_ui_click)
	_pause_button.pressed.connect(_show_pause_menu)
	_pause_button.anchor_left = 0.86
	_pause_button.anchor_right = 1.0
	_pause_button.anchor_top = 0.0
	_pause_button.anchor_bottom = 1.0
	status_row.add_child(_pause_button)
	_hint_label = _make_label("INVESTIGATION 01 | THE FIRST CLUE", 22)
	_hint_label.anchor_left = 0.08
	_hint_label.anchor_right = 0.92
	_hint_label.anchor_top = 0.0
	_hint_label.offset_top = 228
	_hint_label.anchor_bottom = 0.0
	_hint_label.offset_bottom = 244
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint_label.add_theme_color_override("font_color", Color("#fff3d5"))
	_hint_label.add_theme_color_override("font_shadow_color", Color("#302012"))
	_hint_label.add_theme_constant_override("shadow_offset_x", 2)
	_hint_label.add_theme_constant_override("shadow_offset_y", 2)
	hud.add_child(_hint_label)
	_hint_label.hide()
	_build_booster_dock(hud)

	_story_layer = CanvasLayer.new()
	_wire_screen_audio(_story_layer)
	_story_layer.name = "OpeningStory"
	_story_layer.layer = 5
	add_child(_story_layer)


func _build_level_objective_row(parent: CanvasLayer) -> void:
	var hud_scale := clampf(get_viewport_rect().size.x / 720.0, 0.72, 1.0)
	var panel := Panel.new()
	panel.name = "MissionHeader"
	panel.anchor_left = 0.025
	panel.anchor_right = 0.975
	panel.anchor_top = 0.0
	panel.offset_top = 12
	panel.anchor_bottom = 0.0
	panel.offset_bottom = 112
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.08, 0.105, 0.94)
	style.border_color = Color("#d6b66e")
	style.set_border_width_all(2)
	style.set_corner_radius_all(18)
	style.content_margin_left = 10
	style.content_margin_right = 10
	panel.add_theme_stylebox_override("panel", style)
	_mission_panel = panel
	parent.add_child(panel)
	var row := HBoxContainer.new()
	row.name = "LevelObjectiveRow"
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)
	var level_box := Control.new()
	level_box.name = "LevelNumber"
	level_box.custom_minimum_size = Vector2(102, 70) * hud_scale
	row.add_child(level_box)
	var level_card := Panel.new()
	level_card.name = "LevelCard"
	level_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var level_card_style := StyleBoxFlat.new()
	level_card_style.bg_color = Color("#17314a")
	level_card_style.border_color = Color("#e9b956")
	level_card_style.set_border_width_all(2)
	level_card_style.set_corner_radius_all(13)
	level_card_style.shadow_color = Color(0.01, 0.025, 0.04, 0.72)
	level_card_style.shadow_size = 3
	level_card_style.shadow_offset = Vector2(0, 2)
	level_card_style.content_margin_left = 6
	level_card_style.content_margin_right = 6
	level_card_style.content_margin_top = 4
	level_card_style.content_margin_bottom = 4
	level_card.add_theme_stylebox_override("panel", level_card_style)
	level_box.add_child(level_card)
	var level_card_content := VBoxContainer.new()
	level_card_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	level_card_content.add_theme_constant_override("separation", 0)
	level_card_content.alignment = BoxContainer.ALIGNMENT_CENTER
	level_card.add_child(level_card_content)
	var level_caption := _make_label("LEVEL", roundi(16 * hud_scale))
	level_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_caption.add_theme_color_override("font_color", Color("#f0c66f"))
	level_caption.add_theme_constant_override("outline_size", 1)
	level_caption.add_theme_color_override("font_outline_color", Color("#10253b"))
	level_card_content.add_child(level_caption)
	_level_number_label = _make_label("001", roundi(38 * hud_scale))
	_level_number_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_number_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_level_number_label.add_theme_color_override("font_color", Color("#fff2d1"))
	_level_number_label.add_theme_color_override("font_outline_color", Color("#10253b"))
	_level_number_label.add_theme_constant_override("outline_size", 1)
	level_card_content.add_child(_level_number_label)
	_objective_target_icon = TextureRect.new()
	_objective_target_icon.name = "ObjectiveTargetIcon"
	_objective_target_icon.custom_minimum_size = Vector2(58, 58) * hud_scale
	_objective_target_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_objective_target_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_objective_target_icon.texture = ResourceManager.load_texture(_objective_icon_path(_objective_target))
	_objective_target_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_objective_target_icon)
	var objective_copy := VBoxContainer.new()
	objective_copy.name = "ObjectiveCopy"
	objective_copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	objective_copy.alignment = BoxContainer.ALIGNMENT_CENTER
	objective_copy.add_theme_constant_override("separation", 0)
	row.add_child(objective_copy)
	_objective_description_label = _make_label("COLLECT THE CLUES", roundi(26 * hud_scale))
	_objective_description_label.clip_text = false
	_objective_description_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_objective_description_label.clip_text = true
	_objective_description_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_objective_description_label.custom_minimum_size.y = 24
	_objective_description_label.add_theme_font_override("font", ThemeDB.fallback_font)
	_objective_description_label.add_theme_font_size_override("font_size", roundi(18 * hud_scale))
	_objective_description_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_objective_description_label.add_theme_color_override("font_color", Color("#fff5dc"))
	objective_copy.add_child(_objective_description_label)
	_objective_label = _make_label("0 / 0", roundi(29 * hud_scale))
	_objective_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_objective_label.add_theme_font_size_override("font_size", roundi(25 * hud_scale))
	_objective_label.add_theme_font_override("font", ThemeDB.fallback_font)
	_objective_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_objective_label.add_theme_color_override("font_color", Color("#f4ce49"))
	objective_copy.add_child(_objective_label)
	_case_file_button = _make_story_action_button("CASE FILE", 180)
	_case_file_button.name = "CaseFileButton"
	_case_file_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_case_file_button.tooltip_text = "OPEN CASE FILE"
	_case_file_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_case_file_button.pressed.connect(_show_case_file)
	row.add_child(_case_file_button)
	_apply_hud_profile_style()


func _resolve_hud_profile(level_data: Dictionary) -> String:
	var hud_settings: Dictionary = level_data.get("hud", {})
	var metadata: Dictionary = level_data.get("metadata", {})
	var requested := str(hud_settings.get("profile", metadata.get("hud_profile", ""))).to_lower()
	if requested in ["investigation", "hazard", "rescue"]:
		return requested
	var objectives: Array = level_data.get("objectives", [])
	for objective_value in objectives:
		if typeof(objective_value) != TYPE_DICTIONARY:
			continue
		var kind := str(objective_value.get("type", "")).to_upper()
		if kind in ["DESTROY_OBSTACLES", "UNLOCK_DOORS", "DEFUSE_BOMBS", "CLEAR_ALL_JELLY"]:
			return "hazard"
		if kind in ["RESCUE_BABY", "SURVIVE"]:
			return "rescue"
	var obstacle_items: Array = level_data.get("obstacles", {}).get("items", [])
	if not obstacle_items.is_empty():
		return "hazard"
	return "investigation"


func _apply_hud_profile_style() -> void:
	var palette := {
		"investigation": [Color(0.025, 0.08, 0.105, 0.94), Color("#d6b66e")],
		"hazard": [Color(0.12, 0.055, 0.035, 0.96), Color("#ff9b45")],
		"rescue": [Color(0.11, 0.035, 0.065, 0.96), Color("#ff8eaa")],
	}
	var colors: Array = palette.get(_hud_profile, palette["investigation"])
	for panel in [_mission_panel, _status_panel]:
		if panel == null:
			continue
		var style := StyleBoxFlat.new()
		style.bg_color = colors[0]
		style.border_color = colors[1]
		style.set_border_width_all(2)
		style.set_corner_radius_all(18)
		style.set_content_margin_all(8)
		panel.add_theme_stylebox_override("panel", style)
	_apply_hud_profile_layout()


func _apply_hud_profile_layout() -> void:
	if _moves_label == null or _lives_label == null or _reward_label == null:
		return
	var scale_factor := clampf(get_viewport_rect().size.x / 720.0, 0.72, 1.0)
	var sizes := {
		"investigation": [Vector2(124, 94), Vector2(0, 46), Vector2(0, 46)],
		"hazard": [Vector2(144, 94), Vector2(0, 46), Vector2(0, 46)],
		"rescue": [Vector2(116, 88), Vector2(0, 46), Vector2(0, 46)]
	}
	var profile_sizes: Array = sizes.get(_hud_profile, sizes["investigation"])
	_moves_label.get_parent().get_parent().custom_minimum_size = profile_sizes[0] * scale_factor
	_lives_label.get_parent().get_parent().custom_minimum_size = profile_sizes[1] * scale_factor
	_reward_label.get_parent().get_parent().custom_minimum_size = profile_sizes[2] * scale_factor


func _make_compact_hud_panel(parent: Control, panel_name: String, text: String, minimum_size: Vector2, font_size: int, accent: Color) -> Label:
	var uses_generated_art := panel_name in ["MovesCounter", "CoinCounter", "LifeHearts", "StarReward", "LevelReward"]
	var panel: Control = Control.new() if uses_generated_art else PanelContainer.new()
	panel.name = panel_name
	panel.custom_minimum_size = minimum_size
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var content := Control.new()
	if uses_generated_art:
		panel.clip_contents = true
		var panel_art := TextureRect.new()
		panel_art.name = "PanelArt"
		var art_path := "res://assets/sprites/ui/hud/moves_counter_serif.png"
		match panel_name:
			"CoinCounter":
				art_path = "res://assets/sprites/ui/hud/coin_counter_serif.png"
			"LifeHearts":
				art_path = "res://assets/sprites/ui/hud/lives_counter_serif.png"
		panel_art.texture = _get_cropped_hud_art(panel_name, art_path)
		if panel_name in ["CoinCounter", "LifeHearts"]:
			panel_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			panel_art.stretch_mode = TextureRect.STRETCH_SCALE
		else:
			panel_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		panel_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		if panel_name not in ["CoinCounter", "LifeHearts"]:
			panel_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		panel_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_apply_hud_chroma_key(panel_art)
		panel.add_child(panel_art)
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#10283d")
		style.border_color = accent
		style.set_border_width_all(2)
		style.set_corner_radius_all(15)
		style.set_content_margin_all(4)
		(panel as PanelContainer).add_theme_stylebox_override("panel", style)
		content.custom_minimum_size = minimum_size - Vector2(8, 8)
	parent.add_child(panel)
	panel.add_child(content)
	var label := Label.new()
	label.name = "Value"
	label.text = text
	if uses_generated_art:
		match panel_name:
			"CoinCounter", "LifeHearts":
				label.anchor_left = 0.58
				label.anchor_right = 0.96
				label.anchor_top = 0.28
				label.anchor_bottom = 0.76
			"MovesCounter":
				# Center the live move value inside the white inset of moves_counter_serif.png.
				label.anchor_left = 0.45
				label.anchor_right = 0.99
				label.anchor_top = 0.40
				label.anchor_bottom = 0.75
			_:
				label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", DISPLAY_FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color("#fff5dc"))
	label.add_theme_color_override("font_shadow_color", Color("#14202c"))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)
	if uses_generated_art:
		match panel_name:
			"LifeHearts":
				label.add_theme_color_override("font_color", Color("#ffffff"))
				label.add_theme_color_override("font_outline_color", Color("#a51d4e"))
				label.add_theme_constant_override("outline_size", 2)
			"CoinCounter":
				label.add_theme_color_override("font_color", Color("#ffffff"))
				label.add_theme_color_override("font_outline_color", Color("#70420a"))
				label.add_theme_constant_override("outline_size", 2)
			_:
				label.add_theme_color_override("font_color", Color("#60401c"))
		label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	content.add_child(label)
	if panel_name == "CoinCounter":
		var shop_hitbox := Button.new()
		shop_hitbox.name = "OpenCoinShop"
		shop_hitbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		shop_hitbox.flat = true
		shop_hitbox.tooltip_text = "Coin shop: lives, boosters and Google Play coin packs"
		shop_hitbox.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		shop_hitbox.pressed.connect(_open_coin_shop)
		content.add_child(shop_hitbox)
	return label


func _get_cropped_hud_art(panel_name: String, path: String) -> Texture2D:
	var source := _load_hud_asset(path)
	if source == null:
		return null
	if path.begins_with("res://assets/sprites/ui/hud/"):
		return source
	var regions := {"StarReward": Rect2(250, 345, 1420, 570)}
	if not regions.has(panel_name):
		return source
	var cropped := AtlasTexture.new()
	cropped.atlas = source
	cropped.region = regions[panel_name]
	return cropped


func _apply_hud_chroma_key(target: TextureRect) -> void:
	var chroma := Shader.new()
	chroma.code = "shader_type canvas_item;\nuniform vec3 key_color = vec3(1.0, 0.0, 1.0);\nvoid fragment() { vec4 c = texture(TEXTURE, UV) * COLOR; if (distance(c.rgb, key_color) < 0.16) { discard; } COLOR = c; }"
	var material := ShaderMaterial.new()
	material.shader = chroma
	target.material = material


func _build_moves_panel(parent: Control, ui_scale: float) -> Label:
	return _make_compact_hud_panel(parent, "MovesCounter", "30", Vector2(124, 94) * ui_scale, roundi(31 * ui_scale), Color("#38c8e5"))


func _build_objective_panel(parent: Control, ui_scale: float) -> Label:
	var panel := Control.new()
	panel.name = "ObjectiveCard"
	panel.custom_minimum_size = Vector2(150, 88) * ui_scale
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.clip_contents = true
	parent.add_child(panel)
	var objective_body := PanelContainer.new()
	objective_body.position = Vector2(4, 42) * ui_scale
	objective_body.size = Vector2(142, 44) * ui_scale
	var body_style := StyleBoxFlat.new()
	body_style.bg_color = Color("#512c7d")
	body_style.border_color = Color("#e2bf72")
	body_style.set_border_width_all(maxi(1, roundi(2 * ui_scale)))
	body_style.set_corner_radius_all(roundi(11 * ui_scale))
	objective_body.add_theme_stylebox_override("panel", body_style)
	panel.add_child(objective_body)
	var title_art := TextureRect.new()
	title_art.name = "ObjectiveTitleArt"
	title_art.texture = _load_hud_asset("res://assets/sprites/ui/hud/objective_title.png")
	title_art.position = Vector2.ZERO
	title_art.size = Vector2(150, 48) * ui_scale
	title_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	title_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(title_art)
	_objective_label = _make_label("0 / 10", roundi(27 * ui_scale))
	_objective_label.position = Vector2(34, 54) * ui_scale
	_objective_label.size = Vector2(108, 24) * ui_scale
	_objective_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(_objective_label)
	_blocker_label = _make_label("", roundi(13 * ui_scale))
	_blocker_label.position = Vector2(0, 78) * ui_scale
	_blocker_label.size = Vector2(150, 12) * ui_scale
	_blocker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_blocker_label.add_theme_color_override("font_color", Color("#ffe279"))
	panel.add_child(_blocker_label)
	return _objective_label


func _set_objective_icon(target: String) -> void:
	if _objective_label == null:
		return
	var panel := _objective_label.get_parent() as Control
	var previous := panel.get_node_or_null("ObjectiveIcon")
	if previous != null:
		previous.queue_free()
	var icon := TextureRect.new()
	icon.name = "ObjectiveIcon"
	icon.size = Vector2(26, 26) * clampf(panel.custom_minimum_size.x / 150.0, 0.88, 1.0)
	icon.position = Vector2(7, 55) * clampf(panel.custom_minimum_size.x / 150.0, 0.88, 1.0)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = ResourceManager.load_texture(_objective_icon_path(target))
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(icon)


func _load_hud_asset(path: String) -> Texture2D:
	return ResourceManager.load_texture(path)


func _build_booster_dock(parent: CanvasLayer) -> void:
	var dock := PanelContainer.new()
	dock.name = "BoosterDock"
	dock.anchor_left = 0.025
	dock.anchor_right = 0.975
	dock.anchor_top = 0.0
	dock.anchor_bottom = 0.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.055, 0.08, 0.92)
	style.border_color = Color("#e3c275")
	style.set_border_width_all(2)
	style.set_corner_radius_all(24)
	style.set_content_margin_all(6)
	dock.add_theme_stylebox_override("panel", style)
	parent.add_child(dock)
	var booster_row := HBoxContainer.new()
	booster_row.alignment = BoxContainer.ALIGNMENT_CENTER
	booster_row.add_theme_constant_override("separation", 12)
	dock.add_child(booster_row)
	_booster_dock = dock
	var icon_paths := {
		"rocket": "res://assets/sprites/powerups/rocket_powerup_icon.jpeg",
		"bomb": "res://assets/sprites/powerups/bomb_powerup_icon.jpeg",
		"thunder": "res://assets/sprites/powerups/thunder_powerup_icon.jpeg",
		"ethan": "res://assets/sprites/characters/ethan_portrait_cutout.png"
	}
	for kind in ["rocket", "bomb", "thunder", "ethan"]:
		var wrapper := VBoxContainer.new()
		wrapper.alignment = BoxContainer.ALIGNMENT_CENTER
		wrapper.add_theme_constant_override("separation", 0)
		booster_row.add_child(wrapper)
		var button := TextureButton.new()
		button.name = "%sPowerup" % kind.capitalize()
		button.ignore_texture_size = true
		button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		button.custom_minimum_size = Vector2(96, 88)
		button.texture_normal = ResourceManager.load_texture(icon_paths[kind])
		button.texture_hover = button.texture_normal
		button.texture_pressed = button.texture_normal
		button.pressed.connect(_on_booster_pressed.bind(kind))
		wrapper.add_child(button)
		var name_label := _make_label(kind.to_upper(), 14)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		wrapper.add_child(name_label)
		var count_label := _make_label("0", 26)
		count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		wrapper.add_child(count_label)
		_booster_buttons[kind] = {"button": button, "count": count_label}
	dock.show()
	_layout_play_area()
	if not get_viewport().size_changed.is_connected(_layout_play_area):
		get_viewport().size_changed.connect(_layout_play_area)


func _layout_play_area() -> void:
	if _booster_dock == null:
		return
	var viewport_size := get_viewport_rect().size
	var dock_top := viewport_size.y - 204.0
	_booster_dock.offset_top = dock_top
	_booster_dock.offset_bottom = dock_top + 180.0
	if _board != null:
		var board_height := _board.get_height() * _board.get_tile_size()
		_board.set_layout_y(244.0 + maxf(0.0, viewport_size.y - 460.0 - board_height) * 0.5)


func _build_bottom_navigation(parent: Control, bottom_inset: float = 0.0) -> void:
	var bar := PanelContainer.new()
	bar.name = "BottomNavigation"
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -158 - bottom_inset
	bar.offset_bottom = -16 - bottom_inset
	bar.offset_left = 18
	bar.offset_right = -18
	bar.add_theme_stylebox_override("panel", MobileGameUI.style(Color("#fff0f7"), 30))
	parent.add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_theme_constant_override("margin_left", 6)
	row.add_theme_constant_override("margin_right", 6)
	bar.add_child(row)
	var actions := [
		["Map", "MAP", "res://assets/sprites/ui/icons/nav_map.svg", func(): _navigate_bottom_tab("map")],
		["Rewards", "ACTIVITY", "res://assets/sprites/ui/icons/nav_rewards.svg", func(): _navigate_bottom_tab("rewards")],
		["Shop", "SHOP", "res://assets/sprites/ui/icons/nav_shop.svg", func(): _navigate_bottom_tab("shop")],
		["Account", "ACCOUNT", "res://assets/sprites/ui/icons/nav_account.svg", func(): _navigate_bottom_tab("account")]
	]
	for action in actions:
		var tab := Button.new()
		tab.name = str(action[0]) + "Tab"
		tab.custom_minimum_size = Vector2(92, 112)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.add_theme_stylebox_override("normal", MobileGameUI.style(Color("#fff0f7"), 22))
		tab.add_theme_stylebox_override("hover", MobileGameUI.style(Color("#ffe0ef"), 22))
		tab.add_theme_stylebox_override("pressed", MobileGameUI.style(Color("#f7c1dc"), 22))
		tab.add_theme_stylebox_override("focus", MobileGameUI.style(Color("#fff0f7"), 22))
		tab.add_theme_color_override("font_color", Color("#56344b"))
		tab.text = ""
		var contents := VBoxContainer.new()
		contents.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		contents.mouse_filter = Control.MOUSE_FILTER_IGNORE
		contents.alignment = BoxContainer.ALIGNMENT_CENTER
		contents.add_theme_constant_override("separation", 0)
		tab.add_child(contents)
		var icon := TextureRect.new()
		icon.texture = ResourceManager.load_texture(str(action[2]))
		icon.custom_minimum_size = Vector2(48, 56)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		contents.add_child(icon)
		var caption := MobileGameUI.label(contents, str(action[1]), 20, Color("#56344b"))
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var callback: Callable = action[3]
		tab.pressed.connect(func(): SignalBus.play_sfx.emit("ui_click"))
		tab.pressed.connect(callback)
		row.add_child(tab)


func _navigate_bottom_tab(destination: String) -> void:
	if destination != "account" and is_instance_valid(_account_panel):
		_account_panel.hide_for_navigation()
	for hub in find_children("*", "SocialHub", false, false):
		hub.queue_free()
	if destination != "rewards" and is_instance_valid(_daily_rewards_layer):
		_close_daily_rewards()
	if destination != "shop" and is_instance_valid(_coin_shop._layer):
		_coin_shop.close_for_navigation()
	match destination:
		"map":
			if is_instance_valid(_campaign_map):
				_campaign_map.scroll_to_level(_highest_unlocked_level)
			else:
				_show_campaign_map(_current_route_id)
		"rewards":
			_show_daily_rewards()
		"shop":
			_coin_shop.open(self)
		"account":
			_account_panel.show_account()


func _open_navigation_map() -> void:
	_navigate_bottom_tab("map")


func _make_texture_button(name: String, button_size: Vector2, folder: String = "buttons") -> TextureButton:
	var button := TextureButton.new()
	button.name = name.capitalize() + "Button"
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	button.custom_minimum_size = button_size
	button.texture_normal = ResourceManager.load_texture("res://assets/sprites/ui/%s/%s_normal.png" % [folder, name])
	button.texture_hover = ResourceManager.load_texture("res://assets/sprites/ui/%s/%s_hover.png" % [folder, name])
	button.texture_pressed = ResourceManager.load_texture("res://assets/sprites/ui/%s/%s_pressed.png" % [folder, name])
	button.pressed.connect(_play_ui_click)
	return button


func _show_pause_menu(force_pause: bool = false) -> void:
	if _pause_layer != null or _result_in_progress or _victory_animating:
		return
	SignalBus.play_sfx.emit("case_open")
	if not force_pause and _tutorial_active and _tutorial_action != "pause":
		return
	_restore_tutorial_after_pause = force_pause and _tutorial_overlay != null and _tutorial_overlay.visible
	if _restore_tutorial_after_pause:
		_tutorial_overlay.hide()
	if _board != null:
		_board.cancel_pointer_gesture()
	if _tutorial_active and not force_pause:
		_tutorial_pause_open = true
		_tutorial_action = "pause_open"
		if _tutorial_overlay != null:
			_tutorial_overlay.hide_tip()
	get_tree().paused = true
	_pause_layer = CanvasLayer.new()
	_wire_screen_audio(_pause_layer)
	_pause_layer.name = "PauseMenuLayer"
	_pause_layer.layer = 12
	_pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_pause_layer)
	var veil := ColorRect.new()
	veil.color = Color(0.12, 0.075, 0.035, 0.78)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_layer.add_child(veil)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.add_child(center)
	var frame := MobileGameUI.card(center, Color("#eef4ff"))
	frame.custom_minimum_size.x = minf(660.0, get_viewport_rect().size.x - 40)
	var actions := MobileGameUI.column(frame, 16)
	MobileGameUI.label(actions, "INVESTIGATION PAUSED", 42)
	if _tutorial_active:
		MobileGameUI.label(actions, "Resume the search or review your case file.", 32)
	var resume := _make_menu_button("RESUME")
	resume.pressed.connect(_close_pause_menu)
	actions.add_child(resume)
	var case_file := _make_menu_button("CASE FILE")
	case_file.pressed.connect(_show_case_file)
	actions.add_child(case_file)
	var settings := _make_menu_button("SETTINGS")
	settings.pressed.connect(_show_settings_popup)
	actions.add_child(settings)
	var map_button := _make_menu_button("INVESTIGATION MAP")
	map_button.pressed.connect(_return_from_activity_to_map)
	actions.add_child(map_button)
	var title := _make_menu_button("RETURN TO TITLE")
	title.pressed.connect(_return_to_title)
	actions.add_child(title)
	MobileGameUI.button(actions, "CLOSE GAME", _request_exit, MobileGameUI.PURPLE)


func _request_exit() -> void:
	var purchases := get_node_or_null("/root/CoinPurchases")
	if purchases != null and purchases.processing_purchase():
		return
	var dialog := ConfirmationDialog.new()
	dialog.name = "CloseGameConfirmation"
	dialog.title = "CLOSE SAVE THE BABY?"
	dialog.dialog_text = "Completed levels and earned rewards are saved. An unfinished match will restart."
	dialog.ok_button_text = "CLOSE GAME"
	dialog.cancel_button_text = "KEEP PLAYING"
	dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	_prepare_dialog(dialog)
	add_child(dialog)
	MobileGameUI.add_press_feedback(dialog.get_ok_button())
	MobileGameUI.add_press_feedback(dialog.get_cancel_button())
	dialog.confirmed.connect(func():
		_persist_campaign_progress()
		get_tree().quit())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered_clamped(Vector2i(620, 300))


func _make_menu_button(caption: String) -> Button:
	return MobileGameUI.button(null, caption, Callable())


func _make_parchment_panel_style(horizontal_margin: float, vertical_margin: float) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = ResourceManager.load_texture("res://assets/sprites/ui/wooden_dialogue_panel_cutout.png")
	style.texture_margin_left = 150
	style.texture_margin_right = 150
	style.texture_margin_top = 140
	style.texture_margin_bottom = 140
	style.content_margin_left = horizontal_margin
	style.content_margin_right = horizontal_margin
	style.content_margin_top = vertical_margin
	style.content_margin_bottom = vertical_margin
	return style


func _make_parchment_sheet_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#f5e8ca")
	style.border_color = Color("#b58a52")
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(18)
	return style


func _apply_parchment_text(parent: Node) -> void:
	for label in parent.find_children("*", "Label", true, false):
		label.add_theme_color_override("font_color", Color("#56351f"))
		label.add_theme_color_override("font_outline_color", Color("#f4e2bd"))
		label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
		label.add_theme_constant_override("outline_size", 1)


func _play_ui_click() -> void:
	SignalBus.play_sfx.emit("ui_click")


func _play_ui_confirm() -> void:
	SignalBus.play_sfx.emit("ui_confirm")


func _close_pause_menu() -> void:
	get_tree().paused = false
	if _restore_tutorial_after_pause and _tutorial_overlay != null:
		_tutorial_overlay.show()
	_restore_tutorial_after_pause = false
	var audio_manager := get_node_or_null("Managers/AudioManager")
	if audio_manager != null:
		audio_manager.resume_music()
	if _pause_layer != null:
		_pause_layer.queue_free()
	_pause_layer = null
	if _tutorial_pause_open:
		_tutorial_pause_open = false
		_tutorial_action = "field_guide"
		if _board != null:
			_board.lock()
		_refresh_tutorial_controls()
		_show_tutorial_tip(
			"Amara's case file explains each piece of evidence. Open it before you continue the search.",
			_button_screen_rect(_case_file_button),
			"DAVID",
			"res://assets/sprites/characters/david_portrait_v2.png"
		)


func _show_case_file() -> void:
	if _case_file_layer != null or (_tutorial_active and _tutorial_action != "field_guide" and not is_instance_valid(_portrait_layer) and not is_instance_valid(_daily_rewards_layer)):
		return
	SignalBus.play_sfx.emit("case_open")
	if _idle_hint_timer != null:
		_idle_hint_timer.stop()
	if _tutorial_overlay != null:
		_tutorial_overlay.hide_tip()
	_case_file_was_board_locked = _board != null and _board.is_locked()
	if _board != null:
		_board.cancel_booster_mode()
		_board.clear_required_swap()
		_board.lock()
	_case_file_layer = CanvasLayer.new()
	_wire_screen_audio(_case_file_layer)
	_case_file_layer.name = "EvidenceCaseFile"
	_case_file_layer.layer = 20
	_case_file_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_case_file_layer)
	var veil := ColorRect.new()
	veil.color = Color(0.12, 0.08, 0.04, 0.78)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_case_file_layer.add_child(veil)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.add_child(center)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(minf(650.0, get_viewport_rect().size.x * 0.92), minf(1000.0, get_viewport_rect().size.y * 0.88))
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color("#fff8e8")
	card_style.border_color = Color("#c79b55")
	card_style.set_border_width_all(3)
	card_style.set_corner_radius_all(26)
	card_style.set_content_margin_all(24)
	card_style.shadow_color = Color(0, 0, 0, 0.58)
	card_style.shadow_size = 16
	card.add_theme_stylebox_override("panel", card_style)
	center.add_child(card)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 16)
	card.add_child(layout)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10)
	scroll.add_child(content)
	var intro := HBoxContainer.new()
	intro.add_theme_constant_override("separation", 18)
	content.add_child(intro)
	var amara := TextureRect.new()
	amara.custom_minimum_size = Vector2(128, 144)
	amara.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	amara.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	amara.texture = ResourceManager.load_portrait("res://assets/sprites/characters/amara_and_ethan_portrait_cutout.png")
	intro.add_child(amara)
	var intro_copy := VBoxContainer.new()
	intro_copy.alignment = BoxContainer.ALIGNMENT_CENTER
	intro_copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intro.add_child(intro_copy)
	var title := _make_label("AMARA'S CASE FILE", 38)
	intro_copy.add_child(title)
	var explanation := _make_label("Your discovered skills and decisions. Open a card to review exactly what you learned.", 32)
	explanation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro_copy.add_child(explanation)
	if not _case_file_obstacle.is_empty():
		var obstacle_help := _make_label("%s\n%s" % [_case_file_obstacle.title, _case_file_obstacle.requirement], 32)
		obstacle_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(obstacle_help)
	var canon := JsonLoader.load_file("res://configs/story_canon.json")
	_add_case_card(content,"AMARA, ETHAN AND DAVID","The family behind the search",str(canon.get("summary","")),"res://assets/sprites/characters/amara_and_ethan_portrait_cutout.png")
	var latest: Dictionary = _campaign_progress.get_value("story_progress","latest",{})
	if not latest.is_empty():
		_add_case_card(content,str(latest.get("title","The search so far")),"Latest verified lead",str(latest.get("summary","")),"res://assets/sprites/props/evidence_briefcase.jpeg")
	var discovered := CaseJournal.entries(_campaign_progress)
	if discovered.is_empty():
		var empty := _make_label("David's instructions will appear here as you uncover them. Read a lesson or practise a new skill to add it to this file.", 32)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(empty)
	else:
		content.add_child(_make_label("SKILLS YOU HAVE UNCOVERED", 34))
		for entry in discovered:
			var pages: Array = entry["facts"].values()
			_add_case_card(content, str(entry["title"]), "Discovered in level %d" % int(entry["level"]), "\n".join(pages), str(entry["illustration"]))
	var decisions: Dictionary = _campaign_progress.get_value("story_choices", "history", {})
	if not decisions.is_empty(): content.add_child(_make_label("YOUR STORY DECISIONS", 34))
	for story_id in decisions:
		var decision: Dictionary = Serial.resolve_choice(str(story_id),str(decisions[story_id].get("id","alone")))
		_add_case_card(content, str(decision.get("label", "Decision")), "Story decision | " + str(story_id), str(decision.get("response", "")), "res://assets/sprites/props/evidence_briefcase.jpeg")
	for case_label in content.find_children("*", "Label", true, false):
		case_label.add_theme_color_override("font_color", Color("#4b3424"))
		case_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
		case_label.add_theme_color_override("font_outline_color", Color("#f3e7ca"))
	var close := _make_story_action_button("BACK TO SEARCH", 400)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(_close_case_file)
	layout.add_child(close)
	card.modulate.a = 0.0
	var entrance := create_tween()
	entrance.tween_property(card, "modulate:a", 1.0, 0.2)


func _close_case_file() -> void:
	SignalBus.play_sfx.emit("case_close")
	if _case_file_layer != null and is_instance_valid(_case_file_layer):
		_case_file_layer.queue_free()
	_case_file_layer = null
	if _tutorial_active and _tutorial_action == "field_guide":
		_finish_tutorial()
	elif _board != null and not _case_file_was_board_locked:
		_board.unlock()
	_reset_idle_hint_timer()


func _toggle_audio_bus(button: Button, kind: String) -> void:
	var audio_manager := get_node_or_null("Managers/AudioManager")
	if audio_manager == null:
		return
	if kind == "music":
		audio_manager.set_music_enabled(not audio_manager.is_music_enabled())
		button.text = "MUSIC: ON" if audio_manager.is_music_enabled() else "MUSIC: OFF"
	else:
		audio_manager.set_sfx_enabled(not audio_manager.is_sfx_enabled())
		button.text = "SOUND FX: ON" if audio_manager.is_sfx_enabled() else "SOUND FX: OFF"


func _show_settings_popup() -> void:
	_show_audio_settings(_pause_layer)


func _show_gameplay_audio_settings() -> void:
	if _tutorial_active and _tutorial_action != "settings":
		return
	_show_audio_settings(get_node_or_null("HUD"))


func _prepare_dialog(dialog: AcceptDialog) -> void:
	# Paper dialogs need their own readable defaults, including controls added later.
	var paper_theme := Theme.new()
	paper_theme.default_font = DISPLAY_FONT
	for control_type in ["Label", "Button", "CheckButton", "CheckBox"]:
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			paper_theme.set_color(state, control_type, Color("#4b3424"))
	paper_theme.set_color("default_color", "RichTextLabel", Color("#4b3424"))
	dialog.theme = paper_theme
	dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	dialog.dialog_autowrap = true
	dialog.borderless = true
	dialog.transparent_bg = true
	dialog.add_theme_constant_override("buttons_min_width", 200)
	dialog.add_theme_constant_override("buttons_min_height", 92)
	dialog.add_theme_constant_override("buttons_separation", 18)
	dialog.about_to_popup.connect(func(): SignalBus.play_sfx.emit("case_open"))
	dialog.visibility_changed.connect(func():
		if not dialog.visible: SignalBus.play_sfx.emit("case_close"))
	dialog.tree_exiting.connect(func():
		if dialog.visible: SignalBus.play_sfx.emit("case_close"))
	dialog.about_to_popup.connect(func():
		if not dialog.has_meta("custom_heading"):
			dialog.dialog_text = dialog.title.to_upper() + ("\n\n" + dialog.dialog_text if not dialog.dialog_text.is_empty() else "")
	, CONNECT_ONE_SHOT)
	dialog.add_theme_font_override("title_font", DISPLAY_FONT)
	dialog.add_theme_font_size_override("title_font_size", 36)
	dialog.add_theme_constant_override("title_height", 48)
	dialog.add_theme_color_override("title_color", Color("#80502b"))
	var border := StyleBoxFlat.new()
	border.bg_color = Color("#f3e7ca")
	border.border_color = Color("#c79b55")
	border.set_border_width_all(2)
	border.set_corner_radius_all(18)
	border.content_margin_top = 14 if dialog.has_meta("custom_heading") else 48
	border.content_margin_left = 12
	border.content_margin_right = 12
	border.content_margin_bottom = 12
	dialog.add_theme_stylebox_override("embedded_border", border)
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("#fff8e8")
	panel.border_color = Color("#c79b55")
	panel.set_border_width_all(2)
	panel.set_corner_radius_all(20)
	panel.set_content_margin_all(24)
	panel.content_margin_top = 18 if dialog.has_meta("custom_heading") else 24
	dialog.add_theme_stylebox_override("panel", panel)
	var label := dialog.get_label()
	label.add_theme_font_override("font", DISPLAY_FONT)
	label.add_theme_font_size_override("font_size", 28)
	label.add_theme_color_override("font_color", Color("#4b3424"))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var buttons: Array[Button] = [dialog.get_ok_button()]
	if dialog is ConfirmationDialog:
		buttons.append(dialog.get_cancel_button())
	for extra in dialog.find_children("*", "Button", true, false):
		if not buttons.has(extra): buttons.append(extra)
	for button in buttons:
		button.custom_minimum_size = Vector2(200, 92)
		button.add_theme_font_size_override("font_size", 26)
		button.add_theme_font_override("font", DISPLAY_FONT)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(state, Color("#4b2d1a"))
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#d8b77b")
		style.border_color = Color("#8b572b")
		style.set_border_width_all(2)
		style.set_corner_radius_all(14)
		style.set_content_margin_all(12)
		button.add_theme_stylebox_override("normal", style)
		var hover := style.duplicate() as StyleBoxFlat
		hover.bg_color = Color("#ead09b")
		button.add_theme_stylebox_override("hover", hover)
		button.add_theme_stylebox_override("pressed", style)
		var disabled := style.duplicate() as StyleBoxFlat
		disabled.bg_color = Color("#e9dfca")
		disabled.border_color = Color("#cbb994")
		button.add_theme_stylebox_override("disabled", disabled)
		button.add_theme_color_override("font_disabled_color", Color("#75634d"))


func _show_audio_settings(parent_layer: Node) -> void:
	var audio_manager := get_node_or_null("Managers/AudioManager")
	if audio_manager == null or parent_layer == null:
		return
	var popup := AcceptDialog.new()
	popup.name = "AudioSettings"
	popup.set_meta("custom_heading", true)
	popup.title = "AUDIO SETTINGS"
	popup.ok_button_text = "DONE"
	_prepare_dialog(popup)
	popup.get_label().hide()
	popup.process_mode = Node.PROCESS_MODE_ALWAYS
	parent_layer.add_child(popup)
	if _tutorial_active and _tutorial_action == "settings" and _tutorial_overlay != null:
		_tutorial_overlay.hide_tip()
	var settings := VBoxContainer.new()
	settings.custom_minimum_size = Vector2(minf(590.0, get_viewport_rect().size.x - 100), 0)
	settings.add_theme_constant_override("separation", 12)
	var heading := _make_label("SETTINGS", 40)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_color_override("font_color", Color("#80502b"))
	heading.add_theme_color_override("font_outline_color", Color("#f4e2bd"))
	settings.add_child(heading)
	for preference in ["hints", "tutorials"]:
		var guidance_row := HBoxContainer.new()
		guidance_row.add_theme_constant_override("separation", 12)
		settings.add_child(guidance_row)
		var guidance_label := Label.new()
		guidance_label.name = "HintsLabel" if preference == "hints" else "TutorialsLabel"
		guidance_label.text = "Move hints" if preference == "hints" else "Tutorials"
		guidance_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		guidance_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		guidance_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		guidance_label.add_theme_font_size_override("font_size", 30)
		guidance_label.add_theme_color_override("font_color", Color("#4b3424"))
		guidance_row.add_child(guidance_label)
		var toggle := CheckButton.new()
		toggle.name = "HintsEnabled" if preference == "hints" else "TutorialsEnabled"
		toggle.custom_minimum_size = Vector2(150, 92)
		toggle.size_flags_horizontal = Control.SIZE_SHRINK_END
		toggle.add_theme_font_size_override("font_size", 30)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
			toggle.add_theme_color_override(state, Color("#4b3424"))
		toggle.button_pressed = _guidance_enabled(preference)
		toggle.text = "ON" if toggle.button_pressed else "OFF"
		toggle.tooltip_text = "Enable move hints" if preference == "hints" else "Enable tutorials"
		toggle.toggled.connect(_set_guidance_enabled.bind(preference, toggle))
		guidance_row.add_child(toggle)
	var help_note := _make_label("Choose the help you want. You can turn either option back on here at any time.", 22)
	help_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help_note.add_theme_color_override("font_color", Color("#4b3424"))
	settings.add_child(help_note)
	for bus_kind in ["music", "sfx"]:
		var volume_label := Label.new()
		volume_label.add_theme_font_override("font", DISPLAY_FONT)
		volume_label.add_theme_font_size_override("font_size", 32)
		volume_label.add_theme_color_override("font_color", Color("#4b3424"))
		volume_label.text = "Background music" if bus_kind == "music" else "Sound effects"
		settings.add_child(volume_label)
		var volume := HSlider.new()
		volume.name = "MusicVolume" if bus_kind == "music" else "EffectsVolume"
		volume.min_value = 0.0
		volume.max_value = 1.0
		volume.step = 0.01
		volume.custom_minimum_size.y = 92
		volume.value = audio_manager.get_music_volume() if bus_kind == "music" else audio_manager.get_sfx_volume()
		volume.value_changed.connect(_set_audio_volume.bind(bus_kind))
		settings.add_child(volume)
		var enabled := CheckButton.new()
		enabled.custom_minimum_size.y = 92
		enabled.add_theme_font_size_override("font_size", 32)
		enabled.add_theme_font_override("font", DISPLAY_FONT)
		enabled.add_theme_color_override("font_color", Color("#4b3424"))
		enabled.add_theme_color_override("font_hover_color", Color("#4b3424"))
		enabled.add_theme_color_override("font_pressed_color", Color("#4b3424"))
		enabled.add_theme_color_override("font_focus_color", Color("#4b3424"))
		enabled.name = "MusicEnabled" if bus_kind == "music" else "EffectsEnabled"
		enabled.custom_minimum_size.y = 92
		enabled.button_pressed = audio_manager.is_music_enabled() if bus_kind == "music" else audio_manager.is_sfx_enabled()
		enabled.text = "Enabled" if enabled.button_pressed else "Disabled"
		enabled.toggled.connect(_set_audio_enabled.bind(bus_kind, enabled))
		settings.add_child(enabled)
	var legal_links := VBoxContainer.new()
	legal_links.add_theme_constant_override("separation", 10)
	for legal_page in [
		{"title": "TERMS AND CONDITIONS", "path": "res://legal/terms_and_conditions.md"}
	]:
		var legal_button := _make_menu_button(str(legal_page["title"]))
		legal_button.custom_minimum_size = Vector2(0, 92)
		legal_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		legal_button.add_theme_font_size_override("font_size", 32)
		legal_button.pressed.connect(_show_legal_document.bind(popup, str(legal_page["title"]), str(legal_page["path"])))
		legal_links.add_child(legal_button)
	settings.add_child(legal_links)
	var account_button := _make_menu_button("ACCOUNT & COINS")
	account_button.disabled = _launch_layer == null and _campaign_layer == null
	account_button.tooltip_text = "Available from the title screen or campaign map."
	account_button.pressed.connect(func():
		popup.hide()
		popup.queue_free()
		_account_panel.show_account.call_deferred())
	settings.add_child(account_button)
	var ad_provider := get_node_or_null("/root/AdProvider")
	if ad_provider != null and ad_provider.privacy_options_required():
		var ad_privacy := _make_menu_button("AD PRIVACY OPTIONS")
		ad_privacy.pressed.connect(ad_provider.show_privacy_options)
		settings.add_child(ad_privacy)
	var settings_scroll := ScrollContainer.new()
	settings_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	settings_scroll.custom_minimum_size = Vector2(settings.custom_minimum_size.x, minf(820, get_viewport_rect().size.y - 250))
	settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_scroll.add_child(settings)
	popup.add_child(settings_scroll)
	var privacy_button := popup.add_button("PRIVACY POLICY", false, "privacy_policy")
	privacy_button.name = "PrivacyPolicyShortcut"
	privacy_button.add_theme_font_size_override("font_size", 26)
	for state in ["normal", "hover", "pressed", "focus"]:
		privacy_button.add_theme_stylebox_override(state, popup.get_ok_button().get_theme_stylebox(state))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		privacy_button.add_theme_color_override(state, Color("#4b3424"))
	privacy_button.pressed.connect(_show_legal_document.bind(popup, "PRIVACY POLICY", "res://legal/privacy_policy.md"))
	if _tutorial_active and _tutorial_action == "settings":
		popup.confirmed.connect(_on_tutorial_settings_confirmed, CONNECT_ONE_SHOT)
	popup.confirmed.connect(popup.queue_free, CONNECT_ONE_SHOT)
	popup.canceled.connect(popup.queue_free, CONNECT_ONE_SHOT)
	popup.popup_centered_clamped(Vector2i(mini(680, int(get_viewport_rect().size.x * 0.95)), int(get_viewport_rect().size.y - 80)))


func _guidance_enabled(preference: String) -> bool:
	return bool(_campaign_progress.get_value("preferences", preference, true))


func _set_guidance_enabled(enabled: bool, preference: String, toggle: CheckButton) -> void:
	_campaign_progress.set_value("preferences", preference, enabled)
	toggle.text = "ON" if enabled else "OFF"
	_persist_campaign_progress()
	if preference == "hints":
		_reset_idle_hint_timer()
	elif not enabled:
		_academy_pending_level = {}
		_academy_lesson_id = ""
		if _tutorial_overlay != null: _tutorial_overlay.hide_tip()
		if _board != null and _board.is_locked() and ["guided_swap", "activate_special", "booster_resolving"].has(_tutorial_action):
			_tutorial_skip_pending = true
		else:
			_finish_tutorial()


func _show_help_settings() -> void:
	_show_audio_settings(get_node_or_null("HUD"))


func _show_legal_document(parent_layer: Node, title: String, path: String) -> void:
	if parent_layer == null:
		return
	var markdown := FileAccess.get_file_as_string(path)
	if markdown.is_empty():
		DebugLogger.warning("Game: Could not load legal document -> " + path)
		return
	var viewport_size := get_viewport_rect().size
	var popup := AcceptDialog.new()
	popup.title = title
	popup.name = "PrivacyPolicyDialog" if path.ends_with("privacy_policy.md") else "TermsDialog"
	popup.set_meta("custom_heading", true)
	popup.ok_button_text = "CLOSE"
	var online_url := "https://sbi.globalcreest.com/save-the-baby/privacy-policy" if path.ends_with("privacy_policy.md") else "https://sbi.globalcreest.com/save-the-baby/terms-and-conditions"
	popup.add_button("OPEN WEB PAGE", true, "open_legal_page")
	popup.custom_action.connect(func(action: String):
		if action == "open_legal_page":
			OS.shell_open(online_url)
	)
	popup.process_mode = Node.PROCESS_MODE_ALWAYS
	_prepare_dialog(popup)
	popup.get_label().hide()
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	var heading := Label.new()
	heading.text = title
	heading.add_theme_font_size_override("font_size", 30)
	heading.add_theme_color_override("font_color", Color("#4b3424"))
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(heading)
	var body := RichTextLabel.new()
	body.name = "LegalDocumentBody"
	body.bbcode_enabled = false
	body.text = _legal_markdown_to_plain_text(markdown)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.scroll_active = true
	body.custom_minimum_size = Vector2(minf(500.0, viewport_size.x * 0.78), minf(520.0, viewport_size.y * 0.52))
	body.add_theme_color_override("default_color", Color("#4b3424"))
	body.add_theme_font_size_override("normal_font_size", 26)
	content.add_child(body)
	popup.add_child(content)
	parent_layer.add_child(popup)
	popup.confirmed.connect(popup.queue_free, CONNECT_ONE_SHOT)
	popup.canceled.connect(popup.queue_free, CONNECT_ONE_SHOT)
	popup.popup_centered_clamped(Vector2i(mini(580, int(viewport_size.x * 0.9)), mini(760, int(viewport_size.y * 0.82))))


func _legal_markdown_to_plain_text(markdown: String) -> String:
	var lines := PackedStringArray()
	for raw_line in markdown.split("\n"):
		var line := str(raw_line).strip_edges()
		while line.begins_with("#"):
			line = line.substr(1).strip_edges()
		if line.begins_with("- "):
			line = String.chr(0x2022) + " " + line.substr(2)
		line = line.replace("**", "")
		lines.append(line)
	return "\n".join(lines)


func _on_tutorial_settings_confirmed() -> void:
	if not _tutorial_active or _tutorial_action != "settings":
		return
	_tutorial_action = "pause"
	_refresh_tutorial_controls()
	_show_tutorial_tip(
		"Music and sound effects each have separate controls. The gear also opens the pause menu so you can resume or leave the investigation.",
		_button_screen_rect(_pause_button),
		"DAVID",
		"res://assets/sprites/characters/david_portrait_v2.png"
	)


func _set_audio_volume(value: float, kind: String) -> void:
	var audio_manager := get_node_or_null("Managers/AudioManager")
	if audio_manager == null:
		return
	if kind == "music":
		audio_manager.set_music_volume(value)
	else:
		audio_manager.set_sfx_volume(value)


func _set_audio_enabled(enabled: bool, kind: String, indicator: CheckButton) -> void:
	var audio_manager := get_node_or_null("Managers/AudioManager")
	if audio_manager == null:
		return
	indicator.text = "Enabled" if enabled else "Disabled"
	if kind == "music":
		audio_manager.set_music_enabled(enabled)
	else:
		audio_manager.set_sfx_enabled(enabled)


func _return_to_title() -> void:
	SignalBus.play_sfx.emit("ui_back")
	SignalBus.stop_music.emit()
	get_tree().paused = false
	get_tree().reload_current_scene()


func _make_label(value: String, font_size: int) -> Label:
	font_size = maxi(20, font_size)
	var label := Label.new()
	label.text = value
	label.add_theme_color_override("font_color", Color("#fff3d5"))
	label.add_theme_color_override("font_shadow_color", Color("#102238"))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.add_theme_color_override("font_outline_color", Color("#182538"))
	label.add_theme_constant_override("outline_size", 2)
	label.add_theme_font_size_override("font_size", font_size)
	if font_size >= 24:
		label.add_theme_font_override("font", DISPLAY_FONT)
		label.add_theme_constant_override("outline_size", 4)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func _prepare_opening_story() -> void:
	_story_manager = get_node_or_null("Managers/StoryManager") as StoryManager
	if _story_manager == null or not _story_manager.load_story("opening_story"):
		DebugLogger.error("Game: Opening story could not be loaded by StoryManager.")
		return
	_story = _story_manager.get_story_data()
	if not _story_manager.dialogue_started.is_connected(_on_dialogue_started):
		_story_manager.dialogue_started.connect(_on_dialogue_started)
	if not _story_manager.story_finished.is_connected(_on_story_finished):
		_story_manager.story_finished.connect(_on_story_finished)
	if not SignalBus.story_choice_presented.is_connected(_present_route_choices):
		SignalBus.story_choice_presented.connect(_present_route_choices)
	if not SignalBus.choice_selected.is_connected(_on_route_selected):
		SignalBus.choice_selected.connect(_on_route_selected)


func _show_story_overlay() -> void:
	SignalBus.play_sfx.emit("door_open")
	SignalBus.play_music.emit("case_investigation")
	var viewport_size := get_viewport_rect().size
	var background := _story_layer.get_node_or_null("StoryBackground") as TextureRect
	if background == null:
		background = TextureRect.new()
		background.name = "StoryBackground"
		_story_layer.add_child(background)
	background.texture = _load_full_bleed_background(str(_story.get("default_background", "")))
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var veil := ColorRect.new()
	veil.name = "StoryVeil"
	veil.color = Color(0.035, 0.12, 0.16, 0.68)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_story_layer.add_child(veil)
	var title := MobileGameUI.label(null, str(_story.get("title", "The Night Ethan Vanished")), 24)
	title.anchor_left = 0.08
	title.anchor_right = 0.82
	title.anchor_top = 0.025
	title.anchor_bottom = 0.075
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.z_index = 2
	title.add_theme_color_override("font_color", Color("#f4e4bd"))
	veil.add_child(title)
	_story_skip_button = _make_menu_button("×")
	_story_skip_button.name = "DismissStory"
	_story_skip_button.anchor_left = 0.86
	_story_skip_button.anchor_right = 0.96
	_story_skip_button.anchor_top = 0.018
	_story_skip_button.anchor_bottom = 0.085
	_story_skip_button.custom_minimum_size = Vector2(64, 64)
	_story_skip_button.add_theme_font_size_override("font_size", 44)
	_story_skip_button.tooltip_text = "Close story and continue"
	_story_skip_button.z_index = 3
	_story_skip_button.pressed.connect(_dismiss_current_story)
	veil.add_child(_story_skip_button)
	_story_portrait = TextureRect.new()
	_position_story_portrait(0.085)
	_story_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_story_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_story_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_story_portrait.z_index = 1
	_story_portrait.texture = ResourceManager.load_portrait(str(_story.get("portrait", "")))
	veil.add_child(_story_portrait)
	var dialogue_panel := PanelContainer.new()
	_story_dialogue_panel = dialogue_panel
	dialogue_panel.name = "StoryDialoguePanel"
	dialogue_panel.anchor_left = 0.045
	dialogue_panel.anchor_right = 0.955
	dialogue_panel.anchor_top = 0.38
	dialogue_panel.anchor_bottom = 0.97
	dialogue_panel.offset_top = 58.0
	dialogue_panel.offset_bottom = 58.0
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("#fff8e8")
	panel_style.border_color = Color("#d8ac60")
	panel_style.set_border_width_all(3)
	panel_style.set_corner_radius_all(24)
	panel_style.set_content_margin_all(22)
	panel_style.shadow_color = Color(0, 0, 0, 0.55)
	panel_style.shadow_size = 14
	dialogue_panel.add_theme_stylebox_override("panel", panel_style)
	veil.add_child(dialogue_panel)
	_story_scroll_top_roll = null
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 14)
	dialogue_panel.add_child(layout)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	scroll.add_child(content)
	_speaker_label = MobileGameUI.label(null, "", 30, MobileGameUI.INK)
	_speaker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_speaker_label.add_theme_color_override("font_color", MobileGameUI.INK)
	content.add_child(_speaker_label)
	_dialogue_label = MobileGameUI.label(null, "", 32, MobileGameUI.INK)
	_dialogue_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialogue_label.custom_minimum_size = Vector2(0, 112)
	_dialogue_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dialogue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_dialogue_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dialogue_label.add_theme_color_override("font_color", MobileGameUI.INK)
	for text_label in [_speaker_label, _dialogue_label, title]:
		text_label.add_theme_constant_override("outline_size", 0)
		text_label.add_theme_constant_override("shadow_offset_x", 0)
		text_label.add_theme_constant_override("shadow_offset_y", 0)
		text_label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	_dialogue_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	content.add_child(_dialogue_label)
	_choice_box = VBoxContainer.new()
	_choice_box.add_theme_constant_override("separation", 8)
	content.add_child(_choice_box)
	var story_actions := HBoxContainer.new()
	story_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	story_actions.add_theme_constant_override("separation", 10)
	layout.add_child(story_actions)
	_story_previous_button = _make_story_action_button("BACK", 112)
	_story_previous_button.pressed.connect(_previous_story_dialogue)
	_story_previous_button.hide()
	story_actions.add_child(_story_previous_button)
	_story_continue_button = _make_story_action_button("CONTINUE", 190)
	_story_continue_button.pressed.connect(_advance_story)
	story_actions.add_child(_story_continue_button)
	_dialogue_label.text = ""
	_speaker_label.text = ""
	dialogue_panel.modulate.a = 0.0
	var entrance := create_tween().set_parallel(true)
	entrance.tween_property(dialogue_panel, "modulate:a", 1.0, 0.28)
	entrance.tween_property(dialogue_panel, "offset_top", 0.0, 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	entrance.tween_property(dialogue_panel, "offset_bottom", 0.0, 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _make_story_action_button(caption: String, width: float) -> Button:
	var button := _make_menu_button(caption)
	button.custom_minimum_size.x = width
	button.add_theme_font_size_override("font_size", 32)
	return button


func _advance_story() -> void:
	if _is_dialogue_typing:
		_finish_dialogue_typing()
		return
	if _story_manager != null:
		_story_manager.next_dialogue()


func _finish_dialogue_typing() -> void:
	if _dialogue_tween != null and _dialogue_tween.is_running():
		_dialogue_tween.kill()
	if _dialogue_label != null:
		_dialogue_label.visible_characters = -1
	_is_dialogue_typing = false
	if _story_continue_button != null:
		_story_continue_button.disabled = false
		_story_continue_button.text = "CONTINUE"


func _animate_choice_button(button: Control, target_scale: float) -> void:
	if not is_instance_valid(button):
		return
	var tween := create_tween()
	tween.tween_property(button, "scale", Vector2.ONE * target_scale, 0.1)


func _previous_story_dialogue() -> void:
	if _story_manager != null:
		_story_manager.previous_dialogue()


func _on_dialogue_started(_dialogue_id: Variant) -> void:
	if _story_manager == null:
		return
	var line := _story_manager.get_current_dialogue()
	SignalBus.play_sfx.emit("case_open")
	var story_sound := str(line.get("sfx", ""))
	if not story_sound.is_empty():
		SignalBus.play_sfx.emit(story_sound)
	_speaker_label.text = str(line.get("speaker", ""))
	_dialogue_label.text = str(line.get("text", ""))

	var portrait_path := str(line.get("portrait", ""))
	if portrait_path.is_empty():
		var portraits := {
			"Amara": "amara_and_ethan_portrait_cutout.png",
			"David": "david_portrait_v2.png",
			"Ethan": "ethan_portrait_cutout.png",
			"Victor": "victor_portrait_v2.png",
			"Detective Morris": "detective_portrait_cutout.png",
			"Unknown number": "victor_portrait_v2.png"
		}
		portrait_path = "res://assets/sprites/characters/" + str(portraits.get(str(line.get("speaker", "")), "amara_and_ethan_portrait_cutout.png"))
	if not portrait_path.is_empty():
		_story_portrait.texture = ResourceManager.load_portrait(portrait_path)
	_dialogue_label.visible_characters = 0
	_is_dialogue_typing = true
	_story_continue_button.disabled = false
	_story_continue_button.text = "TAP TO REVEAL"
	if _dialogue_tween != null and _dialogue_tween.is_running():
		_dialogue_tween.kill()
	_dialogue_tween = create_tween()
	_dialogue_tween.tween_property(_dialogue_label, "visible_characters", _dialogue_label.text.length(), maxf(0.65, _dialogue_label.text.length() * 0.028))
	_dialogue_tween.finished.connect(_finish_dialogue_typing)
	_last_typing_tick_character = 0
	_play_dialogue_typing_ticks()
	_story_previous_button.visible = int(_dialogue_id) > 0
	_story_portrait.modulate.a = 0.0
	_story_portrait.scale = Vector2(0.94, 0.94)
	var portrait_tween := create_tween().set_parallel(true)
	portrait_tween.tween_property(_story_portrait, "modulate:a", 1.0, 0.3)
	portrait_tween.tween_property(_story_portrait, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _position_story_portrait(top_ratio: float) -> void:
	if _story_portrait == null:
		return
	var viewport_size := get_viewport_rect().size
	var portrait_size := minf(viewport_size.x * 0.68, viewport_size.y * 0.30)
	_story_portrait.position = Vector2((viewport_size.x - portrait_size) * 0.5, viewport_size.y * top_ratio)
	_story_portrait.size = Vector2.ONE * portrait_size


func _play_dialogue_typing_ticks() -> void:
	while _is_dialogue_typing and is_instance_valid(_dialogue_label):
		await get_tree().create_timer(0.075).timeout
		if not _is_dialogue_typing or not is_instance_valid(_dialogue_label):
			return
		var visible_count := _dialogue_label.visible_characters
		if visible_count >= 0 and visible_count - _last_typing_tick_character >= 2:
			_last_typing_tick_character = visible_count
			SignalBus.play_sfx.emit("dialogue_type")


func _present_route_choices(choices: Array) -> void:
	if not _choice_box.get_children().is_empty():
		return
	_speaker_label.text = "CHOOSE DAVID'S NEXT MOVE"
	_dialogue_label.text = "Each choice sets the team's approach. See the immediate consequence before you decide."
	_dialogue_label.custom_minimum_size.y = 58
	_dialogue_label.visible_characters = -1
	_is_dialogue_typing = false
	_story_continue_button.hide()
	_story_dialogue_panel.anchor_top = 0.36
	if is_instance_valid(_story_scroll_top_roll):
		_story_scroll_top_roll.anchor_top = 0.36
		_story_scroll_top_roll.anchor_bottom = 0.36
	_story_portrait.texture = ResourceManager.load_portrait("res://assets/sprites/characters/david_portrait_v2.png")
	_position_story_portrait(0.12)
	_story_previous_button.hide()
	for choice in choices:
		var button := Button.new()
		button.text = str(choice.get("label", "Choose")).to_upper()
		button.custom_minimum_size = Vector2(0, 100)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 32)
		button.add_theme_color_override("font_color", Color("#4b2d1a"))
		button.add_theme_color_override("font_hover_color", Color("#2d1d12"))
		button.add_theme_constant_override("h_separation", 12)
		var choice_style := StyleBoxFlat.new()
		choice_style.bg_color = Color("#e6cd98")
		choice_style.border_color = Color("#8b572b")
		choice_style.set_border_width_all(2)
		choice_style.set_corner_radius_all(14)
		choice_style.set_content_margin(SIDE_LEFT, 14)
		choice_style.set_content_margin(SIDE_RIGHT, 14)
		choice_style.set_content_margin(SIDE_TOP, 8)
		choice_style.set_content_margin(SIDE_BOTTOM, 8)
		button.add_theme_stylebox_override("normal", choice_style)
		var choice_hover := choice_style.duplicate() as StyleBoxFlat
		choice_hover.bg_color = Color("#f0dfb6")
		button.add_theme_stylebox_override("hover", choice_hover)
		button.pressed.connect(_preview_story_choice.bind(choice))
		button.pressed.connect(_play_ui_confirm)
		button.mouse_entered.connect(_animate_choice_button.bind(button, 1.04))
		button.mouse_exited.connect(_animate_choice_button.bind(button, 1.0))
		_choice_box.add_child(button)
		button.modulate.a = 0.0
		var choice_tween := create_tween()
		choice_tween.tween_interval(0.08 * (_choice_box.get_child_count() - 1))
		choice_tween.tween_property(button, "modulate:a", 1.0, 0.18)


func _select_route(choice: Dictionary) -> void:	
	var route_id := str(choice.get("id", "alone"))
	if _story_manager != null:
		_story_manager.select_choice(choice)
		_story_manager.record_choice(route_id)


func _dismiss_current_story() -> void:
	if _pending_level_id != 0:
		if _story_manager != null:
			_story_manager.skip_story()
		return
	if _story_manager != null:
		_story_manager.skip_story()
	_campaign_progress.set_value("campaign", "route", "alone")
	_campaign_progress.set_value("campaign", "route_label", _chosen_route_label)
	_persist_campaign_progress()
	_show_campaign_map("alone")


func _on_route_selected(choice: Dictionary) -> void:
	for button in _choice_box.get_children():
		button.disabled = true
		button.queue_free()
	var route_id := str(choice.get("id", "alone"))
	if route_id == "police":
		_story_portrait.texture = ResourceManager.load_portrait("res://assets/sprites/characters/detective_portrait_cutout.png")
	elif route_id == "signal":
		_story_portrait.texture = ResourceManager.load_portrait("res://assets/sprites/characters/david_portrait_v2.png")
	else:
		_story_portrait.texture = ResourceManager.load_portrait("res://assets/sprites/characters/david_portrait_v2.png")
	_speaker_label.text = str(choice.get("speaker", choice.get("label", ""))).to_upper()
	_begin_story_typing(str(choice.get("response", "The search begins.")))
	var story_id := str(_story_manager.get_story_data().get("story_id", "opening_story"))
	var history: Dictionary = _campaign_progress.get_value("story_choices", "history", {})
	history[story_id] = {"id":route_id}
	_campaign_progress.set_value("story_choices", "history", history)
	_chosen_route_label = str(choice.get("label", "Continue the search"))
	_current_route_id = route_id
	_campaign_progress.set_value("campaign", "route", route_id)
	_campaign_progress.set_value("campaign", "route_label", _chosen_route_label)
	_persist_campaign_progress()
	_story_continue_button.show()
	if _story_continue_button.pressed.is_connected(_advance_story):
		_story_continue_button.pressed.disconnect(_advance_story)
	_story_continue_button.text = "CONTINUE"
	_pending_route_id = route_id
	_story_continue_button.pressed.connect(_advance_selected_story_choice.bind(route_id))
	set_meta("chosen_route", route_id)


func _advance_selected_story_choice(route_id: String) -> void:
	if _is_dialogue_typing:
		_finish_dialogue_typing()
		return
	if _pending_level_id == 0:
		if _story_manager != null:
			_story_manager.end_story()
		_show_campaign_map(route_id)
		return
	if _story_manager != null:
		_story_manager.goto_next_scene()


func _begin_story_typing(copy: String) -> void:
	if _dialogue_tween != null and _dialogue_tween.is_running():
		_dialogue_tween.kill()
	_dialogue_label.text = copy
	SignalBus.play_sfx.emit("case_open")
	_dialogue_label.visible_characters = 0
	_is_dialogue_typing = true
	_story_continue_button.disabled = false
	_story_continue_button.text = "TAP TO REVEAL"
	_dialogue_tween = create_tween()
	_dialogue_tween.tween_property(_dialogue_label, "visible_characters", copy.length(), maxf(0.45, copy.length() * 0.028))
	_dialogue_tween.finished.connect(_finish_dialogue_typing)
	_last_typing_tick_character = 0
	_play_dialogue_typing_ticks()


func _show_campaign_map(route_id: String) -> void:
	SignalBus.play_sfx.emit("screen_map")
	_waiting_for_collection = false
	_turn_praise_rank = 0
	if is_instance_valid(_gameplay_effects): _gameplay_effects.clear()
	_current_route_id = route_id
	SignalBus.play_music.emit("case_investigation")
	_is_dialogue_typing = false
	if _dialogue_tween != null and _dialogue_tween.is_running():
		_dialogue_tween.kill()
	if _story_layer != null and is_instance_valid(_story_layer):
		_story_layer.queue_free()
		_story_layer = null
	if _campaign_layer != null and is_instance_valid(_campaign_layer):
		_campaign_layer.queue_free()
	_campaign_layer = CanvasLayer.new()
	_wire_screen_audio(_campaign_layer)
	_campaign_layer.name = "CampaignMapLayer"
	_campaign_layer.layer = 9
	add_child(_campaign_layer)
	var campaign_script := load("res://scripts/ui/CampaignMap.gd") as Script
	if campaign_script == null:
		DebugLogger.error("Game: Campaign map screen could not be loaded.")
		return
	_campaign_map = campaign_script.new() as Control
	_campaign_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_campaign_map.configure(_chosen_route_label, _load_campaign_level_records(), _highest_unlocked_level, _completed_levels)
	_campaign_map.level_selected.connect(_on_campaign_level_selected.bind(route_id))
	_campaign_map.back_requested.connect(_show_launch_screen)
	_campaign_map.portrait_requested.connect(_open_portrait_puzzle)
	_campaign_layer.add_child(_campaign_map)
	_build_bottom_navigation(_campaign_map)
	_campaign_map.modulate.a = 0.0
	var entrance := create_tween()
	entrance.tween_property(_campaign_map, "modulate:a", 1.0, 0.3)
	if not _campaign_coach_shown:
		_campaign_coach_shown = true
		_feature_spotlights_this_visit = 0
		call_deferred("_show_campaign_map_coach")
	else:
		_feature_spotlights_this_visit = 0
		call_deferred("_present_feature_spotlight")
	call_deferred("_maybe_offer_play_review")


func _handle_feature_opportunity(action: String) -> void:
	match action:
		"restoration":
			_open_portrait_puzzle()
		"goals":
			_show_daily_rewards("goals")
		"daily":
			_show_daily_rewards("daily")
		"friends":
			_account_panel.open_social_hub()
		"lives":
			_show_life_shop()
		"play_case":
			_on_campaign_level_selected(_highest_unlocked_level, _current_route_id)


func _current_feature_opportunity() -> Dictionary:
	var lives := _economy_manager.get_lives() if _economy_manager != null else 5
	var seconds_to_life := _economy_manager.seconds_until_next_life() if _economy_manager != null else 0
	var signed_in: bool = is_instance_valid(_account_panel) and _account_panel.account != null and _account_panel.account.signed_in()
	return FeatureOpportunities.next(_campaign_progress, lives, seconds_to_life, TimeHelper.current_unix_time(), signed_in, _highest_unlocked_level)


func _present_feature_spotlight() -> void:
	if _feature_spotlights_this_visit >= MAX_FEATURE_SPOTLIGHTS_PER_VISIT:
		return
	if not is_instance_valid(_campaign_map) or not is_instance_valid(_campaign_layer) or is_instance_valid(_feature_spotlight):
		return
	if is_instance_valid(_tutorial_overlay) and _tutorial_overlay.visible:
		return
	if is_instance_valid(_daily_rewards_layer) or is_instance_valid(_portrait_layer) or is_instance_valid(_story_layer) or is_instance_valid(_chapter_layer) or is_instance_valid(_briefing_layer) or is_instance_valid(_result_layer):
		return
	if is_instance_valid(_account_panel) and is_instance_valid(_account_panel._login_dialog) and _account_panel._login_dialog.visible:
		return
	var opportunity := _current_feature_opportunity()
	if opportunity.is_empty():
		return
	_feature_spotlight = FeatureSpotlight.new()
	_feature_spotlight.configure(opportunity)
	_feature_spotlight.dismissed.connect(_on_feature_spotlight_dismissed)
	_feature_spotlight.action_requested.connect(_on_feature_spotlight_action)
	add_child(_feature_spotlight)


func _on_feature_spotlight_dismissed(key: String) -> void:
	if is_instance_valid(_feature_spotlight):
		_feature_spotlight.queue_free()
	_feature_spotlight = null
	FeatureOpportunities.snooze(_campaign_progress, key, TimeHelper.current_unix_time())
	_persist_campaign_progress()
	_feature_spotlights_this_visit += 1
	call_deferred("_present_feature_spotlight")


func _on_feature_spotlight_action(action: String, key: String) -> void:
	if is_instance_valid(_feature_spotlight):
		_feature_spotlight.queue_free()
	_feature_spotlight = null
	FeatureOpportunities.snooze(_campaign_progress, key, TimeHelper.current_unix_time())
	_persist_campaign_progress()
	_feature_spotlights_this_visit += 1
	_handle_feature_opportunity(action)


func _refresh_feature_opportunity() -> void:
	if is_instance_valid(_campaign_map) and not is_instance_valid(_feature_spotlight):
		_feature_spotlights_this_visit = 0
		call_deferred("_present_feature_spotlight")


func _maybe_offer_play_review() -> void:
	await get_tree().create_timer(2.0).timeout
	if not is_instance_valid(_campaign_layer) or not is_instance_valid(_campaign_map):
		return
	if is_instance_valid(_tutorial_overlay) and _tutorial_overlay.visible:
		return
	if is_instance_valid(_result_layer) or is_instance_valid(_launch_layer) or is_instance_valid(_story_layer):
		return
	PlayReviewPrompt.request_if_pending()


func _show_campaign_map_coach() -> void:
	if not _guidance_enabled("tutorials"):
		call_deferred("_present_feature_spotlight")
		return
	if _campaign_coach_shown and bool(_campaign_progress.get_value("tutorials", "campaign_map_intro", false)):
		call_deferred("_present_feature_spotlight")
		return
	if _campaign_map == null or not is_instance_valid(_campaign_map):
		return
	var target_rect: Rect2 = _campaign_map.get_level_screen_rect(1)
	if target_rect.size == Vector2.ZERO:
		return
	_campaign_coach_shown = true
	_campaign_progress.set_value("tutorials", "campaign_map_intro", true)
	CaseJournal.discover(_campaign_progress, "map", "Using the campaign map", "navigation", "Each marker opens an investigation; chapters show where the search moves next.", "res://assets/sprites/props/evidence_briefcase.jpeg", 1)
	_persist_campaign_progress()
	_tutorial_action = "campaign_map_intro"
	_show_tutorial_tip(
		"This is the campaign trail. Each marker opens an investigation; chapters show where the search moves next. Start with the glowing first case.\nPrefer less guidance? HELP SETTINGS lets you turn hints and tutorials off separately. You can turn them back on in Settings.",
		target_rect,
		"DAVID",
		"res://assets/sprites/characters/david_portrait_v2.png",
		true
	)


func _load_campaign_level_records() -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	var maximum := int(ConfigLoader.load_config(Constants.ConfigPaths.GAME).get("max_levels", 0))
	var builder = preload("res://tools/CampaignLevelBuilder.gd")
	var authored_last := int(builder.last_level())
	var visible_last := maximum if maximum > 0 else maxi(authored_last, _highest_unlocked_level + 49)
	var level_id := 1
	while level_id <= visible_last:
		var path := "res://levels/level%03d.json" % level_id
		var record: Dictionary = JsonLoader.load_file(path) if JsonLoader.file_exists(path) else builder.generate(level_id)
		if record.is_empty():
			break
		if not record.is_empty():
			records.append({"level_id": level_id, "name": record.get("name", ""), "metadata": record.get("metadata", {})})
		level_id += 1
	return records


func _on_campaign_level_selected(level_id: int, route_id: String) -> void:
	if level_id > _highest_unlocked_level:
		return
	if _economy_manager != null and _economy_manager.get_lives() <= 0:
		_show_life_shop()
		return
	SignalBus.play_sfx.emit("door_open")
	if _tutorial_overlay != null:
		_tutorial_overlay.hide_tip()
	if _tutorial_action == "campaign_map_intro":
		_tutorial_action = ""
	var level_manager := get_node_or_null("Managers/LevelManager")
	var authored := JsonLoader.load_file("res://levels/level%03d.json" % level_id)
	if _show_new_chapter(authored, route_id):
		return
	var attempt_variant := Recovery.preview(_campaign_progress,authored,TimeHelper.current_unix_time())
	attempt_variant = preload("res://scripts/game/PlayerTools.gd").apply(attempt_variant, _campaign_progress)
	if level_manager == null or not level_manager.load_level(level_id,attempt_variant):
		DebugLogger.error("Game: Could not load selected level %03d." % level_id)
		return
	if _campaign_layer != null and is_instance_valid(_campaign_layer):
		_campaign_layer.queue_free()
	_campaign_layer = null
	_campaign_map = null
	var level_data: Dictionary = level_manager.get_level_data()
	var story_data: Dictionary = level_data.get("story", {})
	var story_id := str(story_data.get("before_level", ""))
	if not story_id.is_empty() and not bool(_campaign_progress.get_value("story_seen",story_id,false)) and JsonLoader.file_exists("res://stories/" + story_id + ".json"):
		_pending_level_id = level_id
		_pending_route_id = route_id
		_pending_story_id = story_id
		_pending_story_queue.clear()
		_start_campaign_story(story_id)
	else:
		_show_level_briefing(route_id)


func _show_new_chapter(data: Dictionary, route: String) -> bool:
	var metadata: Dictionary = data.get("metadata", {})
	var chapter := str(int(metadata.get("chapter_id", 0)))
	if chapter == "0" or bool(_campaign_progress.get_value("chapter_introductions", chapter, false)):
		return false
	var story_id := str(data.get("story", {}).get("before_level", ""))
	var story_path := "res://stories/" + story_id + ".json"
	if not story_id.is_empty() and not bool(_campaign_progress.get_value("story_seen", story_id, false)) and JsonLoader.file_exists(story_path):
		_campaign_progress.set_value("chapter_introductions", chapter, true)
		_persist_campaign_progress()
		return false
	if is_instance_valid(_chapter_layer): return true
	_chapter_layer = CanvasLayer.new()
	_wire_screen_audio(_chapter_layer)
	_chapter_layer.layer = 23
	add_child(_chapter_layer)
	var intro := preload("res://scripts/ui/ChapterTransition.gd").new()
	intro.details = metadata.duplicate(true)
	var background := str(metadata.get("map_background", ""))
	intro.details.art = "res://assets/sprites/backgrounds/" + background
	if not ResourceLoader.exists(intro.details.art):
		intro.details.art = "res://assets/sprites/characters/amara_and_ethan_portrait.jpeg"
	intro.continued.connect(func():
		_campaign_progress.set_value("chapter_introductions", chapter, true)
		_persist_campaign_progress()
		_chapter_layer.queue_free()
		_chapter_layer = null
		_on_campaign_level_selected(int(data.get("level_id", 1)), route))
	_chapter_layer.add_child(intro)
	return true


func _start_campaign_story(story_id: String) -> void:
	if is_instance_valid(_story_layer):
		_story_layer.queue_free()
		_story_layer = null
	if _story_manager != null:
		_story_manager.set_approach(_current_route_id)
	if _story_manager == null or not _story_manager.load_story(story_id):
		DebugLogger.error("Game: Campaign story could not be loaded -> %s" % story_id)
		_pending_level_id = 0
		_pending_story_id = ""
		_pending_story_queue.clear()
		_show_level_briefing(_pending_route_id)
		return
	_story = _story_manager.get_story_data()
	SignalBus.play_sfx.emit("case_open")
	_story_layer = CanvasLayer.new()
	_wire_screen_audio(_story_layer)
	_story_layer.name = "CampaignStory"
	_story_layer.layer = 5
	add_child(_story_layer)
	_show_story_overlay()
	_story_manager.start_story(story_id)


func _on_story_finished(story_id: String) -> void:
	if not story_id.is_empty():
		_campaign_progress.set_value("story_seen",story_id,true)
		var path := "res://stories/"+story_id+".json"
		if FileAccess.file_exists(path):
			var data := JsonLoader.load_file(path)
			var metadata: Dictionary = data.get("metadata",{})
			if bool(metadata.get("completes_mission", false)) and not bool(_campaign_progress.get_value("missions", story_id, false)):
				_campaign_progress.set_value("missions", story_id, true)
				SignalBus.play_sfx.emit("mission_completed")
			if metadata.has("evidence_summary"):
				_campaign_progress.set_value("story_progress","latest",{"title":str(data.get("title","")),"summary":str(metadata.evidence_summary)})
			if bool(metadata.get("season_finale",false)):
				CaseJournal.discover(_campaign_progress,"serial_season_%02d" % int(metadata.get("season",0)),str(metadata.get("season_title","The continuing search")),"verified_lead",str(metadata.get("evidence_summary","")),"res://assets/sprites/props/evidence_briefcase.jpeg",_current_level_id)
		_persist_campaign_progress()
	if _pending_level_id == -1 and story_id == _pending_story_id:
		_pending_story_id = ""
		while not _pending_story_queue.is_empty():
			var next_story: String = _pending_story_queue.pop_front()
			if bool(_campaign_progress.get_value("story_seen", next_story, false)):
				continue
			_pending_story_id = next_story
			call_deferred("_start_queued_after_level_story", next_story)
			return
		_pending_level_id = 0
		_show_campaign_map(_current_route_id)
		return
	if _pending_level_id <= 0 or story_id != _pending_story_id:
		return
	var route_id := _pending_route_id
	_pending_level_id = 0
	_pending_route_id = ""
	_pending_story_id = ""
	_pending_story_queue.clear()
	_show_level_briefing(route_id)


func _unseen_after_level_stories(level_data: Dictionary) -> Array[String]:
	var value: Variant = level_data.get("story", {}).get("after_level", "")
	var candidates: Array = value if value is Array else [value]
	var result: Array[String] = []
	for candidate in candidates:
		var story_id := str(candidate)
		if story_id.is_empty() or bool(_campaign_progress.get_value("story_seen", story_id, false)):
			continue
		if FileAccess.file_exists("res://stories/" + story_id + ".json"):
			result.append(story_id)
	return result


func _start_queued_after_level_story(story_id: String) -> void:
	if _pending_level_id == -1 and _pending_story_id == story_id:
		_start_campaign_story(story_id)


func _show_level_briefing(route_id: String) -> void:
	# Story completion and activity return can both request this screen.
	# Replace the previous instance so its Play button cannot remain over the board.
	if is_instance_valid(_briefing_layer):
		_briefing_layer.visible = false
		_briefing_layer.queue_free()
		_briefing_layer = null
	SignalBus.play_sfx.emit("screen_briefing")
	SignalBus.play_sfx.emit("case_open")
	if _story_layer != null and is_instance_valid(_story_layer):
		_story_layer.queue_free()
		_story_layer = null

	var level_manager := get_node_or_null("Managers/LevelManager")
	var level_data: Dictionary = level_manager.get_level_data() if level_manager != null else {}
	if level_data.is_empty():
		DebugLogger.error("Game: Cannot show briefing because no level data is loaded.")
		return

	_briefing_layer = CanvasLayer.new()
	_wire_screen_audio(_briefing_layer)
	_briefing_layer.name = "LevelBriefing"
	_briefing_layer.layer = 10
	_briefing_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_briefing_layer)
	var veil := ColorRect.new()
	veil.color = Color(0.12, 0.075, 0.035, 0.76)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_briefing_layer.add_child(veil)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.add_child(center)

	var panel := PanelContainer.new()
	panel.name = "MissionCard"
	# Bound the card independently of its contents so long briefings scroll.
	var card_bounds := Control.new()
	card_bounds.custom_minimum_size = Vector2(minf(610.0, get_viewport_rect().size.x * 0.92), minf(1020.0, get_viewport_rect().size.y * 0.94))
	center.add_child(card_bounds)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel", MobileGameUI.style(Color("#fff4d9")))
	card_bounds.add_child(panel)
	panel.modulate.a = 0.0
	panel.scale = Vector2(0.94, 0.94)
	var entrance := create_tween().set_parallel(true)
	entrance.tween_property(panel, "modulate:a", 1.0, 0.28)
	entrance.tween_property(panel, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 16)
	panel.add_child(layout)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(scroll)
	var paper_sheet := PanelContainer.new()
	paper_sheet.name = "BriefingPaperSheet"
	paper_sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	paper_sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	paper_sheet.add_theme_stylebox_override("panel", _make_parchment_sheet_style())
	scroll.add_child(paper_sheet)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 10)
	paper_sheet.add_child(content)
	var level_id := int(level_data.get("level_id", 1))
	var level_title := _make_label("CASE %02d" % level_id, 36)
	level_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(level_title)
	var title := _make_label(str(level_data.get("name", "The First Clue")), 44)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)

	var portrait := TextureRect.new()
	portrait.custom_minimum_size = Vector2(220, 160)
	portrait.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var portrait_paths := {
		"police": "res://assets/sprites/characters/detective_portrait_cutout.png",
		"signal": "res://assets/sprites/characters/david_portrait_v2.png",
		"alone": "res://assets/sprites/characters/david_portrait_v2.png"
	}
	portrait.texture = ResourceManager.load_portrait(str(portrait_paths.get(route_id, portrait_paths["alone"])))
	content.add_child(portrait)
	var route_label := _make_label("APPROACH | " + _chosen_route_label.to_upper(), 20)
	route_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(route_label)
	route_label.hide()
	var description := _make_label(str(level_data.get("description", "")), 22)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.custom_minimum_size.x = 0
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(description)
	description.hide()
	var route_briefings := {
		"police": "Detective Morris coordinates the investigation. David checks the records, and Amara supplies the history behind them.",
		"signal": "David traces the technical evidence while Amara checks its meaning against what she knows.",
		"alone": "David follows the physical trail without police backup, keeping Amara informed."
	}
	# Authored story scenes can omit route overrides or contain an empty map.
	var authored_briefings: Dictionary = level_data.get("story", {}).get("briefings", {})
	route_briefings.merge(authored_briefings, true)
	var route_detail := _make_label(str(route_briefings.get(route_id, route_briefings["alone"])), 20)
	route_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	route_detail.custom_minimum_size.x = 0
	route_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(route_detail)
	route_detail.hide()
	var story_details := MobileGameUI.button(content, "Case story", func(): _show_detail(str(level_data.get("name", "The case")), description.text + "\n\n" + route_detail.text), MobileGameUI.PURPLE)
	story_details.name = "BriefingStoryDetails"

	var objective := _get_primary_objective(level_data)
	var objective_panel := PanelContainer.new()
	var objective_style := StyleBoxFlat.new()
	objective_style.bg_color = Color("#f4e4bd")
	objective_style.border_color = Color("#b58a52")
	objective_style.set_border_width_all(2)
	objective_style.set_corner_radius_all(16)
	objective_style.set_content_margin_all(14)
	objective_panel.add_theme_stylebox_override("panel", objective_style)
	content.add_child(objective_panel)
	var objective_row := HBoxContainer.new()
	objective_row.alignment = BoxContainer.ALIGNMENT_CENTER
	objective_row.add_theme_constant_override("separation", 16)
	objective_panel.add_child(objective_row)
	var objective_icon := TextureRect.new()
	objective_icon.custom_minimum_size = Vector2(112, 112)
	objective_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	objective_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	objective_icon.texture = ResourceManager.load_texture(_objective_icon_path(str(objective.get("target", ""))))
	objective_row.add_child(objective_icon)
	var objective_copy := VBoxContainer.new()
	objective_copy.alignment = BoxContainer.ALIGNMENT_CENTER
	var objective_heading := _make_label("YOUR GOAL", 32)
	objective_copy.add_child(objective_heading)
	var goal_lines := PackedStringArray([_format_objective(objective)])
	for additional_goal in level_data.get("objectives", []).slice(1):
		if additional_goal is Dictionary:
			goal_lines.append(_format_objective(additional_goal))
	var objective_text := _make_label("\n".join(goal_lines), 44)
	objective_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	objective_copy.add_child(objective_text)
	objective_row.add_child(objective_copy)
	var obstacle_briefing := _format_obstacle_briefing(level_data)
	if not obstacle_briefing.is_empty():
		var blocker_card := PanelContainer.new()
		blocker_card.add_theme_stylebox_override("panel", MobileGameUI.style(Color("#e9d4aa")))
		content.add_child(blocker_card)
		var blocker_copy := _make_label(obstacle_briefing, 24)
		blocker_copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		blocker_card.add_child(blocker_copy)

	var moves_total := int(level_data.get("moves", {}).get("total", 0))
	var difficulty := str(level_data.get("difficulty", "NORMAL")).replace("_", " ")
	var difficulty_label := _make_label(difficulty, 32)
	difficulty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	difficulty_label.add_theme_color_override("font_color", Color("#80502b"))
	content.add_child(difficulty_label)
	var moves := _make_label("%d MOVES" % moves_total, 40)
	moves.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(moves)
	var starting_tools: Array[String] = []
	for entry in level_data.get("board", {}).get("starting_specials", []):
		starting_tools.append(str(entry.get("kind", "")).capitalize())
	if not starting_tools.is_empty():
		var welcome_tools := _make_label("Starts on the board: " + ", ".join(starting_tools), 32)
		welcome_tools.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(welcome_tools)
	if bool(level_data.get("settings",{}).get("return_assistance",false)):
		var welcome := _make_label("Welcome back! +4 moves",36)
		welcome.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(welcome)
	var sealed := _has_inventory_seal(level_data)
	if sealed:
		var recommended := str(level_data.get("metadata",{}).get("recommended_booster","rocket"))
		var suggestion := _make_label("TRY A " + recommended.to_upper(),36)
		suggestion.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(suggestion)
		var supplies := _make_menu_button("VIEW " + recommended.to_upper() + " OFFER")
		supplies.pressed.connect(_open_booster_shop.bind(recommended))
		content.add_child(supplies)
		if bool(level_data.get("metadata",{}).get("scout_supply",false)) and not bool(_campaign_progress.get_value("scout_supplies",str(level_id),false)):
			var gift := _make_menu_button("SCOUT SUPPLY | CLAIM 1 " + recommended.to_upper())
			gift.pressed.connect(func():
				if _claim_scout_supply(level_data):
					gift.text = "SCOUT SUPPLY COLLECTED"
					gift.disabled = true)
			content.add_child(gift)
	var retry_booster := str(level_data.get("metadata", {}).get("recommended_booster", "rocket"))
	var prior_failures := Recovery.failure_count(_campaign_progress, level_id)
	var owned_retry_boosters := int(_booster_inventory.get(retry_booster, 0))
	if prior_failures > 0 and retry_booster in ["rocket", "bomb", "thunder"] and owned_retry_boosters <= 0:
		var ad_hint := _make_label("Need another tool for this retry? If a rewarded video is available, it can add one %s before you play." % retry_booster.capitalize(), 22)
		ad_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(ad_hint)
		_add_reward_offer(content, "WATCH A VIDEO  |  GET 1 " + retry_booster.to_upper(), "briefing_supply_" + retry_booster, func():
			if _economy_manager != null:
				_economy_manager.add_booster(retry_booster, 1)
				_save_inventory_progress()
				_show_shop_notice("1 %s added to your tray." % retry_booster.capitalize(), "RETRY SUPPLY")
		)

	_apply_parchment_text(content)
	content.move_child(story_details, content.get_child_count() - 1)
	var play := _make_menu_button("PLAY")
	play.custom_minimum_size = Vector2(350, 96)
	play.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	play.pressed.connect(_play_ui_confirm)
	play.pressed.connect(_begin_level.bind(route_id))
	layout.add_child(play)
	if sealed:
		var back_to_map := _make_menu_button("INVESTIGATION MAP")
		back_to_map.pressed.connect(func():
			_briefing_layer.queue_free()
			_briefing_layer = null
			_show_campaign_map(route_id))
		layout.add_child(back_to_map)


func _has_inventory_seal(data: Dictionary) -> bool:
	for obstacle in data.get("obstacles",{}).get("items",[]):
		if bool(obstacle.get("inventory_only",false)):
			return true
	return false


func _claim_scout_supply(data: Dictionary) -> bool:
	var id := str(int(data.get("level_id",0)))
	if not bool(data.get("metadata",{}).get("scout_supply",false)) or bool(_campaign_progress.get_value("scout_supplies",id,false)):
		return false
	var kind := str(data.metadata.get("recommended_booster","rocket"))
	if kind not in ["rocket","bomb","thunder"]:
		return false
	_progress_transaction = true
	_campaign_progress.set_value("scout_supplies",id,true)
	_economy_manager.add_booster(kind,1)
	_progress_transaction = false
	_save_inventory_progress()
	return true


func _get_primary_objective(level_data: Dictionary) -> Dictionary:
	var objectives = level_data.get("objectives", [])
	if typeof(objectives) == TYPE_ARRAY and not objectives.is_empty() and typeof(objectives[0]) == TYPE_DICTIONARY:
		return objectives[0]
	return {}


func _format_obstacle_briefing(level_data: Dictionary) -> String:
	var obstacles: Array = level_data.get("obstacles", {}).get("items", [])
	if obstacles.is_empty():
		return ""
	var total_hits := 0
	var rules: Array[String] = []
	for obstacle in obstacles:
		if not obstacle is Dictionary:
			continue
		total_hits += maxi(1, int(obstacle.get("health", 1)))
		var obstacle_rules: Array[String] = []
		if bool(obstacle.get("inventory_only", false)):
			obstacle_rules.append("TRAY seal: connect to the internet and use an eligible tray booster; a board-made special will not open it.")
		if bool(obstacle.get("requires_special", false)):
			obstacle_rules.append("BLAST seal: create a board special with a four-piece, five-piece or intersecting match, then trigger it beside the seal.")
		if bool(obstacle.get("requires_direct_match", false)):
			obstacle_rules.append("MATCH seal: make the named evidence match in your swap beside the seal; a falling cascade will not count.")
		elif obstacle.has("required_tile"):
			obstacle_rules.append("%s lock: match that evidence beside the lock." % str(obstacle.get("required_tile", "clue")).to_upper())
		if obstacle.has("after_clear"):
			obstacle_rules.append("Linked seal: clear the first blocker before this one can take a hit.")
		for rule in obstacle_rules:
			if not rules.has(rule):
				rules.append(rule)
	var lines := PackedStringArray([
		"BLOCKERS | %d pieces, %d hits total" % [obstacles.size(), total_hits],
		"Match next to a blocker to damage it. Its number shows how many eligible hits remain; each adjacent match removes one hit."
	])
	for rule in rules:
		lines.append(rule)
	return "\n".join(lines)


func _format_objective(objective: Dictionary) -> String:
	var instruction := str(objective.get("instruction", ""))
	if not instruction.is_empty():
		return instruction
	var target := str(objective.get("target", "evidence")).replace("_", " ").to_lower().capitalize()
	var amount := int(objective.get("amount", 1))
	if str(objective.get("type", "")) == "OPEN_ROUTE":
		return "Open the marked route"
	if str(objective.get("type", "")).to_upper() == "DESTROY_OBSTACLES":
		return "Break %d obstacles" % amount
	return "Collect %d %s" % [amount, target]


func _format_hud_objective_summary(level_data: Dictionary) -> String:
	var summaries: Array[String] = []
	var objectives = level_data.get("objectives", [])
	if typeof(objectives) == TYPE_ARRAY:
		for objective_value in objectives:
			if typeof(objective_value) != TYPE_DICTIONARY:
				continue
			var objective: Dictionary = objective_value
			var amount := int(objective.get("amount", 1))
			var target := str(objective.get("target", "CLUES")).replace("_", " ").to_upper()
			match str(objective.get("type", "")).to_upper():
				"OPEN_ROUTE":
					summaries.append("OPEN THE MARKED ROUTE")
				"DESTROY_OBSTACLES":
					var obstacle_name := target if not target.is_empty() else "OBSTACLE"
					if amount != 1 and not obstacle_name.ends_with("S"):
						obstacle_name += "S"
					summaries.append("CLEAR %d %s" % [amount, obstacle_name])
				"UNLOCK_DOORS":
					summaries.append("OPEN %d DOORS" % amount)
				"DEFUSE_BOMBS":
					summaries.append("DEFUSE %d BOMBS" % amount)
				"REACH_SCORE":
					summaries.append("REACH %d POINTS" % amount)
				"RESCUE_BABY":
					summaries.append("RESCUE ETHAN")
				"SURVIVE":
					summaries.append("SURVIVE THE ATTACK")
				"CLEAR_ALL_JELLY":
					summaries.append("CLEAR ALL JELLY")
				_:
					var plural := target + "S"
					if target == "KEY":
						plural = "KEYS"
					elif target == "PHONE":
						plural = "PHONES"
					elif target == "FINGERPRINT":
						plural = "FINGERPRINTS"
					elif target == "CLOCK":
						plural = "TIMESTAMPS"
					summaries.append("COLLECT %d %s" % [amount, plural])
	if summaries.is_empty():
		return str(level_data.get("description", "COMPLETE THE INVESTIGATION")).to_upper()
	var summary := ""
	for entry in summaries:
		if not summary.is_empty():
			summary += "  |  "
		summary += entry
	return summary


func _objective_icon_path(target: String) -> String:
	var icons := {
		"KEY": "key_objective_icon.jpeg",
		"PHONE": "phone_evidence_icon.svg",
		"FINGERPRINT": "fingerprint_evidence_icon.jpeg",
		"RECORDER": "recorder_evidence_icon.jpeg",
		"CLOCK": "timer_objective_icon.jpeg",
		"CHAIN": "chain_obstacle_icon.jpeg",
		"LOCK": "locked_padlock_obstacle_icon.jpeg",
		"BOMB": "missile_obstacle_icon.jpeg",
		"MISSILE": "missile_obstacle_icon.jpeg",
		"ELECTRIC_TRAP": "electric_trap_obstacle_icon.jpeg"
	}
	var normalized := target.to_upper()
	if ["CHAIN", "LOCK", "BOMB", "MISSILE", "ELECTRIC_TRAP"].has(normalized):
		return "res://assets/sprites/obstacles/" + str(icons[normalized])
	return "res://assets/sprites/powerups/tiles/" + str(icons.get(normalized, "evidence_document_icon.jpeg"))


func _begin_level(_route_id: String) -> void:
	if _network_gate_busy:
		return
	_network_gate_busy = true
	var internet_available := await _check_internet_connection()
	_network_gate_busy = false
	if not internet_available:
		_show_shop_notice("An internet connection is required to start a level. Connect to Wi-Fi or mobile data, then try again.", "CONNECTION REQUIRED")
		return
	# Ending a leftover story must not re-enter the briefing during this transition.
	_pending_level_id = 0
	_pending_story_id = ""
	_pending_story_queue.clear()
	_pending_route_id = ""
	# A briefing may follow a paused result, restoration or application return.
	# Starting a new attempt must restore processing and remove its old pause UI.
	get_tree().paused = false
	if is_instance_valid(_pause_layer): _pause_layer.queue_free()
	_pause_layer = null
	_configure_player_tools()
	_victory_settled = false
	_victory_bonus_points = 0
	SignalBus.play_sfx.emit("screen_play")
	_turn_reward_notices.clear()
	_victor_warning_pending = false
	_obstacle_resistance_counts.clear()
	_case_file_obstacle.clear()
	var selected_manager := get_node_or_null("Managers/LevelManager")
	var selected_data: Dictionary = selected_manager.get_level_data() if selected_manager != null else {}

	Recovery.start_attempt(_campaign_progress,selected_data,TimeHelper.current_unix_time())
	_persist_campaign_progress()
	_waiting_for_collection = false
	_turn_praise_rank = 0
	if is_instance_valid(_gameplay_effects): _gameplay_effects.clear()
	SignalBus.play_sfx.emit("door_close")
	var gameplay_hud := get_node_or_null("HUD") as CanvasLayer
	if gameplay_hud != null:
		gameplay_hud.visible = true
	if _campaign_layer != null and is_instance_valid(_campaign_layer):
		_campaign_layer.queue_free()
	_campaign_layer = null
	_campaign_map = null
	if _briefing_layer != null and is_instance_valid(_briefing_layer):
		_briefing_layer.queue_free()
	_briefing_layer = null
	if _story_manager != null:
		_story_manager.end_story()
	if _story_layer != null and is_instance_valid(_story_layer):
		_story_layer.queue_free()
	_story_layer = null
	var level_manager := get_node_or_null("Managers/LevelManager")
	var level_data: Dictionary = level_manager.get_level_data() if level_manager != null else {}
	_set_level_background(level_data)
	_booster_dock.visible = true
	var level_music := str(level_data.get("audio", {}).get("music", ""))
	SignalBus.play_music.emit(level_music if not level_music.is_empty() else "case_play")
	var audio_manager := get_node_or_null("Managers/AudioManager")
	if audio_manager != null:
		audio_manager.resume_music()
	_current_level_id = int(level_data.get("level_id", 1))
	_current_route_id = _route_id
	var objective := _get_primary_objective(level_data)
	_evidence_count = 0
	_evidence_goal = int(objective.get("amount", 10))
	var obstacle_items: Array = level_data.get("obstacles", {}).get("items", [])
	_objective_target = str(objective.get("target", "KEY")).to_upper()
	_objective_type = str(objective.get("type", "COLLECT_ITEMS")).to_upper()
	_hud_profile = _resolve_hud_profile(level_data)
	_apply_hud_profile_style()
	if _objective_target_icon != null:
		_objective_target_icon.texture = ResourceManager.load_texture(_objective_icon_path(_objective_target))
	_obstacles_goal = int(level_data.get("obstacles", {}).get("required_clears", obstacle_items.size())) if _objective_type != "DESTROY_OBSTACLES" else 0
	_obstacles_cleared = 0
	if _level_number_label != null:
		_level_number_label.text = "%03d" % _current_level_id
	if _objective_description_label != null:
		_objective_description_label.text = _format_hud_objective_summary(level_data)
	_update_objective_hud()
	_reward_label.text = str(_economy_manager.get_coins() if _economy_manager != null else int(_campaign_progress.get_value("campaign", "coins", 0)))
	for kind in ["rocket", "bomb", "thunder"]:
		_booster_inventory[kind] = _economy_manager.get_booster_count(kind) if _economy_manager != null else int(_campaign_progress.get_value("campaign", "boosters", {}).get(kind, 0))
	_booster_inventory["ethan"] = _economy_manager.get_ethan_count() if _economy_manager != null else int(_campaign_progress.get_value("campaign", "ethan", 0))
	_selected_booster = ""
	_tutorial_booster_kind = ""
	_tutorial_mechanic = ""
	_tutorial_target_cell = Vector2i(-1, -1)
	if _tutorial_overlay != null:
		_tutorial_overlay.hide_tip()
	if _board != null:
		_board.cancel_booster_mode()
		_board.clear_required_swap()
	for kind in _booster_buttons:
		var entry: Dictionary = _booster_buttons[kind]
		(entry["count"] as Label).text = str(int(_booster_inventory[kind]))
		(entry["button"] as BaseButton).disabled = false
	_start_academy_lesson(level_data)
	_refresh_tutorial_controls()
	_reset_idle_hint_timer()
	if level_manager != null:
		level_manager.start_level()
	if _board != null:
		if not (_tutorial_active and ["academy_lesson", "explain_booster", "booster_select", "explain_character_tiles"].has(_tutorial_action)):
			_board.unlock()
	_reset_idle_hint_timer()
	var active_hud := get_node_or_null("HUD") as CanvasLayer
	if active_hud != null:
		active_hud.visible = true


func _on_board_created() -> void:
	var created_board: Board = _board_manager.get_board()
	if created_board == null or created_board == _board:
		return
	_ad_attempt += 1
	_current_level_points = 0
	_clear_bonus_coins = 0
	_ad_revived = false
	_tray_recovery_used = false
	_paid_revived = false
	_attempt_failure_recorded = false
	_attempt_coins_start = _economy_manager.get_coins() if _economy_manager != null else 0
	_result_ad_shown = false
	_board = created_board
	_layout_play_area()
	_board.moves_changed.connect(_on_moves_changed)
	_board.player_interacted.connect(_on_board_player_interacted)
	_board.match_collected.connect(_on_tiles_matched)
	_board.move_rejected.connect(_on_move_rejected)
	_board.turn_resolved.connect(_on_board_turn_resolved)
	_board.special_created.connect(_on_special_created)
	_board.character_arrived.connect(_on_character_arrived)
	_board.tray_booster_requested.connect(_use_tray_booster)
	_board.obstacle_resisted.connect(_on_obstacle_resisted)
	_board.victor_sabotage_resolved.connect(_on_victor_sabotage_resolved)
	_board.ethan_earned.connect(_on_ethan_earned)
	_board.ethan_matched.connect(func(extra_moves: int): _turn_reward_notices.append("ETHAN MATCHED | +%d MOVES" % extra_moves))
	_board.special_activated.connect(_on_special_activated)
	_board.powerup_blast.connect(_on_powerup_blast)
	_board.rocket_combo.connect(_on_rocket_combo)
	_board.tile_burst.connect(_on_tile_burst)
	_board.booster_used.connect(_on_booster_used)
	_board.obstacles_cleared.connect(_on_obstacles_cleared)
	_board.obstacle_damaged.connect(_on_obstacle_damaged)
	_board.tiles_matched_with_cells.connect(_animate_matched_tiles)
	_board.lock()
	_on_moves_changed(_board.get_remaining_moves())


func _on_moves_changed(remaining: int) -> void:
	if remaining > 0 and remaining <= 5:
		SignalBus.play_music.emit("case_pressure")
	_moves_remaining = remaining
	_moves_label.text = str(remaining)


func _on_board_player_interacted() -> void:
	Recovery.touch(_campaign_progress,TimeHelper.current_unix_time())
	_reset_idle_hint_timer()
	if _hint_label != null and _hint_label.text.begins_with("TRY THIS SWAP"):
		_hint_label.text = "MATCH %s | PLAN YOUR NEXT MOVE" % _objective_target.replace("_", " ")


func _reset_idle_hint_timer() -> void:
	if is_instance_valid(_booster_hint_arrow):
		_booster_hint_arrow.queue_free()
		_booster_hint_arrow = null
	if _idle_hint_timer == null:
		return
	_idle_hint_timer.stop()
	if _board != null:
		_board.clear_suggested_move_hint()
	if not _guidance_enabled("hints"): return
	if _tutorial_active or _board == null or _board.is_locked() or _result_layer != null or _case_file_layer != null or _pause_layer != null or _story_layer != null or _briefing_layer != null or _launch_layer != null or (_ads != null and _ads.busy):
		return
	_idle_hint_timer.start()


func _show_idle_move_hint() -> void:
	if not _guidance_enabled("hints"): return
	if _board == null or _board.is_locked() or _tutorial_active or _result_layer != null or _case_file_layer != null or _pause_layer != null or (_ads != null and _ads.busy):
		return
	var target_type := int(Constants.TileType.get(_objective_target, -1)) if _objective_type == "COLLECT_ITEMS" else -1
	if _suggest_tray_booster(target_type):
		return
	var suggested := _board.find_valid_swap_for_type(target_type) if target_type >= 0 else _board.find_valid_swap_near_obstacle()
	if suggested.is_empty():
		suggested = _board.find_valid_swap()
	if suggested.size() != 2:
		return
	_board.show_suggested_move_hint(suggested)
	_hint_label.text = "TRY THIS SWAP | MATCH %s" % _objective_target.replace("_", " ")
	_hint_label.hide()
	_idle_hint_timer.start()


func _suggest_tray_booster(target_type: int) -> bool:
	var route_closed := _board.route_barriers_remaining() > 0
	var suggestion := _board.suggest_tray_booster(_booster_inventory, target_type, route_closed or _objective_type == "DESTROY_OBSTACLES" or _obstacles_cleared < _obstacles_goal, Vector2i.ZERO, route_closed)
	if suggestion.is_empty():
		return false
	var button: Control = _booster_buttons[suggestion.kind]["button"]
	var start := _button_screen_rect(button).get_center()
	var target := _board.get_cell_screen_rect(suggestion.cell).get_center()
	var direction := (target - start).normalized()
	var wing := direction.orthogonal() * 12
	var arrow := Line2D.new()
	_booster_hint_arrow = arrow
	arrow.width = 7
	arrow.default_color = Color("#ffda70")
	arrow.points = PackedVector2Array([start, target, target - direction * 22 + wing, target, target - direction * 22 - wing])
	var hud := get_node("HUD")
	hud.add_child(arrow)
	var pulse := arrow.create_tween().set_loops(3)
	pulse.tween_property(arrow, "modulate:a", 0.35, 0.3)
	pulse.tween_property(arrow, "modulate:a", 1.0, 0.3)
	pulse.finished.connect(arrow.queue_free)
	var button_pulse := button.create_tween().set_loops(3)
	button_pulse.tween_property(button, "modulate", Color("#ffd566"), 0.3)
	button_pulse.tween_property(button, "modulate", Color.WHITE, 0.3)
	return true


func _on_obstacle_resisted(cell: Vector2i, title: String, requirement: String) -> void:
	if _tutorial_active or not is_instance_valid(_case_file_button):
		return
	var attempts := int(_obstacle_resistance_counts.get(cell, 0)) + 1
	_obstacle_resistance_counts[cell] = attempts
	if attempts != 2:
		return
	_case_file_obstacle = {"title": title, "requirement": requirement}
	var pulse := _case_file_button.create_tween().set_loops(3)
	pulse.tween_property(_case_file_button, "modulate", Color("#ffd566"), 0.3)
	pulse.tween_property(_case_file_button, "modulate", Color.WHITE, 0.3)


func _on_board_shuffled() -> void:
	if _board == null or _result_layer != null or _launch_layer != null or _campaign_layer != null:
		return
	var hud := get_node_or_null("HUD") as CanvasLayer
	if hud == null:
		return
	var center := _board.get_cell_screen_rect(Vector2i(_board.get_width() / 2, _board.get_height() / 2)).get_center()
	var notice := Label.new()
	notice.name = "NoMoveNotice"
	notice.text = "NO MOVE!"
	notice.position = center - Vector2(130, 34)
	notice.size = Vector2(260, 68)
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	notice.add_theme_font_override("font", DISPLAY_FONT)
	notice.add_theme_font_size_override("font_size", 38)
	notice.add_theme_color_override("font_color", Color("#fff1b6"))
	notice.add_theme_color_override("font_outline_color", Color("#26394b"))
	notice.add_theme_constant_override("outline_size", 7)
	notice.scale = Vector2(0.65, 0.65)
	notice.pivot_offset = notice.size * 0.5
	hud.add_child(notice)
	var pop := create_tween().set_parallel(true)
	pop.tween_property(notice, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.tween_property(notice, "modulate:a", 0.0, 0.68).set_delay(0.18)
	pop.chain().tween_callback(notice.queue_free)


func _on_coins_changed(coins: int) -> void:
	if _last_recorded_coins >= 0 and coins != _last_recorded_coins:
		preload("res://scripts/economy/BalanceMetrics.gd").record({"event":"earned_coin_change","level":_current_level_id,"before":_last_recorded_coins,"after":coins,"delta":coins-_last_recorded_coins})
	_last_recorded_coins = coins
	if _reward_label != null:
		var from := _displayed_coins
		if _coin_count_tween != null and _coin_count_tween.is_running():
			_coin_count_tween.kill()
		_coin_count_tween = create_tween()
		var paid := _available_purchased_coins()
		_coin_count_tween.tween_method(_set_displayed_coin_count, from, coins + paid, 0.55)
	_campaign_progress.set_value("campaign", "coins", coins)
	_persist_campaign_progress()


func _available_purchased_coins() -> int:
	var account := get_node_or_null("/root/CloudAccount")
	return int(account.wallet) if account != null and account.signed_in() and not account.conflict and is_instance_valid(_account_panel) and _account_panel._owner == account.user_id else 0


func _refresh_available_coins() -> void:
	if _economy_manager != null:
		if _coin_count_tween != null and _coin_count_tween.is_running():
			_coin_count_tween.kill()
		_set_displayed_coin_count(_economy_manager.get_coins() + _available_purchased_coins())


func _set_displayed_coin_count(value: int) -> void:
	_displayed_coins = value
	if _reward_label != null:
		_reward_label.text = str(value)
		var base_size := roundi(29 * clampf(get_viewport_rect().size.x / 720.0, 0.72, 1.0))
		var digit_count := str(value).length()
		_reward_label.add_theme_font_size_override("font_size", maxi(roundi(20 * clampf(get_viewport_rect().size.x / 720.0, 0.72, 1.0)), base_size - maxi(0, digit_count - 4) * 4))


func _on_lives_changed(lives: int) -> void:
	if _lives_label != null:
		var game_config: Dictionary = ConfigLoader.load_config(Constants.ConfigPaths.GAME)
		var maximum_lives := int(game_config.get("max_lives", 5))
		_lives_label.text = "%d/%d" % [lives, maximum_lives]
	_campaign_progress.set_value("campaign", "lives", lives)
	_persist_campaign_progress()
	if is_instance_valid(_result_layer):
		var recovery_button := _result_layer.find_child("RetryOrLifeButton", true, false) as Button
		if recovery_button != null:
			recovery_button.text = _retry_life_caption(lives)


func _retry_life_caption(lives: int) -> String:
	if lives > 0:
		return "RETRY CASE"
	var life_price := int(_coin_shop.price_for("life", self)) if is_instance_valid(_coin_shop) else 0
	return "GET 1 LIFE | %d COINS" % life_price if life_price > 0 else "GET 1 LIFE TO RETRY"


func _retry_or_open_life_shop() -> void:
	if _economy_manager != null and _economy_manager.get_lives() <= 0:
		_show_life_shop()
		return
	_retry_current_level()


func _on_ethan_changed(count: int) -> void:
	if count > 0:
		_campaign_progress.set_value("tool_unlocks", "ethan", true)
	_booster_inventory["ethan"] = count
	if _booster_buttons.has("ethan"):
		var count_label := _booster_buttons["ethan"]["count"] as Label
		count_label.text = str(count)
		count_label.scale = Vector2(1.15, 1.15)
		var pop := create_tween()
		pop.tween_property(count_label, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_campaign_progress.set_value("campaign", "ethan", count)
	if count > 0:
		_configure_player_tools()
		_refresh_tutorial_controls()
	_persist_campaign_progress()


func _on_boosters_changed(boosters: Dictionary) -> void:
	for kind in ["rocket", "bomb", "thunder"]:
		if int(boosters.get(kind, 0)) > int(_booster_inventory.get(kind, 0)):
			_campaign_progress.set_value("tool_unlocks", kind, true)
		_booster_inventory[kind] = int(boosters.get(kind, 0))
		if _booster_buttons.has(kind):
			var count_label := _booster_buttons[kind]["count"] as Label
			count_label.text = str(int(_booster_inventory[kind]))
			count_label.scale = Vector2(1.15, 1.15)
			var pop := create_tween()
			pop.tween_property(count_label, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_configure_player_tools()
	_refresh_tutorial_controls()
	_save_inventory_progress()


func _configure_player_tools() -> void:
	var manager := get_node_or_null("Managers/LevelManager")
	if manager == null or manager.get_level_data().is_empty(): return
	var data := preload("res://scripts/game/PlayerTools.gd").apply(manager.get_level_data(), _campaign_progress)
	manager.update_player_tools(data.settings, data.powerups)
	if is_instance_valid(_board):
		_board._level_data["settings"] = data.settings.duplicate(true)
		_board._level_data["powerups"] = data.powerups.duplicate(true)


func _save_inventory_progress() -> void:
	var saved: Dictionary = {}
	for kind in ["rocket", "bomb", "thunder"]:
		saved[kind] = _economy_manager.get_booster_count(kind) if _economy_manager != null else int(_booster_inventory.get(kind, 0))
	_campaign_progress.set_value("campaign", "boosters", saved)
	if _economy_manager != null:
		_campaign_progress.set_value("campaign", "ethan", _economy_manager.get_ethan_count())
	_persist_campaign_progress()


func _open_booster_shop(kind: String) -> void:
	if is_instance_valid(_coin_shop):
		_coin_shop.open(self, kind)


func _update_objective_hud() -> void:
	if _objective_label == null:
		return
	var progress_text := "%d / %d" % [mini(_evidence_count, _evidence_goal), _evidence_goal]
	if _objective_type == "OPEN_ROUTE":
		progress_text = ""
	if is_instance_valid(_board) and not _board._level_data.get("board", {}).get("route_cells", []).is_empty():
		var remaining := _board.route_barriers_remaining()
		progress_text += ("\n" if not progress_text.is_empty() else "") + ("ROUTE OPEN" if remaining == 0 else "%d ON ROUTE" % remaining)
	if _obstacles_goal > 0:
		progress_text += "\n%d / %d BLOCKERS" % [_obstacles_cleared, _obstacles_goal]
	_objective_label.text = progress_text
	if _blocker_label != null:
		_blocker_label.text = ""


func _mission_objectives_complete() -> bool:
	return _evidence_count >= _evidence_goal and _obstacles_cleared >= _obstacles_goal and (not is_instance_valid(_board) or _board.route_barriers_remaining() == 0)


func _effects() -> GameplayEffects:
	if not is_instance_valid(_gameplay_effects):
		_gameplay_effects = GameplayEffects.new()
		add_child(_gameplay_effects)
		_gameplay_effects.collections_finished.connect(func():
			if _waiting_for_collection: _evaluate_level_end())
	return _gameplay_effects


func _animate_matched_tiles(tile_types: Array, cells: Array) -> void:
	var target_enum := int(Constants.TileType.get(_objective_target, -1))
	var groups: Dictionary = {}
	for index in range(mini(tile_types.size(),cells.size())):
		var kind := int(tile_types[index])
		if kind != target_enum and not [int(Constants.TileType.ETHAN),int(Constants.TileType.DETECTIVE),int(Constants.TileType.VICTOR)].has(kind): continue
		if kind != target_enum:
			if kind == int(Constants.TileType.ETHAN) and groups.get(kind, []).size() >= int(_last_character_rewards.get("ethan",0)): continue
			if kind == int(Constants.TileType.DETECTIVE) and groups.get(kind, []).size() >= int(_last_character_rewards.get("detective",0)): continue
			if kind == int(Constants.TileType.VICTOR) and groups.get(kind, []).size() >= int(_last_character_rewards.get("victor",0)): continue
		if not groups.has(kind): groups[kind] = []
		groups[kind].append(_board.get_cell_screen_rect(cells[index]).get_center())
	for kind in groups:
		var target: Control = _objective_target_icon if _objective_target_icon != null else _objective_label
		var texture_path := _objective_icon_path(_objective_target)
		var value := 1
		if kind == int(Constants.TileType.VICTOR):
			target = _reward_label
			texture_path = "res://assets/sprites/ui/icons/coins_icon.png"
			value = int(ConfigLoader.load_config(Constants.ConfigPaths.ECONOMY).get("character_rewards",{}).get("victor_coins_per_tile",2))
		elif kind in [int(Constants.TileType.ETHAN),int(Constants.TileType.DETECTIVE)]:
			target = _booster_buttons["ethan"]["button"]
			texture_path = "res://assets/sprites/characters/%s" % ("ethan_portrait_cutout.png" if kind == int(Constants.TileType.ETHAN) else "detective_portrait_cutout.png")
		var origins: Array[Vector2] = []
		for point in groups[kind]: origins.append(point)
		var arrival_sound := "objective_collected" if kind == target_enum else ""
		if kind == int(Constants.TileType.VICTOR):
			arrival_sound = "clue_collected"
		elif kind in [int(Constants.TileType.ETHAN),int(Constants.TileType.DETECTIVE)]:
			arrival_sound = "rescue_assist"
		_effects().collect(ResourceManager.load_texture(texture_path),origins,target,value,arrival_sound)
	if tile_types.size() >= 5 and not cells.is_empty():
		_effects().burst(_board.get_cell_screen_rect(cells[cells.size()/2]).get_center(),75,Color("#ffe082"))


func _on_tile_burst(cell: Vector2i) -> void:
	if _board == null or not _board.is_inside(cell):
		return
	var tile: Tile = _board.get_tile(cell)
	var tint := Color("#ffd45b")
	if tile != null:
		var colors := [Color("#ff8a65"),Color("#55d8ff"),Color("#e68aff"),Color("#9ff078"),Color("#ffd45b"),Color("#ff78a5")]
		tint = colors[posmod(int(tile.get_tile_type()),colors.size())]
	_effects().tile_burst(_board.get_cell_screen_rect(cell).get_center(),tint)
	_effects().haptic(10,0.24)
	SignalBus.play_sfx.emit("tile_burst")


func _on_rocket_combo(origins: Array, cells: Array) -> void:
	if _board == null:
		return
	var launch_points: Array[Vector2] = []
	var hit_points: Array[Vector2] = []
	for cell in origins:
		launch_points.append(_board.get_cell_screen_rect(cell).get_center())
	for cell in cells:
		hit_points.append(_board.get_cell_screen_rect(cell).get_center())
	_effects().rocket_salvo(launch_points,hit_points)
	_effects().haptic(58,0.88)
	_board.play_celebration_shake(1.8)


func _on_powerup_blast(kind: String, cell: Vector2i) -> void:
	SignalBus.play_sfx.emit("powerup_" + kind)
	var first := _board.get_cell_screen_rect(Vector2i.ZERO)
	var last := _board.get_cell_screen_rect(Vector2i(_board.get_width()-1,_board.get_height()-1))
	_effects().powerup("bomb" if kind == "ethan" else kind,_board.get_cell_screen_rect(cell).get_center(),first.merge(last))
	_board.play_celebration_shake(1.6 if kind in ["bomb","thunder","ethan"] else 1.2)
	_effects().haptic(38,0.68)


func _persist_campaign_progress() -> void:
	if _progress_transaction:
		return
	_campaign_progress.set_value("campaign", "highest_unlocked_level", _highest_unlocked_level)
	_campaign_progress.set_value("campaign", "completed_levels", _completed_levels)
	if _economy_manager != null:
		_campaign_progress.set_value("campaign", "life_regeneration_time", _economy_manager.get_life_clock())
	var error := CampaignProgressStore.write(_campaign_progress, CAMPAIGN_PROGRESS_PATH)
	if error != OK:
		push_error("Could not save campaign progress: %s" % error_string(error))
	elif is_instance_valid(_account_panel):
		_account_panel.local_changed()


func _on_tiles_matched(tile_types: Array) -> void:
	_current_level_points += tile_types.size() * 100
	_effects().haptic(30 if tile_types.size() >= 6 else 17,0.56 if tile_types.size() >= 6 else 0.34)
	var feedback_caption := ""
	var feedback_sound := ""
	var shake_board := false
	var character_rewards := {"ethan": 0, "detective": 0, "victor": 0}
	var character_config: Dictionary = ConfigLoader.load_config(Constants.ConfigPaths.ECONOMY).get("character_rewards", {})
	var target_enum := int(Constants.TileType.get(_objective_target, -1))
	for tile_type in tile_types:
		if _objective_type == "COLLECT_ITEMS" and int(tile_type) == target_enum:
			_evidence_count += 1
	var reward_notices: Array[String] = []
	var ethan_matches := int(character_rewards["ethan"])
	var detective_matches := int(character_rewards["detective"])
	var victor_matches := int(character_rewards["victor"])
	if ethan_matches + detective_matches + victor_matches > 0:
		_discover_journal_fact("characters", 0)
	_last_character_rewards = character_rewards.duplicate()
	if ethan_matches + detective_matches > 0:
		_discover_journal_fact("characters", 1)
	if victor_matches > 0:
		_discover_journal_fact("characters", 2)
	if ethan_matches > 0:
		reward_notices.append("ETHAN +%d WILDCARD GIFT%s" % [ethan_matches, "" if ethan_matches == 1 else "S"])
	if detective_matches > 0:
		reward_notices.append("DETECTIVE +%d ETHAN GIFT%s" % [detective_matches, "" if detective_matches == 1 else "S"])
	if victor_matches > 0:
		reward_notices.append("VICTOR +%d ETHAN COINS" % (victor_matches * int(character_config.get("victor_coins_per_tile",2))))
	var special_reward_text := " | ".join(reward_notices)
	var wave := clampi(_board._match_waves, 1, 3) if _board != null else 1
	SignalBus.play_sfx.emit("tile_match" if wave == 1 else "tile_match_%d" % wave)
	var rank := 0
	if tile_types.size() >= 12:
		feedback_caption = "WONDERFUL!"
		feedback_sound = "match_wonderful"
		rank = 3
		shake_board = true
	elif tile_types.size() >= 9:
		feedback_caption = "EXCELLENT!"
		feedback_sound = "match_great"
		rank = 2
		shake_board = true
	elif tile_types.size() >= 6:
		feedback_caption = "NICE!"
		feedback_sound = "match_nice"
		rank = 1
		shake_board = true
	if ethan_matches > 0:
		feedback_caption = "THANK YOU!"
		feedback_sound = "match_thank_you"
		rank = 4
	if rank <= _turn_praise_rank:
		feedback_caption = ""
	else:
		_turn_praise_rank = rank
	_evidence_count = mini(_evidence_count, _evidence_goal)
	_update_objective_hud()
	if _mission_objectives_complete():
		_hint_label.text = "GOAL REACHED | Wrapping up the investigation..."
	elif not special_reward_text.is_empty() and not _tutorial_active:
		_hint_label.text = special_reward_text
	elif not _tutorial_active:
		_hint_label.text = "CLUES | %d of %d %s collected" % [_evidence_count, _evidence_goal, _objective_target.replace("_", " ").to_lower()]
	if not feedback_caption.is_empty():
		_show_match_feedback(feedback_caption, feedback_sound, shake_board)


func _on_move_rejected() -> void:
	SignalBus.play_sfx.emit("invalid_move")
	var reason := _board.get_move_rejection_reason() if _board != null else "no_match"
	var caption: String = {"blocked":"Clear the blocker first", "not_adjacent":"Swap neighboring tiles", "tutorial":"Follow the highlighted move", "booster_target":"Use the highlighted tile"}.get(reason, "No match - try another swap")
	_hint_label.text = caption
	_hint_label.hide()
	_effects().notice(caption, DISPLAY_FONT)


func _show_match_feedback(caption: String, sound_id: String, shake_board: bool) -> void:
	if not sound_id.is_empty(): SignalBus.play_sfx.emit(sound_id)
	_hint_label.text = caption
	_hint_label.add_theme_color_override("font_color", Color("#ffe279"))
	_effects().praise(caption,DISPLAY_FONT)
	if shake_board and _board != null:
		var intensity := 0.9 if caption == "NICE!" else (1.5 if caption == "WONDERFUL!" else 1.2)
		_board.play_celebration_shake(intensity)


func _on_ethan_earned(reason: String) -> void:
	if reason != "EIGHT-WAVE CASCADE" or _suppress_character_rewards_this_turn or _economy_manager == null: return
	_discover_journal_fact("characters", 0)
	_economy_manager.add_ethan(1)
	_persist_campaign_progress()
	SignalBus.play_sfx.emit("ethan_earned")
	_turn_reward_notices.append("INCREDIBLE CASCADE | ETHAN +1 IN TRAY")


func _on_character_arrived(kind: String) -> void:
	SignalBus.play_sfx.emit("ethan_earned" if kind == "ethan" else "victor_arrived")
	_discover_journal_fact("characters", 0)
	if kind == "victor":
		_victor_warning_pending = true
	else:
		_turn_reward_notices.append("ETHAN IS HERE | Wildcard: Ethan + two matching tiles")


func _on_victor_sabotage_resolved(moves_lost: int) -> void:
	if moves_lost > 0:
		_turn_reward_notices.append("VICTOR COST YOU %d MOVES" % moves_lost)
	elif _moves_remaining > 0:
		_turn_reward_notices.append("VICTOR STOPPED")


func _on_special_created(kind: String) -> void:
	if kind == "thunder":
		if not _turn_reward_notices.has("FIVE IN A ROW | THUNDER CREATED"):
			_turn_reward_notices.append("FIVE IN A ROW | THUNDER CREATED")
	_record_daily_mission("specials", 1)
	_discover_journal_fact(kind, 0)
	SignalBus.play_sfx.emit("special_%s_created" % kind)
	_special_moves_created += 1
	var rewards: Array = []
	if _reward_manager != null:
		rewards = _reward_manager.grant_special_move(kind, _special_moves_created, int(_booster_inventory.get(kind, 0)))
	var coin_reward := 0
	var earned_booster := false
	var milestone := _reward_manager.get_special_move_milestone() if _reward_manager != null else 0
	for reward in rewards:
		if int(reward.get("type", -1)) == int(Constants.RewardType.COINS):
			coin_reward += int(reward.get("amount", 0))
		elif int(reward.get("type", -1)) == int(Constants.RewardType.BOOSTER):
			earned_booster = true
	if _reward_manager == null and _economy_manager != null:
		var reward_config: Dictionary = ConfigLoader.load_config(Constants.ConfigPaths.REWARDS).get("special_move", {})
		coin_reward = maxi(0, int(reward_config.get("coins_per_creation", 0)))
		milestone = maxi(0, int(reward_config.get("booster_every", 0)))
		earned_booster = milestone > 0 and _special_moves_created % milestone == 0
		if earned_booster and int(_booster_inventory.get(kind, 0)) >= int(reward_config.get("milestone_stock_limit", 2147483647)):
			earned_booster = false
			coin_reward += maxi(0, int(reward_config.get("stocked_milestone_coins", 0)))
		_economy_manager.add_coins(coin_reward)
		if earned_booster:
			_economy_manager.add_booster(kind, maxi(1, int(reward_config.get("milestone_booster_amount", 1))))
	_campaign_progress.set_value("campaign", "special_moves_created", _special_moves_created)
	_persist_campaign_progress()
	var supply_progress := _special_moves_created % milestone if milestone > 0 else 0
	var reward_note := ""
	if earned_booster:
		reward_note = " | AMARA SUPPLY: +1 %s" % kind.to_upper()
	elif milestone > 0 and (supply_progress > 0 or coin_reward == 0):
		reward_note = " | SUPPLY %d / %d" % [supply_progress, milestone]
	_hint_label.text = "SPECIAL PIECE CREATED%s%s" % [(" | +%d COINS" % coin_reward) if coin_reward > 0 else "", reward_note]
	_hint_label.add_theme_color_override("font_color", Color("#8df4ff"))
	_hint_label.scale = Vector2(0.75, 0.75)
	var pop := create_tween()
	pop.tween_property(_hint_label, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_special_activated(kind: String) -> void:
	_discover_journal_fact(kind, 1)


func _settled_turn_reward_notices() -> Array[String]:
	var notices := _turn_reward_notices.duplicate()
	# Arrival is queued before cascades; Ethan may already have matched by now.
	if _board == null or not _board.get_all_tiles().any(func(tile): return int(tile.get_tile_type()) == Constants.TileType.ETHAN):
		notices.erase("ETHAN IS HERE | Wildcard: Ethan + two matching tiles")
	return notices


func _on_board_turn_resolved() -> void:
	var earned_notices := _settled_turn_reward_notices()
	_turn_reward_notices.clear()
	var show_victor_warning := _victor_warning_pending
	_victor_warning_pending = false
	_turn_praise_rank = 0
	_suppress_character_rewards_this_turn = false
	_discover_journal_fact("first_moves", 1)
	_discover_journal_fact("first_moves", 2)
	if _tutorial_skip_pending:
		_tutorial_skip_pending = false
		_finish_tutorial()
		return
	if _result_layer != null:
		return
	var tutorial_result_pending := _tutorial_active and ["guided_swap", "booster_resolving", "activate_special"].has(_tutorial_action)
	if (_mission_objectives_complete() or _moves_remaining <= 0) and not tutorial_result_pending:
		_evaluate_level_end()
		return
	if show_victor_warning:
		var warning := "Hit Victor with a special next turn\nor he takes 2 moves."
		if not _board.uses_victor_sabotage():
			warning = "Swapping him costs a move\nand replaces the board pieces."
		_effects().notice("DANGER: VICTOR ON THE BOARD\n" + warning, DISPLAY_FONT, true)
	elif not _tutorial_active and not earned_notices.is_empty():
		_effects().notice("\n".join(earned_notices), DISPLAY_FONT)
	if _tutorial_active:
		if _tutorial_action == "guided_swap":
			if _tutorial_mechanic == "create_rocket":
				_show_tutorial_special_created()
			elif _tutorial_mechanic == "damage_obstacle":
				_show_tutorial_obstacle_result()
			elif _current_level_id == 1:
				_show_tutorial_goal_feedback()
			else:
				_finish_tutorial()
		elif _tutorial_action == "booster_resolving":
			_show_tutorial_booster_result()
		elif _tutorial_action == "activate_special":
			_show_tutorial_special_result()
	if not tutorial_result_pending:
		_evaluate_level_end()
	if _result_layer == null:
		if not _tutorial_active and _moves_remaining > 0 and _moves_remaining <= maxi(4, int(_board._level_data.get("moves", {}).get("total", 0)) / 3):
			var target_type := int(Constants.TileType.get(_objective_target, -1)) if _objective_type == "COLLECT_ITEMS" else -1
			_reset_idle_hint_timer()
			if _guidance_enabled("hints") and _suggest_tray_booster(target_type):
				_idle_hint_timer.stop()
			return
		_reset_idle_hint_timer()


func _show_tutorial_goal_feedback() -> void:
	_tutorial_action = "explain_goal"
	if _board != null:
		_board.lock()
	var hud_target := _moves_label.get_global_rect().merge(_objective_label.get_global_rect())
	var message := "%d moves left. You collected %d of %d keys. Match the goal symbol!"
	_show_tutorial_tip(
		message % [_moves_remaining, _evidence_count, _evidence_goal],
		hud_target,
		"DAVID",
		"res://assets/sprites/characters/david_portrait_v2.png",
		true
	)
	_refresh_tutorial_controls()


func _show_tutorial_obstacle_result() -> void:
	_tutorial_action = "explain_obstacle"
	if _board != null:
		_board.lock()
	var level_manager := get_node_or_null("Managers/LevelManager")
	var level_data: Dictionary = level_manager.get_level_data() if level_manager != null else {}
	var obstacles: Array = level_data.get("obstacles", {}).get("items", [])
	var target_rect := _objective_label.get_global_rect()
	var message := "One layer down! Match beside the blocker again to break it."
	if not obstacles.is_empty():
		var obstacle: Dictionary = obstacles[0]
		var cell := Vector2i(int(obstacle.get("x", -1)), int(obstacle.get("y", -1)))
		target_rect = _board.get_cell_screen_rect(cell)
		var obstacle_name := str(obstacle.get("type", "obstacle")).replace("_", " ").to_upper()
		message = "%s hit! Match beside it again to remove the next layer." % obstacle_name
	_tutorial_action = "explain_obstacle"
	_show_tutorial_tip(message, target_rect, "DAVID", "res://assets/sprites/characters/david_portrait_v2.png", true)


func _show_tutorial_special_created() -> void:
	var special_cell := _board.find_powerup_cell() if _board != null else Vector2i(-1, -1)
	if special_cell.x < 0:
		_finish_tutorial()
		return
	var neighbor := special_cell + Vector2i.RIGHT
	if not _board.is_inside(neighbor):
		neighbor = special_cell + Vector2i.LEFT
	if not _board.is_inside(neighbor):
		neighbor = special_cell + Vector2i.DOWN
	if not _board.is_inside(neighbor):
		neighbor = special_cell + Vector2i.UP
	if not _board.is_inside(neighbor):
		_finish_tutorial()
		return
	_tutorial_action = "activate_special"
	_board.set_required_swap([special_cell, neighbor])
	_board.unlock()
	var target_rect := _board.get_cell_screen_rect(special_cell).merge(_board.get_cell_screen_rect(neighbor))
	_show_tutorial_tip("A Rocket! Swap it with the glowing neighbor to clear a cross.", target_rect, "DAVID", "res://assets/sprites/characters/david_portrait_v2.png")


func _show_tutorial_special_result() -> void:
	_tutorial_action = "explain_special_result"
	if _board != null:
		_board.lock()
	_show_tutorial_tip("The Rocket cleared a row and column. Aim the next one at your goal!", _objective_label.get_global_rect(), "DAVID", "res://assets/sprites/characters/david_portrait_v2.png", true)


func _show_tutorial_booster_result() -> void:
	_tutorial_action = "explain_booster_result"
	if _board != null:
		_board.lock()
	var consequence := "The rocket clears its row and column."
	match _tutorial_booster_kind:
		"bomb": consequence = "The bomb clears pieces around the target."
		"thunder": consequence = "Thunder clears every piece of the chosen type."
		"ethan": consequence = "The gift placed Ethan near useful clues. He completes a match with two identical neighbors and grants five moves."
	_show_tutorial_tip("%s You kept your moves!" % consequence, _objective_label.get_global_rect(), "DAVID", "res://assets/sprites/characters/david_portrait_v2.png", true)


func _on_tutorial_acknowledged() -> void:
	if _tutorial_action == "campaign_map_intro":
		_tutorial_action = ""
		if _tutorial_overlay != null:
			_tutorial_overlay.hide_tip()
		call_deferred("_present_feature_spotlight")
		return
	if not _tutorial_active:
		return
	if _tutorial_action == "academy_lesson":
		_complete_academy_lesson()
		var pending := _academy_pending_level
		_academy_pending_level = {}
		_start_practice_tutorial(pending)
		if not _tutorial_active:
			_board.unlock()
	elif _tutorial_action == "mission_briefing":
		_finish_tutorial()
	elif _tutorial_action == "explain_booster":
		_show_tutorial_booster_selection()
	elif _tutorial_action == "explain_goal":
		_finish_tutorial()
	elif _tutorial_action == "explain_obstacle":
		_finish_tutorial()
	elif _tutorial_action == "explain_special_created":
		_show_tutorial_special_created()
	elif _tutorial_action == "explain_character_tiles":
		_finish_tutorial()
	elif _tutorial_action == "explain_special_result" or _tutorial_action == "explain_booster_result":
		_finish_tutorial()


func _show_tutorial_booster_selection() -> void:
	if _economy_manager != null and _economy_manager.get_booster_count(_tutorial_booster_kind) <= 0:
		_economy_manager.add_booster(_tutorial_booster_kind, 1)
	_tutorial_action = "booster_select"
	_board.lock()
	_refresh_tutorial_controls()
	_show_tutorial_tip(
		"Tap the glowing %s booster below. Then choose the marked piece on the board." % _tutorial_booster_kind,
		_button_screen_rect(_booster_buttons[_tutorial_booster_kind]["button"]),
		"DAVID",
		"res://assets/sprites/characters/david_portrait_v2.png"
	)


func _finish_tutorial() -> void:
	_tutorial_skip_pending = false
	if _tutorial_active and _current_level_id > 0 and _guidance_enabled("tutorials"):
		_campaign_progress.set_value("tutorials", str(_current_level_id), true)
		_persist_campaign_progress()
	_tutorial_active = false
	_tutorial_action = ""
	_tutorial_pause_open = false
	_tutorial_booster_kind = ""
	_tutorial_mechanic = ""
	_tutorial_target_cell = Vector2i(-1, -1)
	if _tutorial_overlay != null:
		_tutorial_overlay.hide_tip()
	_hint_label.text = "FIELD BRIEFING COMPLETE | Follow the goal card, David."
	_refresh_tutorial_controls()
	if _board != null:
		_board.clear_required_swap()
		_board.cancel_booster_mode()
		_board.unlock()
	_selected_booster = ""
	_reset_idle_hint_timer()
	call_deferred("_evaluate_level_end")


func _refresh_tutorial_controls() -> void:
	if _pause_button != null:
		_pause_button.disabled = _tutorial_active and _tutorial_action != "pause"
	if _case_file_button != null:
		_case_file_button.disabled = _tutorial_active and _tutorial_action != "field_guide"
	for kind in _booster_buttons:
		var entry: Dictionary = _booster_buttons[kind]
		var button := entry["button"] as BaseButton
		button.visible = true
		var tutorial_allows: bool = not _tutorial_active or (_tutorial_action == "booster_select" and kind == _tutorial_booster_kind)
		var level_manager := get_node_or_null("Managers/LevelManager")
		var data: Dictionary = level_manager.get_level_data() if level_manager != null else {}
		var unlocked: bool = data.get("settings", {}).get("available_boosters", []).has(kind)
		button.get_parent().visible = unlocked
		button.disabled = not tutorial_allows or not unlocked


func _on_booster_pressed(kind: String) -> void:
	if _tutorial_active and not (_tutorial_action == "booster_select" and kind == _tutorial_booster_kind):
		return
	if _board == null:
		return
	if _booster_confirm != null or (_board.is_locked() and not _tutorial_active):
		return
	if int(_booster_inventory.get(kind, 0)) <= 0:
		_open_booster_shop(kind)
		return
	if kind == "ethan":
		_use_tray_booster(kind, Vector2i(-1, -1))
		return
	if _selected_booster == kind:
		_cancel_booster_targeting()
		return
	_selected_booster = kind
	if _tutorial_active:
		_tutorial_action = "booster_target"
		_tutorial_target_cell = Vector2i(_board.get_width() / 2, _board.get_height() / 2)
		_board.set_required_booster_target(_tutorial_target_cell)
		_board.unlock()
		_board.set_booster_mode(kind)
		var target_rect := _board.get_cell_screen_rect(_tutorial_target_cell)
		var message := "Tap the glowing piece to use %s. This applies its effect at your chosen target." % kind.capitalize()
		_hint_label.text = "BOOSTER TRAINING | TARGET THE GLOWING PIECE"
		_show_tutorial_tip(message, target_rect, "DAVID", "res://assets/sprites/characters/david_portrait_v2.png")
		_refresh_tutorial_controls()
		return
	_show_booster_confirmation(kind)


func _show_booster_confirmation(kind: String) -> void:
	_board.lock()
	var descriptions := {
		"rocket": "Tap a tile to clear its row and column.",
		"bomb": "Tap a tile to blast the tiles around it.",
		"thunder": "Tap a tile. Every tile like it disappears.",
		"ethan": "Tap Ethan to uncover nearby evidence."
	}
	_booster_confirm_layer = CanvasLayer.new()
	_wire_screen_audio(_booster_confirm_layer)
	_booster_confirm_layer.name = "BoosterConfirmationLayer"
	_booster_confirm_layer.layer = 38
	_booster_confirm_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_booster_confirm_layer)
	_booster_confirm = IllustratedPopup.new()
	_booster_confirm.name = "BoosterUseConfirmation"
	_booster_confirm_layer.add_child(_booster_confirm)
	var booster_art := "res://assets/sprites/characters/ethan_portrait_cutout.png" if kind == "ethan" else "res://assets/sprites/powerups/%s_powerup_icon.jpeg" % kind
	_booster_confirm.set_card_context(
		"%s READY" % kind.capitalize(),
		booster_art,
		"USE NOW"
	)
	_booster_confirm.acknowledged.connect(_confirm_booster_use.bind(kind), CONNECT_ONE_SHOT)
	_booster_confirm.skipped.connect(_cancel_booster_dialog, CONNECT_ONE_SHOT)
	_booster_confirm.show_tip(
		"%d in your tray. %s" % [int(_booster_inventory.get(kind, 0)), descriptions.get(kind, "Tap a tile to use this booster.")],
		Rect2(), "DAVID", "res://assets/sprites/characters/david_portrait_v2.png", true, true
	)


func _confirm_booster_use(kind: String) -> void:
	_booster_confirm = null
	if is_instance_valid(_booster_confirm_layer):
		_booster_confirm_layer.queue_free()
	_booster_confirm_layer = null
	_selected_booster = kind
	_board.unlock()
	_board.set_booster_mode(kind)
	_hint_label.text = "TAP A TILE TO USE %s  |  TAP THE BOOSTER AGAIN TO CANCEL" % kind.to_upper()


func _cancel_booster_dialog() -> void:
	_booster_confirm = null
	if is_instance_valid(_booster_confirm_layer):
		_booster_confirm_layer.queue_free()
	_booster_confirm_layer = null
	_selected_booster = ""
	if _board != null:
		_board.unlock()


func _use_tray_booster(kind: String, cell: Vector2i) -> void:
	var board_at_request := _board
	var moves_at_request := _moves_remaining
	if not is_instance_valid(board_at_request) or _board != board_at_request or _result_layer != null or _moves_remaining != moves_at_request or int(_booster_inventory.get(kind, 0)) <= 0:
		return
	board_at_request.lock()
	var internet_available := await _check_internet_connection()
	if not is_instance_valid(board_at_request):
		return
	board_at_request.unlock()
	if _board != board_at_request or _result_layer != null or _moves_remaining != moves_at_request or int(_booster_inventory.get(kind, 0)) <= 0:
		return
	if not internet_available:
		_cancel_booster_targeting()
		_show_shop_notice("Connect to the internet to use a tray booster. No booster was used.", "CONNECTION REQUIRED")
		return
	if kind == "ethan":
		if not _board.use_ethan_gift():
			_effects().notice("Ethan cannot be placed right now. Your gift is saved.", DISPLAY_FONT)
	elif _selected_booster == kind:
		_board.use_booster_at(kind, cell)


func _check_internet_connection() -> bool:
	# Local editor and developer runs must remain usable for authoring and QA.
	if Engine.is_editor_hint() or OS.has_feature("editor") or preload("res://scripts/debug/DeveloperTools.gd").enabled():
		return true
	var request := HTTPRequest.new()
	request.process_mode = Node.PROCESS_MODE_ALWAYS
	request.timeout = 5.0
	add_child(request)
	var error := request.request("https://connectivitycheck.gstatic.com/generate_204")
	if error != OK:
		request.queue_free()
		return false
	var response: Array = await request.request_completed
	request.queue_free()
	return int(response[0]) == HTTPRequest.RESULT_SUCCESS and int(response[1]) == 204


func _cancel_booster_targeting() -> void:
	if _board != null:
		_board.cancel_booster_mode()
		_board.unlock()
	_selected_booster = ""
	_hint_label.text = "BOOSTER CANCELLED | No item was used."


func _on_booster_used(kind: String) -> void:
	_suppress_character_rewards_this_turn = true
	_discover_journal_fact("characters" if kind == "ethan" else kind, 3 if kind == "ethan" else 2)
	_selected_booster = ""
	_hint_label.text = "%s USED" % kind.to_upper()
	_booster_inventory[kind] = maxi(0, int(_booster_inventory.get(kind, 0)) - 1)
	if _economy_manager != null:
		if kind == "ethan":
			_economy_manager.use_ethan()
		else:
			_economy_manager.use_booster(kind)
	_save_inventory_progress()
	var entry: Dictionary = _booster_buttons.get(kind, {})
	if not entry.is_empty():
		(entry["count"] as Label).text = str(int(_booster_inventory[kind]))
	_refresh_tutorial_controls()
	if _tutorial_active and _tutorial_action == "booster_target":
		_tutorial_action = "booster_resolving"
		if _tutorial_overlay != null:
			_tutorial_overlay.hide_tip()


func _show_tutorial_tip(message: String, target_rect: Rect2, speaker: String = "DAVID", portrait_path: String = "", needs_acknowledgement: bool = false) -> void:
	if target_rect.size.x <= 0.0 or target_rect.size.y <= 0.0:
		return
	if _tutorial_overlay == null or not is_instance_valid(_tutorial_overlay):
		var layer := CanvasLayer.new()
		layer.name = "GuidedTutorial"
		layer.layer = 18
		add_child(layer)
		_tutorial_overlay = TutorialOverlay.new()
		_tutorial_overlay.acknowledged.connect(_on_tutorial_acknowledged)
		_tutorial_overlay.skipped.connect(_skip_tutorial)
		_tutorial_overlay.help_settings_requested.connect(_show_help_settings)
		_tutorial_overlay.page_presented.connect(_on_tutorial_page_presented)
		layer.add_child(_tutorial_overlay)
	var board_action := ["guided_swap", "activate_special", "booster_target"].has(_tutorial_action)
	var tap_action := board_action or ["campaign_map_intro", "settings", "pause", "field_guide", "booster_select"].has(_tutorial_action)
	_tutorial_overlay.show_tip(message, target_rect, speaker, portrait_path if not portrait_path.is_empty() else "res://assets/sprites/characters/david_portrait_v2.png", needs_acknowledgement, board_action, tap_action)


func _button_screen_rect(button: Control) -> Rect2:
	return button.get_global_rect()


func _on_obstacles_cleared(amount: int) -> void:
	_record_daily_mission("blockers", amount)
	if _objective_type == "DESTROY_OBSTACLES":
		_evidence_count = mini(_evidence_goal, _evidence_count + amount)
	else:
		_obstacles_cleared = mini(_obstacles_goal, _obstacles_cleared + amount)
	_update_objective_hud()
	if _mission_objectives_complete():
		_hint_label.text = "ALL GOALS REACHED | Wrapping up the investigation..."


func _on_obstacle_damaged(cell: Vector2i, remaining_health: int, destroyed: bool) -> void:
	if _board == null:
		return
	if destroyed:
		SignalBus.play_sfx.emit("obstacle_destroyed")
		_board.play_celebration_shake(1.4)
	var obstacle: Obstacle = _board._obstacles.get(cell)
	if is_instance_valid(obstacle):
		var kinds := {Constants.ObstacleType.CHAIN: ["chain", 1], Constants.ObstacleType.LOCK: ["lock", 0], Constants.ObstacleType.BOMB: ["hazard", 1], Constants.ObstacleType.MISSILE: ["hazard", 1], Constants.ObstacleType.ELECTRIC_TRAP: ["electric", 1]}
		var source: Array = kinds.get(obstacle.get_obstacle_type(), [])
		if not source.is_empty(): _discover_journal_fact(str(source[0]), int(source[1]))
	var rect := _board.get_cell_screen_rect(cell)
	var hud := get_node_or_null("HUD") as CanvasLayer
	if hud == null or rect.size == Vector2.ZERO:
		return
	var center := rect.get_center()
	var icon_path := ""
	if is_instance_valid(obstacle):
		var type_name := str(Constants.ObstacleType.keys()[int(obstacle.get_obstacle_type())])
		icon_path = _objective_icon_path(type_name)
	_effects().obstacle_debris(center,ResourceManager.load_texture(icon_path) if not icon_path.is_empty() else null,destroyed)
	var health := Label.new()
	health.text = "BROKEN!" if destroyed else "%d LEFT" % remaining_health
	health.position = center - Vector2(75, 2)
	health.size = Vector2(150, 44)
	health.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	health.add_theme_font_size_override("font_size", 26)
	health.add_theme_color_override("font_color", Color("#fff2c7"))
	health.add_theme_color_override("font_outline_color", Color("#182c43"))
	health.add_theme_constant_override("outline_size", 3)
	hud.add_child(health)
	var fly := create_tween().set_parallel(true)
	fly.tween_property(health, "position", health.position - Vector2(0, 80), 0.70)
	fly.tween_property(health, "modulate:a", 0.0, 0.70)
	fly.finished.connect(health.queue_free)


func _evaluate_level_end() -> void:
	if _result_layer != null or _result_in_progress or _current_level_id <= 0:
		return
	if (_mission_objectives_complete() or _moves_remaining <= 0) and is_instance_valid(_gameplay_effects) and _gameplay_effects.pending_collections > 0:
		_waiting_for_collection = true
		_board.lock()
		return
	_waiting_for_collection = false
	if _mission_objectives_complete():
		if _tray_recovery_used and _economy_manager != null:
			_economy_manager.add_life(1)
		var level_manager := get_node_or_null("Managers/LevelManager")
		if level_manager != null:
			level_manager.complete_level()
		_show_level_result(true)
	elif _moves_remaining <= 0:
		var level_manager := get_node_or_null("Managers/LevelManager")
		if level_manager != null:
			level_manager.fail_level()
		if _economy_manager != null and not _tray_recovery_used:
			_economy_manager.lose_life(1)
		_show_level_result(false)


func _show_level_result(won: bool) -> void:
	if _result_in_progress or _result_layer != null:
		return
	_result_in_progress = true
	SignalBus.play_music.emit("case_victory" if won else "case_setback")
	if won or not _attempt_failure_recorded:
		Recovery.record_result(_campaign_progress,_current_level_id,won,TimeHelper.current_unix_time())
		_attempt_failure_recorded = not won
		_persist_campaign_progress()
	preload("res://scripts/economy/BalanceMetrics.gd").record({
		"event":"attempt_result", "level":_current_level_id, "won":won,
		"moves_remaining":_moves_remaining, "evidence_collected":_evidence_count,
		"evidence_goal":_evidence_goal, "blockers_remaining":maxi(0,_obstacles_goal-_obstacles_cleared),
		"coins_before_attempt":_attempt_coins_start, "coins_at_result":_economy_manager.get_coins(),
		"lives":_economy_manager.get_lives(), "boosters":_booster_inventory.duplicate(),
		"ad_continue_used":_ad_revived, "coin_continue_used":_paid_revived,
		"tray_recovery_used":_tray_recovery_used,
		"route_barriers_remaining":_board.route_barriers_remaining() if is_instance_valid(_board) else 0})
	if _board != null:
		_board.lock()
	_tutorial_active = false
	_tutorial_action = ""
	if won:
		_result_stars_earned = _calculate_level_stars()
		await _play_board_clear_celebration()
		await _exit_winning_board()
	var first_clear := false
	if won:
		first_clear = _record_level_completion()
	if is_instance_valid(_account_panel):
		_account_panel.record_social_play_result(_current_level_id, won, _result_stars_earned if won else 0, _moves_remaining)
	_result_layer = CanvasLayer.new()
	_wire_screen_audio(_result_layer)
	_result_layer.name = "LevelResult"
	_result_layer.layer = 22
	_result_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_result_layer)
	var veil := ColorRect.new()
	veil.color = Color(0.08, 0.06, 0.035, 0.76)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result_layer.add_child(veil)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.add_child(center)
	var card := MobileGameUI.card(center, Color("#eef4ff"))
	card.custom_minimum_size = Vector2(minf(672.0, get_viewport_rect().size.x - 32), minf(1040.0, get_viewport_rect().size.y - 48))
	MobileGameUI.fit_card(card, Vector2(672, 1040))
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	card.add_child(layout)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 14)
	scroll.add_child(content)
	var heading := _make_label("CLUE FOUND!" if won else "VICTOR GETS AWAY", 42)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_color_override("font_color", MobileGameUI.INK)
	content.add_child(heading)
	if not won:
		var failure_count := int(_campaign_progress.get_value("campaign","failed_attempts",0))+1
		_campaign_progress.set_value("campaign","failed_attempts",failure_count)
		_persist_campaign_progress()
		var taunts: Array = JsonLoader.load_file("res://configs/story_canon.json").get("failure_taunts",[])
		var failure = preload("res://scenes/ui/FailureScreen.tscn").instantiate()
		content.add_child(failure)
		failure.configure(str(taunts[(failure_count-1)%taunts.size()]) if not taunts.is_empty() else "My money or Ethan.",DISPLAY_FONT)
	var result_manager := get_node_or_null("Managers/LevelManager")
	var result_data: Dictionary = result_manager.get_level_data() if result_manager != null else {}
	if won and _is_story_final_level(result_data):
		var story_complete := _make_label("CHAPTER COMPLETE" if int(result_data.get("metadata", {}).get("episode_id", 0)) > 0 else "PUZZLE CHAPTER COMPLETE", 36)
		story_complete.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		story_complete.add_theme_color_override("font_color", Color("#8b572b"))
		content.add_child(story_complete)
	var reward_info: Dictionary = result_data.get("rewards", {})
	var has_next_level: bool = result_manager != null and result_manager.has_level(_current_level_id + 1)
	var has_after_story := not _unseen_after_level_stories(result_data).is_empty()
	if won:
		var trophy := TextureRect.new()
		var trophy_atlas := AtlasTexture.new()
		trophy_atlas.atlas = ResourceManager.load_texture("res://assets/sprites/ui/screens/victory_screen.png")
		trophy_atlas.region = Rect2(118, 88, 132, 102)
		trophy.texture = trophy_atlas
		trophy.custom_minimum_size = Vector2(108, 68)
		trophy.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		trophy.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		trophy.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		content.add_child(trophy)
		var stars := HBoxContainer.new()
		stars.alignment = BoxContainer.ALIGNMENT_CENTER
		stars.add_theme_constant_override("separation", 12)
		content.add_child(stars)
		for star_index in 3:
			var star_mark := String.chr(0x2605) if star_index < _result_stars_earned else String.chr(0x2606)
			var star := _make_label(star_mark, 46)
			star.add_theme_color_override("font_color", Color("#b67b22"))
			stars.add_child(star)
			star.scale = Vector2(0.08, 0.08)
			var stamp := create_tween()
			stamp.tween_interval(0.20 + star_index * 0.52)
			stamp.tween_property(star, "scale", Vector2(1.30, 0.80), 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			stamp.tween_property(star, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			if star_index < _result_stars_earned:
				stamp.tween_callback(_play_star_stamp_feedback)
	var coins_earned := (int(reward_info.get("coins", 0)) + _clear_bonus_coins) if first_clear else 0
	var total_coins := _economy_manager.get_coins() if _economy_manager != null else 0
	var total_points := int(_campaign_progress.get_value("campaign", "total_points", 0))
	var detail_text: String
	var remaining_objectives := PackedStringArray()
	if not won:
		var evidence_left := maxi(0, _evidence_goal - _evidence_count)
		if evidence_left > 0:
			if _objective_type == "COLLECT_ITEMS":
				remaining_objectives.append("Collect %d more %s %s" % [evidence_left, _objective_target.to_lower(), "tile" if evidence_left == 1 else "tiles"])
			elif _objective_type == "DESTROY_OBSTACLES":
				remaining_objectives.append("%d blockers left to clear" % evidence_left)
			else:
				remaining_objectives.append("%d left on the main objective" % evidence_left)
		var route_left := _board.route_barriers_remaining()
		if route_left > 0:
			remaining_objectives.append("%d barriers still on the marked route" % route_left)
		var blockers_left := maxi(0, _obstacles_goal - _obstacles_cleared)
		if blockers_left > 0:
			remaining_objectives.append("%d required blockers left" % blockers_left)
		var tray_seals_left := _board._obstacles.values().filter(func(obstacle): return bool(obstacle.get_meta("inventory_only", false))).size() if is_instance_valid(_board) else 0
		if tray_seals_left > 0:
			remaining_objectives.append("1 trap still requires a tray booster" if tray_seals_left == 1 else "%d traps still require tray boosters" % tray_seals_left)
		detail_text = "Out of moves. One life lost."
		if not remaining_objectives.is_empty():
			detail_text += "\n" + "\n".join(remaining_objectives)
	else:
		detail_text = "LEVEL POINTS: %d\nTOTAL POINTS: %d\nCOINS: +%d   TOTAL: %d\nSTARS EARNED: %d" % [_current_level_points, total_points, coins_earned, total_coins, _result_stars_earned]
		var achieved := str(result_data.get("story", {}).get("achieves_objective", ""))
		if not achieved.is_empty():
			detail_text += "\n" + achieved
		detail_text += "\n"+str(result_data.get("story",{}).get("win_outcome","The clue is real, but Victor has moved Ethan. The search continues."))
		if not _last_daily_stamp.is_empty():
			detail_text += "\nDAILY STAMP: +%d coins | Streak: %d" % [int(_last_daily_stamp.coins), int(_last_daily_stamp.streak)]
		if has_next_level:
			detail_text += "\nCase %03d is now unlocked." % mini(_highest_unlocked_level, _current_level_id + 1)
		else:
			detail_text += "\nDavid's search continues as new investigations are added."
	if won:
		MobileGameUI.reward_tile(content, "coins", coins_earned, "Case reward")
		if _victory_bonus_points > 0:
			MobileGameUI.display_label(content, "+%d victory bonus points" % _victory_bonus_points, 36, MobileGameUI.PURPLE)
		if not _last_daily_stamp.is_empty():
			MobileGameUI.reward_tile(content, "coins", int(_last_daily_stamp.coins), "Daily stamp reward")
		MobileGameUI.display_label(content, "Case %03d unlocked" % mini(_highest_unlocked_level, _current_level_id + 1) if has_next_level else "Campaign continues", 40)
	else:
		var lives_row := HBoxContainer.new()
		lives_row.alignment = BoxContainer.ALIGNMENT_CENTER
		content.add_child(lives_row)
		MobileGameUI.image(lives_row, "res://assets/sprites/ui/icons/life_icon.png", Vector2(64,64))
		MobileGameUI.display_label(lives_row, "%d lives left" % _economy_manager.get_lives(), 40)
	MobileGameUI.button(content, "Case summary", _show_detail.bind("Case summary", detail_text), MobileGameUI.PURPLE)
	var result_message := "The search continues." if won else "Out of moves."
	if not remaining_objectives.is_empty():
		result_message += "\n" + "\n".join(remaining_objectives)
	var detail := _make_label(result_message, 36)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detail.add_theme_color_override("font_color", MobileGameUI.INK)
	detail.add_theme_color_override("font_outline_color", Color("#b89564"))
	detail.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	detail.add_theme_constant_override("outline_size", 1)
	detail.add_theme_constant_override("shadow_offset_x", 1)
	detail.add_theme_constant_override("shadow_offset_y", 1)
	detail.add_theme_font_size_override("font_size", 36)
	content.add_child(detail)
	var actions := VBoxContainer.new()
	actions.name = "ResultActions"
	actions.add_theme_constant_override("separation", 10)
	layout.add_child(actions)
	if won:
		var next := MobileGameUI.button(null, "READ WHAT HAPPENED" if has_after_story else ("NEXT CASE" if has_next_level else "RETURN TO MAP"), Callable(), MobileGameUI.PINK)
		next.pressed.connect(_next_level_after_win)
		actions.add_child(next)
	else:
		var available_lives := _economy_manager.get_lives() if _economy_manager != null else 1
		var retry := MobileGameUI.button(null, _retry_life_caption(available_lives), Callable(), MobileGameUI.PINK)
		retry.name = "RetryOrLifeButton"
		retry.pressed.connect(_retry_or_open_life_shop)
		actions.add_child(retry)
		if not _tray_recovery_used:
			var target_type := int(Constants.TileType.get(_objective_target, -1)) if _objective_type == "COLLECT_ITEMS" else -1
			var required_hits := Vector2i(maxi(0, _evidence_goal - _evidence_count), maxi(0, _obstacles_goal - _obstacles_cleared))
			if _objective_type == "DESTROY_OBSTACLES":
				required_hits = Vector2i(0, required_hits.x)
			var available := {}
			var owned := {}
			for kind in result_data.get("settings", {}).get("available_boosters", []):
				available[kind] = 1
				owned[kind] = int(_booster_inventory.get(kind, 0))
			var route_closed := _board.route_barriers_remaining() > 0
			var target_barriers := route_closed or required_hits.y > 0
			var rescue := _board.suggest_tray_booster(owned, target_type, target_barriers, required_hits, route_closed)
			if rescue.is_empty():
				rescue = _board.suggest_tray_booster(available, target_type, target_barriers, required_hits, route_closed)
			if not rescue.is_empty():
				_record_tray_recovery("offered", rescue)
				var has_tool := int(owned.get(rescue.kind, 0)) > 0
				var tool_action := "USE %s" if has_tool else "SHOP FOR %s"
				var shop_caption := tool_action % str(rescue.kind).to_upper()
				if bool(rescue.get("gate_only", false)) and has_tool:
					shop_caption = "USE %s ON TRAY SEAL" % str(rescue.kind).to_upper()
				if not has_tool and is_instance_valid(_coin_shop):
					var tool_price := int(_coin_shop.price_for(str(rescue.kind), self))
					if tool_price > 0:
						shop_caption = "GET %s | %d COINS" % [str(rescue.kind).to_upper(), tool_price]
				var use_tray := _make_menu_button(shop_caption)
				use_tray.pressed.connect(_open_tray_recovery_offer.bind(rescue))
				actions.add_child(use_tray)
				if bool(rescue.get("partial", false)):
					var impact_parts: Array[String] = []
					var blockers_hit := int(rescue.get("blockers_hit", 0))
					var objective_hits := int(rescue.get("objective_hits", 0))
					var route_hits := int(rescue.get("route_hits", 0))
					if blockers_hit > 0:
						var blocker_impact := "hit %d blocker%s" % [blockers_hit, "s" if blockers_hit != 1 else ""]
						if route_hits > 0:
							blocker_impact += ", including %d on the route" % route_hits
						impact_parts.append(blocker_impact)
					if objective_hits > 0:
						impact_parts.append("match %d goal tile%s" % [objective_hits, "s" if objective_hits != 1 else ""])
					if route_hits > 0 and blockers_hit == 0:
						impact_parts.append("hit %d route blocker%s" % [route_hits, "s" if route_hits != 1 else ""])
					if not impact_parts.is_empty():
						var impact_note := _make_label("This booster can " + " and ".join(impact_parts) + ".", 22)
						impact_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
						impact_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
						actions.add_child(impact_note)
				if not has_tool and not _ad_revived:
					var reward_reason := " to open the tray seal" if bool(rescue.get("gate_only", false)) else ""
					_add_reward_offer(
						actions,
						"Watch ad: +1 %s%s" % [str(rescue.kind).capitalize(), reward_reason],
						"continue",
						_grant_tray_recovery_reward.bind(str(rescue.kind), rescue, _result_layer)
					)
		if _can_buy_continue():
			var continue_price := int(_coin_shop.price_for("continue", self)) if is_instance_valid(_coin_shop) else 0
			var continue_caption := "CONTINUE: +5 MOVES"
			if continue_price > 0:
				continue_caption = "CONTINUE +5 MOVES | %d COINS" % continue_price
			var play_on := _make_menu_button(continue_caption)
			play_on.pressed.connect(_show_continue_shop)
			actions.add_child(play_on)
	if won and first_clear and int(reward_info.get("coins", 0)) > 0:
		_add_reward_offer(actions, "Watch an ad: +%d bonus coins" % int(reward_info.get("coins", 0)), "completion", func():
			_economy_manager.add_coins(int(reward_info.get("coins", 0)))
			_persist_campaign_progress()
		)
	elif not won and not _ad_revived:
		_add_reward_offer(actions, "Watch ad: +5 moves", "continue", _reward_continue)
	var map_button := _make_menu_button("INVESTIGATION MAP")
	map_button.pressed.connect(_return_to_campaign_map)
	actions.add_child(map_button)
	card.modulate.a = 0.0
	var entrance := create_tween().set_parallel(true)
	entrance.tween_property(card, "modulate:a", 1.0, 0.3)
	entrance.tween_property(card, "scale", Vector2.ONE, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if won:
		SignalBus.play_sfx.emit("win_sting")
		if not str(result_data.get("story", {}).get("achieves_objective", "")).is_empty():
			SignalBus.play_sfx.emit("objective_achieved")
	else:
		SignalBus.play_sfx.emit("lose_sting")


func _calculate_level_stars() -> int:
	var level_manager := get_node_or_null("Managers/LevelManager")
	var data: Dictionary = level_manager.get_level_data() if level_manager != null else {}
	var total_moves := maxi(1, int(data.get("moves", {}).get("total", 1)))
	var remaining_ratio := float(_moves_remaining) / float(total_moves)
	if remaining_ratio >= 0.50:
		return 3
	if remaining_ratio >= 0.20:
		return 2
	return 1


func _play_star_stamp_feedback() -> void:
	SignalBus.play_sfx.emit("case_close")
	_effects().haptic(52, 0.68)


func _play_board_clear_celebration() -> void:
	if _board == null or _victory_settled:
		return
	_victory_settled = true
	_victory_animating = true
	var board := _board
	var rules: Dictionary = ConfigLoader.load_config(Constants.ConfigPaths.ECONOMY).get("victory_bonus", {})
	var panel := MobileGameUI.card(get_node("HUD"), Color("#fff4d9"))
	panel.name = "VictoryBonus"
	panel.position = Vector2(36, 134)
	panel.size.x = get_viewport_rect().size.x - 72
	var counter := MobileGameUI.display_label(panel, "Victory bonus!", 36)
	var moves := maxi(0, board.get_remaining_moves())
	var move_points := int(rules.get("points_per_move", 100))
	for move in moves:
		_current_level_points += move_points
		_victory_bonus_points += move_points
		_moves_label.text = str(moves - move - 1)
		counter.text = "Score %d  (+%d)" % [_current_level_points, move_points]
		SignalBus.play_sfx.emit("objective_collected")
		victory_bonus_step.emit("move", move_points)
		await get_tree().create_timer(clampf(1.8 / maxf(1, moves), 0.025, 0.10)).timeout
		if not is_instance_valid(board):
			_victory_animating = false
			panel.queue_free()
			return
	var remaining_specials: Array[Tile] = []
	for value in board._grid.values():
		var tile := value as Tile
		if is_instance_valid(tile) and tile.has_powerup():
			remaining_specials.append(tile)
	remaining_specials.sort_custom(func(a: Tile, b: Tile): return a.get_grid_position().y * board.get_width() + a.get_grid_position().x < b.get_grid_position().y * board.get_width() + b.get_grid_position().x)
	_clear_bonus_coins = 0
	var first_clear := int(_completed_levels.get(str(_current_level_id), 0)) == 0
	var scored_tiles := {}
	for special in remaining_specials:
		if not is_instance_valid(special): continue
		var kind := str(special.get_meta("powerup_kind", "rocket"))
		var cell := special.get_grid_position()
		_on_powerup_blast(kind, cell)
		var target_type := int(special.get_tile_type())
		if kind == "thunder":
			var counts := {}
			for tile in board.get_all_tiles():
				if not tile.has_powerup(): counts[int(tile.get_tile_type())] = int(counts.get(int(tile.get_tile_type()), 0)) + 1
			var most := 0
			for type in counts:
				if int(counts[type]) > most:
					most = int(counts[type])
					target_type = int(type)
		var targets: Array = board._special_targets(kind, cell, target_type)
		if not targets.has(special): targets.append(special)
		var points := int(rules.get("points_per_booster", 250))
		for tile in targets:
			# Every saved booster gets its own turn, even inside another blast.
			if tile != special and tile.has_powerup(): continue
			if tile != special and not scored_tiles.has(tile):
				points += int(rules.get("points_per_tile", 10))
				scored_tiles[tile] = true
			var hit := create_tween().set_parallel(true)
			hit.tween_property(tile, "scale", Vector2.ONE * 1.12, 0.12)
			hit.chain().tween_property(tile, "scale", Vector2.ONE, 0.20)
		_current_level_points += points
		_victory_bonus_points += points
		if first_clear: _clear_bonus_coins = mini(int(rules.get("maximum_coins", 25)), _clear_bonus_coins + int(rules.get("coins_per_booster", 5)))
		counter.text = "%s +%d | Score %d" % [kind.capitalize(), points, _current_level_points]
		_effects().gain(board.get_cell_screen_rect(cell).get_center(), points)
		victory_bonus_step.emit(kind, points)
		await get_tree().create_timer(0.68).timeout
		if not is_instance_valid(board):
			_victory_animating = false
			panel.queue_free()
			return
		SignalBus.play_sfx.emit("objective_collected")
	counter.text = "+%d bonus points | +%d coins" % [_victory_bonus_points, _clear_bonus_coins]
	await get_tree().create_timer(0.55).timeout
	panel.queue_free()
	_victory_animating = false


func _exit_winning_board() -> void:
	var board := _board
	if not is_instance_valid(board) or not board.visible:
		return
	_victory_animating = true
	var exit_animation := create_tween()
	exit_animation.tween_property(board, "position:y", board.position.y + get_viewport_rect().size.y, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await exit_animation.finished
	if is_instance_valid(board):
		board.hide()
	_victory_animating = false


func _open_coin_shop() -> void:
	if is_instance_valid(_coin_shop):
		_coin_shop.open(self)


func _show_life_shop() -> void:
	if is_instance_valid(_coin_shop):
		_coin_shop.open(self, "lives")


func _can_buy_continue() -> bool:
	return _result_layer != null and _board != null and not _paid_revived and _board.get_remaining_moves() == 0


func _open_tray_recovery_offer(rescue: Dictionary) -> void:
	_record_tray_recovery("selected", rescue)
	if int(_booster_inventory.get(rescue.kind, 0)) <= 0:
		_open_booster_shop(rescue.kind)
		return
	_recover_with_tray_booster(rescue)


func _grant_tray_recovery_reward(kind: String, rescue: Dictionary, result_at_offer: CanvasLayer) -> void:
	_economy_manager.add_booster(kind, 1)
	_persist_campaign_progress()
	_apply_tray_recovery(rescue, result_at_offer)


func _recover_with_tray_booster(rescue: Dictionary) -> void:
	var result_at_request := _result_layer
	_apply_tray_recovery(rescue, result_at_request)


func _apply_tray_recovery(rescue: Dictionary, result_at_request: CanvasLayer) -> void:
	if not is_instance_valid(result_at_request) or _result_layer != result_at_request or _tray_recovery_used or int(_booster_inventory.get(rescue.kind, 0)) <= 0:
		return
	_board.unlock()
	if _board.use_booster_at(rescue.kind, rescue.cell):
		_tray_recovery_used = true
		_record_tray_recovery("applied", rescue)
		_dismiss_level_result()
	else:
		_board.lock()


func _record_tray_recovery(stage: String, rescue: Dictionary) -> void:
	preload("res://scripts/economy/BalanceMetrics.gd").record({
		"event": "tray_recovery",
		"stage": stage,
		"level": _current_level_id,
		"booster": rescue.kind,
		"owned": stage == "applied" or int(_booster_inventory.get(rescue.kind, 0)) > 0,
	})


func _show_continue_shop() -> void:
	if _can_buy_continue():
		_coin_shop.open(self, "continue")


func _use_coin_continue() -> void:
	var credits := int(_campaign_progress.get_value("campaign", "continue_credits", 0))
	if not _can_buy_continue() or credits < 1:
		return
	_campaign_progress.set_value("campaign", "continue_credits", credits - 1)
	_paid_revived = true
	_economy_manager.add_life(1)
	_board.add_reward_moves(5)
	_dismiss_level_result()
	get_tree().paused = false
	_board.unlock()
	_persist_campaign_progress()


func _show_shop_notice(message: String, title := "GAME NOTICE") -> void:
	if is_instance_valid(_coin_shop) and is_instance_valid(_coin_shop._layer) and not _coin_shop._layer.is_queued_for_deletion():
		_coin_shop.show_message(message)
		return
	var notice := AcceptDialog.new()
	_prepare_dialog(notice)
	notice.title = title
	notice.dialog_text = message
	var notice_layer := CanvasLayer.new()
	notice_layer.layer = 25
	notice_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(notice_layer)
	notice_layer.add_child(notice)
	notice.confirmed.connect(notice_layer.queue_free)
	notice.canceled.connect(notice_layer.queue_free)
	notice.popup_centered_clamped(Vector2i(mini(540, int(get_viewport_rect().size.x * 0.9)), 250))


func _is_story_final_level(level_data: Dictionary) -> bool:
	var metadata: Dictionary = level_data.get("metadata", {})
	return int(metadata.get("chapter_end_level", 0)) == int(level_data.get("level_id", -1))


func _dismiss_level_result() -> void:
	if _result_layer != null and is_instance_valid(_result_layer):
		_result_layer.queue_free()
	_result_layer = null
	_result_in_progress = false


func _next_level_after_win() -> void:
	if _ads.busy:
		return
	var level_manager := get_node_or_null("Managers/LevelManager")
	var level_data: Dictionary = level_manager.get_level_data() if level_manager != null else {}
	var after_stories := _unseen_after_level_stories(level_data)
	if not after_stories.is_empty():
		_dismiss_level_result()
		get_tree().paused = false
		_pending_level_id = -1
		_pending_story_queue = after_stories.duplicate()
		_pending_story_id = _pending_story_queue.pop_front()
		_start_campaign_story(_pending_story_id)
		return
	if DailyActivities.invitation_pending(_campaign_progress, TimeHelper.current_unix_time()):
		_dismiss_level_result()
		get_tree().paused = false
		_campaign_progress.set_value("daily", "portrait_offer_presented", DailyActivities.slot_at(TimeHelper.current_unix_time()))
		_persist_campaign_progress()
		_portrait_continuation = _next_level_after_win
		_open_portrait_puzzle()
		return
	await _show_result_ad()
	var next_id := _current_level_id + 1
	_dismiss_level_result()
	get_tree().paused = false
	if level_manager != null and level_manager.has_level(next_id):
		_on_campaign_level_selected(next_id, _current_route_id)
	else:
		_show_campaign_map(_current_route_id)


func _retry_current_level() -> void:
	if _ads.busy:
		return
	await _show_result_ad()
	var level_id := _current_level_id
	_dismiss_level_result()
	get_tree().paused = false
	_on_campaign_level_selected(level_id, _current_route_id)


func _return_to_campaign_map() -> void:
	if _ads.busy:
		return
	await _show_result_ad()
	_dismiss_level_result()
	get_tree().paused = false
	_show_campaign_map(_current_route_id)


func _load_campaign_progress() -> void:
	var error := CampaignProgressStore.read(_campaign_progress, CAMPAIGN_PROGRESS_PATH)
	if error != OK:
		_highest_unlocked_level = 1
		_completed_levels.clear()
		return
	var old_portraits: Dictionary = _campaign_progress.get_value("daily", "portraits", {})
	var safe_portraits := DailyActivities.normalize_portrait_collection(old_portraits)
	if safe_portraits != old_portraits:
		_campaign_progress.set_value("daily", "portraits", safe_portraits)
		CampaignProgressStore.write(_campaign_progress, CAMPAIGN_PROGRESS_PATH)
	_highest_unlocked_level = maxi(1, int(_campaign_progress.get_value("campaign", "highest_unlocked_level", 1)))
	var completed: Variant = _campaign_progress.get_value("campaign", "completed_levels", {})
	_completed_levels = completed if typeof(completed) == TYPE_DICTIONARY else {}
	if not preload("res://scripts/debug/DeveloperTools.gd").enabled():
		_highest_unlocked_level = CampaignProgressStore.unlocked_level(_completed_levels, int(ConfigLoader.load_config(Constants.ConfigPaths.GAME).get("max_levels", 0)))


func _record_level_completion() -> bool:
	_last_daily_stamp = {}
	_progress_transaction = true
	var level_manager := get_node_or_null("Managers/LevelManager")
	var level_data: Dictionary = level_manager.get_level_data() if level_manager != null else {}
	var rewards: Dictionary = level_data.get("rewards", {})
	var stars_earned := _result_stars_earned
	var old_stars := int(_completed_levels.get(str(_current_level_id), 0))
	_completed_levels[str(_current_level_id)] = maxi(stars_earned, old_stars)
	var completion_times: Variant = _campaign_progress.get_value("campaign", "level_completion_times", {})
	var completion_records: Dictionary = completion_times if completion_times is Dictionary else {}
	completion_records[str(_current_level_id)] = TimeHelper.current_unix_time()
	_campaign_progress.set_value("campaign", "level_completion_times", completion_records)
	var event_stars_value: Variant = _campaign_progress.get_value("campaign", "level_completion_stars", {})
	var event_stars: Dictionary = event_stars_value if event_stars_value is Dictionary else {}
	event_stars[str(_current_level_id)] = stars_earned
	_campaign_progress.set_value("campaign", "level_completion_stars", event_stars)
	var star_delta := maxi(0, stars_earned - old_stars)
	_highest_unlocked_level = maxi(_highest_unlocked_level, _current_level_id + 1)
	if not preload("res://scripts/debug/DeveloperTools.gd").enabled():
		_highest_unlocked_level = CampaignProgressStore.unlocked_level(_completed_levels, int(ConfigLoader.load_config(Constants.ConfigPaths.GAME).get("max_levels", 0)))
	var point_records_value: Variant = _campaign_progress.get_value("campaign", "level_points", {})
	var point_records: Dictionary = point_records_value if typeof(point_records_value) == TYPE_DICTIONARY else {}
	point_records[str(_current_level_id)] = maxi(_current_level_points, int(point_records.get(str(_current_level_id), 0)))
	_campaign_progress.set_value("campaign", "level_points", point_records)
	var total_points := 0
	total_points += int(_campaign_progress.get_value("campaign", "restoration_points", 0))
	for points in point_records.values():
		total_points += int(points)
	_campaign_progress.set_value("campaign", "total_points", total_points)
	if old_stars == 0:
		if _reward_manager != null:
			var level_rewards: Array = _reward_manager.calculate_level_rewards({"level": _current_level_id})
			for reward in level_rewards:
				if int(reward.get("type", -1)) == int(Constants.RewardType.STARS):
					reward["amount"] = stars_earned
			_reward_manager.clear_pending_rewards()
			_reward_manager.grant_rewards(level_rewards)
		elif _economy_manager != null:
			_economy_manager.add_coins(int(rewards.get("coins", 0)))
			_economy_manager.add_stars(star_delta)
		if _economy_manager != null and _clear_bonus_coins > 0:
			_economy_manager.add_coins(_clear_bonus_coins)
	elif star_delta > 0 and _economy_manager != null:
		_economy_manager.add_stars(star_delta)
	if star_delta > 0:
		_campaign_progress.set_value("campaign", "total_stars", int(_campaign_progress.get_value("campaign", "total_stars", 0)) + star_delta)
	var stamp := DailyActivities.stamp(_campaign_progress, TimeHelper.current_unix_time())
	_last_daily_stamp = stamp
	if not stamp.is_empty():
		_grant_activity_coins(int(stamp.coins))
	DailyActivities.offer_for_clear(_campaign_progress, _current_level_id, old_stars == 0, TimeHelper.current_unix_time())
	_progress_transaction = false
	_persist_campaign_progress()
	PlayReviewPrompt.record_case_completed()
	return old_stars == 0


func _academy_lessons() -> Array:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://configs/academy.json"))
	return data.get("lessons", []) if data is Dictionary else []


func _start_academy_lesson(level_data: Dictionary) -> void:
	if not _guidance_enabled("tutorials"): return
	_academy_pending_level = {}
	_academy_lesson_id = ""
	for lesson in _academy_lessons():
		if int(lesson["level"]) != _current_level_id:
			continue
		if bool(_campaign_progress.get_value("academy_completed", str(lesson["id"]), false)):
			break
		# Mark on presentation so retrying or relaunching never forces the lesson again.
		# The complete pages are archived in the case file for optional review.
		_campaign_progress.set_value("academy_completed", str(lesson["id"]), true)
		# One illustrated introduction, followed by the authored board practice.
		# Full reference facts remain available in the case file below.
		var level_tutorial: Dictionary = level_data.get("tutorial", {})
		var level_steps: Array = level_tutorial.get("steps", [])
		if not level_steps.is_empty():
			var practice_message := str(level_steps[0].get("message", ""))
			if not practice_message.is_empty():
				CaseJournal.discover(
					_campaign_progress,
					"field_briefing_%03d" % _current_level_id,
					"Case %03d field briefing" % _current_level_id,
					"briefing",
					practice_message,
					"res://assets/sprites/props/evidence_briefcase.jpeg",
					_current_level_id
				)
		var journal_pages: Array = lesson.get("journal_pages", [])
		var lesson_pages: Array = lesson.get("pages", [])
		for page_index in range(mini(journal_pages.size(), lesson_pages.size())):
			var fact: Dictionary = journal_pages[page_index]
			if fact.is_empty(): continue
			CaseJournal.discover(
				_campaign_progress,
				str(fact.get("id", "")),
				str(fact.get("title", lesson.get("title", "Case lesson"))),
				str(fact.get("fact", "")),
				str(lesson_pages[page_index]),
				str(fact.get("illustration", "")),
				_current_level_id
			)
		_persist_campaign_progress()
		_academy_pending_level = level_data
		_academy_lesson_id = str(lesson["id"])
		_tutorial_active = true
		_tutorial_action = "academy_lesson"
		_board.lock()
		_show_tutorial_tip(str(lesson.get("intro", lesson["pages"][0])), _objective_label.get_global_rect(), "DAVID", "res://assets/sprites/characters/david_portrait_v2.png", true)
		return
	_start_practice_tutorial(level_data)


func _skip_tutorial() -> void:
	if _tutorial_action == "campaign_map_intro":
		_on_tutorial_acknowledged()
		return
	_complete_academy_lesson()
	_academy_pending_level = {}
	if _board != null and _board.is_locked() and ["guided_swap", "activate_special", "booster_resolving"].has(_tutorial_action):
		_tutorial_skip_pending = true
		_tutorial_overlay.hide_tip()
		return
	_finish_tutorial()


func _complete_academy_lesson() -> void:
	if not _academy_lesson_id.is_empty():
		_campaign_progress.set_value("academy_completed", _academy_lesson_id, true)
		_persist_campaign_progress()
	_academy_lesson_id = ""


func _add_case_card(parent: VBoxContainer, title: String, subtitle: String, detail: String, illustration: String = "") -> void:
	var button := _make_story_action_button(title, 0)
	button.custom_minimum_size.y = 100
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.tooltip_text = subtitle
	button.pressed.connect(_show_detail.bind(title, detail, Callable(), "", illustration))
	parent.add_child(button)


func _preview_story_choice(choice: Dictionary) -> void:
	_show_detail("Are you sure?", "%s?\n\n%s" % [str(choice.get("label", "Choose this approach")), str(choice.get("impact", ""))], _select_route.bind(choice), "CHOOSE THIS APPROACH")


func _show_detail(title: String, body: String, confirm: Callable = Callable(), confirm_text: String = "", illustration: String = "") -> void:
	if is_instance_valid(_detail_layer):
		return
	_detail_layer = CanvasLayer.new()
	_wire_screen_audio(_detail_layer)
	_detail_layer.name = "CaseDetail"
	_detail_layer.layer = 35
	add_child(_detail_layer)
	var card := IllustratedPopup.new()
	card.name = "IllustratedDetailCard"
	_detail_layer.add_child(card)
	card.set_card_context(title, illustration, "CONFIRM" if confirm.is_valid() else "BACK")
	card.skipped.connect(_close_detail)
	card.acknowledged.connect(func():
		_close_detail()
		if confirm.is_valid(): confirm.call())
	card.show_tip(body, Rect2(), "DAVID", "res://assets/sprites/characters/david_portrait_v2.png", true)


func _close_detail() -> void:
	if is_instance_valid(_detail_layer):
		_detail_layer.queue_free()
	_detail_layer = null


func _start_practice_tutorial(level_data: Dictionary) -> void:
	if not _guidance_enabled("tutorials"): return
	var obstacle_items: Array = level_data.get("obstacles", {}).get("items", [])
	var tutorial: Dictionary = level_data.get("tutorial", {})
	var raw_steps: Variant = tutorial.get("steps", [])
	var tutorial_steps: Array = raw_steps if raw_steps is Array else []
	if bool(tutorial.get("enabled", false)) and not tutorial_steps.is_empty() and not bool(_campaign_progress.get_value("tutorials", str(_current_level_id), false)):
		# Save before showing: interrupted tutorials stay in the case file and do
		# not force players through the same opening flow on their next attempt.
		_campaign_progress.set_value("tutorials", str(_current_level_id), true)
		var field_tip := str(tutorial_steps[0].get("message", ""))
		if not field_tip.is_empty():
			CaseJournal.discover(
				_campaign_progress,
				"field_briefing_%03d" % _current_level_id,
				"Case %03d field briefing" % _current_level_id,
				"briefing",
				field_tip,
				"res://assets/sprites/props/evidence_briefcase.jpeg",
				_current_level_id
			)
		_persist_campaign_progress()
		_tutorial_active = true
		_tutorial_mechanic = str(tutorial_steps[0].get("mechanic", ""))
		_tutorial_pause_open = false
		_tutorial_booster_kind = str(tutorial_steps[0].get("booster", "")).to_lower()
		if _tutorial_mechanic == "mission_briefing":
			_tutorial_action = "mission_briefing"
			if _board != null:
				_board.lock()
			_hint_label.text = "CASE %03d | DAVID'S FIELD BRIEFING" % _current_level_id
			_refresh_tutorial_controls()
			_show_tutorial_tip(field_tip, _objective_label.get_global_rect(), "DAVID", "res://assets/sprites/characters/david_portrait_v2.png", true)
		elif _tutorial_mechanic == "character_tiles":
			_tutorial_action = "explain_character_tiles"
			if _board != null:
				_board.lock()
			_hint_label.text = "ETHAN WILDCARDS | VICTOR DISASTERS"
			_refresh_tutorial_controls()
			_show_tutorial_tip(
				str(tutorial_steps[0].get("message", "Match character portraits for their rewards.")),
				_button_screen_rect(_booster_buttons["ethan"]["button"]),
				"DAVID",
				"",
				true
			)
		elif not _tutorial_booster_kind.is_empty():
			_tutorial_action = "explain_booster"
			_board.lock()
			_hint_label.text = "BOOSTER TRAINING | " + _tutorial_booster_kind.to_upper()
			_refresh_tutorial_controls()
			_show_tutorial_tip(
				"Try your %s. Tray boosters keep your moves!" % _tutorial_booster_kind.capitalize(),
				_objective_label.get_global_rect(),
				"DAVID",
				"res://assets/sprites/characters/david_portrait_v2.png",
				true
			)
		else:
			_tutorial_action = "guided_swap"
			var guided_swap: Array[Vector2i] = []
			var guided_move_hits_obstacle := false
			var tutorial_mechanic_unavailable := false
			if _board != null:
				if _tutorial_mechanic == "create_rocket":
					var objective_type := int(Constants.TileType.get(_objective_target, -1))
					guided_swap = _board.find_valid_swap_for_type(objective_type, 4)
					if guided_swap.is_empty():
						guided_swap = _board.find_valid_swap_for_type(-1, 4)
				elif _current_level_id == 1 and _objective_type == "COLLECT_ITEMS":
					guided_swap = _board.find_valid_swap_for_type(int(Constants.TileType.get(_objective_target, -1)))
				if guided_swap.is_empty() and not obstacle_items.is_empty() and _tutorial_mechanic == "damage_obstacle":
					guided_swap = _board.find_valid_swap_near_obstacle()
					guided_move_hits_obstacle = not guided_swap.is_empty()
				if _tutorial_mechanic == "damage_obstacle" and not guided_move_hits_obstacle:
					_tutorial_mechanic = ""
					tutorial_mechanic_unavailable = true
				if guided_swap.is_empty():
					guided_swap = _board.find_valid_swap()
					if _tutorial_mechanic == "create_rocket":
						_tutorial_mechanic = ""
						tutorial_mechanic_unavailable = true
			if _board != null:
				_board.set_required_swap(guided_swap)
			var base_message := str(tutorial_steps[0].get("message", "Swap the highlighted neighboring pieces to make a match."))
			if _current_level_id == 1:
				base_message = "Swap the glowing neighbors to match three."
			elif _tutorial_mechanic == "damage_obstacle":
				base_message = "Match beside the marked blocker to remove a layer."
			if tutorial_mechanic_unavailable:
				if _current_level_id == 16:
					base_message = "This board has no safe four-piece setup yet. Make the glowing match; we will show you a rocket when one appears."
				else:
					base_message = "No safe match beside the obstacle is available yet. Follow the glow; nearby matches are what damage it."
			if _tutorial_mechanic == "damage_obstacle" and not guided_move_hits_obstacle:
				base_message = "Swipe the highlighted neighboring tiles to make a match."
			_hint_label.text = "DAVID'S FIELD COACHING | FOLLOW THE GLOW"
			if guided_swap.size() == 2:
				var first_rect := _board.get_cell_screen_rect(guided_swap[0])
				var second_rect := _board.get_cell_screen_rect(guided_swap[1])
				_show_tutorial_tip(base_message, first_rect.merge(second_rect), "DAVID", "res://assets/sprites/characters/david_portrait_v2.png")
	else:
		_tutorial_active = false
		_tutorial_action = ""
		if _tutorial_overlay != null: _tutorial_overlay.hide_tip()
		var mission_hint := "MATCH %s | COLLECT %d CLUES IN %d MOVES" % [
			_objective_target.replace("_", " "), _evidence_goal, int(level_data.get("moves", {}).get("total", 0))
		]
		if _obstacles_goal > 0:
			mission_hint += " | CLEAR %d BLOCKERS" % _obstacles_goal
		_hint_label.text = mission_hint
	_refresh_tutorial_controls()
	if not _tutorial_active or _tutorial_action == "guided_swap":
		_board.unlock()




func _on_tutorial_page_presented(index: int, message: String) -> void:
	if _tutorial_action == "academy_lesson":
		# The short invitation is not an authored reference page. Preserve the
		# complete original facts archived by _start_academy_lesson instead.
		return
	elif _tutorial_action == "campaign_map_intro":
		if CaseJournal.discover(_campaign_progress, "map", "Using the campaign map", "navigation", message, "res://assets/sprites/props/evidence_briefcase.jpeg", _current_level_id):
			_persist_campaign_progress()


func _discover_journal_fact(lesson_id: String, page: int) -> void:
	for lesson in _academy_lessons():
		if str(lesson["id"]) != lesson_id: continue
		var sources: Array = lesson.get("journal_pages", [])
		if page >= sources.size(): return
		var fact: Dictionary = sources[page]
		if fact.is_empty(): return
		if CaseJournal.discover(_campaign_progress, str(fact["id"]), str(fact["title"]), str(fact["fact"]), str(lesson["pages"][page]), str(fact["illustration"]), _current_level_id):
			_persist_campaign_progress()
		return


func _ad_key(placement: String) -> String:
	return "%d:%s" % [_ad_attempt, placement]


func _add_reward_offer(parent: Control, label: String, placement: String, reward: Callable) -> void:
	var button := _make_menu_button(label.replace(": ", "\n"))
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 108
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var refresh := func():
		if is_instance_valid(button):
			button.disabled = not _ads.available("rewarded") or _ads.claimed(_ad_key(placement))
			button.text = "Ad in progress…" if _ads.busy else label
			button.tooltip_text = "Reward granted only after completing the ad." if not button.disabled else "No ad available right now."
	_ads.availability_changed.connect(refresh)
	button.tree_exiting.connect(func():
		if _ads.availability_changed.is_connected(refresh):
			_ads.availability_changed.disconnect(refresh)
	)
	button.pressed.connect(func(): _request_reward(placement, reward))
	parent.add_child(button)
	refresh.call()


func _request_reward(placement: String, reward: Callable) -> void:
	if _ads.busy:
		return
	var ad_board := _board
	var was_locked := ad_board == null or ad_board.is_locked()
	if ad_board != null:
		ad_board.lock()
	# Connect before show: a provider may report failure synchronously.
	var receive := func(earned: bool):
		preload("res://scripts/economy/BalanceMetrics.gd").record({"event":"rewarded_ad_result","placement":placement,"earned":earned,"level":_current_level_id})
		if is_instance_valid(ad_board) and not was_locked:
			ad_board.unlock()
		if earned:
			_result_ad_shown = true
			reward.call()
		else:
			_show_shop_notice("Ad not completed. No reward was used. Please try again later.")
	_ads.finished.connect(receive, CONNECT_ONE_SHOT)
	if not _ads.show_ad("rewarded", _ad_key(placement)):
		_ads.finished.disconnect(receive)
		if is_instance_valid(ad_board) and not was_locked:
			ad_board.unlock()
		_show_shop_notice("No ad available right now. Please try again later.")


func _show_result_ad() -> void:
	if _result_layer == null or _result_ad_shown:
		return
	_result_ad_shown = true
	if _ads.available("interstitial"):
		var waiting_buttons: Array[Button] = []
		for child in _result_layer.find_children("*", "Button", true, false):
			if not child.disabled:
				child.set_meta("idle_caption", child.text)
				child.text = "Please wait…"
				child.disabled = true
				waiting_buttons.append(child)
		_ads.show_ad("interstitial", "level_end")
		if _ads.busy:
			await _ads.finished
		for button in waiting_buttons:
			if is_instance_valid(button):
				button.text = str(button.get_meta("idle_caption"))
				button.disabled = false


func _reward_continue() -> void:
	if _result_layer == null or _board == null or _ad_revived:
		return
	_ad_revived = true
	_economy_manager.add_life(1)
	_board.add_reward_moves(5)
	_dismiss_level_result()
	get_tree().paused = false
	_board.unlock()
	_persist_campaign_progress()


func _bind_ad_button(button: Button, placement: String) -> void:
	var refresh := func():
		if is_instance_valid(button):
			button.disabled = not _ads.available("rewarded") or _ads.claimed(_ad_key(placement))
	_ads.availability_changed.connect(refresh)
	button.tree_exiting.connect(func():
		if _ads.availability_changed.is_connected(refresh):
			_ads.availability_changed.disconnect(refresh)
	)
	refresh.call()


func _grant_activity_coins(amount: int) -> void:
	if _reward_manager != null:
		_reward_manager.grant_rewards([{"type": Constants.RewardType.COINS, "amount": amount}])
	elif _economy_manager != null:
		_economy_manager.add_coins(amount)


func _open_portrait_puzzle() -> void:
	if _portrait_layer != null and is_instance_valid(_portrait_layer):
		return
	var now := TimeHelper.current_unix_time()
	var attempt := DailyActivities.active_attempt(_campaign_progress, now)
	if not attempt.is_empty():
		_show_portrait_attempt(attempt)
		return
	var offer := DailyActivities.earned_offer(_campaign_progress, now)
	if offer.is_empty():
		return
	_portrait_layer = CanvasLayer.new()
	_wire_screen_audio(_portrait_layer)
	_portrait_layer.layer = 24
	_portrait_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_portrait_layer)
	var config := DailyActivities.settings()
	var challenge := DailyActivities.puzzle_for_slot(DailyActivities.slot_at(now))
	var invitation := preload("res://scripts/ui/RestorationInvite.gd").new()
	invitation.details = {"portrait": str(config.portraits[DailyActivities.slot_at(now) % config.portraits.size()]), "booster": str(offer.booster), "coins": int(config.portrait_coins), "seconds": int(challenge.seconds), "pieces": int(challenge.columns) * int(challenge.rows), "teach": _guidance_enabled("tutorials") and not bool(_campaign_progress.get_value("tutorials", "restoration_practice", false))}
	invitation.practiced.connect(func():
		_campaign_progress.set_value("tutorials", "restoration_practice", true)
		_persist_campaign_progress())
	invitation.started.connect(func():
		if DailyActivities.earned_offer(_campaign_progress, TimeHelper.current_unix_time()).is_empty() or int(offer.slot) != DailyActivities.slot_at(TimeHelper.current_unix_time()):
			invitation._copy.text = "This challenge expired. Continue the investigation for another chance."
			return
		_close_portrait_puzzle(false)
		_start_portrait_attempt())
	invitation.dismissed.connect(_close_portrait_puzzle)
	_restoration_invite = invitation
	_portrait_layer.add_child(invitation)


func _start_portrait_attempt() -> void:
	var attempt := DailyActivities.start_portrait(_campaign_progress, TimeHelper.current_unix_time())
	if attempt.is_empty():
		return
	_persist_campaign_progress()
	_show_portrait_attempt(attempt)


func _show_portrait_attempt(attempt: Dictionary) -> void:
	SignalBus.play_music.emit("case_restoration")
	SignalBus.play_sfx.emit("case_open")
	_portrait_layer = CanvasLayer.new()
	_wire_screen_audio(_portrait_layer)
	_portrait_layer.layer = 20
	_portrait_layer.name = "PortraitPuzzleLayer"
	add_child(_portrait_layer)
	_portrait_puzzle = PortraitPuzzle.new()
	_portrait_puzzle.configure(attempt)
	_portrait_puzzle.closed.connect(_close_portrait_puzzle)
	_portrait_puzzle.map_requested.connect(_return_from_activity_to_map)
	_portrait_puzzle.settings_requested.connect(_show_activity_settings)
	_portrait_puzzle.case_file_requested.connect(_show_case_file)
	_portrait_puzzle.pieces_changed.connect(_save_portrait_pieces)
	_portrait_puzzle.completed.connect(_complete_portrait_puzzle)
	_portrait_puzzle.save_requested.connect(func(): _portrait_gallery.request_save(_completed_portrait_id,true))
	_portrait_layer.add_child(_portrait_puzzle)


func _save_portrait_pieces(slot: int, pieces: Array) -> void:
	var now := TimeHelper.current_unix_time()
	var attempt := DailyActivities.active_attempt(_campaign_progress, now)
	if attempt.is_empty() or int(attempt.slot) != slot:
		return
	attempt.pieces = pieces.duplicate()
	_campaign_progress.set_value("daily", "attempt", attempt)
	_campaign_progress.set_value("daily", "last_seen", now)
	_persist_campaign_progress()


func _complete_portrait_puzzle(slot: int) -> void:
	var completed_attempt := DailyActivities.active_attempt(_campaign_progress,TimeHelper.current_unix_time())
	_progress_transaction = true
	var result := DailyActivities.finish_portrait(_campaign_progress, slot, TimeHelper.current_unix_time())
	if not result.is_empty():
		_grant_activity_coins(int(result.coins))
		var points := int(result.get("points", 0))
		_campaign_progress.set_value("campaign", "restoration_points", int(_campaign_progress.get_value("campaign", "restoration_points", 0)) + points)
		_campaign_progress.set_value("campaign", "total_points", int(_campaign_progress.get_value("campaign", "total_points", 0)) + points)
		var booster := str(result.get("booster", ""))
		if booster in ["rocket", "bomb", "thunder"] and _economy_manager != null:
			_economy_manager.add_booster(booster, 1)
	_progress_transaction = false
	_persist_campaign_progress()
	if not result.is_empty() and _portrait_puzzle != null:
		_portrait_puzzle.show_reward(int(result.coins), int(result.streak), str(result.get("booster", "")), int(result.get("points", 0)))
	elif is_instance_valid(_portrait_puzzle):
		_portrait_puzzle._show_outcome(false)
	if not result.is_empty() and not completed_attempt.is_empty():
		_completed_portrait_id = _portrait_gallery.record_completed(str(completed_attempt.portrait),slot)


func _close_portrait_puzzle(resume_followup := true) -> void:
	SignalBus.play_music.emit("case_investigation" if is_instance_valid(_launch_layer) or is_instance_valid(_campaign_layer) else "case_play")
	if _portrait_layer != null and is_instance_valid(_portrait_layer):
		_portrait_layer.queue_free()
	_portrait_layer = null
	_portrait_puzzle = null
	_restoration_invite = null
	if resume_followup and _portrait_continuation.is_valid():
		var followup := _portrait_continuation
		_portrait_continuation = Callable()
		followup.call_deferred()


func _record_daily_mission(kind: String, amount: int) -> void:
	_progress_transaction = true
	var coins := DailyActivities.record_mission(_campaign_progress, kind, amount, TimeHelper.current_unix_time())
	if coins > 0:
		_grant_activity_coins(coins)
	_progress_transaction = false
	_persist_campaign_progress()


func _show_daily_rewards(initial_page: String = "home") -> void:
	SignalBus.play_sfx.emit("case_open")
	if is_instance_valid(_daily_rewards_layer):
		return
	_daily_rewards_layer = CanvasLayer.new()
	_wire_screen_audio(_daily_rewards_layer)
	_daily_rewards_layer.layer = 20
	var hub := RewardsHub.new()
	hub.name = "RewardsHub"
	hub.configure(_campaign_progress, _portrait_gallery, initial_page)
	hub.closed.connect(_close_daily_rewards)
	hub.map_requested.connect(_return_from_activity_to_map)
	hub.settings_requested.connect(_show_activity_settings)
	hub.case_file_requested.connect(_show_case_file)
	hub.play_requested.connect(func():
		_close_daily_rewards()
		_open_portrait_puzzle()
	)
	hub.supply_claim_requested.connect(_claim_daily_supply)
	_daily_rewards_layer.add_child(hub)
	add_child(_daily_rewards_layer)
	_build_bottom_navigation(hub)


func _claim_daily_supply(key: String) -> void:
	var pending: Dictionary = _campaign_progress.get_value("daily", "supply_rewards", {})
	var kind := str(pending.get(key, {}).get("kind", ""))
	if _economy_manager == null: return
	if kind == "life" and _economy_manager.get_lives() >= 5:
		_show_detail("Lives are full", "Your earned life is saved. Claim it when you need it.")
		return
	_progress_transaction = true
	var reward := DailyActivities.claim_supply(_campaign_progress, key, TimeHelper.current_unix_time())
	if not reward.is_empty():
		if kind == "life": _economy_manager.add_life(1)
		else: _economy_manager.add_booster(kind, 1)
	_progress_transaction = false
	_persist_campaign_progress()
	if is_instance_valid(_daily_rewards_layer):
		_daily_rewards_layer.get_node("RewardsHub")._render()
	if not reward.is_empty(): SignalBus.play_sfx.emit("ui_confirm")


func _close_daily_rewards() -> void:
	if is_instance_valid(_daily_rewards_layer):
		_daily_rewards_layer.queue_free()
	_daily_rewards_layer = null


func _show_activity_settings() -> void:
	var layer := _portrait_layer if is_instance_valid(_portrait_layer) else _daily_rewards_layer
	_show_audio_settings(layer)


func _return_from_activity_to_map() -> void:
	_portrait_continuation = Callable()
	_close_portrait_puzzle()
	_close_daily_rewards()
	if is_instance_valid(_pause_layer): _close_pause_menu()
	if _board != null: _board.lock()
	_show_campaign_map(_current_route_id)

func _wire_screen_audio(screen: CanvasLayer) -> void:
	screen.tree_entered.connect(func(): SignalBus.play_sfx.emit("case_open"), CONNECT_ONE_SHOT)
	screen.tree_exiting.connect(func(): SignalBus.play_sfx.emit("case_close"), CONNECT_ONE_SHOT)
