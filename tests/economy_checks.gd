extends Node

var failures: Array[String] = []

class CatalogBilling extends BillingClient:
	var queries := 0
	func is_ready() -> bool: return true
	func query_product_details(_ids: PackedStringArray, _kind: ProductType) -> void:
		queries += 1
	func query_purchases(_kind: ProductType, _suspended := false) -> void: pass

class TestAccount extends Node:
	var user_id := "local-catalog-test"
	var player_name := "Test player"
	var wallet := 0
	var conflict := false
	var busy := false
	func signed_in() -> bool: return true
	func configured() -> bool: return true

class OfflineAccount extends "res://scripts/online/CloudAccount.gd":
	func api(_path: String, _method: HTTPClient.Method = HTTPClient.METHOD_GET, _data: Dictionary = {}, _authenticated := true, _timeout_seconds := 25.0) -> Dictionary:
		return {"error": "Could not connect.", "status": 0}
	func _save_session() -> void: pass

class FakeAds extends RefCounted:
	var ready := true
	var earned: Callable
	var closed: Callable
	func is_ad_ready(_kind: String) -> bool:
		return ready
	func show_ad(_kind: String, _placement: String, earned_callback: Callable, closed_callback: Callable) -> void:
		earned = earned_callback
		closed = closed_callback

func check(condition: bool, message: String) -> void:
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
	var game := preload("res://scenes/game/Game.tscn").instantiate()
	get_tree().root.add_child(game)
	get_tree().current_scene = game
	await get_tree().create_timer(2.0).timeout
	var economy: EconomyManager = game._economy_manager
	var shop: Node = game._coin_shop
	check(shop.price_for("rocket", game) == int(economy.get_shop_item("rocket_booster").get("price", 0)), "Point-of-need booster prices use the configured coin shop price")
	check(shop.price_for("continue", game) == int(economy.get_shop_item("continue").get("price", 0)), "Point-of-need extra-move prices use the configured coin shop price")
	var account := get_node("/root/CloudAccount")
	account.token = ""
	account.user_id = ""
	await _check_help_preferences(game)
	await _check_account_opening(game)
	await _check_background_notices(game)
	_check_product_recovery()
	_check_price_retry_ui(game)
	economy.set_coins(1000)
	economy.set_lives(0)
	shop.open(game,"lives")
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://.test-data/economy-shop.png")
	shop._buy("life")
	var confirmation: ConfirmationDialog
	for child in game.find_children("*", "ConfirmationDialog", true, false):
		if child.visible:
			confirmation = child
	check(is_instance_valid(confirmation) and confirmation.visible,"Coin purchase requires a visible confirmation within the shop")
	confirmation.canceled.emit()
	await get_tree().process_frame
	await shop._complete_buy("life",200)
	check(economy.get_coins() == 800 and economy.get_lives() == 1,"One life deducts 200 earned coins")
	await shop._complete_buy("lives",900)
	check(economy.get_coins() == 800 and economy.get_lives() == 1,"Insufficient funds never grants lives")
	economy.set_coins(2000)
	await shop._complete_buy("lives",900)
	check(economy.get_coins() == 1100 and economy.get_lives() == 5,"Refill caps at five lives and deducts 900")
	await shop._complete_buy("life",200)
	check(economy.get_coins() == 1100,"Full meter cannot spend on another life")
	var rockets := economy.get_booster_count("rocket")
	await shop._complete_buy("rocket",150)
	check(economy.get_coins() == 950 and economy.get_booster_count("rocket") == rockets+1,"Booster purchase deducts configured coins")
	shop._close()
	await get_tree().process_frame
	# Recreate an exhausted result without changing the board's tile layout.
	game._board._remaining_moves = 0
	game._moves_remaining = 0
	game._result_layer = CanvasLayer.new()
	game.add_child(game._result_layer)
	economy.set_lives(4)
	var active_board: Board = game._board
	shop.open(game,"continue")
	await shop._complete_buy("continue",500)
	check(economy.get_coins() == 450,"Five-move continuation costs 500 coins")
	check(game._board == active_board and active_board.get_remaining_moves() == 5,"Continuation preserves the active board and grants exactly five moves")
	check(economy.get_lives() == 5 and game._paid_revived,"Continuation restores the life lost on this failure once")
	check(int(game._campaign_progress.get_value("campaign","continue_credits",0)) == 0,"Continuation ticket consumed exactly once")
	game._use_coin_continue()
	check(active_board.get_remaining_moves() == 5 and economy.get_coins() == 450,"Repeated continuation callback does not grant or charge twice")
	var config := ConfigFile.new()
	check(CampaignProgressStore.read(config,Game.CAMPAIGN_PROGRESS_PATH) == OK and int(config.get_value("campaign","coins",-1)) == 450,"Final purchase balance survives disk persistence")
	check(FileAccess.file_exists("user://balance_events.jsonl"),"Local balance diagnostics are recorded")
	await get_tree().process_frame
	game._paid_revived = false
	active_board._remaining_moves = 0
	game._moves_remaining = 0
	game._result_layer = CanvasLayer.new()
	game.add_child(game._result_layer)
	game._campaign_progress.set_value("campaign","continue_credits",1)
	shop.open(game,"continue")
	await shop._complete_buy("continue",500)
	check(economy.get_coins() == 450 and active_board.get_remaining_moves() == 5,"A recovered continuation ticket grants moves without charging again")
	_check_ads(economy)
	await _check_loss_offer_prices(game, economy)
	game.queue_free()
	await get_tree().process_frame
	print("ECONOMY_CHECKS: %d failures" % failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)

