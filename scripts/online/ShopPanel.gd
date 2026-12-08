extends Node

var game: Game
var _layer: CanvasLayer
var _screen: Control
var _back_button: Button
var _content: VBoxContainer
var _catalog: Dictionary = {}
var _catalog_error := ""
var _busy := false
var _board: Board
var _was_locked := true
var _focus := ""
var _status := ""
var _packs_only := false
var _catalog_loading := false
var _scroll: ScrollContainer
var _touch_drag_active := false
var _touch_drag_scrolling := false

const ITEMS := {"life":"life", "lives":"life_refill", "rocket":"rocket_booster", "bomb":"bomb_booster", "thunder":"thunder_booster", "ethan":"ethan_assist", "continue":"continue"}

func open(current_game: Game, focus := "") -> void:
	set_process_input(true)
	if preload("res://scripts/debug/DeveloperTools.gd").enabled():
		current_game._show_shop_notice("Use DEV TOOLS to refill test lives and boosters. Purchases are disabled in Developer Play.")
		return
	if is_instance_valid(_layer):
		return
	game = current_game
	_focus = focus
	_status = ""
	_catalog = {}
	_catalog_error = ""
	_packs_only = false
	_board = game._board
	var on_navigation_screen := is_instance_valid(game._campaign_layer) or is_instance_valid(game._launch_layer) or is_instance_valid(game._daily_rewards_layer)
	if not on_navigation_screen and is_instance_valid(_board) and not _board.is_stable():
		game._show_shop_notice("Let the current move finish before opening the shop.")
		return
	_was_locked = not is_instance_valid(_board) or _board.is_locked()
	if is_instance_valid(_board):
		_board.lock()
	_layer = CanvasLayer.new()
	_layer.layer = 24
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	game.add_child(_layer)
	_layer.tree_exiting.connect(func():
		if is_instance_valid(_board) and not _was_locked:
			_board.unlock())
	_screen = Control.new()
	_screen.name = "CoinShopScreen"
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_screen)
	MobileGameUI.background(_screen)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22 if side != "bottom" else 174)
	_screen.add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	margin.add_child(layout)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	layout.add_child(header)
	_back_button = MobileGameUI.button(header, "<", _close, MobileGameUI.PURPLE)
	_back_button.custom_minimum_size = Vector2(92, 84)
	_back_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var heading := MobileGameUI.label(header, "SUPPLY SHOP", 38, Color("#463577"))
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_scroll = ScrollContainer.new()
	_scroll.name = "ShopScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_child(_scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 14)
	_scroll.add_child(_content)
	game._build_bottom_navigation(_screen)
	get_node("/root/CoinPurchases").changed.connect(_refresh)
	get_node("/root/CloudAccount").changed.connect(_refresh)
	_layer.tree_exiting.connect(func():
		for node in [get_node("/root/CoinPurchases"),get_node("/root/CloudAccount")]:
			if node.changed.is_connected(_refresh):
				node.changed.disconnect(_refresh))
	_refresh()
	_load_catalog()


func _input(event: InputEvent) -> void:
	if not is_instance_valid(_scroll):
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_drag_active = _scroll.get_global_rect().has_point(event.position)
			_touch_drag_scrolling = false
		else:
			_touch_drag_active = false
			_touch_drag_scrolling = false
	elif event is InputEventScreenDrag and _touch_drag_active:
		if absf(event.relative.y) > 1.0:
			_touch_drag_scrolling = true
		if _touch_drag_scrolling:
			var bar := _scroll.get_v_scroll_bar()
			bar.value = clampf(bar.value - event.relative.y * 1.35, bar.min_value, bar.max_value - bar.page)
			get_viewport().set_input_as_handled()

func _load_catalog() -> void:
	if _catalog_loading: return
	var account := get_node("/root/CloudAccount")
	if account.signed_in():
		_catalog_loading = true
		_catalog_error = ""
		_refresh()
		var response: Dictionary = await account.api("/v1/catalog")
		_catalog_loading = false
		if not response.has("error") and int(response.get("shopVersion",0)) >= 2:
			_catalog = response.get("supplies",{})
		else:
			_catalog_error = "Online coin prices are unavailable. Earned coins and free recovery remain available."
		_refresh()

