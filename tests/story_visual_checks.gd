extends Node
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
func _ready() -> void:
	call_deferred("run")
func run() -> void:
	var game: Game = preload("res://scenes/game/Game.tscn").instantiate()
	add_child(game)
	await get_tree().create_timer(2).timeout
	game._start_opening_story()
	await get_tree().create_timer(1).timeout
	game._finish_dialogue_typing()
	check(is_instance_valid(game._story_layer), "conversation screen exists")
	check(game._story_scroll_top_roll == null, "decorative line is absent")
	check(game._story_layer.find_child("StoryBrand",true,false) == null, "conversation omits the logo")
	check(game._dialogue_label.get_theme_font_size("font_size") >= 32, "conversation text remains readable")
	check(game._story_portrait.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "portrait is not cropped")
	check(game._story_dialogue_panel.get_global_rect().encloses(game._dialogue_label.get_global_rect()), "dialogue fits inside the card")
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://.test-data/story-conversation-review.png")
	game._story_layer.queue_free()
	game._campaign_progress.set_value("story_seen", "guard_route_review", false)
	game.get_node("Managers/LevelManager").load_level(43)
	game._set_level_background(game.get_node("Managers/LevelManager").get_level_data())
	var level_backdrop := game.get_node("BackgroundLayer/Background/InvestigationBackground") as TextureRect
	check(level_backdrop.texture != null and level_backdrop.texture.resource_path.ends_with("factory_map_section.jpeg"), "factory perimeter level loads its authored backdrop")
	await game._next_level_after_win()
	await get_tree().process_frame
	check(game._pending_story_id == "guard_route_review" and game._dialogue_label.text.contains("loading bay"), "level 43 story links the guard report to the next objective")
	game._story_manager.end_story()
	await get_tree().process_frame
	game._campaign_progress.set_value("story_seen", "recording_route_review", false)
	game.get_node("Managers/LevelManager").load_level(46)
	game._set_level_background(game.get_node("Managers/LevelManager").get_level_data())
	check(level_backdrop.texture != null and level_backdrop.texture.resource_path.ends_with("topdown_board_scene.jpeg"), "factory interior level switches to its authored backdrop")
	await game._next_level_after_win()
	await get_tree().process_frame
	check(game._pending_story_id == "recording_route_review" and game._dialogue_label.text.contains("recording"), "level 46 story connects the footage to the drawing")
	game._story_manager.end_story()
	await get_tree().process_frame
	game._campaign_progress.set_value("story_seen", "access_log_verified", false)
	game._campaign_progress.set_value("story_seen", "season10", false)
	game.get_node("Managers/LevelManager").load_level(50)
	check(game._unseen_after_level_stories(game.get_node("Managers/LevelManager").get_level_data()) == ["season10", "access_log_verified"], "level 50 queues the reveal and clarification in order")
	await game._next_level_after_win()
	await get_tree().process_frame
	check(game._pending_story_id == "season10", "level 50 opens the access record reveal")
	game._story_manager.end_story()
	await get_tree().process_frame
	check(game._pending_story_id == "access_log_verified", "the clarification follows without returning to the map")
	game._story_manager.end_story()
	await get_tree().process_frame
	check(bool(game._campaign_progress.get_value("story_seen", "access_log_verified", false)) and bool(game._campaign_progress.get_value("story_seen", "season10", false)), "both chapter scenes are recorded as read")
	check(bool(game._campaign_progress.get_value("missions", "access_log_verified", false)), "the mission completes after the clarification scene")
	game._start_campaign_story("delivery_route_verified")
	await get_tree().process_frame
	game._finish_dialogue_typing()
	var background := game._story_layer.get_node("StoryBackground") as TextureRect
	check(background.texture != null and game._story_portrait.texture != null, "delivery conversation loads its location and portrait")
	check(game._dialogue_label.text.contains("delivery route"), "delivery conversation recaps the board's investigation")
	game._story_layer.queue_free()
	game._campaign_progress.set_value("story_seen", "warning_destination_verified", false)
	game.get_node("Managers/LevelManager").load_level(105)
	await game._next_level_after_win()
	await get_tree().process_frame
	game._finish_dialogue_typing()
	check(game._pending_story_id == "warning_destination_verified", "level 105 opens the earned warning scene")
	check(game._dialogue_label.text.contains("failed-delivery packet"), "warning scene connects the evidence to Amara")
	game._story_layer.queue_free()
	game._campaign_progress.set_value("story_seen", "serial100_outro", false)
	game.get_node("Managers/LevelManager").load_level(1050)
	await game._next_level_after_win()
	await get_tree().process_frame
	game._finish_dialogue_typing()
	check(game._pending_story_id == "serial100_outro" and game._portrait_layer == null, "the earned finale opens before the side puzzle")
	check(game._dialogue_label.text.contains("hear me"), "the finale opens on Amara speaking to Ethan")
	game.queue_free()
	await get_tree().process_frame
	print("STORY_VISUAL_CHECKS: %d failures" % failures)
	get_tree().quit(0 if failures==0 else 1)