func _check_loss_offer_prices(game: Game, economy: EconomyManager) -> void:
	await get_tree().process_frame
	var shop = game._coin_shop
	var manager := game.get_node("Managers/LevelManager")
	check(manager.load_level(49), "Factory booster-gate level loads for the loss offer")
	game._current_level_id = 49
	game._objective_type = "DESTROY_OBSTACLES"
	game._objective_target = "ELECTRIC_TRAP"
	game._evidence_goal = 3
	game._evidence_count = 0
	game._obstacles_goal = 0
	game._obstacles_cleared = 0
	game._moves_remaining = 0
	game._board._remaining_moves = 0
	game._booster_inventory = {"rocket": 0, "bomb": 0, "thunder": 0, "ethan": 0}
	game._result_in_progress = false
	game._attempt_failure_recorded = true
	game._ad_revived = false
	game._tray_recovery_used = false
	economy.set_coins(200)
	economy.set_lives(0)
	var expected_rescue := game._board.suggest_tray_booster({"rocket": 1, "bomb": 1, "thunder": 1}, -1, true, Vector2i(0, 3), false)
	await game._show_level_result(false)
	var captions: Array[String] = []
	for button in game._result_layer.find_children("*", "Button", true, false):
		captions.append(str(button.text).replace("\n", ": "))
	var kind := str(expected_rescue.get("kind", "")).to_upper()
	var item_id: String = {"ROCKET": "rocket_booster", "BOMB": "bomb_booster", "THUNDER": "thunder_booster"}.get(kind, "")
	var price: int = int(economy.get_shop_item(item_id).get("price", 0))
	check(not kind.is_empty() and captions.has("GET %s | %d COINS" % [kind, price]), "Loss offer shows the exact helpful booster and coin cost")
	check(captions.has("Watch ad: +1 %s to open the tray seal" % kind.capitalize()), "Loss offer names the rewarded booster and the gate it opens")
	check(captions.has("CONTINUE +5 MOVES | 500 COINS"), "Loss offer shows the exact price for extra moves")
	var life_button := game._result_layer.find_child("RetryOrLifeButton", true, false) as Button
	check(life_button != null and life_button.text == "GET 1 LIFE | 200 COINS", "Zero-life failure offers a priced life to retry the same case")
	if life_button != null:
		life_button.pressed.emit()
		check(shop._layer != null and shop._focus == "lives", "Life recovery action opens the life and refill choices")
		await shop._complete_buy("life", 200)
		check(economy.get_lives() == 1 and life_button.text == "RETRY CASE", "Buying one life makes retrying this failed case available immediately")
		shop._close()
		await get_tree().process_frame