func _text(value: String) -> void:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", Game.DISPLAY_FONT)
	label.add_theme_font_size_override("font_size", 25)
	label.add_theme_color_override("font_color",Color("#37425f"))
	_content.add_child(label)

func _button(value: String, action: Callable, disabled := false, target_parent: Control = null) -> Button:
	var color := MobileGameUI.PINK if value.begins_with("BUY") or value.begins_with("GET FOR") else MobileGameUI.TEAL
	var button := MobileGameUI.button(target_parent if target_parent != null else _content, value, action, color)
	button.custom_minimum_size = Vector2(0, 78)
	button.clip_text = true
	button.tooltip_text = value
	button.add_theme_font_size_override("font_size",25)
	button.disabled = disabled or _busy
	return button

func _price(kind: String) -> int:
	return int(_catalog.get(kind,game._economy_manager.get_shop_item(ITEMS[kind])).get("price",0))


func price_for(kind: String, current_game: Game) -> int:
	if not ITEMS.has(kind) or current_game == null or current_game._economy_manager == null:
		return 0
	var fallback := int(current_game._economy_manager.get_shop_item(ITEMS[kind]).get("price", 0))
	var account := get_node_or_null("/root/CloudAccount")
	if account != null and account.signed_in() and _catalog.has(kind):
		return int(_catalog[kind].get("price", fallback))
	return fallback

func _refresh() -> void:
	if not is_instance_valid(_content):
		return
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	var account := get_node("/root/CloudAccount")
	var purchases := get_node("/root/CoinPurchases")
	var earned: int = game._economy_manager.get_coins()
	var paid: int = account.wallet if account.signed_in() and game._account_panel._owner == account.user_id and not account.conflict else 0
	var hero := MobileGameUI.card(_content, Color("#e8ddff"))
	var hero_row := HBoxContainer.new()
	hero_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hero_row.add_theme_constant_override("separation", 14)
	hero.add_child(hero_row)
	MobileGameUI.image(hero_row, MobileGameUI.COIN, Vector2(76, 76))
	var hero_copy := MobileGameUI.column(hero_row, 0)
	hero_copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	MobileGameUI.label(hero_copy, "YOUR COINS", 36, Color("#463577"))
	MobileGameUI.label(hero_copy, "%d coins ready" % (earned + paid), 42, Color("#463577"))
	MobileGameUI.label(hero_copy, "%d earned  |  %d purchased" % [earned, paid], 26, Color("#594d7b"))
	if not _status.is_empty():
		_add_notice_card(_status, Color("#fff0c9"))
	if _catalog_loading:
		_add_notice_card("Checking online offers. Your earned coins are ready to use.", Color("#e2f7f1"))
	if not _catalog_error.is_empty():
		_add_notice_card(_catalog_error, Color("#fff0c9"))
		_button("RETRY ONLINE COIN PRICES", func(): _load_catalog())
	_back_button.disabled = _busy or purchases.processing_purchase()
	if _busy or purchases.processing_purchase():
		_add_notice_card("Your purchase is being confirmed. Your items will appear here shortly.", Color("#e2f7f1"))
		_enable_scroll_gestures(_content)
		return
	_add_shop_categories()
	if _packs_only:
		_show_coin_packs()
		_enable_scroll_gestures(_content)
		return
	if _focus == "continue":
		_add_section_heading("CONTINUE THIS CASE", "Five extra moves. Your board stays where it is.")
		if int(game._campaign_progress.get_value("campaign", "continue_credits", 0)) > 0:
			_button("USE SAVED +5 MOVES", _redeem_continue, not game._can_buy_continue())
		else:
			var item: Dictionary = game._economy_manager.get_shop_item(ITEMS.continue)
			_add_supply_card("continue", "FIVE EXTRA MOVES", "Return to the case in progress.", _price("continue"), _buy.bind("continue"), not game._can_buy_continue())
		return
	_add_energy_card()
	_add_section_heading("CASE BOOSTERS", "Pick help for your next move.")
	var booster_grid := GridContainer.new()
	booster_grid.columns = 2
	booster_grid.add_theme_constant_override("h_separation", 12)
	booster_grid.add_theme_constant_override("v_separation", 12)
	_content.add_child(booster_grid)
	var kinds: Array = [_focus] if _focus in ["rocket", "bomb", "thunder", "ethan"] else ["rocket", "bomb", "thunder", "ethan"]
	for kind in kinds:
		_add_booster_tile(booster_grid, kind)
	if _focus in ["rocket", "bomb", "thunder", "ethan"]:
		game._add_reward_offer(_content,"WATCH A VIDEO  |  GET 1 " + _focus.to_upper(),"supply_" + _focus,func():
			if _focus == "ethan":
				game._economy_manager.add_ethan(1)
			else:
				game._economy_manager.add_booster(_focus,1)
			game._save_inventory_progress()
			_refresh())
	_enable_scroll_gestures(_content)


