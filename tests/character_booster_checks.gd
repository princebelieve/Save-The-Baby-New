extends Node

class FastBoard extends Board:
	func animate_match_tiles(_tiles: Array, _emit_bursts: bool = true) -> void: pass
	func animate_falling_tiles(_movements: Array) -> void: pass

class CascadeRefill extends RefillSystem:
	var waves := 0
	var extra_waves := 3
	func refill(board, animate: bool = false) -> Array:
		var movements := super.refill(board, animate)
		if waves < extra_waves:
			for x in 3:
				board.remove_tile(Vector2i(x,0))
				board.set_tile(Vector2i(x,0), board._tile_factory.create_tile_at(Constants.TileType.CLOCK, Vector2i(x,0)), false)
		waves += 1
		return movements

var failures: Array[String] = []
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func put(board: Board, cell: Vector2i, kind: int) -> Tile:
	board.remove_tile(cell)
	var tile := board._tile_factory.create_tile_at(kind, cell)
	board.set_tile(cell, tile, false)
	return tile

func fixture(level_id := 1, with_blocker := false) -> Board:
	var data := JsonLoader.load_file("res://levels/level024.json").duplicate(true)
	data.level_id = level_id
	data.board = {"columns": 6, "rows": 6, "tile_size": 64}
	data.moves.total = 40
	data.obstacles = {"items": []}
	if with_blocker: data.obstacles.items = [{"x":0, "y":5, "type":"chain", "health":2}]
	data.tile_pool = {"tiles": ["key", "phone", "recorder", "ethan", "victor"], "weights": [1, 1, 1, 100, 100]}
	data.powerups = {"enabled": true, "available": ["ROCKET", "BOMB", "THUNDER"]}
	var board := FastBoard.new()
	add_child(board)
	check(board.initialize(data), "board initializes")
	for tile in board.get_all_tiles():
		check(int(tile.get_tile_type()) not in [Constants.TileType.ETHAN, Constants.TileType.VICTOR], "characters never spawn from weighted pool")
	for y in 6:
		for x in 6: put(board, Vector2i(x,y), [0,1,3][(x+2*y)%3])
	return board

func settle(board: Board) -> void:
	var deadline := Time.get_ticks_msec() + 15000
	while board.is_locked() and Time.get_ticks_msec() < deadline: await get_tree().process_frame
	check(not board.is_locked(), "turn settles")

func _ready() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/.test-data/"):
		get_tree().quit(1)
		return
	Engine.time_scale = 40
	call_deferred("run")