func _check_help_preferences(game: Game) -> void:
	game._campaign_progress.set_value("preferences", "hints", true)
	game._campaign_progress.set_value("preferences", "tutorials", true)
	game._tutorial_active = true
	game._tutorial_action = "guided_swap"
	game._show_tutorial_tip("You can control coaching in Help Settings.", Rect2(20,100,200,80), "DAVID", "", true)
	for frame in 8: await get_tree().process_frame
	var help_settings: Button = game._tutorial_overlay.find_child("HelpSettings", true, false)
	check(help_settings != null and game._tutorial_overlay._bubble.get_global_rect().encloses(help_settings.get_global_rect()), "Coaching includes a visible Help Settings shortcut")
	if help_settings != null: help_settings.pressed.emit()
	await get_tree().process_frame
	var hints: CheckButton = game.find_child("HintsEnabled", true, false)
	var tutorials: CheckButton = game.find_child("TutorialsEnabled", true, false)
	check(hints != null and tutorials != null, "Settings exposes separate hints and tutorial controls")
	if hints == null or tutorials == null: return
	var settings_window := hints.get_window() as AcceptDialog
	var privacy := settings_window.find_child("PrivacyPolicyShortcut", true, false) as Button
	check(privacy != null and privacy.is_visible_in_tree(), "Privacy policy has a fixed Settings footer button")
	if privacy != null:
		privacy.pressed.emit()
		var policy_opened := false
		for window in game.find_children("*", "AcceptDialog", true, false):
			if window.title == "PRIVACY POLICY":
				policy_opened = window.visible
				window.queue_free()
		check(policy_opened, "Privacy footer opens the local policy without a network request")
		await get_tree().process_frame
	for id in ["HintsLabel", "TutorialsLabel"]:
		var label := game.find_child(id, true, false) as Label
		check(label != null and label.is_visible_in_tree() and not label.text.is_empty(), "Settings keeps the guidance name visible: " + id)
		if label != null:
			check(label.get_theme_color("font_color").srgb_to_linear().get_luminance() < 0.1, "Guidance labels contrast with the light panel")
	if "--capture-settings" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		for frame in 8: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://.test-data/settings-guidance.png")
	game._board.unlock()
	game._board.set_required_swap([Vector2i(0,0), Vector2i(1,0)])
	var tutorial_record: Variant = game._campaign_progress.get_value("tutorials", str(game._current_level_id), false)
	hints.button_pressed = false
	check(not game._guidance_enabled("hints") and game._guidance_enabled("tutorials"), "Disabling hints leaves tutorials enabled")
	game._show_idle_move_hint()
	check(game._idle_hint_timer.is_stopped() and game._board._suggested_move_tiles.is_empty(), "Disabled hints stop the timer and do not draw a suggestion")
	tutorials.button_pressed = false
	check(not game._tutorial_active and not game._board.is_locked() and game._board._required_swap.is_empty(), "Disabling tutorials releases forced input")
	check(game._campaign_progress.get_value("tutorials", str(game._current_level_id), false) == tutorial_record, "Disabling tutorials does not complete an unseen lesson")
	var reloaded := ConfigFile.new()
	check(CampaignProgressStore.read(reloaded, Game.CAMPAIGN_PROGRESS_PATH) == OK and not reloaded.get_value("preferences", "hints", true) and not reloaded.get_value("preferences", "tutorials", true), "Both preferences persist on disk")
	game._start_academy_lesson(game.get_node("Managers/LevelManager").get_level_data())
	check(not game._tutorial_active, "Disabled tutorials do not start another academy lesson")
	tutorials.button_pressed = true
	check(game._guidance_enabled("tutorials") and not game._guidance_enabled("hints"), "Tutorials can be re-enabled independently")
	hints.button_pressed = true
	var popup := hints.get_window() as AcceptDialog
	if popup != null:
		var open_account: Button
		for button in popup.find_children("*", "Button", true, false):
			if button.text == "ACCOUNT & COINS": open_account = button
		if open_account != null and not open_account.disabled:
			open_account.pressed.emit()
			for frame in 3: await get_tree().process_frame
			check(not is_instance_valid(popup) and is_instance_valid(game._account_panel._login_dialog) and game._account_panel._login_dialog.visible, "Account opens from Settings after releasing the Settings modal")
			if is_instance_valid(game._account_panel._login_dialog): game._account_panel._login_dialog.queue_free()
		else:
			popup.queue_free()
	await get_tree().process_frame

func _check_account_opening(game: Game) -> void:
	var panel: Node = game._account_panel
	var real_account: Node = panel.account
	var test_account := TestAccount.new()
	add_child(test_account)
	panel.account = test_account
	panel.show_account()
	var dialog: AcceptDialog = panel._login_dialog
	check(is_instance_valid(dialog) and dialog.visible, "Signed-in account panel opens")
	panel.show_account()
	check(panel._login_dialog == dialog, "Repeated account clicks reuse the open dialog")
	dialog.queue_free()
	for frame in 3: await get_tree().process_frame
	panel.account = real_account
	test_account.queue_free()

