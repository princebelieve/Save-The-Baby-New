extends Node

const Recovery = preload("res://scripts/game/LevelRecovery.gd")
var failures: Array[String] = []
var checks := 0

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not OS.get_user_data_dir().replace("\\","/").contains("/.test-data/"):
		get_tree().quit(1)
		return
	call_deferred("_run")

func _run() -> void:
	Engine.time_scale = 30
	_check_recovery()
	for challenge_id in [68, 78, 88]:
		var challenge: Dictionary = JsonLoader.load_file("res://levels/level%03d.json" % challenge_id)
		var reinforced: Array = challenge.obstacles.items.filter(func(item): return not bool(item.get("requires_special", false)) and not bool(item.get("inventory_only", false)) and not bool(item.get("requires_direct_match", false)))
		check(reinforced.size() == 2 and reinforced.all(func(item): return int(item.get("health", 0)) == 5), "Three-seal challenge %d gives both ordinary chains five visible hits" % challenge_id)
		check(str(challenge.description).contains("five hits") and str(challenge.description).contains("special"), "Three-seal challenge %d explains multi-hit and blast rules before play" % challenge_id)
	for id in range(60,1051,10):
		var data := JsonLoader.load_file("res://levels/level%03d.json" % id)
		var gates: Array = data.obstacles.items.filter(func(item): return bool(item.get("inventory_only", false)))
		check(gates.size() == 1,"Critical Case %d has exactly one tray-only seal" % id)
		if gates.size() == 1:
			var gate: Dictionary = gates[0]
			check(int(gate.get("health",0)) == 1,"Critical Case %d opens with one tray-booster hit" % id)
			check(not gate.has("required_tile") and not gate.has("requires_direct_match") and not gate.has("after_clear"),"Critical Case %d tray seal has no conflicting match or prerequisite rule" % id)
		check(str(data.description).contains("TRAY ONLY"),"Critical Case %d explains its tray-only seal before play" % id)
		check(str(data.description).contains("Online connection required to use tray boosters"),"Critical Case %d discloses the connection requirement before play" % id)
		check(str(data.difficulty) == "CRITICAL_CASE","Challenge uses the investigation's own Critical Case label")
		check(int(data.obstacles.get("required_clears", 0)) == data.obstacles.items.size(), "Critical Case %d makes the tray seal and all blockers part of the goal" % id)
	var factory_gate := JsonLoader.load_file("res://levels/level049.json")
	var gated_traps: Array = factory_gate.obstacles.items.filter(func(item): return bool(item.get("inventory_only", false)))
	check(gated_traps.size() == 1 and str(factory_gate.metadata.recommended_booster) == "bomb", "Factory level 49 teaches one visible tray-booster gate with a matching shop recommendation")
	var gate_board := Board.new()
	add_child(gate_board)
	check(gate_board.initialize(factory_gate), "Factory level 49 initializes its tray gate")
	var tray_cell := Vector2i(int(gated_traps[0].x),int(gated_traps[0].y))
	var tray_obstacle: Obstacle = gate_board._obstacles.get(tray_cell)
	var tray_badge_visible := false
	if tray_obstacle != null:
		for child in tray_obstacle.get_children():
			if child is Label and (child as Label).text == "TRAY":
				tray_badge_visible = true
	check(tray_badge_visible,"The blocked cell visibly names the tray action")
	var gate_offer := gate_board.suggest_tray_booster({"rocket": 1, "bomb": 1, "thunder": 1}, -1, true, Vector2i(999, 999), false)
	check(bool(gate_offer.get("gate_only", false)), "Loss recovery can offer a tray tool for the gate when one booster cannot finish the full case")
	gate_board.queue_free()
	await get_tree().process_frame
	var multihit_case: Dictionary = JsonLoader.load_file("res://levels/level128.json")
	var multihit_board := Board.new()
	add_child(multihit_board)
	check(multihit_board.initialize(multihit_case), "Three-blocker recovery case initializes")
	var partial_booster := multihit_board.suggest_tray_booster({"rocket": 1, "bomb": 1, "thunder": 1}, -1, true, Vector2i(0, 3), false)
	check(not partial_booster.is_empty() and bool(partial_booster.get("partial", false)) and int(partial_booster.get("blockers_hit", 0)) > 0, "Loss recovery offers a booster that makes visible blocker progress even if one activation cannot finish the case")
	multihit_board.queue_free()
	await get_tree().process_frame
	var generated_gate := preload("res://tools/CampaignLevelBuilder.gd").generate(1100)
	check(not generated_gate.is_empty() and int(generated_gate.level_id) == 1100, "Campaign builder continues cases beyond the authored frontier")
	var future_gate_items: Array = generated_gate.obstacles.items.filter(func(item): return bool(item.get("inventory_only", false)))
	check(future_gate_items.size() == 1 and int(generated_gate.metadata.chapter_start_level) == 1091, "Generated milestone gates and chapter metadata continue beyond level 1050")
	check(int(generated_gate.obstacles.required_clears) == generated_gate.obstacles.items.size(), "Generated Critical Cases require their disclosed tray seal")
	check(int(generated_gate.objectives[0].amount) == 38 and generated_gate.obstacles.items.all(func(item): return bool(item.get("inventory_only", false)) or int(item.get("health", 0)) == 2), "Generated Hard cases carry the revised evidence target and reinforced blockers")
	check(int(generated_gate.objectives[0].amount) == 38 and generated_gate.obstacles.items.all(func(item): return bool(item.get("inventory_only", false)) or int(item.get("health", 0)) == 2), "Generated Hard cases carry the revised evidence target and reinforced blockers")
	for future_level in [1051, 1100]:
		var future_data: Dictionary = preload("res://tools/CampaignLevelBuilder.gd").generate(future_level)
		var future_board := Board.new()
		add_child(future_board)
		check(future_board.initialize(future_data), "Generated level %d initializes as a live board" % future_level)
		check(future_board.is_stable(), "Generated level %d opens in a stable state" % future_level)
		future_board.queue_free()
		await get_tree().process_frame
	generated_gate = preload("res://tools/CampaignLevelBuilder.gd").generate(1050)
	var generated_seals: Array = generated_gate.obstacles.items.filter(func(item): return bool(item.get("inventory_only", false)))
	check(generated_seals.size() == 1 and str(generated_gate.description).contains("TRAY ONLY"), "Campaign builder preserves the mandatory, disclosed milestone gate")
	for kind in ["rocket","bomb","thunder"]:
		await _check_seal(kind)
	await _check_game()
	print("DIFFICULTY_CHECKS: %d checks; %d failures" % [checks,failures.size()])
	var report := FileAccess.open("res://.test-data/difficulty-checks.json",FileAccess.WRITE)
	report.store_string(JSON.stringify({"checks":checks,"failures":failures},"  "))
	report.close()
	get_tree().quit(0 if failures.is_empty() else 1)

