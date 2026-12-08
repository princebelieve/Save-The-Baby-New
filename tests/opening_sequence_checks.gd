extends Node

const FINAL_LEVEL := 5
const SEED := 20261104
const WAIT_MS := 12000

var game: Game
var failures: Array[String] = []
var completed: Array[int] = []
var guided_swaps := 0


func _ready() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/.test-data/") or FileAccess.file_exists(Game.CAMPAIGN_PROGRESS_PATH):
		push_error("Opening sequence checks need a fresh, isolated .test-data profile.")
		get_tree().quit(1)
		return
	call_deferred("_run")


func _run() -> void:
	RandomGenerator.initialize(SEED)
	get_window().content_scale_size = Vector2i(720, 1280)
	get_window().size = Vector2i(720, 1280)
	game = preload("res://scenes/game/Game.tscn").instantiate()
	add_child(game)
	await get_tree().create_timer(2.0).timeout
	Engine.time_scale = 12.0
	SignalBus.level_completed.connect(func(level: int): completed.append(level))
	game._skip_opening_story()
	await get_tree().process_frame
	if game._tutorial_action == "campaign_map_intro":
		game._tutorial_overlay._acknowledge_button.pressed.emit()
	# Keep the optional portrait invitation from interrupting this first sequence.
	game._campaign_progress.set_value("daily", "portrait_offer_presented", DailyActivities.slot_at(TimeHelper.current_unix_time()))
	if _check(game._highest_unlocked_level == 1, "Only the first level is unlocked on a fresh profile") and _choose_first_level():
		await _play_sequence()
	game.queue_free()
	await get_tree().process_frame
	print("OPENING_SEQUENCE_CHECKS: %d natural wins, %d failures" % [completed.size(), failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)


func _choose_first_level() -> bool:
	var first := game._campaign_map.find_child("Level001", true, false) as BaseButton
	if not _check(is_instance_valid(first) and not first.disabled, "The first case is selectable on the campaign map"):
		return false
	first.pressed.emit()
	return true


func _play_sequence() -> void:
	for level in range(1, FINAL_LEVEL + 1):
		if not await _enter_briefing(level):
			return
		if not await _play_until_win(level):
			return
		if not _check(game._highest_unlocked_level == level + 1, "Winning level %d unlocks the next case" % level):
			return
		if not _check(not game._board.visible, "The winning board exits before the result"):
			return
		var button := _button_by_text(game._result_layer, "READ WHAT HAPPENED" if level == FINAL_LEVEL else "NEXT CASE")
		if not _check(is_instance_valid(button), "Level %d offers the expected next action" % level):
			return
		button.pressed.emit()
		await get_tree().process_frame

	if not _check(is_instance_valid(game._story_layer) and game._pending_story_id == "season01", "The actual Level 5 victory opens the garden-gate scene"):
		return
	await _read_story()
	_check(is_instance_valid(game._campaign_map), "The garden-gate scene returns to the campaign map")
	_check(game._campaign_progress.get_value("missions", "season01", false), "The completed scene records the mission")
	_check(completed == [1, 2, 3, 4, 5] and guided_swaps == 1, "All five boards passed through real wins and the player made one guided move")
	var saved := ConfigFile.new()
	CampaignProgressStore.read(saved, Game.CAMPAIGN_PROGRESS_PATH)
	_check(CampaignProgressStore.unlocked_level(saved.get_value("campaign", "completed_levels", {}), 1050) == 6, "The saved progression unlocks Level 6")


func _enter_briefing(level: int) -> bool:
	if is_instance_valid(game._chapter_layer):
		var enter := game._chapter_layer.find_child("EnterChapter", true, false) as BaseButton
		if not _check(is_instance_valid(enter), "New chapter offers its normal entry control"):
			return false
		enter.pressed.emit()
		await get_tree().process_frame
	if is_instance_valid(game._story_layer):
		await _read_story()
	var deadline := Time.get_ticks_msec() + WAIT_MS
	while not is_instance_valid(game._briefing_layer) and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	var play := _button_by_text(game._briefing_layer, "PLAY")
	if not _check(is_instance_valid(play), "Case %d reaches its briefing" % level):
		return false
	if level == 4:
		var labels := game._briefing_layer.find_children("*", "Label", true, false)
		if not _check(labels.any(func(label: Label) -> bool:
			return label.is_visible_in_tree() and label.text.contains("Collect ") and label.text.contains("Open the marked route")
		), "The mixed briefing displays both the collection and route objectives"):
			return false
	play.pressed.emit()
	await get_tree().process_frame
	return _check(is_instance_valid(game._board) and game._board.visible and game._current_level_id == level,
		"Normal Play starts the expected visible board for case %d" % level)


func _play_until_win(level: int) -> bool:
	for attempt in range(1, 4):
		var lives_before := game._economy_manager.get_lives()
		if not await _play_attempt(level):
			return false
		if completed.has(level):
			print("OPENING_SEQUENCE Level %d cleared on attempt %d" % [level, attempt])
			return true
		print("OPENING_SEQUENCE Level %d lost attempt %d (%d/%d evidence, %d route barriers)" % [
			level, attempt, game._evidence_count, game._evidence_goal, game._board.route_barriers_remaining()])
		if not _check(game._board.visible and game._highest_unlocked_level == level and game._economy_manager.get_lives() == lives_before - 1,
			"The failed attempt remains recoverable and costs a life without unlocking the next case"):
			return false
		var retry := _button_by_text(game._result_layer, "RETRY CASE")
		if not is_instance_valid(retry) or attempt == 3:
			break
		retry.pressed.emit()
		await get_tree().process_frame
		if not await _enter_briefing(level):
			return false
		if not _check(not game._tutorial_active, "Retrying the case does not repeat its opening tutorial"):
			return false
	return _check(false, "Case %d reached no win in three ordinary attempts" % level)


func _play_attempt(level: int) -> bool:
	var board := game._board
	var expires := Time.get_ticks_msec() + 4 * WAIT_MS
	while not is_instance_valid(game._result_layer) and Time.get_ticks_msec() < expires:
		if game._tutorial_active and game._tutorial_action != "guided_swap":
			var acknowledge := game._tutorial_overlay._acknowledge_button
			if not _check(acknowledge.visible, "The opening lesson offers its normal acknowledgement"):
				return false
			acknowledge.pressed.emit()
			await get_tree().process_frame
			continue
		var deadline := Time.get_ticks_msec() + WAIT_MS
		while not is_instance_valid(game._result_layer) and (board.is_locked() or game._result_in_progress) and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
			if game._tutorial_active and game._tutorial_action != "guided_swap":
				break
		if is_instance_valid(game._result_layer):
			return true
		if game._tutorial_active and game._tutorial_action != "guided_swap":
			continue
		if not _check(not board.is_locked() and not game._result_in_progress, "The board or result settles after a move"):
			return false
		if game._tutorial_action == "guided_swap":
			var required := board.get_required_swap()
			if not _check(level == 1 and required.size() == 2, "Only Level 1 requires the opening guided swap"):
				return false
			var before := board.get_remaining_moves()
			await _tap(board.get_cell_screen_rect(required[0]).get_center())
			await _tap(board.get_cell_screen_rect(required[1]).get_center())
			while board.is_locked() and game._tutorial_action == "guided_swap" and Time.get_ticks_msec() < deadline:
				await get_tree().process_frame
			if not _check(board.get_remaining_moves() == before - 1, "The guided pointer swap spends one real move"):
				return false
			guided_swaps += 1
			continue
		var move := _choose_move(board)
		if not _check(move.size() == 2 and board.swap_tiles(move[0], move[1]), "Case %d accepts the next legal swap" % level):
			return false
	return _check(is_instance_valid(game._result_layer), "Case %d reaches a result within the attempt deadline" % level)


func _choose_move(board: Board) -> Array[Vector2i]:
	for first_tile in board.get_all_tiles():
		if not first_tile.has_powerup():
			continue
		var first: Vector2i = first_tile.get_grid_position()
		for offset in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			var second: Vector2i = first + offset
			if board.get_tile(second) != null and not board.is_swap_blocked(first) and not board.is_swap_blocked(second):
				return [first, second]

	var move: Array[Vector2i] = []
	if board.route_barriers_remaining() > 0 or game._objective_type == "DESTROY_OBSTACLES":
		move = board.find_valid_swap_near_obstacle()
	if move.is_empty() and game._objective_type == "COLLECT_ITEMS":
		move = board.find_valid_swap_for_type(int(Constants.TileType.get(game._objective_target, -1)))
	if move.is_empty():
		move = board.find_valid_swap_for_type(-1, 4)
	return board.find_valid_swap() if move.is_empty() else move


func _read_story() -> void:
	for line in 20:
		if not is_instance_valid(game._story_layer):
			return
		game._story_continue_button.pressed.emit()
		await get_tree().process_frame


func _button_by_text(parent: Node, label: String) -> Button:
	if is_instance_valid(parent):
		for child in parent.find_children("*", "Button", true, false):
			if child.text == label:
				return child
	return null


func _tap(point: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		get_viewport().push_input(event, true)
		await get_tree().process_frame


func _check(condition: bool, message: String) -> bool:
	if not condition:
		failures.append(message)
		push_error(message)
	return condition
