extends Node2D
class_name Board

signal moves_changed(remaining_moves: int)
signal move_rejected
signal match_collected(tile_types: Array)
signal turn_resolved
signal booster_used(kind: String)
signal tray_booster_requested(kind: String, cell: Vector2i)
signal obstacle_resisted(cell: Vector2i, title: String, requirement: String)
signal victor_sabotage_resolved(moves_lost: int)
signal obstacles_cleared(amount: int)
signal obstacle_damaged(cell: Vector2i, remaining_health: int, destroyed: bool)
signal tiles_matched_with_cells(tile_types: Array, cells: Array)
signal special_created(kind: String)
signal special_activated(kind: String)
signal powerup_blast(kind: String, cell: Vector2i)
signal rocket_combo(origins: Array, cells: Array)
signal tile_burst(cell: Vector2i)
signal player_interacted
signal character_arrived(kind: String)
signal ethan_earned(reason: String)
signal ethan_matched(extra_moves: int)
var _match_waves := 0
var _victor_arrived := false
var _victor_threat_pending := false
var _resolving_player_match := false
var _detective_crossing_used := false
var _special_hit_wave := false

var _grid: Dictionary = {}
var _last_rejection_reason := "no_match"
var _locked: bool = false
var _level_data: Dictionary = {}
var _tile_size: int = 64
var _drag_start: Tile
var _tap_selection: Tile
var _press_screen_position: Vector2 = Vector2.ZERO
var _active_touch_index := -1
var _locked_touch_index := -1
var _locked_touch_start := Vector2.ZERO
var _locked_touch_started_msec := -1
var _last_screen_touch_msec := -10000
var _blocked_cells: Dictionary = {}
var _remaining_moves: int = 0
var _required_swap: Array[Vector2i] = []
var _required_booster_target := Vector2i(-1, -1)
var _booster_mode := ""
var _obstacles: Dictionary = {}
var _obstacle_database: ObstacleDatabase
var _obstacle_factory: ObstacleFactory
var _shake_tween: Tween
var _shake_origin := Vector2.ZERO
var _suggested_move_tween: Tween
var _suggested_move_tiles: Array[Tile] = []
var _suggested_move_origins: Array[Vector2] = []

var _tile_database: TileDatabase
var _tile_factory: TileFactory
var _board_generator: BoardGenerator
var _move_validator: MoveValidator
var _match_finder: MatchFinder
var _gravity_solver: GravitySolver
var _refill_system: RefillSystem
var _cascade_processor: CascadeProcessor
var _board_shuffler: BoardShuffler