func _check_recovery() -> void:
	var progress := ConfigFile.new()
	var data := JsonLoader.load_file("res://levels/level105.json")
	var original := JSON.stringify(data)
	var last := 1800000000
	Recovery.begin_session(progress,last)
	for index in 3:
		Recovery.record_result(progress,105,false,last+index)
	Recovery.begin_session(progress,last+21601)
	check(not Recovery.eligible(progress,data,last+21601),"Six hours means six hours since the last activity, not since the first failure")
	var now := last+43203
	Recovery.begin_session(progress,now)
	check(Recovery.eligible(progress,data,now),"A genuinely absent returning player with three failures qualifies")
	var variant := Recovery.preview(progress,data,now)
	check(int(variant.moves.total) == int(data.moves.total)+4,"Return assistance grants four moves")
	check(int(variant.metadata.seed) != int(data.metadata.seed),"Return assistance refreshes the initial spawn sequence")
	var index: int = data.tile_pool.tiles.find(str(data.objectives[0].target).to_lower())
	check(float(variant.tile_pool.weights[index]) > float(data.tile_pool.weights[index]),"Return assistance increases mission-evidence spawn weight")
	check(float(variant.settings.lucky_refill_chance) == 0.20,"Return assistance permits bounded lucky refill cascades")
	check(JSON.stringify(data) == original,"Authored level definition remains unchanged")
	check(JSON.stringify(Recovery.preview(progress,data,now+1)) == JSON.stringify(variant),"Reopening a briefing cannot reroll the return layout")
	check(CampaignProgressStore.write(progress,"user://return_fixture.cfg") == OK,"Return eligibility persists")
	var restored := ConfigFile.new()
	check(CampaignProgressStore.read(restored,"user://return_fixture.cfg") == OK,"Restart restores return eligibility")
	check(Recovery.eligible(restored,data,now+1),"Restart does not lose a pending return bonus")
	Recovery.start_attempt(restored,variant,now+2)
	check(not Recovery.eligible(restored,data,now+3),"Starting consumes the bonus once")
	Recovery.record_result(restored,105,false,now+4)
	Recovery.begin_session(restored,now+43200)
	check(not Recovery.eligible(restored,data,now+43200),"The same case cannot repeatedly claim return assistance")
	check(not Recovery.eligible(progress,data,last),"Clock rollback cannot claim an assistance window")
	var fresh := ConfigFile.new()
	Recovery.begin_session(fresh,last)
	for _attempt in 2:
		Recovery.record_result(fresh,105,false,last)
	Recovery.begin_session(fresh,last+21601)
	check(not Recovery.eligible(fresh,data,last+21601),"Two failures do not trigger the three-failure bonus")
	check(not Recovery.eligible(progress,JsonLoader.load_file("res://levels/level051.json"),now),"Easy recovery cases are not silently retuned")
	var completed := ConfigFile.new()
	for id in range(1,1051):
		Recovery.record_result(completed,id,true,now)
	check((completed.get_value("recovery","cases",{}) as Dictionary).is_empty(),"Completed cases without assistance do not grow the cloud save with redundant history")
	Recovery.record_result(restored,105,true,now+43201)
	check(bool(restored.get_value("recovery","cases",{}).get("105",{}).get("assistance_used",false)),"Completing an assisted case retains its one-time claim marker")

