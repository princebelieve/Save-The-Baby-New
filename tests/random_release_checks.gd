extends Node

const SAMPLE_SEED := 20261104
var failures: Array[String] = []
var runs: Array[Dictionary] = []
var _selection := RandomNumberGenerator.new()
var _output := "res://.test-data/random-release-report.json"
var _focused := false
var _baseline := false
var _probe_continue := false
var _probe_extra_moves := false
var _probe_all_recovery := false
var _requested_policy := ""
var _inventory_start := false
var _return_assist := false
var _candidate := false
var _target_scale := 1.0
var _reinforce_blockers := false
var _blocker_health := 0
var _seed_offset := 0


func _ready() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/.test-data/"):
		get_tree().quit(1)
		return
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)


func _run() -> void:
	Engine.time_scale = 50.0
	_selection.seed = SAMPLE_SEED
	var sample: Array[int] = [51, 435, 1050]
	# Six random levels per difficulty, plus the first/last additions and IDE case.
	for difficulty in ["EASY", "MEDIUM", "HARD"]:
		var pool: Array[int] = []
		for level_id in range(51, 1051):
			var data := JsonLoader.load_file("res://levels/level%03d.json" % level_id)
			if str(data.difficulty) == difficulty and not sample.has(level_id):
				pool.append(level_id)
		for _index in 6:
			var chosen := _selection.randi_range(0, pool.size() - 1)
			sample.append(pool[chosen])
			pool.remove_at(chosen)
	sample.sort()
	for argument in OS.get_cmdline_user_args():
		if argument == "--inventory-start":
			_inventory_start = true
		if argument == "--return-assist":
			_return_assist = true
		if argument == "--baseline":
			_baseline = true
		if argument == "--probe-continue":
			_probe_continue = true
		if argument == "--probe-extra-moves":
			_probe_extra_moves = true
		if argument == "--probe-all-recovery":
			_probe_all_recovery = true
		if argument.begins_with("--policy="):
			_requested_policy = argument.trim_prefix("--policy=")
		if argument.begins_with("--levels="):
			sample.clear()
			for entry in argument.trim_prefix("--levels=").split(","):
				sample.append(int(entry))
			_focused = true
		if argument.begins_with("--output="):
			_output = argument.trim_prefix("--output=")
		if argument.begins_with("--seed-offset="):
			_seed_offset = int(argument.trim_prefix("--seed-offset="))
		if argument.begins_with("--target-scale="):
			_target_scale = maxf(1.0, float(argument.trim_prefix("--target-scale=")))
		if argument.begins_with("--blocker-health="):
			_blocker_health = maxi(1, int(argument.trim_prefix("--blocker-health=")))
		if argument == "--reinforce-blockers":
			_reinforce_blockers = true
	if _probe_all_recovery:
		_probe_continue = true
	print("RANDOM_RELEASE_SAMPLE: ", sample)
	var policies: Array[String] = ["evidence_first", "blockers_first", "varied_legal"]
	if _requested_policy in policies:
		policies = [_requested_policy]
	for level_id in sample:
		for policy in policies:
			await _play_level(level_id, policy)
		var won := false
		for run in runs:
			if int(run.level) == level_id and bool(run.won):
				won = true
		var win_caption := "at least one win using a tray booster" if _inventory_start else "at least one free win"
		var loss_caption := "no win under the three tested policies" if policies.size() > 1 else "no win under the tested policy (%s)" % policies[0]
		print("LEVEL_SAMPLE %d: %s" % [level_id, win_caption if won else loss_caption])
	var wins := 0
	var by_difficulty: Dictionary = {}
	for run in runs:
		if bool(run.won):
			wins += 1
		var group: Dictionary = by_difficulty.get(str(run.difficulty), {"runs": 0, "wins": 0})
		group.runs += 1
		group.wins += 1 if bool(run.won) else 0
		by_difficulty[str(run.difficulty)] = group
	var report := {
		"complete":true, "baseline":_baseline, "continuation_probe":_probe_continue,
		"all_recovery_probe":_probe_all_recovery,
		"sample_seed": SAMPLE_SEED, "sample_levels": sample, "runs": runs,
		"technical_failures": failures, "wins": wins, "attempts": runs.size(),
		"by_difficulty": by_difficulty, "time_scale": 50.0,
		"method": "Actual Board swaps, match collection, obstacle damage, refill, cascades and move budgets. Three deterministic policies per case. The all-recovery probe applies one suggested booster if available (it may make partial progress), then simulates up to two separate five-move continuations representing the rewarded and coin options. Bot outcomes are diagnostic only, not human pass-rate or revenue estimates."
	}
	var file := FileAccess.open(_output, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  ") + "\n")
	file.close()
	print("RANDOM_RELEASE_CHECKS: %d technical failures; %d / %d wins" % [failures.size(), wins, runs.size()])
	get_tree().quit(0 if failures.is_empty() else 1)


func _play_level(level_id: int, policy: String) -> void:
	_candidate = "--candidate" in OS.get_cmdline_user_args()
	RandomGenerator.initialize(SAMPLE_SEED + level_id)
	var path := "res://.test-data/balance-baseline-levels/level%03d.json" % level_id if _baseline else "res://levels/level%03d.json" % level_id
	var data := JsonLoader.load_file(path)
	if _seed_offset != 0:
		data = data.duplicate(true)
		data.metadata["seed"] = int(data.metadata.get("seed", SAMPLE_SEED + level_id)) + _seed_offset
	if _candidate:
		data = data.duplicate(true)
		data.moves.total = maxi(1, roundi(float(data.moves.total) * 0.9))
	if _target_scale > 1.0 or _reinforce_blockers or _blocker_health > 0:
		data = data.duplicate(true)
		var primary_type := str(data.objectives[0].get("type", "")) if not data.objectives.is_empty() else ""
		if _target_scale > 1.0 and primary_type == "COLLECT_ITEMS":
			data.objectives[0].amount = maxi(1, roundi(float(data.objectives[0].amount) * _target_scale))
		if _reinforce_blockers or _blocker_health > 0:
			for obstacle in data.get("obstacles", {}).get("items", []):
				if obstacle.get("inventory_only", false) or obstacle.get("requires_direct_match", false) or obstacle.get("requires_special", false):
					continue
				if _blocker_health > 0:
					obstacle.health = maxi(int(obstacle.get("health", 1)), _blocker_health)
				else:
					obstacle.health = int(obstacle.get("health", 1)) + 1
	if _return_assist:
		var recovery = preload("res://scripts/game/LevelRecovery.gd")
		var progress := ConfigFile.new()
		var now := 1800000000
		for _failure in 3:
			recovery.record_result(progress,level_id,false,now-21601)
		recovery.begin_session(progress,now)
		data = recovery.preview(progress,data,now)
	var board := Board.new()
	add_child(board)
	if not board.initialize(data):
		check(false, "Level %d failed initialization" % level_id)
		board.queue_free()
		return
	var collected := [0]
	var resolved := [0]
	var clears := [0]
	var sabotage_moves := [0]
	var target := int(Constants.TileType.get(str(data.objectives[0].target), -1))
	var goal := int(data.objectives[0].amount)
	var destroy_goal := str(data.objectives[0].type) == "DESTROY_OBSTACLES"
	var required_blockers := 0 if destroy_goal else int(data.obstacles.get("required_clears", data.obstacles.items.size()))
	board.match_collected.connect(func(types: Array):
		for type in types:
			if int(type) == target:
				collected[0] += 1)
	board.turn_resolved.connect(func(): resolved[0] += 1)
	board.obstacles_cleared.connect(func(amount: int): clears[0] += amount)
	board.victor_sabotage_resolved.connect(func(amount: int): sabotage_moves[0] += amount)
	var turns := 0
	var rejection := false
	var maximum_turn_ms := 0
	var turn_trace: Array[Dictionary] = []
	var move_rng := RandomNumberGenerator.new()
	move_rng.seed = SAMPLE_SEED + level_id * 97
	var boosters_used := 0
	if _inventory_start:
		for obstacle in data.obstacles.items:
			if bool(obstacle.get("inventory_only",false)):
				var position := Vector2i(int(obstacle.x),int(obstacle.y))
				check(board.use_booster_at("rocket",position),"Tray booster starts the challenge: %d" % level_id)
				var deadline := Time.get_ticks_msec()+15000
				while board.is_locked() and Time.get_ticks_msec() < deadline:
					await get_tree().process_frame
				check(not board.is_locked(),"Tray booster resolves before ordinary play")
				turns += 1
				boosters_used += 1
				break
	while board.get_remaining_moves() > 0:
		var move := _choose_move(board, target, policy, move_rng, _focused and collected[0] >= goal)
		if move.size() != 2:
			check(false, "No legal move during level %d (%s), turn %d" % [level_id, policy, turns])
			break
		var previous_moves := board.get_remaining_moves()
		var previous_sabotage: int = sabotage_moves[0]
		var started := Time.get_ticks_msec()
		if not _play_move(board, move):
			rejection = true
			check(false, "Legal move rejected in level %d (%s)" % [level_id, policy])
			break
		while board.is_locked() and Time.get_ticks_msec() - started < 10000:
			await get_tree().process_frame
		maximum_turn_ms = maxi(maximum_turn_ms, Time.get_ticks_msec() - started)
		if board.is_locked():
			check(false, "Turn froze in level %d (%s)" % [level_id, policy])
			break
		turns += 1
		var turn_sabotage: int = sabotage_moves[0] - previous_sabotage
		check(board.get_remaining_moves() == previous_moves - 1 - turn_sabotage, "Turn spends one move plus any announced sabotage: %d" % level_id)
		turn_trace.append({"from": str(move[0]), "to": str(move[1]), "moves_left": board.get_remaining_moves(), "collected": collected[0], "blockers_left": board._obstacles.size(), "victor_moves_lost": turn_sabotage})
		check(resolved[0] == turns, "Exactly one completion signal per turn: %d" % level_id)
		check(board.is_stable(), "Cascades settle: %d" % level_id)
		check(not board._refill_system.needs_refill(board), "Every open supply inlet refills: %d" % level_id)
		if (clears[0] >= goal if destroy_goal else collected[0] >= goal) and clears[0] >= required_blockers and board.route_barriers_remaining() == 0:
			break
	var won: bool = (clears[0] >= goal if destroy_goal else collected[0] >= goal) and clears[0] >= required_blockers and board.route_barriers_remaining() == 0
	var initial_collected: int = collected[0]
	var initial_blockers: int = board._obstacles.size()
	var initial_sabotage: int = sabotage_moves[0]
	var loss_reasons: Array[String] = []
	var booster_rescue := {}
	var booster_rescued := false
	var recovery_objectives_complete := false
	if not won:
		for cell in board._obstacles:
			var obstacle: Obstacle = board._obstacles[cell]
			var rule := "ordinary damage"
			if board._obstacles.has(obstacle.get_meta("after_clear", Vector2i(-1, -1))):
				rule = "clear the prerequisite first"
			elif obstacle.has_meta("inventory_only"):
				rule = "tray booster"
			elif obstacle.has_meta("requires_direct_match"):
				rule = "direct %s match" % obstacle.get_meta("required_tile", "clue")
			elif obstacle.has_meta("requires_special"):
				rule = "special blast"
			elif obstacle.has_meta("required_tile"):
				rule = "clear a nearby %s" % obstacle.get_meta("required_tile")
			loss_reasons.append("%s: %s (%d hits left)" % [cell, rule, obstacle.get_obstacle_state().get_health()])
		var needed := Vector2i(maxi(0, goal - collected[0]), maxi(0, required_blockers - clears[0]))
		if destroy_goal:
			needed = Vector2i(0, maxi(0, goal - clears[0]))
		var route_closed := board.route_barriers_remaining() > 0
		var available_recovery := {}
		for kind in data.settings.get("available_boosters", []):
			available_recovery[kind] = 1
		if bool(data.settings.get("allow_boosters", true)):
			booster_rescue = board.suggest_tray_booster(available_recovery, target if not destroy_goal else -1, needed.y > 0 or route_closed, needed, route_closed)
		if _probe_continue and not _probe_extra_moves and not booster_rescue.is_empty() and board.use_booster_at(booster_rescue.kind, booster_rescue.cell):
			var booster_deadline := Time.get_ticks_msec() + 10000
			while board.is_locked() and Time.get_ticks_msec() < booster_deadline:
				await get_tree().process_frame
			check(not board.is_locked(), "Loss-screen booster settles")
			var campaign_goal_complete: bool = (clears[0] >= goal if destroy_goal else collected[0] >= goal) and clears[0] >= required_blockers and board.route_barriers_remaining() == 0
			recovery_objectives_complete = campaign_goal_complete
			if bool(booster_rescue.get("gate_only", false)):
				booster_rescued = not board._obstacles.values().any(func(obstacle): return bool(obstacle.get_meta("inventory_only", false)))
				check(booster_rescued, "A booster offered for a tray-only gate opens that gate")
			else:
				booster_rescued = campaign_goal_complete
				if bool(booster_rescue.get("partial", false)):
					check(int(booster_rescue.get("blockers_hit", 0)) > 0 or int(booster_rescue.get("objective_hits", 0)) > 0, "A partial recovery booster makes visible objective progress")
				else:
					check(booster_rescued, "A booster offered as sufficient actually finishes the board")
	var continued_win := false
	var five_move_continues_used := 0
	var can_probe_moves := (not recovery_objectives_complete) and (_probe_all_recovery or (_probe_continue and (_probe_extra_moves or booster_rescue.is_empty())))
	if not won and can_probe_moves:
		var continue_count := 2 if _probe_all_recovery else 1
		for _continue_index in continue_count:
			board.add_reward_moves(5)
			five_move_continues_used += 1
			for _extra in 5:
				var extra_move := _choose_move(board,target,policy,move_rng,collected[0] >= goal)
				if extra_move.size() != 2 or not _play_move(board, extra_move):
					check(false,"Continuation accepts a legal move: %d" % level_id)
					break
				var deadline := Time.get_ticks_msec() + 10000
				while board.is_locked() and Time.get_ticks_msec() < deadline:
					await get_tree().process_frame
				check(not board.is_locked(),"Continuation settles: %d" % level_id)
				continued_win = (clears[0] >= goal if destroy_goal else collected[0] >= goal) and clears[0] >= required_blockers and board.route_barriers_remaining() == 0
				recovery_objectives_complete = continued_win
				if continued_win:
					break
			if continued_win:
				break
	check(not won or turns > 1, "Non-tutorial case does not win itself immediately: %d" % level_id)
	runs.append({
		"level": level_id, "policy": policy, "difficulty": data.difficulty,
		"won": won, "turns": turns, "budget": int(data.moves.total),
		"collected": initial_collected, "goal": goal,
		"blockers_left": initial_blockers, "blockers_cleared": clears[0],
		"won_with_five_extra_moves":continued_win and five_move_continues_used == 1,
		"won_with_two_five_move_continues":continued_win and five_move_continues_used == 2,
		"five_move_continues_used":five_move_continues_used,
		"won_after_recovery":won or recovery_objectives_complete,
		"tray_boosters_used":boosters_used, "return_assistance":bool(data.settings.get("return_assistance",false)),
		"rejected_move": rejection, "maximum_turn_wall_ms": maximum_turn_ms,
		"seed_offset": _seed_offset, "turn_trace": turn_trace,
		"remaining_obstacle_rules": loss_reasons, "victor_moves_lost": initial_sabotage,
		"booster_offered": booster_rescue.get("kind", ""), "won_with_offered_booster": booster_rescued and not bool(booster_rescue.get("gate_only", false)),
		"partial_booster_offered": bool(booster_rescue.get("partial", false)),
		"offered_tray_gate_opened": booster_rescued and bool(booster_rescue.get("gate_only", false))
	})
	# Keep completed attempts if an external timeout interrupts a long batch.
	var checkpoint := FileAccess.open(_output,FileAccess.WRITE)
	checkpoint.store_string(JSON.stringify({"complete":false,"runs":runs,"technical_failures":failures},"  ") + "\n")
	checkpoint.close()
	board.queue_free()
	await get_tree().process_frame


func _play_move(board: Board, move: Array[Vector2i]) -> bool:
	var delta := move[1] - move[0]
	if absi(delta.x) + absi(delta.y) == 2:
		return board._cross_with_detective(move[0], delta / 2)
	return board.swap_tiles(move[0], move[1])


func _choose_move(board: Board, target: int, policy: String, rng: RandomNumberGenerator, evidence_done: bool = false) -> Array[Vector2i]:
	if policy != "varied_legal" and board._level_data.get("board", {}).has("detective_start"):
		for tile in board.get_all_tiles():
			if tile.get_tile_type() != Constants.TileType.DETECTIVE:
				continue
			var start: Vector2i = tile.get_grid_position()
			for direction in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
				var landing := board.detective_landing(start, direction)
				if landing.x >= 0:
					return [start, landing]
	var specials: Array[Array] = []
	var all_moves: Array[Array] = []
	for tile in board.get_all_tiles():
		var first: Vector2i = tile.get_grid_position()
		for offset in [Vector2i.RIGHT, Vector2i.DOWN]:
			var second: Vector2i = first + offset
			var partner: Tile = board.get_tile(second)
			if partner == null or board.is_swap_blocked(first) or board.is_swap_blocked(second):
				continue
			# Specials activate on any free adjacent swap, even without a match.
			var activates_special: bool = tile.has_powerup() or partner.has_powerup()
			if activates_special or board._move_validator.is_valid_swipe(tile, partner):
				all_moves.append([first, second])
				if activates_special:
					specials.append([first, second])
	if not specials.is_empty():
		var selected: Array = specials[rng.randi_range(0, specials.size() - 1)]
		return [selected[0], selected[1]]
	var move: Array[Vector2i] = []
	if evidence_done and policy != "varied_legal" and not board._obstacles.is_empty():
		move = board.find_valid_swap_near_obstacle()
	if policy == "blockers_first" and not board._obstacles.is_empty():
		move = board.find_valid_swap_near_obstacle()
	if move.is_empty() and policy != "varied_legal":
		move = board.find_valid_swap_for_type(target)
	if move.is_empty() and policy == "evidence_first":
		move = board.find_valid_swap_near_obstacle()
	if not move.is_empty():
		return move
	if all_moves.is_empty():
		return []
	var selected: Array = all_moves[rng.randi_range(0, all_moves.size() - 1)]
	return [selected[0], selected[1]]