func run() -> void:
	await check_garden_latch()
	await check_bridge_route()
	await check_campaign_threats()
	await check_detective_crossing()
	await check_booster_parity()
	await check_ethan_gifts()
	await check_smart_ethan()
	await check_rare_ethan_rewards()
	await check_ethan_tray_button()
	for kind in ["rocket", "bomb", "thunder", "ethan", "hammer"]:
		var tray_board := fixture()
		var moves_before := tray_board.get_remaining_moves()
		check(not tray_board.use_booster_at(kind, Vector2i(-1,-1)), "invalid tray target is rejected")
		check(tray_board.get_remaining_moves() == moves_before, "rejected booster leaves moves unchanged")
		check(tray_board.use_booster_at(kind, Vector2i(2,2)), "tray booster activates: " + kind)
		await settle(tray_board)
		check(tray_board.get_remaining_moves() == moves_before, "tray booster and its cascades preserve every move: " + kind)
		tray_board.queue_free()
		await get_tree().process_frame


	# The partner completes a vertical match OFF the rocket's column after swapping.
	for reversed_swap in [false, true]:
		var board := fixture()
		var rocket := put(board, Vector2i(1,1), Constants.TileType.PHONE)
		rocket.set_powerup(Constants.PowerupType.ROCKET)
		rocket.set_meta("powerup_kind", "rocket")
		for cell in [Vector2i(2,1), Vector2i(1,0), Vector2i(1,2)]: put(board, cell, Constants.TileType.CLOCK)
		var batches: Array = []
		board.match_collected.connect(func(types): batches.append(types.duplicate()))
		check(board.swap_tiles(Vector2i(2,1) if reversed_swap else Vector2i(1,1), Vector2i(1,1) if reversed_swap else Vector2i(2,1)), "rocket swap accepted in both directions")
		await settle(board)
		check(not batches.is_empty() and batches[0].count(Constants.TileType.CLOCK) == 3, "rocket and immediate three-match count every objective exactly once")
		board.queue_free()
		await get_tree().process_frame
	var combo_board := fixture()
	var combo_rocket := put(combo_board, Vector2i(1,2), Constants.TileType.PHONE)
	combo_rocket.set_powerup(Constants.PowerupType.ROCKET)
	combo_rocket.set_meta("powerup_kind", "rocket")
	for cell in [Vector2i(2,2), Vector2i(1,0), Vector2i(1,1), Vector2i(1,3), Vector2i(1,4)]: put(combo_board, cell, Constants.TileType.CLOCK)
	var combo_batches: Array = []
	combo_board.match_collected.connect(func(types): combo_batches.append(types.duplicate()))
	check(combo_board.swap_tiles(Vector2i(1,2), Vector2i(2,2)), "rocket plus five-match swap accepted")
	await settle(combo_board)
	check(combo_batches[0].count(Constants.TileType.CLOCK) == 5, "overlapping rocket and five-match objectives are counted once")
	check(combo_board.get_all_tiles().any(func(tile): return str(tile.get_meta("powerup_kind", "")) == "thunder"), "five-match made during a booster swap retains its thunder reward")
	combo_board.queue_free()
	await get_tree().process_frame
	var board := fixture()
	for x in 5: put(board, Vector2i(x,0), Constants.TileType.CLOCK)
	var counts := [0]
	board.match_collected.connect(func(types): counts[0] += types.count(Constants.TileType.CLOCK))
	await board._cascade_processor.process_animated(board)
	var thunder: Tile
	for tile in board.get_all_tiles():
		if str(tile.get_meta("powerup_kind", "")) == "thunder": thunder = tile
	check(thunder != null, "five in a line leaves a usable thunder reward")
	check(counts[0] == 5, "five-match collects all five objectives")
	if thunder != null:
		var before: int = counts[0]
		await board._resolve_external_clear([thunder], "hammer")
		check(counts[0] == before, "retained thunder does not count its original objective twice")
	board.queue_free()
	await get_tree().process_frame
	board = fixture()
	put(board, Vector2i(0,0), Constants.TileType.CLOCK)
	put(board, Vector2i(1,0), Constants.TileType.ETHAN)
	put(board, Vector2i(2,0), Constants.TileType.CLOCK)
	counts[0] = 0
	board.match_collected.connect(func(types): counts[0] += types.count(Constants.TileType.CLOCK))
	await board._cascade_processor.process_animated(board)
	check(counts[0] == 3, "Ethan plus two clues automatically matches and credits all three")
	put(board, Vector2i(0,0), Constants.TileType.CLOCK)
	put(board, Vector2i(1,0), Constants.TileType.CLOCK)
	put(board, Vector2i(2,1), Constants.TileType.ETHAN)
	check(board._move_validator.would_create_match(board, board.get_tile(Vector2i(2,1)), board.get_tile(Vector2i(2,0))), "move validator accepts a wildcard-completed match")
	board.queue_free()
	await get_tree().process_frame
	board = fixture(24)
	var refill := CascadeRefill.new()
	refill.initialize(board._board_generator)
	board.add_child(refill)
	board._cascade_processor._refill_system = refill
	for x in 3: put(board, Vector2i(x,0), Constants.TileType.CLOCK)
	var earned: Array = []
	board.ethan_earned.connect(func(reason): earned.append(reason))
	await board._cascade_processor.process_animated(board)
	check(board._match_waves >= 4, "four real cascade waves are recorded")
	await board._finish_character_turn()
	check(earned.is_empty(), "automatic cascades cannot earn Ethan progress")
	check(not board.get_all_tiles().any(func(tile): return int(tile.get_tile_type()) == Constants.TileType.ETHAN), "cascade reward never places Ethan automatically")
	board.queue_free()
	await get_tree().process_frame
	board = fixture(24, true)
	board._match_waves = 2
	await board._finish_character_turn()
	check(not board.get_all_tiles().any(func(tile): return int(tile.get_tile_type()) == Constants.TileType.ETHAN), "two waves do not earn Ethan")
	var arrivals: Array = []
	board.character_arrived.connect(func(kind): arrivals.append(kind))
	board.ethan_earned.connect(func(_reason): arrivals.append("ethan"))
	board._match_waves = 4
	await board._finish_character_turn()
	check(arrivals.count("ethan") == 0, "four waves do not qualify for Ethan")
	board._match_waves = 0
	board._remaining_moves = 11
	await board._finish_character_turn()
	check(arrivals.count("victor") == 0, "Victor does not appear before 75 percent of moves used")
	board._remaining_moves = 10
	await board._finish_character_turn()
	check(arrivals.count("victor") == 1, "Victor appears at the configured threshold")
	var victor: Tile
	for tile in board.get_all_tiles():
		if int(tile.get_tile_type()) == Constants.TileType.VICTOR: victor = tile
	var old_tiles := board.get_all_tiles().duplicate()
	var blocker_cells := board._obstacles.keys()
	var blocker_health: Array = []
	for cell in blocker_cells: blocker_health.append(board._obstacles[cell].get_obstacle_state().get_health())
	var collections := [0]
	board.match_collected.connect(func(types): collections[0] += types.size())
	if victor != null:
		var cell := victor.get_grid_position()
		var neighbor := cell + (Vector2i.RIGHT if cell.x < 5 else Vector2i.LEFT)
		check(board.swap_tiles(cell, neighbor), "Victor can swap without making a match")
		await settle(board)
		check(collections[0] == 0, "Victor refresh grants no objective or character rewards")
		check(not board.get_all_tiles().any(func(tile): return old_tiles.has(tile)), "Victor replaces every board tile")
		check(board.get_remaining_moves() == 9, "Victor costs exactly one move")
		check(board._obstacles.keys() == blocker_cells, "Victor leaves every blocker in place")
		for index in blocker_cells.size(): check(board._obstacles[blocker_cells[index]].get_obstacle_state().get_health() == blocker_health[index], "Victor does not damage blockers")
		await board._finish_character_turn()
		check(arrivals.count("victor") == 1, "Victor cannot reappear in the same attempt")
	board.queue_free()
	print("CHARACTER_BOOSTER_CHECKS: %d checks; %d failures" % [checks, failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)

func check_bridge_route() -> void:
	var board := FastBoard.new()
	add_child(board)
	check(board.initialize(JsonLoader.load_file("res://levels/level010.json")), "bridge route initializes")
	var welcome_rocket: Tile = board.get_tile(Vector2i(1, 3))
	check(welcome_rocket.has_powerup() and welcome_rocket.get_meta("powerup_kind") == "rocket", "briefed rocket is placed on the starting board")
	check(board.route_barriers_remaining() == 4, "the bridge starts with four route barriers")
	var on_route := Vector2i(2, 3)
	board._damage_obstacle(on_route, board._obstacles[on_route], 2)
	check(board.route_barriers_remaining() == 3, "the remaining barriers still block the bridge after the first chain clears")
	board.remove_tile(on_route)
	board._gravity_solver.apply_gravity(board)
	board._refill_system.refill(board)
	check(board.get_tile(on_route) != null, "the cleared bridge cell receives a falling tile")
	var seal := Vector2i(6, 4)
	var key := put(board, Vector2i(5, 4), Constants.TileType.KEY)
	board._damage_nearby_obstacles([key])
	check(not board._obstacles.has(seal) and board.route_barriers_remaining() == 2, "a key hit opens the far lock")
	for cell in [Vector2i(4, 3), Vector2i(6, 5)]:
		board._damage_obstacle(cell, board._obstacles[cell], 2)
	check(board.route_barriers_remaining() == 0, "clearing the tape and last chain opens the route")
	board.queue_free()
	await get_tree().process_frame


func check_garden_latch() -> void:
	var board := FastBoard.new()
	add_child(board)
	var data := JsonLoader.load_file("res://levels/level005.json")
	check(board.initialize(data), "garden latch level initializes")
	var latch := Vector2i(2, 3)
	var adjacent := Vector2i(2, 2)
	var resisted: Array[Vector2i] = []
	board.obstacle_resisted.connect(func(cell, _title, _requirement): resisted.append(cell))
	board._damage_nearby_obstacles([put(board, adjacent, Constants.TileType.PHONE)])
	check(board._obstacles.has(latch) and resisted == [latch], "garden latch resists an adjacent non-key clear")
	board._damage_nearby_obstacles([put(board, adjacent, Constants.TileType.KEY)])
	check(board._obstacles.has(latch), "first adjacent key clear weakens the catch")
	board._damage_nearby_obstacles([board.get_tile(adjacent)])
	check(not board._obstacles.has(latch), "the second adjacent key clear opens the catch")
	board.queue_free()
	await get_tree().process_frame


func check_campaign_threats() -> void:
	var board := FastBoard.new()
	add_child(board)
	var data := JsonLoader.load_file("res://levels/level750.json")
	check(board.initialize(data), "ordered campaign board initializes")
	var seal := Vector2i(5, 2)
	var chain := Vector2i(5, 4)
	var phone := put(board, Vector2i(5, 3), Constants.TileType.PHONE)
	board._damage_nearby_obstacles([phone], true)
	check(board._obstacles.has(chain) and board._obstacles.has(seal), "a board-created blast cannot open the first tray-only chain or the second seal")
	board._damage_nearby_obstacles([phone])
	check(board._obstacles.has(chain) and board._obstacles.has(seal), "ordinary matches cannot bypass the tray-only chain")
	check(board.use_booster_at("rocket", chain), "an online tray booster can open the first chain")
	await settle(board)
	check(not board._obstacles.has(chain) and board._obstacles.has(seal), "the tray booster opens the chain while preserving the second-seal order")
	phone = put(board, Vector2i(5, 3), Constants.TileType.PHONE)
	board._damage_nearby_obstacles([phone])
	check(not board._obstacles.has(seal), "the matching clue opens the second seal after the tray-only chain clears")
	board._victor_arrived = true
	board._victor_threat_pending = true
	var first := Vector2i(0, 0)
	var second := Vector2i(1, 0)
	put(board, first, Constants.TileType.VICTOR)
	check(not board.swap_tiles(first, second), "Victor cannot refresh a sabotage board by being swapped")
	var moves := board.get_remaining_moves()
	await board._finish_character_turn(true)
	check(board.get_remaining_moves() == moves - 2, "ignoring Victor costs two moves")
	board._victor_threat_pending = true
	put(board, first, Constants.TileType.PHONE)
	await board._finish_character_turn(true)
	check(board.get_remaining_moves() == moves - 2, "clearing Victor prevents the penalty")
	board.queue_free()
	await get_tree().process_frame


func check_detective_crossing() -> void:
	var board := FastBoard.new()
	add_child(board)
	check(board.initialize(JsonLoader.load_file("res://levels/level1047.json")), "detective case initializes")
	var start := Vector2i(5, 1)
	var landing := Vector2i(5, 3)
	var barrier := Vector2i(5, 2)
	var moves := board.get_remaining_moves()
	var cleared := [0]
	board.obstacles_cleared.connect(func(amount: int): cleared[0] += amount)
	check(board.detective_landing(start, Vector2i.DOWN) == landing, "detective previews the far side of the chain")
	board._drag_start = board.get_tile(start)
	board._finish_swipe(board.get_tile(barrier), Vector2(0, 50))
	await settle(board)
	check(not board._obstacles.has(barrier) and cleared[0] >= 1, "detective swipe destroys the chain and credits the objective")
	check(board.get_remaining_moves() == moves - 1, "detective crossing costs one move")
	check(board.detective_landing(landing, Vector2i.DOWN).x < 0, "detective crossing can only be used once per board")
	board.queue_free()
	await get_tree().process_frame


func check_booster_parity() -> void:
	for variant in 6:
		var kind: String = ["rocket", "bomb", "thunder"][variant % 3]
		var board_special := fixture()
		var tray_special := fixture()
		for board in [board_special, tray_special]:
			for cell in [Vector2i(0,0), Vector2i(4,0), Vector2i(0,5), Vector2i(5,5)]:
				put(board, cell, Constants.TileType.CLOCK)
		var carrier := put(board_special, Vector2i(1,2), Constants.TileType.PHONE)
		carrier.set_powerup(Constants.PowerupType.get(kind.to_upper()))
		carrier.set_meta("powerup_kind", kind)
		carrier.set_meta("collection_counted", true)
		put(board_special, Vector2i(2,2), Constants.TileType.CLOCK)
		# Match the post-swap geometry for a tray activation at the same origin.
		put(tray_special, Vector2i(1,2), Constants.TileType.CLOCK)
		put(tray_special, Vector2i(2,2), Constants.TileType.PHONE)
		var board_hits: Array = []
		var tray_hits: Array = []
		var board_counts: Array = []
		var tray_counts: Array = []
		board_special.tiles_matched_with_cells.connect(func(types, cells): board_hits.append(cells.duplicate()); board_counts.append(types.count(Constants.TileType.CLOCK)))
		tray_special.tiles_matched_with_cells.connect(func(types, cells): tray_hits.append(cells.duplicate()); tray_counts.append(types.count(Constants.TileType.CLOCK)))
		check(board_special.swap_tiles(Vector2i(1,2) if variant < 3 else Vector2i(2,2), Vector2i(2,2) if variant < 3 else Vector2i(1,2)), kind + " board activation accepted in either swipe direction")
		await settle(board_special)
		check(tray_special.use_booster_at(kind, Vector2i(1,2) if kind == "thunder" else Vector2i(2,2)), kind + " tray activation accepted")
		await settle(tray_special)
		check(not board_hits.is_empty() and not tray_hits.is_empty(), kind + " produces clear events from both sources")
		if not board_hits.is_empty() and not tray_hits.is_empty():
			var expected: Array = board_hits[0].duplicate()
			var actual: Array = tray_hits[0].duplicate()
			if kind == "thunder": expected.erase(Vector2i(2,2)) # The spent board special itself is also removed.
			expected.sort()
			actual.sort()
			check(expected == actual, kind + " clears identical target cells from tray and board")
			check(board_counts[0] == tray_counts[0], kind + " credits the same objective count")
			if kind == "thunder": check(board_counts[0] == 5, "board Thunder clears all five identical clues, not its carrier's original color")
		check(board_special.get_remaining_moves() == 39 and tray_special.get_remaining_moves() == 40, "only tray use preserves moves: " + kind)
		board_special.queue_free()
		tray_special.queue_free()
		await get_tree().process_frame

func check_ethan_gifts() -> void:
	var board := fixture(1, true)
	var consumed := [0]
	var collected := [0]
	board.booster_used.connect(func(_kind): consumed[0] += 1)
	board.match_collected.connect(func(types): collected[0] += types.size())
	check(board.use_booster_at("ethan", Vector2i(2,2)), "Ethan gift places the character")
	await settle(board)
	check(int(board.get_tile(Vector2i(2,2)).get_tile_type()) == Constants.TileType.ETHAN, "gifted Ethan remains a wildcard, not an area blast")
	check(collected[0] == 0 and board.get_remaining_moves() == 40, "placing Ethan does not clear neighbors or spend moves")
	check(not board.use_booster_at("ethan", Vector2i(4,4)), "a second Ethan cannot replace the existing rare helper")
	check(not board.use_booster_at("ethan", Vector2i(0,5)), "gift cannot overwrite a blocker")
	check(consumed[0] == 1, "failed placements consume no extra gift")
	board.queue_free()
	await get_tree().process_frame
	board = fixture()
	put(board, Vector2i(0,0), Constants.TileType.CLOCK)
	put(board, Vector2i(1,0), Constants.TileType.CLOCK)
	put(board, Vector2i(2,0), Constants.TileType.PHONE)
	collected[0] = 0
	board.match_collected.connect(func(types): collected[0] += types.count(Constants.TileType.CLOCK))
	check(board.use_booster_at("ethan", Vector2i(2,0)), "Ethan gift can complete a chosen clue line")
	await settle(board)
	check(collected[0] == 3, "gifted Ethan completes and credits the same wildcard match as earned Ethan")
	check(board.get_remaining_moves() == 45, "consuming a gifted wildcard awards five moves without spending one")
	board.queue_free()
	await get_tree().process_frame

func check_smart_ethan() -> void:
	const Placement = preload("res://scripts/board/EthanPlacement.gd")
	var board := fixture()
	board._level_data.objectives = [{"type":"COLLECT_ITEMS", "target":"CLOCK", "amount":30}]
	put(board, Vector2i(0,0), Constants.TileType.CLOCK)
	put(board, Vector2i(1,0), Constants.TileType.CLOCK)
	var before := board._grid.duplicate()
	var chosen := Placement.choose(board)
	check(chosen == Vector2i(2,0), "Ethan chooses the cell that completes two objective clues")
	check(board._grid == before and int(board.get_tile(chosen).get_tile_type()) != Constants.TileType.ETHAN, "placement search leaves live tiles untouched")
	board._remaining_moves = 1
	var rewards := [0]
	board.ethan_matched.connect(func(amount): rewards[0] += amount)
	check(board.use_ethan_gift(), "one remaining move still permits smart Ethan placement")
	await settle(board)
	check(board.get_remaining_moves() == 6 and rewards[0] == 5, "immediate Ethan objective match rescues the attempt with exactly five moves")
	board.queue_free()
	await get_tree().process_frame

	board = fixture()
	board._level_data.objectives = [{"type":"COLLECT_ITEMS", "target":"CLOCK", "amount":30}]
	put(board, Vector2i(0,0), Constants.TileType.CLOCK)
	chosen = Placement.choose(board)
	check(absi(chosen.x)+absi(chosen.y) == 1, "with one objective clue, Ethan is placed beside it")
	var special: Tile = board.get_tile(chosen)
	special.set_powerup(Constants.PowerupType.ROCKET)
	special.set_meta("powerup_kind", "rocket")
	var next_chosen := Placement.choose(board)
	check(next_chosen != chosen and not board.get_tile(next_chosen).has_powerup(), "smart placement preserves existing specials")
	board.queue_free()
	await get_tree().process_frame
	board = fixture()
	board._level_data.objectives = [{"type":"COLLECT_ITEMS", "target":"CLOCK", "amount":30}]
	put(board, Vector2i(0,0), Constants.TileType.CLOCK)
	put(board, Vector2i(2,1), Constants.TileType.CLOCK)
	chosen = Placement.choose(board)
	check(Placement.run_size(board,chosen,Constants.TileType.CLOCK) < 2 and Placement.can_complete_next_move(board,chosen,Constants.TileType.CLOCK), "separated clues get a placement that completes the objective on the next move")
	board._remaining_moves = 1
	check(board.use_ethan_gift(), "next-move setup can be placed with one move left")
	await settle(board)
	check(board.get_remaining_moves() == 1, "setting up Ethan does not spend the last move")
	var final_swap := board.find_valid_swap_for_type(Constants.TileType.CLOCK)
	check(final_swap.size() == 2, "placed Ethan provides a usable objective swap")
	if final_swap.size() == 2:
		check(board.swap_tiles(final_swap[0], final_swap[1]), "last objective swap is accepted")
		await settle(board)
		check(board.get_remaining_moves() == 5, "matching Ethan on the last move grants five before failure")
	board.queue_free()
	await get_tree().process_frame
	board = fixture()
	var ethan := put(board, Vector2i(2,2), Constants.TileType.ETHAN)
	board.notify_match_tiles([ethan])
	check(board.get_remaining_moves() == 40, "a blast that merely destroys Ethan does not award match moves")
	ethan.set_meta("wildcard_type", Constants.TileType.KEY)
	board.notify_match_tiles([ethan,ethan])
	board.notify_match_tiles([ethan])
	check(board.get_remaining_moves() == 45, "one Ethan awards five moves once despite duplicate match notifications")
	check(not board.use_ethan_gift(), "existing Ethan prevents wasting another gift")
	board.queue_free()
	await get_tree().process_frame


func check_rare_ethan_rewards() -> void:
	var board := fixture(24)
	var earned: Array = []
	board.ethan_earned.connect(func(reason): earned.append(reason))
	for waves in [0, 4, 7]:
		board._match_waves = waves
		await board._finish_character_turn(true)
		check(earned.is_empty(), "fewer than eight waves cannot earn a gift")
	for waves in [8, 9, 16]:
		var before := earned.size()
		board._match_waves = waves
		await board._finish_character_turn(true)
		check(earned.size() == before + 1, "one qualifying swap earns exactly one gift even beyond eight waves")
		await board._finish_character_turn(true)
		check(earned.size() == before + 1, "finishing the same swap again cannot duplicate its gift")
	board._match_waves = 12
	await board._finish_character_turn()
	check(earned.size() == 3, "setup and tray booster cascades cannot award gifts")
	board.queue_free()
	await get_tree().process_frame
	# A real legal swap followed by controlled refill exercises the production path.
	board = fixture(24)
	var refill := CascadeRefill.new()
	refill.extra_waves = 7
	refill.initialize(board._board_generator)
	board.add_child(refill)
	board._cascade_processor._refill_system = refill
	for cell in [Vector2i(0,0), Vector2i(1,0), Vector2i(2,1)]: put(board, cell, Constants.TileType.CLOCK)
	var real_rewards: Array = []
	board.ethan_earned.connect(func(reason): real_rewards.append(reason))
	check(not board.get_match_finder().has_matches(board), "cascade fixture starts without free matches")
	check(board.swap_tiles(Vector2i(2,1), Vector2i(2,0)), "cascade begins with a legal player swap")
	await settle(board)
	check(real_rewards == ["EIGHT-WAVE CASCADE"], "real eight-wave player cascade earns one gift")
	check(not board.get_all_tiles().any(func(tile): return int(tile.get_tile_type()) == Constants.TileType.ETHAN), "earning a gift never places Ethan on the board")
	board.queue_free()
	await get_tree().process_frame


func check_ethan_tray_button() -> void:
	var game := preload("res://scenes/game/Game.tscn").instantiate() as Game
	add_child(game)
	await get_tree().create_timer(1).timeout
	game._skip_opening_story()
	game.get_node("Managers/LevelManager").load_level(1)
	game._begin_level("alone")
	game._finish_tutorial()
	game._objective_target = "CLOCK"
	game._evidence_goal = 9999
	game._economy_manager.set_ethan_count(2)
	var lives := game._economy_manager.get_lives()
	var board: Board = game._board
	var data := JsonLoader.load_file("res://levels/level001.json").duplicate(true)
	data.board = {"columns":6,"rows":6,"tile_size":64}
	data.obstacles = {"items":[]}
	data.tile_pool = {"tiles":["key","phone","recorder"],"weights":[1,1,1]}
	data.objectives = [{"type":"COLLECT_ITEMS","target":"CLOCK","amount":9999}]
	data.moves.total = 1
	board.initialize(data)
	for y in 6:
		for x in 6: put(board, Vector2i(x,y), [0,1,3][(x+2*y)%3])
	put(board, Vector2i(0,0), Constants.TileType.CLOCK)
	put(board, Vector2i(1,0), Constants.TileType.CLOCK)
	var account := get_node("/root/CloudAccount")
	var online_url: String = account.base_url
	account.base_url = ""
	await game._use_online_tray_booster("ethan", Vector2i(-1, -1))
	account.base_url = online_url
	check(game._economy_manager.get_ethan_count() == 2, "offline tray use keeps Ethan in inventory")
	check(board.use_ethan_gift(), "Ethan places automatically once tray use is authorized")
	await settle(board)
	check(game._economy_manager.get_ethan_count() == 1, "one tray tap consumes exactly one stored Ethan")
	check(board.get_remaining_moves() == 6 and game._moves_remaining == 6, "last-move Ethan bonus reaches the real HUD")
	check(game._evidence_count == 3 and game._booster_confirm == null, "tray tap automatically places Ethan without a confirmation or target step")
	check(game._economy_manager.get_lives() == lives and game._result_layer == null, "rescue resolves before a false failure or life loss")
	game._turn_reward_notices.clear()
	game._on_character_arrived("ethan")
	game._turn_reward_notices.append("ETHAN MATCHED | +5 MOVES")
	var notices := game._settled_turn_reward_notices()
	check(not notices.has("ETHAN IS HERE | Wildcard: Ethan + two matching tiles") and notices.has("ETHAN MATCHED | +5 MOVES"), "consumed Ethan reports his move reward without a stale arrival notice")
	put(board, Vector2i(2,2), Constants.TileType.ETHAN)
	check(game._settled_turn_reward_notices().has("ETHAN IS HERE | Wildcard: Ethan + two matching tiles"), "arrival notice remains when Ethan is still on the board")
	game._turn_reward_notices.clear()
	game._economy_manager.set_ethan_count(0)
	game._current_level_id = 24
	board._level_data.level_id = 24
	board._match_waves = 8
	var tiles_before := board.get_all_tiles().duplicate()
	var moves_before := board.get_remaining_moves()
	await board._finish_character_turn(true)
	check(game._economy_manager.get_ethan_count() == 1 and game._booster_inventory.ethan == 1, "earned Ethan updates persistent inventory and tray")
	check(board.get_all_tiles() == tiles_before and board.get_remaining_moves() == moves_before, "earning Ethan preserves the board and waits for player use even with Ethan already present")
	check(game._turn_reward_notices.has("INCREDIBLE CASCADE | ETHAN +1 IN TRAY"), "earned Ethan notice explains he is saved in the tray")
	game._economy_manager.set_ethan_count(99)
	for reason in ["FIVE IN A ROW", "SPECIAL COMBO", "FOUR-WAVE CASCADE"]: game._on_ethan_earned(reason)
	check(game._economy_manager.get_ethan_count() == 99, "old common achievements cannot award gifts")
	for i in range(3): game._on_ethan_earned("EIGHT-WAVE CASCADE")
	check(game._economy_manager.get_ethan_count() == 102, "further qualifying swaps earn more with no inventory or level cap")
	for i in range(60): game._on_tiles_matched([Constants.TileType.DETECTIVE])
	check(game._economy_manager.get_ethan_count() == 102, "ordinary character tiles cannot farm gifts")
	game._suppress_character_rewards_this_turn = true
	game._on_ethan_earned("EIGHT-WAVE CASCADE")
	check(game._economy_manager.get_ethan_count() == 102, "scripted clears cannot award gifts")
	var reward_manager: RewardManager = game.get_node("Managers/RewardManager")
	var milestone := reward_manager.get_special_move_milestone()
	game._economy_manager.set_booster_count("rocket", 2)
	reward_manager.grant_special_move("rocket", milestone, 2)
	check(game._economy_manager.get_booster_count("rocket") == 3, "milestone restores a low rocket supply")
	var coins := game._economy_manager.get_coins()
	reward_manager.grant_special_move("rocket", milestone * 2, 3)
	check(game._economy_manager.get_booster_count("rocket") == 3 and game._economy_manager.get_coins() == coins + 25, "a stocked milestone awards coins without taking away rockets")
	var mission_cues: Array[String] = []
	var record_voice := func(cue: String):
		if cue == "mission_completed":
			mission_cues.append(cue)
	game._campaign_progress.set_value("missions", "season01", false)
	SignalBus.play_sfx.connect(record_voice)
	game._on_story_finished("season01")
	game._on_story_finished("season01")
	SignalBus.play_sfx.disconnect(record_voice)
	check(mission_cues.size() == 1, "the authored mission outcome plays its voice cue once")
	game.queue_free()
	await get_tree().process_frame