func _check_seal(kind: String) -> void:
	var data := JsonLoader.load_file("res://levels/level100.json")
	# Exercise each eligible tray tool against the same strict seal rule used in the campaign.
	data.obstacles.items[0]["inventory_only"] = true
	data.obstacles.items[0]["health"] = 1
	var seal: Dictionary = data.obstacles.items[0]
	var cell := Vector2i(int(seal.x),int(seal.y))
	var board := Board.new()
	add_child(board)
	check(board.initialize(data),"Challenge board initializes for " + kind)
	var obstacle: Obstacle = board._obstacles[cell]
	for _hit in 20:
		board._damage_nearby_obstacles(board.get_all_tiles())
	check(board._obstacles.has(cell) and obstacle.get_obstacle_state().get_health() == 1,"Ordinary matches cannot open the inventory seal")
	check(not board.use_booster_at("ethan",cell),"Ethan cannot be placed over a blocker")
	check(board._obstacles.has(cell),"Placing a wildcard cannot erase reinforced blockers")
	await board._resolve_external_clear(board.get_all_tiles(),kind,true,[],false)
	check(board._obstacles.has(cell),"Board-created " + kind + " cannot open an inventory-only seal")
	board.queue_free()
	await get_tree().process_frame
	board = Board.new()
	add_child(board)
	check(board.initialize(data), "Fresh seal fixture for tray " + kind)
	check(board.use_booster_at(kind,cell),"Inventory " + kind + " can target the marked seal")
	await _settle(board)
	check(not board._obstacles.has(cell),"Inventory " + kind + " opens the marked seal")
	board.queue_free()
	await get_tree().process_frame

func _settle(board: Board) -> void:
	var deadline := Time.get_ticks_msec()+15000
	while board.is_locked() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	check(not board.is_locked(),"Booster resolution settles")

func _check_game() -> void:
	Engine.time_scale = 1.0
	var game := preload("res://scenes/game/Game.tscn").instantiate()
	get_tree().root.add_child(game)
	get_tree().current_scene = game
	await get_tree().create_timer(2.0).timeout
	Engine.time_scale = 30
	game._highest_unlocked_level = 1050
	# This fixture exercises the briefing, not the separate chapter/story screens.
	var fixture := JsonLoader.load_file("res://levels/level100.json")
	game._campaign_progress.set_value("chapter_introductions", str(int(fixture.metadata.chapter_id)), true)
	var before_story := str(fixture.get("story", {}).get("before_level", ""))
	if not before_story.is_empty(): game._campaign_progress.set_value("story_seen", before_story, true)
	for kind in ["rocket","bomb","thunder"]:
		game._economy_manager.set_booster_count(kind,0)
	game._on_campaign_level_selected(100,"alone")
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await get_tree().create_timer(0.6,true,false,true).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://.test-data/critical-case-briefing.png")
	var lives: int = game._economy_manager.get_lives()
	game._begin_level("alone")
	check(game._briefing_layer == null and game._economy_manager.get_lives() == lives,"The recommendation does not block Play or charge a life merely for starting")
	for dialog in game.find_children("*","AcceptDialog",true,false):
		dialog.hide()
		dialog.queue_free()
	if game._pause_layer != null:
		game._close_pause_menu()
	get_tree().paused = false
	var data: Dictionary = game.get_node("Managers/LevelManager").get_level_data()
	game._campaign_progress.set_value("scout_supplies","100",false)
	check(game._claim_scout_supply(data),"An occasional matching scout supply can be claimed")
	check(not game._claim_scout_supply(data),"Reopening cannot claim the same supply twice")
	var recommended_kind := str(data.metadata.get("recommended_booster", "rocket"))
	check(game._economy_manager.get_booster_count(recommended_kind) == 1,"The recommended supply is placed in the real inventory")
	var seal: Dictionary = game.get_node("Managers/LevelManager").get_level_data().obstacles.items[0]
	var cell := Vector2i(int(seal.x),int(seal.y))
	var previous_health: int = game._board._obstacles[cell].get_obstacle_state().get_health()
	check(game._board.use_booster_at(recommended_kind,cell),"Real game can fire the owned tray booster")
	await _settle(game._board)
	check(game._economy_manager.get_booster_count("rocket") == 0,"Real game consumes exactly one inventory booster")
	check(not game._board._obstacles.has(cell) or game._board._obstacles[cell].get_obstacle_state().get_health() < previous_health,"Real game damages the reinforced seal after consuming the booster")
	Engine.time_scale = 1.0
	await get_tree().create_timer(1.0).timeout
	game.queue_free()
	await get_tree().process_frame