func _check_background_notices(game: Game) -> void:
	var billing := preload("res://scripts/online/CoinPurchases.gd").new()
	var modal := [0]
	var background := [0]
	billing.message.connect(func(_text): modal[0] += 1)
	billing.background_message.connect(func(_text): background[0] += 1)
	for attempt in 3:
		billing._on_purchases({"response_code": -1})
	check(modal[0] == 0 and background[0] == 3, "Repeated background billing failures never request popups")
	billing.busy = true
	billing._on_purchases({"response_code": -1})
	check(modal[0] == 1, "An initiated purchase still reports its failure")
	billing.free()
	var cloud := OfflineAccount.new()
	modal[0] = 0
	background[0] = 0
	cloud.message.connect(func(_text): modal[0] += 1)
	cloud.background_message.connect(func(_text): background[0] += 1)
	for attempt in 3: await cloud.upload({"campaign": {}}, false)
	check(modal[0] == 0 and background[0] == 3, "Background cloud failures never request popups")
	await cloud.upload({"campaign": {}})
	check(modal[0] == 1, "Manual cloud save still reports its failure")
	cloud.free()
	var dialogs_before := game.find_children("*", "AcceptDialog", true, false).size()
	game._account_panel._background_notice("Offline. Local progress is safe.")
	check(game.find_children("*", "AcceptDialog", true, false).size() == dialogs_before, "Background status never creates a game dialog")
	game._coin_shop.open(game)
	game._account_panel._background_notice("Purchase verification will retry.")
	check(game._coin_shop._status == "Purchase verification will retry.", "Background status is readable in an open shop")
	game._coin_shop._close()
	await get_tree().process_frame

func _check_product_recovery() -> void:
	var purchases := preload("res://scripts/online/CoinPurchases.gd").new()
	add_child(purchases)
	var client := CatalogBilling.new()
	purchases._billing = client
	check(purchases.availability_message() == "Loading Google Play prices...", "Google Play price query has a loading status")
	purchases._refresh_play_products()
	purchases.restore()
	check(client.queries == 1, "Catalog retries are throttled while Google responds")
	purchases._on_products({"response_code": 0, "product_details": []})
	check(purchases.has_missing_product_prices() and purchases.availability_message().contains("has not returned any coin packs"), "Empty Play catalog explains why prices are unavailable")
	purchases.retry_product_prices()
	check(client.queries == 2 and not purchases._catalog_received, "Players can retry an empty Play price query")
	purchases._on_products({"response_code": 0, "product_details": []})
	purchases._catalog_query_started -= 60000
	purchases.restore()
	check(client.queries == 3, "Empty Google Play catalog retries without restarting")
	purchases.busy = true
	purchases._catalog_query_started -= 60000
	purchases.restore()
	check(client.queries == 3, "Catalog refresh never interrupts an initiated purchase")
	purchases.free()
	client.free()


func _check_price_retry_ui(game: Game) -> void:
	var purchases := get_node("/root/CoinPurchases")
	var shop: Node = game._coin_shop
	var saved_billing: BillingClient = purchases._billing
	var saved_products: Dictionary = purchases.products.duplicate(true)
	var saved_catalog_received: bool = purchases._catalog_received
	var saved_query_started: int = purchases._catalog_query_started
	var client := CatalogBilling.new()
	purchases._billing = client
	purchases.products = {}
	purchases._catalog_received = true
	purchases._catalog_query_started = -60000
	shop.open(game)
	shop._packs_only = true
	shop._refresh()
	var retry: Button
	for button in shop._content.find_children("*", "Button", true, false):
		if button.text == "RETRY GOOGLE PLAY PRICES":
			retry = button
	check(is_instance_valid(retry), "Coin pack shop offers a retry when Google Play prices are missing")
	if is_instance_valid(retry):
		retry.pressed.emit()
	check(client.queries == 1 and not purchases._catalog_received, "Shop price retry requests fresh Google Play details")
	shop._close()
	await get_tree().process_frame
	purchases._billing = saved_billing
	purchases.products = saved_products
	purchases._catalog_received = saved_catalog_received
	purchases._catalog_query_started = saved_query_started
	client.free()

func _check_ads(economy: EconomyManager) -> void:
	var ads := AdManager.new()
	add_child(ads)
	var provider := FakeAds.new()
	ads.configure(provider)
	economy.set_lives(3)
	ads.finished.connect(func(earned: bool):
		if earned:
			economy.add_life(1))
	check(ads.show_ad("rewarded","life_test"),"A loaded rewarded ad can start")
	provider.closed.call()
	check(economy.get_lives() == 3 and not ads.claimed("life_test"),"Closing without the SDK reward never grants a life")
	check(ads.show_ad("rewarded","life_test"),"An unearned placement can be retried")
	provider.earned.call()
	provider.closed.call()
	check(economy.get_lives() == 4 and ads.claimed("life_test"),"Completed reward grants exactly one life")
	provider.earned.call()
	provider.closed.call()
	check(economy.get_lives() == 4 and not ads.show_ad("rewarded","life_test"),"Duplicate reward and close callbacks cannot grant twice")
	provider.ready = false
	check(not ads.show_ad("rewarded","unavailable_test") and economy.get_lives() == 4,"Unavailable ad never grants a reward")
	provider.earned = Callable()
	provider.closed = Callable()
	ads.provider = null
	ads.queue_free()