func initialize(level_data: Dictionary) -> bool:
	clear_suggested_move_hint()
	_stop_celebration_shake()
	_level_data = level_data.duplicate(true)
	_blocked_cells.clear()
	var board_config: Dictionary = _level_data.get("board", {})
	for cell_value in board_config.get("blocked_cells", []):
		var cell := _read_board_cell(cell_value)
		if cell.x >= 0 and cell.y >= 0 and cell.x < int(board_config.get("columns", 0)) and cell.y < int(board_config.get("rows", 0)):
			_blocked_cells[cell] = true
	_locked = false
	_tap_selection = null
	_remaining_moves = int(_level_data.get("moves", {}).get("total", 0))
	_match_waves = 0
	_victor_arrived = false
	_victor_threat_pending = false
	_resolving_player_match = false
	_detective_crossing_used = false
	_special_hit_wave = false
	_grid.clear()
	_clear_systems()
	_create_systems()
	if _board_generator == null:
		return false

	var generated: Dictionary = _board_generator.generate(_level_data)
	if generated.is_empty():
		push_error("Board: Board generation failed for level %s." % _level_data.get("level_id", "?"))
		return false

	_grid = generated
	var board_data: Dictionary = _level_data.get("board", {})
	var configured_tile_size := int(board_data.get("tile_size", 64))
	var columns := maxi(get_width(), 1)
	var viewport_size := get_viewport_rect().size
	var board_top := 244.0
	var board_bottom := viewport_size.y - 216.0
	var horizontal_limit := int(floor((viewport_size.x - 32.0) / columns))
	var vertical_limit := int(floor((board_bottom - board_top) / maxi(get_height(), 1)))
	# Respect the HUD and booster tray on short phones as well as tall screens.
	_tile_size = maxi(24, mini(maxi(configured_tile_size, horizontal_limit), mini(horizontal_limit, vertical_limit)))
	for position in _grid:
		var tile: Tile = _grid[position]
		_attach_tile(tile, position)
		tile.scale = Vector2.ONE * 0.12
		var spawn_tween := create_tween()
		spawn_tween.tween_property(tile, "scale", Vector2.ONE * 1.28, 0.24).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		spawn_tween.tween_property(tile, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	_load_obstacles()
	for entry in board_data.get("starting_specials", []):
		var cell := _read_board_cell(entry.get("cell", []))
		var kind := str(entry.get("kind", "")).to_lower()
		var powerup := int(Constants.PowerupType.get(kind.to_upper(), -1))
		var tile: Tile = get_tile(cell)
		if tile != null and not is_swap_blocked(cell) and powerup >= 0:
			tile.set_powerup(powerup)
			tile.set_meta("powerup_kind", kind)
	if board_data.has("detective_start"):
		var detective_cell := _read_board_cell(board_data.detective_start)
		if get_tile(detective_cell) != null and not is_swap_blocked(detective_cell):
			_replace_character_at(Constants.TileType.DETECTIVE, detective_cell)
	if _board_shuffler != null and _board_shuffler.needs_shuffle(self):
		_board_shuffler.shuffle(self)

	position = Vector2(
		(viewport_size.x - get_width() * _tile_size) * 0.5,
		board_top + maxf(0.0, board_bottom - board_top - get_height() * _tile_size) * 0.5
	)
	_shake_origin = position
	moves_changed.emit(_remaining_moves)
	queue_redraw()
	return true


func viewport_width() -> float:
	return get_viewport_rect().size.x


func _draw() -> void:
	if _grid.is_empty() or _tile_size <= 0:
		return
	var board_size := Vector2(get_width() * _tile_size, get_height() * _tile_size)
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("#10283a")
	frame.border_color = Color("#d6b66e")
	frame.set_border_width_all(4)
	frame.set_corner_radius_all(16)
	frame.set_content_margin_all(10)
	draw_style_box(frame, Rect2(Vector2(-10, -10), board_size + Vector2(20, 20)))
	for y in get_height():
		for x in get_width():
			var position := Vector2i(x, y)
			if _blocked_cells.has(position):
				continue
			var inset := 2.0
			var cell := Rect2(Vector2(x * _tile_size + inset, y * _tile_size + inset), Vector2(_tile_size - inset * 2.0, _tile_size - inset * 2.0))
			var fill := Color("#18354b") if (x + y) % 2 == 0 else Color("#1c3b50")
			draw_rect(cell, fill, true)
			if _level_data.get("board", {}).get("route_cells", []).has([x, y]):
				draw_rect(cell.grow(-3), Color("#f8d778"), false, 4.0)
			draw_rect(cell, Color(0.55, 0.75, 0.82, 0.16), false, 1.0)


func reset() -> void:
	for tile in _grid.values():
		if is_instance_valid(tile):
			tile.queue_free()
	_grid.clear()
	initialize(_level_data)


func clear() -> void:
	for tile in _grid.values():
		if is_instance_valid(tile):
			tile.queue_free()
	_grid.clear()
	for obstacle in _obstacles.values():
		if is_instance_valid(obstacle): obstacle.queue_free()
	_obstacles.clear()
	_drag_start = null


func _clear_systems() -> void:
	for system in [
		_tile_database, _tile_factory, _board_generator, _move_validator,
		_match_finder, _gravity_solver, _refill_system,
		_cascade_processor, _board_shuffler, _obstacle_factory, _obstacle_database
	]:
		if system != null and is_instance_valid(system):
			system.queue_free()
	_tile_database = null
	_tile_factory = null
	_board_generator = null
	_move_validator = null
	_match_finder = null
	_gravity_solver = null
	_refill_system = null
	_cascade_processor = null
	_board_shuffler = null
	_obstacle_factory = null
	_obstacle_database = null
	for obstacle in _obstacles.values():
		if is_instance_valid(obstacle): obstacle.queue_free()
	_obstacles.clear()


func _create_systems() -> void:
	_tile_database = TileDatabase.new()
	add_child(_tile_database)
	_tile_database.initialize()

	var tile_scene := ResourceManager.load_scene(Constants.ScenePaths.TILE)
	if tile_scene == null:
		push_error("Board: Tile scene could not be loaded.")
		_tile_database.queue_free()
		_tile_database = null
		return
	_tile_factory = TileFactory.new()
	add_child(_tile_factory)
	_tile_factory.initialize(tile_scene, _tile_database)

	_board_generator = BoardGenerator.new()
	add_child(_board_generator)
	_board_generator.initialize(_tile_factory, _tile_database)

	_move_validator = MoveValidator.new()
	_match_finder = MatchFinder.new()
	_gravity_solver = GravitySolver.new()
	_refill_system = RefillSystem.new()
	_cascade_processor = CascadeProcessor.new()
	_board_shuffler = BoardShuffler.new()
	_obstacle_database = ObstacleDatabase.new()
	add_child(_obstacle_database)
	_obstacle_database.initialize()
	_obstacle_factory = ObstacleFactory.new()
	add_child(_obstacle_factory)
	_obstacle_factory.initialize(_obstacle_database)
	for system in [_move_validator, _match_finder, _gravity_solver, _refill_system, _cascade_processor, _board_shuffler]:
		add_child(system)
	_move_validator.initialize()
	_match_finder.initialize()
	_gravity_solver.initialize()
	_refill_system.initialize(_board_generator)
	_cascade_processor.initialize(_match_finder, _gravity_solver, _refill_system)
	_board_shuffler.initialize()


func get_width() -> int:
	var board_data: Dictionary = _level_data.get("board", {})
	return int(board_data.get("columns", 0))


func get_height() -> int:
	var board_data: Dictionary = _level_data.get("board", {})
	return int(board_data.get("rows", 0))


func get_size() -> Vector2i:
	return Vector2i(get_width(), get_height())


func get_remaining_moves() -> int:
	return _remaining_moves


func is_inside(position: Vector2i) -> bool:
	return position.x >= 0 and position.y >= 0 and position.x < get_width() and position.y < get_height()


func is_playable_cell(position: Vector2i) -> bool:
	return is_inside(position) and not _blocked_cells.has(position)


func is_swap_blocked(position: Vector2i) -> bool:
	return not is_playable_cell(position) or _obstacles.has(position)

func is_flow_cell(cell: Vector2i) -> bool:
	if not is_playable_cell(cell): return false
	var obstacle: Obstacle = _obstacles.get(cell)
	# Tape is a coating; chains/locks anchor a captive tile, hazards occupy a cell.
	return obstacle == null or int(obstacle.get_obstacle_type()) == int(Constants.ObstacleType.TAPE)

func is_refill_source(cell: Vector2i) -> bool:
	var sources: Array = _level_data.get("board", {}).get("spawn_points", [])
	if sources.is_empty():
		if not is_flow_cell(cell): return false
		# A cut-out at the board's top exposes the first playable cell below it.
		# An actual blocker above is never treated as an opening.
		for y in range(cell.y):
			if is_playable_cell(Vector2i(cell.x, y)): return false
		return true
	for source in sources:
		if _read_board_cell(source) == cell: return is_flow_cell(cell)
	return false


func route_barriers_remaining() -> int:
	var remaining := 0
	for entry in _level_data.get("board", {}).get("route_cells", []):
		var cell := _read_board_cell(entry)
		if not is_playable_cell(cell) or _obstacles.has(cell):
			remaining += 1
	return remaining


func _read_board_cell(value: Variant) -> Vector2i:
	if value is Vector2i:
		return value
	if value is Array and value.size() >= 2:
		return Vector2i(int(value[0]), int(value[1]))
	if value is Dictionary:
		return Vector2i(int(value.get("x", -1)), int(value.get("y", -1)))
	return Vector2i(-1, -1)


func would_form_match_with_type(position: Vector2i, tile_type: int) -> bool:
	if not is_inside(position):
		return false
	for direction in [Vector2i.RIGHT, Vector2i.DOWN]:
		var count := 1
		for sign_value in [-1, 1]:
			var cursor: Vector2i = position + direction * sign_value
			while is_inside(cursor):
				var neighbor: Tile = get_tile(cursor)
				if neighbor == null or int(neighbor.get_tile_type()) != tile_type:
					break
				count += 1
				cursor += direction * sign_value
		if count >= 3:
			return true
	return false


func set_tile(position: Vector2i, tile, animate_spawn: bool = true) -> void:
	if not is_playable_cell(position):
		return
	if tile == null:
		_grid.erase(position)
		return
	var is_new_tile: bool = tile.get_parent() == null
	_grid[position] = tile
	tile.set_grid_position(position)
	_attach_tile(tile, position)
	if is_new_tile and animate_spawn:
		tile.scale = Vector2.ONE * 0.45
		var spawn_tween := create_tween()
		spawn_tween.tween_property(tile, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func get_tile(position: Vector2i):
	if not is_inside(position):
		return null
	return _grid.get(position, null)


func get_tile_size() -> int:
	return _tile_size


func remove_tile(position: Vector2i) -> void:
	if not is_inside(position):
		return
	var tile = _grid.get(position, null)
	_grid.erase(position)
	if tile != null and is_instance_valid(tile):
		tile.queue_free()


func has_tile(position: Vector2i) -> bool:
	return _grid.get(position, null) != null


func swap_tiles(position_a: Vector2i, position_b: Vector2i) -> bool:
	if _locked or _move_validator == null or not is_inside(position_a) or not is_inside(position_b):
		return false
	if is_swap_blocked(position_a) or is_swap_blocked(position_b):
		_reject_move("blocked")
		return false
	clear_suggested_move_hint()
	var tile_a: Tile = get_tile(position_a)
	var tile_b: Tile = get_tile(position_b)
	if tile_a == null or tile_b == null:
		return false
	if not _move_validator.is_adjacent(tile_a, tile_b):
		_reject_move("not_adjacent")
		return false
	if not _required_swap.is_empty() and not _is_required_swap(position_a, position_b):
		_reject_move("tutorial")
		return false
	var special_tile: Tile = tile_a if tile_a.has_powerup() else (tile_b if tile_b.has_powerup() else null)
	if special_tile == null and not _move_validator.is_valid_swipe(tile_a, tile_b):
		_reject_move("no_match")
		_animate_invalid_move(tile_a, tile_b)
		return false
	_locked = true
	_required_swap.clear()
	_clear_tutorial_highlights()
	_grid[position_a] = tile_b
	_grid[position_b] = tile_a
	tile_a.set_grid_position(position_b)
	tile_b.set_grid_position(position_a)
	_animate_swap_then_resolve(tile_a, tile_b, special_tile)
	return true


func _animate_swap_then_resolve(tile_a: Tile, tile_b: Tile, special_tile: Tile = null) -> void:
	SignalBus.play_sfx.emit("tile_swap")
	var destination_a := _cell_center(tile_a.get_grid_position())
	var destination_b := _cell_center(tile_b.get_grid_position())
	var tween := create_tween().set_parallel(true)
	tween.tween_property(tile_a, "position", destination_a, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(tile_b, "position", destination_b, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tween.finished
	_spend_move()
	_match_waves = 0
	if not uses_victor_sabotage() and (int(tile_a.get_tile_type()) == Constants.TileType.VICTOR or int(tile_b.get_tile_type()) == Constants.TileType.VICTOR):
		# A disaster replaces pieces, without collecting evidence or damaging blockers.
		powerup_blast.emit("victor", tile_a.get_grid_position())
		await animate_match_tiles(get_all_tiles())
		repair_dead_board(true)
	elif special_tile != null:
		var partner := tile_b if special_tile == tile_a else tile_a
		await _resolve_special_powerup(special_tile, partner)
	else:
		_resolving_player_match = true
		await _cascade_processor.process_animated(self)
		_resolving_player_match = false
	await _finish_character_turn(true)
	_locked = false
	turn_resolved.emit()
	if _board_shuffler != null and _board_shuffler.needs_shuffle(self):
		_board_shuffler.shuffle(self)


func _animate_invalid_move(tile_a: Tile, tile_b: Tile) -> void:
	var original_a := tile_a.position
	var original_b := tile_b.position
	var offset := Vector2(5.0, 0.0) if absf(original_a.x - original_b.x) > absf(original_a.y - original_b.y) else Vector2(0.0, 5.0)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(tile_a, "position", original_a + offset, 0.045)
	tween.tween_property(tile_b, "position", original_b + offset, 0.045)
	tween.chain().tween_property(tile_a, "position", original_a - offset, 0.045)
	tween.parallel().tween_property(tile_b, "position", original_b - offset, 0.045)
	tween.chain().tween_property(tile_a, "position", original_a, 0.045)
	tween.parallel().tween_property(tile_b, "position", original_b, 0.045)


func _cell_center(grid_position: Vector2i) -> Vector2:
	return Vector2((grid_position.x + 0.5) * _tile_size, (grid_position.y + 0.5) * _tile_size)


func notify_match_tiles(tiles: Array, inventory_hit: bool = false, special_hit: bool = false) -> void:
	var special_action_hit := inventory_hit or special_hit or _special_hit_wave
	_special_hit_wave = false
	var tile_types: Array = []
	var cells: Array = []
	for tile in tiles:
		if tile != null:
			if int(tile.get_tile_type()) == Constants.TileType.ETHAN and tile.has_meta("wildcard_type") and not bool(tile.get_meta("ethan_rewarded", false)):
				tile.set_meta("ethan_rewarded", true)
				var bonus := int(ConfigLoader.load_config(Constants.ConfigPaths.ECONOMY).get("board_characters", {}).get("ethan_match_moves", 5))
				add_reward_moves(bonus)
				ethan_matched.emit(bonus)
			tile_types.append(-1 if bool(tile.get_meta("collection_counted", false)) else tile.get_meta("wildcard_type", tile.get_tile_type()))
			cells.append(tile.get_grid_position())
	match_collected.emit(tile_types)
	tiles_matched_with_cells.emit(tile_types, cells)
	SignalBus.matches_found.emit(tiles)
	_damage_nearby_obstacles(tiles,special_action_hit,inventory_hit)


func find_valid_swap() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if _move_validator == null:
		return result
	for y in range(get_height()):
		for x in range(get_width()):
			var first := Vector2i(x, y)
			for offset in [Vector2i.RIGHT, Vector2i.DOWN]:
				var second: Vector2i = first + offset
				if is_inside(second) and _move_validator.is_valid_swipe(get_tile(first), get_tile(second)):
					result.append(first)
					result.append(second)
					return result
	return result


func show_suggested_move_hint(cells: Array[Vector2i]) -> void:
	clear_suggested_move_hint()
	if _locked or cells.size() != 2:
		return
	for cell in cells:
		var tile: Tile = get_tile(cell)
		if tile != null:
			_suggested_move_tiles.append(tile)
	if _suggested_move_tiles.size() != 2:
		clear_suggested_move_hint()
		return
	for tile in _suggested_move_tiles:
		_suggested_move_origins.append(tile.position)
	_suggested_move_tween = create_tween().set_loops(3)
	for index in 2:
		var other_index := 1 - index
		_suggested_move_tween.parallel().tween_property(_suggested_move_tiles[index], "position", _suggested_move_origins[other_index], 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_suggested_move_tween.parallel().tween_property(_suggested_move_tiles[index], "scale", Vector2.ONE * 1.14, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_suggested_move_tween.parallel().tween_property(_suggested_move_tiles[index], "modulate", Color(1.4, 1.25, 0.62, 1.0), 0.28)
	_suggested_move_tween.chain()
	for index in 2:
		_suggested_move_tween.parallel().tween_property(_suggested_move_tiles[index], "position", _suggested_move_origins[index], 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_suggested_move_tween.parallel().tween_property(_suggested_move_tiles[index], "scale", Vector2.ONE, 0.24)
		_suggested_move_tween.parallel().tween_property(_suggested_move_tiles[index], "modulate", Color.WHITE, 0.24)
	_suggested_move_tween.tween_interval(0.2)
	_suggested_move_tween.finished.connect(clear_suggested_move_hint)


func clear_suggested_move_hint() -> void:
	if _suggested_move_tween != null and _suggested_move_tween.is_running():
		_suggested_move_tween.kill()
	_suggested_move_tween = null
	for index in _suggested_move_tiles.size():
		var tile := _suggested_move_tiles[index]
		if is_instance_valid(tile):
			if index < _suggested_move_origins.size():
				tile.position = _suggested_move_origins[index]
			tile.scale = Vector2.ONE
			tile.reset_tile_modulate()
	_suggested_move_tiles.clear()
	_suggested_move_origins.clear()


func find_valid_swap_for_type(target_type: int, minimum_match_size: int = 3) -> Array[Vector2i]:
	if _move_validator == null or _match_finder == null:
		return []
	for y in range(get_height()):
		for x in range(get_width()):
			var first := Vector2i(x, y)
			for offset in [Vector2i.RIGHT, Vector2i.DOWN]:
				var second: Vector2i = first + offset
				if not is_inside(second):
					continue
				var first_tile: Tile = get_tile(first)
				var second_tile: Tile = get_tile(second)
				if not _move_validator.is_valid_swipe(first_tile, second_tile):
					continue
				_grid[first] = second_tile
				_grid[second] = first_tile
				first_tile.set_grid_position(second)
				second_tile.set_grid_position(first)
				var collects_target := false
				for found_match in _match_finder.find_all_matches(self):
					if found_match.size() < minimum_match_size:
						continue
					if target_type < 0:
						collects_target = true
						break
					for tile in found_match.get_tiles():
						if int(tile.get_tile_type()) == target_type:
							collects_target = true
							break
					if collects_target:
						break
				_grid[first] = first_tile
				_grid[second] = second_tile
				first_tile.set_grid_position(first)
				second_tile.set_grid_position(second)
				if collects_target:
					return [first, second]
	return []


func get_required_swap() -> Array[Vector2i]:
	return _required_swap.duplicate()


func get_cell_screen_rect(cell: Vector2i) -> Rect2:
	if not is_inside(cell):
		return Rect2()
	var transform := get_global_transform_with_canvas()
	var top_left := transform * Vector2(cell.x * _tile_size, cell.y * _tile_size)
	var bottom_right := transform * Vector2((cell.x + 1) * _tile_size, (cell.y + 1) * _tile_size)
	return Rect2(top_left, bottom_right - top_left)


func get_obstacle_screen_rect(cell: Vector2i) -> Rect2:
	return get_cell_screen_rect(cell) if _obstacles.has(cell) else Rect2()


func find_powerup_cell() -> Vector2i:
	for cell in _grid:
		var tile: Tile = _grid[cell]
		if tile != null and tile.has_powerup():
			return cell
	return Vector2i(-1, -1)


func find_valid_swap_near_obstacle() -> Array[Vector2i]:
	for y in range(get_height()):
		for x in range(get_width()):
			var first := Vector2i(x, y)
			for offset in [Vector2i.RIGHT, Vector2i.DOWN]:
				var second: Vector2i = first + offset
				if not is_inside(second) or not _move_validator.is_valid_swipe(get_tile(first), get_tile(second)):
					continue
				var first_tile: Tile = get_tile(first)
				var second_tile: Tile = get_tile(second)
				set_tile(first, second_tile)
				set_tile(second, first_tile)
				var touches_obstacle := false
				for found_match in _match_finder.find_all_matches(self):
					for tile in found_match.get_tiles():
						for obstacle_cell in _obstacles.keys():
							var obstacle: Obstacle = _obstacles[obstacle_cell]
							if bool(obstacle.get_meta("requires_special", false)) or bool(obstacle.get_meta("inventory_only", false)) or _obstacles.has(obstacle.get_meta("after_clear", Vector2i(-1, -1))):
								continue
							var required := str(obstacle.get_meta("required_tile", ""))
							if not required.is_empty() and int(tile.get_tile_type()) != int(Constants.TileType.get(required, -1)):
								continue
							if absi(tile.get_grid_position().x - obstacle_cell.x) + absi(tile.get_grid_position().y - obstacle_cell.y) <= 1:
								touches_obstacle = true
								break
						if touches_obstacle:
							break
					if touches_obstacle:
						break
				set_tile(first, first_tile)
				set_tile(second, second_tile)
				if touches_obstacle:
					return [first, second]
	return []


func set_required_swap(positions: Array[Vector2i]) -> void:
	_required_swap = positions.duplicate()
	_clear_tutorial_highlights()
	for position in _required_swap:
		var tile: Tile = get_tile(position)
		if tile != null:
			tile.set_tile_modulate(Color(1.35, 1.25, 0.68, 1.0))


func clear_required_swap() -> void:
	_required_swap.clear()
	_clear_tutorial_highlights()
	_required_booster_target = Vector2i(-1, -1)


func set_required_booster_target(position: Vector2i) -> void:
	_required_booster_target = position
	_clear_tutorial_highlights()
	var tile: Tile = get_tile(position)
	if tile != null:
		tile.set_tile_modulate(Color(1.35, 1.25, 0.68, 1.0))


func create_powerup_for_match(matches: Array) -> Tile:
	var powerup_config: Dictionary = _level_data.get("powerups", {})
	if not bool(powerup_config.get("enabled", false)):
		return null
	var selected_match: Match = null
	var best_size := 0
	var has_intersection := false
	var match_counts: Dictionary = {}
	for found_match in matches:
		if found_match.size() > best_size:
			best_size = found_match.size()
			selected_match = found_match
		for tile in found_match.get_tiles():
			match_counts[tile] = int(match_counts.get(tile, 0)) + 1
	for count in match_counts.values():
		if int(count) > 1:
			has_intersection = true
			break
	if selected_match == null or (best_size < 4 and not has_intersection):
		return null
	var kind := "rocket"
	var powerup_type := Constants.PowerupType.ROCKET
	var available: Array = powerup_config.get("available", [])
	if best_size >= 5 and available.has("THUNDER"):
		kind = "thunder"
		powerup_type = Constants.PowerupType.THUNDER
	elif has_intersection and available.has("BOMB"):
		kind = "bomb"
		powerup_type = Constants.PowerupType.BOMB
	elif available.has("ROCKET"):
		kind = "rocket"
		powerup_type = Constants.PowerupType.ROCKET
	else:
		return null
	var center := selected_match.get_center_tile() as Tile
	if center != null and (int(center.get_tile_type()) == Constants.TileType.ETHAN or center.has_powerup()):
		for piece in selected_match.get_tiles():
			if int(piece.get_tile_type()) != Constants.TileType.ETHAN and not piece.has_powerup():
				center = piece
				break
	if center == null:
		return null
	center.set_powerup(powerup_type)
	center.set_meta("powerup_kind", kind)
	special_created.emit(kind)
	var icon_path := "res://assets/sprites/powerups/%s_powerup_icon.jpeg" % kind
	var icon := ResourceManager.load_texture(icon_path)
	if icon != null:
		center.set_texture(icon)
	var pulse := create_tween().set_loops(2)
	pulse.tween_property(center, "scale", Vector2.ONE * 1.18, 0.12)
	pulse.tween_property(center, "scale", Vector2.ONE, 0.12)
	return center


func _is_required_swap(first: Vector2i, second: Vector2i) -> bool:
	return _required_swap.size() == 2 and ((first == _required_swap[0] and second == _required_swap[1]) or (first == _required_swap[1] and second == _required_swap[0]))


func _clear_tutorial_highlights() -> void:
	for tile in _grid.values():
		if is_instance_valid(tile):
			tile.reset_tile_modulate()


func set_booster_mode(kind: String) -> void:
	if _locked:
		return
	cancel_pointer_gesture()
	_booster_mode = kind
	if not kind.is_empty():
		SignalBus.play_sfx.emit("booster_select")


func cancel_booster_mode() -> void:
	_booster_mode = ""
	_required_booster_target = Vector2i(-1, -1)


func _load_obstacles() -> void:
	_obstacles.clear()
	var definitions: Array = _level_data.get("obstacles", {}).get("items", [])
	var prerequisite_cells := {}
	for definition in definitions:
		if definition is Dictionary and definition.has("after_clear"):
			prerequisite_cells[_read_board_cell(definition.after_clear)] = true
	for definition in definitions:
		if typeof(definition) != TYPE_DICTIONARY:
			continue
		var cell := Vector2i(int(definition.get("x", -1)), int(definition.get("y", -1)))
		var obstacle_id := str(definition.get("type", "")).to_lower()
		var obstacle_type = Constants.ObstacleType.get(obstacle_id.to_upper(), -1)
		if obstacle_type == -1 or not is_inside(cell) or _obstacle_factory == null:
			continue
		var obstacle := _obstacle_factory.create_obstacle_at(obstacle_type, cell)
		if obstacle == null:
			continue
		var obstacle_state := obstacle.get_obstacle_state()
		obstacle_state.set_health(int(definition.get("health", _obstacle_database.get_health(obstacle_type))))
		var solid := obstacle_id not in ["chain", "lock", "tape"]
		obstacle.set_meta("solid", solid)
		if solid: remove_tile(cell)
		obstacle.z_index = 5
		obstacle.position = _cell_center(cell)
		add_child(obstacle)
		if bool(definition.get("inventory_only",false)):
			obstacle.set_meta("inventory_only",true)
		if definition.has("required_tile"):
			obstacle.set_meta("required_tile", str(definition.required_tile).to_upper())
		if bool(definition.get("requires_special", false)):
			obstacle.set_meta("requires_special", true)
		if definition.has("after_clear"):
			obstacle.set_meta("after_clear", _read_board_cell(definition.after_clear))
		if bool(definition.get("requires_direct_match", false)):
			obstacle.set_meta("requires_direct_match", true)
		var rule_badge := ""
		if bool(definition.get("inventory_only", false)):
			rule_badge = "TRAY"
		elif bool(definition.get("requires_special", false)):
			rule_badge = "BLAST"
		elif definition.has("required_tile"):
			rule_badge = str(definition.required_tile).to_upper()
		if bool(definition.get("requires_direct_match", false)):
			rule_badge = "MATCH"
		if definition.has("after_clear"):
			rule_badge = "2 " + rule_badge
		elif prerequisite_cells.has(cell):
			rule_badge = "1 " + rule_badge
		obstacle.configure_board_overlay(float(_tile_size), rule_badge)
		_obstacles[cell] = obstacle


func _damage_nearby_obstacles(tiles: Array, special_hit: bool = false, inventory_hit: bool = false) -> void:
	if _obstacles.is_empty():
		return
	var hit_cells: Dictionary = {}
	for tile in tiles:
		var tile_cell: Vector2i = tile.get_grid_position()
		for cell in _obstacles.keys():
			if absi(cell.x - tile_cell.x) + absi(cell.y - tile_cell.y) <= 1:
				hit_cells[cell] = true
	var cleared := 0
	var occupied_at_start := _obstacles.duplicate()
	for cell in hit_cells:
		var obstacle: Obstacle = _obstacles.get(cell)
		if not is_instance_valid(obstacle):
			_obstacles.erase(cell)
			continue
		var prerequisite: Vector2i = obstacle.get_meta("after_clear", Vector2i(-1, -1))
		if occupied_at_start.has(prerequisite):
			obstacle_resisted.emit(cell, "Second seal", "Clear the first chain before hitting this seal.")
			continue
		if bool(obstacle.get_meta("requires_direct_match", false)) and (inventory_hit or not _resolving_player_match or _match_waves != 1):
			var target := str(obstacle.get_meta("required_tile", "clue")).to_lower()
			obstacle_resisted.emit(cell, "Match seal", "Make a %s match on or beside this seal with your swap." % target)
			continue
		if bool(obstacle.get_meta("inventory_only",false)) and not inventory_hit:
			obstacle_resisted.emit(cell, "Reinforced barrier", "Hit this barrier with an eligible tray booster.")
			continue
		if bool(obstacle.get_meta("requires_special", false)) and not special_hit:
			obstacle_resisted.emit(cell, "Blast barrier", "Hit this barrier with a special piece or a booster. You can create a special by matching pieces on the board.")
			continue
		var required_tile := str(obstacle.get_meta("required_tile", ""))
		if not required_tile.is_empty() and not tiles.any(func(tile): return int(tile.get_tile_type()) == int(Constants.TileType.get(required_tile, -1)) and tile.get_grid_position().distance_to(cell) <= 1.0):
			obstacle_resisted.emit(cell, "Locked latch", "Clear a %s on or beside the latch to open it." % required_tile.to_lower())
			continue
		if _damage_obstacle(cell, obstacle, 1):
			cleared += 1
	if cleared > 0:
		obstacles_cleared.emit(cleared)


func _damage_obstacle(cell: Vector2i, obstacle: Obstacle, amount: int) -> bool:
	obstacle.damage(amount)
	var destroyed := obstacle.is_destroyed()
	obstacle_damaged.emit(cell, obstacle.get_obstacle_state().get_health(), destroyed)
	if destroyed:
		_obstacles.erase(cell)
		var destroy := create_tween().set_parallel(true)
		destroy.tween_property(obstacle, "scale", Vector2.ZERO, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		destroy.tween_property(obstacle, "modulate:a", 0.0, 0.16)
		destroy.finished.connect(obstacle.queue_free)
	else:
		var shake := create_tween()
		shake.tween_property(obstacle, "rotation", 0.08, 0.05)
		shake.tween_property(obstacle, "rotation", -0.08, 0.05)
		shake.tween_property(obstacle, "rotation", 0.0, 0.05)
	return destroyed


func detective_landing(start: Vector2i, direction: Vector2i) -> Vector2i:
	var invalid := Vector2i(-1, -1)
	if absi(direction.x) + absi(direction.y) != 1 or _detective_crossing_used or not _level_data.get("board", {}).has("detective_start"):
		return invalid
	var detective: Tile = get_tile(start)
	if detective == null or int(detective.get_tile_type()) != Constants.TileType.DETECTIVE or is_swap_blocked(start):
		return invalid
	var barrier: Obstacle = _obstacles.get(start + direction)
	var landing := start + direction * 2
	var landing_tile: Tile = get_tile(landing)
	if barrier == null or is_swap_blocked(landing) or landing_tile == null or int(landing_tile.get_tile_type()) in [Constants.TileType.ETHAN, Constants.TileType.VICTOR]:
		return invalid
	if barrier.has_meta("required_tile") or barrier.has_meta("after_clear") or barrier.has_meta("inventory_only"):
		return invalid
	for obstacle in _obstacles.values():
		if obstacle.get_meta("after_clear", invalid) == start + direction:
			return invalid
	return landing


func _cross_with_detective(start: Vector2i, direction: Vector2i) -> bool:
	var landing := detective_landing(start, direction)
	if _locked or landing.x < 0 or _remaining_moves <= 0:
		return false
	_detective_crossing_used = true
	_locked = true
	clear_suggested_move_hint()
	var detective: Tile = get_tile(start)
	var partner: Tile = get_tile(landing)
	var barrier_cell := start + direction
	var barrier: Obstacle = _obstacles[barrier_cell]
	set_tile(start, partner, false)
	set_tile(landing, detective, false)
	detective.position = _cell_center(start)
	partner.position = _cell_center(landing)
	if _damage_obstacle(barrier_cell, barrier, barrier.get_obstacle_state().get_health()):
		obstacles_cleared.emit(1)
	_animate_swap_then_resolve(detective, partner)
	return true


func use_ethan_gift() -> bool:
	if _locked: return false
	var placement := preload("res://scripts/board/EthanPlacement.gd").choose(self)
	return placement.x >= 0 and use_booster_at("ethan", placement)


func use_booster_at(kind: String, position: Vector2i) -> bool:
	if _locked or not is_inside(position) or get_tile(position) == null:
		return false
	if _required_booster_target != Vector2i(-1, -1) and position != _required_booster_target:
		return false
	if kind == "ethan":
		var piece: Tile = get_tile(position)
		if is_swap_blocked(position) or piece.has_powerup() or int(piece.get_tile_type()) in [Constants.TileType.ETHAN, Constants.TileType.VICTOR]: return false
		for tile in get_all_tiles():
			if int(tile.get_tile_type()) == Constants.TileType.ETHAN: return false
		_locked = true
		_booster_mode = ""
		_required_booster_target = Vector2i(-1,-1)
		_match_waves = 0
		booster_used.emit(kind)
		_replace_character_at(Constants.TileType.ETHAN, position)
		character_arrived.emit("ethan")
		_resolve_gifted_ethan()
		return true
	if kind not in ["hammer", "rocket", "bomb", "thunder", "ethan"]:
		return false
	var target: Tile = get_tile(position)
	var targets := _special_targets(kind, position, int(target.get_tile_type()))
	if targets.is_empty():
		return false
	_locked = true
	_booster_mode = ""
	_required_booster_target = Vector2i(-1, -1)
	booster_used.emit(kind)
	powerup_blast.emit(kind, position)
	_match_waves = 0
	_resolve_external_clear(targets, kind, true, [], kind in ["rocket","bomb","thunder"])
	return true


func _spend_move() -> void:
	_remaining_moves = maxi(0, _remaining_moves - 1)
	moves_changed.emit(_remaining_moves)
	SignalBus.moves_changed.emit(_remaining_moves)
	SignalBus.move_used.emit(_remaining_moves)


func _resolve_special_powerup(powerup_tile: Tile, partner: Tile) -> void:
	var kind := str(powerup_tile.get_meta("powerup_kind", "rocket"))
	special_activated.emit(kind)
	var target_type := int(partner.get_tile_type())
	var origin := powerup_tile.get_grid_position()
	var partner_kind := str(partner.get_meta("powerup_kind", "")) if partner.has_powerup() else ""
	var is_rocket_combo := kind == "rocket" and partner_kind == "rocket"
	if not is_rocket_combo:
		powerup_blast.emit(kind, origin)
	var targets := _special_targets(kind, origin, target_type)
	if partner.has_powerup():
		var other_kind := partner_kind
		if not is_rocket_combo:
			powerup_blast.emit(other_kind, partner.get_grid_position())
		special_activated.emit(other_kind)
		if kind == "thunder" and other_kind == "thunder":
			targets = get_all_tiles()
		elif kind == "thunder" or other_kind == "thunder":
			var blast_kind := other_kind if kind == "thunder" else kind
			var color_type := int(partner.get_tile_type()) if kind == "thunder" else int(powerup_tile.get_tile_type())
			targets = []
			for tile in get_all_tiles():
				if int(tile.get_tile_type()) == color_type:
					targets.append_array(_special_targets(blast_kind, tile.get_grid_position(), color_type))
		elif kind == "bomb" and other_kind == "bomb":
			targets = _special_targets("large_bomb", origin, target_type)
		elif kind == "bomb" or other_kind == "bomb":
			targets = _special_targets("wide_rocket", origin, target_type)
		else:
			targets.append_array(_special_targets(other_kind, partner.get_grid_position(), target_type))
		partner.clear_powerup()
		partner.remove_meta("powerup_kind")
	targets.append(powerup_tile)
	targets.append(partner)
	powerup_tile.clear_powerup()
	powerup_tile.remove_meta("powerup_kind")
	var combo_origins: Array = [origin, partner.get_grid_position()] if is_rocket_combo else []
	# Snapshot natural matches BEFORE the blast removes tiles and gravity breaks them.
	var matches := _match_finder.find_all_matches(self)
	if not matches.is_empty(): _match_waves += 1
	tag_wildcard_matches(matches)
	for found in matches:
		targets.append_array(found.get_tiles())
	var preserved := create_powerup_for_match(matches)
	await _resolve_external_clear(targets, "rocket_combo" if is_rocket_combo else kind, false, combo_origins, false, preserved)


func _special_targets(kind: String, origin: Vector2i, target_type: int) -> Array:
	var targets: Array = []
	for tile in get_all_tiles():
		var cell: Vector2i = tile.get_grid_position()
		var delta := cell - origin
		var hit := false
		match kind:
			"thunder": hit = int(tile.get_tile_type()) == target_type
			"bomb": hit = absi(delta.x) <= 1 and absi(delta.y) <= 1
			"hammer": hit = delta == Vector2i.ZERO
			"large_bomb": hit = absi(delta.x) <= 2 and absi(delta.y) <= 2
			"wide_rocket": hit = absi(delta.x) <= 1 or absi(delta.y) <= 1
			"rocket": hit = delta.x == 0 or delta.y == 0
		if hit:
			targets.append(tile)
	return targets


func suggest_tray_booster(inventory: Dictionary, objective_type: int, target_obstacles: bool, finish_requirements := Vector2i.ZERO, finish_route := false) -> Dictionary:
	var best := {}
	var best_score := 0
	var partial_best := {}
	var partial_score := 0
	var gate_candidate := {}
	var gate_score := 0
	for kind in ["rocket", "bomb", "thunder"]:
		if int(inventory.get(kind, 0)) <= 0:
			continue
		for tile in get_all_tiles():
			var origin: Vector2i = tile.get_grid_position()
			var targets := _special_targets(kind, origin, int(tile.get_tile_type()))
			var score := 0
			var blockers := {}
			var cleared := {}
			var tray_seals := {}
			var route_blockers := {}
			for hit in targets:
				if int(hit.get_tile_type()) == objective_type:
					score += 1
				if target_obstacles:
					for offset in [Vector2i.ZERO, Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
						var cell: Vector2i = hit.get_grid_position() + offset
						var obstacle: Obstacle = _obstacles.get(cell)
						if obstacle != null:
							if _obstacles.has(obstacle.get_meta("after_clear", Vector2i(-1, -1))):
								continue
							if bool(obstacle.get_meta("requires_direct_match", false)):
								continue
							var required := str(obstacle.get_meta("required_tile", ""))
							if required.is_empty() or int(hit.get_tile_type()) == int(Constants.TileType.get(required, -1)):
								blockers[cell] = true
								if _level_data.get("board", {}).get("route_cells", []).any(func(entry): return _read_board_cell(entry) == cell):
									route_blockers[cell] = true
								if bool(obstacle.get_meta("inventory_only", false)):
									tray_seals[cell] = true
								if obstacle.get_obstacle_state().get_health() == 1:
									cleared[cell] = true
			if not tray_seals.is_empty():
				var candidate_score := tray_seals.size() * 100 + blockers.size()
				if candidate_score > gate_score:
					gate_score = candidate_score
					gate_candidate = {"kind": kind, "cell": origin, "gate_only": true}
			var route_hits := route_blockers.size()
			var route_opened: bool = not finish_route or not _level_data.get("board", {}).get("route_cells", []).any(func(entry):
				var cell := _read_board_cell(entry)
				return not is_playable_cell(cell) or (_obstacles.has(cell) and not cleared.has(cell)))
			var completes_case: bool = score >= finish_requirements.x and cleared.size() >= finish_requirements.y and route_opened
			var candidate := {
				"kind": kind, "cell": origin, "objective_hits": score,
				"blockers_hit": blockers.size(), "blockers_cleared": cleared.size(),
				"route_hits": route_hits, "partial": not completes_case
			}
			if completes_case:
				var completion_score := score + blockers.size() * 3 + route_hits * 2
				if completion_score > best_score:
					best_score = completion_score
					best = candidate
			elif score > 0 or blockers.size() > 0 or route_hits > 0:
				# Offer a tool that makes visible progress even when one activation
				# cannot finish every remaining goal. The result screen names its impact.
				var progress_score := mini(score, finish_requirements.x) * 2
				progress_score += mini(blockers.size(), finish_requirements.y) * 3
				progress_score += route_hits * 5
				if progress_score > partial_score:
					partial_score = progress_score
					partial_best = candidate
	return best if not best.is_empty() else (gate_candidate if not gate_candidate.is_empty() else partial_best)


func expand_special_targets(tiles: Array, excluded: Tile = null) -> Array:
	_special_hit_wave = false
	var expanded: Array = []
	for tile in tiles:
		if is_instance_valid(tile) and not expanded.has(tile):
			expanded.append(tile)
	var index := 0
	while index < expanded.size():
		var tile: Tile = expanded[index]
		index += 1
		if tile == excluded or not tile.has_powerup():
			continue
		var kind := str(tile.get_meta("powerup_kind", "rocket"))
		if kind in ["rocket", "bomb", "thunder"]: _special_hit_wave = true
		tile.clear_powerup()
		tile.remove_meta("powerup_kind")
		special_activated.emit(kind)
		powerup_blast.emit(kind, tile.get_grid_position())
		for target in _special_targets(kind, tile.get_grid_position(), int(tile.get_tile_type())):
			if not expanded.has(target):
				expanded.append(target)
	return expanded


func play_celebration_shake(intensity: float = 1.0) -> void:
	_stop_celebration_shake()
	_shake_origin = position
	SignalBus.play_sfx.emit("board_rumble")
	var strength := 20.0 * clampf(intensity, 0.5, 2.0)
	_shake_tween = create_tween()
	for delta in [Vector2(1, 0.35), Vector2(-0.72, -0.32), Vector2(0.42, 0.22), Vector2(-0.18, -0.1)]:
		_shake_tween.tween_property(self, "position", _shake_origin + delta * strength, 0.04)
	_shake_tween.tween_property(self, "position", _shake_origin, 0.08)
	_shake_tween.finished.connect(_stop_celebration_shake)


func _stop_celebration_shake() -> void:
	if _shake_tween == null:
		return
	_shake_tween.kill()
	_shake_tween = null
	position = _shake_origin


func set_layout_y(layout_y: float) -> void:
	_stop_celebration_shake()
	position.y = layout_y


func _resolve_external_clear(tiles: Array, effect: String, finish_turn: bool = true, combo_origins: Array = [], inventory_hit: bool = false, preserved: Tile = null) -> void:
	var unique_tiles := expand_special_targets(tiles, preserved)
	if unique_tiles.is_empty():
		if finish_turn:
			_locked = false
			turn_resolved.emit()
		return
	if not combo_origins.is_empty():
		var combo_cells: Array = []
		for tile in unique_tiles:
			combo_cells.append(tile.get_grid_position())
		rocket_combo.emit(combo_origins, combo_cells)
		await get_tree().create_timer(0.49 + combo_cells.size() * 0.022).timeout
	var special_effect := effect in ["rocket", "bomb", "thunder", "rocket_combo", "large_bomb", "wide_rocket"]
	notify_match_tiles(unique_tiles, inventory_hit, special_effect)
	if preserved != null:
		preserved.set_meta("collection_counted", true)
		unique_tiles.erase(preserved)
	var burst := create_tween().set_parallel(true)
	for tile in unique_tiles:
		burst.tween_property(tile, "scale", Vector2.ONE * 1.22, 0.08)
	await burst.finished
	await animate_match_tiles(unique_tiles, combo_origins.is_empty())
	for tile in unique_tiles:
		remove_tile(tile.get_grid_position())
	var movements: Array = _gravity_solver.apply_gravity(self)
	await animate_falling_tiles(movements)
	var refill_movements: Array = _refill_system.refill(self, true)
	await animate_falling_tiles(refill_movements)
	await _cascade_processor.process_animated(self)
	if finish_turn:
		await _finish_character_turn()
		if _board_shuffler != null and _board_shuffler.needs_shuffle(self):
			_board_shuffler.shuffle(self)
		_locked = false
		turn_resolved.emit()


func animate_match_tiles(tiles: Array, emit_bursts: bool = true) -> void:
	if tiles.is_empty(): return
	for index in tiles.size():
		var tile: Tile = tiles[index]
		if is_instance_valid(tile):
			if index > 0:
				await get_tree().create_timer(0.012).timeout
			if emit_bursts:
				tile_burst.emit(tile.get_grid_position())
			var tween := create_tween().set_parallel(true)
			tween.tween_property(tile, "scale", Vector2(1.42,1.42),0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tween.tween_property(tile, "rotation", 0.18 if randi() % 2 == 0 else -0.18,0.09).set_trans(Tween.TRANS_BACK)
			tween.tween_property(tile, "modulate", Color(1.8,1.55,0.78,1.0),0.06)
			var vanish := create_tween().set_parallel(true)
			vanish.tween_property(tile,"scale",Vector2.ZERO,0.16).set_delay(0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
			vanish.tween_property(tile, "modulate:a", 0.0,0.13).set_delay(0.08)
			vanish.tween_property(tile, "rotation", 0.0,0.13).set_delay(0.08)
	var wait := create_tween()
	wait.tween_interval(0.34 + minf(tiles.size() * 0.012, 0.16))
	await wait.finished


func animate_falling_tiles(movements: Array) -> void:
	if movements.is_empty():
		return
	SignalBus.play_sfx.emit("tile_fall")
	var tween := create_tween().set_parallel(true)
	for movement in movements:
		var tile: Tile = movement["tile"]
		if is_instance_valid(tile):
			tile.position = movement["from"]
			if bool(movement.get("new", false)):
				tile.scale = Vector2.ONE * 0.78
				tween.tween_property(tile, "scale", Vector2.ONE, 0.36).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			var path: Array = movement.get("path", [movement["from"], movement["to"]])
			var duration := clampf(float(path.size() - 1) * 0.055, 0.12, 0.42)
			tween.tween_method(_follow_fall_path.bind(tile, path), 0.0, 1.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tween.finished
	SignalBus.play_sfx.emit("tile_drop")


func _follow_fall_path(progress: float, tile: Tile, path: Array) -> void:
	if not is_instance_valid(tile) or path.size() < 2: return
	var step := progress * (path.size() - 1)
	var index := mini(int(step), path.size() - 2)
	tile.position = Vector2(path[index]).lerp(Vector2(path[index + 1]), clampf(step - index, 0.0, 1.0))


func get_all_tiles() -> Array:
	return _grid.values()


func repair_dead_board(refresh_seed := false) -> bool:
	var definition := _level_data.duplicate(true)
	if refresh_seed:
		var metadata: Dictionary = definition.get("metadata", {}).duplicate(true)
		metadata["seed"] = int(metadata.get("seed", 0)) + (int(definition.moves.total) - _remaining_moves) * 104729 + 333
		definition["metadata"] = metadata
	var replacement := _board_generator.generate(definition)
	if replacement.is_empty():
		return false
	cancel_pointer_gesture()
	for tile in _grid.values():
		if is_instance_valid(tile):
			tile.queue_free()
	_grid = replacement
	for cell in _grid:
		_attach_tile(_grid[cell], cell)
	return true


func tag_wildcard_matches(matches: Array) -> void:
	var objectives: Array = _level_data.get("objectives", [])
	var goal := int(Constants.TileType.get(str(objectives[0].get("target", "")), -1)) if not objectives.is_empty() else -1
	for found in matches:
		var matched_kind := -1
		for piece in found.get_tiles():
			if int(piece.get_tile_type()) != Constants.TileType.ETHAN:
				matched_kind = int(piece.get_tile_type())
				break
		for piece in found.get_tiles():
			if int(piece.get_tile_type()) == Constants.TileType.ETHAN and (not piece.has_meta("wildcard_type") or int(piece.get_meta("wildcard_type", -1)) != goal):
				piece.set_meta("wildcard_type", matched_kind)


func _finish_character_turn(player_swap := false) -> void:
	var rules: Dictionary = ConfigLoader.load_config(Constants.ConfigPaths.ECONOMY).get("board_characters", {})
	if int(_level_data.get("level_id", 1)) < int(rules.get("first_level", 24)):
		return
	# Count the initial match plus its automatic cascade waves, once per swap.
	if player_swap and _match_waves >= int(rules.get("ethan_cascade_waves", 8)):
		ethan_earned.emit("EIGHT-WAVE CASCADE")
	_match_waves = 0
	if _victor_threat_pending and player_swap:
		_victor_threat_pending = false
		var victor_present := get_all_tiles().any(func(tile): return int(tile.get_tile_type()) == Constants.TileType.VICTOR)
		var lost := mini(2, _remaining_moves) if victor_present else 0
		for move in lost:
			_spend_move()
		victor_sabotage_resolved.emit(lost)
	var total := int(_level_data.get("moves", {}).get("total", 0))
	if not _victor_arrived and _remaining_moves > 0 and total > 0 and total - _remaining_moves >= ceili(total * float(rules.get("victor_move_fraction", 0.75))):
		if _place_character(Constants.TileType.VICTOR):
			_victor_arrived = true
			_victor_threat_pending = uses_victor_sabotage()
			character_arrived.emit("victor")


func uses_victor_sabotage() -> bool:
	return bool(_level_data.get("settings", {}).get("victor_sabotage", false))


func _resolve_gifted_ethan() -> void:
	await _cascade_processor.process_animated(self)
	await _finish_character_turn()
	if _board_shuffler != null and _board_shuffler.needs_shuffle(self): _board_shuffler.shuffle(self)
	_locked = false
	turn_resolved.emit()


func _replace_character_at(kind: int, cell: Vector2i) -> void:
	remove_tile(cell)
	set_tile(cell, _tile_factory.create_tile_at(kind, cell), false)


func _place_character(kind: int) -> bool:
	for tile in get_all_tiles():
		if int(tile.get_tile_type()) == kind: return false
	var candidates: Array[Vector2i] = []
	for cell in _grid:
		var tile: Tile = get_tile(cell)
		if tile != null and not is_swap_blocked(cell) and not tile.has_powerup() and int(tile.get_tile_type()) not in [Constants.TileType.ETHAN, Constants.TileType.VICTOR]:
			if kind == Constants.TileType.VICTOR:
				var reachable := false
				for neighbor in get_neighbors(cell):
					if not is_swap_blocked(neighbor.get_grid_position()): reachable = true
				if not reachable: continue
			candidates.append(cell)
	if candidates.is_empty(): return false
	if kind == Constants.TileType.ETHAN:
		var placement := preload("res://scripts/board/EthanPlacement.gd").choose(self)
		if placement.x < 0: return false
		_replace_character_at(kind, placement)
		return true
	var cell: Vector2i = candidates[RandomGenerator.random_int(0, candidates.size() - 1)]
	_replace_character_at(kind, cell)
	return true


func get_row(index: int) -> Array:
	var row: Array = []
	for x in range(get_width()):
		row.append(get_tile(Vector2i(x, index)))
	return row


func get_column(index: int) -> Array:
	var column: Array = []
	for y in range(get_height()):
		column.append(get_tile(Vector2i(index, y)))
	return column


func get_neighbors(position: Vector2i) -> Array:
	var neighbors: Array = []
	for offset in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
		var neighbor = get_tile(position + offset)
		if neighbor != null:
			neighbors.append(neighbor)
	return neighbors


func get_match_finder() -> MatchFinder:
	return _match_finder


func lock() -> void:
	_locked = true


func unlock() -> void:
	_locked = false


func is_locked() -> bool:
	return _locked


func is_stable() -> bool:
	return _match_finder == null or not _match_finder.has_matches(self)


func update() -> void:
	if not _locked and _cascade_processor != null:
		_cascade_processor.process(self)
	if _board_shuffler != null and _board_shuffler.needs_shuffle(self):
		_board_shuffler.shuffle(self)


func _set_tile_visual_position(tile: Tile, grid_position: Vector2i) -> void:
	if tile == null:
		return
	tile.position = Vector2(
			grid_position.x * _tile_size + _tile_size * 0.5,
			grid_position.y * _tile_size + _tile_size * 0.5
	)
	tile.set_visual_size(float(_tile_size - 4))


func _attach_tile(tile: Tile, grid_position: Vector2i) -> void:
	if tile.get_parent() == null:
		add_child(tile)
	tile.set_hitbox_size(_tile_size)
	_set_tile_visual_position(tile, grid_position)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_last_screen_touch_msec = Time.get_ticks_msec()
		if event.pressed:
			if _active_touch_index != -1:
				return
			if _locked:
				_locked_touch_index = event.index
				_locked_touch_start = event.position
				_locked_touch_started_msec = Time.get_ticks_msec()
				return
			player_interacted.emit()
			_active_touch_index = event.index
			_begin_pointer_gesture(event.position)
		elif event.index == _locked_touch_index:
			var queued_start := _locked_touch_start
			var queued_age := Time.get_ticks_msec() - _locked_touch_started_msec
			_locked_touch_index = -1
			_locked_touch_started_msec = -1
			if not event.canceled and not _locked and queued_age <= 900:
				player_interacted.emit()
				_begin_pointer_gesture(queued_start)
				_finish_pointer_gesture(event.position)
			return
		elif event.index == _active_touch_index:
			_active_touch_index = -1
			if event.canceled:
				cancel_pointer_gesture()
			elif not _locked:
				_finish_pointer_gesture(event.position)
			else:
				cancel_pointer_gesture()
		return
	if _locked:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			cancel_pointer_gesture()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		# Android may deliver its emulated mouse release just after touch-up,
		# when _active_touch_index has already been cleared. Suppress that tail too.
		var recent_touch := Time.get_ticks_msec() - _last_screen_touch_msec < 500
		if event.device == InputEvent.DEVICE_ID_EMULATION or _active_touch_index != -1 or recent_touch:
			return
		if event.pressed:
			player_interacted.emit()
			_begin_pointer_gesture(event.position)
		else:
			_finish_pointer_gesture(event.position)


func cancel_pointer_gesture() -> void:
	_active_touch_index = -1
	_locked_touch_index = -1
	_locked_touch_started_msec = -1
	_drag_start = null
	if is_instance_valid(_tap_selection):
		_tap_selection.reset_tile_modulate()
	_tap_selection = null


func _begin_pointer_gesture(screen_position: Vector2) -> void:
	clear_suggested_move_hint()
	_drag_start = _tile_at_screen_position(screen_position)
	_press_screen_position = screen_position
	if _drag_start == null:
		return
	if not _booster_mode.is_empty():
		return
	if _tap_selection != null and _tap_selection != _drag_start:
		var first_position := _tap_selection.get_grid_position()
		var second_position := _drag_start.get_grid_position()
		var delta := second_position - first_position
		if (absi(delta.x) == 2 and delta.y == 0 or absi(delta.y) == 2 and delta.x == 0) and _cross_with_detective(first_position, delta / 2):
			_tap_selection.reset_tile_modulate()
			_tap_selection = null
			_drag_start = null
			return
		if absi(first_position.x - second_position.x) + absi(first_position.y - second_position.y) == 1:
			swap_tiles(first_position, second_position)
			_tap_selection.reset_tile_modulate()
			_tap_selection = null
			_drag_start = null
			return
	if _tap_selection != null and is_instance_valid(_tap_selection):
		_tap_selection.reset_tile_modulate()
	_tap_selection = _drag_start
	_tap_selection.set_tile_modulate(Color(1.18, 1.18, 0.85, 1.0))
	var start := _tap_selection.get_grid_position()
	for direction in [Vector2i.DOWN, Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT]:
		var landing := detective_landing(start, direction)
		if landing.x >= 0:
			show_suggested_move_hint([start, landing])
			break


func _tile_at_screen_position(screen_position: Vector2) -> Tile:
	var local_position: Vector2 = get_global_transform_with_canvas().affine_inverse() * screen_position
	var grid_position := Vector2i(
		int(floor(local_position.x / _tile_size)),
		int(floor(local_position.y / _tile_size))
	)
	return get_tile(grid_position)


func _finish_swipe(target: Tile, drag_delta: Vector2) -> void:
	var start := _drag_start
	_drag_start = null
	if not is_instance_valid(start): return
	# A swipe selects a direction, not an arbitrary distant destination.
	if drag_delta.length() >= 18.0:
		var offset: Vector2i
		if absf(drag_delta.x) > absf(drag_delta.y):
			offset = Vector2i.RIGHT if drag_delta.x > 0 else Vector2i.LEFT
		else:
			offset = Vector2i.DOWN if drag_delta.y > 0 else Vector2i.UP
		if _cross_with_detective(start.get_grid_position(), offset):
			start.reset_tile_modulate()
			return
		target = get_tile(start.get_grid_position() + offset)
	if target != null and start != target:
		start.reset_tile_modulate()
		if is_instance_valid(_tap_selection): _tap_selection.reset_tile_modulate()
		_tap_selection = null
		swap_tiles(start.get_grid_position(), target.get_grid_position())


func _reject_move(reason: String) -> void:
	_last_rejection_reason = reason
	move_rejected.emit()


func get_move_rejection_reason() -> String:
	return _last_rejection_reason


func _finish_pointer_gesture(screen_position: Vector2) -> void:
	var release_tile := _tile_at_screen_position(screen_position)
	if not _booster_mode.is_empty():
		# Releasing the HUD button that selected the booster is not a board target.
		# Keep targeting active until a gesture actually starts and ends on the grid.
		if _drag_start == null or release_tile == null:
			_drag_start = null
			_tap_selection = null
			return
		var selected_kind := _booster_mode
		if release_tile != null and _required_booster_target != Vector2i(-1, -1) and release_tile.get_grid_position() != _required_booster_target:
			_reject_move("booster_target")
			_drag_start = null
			_tap_selection = null
			return
		tray_booster_requested.emit(selected_kind, release_tile.get_grid_position())
		_drag_start = null
		_tap_selection = null
		return
	if _drag_start != null and release_tile == _drag_start:
		var delta := screen_position - _press_screen_position
		if delta.length() >= 18.0:
			var direction: Vector2i
			if absf(delta.x) > absf(delta.y):
				direction = Vector2i.RIGHT if delta.x > 0 else Vector2i.LEFT
			else:
				direction = Vector2i.DOWN if delta.y > 0 else Vector2i.UP
			release_tile = get_tile(_drag_start.get_grid_position() + direction)
	_finish_swipe(release_tile, screen_position - _press_screen_position)


func add_reward_moves(amount: int) -> void:
	_remaining_moves += maxi(0, amount)
	moves_changed.emit(_remaining_moves)
	SignalBus.moves_changed.emit(_remaining_moves)