func _enable_scroll_gestures(root: Control) -> void:
	root.mouse_filter = Control.MOUSE_FILTER_PASS
	for child in root.get_children():
		if child is TextureRect:
			child.mouse_filter = Control.MOUSE_FILTER_IGNORE
		elif child is Control:
			child.mouse_filter = Control.MOUSE_FILTER_PASS
			_enable_scroll_gestures(child)


func _add_section_heading(title: String, subtitle: String = "") -> void:
	var copy := MobileGameUI.column(_content, 0)
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var heading := MobileGameUI.display_label(copy, title, 30, MobileGameUI.INK)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not subtitle.is_empty():
		var supporting_copy := MobileGameUI.label(copy, subtitle, 23, Color("#66738a"))
		supporting_copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _add_notice_card(message: String, color: Color) -> void:
	var card := MobileGameUI.card(_content, color)
	var copy := MobileGameUI.label(card, message, 25)
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _add_energy_card() -> void:
	_add_section_heading("LIVES & ENERGY")
	var seconds := game._economy_manager.seconds_until_next_life()
	var energy := MobileGameUI.card(_content, Color("#dff7f1"))
	energy.custom_minimum_size.y = 124
	var energy_row := HBoxContainer.new()
	energy_row.add_theme_constant_override("separation", 12)
	energy.add_child(energy_row)
	MobileGameUI.image(energy_row, "res://assets/sprites/ui/icons/life_icon.png", Vector2(72, 72))
	var energy_copy := MobileGameUI.column(energy_row, 2)
	energy_copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	MobileGameUI.display_label(energy_copy, "YOUR ENERGY", 30, Color("#155c58"))
	MobileGameUI.label(energy_copy, "%d / 5 lives" % game._economy_manager.get_lives(), 28, Color("#24525b"))
	MobileGameUI.label(_content, "Next free life in %02d:%02d" % [seconds / 60, seconds % 60], 26, Color("#66738a"))
	var full := game._economy_manager.get_lives() >= 5
	var one_price := _price("life")
	var refill_price := _price("lives")
	_add_supply_card("life", "ONE EXTRA LIFE", "Add one life to your energy meter.", one_price, _buy.bind("life"), full)
	_add_supply_card("lives", "FULL REFILL", "Fill your energy meter to five lives.", refill_price, _buy.bind("lives"), full)
	if not full:
		game._add_reward_offer(_content, "WATCH A VIDEO\nGET 1 LIFE", "life", func():
			game._economy_manager.add_life(1)
			game._persist_campaign_progress()
			_refresh())


func _add_booster_tile(parent: Control, kind: String) -> void:
	var colors := {"rocket": Color("#ffe3ee"), "bomb": Color("#fff0c9"), "thunder": Color("#e8ddff"), "ethan": Color("#dff7f1")}
	var icons := {
		"rocket": "res://assets/sprites/powerups/rocket_powerup_icon.jpeg",
		"bomb": "res://assets/sprites/powerups/bomb_powerup_icon.jpeg",
		"thunder": "res://assets/sprites/powerups/thunder_powerup_icon.jpeg",
		"ethan": "res://assets/sprites/characters/ethan_portrait_cutout.png"
	}
	var item := game._economy_manager.get_shop_item(ITEMS[kind])
	var card := MobileGameUI.card(parent, colors[kind])
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column := MobileGameUI.column(card, 4)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var icon := MobileGameUI.image(column, icons[kind], Vector2(94, 94))
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	MobileGameUI.display_label(column, str(item.get("name", kind.capitalize())), 25)
	var count := int(game._booster_inventory.get(kind, 0))
	MobileGameUI.label(column, "%d in your tray" % count, 25, Color("#594d7b"))
	var price := _price(kind)
	MobileGameUI.label(column, "%d COINS" % price, 25, MobileGameUI.PURPLE)
	var button := _button("GET SUPPLY", _buy.bind(kind), false, column)
	button.custom_minimum_size.y = 72
	button.add_theme_font_size_override("font_size", 21)
	card.custom_minimum_size.y = 270


func _add_shop_categories() -> void:
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	_content.add_child(tabs)
	var supplies_action: Callable = func():
		_packs_only = false
		_refresh()
	var supplies := MobileGameUI.button(tabs, "SUPPLIES", supplies_action, MobileGameUI.PINK if not _packs_only else MobileGameUI.TEAL)
	supplies.custom_minimum_size.y = 72
	supplies.add_theme_font_size_override("font_size", 24)
	var packs_action: Callable = func():
		_packs_only = true
		_refresh()
	var packs := MobileGameUI.button(tabs, "COIN PACKS", packs_action, MobileGameUI.PINK if _packs_only else MobileGameUI.TEAL)
	packs.custom_minimum_size.y = 72
	packs.add_theme_font_size_override("font_size", 24)


func _add_supply_card(kind: String, title: String, description: String, price: int, action: Callable, disabled: bool) -> void:
	var card := MobileGameUI.card(_content, Color("#fff7e8"))
	var column := MobileGameUI.column(card, 10)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	var icon_paths := {
		"life": "res://assets/sprites/ui/icons/life_icon.png",
		"lives": "res://assets/sprites/ui/icons/life_icon.png",
		"rocket": "res://assets/sprites/powerups/rocket_powerup_icon.jpeg",
		"bomb": "res://assets/sprites/powerups/bomb_powerup_icon.jpeg",
		"thunder": "res://assets/sprites/powerups/thunder_powerup_icon.jpeg",
		"ethan": "res://assets/sprites/characters/ethan_portrait_cutout.png",
		"continue": "res://assets/sprites/ui/icons/booster_icon.png"
	}
	MobileGameUI.image(row, str(icon_paths.get(kind, MobileGameUI.COIN)), Vector2(76, 76))
	var copy := MobileGameUI.column(row, 2)
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	MobileGameUI.display_label(copy, title, 29)
	MobileGameUI.label(copy, description, 26, Color("#66738a"))
	MobileGameUI.label(copy, "FREE" if price <= 0 else "%d COINS" % price, 26, MobileGameUI.PURPLE)
	var action_caption := "FREE" if price <= 0 else "GET FOR\n%d" % price
	var button := _button(action_caption, action, disabled, column)
	button.custom_minimum_size = Vector2(0, 88)
	button.add_theme_font_size_override("font_size", 26)

func _show_coin_packs() -> void:
	var account := get_node("/root/CloudAccount")
	var purchases := get_node("/root/CoinPurchases")
	_add_section_heading("COIN PACKS", "Choose a pack. Google Play handles the payment.")
	if not account.signed_in():
		_add_notice_card("Connect your Google game account to buy and protect purchased coins. Earned coins are ready to spend now.", Color("#fff0c9"))
		_button("SIGN IN TO BUY COINS",func(): game._navigate_bottom_tab("account"))
	if account.conflict or game._account_panel._owner != account.user_id:
		if account.signed_in():
			_add_notice_card("Load this Google account’s cloud progress before spending purchased coins.", Color("#fff0c9"))
			_button("LOAD CLOUD PROGRESS",func(): game._navigate_bottom_tab("account"))
	_add_notice_card(purchases.availability_message(), Color("#e2f7f1"))
	if purchases.can_retry_product_prices() and purchases.has_missing_product_prices():
		_button(
			"RETRY GOOGLE PLAY PRICES",
			purchases.retry_product_prices,
			purchases.processing_purchase()
		)
	if account.signed_in():
		_button("RESTORE PENDING PURCHASES",game._account_panel._check_pending_purchases)
	for product in purchases.PRODUCTS:
		var amount: int = int(purchases.PRODUCTS[product])
		var price := str(purchases.products.get(product,{}).get("formatted_price","Unavailable"))
		_add_coin_pack_card(product, amount, price, not purchases.available(product), account.signed_in())


func _add_coin_pack_card(product: String, amount: int, price: String, disabled: bool, signed_in: bool) -> void:
	var card := MobileGameUI.card(_content, Color("#fff0c9") if amount < 1500 else Color("#e8ddff"))
	card.custom_minimum_size.y = 196
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)
	var art_path := "res://assets/sprites/ui/shop/%s.png" % product
	MobileGameUI.image(row, art_path, Vector2(156, 156))
	var copy := MobileGameUI.column(row, 0)
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pack_name := "STARTER POUCH" if amount == 500 else ("ADVENTURE SACK" if amount == 1500 else "RESCUE CHEST")
	MobileGameUI.display_label(copy, pack_name, 29)
	MobileGameUI.display_label(copy, "%d COINS" % amount, 32)
	MobileGameUI.label(copy, price, 28, Color("#66738a"))
	if amount == 3500:
		MobileGameUI.label(copy, "LARGEST PACK", 25, MobileGameUI.PURPLE)
	var action: Callable
	if signed_in:
		action = game._account_panel._confirm_purchase.bind(product, price)
	else:
		action = func(): game._navigate_bottom_tab("account")
	var button := _button("BUY PACK" if signed_in else "SIGN IN", action, disabled if signed_in else false, row)
	button.custom_minimum_size = Vector2(150, 78)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 24)

func _buy(kind: String) -> void:
	if _busy or (kind == "continue" and not game._can_buy_continue()):
		return
	var confirmation := ConfirmationDialog.new()
	game._prepare_dialog(confirmation)
	confirmation.add_theme_constant_override("buttons_min_width",mini(180,int(game.get_viewport_rect().size.x * 0.30)))
	confirmation.title = "CONFIRM COIN PURCHASE"
	var price := _price(kind)
	confirmation.dialog_text = "Spend %d coins on %s?" % [price,str(game._economy_manager.get_shop_item(ITEMS[kind]).get("name",kind))]
	confirmation.ok_button_text = "SPEND %d COINS" % price
	game.add_child(confirmation)
	confirmation.confirmed.connect(func():
		confirmation.queue_free()
		_complete_buy(kind,price))
	confirmation.canceled.connect(confirmation.queue_free)
	confirmation.popup_centered_clamped(Vector2i(480,220))

func _complete_buy(kind: String, price: int) -> void:
	if _busy or price <= 0 or (kind == "continue" and not game._can_buy_continue()):
		return
	if kind == "continue" and int(game._campaign_progress.get_value("campaign","continue_credits",0)) > 0:
		_redeem_continue()
		return
	if kind in ["life","lives"] and game._economy_manager.get_lives() >= 5:
		_refresh()
		return
	_busy = true
	_refresh()
	var economy := game._economy_manager
	var success := false
	if economy.get_coins() >= price:
		var cost := Purchase.new()
		cost.initialize()
		cost.set_item(ITEMS[kind])
		cost.set_currency("coins")
		cost.set_price(price)
		game._progress_transaction = true
		if economy.purchase(cost):
			var item: Dictionary = economy.get_shop_item(ITEMS[kind])
			if kind in ["life","lives"]:
				economy.add_life(int(item.amount))
			elif kind == "ethan":
				economy.add_ethan(1)
			elif kind == "continue":
				game._campaign_progress.set_value("campaign","continue_credits",int(game._campaign_progress.get_value("campaign","continue_credits",0))+1)
			else:
				economy.add_booster(kind,1)
			success = true
		game._progress_transaction = false
		if success:
			game._save_inventory_progress()
		cost.free()
	else:
		var account := get_node("/root/CloudAccount")
		if _catalog.has(kind) and account.signed_in() and economy.get_coins()+int(account.wallet) >= price:
			success = await game._account_panel.spend_supply(kind,price,true)
		else:
			_status = "Not enough coins. Complete levels, watch an available rewarded ad, or buy a coin pack below."
	_busy = false
	preload("res://scripts/economy/BalanceMetrics.gd").record({"event":"shop_purchase","kind":kind,"price":price,"success":success,"earned_balance":economy.get_coins()})
	if success and kind == "continue":
		game._use_coin_continue()
		_close()
	else:
		if success:
			_status = "Purchase complete. Your supply is ready."
		_refresh()

func show_message(message: String) -> void:
	_status = message
	_refresh()

func _redeem_continue() -> void:
	if not _busy and game._can_buy_continue():
		game._use_coin_continue()
		_close()

func _close() -> void:
	if not _busy and not get_node("/root/CoinPurchases").processing_purchase() and is_instance_valid(_layer):
		_layer.queue_free()


func close_for_navigation() -> void:
	_close()
